/// Runs the case tables of the conformance suite against the concept
/// implementations of this language and reports every case.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'case_table.dart';

/// Thrown by a reader that refuses an invalid file: the error [code] and
/// the JSON Pointer [path] of the refused field, the same in every language.
class ConformanceRejection implements Exception {
  /// Creates a rejection.
  const ConformanceRejection(this.code, this.path, [this.message = '']);

  /// The error code, e.g. `enumValue`.
  final String code;

  /// The JSON Pointer of the refused field.
  final String path;

  /// What is wrong, for a person.
  final String message;

  @override
  String toString() => 'ConformanceRejection($code at "$path"${message.isEmpty ? '' : ': $message'})';
}

/// A file read by a concept's reader: its record in the definition's JSON
/// form, edits applied to it, and the file written back.
abstract class ConceptDocument {
  /// The record in the definition's JSON form.
  Object? toJson();

  /// Applies [edit]; throws [ConformanceRejection] when the edit is refused.
  void applyEdit(CaseEdit edit);

  /// The file as the concept's writer writes it.
  String write();
}

/// What a language provides for one concept: its reader.
abstract class ConceptImplementation {
  /// Reads [text] (the file's content, line endings kept); throws
  /// [ConformanceRejection] when the file is invalid.
  ConceptDocument read(String text);
}

/// A concept that runs only some operations yet (its reads, not its edits):
/// a case of another operation is skipped (`noImplementation`), like a
/// concept without an implementation, and writes no expected file.
abstract interface class PartialConcept {
  /// Whether the implementation runs cases of operation [op] (`read`,
  /// `roundTrip`, `edit`, `reject`).
  bool supports(String op);
}

bool _runs(ConceptImplementation? impl, String op) =>
    impl != null && (impl is! PartialConcept || (impl as PartialConcept).supports(op));

/// The outcome of a case.
enum CaseResult {
  /// The case behaved as expected.
  pass,

  /// The case did not behave as expected.
  fail,

  /// The concept has no implementation in this language yet.
  skipped,
}

/// One line of the report.
class CaseReport {
  /// Creates a report line.
  const CaseReport(this.table, this.caseId, this.op, this.result, this.detail);

  /// The table's file name.
  final String table;

  /// The case's id.
  final String caseId;

  /// The case's operation.
  final String op;

  /// The outcome.
  final CaseResult result;

  /// Why it failed or was skipped; empty when it passed.
  final String detail;

  /// The line as JSON, in the shared report format.
  Map<String, Object?> toJson() => {'table': table, 'case': caseId, 'op': op, 'result': result.name, 'detail': detail};
}

/// The report of a run: the invalid tables and one line per case.
class ConformanceReport {
  /// Creates a report.
  const ConformanceReport(this.invalidTables, this.cases);

  /// The tables that were not run, with their findings.
  final List<CaseTable> invalidTables;

  /// One line per case of every valid table.
  final List<CaseReport> cases;

  /// The number of cases with [result].
  int count(CaseResult result) => cases.where((c) => c.result == result).length;

  /// Whether no table is invalid and no case failed.
  bool get passed => invalidTables.isEmpty && count(CaseResult.fail) == 0;

  /// The report as JSON lines: the invalid tables' findings, then the cases.
  String toJsonLines() => [
    for (final t in invalidTables)
      for (final e in t.errors)
        jsonEncode({'table': t.file, 'case': e.caseId, 'result': 'invalid', 'detail': e.toString()}),
    for (final c in cases) jsonEncode(c.toJson()),
  ].join('\n');

  /// One summary line.
  String get summary =>
      '${cases.length} case(s): ${count(CaseResult.pass)} pass, ${count(CaseResult.fail)} fail, '
      '${count(CaseResult.skipped)} skipped; ${invalidTables.length} invalid table(s)';
}

/// The suite's folders: `fixtures/`, `expected/` and `cases/` under [root].
class ConformanceSuite {
  /// The suite rooted at [root] (the folder holding `cases/`).
  const ConformanceSuite(this.root);

  /// The suite's folder.
  final String root;

  /// `fixtures/`.
  String get fixturesRoot => p.join(root, 'fixtures');

  /// `expected/`.
  String get expectedRoot => p.join(root, 'expected');

  /// `cases/`.
  String get casesRoot => p.join(root, 'cases');

  /// Reads every case table, the files they name checked.
  List<CaseTable> readTables({bool checkExpected = true}) => readCaseTables(
    Directory(casesRoot),
    fixturesRoot: fixturesRoot,
    expectedRoot: checkExpected ? expectedRoot : null,
  );

  /// Runs every case of every valid table with [implementations] (by
  /// concept); a concept without one has its cases skipped.
  ConformanceReport run(Map<String, ConceptImplementation> implementations) {
    final tables = readTables();
    final lines = <CaseReport>[];
    for (final table in tables.where((t) => t.isValid)) {
      final impl = implementations[table.concept];
      for (final c in table.cases) {
        lines.add(
          !_runs(impl, c.op)
              ? CaseReport(table.file, c.id, c.op, CaseResult.skipped, 'noImplementation')
              : _runCase(table.file, c, impl!),
        );
      }
    }
    return ConformanceReport(tables.where((t) => !t.isValid).toList(), lines);
  }

  /// Writes the expected files of every valid table's cases (of [concept]
  /// only, when given) from [implementations]: a `read` case's JSON form
  /// (keys sorted, two-space indent, a final newline), an `edit` case's
  /// written file, a `roundTrip` case's written file when it names one. The
  /// expected files are the specification: they are reviewed like code.
  /// Answers the files written (relative to `expected/`) and the cases that
  /// could not be written, with why.
  ({List<String> written, List<String> failed}) writeExpected(
    Map<String, ConceptImplementation> implementations, {
    String? concept,
  }) {
    final written = <String>[];
    final failed = <String>[];
    for (final table in readTables(checkExpected: false).where((t) => t.isValid)) {
      if (concept != null && table.concept != concept) continue;
      final impl = implementations[table.concept];
      if (impl == null) continue;
      for (final c in table.cases) {
        if (c.expected == null || c.op == 'reject' || !_runs(impl, c.op)) continue;
        try {
          final doc = impl.read(_readText(fixturesRoot, c.fixture));
          if (c.op == 'edit') {
            for (final e in c.edits) {
              doc.applyEdit(e);
            }
          }
          final out = c.op == 'read'
              ? '${const JsonEncoder.withIndent('  ').convert(sortedJson(doc.toJson()))}\n'
              : doc.write();
          final file = File(p.join(expectedRoot, c.expected!));
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(utf8.encode(out));
          written.add(c.expected!);
        } on Object catch (e) {
          failed.add('${c.id}: $e');
        }
      }
    }
    return (written: written, failed: failed);
  }

  String _readText(String root, String rel) => utf8.decode(File(p.join(root, rel)).readAsBytesSync());

  CaseReport _runCase(String table, ConformanceCase c, ConceptImplementation impl) {
    CaseReport result(CaseResult r, [String detail = '']) => CaseReport(table, c.id, c.op, r, detail);
    final text = _readText(fixturesRoot, c.fixture);
    try {
      final doc = impl.read(text);
      switch (c.op) {
        case 'read':
          final expected = jsonDecode(_readText(expectedRoot, c.expected!));
          return jsonEquals(doc.toJson(), expected)
              ? result(CaseResult.pass)
              : result(CaseResult.fail, 'read gave ${jsonEncode(doc.toJson())}');
        case 'roundTrip':
          final want = c.expected == null ? text : _readText(expectedRoot, c.expected!);
          return doc.write() == want
              ? result(CaseResult.pass)
              : result(CaseResult.fail, 'the written file differs from ${c.expected ?? 'the fixture'}');
        case 'edit':
          for (final e in c.edits) {
            doc.applyEdit(e);
          }
          return doc.write() == _readText(expectedRoot, c.expected!)
              ? result(CaseResult.pass)
              : result(CaseResult.fail, 'the edited file differs from ${c.expected}');
        case 'reject':
          return result(
            CaseResult.fail,
            'the reader accepted the file; expected ${c.error!.code} at "${c.error!.path}"',
          );
      }
    } on ConformanceRejection catch (r) {
      if (c.op == 'reject' && r.code == c.error!.code && r.path == c.error!.path) return result(CaseResult.pass);
      return result(CaseResult.fail, 'refused with ${r.code} at "${r.path}"');
    }
    return result(CaseResult.fail, 'unknown op ${c.op}');
  }
}

/// [value] with every map's keys sorted, recursively.
Object? sortedJson(Object? value) {
  if (value is Map) return {for (final k in value.keys.map((k) => '$k').toList()..sort()) k: sortedJson(value[k])};
  if (value is List) return [for (final e in value) sortedJson(e)];
  return value;
}

/// Whether two decoded JSON values are equal (maps regardless of key order).
bool jsonEquals(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !jsonEquals(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is num && b is num) return a == b;
  return a == b;
}
