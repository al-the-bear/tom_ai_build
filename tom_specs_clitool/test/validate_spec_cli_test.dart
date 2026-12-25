/// `tomspecs :spec-validate`: one project's document on all three tiers.
///
/// The clean subject is the Meridian Solution Blueprint shipped with
/// `tom_som_dart_v0`; each failing case is a copy broken in exactly one tier's
/// way, and every one of the model's fifteen roots is detected and run.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_schemas.dart';
import 'package:tom_specs_clitool/tom_specs_clitool.dart';

final String _meridian = p.normalize(
  p.absolute(
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml',
  ),
);

final Directory _tmp = Directory(p.join('.dart_tool', 'test_tmp', 'vsctsa41'));

String _write(String name, String text) {
  _tmp.createSync(recursive: true);
  final f = File(p.join(_tmp.path, name))..writeAsStringSync(text);
  return f.path;
}

Future<(int, String, String)> _run(List<String> args) async {
  final out = StringBuffer();
  final err = StringBuffer();
  final code = await runValidateSpec(args, out: out, err: err);
  return (code, '$out', '$err');
}

Future<Map<String, dynamic>> _json(List<String> args, {int? exit}) async {
  final (code, out, err) = await _run([...args, '--json']);
  if (exit != null) expect(code, exit, reason: err);
  return jsonDecode(out) as Map<String, dynamic>;
}

List<Map<String, dynamic>> _violations(
  Map<String, dynamic> json,
  String tier,
) => [
  for (final v in (json['violations'] as List).cast<Map<String, dynamic>>())
    if (v['tier'] == tier) v,
];

void main() {
  test('the Meridian Blueprint is clean on all three tiers', () async {
    final json = await _json([_meridian], exit: 0);
    expect(json['format'], kSpecValidationFormat);
    expect(json['passed'], isTrue);
    expect(json['root'], {
      'type': 'D00SolutionBlueprint',
      'sectionId': 'SBP',
      'title': 'Solution Blueprint',
      'schemaId': 'solution-blueprint',
    });
    expect(
      [for (final t in json['tiers'] as List) (t as Map)['ran']],
      [true, true, true],
    );
  });

  test('the text report names each tier and exits 0', () async {
    final (code, out, _) = await _run([_meridian]);
    expect(code, 0);
    expect(out, contains('decode   0 finding(s)'));
    expect(out, contains('schema   0 finding(s)'));
    expect(out, contains('instance 0 finding(s)'));
  });

  test('--markdown-out writes the rendition, and the rendition reads back '
      'with its root detected from the title', () async {
    final md = p.join(_tmp.path, 'meridian.md');
    _tmp.createSync(recursive: true);
    final (code, _, _) = await _run([_meridian, '--markdown-out', md]);
    expect(code, 0);
    final json = await _json([md]);
    expect((json['root'] as Map)['type'], 'D00SolutionBlueprint');
    expect(_violations(json, 'decode'), isEmpty);
    expect(_violations(json, 'schema'), isEmpty);
  });

  test('the Meridian Blueprint in the table layout is clean on all three '
      'tiers, read back as well', () async {
    final md = p.join(_tmp.path, 'meridian.tables.md');
    _tmp.createSync(recursive: true);
    final (code, _, err) = await _run([_meridian, '--markdown-out', md]);
    expect(code, 0, reason: err);
    // The rendition holds what the schema tier must read: form tables,
    // section tables and records list bodies.
    final text = File(md).readAsStringSync();
    expect(text, contains('| TomSpecField | Value |'));
    expect(text, contains('| Section | TomSpecField | Value |'));
    expect(text, contains('::: {.records}'));
    final json = await _json([md], exit: 0);
    expect(json['passed'], isTrue);
  });

  test('a broken record row in the rendition the schema tier judges is a '
      'malformedBlock', () async {
    final doc = SpecDocument.fromFile(
      _meridian,
      buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint'),
    );
    final markdown = doc
        .toMarkdown(somSpecModel, rootType: 'D00SolutionBlueprint')
        // The first record row gains a cell its header does not have.
        .replaceFirstMapped(
          RegExp(r'(::: \{\.records\}\n[^\n]*\n[^\n]*\n[^\n]*)\n'),
          (m) => '${m[1]} extra |\n',
        );
    final violations = DocSpecsValidator(
      somDocSpecsSchema('solution-blueprint'),
      tomSpecs: true,
    ).validateMarkdown(markdown);
    expect(
      violations.map((v) => v.rule),
      contains(DocSpecsViolationRule.malformedBlock),
    );
  });

  test('decode: a key the model does not have fails, and the other tiers '
      'are reported not run', () async {
    final text = File(_meridian).readAsStringSync().replaceFirst(
      '    DOCTL documentControl:',
      '    NOPE notAMember:\n      content: x\n    DOCTL documentControl:',
    );
    final json = await _json([
      _write('bad_decode.tomspecs.yaml', text),
    ], exit: 1);
    expect(_violations(json, 'decode'), isNotEmpty);
    expect(
      [for (final n in json['notRun'] as List) (n as Map)['tier']],
      ['schema', 'instance'],
    );
  });

  test('schema and instance: a required form field removed fails both '
      'tiers', () async {
    // Every entity's `aggregateRoot` (DAENT-CLAS) removed, key and value.
    final text = File(_meridian).readAsStringSync().replaceAll(
      RegExp(r'\n( *)aggregateRoot: \|2-\n\1  [^\n]*'),
      '',
    );
    final json = await _json([
      _write('no_aggregate.tomspecs.yaml', text),
    ], exit: 1);
    expect(_violations(json, 'decode'), isEmpty);
    final schema = _violations(json, 'schema');
    expect(schema, isNotEmpty);
    expect(schema.first['code'], 'missingRequiredField');
    // The finding names the document path to fix, not only the section id,
    // which every entity repeats.
    expect(schema.first['sectionId'], 'DAENT-CLAS');
    expect(
      schema.first['location'],
      'SBP/informationAndDataModel/dataModel/DAENT-ENTI-LST-1/DAENT-CLAS',
    );
    // The instance tier checks every form the document holds (uamtc16), so
    // the same gap is reported there too, at the same form.
    final instance = _violations(json, 'instance');
    expect(instance, isNotEmpty);
    expect(instance.map((v) => v['code']).toSet(), {'missingRequiredField'});
    expect(
      instance.map((v) => v['location']),
      contains(
        'SBP/informationAndDataModel/dataModel/DAENT-ENTI-LST-1/DAENT-CLAS',
      ),
    );
  });

  test('a form preamble holding prose is a warning, never a finding '
      '(SOM §9, preambleProse)', () async {
    // The first entity's DAENT-CLAS form gets a preamble beside its fields:
    // prose, and a comment block that is left out of the warning's text.
    final text = File(_meridian).readAsStringSync().replaceFirstMapped(
      RegExp(r'\n( *)aggregateRoot: \|2-'),
      (m) =>
          '\n${m[1]}content: |2-\n'
          '${m[1]}  The root also owns the order lines.\n'
          '${m[1]}\n'
          '${m[1]}  > ⬆️ **C-1** (agent_spec_author, 2026-12-25T10:00+01:00): '
          'Is it the root?\n'
          '${m[1]}aggregateRoot: |2-',
    );
    final path = _write('preamble_prose.tomspecs.yaml', text);
    final json = await _json([path], exit: 0);
    expect(json['passed'], isTrue);
    expect(
      [
        for (final w in (json['warnings'] as List).cast<Map>())
          if (w['code'] == 'preambleProse' &&
              (w['location'] as String).contains('DAENT-ENTI-LST-1/'))
            w,
      ],
      [
        {
          'code': 'preambleProse',
          'severity': 'warning',
          'location':
              'SBP/informationAndDataModel/dataModel/DAENT-ENTI-LST-1/DAENT-CLAS',
          'message': 'The root also owns the order lines.',
        },
      ],
    );
    final (code, out, err) = await _run([path]);
    expect(code, 0);
    expect(
      err,
      contains(
        'WARNING  [preambleProse] '
        'SBP/informationAndDataModel/dataModel/DAENT-ENTI-LST-1/DAENT-CLAS: '
        'the form says more than its fields: '
        'The root also owns the order lines.',
      ),
    );
    // The sample holds preamble prose elsewhere too; every one is counted.
    expect(
      out,
      matches(RegExp(r'warnings \d+ form preamble\(s\) holding prose')),
    );
  });

  test('instance: a reference to no registry entry fails, which the schema '
      'tier cannot see', () async {
    final text = File(_meridian).readAsStringSync().replaceFirstMapped(
      RegExp(r'(\n( *)boundedContext: \|2-\n\2  )[^\n]*'),
      (m) => '${m[1]}NoSuchContext',
    );
    final json = await _json([_write('bad_ref.tomspecs.yaml', text)], exit: 1);
    expect(_violations(json, 'decode'), isEmpty);
    expect(_violations(json, 'schema'), isEmpty);
    final instance = _violations(json, 'instance');
    expect(instance.single['code'], 'danglingReference');
  });

  test('every root of the model is detected, has its schema, and runs all '
      'three tiers', () async {
    expect(somSpecModel.roots, hasLength(15));
    for (final root in somSpecModel.roots) {
      final text =
          'version: 2\n'
          'document:\n'
          '  ${root.sectionId} ${root.type}:\n'
          '    content: "A ${root.title}."\n';
      final json = await _json([
        _write('${root.sectionId}.tomspecs.yaml', text),
      ]);
      expect(
        (json['root'] as Map)['type'],
        root.type,
        reason: 'root of ${root.sectionId}',
      );
      expect(
        somDocSpecsSchemaIds,
        contains(specSchemaIdFor(root)),
        reason: '${root.type} has no shipped schema',
      );
      expect(json['notRun'], isEmpty, reason: '${root.type}: $json');
      expect(_violations(json, 'decode'), isEmpty, reason: root.type);
    }
  });

  group('fragments', () {
    // The Meridian Blueprint cut into two fragments by top-level section, each
    // a complete *.tomspecs.yaml of the same root — how a document authored in
    // parallel groups is held on disk.
    final tree = buildSomMetaTree(
      somSpecModel,
      rootType: 'D00SolutionBlueprint',
    );
    final whole = SpecDocument.fromFile(_meridian, tree);
    final informationModel = 'SBP/informationAndDataModel';

    String fragment(String name, bool Function(String path) keep) {
      final json = whole.toJson();
      final cut = <String, Object?>{};
      for (final MapEntry(key: store, value: entries) in json.entries) {
        final kept = {
          for (final MapEntry(key: path, value: v)
              in (entries as Map).cast<String, Object?>().entries)
            if (keep(path)) path: v,
        };
        if (kept.isNotEmpty) cut[store] = kept;
      }
      final doc = SpecDocument()..loadJson(cut);
      return _write(
        name,
        SpecDocumentYaml.encode(document: doc, tree: tree, modelVersion: '1.3'),
      );
    }

    bool inModel(String path) =>
        path == informationModel || path.startsWith('$informationModel/');
    final model = fragment('model.tomspecs.yaml', inModel);
    final rest = fragment('rest.tomspecs.yaml', (p) => !inModel(p));

    test(
      'a fragment alone reports references into the other as dangling',
      () async {
        final json = await _json([rest], exit: 1);
        expect(
          _violations(json, 'instance').map((v) => v['code']),
          contains('danglingReference'),
        );
      },
    );

    test('the fragments together are the document: clean, and the assembly '
        'decodes back to it', () async {
      final assembled = p.join(_tmp.path, 'assembled.tomspecs.yaml');
      final json = await _json([
        model,
        rest,
        '--assembled-out',
        assembled,
      ], exit: 0);
      expect(json['passed'], isTrue);
      expect((json['inputs'] as Map)['documents'], [model, rest]);
      expect(SpecDocument.fromFile(assembled, tree).toJson(), whole.toJson());
    });

    test('fragments that both write one place are refused, naming the '
        'place and both fragments', () async {
      final copy = _write(
        'model_again.tomspecs.yaml',
        File(model).readAsStringSync(),
      );
      final json = await _json([model, rest, copy], exit: 1);
      final overlaps = _violations(json, 'decode');
      expect(overlaps, isNotEmpty);
      expect(overlaps.first['code'], 'overlap');
      expect(overlaps.first['message'], contains(model));
      expect(overlaps.first['message'], contains(copy));
      expect(
        [for (final n in json['notRun'] as List) (n as Map)['tier']],
        ['schema', 'instance'],
      );
    });

    test('fragments of two different roots are bad usage', () async {
      final other = _write(
        'other_root.tomspecs.yaml',
        'version: 2\ndocument:\n  CLA D01CurrentLandscapeAssessment:\n'
            '    content: "x"\n',
      );
      final (code, _, err) = await _run([model, other]);
      expect(code, 2);
      expect(err, contains('share its root'));
    });
  });

  group('usage', () {
    test('--root overrides detection; an unknown root is exit 2', () async {
      final json = await _json([_meridian, '--root', 'SBP'], exit: 0);
      expect((json['root'] as Map)['type'], 'D00SolutionBlueprint');
      final (code, _, err) = await _run([_meridian, '--root', 'NOPE']);
      expect(code, 2);
      expect(err, contains('names no root'));
    });

    test('no document, or a missing one, is exit 2', () async {
      expect((await _run([])).$1, 2);
      expect((await _run(['no_such.tomspecs.yaml'])).$1, 2);
    });
  });
}
