/// `tomspecs :spec-check`: a project's scripted checks, D4rt scripts over the
/// SOM configured in `<spec-root>/checks/scripted_checks.yaml`, run in one
/// process on tom_aibuild_base's warm D4rt engine (`ScriptEngine`).
///
/// The document set is loaded once and indexed once ([ChecksApi]); the
/// engine's one interpreter gets the check API and the SOM runtime's bridges
/// through its extension point (`ScriptEngine.extend`), and every configured
/// script runs on it, read-only, parsed once per content. The design and the
/// measurements: the tom_specs quest's `d4rt_scripted_checks.md`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:tom_aibuild_base/d4rt.dart';
import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_scripting/tom_som_dart_scripting.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:yaml/yaml.dart';

import 'spec_checks_cli.dart' show specRootOf;
import 'spec_load_cache.dart';
import 'validate_spec_cli.dart' show resolveSpecDocumentRoot;

/// The configuration file under `<spec-root>/checks/`.
const scriptedChecksFile = 'scripted_checks.yaml';

/// The severities a configured check takes.
const scriptedCheckSeverities = ['finding', 'warning'];

/// One configured check.
class ScriptedCheck {
  /// The check [id] running the script at [scriptPath] with [severity] over
  /// [documents] (root section ids in lower case; empty: every one) with
  /// [params].
  const ScriptedCheck({
    required this.id,
    required this.scriptPath,
    required this.severity,
    required this.documents,
    required this.params,
  });

  /// Its id.
  final String id;

  /// The script's path (resolved against the configuration's folder).
  final String scriptPath;

  /// `finding` (sets the exit code) or `warning`.
  final String severity;

  /// The documents it reads; empty: every one.
  final Set<String> documents;

  /// Its parameters, passed to the script's `main(Map params)`.
  final Map<String, Object?> params;

  /// Reads the checks of [yaml] (the configuration file in [folder]). An
  /// entry without its id or script, an unknown severity or a duplicate id
  /// throws a [FormatException].
  static List<ScriptedCheck> parse(String yaml, String folder) {
    final doc = loadYaml(yaml);
    final list = doc is Map ? doc['checks'] : null;
    if (list is! List) {
      throw const FormatException(
        '$scriptedChecksFile: a map with a `checks` list expected',
      );
    }
    final out = <ScriptedCheck>[];
    for (final c in list) {
      if (c is! Map || c['id'] == null || c['script'] == null) {
        throw const FormatException(
          '$scriptedChecksFile: every check needs an id and a script',
        );
      }
      final id = '${c['id']}';
      if (out.any((x) => x.id == id)) {
        throw FormatException('$scriptedChecksFile: the id $id twice');
      }
      final severity = '${c['severity'] ?? 'warning'}';
      if (!scriptedCheckSeverities.contains(severity)) {
        throw FormatException(
          '$scriptedChecksFile: $id has the unknown severity $severity '
          '(${scriptedCheckSeverities.join(', ')})',
        );
      }
      out.add(
        ScriptedCheck(
          id: id,
          scriptPath: p.normalize(p.join(folder, '${c['script']}')),
          severity: severity,
          documents: {
            for (final d in (c['documents'] as List?) ?? const []) '$d',
          },
          params: ((_plain(c['params']) as Map?) ?? const {})
              .cast<String, Object?>(),
        ),
      );
    }
    return out;
  }
}

Object? _plain(Object? v) => switch (v) {
  YamlMap m => {for (final e in m.entries) '${e.key}': _plain(e.value)},
  YamlList l => [for (final x in l) _plain(x)],
  _ => v,
};

/// The timing of one check's run.
class ScriptedCheckRun {
  /// [check]'s run in [round], [ms] long, reporting [findings] (null
  /// [error]: it ran).
  const ScriptedCheckRun(
    this.round,
    this.check,
    this.ms,
    this.findings,
    this.error,
  );

  /// The round, from 1.
  final int round;

  /// The check's id.
  final String check;

  /// Wall time in milliseconds.
  final int ms;

  /// The findings it reported.
  final int findings;

  /// Why it could not run, or null.
  final String? error;

  /// The run as JSON.
  Map<String, Object?> toJson() => {
    'round': round,
    'check': check,
    'ms': ms,
    'findings': findings,
    if (error != null) 'error': error,
  };
}

/// The result of [runScriptedChecks].
class ScriptedChecksReport {
  /// A report of [findings] (the first round's), the [runs] and the phases'
  /// times.
  const ScriptedChecksReport({
    required this.findings,
    required this.runs,
    required this.indexMs,
    required this.interpreters,
    required this.parsed,
    required this.warmCalls,
  });

  /// The findings of the first round.
  final List<ScriptedFinding> findings;

  /// Every check's run, round by round.
  final List<ScriptedCheckRun> runs;

  /// The native indexes' build time.
  final int indexMs;

  /// The interpreters the engine created (one).
  final int interpreters;

  /// The scripts parsed (one per content).
  final int parsed;

  /// The calls served by an already parsed script.
  final int warmCalls;

  /// The checks that could not run.
  List<ScriptedCheckRun> get errors => [
    for (final r in runs)
      if (r.error != null) r,
  ];

  /// Whether a finding of severity `finding` was reported, or a check failed.
  bool get failed =>
      errors.isNotEmpty || findings.any((f) => f.severity == 'finding');
}

ChecksApi? _current;

/// The engine extension of tomspecs: the check API (as the `specSet` global,
/// reading the current run's set) and the SOM runtime's bridges.
final tomspecsScriptExtension = ScriptEngineExtension(
  'tomspecs',
  (D4rt d4rt) {
    TomSomRuntimeBridge.register(d4rt);
    d4rt
      ..registerBridgedClass(checksApiBridgedClass(), checksApiLibrary)
      ..registerGlobalGetter('specSet', () => _current, checksApiLibrary);
  },
  const {
    checksApiLibrary,
    'package:tom_som_dart_runtime/tom_som_dart_runtime.dart',
  },
);

/// Runs [checks] over [documents] (name → document; a check names a document
/// by its root section id in lower case) on the process's warm engine,
/// [rounds] times (the second and later rounds measure the warm runs;
/// their findings are not collected again).
Future<ScriptedChecksReport> runScriptedChecks(
  SpecModel model,
  Map<String, SpecDocument> documents,
  List<ScriptedCheck> checks, {
  int rounds = 1,
}) async {
  // The documents by their root section id, as a check names them.
  final byRoot = <String, SpecDocument>{};
  for (final e in documents.entries) {
    final paths = [...e.value.contentPaths, ...e.value.formPaths];
    final root = paths.isEmpty ? e.key : paths.first.split('/').first;
    byRoot.putIfAbsent(root.toLowerCase(), () => e.value);
  }
  final api = ChecksApi(model, byRoot);
  final index = Stopwatch()..start();
  api.buildIndexes();
  final indexMs = index.elapsedMilliseconds;

  ScriptEngine.extend(tomspecsScriptExtension);
  final engine = ScriptEngine.instance;
  final interpretersBefore = engine.interpreters;
  final parsedBefore = engine.parsed;
  final warmBefore = engine.warmCalls;
  final runs = <ScriptedCheckRun>[];
  final sources = <String, String>{};
  List<ScriptedFinding>? firstRound;
  final previous = _current;
  _current = api;
  try {
    for (var round = 1; round <= rounds; round++) {
      for (final c in checks) {
        api
          ..currentCheck = c.id
          ..currentSeverity = c.severity
          ..currentDocuments = c.documents;
        final before = api.findings.length;
        final watch = Stopwatch()..start();
        String? error;
        try {
          final source = sources[c.scriptPath] ??= File(c.scriptPath)
              .readAsStringSync();
          await engine.call(
            source,
            c.scriptPath,
            'main',
            c.params,
            readOnly: true,
          );
        } on FileSystemException catch (e) {
          error =
              'no script at ${c.scriptPath} (${e.osError?.message ?? e.message})';
        } on ScriptException catch (e) {
          error = e.message;
        }
        runs.add(
          ScriptedCheckRun(
            round,
            c.id,
            watch.elapsedMilliseconds,
            api.findings.length - before,
            error,
          ),
        );
      }
      firstRound ??= List.of(api.findings);
    }
  } finally {
    _current = previous;
  }
  return ScriptedChecksReport(
    findings: firstRound ?? const [],
    runs: runs,
    indexMs: indexMs,
    interpreters: engine.interpreters - interpretersBefore,
    parsed: engine.parsed - parsedBefore,
    warmCalls: engine.warmCalls - warmBefore,
  );
}

/// The options of `tomspecs :spec-check`.
ArgParser specCheckParser() => ArgParser()
  ..addFlag('help', abbr: 'h', negatable: false, help: 'Print this usage.')
  ..addOption(
    'spec-root',
    valueHelp: 'dir',
    help:
        "The spec root whose checks/ folder holds the project's scripted "
        'checks; default found from the first document.',
  )
  ..addOption(
    'config',
    valueHelp: 'file',
    help:
        'The configuration to run instead of '
        '<spec-root>/checks/$scriptedChecksFile.',
  )
  ..addOption(
    'rounds',
    valueHelp: 'n',
    defaultsTo: '1',
    help:
        'Run the checks n times in the process (the later rounds measure '
        'the warm runs; the findings are the first round\'s).',
  )
  ..addFlag('strict', negatable: false, help: 'Warnings set the exit code too.')
  ..addFlag('json', negatable: false, help: 'Print the report as JSON.');

/// `tomspecs :spec-check [options] <doc.tomspecs.yaml>...`: runs the
/// project's scripted checks over the documents in one process. Exit 0
/// clean, 1 on a finding (with `--strict` also a warning) or a check that
/// could not run, 2 on a usage error.
Future<int> runSpecCheck(
  List<String> arguments, {
  IOSink? out,
  IOSink? err,
}) async {
  final o = out ?? stdout;
  final e = err ?? stderr;
  final parser = specCheckParser();
  void usage(IOSink sink) => sink
    ..writeln(
      'usage: tomspecs :spec-check [options] <doc.tomspecs.yaml>...\n'
      "Runs the project's scripted checks (D4rt scripts configured in\n"
      '<spec-root>/checks/$scriptedChecksFile) over the documents, in one\n'
      'process on one warm interpreter.\n',
    )
    ..writeln(parser.usage);
  final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (x) {
    e.writeln('tomspecs: ${x.message}');
    usage(e);
    return 2;
  }
  if (args.flag('help')) {
    usage(o);
    return 0;
  }
  final files = args.rest;
  final rounds = int.tryParse(args.option('rounds')!);
  if (files.isEmpty || rounds == null || rounds < 1) {
    if (rounds == null || rounds < 1) {
      e.writeln('tomspecs: --rounds takes a number from 1');
    }
    usage(e);
    return 2;
  }
  for (final f in files) {
    if (!File(f).existsSync()) {
      e.writeln('tomspecs: no such file: $f');
      return 2;
    }
  }
  final explicitConfig = args.option('config');
  final configPath =
      explicitConfig ??
      p.join(
        specRootOf(files.first, args.option('spec-root')),
        'checks',
        scriptedChecksFile,
      );
  if (!File(configPath).existsSync()) {
    if (explicitConfig != null) {
      e.writeln('tomspecs: no such file: $explicitConfig');
      return 2;
    }
    o.writeln('check     no scripted checks ($configPath)');
    return 0;
  }
  final List<ScriptedCheck> checks;
  try {
    checks = ScriptedCheck.parse(
      File(configPath).readAsStringSync(),
      File(configPath).absolute.parent.path,
    );
  } on FormatException catch (x) {
    e.writeln('tomspecs: $configPath: ${x.message}');
    return 2;
  }

  final load = Stopwatch()..start();
  final docs = <String, SpecDocument>{};
  for (final path in files) {
    final text = File(path).readAsStringSync();
    try {
      docs[p.basename(path)] = decodeSpecYaml(
        text,
        specMetaTree(_rootTypeOf(text)),
      ).document;
    } on Exception catch (x) {
      e.writeln('DECODE FAILED: $path: $x');
      return 1;
    } on ArgumentError catch (x) {
      e.writeln('DECODE FAILED: $path: ${x.message}');
      return 1;
    }
  }
  final loadMs = load.elapsedMilliseconds;
  final report = await runScriptedChecks(
    somSpecModel,
    docs,
    checks,
    rounds: rounds,
  );
  final strict = args.flag('strict');
  final failed =
      report.failed ||
      (strict && report.findings.any((f) => f.severity == 'warning'));
  final findingCount = report.findings
      .where((f) => f.severity == 'finding')
      .length;
  final warningCount = report.findings.length - findingCount;

  if (args.flag('json')) {
    o.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'format': 'spec-check',
        'config': configPath,
        'documents': docs.keys.toList(),
        'checks': [for (final c in checks) c.id],
        'findingCount': findingCount,
        'warningCount': warningCount,
        'findings': [
          for (final f in report.findings)
            {
              'check': f.check,
              'severity': f.severity,
              'document': f.document,
              'path': f.path,
              'message': f.message,
            },
        ],
        'errors': [for (final r in report.errors) r.toJson()],
        'timings': {
          'loadMs': loadMs,
          'indexMs': report.indexMs,
          'interpreters': report.interpreters,
          'parsed': report.parsed,
          'warmCalls': report.warmCalls,
          'runs': [for (final r in report.runs) r.toJson()],
        },
      }),
    );
    return failed ? 1 : 0;
  }
  for (final f in report.findings) {
    o.writeln(
      '${f.severity == 'finding' ? 'FINDING ' : 'WARNING '}  '
      '${f.check} ${f.document} ${f.path}: ${f.message}',
    );
  }
  for (final r in report.errors) {
    o.writeln('ERROR     ${r.check}: ${r.error}');
  }
  if (rounds > 1) {
    for (final r in report.runs) {
      o.writeln(
        'TIMING    round ${r.round} ${r.check} ${r.ms} ms '
        '${r.findings} finding(s)',
      );
    }
  }
  if (rounds > 1) {
    o.writeln('TIMING    load $loadMs ms, index ${report.indexMs} ms');
  }
  // No times here: the same call gives the same output (the times are in
  // the TIMING lines and in --json).
  o.writeln(
    'check     ${checks.length} check(s) on ${docs.length} document(s): '
    '$findingCount finding(s), $warningCount warning(s)'
    '${report.errors.isEmpty ? '' : ', ${report.errors.length} failed'}',
  );
  return failed ? 1 : 0;
}

/// The root type of the YAML document [text]: read from the document pass's
/// first key (`<ID> <Type>:`) without parsing the whole document, else by the
/// full detection.
String _rootTypeOf(String text) {
  final m = RegExp(
    r'^document:[ \t]*\r?\n[ \t]+(\S+)[ \t]+(\S+):',
    multiLine: true,
  ).firstMatch(text);
  if (m != null) {
    for (final r in somSpecModel.roots) {
      if (r.type == m.group(2) && r.sectionId == m.group(1)) return r.type;
    }
  }
  return resolveSpecDocumentRoot(
    somSpecModel,
    null,
    text,
    isMarkdown: false,
  ).type;
}
