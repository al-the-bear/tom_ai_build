// Where the canonical form of value Markdown applies (SOM §11.3, *Markdown
// inside a value*): reading a rendition, writing a value through the editor
// and the review tools, and every check that decides whether a value
// changed — a reformatting is never an edit, a change mark or a round's
// change. The rendition tier itself is `value_markdown_cases.json`
// (`renditionCases`).
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

final SpecModel _demo = SpecModel.fromJson(
  jsonDecode(File('test/fixtures/corpus/model.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

const _release = 'test/fixtures/release';

final SpecModel _releaseModel = SpecModel.fromJson(
  jsonDecode(File('$_release/release.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

SpecDocument _load(String name, String rootType) => SpecDocument.fromYaml(
  File('$_release/$name').readAsStringSync(),
  buildSomMetaTree(_releaseModel, rootType: rootType),
);

const _at = '2027-03-01T10:00+01:00';

void main() {
  group('reading a rendition', () {
    test('stages Markdown values canonically, a code field as written', () {
      final doc = SpecDocument()
        ..setContent('DEMO/SUM', '_x_ at https://a.b')
        ..setFormField('DEMO/DET', 'contact', '__desk__')
        ..setFormField('DEMO/DET', 'pattern', r'^a_b_$');
      final codec = SpecDocumentMarkdown(_demo, doc);
      final r = codec.parse(codec.exportRoot(_demo.roots.first));
      expect(r.content['DEMO/SUM'], '*x* at <https://a.b>');
      expect(r.forms['DEMO/DET']!['contact'], '**desk**');
      expect(r.forms['DEMO/DET']!['pattern'], r'^a_b_$');
    });

    test('a form preamble is Markdown too; specCanonicalValues agrees', () {
      final doc = SpecDocument()
        ..setContent('DEMO/DET', 'Captured _today_.')
        ..setFormField('DEMO/DET', 'owner', 'Bob');
      final reflection = SpecReflection(_demo);
      expect(specValueIsMarkdown(reflection, 'DEMO/DET'), isTrue);
      expect(specValueIsMarkdown(reflection, 'DEMO/CNT'), isFalse);
      final codec = SpecDocumentMarkdown(_demo, doc);
      final r = codec.parse(codec.exportRoot(_demo.roots.first));
      expect(r.content['DEMO/DET'], 'Captured *today*.');
      final canonical = specCanonicalValues(_demo, doc);
      expect(canonical.content('DEMO/DET'), 'Captured *today*.');
      expect(canonical.formField('DEMO/DET', 'owner'), 'Bob');
      expect(doc.content('DEMO/DET'), 'Captured _today_.', reason: 'a copy');
    });

    test('a url field: no Markdown, stored bare, written as an autolink', () {
      final reflection = SpecReflection(_demo);
      expect(specValueIsMarkdown(reflection, 'DEMO/DET', 'site'), isFalse);
      expect(specValueIsUrl(reflection, 'DEMO/DET', 'site'), isTrue);
      expect(specValueIsUrl(reflection, 'DEMO/DET', 'contact'), isFalse);
      final doc = SpecDocument()
        ..setFormField('DEMO/DET', 'owner', 'Bob')
        ..setFormField('DEMO/DET', 'site', '<https://a.org/x_y_>');
      expect(
        specCanonicalValues(_demo, doc).formField('DEMO/DET', 'site'),
        'https://a.org/x_y_',
      );
      final codec = SpecDocumentMarkdown(_demo, doc);
      final md = codec.exportRoot(_demo.roots.first);
      expect(md, contains('| Site | <https://a.org/x_y_> |'));
      expect(codec.parse(md).forms['DEMO/DET']!['site'], 'https://a.org/x_y_');
    });

    test('a stored [ID] is written as a link to its heading and read back', () {
      final doc = SpecDocument()
        ..setContent('DEMO/SUM', 'See [DET] and [NOPE].')
        ..setFormField('DEMO/DET', 'owner', 'Bob');
      final codec = SpecDocumentMarkdown(_demo, doc);
      final md = codec.exportRoot(_demo.roots.first);
      expect(md, contains('See [DET](#DET) and [NOPE].'));
      expect(codec.parse(md).content['DEMO/SUM'], 'See [DET] and [NOPE].');
    });
  });

  group('writing a value', () {
    test('the editor stores a Markdown value canonically', () {
      final doc = SpecDocument();
      final editor = SpecEditor(doc, SpecReflection(_demo));
      editor.setValue('DEMO/SUM', '_x_\n\n\ny');
      editor.setFormValue('DEMO/DET', 'contact', '<owner> desk');
      editor.setFormValue('DEMO/DET', 'pattern', r'^a_b_$');
      expect(doc.content('DEMO/SUM'), '*x*\n\ny');
      expect(doc.formField('DEMO/DET', 'contact'), '{owner} desk');
      expect(doc.formField('DEMO/DET', 'pattern'), r'^a_b_$');
    });

    test('the editor stores a url field bare, never as Markdown', () {
      final doc = SpecDocument();
      final editor = SpecEditor(doc, SpecReflection(_demo));
      editor.setFormValue('DEMO/DET', 'site', '<https://a.org/x_y_>');
      expect(doc.formField('DEMO/DET', 'site'), 'https://a.org/x_y_');
      editor.setFormValue('DEMO/DET', 'site', 'https://a.org/_x_');
      expect(doc.formField('DEMO/DET', 'site'), 'https://a.org/_x_');
    });

    test('setMarked with the model: a reformatting is no change mark', () {
      final doc = SpecDocument()..setContent('DEMO/SUM', 'Tokens _expire_.');
      final api = SpecReviewAnnotations(doc, model: _demo);
      final r = api.setMarked(
        path: 'DEMO/SUM',
        text: 'Tokens *expire*.',
        author: 'bob',
        at: _at,
      );
      expect(r.text, 'Tokens *expire*.');
      expect(doc.content('DEMO/SUM'), 'Tokens *expire*.');
      final edit = api.setMarked(
        path: 'DEMO/SUM',
        text: 'Tokens _expire_ soon.',
        author: 'bob',
        at: _at,
      );
      // The edit is marked against the value's canonical form: the change
      // holds the added word and never the emphasis written with `_`.
      expect(
        edit.text,
        'Tokens {~~ *expire*. ~> *expire* soon. ~~}{@bob $_at}',
      );
    });

    test('setMarked without the model marks the text as written', () {
      final doc = SpecDocument()..setContent('DEMO/SUM', 'Tokens _expire_.');
      final r = SpecReviewAnnotations(doc).setMarked(
        path: 'DEMO/SUM',
        text: 'Tokens *expire*.',
        author: 'bob',
        at: _at,
      );
      expect(r.text, contains('{~~'));
    });

    test('markAgainst with the model: a reformatting is no change mark', () {
      final doc = SpecDocument()..setContent('DEMO/SUM', 'Tokens *expire*.');
      final r = SpecReviewAnnotations(doc, model: _demo).markAgainst(
        path: 'DEMO/SUM',
        earlier: 'Tokens _expire_.',
        author: 'bob',
        at: _at,
      );
      expect(r.text, 'Tokens *expire*.');
    });
  });

  group('a release in work', () {
    SpecChangeWriter writer(SpecDocument d) => SpecChangeWriter(
      d,
      const SpecChangeContext(['CHI-ITEM-3'], author: 'alice', at: _at),
      model: _demo,
    );

    test('changeMarkText(canonical): a reformatting is no change', () {
      final r = changeMarkText(
        'A _b_ c.',
        'A *b* c.',
        changeItems: const ['CHI-ITEM-1'],
        canonical: true,
      );
      expect(r.changed, isFalse);
      expect(r.text, 'A _b_ c.');
      expect(
        changeMarkText(
          'A _b_ c.',
          'A *b* c.',
          changeItems: const ['CHI-ITEM-1'],
        ).changed,
        isTrue,
        reason: 'a value that is no Markdown compares as written',
      );
    });

    test('the change writer: a reformatting is no change, an edit is', () {
      final doc = SpecDocument()..setContent('DEMO/SUM', 'See https://a.b.');
      final w = writer(doc);
      final same = w.setContent('DEMO/SUM', 'See <https://a.b>.');
      expect(same.changed, isFalse);
      expect(doc.content('DEMO/SUM'), 'See https://a.b.');
      expect(doc.changes('DEMO/SUM'), isNull);
      final edit = w.setContent('DEMO/SUM', 'See <https://a.b> now.');
      expect(edit.changed, isTrue);
      expect(doc.content('DEMO/SUM'), contains('{#CHI-ITEM-3}'));
    });

    test('the change writer of a code field compares as written', () {
      final doc = SpecDocument()
        ..setFormField('DEMO/DET', 'pattern', r'^a_b_$');
      final r = writer(doc).setFormField('DEMO/DET', 'pattern', r'^a*b*$');
      expect(r.changed, isTrue);
    });
  });

  group('the version compare and the section history', () {
    test('compareSpecVersions: a reformatting is no change', () {
      final from = SpecDocument()..setContent('DEMO/SUM', '_x_ and y');
      final same = SpecDocument()..setContent('DEMO/SUM', '*x* and y');
      final other = SpecDocument()..setContent('DEMO/SUM', '*x* and z');
      expect(compareSpecVersions(from, same, model: _demo).changes, isEmpty);
      expect(
        compareSpecVersions(from, other, model: _demo).changes,
        hasLength(1),
      );
      expect(
        compareSpecVersions(from, same).changes,
        hasLength(1),
        reason: 'without the model every value compares as written',
      );
    });

    test('a round that only reformats a value has no change', () {
      final sbp = _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');
      final prm = _load(
        'release.prm.tomspecs.yaml',
        'D14ProductReleaseManagement',
      );
      sbp.setContent('SBP/content', 'The _tenant_ blueprint at https://a.b.');
      final to = SpecDocument()..loadJson(sbp.toJson());
      to.setContent('SBP/content', 'The *tenant* blueprint at <https://a.b>.');
      final result = roundEnd(
        _releaseModel,
        prm: prm,
        from: {'a.sbp.tomspecs.yaml': sbp},
        to: {'a.sbp.tomspecs.yaml': to},
        round: 'round-1',
        fromCommit: '11111111a',
        toCommit: '22222222a',
      );
      expect(result.changes, isEmpty);
      expect(result.sections, isEmpty);
    });
  });
}
