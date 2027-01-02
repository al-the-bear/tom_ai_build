'use strict';

/**
 * The dependency double check (`tom_specs_release_cycles.md`, the dependency
 * changes; `tomspecs :spec-dep-check`): the two records of every dependency
 * change and every change item — the release document `PRM` and the todo
 * files — compared, read-only. A port of
 * `tom_som_dart_runtime/lib/src/release/spec_dep_check.dart`; the
 * conformance tier `dep_check_cases.json` holds the ports to one outcome.
 *
 * The `PRM` side is a {@link SpecRelease}; the todo side is a neutral
 * snapshot, {@link SpecDepTodo}, which the caller reads from the todo files,
 * so the check itself reads no file.
 */

const { decode } = require('../spec_document_yaml');
const { buildSomMetaTree } = require('../spec_meta_bridge');
const { K_TAKEN_ITEM_STATUSES } = require('./spec_consolidate');
const {
  K_LEFT_ITEM_STATUSES,
  dependencyChangeAvailable,
  releaseRegistryIds,
} = require('./spec_release_checks');
const { SpecDiffRefusal, specDiff } = require('./spec_diff');
const { alignExtract, extractBodyDocuments } = require('./spec_sync_check');

/** The code of a double-check finding. */
const SpecDepCheckCode = Object.freeze({
  /** A dependency change none of whose generated todos resolves to a live record. */
  DEP_NOT_FILED: 'depNotFiled',
  /** A todo whose source names an entry the `PRM` does not have. */
  DEP_ORPHAN_TODO: 'depOrphanTodo',
  /** The entry's record of its todo (source, status, flow) and the todo disagree. */
  DEP_STATE_MISMATCH: 'depStateMismatch',
  /** The todo's interface extract and the interface section differ. */
  DEP_BODY_DRIFT: 'depBodyDrift',
  /** A member of a generated group that no entry lists. */
  DEP_ADDED_TODO: 'depAddedTodo',
  /** A change item needs the dependency change, and it is not available (or agreed) in time. */
  DEP_NOT_AVAILABLE: 'depNotAvailable',
  /** No change item, feature or stage needs the dependency change any more. */
  DEP_UNNEEDED: 'depUnneeded',
  /** An external interface with a provider and no dependency change. */
  DEP_MISSING: 'depMissing',
  /** A generated todo resolves to a deleted record. */
  DEP_REF_DELETED: 'depRefDeleted',
  /** A change item in the set without a live todo. */
  CI_NO_TODO: 'ciNoTodo',
  /** A todo naming a change item the set does not have (or has left). */
  CI_TODO_NOT_IN_SET: 'ciTodoNotInSet',
  /** The change item's status and its todo's disagree. */
  CI_STATE_MISMATCH: 'ciStateMismatch',
  /** Two todos name one change item. */
  CI_TWO_TODOS: 'ciTwoTodos',
  /** A todo file that does not parse. */
  TODO_FILE_UNREADABLE: 'todoFileUnreadable',
});

function _getter(json) {
  return (k) => (json instanceof Map ? json.get(k) : json[k]);
}

function _optStr(v) {
  return v === undefined || v === null ? null : v;
}

/** The process entry of a todo as the check reads it. */
class SpecDepTodoProcess {
  constructor(process, owner = null, status = null) {
    this.process = process;
    this.owner = owner;
    this.status = status;
  }

  /** Reads one `processes` entry as the todo file holds it. */
  static fromJson(json) {
    const get = _getter(json);
    return new SpecDepTodoProcess(String(get('process')), _optStr(get('owner')), _optStr(get('status')));
  }
}

/** One todo as the double check reads it. */
class SpecDepTodo {
  /**
   * `ref` (`<quest>/<id>`), `status`, `source`, `changeItem`, `body`,
   * `bodyType`, `due` (the provider's expected availability), `file`,
   * `deleted`, `processes`, `members`, `title`, `description`, `groupKind`,
   * `product`, `blockedBy`, `dependencies`, `filedByTodo` — each as written.
   */
  constructor(p) {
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
  get quest() {
    return this.ref.includes('/') ? this.ref.split('/')[0] : '';
  }

  /** Reads the snapshot form the conformance cases use. */
  static fromJson(json) {
    const get = _getter(json);
    const list = (v) => (Array.isArray(v) ? v : []);
    return new SpecDepTodo({
      ref: String(get('ref')),
      status: _optStr(get('status')),
      source: _optStr(get('source')),
      changeItem: _optStr(get('change_item')),
      body: _optStr(get('body')),
      bodyType: _optStr(get('body_type')),
      due: _optStr(get('due')),
      file: _optStr(get('file')),
      deleted: get('deleted') === true,
      processes: list(get('processes')).map((p) => SpecDepTodoProcess.fromJson(p)),
      members: list(get('members')).map((m) => String(m)),
      title: _optStr(get('title')),
      description: _optStr(get('description')),
      groupKind: _optStr(get('group_kind')),
      product: _optStr(get('product')),
      blockedBy: list(get('blocked_by')).map((b) => String(b)),
      dependencies: list(get('dependencies')).map((b) => String(b)),
      filedByTodo: _filedByTodo(get('filed_by')),
    });
  }
}

/** `filed_by.todo` of a todo as written, or null. */
function _filedByTodo(v) {
  const todo = v instanceof Map ? v.get('todo') : v !== null && typeof v === 'object' ? v.todo : undefined;
  return todo === undefined || todo === null ? null : String(todo);
}

/** One finding of the double check. */
class SpecDepCheckFinding {
  constructor(code, detail, entry = null, item = null, todo = null, side = null) {
    this.code = code;
    this.detail = detail;
    this.entry = entry;
    this.item = item;
    this.todo = todo;
    this.side = side;
  }

  /** The canonical JSON form (absent parts left out). */
  toJson() {
    const out = { code: this.code };
    if (this.entry !== null) out.entry = this.entry;
    if (this.item !== null) out.item = this.item;
    if (this.todo !== null) out.todo = this.todo;
    if (this.side !== null) out.side = this.side;
    out.detail = this.detail;
    return out;
  }
}

/** The result: the findings in check order. */
class SpecDepCheckResult {
  constructor(findings) {
    this.findings = findings;
  }

  /** `clean` or `findings`. */
  get outcome() {
    return this.findings.length === 0 ? 'clean' : 'findings';
  }

  /** `{outcome, findings}`. */
  toJson() {
    return { outcome: this.outcome, findings: this.findings.map((f) => f.toJson()) };
  }
}

/** The media type of an interface extract (SOM §12.9). */
const K_DEP_FRAGMENT_MEDIA_TYPE = 'application/vnd.tom.tomspecs.fragment+yaml';

/** The flow statuses of a filed todo at which the interface is agreed. */
const K_DEP_AGREED_FLOW_STATUSES = Object.freeze(['agreed', 'accepted']);

/** The todo statuses of an open todo. */
const K_OPEN_TODO_STATUSES = Object.freeze([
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
function phaseAfterGate(gate) {
  const g = gate.trim().toUpperCase();
  if (g === 'GS' || g === 'GE' || g === 'GR') return 9;
  const m = /^G([0-8])(?:\.([12]))?$/.exec(g);
  if (m === null) return null;
  const n = Number(m[1]);
  return m[2] === '1' ? n : n + 1;
}

/** The phase number (1–8) `phase` names (`phase4`), else `fallback`. */
function _phaseNumber(phase, fallback) {
  const m = phase === null ? null : /[1-8]/.exec(phase);
  return m === null ? fallback : Number(m[0]);
}

/**
 * Runs the double check of `release` against `options.todos` (a list of
 * {@link SpecDepTodo}). Options: `unreadable` (todo files that do not parse),
 * `otherReleases` (the product's other releases, whose entries may share a
 * todo for the same interface), `excusedEntries` (a set of entry ids not to
 * report unfiled), `gate` (the gate the check runs at, or `null`: the planned
 * release date decides availability), `prmFile` (the `PRM`'s file name, which
 * a todo's source must name), `integrationAt` (commit → the integration
 * specification at that commit, which tells a body drift's side).
 */
function checkDependencies(release, options) {
  return new _DepCheck(release, options).run(options.unreadable ?? []);
}

class _DepCheck {
  constructor(r, o) {
    this.r = r;
    this.byRef = new Map();
    for (const t of o.todos) {
      const had = this.byRef.get(t.ref);
      if (had === undefined || (had.deleted && !t.deleted)) this.byRef.set(t.ref, t);
    }
    this.others = o.otherReleases ?? [];
    this.excused = o.excusedEntries ?? new Set();
    this.gate = o.gate ?? null;
    this.prmFile = o.prmFile ?? null;
    this.integrationAt = o.integrationAt ?? new Map();
    this.out = [];
    this.tree = null;
    const iisName = r.set.nameOf('IIS');
    this.iis = iisName === null ? null : r.set.get(iisName);
    if (this.iis !== null) {
      const type = r.set.roots.find((t) => r.set.nameOf(t) === iisName);
      this.tree = buildSomMetaTree(this.model, type);
    }
  }

  get model() {
    return this.r.set.model;
  }

  add(code, detail, p = {}) {
    this.out.push(
      new SpecDepCheckFinding(code, detail, p.entry ?? null, p.item ?? null, p.todo ?? null, p.side ?? null),
    );
  }

  live(t) {
    return t !== undefined && !t.deleted;
  }

  run(unreadable) {
    for (const f of unreadable) {
      this.add(SpecDepCheckCode.TODO_FILE_UNREADABLE, `the todo file ${f} does not parse; its todos are not checked`, {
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

  entryOfSource(source, of = null) {
    const rel = of ?? this.r;
    if (source === null || !source.startsWith('tomspecs:')) return null;
    const hash = source.lastIndexOf('#');
    if (hash < 0) return null;
    const file = source.substring('tomspecs:'.length, hash);
    const version = rel.release.version ?? '';
    const name = rel === this.r ? this.prmFile : null;
    const inRelease = file.includes(`/releases/${version}/`) || file.startsWith(`releases/${version}/`);
    const last = file.split('/').pop();
    const named = name === null ? file.endsWith('.prm.tomspecs.yaml') : last === name;
    return inRelease && named ? source.substring(hash + 1) : null;
  }

  entries() {
    for (const d of this.r.dependencyChanges) {
      if (d.status === 'cancelled') continue;
      const resolving = d.generated.filter((g) => this.live(this.byRef.get(g.todo ?? '')));
      for (const g of d.generated) {
        const t = this.byRef.get(g.todo ?? '');
        if (t !== undefined && t.deleted) {
          this.add(SpecDepCheckCode.DEP_REF_DELETED, `the generated todo ${g.todo} resolves to a deleted record`, {
            entry: d.id,
            todo: g.todo,
          });
        }
      }
      if (resolving.length === 0 && !this.excused.has(d.id)) {
        this.add(
          SpecDepCheckCode.DEP_NOT_FILED,
          d.generated.length === 0
            ? 'no todo was filed for the dependency change'
            : `none of its generated todos (${d.generated.map((g) => g.todo).join(', ')}) resolves to a live record`,
          { entry: d.id },
        );
      }
      for (const g of resolving) {
        const t = this.byRef.get(g.todo ?? '');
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

  state(d, g, t) {
    const own = this.entryOfSource(t.source);
    if (own !== d.id && !this.sharedAccepted(d, t)) {
      this.add(
        SpecDepCheckCode.DEP_STATE_MISMATCH,
        t.source === null
          ? 'the todo carries no source back to the entry'
          : `the todo's source ${t.source} names another entry, and no release of the product has that entry for the same interface`,
        { entry: d.id, todo: t.ref },
      );
    }
    if (g.status !== null && g.status !== t.status) {
      this.add(
        SpecDepCheckCode.DEP_STATE_MISMATCH,
        `the entry records the status ${g.status}, the todo is ${t.status ?? '(none)'}`,
        { entry: d.id, todo: t.ref },
      );
    }
    if (g.flow !== null) {
      const at = g.flow.indexOf('@');
      const process = at < 0 ? g.flow : g.flow.substring(0, at);
      const owner = at < 0 ? null : g.flow.substring(at + 1);
      let entry = null;
      for (const p of t.processes) {
        const pOwner = p.owner ?? t.quest;
        if (p.process === process && (owner === null || pOwner === owner)) entry = p;
      }
      if (entry === null) {
        this.add(SpecDepCheckCode.DEP_STATE_MISMATCH, `the entry records the flow ${g.flow}, the todo does not run it`, {
          entry: d.id,
          todo: t.ref,
        });
      } else if (g.flowStatus !== null && g.flowStatus !== entry.status) {
        this.add(
          SpecDepCheckCode.DEP_STATE_MISMATCH,
          `the entry records the flow status ${g.flowStatus}, the todo's ${g.flow} is ${entry.status ?? '(none)'}`,
          { entry: d.id, todo: t.ref },
        );
      }
    }
  }

  sharedAccepted(d, t) {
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
  differs(a, b, path) {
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

  driftOf(d, t) {
    if (this.iis === null || t.body === null || t.bodyType !== K_DEP_FRAGMENT_MEDIA_TYPE) return null;
    let body;
    let header;
    // The interface's own fragment: the first document of the body; the
    // fragments of other documents after it hold referenced entries only.
    const own = extractBodyDocuments(t.body)[0];
    try {
      body = decode(own, this.tree).document;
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

  drift(d, t) {
    const drift = this.driftOf(d, t);
    if (drift === null) return;
    this.add(SpecDepCheckCode.DEP_BODY_DRIFT, drift[1], { entry: d.id, todo: t.ref, side: drift[0] });
  }

  needed(d) {
    const local = (c) => (c.includes('#') ? c.split('#').pop() : c);
    const itemNeeds = (ref) => {
      const i = this.r.item(local(ref));
      return i !== null && !K_LEFT_ITEM_STATUSES.includes(i.status);
    };
    const features = new Set();
    for (const i of this.r.changeItems) {
      if (!K_LEFT_ITEM_STATUSES.includes(i.status)) for (const f of i.features) features.add(f);
    }
    const bp = this.r.blueprint;
    const bpIds = bp === null ? null : releaseRegistryIds(this.model, [bp]);
    const featureNeeds = (f) => features.has(f) || (bpIds?.get('FPE')?.has(f) ?? false);
    const stageNeeds = (s) => bpIds === null || (bpIds.get('STAGE')?.has(s) ?? false);
    const deferredNeeds = (x) => bpIds === null || (bpIds.get('DFSCP')?.has(x) ?? false);
    const needed =
      d.neededByChangeItems.some(itemNeeds) ||
      d.neededByFeatures.some(featureNeeds) ||
      d.neededByStages.some(stageNeeds) ||
      d.neededByDeferred.some(deferredNeeds);
    if (!needed) {
      const msg = 'no change item, feature, stage or deferred item needs the dependency change any more';
      this.add(SpecDepCheckCode.DEP_UNNEEDED, msg, {
        entry: d.id,
      });
    }
  }

  isAvailable(d) {
    return dependencyChangeAvailable(d, null);
  }

  isAgreed(d) {
    if (this.isAvailable(d)) return true;
    for (const g of d.generated) {
      const t = this.byRef.get(g.todo ?? '');
      if (!this.live(t)) continue;
      if (t.processes.some((p) => K_DEP_AGREED_FLOW_STATUSES.includes(p.status))) return true;
    }
    return false;
  }

  needs(takers) {
    return `${takers.join(', ')} ${takers.length === 1 ? 'needs' : 'need'}`;
  }

  available(d) {
    const local = (c) => (c.includes('#') ? c.split('#').pop() : c);
    const takers = this.r.changeItems
      .filter(
        (i) =>
          K_TAKEN_ITEM_STATUSES.includes(i.status) &&
          (d.neededByChangeItems.some((c) => local(c) === i.id) ||
            i.features.some((f) => d.neededByFeatures.includes(f))),
      )
      .map((i) => i.id);
    if (takers.length === 0) return;
    const g = this.gate;
    if (g === null) {
      if (dependencyChangeAvailable(d, this.r.release.plannedRelease)) return;
      this.add(
        SpecDepCheckCode.DEP_NOT_AVAILABLE,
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
        SpecDepCheckCode.DEP_NOT_AVAILABLE,
        `${this.needs(takers)} it available before phase ${byImplementation}; at ${g} not every todo it filed is completed`,
        { entry: d.id },
      );
    } else if (byContract <= next && !this.isAgreed(d)) {
      this.add(
        SpecDepCheckCode.DEP_NOT_AVAILABLE,
        `${this.needs(takers)} it agreed before phase ${byContract}; at ${g} no todo it filed is agreed or accepted`,
        { entry: d.id },
      );
    }
  }

  orphans() {
    const ids = new Set(this.r.dependencyChanges.map((d) => d.id));
    for (const t of this.byRef.values()) {
      if (t.deleted) continue;
      const id = this.entryOfSource(t.source);
      if (id !== null && !ids.has(id)) {
        this.add(SpecDepCheckCode.DEP_ORPHAN_TODO, `its source ${t.source} names ${id}, which the PRM does not have`, {
          entry: id,
          todo: t.ref,
        });
      }
    }
  }

  addedMembers() {
    const listed = new Set();
    for (const d of this.r.dependencyChanges) for (const g of d.generated) if (g.todo !== null) listed.add(g.todo);
    for (const d of this.r.dependencyChanges) {
      for (const g of d.generated) {
        const group = this.byRef.get(g.todo ?? '');
        if (group === undefined || group.deleted) continue;
        for (const m of group.members) {
          const ref = m.includes('/') ? m : `${group.quest}/${m}`;
          if (listed.has(ref)) continue;
          this.add(SpecDepCheckCode.DEP_ADDED_TODO, `a member of the generated group ${group.ref} that no entry lists`, {
            entry: d.id,
            todo: ref,
          });
        }
      }
    }
  }

  missing() {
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
        SpecDepCheckCode.DEP_MISSING,
        providers.has(provider)
          ? `the interface uses ${provider} and has no dependency change; file one, or record that the provider offers it as is`
          : `the interface names the provider ${provider}, which the PRM's providers do not have`,
        { entry: item },
      );
    }
  }

  // --- Change items -------------------------------------------------------

  changeItems() {
    const label = this.r.label;
    const naming = new Map();
    for (const t of this.byRef.values()) {
      if (t.deleted || t.changeItem === null) continue;
      const ci = t.changeItem;
      const hash = ci.indexOf('#');
      if (hash < 0 || ci.substring(0, hash) !== label) continue;
      const id = ci.substring(hash + 1);
      const i = this.r.item(id);
      if (i === null || K_LEFT_ITEM_STATUSES.includes(i.status)) {
        this.add(
          SpecDepCheckCode.CI_TODO_NOT_IN_SET,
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
      this.add(SpecDepCheckCode.CI_TWO_TODOS, `named by ${todos.map((t) => t.ref).join(', ')}`, { item: id });
    }
    for (const i of this.r.changeItems) {
      if (K_LEFT_ITEM_STATUSES.includes(i.status)) continue;
      const ref = (i.todo ?? '').trim();
      const t = this.byRef.get(ref);
      if (ref === '' || !this.live(t)) {
        this.add(
          SpecDepCheckCode.CI_NO_TODO,
          ref === '' ? 'the item names no todo' : `its todo ${ref} does not resolve to a live record`,
          { item: i.id, todo: ref === '' ? null : ref },
        );
        continue;
      }
      if (K_TAKEN_ITEM_STATUSES.includes(i.status) && t.status === 'cancelled') {
        this.add(SpecDepCheckCode.CI_STATE_MISMATCH, `the item is ${i.status}, its todo is cancelled`, {
          item: i.id,
          todo: ref,
        });
      } else if (i.status === 'delivered' && K_OPEN_TODO_STATUSES.includes(t.status)) {
        this.add(SpecDepCheckCode.CI_STATE_MISMATCH, `the item is delivered, its todo is ${t.status}`, {
          item: i.id,
          todo: ref,
        });
      }
    }
  }
}

/** The `fragment:` header of an extract text, its scalar keys. */
function _header(text) {
  const at = text.indexOf('\nfragment:');
  const start = text.startsWith('fragment:') ? 0 : at + 1;
  const out = new Map();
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

module.exports = {
  SpecDepCheckCode,
  SpecDepTodoProcess,
  SpecDepTodo,
  SpecDepCheckFinding,
  SpecDepCheckResult,
  K_DEP_FRAGMENT_MEDIA_TYPE,
  K_DEP_AGREED_FLOW_STATUSES,
  K_OPEN_TODO_STATUSES,
  phaseAfterGate,
  checkDependencies,
};
