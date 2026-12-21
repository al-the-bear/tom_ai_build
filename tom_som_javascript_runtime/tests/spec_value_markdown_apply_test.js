#!/usr/bin/env node
'use strict';

/**
 * Where the canonical form of value Markdown applies (SOM §11.3, *Markdown
 * inside a value*): reading a rendition, writing a value through the editor
 * and the review tools — a reformatting is never an edit or a change mark. A
 * port of the Dart reference `spec_value_markdown_apply_test.dart` (through
 * its TypeScript twin), the parts this runtime has: it has no release change
 * marks, version compare or round end. The rendition tier itself is
 * `value_markdown_cases.json` (`renditionCases`).
 *
 * Run with: `node tests/spec_value_markdown_apply_test.js`. Exit code 0 == green.
 */

const fs = require('node:fs');
const path = require('node:path');

const {
  SpecDocument,
  SpecDocumentMarkdown,
  SpecEditor,
  SpecModel,
  SpecReflection,
  SpecReviewAnnotations,
  specCanonicalValues,
  specValueIsMarkdown,
  specValueIsUrl,
} = require('../tom_som_runtime');

const _CORPUS = path.normalize(path.join(__dirname, '..', '..', 'tom_som_conformance', 'corpus'));

const demo = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_CORPUS, 'model.meta.json'), 'utf8')),
);
const AT = '2027-03-01T10:00+01:00';

let _passed = 0;
const _failed = [];

function _eq(name, actual, expected) {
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

// A form's preamble is Markdown; a typed scalar is not.
{
  const doc = new SpecDocument();
  doc.setContent('DEMO/DET', 'Captured _today_.');
  doc.setFormField('DEMO/DET', 'owner', 'Bob');
  const reflection = new SpecReflection(demo);
  _eq('preamble: Markdown', specValueIsMarkdown(reflection, 'DEMO/DET'), true);
  _eq('a typed scalar: not', specValueIsMarkdown(reflection, 'DEMO/CNT'), false);
  const codec = new SpecDocumentMarkdown(demo, doc);
  _eq(
    'preamble: read back',
    codec.parse(codec.exportRoot(demo.roots[0])).content['DEMO/DET'],
    'Captured *today*.',
  );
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
  const edit = api.setMarked({
    path: 'DEMO/SUM',
    text: 'Tokens _expire_ soon.',
    author: 'bob',
    at: AT,
  });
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

function main() {
  const total = _passed + _failed.length;
  if (_failed.length > 0) {
    process.stdout.write(`FAIL: ${_failed.length}/${total} checks failed\n`);
    for (const f of _failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${total} checks passed\n`);
  return 0;
}

process.exit(main());
