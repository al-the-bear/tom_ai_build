/// The raw-SOM variant of the scripted-checks prototype (tom_specs spchk11):
/// runs one script against the SOM documents through the generated bridges
/// (`TomSomRuntimeBridge`, `TomSomBridge`), without the checks API, for the measurement only.
///
///     dart run tool/scripted_checks/run_raw_som.dart <script.d4rt> \
///       <check id> <scripted_checks.yaml> <doc>...
///
/// The check's parameters are read from its entry under `checks`, or from
/// its `overrides` (a bundled rule set's check, as Tom UAM's
/// `rule-identifiers` is).
library;

import 'dart:io';

import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_som_dart_scripting/tom_som_dart_scripting.dart'
    show TomSomRuntimeBridge;
import 'package:tom_spec_engine/dartscript.b.dart';
import 'package:yaml/yaml.dart';

Future<void> main(List<String> args) async {
  final script = File(args[0]).readAsStringSync();
  final cfg = loadYaml(File(args[2]).readAsStringSync()) as YamlMap;
  // The check's parameters: its own entry under `checks`, or what the
  // project gives it under `overrides` (a bundled rule set's check).
  final own = ((cfg['checks'] as YamlList?) ?? YamlList()).where(
    (c) => c['id'] == args[1],
  );
  final given = own.isNotEmpty
      ? own.first['params']
      : ((cfg['overrides'] as YamlMap?)?[args[1]] as YamlMap?)?['params'];
  final params = {
    for (final e in ((given as YamlMap?) ?? YamlMap()).entries)
      '${e.key}': e.value is YamlList ? [...e.value as YamlList] : e.value,
  };
  final docs = <String, SpecDocument>{};
  final load = Stopwatch()..start();
  for (final f in args.skip(3)) {
    final text = File(f).readAsStringSync();
    final rootType = RegExp(
      r'^document:\s*\n\s+\S+ (\S+):',
      multiLine: true,
    ).firstMatch(text)!.group(1)!;
    final doc = SpecDocumentYaml.decode(
      text,
      buildSomMetaTree(somSpecModel, rootType: rootType),
    ).document;
    docs[[
          ...doc.contentPaths,
          ...doc.formPaths,
        ].first.split('/').first.toLowerCase()] =
        doc;
  }
  stdout.writeln('load ${load.elapsedMilliseconds} ms');
  final interpreter = D4rt();
  TomSomRuntimeBridge.register(interpreter);
  TomSomBridge.register(interpreter);
  interpreter.registerGlobalVariable(
    'documents',
    docs,
    'package:tom_specs/checks_api.dart',
  );
  for (var round = 1; round <= 2; round++) {
    final sw = Stopwatch()..start();
    final r = interpreter.execute(source: script, positionalArgs: [params]);
    stdout.writeln(
      'round $round raw ${sw.elapsedMilliseconds} ms, result ${r is Future ? await r : r}',
    );
  }
  stdout.writeln('peak RSS ${ProcessInfo.maxRss ~/ (1024 * 1024)} MB');
}
