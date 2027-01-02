/* spec_major_baseline — the history reset at a major
 * (`tom_specs_release_cycles.md` §RCY-MAJ) and the clarification merge that
 * follows it (§RCY-DEF-MRG).
 *
 * - majorBaseline writes the **baseline entry** into each document's revision
 *   history (`RVENT`) — the release the major starts from, its tag, the
 *   previous major's delivery record — and **drops the previous major's
 *   revision entries**, each only after its revision (`changeId`, a commit)
 *   is confirmed reachable at the previous major's tag. It never writes change
 *   marks: the reset is not a change of the release.
 * - clarificationWorklist lists, per item that holds clarifications (a
 *   criterion or example with an `origin`), the item's main text, each
 *   clarification with its mapped tests, and the clarifications that overlap;
 *   checkClarifications checks the documents after the merge against it.
 *
 * All three are pure: the git check is the caller's (majorBaseline's
 * `reachable`), and so are reading and writing the files
 * (`tomspecs :spec-major-baseline`).
 *
 * A port of the Dart reference `release/spec_major_baseline.dart`; the JSON
 * forms are the corpus's, key order included. */
#ifndef SPEC_MAJOR_BASELINE_HPP
#define SPEC_MAJOR_BASELINE_HPP

#include <functional>
#include <map>
#include <optional>
#include <stdexcept>
#include <string>
#include <tuple>
#include <utility>
#include <vector>

#include "som_json.hpp"
#include "spec_document.hpp"
#include "spec_impact_set.hpp"
#include "spec_model.hpp"
#include "spec_release.hpp"

namespace som {

/* The stem of a baseline entry's section id: `RVENT-REVS-BASELINE-<major>`. */
inline constexpr const char* kBaselineEntryStem = "RVENT-REVS-BASELINE-";

/* The section id of the baseline entry of `major`. */
std::string baselineEntryId(long long major);

/* Why majorBaseline refuses. */
enum class SpecMajorBaselineRefusalCode {
  /* The new major's release is released already: its history is final. */
  ReleaseReleased,
  /* The new release is not of kind `major`. */
  NotMajor,
  /* The previous major's last release is not released. */
  PreviousNotReleased,
  /* The previous major's last release has no tag. */
  PreviousNoTag,
  /* A revision entry to be dropped is not reachable at the previous major's
   * tag (or names no revision): the whole write is refused. */
  UnreachableRevision
};

/* `releaseReleased`, `notMajor`, `previousNotReleased`, `previousNoTag`,
 * `unreachableRevision`. */
const char* specMajorBaselineRefusalCodeName(SpecMajorBaselineRefusalCode code);

/* A revision entry the baseline drops. */
struct SpecDroppedRevision {
  /* The document's name (its file name). */
  std::string document;
  /* The entry's path and section id. */
  std::string path, id;
  /* Its values, as written. */
  std::optional<std::string> version, date, changeId;
  /* Whether its revision is reachable at the previous major's tag. */
  bool reachable = false;

  /* `{document, path, id, version, date, changeId, reachable}`. */
  std::string toJson() const;
};

/* A refused baseline: nothing is written. */
class SpecMajorBaselineRefusal : public std::runtime_error {
public:
  SpecMajorBaselineRefusal(SpecMajorBaselineRefusalCode code,
                           const std::string& message,
                           std::optional<std::string> concerns = std::nullopt,
                           std::vector<SpecDroppedRevision> entries = {})
      : std::runtime_error(message), code(code), message(message),
        concerns(std::move(concerns)), entries(std::move(entries)) {}

  SpecMajorBaselineRefusalCode code;
  std::string message;
  /* What it concerns, when one thing: a version. */
  std::optional<std::string> concerns;
  /* With UnreachableRevision: every entry that is not reachable. */
  std::vector<SpecDroppedRevision> entries;

  /* `{code, concerns, message, entries}`. */
  std::string toJson() const;
};

/* What majorBaseline does to one document. */
enum class SpecBaselineStatus {
  /* The baseline entry written, the previous entries dropped. */
  Written,
  /* The document has the baseline entry of this major already. */
  Unchanged,
  /* The document's root has no revision history. */
  NoRevisionHistory
};

/* `written`, `unchanged`, `noRevisionHistory`. */
const char* specBaselineStatusName(SpecBaselineStatus status);

/* The baseline of one document. */
struct SpecBaselineDocument {
  /* The document's name. */
  std::string name;
  /* What was done. */
  SpecBaselineStatus status = SpecBaselineStatus::NoRevisionHistory;
  /* The revision list's path, unset without one. */
  std::optional<std::string> list;
  /* The baseline entry's path after the write (or as found), unset without.
   */
  std::optional<std::string> entry;
  /* The entry's author. */
  std::optional<std::string> author;
  /* The entries dropped. */
  std::vector<SpecDroppedRevision> dropped;

  /* `{name, status, list, entry, author, dropped}`. */
  std::string toJson() const;
};

/* What majorBaseline answers. */
struct SpecMajorBaseline {
  /* The new major. */
  long long major = 0;
  /* The new release's version, and the previous major's last release's. */
  std::string release, previous;
  /* The previous major's tag. */
  std::string tag;
  /* The reference to the previous major's delivery record. */
  std::string deliveryRecord;
  /* The baseline entry's section id, version, date, summary and change. */
  std::string entryId, version, date, summary, changeId;
  /* Per document, in name order. */
  std::vector<SpecBaselineDocument> documents;
  /* The documents written, by name (only those with status `written`). */
  std::map<std::string, SpecDocument> written;

  /* The entries dropped, over every document. */
  std::size_t droppedCount() const;

  /* `{major, release, previous, tag, deliveryRecord, entry: {id, version,
   * date, summary, changeId}, documents}` (the documents' values are not part
   * of it). */
  std::string toJson() const;
};

/* The major of `version` (its first number), unset when it has none. */
std::optional<long long>
releaseMajorOf(const std::optional<std::string>& version);

/* The path of the revision list (`RVENT` entries) of `doc`'s root, unset when
 * the root has none. */
std::optional<std::string> revisionListPath(const SpecModel& model,
                                            const SpecDocument& doc);

/* The id a list item is identified by: its stored id, else the positional id
 * its list's pattern gives (`<stem>-LST-<n>` → `<stem>-<n>`). */
std::string specItemIdOf(const SpecDocument& doc, const std::string& itemPath);

/* The baseline the major `release` starts with (§RCY-MAJ) over `documents`
 * (by name, the release document included), `previous` being the last release
 * of the previous major:
 *
 * 1. refused (nothing written) when `release` is released or not of kind
 *    `major`, or `previous` is not released or has no tag;
 * 2. each document whose revision list holds the baseline entry of this major
 *    already is left as it is (`unchanged`); one whose root has no revision
 *    list is `noRevisionHistory`;
 * 3. every other document's revision entries are dropped — each only when its
 *    `changeId` names a revision `reachable` confirms at the tag; one that
 *    does not (or names none) refuses the whole baseline
 *    (`unreachableRevision`, every such entry listed);
 * 4. the baseline entry is written as the list's only entry: section id
 *    `RVENT-REVS-BASELINE-<major>`, version `release`'s, `date`, the author
 *    (`author`, else the newest dropped entry's, else `release_master`), a
 *    summary naming the release the major starts from, its tag and
 *    `deliveryRecord`, and the tag as its change; the lists are numbered
 *    positionally and the header's derived values follow the new entry. No
 *    change mark is written.
 *
 * Throws SpecMajorBaselineRefusal. The given documents are not changed; the
 * written ones are copies (`written`). */
SpecMajorBaseline
majorBaseline(const SpecModel& model,
              const std::map<std::string, SpecDocument>& documents,
              const SpecReleasePart& release, const SpecReleasePart& previous,
              const std::function<bool(const std::string&)>& reachable,
              const std::string& deliveryRecord, const std::string& date,
              const std::optional<std::string>& author = std::nullopt);

/* ---- the clarification merge -------------------------------------------- */

/* The `format` of a clarification worklist's data. */
inline constexpr const char* kClarificationWorklistFormat =
    "clarification-worklist";

/* Its `formatVersion`. */
inline constexpr int kClarificationWorklistFormatVersion = 1;

/* Field name → value, in order. */
using SpecStringMap = std::vector<std::pair<std::string, std::string>>;

/* One clarification: a criterion or example with an `origin`. */
struct SpecClarification {
  /* Its path and section id. */
  std::string path, sectionId;
  /* What it is: `criterion`, `example`, else its list's stem. */
  std::string kind;
  /* Its origin, `<version>:CHI-ITEM-<n>`. */
  std::string origin;
  /* Its form's values, by field name (origin included). */
  SpecStringMap fields;
  /* The tests mapped to it. */
  std::vector<std::string> tests;

  /* `{sectionId, path, kind, origin, fields, tests, decision: fold,
   * reason: ""}`, as the worklist holds it. */
  std::string toJson() const;
};

/* An item that holds clarifications. */
struct SpecClarificationItem {
  /* The document's name. */
  std::string document;
  /* The item's path and section id (the root's segment for a facet directly
   * under the root). */
  std::string path, sectionId;
  /* Its headline, when it has one. */
  std::optional<std::string> headline;
  /* Its main text: its own form's values, or `content` for a text. */
  SpecStringMap mainText;
  /* Its clarifications, in document order. */
  std::vector<SpecClarification> clarifications;
  /* The clarifications that overlap (same item, same `when`), by section id;
   * each group has two or more. */
  std::vector<std::vector<std::string>> overlaps;

  /* `{document, path, sectionId, headline, mainText, clarifications,
   * overlaps}`. */
  std::string toJson() const;
};

/* The worklist of the clarification merge. */
struct SpecClarificationWorklist {
  /* The items, by document then document order. */
  std::vector<SpecClarificationItem> items;
  /* The change item of the major the merge is written under, when named. */
  std::optional<std::string> changeItem;

  /* The clarifications over every item. */
  std::size_t clarificationCount() const;

  /* `{format, formatVersion, changeItem, items}`: the worklist's data. */
  std::string toJson() const;
};

/* The test mapping a back-link index (`codespecs-backlinks`) gives: one
 * mapping per declaration citing section ids, named
 * `<package>/<file>#<name>`, its sections its `@DocSpec` tokens and the
 * tokens it cites. */
std::vector<SpecImpactTestMapping>
testMappingsOfBacklinks(const JsonRef& backlinks);

/* The worklist of the clarification merge over `documents` (by name): per
 * item that holds clarifications, its path, section id, headline and main
 * text, each clarification with its section id, kind, `origin`, values and
 * the tests `tests` maps to it (by its section id or its path), and the
 * clarifications that overlap: same item, same non-empty `when`. */
SpecClarificationWorklist
clarificationWorklist(const std::map<std::string, SpecDocument>& documents,
                      const std::vector<SpecImpactTestMapping>& tests = {},
                      const std::optional<std::string>& changeItem = {});

/* What checkClarifications finds. */
enum class SpecClarificationFindingCode {
  /* A test the worklist maps to a clarification is mapped to no existing
   * section id any more. */
  ClarificationTestUnmapped,
  /* A clarification is neither folded, combined into an overlapping one, nor
   * listed as kept with a reason. */
  ClarificationNotFolded
};

/* `clarificationTestUnmapped`, `clarificationNotFolded`. */
const char* specClarificationFindingCodeName(SpecClarificationFindingCode code);

/* One finding of checkClarifications. */
struct SpecClarificationFinding {
  SpecClarificationFindingCode code;
  /* The document and the clarification's section id. */
  std::string document, sectionId;
  /* In words. */
  std::string message;
  /* The test, for `clarificationTestUnmapped`. */
  std::optional<std::string> test;

  /* `{code, document, sectionId, test, message}`. */
  std::string toJson() const;
};

/* How one clarification of the worklist stands after the merge. */
enum class SpecClarificationOutcome {
  /* Its entry kept (section id and origin), its item's main text rewritten. */
  Folded,
  /* Its entry gone into an overlapping clarification that is kept. */
  Combined,
  /* Listed as kept, with a reason. */
  Kept,
  /* None of these: a finding. */
  NotFolded
};

/* `folded`, `combined`, `kept`, `notFolded`. */
const char* specClarificationOutcomeName(SpecClarificationOutcome outcome);

/* What checkClarifications answers. */
struct SpecClarificationCheck {
  /* Per clarification of the worklist (document, section id, outcome). */
  std::vector<std::tuple<std::string, std::string, SpecClarificationOutcome>>
      outcomes;
  /* The findings; the merge passes without any. */
  std::vector<SpecClarificationFinding> findings;

  /* `{clarifications: [{document, sectionId, outcome}], findings}`. */
  std::string toJson() const;
};

/* The documents after the clarification merge against `worklist` (the
 * worklist's data, as SpecClarificationWorklist::toJson wrote it and the
 * author edited it), with `tests` the test mapping as it is now:
 *
 * - every test the worklist maps to a clarification must still be mapped to a
 *   section id (or path) the documents hold (`clarificationTestUnmapped`);
 * - every clarification must be **folded** — its entry still there with its
 *   origin, and its item's main text rewritten — **combined** — its entry
 *   gone, an overlapping clarification of its group kept — or **kept**, its
 *   `decision` `kept` with a `reason` (`clarificationNotFolded` otherwise). */
SpecClarificationCheck
checkClarifications(const std::map<std::string, SpecDocument>& documents,
                    const JsonRef& worklist,
                    const std::vector<SpecImpactTestMapping>& tests = {});

} // namespace som

#endif // SPEC_MAJOR_BASELINE_HPP
