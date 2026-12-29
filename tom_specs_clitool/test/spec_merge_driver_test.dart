/// `tomspecs :spec-merge-driver` (`lib/src/spec_release_cli.dart`): the git
/// merge driver of `*.tomspecs.yaml`, driven by a real `git merge`. The
/// `tomspecs` binary is compiled once into the test folder and put first on
/// `PATH`, so the driver git calls (`tomspecs :spec-merge-driver %O %A %B
/// %P`) and the post-merge hook run the code under test. Each scenario is a
/// temporary repository with a Blueprint on `main`, two branches changing it,
/// and `git merge`.
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _root = 'D00SolutionBlueprint';
const _ops =
    'SBP/informationAndDataModel/serverOperationRegistry/SVOPE-OPER-LST';
const _file = 'specs/shop.sbp.tomspecs.yaml';

SomMetaTree get _tree => buildSomMetaTree(somSpecModel, rootType: _root);

String _yaml(SpecDocument d) => SpecDocumentYaml.encode(
  document: d,
  tree: _tree,
  modelVersion: somSpecModel.modelVersionString,
);

SpecDocument _read(String file) =>
    SpecDocumentYaml.decode(File(file).readAsStringSync(), _tree).document;

/// The Blueprint on `main`: two operations.
SpecDocument _base() {
  final d = SpecDocument();
  for (final (n, id, name) in [
    (1, 'SVOPE-OPER-PLACE', 'placeOrder'),
    (2, 'SVOPE-OPER-CANCEL', 'cancelOrder'),
  ]) {
    d
      ..addListItem(_ops, sectionId: id)
      ..setFormField('$_ops-$n/content', 'operationName', name)
      ..setFormField('$_ops-$n/content', 'purpose', 'Purpose $n.');
  }
  return d;
}

void main() {
  late Directory bin;
  late String tomspecs;

  setUpAll(() {
    bin = Directory.systemTemp.createTempSync('spec_merge_driver_bin_');
    tomspecs = p.join(bin.path, 'tomspecs');
    final r = Process.runSync(Platform.resolvedExecutable, [
      'compile',
      'exe',
      'bin/tomspecs.dart',
      '-o',
      tomspecs,
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
  });
  tearDownAll(() => bin.deleteSync(recursive: true));

  late Directory tmp;
  late String repo;
  Map<String, String> env() => {
    ...Platform.environment,
    'PATH': '${bin.path}:${Platform.environment['PATH']}',
  };

  ProcessResult git(List<String> args, {bool ok = true}) {
    final r = Process.runSync(
      'git',
      args,
      workingDirectory: repo,
      environment: env(),
    );
    if (ok) expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
    return r;
  }

  void write(String rel, String text) {
    File(p.join(repo, rel))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
  }

  void commit(String msg) {
    git(['add', '-A']);
    git(['commit', '-q', '-m', msg]);
  }

  /// `main` holds [base]; branch `a` writes [a], branch `b` writes [b];
  /// then `b` is merged into `a`. Answers git's result.
  ProcessResult scenario(
    SpecDocument base,
    void Function(SpecDocument) a,
    void Function(SpecDocument) b, {
    String Function(String)? rawB,
  }) {
    write(_file, _yaml(base));
    commit('base');
    git(['checkout', '-q', '-b', 'a']);
    final da = _read(p.join(repo, _file));
    a(da);
    write(_file, _yaml(da));
    commit('a');
    git(['checkout', '-q', 'main']);
    git(['checkout', '-q', '-b', 'b']);
    final db = _read(p.join(repo, _file));
    b(db);
    final text = _yaml(db);
    write(_file, rawB == null ? text : rawB(text));
    commit('b');
    git(['checkout', '-q', 'a']);
    return git(['merge', '--no-edit', 'b'], ok: false);
  }

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecMergeDriver(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('spec_merge_driver_');
    repo = tmp.path;
    git(['init', '-q', '-b', 'main']);
    git(['config', 'user.email', 'test@example.com']);
    git(['config', 'user.name', 'Test']);
    final (code, _, err) = await run(['--install', '--repo', repo]);
    expect(code, 0, reason: err);
    commit('the merge driver');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('a real git merge drives the command', () {
    test('different values: merged clean', () {
      final r = scenario(
        _base(),
        (d) => d.setFormField('$_ops-1/content', 'purpose', 'Places one.'),
        (d) => d.setFormField('$_ops-2/content', 'purpose', 'Cancels one.'),
      );
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      final d = _read(p.join(repo, _file));
      expect(d.formField('$_ops-1/content', 'purpose'), 'Places one.');
      expect(d.formField('$_ops-2/content', 'purpose'), 'Cancels one.');
      expect(
        File(p.join(repo, _file)).readAsStringSync(),
        isNot(contains('<<<<<<<')),
      );
    });

    test('the same value changed differently: a conflict block X-1, '
        'exit 1', () {
      final r = scenario(
        _base(),
        (d) => d.setFormField('$_ops-1/content', 'purpose', 'Ours.'),
        (d) => d.setFormField('$_ops-1/content', 'purpose', 'Theirs.'),
      );
      expect(r.exitCode, isNot(0));
      final text = File(p.join(repo, _file)).readAsStringSync();
      expect(text, isNot(contains('<<<<<<<')));
      expect(text, contains('X-1'));
      // The block carries both sides; the value keeps the base until it
      // is decided.
      expect(text, contains('Ours.'));
      expect(text, contains('Theirs.'));
      expect(
        _read(p.join(repo, _file)).formField('$_ops-1/content', 'purpose'),
        'Purpose 1.',
      );
    });

    test('list items added on both sides: both kept', () {
      final r = scenario(
        _base(),
        (d) => d
          ..addListItem(_ops, sectionId: 'SVOPE-OPER-PAY')
          ..setFormField('$_ops-3/content', 'operationName', 'pay'),
        (d) => d
          ..addListItem(_ops, sectionId: 'SVOPE-OPER-SHIP')
          ..setFormField('$_ops-3/content', 'operationName', 'ship'),
      );
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      final d = _read(p.join(repo, _file));
      expect(d.listItemSectionIds(_ops).toSet(), {
        'SVOPE-OPER-PLACE',
        'SVOPE-OPER-CANCEL',
        'SVOPE-OPER-PAY',
        'SVOPE-OPER-SHIP',
      });
    });

    test('heading change ids on both sides: merged as a set', () {
      final r = scenario(
        _base(),
        (d) => d.setChanges('$_ops-1', ['CHI-ITEM-1']),
        (d) => d.setChanges('$_ops-1', ['1.4.1:CHI-ITEM-2']),
      );
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(_read(p.join(repo, _file)).changes('$_ops-1')?.toSet(), {
        'CHI-ITEM-1',
        '1.4.1:CHI-ITEM-2',
      });
    });

    test('change marks on both sides: kept as they are', () {
      final r = scenario(
        _base(),
        (d) => d.setFormField(
          '$_ops-1/content',
          'purpose',
          'Purpose 1.{++ Fast. ++}{#CHI-ITEM-1}',
        ),
        (d) => d.setFormField(
          '$_ops-2/content',
          'purpose',
          'Purpose 2.{++ Safe. ++}{#1.4.1:CHI-ITEM-2}',
        ),
      );
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      final d = _read(p.join(repo, _file));
      expect(
        d.formField('$_ops-1/content', 'purpose'),
        'Purpose 1.{++ Fast. ++}{#CHI-ITEM-1}',
      );
      expect(
        d.formField('$_ops-2/content', 'purpose'),
        'Purpose 2.{++ Safe. ++}{#1.4.1:CHI-ITEM-2}',
      );
    });

    test('a side that does not parse: the text merge with markers, exit 1, '
        'the reason on stderr', () {
      final r = scenario(
        _base(),
        (d) => d.setFormField('$_ops-1/content', 'purpose', 'Ours.'),
        (d) => d.setFormField('$_ops-1/content', 'purpose', 'Theirs.'),
        rawB: (t) => '$t<<<<<<< leftover\n=======\n>>>>>>> leftover\n',
      );
      expect(r.exitCode, isNot(0));
      expect('${r.stdout}${r.stderr}', contains('leftover conflict markers'));
      expect(
        File(p.join(repo, _file)).readAsStringSync(),
        contains('<<<<<<< ours'),
      );
    });

    test('the text fallback honours git merge-file: a clean text merge '
        'exits 0', () async {
      // Files that name no root of the model are merged as text.
      write('b.txt', 'one\ntwo\nthree\n');
      write('a.txt', 'ONE\ntwo\nthree\n');
      write('t.txt', 'one\ntwo\nTHREE\n');
      final (code, _, err) = await run([
        p.join(repo, 'b.txt'),
        p.join(repo, 'a.txt'),
        p.join(repo, 't.txt'),
        'specs/x.tomspecs.yaml',
      ]);
      expect(err, contains('merged as text by git merge-file'));
      expect(code, 0);
      expect(
        File(p.join(repo, 'a.txt')).readAsStringSync(),
        'ONE\ntwo\nTHREE\n',
      );
    });

    test('the text fallback honours git merge-file: conflicts exit 1 with '
        'markers', () async {
      write('b.txt', 'one\ntwo\nthree\n');
      write('a.txt', 'one\nOURS\nthree\n');
      write('t.txt', 'one\nTHEIRS\nthree\n');
      final (code, _, _) = await run([
        p.join(repo, 'b.txt'),
        p.join(repo, 'a.txt'),
        p.join(repo, 't.txt'),
        'specs/x.tomspecs.yaml',
      ]);
      expect(code, 1);
      expect(
        File(p.join(repo, 'a.txt')).readAsStringSync(),
        allOf(contains('<<<<<<< ours'), contains('>>>>>>> theirs')),
      );
    });

    test('the rendition keeps ours (merge=ours)', () {
      write('specs/shop.sbp.tomspecs.md', 'base rendition\n');
      final r = scenario(
        _base(),
        (d) {
          d.setFormField('$_ops-1/content', 'purpose', 'Places one.');
          write('specs/shop.sbp.tomspecs.md', 'rendition of a\n');
        },
        (d) {
          d.setFormField('$_ops-2/content', 'purpose', 'Cancels one.');
          write('specs/shop.sbp.tomspecs.md', 'rendition of b\n');
        },
      );
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      expect(
        File(p.join(repo, 'specs/shop.sbp.tomspecs.md')).readAsStringSync(),
        'rendition of a\n',
      );
    });

    test('the post-merge hook regenerates the renditions; --render-merged '
        'does the same by hand', () async {
      final (c, _, err) = await run(['--install-hook', '--repo', repo]);
      expect(c, 0, reason: err);
      write('specs/shop.sbp.tomspecs.md', 'stale\n');
      final r = scenario(
        _base(),
        (d) => d.setFormField('$_ops-1/content', 'purpose', 'Places one.'),
        (d) => d.setFormField('$_ops-2/content', 'purpose', 'Cancels one.'),
      );
      expect(r.exitCode, 0, reason: '${r.stdout}${r.stderr}');
      final md = File(p.join(repo, 'specs/shop.sbp.tomspecs.md'));
      expect(md.readAsStringSync(), contains('Places one.'));
      expect(md.readAsStringSync(), contains('Cancels one.'));

      md.writeAsStringSync('stale\n');
      final (c2, t2, _) = await run([
        '--render-merged',
        '--repo',
        repo,
        '--from',
        'HEAD~1',
        '--json',
      ]);
      expect(c2, 0);
      expect((jsonDecode(t2) as Map)['written'], [
        md.resolveSymbolicLinksSync(),
      ]);
      expect(md.readAsStringSync(), contains('Cancels one.'));
    });
  });

  group('registration', () {
    test('--install twice is idempotent; --check; --uninstall', () async {
      final attributes = File(p.join(repo, '.gitattributes'));
      final once = attributes.readAsStringSync();
      expect(once, contains('*.tomspecs.yaml merge=tomspecs'));
      expect(once, contains('*.tomspecs.md merge=ours'));
      final (c, t, _) = await run(['--install', '--repo', repo, '--json']);
      expect(c, 0);
      final j = jsonDecode(t) as Map;
      expect(j['attributesAdded'], isEmpty);
      expect(j['configSet'], isEmpty);
      expect(attributes.readAsStringSync(), once);
      expect(
        git(['config', '--local', '--get', 'merge.tomspecs.driver']).stdout
            .toString()
            .trim(),
        'tomspecs :spec-merge-driver %O %A %B %P',
      );

      final (c1, t1, _) = await run(['--check', '--repo', repo, '--json']);
      final check = jsonDecode(t1) as Map;
      expect(check['missingAttributes'], isEmpty);
      expect(check['missingConfig'], isEmpty);
      expect(check['hookInstalled'], isFalse);
      expect(c1, check['tomspecsOnPath'] == true ? 0 : 1);

      final (c2, t2, _) = await run(['--uninstall', '--repo', repo, '--json']);
      expect(c2, 0);
      expect((jsonDecode(t2) as Map)['configRemoved'], [
        'merge.tomspecs',
        'merge.ours',
      ]);
      final (c3, t3, _) = await run(['--check', '--repo', repo, '--json']);
      expect(c3, 1);
      expect((jsonDecode(t3) as Map)['missingConfig'], [
        'merge.tomspecs.driver',
        'merge.ours.driver',
      ]);
    });

    test(
      '--install-hook twice is idempotent; a foreign hook is refused',
      () async {
        expect((await run(['--install-hook', '--repo', repo])).$1, 0);
        final (_, t, _) = await run([
          '--install-hook',
          '--repo',
          repo,
          '--json',
        ]);
        expect((jsonDecode(t) as Map)['status'], 'unchanged');
        final hook = File(p.join(repo, '.git', 'hooks', 'post-merge'));
        expect(hook.readAsStringSync(), contains(kMergeDriverHookMarker));
        hook.writeAsStringSync('#!/bin/sh\necho mine\n');
        final (c, _, err) = await run(['--install-hook', '--repo', repo]);
        expect(c, 2);
        expect(err, contains('not the tomspecs hook'));
        expect(hook.readAsStringSync(), '#!/bin/sh\necho mine\n');
      },
    );

    test('--check reads the local config only: a global registration is '
        'not the repository\'s', () async {
      expect((await run(['--uninstall', '--repo', repo])).$1, 0);
      final global = File(p.join(tmp.path, 'global.gitconfig'))
        ..writeAsStringSync(
          '[merge "tomspecs"]\n'
          '\tdriver = tomspecs :spec-merge-driver %O %A %B %P\n'
          '[merge "ours"]\n'
          '\tdriver = true\n',
        );
      final r = Process.runSync(
        tomspecs,
        [':spec-merge-driver', '--check', '--repo', repo, '--json'],
        environment: {
          ...env(),
          'GIT_CONFIG_GLOBAL': global.path,
          'GIT_CONFIG_NOSYSTEM': '1',
        },
      );
      expect(r.exitCode, 1, reason: '${r.stdout}${r.stderr}');
      expect((jsonDecode('${r.stdout}') as Map)['missingConfig'], [
        'merge.tomspecs.driver',
        'merge.ours.driver',
      ]);
    });

    test('usage: four files, or one mode with --repo', () async {
      expect((await run(['a', 'b'])).$1, 2);
      expect((await run(['--install', '--check', '--repo', repo])).$1, 2);
      expect((await run(['--install'])).$1, 2);
    });
  });
}
