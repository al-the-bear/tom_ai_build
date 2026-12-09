/// `tomspecs :spec-release-view`, `:spec-release-notes` and `:spec-trace`
/// (`lib/src/spec_release_cli.dart`). The fixture is tom_uam's minor 1.1.0,
/// in work: a release document with two change items (a feature linking
/// `FPE-ITEM-1`, a defect), the Blueprint with three features (the third
/// deferred) and an operation whose heading names the defect, the
/// requirements specification naming the feature item on a heading; an
/// extract folder written from the Blueprint, a back-link index, a test map
/// and a recorded test run. Its base 1.0.0 holds the Blueprint before the
/// operation was added.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/bundled_schemas.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';
import 'package:tom_specs_model/codespecs_areas.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _rspRoot = 'D04RequirementsSpecification';
const _prmRoot = 'D14ProductReleaseManagement';
const _rel = 'PRM/release/content';
const _items = 'PRM/CHI-ITEM-LST';
const _fpe =
    'SBP/deliveryTransitionAndRollout/systemStagePlan/featurePrioritization/'
    'featurePriorityRegister/FPE-ITEM-LST';
const _stage =
    'SBP/deliveryTransitionAndRollout/systemStagePlan/STAGE-STAG-LST';
const _ops =
    'SBP/informationAndDataModel/serverOperationRegistry/SVOPE-OPER-LST';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

String _yaml(SpecDocument doc, String root) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree(root),
  modelVersion: somSpecModel.modelVersionString,
);

SpecDocument _prm(String version, String kind, {String base = '1.0.0'}) {
  final prm = SpecDocumentYaml.decode(
    File('$_corpus/release/release.prm.tomspecs.yaml').readAsStringSync(),
    _tree(_prmRoot),
  ).document;
  prm
    ..setFormField(_rel, 'version', version)
    ..setFormField(_rel, 'kind', kind)
    ..setFormField(_rel, 'status', 'inWork')
    ..setFormField(_rel, 'base', base)
    ..removeValuesUnder(_items)
    ..removeValuesUnder('PRM/deliveryRecord');
  for (final (n, title, category, status, features, stages) in [
    (1, 'Order capture', 'cFeature', 'specified', 'FPE-ITEM-1', 'STAGE-STAG-1'),
    (2, 'Orders above the limit', 'fDefect', 'realized', '', ''),
  ]) {
    prm
      ..addListItem(_items, sectionId: 'CHI-ITEM-$n')
      ..setHeadline('$_items-$n', title)
      ..setFormField('$_items-$n/content', 'category', category)
      ..setFormField('$_items-$n/content', 'status', status)
      ..setFormField('$_items-$n/content', 'features', features)
      ..setFormField('$_items-$n/content', 'stages', stages);
  }
  return prm;
}

SpecDocument _blueprint({bool withOperation = true}) {
  final d = SpecDocument();
  for (final (n, name, status) in [
    (1, 'Order capture', 'Prioritized'),
    (2, 'Invoices', 'Prioritized'),
    (3, 'Loyalty points', 'Deferred'),
  ]) {
    d
      ..addListItem(_fpe, sectionId: 'FPE-ITEM-$n')
      ..setHeadline('$_fpe-$n', name)
      ..setFormField('$_fpe-$n/FS', 'prioritizationStatus', status);
  }
  d
    ..addListItem(_stage, sectionId: 'STAGE-STAG-1')
    ..setHeadline('$_stage-1', 'Stage 1')
    ..setFormField(
      '$_stage-1/STSC',
      'includedFeatures',
      'FPE-ITEM-1,FPE-ITEM-2',
    )
    ..setChanges('$_fpe-1', ['CHI-ITEM-1']);
  if (withOperation) {
    d
      ..addListItem(_ops, sectionId: 'SVOPE-OPER-PLACE')
      ..setFormField('$_ops-1/content', 'operationName', 'placeOrder')
      ..setFormField('$_ops-1/content', 'purpose', 'Places an order.')
      ..setChanges('$_ops-1', ['CHI-ITEM-2', '1.0.1:CHI-ITEM-1']);
  }
  return d;
}

void main() {
  late Directory tmp;
  late String release, base, extracts, backlinks, testsMap, evidence;

  void write(String file, String text) {
    File(file)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  void folder(String dir, SpecDocument prm, SpecDocument sbp) {
    write(p.join(dir, 'tom_uam.prm.tomspecs.yaml'), _yaml(prm, _prmRoot));
    write(
      p.join(dir, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
      _yaml(sbp, _sbpRoot),
    );
    final rsp = SpecDocument()..setContent('RSP/content', 'The requirements.');
    write(
      p.join(dir, 'documents', 'tom_uam.rsp.tomspecs.yaml'),
      _yaml(rsp, _rspRoot),
    );
  }

  Future<(int, String, String)> run(
    Future<int> Function(List<String>, {StringSink? out, StringSink? err}) c,
    List<String> args,
  ) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await c(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_release_views_');
    release = p.join(tmp.path, 'releases', '1.1.0');
    base = p.join(tmp.path, 'releases', '1.0.0');
    folder(release, _prm('1.1.0', 'minor'), _blueprint());
    folder(
      base,
      _prm('1.0.0', 'initial', base: '')
        ..setFormField(_rel, 'status', 'released'),
      _blueprint(withOperation: false),
    );
    extracts = p.join(tmp.path, 'extracts');
    for (final x in CodeSpecsExtractor(
      model: somSpecModel,
      document: _blueprint(),
      catalog: somCodeSpecsAreas,
    ).extractAll()) {
      if (x.entries.isEmpty) continue;
      write(p.join(extracts, '${x.area.code}.extract.yaml'), x.toYaml());
    }
    backlinks = p.join(tmp.path, 'backlinks.json');
    write(
      backlinks,
      jsonEncode({
        'format': 'codespecs-backlinks',
        'formatVersion': 1,
        'declarations': [
          {
            'package': 'tom_uam_codespec_server',
            'file': 'lib/place_order.dart',
            'name': 'PlaceOrder',
            'docSpec': [
              {'token': 'SVOPE-OPER-PLACE', 'description': 'the operation'},
            ],
            'tokens': ['SVOPE-OPER-PLACE'],
          },
        ],
      }),
    );
    testsMap = p.join(tmp.path, 'tests_map.yaml');
    write(
      testsMap,
      'tests:\n'
      '  - test: test/place_order_test.dart\n'
      '    sections: [SVOPE-OPER-PLACE]\n',
    );
    evidence = p.join(tmp.path, 'evidence');
    write(
      p.join(evidence, 'run1.testrun.yaml'),
      'date: 2026-12-01\nresults:\n'
      '  - test: test/place_order_test.dart\n    result: fail\n',
    );
    write(
      p.join(evidence, 'run2.testrun.yaml'),
      'date: 2026-12-08\nresults:\n'
      '  - test: test/place_order_test.dart\n    result: pass\n',
    );
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group(':spec-release-view', () {
    test('later features marked, the deferred one marked deferred; the '
        'Markdown written beside the folder', () async {
      final out = p.join(tmp.path, 'view.md');
      final (code, text, err) = await run(runSpecReleaseView, [
        '--release',
        release,
        '--out',
        out,
        '--json',
      ]);
      expect(code, 0, reason: err);
      final j = jsonDecode(text) as Map;
      expect(j['features'], ['FPE-ITEM-1']);
      expect(j['deferred'], ['FPE-ITEM-3']);
      expect(
        {for (final i in (j['items'] as List).cast<Map>()) i['id']: i['state']},
        {
          'FPE-ITEM-1': 'release',
          'FPE-ITEM-2': 'later',
          'FPE-ITEM-3': 'deferred',
        },
      );
      final md = File(out).readAsStringSync();
      expect(md, contains('Invoices (later)'));
      expect(md, contains('Loyalty points (deferred)'));
      expect(md, contains('<!-- document: tom_uam.sbp.tomspecs.yaml -->'));
    });

    test('omitted, and restricted to a path', () async {
      final (code, text, _) = await run(runSpecReleaseView, [
        '--release',
        release,
        '--later',
        'omitted',
        '--path',
        _fpe,
      ]);
      expect(code, 0);
      expect(text, contains('Order capture'));
      expect(text, isNot(contains('Invoices')));
      expect(text, isNot(contains('placeOrder')));
    });

    test(
      'an initial development: the features of the stages it targets',
      () async {
        write(
          p.join(release, 'tom_uam.prm.tomspecs.yaml'),
          _yaml(_prm('1.1.0', 'initial', base: ''), _prmRoot),
        );
        final (code, text, _) = await run(runSpecReleaseView, [
          '--release',
          release,
          '--json',
        ]);
        expect(code, 0);
        expect((jsonDecode(text) as Map)['features'], [
          'FPE-ITEM-1',
          'FPE-ITEM-2',
        ]);
      },
    );

    test('never over a document of record', () async {
      final (code, _, err) = await run(runSpecReleaseView, [
        '--release',
        release,
        '--out',
        p.join(release, 'documents', 'tom_uam.sbp.tomspecs.md'),
      ]);
      expect(code, 2);
      expect(err, contains('document of record'));
    });
  });

  group(':spec-release-notes', () {
    test('the change set and the diff from the base; DocSpecs', () async {
      final out = p.join(tmp.path, 'notes.md');
      final (code, text, err) = await run(runSpecReleaseNotes, [
        '--release',
        release,
        '--base',
        base,
        '--out',
        out,
        '--json',
      ]);
      expect(code, 0, reason: err);
      final j = jsonDecode(text) as Map;
      expect(
        [
          for (final i in (j['items'] as List).cast<Map>())
            '${i['id']} ${i['title']} ${i['category']} ${i['status']}',
        ],
        [
          'CHI-ITEM-1 Order capture cFeature specified',
          'CHI-ITEM-2 Orders above the limit fDefect realized',
        ],
      );
      expect(j['released'], isFalse);
      final diff = (j['diff'] as List).cast<Map>();
      final sbp = diff.firstWhere(
        (d) => d['document'] == 'tom_uam.sbp.tomspecs.yaml',
      );
      expect((sbp['counts'] as Map)['added'], greaterThan(0));
      final md = File(out).readAsStringSync();
      expect(md, startsWith('<!-- docspec: $kReleaseNotesDocSpec -->'));
      expect(
        DocSpecsValidator(
          DocSpecsSchema.fromYamlText(
            tomSpecsBundledDocSpecsSchemas[kReleaseNotesDocSpec]!,
          ),
          schemas: tomSpecsSchemaResolver(),
        ).validateMarkdown(md),
        isEmpty,
      );
    });

    test('released: delivered and not, from the delivery record', () async {
      final prm = _prm('1.1.0', 'minor')
        ..setFormField(_rel, 'status', 'released')
        ..addListItem(
          'PRM/deliveryRecord/DELITE-ITEM-LST',
          sectionId: 'DELITE-ITEM-1',
        )
        ..setFormField(
          'PRM/deliveryRecord/DELITE-ITEM-LST-1/content',
          'changeItem',
          'CHI-ITEM-1',
        )
        ..setFormField(
          'PRM/deliveryRecord/DELITE-ITEM-LST-1/content',
          'delivered',
          'true',
        );
      write(p.join(release, 'tom_uam.prm.tomspecs.yaml'), _yaml(prm, _prmRoot));
      final (code, text, _) = await run(runSpecReleaseNotes, [
        '--release',
        release,
        '--base',
        base,
        '--json',
      ]);
      expect(code, 0);
      final j = jsonDecode(text) as Map;
      expect(j['delivered'], ['CHI-ITEM-1']);
      expect(j['notDelivered'], ['CHI-ITEM-2']);
    });

    test('an initial development: the change set only, no --base', () async {
      final (code, text, err) = await run(runSpecReleaseNotes, [
        '--release',
        base,
      ]);
      expect(code, 0, reason: err);
      expect(text, contains('An initial development has no base'));
      expect(
        (await run(runSpecReleaseNotes, [
          '--release',
          base,
          '--base',
          release,
        ])).$1,
        2,
      );
      expect((await run(runSpecReleaseNotes, ['--release', release])).$1, 2);
    });
  });

  group(':spec-trace', () {
    List<String> all() => [
      '--extracts',
      extracts,
      '--backlinks',
      backlinks,
      '--tests-map',
      testsMap,
      '--evidence',
      evidence,
    ];

    test('an item: sections, areas, extracts, code, tests, verified by the '
        'newest run', () async {
      final out = p.join(tmp.path, 'trace.md');
      final (code, text, err) = await run(runSpecTrace, [
        '--release',
        release,
        '--item',
        'CHI-ITEM-2',
        ...all(),
        '--out',
        out,
        '--json',
      ]);
      expect(code, 0, reason: err);
      final j = jsonDecode(text) as Map;
      expect(
        [for (final s in (j['sections'] as List).cast<Map>()) s['sectionId']],
        ['SVOPE-OPER-PLACE'],
      );
      expect(((j['sections'] as List).single as Map)['history'], {
        'section': '$_ops-1',
        'document': 'tom_uam.sbp.tomspecs.yaml',
      });
      expect(j['areas'], isNotEmpty);
      expect(j['extractAreas'], isNotEmpty);
      expect(j['code'], [
        'tom_uam_codespec_server/lib/place_order.dart#PlaceOrder',
      ]);
      expect(j['tests'], ['test/place_order_test.dart']);
      expect(j['strip'], {
        'specified': 'yes',
        'codeSpecs': 'yes',
        'test': 'yes',
        'implemented': 'yes',
        'verified': 'yes',
      });
      expect(File(out).readAsStringSync(), contains('## Sections'));
    });

    test('missing inputs are notAvailable; a qualified item traces like an '
        'own one', () async {
      final (code, text, _) = await run(runSpecTrace, [
        '--release',
        release,
        '--item',
        '1.0.1:CHI-ITEM-1',
        '--json',
      ]);
      expect(code, 0);
      final j = jsonDecode(text) as Map;
      expect(j['sections'], hasLength(1));
      expect(j['extractAreas'], 'notAvailable');
      expect(j['strip'], {
        'specified': 'yes',
        'codeSpecs': 'notAvailable',
        'test': 'notAvailable',
        'implemented': 'notAvailable',
        'verified': 'notAvailable',
      });
    });

    test('a section back to its items; before Phase 4', () async {
      final (code, text, _) = await run(runSpecTrace, [
        '--release',
        release,
        '--section',
        '$_ops-1',
        '--phase',
        '3',
        ...all(),
        '--json',
      ]);
      expect(code, 0);
      final j = jsonDecode(text) as Map;
      expect(j['items'], ['1.0.1:CHI-ITEM-1', 'CHI-ITEM-2']);
      expect((j['strip'] as Map)['codeSpecs'], 'notApplicable');
    });

    test('usage: an item of neither form, both or neither of --item and '
        '--section', () async {
      expect(
        (await run(runSpecTrace, ['--release', release, '--item', 'CI-2'])).$1,
        2,
      );
      expect((await run(runSpecTrace, ['--release', release])).$1, 2);
    });
  });
}
