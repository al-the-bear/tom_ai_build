// `tomspecs :spec-lint` (SOM §11.1, §11.3): a document's values, in their
// canonical form, checked against the shared Markdown lint rules with MD024
// left out — each finding named by the value's document path and its line in
// the value. Runs markdownlint-cli2 through npx; skipped where npx is absent.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_lint.dart';
import 'package:tom_specs_clitool/src/spec_sync_cli.dart';

const _control = 'SBP/documentControl/content';
const _intro = 'SBP/introductionAndScope/systemDescription/content';
const _scope = 'SBP/introductionAndScope/content';
const _glossary = 'SBP/glossaryAndAbbreviations/content';

final _tree = buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint');

/// The shared rules as the workspace writes them (a subset is enough here).
const _shared = '''
config:
  default: true
  MD013: false
  MD032: false
  MD024:
    siblings_only: true
  MD060:
    style: compact
''';

bool get _hasNpx {
  try {
    return Process.runSync('npx', ['--version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  late Directory tmp;
  late String doc, config;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_lint');
    doc = '${tmp.path}/demo.sbp.tomspecs.yaml';
    config = '${tmp.path}/.markdownlint-cli2.yaml';
    File(config).writeAsStringSync(_shared);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void write(Map<String, String> values) {
    final d = SpecDocument();
    values.forEach(d.setContent);
    File(doc).writeAsStringSync(
      SpecDocumentYaml.encode(
        document: d,
        tree: _tree,
        modelVersion: somSpecModel.modelVersionString,
      ),
    );
  }

  Future<(int, String, String)> run(List<String> args) async {
    final out = StringBuffer(), err = StringBuffer();
    final code = await runSpecLint(args, out: out, err: err);
    return (code, '$out', '$err');
  }

  group('the library', () {
    test(
      'LNT-1: the values, canonical, in path order; blank ones left out',
      () {
        final d = SpecDocument()
          ..setContent(_intro, 'A _term_.')
          ..setContent(_control, 'Clean.')
          ..setContent(_scope, '  ');
        final values = specLintValues(somSpecModel, d);
        expect(
          [for (final v in values) (v.path, v.text)],
          [(_control, 'Clean.'), (_intro, 'A *term*.')],
        );
      },
    );

    test('LNT-2: the config keeps the shared rules, MD024 and MD041 off', () {
      final c = jsonDecode(specLintConfig(_shared)) as Map;
      expect(c['config'], {
        'default': true,
        'MD013': false,
        'MD032': false,
        'MD024': false,
        'MD060': {'style': 'compact'},
        'MD041': false,
      });
    });

    test('LNT-3: an output line names its value, line and rule', () {
      final values = [
        const SpecLintValue(path: 'A/content', text: 'x'),
        const SpecLintValue(path: 'B', field: 'notes', text: 'y'),
      ];
      final f = parseMarkdownlintOutput(
        'markdownlint-cli2 v0.25.0\n'
        'v000002.md:3:1 error MD036/no-emphasis-as-heading Emphasis used '
        'instead of a heading [Context: "Lonely"]\n'
        'v000001.md:1 MD012/no-multiple-blanks Multiple consecutive blank lines\n'
        'Summary: 2 issues',
        values,
      );
      expect(f.map((x) => '$x'), [
        'A/content line 1: MD012/no-multiple-blanks Multiple consecutive '
            'blank lines',
        'B / notes line 3:1: MD036/no-emphasis-as-heading Emphasis used '
            'instead of a heading [Context: "Lonely"]',
      ]);
    });
  });

  group('the command', () {
    test('LNT-4: a finding is reported by its document path; MD024 is off and '
        'a value is checked canonical', () async {
      write({
        _control: 'Clean *text*.',
        _intro: 'Intro.\n\n**Lonely**',
        _scope: '## Same\n\nOne.\n\n## Same\n\nTwo.',
        _glossary: 'A _term_ in the other style.',
      });
      final (code, out, err) = await run([doc, '--config', config]);
      expect(code, 1, reason: err);
      expect(out, contains('$doc: 4 values, 1 finding'));
      expect(
        out,
        contains('FINDING  $_intro line 3: MD036/no-emphasis-as-heading'),
      );
      expect(out, isNot(contains('MD024')));
      expect(out, isNot(contains(_glossary)));
    }, skip: _hasNpx ? null : 'npx is not on the PATH');

    test(
      'LNT-5: a clean document exits 0; --json lists every document',
      () async {
        write({_control: 'Clean *text*.'});
        final (code, out, _) = await run([doc, '--config', config, '--json']);
        expect(code, 0);
        final r = ((jsonDecode(out) as Map)['documents'] as List).single as Map;
        expect(r['values'], 1);
        expect(r['findings'], isEmpty);
      },
      skip: _hasNpx ? null : 'npx is not on the PATH',
    );
  });

  test('LNT-7: a form field is checked after its label, as the rendition '
      'writes it; a later line of it at the start of a line', () async {
    final d = SpecDocument()
      ..setFormField(
        'SBP/documentControl/header/content',
        'project',
        '#0F9ED5 (a colour, never a heading)',
      )
      ..setFormField(
        'SBP/documentControl/header/content',
        'author',
        'A.\n#B line two',
      );
    File(doc).writeAsStringSync(
      SpecDocumentYaml.encode(
        document: d,
        tree: _tree,
        modelVersion: somSpecModel.modelVersionString,
      ),
    );
    final (code, out, err) = await run([doc, '--config', config]);
    expect(code, 1, reason: err);
    expect(
      out,
      contains(
        'FINDING  SBP/documentControl/header/content / author line 2:1: '
        'MD018/no-missing-space-atx',
      ),
    );
    expect(out, isNot(contains('/ project')));
  }, skip: _hasNpx ? null : 'npx is not on the PATH');

  test('LNT-6: usage errors and a markdownlint that does not run', () async {
    write({_control: 'Clean.'});
    expect((await run([])).$1, 2);
    expect((await run(['${tmp.path}/x.md', '--config', config])).$1, 2);
    final (code, _, err) = await run([
      doc,
      '--config',
      config,
      '--markdownlint',
      'no-such-markdownlint-command',
    ]);
    expect(code, 2);
    expect(err, contains('markdownlint-cli2 does not run'));
  });

  test('LNT-8: the shared placeholder markers, line by line; code is not '
      'read', () {
    final m = SpecPlaceholderMarkers();
    expect(
      m.find(
        'Ready.\nLimits TBD and to be Defined.\n'
        'A todo, TODOS and `TODO` are no markers.\n'
        '```\nFIXME in a fence\n```\nLorem Ipsum; the PLACEHOLDER; XXX.',
      ),
      [
        (2, 'TBD'),
        (2, 'to be Defined'),
        (7, 'XXX'),
        (7, 'Lorem Ipsum'),
        (7, 'PLACEHOLDER'),
      ],
    );
    for (final whole in ['n/a', 'N/A', '…', ' - ', '?']) {
      expect(m.find(whole), [(1, whole.trim())], reason: whole);
    }
    expect(m.find('n/a for guests'), isEmpty);
    expect(m.find('placeholders of a message key'), isEmpty);
  });

  test('LNT-9: a project adds markers; an unknown key is refused', () {
    final m = SpecPlaceholderMarkers.parse(
      'words: [WIP]\nphrases: [still open]\nwholeValues: [tbd later]\n',
    );
    expect(m.find('WIP, and wip.'), [(1, 'WIP')]);
    expect(m.find('This is Still Open.'), [(1, 'Still Open')]);
    expect(m.find('TBD later'), [(1, 'TBD later')]);
    // The shared markers stay.
    expect(m.find('TODO'), [(1, 'TODO')]);
    expect(
      () => SpecPlaceholderMarkers.parse('markers: [X]'),
      throwsFormatException,
    );
    expect(
      () => SpecPlaceholderMarkers.parse(
        'exceptions: [{place: a, marker: TODO}]',
      ),
      throwsFormatException,
    );
  });

  test('LNT-11: a reviewed place keeps its placeholder quiet', () {
    final d = SpecDocument()
      ..setContent(_control, 'Tom Deploy is a placeholder.')
      ..setContent(_intro, 'A placeholder, and TBD.');
    final m = SpecPlaceholderMarkers.parse('''
exceptions:
  - place: $_control
    marker: Placeholder
    reason: The product name of a product not built yet.
''');
    expect(
      [for (final p in specPlaceholders(d, m)) '$p'],
      ['$_intro line 1: TBD', '$_intro line 1: placeholder'],
    );
  });

  test('LNT-10: placeholders are warnings by path, of every value; --strict '
      'makes them count; checks/placeholders.yaml adds markers', () async {
    Directory('${tmp.path}/documents').createSync();
    Directory('${tmp.path}/checks').createSync();
    final placed = '${tmp.path}/documents/demo.sbp.tomspecs.yaml';
    final d = SpecDocument()
      ..setContent(_control, 'Clean text, scope TBD.')
      ..setContent(_intro, 'One.\n\nStill WIP here.')
      ..setFormField('SBP/documentControl/header/content', 'project', 'n/a');
    File(placed).writeAsStringSync(
      SpecDocumentYaml.encode(
        document: d,
        tree: _tree,
        modelVersion: somSpecModel.modelVersionString,
      ),
    );
    var (code, out, err) = await run([placed, '--config', config]);
    expect(code, 0, reason: err);
    expect(out, contains('2 placeholders'));
    expect(out, contains('PLACEHOLDER $_control line 1: TBD'));
    expect(
      out,
      contains(
        'PLACEHOLDER SBP/documentControl/header/content / project line 1: n/a',
      ),
    );
    File('${tmp.path}/checks/placeholders.yaml')
        .writeAsStringSync('words: [WIP]\n');
    (code, out, err) = await run([placed, '--config', config, '--strict']);
    expect(code, 1, reason: err);
    expect(out, contains('PLACEHOLDER $_intro line 3: WIP'));
    (code, out, err) = await run([placed, '--config', config, '--json']);
    final r = ((jsonDecode(out) as Map)['documents'] as List).single as Map;
    expect((r['placeholders'] as List).length, 3);
    expect((r['placeholders'] as List).first, {
      'path': _control,
      'field': null,
      'line': 1,
      'marker': 'TBD',
    });
  }, skip: _hasNpx ? null : 'npx is not on the PATH');
}
