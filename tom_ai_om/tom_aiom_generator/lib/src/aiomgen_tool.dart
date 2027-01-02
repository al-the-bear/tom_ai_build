/// `aiomgen`: the generator of the Tom AI Object Models. Its one command,
/// `generate`, writes every output from tom_aiom_definition (the Dart model
/// in `tom_aiom_dart/` and the JSON schemas in `schemas/`); `--check` writes
/// nothing and fails when a committed output differs from a fresh run.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_build_base/tom_build_base_v2.dart';

import 'generation.dart';

/// The version `aiomgen` reports.
const String aiomgenVersion = '0.1.0';

/// The `aiomgen` tool.
const ToolDefinition aiomgenTool = ToolDefinition(
  name: 'aiomgen',
  description:
      'Generate the Tom AI Object Models (Dart, TypeScript, JSON schemas) '
      'from tom_aiom_definition',
  version: aiomgenVersion,
  mode: ToolMode.multiCommand,
  features: NavigationFeatures.minimal,
  prefixlessCommands: true,
  strictCommandOptions: true,
  usageErrorExitCode: 2,
  commands: [
    CommandDefinition(
      name: 'generate',
      description:
          'Write every output from the definition; with --check write '
          'nothing and fail when a committed output is stale',
      requiresTraversal: false,
      supportsProjectTraversal: false,
      options: [
        OptionDefinition.flag(
          name: 'check',
          description: 'Write nothing; fail when a committed output differs from a fresh run',
        ),
        OptionDefinition.flag(
          name: 'accept-compatible',
          description:
              'Accept the changes the format major check flags as compatible (an equivalent or widened '
              'pattern or rule) and write the new shapes; never with --check',
        ),
        OptionDefinition.option(
          name: 'root',
          description: 'The tom_ai_om folder (default: the folder above the generator)',
          valueName: 'path',
        ),
      ],
      examples: ['aiomgen generate', 'aiomgen generate --check'],
    ),
  ],
  helpFooter:
      'The definition (tom_aiom_definition) is read with the analyzer: run '
      '`dart pub get` there first.',
);

/// The generator's folder: the folder at or above [start] whose
/// `pubspec.yaml` names `tom_aiom_generator` (under `dart run` the script
/// lives in `.dart_tool/`), or null.
String? findGeneratorDir(String start) {
  var dir = p.absolute(start);
  while (true) {
    final pubspec = File(p.join(dir, 'pubspec.yaml'));
    if (pubspec.existsSync() && pubspec.readAsStringSync().startsWith('name: tom_aiom_generator')) return dir;
    final parent = p.dirname(dir);
    if (parent == dir) return null;
    dir = parent;
  }
}

ToolResult _fail(String message, {int exitCode = 1}) {
  stderr.writeln(message);
  return ToolResult.failure(message, exitCode: exitCode);
}

/// The executors of [aiomgenTool]; [generatorDir] is the generator's folder
/// (the default `--root` is its parent).
Map<String, CommandExecutor> createAiomgenExecutors({required String generatorDir}) => {
  'generate': CallbackExecutor(
    onExecute: (context, _) async => ItemResult.success(path: context.path, name: context.name),
    onExecuteWithoutTraversal: (args) async {
      final o = args.optionsFor('generate');
      final check = o['check'] == true;
      final acceptCompatible = o['accept-compatible'] == true;
      if (check && acceptCompatible) return _fail('aiomgen: --accept-compatible writes; not with --check', exitCode: 2);
      final omRoot = p.normalize(p.absolute((o['root'] as String?) ?? p.dirname(generatorDir)));
      final GenerationReport report;
      try {
        report = await generate(
          omRoot: omRoot,
          definitionPath: p.join(omRoot, 'tom_aiom_definition'),
          check: check,
          acceptCompatible: acceptCompatible,
        );
      } on StateError catch (e) {
        return _fail('aiomgen: ${e.message}', exitCode: 2);
      } on Exception catch (e) {
        return _fail('aiomgen: $e', exitCode: 2);
      }
      for (final x in report.problems) {
        print('problem  $x');
      }
      for (final f in report.written) {
        print('written  $f');
      }
      for (final f in report.stale) {
        print('stale    $f');
      }
      for (final n in report.notes) {
        print('note     $n');
      }
      if (!report.ok) {
        return _fail(
          report.problems.isNotEmpty
              ? 'aiomgen: the definition has problems; nothing written'
              : 'aiomgen: ${report.stale.length} output(s) differ from a fresh run: run aiomgen generate',
        );
      }
      print(check ? 'aiomgen: every output equals a fresh run' : 'aiomgen: ${report.written.length} file(s) written');
      return const ToolResult.success();
    },
  ),
};
