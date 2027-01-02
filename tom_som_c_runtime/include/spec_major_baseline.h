/* spec_major_baseline — the history reset at a major
 * (`tom_specs_release_cycles.md` §RCY-MAJ) and the clarification merge that
 * follows it (§RCY-DEF-MRG). A port of the Dart `spec_major_baseline.dart`.
 *
 * - spec_major_baseline writes the baseline entry into each document's
 *   revision history (`RVENT`) — the release the major starts from, its tag,
 *   the previous major's delivery record — and drops the previous major's
 *   revision entries, each only after its revision (`changeId`) is confirmed
 *   reachable at the previous major's tag. It never writes change marks.
 * - spec_clarification_worklist lists, per item that holds clarifications (a
 *   criterion or example with an `origin`), the item's main text, each
 *   clarification with its mapped tests, and the clarifications that overlap;
 *   spec_check_clarifications checks the documents after the merge against
 *   it.
 *
 * All are pure: the git check is the caller's (`reachable`), and so are
 * reading and writing the files (`tomspecs :spec-major-baseline`).
 *
 * Ownership: every struct a function here fills is owned by the caller and
 * released with its `*_free`; every `char *` returned is owned (`free`). */
#ifndef SPEC_MAJOR_BASELINE_H
#define SPEC_MAJOR_BASELINE_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_document_set.h"
#include "spec_impact_set.h"
#include "spec_model.h"
#include "spec_release.h"

/* The stem of a baseline entry's section id: `RVENT-REVS-BASELINE-<major>`. */
#define SPEC_BASELINE_ENTRY_STEM "RVENT-REVS-BASELINE-"

/* The section id of the baseline entry of `major`. Owned. */
char *spec_baseline_entry_id(long long major);

/* The major of `version` (its first number, leading spaces skipped): 1 with
 * `*out` set, 0 when it has none (also for NULL). */
int spec_release_major_of(const char *version, long long *out);

/* The path of the revision list (`RVENT` entries) of `doc`'s root; NULL when
 * the root has none. Owned. */
char *spec_revision_list_path(const SpecModel *model, const SpecDocument *doc);

/* The id a list item is identified by: its stored id, else the positional id
 * its list's pattern gives (`<stem>-LST-<n>` -> `<stem>-<n>`). Owned. */
char *spec_item_id_of(const SpecDocument *doc, const char *item_path);

/* Why spec_major_baseline refuses. */
typedef enum {
  SPEC_MAJOR_BASELINE_RELEASE_RELEASED = 0,
  SPEC_MAJOR_BASELINE_NOT_MAJOR = 1,
  SPEC_MAJOR_BASELINE_PREVIOUS_NOT_RELEASED = 2,
  SPEC_MAJOR_BASELINE_PREVIOUS_NO_TAG = 3,
  SPEC_MAJOR_BASELINE_UNREACHABLE_REVISION = 4,
} SpecMajorBaselineRefusalCode;

#define SPEC_MAJOR_BASELINE_REFUSAL_CODE_COUNT 5

/* `releaseReleased`, `notMajor`, ... */
const char *
spec_major_baseline_refusal_code_name(SpecMajorBaselineRefusalCode c);

/* A revision entry the baseline drops. Strings owned; NULL when absent. */
typedef struct {
  char *document, *path, *id;
  char *version, *date, *change_id;
  int reachable;
} SpecDroppedRevision;

SomJson *spec_dropped_revision_to_json(const SpecDroppedRevision *d);

/* A refused baseline: nothing is written. */
typedef struct {
  SpecMajorBaselineRefusalCode code;
  char *message;
  char *concerns; /* NULL when none */
  SpecDroppedRevision *entries;
  size_t entries_len;
} SpecMajorBaselineRefusal;

void spec_major_baseline_refusal_free(SpecMajorBaselineRefusal *r);
/* `{code, concerns, message, entries}`. Owned. */
SomJson *spec_major_baseline_refusal_to_json(const SpecMajorBaselineRefusal *r);

/* What spec_major_baseline does to one document. */
typedef enum {
  SPEC_BASELINE_WRITTEN = 0,
  SPEC_BASELINE_UNCHANGED = 1,
  SPEC_BASELINE_NO_REVISION_HISTORY = 2,
} SpecBaselineStatus;

#define SPEC_BASELINE_STATUS_COUNT 3

/* `written`, `unchanged`, `noRevisionHistory`. */
const char *spec_baseline_status_name(SpecBaselineStatus s);

/* The baseline of one document. */
typedef struct {
  char *name;
  SpecBaselineStatus status;
  char *list;   /* NULL without a revision list */
  char *entry;  /* the baseline entry's path, NULL without */
  char *author; /* NULL when none */
  SpecDroppedRevision *dropped;
  size_t dropped_len;
  /* The document written (a copy; heap, owned), status `written` only. */
  SpecDocument *written;
} SpecBaselineDocument;

/* What spec_major_baseline answers. */
typedef struct {
  long long major;
  char *release, *previous, *tag, *delivery_record;
  char *entry_id, *version, *date, *summary, *change_id;
  /* Per document, in name order. */
  SpecBaselineDocument *documents;
  size_t documents_len;
} SpecMajorBaseline;

void spec_major_baseline_free(SpecMajorBaseline *b);
/* The canonical JSON form (the documents' values are not part of it). */
SomJson *spec_major_baseline_to_json(const SpecMajorBaseline *b);

/* Whether `revision` is reachable at the previous major's tag. */
typedef int (*SpecRevisionReachable)(void *ctx, const char *revision);

/* The baseline the major `release` starts with over `documents` (by name, the
 * release document included), `previous` being the last release of the
 * previous major (see the Dart `majorBaseline`). `author` may be NULL. 1 with
 * `*out` filled; 0 with `*refusal` filled (nothing written). */
int spec_major_baseline(const SpecModel *model,
                        const SpecNamedDocument *documents,
                        size_t documents_len, const SpecReleasePart *release,
                        const SpecReleasePart *previous,
                        SpecRevisionReachable reachable, void *reachable_ctx,
                        const char *delivery_record, const char *date,
                        const char *author, SpecMajorBaseline *out,
                        SpecMajorBaselineRefusal *refusal);

/* ---- the clarification merge ------------------------------------------- */

/* The `format` of a clarification worklist's data. */
#define SPEC_CLARIFICATION_WORKLIST_FORMAT "clarification-worklist"
/* Its `formatVersion`. */
#define SPEC_CLARIFICATION_WORKLIST_FORMAT_VERSION 1

/* The test mapping a back-link index (`codespecs-backlinks`) gives: one
 * mapping per declaration citing section ids, named
 * `<package>/<file>#<name>`, its sections its `@DocSpec` tokens and the
 * tokens it cites. `*out` initialised by the callee. */
void spec_test_mappings_of_backlinks(const SomJson *backlinks,
                                     SpecImpactTestMappingList *out);

/* The worklist of the clarification merge over `documents` (by name), its
 * canonical JSON form (`format`, `formatVersion`, `changeItem`, `items`):
 * per item that holds clarifications its path, section id, headline and main
 * text, each clarification with its section id, kind, `origin`, values and
 * mapped tests (`tests` may be NULL), and the overlapping clarifications.
 * `change_item` may be NULL. Owned. */
SomJson *spec_clarification_worklist(const SpecNamedDocument *documents,
                                     size_t documents_len,
                                     const SpecImpactTestMappingList *tests,
                                     const char *change_item);

/* What spec_check_clarifications finds. */
typedef enum {
  SPEC_CLARIFICATION_TEST_UNMAPPED = 0,
  SPEC_CLARIFICATION_NOT_FOLDED = 1,
} SpecClarificationFindingCode;

#define SPEC_CLARIFICATION_FINDING_CODE_COUNT 2

/* `clarificationTestUnmapped`, `clarificationNotFolded`. */
const char *
spec_clarification_finding_code_name(SpecClarificationFindingCode c);

/* How one clarification of the worklist stands after the merge. */
typedef enum {
  SPEC_CLARIFICATION_FOLDED = 0,
  SPEC_CLARIFICATION_COMBINED = 1,
  SPEC_CLARIFICATION_KEPT = 2,
  SPEC_CLARIFICATION_OUTCOME_NOT_FOLDED = 3,
} SpecClarificationOutcome;

#define SPEC_CLARIFICATION_OUTCOME_COUNT 4

/* `folded`, `combined`, `kept`, `notFolded`. */
const char *spec_clarification_outcome_name(SpecClarificationOutcome o);

/* The documents after the clarification merge checked against `worklist`
 * (its data, as spec_clarification_worklist wrote it and the author edited
 * it), `tests` the test mapping as it is now (may be NULL). Answers the
 * canonical JSON form `{clarifications: [{document, sectionId, outcome}],
 * findings: [{code, document, sectionId, test, message}]}`. Owned. */
SomJson *spec_check_clarifications(const SpecNamedDocument *documents,
                                   size_t documents_len,
                                   const SomJson *worklist,
                                   const SpecImpactTestMappingList *tests);

#endif /* SPEC_MAJOR_BASELINE_H */
