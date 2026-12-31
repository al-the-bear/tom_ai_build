// The runner: every operation on the self-test's toy concept, failures and
// skipped cases reported, and the run over the suite's own case tables.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aiom_conformance_driver/tom_aiom_conformance_driver.dart';

final _driverRoot = Directory.current.path;
final _selftest = p.normalize(p.join(_driverRoot, '..', 'selftest'));
final _suite = p.normalize(p.join(_driverRoot, '..', '..'));

/// The self-test's toy concept: a JSON record whose `status` is `open` or
/// `done`, written with sorted keys, two-space indent and a final newline.
class _SampleImplementation implements ConceptImplementation {
  @override
  ConceptDocument read(String text) {
    final record = jsonDecode(text) as Map<String, Object?>;
    if (!const {'open', 'done'}.contains(record['status'])) {
      throw ConformanceRejection('enumValue', '/status', 'status ${record['status']}');
    }
    return _SampleDocument(record);
  }
}

class _SampleDocument implements ConceptDocument {
  _SampleDocument(this.record);

  final Map<String, Object?> record;

  @override
  Object? toJson() => record;

  @override
  void applyEdit(CaseEdit edit) {
    if (edit.op != 'set') throw ConformanceRejection('editUnsupported', edit.path);
    record[edit.path.substring(1)] = edit.value;
  }

  @override
  String write() {
    final sorted = {for (final k in record.keys.toList()..sort()) k: record[k]};
    return '${const JsonEncoder.withIndent('  ').convert(sorted)}\n';
  }
}

void main() {
  group('runner', () {
    test('AIOMC-RUN-1: every case of the self-test\'s sample table passes', () {
      final report = ConformanceSuite(_selftest).run({'sample': _SampleImplementation()});
      expect(report.invalidTables, isEmpty);
      expect(
        [for (final c in report.cases) '${c.caseId} ${c.result.name} ${c.detail}'],
        [
          'sample-read pass ',
          'sample-round-trip pass ',
          'sample-round-trip-canonical pass ',
          'sample-edit-status pass ',
          'sample-reject-status pass ',
        ],
      );
      expect(report.passed, isTrue);
      expect(report.summary, '5 case(s): 5 pass, 0 fail, 0 skipped; 0 invalid table(s)');
    });

    test('AIOMC-RUN-2: a concept without an implementation has its cases skipped, not failed', () {
      final report = ConformanceSuite(_selftest).run(const {});
      expect(report.cases.map((c) => (c.result, c.detail)).toSet(), {(CaseResult.skipped, 'noImplementation')});
      expect(report.passed, isTrue);
    });

    test('AIOMC-RUN-3: a wrong result fails its case and the run, with a reason', () {
      final tmp = Directory.systemTemp.createTempSync('aiomc_run3_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      for (final dir in ['fixtures', 'expected']) {
        _copyTree(Directory(p.join(_selftest, dir)), Directory(p.join(tmp.path, dir)));
      }
      File(p.join(tmp.path, 'expected', 'pom', 'sample', 'record.json.json')).writeAsStringSync('{"a":"y"}\n');
      File(p.join(tmp.path, 'fixtures', 'pom', 'sample', 'bad-status.json')).writeAsStringSync('{"status":"open"}\n');
      Directory(p.join(tmp.path, 'cases')).createSync();
      File(p.join(_selftest, 'cases', 'sample_cases.json')).copySync(p.join(tmp.path, 'cases', 'sample_cases.json'));

      final report = ConformanceSuite(tmp.path).run({'sample': _SampleImplementation()});
      final failed = {for (final c in report.cases.where((c) => c.result == CaseResult.fail)) c.caseId: c.detail};
      expect(failed.keys, ['sample-read', 'sample-reject-status']);
      expect(failed['sample-read'], startsWith('read gave '));
      expect(failed['sample-reject-status'], contains('accepted the file'));
      expect(report.passed, isFalse);
      expect(report.toJsonLines().split('\n'), hasLength(5));
    });

    test('AIOMC-RUN-4: an invalid table fails the run and is reported, not run', () {
      final tmp = Directory.systemTemp.createTempSync('aiomc_run4_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      Directory(p.join(tmp.path, 'cases')).createSync();
      File(p.join(_selftest, 'invalid', 'header_cases.json')).copySync(p.join(tmp.path, 'cases', 'header_cases.json'));
      final report = ConformanceSuite(tmp.path).run(const {});
      expect(report.cases, isEmpty);
      expect(report.invalidTables.single.file, 'header_cases.json');
      expect(report.passed, isFalse);
      expect(report.toJsonLines().split('\n').first, contains('"result":"invalid"'));
    });

    test('AIOMC-EXP-1: the expected files are written from an implementation, as its cases compare them', () {
      final tmp = Directory.systemTemp.createTempSync('aiomc_exp1_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      for (final dir in ['fixtures', 'cases']) {
        _copyTree(Directory(p.join(_selftest, dir)), Directory(p.join(tmp.path, dir)));
      }
      final suite = ConformanceSuite(tmp.path);
      final result = suite.writeExpected({'sample': _SampleImplementation()});
      expect(result.failed, isEmpty);
      expect(result.written, isNotEmpty);
      for (final f in result.written) {
        final written = File(p.join(tmp.path, 'expected', f)).readAsStringSync();
        final kept = File(p.join(_selftest, 'expected', f)).readAsStringSync();
        // A read case's JSON is compared as JSON; it is written sorted and indented.
        if (f.endsWith('.json')) {
          expect(jsonEquals(jsonDecode(written), jsonDecode(kept)), isTrue, reason: f);
          expect(written, endsWith('}\n'), reason: f);
        } else {
          expect(written, kept, reason: f);
        }
      }
      expect(suite.run({'sample': _SampleImplementation()}).passed, isTrue);
      expect(suite.writeExpected({'sample': _SampleImplementation()}, concept: 'other').written, isEmpty);
    });

    test('AIOMC-RUN-5: the suite\'s own case tables are valid and none fails', () {
      final report = ConformanceSuite(_suite).run(dartConceptImplementations(_suite));
      // The report every run writes, compared by the reviewer with the
      // TypeScript driver's (shared format, one JSON line per case).
      print(report.summary);
      if (report.cases.isNotEmpty || report.invalidTables.isNotEmpty) print(report.toJsonLines());
      expect(report.invalidTables, isEmpty, reason: report.toJsonLines());
      expect(report.count(CaseResult.fail), 0, reason: report.toJsonLines());
    });

    test('AIOMC-POM-1: the todo cases pass through the Dart POM as through tom_todo_model', () {
      final suite = ConformanceSuite(_suite);
      final pom = suite.run({'todo': pomTodoConceptFor(_suite)});
      final reference = suite.run({'todo': todoConceptFor(_suite)});
      List<String> todoCases(ConformanceReport r) => [
        for (final c in r.cases)
          if (c.result != CaseResult.skipped) '${c.caseId} ${c.result.name}',
      ];
      expect(todoCases(pom), hasLength(68), reason: 'every todo case runs');
      expect(pom.count(CaseResult.fail), 0, reason: pom.toJsonLines());
      expect(todoCases(pom), todoCases(reference));
    });
  });
}

void _copyTree(Directory from, Directory to) {
  for (final e in from.listSync(recursive: true).whereType<File>()) {
    final target = File(p.join(to.path, p.relative(e.path, from: from.path)));
    target.parent.createSync(recursive: true);
    e.copySync(target.path);
  }
}
