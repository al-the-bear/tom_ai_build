// `Field.deprecated` in the meta tree: the model JSON's `deprecated` key
// reaches `FormFieldSpec` and the bridge copies it into `SomFormFieldMeta`.
// The writers' refusal and the `deprecatedFieldFindings` warnings are the
// shared corpus's (`deprecated_field_cases.json`, run by every runtime's
// conformance runner); the meta tree is this runtime's own.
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
}
