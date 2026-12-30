// `tomspecs :spec-root-migrate`: a spec root in today's layout moved into
// `releases/<version>/`. The fixture (`test/fixtures/spec_root_today/`) is a
// spec root `shop/tom_specs/` — two documents with renditions, two phase
// folders with step folders, `gates/`, `quality/`, `checks/`, a README — and a
// `quest/` folder linking into it; each test copies it into a temporary git
// repository.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';
import 'package:tom_specs_clitool/src/validate_spec_cli.dart';

const _fixture = 'test/fixtures/spec_root_today';

void main() {
  late Directory tmp;
  late String repo, root, quest;

  String git(List<String> args) {
    final r = Process.runSync('git', args, workingDirectory: repo);
    if (r.exitCode != 0) fail('git ${args.join(' ')}: ${r.stderr}');
    return r.stdout as String;
  }

  void copyTree(String from, String to) {
    for (final f in Directory(from).listSync(recursive: true)) {
      final target = p.join(to, p.relative(f.path, from: from));
      if (f is Directory) {
        Directory(target).createSync(recursive: true);
      } else if (f is File) {
        File(target).parent.createSync(recursive: true);
        f.copySync(target);
      }
    }
  }

  void commitAll() {
    git(['add', '-A']);
    git(['commit', '-q', '-m', 'state']);
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_root_migrate_');
    repo = tmp.resolveSymbolicLinksSync();
    copyTree(_fixture, repo);
    git(['init', '-q']);
    git(['config', 'user.email', 'test@example.com']);
    git(['config', 'user.name', 'test']);
    commitAll();
    root = p.join(repo, 'shop', 'tom_specs');
    quest = p.join(repo, 'quest');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(int, String, String)> run(
    List<String> more, {
    SpecRootMigrateHook? onMoved,
    String version = '1.0.0',
  }) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecRootMigrate(
      [
        '--spec-root',
        root,
        '--version',
        version,
        '--product',
        'shop',
        '--refs',
        quest,
        ...more,
      ],
      out: o,
      err: e,
      onMoved: onMoved,
    );
    return (code, '$o', '$e');
  }

  String read(String rel) => File(p.join(repo, rel)).readAsStringSync();

  test('the dry run lists the moves, the PRM and the references and moves '
      'nothing', () async {
    final (code, out, err) = await run(['--dry-run', '--json']);
    expect(code, 0, reason: '$out$err');
    final j = jsonDecode(out) as Map<String, dynamic>;
    expect(j['dryRun'], isTrue);
    expect(
      [for (final m in j['moves'] as List) m['from']],
      [
        'documents',
        'phase1_project_idea',
        'phase2_solution_blueprint',
        'gates',
        'quality',
        'checks',
      ],
    );
    expect((j['files'] as List), hasLength(14));
    expect(j['prm'], 'releases/1.0.0/shop.prm.tomspecs.yaml');
    expect(
      (j['references'] as Map).keys,
      unorderedEquals([
        '../../quest/notes.md',
        '../../quest/todos.yaml',
        'README.md',
      ]),
    );
    expect((j['before'] as Map)['validate'], hasLength(2));
    expect(j['after'], isNull);
    // Nothing moved, nothing written.
    expect(git(['status', '--porcelain']), isEmpty);
    expect(Directory(p.join(root, 'releases')).existsSync(), isFalse);
  });

  test('--progress writes one PROGRESS line per step to stderr, in stage '
      'order; without it stderr holds none', () async {
    final (_, _, quiet) = await run(['--dry-run', '--json']);
    expect(quiet, isNot(contains('PROGRESS')));

    final (code, out, err) = await run(['--json', '--progress']);
    expect(code, 0, reason: '$out$err');
    final lines = const LineSplitter()
        .convert(err)
        .where((l) => l.startsWith('PROGRESS '))
        .map((l) => jsonDecode(l.substring(9)) as Map<String, dynamic>)
        .toList();
    final stages = <String>[];
    for (final l in lines) {
      if (stages.isEmpty || stages.last != l['stage']) {
        stages.add('${l['stage']}');
      }
    }
    expect(stages, [
      'before',
      'prm',
      'references',
      'move',
      'write',
      'after',
      'check',
      'relink',
      'done',
    ]);
    final moved = lines.lastWhere((l) => l['stage'] == 'move');
    expect([moved['done'], moved['total']], [14, 14]);
    final j = jsonDecode(out) as Map<String, dynamic>;
    expect(j['documentCount'], 2);
  });

  test(
    'the moves are pure renames, staged, and the after-checks pass',
    () async {
      final (code, out, err) = await run(['--json']);
      expect(code, 0, reason: '$out$err');
      final j = jsonDecode(out) as Map<String, dynamic>;
      expect(j['passed'], isTrue, reason: '${j['failures']}');
      expect(j['after'], j['before'], reason: 'same findings');

      final status = git([
        'diff',
        '--cached',
        '-M100%',
        '--name-status',
        '--',
        'shop/tom_specs',
      ]);
      final lines = const LineSplitter().convert(status);
      final renames = lines.where((l) => l.startsWith('R100\t')).toList();
      expect(renames, hasLength(14));
      for (final l in renames) {
        final parts = l.split('\t');
        expect(
          parts[2],
          parts[1].replaceFirst(
            'shop/tom_specs/',
            'shop/tom_specs/releases/1.0.0/',
          ),
        );
      }
      expect(
        [
          for (final l in lines)
            if (!l.startsWith('R100\t')) l,
        ],
        unorderedEquals([
          'M\tshop/tom_specs/README.md',
          'A\tshop/tom_specs/releases/1.0.0/ideas/README.md',
          'A\tshop/tom_specs/releases/1.0.0/shop.prm.tomspecs.md',
          'A\tshop/tom_specs/releases/1.0.0/shop.prm.tomspecs.yaml',
        ]),
      );
      // Nothing is committed: the caller commits.
      expect(git(['log', '--oneline']).trim().split('\n'), hasLength(1));
      // A step folder's revision.md moved as it was.
      expect(
        read(
          'shop/tom_specs/releases/1.0.0/phase2_solution_blueprint/'
          '01_Initial Version/revision.md',
        ),
        contains('`shop/tom_specs/documents/`'),
      );
    },
  );

  test('the release document is written, valid, with the providers and '
      "the Blueprint's release values, and no change set", () async {
    final providers = File(p.join(repo, '..', 'providers.yaml'))
      ..writeAsStringSync('''
- id: tom_core
  name: Tom Core
  kind: internalTomSpecs
  quest: tom_core
  repository: https://github.com/al-the-bear/tom_core
  specRoot: tom_core/tom_specs
- id: PRV-PROV-PAY
  name: Payment provider
  kind: externalProduct
''');
    addTearDown(providers.deleteSync);
    final (code, out, err) = await run(['--providers', providers.path]);
    expect(code, 0, reason: '$out$err');
    final prmPath = p.join(root, 'releases', '1.0.0', 'shop.prm.tomspecs.yaml');
    expect(File(prmPath.replaceFirst('.yaml', '.md')).existsSync(), isTrue);
    final v = StringBuffer();
    expect(
      await runValidateSpec([prmPath], out: v, err: v),
      0,
      reason: '$v',
    );

    final prm = SpecDocumentYaml.decode(
      File(prmPath).readAsStringSync(),
      buildSomMetaTree(somSpecModel, rootType: 'D14ProductReleaseManagement'),
    ).document;
    final release = SpecRelease.read(
      SpecDocumentSet(somSpecModel, {'shop.prm.tomspecs.yaml': prm}),
    )!;
    expect(release.release.product, 'shop');
    expect(release.release.version, '1.0.0');
    expect(release.release.kind, 'initial');
    expect(release.release.releasePath, 'initial');
    expect(release.release.status, 'inWork');
    expect(release.release.base, isNull);
    expect(release.changeItems, isEmpty);
    // Numbered as the dependency-change schema requires of a provider
    // (`^PRV-PROV-[1-9][0-9]*$`), whatever the --providers file calls them.
    expect(
      [for (final pr in release.providers) pr.id],
      ['PRV-PROV-1', 'PRV-PROV-2'],
    );
    expect(release.providers.first.name, 'Tom Core');
    expect(release.providers.first.kind, 'internalTomSpecs');
    expect(release.providers.first.specRoot, 'tom_core/tom_specs');
    expect(release.providers.last.kind, 'externalProduct');
    // The Blueprint's deprecated release values, taken over; the baseline as
    // a revision entry with the fields the model requires.
    expect(prm.formField('PRM/release/content', 'plannedStart'), '2026-04-01');
    for (final item in prm.listItems('PRM/RVENT-REVS-LST')) {
      for (final f in ['version', 'date', 'author']) {
        expect(prm.formField('$item/content', f), isNotEmpty, reason: f);
      }
    }

    // It takes a dependency change on a provider as written, every tier
    // valid; the same entry naming a provider by its quest is refused.
    final tree = buildSomMetaTree(
      somSpecModel,
      rootType: 'D14ProductReleaseManagement',
    );
    Future<(int, String)> withDependency(String provider) async {
      final d = SpecDocumentYaml.decode(
        File(prmPath).readAsStringSync(),
        tree,
      ).document;
      // The write checks the entry against the dependency-change schema, as
      // tomAi_addDependencyChange's does.
      try {
        d.setEmbedded('PRM/dependencyChanges/content', [
          {
            'id': 'DEP-1',
            'title': 'Tenant export in Tom Core',
            'description': 'The tenant export the shop reads.',
            'status': 'not-started',
            'item_types': ['dependency-change'],
            'spec': {
              'provider': provider,
              'form': 'candidate',
              'interface': 'IIS/externalInterfaces/EIE-INTE-LST-1',
              'neededBy': {'byContract': 'phase4'},
            },
          },
        ], model: somSpecModel);
      } on SpecEmbeddedException catch (x) {
        return (2, '$x');
      }
      final file = p.join(tmp.path, 'with_dependency.prm.tomspecs.yaml');
      File(file)
          .writeAsStringSync(SpecDocumentYaml.encode(document: d, tree: tree));
      final o = StringBuffer();
      return (await runValidateSpec([file], out: o, err: o), '$o');
    }

    final (depCode, depOut) = await withDependency('PRV-PROV-1');
    expect(depCode, 0, reason: depOut);
    final (oldCode, oldOut) = await withDependency('PRV-PROV-TOM-CORE');
    expect(oldCode, isNot(0), reason: 'the schema refuses a named provider');
    expect(oldOut, contains(r'spec.provider: Text must match the pattern'));
    // The moved Blueprint itself is unchanged.
    expect(
      read('shop/tom_specs/releases/1.0.0/documents/shop.sbp.tomspecs.yaml'),
      File('$_fixture/shop/tom_specs/documents/shop.sbp.tomspecs.yaml')
          .readAsStringSync(),
    );
  });

  test('links and plain mentions are rewritten; revision.md and other '
      'paths are left alone', () async {
    final notesBefore = read('quest/notes.md');
    final (code, out, err) = await run(['--json']);
    expect(code, 0, reason: '$out$err');
    final notes = read('quest/notes.md');
    expect(
      notes,
      contains(
        '](../shop/tom_specs/releases/1.0.0/documents/shop.sbp.tomspecs.md)',
      ),
    );
    expect(
      notes,
      contains(
        '](../shop/tom_specs/releases/1.0.0/phase2_solution_blueprint/'
        '01_Initial%20Version/notes.md#notes-of-the-first-version)',
      ),
    );
    expect(
      notes,
      contains(
        '`shop/tom_specs/releases/1.0.0/documents/shop.drm.tomspecs.yaml`',
      ),
    );
    expect(notes, contains('shop/tom_specs/releases/1.0.0/quality/status.md'));
    expect(notes, contains('shop/tom_specs/releases/1.0.0/gates.'));
    expect(notes, contains('other/tom_specs/documents/x.yaml'));
    expect(notes, contains('shop/tom_specs/documents_old/y.md'));
    expect(notes, contains('](../shop/tom_specs/README.md)'));
    expect(notes, isNot(notesBefore));
    expect(
      read('quest/todos.yaml'),
      contains('path: shop/tom_specs/releases/1.0.0/checks/coverage_rows.yaml'),
    );
    expect(
      read('quest/revision.md'),
      File('$_fixture/quest/revision.md').readAsStringSync(),
    );
    final readme = read('shop/tom_specs/README.md');
    expect(readme, contains('](releases/1.0.0/documents/)'));
    expect(
      readme,
      contains(
        '](releases/1.0.0/phase2_solution_blueprint/01_Initial%20Version/)',
      ),
    );
    expect(readme, contains(kSpecRootLayoutStart));
    expect(readme, contains('[`releases/`](releases/)'));
    expect(
      git(['diff', '--cached', '--name-only', '--', 'quest'])
          .trim()
          .split('\n'),
      ['quest/notes.md', 'quest/todos.yaml'],
    );

    final j = jsonDecode(out) as Map<String, dynamic>;
    final refs = j['references'] as Map<String, dynamic>;
    expect(
      [for (final x in refs['../../quest/notes.md'] as List) x['kind']],
      ['link', 'link', 'mention', 'mention', 'mention'],
    );
    // A link out of the moved folders is reported and relinked.
    expect(j['outwardLinks'], [
      {
        'file': 'releases/1.0.0/phase1_project_idea/project_idea.shop.md',
        'line': 5,
        'target': '../README.md',
      },
    ]);
    expect(j['relinked'], [
      {
        'file': 'releases/1.0.0/phase1_project_idea/project_idea.shop.md',
        'line': 5,
        'from': '../README.md',
        'to': '../../../README.md',
      },
    ]);
  });

  test('files git ignores are neither rewritten nor checked', () async {
    File(p.join(quest, '.gitignore')).writeAsStringSync('build/\n');
    File(p.join(root, '.gitignore')).writeAsStringSync('*.log\n');
    commitAll();
    const mention = 'See shop/tom_specs/documents/shop.sbp.tomspecs.md.\n';
    final ignored = [
      File(p.join(quest, 'build', 'out.md')),
      File(p.join(root, 'run.log')),
    ];
    for (final f in ignored) {
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(mention);
    }
    final (code, out, err) = await run(['--json']);
    // The after-check would fail on an old reference it read.
    expect(code, 0, reason: '$out$err');
    for (final f in ignored) {
      expect(f.readAsStringSync(), mention, reason: f.path);
    }
    final j = jsonDecode(out) as Map<String, dynamic>;
    expect(
      (j['references'] as Map<String, dynamic>).keys,
      isNot(anyElement(anyOf(contains('build/out.md'), contains('run.log')))),
    );
    // A file the repository tracks is still rewritten.
    expect(read('quest/notes.md'), contains('shop/tom_specs/releases/1.0.0/'));
  });

  group('links out of the moved folders', () {
    const moved =
        'shop/tom_specs/releases/1.0.0/phase1_project_idea/'
        'project_idea.shop.md';
    const original = 'shop/tom_specs/phase1_project_idea/project_idea.shop.md';

    test('the dry run lists the relinked links and writes nothing', () async {
      final (code, out, err) = await run(['--dry-run', '--json']);
      expect(code, 0, reason: '$out$err');
      final j = jsonDecode(out) as Map<String, dynamic>;
      expect(
        [for (final l in j['relinked'] as List) l['to']],
        ['../../../README.md'],
      );
      expect(git(['status', '--porcelain']), isEmpty);
    });

    test('the second step is left in the working tree, the first staged as '
        'pure renames', () async {
      final (code, out, err) = await run([]);
      expect(code, 0, reason: '$out$err');
      expect(
        out,
        contains(
          'RELINK   releases/1.0.0/phase1_project_idea/project_idea.shop.md:5 '
          '../README.md -> ../../../README.md',
        ),
      );
      // The index holds the moved file as it was.
      expect(
        git([
          'diff',
          '--cached',
          '-M100%',
          '--name-status',
          '--',
          original,
          moved,
        ]),
        startsWith('R100\t$original\t$moved'),
      );
      // The working tree holds it relinked, and nothing else unstaged.
      expect(git(['diff', '--name-only']).trim(), moved);
      expect(
        read(moved),
        contains('described in [the README](../../../README.md).'),
      );
      expect(
        read(moved),
        contains('[shop.sbp.tomspecs.md](../documents/shop.sbp.tomspecs.md)'),
      );
      expect(git(['log', '--oneline']).trim().split('\n'), hasLength(1));
      // The two commits the caller makes.
      git(['commit', '-q', '-m', 'move']);
      git(['commit', '-q', '-m', 'relink', '--', moved]);
      expect(git(['status', '--porcelain']), isEmpty);
    });

    test(
      '--commit makes the two commits: pure renames, then the links',
      () async {
        final (code, out, err) = await run(['--commit', '--json']);
        expect(code, 0, reason: '$out$err');
        final j = jsonDecode(out) as Map<String, dynamic>;
        expect(j['passed'], isTrue, reason: '${j['failures']}');
        expect(
          [for (final c in j['commits'] as List) c['message']],
          [
            'spec-root-migrate: move shop/tom_specs into releases/1.0.0',
            'spec-root-migrate: relink the links out of the moved folders',
          ],
        );
        expect(git(['status', '--porcelain']), isEmpty);
        expect(git(['log', '--oneline']).trim().split('\n'), hasLength(3));
        // The first commit: every moved file a pure rename.
        final first = const LineSplitter().convert(
          git(['show', '--format=', '-M100%', '--name-status', 'HEAD~1']),
        );
        expect(first.where((l) => l.startsWith('R100\t')), hasLength(14));
        expect(
          first.where((l) => !l.startsWith('R100\t')),
          unorderedEquals([
            'M\tquest/notes.md',
            'M\tquest/todos.yaml',
            'M\tshop/tom_specs/README.md',
            'A\tshop/tom_specs/releases/1.0.0/ideas/README.md',
            'A\tshop/tom_specs/releases/1.0.0/shop.prm.tomspecs.md',
            'A\tshop/tom_specs/releases/1.0.0/shop.prm.tomspecs.yaml',
          ]),
        );
        // The second: the relinked file alone.
        expect(
          git(['show', '--format=', '--name-status', 'HEAD']).trim(),
          'M\t$moved',
        );
        expect(read(moved), contains('](../../../README.md)'));
      },
    );

    test('--commit with --dry-run commits nothing', () async {
      final (code, out, err) = await run(['--commit', '--dry-run', '--json']);
      expect(code, 0, reason: '$out$err');
      expect((jsonDecode(out) as Map<String, dynamic>)['commits'], isEmpty);
      expect(git(['log', '--oneline']).trim().split('\n'), hasLength(1));
    });

    test(
      'a failed after-check writes no second step and commits nothing',
      () async {
        final (code, _, _) = await run(
          ['--commit'],
          onMoved: (release) =>
              File(p.join(release, 'gates', 'G1.checklist.yaml'))
                  .writeAsStringSync('changed\n', mode: FileMode.append),
        );
        expect(code, 1);
        expect(git(['log', '--oneline']).trim().split('\n'), hasLength(1));
        expect(read(moved), contains('](../README.md)'));
      },
    );
  });

  test('the release folder gets its idea folder, named in the layout '
      'table; the idea documents are moved by hand', () async {
    final (code, out, err) = await run(const []);
    expect(code, 0, reason: '$out$err');
    expect(
      read('shop/tom_specs/releases/1.0.0/ideas/README.md'),
      contains('# Idea documents of shop 1.0.0'),
    );
    expect(
      read('shop/tom_specs/README.md'),
      contains('| [`releases/1.0.0/ideas/`](releases/1.0.0/ideas/) |'),
    );
    expect(out, contains('IDEAS    releases/1.0.0/ideas/'));
  });

  test('a README with the layout markers has its table replaced', () async {
    final f = File(p.join(root, 'README.md'));
    f.writeAsStringSync(
      '# Shop\n\n$kSpecRootLayoutStart\nold table\n$kSpecRootLayoutEnd\n',
    );
    commitAll();
    final (code, out, err) = await run(const []);
    expect(code, 0, reason: '$out$err');
    final readme = f.readAsStringSync();
    expect(kSpecRootLayoutStart.allMatches(readme), hasLength(1));
    expect(readme, isNot(contains('old table')));
    expect(readme, contains('## Release layout'));
  });

  group('refusals', () {
    Future<Map<String, dynamic>> refused(
      List<String> more, {
      String version = '1.0.0',
    }) async {
      final (code, out, err) = await run([...more, '--json'], version: version);
      expect(code, 2, reason: '$out$err');
      expect(
        Directory(p.join(root, 'releases', version)).existsSync(),
        isFalse,
      );
      return (jsonDecode(out) as Map<String, dynamic>)['refused']
          as Map<String, dynamic>;
    }

    test('a spec root without documents/', () async {
      git(['rm', '-r', '-q', 'shop/tom_specs/documents']);
      git(['commit', '-q', '-m', 'no documents']);
      expect((await refused(const []))['code'], 'noDocuments');
    });

    test('a spec root with releases/', () async {
      File(p.join(root, 'releases', 'README.md'))
        ..parent.createSync()
        ..writeAsStringSync('# Releases\n');
      commitAll();
      expect((await refused(const []))['code'], 'releasesExist');
    });

    test("a version other than an initial development's", () async {
      for (final v in ['1.1.0', '1.0.1', '0.1.0', '1.0.0-rc.1', 'one']) {
        expect(
          (await refused(const [], version: v))['code'],
          'versionNotInitial',
          reason: v,
        );
      }
    });

    test('a working tree that is not clean', () async {
      File(p.join(repo, 'stray.txt')).writeAsStringSync('x');
      final r = await refused(const []);
      expect(r['code'], 'dirtyTree');
      expect(r['changes'], ['?? stray.txt']);
    });

    test('a spec root in no git repository', () async {
      Directory(p.join(repo, '.git')).deleteSync(recursive: true);
      expect((await refused(const []))['code'], 'notInGit');
    });
  });

  group('a failed after-check leaves the moves staged and exits 1', () {
    test('a moved file changed', () async {
      final (code, out, _) = await run(
        ['--json'],
        onMoved: (release) =>
            File(p.join(release, 'gates', 'G1.checklist.yaml'))
                .writeAsStringSync('changed\n', mode: FileMode.append),
      );
      expect(code, 1);
      final j = jsonDecode(out) as Map<String, dynamic>;
      expect(j['passed'], isFalse);
      expect(
        (j['failures'] as List).join('\n'),
        contains('gates/G1.checklist.yaml is changed in the working tree'),
      );
      expect(
        git(['diff', '--cached', '--name-status', '-M100%']),
        contains('R100\tshop/tom_specs/documents/shop.sbp.tomspecs.yaml'),
      );
    });

    test('a staged change to a moved document changes the findings', () async {
      final (code, out, _) = await run(
        ['--json'],
        onMoved: (release) {
          final f = File(
            p.join(release, 'documents', 'shop.drm.tomspecs.yaml'),
          );
          f.writeAsStringSync(
            f.readAsStringSync().replaceFirst('version: 2', 'version: 99'),
          );
          Process.runSync('git', ['add', '--', f.path], workingDirectory: repo);
        },
      );
      expect(code, 1);
      final failures =
          ((jsonDecode(out) as Map<String, dynamic>)['failures'] as List).join(
            '\n',
          );
      expect(
        failures,
        contains(
          'releases/1.0.0/documents/shop.drm.tomspecs.yaml differs from '
          'documents/shop.drm.tomspecs.yaml',
        ),
      );
      expect(failures, contains('not a rename'));
      expect(failures, contains('findings'));
    });

    test('a reference to an old path left', () async {
      final (code, out, _) = await run(
        ['--json'],
        onMoved: (_) => File(p.join(quest, 'later.md')).writeAsStringSync(
          'See shop/tom_specs/documents/shop.sbp.tomspecs.md.\n',
        ),
      );
      expect(code, 1);
      expect(
        ((jsonDecode(out) as Map<String, dynamic>)['failures'] as List).join(
          '\n',
        ),
        contains('quest/later.md: line 1: the path shop/tom_specs/documents'),
      );
    });
  });
}
