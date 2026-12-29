/// `aiomgen`: the generator of the Tom AI Object Models. Its one command,
/// `generate`, writes every output from tom_aiom_definition (the Dart and
/// TypeScript models and the JSON schemas); `--check` writes nothing and
/// fails when a committed output differs from a fresh run.
library;

import 'package:tom_build_base/tom_build_base_v2.dart';

/// The version `aiomgen` reports.
const String aiomgenVersion = '0.1.0';

/// One output the generator writes: the file, relative to `tom_ai_om/`.
class GeneratedOutput {
  /// Creates an output.
  const GeneratedOutput(this.path, this.content);

  /// The file, relative to `tom_ai_om/`, with `/`.
  final String path;

  /// The file's content.
  final String content;
}

/// The outputs of the definition as it stands. No concept is defined yet,
/// so there is nothing to write.
List<GeneratedOutput> generateOutputs() => const [];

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
          description:
              'Write nothing; fail when a committed output differs from a '
              'fresh run',
        ),
      ],
      examples: ['aiomgen generate', 'aiomgen generate --check'],
    ),
  ],
);

/// The executors of [aiomgenTool]; [outputs] gives the outputs of the
/// definition (default: [generateOutputs]).
Map<String, CommandExecutor> createAiomgenExecutors({List<GeneratedOutput> Function() outputs = generateOutputs}) => {
  'generate': CallbackExecutor(
    onExecute: (context, _) async => ItemResult.success(path: context.path, name: context.name),
    onExecuteWithoutTraversal: (args) async {
      final check = args.optionsFor('generate')['check'] == true;
      final written = outputs();
      if (written.isEmpty) {
        print(
          check
              ? 'aiomgen: no concept is defined yet: nothing to check'
              : 'aiomgen: no concept is defined yet: nothing to generate',
        );
        return const ToolResult.success();
      }
      return ToolResult.failure('aiomgen: writing outputs is not implemented yet (${written.length} output(s))');
    },
  ),
};
