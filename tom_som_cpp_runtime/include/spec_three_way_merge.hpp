/* spec_three_way_merge — the three-way merge of two versions of a
 * specification document against their common base
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK, a take-in and a merge of
 * lines): mergeThreeWay, and splitIntoFragments to write a merged assembly
 * back to its fragments. An idiomatic-C++ port of the Dart
 * `spec_three_way_merge.dart`.
 *
 * Built on the team review merge's engine (spec_review_merge): paths
 * canonical by section id, the homes of blocks, text and typed values, items
 * copied whole and compared whole, moves found by the longest common
 * subsequence and the conflict block of SOM §11.9.8 — where the review merge
 * writes each copy's change as an attributed mark, the three-way merge takes
 * a change as written: it merges specifications, not reviews. */
#ifndef SPEC_THREE_WAY_MERGE_HPP
#define SPEC_THREE_WAY_MERGE_HPP

#include <functional>
#include <map>
#include <optional>
#include <string>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"

namespace som {

/* The options of mergeThreeWay. */
struct SpecThreeWayOptions {
  /* The model both sides are read with. */
  const SpecModel* model = nullptr;
  /* The name the conflict blocks give our side (a member id). */
  std::string oursLabel = "ours";
  /* The name the conflict blocks give their side. */
  std::string theirsLabel = "theirs";
  /* Only their changes at or below this document path (of ours) are taken;
   * everywhere else ours stands. nullopt: the whole document. */
  std::optional<std::string> path;
  /* How a text is read when the three are compared (a release's change marks
   * accepted, for a take-in); the values are written as each side holds
   * them. Empty: as written. */
  std::function<std::string(const std::string&)> view;
  /* What a value both sides changed differently keeps beside its block: the
   * base's (false, the default) or ours (true: a take-in keeps the release's
   * own change, marks and all). */
  bool conflictKeepsOurs = false;
  /* Whether heading change ids are merged as sets (the default); false keeps
   * ours (a take-in writes its own, qualified). */
  bool mergeChangeIds = true;
};

/* One conflict of a three-way merge, written as the conflict block `id`. */
struct SpecThreeWayConflict {
  std::string id;    // `X-<n>`
  std::string topic; // `Conflicting changes`, `Value changed`, `Item
                     // removed`, `Item moved` or `Headline changed`
  std::string path;  // the value's path (a structural conflict: the item's)
  std::optional<std::string> field;     // the form field, `codeSpec`, `units`
  std::optional<std::size_t> paragraph; // the unit's index, or whole value
  std::string base, ours, theirs;
  std::string toJson() const;
};

/* A value or item a three-way merge took: from which side (`ours`, `theirs`,
 * or `both` alike) and how (`added`, `removed`, `changed`, `moved`). */
struct SpecThreeWayChange {
  /* Its path in the merged document (a removed item: in the base). */
  std::string path;
  /* The form field, `headline`, `codeSpec`, `units` or `changes`, or
   * nullopt for a content value or an item. */
  std::optional<std::string> field;
  std::string from;
  std::string kind;
  std::string toJson() const;
};

/* Their item taken under a new id (SpecThreeWayReport::renamed). */
struct SpecThreeWayRename {
  std::string from; // the id both sides gave their (different) items
  std::string to;   // the id their item has in the merged document
  std::string path; // its path in the merged document
  std::string toJson() const;
};

/* What mergeThreeWay did. */
struct SpecThreeWayReport {
  /* The values changed on one side, or alike on both, and taken. */
  std::vector<SpecThreeWayChange> merged;
  /* The conflicts, in the order their blocks were written. */
  std::vector<SpecThreeWayConflict> conflicts;
  /* The items added, removed and moved (and taken). */
  std::vector<SpecThreeWayChange> added, removed, moved;
  /* Their items taken under a new id: both sides added an item to one list
   * under the same id, with different content. */
  std::vector<SpecThreeWayRename> renamed;
  /* `{merged, conflicts, added, removed, moved, renamed?}`. */
  std::string toJson() const;
};

/* What mergeThreeWay answers. */
struct SpecThreeWayResult {
  /* Ours with their changes taken and the conflicts written as blocks. */
  SpecDocument merged;
  SpecThreeWayReport report;
  /* Whether the merge left no conflict. */
  bool clean() const { return report.conflicts.empty(); }
};

/* Merges two versions of one document, `ours` and `theirs`, against their
 * common `base` (`tom_specs_release_cycles.md` §RCY-PAR-TAK), per section and
 * per value — never as one text. None of the three is written; the result is
 * ours with their changes taken:
 *
 * - Structure. List items are matched by section id. An item added on one
 *   side is taken; added on both with different content, theirs is taken
 *   beside ours under a new id. An item removed on one side and unchanged on
 *   the other is removed; removed on one side and changed on the other is
 *   kept, with an `Item removed` block. An item moved on one side — within
 *   its list, or to another list, keeping its id — is moved; moved
 *   differently on both, it stays where ours put it, with an `Item moved`
 *   block; moved and changed, both are applied.
 * - Values. A value changed on one side is taken from it; changed alike on
 *   both, taken once; changed differently, the base value stays, followed by
 *   a conflict block: a content value paragraph by paragraph (whole when the
 *   paragraph counts differ), a form field or a typed value with `Value
 *   changed`, a headline with `Headline changed`.
 * - Embedded values (SOM §11.3) are merged as data: a keyed list's entries by
 *   the section type's item key, a mapping's entries by key.
 * - Marks stay as each side wrote them; heading change ids are merged as
 *   sets.
 *
 * Conflict blocks are numbered after the highest `X-<n>` of ours. */
SpecThreeWayResult mergeThreeWay(const SpecDocument& base,
                                 const SpecDocument& ours,
                                 const SpecDocument& theirs,
                                 const SpecThreeWayOptions& options);

/* `merged` (a document assembled from `fragments`, each holding part of it)
 * cut back into its fragments: every value goes to the fragment that holds
 * it, or its nearest ancestor, in `fragments` — by section id, so an item a
 * merge added or moved goes with its list — and to the first fragment when
 * none does. `model` resolves the paths. The fragments keep their order. */
std::vector<std::pair<std::string, SpecDocument>> splitIntoFragments(
    const SpecModel& model, const SpecDocument& merged,
    const std::vector<std::pair<std::string, SpecDocument>>& fragments);

} // namespace som

#endif // SPEC_THREE_WAY_MERGE_HPP
