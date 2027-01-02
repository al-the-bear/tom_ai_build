/// `tommigrator`: the migrator of a workspace's `_ai` and workspace files to the latest format major. `check` reports
/// the format major the files are in and what it takes to reach the latest; `migrate` applies the steps (`--dry-run`:
/// the files each step would change, nothing written).
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_build_base/tom_build_base_v2.dart';

import 'format_stamp.dart';
import 'migration.dart';

/// The version `tommigrator` reports.
const String tommigratorVersion = '0.1.0';

const _rootOption = OptionDefinition.option(
  name: 'root',
  description:
      'The workspace\'s Tom root, the folder holding _ai/ (default: the nearest at or above the current folder)',
  valueName: 'path',
);

const _aiOption = OptionDefinition.option(
  name: 'ai',
  description: 'The _ai folder (default: <root>/_ai)',
  valueName: 'path',
);

/// The `tommigrator` tool.
const ToolDefinition tommigratorTool = ToolDefinition(
  name: 'tommigrator',
  description: 'Migrate a workspace\'s _ai and workspace files to the latest format major of the Tom AI Object Models',
  version: tommigratorVersion,
  mode: ToolMode.multiCommand,
  features: NavigationFeatures.minimal,
  prefixlessCommands: true,
  strictCommandOptions: true,
  usageErrorExitCode: 2,
  commands: [
    CommandDefinition(
      name: 'check',
      description:
          'Report the format major the files are in and what reaching the latest takes; exit 1 unless they are '
          'in the latest',
      requiresTraversal: false,
      supportsProjectTraversal: false,
      options: [_rootOption, _aiOption],
      examples: ['tommigrator check', 'tommigrator check --root ~/code/my_root'],
    ),
    CommandDefinition(
      name: 'migrate',
      description:
          'Rewrite the files in the latest format major, stamping each major reached; exit 1 when the '
          'migrator cannot (the extension\'s migrations first, a newer tommigrator)',
      requiresTraversal: false,
      supportsProjectTraversal: false,
      options: [
        _rootOption,
        _aiOption,
        OptionDefinition.flag(name: 'dry-run', description: 'Write nothing; list the files each step would change'),
      ],
      examples: ['tommigrator migrate --dry-run', 'tommigrator migrate'],
    ),
  ],
  helpFooter:
      'Format 16 is the first major the migrator knows; a workspace older than that (or without '
      '_ai/format-version.yaml) is brought to 16 with the Tom AI extension\'s migrations first.',
);

/// The nearest folder at or above [start] that holds an `_ai` folder, or null.
String? findWorkspaceRoot(String start) {
  var dir = p.normalize(p.absolute(start));
  while (true) {
    if (Directory(p.join(dir, '_ai')).existsSync()) return dir;
    final parent = p.dirname(dir);
    if (parent == dir) return null;
    dir = parent;
  }
}

ToolResult _fail(String message, {int exitCode = 1}) {
  stderr.writeln(message);
  return ToolResult.failure(message, exitCode: exitCode);
}

/// The target the options name, or a failure: `--ai` alone names the `_ai` folder (the root is its parent).
({MigrationTarget? target, ToolResult? failure}) _target(Map<String, dynamic> o, String cwd) {
  final ai = o['ai'] as String?;
  final given = o['root'] as String?;
  final root = given != null
      ? p.normalize(p.absolute(given))
      : ai != null
      ? p.dirname(p.normalize(p.absolute(ai)))
      : findWorkspaceRoot(cwd);
  if (root == null) {
    return (target: null, failure: _fail('tommigrator: no _ai folder at or above $cwd; pass --root', exitCode: 2));
  }
  final aiDir = ai != null ? p.normalize(p.absolute(ai)) : p.join(root, '_ai');
  if (!Directory(aiDir).existsSync()) {
    return (target: null, failure: _fail('tommigrator: no _ai folder at $aiDir', exitCode: 2));
  }
  return (target: MigrationTarget(root: root, aiDir: aiDir), failure: null);
}

/// The executors of [tommigratorTool]; [steps] and [latest] replace the migrator's own (tests), [cwd] the current
/// folder the workspace is looked for from, [now] the clock the stamp's date comes from.
Map<String, CommandExecutor> createTommigratorExecutors({
  List<MigrationStep>? steps,
  int latest = latestFormatMajor,
  String? cwd,
  DateTime Function()? now,
}) {
  CallbackExecutor command(
    String name,
    ToolResult Function(MigrationPlan plan, MigrationTarget target, Map<String, dynamic> o) run,
  ) => CallbackExecutor(
    onExecute: (context, _) async => ItemResult.success(path: context.path, name: context.name),
    onExecuteWithoutTraversal: (args) async {
      final o = args.optionsFor(name);
      final found = _target(o, cwd ?? Directory.current.path);
      if (found.failure != null) return found.failure!;
      final target = found.target!;
      final plan = planMigration(readFormatStamp(target.aiDir), steps: steps, latest: latest);
      print('workspace  ${target.root}');
      print('format     ${plan.major ?? '-'} (latest $latest)');
      return run(plan, target, o);
    },
  );

  return {
    'check': command('check', (plan, target, o) {
      for (final s in plan.steps) {
        print('step       ${s.from} → ${s.to}: ${s.description}');
      }
      if (plan.state == MigrationState.upToDate) {
        print('tommigrator: ${plan.message}');
        return const ToolResult.success();
      }
      if (plan.state == MigrationState.migrate) return _fail('tommigrator: ${plan.message}: run tommigrator migrate');
      return _fail('tommigrator: ${plan.message}');
    }),
    'migrate': command('migrate', (plan, target, o) {
      final dryRun = o['dry-run'] == true;
      if (plan.state == MigrationState.upToDate) {
        print('tommigrator: ${plan.message}');
        return const ToolResult.success();
      }
      if (plan.state != MigrationState.migrate) return _fail('tommigrator: ${plan.message}; nothing written');
      final MigrationReport report;
      try {
        report = runMigration(plan, target, dryRun: dryRun, now: now?.call());
      } on Exception catch (e) {
        return _fail('tommigrator: a step failed, the stamp names the last major reached: $e');
      }
      for (final s in report.steps) {
        print('step       ${s.from} → ${s.to}: ${s.files.length} file(s)${dryRun ? ' would change' : ''}');
        for (final f in s.files) {
          print('  $f');
        }
      }
      print(
        dryRun ? 'tommigrator: dry run, nothing written' : 'tommigrator: the files are in format ${plan.latest} now',
      );
      return const ToolResult.success();
    }),
  };
}
