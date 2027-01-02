/* spec_release — a release's document `PRM` (`D14ProductReleaseManagement`)
 * read into one model with the release's working copy of the Solution
 * Blueprint (`tom_specs_model_rules.md` §2.7; `tom_specs_release_cycles.md`
 * §RCY-PRM-CHK), and its checks.
 *
 * spec_release_read finds the two in a SpecDocumentSet and answers typed
 * views of the `PRM`'s parts: the release, its change set, its providers,
 * dependency changes, synchronization points, impact set reference and
 * delivery record. Every value is read as written — enum values as their
 * names (`inWork`, `fDefect`), dates as their text — so a view says what the
 * document holds and the checks (spec_release_checks) say what is wrong with
 * it. Navigation follows the model's member names, so the views read any
 * model that declares the `PRM`'s classes.
 *
 * spec_release_checks runs the checks one release can decide alone:
 * references, categories, blocked features, heading change ids, defect
 * details and delivery. spec_release_line_findings runs the one that needs a
 * product's other releases: version, base and the releases in work per line.
 *
 * A port of the Dart reference `release/spec_release.dart` and
 * `release/spec_release_checks.dart` (by way of the C++ runtime). A string
 * NULL stands for an absent value; a list (SpecStrs) is never NULL-itemed.
 * Every string, list and record of a release lives as long as the release:
 * they are allocated from it and freed with spec_release_free. */
#ifndef SPEC_RELEASE_H
#define SPEC_RELEASE_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_document_set.h"
#include "spec_model.h"

/* A list of strings of a release (owned by the release). */
typedef struct {
  const char **items;
  size_t len;
} SpecStrs;

/* A release taken in (`REL.takenIn`). */
typedef struct {
  const char *path, *id, *version, *date;
} SpecTakenInRelease;

/* A release replayed (`REL.replays`). */
typedef struct {
  const char *path, *id, *version;
} SpecReplayedRelease;

/* A replay the release owes (`REL.owedReplays`). */
typedef struct {
  const char *path, *id, *version, *date;
} SpecOwedReplay;

/* The `REL` part: the release itself. `path` is its form's path. */
typedef struct {
  const char *path;
  const char *product, *version, *kind, *line, *release_path, *status, *base,
      *planned_start, *actual_start, *planned_release, *actual_release, *tag,
      *next_review;
  SpecTakenInRelease *taken_in;
  size_t taken_in_len;
  SpecReplayedRelease *replays;
  size_t replays_len;
  SpecOwedReplay *owed_replays;
  size_t owed_replays_len;
} SpecReleasePart;

/* One run of a category F item's evidence. */
typedef struct {
  const char *path, *id, *side, *commit, *date, *result, *record;
} SpecEvidenceRun;

/* A place where the same gap was closed. */
typedef struct {
  const char *path, *id, *place, *closed_by;
} SpecGapClosure;

/* A category F item's defect detail. */
typedef struct {
  const char *path, *root_cause, *escape_note;
  SpecStrs clarifications, regression_tests;
  SpecEvidenceRun *evidence;
  size_t evidence_len;
  SpecGapClosure *same_gap_elsewhere;
  size_t same_gap_elsewhere_len;
} SpecDefectDetail;

/* An item of the change set (`CHI-ITEM-<n>`). Its form's path is
 * `<path>/content`. */
typedef struct {
  const char *path, *id;
  const char *title, *category, *todo, *source, *status, *status_reason,
      *replaces;
  SpecStrs features, requirements, stages;
  const char *intended_effect, *exclusions, *user_visible_outcome;
  const SpecDefectDetail *defect; /* NULL when the item has none */
} SpecChangeItem;

/* A provider of the release. */
typedef struct {
  const char *path, *id, *name, *kind, *quest, *repository,
      *fork_or_organisation, *spec_root, *flow;
} SpecProvider;

/* A todo a dependency change filed (`spec.generated`). */
typedef struct {
  const char *todo, *flow, *flow_status, *status;
} SpecGeneratedTodo;

/* One dependency change, an entry of the embedded list `DEPCH`. */
typedef struct {
  const char *path; /* the embedded list's content leaf */
  const char *id;
  const char *title, *status, *due, *provider, *form, *interface_path;
  SpecStrs needed_by_change_items, needed_by_features, needed_by_stages;
  /* `spec.neededBy.deferred` (dependency change 1.5): the Blueprint's
   * deferred scope items (`DFSCP-…`) that wait for the change. */
  SpecStrs needed_by_deferred;
  const char *by_contract, *by_implementation, *needed_by_release, *state,
      *planned_availability, *provider_release, *provider_release_status;
  SpecStrs change_items;
  SpecGeneratedTodo *generated;
  size_t generated_len;
  const SomJson *entry; /* the entry as read */
} SpecDependencyChange;

/* `<path>#<id>`, the entry's address. Owned. */
char *spec_dependency_change_address(const SpecDependencyChange *d);

/* A synchronization point with a partner product. */
typedef struct {
  const char *path, *id, *partner_product, *partner_release, *position, *state,
      *agreed_date, *decision;
  SpecStrs shared_sections;
  const char *shared_sections_path; /* NULL when the model has none */
} SpecSyncPoint;

/* A boolean of the delivery record: -1 not recorded, 0 false, 1 true. */
typedef int SpecOptBool;

/* An entry of the delivery record. */
typedef struct {
  const char *path, *id, *change_item;
  SpecOptBool delivered, released, acceptance_passed,
      dependencies_in_production, enabled_for_users, documentation_updated;
} SpecDeliveredItem;

/* A feature switched off. */
typedef struct {
  const char *path, *id, *feature, *dependency;
} SpecSwitchedOffFeature;

/* A feature's status. */
typedef struct {
  const char *path, *id, *feature, *status;
} SpecFeatureStatus;

/* The delivery record. Its form's path is `<path>/content`. */
typedef struct {
  const char *path;
  int present;
  SpecStrs stages_delivered;
  const char *change_report;
  SpecDeliveredItem *items;
  size_t items_len;
  SpecSwitchedOffFeature *switched_off;
  size_t switched_off_len;
  SpecFeatureStatus *feature_status;
  size_t feature_status_len;
} SpecDeliveryRecord;

/* The section id of the release document's root. */
#define SPEC_RELEASE_PRM_ROOT_SECTION_ID "PRM"
/* The section id of the Solution Blueprint's root. */
#define SPEC_RELEASE_BLUEPRINT_ROOT_SECTION_ID "SBP"

/* A release read from its set (spec_release_read). */
typedef struct {
  /* The set the release was read from: borrowed (it must outlive the
   * release), or `owned_set` when the release holds its own. */
  const SpecDocumentSet *set;
  SpecDocumentSet *owned_set;
  const char *prm_name;       /* the name of the `PRM` document in the set */
  const char *blueprint_name; /* the Blueprint document's name; NULL: none */
  SpecReleasePart release;
  SpecChangeItem *change_items;
  size_t change_items_len;
  const char *change_set_path;
  SpecProvider *providers;
  size_t providers_len;
  SpecDependencyChange *dependency_changes;
  size_t dependency_changes_len;
  const char *dependency_changes_path;
  /* Why the embedded dependency change list did not read (a SpecEmbeddedError
   * code); NULL when it read or holds nothing. */
  const char *dependency_changes_error;
  SpecSyncPoint *sync_points;
  size_t sync_points_len;
  const char *impact_set_path;
  const char *impact_set;
  SpecDeliveryRecord delivery_record;
  /* The release's allocations (private), and the parsed dependency change
   * list the entries point into. */
  SomJson *dependency_changes_json;
  void **allocs;
  size_t allocs_len, allocs_cap;
} SpecRelease;

/* Reads the release of `set` (borrowed; it must outlive `*out`): its `PRM`
 * document (root section id `PRM`) and its Blueprint (`SBP`). Returns 0 —
 * `*out` untouched — for a set without a `PRM`. Free with
 * spec_release_free. */
int spec_release_read(const SpecDocumentSet *set, SpecRelease *out);
void spec_release_free(SpecRelease *r);

/* The `PRM` document. */
const SpecDocument *spec_release_prm(const SpecRelease *r);
/* The Blueprint document, or NULL. */
const SpecDocument *spec_release_blueprint(const SpecRelease *r);
/* The change item `id`, or NULL. */
const SpecChangeItem *spec_release_item(const SpecRelease *r, const char *id);
/* The canonical JSON form of a change item, as spec_release_to_json writes
 * it in `changeItems`. Owned. */
char *spec_change_item_to_json(const SpecChangeItem *item);
/* `<product>@<version>`, the release's name in a product's line. Owned. */
char *spec_release_label(const SpecRelease *r);
/* The canonical JSON form the corpus compares. Owned. */
char *spec_release_to_json(const SpecRelease *r);

/* A comma-separated value as its items, trimmed, empty ones dropped
 * (`*out` initialised by the callee). */
void spec_split_release_list(const char *value, SomStrList *out);

/* A change item as a heading's change ids or an `origin` name it. */
typedef struct {
  char *version; /* set (owned) for `<version>:CHI-ITEM-<n>`, else NULL */
  char *id;      /* owned */
} SpecChangeItemRef;

/* Parses `text` into `*out`; 0 when it names no change item. */
int spec_change_item_ref_parse(const char *text, SpecChangeItemRef *out);
void spec_change_item_ref_free(SpecChangeItemRef *r);

/* ---- the checks ---------------------------------------------------------- */

/* Which check found a finding, in the order findings sort by. */
typedef enum {
  SPEC_RELEASE_FINDING_PRM_REFERENCE,
  SPEC_RELEASE_FINDING_PRM_CATEGORY,
  SPEC_RELEASE_FINDING_PRM_BLOCKED_FEATURE,
  SPEC_RELEASE_FINDING_PRM_UNNAMED_CHANGE,
  SPEC_RELEASE_FINDING_PRM_UNCHANGED_ITEM,
  SPEC_RELEASE_FINDING_PRM_DEFECT_DETAIL,
  SPEC_RELEASE_FINDING_PRM_CLARIFICATION_ORIGIN,
  SPEC_RELEASE_FINDING_PRM_DELIVERY,
  SPEC_RELEASE_FINDING_PRM_VERSION,
  SPEC_RELEASE_FINDING_PRM_BASE,
  SPEC_RELEASE_FINDING_PRM_LINE_IN_WORK
} SpecReleaseFindingCode;

/* The code's name (`prmReference`, …); static. */
const char *spec_release_finding_code_name(SpecReleaseFindingCode code);

/* One finding of the release checks. Strings owned; `field` and `concerns`
 * may be NULL. */
typedef struct {
  SpecReleaseFindingCode code;
  char *document; /* the `PRM`'s name */
  char *path;
  char *message;
  int info; /* severity `info`, else `finding` */
  char *field;
  char *concerns;
} SpecReleaseFinding;

/* `{code, severity, document, path, field, concerns, message}`. Owned. */
char *spec_release_finding_to_json(const SpecReleaseFinding *f);

typedef struct {
  SpecReleaseFinding *items;
  size_t len, cap;
} SpecReleaseFindings;

void spec_release_findings_free(SpecReleaseFindings *l);

/* The release kinds, in the model's order (`ReleaseKind`). */
extern const char *const SPEC_RELEASE_KINDS[];
#define SPEC_RELEASE_KINDS_COUNT 5
/* The change categories A to F, in the model's order (`ChangeCategory`). */
extern const char *const SPEC_CHANGE_CATEGORIES[];
#define SPEC_CHANGE_CATEGORIES_COUNT 6

/* The condition on which a release of `kind` takes an item of `category`
 * (`tom_specs_release_cycles.md` §RCY-MOD-KND: `yes`, `urgent`, `fixSized`
 * or `notBlocked`; static), or NULL when it does not take it. The initial
 * development accepts no category. */
const char *spec_release_category_condition(const char *kind,
                                            const char *category);
/* The category table (kind → category → condition, the model's order) as
 * compact JSON. Owned. */
char *spec_release_category_table_json(void);

/* The checks of the release of `set` (`tom_specs_model_rules.md` §2.7, checks
 * 1 to 5 and 7), into `*out` (initialised by the callee). A set without a
 * `PRM` answers no finding. `at_gate`: the defect details are complete at a
 * gate, so a missing part is a finding; before it, an info entry. Sorted by
 * code, then path, field, concerns and message. */
void spec_release_checks(const SpecDocumentSet *set, int at_gate,
                         SpecReleaseFindings *out);
/* spec_release_checks of a release already read. */
void spec_release_findings(const SpecRelease *release, int at_gate,
                           SpecReleaseFindings *out);

/* Check 6 over a product's releases: every version unique in its product
 * (`prmVersion`), every base a released release of the product (`prmBase`),
 * at most one release that is not an emergency in work per line
 * (`prmLineInWork`). In the order given (`*out` initialised by the callee). */
void spec_release_line_findings(const SpecRelease *const *releases, size_t len,
                                SpecReleaseFindings *out);

/* The line of a release: its `line`, else `<major>.x` of its version, else
 * "". Owned. */
char *spec_release_line_of(const SpecReleasePart *release);

/* Whether the dependency change `d` is available for a release planned for
 * `planned_release` (may be NULL). */
int spec_dependency_change_available(const SpecDependencyChange *d,
                                     const char *planned_release);

/* The ids the list entries of `docs` declare, by the section id of their
 * element class (`FPE`, `FRE`, `STAGE`, …): each entry's stored id, else its
 * positional one, in list order (lists sorted by path) — Dart's
 * `releaseRegistryIds`. Written into `*out` (initialised by the callee) as
 * `<sectionId>\x1f<id>` entries, each once, in the order first declared. */
void spec_release_registry_ids(const SpecModel *model,
                               const SpecDocument *const *docs, size_t len,
                               SomStrList *out);
/* Whether `ids` (spec_release_registry_ids) has `id` in `registry`. */
int spec_release_registry_declares(const SomStrList *ids, const char *registry,
                                   const char *id);

#endif /* SPEC_RELEASE_H */
