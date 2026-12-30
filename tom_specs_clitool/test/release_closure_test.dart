/// Tests for the release-set dependency-closure check
/// (lib/src/release_closure.dart).
///
/// RCL1 is the live gate: it walks the real tree with the committed
/// tool/release_set.yaml in the default `dart test` run, so a dependency
/// added to any release package later goes red here rather than passing
/// unseen — the same discipline as the freshness stamps. RCL2–RCL6 hold the
/// walker's verdicts against synthetic fixtures.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_specs_clitool/tom_specs_clitool.dart';

void main() {
  final clitoolRoot = Directory.current.path;
  final containerRoot = p.normalize(p.join(clitoolRoot, '..', '..', '..'));
  final manifestPath = p.join(clitoolRoot, 'tool', 'release_set.yaml');

  group('RCL1: the live tree is closed', () {
    test('the committed manifest walks the real tree at zero violations', () {
      final manifest = ReleaseManifest.load(manifestPath);
      final report = checkReleaseClosure(
        manifest: manifest,
        containerRoot: containerRoot,
      );
      expect(
        report.violations.map((v) => v.describe()),
        isEmpty,
        reason:
            'the release set must stay dependency-closed — an edge onto '
            'the engine/brain/assistant plane, the d4rt generator or an unapproved '
            'workspace package pulls excluded code into the release',
      );
      expect(
        report.packagesWalked,
        manifest.releaseSet.length,
        reason: 'every Dart member must actually be walked',
      );
      expect(report.edgesChecked, greaterThan(0));
    });
  });

  group('RCL2–RCL6: fixture verdicts', () {
    late Directory root;

    setUp(() => root = Directory.systemTemp.createTempSync('release_closure_'));
    tearDown(() => root.deleteSync(recursive: true));

    void writePackage(
      String dir,
      String name,
      String deps, {
      String devDeps = '',
      String? overridesFile,
    }) {
      final pkgDir = Directory(p.join(root.path, dir))
        ..createSync(recursive: true);
      File(p.join(pkgDir.path, 'pubspec.yaml')).writeAsStringSync('''
name: $name
environment:
  sdk: ^3.0.0
dependencies:
$deps
dev_dependencies:
$devDeps
''');
      if (overridesFile != null) {
        File(p.join(pkgDir.path, 'pubspec_overrides.yaml'))
            .writeAsStringSync(overridesFile);
      }
    }

    ReleaseManifest manifest({
      Map<String, String> releaseSet = const {},
      Map<String, ReleaseAllowEntry> allow = const {},
      List<String> forbid = const [
        'tom_brain_*',
        'tom_assistant*',
        'tom_d4rt',
        'tom_spec_engine',
      ],
    }) => ReleaseManifest(
      releaseSet: releaseSet,
      sourceOnly: const [],
      allow: allow,
      forbid: forbid,
      workspacePrefixes: const ['tom_'],
    );

    test('RCL2: a forbidden dependency fails naming the edge', () {
      writePackage('pkg_a', 'tom_pkg_a', '  tom_brain_shared: ^1.0.0\n');
      final report = checkReleaseClosure(
        manifest: manifest(releaseSet: {'tom_pkg_a': 'pkg_a'}),
        containerRoot: root.path,
      );
      expect(report.isClosed, isFalse);
      final v = report.violations.single;
      expect(v.kind, ClosureViolationKind.forbidden);
      expect(v.describe(), contains('tom_pkg_a -> tom_brain_shared'));
    });

    test('RCL2: a forbidden dev dependency fails too', () {
      writePackage(
        'pkg_a',
        'tom_pkg_a',
        '  path: ^1.9.0\n',
        devDeps: '  tom_assistant_core: ^1.0.0\n',
      );
      final report = checkReleaseClosure(
        manifest: manifest(releaseSet: {'tom_pkg_a': 'pkg_a'}),
        containerRoot: root.path,
      );
      final v = report.violations.single;
      expect(v.kind, ClosureViolationKind.forbidden);
      expect(v.edgeKind, ClosureEdgeKind.devDependency);
      expect(v.describe(), contains('tom_pkg_a -> tom_assistant_core'));
    });

    test('RCL2: a forbidden pubspec_overrides entry fails too', () {
      writePackage(
        'pkg_a',
        'tom_pkg_a',
        '  path: ^1.9.0\n',
        overridesFile:
            'dependency_overrides:\n'
            '  tom_d4rt:\n    path: ../elsewhere\n',
      );
      final report = checkReleaseClosure(
        manifest: manifest(releaseSet: {'tom_pkg_a': 'pkg_a'}),
        containerRoot: root.path,
      );
      final v = report.violations.single;
      expect(v.kind, ClosureViolationKind.forbidden);
      expect(v.edgeKind, ClosureEdgeKind.override);
    });

    test(
      'RCL3: an unapproved workspace dependency fails; third-party passes',
      () {
        writePackage(
          'pkg_a',
          'tom_pkg_a',
          '  tom_mystery: ^1.0.0\n  args: ^2.6.0\n',
        );
        final report = checkReleaseClosure(
          manifest: manifest(releaseSet: {'tom_pkg_a': 'pkg_a'}),
          containerRoot: root.path,
        );
        final v = report.violations.single;
        expect(v.kind, ClosureViolationKind.unapprovedWorkspace);
        expect(v.describe(), contains('tom_pkg_a -> tom_mystery'));
      },
    );

    test('RCL4: the walk continues through an approved crossing and catches '
        'what sits behind it', () {
      writePackage('pkg_a', 'tom_pkg_a', '  tom_published: ^1.0.0\n');
      writePackage(
        'published',
        'tom_published',
        '  tom_brain_memory: ^1.0.0\n',
      );
      final report = checkReleaseClosure(
        manifest: manifest(
          releaseSet: {'tom_pkg_a': 'pkg_a'},
          allow: {
            'tom_published': const ReleaseAllowEntry(
              name: 'tom_published',
              path: 'published',
              reason: 'published to pub.dev',
            ),
          },
        ),
        containerRoot: root.path,
      );
      final v = report.violations.single;
      expect(v.kind, ClosureViolationKind.forbidden);
      expect(
        v.describe(),
        contains('tom_published -> tom_brain_memory'),
        reason:
            'approving the crossing must not approve what sits behind '
            'it',
      );
      expect(report.approvedCrossings, 1);
    });

    test('RCL4: a clean approved crossing passes', () {
      writePackage('pkg_a', 'tom_pkg_a', '  tom_published: ^1.0.0\n');
      writePackage('published', 'tom_published', '  yaml: ^3.1.2\n');
      final report = checkReleaseClosure(
        manifest: manifest(
          releaseSet: {'tom_pkg_a': 'pkg_a'},
          allow: {
            'tom_published': const ReleaseAllowEntry(
              name: 'tom_published',
              path: 'published',
              reason: 'published to pub.dev',
            ),
          },
        ),
        containerRoot: root.path,
      );
      expect(report.violations, isEmpty);
    });

    test(
      'RCL5: an allow entry matching a forbid pattern is a manifest error',
      () {
        writePackage('pkg_a', 'tom_pkg_a', '  {}\n');
        final report = checkReleaseClosure(
          manifest: manifest(
            releaseSet: {'tom_pkg_a': 'pkg_a'},
            allow: {
              'tom_brain_memory': const ReleaseAllowEntry(
                name: 'tom_brain_memory',
                reason: 'nice try',
              ),
            },
          ),
          containerRoot: root.path,
        );
        expect(
          report.violations.map((v) => v.kind),
          contains(ClosureViolationKind.manifest),
        );
        expect(
          report.violations.map((v) => v.describe()).join('\n'),
          contains('tom_brain_memory'),
        );
      },
    );

    test('RCL6: a path dependency pointing at a stray copy fails', () {
      writePackage(
        'pkg_a',
        'tom_pkg_a',
        '  tom_pkg_b:\n    path: ../stray/pkg_b\n',
      );
      writePackage('pkg_b', 'tom_pkg_b', '  {}\n');
      writePackage('stray/pkg_b', 'tom_pkg_b', '  {}\n');
      final report = checkReleaseClosure(
        manifest: manifest(
          releaseSet: {'tom_pkg_a': 'pkg_a', 'tom_pkg_b': 'pkg_b'},
        ),
        containerRoot: root.path,
      );
      expect(
        report.violations.map((v) => v.kind),
        contains(ClosureViolationKind.pathMismatch),
      );
    });

    test(
      'RCL6: a pubspec whose name disagrees with the manifest key fails',
      () {
        writePackage('pkg_a', 'tom_pkg_renamed', '  {}\n');
        final report = checkReleaseClosure(
          manifest: manifest(releaseSet: {'tom_pkg_a': 'pkg_a'}),
          containerRoot: root.path,
        );
        final v = report.violations.single;
        expect(v.kind, ClosureViolationKind.manifest);
        expect(v.describe(), contains('tom_pkg_renamed'));
      },
    );

    test('RCL6: a missing source_only directory fails', () {
      writePackage('pkg_a', 'tom_pkg_a', '  {}\n');
      final report = checkReleaseClosure(
        manifest: ReleaseManifest(
          releaseSet: const {'tom_pkg_a': 'pkg_a'},
          sourceOnly: const ['gone_dir'],
          allow: const {},
          forbid: const [],
          workspacePrefixes: const ['tom_'],
        ),
        containerRoot: root.path,
      );
      final v = report.violations.single;
      expect(v.kind, ClosureViolationKind.manifest);
      expect(v.describe(), contains('gone_dir'));
    });
    test('RCL6: an allowed crossing whose directory is absent says it is '
        'not in this checkout; one present without a pubspec says so', () {
      writePackage(
        'pkg_a',
        'tom_pkg_a',
        '  tom_absent: ^1.0.0\n  tom_empty: ^1.0.0\n',
      );
      Directory(p.join(root.path, 'empty')).createSync();
      final report = checkReleaseClosure(
        manifest: manifest(
          releaseSet: {'tom_pkg_a': 'pkg_a'},
          allow: {
            for (final (name, dir) in [
              ('tom_absent', 'absent'),
              ('tom_empty', 'empty'),
            ])
              name: ReleaseAllowEntry(
                name: name,
                path: dir,
                reason: 'published to pub.dev',
              ),
          },
        ),
        containerRoot: root.path,
      );
      final byTarget = {
        for (final v in report.violations) v.from: v.describe(),
      };
      expect(byTarget['tom_absent'], contains('not in this checkout'));
      expect(byTarget['tom_empty'], contains('holds no pubspec.yaml'));
    });
  });

  group('RCL7: manifest loading', () {
    test('an allow entry without a reason refuses to load', () {
      final dir = Directory.systemTemp.createTempSync('release_manifest_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File(p.join(dir.path, 'release_set.yaml'))
        ..writeAsStringSync('''
release_set:
  tom_pkg_a: pkg_a
allow:
  tom_published:
    path: published
''');
      expect(
        () => ReleaseManifest.load(file.path),
        throwsA(isA<FormatException>()),
      );
    });

    test('a manifest that does not exist refuses to load, naming it', () {
      final missing = p.join(
        Directory.systemTemp.path,
        'no_such_release_set.yaml',
      );
      expect(
        () => ReleaseManifest.load(missing),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('not found'),
          ),
        ),
      );
    });

    test('the committed manifest loads and names every member once', () {
      final manifest = ReleaseManifest.load(manifestPath);
      expect(manifest.releaseSet, isNotEmpty);
      expect(manifest.sourceOnly, isNotEmpty);
      expect(manifest.forbid, isNotEmpty);
      // The check's reason to exist: the excluded plane is in the forbid list.
      expect(manifest.isForbidden('tom_spec_engine'), isTrue);
      expect(manifest.isForbidden('tom_specs_editor'), isTrue);
      expect(manifest.isForbidden('tom_specs_reviewer'), isTrue);
      expect(manifest.isForbidden('tom_brain_memory'), isTrue);
      expect(manifest.isForbidden('tom_assistant_core'), isTrue);
      expect(manifest.isForbidden('tom_d4rt_generator'), isTrue);
      // D4rt is in scope, through approved crossings (tom_specs spchk12).
      expect(manifest.isForbidden('tom_d4rt'), isFalse);
      expect(
        manifest.allow.keys,
        containsAll(['tom_aibuild_base', 'tom_d4rt']),
      );
    });
  });

  group('RCL8: D4rt crosses, the engine and the generator do not', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('release_d4rt_'));
    tearDown(() => root.deleteSync(recursive: true));

    void writePackage(String dir, String name, String deps) {
      final pkgDir = Directory(p.join(root.path, dir))
        ..createSync(recursive: true);
      File(p.join(pkgDir.path, 'pubspec.yaml')).writeAsStringSync(
        'name: $name\nenvironment:\n  sdk: ^3.0.0\ndependencies:\n$deps\n',
      );
    }

    /// The committed manifest's forbid list and approved crossings, the
    /// crossings' directories moved into the fixture tree.
    ReleaseManifest fixtureManifest(Map<String, String> releaseSet) {
      final committed = ReleaseManifest.load(manifestPath);
      return ReleaseManifest(
        releaseSet: releaseSet,
        sourceOnly: const [],
        allow: {
          for (final e in committed.allow.entries)
            e.key: ReleaseAllowEntry(
              name: e.key,
              path: e.key,
              reason: e.value.reason,
            ),
        },
        forbid: committed.forbid,
        workspacePrefixes: committed.workspacePrefixes,
      );
    }

    test('tom_d4rt is reachable through tom_aibuild_base', () {
      writePackage('cli', 'tom_specs_clitool', '  tom_aibuild_base: ^0.30.0');
      writePackage(
        'tom_aibuild_base',
        'tom_aibuild_base',
        '  tom_d4rt: ^1.297.0',
      );
      writePackage('tom_d4rt', 'tom_d4rt', '  analyzer: ^14.5.0');
      final report = checkReleaseClosure(
        manifest: fixtureManifest({'tom_specs_clitool': 'cli'}),
        containerRoot: root.path,
      );
      expect(report.violations, isEmpty);
      expect(report.approvedCrossings, 2);
    });

    test('tom_spec_engine and tom_d4rt_generator stay refused, also behind '
        'an approved crossing', () {
      writePackage(
        'cli',
        'tom_specs_clitool',
        '  tom_aibuild_base: ^0.30.0\n  tom_spec_engine: ^0.1.0',
      );
      writePackage(
        'tom_aibuild_base',
        'tom_aibuild_base',
        '  tom_d4rt_generator: ^1.85.0',
      );
      final report = checkReleaseClosure(
        manifest: fixtureManifest({'tom_specs_clitool': 'cli'}),
        containerRoot: root.path,
      );
      expect(
        [
          for (final v in report.violations)
            if (v.kind == ClosureViolationKind.forbidden) v.describe(),
        ],
        unorderedEquals([
          contains('tom_specs_clitool -> tom_spec_engine'),
          contains('tom_aibuild_base -> tom_d4rt_generator'),
        ]),
      );
    });
  });
}
