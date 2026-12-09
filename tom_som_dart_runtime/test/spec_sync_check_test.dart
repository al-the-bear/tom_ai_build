// The cross-product check's readers (`sharedSectionsOf`,
// `sharedSectionValues`, `sectionExtract`; `tom_specs_model_rules.md`
// §9.7.1) over the release fixtures in `test/fixtures/release/` (copies of
// the conformance corpus's). The verdicts are the conformance tier
// `sync_check_cases.json`'s.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/release';
const _ext1 = 'SBP/EXTINT-ITEM-LST-1';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/release.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

SpecDocument _sbp() => SpecDocument.fromYaml(
  File('$_dir/release.sbp.tomspecs.yaml').readAsStringSync(),
  buildSomMetaTree(_model, rootType: 'D00SolutionBlueprint'),
);

void main() {
  test('the register: its entries with their values, relation equal by '
      'default', () {
    final doc = _sbp()
      ..setFormField('SBP/SHSEC-SHAR-LST-1/content', 'role', 'consumer');
    final entries = sharedSectionsOf(SpecDocumentSet(_model, {'sbp': doc}));
    expect(entries, hasLength(1));
    final e = entries.single;
    expect(e.id, 'SHSEC-SHAR-1');
    expect(e.localSection, _ext1);
    expect(e.partnerProduct, 'tom_core');
    expect(e.relation, 'equal');
    expect(e.role, 'consumer');
    expect(e.agreedVersion, isNull);
  });

  test('the values of a section: keyed relative to it, list items by '
      'stored id, release change marks accepted', () {
    final doc = _sbp()
      ..setFormField(
        '$_ext1/content',
        'description',
        'Exports a tenant as {~~JSON~>CSV~~}{#CHI-ITEM-3}.',
      );
    expect(sharedSectionValues(_model, doc, _ext1), {
      'content#name': 'Tenant export API',
      'content#provider': 'tom_core',
      'content#description': 'Exports a tenant as CSV.',
    });
    final list = sharedSectionValues(_model, doc, 'SBP/FPE-ITEM-LST');
    expect(list.keys, [
      'FPE-ITEM-LST[FPE-ITEM-1]/content#name',
      'FPE-ITEM-LST[FPE-ITEM-2]/content#name',
    ]);
  });

  test('the extract holds the section and nothing else of the document', () {
    final x = sectionExtract(_model, _sbp(), _ext1);
    expect(x.path, _ext1);
    expect(x.document.hasValuesUnder(_ext1), isTrue);
    expect(x.document.hasValuesUnder('SBP/FPE-ITEM-LST'), isFalse);
    expect(x.document.hasValuesUnder('SBP/SHSEC-SHAR-LST'), isFalse);
    expect(
      sharedSectionValues(_model, x.document, _ext1),
      sharedSectionValues(_model, _sbp(), _ext1),
    );
    expect(x.referenced, isEmpty);
    expect(x.external, isEmpty);
  });
}
