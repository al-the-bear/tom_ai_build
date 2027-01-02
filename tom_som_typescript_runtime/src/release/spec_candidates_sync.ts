/**
 * The specification's open scope in the candidates group
 * (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
 * :spec-candidates-sync`): the plan that keeps a product's candidates group
 * level with the Solution Blueprint's deferred features and the features of
 * its stage plan that are not delivered yet. A port of the Dart runtime's
 * `spec_candidates_sync.dart`; the conformance tier
 * `candidates_sync_cases.json` holds the two to one outcome.
 *
 * The sync computes; it writes nothing. The plan (format
 * `candidates-sync-plan/1.0`) is applied by the extension through its todo
 * writers (`tomAi_syncSpecTodos`).
 *
 * - **What becomes a candidate:** every deferred feature (`DFSCP`), and every
 *   feature of the stage plan (`FPE` with a target stage) whose target stage
 *   no released `PRM` delivered, that no released `PRM` delivered and that no
 *   release in work has in its scope: its delivery record lists the feature
 *   with another status than `Not in this release`.
 * - **A deferred feature that is a feature of the register** (its `feature`
 *   names it) is no candidate of its own while the feature is one: the
 *   feature's candidate carries the deferred item's text; delivered or in a
 *   release in work, it follows the feature. Linked to a feature outside the
 *   stage plan, it stays a candidate.
 * - **Groups:** one group per stage holding its features, one group for all
 *   deferred features, both inside the product's candidates group.
 * - **One way for the content:** a changed feature updates its candidate's
 *   title and description. A candidate with `change_item`, or inside a group
 *   with one, is taken and never touched.
 * - **Removed or delivered:** the candidate is cancelled with a note, never
 *   deleted.
 * - **Blocked:** the dependency changes of the product's releases (the
 *   `PRM`s' `DEPCH` entries, a withdrawn release's left out) that name a
 *   feature in `neededBy.features`, its target stage in `neededBy.stages` or
 *   a deferred item in `neededBy.deferred` block its candidate: the entry's
 *   generated todos (`generated`) that are still open go into `blocked_by`;
 *   an entry that names it but has no generated todo yet is the finding
 *   `unfiledDependency`.
 */

import { SpecDocument } from '../spec_document';
import { SpecModel } from '../spec_model';
import { SpecReflection } from '../spec_reflection';
import { effectiveListItemSectionId } from '../spec_section_id';
import { SpecDepTodo } from './spec_dep_check';
import { K_BLUEPRINT_ROOT_SECTION_ID, SpecRelease, splitReleaseList } from './spec_release';

/** The plan's format id. */
export const K_CANDIDATES_SYNC_PLAN_FORMAT = 'candidates-sync-plan';

/** The plan's format version. */
export const K_CANDIDATES_SYNC_PLAN_VERSION = '1.0';

/** The `$id` of the plan's JSON Schema (bundled with `tomspecs`). */
export const K_CANDIDATES_SYNC_PLAN_SCHEMA_ID =
  'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/' +
  'candidates-sync-plan/1.0/candidates-sync-plan.schema.json';

/** The candidate flow every synced candidate runs, `candidate@<product>`. */
export const K_CANDIDATE_FLOW = 'candidate';

/** The candidate flow's status a synced candidate is written at. */
export const K_CANDIDATE_FLOW_ACCEPTED = 'accepted';

/** The category of a synced candidate: a planned or deferred feature. */
export const K_CANDIDATE_CATEGORY_FEATURE = 'C';

/** The todo statuses at which a candidate is no longer the sync's to manage. */
export const K_CANDIDATE_CLOSED_STATUSES: readonly string[] = ['cancelled', 'completed'];

const FEATURE = 'FPE';
const STAGE = 'STAGE';
const DEFERRED = 'DFSCP';
const LIST_ITEM_SEGMENT = /-LST-[0-9]+$/;
const DEP_ENTRY = /^DEP-[1-9][0-9]*$/;

type Json = Record<string, unknown>;

function cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/**
 * The plan: the groups to make sure of, the candidates to create, update,
 * move and cancel, and what the sync could not resolve. Every list holds JSON
 * objects in the shape of the schema `candidates-sync-plan/1.0`.
 */
export class SpecCandidatesSyncPlan {
  constructor(
    readonly quest: string,
    readonly product: string,
    readonly blueprint: string,
    readonly idStem: string,
    readonly candidatesGroup: string | null,
    readonly releases: readonly string[],
    readonly ensureGroups: readonly Json[],
    readonly create: readonly Json[],
    readonly update: readonly Json[],
    readonly move: readonly Json[],
    readonly cancel: readonly Json[],
    readonly findings: readonly Json[],
  ) {}

  /** Whether the plan changes nothing: the candidates group is level. */
  get isEmpty(): boolean {
    return (
      this.ensureGroups.length === 0 &&
      this.create.length === 0 &&
      this.update.length === 0 &&
      this.move.length === 0 &&
      this.cancel.length === 0
    );
  }

  /** The plan file's JSON (`candidates-sync-plan/1.0`). */
  toJson(): Json {
    return {
      format: K_CANDIDATES_SYNC_PLAN_FORMAT,
      formatVersion: K_CANDIDATES_SYNC_PLAN_VERSION,
      quest: this.quest,
      product: this.product,
      blueprint: this.blueprint,
      idStem: this.idStem,
      candidatesGroup: this.candidatesGroup,
      releases: [...this.releases],
      ensureGroups: [...this.ensureGroups],
      create: [...this.create],
      update: [...this.update],
      move: [...this.move],
      cancel: [...this.cancel],
      findings: [...this.findings],
    };
  }
}

/**
 * The id stem of the candidates the sync files for `product`: the product
 * without a leading `tom_` and without other characters than letters and
 * digits, then `cand` (`tom_uam` → `uamcand`).
 */
export function candidatesSyncIdStem(product: string): string {
  let p = product;
  if (p.startsWith('tom_')) p = p.substring(4);
  return `${p.replace(/[^a-z0-9]/g, '')}cand`;
}

/** The file synced candidates and their groups are created in. */
export function candidatesFileOf(quest: string): string {
  return `candidates.${quest}.todo.yaml`;
}

/** The options of {@link planCandidatesSync}. */
export interface CandidatesSyncOptions {
  /** The product's quest; every candidate is created there. */
  quest: string;
  /** The product. */
  product: string;
  /** The Blueprint as a candidate's `source` names it. */
  blueprintSource: string;
  /**
   * The product's releases: those with status `released` count for the
   * stages and features they delivered, those in work for their scope, and
   * every one not withdrawn for its dependency changes.
   */
  releases?: readonly SpecRelease[];
  /** The snapshot of the quests' todos. */
  todos?: readonly SpecDepTodo[];
}

/** Plans the sync of the product's candidates group with `blueprint`. */
export function planCandidatesSync(
  blueprint: SpecDocument,
  model: SpecModel,
  options: CandidatesSyncOptions,
): SpecCandidatesSyncPlan {
  return new Sync(blueprint, model, options).run();
}

interface Item {
  kind: string;
  id: string;
  path: string;
  listId: string;
}

interface Wanted {
  kind: string;
  id: string;
  title: string;
  description: string | null;
  group: string;
  /** The dependency changes that need it, in the order found. */
  dependencies: Need[];
}

/**
 * A dependency change that needs a candidate: the entry as the findings name
 * it (`<product>@<version>#DEP-<n>`) and the todos filed for it.
 */
interface Need {
  label: string;
  todos: string[];
}

class Sync {
  readonly quest: string;
  readonly product: string;
  readonly bp: string;
  readonly releases: readonly SpecRelease[];
  readonly todos: readonly SpecDepTodo[];
  readonly file: string;
  readonly stem: string;
  readonly byRef = new Map<string, SpecDepTodo>();
  readonly parentOf = new Map<string, string>();
  readonly ensureGroups: Json[] = [];
  readonly create: Json[] = [];
  readonly update: Json[] = [];
  readonly move: Json[] = [];
  readonly cancel: Json[] = [];
  readonly findings: Json[] = [];

  constructor(
    readonly doc: SpecDocument,
    readonly model: SpecModel,
    o: CandidatesSyncOptions,
  ) {
    this.quest = o.quest;
    this.product = o.product;
    this.bp = o.blueprintSource;
    this.releases = o.releases ?? [];
    this.todos = o.todos ?? [];
    this.file = candidatesFileOf(this.quest);
    this.stem = candidatesSyncIdStem(this.product);
  }

  source(id: string): string {
    return `tomspecs:${this.bp}#${id}`;
  }

  run(): SpecCandidatesSyncPlan {
    const doc = this.doc;
    for (const t of this.todos) this.byRef.set(t.ref, t);
    for (const t of this.todos) {
      if (t.deleted) continue;
      for (const member of t.members) {
        const m = memberRef(t, member);
        if (!this.parentOf.has(m)) this.parentOf.set(m, t.ref);
      }
    }

    // --- The Blueprint.
    const items = this.items();
    const stages = items.filter((i) => i.kind === STAGE);
    const stageIds = new Set(stages.map((s) => s.id));
    const features = items.filter((i) => i.kind === FEATURE);
    const deferred = items.filter((i) => i.kind === DEFERRED);

    // --- What the released releases delivered.
    const used: string[] = [];
    const deliveredStages = new Map<string, string>();
    const deliveredFeatures = new Map<string, string>();
    const putIfAbsent = (m: Map<string, string>, k: string, v: string): void => {
      if (!m.has(k)) m.set(k, v);
    };
    for (const r of this.releases) {
      if (r.release.status !== 'released' || r.release.product !== this.product) continue;
      const label = r.label;
      used.push(label);
      for (const s of r.deliveryRecord.stagesDelivered) putIfAbsent(deliveredStages, s, label);
      for (const f of r.deliveryRecord.featureStatus) {
        if (f.feature !== null && f.status?.toLowerCase() === 'delivered') {
          putIfAbsent(deliveredFeatures, f.feature, label);
        }
      }
      const deliveredItems = new Set<string>();
      for (const i of r.deliveryRecord.items) {
        if (i.delivered === true && i.changeItem !== null) deliveredItems.add(i.changeItem);
      }
      for (const i of r.changeItems) {
        if (i.status !== 'delivered' && !deliveredItems.has(i.id)) continue;
        for (const f of i.features) putIfAbsent(deliveredFeatures, f, label);
      }
    }
    // What a release in work has in its scope: every feature its delivery
    // record lists with another status than `Not in this release`.
    const inWorkFeatures = new Map<string, string>();
    for (const r of this.releases) {
      if (r.release.status !== 'inWork' || r.release.product !== this.product) continue;
      for (const f of r.deliveryRecord.featureStatus) {
        const status = (f.status ?? '').toLowerCase().replace(/[^a-z]/g, '');
        if (f.feature !== null && status !== '' && status !== 'notinthisrelease') {
          putIfAbsent(inWorkFeatures, f.feature, r.label);
        }
      }
    }

    // --- The dependency changes of the product's releases, by what they
    // name in `neededBy`.
    const needsFeature = new Map<string, Need[]>();
    const needsStage = new Map<string, Need[]>();
    const needsDeferred = new Map<string, Need[]>();
    const needs = (m: Map<string, Need[]>, id: string, n: Need): void => {
      let l = m.get(id);
      if (l === undefined) {
        l = [];
        m.set(id, l);
      }
      l.push(n);
    };
    for (const r of this.releases) {
      if (r.release.status === 'withdrawn' || r.release.product !== this.product) continue;
      for (const d of r.dependencyChanges) {
        const n: Need = {
          label: `${r.label}#${d.id}`,
          todos: d.generated.filter((g) => g.todo !== null).map((g) => g.todo as string),
        };
        for (const f of d.neededByFeatures) needs(needsFeature, f, n);
        for (const st of d.neededByStages) needs(needsStage, st, n);
        for (const x of d.neededByDeferred) needs(needsDeferred, x, n);
      }
    }
    const merged = (a: readonly Need[], b: readonly Need[]): Need[] => {
      const out: Need[] = [];
      for (const n of [...a, ...b]) {
        if (!out.some((o) => o.label === n.label)) out.push(n);
      }
      return out;
    };

    // --- The candidates the specification asks for, and why the others are
    // not.
    const wanted: Wanted[] = [];
    const notWanted = new Map<string, string>();
    const stageTitles = new Map<string, string>();
    const includedIn = new Map<string, string>();
    for (const s of stages) {
      stageTitles.set(s.id, doc.headline(s.path) ?? this.field(s.path, 'name') ?? s.id);
      for (const f of splitReleaseList(this.field(s.path, 'includedFeatures'))) {
        putIfAbsent(includedIn, f, s.id);
      }
    }
    for (const f of features) {
      const target = this.field(f.path, 'targetStage') ?? includedIn.get(f.id) ?? null;
      if (target === null) {
        notWanted.set(f.id, 'it is no longer in the stage plan');
        continue;
      }
      const stageDelivered = deliveredStages.get(target) ?? null;
      const featureDelivered = deliveredFeatures.get(f.id) ?? null;
      if (featureDelivered !== null || stageDelivered !== null) {
        notWanted.set(f.id, `it was delivered by ${featureDelivered ?? stageDelivered}`);
        continue;
      }
      const inWork = inWorkFeatures.get(f.id);
      if (inWork !== undefined) {
        notWanted.set(f.id, `it is in the scope of ${inWork}, in work`);
        continue;
      }
      if (!stageIds.has(target)) {
        this.finding('unknownStage', `the target stage ${target} names no stage of the stage plan`, f.id);
      }
      wanted.push({
        kind: 'feature',
        id: f.id,
        title: doc.headline(f.path) ?? this.field(f.path, 'name') ?? f.id,
        description: this.field(f.path, 'featureDescription'),
        group: `stage/${target}`,
        dependencies: merged(needsFeature.get(f.id) ?? [], needsStage.get(target) ?? []),
      });
    }
    const featureIds = new Set(features.map((f) => f.id));
    for (const d of deferred) {
      const delivered = deliveredFeatures.get(d.id) ?? null;
      if (delivered !== null) {
        notWanted.set(d.id, `it was delivered by ${delivered}`);
        continue;
      }
      const text = this.field(d.path, 'itemDescription');
      const linked = this.field(d.path, 'feature');
      if (linked !== null && !featureIds.has(linked)) {
        this.finding('unknownFeature', `the deferred item names ${linked}, no feature of the register`, d.id);
      } else if (linked !== null) {
        const i = wanted.findIndex((w) => w.id === linked);
        if (i >= 0) {
          // One candidate: the feature's, carrying the deferred item.
          const w = wanted[i];
          const deferredText = this.deferredDescription(d.path, text);
          const parts: string[] = [];
          if (w.description !== null) parts.push(w.description);
          if (deferredText !== null) parts.push(`Deferred item ${d.id}: ${deferredText}`);
          wanted[i] = {
            kind: w.kind,
            id: w.id,
            title: w.title,
            description: parts.join('\n\n'),
            group: w.group,
            dependencies: merged(w.dependencies, needsDeferred.get(d.id) ?? []),
          };
          notWanted.set(d.id, `it is the feature ${linked}, whose candidate it is`);
          continue;
        }
        const why = notWanted.get(linked);
        if (why !== undefined && !why.startsWith('it is no longer')) {
          notWanted.set(d.id, `it is the feature ${linked}: ${why}`);
          continue;
        }
      }
      wanted.push({
        kind: 'deferred',
        id: d.id,
        title: doc.headline(d.path) ?? (text === null ? null : text.split('\n')[0].trim()) ?? d.id,
        description: this.deferredDescription(d.path, text),
        group: 'deferred',
        dependencies: [...(needsDeferred.get(d.id) ?? [])],
      });
    }
    const deferredListId = deferred.length === 0 ? null : deferred[0].listId;

    // --- The todos the sync owns: this product's, filed from a Blueprint.
    const owned = new Map<string, SpecDepTodo[]>();
    for (const t of this.todos) {
      if (t.deleted || t.quest !== this.quest || t.product !== this.product) continue;
      const id = this.fragmentOf(t.source);
      if (id === null) continue;
      let l = owned.get(id);
      if (l === undefined) {
        l = [];
        owned.set(id, l);
      }
      l.push(t);
    }
    for (const l of owned.values()) l.sort((a, b) => cmp(a.ref, b.ref));

    let candidatesGroup: string | null = null;
    for (const t of [...this.todos].sort((a, b) => cmp(a.ref, b.ref))) {
      if (t.deleted || t.groupKind !== 'candidates' || t.product !== this.product) continue;
      if (K_CANDIDATE_CLOSED_STATUSES.includes(t.status ?? '')) continue;
      candidatesGroup = t.ref;
      break;
    }

    const find = (id: string): { live: SpecDepTodo | null; taken: boolean } => {
      let live: SpecDepTodo | null = null;
      let taken = false;
      for (const t of owned.get(id) ?? []) {
        if (t.status === 'cancelled') continue;
        if (this.isTaken(t) || t.status === 'completed') {
          taken = true;
          continue;
        }
        if (live === null) {
          live = t;
        } else {
          this.finding(
            'duplicateCandidate',
            `${t.ref} is a second candidate of ${id} beside ${live.ref}; only ${live.ref} is kept level`,
            id,
            t.ref,
          );
        }
      }
      return { live: taken ? null : live, taken };
    };

    // --- The groups.
    const groupRefs = new Map<string, string>();
    const groupsNeeded: string[] = [];
    const managed = new Map<Wanted, SpecDepTodo | null>();
    for (const w of wanted) {
      const f = find(w.id);
      if (f.taken) continue;
      managed.set(w, f.live);
      if (!groupsNeeded.includes(w.group)) groupsNeeded.push(w.group);
    }
    const candidatesKey = candidatesGroup ?? 'candidates';
    if (candidatesGroup === null && managed.size > 0) {
      this.ensureGroups.push({
        key: 'candidates',
        kind: 'candidates',
        quest: this.quest,
        file: this.file,
        stem: this.stem,
        title: `Candidates of ${this.product}`,
        product: this.product,
      });
    }
    const orderedGroups: string[] = [
      ...stages.filter((s) => groupsNeeded.includes(`stage/${s.id}`)).map((s) => `stage/${s.id}`),
      ...groupsNeeded.filter((g) => g.startsWith('stage/') && !stageIds.has(g.substring(6))),
      ...(groupsNeeded.includes('deferred') ? ['deferred'] : []),
    ];
    for (const key of orderedGroups) {
      const isDeferred = key === 'deferred';
      const id = isDeferred ? (deferredListId as string) : key.substring(6);
      const title = isDeferred ? 'Deferred features' : `Stage ${stageTitles.get(id) ?? id}`;
      const description = isDeferred
        ? 'The deferred features of the Solution Blueprint.'
        : `The open features of stage ${id} of the Solution Blueprint.`;
      const live = find(id).live;
      if (live !== null) {
        groupRefs.set(key, live.ref);
        this.updateTodo(live, { title, description, source: this.source(id) }, id);
        if ((this.parentOf.get(live.ref) ?? null) !== candidatesGroup) {
          this.moveTodo(live, candidatesKey, id);
        }
        continue;
      }
      groupRefs.set(key, key);
      this.ensureGroups.push({
        key,
        kind: isDeferred ? 'deferred' : 'stage',
        quest: this.quest,
        file: this.file,
        stem: this.stem,
        title,
        description,
        source: this.source(id),
        product: this.product,
        group: candidatesKey,
      });
    }

    // --- The candidates.
    for (const [w, live] of managed) {
      const blockers = this.blockers(w);
      const group = groupRefs.get(w.group) as string;
      if (live === null) {
        this.create.push({
          key: `${w.kind}/${w.id}`,
          kind: w.kind,
          item: w.id,
          quest: this.quest,
          file: this.file,
          stem: this.stem,
          title: w.title,
          ...(w.description !== null ? { description: w.description } : {}),
          source: this.source(w.id),
          product: this.product,
          category: K_CANDIDATE_CATEGORY_FEATURE,
          group,
          status: blockers.length === 0 ? 'not-started' : 'blocked',
          ...(blockers.length > 0 ? { blocked_by: blockers } : {}),
          processes: [{ process: K_CANDIDATE_FLOW, owner: this.product, status: K_CANDIDATE_FLOW_ACCEPTED }],
        });
        continue;
      }
      const fields: Json = { title: w.title, description: w.description, source: this.source(w.id) };
      const had = live.blockedBy.map((b) => this.local(b)).sort(cmp);
      if (!sameList(had, blockers)) fields.blocked_by = blockers;
      if (blockers.length > 0 && live.status === 'not-started') {
        fields.status = 'blocked';
      } else if (blockers.length === 0 && live.status === 'blocked') {
        fields.status = 'not-started';
      }
      this.updateTodo(live, fields, w.id);
      if ((this.parentOf.get(live.ref) ?? null) !== group) this.moveTodo(live, group, w.id);
    }

    // --- What the specification no longer asks for.
    const wantedIds = new Set<string>([
      ...[...managed.keys()].map((w) => w.id),
      ...orderedGroups.map((g) => (g === 'deferred' ? (deferredListId as string) : g.substring(6))),
    ]);
    const cancelled = new Set<string>();
    const leftOver: SpecDepTodo[] = [];
    for (const [id, list] of owned) {
      if (wantedIds.has(id)) continue;
      for (const t of list) {
        if (this.isTaken(t) || K_CANDIDATE_CLOSED_STATUSES.includes(t.status ?? '')) continue;
        if (t.status === 'group') {
          leftOver.push(t);
          continue;
        }
        cancelled.add(t.ref);
        const why = notWanted.get(id);
        this.cancel.push({
          todo: t.ref,
          quest: this.quest,
          file: t.file ?? this.file,
          source: t.source,
          kind: 'candidate',
          item: id,
          note:
            why !== undefined
              ? `Cancelled by the candidates sync: ${why}.`
              : 'Cancelled by the candidates sync: it was removed from the specification.',
        });
      }
    }
    for (const g of leftOver) {
      const open = g.members.map((m) => memberRef(g, m)).some((m) => {
        if (cancelled.has(m)) return false;
        if (this.move.some((x) => x.todo === m)) return false;
        const t = this.byRef.get(m);
        return t !== undefined && !t.deleted && !K_CANDIDATE_CLOSED_STATUSES.includes(t.status ?? '');
      });
      if (open) continue;
      const id = this.fragmentOf(g.source) as string;
      this.cancel.push({
        todo: g.ref,
        quest: this.quest,
        file: g.file ?? this.file,
        source: g.source,
        kind: 'group',
        item: id,
        note: `Cancelled by the candidates sync: no open feature of ${id} is left.`,
      });
    }

    const byTodo = (a: Json, b: Json): number => cmp(String(a.todo), String(b.todo));
    this.update.sort(byTodo);
    this.move.sort(byTodo);
    this.cancel.sort(byTodo);
    return new SpecCandidatesSyncPlan(
      this.quest,
      this.product,
      this.bp,
      this.stem,
      candidatesGroup,
      used,
      this.ensureGroups,
      this.create,
      this.update,
      this.move,
      this.cancel,
      this.findings,
    );
  }

  /** The feature register, stage plan and deferred list of the Blueprint root, in document order. */
  items(): Item[] {
    const refl = new SpecReflection(this.model);
    const out: Item[] = [];
    for (const listPath of Array.from(this.doc.listPaths).sort(cmp)) {
      // The Blueprint's own lists; a file holding another root too (a detail
      // document's copy) never doubles a feature.
      if (!listPath.startsWith(`${K_BLUEPRINT_ROOT_SECTION_ID}/`)) continue;
      const field = refl.resolve(listPath)?.field ?? null;
      const items = this.doc.listItems(listPath);
      const listId = listPath.split('/').pop() as string;
      for (let i = 0; i < items.length; i++) {
        const kind = refl.resolve(items[i])?.targetClass?.sectionId ?? null;
        if (kind !== FEATURE && kind !== STAGE && kind !== DEFERRED) continue;
        const id = effectiveListItemSectionId(
          this.doc.itemSectionId(items[i]),
          field?.sectionIdPattern ?? null,
          i + 1,
          field?.name ?? listId,
        );
        out.push({ kind, id, path: items[i], listId });
      }
    }
    return out;
  }

  /** The first non-empty value of the form field `name` in a form of the item. */
  field(item: string, name: string): string | null {
    const forms = Array.from(this.doc.formPaths)
      .filter(
        (f) =>
          f.startsWith(`${item}/`) &&
          !f
            .substring(item.length + 1)
            .split('/')
            .some((s) => LIST_ITEM_SEGMENT.test(s)),
      )
      .sort(cmp);
    for (const f of forms) {
      const v = this.doc.formField(f, name)?.trim() ?? null;
      if (v !== null && v !== '') return v;
    }
    return null;
  }

  deferredDescription(path: string, text: string | null): string | null {
    const lines: string[] = [];
    if (text !== null) lines.push(text);
    const phase = this.field(path, 'targetPhase');
    if (phase !== null) lines.push(`Target phase: ${phase}`);
    const reason = this.field(path, 'deferralReason');
    if (reason !== null) lines.push(`Deferral reason: ${reason}`);
    return lines.length === 0 ? null : lines.join('\n\n');
  }

  /**
   * The open generated todos of the dependency changes that need `w`, as
   * `blocked_by` names them; an entry no todo was filed for yet is a
   * finding. A generated todo the snapshot does not hold blocks nothing (the
   * dependency check reports it).
   */
  blockers(w: Wanted): string[] {
    const out = new Set<string>();
    for (const dep of w.dependencies) {
      if (dep.todos.length === 0) {
        this.finding('unfiledDependency', `the dependency change ${dep.label} has no generated todo yet`, w.id);
        continue;
      }
      for (const ref of dep.todos) {
        const t = this.byRef.get(ref);
        if (t === undefined || t.deleted) continue;
        if (K_CANDIDATE_CLOSED_STATUSES.includes(t.status ?? '')) continue;
        out.add(this.local(t.ref));
      }
    }
    return [...out].sort(cmp);
  }

  local(ref: string): string {
    return ref.startsWith(`${this.quest}/`) ? ref.substring(this.quest.length + 1) : ref;
  }

  isTaken(t: SpecDepTodo): boolean {
    const seen = new Set<string>();
    let at: SpecDepTodo | null = t;
    while (at !== null && !seen.has(at.ref)) {
      seen.add(at.ref);
      if (at.changeItem !== null) return true;
      const parent = this.parentOf.get(at.ref);
      at = parent === undefined ? null : (this.byRef.get(parent) ?? null);
    }
    return false;
  }

  fragmentOf(source: string | null): string | null {
    if (source === null || !source.startsWith('tomspecs:')) return null;
    const hash = source.lastIndexOf('#');
    if (hash < 0) return null;
    const id = source.substring(hash + 1);
    return id === '' || DEP_ENTRY.test(id) ? null : id;
  }

  updateTodo(t: SpecDepTodo, wantedFields: Json, id: string): void {
    const changed: Json = {};
    let any = false;
    for (const [key, value] of Object.entries(wantedFields)) {
      const had =
        key === 'title'
          ? t.title
          : key === 'description'
            ? t.description
            : key === 'source'
              ? t.source
              : key === 'status'
                ? t.status
                : null;
      if (key === 'blocked_by' || key === 'status' || had !== value) {
        changed[key] = value;
        any = true;
      }
    }
    if (!any) return;
    this.update.push({
      todo: t.ref,
      quest: this.quest,
      file: t.file ?? this.file,
      source: this.source(id),
      item: id,
      fields: changed,
    });
  }

  moveTodo(t: SpecDepTodo, to: string, id: string): void {
    this.move.push({
      todo: t.ref,
      quest: this.quest,
      file: t.file ?? this.file,
      source: this.source(id),
      item: id,
      from: this.parentOf.get(t.ref) ?? null,
      to,
    });
  }

  finding(code: string, detail: string, item: string | null = null, todo: string | null = null): void {
    const f: Json = {
      code,
      ...(item !== null ? { item } : {}),
      ...(todo !== null ? { todo } : {}),
      detail,
    };
    if (this.findings.some((x) => sameFlat(x, f))) return;
    this.findings.push(f);
  }
}

/** A member `m` of the group `g` as `<quest>/<id>`: a todo file names a member of the group's own quest by its id alone. */
function memberRef(g: SpecDepTodo, m: string): string {
  return m.includes('/') ? m : `${g.quest}/${m}`;
}

function sameList(a: readonly string[], b: readonly string[]): boolean {
  return a.length === b.length && a.every((x, i) => x === b[i]);
}

function sameFlat(a: Json, b: Json): boolean {
  const ka = Object.keys(a);
  return ka.length === Object.keys(b).length && ka.every((k) => a[k] === b[k]);
}
