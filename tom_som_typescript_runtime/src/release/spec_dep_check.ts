/**
 * The dependency double check (`tom_specs_release_cycles.md`, the dependency
 * changes; `tomspecs :spec-dep-check`): the two records of every dependency
 * change and every change item — the release document `PRM` and the todo
 * files — compared, read-only. A port of the Dart runtime's
 * `spec_dep_check.dart`; the conformance tier `dep_check_cases.json` holds
 * the two to one outcome.
 *
 * The `PRM` side is a {@link SpecRelease}; the todo side is a neutral
 * snapshot, {@link SpecDepTodo}, which the caller reads from the todo files,
 * so the check itself reads no file.
 */

import { SpecDocument } from '../spec_document';
import { decode } from '../spec_document_yaml';
import { SomMetaTree } from '../spec_meta';
import { buildSomMetaTree } from '../spec_meta_bridge';
import { SpecModel } from '../spec_model';
import { K_TAKEN_ITEM_STATUSES } from './spec_consolidate';
import { SpecDependencyChange, SpecGeneratedTodo, SpecRelease } from './spec_release';
import { K_LEFT_ITEM_STATUSES, dependencyChangeAvailable, releaseRegistryIds } from './spec_release_checks';
import { SpecDiffRefusal, specDiff } from './spec_diff';
import { alignExtract, extractBodyDocuments } from './spec_sync_check';

/** The code of a double-check finding. */
export const SpecDepCheckCode = {
  depNotFiled: 'depNotFiled',
  depOrphanTodo: 'depOrphanTodo',
  depStateMismatch: 'depStateMismatch',
  depBodyDrift: 'depBodyDrift',
  depAddedTodo: 'depAddedTodo',
  depNotAvailable: 'depNotAvailable',
  depUnneeded: 'depUnneeded',
  depMissing: 'depMissing',
  depRefDeleted: 'depRefDeleted',
  ciNoTodo: 'ciNoTodo',
  ciTodoNotInSet: 'ciTodoNotInSet',
  ciStateMismatch: 'ciStateMismatch',
  ciTwoTodos: 'ciTwoTodos',
  todoFileUnreadable: 'todoFileUnreadable',
} as const;

/** One value of {@link SpecDepCheckCode}. */
export type SpecDepCheckCodeValue = (typeof SpecDepCheckCode)[keyof typeof SpecDepCheckCode];

/** The process entry of a todo as the check reads it. */
export class SpecDepTodoProcess {
  constructor(
    readonly process: string,
    readonly owner: string | null = null,
    readonly status: string | null = null,
  ) {}

  /** Reads one `processes` entry as the todo file holds it. */
  static fromJson(json: Map<string, unknown> | Record<string, unknown>): SpecDepTodoProcess {
    const get = (k: string): unknown => (json instanceof Map ? json.get(k) : json[k]);
    return new SpecDepTodoProcess(
      String(get('process')),
      (get('owner') as string | undefined) ?? null,
      (get('status') as string | undefined) ?? null,
    );
  }
}

/** One todo as the double check reads it. */
export class SpecDepTodo {
  readonly ref: string;
  readonly status: string | null;
  readonly source: string | null;
  readonly changeItem: string | null;
  readonly body: string | null;
  readonly bodyType: string | null;
  /** Its `due` date, as written (the provider's expected availability). */
  readonly due: string | null;
  readonly file: string | null;
  readonly deleted: boolean;
  readonly processes: readonly SpecDepTodoProcess[];
  readonly members: readonly string[];
  /** Its title and description, as written (the candidates sync compares them). */
  readonly title: string | null;
  readonly description: string | null;
  /** Its group kind (`candidates`) and the product it belongs to, as written. */
  readonly groupKind: string | null;
  readonly product: string | null;
  /** The todos blocking it (`blocked_by`), as written. */
  readonly blockedBy: readonly string[];
  /** The todos it depends on inside its group (`dependencies`), as written. */
  readonly dependencies: readonly string[];
  /** The todo whose work filed it (`filed_by.todo`), as written. */
  readonly filedByTodo: string | null;

  constructor(p: {
    ref: string;
    status?: string | null;
    source?: string | null;
    changeItem?: string | null;
    body?: string | null;
    bodyType?: string | null;
    due?: string | null;
    file?: string | null;
    deleted?: boolean;
    processes?: readonly SpecDepTodoProcess[];
    members?: readonly string[];
    title?: string | null;
    description?: string | null;
    groupKind?: string | null;
    product?: string | null;
    blockedBy?: readonly string[];
    dependencies?: readonly string[];
    filedByTodo?: string | null;
  }) {
    this.ref = p.ref;
    this.status = p.status ?? null;
    this.source = p.source ?? null;
    this.changeItem = p.changeItem ?? null;
    this.body = p.body ?? null;
    this.bodyType = p.bodyType ?? null;
    this.due = p.due ?? null;
    this.file = p.file ?? null;
    this.deleted = p.deleted ?? false;
    this.processes = p.processes ?? [];
    this.members = p.members ?? [];
    this.title = p.title ?? null;
    this.description = p.description ?? null;
    this.groupKind = p.groupKind ?? null;
    this.product = p.product ?? null;
    this.blockedBy = p.blockedBy ?? [];
    this.dependencies = p.dependencies ?? [];
    this.filedByTodo = p.filedByTodo ?? null;
  }

  /** The quest part of `ref`. */
  get quest(): string {
    return this.ref.includes('/') ? this.ref.split('/')[0] : '';
  }

  /** Reads the snapshot form the conformance cases use. */
  static fromJson(json: Map<string, unknown> | Record<string, unknown>): SpecDepTodo {
    const get = (k: string): unknown => (json instanceof Map ? json.get(k) : json[k]);
    const list = (v: unknown): unknown[] => (Array.isArray(v) ? v : []);
    return new SpecDepTodo({
      ref: String(get('ref')),
      status: (get('status') as string | undefined) ?? null,
      source: (get('source') as string | undefined) ?? null,
      changeItem: (get('change_item') as string | undefined) ?? null,
      body: (get('body') as string | undefined) ?? null,
      bodyType: (get('body_type') as string | undefined) ?? null,
      due: (get('due') as string | undefined) ?? null,
      file: (get('file') as string | undefined) ?? null,
      deleted: get('deleted') === true,
      processes: list(get('processes')).map((p) =>
        SpecDepTodoProcess.fromJson(p as Map<string, unknown> | Record<string, unknown>),
      ),
      members: list(get('members')).map((m) => String(m)),
      title: (get('title') as string | undefined) ?? null,
      description: (get('description') as string | undefined) ?? null,
      groupKind: (get('group_kind') as string | undefined) ?? null,
      product: (get('product') as string | undefined) ?? null,
      blockedBy: list(get('blocked_by')).map((b) => String(b)),
      dependencies: list(get('dependencies')).map((b) => String(b)),
      filedByTodo: _filedByTodo(get('filed_by')),
    });
  }
}

/** `filed_by.todo` of a todo as written, or null. */
function _filedByTodo(v: unknown): string | null {
  const todo = v instanceof Map ? v.get('todo') : v !== null && typeof v === 'object' ? (v as Record<string, unknown>).todo : undefined;
  return todo === undefined || todo === null ? null : String(todo);
}

/** One finding of the double check. */
export class SpecDepCheckFinding {
  constructor(
    readonly code: SpecDepCheckCodeValue,
    readonly detail: string,
    readonly entry: string | null = null,
    readonly item: string | null = null,
    readonly todo: string | null = null,
    readonly side: string | null = null,
  ) {}

  /** The canonical JSON form (absent parts left out). */
  toJson(): Record<string, unknown> {
    const out: Record<string, unknown> = { code: this.code };
    if (this.entry !== null) out.entry = this.entry;
    if (this.item !== null) out.item = this.item;
    if (this.todo !== null) out.todo = this.todo;
    if (this.side !== null) out.side = this.side;
    out.detail = this.detail;
    return out;
  }
}

/** The result: the findings in check order. */
export class SpecDepCheckResult {
  constructor(readonly findings: readonly SpecDepCheckFinding[]) {}

  /** `clean` or `findings`. */
  get outcome(): string {
    return this.findings.length === 0 ? 'clean' : 'findings';
  }

  /** `{outcome, findings}`. */
  toJson(): Record<string, unknown> {
    return { outcome: this.outcome, findings: this.findings.map((f) => f.toJson()) };
  }
}

/** The media type of an interface extract (SOM §12.9). */
export const K_DEP_FRAGMENT_MEDIA_TYPE = 'application/vnd.tom.tomspecs.fragment+yaml';

/** The flow statuses of a filed todo at which the interface is agreed. */
export const K_DEP_AGREED_FLOW_STATUSES: readonly string[] = Object.freeze(['agreed', 'accepted']);

/** The todo statuses of an open todo. */
export const K_OPEN_TODO_STATUSES: readonly string[] = Object.freeze([
  'not-started',
  'in-progress',
  'blocked',
  'decision-needed',
  'failed',
  'waiting-for-repeat',
  'group',
]);

/**
 * The phase number a gate is followed by: `G<n>.1` stays in phase `n`, `G<n>`
 * and `G<n>.2` lead to `n + 1`; `GS`, `GE`, `GR` lead past every phase (9).
 * `null` for anything else.
 */
export function phaseAfterGate(gate: string): number | null {
  const g = gate.trim().toUpperCase();
  if (g === 'GS' || g === 'GE' || g === 'GR') return 9;
  const m = /^G([0-8])(?:\.([12]))?$/.exec(g);
  if (m === null) return null;
  const n = Number(m[1]);
  return m[2] === '1' ? n : n + 1;
}

function _phaseNumber(phase: string | null, fallback: number): number {
  const m = phase === null ? null : /[1-8]/.exec(phase);
  return m === null ? fallback : Number(m[0]);
}

/** The options of {@link checkDependencies}. */
export interface DepCheckOptions {
  todos: readonly SpecDepTodo[];
  unreadable?: readonly string[];
  otherReleases?: readonly SpecRelease[];
  excusedEntries?: ReadonlySet<string>;
  gate?: string | null;
  prmFile?: string | null;
  integrationAt?: ReadonlyMap<string, SpecDocument>;
}

/** Runs the double check of `release` against `options.todos`. */
export function checkDependencies(release: SpecRelease, options: DepCheckOptions): SpecDepCheckResult {
  return new _DepCheck(release, options).run(options.unreadable ?? []);
}

class _DepCheck {
  private readonly byRef = new Map<string, SpecDepTodo>();
  private readonly others: readonly SpecRelease[];
  private readonly excused: ReadonlySet<string>;
  private readonly gate: string | null;
  private readonly prmFile: string | null;
  private readonly integrationAt: ReadonlyMap<string, SpecDocument>;
  private iis: SpecDocument | null = null;
  private tree: SomMetaTree | null = null;
  private readonly out: SpecDepCheckFinding[] = [];

  constructor(
    private readonly r: SpecRelease,
    o: DepCheckOptions,
  ) {
    for (const t of o.todos) {
      const had = this.byRef.get(t.ref);
      if (had === undefined || (had.deleted && !t.deleted)) this.byRef.set(t.ref, t);
    }
    this.others = o.otherReleases ?? [];
    this.excused = o.excusedEntries ?? new Set();
    this.gate = o.gate ?? null;
    this.prmFile = o.prmFile ?? null;
    this.integrationAt = o.integrationAt ?? new Map();
    const iisName = r.set.nameOf('IIS');
    this.iis = iisName === null ? null : r.set.get(iisName);
    if (this.iis !== null) {
      const type = r.set.roots.find((t) => r.set.nameOf(t) === iisName) as string;
      this.tree = buildSomMetaTree(this.model, type);
    }
  }

  private get model(): SpecModel {
    return this.r.set.model;
  }

  private add(
    code: SpecDepCheckCodeValue,
    detail: string,
    p: { entry?: string | null; item?: string | null; todo?: string | null; side?: string | null } = {},
  ): void {
    this.out.push(
      new SpecDepCheckFinding(code, detail, p.entry ?? null, p.item ?? null, p.todo ?? null, p.side ?? null),
    );
  }

  private live(t: SpecDepTodo | undefined): t is SpecDepTodo {
    return t !== undefined && !t.deleted;
  }

  run(unreadable: readonly string[]): SpecDepCheckResult {
    for (const f of unreadable) {
      this.add(SpecDepCheckCode.todoFileUnreadable, `the todo file ${f} does not parse; its todos are not checked`, {
        todo: f,
      });
    }
    this.entries();
    this.orphans();
    this.addedMembers();
    this.missing();
    this.changeItems();
    return new SpecDepCheckResult(this.out);
  }

  // --- Dependency changes -------------------------------------------------

  private entryOfSource(source: string | null, of: SpecRelease | null = null): string | null {
    const rel = of ?? this.r;
    if (source === null || !source.startsWith('tomspecs:')) return null;
    const hash = source.lastIndexOf('#');
    if (hash < 0) return null;
    const file = source.substring('tomspecs:'.length, hash);
    const version = rel.release.version ?? '';
    const name = rel === this.r ? this.prmFile : null;
    const inRelease = file.includes(`/releases/${version}/`) || file.startsWith(`releases/${version}/`);
    const last = file.split('/').pop() as string;
    const named = name === null ? file.endsWith('.prm.tomspecs.yaml') : last === name;
    return inRelease && named ? source.substring(hash + 1) : null;
  }

  private entries(): void {
    for (const d of this.r.dependencyChanges) {
      if (d.status === 'cancelled') continue;
      const resolving = d.generated.filter((g) => this.live(this.byRef.get(g.todo ?? '')));
      for (const g of d.generated) {
        const t = this.byRef.get(g.todo ?? '');
        if (t !== undefined && t.deleted) {
          this.add(SpecDepCheckCode.depRefDeleted, `the generated todo ${g.todo} resolves to a deleted record`, {
            entry: d.id,
            todo: g.todo,
          });
        }
      }
      if (resolving.length === 0 && !this.excused.has(d.id)) {
        this.add(
          SpecDepCheckCode.depNotFiled,
          d.generated.length === 0
            ? 'no todo was filed for the dependency change'
            : `none of its generated todos (${d.generated.map((g) => g.todo).join(', ')}) resolves to a live record`,
          { entry: d.id },
        );
      }
      for (const g of resolving) {
        const t = this.byRef.get(g.todo ?? '') as SpecDepTodo;
        this.state(d, g, t);
        this.drift(d, t);
      }
      // An entry a later release needs is filed now and checked like the
      // others, but neither needed by nor counted for this release's gate.
      if (d.neededByOtherRelease(this.r.release.version ?? null)) continue;
      this.needed(d);
      this.available(d);
    }
  }

  private state(d: SpecDependencyChange, g: SpecGeneratedTodo, t: SpecDepTodo): void {
    const own = this.entryOfSource(t.source);
    if (own !== d.id && !this.sharedAccepted(d, t)) {
      this.add(
        SpecDepCheckCode.depStateMismatch,
        t.source === null
          ? 'the todo carries no source back to the entry'
          : `the todo's source ${t.source} names another entry, and no release of the product has that entry for the same interface`,
        { entry: d.id, todo: t.ref },
      );
    }
    if (g.status !== null && g.status !== t.status) {
      this.add(
        SpecDepCheckCode.depStateMismatch,
        `the entry records the status ${g.status}, the todo is ${t.status ?? '(none)'}`,
        { entry: d.id, todo: t.ref },
      );
    }
    if (g.flow !== null) {
      const at = g.flow.indexOf('@');
      const process = at < 0 ? g.flow : g.flow.substring(0, at);
      const owner = at < 0 ? null : g.flow.substring(at + 1);
      let entry: SpecDepTodoProcess | null = null;
      for (const p of t.processes) {
        const pOwner = p.owner ?? t.quest;
        if (p.process === process && (owner === null || pOwner === owner)) entry = p;
      }
      if (entry === null) {
        this.add(SpecDepCheckCode.depStateMismatch, `the entry records the flow ${g.flow}, the todo does not run it`, {
          entry: d.id,
          todo: t.ref,
        });
      } else if (g.flowStatus !== null && g.flowStatus !== entry.status) {
        this.add(
          SpecDepCheckCode.depStateMismatch,
          `the entry records the flow status ${g.flowStatus}, the todo's ${g.flow} is ${entry.status ?? '(none)'}`,
          { entry: d.id, todo: t.ref },
        );
      }
    }
  }

  private sharedAccepted(d: SpecDependencyChange, t: SpecDepTodo): boolean {
    for (const o of this.others) {
      const id = this.entryOfSource(t.source, o);
      if (id === null) continue;
      for (const od of o.dependencyChanges) {
        if (od.id === id && od.interface === d.interface) return this.driftOf(d, t) === null;
      }
    }
    return false;
  }

  /**
   * Whether the section at `path` differs between `a` and `b`: the semantic
   * diff (`specDiff`, inline marks read accepted) restricted to `path`. Two
   * documents that do not form a set differ.
   */
  private differs(a: SpecDocument, b: SpecDocument, path: string): boolean {
    try {
      return !specDiff(this.model, {
        from: new Map([['integration', a]]),
        to: new Map([['integration', b]]),
        path,
      }).isEmpty;
    } catch (e) {
      if (e instanceof SpecDiffRefusal) return true;
      throw e;
    }
  }

  private driftOf(d: SpecDependencyChange, t: SpecDepTodo): [string, string] | null {
    if (this.iis === null || t.body === null || t.bodyType !== K_DEP_FRAGMENT_MEDIA_TYPE) return null;
    let body: SpecDocument;
    let header: Map<string, string>;
    // The interface's own fragment: the first document of the body; the
    // fragments of other documents after it hold referenced entries only.
    const own = extractBodyDocuments(t.body)[0];
    try {
      body = decode(own, this.tree as SomMetaTree).document;
      header = _header(own);
    } catch (e) {
      return ['unknown', `the body is no interface extract that reads: ${e instanceof Error ? e.message : String(e)}`];
    }
    const path = header.get('path') ?? d.interface ?? '';
    // A body taken before extracts kept the items ahead of a kept one holds
    // the interface's item at an earlier position: placed back by its id.
    alignExtract(this.model, body, this.iis, path);
    if (!this.differs(body, this.iis, path)) return null;
    const commit = header.get('commit') ?? null;
    const at = commit === null ? undefined : this.integrationAt.get(commit);
    if (at === undefined) {
      return [
        'unknown',
        `the body differs from ${d.interface}; the section at the extract's commit ${commit ?? '(none)'} was not given, so the side is unknown`,
      ];
    }
    const ours = this.differs(at, this.iis, path);
    const theirs = this.differs(at, body, path);
    const side = ours && theirs ? 'both' : ours ? 'ours' : 'theirs';
    const detail =
      side === 'ours'
        ? `${d.interface} changed since the extract was taken; the body is to be refreshed (sent to the provider as a proposal)`
        : side === 'theirs'
          ? 'the provider edited the body: a proposal for our interface'
          : `both ${d.interface} and the body changed since the extract was taken`;
    return [side, detail];
  }

  private drift(d: SpecDependencyChange, t: SpecDepTodo): void {
    const drift = this.driftOf(d, t);
    if (drift === null) return;
    this.add(SpecDepCheckCode.depBodyDrift, drift[1], { entry: d.id, todo: t.ref, side: drift[0] });
  }

  private needed(d: SpecDependencyChange): void {
    const local = (c: string): string => (c.includes('#') ? (c.split('#').pop() as string) : c);
    const itemNeeds = (ref: string): boolean => {
      const i = this.r.item(local(ref));
      return i !== null && !K_LEFT_ITEM_STATUSES.includes(i.status as string);
    };
    const features = new Set<string>();
    for (const i of this.r.changeItems) {
      if (!K_LEFT_ITEM_STATUSES.includes(i.status as string)) for (const f of i.features) features.add(f);
    }
    const bp = this.r.blueprint;
    const bpIds = bp === null ? null : releaseRegistryIds(this.model, [bp]);
    const featureNeeds = (f: string): boolean => features.has(f) || (bpIds?.get('FPE')?.has(f) ?? false);
    const stageNeeds = (s: string): boolean => bpIds === null || (bpIds.get('STAGE')?.has(s) ?? false);
    const deferredNeeds = (x: string): boolean => bpIds === null || (bpIds.get('DFSCP')?.has(x) ?? false);
    const needed =
      d.neededByChangeItems.some(itemNeeds) ||
      d.neededByFeatures.some(featureNeeds) ||
      d.neededByStages.some(stageNeeds) ||
      d.neededByDeferred.some(deferredNeeds);
    if (!needed) {
      const message = 'no change item, feature, stage or deferred item needs the dependency change any more';
      this.add(SpecDepCheckCode.depUnneeded, message, {
        entry: d.id,
      });
    }
  }

  private isAvailable(d: SpecDependencyChange): boolean {
    return dependencyChangeAvailable(d, null);
  }

  private isAgreed(d: SpecDependencyChange): boolean {
    if (this.isAvailable(d)) return true;
    for (const g of d.generated) {
      const t = this.byRef.get(g.todo ?? '');
      if (!this.live(t)) continue;
      if (t.processes.some((p) => K_DEP_AGREED_FLOW_STATUSES.includes(p.status as string))) return true;
    }
    return false;
  }

  private needs(takers: string[]): string {
    return `${takers.join(', ')} ${takers.length === 1 ? 'needs' : 'need'}`;
  }

  private available(d: SpecDependencyChange): void {
    const local = (c: string): string => (c.includes('#') ? (c.split('#').pop() as string) : c);
    const takers = this.r.changeItems
      .filter(
        (i) =>
          K_TAKEN_ITEM_STATUSES.includes(i.status as string) &&
          (d.neededByChangeItems.some((c) => local(c) === i.id) ||
            i.features.some((f) => d.neededByFeatures.includes(f))),
      )
      .map((i) => i.id);
    if (takers.length === 0) return;
    const g = this.gate;
    if (g === null) {
      if (dependencyChangeAvailable(d, this.r.release.plannedRelease)) return;
      this.add(
        SpecDepCheckCode.depNotAvailable,
        `${this.needs(takers)} it; it is neither available nor planned available by the release (${this.r.release.plannedRelease ?? 'no planned release date'})`,
        { entry: d.id },
      );
      return;
    }
    const next = phaseAfterGate(g);
    if (next === null) return;
    const byContract = _phaseNumber(d.byContract, 4);
    const byImplementation = _phaseNumber(d.byImplementation, 7);
    if (byImplementation <= next && !this.isAvailable(d)) {
      this.add(
        SpecDepCheckCode.depNotAvailable,
        `${this.needs(takers)} it available before phase ${byImplementation}; at ${g} not every todo it filed is completed`,
        { entry: d.id },
      );
    } else if (byContract <= next && !this.isAgreed(d)) {
      this.add(
        SpecDepCheckCode.depNotAvailable,
        `${this.needs(takers)} it agreed before phase ${byContract}; at ${g} no todo it filed is agreed or accepted`,
        { entry: d.id },
      );
    }
  }

  private orphans(): void {
    const ids = new Set(this.r.dependencyChanges.map((d) => d.id));
    for (const t of this.byRef.values()) {
      if (t.deleted) continue;
      const id = this.entryOfSource(t.source);
      if (id !== null && !ids.has(id)) {
        this.add(SpecDepCheckCode.depOrphanTodo, `its source ${t.source} names ${id}, which the PRM does not have`, {
          entry: id,
          todo: t.ref,
        });
      }
    }
  }

  private addedMembers(): void {
    const listed = new Set<string>();
    for (const d of this.r.dependencyChanges) for (const g of d.generated) if (g.todo !== null) listed.add(g.todo);
    for (const d of this.r.dependencyChanges) {
      for (const g of d.generated) {
        const group = this.byRef.get(g.todo ?? '');
        if (group === undefined || group.deleted) continue;
        for (const m of group.members) {
          const ref = m.includes('/') ? m : `${group.quest}/${m}`;
          if (listed.has(ref)) continue;
          this.add(SpecDepCheckCode.depAddedTodo, `a member of the generated group ${group.ref} that no entry lists`, {
            entry: d.id,
            todo: ref,
          });
        }
      }
    }
  }

  private missing(): void {
    const doc = this.iis;
    if (doc === null) return;
    const providers = new Set(this.r.providers.map((p) => p.id));
    const list = 'IIS/externalInterfaces/EIE-INTE-LST';
    for (const item of doc.listItems(list)) {
      const form = `${item}/EIE-IDEN`;
      const provider = (doc.formField(form, 'provider') ?? '').trim();
      if (provider === '') continue;
      if ((doc.formField(form, 'providerOffersAsIs') ?? '') === 'true') continue;
      const covered = this.r.dependencyChanges.some(
        (d) =>
          d.status !== 'cancelled' &&
          d.interface !== null &&
          (d.interface === item || d.interface.startsWith(`${item}/`)),
      );
      if (covered) continue;
      this.add(
        SpecDepCheckCode.depMissing,
        providers.has(provider)
          ? `the interface uses ${provider} and has no dependency change; file one, or record that the provider offers it as is`
          : `the interface names the provider ${provider}, which the PRM's providers do not have`,
        { entry: item },
      );
    }
  }

  // --- Change items -------------------------------------------------------

  private changeItems(): void {
    const label = this.r.label;
    const naming = new Map<string, SpecDepTodo[]>();
    for (const t of this.byRef.values()) {
      if (t.deleted || t.changeItem === null) continue;
      const ci = t.changeItem;
      const hash = ci.indexOf('#');
      if (hash < 0 || ci.substring(0, hash) !== label) continue;
      const id = ci.substring(hash + 1);
      const i = this.r.item(id);
      if (i === null || K_LEFT_ITEM_STATUSES.includes(i.status as string)) {
        this.add(
          SpecDepCheckCode.ciTodoNotInSet,
          i === null
            ? `its change_item names ${id}, which the change set does not have`
            : `its change_item names ${id}, which is ${i.status}`,
          { item: id, todo: t.ref },
        );
        continue;
      }
      const list = naming.get(id) ?? [];
      list.push(t);
      naming.set(id, list);
    }
    for (const [id, todos] of naming) {
      if (todos.length < 2) continue;
      this.add(SpecDepCheckCode.ciTwoTodos, `named by ${todos.map((t) => t.ref).join(', ')}`, { item: id });
    }
    for (const i of this.r.changeItems) {
      if (K_LEFT_ITEM_STATUSES.includes(i.status as string)) continue;
      const ref = (i.todo ?? '').trim();
      const t = this.byRef.get(ref);
      if (ref === '' || !this.live(t)) {
        this.add(
          SpecDepCheckCode.ciNoTodo,
          ref === '' ? 'the item names no todo' : `its todo ${ref} does not resolve to a live record`,
          { item: i.id, todo: ref === '' ? null : ref },
        );
        continue;
      }
      if (K_TAKEN_ITEM_STATUSES.includes(i.status as string) && t.status === 'cancelled') {
        this.add(SpecDepCheckCode.ciStateMismatch, `the item is ${i.status}, its todo is cancelled`, {
          item: i.id,
          todo: ref,
        });
      } else if (i.status === 'delivered' && K_OPEN_TODO_STATUSES.includes(t.status as string)) {
        this.add(SpecDepCheckCode.ciStateMismatch, `the item is delivered, its todo is ${t.status}`, {
          item: i.id,
          todo: ref,
        });
      }
    }
  }
}

/** The `fragment:` header of an extract text, its scalar keys. */
function _header(text: string): Map<string, string> {
  const at = text.indexOf('\nfragment:');
  const start = text.startsWith('fragment:') ? 0 : at + 1;
  const out = new Map<string, string>();
  if (at < 0 && start !== 0) return out;
  const lines = text.substring(start).split('\n').slice(1);
  for (const line of lines) {
    if (!line.startsWith('  ')) break;
    const l = line.trim();
    const c = l.indexOf(':');
    if (c < 0) continue;
    let v = l.substring(c + 1).trim();
    if (v === 'null') continue;
    if (v.length >= 2 && v.startsWith('"') && v.endsWith('"')) v = v.substring(1, v.length - 1);
    out.set(l.substring(0, c), v);
  }
  return out;
}
