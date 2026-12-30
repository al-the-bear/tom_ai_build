/// The schema comparison: for every pair of `schema_comparison.yaml`, the
/// generated schema against the hand-kept one it replaces —
///
/// 1. the same verdict on every snapshot file of the pair's fixture folders;
/// 2. the same verdict on the guard's own example files;
/// 3. a structural report, every difference allowed by an allow-list entry
///    with a reason (an entry that no longer matches is a finding too).
///
/// The hand-kept schemas are read from the Tom root's `.tom/json-schema/` and
/// `_ai/schemas/`: they are not branched, so the comparison follows `main`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aibuild_base/json_schema.dart';
import 'package:yaml/yaml.dart';

import 'structure.dart';

/// One allowed structural difference, with why it is accepted.
class AllowedDifference {
  /// Creates an entry.
  const AllowedDifference(this.path, this.keyword, this.reason);

  /// The schema path of the difference.
  final String path;

  /// The keyword that differs.
  final String keyword;

  /// Why the difference is accepted (it changes no verdict on the files).
  final String reason;
}

/// One pair: a generated schema and the hand-kept schema it replaces.
class SchemaPair {
  /// Creates a pair.
  const SchemaPair({
    required this.generated,
    required this.handKept,
    required this.fixtures,
    required this.guardFiles,
    required this.allowed,
  });

  /// The generated schema, relative to `tom_ai_om/schemas/`.
  final String generated;

  /// The hand-kept schema, relative to the Tom root.
  final String handKept;

  /// The snapshot folders whose files the schema covers, relative to the
  /// conformance suite's `fixtures/`.
  final List<String> fixtures;

  /// The guard's own example files, relative to the Tom root.
  final List<String> guardFiles;

  /// The accepted structural differences.
  final List<AllowedDifference> allowed;
}

/// The pairs of the comparison file [text]; throws [FormatException] when an
/// entry is malformed or an allow-list entry has no reason.
List<SchemaPair> parsePairs(String text) {
  final doc = loadYaml(text);
  if (doc is! Map || doc['pairs'] is! List) throw const FormatException('schema_comparison.yaml needs a pairs list');
  return [
    for (final e in doc['pairs'] as List)
      if (e is Map && e['generated'] is String && e['handKept'] is String)
        SchemaPair(
          generated: e['generated'] as String,
          handKept: e['handKept'] as String,
          fixtures: [for (final f in (e['fixtures'] as List? ?? const [])) '$f'],
          guardFiles: [for (final f in (e['guardFiles'] as List? ?? const [])) '$f'],
          allowed: [
            for (final a in (e['allowed'] as List? ?? const []))
              if (a is Map &&
                  a['path'] is String &&
                  a['keyword'] is String &&
                  a['reason'] is String &&
                  (a['reason'] as String).trim().isNotEmpty)
                AllowedDifference(a['path'] as String, a['keyword'] as String, a['reason'] as String)
              else
                throw FormatException('an allowed entry of ${e['generated']} needs path, keyword and a reason: $a'),
          ],
        )
      else
        throw FormatException('a pair needs generated and handKept: $e'),
  ];
}

/// The outcome of one pair.
class PairReport {
  /// Creates a report for [pair].
  PairReport(this.pair);

  /// The pair.
  final SchemaPair pair;

  /// The files checked, relative to their root (`fixtures/…` or the Tom root).
  final List<String> files = [];

  /// Files on which the two schemas disagree, each with the first error of
  /// the side that rejects it.
  final List<String> verdictMismatches = [];

  /// Structural differences no allow-list entry accepts.
  final List<StructureDifference> unallowed = [];

  /// Allow-list entries that match no difference any more.
  final List<AllowedDifference> staleAllowed = [];

  /// Every structural difference, allowed or not (the report).
  final List<StructureDifference> differences = [];

  /// Whether the pair passes.
  bool get passed => verdictMismatches.isEmpty && unallowed.isEmpty && staleAllowed.isEmpty;
}

/// A YAML or JSON file's content as plain JSON values.
Object? readDocument(File file) {
  final text = file.readAsStringSync();
  return file.path.endsWith('.json') ? jsonDecode(text) : _plain(loadYaml(text));
}

Object? _plain(Object? v) {
  if (v is YamlMap) return {for (final e in v.entries) '${e.key}': _plain(e.value)};
  if (v is YamlList) return [for (final e in v) _plain(e)];
  return v;
}

/// Compares [pair]: the generated schema from [schemasRoot], the hand-kept
/// one and the guard files from [tomRoot], the snapshot from [fixturesRoot].
PairReport comparePair(
  SchemaPair pair, {
  required String schemasRoot,
  required String tomRoot,
  required String fixturesRoot,
}) {
  final report = PairReport(pair);
  final generated = jsonDecode(File(p.join(schemasRoot, pair.generated)).readAsStringSync()) as Map<String, Object?>;
  final handKept = jsonDecode(File(p.join(tomRoot, pair.handKept)).readAsStringSync()) as Map<String, Object?>;
  final registry = JsonSchemaRegistry.withMetaSchemas();
  final g = JsonSchemaValidator(generated, registry: registry);
  final h = JsonSchemaValidator(handKept, registry: registry);
  void verdict(File file, String name) {
    report.files.add(name);
    final Object? doc;
    try {
      doc = readDocument(file);
    } on Exception catch (e) {
      report.verdictMismatches.add('$name: does not parse: $e');
      return;
    }
    final he = h.errors(doc), ge = g.errors(doc);
    if (he.isEmpty != ge.isEmpty) {
      final first = (he.isEmpty ? ge : he).first;
      report.verdictMismatches.add(
        '$name: hand-kept ${he.isEmpty ? 'accepts' : 'rejects'}, generated ${ge.isEmpty ? 'accepts' : 'rejects'} '
        '(${first.keyword} at /${first.path.join('/')}: ${first.message})',
      );
    }
  }

  for (final folder in pair.fixtures) {
    final dir = Directory(p.join(fixturesRoot, folder));
    final files = dir.existsSync()
        ? (dir
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => RegExp(r'\.(ya?ml|json)$').hasMatch(f.path))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path)))
        : <File>[];
    if (files.isEmpty) report.verdictMismatches.add('fixtures/$folder: no snapshot file');
    for (final f in files) {
      verdict(f, 'fixtures/${p.posix.joinAll(p.split(p.relative(f.path, from: fixturesRoot)))}');
    }
  }
  for (final guard in pair.guardFiles) {
    final f = File(p.join(tomRoot, guard));
    if (!f.existsSync()) {
      report.verdictMismatches.add('$guard: no such guard file');
      continue;
    }
    verdict(f, guard);
  }
  report.differences.addAll(compareStructure(normalizeSchema(handKept), normalizeSchema(generated)));
  final used = <AllowedDifference>{};
  for (final d in report.differences) {
    final allow = pair.allowed.where((a) => a.path == d.path && a.keyword == d.keyword).firstOrNull;
    if (allow == null) {
      report.unallowed.add(d);
    } else {
      used.add(allow);
    }
  }
  report.staleAllowed.addAll(pair.allowed.where((a) => !used.contains(a)));
  return report;
}

/// The folder holding `.tom/tom_root.yaml` at or above [start], or null.
String? findTomRoot(String start) {
  var dir = p.absolute(start);
  while (true) {
    if (File(p.join(dir, '.tom', 'tom_root.yaml')).existsSync()) return dir;
    final parent = p.dirname(dir);
    if (parent == dir) return null;
    dir = parent;
  }
}
