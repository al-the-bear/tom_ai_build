/// The migration of the release-specific Blueprint fields into a release
/// document (`PRM`): the logic behind `tomspecs :spec-prm-migrate`.
///
/// The Solution Blueprint keeps the system's whole intended scope; what a
/// release plans and delivers belongs to that release's `PRM`
/// (`tom_specs_model_rules.md` §2.5). The fields that said so in the Blueprint
/// are deprecated (`Field.deprecated`), and this migration moves their values:
///
/// | From | To |
/// | ---- | -- |
/// | the stage overview's baseline (`SGOVBS`): version, approval date (else the last revision's date), approver, last revision, revision count | a revision entry of the `PRM` (`revisionHistory`), when it has the version, date and author the model requires; else left in the source and listed |
/// | `SGOVBS` `plannedStartDate` / `plannedEndDate` / `nextScheduledReview` | the release part (`REL`) `plannedStart` / `plannedRelease` / `nextReview` |
/// | a feature's (`FPE`) `deliveryStatus` | the delivery record's `featureStatus` (`FEDLST`) |
/// | a feature's `changeHistory` | nowhere: listed and cleared — history is in the change reports and git |
///
/// It never splits text: a stage's `featureScope` and the free-text
/// dependencies (`FEDEIN` `externalDependencies`, `DFSCP` `dependencies`) stay
/// where they are and are listed for a person, who moves the release sentences
/// into the `PRM` and turns a dependency change into a `dependencyChanges`
/// reference.
///
/// A value the `PRM` already holds differently is a **conflict**: the `PRM`
/// keeps its value and the source keeps its own, so nothing is lost and a
/// person decides. A value the `PRM` already holds the same is not a
/// conflict, so a second run changes nothing.
library;

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The `PRM`'s release part (`REL`), a form.
const kPrmReleaseForm = 'PRM/release/content';

/// The `PRM`'s revision history list.
const kPrmRevisionList = 'PRM/RVENT-REVS-LST';

/// The delivery record's feature status list.
const kPrmFeatureStatusList = 'PRM/deliveryRecord/FEDLST-FEAT-LST';

/// The release part's fields the model requires (`REL`).
const kPrmReleaseRequired = ['product', 'version', 'kind', 'status'];

/// One value the migration moved, dropped or could not move.
class SpecPrmMove {
  /// The source document's name (its file name).
  final String document;

  /// The form's path in the source document.
  final String path;

  /// The form field.
  final String field;

  /// The value the source held.
  final String value;

  /// Where it went (`PRM` path and field), or null when it was dropped.
  final String? to;

  /// For a conflict: the value the `PRM` holds there already.
  final String? prmValue;

  /// Every place a move touches is named; [to] and [prmValue] are absent for
  /// a dropped value.
  const SpecPrmMove({
    required this.document,
    required this.path,
    required this.field,
    required this.value,
    this.to,
    this.prmValue,
  });

  /// The JSON form of the report entry.
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    'field': field,
    'value': value,
    if (to != null) 'to': to,
    if (prmValue != null) 'prmValue': prmValue,
  };
}

/// One text the migration leaves for a person.
class SpecPrmText {
  /// The document's name.
  final String document;

  /// The value's path (a form, or a content leaf).
  final String path;

  /// The form field, or null for a content leaf.
  final String? field;

  /// The text.
  final String text;

  /// The place and the text are always named.
  const SpecPrmText({
    required this.document,
    required this.path,
    required this.text,
    this.field,
  });

  /// The JSON form of the report entry.
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    if (field != null) 'field': field,
    'text': text,
  };
}

/// What a migration did, and what it left for a person.
class SpecPrmMigrationResult {
  /// The values moved into the `PRM` (or found there already).
  final List<SpecPrmMove> moved = [];

  /// The values cleared without a home (a feature's change history).
  final List<SpecPrmMove> dropped = [];

  /// The values the `PRM` already holds differently; left in both places.
  final List<SpecPrmMove> conflicts = [];

  /// Every non-empty `featureScope` of a stage, for a person to move its
  /// release sentences.
  final List<SpecPrmText> featureScopes = [];

  /// Every non-empty free-text dependency, for a person to turn a dependency
  /// change into a `dependencyChanges` reference.
  final List<SpecPrmText> freeTextDependencies = [];

  /// The baseline values left in the source because the revision entry they
  /// make would lack a field the model requires (version, date, author).
  final List<SpecPrmMove> revisionsLeft = [];

  /// The release part's required fields still empty in the `PRM`.
  final List<String> releaseFieldsEmpty = [];

  /// The source documents the migration changed, by name.
  final Set<String> changedSources = {};

  /// Whether the migration changed the `PRM`.
  bool prmChanged = false;

  /// Whether anything is to be written.
  bool get changes => prmChanged || changedSources.isNotEmpty;

  /// The JSON form of the report.
  Map<String, Object?> toJson() => {
    'moved': [for (final m in moved) m.toJson()],
    'dropped': [for (final m in dropped) m.toJson()],
    'conflicts': [for (final m in conflicts) m.toJson()],
    'featureScopes': [for (final t in featureScopes) t.toJson()],
    'freeTextDependencies': [for (final t in freeTextDependencies) t.toJson()],
    'revisionsLeft': [for (final m in revisionsLeft) m.toJson()],
    'releaseFieldsEmpty': releaseFieldsEmpty,
    'changedSources': changedSources.toList()..sort(),
    'prmChanged': prmChanged,
  };
}

/// Moves the deprecated release fields of [sources] (document name →
/// document, the Blueprint and its detail documents) into [prm], in place.
///
/// [sources] are changed only where a value moved or was dropped; [prm] only
/// where a value arrived. Both are left as they were where a value conflicts.
SpecPrmMigrationResult migrateReleaseFields(
  SpecModel model,
  Map<String, SpecDocument> sources,
  SpecDocument prm,
) {
  final refl = SpecReflection(model);
  final result = SpecPrmMigrationResult();
  for (final MapEntry(key: name, value: doc) in sources.entries) {
    for (final path in doc.formPaths.toList()..sort()) {
      switch (_formSectionId(refl, path)) {
        case 'SGOVBS':
          _baseline(name, doc, path, prm, result);
        case 'FS':
          _featureStatus(name, doc, path, prm, result);
        case 'FEDEIN':
          _text(name, doc, path, 'externalDependencies', result);
        case 'DFSCP':
          _text(name, doc, path, 'dependencies', result);
      }
    }
    for (final path in doc.contentPaths.toList()..sort()) {
      // A stage's scope narrative: a text section, its value at its own path.
      if (!path.endsWith('/featureScope') ||
          refl.resolve(path)?.field?.name != 'featureScope') {
        continue;
      }
      final text = doc.content(path) ?? '';
      if (text.trim().isEmpty) continue;
      result.featureScopes.add(
        SpecPrmText(document: name, path: path, text: text),
      );
    }
  }
  if (result.prmChanged || prm.formPaths.contains(kPrmReleaseForm)) {
    for (final f in kPrmReleaseRequired) {
      if ((prm.formField(kPrmReleaseForm, f) ?? '').isEmpty) {
        result.releaseFieldsEmpty.add(f);
      }
    }
  }
  return result;
}

/// The section id of the form at [path]: its member's, or — for a class
/// whose `content` is the form — its class's.
String? _formSectionId(SpecReflection refl, String path) {
  final res = refl.resolve(path);
  if (res == null || res.kind != SpecNodeKind.form) return null;
  if (res.field?.sectionId case final id?) return id;
  final slash = path.lastIndexOf('/');
  if (slash <= 0) return null;
  return refl.resolve(path.substring(0, slash))?.targetClass?.sectionId;
}

/// The stage overview's baseline: the dates to the release part, the rest to
/// one revision entry. Its date is the approval date, else the last plan
/// revision's; an entry still without a version, a date or an author is not
/// written (the `PRM` would not validate), and its values stay in the source,
/// listed in [SpecPrmMigrationResult.revisionsLeft].
void _baseline(
  String name,
  SpecDocument doc,
  String path,
  SpecDocument prm,
  SpecPrmMigrationResult result,
) {
  String v(String f) => doc.formField(path, f) ?? '';
  for (final (from, to) in const [
    ('plannedStartDate', 'plannedStart'),
    ('plannedEndDate', 'plannedRelease'),
    ('nextScheduledReview', 'nextReview'),
  ]) {
    final value = v(from);
    if (value.isEmpty) continue;
    _moveTo(name, doc, path, from, value, prm, kPrmReleaseForm, to, result);
  }

  const revisionFields = [
    'baselineVersion',
    'baselineApprovalDate',
    'baselineApprovedBy',
    'lastPlanRevisionDate',
    'revisionCount',
  ];
  if (revisionFields.every((f) => v(f).isEmpty)) return;
  final approval = v('baselineApprovalDate');
  final entry = {
    'version': v('baselineVersion'),
    'date': approval.isNotEmpty ? approval : v('lastPlanRevisionDate'),
    'author': v('baselineApprovedBy'),
    'summary': [
      'The plan baseline, moved from the Blueprint\'s stage overview.',
      if (v('lastPlanRevisionDate').isNotEmpty)
        'Last plan revision: ${v('lastPlanRevisionDate')}.',
      if (v('revisionCount').isNotEmpty)
        'Revisions since the first approval: ${v('revisionCount')}.',
    ].join(' '),
  };
  if (_revisionRequired.any((f) => entry[f]!.isEmpty)) {
    for (final f in revisionFields) {
      if (v(f).isEmpty) continue;
      result.revisionsLeft.add(
        SpecPrmMove(document: name, path: path, field: f, value: v(f)),
      );
    }
    return;
  }
  var item = _revisionEntry(prm, entry);
  if (item == null) {
    item = prm.addListItem(kPrmRevisionList);
    for (final MapEntry(:key, :value) in entry.entries) {
      if (value.isNotEmpty) prm.setFormField('$item/content', key, value);
    }
    result.prmChanged = true;
  }
  for (final f in revisionFields) {
    if (v(f).isEmpty) continue;
    result.moved.add(
      SpecPrmMove(
        document: name,
        path: path,
        field: f,
        value: v(f),
        to: '$item/content',
      ),
    );
    doc.setFormField(path, f, '');
  }
  result.changedSources.add(name);
}

/// The fields of a revision entry the model requires.
const _revisionRequired = ['version', 'date', 'author'];

/// The revision entry of [prm] that records [entry] already (same version,
/// date and author), or null.
String? _revisionEntry(SpecDocument prm, Map<String, String> entry) {
  for (final item in prm.listItems(kPrmRevisionList)) {
    final form = '$item/content';
    if ([
      'version',
      'date',
      'author',
    ].every((f) => (prm.formField(form, f) ?? '') == entry[f])) {
      return item;
    }
  }
  return null;
}

/// A feature's status form: the delivery status to the delivery record, the
/// change history dropped.
void _featureStatus(
  String name,
  SpecDocument doc,
  String path,
  SpecDocument prm,
  SpecPrmMigrationResult result,
) {
  final history = doc.formField(path, 'changeHistory') ?? '';
  if (history.isNotEmpty) {
    result.dropped.add(
      SpecPrmMove(
        document: name,
        path: path,
        field: 'changeHistory',
        value: history,
      ),
    );
    doc.setFormField(path, 'changeHistory', '');
    result.changedSources.add(name);
  }
  final status = doc.formField(path, 'deliveryStatus') ?? '';
  if (status.isEmpty) return;
  final featureItem = path.substring(0, path.lastIndexOf('/'));
  final feature = doc.itemSectionId(featureItem) ?? featureItem;
  String? item;
  for (final i in prm.listItems(kPrmFeatureStatusList)) {
    if (prm.formField('$i/content', 'feature') == feature) item = i;
  }
  if (item == null) {
    item = prm.addListItem(kPrmFeatureStatusList);
    prm.setFormField('$item/content', 'feature', feature);
  }
  _moveTo(
    name,
    doc,
    path,
    'deliveryStatus',
    status,
    prm,
    '$item/content',
    'status',
    result,
  );
}

/// Moves [value] of [field] at [path] in [doc] to [toField] of the form
/// [toForm] in [prm]; a different value there is a conflict.
void _moveTo(
  String name,
  SpecDocument doc,
  String path,
  String field,
  String value,
  SpecDocument prm,
  String toForm,
  String toField,
  SpecPrmMigrationResult result,
) {
  final there = prm.formField(toForm, toField) ?? '';
  final to = '$toForm $toField';
  if (there.isNotEmpty && there != value) {
    result.conflicts.add(
      SpecPrmMove(
        document: name,
        path: path,
        field: field,
        value: value,
        to: to,
        prmValue: there,
      ),
    );
    return;
  }
  if (there.isEmpty) {
    prm.setFormField(toForm, toField, value);
    result.prmChanged = true;
  }
  result.moved.add(
    SpecPrmMove(document: name, path: path, field: field, value: value, to: to),
  );
  doc.setFormField(path, field, '');
  result.changedSources.add(name);
}

/// A free-text field kept in place and listed for a person.
void _text(
  String name,
  SpecDocument doc,
  String path,
  String field,
  SpecPrmMigrationResult result,
) {
  final text = doc.formField(path, field) ?? '';
  if (text.trim().isEmpty) return;
  result.freeTextDependencies.add(
    SpecPrmText(document: name, path: path, field: field, text: text),
  );
}
