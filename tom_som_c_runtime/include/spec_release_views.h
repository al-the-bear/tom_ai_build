/* spec_release_views — release views and traces: what a release's documents
 * say for that release, its notes, and the trace from a change item to its
 * sections (the heading change ids, `tom_specs_release_cycles.md`
 * §RCY-MRK-HDG), CodeSpecs areas, code and tests. A port of the Dart
 * `spec_release_views.dart`.
 *
 * - spec_release_view_features and spec_release_view_build: the documents
 * filtered by the features (`FPE`) the release delivers — the items of other
 *   features marked as later (or deferred) or left out.
 * - spec_release_notes: the change set, what was delivered, and the summary
 *   of the base-to-release diff (SpecDiff).
 * - spec_trace: from a change item (or a section) to the sections whose
 *   heading change ids name it, the areas and IR documents they route to, the
 *   code citing them and the tests mapped to them, with the trace strip
 *   (`specified`, `codeSpecs`, `test`, `implemented`, `verified`).
 *
 * All are pure: reading the folders, routing the sections and writing the
 * files are the caller's (`tomspecs :spec-release-view`,
 * `:spec-release-notes`, `:spec-trace`). The IR document of an area is
 * spec_codespecs_ir_document (spec_impact_set.h).
 *
 * Ownership: every struct a function here fills is owned by the caller and
 * released with its `*_free`; every `char *` / SomJson returned is owned. */
#ifndef SPEC_RELEASE_VIEWS_H
#define SPEC_RELEASE_VIEWS_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_diff.h"
#include "spec_document.h"
#include "spec_document_set.h"
#include "spec_impact_set.h"
#include "spec_release.h"

/* The change item statuses whose features a release does not deliver
 * (`dropped`, `moved`). */
extern const char *const SPEC_RELEASE_VIEW_EXCLUDED_STATUSES[];
#define SPEC_RELEASE_VIEW_EXCLUDED_STATUSES_LEN 2

/* What the view does with an item of a feature the release does not
 * deliver. */
typedef enum {
  /* Shown, its headline marked `(later)` or `(deferred)`. */
  SPEC_RELEASE_VIEW_LATER_MARKED = 0,
  /* Left out. */
  SPEC_RELEASE_VIEW_LATER_OMITTED = 1,
} SpecReleaseViewLater;

/* `marked`, `omitted`. */
const char *spec_release_view_later_name(SpecReleaseViewLater l);
/* 1 with `*out` set when `name` is one of the names. */
int spec_release_view_later_from_name(const char *name,
                                      SpecReleaseViewLater *out);

/* How an item stands in the release view. */
typedef enum {
  SPEC_RELEASE_VIEW_STATE_RELEASE = 0,
  SPEC_RELEASE_VIEW_STATE_LATER = 1,
  SPEC_RELEASE_VIEW_STATE_DEFERRED = 2,
} SpecReleaseViewState;

#define SPEC_RELEASE_VIEW_STATE_COUNT 3

/* `release`, `later`, `deferred`. */
const char *spec_release_view_state_name(SpecReleaseViewState s);

/* The features `release` delivers, sorted: those its change items link (an
 * item `dropped` or `moved` delivers none), and for an initial development
 * also the features the stages it targets include. `*out` initialised by the
 * callee. */
void spec_release_view_features(const SpecRelease *release, SomStrList *out);

/* One item the view judged: an item that belongs to features. */
typedef struct {
  char *document, *path, *id;
  SomStrList features;
  SpecReleaseViewState state;
} SpecReleaseViewItem;

/* What spec_release_view_build answers. */
typedef struct {
  SomStrList features; /* delivered, sorted */
  SomStrList deferred; /* sorted */
  SpecReleaseViewLater later;
  char *path; /* NULL when the view is not restricted */
  SpecReleaseViewItem *items;
  size_t items_len;
  /* The filtered documents (heap, owned), by name in `names`' order. */
  SomStrList names;
  SpecDocument **documents;
} SpecReleaseView;

void spec_release_view_free(SpecReleaseView *v);
/* The canonical JSON form (the documents' values are not part of it). */
SomJson *spec_release_view_to_json(const SpecReleaseView *v);

/* The view of `documents` (by name) for a release delivering `features`
 * (see the Dart `releaseView`); `path` (NULL: none) restricts it to that
 * subtree. The documents given are not changed. */
void spec_release_view_build(const SpecNamedDocument *documents,
                             size_t documents_len, const SomStrList *features,
                             SpecReleaseViewLater later, const char *path,
                             SpecReleaseView *out);

/* The notes of `release` as their canonical JSON form (`product`, `version`,
 * `kind`, `status`, `base`, `released`, `items`, `delivered`,
 * `notDelivered`, `diff`): its change set; once released, what its delivery
 * record says was delivered and what not; and, given `diff` (NULL: none; an
 * initial development never has one), per document the changes counted by
 * kind and the sections changed. Owned. */
SomJson *spec_release_notes(const SpecRelease *release, const SpecDiff *diff);

/* A state of the trace strip. */
typedef enum {
  SPEC_TRACE_YES = 0,
  SPEC_TRACE_NO = 1,
  SPEC_TRACE_NOT_APPLICABLE = 2,
  SPEC_TRACE_NOT_AVAILABLE = 3,
} SpecTraceState;

#define SPEC_TRACE_STATE_COUNT 4

/* `yes`, `no`, `notApplicable`, `notAvailable`. */
const char *spec_trace_state_name(SpecTraceState s);

/* The columns of the trace strip, in order. */
extern const char *const SPEC_TRACE_STRIP_COLUMNS[];
#define SPEC_TRACE_STRIP_COLUMNS_LEN 5

/* One section's routing to a CodeSpecs area (borrowed strings). */
typedef struct {
  const char *path, *area, *ir_document;
} SpecTraceRoute;

/* One extract entry as the trace reads it (borrowed strings). */
typedef struct {
  const char *area, *path, *section_id;
} SpecTraceExtractEntry;

/* One test of the release's last recorded run and its result (`pass` or
 * `fail`; borrowed strings). */
typedef struct {
  const char *test, *result;
} SpecTraceRun;

/* The inputs of spec_trace (borrowed). A list pointer NULL: not given. */
typedef struct {
  /* Exactly one of `item` (a change item, `CHI-ITEM-<n>` or a taken-in
   * item's qualified `<version>:CHI-ITEM-<n>`) and `section` (a path). */
  const char *item, *section;
  /* The release's change set (for a category F item's red-green evidence). */
  const SpecChangeItem *change_items;
  size_t change_items_len;
  const SpecTraceRoute *routes;
  size_t routes_len;
  const SpecTraceExtractEntry *extracts;
  size_t extracts_len;
  const SomJson *backlinks; /* `codespecs-backlinks` */
  const SpecImpactTestMappingList *tests;
  const SpecTraceRun *runs;
  size_t runs_len;
  /* The release's phase; `has_phase` 0: not given. */
  int has_phase;
  long long phase;
} SpecTraceInput;

/* The trace over `documents` (by name) as its canonical JSON form (`item`,
 * `section`, `sections`, `items`, `areas`, `extractAreas`, `code`, `tests`,
 * `strip`; a column whose input was not given is `notAvailable`) — see the
 * Dart `specTrace`. NULL, with `*err` (owned, may be NULL) set, unless
 * exactly one of item and section is given. */
SomJson *spec_trace(const SpecNamedDocument *documents, size_t documents_len,
                    const SpecTraceInput *in, char **err);

#endif /* SPEC_RELEASE_VIEWS_H */
