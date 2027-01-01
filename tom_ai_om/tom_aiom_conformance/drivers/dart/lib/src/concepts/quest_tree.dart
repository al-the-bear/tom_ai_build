/// The `todo_quest_tree` concept: todos addressed from a quest across
/// quests, through the Dart POM (`Pom.findTodo`, `Pom.resolveTodo`,
/// `Pom.updateQuestTodo`); the TypeScript side goes through tom_aiom_ts_api's
/// `findQuestTodo`, `resolveQuestTodo` and `updateQuestTodo`, and both must
/// give the same answers and write the same files.
///
/// A fixture describes a tree as JSON (`files`: each root-relative path
/// with its text; `lookups`: the quests and ids to look up). **read** builds the tree in a temporary
/// folder and reads as `{"lookups": [{"quest", "id", "found", "record"}]}`:
/// `found` the entry the id addresses (`{quest, id, file, ref}`, `file` its
/// file name, `ref` null for a todo of its own), `record` the record it
/// stands for (`{quest, id, file}`), each null when there is none. **edit**
/// takes `update` with `value` `{quest, id, changes}` (the record written,
/// the `blocking` sync run) and writes the tree as `{"files": {...}}` (every
/// file, sorted), two-space JSON. A fixture that is no JSON is rejected
/// `parse`; one that is no object with a `files` object `typeMismatch`, both
/// at `""`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_aibuild_base/pom.dart';

import '../case_table.dart';
import '../runner.dart';

/// Todos addressed across quests through the Dart POM.
class QuestTreeConcept implements ConceptImplementation {
  /// The concept.
  const QuestTreeConcept();

  @override
  ConceptDocument read(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException catch (e) {
      throw ConformanceRejection('parse', '', e.message);
    }
    final files = json is Map ? json['files'] : null;
    if (files is! Map ||
        files.entries.any((e) => e.key is! String || e.value is! String)) {
      throw ConformanceRejection(
        'typeMismatch',
        '',
        'a tree is {"files": {"<path>": "<text>"}, "lookups": [...]}',
      );
    }
    final lookups = json is Map && json['lookups'] is List
        ? [
            for (final l in json['lookups'] as List)
              if (l is Map) (quest: '${l['quest']}', id: '${l['id']}'),
          ]
        : <({String quest, String id})>[];
    return _QuestTreeDocument(files.cast<String, String>(), lookups);
  }
}

class _QuestTreeDocument implements ConceptDocument {
  _QuestTreeDocument(Map<String, String> files, this.lookups)
    : root = Directory.systemTemp
          .createTempSync('aiomc_quest_tree_')
          .resolveSymbolicLinksSync() {
    for (final MapEntry(:key, :value) in files.entries) {
      File(p.joinAll([root, ...key.split('/')]))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(value);
    }
    pom = Pom(aiFolder: p.join(root, '_ai'), root: root, host: 'conformance');
  }

  final String root;
  final List<({String quest, String id})> lookups;
  late final Pom pom;

  Map<String, Object?>? _place(
    ({String quest, PomTodoHit hit})? h, {
    required bool withRef,
  }) => h == null
      ? null
      : {
          'quest': h.quest,
          'id': h.hit.id,
          'file': p.basename(h.hit.file.path),
          if (withRef) 'ref': h.hit.ref,
        };

  @override
  Object? toJson() => {
    'lookups': [
      for (final l in lookups)
        {
          'quest': l.quest,
          'id': l.id,
          'found': _place(pom.findTodo(l.quest, l.id), withRef: true),
          'record': _place(pom.resolveTodo(l.quest, l.id), withRef: false),
        },
    ],
  };

  @override
  void applyEdit(CaseEdit edit) {
    final v = edit.value;
    if (edit.op != 'update' || v is! Map || v['changes'] is! Map) {
      throw ConformanceRejection(
        'editUnsupported',
        edit.path,
        'a tree takes update {quest, id, changes}',
      );
    }
    final r = pom.updateQuestTodo(
      '${v['quest']}',
      '${v['id']}',
      (v['changes'] as Map).cast<String, Object?>(),
    );
    if (!r.ok) {
      throw ConformanceRejection(r.code ?? 'refused', edit.path, r.error ?? '');
    }
  }

  @override
  String write() {
    final files = <String, String>{};
    for (final f in Directory(root).listSync(recursive: true)) {
      if (f is File) {
        files[p.split(p.relative(f.path, from: root)).join('/')] = f
            .readAsStringSync();
      }
    }
    final sorted = {for (final k in files.keys.toList()..sort()) k: files[k]};
    return '${const JsonEncoder.withIndent('  ').convert({'files': sorted})}\n';
  }
}
