// `tom_specs_model_rules.md` §5.10, §10.2 invariant TEST-FACET: every item
// kind tests are derived from (`@TestBasis`) carries the examples-and-criteria
// facet or one of the places that count as it (`@TestFacet`), through a member
// or a list's element class.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_specs_clitool/tom_specs_clitool.dart';

ModelClass _cls(
  String name, [
  List<AnnotationData> annotations = const [],
  List<ModelField> fields = const [],
]) => ModelClass(name: name, annotations: annotations, fields: fields);

final _basis = AnnotationData('TestBasis');
final _facet = AnnotationData('TestFacet');

ModelField _member(String name, String type) =>
    ModelField(name: name, typeName: type);

ModelField _list(String name, String element) => ModelField(
  name: name,
  typeName: 'List<$element>',
  isList: true,
  listElementTypeName: element,
  listElementIsComplex: true,
);

void main() {
  group('the rule', () {
    final facet = _cls('ExamplesAndCriteria', [_facet]);
    final example = _cls('FacetExampleEntry', [_facet]);
    final plain = _cls('Notes');

    test('a test basis without a facet is a violation', () {
      final found = testFacetViolations({
        'Operation': _cls('Operation', [_basis], [_member('notes', 'Notes')]),
        'Notes': plain,
        'ExamplesAndCriteria': facet,
      });
      expect(found, [contains('TEST-FACET: Operation is a @TestBasis')]);
    });

    test('a facet member satisfies it, nullable or not', () {
      expect(
        testFacetViolations({
          'Operation': _cls(
            'Operation',
            [_basis],
            [_member('examplesAndCriteria', 'ExamplesAndCriteria?')],
          ),
          'ExamplesAndCriteria': facet,
        }),
        isEmpty,
      );
    });

    test('a list of facet entries satisfies it', () {
      expect(
        testFacetViolations({
          'ErrorCode': _cls(
            'ErrorCode',
            [_basis],
            [_list('codeExamples', 'FacetExampleEntry')],
          ),
          'FacetExampleEntry': example,
        }),
        isEmpty,
      );
    });

    test('a class that is no test basis is not checked', () {
      expect(
        testFacetViolations({
          'Notes': _cls('Notes', const [], [_member('text', 'String')]),
        }),
        isEmpty,
      );
    });
  });

  test('the model holds it, and marks every item kind of tom_specs_model_rules.md §5.10', () async {
    final modelPath = p.normalize(
      p.join(Directory.current.path, '..', 'tom_specs_model'),
    );
    final reader = ModelReader(createAnalysisDriver(modelPath));
    await reader.analyzePackage(p.join(modelPath, 'lib'));
    final classes = reader.classes;
    expect(testFacetViolations(classes), isEmpty);
    final bases = {
      for (final MapEntry(:key, :value) in classes.entries)
        if (value.getAnnotation('TestBasis') != null) key,
    };
    expect(bases, {
      'FunctionalRequirementEntry',
      'TechnicalRequirementEntry',
      'SecurityRequirementEntry',
      'OrganizationalRequirementEntry',
      'BusinessRuleEntry',
      'ExternalInterfaceEntry',
      'ScenarioEntry',
      'InteractionEntry',
      'ServerOperationEntry',
      'ErrorCodeEntry',
      'ScreenEntry',
      'AccessControlModel',
      'RoleDataScopeEntry',
      'RoleInheritanceRuleEntry',
      'RoleCombinationConstraintEntry',
    });
    // The whole model is analysed: seconds alone, longer beside the rest
    // of the suite, as the generator tests that analyse it allow.
  }, timeout: const Timeout(Duration(minutes: 5)));
}
