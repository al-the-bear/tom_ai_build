// The embedded content type (`@ContentType('Embedded', …)`, SOM §11.3): the
// static validator's rules for its four arguments, the meta carrying them, and
// the emitted DocSpecs schema of the release document holding its content:
// block (tom_specs_model_rules.md §5.6, tom_specs_model_meta_schema.md).
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_specs_clitool/tom_specs_clitool.dart';
import 'package:yaml/yaml.dart';

const _embedded = {
  'type': 'Embedded',
  'description': 'x',
  'mediaType': 'application/vnd.tom.test+yaml',
  'schema': 'https://example.org/test/1.0/test.schema.json',
  'shape': 'list',
  'itemKey': 'id',
};

void main() {
  group('the static validator (tom_specs_model_rules.md §5.6)', () {
    List<String> check(Map<String, Object?> arguments) =>
        checkEmbeddedContentType('Doc.content', arguments);

    test('Embedded with all four arguments passes', () {
      expect(check(_embedded), isEmpty);
    });

    test('Embedded requires mediaType and schema', () {
      expect(check({..._embedded}..remove('mediaType')), [
        contains('requires a non-empty "mediaType"'),
      ]);
      expect(check({..._embedded, 'schema': ' '}), [
        contains('requires a non-empty "schema"'),
      ]);
      expect(
        check({
          'type': 'Embedded',
          'description': 'x',
          'mediaType': 'a',
          'schema': 'b',
        }),
        isEmpty,
        reason: 'shape and itemKey are optional',
      );
    });

    test('shape is list, map or value', () {
      expect(check({..._embedded, 'shape': 'tree'}..remove('itemKey')), [
        contains('shape "tree" is not one of list, map, value'),
      ]);
      for (final shape in ['map', 'value']) {
        expect(check({..._embedded, 'shape': shape}..remove('itemKey')), []);
      }
    });

    test('itemKey only with shape list', () {
      expect(check({..._embedded, 'shape': 'map'}), [
        contains('itemKey is allowed only with shape "list"'),
      ]);
      expect(check({..._embedded}..remove('shape')), [
        contains('itemKey is allowed only with shape "list"'),
      ]);
    });

    test('the four arguments only with Embedded', () {
      expect(check({'type': 'mermaid', 'description': 'x', 'shape': 'list'}), [
        contains('shape is allowed only with @ContentType("Embedded")'),
      ]);
      expect(check({'type': 'mermaid', 'description': 'x'}), isEmpty);
      expect(
        check(
          {'type': 'Form', 'description': 'x', ..._embedded}..['type'] = 'Form',
        ),
        [contains('are allowed only with @ContentType("Embedded")')],
      );
    });
  });

  group('the meta validator', () {
    Map<String, Object?> meta(Map<String, Object?> field) => {
      'classes': {
        'Doc': {
          'fields': [field],
        },
      },
    };
    List<String> embeddedErrors(Map<String, Object?> field) => [
      for (final e in validateSpecModelMeta(meta(field)))
        if (e.contains('embedded')) e,
    ];

    test('an embedded field carries its embedded block', () {
      expect(
        embeddedErrors({
          'name': 'content',
          'contentType': 'Embedded',
          'embedded': {
            'mediaType': 'a',
            'schema': 'b',
            'shape': 'list',
            'itemKey': 'id',
          },
        }),
        isEmpty,
      );
      expect(embeddedErrors({'name': 'content', 'contentType': 'Embedded'}), [
        contains('needs an "embedded" object'),
      ]);
    });

    test('the block\'s keys follow the rules', () {
      expect(
        embeddedErrors({
          'name': 'content',
          'contentType': 'Embedded',
          'embedded': {'schema': 'b', 'shape': 'map', 'itemKey': 'id', 'x': 1},
        }),
        [
          contains('"mediaType" must be a non-empty string'),
          contains('"itemKey" is allowed only with shape "list"'),
          contains('unknown embedded key "x"'),
        ],
      );
      expect(
        embeddedErrors({
          'name': 'content',
          'contentType': 'text',
          'embedded': {'mediaType': 'a', 'schema': 'b'},
        }),
        [contains('allowed only with contentType "Embedded"')],
      );
    });
  });

  group('the generated release document', () {
    final v0 = p.join('..', 'tom_som_dart_v0');

    test('the meta carries the dependency changes\' four fields', () {
      final meta =
          jsonDecode(
                File(
                  p.join(v0, 'meta', 'spec_model.meta.json'),
                ).readAsStringSync(),
              )
              as Map<String, Object?>;
      expect(validateSpecModelMeta(meta), isEmpty);
      final classes = meta['classes'] as Map<String, Object?>;
      final fields =
          (classes['DependencyChanges'] as Map<String, Object?>)['fields']
              as List;
      final content = fields.cast<Map<String, Object?>>().singleWhere(
        (f) => f['name'] == 'content',
      );
      expect(content['contentType'], 'Embedded');
      expect(content['embedded'], {
        'mediaType': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
        'schema':
            'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/'
            'schemas/dependency-change/1.1/dependency-change.schema.json',
        'shape': 'list',
        'itemKey': 'id',
      });
    });

    test('the PRM schema holds format yaml and the content: block', () {
      final schema =
          loadYaml(
                File(
                  p.join(
                    v0,
                    'schemas',
                    'product-and-release-management',
                    'product-and-release-management.1.0.docspecs-schema.yaml',
                  ),
                ).readAsStringSync(),
              )
              as YamlMap;
      final depch = (schema['section-types'] as YamlMap)['depch'] as YamlMap;
      expect(depch['format'], 'yaml');
      expect(depch['content'], {
        'media-type': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
        'schema':
            'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/'
            'schemas/dependency-change/1.1/dependency-change.schema.json',
        'shape': 'list',
        'item-key': 'id',
      });
    });
  });
}
