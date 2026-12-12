// The dependency update's planning writes in the change reports
// (`tom_specs_release_cycles.md` §RCY-DEP-UPD, §RCY-MRK-REP): a round report
// that lists them (`change-report/1.2`, written by the round-end tier's case
// `planning-writes-only`) is read back with them, and a release report that
// takes it as a round carries it through — its file as written, the count in
// the index, nothing escaped for them. The cases themselves are the
// conformance tiers `round_end_cases.json` and `release_report_cases.json`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _corpus = '../tom_som_conformance/corpus';

Map<String, dynamic> _case(String file, String name) =>
    ((jsonDecode(File('$_corpus/$file').readAsStringSync()) as Map)['cases']
            as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((c) => c['name'] == name);

void main() {
  final round = _case('round_end_cases.json', 'planning-writes-only');
  final report = (round['expect'] as Map)['report'] as String;

  test('a round report with planning writes declares change-report/1.2 '
      'and reads back with them', () {
    expect(
      report,
      startsWith('<!-- docspec: $kChangeReportPlanningDocSpec -->'),
    );
    expect(report, contains('## <!--[PLANNING]--> Planning Writes'));
    final read = SpecChangeReport.read(report, 'round-2.change-report.md');
    expect(read.changes, isEmpty);
    expect(
      [for (final w in read.planningWrites) w['pointer']],
      ['/spec/generated', '/spec/state', '/spec/plannedAvailability'],
    );
    expect(read.data['summary'], containsPair('planningWrites', 3));
  });

  test('a release report carries a round report with planning writes '
      'through', () {
    final model = SpecModel.fromJson(
      jsonDecode(File('$_corpus/change_marks.meta.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final result = releaseReport(
      model,
      rounds: [('round-2.change-report.md', report)],
      base: null,
      release: const {},
      product: 'tom_uam',
      version: '1.1.0',
      kind: 'initial',
    );
    expect(result.rounds.single.$2, report);
    expect(
      result.index,
      contains(
        'round-2, step 03_review, 1111111111111111111111111111111111111111 → '
        '2222222222222222222222222222222222222222, 0 change(s), '
        '3 planning write(s)',
      ),
    );
  });
}
