'use strict';

/**
 * The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-UPD;
 * `tomspecs :spec-dep-update`): what is to be filed for the release document
 * `PRM`'s dependency changes, the back-sync of the todos already filed, the
 * double check, the planning state written into the entries, and the
 * proposals for a person. A port of the Dart runtime's `spec_dep_update.dart`
 * (by way of the TypeScript runtime's `release/spec_dep_update.ts`); the
 * conformance tier `dep_update_cases.json` holds the ports to one outcome.
 *
 * The update computes; it writes nothing but the `PRM`'s dependency changes,
 * and those only through {@link SpecDepUpdateResult#writeTo}. The todo side
 * is a plan (format `dependency-update-plan/1.0`) the extension applies, and
 * its record of what it created comes back through
 * {@link applyDependencyUpdate}.
 *
 * The round end and the release report read {@link specPlanningWrites} from
 * here: which changes of the dependency changes are planning writes the
 * update makes on its own, never a change of the specification.
 */

const { SpecDocument } = require('../spec_document');
const { SpecDocumentSet } = require('../spec_document_set');
const {
  K_DEP_FRAGMENT_MEDIA_TYPE,
  SpecDepCheckCode,
  checkDependencies,
} = require('./spec_dep_check');
const { SpecRelease, splitReleaseList } = require('./spec_release');
const { K_LEFT_ITEM_STATUSES } = require('./spec_release_checks');

/** The plan's format id. */
const K_DEP_UPDATE_PLAN_FORMAT = 'dependency-update-plan';

/** The plan's format version. */
const K_DEP_UPDATE_PLAN_VERSION = '1.0';

/** The `$id` of the plan's JSON Schema (bundled with `tomspecs`). */
const K_DEP_UPDATE_PLAN_SCHEMA_ID =
  'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/' +
  'dependency-update-plan/1.0/dependency-update-plan.schema.json';

/** The format id of the extension's record of what it created. */
const K_DEP_UPDATE_APPLIED_FORMAT = 'dependency-update-applied';

/** The owner's tracking flow, `tracking@<owner quest>`, on every filed todo. */
const K_DEP_TRACKING_FLOW = 'tracking';

/** The events every filed todo raises the dependency update on. */
const K_DEP_UPDATE_ON_EVENT = Object.freeze([
  { when: 'status', action: 'dependency_update' },
  { when: 'flow', action: 'dependency_update' },
  { when: 'member_added', action: 'dependency_update' },
]);

/** The media type of the release document's dependency changes (`DEPCH`). */
const K_DEP_CHANGES_MEDIA_TYPE = 'application/vnd.tom.tomspecs.dependency-changes+yaml';

/**
 * The places of a dependency change entry the dependency update writes on its
 * own (planning state, dependency change 1.2), as JSON Pointers into the
 * entry. A change confined to them is a planning write, never a change of the
 * specification ({@link specPlanningWrites}).
 */
const K_DEP_PLANNING_PLACES = Object.freeze([
  '/spec/generated',
  '/spec/state',
  '/spec/plannedAvailability',
  '/spec/providerRelease',
  '/spec/providerReleaseStatus',
]);

/**
 * The planning writes among `changes`, the changes of an embedded value of the
 * content `def`: by index, the changes of every entry of the dependency
 * changes whose changes are all at or below a {@link K_DEP_PLANNING_PLACES}
 * place — the entry's other fields unchanged. Empty for any other value.
 */
function specPlanningWrites(def, changes) {
  const out = new Set();
  if (def === null || def.mediaType !== K_DEP_CHANGES_MEDIA_TYPE) return out;
  const atPlace = (pointer) => K_DEP_PLANNING_PLACES.some((p) => pointer === p || pointer.startsWith(`${p}/`));
  const byEntry = new Map();
  const mixed = new Set();
  changes.forEach((c, i) => {
    if (c.key === null) return;
    const l = byEntry.get(c.key) ?? [];
    l.push(i);
    byEntry.set(c.key, l);
    if (!atPlace(c.pointer)) mixed.add(c.key);
  });
  for (const [key, idx] of byEntry) {
    if (!mixed.has(key)) for (const i of idx) out.add(i);
  }
  return out;
}

/** The entry states (`spec.state`, dependency change 1.2). */
const K_DEP_ENTRY_STATES = Object.freeze([
  'to-file',
  'filed',
  'accepted',
  'agreed',
  'in-work',
  'available',
  'refused',
  'withdrawn',
]);

/** The entry states at which the interface is agreed. */
const K_DEP_AGREED_STATES = Object.freeze(['agreed', 'in-work', 'available']);

/**
 * The tracking flow's status for an entry state (`tracking.flow.yaml`: filed,
 * accepted, in-work, delivered, refused, withdrawn). `to-file` has none.
 */
const K_DEP_TRACKING_STATUS_OF_STATE = Object.freeze({
  filed: 'filed',
  accepted: 'accepted',
  agreed: 'accepted',
  'in-work': 'in-work',
  available: 'delivered',
  refused: 'refused',
  withdrawn: 'withdrawn',
});

/**
 * The tracking flow of a group shared by several entries, from the tracking
 * statuses of the entries its members serve (the Dart reference's
 * `depGroupTrackingStatus`); null for none.
 */
function depGroupTrackingStatus(statuses) {
  const all = [...statuses];
  if (all.length === 0) return null;
  const open = all.filter((s) => s !== 'withdrawn');
  if (open.length === 0) return 'withdrawn';
  if (open.every((s) => s === 'refused')) return 'refused';
  if (open.every((s) => s === 'delivered' || s === 'refused')) return 'delivered';
  if (open.some((s) => s === 'in-work' || s === 'delivered')) return 'in-work';
  if (open.includes('accepted')) return 'accepted';
  return 'filed';
}

/** The flow statuses that refuse a filed todo. */
const K_DEP_REFUSED_FLOW_STATUSES = Object.freeze(['refused', 'rejected']);

/** The negotiation's end statuses whose interface is a proposal. */
const K_DEP_NEGOTIATION_OUTCOMES = Object.freeze(['agreed', 'modified']);

/** The proposal kinds. */
const SpecDepProposalKind = Object.freeze({
  INTERFACE_CHANGED: 'interfaceChanged',
  NEGOTIATION_OUTCOME: 'negotiationOutcome',
  BODY_REFRESH: 'bodyRefresh',
  MEMBER_ADDED: 'memberAdded',
  TODO_DELETED: 'todoDeleted',
});

/**
 * The update refused, nothing written: `code` `embeddedParse` (the dependency
 * changes do not read), `embeddedSchema` (they read as no list) or
 * `appliedInvalid` (the applied record is malformed).
 */
class SpecDepUpdateRefusal extends Error {
  constructor(code, message) {
    super(message);
    this.name = 'SpecDepUpdateRefusal';
    this.code = code;
  }
}

/** The plan (`dependency-update-plan/1.0`). */
class SpecDepUpdatePlan {
  constructor(release, prm, ownerQuest, idStem, create, update, place, proposals, messages, derived, prmWrites, check) {
    this.release = release;
    this.prm = prm;
    this.ownerQuest = ownerQuest;
    this.idStem = idStem;
    this.create = create;
    this.update = update;
    this.place = place;
    this.proposals = proposals;
    this.messages = messages;
    this.derived = derived;
    this.prmWrites = prmWrites;
    this.check = check;
  }

  /** The plan file's JSON. */
  toJson() {
    return {
      format: K_DEP_UPDATE_PLAN_FORMAT,
      formatVersion: K_DEP_UPDATE_PLAN_VERSION,
      release: this.release,
      prm: this.prm,
      ownerQuest: this.ownerQuest,
      idStem: this.idStem,
      create: this.create,
      update: this.update,
      place: this.place,
      proposals: this.proposals,
      messages: this.messages,
      derived: this.derived,
      prmWrites: this.prmWrites,
      check: this.check.toJson(),
    };
  }
}

/** The plan and the dependency changes as they are to be written. */
class SpecDepUpdateResult {
  constructor(plan, entries, path) {
    this.plan = plan;
    this.entries = entries;
    this.path = path;
  }

  /** Whether the run changes the `PRM`. */
  get changesPrm() {
    return this.plan.prmWrites.length > 0;
  }

  /**
   * Writes the entries into `prm` with `setEmbedded` (no change marks);
   * nothing when unchanged. `schemas` defaults to the bundled copies.
   */
  writeTo(prm, model, schemas = null) {
    if (!this.changesPrm) return;
    prm.setEmbedded(this.path, this.entries, schemas === null ? { model } : { model, schemas });
  }
}

/** The id stem of the todos filed for `release` (`tom_uam@1.1.0` → `uamdep110`). */
function depUpdateIdStem(release) {
  let product = release.release.product ?? 'product';
  if (product.startsWith('tom_')) product = product.substring(4);
  product = product.replace(/[^a-z0-9]/g, '');
  const digits = (release.release.version ?? '').replace(/[^0-9]/g, '');
  return `${product}dep${digits}`;
}

/**
 * Plans the dependency update of `release` (a {@link SpecRelease}). Options:
 * `todos` (the {@link SpecDepTodo} snapshot), `ownerQuest`, `prmSource` (the
 * `PRM`'s workspace path), `interfaceBodies` (entry → the interface extract),
 * `providerReleases` (provider release → its status), `phaseDates`
 * (`phase<n>` → date), and the double check's `unreadable`,
 * `otherReleases`, `excusedEntries`, `gate`, `integrationAt`. Throws a
 * {@link SpecDepUpdateRefusal} when the dependency changes do not read.
 */
function planDependencyUpdate(release, o) {
  _refuseUnreadable(release);
  const u = new _Update(release, o, new Map());
  const entries = u.backSync();
  u.fileTodos();
  return u.finish(entries);
}

/**
 * Writes the extension's applied record (`dependency-update-applied`: the
 * todos it created, each naming its entry and todo) into `generated`, then
 * plans as {@link planDependencyUpdate} does.
 */
function applyDependencyUpdate(release, applied, o) {
  _refuseUnreadable(release);
  if (applied === null || typeof applied !== 'object' || applied.format !== K_DEP_UPDATE_APPLIED_FORMAT) {
    throw new SpecDepUpdateRefusal(
      'appliedInvalid',
      `the applied record is no ${K_DEP_UPDATE_APPLIED_FORMAT} record`,
    );
  }
  const ids = new Set(release.dependencyChanges.map((d) => d.id));
  const byEntry = new Map();
  const created = Array.isArray(applied.created) ? applied.created : [];
  for (const m of created) {
    if (m === null || typeof m !== 'object' || typeof m.entry !== 'string' || typeof m.todo !== 'string') {
      throw new SpecDepUpdateRefusal('appliedInvalid', 'every created todo names its entry and its todo');
    }
    if (!ids.has(m.entry)) {
      throw new SpecDepUpdateRefusal(
        'appliedInvalid',
        `the applied record names ${m.entry}, which the PRM does not have`,
      );
    }
    const item = { todo: m.todo };
    if (m.flow !== undefined && m.flow !== null) item.flow = m.flow;
    if (m.flowStatus !== undefined && m.flowStatus !== null) item.flowStatus = m.flowStatus;
    if (m.status !== undefined && m.status !== null) item.status = m.status;
    const list = byEntry.get(m.entry) ?? [];
    list.push(item);
    byEntry.set(m.entry, list);
  }
  const u = new _Update(release, o, byEntry);
  const entries = u.backSync();
  u.fileTodos();
  return u.finish(entries);
}

function _refuseUnreadable(release) {
  const error = release.dependencyChangesError;
  if (error !== null && error !== undefined) {
    throw new SpecDepUpdateRefusal(
      error,
      `the dependency changes (${release.dependencyChangesPath}) do not read ` +
        'as YAML; nothing is written until a person repairs the block',
    );
  }
  // A block that reads, but as no list, holds no entry the update could
  // rewrite without losing what a person wrote there.
  const path = release.dependencyChangesPath;
  const text = release.prm.content(path);
  if (text === null || text.trim() === '') return;
  if (Array.isArray(release.prm.embedded(path))) return;
  throw new SpecDepUpdateRefusal(
    'embeddedSchema',
    `the dependency changes (${path}) are no list of entries; nothing is ` +
      'written until a person repairs the block',
  );
}

/** The phase number in `phase4`, `beforePhase4`; `beforeRelease` is 9. */
function _phaseNumber(v) {
  if (v === null || v === undefined) return null;
  if (v === 'beforeRelease') return 9;
  const m = /[1-9]/.exec(v);
  return m === null ? null : Number(m[0]);
}

const _DATE = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/;

/** A parsed embedded value as plain JSON (maps as objects, keys in order). */
function _plain(v) {
  if (v instanceof Map) {
    const out = {};
    for (const [k, x] of v) out[String(k)] = _plain(x);
    return out;
  }
  if (Array.isArray(v)) return v.map(_plain);
  if (typeof v === 'bigint') return Number(v);
  if (v !== null && typeof v === 'object' && 'value' in v && typeof v.value === 'number') {
    return v.value;
  }
  return v === undefined ? null : v;
}

function _copy(v) {
  if (Array.isArray(v)) return v.map(_copy);
  if (v !== null && typeof v === 'object') {
    const out = {};
    for (const [k, x] of Object.entries(v)) out[k] = _copy(x);
    return out;
  }
  return v;
}

function _same(a, b) {
  if (a === undefined) a = null;
  if (b === undefined) b = null;
  if (Array.isArray(a) && Array.isArray(b)) {
    return a.length === b.length && a.every((x, i) => _same(x, b[i]));
  }
  if (a !== null && b !== null && typeof a === 'object' && typeof b === 'object' &&
      !Array.isArray(a) && !Array.isArray(b)) {
    const ka = Object.keys(a);
    const kb = Object.keys(b);
    return ka.length === kb.length && ka.every((k) => k in b && _same(a[k], b[k]));
  }
  return a === b;
}

/** Code-unit order, as Dart's `String.compareTo`. */
function _cmp(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

class _Update {
  constructor(r, o, applied) {
    this.r = r;
    this.o = o;
    this.applied = applied;
    this.byRef = new Map();
    for (const t of o.todos ?? []) {
      const had = this.byRef.get(t.ref);
      if (had === undefined || (had.deleted && !t.deleted)) this.byRef.set(t.ref, t);
    }
    this.stem = depUpdateIdStem(r);
    this.ownerQuest = o.ownerQuest;
    this.prmSource = o.prmSource;
    this.bodies = o.interfaceBodies ?? new Map();
    this.providerReleases = o.providerReleases ?? new Map();
    this.phaseDates = o.phaseDates ?? new Map();

    this.create = [];
    this.update = [];
    this.place = [];
    this.messages = [];
    this.writes = [];
    this.states = new Map();
    this.generated = new Map();
    /** The todos an entry gains or gives up because each is attributed to its own entry. */
    this.placeIn = new Map();
    this.placeOut = new Map();
    /** The live groups the entries list, each with the first entry listing it. */
    this.groupsListed = new Map();
  }

  get prmFile() {
    const parts = this.prmSource.split('/');
    return parts[parts.length - 1];
  }

  get ownerFile() {
    return `todos.${this.ownerQuest}.todo.yaml`;
  }

  sourceOf(d) {
    return `tomspecs:${this.prmSource}#${d.id}`;
  }

  providerOf(d) {
    return this.r.providers.find((p) => p.id === d.provider) ?? null;
  }

  live(t) {
    return t !== undefined && t !== null && !t.deleted;
  }

  todoOf(i) {
    return this.byRef.get(String(i.todo));
  }

  // --- Back-sync ---------------------------------------------------------

  backSync() {
    this.placeMembers();
    const out = [];
    for (const d of this.r.dependencyChanges) {
      const entry = _plain(d.entry);
      const spec =
        entry.spec !== null && typeof entry.spec === 'object' && !Array.isArray(entry.spec) ? entry.spec : {};
      entry.spec = spec;

      const gone = this.placeOut.get(d.id) ?? new Set();
      let items = d.generated.filter((g) => !gone.has(g.todo ?? '')).map((g) => this.item(g));
      for (const a of this.applied.get(d.id) ?? []) {
        if (items.some((i) => i.todo === a.todo)) continue;
        items.push(_copy(a));
      }
      for (const ref of this.placeIn.get(d.id) ?? []) {
        if (items.some((i) => i.todo === ref)) continue;
        items.push({ todo: ref });
      }
      for (const i of items) {
        const t = this.todoOf(i);
        if (!this.live(t)) continue;
        if (t.status !== null) i.status = t.status;
        const flow = i.flow ?? null;
        const p = flow === null ? null : this.process(t, flow);
        if (p !== null && p.status !== null) i.flowStatus = p.status;
      }
      // The schema's key order: todo, flow, flowStatus, status.
      items = items.map((i) => {
        const x = {};
        for (const k of ['todo', 'flow', 'flowStatus', 'status']) {
          if (i[k] !== undefined && i[k] !== null) x[k] = i[k];
        }
        return x;
      });
      this.generated.set(d.id, items);

      const provider = this.providerOf(d);
      const work = this.workItems(d, items);
      const due = this.plannedAvailability(work);
      let providerRelease = null;
      let providerStatus = null;
      const candidateTodo = d.form !== 'candidate' || work.length === 0 ? undefined : this.todoOf(work[0]);
      if (this.live(candidateTodo)) {
        const ci = candidateTodo.changeItem;
        const hash = ci === null ? -1 : ci.indexOf('#');
        if (ci !== null && hash > 0) {
          providerRelease = ci.substring(0, hash);
          // A release whose PRM was not read keeps the status recorded.
          providerStatus =
            this.providerReleases.get(providerRelease) ??
            (providerRelease === d.providerRelease ? d.providerReleaseStatus : null);
        }
      }
      const state = this.state(d, items, work, providerStatus);
      this.states.set(d.id, state);

      this.set(d, spec, 'generated', items.length === 0 ? null : items);
      this.set(d, spec, 'state', state);
      this.set(d, spec, 'plannedAvailability', due ?? d.plannedAvailability);
      // A deleted candidate keeps what was recorded.
      if (this.live(candidateTodo)) {
        this.set(d, spec, 'providerRelease', providerRelease);
        this.set(d, spec, 'providerReleaseStatus', providerStatus);
      }
      out.push(entry);

      this.trackingUpdates(d, items, state, provider);
    }
    this.groupTracking();
    return out;
  }

  // --- Placing added members ----------------------------------------------

  refIn(quest, id) {
    return id.includes('/') ? id : `${quest}/${id}`;
  }

  isGroup(t, itemStatus) {
    return ((t === undefined || t === null ? null : t.status) ?? itemStatus) === 'group';
  }

  entryOfOwnSource(source) {
    for (const d of this.r.dependencyChanges) {
      if (source === this.sourceOf(d)) return d.id;
    }
    return null;
  }

  /** The entry todo `t` serves: its source, the todo whose work filed it, the one entry its links name. */
  attribute(t, anchors) {
    const source = t.source;
    if (source !== null && source.startsWith('tomspecs:')) return this.entryOfOwnSource(source);
    const by = t.filedByTodo === null ? undefined : anchors.get(this.refIn(t.quest, t.filedByTodo));
    if (by !== undefined) return by;
    const linked = new Set();
    for (const l of [...t.blockedBy, ...t.dependencies]) {
      const e = anchors.get(this.refIn(t.quest, l));
      if (e !== undefined) linked.add(e);
    }
    return linked.size === 1 ? [...linked][0] : null;
  }

  /** Attributes every todo the entries hold or their groups comprise to its own entry (Dart `_place`). */
  placeMembers() {
    const anchors = new Map();
    const listedIn = new Map();
    const candidates = [];
    const candidate = (ref) => {
      if (!candidates.includes(ref)) candidates.push(ref);
    };
    for (const d of this.r.dependencyChanges) {
      for (const g of d.generated) {
        const ref = g.todo;
        if (ref === null) continue;
        if (!listedIn.has(ref)) listedIn.set(ref, d.id);
        const t = this.byRef.get(ref);
        if (!this.live(t)) continue;
        if (this.isGroup(t, g.status)) {
          if (!this.groupsListed.has(ref)) this.groupsListed.set(ref, d.id);
          for (const m of t.members) candidate(this.refIn(t.quest, m));
        } else if (t.source === this.sourceOf(d)) {
          anchors.set(ref, d.id);
        } else {
          candidate(ref);
        }
      }
    }
    const attributed = new Map();
    for (let changed = true; changed; ) {
      changed = false;
      for (const ref of candidates) {
        if (attributed.has(ref) || anchors.has(ref)) continue;
        const t = this.byRef.get(ref);
        if (!this.live(t) || this.isGroup(t, null)) continue;
        const entry = this.attribute(t, new Map([...anchors, ...attributed]));
        if (entry === null) continue;
        attributed.set(ref, entry);
        changed = true;
      }
    }
    for (const ref of candidates) {
      const entry = attributed.get(ref);
      const listed = listedIn.get(ref);
      if (entry === undefined || listed === entry) continue;
      if (listed !== undefined) {
        if (!this.placeOut.has(listed)) this.placeOut.set(listed, new Set());
        this.placeOut.get(listed).add(ref);
      }
      if (!this.placeIn.has(entry)) this.placeIn.set(entry, []);
      this.placeIn.get(entry).push(ref);
    }
  }

  /** The tracking flow of every group the entries list, from the entries its members serve. */
  groupTracking() {
    for (const [ref, listing] of this.groupsListed) {
      const g = this.byRef.get(ref);
      const members = new Set(g.members.map((m) => this.refIn(g.quest, m)));
      const entries = [];
      for (const [id, items] of this.generated) {
        if (items.some((i) => i.todo !== ref && members.has(String(i.todo)))) entries.push(id);
      }
      const statuses = [];
      for (const e of entries.length === 0 ? [listing] : entries) {
        const s = K_DEP_TRACKING_STATUS_OF_STATE[this.states.get(e) ?? ''];
        if (s !== undefined) statuses.push(s);
      }
      const status = depGroupTrackingStatus(statuses);
      if (status === null) continue;
      const tracking = this.process(g, `${K_DEP_TRACKING_FLOW}@${this.ownerQuest}`);
      if ((tracking === null ? null : tracking.status) === status) continue;
      this.update.push({
        entry: listing,
        todo: ref,
        quest: g.quest,
        file: `todos.${g.quest}.todo.yaml`,
        fields: { processes: [{ process: K_DEP_TRACKING_FLOW, owner: this.ownerQuest, status }] },
      });
    }
  }

  /** The live group the entries list that comprises `todo`, or null. */
  groupOf(todo) {
    for (const ref of this.groupsListed.keys()) {
      const g = this.byRef.get(ref);
      if (g.members.some((m) => this.refIn(g.quest, m) === todo)) return ref;
    }
    return null;
  }

  item(g) {
    const x = {};
    if (g.todo !== null) x.todo = g.todo;
    if (g.flow !== null) x.flow = g.flow;
    if (g.flowStatus !== null) x.flowStatus = g.flowStatus;
    if (g.status !== null) x.status = g.status;
    return x;
  }

  process(t, flow) {
    const at = flow.indexOf('@');
    const process = at < 0 ? flow : flow.substring(0, at);
    const owner = at < 0 ? null : flow.substring(at + 1);
    let found = null;
    for (const p of t.processes) {
      if (p.process === process && (owner === null || (p.owner ?? t.quest) === owner)) found = p;
    }
    return found;
  }

  workItems(d, items) {
    const work = items.filter((i) => i.status !== 'group');
    if (d.form === 'change' || work.length === 0) return work;
    return [work[0]];
  }

  plannedAvailability(work) {
    let latest = null;
    for (const i of work) {
      const t = this.todoOf(i);
      const due = this.live(t) ? t.due : null;
      if (due === null || !_DATE.test(due)) continue;
      if (latest === null || due > latest) latest = due;
    }
    return latest;
  }

  state(d, items, work, providerStatus) {
    if (d.status === 'cancelled') return 'withdrawn';
    if (items.length === 0) return 'to-file';
    const todos = [];
    for (const i of work) {
      const t = this.todoOf(i);
      if (this.live(t)) todos.push(t);
    }
    if (todos.length === 0) return d.state ?? 'filed';
    const flows = work
      .filter((i) => i.flowStatus !== undefined && i.flowStatus !== null)
      .map((i) => String(i.flowStatus));
    if (
      todos.some((t) => t.status === 'failed' || t.status === 'cancelled') ||
      flows.some((f) => K_DEP_REFUSED_FLOW_STATUSES.includes(f))
    ) {
      return 'refused';
    }
    const candidate = d.form === 'candidate';
    if (candidate ? providerStatus === 'released' : todos.every((t) => t.status === 'completed')) {
      return 'available';
    }
    // Only a change or our fork's change is worked in the todo itself.
    const worked = d.form === 'change' || d.form === 'fork';
    if (
      candidate
        ? providerStatus === 'inWork'
        : worked && todos.some((t) => t.status === 'in-progress' || t.status === 'completed')
    ) {
      return 'in-work';
    }
    if (candidate ? providerStatus !== null : flows.includes('agreed')) return 'agreed';
    if (flows.includes('accepted')) return 'accepted';
    return 'filed';
  }

  set(d, spec, key, value) {
    const old = spec[key] === undefined ? null : spec[key];
    if (_same(old, value)) return;
    if (value === null || value === undefined) {
      delete spec[key];
    } else {
      spec[key] = value;
    }
    this.writes.push({ entry: d.id, field: `spec.${key}`, old, new: value ?? null });
  }

  trackingUpdates(d, items, state, provider) {
    let told = false;
    for (const i of items) {
      const ref = String(i.todo);
      const t = this.byRef.get(ref);
      if (!this.live(t) || this.isGroup(t, null)) continue;
      const fields = {};
      const tracking = this.process(t, `${K_DEP_TRACKING_FLOW}@${this.ownerQuest}`);
      const status = K_DEP_TRACKING_STATUS_OF_STATE[state];
      if (status !== undefined && (tracking === null ? null : tracking.status) !== status) {
        fields.processes = [{ process: K_DEP_TRACKING_FLOW, owner: this.ownerQuest, status }];
      }
      const source = this.sourceOf(d);
      if (
        t.source !== source &&
        (this.movedHere(t.source) || (t.source === null && (this.placeIn.get(d.id) ?? []).includes(ref)))
      ) {
        fields.source = source;
      }
      if (Object.keys(fields).length === 0) continue;
      this.update.push({
        entry: d.id,
        todo: ref,
        quest: t.quest,
        file: `todos.${t.quest}.todo.yaml`,
        fields,
      });
      if (state === 'withdrawn' && !told && provider !== null && provider.quest !== null) {
        told = true;
        this.messages.push({
          entry: d.id,
          to: 'questMaster',
          quest: provider.quest,
          text:
            `${this.r.label} withdrew its dependency change ${d.id} ` +
            `(${d.title ?? d.interface}); the todos filed for it ` +
            `are no longer needed by ${this.r.label}.`,
        });
      }
    }
  }

  movedHere(source) {
    if (source === null || !source.startsWith('tomspecs:')) return false;
    const hash = source.lastIndexOf('#');
    if (hash < 0) return false;
    const file = source.substring('tomspecs:'.length, hash);
    const here = this.prmSource.split('/releases/');
    const there = file.split('/releases/');
    return here.length === 2 && there.length === 2 && here[0] === there[0] && file !== this.prmSource;
  }

  // --- Filing ------------------------------------------------------------

  fileTodos() {
    const groups = new Map();
    for (const d of this.r.dependencyChanges) {
      if (d.status === 'cancelled' || d.form !== 'change') continue;
      for (const i of this.generated.get(d.id) ?? []) {
        if (i.status === 'group' && this.live(this.todoOf(i)) && !groups.has(d.provider ?? '')) {
          groups.set(d.provider ?? '', String(i.todo));
        }
      }
    }
    for (const d of this.r.dependencyChanges) {
      if (d.status === 'cancelled') continue;
      if ((this.generated.get(d.id) ?? []).length > 0) continue;
      const provider = this.providerOf(d);
      switch (d.form) {
        case 'candidate':
          this.candidate(d, provider);
          break;
        case 'change':
          this.change(d, provider, groups);
          break;
        case 'fork':
          this.fork(d, provider);
          break;
        case 'negotiation':
          this.negotiation(d, provider);
          break;
        case 'product':
          this.product(d, provider);
          break;
        default:
          break;
      }
    }
  }

  name(p) {
    return p?.name ?? p?.id ?? 'the provider';
  }

  /**
   * The date `phase` of this release's phase plan: null for an entry a later
   * release needs, whose phases are that release's.
   */
  dueOf(d, phase) {
    if (d.neededByOtherRelease(this.r.release.version ?? null)) return null;
    const n = _phaseNumber(phase);
    return n === null ? null : (this.phaseDates.get(`phase${n}`) ?? null);
  }

  todo(d, role, title, p = {}) {
    const b = p.body === true ? (this.bodies.get(d.id) ?? null) : null;
    const out = {
      key: `${d.id}/${role}`,
      entry: d.id,
      role,
      quest: this.ownerQuest,
      file: this.ownerFile,
      stem: this.stem,
      title,
    };
    const description = d.entry.get('description');
    if (typeof description === 'string') out.description = description;
    if (b !== null) {
      out.body = b;
      out.body_type = K_DEP_FRAGMENT_MEDIA_TYPE;
    }
    out.source = this.sourceOf(d);
    if (p.category != null) out.category = p.category;
    if (p.userAction === true) out.user_action = true;
    if (p.due != null) out.due = p.due;
    if (p.remind != null) out.remind = p.remind;
    if (p.reminders != null) out.reminders = p.reminders;
    if (p.group != null) out.group = p.group;
    if (p.optional === true) out.optional = true;
    if (p.primary === true) out.primary = true;
    out.processes = [{ process: K_DEP_TRACKING_FLOW, owner: this.ownerQuest }, ...(p.flows ?? [])];
    out.on_event = K_DEP_UPDATE_ON_EVENT;
    return out;
  }

  flow(process, owner) {
    return owner === null ? { process } : { process, owner };
  }

  candidate(d, p) {
    const quest = p?.quest ?? null;
    const todo = this.todo(d, 'candidate', d.title ?? d.id, {
      body: true,
      category: 'A',
      due: this.dueOf(d, d.byContract),
      primary: true,
      flows: [this.flow(p?.flow ?? 'candidate', quest)],
    });
    this.create.push(todo);
    this.place.push({
      entry: d.id,
      kind: 'candidatesGroup',
      target: todo.key,
      quest,
      file: quest === null ? null : `todos.${quest}.todo.yaml`,
      provider: d.provider,
      detail:
        'a reference todo to the candidate in the candidates group of ' +
        `${this.name(p)}, through its candidates write path`,
    });
  }

  change(d, p, groups) {
    const key = d.provider ?? '';
    let group = groups.get(key) ?? null;
    if (group === null) {
      group = `group/${key}`;
      groups.set(key, group);
      const points = this.r.syncPoints
        .filter((s) => s.partnerProduct === d.provider)
        .map((s, i) => ({ s, i }))
        .sort((a, b) => (_phaseNumber(a.s.position) ?? 9) - (_phaseNumber(b.s.position) ?? 9) || a.i - b.i)
        .map((x) => x.s);
      this.create.push({
        key: group,
        entry: d.id,
        role: 'group',
        quest: this.ownerQuest,
        file: this.ownerFile,
        stem: this.stem,
        title: `Dependency changes of ${this.r.label} at ${this.name(p)}`,
        status: 'group',
        source: this.sourceOf(d),
        members: [],
        phases: points.map((s) => ({ moment: s.id, position: s.position, members: [] })),
        processes: [{ process: K_DEP_TRACKING_FLOW, owner: this.ownerQuest }],
        on_event: K_DEP_UPDATE_ON_EVENT,
      });
      const quest = p?.quest ?? null;
      this.place.push({
        entry: d.id,
        kind: 'questMaster',
        target: group,
        quest,
        file: quest === null ? null : `todos.${quest}.todo.yaml`,
        provider: d.provider,
        detail:
          `a reference todo to the group in the quest of ${this.name(p)}, ` +
          'delivered as a request to its quest master, who places it in ' +
          'its own lane',
      });
    }
    const member = this.todo(d, 'change', d.title ?? d.id, {
      body: true,
      group,
      due: this.dueOf(d, d.byImplementation),
      primary: true,
      flows: p !== null && p.flow !== null ? [this.flow(p.flow, p.quest)] : [],
    });
    this.create.push(member);
    for (const c of this.create) {
      if (c.key !== group) continue;
      c.members.push(String(member.key));
      const phases = c.phases;
      if (phases.length === 0) continue;
      const contract = _phaseNumber(d.byContract) ?? 4;
      const at = phases.find((ph) => (_phaseNumber(ph.position) ?? 9) >= contract) ?? phases[phases.length - 1];
      at.members.push(String(member.key));
    }
  }

  fork(d, _p) {
    const title = d.title ?? d.id;
    const due = this.dueOf(d, d.byImplementation);
    this.create.push(this.todo(d, 'change', title, { body: true, primary: true, due }));
    this.create.push(
      this.todo(d, 'pullRequest', `File the pull request upstream: ${title}`, {
        userAction: true,
        flows: [{ process: 'pull-request', owner: this.ownerQuest }],
      }),
    );
    this.create.push(
      this.todo(d, 'recheck', `Re-check what upstream did: ${title}`, {
        due,
        reminders: due === null ? null : [{ before: 'P7D', time: '09:00' }],
        remind: due === null ? { rule: 'weekly' } : null,
      }),
    );
  }

  negotiation(d, p) {
    this.create.push(
      this.todo(d, 'negotiation', `Negotiate with ${this.name(p)}: ${d.title ?? d.id}`, {
        body: true,
        userAction: true,
        primary: true,
        due: this.dueOf(d, d.byContract),
        flows: [{ process: 'negotiation', owner: this.ownerQuest }],
      }),
    );
  }

  product(d, p) {
    this.create.push(
      this.todo(d, 'watch', `Watch the releases of ${this.name(p)}: ${d.title ?? d.id}`, {
        primary: true,
        remind: { rule: 'monthly' },
      }),
    );
    this.create.push(
      this.todo(d, 'request', `Ask ${this.name(p)}: ${d.title ?? d.id}`, {
        body: true,
        userAction: true,
        optional: true,
      }),
    );
  }

  // --- The check, the proposals, the derived ------------------------------

  finish(entries) {
    const after = this.writes.length === 0 ? this.r : this.reread(entries);
    const check = checkDependencies(after, {
      todos: [...this.byRef.values()],
      unreadable: this.o.unreadable ?? [],
      otherReleases: this.o.otherReleases ?? [],
      excusedEntries: this.o.excusedEntries ?? new Set(),
      gate: this.o.gate ?? null,
      prmFile: this.prmFile,
      integrationAt: this.o.integrationAt ?? new Map(),
    });
    const plan = new SpecDepUpdatePlan(
      this.r.label,
      this.prmSource,
      this.ownerQuest,
      this.stem,
      this.create,
      this.update,
      this.place,
      this.proposals(check),
      this.messages,
      this.derived(),
      this.writes,
      check,
    );
    return new SpecDepUpdateResult(plan, entries, this.r.dependencyChangesPath);
  }

  reread(entries) {
    const prm = new SpecDocument();
    prm.loadJson(this.r.prm.toJson());
    prm.setEmbedded(this.r.dependencyChangesPath, entries, { model: this.r.set.model });
    return SpecRelease.read(
      new SpecDocumentSet(
        this.r.set.model,
        this.r.set.names.map((n) => [n, n === this.r.prmName ? prm : this.r.set.get(n)]),
      ),
    );
  }

  proposals(check) {
    const out = [];
    for (const f of check.findings) {
      const t = f.todo === null ? undefined : this.byRef.get(f.todo);
      if (f.code === SpecDepCheckCode.DEP_BODY_DRIFT) {
        const ours = f.entry === null ? null : (this.bodies.get(f.entry) ?? null);
        const negotiation =
          t !== undefined &&
          t.processes.some((p) => p.process === 'negotiation' && K_DEP_NEGOTIATION_OUTCOMES.includes(p.status ?? ''));
        const kind =
          f.side === 'ours'
            ? SpecDepProposalKind.BODY_REFRESH
            : negotiation
              ? SpecDepProposalKind.NEGOTIATION_OUTCOME
              : SpecDepProposalKind.INTERFACE_CHANGED;
        out.push({
          kind,
          entry: f.entry,
          todo: f.todo,
          concerns: 'text',
          side: f.side,
          ours,
          theirs: t === undefined ? null : t.body,
          options: kind === SpecDepProposalKind.BODY_REFRESH ? ['send', 'keep'] : ['adopt', 'keep'],
          detail: f.detail,
        });
      } else if (f.code === SpecDepCheckCode.DEP_ADDED_TODO) {
        out.push({
          kind: SpecDepProposalKind.MEMBER_ADDED,
          entry: f.entry,
          todo: f.todo,
          group: this.groupOf(f.todo),
          concerns: 'todo',
          ours: null,
          theirs: f.todo,
          options: ['newEntry', 'addToEntry', 'ignore'],
          detail: f.detail,
        });
      } else if (f.code === SpecDepCheckCode.DEP_REF_DELETED) {
        out.push({
          kind: SpecDepProposalKind.TODO_DELETED,
          entry: f.entry,
          todo: f.todo,
          concerns: 'todo',
          ours: f.todo,
          theirs: null,
          options: ['refile', 'markRefused'],
          detail: f.detail,
        });
      }
    }
    return out;
  }

  derived() {
    const active = this.r.dependencyChanges.filter((d) => this.states.get(d.id) !== 'withdrawn');
    const itemFeatures = new Map();
    for (const i of this.r.changeItems) {
      if (!K_LEFT_ITEM_STATUSES.includes(i.status ?? '')) itemFeatures.set(i.id, i.features);
    }
    const needs = new Map();
    const need = (feature, entry) => {
      const l = needs.get(feature) ?? [];
      if (!l.includes(entry)) l.push(entry);
      needs.set(feature, l);
    };
    for (const d of active) {
      for (const f of d.neededByFeatures) need(f, d.id);
      for (const c of d.neededByChangeItems) {
        const local = c.includes('#') ? c.split('#').pop() : c;
        for (const f of itemFeatures.get(local) ?? []) need(f, d.id);
      }
    }
    for (const fs of itemFeatures.values()) {
      for (const f of fs) if (!needs.has(f)) needs.set(f, []);
    }
    const agreed = (entry) => K_DEP_AGREED_STATES.includes(this.states.get(entry) ?? '');
    const features = [...needs.keys()].sort(_cmp).map((f) => ({
      feature: f,
      takeable: needs.get(f).every(agreed),
      entries: needs.get(f),
      waitingFor: needs.get(f).filter((e) => !agreed(e)),
    }));
    const takeable = new Set(features.filter((f) => f.takeable).map((f) => f.feature));

    const stageFeatures = new Map();
    const stageEntries = new Map();
    const add = (m, stage, v) => {
      const l = m.get(stage) ?? [];
      if (!l.includes(v)) l.push(v);
      m.set(stage, l);
    };
    for (const i of this.r.changeItems) {
      if (K_LEFT_ITEM_STATUSES.includes(i.status ?? '')) continue;
      for (const s of i.stages) {
        if (!stageFeatures.has(s)) stageFeatures.set(s, []);
        for (const f of i.features) add(stageFeatures, s, f);
      }
    }
    const bp = this.r.blueprint;
    if (bp !== null) {
      for (const form of bp.formPaths) {
        const m = /\/STAGE-STAG-LST-([0-9]+)(\/|$)/.exec(form);
        if (m === null) continue;
        const end = m.index + m[0].length;
        const item = form.substring(0, end - (m[2] === '' ? 0 : 1));
        const id = bp.itemSectionId(item) ?? `STAGE-STAG-${m[1]}`;
        const included = bp.formField(form, 'includedFeatures');
        if (included === null) continue;
        for (const f of splitReleaseList(included)) add(stageFeatures, id, f);
      }
    }
    for (const d of active) {
      for (const s of d.neededByStages) {
        add(stageEntries, s, d.id);
        if (!stageFeatures.has(s)) stageFeatures.set(s, []);
      }
    }
    const stages = [...stageFeatures.keys()].sort(_cmp).map((s) => {
      const fs = stageFeatures.get(s).sort(_cmp);
      const es = stageEntries.get(s) ?? [];
      const waiting = fs.filter((f) => !takeable.has(f) && needs.has(f));
      const entries = es.filter((e) => !agreed(e));
      return {
        stage: s,
        ready: waiting.length === 0 && entries.length === 0,
        features: fs,
        waitingFor: [...waiting, ...entries],
      };
    });
    return { features, stages };
  }
}

module.exports = {
  K_DEP_UPDATE_PLAN_FORMAT,
  K_DEP_UPDATE_PLAN_VERSION,
  K_DEP_UPDATE_PLAN_SCHEMA_ID,
  K_DEP_UPDATE_APPLIED_FORMAT,
  K_DEP_TRACKING_FLOW,
  K_DEP_UPDATE_ON_EVENT,
  K_DEP_CHANGES_MEDIA_TYPE,
  K_DEP_PLANNING_PLACES,
  specPlanningWrites,
  K_DEP_ENTRY_STATES,
  K_DEP_AGREED_STATES,
  K_DEP_TRACKING_STATUS_OF_STATE,
  depGroupTrackingStatus,
  K_DEP_REFUSED_FLOW_STATUSES,
  K_DEP_NEGOTIATION_OUTCOMES,
  SpecDepProposalKind,
  SpecDepUpdateRefusal,
  SpecDepUpdatePlan,
  SpecDepUpdateResult,
  depUpdateIdStem,
  planDependencyUpdate,
  applyDependencyUpdate,
};
