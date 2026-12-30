/* What a document declares for the reference check, and the reference fields
 * it holds: shared by the instance tier's reference check
 * (`validateDocument`, spec_validator.cpp) and the document set's
 * (`crossReferenceDangling`). Internal: none of it is part of the public
 * surface. */
#ifndef SPEC_REFERENCE_DECLARATIONS_INTERNAL_HPP
#define SPEC_REFERENCE_DECLARATIONS_INTERNAL_HPP

#include <map>
#include <set>
#include <string>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_reflection.hpp"

namespace som {

/* What a document declares for the reference check: per registry key
 * (`<SECTIONID>.<formField>` or `<SECTIONID>.@sectionId`) the ids its entries
 * carry, and per `@sectionId` key the headline of each entry (the source of
 * the references by name, rule 8). The instance tier resolves a document's
 * references against its own; the document-set check against those of every
 * document of the set. */
struct SpecReferenceDeclarations {
  /* Registry key -> the ids declared under it. */
  std::map<std::string, std::set<std::string>> declared;
  /* `@sectionId` registry key -> entry id -> headline. */
  std::map<std::string, std::map<std::string, std::string>> headlines;
};

/* The reference declarations of `doc`. */
SpecReferenceDeclarations specReferenceDeclarations(const SpecReflection& refl,
                                                    const SpecDocument& doc);

/* One filled reference field of a document: the form's path, its field
 * (borrowed from the model) and its value as the reference check reads it. */
struct SpecReferenceValue {
  std::string path;
  const FormFieldSpec* field;
  std::string value;
};

/* Every filled reference (`refersTo`) form field of `doc`, in path order. */
std::vector<SpecReferenceValue> specReferenceValues(const SpecReflection& refl,
                                                    const SpecDocument& doc);

/* The registry section ids in scope for `doc`: those of every class its roots
 * reach. */
std::set<std::string> specRegistryScope(const SpecReflection& refl,
                                        const SpecDocument& doc);

/* The section id of the registry a `refersTo` target names. */
std::string specRegistrySectionId(const std::string& target);

} // namespace som

#endif // SPEC_REFERENCE_DECLARATIONS_INTERNAL_HPP
