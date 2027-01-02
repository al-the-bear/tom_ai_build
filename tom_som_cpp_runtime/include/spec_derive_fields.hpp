/* spec_derive_fields — deriveFields: the derived places of one document,
 * written (`tom_specs_model_rules.md` §9.7). A port of
 * `tom_som_dart_runtime/lib/src/spec_derive_fields.dart` (and the C
 * `spec_derive_fields.h`, Go `spec_derive_fields.go`, Rust
 * `spec_derive_fields.rs`); it applies the SpecLinkFix entries
 * SpecLinkValidator collects, in their recorded write order, reading the
 * document it writes (as the reference runtimes share one document between the
 * checker and the writes).
 *
 * The `toJson()` functions return compact JSON text. */
#ifndef SPEC_DERIVE_FIELDS_HPP
#define SPEC_DERIVE_FIELDS_HPP

#include <map>
#include <optional>
#include <string>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_validator.hpp"

namespace som {

struct SpecChangeContext; // fwd (spec_change_marks.hpp)

/* The kind of a SpecDeriveChange. */
enum class SpecDeriveChangeKind {
  /* A value written. */
  Value = 0,
  /* A row added. */
  RowAdded,
  /* A row removed (under review: every value of it proposed for deletion). */
  RowRemoved
};

/* The kind's name as the corpus writes it (`value`, `rowAdded`,
 * `rowRemoved`). */
const char* specDeriveChangeKindName(SpecDeriveChangeKind kind);

/* One place deriveFields wrote. */
struct SpecDeriveChange {
  /* The step that wrote it: 1 (link ends and rows), 2 (derived values,
   * repeats, `@SameAs` copies), 3 (counts, products, ranks). */
  long long step = 0;
  SpecDeriveChangeKind kind = SpecDeriveChangeKind::Value;
  /* The value's path, or the row's. */
  std::string path;
  /* The form field (kSpecHeadlineField for a headline), "" for content and
   * rows. */
  std::string field;
  /* The value before (for a row, empty). */
  std::string oldValue;
  /* The value after (for a row, empty). */
  std::string newValue;

  /* `{step, kind, path, old, new[, field]}`. */
  std::string toJson() const;
};

/* What deriveFields did. */
struct SpecDeriveResult {
  /* The copy written on a dry run; unset when the given document was written
   * in place. */
  std::optional<SpecDocument> document;
  /* Every place written, in the order written. */
  std::vector<SpecDeriveChange> changes;
  /* What it could not write, with the code: `unmarkable` (a change it cannot
   * mark exactly in a document under review, left as it was),
   * `derivedLookupMiss` (a lookup without exactly one row). */
  std::vector<SpecValidationError> unresolved;
  /* The list items it renumbered, old path -> new: the document ends with
   * every list numbered `<list>-1 ... <list>-n` (as its YAML reads back), so
   * an item that moved up after a removal, or a row it added, has a new path.
   * `changes` and `unresolved` name the new paths already; a caller holding
   * paths of its own carries them through this map. Not part of the JSON
   * form. */
  std::map<std::string, std::string> renamed;

  /* The document written: the copy of a dry run, else `given` (the document
   * deriveFields wrote in place). */
  const SpecDocument& written(const SpecDocument& given) const {
    return document ? *document : given;
  }
  /* `{changes, unresolved, document}`, the document written as its stores
   * (`given`: the document deriveFields was called with). */
  std::string toJson(const SpecDocument& given) const;
};

/* The options of deriveFields. */
struct SpecDeriveOptions {
  /* Writes every change as inline marks (SOM §11.9.3), for a document under
   * review, and reads values as proposed (pending marks accepted); false
   * writes plain values. The reference runtimes default it to true. */
  bool marked = false;
  /* The review member the marks are attributed to, "" for none. */
  std::string author;
  /* The change time the marks record, "" for now. */
  std::string at;
  /* Works on a copy of the document. */
  bool dryRun = false;
  /* A stored reference list naming ids no source row gives keeps its value
   * and gets the missing rows proposed (the default); false: the value
   * follows the rows, as after `backfill` has levelled the rows from the
   * document that holds them. */
  bool proposeUnbackedRows = true;
  /* The document before the caller changed its rows (read with
   * `proposeUnbackedRows` false): an id a row of it gave follows the rows;
   * any other unbacked id stays in the value and is listed in `unresolved`
   * (`derivedValueUnbacked`). Null for none; borrowed. */
  const SpecDocument* baseline = nullptr;
  /* Only places at or below one of these paths are written, the derived
   * numbers included; a derivation outside stays as it is. Unset:
   * everywhere. */
  std::optional<std::vector<std::string>> scope;
  /* Whether values holding pending review marks are read with the marks
   * accepted (as proposed), else with them rejected; unset (the default): as
   * `marked` says. */
  std::optional<bool> readProposed;
  /* A release in work (SOM §11.9.3, *Release change marks*), or null: the
   * derivation runs plain on the release's view of the document
   * (specReleaseView), reading the review marks still pending as proposed,
   * and every change is written as release change marks of the context's
   * items (SpecChangeWriter::adopt); `marked` and `author` then do not apply
   * (`at` still dates generated ids). A place that follows the revision
   * history is written plain instead. Borrowed. */
  const SpecChangeContext* changes = nullptr;
};

/* Recomputes the derived places of `doc` (`tom_specs_model_rules.md` §9.7) in
 * three steps, each reading the result of the one before:
 *
 * 1. the missing `inverseOf` ends inside the document, the missing
 *    `@ExtractsLinks` rows in `generate` mode, and the stale generated rows
 *    removed (a link row left with no value at all goes too);
 * 2. `@DerivedFrom` values and lists, `@SummaryOf` `repeats`, and every
 *    `@SameAs` copy from its holder;
 * 3. `countOf`, `productOf` and `rankOf`.
 *
 * Then each `@SameAs` copy's lists take their holder's order, and the
 * document's lists are numbered `<list>-1 ... <list>-n`, so the result is the
 * document its YAML reads back as (SOM §12); the paths it reports are the new
 * ones, and the result's `renamed` maps the old.
 *
 * With `options.marked` (a document under review) every change is written as
 * inline marks attributed to `options.author` at `options.at`, and values are
 * read as proposed (pending marks accepted); without it values are written
 * plain. A change it cannot mark exactly is left as it was and listed as
 * `unmarkable`. It never writes another document. A second run right after the
 * first writes nothing. `options.dryRun` works on a copy (the result's
 * `document`) and leaves `doc` alone. */
SpecDeriveResult deriveFields(const SpecModel& model, SpecDocument& doc,
                              const SpecDeriveOptions& options = {});

/* deriveFields on a copy of `doc`, whatever `options.dryRun` says: the copy is
 * the result's `document`. */
SpecDeriveResult deriveFieldsDryRun(const SpecModel& model,
                                    const SpecDocument& doc,
                                    const SpecDeriveOptions& options = {});

} // namespace som

#endif // SPEC_DERIVE_FIELDS_HPP
