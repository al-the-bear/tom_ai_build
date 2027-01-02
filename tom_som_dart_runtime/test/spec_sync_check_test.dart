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
  _extractAcrossDocuments();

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

// The extract across the documents of a set (SOM §12.9; tom_specs rcyfin2),
// over the conformance tier `section_extract_cases.json`'s documents.
const _corpus = '../tom_som_conformance/corpus';

void _extractAcrossDocuments() {
  final model = SpecModel.fromJson(
    jsonDecode(File('$_corpus/section_extract.meta.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  SpecDocument read(String file, String root) => SpecDocument.fromYaml(
    File('$_corpus/$file').readAsStringSync(),
    buildSomMetaTree(model, rootType: root),
  );
  SpecDocument iis() => read(
    'section_extract/section_extract.iis.tomspecs.yaml',
    'D07IntegrationInterfaceSpecification',
  );
  SpecDocument sbp() =>
      read('release/release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');
  const interface = 'IIS/externalInterfaces/EIE-INTE-LST-1';

  group('the extract across the documents of a set', () {
    test('an id of another document gives a fragment of its own; only ids '
        'no document holds are external', () {
      final doc = iis();
      final set = SpecDocumentSet(model, {'iis': doc, 'sbp': sbp()});
      final x = sectionExtract(model, doc, interface, set: set);
      expect(x.referenced, ['IIS/externalInterfaces/EIE-INTE-LST-2']);
      expect(x.external, ['ERR-EXPORT-LIMIT']);
      expect(x.fragments, hasLength(1));
      final f = x.fragments.single;
      expect(f.name, 'sbp');
      expect(f.rootType, 'D00SolutionBlueprint');
      expect(f.referenced, ['SBP/FPE-ITEM-LST-1']);
      expect(f.document.hasValuesUnder('SBP/FPE-ITEM-LST-1'), isTrue);
      expect(f.document.hasValuesUnder('SBP/FPE-ITEM-LST-2'), isFalse);
    });

    test('without a set the entries of other documents are external', () {
      final x = sectionExtract(model, iis(), interface);
      expect(x.fragments, isEmpty);
      expect(x.external, ['FPE-ITEM-1', 'ERR-EXPORT-LIMIT']);
    });

    test('the Blueprint is looked in last', () {
      final doc = iis();
      final prm = SpecDocument()..setContent('PRM/content', 'A release.');
      prm.addListItem('PRM/CHI-ITEM-LST', sectionId: 'FPE-ITEM-1');
      prm.setHeadline('PRM/CHI-ITEM-LST-1', 'The same id, another document');
      final set = SpecDocumentSet(model, {
        'iis': doc,
        'sbp': sbp(),
        'prm': prm,
      });
      final x = sectionExtract(model, doc, interface, set: set);
      expect([for (final f in x.fragments) f.name], ['prm']);
    });
  });

  group('extractBodyDocuments', () {
    test('a body without a separator is one document', () {
      expect(extractBodyDocuments('a: 1\n'), ['a: 1\n']);
    });

    test('the parts after a `---` line, blank ones left out', () {
      expect(extractBodyDocuments('a: 1\n---\nb: 2\n---\n\n'), [
        'a: 1\n',
        'b: 2\n',
      ]);
    });

    test('a `---` inside a line does not split', () {
      expect(extractBodyDocuments('a: x --- y\n'), ['a: x --- y\n']);
    });
  });
}
