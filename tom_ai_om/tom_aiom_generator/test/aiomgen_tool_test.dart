// aiomgen's command: with no concept defined it generates and checks nothing
// and succeeds; an unknown option is a usage error.
import 'dart:async';

import 'package:test/test.dart';
import 'package:tom_aiom_generator/tom_aiom_generator.dart';
import 'package:tom_build_base/tom_build_base_v2.dart';

Future<(ToolResult, List<String>)> _run(List<String> args, {List<GeneratedOutput> Function()? outputs}) async {
  final printed = <String>[];
  final result = await runZoned(
    () => ToolRunner(
      tool: aiomgenTool,
      executors: outputs == null ? createAiomgenExecutors() : createAiomgenExecutors(outputs: outputs),
      output: StringBuffer(),
      errorOutput: StringBuffer(),
    ).run(args),
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => printed.add(line)),
  );
  return (result, printed);
}

void main() {
  test('AIOMGEN-1: no concept is defined: generate writes nothing and succeeds', () async {
    expect(generateOutputs(), isEmpty);
    final (result, printed) = await _run(['generate']);
    expect(result.success, isTrue);
    expect(printed, ['aiomgen: no concept is defined yet: nothing to generate']);
  });

  test('AIOMGEN-2: generate --check checks nothing and succeeds', () async {
    final (result, printed) = await _run(['generate', '--check']);
    expect(result.success, isTrue);
    expect(printed, ['aiomgen: no concept is defined yet: nothing to check']);
  });

  test('AIOMGEN-3: outputs to write fail until writing is implemented', () async {
    final (result, _) = await _run(['generate'], outputs: () => const [GeneratedOutput('schemas/x.json', '{}')]);
    expect(result.success, isFalse);
  });

  test('AIOMGEN-4: an unknown option is a usage error', () async {
    final (result, _) = await _run(['generate', '--nope']);
    expect(result.success, isFalse);
    expect(result.exitCode, 2);
  });
}
