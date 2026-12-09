/// `tomspecs :spec-replay` (`lib/src/spec_release_cli.dart`): another
/// line's released release set up as a new patch release on a released
/// release, and with `--owe` the debt recorded in a release in work. The
/// fixture product has the emergency 1.0.3 and the minor 1.1.0, each a
/// folder with its release document and `documents/`; the release documents
/// are the conformance corpus's release tier's, the Blueprint the Tom UAM
/// requirements cut.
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

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

String _yaml(SpecDocument doc, String root) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree(root),
  modelVersion: somSpecModel.modelVersionString,
);

SpecDocument _read(String path, String root) => SpecDocumentYaml.decode(
  File(path).readAsStringSync(),
  _tree(root),
).document;

SpecRelease _release(String folder) => SpecRelease.read(
  SpecDocumentSet(somSpecModel, {
    'prm': _read(p.join(folder, 'tom_uam.prm.tomspecs.yaml'), _prmRoot),
  }),
)!;

void main() {
  late Directory tmp;
  late String releases, emergency, minor;
  late SpecDocument sbp;

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecReplay(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  void folder(
    String dir,
    String version,
    String kind,
    String status, [
    void Function(SpecDocument)? edit,
  ]) {
    final prm = _read('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot)
      ..setFormField(_rel, 'version', version)
      ..setFormField(_rel, 'kind', kind)
      ..setFormField(_rel, 'status', status);
    edit?.call(prm);
    Directory(p.join(dir, 'documents')).createSync(recursive: true);
    File(
      p.join(dir, 'tom_uam.prm.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(prm, _prmRoot));
    File(
      p.join(dir, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(sbp, _sbpRoot));
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_replay_');
    releases = p.join(tmp.path, 'releases');
    emergency = p.join(releases, '1.0.3');
    minor = p.join(releases, '1.1.0');
    final json =
        jsonDecode(
              File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    sbp = SpecDocument()..loadJson(json['blueprint'] as Map);
    // The emergency's items, the feature and the internal one turned into a
    // fix and a request: a patch takes neither.
    folder(emergency, '1.0.3', 'emergency', 'released', (d) {
      d
        ..setFormField('$_items-1/content', 'category', 'dFix')
        ..setFormField('$_items-5/content', 'category', 'aRequest');
    });
    folder(minor, '1.1.0', 'minor', 'released');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<String> args([List<String> more = const []]) => [
    '--items',
    emergency,
    '--onto',
    minor,
    '--to',
    p.join(releases, '1.1.1'),
    '--version',
    '1.1.1',
    ...more,
  ];

  test('an emergency replayed onto a released minor: the patch folder, one '
      'proposed item per item, the version in replays', () async {
    final (code, text, err) = await run(args());
    expect(code, 0, reason: err);
    expect(text, contains('RELEASE  tom_uam@1.1.1 patch, line 1.x'));
    expect(text, contains('ITEM     CHI-ITEM-1 replaces 1.0.3:CHI-ITEM-1'));
    final patch = p.join(releases, '1.1.1');
    expect(
      File(
        p.join(patch, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
      ).existsSync(),
      isTrue,
    );
    expect(File(p.join(patch, 'tom_uam.prm.tomspecs.md')).existsSync(), isTrue);
    final r = _release(patch);
    expect(r.release.base, '1.1.0');
    expect([for (final x in r.release.replays) x.version], ['1.0.3']);
    expect(
      [for (final i in r.changeItems) i.replaces],
      [
        '1.0.3:CHI-ITEM-1',
        '1.0.3:CHI-ITEM-2',
        '1.0.3:CHI-ITEM-3',
        '1.0.3:CHI-ITEM-5',
        '1.0.3:CHI-ITEM-6',
      ],
    );
    expect({for (final i in r.changeItems) i.status}, {'proposed'});
    expect({for (final i in r.changeItems) i.todo}, {null});
  });

  test('--select, --line, --json; --dry-run writes nothing', () async {
    final (code, text, err) = await run(
      args([
        '--select',
        'CHI-ITEM-3,CHI-ITEM-2',
        '--line',
        '1.1.x',
        '--json',
        '--dry-run',
      ]),
    );
    expect(code, 0, reason: err);
    final j = jsonDecode(text) as Map<String, dynamic>;
    expect(j['replayed'], '1.0.3');
    expect(
      [for (final i in j['items'] as List) i['replaces']],
      ['1.0.3:CHI-ITEM-3', '1.0.3:CHI-ITEM-2'],
    );
    expect((j['folder'] as Map)['release']['line'], '1.1.x');
    expect(j['dryRun'], isTrue);
    expect(Directory(p.join(releases, '1.1.1')).existsSync(), isFalse);
  });

  test('refusals: exit 2, nothing written', () async {
    Future<String?> refused(List<String> a) async {
      final (code, text, _) = await run([...a, '--json']);
      expect(code, 2);
      expect(Directory(p.join(releases, '1.1.1')).existsSync(), isFalse);
      return ((jsonDecode(text) as Map)['refused'] as Map)['code'] as String?;
    }

    expect(await refused(args(['--select', 'CHI-ITEM-4'])), 'unknownItem');
    expect(await refused(args(['--version', '1.2.0'])), 'versionBump');
    // The version used already by a release of the product.
    folder(p.join(releases, '1.1.1-other'), '1.1.1', 'patch', 'inWork');
    expect(await refused(args(['--releases', releases])), 'versionUsed');
    // An existing folder.
    Directory(p.join(releases, '1.1.1')).createSync();
    final (code, _, err) = await run(args());
    expect(code, 2);
    expect(err, contains('exists'));
    Directory(p.join(releases, '1.1.1')).deleteSync();
    // The minor in work: no replay onto it.
    folder(minor, '1.1.0', 'minor', 'inWork');
    expect(await refused(args()), 'notReleased');
  });

  test('--owe: recorded in the release in work, once; settled by the '
      'replay', () async {
    folder(minor, '1.1.0', 'minor', 'inWork');
    final owe = ['--owe', '--release', minor, '--items', emergency];
    var (code, text, err) = await run([...owe, '--date', '2027-03-10']);
    expect(code, 0, reason: err);
    expect(text, contains('OWEREP-OWED-1 on 2027-03-10'));
    final debtor = _release(minor);
    expect(
      [for (final o in debtor.release.owedReplays) '${o.version} ${o.date}'],
      ['1.0.3 2027-03-10'],
    );
    expect(
      File(p.join(minor, 'tom_uam.prm.tomspecs.md')).readAsStringSync(),
      contains('1.0.3'),
    );
    (code, text, err) = await run([...owe, '--json']);
    expect(code, 0, reason: err);
    expect((jsonDecode(text) as Map)['alreadyOwed'], isTrue);
    expect(owedReplayStates(debtor, [debtor]).single.settled, isFalse);

    // Released, the minor gets its replay; the debt is settled.
    folder(minor, '1.1.0', 'minor', 'released');
    (code, _, err) = await run(args());
    expect(code, 0, reason: err);
    expect(
      owedReplayStates(debtor, [
        debtor,
        _release(p.join(releases, '1.1.1')),
      ]).single.settled,
      isTrue,
    );
    // Nothing is written into a released folder.
    (code, text, _) = await run([...owe, '--json']);
    expect(code, 2);
    expect(((jsonDecode(text) as Map)['refused'] as Map)['code'], 'notInWork');
  });

  test('usage errors', () async {
    expect((await run(args(['--date', '2027-03-01']))).$1, 2);
    expect(
      (await run([
        '--owe',
        '--release',
        minor,
        '--items',
        emergency,
        '--to',
        'x',
      ])).$1,
      2,
    );
    expect((await run(['--items', emergency])).$1, 2);
  });
}
