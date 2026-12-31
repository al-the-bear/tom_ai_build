/* What a document declares for the reference check (`refersTo`), shared by
 * the instance tier of validate_document (`danglingReference`, resolved
 * against the document's own declarations) and the document set's cross
 * check (`crossReferenceDangling`, resolved against those of every document
 * of the set). Internal: none of it is part of the public surface. */
#ifndef SPEC_REFERENCE_DECLARATIONS_INTERNAL_H
#define SPEC_REFERENCE_DECLARATIONS_INTERNAL_H

#include <stddef.h>

#include "som_util.h"
#include "spec_document.h"
#include "spec_model.h"
#include "spec_reflection.h"

/* A registry key (`<SECTIONID>.<formField>` or `<SECTIONID>.@sectionId`) and
 * the ids declared under it, as a set in insertion order. */
typedef struct {
  char *key;
  SomStrList values;
} SpecRefRegistryEntry;

/* A key and a map under it: per `@sectionId` key the entries' headlines
 * (id → headline), or per joined targets their aliases (name → id). */
typedef struct {
  char *key;
  SomMap map;
} SpecRefKeyedMap;

typedef struct {
  SpecRefKeyedMap *items;
  size_t len;
  size_t cap;
} SpecRefKeyedMaps;

/* The reference declarations: registry key → declared ids, `@sectionId`
 * registry key → id → headline, and a cache of the aliases computed over a
 * field's targets. */
typedef struct {
  SpecRefRegistryEntry *declared;
  size_t declared_len;
  size_t declared_cap;
  SpecRefKeyedMaps headlines;
  SpecRefKeyedMaps alias_cache;
} SpecReferenceDeclarations;

void spec_reference_declarations_init(SpecReferenceDeclarations *d);
void spec_reference_declarations_free(SpecReferenceDeclarations *d);

/* The reference declarations of `doc` into `*out` (initialised by the
 * callee; free with spec_reference_declarations_free). */
void spec_reference_declarations(const SpecReflection *refl,
                                 const SpecDocument *doc,
                                 SpecReferenceDeclarations *out);

/* Adds every declaration of `from` to `into`: the ids of each key as a union,
 * the headlines of each key with `from`'s entry winning for the same id. */
void spec_reference_declarations_merge(SpecReferenceDeclarations *into,
                                       const SpecReferenceDeclarations *from);

/* Whether `id` is declared under `key`. */
int spec_reference_declarations_has(const SpecReferenceDeclarations *d,
                                    const char *key, const char *id);

/* The aliases of a field's `@sectionId` registries (rule 8), computed over
 * the union of the headlines of `targets` and cached in `d` by the joined
 * targets. Borrowed from `d`. */
const SomMap *spec_reference_declarations_aliases(SpecReferenceDeclarations *d,
                                                  const SomStrList *targets);

/* One filled reference form field of a document: the form's path, its field
 * (borrowed from the model) and its value as the reference check reads it
 * (owned). */
typedef struct {
  char *path;
  const FormFieldSpec *field;
  char *value;
} SpecReferenceValue;

typedef struct {
  SpecReferenceValue *items;
  size_t len;
  size_t cap;
} SpecReferenceValues;

/* Every filled reference (`refersTo`) form field of `doc`, in path order.
 * `*out` initialised by the callee; free with spec_reference_values_free. */
void spec_reference_values(const SpecReflection *refl, const SpecDocument *doc,
                           SpecReferenceValues *out);
void spec_reference_values_free(SpecReferenceValues *v);

/* The registry section ids in scope for `doc`: those of every class its roots
 * reach. `*out` initialised by the callee. */
void spec_registry_scope(const SpecReflection *refl, const SpecDocument *doc,
                         SomStrList *out);

/* The section id of the registry a `refersTo` target names. Owned. */
char *spec_registry_section_id(const char *target);

#endif /* SPEC_REFERENCE_DECLARATIONS_INTERNAL_H */
