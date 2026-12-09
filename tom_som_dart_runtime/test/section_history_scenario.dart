// The release the section-history tests read: three review rounds of a
// Solution Blueprint, each ended with `roundEnd`, its report kept. Used by
// `spec_section_history_test.dart` (over the release fixtures) and by
// `section_history_case_runner.dart` (over the conformance corpus's
// change-marks document); both documents hold the sections it touches.
//
// - round-1: FRE-REQU-1's statement (marked) and description (by hand,
//   unattributed); EXTINT-ITEM-1's name; STAGE-STAG-1's name; the root's
//   content.
// - round-2: FRE-REQU-2 moved before FRE-REQU-1 (FRE-REQU-1 is now
//   `FRE-REQU-LST-2`) and its statement changed; EXTINT-ITEM-1 renamed
//   EXTINT-ITEM-9.
// - round-3: FRE-REQU-1's statement again; STAGE-STAG-1 removed; the root's
//   content changed and a take-in's conflict block added to it.
library;

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _fre = 'SBP/requirements/FRE-REQU-LST';
const _at = '2027-03-01T10:00+01:00';

/// The conflict block a take-in leaves in the root's content.
const sectionHistoryConflict =
    '> ⚖️ **X-1 — Conflicting changes:** SBP, paragraph 0\n'
    '> - (base) The Tom UAM Solution Blueprint, cut down for the export.\n'
    '> - (a) **1.0.1:** The Tom UAM Solution Blueprint, cut down for the '
    'patch.\n'
    '>\n'
    '> **Decision:**';

/// The three round reports of the release, in round order, as
/// `(name, text)`; [sbp] and [prm] are fresh copies of the documents (the
/// release in work). [documents] receives the Blueprint as each round left
/// it (its marks removed).
List<(String, String)> sectionHistoryReports({
  required SpecModel model,
  required SpecDocument sbp,
  required SpecDocument prm,
  SpecSchemaResolver? schemas,
  List<SpecDocument>? documents,
}) {
  SpecChangeWriter writer(SpecDocument d, String item) => SpecChangeWriter(
    d,
    SpecChangeContext([item], author: 'alice', at: _at),
    model: model,
    schemas: schemas,
  );
  SpecDocument copy(SpecDocument d) => SpecDocument()..loadJson(d.toJson());

  final reports = <(String, String)>[];
  var current = sbp;
  void end(int n, SpecDocument to) {
    final result = roundEnd(
      model,
      prm: prm,
      from: {'a.sbp.tomspecs.yaml': current},
      to: {'a.sbp.tomspecs.yaml': to},
      round: 'round-$n',
      step: '03_review/$n',
      fromCommit: '${'$n' * 8}a',
      toCommit: '${'${n + 1}' * 8}a',
      schemas: schemas,
    );
    reports.add((
      'phase3/03_review/$n/round-$n.change-report.md',
      result.report,
    ));
    current = result.cleaned['a.sbp.tomspecs.yaml'] ?? to;
    documents?.add(current);
  }

  // round-1
  var d = copy(current);
  writer(
    d,
    'CHI-ITEM-3',
  ).setFormField('$_fre-1/content', 'statement', 'Tenant export with audit');
  d.setFormField(
    '$_fre-1/content',
    'description',
    'A tenant administrator exports the whole tenant.',
  );
  writer(d, 'CHI-ITEM-3').setFormField(
    'SBP/EXTINT-ITEM-LST-1/content',
    'name',
    'Tenant export API v2',
  );
  writer(
    d,
    'CHI-ITEM-1',
  ).setFormField('SBP/STAGE-STAG-LST-1/content', 'name', 'Stage 1: pilot');
  writer(d, 'CHI-ITEM-3').setContent(
    'SBP/content',
    'The Tom UAM Solution Blueprint, cut down for the export.',
  );
  end(1, d);

  // round-2
  d = copy(current);
  writer(d, 'CHI-ITEM-5').moveListItem(model, '$_fre-2', 0);
  writer(
    d,
    'CHI-ITEM-5',
  ).setItemSectionId('SBP/EXTINT-ITEM-LST-1', 'EXTINT-ITEM-9');
  writer(d, 'CHI-ITEM-5').setFormField(
    '$_fre-1/content',
    'statement',
    'Delegation expiry at midnight',
  );
  end(2, d);

  // round-3
  d = copy(current);
  writer(d, 'CHI-ITEM-5').setFormField(
    '$_fre-2/content',
    'statement',
    'Tenant export with signed audit',
  );
  writer(d, 'CHI-ITEM-1').removeListItem('SBP/STAGE-STAG-LST-1');
  writer(d, 'CHI-ITEM-3').setContent(
    'SBP/content',
    'The Tom UAM Solution Blueprint, cut down for the export of tenants.',
  );
  d.setContent(
    'SBP/content',
    '${d.content('SBP/content')}\n\n$sectionHistoryConflict',
  );
  end(3, d);
  return reports;
}
