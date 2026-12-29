/// `aiomgen` — generate the Tom AI Object Models from tom_aiom_definition.
///
/// Run `aiomgen --help` for usage.
library;

import 'package:tom_build_base/tom_build_base_v2.dart';
import 'package:tom_aiom_generator/tom_aiom_generator.dart';

Future<void> main(List<String> args) async {
  await runWithConsoleMarkdown(() async {
    final runner = ToolRunner(tool: aiomgenTool, executors: createAiomgenExecutors());
    await runner.runToCompletion(ToolRunner.normalizeArgs(args));
  });
}
