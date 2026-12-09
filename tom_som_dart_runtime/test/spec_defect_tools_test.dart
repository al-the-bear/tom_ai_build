// The document side of the defect tools (`specCriteria`) over the
// defect-tools tier's fixture, built in memory by its case runner. The
// conformance tier `defect_criteria_cases.json` replays it case by case.
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'defect_criteria_case_runner.dart';

void main() {
  final criteria = specCriteria({'sbp': defectCriteriaBlueprint()});

  test('every place counted, each with its kind and item', () {
    expect(
      [for (final c in criteria) '${c.sectionId} ${c.kind} ${c.itemId}'],
      [
        'RULEXM-EXAM-1 example BRULE-RULE-LIMIT',
        'FACRIT-CRIT-1 criterion BRULE-RULE-LIMIT',
        'FACRIT-CRIT-2 criterion BRULE-RULE-LIMIT',
        'FAEXM-EXAM-1 example BRULE-RULE-LIMIT',
        'INTESC-TEST-1 scenario EXTINT-INTF-ERP',
        'ACE-CRIT-1 criterion FRE-REQU-ORDER',
        'RQTSC-TEST-1 testCase FRE-REQU-ORDER',
      ],
    );
  });

  test('a clarification is an entry with an origin', () {
    expect(
      {
        for (final c in criteria)
          if (c.isClarification) c.sectionId: c.origin,
      },
      {'FACRIT-CRIT-2': '1.0.1:CHI-ITEM-1', 'ACE-CRIT-1': '1.1.0:CHI-ITEM-2'},
    );
  });

  test('a document without criteria has none', () {
    expect(specCriteria({'empty': SpecDocument()}), isEmpty);
  });
}
