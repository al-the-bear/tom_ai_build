// The impact set of a release (RC-T4) and the impact walk's documents
// (`specImpactDocumentFiles`): over the Demo document of
// `test/fixtures/corpus/` (copies of the conformance corpus's) with a small
// area catalogue and the extracts the runtime's extractor makes of it; the
// conformance tiers `impact_set_cases.json` and `impact_walk_cases.json`
// replay the same functions case by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/corpus';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/model.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

final SpecDocument _demo = SpecDocument()
  ..loadJson(
    jsonDecode(File('$_dir/state.json').readAsStringSync())
        as Map<String, dynamic>,
  );

final CodeSpecsAreaCatalog _catalog = CodeSpecsAreaCatalog.fromJson({
  'areas': [
    {'code': 'CE-FM', 'part': 'form', 'canonicalId': 'Form'},
    {'code': 'CE-TX', 'part': 'text', 'canonicalId': 'Text'},
    {'code': 'CE-DB', 'part': 'dataAccess', 'canonicalId': 'DataAccess'},
    {'code': 'CE-ST', 'part': 'viewState', 'canonicalId': 'ViewState'},
  ],
});

List<SpecImpactRootWalk> _walk() => specImpactWalk(_model, {'Demo': _demo});

SpecImpactVerdicts _verdicts(String yaml) => SpecImpactVerdicts.read(yaml);

const _basic = '''
changeItems: [CHI-ITEM-1, CHI-ITEM-2]
verdicts:
  - path: DEMO
    verdict: unaffected
  - path: SIDE
    verdict: unaffected
  - path: DEMO/items
    verdict: affected
    changeItems: [CHI-ITEM-1]
    reason: The items gain a status.
  - path: DEMO/CARD-LST
    verdict: needed
    changeItems: [CHI-ITEM-1]
  - path: DEMO/CARD-LST-2
    verdict: unaffected
    changeItems: [CHI-ITEM-1]
  - path: DEMO/notes
    verdict: affected
    changeItems: [CHI-ITEM-2]
''';

List<String> _paths(Object? rows) => [
  for (final r in rows as List) (r as Map)['path'] as String,
];

void main() {
  group('specImpactDocumentFiles', () {
    test('a documents/ folder first; the phase layout only without one', () {
      expect(
        specImpactDocumentFiles([
          'documents/a.sbp.tomspecs.yaml',
          'documents/a.sbp.tomspecs.md',
          'documents/drafts/b.tomspecs.yaml',
          'phase2_solution_blueprint/a.sbp.tomspecs.yaml',
        ]),
        ['documents/a.sbp.tomspecs.yaml'],
      );
      expect(
        specImpactDocumentFiles([
          'documents/README.md',
          './phase3_x/b.rsp.tomspecs.yaml',
          'phase2_y/a.sbp.tomspecs.yaml',
          'phase2_y/01_Initial Version/a.sbp.tomspecs.yaml',
        ]),
        ['phase2_y/a.sbp.tomspecs.yaml', 'phase3_x/b.rsp.tomspecs.yaml'],
      );
    });
  });

  test('a walk reads back from its JSON', () {
    final walk = _walk();
    final back = [
      for (final w in walk)
        SpecImpactRootWalk.fromJson(
          jsonDecode(jsonEncode(w.toJson())) as Map<String, Object?>,
        ),
    ];
    expect(
      jsonEncode([for (final w in back) w.toJson()]),
      jsonEncode([for (final w in walk) w.toJson()]),
    );
  });

  group('impactSet', () {
    test('written and relied on, per subtree, per change item; before '
        'Phase 4 the areas from the routing alone', () {
      final set = impactSet(
        walk: _walk(),
        verdicts: _verdicts(_basic),
        catalog: _catalog,
        product: 'demo',
        version: '1.1.0',
      );
      expect(set.findings, isEmpty);
      final data = set.data!;
      expect(data['format'], 'impact-set');
      expect(_paths(data['written']), [
        'DEMO/items',
        'DEMO/items-1',
        'DEMO/items-2',
        'DEMO/notes',
      ]);
      // CARD-LST-2 overrides its list's verdict.
      expect(_paths(data['reliedOn']), ['DEMO/CARD-LST', 'DEMO/CARD-LST-1']);
      final first = (data['written'] as List).first as Map;
      expect(first['changeItems'], ['CHI-ITEM-1']);
      expect(first['routing'], 'feedsCode');
      final areas = [
        for (final a in data['areas'] as List)
          '${(a as Map)['area']} ${a['ir']}',
      ];
      expect(areas, [
        'CE-FM irspecs/CE-FM_form.ir.yaml',
        'CE-TX irspecs/CE-TX_text.ir.yaml',
        'CE-ST irspecs/CE-ST_view_state.ir.yaml',
      ]);
      expect(data['tests'], isEmpty);
      expect(data['code'], isEmpty);
      expect(data['notes'], hasLength(3));
      final byItem = data['byChangeItem'] as Map;
      expect((byItem['CHI-ITEM-2'] as Map)['written'], ['DEMO/notes']);
      expect((byItem['CHI-ITEM-2'] as Map)['areas'], ['CE-TX']);
    });

    test('with extracts, back-links and a test mapping', () {
      final extracts = CodeSpecsExtractor(
        model: _model,
        document: _demo,
        catalog: _catalog,
      ).extractAll();
      final set = impactSet(
        walk: _walk(),
        verdicts: _verdicts(_basic),
        catalog: _catalog,
        extracts: extracts,
        backlinks: {
          'format': 'codespecs-backlinks',
          'declarations': [
            {
              'locus': 'client',
              'package': 'demo_codespec_client',
              'name': 'DemoCardsView',
              'file': 'lib/src/view_state/demo_cards_view.dart',
              'line': 14,
              'tokens': ['CARD-ALPHA'],
            },
            {
              'locus': 'shared',
              'package': 'demo_codespec_shared',
              'name': 'Unrelated',
              'file': 'lib/src/x.dart',
              'line': 1,
              'tokens': ['NOPE'],
            },
          ],
        },
        tests: readImpactTestsMap('''
tests:
  - test: test/items_test.dart
    sections: [DEMO/items]
  - test: test/card_alpha_test.dart
    sections: [CARD-ALPHA]
  - test: test/meta_test.dart
    sections: [DEMO/META]
'''),
      );
      final data = set.data!;
      expect(data['notes'], isEmpty);
      expect(
        [for (final t in data['tests'] as List) (t as Map)['test']],
        ['test/items_test.dart', 'test/card_alpha_test.dart'],
      );
      final code = (data['code'] as List).single as Map;
      expect(code['name'], 'DemoCardsView');
      expect(code['reliedOn'], ['DEMO/CARD-LST-1']);
      expect(((data['byChangeItem'] as Map)['CHI-ITEM-1'] as Map)['code'], [
        'lib/src/view_state/demo_cards_view.dart:14',
      ]);
    });

    test('findings: a missing verdict, an unknown path, an invalid verdict, '
        'an unknown change item, a duplicate; nothing answered', () {
      final missing = impactSet(
        walk: _walk(),
        verdicts: _verdicts('''
changeItems: [CHI-ITEM-1]
verdicts:
  - path: DEMO/items
    verdict: affected
'''),
        catalog: _catalog,
      );
      expect(missing.data, isNull);
      expect(
        [for (final f in missing.findings) '${f.code.name} ${f.path}'],
        ['missingVerdict DEMO', 'missingVerdict SIDE'],
      );
      final wrong = impactSet(
        walk: _walk(),
        verdicts: _verdicts('''
changeItems: [CHI-ITEM-1]
verdicts:
  - path: DEMO
    verdict: unaffected
  - path: SIDE
    verdict: unaffected
  - path: DEMO/nowhere
    verdict: affected
  - path: DEMO/items
    verdict: changed
  - path: DEMO/notes
    verdict: needed
    changeItems: [CHI-ITEM-9]
  - path: DEMO
    verdict: affected
'''),
        catalog: _catalog,
      );
      expect(
        [for (final f in wrong.findings) f.code],
        [
          SpecImpactFindingCode.unknownPath,
          SpecImpactFindingCode.invalidVerdict,
          SpecImpactFindingCode.unknownChangeItem,
          SpecImpactFindingCode.duplicateVerdict,
        ],
      );
    });

    test('refusals: verdicts or a test mapping that do not read', () {
      expect(
        () => SpecImpactVerdicts.read('verdicts: 3'),
        throwsA(
          isA<SpecImpactSetRefusal>().having(
            (r) => r.code,
            'code',
            SpecImpactSetRefusalCode.verdictsInvalid,
          ),
        ),
      );
      expect(
        () => readImpactTestsMap('tests:\n  - test: x\n'),
        throwsA(
          isA<SpecImpactSetRefusal>().having(
            (r) => r.code,
            'code',
            SpecImpactSetRefusalCode.testsMapInvalid,
          ),
        ),
      );
    });

    test('evaluation.md is generated from the verdicts', () {
      final verdicts = _verdicts(_basic);
      final md = impactEvaluationMarkdown(
        verdicts,
        impactSet(walk: _walk(), verdicts: verdicts, catalog: _catalog),
        product: 'demo',
        version: '1.1.0',
      );
      expect(md, startsWith('# Impact Evaluation\n'));
      expect(md, contains('Release: demo 1.1.0\n'));
      expect(
        md,
        contains(
          '| `DEMO/items` | affected | CHI-ITEM-1 | The items gain a status. |',
        ),
      );
      expect(md, contains('### CHI-ITEM-2\n\n- Written: 1 section(s)\n'));
    });
  });
}
