/// D14 — Product and Release Management (`PRM`).
///
/// The release document: one per release of a product, in the release's
/// folder (`<product-folder>/releases/<version>/<product>.prm.tomspecs.yaml`),
/// beside the release's own copy of the specification. The specification says
/// what the system is; the `PRM` says what this release does and when. It is
/// loaded into one model with the release's copy of the Solution Blueprint and
/// checked with it (`tom_specs_model_rules.md` §2.5,
/// `tom_specs_release_cycles.md` §RCY-PRM).
///
/// Unlike the twelve Phase 3 roots and the CodeSpecs projection, the `PRM` is
/// not a projection of the Solution Blueprint: it is a document of its own
/// (`@Document` without `basedOn`), and every class below it belongs to it
/// alone. Its references into the Blueprint (features, requirements, stages)
/// are `refersTo` fields, resolved when the two are checked together.
///
/// Every section routes to no artifact (`NoArtifactReason.release`): it
/// describes a release, not the system.
library;

import 'package:tom_specs_core/tom_specs_core.dart';

import '../common/document_header.dart';
import '../common/review_team.dart';
import '../solution_blueprint/solution_blueprint.dart';

// ─── Enums ──────────────────────────────────────────────────────────────────

/// The kind of a release: which categories of change item it accepts and
/// which path it may take (`tom_specs_release_cycles.md` §RCY-MOD-KND).
enum ReleaseKind {
  /// The initial development of the product: the whole specification, no
  /// change set and no change marks, in `releases/1.0.0/`.
  initial,

  /// A defect, security hole or provider failure in production that cannot
  /// wait for the next patch: urgent D and F items only, the emergency path.
  emergency,

  /// Fixes: fix-sized A items, D and F items.
  patch,

  /// Requests, internal changes, features no longer blocked, fixes and
  /// defects.
  minor,

  /// Every category, the core ideas of a new major included; starts clean.
  major,
}

/// The path a release takes through the `tom_specs` process, decided in its
/// Phase 0 (`tom_specs_release_cycles.md` §RCY-PTH).
enum ReleasePath {
  /// Phases 1 to 8 of the initial development.
  initial,

  /// The Phases 1 to 7 the change set touches.
  full,

  /// Phase S, for a small change set.
  short,

  /// Phase E: contain, fix, specify, release, propagate.
  emergency,
}

/// Where a release stands.
enum ReleaseStatus {
  /// Prepared ahead: its change set is being arranged, its run has not
  /// started.
  planned,

  /// Its run follows the `tom_specs` process.
  inWork,

  /// Tagged and handed over; its folder is the release's record.
  released,

  /// Abandoned; its folder stays, and it is never a base.
  withdrawn,
}

/// The category of a change item (`tom_specs_release_cycles.md`
/// §RCY-MOD-CAT); the release kind decides which it accepts.
enum ChangeCategory {
  /// A. A change another product needs from this one.
  aRequest,

  /// B. A change from inside the product the specification does not hold yet.
  bInternal,

  /// C. A feature of a later stage, or a deferred feature, the specification
  /// already holds.
  cFeature,

  /// D. A specification defect or a change too small to name.
  dFix,

  /// E. A core idea of a new major.
  eCoreIdea,

  /// F. A defect: the implementation does not do what the specification
  /// says.
  fDefect,
}

/// Where a change item came from.
enum ChangeSource {
  /// A request of another product.
  request,

  /// An accepted issue.
  issue,

  /// A feature of the specification's open scope.
  feature,

  /// A stage of the stage plan.
  stage,

  /// The team or the product owner.
  team,
}

/// Where a change item stands in its release.
enum ChangeItemStatus {
  /// Proposed for the release, not yet taken.
  proposed,

  /// Taken into the change set.
  taken,

  /// Its sections are changed.
  specified,

  /// Implemented and tested.
  realized,

  /// Part of the released version, with every delivery condition met.
  delivered,

  /// Taken out after it changed sections; its id is never reused.
  dropped,

  /// Moved to a later release.
  moved,
}

/// Why a defect escaped (`tom_specs_release_cycles.md` §RCY-DEF-ROO).
enum DefectRootCause {
  /// F1. The specification states the behaviour; no test was derived from it.
  f1TestNotDerived,

  /// F2. A test exists but asserts too little, or the wrong thing.
  f2TestWrong,

  /// F3. The behaviour follows only by reading between the lines.
  f3SpecificationImplicit,

  /// F4. The test strategy has no test of this kind at all.
  f4TestTypeMissing,

  /// F5. Another product does not behave as the interface specification says.
  f5ProviderBehavesOtherwise,
}

/// The side of a red-green run.
enum EvidenceSide {
  /// The release's base: the run must fail, reproducing the defect.
  base,

  /// The release: the run must pass.
  release,
}

/// The outcome of a red-green run.
enum EvidenceResult {
  /// The tests failed.
  fail,

  /// The tests passed.
  pass,
}

/// The kind of a provider: how much it can be influenced and what may be
/// assumed about it (`tom_specs_release_cycles.md` §RCY-DEP-KND).
enum ProviderKind {
  /// A product in reach that is itself specified with `tom_specs`.
  internalTomSpecs,

  /// A product in reach worked with a lighter process.
  internalOther,

  /// A project outside the organisation, used through a fork.
  openSource,

  /// A product of another division or a partner, reached by negotiation.
  externalInfluenceable,

  /// A product its maker keeps for many customers: a constraint.
  externalProduct,
}

/// Where a synchronization point sits in the release.
enum SyncPosition {
  /// Before Phase 4: a criterion of the gate before Phase 4.
  beforePhase4,

  /// Before the release: a criterion of the release gate.
  beforeRelease,
}

/// The state of a synchronization point.
enum SyncPointState {
  /// Not yet checked, or not yet passed.
  open,

  /// The check found differences between the two copies.
  differences,

  /// Both copies agree; the agreed versions are written.
  agreed,

  /// A person decided how to go on despite a difference.
  decided,
}

// ─── The root ───────────────────────────────────────────────────────────────

/// PRM Product and Release Management.
///
/// The record of one release of a product: the release, its change set, the
/// providers it depends on, its synchronization points, its impact set and its
/// delivery record.
@StandardReferences(
  [
    'ISO/IEC/IEEE 12207:2017 §6.4.13 — release management',
    'ISO/IEC/IEEE 15288:2023 §6.4.13 — maintenance',
  ],
  'The plan and record of one release of a product: what it changes, what it '
  'needs from other products, and what it delivered.',
)
@Document(
  name: 'Product and Release Management',
  description:
      'The release document: one per release of a product — the release, its '
      'change set, the providers it depends on, its synchronization points, '
      'its impact set and its delivery record.',
  checkedWith: [D00SolutionBlueprint],
)
@SectionId('PRM')
class D14ProductReleaseManagement extends DocSpecsSection {
  @ContentHelp(
    'What this release is for, in a few sentences: its kind, its main change '
    'items and what it means for its users.',
  )
  @override
  @SerializationOrder(0)
  String? content;

  /// Standard TomSpecs document header.
  @SerializationOrder(1)
  DocumentHeader header = DocumentHeader();

  /// This document's own review team; when it has members it replaces the
  /// Solution Blueprint's team for this document type and its default team.
  @SerializationOrder(2)
  ReviewTeam reviewTeam = ReviewTeam();

  /// Chronological revision history of this document, with the reviewers of
  /// each revision. At a major it carries the baseline entry.
  @SectionId('RVENT-REVS-LST')
  @SectionIdPattern('RVENT-REVS-xxx')
  @ContentHelp(
    'Add one entry per revision, newest last: version, date, author, a short '
    'summary, the change it records, the review team the round started with '
    'and the reviewers who returned a copy.',
  )
  @SerializationOrder(3)
  List<RevisionEntry> revisionHistory = [];

  /// The release this document records.
  @SerializationOrder(4)
  ReleaseDefinition release = ReleaseDefinition();

  /// The change set: the change items this release takes, one entry each.
  /// An item's id is never reused, even when it is dropped.
  @SectionId('CHI-ITEM-LST')
  @SectionIdPattern('CHI-ITEM-xxx')
  @ContentHelp(
    'Add one entry per change item the release takes; its headline is the '
    'item\'s title. A dropped item keeps its entry and its id.',
  )
  @SerializationOrder(5)
  List<ChangeItemEntry> changeSet = [];

  /// The products this release depends on.
  @SectionId('PRV-PROV-LST')
  @SectionIdPattern('PRV-PROV-xxx')
  @ContentHelp(
    'Add one entry per product this release depends on; its headline is the '
    'provider\'s name.',
  )
  @SerializationOrder(6)
  List<ProviderEntry> providers = [];

  /// The positions at which this release and a partner product must agree on
  /// the sections they share.
  @SectionId('SYNPOI-SYNC-LST')
  @SectionIdPattern('SYNPOI-SYNC-xxx')
  @ContentHelp(
    'Add one entry per synchronization point: the partner, its release and '
    'the position, before Phase 4 or before the release.',
  )
  @SerializationOrder(7)
  List<SyncPointEntry> synchronizationPoints = [];

  /// The changes this release needs from its providers, as todos.
  @SerializationOrder(8)
  DependencyChanges dependencyChanges = DependencyChanges();

  /// The impact set of the change set.
  @SerializationOrder(9)
  ImpactSetReference impactSet = ImpactSetReference();

  /// What the release delivered, written at the release.
  @SerializationOrder(10)
  DeliveryRecord deliveryRecord = DeliveryRecord();
}

// ─── Release ────────────────────────────────────────────────────────────────

/// REL The release (form).
@NoArtifact(NoArtifactReason.release, note: 'the release this document records')
@SectionId('REL')
class ReleaseDefinition extends DocSpecsSection {
  @Form([
    Field(
      'product',
      String,
      'Product',
      required: true,
      hint: 'The product id, as its quest record names it, e.g. "tom_uam".',
    ),
    Field(
      'version',
      String,
      'Version',
      required: true,
      hint: 'Semantic version, unique in the product, e.g. "1.4.1".',
    ),
    Field(
      'kind',
      ReleaseKind,
      'Kind',
      required: true,
      hint: 'initial, emergency, patch, minor or major.',
    ),
    Field(
      'line',
      String,
      'Line',
      hint: 'The major the release belongs to, e.g. "1.x".',
    ),
    Field(
      'path',
      ReleasePath,
      'Path',
      hint: 'The path Phase 0 decided: initial, full, short or emergency.',
    ),
    Field(
      'status',
      ReleaseStatus,
      'Status',
      required: true,
      hint: 'planned, inWork, released or withdrawn.',
    ),
    Field(
      'base',
      String,
      'Base Release',
      hint:
          'The released version this release starts from; empty for the '
          'initial development.',
    ),
    Field('plannedStart', String, 'Planned Start', hint: 'ISO 8601 date.'),
    Field(
      'actualStart',
      String,
      'Actual Start',
      hint: 'ISO 8601 date the release run started.',
    ),
    Field('plannedRelease', String, 'Planned Release', hint: 'ISO 8601 date.'),
    Field(
      'actualRelease',
      String,
      'Actual Release',
      hint: 'ISO 8601 date the release was tagged.',
    ),
    Field('tag', String, 'Tag', hint: 'The git tag, once released.'),
    Field(
      'nextReview',
      String,
      'Next Plan Review',
      hint: 'ISO 8601 date of the next formal review of the release plan.',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;

  /// The releases of other lines taken into this one.
  @SectionId('TAKREL-TAKE-LST')
  @SectionIdPattern('TAKREL-TAKE-xxx')
  @ContentHelp('Add one entry per release of another line taken in.')
  @SerializationOrder(1)
  List<TakenInRelease> takenIn = [];

  /// The releases whose change items this release replays.
  @SectionId('REPREL-REPL-LST')
  @SectionIdPattern('REPREL-REPL-xxx')
  @ContentHelp('Add one entry per release this release replays.')
  @SerializationOrder(2)
  List<ReplayedRelease> replays = [];

  /// The releases of other lines this release owes a replay of: tagged once
  /// this release had passed Phase 3, so not taken in but replayed as a new
  /// patch release on it when it is released. An owed replay is settled once
  /// a release document of the product names the version in its `replays`.
  @SectionId('OWEREP-OWED-LST')
  @SectionIdPattern('OWEREP-OWED-xxx')
  @ContentHelp(
    'Add one entry per release of another line whose change items this '
    'release owes a replay of.',
  )
  @SerializationOrder(3)
  List<OwedReplay> owedReplays = [];
}

/// A release of another line taken into this one (form).
@NoArtifact(NoArtifactReason.release, note: 'a take-in recorded on the release')
@SectionId('TAKREL')
class TakenInRelease extends DocSpecsSection {
  @Form([
    Field(
      'version',
      String,
      'Version',
      required: true,
      hint: 'The version taken in, e.g. "1.4.1".',
    ),
    Field('date', String, 'Date', hint: 'ISO 8601 date of the take-in.'),
    Field(
      'changeItems',
      String,
      'Change Items',
      hint:
          'The change items taken in, qualified by their release: '
          '<version>:CHI-ITEM-<n>, comma-separated.',
      multiple: true,
    ),
    Field(
      'how',
      String,
      'How',
      hint:
          'How they were taken in: by the take-in tool (tomspecs '
          ':spec-take-in) or by hand, and what was decided at a conflict.',
      multiParagraph: true,
    ),
    Field(
      'reason',
      String,
      'Reason',
      hint: 'Why this release takes the other line\'s release in.',
      multiParagraph: true,
    ),
    Field(
      'amendment',
      String,
      'Amendment',
      hint:
          'What was changed in the taken-in items to fit this release, or '
          'none.',
      multiParagraph: true,
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

/// A release whose change items this release replays (form).
@NoArtifact(NoArtifactReason.release, note: 'a replay recorded on the release')
@SectionId('REPREL')
class ReplayedRelease extends DocSpecsSection {
  @Form([
    Field(
      'version',
      String,
      'Version',
      required: true,
      hint: 'The version replayed, e.g. "1.4.1".',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

/// A release of another line this release owes a replay of (form).
@NoArtifact(
  NoArtifactReason.release,
  note: 'an owed replay recorded on the release',
)
@SectionId('OWEREP')
class OwedReplay extends DocSpecsSection {
  @Form([
    Field(
      'version',
      String,
      'Version',
      required: true,
      hint: 'The version whose change items are owed a replay, e.g. "1.4.1".',
    ),
    Field(
      'date',
      String,
      'Date',
      hint: 'ISO 8601 date the owed replay was recorded.',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

// ─── Change set ─────────────────────────────────────────────────────────────

/// One change item of the release (form); its headline is the item's title.
@NoArtifact(
  NoArtifactReason.release,
  note: 'a change item of the release; the sections it changes are routed',
)
@SectionId('CHI')
class ChangeItemEntry extends DocSpecsSection {
  @Form([
    Field(
      'category',
      ChangeCategory,
      'Category',
      required: true,
      hint: 'A request, B internal, C feature, D fix, E core idea, F defect.',
    ),
    Field(
      'todo',
      String,
      'Todo',
      hint: 'The todo the item is planned as: <quest>/<id>.',
    ),
    Field(
      'source',
      ChangeSource,
      'Source',
      hint: 'request, issue, feature, stage or team.',
    ),
    Field(
      'features',
      String,
      'Features',
      hint: 'The Blueprint features it concerns (FPE-…), comma-separated.',
      refersTo: ['FPE.@sectionId'],
      multiple: true,
    ),
    Field(
      'requirements',
      String,
      'Requirements',
      hint:
          'The requirements it concerns (FRE-…, TERQ-…, SECRQ-…, ORRQ-…), '
          'comma-separated: the Blueprint\'s, or the Requirements '
          'Specification\'s where a requirement lives only there.',
      refersTo: [
        'FRE.@sectionId',
        'TERQ.@sectionId',
        'SECRQ.@sectionId',
        'ORRQ.@sectionId',
      ],
      multiple: true,
    ),
    Field(
      'stages',
      String,
      'Stages',
      hint: 'The Blueprint stages it concerns (STAGE-…), comma-separated.',
      refersTo: ['STAGE.@sectionId'],
      multiple: true,
    ),
    Field(
      'status',
      ChangeItemStatus,
      'Status',
      required: true,
      hint:
          'proposed, taken, specified, realized, delivered, dropped or moved.',
    ),
    Field(
      'statusReason',
      String,
      'Reason',
      hint: 'Why the item was dropped or moved.',
    ),
    Field(
      'replaces',
      String,
      'Replaces',
      hint:
          'For a replay: the replayed release\'s item, '
          '<version>:CHI-ITEM-<n>.',
    ),
    Field(
      'intendedEffect',
      String,
      'Intended Effect',
      hint: 'What the item changes in the system.',
      multiParagraph: true,
    ),
    Field(
      'exclusions',
      String,
      'Exclusions',
      hint: 'What it deliberately leaves as it is.',
      multiParagraph: true,
    ),
    Field(
      'userVisibleOutcome',
      String,
      'User-Visible Outcome',
      hint: 'What its users notice.',
      multiParagraph: true,
    ),
    Field(
      'impact',
      String,
      'Impact',
      hint:
          'For a defect or an emergency: who is affected, what fails for '
          'them, and since when.',
      multiParagraph: true,
    ),
    Field(
      'workaround',
      String,
      'Workaround',
      hint:
          'What its users can do until the release is in production, or '
          'none.',
      multiParagraph: true,
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;

  /// On a category F item: why the defect escaped and how it is closed.
  @SerializationOrder(1)
  DefectDetail defectDetail = DefectDetail();
}

/// DEFDET The defect detail of a category F change item (form).
@NoArtifact(
  NoArtifactReason.release,
  note:
      'the record of how a defect is closed; the clarifications it names are '
      'specification sections and routed there',
)
@SectionId('DEFDET')
class DefectDetail extends DocSpecsSection {
  @Form([
    Field(
      'rootCause',
      DefectRootCause,
      'Root Cause',
      hint: 'F1 test not derived … F5 provider behaves otherwise.',
    ),
    Field(
      'clarifications',
      String,
      'Clarifications',
      hint:
          'The criteria or examples added or made precise, by section id, '
          'comma-separated.',
    ),
    Field(
      'regressionTests',
      String,
      'Regression Tests',
      hint:
          'The tests derived from the clarifications, by id, comma-separated.',
    ),
    Field(
      'escapeNote',
      String,
      'Escape Note',
      hint: 'Why the derivation missed the defect.',
      multiParagraph: true,
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;

  /// The red-green evidence: the run on the base and the run on the release.
  @SectionId('EVIRUN-RUNS-LST')
  @SectionIdPattern('EVIRUN-RUNS-xxx')
  @ContentHelp(
    'Add the run on the base (it must fail) and the run on the release (it '
    'must pass).',
  )
  @SerializationOrder(1)
  List<EvidenceRun> evidence = [];

  /// Every other place with the same gap, each closed by a change item of
  /// this release.
  @SectionId('GAPCLO-GAPS-LST')
  @SectionIdPattern('GAPCLO-GAPS-xxx')
  @ContentHelp(
    'Add one entry per place with the same gap: its section path and the '
    'change item that closes it.',
  )
  @SerializationOrder(2)
  List<GapClosure> sameGapElsewhere = [];
}

/// One red-green run of a defect's regression tests (form).
@NoArtifact(
  NoArtifactReason.release,
  note: 'evidence recorded on a change item',
)
@SectionId('EVIRUN')
class EvidenceRun extends DocSpecsSection {
  @Form([
    Field(
      'side',
      EvidenceSide,
      'Side',
      required: true,
      hint: 'base or release.',
    ),
    Field('commit', String, 'Commit', required: true, hint: 'The commit run.'),
    Field('date', String, 'Date', hint: 'ISO 8601 date of the run.'),
    Field(
      'result',
      EvidenceResult,
      'Result',
      required: true,
      hint: 'fail or pass.',
    ),
    Field(
      'path',
      String,
      'Path',
      hint: 'The run\'s record in the release folder: evidence/<change item>/…',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

/// Another place with the same gap, and the change item that closes it (form).
@NoArtifact(
  NoArtifactReason.release,
  note: 'a gap closure recorded on a change item',
)
@SectionId('GAPCLO')
class GapClosure extends DocSpecsSection {
  @Form([
    Field(
      'place',
      String,
      'Place',
      required: true,
      hint: 'The section path with the same gap.',
    ),
    Field(
      'closedBy',
      String,
      'Closed By',
      hint: 'The change item of this release that closes it (CHI-ITEM-…).',
      refersTo: ['CHI.@sectionId'],
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

// ─── Providers ──────────────────────────────────────────────────────────────

/// One product this release depends on (form); its headline is its name.
@NoArtifact(
  NoArtifactReason.release,
  note: 'a provider of the release; the interfaces it provides are routed',
)
@SectionId('PRV')
class ProviderEntry extends DocSpecsSection {
  @Form([
    Field(
      'kind',
      ProviderKind,
      'Kind',
      required: true,
      hint:
          'internalTomSpecs, internalOther, openSource, externalInfluenceable '
          'or externalProduct.',
    ),
    Field(
      'quest',
      String,
      'Quest',
      hint: 'Its quest, for an internal provider.',
    ),
    Field(
      'repository',
      String,
      'Repository',
      hint: 'Its repository URL.',
      url: true,
    ),
    Field(
      'forkOrOrganisation',
      String,
      'Fork or Organisation',
      hint: 'Our fork (open source) or its organisation (external).',
    ),
    Field(
      'specRoot',
      String,
      'Product Folder',
      hint: 'Its product folder, for an internal TomSpecs provider.',
    ),
    Field(
      'flow',
      String,
      'Flow',
      hint:
          'The process its dependency todos run through, by process id (a '
          'process with a flow facet).',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

// ─── Synchronization points ─────────────────────────────────────────────────

/// One synchronization point with a partner product (form).
@NoArtifact(
  NoArtifactReason.release,
  note: 'a synchronization point of the release',
)
@SectionId('SYNPOI')
class SyncPointEntry extends DocSpecsSection {
  @Form([
    Field(
      'partnerProduct',
      String,
      'Partner Product',
      required: true,
      hint: 'The partner, as a provider of this document names it (PRV-…).',
      refersTo: ['PRV.@sectionId'],
    ),
    Field(
      'partnerRelease',
      String,
      'Partner Release',
      hint: 'The partner\'s release the point syncs with, e.g. "2.3.0".',
    ),
    Field(
      'position',
      SyncPosition,
      'Position',
      required: true,
      hint: 'beforePhase4 or beforeRelease.',
    ),
    Field(
      'state',
      SyncPointState,
      'State',
      required: true,
      hint: 'open, differences, agreed or decided.',
    ),
    Field('agreedDate', String, 'Agreed', hint: 'ISO 8601 date it passed.'),
    Field(
      'decision',
      String,
      'Decision',
      hint: 'The decision taken on a difference, and by whom.',
      multiParagraph: true,
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;

  /// The shared sections the point covers: entries of the specification's
  /// shared sections register (`SHSEC`, in the integration interface
  /// specification and its Blueprint).
  @SectionId('SYNPOI-SHAR-REF')
  @Reference('Shared Sections')
  @Form([
    Field(
      'refs',
      String,
      'Shared Sections',
      hint:
          'Section ids of the shared section entries (`SHSEC`), comma-separated',
      refersTo: ['SHSEC.@sectionId'],
      multiple: true,
    ),
  ])
  @SerializationOrder(1)
  DocSpecsSection? sharedSections;
}

// ─── Dependency changes ─────────────────────────────────────────────────────

/// The `$id` of the schema the dependency changes satisfy (owner:
/// tom_specs_model, `schemas/dependency-change/`).
const dependencyChangeSchemaId =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/'
    'dependency-change/1.3/dependency-change.schema.json';

/// DEPCH The dependency changes of the release (embedded YAML).
///
/// A YAML list, one entry per change this release needs from a provider:
/// each a todo of the todo schema of item type `dependency-change`, its id
/// `DEP-<n>` the entry's key, the specification's fields under `spec`
/// (provider, form, interface, needed by — with the later release that
/// needs it, for an entry filed ahead of that release —, change items, the
/// generated todos) and the planning state the dependency update writes (the entry's
/// state, its planned availability, and for a candidate a TomSpecs provider
/// took the provider's release with its status). One entry is addressed
/// `DEPCH#DEP-<n>`. The value is written canonically through the runtimes'
/// `setEmbedded` (SOM §11.3).
@NoArtifact(
  NoArtifactReason.release,
  note: 'what the release needs from its providers, filed as their todos',
)
@SectionId('DEPCH')
class DependencyChanges extends DocSpecsSection {
  @ContentType(
    'Embedded',
    'The dependency changes of this release: one todo per change needed '
        'from a provider, its id DEP-<n>, the specification fields under spec.',
    mediaType: 'application/vnd.tom.tomspecs.dependency-changes+yaml',
    schema: dependencyChangeSchemaId,
    shape: 'list',
    itemKey: 'id',
  )
  @override
  @SerializationOrder(0)
  String? content;
}

// ─── Impact set and delivery record ─────────────────────────────────────────

/// IMPSET The impact set of the change set (form).
@NoArtifact(
  NoArtifactReason.release,
  note: 'a pointer to the impact set file of the release folder',
)
@SectionId('IMPSET')
class ImpactSetReference extends DocSpecsSection {
  @Form([
    Field(
      'path',
      String,
      'Path',
      hint:
          'The impact set file in the release folder: impact/impact_set.yaml.',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

/// DLR The delivery record, written at the release (form).
@NoArtifact(NoArtifactReason.release, note: 'what the release delivered')
@SectionId('DLR')
class DeliveryRecord extends DocSpecsSection {
  @Form([
    Field(
      'stagesDelivered',
      String,
      'Stages Delivered',
      hint: 'The Blueprint stages delivered (STAGE-…), comma-separated.',
      refersTo: ['STAGE.@sectionId'],
      multiple: true,
    ),
    Field(
      'changeReport',
      String,
      'Change Report',
      hint: 'The exported release change report: change_report/…',
    ),
    Field(
      'delivers',
      String,
      'Delivers',
      hint:
          'What the release delivers, planned against delivered: the '
          'behaviour, by requirement and change item.',
      multiParagraph: true,
    ),
    Field(
      'requirementsDelivered',
      String,
      'Requirements Delivered',
      hint:
          'The requirements the release delivers (FRE-…, TERQ-…, SECRQ-…, '
          'ORRQ-…), comma-separated: the Blueprint\'s, or the Requirements '
          'Specification\'s where a requirement lives only there.',
      multiple: true,
    ),
    Field(
      'artifactsDelivered',
      String,
      'Artifacts Delivered',
      hint:
          'What is handed over: code and programs, tests, guides, plans; by '
          'path.',
      multiParagraph: true,
    ),
    Field(
      'notDelivered',
      String,
      'Not Delivered',
      hint:
          'What was planned or specified and is not delivered, and where it '
          'goes (a later release, a candidate).',
      multiParagraph: true,
    ),
    Field(
      'rollback',
      String,
      'Rollback',
      hint:
          'How the release is rolled back: back to which version, when it is '
          'decided, the steps, what happens to data, and what proves it works.',
      multiParagraph: true,
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;

  /// Per change item: delivered or not, and the delivery conditions.
  @SectionId('DELITE-ITEM-LST')
  @SectionIdPattern('DELITE-ITEM-xxx')
  @ContentHelp('Add one entry per change item of the change set.')
  @SerializationOrder(1)
  List<DeliveredItem> items = [];

  /// The features switched off after a late slip.
  @SectionId('SWOFEA-SWIT-LST')
  @SectionIdPattern('SWOFEA-SWIT-xxx')
  @ContentHelp(
    'Add one entry per feature switched off for this release because a '
    'dependency missed its deadline.',
  )
  @SerializationOrder(2)
  List<SwitchedOffFeature> switchedOff = [];

  /// Where each feature of the release stands in its delivery.
  @SectionId('FEDLST-FEAT-LST')
  @SectionIdPattern('FEDLST-FEAT-xxx')
  @ContentHelp(
    'Add one entry per Blueprint feature this release works on: the '
    'feature and its delivery status.',
  )
  @SerializationOrder(3)
  List<FeatureDeliveryStatus> featureStatus = [];
}

/// One change item's delivery: delivered or not, and its conditions (form).
@NoArtifact(NoArtifactReason.release, note: 'the delivery of one change item')
@SectionId('DELITE')
class DeliveredItem extends DocSpecsSection {
  @Form([
    Field(
      'changeItem',
      String,
      'Change Item',
      required: true,
      hint: 'The change item (CHI-ITEM-…).',
      refersTo: ['CHI.@sectionId'],
    ),
    Field(
      'delivered',
      bool,
      'Delivered',
      required: true,
      hint:
          'true only when every condition below holds; set at the release '
          '(R4), once it is released.',
    ),
    Field(
      'readyForRelease',
      bool,
      'Ready for Release',
      hint:
          'true when every condition below but released holds: the record '
          'before the release (R3) says the item is ready.',
    ),
    Field('released', bool, 'Released', hint: 'Part of the released version.'),
    Field(
      'acceptancePassed',
      bool,
      'Acceptance Passed',
      hint: 'Its acceptance passed in this release.',
    ),
    Field(
      'dependenciesInProduction',
      bool,
      'Dependencies in Production',
      hint: 'Every change it needs is in production at its provider.',
    ),
    Field(
      'enabledForUsers',
      bool,
      'Enabled for Users',
      hint: 'Not behind a switch that is off.',
    ),
    Field(
      'documentationUpdated',
      bool,
      'Documentation Updated',
      hint: 'Its documentation is updated.',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

/// A feature switched off for this release after a late slip (form).
@NoArtifact(
  NoArtifactReason.release,
  note: 'a feature not delivered by this release',
)
@SectionId('SWOFEA')
class SwitchedOffFeature extends DocSpecsSection {
  @Form([
    Field(
      'feature',
      String,
      'Feature',
      required: true,
      hint: 'The Blueprint feature (FPE-…).',
      refersTo: ['FPE.@sectionId'],
    ),
    Field(
      'dependency',
      String,
      'Dependency',
      hint: 'The dependency that missed its deadline.',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}

/// A feature's delivery status in this release (form).
@NoArtifact(
  NoArtifactReason.release,
  note: 'where one feature stands in this release\'s delivery',
)
@SectionId('FEDLST')
class FeatureDeliveryStatus extends DocSpecsSection {
  @Form([
    Field(
      'feature',
      String,
      'Feature',
      required: true,
      hint: 'The Blueprint feature (FPE-…).',
      refersTo: ['FPE.@sectionId'],
    ),
    Field(
      'status',
      String,
      'Delivery Status',
      required: true,
      hint: 'Backlog / Planned / InDevelopment / InTest / Delivered',
    ),
  ])
  @override
  @SerializationOrder(0)
  String? content;
}
