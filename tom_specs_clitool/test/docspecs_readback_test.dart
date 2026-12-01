// tom_doc_specs reads the table-layout rendition of a TomSpecs document as it
// reads the `Field:`-line rendition of the same document.
//
// The DocSpecs specification lets a form be written as `Field:` lines or as
// form tables, a list as item headings or as a `records` body, and child
// sections as headings or as a section table (*Form Types*, *List Bodies*).
// The SOM emitter writes the table forms; tom_doc_specs (from 0.4.0) must read
// them exactly as it reads the older layout. This pins that on the Meridian
// Solution Blueprint: both renditions, validated against the schema
// `DocSpecsSchemaGenerator` generates for `D00SolutionBlueprint`, give the same
// findings once line numbers are left out (the two layouts put the same values
// on different lines).
//
// The fields-layout rendition is a fixture: the Meridian rendition as committed
// at tom_ai/ai_build a6c4f79f (tom_som_dart_v0/documents, model 1.13.0), the
// last one the emitter wrote in that layout. No emitter writes it any more, so
// the table rendition is made from the same document state: the SOM runtime
// parses the fixture (it still reads `Field:` lines) and writes the tables. The
// dependency stays one way: this package depends on both tom_doc_specs and the
// runtime, neither on the other.
//
// The layouts are compared on what both hold: the table rendition is written
// without the parts section automation added after the fixture (the `linked`
// markers and the generated parts, SOM §11.11, §11.12) and with each qualified
// anchor (SOM §11.2) as its section's plain anchor. The published
// tom_doc_specs (0.4.2) predates those three; the workspace's reads them, and
// DRB-4 pins the full rendition once 06a_sau3 publishes it.
//
//   testkit :test --test-args="test/docspecs_readback_test.dart"
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_doc_scanner/tom_doc_scanner.dart' show DocScanner;
import 'package:tom_doc_specs/tom_doc_specs.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart'
    show SpecDocument, SpecDocumentMarkdown;
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart' show somSpecModel;
import 'package:tom_specs_clitool/tom_specs_clitool.dart'
    show DocSpecsSchemaGenerator, ModelReader, createAnalysisDriver;

final String _fieldsFixture = p.join(
  'test',
  'fixtures',
  'docspecs_readback',
  'meridian_order_management.fields.tomspecs.md',
);

/// [md] scanned by tom_doc_specs against [schema], as a file in a temp folder.
SpecDoc _scan(Directory dir, String name, String md, DocSpecSchema schema) {
  final file = File(p.join(dir.path, name))..writeAsStringSync(md);
  return DocScanner.scanDocumentSync(
        filepath: file.path,
        workspaceRoot: dir.path,
        factory: DocSpecsFactory(schema: schema),
      )
      as SpecDoc;
}

/// The findings of [doc], each `<code or category>|<section>|<message>`
/// without its line, sorted.
List<String> _findings(SpecDoc doc, DocSpecSchema schema) {
  final out = [
    for (final e in DocSpecsValidator(schema: schema).validate(doc))
      '${e.code ?? e.category.name}|${e.sectionId}|'
          '${e.message.replaceAll(RegExp(r'\b[Ll]ine \d+'), 'line ?')}',
  ]..sort();
  return out;
}

/// [md] with every qualified anchor (`<a id="A/…/ID"></a>`, SOM §11.2) written
/// as the plain anchor of its section (`<a id="ID"></a>`).
String _plainAnchors(String md) => md.replaceAllMapped(
  RegExp(r'<a id="[^"]*/([^"/]+)"></a>'),
  (m) => '<a id="${m[1]}"></a>',
);

void main() {
  late DocSpecSchema schema;
  late String fieldsMd;
  late String tablesMd;
  late String fullTablesMd;
  late Directory dir;

  setUpAll(() async {
    final modelPath = p.normalize(
      p.join(Directory.current.path, '..', 'tom_specs_model'),
    );
    final reader = ModelReader(createAnalysisDriver(modelPath));
    await reader.analyzePackage(p.join(modelPath, 'lib'));
    schema = DocSpecsSchemaGenerator(
      reader.classes,
    ).generateFor('D00SolutionBlueprint');

    fieldsMd = File(_fieldsFixture).readAsStringSync();
    final imported = SpecDocument.fromMarkdown(fieldsMd, somSpecModel);
    expect(
      imported.rejections,
      isEmpty,
      reason: 'the runtime reads the fields-layout fixture without rejections',
    );
    final root = somSpecModel.roots.firstWhere(
      (r) => r.type == 'D00SolutionBlueprint',
    );
    tablesMd = _plainAnchors(
      SpecDocumentMarkdown(
        somSpecModel,
        imported.document,
        linkedMarkers: false,
        generatedParts: false,
      ).exportRoot(root),
    );
    fullTablesMd = imported.document.toMarkdown(
      somSpecModel,
      rootType: 'D00SolutionBlueprint',
    );
    dir = Directory.systemTemp.createTempSync('docspecs_readback_');
  });
  tearDownAll(() => dir.deleteSync(recursive: true));

  test('DRB-1: the two renditions are the two layouts', () {
    // The fixture writes forms as `Field:` lines and lists as item headings.
    expect(fieldsMd, isNot(contains('| TomSpecField | Value |')));
    expect(fieldsMd, isNot(contains('::: {.records}')));
    // The emitted rendition holds every table form the reader must read.
    expect(
      '| TomSpecField | Value |'.allMatches(tablesMd).length,
      greaterThan(100),
      reason: 'form tables',
    );
    expect(
      '::: {.records}'.allMatches(tablesMd).length,
      greaterThan(10),
      reason: 'records list bodies',
    );
    expect(
      '| Section | TomSpecField | Value |'.allMatches(tablesMd).length,
      greaterThan(5),
      reason: 'section tables',
    );
  });

  test('DRB-2: tom_doc_specs finds the same in both renditions, lines left '
      'out', () {
    final fields = _findings(_scan(dir, 'fields.md', fieldsMd, schema), schema);
    final tables = _findings(_scan(dir, 'tables.md', tablesMd, schema), schema);
    expect(tables, fields);
  });

  test('DRB-3: the tables are read into the same sections and field values', () {
    final fields = _scan(dir, 'fields.md', fieldsMd, schema);
    final tables = _scan(dir, 'tables.md', tablesMd, schema);
    // Every section with its id path and its field values, in document order.
    List<String> outline(List<Section>? sections, String prefix) => [
      for (final s in sections ?? const <Section>[]) ...[
        '$prefix/${s.id} ${(s as SpecSection).fields.entries.map((e) => '${e.key}=${e.value}').join(';')}',
        ...outline(s.sections, '$prefix/${s.id}'),
      ],
    ];
    expect(outline(tables.sections, ''), outline(fields.sections, ''));
  });

  test(
    'DRB-4: the full table rendition (qualified anchors, linked markers, '
    'generated parts) reads as the fields rendition',
    () {
      final fields = _scan(dir, 'fields.md', fieldsMd, schema);
      final full = _scan(dir, 'full.md', fullTablesMd, schema);
      expect(_findings(full, schema), _findings(fields, schema));
    },
    skip:
        'tom_doc_specs on pub.dev (0.4.2) does not read qualified anchors, '
        'linked markers or generated parts yet; '
        '06a_sau3_akrk-publish-release-members publishes them and removes '
        'this skip',
  );
}
