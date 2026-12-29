/// `aiomscrub`: the fixture snapshot of the conformance suite. Its one
/// command, `snapshot`, copies the files `fixture_selection.yaml` chooses
/// into `fixtures/`, scrubbed; `--check` writes nothing and fails when the
/// committed snapshot differs from a fresh run.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_build_base/tom_build_base_v2.dart';

import 'identities.dart';
import 'snapshot.dart';

/// The version `aiomscrub` reports.
const String aiomscrubVersion = '0.1.0';

/// The `aiomscrub` tool.
const ToolDefinition aiomscrubTool = ToolDefinition(
  name: 'aiomscrub',
  description:
      'Take the fixture snapshot of the Tom AI Object Models\' conformance '
      'suite: chosen real files copied into fixtures/, everything identifying '
      'replaced',
  version: aiomscrubVersion,
  mode: ToolMode.multiCommand,
  features: NavigationFeatures.minimal,
  prefixlessCommands: true,
  strictCommandOptions: true,
  usageErrorExitCode: 2,
  commands: [
    CommandDefinition(
      name: 'snapshot',
      description:
          'Copy the files of the selection into fixtures/, scrubbed; with '
          '--check write nothing and fail when the snapshot is stale',
      requiresTraversal: false,
      supportsProjectTraversal: false,
      options: [
        OptionDefinition.option(
          name: 'root',
          description: 'The Tom root (default: the folder above holding .tom/tom_root.yaml)',
          valueName: 'path',
        ),
        OptionDefinition.option(
          name: 'selection',
          description: 'The selection file (default: fixture_selection.yaml beside the tool)',
          valueName: 'file',
        ),
        OptionDefinition.option(
          name: 'out',
          description: 'The fixtures folder (default: the suite\'s fixtures/)',
          valueName: 'path',
        ),
        OptionDefinition.flag(
          name: 'check',
          description: 'Write nothing; fail when a fixture differs from a fresh run',
        ),
      ],
      examples: ['aiomscrub snapshot', 'aiomscrub snapshot --check'],
    ),
  ],
  helpFooter:
      'Identities (host names, users, owners, addresses, roots) are read at run '
      'time from .tom/fleet.yaml, repos.yaml, the git identity and the '
      'environment; AIOMSCRUB_EXTRA adds names (comma-separated).',
);

/// The folder holding `.tom/tom_root.yaml` at or above [start], or null.
String? findTomRoot(String start) {
  var dir = p.absolute(start);
  while (true) {
    if (File(p.join(dir, '.tom', 'tom_root.yaml')).existsSync()) return dir;
    final parent = p.dirname(dir);
    if (parent == dir) return null;
    dir = parent;
  }
}

/// The tool's folder: the folder at or above [start] whose `pubspec.yaml`
/// names `tom_aiom_scrub` (under `dart run` the script lives in
/// `.dart_tool/`), or null.
String? findToolDir(String start) {
  var dir = p.absolute(start);
  while (true) {
    final pubspec = File(p.join(dir, 'pubspec.yaml'));
    if (pubspec.existsSync() && pubspec.readAsStringSync().startsWith('name: tom_aiom_scrub')) return dir;
    final parent = p.dirname(dir);
    if (parent == dir) return null;
    dir = parent;
  }
}

ToolResult _fail(String message, {int exitCode = 1}) {
  stderr.writeln(message);
  return ToolResult.failure(message, exitCode: exitCode);
}

/// The executors of [aiomscrubTool]; [toolDir] is the tool's folder (the
/// defaults of `--selection` and `--out` are found from it).
Map<String, CommandExecutor> createAiomscrubExecutors({required String toolDir}) => {
  'snapshot': CallbackExecutor(
    onExecute: (context, _) async => ItemResult.success(path: context.path, name: context.name),
    onExecuteWithoutTraversal: (args) async {
      final o = args.optionsFor('snapshot');
      final root = (o['root'] as String?) ?? findTomRoot(toolDir);
      if (root == null) return _fail('aiomscrub: no Tom root found; pass --root', exitCode: 2);
      final selectionFile = File((o['selection'] as String?) ?? p.join(toolDir, 'fixture_selection.yaml'));
      final Selection selection;
      try {
        selection = Selection.parse(selectionFile.readAsStringSync());
      } on Exception catch (e) {
        return _fail('aiomscrub: ${selectionFile.path}: $e', exitCode: 2);
      }
      final report = takeSnapshot(
        root: p.absolute(root),
        fixturesDir: (o['out'] as String?) ?? p.join(toolDir, '..', 'fixtures'),
        selection: selection,
        identities: Identities.collect(p.absolute(root), extra: Platform.environment['AIOMSCRUB_EXTRA']),
        check: o['check'] == true,
      );
      for (final t in report.written) {
        print('written   $t');
      }
      for (final t in report.stale) {
        print('stale     $t');
      }
      for (final x in report.problems) {
        print('problem   $x');
      }
      print(
        'aiomscrub: ${report.written.length} written, ${report.unchanged.length} unchanged, '
        '${report.stale.length} stale, ${report.problems.length} problem(s)',
      );
      return report.ok ? const ToolResult.success() : _fail('aiomscrub: the snapshot is not clean');
    },
  ),
};
