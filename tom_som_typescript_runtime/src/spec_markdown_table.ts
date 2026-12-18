/**
 * The table row every Markdown writer of the runtime emits (SOM §11.4).
 * Port of `tom_som_dart_runtime/lib/src/spec_markdown_table.dart`.
 */

/**
 * One table row of `cells` in the compact style the workspace's Markdown
 * lint asks for (markdownlint MD060 `compact`): one space either side of a
 * cell, `| |` for an empty one.
 *
 * ```ts
 * specMarkdownTableRow(['Id', '', 'Note']); // '| Id | | Note |'
 * ```
 */
export function specMarkdownTableRow(cells: readonly string[]): string {
  return `|${cells.map((c) => (c === '' ? ' ' : ` ${c} `)).join('|')}|`;
}
