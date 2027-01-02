/* spec_version_compare — two versions of one TomSpecs document compared value
 * by value (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report
 * format, `tom_specs_change_report.md`). A port of the Dart reference
 * `spec_version_compare.dart`.
 *
 * spec_compare_versions works per document and per section, never on the
 * whole document's text: content values, form fields by name, headlines,
 * `codeSpec` and `units`, list items matched by their section id, and
 * embedded values (SOM §11.3 rule 7) by their entries' item key. Every change
 * is `added`, `removed` or `changed`. The round end (spec_round_end) and the
 * semantic diff (spec_diff) build on its result.
 *
 * Strings answered are owned unless said otherwise. */
#ifndef SPEC_VERSION_COMPARE_H
#define SPEC_VERSION_COMPARE_H

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_json_schema.h"
#include "spec_model.h"

/* How spec_compare_versions reads a value before it compares it. */
typedef enum {
  /* As the release has it: every release change mark accepted, every review
   * mark rejected, the comment, question and conflict blocks removed. */
  SPEC_COMPARE_VIEW_RELEASE,
  /* As written: marks and annotation blocks are part of the text. */
  SPEC_COMPARE_VIEW_RAW,
} SpecCompareView;

/* `release` / `raw`. */
const char *spec_compare_view_name(SpecCompareView v);
/* The view named `name`; 0 when none is. */
int spec_compare_view_from_name(const char *name, SpecCompareView *out);

/* What happened to a value, an item or a list. */
typedef enum {
  SPEC_VERSION_CHANGE_ADDED,
  SPEC_VERSION_CHANGE_REMOVED,
  SPEC_VERSION_CHANGE_CHANGED,
} SpecVersionChangeKind;

#define SPEC_VERSION_CHANGE_KIND_COUNT 3
/* `added` / `removed` / `changed`. */
const char *spec_version_change_kind_name(SpecVersionChangeKind k);

/* What a SpecVersionChange is about, in the order changes sort by. */
typedef enum {
  SPEC_VERSION_VALUE_CONTENT,
  SPEC_VERSION_VALUE_FORM_FIELD,
  SPEC_VERSION_VALUE_HEADLINE,
  SPEC_VERSION_VALUE_CODE_SPEC,
  SPEC_VERSION_VALUE_UNITS,
  SPEC_VERSION_VALUE_ITEM,
  SPEC_VERSION_VALUE_ITEM_ID,
  SPEC_VERSION_VALUE_ORDER,
} SpecVersionValueKind;

#define SPEC_VERSION_VALUE_KIND_COUNT 8
/* `content`, `formField`, `headline`, `codeSpec`, `units`, `item`, `itemId`,
 * `order`. */
const char *spec_version_value_kind_name(SpecVersionValueKind k);

/* One change of an embedded value, by the item key of its entry. */
typedef struct {
  SpecVersionChangeKind kind;
  char *key;          /* the entry's item-key value, NULL for none */
  char *pointer;      /* JSON Pointer inside the entry (or value); "" whole */
  SomJson *old_value; /* NULL when added (a JSON null is a SomJson null) */
  SomJson *new_value; /* NULL when removed */
} SpecEmbeddedChange;

typedef struct {
  SpecEmbeddedChange *items;
  size_t len, cap;
} SpecEmbeddedChanges;

void spec_embedded_changes_init(SpecEmbeddedChanges *l);
void spec_embedded_changes_free(SpecEmbeddedChanges *l);
/* A deep copy of `src` into `dst` (initialised by the callee). */
void spec_embedded_changes_copy(SpecEmbeddedChanges *dst,
                                const SpecEmbeddedChanges *src);
/* `{kind, key, pointer, old, new}`. */
char *spec_embedded_change_to_json(const SpecEmbeddedChange *c);

/* One change between two versions of a document (see the Dart reference for
 * each field). */
typedef struct {
  SpecVersionChangeKind kind;
  SpecVersionValueKind what;
  char *path;
  char *from_path;  /* NULL when added */
  char *field;      /* a form field, `@headline`, `@codeSpec`, `@units`; NULL */
  char *section;    /* the section the change belongs to */
  char *section_id; /* item / itemId: the item's section id; NULL */
  char *old_value;  /* NULL when added */
  char *new_value;  /* NULL when removed */
  int has_embedded; /* whether `embedded` holds the value's entry changes */
  SpecEmbeddedChanges embedded;
} SpecVersionChange;

void spec_version_change_free(SpecVersionChange *c);
/* A deep copy. */
void spec_version_change_copy(SpecVersionChange *dst,
                              const SpecVersionChange *src);
/* `{kind, what, path, fromPath, field, section, sectionId, old, new,
 * embedded}`. */
char *spec_version_change_to_json(const SpecVersionChange *c);

/* What spec_compare_versions answers. */
typedef struct {
  /* Every change, ordered by path, then the kind of value, then the field. */
  SpecVersionChange *changes;
  size_t len, cap;
  /* The items matched in both versions whose path differs: earlier path
   * `renamed_from[i]` → later path `renamed_to[i]`, by earlier path. */
  SomStrList renamed_from, renamed_to;
} SpecVersionComparison;

void spec_version_comparison_init(SpecVersionComparison *c);
void spec_version_comparison_free(SpecVersionComparison *c);
/* The later path of the earlier `path` (NULL when not renamed). Borrowed. */
const char *spec_version_comparison_renamed(const SpecVersionComparison *c,
                                            const char *path);
/* `{changes, renamed}`. */
char *spec_version_comparison_to_json(const SpecVersionComparison *c);

/* `value` read as `view` reads it. */
char *spec_compare_view_text(const char *value, SpecCompareView view);

/* `value` as the round began: every inline mark rejected and every comment,
 * question and conflict block removed. */
char *spec_round_original_text(const char *value);

/* `from` and `to`, two versions of one document, compared value by value
 * (see the Dart reference `compareSpecVersions`). `model` may be NULL (items
 * then match by stored id and path only, embedded values compare as text);
 * `schemas` may be NULL. `*out` is initialised by the callee. */
void spec_compare_spec_versions(const SpecDocument *from,
                                const SpecDocument *to, const SpecModel *model,
                                SpecCompareView view,
                                SpecSchemaResolver *schemas,
                                SpecVersionComparison *out);

/* Two embedded values compared as data: with `item_key` (may be NULL), two
 * lists whose entries are matched by that key; else place by place from the
 * top. `*out` is initialised by the callee. */
void spec_diff_embedded_values(const SomJson *from, const SomJson *to,
                               const char *item_key, SpecEmbeddedChanges *out);

/* JSON equality of two embedded values (NULL reads as null): numbers by value,
 * lists item by item, mappings by key set and value. */
int spec_embedded_values_equal(const SomJson *a, const SomJson *b);

/* The section id of the list item `item_path` of `doc` (a document of
 * `model`): its stored id, else the one its list's pattern gives its
 * position; NULL when the path names no list item of the model. */
char *spec_list_item_section_id(const SpecModel *model, const SpecDocument *doc,
                                const char *item_path);

/* The list an item path `<list>-<n>` belongs to, or NULL. */
char *spec_list_of_item(const char *item_path);

#endif /* SPEC_VERSION_COMPARE_H */
