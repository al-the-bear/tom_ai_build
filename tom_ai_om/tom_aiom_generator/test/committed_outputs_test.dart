// The outputs committed in tom_ai_om equal a fresh run of the real
// definition (what `aiomgen generate --check` checks).
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aiom_generator/tom_aiom_generator.dart';

void main() {
  test('AIOMGEN-COMMIT-1: the committed outputs equal a fresh run of tom_aiom_definition', () async {
    final omRoot = p.dirname(Directory.current.path);
    final definition = p.join(omRoot, 'tom_aiom_definition');
    if (!File(p.join(definition, '.dart_tool', 'package_config.json')).existsSync()) {
      markTestSkipped('run dart pub get in tom_aiom_definition first');
      return;
    }
    final report = await generate(omRoot: omRoot, definitionPath: definition, check: true);
    expect(report.problems, isEmpty);
    expect(report.stale, isEmpty, reason: 'run aiomgen generate');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
