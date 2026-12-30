/// `aiomgen` — generate the Tom AI Object Models from tom_aiom_definition.
///
/// Run `aiomgen --help` for usage.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aiom_generator/tom_aiom_generator.dart';
import 'package:tom_build_base/tom_build_base_v2.dart';

Future<void> main(List<String> args) async {
  final generatorDir =
      findGeneratorDir(p.fromUri(Platform.script)) ??
      findGeneratorDir(Directory.current.path) ??
      Directory.current.path;
  await runWithConsoleMarkdown(() async {
    final runner = ToolRunner(
      tool: aiomgenTool,
      executors: createAiomgenExecutors(generatorDir: generatorDir),
    );
    await runner.runToCompletion(ToolRunner.normalizeArgs(args));
  });
}
