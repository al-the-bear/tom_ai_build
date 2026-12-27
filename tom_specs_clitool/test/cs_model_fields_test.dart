/// The generated CsModel field table (`support/cs_model_fields.g.dart`) is
/// the CsModel source's: generated again from `lib/src/codespecs/cs_model.dart`
/// it is the committed file, so a field added to CsModel reaches the IR field
/// test (`irspecs_ir_test.dart`) as soon as it exists.
@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_specs_clitool/tom_specs_clitool.dart';

import 'support/cs_model_fields.g.dart';
import 'support/cs_model_fields_codegen.dart';

void main() {
  test('CMF-1: the committed table is the one the CsModel source gives', () {
    expect(
      File(csModelFieldsTarget).readAsStringSync(),
      generateCsModelFields(File(csModelSource).readAsStringSync()),
      reason: 'run dart run test/support/cs_model_fields_codegen.dart',
    );
  });

  test('CMF-2: the table reads every field of a class, and knows only '
      'CsModel classes', () {
    final classes = csModelClassFields(File(csModelSource).readAsStringSync());
    expect(classes['CsLocation'], ['file', 'line']);
    expect(csModelFields(const CsLocation('a.dart', 3)), {
      'file': 'a.dart',
      'line': 3,
    });
    expect(csModelFields('not a CsModel object'), isNull);
  });
}
