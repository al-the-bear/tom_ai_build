/* spec_change_items — the change items of a release as the documents name
 * them: `CHI-ITEM-<n>`, an item of the release's change set, or
 * `<version>:CHI-ITEM-<n>`, an item of a release taken in (SOM §11.2
 * `changes`, SOM §11.9.3 *Release change marks*;
 * `tom_specs_release_cycles.md` §RCY-MRK-HDG). A port of the Dart reference
 * `release/spec_change_items.dart`. */
#ifndef SPEC_CHANGE_ITEMS_HPP
#define SPEC_CHANGE_ITEMS_HPP

#include <optional>
#include <string>
#include <vector>

namespace som {

/* A semantic version as a release is numbered: `major.minor.patch`, with an
 * optional pre-release and build part (`1.4.1`, `2.0.0-rc.1`), as a regular
 * expression source without anchors. */
extern const char* const kSpecReleaseVersionSource;

/* Whether `version` is a release version, whole. */
bool isReleaseVersion(const std::string& version);

/* Whether `id` is an item of the change set, `CHI-ITEM-<n>` (`n` from 1, no
 * leading zero). */
bool isChangeItemId(const std::string& id);

/* Whether `text` names a change item, `CHI-ITEM-<n>` or the qualified
 * `<version>:CHI-ITEM-<n>`. */
bool isChangeItem(const std::string& text);

/* A change item split: its version ("" unqualified) and its id; std::nullopt
 * when `text` names none. */
struct SpecChangeItemName {
  std::string version;
  std::string id;
};
std::optional<SpecChangeItemName> parseChangeItem(const std::string& text);

/* Why `items` — a heading's change ids, as written — are not a list of
 * distinct change items (SOM §11.9.5 `changesMalformed`), or std::nullopt
 * when they are. The first problem in item order is named: an empty item, an
 * item holding a space, an item of neither form, an item named twice. */
std::optional<std::string> changesProblem(const std::vector<std::string>& items);

} // namespace som

#endif // SPEC_CHANGE_ITEMS_HPP
