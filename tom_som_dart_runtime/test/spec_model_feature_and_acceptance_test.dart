/// Three places of the real model, each read by the checks every runtime has
/// (Tom UAM's DEP-33, tom_specs uamdep100_35_alßi-dep-33-change):
///
/// * the feature–stage matrix entry's `stage` (`FSM.stage`) is the feature's
///   target stage, derived through `featureId` from a member section of the
///   matched feature row (`FESTAS.targetStage`);
/// * the prototype's excluded features (`PFSS.excludedFeatures`) name the
///   feature register, not the prototype's own feature entries;
/// * the acceptance-criteria summary (`ACSUM-ITEM-LST`) names every criterion
///   of the list of record once, each with a shortened text of its own.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _plan = 'SBP/deliveryTransitionAndRollout/systemStagePlan';
const _features = '$_plan/featurePrioritization/featurePriorityRegister';
const _matrix = '$_plan/featurePrioritization/featureStageMatrix';
const _subset =
    'SBP/experienceAndInterfaceDesign/designFollowUp/prototype/'
    'featureSubset/PFSS';
const _criteria =
    'SBP/qualityAndAcceptanceModel/deliveryAcceptance/'
    'acceptancePlan/acceptanceCriteria';
const _summary =
    'SBP/qualityAndAcceptanceModel/systemQualityGoals/acceptanceCriteria';

void main() {
  late SpecModel model;
  setUpAll(() {
    model = SpecModel.fromJson(
      jsonDecode(
            File(
              '${Directory.current.path}/../tom_som_dart_v0/meta/'
              'spec_model.meta.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>,
    );
  });

  /// A Blueprint with two stages and two features, each staged.
  SpecDocument blueprint() {
    final d = SpecDocument();
    for (final s in ['STAGE-STAG-MVP', 'STAGE-STAG-GA']) {
      d.addListItem('$_plan/STAGE-STAG-LST', sectionId: s);
    }
    for (final (f, stage) in [
      ('FPE-ITEM-LOGIN', 'STAGE-STAG-MVP'),
      ('FPE-ITEM-AUDIT', 'STAGE-STAG-GA'),
    ]) {
      final item = d.addListItem('$_features/FPE-ITEM-LST', sectionId: f);
      d.setFormField('$item/FESTAS', 'targetStage', stage);
      final row = d.addListItem('$_matrix/FSM-ITEM-LST');
      d.setFormField('$row/content', 'featureId', f);
    }
    return d;
  }

  List<String> codes(SpecDocument d, SpecValidationCode code) => [
    for (final e in validateDocument(model, d))
      if (e.code == code) e.path,
  ];

  test('SMF-1: deriveFields writes each matrix entry\'s stage from its '
      'feature\'s target stage', () {
    final d = blueprint();
    deriveFields(model, d, marked: false);
    expect(
      [
        for (final i in d.listItems('$_matrix/FSM-ITEM-LST'))
          d.formField('$i/content', 'stage'),
      ],
      ['STAGE-STAG-MVP', 'STAGE-STAG-GA'],
    );
    expect(codes(d, SpecValidationCode.derivedValueMismatch), isEmpty);
  });

  test('SMF-2: a stage the matrix states differently from its feature is '
      'reported', () {
    final d = blueprint();
    deriveFields(model, d, marked: false);
    d.setFormField('$_matrix/FSM-ITEM-LST-1/content', 'stage', 'STAGE-STAG-GA');
    expect(codes(d, SpecValidationCode.derivedValueMismatch), [
      '$_matrix/FSM-ITEM-LST-1/content',
    ]);
  });

  test('SMF-3: an excluded feature names the feature register; a prototype '
      'feature entry id there dangles', () {
    final d = blueprint();
    d.setFormField(_subset, 'excludedFeatures', 'FPE-ITEM-AUDIT');
    expect(codes(d, SpecValidationCode.danglingReference), isEmpty);
    d.setFormField(_subset, 'excludedFeatures', 'PFE-FEAT-AUDIT');
    expect(codes(d, SpecValidationCode.danglingReference), [_subset]);
  });

  test('SMF-4: the acceptance-criteria summary names every criterion once, '
      'in its own words; a criterion it leaves out is reported', () {
    final d = SpecDocument();
    for (final (id, text) in [
      ('DACEN-ITEM-NO-LOCKOUT', 'No administrator locks the tenant out.'),
      ('DACEN-ITEM-AUDIT', 'An auditor answers who could do what, when.'),
    ]) {
      final c = d.addListItem('$_criteria/DACEN-ITEM-LST', sectionId: id);
      d.setFormField('$c/content', 'criterion', text);
    }
    final s = d.addListItem('$_summary/ACSUM-ITEM-LST');
    d.setFormField('$s/content', 'criterionId', 'DACEN-ITEM-NO-LOCKOUT');
    d.setFormField('$s/content', 'summary', 'No lock-out.');
    expect(codes(d, SpecValidationCode.detailNotInSummary), [
      '$_criteria/DACEN-ITEM-LST-2',
    ], reason: 'DACEN-ITEM-AUDIT has no summary');
    final t = d.addListItem('$_summary/ACSUM-ITEM-LST');
    d.setFormField('$t/content', 'criterionId', 'DACEN-ITEM-AUDIT');
    d.setFormField('$t/content', 'summary', 'Audit answers.');
    expect([
      for (final e in validateDocument(model, d))
        if (e.path.startsWith('$_summary/') || e.path.startsWith('$_criteria/'))
          '${e.code} ${e.path}',
    ], isEmpty);
  });
}
