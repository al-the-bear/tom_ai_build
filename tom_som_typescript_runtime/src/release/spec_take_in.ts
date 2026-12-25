/**
 * A take-in: another line's released release merged into a release in work,
 * as marked changes, up to the end of its Phase 3
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK): {@link takeIn}. A port of
 * `tom_som_dart_runtime/lib/src/release/spec_take_in.dart`.
 *
 * It is built on the three-way merge (`spec_three_way_merge.ts`) and finds a
 * value's section in the released folder through the same paths canonical by
 * section id the team review merge uses.
 */

import { SpecDocument } from '../spec_document';
import { SpecDocumentSet, SpecDocumentSetError, syncReport } from '../spec_document_set';
import { SpecSchemaResolver, jsonText } from '../spec_json_schema';
import { SpecFieldKind, SpecModel } from '../spec_model';
import { specParentPath } from '../spec_paths';
import { SpecReflection } from '../spec_reflection';
import { K_SPEC_HEADLINE_FIELD, releaseCleanText } from '../spec_review_annotations';
import { _CanonicalPaths, _classField, _isText, _under } from '../spec_review_merge';
import { SpecChangeContext, SpecChangeWriter, specReleaseOfPrm } from './spec_change_marks';
import { K_PRM_ROOT_SECTION_ID, SpecRelease, SpecReleasePart } from './spec_release';
import { compareReleaseVersions } from './spec_release_folder';
import { SpecThreeWayReport, _Side, _underAny, mergeThreeWay } from './spec_three_way_merge';

/** Why {@link takeIn} refuses. */
export const SpecTakeInRefusalCode = {
  /** The release is the initial development: it has no base, so nothing to take in against. */
  NO_BASE: 'noBase',
  /** The release is past Phase 3: its results are replayed (`tomspecs :spec-replay`), not taken in. */
  PAST_PHASE3: 'pastPhase3',
  /** The release taken in is not released. */
  NOT_RELEASED: 'notReleased',
  /**
   * Results flow forward only: a patch or emergency into the minor in work of
   * its line, the production line into the major in work.
   */
  WRONG_DIRECTION: 'wrongDirection',
  /** The base given is not in the base chains of both releases. */
  BASE_MISMATCH: 'baseMismatch',
  /** A document of the release does not hold a release (`PRM`), or the documents do not form a set. */
  PRM_INVALID: 'prmInvalid',
} as const;

export type SpecTakeInRefusalCodeValue = (typeof SpecTakeInRefusalCode)[keyof typeof SpecTakeInRefusalCode];

/** A refused take-in: nothing is written. */
export class SpecTakeInRefusal extends Error {
  /** Why. */
  readonly code: SpecTakeInRefusalCodeValue;

  constructor(code: SpecTakeInRefusalCodeValue, message: string) {
    super(message);
    this.name = 'SpecTakeInRefusal';
    this.code = code;
    Object.setPrototypeOf(this, SpecTakeInRefusal.prototype);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { code: this.code, message: this.message };
  }

  toString(): string {
    return `${this.code}: ${this.message}`;
  }
}

/**
 * One side of a take-in: its documents (one per root; fragments are the
 * caller's to assemble) and its release document.
 */
export class SpecTakeInSide {
  constructor(
    /** The documents, by name: one per root, the `PRM` aside. */
    readonly documents: ReadonlyMap<string, SpecDocument>,
    /** The release document (`PRM`). */
    readonly prm: SpecDocument,
  ) {}
}

/** A taken-in change written as release change marks. */
export class SpecTakeInMark {
  /** The document's name. */
  readonly document: string;
  /** The value's path (an item: its path). */
  readonly path: string;
  /** The form field, `headline`, `codeSpec` or `units`; null for content or an item. */
  readonly field: string | null;
  /** `added`, `removed`, `changed` or `moved`. */
  readonly kind: string;
  /**
   * The qualified items it is attributed to (`1.0.2:CHI-ITEM-1`); empty when
   * the released folder names none for its section (written plain).
   */
  readonly items: readonly string[];

  constructor(p: { document: string; path: string; field?: string | null; kind: string; items: readonly string[] }) {
    this.document = p.document;
    this.path = p.path;
    this.field = p.field ?? null;
    this.kind = p.kind;
    this.items = p.items;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { document: this.document, path: this.path, field: this.field, kind: this.kind, items: [...this.items] };
  }
}

/** A taken-in change that meets a section of the release's impact set. */
export class SpecTakeInOverlap {
  constructor(
    /** The taken-in path. */
    readonly path: string,
    /** Its document root's section id. */
    readonly root: string,
    /** `written` or `reliedOn`: how the impact set lists the section. */
    readonly overlap: string,
    /** The impact set's section. */
    readonly section: string,
  ) {}

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { path: this.path, root: this.root, overlap: this.overlap, section: this.section };
  }
}

/** What {@link takeIn} answers. */
export class SpecTakeInResult {
  /** The version taken in. */
  readonly version: string;
  /** Whether the version was taken in already (nothing new; nothing written). */
  readonly alreadyTakenIn: boolean;
  /** The release's documents after the take-in, by name. */
  readonly documents: ReadonlyMap<string, SpecDocument>;
  /** The `PRM` with the take-in recorded. */
  readonly prm: SpecDocument | null;
  /** The names of the documents the take-in changed. */
  readonly changed: readonly string[];
  /** Per document, what the merge did. */
  readonly merges: ReadonlyMap<string, SpecThreeWayReport>;
  /** The marks written. */
  readonly marks: readonly SpecTakeInMark[];
  /** The document-set checks over the merged set ({@link syncReport}). */
  readonly checks: Record<string, unknown> | null;
  /** Whether an impact set was given. */
  readonly impactChecked: boolean;
  /** Every taken-in path `[document, path]` — the changed paths. */
  readonly changedPaths: ReadonlyArray<readonly [string, string]>;
  /** The overlaps with the impact set. */
  readonly overlaps: readonly SpecTakeInOverlap[];

  constructor(p: {
    version: string;
    alreadyTakenIn: boolean;
    documents?: ReadonlyMap<string, SpecDocument>;
    prm?: SpecDocument | null;
    changed?: readonly string[];
    merges?: ReadonlyMap<string, SpecThreeWayReport>;
    marks?: readonly SpecTakeInMark[];
    checks?: Record<string, unknown> | null;
    impactChecked?: boolean;
    changedPaths?: ReadonlyArray<readonly [string, string]>;
    overlaps?: readonly SpecTakeInOverlap[];
  }) {
    this.version = p.version;
    this.alreadyTakenIn = p.alreadyTakenIn;
    this.documents = p.documents ?? new Map();
    this.prm = p.prm ?? null;
    this.changed = p.changed ?? [];
    this.merges = p.merges ?? new Map();
    this.marks = p.marks ?? [];
    this.checks = p.checks ?? null;
    this.impactChecked = p.impactChecked ?? false;
    this.changedPaths = p.changedPaths ?? [];
    this.overlaps = p.overlaps ?? [];
  }

  /** The conflicts the take-in left, over every document. */
  get conflictCount(): number {
    let n = 0;
    for (const r of this.merges.values()) n += r.conflicts.length;
    return n;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    const merges = new Map<string, unknown>();
    for (const [k, v] of this.merges) merges.set(k, v.toJson());
    return {
      version: this.version,
      alreadyTakenIn: this.alreadyTakenIn,
      changed: [...this.changed],
      merges,
      marks: this.marks.map((m) => m.toJson()),
      conflicts: this.conflictCount,
      checks: this.checks,
      overlap: {
        impactChecked: this.impactChecked,
        changedPaths: this.changedPaths.map(([d, p]) => ({ document: d, path: p })),
        overlaps: this.overlaps.map((o) => o.toJson()),
      },
    };
  }
}

/** The options of {@link takeIn}. */
export interface TakeInOptions {
  /** The release in work the other release is taken into. */
  release: SpecTakeInSide;
  /** The released release taken in. */
  from: SpecTakeInSide;
  /** The common base of both. */
  base: SpecTakeInSide;
  /** The date recorded in the `PRM`'s `takenIn` entry. */
  date: string;
  /** The product's other release documents, the base chains are walked through. */
  others?: readonly SpecDocument[];
  /** The release's impact set (its `written` and `reliedOn` rows), or null. */
  impact?: Record<string, unknown> | ReadonlyMap<string, unknown> | null;
  /** The phase the release is in, or null. */
  phase?: number | null;
  /** The review member the marks are attributed to. */
  author?: string | null;
  /** The change time the marks record. */
  at?: string | null;
  /** The schemas embedded values are written with. */
  schemas?: SpecSchemaResolver | null;
}

/** The release a `PRM` records, or a {@link SpecTakeInRefusal} naming `what`. */
function _releaseOfPrm(model: SpecModel, prm: SpecDocument, what: string): SpecReleasePart {
  let r: SpecRelease | null;
  try {
    r = specReleaseOfPrm(model, prm);
  } catch (e) {
    if (!(e instanceof SpecDocumentSetError)) throw e;
    r = null;
  }
  if (r === null) {
    throw new SpecTakeInRefusal(SpecTakeInRefusalCode.PRM_INVALID, `${what} holds no release (PRM)`);
  }
  return r.release;
}

/** `[major, minor]` of a release version, or null. */
function _majorMinor(v: string | null): [number, number] | null {
  const m = /^([0-9]+)\.([0-9]+)\./.exec(v ?? '');
  return m === null ? null : [parseInt(m[1], 10), parseInt(m[2], 10)];
}

/**
 * Whether results may flow from release `from` into release `into`
 * (`tom_specs_release_cycles.md` §RCY-PAR-FWD): forward only — an earlier
 * patch or emergency of the same major into a minor in work, an emergency of
 * the same line into a patch in work, an earlier major's line into a major in
 * work.
 */
export function takeInFlowsForward(from: SpecReleasePart, into: SpecReleasePart): boolean {
  const f = _majorMinor(from.version);
  const i = _majorMinor(into.version);
  if (f === null || i === null) return false;
  if (compareReleaseVersions(from.version as string, into.version as string) >= 0) return false;
  switch (into.kind) {
    case 'minor':
      return f[0] === i[0] && (from.kind === 'patch' || from.kind === 'emergency');
    case 'patch':
      return f[0] === i[0] && f[1] === i[1] && from.kind === 'emergency';
    case 'major':
      return f[0] < i[0];
    default:
      return false;
  }
}

function _escapeRegExp(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function _get(m: unknown, key: string): unknown {
  if (m instanceof Map) return m.get(key);
  if (typeof m === 'object' && m !== null && !Array.isArray(m)) return (m as Record<string, unknown>)[key];
  return undefined;
}

/**
 * Takes the released release `from` into the release in work `release`,
 * against their common `base` (`tom_specs_release_cycles.md` §RCY-PAR-TAK):
 *
 * 1. every document (per root, the `PRM` aside) is merged three-way
 *    ({@link mergeThreeWay}), compared with the release's own change marks
 *    accepted and keeping them, a value both changed differently keeping the
 *    release's beside an `X-<n>` block;
 * 2. every change taken from `from` is written as release change marks naming
 *    the qualified items of its section's heading change ids in `from`
 *    (`1.0.2:CHI-ITEM-1`; an item `from` took in from a third release keeps
 *    its own qualifier), and those items are added to the heading change ids
 *    of the section it belongs to; a section `from` names no item for takes
 *    the nearest ancestor's, else the change is written plain;
 * 3. the `PRM`'s `takenIn` gets `{version, date, changeItems, how}`: the qualified items the marks name, and the tool;
 * 4. the document-set checks ({@link syncReport}) run over the merged set;
 * 5. every taken-in path is set against `impact` (the release's impact set:
 *    its `written` and `reliedOn` rows) — the overlap report.
 *
 * Refused ({@link SpecTakeInRefusal}, nothing changed): `noBase`,
 * `pastPhase3` (`phase` above 3), `notReleased`, `wrongDirection`,
 * `baseMismatch` (the base is not in both base chains, walked through
 * `others`, the product's other release documents). A version taken in
 * already answers {@link SpecTakeInResult.alreadyTakenIn}. `author` and `at`
 * attribute the marks.
 */
export function takeIn(model: SpecModel, options: TakeInOptions): SpecTakeInResult {
  const { release, from, base, date } = options;
  const others = options.others ?? [];
  const impact = options.impact ?? null;
  const phase = options.phase ?? null;
  const author = options.author ?? null;
  const at = options.at ?? null;
  const schemas = options.schemas ?? null;

  const rel = _releaseOfPrm(model, release.prm, 'the release');
  const frm = _releaseOfPrm(model, from.prm, 'the release taken in');
  const bas = _releaseOfPrm(model, base.prm, 'the base');
  const version = frm.version ?? '';

  if (rel.kind === 'initial') {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.NO_BASE,
      'the initial development has no base release to take in against',
    );
  }
  if (phase !== null && phase > 3) {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.PAST_PHASE3,
      `the release is in Phase ${phase}, past Phase 3: replay ${version} with tomspecs :spec-replay instead`,
    );
  }
  if (frm.status !== 'released') {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.NOT_RELEASED,
      `${version} is ${frm.status ?? 'without a status'}, not released`,
    );
  }
  if (!takeInFlowsForward(frm, rel)) {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.WRONG_DIRECTION,
      `results flow forward only: ${frm.kind} ${version} does not flow into ` +
        `the ${rel.kind} ${rel.version} (a patch or emergency into the minor ` +
        'of its major, the production line into the major)',
    );
  }
  const byVersion = new Map<string, SpecReleasePart>();
  for (const p of [...others.map((d) => _releaseOfPrm(model, d, 'a release')), bas, frm, rel]) {
    if (p.version !== null) byVersion.set(p.version, p);
  }
  const inChain = (p: SpecReleasePart): boolean => {
    const seen = new Set<string>();
    for (let b = p.base; b !== null && b !== undefined && b.length > 0 && !seen.has(b); ) {
      seen.add(b);
      if (b === bas.version) return true;
      b = byVersion.get(b)?.base ?? null;
    }
    return false;
  };

  if (!inChain(rel) || !inChain(frm)) {
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.BASE_MISMATCH,
      `the base ${bas.version} is not in the base chain of ` +
        `${!inChain(rel) ? `the release ${rel.version}` : version}`,
    );
  }
  if (rel.takenIn.some((t) => t.version === version)) {
    return new SpecTakeInResult({ version, alreadyTakenIn: true });
  }

  const refl = new SpecReflection(model);
  const rootOf = (d: SpecDocument): string =>
    (model.roots.find((r) => d.hasValuesUnder(refl.rootSegment(r))) ?? model.roots[0]).type;
  const byRoot = (m: ReadonlyMap<string, SpecDocument>): Map<string, [string, SpecDocument]> => {
    const out = new Map<string, [string, SpecDocument]>();
    for (const [key, value] of m) out.set(rootOf(value), [key, value]);
    return out;
  };
  const rb = byRoot(release.documents);
  const fb = byRoot(from.documents);
  const bb = byRoot(base.documents);

  const qualify = (item: string): string => (item.includes(':') ? item : `${version}:${item}`);
  const out = new Map<string, SpecDocument>(release.documents);
  const changed: string[] = [];
  const merges = new Map<string, SpecThreeWayReport>();
  const marks: SpecTakeInMark[] = [];
  const paths: Array<[string, string]> = [];
  const roots = Array.from(new Set([...rb.keys(), ...fb.keys()])).sort((x, y) => (x < y ? -1 : x > y ? 1 : 0));
  for (const root of roots) {
    const name = rb.get(root)?.[0] ?? (fb.get(root) as [string, SpecDocument])[0];
    const ours = rb.get(root)?.[1] ?? new SpecDocument();
    const theirs = fb.get(root)?.[1] ?? new SpecDocument();
    const r = mergeThreeWay(bb.get(root)?.[1] ?? new SpecDocument(), ours, theirs, {
      model,
      oursLabel: 'release',
      theirsLabel: 'take_in',
      view: releaseCleanText,
      conflictKeepsOurs: true,
      mergeChangeIds: false,
    });
    const merged = r.merged;
    const theirCanon = new _CanonicalPaths(theirs, refl);
    const theirIds = new _Side(theirs, refl).byId;
    const oursCanon = new _CanonicalPaths(ours, refl);
    const oursIds = new _Side(ours, refl).byId;
    let mergedCanon = new _CanonicalPaths(merged, refl);

    /** The path in the document of `canon` of the node at merged `path`. */
    const pathIn = (path: string, canon: _CanonicalPaths, ids: ReadonlyMap<string, string>): string | null => {
      const c = mergedCanon.of(path);
      const direct = canon.pathOf(c);
      if (direct !== null) return direct;
      const m = /#([^/#]+)(\/.*)?$/.exec(c);
      if (m === null) return null;
      const atId = ids.get(m[1]);
      if (atId === undefined) return null;
      const item = canon.pathOf(atId);
      return item === null ? null : `${item}${m[2] ?? ''}`;
    };

    /** The qualified items of the section at their `section` path, or its nearest ancestor naming any. */
    const itemsAt = (section: string | null): string[] => {
      for (let s = section; s !== null && s.length > 0; ) {
        const ids = theirs.changes(s);
        if (ids !== null && ids.length > 0) return ids.map(qualify);
        // An item's parent is its list (`<list>-<n>`), a list's or a
        // section's the section above.
        const parent = /-[0-9]+$/.test(s) ? _listOfItem(s) : specParentPath(s);
        if (parent === s) break;
        s = parent;
      }
      return [];
    };

    const writer = (items: string[]): SpecChangeWriter | null =>
      items.length === 0
        ? null
        : new SpecChangeWriter(merged, new SpecChangeContext(items, { author, at }), { model, schemas });

    // Items added from theirs: their heading change ids qualified.
    for (const a of r.report.added.filter((x) => x.from === 'theirs')) {
      for (const p of Array.from(merged.changesPaths)) {
        if (_under(p, a.path)) {
          merged.setChanges(p, (merged.changes(p) as string[]).map(qualify));
        }
      }
      const items = itemsAt(pathIn(a.path, theirCanon, theirIds));
      writer(items)?.recordChange(a.path);
      marks.push(new SpecTakeInMark({ document: name, path: a.path, kind: 'added', items }));
      paths.push([name, a.path]);
    }
    // Items removed or moved by theirs: recorded on the list or the item.
    for (const x of r.report.removed.filter((y) => y.from === 'theirs')) {
      const list = _listOfItem(x.path);
      const items = itemsAt(pathIn(list, theirCanon, theirIds) ?? list);
      const atPath = pathIn(list, mergedCanon, new _Side(merged, refl).byId) ?? list;
      writer(items)?.recordChange(atPath);
      marks.push(new SpecTakeInMark({ document: name, path: x.path, kind: 'removed', items }));
      paths.push([name, x.path]);
    }
    for (const x of r.report.moved.filter((y) => y.from === 'theirs')) {
      const items = itemsAt(pathIn(x.path, theirCanon, theirIds));
      writer(items)?.recordChange(x.path);
      marks.push(new SpecTakeInMark({ document: name, path: x.path, kind: 'moved', items }));
      paths.push([name, x.path]);
    }
    mergedCanon = new _CanonicalPaths(merged, refl);
    // Values taken from theirs: written as marks against the release's.
    const added = r.report.added.filter((a) => a.from === 'theirs').map((a) => a.path);
    for (const v of r.report.merged.filter((x) => x.from === 'theirs')) {
      if (_underAny(v.path, added)) continue;
      const field = v.field === 'headline' ? K_SPEC_HEADLINE_FIELD : v.field;
      const section = SpecChangeWriter.sectionOf(v.path, field);
      const items = itemsAt(pathIn(section, theirCanon, theirIds));
      marks.push(new SpecTakeInMark({ document: name, path: v.path, field: v.field, kind: v.kind, items }));
      paths.push([name, v.path]);
      const w = writer(items);
      if (w === null) continue;
      if (field === 'codeSpec' || field === 'units' || field === 'changes') {
        w.recordChange(section);
        continue;
      }
      const textual = field === K_SPEC_HEADLINE_FIELD || _isText(refl, v.path, field);
      if (!textual) {
        w.recordChange(section);
        continue;
      }
      const read = (d: SpecDocument, p: string | null): string =>
        p === null
          ? ''
          : ((field === K_SPEC_HEADLINE_FIELD
              ? d.headline(p)
              : field === null
                ? d.content(p)
                : d.formField(p, field)) ?? '');
      const taken = read(merged, v.path);
      const earlier = read(ours, pathIn(v.path, oursCanon, oursIds));
      // Back to the release's value, then their value written over it.
      if (field === K_SPEC_HEADLINE_FIELD) {
        merged.setHeadline(v.path, earlier);
      } else if (field === null) {
        merged.setContent(v.path, earlier);
      } else {
        merged.setFormField(v.path, field, earlier);
      }
      w.setValue(v.path, field, taken);
    }
    merges.set(name, r.report);
    if (jsonText(merged.toJson()) !== jsonText(ours.toJson())) {
      out.set(name, merged);
      changed.push(name);
    }
  }

  // The take-in recorded in the PRM.
  const prm = new SpecDocument();
  prm.loadJson(release.prm.toJson());
  const kindName = frm.kind ?? 'release';
  _addReleaseEntry(
    model,
    prm,
    'takenIn',
    `${kindName[0].toUpperCase()}${kindName.substring(1)} ${version} taken in`,
    { version, date, changeItems: _itemsOf(marks), how: 'tomspecs :spec-take-in' },
  );

  // The document-set checks over the merged set.
  let checks: Record<string, unknown> | null;
  try {
    const set = new Map<string, SpecDocument>(out);
    set.set('prm.tomspecs.yaml', prm);
    checks = syncReport(new SpecDocumentSet(model, set)).toJson();
  } catch (e) {
    if (!(e instanceof SpecDocumentSetError)) throw e;
    throw new SpecTakeInRefusal(
      SpecTakeInRefusalCode.PRM_INVALID,
      `the merged documents do not form a set: ${e.toString()}`,
    );
  }

  // The overlap with the impact set.
  const overlaps: SpecTakeInOverlap[] = [];
  if (impact !== null) {
    for (const key of ['written', 'reliedOn']) {
      const rows = _get(impact, key);
      for (const row of Array.isArray(rows) ? rows : []) {
        const section = _get(row, 'path');
        if (typeof section !== 'string') continue;
        for (const [, p] of paths) {
          if (_meets(p, section)) overlaps.push(new SpecTakeInOverlap(p, p.split('/')[0], key, section));
        }
      }
    }
  }
  return new SpecTakeInResult({
    version,
    alreadyTakenIn: false,
    documents: out,
    prm,
    changed,
    merges,
    marks,
    checks,
    impactChecked: impact !== null,
    changedPaths: paths,
    overlaps,
  });
}

/**
 * The path of the `PRM`'s release part list `member` (`takenIn`, `replays`,
 * `owedReplays`).
 */
export function _releaseList(model: SpecModel, member: string): string {
  const refl = new SpecReflection(model);
  const root = model.roots.find((r) => r.sectionId === K_PRM_ROOT_SECTION_ID);
  if (root === undefined) throw new Error('the model has no PRM root');
  const cls = refl.classNamed(root.type);
  const rel = cls?.fieldNamed('release') ?? null;
  const relClass = refl.classNamed(rel?.type);
  const list = relClass?.fieldNamed(member) ?? null;
  return [
    refl.rootSegment(root),
    rel === null ? 'release' : refl.fieldSegment(rel),
    list === null ? member : refl.fieldSegment(list),
  ].join('/');
}

/** The form segment of an entry of the release part's list `member`. */
export function _releaseEntryForm(model: SpecModel, member: string): string {
  const refl = new SpecReflection(model);
  const root = model.roots.find((r) => r.sectionId === K_PRM_ROOT_SECTION_ID);
  if (root === undefined) throw new Error('the model has no PRM root');
  const cls = refl.classNamed(root.type);
  const relClass = refl.classNamed(cls?.fieldNamed('release')?.type);
  const entry = refl.classNamed(relClass?.fieldNamed(member)?.elementType);
  const form = _classField(entry, 'content', SpecFieldKind.FORM);
  return form === null ? 'content' : refl.fieldSegment(form);
}

/**
 * Adds an entry to the release part's list `member` of `prm`: its id the next
 * number of the list's pattern, its `headline`, its form `values` (a `null`
 * value left out). Answers the entry's path.
 */
export function _addReleaseEntry(
  model: SpecModel,
  prm: SpecDocument,
  member: string,
  headline: string,
  values: Record<string, string | null | undefined>,
): string {
  const listPath = _releaseList(model, member);
  const pattern = new SpecReflection(model).resolve(listPath)?.field?.sectionIdPattern ?? null;
  const stem =
    pattern === null
      ? (listPath.split('/').pop() as string).replace(/-LST$/, '')
      : pattern.replace(/-?x+$/, '');
  let next = 1;
  const idRe = new RegExp(`^${_escapeRegExp(stem)}-([0-9]+)$`);
  for (const id of prm.listItems(listPath).map((i) => prm.itemSectionId(i))) {
    const m = idRe.exec(id ?? '');
    if (m !== null && parseInt(m[1], 10) >= next) next = parseInt(m[1], 10) + 1;
  }
  const count = prm.listItems(listPath).length + 1;
  if (count > next) next = count;
  const item = prm.addListItem(listPath, `${stem}-${next}`);
  prm.setHeadline(item, headline);
  const form = `${item}/${_releaseEntryForm(model, member)}`;
  for (const [key, value] of Object.entries(values)) {
    if (value !== null && value !== undefined) prm.setFormField(form, key, value);
  }
  return item;
}

/** The qualified items `marks` name, each once in the order they first appear, comma-separated; null when they name none. */
function _itemsOf(marks: SpecTakeInMark[]): string | null {
  const items = new Set<string>();
  for (const m of marks) for (const x of m.items) items.add(x);
  return items.size === 0 ? null : [...items].join(', ');
}

/** The list path of the item at `item` (`<list>-<n>`). */
function _listOfItem(item: string): string {
  return item.replace(/-[0-9]+$/, '');
}

/** Whether `a` and `b` meet: one is the other, or lies under it — a list's items (`<list>-<n>`) under the list. */
function _meets(a: string, b: string): boolean {
  const under = (x: string, y: string): boolean =>
    x === y || x.startsWith(`${y}/`) || new RegExp(`^${_escapeRegExp(y)}-[0-9]+(/|$)`).test(x);
  return under(a, b) || under(b, a);
}
