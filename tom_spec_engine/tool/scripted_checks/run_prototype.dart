/// The scripted-checks prototype (tom_specs spchk11): runs a project's
/// configured D4rt check scripts over its document set in ONE warm D4rt
/// interpreter in one process, and measures them.
///
///     dart run tool/scripted_checks/run_prototype.dart \
///       --config <scripted_checks.yaml> [--rounds 2] [--json <out.json>] \
///       <doc.tomspecs.yaml|docspecs.yaml>...
///
/// A document is named in the configuration by its root's section id in
/// lower case (`sbp`, `ifm`). The SOM load is timed apart; then every check
/// runs once in configuration order (the first one cold: it builds the
/// interpreter's warm parent), and again for each further round (all warm).
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:yaml/yaml.dart';

import 'checks_api.dart';

class _Check {
  _Check(this.id, this.script, this.severity, this.documents, this.params);
  final String id;
  final String script;
  final String severity;
  final Set<String> documents;
  final Map<String, Object?> params;
}

Object? _plain(Object? v) => switch (v) {
  YamlMap m => {for (final e in m.entries) '${e.key}': _plain(e.value)},
  YamlList l => [for (final x in l) _plain(x)],
  _ => v,
};

int _rssMb() => ProcessInfo.currentRss ~/ (1024 * 1024);

Future<void> main(List<String> args) async {
  String? config, jsonOut;
  var rounds = 2;
  final files = <String>[];
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--config':
        config = args[++i];
      case '--rounds':
        rounds = int.parse(args[++i]);
      case '--json':
        jsonOut = args[++i];
      default:
        files.add(args[i]);
    }
  }
  if (config == null || files.isEmpty) {
    stderr.writeln('usage: run_prototype.dart --config <yaml> <doc>...');
    exit(2);
  }

  // 1. The SOM load, once.
  final load = Stopwatch()..start();
  final rssBefore = _rssMb();
  final docs = <String, SpecDocument>{};
  for (final f in files) {
    final text = File(f).readAsStringSync();
    // The root type: the document pass's one key, `<ID> <Type>`.
    final rootType = RegExp(
      r'^document:\s*\n\s+\S+ (\S+):',
      multiLine: true,
    ).firstMatch(text)!.group(1)!;
    final doc = SpecDocumentYaml.decode(
      text,
      buildSomMetaTree(somSpecModel, rootType: rootType),
    ).document;
    final first = [
      ...doc.contentPaths,
      ...doc.formPaths,
    ].first.split('/').first;
    docs[first.toLowerCase()] = doc;
  }
  final loadMs = load.elapsedMilliseconds;
  final loadRss = _rssMb() - rssBefore;

  // 2. The configuration.
  final cfgFile = File(config);
  final cfg = _plain(loadYaml(cfgFile.readAsStringSync())) as Map;
  final checks = [
    for (final c in cfg['checks'] as List)
      _Check(
        c['id'] as String,
        File('${cfgFile.parent.path}/${c['script']}').readAsStringSync(),
        (c['severity'] as String?) ?? 'warning',
        {for (final d in (c['documents'] as List?) ?? const []) '$d'},
        ((c['params'] as Map?) ?? const {}).cast<String, Object?>(),
      ),
  ];

  // 3. One interpreter, the API registered once.
  final api = ChecksApi(somSpecModel, docs);
  final interpreter = D4rt();
  interpreter.registerBridgedClass(checksApiBridgedClass(), checksApiLibrary);
  interpreter.registerGlobalVariable('specSet', api, checksApiLibrary);

  // The native indexes, timed apart; then the interpreter's cold start
  // alone, on an empty script.
  final index = Stopwatch()..start();
  api.buildIndexes();
  final indexMs = index.elapsedMilliseconds;
  final cold = Stopwatch()..start();
  interpreter.execute(
    source: "import '$checksApiLibrary';\nvoid main(Map p) {}",
    positionalArgs: [<String, Object?>{}],
  );
  final coldMs = cold.elapsedMilliseconds;
  stdout.writeln('index $indexMs ms; interpreter cold start $coldMs ms');

  final timings = <Map<String, Object?>>[];
  for (var round = 1; round <= rounds; round++) {
    for (final c in checks) {
      api
        ..currentCheck = c.id
        ..currentSeverity = c.severity
        ..currentDocuments = c.documents;
      final before = api.findings.length;
      final rss0 = _rssMb();
      final sw = Stopwatch()..start();
      Object? error;
      try {
        final r = interpreter.execute(
          source: c.script,
          positionalArgs: [c.params],
        );
        if (r is Future) await r;
      } catch (e) {
        error = e;
      }
      final ms = sw.elapsedMilliseconds;
      timings.add({
        'round': round,
        'check': c.id,
        'ms': ms,
        'rssDeltaMb': _rssMb() - rss0,
        'findings': api.findings.length - before,
        'error': ?error?.toString(),
      });
      stdout.writeln(
        'round $round ${c.id.padRight(20)} ${ms.toString().padLeft(6)} ms '
        '${(api.findings.length - before).toString().padLeft(4)} finding(s)'
        '${error == null ? '' : '  ERROR $error'}',
      );
    }
  }
  stdout.writeln(
    'load ${docs.length} documents: $loadMs ms, +$loadRss MB; '
    'peak RSS ${ProcessInfo.maxRss ~/ (1024 * 1024)} MB',
  );
  if (jsonOut != null) {
    File(jsonOut).writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'loadMs': loadMs,
        'indexMs': indexMs,
        'coldStartMs': coldMs,
        'loadRssMb': loadRss,
        'peakRssMb': ProcessInfo.maxRss ~/ (1024 * 1024),
        'timings': timings,
        'findings': [
          for (final f in api.findings)
            {
              'check': f.check,
              'severity': f.severity,
              'document': f.document,
              'path': f.path,
              'message': f.message,
            },
        ],
      }),
    );
  }
}
