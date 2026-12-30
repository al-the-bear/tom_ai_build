import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// The tom_om_generator_base package the generator depends on.
String generatorBaseRoot() {
  final config = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map<String, Object?>;
  for (final pkg in (config['packages'] as List).cast<Map<String, Object?>>()) {
    if (pkg['name'] == 'tom_om_generator_base') {
      final uri = Uri.parse(pkg['rootUri'] as String);
      return p.normalize(uri.isAbsolute ? uri.toFilePath() : p.join(p.absolute('.dart_tool'), uri.toFilePath()));
    }
  }
  throw StateError('tom_om_generator_base is not in the package config');
}

/// [packageRoot] with a package config resolving the vocabulary, so the
/// analyzer reads it without `dart pub get`; returns [packageRoot].
String withPackageConfig(String packageRoot, String name) {
  final config =
      '${const JsonEncoder.withIndent('  ').convert({
        'configVersion': 2,
        'packages': [
          {'name': name, 'rootUri': '../', 'packageUri': 'lib/', 'languageVersion': '3.13'},
          {'name': 'tom_om_generator_base', 'rootUri': Uri.directory(generatorBaseRoot()).toString(), 'packageUri': 'lib/', 'languageVersion': '3.13'},
        ],
      })}\n';
  final file = File(p.join(packageRoot, '.dart_tool', 'package_config.json'));
  if (!file.existsSync() || file.readAsStringSync() != config) {
    file
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(config);
  }
  return packageRoot;
}

/// A copy of the fixture definition at [name] under [into].
String copyDefinition(String name, String into) {
  final from = Directory(p.join('test', 'fixtures', name));
  final to = p.join(into, name);
  for (final f in from.listSync(recursive: true).whereType<File>().where((f) => !f.path.contains('.dart_tool'))) {
    final target = File(p.join(to, p.relative(f.path, from: from.path)));
    target.parent.createSync(recursive: true);
    f.copySync(target.path);
  }
  return withPackageConfig(to, name);
}

/// A scratch `tom_ai_om` folder holding a `tom_aiom_dart` package (its
/// pubspec) and a copy of the definition [definition].
({String omRoot, String definition}) scratchOm(String definition) {
  final root = Directory.systemTemp.createTempSync('aiomgen_om_').path;
  File(p.join(root, 'tom_aiom_dart', 'pubspec.yaml'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('name: tom_aiom_dart\npublish_to: none\nenvironment:\n  sdk: ^3.11.4\n');
  return (omRoot: root, definition: copyDefinition(definition, root));
}
