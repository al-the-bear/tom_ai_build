// The JSON Schemas TomSpecs owns and bundles in the `tomspecs` binary: the
// generated table is the model's `schemas/` folder, and the dependency-change
// schema accepts the dependency changes of a `PRM` and refuses what is no
// dependency change (tom_specs_model_rules.md, the release document).
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:schema_engine/schema_engine.dart' as se;
import 'package:test/test.dart';
import 'package:tom_doc_specs/tom_doc_specs.dart' show JsonSchemaRegistry;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show
        DocSpecsSchema,
        kChangeReportDocSpec,
        kChangeReportPlanningDocSpec,
        kChangeReportSchemaId;
import 'package:tom_specs_clitool/src/bundled_schemas.dart';

const _dependencyChangeId =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/'
    'dependency-change/1.0/dependency-change.schema.json';

/// One dependency change of [form], `DEP-<n>`, with [extra] keys over it.
Map<String, Object?> _entry(
  int n,
  String form, [
  Map<String, Object?> extra = const {},
]) => {
  'id': 'DEP-$n',
  'item_types': ['dependency-change'],
  'title': 'Change $n',
  'description': 'What the provider changes. DONE WHEN it is released.',
  'status': 'not-started',
  'spec': {
    'provider': 'PRV-PROV-1',
    'form': form,
    'interface': 'IIS/externalInterfaces/EIE-INTE-LST-4',
    'neededBy': {
      'changeItems': ['CHI-ITEM-1'],
      'stages': ['STAGE-STAG-2'],
      'byContract': 'phase4',
      'byImplementation': 'phase7',
    },
  },
  ...extra,
};

void main() {
  test('the generated table is the model\'s and this package\'s schemas '
      'folders', () {
    final sources = [
      Directory(p.join('..', 'tom_specs_model', 'schemas')),
      Directory('schemas'),
    ];
    const target = 'lib/src/bundled_schemas.g.dart';
    expect(
      File(target).readAsStringSync(),
      generateBundledSchemas(sources, target: target),
      reason:
          'run dart run tool/bundle_schemas.dart ../tom_specs_model/schemas '
          'schemas',
    );
    expect(tomSpecsBundledSchemas.keys, contains(_dependencyChangeId));
    expect(tomSpecsBundledSchemas.keys, contains(kChangeReportSchemaId));
    expect(tomSpecsBundledDocSpecsSchemas.keys, contains('change-report/1.0'));
    expect(tomSpecsBundledDocSpecsSchemas.keys, contains('change-report/1.2'));
  });

  test('the change-report schema is the runtime\'s id and the DocSpecs '
      'schema of a report with planning writes names it; 1.0 names 1.0', () {
    String named(String docSpec) {
      final docspecs = DocSpecsSchema.fromYamlText(
        tomSpecsBundledDocSpecsSchemas[docSpec]!,
      );
      expect(docspecs.warnings, isEmpty, reason: docSpec);
      return docspecs.sectionTypesByName['changes']!.content!.schema!;
    }

    expect(named(kChangeReportPlanningDocSpec), kChangeReportSchemaId);
    final v10 = named(kChangeReportDocSpec);
    expect(v10, kChangeReportSchemaId.replaceFirst('/1.1/', '/1.0/'));
    for (final id in [kChangeReportSchemaId, v10]) {
      expect(tomSpecsSchemaResolver().lookupId(id)?.source, 'bundled');
    }
  });

  group('the dependency-change schema', () {
    late se.CompiledSchema schema;
    setUpAll(() {
      registerBundledSchemas();
      final registry = JsonSchemaRegistry();
      final resolved = registry.resolve(_dependencyChangeId)!;
      expect(resolved.source, 'registered');
      schema = se.JsonSchema.fromJson(resolved.schema).compile(
        options: se.SchemaOptions(
          resources: registry.resourcesFor(resolved.schema, resolved.uri),
        ),
        baseUri: resolved.uri,
      );
    });

    List<String> errors(Object? value) => [
      for (final e in schema.errors(value)) '${e.instancePath}: ${e.message}',
    ];

    test('accepts one entry per form, with notes and generated todos', () {
      final sample = [
        _entry(1, 'change', {
          'notes': 'Agreed in the sync point before Phase 4.',
          'priority': 'high',
          'due': '2027-03-01',
        }),
        _entry(2, 'candidate'),
        _entry(3, 'negotiation'),
        _entry(4, 'fork'),
        _entry(5, 'product'),
      ];
      (sample.first['spec'] as Map)['changeItems'] = [
        'tom_uam@1.1.0#CHI-ITEM-1',
      ];
      (sample.first['spec'] as Map)['generated'] = [
        {
          'todo': 'tom_core/dep1_algs-tenant-export',
          'flow': 'tracking@tom_uam',
          'flowStatus': 'filed',
          'status': 'not-started',
        },
      ];
      expect(errors(sample), isEmpty);
    });

    test('refuses a form that is none of the five', () {
      expect(errors([_entry(1, 'wish')]), isNotEmpty);
    });

    test('refuses an entry without its id', () {
      expect(errors([_entry(1, 'change')..remove('id')]), isNotEmpty);
    });

    test('refuses a key the todo schema does not know', () {
      expect(
        errors([
          _entry(1, 'change', {'colour': 'red'}),
        ]),
        isNotEmpty,
      );
    });

    test('refuses a todo id and an entry that is no dependency change', () {
      expect(
        errors([
          _entry(1, 'change', {'id': 'dep-1'}),
        ]),
        isNotEmpty,
      );
      expect(
        errors([
          _entry(1, 'change', {
            'item_types': ['todo'],
          }),
        ]),
        isNotEmpty,
      );
    });
  });
}
