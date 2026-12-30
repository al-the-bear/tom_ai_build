/// The rule sets of scripted checks tomspecs brings with it, and how a
/// project's `checks/scripted_checks.yaml` uses them.
///
/// A rule set is a folder `rule_sets/<set>/` of this package: its
/// `<set>.rule-set.yaml` (a `description` and `checks`, each with its `id`,
/// `script`, `severity`, optional `documents` and default `params`) and the
/// D4rt scripts it names. `tool/bundle_rule_sets.dart` copies them into
/// `bundled_rule_sets.g.dart`, so the binary carries them: a set is versioned
/// with tomspecs. A parameter a set writes `null` is the project's to give.
///
/// A project's configuration takes, beside its own `checks`:
///
/// - `extends: [tomspecs:<set>, ...]` — the sets' checks, in order;
/// - `overrides: {<check>: {params, severity, documents}}` — a check's
///   parameters (each one given replaces the set's), severity or documents;
/// - `disabled: [<check>, ...]` — checks not run.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'bundled_rule_sets.g.dart';
import 'dart_format.dart';

export 'bundled_rule_sets.g.dart' show tomSpecsBundledRuleSets;

/// The severities a configured check takes.
const scriptedCheckSeverities = ['finding', 'warning'];

/// How a configuration names a bundled rule set: `tomspecs:<set>`.
const ruleSetScheme = 'tomspecs:';

/// The keys of a project's configuration.
const scriptedChecksKeys = ['extends', 'overrides', 'disabled', 'checks'];

/// The keys of an override.
const scriptedCheckOverrideKeys = ['params', 'severity', 'documents'];

/// One check of a rule set, as its `<set>.rule-set.yaml` declares it.
class RuleSetCheck {
  /// The check [id] running [script] (its file name) with [source].
  const RuleSetCheck({
    required this.id,
    required this.script,
    required this.source,
    required this.severity,
    required this.documents,
    required this.params,
  });

  /// Its id.
  final String id;

  /// Its script's file name in the set's folder.
  final String script;

  /// The script's source.
  final String source;

  /// Its default severity.
  final String severity;

  /// Its default documents; empty: every one.
  final List<String> documents;

  /// Its default parameters; `null`: the project's to give.
  final Map<String, Object?> params;
}

/// A rule set: a named list of checks with their defaults.
class RuleSet {
  /// The set [name] described by [description] with [checks].
  const RuleSet(this.name, this.description, this.checks);

  /// Its name, without the scheme: `registry-identifiers`.
  final String name;

  /// What its checks hold.
  final String description;

  /// Its checks, in order.
  final List<RuleSetCheck> checks;

  /// The set [name] from its folder's [files] (file name → text): its
  /// `<name>.rule-set.yaml` and the scripts it names. Throws a
  /// [FormatException] for a set file missing or malformed, a script
  /// missing, an unknown severity or an id twice.
  static RuleSet fromFiles(String name, Map<String, String> files) {
    final file = '$name.rule-set.yaml';
    final text = files[file];
    if (text == null) throw FormatException('$ruleSetScheme$name: no $file');
    final doc = loadYaml(text);
    final list = doc is Map ? doc['checks'] : null;
    if (list is! List || list.isEmpty) {
      throw FormatException('$file: a map with a `checks` list expected');
    }
    final checks = <RuleSetCheck>[];
    for (final c in list) {
      if (c is! Map || c['id'] == null || c['script'] == null) {
        throw FormatException('$file: every check needs an id and a script');
      }
      final id = '${c['id']}';
      if (checks.any((x) => x.id == id)) {
        throw FormatException('$file: the id $id twice');
      }
      final script = '${c['script']}';
      final source = files[script];
      if (source == null) {
        throw FormatException('$file: $id names $script, not in the set');
      }
      final severity = '${c['severity'] ?? 'warning'}';
      _checkSeverity(file, id, severity);
      checks.add(
        RuleSetCheck(
          id: id,
          script: script,
          source: source,
          severity: severity,
          documents: [for (final d in (c['documents'] as List?) ?? []) '$d'],
          params: _params(c['params']),
        ),
      );
    }
    return RuleSet(name, '${(doc as Map)['description'] ?? ''}', checks);
  }
}

/// The rule sets tomspecs brings with it, by name.
final Map<String, RuleSet> bundledRuleSets = {
  for (final e in tomSpecsBundledRuleSets.entries)
    e.key: RuleSet.fromFiles(e.key, e.value),
};

/// A check of a project's configuration, resolved: its own, or a set's with
/// the project's overrides.
class ResolvedScriptedCheck {
  /// The check [id] running [source] (named [scriptPath]) with [severity]
  /// over [documents] with [params]; [ruleSet] the set it comes from.
  const ResolvedScriptedCheck({
    required this.id,
    required this.scriptPath,
    required this.severity,
    required this.documents,
    required this.params,
    this.source,
    this.ruleSet,
  });

  /// Its id.
  final String id;

  /// The script's path, or `tomspecs:<set>/<file>` for a set's.
  final String scriptPath;

  /// `finding` or `warning`.
  final String severity;

  /// The documents it reads; empty: every one.
  final Set<String> documents;

  /// Its parameters.
  final Map<String, Object?> params;

  /// The script's source, for a set's check; null: read [scriptPath].
  final String? source;

  /// The set it comes from (`tomspecs:<set>`), or null.
  final String? ruleSet;
}

/// The checks of the configuration [yaml] (a file in [folder], named [name]
/// in messages), the sets it extends taken from [sets] (default the bundled
/// ones). Throws a [FormatException] for an unknown key, set, check or
/// parameter, a check id twice, an unknown severity, or a parameter a set
/// leaves to the project that the project does not give.
List<ResolvedScriptedCheck> resolveScriptedChecks(
  String yaml,
  String folder, {
  String name = 'scripted_checks.yaml',
  Map<String, RuleSet>? sets,
}) {
  final known = sets ?? bundledRuleSets;
  final doc = loadYaml(yaml);
  if (doc is! Map) throw FormatException('$name: a map expected');
  for (final k in doc.keys) {
    if (!scriptedChecksKeys.contains('$k')) {
      throw FormatException(
        '$name: unknown key `$k` (${scriptedChecksKeys.join(', ')})',
      );
    }
  }
  if (doc['extends'] == null && doc['checks'] == null) {
    throw FormatException('$name: give `checks`, `extends` or both');
  }
  final out = <ResolvedScriptedCheck>[];
  final fromSet = <String, RuleSetCheck>{};
  for (final ref in _list(doc['extends'], name, 'extends')) {
    if (!ref.startsWith(ruleSetScheme) ||
        !known.containsKey(ref.substring(ruleSetScheme.length))) {
      throw FormatException(
        '$name: unknown rule set `$ref` '
        '(${[for (final s in known.keys) '$ruleSetScheme$s'].join(', ')})',
      );
    }
    final set = known[ref.substring(ruleSetScheme.length)]!;
    for (final c in set.checks) {
      if (out.any((x) => x.id == c.id)) {
        throw FormatException('$name: the check ${c.id} twice ($ref)');
      }
      fromSet[c.id] = c;
      out.add(
        ResolvedScriptedCheck(
          id: c.id,
          scriptPath: '$ref/${c.script}',
          severity: c.severity,
          documents: c.documents.toSet(),
          params: c.params,
          source: c.source,
          ruleSet: ref,
        ),
      );
    }
  }
  final own = doc['checks'];
  if (own != null && own is! List) {
    throw FormatException('$name: `checks` is a list');
  }
  for (final c in (own as List?) ?? const []) {
    if (c is! Map || c['id'] == null || c['script'] == null) {
      throw FormatException('$name: every check needs an id and a script');
    }
    final id = '${c['id']}';
    final set = out.where((x) => x.id == id).firstOrNull?.ruleSet;
    if (set != null) {
      throw FormatException(
        '$name: $id is a check of $set; change it under `overrides`',
      );
    }
    if (out.any((x) => x.id == id)) {
      throw FormatException('$name: the id $id twice');
    }
    final severity = '${c['severity'] ?? 'warning'}';
    _checkSeverity(name, id, severity);
    out.add(
      ResolvedScriptedCheck(
        id: id,
        scriptPath: p.normalize(p.join(folder, '${c['script']}')),
        severity: severity,
        documents: {for (final d in (c['documents'] as List?) ?? []) '$d'},
        params: _params(c['params']),
      ),
    );
  }
  final overrides = doc['overrides'];
  if (overrides != null && overrides is! Map) {
    throw FormatException('$name: `overrides` is a map of checks');
  }
  for (final e in ((overrides as Map?) ?? const {}).entries) {
    final id = '${e.key}';
    final i = out.indexWhere((x) => x.id == id);
    if (i < 0) throw FormatException('$name: overrides the unknown check $id');
    final o = e.value;
    if (o is! Map) throw FormatException('$name: the override of $id is a map');
    for (final k in o.keys) {
      if (!scriptedCheckOverrideKeys.contains('$k')) {
        throw FormatException(
          '$name: the override of $id has the unknown key `$k` '
          '(${scriptedCheckOverrideKeys.join(', ')})',
        );
      }
    }
    final c = out[i];
    final given = _params(o['params']);
    final declared = fromSet[id]?.params;
    if (declared != null) {
      for (final k in given.keys) {
        if (!declared.containsKey(k)) {
          throw FormatException(
            '$name: $id has no parameter `$k` '
            '(${declared.keys.join(', ')})',
          );
        }
      }
    }
    final severity = o['severity'] == null ? c.severity : '${o['severity']}';
    _checkSeverity(name, id, severity);
    out[i] = ResolvedScriptedCheck(
      id: c.id,
      scriptPath: c.scriptPath,
      severity: severity,
      documents: o['documents'] == null
          ? c.documents
          : {for (final d in _list(o['documents'], name, 'documents')) d},
      params: {...c.params, ...given},
      source: c.source,
      ruleSet: c.ruleSet,
    );
  }
  for (final id in _list(doc['disabled'], name, 'disabled')) {
    if (!out.any((x) => x.id == id)) {
      throw FormatException('$name: disables the unknown check $id');
    }
    out.removeWhere((x) => x.id == id);
  }
  for (final c in out) {
    for (final e in c.params.entries) {
      if (e.value == null) {
        throw FormatException(
          '$name: ${c.id} needs the parameter `${e.key}` '
          '(give it under `overrides: {${c.id}: {params: {${e.key}: ...}}}`)',
        );
      }
    }
  }
  return out;
}

void _checkSeverity(String file, String id, String severity) {
  if (!scriptedCheckSeverities.contains(severity)) {
    throw FormatException(
      '$file: $id has the unknown severity $severity '
      '(${scriptedCheckSeverities.join(', ')})',
    );
  }
}

List<String> _list(Object? v, String file, String key) {
  if (v == null) return const [];
  if (v is! List) throw FormatException('$file: `$key` is a list');
  return [for (final x in v) '$x'];
}

Map<String, Object?> _params(Object? v) {
  if (v == null) return const {};
  if (v is! Map) throw const FormatException('`params` is a map');
  return {for (final e in v.entries) '${e.key}': _plain(e.value)};
}

Object? _plain(Object? v) => switch (v) {
  YamlMap m => {for (final e in m.entries) '${e.key}': _plain(e.value)},
  YamlList l => [for (final x in l) _plain(x)],
  _ => v,
};

/// The Dart source of `bundled_rule_sets.g.dart` for the sets under
/// [source]: each folder `<set>/` with its `<set>.rule-set.yaml` and the
/// scripts it names, checked by reading them as [RuleSet]s. The source comes
/// out as the formatter writes it (the file is held to `dart format`,
/// buildkit's `dart.format-package`).
String generateBundledRuleSets(Directory source, {required String target}) {
  final sets = <String, Map<String, String>>{};
  final folders = source.listSync().whereType<Directory>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final folder in folders) {
    final name = p.basename(folder.path);
    final files = <String, String>{};
    final entries = folder.listSync().whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in entries) {
      final base = p.basename(f.path);
      if (base.endsWith('.d4rt') || base.endsWith('.rule-set.yaml')) {
        files[base] = f.readAsStringSync();
      }
    }
    final set = RuleSet.fromFiles(name, files);
    for (final script in files.keys.where((f) => f.endsWith('.d4rt'))) {
      if (!set.checks.any((c) => c.script == script)) {
        throw FormatException('$ruleSetScheme$name: $script is no check');
      }
    }
    sets[name] = files;
  }
  final b = StringBuffer()
    ..writeln('// GENERATED by tool/bundle_rule_sets.dart from rule_sets/.')
    ..writeln('// Do not edit by hand: change the set and run')
    ..writeln('// `dart run tool/bundle_rule_sets.dart`.')
    ..writeln()
    ..writeln('/// The rule sets of scripted checks tomspecs brings with it:')
    ..writeln('/// set name → its files (the `<set>.rule-set.yaml` and the')
    ..writeln('/// scripts), read by `bundledRuleSets`.')
    ..writeln(
      'const Map<String, Map<String, String>> tomSpecsBundledRuleSets = {',
    );
  for (final set in sets.entries) {
    b.writeln('  ${_dartString(set.key)}: {');
    for (final f in set.value.entries) {
      b.writeln('    ${_dartString(f.key)}: ${_dartString(f.value)},');
    }
    b.writeln('  },');
  }
  b.writeln('};');
  return DartFormat().format(b.toString(), path: target);
}

String _dartString(String value) {
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll(r'$', r'\$')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n');
  return '"$escaped"';
}
