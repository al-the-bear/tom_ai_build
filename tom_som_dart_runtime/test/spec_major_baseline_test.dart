// The history reset at a major and the clarification merge
// (`majorBaseline`, `clarificationWorklist`, `checkClarifications`;
// `tom_specs_release_cycles.md` §RCY-MAJ, §RCY-DEF-MRG) over the
// history-reset tier's model and documents, built in memory by its case
// runner. The conformance tier `major_baseline_cases.json` replays the
// baseline case by case.
import 'dart:convert';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'major_baseline_case_runner.dart';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(jsonEncode(majorBaselineMeta())) as Map<String, dynamic>,
);

const _rule = '$sbpRules-1';
const _crit = '$_rule/examplesAndCriteria/FACRIT-CRIT-LST';

SpecDocument _reread(SpecDocument d, String root) => SpecDocument.fromYaml(
  SpecDocumentYaml.encode(
    document: d,
    tree: buildSomMetaTree(_model, rootType: root),
  ),
  buildSomMetaTree(_model, rootType: root),
);

void main() {
  const tests = [
    SpecImpactTestMapping('test/limit_test.dart', ['FACRIT-CRIT-2']),
    SpecImpactTestMapping('test/limit_warning_test.dart', ['FACRIT-CRIT-3']),
    SpecImpactTestMapping('test/limit_cents_test.dart', [
      '$_rule/examplesAndCriteria/FAEXM-EXAM-LST-1',
    ]),
  ];

  group('majorBaseline', () {
    test('the written document reads back as written, no change mark', () {
      final r = majorBaseline(
        _model,
        documents: {'sbp': majorBaselineBlueprint()},
        release: const SpecReleasePart(
          path: '',
          version: '2.0.0',
          kind: 'major',
          status: 'inWork',
        ),
        previous: const SpecReleasePart(
          path: '',
          version: '1.4.0',
          status: 'released',
          tag: 'v1.4.0',
        ),
        reachable: (_) => true,
        deliveryRecord: 'DLR',
        date: '2026-12-09',
      );
      final doc = r.written['sbp']!;
      expect(r.droppedCount, 2);
      expect(
        jsonEncode(_reread(doc, 'D00SolutionBlueprint').toJson()),
        jsonEncode(doc.toJson()),
      );
      expect(doc.changesPaths, isEmpty);
      expect(
        revisionEntriesOf(doc, sbpRevisions).single['id'],
        'RVENT-REVS-BASELINE-2',
      );
      // The clarifications are specification, not history: untouched.
      expect(doc.formField('$_crit-2/content', 'origin'), '1.0.1:CHI-ITEM-1');
    });

    test('the git check is asked once per revision', () {
      final asked = <String>[];
      majorBaseline(
        _model,
        documents: {
          'a': majorBaselineBlueprint(),
          'b': majorBaselineBlueprint(),
        },
        release: const SpecReleasePart(
          path: '',
          version: '3.0.0',
          kind: 'major',
          status: 'planned',
        ),
        previous: const SpecReleasePart(
          path: '',
          version: '2.9.0',
          status: 'released',
          tag: 'v2.9.0',
        ),
        reachable: (r) {
          asked.add(r);
          return true;
        },
        deliveryRecord: 'DLR',
        date: '2026-12-09',
      );
      expect(asked, ['c1', 'c2']);
    });
  });

  group('the clarification worklist', () {
    test('the items, the clarifications with their tests, the overlaps', () {
      final w = clarificationWorklist(
        {'sbp': majorBaselineBlueprint()},
        tests: tests,
        changeItem: 'CHI-ITEM-4',
      );
      expect(w.items, hasLength(1));
      final item = w.items.single;
      expect(item.sectionId, 'BRULE-RULE-LIMIT');
      expect(item.headline, 'The order limit');
      expect(item.mainText, {
        'statement': 'An order above the limit is refused.',
      });
      expect(
        [for (final c in item.clarifications) c.sectionId],
        ['FACRIT-CRIT-2', 'FACRIT-CRIT-3', 'FAEXM-EXAM-1'],
      );
      expect(
        [for (final c in item.clarifications) c.kind],
        ['criterion', 'criterion', 'example'],
      );
      expect(
        [for (final c in item.clarifications) c.tests],
        [
          ['test/limit_test.dart'],
          ['test/limit_warning_test.dart'],
          ['test/limit_cents_test.dart'],
        ],
      );
      expect(item.overlaps, [
        ['FACRIT-CRIT-2', 'FACRIT-CRIT-3'],
      ]);
      expect(w.toJson()['changeItem'], 'CHI-ITEM-4');
      expect(w.clarificationCount, 3);
    });

    test('the back-link index as a test mapping', () {
      final m = testMappingsOfBacklinks({
        'declarations': [
          {
            'package': 'shop_shared',
            'file': 'lib/limit.dart',
            'name': 'OrderLimit',
            'docSpec': [
              {'token': 'FACRIT-CRIT-2', 'description': 'the limit'},
            ],
            'tokens': ['FACRIT-CRIT-2', 'BRULE-RULE-LIMIT'],
          },
          {'package': 'x', 'file': 'y', 'name': 'Z', 'tokens': []},
        ],
      });
      expect(m.single.test, 'shop_shared/lib/limit.dart#OrderLimit');
      expect(m.single.sections, ['FACRIT-CRIT-2', 'BRULE-RULE-LIMIT']);
    });
  });

  group('the check after the merge', () {
    Map<String, Object?> worklist() =>
        jsonDecode(
              jsonEncode(
                clarificationWorklist({
                  'sbp': majorBaselineBlueprint(),
                }, tests: tests).toJson(),
              ),
            )
            as Map<String, Object?>;

    test('nothing merged: every clarification not folded', () {
      final c = checkClarifications(
        {'sbp': majorBaselineBlueprint()},
        worklist(),
        tests: tests,
      );
      expect(
        {for (final f in c.findings) f.code},
        {SpecClarificationFindingCode.clarificationNotFolded},
      );
      expect(c.findings, hasLength(3));
    });

    test('the merge: main text rewritten, two combined, one kept', () {
      final doc = majorBaselineBlueprint()
        ..setFormField(
          '$_rule/content',
          'statement',
          'An order above the limit is refused; an order of exactly the '
              'limit is accepted without a warning; the limit is compared '
              'to the cent.',
        );
      // FACRIT-CRIT-3 combined into FACRIT-CRIT-2, its test moved there.
      doc.removeListItem('$_crit-3');
      final merged = [
        tests[0],
        const SpecImpactTestMapping('test/limit_warning_test.dart', [
          'FACRIT-CRIT-2',
        ]),
        tests[2],
      ];
      final w = worklist();
      final example =
          (((w['items'] as List).single as Map)['clarifications'] as List)[2]
              as Map;
      example
        ..['decision'] = 'kept'
        ..['reason'] = 'the example is the boundary the main text names';
      final c = checkClarifications({'sbp': doc}, w, tests: merged);
      expect(c.findings, isEmpty);
      expect(
        [for (final (_, id, o) in c.outcomes) '$id ${o.name}'],
        ['FACRIT-CRIT-2 folded', 'FACRIT-CRIT-3 combined', 'FAEXM-EXAM-1 kept'],
      );
    });

    test('a test left unmapped, an origin lost, kept without a reason', () {
      final doc = majorBaselineBlueprint()
        ..setFormField('$_rule/content', 'statement', 'Rewritten.')
        ..setFormField('$_crit-2/content', 'origin', '');
      final w = worklist();
      final example =
          (((w['items'] as List).single as Map)['clarifications'] as List)[2]
              as Map;
      example['decision'] = 'kept';
      final c = checkClarifications(
        {'sbp': doc},
        w,
        tests: [
          tests[0],
          const SpecImpactTestMapping('test/limit_warning_test.dart', [
            'FACRIT-CRIT-9',
          ]),
        ],
      );
      expect(
        [for (final f in c.findings) '${f.code.name} ${f.sectionId}'],
        [
          'clarificationNotFolded FACRIT-CRIT-2',
          'clarificationTestUnmapped FACRIT-CRIT-3',
          'clarificationTestUnmapped FAEXM-EXAM-1',
          'clarificationNotFolded FAEXM-EXAM-1',
        ],
      );
    });
  });
}
