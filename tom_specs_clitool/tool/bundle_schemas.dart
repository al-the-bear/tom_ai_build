// Writes lib/src/bundled_schemas.g.dart from the JSON Schemas TomSpecs owns,
// `<id>/<version>/<id>.schema.json` under the folders given (the model's
// `schemas/` folder and this package's own), and the DocSpecs schemas
// `<id>/<version>/<id>.<version>.docspecs-schema.yaml` beside them:
//
//   dart run tool/bundle_schemas.dart ../tom_specs_model/schemas schemas
//
// `--check` writes nothing and exits 1 when the generated file is out of
// date. test/bundled_schemas_test.dart holds the same comparison in the
// default test run.
import 'dart:io';

import 'package:tom_specs_clitool/src/bundled_schemas.dart';

const _target = 'lib/src/bundled_schemas.g.dart';

void main(List<String> args) {
  final check = args.contains('--check');
  final folders = args.where((a) => !a.startsWith('--')).toList();
  if (folders.isEmpty) {
    stderr.writeln(
      'usage: dart run tool/bundle_schemas.dart [--check] <schemas folder>...',
    );
    exit(2);
  }
  final generated = generateBundledSchemas([
    for (final f in folders) Directory(f),
  ], target: _target);
  final target = File(_target);
  if (check) {
    final current = target.existsSync() ? target.readAsStringSync() : '';
    if (current != generated) {
      stderr.writeln('$_target is out of date: run tool/bundle_schemas.dart');
      exit(1);
    }
    stdout.writeln('$_target is up to date');
    return;
  }
  target.writeAsStringSync(generated);
  stdout.writeln('wrote $_target');
}
