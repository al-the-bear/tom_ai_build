/* spec_prefill — prefill: a Phase 3 document started from the Blueprint
 * (BP-8). A port of `tom_som_dart_runtime/lib/src/spec_prefill.dart` (a `part
 * of` `spec_document_set.dart` there; and the C `spec_prefill.h`, Go
 * `spec_prefill.go`, Rust `spec_prefill.rs`); it reads the comparison
 * internals of the document set.
 *
 * The `toJson()` functions return compact JSON text. */
#ifndef SPEC_PREFILL_HPP
#define SPEC_PREFILL_HPP

#include <exception>
#include <optional>
#include <string>
#include <vector>

#include "spec_derive_fields.hpp"
#include "spec_document.hpp"
#include "spec_document_set.hpp"
#include "spec_validator.hpp"

namespace som {

struct SpecChangeContext; // fwd (spec_change_marks.hpp)

/* Why prefill refuses. */
enum class SpecPrefillErrorCode {
  /* The set holds no Blueprint. */
  NoBlueprint = 0,
  /* The root names no root of the model, or the Blueprint's own. */
  UnknownRoot
};

/* The code's name as the corpus writes it (`noBlueprint`, `unknownRoot`). */
const char* specPrefillErrorCodeName(SpecPrefillErrorCode code);

/* Why prefill refuses. */
class SpecPrefillError : public std::exception {
public:
  SpecPrefillError(SpecPrefillErrorCode code, std::string message);

  SpecPrefillErrorCode code;
  /* The prose for the reader. */
  std::string message;

  /* `SpecPrefillError(<code>): <message>`. */
  const char* what() const noexcept override { return what_.c_str(); }

private:
  std::string what_;
};

/* What prefill did. */
struct SpecPrefillResult {
  /* The document filled, as the set now holds it (unless nothing was created:
   * then it is the empty document the set did not take). */
  SpecDocument document;
  /* Its name in the set. */
  std::string name;
  /* Whether it was created by this call. */
  bool created = false;
  /* The pairs it filled, by section id, in the Blueprint's order. */
  std::vector<std::string> filledPairs;
  /* The pairs it left because their anchor already holds a value. */
  std::vector<std::string> skippedPairs;
  /* The deriveFields run (plain) on the document after the copy. */
  SpecDeriveResult derived;
  /* The document's findings after it (validateDocument, its link checks
   * included): the agent's work list. */
  std::vector<SpecValidationError> findings;

  /* `{name, created, filledPairs, skippedPairs, derived: {changes,
   * unresolved}, findings, document}`. */
  std::string toJson() const;
};

/* The options of prefill. */
struct SpecPrefillOptions {
  /* The name a document created is given, "" for the root's type name. */
  std::string name;
  /* Set: keeps those pairs (by section id) only. */
  std::optional<std::vector<std::string>> pairs;
  /* `YYYY-MM-DD`: the date the ids of rows the derivation adds carry; "" for
   * today. */
  std::string date;
  /* A release in work (SOM §11.9.3, *Release change marks*), or null: the
   * run works on the release's view of the set, and what it writes into an
   * existing document is written as release change marks of the context's
   * items (SpecChangeWriter::adopt); a document it creates is written plain,
   * its root getting the items in its heading change ids. Borrowed. */
  const SpecChangeContext* changes = nullptr;
};

/* Fills the pairs of `rootType` (a root's type name or section id) that hold
 * nothing yet from the Blueprint, once, at the start of a Phase 3 document
 * (BP-8): every value, element (with its stored section id) and headline
 * beneath each pair's Blueprint anchor, outside `detailOnly`, copied as plain
 * values. Derived places are not copied; they are derived in the document
 * (deriveFields, plain) after the copy.
 *
 * A pair whose anchor already holds any value is skipped, not merged, so a
 * second run writes nothing. The document's front matter is left empty for
 * the agent. When the set has no document of the root, it is created as
 * `options.name` (default: the root's type name) and added to the set once it
 * holds a value. Throws SpecPrefillError (`noBlueprint`, `unknownRoot`). */
SpecPrefillResult prefill(SpecDocumentSet& set, const std::string& rootType,
                          const SpecPrefillOptions& options = {});

} // namespace som

#endif // SPEC_PREFILL_HPP
