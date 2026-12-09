/// The consolidation of a major (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): what
/// its released releases delivered, read from their release documents'
/// delivery records (`DLR`), the one place delivery is recorded.
///
/// [consolidate] is pure: it takes the releases as read ([SpecRelease], each
/// with its release's Blueprint copy) and answers a [SpecConsolidation].
/// Finding the folders and writing the report are the caller's
/// (`tomspecs :spec-consolidate`).
library;

import 'spec_change_items.dart';
import 'spec_release.dart';
import 'spec_release_checks.dart';
import 'spec_release_folder.dart';

/// Why a consolidation reports a release or an item.
enum SpecConsolidationFindingCode {
  /// A delivery record names an item delivered while its release is not
  /// `released`.
  deliveredWithoutRelease,

  /// One feature or change item delivered by two releases of one line, a
  /// replay excepted.
  deliveredTwice,

  /// A release given whose `PRM` is not `released`: reported, its content
  /// left out.
  notReleased,

  /// A release whose base is neither among the releases given nor the
  /// major's first release.
  baseMissing,
}

/// One finding of a consolidation.
class SpecConsolidationFinding {
  /// Why.
  final SpecConsolidationFindingCode code;

  /// The release it concerns (`<product>@<version>`) and its release
  /// document's name.
  final String release, document;

  /// What it concerns: an item, a feature, a version.
  final String? concerns;

  /// In words.
  final String message;

  /// Every part.
  const SpecConsolidationFinding(
    this.code,
    this.release,
    this.document,
    this.message, {
    this.concerns,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'release': release,
    'document': document,
    'concerns': concerns,
    'message': message,
  };
}

/// What delivered one feature, requirement or stage.
class SpecConsolidatedEntry {
  /// Its id (`FPE-ITEM-1`, `FRE-REQU-2`, `STAGE-STAG-1`).
  final String id;

  /// The version of the release that delivered it first, or `null`.
  final String? deliveredBy;

  /// Every release that delivered it, in version order.
  final List<String> deliveredIn;

  /// The releases that switched it off (features only), in version order.
  final List<String> switchedOffIn;

  /// Whether the major plans it: declared by the newest Blueprint or named
  /// by a change item.
  final bool planned;

  /// Every part.
  const SpecConsolidatedEntry({
    required this.id,
    this.deliveredBy,
    this.deliveredIn = const [],
    this.switchedOffIn = const [],
    this.planned = true,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'deliveredBy': deliveredBy,
    'deliveredIn': deliveredIn,
    'switchedOffIn': switchedOffIn,
    'planned': planned,
  };
}

/// One change item of the major: `<version>:CHI-ITEM-<n>`, at its original
/// release.
class SpecConsolidatedItem {
  /// `<version>:CHI-ITEM-<n>`.
  final String item;

  /// The version of the release whose change set holds it.
  final String release;

  /// Its title and status as that change set holds them (`null` when its
  /// release was not given).
  final String? title, status;

  /// Whether a delivery record says it was delivered, itself or by a replay.
  final bool delivered;

  /// The releases that delivered it: its own, those that took it in, and
  /// those whose replay of it was delivered; in version order.
  final List<String> deliveredIn;

  /// The lines (`<major>.<minor>`) it was delivered on, in version order.
  final List<String> lines;

  /// The items replaying it (`<version>:CHI-ITEM-<n>`), in version order.
  final List<String> replayedBy;

  /// The item it replays, for a replay.
  final String? replaces;

  /// Every part.
  const SpecConsolidatedItem({
    required this.item,
    required this.release,
    this.title,
    this.status,
    this.delivered = false,
    this.deliveredIn = const [],
    this.lines = const [],
    this.replayedBy = const [],
    this.replaces,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'item': item,
    'release': release,
    'title': title,
    'status': status,
    'replaces': replaces,
    'delivered': delivered,
    'deliveredIn': deliveredIn,
    'lines': lines,
    'replayedBy': replayedBy,
  };
}

/// What a major planned and did not deliver.
class SpecNotDelivered {
  /// Change items `taken` or later in a released `PRM` whose delivery record
  /// does not say delivered (`<version>:CHI-ITEM-<n>`), with `recorded`:
  /// whether the record has an entry for it.
  final List<Map<String, Object?>> items;

  /// Features switched off and delivered by no release: `{feature,
  /// release, dependency}`.
  final List<Map<String, Object?>> switchedOff;

  /// Stages planned and delivered by no release.
  final List<String> stages;

  /// Every part.
  const SpecNotDelivered({
    this.items = const [],
    this.switchedOff = const [],
    this.stages = const [],
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'items': items,
    'switchedOff': switchedOff,
    'stages': stages,
  };
}

/// What [consolidate] answers.
class SpecConsolidation {
  /// The product.
  final String? product;

  /// The major, from the released releases' versions; `null` when none was
  /// released.
  final int? major;

  /// The released releases consolidated, in version order, and the ones
  /// left out (not released), by their document's name.
  final List<String> releases, leftOut;

  /// Per feature, requirement and stage: what delivered it.
  final List<SpecConsolidatedEntry> features, requirements, stages;

  /// Per change item of the releases, at its original release.
  final List<SpecConsolidatedItem> items;

  /// What was planned and not delivered.
  final SpecNotDelivered notDelivered;

  /// The dependency changes open in the newest released `PRM` (not
  /// completed nor cancelled): `{release, id, title, status, provider}`.
  final List<Map<String, Object?>> openDependencyChanges;

  /// The findings, by code, release and what they concern.
  final List<SpecConsolidationFinding> findings;

  /// Every part.
  const SpecConsolidation({
    required this.product,
    required this.major,
    required this.releases,
    required this.leftOut,
    required this.features,
    required this.requirements,
    required this.stages,
    required this.items,
    required this.notDelivered,
    required this.openDependencyChanges,
    required this.findings,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'product': product,
    'major': major,
    'releases': releases,
    'leftOut': leftOut,
    'features': [for (final e in features) e.toJson()],
    'requirements': [for (final e in requirements) e.toJson()],
    'stages': [for (final e in stages) e.toJson()],
    'items': [for (final i in items) i.toJson()],
    'notDelivered': notDelivered.toJson(),
    'openDependencyChanges': openDependencyChanges,
    'findings': [for (final f in findings) f.toJson()],
  };
}

/// The change item statuses from `taken` on: the item was planned into the
/// release's work.
const List<String> kTakenItemStatuses = [
  'taken',
  'specified',
  'realized',
  'delivered',
];

/// The line of [version]: `<major>.<minor>`, or `null` for no version.
String? releaseMinorLine(String? version) {
  final m = RegExp(r'^([0-9]+)\.([0-9]+)\.').firstMatch(version ?? '');
  return m == null ? null : '${m.group(1)}.${m.group(2)}';
}

int? _majorOf(String? version) => int.tryParse(
  RegExp(r'^([0-9]+)\.').firstMatch(version ?? '')?.group(1) ?? '',
);

/// What the released releases among [releases] — the releases of one major,
/// each read with its release's Blueprint copy — delivered
/// (`tom_specs_release_cycles.md` §RCY-PRM-DLV):
///
/// - per feature (`FPE`), requirement (`FRE`, `TERQ`, `SECRQ`, `ORRQ`) and
///   stage (`STAGE`): the release that delivered it first and every one that
///   did. A feature is delivered by a delivered change item linking it, or
///   by its delivery status `Delivered`, unless the release switched it off;
///   a requirement by a delivered item linking it; a stage by the delivery
///   record's `stagesDelivered`. The ids are those the newest release's
///   Blueprint declares and those the change items name;
/// - per change item, at its original release: its status, whether it was
///   delivered, the releases and lines (`<major>.<minor>`) it was delivered
///   on — a replay (`replaces`) adds its own release, a taken-in item
///   (`1.4.1:CHI-ITEM-2`) in another release's delivery record counts at
///   its original release, once;
/// - what was planned and not delivered: items `taken` or later whose
///   delivery record does not say delivered, features switched off and
///   delivered by no release, stages planned and delivered by none;
/// - the dependency changes open in the newest released `PRM`;
/// - findings: `deliveredWithoutRelease`, `deliveredTwice` (one feature or
///   item delivered by two releases of one line, a replay excepted),
///   `notReleased` (its content left out), `baseMissing`.
SpecConsolidation consolidate(List<SpecRelease> releases) {
  final findings = <SpecConsolidationFinding>[];
  final released = <SpecRelease>[];
  final leftOut = <String>[];
  for (final r in releases) {
    if (r.release.status == 'released') {
      released.add(r);
      continue;
    }
    leftOut.add(r.prmName);
    findings.add(
      SpecConsolidationFinding(
        SpecConsolidationFindingCode.notReleased,
        r.label,
        r.prmName,
        '${r.label} is ${r.release.status ?? 'without a status'}, not '
        'released: its content is left out',
        concerns: r.release.version,
      ),
    );
    for (final d in r.deliveryRecord.items) {
      if (d.delivered != true) continue;
      findings.add(
        SpecConsolidationFinding(
          SpecConsolidationFindingCode.deliveredWithoutRelease,
          r.label,
          r.prmName,
          'the delivery record of ${r.label} names ${d.changeItem ?? d.id} '
          'delivered, but the release is not released',
          concerns: d.changeItem ?? d.id,
        ),
      );
    }
  }
  released.sort(
    (a, b) => compareReleaseVersions(a.release.version!, b.release.version!),
  );
  final versions = [for (final r in released) r.release.version!];
  final allVersions = {for (final r in releases) r.release.version};

  // baseMissing: every release after the major's first needs its base.
  for (final r in released.skip(1)) {
    final base = r.release.base;
    if (base != null && base.isNotEmpty && allVersions.contains(base)) {
      continue;
    }
    findings.add(
      SpecConsolidationFinding(
        SpecConsolidationFindingCode.baseMissing,
        r.label,
        r.prmName,
        'the base ${base == null || base.isEmpty ? '(none)' : base} of '
        '${r.label} is not among the releases given, and ${r.label} is not '
        "the major's first",
        concerns: base,
      ),
    );
  }

  // The change items, at their original release.
  final items = <String, _Item>{};
  _Item item(String key) =>
      items.putIfAbsent(key, () => _Item(key, key.split(':').first));
  for (final r in released) {
    final v = r.release.version!;
    for (final i in r.changeItems) {
      final it = item('$v:${i.id}')
        ..title = i.title
        ..status = i.status
        ..own = i;
      final rep = SpecChangeItemRef.parse(i.replaces ?? '');
      if (rep != null && rep.version != null) {
        it.replaces = '$rep';
        item('$rep').replayedBy.add(it.key);
      }
    }
  }
  // Deliveries: (item key, delivering version, via a replay).
  final deliveries = <(String, String, bool)>[];
  for (final r in released) {
    final v = r.release.version!;
    for (final d in r.deliveryRecord.items) {
      if (d.delivered != true) continue;
      final ref = SpecChangeItemRef.parse(d.changeItem ?? '');
      if (ref == null) continue;
      final key = ref.version == null ? '$v:${ref.id}' : '$ref';
      final it = item(key);
      if (ref.version != null &&
          it.delivering.contains(ref.version) &&
          releaseMinorLine(ref.version) != releaseMinorLine(v)) {
        // Taken in from another line: counted once, at its original
        // release. On the original's own line it is a second delivery.
        continue;
      }
      it.delivering.add(v);
      deliveries.add((key, v, it.replaces != null));
      // A replay delivers the item it replays too.
      if (it.replaces != null) {
        item(it.replaces!).delivering.add(v);
        item(it.replaces!).viaReplay.add(v);
      }
    }
  }
  // deliveredTwice for items: two releases of one line, a replay excepted.
  for (final it in items.values) {
    final byLine = <String, List<String>>{};
    for (final v in it.delivering) {
      if (it.viaReplay.contains(v)) continue;
      byLine.putIfAbsent(releaseMinorLine(v) ?? v, () => []).add(v);
    }
    for (final MapEntry(key: line, value: vs) in byLine.entries) {
      if (vs.length < 2) continue;
      final r = released.firstWhere((x) => x.release.version == vs[1]);
      findings.add(
        SpecConsolidationFinding(
          SpecConsolidationFindingCode.deliveredTwice,
          r.label,
          r.prmName,
          '${it.key} is delivered by ${vs.join(' and ')}, two releases of '
          'line $line',
          concerns: it.key,
        ),
      );
    }
  }

  // Features, requirements, stages.
  final newest = released.isEmpty ? null : released.last;
  final declared = newest?.blueprint == null
      ? const <String, Set<String>>{}
      : releaseRegistryIds(newest!.set.model, [newest.blueprint!]);
  List<String> declaredOf(List<String> registries) => [
    for (final g in registries) ...?declared[g],
  ];
  final featureIds = <String>[...declaredOf(kFeatureRegistry)];
  final requirementIds = <String>[...declaredOf(kRequirementRegistries)];
  final stageIds = <String>[...declaredOf(kStageRegistry)];
  void named(List<String> into, Iterable<String> ids) {
    for (final id in ids) {
      if (!into.contains(id)) into.add(id);
    }
  }

  for (final r in released) {
    for (final i in r.changeItems) {
      named(featureIds, i.features);
      named(requirementIds, i.requirements);
      named(stageIds, i.stages);
    }
  }

  // Per release: what it delivered, and whether only through replays.
  final featureBy = <String, Map<String, bool>>{};
  final requirementBy = <String, List<String>>{};
  final stageBy = <String, List<String>>{};
  final switchedOff = <String, List<SpecSwitchedOffFeature>>{};
  for (final r in released) {
    final v = r.release.version!;
    final off = {for (final s in r.deliveryRecord.switchedOff) s.feature};
    for (final s in r.deliveryRecord.switchedOff) {
      if (s.feature != null) {
        switchedOff.putIfAbsent(s.feature!, () => []).add(s);
      }
    }
    void feature(String f, bool replay) {
      if (off.contains(f)) return;
      final by = featureBy.putIfAbsent(f, () => {});
      by[v] = (by[v] ?? true) && replay;
    }

    for (final (key, dv, replay) in deliveries) {
      if (dv != v) continue;
      final own = items[key]?.own;
      if (own == null) continue;
      for (final f in own.features) {
        feature(f, replay);
      }
      for (final q in own.requirements) {
        final l = requirementBy.putIfAbsent(q, () => []);
        if (!l.contains(v)) l.add(v);
      }
    }
    for (final s in r.deliveryRecord.featureStatus) {
      if (s.feature != null && s.status == 'Delivered') {
        feature(s.feature!, false);
      }
    }
    for (final s in r.deliveryRecord.stagesDelivered) {
      final l = stageBy.putIfAbsent(s, () => []);
      if (!l.contains(v)) l.add(v);
    }
  }
  // deliveredTwice for features.
  for (final MapEntry(key: f, value: by) in featureBy.entries) {
    final byLine = <String, List<String>>{};
    for (final v in versions) {
      if (!by.containsKey(v) || by[v]!) continue; // not, or by replay only
      byLine.putIfAbsent(releaseMinorLine(v) ?? v, () => []).add(v);
    }
    for (final MapEntry(key: line, value: vs) in byLine.entries) {
      if (vs.length < 2) continue;
      final r = released.firstWhere((x) => x.release.version == vs[1]);
      findings.add(
        SpecConsolidationFinding(
          SpecConsolidationFindingCode.deliveredTwice,
          r.label,
          r.prmName,
          'feature $f is delivered by ${vs.join(' and ')}, two releases of '
          'line $line',
          concerns: f,
        ),
      );
    }
  }

  List<String> ordered(Iterable<String> vs) => [
    for (final v in versions)
      if (vs.contains(v)) v,
  ];
  final featureDecl = declaredOf(kFeatureRegistry).toSet();
  final features = [
    for (final f in featureIds)
      () {
        final ins = ordered(featureBy[f]?.keys ?? const []);
        return SpecConsolidatedEntry(
          id: f,
          deliveredBy: ins.firstOrNull,
          deliveredIn: ins,
          switchedOffIn: ordered([
            for (final r in released)
              if (r.deliveryRecord.switchedOff.any((s) => s.feature == f))
                r.release.version!,
          ]),
          planned:
              featureDecl.contains(f) ||
              released.any(
                (r) => r.changeItems.any((i) => i.features.contains(f)),
              ),
        );
      }(),
  ];
  final requirements = [
    for (final q in requirementIds)
      () {
        final ins = ordered(requirementBy[q] ?? const []);
        return SpecConsolidatedEntry(
          id: q,
          deliveredBy: ins.firstOrNull,
          deliveredIn: ins,
        );
      }(),
  ];
  for (final r in released) {
    named(stageIds, r.deliveryRecord.stagesDelivered);
  }
  final stagePlanned = {
    ...declaredOf(kStageRegistry),
    for (final r in released)
      for (final i in r.changeItems) ...i.stages,
  };
  final stages = [
    for (final s in stageIds)
      () {
        final ins = ordered(stageBy[s] ?? const []);
        return SpecConsolidatedEntry(
          id: s,
          deliveredBy: ins.firstOrNull,
          deliveredIn: ins,
          planned: stagePlanned.contains(s),
        );
      }(),
  ];

  // The items, in release order then by their order in the change set.
  final itemList = <SpecConsolidatedItem>[];
  final keys = items.keys.toList()
    ..sort((a, b) {
      final va = a.split(':').first, vb = b.split(':').first;
      final c = compareReleaseVersions(va, vb);
      if (c != 0) return c;
      return _itemNumber(a).compareTo(_itemNumber(b));
    });
  for (final k in keys) {
    final it = items[k]!;
    final ins = [
      for (final v in versions)
        if (it.delivering.contains(v)) v,
      for (final v in it.delivering)
        if (!versions.contains(v)) v,
    ];
    final lines = <String>[];
    for (final v in ins) {
      final l = releaseMinorLine(v);
      if (l != null && !lines.contains(l)) lines.add(l);
    }
    itemList.add(
      SpecConsolidatedItem(
        item: k,
        release: it.release,
        title: it.title,
        status: it.status,
        replaces: it.replaces,
        delivered: ins.isNotEmpty,
        deliveredIn: ins,
        lines: lines,
        replayedBy: it.replayedBy.toList()
          ..sort(
            (a, b) =>
                compareReleaseVersions(a.split(':').first, b.split(':').first),
          ),
      ),
    );
  }

  // What was planned and not delivered.
  final notItems = <Map<String, Object?>>[];
  for (final r in released) {
    final v = r.release.version!;
    for (final i in r.changeItems) {
      if (!kTakenItemStatuses.contains(i.status)) continue;
      final key = '$v:${i.id}';
      if (items[key]!.delivering.contains(v)) continue;
      final entry = r.deliveryRecord.items
          .where((d) => d.changeItem == i.id || d.changeItem == key)
          .firstOrNull;
      notItems.add({
        'item': key,
        'title': i.title,
        'status': i.status,
        'recorded': entry != null,
      });
    }
  }
  final notSwitched = <Map<String, Object?>>[];
  for (final e in features) {
    if (e.deliveredBy != null) continue;
    for (final s in switchedOff[e.id] ?? const <SpecSwitchedOffFeature>[]) {
      final r = released.firstWhere(
        (x) => x.deliveryRecord.switchedOff.contains(s),
      );
      notSwitched.add({
        'feature': e.id,
        'release': r.release.version,
        'dependency': s.dependency,
      });
    }
  }
  final notStages = [
    for (final e in stages)
      if (e.planned && e.deliveredBy == null) e.id,
  ];

  final open = <Map<String, Object?>>[
    if (newest != null)
      for (final d in newest.dependencyChanges)
        if (!kFinishedDependencyChangeStatuses.contains(d.status))
          {
            'release': newest.release.version,
            'id': d.id,
            'title': d.title,
            'status': d.status,
            'provider': d.provider,
          },
  ];

  findings.sort((a, b) {
    final c = a.code.index.compareTo(b.code.index);
    if (c != 0) return c;
    final d = a.release.compareTo(b.release);
    if (d != 0) return d;
    return (a.concerns ?? '').compareTo(b.concerns ?? '');
  });
  return SpecConsolidation(
    product: (released.isEmpty ? releases.firstOrNull : released.first)
        ?.release
        .product,
    major: _majorOf(versions.firstOrNull),
    releases: versions,
    leftOut: leftOut,
    features: features,
    requirements: requirements,
    stages: stages,
    items: itemList,
    notDelivered: SpecNotDelivered(
      items: notItems,
      switchedOff: notSwitched,
      stages: notStages,
    ),
    openDependencyChanges: open,
    findings: findings,
  );
}

int _itemNumber(String key) =>
    int.tryParse(RegExp(r'([0-9]+)$').firstMatch(key)?.group(1) ?? '') ?? 0;

class _Item {
  _Item(this.key, this.release);
  final String key, release;
  String? title, status, replaces;
  SpecChangeItem? own;
  final Set<String> delivering = {};
  final Set<String> viaReplay = {};
  final Set<String> replayedBy = {};
}
