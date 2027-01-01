/* spec_change_items — see include/spec_change_items.hpp. */
#include "spec_change_items.hpp"

#include <regex>
#include <set>

namespace som {

const char* const kSpecReleaseVersionSource =
    "(?:0|[1-9][0-9]*)\\.(?:0|[1-9][0-9]*)\\.(?:0|[1-9][0-9]*)"
    "(?:-[0-9A-Za-z.-]+)?(?:\\+[0-9A-Za-z.-]+)?";

namespace {

const std::regex& versionPattern() {
  static const std::regex r(std::string("^") + kSpecReleaseVersionSource + "$");
  return r;
}

const std::regex& itemPattern() {
  static const std::regex r(std::string("^(?:(") + kSpecReleaseVersionSource +
                            "):)?(CHI-ITEM-[1-9][0-9]*)$");
  return r;
}

} // namespace

bool isReleaseVersion(const std::string& version) {
  return std::regex_match(version, versionPattern());
}

bool isChangeItemId(const std::string& id) {
  static const std::regex r("^CHI-ITEM-[1-9][0-9]*$");
  return std::regex_match(id, r);
}

bool isChangeItem(const std::string& text) {
  return std::regex_match(text, itemPattern());
}

std::optional<SpecChangeItemName> parseChangeItem(const std::string& text) {
  std::smatch m;
  if (!std::regex_match(text, m, itemPattern()))
    return std::nullopt;
  return SpecChangeItemName{m[1].matched ? m[1].str() : std::string(),
                            m[2].str()};
}

std::optional<std::string>
changesProblem(const std::vector<std::string>& items) {
  std::set<std::string> seen;
  for (std::size_t i = 0; i < items.size(); i++) {
    const std::string& item = items[i];
    const std::string n = std::to_string(i + 1);
    if (item.empty())
      return "item " + n + " is empty";
    if (item.find(' ') != std::string::npos ||
        item.find('\t') != std::string::npos)
      return "item " + n + " (\"" + item + "\") holds a space";
    if (!isChangeItem(item))
      return "item " + n + " (\"" + item +
             "\") is neither CHI-ITEM-<n> nor <version>:CHI-ITEM-<n>";
    if (!seen.insert(item).second)
      return "item " + n + " (\"" + item + "\") is named twice";
  }
  return std::nullopt;
}

} // namespace som
