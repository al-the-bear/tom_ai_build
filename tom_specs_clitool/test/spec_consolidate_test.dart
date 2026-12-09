/// `tomspecs :spec-consolidate` (`lib/src/spec_release_cli.dart`): what the
/// released releases of a major delivered. The fixture is tom_uam's major 1:
/// the initial development 1.0.0, the patch 1.0.1 and the minor 1.1.0,
/// released, and the minor 1.2.0 in work; each folder holds its release
/// document (the conformance corpus's, its release part, change set and
/// delivery record rewritten) and its Blueprint copy.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/bundled_schemas.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';
import 'package:yaml/yaml.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _prmRoot = 'D14ProductReleaseManagement';
const _rel = 'PRM/release/content';
const _items = 'PRM/CHI-ITEM-LST';
const _dlr = 'PRM/deliveryRecord';
const _fpe =
    'SBP/deliveryTransitionAndRollout/systemStagePlan/featurePrioritization/'
    'featurePriorityRegister/FPE-ITEM-LST';
const _stage =
    'SBP/deliveryTransitionAndRollout/systemStagePlan/STAGE-STAG-LST';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

String _yaml(SpecDocument doc, String root) => SpecDocumentYaml.encode(
  document: doc,
  tree: buildSomMetaTree(somSpecModel, rootType: root),
  modelVersion: somSpecModel.modelVersionString,
);

SpecDocument _blueprint() {
  final d = SpecDocument();
  for (final n in [1, 2]) {
    d
      ..addListItem(_fpe, sectionId: 'FPE-ITEM-$n')
      ..setHeadline('$_fpe-$n', 'Feature $n')
      ..addListItem(_stage, sectionId: 'STAGE-STAG-$n')
      ..setHeadline('$_stage-$n', 'Stage $n');
  }
  return d;
}

/// A release folder of tom_uam.
void _folder(
  String dir,
  String version,
  String kind,
  String status,
  String base, {
  List<(String, String)> items = const [],
  List<String> delivered = const [],
  List<String> featuresDelivered = const [],
  String stages = '',
}) {
  final prm = SpecDocumentYaml.decode(
    File('$_corpus/release/release.prm.tomspecs.yaml').readAsStringSync(),
    buildSomMetaTree(somSpecModel, rootType: _prmRoot),
  ).document;
  prm
    ..setFormField(_rel, 'version', version)
    ..setFormField(_rel, 'kind', kind)
    ..setFormField(_rel, 'status', status)
    ..setFormField(_rel, 'base', base)
    ..removeValuesUnder(_items)
    ..removeValuesUnder(_dlr)
    ..removeValuesUnder('PRM/release/TAKREL-TAKE-LST')
    ..removeValuesUnder('PRM/release/REPREL-REPL-LST');
  for (var i = 0; i < items.length; i++) {
    final n = i + 1;
    prm
      ..addListItem(_items, sectionId: 'CHI-ITEM-$n')
      ..setFormField('$_items-$n/content', 'category', 'cFeature')
      ..setFormField('$_items-$n/content', 'status', items[i].$1)
      ..setFormField('$_items-$n/content', 'features', items[i].$2);
  }
  for (var i = 0; i < delivered.length; i++) {
    final path = '$_dlr/DELITE-ITEM-LST-${i + 1}/content';
    prm
      ..addListItem('$_dlr/DELITE-ITEM-LST', sectionId: 'DELITE-ITEM-${i + 1}')
      ..setFormField(path, 'changeItem', delivered[i])
      ..setFormField(path, 'delivered', 'true');
  }
  for (var i = 0; i < featuresDelivered.length; i++) {
    final path = '$_dlr/FEDLST-FEAT-LST-${i + 1}/content';
    prm
      ..addListItem('$_dlr/FEDLST-FEAT-LST', sectionId: 'FEDLST-FEAT-${i + 1}')
      ..setFormField(path, 'feature', featuresDelivered[i])
      ..setFormField(path, 'status', 'Delivered');
  }
  if (stages.isNotEmpty) {
    prm.setFormField('$_dlr/content', 'stagesDelivered', stages);
  }
  Directory(p.join(dir, 'documents')).createSync(recursive: true);
  File(
    p.join(dir, 'tom_uam.prm.tomspecs.yaml'),
  ).writeAsStringSync(_yaml(prm, _prmRoot));
  File(
    p.join(dir, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
  ).writeAsStringSync(_yaml(_blueprint(), _sbpRoot));
}

void main() {
  late Directory tmp;
  late String releases;
  String folder(String v) => p.join(releases, v);

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecConsolidate(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_consolidate_');
    releases = p.join(tmp.path, 'releases');
    _folder(
      folder('1.0.0'),
      '1.0.0',
      'initial',
      'released',
      '',
      items: [('delivered', 'FPE-ITEM-1')],
      delivered: ['CHI-ITEM-1'],
      stages: 'STAGE-STAG-1',
    );
    _folder(folder('1.0.1'), '1.0.1', 'patch', 'released', '1.0.0');
    _folder(
      folder('1.1.0'),
      '1.1.0',
      'minor',
      'released',
      '1.0.0',
      items: [('specified', 'FPE-ITEM-2')],
    );
    _folder(
      folder('1.2.0'),
      '1.2.0',
      'minor',
      'inWork',
      '1.1.0',
      items: [('realized', 'FPE-ITEM-2')],
      delivered: ['CHI-ITEM-1'],
    );
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<String> released() => [
    for (final v in ['1.0.0', '1.0.1', '1.1.0']) ...['--releases', folder(v)],
  ];

  test('three released releases: what each delivered, what was not; the '
      'report and its YAML', () async {
    final out = p.join(tmp.path, 'report', 'major1.md');
    final (code, text, err) = await run([
      ...released(),
      '--major',
      '1',
      '--out',
      out,
      '--json',
    ]);
    expect(code, 0, reason: err);
    final j = jsonDecode(text) as Map<String, dynamic>;
    expect(j['releases'], ['1.0.0', '1.0.1', '1.1.0']);
    expect(j['major'], 1);
    final features = {
      for (final f in j['features'] as List) f['id']: f['deliveredBy'],
    };
    expect(features, {'FPE-ITEM-1': '1.0.0', 'FPE-ITEM-2': null});
    expect(
      [for (final n in (j['notDelivered'] as Map)['items'] as List) n['item']],
      ['1.1.0:CHI-ITEM-1'],
    );
    expect((j['notDelivered'] as Map)['stages'], ['STAGE-STAG-2']);
    expect(j['written'], [out, p.join(tmp.path, 'report', 'major1.yaml')]);

    final report = File(out).readAsStringSync();
    expect(report, startsWith('<!-- docspec: $kConsolidationDocSpec -->'));
    final violations = DocSpecsValidator(
      DocSpecsSchema.fromYamlText(
        tomSpecsBundledDocSpecsSchemas[kConsolidationDocSpec]!,
      ),
      schemas: tomSpecsSchemaResolver(),
    ).validateMarkdown(report);
    expect(violations, isEmpty, reason: '$violations');
    final yaml = loadYaml(
      File(p.join(tmp.path, 'report', 'major1.yaml')).readAsStringSync(),
    );
    expect(jsonDecode(jsonEncode(yaml)), {...j}..remove('written'));
  });

  test('a release in work is left out and reported; its delivered item is '
      'deliveredWithoutRelease', () async {
    final (code, text, _) = await run([
      ...released(),
      '--releases',
      folder('1.2.0'),
      '--json',
    ]);
    expect(code, 1);
    final j = jsonDecode(text) as Map<String, dynamic>;
    expect(j['leftOut'], ['tom_uam.prm.tomspecs.yaml']);
    expect(
      [for (final f in j['findings'] as List) f['code']],
      ['deliveredWithoutRelease', 'notReleased'],
    );
  });

  test('deliveredTwice and baseMissing', () async {
    _folder(
      folder('1.0.2'),
      '1.0.2',
      'patch',
      'released',
      '1.0.1',
      featuresDelivered: ['FPE-ITEM-1'],
    );
    final (code, text, _) = await run([
      '--releases',
      folder('1.0.0'),
      '--releases',
      folder('1.0.2'),
      '--json',
    ]);
    expect(code, 1);
    expect(
      [
        for (final f in (jsonDecode(text) as Map)['findings'] as List)
          f['code'],
      ],
      ['deliveredTwice', 'baseMissing'],
    );
  });

  test('a folder of another major is refused', () async {
    final (code, text, _) = await run([
      ...released(),
      '--major',
      '2',
      '--json',
    ]);
    expect(code, 2);
    expect(((jsonDecode(text) as Map)['refused'] as Map)['code'], 'otherMajor');
  });

  test('--tag reads the folders at a git tag, never the working tree; a '
      'missing ref is named', () async {
    String git(List<String> args) {
      final r = Process.runSync('git', args, workingDirectory: tmp.path);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      return '${r.stdout}';
    }

    git(['init', '-q']);
    git(['config', 'user.email', 'test@example.com']);
    git(['config', 'user.name', 'Test']);
    git(['add', '-A']);
    git(['commit', '-q', '-m', 'releases']);
    git(['tag', 'v1.1.0']);
    // The working tree moves on; the tag does not.
    Directory(folder('1.0.0')).deleteSync(recursive: true);
    final (code, text, err) = await run([
      '--repo',
      tmp.path,
      for (final v in ['1.0.0', '1.0.1', '1.1.0']) ...[
        '--tag',
        'v1.1.0:releases/$v',
      ],
      '--json',
    ]);
    expect(code, 0, reason: err);
    expect((jsonDecode(text) as Map)['releases'], ['1.0.0', '1.0.1', '1.1.0']);

    final (c2, t2, _) = await run([
      '--repo',
      tmp.path,
      '--tag',
      'v9.9.9:releases/1.0.1',
      '--json',
    ]);
    expect(c2, 2);
    final refused = (jsonDecode(t2) as Map)['refused'] as Map;
    expect(refused['code'], 'refMissing');
    expect(refused['ref'], 'v9.9.9');
  });
}
