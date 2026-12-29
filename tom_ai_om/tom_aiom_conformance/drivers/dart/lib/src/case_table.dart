/// The case tables of the conformance suite (`cases/<concept>_cases.json`):
/// their parsed form and their validation, with the error codes every driver
/// shares (the format is defined in the suite's README).
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// The case-table format this driver reads.
const int caseTableFormatVersion = 1;

/// The models a table may name.
const Set<String> caseTableModels = {'bkom', 'wsom', 'fom', 'pom'};

/// The operations a case may name.
const Set<String> caseOperations = {'read', 'roundTrip', 'edit', 'reject'};

/// The suffix of a case table's file name.
const String caseTableSuffix = '_cases.json';

/// One validation finding of a case table: its [code] (shared by every
/// driver), the [caseId] it belongs to (null for the table itself) and a
/// readable [message].
class CaseTableError {
  /// Creates a finding.
  const CaseTableError(this.code, this.message, {this.caseId});

  /// The shared error code, e.g. `opUnknown`.
  final String code;

  /// The case's id, or null for a finding about the table.
  final String? caseId;

  /// What is wrong, for a person.
  final String message;

  /// The finding as the self-test compares it.
  Map<String, Object?> toJson() => {'case': caseId, 'code': code};

  @override
  String toString() => caseId == null ? '$code: $message' : '$code ($caseId): $message';
}

/// One edit of an `edit` case.
class CaseEdit {
  /// Creates an edit.
  const CaseEdit(this.op, this.path, {this.value, this.hasValue = false});

  /// `set`, `remove`, `append` or an operation the concept defines.
  final String op;

  /// The JSON Pointer the edit applies to.
  final String path;

  /// The value of `set` and `append`.
  final Object? value;

  /// Whether the edit carried a `value` (null is a value).
  final bool hasValue;
}

/// The error a `reject` case expects.
class CaseError {
  /// Creates an expected error.
  const CaseError(this.code, this.path);

  /// The error code the reader refuses with.
  final String code;

  /// The JSON Pointer of the refused field.
  final String path;
}

/// One case of a table.
class ConformanceCase {
  /// Creates a case.
  const ConformanceCase({
    required this.id,
    required this.op,
    required this.fixture,
    this.description,
    this.expected,
    this.edits = const [],
    this.error,
  });

  /// The case's id, unique in its table.
  final String id;

  /// `read`, `roundTrip`, `edit` or `reject`.
  final String op;

  /// The fixture, relative to `fixtures/`.
  final String fixture;

  /// What the case shows, for a person.
  final String? description;

  /// The expected file, relative to `expected/`.
  final String? expected;

  /// The edits of an `edit` case.
  final List<CaseEdit> edits;

  /// The error of a `reject` case.
  final CaseError? error;
}

/// A case table read from a file: the cases that are well formed and the
/// findings of its validation. A table with findings is not run.
class CaseTable {
  /// Creates a table.
  const CaseTable({
    required this.file,
    required this.model,
    required this.concept,
    required this.cases,
    required this.errors,
  });

  /// The table's file name, e.g. `todo_cases.json`.
  final String file;

  /// The model the table names, or null when it is invalid.
  final String? model;

  /// The concept the table names, or null when it is invalid.
  final String? concept;

  /// The well-formed cases.
  final List<ConformanceCase> cases;

  /// The validation findings; empty when the table is valid.
  final List<CaseTableError> errors;

  /// Whether the table has no finding.
  bool get isValid => errors.isEmpty;
}

/// The concept a case table's [fileName] names: the name without
/// [caseTableSuffix], or null when it does not end with it.
String? conceptOfTableFile(String fileName) =>
    fileName.endsWith(caseTableSuffix) ? fileName.substring(0, fileName.length - caseTableSuffix.length) : null;

/// Whether [path] is a JSON Pointer (RFC 6901): empty, or `/` followed by
/// reference tokens whose `~` is always `~0` or `~1`.
bool isJsonPointer(String path) {
  if (path.isEmpty) return true;
  if (!path.startsWith('/')) return false;
  return !RegExp(r'~(?![01])').hasMatch(path);
}

bool _isRelativeSlashPath(Object? value) =>
    value is String &&
    value.isNotEmpty &&
    !value.startsWith('/') &&
    !value.contains(r'\') &&
    !value.split('/').any((s) => s.isEmpty || s == '..');

/// Reads and validates the case table [file]. With [fixturesRoot] and
/// [expectedRoot], the files the cases name must exist there.
CaseTable readCaseTable(File file, {String? fixturesRoot, String? expectedRoot}) {
  final name = p.basename(file.path);
  Object? json;
  try {
    json = jsonDecode(file.readAsStringSync());
  } on FormatException catch (e) {
    return CaseTable(
      file: name,
      model: null,
      concept: null,
      cases: const [],
      errors: [CaseTableError('tableNotObject', 'not JSON: ${e.message}')],
    );
  }
  return validateCaseTable(name, json, fixturesRoot: fixturesRoot, expectedRoot: expectedRoot);
}

/// Validates the decoded case table [json] of the file [fileName].
CaseTable validateCaseTable(String fileName, Object? json, {String? fixturesRoot, String? expectedRoot}) {
  final errors = <CaseTableError>[];
  if (json is! Map<String, Object?>) {
    return CaseTable(
      file: fileName,
      model: null,
      concept: null,
      cases: const [],
      errors: [const CaseTableError('tableNotObject', 'the table is no JSON object')],
    );
  }
  if (json['formatVersion'] != caseTableFormatVersion) {
    errors.add(
      CaseTableError(
        'formatVersion',
        'formatVersion is ${json['formatVersion']}, this driver reads $caseTableFormatVersion',
      ),
    );
  }
  final model = json['model'];
  if (model is! String || !caseTableModels.contains(model)) {
    errors.add(CaseTableError('modelUnknown', 'model "$model" is none of ${caseTableModels.join(', ')}'));
  }
  final concept = json['concept'];
  final fileConcept = conceptOfTableFile(fileName);
  if (concept is! String || concept != fileConcept) {
    errors.add(CaseTableError('conceptMismatch', 'concept "$concept" differs from the file name\'s "$fileConcept"'));
  }
  final rawCases = json['cases'];
  final cases = <ConformanceCase>[];
  if (rawCases is! List) {
    errors.add(const CaseTableError('casesMissing', 'cases is missing or no list'));
  } else {
    final seen = <String>{};
    for (final raw in rawCases) {
      final parsed = _validateCase(raw, seen, errors, fixturesRoot: fixturesRoot, expectedRoot: expectedRoot);
      if (parsed != null) cases.add(parsed);
    }
  }
  return CaseTable(
    file: fileName,
    model: model is String ? model : null,
    concept: concept is String ? concept : null,
    cases: cases,
    errors: errors,
  );
}

ConformanceCase? _validateCase(
  Object? raw,
  Set<String> seen,
  List<CaseTableError> errors, {
  String? fixturesRoot,
  String? expectedRoot,
}) {
  if (raw is! Map<String, Object?>) {
    errors.add(const CaseTableError('caseNotObject', 'a case is no JSON object'));
    return null;
  }
  final id = raw['id'];
  if (id is! String || id.isEmpty) {
    errors.add(const CaseTableError('caseIdMissing', 'a case has no id'));
    return null;
  }
  final before = errors.length;
  void add(String code, String message) => errors.add(CaseTableError(code, message, caseId: id));
  if (!seen.add(id)) add('caseIdDuplicate', 'the id is used twice');

  final op = raw['op'];
  if (op is! String || !caseOperations.contains(op)) {
    add('opUnknown', 'op "$op" is none of ${caseOperations.join(', ')}');
  }
  final fixture = raw['fixture'];
  if (!_isRelativeSlashPath(fixture)) {
    add('fixtureMissing', 'fixture is missing or no relative / path');
  } else if (fixturesRoot != null && !File(p.join(fixturesRoot, fixture as String)).existsSync()) {
    add('fixtureNotFound', 'no file fixtures/$fixture');
  }

  final expected = raw['expected'];
  final hasExpected = raw.containsKey('expected');
  if ((op == 'read' || op == 'edit') && !hasExpected) add('expectedMissing', '$op needs expected');
  if (op == 'reject' && hasExpected) add('expectedForbidden', 'reject has no expected file');
  if (hasExpected && op != 'reject') {
    if (!_isRelativeSlashPath(expected)) {
      add('expectedMissing', 'expected is no relative / path');
    } else if (expectedRoot != null && !File(p.join(expectedRoot, expected as String)).existsSync()) {
      add('expectedNotFound', 'no file expected/$expected');
    }
  }

  final edits = <CaseEdit>[];
  if (op == 'edit') {
    final rawEdits = raw['edits'];
    if (rawEdits is! List || rawEdits.isEmpty) {
      add('editsMissing', 'edit needs a non-empty edits list');
    } else {
      for (final e in rawEdits) {
        final edit = _validateEdit(e, add);
        if (edit != null) edits.add(edit);
      }
    }
  }

  CaseError? error;
  if (op == 'reject') {
    final rawError = raw['error'];
    final code = rawError is Map ? rawError['code'] : null;
    final path = rawError is Map ? rawError['path'] : null;
    if (code is! String || code.isEmpty) {
      add('errorMissing', 'reject needs error.code');
    } else if (path is! String || !isJsonPointer(path)) {
      add('pathInvalid', 'error.path "$path" is no JSON Pointer');
    } else {
      error = CaseError(code, path);
    }
  }

  if (errors.length > before) return null;
  final description = raw['description'];
  return ConformanceCase(
    id: id,
    op: op as String,
    fixture: fixture as String,
    description: description is String ? description : null,
    expected: hasExpected ? expected as String : null,
    edits: edits,
    error: error,
  );
}

CaseEdit? _validateEdit(Object? raw, void Function(String code, String message) add) {
  if (raw is! Map<String, Object?> || raw['op'] is! String || (raw['op'] as String).isEmpty) {
    add('editInvalid', 'an edit has no op');
    return null;
  }
  final op = raw['op'] as String;
  final hasValue = raw.containsKey('value');
  if ((op == 'set' || op == 'append') && !hasValue) {
    add('editInvalid', '$op needs a value');
    return null;
  }
  final path = raw['path'];
  if (path is! String || !isJsonPointer(path)) {
    add('pathInvalid', 'edit path "$path" is no JSON Pointer');
    return null;
  }
  return CaseEdit(op, path, value: raw['value'], hasValue: hasValue);
}

/// Reads every case table `*_cases.json` in [casesDir], sorted by file name.
List<CaseTable> readCaseTables(Directory casesDir, {String? fixturesRoot, String? expectedRoot}) {
  if (!casesDir.existsSync()) return const [];
  final files =
      casesDir.listSync().whereType<File>().where((f) => p.basename(f.path).endsWith(caseTableSuffix)).toList()
        ..sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
  return [for (final f in files) readCaseTable(f, fixturesRoot: fixturesRoot, expectedRoot: expectedRoot)];
}
