// Stage 4 of this sample, held to what the tools say now: the emitted trio is
// what the authoring agent's IR (`codespec/irspecs`) maps to, and
// `tomspecs :codespecs-validate` over the trio reports what
// `codespec/validation_report.txt` and `codespec/validation_report.json`
// record.
//
// Why recorded. `tom_specs_clitool` is a development tool, not a dependency of
// the emitted code, so it is absent from this sample's pubspec, and the
// sample's stdout is compared with expected_output.txt. So the reports are
// recorded, and this test keeps the records honest.
//
// The validator runs TWICE, and the difference is the lesson: without
// `--extracts`, checks 35 and 36 announce themselves unrun; with it they run,
// and they are the two that decide the `codespecs_mapping.md` §9.6 self-sufficiency property.
//
// `TOM_SAMPLE_RECORD=1 dart test` writes the reports instead of comparing
// them, and only while the trio is what the IR maps to.
@Timeout(Duration(minutes: 20))
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

final _record = Platform.environment['TOM_SAMPLE_RECORD'] == '1';
final _sample = Directory.current.path;
final _clitool = Directory('$_sample/../../tom_specs_clitool');
const _loci = ['shared', 'client', 'server'];

/// The output of [command] (a shell command), errors included, run in [dir].
Future<({String out, int code})> _sh(String command, {String? dir}) async {
  final r = await Process.run('sh', [
    '-c',
    '$command 2>&1',
  ], workingDirectory: dir ?? _sample);
  return (out: r.stdout as String, code: r.exitCode);
}

List<String> _lines(String text) => const LineSplitter().convert(text);

/// The `.dart` files below [dir], relative to it, sorted.
List<String> _dartFiles(String dir) {
  final root = Directory(dir);
  if (!root.existsSync()) return const [];
  return [
    for (final f in root.listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart'))
        f.path.substring(root.path.length + 1),
  ]..sort();
}

/// The validator over the trio, [extra] its further arguments.
Future<String> _validator(String extra) async => (await _sh(
  'dart run bin/tomspecs.dart :codespecs-validate '
  '--shared "$_sample/codespec/shared" '
  '--client "$_sample/codespec/client" '
  '--server "$_sample/codespec/server"$extra',
  dir: _clitool.path,
)).out;

/// [actual] compared with the record at [path], or written there under
/// TOM_SAMPLE_RECORD=1.
void _compareOrWrite(String path, String actual) {
  final file = File('$_sample/$path');
  if (_record) {
    file.writeAsStringSync(actual);
    return;
  }
  expect(
    actual,
    file.readAsStringSync(),
    reason: '$path is stale: TOM_SAMPLE_RECORD=1 dart test re-records it',
  );
}

void main() {
  final clitoolMissing = _clitool.existsSync()
      ? null
      : 'tom_specs_clitool is not beside this sample: it is a development '
            'tool, not a dependency';

  // The sample writes the extracts the validator reads.
  setUpAll(() async {
    if (clitoolMissing != null) return;
    final got = await _sh('dart pub get > /dev/null && dart run > /dev/null');
    if (got.code != 0) fail('the sample itself did not run:\n${got.out}');
  });

  test('the trio is what codespec/irspecs maps to', () async {
    final mapped = '$_sample/build/irspecs_mapped';
    final dir = Directory(mapped);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    final map = await _sh(
      'dart run bin/tomspecs.dart :ir-map --mapper dart-tom '
      '--ir "$_sample/codespec/irspecs" --out "$mapped"',
      dir: _clitool.path,
    );
    expect(map.code, 0, reason: 'tomspecs :ir-map refused codespec/irspecs');
    for (final locus in _loci) {
      final want = _dartFiles('$mapped/$locus');
      expect(
        _dartFiles('$_sample/codespec/$locus'),
        want,
        reason: 'the $locus files are not the ones the IR maps to',
      );
      for (final f in want) {
        expect(
          File('$_sample/codespec/$locus/$f').readAsStringSync(),
          File('$mapped/$locus/$f').readAsStringSync(),
          reason: 'codespec/$locus/$f is not what the IR maps to',
        );
      }
    }
  }, skip: clitoolMissing);

  test('codespec/validation_report.txt is the validator\'s report on the '
      'trio, without and with the extracts', () async {
    List<String> indented(String out) => [for (final l in _lines(out)) '  $l'];
    final lines = [
      r'$ tomspecs :codespecs-validate --shared codespec/shared --client codespec/client \',
      '                                --server codespec/server',
      ...indented(await _validator('')),
      '',
      r'$ tomspecs :codespecs-validate --shared codespec/shared --client codespec/client \',
      r'                                --server codespec/server \',
      '                                --extracts build/codespecs_extracts',
      ...indented(
        await _validator(' --extracts "$_sample/build/codespecs_extracts"'),
      ),
    ];
    _compareOrWrite('codespec/validation_report.txt', '${lines.join('\n')}\n');
  }, skip: clitoolMissing);

  test('codespec/validation_report.json is the validator\'s JSON report with '
      'the extracts, its paths relative to the sample', () async {
    final json = (await _validator(
      ' --extracts "$_sample/build/codespecs_extracts" --json',
    )).replaceAll('$_sample/', '').trimRight();
    _compareOrWrite('codespec/validation_report.json', '$json\n');
  }, skip: clitoolMissing);
}
