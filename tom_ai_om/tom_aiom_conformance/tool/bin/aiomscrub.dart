/// `aiomscrub` — take the fixture snapshot of the conformance suite.
///
/// Run `aiomscrub --help` for usage.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aiom_scrub/tom_aiom_scrub.dart';
import 'package:tom_build_base/tom_build_base_v2.dart';

Future<void> main(List<String> args) async {
  final toolDir =
      findToolDir(p.fromUri(Platform.script)) ?? findToolDir(Directory.current.path) ?? Directory.current.path;
  await runWithConsoleMarkdown(() async {
    final runner = ToolRunner(
      tool: aiomscrubTool,
      executors: createAiomscrubExecutors(toolDir: toolDir),
    );
    await runner.runToCompletion(ToolRunner.normalizeArgs(args));
  });
}
