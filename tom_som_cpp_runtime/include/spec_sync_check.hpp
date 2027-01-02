/* spec_sync_check — the cross-product check over shared sections
 * (`tom_specs_model_rules.md` §9.7.1, `tom_specs_release_cycles.md`
 * §RCY-SYN-CHK): two products that share an interface each hold it in their
 * own specification, declared one interface by an entry of each side's shared
 * sections register (`SHSEC`).
 *
 * syncCheck is pure: it takes both sides' document sets and the agreed
 * versions as data and answers one verdict per shared section. Reading the
 * release folders and the agreed extracts, and writing the agreed versions,
 * are the caller's (`tomspecs :spec-sync-check`, `:spec-sync-agree`).
 *
 * A port of the Dart reference `release/spec_sync_check.dart`; the JSON forms
 * are the corpus's, key order included. */
#ifndef SPEC_SYNC_CHECK_HPP
#define SPEC_SYNC_CHECK_HPP

#include <map>
#include <optional>
#include <string>
#include <vector>

#include "spec_document.hpp"
#include "spec_document_set.hpp"
#include "spec_model.hpp"

namespace som {

/* The verdict on one shared section. */
enum class SpecSyncVerdict {
  /* Both copies agree with the agreed version (under `subset`: our copy is
   * contained in the partner's). */
  Equal,
  /* Only our copy differs from the agreed version: the partner follows. */
  ChangedHere,
  /* Only the partner's copy differs from the agreed version: we follow. */
  ChangedThere,
  /* Both copies differ from the agreed version, and differently; without an
   * agreed version, the two copies differ (settled once). */
  Conflict,
  /* Declared on one side only, the two declarations do not pair, or a
   * declared path does not resolve. */
  OneSided,
  /* The comparable values agree, but a place exists in one side's model
   * version only: reported, never a difference. */
  NotComparable,
  /* The partner's document set was not given or not readable. */
  PartnerUnavailable,
};

/* Every verdict, in declaration order. */
const std::vector<SpecSyncVerdict>& specSyncVerdicts();
/* The verdict's name as the corpus writes it (`changedHere`, ...). */
const char* specSyncVerdictName(SpecSyncVerdict v);

/* The verdicts that are no difference (`equal`, `notComparable`). */
const std::vector<SpecSyncVerdict>& syncCleanVerdicts();

/* The section id of the Solution Blueprint's root, which holds the register.
 */
inline constexpr const char* kSyncBlueprintSectionId = "SBP";
/* The section id of the shared sections register's list. */
inline constexpr const char* kSharedSectionsListId = "SHSEC-SHAR-LST";

/* One entry of a shared sections register (`SHSEC`). */
struct SpecSharedSection {
  /* The entry's path and its id (`SHSEC-SHAR-<n>`). */
  std::string path, id;
  /* The share's name: the entry's headline. */
  std::optional<std::string> name;
  /* The form's values as written. */
  std::optional<std::string> localSection, partnerProduct, partnerSection, role;
  /* `equal` (the default when empty) or `subset`. */
  std::string relation = "equal";
  /* The release whose agreed extract holds the last agreed state. */
  std::optional<std::string> agreedVersion;

  /* The path of the entry's form. */
  std::string formPath() const { return path + "/content"; }
  /* The canonical JSON form. */
  std::string toJson() const;
};

/* The shared sections register of `set`: every entry of every
 * `SHSEC-SHAR-LST` list of its documents (the Blueprint first), each id once,
 * in list order. */
std::vector<SpecSharedSection> sharedSectionsOf(const SpecDocumentSet& set);

/* One side of a check: a product and its document set (borrowed), read with
 * its own model. */
struct SpecSyncSide {
  std::string product;
  const SpecDocumentSet* set = nullptr;
  /* The model version stamp its documents were read with, when known. */
  std::optional<std::string> modelVersion;

  SpecSyncSide(std::string product, const SpecDocumentSet& set,
               std::optional<std::string> modelVersion = std::nullopt)
      : product(std::move(product)), set(&set),
        modelVersion(std::move(modelVersion)) {}
  /* The side's model. */
  const SpecModel& model() const { return set->model(); }
};

/* The agreed version of one shared section: a fragment holding the section at
 * `path`, read with `model` (null: our side's). */
struct SpecSyncAgreed {
  SpecDocument document;
  std::string path;
  const SpecModel* model = nullptr;
};

/* One difference of a shared section: a value at `path` (relative to the
 * section, list items by stored section id), `old` and `newValue` (unset:
 * absent on that side). */
struct SpecSyncDiffEntry {
  std::string path;
  std::optional<std::string> old, newValue;
  std::string toJson() const;
};

/* The verdict on one shared section. */
struct SpecSyncSectionResult {
  /* The register entry's id on the side that declares it (`side`). */
  std::string section;
  /* `ours` or `partner`. */
  std::string side;
  std::optional<std::string> ourPath, partnerPath;
  std::string relation = "equal";
  std::optional<std::string> role;
  SpecSyncVerdict verdict = SpecSyncVerdict::Equal;
  /* Why, for `oneSided`, `notComparable` and `partnerUnavailable`. */
  std::optional<std::string> reason;
  std::vector<SpecSyncDiffEntry> entries;
  /* The places only one side's model version has, relative to the section. */
  std::vector<std::string> notComparable;
  /* The change items the section's headings name, ours and the partner's. */
  std::vector<std::string> ourChangeItems, partnerChangeItems;
  /* Whether an agreed version was compared with. */
  bool agreed = false;
  std::string toJson() const;
};

/* What syncCheck answers. */
struct SpecSyncResult {
  std::string product, partnerProduct;
  bool partnerAvailable = false;
  /* Ours in register order, then the ones only the partner declares. */
  std::vector<SpecSyncSectionResult> sections;

  /* Whether every section is `equal` or `notComparable`. */
  bool clean() const;
  /* The number of sections per verdict, every verdict named, in order. */
  std::vector<std::pair<std::string, int>> counts() const;
  std::string toJson() const;
};

/* Checks the shared sections `ours` declares with `partnerProduct` against the
 * partner's copies (`partner`; null: not given or not readable) and the
 * agreed versions (`agreed`, by our register entry's id); `only` (a
 * synchronization point's sections) keeps only those of our entries and
 * leaves out the partner's unpaired ones. See the Dart `syncCheck`. */
SpecSyncResult
syncCheck(const SpecSyncSide& ours, const SpecSyncSide* partner,
          const std::string& partnerProduct,
          const std::map<std::string, SpecSyncAgreed>& agreed = {},
          const std::optional<std::vector<std::string>>& only = std::nullopt);

/* A section of a document set: the document's name and the section's storage
 * path. */
struct SpecResolvedSection {
  std::string document, path;
};

/* The section `path` names in `set`, or nullopt when no document holds values
 * under it. A segment may name a list item by its position or by its section
 * id (stored or positional). */
std::optional<SpecResolvedSection>
resolveSharedSection(const SpecDocumentSet& set,
                     const std::optional<std::string>& path);

/* Every value of the section at `path` of `doc`, keyed relative to it: a
 * content leaf by its relative path, a form field `<form path>#<field>`, a
 * headline `<path>@headline`; a list item's segment `<list>[<stored id>]`.
 * Derived places are left out, empty values are absent, texts read as the
 * release has them. */
std::map<std::string, std::string> sharedSectionValues(const SpecModel& model,
                                                       const SpecDocument& doc,
                                                       const std::string& path);

/* A fragment of an extract (SOM §12.9): the document `name` of the set (its
 * root `rootType`) with only the `referenced` entries kept, in their own model
 * places. */
struct SpecExtractFragment {
  std::string name;
  std::string rootType;
  SpecDocument document;
  std::vector<std::string> referenced;
};

/* An extract: `document` holding the section at `path` and the `referenced`
 * entries of its own document, `fragments` the entries of the other documents
 * of the set, `external` the ids named but found in no document. */
struct SpecSectionExtract {
  SpecDocument document;
  std::string path;
  std::vector<std::string> referenced;
  std::vector<std::string> external;
  /* A fragment per other document of the set holding referenced entries, in
   * the set's order. */
  std::vector<SpecExtractFragment> fragments;
};

/* The extract of the section at `path` of `doc` (`tom_specs_model_rules.md`
 * §9.7.1; SOM §12.9): a document holding the section's subtree and, one level
 * deep, the list entries its reference fields name.
 *
 * An id `doc` holds no entry of is looked up in the other documents of `set`
 * (the release's documents; `doc` itself, when the set holds it, is passed
 * over): the first document that holds it gives the entry, the Blueprint
 * looked in last. Each document that gives an entry becomes a fragment of its
 * own, in the set's order: the document with only those entries kept. The ids
 * no document holds are answered in `external`. */
SpecSectionExtract sectionExtract(const SpecModel& model,
                                  const SpecDocument& doc,
                                  const std::string& path,
                                  const SpecDocumentSet* set = nullptr);

/* The documents of an extract's text (SOM §12.9), in order: the text split at
 * each line that is `---` alone (a YAML document separator), each part as
 * written; a text without one is one document. The first part is always
 * answered, a later one only when it is not blank. */
std::vector<std::string> extractBodyDocuments(const std::string& text);

/* `fragment`, an extract of the section at `path`, with each list item along
 * `path` at the position `path` names (found by the stored section id
 * `reference` holds there). Changes `fragment` and returns it. */
SpecDocument& alignExtract(const SpecModel& model, SpecDocument& fragment,
                           const SpecDocument& reference,
                           const std::string& path);

} // namespace som

#endif // SPEC_SYNC_CHECK_HPP
