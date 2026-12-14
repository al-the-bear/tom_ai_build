// Tests of the extension-bundle drift report (`tomspecs
// :gate-extension-bundles`, lib/src/extension_bundles.dart): a scratch ai_build
// git repository and a scratch extension folder holding the three kinds of
// record, an ai_build change making each stale, and a repack (a new record)
// making it fresh again.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_specs_clitool/src/commands/gate_extension_bundles.dart';
import 'package:tom_specs_clitool/tom_specs_clitool.dart';

void main() {
  late Directory scratch;
  late String aiBuild;
  late String extension;

  String git(List<String> args) {
    final r = Process.runSync('git', ['-C', aiBuild, ...args]);
    if (r.exitCode != 0) fail('git ${args.join(' ')}: ${r.stderr}');
    return (r.stdout as String).trim();
  }

  void put(String root, String rel, String text) => File(p.join(root, rel))
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  String commit(String message) {
    git(['add', '-A']);
    git(['commit', '-q', '-m', message]);
    return git(['rev-parse', 'HEAD']);
  }

  /// What `npm run som:pack -- --from-head` records.
  void packSom(String head, {bool dirty = false, bool record = true}) => put(
    extension,
    'vendor/tom_som/versions.json',
    jsonEncode({
      'tom_som_typescript_runtime': '1.0.0',
      'tom_som_typescript_v0': '1.0.0',
      'modelHash': 'h1',
      if (record) 'aiBuild': {'head': head, 'dirty': dirty},
    }),
  );

  /// What `npm run codespecs:build` records.
  void buildBinary(String head, {bool dirty = false}) => put(
    extension,
    'bin/darwin-arm64/tomspecs.build.json',
    jsonEncode({
      'format': 'validate-codespecs-build',
      'clitool': {'head': head, 'dirty': dirty},
    }),
  );

  /// What the copy step of `som:pack` writes.
  void copyResources() {
    for (final e in extensionCodeSpecsResources.entries) {
      File(
        p.join(aiBuild, e.value),
      ).copySync(p.join(extension, 'resources', 'codespecs', e.key));
    }
  }

  BundleStatus status(String bundle) => computeExtensionBundles(
    aiBuild: aiBuild,
    extension: extension,
  ).bundles.singleWhere((b) => b.bundle == bundle);

  setUp(() {
    final ztmp = Directory('../../../ztmp')..createSync(recursive: true);
    scratch = ztmp.createTempSync('tom_specs_clitool_extension_bundles_');
    aiBuild = p.join(scratch.absolute.path, 'ai_build');
    Directory(aiBuild).createSync();
    extension = p.join(scratch.absolute.path, 'vscode', 'tom_vscode_extension');
    Directory(
      p.join(extension, 'resources', 'codespecs'),
    ).createSync(recursive: true);
    git(['init', '-q']);
    git(['config', 'user.email', 'test@example.com']);
    git(['config', 'user.name', 'test']);
    for (final pkg in extensionSomPackages) {
      put(aiBuild, '$pkg/package.json', jsonEncode({'version': '1.0.0'}));
      put(aiBuild, '$pkg/src/index.ts', 'export {};\n');
    }
    put(
      aiBuild,
      'tom_som_typescript_v0/meta/spec_model.meta.json',
      jsonEncode({'modelHash': 'h1'}),
    );
    for (final source in extensionCodeSpecsResources.values) {
      put(aiBuild, source, 'v1 of $source\n');
    }
    put(aiBuild, 'tom_specs_clitool/lib/a.dart', 'void a() {}\n');
    put(aiBuild, 'tom_specs_clitool/bin/tomspecs.dart', 'void main() {}\n');
    put(aiBuild, 'tom_specs_clitool/pubspec.yaml', 'name: x\n');
    put(
      aiBuild,
      'tom_specs_clitool/pubspec_overrides.yaml',
      'dependency_overrides:\n  r:\n    path: ../tom_som_dart_runtime\n',
    );
    put(aiBuild, 'tom_som_dart_runtime/lib/r.dart', 'void r() {}\n');
    put(aiBuild, 'tom_som_dart_runtime/test/r_test.dart', 'void main() {}\n');
    final head = commit('initial');
    packSom(head);
    copyResources();
    buildBinary(head);
  });

  tearDown(() => scratch.deleteSync(recursive: true));

  test('EB-1 a fresh extension reports every copy fresh', () {
    final report = computeExtensionBundles(
      aiBuild: aiBuild,
      extension: extension,
    );
    expect(report.isClean, isTrue, reason: '${report.toJson()}');
    expect(report.bundles, hasLength(7));
    expect(report.repackCommands, isEmpty);
  });

  test('EB-2 a runtime change makes the SOM packages stale; the repack '
      'makes them fresh', () {
    put(
      aiBuild,
      'tom_som_typescript_runtime/src/index.ts',
      'export const x = 1;\n',
    );
    final head = commit('runtime change');
    final stale = status('som-packages');
    expect(stale.state, BundleState.stale);
    expect(stale.changedFiles, ['tom_som_typescript_runtime/src/index.ts']);
    expect(stale.repack, somRepackCommand);
    packSom(head);
    expect(status('som-packages').state, BundleState.fresh);
  });

  test('EB-3 a test-only change needs no repack; a version bump or a model '
      'change does, and a dirty pack is stale', () {
    put(aiBuild, 'tom_som_typescript_runtime/tests/t.ts', 'x\n');
    commit('test only');
    expect(status('som-packages').state, BundleState.fresh);

    put(
      aiBuild,
      'tom_som_typescript_v0/meta/spec_model.meta.json',
      jsonEncode({'modelHash': 'h2'}),
    );
    final head = commit('model');
    final stale = status('som-packages');
    expect(stale.state, BundleState.stale);
    expect(stale.detail, contains('modelHash'));

    packSom(head, dirty: true);
    put(
      aiBuild,
      'tom_som_typescript_v0/meta/spec_model.meta.json',
      jsonEncode({'modelHash': 'h1'}),
    );
    commit('model back');
    // The record's own modelHash is h1 again, but the pack was dirty.
    expect(status('som-packages').detail, contains('uncommitted'));
  });

  test('EB-4 a record without the commit is unmeasured', () {
    packSom('', record: false);
    final s = status('som-packages');
    expect(s.state, BundleState.unmeasured);
    expect(s.detail, contains('records no ai_build commit'));
  });

  test('EB-5 a changed resource source is stale until copied again', () {
    const name = 'vocabulary.dart';
    final source = extensionCodeSpecsResources[name]!;
    put(aiBuild, source, 'v2\n');
    commit('vocabulary');
    final s = status('codespecs:$name');
    expect(s.state, BundleState.stale);
    expect(s.changedFiles, [source]);
    expect(s.repack, resourcesRepackCommand);
    copyResources();
    expect(status('codespecs:$name').state, BundleState.fresh);
    File(p.join(extension, 'resources', 'codespecs', name)).deleteSync();
    expect(status('codespecs:$name').state, BundleState.missing);
  });

  test('EB-6 the binary is stale when the clitool or an overridden sibling '
      "changes, not on a sibling's tests; the rebuild makes it fresh", () {
    put(aiBuild, 'tom_som_dart_runtime/test/r_test.dart', 'void main() {1;}\n');
    commit('sibling test');
    expect(status('tomspecs darwin-arm64').state, BundleState.fresh);

    put(aiBuild, 'tom_som_dart_runtime/lib/r.dart', 'void r() {1;}\n');
    final head = commit('sibling lib');
    final s = status('tomspecs darwin-arm64');
    expect(s.state, BundleState.stale);
    expect(s.changedFiles, ['tom_som_dart_runtime/lib/r.dart']);
    expect(s.repack, binaryRepackCommand);
    // The repack builds the committed HEAD, never the working tree.
    expect(binaryRepackCommand, 'npm run codespecs:build -- --from-head');
    buildBinary(head);
    expect(status('tomspecs darwin-arm64').state, BundleState.fresh);
    buildBinary(head, dirty: true);
    expect(status('tomspecs darwin-arm64').state, BundleState.stale);
  });

  test('EB-7 the command exits 1 naming the repack, 0 when clean', () async {
    put(aiBuild, 'tom_specs_clitool/lib/a.dart', 'void a() {1;}\n');
    commit('clitool');
    final args = ['--ai-build', aiBuild, '--extension', extension, '--json'];
    final report = computeExtensionBundles(
      aiBuild: aiBuild,
      extension: extension,
    );
    expect(report.toJson()['repack'], [binaryRepackCommand]);
    expect(await runCheckExtensionBundles(args), 1);

    buildBinary(git(['rev-parse', 'HEAD']));
    expect(await runCheckExtensionBundles(args), 0);
    expect(await runCheckExtensionBundles(['--extension', '/nonexistent']), 2);
  });
}
