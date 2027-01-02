/// The todo side of `tomspecs :spec-dep-check`: every quest's todo files
/// read with `tom_todo_model` (its file codec and its pointer resolver) into
/// the neutral snapshot the runtime's `checkDependencies`,
/// `planDependencyUpdate` and `planCandidatesSync` compare.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_todo_model/tom_todo_model.dart';

/// What [readDepCheckTodos] answers: the snapshot and the files that did not
/// parse (`<quest>/<file>`).
class DepCheckTodos {
  /// One todo per `<quest>/<id>`, a pointer carrying its record's fields.
  final List<SpecDepTodo> todos;

  /// The todo files that did not parse.
  final List<String> unreadable;

  /// Every part.
  const DepCheckTodos(this.todos, this.unreadable);
}

/// The quests below [questsRoot] (`_ai/quests`) as a [TomTodoSource]: each
/// folder a quest, its `*.todo.yaml` files (siblings included) read from
/// disk.
class DepCheckTodoSource implements TomTodoSource {
  /// The folder holding one folder per quest.
  final String questsRoot;

  /// Every part.
  DepCheckTodoSource(this.questsRoot);

  @override
  List<String> quests() {
    final dir = Directory(questsRoot);
    if (!dir.existsSync()) return const [];
    return [
      for (final d in dir.listSync().whereType<Directory>()) p.basename(d.path),
    ]..sort();
  }

  @override
  List<String> todoFileNames(String quest) {
    final dir = Directory(p.join(questsRoot, quest));
    if (!dir.existsSync()) return const [];
    return [
      for (final f in dir.listSync().whereType<File>())
        if (f.path.endsWith('.todo.yaml')) p.basename(f.path),
    ]..sort();
  }

  @override
  String? readTodoFile(String quest, String fileName) {
    final f = File(p.join(questsRoot, quest, fileName));
    return f.existsSync() ? f.readAsStringSync() : null;
  }
}

/// Reads every todo of [source] into the double check's snapshot.
///
/// Each quest file (live, archived, deleted; never a session file) is parsed
/// with [TomTodoFile.parse]; one that does not parse is answered in
/// [DepCheckTodos.unreadable] and its todos are left out. A todo is read from
/// its YAML as written (`status`, `source`, `change_item`, `body`,
/// `body_type`, `due`, `processes`, `comprised_of`, `title`, `description`,
/// `group_kind`, `product`, `blocked_by`, `dependencies`, `filed_by`), with the name of the file it is
/// in; a pointer (`ref`) carries the
/// fields of the record [TomTodoResolver] resolves it to, and `deleted` when
/// that record is deleted. The live entry of an id wins over an archived one,
/// an archived one over a deleted one.
DepCheckTodos readDepCheckTodos(TomTodoSource source) {
  final unreadable = <String>[];
  // `<quest>/<id>` → (the raw entry, its sibling, its file's name).
  final raw = <String, (Map<String, Object?>, TomTodoFileSibling, String)>{};
  for (final quest in source.quests()) {
    for (final name in source.todoFileNames(quest)) {
      final parsed = TomTodoFileName.parse(name);
      if (parsed == null || parsed.family == TomTodoFileFamily.session) {
        continue;
      }
      final text = source.readTodoFile(quest, name);
      if (text == null) {
        unreadable.add('$quest/$name');
        continue;
      }
      final TomTodoFile file;
      try {
        file = TomTodoFile.parse(text);
      } on Object {
        unreadable.add('$quest/$name');
        continue;
      }
      for (final entry in file.entries) {
        final id = entry.raw['id'];
        if (id == null) continue;
        final ref = '$quest/$id';
        final had = raw[ref];
        if (had == null || parsed.sibling.index < had.$2.index) {
          raw[ref] = (entry.raw, parsed.sibling, name);
        }
      }
    }
  }

  final resolver = TomTodoResolver(source);
  final todos = <SpecDepTodo>[];
  for (final MapEntry(key: ref, value: (entry, sibling, file)) in raw.entries) {
    var fields = entry;
    var deleted = sibling == TomTodoFileSibling.deleted;
    if (entry['ref'] != null) {
      final slash = ref.indexOf('/');
      final r = resolver.resolve(
        ref.substring(0, slash),
        ref.substring(slash + 1),
      );
      final record = r.record;
      if (record == null) continue;
      fields = raw[record.ref]?.$1 ?? entry;
      deleted = r.isDeleted;
      // A flow without an owner is the record's quest's, not the pointer's.
      todos.add(
        _snapshot(ref, fields, deleted, file, ownerQuest: record.quest),
      );
      continue;
    }
    todos.add(_snapshot(ref, fields, deleted, file));
  }
  return DepCheckTodos(todos, unreadable);
}

SpecDepTodo _snapshot(
  String ref,
  Map<String, Object?> f,
  bool deleted,
  String file, {
  String? ownerQuest,
}) {
  String? text(String key) => f[key] == null ? null : '${f[key]}';
  final body = f['body'];
  return SpecDepTodo(
    ref: ref,
    status: text('status'),
    source: text('source'),
    changeItem: text('change_item'),
    // A mapping body (a Webwork type) is kept as its JSON text; the check
    // reads only text bodies of the interface extract's media type.
    body: body == null ? null : (body is String ? body : jsonEncode(body)),
    bodyType: text('body_type'),
    due: text('due'),
    deleted: deleted,
    processes: [
      for (final e in (f['processes'] as List?) ?? const [])
        if (e is Map)
          SpecDepTodoProcess(
            '${e['process']}',
            owner: e['owner'] as String? ?? ownerQuest,
            status: e['status'] as String?,
          ),
    ],
    members: [for (final m in (f['comprised_of'] as List?) ?? const []) '$m'],
    file: file,
    title: text('title'),
    description: text('description'),
    groupKind: text('group_kind'),
    product: text('product'),
    blockedBy: [for (final b in (f['blocked_by'] as List?) ?? const []) '$b'],
    dependencies: [
      for (final b in (f['dependencies'] as List?) ?? const []) '$b',
    ],
    filedByTodo: switch (f['filed_by']) {
      final Map m when m['todo'] != null => '${m['todo']}',
      _ => null,
    },
  );
}
