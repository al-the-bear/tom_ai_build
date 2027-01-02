/// Conformance harness for the **language-agnostic** spec-runtime corpus
/// (`../tom_som_conformance/corpus`, som_multiplatform_spec_model.md §19).
///
/// The Dart runtime is the reference implementation: this test *builds* the
/// shared corpus from the live runtime (set `UPDATE_CORPUS=1` to (re)write the
/// committed fixtures) and, on every run, *verifies* the reference reproduces
/// every golden byte-for-byte. Every other language's `tom_som_<lang>_runtime`
/// is validated against the same committed corpus by its own conformance
/// runner, so "passes the same fixtures as Dart" is an objective contract.
///
/// Coverage mirrors the plan's done-condition: read/write, list add/remove,
/// form fields, validation, reflection resolution, and byte-stable YAML +
/// Markdown round-trips.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:yaml/yaml.dart';

import 'change_mark_case_runner.dart';
import 'embedded_case_runner.dart';
import 'notation_docspecs_cases.dart';
import 'reading_view_docspecs_cases.dart';
import 'reading_view_markdown_import_cases.dart';
import 'release_case_runner.dart';
import 'release_folder_case_runner.dart';
import 'replay_case_runner.dart';
import 'sync_check_case_runner.dart';
import 'diff_case_runner.dart';
import 'impact_set_case_runner.dart';
import 'change_set_case_runner.dart';
import 'consolidate_case_runner.dart';
import 'dep_check_case_runner.dart';
import 'dep_update_case_runner.dart';
import 'candidates_sync_case_runner.dart';
import 'major_baseline_case_runner.dart';
import 'clarification_case_runner.dart';
import 'release_views_case_runner.dart';
import 'defect_criteria_case_runner.dart';
import 'take_in_case_runner.dart';
import 'three_way_merge_case_runner.dart';
import 'release_report_case_runner.dart';
import 'round_end_case_runner.dart';
import 'section_history_case_runner.dart';
import 'section_history_scenario.dart';
import 'section_extract_case_runner.dart';
import 'strip_case_runner.dart';

void main() {
  // The corpus lives next to this package so every language port reads the
  // identical fixtures. `Directory.current` is the package root under `test`.
  final corpusDir = Directory(
    '${Directory.current.path}/../tom_som_conformance/corpus',
  );
  final update = Platform.environment['UPDATE_CORPUS'] == '1';

  const stamp = '1.0';
  final meta = _buildMeta();
  final model = SpecModel.fromJson(meta);
  final tree = buildSomMetaTree(model);
  final doc = _buildDocument();
  final state = doc.toJson();

  final yamlGolden = SpecDocumentYaml.encode(
    document: doc,
    tree: tree,
    modelVersion: stamp,
  );
  // The export golden: the layout this runtime emits, the table layout (SOM
  // §11.4, §11.5), held in `expected.tables.md`.
  final mdGolden = SpecDocumentMarkdown(
    model,
    doc,
  ).exportRoot(model.roots.first);
  // The `Field:`-line golden: the older layout, which every runtime still reads
  // and none writes, so it is never regenerated. It is the parse-only fixture
  // of that layout: parsed, it lands the same document as the tables golden.
  final mdFieldsGolden = File(
    '${corpusDir.path}/expected.tomspecs.md',
  ).readAsStringSync();

  final reflectionCases = _reflectionCases(model);
  final validationCases = _validationCases(model);
  final operationsCases = _operationsScript();
  final editorCases = _editorScript();
  final sectionIdCases = _sectionIdCases();
  final schemaIdCases = _schemaIdCases();
  final serializationOrderCase = _serializationOrderCase();
  final stampCases = _stampCases();
  final editabilityCases = _editabilityCases();
  final markdownImportCases = _markdownImportCases();
  final markdownApplyCases = _markdownApplyCases(
    model,
    mdFieldsGolden,
    mdGolden,
  );
  final yamlReviewCases = _yamlReviewCases(model, tree, yamlGolden);
  final docSpecsReplaceCases = _docSpecsReplaceCases();
  final docSpecsCases = _docSpecsCases();
  final patternCases = _patternCases();
  final queryCases = _queryCases(model, doc);
  final projectionCases = _projectionCases(model, doc);
  final codeSpecsExtractCases = _codeSpecsExtractCases(model, doc);
  final codeSpecsRecordCases = _codeSpecsRecordCases(codeSpecsExtractCases);
  final assemblyCases = _assemblyCases(state);
  final listMoveCases = _listMoveCases(model, state);
  final docSpecsPathCases = _docSpecsPathCases(model);
  final codeSpecsGateCases = _codeSpecsGateCases(
    meta,
    state,
    codeSpecsExtractCases,
  );
  final cursorScript = _cursorScript(model);
  final nodeCreationCases = _nodeCreationCases(model);
  final nodeCreationScript = _nodeCreationScript(model);
  final annotationCases = _annotationCases(model, tree);
  final inlineMarkCases = _inlineMarkCases(model, tree);
  final changeMarkCases = _changeMarkCases(model, tree);
  final answerCases = _answerCases(model);
  final reviewFormCases = _reviewFormCases(model, tree);
  final valueMarkdownCases = _valueMarkdownCases(model);

  setUpAll(() {
    if (!update) return;
    corpusDir.createSync(recursive: true);
    const enc = JsonEncoder.withIndent('  ');
    void write(String name, String body) =>
        File('${corpusDir.path}/$name').writeAsStringSync(body);
    write('model.meta.json', '${enc.convert(meta)}\n');
    write('use_cases.meta.json', '${enc.convert(_useCaseMeta())}\n');
    write('state.json', '${enc.convert(state)}\n');
    write('expected.tomspecs.yaml', yamlGolden);
    write('expected.tables.md', mdGolden);
    write('reflection_cases.json', '${enc.convert(reflectionCases)}\n');
    write('validation_cases.json', '${enc.convert(validationCases)}\n');
    write('operations_cases.json', '${enc.convert(operationsCases)}\n');
    write('editor_cases.json', '${enc.convert(editorCases)}\n');
    write('section_id_cases.json', '${enc.convert(sectionIdCases)}\n');
    write('schema_id_cases.json', '${enc.convert(schemaIdCases)}\n');
    write(
      'serialization_order_cases.json',
      '${enc.convert(serializationOrderCase)}\n',
    );
    write('stamp_cases.json', '${enc.convert(stampCases)}\n');
    write('editability_cases.json', '${enc.convert(editabilityCases)}\n');
    write(
      'markdown_import_cases.json',
      '${enc.convert(markdownImportCases)}\n',
    );
    write('markdown_apply_cases.json', '${enc.convert(markdownApplyCases)}\n');
    write('yaml_review_cases.json', '${enc.convert(yamlReviewCases)}\n');
    write(
      'docspecs_replace_cases.json',
      '${enc.convert(docSpecsReplaceCases)}\n',
    );
    write('docspecs_schema.yaml', _docSpecsSchemaYaml);
    write('docspecs_cases.json', '${enc.convert(docSpecsCases)}\n');
    write('pattern_cases.json', '${enc.convert(patternCases)}\n');
    write('query_cases.json', '${enc.convert(queryCases)}\n');
    write('projection_cases.json', '${enc.convert(projectionCases)}\n');
    write(
      'codespecs_extract_cases.json',
      '${enc.convert(codeSpecsExtractCases)}\n',
    );
    write(
      'codespecs_record_cases.json',
      '${enc.convert(codeSpecsRecordCases)}\n',
    );
    write('codespecs_gate_cases.json', '${enc.convert(codeSpecsGateCases)}\n');
    write('assembly_cases.json', '${enc.convert(assemblyCases)}\n');
    write('list_move_cases.json', '${enc.convert(listMoveCases)}\n');
    write('docspecs_path_cases.json', '${enc.convert(docSpecsPathCases)}\n');
    write('cursor_cases.json', '${enc.convert(cursorScript)}\n');
    write('node_creation_cases.json', '${enc.convert(nodeCreationCases)}\n');
    write('node_creation_script.json', '${enc.convert(nodeCreationScript)}\n');
    write('annotation_cases.json', '${enc.convert(annotationCases)}\n');
    write('inline_mark_cases.json', '${enc.convert(inlineMarkCases)}\n');
    write('change_mark_cases.json', '${enc.convert(changeMarkCases)}\n');
    write('answer_cases.json', '${enc.convert(answerCases)}\n');
    write('review_form_cases.json', '${enc.convert(reviewFormCases)}\n');
    write('value_markdown_cases.json', '${enc.convert(valueMarkdownCases)}\n');
  });

  String read(String name) =>
      File('${corpusDir.path}/$name').readAsStringSync();

  test('model.meta.json round-trips through SpecModel unchanged', () {
    final onDisk = jsonDecode(read('model.meta.json')) as Map<String, dynamic>;
    final reloaded = SpecModel.fromJson(onDisk);
    expect(reloaded.roots.map((r) => r.type), model.roots.map((r) => r.type));
    expect(reloaded.classes.keys.toSet(), model.classes.keys.toSet());
  });

  test('model.meta.json carries the generation stamp the exporter writes', () {
    final reloaded = SpecModel.fromJson(
      jsonDecode(read('model.meta.json')) as Map<String, dynamic>,
    );
    expect(reloaded.generatedAt, DateTime.utc(2026, 7, 20, 8));
    expect(reloaded.metaSchemaVersion, 1);
    // The counts are the payload's real sizes — that is what makes them a
    // self-check rather than a second, drift-prone declaration.
    expect(reloaded.classCount, reloaded.classes.length);
    expect(reloaded.rootCount, reloaded.roots.length);
    expect(reloaded.checkStamp().countsDisagree, isFalse);
    // The synthetic fixture declares no container class.
    expect(reloaded.containerRoot, isNull);
  });

  group('stamp_cases.json (the cross-language stamp contract)', () {
    // Declared, not deferred: one test per case needs the table at declaration
    // time. Under UPDATE_CORPUS the committed file may not exist yet (setUpAll
    // has not run), so the freshly built table stands in for that one run.
    final onDisk = File('${corpusDir.path}/stamp_cases.json');
    final table = update && !onDisk.existsSync()
        ? stampCases
        : jsonDecode(onDisk.readAsStringSync()) as Map<String, dynamic>;

    test('the default threshold matches the runtime constant', () {
      expect(table['defaultMaxAgeDays'], defaultMaxSnapshotAge.inDays);
    });

    for (final raw in table['cases'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      test(c['name'] as String, () {
        final loaded = SpecModel.fromJson(c['model'] as Map<String, dynamic>);
        final want = c['expect'] as Map<String, dynamic>;
        expect(
          loaded.generatedAt?.millisecondsSinceEpoch,
          _secondsToMillis(want['generatedAtEpochSeconds'] as int?),
        );
        expect(loaded.metaSchemaVersion, want['metaSchemaVersion']);
        expect(loaded.classCount, want['classCount']);
        expect(loaded.rootCount, want['rootCount']);
        expect(loaded.containerRoot, want['containerRoot']);
        expect(loaded.classes.length, want['actualClassCount']);
        expect(loaded.roots.length, want['actualRootCount']);

        final wantCheck = c['check'] as Map<String, dynamic>;
        final got = loaded.checkStamp(
          now: DateTime.fromMillisecondsSinceEpoch(
            (wantCheck['nowEpochSeconds'] as int) * 1000,
            isUtc: true,
          ),
          maxAge: Duration(days: wantCheck['maxAgeDays'] as int),
        );
        expect(got.age?.inSeconds, wantCheck['ageSeconds']);
        expect(got.isAged, wantCheck['isAged']);
        expect(got.classCountDisagrees, wantCheck['classCountDisagrees']);
        expect(got.rootCountDisagrees, wantCheck['rootCountDisagrees']);
        expect(got.countsDisagree, wantCheck['countsDisagree']);
        expect(got.isStale, wantCheck['isStale']);
        expect(got.warnings, wantCheck['warnings']);
      });
    }
  });

  group('editability_cases.json (the SOM §4.2/§21 version contract)', () {
    final onDisk = File('${corpusDir.path}/editability_cases.json');
    final table = update && !onDisk.existsSync()
        ? editabilityCases
        : jsonDecode(onDisk.readAsStringSync()) as Map<String, dynamic>;

    for (final raw in table['cases'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      test(c['name'] as String, () {
        final generated = c['generated'] as String;
        final documentVersion = c['documentVersion'] as String?;

        expect(
          somEditabilityFor(generated, documentVersion).name,
          c['editability'],
        );

        // The classifier and the check are one rule seen twice: `rejects` is
        // just "the classification is not editable", so asserting both here is
        // what makes a port that classifies right and throws wrong fail.
        if (c['rejects'] as bool) {
          expect(
            () => checkSomModelVersion(generated, documentVersion),
            throwsA(
              isA<SomVersionException>().having(
                (e) => e.message,
                'message',
                c['message'],
              ),
            ),
          );
        } else {
          expect(
            () => checkSomModelVersion(generated, documentVersion),
            returnsNormally,
          );
          expect(c['message'], isNull);
        }
        expect(somWriteStamp(generated, documentVersion), c['writeStamp']);
        expect(
          somWriteStamp(generated, documentVersion, keepStamp: true),
          c['keepWriteStamp'],
        );
      });
    }
  });

  // SOM §11.7: a Markdown import never silently drops a block. Every case
  // asserts the rejection report *and* what still landed — see
  // `_markdownImportCases` for why neither half is sufficient alone.
  group('markdown_import_cases.json (the SOM §11.7 rejection protocol)', () {
    final onDisk = File('${corpusDir.path}/markdown_import_cases.json');
    final table = update && !onDisk.existsSync()
        ? markdownImportCases
        : jsonDecode(onDisk.readAsStringSync()) as Map<String, dynamic>;

    for (final raw in table['cases'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      test(c['name'] as String, () {
        // Parsing is document-independent (headline staging compares against
        // the *schema* default, never against the target document), so a fresh
        // document keeps every case reproducible in isolation.
        final parsed = SpecDocumentMarkdown(
          model,
          SpecDocument(),
        ).parse(c['markdown'] as String);

        final got = [
          for (final r in parsed.rejections)
            {
              'line': r.line,
              'reason': r.reason.name,
              'anchor': r.anchor,
              'message': r.message,
            },
        ];
        expect(
          got,
          c['rejections'],
          reason: 'rejection report must match SOM §11.7 exactly, in order',
        );
        if (c.containsKey('readableHeader')) {
          expect(parsed.readableHeader, c['readableHeader']);
        }

        final landed = SpecDocument()
          ..loadJson({
            'content': parsed.content,
            'forms': parsed.forms,
            'lists': parsed.lists,
            'headlines': parsed.headlines,
          });
        expect(
          landed.toJson(),
          c['document'],
          reason: 'the blocks that were not rejected must still land',
        );
        if (c.containsKey('codeSpecs')) {
          expect(parsed.codeSpecs, c['codeSpecs']);
        }
        if (c.containsKey('units')) {
          expect(parsed.units, c['units']);
        }
      });
    }
  });

  // SOM §11.7: applying a parsed import is a runtime operation, not every
  // caller's own copy. `fromMarkdown` loads a fresh document; `apply`
  // overwrites the covered root of an existing one, keeps every other root,
  // and refuses a result with rejections unless the caller allows them.
  group('markdown_apply_cases.json (applying a parsed import)', () {
    final onDisk = File('${corpusDir.path}/markdown_apply_cases.json');
    final table = update && !onDisk.existsSync()
        ? markdownApplyCases
        : jsonDecode(onDisk.readAsStringSync()) as Map<String, dynamic>;
    for (final raw in table['cases'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      test(c['name'] as String, () {
        final got = _runMarkdownApplyCase(model, c, table['schema'] as String?);
        expect(got, c['expect']);
      });
    }
    test('the tables golden lands the document the fields golden lands', () {
      final cases = (table['cases'] as List).cast<Map<String, dynamic>>();
      final fields = cases.firstWhere(
        (c) => c['op'] == 'fromMarkdown' && c['readingView'] != true,
      );
      final tables = cases.firstWhere(
        (c) => c['op'] == 'fromMarkdown' && c['readingView'] == true,
      );
      expect(tables['expect'], fields['expect']);
    });
  });

  // The `review:` pass is written back by the runtime: a reviewed document
  // round-trips byte for byte, and the stale-entry helper names the review
  // entries a removed list item left behind (it never deletes them).
  group('isPlainYamlScalar (SOM §12.5)', () {
    // The rule is the decision; this pins it to the strict YAML 1.2 reference
    // reader: whatever the rule writes plain, package:yaml reads back as
    // exactly the value, as a mapping value and as a sequence item.
    for (final v in _plainScalarProbes) {
      test('"$v"', () {
        if (!isPlainYamlScalar(v)) return;
        final asValue = (loadYaml('_v: $v\n') as Map)['_v'];
        final asItem = (loadYaml('- $v\n') as List).single;
        expect('$asValue', v);
        expect('$asItem', v);
      });
    }
    test('the Blueprint values a lenient reader let through are not plain', () {
      expect(
        isPlainYamlScalar(
          'Confirming would exceed the quota: the confirmation is refused.',
        ),
        isFalse,
      );
      expect(isPlainYamlScalar('`userName` → username'), isFalse);
      expect(isPlainYamlScalar('retry #2 later'), isFalse);
    });
  });

  group('yaml_review_cases.json (the review pass)', () {
    final onDisk = File('${corpusDir.path}/yaml_review_cases.json');
    final table = update && !onDisk.existsSync()
        ? yamlReviewCases
        : jsonDecode(onDisk.readAsStringSync()) as Map<String, dynamic>;
    for (final raw in table['cases'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      test(c['name'] as String, () {
        expect(_runYamlReviewCase(model, tree, c), c['expect']);
        // What every runtime writes is standard YAML: the strict 1.2 reader
        // takes each expected file as it is (SOM §12.5).
        if (c['op'] == 'roundTrip') {
          expect(() => loadYaml(c['expect'] as String), returnsNormally);
        }
      });
    }
  });

  // Replacing one DocSpecs section's body by id (DocSpecsDocument
  // .replaceSectionBody): only the section's own region changes, a fenced
  // `#` line is never a heading, and an ambiguous or structure-changing
  // request is refused.
  group('docspecs_replace_cases.json (replace a section body)', () {
    final onDisk = File('${corpusDir.path}/docspecs_replace_cases.json');
    final table = update && !onDisk.existsSync()
        ? docSpecsReplaceCases
        : jsonDecode(onDisk.readAsStringSync()) as Map<String, dynamic>;
    for (final raw in table['cases'] as List<dynamic>) {
      final c = raw as Map<String, dynamic>;
      test(c['name'] as String, () {
        expect(_runDocSpecsReplaceCase(c), c['expect']);
      });
    }
  });

  test('state.json matches the live document toJson()', () {
    final onDisk = jsonDecode(read('state.json')) as Map<String, dynamic>;
    expect(onDisk, state);
    // And it reloads into an equal document.
    final reloaded = SpecDocument()..loadJson(onDisk);
    expect(reloaded.toJson(), state);
  });

  test('YAML encode is byte-stable against the committed golden', () {
    expect(
      SpecDocumentYaml.encode(document: doc, tree: tree, modelVersion: stamp),
      read('expected.tomspecs.yaml'),
    );
  });

  test('YAML decode→memory→encode is byte-stable and preserves the stamp', () {
    final golden = read('expected.tomspecs.yaml');
    final decoded = SpecDocumentYaml.decode(golden, tree);
    expect(decoded.modelVersion, stamp);
    expect(
      SpecDocumentYaml.encode(
        document: decoded.document,
        tree: tree,
        modelVersion: stamp,
      ),
      golden,
    );
  });

  // The layout this runtime emits: `tables` (SOM §11.4, §11.5). Its export
  // golden is `expected.tables.md`; `expected.tomspecs.md`, the `Field:`-line
  // layout, is parsed only.
  const emittedLayout = 'tables';
  const exportGolden = 'expected.$emittedLayout.md';

  test('Markdown export is byte-stable against the committed golden '
      '($emittedLayout layout)', () {
    expect(
      SpecDocumentMarkdown(model, doc).exportRoot(model.roots.first),
      read(exportGolden),
    );
  });

  test(
    'Markdown parse of the Field:-line golden exports the tables golden',
    () {
      final parsed = SpecDocumentMarkdown(
        model,
        SpecDocument(),
      ).parse(read('expected.tomspecs.md'));
      expect(parsed.rejections, isEmpty, reason: parsed.rejections.join('\n'));
      final reDoc = SpecDocument()
        ..loadJson({
          'content': parsed.content,
          'forms': parsed.forms,
          'lists': parsed.lists,
          'headlines': parsed.headlines,
          'codeSpecs': parsed.codeSpecs,
          'units': parsed.units,
        });
      expect(
        SpecDocumentMarkdown(model, reDoc).exportRoot(model.roots.first),
        read(exportGolden),
      );
    },
  );

  test('Markdown parse→memory→export is clean and byte-stable', () {
    final golden = read(exportGolden);
    final parsed = SpecDocumentMarkdown(model, doc).parse(golden);
    expect(parsed.rejections, isEmpty, reason: parsed.rejections.join('\n'));
    final reDoc = SpecDocument()
      ..loadJson({
        'content': parsed.content,
        'forms': parsed.forms,
        'lists': parsed.lists,
        'headlines': parsed.headlines,
        'codeSpecs': parsed.codeSpecs,
        'units': parsed.units,
      });
    expect(
      SpecDocumentMarkdown(model, reDoc).exportRoot(model.roots.first),
      golden,
    );
  });

  // `som_multiplatform_spec_model.md` §11: the Markdown route must land a
  // fixture document in the *same* shared memory representation as the
  // canonical state — not merely re-export
  // byte-stably. Parsing `expected.tomspecs.md` and applying it must reproduce
  // `state.json` (the YAML-route memory) exactly, proving both formats converge
  // on one in-memory document (SOM §8 "both routes land in the same memory
  // representation"). Every language port asserts the same against this corpus.
  test('Markdown route lands in the shared memory representation', () {
    final canonical = jsonDecode(read('state.json')) as Map<String, dynamic>;
    for (final name in ['expected.tables.md', 'expected.tomspecs.md']) {
      final imported = SpecDocument.fromMarkdown(read(name), model);
      expect(
        imported.rejections,
        isEmpty,
        reason: '$name: ${imported.rejections.join('\n')}',
      );
      expect(
        imported.document.toJson(),
        canonical,
        reason: '$name: Markdown→memory must equal the canonical state.json',
      );
    }
  });

  // SOM §11.2 list-container contract (DRA1/DRA2): every list heads its own
  // container section — a real `*-LST` `@SectionId` when the list carries one
  // (`REF-LST`), else the member-name fallback (`items`, `tags`) — with an
  // empty body region and its numbered items exactly one level deeper. Pinned
  // against the committed golden so every language port reproduces the identical
  // container structure.
  group('list-container structure (SOM §11.2)', () {
    // The heading form of a list (the `Field:`-line golden; the table layout
    // writes a list's items as a `records` table, pinned by the export test).
    final md = read('expected.tomspecs.md');
    final lines = md.split('\n');

    int levelAt(int idx) =>
        RegExp(r'^(#+)\s').firstMatch(lines[idx])!.group(1)!.length;

    int headingIndexOf(String id) {
      final idx = lines.indexWhere((l) => l.contains('<!--[$id]-->'));
      expect(
        idx,
        greaterThanOrEqualTo(0),
        reason: 'heading <!--[$id]--> is present in the golden',
      );
      return idx;
    }

    /// Asserts [containerId] heads a list container whose body is empty (every
    /// line up to the next heading is blank) and whose [itemIds] each head
    /// exactly one level below it.
    void expectContainer(String containerId, List<String> itemIds) {
      final ci = headingIndexOf(containerId);
      final containerLevel = levelAt(ci);
      var j = ci + 1;
      while (j < lines.length &&
          !SpecDocumentMarkdown.headingLine.hasMatch(lines[j])) {
        expect(
          lines[j].trim(),
          isEmpty,
          reason:
              'container <!--[$containerId]--> must carry no body of its '
              'own (offending line ${j + 1}: "${lines[j]}")',
        );
        j++;
      }
      expect(
        j,
        lessThan(lines.length),
        reason: 'container <!--[$containerId]--> has at least one item',
      );
      expect(
        levelAt(j),
        containerLevel + 1,
        reason: 'the first item heads one level below its container',
      );
      for (final itemId in itemIds) {
        expect(
          levelAt(headingIndexOf(itemId)),
          containerLevel + 1,
          reason: 'item <!--[$itemId]--> heads one level below its container',
        );
      }
    }

    test(
      'a `*-LST` list heads under its @SectionId, empty-bodied, items deeper',
      () {
        // Item 1 carries the stored id `REF-SPEC` (YRD3); item 2 stores the
        // pattern-default `REF-2`.
        expectContainer('REF-LST', ['REF-SPEC', 'REF-2']);
        // Card 1 carries the stored id `CARD-ALPHA` (YRD3); card 2 stores the
        // pattern-default `CARD-2`.
        expectContainer('CARD-LST', ['CARD-ALPHA', 'CARD-2']);
      },
    );

    test(
      'id-less lists head under the member-name container, empty-bodied',
      () {
        expectContainer('items', ['items-1', 'items-2']);
        expectContainer('tags', ['tags-1', 'tags-2', 'tags-3', 'tags-4']);
      },
    );

    test('md round-trips through the container (item values + empty body)', () {
      final parsed = SpecDocumentMarkdown(model, doc).parse(md);
      expect(parsed.rejections, isEmpty, reason: parsed.rejections.join('\n'));
      final reDoc = SpecDocument()
        ..loadJson({
          'content': parsed.content,
          'forms': parsed.forms,
          'lists': parsed.lists,
          'headlines': parsed.headlines,
        });
      expect(reDoc.listItems('DEMO/REF-LST'), [
        'DEMO/REF-LST-1',
        'DEMO/REF-LST-2',
      ]);
      expect(
        reDoc.itemSectionId('DEMO/REF-LST-1'),
        'REF-SPEC',
        reason: 'a stored item id round-trips through md (YRD3)',
      );
      expect(
        reDoc.headline('DEMO/REF-LST-1'),
        'Reference to the Spec',
        reason: 'a stored item headline round-trips through md (YRD3)',
      );
      expect(
        reDoc.content('DEMO/REF-LST-1'),
        'spec §1.2', // a corpus value, not a citation: corpus/expected.tomspecs.md holds it
      );
      expect(reDoc.content('DEMO/REF-LST-2'), 'ADR7');
      expect(
        reDoc.content('DEMO/REF-LST'),
        isNull,
        reason: 'the container carries no body content of its own',
      );
    });
  });

  test('reflection cases match the committed expectations', () {
    final cases = jsonDecode(read('reflection_cases.json')) as List;
    final refl = SpecReflection(model);
    for (final c in cases.cast<Map<String, dynamic>>()) {
      final res = refl.resolve(c['path'] as String);
      expect(res != null, c['resolves'], reason: 'resolves ${c['path']}');
      if (res == null) continue;
      expect(res.kind.name, c['kind'], reason: 'kind ${c['path']}');
      expect(res.field?.name, c['field'], reason: 'field ${c['path']}');
      expect(
        res.targetClass?.name,
        c['targetClass'],
        reason: 'class ${c['path']}',
      );
      expect(res.isValueLeaf, c['isValueLeaf'], reason: 'leaf ${c['path']}');
    }
  });

  test('validation cases match the committed expectations', () {
    final cases = jsonDecode(read('validation_cases.json')) as List;
    for (final c in cases.cast<Map<String, dynamic>>()) {
      final d = SpecDocument()..loadJson(c['state'] as Map);
      // A case naming another corpus model (`model`) is validated with it.
      final m = c['model'] == null
          ? model
          : SpecModel.fromJson(
              jsonDecode(read(c['model'] as String)) as Map<String, dynamic>,
            );
      final errs = validateDocument(
        m,
        d,
      ).map((e) => {'path': e.path, 'code': e.code.name}).toList();
      expect(errs, c['errors'], reason: 'validation ${c['name']}');
    }
  });

  // The guard that every `SpecValidationCode` has a case here — and the same
  // guard for every other nine-language enumeration — lives in
  // `enum_coverage_test.dart`. It used to be written out at this spot, was
  // copied once for the DocSpecs tier, and is now one shared mechanism.

  test('operations script replays with the committed results', () {
    final steps = jsonDecode(read('operations_cases.json')) as List;
    final d = SpecDocument();
    for (final s in steps.cast<Map<String, dynamic>>()) {
      switch (s['op']) {
        case 'isEmpty':
          expect(d.isEmpty, s['expect']);
        case 'setContent':
          d.setContent(s['path'] as String, s['value'] as String);
        case 'content':
          expect(d.content(s['path'] as String), s['expect']);
        case 'setFormField':
          d.setFormField(
            s['path'] as String,
            s['field'] as String,
            s['value'] as String,
          );
        case 'formField':
          expect(
            d.formField(s['path'] as String, s['field'] as String),
            s['expect'],
          );
        case 'addListItem':
          expect(d.addListItem(s['listPath'] as String), s['expect']);
        case 'listItems':
          expect(
            d.listItems(s['listPath'] as String),
            (s['expect'] as List).cast<String>(),
          );
        case 'listItemCount':
          expect(d.listItemCount(s['listPath'] as String), s['expect']);
        case 'hasValuesUnder':
          expect(d.hasValuesUnder(s['prefix'] as String), s['expect']);
        case 'removeListItem':
          expect(d.removeListItem(s['itemPath'] as String), s['expect']);
        case 'setHeadline':
          d.setHeadline(s['path'] as String, s['value'] as String);
        case 'headline':
          expect(d.headline(s['path'] as String), s['expect']);
        default:
          fail('unknown op ${s['op']}');
      }
    }
  });

  // YRD7: the generic, meta-validated modification API (SpecEditor) — typed
  // value/form-field round-trips through the shared boundary helpers, enum
  // domain validation, and structural create/clear ops.
  // Executed against the corpus model, so every language's generic editor
  // replays the identical script.
  // A DocSpecs schema finding over a SOM document carries the document path
  // of the section its line belongs to: section ids repeat (here `STS`, once
  // per item), so the id and the rendition line alone do not name the node.
  test('docspecs_path_cases.json: findings carry their document path', () {
    final table = jsonDecode(read('docspecs_path_cases.json')) as Map;
    final schema = DocSpecsSchema.fromYamlText(table['schema'] as String);
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      final d = SpecDocument()
        ..loadJson((c['state'] as Map).cast<String, dynamic>());
      final rootType = c['rootType'] as String;
      final rendition = d.toMarkdownWithMap(model, rootType: rootType);
      expect(
        {for (final e in rendition.headingPaths.entries) '${e.key}': e.value},
        c['headingPaths'],
        reason: '${c['name']}: heading map',
      );
      expect(
        [
          for (final v in validateSpecDocument(
            model,
            d,
            schema,
            rootType: rootType,
          ))
            {
              'rule': v.rule.name,
              'line': v.line,
              'sectionId': v.sectionId,
              'path': v.path,
            },
        ],
        c['violations'],
        reason: '${c['name']}: violations',
      );
    }
  });

  test('deprecated_field_cases.json (deprecated form fields) replays', () {
    final table =
        jsonDecode(read('deprecated_field_cases.json')) as Map<String, dynamic>;
    final m = SpecModel.fromJson(
      jsonDecode(read(table['model'] as String)) as Map<String, dynamic>,
    );
    final d = SpecDocument();
    final ed = SpecEditor.forModel(d, m);
    for (final s in (table['steps'] as List).cast<Map<String, dynamic>>()) {
      final path = s['path'] as String?;
      final field = s['field'] as String?;
      final at = '${s['op']} ${path ?? ''} ${field ?? ''}';
      switch (s['op']) {
        case 'formFieldDeprecated':
          final spec = ed.formFields(path!).firstWhere((f) => f.name == field);
          expect(spec.deprecated, s['expect'], reason: at);
        case 'setFormValueThrows':
          expect(
            () => ed.setFormValue(path!, field!, s['value']),
            throwsA(
              isA<ArgumentError>().having(
                (e) => e.message.toString(),
                'message',
                allOf([
                  for (final t in (s['messageContains'] as List).cast<String>())
                    contains(t),
                ]),
              ),
            ),
            reason: at,
          );
        case 'setFormValue':
          ed.setFormValue(path!, field!, s['value']);
        case 'setRawFormField':
          d.setFormField(path!, field!, s['value'] as String);
        case 'rawFormField':
          expect(d.formField(path!, field!), s['expect'], reason: at);
        case 'deprecatedFieldFindings':
          expect(
            [
              for (final f in deprecatedFieldFindings(m, d))
                {
                  'path': f.path,
                  'field': f.field,
                  'value': f.value,
                  'reason': f.reason,
                },
            ],
            s['expect'],
            reason: at,
          );
        case 'validateDocument':
          expect(
            [for (final v in validateDocument(m, d)) v.toString()],
            s['expect'],
            reason: at,
          );
        default:
          fail('unknown op ${s['op']}');
      }
    }
  });

  test('preamble_prose_cases.json (form preambles holding prose) replays', () {
    final table =
        jsonDecode(read('preamble_prose_cases.json')) as Map<String, dynamic>;
    final m = SpecModel.fromJson(
      jsonDecode(read(table['model'] as String)) as Map<String, dynamic>,
    );
    final d = SpecDocument();
    for (final s in (table['steps'] as List).cast<Map<String, dynamic>>()) {
      final at = '${s['op']} ${s['path'] ?? ''}';
      switch (s['op']) {
        case 'setFormField':
          d.setFormField(
            s['path'] as String,
            s['field'] as String,
            s['value'] as String,
          );
        case 'setContent':
          d.setContent(s['path'] as String, s['value'] as String);
        case 'preambleProseFindings':
          expect(
            [
              for (final f in preambleProseFindings(m, d))
                {'path': f.path, 'text': f.text},
            ],
            s['expect'],
            reason: at,
          );
        case 'validateDocument':
          expect(
            [for (final v in validateDocument(m, d)) v.toString()],
            s['expect'],
            reason: at,
          );
        default:
          fail('unknown op ${s['op']}');
      }
    }
  });

  test('editor script replays with the committed results', () {
    final steps = jsonDecode(read('editor_cases.json')) as List;
    final d = SpecDocument();
    final ed = SpecEditor.forModel(d, model);
    for (final s in steps.cast<Map<String, dynamic>>()) {
      switch (s['op']) {
        case 'setValue':
          ed.setValue(s['path'] as String, s['value']);
        case 'value':
          expect(
            ed.value(s['path'] as String),
            s['expect'],
            reason: 'value ${s['path']}',
          );
        case 'valueThrows':
          expect(
            () => ed.value(s['path'] as String),
            throwsArgumentError,
            reason: 'valueThrows ${s['path']}',
          );
        case 'setValueThrows':
          expect(
            () => ed.setValue(s['path'] as String, s['value']),
            throwsArgumentError,
            reason: 'setValueThrows ${s['path']}',
          );
        case 'setContent': // raw store write (bypasses the typed boundary)
          d.setContent(s['path'] as String, s['value'] as String);
        case 'setRawFormField': // raw form write (bypasses the typed boundary)
          d.setFormField(
            s['path'] as String,
            s['field'] as String,
            s['value'] as String,
          );
        case 'valueUnreadable':
          // Stored text the declared type cannot read: the typed read refuses
          // it rather than answering null (any port's error type is fine).
          expect(
            () => ed.value(s['path'] as String),
            throwsA(anything),
            reason: 'valueUnreadable ${s['path']}',
          );
        case 'formValueUnreadable':
          expect(
            () => ed.formValue(s['path'] as String, s['field'] as String),
            throwsA(anything),
            reason: 'formValueUnreadable ${s['path']}#${s['field']}',
          );
        case 'rawContent':
          expect(
            d.content(s['path'] as String),
            s['expect'],
            reason: 'rawContent ${s['path']}',
          );
        case 'setFormValue':
          ed.setFormValue(
            s['path'] as String,
            s['field'] as String,
            s['value'],
          );
        case 'formValue':
          expect(
            ed.formValue(s['path'] as String, s['field'] as String),
            s['expect'],
            reason: 'formValue ${s['path']}#${s['field']}',
          );
        case 'formValueThrows':
          expect(
            () => ed.formValue(s['path'] as String, s['field'] as String),
            throwsArgumentError,
            reason: 'formValueThrows ${s['path']}#${s['field']}',
          );
        case 'setFormValueThrows':
          expect(
            () => ed.setFormValue(
              s['path'] as String,
              s['field'] as String,
              s['value'],
            ),
            throwsArgumentError,
            reason: 'setFormValueThrows ${s['path']}#${s['field']}',
          );
        case 'rawFormField':
          expect(
            d.formField(s['path'] as String, s['field'] as String),
            s['expect'],
            reason: 'rawFormField ${s['path']}#${s['field']}',
          );
        case 'formFieldNames':
          expect(
            ed.formFields(s['path'] as String).map((f) => f.name).toList(),
            s['expect'],
            reason: 'formFieldNames ${s['path']}',
          );
        case 'formFieldNamesThrows':
          expect(
            () => ed.formFields(s['path'] as String),
            throwsArgumentError,
            reason: 'formFieldNamesThrows ${s['path']}',
          );
        case 'setHeadline':
          ed.setHeadline(s['path'] as String, s['value'] as String?);
        case 'headline':
          expect(
            ed.headline(s['path'] as String),
            s['expect'],
            reason: 'headline ${s['path']}',
          );
        case 'headlineThrows':
          expect(
            () => ed.headline(s['path'] as String),
            throwsArgumentError,
            reason: 'headlineThrows ${s['path']}',
          );
        case 'itemSectionId':
          expect(
            d.itemSectionId(s['itemPath'] as String),
            s['expect'],
            reason: 'itemSectionId ${s['itemPath']}',
          );
        case 'addListItem':
          final now = DateTime(2026, s['month'] as int, s['day'] as int);
          final p = ed.addListItem(s['listPath'] as String, now: now);
          expect(p, s['expectPath'], reason: 'addListItem ${s['listPath']}');
          if (s.containsKey('expectId')) {
            expect(
              d.itemSectionId(p),
              s['expectId'],
              reason: 'addListItem generated id ${s['listPath']}',
            );
          }
        case 'addListItemThrows':
          final now = DateTime(2026, s['month'] as int, s['day'] as int);
          expect(
            () => ed.addListItem(s['listPath'] as String, now: now),
            throwsArgumentError,
            reason: 'addListItemThrows ${s['listPath']}',
          );
        case 'removeListItem':
          expect(
            ed.removeListItem(s['itemPath'] as String),
            s['expect'],
            reason: 'removeListItem ${s['itemPath']}',
          );
        case 'clearSection':
          ed.clearSection(s['path'] as String);
        case 'clearSectionThrows':
          expect(
            () => ed.clearSection(s['path'] as String),
            throwsArgumentError,
            reason: 'clearSectionThrows ${s['path']}',
          );
        case 'hasValuesUnder':
          expect(
            d.hasValuesUnder(s['prefix'] as String),
            s['expect'],
            reason: 'hasValuesUnder ${s['prefix']}',
          );
        default:
          fail('unknown editor op ${s['op']}');
      }
    }
  });

  // AA1 criteria 3–6: two-letter-date encoding, list-item id generation
  // (within-day numbering), same-day reuse on last-item deletion, and unique-id
  // enforcement on override. Pinned as a language-agnostic corpus file so every
  // port reproduces the identical id semantics.
  // The DocSpecs schema id a rendition declares (SOM §11.1): every run of
  // characters other than letters and digits becomes one dash, dashes at the
  // ends go — the generator's rule for the shipped schema folders. Titles
  // holding `&` once gave a double dash no schema folder held.
  test('schema-id cases match the committed expectations', () {
    final cases = (jsonDecode(read('schema_id_cases.json')) as List)
        .cast<Map<String, dynamic>>();
    for (final c in cases) {
      expect(
        SpecDocumentMarkdown.kebabCase(c['title'] as String),
        c['expect'],
        reason: 'schema id of ${c['title']}',
      );
    }
  });

  test('section-id cases match the committed expectations', () {
    final cases =
        jsonDecode(read('section_id_cases.json')) as Map<String, dynamic>;

    // Criterion 4: the two-letter day code.
    for (final c in (cases['twoLetterDate'] as List).cast<Map>()) {
      final date = DateTime(2026, c['month'] as int, c['day'] as int);
      expect(
        encodeTwoLetterDate(date),
        c['expect'],
        reason: 'twoLetterDate ${c['month']}/${c['day']}',
      );
    }

    // Criteria 3 & 6: generated id = prefix + day + (max-for-day + 1).
    for (final c in (cases['generate'] as List).cast<Map>()) {
      final date = DateTime(2026, c['month'] as int, c['day'] as int);
      final existing = (c['existing'] as List).cast<String>();
      expect(
        generateListItemSectionId(c['pattern'] as String, date, existing),
        c['expect'],
        reason: 'generate ${c['pattern']} over $existing',
      );
    }

    // Criteria 5 & 6 at the document level: override keeps ids unique, deleting
    // the last same-day item frees its number for reuse, deleting a middle one
    // never renumbers the rest.
    final d = SpecDocument();
    for (final s in (cases['documentOps'] as List).cast<Map>()) {
      switch (s['op']) {
        case 'addGen':
          final date = DateTime(2026, s['month'] as int, s['day'] as int);
          final id = generateListItemSectionId(
            s['pattern'] as String,
            date,
            d.listItemSectionIds(s['listPath'] as String),
          );
          expect(id, s['expectId'], reason: 'addGen id');
          final path = d.addListItem(s['listPath'] as String, sectionId: id);
          expect(path, s['expectPath'], reason: 'addGen path');
        case 'sectionIds':
          expect(
            d.listItemSectionIds(s['listPath'] as String),
            (s['expect'] as List).cast<String>(),
          );
        case 'removeListItem':
          expect(d.removeListItem(s['itemPath'] as String), s['expect']);
        case 'override':
          d.setItemSectionId(s['itemPath'] as String, s['id'] as String);
        case 'overrideThrows':
          expect(
            () =>
                d.setItemSectionId(s['itemPath'] as String, s['id'] as String),
            throwsA(isA<SpecSectionIdCollision>()),
          );
        case 'addExplicitThrows':
          expect(
            () => d.addListItem(
              s['listPath'] as String,
              sectionId: s['id'] as String,
            ),
            throwsA(isA<SpecSectionIdCollision>()),
          );
        default:
          fail('unknown section-id op ${s['op']}');
      }
    }

    // Criterion 5 through the SomList facade: add / addContent with an
    // explicit section id, a generated id for a date, and a pattern-less list
    // ignoring the id — one document for the whole script.
    final listDoc = SpecDocument();
    final listAdd = cases['listAdd'] as Map<String, dynamic>;
    final steps = (listAdd['steps'] as List).cast<Map<String, dynamic>>();
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i];
      final listPath = s['listPath'] as String;
      final list = SomList<String>(
        listDoc,
        listPath,
        (_, p) => p,
        pattern: s['pattern'] as String?,
      );
      final month = s['month'] as int?;
      final date = month == null
          ? null
          : DateTime(2026, month, s['day'] as int);
      final sectionId = s['sectionId'] as String?;
      Map<String, dynamic> got;
      try {
        final p = s['op'] == 'add'
            ? list.add(sectionId: sectionId, date: date)
            : list.addContent(
                s['content'] as String,
                sectionId: sectionId,
                date: date,
              );
        got = {'path': p, 'content': listDoc.content('$p/content')};
      } on SpecSectionIdCollision {
        got = {'error': 'collision'};
      }
      got['sectionIds'] = listDoc.listItemSectionIds(listPath);
      got['items'] = listDoc.listItems(listPath);
      expect(got, s['expect'], reason: 'listAdd[$i].${s['op']}');
    }
  });

  // AA1 criterion 7: members serialize in @SerializationOrder, not alphabetical.
  test('serialization-order case matches the committed expectations', () {
    final c =
        jsonDecode(read('serialization_order_cases.json'))
            as Map<String, dynamic>;
    final orderModel = SpecModel.fromJson(c['model'] as Map<String, dynamic>);
    final order = SpecSerializationOrder(orderModel);
    expect(
      order.orderPaths((c['contentPaths'] as List).cast<String>()),
      (c['expectedOrder'] as List).cast<String>(),
    );
    expect(
      order.orderFormFields(
        c['formPath'] as String,
        (c['formFields'] as List).cast<String>(),
      ),
      (c['expectedFormOrder'] as List).cast<String>(),
    );
  });

  group('docspecs_cases.json (the SOM §14 DocSpecs tier)', () {
    DocSpecsValidator committedValidator() => DocSpecsValidator(
      DocSpecsSchema.fromYamlText(read('docspecs_schema.yaml')),
    );

    List<Map<String, dynamic>> committedCases() =>
        (jsonDecode(read('docspecs_cases.json')) as List)
            .cast<Map<String, dynamic>>();

    test('the committed schema loads with no unsupported features', () {
      // The schema is a corpus *input*: if a port's loader drops a feature the
      // cases depend on, the case expectations below would pass vacuously. So
      // pin the load itself — root id, warning-freedom, and the four features
      // the cases exercise beyond the plain section tree.
      final schema = DocSpecsSchema.fromYamlText(read('docspecs_schema.yaml'));
      expect(schema.warnings, isEmpty);
      expect(schema.rootSectionId, 'D00');
      expect(schema.sectionTypesByName['gsum']!.maxTextLength, 20);
      expect(schema.sectionTypesByName['d00-ovr']!.textRequired, isTrue);
      expect(
        schema.sectionTypesByName['steps']!.subsectionTypes['step']!.minCount,
        2,
      );
      expect(schema.formTypes['header-form']!.fields.first.required, isTrue);
      // The reading view's list containers (04a_rdv2): one item type each,
      // an always-empty body, and the forms the virtual items fill.
      expect(schema.sectionTypesByName['refs-lst']!.maxTextLength, 0);
      expect(
        schema
            .sectionTypesByName['crit-lst']!
            .subsectionTypes['crit-item']!
            .maxCount,
        3,
      );
      expect(schema.formTypes['ref-form']!.fields, hasLength(1));
      expect(schema.formTypes['crit-form']!.fields, hasLength(3));
    });

    test('cases match the committed rule/sectionId/line expectations', () {
      final validator = committedValidator();
      final tomSpecsValidator = DocSpecsValidator(
        DocSpecsSchema.fromYamlText(read('docspecs_schema.yaml')),
        tomSpecs: true,
      );
      for (final c in committedCases()) {
        final got = (c['tomSpecs'] == true ? tomSpecsValidator : validator)
            .validateMarkdown(c['markdown'] as String)
            .map(
              (v) => {
                'rule': v.rule.name,
                'sectionId': v.sectionId,
                'line': v.line,
              },
            )
            .toList();
        expect(got, c['violations'], reason: 'docspecs ${c['name']}');
      }
    });

    // Before this table existed the SOM §14 golden read three lines off a *valid*
    // sample — root id, 0 warnings, 0 violations — so all eleven rules were
    // unexercised and the nine goldens agreed byte-for-byte about a question
    // none of them had been asked. That every rule now has a case is enforced
    // by `enum_coverage_test.dart`, together with every other nine-language
    // enumeration.
  });

  // -------------------------------------------------------------------------
  // spec_text_pattern / spec_query / spec_node_creation (SOM §9)
  // -------------------------------------------------------------------------

  group('pattern_cases.json (the portable pattern subset)', () {
    test('every committed case reproduces', () {
      final cases = (jsonDecode(read('pattern_cases.json')) as List)
          .cast<Map<String, dynamic>>();
      for (final c in cases) {
        final source = c['pattern'] as String;
        final regex = c['regex'] as bool;
        final ci = c['caseInsensitive'] as bool? ?? false;
        if (c['error'] == true) {
          expect(
            () => SomTextPattern.compile(source),
            throwsA(isA<SomPatternError>()),
            reason: 'pattern "$source" must be rejected',
          );
          continue;
        }
        final p = regex
            ? SomTextPattern.compile(source, caseInsensitive: ci)
            : SomTextPattern.literal(source, caseInsensitive: ci);
        final got = [
          for (final s in p.allMatches(c['text'] as String)) [s.start, s.end],
        ];
        expect(
          got,
          c['spans'],
          reason: 'pattern "$source" over "${c['text']}"',
        );
      }
    });

    test('the table exercises both compile outcomes', () {
      // A table of matches alone would let a port accept everything; a table of
      // rejections alone would let one reject everything.
      final cases = (jsonDecode(read('pattern_cases.json')) as List)
          .cast<Map<String, dynamic>>();
      expect(cases.where((c) => c['error'] == true), isNotEmpty);
      expect(cases.where((c) => c['error'] != true), isNotEmpty);
    });
  });

  group('query_cases.json (the spec_query surface)', () {
    test('every committed query reproduces its match list in order', () {
      final engine = SpecQueryEngine(model: model, document: doc);
      final cases = (jsonDecode(read('query_cases.json')) as List)
          .cast<Map<String, dynamic>>();
      for (final c in cases) {
        final cursor = engine.query(
          _queryFromJson((c['query'] as Map).cast<String, dynamic>()),
        );
        final got = [
          for (final m in cursor.toList())
            {
              'path': m.path,
              'kind': m.kind.name,
              'classId': m.classId,
              'headline': m.headline,
              'snippet': m.snippet,
              'spans': [
                for (final s in m.matchSpans) [s.start, s.end],
              ],
            },
        ];
        expect(got, c['matches'], reason: 'query ${c['name']}');
      }
    });

    test('count agrees with the committed match list', () {
      // The same fact from the other side: a port that implements `toList` by
      // draining but `count` by returning the candidate count passes the test
      // above and fails this one.
      final engine = SpecQueryEngine(model: model, document: doc);
      final cases = (jsonDecode(read('query_cases.json')) as List)
          .cast<Map<String, dynamic>>();
      for (final c in cases) {
        final cursor = engine.query(
          _queryFromJson((c['query'] as Map).cast<String, dynamic>()),
        );
        expect(
          cursor.count,
          (c['matches'] as List).length,
          reason: 'count for ${c['name']}',
        );
      }
    });
  });

  test('projection_cases.json reproduces the structural walk', () {
    final engine = SpecQueryEngine(model: model, document: doc);
    final got = [
      for (final p in engine.projectNodes())
        {
          'path': p.path,
          'kind': p.kind.name,
          'classId': p.classId,
          'sectionId': p.sectionId,
          'mapsTo': p.mapsTo,
          'detailedIn': p.detailedIn,
          'headline': p.headline,
          'searchableStrings': p.searchableStrings,
          'hasValue': p.hasValue,
        },
    ];
    expect(got, jsonDecode(read('projection_cases.json')));
  });

  group('list_move_cases.json (moving a list item)', () {
    final table = update
        ? listMoveCases
        : jsonDecode(read('list_move_cases.json')) as Map<String, dynamic>;
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('move: ${c['name']}', () {
        expect(jsonDecode(jsonEncode(_runListMoveCase(model, c))), c['expect']);
      });
    }
    for (final c
        in (table['reviewCases'] as List).cast<Map<String, dynamic>>()) {
      test('review re-key: ${c['name']}', () {
        expect(
          SpecDocumentYaml.rekeyReview(
            (c['review'] as Map).cast<String, dynamic>(),
            (c['renamed'] as Map).cast<String, String>(),
          ),
          c['expect'],
        );
      });
    }
  });

  group('answer_cases.json (extracting answers for a step folder)', () {
    final table = update
        ? answerCases
        : jsonDecode(read('answer_cases.json')) as Map<String, dynamic>;
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('answers: ${c['name']}', () {
        expect(jsonDecode(jsonEncode(_runAnswerCase(model, c))), c['expect']);
      });
    }
  });

  group('value_markdown_cases.json (the canonical form of a value)', () {
    final table = update
        ? valueMarkdownCases
        : jsonDecode(read('value_markdown_cases.json')) as Map<String, dynamic>;
    for (final c
        in (table['renditionCases'] as List).cast<Map<String, dynamic>>()) {
      test('value markdown rendition: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(_runValueMarkdownRenditionCase(model, c))),
          c['expect'],
        );
      });
    }
    for (final c in (table['urlCases'] as List).cast<Map<String, dynamic>>()) {
      test('url value: ${jsonEncode(c['value'])}', () {
        final value = c['value'] as String;
        expect(specNormalizeUrlValue(value), c['stored']);
        expect(specUrlAutolink(c['stored'] as String), c['rendered']);
        expect(
          specNormalizeUrlValue(c['rendered'] as String),
          c['stored'],
          reason: 'the rendered form reads back as the stored one',
        );
        expect(
          specNormalizeUrlValue(c['stored'] as String),
          c['stored'],
          reason: 'the stored form is a fixed point',
        );
      });
    }
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('value markdown: ${c['name']}', () {
        final expected = c['expect'] as String;
        expect(specNormalizeValueMarkdown(c['input'] as String), expected);
        expect(
          specNormalizeValueMarkdown(expected),
          expected,
          reason: 'a canonical value is a fixed point',
        );
        expect(expected == c['input'], c['unchanged']);
      });
    }
  });

  group('change_mark_cases.json (writing changes as marks)', () {
    final table = update
        ? changeMarkCases
        : jsonDecode(read('change_mark_cases.json')) as Map<String, dynamic>;
    for (final c in (table['textCases'] as List).cast<Map<String, dynamic>>()) {
      test('change text: ${c['name']}', () {
        final r = markChangeText(c['old'] as String, c['new'] as String);
        expect(r.text, c['marked']);
        expect(r.exact, c['exact']);
        expect(applyInlineMarksText(r.text, accept: true), c['accept']);
        expect(applyInlineMarksText(r.text, accept: false), c['reject']);
        if (r.exact) {
          // A value of white space alone reads as empty.
          String read(Object? v) => (v as String).trim().isEmpty ? '' : v;
          expect(read(c['accept']), read(c['new']));
          expect(read(c['reject']), read(c['old']));
        }
      });
    }
    for (final c
        in (table['stretchCases'] as List).cast<Map<String, dynamic>>()) {
      test('change stretch: ${c['name']}', () {
        final before = c['before'] as String, after = c['after'] as String;
        final r = markChangeText(
          c['old'] as String,
          c['new'] as String,
          before: before,
          after: after,
        );
        expect(r.text, c['marked']);
        expect(r.exact, c['exact']);
        final line = '$before${r.text}$after';
        expect(applyInlineMarksText(line, accept: true), c['acceptLine']);
        expect(applyInlineMarksText(line, accept: false), c['rejectLine']);
        if (r.exact) {
          expect(
            c['acceptLine'],
            applyInlineMarksText('$before${c['new']}$after', accept: true),
          );
          expect(
            c['rejectLine'],
            applyInlineMarksText('$before${c['old']}$after', accept: false),
          );
        }
      });
    }
    for (final c
        in (table['typedCases'] as List).cast<Map<String, dynamic>>()) {
      test('typed change: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(_runAnnotationCase(model, tree, c))),
          c['expect'],
        );
      });
    }
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('change: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(_runAnnotationCase(model, tree, c))),
          c['expect'],
        );
      });
    }
  });

  group('notation_cases.json (the reading notation, RN-1 to RN-13)', () {
    // Hand-maintained: the update mode above does not write it.
    final table =
        jsonDecode(read('notation_cases.json')) as Map<String, dynamic>;
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('scan: ${c['name']}', () {
        final text = c['text'] as String;
        final scan = scanNotation(text, tomSpecs: c['tomSpecs'] as bool);
        expect(
          jsonDecode(
            jsonEncode([for (final e in scan.elements) e.toJson(text)]),
          ),
          c['elements'],
        );
        expect(
          jsonDecode(jsonEncode([for (final f in scan.findings) f.toJson()])),
          c['findings'],
        );
      });
    }
    final schema = DocSpecsSchema.fromYamlText(read('docspecs_schema.yaml'));
    final validatorCases = (table['validatorCases'] as List)
        .cast<Map<String, dynamic>>();
    for (final c in validatorCases) {
      test('validate: ${c['name']}', () {
        final got = DocSpecsValidator(schema, tomSpecs: c['tomSpecs'] as bool)
            .validateMarkdown(c['markdown'] as String)
            .map(
              (v) => {
                'rule': v.rule.name,
                'sectionId': v.sectionId,
                'line': v.line,
              },
            )
            .toList();
        expect(got, c['violations']);
      });
    }
    test('the validator cases report every notation rule', () {
      final rules = {
        for (final c in validatorCases)
          for (final v in (c['violations'] as List).cast<Map>()) v['rule'],
      };
      expect(rules, containsAll(NotationFindingCode.values.map((n) => n.name)));
    });
  });

  group('inline_mark_cases.json (accepting and rejecting marks)', () {
    final table = update
        ? inlineMarkCases
        : jsonDecode(read('inline_mark_cases.json')) as Map<String, dynamic>;
    for (final c in (table['textCases'] as List).cast<Map<String, dynamic>>()) {
      test('marks text: ${c['name']}', () {
        final text = c['text'] as String;
        expect(applyInlineMarksText(text, accept: true), c['accept']);
        expect(applyInlineMarksText(text, accept: false), c['reject']);
      });
    }
    for (final c
        in (table['changeCommentTextCases'] as List)
            .cast<Map<String, dynamic>>()) {
      test('change comments text: ${c['name']}', () {
        final text = c['text'] as String;
        expect(decideAllMarksText(text, accept: true), c['accept']);
        expect(decideAllMarksText(text, accept: false), c['reject']);
        expect(applyInlineMarksText(text, accept: true), c['removed']);
      });
    }
    for (final c
        in (table['typedCases'] as List).cast<Map<String, dynamic>>()) {
      test('typed marks: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(_runAnnotationCase(model, tree, c))),
          c['expect'],
        );
      });
    }
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('marks: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(_runAnnotationCase(model, tree, c))),
          c['expect'],
        );
      });
    }
  });

  group('annotation_cases.json (review annotations, SOM §11.9)', () {
    final table = update
        ? annotationCases
        : jsonDecode(read('annotation_cases.json')) as Map<String, dynamic>;
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('annotations: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(_runAnnotationCase(model, tree, c))),
          c['expect'],
        );
      });
    }
  });

  // Dart only until the ports (SOM §11.5): a records row of a summary whose
  // `@SummaryOf` has no `match` writes its Id cell as a link.
  test('DocSpecs: a records Id cell written as a link is read as its id', () {
    final validator = DocSpecsValidator(
      DocSpecsSchema.fromYamlText(_docSpecsSchemaYaml),
    );
    List<String> findings(String idCell) => [
      for (final v in validator.validateMarkdown(
        '$_docSpecsValidDoc\n## <!--[CRIT-LST]--> Acceptance Criteria\n\n'
        '::: {.records}\n'
        '| Id | Title | Given | When | Then |\n'
        '| --- | --- | --- | --- | --- |\n'
        '| $idCell | Second admin | a tenant | an invite | both confirm |\n'
        '| <a id="CRIT-2"></a>CRIT-2 | | an expired invite | it is opened '
        '| ask again |\n'
        ':::\n',
      ))
        '${v.rule.name} ${v.sectionId}',
    ];
    expect(findings('<a id="CRIT-1"></a>CRIT-1'), isEmpty);
    expect(findings('<a id="CRIT-1"></a>[CRIT-1](other.md#CRIT-1)'), isEmpty);
    expect(findings('<a id="CRIT-1"></a>[CRIT-1](#CRIT-1)'), isEmpty);
    // A link naming another id is no own anchor's id.
    expect(findings('<a id="CRIT-1"></a>[CRIT-9](#CRIT-9)'), isNotEmpty);
  });

  // Read, not generated: strip_cases.json is maintained by hand.
  group('strip_cases.json (stripped renditions, SOM §11.10)', () {
    final table = jsonDecode(read('strip_cases.json')) as Map<String, dynamic>;
    final schema = DocSpecsSchema.fromYamlText(read('docspecs_schema.yaml'));
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('strip: ${c['name']}', () {
        final got = runStripTextCase(c);
        expect(jsonDecode(jsonEncode(got)), c['expect']);
        final r = stripNotationText(c['text'] as String, stripCaseOptions(c));
        expect(unstrip(r.text, r.pieces), c['text'], reason: 'the pieces');
        if (_listEquals(c['drop'], ['comments'])) {
          expect(r.text, stripAnnotationsText(c['text'] as String));
        }
      });
    }
    for (final c
        in (table['usageCases'] as List).cast<Map<String, dynamic>>()) {
      test('strip usage: ${c['name']}', () {
        expect(runStripUsageCase(c), c['expect']);
      });
    }
    for (final c
        in (table['headerCases'] as List).cast<Map<String, dynamic>>()) {
      test('readable header: ${c['name']}', () {
        final got = runStripHeaderCase(c);
        expect(got, c['expect']);
        if (got != null) {
          expect(
            SpecReadableHeader.parse(got['format']! as String)!.format(),
            got['format'],
            reason: 'format and parse are inverse',
          );
        }
      });
    }
    for (final c
        in (table['documentCases'] as List).cast<Map<String, dynamic>>()) {
      test('strip document: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(runStripDocumentCase(c, model, schema))),
          c['expect'],
        );
      });
    }
  });

  // Read, not generated: strip_merge_cases.json is maintained by hand.
  group('strip_merge_cases.json (the merge back, SOM §11.10)', () {
    final table =
        jsonDecode(read('strip_merge_cases.json')) as Map<String, dynamic>;
    final schema = DocSpecsSchema.fromYamlText(read('docspecs_schema.yaml'));
    for (final c
        in (table['valueCases'] as List).cast<Map<String, dynamic>>()) {
      test('merge value: ${c['name']}', () {
        expect(jsonDecode(jsonEncode(runStripMergeValueCase(c))), c['expect']);
      });
    }
    for (final c
        in (table['documentCases'] as List).cast<Map<String, dynamic>>()) {
      test('merge document: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(runStripMergeDocumentCase(c, model, schema))),
          c['expect'],
        );
      });
    }
  });

  // Read, not generated: these two files are not written by UPDATE_CORPUS.
  // The review notation in the YAML form behaves as in the Markdown rendition:
  // every operation, and a team round's merge, gives the same rendition
  // whichever form it ran on (SOM §11.9, §12).
  group(
    'review_form_cases.json (review in the YAML form and the rendition)',
    () {
      final table = update
          ? reviewFormCases
          : jsonDecode(read('review_form_cases.json')) as Map<String, dynamic>;
      for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
        test('review form: ${c['name']}', () {
          final got =
              jsonDecode(jsonEncode(_runReviewFormCase(model, tree, c)))
                  as Map<String, dynamic>;
          expect(got['sameAsMarkdown'], isTrue, reason: 'YAML and Markdown');
          expect(got, c['expect']);
        });
      }
    },
  );

  group('team_annotation_cases.json (team reviews, SOM §11.9.8)', () {
    final table =
        jsonDecode(read('team_annotation_cases.json')) as Map<String, dynamic>;
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('team annotations: ${c['name']}', () {
        expect(
          jsonDecode(
            jsonEncode(_runAnnotationCase(model, tree, c, team: true)),
          ),
          c['expect'],
        );
      });
    }
    for (final c
        in (table['validationCases'] as List).cast<Map<String, dynamic>>()) {
      test('team validation: ${c['name']}', () {
        final d = SpecDocument()..loadJson(c['state'] as Map);
        final errs = [
          for (final e in validateDocument(model, d))
            {'path': e.path, 'code': e.code.name},
        ];
        expect(errs, c['errors']);
      });
    }
  });

  group('review_merge_cases.json (merging reviewed copies, SOM §11.9.9)', () {
    final table =
        jsonDecode(read('review_merge_cases.json')) as Map<String, dynamic>;
    final models = {
      'demo': model,
      'som': SpecModel.fromJson(
        jsonDecode(
              File(
                '${Directory.current.path}/../tom_som_dart_v0/meta/'
                'spec_model.meta.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>,
      ),
    };
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('review merge: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(_runReviewMergeCase(models, c))),
          c['expect'],
        );
      });
    }
  });

  // Decision tspubnondart20 (a): the TypeScript typed-value reading is the
  // canonical one. A case without a `num` key is not checked for num (a whole
  // value written as a double has no language-neutral num reading).
  group('typed_value_cases.json (reading typed values)', () {
    final table =
        jsonDecode(read('typed_value_cases.json')) as Map<String, dynamic>;
    String? readAs<T extends Object>(
      T? Function(String?) parse,
      String Function(T?) format,
      String input,
    ) {
      final v = parse(input);
      return v == null ? null : format(v);
    }

    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      final input = c['input'] as String;
      test('typed values: ${jsonEncode(input)}', () {
        final got = <String, dynamic>{
          'input': input,
          'int': readAs<int>(somParseInt, somFormatInt, input),
          'double': readAs<double>(somParseDouble, somFormatDouble, input),
          'readable': {
            'int': somTypedTextReadable('int', input),
            'double': somTypedTextReadable('double', input),
            'num': somTypedTextReadable('num?', input),
          },
        };
        if (c.containsKey('num')) {
          got['num'] = readAs<num>(somParseNum, somFormatNum, input);
        }
        expect(got, c);
      });
    }
  });

  // tom_specs yamlstrict1: the YAML reader reads every line of a text or
  // refuses it; it never skips a line it cannot place. Dart reads with
  // package:yaml, whose refusal names the line where its scanner notices the
  // problem (the line itself is pinned by each runtime's own test).
  group('yaml_reader_cases.json (the YAML reader reads every line)', () {
    final table =
        jsonDecode(read('yaml_reader_cases.json')) as Map<String, dynamic>;
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('yaml reader: ${c['name']}', () {
        final text = c['text'] as String;
        final expected = c['expect'] as Map<String, dynamic>;
        Object? read() => switch (c['kind']) {
          'parse' => text.trim().isEmpty ? <String, Object?>{} : loadYaml(text),
          'decode' => SpecDocumentYaml.decode(text, tree).document,
          final k => throw ArgumentError('unknown kind $k'),
        };
        if (expected['refused'] == true) {
          expect(
            read,
            throwsA(
              anyOf(isA<YamlException>(), isA<SpecYamlFormatException>()),
            ),
          );
        } else {
          expect(jsonDecode(jsonEncode(read())), expected['value']);
        }
      });
    }
  });

  group('assembly_cases.json (assembling a document from fragments)', () {
    final table = update
        ? assemblyCases
        : jsonDecode(read('assembly_cases.json')) as Map<String, dynamic>;
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('assembly: ${c['name']}', () {
        expect(jsonDecode(jsonEncode(_runAssemblyCase(c))), c['expect']);
      });
    }
  });

  group('codespecs_gate_cases.json (the Stage-A gate, A1–A5)', () {
    final table = update
        ? codeSpecsGateCases
        : jsonDecode(read('codespecs_gate_cases.json')) as Map<String, dynamic>;
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('gate: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(_runGateCase(table, c, meta))),
          c['expect'],
        );
      });
    }
  });

  group(
    'codespecs_record_cases.json (reading extracts and the gate record)',
    () {
      final table = update
          ? codeSpecsRecordCases
          : jsonDecode(read('codespecs_record_cases.json'))
                as Map<String, dynamic>;
      final extractTable = update
          ? codeSpecsExtractCases
          : jsonDecode(read('codespecs_extract_cases.json'))
                as Map<String, dynamic>;
      final catalog = CodeSpecsAreaCatalog.fromJson(
        (extractTable['catalog'] as Map).cast<String, dynamic>(),
      );

      test('the committed table is what this runtime computes', () {
        final got = jsonDecode(jsonEncode(_codeSpecsRecordCases(extractTable)));
        expect(got, table);
      });

      for (final c in (table['extractReads'] as List).cast<Map>()) {
        test('extract read: ${c['source']}', () {
          final x = CodeSpecsExtract.fromYaml(
            c['yaml'] as String,
            source: c['source'] as String,
          );
          expect(_extractSummary(x), c['expect']);
          expect(x.toYaml(), c['yaml'], reason: 'the read is byte-stable');
        });
      }
      test('extract read: a minimal hand-written file', () {
        final c = table['extractMinimal'] as Map;
        final x = CodeSpecsExtract.fromYaml(
          c['yaml'] as String,
          source: c['source'] as String,
        );
        expect(_extractSummary(x), c['expect']);
      });
      for (final c in (table['extractErrors'] as List).cast<Map>()) {
        test('extract error: ${c['name']}', () {
          expect(
            () => CodeSpecsExtract.fromYaml(
              c['yaml'] as String,
              source: c['source'] as String,
            ),
            throwsA(
              isA<CodeSpecsRecordError>().having(
                (e) => e.message,
                'message',
                contains(c['messageContains'] as String),
              ),
            ),
          );
        });
      }
      for (final c in (table['gateRecords'] as List).cast<Map>()) {
        test('gate record: ${c['name']}', () {
          final g = CodeSpecsGateRecord.fromYaml(c['yaml'] as String);
          expect(_gateSummary(g), c['expect']);
          expect(g.toYaml(), c['yaml']);
          g.checkAgainst(catalog);
        });
      }
      for (final c in (table['gateWrites'] as List).cast<Map>()) {
        test('gate write: ${c['name']}', () {
          var g = CodeSpecsGateRecord([
            for (final v in (c['verdicts'] as List).cast<Map>()) _gateEntry(v),
          ]);
          expect(g.toYaml(), c['yaml']);
          final then = c['then'] as Map?;
          if (then != null) {
            g = g.withVerdict(_gateEntry(then));
            expect(g.toYaml(), c['thenYaml']);
          }
        });
      }
      for (final c in (table['gateErrors'] as List).cast<Map>()) {
        test('gate error: ${c['name']}', () {
          void act() {
            final g = CodeSpecsGateRecord.fromYaml(c['yaml'] as String);
            if (c['againstCatalog'] == true) g.checkAgainst(catalog);
          }

          expect(
            act,
            throwsA(
              isA<CodeSpecsRecordError>().having(
                (e) => e.message,
                'message',
                contains(c['messageContains'] as String),
              ),
            ),
          );
        });
      }
      for (final c in (table['scopeCases'] as List).cast<Map>()) {
        test('scope: ${c['name']}', () {
          final files = {
            for (final f in (c['files'] as List).cast<List>())
              f[0] as String: f[1] as String,
          };
          final want = (c['expect'] as Map).cast<String, dynamic>();
          if (want.containsKey('error')) {
            expect(
              () => CodeSpecsExtractSet.fromFiles(files),
              throwsA(
                isA<CodeSpecsRecordError>().having(
                  (e) => e.message,
                  'message',
                  contains(want['error'] as String),
                ),
              ),
            );
            return;
          }
          expect(_scopeSummary(CodeSpecsExtractSet.fromFiles(files)), want);
        });
      }
    },
  );

  group('codespecs_extract_cases.json (the Phase-4 extract generator)', () {
    // Declared, not deferred: the error and root cases need one test each at
    // declaration time. Under UPDATE_CORPUS the committed file is whatever the
    // last run left — it may not exist, and when a case is added it is stale by
    // definition — so the freshly built table stands in for that one run; the
    // ordinary run that follows is what verifies the committed file.
    final onDisk = File('${corpusDir.path}/codespecs_extract_cases.json');
    final table = update
        ? codeSpecsExtractCases
        : jsonDecode(onDisk.readAsStringSync()) as Map<String, dynamic>;

    final extractor = CodeSpecsExtractor(
      model: model,
      document: doc,
      catalog: CodeSpecsAreaCatalog.fromJson(
        (table['catalog'] as Map).cast<String, dynamic>(),
      ),
    );

    test('the routing verdicts reproduce the committed diagnostic', () {
      final got = [
        for (final r in extractor.routings())
          {
            'path': r.path,
            'className': r.className,
            'verdict': r.verdict.name,
            'values': r.values,
            'note': r.note,
            'declaredAt': r.declaredAt,
          },
      ];
      expect(got, table['routings']);
    });

    test('the extracts reproduce the committed goldens byte for byte', () {
      final got = [
        for (final x in extractor.extractAll())
          {
            'area': x.area.code,
            'canonicalId': x.area.canonicalId,
            'part': x.area.kindValue,
            'documentRoot': x.documentRoot,
            'fileStem': x.fileStem,
            'projects': x.projects,
            'citableParts': x.citableParts,
            'entries': [
              for (final e in x.entries)
                {
                  'sectionId': e.sectionId,
                  'headline': e.headline,
                  'instanceId': e.instanceId,
                  'path': e.path,
                  'className': e.className,
                  'fieldName': e.fieldName,
                  'formField': e.formField,
                  'routedBy': e.routedBy,
                  'routedAt': e.routedAt,
                  'routingNote': e.routingNote,
                  'units': e.units,
                  'value': e.value,
                },
            ],
            'yaml': x.toYaml(),
            'markdown': x.toMarkdown(),
          },
      ];
      expect(got, table['extracts']);
    });

    test('every emitted value occurs verbatim in the source document', () {
      // The guard `codespecs_derivation_contract.md` §2.8 C1 rests on, carried
      // in the corpus rather than left to each port's own conscience: the
      // generator may copy and index, it may not compose. Membership, not
      // substring — that is what makes "verbatim" mean verbatim rather than
      // "derived from".
      final stored = <String>{
        ...(state['content'] as Map).values.cast<String>(),
        for (final section in (state['forms'] as Map).values)
          ...(section as Map).values.cast<String>(),
      };
      expect(stored, isNotEmpty);
      for (final x
          in (table['extracts'] as List).cast<Map<String, dynamic>>()) {
        for (final e in (x['entries'] as List).cast<Map<String, dynamic>>()) {
          expect(
            stored,
            contains(e['value']),
            reason:
                '${x['area']} ${e['path']} was not copied from the '
                'document',
          );
        }
      }
    });

    test('a @FollowUpKind subtree contributes to no extract', () {
      // `Control` is populated, and populated distinctively, so its absence
      // cannot be an accident of an empty section.
      final emitted = <String>[
        for (final x
            in (table['extracts'] as List).cast<Map<String, dynamic>>())
          for (final e in (x['entries'] as List).cast<Map<String, dynamic>>())
            e['value'] as String,
      ];
      expect(emitted, isNot(contains('Controlled summary')));
      expect(emitted, isNot(contains('ctrl-owner')));
      // …and neither does a @NoArtifact section's own leaf.
      expect(emitted, isNot(contains('alice')));
    });

    for (final raw
        in (table['errorCases'] as List).cast<Map<String, dynamic>>()) {
      final c = raw;
      test(c['name'] as String, () {
        final errModel = SpecModel.fromJson(
          (c['model'] as Map).cast<String, dynamic>(),
        );
        // The error case carries its own model and state rather than mutating
        // the shared fixture: `model.meta.json` is a VALID model by
        // construction (`tom_specs_model_rules.md` §10.2 `ROUTE-TOTAL` holds over it), and a port in a
        // language without cheap structural editing should not have to break it
        // to run this case. `state` is the ordinary `state.json` shape, so
        // every runtime already has the loader.
        final errDoc = SpecDocument()
          ..loadJson((c['state'] as Map).cast<String, dynamic>());
        final errExtractor = CodeSpecsExtractor(
          model: errModel,
          document: errDoc,
          catalog: CodeSpecsAreaCatalog.fromJson(
            (table['catalog'] as Map).cast<String, dynamic>(),
          ),
        );
        final want = (c['expect'] as Map).cast<String, dynamic>();
        expect(
          () => errExtractor.extractAll(),
          throwsA(
            isA<CodeSpecsExtractError>()
                .having((e) => e.path, 'path', want['path'])
                .having((e) => e.className, 'className', want['className'])
                .having(
                  (e) => e.message,
                  'message',
                  contains(want['messageContains']),
                ),
          ),
        );
        expect(
          errExtractor
              .routings()
              .where((r) => r.path == want['path'])
              .map((r) => r.verdict.name),
          [want['routingVerdict']],
        );
      });
    }

    // A hand-edited catalogue row with a missing or non-numeric number must
    // fail naming the row, never load as 0 or NaN — every runtime pins the
    // same message fragment, so the row label is part of the contract.
    for (final c
        in (table['catalogErrorCases'] as List).cast<Map<String, dynamic>>()) {
      test(c['name'] as String, () {
        final want = (c['expect'] as Map)['messageContains'] as String;
        expect(
          () => CodeSpecsAreaCatalog.fromJson(
            (c['catalog'] as Map).cast<String, dynamic>(),
          ),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains(want),
            ),
          ),
        );
      });
    }

    test('the catalogue\'s authoring steps read back as committed', () {
      final catalogJson = (table['catalog'] as Map).cast<String, dynamic>();
      final got = jsonDecode(jsonEncode(_codeSpecsStepCases(catalogJson)));
      expect(got, table['stepCases']);
    });

    for (final c in (table['rootCases'] as List).cast<Map<String, dynamic>>()) {
      test('root scoping: ${c['name']}', () {
        final catalog = CodeSpecsAreaCatalog.fromJson(
          (table['catalog'] as Map).cast<String, dynamic>(),
        );
        final rootModel = SpecModel.fromJson(
          (c['model'] as Map).cast<String, dynamic>(),
        );
        final rootDoc = SpecDocument()
          ..loadJson((c['state'] as Map).cast<String, dynamic>());
        final want = (c['expect'] as Map).cast<String, dynamic>();
        CodeSpecsExtractor build() => CodeSpecsExtractor(
          model: rootModel,
          document: rootDoc,
          catalog: catalog,
          rootType: c['rootType'] as String?,
        );
        if (want['fails'] == true) {
          expect(
            build,
            throwsA(
              isA<CodeSpecsExtractError>()
                  .having((e) => e.path, 'path', want['path'])
                  .having((e) => e.className, 'className', want['className'])
                  .having(
                    (e) => e.message,
                    'message',
                    contains(want['messageContains']),
                  ),
            ),
          );
          return;
        }
        final x = build();
        expect(x.root.type, want['root']);
        expect([
          for (final r in x.routings()) r.verdict.name,
        ], want['routingVerdicts']);
        final extracts = x.extractAll();
        expect(extracts.first.documentRoot, want['documentRoot']);
        expect([
          for (final e in extracts) ...e.entries.map((n) => n.path),
        ], want['paths']);
      });
    }
  });

  test('cursor script replays with the committed results', () {
    final steps = (jsonDecode(read('cursor_cases.json')) as List)
        .cast<Map<String, dynamic>>();
    final d = _buildDocument();
    final engine = SpecQueryEngine(model: model, document: d);
    SpecQueryCursor? cursor;
    for (final s in steps) {
      switch (s['op']) {
        case 'open':
          cursor = engine.query(
            _queryFromJson((s['query'] as Map).cast<String, dynamic>()),
          );
        case 'count':
          expect(cursor!.count, s['expect'], reason: 'cursor count');
        case 'take':
          expect(
            cursor!.take(s['n'] as int).map((m) => m.path).toList(),
            s['expect'],
            reason: 'cursor take ${s['n']}',
          );
        case 'next':
          expect(cursor!.next()?.path, s['expect'], reason: 'cursor next');
        case 'toList':
          expect(
            cursor!.toList().map((m) => m.path).toList(),
            s['expect'],
            reason: 'cursor toList',
          );
        case 'removeListItem':
          d.removeListItem(s['itemPath'] as String);
        default:
          fail('unknown cursor op ${s['op']}');
      }
    }
  });

  test('node_creation_cases.json reproduces every gate decision', () {
    final cases = (jsonDecode(read('node_creation_cases.json')) as List)
        .cast<Map<String, dynamic>>();
    for (final c in cases) {
      final d = _buildDocument();
      final err = checkAddNode(
        model,
        d,
        c['parentPath'] as String,
        c['childSegment'] as String,
        itemId: c['itemId'] as String?,
      );
      expect(err == null, c['accepted'], reason: 'accepted ${c['name']}');
      if (err != null) {
        expect(err.code.name, c['code'], reason: 'code ${c['name']}');
        expect(err.parentPath, c['parentPath']);
        expect(err.childSegment, c['childSegment']);
      }
    }
  });

  test('node-creation script replays with the committed results', () {
    final steps = (jsonDecode(read('node_creation_script.json')) as List)
        .cast<Map<String, dynamic>>();
    final d = _buildDocument();
    final creator = SpecNodeCreator(model, d);
    for (final s in steps) {
      switch (s['op']) {
        case 'add':
          final path = creator.add(
            s['parentPath'] as String,
            s['childSegment'] as String,
            itemId: s['itemId'] as String?,
            date: DateTime(2026, s['month'] as int, s['day'] as int),
          );
          expect(
            path,
            s['expectPath'],
            reason: 'add ${s['parentPath']}/${s['childSegment']}',
          );
          expect(
            d.itemSectionId(path),
            s['expectId'],
            reason: 'add id ${s['parentPath']}/${s['childSegment']}',
          );
        case 'addThrows':
          expect(
            () => creator.add(
              s['parentPath'] as String,
              s['childSegment'] as String,
              itemId: s['itemId'] as String?,
              date: DateTime(2026, 3, 4),
            ),
            throwsA(
              isA<SpecCreationError>().having(
                (e) => e.code.name,
                'code',
                s['expectCode'],
              ),
            ),
            reason: 'addThrows ${s['parentPath']}/${s['childSegment']}',
          );
        case 'finalState':
          expect(d.toJson(), s['expect'], reason: 'final document state');
        default:
          fail('unknown node-creation op ${s['op']}');
      }
    }
  });

  group('impact_walk_cases.json (the impact walk of the change mode)', () {
    final table =
        jsonDecode(read('impact_walk_cases.json')) as Map<String, dynamic>;
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      final got = _runImpactWalkCase(read, c);
      final expected = c['expect'] as Map<String, dynamic>;
      for (final key in ['walk', 'level', 'documentFiles', 'markdown']) {
        test('impactWalk: ${c['name']}: $key', () {
          expect(jsonDecode(jsonEncode(got[key])), expected[key]);
        });
      }
    }
  });

  group('generation_unit_cases.json (the generation-unit register)', () {
    final table =
        jsonDecode(read('generation_unit_cases.json')) as Map<String, dynamic>;
    test('standardEmitters', () {
      expect(kSpecStandardEmitters, table['standardEmitters']);
    });
    final areas = (table['areas'] as List).cast<String>();
    for (final c in (table['cases'] as List).cast<Map<String, dynamic>>()) {
      test('generationUnits: ${c['name']}', () {
        expect(
          jsonDecode(jsonEncode(_runGenerationUnitCase(model, areas, c))),
          c['expect'],
        );
      });
    }
  });

  // `UPDATE_EMBEDDED=1` rewrites this tier's files alone.
  _embeddedGroup(
    corpusDir,
    update || Platform.environment['UPDATE_EMBEDDED'] == '1',
  );

  // `UPDATE_RELEASE=1` rewrites this tier's files alone.
  _releaseGroup(
    corpusDir,
    update || Platform.environment['UPDATE_RELEASE'] == '1',
  );

  // `UPDATE_CHANGE_MARKS=1` rewrites this tier's files alone.
  _changeMarksGroup(
    corpusDir,
    update || Platform.environment['UPDATE_CHANGE_MARKS'] == '1',
  );

  // `UPDATE_RELEASE_FOLDER=1` rewrites this tier's files alone.
  _releaseFolderGroup(
    corpusDir,
    update || Platform.environment['UPDATE_RELEASE_FOLDER'] == '1',
  );

  // `UPDATE_ROUND_END=1` rewrites this tier's files alone.
  _roundEndGroup(
    corpusDir,
    update || Platform.environment['UPDATE_ROUND_END'] == '1',
  );

  // `UPDATE_SECTION_HISTORY=1` rewrites this tier's files alone.
  _sectionHistoryGroup(
    corpusDir,
    update || Platform.environment['UPDATE_SECTION_HISTORY'] == '1',
  );

  // `UPDATE_DIFF=1` rewrites this tier's files alone.
  _diffGroup(corpusDir, update || Platform.environment['UPDATE_DIFF'] == '1');

  // `UPDATE_IMPACT_SET=1` rewrites this tier's files alone.
  _impactSetGroup(
    corpusDir,
    update || Platform.environment['UPDATE_IMPACT_SET'] == '1',
  );

  // `UPDATE_RELEASE_REPORT=1` rewrites this tier's files alone.
  _releaseReportGroup(
    corpusDir,
    update || Platform.environment['UPDATE_RELEASE_REPORT'] == '1',
  );

  // `UPDATE_CHANGE_SET=1` rewrites this tier's files alone.
  _changeSetGroup(
    corpusDir,
    update || Platform.environment['UPDATE_CHANGE_SET'] == '1',
  );

  // `UPDATE_THREE_WAY_MERGE=1` rewrites this tier's files alone.
  _threeWayMergeGroup(
    corpusDir,
    update || Platform.environment['UPDATE_THREE_WAY_MERGE'] == '1',
  );

  // `UPDATE_TAKE_IN=1` rewrites this tier's files alone.
  _takeInGroup(
    corpusDir,
    update || Platform.environment['UPDATE_TAKE_IN'] == '1',
  );
  // `UPDATE_REPLAY=1` rewrites this tier's files alone.
  _replayGroup(
    corpusDir,
    update || Platform.environment['UPDATE_REPLAY'] == '1',
  );
  // `UPDATE_SYNC_CHECK=1` rewrites this tier's files alone.
  _syncCheckGroup(
    corpusDir,
    update || Platform.environment['UPDATE_SYNC_CHECK'] == '1',
  );
  // `UPDATE_CONSOLIDATE=1` rewrites this tier's files alone.
  _consolidateGroup(
    corpusDir,
    update || Platform.environment['UPDATE_CONSOLIDATE'] == '1',
  );
  // `UPDATE_DEP_CHECK=1` rewrites this tier's files alone.
  _depCheckGroup(
    corpusDir,
    update || Platform.environment['UPDATE_DEP_CHECK'] == '1',
  );
  // `UPDATE_DEP_UPDATE=1` rewrites this tier's files alone.
  _depUpdateGroup(
    corpusDir,
    update || Platform.environment['UPDATE_DEP_UPDATE'] == '1',
  );
  // `UPDATE_CANDIDATES_SYNC=1` rewrites this tier's files alone.
  _candidatesSyncGroup(
    corpusDir,
    update || Platform.environment['UPDATE_CANDIDATES_SYNC'] == '1',
  );
  // `UPDATE_MAJOR_BASELINE=1` rewrites this tier's files alone.
  _majorBaselineGroup(
    corpusDir,
    update || Platform.environment['UPDATE_MAJOR_BASELINE'] == '1',
  );
  // `UPDATE_CLARIFICATION=1` rewrites this tier's files alone.
  _clarificationGroup(
    corpusDir,
    update || Platform.environment['UPDATE_CLARIFICATION'] == '1',
  );
  // `UPDATE_RELEASE_VIEWS=1` rewrites this tier's files alone.
  _releaseViewsGroup(
    corpusDir,
    update || Platform.environment['UPDATE_RELEASE_VIEWS'] == '1',
  );
  // `UPDATE_DEFECT_CRITERIA=1` rewrites this tier's files alone.
  _defectCriteriaGroup(
    corpusDir,
    update || Platform.environment['UPDATE_DEFECT_CRITERIA'] == '1',
  );
  _sectionExtractGroup(
    corpusDir,
    update || Platform.environment['UPDATE_SECTION_EXTRACT'] == '1',
  );
}

/// `section_extract_cases.json` (the interface extract across the documents
/// of a set, tom_specs rcyfin2): the model, the document and the case file
/// the builder writes (`UPDATE_CORPUS=1`, or `UPDATE_SECTION_EXTRACT=1` for
/// this tier alone), every case replayed to its `expect`.
void _sectionExtractGroup(Directory corpusDir, bool update) {
  group('section_extract_cases.json (the extract across documents)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/section_extract_cases.json');

    setUpAll(() {
      if (!update) return;
      for (final MapEntry(:key, :value)
          in sectionExtractCorpusFiles().entries) {
        File('$corpus/$key')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(value);
      }
      file.writeAsStringSync(releaseJsonFile(buildSectionExtractCases(corpus)));
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the model and the document are the builder\'s', () {
      for (final MapEntry(:key, :value)
          in sectionExtractCorpusFiles().entries) {
        expect(File('$corpus/$key').readAsStringSync(), value, reason: key);
      }
    });

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(sectionExtractCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = sectionExtractContext(corpus);
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runSectionExtractCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('a case takes an entry from another document', () {
      expect(
        onDisk().any(
          (c) => ((c['expect'] as Map)['fragments'] as List).isNotEmpty,
        ),
        isTrue,
      );
    });
  });
}

/// `defect_criteria_cases.json` (the document side of the defect tools):
/// the model, the document and the case file the builder writes
/// (`UPDATE_CORPUS=1`, or `UPDATE_DEFECT_CRITERIA=1` for this tier alone),
/// every case replayed to its `expect`, every criterion list kind covered,
/// and the log equal to `golden/defect_criteria/dart.log` (the TypeScript
/// runtime writes `typescript.log`, which must equal it).
void _defectCriteriaGroup(Directory corpusDir, bool update) {
  group('defect_criteria_cases.json (criteria and clarifications)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/defect_criteria_cases.json');
    final golden = File('$corpus/../golden/defect_criteria/dart.log');

    setUpAll(() {
      if (!update) return;
      for (final MapEntry(:key, :value)
          in defectCriteriaCorpusFiles().entries) {
        File('$corpus/$key')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(value);
      }
      final cases = buildDefectCriteriaCases(DefectCriteriaCaseContext(corpus));
      file.writeAsStringSync(defectCriteriaJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          defectCriteriaLog(
            (cases['cases'] as List).cast<Map<String, dynamic>>(),
          ),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the model and the document are the builder\'s', () {
      for (final MapEntry(:key, :value)
          in defectCriteriaCorpusFiles().entries) {
        expect(File('$corpus/$key').readAsStringSync(), value, reason: key);
      }
    });

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(defectCriteriaCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = DefectCriteriaCaseContext(corpus);
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runDefectCriteriaCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every criterion list kind has a case', () {
      final kinds = {
        for (final c in onDisk())
          for (final x
              in ((c['expect'] as Map)['criteria'] as List).cast<Map>())
            x['kind'],
      };
      expect(kinds, kCriterionLists.values.toSet());
    });

    test('the log is golden/defect_criteria/dart.log', () {
      expect(defectCriteriaLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `release_views_cases.json` (the release view filter and the trace): the
/// model, the document and the case file the builder writes
/// (`UPDATE_CORPUS=1`, or `UPDATE_RELEASE_VIEWS=1` for this tier alone),
/// every case replayed to its `expect`, every view state and trace state
/// covered, and the log equal to `golden/release_views/dart.log` (the
/// TypeScript runtime writes `typescript.log`, which must equal it).
void _releaseViewsGroup(Directory corpusDir, bool update) {
  group('release_views_cases.json (release views and traces)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/release_views_cases.json');
    final golden = File('$corpus/../golden/release_views/dart.log');

    setUpAll(() {
      if (!update) return;
      for (final MapEntry(:key, :value) in releaseViewsCorpusFiles().entries) {
        File('$corpus/$key')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(value);
      }
      final cases = buildReleaseViewsCases(ReleaseViewsCaseContext(corpus));
      file.writeAsStringSync(releaseViewsJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          releaseViewsLog(
            (cases['cases'] as List).cast<Map<String, dynamic>>(),
          ),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the model and the document are the builder\'s', () {
      for (final MapEntry(:key, :value) in releaseViewsCorpusFiles().entries) {
        expect(File('$corpus/$key').readAsStringSync(), value, reason: key);
      }
    });

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(releaseViewsCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = ReleaseViewsCaseContext(corpus);
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runReleaseViewsCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every view state and trace state has a case', () {
      final views = {
        for (final c in onDisk())
          if (c['kind'] == 'view')
            for (final i in ((c['expect'] as Map)['items'] as List).cast<Map>())
              i['state'],
      };
      expect(views, {for (final s in SpecReleaseViewState.values) s.name});
      final traces = {
        for (final c in onDisk())
          if (c['kind'] == 'trace')
            ...((c['expect'] as Map)['strip'] as Map).values,
      };
      expect(traces, {for (final s in SpecTraceState.values) s.name});
    });

    test('the log is golden/release_views/dart.log', () {
      expect(releaseViewsLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `major_baseline_cases.json` (the history reset at a major,
/// `tom_specs_release_cycles.md` §RCY-MAJ): the model, the two documents and
/// the case file the builder writes (`UPDATE_CORPUS=1`, or
/// `UPDATE_MAJOR_BASELINE=1` for this tier alone), every case replayed to its
/// `expect`, every refusal code covered, and the log equal to
/// `golden/major_baseline/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _majorBaselineGroup(Directory corpusDir, bool update) {
  group('major_baseline_cases.json (the history reset at a major)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/major_baseline_cases.json');
    final golden = File('$corpus/../golden/major_baseline/dart.log');

    setUpAll(() {
      if (!update) return;
      for (final MapEntry(:key, :value) in majorBaselineCorpusFiles().entries) {
        File('$corpus/$key')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(value);
      }
      final cases = buildMajorBaselineCases(MajorBaselineCaseContext(corpus));
      file.writeAsStringSync(majorBaselineJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          majorBaselineLog(
            (cases['cases'] as List).cast<Map<String, dynamic>>(),
          ),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the model and the documents are the builder\'s', () {
      for (final MapEntry(:key, :value) in majorBaselineCorpusFiles().entries) {
        expect(File('$corpus/$key').readAsStringSync(), value, reason: key);
      }
    });

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(majorBaselineCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = MajorBaselineCaseContext(corpus);
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runMajorBaselineCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every refusal code and status has a case', () {
      final codes = {
        for (final c in onDisk())
          if ((c['expect'] as Map)['refused'] case final Map r) r['code'],
      };
      expect(codes, {
        for (final c in SpecMajorBaselineRefusalCode.values) c.name,
      });
      final statuses = {
        for (final c in onDisk())
          for (final d
              in ((c['expect'] as Map)['documents'] as List? ?? const [])
                  .cast<Map>())
            d['status'],
      };
      expect(statuses, {for (final s in SpecBaselineStatus.values) s.name});
    });

    test('the log is golden/major_baseline/dart.log', () {
      expect(majorBaselineLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `clarification_cases.json` (the clarification merge at a major,
/// `tom_specs_release_cycles.md` §RCY-DEF-MRG), over the history reset's model
/// and documents: the case file the builder writes (`UPDATE_CORPUS=1`, or
/// `UPDATE_CLARIFICATION=1` for this tier alone), every case replayed to its
/// `expect`, every finding code and outcome covered, and the log equal to
/// `golden/clarification/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _clarificationGroup(Directory corpusDir, bool update) {
  group('clarification_cases.json (the clarification merge)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/clarification_cases.json');
    final golden = File('$corpus/../golden/clarification/dart.log');

    setUpAll(() {
      if (!update) return;
      final cases = buildClarificationCases(MajorBaselineCaseContext(corpus));
      file.writeAsStringSync(majorBaselineJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          clarificationLog(
            (cases['cases'] as List).cast<Map<String, dynamic>>(),
          ),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(clarificationCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = MajorBaselineCaseContext(corpus);
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runClarificationCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every finding code and outcome has a case', () {
      final checks = [
        for (final c in onDisk())
          if ((c['expect'] as Map)['check'] case final Map k) k,
      ];
      expect(
        {
          for (final k in checks)
            for (final f in (k['findings'] as List).cast<Map>()) f['code'],
        },
        {for (final c in SpecClarificationFindingCode.values) c.name},
      );
      expect(
        {
          for (final k in checks)
            for (final o in (k['clarifications'] as List).cast<Map>())
              o['outcome'],
        },
        {for (final o in SpecClarificationOutcome.values) o.name},
      );
    });

    test('the log is golden/clarification/dart.log', () {
      expect(clarificationLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `consolidate_cases.json` (the consolidation of a major,
/// `tom_specs_release_cycles.md` §RCY-PRM-DLV): the case file the builder
/// writes (`UPDATE_CORPUS=1`, or `UPDATE_CONSOLIDATE=1` for this tier alone)
/// over the release tier's model and documents, every case replayed to its
/// `expect`, every finding code covered, and the log equal to
/// `golden/consolidate/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _consolidateGroup(Directory corpusDir, bool update) {
  group('consolidate_cases.json (the consolidation of a major)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/consolidate_cases.json');
    final golden = File('$corpus/../golden/consolidate/dart.log');
    ReleaseCaseContext context() => ReleaseCaseContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/release.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      final cases = buildConsolidateCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          consolidateLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(consolidateCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runConsolidateCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every finding code has a case', () {
      final codes = {
        for (final c in onDisk())
          for (final f
              in ((c['expect'] as Map)['findings'] as List).cast<Map>())
            f['code'],
      };
      expect(codes, {
        for (final c in SpecConsolidationFindingCode.values) c.name,
      });
    });

    test('the log is golden/consolidate/dart.log', () {
      expect(consolidateLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `dep_check_cases.json` (the dependency double check, `tomspecs
/// :spec-dep-check`): the model, the integration specification and the case
/// file the builder writes (`UPDATE_CORPUS=1`, or `UPDATE_DEP_CHECK=1` for this
/// tier alone) over the release tier's Blueprint and `PRM`, every case
/// replayed to its `expect`, every finding code covered, and the log equal to
/// `golden/dep_check/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _depCheckGroup(Directory corpusDir, bool update) {
  group('dep_check_cases.json (the dependency double check)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/dep_check_cases.json');
    final golden = File('$corpus/../golden/dep_check/dart.log');
    ReleaseCaseContext context() => ReleaseCaseContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/$depCheckMetaFile').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      for (final MapEntry(:key, :value) in depCheckCorpusFiles().entries) {
        File('$corpus/$key')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(value);
      }
      final cases = buildDepCheckCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          depCheckLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the corpus files are the builder\'s', () {
      for (final MapEntry(:key, :value) in depCheckCorpusFiles().entries) {
        expect(File('$corpus/$key').readAsStringSync(), value, reason: key);
      }
    });

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(depCheckCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runDepCheckCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every finding code has a case that finds it', () {
      final codes = {
        for (final c in onDisk())
          for (final f
              in ((c['expect'] as Map)['findings'] as List).cast<Map>())
            f['code'],
      };
      expect(codes, {for (final c in SpecDepCheckCode.values) c.name});
    });

    test('the log is golden/dep_check/dart.log', () {
      expect(depCheckLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `dep_update_cases.json` (the dependency update, `tomspecs
/// :spec-dep-update`): the model, the `PRM` and the case file the builder
/// writes (`UPDATE_CORPUS=1`, or `UPDATE_DEP_UPDATE=1` for this tier alone)
/// over the dependency-check tier's Blueprint and integration specification,
/// every case replayed to its `expect`, every provider kind filed and every
/// proposal kind proposed, no change mark written, and the log equal to
/// `golden/dep_update/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _depUpdateGroup(Directory corpusDir, bool update) {
  group('dep_update_cases.json (the dependency update)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/dep_update_cases.json');
    final golden = File('$corpus/../golden/dep_update/dart.log');
    ReleaseCaseContext context() => ReleaseCaseContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/$depUpdateMetaFile').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      for (final MapEntry(:key, :value) in depUpdateCorpusFiles().entries) {
        File('$corpus/$key')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(value);
      }
      final cases = buildDepUpdateCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          depUpdateLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();
    List<Map> plans() => [
      for (final c in onDisk())
        if ((c['expect'] as Map)['plan'] != null)
          (c['expect'] as Map)['plan'] as Map,
    ];

    test('the corpus files are the builder\'s', () {
      for (final MapEntry(:key, :value) in depUpdateCorpusFiles().entries) {
        expect(File('$corpus/$key').readAsStringSync(), value, reason: key);
      }
    });

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(depUpdateCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runDepUpdateCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every provider kind is filed and every proposal kind proposed', () {
      final roles = {
        for (final p in plans())
          for (final c in (p['create'] as List).cast<Map>()) c['role'],
      };
      expect(
        roles,
        containsAll([
          'candidate',
          'group',
          'change',
          'pullRequest',
          'recheck',
          'negotiation',
          'watch',
          'request',
        ]),
      );
      final places = {
        for (final p in plans())
          for (final c in (p['place'] as List).cast<Map>()) c['kind'],
      };
      expect(places, {'candidatesGroup', 'questMaster'});
      final kinds = {
        for (final p in plans())
          for (final c in (p['proposals'] as List).cast<Map>()) c['kind'],
      };
      expect(kinds, {for (final k in SpecDepProposalKind.values) k.name});
    });

    test('every derived state is reached and no change mark is written', () {
      final states = <Object?>{};
      for (final c in onDisk()) {
        final e = c['expect'] as Map;
        final text = '${e['depch'] ?? ''}';
        expect(text, isNot(contains('{++')), reason: '${c['name']}');
        expect(text, isNot(contains('{~~')), reason: '${c['name']}');
        for (final w
            in ((e['plan'] as Map?)?['prmWrites'] as List? ?? const [])
                .cast<Map>()) {
          if (w['field'] == 'spec.state') states.add(w['new']);
        }
      }
      for (final c in onDisk()) {
        final text = '${(c['expect'] as Map)['depch'] ?? ''}';
        for (final m in RegExp(r'state: ([a-z-]+)').allMatches(text)) {
          states.add(m.group(1));
        }
      }
      expect(states, containsAll(kDepEntryStates));
    });

    test('the log is golden/dep_update/dart.log', () {
      expect(depUpdateLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `candidates_sync_cases.json` (the specification's open scope in the
/// candidates group, `tomspecs :spec-candidates-sync`): the model, the
/// documents and the case file the builder writes (`UPDATE_CORPUS=1`, or
/// `UPDATE_CANDIDATES_SYNC=1` for this tier alone), every case replayed to
/// its `expect`, every plan list exercised, every plan levelling the group
/// (applied, a second run plans nothing), and the log equal to
/// `golden/candidates_sync/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _candidatesSyncGroup(Directory corpusDir, bool update) {
  group('candidates_sync_cases.json (the candidates sync)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/candidates_sync_cases.json');
    final golden = File('$corpus/../golden/candidates_sync/dart.log');
    ReleaseCaseContext context() => ReleaseCaseContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/$candidatesSyncMetaFile').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      for (final MapEntry(:key, :value)
          in candidatesSyncCorpusFiles().entries) {
        File('$corpus/$key')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(value);
      }
      final cases = buildCandidatesSyncCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          candidatesSyncLog(
            (cases['cases'] as List).cast<Map<String, dynamic>>(),
          ),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();
    Map plan(String name) =>
        (onDisk().firstWhere((c) => c['name'] == name)['expect'] as Map)['plan']
            as Map;
    Iterable<Map> entries(String name, String list) =>
        (plan(name)[list] as List).cast<Map>();

    test('the corpus files are the builder\'s', () {
      for (final MapEntry(:key, :value)
          in candidatesSyncCorpusFiles().entries) {
        expect(File('$corpus/$key').readAsStringSync(), value, reason: key);
      }
    });

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(candidatesSyncCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runCandidatesSyncCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('the first sync makes the groups and the candidates', () {
      expect(
        [for (final g in entries('first-sync', 'ensureGroups')) g['key']],
        ['candidates', 'stage/STAGE-STAG-2', 'stage/STAGE-STAG-3', 'deferred'],
      );
      final created = {
        for (final c in entries('first-sync', 'create')) c['item']: c,
      };
      // Stage 1 is delivered, FPE-ITEM-5 delivered on its own, FPE-ITEM-6
      // in no stage; 1.1.0 is in work and delivers nothing yet.
      expect(created.keys, [
        'FPE-ITEM-2',
        'FPE-ITEM-3',
        'FPE-ITEM-4',
        'DFSCP-DEFE-1',
        'DFSCP-DEFE-2',
      ]);
      expect(created['FPE-ITEM-3']!['status'], 'blocked');
      expect(created['FPE-ITEM-3']!['blocked_by'], [
        'uamdep110_alma-audit-feed',
      ]);
      for (final c in created.values) {
        expect(c['category'], 'C');
        expect(c['product'], 'tom_uam');
        expect('${c['source']}', endsWith('#${c['item']}'));
        expect(c['processes'], [
          {'process': 'candidate', 'owner': 'tom_uam', 'status': 'accepted'},
        ]);
      }
      expect(plan('first-sync')['releases'], ['tom_uam@1.0.0']);
      expect(
        [for (final f in entries('first-sync', 'findings')) f['code']],
        ['unfiledDependency'],
      );
    });

    test('a second run on an unchanged specification plans nothing', () {
      for (final name in ['level', 'level-plain-members']) {
        final p = plan(name);
        for (final list in [
          'ensureGroups',
          'create',
          'update',
          'move',
          'cancel',
        ]) {
          expect(p[list], isEmpty, reason: '$name $list');
        }
      }
    });
    test('changed, moved, removed and delivered features', () {
      expect(
        [
          for (final u in entries('changed-feature', 'update'))
            [u['item'], ...(u['fields'] as Map).keys],
        ],
        [
          ['FPE-ITEM-2', 'title', 'description'],
        ],
      );
      expect(
        [
          for (final m in entries('moved-feature', 'move'))
            (m['item'], m['to']),
        ],
        [('FPE-ITEM-4', 'tom_uam/uamcand_stage-stage-stag-2')],
      );
      expect(
        [
          for (final x in entries('moved-feature', 'cancel'))
            (x['item'], x['kind']),
        ],
        [('STAGE-STAG-3', 'group')],
      );
      expect(
        [
          for (final x in entries('removed-feature', 'cancel'))
            (x['item'], x['note']),
        ],
        [
          (
            'FPE-ITEM-2',
            'Cancelled by the candidates sync: it was removed from the '
                'specification.',
          ),
        ],
      );
      expect(
        {
          for (final x in entries('delivered-feature', 'cancel'))
            x['item']: x['note'],
        },
        {
          'FPE-ITEM-4':
              'Cancelled by the candidates sync: it was delivered by '
              'tom_uam@1.0.0.',
          'STAGE-STAG-3':
              'Cancelled by the candidates sync: no open feature of '
              'STAGE-STAG-3 is left.',
        },
      );
    });

    test('a taken candidate or stage group is left alone', () {
      for (final name in ['taken-candidate', 'taken-stage-group']) {
        final p = plan(name);
        for (final list in [
          'ensureGroups',
          'create',
          'update',
          'move',
          'cancel',
        ]) {
          expect(p[list], isEmpty, reason: '$name $list');
        }
      }
    });

    test('blocked candidates follow their blocking todos', () {
      expect(
        [for (final u in entries('unblocked', 'update')) u['fields']],
        [
          {'blocked_by': <Object?>[], 'status': 'not-started'},
        ],
      );
      expect(
        [for (final u in entries('blocked-again', 'update')) u['fields']],
        [
          {
            'blocked_by': [
              'tom_core/coredep_alma-audit-api',
              'uamdep110_alma-audit-feed',
            ],
            'status': 'blocked',
          },
        ],
      );
    });

    test('applied, every plan levels the group', () {
      final ctx = context();
      for (final c in onDisk()) {
        final applied = applyCandidatesSyncPlan(
          (c['todos'] as List).cast<Map<String, Object?>>(),
          ((c['expect'] as Map)['plan'] as Map).cast<String, Object?>(),
        );
        final again =
            runCandidatesSyncCase({
                  ...c,
                  'todos': jsonDecode(jsonEncode(applied)),
                }, ctx)['plan']
                as Map<String, Object?>;
        for (final list in [
          'ensureGroups',
          'create',
          'update',
          'move',
          'cancel',
        ]) {
          expect(again[list], isEmpty, reason: '${c['name']} $list');
        }
      }
    });

    test('the log is golden/candidates_sync/dart.log', () {
      expect(candidatesSyncLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `sync_check_cases.json` (the cross-product check over shared sections,
/// `tom_specs_release_cycles.md` §RCY-SYN-CHK): the case file and the second
/// model version the builder writes (`UPDATE_CORPUS=1`, or
/// `UPDATE_SYNC_CHECK=1` for this tier alone) over the release tier's model
/// and Blueprint, every case replayed to its `expect`, every verdict
/// covered, and the log equal to `golden/sync_check/dart.log` (the
/// TypeScript runtime writes `typescript.log`, which must equal it).
void _syncCheckGroup(Directory corpusDir, bool update) {
  group('sync_check_cases.json (the cross-product check)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/sync_check_cases.json');
    final partnerMeta = File('$corpus/sync_partner.meta.json');
    final golden = File('$corpus/../golden/sync_check/dart.log');
    SpecModel read(File f) => SpecModel.fromJson(
      jsonDecode(f.readAsStringSync()) as Map<String, dynamic>,
    );
    SyncCheckModels models() => SyncCheckModels(
      ReleaseCaseContext(corpus, read(File('$corpus/release.meta.json'))),
      read(partnerMeta),
    );

    setUpAll(() {
      if (!update) return;
      partnerMeta.writeAsStringSync(releaseJsonFile(syncPartnerMeta()));
      final cases = buildSyncCheckCases(models());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          syncCheckLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the second model version is the builder\'s', () {
      expect(
        jsonDecode(partnerMeta.readAsStringSync()),
        jsonDecode(jsonEncode(syncPartnerMeta())),
      );
    });

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(syncCheckCaseInputs())));
    });

    test('every case replays to its expect', () {
      final m = models();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runSyncCheckCase(c, m))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every verdict has a case', () {
      final verdicts = {
        for (final c in onDisk())
          for (final s
              in ((c['expect'] as Map)['sections'] as List).cast<Map>())
            s['verdict'],
      };
      expect(verdicts, {for (final v in SpecSyncVerdict.values) v.name});
    });

    test('the log is golden/sync_check/dart.log', () {
      expect(syncCheckLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `replay_cases.json` (a replay, `tom_specs_release_cycles.md`
/// §RCY-PAR-REP): the case file the builder writes (`UPDATE_CORPUS=1`, or
/// `UPDATE_REPLAY=1` for this tier alone) over the release tier's model and
/// documents, every case replayed to its `expect`, every refusal code
/// covered, and the log equal to `golden/replay/dart.log` (the TypeScript
/// runtime writes `typescript.log`, which must equal it).
void _replayGroup(Directory corpusDir, bool update) {
  group('replay_cases.json (a replay)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/replay_cases.json');
    final golden = File('$corpus/../golden/replay/dart.log');
    ReleaseCaseContext context() => ReleaseCaseContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/release.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      final cases = buildReplayCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          replayLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(replayCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runReplayCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every refusal code has a case; alreadyOwed and settlement too', () {
      final codes = {
        for (final c in onDisk())
          if ((c['expect'] as Map)['refused'] case final Map r)
            if (r['source'] == 'replay') r['code'],
      };
      expect(codes, {for (final c in SpecReplayRefusalCode.values) c.name});
      expect(
        onDisk().any(
          (c) =>
              ((c['expect'] as Map)['result'] as Map?)?['alreadyOwed'] == true,
        ),
        isTrue,
      );
      final settled = {
        for (final c in onDisk())
          if (c['kind'] == 'states')
            for (final s
                in ((c['expect'] as Map)['states'] as List).cast<Map>())
              s['settled'],
      };
      expect(settled, {true, false});
    });

    test('the log is golden/replay/dart.log', () {
      expect(replayLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `take_in_cases.json` (a take-in, `tom_specs_release_cycles.md`
/// §RCY-PAR-TAK): the case file the builder writes (`UPDATE_CORPUS=1`, or
/// `UPDATE_TAKE_IN=1` for this tier alone) over the change-marks tier's
/// model and documents, every case replayed to its `expect`, every refusal
/// code covered, every written document reading back from its YAML, and the
/// log equal to `golden/take_in/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _takeInGroup(Directory corpusDir, bool update) {
  group('take_in_cases.json (a take-in)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/take_in_cases.json');
    final golden = File('$corpus/../golden/take_in/dart.log');
    ChangeMarksContext context() => ChangeMarksContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/change_marks.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      final cases = buildTakeInCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          takeInLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(takeInCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runTakeInCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every refusal code has a case, and alreadyTakenIn one', () {
      final codes = {
        for (final c in onDisk())
          if ((c['expect'] as Map)['refused'] case final Map r) r['code'],
      };
      expect(codes, {for (final c in SpecTakeInRefusalCode.values) c.name});
      expect(
        onDisk().any(
          (c) =>
              ((c['expect'] as Map)['result'] as Map?)?['alreadyTakenIn'] ==
              true,
        ),
        isTrue,
      );
    });

    test('the log is golden/take_in/dart.log', () {
      expect(takeInLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `three_way_merge_cases.json` (the three-way merge of two versions of a
/// specification, `tom_specs_release_cycles.md` §RCY-PAR-TAK): the case file the
/// builder writes (`UPDATE_CORPUS=1`, or `UPDATE_THREE_WAY_MERGE=1` for this
/// tier alone) over the change-marks tier's model and document, every case
/// replayed to its `expect`, every merged document reading back from its
/// YAML, the team review merge's table untouched, and the log equal to
/// `golden/three_way_merge/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _threeWayMergeGroup(Directory corpusDir, bool update) {
  group('three_way_merge_cases.json (the three-way merge)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/three_way_merge_cases.json');
    final golden = File('$corpus/../golden/three_way_merge/dart.log');
    ChangeMarksContext context() => ChangeMarksContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/change_marks.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      final cases = buildThreeWayMergeCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          threeWayMergeLog(
            (cases['cases'] as List).cast<Map<String, dynamic>>(),
          ),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(threeWayMergeCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runThreeWayMergeCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every merged document reads back from its YAML', () {
      final ctx = context();
      final tree = ctx.tree('D00SolutionBlueprint');
      for (final c in onDisk()) {
        final e = c['expect'] as Map;
        for (final yaml in <String>[
          if (e['yaml'] != null) e['yaml'] as String,
          ...((e['fragments'] as Map?)?.values.cast<String>() ??
              const <String>[]),
        ]) {
          final again = SpecDocument.fromYaml(yaml, tree);
          expect(
            SpecDocumentYaml.encode(document: again, tree: tree),
            yaml,
            reason: '${c['name']}',
          );
        }
      }
    });

    test('the log is golden/three_way_merge/dart.log', () {
      expect(threeWayMergeLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `change_set_cases.json` (the change set of a release written,
/// `tom_specs_release_cycles.md` §RCY-MOD): the case file the builder writes
/// (`UPDATE_CORPUS=1`, or `UPDATE_CHANGE_SET=1` for this tier alone) over the
/// release tier's documents, every case replayed to its `expect`, every
/// refusal code covered, every new PRM round-tripping through YAML, and the
/// log equal to `golden/change_set/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _changeSetGroup(Directory corpusDir, bool update) {
  group('change_set_cases.json (the change set of a release written)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/change_set_cases.json');
    final golden = File('$corpus/../golden/change_set/dart.log');
    ReleaseCaseContext context() => ReleaseCaseContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/release.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      final cases = buildChangeSetCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          changeSetLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(changeSetCaseInputs(context()))));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runChangeSetCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every refusal code has a case', () {
      final codes = {
        for (final c in onDisk())
          for (final o
              in (((c['expect'] as Map)['result'] as Map?)?['ops'] as List?) ??
                  const [])
            if ((o as Map)['refused'] case final Map r) r['code'],
      };
      expect(codes, {for (final c in SpecChangeSetRefusalCode.values) c.name});
    });

    test('every new PRM writes and reads back through YAML', () {
      final ctx = context();
      final tree = ctx.tree('D14ProductReleaseManagement');
      for (final c in onDisk()) {
        final docs = ctx.documents([
          releasePrmFile,
          releaseSbpFile,
        ], c['edits'] as List);
        final r =
            applyChangeSetOps(ctx.model, docs['release.prm.tomspecs.yaml']!, [
              for (final o in (c['ops'] as List).cast<Map>())
                SpecChangeSetOp.fromJson(o),
            ], blueprint: docs['release.sbp.tomspecs.yaml']);
        final out = r.prm;
        if (out == null) continue;
        // YAML numbers list items by position, so the paths of a removed
        // item's followers move; the text and the items do not.
        final yaml = SpecDocumentYaml.encode(document: out, tree: tree);
        final again = SpecDocument.fromYaml(yaml, tree);
        expect(
          SpecDocumentYaml.encode(document: again, tree: tree),
          yaml,
          reason: '${c['name']}',
        );
        List<Object?> items(SpecDocument d) => [
          for (final i in SpecRelease.read(
            SpecDocumentSet(ctx.model, {'prm.tomspecs.yaml': d}),
          )!.changeItems)
            {...i.toJson()}..remove('path'),
        ];
        expect(
          jsonEncode(items(again)),
          jsonEncode(items(out)),
          reason: '${c['name']}',
        );
      }
    });

    test('the log is golden/change_set/dart.log', () {
      expect(changeSetLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `release_report_cases.json` (a release's change report, BP-9): the case
/// file and the release document the builder writes (`UPDATE_CORPUS=1`, or
/// `UPDATE_RELEASE_REPORT=1` for this tier alone) over the change-marks
/// tier's document and the section-history tier's round reports, every case
/// replayed to its `expect`, every written report passing its schema, and
/// the log equal to `golden/release_report/dart.log` (the TypeScript runtime
/// writes `typescript.log`, which must equal it).
void _releaseReportGroup(Directory corpusDir, bool update) {
  group('release_report_cases.json (a release\'s change report, BP-9)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/release_report_cases.json');
    final releaseFile = File('$corpus/$releaseReportReleaseFile');
    final golden = File('$corpus/../golden/release_report/dart.log');
    ChangeMarksContext context() => ChangeMarksContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/change_marks.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );
    List<Map<String, dynamic>> reports() =>
        ((jsonDecode(
                      File(
                        '$corpus/section_history_cases.json',
                      ).readAsStringSync(),
                    )
                    as Map)['reports']
                as List)
            .cast<Map<String, dynamic>>();

    /// The release document as the third round leaves it.
    String releaseYaml(ChangeMarksContext ctx) {
      final states = <SpecDocument>[];
      sectionHistoryReports(
        model: ctx.model,
        sbp: ctx.load(changeMarksSbpFile),
        prm: ctx.load(releasePrmFile),
        schemas: ctx.schemas,
        documents: states,
      );
      return SpecDocumentYaml.encode(
        document: states.last,
        tree: ctx.tree('D00SolutionBlueprint'),
      );
    }

    setUpAll(() {
      if (!update) return;
      final ctx = context();
      releaseFile
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(releaseYaml(ctx));
      final cases = buildReleaseReportCases(ctx, reports());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          releaseReportLog(
            (cases['cases'] as List).cast<Map<String, dynamic>>(),
          ),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs and the release document are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(releaseReportCaseInputs())));
      expect(releaseFile.readAsStringSync(), releaseYaml(context()));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      final rs = reports();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runReleaseReportCase(c, ctx, rs))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every written report passes its schema with the clitool\'s '
        'schemas', () {
      final schemas = Directory('$corpus/../../tom_specs_clitool/schemas');
      if (!schemas.existsSync()) {
        markTestSkipped('no tom_specs_clitool beside the corpus');
        return;
      }
      DocSpecsValidator validator(String version) => DocSpecsValidator(
        DocSpecsSchema.fromYamlText(
          File(
            '${schemas.path}/change-report/$version/'
            'change-report.$version.docspecs-schema.yaml',
          ).readAsStringSync(),
        ),
        schemas: SpecSchemaResolver(overrideDirs: [schemas.path]),
      );
      final v10 = validator('1.0'), v11 = validator('1.1');
      final v12 = validator('1.2');
      for (final c in onDisk()) {
        final e = c['expect'] as Map;
        if (e['index'] == null) continue;
        final b2r = e['baseToRelease'] as String;
        // A report declares 1.2 exactly when it lists planning writes; every
        // other one is a valid 1.0, 1.1 and 1.2 document.
        final planning = b2r.startsWith('<!-- docspec: change-report/1.2 -->');
        expect(
          planning,
          (e['result'] as Map)['baseToRelease']['planningWrites'] != null,
          reason: '${c['name']}',
        );
        for (final (v, text) in [
          if (!planning) (v10, b2r),
          if (!planning) (v11, b2r),
          (v12, b2r),
          (v11, e['index'] as String),
          (v12, e['index'] as String),
        ]) {
          expect(
            [for (final f in v.validateMarkdown(text)) f.message],
            isEmpty,
            reason: '${c['name']}',
          );
        }
      }
    });

    test('every refusal code has a case', () {
      final codes = {
        for (final c in onDisk())
          if ((c['expect'] as Map)['refused'] case final Map r) r['code'],
      };
      expect(codes, {
        'notRound',
        'reportInvalid',
        'fromDocuments',
        'toDocuments',
      });
    });

    test('the log equals golden/release_report/dart.log', () {
      expect(releaseReportLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `impact_set_cases.json` (the impact set of a release, RC-T4): the case
/// file the builder writes (`UPDATE_CORPUS=1`, or `UPDATE_IMPACT_SET=1` for
/// this tier alone) over the Demo document's walk and the catalogue and
/// extracts of `codespecs_extract_cases.json`, every case replayed to its
/// `expect`, and the log equal to `golden/impact_set/dart.log` (the
/// TypeScript runtime writes `typescript.log`, which must equal it).
void _impactSetGroup(Directory corpusDir, bool update) {
  group('impact_set_cases.json (the impact set, RC-T4)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/impact_set_cases.json');
    final golden = File('$corpus/../golden/impact_set/dart.log');
    Map<String, dynamic> json(String name) =>
        jsonDecode(File('$corpus/$name').readAsStringSync())
            as Map<String, dynamic>;
    final codespecs = json('codespecs_extract_cases.json');
    final walk = impactSetCaseWalk(json('model.meta.json'), json('state.json'));
    final catalog = CodeSpecsAreaCatalog.fromJson(
      (codespecs['catalog'] as Map).cast<String, dynamic>(),
    );
    final extracts = [
      for (final x in (codespecs['extracts'] as List).cast<Map>())
        CodeSpecsExtract.fromYaml(x['yaml'] as String),
    ];

    setUpAll(() {
      if (!update) return;
      final cases = buildImpactSetCases(
        walk: walk,
        catalog: catalog,
        extracts: extracts,
      );
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          impactSetLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(impactSetCaseInputs())));
    });

    test('every case replays to its expect', () {
      for (final c in onDisk()) {
        expect(
          jsonDecode(
            jsonEncode(
              runImpactSetCase(
                c,
                walk: walk,
                catalog: catalog,
                extracts: extracts,
              ),
            ),
          ),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every finding and refusal code has a case', () {
      final findings = <Object?>{}, refusals = <Object?>{};
      for (final c in onDisk()) {
        final e = c['expect'] as Map;
        if (e['refused'] case final Map r) refusals.add(r['code']);
        for (final f
            in ((e['result'] as Map?)?['findings'] as List?) ?? const []) {
          findings.add((f as Map)['code']);
        }
      }
      expect(findings, {for (final v in SpecImpactFindingCode.values) v.name});
      expect(refusals, {
        for (final v in SpecImpactSetRefusalCode.values) v.name,
      });
    });

    test('the log equals golden/impact_set/dart.log', () {
      expect(impactSetLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `diff_cases.json` (the semantic diff of two specification versions,
/// RC-T1): the case file the builder writes (`UPDATE_CORPUS=1`, or
/// `UPDATE_DIFF=1` for this tier alone) over the change-marks tier's model,
/// document and schemas, every case replayed to its `expect`, and the log
/// equal to `golden/diff/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _diffGroup(Directory corpusDir, bool update) {
  group('diff_cases.json (the semantic diff, RC-T1)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/diff_cases.json');
    final golden = File('$corpus/../golden/diff/dart.log');
    ChangeMarksContext context() => ChangeMarksContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/change_marks.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      final cases = buildDiffCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          diffLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(diffCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runDiffCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every change kind, marks mode and refusal code has a case', () {
      final kinds = <Object?>{}, codes = <Object?>{};
      for (final c in onDisk()) {
        final e = c['expect'] as Map;
        if (e['refused'] case final Map r) codes.add(r['code']);
        final result = e['result'] as Map?;
        for (final d in (result?['documents'] as List?) ?? const []) {
          for (final ch in (d as Map)['changes'] as List) {
            kinds.add((ch as Map)['kind']);
          }
        }
      }
      expect(kinds, {for (final v in SpecDiffChangeKind.values) v.name});
      expect(codes, {for (final v in SpecDiffRefusalCode.values) v.name});
      expect(
        {for (final c in onDisk()) c['marks']},
        {for (final v in SpecDiffMarks.values) v.name},
      );
    });

    test('the log equals golden/diff/dart.log', () {
      expect(diffLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `round_end_cases.json` (the end of a review round,
/// `tom_specs_release_cycles.md` §RCY-MRK-RND): the case file the builder
/// writes (`UPDATE_CORPUS=1`, or `UPDATE_ROUND_END=1` for this tier alone)
/// over the change-marks tier's model, document and schemas and the release
/// tier's release document, every case replayed to its `expect`, and the log
/// equal to `golden/round_end/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
void _roundEndGroup(Directory corpusDir, bool update) {
  group('round_end_cases.json (the end of a review round, '
      '`tom_specs_release_cycles.md` §RCY-MRK-RND)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/round_end_cases.json');
    final golden = File('$corpus/../golden/round_end/dart.log');
    ChangeMarksContext context() => ChangeMarksContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/change_marks.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      final cases = buildRoundEndCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          roundEndLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(roundEndCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runRoundEndCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every refusal code, change kind and value kind has a case', () {
      final cases = onDisk();
      final codes = {
        for (final c in cases)
          if ((c['expect'] as Map)['refused'] case final Map r) r['code'],
      };
      expect(codes, {for (final v in SpecRoundEndRefusalCode.values) v.name});
      final kinds = <Object?>{}, whats = <Object?>{};
      for (final c in cases) {
        final cmp = (c['expect'] as Map)['comparison'] as Map?;
        for (final ch in (cmp?['changes'] as List?) ?? const []) {
          kinds.add((ch as Map)['kind']);
          whats.add(ch['what']);
        }
      }
      expect(kinds, {for (final v in SpecVersionChangeKind.values) v.name});
      expect(whats, {for (final v in SpecVersionValueKind.values) v.name});
    });

    test(
      'every report passes the change-report version it declares with '
      'the clitool\'s schemas (1.2 exactly when it lists planning writes)',
      () {
        final schemas = Directory('$corpus/../../tom_specs_clitool/schemas');
        if (!schemas.existsSync()) {
          markTestSkipped('no tom_specs_clitool beside the corpus');
          return;
        }
        final validators = <String, DocSpecsValidator>{};
        DocSpecsValidator validator(String version) => validators.putIfAbsent(
          version,
          () => DocSpecsValidator(
            DocSpecsSchema.fromYamlText(
              File(
                '${schemas.path}/change-report/$version/'
                'change-report.$version.docspecs-schema.yaml',
              ).readAsStringSync(),
            ),
            schemas: SpecSchemaResolver(overrideDirs: [schemas.path]),
          ),
        );
        var planningReports = 0;
        for (final c in onDisk()) {
          final report = (c['expect'] as Map)['report'] as String?;
          if (report == null) continue;
          final version = RegExp(
            r'^<!-- docspec: change-report/([0-9.]+) -->',
          ).firstMatch(report)!.group(1)!;
          final result = (c['expect'] as Map)['result'] as Map;
          final planning = result['planningWrites'] != null;
          expect(version, planning ? '1.2' : '1.0', reason: '${c['name']}');
          if (planning) planningReports++;
          expect(
            [
              for (final v in validator(version).validateMarkdown(report))
                v.message,
            ],
            isEmpty,
            reason: '${c['name']}',
          );
        }
        expect(planningReports, greaterThan(0));
      },
    );

    test('the log equals golden/round_end/dart.log', () {
      expect(roundEndLog(onDisk()), golden.readAsStringSync());
    });
  });
}

/// `section_history_cases.json` (a section's history from a release's round
/// reports, `tom_specs_release_cycles.md` §RCY-MRK-RND): the case file the
/// builder writes (`UPDATE_CORPUS=1`, or `UPDATE_SECTION_HISTORY=1` for this
/// tier alone) — the reports from the change-marks tier's model and document
/// and the release tier's release document —, every case replayed to its
/// `expect`, and the log equal to `golden/section_history/dart.log` (the
/// TypeScript runtime writes `typescript.log`, which must equal it).
void _sectionHistoryGroup(Directory corpusDir, bool update) {
  group('section_history_cases.json (a section\'s history, '
      '`tom_specs_release_cycles.md` §RCY-MRK-RND)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/section_history_cases.json');
    final golden = File('$corpus/../golden/section_history/dart.log');
    ChangeMarksContext context() => ChangeMarksContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/change_marks.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      final cases = buildSectionHistoryCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          sectionHistoryLog(
            (cases['cases'] as List).cast<Map<String, dynamic>>(),
          ),
        );
    });

    Map<String, dynamic> onDisk() =>
        jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    List<Map<String, dynamic>> cases() =>
        (onDisk()['cases'] as List).cast<Map<String, dynamic>>();

    test('the reports and the case inputs are the builder\'s', () {
      expect(
        onDisk()['reports'],
        jsonDecode(jsonEncode(sectionHistoryReportInputs(context()))),
      );
      expect([
        for (final c in cases()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(sectionHistoryCaseInputs())));
    });

    test('every case replays to its expect', () {
      final reports = (onDisk()['reports'] as List)
          .cast<Map<String, dynamic>>();
      for (final c in cases()) {
        expect(
          jsonDecode(jsonEncode(runSectionHistoryCase(c, reports))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every refusal code has a case', () {
      final codes = {
        for (final c in cases())
          if ((c['expect'] as Map)['refused'] case final Map r) r['code'],
      };
      expect(codes, {
        for (final v in SpecSectionHistoryRefusalCode.values) v.name,
      });
    });

    test('the log equals golden/section_history/dart.log', () {
      expect(sectionHistoryLog(cases()), golden.readAsStringSync());
    });
  });
}

/// `release_mark_cases.json` and `change_write_cases.json` (release change
/// marks, SOM §11.9.3; the write path of a release in work): the corpus
/// files the builder writes (`UPDATE_CORPUS=1`, or `UPDATE_CHANGE_MARKS=1`
/// for this tier alone), every case replayed to its `expect`, and the logs
/// equal to `golden/release_marks/dart.log` and `golden/change_write/
/// dart.log` (the TypeScript runtime writes `typescript.log`, which must
/// equal them).
void _changeMarksGroup(Directory corpusDir, bool update) {
  group('release_mark_cases.json and change_write_cases.json (release '
      'change marks, SOM §11.9.3)', () {
    final corpus = corpusDir.path;
    final tiers = {
      'release_mark_cases.json': (
        'release_marks',
        releaseMarkCasesDescription,
        releaseMarkCaseInputs,
        runReleaseMarkCase,
      ),
      'change_write_cases.json': (
        'change_write',
        changeWriteCasesDescription,
        changeWriteCaseInputs,
        runChangeWriteCase,
      ),
    };
    ChangeMarksContext context() => ChangeMarksContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/change_marks.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      for (final MapEntry(key: path, value: text) in changeMarksCorpusFiles(
        corpus,
      ).entries) {
        File('$corpus/$path')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(text);
      }
      final ctx = context();
      for (final MapEntry(key: file, value: (tier, what, inputs, run))
          in tiers.entries) {
        final cases = buildChangeMarksCases(what, inputs(), (c) => run(c, ctx));
        File('$corpus/$file').writeAsStringSync(changeMarksJsonFile(cases));
        File('$corpus/../golden/$tier/dart.log')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(
            changeMarksLog(
              file,
              (cases['cases'] as List).cast<Map<String, dynamic>>(),
            ),
          );
      }
    });

    test('the model, the schema and the document are the builder\'s', () {
      for (final MapEntry(key: path, value: text) in changeMarksCorpusFiles(
        corpus,
      ).entries) {
        expect(File('$corpus/$path').readAsStringSync(), text, reason: path);
      }
    });

    for (final MapEntry(key: file, value: (tier, _, inputs, run))
        in tiers.entries) {
      Map<String, dynamic> onDisk() =>
          jsonDecode(File('$corpus/$file').readAsStringSync())
              as Map<String, dynamic>;

      test('$file: the case inputs are the builder\'s', () {
        expect([
          for (final c
              in (onDisk()['cases'] as List).cast<Map<String, dynamic>>())
            {...c}..remove('expect'),
        ], jsonDecode(jsonEncode(inputs())));
      });

      test('$file: every case replays to its expect', () {
        final ctx = context();
        for (final c
            in (onDisk()['cases'] as List).cast<Map<String, dynamic>>()) {
          expect(
            jsonDecode(jsonEncode(run(c, ctx))),
            c['expect'],
            reason: '${c['name']}',
          );
        }
      });

      test('$file: the log equals golden/$tier/dart.log', () {
        expect(
          changeMarksLog(
            file,
            (onDisk()['cases'] as List).cast<Map<String, dynamic>>(),
          ),
          File('$corpus/../golden/$tier/dart.log').readAsStringSync(),
        );
      });
    }
  });
}

/// `embedded_cases.json` (SOM §11.3 rule 7): the corpus files the builder
/// writes (`UPDATE_CORPUS=1`), every case replayed to its `expect`, and the
/// log equal to `golden/embedded/dart.log` (the TypeScript runtime writes
/// `typescript.log`, which must equal it).
/// `release_check_cases.json` (the release document `PRM` and its checks,
/// `tom_specs_model_rules.md` §2.7; the heading change ids, SOM §11.2): the
/// corpus files the builder writes (`UPDATE_CORPUS=1`, or `UPDATE_RELEASE=1`
/// for this tier alone) with their test fixture copies, every case replayed
/// to its `expect`, and the log equal to `golden/release/dart.log` (the
/// TypeScript runtime writes `typescript.log`, which must equal it).
void _releaseGroup(Directory corpusDir, bool update) {
  group('release_check_cases.json (the release document PRM, '
      '`tom_specs_model_rules.md` §2.7)', () {
    final corpus = corpusDir.path;
    final golden = File('$corpus/../golden/release/dart.log');
    final fixtures = '${Directory.current.path}/test/fixtures/release';

    setUpAll(() {
      if (!update) return;
      for (final MapEntry(key: path, value: text)
          in releaseCorpusFiles().entries) {
        File('$corpus/$path')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(text);
        File('$fixtures/${path.split('/').last}')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(text);
      }
      final ctx = ReleaseCaseContext(
        corpus,
        SpecModel.fromJson(
          jsonDecode(File('$corpus/release.meta.json').readAsStringSync())
              as Map<String, dynamic>,
        ),
      );
      final cases = buildReleaseCases(ctx);
      File(
        '$corpus/release_check_cases.json',
      ).writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          releaseLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    Map<String, dynamic> onDisk() =>
        jsonDecode(File('$corpus/release_check_cases.json').readAsStringSync())
            as Map<String, dynamic>;

    test('the model and the documents are the builder\'s', () {
      for (final MapEntry(key: path, value: text)
          in releaseCorpusFiles().entries) {
        expect(File('$corpus/$path').readAsStringSync(), text, reason: path);
      }
    });

    test('the case inputs and the category table are the builder\'s', () {
      final file = onDisk();
      final inputs = [
        for (final c in (file['cases'] as List).cast<Map<String, dynamic>>())
          {...c}..remove('expect'),
      ];
      expect(inputs, jsonDecode(jsonEncode(releaseCaseInputs())));
      expect(
        file['categoryTable'],
        jsonDecode(jsonEncode(kReleaseCategoryTable)),
      );
    });

    test('every case replays to its expect', () {
      final file = onDisk();
      final ctx = ReleaseCaseContext(
        corpus,
        SpecModel.fromJson(
          jsonDecode(File('$corpus/${file['model']}').readAsStringSync())
              as Map<String, dynamic>,
        ),
      );
      for (final c in (file['cases'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(runReleaseCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every check has a failing and a passing case', () {
      final cases = (onDisk()['cases'] as List).cast<Map<String, dynamic>>();
      final failing = {
        for (final c in cases)
          if (c['kind'] == 'checks' || c['kind'] == 'line')
            for (final f
                in ((c['expect'] as Map)['findings'] as List).cast<Map>())
              if (f['severity'] == 'finding') f['code'],
      };
      expect(failing, {for (final v in SpecReleaseFindingCode.values) v.name});
      expect(
        cases.where(
          (c) =>
              c['kind'] == 'checks' &&
              ((c['expect'] as Map)['findings'] as List).isEmpty,
        ),
        isNotEmpty,
      );
      expect(
        cases.where(
          (c) =>
              c['kind'] == 'line' &&
              ((c['expect'] as Map)['findings'] as List).isEmpty,
        ),
        isNotEmpty,
      );
    });

    test('the log equals golden/release/dart.log', () {
      final cases = (onDisk()['cases'] as List).cast<Map<String, dynamic>>();
      expect(releaseLog(cases), golden.readAsStringSync());
    });
  });
}

/// `release_folder_cases.json` (a release folder created from its base,
/// `tom_specs_release_cycles.md` §RCY-FLD-CRE): the case file the builder
/// writes (`UPDATE_CORPUS=1`, or `UPDATE_RELEASE_FOLDER=1` for this tier
/// alone) over the release tier's model and documents, every case replayed
/// to its `expect`, and the log equal to `golden/release_folder/dart.log`
/// (the TypeScript runtime writes `typescript.log`, which must equal it).
void _releaseFolderGroup(Directory corpusDir, bool update) {
  group('release_folder_cases.json (a release folder from its base, '
      '`tom_specs_release_cycles.md` §RCY-FLD-CRE)', () {
    final corpus = corpusDir.path;
    final file = File('$corpus/release_folder_cases.json');
    final golden = File('$corpus/../golden/release_folder/dart.log');
    ReleaseCaseContext context() => ReleaseCaseContext(
      corpus,
      SpecModel.fromJson(
        jsonDecode(File('$corpus/release.meta.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
    );

    setUpAll(() {
      if (!update) return;
      final cases = buildReleaseFolderCases(context());
      file.writeAsStringSync(releaseJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          releaseFolderLog(
            (cases['cases'] as List).cast<Map<String, dynamic>>(),
          ),
        );
    });

    List<Map<String, dynamic>> onDisk() =>
        ((jsonDecode(file.readAsStringSync()) as Map)['cases'] as List)
            .cast<Map<String, dynamic>>();

    test('the case inputs are the builder\'s', () {
      expect([
        for (final c in onDisk()) {...c}..remove('expect'),
      ], jsonDecode(jsonEncode(releaseFolderCaseInputs())));
    });

    test('every case replays to its expect', () {
      final ctx = context();
      for (final c in onDisk()) {
        expect(
          jsonDecode(jsonEncode(runReleaseFolderCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('every refusal code has a case', () {
      final codes = {
        for (final c in onDisk())
          if ((c['expect'] as Map)['refused'] case final Map r) r['code'],
      };
      expect(codes, {
        for (final v in SpecReleaseFolderRefusalCode.values) v.name,
      });
    });

    test('the log equals golden/release_folder/dart.log', () {
      expect(releaseFolderLog(onDisk()), golden.readAsStringSync());
    });
  });
}

void _embeddedGroup(Directory corpusDir, bool update) {
  group('embedded_cases.json (embedded sections, SOM §11.3 rule 7)', () {
    final corpus = corpusDir.path;
    final golden = File('$corpus/../golden/embedded/dart.log');
    const overrideDirs = ['embedded_schemas'];

    EmbeddedCaseContext context(Map<String, dynamic> meta, String docspecs) =>
        EmbeddedCaseContext(
          corpus,
          SpecModel.fromJson(meta),
          overrideDirs,
          docspecs,
        );

    setUpAll(() {
      if (!update) return;
      final meta = embeddedMeta();
      File(
        '$corpus/embedded.meta.json',
      ).writeAsStringSync(embeddedJsonFile(meta));
      for (final MapEntry(key: path, value: text)
          in embeddedSchemaFiles().entries) {
        File('$corpus/$path')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(text);
      }
      final cases = buildEmbeddedCases(
        context(
          jsonDecode(jsonEncode(meta)) as Map<String, dynamic>,
          embeddedDocSpecsSchema,
        ),
      );
      File(
        '$corpus/embedded_cases.json',
      ).writeAsStringSync(embeddedJsonFile(cases));
      golden
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          embeddedLog((cases['cases'] as List).cast<Map<String, dynamic>>()),
        );
    });

    Map<String, dynamic> onDisk() =>
        jsonDecode(File('$corpus/embedded_cases.json').readAsStringSync())
            as Map<String, dynamic>;

    test('embedded.meta.json and the schemas are the builder\'s', () {
      expect(
        File('$corpus/embedded.meta.json').readAsStringSync(),
        embeddedJsonFile(embeddedMeta()),
      );
      for (final MapEntry(key: path, value: text)
          in embeddedSchemaFiles().entries) {
        expect(File('$corpus/$path').readAsStringSync(), text, reason: path);
      }
    });

    test('the case inputs are the builder\'s', () {
      final file = onDisk();
      expect(file['overrideDirs'], overrideDirs);
      expect(file['docspecsSchema'], embeddedDocSpecsSchema);
      final inputs = [
        for (final c in (file['cases'] as List).cast<Map<String, dynamic>>())
          {...c}..remove('expect'),
      ];
      expect(inputs, jsonDecode(jsonEncode(embeddedCaseInputs())));
    });

    test('every case replays to its expect', () {
      final file = onDisk();
      final meta =
          jsonDecode(File('$corpus/${file['model']}').readAsStringSync())
              as Map<String, dynamic>;
      final ctx = EmbeddedCaseContext(
        corpus,
        SpecModel.fromJson(meta),
        (file['overrideDirs'] as List).cast<String>(),
        file['docspecsSchema'] as String,
      );
      for (final c in (file['cases'] as List).cast<Map<String, dynamic>>()) {
        expect(
          jsonDecode(jsonEncode(runEmbeddedCase(c, ctx))),
          c['expect'],
          reason: '${c['name']}',
        );
      }
    });

    test('the log equals golden/embedded/dart.log', () {
      final cases = (onDisk()['cases'] as List).cast<Map<String, dynamic>>();
      expect(embeddedLog(cases), golden.readAsStringSync());
    });
  });
}

/// One case of `impact_walk_cases.json`: [specImpactWalk] over the case's
/// model (`model.meta.json` or inline) and documents (a corpus state file or an
/// inline state, keyed by root type), [specImpactLevel] over its listing and
/// folders, [specImpactDocumentFiles] and [specImpactWalkMarkdown].
Map<String, Object?> _runImpactWalkCase(
  String Function(String name) read,
  Map<String, dynamic> c,
) {
  Map<String, dynamic> json(Object? v) => v is String
      ? jsonDecode(read(v)) as Map<String, dynamic>
      : (v as Map).cast<String, dynamic>();
  List<SpecImpactFolder>? folders(Object? v) => v == null
      ? null
      : [
          for (final f in (v as List).cast<Map<String, dynamic>>())
            SpecImpactFolder(f['path'] as String, f['present'] as bool),
        ];
  final model = SpecModel.fromJson(json(c['model']));
  final documents = <String, SpecDocument>{
    for (final MapEntry(:key, :value)
        in (c['documents'] as Map<String, dynamic>).entries)
      key: SpecDocument()..loadJson(json(value)),
  };
  final listing = (c['listing'] as List).cast<String>();
  final walk = specImpactWalk(model, documents);
  final level = specImpactLevel(
    model,
    walk,
    listing,
    folders(c['tests']),
    folders(c['code']),
  );
  return {
    'walk': [for (final w in walk) w.toJson()],
    'level': level.toJson(),
    'documentFiles': specImpactDocumentFiles(listing),
    'markdown': specImpactWalkMarkdown(walk, level),
  };
}

/// One case of `generation_unit_cases.json`: the units [specGenerationUnits]
/// reads from the case's `state`, `mappingFor` per unit and area,
/// [specDefaultUnits] per area, and `units(path)` per listed section.
Map<String, dynamic> _runGenerationUnitCase(
  SpecModel model,
  List<String> areas,
  Map<String, dynamic> c,
) {
  final doc = SpecDocument()
    ..loadJson((c['state'] as Map).cast<String, dynamic>());
  final units = specGenerationUnits(model, doc);
  return {
    'units': [
      for (final u in units)
        {
          'unitId': u.unitId,
          'kind': u.kind,
          'path': u.path,
          'mappings': [
            for (final m in u.mappings) {'area': m.area, 'mapping': m.mapping},
          ],
          'emitters': u.emitters,
        },
    ],
    'mappingFor': {
      for (final u in units)
        u.unitId: {for (final a in areas) a: u.mappingFor(a)},
    },
    'defaultUnits': {for (final a in areas) a: specDefaultUnits(units, a)},
    'sectionUnits': {
      for (final p in (c['sections'] as List).cast<String>()) p: doc.units(p),
    },
  };
}

/// Rebuilds a [SpecQuery] from its corpus wire form.
///
/// Every port needs this same decode, so its shape *is* part of the contract:
/// an absent key means "dimension unset", never a default that happens to
/// match. Kept beside the replay tests rather than in `lib/` because it belongs
/// to the corpus format, not to the runtime API.
SpecQuery _queryFromJson(Map<String, dynamic> j) => SpecQuery(
  text: j['text'] as String?,
  regex: j['regex'] as bool? ?? false,
  caseInsensitive: j['caseInsensitive'] as bool? ?? false,
  kinds: j['kinds'] == null
      ? null
      : {
          for (final k in (j['kinds'] as List).cast<String>())
            SpecNodeKind.values.firstWhere((v) => v.name == k),
        },
  className: j['className'] as String?,
  sectionIdExact: j['sectionIdExact'] as String?,
  sectionIdPrefix: j['sectionIdPrefix'] as String?,
  pathGlob: j['pathGlob'] as String?,
  mapsTo: j['mapsTo'] as String?,
  detailedIn: j['detailedIn'] as String?,
  state: j['state'] == null
      ? null
      : SpecStateFilter.values.firstWhere((v) => v.name == j['state']),
);

// --- Fixture construction (the reference data the corpus is generated from) --

/// A SYNTHETIC codec-exerciser — NOT a model-convention reference.
///
/// This compact, hand-authored meta-model exists to exercise the codec's full
/// field-kind matrix across all nine language runtimes, so it deliberately
/// contains shapes that do NOT occur in the real `tom_specs_model` and must not
/// be read as conventions to imitate:
///   * `count`/`ratio`/`score` (kind `scalar`, types `int`/`double`/`num`) — the
///     real model has ZERO non-String primitive leaves. All three exist so the
///     typed boundary is exercised on a value LEAF and not only through a form
///     field: `SpecEditor` picks the converter in two independent places, so a
///     port can wire a type into one and forget the other;
///   * id-less `content` leaves (e.g. `Item.label`, `Control.owner`) — real
///     content leaves carry a field- or class-level `@SectionId`;
///   * `Control` — a class with TWO `content` leaves; real classes have exactly
///     one `content` body.
/// They exist only to force the codec down every branch (int scalar, id
/// fallback, transparent member, multi-content). For a convention-conformant
/// fixture, see the `realistic (convention-conformant) model` group in
/// `spec_document_yaml_test.dart`.
///
/// The kind coverage is **total**: all seven SOM §7.1 field kinds are declared —
/// content (incl. a multi-line block-scalar value), enum, scalar, a two-field
/// `@Form`, a `@Min`-constrained complex list, a nested complex section, a
/// `section` member (`notes` → `Notes`), and a (declared-but-unpopulated)
/// scalar list for resolution coverage. Totality is not decoration: a kind no
/// case asks about is invisible rather than weakly covered, so eight ports
/// could disagree about it while the harness reports nine-way parity.
///
/// Both flavours of the SOM §11.2 `-LST` container rule are pinned: the `refs`
/// scalar list carries a real `@SectionId`/`@SectionIdPattern`, so its container
/// heads under `<!--[REF-LST]-->` with pattern items `<!--[REF-1]-->`; the
/// id-less `items`/`Meta.tags` lists head under the member-name fallback
/// (`<!--[items]-->`, `<!--[tags]-->`) with `<!--[items-1]-->`/`<!--[tags-1]-->`
/// items. Either way the container carries no body of its own (schema content
/// min/max-text-length 0).
///
/// All members carry field-level `@SectionId`s (so the Markdown golden heads
/// every section per the schema generator's transparency rule) **except** `Item.label`, which
/// is deliberately id-less: it pins the transparent-member semantics — its text
/// is the item heading's body region, bound at `<item>/label` without a
/// heading of its own.
Map<String, dynamic> _buildMeta() => {
  'metaSchemaVersion': 1,
  'modelVersion': 1,
  'modelVersionLabel': 'demo-1.0',
  // The generation stamp the exporter writes alongside the payload. Fixed
  // rather than `DateTime.now()` so the corpus is byte-stable; the counts
  // are the fixture's real sizes, which is what makes them a self-check.
  // `containerRoot` is deliberately absent: the fixture has no container
  // class, so declaring one would be a lie. The present-`containerRoot`
  // path is covered by `stamp_cases.json` instead.
  'generatedAt': '2026-07-20T08:00:00.000000Z',
  'classCount': 20,
  'rootCount': 2,
  'roots': [
    {
      'type': 'Demo',
      'title': 'Demo Document',
      'sectionId': 'DEMO',
      'description':
          'A compact conformance fixture. SYNTHETIC codec-'
          'exerciser covering the full field-kind matrix (incl. an int '
          'scalar, id-less content leaves, and a dual-content class) — NOT '
          'a tom_specs_model convention reference.',
    },
    {
      // csrf3: a SECOND root exists so the fixture has two disjoint
      // reference scopes. The instance-tier reference check skips a
      // reference whose target registry the document's own root cannot
      // reach, and with a single root every registry is always reachable —
      // the skip would be unreachable code in all nine ports. This root
      // reaches no registry of its own, so a document rooted only here
      // must stay silent while the same reference fires from `Demo`.
      // It is deliberately never populated by `_buildDocument`, so the
      // md/yaml goldens are untouched by its existence.
      'type': 'Sidecar',
      'title': 'Sidecar Document',
      'sectionId': 'SIDE',
      'description':
          'A second root reaching no registry — the fixture\'s '
          'cross-document reference scope (csrf3).',
    },
  ],
  'classes': {
    'Demo': {
      'name': 'Demo',
      'sectionId': 'DEMO',
      'annotations': [
        {
          'name': 'Document',
          'arguments': {'title': 'Demo Document'},
        },
        {
          'name': 'SectionId',
          'arguments': {'id': 'DEMO'},
        },
        // The `codespecs_mapping.md` §8.3 routing verdict. Every class in this fixture carries
        // exactly one of the three (`@CodeSpecKind` / `@FollowUpKind` /
        // `@NoArtifact`) except `Sidecar`, which is a bare `@Document` root
        // and structurally exempt — that is what makes the fixture a VALID
        // model under `tom_specs_model_rules.md` §10.2 `ROUTE-TOTAL`, and
        // what lets `codespecs_extract_cases.json` run against the shared
        // model rather than carrying an inline one.
        //
        // `Demo` is deliberately MULTI-VALUED: the same leaf must appear,
        // whole and undeduplicated, in both areas' extracts.
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.form', 'CodeSpecPart.viewState'],
            'note': 'the demo capture screen and its view state',
          },
        },
      ],
      'fields': [
        {
          'name': 'title',
          'kind': 'content',
          'sectionId': 'TTL',
          'contentType': 'text',
          // YRD4: field-level @Headline default — rendered because TTL
          // has no stored headline.
          'headline': 'Document Title',
        },
        {
          'name': 'summary',
          'kind': 'content',
          'sectionId': 'SUM',
          'contentType': 'markdown',
          // YRD4: default is shadowed by the stored 'Executive Summary'
          // headline — stored always wins.
          'headline': 'Summary',
        },
        {
          'name': 'priority',
          'kind': 'enum',
          'sectionId': 'PRI',
          'enumType': 'Priority',
          'enumValues': ['low', 'high'],
          // A FIELD-LEVEL `@CodeSpecKind`, overriding `Demo`'s class-level
          // one for this member alone: PRI reaches `navigation` and neither
          // of the class's two areas. Without a case, a port that only ever
          // reads the class annotation passes.
          'annotations': [
            {
              'name': 'CodeSpecKind',
              'arguments': {
                'kinds': ['CodeSpecPart.navigation'],
              },
            },
          ],
        },
        {
          'name': 'count',
          'kind': 'scalar',
          'sectionId': 'CNT',
          'type': 'int',
          // The fixture's one *field* doc comment. Headline resolution
          // falls back stored -> field doc -> class doc -> root
          // description, and with no field carrying a doc the second step
          // was unreachable. CNT has no stored headline, so this is what
          // its headline resolves to.
          'doc': 'How many items are tracked.',
        },
        {
          // The `double` half of the numeric matrix as a CONTENT LEAF, not
          // just a form field. `Details.weight` already exercises the
          // double conversion through the form store, but the leaf path
          // runs a different dispatch (`value`/`setValue` on a scalar
          // node), and the rule that discriminates a single-numeric-type
          // port — an integral double formats as `2.0`, never `2` — has to
          // hold on both.
          'name': 'ratio',
          'kind': 'scalar',
          'sectionId': 'RTO',
          'type': 'double',
        },
        {
          // `num` — the one conversion family in `spec_typed_values` that
          // no member of this fixture used to declare, so `somParseNum` /
          // `somFormatNum` were implemented nine times and asked nothing.
          // It is the family most likely to diverge, because it is the one
          // whose formatting depends on the *runtime value*: an integral
          // num writes `7`, a fractional one `7.5`, from the same field.
          'name': 'score',
          'kind': 'scalar',
          'sectionId': 'SCR',
          'type': 'num',
        },
        {
          'name': 'details',
          'kind': 'form',
          'sectionId': 'DET',
          'formFields': [
            {
              'name': 'owner',
              'label': 'Owner',
              'type': 'String',
              'required': true,
            },
            {'name': 'contact', 'label': 'Contact', 'type': 'String'},
            // YRD7: typed form fields — stored as plain text
            // (`FieldName: value`), converted at the type boundary by the
            // shared somParse*/somFormat* helpers, natively typed in the
            // generic editor and the generated facades.
            {'name': 'estimate', 'label': 'Estimate', 'type': 'int'},
            {'name': 'weight', 'label': 'Weight', 'type': 'double'},
            // The form half of the `num` family. The leaf half is
            // `Demo.score`; both exist because the editor dispatches on
            // type in two independent places (`value`/`formValue`), so a
            // port that wires `num` into one and forgets the other passes
            // a single-sided corpus.
            {'name': 'tally', 'label': 'Tally', 'type': 'num'},
            {'name': 'active', 'label': 'Active', 'type': 'bool'},
            {
              'name': 'priority',
              'label': 'Priority',
              'type': 'Priority',
              'enumValues': ['low', 'high'],
            },
            // SOM §11.4 rule 8: a `code` value is written as an
            // inline code span and unwrapped on import. The golden value
            // holds `](`, which as prose markdown reads as a link.
            {
              'name': 'pattern',
              'label': 'Pattern',
              'type': 'String',
              'code': true,
            },
            // SOM §11.3, §11.4: a `url` value is stored bare, never
            // normalized as Markdown, and written as an autolink.
            {'name': 'site', 'label': 'Site', 'type': 'String', 'url': true},
          ],
        },
        {
          'name': 'items',
          'kind': 'list',
          'elementType': 'Item',
          'elementIsComplex': true,
          'min': 2,
          'annotations': [
            {
              'name': 'Min',
              'arguments': {'value': 2},
            },
          ],
        },
        {
          // A genuine `*-LST` list: the container heads under its own
          // `@SectionId` (`REF-LST`, a real `*-LST` id) and the items
          // resolve against the `@SectionIdPattern` (`REF-xxx` → `REF-1`,
          // `REF-2`). Kept scalar so it pins the container contract without a
          // new element class; contrasts with the id-less `Meta.tags` list.
          'name': 'refs',
          'kind': 'list',
          'sectionId': 'REF-LST',
          'sectionIdPattern': 'REF-xxx',
          'elementType': 'String',
          'elementIsComplex': false,
        },
        {
          // A `*-LST` list of complex items whose own transparent
          // `content` form carries an ordinary `note` field. Item ids and
          // headlines are stored directly in the YRD3 stores (card 1 sets
          // `CARD-ALPHA` + a headline; card 2 stores the default `CARD-2`
          // and keeps the default title).
          'name': 'cards',
          'kind': 'list',
          'sectionId': 'CARD-LST',
          'sectionIdPattern': 'CARD-xxx',
          'elementType': 'Card',
          'elementIsComplex': true,
        },
        {
          'name': 'meta',
          'kind': 'complex',
          'sectionId': 'META',
          'type': 'Meta',
        },
        {
          // A class-level-only `@SectionId`: the `control` field itself has
          // NO id, so its key resolves to the TARGET CLASS's id — the SOM
          // SOM §12.2 field-id-else-class-id fallback (YR01). Pins that a
          // section/complex node heads under `CTRL control:` (yaml) /
          // `<!--[CTRL]-->` (markdown) even without a field id, while its
          // leaves keep field-level (or bare) content keys.
          'name': 'control',
          'kind': 'complex',
          'type': 'Control',
        },
        {
          // The SOM §7.1 `section` kind — the seventh structural kind, and the
          // one nothing else in the fixture declares. It matters more than
          // its rarity suggests: `section` COLLAPSES into its target class
          // exactly as `complex` does, so a port that classifies it as a
          // leaf misresolves every path beneath it, and a port that omits
          // it from the `sectionId ?? classSectionId` key rule (SOM §12.2)
          // mis-keys the whole subtree.
          //
          // Deliberately id-less with a class-level `@SectionId` (`NOTE`),
          // mirroring `control` above: that pins the class-id fallback for
          // the *section* half of the section/complex rule, which `control`
          // pins only for the complex half. Both halves now have a case, so
          // a codec written for `complex` alone fails here rather than
          // shipping.
          'name': 'notes',
          'kind': 'section',
          'type': 'Notes',
        },
        {
          // SOM §11.6 slot markers: an owner whose body holds an id-less form
          // with a preamble, two id-less content slots and a second form
          // sharing a label with the first. Without markers the narrative
          // reads back as the last field's continuation, the second slot
          // merges into the first and the preamble lands in the narrative;
          // the markers keep every value at its own path.
          'name': 'mixed',
          'kind': 'section',
          'type': 'Mixed',
          'sectionId': 'MIX',
        },
        {
          // csrf3: the two instance-tier checks — cross-registry
          // references and `@OneOf`/`@Case` selection — need model
          // constructs nothing else in this fixture uses. They live under
          // one member so the rest of the matrix above reads unchanged,
          // and `_buildDocument` never populates it, so the md/yaml
          // goldens are unaffected; the validation cases build their own
          // states.
          'name': 'registry',
          'kind': 'complex',
          'sectionId': 'REG',
          'type': 'Registry',
        },
        {
          // SOM §11.2 `units` and validation phase 8: the generation-unit
          // register. A runtime recognises its entries by
          // `@NoArtifact(generation)` plus a form field `unitId` (a mapping:
          // plus `area`), never by class name — so the classes are
          // deliberately NOT named like the model's `GenerationUnitEntry`.
          // `_buildDocument` populates it so the sections carrying `units`
          // name declared ids and the `valid` case stays clean.
          'name': 'deliverables',
          'kind': 'list',
          'sectionId': 'DLV-LST',
          'sectionIdPattern': 'DLV-xxx',
          'elementType': 'Deliverable',
          'elementIsComplex': true,
        },
      ],
    },
    // csrf3: the reference/one-of fixture. `RegistryEntry` is the
    // registry — it declares ids in a form field (`RGE.code`) AND through
    // its own list-item section ids (the reserved `RGE.@sectionId` slot) —
    // and `RegistryLink` is the referrer, with one field per target shape:
    // a plain form-field target, the reserved slot, and a two-registry
    // disjunction that also carries a comma-separated multi-value.
    'Registry': {
      'name': 'Registry',
      'sectionId': 'REG',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'REG'},
        },
        // `container` — the walk must DESCEND into it (its children carry
        // their own verdicts) while contributing nothing of its own.
        {
          'name': 'NoArtifact',
          'arguments': {'reason': 'NoArtifactReason.container'},
        },
      ],
      'fields': [
        {
          'name': 'entries',
          'kind': 'list',
          'sectionId': 'RGE-LST',
          'sectionIdPattern': 'RGE-xxx',
          'elementType': 'RegistryEntry',
          'elementIsComplex': true,
        },
        {
          // uamtc16: list items whose forms carry required fields — one on
          // the class-level `content` form, one on a member form.
          'name': 'requirements',
          'kind': 'list',
          'sectionId': 'RQE-LST',
          'sectionIdPattern': 'RQE-xxx',
          'elementType': 'RequiredEntry',
          'elementIsComplex': true,
        },
        {
          'name': 'links',
          'kind': 'list',
          'sectionId': 'RGL-LST',
          'sectionIdPattern': 'RGL-xxx',
          'elementType': 'RegistryLink',
          'elementIsComplex': true,
        },
        // vsctsa44: a second list of the same element class under its own
        // id pattern — the destination of a cross-list move.
        {
          'name': 'archived',
          'kind': 'list',
          'sectionId': 'RGA-LST',
          'sectionIdPattern': 'RGA-xxx',
          'elementType': 'RegistryEntry',
          'elementIsComplex': true,
        },
        {
          'name': 'choice',
          'kind': 'complex',
          'sectionId': 'CHO',
          'type': 'Choice',
        },
        // 04a_rdv1: a reference list (SOM §11.5), so the reading view's
        // reference line (`::: {.refs}`) has a model to resolve against.
        {
          'name': 'refs',
          'kind': 'list',
          'sectionId': 'RGR-LST',
          'sectionIdPattern': 'RGR-xxx',
          'elementType': 'RegistryRef',
          'elementIsComplex': true,
        },
      ],
    },
    'RegistryEntry': {
      'name': 'RegistryEntry',
      'sectionId': 'RGE',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'RGE'},
        },
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.dataAccess'],
          },
        },
      ],
      'fields': [
        {
          'name': 'details',
          'kind': 'form',
          'sectionId': 'RGE-DET',
          'formFields': [
            {'name': 'code', 'label': 'Code', 'type': 'String'},
            {'name': 'label', 'label': 'Label', 'type': 'String'},
            // uamtc10: derived values. `score` is the product of an enum
            // (its 1-based position), a number of this form and a number of
            // the sibling form `RGE-EXT`; `rank` ranks the entries by it;
            // `noteCount` counts only this entry's own notes (`./`).
            {
              'name': 'level',
              'label': 'Level',
              'type': 'Level',
              'enumValues': ['low', 'mid', 'high'],
            },
            {'name': 'factor', 'label': 'Factor', 'type': 'double'},
            // uamtc11: a yes/no fact that may legitimately be open — the
            // model's `DecisionState` — rather than a bool forced either way.
            {
              'name': 'decided',
              'label': 'Decided',
              'type': 'DecisionState',
              'enumValues': ['yes', 'no', 'depends', 'undecided'],
            },
            {
              'name': 'score',
              'label': 'Score',
              'type': 'double',
              'productOf': ['level', 'factor', 'RGE-EXT.boost'],
            },
            {'name': 'rank', 'label': 'Rank', 'type': 'int', 'rankOf': 'score'},
            {
              'name': 'noteCount',
              'label': 'Note Count',
              'type': 'int',
              'countOf': ['./RGN'],
            },
          ],
        },
        {
          'name': 'extra',
          'kind': 'form',
          'sectionId': 'RGE-EXT',
          'formFields': [
            {'name': 'boost', 'label': 'Boost', 'type': 'int'},
          ],
        },
        // sauvoc3: a summary section beside the notes, counting them with a
        // parent-scoped target (`../RGN`), as a group summary counts the
        // group's list beside it.
        {
          'name': 'summary',
          'kind': 'section',
          'type': 'EntrySummary',
          'sectionId': 'RGS',
        },
        {
          'name': 'notes',
          'kind': 'list',
          'sectionId': 'RGN-LST',
          'sectionIdPattern': 'RGN-xxx',
          'elementType': 'EntryNote',
          'elementIsComplex': true,
        },
      ],
    },
    'RequiredEntry': {
      'name': 'RequiredEntry',
      'sectionId': 'RQE',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'RQE'},
        },
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.dataAccess'],
          },
        },
      ],
      'fields': [
        {
          'name': 'content',
          'kind': 'form',
          'formFields': [
            {
              'name': 'label',
              'label': 'Label',
              'type': 'String',
              'required': true,
            },
            {'name': 'remark', 'label': 'Remark', 'type': 'String'},
          ],
        },
        {
          'name': 'details',
          'kind': 'form',
          'sectionId': 'RQE-DET',
          'formFields': [
            {
              'name': 'title',
              'label': 'Title',
              'type': 'String',
              'required': true,
            },
            {'name': 'note', 'label': 'Note', 'type': 'String'},
          ],
        },
      ],
    },
    'EntrySummary': {
      'name': 'EntrySummary',
      'sectionId': 'RGS',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'RGS'},
        },
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.dataAccess'],
          },
        },
      ],
      'fields': [
        {
          'name': 'content',
          'kind': 'form',
          'formFields': [
            {
              'name': 'noteTotal',
              'label': 'Note Total',
              'type': 'int',
              'countOf': ['../RGN'], // shipped-path: not a path
            },
          ],
        },
      ],
    },
    'EntryNote': {
      'name': 'EntryNote',
      'sectionId': 'RGN',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'RGN'},
        },
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.dataAccess'],
          },
        },
      ],
      'fields': [
        {
          'name': 'details',
          'kind': 'form',
          'sectionId': 'RGN-DET',
          'formFields': [
            {'name': 'text', 'label': 'Text', 'type': 'String'},
          ],
        },
      ],
    },
    'RegistryLink': {
      'name': 'RegistryLink',
      'sectionId': 'RGL',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'RGL'},
        },
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.dataAccess'],
          },
        },
      ],
      'fields': [
        {
          'name': 'details',
          'kind': 'form',
          'sectionId': 'RGL-DET',
          'formFields': [
            {
              'name': 'entryCode',
              'label': 'Entry Code',
              'type': 'String',
              'refersTo': ['RGE.code'],
            },
            {
              'name': 'entryId',
              'label': 'Entry Id',
              'type': 'String',
              'refersTo': ['RGE.@sectionId'],
            },
            {
              // A disjunction: the value may name a `code` OR an item
              // section id, and a comma-separated value resolves segment
              // by segment.
              'name': 'anyRefs',
              'label': 'Any Refs',
              'type': 'String',
              'refersTo': ['RGE.code', 'RGE.@sectionId'],
              'multiple': true,
            },
            {
              // Two registries of different classes: a segment resolves
              // when either declares it — an entry id or a link id.
              'name': 'crossRefs',
              'label': 'Cross Refs',
              'type': 'String',
              'refersTo': ['RGE.@sectionId', 'RGL.@sectionId'],
              'multiple': true,
            },
            // vsctsa43: two stated counts over the same registry — every
            // entry, and only the entries whose own form says `code: ALPHA`.
            {
              'name': 'entryCount',
              'label': 'Entry Count',
              'type': 'int',
              'countOf': ['RGE'],
            },
            {
              'name': 'alphaCount',
              'label': 'Alpha Count',
              'type': 'int',
              'countOf': ['RGE.code=ALPHA'],
            },
            // sauvoc9: alternatives (`a|b`) in a countOf filter — the entries
            // whose code is ALPHA or BETA.
            {
              'name': 'eitherCount',
              'label': 'Either Count',
              'type': 'int',
              'countOf': ['RGE.code=ALPHA|BETA'],
            },
          ],
        },
      ],
    },
    'Choice': {
      'name': 'Choice',
      'sectionId': 'CHO',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'CHO'},
        },
        {
          'name': 'OneOf',
          'arguments': {'discriminator': 'kind'},
        },
        {
          'name': 'NoArtifact',
          'arguments': {'reason': 'NoArtifactReason.container'},
        },
      ],
      'fields': [
        {
          'name': 'selector',
          'kind': 'form',
          'sectionId': 'CHO-SEL',
          'formFields': [
            {
              'name': 'kind',
              'label': 'Kind',
              'type': 'ChoiceKind',
              'enumValues': ['alpha', 'beta'],
            },
          ],
        },
        // Two subsections for `alpha` — so the "more than one populated
        // subsection for the chosen case" branch is reachable — one for
        // `beta`, and one common subsection carrying no `@Case` at all,
        // which is legal under every choice.
        {
          'name': 'alphaPart',
          'kind': 'complex',
          'sectionId': 'CHO-ALP',
          'type': 'ChoicePart',
          'annotations': [
            {
              'name': 'Case',
              'arguments': {'value': 'ChoiceKind.alpha'},
            },
          ],
        },
        {
          'name': 'alphaExtra',
          'kind': 'complex',
          'sectionId': 'CHO-AL2',
          'type': 'ChoicePart',
          'annotations': [
            {
              'name': 'Case',
              'arguments': {'value': 'ChoiceKind.alpha'},
            },
          ],
        },
        {
          'name': 'betaPart',
          'kind': 'complex',
          'sectionId': 'CHO-BET',
          'type': 'ChoicePart',
          'annotations': [
            {
              'name': 'Case',
              'arguments': {'value': 'ChoiceKind.beta'},
            },
          ],
        },
        {
          'name': 'commonPart',
          'kind': 'complex',
          'sectionId': 'CHO-COM',
          'type': 'ChoicePart',
        },
      ],
    },
    'ChoicePart': {
      'name': 'ChoicePart',
      'annotations': [
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.text'],
          },
        },
      ],
      'fields': [
        {'name': 'note', 'kind': 'content'},
      ],
    },
    'Sidecar': {
      'name': 'Sidecar',
      'sectionId': 'SIDE',
      // Deliberately carries NO routing verdict: a bare `@Document` root is
      // structurally exempt from `ROUTE-TOTAL` (a root is the document, not
      // a section of it). It is the fixture's only unannotated class, so a
      // port that treats "no verdict" as an unconditional hard error fails
      // here rather than only on a real specification.
      'annotations': [
        {
          'name': 'Document',
          'arguments': {'title': 'Sidecar Document'},
        },
        {
          'name': 'SectionId',
          'arguments': {'id': 'SIDE'},
        },
      ],
      'fields': [
        {
          // Refers into `Demo`'s registry, which this root does NOT reach —
          // the cross-document case the instance tier must pass over.
          'name': 'details',
          'kind': 'form',
          'sectionId': 'SIDE-DET',
          'formFields': [
            {
              'name': 'entryCode',
              'label': 'Entry Code',
              'type': 'String',
              'refersTo': ['RGE.code'],
            },
          ],
        },
      ],
    },
    'Control': {
      'name': 'Control',
      'sectionId': 'CTRL',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'CTRL'},
        },
        // The fixture's `@FollowUpKind` subtree. `Control` is POPULATED by
        // `_buildDocument` ('Controlled summary' / 'ctrl-owner'), so its
        // absence from every extract is an assertion rather than an
        // accident of an empty section.
        {
          'name': 'FollowUpKind',
          'arguments': {
            'processes': ['FollowUpProcess.doc'],
            'note': 'delivered as operator documentation, not as code',
          },
        },
      ],
      'fields': [
        // `summary` keeps a field-level content key (`CTRL-SUM summary:`);
        // `owner` is id-less and keeps a bare content key (`owner:`).
        {'name': 'summary', 'kind': 'content', 'sectionId': 'CTRL-SUM'},
        {'name': 'owner', 'kind': 'content'},
      ],
    },
    // The target of `Demo.notes`, the fixture's one `section`-kind member.
    // Kept to a single content leaf on purpose: what the case has to pin is
    // the KIND — that a section collapses and keys on its class id — not a
    // new leaf shape. Its own id (`NOTE`) is what the id-less `notes` member
    // falls back to.
    'Notes': {
      'name': 'Notes',
      'sectionId': 'NOTE',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'NOTE'},
        },
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.text'],
          },
        },
      ],
      'fields': [
        {'name': 'body', 'kind': 'content', 'sectionId': 'NOTE-BDY'},
        // A WRAPPER section (`TextSection`): `section` kind with no `type`,
        // because the wrapper class is not exported. Its text is stored at its
        // own path, and it has no id of its own, so it is transparent (SOM
        // §11.6): no heading, its text in the owner's body. Its meta node
        // carries the OWNER's class name (`Notes`), so a codec that derives
        // the heading id from `className` writes the owner's id (`NOTE`), and
        // a validator that allows content only on value leaves and forms
        // reports `kindMismatch` — both found authoring a real Blueprint.
        {
          'name': 'remarks',
          'kind': 'section',
          'contentType': 'text',
          'sectionType': 'TextSection',
        },
      ],
    },
    'Mixed': {
      'name': 'Mixed',
      'annotations': [
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.text'],
          },
        },
      ],
      'fields': [
        {
          'name': 'content',
          'kind': 'form',
          'formFields': [
            {'name': 'lead', 'label': 'Lead', 'type': 'String'},
            {'name': 'risk', 'label': 'Risk', 'type': 'String'},
          ],
        },
        {'name': 'narrative', 'kind': 'content'},
        {'name': 'tail', 'kind': 'content'},
        {
          'name': 'alt',
          'kind': 'form',
          'formFields': [
            {'name': 'lead', 'label': 'Lead', 'type': 'String'},
          ],
        },
      ],
    },
    'Item': {
      'name': 'Item',
      // YRD4: class-level @Headline default — drives the item title stem
      // ('Task 1', 'Task 2') instead of itemTitleStem('Item').
      'headline': 'Task',
      'annotations': [
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.form'],
          },
        },
      ],
      'fields': [
        // Deliberately id-less: the transparent body-region member.
        {'name': 'label', 'kind': 'content'},
        {
          'name': 'status',
          'kind': 'enum',
          'sectionId': 'STS',
          'enumType': 'Status',
          'enumValues': ['open', 'done'],
        },
      ],
    },
    'Card': {
      'name': 'Card',
      // The fixture's one carrier of the traceability annotations and of a
      // class doc comment. Without them the `mapsTo`/`detailedIn` query
      // filters could only ever be pinned as "matches nothing", which a
      // runtime that never implemented them satisfies just as well as one
      // that did, and the doc-comment branch of headline resolution would
      // never be reached. Card is the right carrier: nothing else reads
      // these three (no md, docspecs or reflection golden mentions them),
      // so they discriminate the query surface without moving anything
      // else.
      'mapsTo': 'CS00-CARD',
      'detailedIn': 'BP00-CARDS',
      'doc': 'A card entry.',
      'annotations': [
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.viewState'],
          },
        },
      ],
      'fields': [
        {
          // The section's OWN form (transparent, id-less `content` member).
          'name': 'content',
          'kind': 'form',
          'formFields': [
            {'name': 'note', 'label': 'Note', 'type': 'String'},
            // The code-field rule on the transparent-form parse path, which is
            // a different branch from an id-bearing form's in every port.
            {
              'name': 'selector',
              'label': 'Selector',
              'type': 'String',
              'code': true,
            },
          ],
        },
      ],
    },
    // SOM §11.2 / phase 8: a generation-unit entry and its area mapping.
    'Deliverable': {
      'name': 'Deliverable',
      'sectionId': 'DLV',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'DLV'},
        },
        {
          'name': 'NoArtifact',
          'arguments': {'reason': 'NoArtifactReason.generation'},
        },
      ],
      'fields': [
        {
          'name': 'content',
          'kind': 'form',
          'formFields': [
            {
              'name': 'unitId',
              'label': 'Unit Id',
              'type': 'String',
              'required': true,
            },
            {
              'name': 'kind',
              'label': 'Kind',
              'type': 'DeliverableKind',
              'enumValues': ['client', 'server', 'shared', 'other'],
            },
            {
              'name': 'deploymentTarget',
              'label': 'Deployment Target',
              'type': 'String',
            },
            {'name': 'component', 'label': 'Component', 'type': 'String'},
          ],
        },
        {
          'name': 'routes',
          'kind': 'list',
          'sectionId': 'DLR-LST',
          'sectionIdPattern': 'DLR-xxx',
          'elementType': 'DeliverableRoute',
          'elementIsComplex': true,
        },
        {
          'name': 'emitters',
          'kind': 'list',
          'sectionId': 'DLE-LST',
          'sectionIdPattern': 'DLE-xxx',
          'elementType': 'DeliverableEmitter',
          'elementIsComplex': true,
        },
      ],
    },
    // SOM §11.2 / phase 8: a standard emitter a unit ships (irspecs_ir.md §10).
    'DeliverableEmitter': {
      'name': 'DeliverableEmitter',
      'sectionId': 'DLE',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'DLE'},
        },
        {
          'name': 'NoArtifact',
          'arguments': {'reason': 'NoArtifactReason.generation'},
        },
      ],
      'fields': [
        {
          'name': 'content',
          'kind': 'form',
          'formFields': [
            {
              'name': 'emitter',
              'label': 'Emitter',
              'type': 'String',
              'required': true,
            },
            {'name': 'note', 'label': 'Note', 'type': 'String'},
          ],
        },
      ],
    },
    'DeliverableRoute': {
      'name': 'DeliverableRoute',
      'sectionId': 'DLR',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'DLR'},
        },
        {
          'name': 'NoArtifact',
          'arguments': {'reason': 'NoArtifactReason.generation'},
        },
      ],
      'fields': [
        {
          'name': 'content',
          'kind': 'form',
          'formFields': [
            {
              'name': 'area',
              'label': 'Area',
              'type': 'String',
              'required': true,
            },
            {
              'name': 'mapping',
              'label': 'Mapping',
              'type': 'String',
              'required': true,
            },
            {'name': 'note', 'label': 'Note', 'type': 'String'},
          ],
        },
      ],
    },
    'Meta': {
      'name': 'Meta',
      // The second `@NoArtifact` reason, and the one whose suppression is
      // OBSERVABLE: unlike `Registry`/`Choice`, `Meta` is populated
      // ('alice', the four tags), so a port that emits an unrouted class's
      // own leaves fails here.
      'annotations': [
        {
          'name': 'NoArtifact',
          'arguments': {'reason': 'NoArtifactReason.overview'},
        },
      ],
      'fields': [
        {'name': 'owner', 'kind': 'content', 'sectionId': 'OWNR'},
        {
          'name': 'tags',
          'kind': 'list',
          'elementType': 'String',
          'elementIsComplex': false,
        },
      ],
    },
    // 04a_rdv1: the element of the reference list `RGR-LST` — a `@Reference`
    // member, one form field `ref` naming a registry entry, as the model's
    // reference entries are shaped (`BIRURE-RULE-REF`).
    'RegistryRef': {
      'name': 'RegistryRef',
      'sectionId': 'RGR',
      'annotations': [
        {
          'name': 'SectionId',
          'arguments': {'id': 'RGR'},
        },
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.dataAccess'],
          },
        },
      ],
      'fields': [
        {
          'name': 'entryRef',
          'kind': 'form',
          'sectionId': 'RGR-REF',
          'annotations': [
            {
              'name': 'SectionId',
              'arguments': {'id': 'RGR-REF'},
            },
            {'name': 'Reference', 'arguments': {}},
          ],
          'formFields': [
            {
              'name': 'ref',
              'label': 'Ref',
              'type': 'String',
              'refersTo': ['RGE.@sectionId'],
            },
          ],
        },
      ],
    },
  },
};

/// The populated document the YAML/Markdown goldens are rendered from. Built
/// through the public mutation API so the stored sequence numbers are real.
SpecDocument _buildDocument() {
  final d = SpecDocument();
  d.setContent('DEMO/TTL', 'Hello');
  d.setContent('DEMO/SUM', 'Line one\nLine two\n\nLine four');
  d.setContent('DEMO/PRI', 'high');
  d.setContent('DEMO/CNT', '3');
  // The *populate* order here is deliberately neither the model's declaration
  // order (owner, contact, estimate, weight, tally, active, priority) nor
  // alphabetical (active, contact, estimate, owner, priority, weight). Keeping
  // the three distinct is the fixture's only defence against a runtime that
  // emits a form in whatever order its store happens to hold: the md/yaml
  // goldens and `projection_cases.json` pin declaration order, `state.json`
  // pins alphabetical, and a port that iterates its store now agrees with
  // neither. When the three coincided, four ports read the store and passed.
  // See SOM §9, "Form-field order". Do not "tidy" this back into order.
  //
  // YRD7: typed form-field values in their canonical plain-text store form —
  // exactly the strings somFormatInt(8) / somFormatDouble(2.5) /
  // somFormatBool(true) / somFormatEnumName('high', …) produce, so the yaml/md
  // goldens pin the typed fields' serialization as ordinary `FieldName: value`.
  d.setFormField('DEMO/DET', 'priority', 'high');
  d.setFormField('DEMO/DET', 'weight', '2.5');
  d.setFormField('DEMO/DET', 'owner', 'Bob');
  d.setFormField('DEMO/DET', 'active', 'true');
  d.setFormField('DEMO/DET', 'estimate', '8');
  // SOM §11.4 rule 8: rendered as an inline code span, so the
  // `](` stays literal instead of becoming a markdown link.
  d.setFormField('DEMO/DET', 'pattern', r'^[a-z0-9](-?[a-z0-9]){1,62}$');
  // A multi-line form value ending in a markdown list, followed (in model
  // order) by another field. SOM §11.4 rule 2 separates consecutive field
  // groups with one blank line; without it a markdown viewer reads the next
  // `Estimate:` line as a lazy continuation of the last list item. Pins, in all
  // nine ports, that the separator is emitted after a multi-line value and
  // that parse trims it back off (the value must not gain a trailing blank).
  d.setFormField(
    'DEMO/DET',
    'contact',
    'bob@example.com\n- on call: weekdays\n- backup: alice@example.com',
  );
  // A form **preamble** — free text before the first field line (SOM §11.4
  // rule 7). It rides in the same `content` slot a plain section's body uses,
  // so this pins the one shape a form section has that a non-form section does
  // not: content and form values at the same path, in both codecs.
  //
  // The second line is deliberately label-shaped AND shadows DET's *declared*
  // `owner` field. That makes the rule-3 escape load-bearing across all nine
  // ports: a runtime that emits the preamble unescaped writes a line the
  // parser will read back as `owner: this line is prose, not the field.`,
  // silently overwriting `Bob` — a byte-stable export that loses a value.
  d.setContent(
    'DEMO/DET',
    'Captured during the November review.\n'
        'Owner: this line is prose, not the field.',
  );
  final i1 = d.addListItem('DEMO/items');
  d.setContent('$i1/label', 'First');
  d.setContent('$i1/STS', 'open');
  final i2 = d.addListItem('DEMO/items');
  d.setContent('$i2/label', 'Second line A\nwith ```triple``` ticks');
  d.setContent('$i2/STS', 'done');
  // A genuine `*-LST` list (id `REF-LST`, pattern `REF-xxx`): its container
  // heads under `<!--[REF-LST]-->` with `<!--[REF-1]-->` items one level below.
  // A corpus value, not a citation: corpus/expected.tomspecs.md holds it.
  const specRef = 'spec §1.2'; // corpus/expected.tomspecs.md
  for (final ref in [specRef, 'ADR7']) {
    final r = d.addListItem('DEMO/REF-LST');
    d.setContent(r, ref);
  }
  // An item of a pattern list stores its id even when it equals the
  // positional default (`REF-2`, `CARD-2` below): the Markdown heading
  // carries that id and import stores it (SOM §11.6), so the YAML and the
  // Markdown route can only land in the same memory if the fixture does too.
  // Positional items stay covered by the pattern-less `items` and `tags`.
  d.setItemSectionId('DEMO/REF-LST-2', 'REF-2');
  // YRD3 fixtures: stored headlines + a stored (pattern-shaped, non-numeric)
  // item section id must round-trip through md AND yaml byte-stably.
  //  * a renamed fixed-section headline on a content leaf (`SUM`);
  //  * a form-section headline (`DET`) and a list-container headline (`items`);
  //  * item 1 of `REF-LST` carries stored id `REF-SPEC` (parses back as a
  //    stored id — non-numeric, so position is recovered as "next item") plus
  //    a stored headline (a scalar item: yaml `{headline, content}` mapping).
  d.setHeadline('DEMO/SUM', 'Executive Summary');
  d.setHeadline('DEMO/DET', 'Details & Contacts');
  d.setHeadline('DEMO/items', 'Work Items');
  d.setItemSectionId('DEMO/REF-LST-1', 'REF-SPEC');
  d.setHeadline('DEMO/REF-LST-1', 'Reference to the Spec');
  // Card 1 gets a stored (pattern-shaped, non-numeric) item section id and a
  // stored headline (YRD3 stores). Card 2 stores the default id `CARD-2` and
  // keeps the derived item title. The ordinary `note` field lands in the
  // form store.
  final c1 = d.addListItem('DEMO/CARD-LST');
  d.setItemSectionId(c1, 'CARD-ALPHA');
  d.setHeadline(c1, 'Alpha Card');
  d.setFormField('$c1/content', 'note', 'first card');
  final c2 = d.addListItem('DEMO/CARD-LST', sectionId: 'CARD-2');
  d.setFormField('$c2/content', 'note', 'second card');
  d.setContent('DEMO/META/OWNR', 'alice');
  // Scalar list exercising the YAML 1.1-special quoting rule (SOM §12.5):
  // `on`/`no` are 1.1-only booleans and `1:30` is a 1.1 sexagesimal int — all
  // three parse as plain strings under YAML 1.2 (Dart) but as bool/number under
  // YAML 1.1 (PyYAML). The emitter must quote them so every runtime reads back
  // the exact string. `plain` proves an ordinary scalar still emits plainly.
  final tags = ['on', 'no', '1:30', 'plain'];
  for (final tag in tags) {
    final t = d.addListItem('DEMO/META/tags');
    d.setContent(t, tag);
  }
  // A class-level-only section (`Control`, id `CTRL`): its container heads under
  // `CTRL control:` even though the `control` field has no id, while its leaves
  // keep their own content keys (`CTRL-SUM summary:` / bare `owner:`).
  d.setContent('DEMO/control/CTRL-SUM', 'Controlled summary');
  d.setContent('DEMO/control/owner', 'ctrl-owner');
  // The `section`-kind member (`Notes`, class id `NOTE`, id-less field). It is
  // POPULATED rather than declared-only so the md/yaml codecs are exercised on
  // a section node too: the resolver and the codecs are separate risks, and a
  // declared-but-empty member would have pinned only the first.
  d.setContent('DEMO/notes/NOTE-BDY', 'Section-kind body');
  // The wrapper section under `Notes`: transparent, so its text renders in
  // the Notes heading's body and parses back to this path (the first and only
  // non-form body slot there).
  d.setContent('DEMO/notes/remarks', 'Wrapper-section text');
  // SOM §11.6 slot markers, SOM §11.2 headline line breaks, SOM §11.3 blank lines: a
  // two-line headline, a form preamble that is not the default target, a
  // narrative after a form field, a second content slot, a label-shaped
  // narrative line, two blank lines kept as written, and a second form whose
  // `Lead` label the first form shares.
  d.setHeadline('DEMO/MIX', 'Mixed\nslots');
  d.setContent('DEMO/MIX/content', '*Extrapolated.*');
  d.setFormField('DEMO/MIX/content', 'lead', 'Ada');
  d.setFormField('DEMO/MIX/content', 'risk', 'low');
  d.setContent(
    'DEMO/MIX/narrative',
    'First narrative.\n\nAfter a blank line.\nLead: label-shaped prose',
  );
  d.setContent('DEMO/MIX/tail', 'Tail text.');
  d.setFormField('DEMO/MIX/alt', 'lead', 'Bob');
  // SOM §11.2 `units`: a section carrying codeSpec AND units (`TTL`, both keys
  // in one heading comment, the scalar-promotion mapping in yaml) and a
  // section carrying units alone (`notes`), which the extract hands down to
  // every entry beneath it. Both ids are declared by the register.
  d.setCodeSpec('DEMO/TTL', 'DemoTitle');
  d.setUnits('DEMO/TTL', 'demo_server');
  d.setUnits('DEMO/notes', 'demo_client,demo_server');
  // Pattern-list items store their positional ids, as `REF-2` does above.
  final u1 = d.addListItem('DEMO/DLV-LST', sectionId: 'DLV-1');
  d.setFormField('$u1/content', 'unitId', 'demo_client');
  d.setFormField('$u1/content', 'kind', 'client');
  d.setFormField('$u1/content', 'component', 'ARCM-COMP-UI');
  // Both units map CE-NV, so an entry routed there with no stored units goes
  // to both by default, in register order (the extract's `units`).
  final n1 = d.addListItem('$u1/DLR-LST', sectionId: 'DLR-1');
  d.setFormField('$n1/content', 'area', 'CE-NV');
  d.setFormField('$n1/content', 'mapping', 'dart-tom');
  final u2 = d.addListItem('DEMO/DLV-LST', sectionId: 'DLV-2');
  d.setFormField('$u2/content', 'unitId', 'demo_server');
  d.setFormField('$u2/content', 'kind', 'server');
  d.setFormField('$u2/content', 'deploymentTarget', 'DEPTAR-DEPL-API');
  final r1 = d.addListItem('$u2/DLR-LST', sectionId: 'DLR-1');
  d.setFormField('$r1/content', 'area', 'CE-DB');
  d.setFormField('$r1/content', 'mapping', 'dart-tom');
  final r2 = d.addListItem('$u2/DLR-LST', sectionId: 'DLR-2');
  d.setFormField('$r2/content', 'area', 'CE-NV');
  d.setFormField('$r2/content', 'mapping', 'dart-tom');
  // The server ships the OpenAPI document of its contract (irspecs_ir.md §10).
  final e1 = d.addListItem('$u2/DLE-LST', sectionId: 'DLE-1');
  d.setFormField('$e1/content', 'emitter', 'openapi');
  return d;
}

List<Map<String, dynamic>> _reflectionCases(SpecModel model) {
  final refl = SpecReflection(model);
  Map<String, dynamic> caseFor(String path) {
    final r = refl.resolve(path);
    return {
      'path': path,
      'resolves': r != null,
      'kind': r?.kind.name,
      'field': r?.field?.name,
      'targetClass': r?.targetClass?.name,
      'isValueLeaf': r?.isValueLeaf ?? false,
    };
  }

  return [
    'DEMO',
    'DEMO/TTL',
    'DEMO/SUM',
    'DEMO/PRI',
    'DEMO/CNT',
    'DEMO/DET',
    'DEMO/items',
    'DEMO/items-1',
    'DEMO/items-1/label',
    'DEMO/items-1/STS',
    // The `*-LST` container path and one of its positional items.
    'DEMO/REF-LST',
    'DEMO/REF-LST-1',
    // The card list container, one item, and its own (transparent
    // `content`) form node.
    'DEMO/CARD-LST',
    'DEMO/CARD-LST-1',
    'DEMO/CARD-LST-1/content',
    'DEMO/META',
    'DEMO/META/OWNR',
    'DEMO/META/tags',
    'DEMO/META/tags-1',
    // The class-level-only section and its two leaves (YR02).
    'DEMO/control',
    'DEMO/control/CTRL-SUM',
    'DEMO/control/owner',
    // The `section` kind (SOM §7.1): the node itself, and one leaf BENEATH it —
    // the second case is the load-bearing one, because a port that fails to
    // collapse a section into its target class resolves the parent correctly
    // and everything under it not at all.
    'DEMO/notes',
    'DEMO/notes/NOTE-BDY',
    'DEMO/ghost',
    'DEMO/items-1/ghost',
    'WRONG',
  ].map(caseFor).toList();
}

List<Map<String, dynamic>> _validationCases(SpecModel model) {
  final useCaseModel = SpecModel.fromJson(_useCaseMeta());
  // A case validated with [model] — a corpus model file other than
  // `model.meta.json` — names it under `model`; the replay loads it.
  Map<String, dynamic> caseFor(
    String name,
    Map<String, Object?> state, {
    String? modelFile,
  }) {
    final d = SpecDocument()..loadJson(state);
    final errs = validateDocument(
      modelFile == null ? model : useCaseModel,
      d,
    ).map((e) => {'path': e.path, 'code': e.code.name}).toList();
    return {
      'name': name,
      if (modelFile != null) 'model': modelFile,
      'state': state,
      'errors': errs,
    };
  }

  return [
    caseFor('valid', _buildDocument().toJson()),
    caseFor('dangling', {
      'content': {'DEMO/ghost': 'x'},
    }),
    caseFor('kindMismatch', {
      'content': {'DEMO/items': 'x'},
    }),
    // The one non-leaf that may carry content: a form node, whose content is
    // the preamble (SOM §11.4 rule 7). Pinned as its own case rather than left
    // to ride on `valid`, because the two say different things — `valid` would
    // still pass if the exemption were widened to every non-leaf, and this case
    // sits directly beside the `kindMismatch` one that proves it was not.
    caseFor('formPreamble', {
      'content': {'DEMO/DET': 'free text above the fields'},
    }),
    caseFor('unknownFormField', {
      'forms': {
        'DEMO/DET': {'bogus': 'v'},
      },
    }),
    // An enum-typed form field holding a token its enum does not declare is
    // reported; an EMPTY value is absence, not a bad value (tsdocd2). Both
    // were first committed straight into the table, so a regeneration
    // dropped them — they are generated here now.
    caseFor('enumValueUnknown', {
      'forms': {
        'DEMO/DET': {'priority': 'urgent'},
      },
    }),
    caseFor('enumValueEmptyIsAbsence', {
      'forms': {
        'DEMO/DET': {'priority': ''},
      },
    }),
    // A typed field holding text its type cannot read is reported, in a form
    // and in a scalar leaf; readable text and empty text are not.
    caseFor('valueTypeMismatch', {
      'content': {'DEMO/CNT': 'abc', 'DEMO/RTO': '2.5'},
      'forms': {
        'DEMO/DET': {
          'estimate': 'lots',
          'active': 'yes',
          'weight': '',
          'tally': '7',
        },
      },
    }),
    caseFor('minItems', {
      'lists': {
        'DEMO/items': {
          'seq': 1,
          'items': ['DEMO/items-1'],
        },
      },
    }),
    // --- csrf3: the two instance-tier checks ------------------------------
    //
    // Every case below is rooted in `DEMO` unless it says otherwise, so the
    // registry `RGE` is in scope and the reference check actually decides.
    caseFor(
      'referencesResolve',
      _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'BETA, RGE-2',
      ),
    ),
    caseFor(
      'danglingReference',
      _registryState(
        // One miss per target shape: an unknown `code`, an unknown item section
        // id, and a two-segment disjunction whose second segment resolves in
        // neither registry (the first still does, so exactly one error).
        entryCode: 'GAMMA',
        entryId: 'RGE-9',
        anyRefs: 'ALPHA, NOPE',
      ),
    ),
    // spchk1: a reference to an `@sectionId` registry also resolves by the
    // number the entry's headline starts with (`ALP-01`) and by the entry's
    // whole headline, each when exactly one entry of the field's targets
    // carries it.
    caseFor('referenceByHeadlineAlias', () {
      final state = _registryState(
        entryCode: 'ALPHA',
        entryId: 'ALP-01',
        anyRefs: 'Beta entry, ALPHA',
        crossRefs: 'ALP-01, Beta entry',
      );
      state['headlines'] = {
        'DEMO/REG/RGE-LST-1': 'ALP-01 — Alpha entry',
        'DEMO/REG/RGE-LST-2': 'Beta entry',
      };
      return state;
    }()),
    // An alias two entries carry names none of them: the headline both
    // entries share, and a headline number an entry of the second target
    // registry carries too, dangle; a code is never read as an alias.
    caseFor('referenceAliasAmbiguous', () {
      final state = _registryState(
        entryCode: 'Alpha entry',
        entryId: 'Same name',
        anyRefs: 'ALPHA',
        crossRefs: 'ALP-01',
      );
      (state['forms'] as Map<String, Object?>)['DEMO/REG/RGE-LST-3/RGE-DET'] = {
        'code': 'GAMMA',
        'label': 'Gamma',
      };
      final entries =
          (state['lists'] as Map<String, Object?>)['DEMO/REG/RGE-LST']
              as Map<String, Object?>;
      entries['seq'] = 3;
      entries['items'] = [
        'DEMO/REG/RGE-LST-1',
        'DEMO/REG/RGE-LST-2',
        'DEMO/REG/RGE-LST-3',
      ];
      state['headlines'] = {
        'DEMO/REG/RGE-LST-1': 'ALP-01 — Alpha',
        'DEMO/REG/RGE-LST-2': 'Same name',
        'DEMO/REG/RGE-LST-3': 'Same name',
        'DEMO/REG/RGL-LST-1': 'ALP-01 — Link',
      };
      return state;
    }()),
    // spchk2: section ids named in prose. `[ID]` names a section of the
    // document — an item (`RGE-ALPHA`, positional `RGE-2`) or a fixed section
    // (`DEMO`, `RGE-LST`); a bare id of a registry in scope (`RGE-2`) too. A
    // code span, `[x]`, `[1]` and an id of no registry (`UTF-8`) name none.
    caseFor('proseReferencesResolve', () {
      final state = _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA',
      );
      (state['forms'] as Map<String, Object?>)['DEMO/REG/RGE-LST-1/RGE-DET'] = {
        'code': 'ALPHA',
        'label':
            'Follows [RGE-ALPHA] and RGE-2 under [DEMO] and [RGE-LST]; '
            '`RGE-9` is code, [x] and [1] name nothing, UTF-8 neither.',
      };
      return state;
    }()),
    // A `[ID]` naming no section, and a bare id of a registry in scope no
    // entry declares, are reported, each once per value.
    caseFor('danglingProseReference', () {
      final state = _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA',
      );
      (state['forms'] as Map<String, Object?>)['DEMO/REG/RGE-LST-1/RGE-DET'] = {
        'code': 'ALPHA',
        'label': 'Follows [RGE-9], RGE-ZETA and again [RGE-9].',
      };
      return state;
    }()),
    // spchk3: the shape of a use case (phase 13), on the fixture model
    // `use_cases.meta.json`. A use case whose steps run 1 … n and whose
    // extensions carry their branch step's number, branch and resume in it,
    // and name a resume step exactly when they resume, is clean; an
    // extension without a label is not read.
    caseFor(
      'useCaseShapeHolds',
      _useCaseState(
        extensions: const [
          ('2a Credit limit', 'STP-A2', 'resumeAtStep', 'STP-A3'),
          ('2b Stock missing', 'STP-A2', 'endFlow', ''),
          ('No label at all', 'STP-A1', 'endFlow', ''),
        ],
      ),
      modelFile: 'use_cases.meta.json',
    ),
    caseFor(
      'useCaseStepNumbering',
      _useCaseState(numbers: const ['1', '3', '2']),
      modelFile: 'use_cases.meta.json',
    ),
    // A label naming another step, and a label used twice.
    caseFor(
      'extensionLabelMismatch',
      _useCaseState(
        extensions: const [
          ('3a Wrong step', 'STP-A2', 'endFlow', ''),
          ('2a First', 'STP-A2', 'endFlow', ''),
          ('2a Again', 'STP-A2', 'endFlow', ''),
        ],
      ),
      modelFile: 'use_cases.meta.json',
    ),
    // A branch step and a resume step of the other use case.
    caseFor(
      'extensionTargetForeign',
      _useCaseState(
        extensions: const [
          ('1a Elsewhere', 'STP-B1', 'resumeAtStep', 'STP-B2'),
        ],
      ),
      modelFile: 'use_cases.meta.json',
    ),
    // A resuming extension without its resume step, and an ending one with
    // one.
    caseFor(
      'resumeStepMissing',
      _useCaseState(
        extensions: const [
          ('1a Resumes', 'STP-A1', 'resumeAtStep', ''),
          ('2a Ends', 'STP-A2', 'endFlow', 'STP-A3'),
        ],
      ),
      modelFile: 'use_cases.meta.json',
    ),
    // A reference is skipped, not reported, when the document's own root
    // cannot reach the target registry: `Sidecar` reaches no registry, so its
    // unresolvable reference is a cross-document one and stays silent.
    caseFor('crossDocumentReferenceSkipped', {
      'forms': {
        'SIDE/SIDE-DET': {'entryCode': 'NOT-A-CODE'},
      },
    }),
    // …but the skip is about *scope*, not about the field: the same document
    // that also populates `Demo` brings `RGE` into scope, and then it fires.
    caseFor('crossDocumentReferenceInScope', () {
      final state = _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA',
      );
      (state['forms'] as Map<String, Object?>)['SIDE/SIDE-DET'] = {
        'entryCode': 'NOT-A-CODE',
      };
      return state;
    }()),
    // vsctsa43: a stated count holds to the entries the document has — all
    // of them (`RGE`), or those whose own form holds a value (`RGE.code=ALPHA`).
    caseFor(
      'countMatches',
      _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA',
        entryCount: '2',
        alphaCount: '1',
      ),
    ),
    // One wrong number and one that is no number at all: two findings.
    caseFor(
      'countMismatch',
      _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA',
        entryCount: '3',
        alphaCount: 'two',
      ),
    ),
    // sauvoc9: a count over alternatives (`RGE.code=ALPHA|BETA`) counts the
    // entries holding either value — both of them; a runtime that read the
    // filter as one literal value would count none.
    caseFor(
      'countAlternativesMatch',
      _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA',
        eitherCount: '2',
      ),
    ),
    caseFor(
      'countAlternativesMismatch',
      _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA',
        eitherCount: '1',
      ),
    ),
    // A field naming two registries accepts an id from either, and still
    // reports a segment neither declares.
    caseFor(
      'referenceAcrossRegistries',
      _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA',
        crossRefs: 'RGE-ALPHA, RGL-1',
      ),
    ),
    caseFor(
      'referenceAcrossRegistriesDangling',
      _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA',
        crossRefs: 'RGE-2, RGL-9',
      ),
    ),
    // uamtc10: values derived from other fields, and counts scoped to the
    // section holding the form. Entry 1 (level high = 3) and entry 2
    // (level mid = 2) both have factor 1.5 and boost 2.
    caseFor('derivedValuesMatch', _derivedState()),
    // 2.0 is not 2 × 1.5 × 2 = 6, and "lots" is no number: two findings.
    caseFor('productMismatch', _derivedState(score1: '2.0', score2: 'lots')),
    // Entry 2 scores lower (6) but ranks above entry 1 (9): the higher score
    // ranks below a lower one, reported at entry 1.
    caseFor('rankOutOfOrder', _derivedState(rank1: '2', rank2: '1')),
    // Two entries ranked 1: neither rank is used once.
    caseFor('rankDuplicate', _derivedState(rank1: '1', rank2: '1')),
    // Entry 1 has two notes of its own and entry 2 one; stating the
    // document's total (3) on entry 1 is wrong.
    caseFor('scopedCountMismatch', _derivedState(noteCount1: '3')),
    // sauvoc3: a count scoped to the parent of the section holding the form
    // (`../RGN` on the summary `RGS` beside entry 1's notes) counts entry 1's
    // two notes; the document's total (3) is wrong.
    caseFor('parentScopedCountMatches', _derivedState(noteTotal1: '2')),
    caseFor('parentScopedCountMismatch', _derivedState(noteTotal1: '3')),
    // uamtc11: typed enum fields. The open states are values like any other;
    // a bool spelled into the field, or a token in the wrong case, is not.
    caseFor(
      'decisionStateOpenValues',
      _enumState(level: 'high', decided: 'depends'),
    ),
    caseFor(
      'decisionStateRejectsBool',
      _enumState(level: 'high', decided: 'false'),
    ),
    caseFor(
      'enumValueIsCaseSensitive',
      _enumState(level: 'High', decided: 'undecided'),
    ),
    // uamtc16: a form the document holds must fill its required fields —
    // in a list item's class-level form, its member form, and a member form
    // outside any list (`DEMO/DET`). An absent form is not checked.
    caseFor('requiredFieldsFilled', _requiredState(label: 'A', title: 'T')),
    caseFor(
      'missingRequiredFieldInListItemForms',
      _requiredState(remark: 'r', note: 'n'),
    ),
    caseFor('missingRequiredFieldInMemberForm', {
      'forms': {
        'DEMO/DET': {'contact': 'someone'},
      },
    }),
    // uamtc17: a reference field without `multiple` takes one id — two
    // resolving ids in `entryId` are one multipleReferences — and every id of
    // a list is resolved on its own: two dangling ids in `anyRefs` are two
    // danglingReference findings.
    caseFor(
      'multipleReferencesInSingleField',
      _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA, RGE-2',
        anyRefs: 'ALPHA',
      ),
    ),
    caseFor(
      'everyDanglingIdOfAList',
      _registryState(
        entryCode: 'ALPHA',
        entryId: 'RGE-ALPHA',
        anyRefs: 'ALPHA, NOPE-1, NOPE-2',
      ),
    ),
    caseFor('oneOfCaseSelected', _choiceState('alpha', ['CHO-ALP', 'CHO-COM'])),
    // `beta` is populated while `alpha` is chosen — the common subsection is
    // always allowed and must not be reported alongside it.
    caseFor('oneOfCaseMismatch', _choiceState('alpha', ['CHO-BET', 'CHO-COM'])),
    // Two subsections bound to the *chosen* case: at most one may be present.
    caseFor(
      'oneOfCaseAmbiguous',
      _choiceState('alpha', ['CHO-ALP', 'CHO-AL2']),
    ),
    // Review annotations (SOM §11.9.5).
    caseFor('annotationsWellFormed', _annotationState()),
    caseFor('annotationMisplaced', {
      'forms': {
        'DEMO/DET': {
          'owner': 'Bob',
          'contact': 'bob@example.com\n\n> \u2b06\ufe0f (Alexis): not here',
        },
      },
    }),
    caseFor('annotationMalformed', {
      'content': {
        'DEMO/SUM':
            'Open {++ never closed.\n\n'
            'Nested {++ a {-- b --} ++} mark and {~~ no arrow ~~}.\n\n'
            '> \u2b06\ufe0f **C-x** bad id\n\n'
            '> \u2b06\ufe0f **C-2** a comment\n> **Answer:** not here\n\n'
            '> **\u2753 BQ90 no dash:** bad header\n>\n> **Answer:**',
      },
    }),
    caseFor('annotationMalformed: change comment quotes', {
      'content': {
        'DEMO/SUM':
            'After {~~ 30 ~> 15 ~~}{>> [~~ 30 ~> 15 why? <<} and '
            '{~~ a ~> b ~~}{>> [~~ a b ~~] why? <<}, but '
            '{>> [see FR-3] plain <<} and {++ x ++}{>> [++ x ++] fine <<}.',
      },
    }),
    // A question header's parenthesis must hold a change time (SOM §11.9.2,
    // §11.9.10); a team answer `**Answer (<time>):**` and a timed header are
    // well formed.
    caseFor('annotationMalformed: question times', {
      'content': {
        'DEMO/SUM':
            '> **\u2753 BQ-1 (yesterday) \u2014 Bad:** no time\n>\n'
            '> **Answer:**\n\n'
            '> **\u2753 BQ-2 (2026-11-07T14:05+01:00) \u2014 Good:** a time\n'
            '>\n> **Answer (2026-11-07T15:00Z):** yes',
      },
    }),
    caseFor('duplicateAnnotationId', {
      'content': {
        'DEMO/SUM':
            '> \u2b06\ufe0f **C-1** first\n\n> \u2b06\ufe0f **C-1** again',
        'DEMO/MIX/tail':
            '> **\u2753 BQ-1 \u2014 One:** a?\n>\n> **Answer:**\n\n'
            '> **\u2753 BQ-1 \u2014 Two:** b?\n>\n> **Answer:**',
      },
    }),
    // SOM §11.2 `units`, phase 8. Clean: a declared id on a routed leaf, and
    // units on `REG` — `Registry` routes nothing itself, but `RegistryEntry`
    // beneath it does, so the reachability half is what keeps it clean.
    caseFor(
      'generationUnitsValid',
      _unitsState(
        areas: ['CE-DB'],
        emitters: ['openapi', ' asyncapi ', 'markdown'],
        units: {'DEMO/TTL': 'u_a', 'DEMO/REG': 'u_a,u_b'},
      ),
    ),
    // `u_ghost` is declared by no entry; `u_a` is, so one finding.
    caseFor('unknownUnit', _unitsState(units: {'DEMO/TTL': 'u_a,u_ghost'})),
    // `Meta` carries `@NoArtifact(overview)` and reaches no routed class: the
    // section and its leaf both route nothing. A card item routes (`Card`
    // carries `@CodeSpecKind`), so it stays clean.
    caseFor(
      'unitsUnrouted',
      _unitsState(
        units: {
          'DEMO/META': 'u_a',
          'DEMO/META/OWNR': 'u_b',
          'DEMO/CARD-LST': 'u_a',
        },
      ),
    ),
    // The second entry declaring `u_a` is reported, at its own path.
    caseFor(
      'duplicateUnitId',
      _unitsState(
        entries: [
          {'unitId': 'u_a', 'component': 'ARCM-COMP-A'},
          {'unitId': 'u_a', 'deploymentTarget': 'DEPTAR-DEPL-B'},
        ],
      ),
    ),
    // An entry with a unit id and a kind but nothing it builds.
    caseFor(
      'unitBuildsNothing',
      _unitsState(
        entries: [
          {'unitId': 'u_a', 'component': 'ARCM-COMP-A'},
          {'unitId': 'u_b', 'kind': 'server'},
        ],
      ),
    ),
    // `db` and `CE-db` are no area codes; `CE-DB` is.
    caseFor('unitAreaMalformed', _unitsState(areas: ['db', 'CE-DB', 'CE-db'])),
    // `swagger` and `OpenAPI` name no standard emitter; `openapi` and `icu`
    // (stored with spaces) do.
    caseFor(
      'unitEmitterUnknown',
      _unitsState(emitters: ['openapi', 'swagger', ' icu ', 'OpenAPI']),
    ),
  ];
}

/// A document state for the SOM §11.2 / phase-8 cases: the generation-unit
/// register `DEMO/DLV-LST` holding [entries] (form values of each entry's
/// `content` form), mappings under the first entry with the [areas] given
/// (each with mapping `dart-tom`), the [emitters] under the first entry, and
/// the [units] stored per section path.
Map<String, Object?> _unitsState({
  List<Map<String, String>> entries = const [
    {'unitId': 'u_a', 'kind': 'client', 'component': 'ARCM-COMP-A'},
    {'unitId': 'u_b', 'kind': 'server', 'deploymentTarget': 'DEPTAR-DEPL-B'},
  ],
  List<String> areas = const [],
  List<String> emitters = const [],
  Map<String, String> units = const {},
}) {
  final d = SpecDocument();
  final items = <String>[];
  for (final entry in entries) {
    final item = d.addListItem('DEMO/DLV-LST');
    items.add(item);
    entry.forEach(
      (field, value) => d.setFormField('$item/content', field, value),
    );
  }
  for (final area in areas) {
    final route = d.addListItem('${items.first}/DLR-LST');
    d.setFormField('$route/content', 'area', area);
    d.setFormField('$route/content', 'mapping', 'dart-tom');
  }
  for (final emitter in emitters) {
    final item = d.addListItem('${items.first}/DLE-LST');
    d.setFormField('$item/content', 'emitter', emitter);
  }
  units.forEach(d.setUnits);
  return d.toJson();
}

/// A document state populating the csrf3 registry: two entries (item 1 with a
/// stored section id, item 2 anonymous so its id is positional) and one link
/// whose three reference fields carry [entryCode], [entryId] and [anyRefs].
Map<String, Object?> _registryState({
  required String entryCode,
  required String entryId,
  required String anyRefs,
  String? entryCount,
  String? alphaCount,
  String? eitherCount,
  String? crossRefs,
}) => {
  'forms': {
    'DEMO/REG/RGE-LST-1/RGE-DET': {'code': 'ALPHA', 'label': 'Alpha'},
    'DEMO/REG/RGE-LST-2/RGE-DET': {'code': 'BETA', 'label': 'Beta'},
    'DEMO/REG/RGL-LST-1/RGL-DET': {
      'entryCode': entryCode,
      'entryId': entryId,
      'anyRefs': anyRefs,
      'entryCount': ?entryCount,
      'alphaCount': ?alphaCount,
      'eitherCount': ?eitherCount,
      'crossRefs': ?crossRefs,
    },
  },
  'lists': {
    'DEMO/REG/RGE-LST': {
      'seq': 2,
      'items': ['DEMO/REG/RGE-LST-1', 'DEMO/REG/RGE-LST-2'],
      // Item 1 declares `RGE-ALPHA`; item 2 has no stored id, so its
      // effective id is the pattern with the position (`RGE-2`). Both
      // halves of the reserved `@sectionId` slot are therefore live.
      'ids': {'DEMO/REG/RGE-LST-1': 'RGE-ALPHA'},
    },
    'DEMO/REG/RGL-LST': {
      'seq': 1,
      'items': ['DEMO/REG/RGL-LST-1'],
    },
  },
};

/// A document state with one `RequiredEntry` whose class-level form holds
/// [label] / [remark] and whose member form holds [title] / [note] (uamtc16).
Map<String, Object?> _requiredState({
  String? label,
  String? remark,
  String? title,
  String? note,
}) => {
  'forms': {
    'DEMO/REG/RQE-LST-1/content': {'label': ?label, 'remark': ?remark},
    'DEMO/REG/RQE-LST-1/RQE-DET': {'title': ?title, 'note': ?note},
  },
  'lists': {
    'DEMO/REG/RQE-LST': {
      'seq': 1,
      'items': ['DEMO/REG/RQE-LST-1'],
    },
  },
};

/// A document state with one registry entry holding the enum fields [level]
/// and [decided] (uamtc11).
Map<String, Object?> _enumState({
  required String level,
  required String decided,
}) => {
  'forms': {
    'DEMO/REG/RGE-LST-1/RGE-DET': {
      'code': 'ALPHA',
      'level': level,
      'decided': decided,
    },
  },
  'lists': {
    'DEMO/REG/RGE-LST': {
      'seq': 1,
      'items': ['DEMO/REG/RGE-LST-1'],
    },
  },
};

/// A document state for the derived-value checks: two registry entries with
/// level, factor, a sibling-form boost, a stated score, rank and note count,
/// and three notes — two under entry 1, one under entry 2.
Map<String, Object?> _derivedState({
  String score1 = '9',
  String score2 = '6.0',
  String rank1 = '1',
  String rank2 = '2',
  String noteCount1 = '2',
  String? noteTotal1,
}) => {
  'forms': {
    // The summary beside entry 1's notes (`RGS`, a section of the entry):
    // `noteTotal` counts `../RGN`, the notes beneath the entry.
    if (noteTotal1 != null)
      'DEMO/REG/RGE-LST-1/RGS/content': {'noteTotal': noteTotal1},
    'DEMO/REG/RGE-LST-1/RGE-DET': {
      'code': 'ALPHA',
      'level': 'high',
      'factor': '1.5',
      'score': score1,
      'rank': rank1,
      'noteCount': noteCount1,
    },
    'DEMO/REG/RGE-LST-1/RGE-EXT': {'boost': '2'},
    'DEMO/REG/RGE-LST-2/RGE-DET': {
      'code': 'BETA',
      'level': 'mid',
      'factor': '1.5',
      'score': score2,
      'rank': rank2,
      'noteCount': '1',
    },
    'DEMO/REG/RGE-LST-2/RGE-EXT': {'boost': '2'},
    'DEMO/REG/RGE-LST-1/RGN-LST-1/RGN-DET': {'text': 'one'},
    'DEMO/REG/RGE-LST-1/RGN-LST-2/RGN-DET': {'text': 'two'},
    'DEMO/REG/RGE-LST-2/RGN-LST-1/RGN-DET': {'text': 'three'},
  },
  'lists': {
    'DEMO/REG/RGE-LST': {
      'seq': 2,
      'items': ['DEMO/REG/RGE-LST-1', 'DEMO/REG/RGE-LST-2'],
    },
    'DEMO/REG/RGE-LST-1/RGN-LST': {
      'seq': 2,
      'items': ['DEMO/REG/RGE-LST-1/RGN-LST-1', 'DEMO/REG/RGE-LST-1/RGN-LST-2'],
    },
    'DEMO/REG/RGE-LST-2/RGN-LST': {
      'seq': 1,
      'items': ['DEMO/REG/RGE-LST-2/RGN-LST-1'],
    },
  },
};

/// A document state choosing [kind] on the `@OneOf` container and populating
/// the subsections named by [populatedSectionIds].
Map<String, Object?> _choiceState(
  String kind,
  List<String> populatedSectionIds,
) => {
  'content': {
    for (final id in populatedSectionIds)
      'DEMO/REG/CHO/$id/note': 'body of $id',
  },
  'forms': {
    'DEMO/REG/CHO/CHO-SEL': {'kind': kind},
  },
};

/// A model-free sequence of document mutations with their expected results —
/// proves empty-clears, monotonic (never-reused) list sequence numbers, purge
/// on removal, and form/list bookkeeping.
List<Map<String, dynamic>> _operationsScript() => [
  {'op': 'isEmpty', 'expect': true},
  {'op': 'setContent', 'path': 'A/x', 'value': 'hi'},
  {'op': 'content', 'path': 'A/x', 'expect': 'hi'},
  {'op': 'isEmpty', 'expect': false},
  {'op': 'setContent', 'path': 'A/x', 'value': ''},
  {'op': 'content', 'path': 'A/x', 'expect': null},
  {'op': 'isEmpty', 'expect': true},
  {'op': 'setFormField', 'path': 'A/f', 'field': 'k', 'value': 'v'},
  {'op': 'formField', 'path': 'A/f', 'field': 'k', 'expect': 'v'},
  {'op': 'setFormField', 'path': 'A/f', 'field': 'k', 'value': ''},
  {'op': 'formField', 'path': 'A/f', 'field': 'k', 'expect': null},
  {'op': 'addListItem', 'listPath': 'A/l', 'expect': 'A/l-1'},
  {'op': 'addListItem', 'listPath': 'A/l', 'expect': 'A/l-2'},
  {'op': 'setContent', 'path': 'A/l-1/c', 'value': 'one'},
  {
    'op': 'listItems',
    'listPath': 'A/l',
    'expect': ['A/l-1', 'A/l-2'],
  },
  {'op': 'listItemCount', 'listPath': 'A/l', 'expect': 2},
  {'op': 'hasValuesUnder', 'prefix': 'A/l-1', 'expect': true},
  {'op': 'removeListItem', 'itemPath': 'A/l-1', 'expect': true},
  {'op': 'hasValuesUnder', 'prefix': 'A/l-1', 'expect': false},
  {
    'op': 'listItems',
    'listPath': 'A/l',
    'expect': ['A/l-2'],
  },
  {'op': 'addListItem', 'listPath': 'A/l', 'expect': 'A/l-3'},
  {'op': 'removeListItem', 'itemPath': 'A/l-9', 'expect': false},
  // YRD3: stored headlines — set/read, empty-clears, purge on item removal.
  {'op': 'setHeadline', 'path': 'A/h', 'value': 'Custom Heading'},
  {'op': 'headline', 'path': 'A/h', 'expect': 'Custom Heading'},
  {'op': 'isEmpty', 'expect': false},
  {'op': 'setHeadline', 'path': 'A/h', 'value': ''},
  {'op': 'headline', 'path': 'A/h', 'expect': null},
  {'op': 'setHeadline', 'path': 'A/l-3/t', 'value': 'Item Heading'},
  {'op': 'headline', 'path': 'A/l-3/t', 'expect': 'Item Heading'},
  {'op': 'removeListItem', 'itemPath': 'A/l-3', 'expect': true},
  {'op': 'headline', 'path': 'A/l-3/t', 'expect': null},
];

/// The generic-editor corpus (YRD7): a scripted sequence of typed, meta-
/// validated modifications executed against the corpus model by every
/// language's generic editor. Values in `value`/`expect` are JSON-typed
/// (number / bool / string / null), so each runtime asserts the *native*
/// typed reading, while `rawContent`/`rawFormField` pin the underlying
/// plain-text store form (`FieldName: value`). Enum values travel as
/// constant-name strings at this generic layer; out-of-domain names and
/// dangling/non-leaf paths must raise the language's argument error — on the
/// READ side (`valueThrows`, `formValueThrows`, `formFieldNamesThrows`,
/// `headlineThrows`) as strictly as on the write side, because a port that
/// answers `null` for a path that does not exist is indistinguishable from a
/// correct one on every non-throwing case.
///
/// All five conversion families of `spec_typed_values` are exercised here:
/// `int` (`DEMO/CNT`, `Details.estimate`), `double` (`DEMO/RTO`,
/// `Details.weight`), `num` (`DEMO/SCR`, `Details.tally`), `bool`
/// (`Details.active`) and enum names (`DEMO/PRI`, `Details.priority`) — each
/// through BOTH dispatches, the value leaf and the form field, since a port
/// wires those separately.
List<Map<String, dynamic>> _editorScript() => [
  // --- typed value leaves ------------------------------------------------
  {'op': 'setValue', 'path': 'DEMO/CNT', 'value': 3},
  {'op': 'value', 'path': 'DEMO/CNT', 'expect': 3},
  {'op': 'rawContent', 'path': 'DEMO/CNT', 'expect': '3'},
  {'op': 'setValue', 'path': 'DEMO/CNT', 'value': null},
  {'op': 'value', 'path': 'DEMO/CNT', 'expect': null},
  {'op': 'rawContent', 'path': 'DEMO/CNT', 'expect': null},
  {'op': 'setValue', 'path': 'DEMO/CNT', 'value': '12'},
  {'op': 'value', 'path': 'DEMO/CNT', 'expect': 12},
  {'op': 'rawContent', 'path': 'DEMO/CNT', 'expect': '12'},
  {'op': 'setValueThrows', 'path': 'DEMO/CNT', 'value': true},
  {'op': 'value', 'path': 'DEMO/CNT', 'expect': 12},
  // Text the type cannot read: the setter refuses it, and when it reaches the
  // store another way (a hand edit, a raw write) the typed read refuses it
  // too, rather than answering null as if the field were unset.
  {'op': 'setValueThrows', 'path': 'DEMO/CNT', 'value': 'abc'},
  {'op': 'value', 'path': 'DEMO/CNT', 'expect': 12},
  {'op': 'setContent', 'path': 'DEMO/CNT', 'value': 'abc'},
  {'op': 'valueUnreadable', 'path': 'DEMO/CNT'},
  {'op': 'setContent', 'path': 'DEMO/CNT', 'value': ''},
  // `double` LEAF (DEMO/RTO). `Details.weight` already covers the double
  // conversion through the form store; this covers the other dispatch, and
  // pins the rule that separates a faithful port from one that leans on its
  // own number-to-string: an integral double writes `4.0`, never `4`.
  {'op': 'setValue', 'path': 'DEMO/RTO', 'value': 2.5},
  {'op': 'value', 'path': 'DEMO/RTO', 'expect': 2.5},
  {'op': 'rawContent', 'path': 'DEMO/RTO', 'expect': '2.5'},
  {'op': 'setValue', 'path': 'DEMO/RTO', 'value': 4},
  {'op': 'value', 'path': 'DEMO/RTO', 'expect': 4.0},
  {'op': 'rawContent', 'path': 'DEMO/RTO', 'expect': '4.0'},
  // A String passes through VERBATIM even into a typed leaf, so the store
  // keeps `6` — the formatter never runs. Reading it back still parses as a
  // double, so `value` and `rawContent` legitimately disagree here.
  {'op': 'setValue', 'path': 'DEMO/RTO', 'value': '6'},
  {'op': 'value', 'path': 'DEMO/RTO', 'expect': 6.0},
  {'op': 'rawContent', 'path': 'DEMO/RTO', 'expect': '6'},
  {'op': 'setValueThrows', 'path': 'DEMO/RTO', 'value': true},
  {'op': 'setValueThrows', 'path': 'DEMO/RTO', 'value': 'abc'},
  {'op': 'setContent', 'path': 'DEMO/RTO', 'value': 'abc'},
  {'op': 'valueUnreadable', 'path': 'DEMO/RTO'},
  {'op': 'setValue', 'path': 'DEMO/RTO', 'value': null},
  {'op': 'value', 'path': 'DEMO/RTO', 'expect': null},
  {'op': 'rawContent', 'path': 'DEMO/RTO', 'expect': null},
  // `num` LEAF (DEMO/SCR) — the family whose rendering depends on the
  // *value*, not the declared type: the same field writes `7` for an
  // integral value and `7.5` for a fractional one. That is the opposite of
  // the `double` rule directly above, which is why both have to be here:
  // a port that implements one formatter for "any number" fails exactly
  // one of these two blocks whichever way it chose.
  {'op': 'setValue', 'path': 'DEMO/SCR', 'value': 7},
  {'op': 'value', 'path': 'DEMO/SCR', 'expect': 7},
  {'op': 'rawContent', 'path': 'DEMO/SCR', 'expect': '7'},
  {'op': 'setValue', 'path': 'DEMO/SCR', 'value': 7.5},
  {'op': 'value', 'path': 'DEMO/SCR', 'expect': 7.5},
  {'op': 'rawContent', 'path': 'DEMO/SCR', 'expect': '7.5'},
  {'op': 'setValue', 'path': 'DEMO/SCR', 'value': '9'},
  {'op': 'value', 'path': 'DEMO/SCR', 'expect': 9},
  {'op': 'rawContent', 'path': 'DEMO/SCR', 'expect': '9'},
  {'op': 'setValueThrows', 'path': 'DEMO/SCR', 'value': true},
  {'op': 'setValueThrows', 'path': 'DEMO/SCR', 'value': 'abc'},
  {'op': 'setContent', 'path': 'DEMO/SCR', 'value': 'abc'},
  {'op': 'valueUnreadable', 'path': 'DEMO/SCR'},
  {'op': 'setValue', 'path': 'DEMO/SCR', 'value': null},
  {'op': 'rawContent', 'path': 'DEMO/SCR', 'expect': null},
  // The same rule for a typed FORM field (Details.estimate is an int).
  {
    'op': 'setFormValueThrows',
    'path': 'DEMO/DET',
    'field': 'estimate',
    'value': 'lots',
  },
  {
    'op': 'setRawFormField',
    'path': 'DEMO/DET',
    'field': 'estimate',
    'value': 'lots',
  },
  {'op': 'formValueUnreadable', 'path': 'DEMO/DET', 'field': 'estimate'},
  {
    'op': 'setFormValue',
    'path': 'DEMO/DET',
    'field': 'estimate',
    'value': null,
  },
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'estimate', 'expect': null},
  // Enum leaf: validated constant-name strings.
  {'op': 'setValue', 'path': 'DEMO/PRI', 'value': 'high'},
  {'op': 'value', 'path': 'DEMO/PRI', 'expect': 'high'},
  {'op': 'rawContent', 'path': 'DEMO/PRI', 'expect': 'high'},
  {'op': 'setValueThrows', 'path': 'DEMO/PRI', 'value': 'urgent'},
  {'op': 'setValueThrows', 'path': 'DEMO/PRI', 'value': 5},
  {'op': 'value', 'path': 'DEMO/PRI', 'expect': 'high'},
  {'op': 'setValue', 'path': 'DEMO/PRI', 'value': null},
  {'op': 'value', 'path': 'DEMO/PRI', 'expect': null},
  {'op': 'setContent', 'path': 'DEMO/PRI', 'value': 'urgent'},
  {'op': 'value', 'path': 'DEMO/PRI', 'expect': null},
  {'op': 'setContent', 'path': 'DEMO/PRI', 'value': ''},
  // Plain content leaf.
  {'op': 'setValue', 'path': 'DEMO/TTL', 'value': 'Hello'},
  {'op': 'value', 'path': 'DEMO/TTL', 'expect': 'Hello'},
  {'op': 'setValue', 'path': 'DEMO/TTL', 'value': ''},
  {'op': 'value', 'path': 'DEMO/TTL', 'expect': null},
  {'op': 'rawContent', 'path': 'DEMO/TTL', 'expect': null},
  // Strict resolution: dangling and non-leaf paths are rejected.
  {'op': 'setValueThrows', 'path': 'DEMO/ghost', 'value': 'x'},
  {'op': 'setValueThrows', 'path': 'DEMO/items', 'value': 'x'},
  {'op': 'setValueThrows', 'path': 'DEMO/META', 'value': 'x'},
  {'op': 'setValueThrows', 'path': 'DEMO/DET', 'value': 'x'},
  // The READ side of the same strictness. `value`/`formValue` resolve the
  // path exactly as their write siblings do, and a port that made reads
  // "forgiving" all the way down — returning null for a path that does not
  // exist — would pass every other case in this file, because a null read
  // is indistinguishable from an unset leaf. Only asking for the error
  // separates "no value here" from "no such place".
  {'op': 'valueThrows', 'path': 'DEMO/ghost'},
  {'op': 'valueThrows', 'path': 'DEMO/items'},
  {'op': 'valueThrows', 'path': 'DEMO/DET'},
  {
    'op': 'formFieldNames',
    'path': 'DEMO/DET',
    'expect': [
      'owner',
      'contact',
      'estimate',
      'weight',
      'tally',
      'active',
      'priority',
      'pattern',
      'site',
    ],
  },
  {'op': 'formFieldNamesThrows', 'path': 'DEMO/CNT'},
  {'op': 'formValueThrows', 'path': 'DEMO/ghost', 'field': 'owner'},
  {'op': 'formValueThrows', 'path': 'DEMO/CNT', 'field': 'owner'},
  {'op': 'formValueThrows', 'path': 'DEMO/DET', 'field': 'bogus'},
  // --- typed form fields (int / double / num / bool / enum) --------------
  {'op': 'setFormValue', 'path': 'DEMO/DET', 'field': 'owner', 'value': 'Bob'},
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'owner', 'expect': 'Bob'},
  {
    'op': 'setFormValueThrows',
    'path': 'DEMO/DET',
    'field': 'owner',
    'value': 5,
  },
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'owner', 'expect': 'Bob'},
  {'op': 'setFormValue', 'path': 'DEMO/DET', 'field': 'estimate', 'value': 8},
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'estimate', 'expect': 8},
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'estimate',
    'expect': '8',
  },
  {
    'op': 'setFormValue',
    'path': 'DEMO/DET',
    'field': 'estimate',
    'value': '12',
  },
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'estimate', 'expect': 12},
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'estimate',
    'expect': '12',
  },
  {
    'op': 'setFormValueThrows',
    'path': 'DEMO/DET',
    'field': 'estimate',
    'value': true,
  },
  {'op': 'setFormValue', 'path': 'DEMO/DET', 'field': 'weight', 'value': 2.5},
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'weight', 'expect': 2.5},
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'weight',
    'expect': '2.5',
  },
  {'op': 'setFormValue', 'path': 'DEMO/DET', 'field': 'weight', 'value': 2},
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'weight', 'expect': 2.0},
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'weight',
    'expect': '2.0',
  },
  // The `num` form field. Same family as `DEMO/SCR` above, different
  // dispatch: `formValue`/`setFormValue` pick the converter from the FORM
  // FIELD's declared type, not from a resolved model node, so the two are
  // separate code paths in every port.
  {'op': 'setFormValue', 'path': 'DEMO/DET', 'field': 'tally', 'value': 3},
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'tally', 'expect': 3},
  {'op': 'rawFormField', 'path': 'DEMO/DET', 'field': 'tally', 'expect': '3'},
  {'op': 'setFormValue', 'path': 'DEMO/DET', 'field': 'tally', 'value': 3.25},
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'tally', 'expect': 3.25},
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'tally',
    'expect': '3.25',
  },
  {
    'op': 'setFormValueThrows',
    'path': 'DEMO/DET',
    'field': 'tally',
    'value': true,
  },
  {'op': 'setFormValue', 'path': 'DEMO/DET', 'field': 'tally', 'value': null},
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'tally', 'expect': null},
  {'op': 'rawFormField', 'path': 'DEMO/DET', 'field': 'tally', 'expect': null},
  {'op': 'setFormValue', 'path': 'DEMO/DET', 'field': 'active', 'value': true},
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'active', 'expect': true},
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'active',
    'expect': 'true',
  },
  {'op': 'setFormValue', 'path': 'DEMO/DET', 'field': 'active', 'value': false},
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'active', 'expect': false},
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'active',
    'expect': 'false',
  },
  {
    'op': 'setFormValue',
    'path': 'DEMO/DET',
    'field': 'priority',
    'value': 'high',
  },
  {
    'op': 'formValue',
    'path': 'DEMO/DET',
    'field': 'priority',
    'expect': 'high',
  },
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'priority',
    'expect': 'high',
  },
  // Out-of-domain enum name and unknown field are rejected; null clears.
  {
    'op': 'setFormValueThrows',
    'path': 'DEMO/DET',
    'field': 'priority',
    'value': 'urgent',
  },
  {
    'op': 'setFormValueThrows',
    'path': 'DEMO/DET',
    'field': 'bogus',
    'value': 'x',
  },
  {
    'op': 'setFormValueThrows',
    'path': 'DEMO/ghost',
    'field': 'owner',
    'value': 'x',
  },
  {
    'op': 'setFormValue',
    'path': 'DEMO/DET',
    'field': 'estimate',
    'value': null,
  },
  {'op': 'formValue', 'path': 'DEMO/DET', 'field': 'estimate', 'expect': null},
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'estimate',
    'expect': null,
  },
  // Text a bool cannot read: refused by the setter; written raw, it is kept
  // verbatim in the store and refused by the typed read.
  {
    'op': 'setFormValueThrows',
    'path': 'DEMO/DET',
    'field': 'active',
    'value': 'not-a-bool',
  },
  {
    'op': 'setRawFormField',
    'path': 'DEMO/DET',
    'field': 'active',
    'value': 'not-a-bool',
  },
  {'op': 'formValueUnreadable', 'path': 'DEMO/DET', 'field': 'active'},
  {
    'op': 'rawFormField',
    'path': 'DEMO/DET',
    'field': 'active',
    'expect': 'not-a-bool',
  },
  // --- structural ops: pattern id generation, clear ---------------------
  {
    'op': 'addListItem',
    'listPath': 'DEMO/REF-LST',
    'month': 3,
    'day': 4,
    'expectPath': 'DEMO/REF-LST-1',
    'expectId': 'REF-CD1',
  },
  {'op': 'itemSectionId', 'itemPath': 'DEMO/REF-LST-1', 'expect': 'REF-CD1'},
  {
    'op': 'setValue',
    'path': 'DEMO/REF-LST-1',
    'value':
        'spec §1.2', // a corpus value, not a citation: corpus/expected.tomspecs.md holds it
  },
  {
    'op': 'value',
    'path': 'DEMO/REF-LST-1',
    'expect':
        'spec §1.2', // a corpus value, not a citation: corpus/expected.tomspecs.md holds it
  },
  {'op': 'addListItemThrows', 'listPath': 'DEMO/CNT', 'month': 3, 'day': 4},
  {
    'op': 'addListItem',
    'listPath': 'DEMO/CARD-LST',
    'month': 3,
    'day': 4,
    'expectPath': 'DEMO/CARD-LST-1',
    'expectId': 'CARD-CD1',
  },
  {
    'op': 'setFormValue',
    'path': 'DEMO/CARD-LST-1/content',
    'field': 'note',
    'value': 'first card',
  },
  // clearSection drops every value under a subtree; removeListItem drops
  // one item.
  {'op': 'setValue', 'path': 'DEMO/META/OWNR', 'value': 'alice'},
  {'op': 'setHeadline', 'path': 'DEMO/META', 'value': 'Metadata'},
  {'op': 'hasValuesUnder', 'prefix': 'DEMO/META', 'expect': true},
  {'op': 'clearSection', 'path': 'DEMO/META'},
  {'op': 'hasValuesUnder', 'prefix': 'DEMO/META', 'expect': false},
  {'op': 'rawContent', 'path': 'DEMO/META/OWNR', 'expect': null},
  {'op': 'headline', 'path': 'DEMO/META', 'expect': null},
  {'op': 'clearSectionThrows', 'path': 'DEMO/ghost'},
  {'op': 'hasValuesUnder', 'prefix': 'DEMO/CARD-LST-1', 'expect': true},
  {'op': 'removeListItem', 'itemPath': 'DEMO/CARD-LST-1', 'expect': true},
  {'op': 'hasValuesUnder', 'prefix': 'DEMO/CARD-LST-1', 'expect': false},
  {'op': 'removeListItem', 'itemPath': 'DEMO/CARD-LST-9', 'expect': false},
  // Headlines through the editor (resolution-checked).
  {'op': 'setHeadline', 'path': 'DEMO/SUM', 'value': 'Exec Summary'},
  {'op': 'headline', 'path': 'DEMO/SUM', 'expect': 'Exec Summary'},
  {'op': 'setHeadline', 'path': 'DEMO/SUM', 'value': ''},
  {'op': 'headline', 'path': 'DEMO/SUM', 'expect': null},
  {'op': 'headlineThrows', 'path': 'DEMO/ghost'},
];

int? _secondsToMillis(int? seconds) => seconds == null ? null : seconds * 1000;

/// The instant every stamp case is generated at: 2026-07-20T08:00:00Z.
const int _stampGeneratedAt = 1784534400;
const int _oneDay = 86400;

/// One generation-stamp case: a complete (minimal) model JSON, the five stamp
/// values it must decode to, and the verdict `checkStamp` must reach at a fixed
/// instant. Expectations are hand-written literals, not runtime output, so a
/// language that agrees with the table agrees with the *contract* rather than
/// merely with itself.
Map<String, dynamic> _stampCase({
  required String name,
  required Map<String, dynamic> stamp,
  int classes = 2,
  int roots = 1,
  required int nowEpochSeconds,
  int maxAgeDays = 14,
  int? ageSeconds,
  required bool isAged,
  bool classCountDisagrees = false,
  bool rootCountDisagrees = false,
  List<String> warnings = const [],
  int? generatedAtEpochSeconds,
}) {
  final countsDisagree = classCountDisagrees || rootCountDisagrees;
  return {
    'name': name,
    'model': {
      ...stamp,
      'roots': [
        for (var i = 0; i < roots; i++) {'type': 'R$i', 'title': 'Root $i'},
      ],
      'classes': {
        for (var i = 0; i < classes; i++)
          'C$i': {'name': 'C$i', 'fields': <dynamic>[]},
      },
    },
    'expect': {
      'generatedAtEpochSeconds': generatedAtEpochSeconds,
      'metaSchemaVersion': stamp['metaSchemaVersion'],
      'classCount': stamp['classCount'],
      'rootCount': stamp['rootCount'],
      'containerRoot': stamp['containerRoot'],
      'actualClassCount': classes,
      'actualRootCount': roots,
    },
    'check': {
      'nowEpochSeconds': nowEpochSeconds,
      'maxAgeDays': maxAgeDays,
      'ageSeconds': ageSeconds,
      'isAged': isAged,
      'classCountDisagrees': classCountDisagrees,
      'rootCountDisagrees': rootCountDisagrees,
      'countsDisagree': countsDisagree,
      'isStale': isAged || countsDisagree,
      'warnings': warnings,
    },
  };
}

/// The generation-stamp corpus. Every runtime parses the five stamp keys the
/// exporter writes (`generatedAt`, `metaSchemaVersion`, `classCount`,
/// `rootCount`, `containerRoot`) and reaches the same staleness verdict, with
/// the same warning wording, from the same input.
///
/// Two properties are load-bearing and each has its own case:
///
/// * **Absent is not zero.** A snapshot predating the stamp keys must decode to
///   null counts, not `0` — reading absent as zero would make every pre-stamp
///   export look like it had been truncated to nothing.
/// * **A zone-less timestamp is read as UTC.** The exporter always writes `Z`,
///   but a staleness verdict that changed with the reader's local timezone
///   would itself be a defect, so the grammar fixes the fallback rather than
///   leaving it to each platform's `parse`.
///
/// Ages are expressed in whole seconds and thresholds in whole days so the
/// table carries no language's duration type.
Map<String, dynamic> _stampCases() {
  const full = {
    'generatedAt': '2026-07-20T08:00:00.000000Z',
    'metaSchemaVersion': 1,
    'classCount': 2,
    'rootCount': 1,
    'containerRoot': 'DemoProject',
  };
  const agedWarning =
      'Snapshot is 60 days old (threshold 14 days) — the model may have moved '
      'on since it was exported.';
  const classWarning =
      'Stamp declares 99 classes but the snapshot carries 2 — it was edited '
      'after export.';
  const rootWarning =
      'Stamp declares 7 document roots but the snapshot carries 1 — it was '
      'edited after export.';
  return {
    'defaultMaxAgeDays': 14,
    'cases': [
      _stampCase(
        name: 'a full stamp decodes all five keys',
        stamp: full,
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        ageSeconds: _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'a pre-stamp snapshot decodes to nulls, not zeroes',
        stamp: const {},
        nowEpochSeconds: _stampGeneratedAt + 60 * _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'an unparseable generatedAt degrades to null, rest still decodes',
        stamp: {...full, 'generatedAt': 'not-a-date'},
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'a +HH:MM offset resolves to the same instant as Z',
        stamp: {...full, 'generatedAt': '2026-07-20T10:00:00+02:00'},
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        ageSeconds: _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'a -HH:MM offset resolves to the same instant as Z',
        stamp: {...full, 'generatedAt': '2026-07-20T03:00:00-05:00'},
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        ageSeconds: _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'an offset without a colon is accepted',
        stamp: {...full, 'generatedAt': '2026-07-20T10:00:00+0200'},
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        ageSeconds: _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'a zone-less timestamp is read as UTC, not local time',
        stamp: {...full, 'generatedAt': '2026-07-20T08:00:00'},
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        ageSeconds: _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'an out-of-range month is unreadable, not rolled over',
        stamp: {...full, 'generatedAt': '2026-13-20T08:00:00Z'},
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'a day that does not exist in its month is unreadable',
        stamp: {...full, 'generatedAt': '2026-02-31T08:00:00Z'},
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'a date with no time is outside the grammar',
        stamp: {...full, 'generatedAt': '2026-07-20'},
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'a snapshot older than the threshold is aged',
        stamp: full,
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + 60 * _oneDay,
        ageSeconds: 60 * _oneDay,
        isAged: true,
        warnings: const [agedWarning],
      ),
      _stampCase(
        name: 'the age threshold is caller-controlled (tolerant)',
        stamp: full,
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + 60 * _oneDay,
        maxAgeDays: 90,
        ageSeconds: 60 * _oneDay,
        isAged: false,
      ),
      _stampCase(
        name: 'the age threshold is caller-controlled (strict)',
        stamp: full,
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        maxAgeDays: 0,
        ageSeconds: _oneDay,
        isAged: true,
        warnings: const [
          'Snapshot is 1 days old (threshold 0 days) — the model may have '
              'moved on since it was exported.',
        ],
      ),
      _stampCase(
        name: 'a declared class count that disagrees is flagged',
        stamp: {...full, 'classCount': 99},
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        ageSeconds: _oneDay,
        isAged: false,
        classCountDisagrees: true,
        warnings: const [classWarning],
      ),
      _stampCase(
        name: 'a declared root count that disagrees is flagged',
        stamp: {...full, 'rootCount': 7},
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + _oneDay,
        ageSeconds: _oneDay,
        isAged: false,
        rootCountDisagrees: true,
        warnings: const [rootWarning],
      ),
      _stampCase(
        name: 'age and count findings are independent and both reported',
        stamp: {...full, 'classCount': 99, 'rootCount': 7},
        generatedAtEpochSeconds: _stampGeneratedAt,
        nowEpochSeconds: _stampGeneratedAt + 60 * _oneDay,
        ageSeconds: 60 * _oneDay,
        isAged: true,
        classCountDisagrees: true,
        rootCountDisagrees: true,
        warnings: const [agedWarning, classWarning, rootWarning],
      ),
      _stampCase(
        name: 'a snapshot without generatedAt is never aged',
        stamp: const {
          'metaSchemaVersion': 1,
          'classCount': 2,
          'rootCount': 1,
          'containerRoot': 'DemoProject',
        },
        nowEpochSeconds: _stampGeneratedAt + 60 * _oneDay,
        isAged: false,
      ),
    ],
  };
}

/// The SOM §4.2/§21 editability corpus: what `somEditabilityFor` classifies a
/// `(generated, documentVersion)` pair as, and what `checkSomModelVersion` then
/// does about it.
///
/// The expectations below are **written from the rules, not read back from the
/// runtime** — the same discipline as [_stampCases]. A table generated by
/// calling the implementation would agree with the reference by construction and
/// could never catch the reference being wrong, which is precisely what happened
/// here: five of the nine ports classified an unparseable `generated` version by
/// *throwing out of the non-throwing classifier*, and no golden could say so
/// because no golden asked.
///
/// Four things each case pins:
///
/// * `generated` / `documentVersion` — the inputs. `documentVersion` is `null`
///   for the never-stamped case; the four ports whose signature takes a
///   non-nullable string (Go, Rust, C, C++) read `null` as `""`, the CS4-D2
///   empty-string sentinel, so those two cases coincide there and are separate
///   cases everywhere else.
/// * `editability` — the SOM §21 classification, spelled as the Dart constant
///   name
///   (the corpus convention; each port maps it to its own spelling).
/// * `rejects` — whether `checkSomModelVersion` refuses. Not "throws": C returns
///   non-zero, Go returns an `error`, Rust returns `Err`. The refusal is the
///   contract; the mechanism is the language's.
/// * `writeStamp` / `keepWriteStamp` — what `somWriteStamp` answers without and
///   with `keepStamp`: `null` when the document may not be written, the
///   model's version for a never-stamped document, the model's version (an
///   upgrade) or the document's own for an editable stamped one.
/// * `message` — the refusal text, `null` when editable. This is the half a user
///   actually reads, and it carries the one distinction the classification
///   cannot: `invalidVersion` has **two** messages, depending on which of the
///   two versions failed to parse.
///
/// The version pairs are chosen so that a plausible wrong implementation fails:
/// a lower major is `readOnlyCrossMajor` and not `editable` (cross-major is
/// symmetric, not an ordering), and minors compare numerically in both
/// directions, so a port that compares the stamps as strings fails `2.10` vs
/// `2.9` one way or the other.
Map<String, dynamic> _editabilityCases() {
  // The object model's own version for most cases. `2.3` leaves room on both
  // sides in both components, so every neighbour is expressible.
  const gen = '2.3';
  Map<String, dynamic> c({
    required String name,
    String generated = gen,
    required String? documentVersion,
    required String editability,
    String? message,
  }) => {
    'name': name,
    'generated': generated,
    'documentVersion': documentVersion,
    'editability': editability,
    'rejects': message != null,
    'message': message,
    // somWriteStamp (SOM §4.2): no stamp for a document that may not be
    // written, the model's own for a never-stamped one, else the model's
    // (upgraded) — or, with keepStamp, the document's own.
    'writeStamp': message != null ? null : generated,
    'keepWriteStamp': message != null
        ? null
        : (documentVersion == null || documentVersion.isEmpty
              ? generated
              : documentVersion),
  };
  String badStamp(String v) =>
      'document model version "$v" is not a valid major.minor';
  String crossMajor(int docMajor, int genMajor) =>
      'document major version $docMajor differs from the object model major '
      'version $genMajor; cross-major documents are read-only';
  String newerMinor(String doc, String generated) =>
      'document model version $doc is newer than the object model version '
      '$generated; an older object model cannot edit a newer document';
  return {
    'cases': [
      c(
        name: 'a document at the model\'s own version is editable',
        documentVersion: '2.3',
        editability: 'editable',
      ),
      c(
        name:
            'an older minor of the same major is editable, and upgraded on '
            'edit',
        documentVersion: '2.1',
        editability: 'editable',
      ),
      c(
        name: 'a newer minor of the same major is rejected',
        documentVersion: '2.4',
        editability: 'rejectedNewerMinor',
        message: newerMinor('2.4', gen),
      ),
      c(
        name: 'a higher major is read-only, not rejected-newer',
        documentVersion: '3.0',
        editability: 'readOnlyCrossMajor',
        message: crossMajor(3, 2),
      ),
      // The case that separates "cross-major" from "older": 1.9 is *behind* 2.3
      // in every component, so an implementation that treats major as an
      // ordering rather than an identity calls this editable.
      c(
        name:
            'a lower major is read-only too — cross-major is an identity, '
            'not an ordering',
        documentVersion: '1.9',
        editability: 'readOnlyCrossMajor',
        message: crossMajor(1, 2),
      ),
      c(
        name: 'an absent stamp is a brand-new document and is editable',
        documentVersion: null,
        editability: 'editable',
      ),
      c(
        name: 'an empty stamp is the same never-stamped sentinel',
        documentVersion: '',
        editability: 'editable',
      ),
      c(
        name: 'a single-component stamp is not a major.minor',
        documentVersion: '1',
        editability: 'invalidVersion',
        message: badStamp('1'),
      ),
      c(
        name: 'a non-numeric minor is not a major.minor',
        documentVersion: '1.x',
        editability: 'invalidVersion',
        message: badStamp('1.x'),
      ),
      c(
        name: 'a three-component stamp is not a major.minor either',
        documentVersion: '1.2.3',
        editability: 'invalidVersion',
        message: badStamp('1.2.3'),
      ),
      // The two lexicographic traps. As strings, '2.9' > '2.10'; as versions it
      // is the other way round, so a port that compares the raw stamps gets
      // exactly one of these two wrong whichever way it leans.
      c(
        name: 'minors compare numerically: 2.9 is older than 2.10',
        generated: '2.10',
        documentVersion: '2.9',
        editability: 'editable',
      ),
      c(
        name: 'and in the rejecting direction: 2.10 is newer than 2.9',
        generated: '2.9',
        documentVersion: '2.10',
        editability: 'rejectedNewerMinor',
        message: newerMinor('2.10', '2.9'),
      ),
      // SOM §21 calls somEditabilityFor a *pure*, *non-throwing* classifier. An
      // unparseable `generated` is therefore classified, not raised — a
      // classifier a caller must still guard with try/catch has given that
      // caller nothing over the throwing check it was meant to replace. The
      // refusal message still names the *generated* version, because that is
      // the one that failed to parse: `invalidVersion` is one outcome with two
      // causes, and the message is where they separate.
      c(
        name: 'an unparseable generated version is classified, not raised',
        generated: 'x.y',
        documentVersion: '2.3',
        editability: 'invalidVersion',
        message: '"x.y" is not a valid major.minor version',
      ),
      // And the ordering that makes the previous case survivable: the absent
      // stamp is answered before `generated` is ever looked at, so a facade
      // built with a broken version constant can still open a new document.
      c(
        name: 'an absent stamp is answered before generated is parsed at all',
        generated: 'x.y',
        documentVersion: null,
        editability: 'editable',
      ),
    ],
  };
}

/// The Markdown **import-rejection** corpus (SOM §11.7). Each case is a
/// Markdown source plus two expectations that have to hold *together*:
///
///  * `rejections` — every block the importer could not place, in the order it
///    reports them, pinned on the full `(line, reason, anchor, message)`. The
///    message is pinned for the same reason the SOM §21 version table pins it: a
///    reason is one classification with several causes, and the message is
///    where they separate. `unknownSection` alone has three causes (no match at
///    this position, an unresolvable parent, no such document root) and
///    `orphanContent` two (before the root, before a form's first field label);
///    a table that pinned only the reason would let a port collapse them.
///  * `document` — what *did* land, as the `toJson()` document map. This is the
///    half that catches the failure SOM §11.7 exists to prevent. A port that
///    drops
///    an unplaceable block silently fails `rejections`; a port that reports the
///    block and then abandons the rest of the parse fails `document`. Neither
///    assertion alone says "reported, **not** dropped, and the rest still
///    landed" — only the pair does.
///
/// The document map is the same shape as `state.json`, so every port asserts it
/// with the canonicalising comparison it already uses for the memory-landing
/// test: stage → `loadJson` → `toJson`.
///
/// The sources are written against the committed model's `DEMO` root, using
/// heading texts that match the schema defaults wherever a stored headline is
/// not the point of the case — an incidental headline in the expected document
/// would be noise a reader has to explain away.
Map<String, dynamic> _markdownImportCases() {
  // Each message is written once and reused, so a case cannot silently disagree
  // with its neighbour about what the same rejection reads like.
  const beforeRoot = 'text before the document root heading';
  const noComment = 'heading carries no <!--[SECTION-ID]--> headline comment';
  const orphanParent = 'section nested under an unresolvable parent';
  const noRoot = 'no document root with this section id (known: DEMO, SIDE)';
  const childUnderLeaf = 'child heading under a value-leaf or form section';
  const noValue = 'no value text under this section heading';
  String noResolve(String parent) =>
      'section id does not resolve against the schema tree at this position '
      '(under "$parent")';

  Map<String, dynamic> rej(
    int line,
    String reason,
    String? anchor,
    String message,
  ) => {'line': line, 'reason': reason, 'anchor': anchor, 'message': message};

  // The source is written as a line list so a case's expected line numbers can
  // be read off its own literal — the whole table is about line numbers, and a
  // triple-quoted blob would hide them.
  Map<String, dynamic> c({
    required String name,
    required List<String> markdown,
    required List<Map<String, dynamic>> rejections,
    required Map<String, dynamic> document,
    Map<String, String>? codeSpecs,
    Map<String, String>? units,
  }) => {
    'name': name,
    'markdown': '${markdown.join('\n')}\n',
    'rejections': rejections,
    'document': document,
    // Only a case about the heading markers carries them: the parse result's
    // codeSpec and units maps, which the landed document does not hold.
    'codeSpecs': ?codeSpecs,
    'units': ?units,
  };

  return {
    'cases': [
      // Review annotations in a form (SOM §11.9.4): a combined question block
      // and a comment block in the preamble are the preamble's text and leave
      // the field values as they are; an inline mark in a field value is part
      // of the value; a block after the last field lands in that field's
      // value, where validateDocument reports it as annotationMisplaced.
      c(
        name: 'annotations in a form preamble leave the field values alone',
        markdown: [
          '# <!--[DEMO]--> Demo Document',
          '',
          '## <!--[DET]--> Details',
          '',
          '> **\u2753 Open questions on these fields**',
          '>',
          '> **\u2753 BQ-83 \u2014 Owner:** who owns it?',
          '>',
          '> **Answer:** Bob',
          '',
          '> \u2b06\ufe0f **C-7** (Alexis): Check the contact.',
          '',
          'Owner: Bob',
          '',
          'Contact: bob@example.com',
        ],
        rejections: [],
        document: {
          'content': {
            'DEMO/DET':
                '> **\u2753 Open questions on these fields**\n>\n'
                '> **\u2753 BQ-83 \u2014 Owner:** who owns it?\n>\n'
                '> **Answer:** Bob\n\n'
                '> \u2b06\ufe0f **C-7** (Alexis): Check the contact.',
          },
          'forms': {
            'DEMO/DET': {'contact': 'bob@example.com', 'owner': 'Bob'},
          },
        },
      ),
      c(
        name: 'an inline mark in a field value is part of the value',
        markdown: [
          '# <!--[DEMO]--> Demo Document',
          '',
          '## <!--[DET]--> Details',
          '',
          'Owner: Bob {== here ==}{>> really? <<}',
          '',
          'Contact: bob@example.com {++ and alice ++}',
        ],
        rejections: [],
        document: {
          'forms': {
            'DEMO/DET': {
              'contact': 'bob@example.com {++ and alice ++}',
              'owner': 'Bob {== here ==}{>> really? <<}',
            },
          },
        },
      ),
      c(
        name: 'a comment block after the last field lands in that field',
        markdown: [
          '# <!--[DEMO]--> Demo Document',
          '',
          '## <!--[DET]--> Details',
          '',
          'Owner: Bob',
          '',
          'Contact: bob@example.com',
          '',
          '> \u2b06\ufe0f (Alexis): after the last field',
        ],
        rejections: [],
        document: {
          'forms': {
            'DEMO/DET': {
              'contact':
                  'bob@example.com\n\n> \u2b06\ufe0f (Alexis): after the last field',
              'owner': 'Bob',
            },
          },
        },
      ),
      c(
        name:
            'text before the document root is reported, and the rest of the '
            'document still imports',
        markdown: [
          'Stray preamble.', //                                        1
          '', //                                                       2
          '# <!--[DEMO]--> Demo Document', //                          3
          '', //                                                       4
          '## <!--[TTL]--> Document Title', //                         5
          '', //                                                       6
          'Hello', //                                                  7
        ],
        rejections: [rej(1, 'orphanContent', null, beforeRoot)],
        document: {
          'content': {'DEMO/TTL': 'Hello'},
        },
      ),
      // A block is reported *once*, at its heading — not once per body line.
      // The body lines are the tempting second report, and a port that emits
      // one per line passes a rejections-are-non-empty check but fails here.
      c(
        name:
            'a heading with no headline comment is reported once, at the '
            'heading, not once per swallowed body line',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[TTL]--> Document Title', //                         3
          '', //                                                       4
          'Hello', //                                                  5
          '', //                                                       6
          '## A Heading With No Comment', //                           7
          '', //                                                       8
          'body under the ignored heading', //                         9
          'and a second body line', //                                10
          '', //                                                      11
          '## <!--[PRI]--> Priority', //                              12
          '', //                                                      13
          'high', //                                                  14
        ],
        rejections: [
          rej(7, 'malformedHeading', 'A Heading With No Comment', noComment),
        ],
        document: {
          'content': {'DEMO/PRI': 'high', 'DEMO/TTL': 'Hello'},
        },
      ),
      c(
        name:
            'an id that does not resolve at its position is reported against '
            'the parent path, and its siblings still import',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[TTL]--> Document Title', //                         3
          '', //                                                       4
          'Hello', //                                                  5
          '', //                                                       6
          '## <!--[NOSUCH]--> Not In The Schema', //                   7
          '', //                                                       8
          'dropped', //                                                9
          '', //                                                      10
          '## <!--[PRI]--> Priority', //                              11
          '', //                                                      12
          'high', //                                                  13
        ],
        rejections: [rej(7, 'unknownSection', 'NOSUCH', noResolve('DEMO'))],
        document: {
          'content': {'DEMO/PRI': 'high', 'DEMO/TTL': 'Hello'},
        },
      ),
      // The nesting case: an unresolvable parent must not swallow its children
      // silently. Both the parent and the child are reported, with different
      // messages — the child's names *why* it could not be placed.
      c(
        name:
            'a section under an unresolvable parent is reported too, not '
            'swallowed with it',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[NOSUCH]--> Not In The Schema', //                   3
          '', //                                                       4
          '### <!--[TTL]--> Document Title', //                        5
          '', //                                                       6
          'Hello', //                                                  7
          '', //                                                       8
          '## <!--[PRI]--> Priority', //                               9
          '', //                                                      10
          'high', //                                                  11
        ],
        rejections: [
          rej(3, 'unknownSection', 'NOSUCH', noResolve('DEMO')),
          rej(5, 'unknownSection', 'TTL', orphanParent),
        ],
        document: {
          'content': {'DEMO/PRI': 'high'},
        },
      ),
      // A wrong *root* is the one unknownSection that cannot name a parent
      // path, so it names the roots that do exist instead. Nothing lands.
      c(
        name:
            'a root id that is not a document root names the roots that are, '
            'and nothing lands',
        markdown: [
          '<!-- docspec: demo-document/1.0 -->', //                     1
          '# <!--[WRONGROOT]--> Wrong Root', //                         2
          '', //                                                        3
          '## <!--[TTL]--> Document Title', //                          4
          '', //                                                        5
          'Hello', //                                                   6
        ],
        rejections: [
          rej(2, 'unknownSection', 'WRONGROOT', noRoot),
          rej(4, 'unknownSection', 'TTL', orphanParent),
        ],
        document: const <String, dynamic>{},
      ),
      c(
        name:
            'a child heading under a value leaf is a kind mismatch, and the '
            'leaf keeps its own value',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[TTL]--> Document Title', //                         3
          '', //                                                       4
          'Hello', //                                                  5
          '', //                                                       6
          '### <!--[STS]--> Status', //                                7
          '', //                                                       8
          'open', //                                                   9
          '', //                                                      10
          '## <!--[PRI]--> Priority', //                              11
          '', //                                                      12
          'high', //                                                  13
        ],
        rejections: [rej(7, 'kindMismatch', 'STS', childUnderLeaf)],
        document: {
          'content': {'DEMO/PRI': 'high', 'DEMO/TTL': 'Hello'},
        },
      ),
      // `missingValue` is the one reason raised when a frame *closes*, not when
      // a heading opens — so it is reported at the heading's line even though
      // the parser only knows at the next heading. Its anchor is the resolved
      // path, not the raw id: the section did resolve, it just carried nothing.
      c(
        name:
            'a value-leaf heading with no body is a missing value, anchored '
            'on the resolved path and reported at its own heading line',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[TTL]--> Document Title', //                         3
          '', //                                                       4
          'Hello', //                                                  5
          '', //                                                       6
          '## <!--[PRI]--> Priority', //                               7
          '', //                                                       8
          '## <!--[CNT]--> Count', //                                  9
          '', //                                                      10
          '3', //                                                     11
        ],
        rejections: [rej(7, 'missingValue', 'DEMO/PRI', noValue)],
        document: {
          'content': {'DEMO/CNT': '3', 'DEMO/TTL': 'Hello'},
        },
      ),
      // The `orphanContent` case that is *not* one. `DET` is a `@Form`, and
      // prose before its first `Field:` label is the form's preamble (SOM §11.4
      // rule 7) — it has a home, so it lands in the form's own content slot and
      // nothing is rejected. Kept as a case precisely because it used to be a
      // rejection: a port that still reports here has not read rule 7.
      c(
        name:
            'text in a form section before the first field label is the '
            "form's preamble, and lands beside the fields",
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[DET]--> Details & Contacts', //                     3
          '', //                                                       4
          'loose prose with no field label', //                        5
          'Owner: Bob', //                                             6
          'Contact: bob@example.com', //                               7
        ],
        rejections: const <Map<String, dynamic>>[],
        document: {
          'content': {'DEMO/DET': 'loose prose with no field label'},
          'forms': {
            'DEMO/DET': {'contact': 'bob@example.com', 'owner': 'Bob'},
          },
          'headlines': {'DEMO/DET': 'Details & Contacts'},
        },
      ),
      // SOM §11.4 rule 2: the emitter separates consecutive field groups with
      // one blank line. The separator, and every blank line inside a value, is
      // value text up to the next label — so it must be trimmed back off the
      // end of each value, while a list ending a value stays part of it and a
      // list line shaped like `- Owner: x` is not a label (column 0 only).
      c(
        name:
            'blank-line separated form fields import, and a markdown list '
            'ending a value stays in that value',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[DET]--> Details & Contacts', //                     3
          '', //                                                       4
          'Owner: Bob', //                                             5
          '', //                                                       6
          'Contact: bob@example.com', //                               7
          '- on call: weekdays', //                                    8
          '- Owner: not a label, a list item', //                      9
          '', //                                                      10
          'Estimate: 8', //                                           11
        ],
        rejections: const <Map<String, dynamic>>[],
        document: {
          'forms': {
            'DEMO/DET': {
              'contact':
                  'bob@example.com\n- on call: weekdays\n'
                  '- Owner: not a label, a list item',
              'estimate': '8',
              'owner': 'Bob',
            },
          },
          'headlines': {'DEMO/DET': 'Details & Contacts'},
        },
      ),
      // SOM §11.4 rule 8. The span's delimiter is one backtick
      // longer than any run inside the value, padded with a space when the
      // value begins or ends with a backtick; import strips both again. A code
      // field written by hand without a span keeps exactly what was written.
      c(
        name:
            'a code field written as a code span imports as the bare code, '
            'and one written without a span is kept as written',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[DET]--> Details & Contacts', //                     3
          '', //                                                       4
          'Owner: `Bob`', //                                           5
          '', //                                                       6
          'Pattern: `` `x`](y) ``', //                                 7
        ],
        rejections: const <Map<String, dynamic>>[],
        document: {
          'forms': {
            'DEMO/DET': {'owner': '`Bob`', 'pattern': '`x`](y)'},
          },
          'headlines': {'DEMO/DET': 'Details & Contacts'},
        },
      ),
      c(
        name:
            'a code field with no span around it keeps its text, backticks '
            'and all',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[DET]--> Details & Contacts', //                     3
          '', //                                                       4
          'Pattern: [a-z](x) and `y`', //                              5
        ],
        rejections: const <Map<String, dynamic>>[],
        document: {
          'forms': {
            'DEMO/DET': {'pattern': '[a-z](x) and `y`'},
          },
          'headlines': {'DEMO/DET': 'Details & Contacts'},
        },
      ),
      // SOM §11.6: a slot marker routes the text after it to the named slot
      // and ends the open field; a marker naming no slot of the owner is not
      // a marker, so it stays text where it stands.
      c(
        name:
            'a slot marker routes the following text to its slot, and a '
            'marker naming no slot stays text',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[MIX]--> Two<br>lines', //                            3
          '', //                                                       4
          'Lead: Ada', //                                              5
          '<!-- slot: tail -->', //                                    6
          'Tail text.', //                                             7
          '<!-- slot: nowhere -->', //                                 8
          '', //                                                       9
          '<!-- slot: narrative -->', //                              10
          'Narrative.', //                                            11
        ],
        rejections: const <Map<String, dynamic>>[],
        document: {
          'content': {
            'DEMO/MIX/narrative': 'Narrative.',
            'DEMO/MIX/tail': 'Tail text.\n<!-- slot: nowhere -->',
          },
          'forms': {
            'DEMO/MIX/content': {'lead': 'Ada'},
          },
          'headlines': {'DEMO/MIX': 'Two\nlines'},
        },
      ),
      // The layout written before the blank-line separator — consecutive
      // `Field:` lines — still imports to the same values: the separator is a
      // rendering aid, never a field boundary.
      c(
        name:
            'the legacy layout with no blank line between form fields still '
            'imports to the same values',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[DET]--> Details & Contacts', //                     3
          '', //                                                       4
          'Owner: Bob', //                                             5
          'Contact: bob@example.com', //                               6
          '- on call: weekdays', //                                    7
          '- Owner: not a label, a list item', //                      8
          'Estimate: 8', //                                            9
        ],
        rejections: const <Map<String, dynamic>>[],
        document: {
          'forms': {
            'DEMO/DET': {
              'contact':
                  'bob@example.com\n- on call: weekdays\n'
                  '- Owner: not a label, a list item',
              'estimate': '8',
              'owner': 'Bob',
            },
          },
          'headlines': {'DEMO/DET': 'Details & Contacts'},
        },
      ),
      // Inside a `-LST` container any heading id is a legal item (it becomes
      // the item's stored id), so the list case has to nest one level deeper —
      // under an *item* — to reach the resolver at all. The list membership
      // still lands, and the sibling after the rejected block still resolves.
      c(
        name:
            'an id that does not resolve under a list item is reported '
            'against the item path, and the list still imports',
        markdown: [
          '# <!--[DEMO]--> Demo Document', //                          1
          '', //                                                       2
          '## <!--[TTL]--> Document Title', //                         3
          '', //                                                       4
          'Hello', //                                                  5
          '', //                                                       6
          '## <!--[items]--> Items', //                                7
          '', //                                                       8
          '### <!--[items-1]--> Task 1', //                            9
          '', //                                                      10
          'First', //                                                 11
          '', //                                                      12
          '#### <!--[BOGUS]--> Bogus', //                             13
          '', //                                                      14
          'dropped', //                                               15
          '', //                                                      16
          '#### <!--[STS]--> Status', //                              17
          '', //                                                      18
          'open', //                                                  19
        ],
        rejections: [
          rej(13, 'unknownSection', 'BOGUS', noResolve('DEMO/items-1')),
        ],
        document: {
          'content': {
            'DEMO/TTL': 'Hello',
            'DEMO/items-1/STS': 'open',
            'DEMO/items-1/label': 'First',
          },
          'lists': {
            'DEMO/items': {
              'seq': 1,
              'items': ['DEMO/items-1'],
            },
          },
        },
      ),
      // The mixed case the protocol is really about: all five reasons in one
      // document, coexisting with content, a form and their headline. It also
      // pins the *report order*, which is not simply ascending by line —
      // `missingValue` for `PRI` (line 17) is raised when `PRI`'s frame closes,
      // i.e. while the parser is already looking at line 19.
      c(
        name:
            'all five reasons in one document: every rejected block is '
            'reported and everything else still lands',
        markdown: [
          'Stray preamble before the root.', //                        1
          '', //                                                       2
          '# <!--[DEMO]--> Demo Document', //                          3
          '', //                                                       4
          '## <!--[TTL]--> Document Title', //                         5
          '', //                                                       6
          'Hello', //                                                  7
          '', //                                                       8
          '### <!--[STS]--> Status', //                                9
          '', //                                                      10
          'open', //                                                  11
          '', //                                                      12
          '## An Unmarked Heading', //                                13
          '', //                                                      14
          'swallowed body', //                                        15
          '', //                                                      16
          '## <!--[PRI]--> Priority', //                              17
          '', //                                                      18
          '## <!--[NOSUCH]--> Not In The Schema', //                  19
          '', //                                                      20
          'dropped', //                                               21
          '', //                                                      22
          '## <!--[DET]--> Details & Contacts', //                    23
          '', //                                                      24
          'loose prose with no field label', //                       25
          'Owner: Bob', //                                            26
          '', //                                                      27
          '## <!--[CNT]--> Count', //                                 28
          '', //                                                      29
          '3', //                                                     30
        ],
        rejections: [
          rej(1, 'orphanContent', null, beforeRoot),
          rej(9, 'kindMismatch', 'STS', childUnderLeaf),
          rej(13, 'malformedHeading', 'An Unmarked Heading', noComment),
          rej(17, 'missingValue', 'DEMO/PRI', noValue),
          rej(19, 'unknownSection', 'NOSUCH', noResolve('DEMO')),
        ],
        document: {
          'content': {
            'DEMO/CNT': '3',
            'DEMO/DET': 'loose prose with no field label',
            'DEMO/TTL': 'Hello',
          },
          'forms': {
            'DEMO/DET': {'owner': 'Bob'},
          },
          'headlines': {'DEMO/DET': 'Details & Contacts'},
        },
      ),
      c(
        name:
            'prose in a section whose only member is a class-level @Form is '
            "that form's preamble, not a value on the section itself",
        markdown: [
          '# <!--[DEMO]--> Demo Document',
          '',
          '## <!--[CARD-LST]--> Cards',
          '',
          '### <!--[CARD-1]--> Card 1',
          '',
          'Card prose, before the fields.',
          ' Caveat: label-shaped prose, escaped by the emitter.',
          '',
          'Note: first card',
          '',
          'Selector: ``a`b``',
        ],
        rejections: [],
        document: {
          'content': {
            'DEMO/CARD-LST-1/content':
                'Card prose, before the fields.\n'
                'Caveat: label-shaped prose, escaped by the emitter.',
          },
          'forms': {
            'DEMO/CARD-LST-1/content': {
              'note': 'first card',
              'selector': 'a`b',
            },
          },
          'lists': {
            'DEMO/CARD-LST': {
              'seq': 1,
              'items': ['DEMO/CARD-LST-1'],
              // The heading's `CARD-1` is stored though it equals the
              // pattern default (SOM §11.6).
              'ids': {'DEMO/CARD-LST-1': 'CARD-1'},
            },
          },
        },
      ),
      c(
        name:
            'a stored id shaped like a position that an item read already '
            'holds is the next item, carrying its id (tom_specs uamsau8)',
        markdown: [
          '# <!--[DEMO]--> Demo Document',
          '',
          '## <!--[CARD-LST]--> Cards',
          '',
          '### <!--[CARD-FIRST]--> Card 1',
          '',
          'Note: first card',
          '',
          '### <!--[CARD-2]--> Card 2',
          '',
          'Note: second card',
          '',
          '### <!--[CARD-1]--> Card 3',
          '',
          'Note: third card',
        ],
        rejections: [],
        document: {
          'forms': {
            'DEMO/CARD-LST-1/content': {'note': 'first card'},
            'DEMO/CARD-LST-2/content': {'note': 'second card'},
            'DEMO/CARD-LST-3/content': {'note': 'third card'},
          },
          'lists': {
            'DEMO/CARD-LST': {
              'seq': 3,
              'items': [
                'DEMO/CARD-LST-1',
                'DEMO/CARD-LST-2',
                'DEMO/CARD-LST-3',
              ],
              'ids': {
                'DEMO/CARD-LST-1': 'CARD-FIRST',
                'DEMO/CARD-LST-2': 'CARD-2',
                'DEMO/CARD-LST-3': 'CARD-1',
              },
            },
          },
        },
      ),
      c(
        name:
            'a quoted codeSpec or units value is read trimmed, double- or '
            'single-quoted',
        markdown: [
          '# <!--[DEMO]--> Demo Document',
          '',
          '## <!--[TTL] codeSpec="  DemoTitle  " units=" demo_server "--> '
              'Document Title',
          '',
          'Hello',
          '',
          "## <!--[SUM] codeSpec='  DemoSummary '--> Executive Summary",
          '',
          'A summary.',
        ],
        rejections: [],
        document: {
          'content': {'DEMO/SUM': 'A summary.', 'DEMO/TTL': 'Hello'},
          'headlines': {'DEMO/SUM': 'Executive Summary'},
        },
        codeSpecs: {'DEMO/TTL': 'DemoTitle', 'DEMO/SUM': 'DemoSummary'},
        units: {'DEMO/TTL': 'demo_server'},
      ),
      ...readingViewMarkdownImportCases,
    ],
  };
}

/// The section-id corpus (AA1 criteria 3–6). `twoLetterDate` and `generate` pin
/// the two pure algorithms; `documentOps` replays the document-level id
/// semantics (unique-override, same-day reuse on last-item delete, no-renumber
/// on middle delete). Dates use the fixed year 2026 (year is irrelevant to the
/// two-letter code). Generated ids use the pattern `DEMO-ITEM-xxx` on 4 March
/// (`C` = month 3, `D` = day 4 → day code `CD`).
/// `schema_id_cases.json`: the DocSpecs schema id of a `@Document` title
/// (SOM §11.1, `SpecDocumentMarkdown.kebabCase`). The model's root titles —
/// five of them hold `&` — the demo title, and the edges: an
/// underscore, a hyphen kept, punctuation at the ends, digits, and a
/// non-ASCII letter (one dash per run, in a runtime that reads bytes as in one
/// that reads code points).
List<Map<String, dynamic>> _schemaIdCases() => [
  for (final title in const [
    'Demo Document',
    'Solution Blueprint',
    'Architecture & Technology Specification',
    'Integration & Interface Specification',
    'Security & Access Specification',
    'Quality & Acceptance Plan',
    'Transition & Rollout Plan',
    'CodeSpecs Generation Projection',
    'Product and Release Management',
    'Foo_Bar baz',
    'Pre-Release  Notes',
    '  (Draft) Plan!  ',
    'Phase 3 & 4',
    'Caf\u00e9 Plan',
  ])
    {'title': title, 'expect': SpecDocumentMarkdown.kebabCase(title)},
];

Map<String, dynamic> _sectionIdCases() => {
  'twoLetterDate': [
    {'month': 1, 'day': 1, 'expect': 'AA'},
    {'month': 1, 'day': 26, 'expect': 'AZ'},
    {'month': 1, 'day': 27, 'expect': 'A0'},
    {'month': 1, 'day': 31, 'expect': 'A4'},
    {'month': 2, 'day': 1, 'expect': 'BA'},
    {'month': 6, 'day': 15, 'expect': 'FO'},
    {'month': 10, 'day': 10, 'expect': 'JJ'},
    {'month': 12, 'day': 26, 'expect': 'LZ'},
    {'month': 12, 'day': 27, 'expect': 'L0'},
    {'month': 12, 'day': 31, 'expect': 'L4'},
  ],
  'generate': [
    {
      'pattern': 'DEMO-ITEM-xxx',
      'month': 3,
      'day': 4,
      'existing': <String>[],
      'expect': 'DEMO-ITEM-CD1',
    },
    {
      'pattern': 'DEMO-ITEM-xxx',
      'month': 3,
      'day': 4,
      'existing': <String>['DEMO-ITEM-CD1'],
      'expect': 'DEMO-ITEM-CD2',
    },
    // Middle deleted (CD2 gone): max is still 3, so the next id is CD4 —
    // numbering stays non-consecutive, nothing is renumbered.
    {
      'pattern': 'DEMO-ITEM-xxx',
      'month': 3,
      'day': 4,
      'existing': <String>['DEMO-ITEM-CD1', 'DEMO-ITEM-CD3'],
      'expect': 'DEMO-ITEM-CD4',
    },
    // A different day starts its own numbering, ignoring other days' ids.
    {
      'pattern': 'DEMO-ITEM-xxx',
      'month': 3,
      'day': 5,
      'existing': <String>['DEMO-ITEM-CD1', 'DEMO-ITEM-CD2'],
      'expect': 'DEMO-ITEM-CE1',
    },
    {
      'pattern': 'CUOPME-OPER-xxx',
      'month': 12,
      'day': 31,
      'existing': <String>[],
      'expect': 'CUOPME-OPER-L41',
    },
  ],
  'documentOps': <Map<String, dynamic>>[
    {
      'op': 'addGen',
      'listPath': 'DEMO/items',
      'pattern': 'DEMO-ITEM-xxx',
      'month': 3,
      'day': 4,
      'expectId': 'DEMO-ITEM-CD1',
      'expectPath': 'DEMO/items-1',
    },
    {
      'op': 'addGen',
      'listPath': 'DEMO/items',
      'pattern': 'DEMO-ITEM-xxx',
      'month': 3,
      'day': 4,
      'expectId': 'DEMO-ITEM-CD2',
      'expectPath': 'DEMO/items-2',
    },
    {
      'op': 'addGen',
      'listPath': 'DEMO/items',
      'pattern': 'DEMO-ITEM-xxx',
      'month': 3,
      'day': 4,
      'expectId': 'DEMO-ITEM-CD3',
      'expectPath': 'DEMO/items-3',
    },
    {
      'op': 'sectionIds',
      'listPath': 'DEMO/items',
      'expect': ['DEMO-ITEM-CD1', 'DEMO-ITEM-CD2', 'DEMO-ITEM-CD3'],
    },
    // Delete the MIDDLE item (CD2): the others keep their ids …
    {'op': 'removeListItem', 'itemPath': 'DEMO/items-2', 'expect': true},
    {
      'op': 'sectionIds',
      'listPath': 'DEMO/items',
      'expect': ['DEMO-ITEM-CD1', 'DEMO-ITEM-CD3'],
    },
    // … and a new same-day item takes CD4 (not the freed CD2): no renumber.
    {
      'op': 'addGen',
      'listPath': 'DEMO/items',
      'pattern': 'DEMO-ITEM-xxx',
      'month': 3,
      'day': 4,
      'expectId': 'DEMO-ITEM-CD4',
      'expectPath': 'DEMO/items-4',
    },
    // Delete the LAST item (CD4) …
    {'op': 'removeListItem', 'itemPath': 'DEMO/items-4', 'expect': true},
    // … a new same-day item REUSES CD4 (criterion 6, same-day reuse).
    {
      'op': 'addGen',
      'listPath': 'DEMO/items',
      'pattern': 'DEMO-ITEM-xxx',
      'month': 3,
      'day': 4,
      'expectId': 'DEMO-ITEM-CD4',
      'expectPath': 'DEMO/items-5',
    },
    // Criterion 5: an arbitrary override is accepted …
    {'op': 'override', 'itemPath': 'DEMO/items-5', 'id': 'DEMO-ITEM-CUSTOM'},
    {
      'op': 'sectionIds',
      'listPath': 'DEMO/items',
      'expect': ['DEMO-ITEM-CD1', 'DEMO-ITEM-CD3', 'DEMO-ITEM-CUSTOM'],
    },
    // … but a colliding override is rejected …
    {
      'op': 'overrideThrows',
      'itemPath': 'DEMO/items-1',
      'id': 'DEMO-ITEM-CUSTOM',
    },
    // … as is adding an explicit id that already exists in the list.
    {
      'op': 'addExplicitThrows',
      'listPath': 'DEMO/items',
      'id': 'DEMO-ITEM-CD1',
    },
  ],
  'listAdd': _listAddCases(),
};

/// AA1 criterion 5 through the `SomList` facade (`section_id_cases.json`
/// `listAdd`): one script on one document, each step's expectation written
/// out as the facade produces it.
Map<String, dynamic> _listAddCases() {
  Map<String, dynamic> step(
    String op,
    String listPath,
    String? pattern, {
    String? content,
    String? sectionId,
    int? month,
    int? day,
    required Map<String, dynamic> expect,
  }) => {
    'op': op,
    'listPath': listPath,
    'pattern': pattern,
    if (content != null) 'content': content,
    if (sectionId != null) 'sectionId': sectionId,
    if (month != null) 'month': month,
    if (day != null) 'day': day,
    'expect': expect,
  };
  const card = 'DEMO/CARD-LST';
  const ref = 'DEMO/REF-LST';
  return {
    'description':
        'The SomList facade\'s add / addContent with an explicit section id '
        '(AA1 criterion 5), on one document, in order. A list with a pattern '
        'stores the given id (a duplicate is refused as `collision` and adds '
        'nothing) or, without one, generates it from the pattern for the '
        'step\'s month and day; a list without a pattern ignores the given id '
        'and appends plainly. After each step: the new item\'s path, its '
        'nested content leaf (null when unset), the list\'s section ids and '
        'items.',
    'steps': [
      step(
        'addContent',
        card,
        'CARD-xxx',
        content: 'alpha',
        sectionId: 'CARD-ALPHA',
        expect: {
          'path': '$card-1',
          'content': 'alpha',
          'sectionIds': ['CARD-ALPHA'],
          'items': ['$card-1'],
        },
      ),
      step(
        'addContent',
        card,
        'CARD-xxx',
        content: 'again',
        sectionId: 'CARD-ALPHA',
        expect: {
          'error': 'collision',
          'sectionIds': ['CARD-ALPHA'],
          'items': ['$card-1'],
        },
      ),
      step(
        'addContent',
        card,
        'CARD-xxx',
        content: 'generated',
        month: 3,
        day: 4,
        expect: {
          'path': '$card-2',
          'content': 'generated',
          'sectionIds': ['CARD-ALPHA', 'CARD-CD1'],
          'items': ['$card-1', '$card-2'],
        },
      ),
      step(
        'add',
        card,
        'CARD-xxx',
        sectionId: 'CARD-BETA',
        expect: {
          'path': '$card-3',
          'content': null,
          'sectionIds': ['CARD-ALPHA', 'CARD-CD1', 'CARD-BETA'],
          'items': ['$card-1', '$card-2', '$card-3'],
        },
      ),
      step(
        'add',
        ref,
        null,
        sectionId: 'REF-IGNORED',
        expect: {
          'path': '$ref-1',
          'content': null,
          'sectionIds': <String>[],
          'items': ['$ref-1'],
        },
      ),
      step(
        'addContent',
        ref,
        null,
        content: 'plain',
        sectionId: 'REF-ALSO-IGNORED',
        expect: {
          'path': '$ref-2',
          'content': 'plain',
          'sectionIds': <String>[],
          'items': ['$ref-1', '$ref-2'],
        },
      ),
    ],
  };
}

/// The serialization-order corpus (AA1 criterion 7). A small model whose fields
/// declare `@SerializationOrder` in reverse-alphabetical order, so a correct
/// emission (ZETA, MID, ALPHA) is visibly different from the alphabetical
/// default. Form fields follow their declared order (title before author).
/// Expected results are computed live so `UPDATE_CORPUS` keeps them honest.
Map<String, dynamic> _serializationOrderCase() {
  final meta = <String, dynamic>{
    'metaSchemaVersion': 1,
    'modelVersion': 1,
    'roots': [
      {'type': 'Root', 'title': 'Demo', 'sectionId': 'DEMO'},
    ],
    'classes': {
      'Root': {
        'name': 'Root',
        'sectionId': 'DEMO',
        'fields': [
          {
            'name': 'head',
            'kind': 'form',
            'sectionId': 'HEAD',
            'serializationOrder': 0,
            'formFields': [
              {'name': 'title', 'label': 'Title', 'type': 'String'},
              {'name': 'author', 'label': 'Author', 'type': 'String'},
            ],
          },
          {
            'name': 'zeta',
            'kind': 'content',
            'sectionId': 'ZETA',
            'serializationOrder': 1,
          },
          {
            'name': 'mid',
            'kind': 'content',
            'sectionId': 'MID',
            'serializationOrder': 2,
          },
          {
            'name': 'alpha',
            'kind': 'content',
            'sectionId': 'ALPHA',
            'serializationOrder': 3,
          },
        ],
      },
    },
  };
  final model = SpecModel.fromJson(meta);
  final order = SpecSerializationOrder(model);
  const contentPaths = ['DEMO/ALPHA', 'DEMO/MID', 'DEMO/ZETA'];
  // Declared out of declaration order, and interleaved with two names the
  // model does not declare: one case exercises both halves of the rule —
  // declared fields by position, undeclared ones after and alphabetically
  // (SOM §9, "Form-field order"). Without the undeclared pair, a port that
  // simply dropped what it could not place would pass.
  const formFields = ['zzz', 'author', 'aaa', 'title'];
  return {
    'model': meta,
    'contentPaths': contentPaths,
    'expectedOrder': order.orderPaths(contentPaths),
    'formPath': 'DEMO/HEAD',
    'formFields': formFields,
    'expectedFormOrder': order.orderFormFields('DEMO/HEAD', formFields),
  };
}

// --- The SOM §14 DocSpecs tier ----------------------------------------------

/// The corpus schema for the DocSpecs tier — hand-authored in the
/// schema-generator output shape (SOM §13), deliberately small and shaped so a
/// single schema can provoke every one of the thirteen SOM §14 rules.
///
/// It is a *fixture input*, not a golden: the ports load this exact YAML and
/// must reach the same verdicts on the same markdown. The `pattern-check-id`
/// here uses `[0-9]+`, stricter than the `.+` stem check the generator emits,
/// because the cases exercise the regex *mechanism* — the validator is
/// regex-agnostic and any authored pattern is legal in a schema.
///
/// What each feature is here for: `text-required` (textRequired),
/// `max-text-length` (textLengthOut), `pattern-check-id` (idPatternMismatch),
/// `subsection-types` cardinality — `goals`/`goal-item` min 1 for
/// missingRequiredSection, `steps`/`step` min 2 for tooFewItems, `gsum` max 1
/// for tooManyItems — a form-type with a required field and a field
/// pattern-check (missingRequiredField, fieldPatternMismatch), a non-form
/// `format` (formatMismatch, alongside the `title-format` root-id check), the
/// order of `document: sections:` (sectionOutOfOrder) and a `position: any`
/// slot, `note`, whose sections stand anywhere and may hold a `gsum` too, so
/// one id can repeat under two parents (duplicateIdPath only for siblings).
const _docSpecsSchemaYaml = '''
title-format: "# <!--[D00]--> Demo Document"
section-types:
  goal-item:
    prefix: GOAL_ITEM_
    pattern-check-id:
      pattern: "^GOAL-ITEM-[0-9]+\$"
      error-message: IDs of this section must match GOAL-ITEM-xxx
  d00-ovr:
    prefix: D00_OVR
    text-required: true
  d00-hdr:
    prefix: D00_HDR
    format: header-form
  gsum:
    prefix: GSUM
    max-text-length: 20
  diag:
    prefix: DIAG
    format: mermaid
  step:
    prefix: STEP_
  steps:
    prefix: STEPS
    subsection-types:
      step:
        min-count: 2
        max-count: infinite
  goals:
    prefix: GOALS
    subsection-types:
      goal-item:
        min-count: 1
        max-count: infinite
      gsum:
        max-count: 1
  refs-lst:
    prefix: REFS_LST
    max-text-length: 0
    subsection-types:
      ref-item:
        min-count: 2
        max-count: infinite
  ref-item:
    prefix: REFS_
    pattern-check-id:
      pattern: "^REFS-[0-9]+\$"
    format: ref-form
  link-lst:
    prefix: LINK_LST
    max-text-length: 0
    subsection-types:
      link-item:
        min-count: 1
        max-count: infinite
  link-ref:
    prefix: LINK_REF
    format: ref-form
  link-item:
    prefix: LINK_
    subsection-types:
      link-ref:
        min-count: 1
        max-count: 1
  crit-lst:
    prefix: CRIT_LST
    max-text-length: 0
    subsection-types:
      crit-item:
        min-count: 2
        max-count: 3
  crit-item:
    prefix: CRIT_
    pattern-check-id:
      pattern: "^CRIT-[0-9]+\$"
    format: crit-form
  attr:
    prefix: ATTR
    subsection-types:
      iden:
        min-count: 1
        max-count: 1
      cons-lst:
        max-count: 1
  iden:
    prefix: IDEN
    format: iden-form
  cons-lst:
    prefix: CONS_LST
    subsection-types:
      cons-item:
        min-count: 1
        max-count: infinite
  cons-item:
    prefix: CONS_
    format: cons-form
  note:
    prefix: NOTE
    subsection-types:
      gsum:
        max-count: 1
  embs:
    prefix: EMBS
    subsection-types:
      emb-item:
        max-count: infinite
      emb-lost:
        max-count: 1
      emb-free:
        max-count: 1
  emb-item:
    prefix: EMB_
    format: yaml
    content:
      media-type: application/vnd.tom.conformance.golden+yaml
      schema: embedded_schemas/golden/golden-list.schema.json
      shape: list
      item-key: id
  emb-lost:
    prefix: LOST
    format: yaml
    content:
      media-type: application/vnd.tom.conformance.golden+yaml
      schema: embedded_schemas/golden/missing.schema.json
      shape: list
  emb-free:
    prefix: FREE
    format: yaml
    content:
      media-type: application/vnd.tom.conformance.golden+yaml
      schema: embedded_schemas/golden/golden-unsupported.schema.json
      shape: list
form-types:
  ref-form:
    fields:
      - fieldname: Target
        required: true
        pattern-check:
          pattern: "^[A-Z]"
  crit-form:
    fields:
      - fieldname: Given
        required: true
      - fieldname: When
      - fieldname: Then
        pattern-check:
          pattern: "^[a-z]"
  iden-form:
    fields:
      - fieldname: ColumnName
        required: true
      - fieldname: Description
  cons-form:
    fields:
      - fieldname: Mandatory
        required: true
        pattern-check:
          pattern: "^(Yes|No)\$"
  header-form:
    fields:
      - fieldname: author
        required: true
      - fieldname: reviewer
        pattern-check:
          pattern: "^[A-Z]"
          error-message: Reviewer must start with an uppercase letter
document:
  sections:
    d00-ovr:
      section-type: d00-ovr
    d00-hdr:
      section-type: d00-hdr
      optional: true
    goals:
      section-type: goals
      optional: true
    steps:
      section-type: steps
      optional: true
    diag:
      section-type: diag
      optional: true
    refs-lst:
      section-type: refs-lst
      optional: true
    link-lst:
      section-type: link-lst
      optional: true
    crit-lst:
      section-type: crit-lst
      optional: true
    attr:
      section-type: attr
      optional: true
    note:
      section-type: note
      optional: true
      position: any
    embs:
      section-type: embs
      optional: true
      position: any
''';

/// The clean document every violation case is a minimal edit of. Keeping one
/// base means each case's expected line numbers stay legible: the edit and the
/// reported line are visibly the same place.
const _docSpecsValidDoc = '''
<!-- docspec: demo-document/1.0 -->
# <!--[D00]--> Demo Document

Intro text.

## <!--[D00-OVR]--> Overview

Some overview text.

## <!--[D00-HDR]--> Header

Author: Alice
Reviewer: Bob

## <!--[GOALS]--> Goals

### <!--[GOAL-ITEM-1]--> Goal 1

First goal.

### <!--[GOAL-ITEM-2]--> Goal 2

Second goal.
''';

/// The hand-authored markdown inputs, one per named case. Every one of the
/// thirteen SOM §14 rules is provoked by at least one of these; the final case
/// provokes three at once, pinning the "never fail-fast" contract as a
/// cross-language obligation rather than a Dart-only unit test.
List<Map<String, String>> _docSpecsMarkdownCases() {
  Map<String, String> c(String name, String markdown) => {
    'name': name,
    'markdown': markdown,
  };
  return [
    c('valid', _docSpecsValidDoc),
    // Review annotations are text of the section they sit in, never structure
    // (SOM §11.9.5): a form preamble holding a combined question block and a
    // comment block, and a narrative section holding blocks and inline marks,
    // validate exactly like the plain document.
    c(
      'annotationsInFormPreambleAndText',
      _docSpecsValidDoc
          .replaceFirst(
            'Author: Alice\nReviewer: Bob\n',
            '> **\u2753 Open questions on these fields**\n>\n'
                '> **\u2753 BQ-1 \u2014 Reviewer:** who reviews?\n>\n'
                '> **Answer:** Bob\n\n'
                '> \u2b06\ufe0f **C-1** (Alexis): Name the author too.\n\n'
                'Author: Alice {++ Smith ++}\nReviewer: Bob\n',
          )
          .replaceFirst(
            'Some overview text.\n',
            'Some {~~ overview ~> summary ~~} text.\n\n'
                '> \u2b06\ufe0f (Alexis): Too short.\n\n'
                '> **\u2753 BQ-2 \u2014 Scope:** one page?\n>\n> **Answer:**\n',
          ),
    ),
    // ...and so they count toward a section's text length like any text.
    c(
      'annotationCountsAsSectionText',
      _docSpecsValidDoc.replaceFirst(
        'Second goal.\n',
        'Second goal.\n\n### <!--[GSUM]--> Summary\n\nShort.\n\n'
            '> \u2b06\ufe0f (Alexis): this comment makes it too long\n',
      ),
    ),
    c(
      'unknownSection-unresolvableId',
      _docSpecsValidDoc.replaceFirst(
        '### <!--[GOAL-ITEM-2]--> Goal 2',
        '### <!--[XYZ-2]--> Goal 2',
      ),
    ),
    c(
      'unknownSection-disallowedPosition',
      _docSpecsValidDoc.replaceFirst(
        '### <!--[GOAL-ITEM-2]--> Goal 2',
        '### <!--[DIAG]--> Diagram',
      ),
    ),
    c(
      'missingRequiredSection-documentSlot',
      _docSpecsValidDoc.replaceFirst(
        '## <!--[D00-OVR]--> Overview\n\nSome overview text.\n\n',
        '',
      ),
    ),
    c(
      'missingRequiredSection-subsection',
      _docSpecsValidDoc.replaceFirst(
        '\n### <!--[GOAL-ITEM-1]--> Goal 1\n\nFirst goal.\n'
            '\n### <!--[GOAL-ITEM-2]--> Goal 2\n\nSecond goal.\n',
        '\nGoals prose but no goal items.\n',
      ),
    ),
    c(
      'idPatternMismatch',
      _docSpecsValidDoc.replaceFirst('GOAL-ITEM-2', 'GOAL-ITEM-B'),
    ),
    c(
      'tooFewItems',
      '$_docSpecsValidDoc\n## <!--[STEPS]--> Steps\n\n'
          '### <!--[STEP-1]--> Step one\n\nOnly one step.\n',
    ),
    c(
      'tooManyItems',
      '$_docSpecsValidDoc\n### <!--[GSUM]--> Summary\n\nOne.\n'
          '\n### <!--[GSUM-2]--> Summary\n\nTwo.\n',
    ),
    // The root's children follow the order of `document: sections:`.
    c(
      'sectionOutOfOrder',
      '${_docSpecsValidDoc.replaceFirst('## <!--[D00-HDR]--> Header\n\n'
              'Author: Alice\nReviewer: Bob\n\n', '')}'
          '\n## <!--[D00-HDR]--> Header\n\nAuthor: Alice\nReviewer: Bob\n',
    ),
    // ...except a `position: any` slot's sections, which stand anywhere.
    c(
      'positionAny-anywhere-valid',
      _docSpecsValidDoc
          .replaceFirst(
            '## <!--[D00-OVR]--> Overview\n',
            '## <!--[NOTE-1]--> First note\n\nBefore the overview.\n\n'
                '## <!--[D00-OVR]--> Overview\n',
          )
          .replaceFirst(
            '## <!--[GOALS]--> Goals\n',
            '## <!--[NOTE-2]--> Second note\n\nBetween.\n\n'
                '## <!--[GOALS]--> Goals\n',
          ),
    ),
    // An id path is unique: a sibling's id repeated is a finding (its
    // descendants are not reported again)...
    c(
      'duplicateIdPath',
      '$_docSpecsValidDoc\n### <!--[GOAL-ITEM-2]--> Goal 2 again\n\nThird.\n'
          '\n## <!--[NOTE-1]--> Note\n\n### <!--[GSUM]--> Summary\n\nOne.\n'
          '\n## <!--[NOTE-1]--> Note\n\n### <!--[GSUM]--> Summary\n\nTwo.\n',
    ),
    // ...the same id under two parents is not.
    c(
      'repeatedIdUnderDifferentParents-valid',
      '$_docSpecsValidDoc\n### <!--[GSUM]--> Summary\n\nOne.\n'
          '\n## <!--[NOTE-1]--> Note\n\n### <!--[GSUM]--> Summary\n\nTwo.\n',
    ),
    c(
      'missingRequiredField',
      _docSpecsValidDoc.replaceFirst('Author: Alice\n', ''),
    ),
    c(
      'fieldPatternMismatch',
      _docSpecsValidDoc.replaceFirst('Reviewer: Bob', 'Reviewer: bob'),
    ),
    c(
      'textRequired',
      _docSpecsValidDoc.replaceFirst('Some overview text.\n\n', ''),
    ),
    c(
      'textLengthOut',
      '$_docSpecsValidDoc\n### <!--[GSUM]--> Summary\n\n'
          'A goals summary far longer than the twenty characters allowed.\n',
    ),
    c(
      'formatMismatch-rootId',
      _docSpecsValidDoc.replaceFirst('# <!--[D00]-->', '# <!--[D99]-->'),
    ),
    c(
      'formatMismatch-missingFence',
      '$_docSpecsValidDoc\n## <!--[DIAG]--> Diagram\n\nno fence here\n',
    ),
    c(
      'malformedHeading',
      '$_docSpecsValidDoc\n## Plain Heading With No Comment\n\nBody.\n',
    ),
    // SOM §11.4 rule 2 — the form block as the emitter writes it: one blank
    // line between field groups, and a value that carries a markdown list.
    // Neither the separator nor a list line is a field boundary; only a
    // declared `Field:` label at column 0 is.
    c(
      'form-blankLineSeparated-valid',
      _docSpecsValidDoc.replaceFirst(
        'Author: Alice\nReviewer: Bob\n',
        'Author: Alice\n\nReviewer: Bob\n',
      ),
    ),
    c(
      'form-listInValue-valid',
      _docSpecsValidDoc.replaceFirst(
        'Author: Alice\nReviewer: Bob\n',
        'Author: Alice\n- drafted the overview\n- Reviewer: bob, a list item\n'
            '\nReviewer: Bob\n',
      ),
    ),
    // A list line naming a declared field is not that field: `author` stays
    // missing even though `- Author: Alice` sits in the body.
    c(
      'form-listLineIsNotALabel-missingRequiredField',
      _docSpecsValidDoc.replaceFirst(
        'Author: Alice\nReviewer: Bob\n',
        'Reviewer: Bob\n- Author: Alice\n',
      ),
    ),
    // A blank line does not end a field: text after it is still the value, so
    // the pattern-check sees `bob` and fails at the `Reviewer:` line.
    c(
      'form-blankLineDoesNotEndField-fieldPatternMismatch',
      _docSpecsValidDoc.replaceFirst(
        'Author: Alice\nReviewer: Bob\n',
        'Author: Alice\n\nReviewer:\n\nbob\n',
      ),
    ),
    c(
      'multipleViolations-neverFailFast',
      _docSpecsValidDoc
          .replaceFirst('Author: Alice\n', '')
          .replaceFirst('Reviewer: Bob', 'Reviewer: bob')
          .replaceFirst('GOAL-ITEM-2', 'GOAL-ITEM-B'),
    ),
  ];
}

/// The DocSpecs corpus table: the hand-authored markdown plus the violation
/// list the *reference* implementation produces for it. SOM §14 names the Dart
/// rule/sectionId/line triples as the golden reference, so the expectations are
/// computed rather than transcribed — a hand-typed line number would only be a
/// second, drift-prone source of truth. The message text is deliberately not
/// carried: it is prose, and pinning it across nine languages would make
/// rewording a nine-package change for no contractual gain.
List<Map<String, Object?>> _docSpecsCases() {
  final schema = DocSpecsSchema.fromYamlText(_docSpecsSchemaYaml);
  // A case carrying `tomSpecs` is validated as a TomSpecs rendition.
  Map<String, Object?> entry(Map<String, Object> c, {bool rv = false}) {
    final tomSpecs = c['tomSpecs'] == true;
    final validator = DocSpecsValidator(schema, tomSpecs: tomSpecs);
    return {
      'name': c['name'],
      if (rv) 'readingView': true,
      if (tomSpecs) 'tomSpecs': true,
      'markdown': c['markdown'],
      'violations': [
        for (final v in validator.validateMarkdown(c['markdown']! as String))
          {'rule': v.rule.name, 'sectionId': v.sectionId, 'line': v.line},
      ],
    };
  }

  return [
    for (final c in _docSpecsMarkdownCases()) entry(c),
    // The reading view's table forms and list bodies (04a_rdv2), which all
    // nine runners read.
    for (final c in readingViewDocSpecsCases(_docSpecsValidDoc))
      entry(c, rv: true),
    // The reading notation's nine rules, one case each.
    for (final c in notationDocSpecsCases(_docSpecsValidDoc)) entry(c),
  ];
}

// ---------------------------------------------------------------------------
// spec_text_pattern / spec_query / spec_node_creation corpus builders
// ---------------------------------------------------------------------------

/// The portable pattern subset's own table.
///
/// Separate from [_queryCases] on purpose. The query table only exercises the
/// handful of patterns the fixture's text happens to make interesting, while
/// the matcher is nine hand-written transcriptions of a backtracking algorithm
/// — the place a port is *most* likely to differ. Greedy give-back, the
/// empty-match advance rule, class parsing corners and every compile rejection
/// are pinned here so a divergence names the pattern that broke rather than
/// showing up as a missing query hit three layers up.
///
/// Each case is either a match case (`spans`) or a rejection (`error: true`).
List<Map<String, dynamic>> _patternCases() {
  final cases = <Map<String, dynamic>>[];

  void match(
    String pattern,
    String text, {
    bool regex = true,
    bool caseInsensitive = false,
  }) {
    final p = regex
        ? SomTextPattern.compile(pattern, caseInsensitive: caseInsensitive)
        : SomTextPattern.literal(pattern, caseInsensitive: caseInsensitive);
    cases.add({
      'pattern': pattern,
      'regex': regex,
      'caseInsensitive': caseInsensitive,
      'text': text,
      'spans': [
        for (final s in p.allMatches(text)) [s.start, s.end],
      ],
    });
  }

  void rejects(String pattern) {
    // Computed, never asserted by hand: if compile stops rejecting, the
    // generator throws here under UPDATE_CORPUS instead of quietly writing a
    // case that says nothing.
    try {
      SomTextPattern.compile(pattern);
      throw StateError('pattern "$pattern" was expected to be rejected');
    } on SomPatternError {
      cases.add({'pattern': pattern, 'regex': true, 'error': true});
    }
  }

  // -- literals are wholly uninterpreted --
  match('a.c', 'a.c abc', regex: false);
  match('aa', 'aaaa', regex: false);
  match('aba', 'ababa', regex: false); // overlaps are not both reported
  match('', 'ab', regex: false); // empty match advances one character
  match('[x]', 'a[x]b', regex: false);

  // -- the grammar --
  match('a.c', 'abc adc a c');
  match('a.*c', 'abcxxc'); // greedy, then gives back until the tail fits
  match('a.*', 'abc');
  match('ab+', 'a ab abb');
  match('ab?c', 'ac abc');
  match('a*', 'aaa b'); // zero-width matches around a non-member
  match('[a-c1]x', 'ax bx cx dx 1x');
  match('[^abc]', 'abcd');
  match('[]a]', ']a'); // POSIX: `]` right after `[` is a member
  match('[a-]', 'a-'); // trailing `-` is a literal
  match('^a', 'aa');
  match(r'a$', 'aa');
  match(r'^ab$', 'ab');
  match(r'^a$', 'a\na'); // anchors bind to the text, not to a line
  match(r'a\.c', 'a.c abc');
  match(r'\(a\)', '(a)');
  match('a|b', 'a|b'); // outside the grammar, so an ordinary literal
  match('(a)', '(a)');
  match('.*', ''); // the empty text still offers one start position

  // -- ASCII-only case folding --
  match('abc', 'ABC', caseInsensitive: true);
  match('ABC', 'abc', caseInsensitive: true);
  match('[a-z]+', 'ABC', caseInsensitive: true);
  match('[A-Z]+', 'abc', caseInsensitive: true);
  match(
    'ä',
    'Ä',
    caseInsensitive: true,
  ); // non-ASCII is deliberately not folded
  match('Hello', 'hello', regex: false, caseInsensitive: true);

  // -- offsets are UTF-16 code units, not bytes and not code points --
  // The folding case above yields no spans, so on its own it says nothing
  // about how a port indexes text. These do: each puts a match *after*
  // non-ASCII text, so the reported start differs under every plausible
  // indexing. In "äöü-x" the `x` starts at code unit 4, but at byte 7 in
  // UTF-8; in "𝄞-x" (a non-BMP clef, one code point, a surrogate pair) it
  // starts at code unit 4 but at code point 3 — which is what separates a
  // UTF-16 port from one indexing by code point, the two that agree
  // everywhere in the BMP.
  match('x', 'äöü-x'); // `x` at unit 4 — it would be byte 7 in UTF-8
  match('x', '𝄞-x'); // `x` at unit 3 — it would be code point 2
  // And `.` is one code *unit*, not one character: against a lone surrogate
  // pair it matches twice, each half. Unlovely, but it is the contract the
  // offsets already imply, and pinning it stops a port whose `.` walks
  // characters (the natural reading in Python, Go and Rust) from quietly
  // reporting one span where the reference reports two.
  match('.', '𝄞');

  // -- compile rejections --
  rejects('*a');
  rejects('^*');
  rejects(r'$?');
  rejects('a+*');
  rejects('[abc');
  rejects('[z-a]');
  rejects('ab\\');
  rejects('[a\\');
  rejects(r'\w');
  rejects(r'\d');
  rejects(r'\s');
  rejects(r'\1');
  rejects(r'slip\w+');

  return cases;
}

/// The `spec_query` surface over the corpus fixture (SOM §9).
///
/// One case per query, holding the query in its wire form plus the full match
/// list in document order. Because the list is ordered and complete, replaying
/// it also pins the cursor: `toList()` must produce exactly this, and `count`
/// must equal its length. `take` is pinned by [_cursorScript], which needs a
/// script rather than a table.
///
/// Three dimensions the fixture cannot reach — `mapsTo`, `detailedIn` and a
/// `headline` sourced from a class/field doc comment — are covered by
/// negative cases only (a filter that must match nothing), because no class or
/// field in `model.meta.json` carries those annotations. Making them positive
/// needs a fixture change, which is tracked separately.
List<Map<String, dynamic>> _queryCases(SpecModel model, SpecDocument doc) {
  final engine = SpecQueryEngine(model: model, document: doc);
  final cases = <Map<String, dynamic>>[];

  void run(String name, SpecQuery q, Map<String, dynamic> wire) {
    final matches = engine.query(q).toList();
    cases.add({
      'name': name,
      'query': wire,
      'matches': [
        for (final m in matches)
          {
            'path': m.path,
            'kind': m.kind.name,
            'classId': m.classId,
            'headline': m.headline,
            'snippet': m.snippet,
            'spans': [
              for (final s in m.matchSpans) [s.start, s.end],
            ],
          },
      ],
    });
  }

  // -- a list item is known by its own section id (llm_and_d4rt_tools.md §6) --
  run(
    "sectionIdExact finds a list item by its stored override id",
    const SpecQuery(sectionIdExact: 'CARD-ALPHA'),
    {'sectionIdExact': 'CARD-ALPHA'},
  );
  run(
    'sectionIdExact finds an anonymous list item by its positional id',
    const SpecQuery(sectionIdExact: 'CARD-2'),
    {'sectionIdExact': 'CARD-2'},
  );
  run(
    "sectionIdExact on a list's own id matches the list, not its items",
    const SpecQuery(sectionIdExact: 'CARD-LST'),
    {'sectionIdExact': 'CARD-LST'},
  );
  run(
    'sectionIdPrefix reaches list items through their own ids',
    const SpecQuery(sectionIdPrefix: 'CARD-'),
    {'sectionIdPrefix': 'CARD-'},
  );

  // -- text dimension --
  run('text substring in a content leaf', const SpecQuery(text: 'Hello'), {
    'text': 'Hello',
  });
  run('text substring spanning several nodes', const SpecQuery(text: 'Line'), {
    'text': 'Line',
  });
  run('text substring in a form field', const SpecQuery(text: 'bob@'), {
    'text': 'bob@',
  });
  run(
    'text substring in a stored headline',
    const SpecQuery(text: 'Executive'),
    {'text': 'Executive'},
  );
  // A wrapper section (SOM §11.6) holds its text at its own path, with no
  // content child: the text is found there, at the section's path.
  run(
    "text in a wrapper section's own text",
    const SpecQuery(text: 'Wrapper-section'),
    {'text': 'Wrapper-section'},
  );
  run('text matching nothing', const SpecQuery(text: 'no-such-text'), {
    'text': 'no-such-text',
  });
  run('text is case-sensitive by default', const SpecQuery(text: 'HELLO'), {
    'text': 'HELLO',
  });
  run(
    'text case-insensitive',
    const SpecQuery(text: 'HELLO', caseInsensitive: true),
    {'text': 'HELLO', 'caseInsensitive': true},
  );
  run('text with several spans in one value', const SpecQuery(text: 'card'), {
    'text': 'card',
  });
  run('regex over content', const SpecQuery(text: 'Line [a-z]+', regex: true), {
    'text': 'Line [a-z]+',
    'regex': true,
  });
  run(
    'regex anchored to the whole value',
    const SpecQuery(text: r'^Hello$', regex: true),
    {'text': r'^Hello$', 'regex': true},
  );
  run(
    'regex case-insensitive',
    const SpecQuery(text: '[A-Z]lice', regex: true, caseInsensitive: true),
    {'text': '[A-Z]lice', 'regex': true, 'caseInsensitive': true},
  );

  // -- structural dimensions --
  run('kinds filter', const SpecQuery(kinds: {SpecNodeKind.form}), {
    'kinds': ['form'],
  });
  run(
    'kinds filter admitting several kinds',
    const SpecQuery(kinds: {SpecNodeKind.list, SpecNodeKind.root}),
    {
      'kinds': ['list', 'root'],
    },
  );
  run('className filter', const SpecQuery(className: 'Item'), {
    'className': 'Item',
  });
  run('sectionIdExact filter', const SpecQuery(sectionIdExact: 'TTL'), {
    'sectionIdExact': 'TTL',
  });
  run('sectionIdPrefix filter', const SpecQuery(sectionIdPrefix: 'CARD'), {
    'sectionIdPrefix': 'CARD',
  });
  run('pathGlob within one segment', const SpecQuery(pathGlob: 'DEMO/*'), {
    'pathGlob': 'DEMO/*',
  });
  run('pathGlob crossing segments', const SpecQuery(pathGlob: 'DEMO/**'), {
    'pathGlob': 'DEMO/**',
  });
  run('pathGlob with a literal tail', const SpecQuery(pathGlob: '**/label'), {
    'pathGlob': '**/label',
  });
  run('pathGlob matching nothing', const SpecQuery(pathGlob: 'NOPE/*'), {
    'pathGlob': 'NOPE/*',
  });

  // -- state dimension (SpecStateFilter — both constants) --
  run('state nonEmpty', const SpecQuery(state: SpecStateFilter.nonEmpty), {
    'state': 'nonEmpty',
  });
  run('state empty', const SpecQuery(state: SpecStateFilter.empty), {
    'state': 'empty',
  });
  run(
    'state empty within one subtree',
    const SpecQuery(state: SpecStateFilter.empty, pathGlob: 'DEMO/REG/**'),
    {'state': 'empty', 'pathGlob': 'DEMO/REG/**'},
  );

  // -- annotation dimensions (Card carries both; see its meta entry) --
  // Positive first: a negative case alone is satisfied just as well by a
  // runtime that never implemented the filter, so it pins nothing on its own.
  run(
    'mapsTo filter selects the annotated class\'s nodes',
    const SpecQuery(mapsTo: 'CS00-CARD'),
    {'mapsTo': 'CS00-CARD'},
  );
  run(
    'detailedIn filter selects the annotated class\'s nodes',
    const SpecQuery(detailedIn: 'BP00-CARDS'),
    {'detailedIn': 'BP00-CARDS'},
  );
  run(
    'mapsTo filter matches nothing when the target is unknown',
    const SpecQuery(mapsTo: 'SomeTarget'),
    {'mapsTo': 'SomeTarget'},
  );
  run(
    'detailedIn filter matches nothing when the target is unknown',
    const SpecQuery(detailedIn: 'SomeDoc'),
    {'detailedIn': 'SomeDoc'},
  );

  // -- combinations: the filters are conjunctive --
  run(
    'text and kind together',
    const SpecQuery(text: 'card', kinds: {SpecNodeKind.form}),
    {
      'text': 'card',
      'kinds': ['form'],
    },
  );
  run(
    'prefix and state together',
    const SpecQuery(sectionIdPrefix: 'CARD', state: SpecStateFilter.nonEmpty),
    {'sectionIdPrefix': 'CARD', 'state': 'nonEmpty'},
  );
  run(
    'every dimension unset returns the whole document in order',
    const SpecQuery(),
    const <String, dynamic>{},
  );

  return cases;
}

/// The node projection surface (`SpecQueryEngine.projectNodes`), which the
/// search index is built from. Ordered, so it pins the structural walk itself —
/// the same walk the query's candidate set comes from.
List<Map<String, dynamic>> _projectionCases(SpecModel model, SpecDocument doc) {
  final engine = SpecQueryEngine(model: model, document: doc);
  return [
    for (final p in engine.projectNodes())
      {
        'path': p.path,
        'kind': p.kind.name,
        'classId': p.classId,
        'sectionId': p.sectionId,
        'mapsTo': p.mapsTo,
        'detailedIn': p.detailedIn,
        'headline': p.headline,
        'searchableStrings': p.searchableStrings,
        'hasValue': p.hasValue,
      },
  ];
}

/// The fixture's CodeSpecs area catalogue — the machine-readable form of
/// `codespecs_mapping.md` §4.1 + §4.4.3 + §4.4.6, cut down to the six areas the
/// fixture's routing verdicts name.
///
/// The `CE-*` codes, canonical ids, `@CodeSpecKind` values, `Cs*` annotations
/// and "Built on" cells are the **real** `codespecs_mapping.md` §4.1 rows, and
/// the seven slices are that document's real `codespecs_mapping.md` §4.4.3
/// table with its real
/// citation edges: the catalogue is an *input*
/// to the extractor, so a synthetic one would pin the plumbing while leaving the
/// vocabulary — the half a port can get wrong in nine identical ways — unpinned.
/// What is cut down is only *how many* rows, never what a row says.
Map<String, dynamic> _codeSpecsCatalogJson() => {
  'source': 'codespecs_mapping.md §4.1 + §4.4.3 + §4.4.6',
  'slices': [
    {
      'number': 1,
      'title': 'Shared const catalogues',
      'project': '<app>_codespec_shared',
      'cites': <int>[],
    },
    {
      'number': 2,
      'title': 'Shared contract',
      'project': '<app>_codespec_shared',
      'cites': [1],
    },
    {
      'number': 3,
      'title': 'Server persistence & configuration',
      'project': '<app>_codespec_server',
      'cites': [1, 2],
    },
    {
      'number': 4,
      'title': 'Server behaviour',
      'project': '<app>_codespec_server',
      'cites': [1, 2, 3],
    },
    {
      'number': 5,
      'title': 'Client interaction core',
      'project': '<app>_codespec_client',
      'cites': [1, 2],
    },
    {
      'number': 6,
      'title': 'Client presentation & shell',
      'project': '<app>_codespec_client',
      'cites': [1, 5],
    },
    {
      'number': 7,
      'title': 'Server operational',
      'project': '<app>_codespec_server',
      'cites': [3, 4],
    },
  ],
  // In `codespecs_mapping.md` §4.1 catalogue order, which `codespecs_mapping.md` §4.4.6 rule 2 uses as its tie-break and
  // which the extractor emits its extracts in.
  'areas': [
    {
      'code': 'CE-FM',
      'canonicalId': 'Form',
      'part': 'form',
      'annotations': ['@CsForm'],
      'builtOn': '`TomForm`, `TomFormChildContainer` (`tom_flutter_ui`)',
      'attributeSurface': 'codespecs_mapping.md §5.7.2',
      'slices': [5],
      'authoringSteps': [23],
    },
    {
      'code': 'CE-TX',
      'canonicalId': 'Text',
      'part': 'text',
      'annotations': ['@CsText'],
      'builtOn':
          '`TomText` (`tom_flutter_ui`) + `TomTextResourceProvider` '
          '(`tom_core_kernel`); message/i18n-key model `TomMessageKey` / '
          '`TomMessageKeyRegistry` (`tom_core_codespecs`)',
      'attributeSurface': 'codespecs_mapping.md §5.8, §5.21',
      // The fixture's one LOCUS-SPLIT area: SCC-A keys in slice 1, the copy
      // in slice 5. It is what makes `projects` a list rather than a field.
      'slices': [1, 5],
      'authoringSteps': [2, 24],
    },
    {
      'code': 'CE-DB',
      'canonicalId': 'DataAccess',
      'part': 'dataAccess',
      'annotations': ['@CsTable', '@CsColumn', '@CsRepository'],
      'builtOn': 'Tom persistence model + repository (`tom_core_server`)',
      'attributeSurface': 'codespecs_mapping.md §5.13',
      'slices': [3],
      'authoringSteps': [10],
    },
    {
      'code': 'CE-ST',
      'canonicalId': 'ViewState',
      'part': 'viewState',
      'annotations': ['@CsViewModel'],
      'builtOn': '`TomObservable` / `TomObject` (`tom_core_kernel`)',
      'attributeSurface': 'codespecs_mapping.md §5.4',
      'slices': [5],
      'authoringSteps': [23],
    },
    {
      'code': 'CE-NV',
      'canonicalId': 'Navigation',
      'part': 'navigation',
      'annotations': ['@CsRoute', '@CsScreenFlow'],
      'builtOn':
          '`TomPageRoute` (`tom_flutter_ui`); route-id + screen-flow '
          'model (`tom_core_codespecs`)',
      'attributeSurface': 'codespecs_mapping.md §5.11',
      'slices': [5],
      'authoringSteps': [23],
    },
    {
      // Deliberately entry-free: nothing in the fixture routes to it. An
      // area with no content still gets an extract, because "the
      // specification says nothing about this" is a finding the authoring
      // agent must be shown rather than a file that fails to appear.
      'code': 'CE-ER',
      'canonicalId': 'ErrorResult',
      'part': 'errorResult',
      'annotations': ['@CsError'],
      'builtOn':
          '**gap** — plain annotated result/error classes in '
          '`<app>_codespec_shared`; no framework counterpart',
      'attributeSurface': 'codespecs_mapping.md §7',
      'slices': [1],
      'authoringSteps': [2],
    },
  ],
  // The real `codespecs_mapping.md` §4.4.6 rows the six areas are authored
  // in, cells verbatim; `areaCodes` is cut down to the fixture's areas, as the
  // areas themselves are.
  'steps': [
    {
      'number': 2,
      'title':
          '**SCC-A** — CE-ER codes + CE-TX message keys (§4.4.7)', // codespecs_mapping.md
      'slice': 1,
      'placedBy': 'CE-TX (4)',
      'areaCodes': ['CE-TX', 'CE-ER'],
    },
    {
      'number': 10,
      'title': 'CE-DB entities/columns/repositories',
      'slice': 3,
      'placedBy': 'CE-DB (10)',
      'areaCodes': ['CE-DB'],
    },
    {
      'number': 23,
      'title':
          '**SCC-B** — CE-ST + CE-EL + CE-FM + CE-AC + CE-SC + CE-NV (§4.4.7)', // codespecs_mapping.md
      'slice': 5,
      'placedBy': 'CE-EL (1)',
      'areaCodes': ['CE-FM', 'CE-ST', 'CE-NV'],
    },
    {
      'number': 24,
      'title': 'CE-TX copy',
      'slice': 5,
      'placedBy': 'CE-TX (4)',
      'areaCodes': ['CE-TX'],
    },
  ],
};

/// The catalogue's authoring-step table as a runtime reads it back: every
/// step's fields, `stepsFor` per area, and a catalogue written before the
/// table was transcribed, which must still load with no steps.
Map<String, dynamic> _codeSpecsStepCases(Map<String, dynamic> catalogJson) {
  final catalog = CodeSpecsAreaCatalog.fromJson(catalogJson);
  final legacy = CodeSpecsAreaCatalog.fromJson(
    Map.of(catalogJson)..remove('steps'),
  );
  return {
    'steps': [
      for (final s in catalog.steps)
        {
          'number': s.number,
          'title': s.title,
          'slice': s.slice,
          'placedBy': s.placedBy,
          'areaCodes': s.areaCodes,
        },
    ],
    'stepsByArea': {
      for (final a in catalog.areas)
        a.code: [for (final s in catalog.stepsFor(a)) s.number],
    },
    'legacy': {
      'steps': legacy.steps.length,
      'areas': legacy.areas.length,
      'stepsByArea': {
        for (final a in legacy.areas)
          a.code: [for (final s in legacy.stepsFor(a)) s.number],
      },
    },
  };
}

/// The Phase-4 extract generator (`codespecs_mapping.md` §1.1.1) — the machine
/// half that turns a filled document into one bounded, cited extract per
/// CodeSpecs area.
///
/// Four things are pinned, because four things are what the surface exists to
/// get right: a section routed to several areas appears in all of them
/// undeduplicated, a `@FollowUpKind` subtree appears in none, a section routed
/// nowhere is a hard error rather than a silent skip, and every scalar emitted
/// occurs character-for-character in its source. The last is the one that keeps
/// the generator on its side of the `codespecs_derivation_contract.md` §2.8
/// **C1** line, so it is carried as its own table rather than left to a reader.
Map<String, dynamic> _codeSpecsExtractCases(SpecModel model, SpecDocument doc) {
  final catalogJson = _codeSpecsCatalogJson();
  final catalog = CodeSpecsAreaCatalog.fromJson(catalogJson);
  final extractor = CodeSpecsExtractor(
    model: model,
    document: doc,
    catalog: catalog,
  );

  Map<String, dynamic> entryJson(CodeSpecsExtractEntry e) => {
    'sectionId': e.sectionId,
    'headline': e.headline,
    'instanceId': e.instanceId,
    'path': e.path,
    'className': e.className,
    'fieldName': e.fieldName,
    'formField': e.formField,
    'routedBy': e.routedBy,
    'routedAt': e.routedAt,
    'routingNote': e.routingNote,
    'units': e.units,
    'value': e.value,
  };

  return {
    'catalog': catalogJson,
    'stepCases': _codeSpecsStepCases(catalogJson),
    // The `routings` diagnostic: which verdict each walked class carried and
    // where the marker sat. Pinned separately from the extracts because a port
    // can route right and emit wrong, or the reverse, and a single table cannot
    // tell those two apart.
    'routings': [
      for (final r in extractor.routings())
        {
          'path': r.path,
          'className': r.className,
          'verdict': r.verdict.name,
          'values': r.values,
          'note': r.note,
          'declaredAt': r.declaredAt,
        },
    ],
    'extracts': [
      for (final x in extractor.extractAll())
        {
          'area': x.area.code,
          'canonicalId': x.area.canonicalId,
          'part': x.area.kindValue,
          'documentRoot': x.documentRoot,
          'fileStem': x.fileStem,
          // Derived from the slice graph rather than authored on the area, so
          // a port that transcribes the catalogue but not the derivation fails
          // here — CE-TX is the case that discriminates, spanning two slices
          // in two different projects.
          'projects': x.projects,
          'citableParts': x.citableParts,
          'entries': [for (final e in x.entries) entryJson(e)],
          // The two emitted artifacts, byte for byte: the YAML is the artifact
          // of record and the Markdown is the view rendered from it.
          'yaml': x.toYaml(),
          'markdown': x.toMarkdown(),
        },
    ],
    // Hand-edited catalogues with one malformed row each: every runtime must
    // fail naming the row, in this wording, rather than load a 0 or a NaN.
    'catalogErrorCases': [
      {
        "name": 'a slice row without its number fails, naming the slice',
        "catalog": {
          "source": 'malformed',
          "slices": [
            {
              "title": 'Shared types',
              "project": '<app>_codespec_shared',
              "cites": [],
            },
          ],
          "areas": [],
          "steps": [],
        },
        "expect": {
          "messageContains":
              'title "Shared types" is missing a numeric "number"',
        },
      },
      {
        "name": 'a step row without its slice fails, naming the step',
        "catalog": {
          "source": 'malformed',
          "slices": [],
          "areas": [],
          "steps": [
            {
              "number": 3,
              "title": 'Step three',
              "placedBy": 'CE-FM (3)',
              "areaCodes": ['CE-FM'],
            },
          ],
        },
        "expect": {
          "messageContains": 'title "Step three" is missing a numeric "slice"',
        },
      },
      {
        "name": 'a step row without a number or title fails, named by placedBy',
        "catalog": {
          "source": 'malformed',
          "slices": [],
          "areas": [],
          "steps": [
            {
              "slice": 1,
              "placedBy": 'CE-TX (9)',
              "areaCodes": ['CE-TX'],
            },
          ],
        },
        "expect": {
          "messageContains":
              'placedBy "CE-TX (9)" is missing a numeric "number"',
        },
      },
      {
        "name":
            'a slice row whose number is a string fails rather than reading 0',
        "catalog": {
          "source": 'malformed',
          "slices": [
            {
              "number": '2',
              "title": 'Shared contract',
              "project": '<app>_codespec_shared',
              "cites": [],
            },
          ],
          "areas": [],
          "steps": [],
        },
        "expect": {
          "messageContains":
              'title "Shared contract" is missing a numeric "number"',
        },
      },
      {
        "name": 'an area row without its code fails, named by its part',
        "catalog": {
          "source": 'malformed',
          "slices": [],
          "areas": [
            {
              "part": 'form',
              "slices": [5],
              "authoringSteps": [23],
            },
          ],
          "steps": [],
        },
        "expect": {
          "messageContains": 'part "form" is missing a non-empty "code"',
        },
      },
      {
        "name": 'a row carrying no label key is named by its keys',
        "catalog": {
          "source": 'malformed',
          "slices": [
            {"cites": []},
          ],
          "areas": [],
          "steps": [],
        },
        "expect": {
          "messageContains":
              'the row with keys [cites] is missing a numeric "number"',
        },
      },
    ],
    // The `ROUTE-TOTAL` hard error. It carries its OWN model rather than
    // mutating the shared one — the shared `model.meta.json` is a valid model
    // by construction (every class carries a verdict), and a port in a language
    // without cheap structural editing should not have to break it to run this
    // case. The document is empty: the walk descends into a complex member
    // whether or not it holds a value, which is exactly why an unrouted section
    // cannot hide behind being unpopulated.
    'errorCases': [
      {
        'name': 'a section carrying none of the three verdicts is a hard error',
        'model': {
          'metaSchemaVersion': 1,
          'modelVersion': 1,
          'roots': [
            {'type': 'Root', 'title': 'Root', 'sectionId': 'ROOT'},
          ],
          'classes': {
            'Root': {
              'name': 'Root',
              'sectionId': 'ROOT',
              'annotations': [
                {
                  'name': 'Document',
                  'arguments': {'title': 'Root'},
                },
              ],
              'fields': [
                {
                  'name': 'orphan',
                  'kind': 'complex',
                  'sectionId': 'ORP',
                  'type': 'Orphan',
                },
              ],
            },
            'Orphan': {
              'name': 'Orphan',
              'sectionId': 'ORP',
              'fields': [
                {'name': 'body', 'kind': 'content', 'sectionId': 'ORP-BDY'},
              ],
            },
          },
        },
        'state': <String, dynamic>{},
        'expect': {
          'path': 'ROOT/ORP',
          'className': 'Orphan',
          // The message is prose and deliberately unpinned; the invariant id it
          // must name is the contract.
          'messageContains': 'ROUTE-TOTAL',
          // The non-throwing diagnostic reports the same node instead of
          // throwing, so both halves of the surface are covered by one case.
          'routingVerdict': 'unrouted',
        },
      },
    ],
    // Root scoping (`codespecs_prompt.md` §5). A Phase-4 run extracts from ONE
    // specification document, so the walk has exactly one root; the two ways to
    // get that wrong are both loud rather than silent. The model carries two
    // `@Document` roots because a single-root model cannot tell "walks the
    // named root" apart from "walks every root" — the union and the correct
    // answer coincide.
    //
    // `rootType` absent means the caller named nothing. `expect.paths` is every
    // entry path across every extract, in order, which is what makes the union
    // visible: walking both roots would list the other root's path too.
    //
    // `expect.routingVerdicts` is the verdict of every class node the SAME walk
    // reaches, which pins the claim the constructor-resolved root exists to
    // make: `routings()` and `extractAll()` cannot disagree about what was
    // walked. It is also the corpus's only producer of `documentRoot` — `Beta`
    // is a bare `@Document` root, and no other table walks one.
    // `expect.fails` cases pin `messageContains` on a normative fragment — the
    // three failure modes are distinguished by `holds no value` (a named root
    // the document never populates, the `D13CodeSpecsProjection` mistake),
    // `populated roots` (ambiguous) and `no document root` (unknown name).
    //
    // That an empty document over a SINGLE-root model still resolves is pinned
    // by `errorCases` above rather than here: it only reaches `ROUTE-TOTAL`
    // because root resolution succeeded over an empty `state`.
    'rootCases': [
      {
        'name': 'an explicit root scopes the walk to that root alone',
        'model': _codeSpecsTwoRootModelJson(),
        'state': {
          'content': {'ALP/TTL': 'Alpha title', 'BET/NTS/NTE': 'Beta note'},
        },
        'rootType': 'Alpha',
        'expect': {
          'fails': false,
          'root': 'Alpha',
          'documentRoot': 'ALP',
          'paths': ['ALP/TTL'],
          'routingVerdicts': ['feedsCode'],
        },
      },
      {
        'name': 'the root defaults to the one the document populates',
        'model': _codeSpecsTwoRootModelJson(),
        'state': {
          'content': {'BET/NTS/NTE': 'Beta note'},
        },
        'expect': {
          'fails': false,
          'root': 'Beta',
          'documentRoot': 'BET',
          'paths': ['BET/NTS/NTE'],
          'routingVerdicts': ['documentRoot', 'feedsCode'],
        },
      },
      {
        'name': 'a section id names its root as well as the type does',
        'model': _codeSpecsTwoRootModelJson(),
        'state': {
          'content': {'ALP/TTL': 'Alpha title'},
        },
        'rootType': 'ALP',
        'expect': {
          'fails': false,
          'root': 'Alpha',
          'documentRoot': 'ALP',
          'paths': ['ALP/TTL'],
          'routingVerdicts': ['feedsCode'],
        },
      },
      {
        'name': 'naming a root the document never populates is an error',
        'model': _codeSpecsTwoRootModelJson(),
        'state': {
          'content': {'ALP/TTL': 'Alpha title'},
        },
        'rootType': 'Beta',
        'expect': {
          'fails': true,
          'path': 'BET',
          'className': 'Beta',
          'messageContains': 'holds no value',
        },
      },
      {
        'name': 'a document populating more than one root is an error',
        'model': _codeSpecsTwoRootModelJson(),
        'state': {
          'content': {'ALP/TTL': 'Alpha title', 'BET/NTS/NTE': 'Beta note'},
        },
        'expect': {
          'fails': true,
          'path': '',
          'className': '',
          'messageContains': 'populated roots',
        },
      },
      {
        'name': 'a root the model does not have is an error',
        'model': _codeSpecsTwoRootModelJson(),
        'state': {
          'content': {'ALP/TTL': 'Alpha title'},
        },
        'rootType': 'Gamma',
        'expect': {
          'fails': true,
          'path': '',
          'className': 'Gamma',
          'messageContains': 'no document root',
        },
      },
      // A `@CodeSpecsProjection` root is a generation input, never a
      // specification document (`codespecs_mapping.md` §8.4): filled, it would
      // otherwise resolve and answer every area with an empty extract. The
      // refusal reads the annotation, so the root's type name is arbitrary.
      {
        'name': 'a populated generation-projection root is refused',
        'model': _codeSpecsProjectionModelJson(),
        'state': {
          'content': {'PRJ/NTS/NTE': 'Projected note'},
        },
        'expect': {
          'fails': true,
          'path': 'PRJ',
          'className': 'Proj',
          'messageContains': 'generation projection',
        },
      },
      {
        'name': 'naming a generation-projection root is refused',
        'model': _codeSpecsProjectionModelJson(),
        'state': {
          'content': {'PRJ/NTS/NTE': 'Projected note'},
        },
        'rootType': 'PRJ',
        'expect': {
          'fails': true,
          'path': 'PRJ',
          'className': 'Proj',
          'messageContains': 'generation projection',
        },
      },
    ],
  };
}

/// Two `@Document` roots over two disjoint path spaces, each routed to one
/// area, for the `rootCases` table.
///
/// The two roots are deliberately shaped differently, because the walk root is
/// the one node whose verdict depends on being the root. `Alpha` carries
/// `@CodeSpecKind` itself; `Beta` is a bare `@Document` whose content is routed
/// by a child section — the shape of a real specification document, and the
/// only place the corpus produces the `documentRoot` verdict now that the walk
/// enters exactly one root (`codespecs_prompt.md` §5).
Map<String, dynamic> _codeSpecsTwoRootModelJson() => {
  'metaSchemaVersion': 1,
  'modelVersion': 1,
  'roots': [
    {'type': 'Alpha', 'title': 'Alpha', 'sectionId': 'ALP'},
    {'type': 'Beta', 'title': 'Beta', 'sectionId': 'BET'},
  ],
  'classes': {
    'Alpha': {
      'name': 'Alpha',
      'sectionId': 'ALP',
      'annotations': [
        {
          'name': 'Document',
          'arguments': {'title': 'Alpha'},
        },
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.form'],
          },
        },
      ],
      'fields': [
        {'name': 'title', 'kind': 'content', 'sectionId': 'TTL'},
      ],
    },
    'Beta': {
      'name': 'Beta',
      'sectionId': 'BET',
      // No routing verdict: a bare `@Document` root is structurally exempt
      // from `ROUTE-TOTAL` (a root is the document, not a section of it),
      // so walking it yields `documentRoot` and its child carries the
      // routing.
      'annotations': [
        {
          'name': 'Document',
          'arguments': {'title': 'Beta'},
        },
      ],
      'fields': [
        {
          'name': 'notes',
          'kind': 'section',
          'type': 'BetaNotes',
          'sectionId': 'NTS',
        },
      ],
    },
    'BetaNotes': {
      'name': 'BetaNotes',
      'sectionId': 'NTS',
      'annotations': [
        {
          'name': 'CodeSpecKind',
          'arguments': {
            'kinds': ['CodeSpecPart.text'],
          },
        },
      ],
      'fields': [
        {'name': 'note', 'kind': 'content', 'sectionId': 'NTE'},
      ],
    },
  },
};

/// [_codeSpecsTwoRootModelJson] with a third root, `Proj`, marked
/// `@CodeSpecsProjection` and re-referencing `BetaNotes` the way
/// `D13CodeSpecsProjection` re-references the blueprint's sections.
Map<String, dynamic> _codeSpecsProjectionModelJson() {
  final m = _codeSpecsTwoRootModelJson();
  (m['roots'] as List).add({
    'type': 'Proj',
    'title': 'Proj',
    'sectionId': 'PRJ',
  });
  (m['classes'] as Map)['Proj'] = {
    'name': 'Proj',
    'sectionId': 'PRJ',
    'annotations': [
      {
        'name': 'Document',
        'arguments': {'title': 'Proj'},
      },
      {'name': 'CodeSpecsProjection'},
    ],
    'fields': [
      {
        'name': 'notes',
        'kind': 'section',
        'type': 'BetaNotes',
        'sectionId': 'NTS',
      },
    ],
  };
  return m;
}

/// Cursor semantics that a result *table* cannot express: partial consumption
/// via `take`, `count` reporting only what remains, and the edit-stability rule
/// — a candidate whose list item was removed after the cursor was built is
/// skipped rather than resolved against a stale path.
///
/// A script rather than a table because each step depends on the cursor
/// position the previous step left behind.
List<Map<String, dynamic>> _cursorScript(SpecModel model) {
  final doc = _buildDocument();
  final engine = SpecQueryEngine(model: model, document: doc);
  final steps = <Map<String, dynamic>>[];

  // A query with several hits, consumed in pieces.
  const q = {'sectionIdPrefix': 'REF'};
  final cursor = engine.query(const SpecQuery(sectionIdPrefix: 'REF'));
  steps.add({'op': 'open', 'query': q});
  steps.add({'op': 'count', 'expect': cursor.count});
  steps.add({
    'op': 'take',
    'n': 1,
    'expect': cursor.take(1).map((m) => m.path).toList(),
  });
  steps.add({
    'op': 'count',
    'expect': cursor.count, // one fewer: count is "remaining", not "total"
  });
  steps.add({'op': 'next', 'expect': cursor.next()?.path});
  steps.add({'op': 'next', 'expect': cursor.next()?.path});
  steps.add({
    'op': 'toList',
    'expect': cursor.toList().map((m) => m.path).toList(),
  });

  // Edit stability: build a cursor over the item list, then delete an item
  // before draining it. The stale candidate must be skipped silently.
  final live = engine.query(const SpecQuery(pathGlob: 'DEMO/items-*'));
  steps.add({
    'op': 'open',
    'query': {'pathGlob': 'DEMO/items-*'},
  });
  steps.add({'op': 'removeListItem', 'itemPath': 'DEMO/items-1'});
  doc.removeListItem('DEMO/items-1');
  steps.add({
    'op': 'toList',
    'expect': live.toList().map((m) => m.path).toList(),
  });

  return steps;
}

/// The `spec_node_creation` gate (`checkAddNode`) and the creator built on it.
///
/// Every [SpecCreationCode] constant is exercised by a rejection case, and the
/// accepting cases pin what a successful add produces — the child path and, for
/// a pattern-bearing list, the generated section id.
List<Map<String, dynamic>> _nodeCreationCases(SpecModel model) {
  final cases = <Map<String, dynamic>>[];

  /// A `checkAddNode` probe against a freshly built document, so cases are
  /// order-independent and can be replayed in any sequence.
  void check(
    String name,
    String parentPath,
    String childSegment, {
    String? itemId,
    SpecDocument? against,
  }) {
    final doc = against ?? _buildDocument();
    final err = checkAddNode(
      model,
      doc,
      parentPath,
      childSegment,
      itemId: itemId,
    );
    cases.add({
      'name': name,
      'parentPath': parentPath,
      'childSegment': childSegment,
      if (itemId != null) 'itemId': itemId,
      'accepted': err == null,
      // The `code`, not the message: the code is the contract, the message is
      // prose. Pinning prose across nine languages makes rewording a
      // nine-package change and guarantees nothing the code does not already.
      if (err != null) 'code': err.code.name,
    });
  }

  // -- accepted --
  check('add an item to an unpatterned list', 'DEMO', 'items');
  check(
    'add an item to a patterned list with an explicit id',
    'DEMO',
    'REF-LST',
    itemId: 'REF-9',
  );
  check('add a card to the card list', 'DEMO', 'CARD-LST', itemId: 'CARD-NEW');
  check('add a nested list item', 'DEMO/META', 'tags');

  // -- notAContainer --
  check('a content leaf accepts no child', 'DEMO/TTL', 'anything');
  check('a form section accepts no child', 'DEMO/DET', 'owner');

  // -- unknownChild --
  check('a segment naming no field of the parent class', 'DEMO', 'nope');
  check(
    'a field of a different class is still unknown here',
    'DEMO/META',
    'items',
  );

  // -- patternMismatch --
  check(
    'an id not matching the list pattern',
    'DEMO',
    'REF-LST',
    itemId: 'XXX-1',
  );
  check(
    'an id matching a different list pattern',
    'DEMO',
    'CARD-LST',
    itemId: 'REF-1',
  );

  // -- duplicateSectionId --
  check(
    'an id already taken by a sibling item',
    'DEMO',
    'REF-LST',
    itemId: 'REF-SPEC',
  );
  check(
    'an id already taken in the card list',
    'DEMO',
    'CARD-LST',
    itemId: 'CARD-ALPHA',
  );

  // -- cardinalityExceeded --
  check('a second instance of a single-valued complex field', 'DEMO', 'META');
  check('a second instance of a single-valued form field', 'DEMO', 'DET');

  return cases;
}

/// The creator's own script: `SpecNodeCreator.add` applied in sequence, so each
/// step sees the document the previous one produced. Pins the generated paths
/// and ids, which the stateless [_nodeCreationCases] probes cannot.
List<Map<String, dynamic>> _nodeCreationScript(SpecModel model) {
  final doc = _buildDocument();
  final creator = SpecNodeCreator(model, doc);
  final steps = <Map<String, dynamic>>[];

  void add(
    String parentPath,
    String childSegment, {
    String? itemId,
    int month = 3,
    int day = 4,
  }) {
    final path = creator.add(
      parentPath,
      childSegment,
      itemId: itemId,
      date: DateTime(2026, month, day),
    );
    steps.add({
      'op': 'add',
      'parentPath': parentPath,
      'childSegment': childSegment,
      if (itemId != null) 'itemId': itemId,
      'month': month,
      'day': day,
      'expectPath': path,
      'expectId': doc.itemSectionId(path),
    });
  }

  void rejects(String parentPath, String childSegment, {String? itemId}) {
    // Computed, not asserted: if `add` stops throwing, the generator fails
    // under UPDATE_CORPUS rather than writing a vacuous case.
    try {
      creator.add(
        parentPath,
        childSegment,
        itemId: itemId,
        date: DateTime(2026, 3, 4),
      );
      throw StateError('add($parentPath, $childSegment) should have thrown');
    } on SpecCreationError catch (e) {
      steps.add({
        'op': 'addThrows',
        'parentPath': parentPath,
        'childSegment': childSegment,
        if (itemId != null) 'itemId': itemId,
        // `add` throws the gate's own typed error, so the script pins the code
        // as well as the refusal — a port that rejects for the wrong reason
        // fails here rather than passing on the strength of any throw at all.
        'expectCode': e.code.name,
      });
    }
  }

  add('DEMO', 'items');
  add('DEMO', 'REF-LST');
  add('DEMO', 'CARD-LST', itemId: 'CARD-BETA');
  add('DEMO/META', 'tags');
  rejects('DEMO/TTL', 'anything');
  rejects('DEMO', 'nope');
  rejects('DEMO', 'REF-LST', itemId: 'XXX-1');
  rejects('DEMO', 'CARD-LST', itemId: 'CARD-ALPHA');
  steps.add({'op': 'finalState', 'expect': doc.toJson()});

  return steps;
}

/// Runs one `markdown_apply_cases.json` case and returns what it observed, in
/// the shape of the case's `expect`.
Map<String, dynamic> _runMarkdownApplyCase(
  SpecModel model,
  Map<String, dynamic> c, [
  String? schema,
]) {
  final markdown = c['markdown'] as String;
  if (c['op'] == 'fromMarkdown') {
    final imported = SpecDocument.fromMarkdown(markdown, model);
    return {
      'refused': false,
      'rejectionCount': imported.rejections.length,
      'document': imported.document.toJson(),
    };
  }
  final document = SpecDocument()..loadJson(c['base'] as Map<String, dynamic>);
  final parsed = SpecDocumentMarkdown(model, document).parse(markdown);
  var refused = false;
  try {
    document.applyMarkdownResult(
      parsed,
      allowRejections: c['allowRejections'] as bool,
    );
  } on StateError {
    refused = true;
  }
  return {
    'refused': refused,
    'rejectionCount': parsed.rejections.length,
    'document': document.toJson(),
    // 04a_rdv4: the validator reports every kept block as `rejectedBlock`
    // (DocSpecs RN-11), with the document path it stands in.
    if (c['readingView'] == true)
      'rejectedBlocks': [
        for (final v in validateSpecDocument(
          model,
          document,
          DocSpecsSchema.fromYamlText(schema!),
          rootType: 'Demo',
        ))
          if (v.rule == DocSpecsViolationRule.rejectedBlock)
            {'line': v.line, 'path': v.path},
      ],
  };
}

/// The `markdown_apply_cases.json` table: expected results computed live, so
/// `UPDATE_CORPUS` keeps them honest. [golden] is `expected.tomspecs.md`, the
/// `Field:`-line layout, and [tablesGolden] `expected.tables.md`.
Map<String, dynamic> _markdownApplyCases(
  SpecModel model,
  String golden,
  String tablesGolden,
) {
  // A base document holding stale values under the covered root `DEMO` (a
  // value the import does not carry, a headline, a codeSpec, units, a list) and
  // values under another root, which the apply must keep.
  final base = {
    'content': {
      'DEMO/TTL': 'stale title',
      'DEMO/stale': 'not in the import',
      'OTHER/kept': 'another root',
    },
    'headlines': {'DEMO/SUM': 'Stale headline', 'OTHER/kept': 'Kept headline'},
    'codeSpecs': {'DEMO/TTL': 'stale.dart', 'OTHER/kept': 'kept.dart'},
    // SOM §11.2: units are overwritten (`TTL`, which the import carries),
    // cleared (`SUM`, which it does not) and kept (another root) like codeSpecs.
    'units': {
      'DEMO/TTL': 'stale_unit',
      'DEMO/SUM': 'stale_unit',
      'OTHER/kept': 'kept_unit',
    },
    'lists': {
      'DEMO/CARD-LST': {
        'seq': 9,
        'items': ['DEMO/CARD-LST-9'],
      },
    },
  };
  final rejecting =
      '$golden\n## <!--[NOPE]--> Not A Section\n\nText with no home.\n';
  // The tables golden with one form-table row naming no field (`unknownField`).
  final tablesRejecting = tablesGolden.replaceFirst(
    '| TomSpecField | Value |\n| --- | --- |\n',
    '| TomSpecField | Value |\n| --- | --- |\n| Colour | red |\n',
  );
  final cases = <Map<String, dynamic>>[
    {
      'name': 'fromMarkdown loads the golden into a fresh document',
      'op': 'fromMarkdown',
      'markdown': golden,
    },
    {
      'name': 'apply overwrites the covered root and keeps every other root',
      'op': 'apply',
      'base': base,
      'markdown': golden,
      'allowRejections': false,
    },
    {
      'name': 'apply refuses a result with rejections and changes nothing',
      'op': 'apply',
      'base': base,
      'markdown': rejecting,
      'allowRejections': false,
    },
    // 04a_rdv4: an import accepting rejections keeps every rejected block
    // as a `rejected` div (DocSpecs RN-11), so this case, which ran before in
    // every runtime, now holds the kept block and waits for the parity port.
    {
      'name':
          'apply with allowRejections lands every accepted block and keeps '
          'an unknown section as a rejected div in its parent',
      'readingView': true,
      'op': 'apply',
      'base': base,
      'markdown': rejecting,
      'allowRejections': true,
    },
    // 04a_rdv1: the table layout of the same golden lands the same document,
    // and a table row naming no field is a rejection like any other.
    {
      'name':
          'fromMarkdown loads the tables golden into the document the '
          'fields golden lands',
      'readingView': true,
      'op': 'fromMarkdown',
      'markdown': tablesGolden,
    },
    {
      'name': 'apply refuses a tables result with an unknownField rejection',
      'readingView': true,
      'op': 'apply',
      'base': base,
      'markdown': tablesRejecting,
      'allowRejections': false,
    },
    {
      'name':
          'apply with allowRejections lands a tables result and keeps the '
          'row naming no field as a rejected div',
      'readingView': true,
      'op': 'apply',
      'base': base,
      'markdown': tablesRejecting,
      'allowRejections': true,
    },
    // 04a_rdv4: one case per kind of rejected block, each kept as a
    // `rejected` div in the text of the section it stood in (else its
    // parent), at its place, with the attributes a resolution needs.
    for (final (name, markdown) in _keptRejectionMarkdowns(tablesGolden))
      {
        'name': 'apply with allowRejections keeps $name',
        'readingView': true,
        'op': 'apply',
        'base': base,
        'markdown': markdown,
        'allowRejections': true,
      },
  ];
  for (final c in cases) {
    c['expect'] = _runMarkdownApplyCase(model, c, _demoDocSpecsSchemaYaml);
  }
  return {'schema': _demoDocSpecsSchemaYaml, 'cases': cases};
}

/// The tables golden with one kind of rejected block each (04a_rdv4), named
/// for the `markdown_apply_cases.json` case keeping it.
List<(String, String)> _keptRejectionMarkdowns(String golden) {
  String sub(String from, String to) {
    if (!golden.contains(from)) {
      throw StateError('the tables golden has no "$from"');
    }
    return golden.replaceFirst(from, to);
  }

  return [
    (
      'a row one edit from a field, naming the field',
      sub('| Owner | Bob |', '| Owner | Bob |\n| Ownr | Carol |'),
    ),
    (
      'a row giving a field twice, naming the field and the kept form',
      sub('| Estimate | 8 |', '| Estimate | 8 |\n| Owner | Carol |'),
    ),
    (
      'a paragraph giving a field twice whole',
      sub(
        '- backup: alice@example.com\n',
        '- backup: alice@example.com\nContact: carol@example.com\n'
            '- second line\n',
      ),
    ),
    (
      'a table without its delimiter row',
      sub(
        '| TomSpecField | Value |\n| --- | --- |\n| Owner | Bob |',
        '| TomSpecField | Value |\n| Owner | Bob |',
      ),
    ),
    (
      'a records div whose column names no field in the parent',
      sub('| Id | Title | Note |', '| Id | Title | Nte |'),
    ),
    (
      'a records row with too few cells in the parent',
      sub(
        '| <a id="CARD-2"></a>CARD-2 | | second card |',
        '| <a id="CARD-2"></a>CARD-2 | second card |',
      ),
    ),
    (
      'an unclosed records fence escaped in the parent',
      sub('| second card |\n\n:::\n', '| second card |\n\n'),
    ),
    (
      'a section-table row one edit from a list with its continuation',
      sub(
        '| <a id="DLV-1/DLR-1"></a>DLR-LST / DLR-1 | Area | CE-NV |\n'
            '| | Mapping | dart-tom |\n\n### <!--[DLV-2]',
        '| <a id="DLV-1/DLR-1"></a>DLR-LS / DLR-1 | Area | CE-NV |\n'
            '| | Mapping | dart-tom |\n\n### <!--[DLV-2]',
      ),
    ),
    (
      'text before the root heading at the root\'s start',
      'Stray text.\n\n$golden',
    ),
    (
      'a child heading under a value leaf in its parent',
      sub(
        'high\n\n## <!--[CNT]-->',
        'high\n\n### <!--[X]--> Child\n\nchild text\n\n## <!--[CNT]-->',
      ),
    ),
    (
      'nested unknown sections in order',
      '$golden\n## <!--[NOPE]--> A\n\nA text\n\n### <!--[NOPE2]--> B\n\n'
          'B text\n',
    ),
  ];
}

/// The values the SOM §12.5 plain-scalar case writes (`yaml_review_cases.json`):
/// each arm of [isPlainYamlScalar], with values from the Tom UAM Blueprint
/// that a lenient reader once let through as plain.
const _plainScalarProbes = <String>[
  'plain words',
  'Confirming would exceed the quota: the confirmation is refused.',
  '`userName` → username',
  'retry #2 later',
  'ends with a colon:',
  'a:b and a#b stay plain',
  '- a dash and a space',
  '-',
  '-x',
  '-5',
  '[list]',
  '{map}',
  'a, b',
  '?question',
  ':colon',
  '#hash',
  '&anchor',
  '*alias',
  '!tag',
  '|pipe',
  '>fold',
  "'single",
  '"double',
  '%percent',
  '@at',
  '---',
  '...more',
  'null',
  '~',
  'True',
  'TRUE',
  'true',
  'false',
  'yes',
  '1:30',
  '15',
  '-15',
  '-0',
  '007',
  '0x1F',
  '0o17',
  '1e3',
  '.inf',
  '.nan',
  '1.5',
  '1.0',
  '1.10',
  '-0.0',
  '0.000001',
  '0.0000001',
  '123456789012345',
  '1234567890123456',
  '12345678901234.5',
  '123456789012345.6',
  '→ arrows and é',
];

/// The typed reading of a review value in the corpus's tagged form
/// (`yaml_review_cases.json`, op `typedReview`): a map as `[key, value]` pairs
/// sorted by key, a list in order, an int as its decimal text, a float as the
/// review writer prints it (`formatYamlFloat`), a string as itself.
Object _typedReview(Object? v) {
  if (v == null) return {'type': 'null'};
  if (v is bool) return {'type': 'bool', 'value': v};
  if (v is int) return {'type': 'int', 'value': '$v'};
  if (v is double) {
    return {'type': 'float', 'value': SpecDocumentYaml.reviewScalar(v)};
  }
  if (v is String) return {'type': 'string', 'value': v};
  if (v is List) return {'type': 'list', 'value': v.map(_typedReview).toList()};
  final m = v as Map;
  final keys = m.keys.cast<String>().toList()..sort();
  return {
    'type': 'map',
    'value': [
      for (final k in keys) [k, _typedReview(m[k])],
    ],
  };
}

/// Runs one `yaml_review_cases.json` case and returns what it observed.
Object? _runYamlReviewCase(
  SpecModel model,
  SomMetaTree tree,
  Map<String, dynamic> c,
) {
  final contents = SpecDocumentYaml.decode(c['yaml'] as String, tree);
  if (c['op'] == 'typedReview') {
    return _typedReview(contents.review);
  }
  if (c['op'] == 'roundTrip') {
    return SpecDocumentYaml.encode(
      document: contents.document,
      tree: tree,
      modelVersion: contents.modelVersion,
      review: contents.review,
    );
  }
  // op == 'stale': remove the named list items, then ask which review entries
  // no longer resolve.
  for (final item in (c['removeItems'] as List<dynamic>).cast<String>()) {
    contents.document.removeListItem(item);
  }
  return SpecDocumentYaml.staleReviewPaths(
    model,
    contents.document,
    contents.review ?? const {},
  );
}

/// The `yaml_review_cases.json` table, expected results computed live.
/// [golden] is `expected.tomspecs.yaml`, which carries no review pass.
Map<String, dynamic> _yamlReviewCases(
  SpecModel model,
  SomMetaTree tree,
  String golden,
) {
  // A review pass written by the runtime's own writer, so that the round trip
  // is byte-identical by construction: a scope token (plain), flags (plain
  // booleans), a one-word and a multi-line comment, and entries under a list
  // item, the document root and a path the model does not have.
  final review = <String, Object?>{
    'DEMO/TTL': {
      'scope': 'keep',
      'reviewed': true,
      'comment': 'Looks right; keep it as written.',
    },
    'DEMO/items-2/STS': {'scope': 'trim', 'stop_here': true},
    'DEMO/items-1/label': {'comment': 'First line.\nSecond line.'},
    'DEMO/notes': {'comment': 'ok'},
    'DEMO/NOPE': {'scope': 'keep'},
  };
  final withReview = StringBuffer(golden);
  SpecDocumentYaml.writeReviewPass(withReview, review);
  final withEmpty = StringBuffer(golden);
  SpecDocumentYaml.writeReviewPass(withEmpty, const {});
  // SOM §12.5 plain scalars: the `tags` list of the golden written with the
  // probe values as block scalars; every runtime must write each one back by
  // the one rule (`isPlainYamlScalar`), plain or as a block, byte for byte.
  String withTags(List<String> values, {bool plain = false}) {
    final lines = golden.split('\n');
    final at = lines.indexWhere((l) => l.trim() == 'tags:');
    final indent = lines[at].length - lines[at].trimLeft().length;
    var end = at + 1;
    while (end < lines.length &&
        (lines[end].length - lines[end].trimLeft().length) > indent) {
      end++;
    }
    final pad = ' ' * (indent + 2);
    return [
      ...lines.sublist(0, at + 1),
      for (var i = 0; i < values.length; i++)
        if (plain)
          '${pad}tags-${i + 1}: ${values[i]}'
        else ...[
          '${pad}tags-${i + 1}: |2-',
          '$pad  ${values[i]}',
        ],
      ...lines.sublist(end),
    ].join('\n');
  }

  // The `DET` form's fields in an order unlike the model's: the encoder writes
  // the model's order whatever the file held (SOM §12.3).
  String withShuffledForm() {
    final lines = golden.split('\n');
    final at = lines.indexWhere((l) => l.trim() == 'DET details:');
    final indent = lines[at].length - lines[at].trimLeft().length + 2;
    var end = at + 1;
    while (end < lines.length &&
        (lines[end].trim().isEmpty ||
            (lines[end].length - lines[end].trimLeft().length) >= indent)) {
      end++;
    }
    // Split the body into entries (a key line at [indent] and its block).
    final entries = <List<String>>[];
    for (final l in lines.sublist(at + 1, end)) {
      final i = l.length - l.trimLeft().length;
      if (i == indent && l.trim().isNotEmpty) {
        entries.add([l]);
      } else {
        entries.last.add(l);
      }
    }
    return [
      ...lines.sublist(0, at + 1),
      for (final e in entries.reversed) ...e,
      ...lines.sublist(end),
    ].join('\n');
  }

  final cases = <Map<String, dynamic>>[
    {
      'name':
          'plain scalars follow the YAML 1.2 rule (SOM §12.5): indicators, '
          '": ", " #", core-schema forms and their canonical prints',
      'op': 'roundTrip',
      'yaml': withTags(_plainScalarProbes),
    },
    {
      // A hand-written file may hold YAML 1.1 words plain; every reader takes
      // them as the strings they are under YAML 1.2 (SOM §12.5), so the writer
      // gives them back as blocks — never as booleans or numbers.
      'name':
          'plain YAML 1.1 words in a file are read as YAML 1.2 strings '
          '(no, on, yes, Off, 1:30)',
      'op': 'roundTrip',
      'yaml': withTags(const ['no', 'on', 'yes', 'Off', '1:30'], plain: true),
    },
    {
      'name':
          'form fields come back in the model order, whatever the file held',
      'op': 'roundTrip',
      'yaml': withShuffledForm(),
    },
    {
      'name': 'a reviewed document round-trips byte for byte',
      'op': 'roundTrip',
      'yaml': withReview.toString(),
    },
    {
      'name': 'an empty review pass round-trips as review: {}',
      'op': 'roundTrip',
      'yaml': withEmpty.toString(),
    },
    {
      // The root key is a file's only record of which document root it is,
      // so an empty document keeps it (SOM §12.3 rule 4).
      'name': 'an empty document round-trips with its root key',
      'op': 'roundTrip',
      'yaml': () {
        final at = golden.indexOf('\ndocument:\n') + 1;
        final rootLine = golden.substring(at).split('\n')[1];
        return '${golden.substring(0, at)}document:\n$rootLine {}\n';
      }(),
    },
    {
      'name':
          'a document with no review pass round-trips byte for byte, '
          'without gaining one',
      'op': 'roundTrip',
      'yaml': golden,
    },
    {
      // Written in canonical form, so the round trip is byte-identical: the
      // SOM §12.5 review-scalar edges every port must type and print alike.
      'name':
          'review scalars keep their YAML 1.2 type: whole floats, exponents, '
          '64-bit integer bounds, non-finite floats and strings that read '
          'like scalars',
      'op': 'roundTrip',
      'yaml':
          '$golden'
          'review:\n'
          '  "DEMO/TTL":\n'
          '    big: 1.2345678901234568e+29\n'
          '    exp_large: 1e+300\n'
          '    exp_small: 1.5e-300\n'
          '    huge_whole: 100000000000000000000.0\n'
          '    inf: .inf\n'
          '    int_max: 9223372036854775807\n'
          '    int_min: -9223372036854775808\n'
          '    nan: .nan\n'
          '    neg_inf: -.inf\n'
          '    neg_zero: -0.0\n'
          '    one_tenth: 0.1\n'
          '    small: 0.000001\n'
          '    smaller: 1e-7\n'
          '    str_null: |2-\n'
          '      null\n'
          '    str_num: |2-\n'
          '      3.0\n'
          '    str_true: |2-\n'
          '      true\n'
          '    threshold: 1e+21\n'
          '    whole: 3.0\n',
    },
    {
      'name':
          'review scalars in a non-canonical spelling are written in '
          'canonical form: an integer beyond 64 bits becomes a float',
      'op': 'roundTrip',
      'yaml':
          '$golden'
          'review:\n'
          '  "DEMO/TTL":\n'
          '    big_int: 123456789012345678901234567890\n'
          '    caps: TRUE\n'
          '    hex: 0x1F\n'
          '    octal: 0o17\n'
          '    padded: 2.50\n'
          '    sci: 1e3\n'
          '    tilde: ~\n',
    },
    {
      'name': 'stale entries: an unknown path and a removed list item',
      'op': 'stale',
      'yaml': withReview.toString(),
      'removeItems': ['DEMO/items-2'],
    },
    {
      // A hand-written review value may be a JSON flow map or carry no value
      // at all; the YAML 1.2 core schema reads them as a map and as null, and
      // the writer prints both in its own canonical form.
      'name':
          'a review value written as a JSON flow map is read as a map, and an '
          'empty value as null (the YAML 1.2 core schema); both are written '
          'back in canonical form',
      'op': 'roundTrip',
      'yaml':
          '$golden'
          'review:\n'
          '  "DEMO/TTL":\n'
          '    empty:\n'
          '    flow_map: {"a": 1, "b": [true, null]}\n'
          '    flow_seq: [1, "x"]\n'
          '    nested:\n'
          '      k: v\n',
    },
    {
      // What a host reads from the review pass: every runtime types the
      // plain scalars by the YAML 1.2 core schema, and reports the reading in
      // the same tagged form (`_typedReview`).
      'name':
          'review values are read typed by the YAML 1.2 core schema (SOM §12.5): bool, int (decimal, 0x, 0o, 64-bit bounds), float (whole, fraction, exponent, beyond 64 bits, non-finite), null (~, null, empty) and string (plain, quoted, block); flow collections read as their values. The expect is the typed reading in a tagged form: a map as [key, value] pairs sorted by key, an int as its decimal text, a float as formatYamlFloat writes it',
      'op': 'typedReview',
      'yaml':
          '$golden'
          'review:\n'
          '  "DEMO/TTL":\n'
          '    a_true: true\n'
          '    b_false: False\n'
          '    c_int: 3\n'
          '    d_neg: -7\n'
          '    e_max: 9223372036854775807\n'
          '    f_min: -9223372036854775808\n'
          '    g_beyond: 123456789012345678901234567890\n'
          '    h_hex: 0x1F\n'
          '    i_octal: 0o17\n'
          '    j_whole: 3.0\n'
          '    k_frac: 2.50\n'
          '    l_exp: 1e3\n'
          '    m_tiny: 1e-7\n'
          '    n_inf: .inf\n'
          '    o_neg_inf: -.Inf\n'
          '    p_nan: .nan\n'
          '    q_tilde: ~\n'
          '    r_null: null\n'
          '    s_empty:\n'
          '    t_token: keep\n'
          '    u_words: two words\n'
          '    v_block_true: |2-\n'
          '      true\n'
          '    w_block_num: |2-\n'
          '      3.0\n'
          '    x_quoted: "3"\n'
          '    y_flow_map: {"a": 1, "b": [true, null, 2.5]}\n'
          '    z_flow_seq: [1, "x"]\n'
          '  "DEMO/items-1/label":\n'
          '    nested:\n'
          '      k: v\n'
          '      n: 1\n',
    },
  ];
  for (final c in cases) {
    c['expect'] = _runYamlReviewCase(model, tree, c);
  }
  return {'cases': cases};
}

/// Runs one `docspecs_replace_cases.json` case: `{error: true}` when the
/// replace is refused, else `{error: false, text: <result>}`.
Map<String, dynamic> _runDocSpecsReplaceCase(Map<String, dynamic> c) {
  try {
    final text = DocSpecsDocument.replaceSectionBody(
      c['markdown'] as String,
      c['sectionId'] as String,
      c['body'] as String,
    );
    return {'error': false, 'text': text};
  } on ArgumentError {
    return {'error': true};
  }
}

/// The `docspecs_replace_cases.json` table, expected results computed live.
Map<String, dynamic> _docSpecsReplaceCases() {
  const doc =
      '<!-- docspec: demo/1.0 -->\n'
      '# <!--[ROOT]--> Root\n'
      '\n'
      'Root intro.\n'
      '\n'
      '## <!--[A]--> Section A\n'
      '\n'
      'Old A text.\n'
      '\n'
      '```text\n'
      '# not a heading, inside a fence\n'
      '```\n'
      '\n'
      '### <!--[A-1]--> Child\n'
      '\n'
      'Child text.\n'
      '\n'
      '## <!--[B]--> Section B\n'
      '\n'
      'Old B.\n';
  const duplicated = '$doc\n## <!--[B]--> Section B again\n\nAgain.\n';
  final cases = <Map<String, dynamic>>[
    {
      'name': 'a section with a subsection: only its own body changes',
      'markdown': doc,
      'sectionId': 'A',
      'body': 'New A text.',
    },
    {
      'name': 'the last section, at the end of the file',
      'markdown': doc,
      'sectionId': 'B',
      'body': '\n\nNew B, first line.\nSecond line.\n\n',
    },
    {
      'name': 'a body with a fenced heading-like line',
      'markdown': doc,
      'sectionId': 'A-1',
      'body':
          'Before.\n\n```markdown\n## <!--[X]--> fenced, not a heading\n'
          '```\n\nAfter.',
    },
    {
      'name': 'an empty body leaves one blank line',
      'markdown': doc,
      'sectionId': 'ROOT',
      'body': '',
    },
    {
      'name': 'an unknown id is refused',
      'markdown': doc,
      'sectionId': 'NOPE',
      'body': 'x',
    },
    {
      'name': 'a duplicated id is refused',
      'markdown': duplicated,
      'sectionId': 'B',
      'body': 'x',
    },
    {
      'name': 'a body with a heading outside a fence is refused',
      'markdown': doc,
      'sectionId': 'B',
      'body': 'Text.\n\n## <!--[C]--> Smuggled',
    },
    {
      'name': 'a body that leaves a fence open is refused',
      'markdown': doc,
      'sectionId': 'B',
      'body': '```dart\nvoid main() {}',
    },
  ];
  for (final c in cases) {
    c['expect'] = _runDocSpecsReplaceCase(c);
  }
  return {'cases': cases};
}

/// The extract-file and gate-record tier: reading back what a Phase-4 run
/// wrote. Built from the extract table's own YAML, so the round trip is pinned
/// against exactly what the extractor emits.
///
/// File sets are lists of `[name, text]` pairs, not objects: source order is
/// part of the contract (it is the in-scope order without a gate record, and
/// it decides which file an error names), and a JSON object's key order does
/// not survive every language's decoder.
Map<String, dynamic> _codeSpecsRecordCases(Map<String, dynamic> extractTable) {
  final yamls = <String, String>{
    for (final x in (extractTable['extracts'] as List).cast<Map>())
      '${x['area']}.extract.yaml': x['yaml'] as String,
  };
  final fm = yamls['CE-FM.extract.yaml']!;
  final fmCount = CodeSpecsExtract.fromYaml(fm).entries.length;

  String gate(String verdicts) =>
      'gate:\n  formatVersion: 1\n  verdicts:\n$verdicts';
  const scoped =
      '    - area: CE-FM\n      verdict: sufficient\n'
      '    - area: CE-TX\n      verdict: sufficient\n'
      '    - area: CE-DB\n      verdict: sufficient\n'
      '    - area: CE-ST\n      verdict: sufficient\n'
      '    - area: CE-NV\n      verdict: insufficient\n'
      '      resolution: descoped\n'
      '      note: "navigation is out of scope for release 1"\n'
      '    - area: CE-ER\n      verdict: not applicable\n';
  final allFiles = [
    for (final e in yamls.entries) [e.key, e.value],
  ];

  Map<String, dynamic> scope(String name, List<List<String>> files) {
    Map<String, dynamic> expect;
    try {
      expect = _scopeSummary(
        CodeSpecsExtractSet.fromFiles({for (final f in files) f[0]: f[1]}),
      );
    } on CodeSpecsRecordError catch (e) {
      expect = {'error': e.message};
    }
    return {'name': name, 'files': files, 'expect': expect};
  }

  final gateRecords = <Map<String, dynamic>>[
    {'name': 'the codespecs_prompt.md §6.3 example', 'yaml': gate(scoped)},
    {
      'name': 'a note with escapes',
      'yaml': gate(
        '    - area: CE-DB\n      verdict: sufficient\n'
        '      note: "tables \\"orders\\" and line items\\n— see §5.13"\n', // codespecs_mapping.md
      ),
    },
    {
      'name': 'no verdicts yet',
      'yaml': 'gate:\n  formatVersion: 1\n  verdicts: []\n',
    },
    // `codespecs_prompt.md` §6.3: one gap line per missing input, so two
    // sections missing the same field are two gaps (and two L0 todos).
    {
      'name': 'an insufficient area with gap lines',
      'yaml': gate(
        '    - area: CE-DB\n      verdict: insufficient\n'
        '      gaps:\n'
        '        - sectionId: "NTFTY-ORDER"\n'
        '          required: "the entity\'s table name"\n'
        '          carrier: "DAENT-ORDER.tableName"\n'
        '        - sectionId: "NTFTY-SHIP"\n'
        '          required: "the entity\'s table name"\n'
        '          carrier: "DAENT-SHIP.tableName"\n'
        '      note: "two entities name no table"\n',
      ),
    },
  ];
  for (final g in gateRecords) {
    g['expect'] = _gateSummary(
      CodeSpecsGateRecord.fromYaml(g['yaml'] as String),
    );
  }

  final writeVerdicts = [
    {'area': 'CE-FM', 'verdict': 'sufficient'},
    {
      'area': 'CE-NV',
      'verdict': 'insufficient',
      'resolution': 'descoped',
      'note': 'decided in L0 "csopen3"',
    },
  ];
  final gapVerdicts = [
    {
      'area': 'CE-TX',
      'verdict': 'insufficient',
      'gaps': [
        {
          'sectionId': 'MSGKE-ORDER',
          'required': 'the message "text" in the default locale',
          'carrier': 'MSGKE-ORDER.text',
        },
      ],
    },
  ];
  final then = {'area': 'CE-FM', 'verdict': 'not applicable'};
  final written = CodeSpecsGateRecord([
    for (final v in writeVerdicts) _gateEntry(v),
  ]);

  return {
    'extractReads': [
      for (final e in yamls.entries)
        {
          'source': e.key,
          'yaml': e.value,
          'expect': _extractSummary(
            CodeSpecsExtract.fromYaml(e.value, source: e.key),
          ),
        },
    ],
    // A hand-written extract carrying only what the reader requires: every
    // absent key reads as empty, and the file is not expected to round-trip.
    'extractMinimal': {
      'source': 'CE-DB.extract.yaml',
      'yaml':
          'extract:\n  formatVersion: 3\n  area:\n    code: "CE-DB"\n'
          '  entries:\n    - sectionId: "IMO-014"\n'
          '      value: "A person or organisation."\n',
      'expect': _extractSummary(
        CodeSpecsExtract.fromYaml(
          'extract:\n  formatVersion: 3\n  area:\n    code: "CE-DB"\n'
          '  entries:\n    - sectionId: "IMO-014"\n'
          '      value: "A person or organisation."\n',
        ),
      ),
    },
    'extractErrors': [
      {
        'name': 'a later format version',
        'source': 'CE-FM.extract.yaml',
        'yaml': fm.replaceFirst('formatVersion: 3', 'formatVersion: 4'),
        'messageContains': 'declares extract format 4',
      },
      {
        'name': 'a truncated extract',
        'source': 'CE-FM.extract.yaml',
        'yaml': fm.replaceFirst(
          'entryCount: $fmCount',
          'entryCount: ${fmCount + 1}',
        ),
        'messageContains': 'declares entryCount ${fmCount + 1}',
      },
      {
        'name': 'not an extract',
        'source': 'notes.extract.yaml',
        'yaml': 'gate:\n  formatVersion: 1\n',
        'messageContains': 'has no top-level `extract:` mapping',
      },
    ],
    'gateRecords': gateRecords,
    'gateWrites': [
      {
        'name': 'two verdicts, then one replaced',
        'verdicts': writeVerdicts,
        'yaml': written.toYaml(),
        'then': then,
        'thenYaml': written.withVerdict(_gateEntry(then)).toYaml(),
      },
      {
        'name': 'an empty record',
        'verdicts': <Object>[],
        'yaml': CodeSpecsGateRecord(const []).toYaml(),
      },
      {
        'name': 'an insufficient area with a gap line',
        'verdicts': gapVerdicts,
        'yaml': CodeSpecsGateRecord([
          for (final v in gapVerdicts) _gateEntry(v),
        ]).toYaml(),
      },
    ],
    'gateErrors': [
      {
        'name': 'an unknown verdict',
        'yaml': gate('    - area: CE-FM\n      verdict: maybe\n'),
        'messageContains': 'the verdict `maybe`',
      },
      {
        'name': 'a resolution on a sufficient area',
        'yaml': gate(
          '    - area: CE-FM\n      verdict: sufficient\n'
          '      resolution: descoped\n',
        ),
        'messageContains': 'a `resolution:` on verdict `sufficient`',
      },
      {
        'name': 'a resolution other than descoped',
        'yaml': gate(
          '    - area: CE-FM\n      verdict: insufficient\n'
          '      resolution: completed\n',
        ),
        'messageContains': 'the resolution `completed`',
      },
      {
        'name': 'two verdicts for one area',
        'yaml': gate(
          '    - area: CE-FM\n      verdict: sufficient\n'
          '    - area: CE-FM\n      verdict: insufficient\n',
        ),
        'messageContains': 'two verdicts for CE-FM',
      },
      {
        'name': 'an area that is not a CE code',
        'yaml': gate('    - area: forms\n      verdict: sufficient\n'),
        'messageContains': 'which is not a CE-* code',
      },
      {
        'name': 'an unknown key',
        'yaml': gate(
          '    - area: CE-FM\n      verdict: sufficient\n'
          '      reviewer: me\n',
        ),
        'messageContains': 'unknown key `reviewer`',
      },
      {
        'name': 'gap lines on a sufficient area',
        'yaml': gate(
          '    - area: CE-FM\n      verdict: sufficient\n'
          '      gaps:\n        - sectionId: "A"\n'
          '          required: "x"\n          carrier: "A.b"\n',
        ),
        'messageContains': 'gap lines on verdict `sufficient`',
      },
      {
        'name': 'an unknown key in a gap',
        'yaml': gate(
          '    - area: CE-FM\n      verdict: insufficient\n'
          '      gaps:\n        - sectionId: "A"\n'
          '          required: "x"\n          carrier: "A.b"\n'
          '          severity: high\n',
        ),
        'messageContains': 'unknown key `severity` in a gap',
      },
      {
        'name': 'a gap without its carrier',
        'yaml': gate(
          '    - area: CE-FM\n      verdict: insufficient\n'
          '      gaps:\n        - sectionId: "A"\n'
          '          required: "x"\n',
        ),
        'messageContains': 'with no `carrier`',
      },
      {
        'name': 'a carrier that names no field',
        'yaml': gate(
          '    - area: CE-FM\n      verdict: insufficient\n'
          '      gaps:\n        - sectionId: "A"\n'
          '          required: "x"\n          carrier: "A"\n',
        ),
        'messageContains': 'the carrier `A`',
      },
      {
        'name': 'a later format version',
        'yaml': 'gate:\n  formatVersion: 2\n  verdicts: []\n',
        'messageContains': 'declares gate record format 2',
      },
      {
        'name': 'an area the catalogue does not have',
        'yaml': gate('    - area: CE-XX\n      verdict: sufficient\n'),
        'againstCatalog': true,
        'messageContains': 'CE-XX, which is not an active area',
      },
    ],
    'scopeCases': [
      scope('no gate record: every extract is in scope', allFiles),
      scope('a total record scopes to the sufficient areas', [
        ...allFiles,
        [kCodeSpecsGateRecordFile, gate(scoped)],
      ]),
      scope('an area with no extract file is still excluded visibly', [
        ...allFiles,
        [
          kCodeSpecsGateRecordFile,
          gate('$scoped    - area: CE-JB\n      verdict: not applicable\n'),
        ],
      ]),
      scope('a record silent about an extract fails', [
        ...allFiles,
        [
          kCodeSpecsGateRecordFile,
          gate(
            scoped.replaceFirst(
              '    - area: CE-ER\n      verdict: not applicable\n',
              '',
            ),
          ),
        ],
      ]),
      scope('not applicable with routed entries fails', [
        ...allFiles,
        [
          kCodeSpecsGateRecordFile,
          gate(
            scoped.replaceFirst(
              '    - area: CE-FM\n      verdict: sufficient\n',
              '    - area: CE-FM\n      verdict: not applicable\n',
            ),
          ),
        ],
      ]),
      scope('insufficient without a descope fails', [
        ...allFiles,
        [
          kCodeSpecsGateRecordFile,
          gate(scoped.replaceFirst('      resolution: descoped\n', '')),
        ],
      ]),
      scope('two gate records fail', [
        ['a/$kCodeSpecsGateRecordFile', gate(scoped)],
        ['b/$kCodeSpecsGateRecordFile', gate(scoped)],
      ]),
      scope('two extracts for one area fail', [
        ['CE-FM.extract.yaml', fm],
        ['copy/CE-FM.extract.yaml', fm],
      ]),
    ],
  };
}

CodeSpecsGateEntry _gateEntry(Map v) => CodeSpecsGateEntry(
  area: v['area'] as String,
  verdict: CodeSpecsGateVerdict.parse(v['verdict'] as String)!,
  resolution: v['resolution'] as String?,
  note: v['note'] as String?,
  gaps: [
    for (final g in (v['gaps'] as List? ?? const []).cast<Map>())
      CodeSpecsGateGap(
        sectionId: g['sectionId'] as String,
        required: g['required'] as String,
        carrier: g['carrier'] as String,
      ),
  ],
);

Map<String, dynamic> _extractSummary(CodeSpecsExtract x) => {
  'area': x.area.code,
  'canonicalId': x.area.canonicalId,
  'part': x.area.part,
  'documentRoot': x.documentRoot,
  'projects': x.projects,
  'citableParts': x.citableParts,
  'entryCount': x.entries.length,
  'sectionIds': [for (final e in x.entries) e.sectionId],
  'values': [for (final e in x.entries) e.value],
  'classNames': [for (final e in x.entries) e.className],
  'headlines': [for (final e in x.entries) e.headline],
};

Map<String, dynamic> _gateSummary(CodeSpecsGateRecord g) => {
  'verdicts': [
    for (final v in g.verdicts)
      {
        'area': v.area,
        'verdict': v.verdict.word,
        'resolution': v.resolution,
        'note': v.note,
        // Only when present, so a gap-less entry's summary is unchanged.
        if (v.gaps.isNotEmpty)
          'gaps': [
            for (final g in v.gaps)
              {
                'sectionId': g.sectionId,
                'required': g.required,
                'carrier': g.carrier,
              },
          ],
      },
  ],
};

Map<String, dynamic> _scopeSummary(CodeSpecsExtractSet set) => {
  'inScope': [for (final x in set.extracts) x.area.code],
  'sources': set.sources,
  'hasGate': set.gate != null,
  'excluded': [
    for (final e in set.excluded)
      {
        'area': e.area,
        'verdict': e.verdict.word,
        'descoped': e.descoped,
        'entryCount': e.entryCount,
        'source': e.source,
      },
  ],
};

/// The fixture's gate tables (`codespecs_prompt.md` §4.4/§4.5), over the
/// fixture's own classes. Every rule shape is exercised once on the passing
/// document: a plain source, an `Applies when` row that holds for one
/// instance and not the other, a `Resolves to` row that resolves across two
/// extracts, a row whose area's extract is empty (and is therefore not held),
/// and carriers on a form field and on a plain member.
Map<String, dynamic> _fixtureGateTables({
  List<Map<String, dynamic>>? extraCarriers,
}) => {
  'requiredArguments': [
    {
      'area': 'CE-FM',
      'marker': '@CsForm',
      'argument': 'owner',
      'className': 'Demo',
      'member': 'details',
      'formField': 'owner',
    },
    {
      'area': 'CE-FM',
      'marker': '@CsElement',
      'argument': 'kind',
      'className': 'Item',
      'member': 'label',
      'formField': null,
      'when': {
        'className': 'Item',
        'member': 'status',
        'formField': null,
        'equals': 'open',
      },
    },
    {
      'area': 'CE-FM',
      'marker': '@CsColumn',
      'argument': 'domainEnum',
      'className': 'Demo',
      'member': 'details',
      'formField': 'priority',
      'resolvesTo': {
        'className': 'Demo',
        'member': 'priority',
        'formField': null,
      },
    },
    {
      'area': 'CE-DB',
      'marker': '@CsTable',
      'argument': 'table',
      'className': 'Demo',
      'member': 'details',
      'formField': 'reviewer',
    },
  ],
  'carriers': [
    {
      'className': 'Demo',
      'member': 'details',
      'formField': 'owner',
      'introducedBy': 'fixture',
    },
    {
      'className': 'Item',
      'member': 'status',
      'formField': null,
      'introducedBy': 'fixture',
    },
    ...?extraCarriers,
  ],
};

/// A DocSpecs schema the fixture document satisfies: A1 has to be able to
/// pass for the gate to pass.
/// Section types in descending prefix length, as generated schemas order
/// them: resolution takes the first type whose prefix matches.
const String _gateSchemaYaml = '''
section-types:
  card_lst:
    prefix: CARD_LST
    subsection-types:
      card:
        min-count: 0
        max-count: infinite
  ctrl_sum:
    prefix: CTRL_SUM
  note_bdy:
    prefix: NOTE_BDY
  ref_lst:
    prefix: REF_LST
    subsection-types:
      ref:
        min-count: 0
        max-count: infinite
  item:
    prefix: items_
    subsection-types:
      sts:
        min-count: 0
        max-count: infinite
  items:
    prefix: items
    subsection-types:
      item:
        min-count: 0
        max-count: infinite
  card:
    prefix: CARD_
  tag:
    prefix: tags_
  ref:
    prefix: REF_
  meta:
    prefix: META
    subsection-types:
      ownr:
        min-count: 0
        max-count: infinite
      tags:
        min-count: 0
        max-count: infinite
  ownr:
    prefix: OWNR
  tags:
    prefix: tags
    subsection-types:
      tag:
        min-count: 0
        max-count: infinite
  ctrl:
    prefix: CTRL
    subsection-types:
      ctrl_sum:
        min-count: 0
        max-count: infinite
  note:
    prefix: NOTE
    subsection-types:
      note_bdy:
        min-count: 0
        max-count: infinite
  ttl:
    prefix: TTL
  sum:
    prefix: SUM
  pri:
    prefix: PRI
  cnt:
    prefix: CNT
  det:
    prefix: DET
  sts:
    prefix: STS
document:
  sections:
    ttl:
      section-type: ttl
      optional: true
    sum:
      section-type: sum
      optional: true
    pri:
      section-type: pri
      optional: true
    cnt:
      section-type: cnt
      optional: true
    det:
      section-type: det
      optional: true
    items:
      section-type: items
      optional: true
    ref_lst:
      section-type: ref_lst
      optional: true
    card_lst:
      section-type: card_lst
      optional: true
    meta:
      section-type: meta
      optional: true
    ctrl:
      section-type: ctrl
      optional: true
    note:
      section-type: note
      optional: true
''';

Map<String, dynamic> _codeSpecsGateCases(
  Map<String, dynamic> meta,
  Map<String, dynamic> state,
  Map<String, dynamic> extractTable,
) {
  Map<String, dynamic> edited(void Function(Map<String, dynamic>) edit) {
    final copy = jsonDecode(jsonEncode(state)) as Map<String, dynamic>;
    edit(copy);
    return copy;
  }

  Map<String, dynamic> forms(Map<String, dynamic> s) =>
      (s['forms'] as Map).cast<String, dynamic>();
  Map<String, dynamic> content(Map<String, dynamic> s) =>
      (s['content'] as Map).cast<String, dynamic>();
  final routeError = ((extractTable['errorCases'] as List).first as Map)
      .cast<String, dynamic>();

  final cases = <Map<String, dynamic>>[
    {'name': 'every check passes', 'state': state},
    {'name': 'A1 is not run without a schema', 'state': state, 'schema': null},
    {
      'name': 'A3 finds an unrouted section, so A4 cannot run',
      'model': routeError['model'],
      'state': routeError['state'],
      'schema': null,
    },
    {
      'name': 'A4: a required source cleared',
      'state': edited((s) => (forms(s)['DEMO/DET'] as Map).remove('owner')),
    },
    {
      'name': 'A4: an Applies-when row that now holds',
      'state': edited((s) {
        content(s)['DEMO/items-2/STS'] = 'open';
        content(s).remove('DEMO/items-2/label');
      }),
    },
    {
      'name': 'A4: a value that resolves to nothing',
      'state': edited((s) => (forms(s)['DEMO/DET'] as Map)['priority'] = 'low'),
    },
    {
      'name': 'A5: a carrier the model does not offer',
      'state': state,
      'gate': _fixtureGateTables(
        extraCarriers: [
          {
            'className': 'Item',
            'member': 'reviewer',
            'formField': null,
            'introducedBy': 'fixture',
          },
        ],
      ),
    },
    {
      'name': 'a catalogue without gate tables runs neither A4 nor A5',
      'state': state,
      'gate': null,
    },
  ];

  final table = <String, dynamic>{
    'catalog': extractTable['catalog'],
    'gate': _fixtureGateTables(),
    'schema': _gateSchemaYaml,
    'cases': cases,
  };
  for (final c in cases) {
    c['expect'] = _runGateCase(table, c, meta);
  }
  return table;
}

/// One gate case. A case key that is present overrides the table default —
/// `schema: null` means no schema, `gate: null` a catalogue without tables.
Map<String, dynamic> _runGateCase(
  Map<String, dynamic> table,
  Map<String, dynamic> c,
  Map<String, dynamic> meta,
) {
  final catalogJson = Map<String, dynamic>.of(
    (table['catalog'] as Map).cast<String, dynamic>(),
  );
  final gate = c.containsKey('gate') ? c['gate'] : table['gate'];
  if (gate != null) catalogJson['gate'] = gate;
  final schemaYaml = c.containsKey('schema') ? c['schema'] : table['schema'];
  final model = SpecModel.fromJson(
    ((c['model'] ?? meta) as Map).cast<String, dynamic>(),
  );
  final doc = SpecDocument()
    ..loadJson((c['state'] as Map).cast<String, dynamic>());
  final report = CodeSpecsGate(
    model: model,
    document: doc,
    catalog: CodeSpecsAreaCatalog.fromJson(catalogJson),
    schema: schemaYaml == null
        ? null
        : DocSpecsSchema.fromYamlText(schemaYaml as String),
  ).run();
  return {
    'passed': report.passed,
    'results': [
      for (final r in report.results)
        {
          'check': r.check.label,
          'ran': r.ran,
          'notRunReason': r.notRunReason,
          'findings': [
            for (final f in r.findings)
              {'code': f.code, 'location': f.location, 'message': f.message},
          ],
        },
    ],
  };
}

/// Assembling one document from fragments (`spec_document_assembly.dart`).
///
/// The fragments are cut from the shared state, so the first case pins the
/// property that matters: a document split into parts and assembled again is
/// the document. The rest pin the refusing rule per store, and that two
/// fragments may fill different fields of one form.
Map<String, dynamic> _assemblyCases(Map<String, dynamic> state) {
  Map<String, dynamic> copy() =>
      jsonDecode(jsonEncode(state)) as Map<String, dynamic>;

  /// The part of [state] whose paths start with one of [prefixes] (or does
  /// not, when [invert]), store by store; form fields follow their form.
  Map<String, dynamic> cut(List<String> prefixes, {bool invert = false}) {
    bool keep(String path) =>
        prefixes.any(
          (p) => path == p || path.startsWith('$p/') || path.startsWith('$p-'),
        ) !=
        invert;
    final out = <String, dynamic>{};
    for (final MapEntry(key: store, value: entries) in copy().entries) {
      final kept = {
        for (final MapEntry(key: path, value: v)
            in (entries as Map).cast<String, dynamic>().entries)
          if (keep(path)) path: v,
      };
      if (kept.isNotEmpty) out[store] = kept;
    }
    return out;
  }

  final first = ['DEMO/items', 'DEMO/CARD-LST', 'DEMO/notes'];
  final fragmentA = cut(first);
  final fragmentB = cut(first, invert: true);

  Map<String, dynamic> formOnly(String path, List<String> fields) => {
    'forms': {
      path: {
        for (final f in fields) f: ((state['forms'] as Map)[path] as Map)[f],
      },
    },
  };

  final cases = <Map<String, dynamic>>[
    {
      'name': 'a document split in two assembles back into itself',
      'fragments': [
        ['A', fragmentA],
        ['B', fragmentB],
      ],
    },
    {
      'name': 'two fragments may fill different fields of one form',
      'fragments': [
        [
          'owner',
          formOnly('DEMO/DET', ['owner', 'priority']),
        ],
        [
          'contact',
          formOnly('DEMO/DET', ['contact']),
        ],
      ],
    },
    {
      'name': 'a content path two fragments write is refused',
      'fragments': [
        ['A', fragmentA],
        ['B', fragmentB],
        [
          'C',
          {
            'content': {'DEMO/TTL': 'Another title'},
          },
        ],
      ],
    },
    {
      'name': 'a form field two fragments write is refused, naming the field',
      'fragments': [
        [
          'first',
          formOnly('DEMO/DET', ['owner']),
        ],
        [
          'second',
          formOnly('DEMO/DET', ['owner', 'contact']),
        ],
        [
          'third',
          formOnly('DEMO/DET', ['owner']),
        ],
      ],
    },
    {
      'name': 'a list two fragments both hold is refused',
      'fragments': [
        ['A', fragmentA],
        [
          'B',
          {'lists': (fragmentA['lists'] as Map)},
        ],
      ],
    },
  ];
  for (final c in cases) {
    c['expect'] = _runAssemblyCase(c);
  }
  return {'whole': state, 'cases': cases};
}

Map<String, dynamic> _runAssemblyCase(Map<String, dynamic> c) {
  final fragments = <String, SpecDocument>{
    for (final f in (c['fragments'] as List).cast<List>())
      f[0] as String: SpecDocument()
        ..loadJson((f[1] as Map).cast<String, dynamic>()),
  };
  final result = SpecDocument.assemble(fragments);
  return {
    'ok': result.ok,
    'document': result.document?.toJson(),
    'overlaps': [
      for (final o in result.overlaps)
        {
          'store': o.store,
          'path': o.path,
          'field': o.field,
          'fragments': o.fragments,
          'message': o.message,
        },
    ],
  };
}

/// Moving a list item (`SpecDocument.moveListItem`, vsctsa44). The item's
/// section id is its identity and its path is its position: a move renumbers
/// the affected lists, carries every value under each item, and stores the
/// old positional id of an anonymous item whose position changed. Across
/// lists the element class must match and a stored id must fit the
/// destination's pattern.
Map<String, dynamic> _listMoveCases(
  SpecModel model,
  Map<String, dynamic> state,
) {
  Map<String, dynamic> registry() {
    final s =
        jsonDecode(
              jsonEncode(
                _registryState(
                  entryCode: 'ALPHA',
                  entryId: 'RGE-ALPHA',
                  anyRefs: 'ALPHA',
                ),
              ),
            )
            as Map<String, dynamic>;
    // An archived entry with a stored id, so the destination list is live.
    (s['forms'] as Map)['DEMO/REG/RGA-LST-1/RGE-DET'] = {
      'code': 'OLD',
      'label': 'Old',
    };
    (s['lists'] as Map)['DEMO/REG/RGA-LST'] = {
      'seq': 1,
      'items': ['DEMO/REG/RGA-LST-1'],
      'ids': {'DEMO/REG/RGA-LST-1': 'RGA-OLD'},
    };
    return s;
  }

  final cases = <Map<String, dynamic>>[
    {
      'name': 'an anonymous item moves to the front; values travel, ids hold',
      'state': state,
      'move': {'itemPath': 'DEMO/CARD-LST-2', 'toIndex': 0},
    },
    {
      'name': 'an item with nested values moves within an unpatterned list',
      'state': state,
      'move': {'itemPath': 'DEMO/items-2', 'toIndex': 0},
    },
    {
      'name': 'moving an item to its own position renames nothing',
      'state': state,
      'move': {'itemPath': 'DEMO/CARD-LST-1', 'toIndex': 0},
    },
    {
      'name': 'an anonymous item crosses to a list of the same class',
      'state': registry(),
      'move': {
        'itemPath': 'DEMO/REG/RGE-LST-2',
        'toIndex': 1,
        'toList': 'DEMO/REG/RGA-LST',
      },
    },
    {
      'name':
          'a stored id that does not fit the destination pattern is refused',
      'state': registry(),
      'move': {
        'itemPath': 'DEMO/REG/RGE-LST-1',
        'toIndex': 0,
        'toList': 'DEMO/REG/RGA-LST',
      },
    },
    {
      'name': 'a stored id already used in the destination is refused',
      'state': () {
        final s = registry();
        // The archived entry carries an id that fits the entries' pattern
        // and is already taken there.
        (((s['lists'] as Map)['DEMO/REG/RGA-LST'] as Map)['ids']
                as Map)['DEMO/REG/RGA-LST-1'] =
            'RGE-ALPHA';
        return s;
      }(),
      'move': {
        'itemPath': 'DEMO/REG/RGA-LST-1',
        'toIndex': 0,
        'toList': 'DEMO/REG/RGE-LST',
      },
    },
    {
      'name': 'a list of another element class is refused',
      'state': registry(),
      'move': {
        'itemPath': 'DEMO/REG/RGE-LST-2',
        'toIndex': 0,
        'toList': 'DEMO/REG/RGL-LST',
      },
    },
    {
      'name': 'an index past the end is refused',
      'state': state,
      'move': {'itemPath': 'DEMO/CARD-LST-1', 'toIndex': 2},
    },
    {
      'name': 'a path that is not a list item is refused',
      'state': state,
      'move': {'itemPath': 'DEMO/TTL', 'toIndex': 0},
    },
  ];
  for (final c in cases) {
    c['expect'] = _runListMoveCase(model, c);
  }
  return {
    'cases': cases,
    'reviewCases': [
      {
        'name': 'entries of moved items and below them follow; others stay',
        'review': {
          'DEMO/CARD-LST-1': {'status': 'ok'},
          'DEMO/CARD-LST-2/content': {'status': 'todo'},
          'DEMO/TTL': {'status': 'ok'},
        },
        'renamed': {
          'DEMO/CARD-LST-2': 'DEMO/CARD-LST-1',
          'DEMO/CARD-LST-1': 'DEMO/CARD-LST-2',
        },
        'expect': {
          'DEMO/CARD-LST-2': {'status': 'ok'},
          'DEMO/CARD-LST-1/content': {'status': 'todo'},
          'DEMO/TTL': {'status': 'ok'},
        },
      },
    ],
  };
}

Map<String, dynamic> _runListMoveCase(SpecModel model, Map<String, dynamic> c) {
  final doc = SpecDocument()
    ..loadJson((c['state'] as Map).cast<String, dynamic>());
  final move = (c['move'] as Map).cast<String, dynamic>();
  try {
    final result = doc.moveListItem(
      model,
      move['itemPath'] as String,
      move['toIndex'] as int,
      toList: move['toList'] as String?,
    );
    return {
      'ok': true,
      'path': result.path,
      'renamed': result.renamed,
      'pinnedIds': result.pinnedIds,
      'document': doc.toJson(),
    };
  } on SpecSectionIdCollision {
    return {'ok': false, 'error': 'collision'};
  } on RangeError {
    return {'ok': false, 'error': 'range'};
  } on ArgumentError {
    return {'ok': false, 'error': 'argument'};
  }
}

/// The `docspecs_path_cases.json` table: a small schema written for the
/// fixture's `items` list, and documents whose rendition repeats the `STS`
/// section id once per item. Expected heading maps and findings are computed
/// live; the committed file is what every runtime replays.
/// A DocSpecs schema for the corpus `Demo` document: two of its sections,
/// shared by the path cases and the kept-rejection cases (whose findings the
/// notation tier reports for every section, in the schema or not).
const _demoDocSpecsSchemaYaml = """title-format: "# <!--[DEMO]--> Demo Document"
section-types:
  ttl:
    prefix: TTL
  item:
    prefix: items_
    subsection-types:
      sts:
        max-count: 1
  items:
    prefix: items
    subsection-types:
      item:
        min-count: 1
        max-count: infinite
  sts:
    prefix: STS
    max-text-length: 4
document:
  sections:
    ttl:
      section-type: ttl
      optional: true
    items:
      section-type: items
      optional: true
""";

Map<String, dynamic> _docSpecsPathCases(SpecModel model) {
  const schemaYaml = _demoDocSpecsSchemaYaml;
  final schema = DocSpecsSchema.fromYamlText(schemaYaml);
  Map<String, dynamic> caseFor(String name, Map<String, Object?> state) {
    final d = SpecDocument()..loadJson(state);
    final rendition = d.toMarkdownWithMap(model, rootType: 'Demo');
    return {
      'name': name,
      'rootType': 'Demo',
      'state': state,
      'headingPaths': {
        for (final e in rendition.headingPaths.entries) '${e.key}': e.value,
      },
      'violations': [
        for (final v in validateSpecDocument(
          model,
          d,
          schema,
          rootType: 'Demo',
        ))
          {
            'rule': v.rule.name,
            'line': v.line,
            'sectionId': v.sectionId,
            'path': v.path,
          },
      ],
    };
  }

  Map<String, Object?> state(String second) => {
    'content': {
      'DEMO/TTL': 'Hello',
      'DEMO/items-1/STS': 'open',
      'DEMO/items-2/STS': second,
    },
    'lists': {
      'DEMO/items': {
        'seq': 2,
        'items': ['DEMO/items-1', 'DEMO/items-2'],
      },
    },
  };

  return {
    'schema': schemaYaml,
    'cases': [
      caseFor(
        'a finding in the second of two STS sections names the second item',
        state('blocked'),
      ),
      caseFor('a clean rendition still maps every heading', state('done')),
    ],
  };
}

// ---------------------------------------------------------------------------
// annotation_cases.json — review annotations (SOM §11.9.6).
// ---------------------------------------------------------------------------

/// A document holding every annotation kind in every place it may stand.
Map<String, Object?> _annotationState() => {
  'content': {
    'DEMO/SUM':
        'Sessions expire after {~~ 30 ~> 15 ~~} minutes of inactivity'
        '{++ on kiosks ++}.\n'
        'A {-- very --} long line, {== this ==}{>> unclear <<} and '
        '{>> a note <<} too, but `{++ code ++}` is literal.\n\n'
        '> ⬆️ **C-3** (Alexis): Too long for kiosks.\n\n'
        '> ⬆ (Bea): No variation selector,\n> and a second line.\n\n'
        '> ⬆️ bare comment\n\n'
        '> **❓ BQ-90 — C-3 kiosk timeout:** kiosk devices only?\n'
        '> - (a) kiosk only\n> - (b) every device\n>\n'
        '> *Recommendation:* (a).\n'
        '> *Working assumption until answered:* (a).\n>\n'
        '> **Answer:**\n\n'
        '> **❓ BQ-95 — ★ Audit retention:** no answer line yet\n\n'
        '> An ordinary quote.\n\n'
        '```\n> ⬆️ not a comment\n{++ not a mark ++}\n```\n\n'
        'Last paragraph.',
    'DEMO/DET':
        '> **❓ Open questions on these fields**\n>\n'
        '> **❓ BQ-83 — Owner:** who owns it?\n>\n'
        '> **Answer:**\n>\n'
        '> **❓ BQ-84 — Estimate:** how long?\n>\n'
        '> **Answer:** two days\n\n'
        '> ⬆️ **C-7** (Alexis): Check the contact too.',
    'DEMO/MIX/tail': 'Tail text.',
  },
  'forms': {
    'DEMO/DET': {
      'owner': 'Bob {== here ==}{>> really? <<}',
      'contact': 'bob@example.com',
    },
  },
};

/// The cases: each a starting state and a script of operations; the expected
/// result of every operation and the final state are computed by this
/// reference runtime.
Map<String, dynamic> _annotationCases(SpecModel model, SomMetaTree tree) {
  // Change times (SOM §11.9.10): comment headers with author and time, time
  // alone, author alone, a date that is no time; marks whose tokens hold a
  // time with and without authors and votes.
  final changeTimes = <String, Object?>{
    'content': {
      'DEMO/SUM':
          'Sessions expire after 30 minutes{++ on kiosks ++}.\n\n'
          '> ⬆️ **C-1** (Alexis, 2026-11-01T09:30+01:00): First comment.\n\n'
          '> ⬆️ **C-2** (2026-11-02T10:00Z): No author, a time.\n\n'
          '> ⬆️ **C-3** (Bea): An author, no time.\n\n'
          '> ⬆️ **C-4** (Alexis, 2026-11-07): A date is no time.\n\n'
          'Marks {-- old --}{@2026-11-03T08:01Z} and '
          '{~~ a ~> b ~~}{@agent +alice 2026-11-03T08:02+01:00} and '
          '{== this ==}{>> unclear <<}{@bob 2026-11-03T08:03+01:00} and '
          '{>> plain <<}.',
    },
  };
  // Question and team-answer times (SOM §11.9.2, §11.9.10): a header with a
  // time and one without, a team answer with a time, one without, a time-only
  // parenthesis read as the team answer beside an individual answer, and a
  // header whose parenthesis holds no time (malformed).
  final questionTimes = <String, Object?>{
    'content': {
      'DEMO/SUM':
          'Sessions expire after 30 minutes.\n\n'
          '> **❓ BQ-1 (2026-11-01T09:30+01:00) — Timeout:** shorter?\n'
          '> - (a) 30\n'
          '> - **(b)** 15\n'
          '>\n'
          '> **Answer (2026-11-02T10:00Z):** (b)\n\n'
          '> **❓ BQ-2 — Kiosks:** also on kiosks?\n'
          '>\n'
          '> **Answer:** yes\n\n'
          '> **❓ BQ-3 (2026-11-03T08:00+01:00) — Owner:** who owns it?\n'
          '>\n'
          '> **Answer (alice, 2026-11-03T09:00+01:00):** Bob\n'
          '>\n'
          '> **Answer (2026-11-03T10:00+01:00):** Bob, decided\n\n'
          '> **❓ BQ-4 (yesterday) — Broken:** a parenthesis without a time\n'
          '>\n'
          '> **Answer:**',
    },
  };
  final base = _annotationState();
  const draft = {
    'id': 'BQ-91',
    'topic': 'C-3 scope',
    'text': 'kiosks only, or\nall shared devices?',
    'options': ['(a) kiosks only', '(b) all shared devices'],
    'recommendation': '(a).',
    'assumption': '(a).',
    'starred': true,
  };
  final cases = <Map<String, dynamic>>[
    {
      'name': 'list, counts and next id',
      'qualifier': 'DEMO',
      'state': base,
      'ops': [
        {'op': 'list'},
        {'op': 'counts'},
        {'op': 'nextId'},
        {'op': 'nextId', 'floor': 9},
      ],
    },
    {
      'name': 'list without a qualifier',
      'state': base,
      'ops': [
        {'op': 'list'},
      ],
    },
    {
      'name': 'assign missing comment ids',
      'state': base,
      'ops': [
        {'op': 'assignIds'},
        {'op': 'assignIds'},
        {'op': 'nextId'},
      ],
    },
    {
      'name': 'assign ids above a floor',
      'state': base,
      'ops': [
        {'op': 'assignIds', 'floor': 9},
      ],
    },
    {
      'name': 'insert comments',
      'state': base,
      'ops': [
        {
          'op': 'insertComment',
          'path': 'DEMO/MIX/tail',
          'afterParagraph': 0,
          'text': 'Say more.\nAnd why.',
          'author': 'Alexis',
        },
        {
          'op': 'insertComment',
          'path': 'DEMO/SUM',
          'afterParagraph': -1,
          'text': 'At the top.',
          'id': 'C-20',
        },
        {
          'op': 'insertComment',
          'path': 'DEMO/SUM',
          'afterParagraph': 0,
          'text': 'After the first paragraph.',
        },
        {
          'op': 'insertComment',
          'path': 'DEMO/DET',
          'field': 'contact',
          'afterParagraph': 0,
          'text': 'In a field value.',
        },
        {
          'op': 'insertComment',
          'path': 'DEMO/MIX/tail',
          'afterParagraph': 9,
          'text': 'No such paragraph.',
        },
        {'op': 'list'},
      ],
    },
    {
      'name': 'insert questions',
      'state': base,
      'ops': [
        {
          'op': 'insertQuestion',
          'path': 'DEMO/MIX/tail',
          'afterParagraph': 0,
          'question': draft,
        },
        {
          'op': 'insertQuestionAfterComment',
          'commentId': 'C-3',
          'question': {
            'id': 'BQ-92',
            'topic': 'C-3 wording',
            'text': 'keep the sentence?',
          },
        },
        {
          'op': 'insertQuestionAfterComment',
          'commentId': 'C-99',
          'question': {'id': 'BQ-93', 'topic': 'x', 'text': 'y'},
        },
        {'op': 'counts'},
      ],
    },
    {
      'name': 'set answers and edit comments',
      'state': base,
      'ops': [
        {'op': 'setAnswer', 'id': 'BQ-90', 'answer': '(a)\nand 5 minutes.'},
        {'op': 'setAnswer', 'id': 'BQ-83', 'answer': 'Bob'},
        {'op': 'setAnswer', 'id': 'BQ-84', 'answer': ''},
        {'op': 'setAnswer', 'id': 'BQ-95', 'answer': '10 years'},
        {'op': 'setAnswer', 'id': 'BQ-404', 'answer': 'x'},
        {'op': 'editComment', 'id': 'C-3', 'text': 'Far too long.\nSplit it.'},
        {'op': 'editComment', 'id': 'C-7', 'text': 'Only the owner.'},
        {'op': 'list'},
      ],
    },
    {
      'name': 'resolve comments and questions',
      'state': base,
      'ops': [
        {'op': 'resolve', 'id': 'C-3'},
        {'op': 'resolve', 'id': 'DEMO C-7'},
        {'op': 'resolve', 'id': 'BQ-83'},
        {'op': 'counts'},
        {'op': 'resolve', 'id': 'BQ-84'},
        {'op': 'resolve', 'id': 'BQ-90'},
        {'op': 'resolve', 'id': 'BQ-95'},
        {'op': 'resolve', 'id': 'C-3'},
        {'op': 'counts'},
      ],
    },
    {
      'name': 'resolve the last question of a combined block',
      'state': base,
      'ops': [
        {'op': 'resolve', 'id': 'BQ-84'},
        {'op': 'list'},
      ],
    },
    {
      'name': 'apply inline marks',
      'state': base,
      'ops': [
        {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 1, 'accept': true},
        {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 0, 'accept': false},
        {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 0, 'accept': true},
        {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 0, 'accept': false},
        {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 1, 'accept': true},
        {
          'op': 'applyMark',
          'path': 'DEMO/DET',
          'field': 'owner',
          'index': 0,
          'accept': true,
        },
        {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 7, 'accept': true},
        {'op': 'counts'},
      ],
    },
    {
      'name': 'strip',
      'state': base,
      'ops': [
        {'op': 'strip'},
        {'op': 'counts'},
      ],
    },
    {
      'name': 'question options, the recommended letter and the answer letter',
      'state': {
        'content': {
          'DEMO/SUM':
              '> **❓ BQ-1 — Bold:** which one?\n'
              '> - (a) the first\n> - **(b)** the second\n>\n'
              '> *Recommendation:* (b) — cheaper.\n>\n'
              '> **Answer:** (b) because it is cheaper\n\n'
              '> **❓ BQ-2 — Says recommended:** which one?\n'
              '> - (a) one\n> - (b) two (recommended)\n>\n'
              '> **Answer:** **(a)**\n\n'
              '> **❓ BQ-3 — Recommendation line:** which one?\n'
              '> - (a) a long option that goes on\n>   over a second line\n'
              '> - (b) short\n> - (c) third\n>\n'
              '> *Recommendation:* (c) — the reason.\n>\n> **Answer:**\n\n'
              '> **❓ BQ-4 — No options:** is it fine?\n>\n'
              '> **Answer:** yes\n\n'
              '> **❓ BQ-5 — No recommendation:** which one?\n'
              '> - (a) one\n> - (b) two\n>\n'
              '> *Recommendation:* keep it simple.\n>\n> **Answer:**',
        },
      },
      'ops': [
        {'op': 'list'},
        {
          'op': 'insertQuestion',
          'path': 'DEMO/SUM',
          'afterParagraph': -1,
          'question': {
            'id': 'BQ-6',
            'topic': 'Written bold',
            'text': 'which one?',
            'options': ['(a) first', '(b) second'],
            'recommended': 'b',
          },
        },
        {'op': 'list'},
      ],
    },
    {
      'name': 'the paragraphs afterParagraph counts',
      'state': {
        'content': {
          'DEMO/SUM':
              'First paragraph,\nover two lines.\n\n'
              '- a list item\n- another item\n\n'
              '```\ncode line\n\nstill code after a blank line\n```\n\n'
              '> ⬆️ **C-1** (Alexis): a comment.\n\n'
              '> **❓ BQ-1 — Topic:** a question?\n>\n> **Answer:**\n\n'
              '> A plain quote.\n\n\nLast paragraph after two blank lines.',
        },
        'forms': {
          'DEMO/DET': {'contact': 'bob@example.com\n\nsecond paragraph'},
        },
      },
      'ops': [
        {'op': 'paragraphs', 'path': 'DEMO/SUM'},
        {'op': 'paragraphs', 'path': 'DEMO/DET', 'field': 'contact'},
        {'op': 'paragraphs', 'path': 'DEMO/MIX/tail'},
        {
          'op': 'insertComment',
          'path': 'DEMO/SUM',
          'afterParagraph': 2,
          'text': 'After the code block.',
        },
        {'op': 'paragraphs', 'path': 'DEMO/SUM'},
      ],
    },
    {
      'name': 'round trip through YAML and Markdown',
      'state': base,
      'ops': [
        {'op': 'roundTrip'},
      ],
    },
    {
      'name': 'change times: read from headers and tokens',
      'state': changeTimes,
      'ops': [
        {'op': 'list'},
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'change times: written and edited',
      'state': changeTimes,
      'ops': [
        {
          'op': 'insertComment',
          'path': 'DEMO/SUM',
          'afterParagraph': 0,
          'text': 'At a given time, seconds cut.',
          'author': 'alexis',
          'at': '2026-11-08T09:15:42.381+01:00',
        },
        {
          'op': 'insertComment',
          'path': 'DEMO/SUM',
          'afterParagraph': -1,
          'text': 'At the clock, no author.',
        },
        {
          'op': 'editComment',
          'id': 'C-1',
          'text': 'Edited: the author stays, the time moves.',
          'at': '2026-11-08T10:00Z',
        },
        {
          'op': 'editComment',
          'id': 'C-3',
          'text': 'Edited: an author without a time gets one.',
        },
        {
          'op': 'commentChange',
          'id': 'M-1',
          'text': 'why add it?',
          'author': 'bea',
          'at': '2026-11-08T11:00-05:00',
        },
        {
          'op': 'editMarkComment',
          'id': 'M-5',
          'text': 'still unclear',
          'at': '2026-11-08T12:00+01:00',
        },
        {'op': 'list'},
        {'op': 'listMarks'},
        {
          'op': 'insertComment',
          'path': 'DEMO/SUM',
          'afterParagraph': 0,
          'text': 'refused',
          'at': 'yesterday',
        },
        {
          'op': 'editComment',
          'id': 'C-1',
          'text': 'refused',
          'at': '2026-11-08T10:00',
        },
      ],
    },
    {
      'name': 'question times: read from headers and team answers',
      'state': questionTimes,
      'ops': [
        {'op': 'list'},
        {'op': 'counts'},
      ],
    },
    {
      'name': 'question times: written and refused',
      'state': questionTimes,
      'ops': [
        {
          'op': 'insertQuestion',
          'path': 'DEMO/SUM',
          'afterParagraph': 0,
          'question': {
            'id': 'BQ-5',
            'topic': 'At a given time',
            'text': 'seconds cut?',
            'options': ['(a) yes', '(b) no'],
            'recommended': 'a',
          },
          'at': '2026-11-08T09:15:42+01:00',
        },
        {
          'op': 'insertQuestion',
          'path': 'DEMO/SUM',
          'afterParagraph': -1,
          'question': {'id': 'BQ-6', 'topic': 'At the clock', 'text': 'now?'},
        },
        {
          'op': 'setAnswer',
          'id': 'BQ-2',
          'answer': 'yes, and on terminals',
          'at': '2026-11-08T10:00Z',
        },
        {'op': 'setAnswer', 'id': 'BQ-3', 'answer': 'Bea'},
        {'op': 'setAnswer', 'id': 'BQ-1', 'answer': ''},
        {
          'op': 'setAnswer',
          'id': 'BQ-3',
          'answer': 'Bea',
          'author': 'bob',
          'at': '2026-11-08T11:00+01:00',
        },
        {'op': 'list'},
        {
          'op': 'insertQuestion',
          'path': 'DEMO/SUM',
          'afterParagraph': 0,
          'question': {'id': 'BQ-7', 'topic': 'x', 'text': 'y'},
          'at': 'yesterday',
        },
        {
          'op': 'setAnswer',
          'id': 'BQ-6',
          'answer': 'refused',
          'at': '2026-11-08T10:00',
        },
      ],
    },
    {
      'name': 'change times: setMarked keeps the token of an unchanged mark',
      'state': {
        'content': {
          'DEMO/SUM':
              'Sessions expire after {~~ 30 ~> 15 ~~}'
              '{@alice 2026-11-01T09:30+01:00} minutes.\n'
              'This line stays exactly as it is.\n'
              'Kiosks {++ log out ++}{@bob 2026-11-01T09:31+01:00} at night.',
          'DEMO/DET': 'Plain text to mark later.',
        },
      },
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/SUM',
          'text':
              'Sessions expire after 15 minutes.\n'
              'This line stays exactly as it is.\n'
              'Kiosks shut down at night.',
          'author': 'carol',
          'at': '2026-11-08T08:00+01:00',
        },
        {'op': 'listMarks', 'path': 'DEMO/SUM'},
        {
          'op': 'markAgainst',
          'path': 'DEMO/DET',
          'earlier': 'Plain text to keep.',
        },
        {'op': 'listMarks', 'path': 'DEMO/DET'},
        {
          'op': 'setMarked',
          'path': 'DEMO/DET',
          'text': 'refused',
          'author': 'Carol',
        },
      ],
    },
    {
      'name': 'change times: kept by decisions, removed with their annotation',
      'state': {
        'content': {
          'DEMO/SUM':
              'after {~~ 30 ~> 15 ~~}{@alice 2026-11-01T09:30+01:00}'
              '{>> [~~ 30 ~> 15 ~~] why shorter? <<}'
              '{@bob 2026-11-02T10:00+01:00} minutes{++ on kiosks ++}'
              '{@2026-11-03T11:00Z}.',
        },
      },
      'ops': [
        {
          'op': 'decideMarks',
          'revision': '@current',
          'decisions': {'M-1': 'accept'},
        },
        {'op': 'listMarks'},
        {'op': 'acceptAll'},
        {'op': 'listMarks'},
        {'op': 'removeAll'},
        {'op': 'listMarks'},
      ],
    },
  ];
  for (final c in cases) {
    c['expect'] = _runAnnotationCase(model, tree, c);
  }
  return {'cases': cases};
}

/// Runs one `review_merge_cases.json` case: the merged document (its state,
/// or the Markdown text) and the report; a refused merge answers
/// `{error: true}`.
Map<String, Object?> _runReviewMergeCase(
  Map<String, SpecModel> models,
  Map<String, dynamic> c,
) {
  final o = c['options'] as Map<String, dynamic>;
  final options = SpecReviewMergeOptions(
    team: [
      for (final m in (o['team'] as List).cast<Map<String, dynamic>>())
        SpecReviewMember.fromJson(m),
    ],
    date: o['date'] as String,
    author: o['author'] as String,
    questionPrefix: o['questionPrefix'] as String? ?? 'RQ',
    model: c['model'] == null ? null : models[c['model'] as String],
  );
  SpecReviewedCopy<D> copy<D>(Map<String, dynamic> x, D document) =>
      SpecReviewedCopy(
        memberId: x['memberId'] as String,
        displayName: x['displayName'] as String? ?? '',
        role: x['role'] as String? ?? '',
        document: document,
      );
  SpecDocument load(Object? state) =>
      SpecDocument()..loadJson(jsonDecode(jsonEncode(state)) as Map);
  final copies = (c['copies'] as List).cast<Map<String, dynamic>>();
  try {
    if (c['format'] == 'markdown') {
      final r = mergeReviews(c['base'] as String, [
        for (final x in copies) copy(x, x['document'] as String),
      ], options);
      return {'merged': r.merged, 'report': r.report.toJson()};
    }
    final r = mergeReviews(load(c['base']), [
      for (final x in copies) copy(x, load(x['document'])),
    ], options);
    return {'merged': r.merged.toJson(), 'report': r.report.toJson()};
  } on SpecReviewMergeError {
    return {'error': true};
  }
}

/// Runs one annotation case: `{results: [one per op], state: final state}`.
/// An operation that fails answers `{error: true}` and changes nothing.
/// [team] renders the results in the team form `team_annotation_cases.json`
/// pins (SOM §11.9.8).
/// The change time every annotation write records in the conformance cases
/// (SOM §11.9.10) unless a case names its own `now`.
const _corpusNow = '2026-11-07T14:05+01:00';

Map<String, Object?> _runAnnotationCase(
  SpecModel model,
  SomMetaTree tree,
  Map<String, dynamic> c, {
  bool team = false,
}) {
  final doc = SpecDocument()
    ..loadJson(jsonDecode(jsonEncode(c['state'])) as Map<String, dynamic>);
  final results = _applyAnnotationOps(
    model,
    tree,
    doc,
    (c['ops'] as List).cast<Map<String, dynamic>>(),
    // A fixed clock, so a write's change time (SOM §11.9.10) is the same in
    // every runtime: the case's `now`, else the corpus default.
    now: c['now'] as String? ?? _corpusNow,
    qualifier: c['qualifier'] as String?,
    team: team,
  );
  return {'results': results, 'state': doc.toJson()};
}

/// Runs the annotation [ops] in order on [doc]: one result per op, an op that
/// fails answering `{error: true}` and changing nothing.
List<Object?> _applyAnnotationOps(
  SpecModel model,
  SomMetaTree tree,
  SpecDocument doc,
  List<Map<String, dynamic>> ops, {
  required String now,
  String? qualifier,
  bool team = false,
}) {
  final api = SpecReviewAnnotations(
    doc,
    qualifier: qualifier,
    clock: () => now,
  );
  final results = <Object?>[];
  for (final op in ops) {
    try {
      results.add(switch (op['op'] as String) {
        'list' => [for (final a in api.list()) a.toJson(team: team)],
        'counts' => api.counts().toJson(team: team),
        'nextId' => api.nextCommentId(floor: op['floor'] as int? ?? 0),
        'assignIds' => api.assignCommentIds(floor: op['floor'] as int? ?? 0),
        'insertComment' => api.insertComment(
          path: op['path'] as String,
          field: op['field'] as String?,
          afterParagraph: op['afterParagraph'] as int,
          text: op['text'] as String,
          author: op['author'] as String?,
          id: op['id'] as String?,
          at: op['at'] as String?,
        ),
        'insertQuestion' => () {
          api.insertQuestion(
            path: op['path'] as String,
            field: op['field'] as String?,
            afterParagraph: op['afterParagraph'] as int,
            question: SpecQuestionDraft.fromJson(
              (op['question'] as Map).cast<String, dynamic>(),
            ),
            at: op['at'] as String?,
          );
          return null;
        }(),
        'insertQuestionAfterComment' => () {
          api.insertQuestionAfterComment(
            op['commentId'] as String,
            SpecQuestionDraft.fromJson(
              (op['question'] as Map).cast<String, dynamic>(),
            ),
            at: op['at'] as String?,
          );
          return null;
        }(),
        'setAnswer' => () {
          api.setAnswer(
            op['id'] as String,
            op['answer'] as String,
            author: op['author'] as String?,
            at: op['at'] as String?,
          );
          return null;
        }(),
        'editComment' => () {
          api.editComment(
            op['id'] as String,
            op['text'] as String,
            at: op['at'] as String?,
          );
          return null;
        }(),
        'resolve' => () {
          api.resolve(op['id'] as String);
          return null;
        }(),
        'applyMark' => () {
          api.applyMark(
            path: op['path'] as String,
            field: op['field'] as String?,
            index: op['index'] as int,
            accept: op['accept'] as bool? ?? true,
          );
          return null;
        }(),
        'strip' => api.stripped().toJson(),
        'revision' => api.revision(),
        'paragraphs' => [
          for (final p in api.paragraphs(
            path: op['path'] as String,
            field: op['field'] as String?,
          ))
            p.toJson(),
        ],
        'listMarks' => [
          for (final m in api.listMarks(path: op['path'] as String?))
            m.toJson(team: team),
        ],
        'decideMarks' =>
          api
              .decideMarks(
                {
                  for (final e in (op['decisions'] as Map).entries)
                    e.key as String: SpecMarkDecision.values.byName(
                      e.value as String,
                    ),
                },
                revision: op['revision'] == '@current'
                    ? api.revision()
                    : op['revision'] as String,
              )
              .toJson(team: team),
        'acceptAll' =>
          api.acceptAllMarks(path: op['path'] as String?).toJson(team: team),
        'rejectAll' =>
          api.rejectAllMarks(path: op['path'] as String?).toJson(team: team),
        'removeAll' => api.removeAllAnnotations().toJson(team: team),
        'commentChange' => api.commentChange(
          op['id'] as String,
          op['text'] as String,
          author: op['author'] as String?,
          revision: op['revision'] == '@current'
              ? api.revision()
              : op['revision'] as String?,
          at: op['at'] as String?,
        ),
        'editMarkComment' => () {
          api.editMarkComment(
            op['id'] as String,
            op['text'] as String,
            revision: op['revision'] == '@current'
                ? api.revision()
                : op['revision'] as String?,
            at: op['at'] as String?,
          );
          return null;
        }(),
        'setMarked' =>
          api
              .setMarked(
                path: op['path'] as String,
                field: op['field'] as String?,
                text: op['text'] as String,
                author: op['author'] as String?,
                at: op['at'] as String?,
              )
              .toJson(),
        'markAgainst' =>
          api
              .markAgainst(
                path: op['path'] as String,
                field: op['field'] as String?,
                earlier: op['earlier'] as String,
                author: op['author'] as String?,
                at: op['at'] as String?,
              )
              .toJson(),
        'roundTrip' => () {
          final yaml = SpecDocumentYaml.encode(
            document: doc,
            tree: tree,
            modelVersion: '1.0',
          );
          final fromYaml = SpecDocumentYaml.decode(yaml, tree).document;
          final md = SpecDocumentMarkdown(
            model,
            doc,
          ).exportRoot(model.roots.first);
          final fromMd = SpecDocument.fromMarkdown(md, model);
          return {
            'yaml': jsonEncode(fromYaml.toJson()) == jsonEncode(doc.toJson()),
            'markdown':
                fromMd.rejections.isEmpty &&
                jsonEncode(fromMd.document.toJson()) ==
                    jsonEncode(doc.toJson()),
          };
        }(),
        // The instance tier's findings as `{path, code}`: a marked typed
        // value is read as its old value (SOM §11.9.3).
        'validate' => [
          for (final e in validateDocument(model, doc))
            {'path': e.path, 'code': e.code.name},
        ],
        // The typed reading of one value, as the typed accessors read it.
        'typedRead' => _typedRead(model, doc, op),
        final other => throw StateError('unknown annotation op $other'),
      });
    } on SpecReviewAnnotationError {
      results.add({'error': true});
    }
  }
  return results;
}

/// The typed reading of the value at `path` / `field`: an enum by its name,
/// `int`, `double`, `num` and `bool` as numbers and booleans, null when the
/// text reads as nothing — with any inline mark rejected (its old value).
Object? _typedRead(SpecModel model, SpecDocument doc, Map<String, dynamic> op) {
  final path = op['path'] as String;
  final field = op['field'] as String?;
  final res = SpecReflection(model).resolve(path);
  final spec = field == null
      ? null
      : res?.field?.formFields.where((f) => f.name == field).firstOrNull;
  final raw = field == null ? doc.content(path) : doc.formField(path, field);
  final type = somScalarBase(spec?.type ?? res?.field?.type);
  final values = spec?.enumValues ?? res?.field?.enumValues ?? const [];
  if (values.isNotEmpty) return somParseEnumName(raw, values);
  return switch (type) {
    'int' => somParseInt(raw),
    'double' => somParseDouble(raw),
    'num' => somParseNum(raw),
    'bool' => somParseBool(raw),
    _ => somTypedReading(raw),
  };
}

// ---------------------------------------------------------------------------
// inline_mark_cases.json — accepting and rejecting inline marks (SOM §11.9.3).
// ---------------------------------------------------------------------------

Map<String, dynamic> _inlineMarkCases(SpecModel model, SomMetaTree tree) {
  final texts = <String, String>{
    'insertion': 'We add {++ new ++} words.',
    'deletion': 'We drop {-- old --} words.',
    'substitution': 'Use {~~ red ~> blue ~~} paint.',
    'substitution to nothing': 'a {~~ b ~> ~~} c',
    'commented highlight': 'The {== key ==}{>> why? <<} point.',
    'highlight alone': 'The {== key ==} point.',
    'comment alone': 'A note{>> check <<} here.',
    'comment between words': 'A {>> check <<} note.',
    'removal between words': 'a {-- b --} c',
    'removal before punctuation': 'end {-- gone --}.',
    'removal in brackets': '(a {-- b --})',
    'removal at the start': '{-- gone --} start',
    'removal around tabs': 'a\t{-- b --}\tc',
    'insertion flush against words': 'flush{++ added ++}word',
    'insertion before punctuation': 'x {++ y ++}.',
    'whole line between lines': 'first\n{-- line --}\nlast',
    'whole line between paragraphs':
        'para one\n\n{-- whole paragraph --}\n\npara two',
    'whole line at the end': 'a\n\n{-- last --}',
    'whole line at the start': '{-- first --}\n\nrest',
    'only a mark': '{-- only --}',
    'mark spanning lines': 'keep {++ two\nlines ++} end',
    'markdown inside a mark': 'a {++ **bold** ++} b',
    'marks in code stay': '`{++ x ++}` and\n```\n{-- y --}\n```\nok {++ z ++}',
    'unclosed mark stays': 'open {++ never',
    'nested marks stay': 'nest {++ a {-- b --} ++} x',
    'substitution without arrow stays': '{~~ no arrow ~~} y',
    'several marks in one line':
        'Use {~~ red ~> blue ~~} paint{++ twice ++}, {-- not --} once.',
    // Edge spaces after punctuation (SOM §11.9.3): a space written inside a
    // change mark, beside the text the decision keeps, is kept.
    'insertion after a full stop': 'sentence.{++ Next sentence.++}',
    'insertion after a comma': 'first,{++ second ++} third',
    'insertion after a semicolon': 'one;{++ two ++}',
    'insertion after a colon': 'note:{++ read this ++}',
    'insertion after a parenthesis': '(see above){++ and below ++}',
    'substitution after a full stop': 'Done.{~~ Later ~> Next ~~} step.',
    'substitution after a comma': 'red,{~~ green ~> blue ~~} and gold',
    'substitution after a semicolon': 'one;{~~ two ~> three ~~}',
    'substitution after a colon': 'note:{~~ old ~> new ~~}',
    'substitution after a parenthesis': '(see above){~~ or ~> and ~~} below',
    'deletion after a full stop': 'sentence.{-- Old sentence.--}',
    'edge space before a word': '{++ First. ++}Second',
    'edge space before a bracket': 'see{++ also ++}(below)',
    'no edge space stays joined': 'config.{~~yaml~>json~~}',
    'no edge space in a number': 'version 1.{++5++}',
    // Comment threads (SOM §11.9.3): a commented highlight with its answers,
    // and the same thread resolved — the highlight gone, its passage quoted
    // with `| resolved` in a plain comment. Accepting or rejecting all marks
    // removes either thread whole.
    'comment thread with an answer':
        'Sessions expire after {== 30 minutes ==}'
        '{>> Per device or per account? <<}{@alice 2026-12-14T10:00+01:00}'
        '{>> Per account. <<}{@bob 2026-12-14T11:00+01:00} of inactivity.',
    'resolved comment thread with answers':
        'Sessions expire after 30 minutes'
        '{>> [== 30 minutes ==| resolved] Per device or per account? <<}'
        '{@alice 2026-12-14T10:00+01:00}'
        '{>> Per account. <<}{@bob 2026-12-14T11:00+01:00}'
        '{>> Agreed. <<}{@carol 2026-12-14T12:00+01:00} of inactivity.',
  };
  final textCases = [
    for (final e in texts.entries)
      {
        'name': e.key,
        'text': e.value,
        'accept': applyInlineMarksText(e.value, accept: true),
        'reject': applyInlineMarksText(e.value, accept: false),
      },
  ];
  // Change comments (SOM §11.9.3), pinned by hand: `accept` / `reject` are
  // accept all / reject all on the text (`decideAllMarksText`), `removed`
  // the text once every annotation is gone (`applyInlineMarksText`).
  final changeCommentTextCases = <Map<String, String>>[
    {
      'name': 'an insertion after a full stop keeps its edge space',
      'text': 'Done.{++ Next step. ++}{>> [++ Next step. ++] why? <<} End',
      'accept':
          'Done. Next step.{>> [++ Next step. ++ | accepted] why? <<} End',
      'reject': 'Done.{>> [++ Next step. ++ | rejected] why? <<} End',
      'removed': 'Done. Next step. End',
    },
    {
      'name': 'insertion with its comment',
      'text': 'Sessions {++ on kiosks ++}{>> [++ on kiosks ++] why? <<} end.',
      'accept':
          'Sessions on kiosks{>> [++ on kiosks ++ | accepted] why? <<} end.',
      'reject': 'Sessions {>> [++ on kiosks ++ | rejected] why? <<} end.',
      'removed': 'Sessions on kiosks end.',
    },
    {
      'name': 'deletion with its comment',
      'text': 'We drop {-- old --}{>> [-- old --] still needed? <<} words.',
      'accept': 'We drop {>> [-- old -- | accepted] still needed? <<} words.',
      'reject':
          'We drop old{>> [-- old -- | rejected] still needed? <<} words.',
      'removed': 'We drop words.',
    },
    {
      'name': 'substitution with its comment',
      'text': 'after {~~ 30 ~> 15 ~~}{>> [~~ 30 ~> 15 ~~] why shorter? <<} min',
      'accept': 'after 15{>> [~~ 30 ~> 15 ~~ | accepted] why shorter? <<} min',
      'reject': 'after 30{>> [~~ 30 ~> 15 ~~ | rejected] why shorter? <<} min',
      'removed': 'after 15 min',
    },
    {
      'name': 'a decided change comment stays',
      'text': 'after 15{>> [~~ 30 ~> 15 ~~ | accepted] why shorter? <<} min',
      'accept': 'after 15{>> [~~ 30 ~> 15 ~~ | accepted] why shorter? <<} min',
      'reject': 'after 15{>> [~~ 30 ~> 15 ~~ | accepted] why shorter? <<} min',
      'removed': 'after 15 min',
    },
    {
      'name': 'a quote not matching the change before it',
      'text': 'after {~~ 30 ~> 10 ~~}{>> [~~ 30 ~> 15 ~~] why shorter? <<} min',
      'accept': 'after 10{>> [~~ 30 ~> 15 ~~] why shorter? <<} min',
      'reject': 'after 30{>> [~~ 30 ~> 15 ~~] why shorter? <<} min',
      'removed': 'after 10 min',
    },
    {
      'name': 'a change comment after a space stands alone',
      'text': 'after {~~ 30 ~> 15 ~~} {>> [~~ 30 ~> 15 ~~] why? <<} min',
      'accept': 'after 15 {>> [~~ 30 ~> 15 ~~] why? <<} min',
      'reject': 'after 30 {>> [~~ 30 ~> 15 ~~] why? <<} min',
      'removed': 'after 15 min',
    },
    {
      'name': 'a malformed quote is a plain comment',
      'text': 'after {~~ 30 ~> 15 ~~}{>> [~~ 30 ~> 15 why? <<} min',
      'accept': 'after 15 min',
      'reject': 'after 30 min',
      'removed': 'after 15 min',
    },
    {
      'name': 'a substitution quote without an arrow is a plain comment',
      'text': 'after {~~ 30 ~> 15 ~~}{>> [~~ 30 15 ~~] why? <<} min',
      'accept': 'after 15 min',
      'reject': 'after 30 min',
      'removed': 'after 15 min',
    },
    {
      'name': 'a bracket that is no quote',
      'text': 'A note{>> [see FR-3] check <<} here.',
      'accept': 'A note here.',
      'reject': 'A note here.',
      'removed': 'A note here.',
    },
    {
      'name': 'attribution on the change and on its comment',
      'text':
          'after {~~ 30 ~> 15 ~~}{@alice}{>> [~~ 30 ~> 15 ~~] why? <<}{@bob} min',
      'accept': 'after 15{>> [~~ 30 ~> 15 ~~ | accepted] why? <<}{@bob} min',
      'reject': 'after 30{>> [~~ 30 ~> 15 ~~ | rejected] why? <<}{@bob} min',
      'removed': 'after 15 min',
    },
    {
      'name': 'a quote written without spaces',
      'text': 'x {~~30~>15~~}{>>[~~30~>15~~]why<<} y',
      'accept': 'x 15{>>[~~30~>15~~ | accepted]why<<} y',
      'reject': 'x 30{>>[~~30~>15~~ | rejected]why<<} y',
      'removed': 'x 15 y',
    },
    {
      'name': 'a quote whose text holds its delimiter',
      'text': 'x {-- a -- b --}{>> [-- a -- b --] ok? <<} y',
      'accept': 'x {>> [-- a -- b -- | accepted] ok? <<} y',
      'reject': 'x a -- b{>> [-- a -- b -- | rejected] ok? <<} y',
      'removed': 'x y',
    },
    {
      'name': 'a change comment standing alone',
      'text': 'A {>> [++ kiosks ++] decided elsewhere <<} note.',
      'accept': 'A {>> [++ kiosks ++] decided elsewhere <<} note.',
      'reject': 'A {>> [++ kiosks ++] decided elsewhere <<} note.',
      'removed': 'A note.',
    },
  ];
  for (final c in changeCommentTextCases) {
    final text = c['text']!;
    final live = {
      'accept': decideAllMarksText(text, accept: true),
      'reject': decideAllMarksText(text, accept: false),
      'removed': applyInlineMarksText(text, accept: true),
    };
    for (final e in live.entries) {
      if (e.value != c[e.key]) {
        throw StateError(
          'change comment "${c['name']}": ${e.key} is ${jsonEncode(e.value)}, '
          'pinned ${jsonEncode(c[e.key])}',
        );
      }
    }
  }
  final changeComments = <String, Object?>{
    'content': {
      'DEMO/SUM':
          'Sessions expire after {~~ 30 ~> 15 ~~}{>> [~~ 30 ~> 15 ~~] why '
          'shorter? <<}{@bob} minutes{++ on kiosks ++}.\n'
          'A {-- very --} long line, {>> [-- gone --| accepted] decided '
          'before <<} and {>> plain <<} and {== this ==}{>> unclear <<}.',
    },
    'forms': {
      'DEMO/DET': {
        'owner': 'Bob {++ Smith ++}{>> [++ Smith ++] full name? <<}',
        'contact': 'bob@example.com',
      },
    },
  };
  final base = _annotationState();
  final withMalformed = jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
  (withMalformed['content'] as Map)['DEMO/MIX/tail'] =
      'Tail {++ never closed.\n\nAnd {-- gone --} here.';
  final cases = <Map<String, dynamic>>[
    {
      'name': 'list marks and the revision',
      'state': withMalformed,
      'ops': [
        {'op': 'revision'},
        {'op': 'listMarks'},
        {'op': 'listMarks', 'path': 'DEMO/DET'},
      ],
    },
    {
      'name': 'decide mark by mark',
      'state': withMalformed,
      'ops': [
        {
          'op': 'decideMarks',
          'revision': '@current',
          'decisions': {
            'M-1': 'accept',
            'M-2': 'reject',
            'M-3': 'leave',
            'M-4': 'accept',
            'M-6': 'accept',
            'M-7': 'reject',
          },
        },
        {'op': 'listMarks'},
        {'op': 'revision'},
      ],
    },
    {
      'name': 'deciding keeps an edge space after punctuation',
      'state': () {
        final st = jsonDecode(jsonEncode(base)) as Map<String, dynamic>;
        st['content'] = {
          'DEMO/SUM': 'Done.{++ Next step.++} Then;{~~ old ~> new ~~} end.',
        };
        st.remove('forms');
        return st;
      }(),
      'ops': [
        {
          'op': 'decideMarks',
          'revision': '@current',
          'decisions': {'M-1': 'accept', 'M-2': 'reject'},
        },
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'a stale revision or an unknown mark is refused',
      'state': withMalformed,
      'ops': [
        {
          'op': 'decideMarks',
          'revision': '0000000000000000',
          'decisions': {'M-1': 'accept'},
        },
        {
          'op': 'decideMarks',
          'revision': '@current',
          'decisions': {'M-99': 'accept'},
        },
        {'op': 'counts'},
      ],
    },
    {
      'name': 'accept all under a path, then reject all',
      'state': withMalformed,
      'ops': [
        {'op': 'acceptAll', 'path': 'DEMO/DET'},
        {'op': 'rejectAll'},
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'remove all annotations',
      'state': withMalformed,
      'ops': [
        {'op': 'removeAll'},
        {'op': 'counts'},
      ],
    },
    {
      // SOM §11.9.3, comment threads: the resolved quote is a plain comment
      // (`[==` opens no change quote), each answer a comment of its own, and
      // accepting all removes the thread with its answers.
      'name': 'a resolved comment thread with answers, then accept all',
      'state': {
        'content': {
          'DEMO/SUM':
              'Sessions expire after 30 minutes'
              '{>> [== 30 minutes ==| resolved] Per device or per account? <<}'
              '{@alice 2026-12-14T10:00+01:00}'
              '{>> Per account. <<}{@bob 2026-12-14T11:00+01:00}'
              '{>> Agreed. <<}{@carol 2026-12-14T12:00+01:00} of inactivity.',
        },
      },
      'ops': [
        {'op': 'listMarks'},
        {'op': 'acceptAll'},
        {'op': 'listMarks'},
        {'op': 'counts'},
      ],
    },
    {
      'name': 'change comments: listed with their change',
      'state': changeComments,
      'ops': [
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'change comments: deciding a change records the outcome',
      'state': changeComments,
      'ops': [
        {
          'op': 'decideMarks',
          'revision': '@current',
          'decisions': {
            'M-1': 'accept',
            'M-3': 'reject',
            'M-4': 'accept',
            'M-8': 'accept',
            'M-9': 'reject',
          },
        },
        {'op': 'listMarks'},
      ],
    },
    {
      'name':
          'change comments: accept all leaves them, remove all removes them',
      'state': changeComments,
      'ops': [
        {'op': 'acceptAll'},
        {'op': 'listMarks'},
        {'op': 'removeAll'},
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'change comments: reject all and applying one mark',
      'state': changeComments,
      'ops': [
        {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 0, 'accept': false},
        {'op': 'rejectAll', 'path': 'DEMO/DET'},
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'change comments: comment a change',
      'state': changeComments,
      'ops': [
        {
          'op': 'commentChange',
          'id': 'M-3',
          'text': '  is kiosks enough?  ',
          'author': 'carol',
          'revision': '@current',
        },
        {'op': 'commentChange', 'id': 'M-5', 'text': 'nested {++ x ++}'},
        {'op': 'commentChange', 'id': 'M-5', 'text': 'one\n\ntwo'},
        {'op': 'commentChange', 'id': 'M-5', 'text': '   '},
        {'op': 'commentChange', 'id': 'M-5', 'text': 'ok', 'author': 'Bob'},
        {'op': 'commentChange', 'id': 'M-1', 'text': 'a second one'},
        {'op': 'commentChange', 'id': 'M-2', 'text': 'on a comment'},
        {'op': 'commentChange', 'id': 'M-99', 'text': 'unknown'},
        {
          'op': 'commentChange',
          'id': 'M-5',
          'text': 'stale',
          'revision': '0000000000000000',
        },
        {'op': 'commentChange', 'id': 'M-5', 'text': 'still needed?'},
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'change comments: editing keeps the quote',
      'state': changeComments,
      'ops': [
        {
          'op': 'editMarkComment',
          'id': 'M-2',
          'text': 'why 15 and not 20?',
          'revision': '@current',
        },
        {'op': 'editMarkComment', 'id': 'M-5', 'text': 'still decided'},
        {'op': 'editMarkComment', 'id': 'M-6', 'text': 'a plain one'},
        {'op': 'editMarkComment', 'id': 'M-7', 'text': 'highlighted'},
        {'op': 'editMarkComment', 'id': 'M-8', 'text': 'an insertion'},
        {'op': 'listMarks'},
        {'op': 'editMarkComment', 'id': 'M-1', 'text': 'a change'},
        {'op': 'editMarkComment', 'id': 'M-99', 'text': 'unknown'},
        {'op': 'editMarkComment', 'id': 'M-6', 'text': 'bad <<} text'},
      ],
    },
    {
      'name': 'change comments: setMarked detaches them with their old quote',
      'state': changeComments,
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/SUM',
          'text':
              'Sessions expire after 10 minutes on shared kiosks.\n'
              'A very long line, and and this.',
        },
        {'op': 'listMarks', 'path': 'DEMO/SUM'},
      ],
    },
  ];
  for (final c in cases) {
    c['expect'] = _runAnnotationCase(model, tree, c);
  }
  // Typed values and headlines under review (SOM §11.9.3): a marked typed
  // value reads as its old value — to the typed accessors and to the
  // instance tier — until it is accepted. Read only by the runtimes that
  // carry the typed marks.
  final typedCases = <Map<String, dynamic>>[
    {
      'name':
          'an enum value under review reads as its old value until accepted',
      'state': {
        'forms': {
          'DEMO/DET': {'priority': '{~~ high ~> low ~~}', 'owner': 'Bob'},
        },
      },
      'ops': [
        {'op': 'typedRead', 'path': 'DEMO/DET', 'field': 'priority'},
        {'op': 'validate'},
        {'op': 'listMarks'},
        {'op': 'acceptAll'},
        {'op': 'typedRead', 'path': 'DEMO/DET', 'field': 'priority'},
      ],
    },
    {
      'name': 'an int value under review, rejected',
      'state': {
        'forms': {
          'DEMO/DET': {'estimate': '{~~ 8 ~> 13 ~~}', 'owner': 'Bob'},
        },
      },
      'ops': [
        {'op': 'typedRead', 'path': 'DEMO/DET', 'field': 'estimate'},
        {'op': 'rejectAll'},
        {'op': 'typedRead', 'path': 'DEMO/DET', 'field': 'estimate'},
      ],
    },
    {
      'name': 'a double value under review, decided by id',
      'state': {
        'forms': {
          'DEMO/DET': {'weight': '{~~ 2.5 ~> 3.75 ~~}', 'owner': 'Bob'},
        },
      },
      'ops': [
        {'op': 'typedRead', 'path': 'DEMO/DET', 'field': 'weight'},
        {
          'op': 'decideMarks',
          'decisions': {'M-1': 'accept'},
          'revision': '@current',
        },
        {'op': 'typedRead', 'path': 'DEMO/DET', 'field': 'weight'},
      ],
    },
    {
      'name': 'an int scalar under review reads as its old value',
      'state': {
        'content': {'DEMO/CNT': '{~~ 3 ~> 4 ~~}'},
      },
      'ops': [
        {'op': 'typedRead', 'path': 'DEMO/CNT'},
        {'op': 'validate'},
      ],
    },
    {
      'name': 'a change to an unreadable int is found only once accepted',
      'state': {
        'forms': {
          'DEMO/DET': {'estimate': '{~~ 8 ~> lots ~~}', 'owner': 'Bob'},
        },
      },
      'ops': [
        {'op': 'validate'},
        {'op': 'acceptAll'},
        {'op': 'validate'},
      ],
    },
    {
      'name': 'a change to an undeclared enum name is found only once accepted',
      'state': {
        'forms': {
          'DEMO/DET': {'priority': '{~~ high ~> urgent ~~}', 'owner': 'Bob'},
        },
      },
      'ops': [
        {'op': 'validate'},
        {'op': 'acceptAll'},
        {'op': 'validate'},
      ],
    },
    {
      'name':
          'a headline under review: listed, part of the revision, '
          'round-tripped, accepted',
      'state': {
        'content': {'DEMO/SUM': 'The summary.'},
        'headlines': {'DEMO/SUM': 'Executive {~~ Summary ~> Overview ~~}'},
      },
      'ops': [
        {'op': 'listMarks'},
        {'op': 'revision'},
        {'op': 'roundTrip'},
        {'op': 'acceptAll'},
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'a headline without marks is no review value',
      'state': {
        'headlines': {'DEMO/SUM': 'Executive Summary'},
      },
      'ops': [
        {'op': 'listMarks'},
        {'op': 'revision'},
      ],
    },
    {
      'name': 'a headline takes no comment block',
      'state': {
        'headlines': {'DEMO/SUM': 'Executive {++ Board ++} Summary'},
      },
      'ops': [
        {
          'op': 'insertComment',
          'path': 'DEMO/SUM',
          'field': kSpecHeadlineField,
          'afterParagraph': 0,
          'text': 'why?',
        },
        {'op': 'rejectAll'},
      ],
    },
  ];
  for (final c in typedCases) {
    c['expect'] = _runAnnotationCase(model, tree, c);
  }
  return {
    'textCases': textCases,
    'changeCommentTextCases': changeCommentTextCases,
    'cases': cases,
    'typedCases': typedCases,
  };
}

// ---------------------------------------------------------------------------
// change_mark_cases.json — writing a change as inline marks (SOM §11.9.3).
// ---------------------------------------------------------------------------

Map<String, dynamic> _changeMarkCases(SpecModel model, SomMetaTree tree) {
  final pairs = <String, (String, String)>{
    'one word': (
      'Sessions expire after 30 minutes.',
      'Sessions expire after 15 minutes.',
    ),
    'a phrase': ('The quick brown fox jumps.', 'The slow red fox jumps.'),
    'a sentence': (
      'One sentence here. Another one there.',
      'One sentence here. A completely different second sentence.',
    ),
    'changes two words apart are one mark': ('a b c d e f g', 'X b c Y e f g'),
    'changes three words apart are two marks': (
      'a b c d e f g',
      'X b c d Y f g',
    ),
    'insertion in a sentence': (
      'Before\nAfter text',
      'Before\nAfter changed text',
    ),
    'insertion at the start': ('Start here.', 'Now start here.'),
    'punctuation added to a word': ('word', 'word.'),
    'a sentence added after a full stop': (
      'sentence.',
      'sentence. Next sentence.',
    ),
    'a clause added after a comma': ('first, third', 'first, second, third'),
    'a whitespace-only change': ('a b', 'a  b'),
    'a list item removed and one added': (
      '- first item\n- second item\n- third item',
      '- first item\n- third item\n- fourth item',
    ),
    'an indented list item changed': (
      '- top\n  - nested old\n- end',
      '- top\n  - nested new\n- end',
    ),
    'multi-line edit': (
      'Line one.\nLine two.',
      'Line one.\nLine two changed.\nLine three.',
    ),
    'a paragraph added': (
      'Para one.\n\nPara two.',
      'Para one.\n\nPara two.\n\nPara three.',
    ),
    'a paragraph removed': (
      'Para one.\n\nPara two.\n\nPara three.',
      'Para one.\n\nPara three.',
    ),
    'from nothing': ('', 'new text'),
    'to nothing': ('old text', ''),
    'an inline code span is kept whole': (
      'Call `foo()` now.',
      'Call `bar()` now.',
    ),
    'unchanged code stays unmarked': (
      'Before\n```\ncode\n```\nAfter text',
      'Before\n```\ncode\n```\nAfter changed text',
    ),
    'a change inside fenced code is not marked': (
      'Before\n```\ncode a\n```\nAfter',
      'Before\n```\ncode b\n```\nAfter',
    ),
    'unchanged text': ('Same.', 'Same.'),
    // A value of white space alone reads as empty: the white-space side
    // comes back empty, and the change is exact all the same.
    'an insertion into white space alone': (' ', ' each'),
    'an insertion with white space on both sides': (' ', ' eachone '),
    'a deletion down to white space alone': (' each ', ' '),
    'an insertion into a tab': ('\t', '\tb'),
    'an insertion into nothing, white space before it': ('', ' each'),
    'a deletion down to nothing, white space before it': (' each', ''),
    // Words inserted before leading punctuation: the punctuation is split
    // off when whole words do not round-trip.
    'words inserted before leading punctuation': ('. Next', ' only. Next'),
    'words inserted before leading punctuation, a line after it': (
      '.\nA line.',
      ' only.\nA line.',
    ),
    'words inserted before punctuation after a word': (
      'x. Next',
      'x only. Next',
    ),
    'punctuation that repeats: aligned from the end': (')', ' (see))'),
  };
  final textCases = [
    for (final e in pairs.entries)
      () {
        final r = markChangeText(e.value.$1, e.value.$2);
        return {
          'name': e.key,
          'old': e.value.$1,
          'new': e.value.$2,
          'marked': r.text,
          'exact': r.exact,
          'accept': applyInlineMarksText(r.text, accept: true),
          'reject': applyInlineMarksText(r.text, accept: false),
        };
      }(),
  ];
  final base = {
    'content': {'DEMO/SUM': 'Sessions expire after 30 minutes of inactivity.'},
    'forms': {
      'DEMO/DET': {'owner': 'Bob Smith', 'contact': 'bob@example.com'},
    },
  };
  final cases = <Map<String, dynamic>>[
    {
      'name': 'set a value as a marked change, then accept all',
      'state': base,
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/SUM',
          'text': 'Sessions expire after 15 minutes of inactivity on kiosks.',
        },
        {
          'op': 'setMarked',
          'path': 'DEMO/DET',
          'field': 'owner',
          'text': 'Alice Smith',
        },
        {'op': 'listMarks'},
        {'op': 'acceptAll'},
      ],
    },
    {
      'name': 'set a value as a marked change, then reject all',
      'state': base,
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/SUM',
          'text': 'Sessions expire after 15 minutes of inactivity on kiosks.',
        },
        {'op': 'rejectAll'},
      ],
    },
    {
      'name': 'a second edit of the same passage updates its mark',
      'state': base,
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/SUM',
          'text': 'Sessions expire after 15 minutes of inactivity.',
        },
        {
          'op': 'setMarked',
          'path': 'DEMO/SUM',
          'text': 'Sessions expire after 10 minutes of inactivity.',
        },
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'mark a written value against an earlier version',
      'state': base,
      'ops': [
        {
          'op': 'markAgainst',
          'path': 'DEMO/SUM',
          'earlier': 'Sessions end after 30 minutes.',
        },
        {'op': 'rejectAll'},
      ],
    },
  ];
  for (final c in cases) {
    c['expect'] = _runAnnotationCase(model, tree, c);
  }
  // Typed values and headlines (SOM §11.9.3): written as marks like text, a
  // typed value as one whole-value change. Read only by the runtimes that
  // carry the typed marks (the other eight take them on with their port of
  // the section automation surface).
  final typed = <String, Object?>{
    'forms': {
      'DEMO/DET': {'estimate': '8', 'weight': '2.5', 'priority': 'high'},
    },
    'headlines': {'DEMO/SUM': 'Executive Summary'},
  };
  final typedCases = <Map<String, dynamic>>[
    {
      'name': 'an enum value marked: one substitution',
      'state': typed,
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/DET',
          'field': 'priority',
          'text': 'low',
        },
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'an int value marked, and marked again from its original',
      'state': typed,
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/DET',
          'field': 'estimate',
          'text': '13',
        },
        {
          'op': 'setMarked',
          'path': 'DEMO/DET',
          'field': 'estimate',
          'text': '21',
        },
      ],
    },
    {
      'name': 'a double value marked',
      'state': typed,
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/DET',
          'field': 'weight',
          'text': '3.75',
        },
      ],
    },
    {
      'name': 'a typed value set where none was: an insertion',
      'state': {
        'forms': {
          'DEMO/DET': {'owner': 'Bob'},
        },
      },
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/DET',
          'field': 'estimate',
          'text': '5',
        },
        {'op': 'rejectAll'},
      ],
    },
    {
      'name': 'a headline marked, listed under @headline',
      'state': typed,
      'ops': [
        {
          'op': 'setMarked',
          'path': 'DEMO/SUM',
          'field': kSpecHeadlineField,
          'text': 'Management Summary',
          'author': 'alexis',
        },
        {'op': 'listMarks'},
      ],
    },
    {
      'name': 'a headline marked against an earlier version',
      'state': typed,
      'ops': [
        {
          'op': 'markAgainst',
          'path': 'DEMO/SUM',
          'field': kSpecHeadlineField,
          'earlier': 'Summary',
        },
        {'op': 'rejectAll'},
      ],
    },
  ];
  for (final c in typedCases) {
    c['expect'] = _runAnnotationCase(model, tree, c);
  }
  // A stretch of a line, the line's text around it (SOM §11.9.3): marked
  // inline and checked in its line, never with whole-line marks.
  const alice = '{++ on kiosks ++}{@alice 2026-12-17T10:00+01:00}';
  final stretches = <String, (String, String, String, String)>{
    'words typed after another author\'s mark, before an ellipsis': (
      'Shown $alice',
      '…',
      ' only…',
      '',
    ),
    'words typed before a dash, after another author\'s mark': (
      'Shown $alice',
      ' — so',
      ' only — so',
      ' next.',
    ),
    'a word typed before a quote': (
      'He said ',
      '"quoted"',
      'only "quoted"',
      '.',
    ),
    'a word inserted in front of words': ('X ', 'foo bar', 'only foo bar', '.'),
    'closing punctuation replaced after another author\'s mark': (
      'Shown $alice',
      '. Next',
      'only',
      '',
    ),
    'a word deleted after a mark of another author': (
      'A {-- gone --} b',
      ' x',
      '',
      ' end',
    ),
    'a stretch that is a whole line keeps whole-line marks': (
      '',
      '…',
      ' only…',
      '',
    ),
  };
  final stretchCases = [
    for (final e in stretches.entries)
      () {
        final (before, o, n, after) = e.value;
        final r = markChangeText(o, n, before: before, after: after);
        final line = '$before${r.text}$after';
        return {
          'name': e.key,
          'before': before,
          'old': o,
          'new': n,
          'after': after,
          'marked': r.text,
          'exact': r.exact,
          'acceptLine': applyInlineMarksText(line, accept: true),
          'rejectLine': applyInlineMarksText(line, accept: false),
        };
      }(),
  ];
  return {
    'textCases': textCases,
    'stretchCases': stretchCases,
    'cases': cases,
    'typedCases': typedCases,
  };
}

// ---------------------------------------------------------------------------
// value_markdown_cases.json — the canonical form of value Markdown (SOM §11.3,
// "Markdown inside a value"): each rule, its non-cases (`unchanged`), and the
// fixed point (a runner normalizes `expect` again and gets it back).
// ---------------------------------------------------------------------------

Map<String, dynamic> _valueMarkdownCases(SpecModel model) {
  const inputs = <String, String>{
    'table: compact, alignment kept':
        '|Name|Type|Size|\n|:---|:-:|--:|\n|a|`x|y`|3|',
    'table: outer pipes optional, short row': 'a | b\n--|--\n1 |',
    'table: an empty cell': '| a | |\n|---|---|',
    'table: blank lines around it':
        'Text above.\n| a |\n|---|\n| 1 |\nText below.',
    'table: an escaped pipe stays in its cell':
        r'|a\|b|c|'
        '\n|-|-|',
    'table non-case: no delimiter row': 'a | b\nc | d',
    'table non-case: other cell count': '| a | b |\n| --- |',
    'table non-case: in fenced code': '```text\n|a|b|\n|-|-|\n```',
    'emphasis: _x_': '_No longer used._',
    'emphasis: __x__': 'A __strong__ word.',
    'emphasis: a provenance note':
        '_Extrapolated — see iterations/sbpa05_notes.md._',
    'emphasis: an escaped backtick opens no code span': r'\` _x_ \`',
    'emphasis non-case: intraword underscores':
        'snake_case and x_notes.md and __init__x',
    'emphasis non-case: a run of three': '___check here___ the target',
    'emphasis non-case: code span': '`_kept_` in code',
    'emphasis non-case: escaped': r'\_not emphasis\_',
    'emphasis non-case: spaced': '_ spaced _',
    'emphasis non-case: holding a star': '_a*b_',
    'reference: [ID](#ID)': 'See [FRE-REQU-1](#FRE-REQU-1).',
    'reference: [ID](#…/ID)':
        'See [DAATT-ATTR-SLUG](#BJOEN-OBJE-TENANT/DAATT-ATTR-SLUG).',
    'reference non-case: other text': 'See [the slug](#DAATT-ATTR-SLUG).',
    'reference non-case: another document': 'See [X](other.tomspecs.md#X).',
    'reference non-case: a web link': 'See [X](https://example.com/#X).',
    'reference non-case: already [ID]': 'See [X].',
    'lead-in: after a blank line': '**Security**\n\nTokens expire.',
    'lead-in: directly above': '**Security**\nTokens expire.',
    'lead-in: a label with its own stop': '**Why?**\n\nBecause.',
    'lead-in: from __x__': '__Security__\n\nTokens expire.',
    'lead-in non-case: nothing after it': '**Security**',
    'lead-in non-case: a list after it': '**Security**\n\n- a list',
    'lead-in non-case: inside a paragraph':
        'Text before.\n**Security**\nText after.',
    'lead-in non-case: a lead-in after it': '**First**\n\n**Second.** Text.',
    'lead-in non-case: a table after it': '**Security**\n\n| a |\n| --- |',
    'placeholder: one word': 'Ask the <owner>.',
    'placeholder: several words': 'The <section id> heading.',
    'placeholder: in a bare URL': 'Open https://host/t/<slug> now.',
    'placeholder non-case: allowed HTML':
        'Line one<br>line two and <a id="x"></a> anchor.',
    'placeholder non-case: details':
        '<details><summary>More</summary>Hidden.</details>',
    'placeholder non-case: autolinks':
        'Mail <me@example.com> or <https://example.com>.',
    'placeholder non-case: code span': '`<owner>` in code',
    'placeholder non-case: after a letter': 'A List<String> value.',
    'placeholder non-case: an HTML comment': '<!-- a comment -->',
    'placeholder non-case: spaced': 'a < b > c',
    'url: sentence punctuation outside': 'See https://semver.org.',
    'url: a closing parenthesis it opens': '(see https://example.com/a_(b))',
    'url: underscores in it': 'At https://example.com/a_b_c here.',
    'url non-case: a link': '[site](https://example.com)',
    'url non-case: an autolink': '<https://example.com>',
    'url non-case: code span': '`https://example.com`',
    'url non-case: a schematic URL is no address':
        'Open https://…/t/<slug> or https://{host}/x.',
    'blank lines: single, none at the ends': '\n\nA.\n\n\n\nB.\n   \n\nC.\n\n',
    'list: four-space nesting': '- a\n    - b\n        - c\n    - d',
    'list: three-space nesting': '- a\n   - b',
    'list non-case: a continuation line': '- a\n    continued\n    - b',
    'list non-case: an ordered item': '1. a\n    - b',
    'list non-case: indented code under an item': '- a\n        - b',
    'list non-case: two-space nesting': '- a\n  - b',
    'untouched: an embedded yaml block':
        '```yaml\n- id: _x_\n\n\n  url: https://a.b\n```',
    'untouched: a tilde fence': '~~~\n<owner> __x__\n~~~',
    'untouched: after an unclosed fence': '```\n_x_\n\n\n<y>',
    'untouched: a comment block': '> ⬆️ **C-1** (Bea): see _this_ and <that>.',
    'untouched: a question block':
        '> **❓ BQ-1 — Scope:** one?\n>\n> **Answer:**',
    'untouched: an insertion with its token':
        'A {++ _new_ <x> ++}{@alice 2026-12-14T10:00+01:00} word.',
    'untouched: a commented highlight and a deletion':
        '{== https://a.b ==}{>> why _this_? <<} and {-- __x__ --}.',
    'untouched: a substitution with its change items':
        '{~~ _a_ ~> _b_ ~~}{#CHI-ITEM-1}',
    'untouched: a div fence': '::: {.editorial}\nText.\n:::',
    'untouched: a span': 'An [aside]{.aside} here.',
    'untouched: an extrapolation citation':
        'Taken (<~ iterations/sbpa21_notes.md) from it.',
    'untouched: a trace citation': 'Backed (-> DQ-115 (b), RC_176) by it.',
    'div: its prose is normalized': '::: {.aside}\n_x_\n:::',
    'untouched: a refs div the codec writes':
        '::: {.refs}\n- [FRE-1](#FRE-1)\n- [FRE-2](#A/FRE-2)\n:::',
    'untouched: a records div the codec writes':
        '::: {.records}\n|Id|Name|\n|-|-|\n|a_1_|<x>|\n:::',
    'untouched: a rejected div':
        '::: {.rejected reason="unknownSection"}\n_x_\n:::',
    'codec div: the prose after it is normalized':
        '::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n_after_',
    'empty value': '',
    'a value with every case':
        '**Scope**\n\nThe _tenant_ <owner> sees [FRE-1](#A/FRE-1) at '
        'https://x.org/t/<slug>.\n\n\n|a|b|\n|-|:-|\n|1|2|\n'
        '- top\n    - nested\n\n'
        '> ⬆️ **C-2** (Al): _kept_.\n\n'
        '```text\n_kept_ <kept>\n```',
  };
  return {
    'cases': [
      for (final e in inputs.entries)
        {
          'name': e.key,
          'input': e.value,
          'expect': specNormalizeValueMarkdown(e.value),
          'unchanged': specNormalizeValueMarkdown(e.value) == e.value,
        },
    ],
    'urlCases': [
      for (final v in _urlValueInputs)
        {
          'value': v,
          'stored': specNormalizeUrlValue(v),
          'rendered': specUrlAutolink(specNormalizeUrlValue(v)),
        },
    ],
    'renditionCases': [
      for (final c in _valueMarkdownRenditionInputs)
        {...c, 'expect': _runValueMarkdownRenditionCase(model, c)},
    ],
  };
}

/// The values of a `url` field in `value_markdown_cases.json` (`urlCases`,
/// SOM §11.3, §11.4): each with its stored form ([specNormalizeUrlValue]) and
/// the form a rendition writes ([specUrlAutolink]).
const List<String> _urlValueInputs = [
  'https://example.org/spec',
  '<https://example.org/spec>',
  '  <https://example.org/spec>  ',
  'ftp://files.example.org/a_b',
  'Set by the operator of each installation',
  'https://example.org/spec — the latest version',
  'https://{host}/t/{slug}',
  '`https://example.org`',
  '',
];

/// The rendition cases of `value_markdown_cases.json`: a document is
/// rendered and read back — its Markdown values staged in their canonical
/// form, a stored `[ID]` written as a link to its heading and read back as
/// `[ID]`, a `code` field as written — and an edit of the rendition that
/// changes only the form of a value stages the same values (`edits`, each
/// `[from, to]` replaced once in the rendition).
const List<Map<String, Object?>> _valueMarkdownRenditionInputs = [
  {
    'name': 'Markdown values staged in their canonical form',
    'state': {
      'content': {
        'DEMO/SUM':
            '_Extrapolated._ See https://semver.org.\n\n\n|a|b|\n|-|-|\n|1|2|',
      },
      'forms': {
        'DEMO/DET': {
          'owner': 'The <owner> team',
          'contact': '__Desk__ at https://x.org',
          'pattern': '^a_b_c_\$',
        },
      },
    },
    'edits': <List<String>>[],
  },
  {
    'name': 'a reference [ID] rendered as a link and read back',
    'state': {
      'content': {
        'DEMO/TTL': 'Title',
        'DEMO/SUM': 'See [DET], [TTL] and [NOPE]; `[DET]` is code.',
      },
      'forms': {
        'DEMO/DET': {'owner': 'Bob'},
      },
    },
    'edits': <List<String>>[],
  },
  {
    'name': 'a url field: written as an autolink, read back bare',
    'state': {
      'forms': {
        'DEMO/DET': {
          'owner': 'Bob',
          'site': 'https://example.org/spec_v1',
          'contact': 'See https://example.org/desk',
        },
      },
    },
    'edits': [
      ['<https://example.org/spec_v1>', 'https://example.org/spec_v1'],
    ],
  },
  {
    'name': 'a url field stored as an autolink reads back bare',
    'state': {
      'forms': {
        'DEMO/DET': {'owner': 'Bob', 'site': '<https://example.org/old>'},
      },
    },
    'edits': <List<String>>[],
  },
  {
    'name': 'a rendition reformatted by hand is no edit',
    'state': {
      'content': {'DEMO/SUM': 'Tokens *expire* after [DET].'},
      'forms': {
        'DEMO/DET': {'owner': 'Bob', 'contact': 'the **desk**'},
      },
    },
    'edits': [
      ['Tokens *expire*', 'Tokens _expire_'],
      ['[DET](#DET)', '[DET](#DEMO/DET)'],
      ['the **desk**', 'the __desk__'],
    ],
  },
];

Map<String, Object?> _runValueMarkdownRenditionCase(
  SpecModel model,
  Map<String, Object?> c,
) {
  final doc = SpecDocument()
    ..loadJson(jsonDecode(jsonEncode(c['state'])) as Map<String, dynamic>);
  final codec = SpecDocumentMarkdown(model, doc);
  var rendition = codec.exportRoot(model.roots.first);
  Map<String, Object?> staged(String text) {
    final r = codec.parse(text);
    return {
      'content': {
        for (final k in r.content.keys.toList()..sort()) k: r.content[k],
      },
      'forms': {
        for (final k in r.forms.keys.toList()..sort())
          k: {
            for (final f in r.forms[k]!.keys.toList()..sort())
              f: r.forms[k]![f],
          },
      },
      'rejections': r.rejections.length,
    };
  }

  final read = staged(rendition);
  for (final e in (c['edits'] as List).cast<List>()) {
    rendition = rendition.replaceFirst(e[0] as String, e[1] as String);
  }
  return {
    'rendition': codec.exportRoot(model.roots.first),
    'staged': read,
    'editedStagesTheSame': jsonEncode(staged(rendition)) == jsonEncode(read),
  };
}

// ---------------------------------------------------------------------------
// answer_cases.json — a review round's answers as answers.md (SOM §11.9.7).
// ---------------------------------------------------------------------------

Map<String, dynamic> _answerCases(SpecModel model) {
  final a = _annotationState();
  // Answer two questions and give the bare comments their own variety.
  final answered = jsonDecode(jsonEncode(a)) as Map<String, dynamic>;
  final content = answered['content'] as Map<String, dynamic>;
  content['DEMO/SUM'] = (content['DEMO/SUM'] as String).replaceFirst(
    '> *Working assumption until answered:* (a).\n>\n> **Answer:**',
    '> *Working assumption until answered:* (a).\n>\n'
        '> **Answer:** (a), and 5 minutes\n> on shared kiosks.',
  );
  final second = {
    'content': {
      'DEMO/SUM':
          'A second document.\n\n'
          '> ⬆️ **C-1** (Bea): Cite me as DEMO C-1.\n\n'
          '> **❓ BQ-200 — Scope:** one page?\n>\n> **Answer:** yes',
    },
  };
  final cases = <Map<String, dynamic>>[
    {
      'name': 'answered questions and comments',
      'documents': [
        {'label': 'demo', 'state': answered},
      ],
    },
    {
      'name': 'with open questions and inline marks',
      'documents': [
        {'label': 'demo', 'state': answered},
      ],
      'includeOpen': true,
      'includeMarks': true,
      'title': 'Answers processed in 03_01_01 — Questions Round',
    },
    {
      'name': 'a subtree',
      'documents': [
        {'label': 'demo', 'state': answered},
      ],
      'path': 'DEMO/DET',
      'includeOpen': true,
    },
    {
      'name': 'two documents in the order given',
      'documents': [
        {'label': 'demo-b', 'state': second},
        {'label': 'demo', 'state': answered},
      ],
    },
    {
      'name': 'comment threads without the change marks',
      'documents': [
        {'label': 'threads', 'state': _threadState},
      ],
      'includeCommentThreads': true,
    },
    {
      'name': 'comment threads beside the inline marks',
      'documents': [
        {'label': 'threads', 'state': _threadState},
      ],
      'includeCommentThreads': true,
      'includeMarks': true,
    },
    {
      'name': 'comment threads of a subtree',
      'documents': [
        {'label': 'threads', 'state': _threadState},
      ],
      'path': 'DEMO/DET',
      'includeCommentThreads': true,
    },
    {
      'name': 'a document without annotations',
      'documents': [
        {
          'label': 'plain',
          'state': {
            'content': {'DEMO/SUM': 'Nothing to answer.'},
          },
        },
      ],
      'includeOpen': true,
      'includeMarks': true,
      'includeCommentThreads': true,
    },
  ];
  for (final c in cases) {
    c['expect'] = _runAnswerCase(model, c);
  }
  return {'cases': cases};
}

/// A document holding every kind of inline comment thread (SOM §11.9.3) —
/// a commented highlight with an answer, a change comment with an answer, a
/// resolved thread, a bare comment with a reply and one without — beside
/// change marks that are no thread.
const Map<String, Object?> _threadState = {
  'content': {
    'DEMO/SUM':
        'Sessions expire after {== 30 minutes ==}'
        '{>> Per device or per account? <<}{@alice 2026-12-14T10:00+01:00}'
        '{>> Per account. <<}{@bob 2026-12-14T11:00+01:00} of inactivity.\n'
        'The limit is {~~ 5 ~> 3 ~~}{>> [~~ 5 ~> 3 ~~] Why lower? <<}'
        '{@carol 2026-12-14T12:00+01:00}{>> Kiosk policy. <<}'
        '{@alice 2026-12-14T12:30+01:00} attempts{++ per hour ++}.\n\n'
        'Lockout lasts 10 minutes{>> [== 10 minutes ==| resolved] Too long? <<}'
        '{@bob 2026-12-14T09:00+01:00}{>> Kept as is. <<}'
        '{@alice 2026-12-14T09:10+01:00}{>> Fine by me. <<}'
        '{@carol 2026-12-14T09:20+01:00}.',
    'DEMO/DET':
        'A {-- very --} short detail {>> a bare note <<}{>> and a reply <<}'
        ' and {>> a note alone <<}.',
  },
};

Map<String, Object?> _runAnswerCase(SpecModel model, Map<String, dynamic> c) {
  final extracts = [
    for (final d in (c['documents'] as List).cast<Map<String, dynamic>>())
      extractAnswers(
        model,
        SpecDocument()..loadJson(
          jsonDecode(jsonEncode(d['state'])) as Map<String, dynamic>,
        ),
        label: d['label'] as String,
        path: c['path'] as String?,
      ),
  ];
  return {
    'extracts': [for (final x in extracts) x.toJson()],
    'markdown': renderAnswers(
      extracts,
      options: SpecAnswerRenderOptions(
        includeOpen: c['includeOpen'] as bool? ?? false,
        includeMarks: c['includeMarks'] as bool? ?? false,
        includeCommentThreads: c['includeCommentThreads'] as bool? ?? false,
        title: c['title'] as String? ?? 'Answers',
      ),
    ),
  };
}

bool _listEquals(Object? a, List<String> b) =>
    a is List && a.length == b.length && a.every(b.contains);

// ---------------------------------------------------------------------------
// review_form_cases.json — review annotations in the YAML form behave exactly
// as in the Markdown rendition (SOM §11.9, §12): each case runs its
// operations once on the document read from its YAML form and once on the
// document read from its Markdown rendition, and the two renditions of the
// result must be equal byte for byte; a team round merges YAML copies and
// Markdown copies of one base the same way.
// ---------------------------------------------------------------------------

/// The fixture every case starts from: a summary with a question, comments,
/// marks with and without attribution tokens, and a form with a marked
/// field.
const Map<String, Object?> _reviewFormFixture = {
  'content': {
    'DEMO/SUM':
        'Sessions expire after {~~ 30 ~> 15 ~~} minutes of inactivity'
        '{++ on kiosks ++}{@alice 2026-11-03T08:02+01:00}.\n'
        'A {-- very --} long line, {== this ==}{>> unclear <<}'
        '{@bob 2026-11-03T08:03+01:00} and {>> a note <<} too.\n\n'
        '> ⬆️ **C-3** (Alexis, 2026-11-01T09:30+01:00): Too long for '
        'kiosks.\n\n'
        '> **❓ BQ-90 — C-3 kiosk timeout:** kiosk devices only?\n'
        '> - (a) kiosk only\n'
        '> - (b) every device\n'
        '>\n'
        '> *Recommendation:* (a).\n'
        '>\n'
        '> **Answer:**\n\n'
        'Last paragraph.',
    'DEMO/MIX/tail': 'Tail text.',
  },
  'forms': {
    'DEMO/DET': {'owner': 'Bob {++ Smith ++}', 'contact': 'bob@example.com'},
  },
};

Map<String, dynamic> _reviewFormCases(SpecModel model, SomMetaTree tree) {
  Map<String, Object?> one(String name, List<Map<String, Object?>> ops) => {
    'name': name,
    'state': _reviewFormFixture,
    'ops': ops,
  };
  final cases = <Map<String, Object?>>[
    one('a question answered', [
      {'op': 'setAnswer', 'id': 'BQ-90', 'answer': '(a) only the kiosks'},
      {'op': 'counts'},
    ]),
    one('a comment added', [
      {
        'op': 'insertComment',
        'path': 'DEMO/SUM',
        'afterParagraph': 0,
        'text': 'Why 15?',
        'author': 'Bea',
      },
      {'op': 'list'},
    ]),
    one('an inline mark accepted', [
      {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 0, 'accept': true},
      {'op': 'listMarks'},
    ]),
    one('an inline mark rejected', [
      {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 2, 'accept': false},
      {'op': 'listMarks'},
    ]),
    one('a mark in a form field accepted', [
      {
        'op': 'applyMark',
        'path': 'DEMO/DET',
        'field': 'owner',
        'index': 0,
        'accept': true,
      },
    ]),
    one('a commented highlight with its attribution token', [
      {'op': 'listMarks', 'path': 'DEMO/SUM'},
      {'op': 'applyMark', 'path': 'DEMO/SUM', 'index': 3, 'accept': true},
      {'op': 'listMarks', 'path': 'DEMO/SUM'},
    ]),
    one('a tracked change written with setMarked', [
      {
        'op': 'setMarked',
        'path': 'DEMO/MIX/tail',
        'text': 'Tail text, shortened.',
        'author': 'carol',
      },
      {
        'op': 'setMarked',
        'path': 'DEMO/DET',
        'field': 'contact',
        'text': 'bob.smith@example.com',
        'author': 'carol',
      },
      {'op': 'listMarks'},
    ]),
    {
      'name': 'a team round of two members and a guest',
      'state': _reviewFormFixture,
      'team': [
        {'memberId': 'alice', 'displayName': 'Alice', 'role': 'owner'},
        {'memberId': 'bob', 'displayName': 'Bob', 'role': 'reviewer'},
      ],
      'copies': [
        {
          'memberId': 'alice',
          'displayName': 'Alice',
          'role': 'owner',
          'ops': [
            {
              'op': 'setContent',
              'path': 'DEMO/MIX/tail',
              'text': 'Tail text, shortened.',
            },
            {'op': 'setAnswer', 'id': 'BQ-90', 'answer': '(a)'},
          ],
        },
        {
          'memberId': 'bob',
          'displayName': 'Bob',
          'role': 'reviewer',
          'ops': [
            {'op': 'setAnswer', 'id': 'BQ-90', 'answer': '(b)'},
            {
              'op': 'insertComment',
              'path': 'DEMO/SUM',
              'afterParagraph': 0,
              'text': 'Kiosks need longer.',
              'author': 'Bob',
            },
          ],
        },
        {
          'memberId': 'gus',
          'displayName': 'Gus',
          'role': 'guest reviewer',
          'ops': [
            {
              'op': 'setFormField',
              'path': 'DEMO/DET',
              'field': 'contact',
              'text': 'b.smith@example.com',
            },
          ],
        },
      ],
    },
  ];
  return {
    'description':
        'Review annotations in the YAML form behave exactly as in the '
        'Markdown rendition (SOM §11.9, §12; webwork D39 §14). Each case runs '
        'its ops once on the document read from the YAML form of `state` and '
        'once on the document read from its Markdown rendition; `expect` is '
        'the YAML side: the op results, the YAML form and the rendition of '
        'the result, and `sameAsMarkdown` (the Markdown side gave the same '
        'results and a rendition equal byte for byte). A team-round case '
        'builds each copy by applying its ops to the base in either form, '
        'merges the copies (the runtime\'s review merge, SOM §11.9.9; the '
        'demo model, date 2026-11-07, '
        'author alice) and compares the merged documents\' renditions and '
        'the merge reports. The clock of every write is '
        '2026-11-07T14:05+01:00.',
    'cases': [
      for (final c in cases)
        {
          ...c,
          'expect': jsonDecode(
            jsonEncode(
              _runReviewFormCase(
                model,
                tree,
                jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ),
            ),
          ),
        },
    ],
  };
}

/// Runs one `review_form_cases.json` case on both forms; the expect form.
Map<String, Object?> _runReviewFormCase(
  SpecModel model,
  SomMetaTree tree,
  Map<String, dynamic> c,
) {
  final root = model.roots.first;
  SpecDocument stateDoc() =>
      SpecDocument()
        ..loadJson(jsonDecode(jsonEncode(c['state'])) as Map<String, dynamic>);
  String yamlOf(SpecDocument d) =>
      SpecDocumentYaml.encode(document: d, tree: tree, modelVersion: '1.0');
  String renditionOf(SpecDocument d) =>
      SpecDocumentMarkdown(model, d).exportRoot(root);
  SpecDocument fromYaml(SpecDocument d) =>
      SpecDocumentYaml.decode(yamlOf(d), tree).document;
  SpecDocument fromRendition(SpecDocument d) {
    final r = SpecDocument.fromMarkdown(renditionOf(d), model);
    if (r.rejections.isNotEmpty) {
      throw StateError('the fixture does not read back from its rendition');
    }
    return r.document;
  }

  List<Object?> apply(SpecDocument d, List ops) {
    // The edits a reviewer types into a copy, beside the annotation ops.
    final annotation = <Map<String, dynamic>>[];
    final out = <Object?>[];
    void flush() {
      if (annotation.isEmpty) return;
      out.addAll(
        _applyAnnotationOps(model, tree, d, annotation, now: _corpusNow),
      );
      annotation.clear();
    }

    for (final op in ops.cast<Map<String, dynamic>>()) {
      switch (op['op']) {
        case 'setContent':
          flush();
          d.setContent(op['path'] as String, op['text'] as String);
          out.add(null);
        case 'setFormField':
          flush();
          d.setFormField(
            op['path'] as String,
            op['field'] as String,
            op['text'] as String,
          );
          out.add(null);
        default:
          annotation.add(op);
      }
    }
    flush();
    return out;
  }

  final copies = c['copies'] as List?;
  if (copies == null) {
    final y = fromYaml(stateDoc());
    final m = fromRendition(stateDoc());
    final ry = apply(y, c['ops'] as List);
    final rm = apply(m, c['ops'] as List);
    final rendition = renditionOf(fromYaml(y));
    return {
      'results': ry,
      'yaml': yamlOf(y),
      'rendition': rendition,
      'sameAsMarkdown':
          jsonEncode(ry) == jsonEncode(rm) && rendition == renditionOf(m),
    };
  }

  final options = SpecReviewMergeOptions(
    team: [
      for (final t in (c['team'] as List).cast<Map<String, dynamic>>())
        SpecReviewMember.fromJson(t),
    ],
    date: '2026-11-07',
    author: 'alice',
    model: model,
  );
  ({String rendition, String yaml, Map<String, Object?> report}) merge(
    SpecDocument Function(SpecDocument) read,
  ) {
    final base = read(stateDoc());
    final reviewed = [
      for (final x in copies.cast<Map<String, dynamic>>())
        SpecReviewedCopy(
          memberId: x['memberId'] as String,
          displayName: x['displayName'] as String,
          role: x['role'] as String,
          document: () {
            final d = read(stateDoc());
            apply(d, x['ops'] as List);
            // A returned copy arrives as a file in its own form.
            return read(d);
          }(),
        ),
    ];
    final r = mergeReviews(base, reviewed, options);
    return (
      rendition: renditionOf(r.merged),
      yaml: yamlOf(r.merged),
      report: r.report.toJson(),
    );
  }

  final y = merge(fromYaml);
  final m = merge(fromRendition);
  return {
    'yaml': y.yaml,
    'rendition': y.rendition,
    'report': y.report,
    'sameAsMarkdown':
        y.rendition == m.rendition &&
        jsonEncode(y.report) == jsonEncode(m.report),
  };
}

/// The fixture model of the use-case shape cases (`use_cases.meta.json`,
/// phase 13): a document of use cases, each with numbered steps and
/// extensions branching from a step and maybe resuming at one. The field
/// names `stepNumber`, `branchPoint`, `returnKind` and `resumeStep` are what
/// the runtimes recognise; the classes and section ids are the fixture's own.
Map<String, dynamic> _useCaseMeta() {
  Map<String, dynamic> cls(String name, String id, List<Object> fields) => {
    'name': name,
    'sectionId': id,
    'annotations': [
      {
        'name': 'SectionId',
        'arguments': {'id': id},
      },
      {
        'name': 'NoArtifact',
        'arguments': {'reason': 'NoArtifactReason.container'},
      },
    ],
    'fields': fields,
  };
  return {
    'metaSchemaVersion': 1,
    'modelVersion': 1,
    'modelVersionLabel': 'use-cases-1.0',
    'generatedAt': '2026-12-26T08:00:00.000000Z',
    'classCount': 4,
    'rootCount': 1,
    'roots': [
      {
        'type': 'UseCaseDocument',
        'title': 'Use Case Document',
        'sectionId': 'UCD',
        'description': 'The use-case shape fixture (phase 13).',
      },
    ],
    'classes': {
      'UseCaseDocument': {
        ...cls('UseCaseDocument', 'UCD', [
          {
            'name': 'useCases',
            'kind': 'list',
            'sectionId': 'UCS-LST',
            'sectionIdPattern': 'UCS-xxx',
            'elementType': 'UseCase',
            'elementIsComplex': true,
          },
        ]),
        'annotations': [
          {
            'name': 'Document',
            'arguments': {'title': 'Use Case Document'},
          },
          {
            'name': 'SectionId',
            'arguments': {'id': 'UCD'},
          },
        ],
      },
      'UseCase': cls('UseCase', 'UCS', [
        {
          'name': 'steps',
          'kind': 'list',
          'sectionId': 'STP-LST',
          'sectionIdPattern': 'STP-xxx',
          'elementType': 'Step',
          'elementIsComplex': true,
        },
        {
          'name': 'extensions',
          'kind': 'list',
          'sectionId': 'EXT-LST',
          'sectionIdPattern': 'EXT-xxx',
          'elementType': 'Extension',
          'elementIsComplex': true,
        },
      ]),
      'Step': cls('Step', 'STP', [
        {
          'name': 'content',
          'kind': 'form',
          'formFields': [
            {'name': 'stepNumber', 'label': 'Step Number', 'type': 'int'},
            {'name': 'action', 'label': 'Action', 'type': 'String'},
          ],
        },
      ]),
      'Extension': cls('Extension', 'EXT', [
        {
          'name': 'content',
          'kind': 'form',
          'formFields': [
            {
              'name': 'returnKind',
              'label': 'Return Kind',
              'type': 'FlowReturnPoint',
              'enumValues': ['resumeAtStep', 'endFlow'],
            },
            {
              'name': 'branchPoint',
              'label': 'Branch Point',
              'type': 'String',
              'refersTo': ['STP.@sectionId'],
            },
          ],
        },
        {
          'name': 'resumePoint',
          'kind': 'form',
          'sectionId': 'EXT-RESU',
          'formFields': [
            {
              'name': 'resumeStep',
              'label': 'Resume Step',
              'type': 'String',
              'refersTo': ['STP.@sectionId'],
            },
          ],
        },
      ]),
    },
  };
}

/// A document of the use-case fixture: use case `UCS-A` with steps
/// `STP-A1` … `STP-A3` (numbered by [numbers]) and the extensions
/// [extensions] (headline, branch point, return kind, resume step), and use
/// case `UCS-B` with steps `STP-B1`, `STP-B2`.
Map<String, Object?> _useCaseState({
  List<String> numbers = const ['1', '2', '3'],
  List<(String, String, String, String)> extensions = const [],
}) {
  final forms = <String, Object?>{};
  final headlines = <String, Object?>{};
  final lists = <String, Object?>{
    'UCD/UCS-LST': {
      'seq': 2,
      'items': ['UCD/UCS-LST-1', 'UCD/UCS-LST-2'],
      'ids': {'UCD/UCS-LST-1': 'UCS-A', 'UCD/UCS-LST-2': 'UCS-B'},
    },
  };
  void steps(String uc, String letter, List<String> numbers) {
    final items = [for (var i = 1; i <= numbers.length; i++) '$uc/STP-LST-$i'];
    lists['$uc/STP-LST'] = {
      'seq': numbers.length,
      'items': items,
      'ids': {
        for (var i = 1; i <= numbers.length; i++)
          '$uc/STP-LST-$i': 'STP-$letter$i',
      },
    };
    for (var i = 0; i < numbers.length; i++) {
      forms['${items[i]}/content'] = {
        'stepNumber': numbers[i],
        'action': 'Act.',
      };
    }
  }

  steps('UCD/UCS-LST-1', 'A', numbers);
  steps('UCD/UCS-LST-2', 'B', const ['1', '2']);
  if (extensions.isNotEmpty) {
    final uc = 'UCD/UCS-LST-1';
    lists['$uc/EXT-LST'] = {
      'seq': extensions.length,
      'items': [for (var i = 1; i <= extensions.length; i++) '$uc/EXT-LST-$i'],
    };
    for (var i = 0; i < extensions.length; i++) {
      final (headline, branch, kind, resume) = extensions[i];
      final item = '$uc/EXT-LST-${i + 1}';
      headlines[item] = headline;
      forms['$item/content'] = {'branchPoint': branch, 'returnKind': kind};
      if (resume.isNotEmpty) forms['$item/EXT-RESU'] = {'resumeStep': resume};
    }
  }
  return {'forms': forms, 'lists': lists, 'headlines': headlines};
}
