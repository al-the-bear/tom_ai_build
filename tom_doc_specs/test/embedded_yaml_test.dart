// Embedded YAML sections (DocSpecs specification, *Embedded YAML*): the
// content: block of a section type, the JSON schema registry and its lookup,
// and every finding with a failing and a passing case.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_doc_specs/tom_doc_specs.dart';

const _todoId =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/todo/1.0/todo.schema.json';
const _testIds = 'https://example.org/tom-doc-specs-test';

/// The fixture tree, copied for the run with every `_tom` folder renamed
/// `.tom`: the lookups under test read `.tom/docspecs-schema/` and
/// `.tom/schemas/`, and `dart pub publish` leaves dot-folders out of the
/// archive, so the fixtures are stored as `_tom` and the published tests can
/// still run.
late String _root;

String get _schemaFile => p.join(
  _root,
  '.tom',
  'docspecs-schema',
  'embedded',
  'embedded.1.0.docspecs-schema.yaml',
);

/// Copies [source] into [target], renaming every `_tom` folder `.tom`.
void _copyFixtures(Directory source, String target) {
  for (final entity in source.listSync(recursive: true)) {
    if (entity is! File) continue;
    final relative = p.split(p.relative(entity.path, from: source.path));
    final renamed = [
      for (final part in relative) part == '_tom' ? '.tom' : part,
    ];
    final destination = File(p.joinAll([target, ...renamed]));
    destination.parent.createSync(recursive: true);
    entity.copySync(destination.path);
  }
}

/// The fixture schema [name] under `schemas/`, as a path relative to the
/// DocSpecs schema file (how a `schema:` value names it).
String _fromSchemaFile(String name) =>
    p.relative(p.join(_root, 'schemas', name), from: p.dirname(_schemaFile));

/// The embedded YAML findings of fixture [name] (under `docs/` unless
/// [folder] says otherwise), as ValidationError objects.
List<ValidationError> _findings(String name, {String folder = 'docs'}) {
  final path = p.join(_root, folder, '$name.docspecs.md');
  final doc = DocSpecs.scanDocumentSync(filePath: path);
  expect(doc.wasValidated, isTrue, reason: '$name was not validated');
  final schema = SchemaLoader.loadSync(_schemaFile);
  return DocSpecsValidator(schema: schema)
      .validate(doc)
      .where((e) => e.code?.startsWith('embedded') ?? false)
      .toList();
}

List<String?> _codes(List<ValidationError> findings) =>
    findings.map((e) => e.code).toList();

void main() {
  late Directory scratch;
  setUpAll(() {
    scratch = Directory.systemTemp.createTempSync('docspecs_embedded_');
    _root = p.join(scratch.path, 'embedded');
    _copyFixtures(
      Directory(p.join(Directory.current.path, 'test', 'fixtures', 'embedded')),
      _root,
    );
  });
  tearDownAll(() => scratch.deleteSync(recursive: true));

  group('passing documents', () {
    for (final name in [
      'valid_list',
      'valid_map',
      'valid_value',
      'valid_todo',
    ]) {
      test('$name has no embedded finding', () {
        expect(_findings(name), isEmpty);
        final doc = DocSpecs.scanDocumentSync(
          filePath: p.join(_root, 'docs', '$name.docspecs.md'),
        );
        expect(doc.isValid, isTrue, reason: '${doc.validationErrors}');
        expect(doc.validationWarnings, isEmpty);
      });
    }

    test('a review mark inside a text value is part of the string', () {
      // valid_list's summary holds `{++expiry++}`; the schema sees a string.
      expect(_findings('valid_list'), isEmpty);
    });

    test('plain format: yaml without content: keeps the code block check', () {
      // The block does not parse, but nothing parses it: no content: block.
      expect(_findings('plain_yaml'), isEmpty);
    });

    test('every finding has the embedded category and a code', () {
      final all = [
        for (final name in [
          'missing_none',
          'parse_error',
          'schema_error',
          'duplicate_key',
          'schema_not_found',
          'comments',
        ])
          ..._findings(name),
      ];
      expect(all, isNotEmpty);
      for (final finding in all) {
        expect(finding.category, ValidationErrorCategory.embedded);
        expect(finding.code, isNotNull);
      }
    });
  });

  group('embeddedMissing', () {
    test('fails without a fenced yaml block', () {
      final f = _findings('missing_none');
      expect(_codes(f), [EmbeddedYamlCodes.missing]);
      expect(f.single.message, contains('no fenced yaml block'));
      expect(f.single.lineNumber, 4);
    });

    test('fails with two blocks', () {
      final f = _findings('missing_two');
      expect(_codes(f), [EmbeddedYamlCodes.missing]);
      expect(f.single.message, contains('2 fenced yaml blocks'));
    });

    test('fails with text beside the block', () {
      final f = _findings('missing_beside');
      expect(_codes(f), [EmbeddedYamlCodes.missing]);
      expect(f.single.message, contains('text beside'));
    });

    test('passes with the block alone', () {
      expect(
        _codes(_findings('valid_map')),
        isNot(contains(EmbeddedYamlCodes.missing)),
      );
    });
  });

  group('embeddedParse', () {
    test('fails on broken YAML, the line mapped into the document', () {
      final f = _findings('parse_error');
      expect(_codes(f), [EmbeddedYamlCodes.parse]);
      // Line 8 of the document holds `retries: [1, 2`.
      expect(f.single.lineNumber, 8);
      final line = File(p.join(_root, 'docs', 'parse_error.docspecs.md'))
          .readAsLinesSync()[7];
      expect(line, 'retries: [1, 2');
    });

    test('fails on a map key that is not a string', () {
      final f = _findings('parse_key');
      expect(_codes(f), [EmbeddedYamlCodes.parse]);
      expect(f.single.message, contains('not a string'));
      expect(f.single.lineNumber, 8);
    });

    test('passes on YAML that parses', () {
      expect(
        _codes(_findings('valid_map')),
        isNot(contains(EmbeddedYamlCodes.parse)),
      );
    });
  });

  group('embeddedSchema', () {
    test('fails per schema error with the JSON path and the node line', () {
      final f = _findings('schema_error');
      expect(_codes(f), [EmbeddedYamlCodes.schema, EmbeddedYamlCodes.schema]);
      expect(f[0].message, startsWith(r'$[1]: '));
      expect(f[0].message, contains('provider'));
      expect(f[0].lineNumber, 9);
      expect(f[1].message, startsWith(r'$[1].versions[1]: '));
      expect(f[1].lineNumber, 11);
    });

    test(r'a 2020-12 schema whose $ref names a draft-07 schema reads it as draft-07', () {
      // pair.schema.json (draft-07) uses the tuple form of `items`, which
      // 2020-12 does not allow: the second item is checked as a string.
      final f = _findings('schema_error');
      expect(
        f.map((e) => e.message),
        contains(startsWith(r'$[1].versions[1]: ')),
      );
      // and the valid pair passes
      expect(_findings('valid_list'), isEmpty);
    });

    test('fails when the top level does not fit shape', () {
      final f = _findings('shape_error');
      expect(f.first.code, EmbeddedYamlCodes.schema);
      expect(f.first.message, startsWith(r'$: the value must be a list'));
      expect(f.first.lineNumber, 7);
    });

    test('a workspace override wins over the bundled copy', () {
      // The same todo YAML passes against the bundled todo schema and fails
      // against override/.tom/schemas/todo/1.0/todo.schema.json.
      expect(_findings('valid_todo'), isEmpty);
      final f = _findings('valid_todo', folder: 'override');
      expect(_codes(f), [EmbeddedYamlCodes.schema]);
      expect(f.single.message, contains('override-marker'));
    });

    test('passes on a value the schema accepts', () {
      expect(_findings('valid_list'), isEmpty);
      expect(_findings('valid_value'), isEmpty);
    });
  });

  group('embeddedDuplicateKey', () {
    test('fails on a repeated key value, naming both lines', () {
      final f = _findings('duplicate_key');
      expect(_codes(f), [EmbeddedYamlCodes.duplicateKey]);
      expect(f.single.message, startsWith('DEPCH#DEP-1: '));
      expect(f.single.message, contains('lines 7 and 9'));
      expect(f.single.lineNumber, 9);
    });

    test('fails on an entry without its item key', () {
      final f = _findings('missing_item_key');
      expect(_codes(f), contains(EmbeddedYamlCodes.duplicateKey));
      final missing = f.firstWhere(
        (e) => e.code == EmbeddedYamlCodes.duplicateKey,
      );
      expect(missing.message, r'$[1]: the entry has no id');
      expect(missing.lineNumber, 9);
    });

    test('passes when every entry holds a distinct key', () {
      expect(
        _codes(_findings('valid_list')),
        isNot(contains(EmbeddedYamlCodes.duplicateKey)),
      );
    });
  });

  group('embeddedSchemaNotFound', () {
    test(r'fails on an unknown $id and still validates the rest', () {
      final f = _findings('schema_not_found');
      final notFound = f.where(
        (e) => e.code == EmbeddedYamlCodes.schemaNotFound,
      );
      expect(notFound, hasLength(1));
      expect(notFound.single.sectionId, 'UNK');
      expect(
        notFound.single.message,
        contains('$_testIds/missing/1.0/missing.schema.json'),
      );
      // The SET section of the same document is still checked.
      expect(f.where((e) => e.sectionId == 'SET').map((e) => e.code), [
        EmbeddedYamlCodes.schema,
      ]);
    });

    test(r'passes when the $id is bundled', () {
      expect(
        _codes(_findings('valid_todo')),
        isNot(contains(EmbeddedYamlCodes.schemaNotFound)),
      );
    });
  });

  group('embeddedComments', () {
    test('warns on a YAML comment, the document still valid', () {
      final f = _findings('comments');
      expect(_codes(f), [EmbeddedYamlCodes.comments]);
      expect(f.single.isWarning, isTrue);
      expect(f.single.lineNumber, 7);
      final doc = DocSpecs.scanDocumentSync(
        filePath: p.join(_root, 'docs', 'comments.docspecs.md'),
      );
      expect(doc.isValid, isTrue);
      expect(doc.validationWarnings.single, contains('warning: '));
    });

    test('passes on a # inside a quoted string or a block scalar', () {
      expect(_findings('no_comments'), isEmpty);
    });
  });

  group('the content: block', () {
    Map<String, dynamic> type(
      Map<String, dynamic> content, {
      String? format = 'yaml',
    }) => {'prefix': 'DEPCH', 'format': ?format, 'content': content};

    test('round-trips through SectionTypeDef.toYaml', () {
      for (final content in <Map<String, dynamic>>[
        {
          'media-type': 'application/vnd.tom.tomspecs.dependency-changes+yaml',
          'schema':
              '$_testIds/dependency-change/1.0/dependency-change.schema.json',
          'shape': 'list',
          'item-key': 'id',
        },
        {
          'media-type': 'application/x-test+yaml',
          'schema': 'schemas/x.schema.json',
        },
        {
          'media-type': 'application/x-test+yaml',
          'schema': 'schemas/x.schema.json',
          'shape': 'value',
        },
      ]) {
        final yaml = type(content);
        final def = SectionTypeDef.fromYaml('deps', yaml);
        expect(def.content, isNotNull);
        expect(def.toYaml(), yaml);
        expect(SectionTypeDef.fromYaml('deps', def.toYaml()).toYaml(), yaml);
      }
    });

    test('reads every key', () {
      final def = SectionTypeDef.fromYaml(
        'deps',
        type({
          'media-type': 'application/x+yaml',
          'schema': _todoId,
          'shape': 'list',
          'item-key': 'id',
        }),
      ).content!;
      expect(def.mediaType, 'application/x+yaml');
      expect(def.schema, _todoId);
      expect(def.schemaIsId, isTrue);
      expect(def.shape, EmbeddedShape.list);
      expect(def.itemKey, 'id');
      expect(EmbeddedContentDef.entryAddress('DEPCH', 'DEP-3'), 'DEPCH#DEP-3');
    });

    const ok = {'media-type': 'application/x+yaml', 'schema': 'x.schema.json'};
    for (final (label, yaml, fragment)
        in <(String, Map<String, dynamic>, String)>[
          (
            'content: without format',
            type(ok, format: null),
            "allowed only with 'format: yaml'",
          ),
          (
            'content: with another format',
            type(ok, format: 'sql'),
            "allowed only with 'format: yaml'",
          ),
          (
            'an item-key without shape: list',
            type({...ok, 'item-key': 'id'}),
            "only with 'shape: list'",
          ),
          (
            'an item-key with shape: map',
            type({...ok, 'shape': 'map', 'item-key': 'id'}),
            "only with 'shape: list'",
          ),
          (
            'an unknown key',
            type({...ok, 'schemas': 'x'}),
            "unknown key 'schemas'",
          ),
          (
            'a missing media-type',
            type({'schema': 'x.schema.json'}),
            "'media-type' is required",
          ),
          (
            'a missing schema',
            type({'media-type': 'application/x+yaml'}),
            "'schema' is required",
          ),
          (
            'a shape outside list, map, value',
            type({...ok, 'shape': 'table'}),
            'not one of list, map, value',
          ),
        ]) {
      test('a schema-file error: $label', () {
        expect(
          () => SectionTypeDef.fromYaml('deps', yaml),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains(fragment),
            ),
          ),
        );
      });
    }

    test('the schema loader reports a schema-file error', () {
      final file = p.join(
        _root,
        'bad-schemas',
        'content-without-yaml.1.0.docspecs-schema.yaml',
      );
      expect(
        () => SchemaLoader.loadSync(file),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains("allowed only with 'format: yaml'"),
          ),
        ),
      );
    });
  });

  group('JsonSchemaRegistry', () {
    test(r'a path is read relative to the DocSpecs schema file', () {
      final registry = JsonSchemaRegistry(schemaFilePath: _schemaFile);
      final found = registry.resolve(_fromSchemaFile('count.schema.json'));
      expect(found, isNotNull);
      expect(found!.source, p.join(_root, 'schemas', 'count.schema.json'));
    });

    test(r'a $id is found in the bundled copies', () {
      final found = JsonSchemaRegistry().lookupId(_todoId);
      expect(found, isNotNull);
      expect(found!.source, 'bundled');
      expect(JsonSchemaRegistry.bundledIds, contains(_todoId));
    });

    test(r'the workspace override is searched from the document up', () {
      final registry = JsonSchemaRegistry(
        documentPath: p.join(_root, 'override', 'valid_todo.docspecs.md'),
      );
      final found = registry.lookupId(_todoId)!;
      expect(
        found.source,
        p.join(
          _root,
          'override',
          '.tom',
          'schemas',
          'todo',
          '1.0',
          'todo.schema.json',
        ),
      );
      expect(
        registry.overrideFolders().first,
        p.join(_root, 'override', '.tom', 'schemas'),
      );
    });

    test(r'an unknown $id is not found, without any network access', () {
      expect(
        JsonSchemaRegistry().lookupId(
          '$_testIds/missing/1.0/missing.schema.json',
        ),
        isNull,
      );
      expect(
        JsonSchemaRegistry().resolve('does/not/exist.schema.json'),
        isNull,
      );
    });

    test(r'register adds a schema by its $id, before the bundled copies', () {
      const id = '$_testIds/registered/1.0/registered.schema.json';
      JsonSchemaRegistry.register({r'$id': id, 'type': 'string'});
      addTearDown(() => JsonSchemaRegistry.unregister(id));
      final found = JsonSchemaRegistry().lookupId(id)!;
      expect(found.source, 'registered');
      expect(found.schema['type'], 'string');
      expect(
        () => JsonSchemaRegistry.register({'type': 'string'}),
        throwsArgumentError,
      );
    });

    test(r'the override path is the $id'
        's last three segments', () {
      expect(
        JsonSchemaRegistry.overrideRelativePath(_todoId),
        'todo/1.0/todo.schema.json',
      );
      expect(
        JsonSchemaRegistry.overrideRelativePath('https://x.org/a.json'),
        isNull,
      );
    });

    test(r'$ref resources are collected transitively', () {
      final registry = JsonSchemaRegistry(
        documentPath: p.join(_root, 'docs', 'valid_list.docspecs.md'),
        schemaFilePath: _schemaFile,
      );
      final root = registry.resolve(
        _fromSchemaFile('dependency-change.schema.json'),
      )!;
      final resources = registry.resourcesFor(root.schema, root.uri);
      expect(resources.keys.map((u) => '$u'), [
        '$_testIds/pair/1.0/pair.schema.json',
      ]);
    });
  });

  group('helpers', () {
    test('jsonPath formats a JSON Pointer', () {
      final value = [
        {'provider': 'x', 'a key': 1},
      ];
      expect(EmbeddedYamlChecker.jsonPath('', value), r'$');
      expect(
        EmbeddedYamlChecker.jsonPath('/0/provider', value),
        r'$[0].provider',
      );
      expect(EmbeddedYamlChecker.jsonPath('/0/a key', value), r"$[0]['a key']");
    });
  });

  group('docspecs validate', () {
    Future<ProcessResult> validate(String name) => Process.run('dart', [
      'run',
      'bin/docspecs.dart',
      'validate',
      p.join(_root, 'docs', '$name.docspecs.md'),
    ]);

    test('exits 1 on an embedded finding', () async {
      final result = await validate('shape_error');
      expect(result.exitCode, 1, reason: '${result.stdout}${result.stderr}');
      expect(result.stdout, contains('the value must be a list'));
    });

    test('exits 0 on a warning only, and prints it', () async {
      final result = await validate('comments');
      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
      expect(result.stdout, contains('warning: the YAML block holds comments'));
    });
  }, timeout: const Timeout(Duration(minutes: 3)));
}
