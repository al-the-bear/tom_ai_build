/// The `todo` concept through the Dart POM (tom_aibuild_base `pom.dart`):
/// the same cases as [TodoConcept], which reads them with `tom_todo_model`
/// directly — the POM must give the same JSON forms, written files and
/// rejections, because it is built on that model (decision BP-16).
///
/// - **read**: the POM's tolerant load ([PomTodoFile.parse]); a file with an
///   error is rejected with the POM's problem — its code (`parse`,
///   `typeMismatch`, `required`) and JSON Pointer as the POM gives them; a
///   todo the model refuses (`invalid` at the refusing field) is named with
///   the code that field's rule in the generated todo schema gives.
/// - **edits**: the POM's edits ([pomTodoTextWith] with the changes
///   [pomNoteChange], [pomBlockedByChange], [pomProcessPositionChange];
///   [pomTodoFileKeyWith]; relocation through [pomPlanRelocation]).
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aibuild_base/pom.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

import '../case_table.dart';
import '../runner.dart';
import 'todo.dart';

/// The todo file's reader through the Dart POM.
class PomTodoConcept implements ConceptImplementation {
  /// The concept, its reject codes taken from the generated todo schema at
  /// [schemaPath] for a field the item model refuses.
  PomTodoConcept(this.schemaPath);

  /// The generated todo schema.
  final String schemaPath;

  late final Map<String, Object?> _schema = jsonDecode(File(schemaPath).readAsStringSync()) as Map<String, Object?>;

  @override
  ConceptDocument read(String text) {
    final file = PomTodoFile.parse(text);
    for (final problem in file.problems) {
      if (problem.severity == PomSeverity.error) throw _rejection(file, problem);
    }
    return _PomTodoDocument(file.file!);
  }

  ConformanceRejection _rejection(PomTodoFile file, PomProblem problem) {
    if (problem.code != 'invalid') {
      return ConformanceRejection(problem.code, problem.pointer, problem.message);
    }
    final segments = problem.pointer.split('/');
    if (segments.length != 4) return ConformanceRejection('invalid', problem.pointer, problem.message);
    final entry = file.entries[int.parse(segments[2])];
    final key = segments[3];
    return ConformanceRejection(todoSchemaCode(_schema, key, entry.raw[key]), problem.pointer, problem.message);
  }
}

class _PomTodoDocument implements ConceptDocument {
  _PomTodoDocument(this.file);

  TomTodoFile file;

  /// The text [write] returns once a relocation chose another file.
  String? _written;

  @override
  Object? toJson() => {
    for (final e in file.header.entries) e.key: e.value,
    'todos': [for (final entry in file.entries) todoEntryJson(entry)],
  };

  @override
  void applyEdit(CaseEdit edit) {
    if (_written != null) throw ConformanceRejection('editUnsupported', edit.path, 'the todo was relocated');
    final segments = edit.path.isEmpty ? const <String>[] : edit.path.substring(1).split('/');
    if (segments.length == 1) {
      final value = switch (edit.op) {
        'set' => edit.value,
        'remove' => null,
        _ => throw ConformanceRejection('editUnsupported', edit.path, '${edit.op} on a file key'),
      };
      file = TomTodoFile.parse(_pom(edit, () => pomTodoFileKeyWith(file, segments.single, value)));
      return;
    }
    if (segments.length < 2 || segments.first != 'todos') {
      throw ConformanceRejection('pathInvalid', edit.path, 'a todo edit names /todos/<i>');
    }
    final index = int.tryParse(segments[1]);
    if (index == null || index < 0 || index >= file.entries.length) {
      throw ConformanceRejection('pathInvalid', edit.path, 'no todo at ${segments[1]}');
    }
    if (edit.op == 'archive' || edit.op == 'delete') {
      _relocate(edit, index);
      return;
    }
    final item = file.entries[index].item!;
    final changes = _changes(edit, item, segments.skip(2).toList());
    file = TomTodoFile.parse(_pom(edit, () => pomTodoTextWith(file, index, changes)));
  }

  /// The POM changes of [edit] on [item].
  static Map<String, Object?> _changes(CaseEdit edit, TomItem item, List<String> rest) {
    final key = rest.isEmpty ? null : rest.first;
    Map<Object?, Object?> value() => (edit.value as Map?) ?? const {};
    return switch (edit.op) {
      'set' when key != null && rest.length == 1 => {key: edit.value},
      'remove' when key != null && rest.length == 1 => {key: null},
      'append' when key != null && rest.length == 1 => {
        key: [...(item.toMap()[key] as List? ?? const []), edit.value],
      },
      'addNote' when rest.isEmpty => pomNoteChange(item, '${value()['date']}', '${value()['text']}'),
      'addBlockedBy' when rest.isEmpty => pomBlockedByChange(item, '${edit.value}'),
      'moveProcess' when rest.isEmpty => pomProcessPositionChange(item, '${value()['process']}', value()['position']),
      _ => throw ConformanceRejection('editUnsupported', edit.path, '${edit.op} at ${edit.path}'),
    };
  }

  /// [run]'s text, a refused POM edit as a rejection.
  static String _pom(CaseEdit edit, String Function() run) {
    try {
      return run();
    } on PomEditException catch (e) {
      throw ConformanceRejection(e.code, edit.path, e.message);
    }
  }

  void _relocate(CaseEdit edit, int index) {
    final value = (edit.value as Map?) ?? const {};
    final plan = (() {
      try {
        return pomPlanRelocation(
          source: file,
          fileName: '${value['fileName']}',
          index: index,
          kind: edit.op == 'archive' ? TomTodoRelocationKind.archive : TomTodoRelocationKind.delete,
          now: _utc('${value['date']}'),
        );
      } on PomEditException catch (e) {
        throw ConformanceRejection(e.code, edit.path, e.message);
      }
    })();
    _written = switch (value['write'] ?? 'source') {
      'sibling' => plan.targetText,
      'journal' => plan.journalText ?? '',
      _ => plan.sourceText,
    };
  }

  /// [text] as a UTC moment, as the reference concept reads it.
  static DateTime _utc(String text) {
    final d = DateTime.parse(text);
    return d.isUtc ? d : DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second);
  }

  @override
  String write() => _written ?? file.text;
}

/// The POM's todo concept with the generated todo schema of the suite at
/// [suiteRoot] (`tom_aiom_conformance/`).
PomTodoConcept pomTodoConceptFor(String suiteRoot) =>
    PomTodoConcept(p.normalize(p.join(suiteRoot, '..', 'schemas', 'pom', 'todo_file.schema.json')));
