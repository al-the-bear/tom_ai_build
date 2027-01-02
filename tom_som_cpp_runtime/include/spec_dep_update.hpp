/* spec_dep_update — the dependency update (`tom_specs_release_cycles.md`
 * §RCY-DEP-UPD; `tomspecs :spec-dep-update`): what is to be filed for the
 * release document `PRM`'s dependency changes, the back-sync of the todos
 * already filed, the double check, the planning state written into the
 * entries, and the proposals for a person.
 *
 * The update computes; it writes nothing but the `PRM`'s dependency changes,
 * and those only through SpecDepUpdateResult::writeTo. The todo side is a plan
 * (format `dependency-update-plan/1.0`) the extension applies, and its record
 * of what it created comes back through applyDependencyUpdate.
 *
 * Also here: specPlanningWrites, the planning writes among the changes of an
 * embedded value, which the round end (spec_round_end) lists apart from the
 * release's changes.
 *
 * A port of the Dart reference `release/spec_dep_update.dart`; the JSON forms
 * are the corpus's, key order included. */
#ifndef SPEC_DEP_UPDATE_HPP
#define SPEC_DEP_UPDATE_HPP

#include <map>
#include <optional>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

#include "som_json.hpp"
#include "spec_dep_check.hpp"
#include "spec_document.hpp"
#include "spec_embedded.hpp"
#include "spec_model.hpp"
#include "spec_release.hpp"
#include "spec_version_compare.hpp"

namespace som {

/* ---- the planning writes ------------------------------------------------- */

/* The media type of the release document's dependency changes (`DEPCH`). */
inline constexpr const char* kDepChangesMediaType =
    "application/vnd.tom.tomspecs.dependency-changes+yaml";

/* The places of a dependency change entry the dependency update writes on its
 * own (planning state, dependency change 1.2), as JSON Pointers into the
 * entry. A change confined to them is a planning write, never a change of the
 * specification (specPlanningWrites). */
const std::vector<std::string>& depPlanningPlaces();

/* The planning writes among `changes`, the changes of an embedded value of
 * the content `def` (diffEmbeddedValues): by index, the changes of every
 * entry of the dependency changes (media type kDepChangesMediaType) whose
 * changes are all at or below a depPlanningPlaces place. An entry added or
 * removed whole, or one with any other change, contributes none. Empty for
 * any other value. */
std::set<int>
specPlanningWrites(const std::optional<SpecEmbeddedContent>& def,
                   const std::vector<SpecEmbeddedChange>& changes);

/* ---- constants ----------------------------------------------------------- */

/* The plan's format id. */
inline constexpr const char* kDepUpdatePlanFormat = "dependency-update-plan";
/* The plan's format version. */
inline constexpr const char* kDepUpdatePlanVersion = "1.0";
/* The `$id` of the plan's JSON Schema (bundled with `tomspecs`). */
inline constexpr const char* kDepUpdatePlanSchemaId =
    "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
    "dependency-update-plan/1.0/dependency-update-plan.schema.json";
/* The format id of the extension's record of what it created. */
inline constexpr const char* kDepUpdateAppliedFormat =
    "dependency-update-applied";
/* The owner's tracking flow, `tracking@<owner quest>`, on every filed todo. */
inline constexpr const char* kDepTrackingFlow = "tracking";

/* The events every filed todo raises the dependency update on, as the plan
 * writes them (`[{when, action}]`). */
const std::vector<std::pair<std::string, std::string>>& kDepUpdateOnEvent();

/* The entry states (`spec.state`, dependency change 1.2). */
const std::vector<std::string>& kDepEntryStates();
/* The entry states at which the interface is agreed. */
const std::vector<std::string>& kDepAgreedStates();
/* The tracking flow's status for an entry state (`tracking.flow.yaml`:
 * filed, accepted, in-work, delivered, refused, withdrawn). `to-file` has
 * none. */
const std::map<std::string, std::string>& kDepTrackingStatusOfState();
/* The flow statuses that refuse a filed todo. */
const std::vector<std::string>& kDepRefusedFlowStatuses();
/* The negotiation's end statuses whose interface is a proposal. */
const std::vector<std::string>& kDepNegotiationOutcomes();

/* The tracking flow of a group shared by several entries, from the tracking
 * statuses of the entries its members serve; nullopt for none. */
SpecOptStr depGroupTrackingStatus(const std::vector<std::string>& statuses);

/* ---- proposals and refusals --------------------------------------------- */

/* The proposal kinds: a change for a person, never applied by the update. */
enum class SpecDepProposalKind {
  /* The provider changed the interface extract. */
  InterfaceChanged,
  /* A negotiation ended with an interface of its own. */
  NegotiationOutcome,
  /* Our interface section changed since the extract was filed. */
  BodyRefresh,
  /* A member was added to a generated group. */
  MemberAdded,
  /* A generated todo was deleted. */
  TodoDeleted
};

/* `interfaceChanged`, `negotiationOutcome`, `bodyRefresh`, `memberAdded`,
 * `todoDeleted`. */
const char* specDepProposalKindName(SpecDepProposalKind kind);
/* Every kind, in declaration order. */
const std::vector<SpecDepProposalKind>& specDepProposalKinds();

/* The update refused, nothing written: `embeddedParse` (the dependency changes
 * do not read as YAML), `embeddedSchema` (they read, but as no list of
 * entries), `appliedInvalid` (the applied record is malformed). */
class SpecDepUpdateRefusal : public std::runtime_error {
public:
  SpecDepUpdateRefusal(std::string code, const std::string& message)
      : std::runtime_error(message), code(std::move(code)) {}
  std::string code;
};

/* ---- the plan and the result --------------------------------------------- */

/* The plan (`dependency-update-plan/1.0`). Its lists hold JSON objects in the
 * corpus's key order. */
struct SpecDepUpdatePlan {
  std::string release, prm, ownerQuest, idStem;
  std::vector<JsonPtr> create, update, place, proposals, messages;
  /* `{features, stages}`. */
  JsonPtr derived;
  std::vector<JsonPtr> prmWrites;
  SpecDepCheckResult check;

  /* The plan file's JSON value. */
  JsonPtr toJsonValue() const;
  /* The plan file's JSON, compact. */
  std::string toJson() const;
};

/* The plan and the dependency changes as they are to be written. */
struct SpecDepUpdateResult {
  SpecDepUpdatePlan plan;
  /* The entries to write (a JSON array). */
  JsonPtr entries;
  /* The path of the dependency changes. */
  std::string path;

  /* Whether the run changes the `PRM`. */
  bool changesPrm() const { return !plan.prmWrites.empty(); }
  /* Writes the entries into `prm` with setEmbedded (no change marks);
   * nothing when unchanged. */
  void writeTo(SpecDocument& prm, const SpecModel& model,
               const SpecSchemaResolver* schemas = nullptr) const;
};

/* The id stem of the todos filed for `release` (`tom_uam@1.1.0` →
 * `uamdep110`). */
std::string depUpdateIdStem(const SpecRelease& release);

/* The options of planDependencyUpdate. */
struct SpecDepUpdateOptions {
  /* The todo snapshot (pointers resolved). */
  std::vector<SpecDepTodo> todos;
  /* The quest that owns the release. */
  std::string ownerQuest;
  /* The `PRM`'s path, as the todos' `source` names it. */
  std::string prmSource;
  /* The interface extract of each entry, by entry id. */
  std::map<std::string, std::string> interfaceBodies;
  /* The status of each provider release read (`<product>@<version>`). */
  std::map<std::string, std::string> providerReleases;
  /* This release's phase plan, `phase<n>` → date. */
  std::map<std::string, std::string> phaseDates;
  /* As SpecDepCheckOptions. */
  std::vector<std::string> unreadable;
  std::vector<SpecRelease> otherReleases;
  std::set<std::string> excusedEntries;
  SpecOptStr gate;
  std::map<std::string, SpecDocument> integrationAt;
};

/* Plans the dependency update of `release`: the back-sync of every entry's
 * filed todos, the todos to file for the entries with none, the double check
 * after the writes, the proposals and the derived readiness. Throws
 * SpecDepUpdateRefusal. */
SpecDepUpdateResult planDependencyUpdate(const SpecRelease& release,
                                         const SpecDepUpdateOptions& options);

/* Writes the extension's applied record (`dependency-update-applied`,
 * `created: [{entry, todo, flow?, flowStatus?, status?}]`) into the entries'
 * `generated`, then plans. Throws SpecDepUpdateRefusal. */
SpecDepUpdateResult applyDependencyUpdate(const SpecRelease& release,
                                          const JsonRef& applied,
                                          const SpecDepUpdateOptions& options);

} // namespace som

#endif // SPEC_DEP_UPDATE_HPP
