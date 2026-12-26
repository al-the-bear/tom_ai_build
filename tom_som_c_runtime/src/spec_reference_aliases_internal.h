/* spec_reference_aliases — the other names a reference may give an entry
 * (`tom_specs_model_rules.md` §6.2, rule 8): a reference to a
 * `<X>.@sectionId` registry resolves to an entry named by its section id, by
 * the number its headline starts with (`UC-01` for the entry headed
 * `UC-01 — Create a tenant`), or by its whole headline
 * (`Platform administrator`), when exactly one entry of the field's
 * registries carries that name. Internal to the runtime: the instance-tier
 * reference check and the links validator use it. A port of the Dart
 * `spec_reference_aliases.dart`. */
#ifndef SPEC_REFERENCE_ALIASES_INTERNAL_H
#define SPEC_REFERENCE_ALIASES_INTERNAL_H

#include "som_util.h"

/* The number an entry's headline starts with — letters, a hyphen and digits,
 * then a space or the end (`FR-74 — Item sharing` → `FR-74`). Owned; NULL
 * when the headline starts with none. */
char *spec_headline_number(const char *headline);

/* The aliases of the entries `headlines` (entry id → its headline) into `out`
 * (initialised here; name → entry id): each headline number and each whole
 * headline (trimmed) that exactly one entry carries. A name that is itself an
 * entry's id, or that two entries carry, names no entry by alias. */
void spec_reference_aliases(const SomMap *headlines, SomMap *out);

#endif /* SPEC_REFERENCE_ALIASES_INTERNAL_H */
