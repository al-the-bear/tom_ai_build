/* spec_markdown_table — the Markdown table row; see
 * include/spec_markdown_table.hpp. */
#include "spec_markdown_table.hpp"

namespace som {

std::string specMarkdownTableRow(const std::vector<std::string>& cells) {
  std::string out = "|";
  for (std::size_t i = 0; i < cells.size(); i++) {
    if (i > 0)
      out += '|';
    out += cells[i].empty() ? std::string(" ") : " " + cells[i] + " ";
  }
  out += '|';
  return out;
}

} // namespace som
