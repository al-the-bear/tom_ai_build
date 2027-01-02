/**
 * The release document `PRM` (`D14ProductReleaseManagement`) read into one
 * model with the release's working copy of the Solution Blueprint
 * (`tom_specs_model_rules.md` §2.7; `tom_specs_release_cycles.md`
 * §RCY-PRM-CHK). A port of
 * `tom_som_dart_runtime/lib/src/release/spec_release.dart`.
 *
 * {@link SpecRelease.read} finds the two in a {@link SpecDocumentSet} and
 * answers typed views of the `PRM`'s parts. Every value is read as written —
 * enum values as their names (`inWork`, `fDefect`), dates as their text — so a
 * view says what the document holds and the checks (`releaseChecks`) say what
 * is wrong with it. Navigation follows the model's member names, so the views
 * read any model that declares the `PRM`'s classes.
 */

import { SpecDocument } from '../spec_document';
import { SpecDocumentSet } from '../spec_document_set';
import { SpecEmbeddedException, embedded } from '../spec_embedded';
import { SomMetaNode, SomMetaTree } from '../spec_meta';
import { buildSomMetaTree } from '../spec_meta_bridge';
import { effectiveListItemSectionId } from '../spec_section_id';
import { YamlFloat } from '../yaml';

/** The section id of the release document's root. */
export const K_PRM_ROOT_SECTION_ID = 'PRM';

/** The section id of the Solution Blueprint's root. */
export const K_BLUEPRINT_ROOT_SECTION_ID = 'SBP';

/** The `REL` part: the release this document records. */
export class SpecReleasePart {
  /** The path of the release's form (`PRM/release/content`). */
  readonly path: string;
  /** The form's values, by field name, as written; absent fields are `null`. */
  readonly product: string | null;
  readonly version: string | null;
  readonly kind: string | null;
  readonly line: string | null;
  readonly releasePath: string | null;
  readonly status: string | null;
  readonly base: string | null;
  /** The dates, as written (ISO 8601). */
  readonly plannedStart: string | null;
  readonly actualStart: string | null;
  readonly plannedRelease: string | null;
  readonly actualRelease: string | null;
  /** The git tag, and the next review of the release plan. */
  readonly tag: string | null;
  readonly nextReview: string | null;
  /** The releases of other lines taken in (`TAKREL`), in list order. */
  readonly takenIn: readonly SpecTakenInRelease[];
  /** The releases replayed (`REPREL`), in list order. */
  readonly replays: readonly SpecReplayedRelease[];
  /**
   * The releases of other lines this release owes a replay of (`OWEREP`),
   * in list order.
   */
  readonly owedReplays: readonly SpecOwedReplay[];

  constructor(p: {
    path: string;
    product?: string | null;
    version?: string | null;
    kind?: string | null;
    line?: string | null;
    releasePath?: string | null;
    status?: string | null;
    base?: string | null;
    plannedStart?: string | null;
    actualStart?: string | null;
    plannedRelease?: string | null;
    actualRelease?: string | null;
    tag?: string | null;
    nextReview?: string | null;
    takenIn?: readonly SpecTakenInRelease[];
    replays?: readonly SpecReplayedRelease[];
    owedReplays?: readonly SpecOwedReplay[];
  }) {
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
  toJson(): Record<string, unknown> {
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
export class SpecTakenInRelease {
  /** The entry's path and its id. */
  readonly path: string;
  readonly id: string;
  /** The version taken in and the date of the take-in. */
  readonly version: string | null;
  readonly date: string | null;

  constructor(p: { path: string; id: string; version?: string | null; date?: string | null }) {
    this.path = p.path;
    this.id = p.id;
    this.version = p.version ?? null;
    this.date = p.date ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { path: this.path, id: this.id, version: this.version, date: this.date };
  }
}

/** A release whose change items this release replays (`REPREL`). */
export class SpecReplayedRelease {
  /** The entry's path and id. */
  readonly path: string;
  readonly id: string;
  /** The version replayed. */
  readonly version: string | null;

  constructor(p: { path: string; id: string; version?: string | null }) {
    this.path = p.path;
    this.id = p.id;
    this.version = p.version ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { path: this.path, id: this.id, version: this.version };
  }
}

/** A release of another line this release owes a replay of (`OWEREP`). */
export class SpecOwedReplay {
  /** The entry's path and id. */
  readonly path: string;
  readonly id: string;
  /** The version owed a replay, and the date the debt was recorded. */
  readonly version: string | null;
  readonly date: string | null;

  constructor(p: { path: string; id: string; version?: string | null; date?: string | null }) {
    this.path = p.path;
    this.id = p.id;
    this.version = p.version ?? null;
    this.date = p.date ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { path: this.path, id: this.id, version: this.version, date: this.date };
  }
}

/** One change item of the change set (`CHI`), `CHI-ITEM-<n>`. */
export class SpecChangeItem {
  /** The item's path (`PRM/CHI-ITEM-LST-1`) and its id (`CHI-ITEM-1`). */
  readonly path: string;
  readonly id: string;
  /** Its title: the item's headline. */
  readonly title: string | null;
  /** The form's values as written. */
  readonly category: string | null;
  readonly todo: string | null;
  readonly source: string | null;
  readonly status: string | null;
  readonly statusReason: string | null;
  readonly replaces: string | null;
  /**
   * The Blueprint features, requirements and stages it concerns, in the
   * order written.
   */
  readonly features: readonly string[];
  readonly requirements: readonly string[];
  readonly stages: readonly string[];
  /** Its intent, as written. */
  readonly intendedEffect: string | null;
  readonly exclusions: string | null;
  readonly userVisibleOutcome: string | null;
  /** The defect detail (`DEFDET`); `null` when it holds no value. */
  readonly defect: SpecDefectDetail | null;

  constructor(p: {
    path: string;
    id: string;
    title?: string | null;
    category?: string | null;
    todo?: string | null;
    source?: string | null;
    status?: string | null;
    statusReason?: string | null;
    replaces?: string | null;
    features?: readonly string[];
    requirements?: readonly string[];
    stages?: readonly string[];
    intendedEffect?: string | null;
    exclusions?: string | null;
    userVisibleOutcome?: string | null;
    defect?: SpecDefectDetail | null;
  }) {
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
  get formPath(): string {
    return `${this.path}/content`;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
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
export class SpecDefectDetail {
  /** The detail's path (`<item>/defectDetail`). */
  readonly path: string;
  /** The root cause (`f1TestNotDerived` …) and the escape note, as written. */
  readonly rootCause: string | null;
  readonly escapeNote: string | null;
  /** The clarifications and the regression tests, in the order written. */
  readonly clarifications: readonly string[];
  readonly regressionTests: readonly string[];
  /** The red-green evidence (`EVIRUN`), in list order. */
  readonly evidence: readonly SpecEvidenceRun[];
  /** The other places with the same gap (`GAPCLO`), in list order. */
  readonly sameGapElsewhere: readonly SpecGapClosure[];

  constructor(p: {
    path: string;
    rootCause?: string | null;
    escapeNote?: string | null;
    clarifications?: readonly string[];
    regressionTests?: readonly string[];
    evidence?: readonly SpecEvidenceRun[];
    sameGapElsewhere?: readonly SpecGapClosure[];
  }) {
    this.path = p.path;
    this.rootCause = p.rootCause ?? null;
    this.escapeNote = p.escapeNote ?? null;
    this.clarifications = p.clarifications ?? [];
    this.regressionTests = p.regressionTests ?? [];
    this.evidence = p.evidence ?? [];
    this.sameGapElsewhere = p.sameGapElsewhere ?? [];
  }

  /** The path of the detail's form. */
  get formPath(): string {
    return `${this.path}/content`;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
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
export class SpecEvidenceRun {
  /** The entry's path and id. */
  readonly path: string;
  readonly id: string;
  /**
   * Its values as written: `base` / `release`, the commit, the date,
   * `fail` / `pass`, and the run's record (`evidence/<item>/…`).
   */
  readonly side: string | null;
  readonly commit: string | null;
  readonly date: string | null;
  readonly result: string | null;
  readonly record: string | null;

  constructor(p: {
    path: string;
    id: string;
    side?: string | null;
    commit?: string | null;
    date?: string | null;
    result?: string | null;
    record?: string | null;
  }) {
    this.path = p.path;
    this.id = p.id;
    this.side = p.side ?? null;
    this.commit = p.commit ?? null;
    this.date = p.date ?? null;
    this.result = p.result ?? null;
    this.record = p.record ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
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
export class SpecGapClosure {
  /** The entry's path and id. */
  readonly path: string;
  readonly id: string;
  /** The section path with the gap, and the item that closes it. */
  readonly place: string | null;
  readonly closedBy: string | null;

  constructor(p: { path: string; id: string; place?: string | null; closedBy?: string | null }) {
    this.path = p.path;
    this.id = p.id;
    this.place = p.place ?? null;
    this.closedBy = p.closedBy ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { path: this.path, id: this.id, place: this.place, closedBy: this.closedBy };
  }
}

/** A provider of the release (`PRV`), `PRV-PROV-<n>`. */
export class SpecProvider {
  /** The entry's path and id. */
  readonly path: string;
  readonly id: string;
  /** Its name: the entry's headline. */
  readonly name: string | null;
  /** Its values as written. */
  readonly kind: string | null;
  readonly quest: string | null;
  readonly repository: string | null;
  readonly forkOrOrganisation: string | null;
  readonly specRoot: string | null;
  readonly flow: string | null;

  constructor(p: {
    path: string;
    id: string;
    name?: string | null;
    kind?: string | null;
    quest?: string | null;
    repository?: string | null;
    forkOrOrganisation?: string | null;
    specRoot?: string | null;
    flow?: string | null;
  }) {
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
  toJson(): Record<string, unknown> {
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
export class SpecGeneratedTodo {
  /** `<quest>/<id>`, the flow it runs in, its flow status and todo status. */
  readonly todo: string | null;
  readonly flow: string | null;
  readonly flowStatus: string | null;
  readonly status: string | null;

  constructor(
    p: {
      todo?: string | null;
      flow?: string | null;
      flowStatus?: string | null;
      status?: string | null;
    } = {},
  ) {
    this.todo = p.todo ?? null;
    this.flow = p.flow ?? null;
    this.flowStatus = p.flowStatus ?? null;
    this.status = p.status ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { todo: this.todo, flow: this.flow, flowStatus: this.flowStatus, status: this.status };
  }
}

/**
 * One dependency change (an entry of `DEPCH`, `DEP-<n>`): a todo of item type
 * `dependency-change` with the specification's fields under `spec`.
 */
export class SpecDependencyChange {
  /** The embedded member's path (`PRM/dependencyChanges/content`). */
  readonly path: string;
  /** The entry's key, `DEP-<n>`. */
  readonly id: string;
  /**
   * The todo's title, status and due date (the provider's expected
   * availability), as written.
   */
  readonly title: string | null;
  readonly status: string | null;
  readonly due: string | null;
  /** `spec.provider`, `spec.form` and `spec.interface`. */
  readonly provider: string | null;
  readonly form: string | null;
  readonly interface: string | null;
  /**
   * `spec.neededBy`: the change items, features and stages that need it, and
   * the phases by which.
   */
  readonly neededByChangeItems: readonly string[];
  readonly neededByFeatures: readonly string[];
  readonly neededByStages: readonly string[];
  /**
   * `spec.neededBy.deferred` (dependency change 1.5): the Blueprint's
   * deferred scope items (`DFSCP-…`) that wait for the change.
   */
  readonly neededByDeferred: readonly string[];
  /** `spec.neededBy.byContract` and `byImplementation`. */
  readonly byContract: string | null;
  readonly byImplementation: string | null;
  /**
   * `spec.neededBy.release` (dependency change 1.3): the later release that
   * needs the change, `<version>` or `<product>@<version>` as written; null
   * when it is this release's own. Such an entry is filed now, counts for
   * that release's dependency gate, and that release's folder creation
   * carries it over as its own; its phases are that release's.
   */
  readonly neededByRelease: string | null;
  /**
   * The planning state the dependency update writes (dependency change 1.2):
   * `spec.state`, `spec.plannedAvailability`, and for a candidate a TomSpecs
   * provider took `spec.providerRelease` (`<product>@<version>`) with
   * `spec.providerReleaseStatus`.
   */
  readonly state: string | null;
  readonly plannedAvailability: string | null;
  readonly providerRelease: string | null;
  readonly providerReleaseStatus: string | null;
  /** `spec.changeItems`: `<product>@<version>#CHI-ITEM-<n>`. */
  readonly changeItems: readonly string[];
  /** `spec.generated`, in order. */
  readonly generated: readonly SpecGeneratedTodo[];
  /** The entry as parsed, keys in their written order. */
  readonly entry: ReadonlyMap<string, unknown>;

  constructor(p: {
    path: string;
    id: string;
    title?: string | null;
    status?: string | null;
    due?: string | null;
    provider?: string | null;
    form?: string | null;
    interface?: string | null;
    neededByChangeItems?: readonly string[];
    neededByFeatures?: readonly string[];
    neededByStages?: readonly string[];
    neededByDeferred?: readonly string[];
    byContract?: string | null;
    byImplementation?: string | null;
    neededByRelease?: string | null;
    state?: string | null;
    plannedAvailability?: string | null;
    providerRelease?: string | null;
    providerReleaseStatus?: string | null;
    changeItems?: readonly string[];
    generated?: readonly SpecGeneratedTodo[];
    entry?: ReadonlyMap<string, unknown>;
  }) {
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
  get address(): string {
    return `${this.path}#${this.id}`;
  }

  /**
   * The product {@link neededByRelease} names, or null when it names a
   * version alone (this product) or nothing.
   */
  get neededByProduct(): string | null {
    const named = this.neededByRelease;
    if (named === null) return null;
    const at = named.indexOf('@');
    return at < 0 ? null : named.substring(0, at);
  }

  /** The version {@link neededByRelease} names, or null without one. */
  get neededByVersion(): string | null {
    const named = this.neededByRelease;
    if (named === null) return null;
    return named.substring(named.indexOf('@') + 1);
  }

  /**
   * Whether the entry is needed by a release other than `version`: it names
   * one in {@link neededByRelease} and that is not `version`. Such an entry
   * is filed but counts for that release, not for `version`'s gate.
   */
  neededByOtherRelease(version: string | null): boolean {
    const v = this.neededByVersion;
    return v !== null && v.length > 0 && v !== version;
  }

  /** The canonical JSON form (without the parsed entry). */
  toJson(): Record<string, unknown> {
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
export class SpecSyncPoint {
  /** The entry's path and id. */
  readonly path: string;
  readonly id: string;
  /** Its values as written. */
  readonly partnerProduct: string | null;
  readonly partnerRelease: string | null;
  readonly position: string | null;
  readonly state: string | null;
  readonly agreedDate: string | null;
  readonly decision: string | null;
  /** The shared sections it covers (`SHSEC` ids), in the order written. */
  readonly sharedSections: readonly string[];
  /**
   * The path of the shared sections' reference form, or `null` when the
   * model declares none.
   */
  readonly sharedSectionsPath: string | null;

  constructor(p: {
    path: string;
    id: string;
    partnerProduct?: string | null;
    partnerRelease?: string | null;
    position?: string | null;
    state?: string | null;
    agreedDate?: string | null;
    decision?: string | null;
    sharedSections?: readonly string[];
    sharedSectionsPath?: string | null;
  }) {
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
  toJson(): Record<string, unknown> {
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
export class SpecDeliveredItem {
  /** The entry's path and id. */
  readonly path: string;
  readonly id: string;
  /** The change item it records. */
  readonly changeItem: string | null;
  /**
   * Delivered, and the five delivery conditions
   * (`tom_specs_release_cycles.md` §RCY-PRM-DLV).
   */
  readonly delivered: boolean | null;
  readonly released: boolean | null;
  readonly acceptancePassed: boolean | null;
  readonly dependenciesInProduction: boolean | null;
  readonly enabledForUsers: boolean | null;
  readonly documentationUpdated: boolean | null;

  constructor(p: {
    path: string;
    id: string;
    changeItem?: string | null;
    delivered?: boolean | null;
    released?: boolean | null;
    acceptancePassed?: boolean | null;
    dependenciesInProduction?: boolean | null;
    enabledForUsers?: boolean | null;
    documentationUpdated?: boolean | null;
  }) {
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
  get conditions(): ReadonlyMap<string, boolean | null> {
    return new Map<string, boolean | null>([
      ['released', this.released],
      ['acceptancePassed', this.acceptancePassed],
      ['dependenciesInProduction', this.dependenciesInProduction],
      ['enabledForUsers', this.enabledForUsers],
      ['documentationUpdated', this.documentationUpdated],
    ]);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    const out: Record<string, unknown> = {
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
export class SpecSwitchedOffFeature {
  /** The entry's path and id. */
  readonly path: string;
  readonly id: string;
  /** The feature and the dependency that missed its deadline. */
  readonly feature: string | null;
  readonly dependency: string | null;

  constructor(p: { path: string; id: string; feature?: string | null; dependency?: string | null }) {
    this.path = p.path;
    this.id = p.id;
    this.feature = p.feature ?? null;
    this.dependency = p.dependency ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { path: this.path, id: this.id, feature: this.feature, dependency: this.dependency };
  }
}

/** A feature's delivery status in the release (`FEDLST`). */
export class SpecFeatureStatus {
  /** The entry's path and id. */
  readonly path: string;
  readonly id: string;
  /** The feature and its delivery status, as written. */
  readonly feature: string | null;
  readonly status: string | null;

  constructor(p: { path: string; id: string; feature?: string | null; status?: string | null }) {
    this.path = p.path;
    this.id = p.id;
    this.feature = p.feature ?? null;
    this.status = p.status ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { path: this.path, id: this.id, feature: this.feature, status: this.status };
  }
}

/** The delivery record (`DLR`), written at the release. */
export class SpecDeliveryRecord {
  /** The record's path (`PRM/deliveryRecord`). */
  readonly path: string;
  /** Whether the record holds any value. */
  readonly present: boolean;
  /** The stages delivered, in the order written. */
  readonly stagesDelivered: readonly string[];
  /** The path of the exported release change report. */
  readonly changeReport: string | null;
  /** Per change item (`DELITE`), in list order. */
  readonly items: readonly SpecDeliveredItem[];
  /** The features switched off after a late slip (`SWOFEA`). */
  readonly switchedOff: readonly SpecSwitchedOffFeature[];
  /** Where each feature of the release stands (`FEDLST`). */
  readonly featureStatus: readonly SpecFeatureStatus[];

  constructor(p: {
    path: string;
    present?: boolean;
    stagesDelivered?: readonly string[];
    changeReport?: string | null;
    items?: readonly SpecDeliveredItem[];
    switchedOff?: readonly SpecSwitchedOffFeature[];
    featureStatus?: readonly SpecFeatureStatus[];
  }) {
    this.path = p.path;
    this.present = p.present ?? false;
    this.stagesDelivered = p.stagesDelivered ?? [];
    this.changeReport = p.changeReport ?? null;
    this.items = p.items ?? [];
    this.switchedOff = p.switchedOff ?? [];
    this.featureStatus = p.featureStatus ?? [];
  }

  /** The path of the record's form. */
  get formPath(): string {
    return `${this.path}/content`;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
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

/** The parts of a {@link SpecRelease}, as {@link SpecRelease.read} reads them. */
export interface SpecReleaseInit {
  set: SpecDocumentSet;
  prmName: string;
  prm: SpecDocument;
  blueprintName: string | null;
  release: SpecReleasePart;
  changeItems: readonly SpecChangeItem[];
  changeSetPath: string;
  providers: readonly SpecProvider[];
  dependencyChanges: readonly SpecDependencyChange[];
  dependencyChangesPath: string;
  dependencyChangesError: string | null;
  syncPoints: readonly SpecSyncPoint[];
  impactSetPath: string;
  impactSet: string | null;
  deliveryRecord: SpecDeliveryRecord;
}

/**
 * A release's `PRM` read with its set: the release, its change set, its
 * providers, dependency changes, synchronization points, impact set
 * reference and delivery record.
 */
export class SpecRelease {
  /** The set the release was read from. */
  readonly set: SpecDocumentSet;
  /** The `PRM` document's name in the set. */
  readonly prmName: string;
  /** The `PRM` document. */
  readonly prm: SpecDocument;
  /** The Blueprint's name in the set, or `null` when the set holds none. */
  readonly blueprintName: string | null;
  /** The release part. */
  readonly release: SpecReleasePart;
  /** The change items, in list order. */
  readonly changeItems: readonly SpecChangeItem[];
  /** The path of the change set list (`PRM/CHI-ITEM-LST`). */
  readonly changeSetPath: string;
  /** The providers, in list order. */
  readonly providers: readonly SpecProvider[];
  /** The dependency changes, in entry order. */
  readonly dependencyChanges: readonly SpecDependencyChange[];
  /** The path of the dependency changes' embedded member. */
  readonly dependencyChangesPath: string;
  /**
   * Why the dependency changes could not be read (the `SpecValidationCode`
   * name, `embeddedParse` or `embeddedMissing`), or `null`; the instance tier
   * reports the finding itself.
   */
  readonly dependencyChangesError: string | null;
  /** The synchronization points, in list order. */
  readonly syncPoints: readonly SpecSyncPoint[];
  /** The impact set reference's form path. */
  readonly impactSetPath: string;
  /** The impact set file (`impact/impact_set.yaml`), as written. */
  readonly impactSet: string | null;
  /** The delivery record. */
  readonly deliveryRecord: SpecDeliveryRecord;

  /** @internal Builds a release; {@link SpecRelease.read} is the way in. */
  constructor(p: SpecReleaseInit) {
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
  get blueprint(): SpecDocument | null {
    return this.blueprintName === null ? null : this.set.get(this.blueprintName);
  }

  /** The change item `id` (`CHI-ITEM-<n>`), or `null`. */
  item(id: string): SpecChangeItem | null {
    for (const i of this.changeItems) {
      if (i.id === id) return i;
    }
    return null;
  }

  /** `<product>@<version>`, the release's name in a product's line. */
  get label(): string {
    return `${this.release.product ?? '?'}@${this.release.version ?? '?'}`;
  }

  /**
   * Reads the release of `set`: its `PRM` document (root section id `PRM`)
   * and its Blueprint (`SBP`, `null` when absent). A set without a `PRM`
   * answers `null`. A set never holds two documents of one root:
   * {@link SpecDocumentSet} refuses them (`sameRoot`, or `overlap` for
   * fragments that both write the release).
   */
  static read(set: SpecDocumentSet): SpecRelease | null {
    const prmName = set.nameOf(K_PRM_ROOT_SECTION_ID);
    if (prmName === null) return null;
    const prm = set.get(prmName) as SpecDocument;
    const rootType = set.rootOf(prmName) as string;
    const tree = buildSomMetaTree(set.model, rootType);
    return new _Reader(set, prmName, prm, tree).read();
  }

  /** The canonical JSON form the corpus compares. */
  toJson(): Record<string, unknown> {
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
export function splitReleaseList(value: string | null | undefined): string[] {
  const out: string[] = [];
  for (const s of (value ?? '').split(',')) {
    const t = s.trim();
    if (t !== '') out.push(t);
  }
  return out;
}

type _Item = [string, string, Map<string, string>];

class _Reader {
  constructor(
    readonly set: SpecDocumentSet,
    readonly prmName: string,
    readonly doc: SpecDocument,
    readonly tree: SomMetaTree,
  ) {}

  read(): SpecRelease {
    const doc = this.doc;
    const root = this.tree.root;
    const rootPath = root.segment;

    const rel = root.childByMember('release');
    const relPath = _join(rootPath, rel);
    const relForm = this._form(relPath, rel);
    const f = (m: Map<string, string>, k: string): string | null => m.get(k) ?? null;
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
    const changeItems: SpecChangeItem[] = [];
    for (const [p, id, v] of this._items(rootPath, root, 'changeSet')) {
      const element = changeSet?.elementNode ?? null;
      const defectNode = element?.childByMember('defectDetail') ?? null;
      const defectPath = _join(p, defectNode);
      let defect: SpecDefectDetail | null = null;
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
    const syncPoints: SpecSyncPoint[] = [];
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
    const deps: SpecDependencyChange[] = [];
    let depError: string | null = null;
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
  private _form(path: string, node: SomMetaNode | null): Map<string, string> {
    const form = node?.childByMember('content') ?? null;
    const formPath = `${path}/${form?.segment ?? 'content'}`;
    const out = new Map<string, string>();
    for (const name of this.doc.formFieldNames(formPath)) {
      out.set(name, this.doc.formField(formPath, name) as string);
    }
    return out;
  }

  /**
   * The items of the list member `member` of `owner` at `ownerPath`: (item
   * path, effective id, the values of the item's form).
   */
  private _items(ownerPath: string, owner: SomMetaNode | null, member: string): _Item[] {
    const list = owner?.childByMember(member) ?? null;
    if (list === null) return [];
    const listPath = _join(ownerPath, list);
    const pattern = list.sectionIdPattern ?? list.elementNode?.sectionIdPattern ?? null;
    const items = this.doc.listItems(listPath);
    return items.map((item, i): _Item => [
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

function _join(path: string, node: SomMetaNode | null): string {
  return node === null ? path : `${path}/${node.segment}`;
}

function _bool(v: string | null): boolean | null {
  return v === 'true' ? true : v === 'false' ? false : null;
}

/**
 * A scalar of the parsed YAML as text: a string as it is, a whole number
 * without a fraction, `true` / `false` (Dart's `_scalarText`).
 */
function _scalarText(v: unknown): string {
  if (v instanceof YamlFloat) {
    const x = v.value;
    if (Number.isFinite(x) && x === Math.trunc(x)) return BigInt(x).toString();
    if (Number.isNaN(x)) return 'NaN';
    if (!Number.isFinite(x)) return x > 0 ? 'Infinity' : '-Infinity';
    return String(x);
  }
  return String(v);
}

function _str(v: unknown): string | null {
  return v === null || v === undefined || v instanceof Map || Array.isArray(v)
    ? null
    : _scalarText(v);
}

function _strs(v: unknown): string[] {
  const out: string[] = [];
  if (Array.isArray(v)) {
    for (const x of v) {
      const s = _str(x);
      if (s !== null) out.push(s);
    }
  }
  return out;
}

function _dependencyChange(path: string, entry: Map<unknown, unknown>): SpecDependencyChange {
  const specValue = entry.get('spec');
  const spec: Map<unknown, unknown> = specValue instanceof Map ? specValue : new Map();
  const neededByValue = spec.get('neededBy');
  const neededBy: Map<unknown, unknown> = neededByValue instanceof Map ? neededByValue : new Map();
  const generatedValue = spec.get('generated');
  const generated: SpecGeneratedTodo[] = [];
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
  const copy = new Map<string, unknown>();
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
