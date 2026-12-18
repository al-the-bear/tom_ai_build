/* spec_markdown_table — the table row every Markdown writer of the runtime
 * emits (SOM §11.4). A port of the Dart `spec_markdown_table.dart`. */
#ifndef SPEC_MARKDOWN_TABLE_HPP
#define SPEC_MARKDOWN_TABLE_HPP

#include <string>
#include <vector>

namespace som {

/* One table row of `cells` in the compact style the workspace's Markdown lint
 * asks for (markdownlint MD060 `compact`): one space either side of a cell,
 * `| |` for an empty one.
 *
 *   specMarkdownTableRow({"Id", "", "Note"})  // "| Id | | Note |"
 */
std::string specMarkdownTableRow(const std::vector<std::string>& cells);

} // namespace som

#endif // SPEC_MARKDOWN_TABLE_HPP
