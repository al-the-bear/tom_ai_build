/* spec_json_schema — the JSON Schemas of embedded sections (SOM §11.3 rule 7):
 * where a schema is found (SpecSchemaResolver) and a checker of the keywords
 * the bundled schemas use (SpecJsonSchemaChecker), a faithful port of the Dart
 * `spec_json_schema.dart`.
 *
 * No dependency: the checker is hand-written, as the Dart reference's is, so
 * the conformance cases decide every port alike.
 *
 * ## Resolving a `schema` value
 *
 *  1. **A `$id`** (a value with a URI scheme of two or more letters,
 *     spec_schema_is_schema_id) is looked up, the first match winning:
 *     1. in each override folder, in order, the published layout
 *        `<dir>/<id>/<version>/<id>.schema.json` — the `$id`'s last three path
 *        segments name the file (spec_schema_override_relative_path), and the
 *        file matches only when its own `$id` is the one asked for;
 *     2. in the bundled copies (`$id` → JSON text) the resolver was given:
 *        spec_schema_resolver_new_bundled gives it the copies bundled with
 *        this runtime (spec_bundled_json_schema_*: the published schemas of
 *        the release documents — the dependency changes, the todos, the
 *        change report, each version), so a document checks without a
 *        workspace; an override folder holding a copy of a `$id` wins.
 *
 *     A `file:` URI is read from its file.
 *  2. **A path** is read relative to the base folder (the DocSpecs schema
 *     file's folder; the current folder when none is given); an absolute path
 *     as it is.
 *
 * A `$ref` to another schema resolves through the same lookup. The resolver
 * never reads from the network.
 *
 * ## The checker
 *
 * It supports exactly the keywords of the Dart reference: `$ref`, `type`,
 * `enum`, `const`, `minLength`, `pattern`, `format` (`date`, `uri`),
 * `minimum`, `maximum`, `minItems`, `uniqueItems`, `items` (a schema),
 * `contains`, `required`, `minProperties`, `properties`,
 * `additionalProperties`, `propertyNames`, `allOf`, `anyOf`, `oneOf`, `if` /
 * `then` / `else`; the annotations `$schema`, `$id`, `title`, `description`,
 * `$defs`, `default`, `examples`, `$comment`, `contentMediaType` are ignored.
 * Every other keyword — and another `format`, the array form of `items`, a
 * `pattern` the matcher cannot read — is reported as unsupported where the
 * check meets it, each once per location. A `$schema` naming draft-07 reads a
 * `$ref` as replacing its siblings; every other schema applies them beside it.
 * The errors come in the Dart reference's order, with its messages.
 *
 * `pattern` is matched by the runtime's hand-rolled DocSpecs pattern matcher
 * (docspecs_validator.c): anchors, classes, groups with alternation, the
 * shorthand classes and the counted quantifiers, searched anywhere in the
 * string. A lookaround group (`(?=`, `(?!`, `(?<`) is outside it and is
 * reported as an unsupported `pattern`.
 *
 * Ownership: a resolver owns every schema it found (a cache); the
 * SpecResolvedSchema pointers it answers live as long as it does. Free it with
 * spec_schema_resolver_free. A checker borrows its resolver; a result owns its
 * lists (spec_json_schema_result_free).
 */
#ifndef SPEC_JSON_SCHEMA_H
#define SPEC_JSON_SCHEMA_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"

/* A JSON Schema the resolver found. */
typedef struct {
  /* The decoded schema: a JSON object or a boolean schema (owned by the
   * resolver). */
  const SomJson *schema;
  /* The URI the schema is known by: its `$id` (without a fragment), else the
   * `file:` URI of the file it was read from. A `$ref` in it resolves against
   * this URI. */
  char *uri;
  /* Where it was found: `override`, `bundled` or `path`. */
  char *source;
  /* The file it was read from (absolute); NULL for a bundled copy. */
  char *file;
} SpecResolvedSchema;

/* Finds the JSON Schemas of embedded sections (see the file comment). */
typedef struct SpecSchemaResolver SpecSchemaResolver;

/* Creates a resolver: `override_dirs` (searched for a `$id` in order), the
 * folder a relative path is read from (`base_dir`; NULL: the current folder),
 * and the bundled copies (`bundled_ids[i]` → `bundled_texts[i]`, JSON text;
 * none when `bundled_len` is 0). Every string is copied. Free with
 * spec_schema_resolver_free. */
SpecSchemaResolver *spec_schema_resolver_new(const char *const *override_dirs,
                                             size_t override_dirs_len,
                                             const char *base_dir,
                                             const char *const *bundled_ids,
                                             const char *const *bundled_texts,
                                             size_t bundled_len);

/* A resolver with the copies bundled with this runtime
 * (spec_bundled_json_schema_*) — the default every writer of an embedded value
 * uses when the caller names no resolver. `override_dirs` and `base_dir` as
 * for spec_schema_resolver_new. */
SpecSchemaResolver *
spec_schema_resolver_new_bundled(const char *const *override_dirs,
                                 size_t override_dirs_len,
                                 const char *base_dir);

void spec_schema_resolver_free(SpecSchemaResolver *r);

/* ---- the bundled copies ----------------------------------------------------
 * The JSON Schemas bundled with the runtime, `$id` → the text of each
 * published file, byte for byte (SOM §11.3 rule 7), in the Dart order —
 * generated by `tom_som_conformance/tool/bundle_embedded_schemas.dart`
 * (src/spec_bundled_schemas.c). */

/* How many schemas are bundled. */
size_t spec_bundled_json_schema_count(void);
/* The `$id` of the bundled schema `i` (static); NULL out of range. */
const char *spec_bundled_json_schema_id(size_t i);
/* The text of the bundled schema `i` as its lines (static, NULL-terminated;
 * their concatenation is the text); NULL out of range. */
const char *const *spec_bundled_json_schema_pieces(size_t i);
/* The text of the bundled schema `i`, owned; NULL out of range. */
char *spec_bundled_json_schema_text(size_t i);
/* The text of the bundled schema whose `$id` is `id`, owned; NULL when none
 * is bundled. */
char *spec_bundled_json_schema_text_of(const char *id);

/* Resolves a `schema` value: a `$id` by spec_schema_resolver_lookup_id, a
 * `file:` URI or a path by reading the file. NULL when it is neither a
 * readable path nor a known `$id`. */
const SpecResolvedSchema *spec_schema_resolver_resolve(SpecSchemaResolver *r,
                                                       const char *value);

/* The schema whose `$id` is `id` (a fragment is ignored), from the override
 * folders or the bundled copies; NULL when none holds it. */
const SpecResolvedSchema *spec_schema_resolver_lookup_id(SpecSchemaResolver *r,
                                                         const char *id);

/* The schema in the file `path` (`source` recorded as given), known by its
 * `$id` when it has one, else by the file's URI; NULL when the file is
 * missing or holds no JSON object or boolean. */
const SpecResolvedSchema *spec_schema_resolver_read_file(SpecSchemaResolver *r,
                                                         const char *path,
                                                         const char *source);

/* Whether a `schema` value is a `$id`: a URI with a scheme of two or more
 * letters (so a Windows drive letter `C:` stays a path). */
int spec_schema_is_schema_id(const char *value);

/* The path below an override folder of the schema `id`: its last three path
 * segments, `<id>/<version>/<id>.schema.json`. Owned; NULL when the `$id` does
 * not end that way. */
char *spec_schema_override_relative_path(const char *id);

/* `uri` without its fragment. Owned. */
char *spec_schema_without_fragment(const char *uri);

/* One schema error: the instance's JSON Pointer (`""` the root,
 * `/0/provider`), its DocSpecs JSON path (`$`, `$[0].provider`) and the
 * message. All owned. */
typedef struct {
  char *pointer;
  char *path;
  char *message;
} SpecJsonSchemaError;

/* A schema keyword the checker met but does not support: the keyword
 * (`patternProperties`, `format: <name>`, `items` for the array form,
 * `pattern`) and where it stands (`<schema>#<JSON Pointer>`). Owned. */
typedef struct {
  char *keyword;
  char *location;
} SpecJsonSchemaUnsupported;

/* The finding's message: `the schema keyword "<keyword>" is not supported (at
 * <location>)`. Owned. */
char *spec_json_schema_unsupported_message(const SpecJsonSchemaUnsupported *u);

/* The result of spec_json_schema_checker_check. */
typedef struct {
  SpecJsonSchemaError *errors; /* in the checker's order */
  size_t errors_len;
  SpecJsonSchemaUnsupported *unsupported; /* in the order met, each once */
  size_t unsupported_len;
} SpecJsonSchemaResult;

void spec_json_schema_result_free(SpecJsonSchemaResult *r);

/* Checks JSON values against JSON Schemas, following `$ref`s through its
 * resolver (borrowed; it must outlive the checker). */
typedef struct SpecJsonSchemaChecker SpecJsonSchemaChecker;

SpecJsonSchemaChecker *spec_json_schema_checker_new(SpecSchemaResolver *r);

void spec_json_schema_checker_free(SpecJsonSchemaChecker *c);

/* The first `$ref` reachable from `root` (transitively, through the other
 * schemas it names) that resolves to no schema, as an owned message naming
 * it; NULL when every one resolves. `name` is the `schema` value `root` was
 * found by. */
char *spec_json_schema_checker_missing_reference(SpecJsonSchemaChecker *c,
                                                 const SpecResolvedSchema *root,
                                                 const char *name);

/* Checks `instance` against `root` (found by the `schema` value `name`),
 * writing the errors and the unsupported keywords met to `*out` (free with
 * spec_json_schema_result_free). */
void spec_json_schema_checker_check(SpecJsonSchemaChecker *c,
                                    const SomJson *instance,
                                    const SpecResolvedSchema *root,
                                    const char *name,
                                    SpecJsonSchemaResult *out);

/* The DocSpecs JSON path of the JSON Pointer `pointer` into `value`: `$`,
 * `$[0].provider`, `$['a key']` — a list index in brackets, a key matching
 * `[A-Za-z_][A-Za-z0-9_-]*` after a dot, any other key quoted with `'` (a `'`
 * in it escaped as `\'`). Owned. */
char *spec_json_path(const char *pointer, const SomJson *value);

/* `value` as Dart's `jsonEncode` writes it: compact, keys in their order, a
 * whole float with `.0`. Owned. */
char *spec_json_encode(const SomJson *value);

/* Whether two JSON values are equal: numbers by value (an integer equals the
 * same whole float), lists item by item, objects by key set. */
int spec_json_equal(const SomJson *a, const SomJson *b);

/* Whether `pattern` (a DocSpecs-subset regular expression) compiles, and
 * whether it is found anywhere in `text`; returns -1 when it does not compile
 * (or is a lookaround the matcher does not support), else 1 / 0. Defined in
 * docspecs_validator.c beside the matcher. */
int spec_pattern_search(const char *pattern, const char *text);

/* ---- the schema view -------------------------------------------------------
 * The view of a JSON Schema the canonical writing of an embedded value reads
 * (SOM §11.3 rule 7) — a port of the Dart `SpecSchemaView`: the order a schema
 * declares its `properties` in, and the schema of a key or a list item. A view
 * holds every schema that applies at a place — the one there, the targets of
 * its `$ref`s and the members of its `allOf` — so the properties a `$ref`'d
 * schema declares come first, then those of the `allOf` members, then the
 * schema's own. Under draft-07 a `$ref` replaces its siblings, as the checker
 * reads it. A view borrows its resolver, which must outlive it; the views
 * derived from one (child, items) share its schemas and are freed each on
 * their own. */

/* The `contentMediaType` of a prose string: a string field whose schema
 * declares it takes release change marks inside an embedded value (SOM
 * §11.9.3). */
#define SPEC_PROSE_MEDIA_TYPE "text/markdown"

typedef struct SpecSchemaView SpecSchemaView;

/* The view of the whole of `root` (found by the `schema` value `name`); NULL
 * when `resolver` or `root` is NULL. Free with spec_schema_view_free. */
SpecSchemaView *spec_schema_view_of(SpecSchemaResolver *resolver,
                                    const SpecResolvedSchema *root,
                                    const char *name);
void spec_schema_view_free(SpecSchemaView *v);
/* The property names the schemas declare, in declaration order, each once
 * (`*out` initialised by the callee; empty for a NULL view). */
void spec_schema_view_property_order(const SpecSchemaView *v, SomStrList *out);
/* The view of the value under `key`; NULL when no schema declares it. */
SpecSchemaView *spec_schema_view_child(const SpecSchemaView *v,
                                       const char *key);
/* The view of a list item; NULL when no schema declares `items`. */
SpecSchemaView *spec_schema_view_items(const SpecSchemaView *v);
/* The `contentMediaType` the schemas declare here (the first one), borrowed;
 * "" when none does (or for a NULL view). */
const char *spec_schema_view_content_media_type(const SpecSchemaView *v);
/* Whether the schemas declare this place prose (SPEC_PROSE_MEDIA_TYPE). */
int spec_schema_view_is_prose(const SpecSchemaView *v);

#endif /* SPEC_JSON_SCHEMA_H */
