/* spec_candidates_sync — the specification's open scope in the candidates
 * group (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
 * :spec-candidates-sync`): the plan that keeps a product's candidates group
 * level with the Solution Blueprint's deferred features and the features of
 * its stage plan that are not delivered yet.
 *
 * The sync computes; it writes nothing. The plan (format
 * `candidates-sync-plan/1.0`) is applied by the extension through its todo
 * writers (`tomAi_syncSpecTodos`).
 *
 * - What becomes a candidate: every deferred feature (`DFSCP`), and every
 *   feature of the stage plan (`FPE` with a target stage) whose target stage
 *   no released `PRM` delivered, that no released `PRM` delivered and that
 *   no release in work has in its scope (its delivery record lists the
 *   feature with another status than `Not in this release`).
 * - A deferred feature that is a feature of the register (its `feature`
 *   names it) is no candidate of its own while the feature is one: the
 *   feature's candidate carries the deferred item's text (its
 *   `itemDescription`, `targetPhase` and `deferralReason`).
 * - Groups: one group per stage holding its features, one group for all
 *   deferred features, both inside the product's candidates group
 *   (`ensureGroups`).
 * - A changed feature (its headline or `featureDescription`) updates its
 *   candidate's title and description. A candidate with `change_item`, or
 *   inside a group with one, is taken and never touched.
 * - Removed or delivered: the candidate is cancelled with a note.
 * - Blocked: the dependency changes of the product's releases (the `PRM`s'
 *   `DEPCH` entries, a withdrawn release's left out) that name a feature in
 *   `neededBy.features`, its target stage in `neededBy.stages` or a deferred
 *   item in `neededBy.deferred` block its candidate: the entry's generated
 *   todos (`generated`) that are still open go into `blocked_by`; an entry
 *   that names it but has no generated todo yet is the finding
 *   `unfiledDependency` (`<product>@<version>#DEP-<n>`).
 *
 * A port of the Dart reference `release/spec_candidates_sync.dart`: its
 * `planCandidatesSync` is spec_plan_candidates_sync, `candidatesSyncIdStem`
 * spec_candidates_sync_id_stem, `candidatesFileOf` spec_candidates_file_of.
 * Reads no file. */
#ifndef SPEC_CANDIDATES_SYNC_H
#define SPEC_CANDIDATES_SYNC_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_dep_check.h"
#include "spec_document.h"
#include "spec_model.h"
#include "spec_release.h"

/* The plan's format id (Dart's `kCandidatesSyncPlanFormat`). */
#define SPEC_CANDIDATES_SYNC_PLAN_FORMAT "candidates-sync-plan"
/* The plan's format version (`kCandidatesSyncPlanVersion`). */
#define SPEC_CANDIDATES_SYNC_PLAN_VERSION "1.0"
/* The `$id` of the plan's JSON Schema, bundled with `tomspecs`
 * (`kCandidatesSyncPlanSchemaId`). */
#define SPEC_CANDIDATES_SYNC_PLAN_SCHEMA_ID                                    \
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"   \
  "candidates-sync-plan/1.0/candidates-sync-plan.schema.json"
/* The candidate flow every synced candidate runs, `candidate@<product>`
 * (`kCandidateFlow`). */
#define SPEC_CANDIDATE_FLOW "candidate"
/* The candidate flow's status a synced candidate is written at
 * (`kCandidateFlowAccepted`). */
#define SPEC_CANDIDATE_FLOW_ACCEPTED "accepted"
/* The category of a synced candidate: a planned or deferred feature
 * (`kCandidateCategoryFeature`). */
#define SPEC_CANDIDATE_CATEGORY_FEATURE "C"

/* The todo statuses at which a candidate is no longer the sync's to manage
 * (`kCandidateClosedStatuses`): `cancelled`, `completed`. */
extern const char *const SPEC_CANDIDATE_CLOSED_STATUSES[];
#define SPEC_CANDIDATE_CLOSED_STATUSES_COUNT 2

/* The plan: the groups to make sure of, the candidates to create, update,
 * move and cancel, and what the sync could not resolve. Every list is a JSON
 * array of objects in the shape of the schema `candidates-sync-plan/1.0`.
 * Everything owned; free with spec_candidates_sync_plan_free. */
typedef struct {
  char *quest, *product, *blueprint, *id_stem;
  /* The candidates group (`<quest>/<id>`), NULL while it does not exist. */
  char *candidates_group;
  /* The released releases whose delivery was read (`<product>@<version>`). */
  SomStrList releases;
  SomJson *ensure_groups, *create, *update, *move, *cancel, *findings;
} SpecCandidatesSyncPlan;

/* Whether the plan changes nothing: the candidates group is level
 * (`isEmpty`). */
int spec_candidates_sync_plan_is_empty(const SpecCandidatesSyncPlan *plan);
/* The plan file's JSON value (`candidates-sync-plan/1.0`: format,
 * formatVersion, quest, product, blueprint, idStem, candidatesGroup,
 * releases, ensureGroups, create, update, move, cancel, findings). Owned. */
SomJson *
spec_candidates_sync_plan_to_json_value(const SpecCandidatesSyncPlan *plan);
/* The same as compact JSON text (`toJson`). Owned. */
char *spec_candidates_sync_plan_to_json(const SpecCandidatesSyncPlan *plan);
void spec_candidates_sync_plan_free(SpecCandidatesSyncPlan *plan);

/* The id stem of the candidates the sync files for `product`: the product
 * without a leading `tom_` and without other characters than `a`–`z` and
 * digits, then `cand` (`tom_uam` → `uamcand`). Owned. */
char *spec_candidates_sync_id_stem(const char *product);
/* The file synced candidates and their groups are created in,
 * `candidates.<quest>.todo.yaml`. Owned. */
char *spec_candidates_file_of(const char *quest);

/* The options of spec_plan_candidates_sync; every part borrowed. */
typedef struct {
  /* The product's quest; every candidate is created there (`quest`). */
  const char *quest;
  /* The product (`product`). */
  const char *product;
  /* The Blueprint as a candidate's `source` names it, `tomspecs:<blueprint
   * source>#<id>` (`blueprintSource`). */
  const char *blueprint_source;
  /* The product's releases: those with status `released` count for the
   * stages and features they delivered, those `inWork` for their scope,
   * and every one not `withdrawn` for its dependency changes. */
  const SpecRelease *const *releases;
  size_t releases_len;
  /* The snapshot of the quests' todos. */
  const SpecDepTodo *todos;
  size_t todos_len;
} SpecCandidatesSyncOptions;

/* Plans the sync of the product's candidates group with `blueprint` (the
 * release's working copy of the Solution Blueprint, read with `model`)
 * into `*out` (initialised by the callee), Dart's `planCandidatesSync`. */
void spec_plan_candidates_sync(const SpecDocument *blueprint,
                               const SpecModel *model,
                               const SpecCandidatesSyncOptions *options,
                               SpecCandidatesSyncPlan *out);

#endif /* SPEC_CANDIDATES_SYNC_H */
