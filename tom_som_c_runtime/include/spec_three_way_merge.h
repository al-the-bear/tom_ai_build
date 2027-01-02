/* spec_three_way_merge — the three-way merge of two versions of a
 * specification document against their common base
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK, a take-in and a merge of
 * lines) and the cut of a merged document back into its fragments. A port
 * of the Dart reference `release/spec_three_way_merge.dart` (a part of the
 * team review merge's library), built on the review merge's engine
 * (spec_review_merge.c): paths canonical by section id, the homes of blocks,
 * items copied and compared whole, moves found by the longest common
 * subsequence and the conflict block of SOM §11.9.8.
 *
 * Every string a record holds is owned by it; every input is borrowed. */
#ifndef SPEC_THREE_WAY_MERGE_H
#define SPEC_THREE_WAY_MERGE_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_document_assembly.h"
#include "spec_json_schema.h"
#include "spec_model.h"

/* ---- the three-way merge ------------------------------------------------- */

/* How a text is read when the three are compared (NULL: as written): an owned
 * view of `text`. */
typedef char *(*SpecThreeWayView)(const char *text);

/* The options of spec_merge_three_way. Borrowed; initialise with
 * spec_three_way_options_init. */
typedef struct {
  const SpecModel *model;   /* the model both sides are read with */
  const char *ours_label;   /* the name the blocks give our side (`ours`) */
  const char *theirs_label; /* the name they give their side (`theirs`) */
  /* Only their changes at or below this document path (of ours) are taken;
   * NULL: the whole document. */
  const char *path;
  SpecThreeWayView view;
  /* A value both sides changed differently keeps ours (1, a take-in) or the
   * base's (0, the default) beside its block. */
  int conflict_keeps_ours;
  /* Heading change ids merged as sets (1, the default); 0 keeps ours. */
  int merge_change_ids;
} SpecThreeWayOptions;

/* The defaults: labels `ours` / `theirs`, the whole document, no view, the
 * base kept, change ids merged. */
void spec_three_way_options_init(SpecThreeWayOptions *o,
                                 const SpecModel *model);

/* One conflict, written as the conflict block `id` (`X-<n>`). `field` NULL
 * for none; `paragraph` -1 for a whole value. */
typedef struct {
  char *id, *topic, *path, *field;
  long long paragraph;
  char *base, *ours, *theirs;
} SpecThreeWayConflict;

/* A value or item the merge took: from `ours`, `theirs` or `both`, and how
 * (`added`, `removed`, `changed`, `moved`). `field` NULL for content or an
 * item. */
typedef struct {
  char *path, *field, *from, *kind;
} SpecThreeWayChange;

/* Their item taken under a new id. */
typedef struct {
  char *from, *to, *path;
} SpecThreeWayRename;

/* What the merge did (SpecThreeWayReport). */
typedef struct {
  SpecThreeWayChange *merged;
  size_t merged_len, merged_cap;
  SpecThreeWayConflict *conflicts;
  size_t conflicts_len, conflicts_cap;
  SpecThreeWayChange *added;
  size_t added_len, added_cap;
  SpecThreeWayChange *removed;
  size_t removed_len, removed_cap;
  SpecThreeWayChange *moved;
  size_t moved_len, moved_cap;
  SpecThreeWayRename *renamed;
  size_t renamed_len, renamed_cap;
} SpecThreeWayReport;

void spec_three_way_report_init(SpecThreeWayReport *r);
void spec_three_way_report_free(SpecThreeWayReport *r);
/* `{merged, conflicts, added, removed, moved[, renamed]}`. Owned. */
char *spec_three_way_report_to_json(const SpecThreeWayReport *r);
/* `{path, field, from, kind}`. Owned. */
char *spec_three_way_change_to_json(const SpecThreeWayChange *c);

/* What spec_merge_three_way answers. */
typedef struct {
  SpecDocument *merged; /* heap; ours with their changes taken */
  SpecThreeWayReport report;
} SpecThreeWayResult;

/* Whether the merge left no conflict. */
int spec_three_way_result_clean(const SpecThreeWayResult *r);
void spec_three_way_result_free(SpecThreeWayResult *r);

/* Merges `ours` and `theirs` against their common `base` per section and per
 * value (the Dart `mergeThreeWay`): items matched by section id, added,
 * removed and moved; values merged per paragraph, form field, typed value and
 * headline; embedded values as data by item key; heading change ids as sets;
 * conflicts written as `X-<n>` blocks numbered after the highest of ours.
 * None of the three is written; `*out` is initialised here. */
void spec_merge_three_way(const SpecDocument *base, const SpecDocument *ours,
                          const SpecDocument *theirs,
                          const SpecThreeWayOptions *options,
                          SpecThreeWayResult *out);

/* `merged` (a document assembled from `fragments`) cut back into its
 * fragments: every value to the fragment that holds it, or its nearest
 * ancestor, by section id, else to the first. `out` (length
 * `fragments_len`, filled here) gets one heap document per fragment, in the
 * fragments' order; free each with spec_document_free and free(). */
void spec_split_into_fragments(const SpecModel *model,
                               const SpecDocument *merged,
                               const SpecAssemblyFragment *fragments,
                               size_t fragments_len, SpecDocument **out);

#endif /* SPEC_THREE_WAY_MERGE_H */
