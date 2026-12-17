#!/usr/bin/env node
/**
 * markChangeText against a value that is white space alone (SOM §11.9.3),
 * and before leading punctuation — the TypeScript port of the Dart reference `mark_change_text_test.dart`.
 *
 * A line holding nothing but a mark is a whole line: rejecting an insertion
 * there (or accepting a deletion) removes the line, spaces and all, so the
 * white-space side comes back empty. Such a change is still one mark, its
 * white space outside it, and it counts as exact: a value of white space
 * alone reads as empty.
 *
 * Build with `tsc`, then run `node dist/tests/mark_change_text_test.js`.
 */

import { applyInlineMarksText, markChangeText } from '../src/index';

let _passed = 0;
const _failed: string[] = [];

function _eq(name: string, actual: unknown, expected: unknown): void {
  if (actual === expected) {
    _passed += 1;
  } else {
    _failed.push(
      `${name}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`,
    );
  }
}

/** White space alone reads as empty; any other value as written. */
function _blankOr(v: string): string {
  return v.trim().length === 0 ? '' : v;
}

const cases: Array<[string, string, string]> = [
  [' ', ' each', ' {++ each ++}'],
  [' ', ' eachone ', ' {++ eachone ++} '],
  [' each ', ' ', ' {-- each --} '],
  ['\t', '\tb', '\t{++ b ++}'],
  ['', ' each', ' {++ each ++}'],
];

for (const [oldValue, newValue, marked] of cases) {
  const name = `${JSON.stringify(oldValue)} -> ${JSON.stringify(newValue)}`;
  const r = markChangeText(oldValue, newValue);
  _eq(`${name}: text`, r.text, marked);
  _eq(`${name}: exact`, r.exact, true);
  _eq(
    `${name}: accept`,
    _blankOr(applyInlineMarksText(r.text, { accept: true })),
    _blankOr(newValue),
  );
  _eq(
    `${name}: reject`,
    _blankOr(applyInlineMarksText(r.text, { accept: false })),
    _blankOr(oldValue),
  );
}

{
  const r = markChangeText('a ', 'a b ');
  _eq('a change inside a line: text', r.text, 'a {++ b ++} ');
  _eq('a change inside a line: exact', r.exact, true);
  _eq(
    'a change inside a line: accept',
    applyInlineMarksText(r.text, { accept: true }),
    'a b ',
  );
  _eq(
    'a change inside a line: reject',
    applyInlineMarksText(r.text, { accept: false }),
    'a ',
  );
}

// An old text that starts with punctuation, words inserted in front of it:
// marking whole words cannot round-trip (` only.` against `.`), so the
// punctuation is split off and only the inserted words are marked. A line
// break in neither text is never written: the value may be a stretch inside
// a line (track changes mark the text after another author's mark).
const punctuationCases: Array<[string, string, string]> = [
  ['. Next', ' only. Next', ' {++ only ++}. Next'],
  ['.\nA line.', ' only.\nA line.', ' {++ only ++}.\nA line.'],
  // Whole words round-trip here, so they stay the mark.
  ['x. Next', 'x only. Next', '{~~ x. ~> x only. ~~} Next'],
];

for (const [oldValue, newValue, marked] of punctuationCases) {
  const name = `${JSON.stringify(oldValue)} -> ${JSON.stringify(newValue)}`;
  const r = markChangeText(oldValue, newValue);
  _eq(`${name}: text`, r.text, marked);
  _eq(`${name}: exact`, r.exact, true);
  _eq(`${name}: accept`, applyInlineMarksText(r.text, { accept: true }), newValue);
  _eq(`${name}: reject`, applyInlineMarksText(r.text, { accept: false }), oldValue);
}

// Closing punctuation as the tidy rules know it (`.,;:!?)]`): a space before
// it goes when the mark in front is rejected.
{
  const leads = ['.', ',', ';', ':', '!', '?', ')', ']', '."', '.)'];
  const inserted = [' only', ' and more', 'x', ' (see)', ' — so'];
  const tails = ['', ' Next', ' Next.', '\nA line.', ' a b c.'];
  const lines = (v: string): number => v.split('\n').length - 1;
  let count = 0;
  for (const lead of leads) {
    for (const ins of inserted) {
      for (const tail of tails) {
        const oldValue = `${lead}${tail}`;
        for (const newValue of [`${ins}${lead}${tail}`, `${lead}${ins}${tail}`]) {
          const r = markChangeText(oldValue, newValue);
          const name = `${JSON.stringify(oldValue)} -> ${JSON.stringify(newValue)}`;
          _eq(`${name}: exact`, r.exact, true);
          _eq(`${name}: accept`, applyInlineMarksText(r.text, { accept: true }), newValue);
          _eq(`${name}: reject`, applyInlineMarksText(r.text, { accept: false }), oldValue);
          _eq(`${name}: lines of ${JSON.stringify(r.text)}`, lines(r.text), lines(newValue));
          count++;
        }
      }
    }
  }
  _eq('punctuation-led cases', count, 500);
}

if (_failed.length === 0) {
  console.log(`mark_change_text_test: all ${_passed} checks passed.`);
  process.exit(0);
} else {
  console.error(
    `mark_change_text_test: ${_failed.length} FAILED ` +
      `(of ${_passed + _failed.length}):`,
  );
  for (const f of _failed) {
    console.error(`  - ${f}`);
  }
  process.exit(1);
}
