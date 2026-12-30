/// Writes the expected files of the conformance suite's cases from the Dart
/// side's concept implementations (`--concept <name>` for one concept). For
/// the todo concept that is the published `tom_todo_model`, the reference
/// (DP-part-generated-models-3). Review the diff of `expected/` like code.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aiom_conformance_driver/tom_aiom_conformance_driver.dart';

void main(List<String> args) {
  final i = args.indexOf('--concept');
  final concept = i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  final suiteRoot = p.normalize(p.join(p.dirname(Platform.script.toFilePath()), '..', '..', '..'));
  final result = ConformanceSuite(suiteRoot).writeExpected(dartConceptImplementations(suiteRoot), concept: concept);
  for (final f in result.written) {
    stdout.writeln('written  expected/$f');
  }
  for (final f in result.failed) {
    stderr.writeln('failed   $f');
  }
  stdout.writeln('${result.written.length} expected file(s) written, ${result.failed.length} failed');
  if (result.failed.isNotEmpty) exitCode = 1;
}
