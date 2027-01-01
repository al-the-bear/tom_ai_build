// The generated package as committed: every model library with its format
// major, and the support library stamped with the definition hash the
// schemas manifest carries.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_aiom_dart/tom_aiom_dart.dart';

void main() {
  test('AIOMDART-1: every model library reports format major 16', () {
    expect([bkomFormatMajor, wsomFormatMajor, fomFormatMajor, pomFormatMajor], [16, 16, 16, 16]);
  });

  test('AIOMDART-2: the outputs carry the same definition hash', () {
    expect(aiomDefinitionHash, matches(RegExp(r'^[0-9a-f]{64}$')));
    final manifest = jsonDecode(File('../schemas/aiom_generated.json').readAsStringSync()) as Map<String, Object?>;
    expect(manifest['definitionHash'], aiomDefinitionHash);
    for (final lib in ['bkom', 'wsom', 'fom', 'pom', 'src/aiom_support', 'tom_aiom_dart']) {
      expect(
        File('lib/$lib.dart').readAsStringSync(),
        contains('// Definition hash: $aiomDefinitionHash\n'),
        reason: lib,
      );
    }
  });

  test('AIOMDART-3: a storage path is located from its placeholders', () {
    const storage = AiomStorage(
      path: 'quests/{quest}/todos.{quest}.todo.yaml',
      base: AiomPathBase.ai,
      format: AiomFileFormat.yaml,
      tracked: true,
    );
    expect(storage.placeholders, ['quest', 'quest']);
    expect(storage.locate({'quest': 'q'}), 'quests/q/todos.q.todo.yaml');
    expect(() => storage.locate({}), throwsArgumentError);
  });

  test('AIOMDART-4: the testkit sections refuse their key combinations (@Refuses)', () {
    List<String> codes(Map<String, Object?> json) => [
      for (final i in BuildkitTestkit.fromJson(json).validate()) i.code,
    ];
    expect(codes({'runner': 'dart'}), isEmpty);
    expect(
      codes({'report': 'junit'}),
      contains('refused'),
      reason: 'runner settings without a runner, command or each',
    );
    expect(
      codes({
        'each': [
          {'name': 'a', 'command': 'x'},
        ],
        'command': 'dart test',
      }),
      contains('refused'),
      reason: 'a single-runner key beside each',
    );
    List<String> tester(Map<String, Object?> json) => [
      for (final i in BuildkitTestkitTestersItem.fromJson(json).validate()) i.code,
    ];
    expect(tester({'name': 't', 'tool': 'dart'}), isEmpty);
    expect(
      tester({
        'name': 't',
        'tool': 'dart',
        'env': {'A': '1'},
      }),
      contains('refused'),
      reason: 'env without each',
    );
    expect(
      tester({
        'name': 't',
        'each': [
          {'name': 'a', 'command': 'x'},
        ],
        'args': ['-v'],
      }),
      contains('refused'),
      reason: 'args beside each',
    );
  });
}
