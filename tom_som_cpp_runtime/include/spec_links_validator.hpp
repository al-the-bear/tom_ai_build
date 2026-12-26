/* spec_links_validator — the link checks of one document
 * (`tom_specs_model_rules.md` §9.7): validateLinks holds a document's values to
 * the link annotations of the model — derived values to their sources,
 * summaries to their detail lists, each end of a link to the other, the ids
 * named in a text to the link rows, and a `@SameAs` copy to its holder. A port
 * of `tom_som_dart_runtime/lib/src/spec_links_validator.dart` (and the C
 * `spec_links_validator.h`, Go `spec_links_validator.go`, Rust
 * `spec_links_validator.rs`).
 *
 * Values are read in their reviewed state: a value holding pending change
 * marks is read with every mark rejected, and listed as `linkValuePending`. A
 * `@SummaryOf` naming another document is skipped here; the document set
 * checks it.
 *
 * Ownership: a SpecLinkValidator borrows its model and document, which must
 * outlive it; every result it hands out is owned.
 */
#ifndef SPEC_LINKS_VALIDATOR_HPP
#define SPEC_LINKS_VALIDATOR_HPP

#include <map>
#include <optional>
#include <set>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <utility>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_place.hpp"
#include "spec_reflection.hpp"
#include "spec_validator.hpp"

namespace som {

/* Runs the link checks of `doc` against `model`; the findings sorted by path,
 * then by code (declaration order, specValidationCodeIndex), then by
 * message. */
std::vector<SpecValidationError> validateLinks(const SpecModel& model,
                                               const SpecDocument& doc);

/* Every concrete path of `pattern` in `doc`: each `<list>-*` segment expanded
 * over the document's items. */
std::vector<std::string> specExpandPattern(const SpecDocument& doc,
                                           const std::string& pattern);

/* `place` resolved under `anchor`, unset when it does not parse or resolve. */
std::optional<SpecPlaceResolution>
specResolvePlaceAt(const SpecReflection& refl, const std::string& place,
                   const std::string& anchor);

/* `place` resolved for a link annotated at `anchor`, as the link checks and
 * the rendition's `linked` marker (SOM §11.11) read it: a `./` place beneath
 * the nearest list element of `anchor`; any other place inside `anchor`'s
 * subtree when it is there, else anywhere beneath the document root `root` — a
 * bare id wherever it is reached once, a `/` path from the section its first
 * segment names, through the first item `doc` holds of a list there (`doc`
 * null: such a path does not resolve). Unset when it does not resolve. */
std::optional<SpecPlaceResolution>
specResolveLinkPlace(const SpecReflection& refl, const SpecDocument* doc,
                     const std::string& place, const std::string& root,
                     const std::string& anchor);

/* The comma-separated ids of `value`, trimmed, empty ones dropped. */
std::vector<std::string> specLinkIds(const std::string& value);

/* The field a resolved value place names for a write: the form field, the
 * headline's reserved field (kSpecHeadlineField), or "" for content. */
std::string specLinkFieldOf(const SpecPlaceResolution& r);

/* The fix kinds of SpecLinkFix. */
/* Set the value at `path` / `field`. */
inline constexpr const char* kSpecLinkFixSet = "set";
/* Add `value` to the ids of the reference field. */
inline constexpr const char* kSpecLinkFixAppend = "append";
/* Add a row to the list at `path`. */
inline constexpr const char* kSpecLinkFixAddRow = "addRow";
/* Remove the row at `path`. */
inline constexpr const char* kSpecLinkFixRemoveRow = "removeRow";
/* Make the list at `path` hold one element per tuple. */
inline constexpr const char* kSpecLinkFixList = "list";
/* Write the copy at `path` from `holder`. */
inline constexpr const char* kSpecLinkFixCopy = "copy";

/* What derive-fields would write for one link finding (collected by
 * SpecLinkValidator beside the finding).
 *
 * Kinds: `set` (the value at `path` / `field`, `field` "": content), `append`
 * (add `value` to the ids of the reference field), `addRow` (add a row to the
 * list at `path`: `<member>#<field>` -> value in `values`), `removeRow` (the
 * row at `path`; `empty`: it holds no value already), `list` (make the list at
 * `path` hold one element per tuple of `tuples`), `copy` (write the copy at
 * `path` from `holder`). */
struct SpecLinkFix {
  /* The derive-fields step that writes it (1: rows and ids, 2: values). */
  long long step = 0;
  std::string kind;
  std::string path;
  std::string field;
  std::string value;
  std::map<std::string, std::string> values;
  std::vector<std::map<std::string, std::string>> tuples;
  std::string holder;
  bool empty = false;
  /* The keys of `values` in the order they were written (an `addRow` writes
   * its values in this order); empty: sorted. */
  std::vector<std::string> valueKeys;
  /* The target places of each tuple of `tuples`, in the derivation's order;
   * empty: sorted. */
  std::vector<std::string> tupleKeys;

  /* Sets the value at `path` / `field` ("" content) to `value`. */
  static SpecLinkFix set(long long step, const std::string& path,
                         const std::string& field, const std::string& value);
  /* Adds `value` to the ids of the reference field at `path` / `field`. */
  static SpecLinkFix append(const std::string& path, const std::string& field,
                            const std::string& value);
  /* Adds a row to the list at `path`: `<member>#<field>` (or `<member>`, a
   * content value) -> value. */
  static SpecLinkFix addRow(long long step, const std::string& path,
                            std::map<std::string, std::string> values);
  /* Removes the row at `path`; `empty`: it holds no value already. */
  static SpecLinkFix removeRow(const std::string& path, bool empty);
  /* Makes the list at `path` hold one element per tuple (target place ->
   * value). */
  static SpecLinkFix
  list(const std::string& path,
       std::vector<std::map<std::string, std::string>> tuples);
  /* Writes the copy at `path` from the holder. */
  static SpecLinkFix copy(const std::string& path, const std::string& holder);

  /* `values[key] = value`, recording a new key in `valueKeys`. */
  void putValue(const std::string& key, const std::string& value);

  /* The keys of `values` in their written order (sorted when the order was
   * not recorded). */
  std::vector<std::string> orderedValueKeys() const;
  /* The target places of the tuples in the derivation's order (sorted when
   * the order was not recorded). */
  std::vector<std::string> orderedTupleKeys() const;

  /* The fix as JSON, unset parts left out (for comparing runtimes):
   * `{step, kind, path, ...}` — `field` (null for content) and `value` for
   * set / append, `values` for addRow, `empty` for removeRow, `tuples` for
   * list, `holder` for copy. */
  std::string toJson() const;
};

/* One value of a subtree: its path and its value. */
struct SpecSubtreeValue {
  std::string path;
  std::string value;
};

/* The link checker of one document: validateLinks runs it, derive-fields
 * reads its `fixes` and value readers. */
class SpecLinkValidator {
public:
  /* The link checker of `doc` against `model`; `readProposed` reads values
   * with their pending marks accepted (the proposal), as derive-fields does
   * in a document under review, instead of the reviewed state — no value is
   * then listed as pending. */
  SpecLinkValidator(const SpecModel& model, const SpecDocument& doc,
                    bool readProposed = false, bool proposeUnbackedRows = true);

  /* What derive-fields would write for each finding, collected beside it. */
  std::vector<SpecLinkFix> fixes;
  /* The findings, in the order they were found. */
  std::vector<SpecValidationError> errors;
  /* The effective section id per list item path (writable by
   * derive-fields). */
  std::unordered_map<std::string, std::string> itemIds;
  /* See the constructor. */
  bool readProposed = false;
  /* Whether a stored reference list naming ids no row gives gets the
   * missing rows proposed (`derivedValueUnbacked`). Either way the value
   * keeps the ids; off, only an id a row of the baseline gave
   * (`baselineValues`) follows the rows. */
  bool proposeUnbackedRows = true;
  /* The derived values of the document before the caller changed its rows
   * (`path#field` -> value), or null. Borrowed; set before run(). */
  const std::map<std::string, std::string>* baselineValues = nullptr;
  /* Every derived value this check computed (`path#field` -> value). */
  std::map<std::string, std::string> derivedValues;
  /* The places, `<path>#<field>`, derived by a lookup with `newest`: they
   * follow the revision history (the header's version, date and author), so
   * a release in work writes them plain. */
  std::set<std::string> historyPlaces;

  const SpecModel& model() const { return *model_; }
  const SpecDocument& doc() const { return *doc_; }
  const SpecReflection& refl() const { return refl_; }

  /* Runs every link check. */
  SpecLinkValidator& run();

  /* Records one finding, once. */
  void report(const std::string& code, const std::string& path,
              const std::string& message);

  /* ---- reading values ---------------------------------------------------- */

  /* The value of form field `field` at `path` (derived first, then
   * reviewed). */
  std::string formValue(const std::string& path, const std::string& field);
  /* The content value at `path` (derived first, then reviewed). */
  std::string contentValue(const std::string& path);
  /* The headline at `path`, reviewed. */
  std::string headlineValue(const std::string& path);
  /* The effective section id of the list item at `itemPath`. */
  std::string itemId(const std::string& itemPath);
  /* Whether `path` is a complex list item. */
  bool isItem(const std::string& path);
  /* The value a resolved place holds at its concrete path. */
  std::string value(const SpecPlaceResolution& r, const std::string& path);
  /* Every concrete path of a resolved pattern. */
  std::vector<std::string> expand(const std::string& pattern) const;
  /* `place` resolved under `anchor`, unset when it does not resolve. */
  std::optional<SpecPlaceResolution> at(const std::string& place,
                                        const std::string& anchor) const;
  /* The values a row's own forms (`<row>/<member>`) hold in `field`. */
  std::vector<std::string> ownValues(const std::string& row,
                                     const std::string& field);
  /* The nearest list item at or above `path` (itself included), unset when
   * there is none. */
  std::optional<std::string> nearestItem(const std::string& path);
  /* The value of `place` resolved under the concrete `anchor` ("" when it
   * does not resolve to exactly one path). */
  std::string placeValue(const std::string& place, const std::string& anchor);
  /* The entries a reference field names, by its `refersTo` registries: id ->
   * item path. An entry of `<X>.@sectionId` is named by its section id, one of
   * `<X>.<field>` by the value its own forms hold in that field. */
  std::map<std::string, std::string>
  entries(const std::vector<std::string>& refersTo);
  /* How a text names the entries of a registry (`aliases`). */
  struct Aliases {
    /* Every word that names an entry -> the entry's id. */
    std::map<std::string, std::string> ids;
    /* The prefixes of the entries' headline numbers (`FR`, `TR`). */
    std::set<std::string> prefixes;
  };
  /* How a text names the entries of `refersTo`: by id, or by the number its
   * headline starts with (`FR-74` for `FRE-REQU-ITEM-SHARING`, whose headline
   * is `FR-74 — Item sharing`). `ids` maps each id to itself and each number
   * one entry carries to that entry's id (a number two entries carry names
   * neither, and an id is never taken for a number); `prefixes` are the
   * numbers' prefixes (`FR`), which make a word a number. */
  const Aliases& aliases(const std::vector<std::string>& refersTo);
  /* How the registry key `target` (`<X>.@sectionId` or `<X>.<field>`) names
   * the entry at `item`; unset when it does not. */
  std::optional<std::string> identity(const std::string& item,
                                      const std::string& target);
  /* Every value beneath `root` (itself included), keyed by its path relative
   * to `root` with list items written by their section id, so two subtrees
   * compare element by element. */
  std::map<std::string, SpecSubtreeValue> subtree(const std::string& root);
  /* Whether anything beneath `path` holds a value (marks included). */
  bool holdsValue(const std::string& path);
  /* Every `@SameAs` copy of the document with its holder, as concrete paths
   * (copy, holder) (deriveFields puts each copy's lists in its holder's
   * order). */
  std::vector<std::pair<std::string, std::string>> sameAsPairs() const;

private:
  struct Instance;
  struct Scalar;

  bool populated(const std::string& seg) const;
  void walk(const SpecClass& cls, const std::string& path,
            const std::string& root, std::vector<Instance>& out,
            const std::set<std::string>& onPath) const;
  std::string memberPath(const Instance& i, const SpecField& f) const;
  std::string reviewed(const std::string* raw, const std::string& path,
                       const std::string& what);
  std::string computeItemId(const std::string& itemPath) const;
  std::optional<SpecPlaceResolution> global(const std::string& place,
                                            const std::string& root,
                                            const std::string& anchor) const;
  bool passes(const std::optional<std::string>& where, const std::string& row);

  void checkDerivations(const std::vector<Instance>& instances);
  std::optional<std::vector<std::string>> rows(const SpecDerivation& d,
                                               const std::string& anchor,
                                               const std::string& root);
  std::optional<std::string> derive(const SpecDerivation& d,
                                    const std::string& anchor,
                                    const std::string& root,
                                    const FormFieldSpec* spec,
                                    const std::string& targetPath);
  bool checkUnbacked(const SpecDerivation& d, const std::string& anchor,
                     const std::string& root, const FormFieldSpec* spec,
                     const std::string& path, const std::string& field,
                     const std::string& have, const std::string& want);
  void checkDerivedList(const Instance& i, const std::string& listPath,
                        const SpecDerivation& d);

  std::optional<std::vector<std::pair<std::string, std::string>>>
  detailElements(const SpecSummaryOf& s, const std::string& root,
                 const std::string& anchor);
  void checkSummary(const Instance& i, const SpecField& f);
  void checkRepeats(const SpecSummaryOf& s, const std::string& row,
                    const std::string& detail);
  void checkFieldSummary(const Instance& i, const std::string& form,
                         const FormFieldSpec& ff, const SpecSummaryOf& s);

  std::optional<std::string> owner(const std::string& path,
                                   const std::set<std::string>& classes);
  std::optional<std::string>
  firstIdentity(const std::string& owner,
                const std::vector<std::string>& refersTo);
  /* `entries` with the aliases a reference may name an entry by (rule 8 of
   * `tom_specs_model_rules.md` §6.2: the headline number or the whole
   * headline of an entry of a `@sectionId` registry, when unique): name ->
   * item path. */
  const std::map<std::string, std::string>&
  refEntries(const std::vector<std::string>& refersTo);
  /* Whether one of the references in `value` (by `refersTo`) names the entry
   * at `item` — by its id `id` or by an alias. */
  bool namesEntry(const std::string& value,
                  const std::vector<std::string>& refersTo,
                  const std::string& item, const std::string& id);
  void checkInverse(const std::string& form, const FormFieldSpec& ff,
                    const SpecInverseOf& inv);
  void checkSymmetric(const std::string& form, const FormFieldSpec& ff,
                      const SpecInverseOf& inv, const std::string& value,
                      const std::map<std::string, std::string>& entries);
  bool isCounterpart(const std::string& p, const FormFieldSpec& ff,
                     const SpecInverseOf& inv, const std::string& filterField,
                     const std::set<std::string>& whereValues,
                     const std::string& a, const std::string& aId);

  void checkExtracts(const Instance& i, const SpecField& f);
  const FormFieldSpec* refSpecFromModel(const SpecField& list,
                                        const std::string& ref) const;

  void checkSameAs(const std::string& rootType);
  std::string subtreeKey(const std::string& root, const std::string& path);
  bool compareSubtrees(const std::string& copy, const std::string& holder);
  std::vector<std::string> ownForms(const std::string& row) const;

  const SpecModel* model_;
  const SpecDocument* doc_;
  SpecReflection refl_;

  std::unordered_set<std::string> reported_;
  /* The rows proposed so far in this check (their signatures): a link
   * unbacked at both ends is proposed once. */
  std::set<std::string> proposedRows_;
  std::unordered_set<std::string> pending_;
  /* The derived values computed so far (`path#field` -> value), read before
   * the stored value so a derivation from a derived place sees its derived
   * value. */
  std::unordered_map<std::string, std::string> derived_;
  std::unordered_map<std::string, bool> items_;
  std::optional<std::unordered_map<std::string, std::vector<std::string>>>
      formsByOwner_;
  std::unordered_map<std::string, std::map<std::string, std::string>>
      entriesCache_;
  std::unordered_map<std::string, Aliases> aliasesCache_;
  std::unordered_map<std::string, std::map<std::string, std::string>>
      refEntriesCache_;
  std::optional<std::unordered_set<std::string>> valued_;
};

} // namespace som

#endif // SPEC_LINKS_VALIDATOR_HPP
