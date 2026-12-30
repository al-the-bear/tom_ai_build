import 'package:tom_om_generator_base/annotations.dart';

/// A todo record: TypeScript and schema only (the Dart side keeps its own model).
@StoredIn('quests/{quest}/todos.{quest}.todo.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://example.com/todo.schema.json', version: '1.3')
@Targets([LanguageTarget.typescript, LanguageTarget.schema])
@Open()
class TodoRecord {
  /// The todo's id.
  @Field(required: true)
  String id = '';

  /// The todos it waits for.
  @Field(key: 'blocked_by')
  @RefersTo(TodoRecord, crossQuest: true)
  List<String> blockedBy = [];

  /// The todos waiting for it.
  @InverseOf('blockedBy')
  List<String> blocking = [];

  /// Its decisions.
  List<TodoDecision> decisions = [];
}

/// A decision of a todo.
class TodoDecision {
  /// What is to be decided.
  String summary = '';
}

/// One entry of a host trail.
@StoredIn('quests/{quest}/history/trail.{host}.md', format: FileFormat.markdownEntries)
@WriteDiscipline(WriteMode.appendOnlyPerHost)
class TrailEntry {
  /// The entry's title line.
  @Field(required: true)
  String title = '';
}
