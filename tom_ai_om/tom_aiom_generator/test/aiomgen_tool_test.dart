// aiomgen's command in process: a usage error, a root without a definition,
// and the generator folder found from a path inside it.
import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aiom_generator/tom_aiom_generator.dart';
import 'package:tom_build_base/tom_build_base_v2.dart';

Future<ToolResult> _run(List<String> args) => runZoned(
  () => ToolRunner(
    tool: aiomgenTool,
    executors: createAiomgenExecutors(generatorDir: Directory.current.path),
    output: StringBuffer(),
    errorOutput: StringBuffer(),
  ).run(args),
  zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) {}),
);

void main() {
  test('AIOMGEN-1: an unknown option is a usage error', () async {
    final result = await _run(['generate', '--nope']);
    expect(result.success, isFalse);
    expect(result.exitCode, 2);
  });

  test('AIOMGEN-2: a root without a definition is refused, nothing written', () async {
    final root = Directory.systemTemp.createTempSync('aiomgen_empty_');
    addTearDown(() => root.deleteSync(recursive: true));
    final result = await _run(['generate', '--root', root.path]);
    expect(result.success, isFalse);
    expect(result.exitCode, 2);
    expect(root.listSync(), isEmpty);
  });

  test('AIOMGEN-3: the generator folder is found from a path inside it', () {
    final here = Directory.current.path;
    expect(findGeneratorDir(p.join(here, 'lib', 'src')), here);
    expect(findGeneratorDir(Directory.systemTemp.path), isNull);
  });
}
