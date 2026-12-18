/// The table row every Markdown writer of the runtime emits (SOM §11.4).
library;

/// One table row of [cells] in the compact style the workspace's Markdown
/// lint asks for (markdownlint MD060 `compact`): one space either side of a
/// cell, `| |` for an empty one.
///
/// ```dart
/// specMarkdownTableRow(['Id', '', 'Note']); // '| Id | | Note |'
/// ```
String specMarkdownTableRow(List<String> cells) =>
    '|${cells.map((c) => c.isEmpty ? ' ' : ' $c ').join('|')}|';
