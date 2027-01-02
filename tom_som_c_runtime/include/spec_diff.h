/* spec_diff — the semantic diff of two versions of a specification (RC-T1,
 * `tom_specs_release_cycles.md`): two document sets compared document by
 * document, every change `added`, `removed`, `moved` or `changed` with its
 * old and new value, its text diff and its section's heading change ids, and
 * its Markdown report. A port of the Dart reference `spec_diff.dart`.
 *
 * Strings answered are owned unless said otherwise. */
#ifndef SPEC_DIFF_H
#define SPEC_DIFF_H

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_document_set.h"
#include "spec_json_schema.h"
#include "spec_model.h"
#include "spec_version_compare.h"

/* How the inline marks of both sides are read before they are compared. */
typedef enum {
  SPEC_DIFF_MARKS_ACCEPT, /* every mark accepted, every block removed */
  SPEC_DIFF_MARKS_REJECT, /* every mark rejected, every block removed */
  SPEC_DIFF_MARKS_KEEP,   /* as written */
} SpecDiffMarks;

#define SPEC_DIFF_MARKS_COUNT 3
/* `accept` / `reject` / `keep`. */
const char *spec_diff_marks_name(SpecDiffMarks m);
/* The mode named `name`; 0 when none is. */
int spec_diff_marks_from_name(const char *name, SpecDiffMarks *out);

/* What happened at a place. */
typedef enum {
  SPEC_DIFF_ADDED,
  SPEC_DIFF_REMOVED,
  SPEC_DIFF_MOVED,
  SPEC_DIFF_CHANGED,
} SpecDiffChangeKind;

#define SPEC_DIFF_CHANGE_KIND_COUNT 4
/* `added` / `removed` / `moved` / `changed`. */
const char *spec_diff_change_kind_name(SpecDiffChangeKind k);

/* Why two sides are not compared. */
typedef enum {
  SPEC_DIFF_REFUSAL_NONE = 0,
  SPEC_DIFF_REFUSAL_FROM_DOCUMENTS, /* `fromDocuments` */
  SPEC_DIFF_REFUSAL_TO_DOCUMENTS,   /* `toDocuments` */
} SpecDiffRefusalCode;

#define SPEC_DIFF_REFUSAL_CODE_COUNT 2
/* `fromDocuments` / `toDocuments` ("" for none). */
const char *spec_diff_refusal_code_name(SpecDiffRefusalCode c);

/* Two sides spec_diff does not compare. */
typedef struct {
  SpecDiffRefusalCode code;
  char *set;     /* the document set's refusal (its JSON), NULL for none */
  char *message; /* owned */
} SpecDiffRefusal;

void spec_diff_refusal_init(SpecDiffRefusal *r);
void spec_diff_refusal_free(SpecDiffRefusal *r);
/* `{code, set, message}`. */
char *spec_diff_refusal_to_json(const SpecDiffRefusal *r);

/* One change of the diff. */
typedef struct {
  char *path;
  SpecDiffChangeKind kind;
  char *field;        /* NULL for none */
  char *from, *to;    /* a move's two paths; NULL else */
  SomJson *old_value; /* NULL when none (a text: a JSON string) */
  SomJson *new_value; /* NULL when none */
  char *text_diff;    /* NULL for none */
  int has_change_ids; /* whether `change_ids` is given */
  SomStrList change_ids;
  char *section; /* the section the change belongs to */
} SpecDiffChange;

void spec_diff_change_free(SpecDiffChange *c);
/* `{path, kind, ...}`: each other key that has a value. */
char *spec_diff_change_to_json(const SpecDiffChange *c);

/* One document of the diff. */
typedef struct {
  char *document; /* its name */
  char *root;     /* its root's section id */
  SpecDiffChange *changes;
  size_t len, cap;
} SpecDiffDocument;

/* What spec_diff answers. */
typedef struct {
  char *from, *to; /* the two sides, as named */
  SpecDiffDocument *documents;
  size_t len, cap;
} SpecDiff;

void spec_diff_init(SpecDiff *d);
void spec_diff_free(SpecDiff *d);
/* The number of changes of each kind (indexed by SpecDiffChangeKind) and in
 * all (the return value). */
size_t spec_diff_counts(const SpecDiff *d,
                        size_t counts[SPEC_DIFF_CHANGE_KIND_COUNT]);
/* `{added, removed, moved, changed, total}`. */
char *spec_diff_counts_json(const SpecDiff *d);
/* Whether the two sides are equal. */
int spec_diff_is_empty(const SpecDiff *d);
/* `{from, to, documents, counts}`. */
char *spec_diff_to_json(const SpecDiff *d);

/* The semantic diff of `from` and `to` (each `from_len` / `to_len` named
 * documents; the files of one root are fragments of one document, assembled
 * first), named `from_label` and `to_label` (NULL: `from` / `to`). `path`
 * (NULL for all) keeps the changes at or below a document path; `schemas`
 * may be NULL. Returns 1 filling `*out` (initialised by the callee); 0 with
 * `*refusal` (initialised by the callee) when a side does not form a set. */
int spec_diff(const SpecModel *model, const SpecNamedDocument *from,
              size_t from_len, const SpecNamedDocument *to, size_t to_len,
              const char *from_label, const char *to_label, SpecDiffMarks marks,
              const char *path, SpecSchemaResolver *schemas, SpecDiff *out,
              SpecDiffRefusal *refusal);

/* The diff as a Markdown report. */
char *spec_diff_markdown(const SpecDiff *d);

#endif /* SPEC_DIFF_H */
