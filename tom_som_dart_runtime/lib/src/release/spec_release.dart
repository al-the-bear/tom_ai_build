/// The release document `PRM` (`D14ProductReleaseManagement`) read into one
/// model with the release's working copy of the Solution Blueprint
/// (`tom_specs_model_rules.md` §2.7; `tom_specs_release_cycles.md`
/// §RCY-PRM-CHK).
///
/// [SpecRelease.read] finds the two in a [SpecDocumentSet] and answers typed
/// views of the `PRM`'s parts. Every value is read as written — enum values
/// as their names (`inWork`, `fDefect`), dates as their text — so a view says
/// what the document holds and the checks (`releaseChecks`) say what is wrong
/// with it. Navigation follows the model's member names, so the views read
/// any model that declares the `PRM`'s classes.
library;

import '../spec_document.dart';
import '../spec_document_set.dart';
import '../spec_embedded.dart';
import '../spec_meta.dart';
import '../spec_meta_bridge.dart';
import '../spec_section_id.dart';
import '../spec_validator.dart';

/// The section id of the release document's root.
const String kPrmRootSectionId = 'PRM';

/// The section id of the Solution Blueprint's root.
const String kBlueprintRootSectionId = 'SBP';

/// The `REL` part: the release this document records.
class SpecReleasePart {
  /// The path of the release's form (`PRM/release/content`).
  final String path;

  /// The form's values, by field name, as written; absent fields are `null`.
  final String? product, version, kind, line, releasePath, status, base;

  /// The dates, as written (ISO 8601).
  final String? plannedStart, actualStart, plannedRelease, actualRelease;

  /// The git tag, and the next review of the release plan.
  final String? tag, nextReview;

  /// The releases of other lines taken in (`TAKREL`), in list order.
  final List<SpecTakenInRelease> takenIn;

  /// The releases replayed (`REPREL`), in list order.
  final List<SpecReplayedRelease> replays;

  /// The releases of other lines this release owes a replay of (`OWEREP`),
  /// in list order.
  final List<SpecOwedReplay> owedReplays;

  /// Every part; [SpecRelease.read] builds it.
  const SpecReleasePart({
    required this.path,
    this.product,
    this.version,
    this.kind,
    this.line,
    this.releasePath,
    this.status,
    this.base,
    this.plannedStart,
    this.actualStart,
    this.plannedRelease,
    this.actualRelease,
    this.tag,
    this.nextReview,
    this.takenIn = const [],
    this.replays = const [],
    this.owedReplays = const [],
  });

  /// The canonical JSON form (every key, `null` when absent).
  Map<String, Object?> toJson() => {
    'path': path,
    'product': product,
    'version': version,
    'kind': kind,
    'line': line,
    'releasePath': releasePath,
    'status': status,
    'base': base,
    'plannedStart': plannedStart,
    'actualStart': actualStart,
    'plannedRelease': plannedRelease,
    'actualRelease': actualRelease,
    'tag': tag,
    'nextReview': nextReview,
    'takenIn': [for (final t in takenIn) t.toJson()],
    'replays': [for (final r in replays) r.toJson()],
    'owedReplays': [for (final o in owedReplays) o.toJson()],
  };
}

/// A release of another line taken in (`TAKREL`).
class SpecTakenInRelease {
  /// The entry's path, its id, and its form's version and date.
  final String path, id;

  /// The version taken in and the date of the take-in.
  final String? version, date;

  /// Every part.
  const SpecTakenInRelease({
    required this.path,
    required this.id,
    this.version,
    this.date,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'version': version,
    'date': date,
  };
}

/// A release whose change items this release replays (`REPREL`).
class SpecReplayedRelease {
  /// The entry's path and id.
  final String path, id;

  /// The version replayed.
  final String? version;

  /// Every part.
  const SpecReplayedRelease({
    required this.path,
    required this.id,
    this.version,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {'path': path, 'id': id, 'version': version};
}

/// A release of another line this release owes a replay of (`OWEREP`).
class SpecOwedReplay {
  /// The entry's path and id.
  final String path, id;

  /// The version owed a replay, and the date the debt was recorded.
  final String? version, date;

  /// Every part.
  const SpecOwedReplay({
    required this.path,
    required this.id,
    this.version,
    this.date,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'version': version,
    'date': date,
  };
}

/// One change item of the change set (`CHI`), `CHI-ITEM-<n>`.
class SpecChangeItem {
  /// The item's path (`PRM/CHI-ITEM-LST-1`) and its id (`CHI-ITEM-1`).
  final String path, id;

  /// Its title: the item's headline.
  final String? title;

  /// The form's values as written.
  final String? category, todo, source, status, statusReason, replaces;

  /// The Blueprint features, requirements and stages it concerns, in the
  /// order written.
  final List<String> features, requirements, stages;

  /// Its intent, as written.
  final String? intendedEffect, exclusions, userVisibleOutcome;

  /// The defect detail (`DEFDET`); `null` when it holds no value.
  final SpecDefectDetail? defect;

  /// Every part.
  const SpecChangeItem({
    required this.path,
    required this.id,
    this.title,
    this.category,
    this.todo,
    this.source,
    this.status,
    this.statusReason,
    this.replaces,
    this.features = const [],
    this.requirements = const [],
    this.stages = const [],
    this.intendedEffect,
    this.exclusions,
    this.userVisibleOutcome,
    this.defect,
  });

  /// The path of the item's form.
  String get formPath => '$path/content';

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'title': title,
    'category': category,
    'todo': todo,
    'source': source,
    'features': features,
    'requirements': requirements,
    'stages': stages,
    'status': status,
    'statusReason': statusReason,
    'replaces': replaces,
    'intendedEffect': intendedEffect,
    'exclusions': exclusions,
    'userVisibleOutcome': userVisibleOutcome,
    'defect': defect?.toJson(),
  };
}

/// The defect detail of a category F item (`DEFDET`).
class SpecDefectDetail {
  /// The detail's path (`<item>/defectDetail`).
  final String path;

  /// The root cause (`f1TestNotDerived` …) and the escape note, as written.
  final String? rootCause, escapeNote;

  /// The clarifications and the regression tests, in the order written.
  final List<String> clarifications, regressionTests;

  /// The red-green evidence (`EVIRUN`), in list order.
  final List<SpecEvidenceRun> evidence;

  /// The other places with the same gap (`GAPCLO`), in list order.
  final List<SpecGapClosure> sameGapElsewhere;

  /// Every part.
  const SpecDefectDetail({
    required this.path,
    this.rootCause,
    this.escapeNote,
    this.clarifications = const [],
    this.regressionTests = const [],
    this.evidence = const [],
    this.sameGapElsewhere = const [],
  });

  /// The path of the detail's form.
  String get formPath => '$path/content';

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'rootCause': rootCause,
    'clarifications': clarifications,
    'regressionTests': regressionTests,
    'escapeNote': escapeNote,
    'evidence': [for (final e in evidence) e.toJson()],
    'sameGapElsewhere': [for (final g in sameGapElsewhere) g.toJson()],
  };
}

/// One red-green run (`EVIRUN`).
class SpecEvidenceRun {
  /// The entry's path and id.
  final String path, id;

  /// Its values as written: `base` / `release`, the commit, the date,
  /// `fail` / `pass`, and the run's record (`evidence/<item>/…`).
  final String? side, commit, date, result, record;

  /// Every part.
  const SpecEvidenceRun({
    required this.path,
    required this.id,
    this.side,
    this.commit,
    this.date,
    this.result,
    this.record,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'side': side,
    'commit': commit,
    'date': date,
    'result': result,
    'record': record,
  };
}

/// Another place with the same gap (`GAPCLO`).
class SpecGapClosure {
  /// The entry's path and id.
  final String path, id;

  /// The section path with the gap, and the item that closes it.
  final String? place, closedBy;

  /// Every part.
  const SpecGapClosure({
    required this.path,
    required this.id,
    this.place,
    this.closedBy,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'place': place,
    'closedBy': closedBy,
  };
}

/// A provider of the release (`PRV`), `PRV-PROV-<n>`.
class SpecProvider {
  /// The entry's path and id.
  final String path, id;

  /// Its name: the entry's headline.
  final String? name;

  /// Its values as written.
  final String? kind, quest, repository, forkOrOrganisation, specRoot, flow;

  /// Every part.
  const SpecProvider({
    required this.path,
    required this.id,
    this.name,
    this.kind,
    this.quest,
    this.repository,
    this.forkOrOrganisation,
    this.specRoot,
    this.flow,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'name': name,
    'kind': kind,
    'quest': quest,
    'repository': repository,
    'forkOrOrganisation': forkOrOrganisation,
    'specRoot': specRoot,
    'flow': flow,
  };
}

/// A todo a dependency update filed for a dependency change
/// (`spec.generated`).
class SpecGeneratedTodo {
  /// `<quest>/<id>`, the flow it runs in, its flow status and todo status.
  final String? todo, flow, flowStatus, status;

  /// Every part.
  const SpecGeneratedTodo({this.todo, this.flow, this.flowStatus, this.status});

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'todo': todo,
    'flow': flow,
    'flowStatus': flowStatus,
    'status': status,
  };
}

/// One dependency change (an entry of `DEPCH`, `DEP-<n>`): a todo of item
/// type `dependency-change` with the specification's fields under `spec`.
class SpecDependencyChange {
  /// The embedded member's path (`PRM/dependencyChanges/content`).
  final String path;

  /// The entry's key, `DEP-<n>`.
  final String id;

  /// The todo's title, status and due date (the provider's expected
  /// availability), as written.
  final String? title, status, due;

  /// `spec.provider`, `spec.form` and `spec.interface`.
  final String? provider, form, interface;

  /// `spec.neededBy`: the change items, features and stages that need it,
  /// and the phases by which.
  final List<String> neededByChangeItems, neededByFeatures, neededByStages;

  /// `spec.neededBy.deferred` (dependency change 1.5): the Blueprint's
  /// deferred scope items (`DFSCP-…`) that wait for the change.
  final List<String> neededByDeferred;

  /// `spec.neededBy.byContract` and `byImplementation`.
  final String? byContract, byImplementation;

  /// `spec.neededBy.release` (dependency change 1.3): the later release that
  /// needs the change, `<version>` or `<product>@<version>` as written; null
  /// when it is this release's own. Such an entry is filed now, counts for
  /// that release's dependency gate, and that release's folder creation
  /// carries it over as its own; its phases are that release's.
  final String? neededByRelease;

  /// The planning state the dependency update writes (dependency change
  /// 1.2): `spec.state` (to-file, filed, accepted, agreed, in-work,
  /// available, refused, withdrawn), `spec.plannedAvailability` (a date),
  /// and for a candidate a TomSpecs provider took `spec.providerRelease`
  /// (`<product>@<version>`) with `spec.providerReleaseStatus`.
  final String? state,
      plannedAvailability,
      providerRelease,
      providerReleaseStatus;

  /// `spec.changeItems`: `<product>@<version>#CHI-ITEM-<n>`.
  final List<String> changeItems;

  /// `spec.generated`, in order.
  final List<SpecGeneratedTodo> generated;

  /// The entry as parsed.
  final Map<String, Object?> entry;

  /// Every part.
  const SpecDependencyChange({
    required this.path,
    required this.id,
    this.title,
    this.status,
    this.due,
    this.provider,
    this.form,
    this.interface,
    this.neededByChangeItems = const [],
    this.neededByFeatures = const [],
    this.neededByStages = const [],
    this.neededByDeferred = const [],
    this.byContract,
    this.byImplementation,
    this.neededByRelease,
    this.state,
    this.plannedAvailability,
    this.providerRelease,
    this.providerReleaseStatus,
    this.changeItems = const [],
    this.generated = const [],
    this.entry = const {},
  });

  /// The entry's address, `<path>#DEP-<n>`.
  String get address => '$path#$id';

  /// The product [neededByRelease] names, or null when it names a version
  /// alone (this product) or nothing.
  String? get neededByProduct {
    final named = neededByRelease;
    if (named == null) return null;
    final at = named.indexOf('@');
    return at < 0 ? null : named.substring(0, at);
  }

  /// The version [neededByRelease] names, or null without one.
  String? get neededByVersion {
    final named = neededByRelease;
    if (named == null) return null;
    return named.substring(named.indexOf('@') + 1);
  }

  /// Whether the entry is needed by a release other than [version]: it
  /// names one in [neededByRelease] and that is not [version]. Such an entry
  /// is filed but counts for that release, not for [version]'s gate.
  bool neededByOtherRelease(String? version) {
    final v = neededByVersion;
    return v != null && v.isNotEmpty && v != version;
  }

  /// The canonical JSON form (without the parsed entry).
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'status': status,
    'due': due,
    'provider': provider,
    'form': form,
    'interface': interface,
    'neededBy': {
      'changeItems': neededByChangeItems,
      'features': neededByFeatures,
      'stages': neededByStages,
      'deferred': neededByDeferred,
      'byContract': byContract,
      'byImplementation': byImplementation,
      'release': neededByRelease,
    },
    'state': state,
    'plannedAvailability': plannedAvailability,
    'providerRelease': providerRelease,
    'providerReleaseStatus': providerReleaseStatus,
    'changeItems': changeItems,
    'generated': [for (final g in generated) g.toJson()],
  };
}

/// A synchronization point (`SYNPOI`), `SYNPOI-SYNC-<n>`.
class SpecSyncPoint {
  /// The entry's path and id.
  final String path, id;

  /// Its values as written.
  final String? partnerProduct,
      partnerRelease,
      position,
      state,
      agreedDate,
      decision;

  /// The shared sections it covers (`SHSEC` ids), in the order written.
  final List<String> sharedSections;

  /// The path of the shared sections' reference form, or `null` when the
  /// model declares none.
  final String? sharedSectionsPath;

  /// Every part.
  const SpecSyncPoint({
    required this.path,
    required this.id,
    this.partnerProduct,
    this.partnerRelease,
    this.position,
    this.state,
    this.agreedDate,
    this.decision,
    this.sharedSections = const [],
    this.sharedSectionsPath,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'partnerProduct': partnerProduct,
    'partnerRelease': partnerRelease,
    'position': position,
    'state': state,
    'agreedDate': agreedDate,
    'decision': decision,
    'sharedSections': sharedSections,
  };
}

/// One change item's delivery (`DELITE`). The flags are `null` when not
/// written (or not `true` / `false`).
class SpecDeliveredItem {
  /// The entry's path and id.
  final String path, id;

  /// The change item it records.
  final String? changeItem;

  /// Delivered, and the five delivery conditions
  /// (`tom_specs_release_cycles.md` §RCY-PRM-DLV).
  final bool? delivered,
      released,
      acceptancePassed,
      dependenciesInProduction,
      enabledForUsers,
      documentationUpdated;

  /// Every part.
  const SpecDeliveredItem({
    required this.path,
    required this.id,
    this.changeItem,
    this.delivered,
    this.released,
    this.acceptancePassed,
    this.dependenciesInProduction,
    this.enabledForUsers,
    this.documentationUpdated,
  });

  /// The five conditions by field name, in the model's order.
  Map<String, bool?> get conditions => {
    'released': released,
    'acceptancePassed': acceptancePassed,
    'dependenciesInProduction': dependenciesInProduction,
    'enabledForUsers': enabledForUsers,
    'documentationUpdated': documentationUpdated,
  };

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'changeItem': changeItem,
    'delivered': delivered,
    ...conditions,
  };
}

/// A feature switched off after a late slip (`SWOFEA`).
class SpecSwitchedOffFeature {
  /// The entry's path and id.
  final String path, id;

  /// The feature and the dependency that missed its deadline.
  final String? feature, dependency;

  /// Every part.
  const SpecSwitchedOffFeature({
    required this.path,
    required this.id,
    this.feature,
    this.dependency,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'feature': feature,
    'dependency': dependency,
  };
}

/// A feature's delivery status in the release (`FEDLST`).
class SpecFeatureStatus {
  /// The entry's path and id.
  final String path, id;

  /// The feature and its delivery status, as written.
  final String? feature, status;

  /// Every part.
  const SpecFeatureStatus({
    required this.path,
    required this.id,
    this.feature,
    this.status,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'id': id,
    'feature': feature,
    'status': status,
  };
}

/// The delivery record (`DLR`), written at the release.
class SpecDeliveryRecord {
  /// The record's path (`PRM/deliveryRecord`).
  final String path;

  /// Whether the record holds any value.
  final bool present;

  /// The stages delivered, in the order written.
  final List<String> stagesDelivered;

  /// The path of the exported release change report.
  final String? changeReport;

  /// Per change item (`DELITE`), the features switched off (`SWOFEA`) and
  /// each feature's delivery status (`FEDLST`), in list order.
  final List<SpecDeliveredItem> items;

  /// The features switched off after a late slip.
  final List<SpecSwitchedOffFeature> switchedOff;

  /// Where each feature of the release stands.
  final List<SpecFeatureStatus> featureStatus;

  /// Every part.
  const SpecDeliveryRecord({
    required this.path,
    this.present = false,
    this.stagesDelivered = const [],
    this.changeReport,
    this.items = const [],
    this.switchedOff = const [],
    this.featureStatus = const [],
  });

  /// The path of the record's form.
  String get formPath => '$path/content';

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'present': present,
    'stagesDelivered': stagesDelivered,
    'changeReport': changeReport,
    'items': [for (final i in items) i.toJson()],
    'switchedOff': [for (final s in switchedOff) s.toJson()],
    'featureStatus': [for (final f in featureStatus) f.toJson()],
  };
}

/// A release's `PRM` read with its set: the release, its change set, its
/// providers, dependency changes, synchronization points, impact set
/// reference and delivery record.
class SpecRelease {
  /// The set the release was read from.
  final SpecDocumentSet set;

  /// The `PRM` document's name in the set, and the document.
  final String prmName;

  /// The `PRM` document.
  final SpecDocument prm;

  /// The Blueprint's name in the set, or `null` when the set holds none.
  final String? blueprintName;

  /// The release part.
  final SpecReleasePart release;

  /// The change items, in list order.
  final List<SpecChangeItem> changeItems;

  /// The path of the change set list (`PRM/CHI-ITEM-LST`).
  final String changeSetPath;

  /// The providers, in list order.
  final List<SpecProvider> providers;

  /// The dependency changes, in entry order.
  final List<SpecDependencyChange> dependencyChanges;

  /// The path of the dependency changes' embedded member.
  final String dependencyChangesPath;

  /// Why the dependency changes could not be read (the
  /// [SpecValidationCode] name, `embeddedParse` or `embeddedMissing`), or
  /// `null`; the instance tier reports the finding itself.
  final String? dependencyChangesError;

  /// The synchronization points, in list order.
  final List<SpecSyncPoint> syncPoints;

  /// The impact set reference's form path, and the impact set file it names.
  final String impactSetPath;

  /// The impact set file (`impact/impact_set.yaml`), as written.
  final String? impactSet;

  /// The delivery record.
  final SpecDeliveryRecord deliveryRecord;

  SpecRelease._({
    required this.set,
    required this.prmName,
    required this.prm,
    required this.blueprintName,
    required this.release,
    required this.changeItems,
    required this.changeSetPath,
    required this.providers,
    required this.dependencyChanges,
    required this.dependencyChangesPath,
    required this.dependencyChangesError,
    required this.syncPoints,
    required this.impactSetPath,
    required this.impactSet,
    required this.deliveryRecord,
  });

  /// The Blueprint document, or `null`.
  SpecDocument? get blueprint =>
      blueprintName == null ? null : set[blueprintName!];

  /// The change item [id] (`CHI-ITEM-<n>`), or `null`.
  SpecChangeItem? item(String id) {
    for (final i in changeItems) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// `<product>@<version>`, the release's name in a product's line.
  String get label => '${release.product ?? '?'}@${release.version ?? '?'}';

  /// Reads the release of [set]: its `PRM` document (root section id `PRM`)
  /// and its Blueprint (`SBP`, `null` when absent). A set without a `PRM`
  /// answers `null`. A set never holds two documents of one root:
  /// [SpecDocumentSet] refuses them ([SpecDocumentSetRefusal.sameRoot], or
  /// `overlap` for fragments that both write the release).
  static SpecRelease? read(SpecDocumentSet set) {
    final prmName = set.nameOf(kPrmRootSectionId);
    if (prmName == null) return null;
    final prm = set[prmName]!;
    final rootType = set.rootOf(prmName)!;
    final tree = buildSomMetaTree(set.model, rootType: rootType);
    return _Reader(set, prmName, prm, tree).read();
  }

  /// The canonical JSON form the corpus compares.
  Map<String, Object?> toJson() => {
    'prm': prmName,
    'blueprint': blueprintName,
    'release': release.toJson(),
    'changeSet': changeSetPath,
    'changeItems': [for (final i in changeItems) i.toJson()],
    'providers': [for (final p in providers) p.toJson()],
    'dependencyChanges': [for (final d in dependencyChanges) d.toJson()],
    'dependencyChangesError': dependencyChangesError,
    'syncPoints': [for (final s in syncPoints) s.toJson()],
    'impactSet': impactSet,
    'deliveryRecord': deliveryRecord.toJson(),
  };
}

/// A comma-separated value as its items, trimmed, empty ones dropped.
List<String> splitReleaseList(String? value) => [
  for (final s in (value ?? '').split(','))
    if (s.trim().isNotEmpty) s.trim(),
];

class _Reader {
  _Reader(this.set, this.prmName, this.doc, this.tree);

  final SpecDocumentSet set;
  final String prmName;
  final SpecDocument doc;
  final SomMetaTree tree;

  SpecRelease read() {
    final root = tree.root;
    final rootPath = root.segment;

    final rel = root.childByMember('release');
    final relPath = _join(rootPath, rel);
    final relForm = _form(relPath, rel);
    final release = SpecReleasePart(
      path: '$relPath/content',
      product: relForm['product'],
      version: relForm['version'],
      kind: relForm['kind'],
      line: relForm['line'],
      releasePath: relForm['path'],
      status: relForm['status'],
      base: relForm['base'],
      plannedStart: relForm['plannedStart'],
      actualStart: relForm['actualStart'],
      plannedRelease: relForm['plannedRelease'],
      actualRelease: relForm['actualRelease'],
      tag: relForm['tag'],
      nextReview: relForm['nextReview'],
      takenIn: [
        for (final (p, id, f) in _items(relPath, rel, 'takenIn'))
          SpecTakenInRelease(
            path: p,
            id: id,
            version: f['version'],
            date: f['date'],
          ),
      ],
      replays: [
        for (final (p, id, f) in _items(relPath, rel, 'replays'))
          SpecReplayedRelease(path: p, id: id, version: f['version']),
      ],
      owedReplays: [
        for (final (p, id, f) in _items(relPath, rel, 'owedReplays'))
          SpecOwedReplay(
            path: p,
            id: id,
            version: f['version'],
            date: f['date'],
          ),
      ],
    );

    final changeSet = root.childByMember('changeSet');
    final changeItems = <SpecChangeItem>[];
    for (final (p, id, f) in _items(rootPath, root, 'changeSet')) {
      final element = changeSet?.elementNode;
      final defectNode = element?.childByMember('defectDetail');
      final defectPath = _join(p, defectNode);
      SpecDefectDetail? defect;
      if (defectNode != null && doc.hasValuesUnder(defectPath)) {
        final df = _form(defectPath, defectNode);
        defect = SpecDefectDetail(
          path: defectPath,
          rootCause: df['rootCause'],
          clarifications: splitReleaseList(df['clarifications']),
          regressionTests: splitReleaseList(df['regressionTests']),
          escapeNote: df['escapeNote'],
          evidence: [
            for (final (ep, eid, ef) in _items(
              defectPath,
              defectNode,
              'evidence',
            ))
              SpecEvidenceRun(
                path: ep,
                id: eid,
                side: ef['side'],
                commit: ef['commit'],
                date: ef['date'],
                result: ef['result'],
                record: ef['path'],
              ),
          ],
          sameGapElsewhere: [
            for (final (gp, gid, gf) in _items(
              defectPath,
              defectNode,
              'sameGapElsewhere',
            ))
              SpecGapClosure(
                path: gp,
                id: gid,
                place: gf['place'],
                closedBy: gf['closedBy'],
              ),
          ],
        );
      }
      changeItems.add(
        SpecChangeItem(
          path: p,
          id: id,
          title: doc.headline(p),
          category: f['category'],
          todo: f['todo'],
          source: f['source'],
          features: splitReleaseList(f['features']),
          requirements: splitReleaseList(f['requirements']),
          stages: splitReleaseList(f['stages']),
          status: f['status'],
          statusReason: f['statusReason'],
          replaces: f['replaces'],
          intendedEffect: f['intendedEffect'],
          exclusions: f['exclusions'],
          userVisibleOutcome: f['userVisibleOutcome'],
          defect: defect,
        ),
      );
    }

    final providers = [
      for (final (p, id, f) in _items(rootPath, root, 'providers'))
        SpecProvider(
          path: p,
          id: id,
          name: doc.headline(p),
          kind: f['kind'],
          quest: f['quest'],
          repository: f['repository'],
          forkOrOrganisation: f['forkOrOrganisation'],
          specRoot: f['specRoot'],
          flow: f['flow'],
        ),
    ];

    final syncNode = root.childByMember('synchronizationPoints');
    final syncPoints = <SpecSyncPoint>[];
    for (final (p, id, f) in _items(rootPath, root, 'synchronizationPoints')) {
      final shared = syncNode?.elementNode?.childByMember('sharedSections');
      final sharedPath = shared == null ? null : _join(p, shared);
      syncPoints.add(
        SpecSyncPoint(
          path: p,
          id: id,
          partnerProduct: f['partnerProduct'],
          partnerRelease: f['partnerRelease'],
          position: f['position'],
          state: f['state'],
          agreedDate: f['agreedDate'],
          decision: f['decision'],
          sharedSections: sharedPath == null
              ? const []
              : splitReleaseList(doc.formField(sharedPath, 'refs')),
          sharedSectionsPath: sharedPath,
        ),
      );
    }

    final depNode = root.childByMember('dependencyChanges');
    final depPath = '${_join(rootPath, depNode)}/content';
    final deps = <SpecDependencyChange>[];
    String? depError;
    try {
      final value = doc.embedded(depPath);
      if (value is List) {
        for (final e in value) {
          if (e is Map) deps.add(_dependencyChange(depPath, e));
        }
      }
    } on SpecEmbeddedException catch (e) {
      depError = e.code.name;
    }

    final impactNode = root.childByMember('impactSet');
    final impactPath = '${_join(rootPath, impactNode)}/content';

    final dlrNode = root.childByMember('deliveryRecord');
    final dlrPath = _join(rootPath, dlrNode);
    final dlrForm = _form(dlrPath, dlrNode);
    final deliveryRecord = SpecDeliveryRecord(
      path: dlrPath,
      present: doc.hasValuesUnder(dlrPath),
      stagesDelivered: splitReleaseList(dlrForm['stagesDelivered']),
      changeReport: dlrForm['changeReport'],
      items: [
        for (final (p, id, f) in _items(dlrPath, dlrNode, 'items'))
          SpecDeliveredItem(
            path: p,
            id: id,
            changeItem: f['changeItem'],
            delivered: _bool(f['delivered']),
            released: _bool(f['released']),
            acceptancePassed: _bool(f['acceptancePassed']),
            dependenciesInProduction: _bool(f['dependenciesInProduction']),
            enabledForUsers: _bool(f['enabledForUsers']),
            documentationUpdated: _bool(f['documentationUpdated']),
          ),
      ],
      switchedOff: [
        for (final (p, id, f) in _items(dlrPath, dlrNode, 'switchedOff'))
          SpecSwitchedOffFeature(
            path: p,
            id: id,
            feature: f['feature'],
            dependency: f['dependency'],
          ),
      ],
      featureStatus: [
        for (final (p, id, f) in _items(dlrPath, dlrNode, 'featureStatus'))
          SpecFeatureStatus(
            path: p,
            id: id,
            feature: f['feature'],
            status: f['status'],
          ),
      ],
    );

    final blueprintName = set.nameOf(kBlueprintRootSectionId);
    return SpecRelease._(
      set: set,
      prmName: prmName,
      prm: doc,
      blueprintName: blueprintName,
      release: release,
      changeItems: List.unmodifiable(changeItems),
      changeSetPath: _join(rootPath, changeSet),
      providers: List.unmodifiable(providers),
      dependencyChanges: List.unmodifiable(deps),
      dependencyChangesPath: depPath,
      dependencyChangesError: depError,
      syncPoints: List.unmodifiable(syncPoints),
      impactSetPath: impactPath,
      impactSet: doc.formField(impactPath, 'path'),
      deliveryRecord: deliveryRecord,
    );
  }

  static String _join(String path, SomMetaNode? node) =>
      node == null ? path : '$path/${node.segment}';

  /// The values of the class-level form of the section [node] at [path]
  /// (its `content` form member).
  Map<String, String> _form(String path, SomMetaNode? node) {
    final form = node?.childByMember('content');
    final formPath = '$path/${form?.segment ?? 'content'}';
    return {
      for (final f in doc.formFieldNames(formPath))
        f: doc.formField(formPath, f)!,
    };
  }

  /// The items of the list member [member] of [owner] at [ownerPath]:
  /// (item path, effective id, the values of the item's form).
  List<(String, String, Map<String, String>)> _items(
    String ownerPath,
    SomMetaNode? owner,
    String member,
  ) {
    final list = owner?.childByMember(member);
    if (list == null) return const [];
    final listPath = _join(ownerPath, list);
    final pattern = list.sectionIdPattern ?? list.elementNode?.sectionIdPattern;
    final items = doc.listItems(listPath);
    return [
      for (var i = 0; i < items.length; i++)
        (
          items[i],
          effectiveListItemSectionId(
            storedId: doc.itemSectionId(items[i]),
            pattern: pattern,
            position: i + 1,
            fallbackStem: list.memberName ?? list.segment,
          ),
          _form(items[i], list.elementNode),
        ),
    ];
  }

  static bool? _bool(String? v) => switch (v) {
    'true' => true,
    'false' => false,
    _ => null,
  };

  static SpecDependencyChange _dependencyChange(String path, Map entry) {
    String? str(Object? v) =>
        v == null || v is Map || v is List ? null : _scalarText(v);
    List<String> strs(Object? v) => [
      if (v is List)
        for (final x in v)
          if (str(x) case final s?) s,
    ];
    final spec = entry['spec'] is Map ? entry['spec'] as Map : const {};
    final neededBy = spec['neededBy'] is Map
        ? spec['neededBy'] as Map
        : const {};
    return SpecDependencyChange(
      path: path,
      id: str(entry['id']) ?? '',
      title: str(entry['title']),
      status: str(entry['status']),
      due: str(entry['due']),
      provider: str(spec['provider']),
      form: str(spec['form']),
      interface: str(spec['interface']),
      neededByChangeItems: strs(neededBy['changeItems']),
      neededByFeatures: strs(neededBy['features']),
      neededByStages: strs(neededBy['stages']),
      neededByDeferred: strs(neededBy['deferred']),
      byContract: str(neededBy['byContract']),
      byImplementation: str(neededBy['byImplementation']),
      neededByRelease: str(neededBy['release']),
      state: str(spec['state']),
      plannedAvailability: str(spec['plannedAvailability']),
      providerRelease: str(spec['providerRelease']),
      providerReleaseStatus: str(spec['providerReleaseStatus']),
      changeItems: strs(spec['changeItems']),
      generated: [
        if (spec['generated'] is List)
          for (final g in spec['generated'] as List)
            if (g is Map)
              SpecGeneratedTodo(
                todo: str(g['todo']),
                flow: str(g['flow']),
                flowStatus: str(g['flowStatus']),
                status: str(g['status']),
              ),
      ],
      entry: {for (final e in entry.entries) '${e.key}': e.value},
    );
  }

  /// A scalar of the parsed YAML as text: a string as it is, a whole number
  /// without a fraction, `true` / `false`.
  static String _scalarText(Object v) {
    if (v is double && v == v.truncateToDouble() && v.isFinite) {
      return v.toInt().toString();
    }
    return '$v';
  }
}
