/* spec_dep_update — the dependency update (`tom_specs_release_cycles.md`
 * §RCY-DEP-UPD; `tomspecs :spec-dep-update`): what is to be filed for the
 * release document `PRM`'s dependency changes, the back-sync of the todos
 * already filed, the double check, the planning state written into the
 * entries, and the proposals for a person.
 *
 * The update computes; it writes nothing but the `PRM`'s dependency changes,
 * and those only through spec_dep_update_result_write_to. The todo side is a
 * plan (SpecDepUpdatePlan, format `dependency-update-plan/1.0`) the extension
 * applies through its todo writers, and its record of what it created comes
 * back through spec_apply_dependency_update.
 *
 * Like spec_check_dependencies it reads no file: the todos are a SpecDepTodo
 * snapshot (with its `due`), the interface extracts and the provider
 * releases' statuses are given by the caller, so it runs alike in every
 * runtime.
 *
 * A port of the Dart reference `release/spec_dep_update.dart`: its
 * `planDependencyUpdate` is spec_plan_dependency_update, its
 * `applyDependencyUpdate` spec_apply_dependency_update, its
 * `depUpdateIdStem` spec_dep_update_id_stem, its `specPlanningWrites`
 * spec_planning_writes (which the round end, spec_round_end, uses). */
#ifndef SPEC_DEP_UPDATE_H
#define SPEC_DEP_UPDATE_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_dep_check.h"
#include "spec_document.h"
#include "spec_embedded.h"
#include "spec_json_schema.h"
#include "spec_model.h"
#include "spec_release.h"
#include "spec_version_compare.h"

/* The plan's format id (`kDepUpdatePlanFormat`). */
#define SPEC_DEP_UPDATE_PLAN_FORMAT "dependency-update-plan"
/* The plan's format version (`kDepUpdatePlanVersion`). */
#define SPEC_DEP_UPDATE_PLAN_VERSION "1.0"
/* The `$id` of the plan's JSON Schema (bundled with `tomspecs`). */
#define SPEC_DEP_UPDATE_PLAN_SCHEMA_ID                                         \
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"   \
  "dependency-update-plan/1.0/dependency-update-plan.schema.json"
/* The format id of the extension's record of what it created. */
#define SPEC_DEP_UPDATE_APPLIED_FORMAT "dependency-update-applied"
/* The owner's tracking flow, `tracking@<owner quest>`, on every filed todo. */
#define SPEC_DEP_TRACKING_FLOW "tracking"

/* One event a filed todo raises the dependency update on (`on_event`). */
typedef struct {
  const char *when, *action;
} SpecDepUpdateOnEvent;

/* The events every filed todo raises the dependency update on: `status`,
 * `flow` and `member_added`, each with the action `dependency_update`. */
extern const SpecDepUpdateOnEvent SPEC_DEP_UPDATE_ON_EVENT[];
#define SPEC_DEP_UPDATE_ON_EVENT_COUNT 3

/* The media type of the release document's dependency changes (`DEPCH`). */
#define SPEC_DEP_CHANGES_MEDIA_TYPE                                            \
  "application/vnd.tom.tomspecs.dependency-changes+yaml"

/* The places of a dependency change entry the dependency update writes on
 * its own (planning state, dependency change 1.2), as JSON Pointers into the
 * entry: `/spec/generated`, `/spec/state`, `/spec/plannedAvailability`,
 * `/spec/providerRelease`, `/spec/providerReleaseStatus`. A change confined to
 * them is a planning write, never a change of the specification. */
extern const char *const SPEC_DEP_PLANNING_PLACES[];
#define SPEC_DEP_PLANNING_PLACES_COUNT 5

/* The planning writes among `changes` (spec_diff_embedded_values of a value
 * of the content `def`, may be NULL): by index, ascending, the changes of
 * every entry of the dependency changes (media type
 * SPEC_DEP_CHANGES_MEDIA_TYPE) whose changes are all at or below a
 * SPEC_DEP_PLANNING_PLACES place. An entry added or removed whole, or one
 * with any other change, contributes none; none for any other value. Into
 * `out` (`*out_len`; owned, NULL when none). Dart's `specPlanningWrites`. */
void spec_planning_writes(const SpecEmbeddedContent *def,
                          const SpecEmbeddedChanges *changes, size_t **out,
                          size_t *out_len);

/* The entry states (`spec.state`, dependency change 1.2), in the order the
 * update derives them: to-file, filed, accepted, agreed, in-work, available,
 * refused, withdrawn. */
extern const char *const SPEC_DEP_ENTRY_STATES[];
#define SPEC_DEP_ENTRY_STATES_COUNT 8

/* The entry states at which the interface is agreed (agreed, in-work,
 * available): a feature needing only such entries is takeable. */
extern const char *const SPEC_DEP_AGREED_STATES[];
#define SPEC_DEP_AGREED_STATES_COUNT 3

/* The flow statuses that refuse a filed todo (refused, rejected). */
extern const char *const SPEC_DEP_REFUSED_FLOW_STATUSES[];
#define SPEC_DEP_REFUSED_FLOW_STATUSES_COUNT 2

/* The negotiation's end statuses whose interface is a proposal (agreed,
 * modified). */
extern const char *const SPEC_DEP_NEGOTIATION_OUTCOMES[];
#define SPEC_DEP_NEGOTIATION_OUTCOMES_COUNT 2

/* The tracking flow's status for an entry state (`tracking.flow.yaml`:
 * filed, accepted, in-work, delivered, refused, withdrawn); NULL for
 * `to-file` (nothing is filed to track) and any other value. Static. */
const char *spec_dep_tracking_status_of_state(const char *state);

/* The tracking flow of a group shared by several entries, from the tracking
 * statuses of the entries its members serve: `withdrawn` when every entry
 * is, `refused` when every one left is refused, `delivered` when every one
 * left has ended, `in-work` while one is in work or delivered, `accepted`
 * when one is accepted, else `filed`; NULL for none. Static. */
const char *spec_dep_group_tracking_status(const char *const *statuses,
                                           size_t len);

/* The proposal kinds, in the reference's order. */
typedef enum {
  /* The provider edited the body (`depBodyDrift` theirs, both or unknown):
   * its interface is proposed for our integration specification. */
  SPEC_DEP_PROPOSAL_INTERFACE_CHANGED,
  /* A negotiation ended `agreed` or `modified` with an interface that
   * differs from ours: the agreed interface is proposed as ours. */
  SPEC_DEP_PROPOSAL_NEGOTIATION_OUTCOME,
  /* Our interface section changed since the body was filed (`depBodyDrift`
   * ours): the refreshed body is proposed to the provider. */
  SPEC_DEP_PROPOSAL_BODY_REFRESH,
  /* The provider added a member to a filed group (`depAddedTodo`). */
  SPEC_DEP_PROPOSAL_MEMBER_ADDED,
  /* A filed todo was deleted (`depRefDeleted`): refile it, or mark the
   * entry refused. */
  SPEC_DEP_PROPOSAL_TODO_DELETED
} SpecDepProposalKind;
#define SPEC_DEP_PROPOSAL_KIND_COUNT 5

/* The kind's name (`interfaceChanged`, `negotiationOutcome`, `bodyRefresh`,
 * `memberAdded`, `todoDeleted`); static. */
const char *spec_dep_proposal_kind_name(SpecDepProposalKind kind);

/* The update refused, nothing written: the `PRM`'s dependency changes do not
 * read (`embeddedParse`, `embeddedMissing`) or are no list
 * (`embeddedSchema`), or the applied record does not fit the plan
 * (`appliedInvalid`). Strings owned; free with spec_dep_update_refusal_free.
 * `code` NULL while there is none. */
typedef struct {
  char *code;
  char *message;
} SpecDepUpdateRefusal;

void spec_dep_update_refusal_init(SpecDepUpdateRefusal *r);
void spec_dep_update_refusal_free(SpecDepUpdateRefusal *r);

/* The plan: what the extension applies on the todo side, what the update
 * derived, and what it wrote into the `PRM`. Every list is an owned JSON
 * array of objects in the shape of the schema `dependency-update-plan/1.0`. */
typedef struct {
  /* The release (`<product>@<version>`), the `PRM` as a `source` names it,
   * the owner's quest and the id stem of the todos it files. Owned. */
  char *release, *prm, *owner_quest, *id_stem;
  /* Todos to create, fields to set on existing todos, reference todos to
   * place in other quests, proposals for a person, and messages to other
   * quests' quest masters. */
  SomJson *create, *update, *place, *proposals, *messages;
  /* The takeable features and ready stages, never written (`{features,
   * stages}`). */
  SomJson *derived;
  /* What this run wrote into the `PRM` (`entry`, `field`, `old`, `new`). */
  SomJson *prm_writes;
  /* The double check after the writes. */
  SpecDepCheckResult check;
} SpecDepUpdatePlan;

/* The plan file's JSON (`dependency-update-plan/1.0`): `format`,
 * `formatVersion`, `release`, `prm`, `ownerQuest`, `idStem`, `create`,
 * `update`, `place`, `proposals`, `messages`, `derived`, `prmWrites`,
 * `check`. Owned value / compact text. */
SomJson *spec_dep_update_plan_to_json_value(const SpecDepUpdatePlan *plan);
char *spec_dep_update_plan_to_json(const SpecDepUpdatePlan *plan);

/* What spec_plan_dependency_update and spec_apply_dependency_update answer:
 * the plan and the dependency changes as they are to be written. */
typedef struct {
  SpecDepUpdatePlan plan;
  /* The `DEPCH` value to write: every entry, the planning state brought in
   * (an owned JSON array). */
  SomJson *entries;
  /* The path of the dependency changes' embedded member. Owned. */
  char *path;
} SpecDepUpdateResult;

void spec_dep_update_result_free(SpecDepUpdateResult *r);
/* Whether the run changes the `PRM` (`changesPrm`). */
int spec_dep_update_result_changes_prm(const SpecDepUpdateResult *r);
/* Writes the entries into `prm` (the release's `PRM`) with spec_set_embedded
 * (`setEmbedded`): canonical YAML, no change marks. Nothing is written when
 * nothing changed. 1 when written or nothing to write; 0 with `*err` (may be
 * NULL) set when spec_set_embedded refuses. `schemas` may be NULL. */
int spec_dep_update_result_write_to(const SpecDepUpdateResult *r,
                                    SpecDocument *prm, const SpecModel *model,
                                    SpecSchemaResolver *schemas,
                                    SpecEmbeddedError *err);

/* A string map of the options: `key` → `value`, both borrowed. */
typedef struct {
  const char *key, *value;
} SpecDepUpdatePair;

/* The options of the update; every part borrowed. */
typedef struct {
  /* The owning product's quest (`ownerQuest`): every todo is created
   * there. */
  const char *owner_quest;
  /* The `PRM` as a `source` names it (`prmSource`,
   * `<product-folder>/releases/<version>/<file>`); its last segment is the
   * check's `prm_file`. */
  const char *prm_source;
  /* The current interface extract of each entry (`interfaceBodies`,
   * `DEP-<n>` → fragment text, SPEC_DEP_FRAGMENT_MEDIA_TYPE): the body of
   * what is filed and the `ours` side of a proposal. */
  const SpecDepUpdatePair *interface_bodies;
  size_t interface_bodies_len;
  /* The status (`ReleaseStatus`) of a TomSpecs provider's release in its
   * `PRM`, by `<product>@<version>` (`providerReleases`). */
  const SpecDepUpdatePair *provider_releases;
  size_t provider_releases_len;
  /* The date of our phases (`phase4` → `YYYY-MM-DD`, `phaseDates`) a filed
   * todo's `due` is taken from (`byContract`, `byImplementation`, a phase
   * such as `beforePhase4`, or `beforeRelease`); a phase without a date
   * files no `due`. */
  const SpecDepUpdatePair *phase_dates;
  size_t phase_dates_len;
  /* The check's options as spec_check_dependencies takes them; its
   * `prm_file` is ignored (taken from `prm_source`). */
  SpecDepCheckOptions check;
} SpecDepUpdateOptions;

/* The id stem of the todos the update files for `release`: the product
 * without a leading `tom_` and without characters other than a-z and 0-9,
 * `dep`, and the version's digits (`tom_uam@1.1.0` → `uamdep110`). Owned.
 * Dart's `depUpdateIdStem`. */
char *spec_dep_update_id_stem(const SpecRelease *release);

/* Plans the dependency update of `release` against `todos` (`todos_len` of
 * them) (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD) into
 * `*out` (initialised by the callee; free with spec_dep_update_result_free).
 * Returns 1; 0 with `*refusal` (initialised by the callee) when the
 * dependency changes do not read. Dart's `planDependencyUpdate`. */
int spec_plan_dependency_update(const SpecRelease *release,
                                const SpecDepTodo *todos, size_t todos_len,
                                const SpecDepUpdateOptions *options,
                                SpecDepUpdateResult *out,
                                SpecDepUpdateRefusal *refusal);

/* Writes the extension's record of what it created (`applied`, format
 * `dependency-update-applied`: `created`, each `{key, entry, todo, flow?,
 * flowStatus?, status?}`) into the entries' `generated`, then back-syncs and
 * re-checks as spec_plan_dependency_update does; the plan's `create` and
 * `place` are then empty for what was applied. Refused (0): `appliedInvalid`
 * for a record of another format, a created todo without its entry or todo,
 * or one naming an entry the `PRM` lacks, and what
 * spec_plan_dependency_update refuses. Dart's `applyDependencyUpdate`. */
int spec_apply_dependency_update(const SpecRelease *release,
                                 const SomJson *applied,
                                 const SpecDepTodo *todos, size_t todos_len,
                                 const SpecDepUpdateOptions *options,
                                 SpecDepUpdateResult *out,
                                 SpecDepUpdateRefusal *refusal);

#endif /* SPEC_DEP_UPDATE_H */
