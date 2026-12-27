// Writes lib/src/bundled_rule_sets.g.dart from the rule sets of scripted
// checks under rule_sets/ (one folder per set: its <set>.rule-set.yaml and the
// D4rt scripts it names), so the tomspecs binary carries them:
//
//   dart run tool/bundle_rule_sets.dart
//
// `--check` writes nothing and exits 1 when the generated file is out of
// date. test/scripted_rule_sets_test.dart holds the same comparison in the
// default test run.
import 'dart:io';

import 'package:tom_specs_clitool/src/scripted_rule_sets.dart';

const _source = 'rule_sets';
const _target = 'lib/src/bundled_rule_sets.g.dart';

void main(List<String> args) {
  final generated = generateBundledRuleSets(
    Directory(_source),
    target: _target,
  );
  final target = File(_target);
  if (args.contains('--check')) {
    final current = target.existsSync() ? target.readAsStringSync() : '';
    if (current != generated) {
      stderr.writeln('$_target is out of date: run tool/bundle_rule_sets.dart');
      exit(1);
    }
    stdout.writeln('$_target is up to date');
    return;
  }
  target.writeAsStringSync(generated);
  stdout.writeln('wrote $_target');
}
