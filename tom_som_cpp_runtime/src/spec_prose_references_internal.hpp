/* The section ids a value's prose names, for the instance tier's
 * prose-reference check (`danglingProseReference`, SOM §9, phase 12 of
 * validateDocument) and the document set's (`crossProseReferenceDangling`).
 * Internal: none of it is part of the public surface. */
#ifndef SPEC_PROSE_REFERENCES_INTERNAL_HPP
#define SPEC_PROSE_REFERENCES_INTERNAL_HPP

#include <optional>
#include <set>
#include <string>
#include <utility>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_reflection.hpp"

namespace som {

/* The three kinds of id a value's prose names, each in the order the value
 * names them. Read from the prose lines only, with what the normalizer never
 * touches masked: fenced code, blockquotes, code spans, review marks,
 * citations and divs the codec writes name nothing. */
struct SpecProseReferences {
  /* The ids of bare references `[ID]`: a section of the same document. */
  std::vector<std::string> sameDocument;
  /* Section-id shaped words written without brackets (`INEN-INTE-UC-12`):
   * upper-case segments joined by hyphens, two segments at least. */
  std::vector<std::string> bare;
  /* The links into another document, `[ID](<file>#<anchor>)`: (id, file). */
  std::vector<std::pair<std::string, std::string>> links;
};

/* The section ids `value`'s prose names (spec_value_markdown.cpp). */
SpecProseReferences specProseReferences(const std::string& value);

/* Whether `field` holds embedded content (its content type `Embedded`). */
bool specProseFieldIsEmbedded(const SpecField* field);

/* The root types `doc` uses: the root of every path's first segment. */
std::set<std::string> specDocumentRootTypes(const SpecReflection& refl,
                                            const SpecDocument& doc);

/* Whether form field `ff` holds prose the prose-reference checks read: text,
 * no reference (`refersTo`), enum, code, URL or stated value. */
bool specProseFormField(const FormFieldSpec& ff);

/* One value holding prose: its path, its form field (none for a content leaf
 * or a form preamble) and its text. */
struct SpecProseValue {
  std::string path;
  std::optional<std::string> field;
  std::string text;
};

/* The values of `doc` holding prose, in path order: content leaves and form
 * preambles that are no embedded member, and the form fields
 * specProseFormField accepts, empty ones left out. */
std::vector<SpecProseValue> specProseValues(const SpecReflection& refl,
                                            const SpecDocument& doc);

/* The effective section id of every list item `doc` holds. */
std::set<std::string> specItemSectionIds(const SpecReflection& refl,
                                         const SpecDocument& doc);

/* The section ids of a model as the prose-reference checks read them, for a
 * set of roots. */
struct SpecSectionIdNames {
  /* The fixed section ids of every class the roots reach and of its fields. */
  std::set<std::string> fixed;
  /* The fixed section ids of the whole model. */
  std::set<std::string> modelIds;
  /* The item-id stems (`INEN-INTE-`) of the lists the roots reach. */
  std::vector<std::string> stems;

  /* Whether `id` is section-id shaped with a first segment the model knows. */
  bool isModelId(const std::string& id) const;
  /* Whether `id` carries one of the stems, with something after it. */
  bool inScopeStem(const std::string& id) const;
};

/* The SpecSectionIdNames of `refl`'s model for `roots` (root type names). */
SpecSectionIdNames specSectionIdNames(const SpecReflection& refl,
                                      const std::set<std::string>& roots);

} // namespace som

#endif // SPEC_PROSE_REFERENCES_INTERNAL_HPP
