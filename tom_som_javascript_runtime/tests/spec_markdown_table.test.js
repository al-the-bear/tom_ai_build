'use strict';

/**
 * `specMarkdownTableRow` (`spec_markdown_table.js`): the compact table row
 * every Markdown writer of the runtime emits — a port of the Dart reference's
 * `test/spec_markdown_table_test.dart`.
 */

const { test } = require('node:test');
const assert = require('node:assert');

const { specMarkdownTableRow } = require('../tom_som_runtime/index.js');

test('writes one space either side of each cell', () => {
  assert.strictEqual(specMarkdownTableRow(['a', 'b']), '| a | b |');
});

test('writes an empty cell as a single space', () => {
  assert.strictEqual(specMarkdownTableRow(['Id', '', 'Note']), '| Id | | Note |');
  assert.strictEqual(specMarkdownTableRow(['', '']), '| | |');
});

test('writes a delimiter row in the compact style', () => {
  assert.strictEqual(specMarkdownTableRow(['---', '---']), '| --- | --- |');
});
