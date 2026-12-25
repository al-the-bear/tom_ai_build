/// `tomspecs :spec-derivation-check`, `:spec-suite-check`, `:spec-regression`
/// and `:spec-red-green` (`lib/src/spec_release_cli.dart`). The checks run over a
/// release folder of tom_uam 1.1.0: a Blueprint whose operation has two facet
/// criteria (the second a clarification of `CHI-ITEM-1`) and an example, a
/// requirement with an acceptance criterion (a clarification of
/// `CHI-ITEM-3`), a release document with three defect items (one F4), a
/// back-link index and a testkit baseline. The red-green run works on a
/// temporary git repository of small Dart scripts: the base tag `v1.0.0`
/// holds a wrong limit, the commit after it the fix.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _prmRoot = 'D14ProductReleaseManagement';
const _rel = 'PRM/release/content';
const _items = 'PRM/CHI-ITEM-LST';
const _ops =
    'SBP/informationAndDataModel/serverOperationRegistry/SVOPE-OPER-LST';
const _fpe =
    'SBP/deliveryTransitionAndRollout/systemStagePlan/featurePrioritization/'
    'featurePriorityRegister/FPE-ITEM-LST';
const _fre =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

String _yaml(SpecDocument doc, String root) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree(root),
  modelVersion: somSpecModel.modelVersionString,
);

SpecDocument _blueprint() {
  final d = SpecDocument()
    ..addListItem(_ops, sectionId: 'SVOPE-OPER-PLACE')
    ..setFormField('$_ops-1/content', 'operationName', 'placeOrder');
  const crit = '$_ops-1/examplesAndCriteria/FACRIT-CRIT-LST';
  const exam = '$_ops-1/examplesAndCriteria/FAEXM-EXAM-LST';
  d
    ..addListItem(crit, sectionId: 'FACRIT-CRIT-1')
    ..setFormField('$crit-1/content', 'then', 'the order is stored')
    ..addListItem(crit, sectionId: 'FACRIT-CRIT-2')
    ..setFormField('$crit-2/content', 'then', 'exactly the limit is accepted')
    ..setFormField('$crit-2/content', 'origin', '1.1.0:CHI-ITEM-1')
    ..addListItem(exam, sectionId: 'FAEXM-EXAM-1')
    ..setFormField('$exam-1/content', 'expectedOutcome', 'refused')
    ..addListItem(_fpe, sectionId: 'FPE-ITEM-1')
    ..setHeadline('$_fpe-1', 'Order capture');
  return d;
}

/// The real model's place of the acceptance criteria of a requirement.
String _aceList() {
  final refl = SpecReflection(somSpecModel);
  final p = specSectionPositions(refl, _sbpRoot).firstWhere(
    (x) => x.path.startsWith('$_fre-*/') && x.path.endsWith('/ACE-CRIT-LST'),
  );
  return p.path.replaceFirst('$_fre-*', '$_fre-1');
}

SpecDocument _prm() {
  final prm = SpecDocumentYaml.decode(
    File('$_corpus/release/release.prm.tomspecs.yaml').readAsStringSync(),
    _tree(_prmRoot),
  ).document;
  prm
    ..setFormField(_rel, 'version', '1.1.0')
    ..setFormField(_rel, 'status', 'inWork')
    ..removeValuesUnder(_items);
  final tree = _tree(_prmRoot);
  final defect = tree.root
      .childByMember('changeSet')!
      .elementNode!
      .childByMember('defectDetail')!;
  final gaps = defect.childByMember('sameGapElsewhere')!;
  for (final (n, title) in [
    (1, 'Orders of exactly the limit'),
    (2, 'Time zones untested'),
    (3, 'The tenant time zone'),
  ]) {
    prm
      ..addListItem(_items, sectionId: 'CHI-ITEM-$n')
      ..setHeadline('$_items-$n', title)
      ..setFormField('$_items-$n/content', 'category', 'fDefect')
      ..setFormField('$_items-$n/content', 'status', 'realized');
  }
  final d2 = '$_items-2/${defect.segment}';
  prm
    ..setFormField(
      '$d2/${defect.childByMember('content')?.segment ?? 'content'}',
      'rootCause',
      'f4TestTypeMissing',
    )
    ..addListItem('$d2/${gaps.segment}', sectionId: 'GAPCLO-GAPS-1')
    ..setFormField(
      '$d2/${gaps.segment}-1/content',
      'place',
      'SBP/informationAndDataModel',
    )
    ..setFormField('$d2/${gaps.segment}-1/content', 'closedBy', 'CHI-ITEM-1')
    ..addListItem('$d2/${gaps.segment}', sectionId: 'GAPCLO-GAPS-2')
    ..setFormField(
      '$d2/${gaps.segment}-2/content',
      'place',
      'SBP/experienceAndInterfaceDesign',
    );
  return prm;
}

Map<String, Object?> _decl(String file, String name, List<String> tokens) => {
  'package': 'tom_uam',
  'file': file,
  'name': name,
  'docSpec': [
    for (final t in tokens) {'token': t, 'description': t},
  ],
  'tokens': tokens,
};

void main() {
  late Directory tmp;
  late String release, backlinks, baseline;

  void write(String file, String text) {
    File(file)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  void writeBacklinks(List<Map<String, Object?>> declarations) => write(
    backlinks,
    jsonEncode({
      'format': 'codespecs-backlinks',
      'formatVersion': 1,
      'declarations': declarations,
    }),
  );

  Future<(int, Map, String)> run(
    Future<int> Function(List<String>, {StringSink? out, StringSink? err}) c,
    List<String> args,
  ) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await c([...args, '--json'], out: o, err: e);
    return (
      code,
      '$o'.trim().isEmpty ? <String, Object?>{} : jsonDecode('$o') as Map,
      '$e',
    );
  }

  List<String> codes(Map j) => [
    for (final f in (j['findings'] as List).cast<Map>()) '${f['code']}',
  ];

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_defect_tools_');
    release = p.join(tmp.path, 'releases', '1.1.0');
    final sbp = _blueprint();
    final ace = _aceList();
    final fre = ace.substring(0, ace.indexOf('/', _fre.length + 1));
    sbp
      ..addListItem(_fre, sectionId: 'FRE-REQU-ORDER')
      ..setHeadline(fre, 'Order capture')
      ..addListItem(ace, sectionId: 'ACE-CRIT-1')
      ..setFormField('$ace-1/content', 'then', 'stored in the tenant zone')
      ..setFormField('$ace-1/content', 'origin', '1.1.0:CHI-ITEM-3');
    write(
      p.join(release, 'tom_uam.prm.tomspecs.yaml'),
      _yaml(_prm(), _prmRoot),
    );
    write(
      p.join(release, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
      _yaml(sbp, _sbpRoot),
    );
    backlinks = p.join(tmp.path, 'backlinks.json');
    writeBacklinks([
      _decl('test/order_test.dart', 'storesTheOrder', ['FACRIT-CRIT-1']),
      _decl('test/limit_test.dart', 'acceptsTheLimit', ['FACRIT-CRIT-2']),
      _decl('test/refuse_test.dart', 'refusesAbove', ['FAEXM-EXAM-1']),
      _decl('test/zone_test.dart', 'storesInTheZone', ['ACE-CRIT-1']),
    ]);
    baseline = p.join(tmp.path, 'testlog', 'baseline_1209_1200.csv');
    write(
      baseline,
      'ID,Groups,Description,Baseline [12-09 12:00],[12-09 13:00]\n'
      ',limits,acceptsTheLimit,OK/OK,OK/OK\n'
      ',zones,storesInTheZone,OK/OK,OK/OK\n'
      ',orders,storesTheOrder,OK/OK,OK/OK\n',
    );
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group(':spec-derivation-check', () {
    test('clean: every criterion and example mapped; the F4 item reports '
        'its areas', () async {
      final (code, j, err) = await run(runSpecDerivationCheck, [
        '--release',
        release,
        '--backlinks',
        backlinks,
        '--out',
        p.join(tmp.path, 'derivation.md'),
        '--result',
        p.join(tmp.path, 'derivation.json'),
      ]);
      expect(codes(j), ['clarificationWithoutRegressionTest'], reason: err);
      expect(code, 1);
      expect(j['clarifications'], ['FACRIT-CRIT-2', 'ACE-CRIT-1']);
      final f4 = (j['f4'] as List).single as Map;
      expect(f4['item'], 'CHI-ITEM-2');
      expect(
        [for (final c in (f4['covered'] as List).cast<Map>()) c['place']],
        ['SBP/informationAndDataModel'],
      );
      expect(
        [for (final c in (f4['uncovered'] as List).cast<Map>()) c['place']],
        ['SBP/experienceAndInterfaceDesign'],
      );
      expect(
        File(p.join(tmp.path, 'derivation.md')).readAsStringSync(),
        contains('## F4 items'),
      );
      expect(File(p.join(tmp.path, 'derivation.json')).existsSync(), isTrue);
    });

    test('every finding', () async {
      writeBacklinks([
        _decl('test/limit_test.dart', 'acceptsTheLimit', ['FACRIT-CRIT-2']),
        _decl('test/gone_test.dart', 'gone', ['FACRIT-CRIT-9']),
        _decl('test/feature_test.dart', 'feature', ['FPE-ITEM-1']),
      ]);
      final (code, j, _) = await run(runSpecDerivationCheck, [
        '--release',
        release,
        '--backlinks',
        backlinks,
      ]);
      expect(code, 1);
      expect(codes(j).toSet(), {
        'criterionWithoutTest',
        'mappedIdMissing',
        'itemKindWithoutFacet',
        'clarificationWithoutRegressionTest',
      });
      final byCode = {
        for (final f in (j['findings'] as List).cast<Map>())
          '${f['code']} ${f['sectionId'] ?? f['item']}': f,
      };
      expect(
        byCode.keys,
        containsAll([
          'criterionWithoutTest FACRIT-CRIT-1',
          'criterionWithoutTest FAEXM-EXAM-1',
          'criterionWithoutTest ACE-CRIT-1',
          'mappedIdMissing FACRIT-CRIT-9',
          'itemKindWithoutFacet FPE-ITEM-1',
          'clarificationWithoutRegressionTest CHI-ITEM-2',
          'clarificationWithoutRegressionTest CHI-ITEM-3',
        ]),
      );
    });

    test('a test of the test mapping without a section', () async {
      final map = p.join(tmp.path, 'tests_map.yaml');
      write(
        map,
        'tests:\n'
        '  - test: tom_uam/test/guide_test.dart#the guide example\n'
        '    sections: []\n',
      );
      final (code, j, _) = await run(runSpecDerivationCheck, [
        '--files',
        p.join(release, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
        '--backlinks',
        backlinks,
        '--tests-map',
        map,
      ]);
      expect(code, 1);
      expect(codes(j), ['testWithoutSection']);
    });

    test('a short-path release: the test mapping and back-links S2 writes '
        'pass the check (GS-DERIV-1)', () async {
      // The release's defect items each with their clarification: CHI-ITEM-2
      // (an F4 item whose clarification lives elsewhere) is not in it.
      final prm = _prm()..removeListItem('$_items-2');
      write(p.join(release, 'tom_uam.prm.tomspecs.yaml'), _yaml(prm, _prmRoot));
      final map = p.join(release, 'quality', 'tests_map.yaml');
      write(
        map,
        'tests:\n'
        '  - test: tom_uam/test/order_test.dart#stores the order\n'
        '    sections: [FACRIT-CRIT-1]\n'
        '  - test: tom_uam/test/limit_test.dart#accepts the limit\n'
        '    sections: [FACRIT-CRIT-2]\n'
        '  - test: tom_uam/test/refuse_test.dart#refuses above\n'
        '    sections: [FAEXM-EXAM-1]\n'
        '  - test: tom_uam/test/zone_test.dart#stores in the zone\n'
        '    sections: [ACE-CRIT-1]\n',
      );
      // A release whose code has no CodeSpecs back-links: the empty index.
      final index = p.join(release, 'impact', 'backlinks.json');
      write(index, '{}');
      final (code, j, err) = await run(runSpecDerivationCheck, [
        '--release',
        release,
        '--backlinks',
        index,
        '--tests-map',
        map,
      ]);
      expect(j['findings'], isEmpty, reason: err);
      expect(code, 0);
    });

    test('--files without a release document: no item checks', () async {
      final (code, j, _) = await run(runSpecDerivationCheck, [
        '--files',
        p.join(release, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
        '--backlinks',
        backlinks,
      ]);
      expect(code, 0);
      expect(j['findings'], isEmpty);
    });
  });

  group(':spec-suite-check', () {
    test('clean, a missing test, a failing one, a clarification without a '
        'test', () async {
      var (code, j, err) = await run(runSpecSuiteCheck, [
        '--release',
        release,
        '--backlinks',
        backlinks,
        '--suite',
        baseline,
      ]);
      expect(code, 0, reason: err);
      expect(j['findings'], isEmpty);

      write(
        baseline,
        'ID,Groups,Description,Baseline [12-09 12:00],[12-09 13:00]\n'
        ',limits,acceptsTheLimit,OK/OK,X/OK\n',
      );
      writeBacklinks([
        _decl('test/limit_test.dart', 'acceptsTheLimit', ['FACRIT-CRIT-2']),
        _decl('test/zone_test.dart', 'storesInTheZone', ['ACE-CRIT-1']),
      ]);
      (code, j, err) = await run(runSpecSuiteCheck, [
        '--release',
        release,
        '--backlinks',
        backlinks,
        '--suite',
        tmp.path, // a project folder: its newest testlog/baseline_*.csv
      ]);
      expect(code, 1);
      expect(codes(j), [
        'clarificationTestFailing',
        'clarificationTestMissing',
      ]);

      writeBacklinks([
        _decl('test/limit_test.dart', 'acceptsTheLimit', ['FACRIT-CRIT-2']),
      ]);
      (code, j, err) = await run(runSpecSuiteCheck, [
        '--release',
        release,
        '--backlinks',
        backlinks,
        '--suite',
        baseline,
      ]);
      expect(codes(j), contains('clarificationWithoutTest'));
    });

    test('a test named <ID>: …, whose id testkit moved into the ID column, '
        'is found; an empty back-link index is no index', () async {
      final map = p.join(tmp.path, 'tests_map.yaml');
      write(
        map,
        'tests:\n'
        '  - test: "RQTSC-TEST-1: stores in the zone"\n'
        '    sections: [ACE-CRIT-1]\n'
        '  - test: "zones RQTSC-TEST-2: refuses outside the zone"\n'
        '    sections: [ACE-CRIT-1]\n',
      );
      write(
        baseline,
        'ID,Groups,Description,Baseline [12-09 12:00],[12-09 13:00]\n'
        'RQTSC-TEST-1,zones,stores in the zone,OK/OK,OK/OK\n'
        'RQTSC-TEST-2,zones,refuses outside the zone,OK/OK,OK/OK\n',
      );
      for (final empty in ['', '{}']) {
        write(backlinks, empty);
        final (code, j, err) = await run(runSpecSuiteCheck, [
          '--release',
          release,
          '--backlinks',
          backlinks,
          '--tests-map',
          map,
          '--suite',
          baseline,
        ]);
        expect(code, isNot(2), reason: err);
        final missing = [
          for (final f in (j['findings'] as List).cast<Map>())
            if (f['code'] == 'clarificationTestMissing') f['test'],
        ];
        expect(missing, isEmpty, reason: 'index "$empty"');
        expect(j['suiteTests'], greaterThanOrEqualTo(2));
      }
    });

    test(
      'a dart test --reporter json run stands in for a testkit baseline',
      () async {
        final run_ = p.join(tmp.path, 'run.json');
        String e(Map<String, Object?> m) => jsonEncode(m);
        write(
          run_,
          [
            e({'type': 'start', 'protocolVersion': '0.1.1'}),
            e({
              'type': 'group',
              'group': {'id': 1, 'name': '', 'parentID': null},
            }),
            e({
              'type': 'group',
              'group': {'id': 2, 'name': 'orders', 'parentID': 1},
            }),
            e({
              'type': 'testStart',
              'test': {
                'id': 3,
                'name': 'loading test/x_test.dart',
                'groupIDs': <int>[],
              },
            }),
            e({
              'type': 'testDone',
              'testID': 3,
              'result': 'success',
              'skipped': false,
              'hidden': true,
            }),
            for (final (id, name, group, result, skipped) in [
              (4, 'orders storesTheOrder', 2, 'success', false),
              (5, 'acceptsTheLimit', 1, 'failure', false),
              (6, 'storesInTheZone', 1, 'success', true),
            ]) ...[
              e({
                'type': 'testStart',
                'test': {
                  'id': id,
                  'name': name,
                  'groupIDs': [1, if (group == 2) 2],
                },
              }),
              e({
                'type': 'testDone',
                'testID': id,
                'result': result,
                'skipped': skipped,
                'hidden': false,
              }),
            ],
            e({'type': 'done', 'success': false}),
          ].join('\n'),
        );
        final (code, j, err) = await run(runSpecSuiteCheck, [
          '--release',
          release,
          '--backlinks',
          backlinks,
          '--suite',
          run_,
        ]);
        expect(code, 1, reason: err);
        final byTest = {
          for (final f in (j['findings'] as List).cast<Map>())
            '${f['test']}': '${f['code']} ${f['result'] ?? ''}'.trim(),
        };
        // storesTheOrder passed (found below its group); the limit test failed,
        // the zone test was skipped; the refusal test is not in the run.
        expect(byTest.keys.where((t) => t.contains('storesTheOrder')), isEmpty);
        expect(
          byTest['tom_uam/test/limit_test.dart#acceptsTheLimit'],
          'clarificationTestFailing X',
        );
        expect(
          byTest['tom_uam/test/zone_test.dart#storesInTheZone'],
          'clarificationTestFailing --',
        );
      },
    );

    test('a removed clarification takes its test with it when its change '
        'item says so', () async {
      writeBacklinks([
        _decl('test/limit_test.dart', 'acceptsTheLimit', ['FACRIT-CRIT-2']),
        _decl('test/zone_test.dart', 'storesInTheZone', ['ACE-CRIT-1']),
        _decl('test/old_test.dart', 'old', ['FACRIT-CRIT-7']),
      ]);
      var (code, j, _) = await run(runSpecSuiteCheck, [
        '--release',
        release,
        '--backlinks',
        backlinks,
        '--suite',
        baseline,
      ]);
      expect(codes(j), ['clarificationTestMissing']);

      final prm = SpecDocumentYaml.decode(
        File(p.join(release, 'tom_uam.prm.tomspecs.yaml')).readAsStringSync(),
        _tree(_prmRoot),
      ).document;
      final defect = _tree(_prmRoot).root
          .childByMember('changeSet')!
          .elementNode!
          .childByMember('defectDetail')!;
      prm.setFormField(
        '$_items-1/${defect.segment}/${defect.childByMember('content')?.segment ?? 'content'}',
        'clarifications',
        'FACRIT-CRIT-7',
      );
      write(p.join(release, 'tom_uam.prm.tomspecs.yaml'), _yaml(prm, _prmRoot));
      (code, j, _) = await run(runSpecSuiteCheck, [
        '--release',
        release,
        '--backlinks',
        backlinks,
        '--suite',
        baseline,
      ]);
      expect(code, 0);
      expect(j['excused'], ['FACRIT-CRIT-7 tom_uam/test/old_test.dart#old']);
    });
  });

  group(':spec-regression', () {
    late String pkg, base;

    void runCsv(String rows) => write(
      p.join(pkg, 'testlog', 'baseline_1224_1400.csv'),
      'ID,Groups,Description,Baseline [12-24 14:00]\n$rows',
    );

    setUp(() {
      pkg = p.join(tmp.path, 'code', 'tom_uam');
      base = p.join(tmp.path, 'releases', '1.0.0');
      Directory(base).createSync(recursive: true);
    });

    test('the initial development: no baseline, every test passes, the run '
        'frozen into the release folder', () async {
      runCsv(
        ',limits,accepts the limit,OK\n'
        ',zones,stores in UTC,OK\n'
        'RQ-1,orders,stores the order,OK\n',
      );
      final (code, j, err) = await run(runSpecRegression, [
        '--run',
        pkg,
        '--final',
        '--freeze',
        base,
      ]);
      expect(j['findings'], isEmpty, reason: err);
      expect(code, 0);
      expect((j['counts'] as Map)['newTest'], 3);
      expect(
        File(p.join(base, 'quality', 'baseline', 'tom_uam.csv')).existsSync(),
        isTrue,
      );
      expect(j['frozen'], p.join(base, kFrozenBaselineFolder));
    });

    test("a short-path release against the base's frozen baseline "
        '(GS-REG-1): a planned inversion, a green guard and new tests are no '
        'regressions', () async {
      write(
        p.join(base, 'quality', 'baseline', 'tom_uam.csv'),
        'ID,Groups,Description,Baseline [12-23 07:00]\n'
        ',limits,accepts the limit,OK\n'
        ',zones,stores in UTC,OK\n'
        'RQ-1,orders,stores the order,OK\n',
      );
      write(
        p.join(release, 'quality', 'inverted.yaml'),
        'inverted:\n'
        '  - test: zones stores in UTC\n'
        '    archived: zones no longer stores in UTC\n'
        '    changeItems: [CHI-ITEM-3]\n',
      );
      runCsv(
        ',limits,accepts the limit,OK\n'
        ',zones,no longer stores in UTC,OK\n'
        ',zones,stores in the tenant zone,OK\n'
        ',limits,accepts an end of exactly 24:00,OK\n'
        'RQ-1,orders,stores the order,OK\n',
      );
      final (code, j, err) = await run(runSpecRegression, [
        '--baseline',
        base,
        '--run',
        pkg,
        '--release',
        release,
        '--final',
        '--freeze',
        release,
      ]);
      expect(j['findings'], isEmpty, reason: err);
      expect(code, 0);
      final counts = j['counts'] as Map;
      expect(counts['regression'], 0);
      expect(counts['plannedInversion'], 1);
      expect(counts['newTest'], 2);
      expect(counts['unchanged'], 2);
      expect(
        File(p.join(release, 'quality', 'baseline', 'tom_uam.csv'))
            .existsSync(),
        isTrue,
      );
    });

    test('pass to fail, a test gone, a marker left, a new test failing: '
        'findings, and nothing frozen', () async {
      write(
        p.join(base, 'quality', 'baseline', 'tom_uam.csv'),
        'ID,Groups,Description,Baseline [12-23 07:00]\n'
        ',limits,accepts the limit,OK\n'
        ',zones,stores in UTC,OK\n'
        ',orders,stores the order,OK\n'
        ',orders,known gap,X\n',
      );
      runCsv(
        ',limits,accepts the limit,X\n'
        ',zones,stores in UTC (FAIL CHI-ITEM-3),X\n'
        ',orders,known gap,X\n'
        ',orders,refuses after midnight,X\n',
      );
      final (code, j, _) = await run(runSpecRegression, [
        '--baseline',
        base,
        '--run',
        pkg,
        '--final',
        '--freeze',
        release,
      ]);
      expect(code, 1);
      expect(codes(j).toSet(), {
        'regression',
        'expectedToFailLeft',
        'newTestFailing',
      });
      expect(
        [
          for (final f in (j['findings'] as List).cast<Map>())
            if (f['code'] == 'regression') f['test'],
        ],
        ['limits accepts the limit', 'orders stores the order'],
      );
      expect((j['counts'] as Map)['stillFailing'], 1);
      expect(j['frozen'], isNull);
      expect(
        Directory(p.join(release, 'quality', 'baseline')).existsSync(),
        isFalse,
      );
    });

    test('an inverted test that is missing or fails', () async {
      write(
        p.join(base, 'quality', 'baseline', 'tom_uam.csv'),
        'ID,Groups,Description,Baseline [12-23 07:00]\n'
        ',zones,stores in UTC,OK\n'
        ',zones,stores local time,OK\n',
      );
      final inv = p.join(tmp.path, 'inverted.yaml');
      write(
        inv,
        'inverted:\n'
        '  - test: stores in UTC\n'
        '    archived: no longer stores in UTC\n'
        '    changeItems: [CHI-ITEM-3]\n'
        '  - test: stores local time\n'
        '    archived: no longer stores local time\n',
      );
      runCsv(',zones,no longer stores in UTC,X\n');
      final (code, j, _) = await run(runSpecRegression, [
        '--baseline',
        base,
        '--run',
        pkg,
        '--inverted',
        inv,
      ]);
      expect(code, 1);
      expect(codes(j).toSet(), {
        'inversionFailing',
        'inversionMissing',
        'inversionWithoutChangeItem',
      });
    });
  });

  group(':spec-red-green', () {
    late String code;
    final dart = Platform.resolvedExecutable;

    String git(List<String> args) {
      final r = Process.runSync('git', args, workingDirectory: code);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      return '${r.stdout}'.trim();
    }

    setUp(() {
      code = p.join(tmp.path, 'code');
      Directory(code).createSync();
      git(['init', '-q', '-b', 'main']);
      git(['config', 'user.email', 'test@example.com']);
      git(['config', 'user.name', 'Test']);
      write(
        p.join(code, 'lib', 'calc.dart'),
        'bool accepts(int x) => x < 100;\n',
      );
      write(
        p.join(code, 'test', 'limit_test.dart'),
        "import 'dart:io';\nimport '../lib/calc.dart';\n"
        'void main() => exit(accepts(100) ? 0 : 1);\n',
      );
      write(
        p.join(code, 'test', 'added_test.dart'),
        "import 'dart:io';\nimport '../lib/calc.dart';\n"
        'void main() => exit(limit() == 100 ? 0 : 1);\n',
      );
      write(
        p.join(code, 'test', 'flaky_test.dart'),
        "import 'dart:io';\n"
        'void main() {\n'
        "  final f = File('flaky.marker');\n"
        '  if (f.existsSync()) { f.deleteSync(); exit(0); }\n'
        "  f.writeAsStringSync('x'); exit(1);\n"
        '}\n',
      );
      write(p.join(code, '.gitignore'), 'flaky.marker\n');
      git(['add', '-A']);
      git(['commit', '-q', '-m', 'base']);
      git(['tag', 'v1.0.0']);
      write(
        p.join(code, 'lib', 'calc.dart'),
        'bool accepts(int x) => x <= 100;\nint limit() => 100;\n',
      );
      git(['add', '-A']);
      git(['commit', '-q', '-m', 'the fix']);
    });

    List<String> args(String test, {String base = 'v1.0.0', String? rel}) => [
      '--release',
      release,
      '--item',
      'CHI-ITEM-1',
      '--repo',
      code,
      '--base-ref',
      base,
      if (rel != null) ...['--release-ref', rel],
      '--runner',
      'command',
      '--test-command',
      '"$dart" {tests}',
      '--tests',
      test,
    ];

    test('red-green: the evidence written and named in the release '
        'document; the worktree removed', () async {
      final (c, j, err) = await run(
        runSpecRedGreen,
        args('test/limit_test.dart'),
      );
      expect(c, 0, reason: err);
      expect(j['verdict'], 'red-green');
      final sides = j['sides'] as Map;
      expect((sides['base'] as Map)['runs'], hasLength(3));
      expect((sides['base'] as Map)['result'], 'fail');
      expect((sides['release'] as Map)['result'], 'pass');
      expect(
        File(p.join(release, 'evidence', 'CHI-ITEM-1', 'red_green.yaml'))
            .existsSync(),
        isTrue,
      );
      expect(
        File(p.join(release, 'evidence', 'CHI-ITEM-1', 'red_green.md'))
            .readAsStringSync(),
        contains('red-green'),
      );
      final rel = SpecRelease.read(
        SpecDocumentSet(somSpecModel, {
          'prm': SpecDocumentYaml.decode(
            File(p.join(release, 'tom_uam.prm.tomspecs.yaml'))
                .readAsStringSync(),
            _tree(_prmRoot),
          ).document,
        }),
      )!;
      final evidence = rel.changeItems.first.defect!.evidence;
      expect(
        [for (final e in evidence) '${e.side} ${e.result} ${e.record}'],
        [
          'base fail evidence/CHI-ITEM-1/red_green.yaml',
          'release pass evidence/CHI-ITEM-1/red_green.yaml',
        ],
      );
      expect(git(['worktree', 'list']).split('\n'), hasLength(1));
      expect(
        Directory(tmp.path).listSync().map((e) => p.basename(e.path)),
        isNot(contains(contains('redgreen'))),
      );

      // Again: the entries are replaced, not added twice.
      expect((await run(runSpecRedGreen, args('test/limit_test.dart'))).$1, 0);
      final again = SpecRelease.read(
        SpecDocumentSet(somSpecModel, {
          'prm': SpecDocumentYaml.decode(
            File(p.join(release, 'tom_uam.prm.tomspecs.yaml'))
                .readAsStringSync(),
            _tree(_prmRoot),
          ).document,
        }),
      )!;
      expect(again.changeItems.first.defect!.evidence, hasLength(2));
    });

    test('notReproduced: the base passes', () async {
      final (c, j, _) = await run(
        runSpecRedGreen,
        args('test/limit_test.dart', base: 'HEAD'),
      );
      expect(c, 1);
      expect(j['verdict'], 'notReproduced');
    });

    test('stillRed: fails on the release', () async {
      final (c, j, _) = await run(
        runSpecRedGreen,
        args('test/limit_test.dart', rel: 'v1.0.0'),
      );
      expect(c, 1);
      expect(j['verdict'], 'stillRed');
      expect(git(['worktree', 'list']).split('\n'), hasLength(1));
    });

    test(
      'redByCompileFailure: the test does not compile on the base',
      () async {
        final (c, j, _) = await run(
          runSpecRedGreen,
          args('test/added_test.dart'),
        );
        expect(c, 1);
        expect(j['verdict'], 'redByCompileFailure');
        expect(j['needsReviewerConfirmation'], isTrue);
      },
    );

    test(
      'unstable: results that differ between runs are no evidence',
      () async {
        final (c, j, _) = await run(
          runSpecRedGreen,
          args('test/flaky_test.dart'),
        );
        expect(c, 1);
        expect(j['verdict'], 'unstable');
        final prm = File(p.join(release, 'tom_uam.prm.tomspecs.yaml'))
            .readAsStringSync();
        expect(prm, isNot(contains('red_green.yaml')));
      },
    );

    test('--repeat, --dry-run and the tests of the clarifications', () async {
      write(
        backlinks,
        jsonEncode({
          'format': 'codespecs-backlinks',
          'declarations': [
            _decl('test/limit_test.dart', 'acceptsTheLimit', ['FACRIT-CRIT-2']),
          ],
        }),
      );
      final a = args('test/limit_test.dart')
        ..removeRange(
          args('test/limit_test.dart').indexOf('--tests'),
          args('test/limit_test.dart').length,
        );
      final (c, j, err) = await run(runSpecRedGreen, [
        ...a,
        '--backlinks',
        backlinks,
        '--repeat',
        '2',
        '--dry-run',
      ]);
      expect(c, 0, reason: err);
      expect(j['tests'], ['test/limit_test.dart']);
      expect(j['testsFrom'], 'clarifications');
      expect(git(['worktree', 'list']).split('\n'), hasLength(1));
      final (c2, j2, _) = await run(runSpecRedGreen, [
        ...a,
        '--backlinks',
        backlinks,
        '--repeat',
        '2',
      ]);
      expect(c2, 0);
      expect(((j2['sides'] as Map)['base'] as Map)['runs'], hasLength(2));
    });
  });
}
