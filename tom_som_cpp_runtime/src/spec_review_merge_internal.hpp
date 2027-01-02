/* spec_review_merge_internal — the pieces of the team review merge's engine
 * (spec_review_merge.cpp) the release tools built on it share: the three-way
 * merge (spec_three_way_merge.cpp), the take-in (spec_take_in.cpp) and the
 * replay (spec_replay.cpp). Paths canonical by section id (CanonicalPaths),
 * the homes of blocks (blockHome), text and typed values (isText), items
 * copied whole (copyItem) and compared whole (itemSignature), moves found by
 * the longest common subsequence (moved). Not installed API. */
#ifndef SPEC_REVIEW_MERGE_INTERNAL_HPP
#define SPEC_REVIEW_MERGE_INTERNAL_HPP

#include <map>
#include <optional>
#include <set>
#include <string>
#include <utility>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_reflection.hpp"
#include "spec_section_id.hpp"

namespace som {
namespace review_merge_detail {

bool startsWith(const std::string& s, const std::string& p);
std::vector<std::string> splitOn(const std::string& s, const std::string& sep);
std::string joinOn(const std::vector<std::string>& v, const std::string& sep,
                   std::size_t from = 0, std::size_t to = std::string::npos);
bool contains(const std::vector<std::string>& v, const std::string& x);
long long indexOf(const std::vector<std::string>& v, const std::string& x);

/* Whether `path` is `item` or lies under it. */
bool under(const std::string& path, const std::string& item);

/* A document's paths with every list item named by its section id instead of
 * its position (`DEMO/CARD-LST#CARD-BETA/content`), so the same item has the
 * same name in the base, in every copy and in the merged document. */
class CanonicalPaths {
public:
  CanonicalPaths(const SpecDocument& doc, const SpecReflection& refl)
      : doc_(&doc) {
    for (const std::string& list : doc.listPaths()) {
      const auto res = refl.resolve(list);
      const SpecField* field = res ? res->field : nullptr;
      const std::vector<std::string> items = doc.listItems(list);
      for (std::size_t k = 0; k < items.size(); k++) {
        listOf_[items[k]] = list;
        ids_[items[k]] = effectiveListItemSectionId(
            doc.itemSectionIdOpt(items[k]),
            field ? field->sectionIdPattern : "", static_cast<long long>(k + 1),
            field ? field->name : list);
      }
    }
    for (const auto& [item, list] : listOf_)
      byCanonical_[of(item)] = item;
  }

  /* The item paths of the list at `list`, in order. */
  std::vector<std::string> items(const std::string& list) const {
    return doc_->listItems(list);
  }

  /* The section id an item is matched by. */
  const std::string& idOf(const std::string& item) const {
    return ids_.at(item);
  }

  /* The canonical form of `path`. */
  std::string of(const std::string& path) const {
    const auto memo = memo_.find(path);
    if (memo != memo_.end())
      return memo->second;
    const std::vector<std::string> segs = splitOn(path, "/");
    std::string out = path;
    for (std::size_t k = segs.size(); k > 0; k--) {
      const auto list = listOf_.find(joinOn(segs, "/", 0, k));
      if (list == listOf_.end())
        continue;
      const std::string rest = joinOn(segs, "/", k);
      out = of(list->second) + "#" + idOf(list->first) +
            (rest.empty() ? "" : "/" + rest);
      break;
    }
    memo_[path] = out;
    return out;
  }

  /* The document's path for a canonical path, or nullopt when the document
   * lacks one of its items. */
  std::optional<std::string> pathOf(const std::string& canonical) const {
    const std::vector<std::string> segs = splitOn(canonical, "/");
    for (std::size_t k = segs.size(); k > 0; k--) {
      const auto item = byCanonical_.find(joinOn(segs, "/", 0, k));
      if (item == byCanonical_.end())
        continue;
      const std::string rest = joinOn(segs, "/", k);
      // An item below it the document lacks: no path.
      if (rest.find('#') != std::string::npos)
        return std::nullopt;
      return item->second + (rest.empty() ? "" : "/" + rest);
    }
    if (canonical.find('#') != std::string::npos)
      return std::nullopt;
    return canonical;
  }

private:
  const SpecDocument* doc_;
  std::map<std::string, std::string> listOf_;
  std::map<std::string, std::string> ids_;
  std::map<std::string, std::string> byCanonical_;
  mutable std::map<std::string, std::string> memo_;
};

/* The form field `field` of the form at `path`, or null. */
const FormFieldSpec* formFieldSpec(const SpecReflection& refl,
                                   const std::string& path,
                                   const std::string& field);

/* Whether the value at `path` / `field` is text, which can hold marks: a
 * content value (a form's preamble included) or a String form field that is
 * not code. */
bool isText(const SpecReflection& refl, const std::string& path,
            const std::optional<std::string>& field);

/* Where a block about the node at `path` goes (SOM §11.9.9, "Structure"). */
std::optional<std::string> blockHome(const SpecDocument& doc,
                                     const SpecReflection& refl,
                                     const std::string& path, bool ownFirst);

/* The ids of `ids` that are not in their longest common subsequence with
 * `order`. */
std::set<std::string> moved(const std::vector<std::string>& order,
                            const std::vector<std::string>& ids);

/* Copies item `from` of `src`, with everything under it, to item `to` of
 * `dst`: its text written as insertions attributed to `members`, or as it
 * stands when `members` is null. */
void copyItem(const SpecDocument& src, const std::string& from,
              SpecDocument& dst, const std::string& to,
              const std::vector<std::string>* members,
              const SpecReflection& refl);

/* Everything under an item, as one comparable value. */
std::string itemSignature(const SpecDocument& doc, const std::string& item);

/* The class field of `cls` named `name` with kind `kind`, or null. */
const SpecField* classField(const SpecClass* cls, const std::string& name,
                            const char* kind);

/* The root segment of a document: the first segment of its paths. */
std::optional<std::string> rootOf(const SpecDocument& doc,
                                  const SpecModel& model);

/* Section id → canonical item path, for the ids `doc` holds once (the
 * three-way merge's item identity). Defined in spec_three_way_merge.cpp. */
std::map<std::string, std::string> uniqueItemIds(const SpecDocument& doc,
                                                 const SpecReflection& refl);

/* Adds an entry to the release part's list `member` (`takenIn`, `replays`,
 * `owedReplays`) of `prm`: its id the next number of the list's pattern, its
 * `headline`, its form `values` (a nullopt value left out). Answers the
 * entry's path. Defined in spec_take_in.cpp. */
std::string addReleaseEntry(
    const SpecModel& model, SpecDocument& prm, const std::string& member,
    const std::string& headline,
    const std::vector<std::pair<std::string, std::optional<std::string>>>&
        values);

} // namespace review_merge_detail
} // namespace som

#endif // SPEC_REVIEW_MERGE_INTERNAL_HPP
