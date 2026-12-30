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

  group('composite keywords', () {
    Map<String, Object?> schema({required String thenRef, String idPattern = '^[a-z]+\$'}) => {
      'type': 'object',
      'properties': {
        'entries': {
          'type': 'array',
          'items': {
            'if': {
              'required': ['ref'],
            },
            'then': {r'$ref': '#/\$defs/$thenRef'},
            'else': {r'$ref': r'#/$defs/Full'},
          },
        },
        'names': {
          'type': 'object',
          'propertyNames': {'pattern': '^[a-z]+\$'},
          'additionalProperties': <String, Object?>{},
        },
      },
      'allOf': [
        {
          'if': {
            'required': ['kinds'],
            'properties': {
              'kinds': {
                'type': 'array',
                'contains': {'const': 'issue'},
              },
            },
          },
          'then': {
            'properties': {
              'id': {'pattern': idPattern},
            },
          },
        },
        {
          'if': {
            'required': ['ref'],
          },
          'then': false,
        },
      ],
      r'$defs': {
        thenRef: {
          'type': 'object',
          'required': ['ref'],
        },
        'Full': {'type': 'object'},
      },
    };

    test('AIOMSCMP-ST-4: references inside if / then / else and allOf are resolved; an empty schema for '
        'additionalProperties is true', () {
      final hand = schema(thenRef: 'pointer')
        ..['properties'] = {
          ...(schema(thenRef: 'pointer')['properties'] as Map<String, Object?>),
          'names': {
            'type': 'object',
            'propertyNames': {'pattern': '^[a-z]+\$'},
          },
        };
      expect(compareStructure(normalizeSchema(hand), normalizeSchema(schema(thenRef: 'Pointer'))), isEmpty);
    });

    test('AIOMSCMP-ST-5: a difference inside a branch, contains, propertyNames or a false schema is named by its '
        'path', () {
      final generated = schema(thenRef: 'Pointer', idPattern: '^[A-Z]+\$');
      final names = (generated['properties'] as Map<String, Object?>)['names'] as Map<String, Object?>;
      names['propertyNames'] = {'pattern': '^[A-Z]+\$'};
      final rules = generated['allOf'] as List<Object?>;
      ((rules[0] as Map<String, Object?>)['if'] as Map)['properties'] = {
        'kinds': {
          'type': 'array',
          'contains': {'const': 'mail'},
        },
      };
      (rules[1] as Map<String, Object?>)['then'] = true;
      final diffs = compareStructure(
        normalizeSchema(schema(thenRef: 'pointer')),
        normalizeSchema(generated),
      ).map((d) => '${d.path} ${d.keyword}').toList();
      expect(diffs, [
        '/allOf/0/if/properties/kinds/contains const',
        '/allOf/0/then/properties/id pattern',
        '/allOf/1/then schema',
        '/properties/names/propertyNames pattern',
      ]);
    });

    test('AIOMSCMP-ST-6: branch lists of different lengths are one difference', () {
      final generated = schema(thenRef: 'pointer');
      (generated['allOf'] as List).removeLast();
      final diffs = compareStructure(normalizeSchema(schema(thenRef: 'pointer')), normalizeSchema(generated));
      expect(diffs.map((d) => '${d.path} ${d.keyword} ${d.handKept} ${d.generated}'), [' allOf 2 1']);
    });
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

    test('AIOMSCMP-PAIR-4: a fixture that does not parse is refused alike on both sides, reported, no mismatch', () {
      File(p.join(root.path, 'fixtures', 'x', 'broken.yaml')).writeAsStringSync('id: "unterminated\n');
      final report = run(
        const SchemaPair(
          generated: 'x.schema.json',
          handKept: 'hand/x.schema.json',
          fixtures: ['x'],
          guardFiles: [],
          allowed: [],
        ),
      );
      expect(report.unparsed, ['fixtures/x/broken.yaml']);
      expect(report.verdictMismatches, isEmpty);
      expect(report.passed, isTrue);
    });

    test('AIOMSCMP-PAIR-3: an everywhere entry allows its keyword with exactly its two sides at any path, and fails '
        'when stale', () {
      final generated = jsonDecode(jsonEncode(_draft2020)) as Map<String, Object?>;
      final props = generated['properties'] as Map;
      props['tags'] = {
        'type': ['array', 'null'],
        'items': {
          'type': ['string', 'null'],
        },
      };
      // The other direction is a narrowing, which the entry does not allow.
      props['kind'] = {
        'type': 'string',
        'enum': ['a', 'b'],
      };
      final hand = jsonDecode(jsonEncode(_draft7)) as Map<String, Object?>;
      (hand['properties'] as Map)['kind'] = {
        'enum': ['a', 'b', null],
      };
      File(p.join(root.path, 'hand', 'x.schema.json')).writeAsStringSync(jsonEncode(hand));
      File(p.join(root.path, 'schemas', 'x.schema.json')).writeAsStringSync(jsonEncode(generated));
      SchemaPair pair(List<EverywhereDifference> everywhere) => SchemaPair(
        generated: 'x.schema.json',
        handKept: 'hand/x.schema.json',
        fixtures: const ['x'],
        guardFiles: const [],
        allowed: const [],
        allowedEverywhere: everywhere,
      );
      const nullable = EverywhereDifference('nullable', false, true, 'optional means omitted or null');
      final report = run(pair(const [nullable]));
      expect(report.unallowed.map((d) => '${d.path} ${d.keyword}'), ['/properties/kind nullable']);
      expect(report.staleEverywhere, isEmpty);
      final stale = run(pair(const [nullable, EverywhereDifference('pattern', 'a', 'b', 'never differs')]));
      expect(stale.staleEverywhere.single.keyword, 'pattern');
      expect(stale.passed, isFalse);
    });
  });

  test('AIOMSCMP-CFG-1: an allow-list entry without a reason is refused', () {
    expect(
      () =>
          parsePairs('pairs:\n  - {generated: a, handKept: b, allowed: [{path: /x, keyword: nullable, reason: ""}]}\n'),
      throwsFormatException,
    );
    expect(parsePairs('pairs:\n  - {generated: a, handKept: b}\n').single.fixtures, isEmpty);
    expect(
      () => parsePairs(
        'pairs:\n  - {generated: a, handKept: b, allowedEverywhere: [{keyword: nullable, handKept: false, '
        'generated: true}]}\n',
      ),
      throwsFormatException,
    );
    final everywhere = parsePairs(
      'pairs:\n  - {generated: a, handKept: b, allowedEverywhere: [{keyword: nullable, handKept: false, '
      'generated: true, reason: why}]}\n',
    ).single.allowedEverywhere.single;
    expect([everywhere.keyword, everywhere.handKept, everywhere.generated], ['nullable', false, true]);
  });
}
