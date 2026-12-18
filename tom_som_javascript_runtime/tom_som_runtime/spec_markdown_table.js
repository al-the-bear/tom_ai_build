'use strict';

/** The table row every Markdown writer of the runtime emits (SOM §11.4). */

/**
 * One table row of `cells` in the compact style the workspace's Markdown lint
 * asks for (markdownlint MD060 `compact`): one space either side of a cell,
 * `| |` for an empty one.
 *
 * ```js
 * specMarkdownTableRow(['Id', '', 'Note']); // '| Id | | Note |'
 * ```
 *
 * @param {string[]} cells
 * @returns {string}
 */
function specMarkdownTableRow(cells) {
  return `|${cells.map((c) => (c === '' ? ' ' : ` ${c} `)).join('|')}|`;
}

module.exports = { specMarkdownTableRow };
