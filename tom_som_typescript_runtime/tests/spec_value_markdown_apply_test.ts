#!/usr/bin/env node
/**
 * Where the canonical form of value Markdown applies (SOM §11.3, *Markdown
 * inside a value*): reading a rendition, writing a value through the editor
 * and the review tools, and every check that decides whether a value changed
 * — a reformatting is never an edit, a change mark or a round's change. The
 * TypeScript port of the Dart reference `spec_value_markdown_apply_test.dart`;
 * the rendition tier itself is `value_markdown_cases.json` (`renditionCases`).
 *
 * Build with `tsc`, then run `node dist/tests/spec_value_markdown_apply_test.js`.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecChangeContext,
  SpecChangeWriter,
  SpecDocument,
  SpecDocumentMarkdown,
  SpecEditor,
  SpecModel,
  SpecReflection,
  SpecReviewAnnotations,
  buildSomMetaTree,
  changeMarkText,
  compareSpecVersions,
  specCanonicalValues,
  specValueIsMarkdown,
  specValueIsUrl,
  roundEnd,
} from '../src/index';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CORPUS = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance', 'corpus'));

const demo = SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_CORPUS, 'model.meta.json'), 'utf8')));
const releaseModel = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_CORPUS, 'release.meta.json'), 'utf8')),
);
const AT = '2027-03-01T10:00+01:00';

function load(name: string, rootType: string): SpecDocument {
  return SpecDocument.fromYaml(
    fs.readFileSync(path.join(_CORPUS, 'release', name), 'utf8'),
    buildSomMetaTree(releaseModel, rootType),
  );
}

let _passed = 0;
const _failed: string[] = [];

function _eq(name: string, actual: unknown, expected: unknown): void {
  if (actual === expected) {
    _passed += 1;
  } else {
    _failed.push(`${name}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
}

// Reading a rendition.
{
  const doc = new SpecDocument();
  doc.setContent('DEMO/SUM', '_x_ at https://a.b');
  doc.setFormField('DEMO/DET', 'contact', '__desk__');
  doc.setFormField('DEMO/DET', 'pattern', '^a_b_$');
  const codec = new SpecDocumentMarkdown(demo, doc);
  const r = codec.parse(codec.exportRoot(demo.roots[0]));
  _eq('read: content', r.content['DEMO/SUM'], '*x* at <https://a.b>');
  _eq('read: a String field', r.forms['DEMO/DET'].contact, '**desk**');
  _eq('read: a code field', r.forms['DEMO/DET'].pattern, '^a_b_$');
}
{
  const doc = new SpecDocument();
  doc.setContent('DEMO/SUM', 'See [DET] and [NOPE].');
  doc.setFormField('DEMO/DET', 'owner', 'Bob');
  const codec = new SpecDocumentMarkdown(demo, doc);
  const md = codec.exportRoot(demo.roots[0]);
  _eq('[ID] rendered as a link', md.includes('See [DET](#DET) and [NOPE].'), true);
  _eq('[ID] read back', codec.parse(md).content['DEMO/SUM'], 'See [DET] and [NOPE].');
}

{
  const doc = new SpecDocument();
  doc.setContent('DEMO/DET', 'Captured _today_.');
  doc.setFormField('DEMO/DET', 'owner', 'Bob');
  const reflection = new SpecReflection(demo);
  _eq('preamble: Markdown', specValueIsMarkdown(reflection, 'DEMO/DET'), true);
  _eq('a typed scalar: not', specValueIsMarkdown(reflection, 'DEMO/CNT'), false);
  const codec = new SpecDocumentMarkdown(demo, doc);
  _eq('preamble: read back', codec.parse(codec.exportRoot(demo.roots[0])).content['DEMO/DET'], 'Captured *today*.');
  const canonical = specCanonicalValues(demo, doc);
  _eq('specCanonicalValues: preamble', canonical.content('DEMO/DET'), 'Captured *today*.');
  _eq('specCanonicalValues: a copy', doc.content('DEMO/DET'), 'Captured _today_.');
}
// A url field: no Markdown, stored bare, written as an autolink.
{
  const reflection = new SpecReflection(demo);
  _eq('url: no Markdown', specValueIsMarkdown(reflection, 'DEMO/DET', 'site'), false);
  _eq('url: a url field', specValueIsUrl(reflection, 'DEMO/DET', 'site'), true);
  _eq('url: a String field is none', specValueIsUrl(reflection, 'DEMO/DET', 'contact'), false);
  const doc = new SpecDocument();
  doc.setFormField('DEMO/DET', 'owner', 'Bob');
  doc.setFormField('DEMO/DET', 'site', '<https://a.org/x_y_>');
  _eq('url: specCanonicalValues', specCanonicalValues(demo, doc).formField('DEMO/DET', 'site'), 'https://a.org/x_y_');
  const codec = new SpecDocumentMarkdown(demo, doc);
  const md = codec.exportRoot(demo.roots[0]);
  _eq('url: written as an autolink', md.includes('| Site | <https://a.org/x_y_> |'), true);
  _eq('url: read back bare', codec.parse(md).forms['DEMO/DET'].site, 'https://a.org/x_y_');
}

// Writing a value.
{
  const doc = new SpecDocument();
  const editor = new SpecEditor(doc, new SpecReflection(demo));
  editor.setValue('DEMO/SUM', '_x_\n\n\ny');
  editor.setFormValue('DEMO/DET', 'contact', '<owner> desk');
  editor.setFormValue('DEMO/DET', 'pattern', '^a_b_$');
  _eq('editor: content', doc.content('DEMO/SUM'), '*x*\n\ny');
  _eq('editor: a String field', doc.formField('DEMO/DET', 'contact'), '{owner} desk');
  _eq('editor: a code field', doc.formField('DEMO/DET', 'pattern'), '^a_b_$');
}
// The editor stores a url field bare, never as Markdown.
{
  const doc = new SpecDocument();
  const editor = new SpecEditor(doc, new SpecReflection(demo));
  editor.setFormValue('DEMO/DET', 'site', '<https://a.org/x_y_>');
  _eq('editor: a url field unwrapped', doc.formField('DEMO/DET', 'site'), 'https://a.org/x_y_');
  editor.setFormValue('DEMO/DET', 'site', 'https://a.org/_x_');
  _eq('editor: a url field never Markdown', doc.formField('DEMO/DET', 'site'), 'https://a.org/_x_');
}
{
  const doc = new SpecDocument();
  doc.setContent('DEMO/SUM', 'Tokens _expire_.');
  const api = new SpecReviewAnnotations(doc, { model: demo });
  const r = api.setMarked({ path: 'DEMO/SUM', text: 'Tokens *expire*.', author: 'bob', at: AT });
  _eq('setMarked: a reformatting is no change mark', r.text, 'Tokens *expire*.');
  _eq('setMarked: stored canonical', doc.content('DEMO/SUM'), 'Tokens *expire*.');
  const edit = api.setMarked({ path: 'DEMO/SUM', text: 'Tokens _expire_ soon.', author: 'bob', at: AT });
  _eq('setMarked: an edit', edit.text, `Tokens {~~ *expire*. ~> *expire* soon. ~~}{@bob ${AT}}`);
}
{
  const doc = new SpecDocument();
  doc.setContent('DEMO/SUM', 'Tokens _expire_.');
  const r = new SpecReviewAnnotations(doc).setMarked({
    path: 'DEMO/SUM',
    text: 'Tokens *expire*.',
    author: 'bob',
    at: AT,
  });
  _eq('setMarked without the model marks as written', r.text.includes('{~~'), true);
}
{
  const doc = new SpecDocument();
  doc.setContent('DEMO/SUM', 'Tokens *expire*.');
  const r = new SpecReviewAnnotations(doc, { model: demo }).markAgainst({
    path: 'DEMO/SUM',
    earlier: 'Tokens _expire_.',
    author: 'bob',
    at: AT,
  });
  _eq('markAgainst: a reformatting is no change mark', r.text, 'Tokens *expire*.');
}

// A release in work.
const writer = (d: SpecDocument): SpecChangeWriter =>
  new SpecChangeWriter(d, new SpecChangeContext(['CHI-ITEM-3'], { author: 'alice', at: AT }), {
    model: demo,
  });
{
  const r = changeMarkText('A _b_ c.', 'A *b* c.', { changeItems: ['CHI-ITEM-1'], canonical: true });
  _eq('changeMarkText(canonical): no change', r.changed, false);
  _eq('changeMarkText(canonical): kept', r.text, 'A _b_ c.');
  _eq(
    'changeMarkText: as written',
    changeMarkText('A _b_ c.', 'A *b* c.', { changeItems: ['CHI-ITEM-1'] }).changed,
    true,
  );
}
{
  const doc = new SpecDocument();
  doc.setContent('DEMO/SUM', 'See https://a.b.');
  const w = writer(doc);
  _eq('writer: a reformatting', w.setContent('DEMO/SUM', 'See <https://a.b>.').changed, false);
  _eq('writer: kept', doc.content('DEMO/SUM'), 'See https://a.b.');
  _eq('writer: no change id', doc.changes('DEMO/SUM'), null);
  _eq('writer: an edit', w.setContent('DEMO/SUM', 'See <https://a.b> now.').changed, true);
  _eq('writer: marked', (doc.content('DEMO/SUM') ?? '').includes('{#CHI-ITEM-3}'), true);
}
{
  const doc = new SpecDocument();
  doc.setFormField('DEMO/DET', 'pattern', '^a_b_$');
  _eq('writer: a code field as written', writer(doc).setFormField('DEMO/DET', 'pattern', '^a*b*$').changed, true);
}

// The version compare and the section history.
{
  const from = new SpecDocument();
  from.setContent('DEMO/SUM', '_x_ and y');
  const same = new SpecDocument();
  same.setContent('DEMO/SUM', '*x* and y');
  const other = new SpecDocument();
  other.setContent('DEMO/SUM', '*x* and z');
  _eq('compare: a reformatting', compareSpecVersions(from, same, { model: demo }).changes.length, 0);
  _eq('compare: an edit', compareSpecVersions(from, other, { model: demo }).changes.length, 1);
  _eq('compare: without the model', compareSpecVersions(from, same).changes.length, 1);
}
{
  const sbp = load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');
  const prm = load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement');
  sbp.setContent('SBP/content', 'The _tenant_ blueprint at https://a.b.');
  const to = new SpecDocument();
  to.loadJson(sbp.toJson());
  to.setContent('SBP/content', 'The *tenant* blueprint at <https://a.b>.');
  const result = roundEnd(releaseModel, {
    prm,
    from: new Map([['a.sbp.tomspecs.yaml', sbp]]),
    to: new Map([['a.sbp.tomspecs.yaml', to]]),
    round: 'round-1',
    fromCommit: '11111111a',
    toCommit: '22222222a',
  });
  _eq('round end: no change', result.changes.length, 0);
  _eq('round end: no section', result.sections.length, 0);
}

if (_failed.length === 0) {
  console.log(`spec_value_markdown_apply_test: all ${_passed} checks passed.`);
  process.exit(0);
} else {
  console.error(`spec_value_markdown_apply_test: ${_failed.length} FAILED (of ${_passed + _failed.length}):`);
  for (const f of _failed) {
    console.error(`  - ${f}`);
  }
  process.exit(1);
}
