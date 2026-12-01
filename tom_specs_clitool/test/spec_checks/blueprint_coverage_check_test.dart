// Tests of the Blueprint coverage check
// (`tom_som_dart_runtime/lib/src/spec_checks/blueprint_coverage_check.dart`).
//
//   testkit :test --test-args="test/spec_checks/blueprint_coverage_check_test.dart"
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/spec_checks.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';

/// A Blueprint holding two requirements, one in-scope item, a handler
/// registry, two operations and one screen with one action, in the
/// Blueprint's YAML shapes.
String blueprint({
  String scopeRefs = 'FRE-REQU-A, TERQ-REQU-X',
  String secondScopeRefs = '',
  String handlers = 'ownObject',
  String namedHandler = 'ownObject',
  String callerScreens = 'SCREN-ITEM-USERS',
  String actionOperations = 'listUsers',
}) =>
    '''
version: 2
document:
  SBP D00SolutionBlueprint:
    INSC introductionAndScope:
      SYDSC systemDescription:
        SYPUP systemPurpose:
          SCBND scopeBoundaries:
            SIE-INSC-LST inScopeItems:
              SIE-INSC-USERS:
                content:
                  relatedRequirements: $scopeRefs
${secondScopeRefs.isEmpty ? '' : '              SIE-INSC-AUDIT:\n                content:\n                  relatedRequirements: $secondScopeRefs\n'}      RO requirements:
        FR functionalRequirements:
          FRE-REQU-LST requirements:
            FRE-REQU-A:
              headline: A
        TR1 technicalRequirements:
          TERQ-REQU-LST requirements:
            TERQ-REQU-X:
              headline: X
    INDM informationAndDataModel:
      SVOPR serverOperationRegistry:
        SVOPE-OPER-LST operations:
          SVOPE-OPER-LIST-USERS:
            content:
              operationName: listUsers
            AZREQ authorization:
              AZREQ-CUST customRequirement:
                handler: $namedHandler
            SVOCT controls:
              callerScreens: $callerScreens
          SVOPE-OPER-DELETE-USER:
            content:
              operationName: deleteUser
    SAAM securityAndAccessModel:
      ACCM accessControl:
        USAU authorization:
          AZHAN-HAND-LST accessHandlers:
${[for (final h in handlers.split(',')) '            AZHAN-HAND-${h.trim().toUpperCase()}:\n              content:\n                handlerName: ${h.trim()}'].join('\n')}
    XID experienceAndInterfaceDesign:
      XCS experienceCodeSpecs:
        SCRDZ screens:
          SCRINV screenInventory:
            SCREN-ITEM-LST items:
              SCREN-ITEM-USERS:
                SCAC actions:
                  SCRAC-ITEM-LST items:
                    SCRAC-ITEM-LIST:
                      content:
                        actionId: act-list
                        operations: $actionOperations
''';

List<String> rules(String yaml) {
  final doc = SpecDocumentYaml.decode(
    yaml,
    buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint'),
  ).document;
  return checkBlueprintCoverage(
    somSpecModel,
    doc,
  ).findings.map((f) => '${f.rule} ${f.id}').toList();
}

void main() {
  group('BCC-1: rules', () {
    test('BCC-1.1: lists level with their lower levels have no finding', () {
      expect(rules(blueprint()), isEmpty);
    });

    test('BCC-1.2: a requirement no in-scope item names, and one named '
        'twice', () {
      expect(rules(blueprint(scopeRefs: 'FRE-REQU-A')), [
        'scopeUnassigned TERQ-REQU-X',
      ]);
      expect(rules(blueprint(secondScopeRefs: 'FRE-REQU-A')), [
        'scopeAssignedTwice FRE-REQU-A',
      ]);
    });

    test('BCC-1.3: a handler named but not declared, and one declared but '
        'not named', () {
      expect(rules(blueprint(namedHandler: 'other')), [
        'handlerUndeclared other',
        'handlerUnused ownObject',
      ]);
      expect(rules(blueprint(handlers: 'ownObject, spare')), [
        'handlerUnused spare',
      ]);
    });

    test('BCC-1.4: an operation naming a screen no action of which calls it, '
        'and an action calling an operation that does not name its screen', () {
      expect(rules(blueprint(actionOperations: '')), [
        'actionMissing listUsers',
      ]);
      expect(rules(blueprint(actionOperations: 'listUsers, deleteUser')), [
        'callerScreenMissing deleteUser',
      ]);
    });

    test('BCC-1.5: a document without the lists has no finding', () {
      expect(
        rules('''
version: 2
document:
  SBP D00SolutionBlueprint:
    INSC introductionAndScope:
      RO requirements:
        FR functionalRequirements:
          FRE-REQU-LST requirements:
            FRE-REQU-A:
              headline: A
'''),
        isEmpty,
      );
    });
  });
}
