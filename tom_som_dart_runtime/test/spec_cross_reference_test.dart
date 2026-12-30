/// The document-set check `crossReferenceDangling`: a reference field whose
/// registry a document's own roots do not reach is resolved against the whole
/// set, so a value that passes in its own document and dangles once carried
/// into the Blueprint is reported where it stands (Tom UAM's finding F11,
/// tom_specs uamdep100_34_alßi-dep-32-change). On the links model of the
/// conformance corpus: the Detail document's requirements name screens of the
/// Screens document's registry, which the Detail root does not reach.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _corpus = '../tom_som_conformance/corpus';

void main() {
  late SpecModel model;
  late List<dynamic> documents;
  setUpAll(() {
    model = SpecModel.fromJson(
      jsonDecode(File('$_corpus/links.meta.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final cases =
        (jsonDecode(File('$_corpus/document_set_cases.json').readAsStringSync())
                as Map)['reports']
            as List;
    documents =
        (cases.firstWhere(
                  (c) =>
                      c['name'] ==
                      'a subset reference field naming one more screen in '
                          'the Phase 3 document',
                )
                as Map)['documents']
            as List;
  });

  Map<String, SpecDocument> docs() => {
    for (final e in documents)
      (e as List)[0] as String: SpecDocument()..loadJson(e[1] as Map),
  };

  List<String> dangling(Map<String, SpecDocument> d) => [
    for (final f in syncReport(SpecDocumentSet(model, d)).findings)
      if (f.code == SpecSyncCode.crossReferenceDangling)
        '${f.blueprint.document} ${f.blueprint.field} ${f.blueprint.value}',
  ];

  test('SXR-1: a screen no document of the set declares is reported in the '
      'Phase 3 document; one the Screens document declares is not', () {
    expect(dangling(docs()), ['detail relatedScreens SCRN-HOME']);
  });

  test(
    'SXR-2: declared in another document of the set, the value resolves',
    () {
      final d = docs();
      final screens = d['screens']!;
      screens.addListItem('SCR/SCRN-ITEM-LST', sectionId: 'SCRN-HOME');
      expect(dangling(d), isEmpty);
    },
  );

  test('SXR-3: the Phase 3 document checks its own registries itself: the '
      'instance tier skips the field there, the set check does not', () {
    final d = docs();
    expect(
      validateDocument(
        model,
        d['detail']!,
      ).where((e) => e.code == SpecValidationCode.danglingReference),
      isEmpty,
      reason: 'the Detail root does not reach the screen registry',
    );
    expect(dangling(d), hasLength(1));
  });

  test('SXR-4: a place a pair gives the Phase 3 document alone (detailOnly) '
      'is the document\'s own and is not resolved against the set', () {
    final d = docs();
    // The Screens document's acceptance criteria are detail-only in the
    // Acceptance pair; a dangling reference there is its own business.
    d['screens']!.setFormField(
      'SCR/acceptance/criteria/CRIT-ITEM-LST-1/content',
      'relatedRequirements',
      'REQ-NOWHERE',
    );
    expect(dangling(d), ['detail relatedScreens SCRN-HOME']);
    // The same id in a place of the pair's shared part is resolved.
    d['screens']!.setFormField(
      'SCR/SCRN-ITEM-LST-1/content',
      'relatedRequirements',
      'REQ-NOWHERE',
    );
    expect(dangling(d), [
      'detail relatedScreens SCRN-HOME',
      'screens relatedRequirements REQ-NOWHERE',
    ]);
  });
}
