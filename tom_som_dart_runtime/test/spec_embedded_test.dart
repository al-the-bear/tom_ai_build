// Embedded sections (SOM §11.3 rule 7): the bundled schemas against their
// published files, the content definition read from the model, the editor's
// routing through setEmbedded, and the instance tier's warning. The full
// behaviour is pinned by tom_som_conformance/corpus/embedded_cases.json
// (conformance_test.dart).
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'embedded_case_runner.dart'
    show depchId, embeddedMeta, embeddedSchemaFiles;

/// The published schemas: the tom_binaries clone beside tom_ai in the agent
/// container. Absent from the pub.dev archive and from a checkout without
/// it.
final _published = Directory(
  '${Directory.current.path}/../../../tom_binaries/schemas',
);

/// The corpus's schema files, written from the case runner's generator into a
/// folder of their own, so the tests run from the pub.dev archive too (the
/// corpus is not published).
late final Directory _corpusSchemas;

void main() {
  setUpAll(() {
    _corpusSchemas = Directory.systemTemp.createTempSync('spec_embedded_');
    for (final MapEntry(:key, :value) in embeddedSchemaFiles().entries) {
      File('${_corpusSchemas.path}/$key')
        ..createSync(recursive: true)
        ..writeAsStringSync(value);
    }
  });
  tearDownAll(() => _corpusSchemas.deleteSync(recursive: true));

  group('the bundled schemas', () {
    test('cover the dependency changes and the todo schemas', () {
      expect(SpecSchemaResolver.bundledIds, contains(depchId));
      expect(SpecSchemaResolver.bundledIds, hasLength(12));
    });

    test(
      'are byte-equal to the published files',
      () {
        for (final MapEntry(key: id, value: text)
            in specBundledJsonSchemas.entries) {
          final relative = SpecSchemaResolver.overrideRelativePath(id)!;
          final file = File('${_published.path}/$relative');
          expect(file.existsSync(), isTrue, reason: '${file.path} is missing');
          expect(
            utf8.encode(text),
            file.readAsBytesSync(),
            reason:
                '$relative differs from its bundled copy: run '
                'tom_som_conformance/tool/bundle_embedded_schemas.dart',
          );
        }
      },
      skip: _published.existsSync()
          ? false
          : 'the tom_binaries checkout (../../../tom_binaries/schemas) is not '
                'reachable — the published files are compared only beside it',
    );
  });

  group('the todo id pattern', () {
    // todo 1.4 writes the id pattern of todo 1.0–1.3 without its lookahead,
    // so regex engines without lookaround (Go, Rust, C) check it natively;
    // the two must accept exactly the same ids (tom_specs 14_rcy2a).
    Set<String> patterns(String version) {
      final schema =
          jsonDecode(
                specBundledJsonSchemas['https://raw.githubusercontent.com/'
                    'al-the-bear/tom_binaries/main/schemas/todo/$version/'
                    'todo.schema.json']!,
              )
              as Map<String, dynamic>;
      final found = <String>{};
      void walk(Object? node) {
        if (node is Map) {
          final p = node['pattern'];
          if (p is String) found.add(p);
          node.values.forEach(walk);
        } else if (node is List) {
          node.forEach(walk);
        }
      }

      walk(schema);
      return found;
    }

    // The one pattern 1.4 rewrote: the patterns of 1.3 and 1.4 differ in
    // exactly it.
    final before = patterns('1.3');
    final after = patterns('1.4');

    test('1.4 has no lookahead and accepts exactly the ids 1.3 accepts', () {
      final removed = before.difference(after);
      final added = after.difference(before);
      expect(removed, hasLength(1));
      expect(added, hasLength(1));
      expect(removed.single, contains('(?='));
      expect(after.where(RegExp(r'\(\?[=!<]').hasMatch), isEmpty);
      final old = RegExp(removed.single);
      final now = RegExp(added.single);
      const alphabet = ['a', '9', '_', '-', 'ä', 'Ä', 'Z', ' ', '.'];
      var checked = 0;
      void check(String s) {
        checked++;
        expect(now.hasMatch(s), old.hasMatch(s), reason: 'id "$s"');
      }

      var layer = [''];
      for (var length = 0; length <= 5; length++) {
        layer.forEach(check);
        layer = [
          for (final s in layer)
            for (final c in alphabet) '$s$c',
        ];
      }
      for (final id in [
        'todo1_abc',
        '14_rcy2a_baaj-todo-schema-without-lookahead',
        'x',
        '123',
        '1a',
        '_a',
        'A1',
        'a_äñößü',
      ]) {
        check(id);
      }
      expect(checked, greaterThan(60000));
    });
  });

  group('the content definition', () {
    final model = SpecModel.fromJson(
      jsonDecode(jsonEncode(embeddedMeta())) as Map<String, dynamic>,
    );

    test('is read from the @ContentType arguments', () {
      final def = specEmbeddedContentAt(model, 'EMB/deps/content')!;
      expect(def.schema, depchId);
      expect(def.shape, 'list');
      expect(def.itemKey, 'id');
      expect(specEmbeddedContentAt(model, 'EMB/NTS'), isNull);
      final node = buildSomMetaTree(
        model,
      ).byPath('EMB/deps/content')?.contentType;
      expect(SpecEmbeddedContent.ofMeta(node)?.schema, depchId);
    });

    test('an older meta without the embedded fields still loads', () {
      final older = SpecModel.fromJson({
        'metaSchemaVersion': 1,
        'modelVersion': 1,
        'roots': [
          {'type': 'R', 'title': 'R', 'sectionId': 'R'},
        ],
        'classes': {
          'R': {
            'name': 'R',
            'sectionId': 'R',
            'fields': [
              {
                'name': 'body',
                'kind': 'content',
                'sectionId': 'BDY',
                'contentType': 'Embedded',
                'annotations': [
                  {
                    'name': 'ContentType',
                    'arguments': {'type': 'Embedded', 'description': 'x'},
                  },
                ],
              },
            ],
          },
        },
      });
      final def = specEmbeddedContentAt(older, 'R/BDY')!;
      expect(def.schema, isNull);
      expect(def.shape, 'value');
      final meta = buildSomMetaTree(older).byPath('R/BDY')!.contentType!;
      expect(meta.isEmbedded, isTrue);
      expect(meta.schema, isNull);
      final doc = SpecDocument()..setContent('R/BDY', 'a: 1');
      expect(
        validateDocument(older, doc).single.code.name,
        'embeddedSchemaNotFound',
      );
    });
  });

  group('writers', () {
    final model = SpecModel.fromJson(
      jsonDecode(jsonEncode(embeddedMeta())) as Map<String, dynamic>,
    );
    final resolver = SpecSchemaResolver(bundled: specBundledJsonSchemas);

    test('SpecEditor.setValue goes through setEmbedded', () {
      final doc = SpecDocument();
      final editor = SpecEditor.forModel(doc, model, schemas: resolver);
      editor.setValue(
        'EMB/deps/content',
        '- {id: DEP-1, title: t, description: d, status: not-started, '
            'item_types: [dependency-change], spec: {provider: PRV-PROV-1, '
            'form: fork, interface: X, neededBy: {byContract: phase2}}}',
      );
      expect(
        doc.content('EMB/deps/content'),
        startsWith('- id: DEP-1\n  title: t\n'),
      );
      expect(
        () => editor.setValue('EMB/deps/content', [
          {'id': 'DEP-1'},
        ]),
        throwsA(
          isA<SpecEmbeddedException>().having(
            (e) => e.code,
            'code',
            SpecValidationCode.embeddedSchema,
          ),
        ),
      );
      expect(
        () => editor.setValue('EMB/deps/content', '- [unclosed'),
        throwsA(isA<SpecEmbeddedException>()),
      );
      editor.setValue('EMB/deps/content', null);
      expect(doc.content('EMB/deps/content'), isNull);
    });

    test('a comment is a warning; the document stays valid', () {
      final doc = SpecDocument()..setContent('EMB/count/content', '3 # three');
      final found = validateDocument(
        model,
        doc,
        schemas: SpecSchemaResolver(
          overrideDirs: const [],
          baseDir: _corpusSchemas.path,
        ),
      ).where((e) => e.code == SpecValidationCode.embeddedComments);
      expect(found, hasLength(1));
      expect(found.single.isWarning, isTrue);
      expect(found.single.line, 1);
    });
  });

  // Every writer of an embedded value goes through the canonical writing
  // (SOM §11.3 rule 7).
  group('a bound document', () {
    final model = SpecModel.fromJson(
      jsonDecode(jsonEncode(embeddedMeta())) as Map<String, dynamic>,
    );
    const deps = 'EMB/deps/content';
    const settings = 'EMB/settings/content';
    const messy =
        '- {id: DEP-1, title: t, description: d, status: not-started, '
        'item_types: [dependency-change], spec: {provider: PRV-PROV-1, '
        'form: fork, interface: X, neededBy: {byContract: phase2}}}';

    SpecDocument bound() =>
        SpecDocument()
          ..embeddedBinding = SpecEmbeddedBinding(
            model,
            schemas: SpecSchemaResolver(
              overrideDirs: ['${_corpusSchemas.path}/embedded_schemas'],
            ),
          );

    test('setContent writes canonically or refuses, nothing written', () {
      final doc = bound()..setContent(deps, messy);
      expect(doc.content(deps), startsWith('- id: DEP-1\n  title: t\n'));
      final before = doc.content(deps);
      expect(
        () => doc.setContent(deps, '- id: DEP-1'),
        throwsA(
          isA<SpecEmbeddedException>().having(
            (e) => e.code,
            'code',
            SpecValidationCode.embeddedSchema,
          ),
        ),
      );
      expect(
        () => doc.setContent(deps, '- [unclosed'),
        throwsA(
          isA<SpecEmbeddedException>().having(
            (e) => e.code,
            'code',
            SpecValidationCode.embeddedParse,
          ),
        ),
      );
      expect(doc.content(deps), before);
      doc.setContent(deps, '');
      expect(doc.content(deps), isNull);
      // A text value elsewhere is stored as given.
      doc.setContent('EMB/NTS', 'free: text [');
      expect(doc.content('EMB/NTS'), 'free: text [');
    });

    test('a typed facade setter goes through it', () {
      final doc = bound();
      final node = _DepsFacade(doc, 'EMB/deps')..content = messy;
      expect(doc.content(deps), startsWith('- id: DEP-1\n'));
      expect(
        () => node.content = '- id: DEP-1',
        throwsA(isA<SpecEmbeddedException>()),
      );
    });

    test('SpecDocument.fromYaml binds a tree with an embedded member', () {
      final tree = buildSomMetaTree(model);
      final doc = SpecDocument.fromYaml(
        'version: 2\ndocument:\n  EMB EmbeddedDemo:\n    CNT count:\n'
        '      content: 3\n',
        tree,
      );
      expect(doc.embeddedBinding, isNotNull);
      expect(
        () => doc.setContent(deps, '- [x'),
        throwsA(isA<SpecEmbeddedException>()),
      );
      doc.setContent(deps, messy);
      expect(doc.content(deps), startsWith('- id: DEP-1\n'));
    });

    test('a review mark outside a text value is refused', () {
      final doc = bound();
      expect(
        () => doc.setContent(settings, 'mode: safe\n{++retries: 3++}'),
        throwsA(isA<SpecEmbeddedException>()),
      );
      doc.setContent(settings, 'mode: safe\nnote: an {++expiry++} hook');
      expect(doc.content(settings), 'mode: safe\nnote: an {++expiry++} hook');
    });

    group('review decisions', () {
      // The decided text of `settings` fails its schema when the change is
      // accepted (`slow` is no mode) and passes when it is rejected; as
      // stored (a mark opening a value) it is no YAML text at all.
      SpecDocument marked() {
        final doc = SpecDocument()
          ..setContent(settings, 'mode: {~~safe~>slow~~}\nretries: 3')
          ..setContent('EMB/NTS', 'An {++added++} word.');
        return doc..embeddedBinding = bound().embeddedBinding;
      }

      test('accepting all refuses the embedded value alone', () {
        final doc = marked();
        final report = SpecReviewAnnotations(doc).acceptAllMarks();
        expect(doc.content(settings), 'mode: {~~safe~>slow~~}\nretries: 3');
        expect(doc.content('EMB/NTS'), 'An added word.');
        expect(report.refused.single.path, settings);
        expect(report.refused.single.code, 'embeddedSchema');
        expect(report.applied.map((a) => a.path), ['EMB/NTS']);
        expect(report.toJson()['refused'], isA<List>());
      });

      test('rejecting all writes the embedded value canonically', () {
        final doc = marked();
        final report = SpecReviewAnnotations(doc).rejectAllMarks();
        expect([for (final r in report.refused) r.message], isEmpty);
        expect(report.toJson().containsKey('refused'), isFalse);
        expect(doc.content(settings), 'mode: safe\nretries: 3');
      });

      test('deciding one mark refuses with the embedded error', () {
        final doc = marked();
        final review = SpecReviewAnnotations(doc);
        final id = review.listMarks().firstWhere((m) => m.path == settings).id;
        final report = review.decideMarks({
          id: SpecMarkDecision.accept,
        }, revision: review.revision());
        expect(report.refused.single.code, 'embeddedSchema');
        expect(doc.content(settings), 'mode: {~~safe~>slow~~}\nretries: 3');
        expect(
          () => review.applyMark(path: settings, index: 0),
          throwsA(isA<SpecEmbeddedException>()),
        );
        expect(doc.content(settings), 'mode: {~~safe~>slow~~}\nretries: 3');
      });

      test('removing all annotations refuses the embedded value alone', () {
        final doc = marked();
        final report = SpecReviewAnnotations(doc).removeAllAnnotations();
        expect(report.refused.single.path, settings);
        expect(doc.content(settings), 'mode: {~~safe~>slow~~}\nretries: 3');
        expect(doc.content('EMB/NTS'), 'An added word.');
      });
    });
  });

  group('the writers that carry values over', () {
    final model = SpecModel.fromJson(
      jsonDecode(jsonEncode(embeddedMeta())) as Map<String, dynamic>,
    );

    test('embeddedCanonicalText canonicalizes what reads, keeps the rest', () {
      expect(
        embeddedCanonicalText(model, 'EMB/settings/content', '{b: 1, a: 2}'),
        'b: 1\na: 2',
      );
      expect(
        embeddedCanonicalText(model, 'EMB/settings/content', 'a: [1'),
        isNull,
      );
      expect(embeddedCanonicalText(model, 'EMB/NTS', '{a: 1}'), isNull);
    });

    test('assembly carries an embedded value over byte for byte', () {
      final a = SpecDocument()..setContent('EMB/deps/content', '- {id: X}');
      final b = SpecDocument()..setContent('EMB/NTS', 'notes');
      final assembled = assembleSpecDocuments({'a': a, 'b': b}).document!;
      expect(assembled.content('EMB/deps/content'), '- {id: X}');
    });

    // backfill and prefill copy the values of the @SyncedWith / @DetailedIn
    // pairs, deriveFields the places of the link annotations: none of them
    // reaches an embedded member of the model.
    final realMeta = File(
      '${Directory.current.path}/../tom_som_dart_v0/meta/spec_model.meta.json',
    );
    test(
      'no pair or link place of the model reaches an embedded member',
      () {
        final real = SpecModel.fromJson(
          jsonDecode(realMeta.readAsStringSync()) as Map<String, dynamic>,
        );
        expect(_embeddedFieldCount(real), greaterThan(0));
        expect(_linkedReachingEmbedded(real), isEmpty);
      },
      skip: realMeta.existsSync()
          ? false
          : 'the tom_som_dart_v0 meta is not reachable',
    );
  });
}

/// A generated typed facade's content setter, as tom_som_dart_v0 writes it.
class _DepsFacade extends SomNode {
  _DepsFacade(super.doc, super.path);

  set content(String value) => doc.setContent('$path/content', value);
}

const _linkAnnotations = {
  'SyncedWith',
  'DetailedIn',
  'SameAs',
  'DerivedFrom',
  'SummaryOf',
  'ExtractsLinks',
  'InverseOf',
};

int _embeddedFieldCount(SpecModel model) => [
  for (final c in model.classes.values)
    for (final f in c.fields)
      if (SpecEmbeddedContent.ofField(f) != null) f,
].length;

/// The classes and fields carrying a link annotation from which an embedded
/// member is reachable, and the list fields whose element is embedded.
List<String> _linkedReachingEmbedded(SpecModel model) {
  final memo = <String, bool>{};
  bool reaches(String? className) {
    if (className == null) return false;
    if (memo.containsKey(className)) return memo[className]!;
    memo[className] = false;
    final cls = model.classNamed(className);
    var found = false;
    for (final f in cls?.fields ?? const <SpecField>[]) {
      if (SpecEmbeddedContent.ofField(f) != null ||
          reaches(f.type) ||
          (f.elementIsComplex && reaches(f.elementType))) {
        found = true;
      }
    }
    return memo[className] = found;
  }

  bool linked(AnnotatedSpecNode n) =>
      n.annotations.any((a) => _linkAnnotations.contains(a.name));
  return [
    for (final c in model.classes.values) ...[
      if (linked(c) && reaches(c.name)) c.name,
      for (final f in c.fields)
        if ((linked(f) &&
                (SpecEmbeddedContent.ofField(f) != null ||
                    reaches(f.type) ||
                    reaches(f.elementType))) ||
            (f.kind == SpecFieldKind.list &&
                f.annotation('ContentType')?.argument('type') == 'Embedded'))
          '${c.name}.${f.name}',
    ],
  ];
}
