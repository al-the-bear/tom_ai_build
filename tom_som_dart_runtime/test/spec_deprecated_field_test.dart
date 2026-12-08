// `Field.deprecated`: a form field closed to new values. The model JSON's
// `deprecated` key reaches `FormFieldSpec` and the meta tree, `SpecEditor`
// refuses a non-empty value for the field (clearing stays allowed), and
// `deprecatedFieldFindings` lists a filled one — a warning, never a finding of
// `validateDocument`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _reason = 'the contact belongs to the team register now';

/// The shared corpus model with `DEMO/DET`'s `contact` field deprecated.
SpecModel _model() {
  final json =
      jsonDecode(
            File('test/fixtures/corpus/model.meta.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final demo = (json['classes'] as Map<String, dynamic>)['Demo'] as Map;
  for (final f in (demo['fields'] as List).cast<Map>()) {
    if (f['sectionId'] != 'DET') continue;
    for (final ff in (f['formFields'] as List).cast<Map>()) {
      if (ff['name'] == 'contact') ff['deprecated'] = _reason;
    }
  }
  return SpecModel.fromJson(json);
}

void main() {
  final model = _model();
  SpecEditor editor(SpecDocument d) => SpecEditor.forModel(d, model);

  test('the key reaches the field spec and the meta tree', () {
    final specs = editor(SpecDocument()).formFields('DEMO/DET');
    expect(specs.firstWhere((f) => f.name == 'contact').deprecated, _reason);
    expect(specs.firstWhere((f) => f.name == 'owner').deprecated, isNull);
    final det = buildSomMetaTree(model).byId('DET');
    final meta = det!.form!.fields.firstWhere((f) => f.name == 'contact');
    expect(meta.deprecated, _reason);
  });

  test('the writer refuses a new value and writes nothing', () {
    final d = SpecDocument();
    expect(
      () => editor(d).setFormValue('DEMO/DET', 'contact', 'ann@example.org'),
      throwsA(
        isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          allOf(contains('deprecated'), contains(_reason)),
        ),
      ),
    );
    expect(d.formField('DEMO/DET', 'contact'), isNull);
    editor(d).setFormValue('DEMO/DET', 'owner', 'Bob');
    expect(d.formField('DEMO/DET', 'owner'), 'Bob');
  });

  test('a filled field is a warning, never a finding, until cleared', () {
    final d = SpecDocument()
      ..setFormField('DEMO/DET', 'owner', 'Bob')
      ..setFormField('DEMO/DET', 'contact', 'ann@example.org');
    final warnings = deprecatedFieldFindings(model, d);
    expect(warnings, hasLength(1));
    expect(warnings.single.path, 'DEMO/DET');
    expect(warnings.single.field, 'contact');
    expect(warnings.single.value, 'ann@example.org');
    expect(warnings.single.reason, _reason);
    expect(validateDocument(model, d), isEmpty);

    editor(d).setFormValue('DEMO/DET', 'contact', null);
    expect(d.formField('DEMO/DET', 'contact'), isNull);
    expect(deprecatedFieldFindings(model, d), isEmpty);
  });
}
