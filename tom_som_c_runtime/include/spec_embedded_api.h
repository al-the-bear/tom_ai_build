/* spec_embedded_api — the SOM document API of embedded members (SOM §11.3
 * rule 7, SOM §12.3 rule 8). A member annotated `@ContentType('Embedded', …)`
 * holds a YAML value checked against a JSON Schema (the release document's
 * dependency changes, `DEPCH`, a list of todos keyed by `id`, are one):
 *
 * - **Stored as text.** A SpecDocument keeps the value as its YAML text in the
 *   content store, so spec_document_content answers the text and every
 *   text-level tool (review marks, diffs) keeps working; spec_embedded answers
 *   the parsed value. The `.tomspecs.yaml` codec writes it as the YAML list or
 *   mapping itself, the Markdown rendition as one fenced `yaml` block
 *   (spec_embedded_yaml_fence).
 * - **Written canonically.** spec_set_embedded writes a value as canonical
 *   YAML (spec_write_embedded_yaml): the keys of a mapping in the order its
 *   schema declares them, two-space indent, block style only, strings quoted
 *   only where YAML needs it — so rewriting an unchanged value changes no
 *   byte. It refuses a value its schema does not accept and a stored block it
 *   cannot read. A document bound to its model (SpecEmbeddedBinding) writes
 *   every value of an embedded member this way.
 * - **Checked** as DocSpecs checks it, under the same finding names
 *   (spec_check_embedded_stored).
 *
 * A port of the Dart reference `spec_embedded.dart` (by way of the C++
 * runtime's spec_embedded_api.cpp). A resolver argument NULL stands for the
 * copies bundled with the runtime (spec_schema_resolver_new_bundled).
 * Strings answered are owned unless said otherwise. */
#ifndef SPEC_EMBEDDED_API_H
#define SPEC_EMBEDDED_API_H

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_embedded.h"
#include "spec_json_schema.h"
#include "spec_meta.h"
#include "spec_model.h"

/* ---- the definition ------------------------------------------------------ */

/* The definition of a model member annotated `@ContentType('Embedded', …)`:
 * fills `*out` (free with spec_embedded_content_free) and returns 1; 0 for any
 * other member (and for NULL). */
int spec_embedded_content_of_field(const SpecField *field,
                                   SpecEmbeddedContent *out);
/* The definition a metadata node's content type carries; 0 unless it is
 * embedded. */
int spec_embedded_content_of_meta(const SomContentTypeMeta *meta,
                                  SpecEmbeddedContent *out);
/* The definition of the embedded member at `path` of a document of `model`;
 * 0 when `path` is no embedded content leaf. */
int spec_embedded_content_at(const SpecModel *model, const char *path,
                             SpecEmbeddedContent *out);

/* The section id an embedded value at `path` reports its entries under
 * (`DEPCH` in `DEPCH#DEP-3`): the stored id of the item it belongs to, else
 * the owner's section id, else the owner's path segment. */
char *spec_embedded_section_id(const SpecModel *model, const SpecDocument *doc,
                               const char *path);

/* The findings of a stored embedded value `text` of the member `content` in
 * the section `section_id` (the instance tier, SOM §9 phase 11), appended to
 * `*out`: `embeddedMissing` for an empty value, and for rendition text whose
 * content is not one fenced `yaml` block (else its block is checked, lines
 * counted in `text`); otherwise spec_check_embedded_yaml, lines counted in the
 * YAML text. */
void spec_check_embedded_stored(const char *text,
                                const SpecEmbeddedContent *content,
                                SpecSchemaResolver *resolver,
                                const char *section_id,
                                SpecEmbeddedFindingList *out);

/* ---- the fenced block of a rendition ------------------------------------- */

/* Whether a stored embedded value is rendition text rather than YAML: it holds
 * a line opening a fence at column 0 (three backticks or `~~~`), which no YAML
 * text of a value holds. */
int spec_is_embedded_rendition_text(const char *text);
/* The fenced block the Markdown rendition writes for the stored YAML `text`: a
 * `yaml` fence of backticks one longer than the longest run of backticks
 * starting any line of `text` (at least three). Rendition text is written as
 * it is. */
char *spec_embedded_yaml_fence(const char *text);
/* The stored text of a Markdown section's body `value` for an embedded member:
 * the inner text of its one fenced `yaml` block, else `value` as written. */
char *spec_embedded_text_of_rendition(const char *value);

/* ---- canonical writing --------------------------------------------------- */

/* The view of `content`'s schema the canonical writing orders keys by; NULL
 * when `content` is NULL, names no schema or it is not found. The view
 * borrows `resolver`. */
SpecSchemaView *spec_embedded_schema_view(const SpecEmbeddedContent *content,
                                          SpecSchemaResolver *resolver);

/* `value` (the data model) as canonical YAML text, without a final line break
 * (SOM §11.3 rule 7): the keys of a mapping in the order `schema` declares its
 * `properties`, then the keys it does not name in their given order; block
 * style, two-space indent; an empty list `[]`, an empty mapping `{}`; `null`,
 * `true` / `false`, an integer in decimal, a float as the review pass prints
 * it; a string plain when spec_yaml_is_plain_scalar allows it and the YAML 1.2
 * core schema reads it as a string, a string with line breaks as a `|-` block
 * when spec_is_embedded_block_string allows it (verified by reading it back),
 * every other string double-quoted. NULL for a number that is not finite. */
char *spec_write_embedded_yaml(const SomJson *value,
                               const SpecSchemaView *schema);
/* The canonical lines of `value` as a mapping value or list item lays them
 * out (`*out` initialised by the callee): the first line follows `key: ` or
 * `- `; every further line is indented by two by the caller. 0 for a number
 * that is not finite. */
int spec_embedded_yaml_lines(const SomJson *value, const SpecSchemaView *schema,
                             SomStrList *out);
/* Whether the string `s` may be written as a `|-` block. */
int spec_is_embedded_block_string(const char *s);
/* `s` as a double-quoted YAML scalar. */
char *spec_embedded_double_quoted(const char *s);
/* An item key value as the address and the messages write it, as Dart's
 * string interpolation prints it. */
char *spec_embedded_key_string(const SomJson *v);

/* ---- the API on SpecDocument --------------------------------------------- */

/* The parsed value at `path` into `*out` (owned; NULL when the path holds
 * nothing); returns 1. Returns 0 with `*err` set — `embeddedParse`, or
 * `embeddedMissing` for rendition text — when the stored text does not read. */
int spec_embedded(const SpecDocument *doc, const char *path, SomJson **out,
                  SpecEmbeddedError *err);

/* Writes `value` at the embedded member `path` of a document of `model` as
 * canonical YAML (keys in its schema's order). Every runtime writer of an
 * embedded value goes through here. Refused (0, `*err` set, nothing written):
 * `embeddedParse` when the text stored there does not read; `embeddedSchema`,
 * `embeddedDuplicateKey` or `embeddedSchemaNotFound` when `value` does not
 * pass; SPEC_EMBEDDED_NOT_MEMBER when `path` is no embedded member. An
 * unsupported keyword alone does not refuse it. */
int spec_set_embedded(SpecDocument *doc, const char *path,
                      const SomJson *value, const SpecModel *model,
                      SpecSchemaResolver *schemas, SpecEmbeddedError *err);

/* The entry of the list at the embedded member `path` whose item key value is
 * `key` (the `DEPCH#DEP-3` address), a copy into `*out` (NULL when none has
 * it); returns 1. 0 with `*err` when the stored text does not read or the
 * member has no item key (SPEC_EMBEDDED_NOT_MEMBER). */
int spec_embedded_entry(const SpecDocument *doc, const char *path,
                        const char *key, const SpecModel *model, SomJson **out,
                        SpecEmbeddedError *err);

/* The canonical text of `text` at `path` of a document of `model`, for the
 * writers that carry a value over as it is (a rename of an id, a merge of
 * review copies, a strip of the notation): the canonical writing when `path`
 * is an embedded member, `text` reads as YAML and every review mark in it
 * stays as written; NULL otherwise. */
char *spec_embedded_canonical_text(const SpecModel *model, const char *path,
                                   const char *text,
                                   SpecSchemaResolver *schemas);

/* The findings that refuse a write (every one but
 * `embeddedSchemaUnsupported`), copied from `in` to `out` (initialised by the
 * callee). */
void spec_embedded_refusing(const SpecEmbeddedFindingList *in,
                            SpecEmbeddedFindingList *out);

/* Whether `a` and `b` hold the same review marks, markup for markup. */
int spec_embedded_same_marks(const char *a, const char *b);

/* ---- the binding --------------------------------------------------------- */

/* Binds `model`'s embedded members (borrowed; it must outlive the binding);
 * `schemas` NULL: a resolver of the bundled copies, owned by the binding, else
 * borrowed. One reference; release with spec_embedded_binding_release. */
SpecEmbeddedBinding *spec_embedded_binding_new(const SpecModel *model,
                                               SpecSchemaResolver *schemas);
/* Binds the embedded members of the root `tree` describes (borrowed). */
SpecEmbeddedBinding *spec_embedded_binding_of_tree(const SomMetaTree *tree,
                                                   SpecSchemaResolver *schemas);
void spec_embedded_binding_retain(SpecEmbeddedBinding *b);
/* Drops one reference (NULL is ignored); the last frees the binding. */
void spec_embedded_binding_release(SpecEmbeddedBinding *b);
/* Whether `tree` holds an embedded member anywhere. */
int spec_tree_has_embedded(const SomMetaTree *tree);
/* The resolver the binding finds the members' schemas with (borrowed). */
SpecSchemaResolver *spec_embedded_binding_schemas(const SpecEmbeddedBinding *b);
/* The definition of the embedded member at `path` (a copy into `*out`); 0 for
 * any other path. */
int spec_embedded_binding_content_at(const SpecEmbeddedBinding *b,
                                     const char *path,
                                     SpecEmbeddedContent *out);
/* Whether `path` is an embedded member of the binding. */
int spec_embedded_binding_has_content_at(const SpecEmbeddedBinding *b,
                                         const char *path);
/* The canonical text of `text` written at the embedded member `path` of
 * `doc`, checked as spec_set_embedded checks a value; a copy of `text` when
 * `path` is no embedded member. NULL with `*err` — `embeddedParse` when `text`
 * is not YAML or a review mark in it stands outside a text value;
 * `embeddedSchema`, `embeddedDuplicateKey` or `embeddedSchemaNotFound` when
 * the value does not pass. */
char *spec_embedded_binding_canonical(const SpecEmbeddedBinding *b,
                                      const SpecDocument *doc, const char *path,
                                      const char *text, SpecEmbeddedError *err);

#endif /* SPEC_EMBEDDED_API_H */
