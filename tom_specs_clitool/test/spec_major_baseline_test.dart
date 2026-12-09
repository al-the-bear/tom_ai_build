/// `tomspecs :spec-major-baseline` (`lib/src/spec_release_cli.dart`): the
/// history reset at a major and the clarification merge's worklist and
/// check. The fixture is tom_uam's major 2: the folder `releases/2.0.0`
/// (created from its base, in work) with its release document and two
/// documents (the Blueprint with a clarification-holding operation, the
/// requirements specification), and the previous major's last release
/// `releases/1.4.0`, released with the tag `v1.4.0` — all in a temporary
/// git repository whose first commit the tag names.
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
const _rspRoot = 'D04RequirementsSpecification';
const _prmRoot = 'D14ProductReleaseManagement';
const _rel = 'PRM/release/content';
const _ops =
    'SBP/informationAndDataModel/serverOperationRegistry/SVOPE-OPER-LST';
const _op = '$_ops-1';
const _crit = '$_op/examplesAndCriteria/FACRIT-CRIT-LST';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

String _yaml(SpecDocument doc, String root) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree(root),
  modelVersion: somSpecModel.modelVersionString,
);

SpecDocument _read(String file, String root) => SpecDocumentYaml.decode(
  File(file).readAsStringSync(),
  _tree(root),
).document;

/// [entries] (`(id, version, author, changeId)`) added to [doc]'s revision
/// list.
void _revisions(SpecDocument doc, List<(String, String, String, String)> e) {
  final list = revisionListPath(somSpecModel, doc)!;
  for (final (id, version, author, change) in e) {
    final item = doc.addListItem(list, sectionId: id);
    doc
      ..setFormField('$item/content', 'version', version)
      ..setFormField('$item/content', 'date', '2026-06-01')
      ..setFormField('$item/content', 'author', author)
      ..setFormField('$item/content', 'changeId', change);
  }
}

/// A release document: the corpus's, its release part rewritten.
SpecDocument _prm(String version, String kind, String status, String tag) {
  final prm = SpecDocumentYaml.decode(
    File('$_corpus/release/release.prm.tomspecs.yaml').readAsStringSync(),
    _tree(_prmRoot),
  ).document;
  prm
    ..setFormField(_rel, 'product', 'tom_uam')
    ..setFormField(_rel, 'version', version)
    ..setFormField(_rel, 'kind', kind)
    ..setFormField(_rel, 'status', status)
    ..setFormField(_rel, 'tag', tag);
  return prm;
}

/// The Blueprint of major 2: an operation with two clarifications on the
/// same `when` and one criterion without an origin.
SpecDocument _blueprint(String change) {
  final d = SpecDocument()
    ..addListItem(_ops, sectionId: 'SVOPE-OPER-PLACE')
    ..setFormField('$_op/content', 'operationName', 'placeOrder')
    ..setFormField('$_op/content', 'purpose', 'Places an order.');
  for (final (id, onWhen, outcome, origin) in [
    ('FACRIT-CRIT-1', 'an order is placed', 'it is stored', ''),
    (
      'FACRIT-CRIT-2',
      'an order of exactly the limit is placed',
      'it is accepted',
      '1.0.1:CHI-ITEM-1',
    ),
    (
      'FACRIT-CRIT-3',
      'an order of exactly the limit is placed',
      'no warning is shown',
      '1.2.1:CHI-ITEM-2',
    ),
  ]) {
    final c = d.addListItem(_crit, sectionId: id);
    d
      ..setFormField('$c/content', 'when', onWhen)
      ..setFormField('$c/content', 'then', outcome);
    if (origin.isNotEmpty) d.setFormField('$c/content', 'origin', origin);
  }
  _revisions(d, [
    ('RVENT-REVS-1', '1.0', 'alice', change),
    ('RVENT-REVS-2', '1.1', 'bob', change),
  ]);
  return d;
}

SpecDocument _requirements(String change) {
  final d = SpecDocument()..setContent('RSP/content', 'The requirements.');
  _revisions(d, [('RVENT-REVS-1', '1.0', 'carol', change)]);
  return d;
}

void main() {
  late Directory tmp;
  late String releases, major, previous, first, second;
  String sbpFile() => p.join(major, 'documents', 'tom_uam.sbp.tomspecs.yaml');
  String rspFile() => p.join(major, 'documents', 'tom_uam.rsp.tomspecs.yaml');
  String prmFile() => p.join(major, 'tom_uam.prm.tomspecs.yaml');

  String git(List<String> args) {
    final r = Process.runSync('git', args, workingDirectory: tmp.path);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return '${r.stdout}'.trim();
  }

  void write(String file, String text) {
    File(file)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  /// The major's folder, its revision entries naming [change].
  void writeMajor(String change, {String status = 'inWork'}) {
    final prm = _prm('2.0.0', 'major', status, '')
      ..setFormField(_rel, 'base', '1.4.0');
    _revisions(prm, [('RVENT-REVS-1', '1.0', 'dave', change)]);
    write(prmFile(), _yaml(prm, _prmRoot));
    write(sbpFile(), _yaml(_blueprint(change), _sbpRoot));
    write(rspFile(), _yaml(_requirements(change), _rspRoot));
  }

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecMajorBaseline(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  List<String> baseline() => [
    '--release',
    major,
    '--previous',
    previous,
    '--repo',
    tmp.path,
    '--date',
    '2026-12-09',
    '--json',
  ];

  Map<String, String> snapshot() => {
    for (final f in Directory(
      major,
    ).listSync(recursive: true).whereType<File>())
      f.path: f.readAsStringSync(),
  };

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_major_baseline_');
    releases = p.join(tmp.path, 'releases');
    major = p.join(releases, '2.0.0');
    previous = p.join(releases, '1.4.0');
    git(['init', '-q']);
    git(['config', 'user.email', 'test@example.com']);
    git(['config', 'user.name', 'Test']);
    write(
      p.join(previous, 'tom_uam.prm.tomspecs.yaml'),
      _yaml(_prm('1.4.0', 'minor', 'released', 'v1.4.0'), _prmRoot),
    );
    git(['add', '-A']);
    git(['commit', '-q', '-m', '1.4.0']);
    first = git(['rev-parse', 'HEAD']);
    git(['tag', 'v1.4.0']);
    write(p.join(tmp.path, 'later.txt'), 'after the tag');
    git(['add', '-A']);
    git(['commit', '-q', '-m', 'later']);
    second = git(['rev-parse', 'HEAD']);
    writeMajor(first);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('the baseline', () {
    test('every document: the baseline entry, the previous entries dropped, '
        'no change mark, the renditions written', () async {
      final (code, text, err) = await run(baseline());
      expect(code, 0, reason: err);
      final j = jsonDecode(text) as Map<String, dynamic>;
      expect(j['major'], 2);
      expect(j['tag'], 'v1.4.0');
      expect(j['deliveryRecord'], '../1.4.0/tom_uam.prm.tomspecs.yaml#DLR');
      expect(
        {
          for (final d in (j['documents'] as List).cast<Map>())
            d['name']: [d['status'], (d['dropped'] as List).length],
        },
        {
          'tom_uam.prm.tomspecs.yaml': ['written', 1],
          'tom_uam.rsp.tomspecs.yaml': ['written', 1],
          'tom_uam.sbp.tomspecs.yaml': ['written', 2],
        },
      );
      expect(j['written'], hasLength(6));
      for (final (file, root) in [
        (sbpFile(), _sbpRoot),
        (rspFile(), _rspRoot),
        (prmFile(), _prmRoot),
      ]) {
        final doc = _read(file, root);
        final list = revisionListPath(somSpecModel, doc)!;
        final items = doc.listItems(list);
        expect(items, hasLength(1), reason: file);
        expect(specItemIdOf(doc, items.single), 'RVENT-REVS-BASELINE-2');
        expect(doc.formField('${items.single}/content', 'changeId'), 'v1.4.0');
        expect(doc.formField('${items.single}/content', 'version'), '2.0.0');
        expect(doc.changesPaths, isEmpty, reason: file);
        expect(
          File(file.replaceFirst(RegExp(r'\.yaml$'), '.md')).existsSync(),
          isTrue,
        );
      }
      // The header follows the newest entry.
      expect(
        _read(
          sbpFile(),
          _sbpRoot,
        ).formField('SBP/documentControl/header/content', 'version'),
        '2.0.0',
      );
      // The clarifications stay: they are specification, not history.
      expect(
        _read(sbpFile(), _sbpRoot).formField('$_crit-2/content', 'origin'),
        '1.0.1:CHI-ITEM-1',
      );
    });

    test('idempotent: a second run leaves every document as it is', () async {
      expect((await run(baseline())).$1, 0);
      final before = snapshot();
      final (code, text, _) = await run(baseline());
      expect(code, 0);
      expect(
        {
          for (final d
              in ((jsonDecode(text) as Map)['documents'] as List).cast<Map>())
            d['status'],
        },
        {'unchanged'},
      );
      expect(snapshot(), before);
    });

    test('the consolidation report as the delivery record', () async {
      final report = p.join(releases, 'consolidation', 'major1.md');
      write(report, '# major 1');
      final (code, text, err) = await run([
        ...baseline(),
        '--consolidation',
        report,
        '--dry-run',
      ]);
      expect(code, 0, reason: err);
      final j = jsonDecode(text) as Map;
      expect(j['deliveryRecord'], '../consolidation/major1.md');
      expect(j['written'], isEmpty);
    });

    test('an entry not reachable at the tag refuses the whole write', () async {
      final before = snapshot();
      final sbp = _blueprint(first);
      final list = revisionListPath(somSpecModel, sbp)!;
      sbp.setFormField('$list-2/content', 'changeId', second);
      write(sbpFile(), _yaml(sbp, _sbpRoot));
      final changed = snapshot();
      expect(changed, isNot(before));
      final (code, text, _) = await run(baseline());
      expect(code, 2);
      final refused = (jsonDecode(text) as Map)['refused'] as Map;
      expect(refused['code'], 'unreachableRevision');
      expect(
        [
          for (final e in (refused['entries'] as List).cast<Map>())
            '${e['document']} ${e['id']} ${e['changeId']}',
        ],
        ['tom_uam.sbp.tomspecs.yaml RVENT-REVS-2 $second'],
      );
      expect(snapshot(), changed);
    });

    test('refused: a released --release', () async {
      writeMajor(first, status: 'released');
      final (c, text, _) = await run(baseline());
      expect(c, 2);
      expect(
        ((jsonDecode(text) as Map)['refused'] as Map)['code'],
        'releaseReleased',
      );
    });

    test('refused: a --release that is not a major', () async {
      write(prmFile(), _yaml(_prm('1.5.0', 'minor', 'inWork', ''), _prmRoot));
      final (c, text, _) = await run(baseline());
      expect(c, 2);
      expect(((jsonDecode(text) as Map)['refused'] as Map)['code'], 'notMajor');
    });

    test('refused: a --previous not released, without a tag, a tag git '
        'lacks', () async {
      Future<String> code(String status, String tag) async {
        write(
          p.join(previous, 'tom_uam.prm.tomspecs.yaml'),
          _yaml(_prm('1.4.0', 'minor', status, tag), _prmRoot),
        );
        final (c, text, _) = await run(baseline());
        expect(c, 2);
        return ((jsonDecode(text) as Map)['refused'] as Map)['code'] as String;
      }

      expect(await code('inWork', 'v1.4.0'), 'previousNotReleased');
      expect(await code('released', ''), 'previousNoTag');
      expect(await code('released', 'v9.9.9'), 'tagMissing');
    });

    test('refused: a document moved since it was read', () async {
      final (c, text, _) = await run([
        ...baseline(),
        '--expected-revision',
        'tom_uam.sbp.tomspecs.yaml=0000',
      ]);
      expect(c, 2);
      expect(
        ((jsonDecode(text) as Map)['refused'] as Map)['code'],
        'revisionConflict',
      );
    });

    test('a dry run writes nothing', () async {
      final before = snapshot();
      final (c, text, _) = await run([...baseline(), '--dry-run']);
      expect(c, 0);
      expect((jsonDecode(text) as Map)['written'], isEmpty);
      expect(snapshot(), before);
    });
  });

  group('the clarification merge', () {
    late String worklist, testsMap;
    setUp(() {
      worklist = p.join(major, 'clarifications.md');
      testsMap = p.join(tmp.path, 'tests_map.yaml');
      write(
        testsMap,
        'tests:\n'
        '  - test: test/limit_test.dart\n'
        '    sections: [FACRIT-CRIT-2]\n'
        '  - test: test/limit_warning_test.dart\n'
        '    sections: [FACRIT-CRIT-3]\n',
      );
    });

    List<String> args(String mode, String file) => [
      '--release',
      major,
      mode,
      file,
      '--tests-map',
      testsMap,
      '--json',
    ];

    test('the worklist: the item, its clarifications and tests, the '
        'overlap; it passes its schema', () async {
      final (code, text, err) = await run([
        ...args('--clarifications', worklist),
        '--change-item',
        'CHI-ITEM-7',
      ]);
      expect(code, 0, reason: err);
      final j = jsonDecode(text) as Map;
      final item = (j['items'] as List).single as Map;
      expect(item['sectionId'], 'SVOPE-OPER-PLACE');
      expect(item['mainText'], {
        'operationName': 'placeOrder',
        'purpose': 'Places an order.',
      });
      expect(
        [
          for (final c in (item['clarifications'] as List).cast<Map>())
            '${c['sectionId']} ${c['origin']} ${c['tests']}',
        ],
        [
          'FACRIT-CRIT-2 1.0.1:CHI-ITEM-1 [test/limit_test.dart]',
          'FACRIT-CRIT-3 1.2.1:CHI-ITEM-2 [test/limit_warning_test.dart]',
        ],
      );
      expect(item['overlaps'], [
        ['FACRIT-CRIT-2', 'FACRIT-CRIT-3'],
      ]);
      final md = File(worklist).readAsStringSync();
      expect(
        md,
        startsWith('<!-- docspec: $kClarificationWorklistDocSpec -->'),
      );
      expect(
        DocSpecsValidator(
          DocSpecsSchema.fromYamlText(
            tomSpecsBundledDocSpecsSchemas[kClarificationWorklistDocSpec]!,
          ),
          schemas: tomSpecsSchemaResolver(),
        ).validateMarkdown(md),
        isEmpty,
      );
    });

    test('the check: findings before the merge, none after it', () async {
      expect((await run(args('--clarifications', worklist))).$1, 0);
      final (c0, t0, _) = await run(args('--check-clarifications', worklist));
      expect(c0, 1);
      expect(
        {
          for (final f
              in ((jsonDecode(t0) as Map)['findings'] as List).cast<Map>())
            f['code'],
        },
        {'clarificationNotFolded'},
      );

      // The merge: the main text rewritten around FACRIT-CRIT-2, which takes
      // FACRIT-CRIT-3 in; FACRIT-CRIT-3's test moves to it.
      final sbp = _read(sbpFile(), _sbpRoot)
        ..setFormField(
          '$_op/content',
          'purpose',
          'Places an order; an order of exactly the limit is accepted '
              'without a warning.',
        )
        ..setFormField(
          '$_crit-2/content',
          'then',
          'it is accepted and no warning is shown',
        );
      sbp.removeListItem('$_crit-3');
      write(sbpFile(), _yaml(sbp, _sbpRoot));
      write(
        testsMap,
        'tests:\n'
        '  - test: test/limit_test.dart\n'
        '    sections: [FACRIT-CRIT-2]\n'
        '  - test: test/limit_warning_test.dart\n'
        '    sections: [FACRIT-CRIT-2]\n',
      );
      final (c1, t1, e1) = await run(args('--check-clarifications', worklist));
      expect(c1, 0, reason: '$t1 $e1');
      expect(
        [
          for (final x
              in ((jsonDecode(t1) as Map)['clarifications'] as List)
                  .cast<Map>())
            '${x['sectionId']} ${x['outcome']}',
        ],
        ['FACRIT-CRIT-2 folded', 'FACRIT-CRIT-3 combined'],
      );

      // A test left behind on the combined id is unmapped.
      write(
        testsMap,
        'tests:\n'
        '  - test: test/limit_test.dart\n'
        '    sections: [FACRIT-CRIT-2]\n'
        '  - test: test/limit_warning_test.dart\n'
        '    sections: [FACRIT-CRIT-3]\n',
      );
      final (c2, t2, _) = await run(args('--check-clarifications', worklist));
      expect(c2, 1);
      expect(
        [
          for (final f
              in ((jsonDecode(t2) as Map)['findings'] as List).cast<Map>())
            '${f['code']} ${f['test']}',
        ],
        ['clarificationTestUnmapped test/limit_warning_test.dart'],
      );
    });

    test('a clarification kept with a reason', () async {
      expect((await run(args('--clarifications', worklist))).$1, 0);
      final md = File(worklist)
          .readAsStringSync()
          .replaceAll('decision: fold', 'decision: kept')
          .replaceAll(
            RegExp('reason:.*'),
            'reason: the boundary is stated where the operation is used',
          );
      File(worklist).writeAsStringSync(md);
      final (c, t, e) = await run(args('--check-clarifications', worklist));
      expect(c, 0, reason: '$t $e');
    });

    test('usage: the modes do not mix', () async {
      expect(
        (await run([
          ...args('--clarifications', worklist),
          '--previous',
          previous,
        ])).$1,
        2,
      );
      expect((await run([...baseline(), '--tests-map', testsMap])).$1, 2);
    });
  });
}
