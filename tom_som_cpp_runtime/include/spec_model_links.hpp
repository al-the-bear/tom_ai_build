/* spec_model_links — the typed values of the link vocabulary
 * (`tom_specs_model_rules.md` §9.7), a port of the link readers of
 * `tom_som_dart_runtime/lib/src/spec_model.dart` (and the C
 * `spec_model_links.h`, Go `spec_model_links.go`, Rust `spec_model_links.rs`).
 *
 * They are read from the lossless `annotations` block (member and class
 * annotations: `@SyncedWith`, `@SummaryOf`, `@DerivedFrom`, `@ExtractsLinks`,
 * `@SameAs`) or from the curated `formFields[]` keys (the `Field` qualifiers
 * `derivedFrom:`, `inverseOf:`, `summaryOf:`). They follow KindLink: an enum
 * constant is read with its type prefix stripped (`LinkRelation.subset` ->
 * `subset`), a key the reader does not know is ignored, and an absent key takes
 * the annotation's default — so a meta written before a key existed loads
 * unchanged.
 *
 * An optional string argument that is absent (or no string) is unset; the
 * canonical JSON forms leave it out. A string -> string argument (`repeats`,
 * `map`, `set`) keeps the order the meta writes it in, as the reference's maps
 * do: it is a SpecStringPairs, never a sorted map (a repeated key keeps its
 * first position and its last value, as a decoded map would).
 *
 * This header holds the value types and their argument readers only; it is
 * included by `spec_model.hpp`, whose FormFieldSpec carries the qualifiers and
 * whose SpecField / SpecClass carry the accessors (`syncedWith()`,
 * `summaryOf()`, `derivedFrom()`, `extractsLinks()`, `sameAs()`). The
 * `toJson()` functions return compact JSON text.
 */
#ifndef SPEC_MODEL_LINKS_HPP
#define SPEC_MODEL_LINKS_HPP

#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"

namespace som {

/* ---- ordered string -> string pairs -------------------------------------- */

/* One entry of an ordered string -> string argument (`SummaryOf.repeats`,
 * `DerivedFrom.map`, `ExtractsLinks.set`): key, value. */
using SpecStringPair = std::pair<std::string, std::string>;

/* An ordered list of pairs, in the order the meta (or the writer) gave them. */
using SpecStringPairs = std::vector<SpecStringPair>;

/* The value of `key` in `pairs` (the last of a repeated key wins), or null. */
const std::string* specStringPairValue(const SpecStringPairs& pairs,
                                       const std::string& key);

/* Sets `key` to `value`: a key already present keeps its position and takes
 * the new value, a new key is appended (the write order an `addRow` keeps). */
void specStringPairsPut(SpecStringPairs& pairs, const std::string& key,
                        const std::string& value);

/* The pairs as a JSON object, in their order. */
std::string specStringPairsToJson(const SpecStringPairs& pairs);

/* A JSON value as text, the way the reference writes it (`true`, `null`, a
 * whole number without a fraction); a list or object as compact JSON. "null"
 * for a null `v`. */
std::string specLinkJsonText(const JsonRef& v);

/* ---- the link values ----------------------------------------------------- */

/* The relation of the elements of a list on two sides of a link, as the
 * annotated side reads it (`ListRelation`). */
struct SpecListRelation {
  /* The list or multi-valued reference field the relation is about. */
  std::string place;
  /* `equal` (the default), `subset` or `superset` (the `LinkRelation` constant
   * name). */
  std::string relation = "equal";
  /* The filter selecting the elements the relation applies to (the
   * SpecPlaceFilter grammar); unset for all of them. */
  std::optional<std::string> where;

  static SpecListRelation fromArguments(const JsonRef& args);
  std::string toJson() const;
};

/* `@SyncedWith(document, {detailOnly, heldHere, relations, note})`: the
 * annotated section is kept in sync with the section of the same id in
 * `document`. On a class, absent means "not declared yet", not "nothing
 * shared". */
struct SpecSync {
  /* The other document's root class name. */
  std::string document;
  /* The places only `document` carries. */
  std::vector<std::string> detailOnly;
  /* The places whose value this document holds. */
  std::vector<std::string> heldHere;
  /* The lists whose relation is not `equal`. */
  std::vector<SpecListRelation> relations;
  /* The annotation's free-text note, unset when it carries none. */
  std::optional<std::string> note;

  static SpecSync fromArguments(const JsonRef& args);
  std::string toJson() const;
};

/* `@SummaryOf` on a member, or the `summaryOf:` qualifier of a form field: the
 * annotated list or reference field summarises a detailed list. */
struct SpecSummaryOf {
  /* The detailed list, `<LIST-ID>` (a `/` path where needed). */
  std::string detail;
  /* The root class name of the document holding `detail`; unset: this one. */
  std::optional<std::string> document;
  /* The summary element's field naming its detail element; unset: the summary
   * element carries the detail element's own section id. */
  std::optional<std::string> match;
  /* `equal`, `subset` (the default) or `superset`. */
  std::string relation = "subset";
  /* Summary place -> detail place for every value the summary repeats, in the
   * meta's order. */
  SpecStringPairs repeats;
  std::optional<std::string> note;

  static SpecSummaryOf fromArguments(const JsonRef& args);
  std::string toJson() const;
};

/* `@DerivedFrom` on a member, or the `derivedFrom:` qualifier of a form field:
 * the value is derived from other places. */
struct SpecDerivation {
  /* `copy` (the default), `rows` or `lookup` (the `DerivationKind` constant
   * name). */
  std::string kind = "copy";
  /* For copy, the place copied; for rows / lookup, the rows read. */
  std::string source;
  /* For rows, which rows count (the SpecPlaceFilter grammar); unset for all. */
  std::optional<std::string> where;
  /* For rows / lookup, the row places collected. */
  std::vector<std::string> take;
  /* For rows / lookup, the row field compared with this element's `by`. */
  std::optional<std::string> key;
  /* For rows / lookup, this element's field holding the key. */
  std::optional<std::string> by;
  /* For a list member, target element place <- row place, in the meta's
   * order. */
  SpecStringPairs map;
  /* For lookup, the row field ordering the rows, compared as a version
   * (specCompareVersions); the row holding the highest wins. Unset: the last
   * row in list order. */
  std::optional<std::string> newest;
  std::optional<std::string> note;

  static SpecDerivation fromArguments(const JsonRef& args);
  std::string toJson() const;
};

/* Compares two version strings as `DerivedFrom.lookup(newest:)` orders rows:
 * trimmed, split at `.`, `-` and `+`; two numeric parts compare as numbers,
 * any other pair byte-wise as text; a version that is a prefix of the other
 * is the lower (`1.2` before `1.2.1`), and an empty value is lower than any
 * other. Answers a negative number, zero or a positive number. */
int specCompareVersions(const std::string& a, const std::string& b);

/* The `inverseOf:` qualifier of a reference form field: the other ends of the
 * link. */
struct SpecInverseOf {
  /* The other ends, `<FORMSECTIONID>.<field>`; `["@self"]` for the symmetric
   * form. */
  std::vector<std::string> fields;
  /* Only values (or rows) matching this filter have an inverse; unset for
   * all. */
  std::optional<std::string> where;

  static SpecInverseOf fromArguments(const JsonRef& args);
  /* Whether the link is stored on both entries in the same field
   * (`InverseOf.symmetric`). */
  bool symmetric() const;
  std::string toJson() const;
};

/* `@ExtractsLinks` on a list of link rows: ids named in text get rows. A
 * member may carry it more than once. */
struct SpecExtractsLinks {
  /* The row's `refersTo` field receiving a found id. */
  std::string ref;
  /* The text places searched for ids. */
  std::vector<std::string> from;
  /* The values every generated row gets, in the meta's order. */
  SpecStringPairs set;
  /* `generate` (the default) or `warn` (the `ExtractMode` constant name). */
  std::string mode = "generate";
  std::optional<std::string> note;

  static SpecExtractsLinks fromArguments(const JsonRef& args);
  std::string toJson() const;
};

/* `@SameAs({holder, note})` on a section member: the member holds a copy of
 * the section the same document holds at another position, the holder
 * (specSameAsBindings in `spec_place.hpp` finds it per document). */
struct SpecSameAs {
  /* The holder's section-id path, its last ids as far as needed
   * (`ACPLN/ACRITL`); unset: the one other position of the class. */
  std::optional<std::string> holder;
  std::optional<std::string> note;

  static SpecSameAs fromArguments(const JsonRef& args);
  std::string toJson() const;
};

} // namespace som

#endif // SPEC_MODEL_LINKS_HPP
