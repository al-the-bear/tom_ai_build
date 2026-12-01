/// A list derived item by item over the real object model (uamsau3): the
/// step-up policy's operations (`SUAP > SUOPE-OPER-LST`) are derived from the
/// operations whose controls ask step-up (`SVOCT.stepUp`).
///
/// The validator reports the list item by item, and a marked `deriveFields`
/// adds the missing item and proposes the deletion of the item no operation
/// gives, while an item that stays keeps what is written beneath it and the
/// hand-written step-up entries beside the list are not touched.
library;

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

const _suap =
    'SBP/securityAndAccessModel/accessControl/authentication/authentication/'
    'authenticationFlow/stepUpAuthentication';

/// Two operations asking step-up (always / conditional) and one that does
/// not; the policy lists the first, with a headline of its own, and a stray
/// operation, beside a hand-written step-up entry.
const _blueprint = '''
version: 2
document:
  SBP D00SolutionBlueprint:
    INDM informationAndDataModel:
      SVOPR serverOperationRegistry:
        SVOPE-OPER-LST operations:
          SVOPE-OPER-DELETE-USER:
            content:
              operationName: deleteUser
            SVOCT controls:
              stepUp: always
          SVOPE-OPER-CHANGE-SETTING:
            content:
              operationName: changeSetting
            SVOCT controls:
              stepUp: conditional
              stepUpCondition: for the sender domain
          SVOPE-OPER-LIST-USERS:
            content:
              operationName: listUsers
            SVOCT controls:
              stepUp: none
    SAAM securityAndAccessModel:
      ACCM accessControl:
        IDAUT authentication:
          AUTHEN authentication:
            AUFL authenticationFlow:
              SUAP stepUpAuthentication:
                SUAP-STEP-LST stepUpDetails:
                  SUAP-STEP-DELETE-USER:
                    content: Deleting a user asks step-up by default.
                SUOPE-OPER-LST stepUpOperations:
                  SUOPE-OPER-DELETE-USER:
                    headline: Delete a user
                    content:
                      operation: deleteUser
                      stepUp: always
                  SUOPE-OPER-STRAY:
                    content:
                      operation: purgeAll
                      stepUp: always
''';

void main() {
  final tree = buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint');
  SpecDocument read() => SpecDocumentYaml.decode(_blueprint, tree).document;

  test('DL-1: the derived list is reported item by item', () {
    final codes = [
      for (final e in validateDocument(somSpecModel, read()))
        if (e.code == SpecValidationCode.derivedItemMissing ||
            e.code == SpecValidationCode.derivedItemUnbacked)
          '${e.code.name} ${e.path}',
    ];
    expect(codes, [
      'derivedItemMissing $_suap/SUOPE-OPER-LST',
      'derivedItemUnbacked $_suap/SUOPE-OPER-LST-2',
    ]);
  });

  test('DL-2: a marked deriveFields adds the missing item, proposes the '
      "stray one's deletion, and leaves the rest as it is", () {
    final doc = read();
    final result = deriveFields(
      somSpecModel,
      doc,
      author: 'agent_test',
      at: '2026-12-01T10:00+01:00',
    );
    final d = result.document;
    final items = d.listItems('$_suap/SUOPE-OPER-LST');
    expect(items, hasLength(3));
    // The item that stays: its headline and values as written.
    expect(d.headline(items[0]), 'Delete a user');
    expect(d.formField('${items[0]}/content', 'operation'), 'deleteUser');
    // The stray item, proposed for deletion.
    expect(
      d.formField('${items[1]}/content', 'operation'),
      startsWith('{-- purgeAll --}'),
    );
    // The missing item, added as marks.
    expect(
      d.formField('${items[2]}/content', 'operation'),
      startsWith('{++ changeSetting ++}'),
    );
    expect(
      d.formField('${items[2]}/content', 'condition'),
      startsWith('{++ for the sender domain ++}'),
    );
    // The hand-written step-up entry is untouched.
    final steps = d.listItems('$_suap/SUAP-STEP-LST');
    expect(
      d.content('${steps.single}/content') ?? d.content(steps.single),
      'Deleting a user asks step-up by default.',
    );
    // A second run writes nothing.
    expect(
      deriveFields(
        somSpecModel,
        d,
        author: 'agent_test',
        at: '2026-12-01T10:00+01:00',
      ).changes,
      isEmpty,
    );
  });

  test('DL-3: an unbacked id of a keyed derivation (a feature\'s '
      'dependsOnFeatures, from the dependency rows whose source is the '
      'feature) gets one proposed row carrying the key, once', () {
    const features =
        'SBP/deliveryTransitionAndRollout/systemStagePlan/featurePrioritization';
    final doc = SpecDocumentYaml.decode('''
version: 2
document:
  SBP D00SolutionBlueprint:
    DTRO deliveryTransitionAndRollout:
      SSPL systemStagePlan:
        FEPR featurePrioritization:
          FEPRRE featurePriorityRegister:
            FPE-ITEM-LST items:
              FPE-ITEM-SIGN-IN:
                FEDEIN dependencies:
                  dependsOnFeatures: FPE-ITEM-TENANCY
              FPE-ITEM-TENANCY:
                headline: Tenancy
''', tree).document;
    expect(
      [
        for (final e in validateDocument(somSpecModel, doc))
          if (e.code == SpecValidationCode.derivedValueUnbacked) e.message,
      ],
      [contains('names FPE-ITEM-TENANCY, which no row gives')],
    );
    final result = deriveFields(
      somSpecModel,
      doc,
      author: 'agent_test',
      at: '2026-12-01T10:00+01:00',
    );
    final d = result.document;
    final rows = d.listItems('$features/featureDependencies/FDE-ITEM-LST');
    expect(rows, hasLength(1));
    expect(
      d.formField('${rows.single}/content', 'sourceFeatureId'),
      startsWith('{++ FPE-ITEM-SIGN-IN ++}'),
    );
    expect(
      d.formField('${rows.single}/content', 'targetFeatureId'),
      startsWith('{++ FPE-ITEM-TENANCY ++}'),
    );
    expect(
      deriveFields(
        somSpecModel,
        d,
        author: 'agent_test',
        at: '2026-12-01T10:00+01:00',
      ).changes,
      isEmpty,
    );
  });

  test('DL-4: a feature link unbacked at both ends (dependsOnFeatures and '
      'the other feature\'s blocksFeatures) gets one proposed row', () {
    const features =
        'SBP/deliveryTransitionAndRollout/systemStagePlan/featurePrioritization';
    final doc = SpecDocumentYaml.decode('''
version: 2
document:
  SBP D00SolutionBlueprint:
    DTRO deliveryTransitionAndRollout:
      SSPL systemStagePlan:
        FEPR featurePrioritization:
          FEPRRE featurePriorityRegister:
            FPE-ITEM-LST items:
              FPE-ITEM-SIGN-IN:
                FEDEIN dependencies:
                  dependsOnFeatures: FPE-ITEM-TENANCY
              FPE-ITEM-TENANCY:
                FEDEIN dependencies:
                  blocksFeatures: FPE-ITEM-SIGN-IN
''', tree).document;
    final d = deriveFields(
      somSpecModel,
      doc,
      author: 'agent_test',
      at: '2026-12-01T10:00+01:00',
    ).document;
    expect(
      d.listItems('$features/featureDependencies/FDE-ITEM-LST'),
      hasLength(1),
    );
  });
}
