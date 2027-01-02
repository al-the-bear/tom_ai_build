/* spec_backfill — backfill: the accepted end state of the Phase 3 documents,
 * carried into the Blueprint (DP-part-operations-2). A port of
 * `tom_som_dart_runtime/lib/src/spec_backfill.dart` (a `part of`
 * `spec_document_set.dart` there; and the C `spec_backfill.h`, Go
 * `spec_backfill.go`, Rust `spec_backfill.rs`); it reads the comparison
 * internals of the document set.
 *
 * The `toJson()` functions return compact JSON text. */
#ifndef SPEC_BACKFILL_HPP
#define SPEC_BACKFILL_HPP

#include <exception>
#include <map>
#include <optional>
#include <string>
#include <vector>

#include "spec_document.hpp"
#include "spec_document_set.hpp"

namespace som {

struct SpecChangeContext; // fwd (spec_change_marks.hpp)

/* Why backfill refuses a set. */
enum class SpecBackfillErrorCode {
  /* A document holds an inline mark or an annotation block. */
  SetHasMarks = 0,
  /* The set has no Blueprint. */
  NoBlueprint
};

/* The code's name as the corpus writes it (`setHasMarks`, `noBlueprint`). */
const char* specBackfillErrorCodeName(SpecBackfillErrorCode code);

/* The kind of a SpecBackfillChange. */
enum class SpecBackfillChangeKind {
  /* A value written or cleared. */
  Value = 0,
  /* An element added. */
  ElementAdded,
  /* An element removed. */
  ElementRemoved,
  /* The history entry. */
  Revision,
  /* A derived place rewritten. */
  Derived
};

/* The kind's name as the corpus writes it (`value`, `elementAdded`,
 * `elementRemoved`, `revision`, `derived`). */
const char* specBackfillChangeKindName(SpecBackfillChangeKind kind);

/* Why backfill left a finding. */
enum class SpecBackfillLeftReason {
  /* The Blueprint holds the value: the agent corrects the Phase 3 document. */
  HeldHere = 0,
  /* Under `subset`, not carried in. */
  MayBeAdded,
  /* The finding's own resolution (`agent`, `info`, ...). */
  Resolution
};

/* Why backfill refuses a set. */
class SpecBackfillError : public std::exception {
public:
  SpecBackfillError(SpecBackfillErrorCode code,
                    std::vector<SpecSyncPlace> places, std::string message);

  SpecBackfillErrorCode code;
  /* The places holding marks, in document order. */
  std::vector<SpecSyncPlace> places;
  /* The prose for the reader. */
  std::string message;

  /* The canonical JSON form (no message): `{code, places}`. */
  std::string toJson() const;
  /* `SpecBackfillError(<code>): <message>`. */
  const char* what() const noexcept override { return what_.c_str(); }

private:
  std::string what_;
};

/* One place backfill wrote in the Blueprint. */
struct SpecBackfillChange {
  /* The pair the change belongs to; empty for the revision entry and the
   * derived places written after it. */
  std::string pair;
  SpecBackfillChangeKind kind = SpecBackfillChangeKind::Value;
  /* The value's path, or the element's. */
  std::string path;
  /* The form field (kSpecHeadlineField for a headline), "" for content and
   * elements. */
  std::string field;
  /* The value before (for an element, its id before). */
  std::string oldValue;
  /* The value after (for an element, its id after). */
  std::string newValue;

  /* `{pair, kind, path, old, new[, field]}`. */
  std::string toJson() const;
};

/* A finding backfill left, with the reason. */
struct SpecBackfillLeft {
  SpecSyncFinding finding;
  SpecBackfillLeftReason reason = SpecBackfillLeftReason::Resolution;

  /* The reason's name as the corpus writes it: `heldHere`, `mayBeAdded`, or
   * the finding's resolution. */
  std::string reasonName() const;
  /* `{finding, reason}`. */
  std::string toJson() const;
};

/* What backfill did. */
struct SpecBackfillResult {
  /* The Blueprint written: the set's own (as the set now holds it), or the
   * copy a dry run wrote. */
  SpecDocument blueprint;
  /* Every place written, in the order written. */
  std::vector<SpecBackfillChange> changes;
  /* Every finding in scope it did not resolve, with the reason. */
  std::vector<SpecBackfillLeft> left;
  /* The list items the closing derivation renumbered, old path -> new
   * (empty: none). Not part of the JSON form. */
  std::map<std::string, std::string> renamed;

  /* `{changes, left, blueprint}` (the Blueprint as its stores). */
  std::string toJson() const;
};

/* The options of backfill. */
struct SpecBackfillOptions {
  /* Set: keeps those pairs (by section id) only. */
  std::optional<std::vector<std::string>> pairs;
  /* Non-empty: keeps the findings at or below this Blueprint path. */
  std::string path;
  /* Writes a copy of the Blueprint; the set's own is left alone. */
  bool dryRun = false;
  /* The revision entry's author; "": the newest entry's author (the
   * document's author stays the document's). */
  std::string author;
  /* The revision entry's date, "" for today (UTC). */
  std::string date;
  /* A release in work (SOM §11.9.3, *Release change marks*), or null: the
   * run works on the release's view of the set, and what it writes into the
   * Blueprint is written as release change marks of the context's items
   * (SpecChangeWriter::adopt). Borrowed. */
  const SpecChangeContext* changes = nullptr;
};

/* Carries the end state of the Phase 3 documents into the Blueprint, as plain
 * values (DP-part-operations-2): for every shared place whose holder is the
 * Phase 3 document, the holder's value — a differing or missing value
 * written, a value the Phase 3 document emptied cleared, an element only in
 * the Phase 3 document added (with its stored section id, after its nearest
 * preceding neighbour the Blueprint holds, or first), an element only in the
 * Blueprint removed (DP-part-operations-3).
 *
 * It leaves `detailOnly` places, a `heldHere` place the documents disagree
 * on, an element that under `subset` may be added, and every finding across
 * two documents: each is listed in SpecBackfillResult::left with the reason.
 *
 * It refuses a set holding any inline mark or annotation block
 * (SpecBackfillError, `setHasMarks`, the places named) and a set without a
 * Blueprint (`noBlueprint`). It writes only the Blueprint; when it changed
 * anything it adds one entry to the Blueprint's revision history (the `RVENT`
 * list) naming the pairs, and rewrites the Blueprint's derived places
 * (deriveFields, plain). A second run right after the first writes nothing.
 *
 * The Phase 3 documents are compared as derived: each a copy with its derived
 * places derived and its `inverseOf` ends completed across the set (an end
 * whose other end another Phase 3 document holds gets the id that end names),
 * as the Blueprint, which holds both ends in one document, derives them after
 * the write. The documents themselves are not changed; the links across two
 * documents are still listed as left, read in the documents as they are. */
SpecBackfillResult backfill(SpecDocumentSet& set,
                            const SpecBackfillOptions& options = {});

/* The version after `v`: its last number raised by one (`1.2` -> `1.3`), `1`
 * when it is empty, `<v>.1` when it holds no number. */
std::string specBackfillBump(const std::string& v);

} // namespace som

#endif // SPEC_BACKFILL_HPP
