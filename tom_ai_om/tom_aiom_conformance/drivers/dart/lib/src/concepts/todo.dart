/// The `todo` concept (`*.todo.yaml`, the POM) on the Dart side: read and
/// written with the published `tom_todo_model` — the reference the todo
/// cases' expected files are produced from (DP-part-generated-models-3).
///
/// - **read**: `TomTodoFile.parse`; the JSON form is the file's header keys
///   and, per todo, the item's flat form (`TomItem.toMap`) with every key the
///   model does not know kept as written. A todo without a title reads
///   without one (the codec fills an empty headline only for its own use).
/// - **reject**: a file the codec cannot read (`parse` for YAML it cannot
///   parse, `typeMismatch` at `""` for one that is no mapping, at `/todos`
///   for a `todos` that is no list), and the first todo the model refuses, at
///   the field that makes it refuse — its code taken from the field's rule in
///   the generated todo schema (`typeMismatch`, `enumValue`, `pattern`), or
///   `required` for a missing `id`; inside the field, at the list element or
///   map entry that makes it refuse when its rule says why (`anyPresent`: a
///   record holding no key of a set it needs one of; `alternative`: a value
///   fitting none of its alternatives).
/// - **write**: the file's text; every edit is a splice into it.
/// - **edits** (paths are JSON Pointers into the JSON form): `set`, `remove`
///   and `append` on a todo's key (`/todos/<i>/<key>`) or a file key
///   (`/<key>`); `addNote` (`value`: `{date, text}`) appends a dated
///   paragraph to the notes; `addBlockedBy` (`value`: an id) appends to
///   `blocked_by` unless it is there; `moveProcess` (`value`: `{process,
///   position}`) sets that process entry's position; `archive` and `delete`
///   (`value`: `{date, fileName, write}`) relocate the todo as
///   `tomPlanTodoRelocation` does into a new sibling, and the document then
///   writes the file `write` names: `source` (default) or `sibling`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_todo_model/tom_todo_model.dart';

import '../case_table.dart';
import '../runner.dart';

/// The todo file's reader, on `tom_todo_model`.
class TodoConcept implements ConceptImplementation {
  /// The concept, its reject codes taken from the generated todo schema at
  /// [schemaPath] (`tom_ai_om/schemas/pom/todo_file.schema.json`).
  TodoConcept(this.schemaPath);

  /// The generated todo schema.
  final String schemaPath;

  late final Map<String, Object?> _schema = jsonDecode(File(schemaPath).readAsStringSync()) as Map<String, Object?>;

  @override
  ConceptDocument read(String text) {
    final file = _parse(text);
    for (final entry in file.entries) {
      if (entry.error != null) throw _rejection(entry);
    }
    return _TodoDocument(file);
  }

  static TomTodoFile _parse(String text) {
    try {
      return TomTodoFile.parse(text);
    } on TomTodoFileFormatException catch (e) {
      final message = e.message;
      if (message.contains('"todos" is not a list')) throw ConformanceRejection('typeMismatch', '/todos', message);
      if (message.contains('is a mapping')) throw ConformanceRejection('typeMismatch', '', message);
      throw ConformanceRejection('parse', '', message);
    }
  }

  /// The rejection of a refused todo: the field whose absence lets the model
  /// read it, with the code its rule in the generated schema gives.
  ConformanceRejection _rejection(TomTodoFileEntry entry) {
    final at = '/todos/${entry.index}';
    if (entry.raw['id'] == null) return ConformanceRejection('required', '$at/id', entry.error!);
    final known = _knownFields(entry.raw);
    for (final key in known.keys) {
      if (!_reads(_without(known, key))) continue;
      final (code, path) = todoFieldRefusal(_schema, entry.raw, key, '$at/$key');
      return ConformanceRejection(code, path, entry.error!);
    }
    return ConformanceRejection('invalid', at, entry.error!);
  }
}

/// The refusal of the todo [raw] at its field [key] (at [path]), the field
/// that makes the item model refuse it: [todoRefusal] with the model's
/// reading of the todo with that field replaced.
(String, String) todoFieldRefusal(Map<String, Object?> schema, Map<String, Object?> raw, String key, String path) {
  final known = _knownFields(raw);
  final without = _without(known, key);
  return todoRefusal(schema, key, known[key], path, (value) => _reads({...without, key: value}));
}

/// The keys of [raw] the item model knows, each with its value (null ones left out).
Map<String, Object?> _knownFields(Map<String, Object?> raw) => {
  for (final e in raw.entries)
    if (TomItem.fields.contains(e.key) && e.value != null) e.key: e.value,
};

/// [known] without [key], with the title the codec fills for its own use.
Map<String, Object?> _without(Map<String, Object?> known, String key) =>
    (Map.of(known)..remove(key))..putIfAbsent('title', () => '');

bool _reads(Map<String, Object?> item) {
  try {
    TomItem.fromMap(item);
    return true;
  } on Object {
    return false;
  }
}

class _TodoDocument implements ConceptDocument {
  _TodoDocument(this.file);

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
      _fileKey(edit, segments.single);
      return;
    }
    if (segments.length < 2 || segments.first != 'todos') {
      throw ConformanceRejection('pathInvalid', edit.path, 'a todo edit names /todos/<i>');
    }
    final index = int.tryParse(segments[1]);
    if (index == null || index < 0 || index >= file.entries.length) {
      throw ConformanceRejection('pathInvalid', edit.path, 'no todo at ${segments[1]}');
    }
    switch (edit.op) {
      case 'archive' || 'delete':
        _relocate(edit, index);
        return;
      default:
        final map = file.entries[index].item!.toMap();
        _editItem(edit, map, segments.skip(2).toList());
        file = TomTodoFile.parse(file.withItem(index, TomItem.fromMap(map)));
    }
  }

  void _fileKey(CaseEdit edit, String key) {
    final value = switch (edit.op) {
      'set' => edit.value,
      'remove' => null,
      _ => throw ConformanceRejection('editUnsupported', edit.path, '${edit.op} on a file key'),
    };
    file = TomTodoFile.parse(file.withFileKey(key, value));
  }

  static void _editItem(CaseEdit edit, Map<String, Object?> map, List<String> rest) {
    final key = rest.isEmpty ? null : rest.first;
    Map<Object?, Object?> value() => (edit.value as Map?) ?? const {};
    switch (edit.op) {
      case 'set' when key != null && rest.length == 1:
        map[key] = edit.value;
      case 'remove' when key != null && rest.length == 1:
        map.remove(key);
      case 'append' when key != null && rest.length == 1:
        map[key] = [...(map[key] as List? ?? const []), edit.value];
      case 'addNote' when rest.isEmpty:
        final note = '${value()['date']}: ${value()['text']}';
        final notes = (map['notes'] as String?) ?? '';
        map['notes'] = notes.isEmpty ? note : '${notes.trimRight()}\n\n$note';
      case 'addBlockedBy' when rest.isEmpty:
        final list = [...(map['blocked_by'] as List? ?? const [])];
        if (!list.contains(edit.value)) list.add(edit.value);
        map['blocked_by'] = list;
      case 'moveProcess' when rest.isEmpty:
        final processes = [
          for (final entry in (map['processes'] as List? ?? const []))
            if (entry is Map && entry['process'] == value()['process'])
              {...entry, 'position': value()['position']}
            else
              entry,
        ];
        map['processes'] = processes;
      default:
        throw ConformanceRejection('editUnsupported', edit.path, '${edit.op} at ${edit.path}');
    }
  }

  void _relocate(CaseEdit edit, int index) {
    final value = (edit.value as Map?) ?? const {};
    final plan = tomPlanTodoRelocation(
      source: file,
      fileName: '${value['fileName']}',
      index: index,
      kind: edit.op == 'archive' ? TomTodoRelocationKind.archive : TomTodoRelocationKind.delete,
      now: _utc('${value['date']}'),
    );
    _written = switch (value['write'] ?? 'source') {
      'sibling' => plan.targetText,
      _ => plan.sourceText,
    };
  }

  /// [text] as a UTC moment: a date or a time without an offset is read as
  /// UTC, so the stamped date is the same on every machine.
  static DateTime _utc(String text) {
    final d = DateTime.parse(text);
    return d.isUtc ? d : DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second);
  }

  @override
  String write() => _written ?? file.text;
}

/// The todo concept with the generated todo schema of the suite at
/// [suiteRoot] (`tom_aiom_conformance/`).
TodoConcept todoConceptFor(String suiteRoot) =>
    TodoConcept(p.normalize(p.join(suiteRoot, '..', 'schemas', 'pom', 'todo_file.schema.json')));

/// The JSON form of a todo [entry] the model reads: its flat form
/// (`TomItem.toMap`) with every key the model does not know kept as written;
/// a todo without a title reads without one (the codec fills an empty
/// headline only for its own use).
Map<String, Object?> todoEntryJson(TomTodoFileEntry entry) {
  final map = entry.item!.toMap();
  if (!entry.raw.containsKey('title') && map['title'] == '') map.remove('title');
  for (final key in entry.unknownKeys) {
    map[key] = entry.raw[key];
  }
  return map;
}

/// Where inside the refused value [value] of the todo field [key] (at
/// [path]) the item model refuses it, and the shared code: drilled into the
/// list element or map entry whose removal alone lets the model read the
/// field ([reads] tells for a whole new value of it), following the
/// generated todo [schema]'s rules; it stops at a record holding no key of a
/// set its rule needs one of (`anyPresent`) or a value fitting none of its
/// alternatives (`alternative`). Else the field itself with its code
/// ([todoSchemaCode]).
(String, String) todoRefusal(
  Map<String, Object?> schema,
  String key,
  Object? value,
  String path,
  bool Function(Object? value) reads,
) {
  final record = _resolveRule(schema, (_defs(schema)['TodoRecord'] as Map?) ?? const {});
  var rule = _resolveRule(schema, (record['properties'] as Map?)?[key]);
  Object? current = value;
  var at = path;
  // The field's value with [current] replaced by a new value.
  Object? Function(Object? v) rebuild = (v) => v;
  while (true) {
    if (_isAlternatives(rule)) return ('alternative', at);
    if (current is Map && _missesKeySet(rule, current)) return ('anyPresent', at);
    final outer = rebuild;
    if (current is List) {
      final list = current;
      final i = [for (var i = 0; i < list.length; i++) i].where((i) => reads(outer([...list]..removeAt(i)))).firstOrNull;
      if (i == null) break;
      rule = _resolveRule(schema, rule['items']);
      current = list[i];
      at = '$at/$i';
      rebuild = (v) => outer([...list]..[i] = v);
    } else if (current is Map) {
      final map = current;
      final k = map.keys.where((k) => reads(outer({...map}..remove(k)))).firstOrNull;
      if (k == null) break;
      rule = _resolveRule(schema, (rule['properties'] as Map?)?[k] ?? rule['additionalProperties']);
      current = map[k];
      at = '$at/$k';
      rebuild = (v) => outer({...map, k: v});
    } else {
      break;
    }
  }
  return (todoSchemaCode(schema, key, value), path);
}

Map<Object?, Object?> _defs(Map<String, Object?> schema) => (schema[r'$defs'] as Map?) ?? const {};

/// [s] with its `$ref` followed and a nullable `anyOf` (one branch beside
/// `null`) unwrapped.
Map<Object?, Object?> _resolveRule(Map<String, Object?> schema, Object? s) {
  var node = s is Map ? s : const <Object?, Object?>{};
  final ref = node[r'$ref'];
  if (ref is String) node = (_defs(schema)[ref.split('/').last] as Map?) ?? const {};
  final anyOf = node['anyOf'];
  if (anyOf is List) {
    final nonNull = anyOf.where((b) => !(b is Map && b['type'] == 'null')).toList();
    if (nonNull.length == 1 && nonNull.length != anyOf.length) return _resolveRule(schema, nonNull.single);
  }
  return node;
}

/// Whether [branches] are key sets: each `{required: [...]}` alone.
bool _keySets(Object? branches) =>
    branches is List && branches.every((b) => b is Map && b.length == 1 && b['required'] is List);

/// Whether [rule] chooses among alternatives (`anyOf` / `oneOf` that are no key sets).
bool _isAlternatives(Map<Object?, Object?> rule) => [
  rule['anyOf'],
  rule['oneOf'],
].any((b) => b is List && b.isNotEmpty && !_keySets(b));

/// Whether [value] holds no key of a key set [rule] needs one of (its own
/// `anyOf`, or one in its `allOf`); a null key counts as absent.
bool _missesKeySet(Map<Object?, Object?> rule, Map<Object?, Object?> value) {
  final sets = [
    rule['anyOf'],
    for (final a in (rule['allOf'] as List?) ?? const []) a is Map ? a['anyOf'] : null,
  ].where(_keySets).cast<List>();
  return sets.any(
    (set) => !set.any((b) => ((b as Map)['required'] as List).every((k) => value[k] != null)),
  );
}

/// The shared reject code of a todo field [key] holding [value] that the
/// item model refuses, from the field's rule in the generated todo [schema]:
/// `typeMismatch`, `enumValue`, `pattern`, else `invalid`.
String todoSchemaCode(Map<String, Object?> schema, String key, Object? value) {
  final defs = (schema[r'$defs'] as Map?) ?? const {};
  Map<Object?, Object?> resolve(Object? s) {
    var node = s is Map ? s : const <Object?, Object?>{};
    final ref = node[r'$ref'];
    if (ref is String) node = (defs[ref.split('/').last] as Map?) ?? const {};
    final anyOf = node['anyOf'];
    if (anyOf is List) {
      final nonNull = anyOf.where((b) => !(b is Map && b['type'] == 'null')).toList();
      if (nonNull.length == 1) return resolve(nonNull.single);
    }
    return node;
  }

  final record = (defs['TodoRecord'] as Map?) ?? const {};
  final rule = resolve((record['properties'] as Map?)?[key]);
  final types = rule['type'] is List ? (rule['type'] as List).toSet() : {rule['type']};
  final type = switch (value) {
    String() => 'string',
    bool() => 'boolean',
    int() => 'integer',
    num() => 'number',
    List() => 'array',
    _ => 'object',
  };
  final typeOk = rule['type'] == null || types.contains(type) || (type == 'integer' && types.contains('number'));
  if (!typeOk) return 'typeMismatch';
  final values = rule['enum'];
  if (values is List && !values.contains(value)) return 'enumValue';
  final pattern = rule['pattern'];
  if (pattern is String && value is String && !RegExp(pattern).hasMatch(value)) return 'pattern';
  return 'invalid';
}
