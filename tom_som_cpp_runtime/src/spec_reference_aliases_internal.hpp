/* The other names a reference may give an entry (`tom_specs_model_rules.md`
 * §6.2, rule 8): a reference to a `<X>.@sectionId` registry resolves to an
 * entry named by its section id, by the number its headline starts with
 * (`UC-01` for the entry headed `UC-01 — Create a tenant`), or by its whole
 * headline (`Platform administrator`), when exactly one entry of the field's
 * registries carries that name. Not installed: the instance-tier reference
 * check and the links validator use it. A port of
 * `tom_som_dart_runtime/lib/src/spec_reference_aliases.dart`. */
#ifndef SPEC_REFERENCE_ALIASES_INTERNAL_HPP
#define SPEC_REFERENCE_ALIASES_INTERNAL_HPP

#include <map>
#include <optional>
#include <string>

namespace som {

/* The number an entry's headline starts with — letters, a hyphen and digits,
 * then a space or the end (`FR-74 — Item sharing` → `FR-74`) — or nullopt. */
std::optional<std::string> specHeadlineNumber(const std::string& headline);

/* The aliases of the entries `headlines` (entry id → its headline): each
 * headline number and each whole headline (trimmed) that exactly one entry
 * carries, mapped to that entry's id. A name that is itself an entry's id, or
 * that two entries carry, names no entry by alias. */
std::map<std::string, std::string>
specReferenceAliases(const std::map<std::string, std::string>& headlines);

} // namespace som

#endif // SPEC_REFERENCE_ALIASES_INTERNAL_HPP
