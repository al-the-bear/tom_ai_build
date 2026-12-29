// The definition's shape: one library per model, and no package of tom_ai_om
// depends on the definition at run time (only as a dev dependency).
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aiom_definition/tom_aiom_definition.dart' as definition;
import 'package:yaml/yaml.dart';

final _omRoot = p.normalize(p.join(Directory.current.path, '..'));

void main() {
  test('AIOMDEF-1: one library per model', () {
    expect(
      [definition.bkomModelName, definition.wsomModelName, definition.fomModelName, definition.pomModelName],
      ['BKOM', 'WSOM', 'FOM', 'POM'],
    );
    for (final model in ['bkom', 'wsom', 'fom', 'pom']) {
      expect(File(p.join('lib', '$model.dart')).existsSync(), isTrue, reason: model);
    }
  });

  test('AIOMDEF-2: no package of tom_ai_om depends on the definition at run time', () {
    final pubspecs = Directory(_omRoot)
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (f) => p.basename(f.path) == 'pubspec.yaml' && !f.path.contains('${p.separator}.dart_tool${p.separator}'),
        );
    final offenders = [
      for (final f in pubspecs)
        if (((loadYaml(f.readAsStringSync()) as Map)['dependencies'] as Map?)?.containsKey('tom_aiom_definition') ??
            false)
          p.relative(f.path, from: _omRoot),
    ];
    expect(offenders, isEmpty);
  });
}
