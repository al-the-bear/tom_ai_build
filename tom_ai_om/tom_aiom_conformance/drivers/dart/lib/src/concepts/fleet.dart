/// The `fleet` concept (`.tom/fleet.yaml`, the FOM) on the Dart side: read
/// with the generated `FleetFile` of tom_aiom_dart. A writer comes with the
/// FOM's readers and writers in tom_aibuild_base; until then the round-trip
/// and edit cases of the concept are not run.
library;

import 'package:tom_aiom_dart/tom_aiom_dart.dart';
import 'package:yaml/yaml.dart';

import '../case_table.dart';
import '../runner.dart';

/// The fleet file's reader.
class FleetConcept implements ConceptImplementation {
  /// Creates the implementation.
  const FleetConcept();

  @override
  ConceptDocument read(String text) {
    final Object? json;
    try {
      json = plainYaml(loadYaml(text));
    } on YamlException catch (e) {
      throw ConformanceRejection('parse', '', e.message);
    }
    if (json is! Map<String, Object?>) throw const ConformanceRejection('typeMismatch', '', 'expected an object');
    final FleetFile fleet;
    try {
      fleet = FleetFile.fromJson(json);
    } on AiomFormatException catch (e) {
      throw ConformanceRejection(e.code, e.path, e.message);
    }
    final issues = fleet.validate();
    if (issues.isNotEmpty) throw ConformanceRejection(issues.first.code, issues.first.path, issues.first.message);
    return _FleetDocument(fleet);
  }
}

class _FleetDocument implements ConceptDocument {
  _FleetDocument(this.fleet);

  final FleetFile fleet;

  @override
  Object? toJson() => fleet.toJson();

  @override
  void applyEdit(CaseEdit edit) => throw UnsupportedError('the fleet file has no writer yet');

  @override
  String write() => throw UnsupportedError('the fleet file has no writer yet');
}

/// A YAML document as plain JSON values (maps with string keys, lists).
Object? plainYaml(Object? value) {
  if (value is YamlMap) return {for (final e in value.entries) '${e.key}': plainYaml(e.value)};
  if (value is YamlList) return [for (final e in value) plainYaml(e)];
  return value;
}
