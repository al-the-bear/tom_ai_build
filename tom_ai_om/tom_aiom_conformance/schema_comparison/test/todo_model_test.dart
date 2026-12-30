// The generated todo schema against the shared todo model, as the check rule
// todos.model-schema holds the hand-kept one: the status and priority
// values, the field set, the optional fields admitting null and the id
// patterns agree. The model's sources are read from tom_todo_model on `main`
// (not branched), as the hand-kept schemas are.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aibuild_base/tom_aibuild_base.dart';

final _here = Directory.current.path;
final _schema = p.normalize(p.join(_here, '..', '..', 'schemas', 'pom', 'todo_file.schema.json'));
final _model = p.normalize(p.join(_here, '..', '..', '..', '..', 'modules', 'tom_todo_model', 'lib', 'src'));

void main() {
  test('AIOMSCMP-TODO-1: the generated todo schema agrees with tom_todo_model (todos.model-schema)', () {
    if (!Directory(_model).existsSync()) {
      markTestSkipped('tom_todo_model is not cloned beside the branch: $_model');
      return;
    }
    String source(String file) {
      final f = File(p.join(_model, file));
      return f.existsSync() ? f.readAsStringSync() : '';
    }

    final findings = todoModelFindings(
      model: '${source('todo.dart')}\n${source('item.dart')}',
      schema: jsonDecode(File(_schema).readAsStringSync()) as Map<String, Object?>,
      ids: source('todo_ids.dart'),
      issue: source('item_issue.dart'),
      release: source('todo_release.dart'),
    );
    expect([for (final (kind, message) in findings) '$kind: $message'], isEmpty);
  });
}
