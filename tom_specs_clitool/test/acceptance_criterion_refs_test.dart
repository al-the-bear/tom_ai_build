/// A test scenario names every acceptance criterion it verifies
/// (`TESCTR.acceptanceCriterionRef`, a reference list since model 1.13.4,
/// uamsau9): the inverse of the criterion's `DACET.testScenarioRef`, so a
/// scenario that verifies two criteria names both and each names it back.
library;

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

const _pairCodes = {
  SpecValidationCode.inverseMissing,
  SpecValidationCode.multipleReferences,
};

const _sbp = 'SBP/qualityAndAcceptanceModel/deliveryAcceptance/acceptancePlan';

/// Criteria A and B, both naming scenario X back in `testScenarioRef`, and
/// scenario X naming [scenarioNames] in `acceptanceCriterionRef`, under
/// [base] (`QAP` or the Blueprint's acceptance plan).
SpecDocument _doc(String base, String scenarioNames) {
  final d = SpecDocument();
  for (final id in ['DACEN-ITEM-A', 'DACEN-ITEM-B']) {
    final c = d.addListItem(
      '$base/acceptanceCriteria/DACEN-ITEM-LST',
      sectionId: id,
    );
    d.setFormField('$c/DACET', 'testScenarioRef', 'TSSC-TEST-X');
  }
  final t = d.addListItem(
    '$base/userAcceptanceTesting/TSSC-TEST-LST',
    sectionId: 'TSSC-TEST-X',
  );
  d.setFormField('$t/TESCTR', 'acceptanceCriterionRef', scenarioNames);
  return d;
}

List<SpecValidationError> _pairFindings(SpecDocument d) => [
  for (final e in validateDocument(somSpecModel, d))
    if (_pairCodes.contains(e.code)) e,
];

void main() {
  test(
    'ACR-1: the field is a reference list, the inverse of testScenarioRef',
    () {
      final field = somSpecModel.classes.values
          .expand((c) => c.fields)
          .expand((f) => f.formFields)
          .firstWhere((f) => f.name == 'acceptanceCriterionRef');
      expect(field.multiple, isTrue);
      expect(field.inverseOf?.fields, ['DACET.testScenarioRef']);
    },
  );

  test('ACR-2: a scenario naming two criteria validates without '
      'multipleReferences or inverseMissing', () {
    expect(_pairFindings(_doc('QAP', 'DACEN-ITEM-A, DACEN-ITEM-B')), isEmpty);
    expect(_pairFindings(_doc(_sbp, 'DACEN-ITEM-A, DACEN-ITEM-B')), isEmpty);
  });

  test('ACR-3: a scenario named by a second criterion is reported, and '
      'deriveFields appends that criterion, marked', () {
    final d = _doc('QAP', 'DACEN-ITEM-A');
    expect(_pairFindings(d).map((e) => e.code), [
      SpecValidationCode.inverseMissing,
    ]);
    final r = deriveFields(
      somSpecModel,
      d,
      author: 'agent_test',
      at: '2026-12-02T10:00+01:00',
    );
    final change = r.changes.singleWhere(
      (c) => c.field == 'acceptanceCriterionRef',
    );
    expect(
      change.newValue,
      '{~~ DACEN-ITEM-A ~> DACEN-ITEM-A, DACEN-ITEM-B ~~}'
      '{@agent_test 2026-12-02T10:00+01:00}',
    );
    // Accepted, the pair is whole.
    SpecReviewAnnotations(d).acceptAllMarks();
    expect(_pairFindings(d), isEmpty);
    expect(deriveFields(somSpecModel, d, marked: false).changes, isEmpty);
  });

  test('ACR-4: backfill and the sync report treat the field as a list — '
      'no ping-pong with deriveFields', () {
    final set = SpecDocumentSet(somSpecModel, {
      'x.sbp.tomspecs.yaml': _doc(_sbp, 'DACEN-ITEM-A'),
      'x.qap.tomspecs.yaml': _doc('QAP', 'DACEN-ITEM-B, DACEN-ITEM-A'),
    });
    final before = syncReport(set);
    // Compared id by id, as a list: the one id the Blueprint lacks. The
    // Blueprint's own inverse is pending a derivation too (sauvoc7).
    final onField = [
      for (final f in before.findings)
        if ('${f.toJson()}'.contains('acceptanceCriterionRef')) f,
    ];
    expect(
      onField
          .where((f) => f.code == SpecSyncCode.derivedChangePending)
          .map((f) => f.resolution),
      [SpecSyncResolution.deriveFields],
    );
    expect(
      onField
          .where((f) => f.code != SpecSyncCode.derivedChangePending)
          .map((f) => f.message),
      [
        'DACEN-ITEM-B is named in x.qap.tomspecs.yaml and not in '
            'x.sbp.tomspecs.yaml',
      ],
    );
    final b = backfill(set);
    final bp = b.blueprint;
    final levelled = bp.formField(
      '$_sbp/userAcceptanceTesting/TSSC-TEST-LST-1/TESCTR',
      'acceptanceCriterionRef',
    );
    expect(levelled!.split(',').map((s) => s.trim()).toSet(), {
      'DACEN-ITEM-A',
      'DACEN-ITEM-B',
    });
    expect(_pairFindings(bp), isEmpty);
    // The derivation leaves the levelled list as it is, whatever its order.
    expect(deriveFields(somSpecModel, bp, marked: false).changes, isEmpty);
    final after = syncReport(
      SpecDocumentSet(somSpecModel, {
        'x.sbp.tomspecs.yaml': bp,
        'x.qap.tomspecs.yaml': set['x.qap.tomspecs.yaml']!,
      }),
    );
    expect(
      after.findings.where(
        (f) => '${f.toJson()}'.contains('acceptanceCriterionRef'),
      ),
      isEmpty,
    );
  });
}
