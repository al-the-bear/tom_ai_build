/// `tomspecs :spec-release-report` (`lib/src/spec_release_cli.dart`): the
/// change report of a release (BP-9, `tom_specs_release_cycles.md`
/// §RCY-MRK-REP). A temporary git repository holds the base release 1.0.0
/// (released, tagged `tom_uam-1.0.0`, with extracts, IR, code and tests) and
/// the release 1.1.0 with two review rounds, each ended with
/// `tomspecs :spec-round-end` and committed, then one change made after the
/// last round (escaped). The documents are the Tom UAM requirements cut of
/// the conformance corpus and the release document of its release tier; the
/// extracts are the runtime's Demo fixture's.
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
const _tag = 'tom_uam-1.0.0';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';
final String _demo =
    '${Directory.current.path}/../tom_som_dart_runtime/test/fixtures/corpus';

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

/// The Demo fixture's extracts, by file name.
Map<String, String> _demoExtracts() {
  final model = SpecModel.fromJson(
    jsonDecode(File('$_demo/model.meta.json').readAsStringSync())
        as Map<String, dynamic>,
  );
  final demo = SpecDocument()
    ..loadJson(
      jsonDecode(File('$_demo/state.json').readAsStringSync())
          as Map<String, dynamic>,
    );
  final catalog = CodeSpecsAreaCatalog.fromJson({
    'areas': [
      {'code': 'CE-FM', 'part': 'form', 'canonicalId': 'Form'},
      {'code': 'CE-TX', 'part': 'text', 'canonicalId': 'Text'},
    ],
  });
  return {
    for (final x in CodeSpecsExtractor(
      model: model,
      document: demo,
      catalog: catalog,
    ).extractAll())
      '${x.fileStem}.yaml': x.toYaml(),
  };
}

List<DocSpecsViolation> _validate(String text, String schema) =>
    DocSpecsValidator(
      DocSpecsSchema.fromYamlText(tomSpecsBundledDocSpecsSchemas[schema]!),
      schemas: tomSpecsSchemaResolver(),
    ).validateMarkdown(text);

void main() {
  late Directory tmp;
  late String repo, base, release, sbpFile, prmFile;
  late String extracts, ir, code, tests;
  late String changedValue;

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final c = await runSpecReleaseReport(args, out: o, err: e);
    return (c, '$o', '$e');
  }

  Future<void> round(int n, void Function(SpecDocument sbp) edit) async {
    final start = _head(repo);
    final sbp = _read(sbpFile, _sbpRoot);
    edit(sbp);
    File(sbpFile).writeAsStringSync(_yaml(sbp, _sbpRoot));
    final o = StringBuffer(), e = StringBuffer();
    final c = await runSpecRoundEnd(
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
    expect(c, 0, reason: '$o$e');
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'round $n']);
  }

  void write(String path, String text) => File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('spec_release_report_');
    repo = tmp.path;
    _git(repo, ['init', '-q']);
    _git(repo, ['config', 'user.email', 'test@example.com']);
    _git(repo, ['config', 'user.name', 'test']);
    _git(repo, ['config', 'commit.gpgsign', 'false']);
    _git(repo, ['config', 'tag.gpgsign', 'false']);

    // The base release 1.0.0, released.
    base = p.join(repo, 'releases', '1.0.0');
    final cut =
        jsonDecode(
              File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final sbp = SpecDocument()..loadJson(cut['blueprint'] as Map);
    write(
      p.join(base, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
      _yaml(sbp, _sbpRoot),
    );
    final basePrm =
        _read('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot)
          ..setFormField('PRM/release/content', 'version', '1.0.0')
          ..setFormField('PRM/release/content', 'status', 'released')
          ..setFormField('PRM/release/content', 'base', '');
    write(p.join(base, 'tom_uam.prm.tomspecs.yaml'), _yaml(basePrm, _prmRoot));

    // The generated artefacts at the base.
    extracts = p.join(repo, 'generated', 'extracts');
    ir = p.join(repo, 'generated', 'irspecs');
    code = p.join(repo, 'app', 'lib');
    tests = p.join(repo, 'app', 'test');
    final xs = _demoExtracts();
    for (final MapEntry(:key, :value) in xs.entries) {
      write(p.join(extracts, key), value);
    }
    write(p.join(ir, 'CE-FM_form.ir.yaml'), 'forms:\n  - name: Order\n');
    write(
      p.join(code, 'order.dart'),
      [for (var i = 0; i < 30; i++) 'final a$i = $i;'].join('\n'),
    );
    write(p.join(code, 'unchanged.dart'), 'void main() {}\n');
    write(p.join(tests, 'order_test.dart'), 'void main() {}\n');
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'release 1.0.0']);
    _git(repo, ['tag', _tag]);

    // The release 1.1.0: a copy of the base's documents.
    release = p.join(repo, 'releases', '1.1.0');
    sbpFile = p.join(release, 'documents', 'tom_uam.sbp.tomspecs.yaml');
    write(sbpFile, _yaml(sbp, _sbpRoot));
    prmFile = p.join(release, 'tom_uam.prm.tomspecs.yaml');
    write(
      prmFile,
      _yaml(
        _read('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot),
        _prmRoot,
      ),
    );
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'release 1.1.0 start']);

    await round(1, (sbp) {
      _writer(
        sbp,
        'CHI-ITEM-1',
      ).setFormField('$_fre-1/FRED', 'description', 'Exports the tenant.');
    });
    await round(2, (sbp) {
      _writer(
        sbp,
        'CHI-ITEM-2',
      ).setFormField('$_fre-2/FREV', 'fitCriterion', 'Measured weekly.');
    });

    // After the last round: an edit no round report holds, and the
    // generated artefacts changed.
    final after = _read(
      sbpFile,
      _sbpRoot,
    )..setFormField('$_fre-2/FRED', 'description', 'Changed after the rounds.');
    File(sbpFile).writeAsStringSync(_yaml(after, _sbpRoot));
    final first = xs.keys.first;
    final entry = CodeSpecsExtract.fromYaml(xs[first]!).entries.first;
    changedValue = jsonEncode(entry.value);
    write(
      p.join(extracts, first),
      xs[first]!.replaceFirst(changedValue, jsonEncode('changed in 1.1.0')),
    );
    write(
      p.join(ir, 'CE-FM_form.ir.yaml'),
      'forms:\n  - name: Order\n  - name: Invoice\n',
    );
    write(
      p.join(code, 'order.dart'),
      [for (var i = 0; i < 30; i++) 'final b$i = $i;'].join('\n'),
    );
    write(p.join(tests, 'invoice_test.dart'), 'void main() {}\n');
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'after the rounds']);
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  List<String> args(String out, [List<String> more = const []]) => [
    '--release',
    release,
    '--base',
    base,
    '--out',
    out,
    ...more,
  ];

  test('the report: the rounds in order, base to release, the escaped '
      'change, the generated artefacts, the index; the PRM names it', () async {
    final out = p.join(release, 'change_report');
    final (c, text, err) = await run(
      args(out, [
        '--prm',
        prmFile,
        '--base-ref',
        _tag,
        '--extracts',
        extracts,
        '--ir',
        ir,
        '--code',
        code,
        '--tests',
        tests,
        '--max-diff-lines',
        '10',
        '--json',
      ]),
    );
    expect(c, 1, reason: '$text$err');
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect(json['rounds'], [
      'rounds/01_round-1.change-report.md',
      'rounds/02_round-2.change-report.md',
    ]);
    expect(json['files'], [
      'rounds/01_round-1.change-report.md',
      'rounds/02_round-2.change-report.md',
      'base-to-release.change-report.md',
      'generated-artefacts.md',
      'index.md',
    ]);
    final escaped = (json['completeness'] as Map)['escaped'] as List;
    expect(
      [for (final x in escaped) '${x['path']} ${x['field']}'],
      ['$_fre-2/FRED description'],
    );
    expect(escaped.single['code'], 'escapedChange');

    // Copied as the rounds wrote them.
    expect(
      File(
        p.join(out, 'rounds', '01_round-1.change-report.md'),
      ).readAsStringSync(),
      File(
        p.join(release, 'phase3', '03_review_1', 'round-1.change-report.md'),
      ).readAsStringSync(),
    );
    final b2r = File(
      p.join(out, 'base-to-release.change-report.md'),
    ).readAsStringSync();
    expect(b2r, contains('Kind: base-to-release\n'));
    expect(b2r, contains('Base: 1.0.0\n'));
    // The release document is compared too: its release facts changed from
    // the base's (and are no escaped change: the release tools write them).
    expect(b2r, contains('document: tom_uam.prm.tomspecs.yaml'));
    expect(_validate(b2r, 'change-report/1.0'), isEmpty);
    final index = File(p.join(out, 'index.md')).readAsStringSync();
    expect(index, contains('Kind: release\n'));
    expect(index, contains('1 of '));
    expect(_validate(index, 'change-report/1.1'), isEmpty);
    expect(index, contains('- ir: 1 file(s), +1 -0 lines\n'));
    expect(index, contains('- tests: 1 file(s), +1 -0 lines\n'));

    final artefacts = File(
      p.join(out, 'generated-artefacts.md'),
    ).readAsStringSync();
    expect(artefacts, contains('From $_tag to HEAD.'));
    expect(artefacts, contains('1 change(s) of '));
    expect(artefacts, contains('- changed: '));
    expect(artefacts, contains('→ changed in 1.1.0'));
    expect(artefacts, contains('#### `app/lib/order.dart`'));
    expect(artefacts, contains('```diff\n'));
    expect(artefacts, contains('Cut after 10 of '));
    expect(artefacts, isNot(contains('unchanged.dart')));
    expect(artefacts, contains('#### `app/test/invoice_test.dart`'));

    // The PRM's delivery record names the index.
    expect(
      _read(
        prmFile,
        _prmRoot,
      ).formField('PRM/deliveryRecord/content', 'changeReport'),
      'change_report/index.md',
    );
    expect((json['written'] as List), contains(prmFile));

    // Again: the folder is not empty; with --overwrite the copied round
    // reports below --out are not read as rounds of the release.
    final (c2, _, err2) = await run(args(out, ['--json']));
    expect(c2, 2);
    expect(err2, contains('--overwrite'));
    final (c3, text3, _) = await run(args(out, ['--overwrite', '--json']));
    expect(c3, 1);
    final json3 = jsonDecode(text3) as Map<String, dynamic>;
    expect(json3['rounds'], hasLength(2));
    expect(
      (json3['artefacts'] as List).map((a) => '${a['part']} ${a['given']}'),
      ['extracts false', 'ir false', 'code false', 'tests false'],
    );
    expect(
      File(p.join(out, 'generated-artefacts.md')).readAsStringSync(),
      contains('Not given: no --code given.'),
    );
    expect(
      Directory(p.join(release, '.change_report.stage')).existsSync(),
      isFalse,
    );
  });

  test('the files carry one stamp, and a folder without change is followed '
      'by a blank line before the next heading (MD022)', () async {
    final out = p.join(tmp.path, 'stamps');
    final (c, text, err) = await run(
      args(out, ['--base-ref', _tag, '--code', base, '--code', code]),
    );
    expect(c, 1, reason: '$text$err');
    String stamp(String file) => RegExp(
      r'^<!-- docspec: (change-report/[0-9.]+) -->',
    ).firstMatch(File(p.join(out, file)).readAsStringSync())!.group(1)!;
    expect(stamp('index.md'), 'change-report/1.1');
    expect(stamp('base-to-release.change-report.md'), stamp('index.md'));
    final artefacts = File(
      p.join(out, 'generated-artefacts.md'),
    ).readAsLinesSync();
    expect(artefacts, contains('No change.'));
    for (var i = 1; i < artefacts.length; i++) {
      if (artefacts[i].startsWith('#')) {
        expect(
          artefacts[i - 1],
          isEmpty,
          reason: 'line ${i + 1} `${artefacts[i]}` needs a blank line above',
        );
      }
    }
  });

  test('an initial development: compared against nothing, not checked; '
      'part two from the empty tree', () async {
    final out = p.join(tmp.path, 'initial');
    final (c, text, err) = await run([
      '--release',
      release,
      '--from-empty',
      '--out',
      out,
      '--reports',
      p.join(release, 'phase3', '03_review_1', 'round-1.change-report.md'),
      '--ir',
      ir,
      '--json',
    ]);
    expect(c, 0, reason: '$text$err');
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect((json['completeness'] as Map)['checked'], isFalse);
    expect(json['rounds'], ['rounds/01_round-1.change-report.md']);
    final b2r = File(
      p.join(out, 'base-to-release.change-report.md'),
    ).readAsStringSync();
    expect(_validate(b2r, 'change-report/1.0'), isEmpty);
    expect(b2r, contains('Base: -\n'));
    final artefacts = File(
      p.join(out, 'generated-artefacts.md'),
    ).readAsStringSync();
    expect(artefacts, contains('From nothing (an initial development)'));
    expect(artefacts, contains('1 file(s) changed, +3 -0 lines.'));
  });

  test('a rendition without its YAML of record is named as not covered, '
      'exit 1', () async {
    final out = p.join(tmp.path, 'not_covered');
    final orphan = File(p.join(release, 'documents', 'tom_uam.ifm.tomspecs.md'))
      ..writeAsStringSync('# A rendition without its YAML\n');
    addTearDown(orphan.deleteSync);
    final (c, text, err) = await run([
      '--release',
      release,
      '--from-empty',
      '--out',
      out,
      '--dry-run',
      '--json',
    ]);
    expect(c, 1, reason: '$text$err');
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect(json['notCovered'], [
      '${p.basename(release)}/documents/tom_uam.ifm.tomspecs.md',
    ]);
  });

  test('--dry-run writes nothing', () async {
    final out = p.join(tmp.path, 'dry');
    final (c, text, _) = await run(args(out, ['--dry-run']));
    expect(c, 1);
    expect(text, contains('dry run, nothing written'));
    expect(Directory(out).existsSync(), isFalse);
  });

  test('refusals: a base not released, part two without --base-ref, '
      'neither --base nor --from-empty', () async {
    final notReleased = p.join(tmp.path, 'not_released');
    Directory(p.join(notReleased, 'documents')).createSync(recursive: true);
    File(
      p.join(notReleased, 'tom_uam.prm.tomspecs.yaml'),
    ).writeAsStringSync(File(prmFile).readAsStringSync());
    final (c, text, _) = await run([
      '--release',
      release,
      '--base',
      notReleased,
      '--out',
      p.join(tmp.path, 'x'),
      '--json',
    ]);
    expect(c, 2);
    expect(
      ((jsonDecode(text) as Map)['refused'] as Map)['code'],
      'baseNotReleased',
    );
    expect((await run(args(p.join(tmp.path, 'y'), ['--ir', ir]))).$1, 2);
    expect(
      (await run(['--release', release, '--out', p.join(tmp.path, 'z')])).$1,
      2,
    );
  });
}
