'use strict';

/**
 * `markChangeText` for a stretch inside a line (SOM §11.9.3), the line's text
 * around it given — a port of the stretch group of the Dart reference's
 * `test/mark_change_text_test.dart`. Its marks are checked in the line, and it
 * is never marked with whole-line marks (track changes mark the reviewer's
 * stretch after another author's mark).
 */

const { test } = require('node:test');
const assert = require('node:assert');

const { applyInlineMarksText, markChangeText } = require('../tom_som_runtime/index.js');

const alice = '{++ on kiosks ++}{@alice 2026-12-17T10:00+01:00}';

const show = (v) => `'${v.replace(/\t/g, '\\t').replace(/\n/g, '\\n')}'`;

test("words typed after another author's mark, before `…`", () => {
  const r = markChangeText('…', ' only…', { before: `Shown ${alice}` });
  assert.strictEqual(r.exact, true);
  assert.ok(!r.text.includes('\n'));
  const line = `Shown ${alice}${r.text}`;
  assert.strictEqual(applyInlineMarksText(line, { accept: true }), 'Shown on kiosks only…');
  assert.strictEqual(applyInlineMarksText(line, { accept: false }), 'Shown …');
});

test('a whole value keeps its whole-line marks', () => {
  assert.strictEqual(markChangeText('…', ' only…').text, '{-- … --}\n {++ only… ++}');
});

// Lines as an edit leaves them: single spaces, none at a line's ends or before
// closing punctuation, words not glued together. A stretch at the start of a
// line (nothing before it) that gains white space in front is left out: no
// mark inside a line can hold white space a line starts with.
test('every embedded stretch round-trips in its line and adds no line', () => {
  const befores = ['X ', 'X', `Shown ${alice}`, 'A {-- gone --} b ', ''];
  const afters = ['', ' next.', '.', ' {++ more ++} end'];
  const olds = ['…', 'foo bar', '— so', '"quoted"', '. Next', 'x', ''];
  const odd = (l) =>
    l.includes('  ') ||
    l !== l.trim() ||
    / [.,;:!?)\]]/.test(l) ||
    /(only|more)[A-Za-z"]|[A-Za-z"](only|and)/.test(l);
  let count = 0;
  for (const before of befores) {
    for (const after of afters) {
      if (before === '' && after === '') continue; // a whole line
      for (const oldValue of olds) {
        const news = new Set([
          ` only${oldValue}`,
          `only ${oldValue}`,
          `${oldValue} only`,
          `${oldValue} and more`,
          'only',
          ` and more${oldValue}`,
        ]);
        for (const newValue of news) {
          if (newValue === oldValue) continue;
          if (before === '' && newValue.startsWith(' ')) continue;
          const oldLine = `${before}${oldValue}${after}`;
          const newLine = `${before}${newValue}${after}`;
          const plainOld = applyInlineMarksText(oldLine, { accept: false });
          const plainNew = applyInlineMarksText(newLine, { accept: true });
          if ([oldLine, newLine, plainOld, plainNew].some(odd)) continue;
          const r = markChangeText(oldValue, newValue, { before, after });
          const what =
            `${show(before)} + ${show(oldValue)} -> ` +
            `${show(newValue)} + ${show(after)}: ${show(r.text)}`;
          assert.strictEqual(r.exact, true, what);
          assert.ok(!r.text.includes('\n'), what);
          const line = `${before}${r.text}${after}`;
          assert.strictEqual(applyInlineMarksText(line, { accept: true }), plainNew, what);
          assert.strictEqual(applyInlineMarksText(line, { accept: false }), plainOld, what);
          count++;
        }
      }
    }
  }
  assert.strictEqual(count, 438);
});
