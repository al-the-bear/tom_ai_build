/// The clitool's release-set manifest (`tool/release_set.yaml`), the
/// manifest of the rules `release.closure`, `release.drift` and
/// `release.archive-ignores` (tom_aibuild_base; enabled for tom_ai/ai_build
/// in the workspace's buildkit_master.yaml): it loads and names every member
/// once (RCL7), and its crossings let D4rt in while the engine and the
/// generator stay out (RCL8). The rules' verdicts on the tree are
/// `buildkit :check --path tom_ai/ai_build --rule release` (tom_specs
/// checksplit5).
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aibuild_base/tom_aibuild_base.dart';

void main() {
  final clitoolRoot = Directory.current.path;
  final manifestPath = p.join(clitoolRoot, 'tool', 'release_set.yaml');

  group('RCL7: the committed manifest', () {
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
        workspaceRoot: root.path,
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
        workspaceRoot: root.path,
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
