/* spec_take_in — a take-in: another line's released release merged into a
 * release in work as release change marks, up to the end of its Phase 3
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK). A port of the Dart reference
 * `release/spec_take_in.dart`, built on the three-way merge
 * (spec_three_way_merge).
 *
 * Every string a record holds is owned by it; every input is borrowed. */
#ifndef SPEC_TAKE_IN_H
#define SPEC_TAKE_IN_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_json_schema.h"
#include "spec_model.h"
#include "spec_release.h"
#include "spec_three_way_merge.h"

/* Why spec_take_in refuses. */
typedef enum {
  SPEC_TAKE_IN_NO_BASE,
  SPEC_TAKE_IN_PAST_PHASE3,
  SPEC_TAKE_IN_NOT_RELEASED,
  SPEC_TAKE_IN_WRONG_DIRECTION,
  SPEC_TAKE_IN_BASE_MISMATCH,
  SPEC_TAKE_IN_PRM_INVALID
} SpecTakeInRefusalCode;
#define SPEC_TAKE_IN_REFUSAL_CODES_COUNT 6

/* `noBase`, `pastPhase3`, …; static. */
const char *spec_take_in_refusal_code_name(SpecTakeInRefusalCode code);

/* A refused take-in (`message` owned; NULL while none). */
typedef struct {
  SpecTakeInRefusalCode code;
  char *message;
} SpecTakeInRefusal;

void spec_take_in_refusal_init(SpecTakeInRefusal *r);
void spec_take_in_refusal_free(SpecTakeInRefusal *r);
/* `{code, message}`. Owned. */
char *spec_take_in_refusal_to_json(const SpecTakeInRefusal *r);

/* One side of a take-in: its documents (one per root, the `PRM` aside) by
 * name and its release document. Borrowed. */
typedef struct {
  const char *const *names;
  const SpecDocument *const *documents;
  size_t len;
  const SpecDocument *prm;
} SpecTakeInSide;

/* A taken-in change written as release change marks. */
typedef struct {
  char *document, *path, *field, *kind;
  SomStrList items;
} SpecTakeInMark;

/* A taken-in change that meets a section of the impact set. */
typedef struct {
  char *path, *root, *overlap, *section;
} SpecTakeInOverlap;

/* What spec_take_in answers. */
typedef struct {
  char *version;
  int already_taken_in;
  /* The release's documents after the take-in (heap; the unchanged ones
   * copies), in the order of the release side, and the `PRM` (NULL with
   * `already_taken_in`). */
  SomStrList names;
  SpecDocument **documents;
  SpecDocument *prm;
  SomStrList changed;
  /* Per document (by name, `merge_names[i]`), what the merge did. */
  SomStrList merge_names;
  SpecThreeWayReport *merges;
  SpecTakeInMark *marks;
  size_t marks_len, marks_cap;
  char *checks; /* the document-set checks as JSON, NULL for none */
  int impact_checked;
  SomStrList changed_documents, changed_paths; /* index for index */
  SpecTakeInOverlap *overlaps;
  size_t overlaps_len, overlaps_cap;
} SpecTakeInResult;

void spec_take_in_result_free(SpecTakeInResult *r);
/* The conflicts the take-in left, over every document. */
size_t spec_take_in_result_conflicts(const SpecTakeInResult *r);
/* The canonical JSON form (SpecTakeInResult.toJson). Owned. */
char *spec_take_in_result_to_json(const SpecTakeInResult *r);

/* The inputs of spec_take_in besides the three sides. Borrowed. */
typedef struct {
  const char *date;
  const SpecDocument *const *others; /* the product's other PRMs */
  size_t others_len;
  const SomJson *impact; /* the impact set, NULL for none */
  int phase;             /* 0: not given */
  const char *author;    /* NULL: none */
  const char *at;        /* NULL: now */
  SpecSchemaResolver *schemas;
} SpecTakeInOptions;

/* Whether results may flow from the release `from` into `into`
 * (§RCY-PAR-FWD): forward only. */
int spec_take_in_flows_forward(const SpecReleasePart *from,
                               const SpecReleasePart *into);

/* Takes the released release `from` into the release in work `release`,
 * against their common `base` (the Dart `takeIn`): 1 with `*out` filled, 0
 * with `*err` set (nothing written). */
int spec_take_in(const SpecModel *model, const SpecTakeInSide *release,
                 const SpecTakeInSide *from, const SpecTakeInSide *base,
                 const SpecTakeInOptions *options, SpecTakeInResult *out,
                 SpecTakeInRefusal *err);

#endif /* SPEC_TAKE_IN_H */
