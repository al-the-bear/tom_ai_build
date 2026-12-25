/// `tomspecs :spec-diff` (`lib/src/spec_release_cli.dart`): the semantic
/// diff of two specification versions (RC-T1). The versions are the Tom UAM
/// requirements cut of the conformance corpus in a temporary git
/// repository: `v1` committed, then a changed `v2` committed, the working
/// tree holding v2 plus a marked change.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _fre =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

String _yaml(SpecDocument doc, {String? stamp}) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree(_sbpRoot),
  modelVersion: stamp ?? somSpecModel.modelVersionString,
);

void _git(String dir, List<String> args) {
  final r = Process.runSync('git', args, workingDirectory: dir);
  if (r.exitCode != 0) throw StateError('git $args: ${r.stderr}');
}

void main() {
  late Directory tmp;
  late String repo, docs, sbpFile;
  late SpecDocument v1;

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    // --repo, not a chdir: the working directory is the whole test
    // process's, so a chdir here races every suite running beside it.
    final code = await runSpecDiff([...args, '--repo', repo], out: o, err: e);
    return (code, '$o', '$e');
  }

  Map<String, dynamic> json(String text) =>
      jsonDecode(text) as Map<String, dynamic>;

  List<String> changes(Map<String, dynamic> result) => [
    for (final d in result['documents'] as List)
      for (final c in (d as Map)['changes'] as List)
        '${(c as Map)['kind']} ${c['path']}'
            '${c['field'] == null ? '' : ' ${c['field']}'}',
  ];

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('spec_diff_');
    repo = tmp.path;
    _git(repo, ['init', '-q']);
    _git(repo, ['config', 'user.email', 'test@example.com']);
    _git(repo, ['config', 'user.name', 'test']);
    docs = p.join(repo, 'documents');
    Directory(docs).createSync();
    final cut =
        jsonDecode(
              File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    v1 = SpecDocument()..loadJson(cut['blueprint'] as Map);
    sbpFile = p.join(docs, 'tom_uam.sbp.tomspecs.yaml');
    File(sbpFile).writeAsStringSync(_yaml(v1));
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'v1']);
    _git(repo, ['tag', 'v1']);

    final v2 = SpecDocument()..loadJson(v1.toJson());
    v2
      ..setFormField('$_fre-1/FRED', 'description', 'Exports the tenant.')
      ..moveListItem(somSpecModel, '$_fre-2', 0);
    File(sbpFile).writeAsStringSync(_yaml(v2));
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'v2']);

    // The working tree: v2 with a marked change on top.
    final v3 = SpecDocument()..loadJson(v2.toJson());
    SpecChangeWriter(
      v3,
      const SpecChangeContext(
        ['CHI-ITEM-1'],
        author: 'alice',
        at: '2027-03-01T10:00+01:00',
      ),
      model: somSpecModel,
    ).setFormField('$_fre-2/FREV', 'fitCriterion', 'Measured weekly.');
    File(sbpFile).writeAsStringSync(_yaml(v3));
  });
  tearDownAll(() {
    tmp.deleteSync(recursive: true);
  });

  test('a release\'s documents/ brings the release document beside it, '
      'in the folder and at a ref', () async {
    final relRepo = Directory.systemTemp.createTempSync('spec_diff_prm_');
    addTearDown(() => relRepo.deleteSync(recursive: true));
    _git(relRepo.path, ['init', '-q']);
    _git(relRepo.path, ['config', 'user.email', 'test@example.com']);
    _git(relRepo.path, ['config', 'user.name', 'test']);
    final release = p.join(relRepo.path, 'releases', '1.1.0');
    final relDocs = p.join(release, 'documents');
    Directory(relDocs).createSync(recursive: true);
    File(
      p.join(relDocs, 'tom_uam.sbp.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(v1));
    final prmTree = _tree('D14ProductReleaseManagement');
    final prm = SpecDocumentYaml.decode(
      File('$_corpus/release/release.prm.tomspecs.yaml').readAsStringSync(),
      prmTree,
    ).document;
    final prmFile = p.join(release, 'tom_uam.prm.tomspecs.yaml');
    String prmYaml(SpecDocument d) => SpecDocumentYaml.encode(
      document: d,
      tree: prmTree,
      modelVersion: somSpecModel.modelVersionString,
    );
    File(prmFile).writeAsStringSync(prmYaml(prm));
    _git(relRepo.path, ['add', '-A']);
    _git(relRepo.path, ['commit', '-q', '-m', 'start']);
    prm.setFormField(
      'PRM/CHI-ITEM-LST-1/content',
      'intendedEffect',
      'Exports are signed.',
    );
    File(prmFile).writeAsStringSync(prmYaml(prm));

    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecDiff(
      [
        '--from-ref',
        'HEAD:releases/1.1.0/documents',
        '--to',
        relDocs,
        '--repo',
        relRepo.path,
        '--json',
      ],
      out: o,
      err: e,
    );
    expect(code, 1, reason: '$e');
    final result = json('$o');
    expect([
      for (final d in result['documents'] as List) (d as Map)['document'],
    ], contains('tom_uam.prm.tomspecs.yaml'));
    expect(
      changes(result),
      contains('changed PRM/CHI-ITEM-LST-1/content intendedEffect'),
    );
  });

  test('a folder against itself: equal, exit 0', () async {
    final (code, text, err) = await run([
      '--from',
      docs,
      '--to',
      docs,
      '--json',
    ]);
    expect(code, 0, reason: err);
    expect(json(text)['counts']['total'], 0);
  });

  test('a git version against the folder: the changes, exit 1', () async {
    final (code, text, err) = await run([
      '--from-ref',
      'v1:documents',
      '--to',
      docs,
      '--json',
    ]);
    expect(code, 1, reason: err);
    final result = json(text);
    expect(result['from'], 'v1:documents');
    final list = changes(result);
    expect(list, contains('changed $_fre-2/FRED description'));
    expect(list.where((c) => c.startsWith('moved ')), hasLength(2));
    expect(list, contains('changed $_fre-2/FREV fitCriterion'));
  });

  test('two git versions; a file at a ref', () async {
    final (code, text, _) = await run([
      '--from-ref',
      'v1:documents/tom_uam.sbp.tomspecs.yaml',
      '--to-ref',
      'HEAD:documents',
      '--json',
    ]);
    expect(code, 1);
    final list = changes(json(text));
    expect(list, contains('changed $_fre-2/FRED description'));
    expect(list, isNot(contains('changed $_fre-2/FREV fitCriterion')));
  });

  test('a ref not available is refused, naming it', () async {
    final (code, text, err) = await run([
      '--from-ref',
      'no-such-ref:documents',
      '--to',
      docs,
      '--json',
    ]);
    expect(code, 2);
    expect(err, contains('no-such-ref'));
    expect(json(text)['refused']['code'], 'refMissing');
  });

  test('--marks: accept (default), reject, keep', () async {
    Future<List<String>> fit(String marks) async {
      final (_, text, _) = await run([
        '--from-ref',
        'HEAD:documents',
        '--to',
        docs,
        '--marks',
        marks,
        '--json',
      ]);
      return [
        for (final d in json(text)['documents'] as List)
          for (final c in (d as Map)['changes'] as List) '${(c as Map)['new']}',
      ];
    }

    expect(await fit('accept'), ['Measured weekly.']);
    expect(await fit('reject'), isEmpty);
    expect((await fit('keep')).single, contains('{#CHI-ITEM-1}'));
  });

  test('--from-empty and --path', () async {
    final (code, text, _) = await run([
      '--from-empty',
      '--to',
      docs,
      '--path',
      '$_fre-1',
      '--json',
    ]);
    expect(code, 1);
    final result = json(text);
    expect(result['from'], '(empty)');
    expect(changes(result), ['added $_fre-1']);
  });

  test('fragments, an older stamp and SOM Markdown are read', () async {
    final side = Directory(p.join(tmp.path, 'side'))..createSync();
    // v1, and its glossary as a fragment of its own, stamped with an older
    // minor.
    File(
      p.join(side.path, 'tom_uam.sbp.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(v1));
    final glossary = SpecDocument()
      ..setContent('SBP/glossaryAndAbbreviations/content', 'The terms.');
    File(
      p.join(side.path, 'tom_uam.sbp.glossary.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(glossary, stamp: '1.0'));
    final (code, text, err) = await run([
      '--from-ref',
      'v1:documents',
      '--to',
      side.path,
      '--json',
    ]);
    expect(code, 1, reason: '$text$err');
    expect(changes(json(text)), ['added SBP/glossaryAndAbbreviations/content']);

    // SOM Markdown renditions are read (a rendition carries a multi-line
    // table value on one line, so it is compared with renditions).
    String render(SpecDocument d, String name) {
      final file = p.join(tmp.path, name);
      File(file).writeAsStringSync(
        SpecDocumentMarkdown(
          somSpecModel,
          d,
        ).exportRoot(somSpecModel.rootByType(_sbpRoot)),
      );
      return file;
    }

    final v1md = render(v1, 'v1.tomspecs.md');
    expect((await run(['--from', v1md, '--to', v1md])).$1, 0);
    final v2 = SpecDocument()
      ..loadJson(v1.toJson())
      ..setFormField('$_fre-1/FRED', 'description', 'Exports the tenant.');
    final v2md = render(v2, 'v2.tomspecs.md');
    final (mdCode, mdText, mdErr) = await run([
      '--from',
      v1md,
      '--to',
      v2md,
      '--json',
    ]);
    expect(mdCode, 1, reason: mdErr);
    expect(changes(json(mdText)), ['changed $_fre-1/FRED description']);
  });

  test('a stamp newer than the model is refused', () async {
    final newer = p.join(tmp.path, 'newer.tomspecs.yaml');
    File(newer).writeAsStringSync(_yaml(v1, stamp: '99.0'));
    final (code, text, _) = await run([
      '--from',
      newer,
      '--to',
      docs,
      '--json',
    ]);
    expect(code, 2);
    expect(json(text)['refused']['code'], 'modelTooNew');
  });

  test('--out writes the report; the summary on stdout', () async {
    final out = p.join(tmp.path, 'report', 'diff.md');
    final (code, text, _) = await run([
      '--from-ref',
      'HEAD:documents',
      '--to',
      docs,
      '--out',
      out,
    ]);
    expect(code, 1);
    expect(text, startsWith('spec-diff: HEAD:documents → $docs: 1 change(s)'));
    expect(text, contains('changed $_fre-2/FREV fitCriterion'));
    final md = File(out).readAsStringSync();
    expect(md, startsWith('# Specification Diff\n'));
    expect(md, contains('  - Diff: '));
  });

  test('usage errors exit 2', () async {
    expect((await run(['--to', docs])).$1, 2);
    expect((await run(['--from', docs, '--from-empty', '--to', docs])).$1, 2);
    expect((await run(['--from', 'missing', '--to', docs])).$1, 2);
  });
}
