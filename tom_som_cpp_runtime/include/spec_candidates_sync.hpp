/* spec_candidates_sync — the specification's open scope in the candidates
 * group (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
 * :spec-candidates-sync`): the plan that keeps a product's candidates group
 * level with the Solution Blueprint's deferred features and the features of
 * its stage plan that are not delivered yet.
 *
 * The sync computes; it writes nothing. The plan (SpecCandidatesSyncPlan,
 * format `candidates-sync-plan/1.0`) is applied by the extension through its
 * todo writers (`tomAi_syncSpecTodos`). Like the dependency update it reads
 * no file: the todos are a SpecDepTodo snapshot and the product's `PRM`s are
 * given as SpecReleases, so it runs alike in every runtime.
 *
 * - What becomes a candidate: every deferred feature (`DFSCP`), and every
 *   feature of the stage plan (`FPE` with a target stage) whose target stage
 *   no released `PRM` delivered, that no released `PRM` delivered and that no
 *   release in work has in its scope (its delivery record lists the feature
 *   with another status than `Not in this release`).
 * - A deferred feature that is a feature of the register (its `feature` names
 *   it) is no candidate of its own while the feature is one: the feature's
 *   candidate carries the deferred item's text; delivered or in a release in
 *   work, it follows the feature. Linked to a feature outside the stage plan,
 *   it stays a candidate.
 * - Groups: one group per stage holding its features, one group for all
 *   deferred features, both inside the product's candidates group.
 * - One way for the content: a changed feature updates its candidate's title
 *   and description. From the todo only what planning wrote counts: a
 *   candidate with `change_item`, or inside a group with one, is taken and
 *   never touched.
 * - Removed or delivered: the candidate is cancelled with a note, never
 *   deleted.
 * - Blocked: the dependency changes of the product's releases (the `PRM`s'
 *   `DEPCH` entries, a withdrawn release's left out) that name a feature in
 *   `neededBy.features`, its target stage in `neededBy.stages` or a deferred
 *   item in `neededBy.deferred` block its candidate: the entry's generated
 *   todos (`generated`) that are still open go into `blocked_by`; an entry
 *   that names it but has no generated todo yet is the finding
 *   `unfiledDependency`.
 *
 * A port of the Dart reference `release/spec_candidates_sync.dart`; the JSON
 * forms are the corpus's, key order included. */
#ifndef SPEC_CANDIDATES_SYNC_HPP
#define SPEC_CANDIDATES_SYNC_HPP

#include <optional>
#include <string>
#include <vector>

#include "som_json.hpp"
#include "spec_dep_check.hpp"
#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_release.hpp"

namespace som {

/* ---- constants ----------------------------------------------------------- */

/* The plan's format id. */
inline constexpr const char* kCandidatesSyncPlanFormat = "candidates-sync-plan";
/* The plan's format version. */
inline constexpr const char* kCandidatesSyncPlanVersion = "1.0";
/* The `$id` of the plan's JSON Schema (bundled with `tomspecs`). */
inline constexpr const char* kCandidatesSyncPlanSchemaId =
    "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
    "candidates-sync-plan/1.0/candidates-sync-plan.schema.json";
/* The candidate flow every synced candidate runs, `candidate@<product>`. */
inline constexpr const char* kCandidateFlow = "candidate";
/* The candidate flow's status a synced candidate is written at. */
inline constexpr const char* kCandidateFlowAccepted = "accepted";
/* The category of a synced candidate: a planned or deferred feature. */
inline constexpr const char* kCandidateCategoryFeature = "C";

/* The todo statuses at which a candidate is no longer the sync's to manage
 * (`cancelled`, `completed`). */
const std::vector<std::string>& kCandidateClosedStatuses();

/* ---- the plan ------------------------------------------------------------ */

/* The plan: the groups to make sure of, the candidates to create, update,
 * move and cancel, and what the sync could not resolve. Every list holds JSON
 * objects in the shape of the schema `candidates-sync-plan/1.0`, in the
 * corpus's key order. */
struct SpecCandidatesSyncPlan {
  /* The product's quest, the product, the Blueprint as a `source` names it
   * and the id stem of new todos. */
  std::string quest, product, blueprint, idStem;
  /* The candidates group (`<quest>/<id>`), nullopt while it does not exist. */
  SpecOptStr candidatesGroup;
  /* The released releases whose delivery was read (`<product>@<version>`). */
  std::vector<std::string> releases;
  /* Groups to create, candidates to create, fields to set, candidates to move
   * to another group, todos to cancel, and findings. */
  std::vector<JsonPtr> ensureGroups, create, update, move, cancel, findings;

  /* Whether the plan changes nothing: the candidates group is level. */
  bool isEmpty() const {
    return ensureGroups.empty() && create.empty() && update.empty() &&
           move.empty() && cancel.empty();
  }
  /* The plan file's JSON value (`candidates-sync-plan/1.0`). */
  JsonPtr toJsonValue() const;
  /* The plan file's JSON, compact. */
  std::string toJson() const;
};

/* The inputs of planCandidatesSync beside the Blueprint and its model. */
struct SpecCandidatesSyncOptions {
  /* The product's quest; every candidate is created there. */
  std::string quest;
  /* The product. */
  std::string product;
  /* The Blueprint as a candidate's `source` names it
   * (`tomspecs:<blueprintSource>#<feature id>`). */
  std::string blueprintSource;
  /* The product's releases: those with status `released` count for the
   * stages and features they delivered, those in work for their scope, and
   * every one not withdrawn for its dependency changes. */
  std::vector<SpecRelease> releases;
  /* The snapshot of the quests' todos. */
  std::vector<SpecDepTodo> todos;
};

/* The id stem of the candidates the sync files for `product`: the product
 * without a leading `tom_` and without other characters than letters and
 * digits, then `cand` (`tom_uam` -> `uamcand`). */
std::string candidatesSyncIdStem(const std::string& product);

/* The file synced candidates and their groups are created in:
 * `candidates.<quest>.todo.yaml`. */
std::string candidatesFileOf(const std::string& quest);

/* Plans the sync of the product's candidates group with `blueprint` (the
 * release's working copy of the Solution Blueprint, read with `model`). */
SpecCandidatesSyncPlan
planCandidatesSync(const SpecDocument& blueprint, const SpecModel& model,
                   const SpecCandidatesSyncOptions& options);

} // namespace som

#endif // SPEC_CANDIDATES_SYNC_HPP
