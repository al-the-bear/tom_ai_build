/// One generator run: the outputs of the definition — `tom_aiom_dart`'s
/// libraries and the JSON schemas — written into `tom_ai_om/` with the base's
/// package-tree writer, or, with `check`, compared with what is committed.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_om_generator_base/tom_om_generator_base.dart';

import 'dart_emitter.dart';
import 'definition.dart';
import 'format_major.dart';
import 'ts_emitter.dart';

/// The manifest of the generated schemas (in `schemas/`): the definition
/// hash and the schema files. The schemas themselves carry no stamp, so
/// they stay comparable with the hand-kept schemas they replace.
const String schemaManifestName = 'aiom_generated.json';

/// The outputs of one run, by output root (`tom_aiom_dart`, `schemas`), each
/// relative path → content.
typedef GeneratorOutputs = Map<String, Map<String, String>>;

/// The snake_case form of a class name (`FleetFile` → `fleet_file`).
String snakeCase(String name) =>
    name.replaceAllMapped(RegExp(r'(?<=[a-z0-9])([A-Z])|(?<=[A-Z])([A-Z])(?=[a-z])'), (m) => '_${m[0]}').toLowerCase();

/// The schemas of [definition]: one per concept targeting `schema` whose
/// file has a schema (YAML or JSON) or that is an output document (a
/// schema identity and no file: the JSON a command prints, decision
/// DP-part-dart-models-1), at `<model>/<concept>.schema.json`, and the
/// manifest.
Map<String, String> emitSchemas(AiomDefinition definition) {
  final writer = JsonSchemaWriter(definition.classes, definition.enums);
  final files = <String, String>{};
  for (final m in definition.models) {
    for (final c in m.classes) {
      final storage = c.concept.storage;
      final outputDocument = storage == null && c.concept.schemaId != null;
      final hasSchema = outputDocument || (storage != null && storage.hasSchemaFile);
      if (!hasSchema || !c.concept.targets.contains(LanguageTarget.schema)) continue;
      files['${m.name}/${snakeCase(c.name)}.schema.json'] = JsonSchemaWriter.encode(writer.schemaFor(c.name));
    }
  }
  final names = files.keys.toList()..sort();
  files[schemaManifestName] =
      '${const JsonEncoder.withIndent('  ').convert({r'$comment': 'Written by aiomgen from tom_aiom_definition. Do not edit.', 'definitionHash': definition.hash, 'schemas': names})}\n';
  return files;
}

/// The result of a run.
class GenerationReport {
  /// Problems of the definition or the emitters; nothing is written while
  /// there are any.
  final List<String> problems = [];

  /// Files written (created, changed or deleted), `<root>/<path>`.
  final List<String> written = [];

  /// Models whose format major was raised, each with what the new major asks for (not a problem).
  final List<String> notes = [];

  /// With `check`: outputs that differ from a fresh run, `<root>/<path>`.
  final List<String> stale = [];

  /// Whether the run wrote (or, with `check`, found) everything in order.
  bool get ok => problems.isEmpty && stale.isEmpty;
}

/// The options the TypeScript output is formatted with: given in full, and
/// no configuration file read, so nothing outside the generator changes the
/// bytes.
const List<String> prettierOptions = [
  '--no-config',
  '--no-editorconfig',
  '--print-width',
  '120',
  '--single-quote',
  '--trailing-comma',
  'all',
  '--end-of-line',
  'lf',
];

/// The pinned formatter of the TypeScript output: `tom_aiom_ts`'s own
/// prettier (its `package.json` pins the version), run with node.
String defaultPrettierScript(String omRoot) =>
    p.join(omRoot, 'tom_aiom_ts', 'node_modules', 'prettier', 'bin', 'prettier.cjs');

/// [source] formatted by the prettier at [script] as the file [path].
Future<String> formatTypeScript(String source, String path, String script) async {
  final process = await Process.start('node', [script, '--stdin-filepath', path, ...prettierOptions]);
  process.stdin.write(source);
  await process.stdin.close();
  final out = process.stdout.transform(utf8.decoder).join();
  final err = process.stderr.transform(utf8.decoder).join();
  final code = await process.exitCode;
  if (code != 0) throw FormatException('prettier failed on $path: ${await err}');
  return out;
}

/// The outputs of [definition]: the Dart sources formatted for the package
/// at [dartPackage] (its pubspec gives the language version), the
/// TypeScript sources formatted by the prettier at [prettierScript].
Future<GeneratorOutputs> buildOutputs(
  AiomDefinition definition,
  String dartPackage,
  List<String> problems, {
  required String prettierScript,
}) async {
  problems.addAll(definition.findings.map((f) => 'definition: $f'));
  if (problems.isNotEmpty) return const {};
  final dart = emitDart(definition);
  final ts = emitTypeScript(definition);
  problems
    ..addAll(dart.findings.map((f) => 'dart: $f'))
    ..addAll(ts.findings.map((f) => 'typescript: $f'));
  if (problems.isNotEmpty) return const {};
  if (!File(prettierScript).existsSync()) {
    problems.add('typescript: no prettier at $prettierScript: run npm install in tom_aiom_ts');
    return const {};
  }
  final format = DartFormat();
  final dartFiles = <String, String>{};
  for (final e in dart.files.entries) {
    try {
      dartFiles[e.key] = format.format(e.value, path: p.join(dartPackage, e.key));
    } on DartFormatFailure catch (x) {
      problems.add('dart: ${e.key} does not parse: $x');
    }
  }
  final tsFiles = <String, String>{};
  for (final e in ts.files.entries) {
    try {
      tsFiles[e.key] = await formatTypeScript(e.value, e.key, prettierScript);
    } on FormatException catch (x) {
      problems.add('typescript: ${x.message}');
    }
  }
  return {
    'tom_aiom_dart': dartFiles,
    'tom_aiom_ts': tsFiles,
    'schemas': {...emitSchemas(definition), ...emitFormatShapes(definition)},
  };
}

/// Generates every output of the definition at [definitionPath] into
/// [omRoot] (the `tom_ai_om` folder); with [check], writes nothing and
/// reports the outputs that differ from a fresh run. A breaking change within a model's format major (against the
/// committed shapes, `format_major.dart`) is a problem: nothing is written; with [acceptCompatible] (never with
/// [check]) the author accepts the acceptable ones as compatible, reported as notes. [prettierScript]
/// defaults to `tom_aiom_ts`'s pinned prettier ([defaultPrettierScript]).
Future<GenerationReport> generate({
  required String omRoot,
  required String definitionPath,
  bool check = false,
  bool acceptCompatible = false,
  String? prettierScript,
}) async {
  if (check && acceptCompatible) throw ArgumentError('acceptCompatible writes the shapes; it does not go with check');
  final report = GenerationReport();
  final definition = await AiomDefinition.read(definitionPath);
  final schemasDir = p.join(omRoot, 'schemas');
  if (definition.findings.isEmpty) {
    final format = formatMajorProblems(definition, schemasDir, acceptCompatible: acceptCompatible);
    report.problems.addAll(format.problems);
    if (report.problems.isNotEmpty) return report;
    report.notes.addAll(format.accepted);
    report.notes.addAll(raisedMajors(definition, schemasDir));
  }
  final outputs = await buildOutputs(
    definition,
    p.join(omRoot, 'tom_aiom_dart'),
    report.problems,
    prettierScript: prettierScript ?? defaultPrettierScript(omRoot),
  );
  if (report.problems.isNotEmpty) return report;
  for (final MapEntry(key: root, value: files) in outputs.entries) {
    final dir = p.join(omRoot, root);
    if (check) {
      report.stale.addAll(staleOutputs(dir, files).map((f) => '$root/$f'));
    } else {
      final result = PackageTreeWriter(dir).write(files);
      for (final e in result.files.entries) {
        if (e.value != TreeFileStatus.unchanged) report.written.add('$root/${e.key}');
      }
    }
  }
  return report;
}

/// The files under [dir] that differ from [files]: missing or changed
/// outputs, and files the writer's ledger lists that a fresh run no longer
/// writes. Sorted.
List<String> staleOutputs(String dir, Map<String, String> files) {
  final stale = <String>{};
  for (final e in files.entries) {
    final f = File(p.join(dir, e.key));
    if (!f.existsSync() || f.readAsStringSync() != e.value) stale.add(e.key);
  }
  final ledger = File(p.join(dir, PackageTreeWriter.defaultLedgerFileName));
  if (ledger.existsSync()) {
    for (final line in const LineSplitter().convert(ledger.readAsStringSync())) {
      final path = line.trim();
      if (path.isNotEmpty && !path.startsWith('#') && !files.containsKey(path)) stale.add(path);
    }
  }
  return stale.toList()..sort();
}
