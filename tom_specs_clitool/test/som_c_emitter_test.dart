import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_specs_clitool/tom_specs_clitool.dart';

/// The same hand-built spec-model meta-data the other emitter tests pin, reused
/// here so every emitter is exercised against an identical model covering every
/// field kind. `modelVersion` is `0` so the generated `v0` model version is the
/// clean `0.0`.
Map<String, dynamic> _fixtureJson() => {
  'modelVersion': 0,
  'roots': [
    {
      'type': 'SolutionBlueprint',
      'title': 'Project Definition',
      'sectionId': 'PD00',
      'description': 'The structured project overview.',
    },
  ],
  'classes': {
    'SolutionBlueprint': {
      'name': 'SolutionBlueprint',
      'sectionId': 'PD00',
      'doc': 'Root of a project definition document.',
      'fields': [
        {
          'name': 'vision',
          'kind': 'content',
          'sectionId': 'vision',
          'contentType': 'text',
          'doc': 'Why the system exists.',
        },
        {
          'name': 'owner',
          'kind': 'form',
          'sectionId': 'owner',
          'formFields': [
            {'name': 'name', 'label': 'Name', 'type': 'String'},
            {'name': 'role', 'label': 'Role', 'type': 'String'},
          ],
        },
        {
          'name': 'risks',
          'kind': 'list',
          'sectionId': 'risks',
          'elementType': 'Risk',
          'elementIsComplex': true,
          'min': 2,
        },
        {
          'name': 'tags',
          'kind': 'list',
          'sectionId': 'tags',
          'elementType': 'String',
          'elementIsComplex': false,
        },
        {
          'name': 'situation',
          'kind': 'complex',
          'sectionId': 'situation',
          'type': 'CurrentLandscapeAssessment',
        },
      ],
    },
    'Risk': {
      'name': 'Risk',
      'sectionId': 'RISK',
      'fields': [
        {
          'name': 'title',
          'kind': 'content',
          'sectionId': 'title',
          'contentType': 'text',
        },
        {
          'name': 'probability',
          'kind': 'enum',
          'sectionId': 'prob',
          'enumType': 'Probability',
          'enumValues': ['low', 'medium', 'high'],
        },
      ],
    },
    'CurrentLandscapeAssessment': {
      'name': 'CurrentLandscapeAssessment',
      'sectionId': 'CS00',
      'fields': [
        {
          'name': 'summary',
          'kind': 'content',
          'sectionId': 'summary',
          'contentType': 'text',
        },
      ],
    },
  },
};

SpecModel _fixtureModel() => SpecModel.fromJson(_fixtureJson());

/// [_fixtureJson] plus a **second** document root, so an assertion about the
/// generated root registry (SOM §8) proves it carries one entry *per root*
/// rather than a single hard-wired one.
Map<String, dynamic> _twoRootJson() {
  final json = _fixtureJson();
  (json['roots'] as List).add({
    'type': 'Aux',
    'title': 'Aux',
    'sectionId': 'AX00',
  });
  (json['classes'] as Map<String, dynamic>)['Aux'] = {
    'name': 'Aux',
    'sectionId': 'AX00',
    'fields': [
      {
        'name': 'note',
        'kind': 'content',
        'sectionId': 'note',
        'contentType': 'text',
      },
    ],
  };
  return json;
}

/// A spec-model whose field name snake-cases onto a **C keyword** (`type`) — the
/// C-specific hazard the emitter guards against by appending a trailing
/// underscore. `match`/`move` are *not* C keywords (unlike Rust), so they stay
/// untouched; the path segments are preserved throughout.
Map<String, dynamic> _keywordJson() => {
  'modelVersion': 0,
  'roots': [
    {'type': 'Root', 'title': 'Root', 'sectionId': 'ROOT'},
  ],
  'classes': {
    'Root': {
      'name': 'Root',
      'sectionId': 'ROOT',
      'fields': [
        {
          'name': 'type',
          'kind': 'content',
          'sectionId': 'typ',
          'contentType': 'text',
        },
        {
          'name': 'int',
          'kind': 'content',
          'sectionId': 'integ',
          'contentType': 'text',
        },
        {
          'name': 'summary',
          'kind': 'content',
          'sectionId': 'sum',
          'contentType': 'text',
        },
      ],
    },
  },
};

/// A spec-model where two distinct field names snake-case to the same accessor
/// (`my_field` and `myField` → `my_field`) — exercising the global function-name
/// de-duplication (C has a single flat function namespace).
Map<String, dynamic> _accessorCollisionJson() => {
  'modelVersion': 0,
  'roots': [
    {'type': 'Root', 'title': 'Root', 'sectionId': 'ROOT'},
  ],
  'classes': {
    'Root': {
      'name': 'Root',
      'sectionId': 'ROOT',
      'fields': [
        {
          'name': 'my_field',
          'kind': 'content',
          'sectionId': 'mf1',
          'contentType': 'text',
        },
        {
          'name': 'myField',
          'kind': 'content',
          'sectionId': 'mf2',
          'contentType': 'text',
        },
      ],
    },
  },
};

/// A spec-model where two distinct (class, form-field) pairs derive the same
/// generated form-struct name, identical to the other emitters' collision case.
Map<String, dynamic> _formCollisionJson() => {
  'modelVersion': 0,
  'roots': [
    {'type': 'Root', 'title': 'Root', 'sectionId': 'ROOT'},
  ],
  'classes': {
    'Root': {
      'name': 'Root',
      'sectionId': 'ROOT',
      'fields': [
        {
          'name': 'a',
          'kind': 'complex',
          'sectionId': 'a',
          'type': 'MigrationRisks',
        },
        {
          'name': 'b',
          'kind': 'complex',
          'sectionId': 'b',
          'type': 'MigrationRisksGovernance',
        },
      ],
    },
    'MigrationRisks': {
      'name': 'MigrationRisks',
      'sectionId': 'MR00',
      'fields': [
        {
          'name': 'governanceContent',
          'kind': 'form',
          'sectionId': 'gc',
          'formFields': [
            {'name': 'model', 'label': 'Model', 'type': 'String'},
          ],
        },
      ],
    },
    'MigrationRisksGovernance': {
      'name': 'MigrationRisksGovernance',
      'sectionId': 'MRG0',
      'fields': [
        {
          'name': 'content',
          'kind': 'form',
          'sectionId': 'c',
          'formFields': [
            {'name': 'escalation', 'label': 'Escalation', 'type': 'String'},
          ],
        },
      ],
    },
  },
};

/// Locates a `gcc` (or `cc`) toolchain on PATH. Returns `null` when none.
String? _cc() {
  for (final cand in ['gcc', 'cc', 'clang']) {
    try {
      final r = Process.runSync(cand, ['--version']);
      if (r.exitCode == 0) return cand;
    } on ProcessException {
      // not on PATH — try the next candidate
    }
  }
  return null;
}

/// The `tom_som_c_runtime` dir, relative to the clitool root the test runs from,
/// or `null` when it cannot be located.
String? _runtimeDir() {
  final candidate = p.normalize(
    p.join(Directory.current.path, '..', 'tom_som_c_runtime'),
  );
  return Directory(p.join(candidate, 'include')).existsSync()
      ? candidate
      : null;
}

/// Compiles the generated [header] + [source] as a `tom_som_c_v0` translation
/// unit against the local runtime headers, asserting the compile succeeds. The
/// facade source now `#include`s the generated metadata module and its load
/// functions reference `<root>_meta_tree()`, so the meta module header (and,
/// when [metaEmitter] is supplied, its source) is emitted alongside the facade
/// so the reference resolves. A no-op (with a skip note) when the toolchain or
/// runtime cannot be located.
void _expectCBuilds(
  String header,
  String source, {
  SomCMetaEmitter? metaEmitter,
}) {
  final cc = _cc();
  if (cc == null) {
    markTestSkipped('no C compiler (gcc/cc/clang) found');
    return;
  }
  final runtimeDir = _runtimeDir();
  if (runtimeDir == null) {
    markTestSkipped('tom_som_c_runtime not found');
    return;
  }
  final dir = Directory.systemTemp.createTempSync('som_c_emit_');
  try {
    File(p.join(dir.path, 'tom_som_c_v0.h')).writeAsStringSync(header);
    File(p.join(dir.path, 'tom_som_c_v0.c')).writeAsStringSync(source);
    // The facade source #includes the meta module header (its load functions
    // thread the per-root tree from it). Always emit the header; emit the meta
    // source too when the caller wants the symbols to link.
    final meta = metaEmitter;
    File(
      p.join(dir.path, 'tom_som_c_v0_meta.h'),
    ).writeAsStringSync(meta?.generateHeader() ?? _metaHeaderFor(source));
    final runtimeInclude = p.join(runtimeDir, 'include');
    final build = Process.runSync(cc, [
      '-std=c11',
      '-Wall',
      '-Wextra',
      '-Werror',
      '-c',
      '-I',
      dir.path,
      '-I',
      runtimeInclude,
      p.join(dir.path, 'tom_som_c_v0.c'),
      '-o',
      p.join(dir.path, 'tom_som_c_v0.o'),
    ]);
    expect(
      build.exitCode,
      0,
      reason: 'C compile failed:\n${build.stdout}\n${build.stderr}',
    );
    if (meta != null) {
      File(
        p.join(dir.path, 'tom_som_c_v0_meta.c'),
      ).writeAsStringSync(meta.generateSource());
      final metaBuild = Process.runSync(cc, [
        '-std=c11',
        '-Wall',
        '-Wextra',
        '-Werror',
        '-c',
        '-I',
        dir.path,
        '-I',
        runtimeInclude,
        p.join(dir.path, 'tom_som_c_v0_meta.c'),
        '-o',
        p.join(dir.path, 'tom_som_c_v0_meta.o'),
      ]);
      expect(
        metaBuild.exitCode,
        0,
        reason:
            'C meta compile failed:\n${metaBuild.stdout}\n${metaBuild.stderr}',
      );
    }
  } finally {
    dir.deleteSync(recursive: true);
  }
}

/// Derives a minimal stand-in meta-module header declaring just the tree
/// accessor(s) the facade [source] references (its load functions call
/// `<root>_meta_tree()`), so a facade-only compile test (no [SomCMetaEmitter]
/// supplied) still resolves the declaration without emitting the whole metadata
/// module.
String _metaHeaderFor(String source) {
  final fns = RegExp(
    r'\b(\w+_meta_tree)\(\)',
  ).allMatches(source).map((m) => m.group(1)!).toSet();
  final b = StringBuffer()
    ..writeln('#ifndef TOM_SOM_C_V0_META_H')
    ..writeln('#define TOM_SOM_C_V0_META_H')
    ..writeln('#include "tom_som_c_runtime.h"');
  for (final fn in fns) {
    b.writeln('const SomMetaTree *$fn(void);');
  }
  b.writeln('#endif /* TOM_SOM_C_V0_META_H */');
  return b.toString();
}

/// A one-root model with an `Embedded` content field whose `@ContentType`
/// carries all four embedded arguments (SOM §11.3), beside a plain one inside
/// a section (the section keeps the generated `meta_cx` helper in use, so the
/// module compiles under `-Werror`).
Map<String, dynamic> _embeddedJson() => {
  'modelVersion': 0,
  'roots': [
    {'type': 'EmbDoc', 'title': 'Emb Doc', 'sectionId': 'EMB'},
  ],
  'classes': {
    'EmbDoc': {
      'name': 'EmbDoc',
      'sectionId': 'EMB',
      'annotations': [
        {'name': 'Document'},
        {
          'name': 'SectionId',
          'arguments': {'id': 'EMB'},
        },
      ],
      'fields': [
        {
          'name': 'stages',
          'kind': 'content',
          'type': 'String',
          'sectionId': 'stages',
          'contentType': 'Embedded',
          'annotations': [
            {
              'name': 'ContentType',
              'arguments': {
                'type': 'Embedded',
                'description': 'The stages.',
                'mediaType': 'application/yaml',
                'schema': 'stages.schema.json',
                'shape': 'list',
                'itemKey': 'id',
              },
            },
          ],
        },
        {
          'name': 'details',
          'kind': 'section',
          'type': 'EmbDetails',
          'sectionId': 'DET',
        },
      ],
    },
    'EmbDetails': {
      'name': 'EmbDetails',
      'sectionId': 'DET',
      'fields': [
        {
          'name': 'notes',
          'kind': 'content',
          'type': 'String',
          'sectionId': 'notes',
          'contentType': 'text',
          'annotations': [
            {
              'name': 'ContentType',
              'arguments': {'type': 'text', 'description': 'Notes.'},
            },
          ],
        },
      ],
    },
  },
};

void main() {
  final goldenDir = p.join(Directory.current.path, 'test', 'golden');
  final headerGolden = p.join(goldenDir, 'som_c_v0_fixture.h.golden');
  final sourceGolden = p.join(goldenDir, 'som_c_v0_fixture.c.golden');

  void maybeWriteGolden(String path, String content) {
    if (Platform.environment['UPDATE_GOLDEN'] == '1') {
      final f = File(path);
      f.parent.createSync(recursive: true);
      f.writeAsStringSync(content);
    }
  }

  group('SomCEmitter', () {
    test('emitted header matches the committed golden file', () {
      final header = SomCEmitter(_fixtureModel()).generateHeader();
      maybeWriteGolden(headerGolden, header);
      final golden = File(headerGolden);
      expect(
        golden.existsSync(),
        isTrue,
        reason: 'run with UPDATE_GOLDEN=1 to create the golden file',
      );
      expect(header, golden.readAsStringSync());
    });

    test('emitted source matches the committed golden file', () {
      final source = SomCEmitter(_fixtureModel()).generateSource();
      maybeWriteGolden(sourceGolden, source);
      final golden = File(sourceGolden);
      expect(
        golden.existsSync(),
        isTrue,
        reason: 'run with UPDATE_GOLDEN=1 to create the golden file',
      );
      expect(source, golden.readAsStringSync());
    });

    test(
      'the generated translation unit compiles clean against the runtime',
      () {
        final emitter = SomCEmitter(_fixtureModel());
        _expectCBuilds(emitter.generateHeader(), emitter.generateSource());
      },
    );

    test('struct typedef declarations are unique', () {
      final header = SomCEmitter(_fixtureModel()).generateHeader();
      final names = RegExp(
        r'^typedef struct \{ SomNode node; \} (\w+);',
        multiLine: true,
      ).allMatches(header).map((m) => m.group(1)!).toList();
      final seen = <String>{};
      final dupes = <String>[];
      for (final n in names) {
        if (!seen.add(n)) dupes.add(n);
      }
      expect(dupes, isEmpty, reason: 'duplicate typedef declarations: $dupes');
    });

    test('every function declaration name is globally unique', () {
      final header = SomCEmitter(_fixtureModel()).generateHeader();
      // Function declarations are the non-typedef, non-#define lines ending `);`.
      final decls = RegExp(
        r'^[A-Za-z_].*\b(\w+)\(.*\);$',
        multiLine: true,
      ).allMatches(header).map((m) => m.group(1)!).toList();
      final seen = <String>{};
      final dupes = <String>[];
      for (final n in decls) {
        if (!seen.add(n)) dupes.add(n);
      }
      expect(dupes, isEmpty, reason: 'duplicate function names: $dupes');
    });

    test(
      'a typed mutation is visible through the generic path and vice-versa',
      () {
        // Mirror the generated facade's path derivation against a live document —
        // the behavioural contract the C facade encodes (pure-Dart variant).
        final doc = SpecDocument();
        final ref = SpecReflection(_fixtureModel());
        final root = ref.model.roots.single;
        final rootSeg = ref.rootSegment(root);

        doc.setContent('$rootSeg/vision', 'A clear vision');
        expect(doc.content('$rootSeg/vision'), 'A clear vision');

        final itemPath = doc.addListItem('$rootSeg/risks');
        doc.setContent('$itemPath/title', 'Schedule slip');
        expect(doc.listItemCount('$rootSeg/risks'), 1);
        expect(
          doc.content('${doc.listItems('$rootSeg/risks').single}/title'),
          'Schedule slip',
        );
      },
    );

    test('the model-version accessor returns the generated v0 version', () {
      final emitter = SomCEmitter(_fixtureModel());
      expect(emitter.modelVersionString, '0.0');
      // The generated header pins the same value as a #define.
      expect(
        emitter.generateHeader(),
        contains('#define SOLUTION_BLUEPRINT_MODEL_VERSION "0.0"'),
      );
    });

    test(
      'the model version comes from the model stamp, not the version label',
      () {
        // A stamped model reports its real major.minor (SOM §4.2) regardless of
        // the project version label — the label only names the output project.
        final stamped = SpecModel.fromJson({
          ..._fixtureJson(),
          'modelVersion': 1,
          'modelVersionLabel': '1.3.0+7.abc1234',
        });
        expect(
          SomCEmitter(stamped, versionLabel: 'v0').modelVersionString,
          '1.3',
        );
        expect(
          SomCEmitter(stamped, versionLabel: 'v9').modelVersionString,
          '1.3',
        );
      },
    );

    test('C-keyword field names gain a trailing underscore, '
        'but path segments are preserved', () {
      final emitter = SomCEmitter(SpecModel.fromJson(_keywordJson()));
      final header = emitter.generateHeader();
      final source = emitter.generateSource();
      // Field `int` → accessor `root_int_` (`int` is a C keyword); path segment
      // `integ` is untouched.
      expect(header, contains('char *root_int_(const Root *self);'));
      expect(
        header,
        contains('void root_set_int_(Root *self, const char *value);'),
      );
      expect(source, contains('"integ"'));
      // `type` is *not* a C keyword (unlike Rust), so it stays untouched.
      expect(header, contains('char *root_type(const Root *self);'));
      expect(source, contains('"typ"'));
      // A plain field is untouched.
      expect(header, contains('char *root_summary(const Root *self);'));
    });

    test('accessors colliding under snake-casing are de-duplicated', () {
      final emitter = SomCEmitter(SpecModel.fromJson(_accessorCollisionJson()));
      final header = emitter.generateHeader();
      final source = emitter.generateSource();
      // `my_field` and `myField` both snake-case to `root_my_field`; the second
      // gets a numeric suffix so the two getters never collide.
      expect(header, contains('char *root_my_field(const Root *self);'));
      expect(header, contains('char *root_my_field_2(const Root *self);'));
      // Both stored segments are preserved verbatim.
      expect(source, contains('"mf1"'));
      expect(source, contains('"mf2"'));
    });

    test('enum tokens are preserved as #define constants', () {
      final header = SomCEmitter(_fixtureModel()).generateHeader();
      // Token stays byte-identical; only the macro identifier is derived.
      expect(header, contains('#define PROBABILITY_LOW "low"'));
      expect(header, contains('#define PROBABILITY_MEDIUM "medium"'));
      expect(header, contains('#define PROBABILITY_HIGH "high"'));
      expect(header, contains('char *parse_probability(const char *token);'));
    });

    test('colliding form-struct names are disambiguated (no duplicates)', () {
      final header = SomCEmitter(
        SpecModel.fromJson(_formCollisionJson()),
      ).generateHeader();
      final decls = RegExp(
        r'typedef struct \{ SomNode node; \} (\w+);',
        multiLine: true,
      ).allMatches(header).map((m) => m.group(1)!).toList();
      final seen = <String>{};
      final dupes = <String>[];
      for (final name in decls) {
        if (!seen.add(name)) dupes.add(name);
      }
      expect(dupes, isEmpty, reason: 'duplicate typedef declarations: $dupes');
      expect(
        header,
        contains(
          'typedef struct { SomNode node; } '
          'MigrationRisksGovernanceContentForm;',
        ),
      );
      expect(
        header,
        contains(
          'typedef struct { SomNode node; } '
          'MigrationRisksGovernanceContentForm_2;',
        ),
      );
    });

    test('a model class becomes its C struct name verbatim, never allocated', () {
      // The rule `_ClassPlan` rests on. Model class names are the model's own
      // map keys, so they are unique and already valid C identifiers: there is
      // nothing to deduplicate and nothing to sanitise, which is why the plan
      // carries one name (`cls.name`) rather than a separately-allocated
      // struct name beside it. `_prepare` seeds the type namespace with them so
      // the *form* structs — which are allocated — are allocated around them.
      final model = SpecModel.fromJson(_fixtureJson());
      final header = SomCEmitter(model).generateHeader();
      final decls = RegExp(
        r'typedef struct \{ SomNode node; \} (\w+);',
        multiLine: true,
      ).allMatches(header).map((m) => m.group(1)!).toSet();

      for (final name in model.classes.keys) {
        expect(
          decls,
          contains(name),
          reason:
              'the struct for $name must carry the model name unchanged — a '
              'consumer includes it by that name',
        );
      }
    });

    test('the meta-tree accessor is derived from the same one name', () {
      // `_treeFnName` snake-cases the plan's name. When the plan carried two
      // fields holding the same value, one of them fed this and the other fed
      // the struct typedef — so a divergence between them would have split the
      // facade from the metadata module it calls into, silently.
      final source = SomCEmitter(_fixtureModel()).generateSource();
      final header = SomCEmitter(_fixtureModel()).generateHeader();
      expect(
        header,
        contains(
          'typedef struct { SomNode node; } '
          'SolutionBlueprint;',
        ),
      );
      expect(source, contains('solution_blueprint_meta_tree()'));
    });

    test('no flat path-constant holder is emitted (SOM §8)', () {
      // Path addressing lives solely in the generated metadata module's
      // populated trees + dot-notation / ID-tree access surfaces. No holder
      // comment and no `<CODE>_PATHS_*` path `#define` may leak into the
      // facade header.
      final header = SomCEmitter(_fixtureModel()).generateHeader();
      expect(
        header,
        isNot(contains('_PATHS_')),
        reason: 'no `<CODE>_PATHS_*` path macro may remain',
      );
      expect(
        header,
        isNot(contains('"PD00/')),
        reason: 'no flat path constants may remain',
      );
    });

    test('the facade threads the metadata module into its load functions '
        '(SOM §8)', () {
      final emitter = SomCEmitter(_fixtureModel());
      final source = emitter.generateSource();
      // The source pulls in the generated metadata module …
      expect(source, contains('#include "tom_som_c_v0_meta.h"'));
      // … and load_yaml/load_file thread the per-root tree accessor from it into
      // the generic runtime decoder (root type SolutionBlueprint → snake
      // `solution_blueprint`).
      expect(
        source,
        contains(
          'spec_document_from_yaml(yaml, '
          'solution_blueprint_meta_tree(), err)',
        ),
      );
      expect(
        source,
        contains(
          'spec_document_from_file(path, '
          'solution_blueprint_meta_tree(), err)',
        ),
      );
      // The facade + meta module compile and link together (the threaded tree
      // accessor is defined by the generated meta module).
      _expectCBuilds(
        emitter.generateHeader(),
        source,
        metaEmitter: SomCMetaEmitter(_fixtureModel()),
      );
    });

    test('documentRoots subsets the generated structs', () {
      final all = SomCEmitter(_fixtureModel()).generateHeader();
      expect(
        all,
        contains(
          'typedef struct { SomNode node; } CurrentLandscapeAssessment;',
        ),
      );

      final justRoot = SomCEmitter(
        _fixtureModel(),
        documentRoots: ['SolutionBlueprint'],
      ).generateHeader();
      expect(
        justRoot,
        contains(
          'typedef struct { SomNode node; } CurrentLandscapeAssessment;',
        ),
      );
    });
    // The nine v0 meta-agreement suites read their root set from this
    // registry instead of hand-listing it, so an emitter that drops it
    // silently un-gates fourteen roots in nine languages at once.
    test('the document-root registry carries one entry per root (SOM §8)', () {
      final all = SomCMetaEmitter(
        SpecModel.fromJson(_twoRootJson()),
      ).generateSource();
      expect(all, contains('out[i].type = "SolutionBlueprint";'));
      expect(all, contains('out[i].segment = "PD00";'));
      expect(all, contains('out[i].nav = solution_blueprint_meta(t).ref;'));
      expect(all, contains('out[i].id = PD00(t).ref;'));
      expect(all, contains('out[i].type = "Aux";'));
      expect(all, contains('out[i].id = AX00(t).ref;'));

      final subset = SomCMetaEmitter(
        SpecModel.fromJson(_twoRootJson()),
        documentRoots: ['SolutionBlueprint'],
      ).generateSource();
      expect(subset, isNot(contains('out[i].type = "Aux";')));
    });

    test('an Embedded content type carries the embedded arguments the '
        'annotation gives (SOM §11.3)', () {
      final model = SpecModel.fromJson(_embeddedJson());
      final source = SomCMetaEmitter(model).generateSource();
      for (final line in const [
        'n->content_type->type = som_strdup("Embedded");',
        'n->content_type->media_type = som_strdup("application/yaml");',
        'n->content_type->schema = som_strdup("stages.schema.json");',
        'n->content_type->shape = som_strdup("list");',
        'n->content_type->item_key = som_strdup("id");',
      ]) {
        expect(source, contains(line));
      }
      // The plain content type sets none of them (calloc leaves them NULL).
      expect('media_type'.allMatches(source).length, 1);
      final emitter = SomCEmitter(model);
      _expectCBuilds(
        emitter.generateHeader(),
        emitter.generateSource(),
        metaEmitter: SomCMetaEmitter(model),
      );
    });
  });
}
