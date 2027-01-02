/* spec_defect_tools — the document side of the defect tools
 * (`tom_specs_release_cycles.md` §RCY-DEF): every criterion and example of a
 * document set — the examples-and-criteria facet (`FACRIT`, `FAEXM`) and the
 * places that count as it (`ACE` acceptance criteria, `RQTSC` test cases,
 * `RULEXM` rule examples, `INTESC` interface test scenarios) — with its
 * section id, kind, the item it belongs to and its origin; an entry with an
 * origin is a clarification.
 *
 * A port of the Dart reference `release/spec_defect_tools.dart`; the JSON
 * form is the corpus's, key order included. */
#ifndef SPEC_DEFECT_TOOLS_HPP
#define SPEC_DEFECT_TOOLS_HPP

#include <map>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "spec_document.hpp"

namespace som {

/* The lists whose items are criteria or examples, by list section id, with
 * the kind each item is, in order (the Dart `kCriterionLists`). */
const std::vector<std::pair<std::string, std::string>>& specCriterionLists();

/* One criterion or example. */
struct SpecCriterion {
  /* The document's name, the entry's path and section id. */
  std::string document, path, sectionId;
  /* What it is: `criterion`, `example`, `testCase` or `scenario`. */
  std::string kind;
  /* The item it belongs to (its path and id; the root's segment for an entry
   * directly under the root). */
  std::string item, itemId;
  /* Its origin (`<version>:CHI-ITEM-<n>`), unset when it has none. */
  std::optional<std::string> origin;

  /* Whether it is a clarification: it carries an origin. */
  bool isClarification() const { return origin.has_value(); }

  /* `{document, path, sectionId, kind, item, itemId, origin}`. */
  std::string toJson() const;
};

/* Every criterion and example of `documents` (by name), by document name then
 * document order: each item of a list specCriterionLists names, with the
 * nearest list item above it as its item and the `origin` its form holds. */
std::vector<SpecCriterion>
specCriteria(const std::map<std::string, SpecDocument>& documents);

} // namespace som

#endif // SPEC_DEFECT_TOOLS_HPP
