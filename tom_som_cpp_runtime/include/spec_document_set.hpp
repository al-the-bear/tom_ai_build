/* spec_document_set — a project's specification documents read side by side,
 * one per root, and the validation of the set (`tom_specs_model_rules.md`
 * §9.7): the places a Phase 3 document shares with the Solution Blueprint
 * agree, element by element and value by value, and the links that cross two
 * documents hold.
 *
 * The documents are never assembled into one: each keeps its own registry,
 * and every finding names the document a place is in. syncReport writes
 * nothing; renameId renames an id in every document at once.
 *
 * A port of `tom_som_dart_runtime/lib/src/spec_document_set.dart` (and the C
 * `spec_document_set.h`, Go `spec_document_set.go`, Rust
 * `spec_document_set.rs`). The comparison internals spec_backfill and
 * spec_prefill read are private (`src/spec_document_set_internal.hpp`).
 *
 * Ownership: the set owns a copy of every document it is given, each under the
 * name the tools use (its file name); it borrows its model, which must outlive
 * it. The `toJson()` functions return compact JSON text.
 */
#ifndef SPEC_DOCUMENT_SET_HPP
#define SPEC_DOCUMENT_SET_HPP

#include <cstddef>
#include <exception>
#include <map>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_validator.hpp"

namespace som {

/* ---- the vocabulary of the set ------------------------------------------ */

/* What a finding of the set reports, in the order the report sorts by (the
 * corpus compares the names). */
enum class SpecSyncCode {
  /* Both documents hold the shared place, and the values differ. */
  SharedValueDiffers = 0,
  /* The Phase 3 document fills a shared place the Blueprint leaves empty. */
  SharedValueMissing,
  /* The Blueprint fills a shared place the Phase 3 document leaves empty.
   * Nothing tells whether the Phase 3 document emptied it or the Blueprint was
   * written after it, so the agent decides; `backfill` never clears it. */
  SharedValueOnlyInBlueprint,
  /* An element of an `equal` list (or an id of an `equal` reference field) is
   * only in the Phase 3 document. */
  SharedElementMissing,
  /* An element (or id) is only in the Blueprint, under `equal` or `subset`.
   * Nothing tells whether the Phase 3 document removed it or the Blueprint
   * gained it after the Phase 3 document was written, so the agent decides;
   * `backfill` never removes it. */
  SharedElementOnlyInBlueprint,
  /* Under `subset`, an element (or id) only in the Phase 3 document: it may be
   * added to the Blueprint, and is not carried in. */
  SharedElementMayBeAdded,
  /* A link row (an element of a list carrying `@ExtractsLinks`, such as a
   * requirement's dependency rows) both documents hold at the same end
   * differs in its type or its text. `backfill` takes the Phase 3 values,
   * unless the Blueprint's text says more than the Phase 3 document's
   * (resolution `agent`). */
  SharedLinkRowDiffers,
  /* A link row only the Phase 3 document holds at its end. When the
   * Blueprint holds it at the other end (its converse, on the element it
   * names), `backfill` adds it here; at neither end it is the agent's. */
  SharedLinkRowMissing,
  /* A link row only the Blueprint holds: at neither end of the Phase 3
   * document (the agent's, never removed by `backfill`), or as a second row
   * at an end the Phase 3 document holds once (`backfill` removes it when the
   * Phase 3 row says at least as much; otherwise it is the agent's). */
  SharedLinkRowOnlyInBlueprint,
  /* A link row the Blueprint holds at the other end of the Phase 3
   * document's row (its converse). `backfill` removes it when the Phase 3
   * row's text says at least as much; otherwise it is the agent's. */
  SharedLinkRowConverse,
  /* A `@SummaryOf(document:)` whose summary and detail sit in two documents
   * does not hold. */
  CrossSummaryMismatch,
  /* An `inverseOf` whose two ends sit in two documents is one-sided. */
  CrossInverseMissing,
  /* A value holding pending change marks, listed for the user. */
  PendingReview,
  /* A change `deriveFields` would write in a document under review that
   * cannot be marked exactly. */
  Unmarkable,
  /* A change a marked dry run of `deriveFields` would write in a document of
   * the set (a derived value, an inverse end, an extracted row, a count, a
   * `@SameAs` copy): resolved by running `deriveFields` on that document. */
  DerivedChangePending,
  /* Both documents hold the shared place, and the values differ in whitespace
   * only: equal once every run of whitespace is one space and the ends are
   * trimmed (line wrapping). Resolved as `sharedValueDiffers`. */
  SharedValueDiffersInWhitespace,
  /* Both documents hold the shared place, and the values differ in notation
   * only: they hold the same words in the same order, read after the rules of
   * `tom_specs_model_rules.md` §9.7 (a legacy provenance paragraph, a link's
   * target, a section path's ancestors and every mark, punctuation and
   * whitespace set aside). Resolved as `sharedValueDiffers`. */
  SharedValueDiffersInNotation,
  /* Both documents hold a shared text value the Phase 3 document holds, it
   * differs in content, and the Blueprint's text says more than the Phase 3
   * document's: longer, and not contained in it (the rule link rows follow, a
   * leading label up to " — " aside). The agent decides; `backfill` never
   * overwrites it. */
  SharedValueBlueprintSaysMore,
  /* A value's prose names a section id of a registry another document of the
   * set holds (`INEN-INTE-UC-12` in a Phase 3 document, or a link
   * `[ID](<file>#ID)`) that no document of the set declares. The document's
   * own registries are checked by `validateDocument`
   * (`danglingProseReference`). */
  CrossProseReferenceDangling,
  /* A reference field of a document whose registry the document's own roots
   * do not reach (so its instance tier skips the value) names an id no
   * document of the set declares: a value that passes in its own document
   * and dangles once carried into the one holding the registry. */
  CrossReferenceDangling
};

inline constexpr std::size_t kSpecSyncCodeCount = 20;

/* Every code, in declaration order. */
const std::vector<SpecSyncCode>& specSyncCodes();
/* The code's name as the corpus writes it (`sharedValueDiffers`, ...). */
const char* specSyncCodeName(SpecSyncCode code);
/* The code named `name`, unset for an unknown name. */
std::optional<SpecSyncCode> specSyncCodeFromName(const std::string& name);

/* How a finding of the set is resolved. */
enum class SpecSyncResolution {
  /* `backfill` resolves it, writing the Blueprint. */
  Backfill = 0,
  /* `deriveFields` resolves it, writing the document that holds it
   * (SpecSyncCode::DerivedChangePending). */
  DeriveFields,
  /* The agent decides (or asks the user). */
  Agent,
  /* Reported, not a finding: it does not hold up a gate. */
  Info
};

inline constexpr std::size_t kSpecSyncResolutionCount = 4;

/* Every resolution, in declaration order. */
const std::vector<SpecSyncResolution>& specSyncResolutions();
/* The resolution's name as the corpus writes it (`backfill`, `deriveFields`,
 * `agent`, `info`). */
const char* specSyncResolutionName(SpecSyncResolution r);

/* Which document holds a shared place's value. */
enum class SpecSyncHolder {
  /* The Phase 3 document (the default). */
  Detail = 0,
  /* The Blueprint (`@SyncedWith(heldHere:)`). */
  Blueprint
};

/* The holder's name as the corpus writes it (`detail`, `blueprint`). */
const char* specSyncHolderName(SpecSyncHolder h);

/* Why a document set cannot be built. */
enum class SpecDocumentSetRefusal {
  /* Two documents populate one root. */
  SameRoot = 0,
  /* A document populates no root. */
  NoRoot,
  /* A document populates two roots. */
  TwoRoots,
  /* A document is the CodeSpecs projection, which is no specification. */
  Projection,
  /* Fragments of one root overlap. */
  Overlap,
  /* A synced class's positions in the Blueprint and its document cannot be
   * paired (invariant `SHARED-ANCHOR`). */
  Unpairable
};

/* The refusal's name as the corpus writes it (`sameRoot`, `noRoot`,
 * `twoRoots`, `projection`, `overlap`, `unpairable`). */
const char* specDocumentSetRefusalName(SpecDocumentSetRefusal r);

/* A document set that cannot be built, with the documents it names. */
class SpecDocumentSetError : public std::exception {
public:
  SpecDocumentSetError(SpecDocumentSetRefusal refusal,
                       std::vector<std::string> documents, std::string message,
                       std::string className = "");

  /* Why. */
  SpecDocumentSetRefusal refusal;
  /* The documents (or fragments) concerned, in the order given. */
  std::vector<std::string> documents;
  /* The prose for the reader. */
  std::string message;
  /* For SpecDocumentSetRefusal::Unpairable, the class; "" else. */
  std::string className;

  /* The canonical JSON form the corpus compares (no message):
   * `{refusal, documents[, className]}`. */
  std::string toJson() const;
  /* `SpecDocumentSetError(<refusal>): <message>`. */
  const char* what() const noexcept override { return what_.c_str(); }

private:
  std::string what_;
};

/* Why SpecDocumentSet::load cannot load its files. */
class SpecDocumentSetLoadError : public std::exception {
public:
  enum class Kind {
    /* A file cannot be read. */
    Read,
    /* A YAML file does not decode. */
    Decode,
    /* The documents do not make a set (`set` holds why). */
    Set
  };

  /* A Read or Decode error of `file`. */
  SpecDocumentSetLoadError(Kind kind, std::string file, std::string message);
  /* A Set error. */
  explicit SpecDocumentSetLoadError(SpecDocumentSetError set);

  Kind kind;
  /* Read / Decode: the file; "" for Set. */
  std::string file;
  /* Read / Decode: why; for Set the set error's message. */
  std::string message;
  /* Set: the refusal; unset else. */
  std::optional<SpecDocumentSetError> set;

  const char* what() const noexcept override { return what_.c_str(); }

private:
  std::string what_;
};

/* A class kept in sync between the Blueprint and a Phase 3 document: its
 * position in each root. */
struct SpecSyncPair {
  /* The class carrying `@SyncedWith` / `@DetailedIn`. */
  std::string className;
  /* Its section id: the name of the pair in findings and filters. */
  std::string sectionId;
  /* The anchor in the Blueprint root (list items written `<list>-*`). */
  std::string blueprintAnchor;
  /* The anchor in the Phase 3 root. */
  std::string detailAnchor;
  /* The Phase 3 root's class name. */
  std::string detailRoot;
  /* The class's `@SyncedWith`; unset when only `@DetailedIn` is declared. */
  std::optional<SpecSync> sync;

  /* `{pair, className, blueprint, detail, detailRoot}`. */
  std::string toJson() const;
  /* The same pair (by class and both anchors). */
  bool operator==(const SpecSyncPair& o) const;
  bool operator!=(const SpecSyncPair& o) const { return !(*this == o); }
};

/* ---- the set ------------------------------------------------------------ */

/* A document of the set, or a fragment given to it: its name and document. */
using SpecNamedDocument = std::pair<std::string, SpecDocument>;

/* A project's specification documents, one per root, read side by side. */
class SpecDocumentSet {
public:
  /* A set of `documents`, each named by the file name the tools use. Each
   * document populates exactly one root; two documents of one root, a
   * document with no populated root or with two, and the CodeSpecs projection
   * are refused (SpecDocumentSetError naming the documents), as is a model
   * whose synced positions cannot be paired. */
  SpecDocumentSet(const SpecModel& model,
                  std::vector<SpecNamedDocument> documents = {});

  /* A set from documents and fragments: those of one root are fragments of
   * one document, assembled in the order given (overlaps refused), the
   * document named by its first fragment's name. Throws SpecDocumentSetError.
   */
  static SpecDocumentSet
  fromFragments(const SpecModel& model,
                std::vector<SpecNamedDocument> fragments);

  /* Loads YAML or SOM Markdown files; files of one root are fragments and are
   * assembled first (refusing overlaps). Each document is named by its first
   * file's name. Throws SpecDocumentSetLoadError. */
  static SpecDocumentSet load(const SpecModel& model,
                              const std::vector<std::string>& files);

  /* The model the set is read with. */
  const SpecModel& model() const { return *model_; }
  /* The Blueprint's root class name: the root the others are `basedOn`; ""
   * when the model names none. */
  const std::string& blueprintRoot() const { return blueprintRoot_; }

  /* The Blueprint document, or null. */
  const SpecDocument* blueprint() const;
  /* The document of `rootType` (a type name or a section id), or null. */
  const SpecDocument* document(const std::string& rootType) const;
  /* The name of the document of `rootType` (a type name or a section id),
   * unset when the set has none. */
  std::optional<std::string> nameOf(const std::string& rootType) const;
  /* The populated roots, in model order. */
  std::vector<std::string> roots() const;
  /* The document names, in model order of their roots. */
  std::vector<std::string> names() const;
  /* Every Phase 3 root a pair names with no document yet: its pairs are "not
   * started", reported as such and never as findings. */
  std::vector<std::string> missingRoots() const;
  /* The anchor pairs, in the Blueprint's walk order. */
  const std::vector<SpecSyncPair>& pairs() const { return pairs_; }

  /* Adds or replaces a document (what `prefill` creates); refused like the
   * documents the constructor takes (throws SpecDocumentSetError). */
  void put(const std::string& name, SpecDocument document);
  /* Replaces the document named `name` without the checks of put (the writes
   * of `backfill` and `prefill`, which keep its root). */
  void replace(const std::string& name, SpecDocument document);
  /* The document named `name`, or null. */
  const SpecDocument* get(const std::string& name) const;
  /* The document named `name` to write, or null. */
  SpecDocument* getMut(const std::string& name);
  /* The root class name of the document named `name`, "" when the set has
   * none of that name. */
  std::string rootOf(const std::string& name) const;

private:
  std::optional<std::string> typeOf(const std::string& rootType) const;
  bool hasRoot(const std::string& type) const;

  const SpecModel* model_;
  std::string blueprintRoot_;
  /* Map nodes never move: the comparison caches by document address. */
  std::map<std::string, SpecDocument> documents_;
  std::map<std::string, std::string> rootOf_;
  std::vector<std::string> order_;
  std::vector<SpecSyncPair> pairs_;
};

/* ---- findings and the report -------------------------------------------- */

/* One side of a finding: where the place is and what it holds. */
struct SpecSyncPlace {
  /* The document's name, unset when the set has none for this side. */
  std::optional<std::string> document;
  /* The root's section id. */
  std::string root;
  /* The document path (for a place the document does not hold, the nearest
   * path it does: the list an element would be added to). */
  std::string path;
  /* The form field, "" for none. */
  std::string field;
  /* The value (read with pending marks rejected), unset when absent. */
  std::optional<std::string> value;
  /* Whether the value holds pending change marks. */
  bool pendingMarks = false;

  /* The value, "" when absent. */
  std::string valueOr() const { return value ? *value : std::string(); }
  /* `{root, path, document[, field][, value], pendingMarks}`. */
  std::string toJson() const;
  bool operator==(const SpecSyncPlace& o) const;
};

/* One finding of the set. */
struct SpecSyncFinding {
  SpecSyncCode code = SpecSyncCode::SharedValueDiffers;
  /* The pair's section id (the summary's or link's class for a cross check,
   * empty for a pending value outside every pair). */
  std::string pair;
  /* The Blueprint side (for a cross check, the side holding the link). */
  SpecSyncPlace blueprint;
  /* The Phase 3 side (for a cross check, the other end). */
  SpecSyncPlace detail;
  /* Which side holds the value. */
  SpecSyncHolder holder = SpecSyncHolder::Detail;
  /* How it is resolved. */
  SpecSyncResolution resolution = SpecSyncResolution::Backfill;
  /* Prose for the agent, in the canonical form every runtime writes (the
   * conformance corpus compares it). */
  std::string message;

  /* Whether it is reported only, not a finding. */
  bool isInfo() const { return resolution == SpecSyncResolution::Info; }
  /* `{code, pair, blueprint, detail, holder, resolution, message, info}`. */
  std::string toJson() const;
};

/* One document's own findings in a SpecSyncReport. */
struct SpecDocumentFindings {
  std::string name;
  /* validateDocument, its link checks included. */
  std::vector<SpecValidationError> errors;
};

/* The validation of a document set. */
struct SpecSyncReport {
  /* The findings in pair and path order, `info` entries included. */
  std::vector<SpecSyncFinding> findings;
  /* Each document's own findings (validateDocument, its link checks
   * included), in the set's order. */
  std::vector<SpecDocumentFindings> documentFindings;
  /* The Phase 3 roots with no document yet. */
  std::vector<std::string> notStarted;
  /* The pairs (by section id) whose Phase 3 document exists but holds nothing
   * beneath the pair's anchor: not started, like a missing document. */
  std::vector<std::string> notStartedPairs;

  /* The findings per code, `info` entries included, in code order (codes
   * without findings left out). */
  std::vector<std::pair<SpecSyncCode, std::size_t>> countsByCode() const;
  /* The findings per resolution, in resolution order (resolutions without
   * findings left out). */
  std::vector<std::pair<SpecSyncResolution, std::size_t>>
  countsByResolution() const;
  /* Whether there is no finding other than `info`. */
  bool clean() const;
  /* countsByCode as the canonical `[[code, count], ...]` form. */
  std::string countsByCodeJson() const;
  /* countsByResolution as the canonical `[[resolution, count], ...]` form. */
  std::string countsByResolutionJson() const;
  /* The canonical JSON form; every ordered value is a list. */
  std::string toJson() const;
};

/* The validation of `set`, with counts; `pairs` (set) keeps the findings of
 * those pairs (by section id) only. Writes nothing. */
SpecSyncReport
syncReport(const SpecDocumentSet& set,
           const std::optional<std::vector<std::string>>& pairs = std::nullopt);

/* ---- the comparison helpers --------------------------------------------- */

/* `raw` with every pending mark rejected, trimmed. */
std::string specSetReviewed(const std::string& raw);
/* Whether `raw` holds pending change marks. */
bool specSetIsPending(const std::string& raw);
/* Whether `a` and `b` are the same value of the field's type (`spec` null:
 * text). */
bool specSetSameTyped(const std::string& a, const std::string& b,
                      const FormFieldSpec* spec);
/* A value key (`c:` / `f:` / `h:` / `i:`) without its kind and field. */
std::string specSetStripKind(const std::string& key);

/* ---- the global rename -------------------------------------------------- */

/* Why renameId refuses. */
class SpecRenameError : public std::exception {
public:
  SpecRenameError(std::vector<std::string> documents, std::string message);

  /* The documents already holding the new id. */
  std::vector<std::string> documents;
  std::string message;

  /* `SpecRenameError: <message>`. */
  const char* what() const noexcept override { return what_.c_str(); }

private:
  std::string what_;
};

/* One value renameId changed. */
struct SpecRenameChange {
  std::string document;
  /* A list item (its section id) or the value's path. */
  std::string path;
  /* `sectionId` or `value` (a form field or content). */
  std::string kind;
  std::string oldValue;
  std::string newValue;
  /* The form field, "" for none. */
  std::string field;

  /* `{document, path[, field], kind, old, new}`. */
  std::string toJson() const;
};

/* Renames the section id `from` to `to` in every document of `set` at once:
 * the list element carrying it, and every value naming it as a whole token
 * (no letter, digit or hyphen on either side). Throws SpecRenameError,
 * nothing changed, when an element of any document already carries `to`.
 * Returns the changes, in document and path order. */
std::vector<SpecRenameChange>
renameId(SpecDocumentSet& set, const std::string& from, const std::string& to);

/* ---- small shared writers ----------------------------------------------- */

/* `errors` as `[{path, code, message}]`. */
std::string
specValidationErrorsJson(const std::vector<SpecValidationError>& errors);
/* The document's stores as canonical JSON (the shape the corpus compares). */
std::string specDocumentStoresJson(const SpecDocument& doc);

} // namespace som

#endif // SPEC_DOCUMENT_SET_HPP
