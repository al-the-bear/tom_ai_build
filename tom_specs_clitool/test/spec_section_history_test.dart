/// `tomspecs :spec-section-history` (`lib/src/spec_release_cli.dart`): one
/// section's history through a release from its round change reports
/// (`tom_specs_release_cycles.md` §RCY-MRK-RND). The release lives in a
/// temporary git repository and has three review rounds, each ended with
/// `tomspecs :spec-round-end` and committed: round 1 changes FRE-REQU-1,
/// round 2 moves FRE-REQU-2 before it and changes FRE-REQU-2, round 3
/// changes FRE-REQU-1 again. The documents are the Tom UAM requirements cut
/// of the conformance corpus and the release document of its release tier.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/bundled_schemas.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _prmRoot = 'D14ProductReleaseManagement';
const _fre =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST';
const _at = '2027-03-01T10:00+01:00';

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

void _git(String dir, List<String> args) {
  final r = Process.runSync('git', args, workingDirectory: dir);
  if (r.exitCode != 0) throw StateError('git $args: ${r.stderr}');
}

String _head(String dir) =>
    (Process.runSync('git', ['rev-parse', 'HEAD'], workingDirectory: dir).stdout
            as String)
        .trim();

SpecChangeWriter _writer(SpecDocument doc, String item) => SpecChangeWriter(
  doc,
  SpecChangeContext([item], author: 'alice', at: _at),
  model: somSpecModel,
  schemas: tomSpecsSchemaResolver(),
);

void main() {
  late Directory tmp;
  late String repo, release, sbpFile;
  final ends = <String>[];

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecSectionHistory(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  /// One review round: [edit] the Blueprint, end the round into
  /// `phase3/03_review_<n>`, commit.
  Future<void> round(int n, void Function(SpecDocument sbp) edit) async {
    final start = _head(repo);
    final sbp = _read(sbpFile, _sbpRoot);
    edit(sbp);
    File(sbpFile).writeAsStringSync(_yaml(sbp, _sbpRoot));
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecRoundEnd(
      [
        '--release',
        release,
        '--from-commit',
        start,
        '--out',
        p.join(release, 'phase3', '03_review_$n'),
        '--round',
        '$n',
      ],
      out: o,
      err: e,
    );
    expect(code, 0, reason: '$o$e');
    ends.add(start);
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'round $n']);
  }

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('spec_section_history_');
    repo = tmp.path;
    _git(repo, ['init', '-q']);
    _git(repo, ['config', 'user.email', 'test@example.com']);
    _git(repo, ['config', 'user.name', 'test']);
    release = p.join(repo, 'releases', '1.1.0');
    final docs = p.join(release, 'documents');
    Directory(docs).createSync(recursive: true);
    final cut =
        jsonDecode(
              File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    sbpFile = p.join(docs, 'tom_uam.sbp.tomspecs.yaml');
    File(sbpFile).writeAsStringSync(
      _yaml(SpecDocument()..loadJson(cut['blueprint'] as Map), _sbpRoot),
    );
    File(p.join(release, 'tom_uam.prm.tomspecs.yaml')).writeAsStringSync(
      _yaml(
        _read('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot),
        _prmRoot,
      ),
    );
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'release start']);

    await round(1, (sbp) {
      _writer(
        sbp,
        'CHI-ITEM-1',
      ).setFormField('$_fre-1/FRED', 'description', 'Exports the tenant.');
    });
    await round(2, (sbp) {
      _writer(sbp, 'CHI-ITEM-2').moveListItem(somSpecModel, '$_fre-2', 0);
      _writer(
        sbp,
        'CHI-ITEM-2',
      ).setFormField('$_fre-1/FREV', 'fitCriterion', 'Measured weekly.');
    });
    await round(3, (sbp) {
      _writer(sbp, 'CHI-ITEM-1').setFormField(
        '$_fre-2/FRED',
        'description',
        'Exports the tenant, signed.',
      );
    });
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  String out(String name) => p.join(tmp.path, 'cache', name);

  test('a moved section (FRE-REQU-1\'s description): its two rounds, found '
      'by its chain', () async {
    final file = out('fre1.md');
    final (code, stdoutText, err) = await run([
      '--release',
      release,
      '--section',
      '$_fre-2/FRED',
      '--out',
      file,
      '--json',
    ]);
    expect(code, 0, reason: err);
    final json = jsonDecode(stdoutText) as Map<String, dynamic>;
    expect(json['written'], file);
    expect(json['newestCommit'], ends.last);
    expect(
      [for (final r in json['rounds'] as List) r['round']],
      ['round-1', 'round-3'],
    );
    final md = File(file).readAsStringSync();
    expect(md, startsWith('# <!--[SECTION-HISTORY]--> Section History: '));
    expect(md, contains('NewestCommit: ${ends.last}\n'));
    expect(
      md,
      contains(
        'Reports: round-1 (phase3/03_review_1/round-1.change-report.md), '
        'round-2 (phase3/03_review_2/round-2.change-report.md), '
        'round-3 (phase3/03_review_3/round-3.change-report.md)\n',
      ),
    );
    expect(md, contains('{#CHI-ITEM-1}'));
  });

  test('the position another item holds now (FRE-REQU-2\'s fit criterion): '
      'that item\'s history', () async {
    final file = out('fre2.md');
    final (code, stdoutText, err) = await run([
      '--release',
      release,
      '--section',
      '$_fre-1/FREV',
      '--out',
      file,
      '--json',
    ]);
    expect(code, 0, reason: err);
    final json = jsonDecode(stdoutText) as Map<String, dynamic>;
    expect(
      json['chain'],
      endsWith('FRE-REQU-LST > FRE-REQU-TENANT-FEATURES > FREV'),
    );
    expect([for (final r in json['rounds'] as List) r['round']], ['round-2']);
    // Its description was never changed; FRE-REQU-1's, which held this
    // path in round 1, is not its history.
    final (code2, text2, _) = await run([
      '--release',
      release,
      '--section',
      '$_fre-1/FRED',
      '--out',
      out('fre2-fred.md'),
    ]);
    expect(code2, 0);
    expect(text2, startsWith('noHistory: '));
    // Asked with the reports alone (no documents, so no chain), the path
    // finds the section that held it.
    final reports = [
      for (final n in [1, 2, 3])
        p.join(release, 'phase3', '03_review_$n', 'round-$n.change-report.md'),
    ];
    final (code3, text3, _) = await run([
      for (final r in reports) ...['--reports', r],
      '--section',
      '$_fre-1/FRED',
      '--out',
      out('by-path.md'),
      '--json',
    ]);
    expect(code3, 0);
    expect(
      (jsonDecode(text3) as Map)['chain'],
      endsWith('FRE-REQU-TENANT-LIFECYCLE > FRED'),
    );
  });

  test('given reports are ordered by their end commits', () async {
    final file = out('given.md');
    final reports = [
      for (final n in [3, 1, 2])
        p.join(release, 'phase3', '03_review_$n', 'round-$n.change-report.md'),
    ];
    final (code, stdoutText, err) = await run([
      '--release',
      release,
      for (final r in reports) ...['--reports', r],
      '--section',
      '$_fre-2/FRED',
      '--out',
      file,
      '--json',
    ]);
    expect(code, 0, reason: err);
    final json = jsonDecode(stdoutText) as Map<String, dynamic>;
    expect(
      [for (final r in json['reports'] as List) p.basename(r)],
      [
        'round-1.change-report.md',
        'round-2.change-report.md',
        'round-3.change-report.md',
      ],
    );
  });

  test('--if-stale: fresh while no report is newer, written after', () async {
    final file = out('stale.md');
    final args = [
      '--release',
      release,
      '--section',
      '$_fre-2/FRED',
      '--out',
      file,
      '--if-stale',
    ];
    expect((await run(args)).$1, 0);
    expect(File(file).existsSync(), isTrue);
    final (code, text, _) = await run(args);
    expect(code, 0);
    expect(text, startsWith('fresh: '));
    // A report newer than the file: written again.
    File(file).setLastModifiedSync(DateTime(2020));
    final (again, text2, _) = await run(args);
    expect(again, 0);
    expect(text2, contains('section history of'));
    expect(File(file).lastModifiedSync().year, isNot(2020));
  });

  test('a section no round changed: noHistory, nothing written', () async {
    final file = out('none.md');
    final (code, text, _) = await run([
      '--release',
      release,
      '--section',
      'SBP/introductionAndScope',
      '--out',
      file,
    ]);
    expect(code, 0);
    expect(text, startsWith('noHistory: '));
    expect(File(file).existsSync(), isFalse);
  });

  test('a report that does not read is refused; usage errors', () async {
    final broken = p.join(tmp.path, 'broken.change-report.md');
    File(broken).writeAsStringSync('# Not a report\n');
    final (code, text, err) = await run([
      '--reports',
      broken,
      '--section',
      'SBP',
      '--out',
      out('x.md'),
      '--json',
    ]);
    expect(code, 2);
    expect(err, contains('refused: '));
    expect(
      ((jsonDecode(text) as Map)['refused'] as Map)['code'],
      'reportInvalid',
    );
    expect((await run(['--section', 'SBP', '--out', out('x.md')])).$1, 2);
    expect((await run(['--release', release, '--out', out('x.md')])).$1, 2);
  });
}
