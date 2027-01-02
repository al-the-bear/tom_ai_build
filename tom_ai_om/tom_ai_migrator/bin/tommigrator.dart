/// `tommigrator` — migrate a workspace's `_ai` and workspace files to the latest format major.
///
/// Run `tommigrator --help` for usage.
library;

import 'package:tom_ai_migrator/tom_ai_migrator.dart';
import 'package:tom_build_base/tom_build_base_v2.dart';

Future<void> main(List<String> args) async {
  await runWithConsoleMarkdown(() async {
    final runner = ToolRunner(tool: tommigratorTool, executors: createTommigratorExecutors());
    await runner.runToCompletion(ToolRunner.normalizeArgs(args));
  });
}
