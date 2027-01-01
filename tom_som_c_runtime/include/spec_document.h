/* spec_document — a sparse, live instance of a TomSpecs document, a faithful
 * port of the Rust `spec_document.rs`.
 *
 * The structure is defined by the SpecModel class graph; this holds only the
 * values actually set, keyed by the globally-unique section-ID path. Nothing is
 * materialised until written, so an untouched document is empty (the
 * "empty = no value" rule).
 *
 * Three sparse stores cover the writable field kinds:
 *   - content     — content/scalar leaves: path → string value;
 *   - forms       — `@Form` sections: path → (form-field name → value);
 *   - list_items  — lists: list path → ordered item paths.
 *
 * List item paths are `<listPath>-<seq>` where seq is a per-list monotonic
 * counter that never reuses a number. Every store is kept byte-sorted by key so
 * iteration order matches the Rust BTreeMap (the byte-stable codecs rely on
 * it).
 *
 * Ownership: a document owns its whole store contents; free with
 * `spec_document_free`. A `DocumentJson` likewise owns its contents
 * (`document_json_free`).
 */
#ifndef SPEC_DOCUMENT_H
#define SPEC_DOCUMENT_H

#include "som_json.h"
#include "som_util.h"
#include "spec_meta.h"
#include "spec_model.h"
#include "spec_embedded.h"
#include "spec_section_id.h"

/* ---- DocumentJson — plain-data view for persistence --------------------- */

typedef struct {
  char *key;     /* form path, owned */
  SomMap fields; /* form-field name → value */
} DocFormEntry;

typedef struct {
  char *key; /* list path, owned */
  long long seq;
  SomStrList items;
  SomMap ids; /* item path → assigned section id (empty for id-less lists) */
} DocListEntry;

typedef struct {
  SomMap content; /* path → string */
  DocFormEntry *forms;
  size_t forms_len;
  size_t forms_cap;
  DocListEntry *lists;
  size_t lists_len;
  size_t lists_cap;
  SomMap headlines;  /* path → stored headline (YRD3) */
  SomMap code_specs; /* path → stored codeSpec, comma-joined code locations
                        (codespecs_mapping.md §9.2) */
  SomMap units; /* path → stored generation units, comma-joined unit ids (SOM
                   §11.2) */
  SomMap changes; /* path → heading change ids (SOM §11.2 `changes`), the
                     change items comma-joined as written; the canonical JSON
                     writes each as a list of strings */
} DocumentJson;

void document_json_init(DocumentJson *d);
void document_json_free(DocumentJson *d);

/* Builds a DocumentJson from a parsed `{content,forms,lists}` JSON value. */
void document_json_from_json(const SomJson *v, DocumentJson *out);

/* Renders a deterministic canonical JSON string (byte-sorted keys, fixed field
 * order content/forms/lists, omitting empty stores). Owned result. */
char *document_json_to_canonical_json(const DocumentJson *d);

/* Builder helpers: return the (created if absent) form field map / list entry
 * for `key`, keeping the store byte-sorted. Used by codecs that decode into a
 * DocumentJson. The returned pointer is valid until the next insert. */
SomMap *document_json_form_fields(DocumentJson *d, const char *key);
DocListEntry *document_json_list_entry(DocumentJson *d, const char *key);

/* ---- SpecDocument — the live sparse document ---------------------------- */

typedef struct {
  char *key;
  SomStrList items;
} DocListItems;

/* Opaque lazily built prefix index behind `spec_document_has_values_under`
 * (private to spec_document.c). */
typedef struct SpecValueIndex SpecValueIndex;

typedef struct {
  SomMap content;
  DocFormEntry *forms;
  size_t forms_len;
  size_t forms_cap;
  DocListItems *list_items;
  size_t list_items_len;
  size_t list_items_cap;
  SomMap list_seq;        /* list path → decimal seq counter */
  SomMap item_section_id; /* item path → assigned section id (criteria 3–6) */
  SomMap headline;        /* path → stored headline (YRD3), sparse */
  SomMap code_spec;       /* path → stored codeSpec (codespecs_mapping.md §9.2),
                           * sparse like headline; the comma-joined list of CodeSpecs
                           * code locations */
  SomMap units; /* path → stored generation units (SOM §11.2), sparse like
                 * code_spec: the comma-joined list of generation-unit ids
                 * that take the section and its subtree; unset means the
                 * default (every unit with a mapping for its area) */
  SomMap changes; /* path → heading change ids (SOM §11.2 `changes`), the
                   * change items comma-joined as written, sparse */
  SpecEmbeddedBinding *embedded_binding; /* a reference, NULL: unbound (see
                                          * spec_document_set_embedded_binding) */
  char
      *model_version;          /* owned; the authoring object-model version
                                * (major.minor) this document was loaded from, "" for
                                * a brand-new / unstamped document. Retained by
                                * `spec_document_from_yaml` so a consumer need not
                                * thread `decoded.model_version` to the typed facade
                                * by hand; the generated `<root>_load_yaml` /
                                * `<root>_load_file` functions apply it automatically. */
  SpecValueIndex *value_index; /* owned cache, NULL until the first
                                * `spec_document_has_values_under`; every key
                                * of the five value stores plus every prefix of
                                * one that ends right before a '/' or a '-'.
                                * Dropped by every mutator, freed by
                                * `spec_document_free`. Never touch directly. */
} SpecDocument;

void spec_document_init(SpecDocument *d);
void spec_document_free(SpecDocument *d);

/* Loads a `*.tomspecs.yaml` document in one call: decode the hierarchical v2
 * YAML against `tree` (the metadata tree of the document's root), populate the
 * sparse stores, and retain the parsed model version on the document
 * (SOM §21). Returns an owned heap document (free with `spec_document_free` +
 * `free`); on a format error returns NULL and, when `err` is non-NULL, writes
 * an owned message. */
SpecDocument *spec_document_from_yaml(const char *yaml, const SomMetaTree *tree,
                                      char **err);
/* Loads a `*.tomspecs.yaml` document from the file at `path` — the file
 * companion to `spec_document_from_yaml` the generated `<root>_load_file`
 * functions delegate to. Returns NULL (writing `*err`) when the file cannot
 * be read or fails to decode. */
SpecDocument *spec_document_from_file(const char *path, const SomMetaTree *tree,
                                      char **err);

/* content: returns the value at `path` or NULL; set with empty value to clear.
 * An embedded member of a bound document (spec_document_embedded_binding) is
 * written canonically; a value the binding refuses is not written
 * (spec_document_try_set_content answers the refusal). */
const char *spec_document_content(const SpecDocument *d, const char *path);
void spec_document_set_content(SpecDocument *d, const char *path,
                               const char *value);
/* spec_document_set_content, answering the refusal of the embedded binding:
 * an embedded member of a bound document is read as YAML, checked against its
 * schema and stored canonically, or refused — 0, `*err` (may be NULL) set,
 * nothing written. Returns 1 when written. */
int spec_document_try_set_content(SpecDocument *d, const char *path,
                                  const char *value, SpecEmbeddedError *err);
/* spec_document_set_content without the embedded binding. */
void spec_document_set_content_raw(SpecDocument *d, const char *path,
                                   const char *value);

/* The embedded members bound to this document, or NULL (the default): with a
 * binding, every write of a non-empty value at an embedded member through
 * spec_document_set_content — the review operations, any other writer — is
 * read as YAML, checked against the member's schema and stored canonically; a
 * value that does not read or does not pass is refused and nothing is
 * written. The codecs' loads (spec_document_load_json, the YAML and Markdown
 * readers into a fresh document) are not writes in this sense.
 * spec_document_from_yaml binds a document whose tree has an embedded member.
 * Borrowed. */
SpecEmbeddedBinding *spec_document_embedded_binding(const SpecDocument *d);
/* Binds this document's embedded members (NULL unbinds them): the document
 * takes a reference to `binding` and gives back the one it held. */
void spec_document_set_embedded_binding(SpecDocument *d,
                                        SpecEmbeddedBinding *binding);

/* heading change ids (SOM §11.2 `changes`): the change items of the section at
 * `path`, as written, in first-written order, written into `out`
 * (initialised by the callee); returns 0 (and `out` empty) when the section
 * carries none. A qualified item (`1.4.1:CHI-ITEM-2`) is kept as it is. */
int spec_document_changes(const SpecDocument *d, const char *path,
                          SomStrList *out);
/* The heading change ids at `path` comma-joined as stored, or NULL. */
const char *spec_document_changes_text(const SpecDocument *d,
                                       const char *path);
/* Sets the heading change ids at `path` to `items` (an item holds no comma);
 * an empty list (or NULL) clears them. */
void spec_document_set_changes(SpecDocument *d, const char *path,
                               const SomStrList *items);
/* Writes every section path carrying heading change ids (byte-sorted) into
 * `out` (initialised by callee). */
void spec_document_changes_paths(const SpecDocument *d, SomStrList *out);

/* A heading's change ids as stored (comma-joined) read back into its items:
 * split on `,`, empty items kept (`out` initialised by the callee). */
void spec_split_changes(const char *text, SomStrList *out);
/* The change items joined by `,`, as a heading's `changes` stores them.
 * Owned. */
char *spec_join_changes(const SomStrList *items);
/* Returns 1 iff a non-empty content leaf exists at exactly `path` (leaf-exact;
 * a value nested beneath `path` does not count). The null-free companion to
 * `spec_document_content` (SOM §21). */
int spec_document_has_content(const SpecDocument *d, const char *path);

/* forms: returns form `field_name` at `path` or NULL; empty value clears it. */
const char *spec_document_form_field(const SpecDocument *d, const char *path,
                                     const char *field_name);
void spec_document_set_form_field(SpecDocument *d, const char *path,
                                  const char *field_name, const char *value);

/* lists: borrowed item list at `list_path` (NULL when none). */
const SomStrList *spec_document_list_items(const SpecDocument *d,
                                           const char *list_path);
/* Appends a new item and returns its stable path (owned). */
char *spec_document_add_list_item(SpecDocument *d, const char *list_path);
/* Removes `item_path` and everything nested beneath it; 1 if removed. */
int spec_document_remove_list_item(SpecDocument *d, const char *item_path);

/* section ids (AA1 criteria 3–6):
 * Appends a new item, assigns it `section_id`, and returns its stable path
 * (owned). On a uniqueness collision writes `*err` (COLLISION), leaves the
 * document untouched, and returns NULL. `err` may be NULL. */
char *spec_document_add_list_item_with_section_id(SpecDocument *d,
                                                  const char *list_path,
                                                  const char *section_id,
                                                  SpecSectionIdError *err);
/* Returns the section id assigned to `item_path`, or NULL when unset. */
const char *spec_document_item_section_id(const SpecDocument *d,
                                          const char *item_path);
/* Overrides the section id of the live list item at `item_path`. Assigning the
 * current id is a no-op. On collision writes `*err` (COLLISION) and returns 0;
 * if `item_path` is not a live item writes `*err` (NOT_LIVE_ITEM) and returns
 * 0. Returns 1 on success. `err` may be NULL. */
int spec_document_set_item_section_id(SpecDocument *d, const char *item_path,
                                      const char *id, SpecSectionIdError *err);
/* Writes the section ids currently assigned within `list_path` in item order
 * (items without an id are skipped) into `out` (initialised by callee). */
void spec_document_list_item_section_ids(const SpecDocument *d,
                                         const char *list_path,
                                         SomStrList *out);

/* headlines (YRD3): the stored per-section headline at `path`, or NULL when
 * unset. Set with an empty value to clear. */
const char *spec_document_headline(const SpecDocument *d, const char *path);
void spec_document_set_headline(SpecDocument *d, const char *path,
                                const char *value);
/* Writes every path carrying a stored headline (byte-sorted) into `out`
 * (initialised by callee). */
void spec_document_headline_paths(const SpecDocument *d, SomStrList *out);

/* codeSpec (codespecs_mapping.md §9.2): the stored per-section forward
 * DocSpecs→CodeSpecs link at `path` (the comma-joined list of code locations),
 * or NULL when unset. Set with an empty value to clear. Sparse like the
 * headline. */
const char *spec_document_code_spec(const SpecDocument *d, const char *path);
void spec_document_set_code_spec(SpecDocument *d, const char *path,
                                 const char *value);
/* Writes every path carrying a stored codeSpec (byte-sorted) into `out`
 * (initialised by callee). */
void spec_document_code_spec_paths(const SpecDocument *d, SomStrList *out);

/* units (SOM §11.2): the stored generation units at `path` (the comma-joined
 * list of generation-unit ids), or NULL when the section carries none (the
 * default). Set with an empty value to clear. Sparse like codeSpec. */
const char *spec_document_units(const SpecDocument *d, const char *path);
void spec_document_set_units(SpecDocument *d, const char *path,
                             const char *value);
/* Writes every path carrying stored units (byte-sorted) into `out`
 * (initialised by callee). */
void spec_document_units_paths(const SpecDocument *d, SomStrList *out);

int spec_document_is_empty(const SpecDocument *d);
/* Returns 1 iff a key of the content, form, list, headline, codeSpec or units
 * store equals `prefix` or continues it after a '/' or a '-'. Answered by one
 * lookup in a prefix index built on the first call and dropped by every
 * mutator, so a caller asking once per model node stays linear. */
int spec_document_has_values_under(const SpecDocument *d, const char *prefix);

/* Removes every value at `prefix` and beneath it — content, form entries, list
 * items (with their nested values, assigned section ids and sequence counters),
 * stored headlines, stored codeSpecs and stored units — returning the subtree
 * to the untouched "empty = no value" state (D4).
 *
 * "Beneath" is the same containment `spec_document_has_values_under` tests:
 * `key == prefix`, or `key` starts with `prefix/` (a nested member) or
 * `prefix-` (a list item of it). This is the write-side companion to that
 * predicate, and what `spec_editor_clear_section` clears a section with.
 * Removing the values does NOT remove the node: structure lives in the model,
 * not in the document, so the path stays addressable. */
void spec_document_remove_values_under(SpecDocument *d, const char *prefix);

/* Enumerations (all byte-sorted) written into `out` (initialised by callee). */
void spec_document_content_paths(const SpecDocument *d, SomStrList *out);
void spec_document_form_paths(const SpecDocument *d, SomStrList *out);
void spec_document_list_paths(const SpecDocument *d, SomStrList *out);
void spec_document_form_field_names(const SpecDocument *d, const char *path,
                                    SomStrList *out);
size_t spec_document_list_item_count(const SpecDocument *d,
                                     const char *list_path);

/* Persistence: plain-data view / replace-all from a plain-data view. */
void spec_document_to_json(const SpecDocument *d, DocumentJson *out);
void spec_document_load_json(SpecDocument *d, const DocumentJson *j);

/* ---- moving a list item (vsctsa44) -------------------------------------- */

/* Why `spec_document_move_list_item` refused a move. The three refusals of the
 * Dart reference: an `ArgumentError`, a `RangeError` and a
 * `SpecSectionIdCollision`. */
typedef enum {
  SPEC_LIST_MOVE_OK = 0,
  /* The path is not a live list item, the destination is not a list of the
   * model, holds another element class, or the item's stored id does not fit
   * the destination's `@SectionIdPattern`. */
  SPEC_LIST_MOVE_ARGUMENT = 1,
  /* The target index lies outside 0..n, n being the destination's length
   * once the item has left it. */
  SPEC_LIST_MOVE_RANGE = 2,
  /* The item's stored id is already used by an item of the destination. */
  SPEC_LIST_MOVE_COLLISION = 3,
} SpecListMoveErrorKind;

/* A refused move. Owns `message`; initialise with `spec_list_move_error_init`
 * and release with `spec_list_move_error_free`. */
typedef struct {
  SpecListMoveErrorKind kind;
  char *message; /* owned; NULL when OK */
} SpecListMoveError;

void spec_list_move_error_init(SpecListMoveError *err);
void spec_list_move_error_free(SpecListMoveError *err);

/* The refusal's name as the conformance corpus spells it — `"argument"`,
 * `"range"`, `"collision"` — a static literal; `""` for SPEC_LIST_MOVE_OK. */
const char *spec_list_move_error_name(SpecListMoveErrorKind kind);

/* The result of `spec_document_move_list_item` (the Dart `SpecListItemMove`).
 * The two maps are kept as parallel lists in the order the move produced
 * them — the order `spec_rekey_path` matches old paths in. Owns everything;
 * release with `spec_list_item_move_free`. */
typedef struct {
  char *path;              /* the moved item's path after the move, owned */
  SomStrList renamed_from; /* every item path the move changed (old) … */
  SomStrList renamed_to;   /* … and its new path, index for index */
  SomStrList pinned_paths; /* items (by new path) that were anonymous … */
  SomStrList pinned_ids;   /* … and now store the id they had by position */
} SpecListItemMove;

void spec_list_item_move_init(SpecListItemMove *m);
void spec_list_item_move_free(SpecListItemMove *m);

/* Moves the list item at `item_path` to position `to_index` (0-based) of its
 * list, or of `to_list` (NULL: the item's own list), another list of the same
 * element class.
 *
 * A path is a position, the section id is the identity. Every affected list
 * is renumbered to `<list>-1 … <list>-n` in its new order (its seq becomes n;
 * a list left empty is dropped), and every value under each item — content,
 * forms, nested lists, headline, codeSpec, units, stored id — travels with it.
 * An anonymous item whose positional id (`spec_effective_list_item_section_id`)
 * would change has its old id stored, so its identity survives the
 * renumbering; the moved item itself is not pinned when it crosses lists (it
 * takes the destination's positional id). A caller holding anything else
 * keyed by path (the `review:` pass) re-keys it with
 * `spec_yaml_rekey_review`.
 *
 * Across lists, the destination must hold the same element class, and an item
 * with a stored id keeps it only when the id fits the destination's
 * `@SectionIdPattern` (`xxx` standing for one or more characters) and is free
 * there.
 *
 * `*out` is initialised by the callee and must be released with
 * `spec_list_item_move_free` whatever the outcome. Returns 1 on success. On a
 * refusal nothing changes, `*out` stays empty, `*err` (when non-NULL; owned
 * message, release with `spec_list_move_error_free`) names the refusal, and 0
 * is returned. `model` is borrowed. */
int spec_document_move_list_item(SpecDocument *d, const SpecModel *model,
                                 const char *item_path, long long to_index,
                                 const char *to_list, SpecListItemMove *out,
                                 SpecListMoveError *err);

/* `key` re-keyed by a move's renames (`renamed_from[i]` → `renamed_to[i]`):
 * a key equal to an old path, or under it (`old/…`, `old-…`), takes the new
 * path in its place; the first old path that matches wins. Any other key is
 * returned unchanged. Owned result. */
char *spec_rekey_path(const char *key, const SomStrList *renamed_from,
                      const SomStrList *renamed_to);

#endif /* SPEC_DOCUMENT_H */
