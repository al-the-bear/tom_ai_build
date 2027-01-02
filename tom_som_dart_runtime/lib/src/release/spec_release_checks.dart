/// The checks of a release's `PRM` together with its set
/// (`tom_specs_model_rules.md` §2.7, *the seven checks*;
/// `tom_specs_release_cycles.md` §RCY-PRM-CHK).
///
/// [releaseChecks] runs the checks one release can decide alone: references,
/// categories, blocked features, heading change ids, defect details and
/// delivery. [releaseLineFindings] runs the one that needs a product's other
/// releases: version, base and the releases in work per line.
library;

import '../spec_document.dart';
import '../spec_document_set.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_section_id.dart';
import 'spec_change_items.dart';
import 'spec_release.dart';

/// The code of a release finding: which check found it.
enum SpecReleaseFindingCode {
  /// A reference of the `PRM` does not resolve: a feature, requirement or
  /// stage of the Blueprint, a provider, an interface section, a shared
  /// section, a change item, a replayed item, the base release's version.
  prmReference,

  /// A change item's category is not one the release's kind accepts
  /// ([kReleaseCategoryTable]); as info, a category the kind accepts only on
  /// a person's judgement (urgent, fix-sized).
  prmCategory,

  /// A category C item names a feature a dependency change of the `PRM`
  /// needs while that change is still unavailable for the release.
  prmBlockedFeature,

  /// A heading change id names no item of the change set, or a qualified
  /// item of a release that is not taken in.
  prmUnnamedChange,

  /// An item `specified` or later appears in no heading's change ids (and
  /// does not only change code).
  prmUnchangedItem,

  /// A category F item lacks part of its defect detail: root cause,
  /// clarification, regression test, red-green evidence, escape note. Info
  /// before a gate, a finding at one.
  prmDefectDetail,

  /// A clarification's `origin` names this release, but no category F item
  /// of its change set.
  prmClarificationOrigin,

  /// An item is `delivered` without a delivery record entry holding all
  /// five conditions, or a `released` release lacks its delivery record or
  /// its change report.
  prmDelivery,

  /// Two releases of one product have one version ([releaseLineFindings]).
  prmVersion,

  /// A release's base is no release of the product, or not a released one
  /// ([releaseLineFindings]).
  prmBase,

  /// A second release that is not an emergency is in work on one line
  /// ([releaseLineFindings]).
  prmLineInWork,
}

/// How much a release finding weighs.
enum SpecReleaseSeverity {
  /// The `PRM` is invalid.
  finding,

  /// Reported for a person; it does not make the `PRM` invalid.
  info,
}

/// One finding of the release checks.
class SpecReleaseFinding {
  /// Which check found it.
  final SpecReleaseFindingCode code;

  /// A finding or an info entry.
  final SpecReleaseSeverity severity;

  /// The `PRM` document's name in its set.
  final String document;

  /// The `PRM` path the finding is at.
  final String path;

  /// The form field at [path] it concerns, when one (`features`,
  /// `spec.provider`).
  final String? field;

  /// What it concerns: the reference as written, the path of a heading or
  /// value in a document of the set (its first segment names the root), a
  /// dependency change's address, or another release's document.
  final String? concerns;

  /// Prose for the reader.
  final String message;

  /// Every part.
  const SpecReleaseFinding({
    required this.code,
    required this.document,
    required this.path,
    required this.message,
    this.severity = SpecReleaseSeverity.finding,
    this.field,
    this.concerns,
  });

  /// Whether it is an info entry.
  bool get isInfo => severity == SpecReleaseSeverity.info;

  /// The canonical JSON form the corpus compares.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'severity': severity.name,
    'document': document,
    'path': path,
    'field': field,
    'concerns': concerns,
    'message': message,
  };

  @override
  String toString() =>
      '[${code.name}${isInfo ? ' info' : ''}] $path'
      '${field == null ? '' : ' $field'}'
      '${concerns == null ? '' : ' ($concerns)'}: $message';
}

/// The release kinds, in the model's order (`ReleaseKind`).
const List<String> kReleaseKinds = [
  'initial',
  'emergency',
  'patch',
  'minor',
  'major',
];

/// The change categories A to F, in the model's order (`ChangeCategory`).
const List<String> kChangeCategories = [
  'aRequest',
  'bInternal',
  'cFeature',
  'dFix',
  'eCoreIdea',
  'fDefect',
];

/// Which categories each release kind takes (`tom_specs_release_cycles.md`
/// §RCY-MOD-KND): kind → category → the condition it is taken on. A category
/// a kind does not list is not accepted. The conditions:
///
/// - `yes`: taken;
/// - `urgent`: an emergency takes it only when urgent, and `fixSized`: a
///   patch takes an A item only when it is fix-sized — both need judgement,
///   "confirmed by a person in the planning review", so the check reports
///   them as info;
/// - `notBlocked`: a minor takes a C feature only when it is no longer
///   blocked, which `prmBlockedFeature` checks (for every kind).
///
/// The initial development has no change set: it accepts no category.
const Map<String, Map<String, String>> kReleaseCategoryTable = {
  'initial': {},
  'emergency': {'dFix': 'urgent', 'fDefect': 'urgent'},
  'patch': {'aRequest': 'fixSized', 'dFix': 'yes', 'fDefect': 'yes'},
  'minor': {
    'aRequest': 'yes',
    'bInternal': 'yes',
    'cFeature': 'notBlocked',
    'dFix': 'yes',
    'fDefect': 'yes',
  },
  'major': {
    'aRequest': 'yes',
    'bInternal': 'yes',
    'cFeature': 'yes',
    'dFix': 'yes',
    'eCoreIdea': 'yes',
    'fDefect': 'yes',
  },
};

/// The condition on which a release of [kind] takes an item of [category]
/// ([kReleaseCategoryTable]), or `null` when it does not take it.
String? releaseCategoryCondition(String kind, String category) =>
    kReleaseCategoryTable[kind]?[category];

/// The item statuses from `specified` on: the item has changed sections.
const List<String> kChangedItemStatuses = [
  'specified',
  'realized',
  'delivered',
];

/// The item statuses of an item no longer taken by the release.
const List<String> kLeftItemStatuses = ['dropped', 'moved'];

/// The root causes whose defect may change only code: a test not derived
/// (F1) or a wrong test (F2) may add only a test.
const List<String> kCodeOnlyRootCauses = ['f1TestNotDerived', 'f2TestWrong'];

/// The registries the `PRM` refers into, by the section id of their entries'
/// class.
const List<String> kFeatureRegistry = ['FPE'];

/// The requirement registries a change item's `requirements` name.
const List<String> kRequirementRegistries = ['FRE', 'TERQ', 'SECRQ', 'ORRQ'];

/// The stage registry.
const List<String> kStageRegistry = ['STAGE'];

/// The deferred scope register of the Blueprint.
const List<String> kDeferredRegistry = ['DFSCP'];

/// The shared sections register.
const List<String> kSharedSectionRegistry = ['SHSEC'];

/// The ids the list entries of [documents] declare, by the section id of
/// their element class (`FPE`, `FRE`, `STAGE`, …): each entry's stored id,
/// else its positional one, in list order (lists sorted by path).
Map<String, Set<String>> releaseRegistryIds(
  SpecModel model,
  Iterable<SpecDocument> documents,
) {
  final refl = SpecReflection(model);
  final ids = <String, Set<String>>{};
  for (final d in documents) {
    for (final listPath in d.listPaths.toList()..sort()) {
      final listRes = refl.resolve(listPath);
      final pattern = listRes?.field?.sectionIdPattern;
      final stem = listRes?.field?.name ?? listPath.split('/').last;
      final items = d.listItems(listPath);
      for (var i = 0; i < items.length; i++) {
        final sectionId = refl.resolve(items[i])?.targetClass?.sectionId;
        if (sectionId == null || sectionId.isEmpty) continue;
        ids
            .putIfAbsent(sectionId, () => <String>{})
            .add(
              effectiveListItemSectionId(
                storedId: d.itemSectionId(items[i]),
                pattern: pattern,
                position: i + 1,
                fallbackStem: stem,
              ),
            );
      }
    }
  }
  return ids;
}

/// The checks of the release of [set] (`tom_specs_model_rules.md` §2.7,
/// checks 1 to 5 and 7; check 6 is [releaseLineFindings]). A set without a
/// `PRM` answers no finding. [atGate]: the defect details are complete at a
/// gate, so a missing part is a finding; before it, an info entry.
///
/// The findings are sorted by code (in [SpecReleaseFindingCode] order), then
/// path, field, concerns and message, each compared by UTF-16 code units.
List<SpecReleaseFinding> releaseChecks(
  SpecDocumentSet set, {
  bool atGate = false,
}) {
  final release = SpecRelease.read(set);
  if (release == null) return const [];
  return releaseFindings(release, atGate: atGate);
}

/// [releaseChecks] of a release already read.
List<SpecReleaseFinding> releaseFindings(
  SpecRelease release, {
  bool atGate = false,
}) {
  final c = _Checks(release, atGate);
  c.references();
  c.categories();
  c.blockedFeatures();
  c.changeIds();
  c.defects();
  c.delivery();
  return sortReleaseFindings(c.out);
}

/// [findings] in the order [releaseChecks] answers them.
List<SpecReleaseFinding> sortReleaseFindings(
  Iterable<SpecReleaseFinding> findings,
) {
  int cmp(SpecReleaseFinding a, SpecReleaseFinding b) {
    final c = a.code.index.compareTo(b.code.index);
    if (c != 0) return c;
    for (final (x, y) in [
      (a.path, b.path),
      (a.field ?? '', b.field ?? ''),
      (a.concerns ?? '', b.concerns ?? ''),
      (a.message, b.message),
    ]) {
      final d = x.compareTo(y);
      if (d != 0) return d;
    }
    return 0;
  }

  return List.unmodifiable(findings.toList()..sort(cmp));
}

/// Check 6 of `tom_specs_model_rules.md` §2.7 over a product's releases:
/// every version is unique in its product (`prmVersion`, at each later
/// release naming the earlier one's document), every base is a release of
/// the product that is released (`prmBase`), and at most one release that is
/// not an emergency is in work per line (`prmLineInWork`, at each release
/// after the first, the line read from `line`, else `<major>.x` of the
/// version). The releases are taken in the order given; so are the findings.
List<SpecReleaseFinding> releaseLineFindings(List<SpecRelease> releases) {
  final out = <SpecReleaseFinding>[];
  final seen = <String, SpecRelease>{};
  final inWork = <String, SpecRelease>{};
  for (final r in releases) {
    final rel = r.release;
    final product = rel.product ?? '';
    final version = rel.version;
    if (version != null && version.isNotEmpty) {
      final key = '$product@$version';
      final earlier = seen[key];
      if (earlier != null) {
        out.add(
          SpecReleaseFinding(
            code: SpecReleaseFindingCode.prmVersion,
            document: r.prmName,
            path: rel.path,
            field: 'version',
            concerns: earlier.prmName,
            message:
                'version $version of $product is the version of '
                '${earlier.prmName} too',
          ),
        );
      } else {
        seen[key] = r;
      }
    }
    final base = rel.base;
    if (base != null && base.isNotEmpty && rel.kind != 'initial') {
      SpecRelease? found;
      for (final o in releases) {
        if (o.release.product == rel.product && o.release.version == base) {
          found = o;
          break;
        }
      }
      if (found == null) {
        out.add(
          SpecReleaseFinding(
            code: SpecReleaseFindingCode.prmBase,
            document: r.prmName,
            path: rel.path,
            field: 'base',
            concerns: base,
            message: 'the base $base is no release of $product',
          ),
        );
      } else if (found.release.status != 'released') {
        out.add(
          SpecReleaseFinding(
            code: SpecReleaseFindingCode.prmBase,
            document: r.prmName,
            path: rel.path,
            field: 'base',
            concerns: found.prmName,
            message:
                'the base $base is ${found.release.status ?? 'without a '
                        'status'}, not released',
          ),
        );
      }
    }
    if (rel.status == 'inWork' && rel.kind != 'emergency') {
      final line = releaseLineOf(rel);
      final key = '$product@$line';
      final first = inWork[key];
      if (first != null) {
        out.add(
          SpecReleaseFinding(
            code: SpecReleaseFindingCode.prmLineInWork,
            document: r.prmName,
            path: rel.path,
            field: 'status',
            concerns: first.prmName,
            message:
                'line $line of $product has ${first.prmName} in work '
                'already; one release that is not an emergency is in work '
                'per line',
          ),
        );
      } else {
        inWork[key] = r;
      }
    }
  }
  return List.unmodifiable(out);
}

/// The line of a release: its `line`, else `<major>.x` of its version, else
/// the empty string.
String releaseLineOf(SpecReleasePart release) {
  final line = release.line;
  if (line != null && line.isNotEmpty) return line;
  final version = release.version ?? '';
  final dot = version.indexOf('.');
  return dot > 0 ? '${version.substring(0, dot)}.x' : '';
}

/// Whether the dependency change [d] is available for a release planned for
/// [plannedRelease]: every todo it filed (`spec.generated`, at least one) is
/// `completed`, or its planned availability (`spec.plannedAvailability`,
/// which the dependency update writes; else the entry's own `due`) is not
/// later than the planned release date (both ISO 8601 dates). Otherwise it
/// is still unavailable.
bool dependencyChangeAvailable(SpecDependencyChange d, String? plannedRelease) {
  if (d.generated.isNotEmpty &&
      d.generated.every((g) => g.status == 'completed')) {
    return true;
  }
  final due = _date(d.plannedAvailability ?? d.due);
  final planned = _date(plannedRelease);
  return due != null && planned != null && due.compareTo(planned) <= 0;
}

final RegExp _isoDate = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}');

/// The `YYYY-MM-DD` an ISO 8601 date or date-time starts with, or `null`.
String? _date(String? v) {
  final m = v == null ? null : _isoDate.firstMatch(v);
  return m?.group(0);
}

class _Checks {
  _Checks(this.r, this.atGate) : refl = r.set.refl;

  final SpecRelease r;
  final bool atGate;
  final SpecReflection refl;
  final List<SpecReleaseFinding> out = [];

  String get doc => r.prmName;

  void add(
    SpecReleaseFindingCode code,
    String path,
    String message, {
    String? field,
    String? concerns,
    bool info = false,
  }) => out.add(
    SpecReleaseFinding(
      code: code,
      document: doc,
      path: path,
      field: field,
      concerns: concerns,
      message: message,
      severity: info ? SpecReleaseSeverity.info : SpecReleaseSeverity.finding,
    ),
  );

  /// The items still taken by the release.
  Iterable<SpecChangeItem> get taken =>
      r.changeItems.where((i) => !kLeftItemStatuses.contains(i.status));

  Set<String> get itemIds => {for (final i in r.changeItems) i.id};

  /// The documents of the set other than the `PRM`, by name, in set order.
  Iterable<(String, SpecDocument)> get specDocuments => [
    for (final n in r.set.names)
      if (n != r.prmName) (n, r.set[n]!),
  ];

  /// Element class section id → the ids its entries declare, over every
  /// document of the set other than the `PRM`.
  late final Map<String, Set<String>> declared = releaseRegistryIds(
    r.set.model,
    [for (final (_, d) in specDocuments) d],
  );

  // ---------------------------------------------------------------------
  // 1. References
  // ---------------------------------------------------------------------

  void references() {
    final rel = r.release;
    if (rel.kind == 'initial') {
      if ((rel.base ?? '').isNotEmpty) {
        add(
          SpecReleaseFindingCode.prmReference,
          rel.path,
          'the initial development has no base release, but names '
          '${rel.base}',
          field: 'base',
          concerns: rel.base,
        );
      }
    } else if ((rel.base ?? '').isEmpty) {
      add(
        SpecReleaseFindingCode.prmReference,
        rel.path,
        'a release that is not the initial development names its base '
        'release',
        field: 'base',
      );
    } else {
      _version(rel.path, 'base', rel.base!, 'the base release');
    }
    for (final t in rel.takenIn) {
      _version('${t.path}/content', 'version', t.version, 'a release taken in');
    }
    for (final p in rel.replays) {
      _version('${p.path}/content', 'version', p.version, 'a replayed release');
    }

    final blueprintChecked = r.blueprintName != null;
    if (!blueprintChecked) {
      add(
        SpecReleaseFindingCode.prmReference,
        r.changeSetPath.split('/').first,
        'the set holds no Solution Blueprint: the references into it '
        '(features, requirements, stages, shared sections) are not checked',
        info: true,
      );
    }
    void registry(
      String path,
      String field,
      Iterable<String> ids,
      List<String> registries,
      String what,
    ) {
      if (!blueprintChecked) return;
      for (final id in ids) {
        if (registries.any((g) => declared[g]?.contains(id) ?? false)) {
          continue;
        }
        add(
          SpecReleaseFindingCode.prmReference,
          path,
          '$what $id is declared by no entry of '
          '${registries.join(', ')} in the set',
          field: field,
          concerns: id,
        );
      }
    }

    final ids = itemIds;
    void item(String path, String field, String? id, String what) {
      if (id == null || id.isEmpty || ids.contains(id)) return;
      add(
        SpecReleaseFindingCode.prmReference,
        path,
        '$what $id is no item of the change set',
        field: field,
        concerns: id,
      );
    }

    final replayed = {
      for (final p in rel.replays)
        if (p.version != null) p.version!,
    };
    for (final i in r.changeItems) {
      registry(i.formPath, 'features', i.features, kFeatureRegistry, 'feature');
      registry(
        i.formPath,
        'requirements',
        i.requirements,
        kRequirementRegistries,
        'requirement',
      );
      registry(i.formPath, 'stages', i.stages, kStageRegistry, 'stage');
      final replaces = i.replaces;
      if (replaces != null && replaces.isNotEmpty) {
        final ref = SpecChangeItemRef.parse(replaces);
        if (ref == null || !ref.qualified) {
          add(
            SpecReleaseFindingCode.prmReference,
            i.formPath,
            'replaces "$replaces" is no item of a replayed release, '
            '<version>:CHI-ITEM-<n>',
            field: 'replaces',
            concerns: replaces,
          );
        } else if (!replayed.contains(ref.version)) {
          add(
            SpecReleaseFindingCode.prmReference,
            i.formPath,
            'replaces $replaces, but ${ref.version} is no release this '
            'release replays',
            field: 'replaces',
            concerns: replaces,
          );
        }
      }
      for (final g in i.defect?.sameGapElsewhere ?? const <SpecGapClosure>[]) {
        item('${g.path}/content', 'closedBy', g.closedBy, 'the closing item');
      }
    }

    final providerIds = {for (final p in r.providers) p.id};
    void provider(String path, String field, String? id) {
      if (id == null || id.isEmpty || providerIds.contains(id)) return;
      add(
        SpecReleaseFindingCode.prmReference,
        path,
        'provider $id is no provider of the release',
        field: field,
        concerns: id,
      );
    }

    for (final s in r.syncPoints) {
      provider('${s.path}/content', 'partnerProduct', s.partnerProduct);
      if (s.sharedSectionsPath != null) {
        registry(
          s.sharedSectionsPath!,
          'refs',
          s.sharedSections,
          kSharedSectionRegistry,
          'shared section',
        );
      }
    }

    for (final d in r.dependencyChanges) {
      final at = d.address;
      provider(at, 'spec.provider', d.provider);
      _interface(at, d.interface);
      final later = d.neededByOtherRelease(rel.version);
      if (d.neededByRelease != null) _neededByRelease(at, d, rel.product);
      // A later release's change items are that release's, not this one's.
      if (!later) {
        for (final id in d.neededByChangeItems) {
          item(at, 'spec.neededBy.changeItems', id, 'the change item');
        }
      }
      registry(
        at,
        'spec.neededBy.features',
        d.neededByFeatures,
        kFeatureRegistry,
        'feature',
      );
      registry(
        at,
        'spec.neededBy.stages',
        d.neededByStages,
        kStageRegistry,
        'stage',
      );
      registry(
        at,
        'spec.neededBy.deferred',
        d.neededByDeferred,
        kDeferredRegistry,
        'deferred item',
      );
      final own = '${rel.product}@${rel.version}#';
      for (final q in d.changeItems) {
        if (!q.startsWith(own)) continue;
        item(
          at,
          'spec.changeItems',
          q.substring(own.length),
          'the change item',
        );
      }
    }

    final dlr = r.deliveryRecord;
    registry(
      dlr.formPath,
      'stagesDelivered',
      dlr.stagesDelivered,
      kStageRegistry,
      'stage',
    );
    for (final e in dlr.items) {
      item('${e.path}/content', 'changeItem', e.changeItem, 'the change item');
    }
    for (final s in dlr.switchedOff) {
      registry(
        '${s.path}/content',
        'feature',
        [if ((s.feature ?? '').isNotEmpty) s.feature!],
        kFeatureRegistry,
        'feature',
      );
    }
    for (final f in dlr.featureStatus) {
      registry(
        '${f.path}/content',
        'feature',
        [if ((f.feature ?? '').isNotEmpty) f.feature!],
        kFeatureRegistry,
        'feature',
      );
    }
  }

  void _version(String path, String field, String? version, String what) {
    if (version == null || version.isEmpty) return;
    if (kReleaseVersionPattern.hasMatch(version)) return;
    add(
      SpecReleaseFindingCode.prmReference,
      path,
      '$what "$version" is no release version (major.minor.patch)',
      field: field,
      concerns: version,
    );
  }

  /// A dependency change's `spec.neededBy.release`: a release version, of
  /// this product when it names one.
  void _neededByRelease(String at, SpecDependencyChange d, String? product) {
    const field = 'spec.neededBy.release';
    final named = d.neededByProduct;
    if (named != null && product != null && named != product) {
      add(
        SpecReleaseFindingCode.prmReference,
        at,
        'the release ${d.neededByRelease} that needs the dependency change '
        'is one of $named, not of $product',
        field: field,
        concerns: d.neededByRelease,
      );
    }
    _version(at, field, d.neededByVersion, 'the release that needs it');
  }

  /// A dependency change's interface: a document path whose first segment
  /// is a root of the model, holding a value in that root's document. A root
  /// whose document the set does not hold cannot be checked (info).
  void _interface(String at, String? path) {
    if (path == null || path.isEmpty) return;
    final root = path.split('/').first;
    final known = r.set.model.roots.any((x) => x.sectionId == root);
    final name = known ? r.set.nameOf(root) : null;
    if (known && name == null) {
      add(
        SpecReleaseFindingCode.prmReference,
        at,
        'the interface $path is in a $root document the set does not hold; '
        'it is not checked',
        field: 'spec.interface',
        concerns: path,
        info: true,
      );
      return;
    }
    if (known && r.set[name!]!.hasValuesUnder(path)) return;
    add(
      SpecReleaseFindingCode.prmReference,
      at,
      known
          ? 'the interface $path holds nothing in $name'
          : 'the interface $path names no document root of the model',
      field: 'spec.interface',
      concerns: path,
    );
  }

  // ---------------------------------------------------------------------
  // 2. Categories
  // ---------------------------------------------------------------------

  void categories() {
    final kind = r.release.kind;
    if (kind == null || !kReleaseCategoryTable.containsKey(kind)) {
      add(
        SpecReleaseFindingCode.prmCategory,
        r.release.path,
        kind == null
            ? 'the release has no kind, so no category can be checked'
            : 'the kind "$kind" is no release kind '
                  '(${kReleaseKinds.join(', ')})',
        field: 'kind',
        concerns: kind,
      );
      return;
    }
    for (final i in taken) {
      final category = i.category;
      if (category == null || !kChangeCategories.contains(category)) {
        add(
          SpecReleaseFindingCode.prmCategory,
          i.formPath,
          category == null
              ? '${i.id} has no category'
              : '${i.id} has the category "$category", which is none of '
                    '${kChangeCategories.join(', ')}',
          field: 'category',
          concerns: category,
        );
        continue;
      }
      final condition = releaseCategoryCondition(kind, category);
      switch (condition) {
        case null:
          add(
            SpecReleaseFindingCode.prmCategory,
            i.formPath,
            kind == 'initial'
                ? 'the initial development has no change set; ${i.id} '
                      '($category) is not taken'
                : '${kind == 'emergency' ? 'an' : 'a'} $kind release takes '
                      'no $category item (${i.id})',
            field: 'category',
            concerns: category,
          );
        case 'urgent':
          add(
            SpecReleaseFindingCode.prmCategory,
            i.formPath,
            'an emergency takes ${i.id} ($category) only when it is urgent: '
            'confirmed by a person in the planning review',
            field: 'category',
            concerns: category,
            info: true,
          );
        case 'fixSized':
          add(
            SpecReleaseFindingCode.prmCategory,
            i.formPath,
            'a patch takes ${i.id} ($category) only when it is fix-sized: '
            'confirmed by a person in the planning review',
            field: 'category',
            concerns: category,
            info: true,
          );
      }
    }
  }

  // ---------------------------------------------------------------------
  // 3. Blocked features
  // ---------------------------------------------------------------------

  void blockedFeatures() {
    final planned = r.release.plannedRelease;
    for (final i in taken) {
      if (i.category != 'cFeature') continue;
      for (final f in i.features) {
        for (final d in r.dependencyChanges) {
          if (!d.neededByFeatures.contains(f)) continue;
          if (dependencyChangeAvailable(d, planned)) continue;
          add(
            SpecReleaseFindingCode.prmBlockedFeature,
            i.formPath,
            'feature $f of ${i.id} needs ${d.id}, which is still '
            'unavailable for this release',
            field: 'features',
            concerns: d.address,
          );
        }
      }
    }
  }

  // ---------------------------------------------------------------------
  // 4. Heading change ids
  // ---------------------------------------------------------------------

  void changeIds() {
    final ids = itemIds;
    final takenIn = {
      for (final t in r.release.takenIn)
        if (t.version != null) t.version!,
    };
    final named = <String>{};
    for (final name in r.set.names) {
      final d = r.set[name]!;
      for (final path in d.changesPaths.toList()..sort()) {
        for (final text in d.changes(path)!) {
          final ref = SpecChangeItemRef.parse(text);
          if (ref == null) continue; // changesMalformed, the instance tier's
          if (!ref.qualified) {
            named.add(ref.id);
            if (ids.contains(ref.id)) continue;
            add(
              SpecReleaseFindingCode.prmUnnamedChange,
              r.changeSetPath,
              'the heading change id ${ref.id} names no item of the change '
              'set',
              concerns: path,
            );
          } else if (!takenIn.contains(ref.version)) {
            add(
              SpecReleaseFindingCode.prmUnnamedChange,
              r.release.path,
              'the heading change id $ref names release ${ref.version}, '
              'which is not taken in',
              field: 'takenIn',
              concerns: path,
            );
          }
        }
      }
    }
    for (final i in r.changeItems) {
      if (!kChangedItemStatuses.contains(i.status)) continue;
      if (named.contains(i.id)) continue;
      if (i.category == 'fDefect' &&
          kCodeOnlyRootCauses.contains(i.defect?.rootCause)) {
        continue;
      }
      add(
        SpecReleaseFindingCode.prmUnchangedItem,
        i.path,
        '${i.id} is ${i.status} but no heading names it among its change '
        'ids',
      );
    }
  }

  // ---------------------------------------------------------------------
  // 5. Defect details
  // ---------------------------------------------------------------------

  void defects() {
    for (final i in taken) {
      if (i.category != 'fDefect') continue;
      final d = i.defect;
      final at = d?.path ?? '${i.path}/defectDetail';
      void missing(String field, String what) => add(
        SpecReleaseFindingCode.prmDefectDetail,
        at,
        '${i.id} has no $what${atGate ? '' : ' yet (a gate requires it)'}',
        field: field,
        info: !atGate,
      );
      if ((d?.rootCause ?? '').isEmpty) missing('rootCause', 'root cause');
      if (d == null || d.clarifications.isEmpty) {
        missing('clarifications', 'clarification');
      }
      if (d == null || d.regressionTests.isEmpty) {
        missing('regressionTests', 'regression test');
      }
      final runs = d?.evidence ?? const <SpecEvidenceRun>[];
      if (!runs.any((e) => e.side == 'base' && e.result == 'fail')) {
        missing('evidence', 'red run on the base (a base run that fails)');
      }
      if (!runs.any((e) => e.side == 'release' && e.result == 'pass')) {
        missing(
          'evidence',
          'green run on the release (a release run that passes)',
        );
      }
      if ((d?.escapeNote ?? '').isEmpty) missing('escapeNote', 'escape note');
    }

    final version = r.release.version;
    if (version == null || version.isEmpty) return;
    for (final (_, d) in specDocuments) {
      for (final path in d.formPaths.toList()..sort()) {
        final origin = d.formField(path, 'origin')?.trim();
        if (origin == null || origin.isEmpty) continue;
        final ref = SpecChangeItemRef.parse(origin);
        if (ref == null || ref.version != version) continue;
        final item = r.item(ref.id);
        if (item != null && item.category == 'fDefect') continue;
        add(
          SpecReleaseFindingCode.prmClarificationOrigin,
          r.changeSetPath,
          item == null
              ? 'the clarification origin $origin names no item of the '
                    'change set'
              : 'the clarification origin $origin names ${ref.id}, which '
                    'is no category F item',
          field: 'origin',
          concerns: path,
        );
      }
    }
  }

  // ---------------------------------------------------------------------
  // 7. Delivery
  // ---------------------------------------------------------------------

  void delivery() {
    final dlr = r.deliveryRecord;
    for (final e in dlr.items) {
      if (e.delivered != true) continue;
      for (final MapEntry(key: field, value: v) in e.conditions.entries) {
        if (v == true) continue;
        add(
          SpecReleaseFindingCode.prmDelivery,
          '${e.path}/content',
          '${e.changeItem ?? e.id} is recorded delivered, but $field '
              '${v == false ? 'is false' : 'is not recorded'}',
          field: field,
          concerns: e.changeItem,
        );
      }
    }
    for (final i in r.changeItems) {
      if (i.status != 'delivered') continue;
      SpecDeliveredItem? entry;
      for (final e in dlr.items) {
        if (e.changeItem == i.id) {
          entry = e;
          break;
        }
      }
      if (entry == null) {
        add(
          SpecReleaseFindingCode.prmDelivery,
          i.formPath,
          '${i.id} is delivered, but the delivery record holds no entry '
          'for it',
          field: 'status',
        );
      } else if (entry.delivered != true) {
        add(
          SpecReleaseFindingCode.prmDelivery,
          i.formPath,
          '${i.id} is delivered, but its delivery record entry says it is '
          'not',
          field: 'status',
          concerns: entry.path,
        );
      }
    }
    if (r.release.status == 'released') {
      if (!dlr.present) {
        add(
          SpecReleaseFindingCode.prmDelivery,
          dlr.path,
          'the release is released, but has no delivery record',
        );
      }
      if ((dlr.changeReport ?? '').isEmpty) {
        add(
          SpecReleaseFindingCode.prmDelivery,
          dlr.formPath,
          'the release is released, but its delivery record names no '
          'release change report',
          field: 'changeReport',
        );
      }
    }
  }
}
