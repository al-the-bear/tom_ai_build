/// `tomspecs :spec-round-end` (`lib/src/spec_release_cli.dart`): the end of
/// a review round of a release (`tom_specs_release_cycles.md` §RCY-MRK-RND)
/// — the round change report written into the step folder, then every
/// release change mark removed. The release folder lives in a temporary git
/// repository: the round start is a commit, the changes of the round are
/// made after it (marked through the runtime's change writer, and by hand).
/// The documents are the Tom UAM requirements cut of the conformance corpus
/// and the release document of its release tier (1.1.0, a minor in work).
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/bundled_schemas.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart'
    show specDocumentRevision;
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _rspRoot = 'D04RequirementsSpecification';
const _prmRoot = 'D14ProductReleaseManagement';
const _rel = 'PRM/release/content';
const _fre =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST';
const _rspAce =
    'RSP/functionalRequirements/FRE-REQU-LST-1/acceptanceCriteria/'
    'ACE-CRIT-LST';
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

String _gitOut(String dir, List<String> args) =>
    (Process.runSync('git', args, workingDirectory: dir).stdout as String)
        .trim();

/// The release document of the corpus with [fields] in its release part.
SpecDocument _prm([Map<String, String> fields = const {}]) {
  final doc = _read('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot);
  fields.forEach((k, v) => doc.setFormField(_rel, k, v));
  return doc;
}

SpecChangeWriter _writer(SpecDocument doc, [String item = 'CHI-ITEM-1']) =>
    SpecChangeWriter(
      doc,
      SpecChangeContext([item], author: 'alice', at: _at),
      model: somSpecModel,
      schemas: tomSpecsSchemaResolver(),
    );

void main() {
  late Directory tmp;
  late String repo, release, docs, step;

  /// The release folder 1.1.0 at the round start, committed: the cut's
  /// Blueprint (FRE-REQU-1 with a heading change id from an earlier round)
  /// and Requirements Specification, the release document [prm].
  void writeRelease({SpecDocument? prm, bool fragments = false}) {
    final cut =
        jsonDecode(
              File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final sbp = SpecDocument()..loadJson(cut['blueprint'] as Map);
    final rsp = SpecDocument()..loadJson(cut['rsp'] as Map);
    sbp.setChanges('$_fre-1', ['CHI-ITEM-2']);
    Directory(docs).createSync(recursive: true);
    if (fragments) {
      // The Blueprint's glossary is a fragment of its own.
      final glossary = SpecDocument()
        ..setContent(
          'SBP/glossaryAndAbbreviations/content',
          'The terms of Tom UAM.',
        );
      File(
        '$docs/tom_uam.sbp.glossary.tomspecs.yaml',
      ).writeAsStringSync(_yaml(glossary, _sbpRoot));
    }
    File(
      '$docs/tom_uam.sbp.tomspecs.yaml',
    ).writeAsStringSync(_yaml(sbp, _sbpRoot));
    File(
      '$docs/tom_uam.rsp.tomspecs.yaml',
    ).writeAsStringSync(_yaml(rsp, _rspRoot));
    File(
      '$release/tom_uam.prm.tomspecs.yaml',
    ).writeAsStringSync(_yaml(prm ?? _prm(), _prmRoot));
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'round start']);
  }

  /// Writes [doc] over the document [name] of `documents/`.
  void put(String name, SpecDocument doc, String root) =>
      File('$docs/$name').writeAsStringSync(_yaml(doc, root));

  /// The round's changes: in the Blueprint, FRE-REQU-1's description marked
  /// for CHI-ITEM-1, a reviewer's proposal on its content, FRE-REQU-2's fit
  /// criterion changed by hand; in the Requirements Specification, an
  /// acceptance criterion removed through the writer and one added by hand.
  void makeChanges() {
    final sbp = _read('$docs/tom_uam.sbp.tomspecs.yaml', _sbpRoot);
    _writer(sbp).setFormField(
      '$_fre-1/FRED',
      'description',
      'Exports the tenant, signed.',
    );
    final content = sbp.content('$_fre-1/content') ?? '';
    sbp.setContent('$_fre-1/content', '$content{++ Proposed. ++}');
    sbp.setFormField('$_fre-2/FREV', 'fitCriterion', 'Changed by hand.');
    put('tom_uam.sbp.tomspecs.yaml', sbp, _sbpRoot);

    final rsp = _read('$docs/tom_uam.rsp.tomspecs.yaml', _rspRoot);
    _writer(rsp, 'CHI-ITEM-2').removeListItem('$_rspAce-12');
    final added = rsp.addListItem(_rspAce, sectionId: 'ACE-CRIT-90');
    rsp.setFormField('$added/content', 'given', 'a hand-written criterion');
    put('tom_uam.rsp.tomspecs.yaml', rsp, _rspRoot);
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_round_end_');
    repo = tmp.path;
    release = '$repo/releases/1.1.0';
    docs = '$release/documents';
    step = '$release/phase2_solution_blueprint/03_review';
    Directory(release).createSync(recursive: true);
    _git(repo, ['init', '-q']);
    _git(repo, ['config', 'user.email', 'test@example.org']);
    _git(repo, ['config', 'user.name', 'test']);
    _git(repo, ['config', 'commit.gpgsign', 'false']);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(int, String, String)> run(
    List<String> args, {
    SpecReleaseStageHook? onStaged,
  }) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecRoundEnd(
      args,
      out: o,
      err: e,
      onStaged: onStaged,
    );
    return (code, '$o', '$e');
  }

  String start() => _gitOut(repo, ['rev-parse', 'HEAD']);

  List<String> args(String from, [List<String> more = const []]) => [
    '--release',
    release,
    '--from-commit',
    from,
    '--out',
    step,
    '--round',
    '2',
    ...more,
  ];

  String reportFile() => '$step/round-2.change-report.md';

  /// The report's embedded value.
  Map<String, Object?> data(String report) {
    final block = report.substring(report.indexOf('<!--[CHANGES]-->'));
    final body = block.substring(block.indexOf('```yaml\n') + 8);
    final yaml = body.substring(0, body.lastIndexOf('\n```'));
    return (parseEmbeddedYaml(yaml).value as Map).cast<String, Object?>();
  }

  List<DocSpecsViolation> validate(String report) => DocSpecsValidator(
    DocSpecsSchema.fromYamlText(
      tomSpecsBundledDocSpecsSchemas['change-report/1.0']!,
    ),
    schemas: tomSpecsSchemaResolver(),
  ).validateMarkdown(report);

  group('the release document in the round', () {
    test('its marked changes are reported and its marks removed', () async {
      writeRelease();
      final from = start();
      // The intent round writes the change item's intended effect.
      final prmFile = '$release/tom_uam.prm.tomspecs.yaml';
      final prm = _read(prmFile, _prmRoot);
      _writer(prm).setFormField(
        'PRM/CHI-ITEM-LST-1/content',
        'intendedEffect',
        'Exports are signed.',
      );
      File(prmFile).writeAsStringSync(_yaml(prm, _prmRoot));
      _git(repo, ['commit', '-q', '-am', 'the intent round']);

      final (code, out, err) = await run(args(from));
      expect(code, 0, reason: '$out$err');
      expect(out, contains('MARKS    tom_uam.prm.tomspecs.yaml'));
      final changes =
          (data(File(reportFile()).readAsStringSync())['changes'] as List)
              .cast<Map>();
      final intent = changes.firstWhere(
        (c) =>
            c['document'] == 'tom_uam.prm.tomspecs.yaml' &&
            c['field'] == 'intendedEffect',
      );
      expect(intent['path'], 'PRM/CHI-ITEM-LST-1/content');
      expect(intent['unattributed'], false);
      expect(intent['changeItems'], ['CHI-ITEM-1']);

      // The PRM's change is kept, its mark gone.
      final after = _read(prmFile, _prmRoot);
      expect(
        after.formField('PRM/CHI-ITEM-LST-1/content', 'intendedEffect'),
        'Exports are signed.',
      );
    });
  });

  group('a round with marked and unmarked changes', () {
    late String from;
    setUp(() {
      writeRelease();
      from = start();
      makeChanges();
      _git(repo, ['commit', '-q', '-am', 'the round']);
    });

    test('writes the report, records the hand edits, removes the marks and '
        'keeps the heading ids and the proposals', () async {
      final (code, out, err) = await run(args(from));
      expect(code, 0, reason: '$out$err');
      expect(out, contains('round-end:'));
      expect(out, contains('UNMARKED'));

      final report = File(reportFile()).readAsStringSync();
      expect(report, startsWith('<!-- docspec: change-report/1.0 -->\n'));
      expect(validate(report), isEmpty);
      expect(report, contains('FromCommit: $from'));
      expect(report, contains('ToCommit: ${start()}'));
      expect(report, contains('Round: round-2'));
      expect(report, contains('Step: 03_review'));
      // The section as it stood and stands, its marker and heading ids.
      expect(report, contains('{#CHI-ITEM-1}'));
      expect(report, contains('<!--[FRED] changes="CHI-ITEM-1"-->'));

      final d = data(report);
      expect(d['kind'], 'round');
      expect(d['product'], 'tom_uam');
      expect(d['version'], '1.1.0');
      final changes = (d['changes'] as List).cast<Map>();
      Map find(String what, String path, [String? field]) => changes.firstWhere(
        (c) =>
            c['what'] == what &&
            c['path'] == path &&
            (field == null || c['field'] == field),
      );
      final marked = find('formField', '$_fre-1/FRED', 'description');
      expect(marked['unattributed'], false);
      expect(marked['changeItems'], ['CHI-ITEM-1']);
      final hand = find('formField', '$_fre-2/FREV', 'fitCriterion');
      expect(hand['unattributed'], true);
      expect(hand['changeItems'], isEmpty);
      final removed = find('item', '$_rspAce-12');
      expect(removed['kind'], 'removed');
      expect(removed['unattributed'], false);
      expect(removed['changeItems'], ['CHI-ITEM-2']);
      final addedByHand = changes.firstWhere(
        (c) => c['what'] == 'item' && c['sectionId'] == 'ACE-CRIT-90',
      );
      expect(addedByHand['kind'], 'added');
      expect(addedByHand['unattributed'], true);
      // The proposal is review state: no change of the specification.
      expect(changes.where((c) => c['path'] == '$_fre-1/content'), isEmpty);
      expect((d['summary'] as Map)['unattributed'], 2);

      // The marks are gone, their changes kept; ids and proposals stay.
      final sbp = _read('$docs/tom_uam.sbp.tomspecs.yaml', _sbpRoot);
      expect(
        sbp.formField('$_fre-1/FRED', 'description'),
        'Exports the tenant, signed.',
      );
      expect(sbp.changes('$_fre-1'), ['CHI-ITEM-2']);
      expect(sbp.changes('$_fre-1/FRED'), ['CHI-ITEM-1']);
      expect(sbp.content('$_fre-1/content'), contains('{++ Proposed. ++}'));
      final rsp = _read('$docs/tom_uam.rsp.tomspecs.yaml', _rspRoot);
      expect(rsp.changes(_rspAce), ['CHI-ITEM-2']);
      final md = File('$docs/tom_uam.sbp.tomspecs.md').readAsStringSync();
      expect(md, isNot(contains('{#CHI-ITEM-1}')));
      expect(md, contains('<!--[FRED] changes="CHI-ITEM-1"-->'));
      // Nothing staged is left behind.
      expect(
        Directory(
          docs,
        ).listSync().where((f) => p.basename(f.path).startsWith('.')),
        isEmpty,
      );
    });

    test('--json prints the result; a second run is refused', () async {
      final (code, out, err) = await run(args(from, ['--json']));
      expect(code, 0, reason: '$out$err');
      final json = jsonDecode(out) as Map<String, dynamic>;
      expect(json['round'], 'round-2');
      expect(json['unattributed'], 2);
      expect(json['written'], contains(reportFile()));
      expect((json['removed'] as Map).keys, ['tom_uam.sbp.tomspecs.yaml']);

      final (code2, out2, _) = await run(args(from, ['--json']));
      expect(code2, 2);
      expect((jsonDecode(out2) as Map)['refused']['code'], 'reportExists');
    });

    test('--report-only writes the report and removes nothing', () async {
      final before = File('$docs/tom_uam.sbp.tomspecs.yaml').readAsStringSync();
      final (code, out, err) = await run(args(from, ['--report-only']));
      expect(code, 0, reason: '$out$err');
      expect(File(reportFile()).existsSync(), isTrue);
      expect(
        File('$docs/tom_uam.sbp.tomspecs.yaml').readAsStringSync(),
        before,
      );
      expect(out, contains('marks kept'));
    });

    test('--dry-run writes nothing', () async {
      final before = File('$docs/tom_uam.sbp.tomspecs.yaml').readAsStringSync();
      final (code, out, err) = await run(args(from, ['--dry-run']));
      expect(code, 0, reason: '$out$err');
      expect(File(reportFile()).existsSync(), isFalse);
      expect(
        File('$docs/tom_uam.sbp.tomspecs.yaml').readAsStringSync(),
        before,
      );
    });

    test('--stage-folder keeps the staged copy; --expected-revision is '
        'checked', () async {
      final sbpFile = '$docs/tom_uam.sbp.tomspecs.yaml';
      final rev = specDocumentRevision(File(sbpFile).readAsStringSync());
      final (bad, badOut, _) = await run(
        args(from, [
          '--expected-revision',
          'tom_uam.sbp.tomspecs.yaml=0',
          '--json',
        ]),
      );
      expect(bad, 2);
      expect(
        (jsonDecode(badOut) as Map)['refused']['code'],
        'revisionConflict',
      );
      final stage = '${tmp.path}/stage';
      final staged = <String>[];
      final (code, out, err) = await run(
        args(from, [
          '--expected-revision',
          'tom_uam.sbp.tomspecs.yaml=$rev',
          '--stage-folder',
          stage,
        ]),
        onStaged: (s, t) => staged.add(t),
      );
      expect(code, 0, reason: '$out$err');
      expect(staged, [sbpFile]);
      expect(File('$stage/tom_uam.sbp.tomspecs.yaml').existsSync(), isTrue);
      expect(File('$stage/tom_uam.sbp.tomspecs.md').existsSync(), isTrue);
    });
  });

  test('a changed embedded entry is listed by its key', () async {
    writeRelease();
    final prmDoc = _prm();
    put('tom_uam.dep.tomspecs.yaml', prmDoc, _prmRoot);
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'round start']);
    final from = start();
    final doc = _read('$docs/tom_uam.dep.tomspecs.yaml', _prmRoot);
    const path = 'PRM/dependencyChanges/content';
    final deps = jsonDecode(jsonEncode(doc.embedded(path))) as List;
    (deps.first as Map)['status'] = 'blocked';
    _writer(doc).setEmbedded(path, deps);
    put('tom_uam.dep.tomspecs.yaml', doc, _prmRoot);

    final (code, out, err) = await run(args(from));
    expect(code, 0, reason: '$out$err');
    final report = File(reportFile()).readAsStringSync();
    expect(validate(report), isEmpty);
    final change = (data(report)['changes'] as List).cast<Map>().single;
    expect(change['what'], 'content');
    expect(change['unattributed'], false);
    expect(change['changeItems'], ['CHI-ITEM-1']);
    final embedded = (change['embedded'] as List).cast<Map>().single;
    expect(embedded['key'], 'DEP-1');
    expect(embedded['address'], 'DEPCH#DEP-1');
    expect(embedded['pointer'], '/status');
    expect(embedded['new'], 'blocked');
  });

  test("the dependency update's planning writes are listed apart, never "
      'unattributed (change-report/1.2)', () async {
    writeRelease();
    put('tom_uam.dep.tomspecs.yaml', _prm(), _prmRoot);
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'round start']);
    final from = start();
    final doc = _read('$docs/tom_uam.dep.tomspecs.yaml', _prmRoot);
    const path = 'PRM/dependencyChanges/content';
    final deps = jsonDecode(jsonEncode(doc.embedded(path))) as List;
    final spec = (deps.first as Map)['spec'] as Map;
    ((spec['generated'] as List).first as Map)['status'] = 'in-progress';
    spec['state'] = 'in-work';
    spec['plannedAvailability'] = '2027-03-20';
    // Written as the dependency update writes it: no mark.
    doc.setEmbedded(path, deps, model: somSpecModel);
    put('tom_uam.dep.tomspecs.yaml', doc, _prmRoot);

    final (code, out, err) = await run(args(from));
    expect(code, 0, reason: '$out$err');
    final report = File(reportFile()).readAsStringSync();
    expect(report, startsWith('<!-- docspec: change-report/1.2 -->\n'));
    expect(
      DocSpecsValidator(
        DocSpecsSchema.fromYamlText(
          tomSpecsBundledDocSpecsSchemas['change-report/1.2']!,
        ),
        schemas: tomSpecsSchemaResolver(),
      ).validateMarkdown(report),
      isEmpty,
    );
    expect(report, contains('## <!--[PLANNING]--> Planning Writes'));
    final d = data(report);
    expect(d['changes'], isEmpty);
    expect(d['summary'], {
      'changes': 0,
      'sections': 0,
      'unattributed': 0,
      'planningWrites': 3,
    });
    expect(
      [for (final w in (d['planningWrites'] as List).cast<Map>()) w['pointer']],
      ['/spec/generated', '/spec/state', '/spec/plannedAvailability'],
    );
  });

  test('fragments are compared assembled and written back to their own '
      'files', () async {
    writeRelease(fragments: true);
    final from = start();
    final glossary = _read(
      '$docs/tom_uam.sbp.glossary.tomspecs.yaml',
      _sbpRoot,
    );
    _writer(glossary).setContent(
      'SBP/glossaryAndAbbreviations/content',
      'The terms of Tom UAM and its partners.',
    );
    put('tom_uam.sbp.glossary.tomspecs.yaml', glossary, _sbpRoot);
    final main = File('$docs/tom_uam.sbp.tomspecs.yaml').readAsStringSync();

    final (code, out, err) = await run(args(from, ['--json']));
    expect(code, 0, reason: '$out$err');
    final json = jsonDecode(out) as Map<String, dynamic>;
    expect((json['removed'] as Map).keys, [
      'tom_uam.sbp.glossary.tomspecs.yaml',
    ]);
    final change = (json['changes'] as List).cast<Map>().single;
    expect(change['document'], 'tom_uam.sbp.glossary.tomspecs.yaml');
    expect(
      _read(
        '$docs/tom_uam.sbp.glossary.tomspecs.yaml',
        _sbpRoot,
      ).content('SBP/glossaryAndAbbreviations/content'),
      'The terms of Tom UAM and its partners.',
    );
    expect(File('$docs/tom_uam.sbp.tomspecs.yaml').readAsStringSync(), main);
  });

  test('the initial development writes its round report, attributing '
      'nothing', () async {
    writeRelease(prm: _prm({'kind': 'initial', 'base': ''}));
    final from = start();
    final sbp = _read('$docs/tom_uam.sbp.tomspecs.yaml', _sbpRoot);
    sbp.setFormField('$_fre-2/FREV', 'fitCriterion', 'Changed in review.');
    put('tom_uam.sbp.tomspecs.yaml', sbp, _sbpRoot);
    final (code, out, err) = await run(args(from, ['--json']));
    expect(code, 0, reason: '$out$err');
    final json = jsonDecode(out) as Map<String, dynamic>;
    expect(json['unattributed'], 0);
    expect((json['changes'] as List).single['unattributed'], false);
    expect(validate(File(reportFile()).readAsStringSync()), isEmpty);
  });

  group('refusals', () {
    Future<String> refused(List<String> a) async {
      final (code, out, err) = await run([...a, '--json']);
      expect(code, 2, reason: '$out$err');
      return ((jsonDecode(out) as Map)['refused'] as Map)['code'] as String;
    }

    test('a missing commit is named', () async {
      writeRelease();
      final (code, out, err) = await run(
        args('0000000000000000000000000000000000000000'),
      );
      expect(code, 2);
      expect(err, contains('0000000000000000000000000000000000000000'));
      expect(await refused(args('no-such-commit')), 'commitMissing');
    });

    test(
      'a release folder whose documents/ the commit does not hold',
      () async {
        File('$repo/README.md').writeAsStringSync('x\n');
        _git(repo, ['add', '-A']);
        _git(repo, ['commit', '-q', '-m', 'before']);
        final before = start();
        writeRelease();
        expect(await refused(args(before)), 'pathMissing');
      },
    );

    test('a release not in work', () async {
      writeRelease(prm: _prm({'status': 'planned'}));
      expect(await refused(args(start())), 'notInWork');
    });
  });
}
