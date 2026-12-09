/**
 * The change set of a release written: change items added, taken, removed,
 * dropped and moved in its `PRM` (`tom_specs_release_cycles.md` §RCY-MOD,
 * the planning of a release). A port of
 * `tom_som_dart_runtime/lib/src/release/spec_change_set.dart`.
 *
 * {@link applyChangeSetOps} is the `PRM` half of a change item: the
 * extension's planning tool writes the todo half (`change_item` on the todo).
 * It is planning state, not a specification change: no change marks and no
 * heading change ids are written.
 */

import { SpecDocument } from '../spec_document';
import { SpecDocumentSet, SpecDocumentSetError } from '../spec_document_set';
import { SpecModel } from '../spec_model';
import { SpecReflection } from '../spec_reflection';
import { effectiveListItemSectionId } from '../spec_section_id';
import { K_RELEASE_VERSION_PATTERN } from './spec_change_items';
import { SpecChangeItem, SpecRelease, splitReleaseList } from './spec_release';
import {
  K_CHANGED_ITEM_STATUSES,
  K_CHANGE_CATEGORIES,
  K_FEATURE_REGISTRY,
  K_REQUIREMENT_REGISTRIES,
  K_STAGE_REGISTRY,
  dependencyChangeAvailable,
  releaseCategoryCondition,
} from './spec_release_checks';

/** Why an operation of {@link applyChangeSetOps} is refused. */
export const SpecChangeSetRefusalCode = {
  /**
   * The operation does not read: an unknown `op`, a missing or malformed
   * field (a todo that is not `<quest>/<id>`, a category that is not A to F,
   * a source or status out of its domain, a version that is none, a `drop`
   * or `move` without a reason).
   */
  INVALID_OP: 'invalidOp',
  /** The release is `released` or `withdrawn`. */
  RELEASE_CLOSED: 'releaseClosed',
  /** The release is the initial development, which has no change set. */
  INITIAL_DEVELOPMENT: 'initialDevelopment',
  /** The release's kind does not take the category (`K_RELEASE_CATEGORY_TABLE`). */
  KIND_REFUSES_CATEGORY: 'kindRefusesCategory',
  /**
   * A category C item links a feature a dependency change of the `PRM` needs
   * while that change is still unavailable for the release.
   */
  FEATURE_BLOCKED: 'featureBlocked',
  /** The todo is named by an item of the change set already. */
  TODO_IN_SET: 'todoInSet',
  /**
   * The item's status does not allow the operation: `remove` from
   * `specified` on, `drop` or `move` before `specified` (or of an item
   * dropped or moved already), `take` of an item that is not `proposed`.
   */
  WRONG_STATUS: 'wrongStatus',
  /** No item of the change set has the id. */
  UNKNOWN_ITEM: 'unknownItem',
  /**
   * A link is no feature (`FPE-`), requirement (`FRE-`, `TERQ-`, `SECRQ-`,
   * `ORRQ-`) or stage (`STAGE-`); with the Blueprint, one no entry declares.
   */
  UNKNOWN_LINK: 'unknownLink',
} as const;

/** A {@link SpecChangeSetRefusalCode} value. */
export type SpecChangeSetRefusalCodeValue =
  (typeof SpecChangeSetRefusalCode)[keyof typeof SpecChangeSetRefusalCode];

/** A whole call refused: the document holds no release (`prmInvalid`). */
export class SpecChangeSetError extends Error {
  /** The code of the refusal, always `prmInvalid`. */
  readonly code = 'prmInvalid';

  constructor(message: string) {
    super(message);
    this.name = 'SpecChangeSetError';
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { code: this.code, message: this.message };
  }

  toString(): string {
    return `prmInvalid: ${this.message}`;
  }
}

/**
 * The categories as the operations write them, A to F, and the model's
 * names they stand for.
 */
export const K_CHANGE_CATEGORY_LETTERS: ReadonlyMap<string, string> = new Map([
  ['A', 'aRequest'],
  ['B', 'bInternal'],
  ['C', 'cFeature'],
  ['D', 'dFix'],
  ['E', 'eCoreIdea'],
  ['F', 'fDefect'],
]);

/** The sources a change item comes from (`ChangeSource`). */
export const K_CHANGE_SOURCES: readonly string[] = Object.freeze([
  'request',
  'issue',
  'feature',
  'stage',
  'team',
]);

/**
 * The link prefixes and the form field each goes to: features,
 * requirements, stages.
 */
export const K_CHANGE_LINK_FIELDS: ReadonlyMap<string, string> = new Map([
  ['FPE-', 'features'],
  ['FRE-', 'requirements'],
  ['TERQ-', 'requirements'],
  ['SECRQ-', 'requirements'],
  ['ORRQ-', 'requirements'],
  ['STAGE-', 'stages'],
]);

/** The statuses an item may be `remove`d in. */
export const K_REMOVABLE_ITEM_STATUSES: readonly string[] = Object.freeze(['proposed', 'taken']);

/**
 * One operation on a change set, as read from its JSON or YAML form
 * (`{op: add, todo: …}`). `op` is `add`, `take`, `remove`, `drop` or `move`;
 * the other fields are those the operation reads.
 */
export class SpecChangeSetOp {
  /** The operation. */
  readonly op: string;
  /** `take`, `remove`, `drop`, `move`: the item, `CHI-ITEM-<n>`. */
  readonly item: string | null;
  /** `add`: the todo the item is planned as, `<quest>/<id>`. */
  readonly todo: string | null;
  /** `add`: the category, `A` to `F` (or the model's name, `aRequest`). */
  readonly category: string | null;
  /** `add`: the item's title (its headline). */
  readonly title: string | null;
  /** `add`: where the item came from ({@link K_CHANGE_SOURCES}). */
  readonly source: string | null;
  /** `add`: the features, requirements and stages it concerns, by section id. */
  readonly links: readonly string[];
  /** `add`: `proposed` (the default) or `taken`. */
  readonly status: string | null;
  /** `drop`, `move`: why. */
  readonly reason: string | null;
  /** `move`: the release it moves to. */
  readonly to: string | null;

  constructor(p: {
    op: string;
    item?: string | null;
    todo?: string | null;
    category?: string | null;
    title?: string | null;
    source?: string | null;
    links?: readonly string[];
    status?: string | null;
    reason?: string | null;
    to?: string | null;
  }) {
    this.op = p.op;
    this.item = p.item ?? null;
    this.todo = p.todo ?? null;
    this.category = p.category ?? null;
    this.title = p.title ?? null;
    this.source = p.source ?? null;
    this.links = p.links ?? [];
    this.status = p.status ?? null;
    this.reason = p.reason ?? null;
    this.to = p.to ?? null;
  }

  /**
   * `json` (a `Map` or a plain object) read as an operation. Values are taken
   * as written; what does not fit is refused when the operation is applied
   * (`invalidOp`).
   */
  static fromJson(json: ReadonlyMap<string, unknown> | Record<string, unknown>): SpecChangeSetOp {
    const get = (k: string): unknown =>
      json instanceof Map ? json.get(k) : (json as Record<string, unknown>)[k];
    const s = (k: string): string | null => {
      const v = get(k);
      return v === null || v === undefined ? null : String(v);
    };
    const links = get('links');
    return new SpecChangeSetOp({
      op: s('op') ?? '',
      item: s('item'),
      todo: s('todo'),
      category: s('category'),
      title: s('title'),
      source: s('source'),
      links: Array.isArray(links)
        ? links.map((l) => String(l))
        : splitReleaseList(links === null || links === undefined ? null : String(links)),
      status: s('status'),
      reason: s('reason'),
      to: s('to'),
    });
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    const out: Record<string, unknown> = { op: this.op };
    if (this.item !== null) out.item = this.item;
    if (this.todo !== null) out.todo = this.todo;
    if (this.category !== null) out.category = this.category;
    if (this.title !== null) out.title = this.title;
    if (this.source !== null) out.source = this.source;
    if (this.links.length > 0) out.links = this.links;
    if (this.status !== null) out.status = this.status;
    if (this.reason !== null) out.reason = this.reason;
    if (this.to !== null) out.to = this.to;
    return out;
  }
}

/** What one operation did, or why it was refused. */
export class SpecChangeSetOpResult {
  /** The operation's position in the list, from 0. */
  readonly index: number;
  /** The operation. */
  readonly op: string;
  /** The item it wrote or concerned, `CHI-ITEM-<n>`, when there is one. */
  readonly item: string | null;
  /**
   * The item's status after the operation (`removed` for a `remove`); `null`
   * when it was refused.
   */
  readonly status: string | null;
  /**
   * What the planning review confirms: `fixSized` (an A item of a patch),
   * `urgent` (an item of an emergency).
   */
  readonly confirm: readonly string[];
  /** Why it was refused, or `null`. */
  readonly refused: SpecChangeSetRefusalCodeValue | null;
  /** The refusal in words, or `null`. */
  readonly message: string | null;

  constructor(p: {
    index: number;
    op: string;
    item?: string | null;
    status?: string | null;
    confirm?: readonly string[];
    refused?: SpecChangeSetRefusalCodeValue | null;
    message?: string | null;
  }) {
    this.index = p.index;
    this.op = p.op;
    this.item = p.item ?? null;
    this.status = p.status ?? null;
    this.confirm = p.confirm ?? [];
    this.refused = p.refused ?? null;
    this.message = p.message ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      index: this.index,
      op: this.op,
      item: this.item,
      status: this.status,
      confirm: this.confirm,
      refused: this.refused === null ? null : { code: this.refused, message: this.message },
    };
  }
}

/** What {@link applyChangeSetOps} answers. */
export class SpecChangeSetResult {
  /** Every operation's result, in order. */
  readonly ops: readonly SpecChangeSetOpResult[];
  /**
   * The new `PRM` when every operation was applied; `null` when one was
   * refused (nothing is written then).
   */
  readonly prm: SpecDocument | null;
  /**
   * Whether the feature check ran: `run` with a Blueprint, else `notRun`
   * (`featureBlocked` and the Blueprint half of `unknownLink` need it).
   */
  readonly featureCheck: string;

  constructor(p: {
    ops: readonly SpecChangeSetOpResult[];
    prm: SpecDocument | null;
    featureCheck: string;
  }) {
    this.ops = p.ops;
    this.prm = p.prm;
    this.featureCheck = p.featureCheck;
  }

  /** Whether every operation was applied. */
  get applied(): boolean {
    return this.prm !== null;
  }

  /** The refused operations. */
  get refusals(): SpecChangeSetOpResult[] {
    return this.ops.filter((o) => o.refused !== null);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      applied: this.applied,
      featureCheck: this.featureCheck,
      ops: this.ops.map((o) => o.toJson()),
    };
  }
}

/** The options of {@link applyChangeSetOps}. */
export interface ChangeSetOptions {
  /**
   * The Blueprint: links are resolved against its registries and a C item's
   * features against the `PRM`'s dependency changes.
   */
  blueprint?: SpecDocument | null;
}

class _Refuse {
  constructor(
    readonly code: SpecChangeSetRefusalCodeValue,
    readonly message: string,
    readonly item: string | null = null,
  ) {}
}

function _cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/**
 * Applies `ops` to the change set of the release document `prm`, in order and
 * all or nothing: every operation is checked against the change set as the
 * operations before it left it; when one is refused, the others are still
 * checked (so the answer names every refusal) and no document is answered.
 * `prm` itself is never changed.
 *
 * - `add` writes a new item with the next number after the highest id of the
 *   change set (`CHI-ITEM-<n>`): its title as the headline, its category,
 *   todo, source, links (sorted into `features`, `requirements` and `stages`
 *   by prefix) and status (`proposed` unless `taken`);
 * - `take` sets a `proposed` item `taken`;
 * - `remove` deletes a `proposed` or `taken` item: it was never specified, so
 *   its id was never in a change mark and may be given again;
 * - `drop` and `move` set an item from `specified` on `dropped` or `moved`
 *   with its reason (`statusReason`; a move writes `to <version>: <reason>`)
 *   and keep it: its id is never given again.
 *
 * Every operation is refused on a closed release (`releaseClosed`) and on the
 * initial development (`initialDevelopment`). The answer flags every A item
 * of a patch (`fixSized`) and every item of an emergency (`urgent`) for the
 * planning review. With `options.blueprint`, links are resolved against its
 * registries and a C item's features against the `PRM`'s dependency changes
 * (`featureBlocked`); without it, only the links' prefixes are checked and
 * {@link SpecChangeSetResult.featureCheck} is `notRun`.
 *
 * Throws a {@link SpecChangeSetError} when `prm` holds no release, operations
 * or not.
 */
export function applyChangeSetOps(
  model: SpecModel,
  prm: SpecDocument,
  ops: readonly SpecChangeSetOp[],
  options: ChangeSetOptions = {},
): SpecChangeSetResult {
  const blueprint = options.blueprint ?? null;
  const work = new SpecDocument();
  work.loadJson(prm.toJson());

  const read = (): SpecRelease => {
    let r: SpecRelease | null;
    try {
      const docs: [string, SpecDocument][] = [['prm.tomspecs.yaml', work]];
      if (blueprint !== null) docs.push(['sbp.tomspecs.yaml', blueprint]);
      r = SpecRelease.read(new SpecDocumentSet(model, docs));
    } catch (e) {
      if (e instanceof SpecDocumentSetError) {
        throw new SpecChangeSetError(`the documents do not form a set: ${e.toString()}`);
      }
      throw e;
    }
    if (r === null) {
      throw new SpecChangeSetError('the release document holds no release (PRM)');
    }
    return r;
  };

  // The ids the Blueprint declares, by the section id of their class.
  const declared = new Map<string, Set<string>>();
  if (blueprint !== null) {
    const refl = new SpecReflection(model);
    for (const listPath of Array.from(blueprint.listPaths).sort(_cmp)) {
      const res = refl.resolve(listPath);
      const pattern = res?.field?.sectionIdPattern ?? null;
      const stem = res?.field?.name ?? (listPath.split('/').pop() as string);
      const items = blueprint.listItems(listPath);
      for (let i = 0; i < items.length; i++) {
        const sectionId = refl.resolve(items[i])?.targetClass?.sectionId ?? null;
        if (sectionId === null || sectionId === '') continue;
        let set = declared.get(sectionId);
        if (set === undefined) {
          set = new Set<string>();
          declared.set(sectionId, set);
        }
        set.add(effectiveListItemSectionId(blueprint.itemSectionId(items[i]), pattern, i + 1, stem));
      }
    }
  }
  const registries = new Map<string, readonly string[]>([
    ['features', K_FEATURE_REGISTRY],
    ['requirements', K_REQUIREMENT_REGISTRIES],
    ['stages', K_STAGE_REGISTRY],
  ]);

  // A document without a release is refused whole, operations or not.
  read();
  const results: SpecChangeSetOpResult[] = [];
  let refused = false;
  for (let index = 0; index < ops.length; index++) {
    const o = ops[index];
    try {
      const release = read();
      const rel = release.release;
      if (rel.status === 'released' || rel.status === 'withdrawn') {
        throw new _Refuse(
          SpecChangeSetRefusalCode.RELEASE_CLOSED,
          `the release ${rel.version ?? ''} is ${rel.status}: its change set is closed`,
        );
      }
      if (rel.kind === 'initial') {
        throw new _Refuse(
          SpecChangeSetRefusalCode.INITIAL_DEVELOPMENT,
          'the initial development has no change set',
        );
      }
      const item = (): SpecChangeItem => {
        const id = o.item;
        if (id === null || id === '') {
          throw new _Refuse(SpecChangeSetRefusalCode.INVALID_OP, `${o.op} names no item`);
        }
        for (const i of release.changeItems) {
          if (i.id === id) return i;
        }
        throw new _Refuse(
          SpecChangeSetRefusalCode.UNKNOWN_ITEM,
          `no item of the change set is ${id}`,
          id,
        );
      };

      switch (o.op) {
        case 'add':
          results.push(_add(o, index, release, work, declared, registries, blueprint !== null));
          break;
        case 'take': {
          const i = item();
          if (i.status !== 'proposed') {
            throw new _Refuse(
              SpecChangeSetRefusalCode.WRONG_STATUS,
              `${i.id} is ${i.status ?? 'without a status'}; only a proposed item is taken`,
              i.id,
            );
          }
          work.setFormField(i.formPath, 'status', 'taken');
          results.push(
            new SpecChangeSetOpResult({
              index,
              op: o.op,
              item: i.id,
              status: 'taken',
              confirm: _confirm(rel.kind, i.category),
            }),
          );
          break;
        }
        case 'remove': {
          const i = item();
          if (!K_REMOVABLE_ITEM_STATUSES.includes(i.status as string)) {
            throw new _Refuse(
              SpecChangeSetRefusalCode.WRONG_STATUS,
              `${i.id} is ${i.status ?? 'without a status'}; only a proposed ` +
                'or taken item is removed (drop or move it instead)',
              i.id,
            );
          }
          work.removeListItem(i.path);
          results.push(
            new SpecChangeSetOpResult({ index, op: o.op, item: i.id, status: 'removed' }),
          );
          break;
        }
        case 'drop':
        case 'move': {
          const i = item();
          const reason = o.reason?.trim() ?? '';
          if (reason === '') {
            throw new _Refuse(
              SpecChangeSetRefusalCode.INVALID_OP,
              `${o.op} of ${i.id} gives no reason`,
              i.id,
            );
          }
          const to = o.to?.trim() ?? '';
          if (o.op === 'move' && !K_RELEASE_VERSION_PATTERN.test(to)) {
            throw new _Refuse(
              SpecChangeSetRefusalCode.INVALID_OP,
              `move of ${i.id} names no release version to move to ` +
                `(${to === '' ? 'none' : `"${to}"`})`,
              i.id,
            );
          }
          if (!K_CHANGED_ITEM_STATUSES.includes(i.status as string)) {
            const removable = K_REMOVABLE_ITEM_STATUSES.includes(i.status as string);
            throw new _Refuse(
              SpecChangeSetRefusalCode.WRONG_STATUS,
              `${i.id} is ${i.status ?? 'without a status'}; only an item ` +
                `from specified on is ${o.op === 'drop' ? 'dropped' : 'moved'}` +
                `${removable ? ' (remove it instead)' : ''}`,
              i.id,
            );
          }
          const status = o.op === 'drop' ? 'dropped' : 'moved';
          work.setFormField(i.formPath, 'status', status);
          work.setFormField(
            i.formPath,
            'statusReason',
            o.op === 'move' ? `to ${to}: ${reason}` : reason,
          );
          results.push(new SpecChangeSetOpResult({ index, op: o.op, item: i.id, status }));
          break;
        }
        default:
          throw new _Refuse(
            SpecChangeSetRefusalCode.INVALID_OP,
            `"${o.op}" is no operation (add, take, remove, drop, move)`,
            o.item,
          );
      }
    } catch (e) {
      if (!(e instanceof _Refuse)) throw e;
      refused = true;
      results.push(
        new SpecChangeSetOpResult({
          index,
          op: o.op,
          item: e.item ?? o.item,
          refused: e.code,
          message: e.message,
        }),
      );
    }
  }
  return new SpecChangeSetResult({
    ops: Object.freeze(results.slice()),
    prm: refused ? null : work,
    featureCheck: blueprint === null ? 'notRun' : 'run',
  });
}

/**
 * What the planning review confirms for an item of `category` in a release
 * of `kind`.
 */
function _confirm(kind: string | null, category: string | null): string[] {
  const out: string[] = [];
  if (kind === 'patch' && category === 'aRequest') out.push('fixSized');
  if (kind === 'emergency') out.push('urgent');
  return out;
}

const _TODO_REF = /^[^/\s]+\/[^/\s]+$/;
const _ITEM_NUMBER = /^CHI-ITEM-([1-9][0-9]*)$/;

function _add(
  o: SpecChangeSetOp,
  index: number,
  release: SpecRelease,
  work: SpecDocument,
  declared: Map<string, Set<string>>,
  registries: Map<string, readonly string[]>,
  checkFeatures: boolean,
): SpecChangeSetOpResult {
  const todo = o.todo?.trim() ?? '';
  if (!_TODO_REF.test(todo)) {
    throw new _Refuse(
      SpecChangeSetRefusalCode.INVALID_OP,
      `add names no todo as <quest>/<id> (${todo === '' ? 'none' : `"${todo}"`})`,
    );
  }
  const title = o.title?.trim() ?? '';
  if (title === '' || title.includes('\n')) {
    throw new _Refuse(
      SpecChangeSetRefusalCode.INVALID_OP,
      `add of ${todo} gives no title on one line`,
    );
  }
  const written = o.category?.trim() ?? '';
  const category =
    K_CHANGE_CATEGORY_LETTERS.get(written) ??
    (K_CHANGE_CATEGORIES.includes(written) ? written : null);
  if (category === null) {
    throw new _Refuse(
      SpecChangeSetRefusalCode.INVALID_OP,
      `add of ${todo} gives no category A to F ` +
        `(${written === '' ? 'none' : `"${written}"`})`,
    );
  }
  const source = o.source === null ? null : o.source.trim();
  if (source !== null && !K_CHANGE_SOURCES.includes(source)) {
    throw new _Refuse(
      SpecChangeSetRefusalCode.INVALID_OP,
      `the source "${source}" is none of ${K_CHANGE_SOURCES.join(', ')}`,
    );
  }
  const status = o.status?.trim() ?? 'proposed';
  if (status !== 'proposed' && status !== 'taken') {
    throw new _Refuse(
      SpecChangeSetRefusalCode.INVALID_OP,
      `an item is added proposed or taken, not "${status}"`,
    );
  }

  const kind = release.release.kind ?? '';
  if (releaseCategoryCondition(kind, category) === null) {
    throw new _Refuse(
      SpecChangeSetRefusalCode.KIND_REFUSES_CATEGORY,
      `${kind === 'emergency' ? 'an' : 'a'} ${kind} release takes no ${category} item`,
    );
  }
  for (const i of release.changeItems) {
    if (i.todo === todo) {
      throw new _Refuse(
        SpecChangeSetRefusalCode.TODO_IN_SET,
        `the todo ${todo} is ${i.id} of the change set already`,
        i.id,
      );
    }
  }

  const byField = new Map<string, string[]>([
    ['features', []],
    ['requirements', []],
    ['stages', []],
  ]);
  for (const raw of o.links) {
    const link = raw.trim();
    let field: string | null = null;
    for (const [prefix, f] of K_CHANGE_LINK_FIELDS) {
      if (link.startsWith(prefix)) {
        field = f;
        break;
      }
    }
    if (field === null) {
      throw new _Refuse(
        SpecChangeSetRefusalCode.UNKNOWN_LINK,
        `the link "${link}" is no feature (FPE-), requirement (FRE-, TERQ-, ` +
          'SECRQ-, ORRQ-) or stage (STAGE-)',
      );
    }
    const groups = registries.get(field) as readonly string[];
    if (checkFeatures && !groups.some((g) => declared.get(g)?.has(link) ?? false)) {
      throw new _Refuse(
        SpecChangeSetRefusalCode.UNKNOWN_LINK,
        `the link ${link} is declared by no entry of ${groups.join(', ')} in the Blueprint`,
      );
    }
    const list = byField.get(field) as string[];
    if (!list.includes(link)) list.push(link);
  }
  if (checkFeatures && category === 'cFeature') {
    const planned = release.release.plannedRelease;
    for (const f of byField.get('features') as string[]) {
      for (const d of release.dependencyChanges) {
        if (!d.neededByFeatures.includes(f)) continue;
        if (dependencyChangeAvailable(d, planned)) continue;
        throw new _Refuse(
          SpecChangeSetRefusalCode.FEATURE_BLOCKED,
          `feature ${f} needs ${d.id}, which is still unavailable for this release`,
        );
      }
    }
  }

  let highest = 0;
  for (const i of release.changeItems) {
    const m = _ITEM_NUMBER.exec(i.id);
    if (m !== null) {
      const n = parseInt(m[1], 10);
      if (n > highest) highest = n;
    }
  }
  const id = `CHI-ITEM-${highest + 1}`;
  const path = work.addListItem(release.changeSetPath, id);
  const form = `${path}/content`;
  work.setHeadline(path, title);
  work.setFormField(form, 'category', category);
  work.setFormField(form, 'todo', todo);
  if (source !== null) work.setFormField(form, 'source', source);
  for (const [key, value] of byField) {
    if (value.length > 0) work.setFormField(form, key, value.join(', '));
  }
  work.setFormField(form, 'status', status);
  return new SpecChangeSetOpResult({
    index,
    op: o.op,
    item: id,
    status,
    confirm: _confirm(kind, category),
  });
}
