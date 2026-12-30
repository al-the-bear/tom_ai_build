// The comparison's parts: the structure of a Draft 7 and a 2020-12 schema
// read alike, the differences found, verdict mismatches, stale allow-list
// entries, and the config's refusals.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aiom_schema_comparison/tom_aiom_schema_comparison.dart';

const _draft7 = {
  r'$schema': 'http://json-schema.org/draft-07/schema#',
  'type': 'object',
  'required': ['id'],
  'properties': {
    'id': {r'$ref': '#/definitions/id'},
    'kind': {
      'enum': ['a', 'b'],
    },
    'tags': {
      'type': 'array',
      'items': {'type': 'string'},
    },
  },
  'definitions': {
    'id': {'type': 'string', 'pattern': r'^[a-z]+$'},
  },
};

const _draft2020 = {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'type': 'object',
  'properties': {
    'id': {'type': 'string', 'pattern': r'^[a-z]+$'},
    'kind': {r'$ref': r'#/$defs/Kind'},
    'tags': {
      'type': 'array',
      'items': {'type': 'string'},
    },
  },
  'required': ['id'],
  'additionalProperties': true,
  r'$defs': {
    'Kind': {
      'type': 'string',
      'enum': ['b', 'a'],
    },
  },
};

void main() {
  test('AIOMSCMP-ST-1: a Draft 7 schema with definitions and a 2020-12 schema with \$defs compare equal', () {
    expect(compareStructure(normalizeSchema(_draft7), normalizeSchema(_draft2020)), isEmpty);
  });

  test('AIOMSCMP-ST-2: nullability, keywords, properties, required, additionalProperties and items differ by path', () {
    final generated = jsonDecode(jsonEncode(_draft2020)) as Map<String, Object?>;
    final props = generated['properties'] as Map<String, Object?>;
    props['tags'] = {
      'type': ['array', 'null'],
      'items': {'type': 'string', 'minLength': 1},
    };
    props['extra'] = {'type': 'integer'};
    generated['required'] = ['id', 'kind'];
    generated['additionalProperties'] = false;
    final diffs = compareStructure(
      normalizeSchema(_draft7),
      normalizeSchema(generated),
    ).map((d) => '${d.path} ${d.keyword}').toList();
    expect(diffs, [
      ' required',
      ' additionalProperties',
      '/properties/extra property',
      '/properties/tags nullable',
      '/properties/tags/items minLength',
    ]);
  });

  test('AIOMSCMP-ST-3: an optional \$ref admitting null (anyOf with null) is nullable', () {
    final n = normalizeSchema({
      'type': 'object',
      'properties': {
        'k': {
          'anyOf': [
            {r'$ref': r'#/$defs/K'},
            {'type': 'null'},
          ],
        },
      },
      r'$defs': {
        'K': {
          'type': 'string',
          'enum': ['x'],
        },
      },
    });
    final k = n.properties['k']!;
    expect(k.nullable, isTrue);
    expect(k.types, {'string'});
    expect(k.keywords['enum'], ['x']);
  });

  group('a pair', () {
    late Directory root;
    setUp(() {
      root = Directory.systemTemp.createTempSync('aiomscmp_');
      void write(String rel, String text) => File(p.join(root.path, rel))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(text);
      write('hand/x.schema.json', jsonEncode(_draft7));
      write('schemas/x.schema.json', jsonEncode(_draft2020));
      write('fixtures/x/good.yaml', 'id: abc\nkind: a\n');
      write('fixtures/x/bad.yaml', 'id: ABC\n');
      write('guard/bad-kind.json', '{"id": "abc", "kind": "c"}');
    });
    tearDown(() => root.deleteSync(recursive: true));

    PairReport run(SchemaPair pair) => comparePair(
      pair,
      schemasRoot: p.join(root.path, 'schemas'),
      tomRoot: root.path,
      fixturesRoot: p.join(root.path, 'fixtures'),
    );

    test('AIOMSCMP-PAIR-1: the same verdicts pass; a stale allow-list entry fails', () {
      final report = run(
        const SchemaPair(
          generated: 'x.schema.json',
          handKept: 'hand/x.schema.json',
          fixtures: ['x'],
          guardFiles: ['guard/bad-kind.json'],
          allowed: [AllowedDifference('/properties/id', 'pattern', 'once differed')],
        ),
      );
      expect(report.files, ['fixtures/x/bad.yaml', 'fixtures/x/good.yaml', 'guard/bad-kind.json']);
      expect(report.verdictMismatches, isEmpty);
      expect(report.differences, isEmpty);
      expect(report.staleAllowed.single.path, '/properties/id');
      expect(report.passed, isFalse);
    });

    test('AIOMSCMP-PAIR-2: a differing verdict is named with the file and the rejecting side\'s first error', () {
      final generated = jsonDecode(jsonEncode(_draft2020)) as Map<String, Object?>;
      ((generated['properties'] as Map)['id'] as Map).remove('pattern');
      File(p.join(root.path, 'schemas', 'x.schema.json')).writeAsStringSync(jsonEncode(generated));
      final report = run(
        const SchemaPair(
          generated: 'x.schema.json',
          handKept: 'hand/x.schema.json',
          fixtures: ['x'],
          guardFiles: [],
          allowed: [],
        ),
      );
      expect(
        report.verdictMismatches.single,
        startsWith('fixtures/x/bad.yaml: hand-kept rejects, generated accepts (pattern at /id'),
      );
      expect(report.unallowed.map((d) => '${d.path} ${d.keyword}'), ['/properties/id pattern']);
    });
  });

  test('AIOMSCMP-CFG-1: an allow-list entry without a reason is refused', () {
    expect(
      () =>
          parsePairs('pairs:\n  - {generated: a, handKept: b, allowed: [{path: /x, keyword: nullable, reason: ""}]}\n'),
      throwsFormatException,
    );
    expect(parsePairs('pairs:\n  - {generated: a, handKept: b}\n').single.fixtures, isEmpty);
  });
}
