/* spec_consolidate — the consolidation of a major
 * (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): what its released
 * releases delivered, read from their release documents' delivery records
 * (`DLR`), the one place delivery is recorded.
 *
 * spec_consolidate is pure: it takes the releases as read (SpecRelease, each
 * with its release's Blueprint copy) and answers a SpecConsolidation. Finding
 * the folders and writing the report are the caller's
 * (`tomspecs :spec-consolidate`).
 *
 * A port of the Dart reference `release/spec_consolidate.dart`. */
#ifndef SPEC_CONSOLIDATE_H
#define SPEC_CONSOLIDATE_H

#include <stddef.h>

#include "som_util.h"
#include "spec_release.h"

/* Why a consolidation reports a release or an item. */
typedef enum {
  SPEC_CONSOLIDATION_DELIVERED_WITHOUT_RELEASE,
  SPEC_CONSOLIDATION_DELIVERED_TWICE,
  SPEC_CONSOLIDATION_NOT_RELEASED,
  SPEC_CONSOLIDATION_BASE_MISSING
} SpecConsolidationFindingCode;
#define SPEC_CONSOLIDATION_FINDING_CODE_COUNT 4

/* The code's name (`deliveredWithoutRelease`, …); static. */
const char *
spec_consolidation_finding_code_name(SpecConsolidationFindingCode code);

/* One finding. Strings owned; `concerns` may be NULL. */
typedef struct {
  SpecConsolidationFindingCode code;
  char *release, *document, *concerns, *message;
} SpecConsolidationFinding;

/* What delivered one feature, requirement or stage. */
typedef struct {
  char *id;
  char *delivered_by; /* NULL: none */
  SomStrList delivered_in, switched_off_in;
  int planned;
} SpecConsolidatedEntry;

/* One change item of the major, `<version>:CHI-ITEM-<n>`, at its original
 * release. `title`, `status`, `replaces` may be NULL. */
typedef struct {
  char *item, *release, *title, *status, *replaces;
  int delivered;
  SomStrList delivered_in, lines, replayed_by;
} SpecConsolidatedItem;

/* A change item taken or later and not delivered. */
typedef struct {
  char *item, *title, *status;
  int recorded;
} SpecNotDeliveredItem;

/* A feature switched off and delivered by no release. */
typedef struct {
  char *feature, *release, *dependency;
} SpecNotDeliveredFeature;

/* A dependency change open in the newest released `PRM`. */
typedef struct {
  char *release, *id, *title, *status, *provider;
} SpecOpenDependencyChange;

/* What spec_consolidate answers. Everything owned. */
typedef struct {
  char *product; /* NULL: none */
  int has_major;
  long long major;
  SomStrList releases, left_out;
  SpecConsolidatedEntry *features, *requirements, *stages;
  size_t features_len, requirements_len, stages_len;
  SpecConsolidatedItem *items;
  size_t items_len;
  SpecNotDeliveredItem *not_items;
  size_t not_items_len;
  SpecNotDeliveredFeature *not_switched_off;
  size_t not_switched_off_len;
  SomStrList not_stages;
  SpecOpenDependencyChange *open_dependency_changes;
  size_t open_dependency_changes_len;
  SpecConsolidationFinding *findings;
  size_t findings_len;
} SpecConsolidation;

/* The change item statuses from `taken` on. */
extern const char *const SPEC_TAKEN_ITEM_STATUSES[];
#define SPEC_TAKEN_ITEM_STATUSES_COUNT 4

/* The line of `version`: `<major>.<minor>` (owned), or NULL for no version. */
char *spec_release_minor_line(const char *version);

/* What the released releases among `releases` — the releases of one major,
 * each read with its release's Blueprint copy — delivered
 * (`tom_specs_release_cycles.md` §RCY-PRM-DLV), into `*out`. */
void spec_consolidate(const SpecRelease *const *releases, size_t len,
                      SpecConsolidation *out);
void spec_consolidation_free(SpecConsolidation *c);
/* The canonical JSON form. Owned. */
char *spec_consolidation_to_json(const SpecConsolidation *c);

#endif /* SPEC_CONSOLIDATE_H */
