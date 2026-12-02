/// The static tier's `countOf` grammar (`tom_specs_model_rules.md` §6.2.2,
/// §10.2 `REFERS-TO`): a target may be scoped `./` (beneath the section
/// holding the form) or `../` (beneath that section's parent), and nothing
/// else (sauvoc3).
library;

import 'package:test/test.dart';
import 'package:tom_specs_clitool/tom_specs_clitool.dart';

/// A root holding a list of `E` entries and a summary section beside it whose
/// form counts them with [target].
Map<String, ModelClass> _model(String target) => {
  'D00SolutionBlueprint': ModelClass(
    name: 'D00SolutionBlueprint',
    annotations: [
      AnnotationData('Document', {'name': 'Demo', 'description': 'd'}),
      AnnotationData('SectionId', {'id': 'DEMO'}),
    ],
    fields: [
      ModelField(name: 'content', typeName: 'String'),
      ModelField(
        name: 'summary',
        typeName: 'String',
        formFields: [
          FormFieldInfo(name: 'total', typeName: 'int', countOf: [target]),
        ],
      ),
      ModelField(
        name: 'entries',
        typeName: 'List<Entry>',
        isList: true,
        listElementTypeName: 'Entry',
        listElementIsComplex: true,
      ),
    ],
  ),
  'Entry': ModelClass(
    name: 'Entry',
    annotations: [
      AnnotationData('SectionId', {'id': 'E'}),
    ],
    fields: [ModelField(name: 'content', typeName: 'String')],
  ),
};

List<String> _countErrors(String target) => [
  for (final e in validateModel(_model(target), 'D00SolutionBlueprint').errors)
    if (e.contains('countOf:')) e,
];

void main() {
  test('CSS-1: an unscoped, a ./-scoped and a ../-scoped target parse', () {
    expect(_countErrors('E'), isEmpty);
    expect(_countErrors('./E'), isEmpty);
    expect(_countErrors('../E'), isEmpty);
  });

  test('CSS-2: no other scope parses', () {
    for (final t in ['.../E', '../../E', '/E', '.E']) {
      expect(_countErrors(t), [contains('[./|../]<SECTIONID>')], reason: t);
    }
  });

  test('CSS-3: a ../-scoped target still names a list entry class', () {
    expect(_countErrors('../NOPE'), [contains("@SectionId('NOPE')")]);
  });
}
