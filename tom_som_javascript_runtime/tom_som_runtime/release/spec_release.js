'use strict';

/**
 * The release document `PRM` (`D14ProductReleaseManagement`) read into one
 * model with the release's working copy of the Solution Blueprint
 * (`tom_specs_model_rules.md` §2.7; `tom_specs_release_cycles.md`
 * §RCY-PRM-CHK). A port of
 * `tom_som_dart_runtime/lib/src/release/spec_release.dart` (by way of
 * the TypeScript runtime's `release/spec_release.ts`).
 *
 * {@link SpecRelease.read} finds the two in a {@link SpecDocumentSet} and
 * answers typed views of the `PRM`'s parts. Every value is read as written —
 * enum values as their names (`inWork`, `fDefect`), dates as their text — so a
 * view says what the document holds and the checks (`releaseChecks`) say what
 * is wrong with it. Navigation follows the model's member names, so the views
 * read any model that declares the `PRM`'s classes.
 */

const { SpecEmbeddedException, embedded } = require('../spec_embedded');
const { buildSomMetaTree } = require('../spec_meta_bridge');
const { effectiveListItemSectionId } = require('../spec_section_id');
const { YamlFloat } = require('../yaml');

/** The section id of the release document's root. */
const K_PRM_ROOT_SECTION_ID = 'PRM';

/** The section id of the Solution Blueprint's root. */
const K_BLUEPRINT_ROOT_SECTION_ID = 'SBP';

/** The `REL` part: the release this document records. */
class SpecReleasePart {
  constructor(p) {
    this.path = p.path;
    this.product = p.product ?? null;
    this.version = p.version ?? null;
    this.kind = p.kind ?? null;
    this.line = p.line ?? null;
    this.releasePath = p.releasePath ?? null;
    this.status = p.status ?? null;
    this.base = p.base ?? null;
    this.plannedStart = p.plannedStart ?? null;
    this.actualStart = p.actualStart ?? null;
    this.plannedRelease = p.plannedRelease ?? null;
    this.actualRelease = p.actualRelease ?? null;
    this.tag = p.tag ?? null;
    this.nextReview = p.nextReview ?? null;
    this.takenIn = p.takenIn ?? [];
    this.replays = p.replays ?? [];
    this.owedReplays = p.owedReplays ?? [];
  }

  /** The canonical JSON form (every key, `null` when absent). */
  toJson() {
    return {
      path: this.path,
      product: this.product,
      version: this.version,
      kind: this.kind,
      line: this.line,
      releasePath: this.releasePath,
      status: this.status,
      base: this.base,
      plannedStart: this.plannedStart,
      actualStart: this.actualStart,
      plannedRelease: this.plannedRelease,
      actualRelease: this.actualRelease,
      tag: this.tag,
      nextReview: this.nextReview,
      takenIn: this.takenIn.map((t) => t.toJson()),
      replays: this.replays.map((r) => r.toJson()),
      owedReplays: this.owedReplays.map((o) => o.toJson()),
    };
  }
}

/** A release of another line taken in (`TAKREL`). */
class SpecTakenInRelease {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.version = p.version ?? null;
    this.date = p.date ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, id: this.id, version: this.version, date: this.date };
  }
}

/** A release whose change items this release replays (`REPREL`). */
class SpecReplayedRelease {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.version = p.version ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, id: this.id, version: this.version };
  }
}

/** A release of another line this release owes a replay of (`OWEREP`). */
class SpecOwedReplay {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.version = p.version ?? null;
    this.date = p.date ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, id: this.id, version: this.version, date: this.date };
  }
}

/** One change item of the change set (`CHI`), `CHI-ITEM-<n>`. */
class SpecChangeItem {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.title = p.title ?? null;
    this.category = p.category ?? null;
    this.todo = p.todo ?? null;
    this.source = p.source ?? null;
    this.status = p.status ?? null;
    this.statusReason = p.statusReason ?? null;
    this.replaces = p.replaces ?? null;
    this.features = p.features ?? [];
    this.requirements = p.requirements ?? [];
    this.stages = p.stages ?? [];
    this.intendedEffect = p.intendedEffect ?? null;
    this.exclusions = p.exclusions ?? null;
    this.userVisibleOutcome = p.userVisibleOutcome ?? null;
    this.defect = p.defect ?? null;
  }

  /** The path of the item's form. */
  get formPath() {
    return `${this.path}/content`;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      path: this.path,
      id: this.id,
      title: this.title,
      category: this.category,
      todo: this.todo,
      source: this.source,
      features: this.features,
      requirements: this.requirements,
      stages: this.stages,
      status: this.status,
      statusReason: this.statusReason,
      replaces: this.replaces,
      intendedEffect: this.intendedEffect,
      exclusions: this.exclusions,
      userVisibleOutcome: this.userVisibleOutcome,
      defect: this.defect === null ? null : this.defect.toJson(),
    };
  }
}

/** The defect detail of a category F item (`DEFDET`). */
class SpecDefectDetail {
  constructor(p) {
    this.path = p.path;
    this.rootCause = p.rootCause ?? null;
    this.escapeNote = p.escapeNote ?? null;
    this.clarifications = p.clarifications ?? [];
    this.regressionTests = p.regressionTests ?? [];
    this.evidence = p.evidence ?? [];
    this.sameGapElsewhere = p.sameGapElsewhere ?? [];
  }

  /** The path of the detail's form. */
  get formPath() {
    return `${this.path}/content`;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      path: this.path,
      rootCause: this.rootCause,
      clarifications: this.clarifications,
      regressionTests: this.regressionTests,
      escapeNote: this.escapeNote,
      evidence: this.evidence.map((e) => e.toJson()),
      sameGapElsewhere: this.sameGapElsewhere.map((g) => g.toJson()),
    };
  }
}

/** One red-green run (`EVIRUN`). */
class SpecEvidenceRun {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.side = p.side ?? null;
    this.commit = p.commit ?? null;
    this.date = p.date ?? null;
    this.result = p.result ?? null;
    this.record = p.record ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      path: this.path,
      id: this.id,
      side: this.side,
      commit: this.commit,
      date: this.date,
      result: this.result,
      record: this.record,
    };
  }
}

/** Another place with the same gap (`GAPCLO`). */
class SpecGapClosure {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.place = p.place ?? null;
    this.closedBy = p.closedBy ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, id: this.id, place: this.place, closedBy: this.closedBy };
  }
}

/** A provider of the release (`PRV`), `PRV-PROV-<n>`. */
class SpecProvider {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.name = p.name ?? null;
    this.kind = p.kind ?? null;
    this.quest = p.quest ?? null;
    this.repository = p.repository ?? null;
    this.forkOrOrganisation = p.forkOrOrganisation ?? null;
    this.specRoot = p.specRoot ?? null;
    this.flow = p.flow ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      path: this.path,
      id: this.id,
      name: this.name,
      kind: this.kind,
      quest: this.quest,
      repository: this.repository,
      forkOrOrganisation: this.forkOrOrganisation,
      specRoot: this.specRoot,
      flow: this.flow,
    };
  }
}

/**
 * A todo a dependency update filed for a dependency change
 * (`spec.generated`).
 */
class SpecGeneratedTodo {
  constructor(p = {}) {
    this.todo = p.todo ?? null;
    this.flow = p.flow ?? null;
    this.flowStatus = p.flowStatus ?? null;
    this.status = p.status ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return { todo: this.todo, flow: this.flow, flowStatus: this.flowStatus, status: this.status };
  }
}

/**
 * One dependency change (an entry of `DEPCH`, `DEP-<n>`): a todo of item type
 * `dependency-change` with the specification's fields under `spec`.
 */
class SpecDependencyChange {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.title = p.title ?? null;
    this.status = p.status ?? null;
    this.due = p.due ?? null;
    this.provider = p.provider ?? null;
    this.form = p.form ?? null;
    this.interface = p.interface ?? null;
    this.neededByChangeItems = p.neededByChangeItems ?? [];
    this.neededByFeatures = p.neededByFeatures ?? [];
    this.neededByStages = p.neededByStages ?? [];
    /** `spec.neededBy.deferred` (dependency change 1.5): the Blueprint's deferred scope items (`DFSCP-…`) that wait for the change. */
    this.neededByDeferred = p.neededByDeferred ?? [];
    this.byContract = p.byContract ?? null;
    this.byImplementation = p.byImplementation ?? null;
    this.neededByRelease = p.neededByRelease ?? null;
    this.state = p.state ?? null;
    this.plannedAvailability = p.plannedAvailability ?? null;
    this.providerRelease = p.providerRelease ?? null;
    this.providerReleaseStatus = p.providerReleaseStatus ?? null;
    this.changeItems = p.changeItems ?? [];
    this.generated = p.generated ?? [];
    this.entry = p.entry ?? new Map();
  }

  /** The entry's address, `<path>#DEP-<n>`. */
  get address() {
    return `${this.path}#${this.id}`;
  }

  /**
   * The product {@link neededByRelease} names, or null when it names a
   * version alone (this product) or nothing.
   */
  get neededByProduct() {
    const named = this.neededByRelease;
    if (named === null) return null;
    const at = named.indexOf('@');
    return at < 0 ? null : named.substring(0, at);
  }

  /** The version {@link neededByRelease} names, or null without one. */
  get neededByVersion() {
    const named = this.neededByRelease;
    if (named === null) return null;
    return named.substring(named.indexOf('@') + 1);
  }

  /**
   * Whether the entry is needed by a release other than `version`: it names
   * one in {@link neededByRelease} and that is not `version`. Such an entry
   * is filed but counts for that release, not for `version`'s gate.
   */
  neededByOtherRelease(version) {
    const v = this.neededByVersion;
    return v !== null && v.length > 0 && v !== version;
  }

  /** The canonical JSON form (without the parsed entry). */
  toJson() {
    return {
      id: this.id,
      title: this.title,
      status: this.status,
      due: this.due,
      provider: this.provider,
      form: this.form,
      interface: this.interface,
      neededBy: {
        changeItems: this.neededByChangeItems,
        features: this.neededByFeatures,
        stages: this.neededByStages,
        deferred: this.neededByDeferred,
        byContract: this.byContract,
        byImplementation: this.byImplementation,
        release: this.neededByRelease,
      },
      state: this.state,
      plannedAvailability: this.plannedAvailability,
      providerRelease: this.providerRelease,
      providerReleaseStatus: this.providerReleaseStatus,
      changeItems: this.changeItems,
      generated: this.generated.map((g) => g.toJson()),
    };
  }
}

/** A synchronization point (`SYNPOI`), `SYNPOI-SYNC-<n>`. */
class SpecSyncPoint {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.partnerProduct = p.partnerProduct ?? null;
    this.partnerRelease = p.partnerRelease ?? null;
    this.position = p.position ?? null;
    this.state = p.state ?? null;
    this.agreedDate = p.agreedDate ?? null;
    this.decision = p.decision ?? null;
    this.sharedSections = p.sharedSections ?? [];
    this.sharedSectionsPath = p.sharedSectionsPath ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      path: this.path,
      id: this.id,
      partnerProduct: this.partnerProduct,
      partnerRelease: this.partnerRelease,
      position: this.position,
      state: this.state,
      agreedDate: this.agreedDate,
      decision: this.decision,
      sharedSections: this.sharedSections,
    };
  }
}

/**
 * One change item's delivery (`DELITE`). The flags are `null` when not
 * written (or not `true` / `false`).
 */
class SpecDeliveredItem {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.changeItem = p.changeItem ?? null;
    this.delivered = p.delivered ?? null;
    this.released = p.released ?? null;
    this.acceptancePassed = p.acceptancePassed ?? null;
    this.dependenciesInProduction = p.dependenciesInProduction ?? null;
    this.enabledForUsers = p.enabledForUsers ?? null;
    this.documentationUpdated = p.documentationUpdated ?? null;
  }

  /** The five conditions by field name, in the model's order. */
  get conditions() {
    return new Map([
      ['released', this.released],
      ['acceptancePassed', this.acceptancePassed],
      ['dependenciesInProduction', this.dependenciesInProduction],
      ['enabledForUsers', this.enabledForUsers],
      ['documentationUpdated', this.documentationUpdated],
    ]);
  }

  /** The canonical JSON form. */
  toJson() {
    const out = {
      path: this.path,
      id: this.id,
      changeItem: this.changeItem,
      delivered: this.delivered,
    };
    for (const [k, v] of this.conditions) out[k] = v;
    return out;
  }
}

/** A feature switched off after a late slip (`SWOFEA`). */
class SpecSwitchedOffFeature {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.feature = p.feature ?? null;
    this.dependency = p.dependency ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, id: this.id, feature: this.feature, dependency: this.dependency };
  }
}

/** A feature's delivery status in the release (`FEDLST`). */
class SpecFeatureStatus {
  constructor(p) {
    this.path = p.path;
    this.id = p.id;
    this.feature = p.feature ?? null;
    this.status = p.status ?? null;
  }

  /** The canonical JSON form. */
  toJson() {
    return { path: this.path, id: this.id, feature: this.feature, status: this.status };
  }
}

/** The delivery record (`DLR`), written at the release. */
class SpecDeliveryRecord {
  constructor(p) {
    this.path = p.path;
    this.present = p.present ?? false;
    this.stagesDelivered = p.stagesDelivered ?? [];
    this.changeReport = p.changeReport ?? null;
    this.items = p.items ?? [];
    this.switchedOff = p.switchedOff ?? [];
    this.featureStatus = p.featureStatus ?? [];
  }

  /** The path of the record's form. */
  get formPath() {
    return `${this.path}/content`;
  }

  /** The canonical JSON form. */
  toJson() {
    return {
      path: this.path,
      present: this.present,
      stagesDelivered: this.stagesDelivered,
      changeReport: this.changeReport,
      items: this.items.map((i) => i.toJson()),
      switchedOff: this.switchedOff.map((s) => s.toJson()),
      featureStatus: this.featureStatus.map((f) => f.toJson()),
    };
  }
}

/**
 * A release's `PRM` read with its set: the release, its change set, its
 * providers, dependency changes, synchronization points, impact set
 * reference and delivery record.
 */
class SpecRelease {
  /** @internal Builds a release; {@link SpecRelease.read} is the way in. */
  constructor(p) {
    this.set = p.set;
    this.prmName = p.prmName;
    this.prm = p.prm;
    this.blueprintName = p.blueprintName;
    this.release = p.release;
    this.changeItems = p.changeItems;
    this.changeSetPath = p.changeSetPath;
    this.providers = p.providers;
    this.dependencyChanges = p.dependencyChanges;
    this.dependencyChangesPath = p.dependencyChangesPath;
    this.dependencyChangesError = p.dependencyChangesError;
    this.syncPoints = p.syncPoints;
    this.impactSetPath = p.impactSetPath;
    this.impactSet = p.impactSet;
    this.deliveryRecord = p.deliveryRecord;
  }

  /** The Blueprint document, or `null`. */
  get blueprint() {
    return this.blueprintName === null ? null : this.set.get(this.blueprintName);
  }

  /** The change item `id` (`CHI-ITEM-<n>`), or `null`. */
  item(id) {
    for (const i of this.changeItems) {
      if (i.id === id) return i;
    }
    return null;
  }

  /** `<product>@<version>`, the release's name in a product's line. */
  get label() {
    return `${this.release.product ?? '?'}@${this.release.version ?? '?'}`;
  }

  /**
   * Reads the release of `set`: its `PRM` document (root section id `PRM`)
   * and its Blueprint (`SBP`, `null` when absent). A set without a `PRM`
   * answers `null`. A set never holds two documents of one root:
   * {@link SpecDocumentSet} refuses them (`sameRoot`, or `overlap` for
   * fragments that both write the release).
   */
  static read(set) {
    const prmName = set.nameOf(K_PRM_ROOT_SECTION_ID);
    if (prmName === null) return null;
    const prm = set.get(prmName);
    const rootType = set.rootOf(prmName);
    const tree = buildSomMetaTree(set.model, rootType);
    return new _Reader(set, prmName, prm, tree).read();
  }

  /** The canonical JSON form the corpus compares. */
  toJson() {
    return {
      prm: this.prmName,
      blueprint: this.blueprintName,
      release: this.release.toJson(),
      changeSet: this.changeSetPath,
      changeItems: this.changeItems.map((i) => i.toJson()),
      providers: this.providers.map((p) => p.toJson()),
      dependencyChanges: this.dependencyChanges.map((d) => d.toJson()),
      dependencyChangesError: this.dependencyChangesError,
      syncPoints: this.syncPoints.map((s) => s.toJson()),
      impactSet: this.impactSet,
      deliveryRecord: this.deliveryRecord.toJson(),
    };
  }
}

/** A comma-separated value as its items, trimmed, empty ones dropped. */
function splitReleaseList(value) {
  const out = [];
  for (const s of (value ?? '').split(',')) {
    const t = s.trim();
    if (t !== '') out.push(t);
  }
  return out;
}

class _Reader {
  constructor(set, prmName, doc, tree) {
    this.set = set;
    this.prmName = prmName;
    this.doc = doc;
    this.tree = tree;
  }

  read() {
    const doc = this.doc;
    const root = this.tree.root;
    const rootPath = root.segment;

    const rel = root.childByMember('release');
    const relPath = _join(rootPath, rel);
    const relForm = this._form(relPath, rel);
    const f = (m, k) => m.get(k) ?? null;
    const release = new SpecReleasePart({
      path: `${relPath}/content`,
      product: f(relForm, 'product'),
      version: f(relForm, 'version'),
      kind: f(relForm, 'kind'),
      line: f(relForm, 'line'),
      releasePath: f(relForm, 'path'),
      status: f(relForm, 'status'),
      base: f(relForm, 'base'),
      plannedStart: f(relForm, 'plannedStart'),
      actualStart: f(relForm, 'actualStart'),
      plannedRelease: f(relForm, 'plannedRelease'),
      actualRelease: f(relForm, 'actualRelease'),
      tag: f(relForm, 'tag'),
      nextReview: f(relForm, 'nextReview'),
      takenIn: this._items(relPath, rel, 'takenIn').map(
        ([p, id, v]) =>
          new SpecTakenInRelease({ path: p, id, version: f(v, 'version'), date: f(v, 'date') }),
      ),
      replays: this._items(relPath, rel, 'replays').map(
        ([p, id, v]) => new SpecReplayedRelease({ path: p, id, version: f(v, 'version') }),
      ),
      owedReplays: this._items(relPath, rel, 'owedReplays').map(
        ([p, id, v]) =>
          new SpecOwedReplay({ path: p, id, version: f(v, 'version'), date: f(v, 'date') }),
      ),
    });

    const changeSet = root.childByMember('changeSet');
    const changeItems = [];
    for (const [p, id, v] of this._items(rootPath, root, 'changeSet')) {
      const element = changeSet?.elementNode ?? null;
      const defectNode = element?.childByMember('defectDetail') ?? null;
      const defectPath = _join(p, defectNode);
      let defect = null;
      if (defectNode !== null && doc.hasValuesUnder(defectPath)) {
        const df = this._form(defectPath, defectNode);
        defect = new SpecDefectDetail({
          path: defectPath,
          rootCause: f(df, 'rootCause'),
          clarifications: splitReleaseList(f(df, 'clarifications')),
          regressionTests: splitReleaseList(f(df, 'regressionTests')),
          escapeNote: f(df, 'escapeNote'),
          evidence: this._items(defectPath, defectNode, 'evidence').map(
            ([ep, eid, ef]) =>
              new SpecEvidenceRun({
                path: ep,
                id: eid,
                side: f(ef, 'side'),
                commit: f(ef, 'commit'),
                date: f(ef, 'date'),
                result: f(ef, 'result'),
                record: f(ef, 'path'),
              }),
          ),
          sameGapElsewhere: this._items(defectPath, defectNode, 'sameGapElsewhere').map(
            ([gp, gid, gf]) =>
              new SpecGapClosure({
                path: gp,
                id: gid,
                place: f(gf, 'place'),
                closedBy: f(gf, 'closedBy'),
              }),
          ),
        });
      }
      changeItems.push(
        new SpecChangeItem({
          path: p,
          id,
          title: doc.headline(p),
          category: f(v, 'category'),
          todo: f(v, 'todo'),
          source: f(v, 'source'),
          features: splitReleaseList(f(v, 'features')),
          requirements: splitReleaseList(f(v, 'requirements')),
          stages: splitReleaseList(f(v, 'stages')),
          status: f(v, 'status'),
          statusReason: f(v, 'statusReason'),
          replaces: f(v, 'replaces'),
          intendedEffect: f(v, 'intendedEffect'),
          exclusions: f(v, 'exclusions'),
          userVisibleOutcome: f(v, 'userVisibleOutcome'),
          defect,
        }),
      );
    }

    const providers = this._items(rootPath, root, 'providers').map(
      ([p, id, v]) =>
        new SpecProvider({
          path: p,
          id,
          name: doc.headline(p),
          kind: f(v, 'kind'),
          quest: f(v, 'quest'),
          repository: f(v, 'repository'),
          forkOrOrganisation: f(v, 'forkOrOrganisation'),
          specRoot: f(v, 'specRoot'),
          flow: f(v, 'flow'),
        }),
    );

    const syncNode = root.childByMember('synchronizationPoints');
    const syncPoints = [];
    for (const [p, id, v] of this._items(rootPath, root, 'synchronizationPoints')) {
      const shared = syncNode?.elementNode?.childByMember('sharedSections') ?? null;
      const sharedPath = shared === null ? null : _join(p, shared);
      syncPoints.push(
        new SpecSyncPoint({
          path: p,
          id,
          partnerProduct: f(v, 'partnerProduct'),
          partnerRelease: f(v, 'partnerRelease'),
          position: f(v, 'position'),
          state: f(v, 'state'),
          agreedDate: f(v, 'agreedDate'),
          decision: f(v, 'decision'),
          sharedSections:
            sharedPath === null ? [] : splitReleaseList(doc.formField(sharedPath, 'refs')),
          sharedSectionsPath: sharedPath,
        }),
      );
    }

    const depNode = root.childByMember('dependencyChanges');
    const depPath = `${_join(rootPath, depNode)}/content`;
    const deps = [];
    let depError = null;
    try {
      const value = embedded(doc, depPath);
      if (Array.isArray(value)) {
        for (const e of value) {
          if (e instanceof Map) deps.push(_dependencyChange(depPath, e));
        }
      }
    } catch (e) {
      if (!(e instanceof SpecEmbeddedException)) throw e;
      depError = e.code;
    }

    const impactNode = root.childByMember('impactSet');
    const impactPath = `${_join(rootPath, impactNode)}/content`;

    const dlrNode = root.childByMember('deliveryRecord');
    const dlrPath = _join(rootPath, dlrNode);
    const dlrForm = this._form(dlrPath, dlrNode);
    const deliveryRecord = new SpecDeliveryRecord({
      path: dlrPath,
      present: doc.hasValuesUnder(dlrPath),
      stagesDelivered: splitReleaseList(f(dlrForm, 'stagesDelivered')),
      changeReport: f(dlrForm, 'changeReport'),
      items: this._items(dlrPath, dlrNode, 'items').map(
        ([p, id, v]) =>
          new SpecDeliveredItem({
            path: p,
            id,
            changeItem: f(v, 'changeItem'),
            delivered: _bool(f(v, 'delivered')),
            released: _bool(f(v, 'released')),
            acceptancePassed: _bool(f(v, 'acceptancePassed')),
            dependenciesInProduction: _bool(f(v, 'dependenciesInProduction')),
            enabledForUsers: _bool(f(v, 'enabledForUsers')),
            documentationUpdated: _bool(f(v, 'documentationUpdated')),
          }),
      ),
      switchedOff: this._items(dlrPath, dlrNode, 'switchedOff').map(
        ([p, id, v]) =>
          new SpecSwitchedOffFeature({
            path: p,
            id,
            feature: f(v, 'feature'),
            dependency: f(v, 'dependency'),
          }),
      ),
      featureStatus: this._items(dlrPath, dlrNode, 'featureStatus').map(
        ([p, id, v]) =>
          new SpecFeatureStatus({ path: p, id, feature: f(v, 'feature'), status: f(v, 'status') }),
      ),
    });

    return new SpecRelease({
      set: this.set,
      prmName: this.prmName,
      prm: doc,
      blueprintName: this.set.nameOf(K_BLUEPRINT_ROOT_SECTION_ID),
      release,
      changeItems: Object.freeze(changeItems),
      changeSetPath: _join(rootPath, changeSet),
      providers: Object.freeze(providers),
      dependencyChanges: Object.freeze(deps),
      dependencyChangesPath: depPath,
      dependencyChangesError: depError,
      syncPoints: Object.freeze(syncPoints),
      impactSetPath: impactPath,
      impactSet: doc.formField(impactPath, 'path'),
      deliveryRecord,
    });
  }

  /**
   * The values of the class-level form of the section `node` at `path` (its
   * `content` form member).
   */
  _form(path, node) {
    const form = node?.childByMember('content') ?? null;
    const formPath = `${path}/${form?.segment ?? 'content'}`;
    const out = new Map();
    for (const name of this.doc.formFieldNames(formPath)) {
      out.set(name, this.doc.formField(formPath, name));
    }
    return out;
  }

  /**
   * The items of the list member `member` of `owner` at `ownerPath`: (item
   * path, effective id, the values of the item's form).
   */
  _items(ownerPath, owner, member) {
    const list = owner?.childByMember(member) ?? null;
    if (list === null) return [];
    const listPath = _join(ownerPath, list);
    const pattern = list.sectionIdPattern ?? list.elementNode?.sectionIdPattern ?? null;
    const items = this.doc.listItems(listPath);
    return items.map((item, i) => [
      item,
      effectiveListItemSectionId(
        this.doc.itemSectionId(item),
        pattern,
        i + 1,
        list.memberName ?? list.segment,
      ),
      this._form(item, list.elementNode),
    ]);
  }
}

function _join(path, node) {
  return node === null ? path : `${path}/${node.segment}`;
}

function _bool(v) {
  return v === 'true' ? true : v === 'false' ? false : null;
}

/**
 * A scalar of the parsed YAML as text: a string as it is, a whole number
 * without a fraction, `true` / `false` (Dart's `_scalarText`).
 */
function _scalarText(v) {
  if (v instanceof YamlFloat) {
    const x = v.value;
    if (Number.isFinite(x) && x === Math.trunc(x)) return BigInt(x).toString();
    if (Number.isNaN(x)) return 'NaN';
    if (!Number.isFinite(x)) return x > 0 ? 'Infinity' : '-Infinity';
    return String(x);
  }
  return String(v);
}

function _str(v) {
  return v === null || v === undefined || v instanceof Map || Array.isArray(v)
    ? null
    : _scalarText(v);
}

function _strs(v) {
  const out = [];
  if (Array.isArray(v)) {
    for (const x of v) {
      const s = _str(x);
      if (s !== null) out.push(s);
    }
  }
  return out;
}

function _dependencyChange(path, entry) {
  const specValue = entry.get('spec');
  const spec = specValue instanceof Map ? specValue : new Map();
  const neededByValue = spec.get('neededBy');
  const neededBy = neededByValue instanceof Map ? neededByValue : new Map();
  const generatedValue = spec.get('generated');
  const generated = [];
  if (Array.isArray(generatedValue)) {
    for (const g of generatedValue) {
      if (g instanceof Map) {
        generated.push(
          new SpecGeneratedTodo({
            todo: _str(g.get('todo')),
            flow: _str(g.get('flow')),
            flowStatus: _str(g.get('flowStatus')),
            status: _str(g.get('status')),
          }),
        );
      }
    }
  }
  const copy = new Map();
  for (const [k, v] of entry) copy.set(String(k), v);
  return new SpecDependencyChange({
    path,
    id: _str(entry.get('id')) ?? '',
    title: _str(entry.get('title')),
    status: _str(entry.get('status')),
    due: _str(entry.get('due')),
    provider: _str(spec.get('provider')),
    form: _str(spec.get('form')),
    interface: _str(spec.get('interface')),
    neededByChangeItems: _strs(neededBy.get('changeItems')),
    neededByFeatures: _strs(neededBy.get('features')),
    neededByStages: _strs(neededBy.get('stages')),
    neededByDeferred: _strs(neededBy.get('deferred')),
    byContract: _str(neededBy.get('byContract')),
    byImplementation: _str(neededBy.get('byImplementation')),
    neededByRelease: _str(neededBy.get('release')),
    state: _str(spec.get('state')),
    plannedAvailability: _str(spec.get('plannedAvailability')),
    providerRelease: _str(spec.get('providerRelease')),
    providerReleaseStatus: _str(spec.get('providerReleaseStatus')),
    changeItems: _strs(spec.get('changeItems')),
    generated,
    entry: copy,
  });
}

module.exports = {
  K_PRM_ROOT_SECTION_ID,
  K_BLUEPRINT_ROOT_SECTION_ID,
  SpecReleasePart,
  SpecTakenInRelease,
  SpecReplayedRelease,
  SpecOwedReplay,
  SpecChangeItem,
  SpecDefectDetail,
  SpecEvidenceRun,
  SpecGapClosure,
  SpecProvider,
  SpecGeneratedTodo,
  SpecDependencyChange,
  SpecSyncPoint,
  SpecDeliveredItem,
  SpecSwitchedOffFeature,
  SpecFeatureStatus,
  SpecDeliveryRecord,
  SpecRelease,
  splitReleaseList,
};
