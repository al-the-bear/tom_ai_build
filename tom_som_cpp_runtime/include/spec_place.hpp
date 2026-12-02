/* spec_place — places and filters of the link vocabulary
 * (`tom_specs_model_rules.md` §9.7): the grammar every link annotation names
 * places in, parsed once and resolved under an anchor through SpecReflection —
 * a port of `tom_som_dart_runtime/lib/src/spec_place.dart` (and the C
 * `spec_place.h`, Go `spec_place.go`, Rust `spec_place.rs`).
 *
 * - A place names a section, a list, a form field, a heading, a content value
 *   or a registry id: `FRED.description`, `FRE.@headline`, `FRE-REQU-LST`,
 *   `./RQDEP`, `FRE/REQDEP/RQDEP.description`, `<SECTIONID>.@content`,
 *   `<SECTIONID>.@sectionId` (SpecPlace).
 * - A filter selects entries by one of their form values: `<SECTIONID>`,
 *   `./<SECTIONID>`, `<SECTIONID>.<field>=<value>` with `|` between
 *   alternatives (`FRE.priority=must|should`) (SpecPlaceFilter). `countOf` and
 *   every `where:` read it.
 *
 * Resolution is value-free, like SpecReflection: it says where in a document
 * the place is stored, with every list item below the anchor written
 * `<list>-*`, and never reads a value.
 */
#ifndef SPEC_PLACE_HPP
#define SPEC_PLACE_HPP

#include <exception>
#include <optional>
#include <string>
#include <vector>

#include "spec_model.hpp"
#include "spec_reflection.hpp"

namespace som {

/* What a resolved place is. */
inline constexpr const char* kSpecPlaceKindSection = "section";      // a section, whole
inline constexpr const char* kSpecPlaceKindList = "list";            // a `-LST` container
inline constexpr const char* kSpecPlaceKindForm = "form";            // a form member
inline constexpr const char* kSpecPlaceKindFormField = "formField";  // one field of a form
inline constexpr const char* kSpecPlaceKindHeadline = "headline";    // `.@headline`
inline constexpr const char* kSpecPlaceKindContent = "content";      // `.@content` / a content member
inline constexpr const char* kSpecPlaceKindSectionId = "sectionId";  // `.@sectionId`

/* Why a place or filter does not parse or resolve. */
/* The text is not a place (or not a filter) of the grammar. */
inline constexpr const char* kSpecPlaceProblemMalformed = "malformed";
/* The anchor path resolves to no section of the model. */
inline constexpr const char* kSpecPlaceProblemAnchorUnresolved = "anchorUnresolved";
/* The place is `./`-scoped, but no list element lies at or above the anchor. */
inline constexpr const char* kSpecPlaceProblemNotScoped = "notScoped";
/* No section with the place's id (and `/` path) lies in the scope. */
inline constexpr const char* kSpecPlaceProblemUnresolved = "unresolved";
/* The place's id is reached at more than one position in the scope. */
inline constexpr const char* kSpecPlaceProblemAmbiguous = "ambiguous";
/* The named field is no form field of the section. */
inline constexpr const char* kSpecPlaceProblemNoSuchField = "noSuchField";
/* `.@content` names a section that holds no content value. */
inline constexpr const char* kSpecPlaceProblemNoContent = "noContent";
/* `.@sectionId` names a section that is no list element. */
inline constexpr const char* kSpecPlaceProblemNotListElement = "notListElement";
/* A slot starting with `@` other than `@headline`, `@content`, `@sectionId`. */
inline constexpr const char* kSpecPlaceProblemReservedSlot = "reservedSlot";

/* A place or filter that does not parse or resolve, with the reason.
 *
 * `problem` is one of the kSpecPlaceProblem* constants — the corpus compares
 * it, never the message. It is "" for the one failure that is no place
 * problem: an ancestor of the anchor that resolves to no class (the reference
 * fails on it with a null check). */
class SpecPlaceError : public std::exception {
 public:
  SpecPlaceError(std::string problem, std::string text, std::string message);

  /* What went wrong (a kSpecPlaceProblem* constant), "" when no place
   * problem. */
  const std::string& problem() const { return problem_; }
  /* The place or filter as written. */
  const std::string& text() const { return text_; }
  /* The prose for the reader. */
  const std::string& message() const { return message_; }
  /* Whether this is a place problem rather than a model that cannot hold the
   * anchor's scope. */
  bool isPlaceProblem() const { return !problem_.empty(); }
  /* `SpecPlaceException(<problem>): "<text>" <message>`, or the message alone
   * when no place problem. */
  const char* what() const noexcept override { return what_.c_str(); }

 private:
  std::string problem_;
  std::string text_;
  std::string message_;
  std::string what_;
};

struct SpecPlaceResolution;

/* A place as written: `./` scope, `/` segments, section id and slot. */
struct SpecPlace {
  /* The text it was parsed from. */
  std::string text;
  /* Whether it is written `./...`: resolved beneath the nearest list element
   * at or above the anchor. */
  bool scoped = false;
  /* The section ids written before the last `/`, which the path to the place
   * holds in this order. */
  std::vector<std::string> prefix;
  /* The section id the place names. */
  std::string sectionId;
  /* The part after the dot: a form field name, `@headline`, `@content`,
   * `@sectionId`; "" for the section, list or form itself. */
  std::string slot;

  /* Parses `text`; throws SpecPlaceError (`malformed`) when it is not a
   * place. */
  static SpecPlace parse(const std::string& text);
  /* Parses `text`, unset when it is not a place. */
  static std::optional<SpecPlace> tryParse(const std::string& text);

  /* The parsed parts, for the corpus: `{scoped, prefix, sectionId[, slot]}`. */
  std::string toJson() const;

  /* Resolves the place under `anchor`, a document path of a section (a root,
   * a complex or section member, or a list item). Throws SpecPlaceError when
   * the place does not resolve.
   *
   * The place is looked for in the subtree of the anchor's class — beneath the
   * nearest list element at or above the anchor when it is `./`-scoped —
   * among the positions whose section id is `sectionId` and whose path holds
   * the `prefix` ids in order (only `-LST` containers and the scope's own id
   * may lie between them). More than one such position is `ambiguous`. */
  SpecPlaceResolution resolve(const SpecReflection& refl,
                              const std::string& anchor) const;
  /* resolve(), unset (and `*err` filled when given) instead of throwing. */
  std::optional<SpecPlaceResolution> tryResolve(const SpecReflection& refl,
                                                const std::string& anchor,
                                                SpecPlaceError* err = nullptr) const;
};

/* Where a place is stored in a document. */
struct SpecPlaceResolution {
  /* The place resolved. */
  SpecPlace place;
  /* What the place is (a kSpecPlaceKind* constant). */
  std::string kind;
  /* The document path the value lives at, with every list item beneath the
   * anchor written `<list>-*`: the section (or list item) for a section, a
   * headline or a section id; the list for a list; the form for a form or a
   * form field; the content leaf for a content value. */
  std::string path;
  /* The class of the section the place sits on (for a member, its owner). */
  std::string className;
  /* The section ids on the way from the scope to the place, its own last. */
  std::vector<std::string> sectionIds;
  /* For kSpecPlaceKindFormField, the field; unset otherwise. */
  std::optional<FormFieldSpec> formField;

  /* The form field name for kSpecPlaceKindFormField, else "". */
  std::string field() const { return formField ? formField->name : std::string(); }
  /* The canonical JSON form the corpus compares: `{kind, path[, field]}`. */
  std::string toJson() const;
};

/* An entry filter: `<SECTIONID>`, `./<SECTIONID>` or
 * `<SECTIONID>.<field>=<value>[|<value>...]`, optionally `./`-scoped; a
 * `countOf` target may also be `../`-scoped (tryParseCount).
 *
 * It selects the entries (list elements of the class with that section id) one
 * of whose own forms holds one of `values` in `field`; without a field every
 * entry. `countOf` counts the entries it selects, a `where:` keeps the
 * elements or rows it selects. */
struct SpecPlaceFilter {
  /* The text it was parsed from. */
  std::string text;
  /* Whether it is written `./...`: only the entries beneath the nearest list
   * element (for `countOf`: beneath the section holding the form). */
  bool scoped = false;
  /* Whether it is written `../...` (a `countOf` target only): the entries
   * beneath the parent of the section holding the form — a summary section
   * beside the list it counts. */
  bool parent = false;
  /* The section id of the entries. */
  std::string sectionId;
  /* The form field compared, or "" for every entry. */
  std::string field;
  /* The values accepted, in written order; empty exactly when `field` is "". */
  std::vector<std::string> values;

  /* Parses `text`; throws SpecPlaceError (`malformed`) when it is not a
   * filter. */
  static SpecPlaceFilter parse(const std::string& text);
  /* Parses `text`, unset when it is not a filter. */
  static std::optional<SpecPlaceFilter> tryParse(const std::string& text);
  /* Parses a `countOf` target, which may also be written `../...`; unset when
   * it is not one. `where:` filters take tryParse, which refuses `../`. */
  static std::optional<SpecPlaceFilter> tryParseCount(const std::string& text);

  /* The path the entries a `countOf` target counts must lie beneath, for a
   * form whose section is `owner`: `owner` for `./`, its parent for `../`
   * ("" when `owner` has no `/`), unset (the whole document) otherwise. */
  std::optional<std::string> within(const std::string& owner) const;

  /* Whether an entry whose `field` holds `stored` (values trimmed, as many as
   * its forms hold) is selected. */
  bool matches(const std::vector<std::string>& stored) const;

  /* The place of the entries: `sectionId`, scoped as the filter is. */
  SpecPlace place() const;

  /* Resolves the entries under `anchor` as SpecPlace::resolve does, and checks
   * that `field` is a field of one of the entry's own forms. Throws
   * SpecPlaceError when it does not resolve. */
  SpecPlaceResolution resolve(const SpecReflection& refl,
                              const std::string& anchor) const;
  /* resolve(), unset (and `*err` filled when given) instead of throwing. */
  std::optional<SpecPlaceResolution> tryResolve(const SpecReflection& refl,
                                                const std::string& anchor,
                                                SpecPlaceError* err = nullptr) const;

  /* The parsed parts, for the corpus: `{scoped, sectionId[, field, values]}`. */
  std::string toJson() const;
};

/* A `@SameAs` copy at one position of a document root, with its holder. */
struct SpecSameAsBinding {
  /* The root the positions are in. */
  std::string root;
  /* The class both positions hold. */
  std::string className;
  /* The copy's document path (list items written `<list>-*`). */
  std::string copyPath;
  /* The copy's section-id path from the root. */
  std::vector<std::string> copySectionIds;
  /* The holder's document path, "" when `problem` is set. */
  std::string holderPath;
  /* The holder's section-id path from the root, empty when `problem` is set. */
  std::vector<std::string> holderSectionIds;
  /* Why no single holder was found: `unresolved` (no position fits) or
   * `ambiguous` (several do); "" when `holderPath` is set. */
  std::string problem;

  /* The canonical JSON form the corpus compares:
   * `{root, className, copy[, holder][, problem]}`. */
  std::string toJson() const;
};

/* Every `@SameAs` copy the document root `rootType` reaches, each with its
 * holder (`tom_specs_model_rules.md` §9.7, invariant `SAME-AS`): among the
 * positions of the copy's class in the root that are no copy themselves, the
 * one whose section-id path ends with `holder`, or — without `holder` — the
 * one there is. In position order. */
std::vector<SpecSameAsBinding> specSameAsBindings(const SpecReflection& refl,
                                                  const std::string& rootType);

/* One position of a section in a document root: a class reached there (its
 * own node), or a member of a class that carries a section id of its own. */
struct SpecSectionPosition {
  /* The document path, list items written `<list>-*`. */
  std::string path;
  /* The class reached (no member), or the class the member belongs to. */
  std::string className;
  /* The section ids from the root to here, this position's own last. */
  std::vector<std::string> sectionIds;
  /* Whether this is a member position (a form, list, content or section member
   * with its own section id) rather than a class reached. */
  bool isMember = false;
  /* For a class position, the member it is reached through (null at the
   * root); for a member position, the member itself. Borrowed from the
   * model. */
  const SpecField* member = nullptr;
};

/* Every section position of the document root `rootType`, in walk order: a
 * class reached again on its own path is not descended into, and a
 * `@Reference` member's target is not walked. */
std::vector<SpecSectionPosition> specSectionPositions(const SpecReflection& refl,
                                                      const std::string& rootType);

/* The class a complex or section member reaches (its `type` without `?`), or
 * null. */
const SpecClass* specPlaceClassOf(const SpecReflection& refl, const SpecField& f);

}  // namespace som

#endif  // SPEC_PLACE_HPP
