#!/usr/bin/env node
/**
 * The table row every Markdown writer emits (SOM §11.4). A port of
 * `tom_som_dart_runtime/test/spec_markdown_table_test.dart`.
 *
 * Build with `tsc`, then run `node dist/tests/spec_markdown_table_test.js`.
 * Exit code 0 == all green.
 */

import { specMarkdownTableRow } from '../src/index';

let _passed = 0;
const _failed: string[] = [];

function _equal(name: string, got: string, want: string): void {
  if (got === want) {
    _passed++;
  } else {
    _failed.push(`${name}: got ${JSON.stringify(got)}, want ${JSON.stringify(want)}`);
  }
}

function main(): number {
  // One space either side of each cell.
  _equal('cells', specMarkdownTableRow(['a', 'b']), '| a | b |');
  // An empty cell is a single space.
  _equal('empty cell', specMarkdownTableRow(['Id', '', 'Note']), '| Id | | Note |');
  _equal('empty cells', specMarkdownTableRow(['', '']), '| | |');
  // A delimiter row in the compact style.
  _equal('delimiter row', specMarkdownTableRow(['---', '---']), '| --- | --- |');
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
