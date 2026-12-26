/* The section ids a value's prose names, for the instance tier's
 * prose-reference check (`danglingProseReference`, SOM §9, phase 12 of
 * validate_document) and the document set's (`crossProseReferenceDangling`).
 * Internal: none of it is part of the public surface. */
#ifndef SPEC_PROSE_REFERENCES_INTERNAL_H
#define SPEC_PROSE_REFERENCES_INTERNAL_H

#include "som_util.h"
#include "spec_document.h"
#include "spec_model.h"
#include "spec_reflection.h"

/* The three kinds of id a value's prose names, each in the order the value
 * names them. Read from the prose lines only, with what the normalizer never
 * touches masked: fenced code, blockquotes, code spans, review marks,
 * citations and divs the codec writes name nothing. */
typedef struct {
  /* The ids of bare references `[ID]`: a section of the same document. */
  SomStrList same_document;
  /* Section-id shaped words written without brackets (`INEN-INTE-UC-12`):
   * upper-case segments joined by hyphens, two segments at least. */
  SomStrList bare;
  /* The links into another document, `[ID](<file>#<anchor>)`: the ids and,
   * index by index, the files. */
  SomStrList link_ids;
  SomStrList link_files;
} SpecProseReferences;

/* The section ids `value`'s prose names into `*out` (initialised by the
 * callee; free with spec_prose_references_free). */
void spec_prose_references(const char *value, SpecProseReferences *out);
void spec_prose_references_free(SpecProseReferences *r);

/* Whether `field` holds embedded content (its content type `Embedded`). */
int spec_prose_field_is_embedded(const SpecField *field);

/* The root types `doc` uses: the root of every path's first segment, as a set
 * (`*out` initialised by the callee; its values are ""). */
void spec_document_root_types(const SpecReflection *refl,
                              const SpecDocument *doc, SomMap *out);

/* Whether form field `ff` holds prose the prose-reference checks read: text,
 * no reference (`refersTo`), enum, code, URL or stated value. */
int spec_prose_form_field(const FormFieldSpec *ff);

/* One value holding prose: its path, its form field (NULL for a content leaf
 * or a form preamble) and its text, all owned. */
typedef struct {
  char *path;
  char *field;
  char *text;
} SpecProseValue;

typedef struct {
  SpecProseValue *items;
  size_t len;
  size_t cap;
} SpecProseValues;

/* The values of `doc` holding prose, in path order: content leaves and form
 * preambles that are no embedded member, and the form fields
 * spec_prose_form_field accepts, empty ones left out. `*out` initialised by
 * the callee; free with spec_prose_values_free. */
void spec_prose_values(const SpecReflection *refl, const SpecDocument *doc,
                       SpecProseValues *out);
void spec_prose_values_free(SpecProseValues *v);

/* Adds the effective section id of every list item `doc` holds to the set
 * `ids` (values ""). */
void spec_item_section_ids(const SpecReflection *refl, const SpecDocument *doc,
                           SomMap *ids);

/* The section ids of a model as the prose-reference checks read them, for a
 * set of roots; sets are maps with the value "". */
typedef struct {
  /* The fixed section ids of every class the roots reach and of its fields. */
  SomMap fixed;
  /* The fixed section ids of the whole model. */
  SomMap model_ids;
  /* The item-id stems (`INEN-INTE-`) of the lists the roots reach. */
  SomMap stems;
} SpecSectionIdNames;

/* The SpecSectionIdNames of `refl`'s model for the root types `roots` (the
 * keys of a set). `*out` initialised by the callee; free with
 * spec_section_id_names_free. */
void spec_section_id_names(const SpecReflection *refl, const SomMap *roots,
                           SpecSectionIdNames *out);
void spec_section_id_names_free(SpecSectionIdNames *n);
/* Whether `id` is section-id shaped with a first segment the model knows. */
int spec_section_id_names_is_model_id(const SpecSectionIdNames *n,
                                      const char *id);
/* Whether `id` carries one of the stems, with something after it. */
int spec_section_id_names_in_scope_stem(const SpecSectionIdNames *n,
                                        const char *id);

#endif /* SPEC_PROSE_REFERENCES_INTERNAL_H */
