// `tomspecs :spec-normalize` (SOM §11.3, *Markdown inside a value*): the
// one-time normalization pass over a fixture holding every case — one run
// makes the document canonical, a second changes nothing, the worklist
// lists what is left, and a release change mark is kept as written with no
// new one written.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_normalize.dart';
import 'package:tom_specs_clitool/src/spec_sync_cli.dart';

const _control = 'SBP/documentControl/content';
const _intro = 'SBP/introductionAndScope/systemDescription/content';

/// A Solution Blueprint holding every case of the pass.
SpecDocument _fixture() => SpecDocument()
  ..setContent(
    _control,
    'The record.\n\n'
    '_Extrapolated — see iterations/x_notes.md._\n\n'
    '|Name|Type|\n|-|:-:|\n|a|b|\n\n'
    'See [FRE-1](#FRE-1) and https://example.org.\n\n\n'
    '**Security**\n\nTokens expire for the <owner>.\n\n'
    '___check here___ the target is unclear',
  )
  ..setContent(
    _intro,
    'Intro.\n\n**Lonely**\n\n- a list\n\n'
    'A ` x` span and a List<String>.\n\n'
    'Released {++ always ++}{#CHI-ITEM-1} and _kept_.',
  );

final _tree = buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint');

String _yaml(SpecDocument doc) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree,
  modelVersion: somSpecModel.modelVersionString,
);

SpecDocument _read(String path) =>
    SpecDocumentYaml.decode(File(path).readAsStringSync(), _tree).document;

Future<(int, String, String)> _run(List<String> args) async {
  final out = StringBuffer(), err = StringBuffer();
  final code = await runSpecNormalize(args, out: out, err: err);
  return (code, '$out', '$err');
}

void main() {
  late Directory tmp;
  late String doc, md;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_normalize');
    doc = '${tmp.path}/demo.sbp.tomspecs.yaml';
    md = '${tmp.path}/demo.sbp.tomspecs.md';
    File(doc).writeAsStringSync(_yaml(_fixture()));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('NRM-1: one run writes every value canonically, document and '
      'rendition together', () async {
    final (code, out, err) = await _run([doc]);
    expect(code, 1, reason: 'the worklist is not empty: $err');
    expect(out, contains('written'));
    final d = _read(doc);
    expect(
      d.content(_control),
      'The record.\n\n'
      '(<~ iterations/x_notes.md)\n\n'
      '| Name | Type |\n| --- | :---: |\n| a | b |\n\n'
      'See [FRE-1] and <https://example.org>.\n\n'
      '**Security.** Tokens expire for the {owner}.\n\n'
      '{>> check here: the target is unclear <<}',
    );
    expect(
      d.content(_intro),
      'Intro.\n\n**Lonely**\n\n- a list\n\n'
      'A ` x` span and a List<String>.\n\n'
      'Released {++ always ++}{#CHI-ITEM-1} and *kept*.',
    );
    expect(File(md).existsSync(), isTrue, reason: 'the rendition');
    expect(File(md).readAsStringSync(), contains('**Security.** Tokens'));
    // The staged files are gone.
    expect(tmp.listSync().map((f) => f.path.split('/').last).toSet(), {
      'demo.sbp.tomspecs.yaml',
      'demo.sbp.tomspecs.md',
    });
  });

  test('NRM-2: a second run changes nothing', () async {
    await _run([doc]);
    final yaml = File(doc).readAsStringSync();
    final rendition = File(md).readAsStringSync();
    final (code, out, _) = await _run([doc]);
    expect(code, 1, reason: 'the worklist stays');
    expect(out, contains('no change'));
    expect(out, contains('nothing to write'));
    expect(File(doc).readAsStringSync(), yaml);
    expect(File(md).readAsStringSync(), rendition);
  });

  test('NRM-3: the report names every case with its count and place', () async {
    final (_, out, _) = await _run([doc, '--json']);
    final report =
        ((jsonDecode(out) as Map)['documents'] as List).single as Map;
    expect(report['written'], isTrue);
    expect(report['counts'], {
      'provenance': 1,
      'checkHere': 1,
      'table': 1,
      'emphasis': 1,
      'reference': 1,
      'leadIn': 1,
      'placeholder': 1,
      'url': 1,
      'spacing': 0,
      'urlField': 0,
    });
    expect(
      [
        for (final c in (report['changes'] as List).cast<Map>())
          [c['path'], c['cases']],
      ],
      [
        [
          _control,
          ['checkHere', 'table', 'reference', 'leadIn', 'placeholder', 'url'],
        ],
        [
          _intro,
          ['emphasis'],
        ],
      ],
    );
    expect(
      (report['provenance'] as List).single,
      containsPair('value', contains('DOCTL')),
    );
  });

  test('NRM-4: the worklist lists what the normalizer leaves', () async {
    final worklist = '${tmp.path}/work/worklist.md';
    final (code, out, _) = await _run([doc, '--worklist', worklist]);
    expect(code, 1);
    expect(out, contains('WORK     boldLine $_intro line 3: **Lonely**'));
    expect(out, contains('WORK     codeSpanSpaces $_intro line 7'));
    expect(out, contains('WORK     html $_intro line 7'));
    final text = File(worklist).readAsStringSync();
    expect(text, startsWith('# Normalization worklist\n'));
    expect(text, contains('3 items the normalizer leaves'));
    for (final kind in ['boldLine', 'codeSpanSpaces', 'html']) {
      expect(text, contains('### $kind'));
    }
    expect(text, contains('- `$_intro`, line 3: `**Lonely**`'));
  });

  test(
    'NRM-5: a release change mark is kept, no change mark is written',
    () async {
      await _run([doc]);
      final yaml = File(doc).readAsStringSync();
      expect('{#'.allMatches(yaml), hasLength(1));
      expect(yaml, contains('{++ always ++}{#CHI-ITEM-1}'));
      expect(RegExp(r'\{~~|\{--|\{@').hasMatch(yaml), isFalse);
      expect(yaml, isNot(contains('changes:')));
    },
  );

  test('NRM-6: --dry-run writes nothing and exits 1 when it would', () async {
    final before = File(doc).readAsStringSync();
    final (code, out, _) = await _run([doc, '--dry-run']);
    expect(code, 1);
    expect(out, contains('dry run, nothing written'));
    expect(File(doc).readAsStringSync(), before);
    expect(File(md).existsSync(), isFalse);
  });

  test('NRM-7: a canonical document with nothing left exits 0', () async {
    File(doc).writeAsStringSync(
      _yaml(SpecDocument()..setContent(_control, 'All *clean* here.')),
    );
    final (code, out, _) = await _run([doc]);
    expect(code, 0);
    expect(out, contains('no change; worklist 0; nothing to write'));
  });

  test('NRM-8: usage errors', () async {
    expect((await _run([])).$1, 2);
    expect((await _run(['${tmp.path}/nope.tomspecs.yaml'])).$1, 2);
    expect((await _run(['${tmp.path}/x.md'])).$1, 2);
  });

  test('NRM-9: a document that does not decode is refused, naming the '
      'file, not thrown', () async {
    File(doc).writeAsStringSync(
      File(doc).readAsStringSync().replaceFirst(
        'DOCTL documentControl:',
        'NOPE noSuchMember:',
      ),
    );
    final (code, out, err) = await _run([doc, '--json']);
    expect(code, 2);
    expect(err, contains('refused: $doc does not decode'));
    expect(err, contains('NOPE noSuchMember'));
    final refused = (jsonDecode(out) as Map)['refused'] as Map;
    expect(refused['code'], 'decode');
    expect(refused['file'], doc);
  });

  test('NRM-10: a url field stored as an autolink is unwrapped, never '
      'normalized as Markdown', () {
    const iser =
        'SBP/solutionArchitectureAndTechnology/technicalFramework/'
        'basicRequirements/designPatternsAndStandards/ISE-INDU-LST-1/ISER';
    final d = SpecDocument()
      ..setFormField(iser, 'referenceUrl', '<https://semver.org/a_b_>')
      ..setFormField(iser, 'standardBody', 'semver.org');
    final r = normalizeSpecDocument(somSpecModel, d);
    expect(
      r.document.formField(iser, 'referenceUrl'),
      'https://semver.org/a_b_',
    );
    expect(r.counts['urlField'], 1);
    expect(r.changes.single.cases, ['urlField']);
    // Already bare: nothing to do, and never Markdown (`_b_` stays).
    final again = normalizeSpecDocument(somSpecModel, r.document);
    expect(again.changes, isEmpty);
  });

  test(
    'NRM-11: a schematic URL is not autolinked and goes to the worklist',
    () async {
      File(doc).writeAsStringSync(
        _yaml(
          SpecDocument()..setContent(_control, 'Open https://…/t/<slug> now.'),
        ),
      );
      final (code, out, _) = await _run([doc]);
      expect(code, 1);
      expect(_read(doc).content(_control), 'Open https://…/t/{slug} now.');
      expect(out, contains('WORK     schematicUrl $_control line 1'));
    },
  );

  group('specCheckHereMarks', () {
    test('the flag with its reason, without one, and in code', () {
      expect(
        specCheckHereMarks('___check here___ the target\nnext'),
        '{>> check here: the target <<}\nnext',
      );
      expect(specCheckHereMarks('A ___check here___'), 'A {>> check here <<}');
      expect(
        specCheckHereMarks('```\n___check here___ x\n```'),
        '```\n___check here___ x\n```',
      );
    });
  });
}
