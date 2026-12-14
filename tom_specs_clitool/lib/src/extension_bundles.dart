/// The **extension-bundle drift report**: which copies of ai_build the VS Code
/// extension (`tom_ai/vscode/tom_vscode_extension`) bundles are behind
/// ai_build's committed HEAD, and the command that repacks each.
///
/// The extension carries three kinds of copy, each with its own record:
///
/// * **The SOM TypeScript packages** — `vendor/tom_som/*.tgz`, packed from
///   `tom_som_typescript_runtime` and `tom_som_typescript_v0` by
///   `npm run som:pack`, which records in `vendor/tom_som/versions.json` the
///   versions, the model's `modelHash` and `aiBuild` (`head`, `dirty`): the
///   ai_build commit it packed. Stale when a file of either package (its
///   tests aside) changed between that commit and HEAD, when the pack held
///   uncommitted changes, or when HEAD's versions or `modelHash` differ from
///   the recorded ones; a record without `aiBuild` cannot be compared and is
///   reported as such.
/// * **The CodeSpecs resources** — `resources/codespecs/*`, copied by the same
///   script from five ai_build files. Compared byte for byte with the file at
///   HEAD.
/// * **The `tomspecs` binary** — `bin/<platform>/tomspecs`, compiled by
///   `npm run codespecs:build` (`-- --from-head` builds the committed HEAD),
///   whose stamp `tomspecs.build.json` records the ai_build commit
///   (`clitool.head`) and whether its sources were dirty.
///   Stale when a file it is built from changed between that commit and HEAD:
///   the clitool's `lib/**.dart`, `bin/tomspecs.dart`, `pubspec.yaml`,
///   `pubspec_overrides.yaml`, and `lib/**.dart` and `pubspec.yaml` of every
///   sibling the overrides name (the stamp's own source list).
///
/// It reads git and files only and writes nothing; HEAD is the reference
/// because a repack takes the committed state (`--from-head`), so a working
/// tree edit of another session is not reported as a due repack.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// The SOM TypeScript packages the extension packs, as ai_build folders.
const extensionSomPackages = [
  'tom_som_typescript_runtime',
  'tom_som_typescript_v0',
];

/// The CodeSpecs resources the extension copies: its file under
/// `resources/codespecs/` → the ai_build file it is copied from.
const extensionCodeSpecsResources = {
  'codespecs_areas.json':
      'tom_specs_model/generated-doc/codespecs/codespecs_areas.json',
  'codespecs_derivation_contract.md':
      'tom_core_codespecs/doc/codespecs_derivation_contract.md',
  'codespecs_mapping.md': 'tom_core_codespecs/doc/codespecs_mapping.md',
  'codespecs_prompt.md': 'tom_specs_model/doc/codespecs_prompt.md',
  'vocabulary.dart': 'tom_code_specs/lib/src/annotations/vocabulary.dart',
};

/// How a bundled copy stands against ai_build's HEAD.
enum BundleState {
  /// Built from what HEAD holds.
  fresh,

  /// Behind HEAD, or built from uncommitted changes: repack.
  stale,

  /// No record to compare with (packed before records existed, or outside a
  /// git checkout): repack to record it.
  unmeasured,

  /// The extension holds no such copy.
  missing,
}

/// One bundled copy and how it stands.
class BundleStatus {
  /// Creates the status of [bundle].
  const BundleStatus({
    required this.bundle,
    required this.state,
    required this.detail,
    required this.repack,
    this.changedFiles = const [],
  });

  /// What the copy is, e.g. `som-packages`, `codespecs:vocabulary.dart`,
  /// `tomspecs darwin-arm64`.
  final String bundle;

  /// How it stands.
  final BundleState state;

  /// Why, in one line.
  final String detail;

  /// The command that repacks it, run in the extension's folder.
  final String repack;

  /// The ai_build files (relative to ai_build) changed since the copy was
  /// taken, when that is what makes it stale.
  final List<String> changedFiles;

  /// The JSON form (`--json`).
  Map<String, Object?> toJson() => {
    'bundle': bundle,
    'state': state.name,
    'detail': detail,
    'repack': repack,
    if (changedFiles.isNotEmpty) 'changedFiles': changedFiles,
  };
}

/// The report over every bundled copy.
class ExtensionBundlesReport {
  /// Creates a report.
  const ExtensionBundlesReport({
    required this.aiBuildHead,
    required this.bundles,
  });

  /// ai_build's HEAD commit.
  final String aiBuildHead;

  /// Every bundled copy, in a stable order.
  final List<BundleStatus> bundles;

  /// Whether every copy is fresh.
  bool get isClean => bundles.every((b) => b.state == BundleState.fresh);

  /// The copies that are not fresh.
  List<BundleStatus> get due => [
    for (final b in bundles)
      if (b.state != BundleState.fresh) b,
  ];

  /// The distinct repack commands of the copies that are not fresh.
  List<String> get repackCommands => {for (final b in due) b.repack}.toList();

  /// The JSON form (`--json`).
  Map<String, Object?> toJson() => {
    'format': 'extension-bundles',
    'aiBuildHead': aiBuildHead,
    'clean': isClean,
    'bundles': [for (final b in bundles) b.toJson()],
    'repack': repackCommands,
  };
}

/// The repack command of the SOM packages (the CodeSpecs resources come along).
const somRepackCommand = 'npm run som:pack -- --from-head';

/// The repack command of the CodeSpecs resources alone.
const resourcesRepackCommand =
    'node scripts/build-som-packages.cjs --catalog-only --from-head';

/// The repack command of the `tomspecs` binary.
const binaryRepackCommand = 'npm run codespecs:build -- --from-head';

/// Compares the extension at [extension] with ai_build at [aiBuild] (a git
/// checkout of its own). Throws [StateError] when [aiBuild] has no HEAD.
ExtensionBundlesReport computeExtensionBundles({
  required String aiBuild,
  required String extension,
}) {
  final git = _Git(aiBuild);
  final head = git.head();
  if (head == null) {
    throw StateError('$aiBuild is no git checkout with a HEAD');
  }
  return ExtensionBundlesReport(
    aiBuildHead: head,
    bundles: [
      _somPackages(git, aiBuild, extension),
      for (final e in extensionCodeSpecsResources.entries)
        _resource(git, extension, e.key, e.value),
      ..._binaries(git, aiBuild, extension),
    ],
  );
}

BundleStatus _somPackages(_Git git, String aiBuild, String extension) {
  const bundle = 'som-packages';
  final file = File(p.join(extension, 'vendor', 'tom_som', 'versions.json'));
  if (!file.existsSync()) {
    return const BundleStatus(
      bundle: bundle,
      state: BundleState.missing,
      detail: 'no vendor/tom_som/versions.json: never packed',
      repack: somRepackCommand,
    );
  }
  final record = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final reasons = <String>[];
  for (final pkg in extensionSomPackages) {
    final manifest = git.showText('$pkg/package.json');
    final version = manifest == null
        ? null
        : (jsonDecode(manifest) as Map<String, dynamic>)['version'];
    if (version != record[pkg]) {
      reasons.add('$pkg ${record[pkg]} packed, $version at HEAD');
    }
  }
  final meta = git.showText('tom_som_typescript_v0/meta/spec_model.meta.json');
  final modelHash = meta == null
      ? null
      : (jsonDecode(meta) as Map<String, dynamic>)['modelHash'];
  if (modelHash != record['modelHash']) {
    reasons.add('the model changed (modelHash)');
  }
  final packed = record['aiBuild'] as Map<String, dynamic>?;
  final from = packed?['head'] as String?;
  if (from == null || !git.hasCommit(from)) {
    return BundleStatus(
      bundle: bundle,
      state: reasons.isEmpty ? BundleState.unmeasured : BundleState.stale,
      detail: [
        ...reasons,
        from == null
            ? 'versions.json records no ai_build commit (packed before it did)'
            : 'the recorded commit ${_short(from)} is not in ai_build',
      ].join('; '),
      repack: somRepackCommand,
    );
  }
  final changed = [
    for (final f in git.changedSince(from, extensionSomPackages))
      if (!_isTestPath(f)) f,
  ];
  if (changed.isNotEmpty) {
    reasons.add('${changed.length} file(s) changed since ${_short(from)}');
  }
  if (packed?['dirty'] == true) {
    reasons.add('packed from uncommitted changes at ${_short(from)}');
  }
  return BundleStatus(
    bundle: bundle,
    state: reasons.isEmpty ? BundleState.fresh : BundleState.stale,
    detail: reasons.isEmpty
        ? 'packed at ${_short(from)}, nothing packed changed since'
        : reasons.join('; '),
    repack: somRepackCommand,
    changedFiles: changed,
  );
}

bool _isTestPath(String file) {
  final parts = p.posix.split(file);
  return parts.length > 1 && (parts[1] == 'tests' || parts[1] == 'test');
}

BundleStatus _resource(_Git git, String extension, String name, String source) {
  final bundle = 'codespecs:$name';
  final copy = File(p.join(extension, 'resources', 'codespecs', name));
  if (!copy.existsSync()) {
    return BundleStatus(
      bundle: bundle,
      state: BundleState.missing,
      detail: 'no resources/codespecs/$name',
      repack: resourcesRepackCommand,
    );
  }
  final atHead = git.showBytes(source);
  if (atHead == null) {
    return BundleStatus(
      bundle: bundle,
      state: BundleState.unmeasured,
      detail: '$source is not at ai_build HEAD',
      repack: resourcesRepackCommand,
    );
  }
  final same = _sameBytes(copy.readAsBytesSync(), atHead);
  return BundleStatus(
    bundle: bundle,
    state: same ? BundleState.fresh : BundleState.stale,
    detail: same ? 'equal to $source' : 'differs from $source at HEAD',
    repack: resourcesRepackCommand,
    changedFiles: same ? const [] : [source],
  );
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

List<BundleStatus> _binaries(_Git git, String aiBuild, String extension) {
  final bin = Directory(p.join(extension, 'bin'));
  final stamps = <File>[
    if (bin.existsSync())
      for (final platform in bin.listSync().whereType<Directory>())
        if (File(p.join(platform.path, 'tomspecs.build.json')).existsSync())
          File(p.join(platform.path, 'tomspecs.build.json')),
  ]..sort((a, b) => a.path.compareTo(b.path));
  if (stamps.isEmpty) {
    return const [
      BundleStatus(
        bundle: 'tomspecs',
        state: BundleState.missing,
        detail: 'no bin/<platform>/tomspecs.build.json: never built here',
        repack: binaryRepackCommand,
      ),
    ];
  }
  final feed = _binaryFeedPaths(aiBuild);
  return [for (final stamp in stamps) _binary(git, stamp, feed)];
}

BundleStatus _binary(_Git git, File stamp, List<String> feed) {
  final platform = p.basename(stamp.parent.path);
  final bundle = 'tomspecs $platform';
  final record = jsonDecode(stamp.readAsStringSync()) as Map<String, dynamic>;
  final clitool = record['clitool'] as Map<String, dynamic>?;
  final from = clitool?['head'] as String?;
  if (from == null || !git.hasCommit(from)) {
    return BundleStatus(
      bundle: bundle,
      state: BundleState.unmeasured,
      detail: from == null
          ? 'the stamp records no ai_build commit'
          : 'the stamp\'s commit ${_short(from)} is not in ai_build',
      repack: binaryRepackCommand,
    );
  }
  final changed = [
    for (final f in git.changedSince(from, feed))
      if (!f.contains('/lib/') || f.endsWith('.dart')) f,
  ];
  final reasons = [
    if (changed.isNotEmpty)
      '${changed.length} source file(s) changed since ${_short(from)}',
    if (clitool?['dirty'] == true)
      'built from uncommitted changes at ${_short(from)}',
  ];
  return BundleStatus(
    bundle: bundle,
    state: reasons.isEmpty ? BundleState.fresh : BundleState.stale,
    detail: reasons.isEmpty
        ? 'built at ${_short(from)}, none of its sources changed since'
        : reasons.join('; '),
    repack: binaryRepackCommand,
    changedFiles: changed,
  );
}

/// The ai_build paths the `tomspecs` binary is built from (the stamp's list,
/// scripts/codespecs-binary-stamp.cjs `feedFiles`), as git pathspecs.
List<String> _binaryFeedPaths(String aiBuild) {
  const clitool = 'tom_specs_clitool';
  final out = [
    '$clitool/lib',
    '$clitool/bin/tomspecs.dart',
    '$clitool/pubspec.yaml',
    '$clitool/pubspec_overrides.yaml',
  ];
  final overrides = File(p.join(aiBuild, clitool, 'pubspec_overrides.yaml'));
  if (overrides.existsSync()) {
    final path = RegExp(r'''^\s+path:\s*['"]?([^'"#\s]+)['"]?''');
    for (final line in overrides.readAsLinesSync()) {
      final m = path.firstMatch(line);
      if (m == null) continue;
      final sibling = p.posix.normalize(p.posix.join(clitool, m[1]!));
      if (sibling.startsWith('..')) continue;
      out
        ..add('$sibling/lib')
        ..add('$sibling/pubspec.yaml');
    }
  }
  return out;
}

String _short(String commit) =>
    commit.length > 8 ? commit.substring(0, 8) : commit;

/// The git questions the report asks of ai_build.
class _Git {
  _Git(this.root);

  final String root;

  ProcessResult _run(List<String> args, {bool binary = false}) =>
      Process.runSync('git', [
        '-C',
        root,
        ...args,
      ], stdoutEncoding: binary ? null : utf8);

  String? head() {
    final r = _run(['rev-parse', 'HEAD']);
    return r.exitCode == 0 ? (r.stdout as String).trim() : null;
  }

  bool hasCommit(String commit) =>
      _run(['cat-file', '-e', '$commit^{commit}']).exitCode == 0;

  List<int>? showBytes(String path) {
    final r = _run(['show', 'HEAD:./$path'], binary: true);
    return r.exitCode == 0 ? r.stdout as List<int> : null;
  }

  String? showText(String path) {
    final bytes = showBytes(path);
    return bytes == null ? null : utf8.decode(bytes);
  }

  /// Files under [paths] (relative to [root]) that differ between [from] and
  /// HEAD, relative to [root], sorted.
  List<String> changedSince(String from, List<String> paths) {
    final r = _run([
      'diff',
      '--name-only',
      '--relative',
      from,
      'HEAD',
      '--',
      ...paths,
    ]);
    if (r.exitCode != 0) return const [];
    return [
      for (final l in (r.stdout as String).split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
    ]..sort();
  }
}

/// The report as text lines, one per copy, then the repack commands.
List<String> renderExtensionBundles(
  ExtensionBundlesReport report, {
  int fileLimit = 5,
}) {
  final out = <String>[];
  final width = report.bundles
      .map((b) => b.bundle.length)
      .fold<int>(0, (a, b) => a > b ? a : b);
  for (final b in report.bundles) {
    out.add(
      '  ${b.bundle.padRight(width)}  ${b.state.name.padRight(10)}  '
      '${b.detail}',
    );
    for (final f in b.changedFiles.take(fileLimit)) {
      out.add('      $f');
    }
    if (b.changedFiles.length > fileLimit) {
      out.add('      … and ${b.changedFiles.length - fileLimit} more');
    }
  }
  return out;
}
