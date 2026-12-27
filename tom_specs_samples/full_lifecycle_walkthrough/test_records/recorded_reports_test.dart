// The two reports this walkthrough prints but cannot produce itself, held to
// what the tools say now: Phase 4's `tomspecs :codespecs-validate` over the
// emitted trio (`codespec/validation_report.txt`) and Phase 6's `dart test`,
// `dart analyze` and `dart format` (`spec/06_implementation_report.txt`).
//
// Why recorded. `tom_specs_clitool` is a development tool, not a dependency of
// the emitted code, so it is absent from this sample's pubspec; and shelling
// out to `dart test` from the sample itself would make its stdout depend on
// the host's test runner, while that stdout is compared with
// expected_output.txt. So both reports are recorded, and this test keeps the
// records honest.
//
// The Phase-4 validator runs TWICE, and the difference is the lesson: without
// `--extracts`, checks 35 and 36 announce themselves unrun; with it they run,
// and they are the two that decide the §9.6 self-sufficiency property.
//
// It lives in test_records/, not test/: the implementation report records a
// plain `dart test` of test/, which must not run this test again.
//
// Run with `testkit :test` (the `records` tester), or `dart test
// test_records`; `TOM_SAMPLE_RECORD=1 dart test test_records` writes the
// records instead of comparing them.
@Timeout(Duration(minutes: 20))
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

final _record = Platform.environment['TOM_SAMPLE_RECORD'] == '1';
final _sample = Directory.current.path;
final _clitool = Directory('$_sample/../../tom_specs_clitool');

/// The output of [command] (a shell command), errors included, run in [dir].
Future<({String out, int code})> _sh(String command, {String? dir}) async {
  final r = await Process.run('sh', [
    '-c',
    '$command 2>&1',
  ], workingDirectory: dir ?? _sample);
  return (out: r.stdout as String, code: r.exitCode);
}

List<String> _lines(String text) => const LineSplitter().convert(text);

/// [actual] compared with the record at [path], or written there under
/// TOM_SAMPLE_RECORD=1.
void _compareOrWrite(String path, List<String> actual) {
  final text = '${actual.join('\n')}\n';
  final file = File('$_sample/$path');
  if (_record) {
    file.writeAsStringSync(text);
    return;
  }
  expect(
    text,
    file.readAsStringSync(),
    reason:
        '$path is stale: TOM_SAMPLE_RECORD=1 dart test test_records '
        're-records it',
  );
}

void main() {
  final clitoolMissing = _clitool.existsSync()
      ? null
      : 'tom_specs_clitool is not beside this sample: it is a development '
            'tool, not a dependency';

  // The extracts are Phase 4's own input: the walkthrough writes them. When
  // recording, its exit status is ignored: it stops at the first failing gate,
  // and gate G4 reads the very report the record is about to write.
  setUpAll(() async {
    final got = await _sh('dart pub get > /dev/null && dart run > /dev/null');
    if (!_record && got.code != 0) {
      fail(
        'the walkthrough itself did not run (a gate failed):\n'
        '${(await _sh('dart run')).out}',
      );
    }
  });

  test('codespec/validation_report.txt is the validator\'s report on the '
      'trio, without and with the extracts', () async {
    Future<List<String>> validator(String extra) async => [
      for (final line in _lines(
        (await _sh(
          'dart run bin/tomspecs.dart :codespecs-validate '
          '--shared "$_sample/codespec/shared" '
          '--client "$_sample/codespec/client" '
          '--server "$_sample/codespec/server"$extra',
          dir: _clitool.path,
        )).out,
      ))
        '  $line',
    ];
    _compareOrWrite('codespec/validation_report.txt', [
      r'$ tomspecs :codespecs-validate --shared codespec/shared --client codespec/client \',
      '                                --server codespec/server',
      ...await validator(''),
      '',
      r'$ tomspecs :codespecs-validate --shared codespec/shared --client codespec/client \',
      r'                                --server codespec/server \',
      '                                --extracts build/codespecs_extracts',
      ...await validator(' --extracts "$_sample/build/codespecs_extracts"'),
    ]);
  }, skip: clitoolMissing);

  test('spec/06_implementation_report.txt is what dart test, dart analyze '
      'and dart format say', () async {
    // `--reporter compact` redraws one line with carriage returns: its last
    // non-empty line is the summary.
    final summary = [
      for (final line in (await _sh(
        'dart test --reporter compact',
      )).out.replaceAll('\r', '\n').split('\n'))
        if (line.trimRight().isNotEmpty) line.trimRight(),
    ];
    final analyze = _lines((await _sh('dart analyze')).out);
    final format = await _sh(
      'dart format --output=none --set-exit-if-changed . > /dev/null',
    );
    _compareOrWrite('spec/06_implementation_report.txt', [
      r'$ dart test',
      if (summary.isNotEmpty)
        '  ${summary.last.replaceFirst(RegExp(r'^[0-9:]* *'), '')}',
      '',
      r'$ dart analyze',
      if (analyze.isNotEmpty) '  ${analyze.last}',
      '',
      r'$ dart format --output=none --set-exit-if-changed .',
      format.code == 0
          ? '  all files already formatted'
          : '  FORMATTING DEVIATIONS',
    ]);
  });
}
