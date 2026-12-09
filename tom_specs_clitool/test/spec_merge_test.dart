/// `tomspecs :spec-merge` (`lib/src/spec_release_cli.dart`): the three-way
/// merge of two versions of a specification against their common base. A
/// temporary git repository holds the base (tagged `base`); ours is the
/// working tree's `docs/`, theirs a folder beside it. The documents are the
/// Tom UAM requirements cut of the conformance corpus.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart'
    show specDocumentRevision;
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _fre =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree get _tree => buildSomMetaTree(somSpecModel, rootType: _sbpRoot);

String _yaml(SpecDocument doc, {String? stamp}) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree,
  modelVersion: stamp ?? somSpecModel.modelVersionString,
);

SpecDocument _read(String path) =>
    SpecDocumentYaml.decode(File(path).readAsStringSync(), _tree).document;

void _git(String dir, List<String> args) {
  final r = Process.runSync('git', args, workingDirectory: dir);
  if (r.exitCode != 0) throw StateError('git $args: ${r.stderr}');
}

void main() {
  late Directory tmp;
  late String repo, docs, theirs, oursFile, theirsFile;
  late SpecDocument base;

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    // --repo, not a chdir: the working directory is the whole test
    // process's, so a chdir here races every suite running beside it.
    final c = await runSpecMerge([...args, '--repo', repo], out: o, err: e);
    return (c, '$o', '$e');
  }

  void write(String path, SpecDocument doc, {String? stamp}) => File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(_yaml(doc, stamp: stamp));

  SpecDocument edited(void Function(SpecDocument d) edit) {
    final d = SpecDocument()..loadJson(base.toJson());
    edit(d);
    return d;
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_merge_');
    repo = tmp.path;
    _git(repo, ['init', '-q']);
    _git(repo, ['config', 'user.email', 'test@example.com']);
    _git(repo, ['config', 'user.name', 'test']);
    _git(repo, ['config', 'commit.gpgsign', 'false']);
    _git(repo, ['config', 'tag.gpgsign', 'false']);
    final cut =
        jsonDecode(
              File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    base = SpecDocument()..loadJson(cut['blueprint'] as Map);
    docs = p.join(repo, 'docs');
    oursFile = p.join(docs, 'tom_uam.sbp.tomspecs.yaml');
    write(oursFile, base);
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'base']);
    _git(repo, ['tag', 'base']);
    theirs = p.join(repo, 'theirs');
    theirsFile = p.join(theirs, 'tom_uam.sbp.tomspecs.yaml');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<String> args([List<String> more = const []]) => [
    '--base-ref',
    'base:docs',
    '--ours',
    docs,
    '--theirs',
    theirs,
    ...more,
  ];

  test('a clean merge into ours from a git base: staged, the rendition '
      'regenerated, the report written', () async {
    write(
      oursFile,
      edited(
        (d) => d.setFormField('$_fre-1/FRED', 'description', 'Ours exports.'),
      ),
    );
    write(
      theirsFile,
      edited(
        (d) => d.setFormField('$_fre-2/FRED', 'description', 'Theirs adds.'),
      ),
    );
    final report = p.join(repo, 'merge.md');
    final stage = p.join(repo, 'stage');
    final (code, text, err) = await run(
      args([
        '--expected-revision',
        '$oursFile=${specDocumentRevision(File(oursFile).readAsStringSync())}',
        '--report',
        report,
        '--stage-folder',
        stage,
        '--json',
      ]),
    );
    expect(code, 0, reason: '$text$err');
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect(json['clean'], isTrue);
    final doc = (json['documents'] as Map)['tom_uam.sbp.tomspecs.yaml'] as Map;
    expect([
      for (final m in doc['merged'] as List) '${m['from']} ${m['field']}',
    ], unorderedEquals(['ours description', 'theirs description']));
    final merged = _read(oursFile);
    expect(merged.formField('$_fre-1/FRED', 'description'), 'Ours exports.');
    expect(merged.formField('$_fre-2/FRED', 'description'), 'Theirs adds.');
    expect(
      File(oursFile.replaceFirst('.yaml', '.md')).readAsStringSync(),
      contains('Theirs adds.'),
    );
    expect(File(report).readAsStringSync(), startsWith('# Merge Report'));
    expect(
      File(p.join(stage, 'tom_uam.sbp.tomspecs.yaml')).existsSync(),
      isTrue,
    );
  });

  test('a conflict: exit 1, the block in ours, base, ours and theirs in the '
      'answer and the report', () async {
    write(
      oursFile,
      edited((d) => d.setFormField('$_fre-1/FRED', 'description', 'Ours.')),
    );
    write(
      theirsFile,
      edited((d) => d.setFormField('$_fre-1/FRED', 'description', 'Theirs.')),
    );
    final report = p.join(repo, 'merge.md');
    final (code, text, _) = await run(args(['--report', report, '--json']));
    expect(code, 1);
    final json = jsonDecode(text) as Map<String, dynamic>;
    final c =
        (((json['documents'] as Map).values.single as Map)['conflicts'] as List)
                .single
            as Map;
    expect([c['id'], c['ours'], c['theirs']], ['X-1', 'Ours.', 'Theirs.']);
    expect(File(oursFile).readAsStringSync(), contains('X-1'));
    expect(File(report).readAsStringSync(), contains('| X-1 |'));
  });

  test('--out leaves ours as it is; --dry-run writes nothing', () async {
    write(
      theirsFile,
      edited((d) => d.setFormField('$_fre-1/FRED', 'description', 'Theirs.')),
    );
    final before = File(oursFile).readAsStringSync();
    final (code, text, _) = await run(args(['--dry-run']));
    expect(code, 0);
    expect(text, contains('dry run, nothing written'));
    expect(File(oursFile).readAsStringSync(), before);
    final out = p.join(repo, 'merged');
    final (code2, _, err2) = await run(args(['--out', out]));
    expect(code2, 0, reason: err2);
    expect(File(oursFile).readAsStringSync(), before);
    expect(
      _read(
        p.join(out, 'tom_uam.sbp.tomspecs.yaml'),
      ).formField('$_fre-1/FRED', 'description'),
      'Theirs.',
    );
    expect(File(p.join(out, 'tom_uam.sbp.tomspecs.md')).existsSync(), isTrue);
  });

  test('fragments of ours are written back to their files; an older stamp '
      'is kept', () async {
    // a: the root's own text; b: the requirements, stamped 1.18.
    final a = SpecDocument()..setContent('SBP/content', 'The cut.');
    final b = SpecDocument()..loadJson(base.toJson());
    File(oursFile).deleteSync();
    final fa = p.join(docs, 'a.sbp.tomspecs.yaml');
    final fb = p.join(docs, 'b.sbp.tomspecs.yaml');
    write(fa, a);
    write(fb, b, stamp: '1.18');
    write(
      theirsFile,
      edited((d) => d.setFormField('$_fre-1/FRED', 'description', 'Theirs.')),
    );
    final aBefore = File(fa).readAsStringSync();
    final (code, text, err) = await run(args(['--json']));
    expect(code, 0, reason: '$text$err');
    expect(_read(fb).formField('$_fre-1/FRED', 'description'), 'Theirs.');
    expect(
      SpecDocumentYaml.decode(File(fb).readAsStringSync(), _tree).modelVersion,
      '1.18',
    );
    expect(_read(fb).content('SBP/content'), isNull);
    expect(File(fa).readAsStringSync(), aBefore);
    expect((jsonDecode(text) as Map)['written'], isNot(contains(fa)));
  });

  test('refusals: a missing ref, a stale revision, a rendition, ours at a '
      'ref without --out', () async {
    write(theirsFile, base);
    final (c1, t1, e1) = await run([
      '--base-ref',
      'nosuchtag:docs',
      '--ours',
      docs,
      '--theirs',
      theirs,
      '--json',
    ]);
    expect(c1, 2, reason: e1);
    expect(t1, isNotEmpty, reason: e1);
    final refused = (jsonDecode(t1) as Map)['refused'] as Map;
    expect([refused['code'], refused['ref']], ['refMissing', 'nosuchtag']);
    final (c2, t2, _) = await run(
      args(['--expected-revision', '$oursFile=stale', '--json']),
    );
    expect(c2, 2);
    expect(
      ((jsonDecode(t2) as Map)['refused'] as Map)['code'],
      'revisionConflict',
    );
    File(oursFile.replaceFirst('.yaml', '.md')).writeAsStringSync('# x\n');
    expect(
      (await run([
        '--base-ref',
        'base:docs',
        '--ours',
        oursFile.replaceFirst('.yaml', '.md'),
        '--theirs',
        theirs,
      ])).$1,
      2,
    );
    expect(
      (await run([
        '--base-ref',
        'base:docs',
        '--ours-ref',
        'base:docs',
        '--theirs',
        theirs,
      ])).$1,
      2,
    );
  });
}
