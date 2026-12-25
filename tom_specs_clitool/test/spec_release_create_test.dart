/// `tomspecs :spec-release-create` (`lib/src/spec_release_cli.dart`): a
/// release folder created from its base release's folder
/// (`tom_specs_release_cycles.md` §RCY-FLD-CRE). The base is built here from
/// the conformance corpus: the Tom UAM requirements cut (its Blueprint and
/// Requirements Specification, with heading change ids) and the release
/// document of the release tier, released, with open state to carry.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _rspRoot = 'D04RequirementsSpecification';
const _prmRoot = 'D14ProductReleaseManagement';
const _rel = 'PRM/release/content';
const _fre1 =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST-1';
const _rspFre1 = 'RSP/functionalRequirements/FRE-REQU-LST-1';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

String _yaml(SpecDocument doc, String root, {String? stamp}) =>
    SpecDocumentYaml.encode(
      document: doc,
      tree: _tree(root),
      modelVersion: stamp ?? somSpecModel.modelVersionString,
    );

SpecYamlContents _decode(String path, String root) =>
    SpecDocumentYaml.decode(File(path).readAsStringSync(), _tree(root));

/// The cut's Blueprint and Requirements Specification.
Map<String, SpecDocument> _cut() {
  final cut = jsonDecode(
    File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return {
    'SBP': SpecDocument()..loadJson(cut['blueprint'] as Map),
    'RSP': SpecDocument()..loadJson(cut['rsp'] as Map),
  };
}

/// The release tier's PRM (the minor 1.1.0 of tom_uam) with [fields] set in
/// its release part.
SpecDocument _prm(Map<String, String> fields) {
  final doc = _decode(
    '$_corpus/release/release.prm.tomspecs.yaml',
    _prmRoot,
  ).document;
  fields.forEach((k, v) => doc.setFormField(_rel, k, v));
  return doc;
}

/// Writes a release folder at [dir] holding [prm] as
/// `tom_uam.prm.tomspecs.yaml`.
void _releaseFolder(String dir, SpecDocument prm) {
  Directory(dir).createSync(recursive: true);
  File('$dir/tom_uam.prm.tomspecs.yaml')
      .writeAsStringSync(_yaml(prm, _prmRoot));
}

/// Every file below [dir] with its bytes, by relative path.
Map<String, String> _snapshot(String dir) => {
  for (final f
      in Directory(dir).listSync(recursive: true).whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
    p.relative(f.path, from: dir): base64Encode(f.readAsBytesSync()),
};

void main() {
  late Directory tmp;
  late String base, to;

  /// The base folder: the released 1.1.0 with the cut's documents (two
  /// heading change ids each), a stale rendition, a note, `checks/`,
  /// `sync/` and a step folder; its PRM with a second dependency change
  /// (completed) and a second synchronization point (agreed).
  void writeBase({String? sbpStamp, Map<String, String> fields = const {}}) {
    final cut = _cut();
    cut['SBP']!
      ..setChanges(_fre1, ['CHI-ITEM-1'])
      ..setChanges('SBP/introductionAndScope', ['1.0.1:CHI-ITEM-4']);
    cut['RSP']!.setChanges(_rspFre1, ['CHI-ITEM-1', 'CHI-ITEM-2']);
    final docs = '$base/documents';
    Directory(docs).createSync(recursive: true);
    File('$docs/tom_uam.sbp.tomspecs.yaml')
        .writeAsStringSync(_yaml(cut['SBP']!, _sbpRoot, stamp: sbpStamp));
    File('$docs/tom_uam.rsp.tomspecs.yaml')
        .writeAsStringSync(_yaml(cut['RSP']!, _rspRoot));
    File('$docs/tom_uam.sbp.tomspecs.md').writeAsStringSync('stale\n');
    File('$docs/notes.txt').writeAsStringSync('kept as it is\n');
    File('$base/checks/coverage_rows.yaml')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('rows: []\n');
    File('$base/sync/tom_core/agreed.md')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('# agreed\n');
    File('$base/quality/tests_map.yaml')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('tests: []\n');
    File('$base/impact/backlinks.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('{}\n');
    File('$base/impact/evaluation.md').writeAsStringSync('# the base\'s\n');
    File('$base/quality/evidence/gates/G5.1_x.gate.yaml')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('the base release\'s own record\n');
    File('$base/phase2_solution_blueprint/01_Draft/notes.md')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('a step folder\n');
    final prm = _prm({'status': 'released', ...fields});
    final dep = (prm.embedded('PRM/dependencyChanges/content') as List)
        .cast<Map<String, Object?>>()
        .single;
    prm.setEmbedded('PRM/dependencyChanges/content', [
      dep,
      {...dep, 'id': 'DEP-2', 'status': 'completed'},
    ], model: somSpecModel);
    final sync = prm.addListItem(
      'PRM/SYNPOI-SYNC-LST',
      sectionId: 'SYNPOI-SYNC-2',
    );
    for (final MapEntry(:key, :value) in {
      'partnerProduct': 'PRV-PROV-1',
      'position': 'beforeRelease',
      'state': 'agreed',
    }.entries) {
      prm.setFormField('$sync/content', key, value);
    }
    _releaseFolder(base, prm);
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_release_create_');
    base = '${tmp.path}/releases/1.1.0';
    to = '${tmp.path}/releases/1.2.0';
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(int, String, String)> run(
    List<String> args, {
    SpecReleaseStageHook? onStaged,
  }) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecReleaseCreate(
      args,
      out: o,
      err: e,
      onStaged: onStaged,
    );
    return (code, '$o', '$e');
  }

  List<String> minor([String version = '1.2.0']) => [
    '--to',
    to,
    '--version',
    version,
    '--kind',
    'minor',
    '--from',
    base,
  ];

  group('a minor from a released folder', () {
    setUp(writeBase);

    test('copies the documents stripped, regenerates the renditions, fills '
        'the PRM and carries the open state', () async {
      final before = _snapshot(base);
      final (code, out, err) = await run(minor());
      expect(code, 0, reason: '$out$err');
      expect(out, contains('created $to'));

      final sbp = _decode('$to/documents/tom_uam.sbp.tomspecs.yaml', _sbpRoot);
      final rsp = _decode('$to/documents/tom_uam.rsp.tomspecs.yaml', _rspRoot);
      expect(sbp.document.changesPaths, isEmpty);
      expect(rsp.document.changesPaths, isEmpty);
      expect(sbp.modelVersion, somSpecModel.modelVersionString);
      // Everything but the heading change ids is the base's.
      final baseSbp = _decode(
        '$base/documents/tom_uam.sbp.tomspecs.yaml',
        _sbpRoot,
      ).document.toJson()..remove('changes');
      expect(jsonEncode(sbp.document.toJson()), jsonEncode(baseSbp));

      final md = File('$to/documents/tom_uam.sbp.tomspecs.md')
          .readAsStringSync();
      expect(md, isNot('stale\n'));
      expect(md, isNot(contains('changes=')));
      expect(File('$to/documents/tom_uam.rsp.tomspecs.md').existsSync(), true);
      expect(
        File('$to/documents/notes.txt').readAsStringSync(),
        'kept as it is\n',
      );
      expect(File('$to/checks/coverage_rows.yaml').existsSync(), isTrue);
      expect(File('$to/sync/tom_core/agreed.md').existsSync(), isTrue);
      // The test mapping goes on to the next release; the gate evidence
      // stays the base's.
      expect(File('$to/quality/tests_map.yaml').existsSync(), isTrue);
      expect(Directory('$to/quality/evidence').existsSync(), isFalse);
      // So does the back-link index of the base's code; its evaluation stays.
      expect(File('$to/impact/backlinks.json').existsSync(), isTrue);
      expect(File('$to/impact/evaluation.md').existsSync(), isFalse);
      expect(Directory('$to/phase2_solution_blueprint').existsSync(), isFalse);

      final prm = _decode('$to/tom_uam.prm.tomspecs.yaml', _prmRoot).document;
      expect(File('$to/tom_uam.prm.tomspecs.md').existsSync(), isTrue);
      final release = SpecRelease.read(
        SpecDocumentSet(somSpecModel, {'tom_uam.prm.tomspecs.yaml': prm}),
      )!;
      expect(release.release.product, 'tom_uam');
      expect(release.release.version, '1.2.0');
      expect(release.release.kind, 'minor');
      expect(release.release.line, '1.x');
      expect(release.release.status, 'planned');
      expect(release.release.base, '1.1.0');
      expect(release.release.tag, isNull);
      expect(release.changeItems, isEmpty);
      expect([for (final d in release.dependencyChanges) d.id], ['DEP-1']);
      expect([for (final s in release.syncPoints) s.id], ['SYNPOI-SYNC-1']);
      expect([for (final v in release.providers) v.id], ['PRV-PROV-1']);

      // The base is never written, and no stage is left behind.
      expect(_snapshot(base), before);
      expect(
        Directory('${tmp.path}/releases')
            .listSync()
            .map((e) => p.basename(e.path))
            .toSet(),
        {'1.1.0', '1.2.0'},
      );
    });

    test('--json prints the result', () async {
      final (code, out, _) = await run([...minor(), '--json']);
      expect(code, 0);
      final json = jsonDecode(out) as Map<String, dynamic>;
      expect(json['prm'], 'tom_uam.prm.tomspecs.yaml');
      expect(json['dryRun'], isFalse);
      expect(json['carried'], {
        'dependencyChanges': ['DEP-1'],
        'synchronizationPoints': ['SYNPOI-SYNC-1'],
        'providers': ['PRV-PROV-1'],
      });
      expect(json['left'], {
        'dependencyChanges': ['DEP-2'],
        'synchronizationPoints': ['SYNPOI-SYNC-2'],
      });
      expect((json['stripped'] as Map).keys, [
        'tom_uam.rsp.tomspecs.yaml',
        'tom_uam.sbp.tomspecs.yaml',
      ]);
      expect(json['copied'], [
        'documents/notes.txt',
        'checks/coverage_rows.yaml',
        'sync/tom_core/agreed.md',
        'quality/tests_map.yaml',
        'impact/backlinks.json',
      ]);
    });

    test('--dry-run writes nothing', () async {
      final (code, out, _) = await run([...minor(), '--dry-run']);
      expect(code, 0);
      expect(out, contains('dry run, nothing written'));
      expect(Directory(to).existsSync(), isFalse);
      expect(Directory('${tmp.path}/releases').listSync().length, 1);
    });

    test('the folder is staged complete before it is renamed into place; '
        '--stage-folder keeps the stage', () async {
      final stage = '${tmp.path}/stage';
      late bool targetWhileStaged;
      late Set<String> staged;
      final (code, _, _) = await run(
        [...minor(), '--stage-folder', stage],
        onStaged: (s, t) {
          targetWhileStaged = Directory(t).existsSync();
          staged = _snapshot(s).keys.toSet();
        },
      );
      expect(code, 0);
      expect(targetWhileStaged, isFalse);
      expect(staged, _snapshot(to).keys.toSet());
      expect(_snapshot(stage), _snapshot(to));
    });

    test('a document of an older model stamp is written with the current '
        'one', () async {
      writeBase(sbpStamp: '1.18');
      final (code, _, err) = await run(minor());
      expect(code, 0, reason: err);
      expect(
        _decode(
          '$to/documents/tom_uam.sbp.tomspecs.yaml',
          _sbpRoot,
        ).modelVersion,
        somSpecModel.modelVersionString,
      );
    });

    test('a document of a newer model is refused', () async {
      writeBase(sbpStamp: '1.99');
      final (code, out, _) = await run([...minor(), '--json']);
      expect(code, 2);
      expect((jsonDecode(out) as Map)['refused']['code'], 'notEditable');
      expect(Directory(to).existsSync(), isFalse);
    });
  });

  test(
    'fragments are stripped and written back to the same fragments',
    () async {
      writeBase();
      final docs = '$base/documents';
      final sbp = _decode('$docs/tom_uam.sbp.tomspecs.yaml', _sbpRoot).document;
      // A second fragment of the Blueprint: its glossary, with a heading
      // change id of its own.
      const glossary = 'SBP/glossaryAndAbbreviations';
      final intro = SpecDocument()
        ..setContent('$glossary/content', 'The terms of Tom UAM.')
        ..setChanges(glossary, ['CHI-ITEM-3']);
      final rest = sbp;
      File('$docs/tom_uam.sbp.tomspecs.yaml')
          .writeAsStringSync(_yaml(rest, _sbpRoot));
      File('$docs/tom_uam.sbp.intro.tomspecs.yaml')
          .writeAsStringSync(_yaml(intro, _sbpRoot));
      final (code, out, err) = await run(minor());
      expect(code, 0, reason: '$out$err');
      for (final n in [
        'tom_uam.sbp.tomspecs.yaml',
        'tom_uam.sbp.intro.tomspecs.yaml',
      ]) {
        final d = _decode('$to/documents/$n', _sbpRoot).document;
        expect(d.changesPaths, isEmpty, reason: n);
        expect(
          File('$to/documents/${n.replaceAll('.yaml', '.md')}').existsSync(),
          isTrue,
        );
      }
      expect(
        _decode(
          '$to/documents/tom_uam.sbp.intro.tomspecs.yaml',
          _sbpRoot,
        ).document.content('$glossary/content'),
        'The terms of Tom UAM.',
      );
    },
  );

  group('the idea folder', () {
    setUp(() {
      writeBase();
      File('$base/ideas/first_idea.md')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('# The first major\'s idea\n');
    });

    test('a minor has none, its base\'s ideas/ is not copied', () async {
      final (code, out, err) = await run(minor());
      expect(code, 0, reason: '$out$err');
      expect(Directory('$to/ideas').existsSync(), isFalse);
    });

    test('a major has its own, empty but for its README; the base\'s idea '
        'documents stay in the base', () async {
      final (code, out, err) = await run([
        '--to',
        to,
        '--version',
        '2.0.0',
        '--kind',
        'major',
        '--from',
        base,
      ]);
      expect(code, 0, reason: '$out$err');
      final ideas = Directory('$to/ideas').listSync();
      expect([for (final f in ideas) p.basename(f.path)], ['README.md']);
      expect(
        File('$to/$kSpecIdeasReadme').readAsStringSync(),
        specIdeasReadme('tom_uam', '2.0.0'),
      );
      expect(File('$base/ideas/first_idea.md').existsSync(), isTrue);
    });
  });

  test('the initial development: an empty documents/, an idea folder and a '
      'PRM without a base', () async {
    final (code, out, err) = await run([
      '--to',
      to,
      '--version',
      '1.0.0',
      '--kind',
      'initial',
      '--product',
      'tom_uam',
    ]);
    expect(code, 0, reason: '$out$err');
    expect(Directory('$to/documents').listSync(), isEmpty);
    expect(File('$to/$kSpecIdeasReadme').existsSync(), isTrue);
    final prm = _decode('$to/tom_uam.prm.tomspecs.yaml', _prmRoot).document;
    expect(prm.formField(_rel, 'kind'), 'initial');
    expect(prm.formField(_rel, 'base'), isNull);
    expect(prm.formField(_rel, 'status'), 'planned');
    expect(prm.listItemCount('PRM/CHI-ITEM-LST'), 0);
    // Its first revision entry, dated today by the tool.
    expect(prm.listItemCount('PRM/RVENT-REVS-LST'), 1);
    expect(
      prm.formField('PRM/RVENT-REVS-LST-1/content', 'date'),
      DateTime.now().toIso8601String().substring(0, 10),
    );
    expect(
      prm.formField('PRM/RVENT-REVS-LST-1/content', 'author'),
      kReleaseFolderAuthor,
    );
  });

  test('--date and --author name the release document\'s first revision '
      'entry', () async {
    final (code, out, err) = await run([
      '--to',
      to,
      '--version',
      '1.0.0',
      '--kind',
      'initial',
      '--product',
      'tom_uam',
      '--date',
      '2027-01-15',
      '--author',
      'agent_release_master',
    ]);
    expect(code, 0, reason: '$out$err');
    final prm = _decode('$to/tom_uam.prm.tomspecs.yaml', _prmRoot).document;
    const form = 'PRM/RVENT-REVS-LST-1/content';
    expect(prm.itemSectionId('PRM/RVENT-REVS-LST-1'), 'RVENT-REVS-1');
    expect(prm.headline('PRM/RVENT-REVS-LST-1'), '1.0.0');
    expect(prm.formField(form, 'version'), '1.0.0');
    expect(prm.formField(form, 'date'), '2027-01-15');
    expect(prm.formField(form, 'author'), 'agent_release_master');
    expect(
      prm.formField(form, 'summary'),
      'The release document of tom_uam@1.0.0 (initial) created.',
    );
  });

  group('--releases: the line', () {
    late String releases;
    setUp(() {
      releases = '${tmp.path}/releases';
      _releaseFolder(
        '$releases/1.0.0',
        _prm({
          'version': '1.0.0',
          'kind': 'initial',
          'base': '',
          'status': 'released',
        }),
      );
      _releaseFolder('$releases/1.1.0', _prm({'status': 'inWork'}));
    });

    List<String> from100(String version, String kind) => [
      '--to',
      '${tmp.path}/new/$version',
      '--version',
      version,
      '--kind',
      kind,
      '--from',
      '$releases/1.0.0',
      '--releases',
      releases,
      '--json',
    ];

    test('an emergency from the production release beside a minor in '
        'work', () async {
      final (code, out, err) = await run(from100('1.0.1', 'emergency'));
      expect(code, 0, reason: '$out$err');
      expect(
        File('${tmp.path}/new/1.0.1/tom_uam.prm.tomspecs.yaml').existsSync(),
        isTrue,
      );
    });

    test('a second minor in work on the line is refused', () async {
      final (code, out, _) = await run(from100('1.2.0', 'minor'));
      expect(code, 2);
      expect((jsonDecode(out) as Map)['refused']['code'], 'lineInWork');
      expect(Directory('${tmp.path}/new/1.2.0').existsSync(), isFalse);
    });

    test('a version used already is refused', () async {
      final (code, out, _) = await run(from100('1.1.0', 'minor'));
      expect(code, 2);
      expect((jsonDecode(out) as Map)['refused']['code'], 'versionUsed');
    });
  });

  group('refusals: exit 2, nothing written', () {
    setUp(writeBase);

    Future<void> refused(List<String> args, String code) async {
      final before = _snapshot(tmp.path);
      final (exit, out, err) = await run([...args, '--json']);
      expect(exit, 2, reason: '$out$err');
      expect((jsonDecode(out) as Map)['refused']['code'], code);
      expect(err, contains('refused'));
      expect(_snapshot(tmp.path), before);
    }

    test('an existing --to', () async {
      Directory(to).createSync(recursive: true);
      await refused(minor(), 'targetExists');
    });
    test('a base not released', () async {
      writeBase(fields: {'status': 'inWork'});
      await refused(minor(), 'baseNotReleased');
    });
    test('a withdrawn base', () async {
      writeBase(fields: {'status': 'withdrawn'});
      await refused(minor(), 'baseNotReleased');
    });
    test('a version that is not semantic', () async {
      await refused(minor('1.2'), 'versionInvalid');
    });
    test('a version not above the base', () async {
      await refused(minor('1.1.0'), 'versionNotAbove');
    });
    test('a bump that does not fit the kind', () async {
      await refused(minor('1.1.1'), 'versionBump');
      await refused([
        '--to',
        to,
        '--version',
        '1.2.0',
        '--kind',
        'emergency',
        '--from',
        base,
      ], 'versionBump');
    });
    test('the initial development with a base', () async {
      await refused([
        '--to',
        to,
        '--version',
        '1.0.0',
        '--kind',
        'initial',
        '--from',
        base,
      ], 'initialWithBase');
    });
    test('another kind without a base', () async {
      await refused([
        '--to',
        to,
        '--version',
        '1.2.0',
        '--kind',
        'minor',
        '--product',
        'tom_uam',
      ], 'baseMissing');
    });
    test('an unknown kind', () async {
      await refused([
        '--to',
        to,
        '--version',
        '1.2.0',
        '--kind',
        'hotfix',
        '--from',
        base,
      ], 'kindInvalid');
    });
  });

  test('usage errors exit 2', () async {
    final (code, _, err) = await run(['--version', '1.2.0']);
    expect(code, 2);
    expect(err, contains('--to is required'));
    final (help, out, _) = await run(['--help']);
    expect(help, 0);
    expect(out, contains('Usage: tomspecs :spec-release-create'));
    expect(out, contains('--releases'));
  });
}
