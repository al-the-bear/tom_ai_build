/* spec_release — a release's document `PRM` (`D14ProductReleaseManagement`)
 * read into one model with the release's working copy of the Solution
 * Blueprint (`tom_specs_model_rules.md` §2.7; `tom_specs_release_cycles.md`
 * §RCY-PRM-CHK), and its checks.
 *
 * SpecRelease::read finds the two in a SpecDocumentSet and answers typed
 * views of the `PRM`'s parts: the release, its change set, its providers,
 * dependency changes, synchronization points, impact set reference and
 * delivery record. Every value is read as written — enum values as their
 * names (`inWork`, `fDefect`), dates as their text — so a view says what the
 * document holds and the checks (releaseChecks) say what is wrong with it.
 * Navigation follows the model's member names, so the views read any model
 * that declares the `PRM`'s classes.
 *
 * releaseChecks runs the checks one release can decide alone: references,
 * categories, blocked features, heading change ids, defect details and
 * delivery. releaseLineFindings runs the one that needs a product's other
 * releases: version, base and the releases in work per line.
 *
 * A port of the Dart reference `release/spec_release.dart` and
 * `release/spec_release_checks.dart` (by way of the Java runtime). Nullable
 * values are std::optional; the JSON forms are the corpus's, key order
 * included. */
#ifndef SPEC_RELEASE_HPP
#define SPEC_RELEASE_HPP

#include <map>
#include <memory>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "spec_document.hpp"
#include "spec_document_set.hpp"

namespace som {

using SpecOptStr = std::optional<std::string>;

/* A release taken in (`REL.takenIn`). */
struct SpecTakenInRelease {
  std::string path, id;
  SpecOptStr version, date;
  std::string toJson() const;
};

/* A release replayed (`REL.replays`). */
struct SpecReplayedRelease {
  std::string path, id;
  SpecOptStr version;
  std::string toJson() const;
};

/* A replay the release owes (`REL.owedReplays`). */
struct SpecOwedReplay {
  std::string path, id;
  SpecOptStr version, date;
  std::string toJson() const;
};

/* The `REL` part: the release itself. `path` is its form's path. */
struct SpecReleasePart {
  std::string path;
  SpecOptStr product, version, kind, line, releasePath, status, base,
      plannedStart, actualStart, plannedRelease, actualRelease, tag, nextReview;
  std::vector<SpecTakenInRelease> takenIn;
  std::vector<SpecReplayedRelease> replays;
  std::vector<SpecOwedReplay> owedReplays;
  std::string toJson() const;
};

/* One run of a category F item's evidence. */
struct SpecEvidenceRun {
  std::string path, id;
  SpecOptStr side, commit, date, result, record;
  std::string toJson() const;
};

/* A place where the same gap was closed. */
struct SpecGapClosure {
  std::string path, id;
  SpecOptStr place, closedBy;
  std::string toJson() const;
};

/* A category F item's defect detail. */
struct SpecDefectDetail {
  std::string path;
  SpecOptStr rootCause, escapeNote;
  std::vector<std::string> clarifications, regressionTests;
  std::vector<SpecEvidenceRun> evidence;
  std::vector<SpecGapClosure> sameGapElsewhere;
  std::string toJson() const;
};

/* An item of the change set (`CHI-ITEM-<n>`). */
struct SpecChangeItem {
  std::string path, id;
  SpecOptStr title, category, todo, source, status, statusReason, replaces;
  std::vector<std::string> features, requirements, stages;
  SpecOptStr intendedEffect, exclusions, userVisibleOutcome;
  std::optional<SpecDefectDetail> defect;
  /* The path of the item's form. */
  std::string formPath() const { return path + "/content"; }
  std::string toJson() const;
};

/* A provider of the release. */
struct SpecProvider {
  std::string path, id;
  SpecOptStr name, kind, quest, repository, forkOrOrganisation, specRoot, flow;
  std::string toJson() const;
};

/* A todo a dependency change filed (`spec.generated`). */
struct SpecGeneratedTodo {
  SpecOptStr todo, flow, flowStatus, status;
  std::string toJson() const;
};

/* One dependency change, an entry of the embedded list `DEPCH`. */
struct SpecDependencyChange {
  std::string path; // the embedded list's content leaf
  std::string id;
  SpecOptStr title, status, due, provider, form, interfacePath;
  std::vector<std::string> neededByChangeItems, neededByFeatures,
      neededByStages;
  /* `spec.neededBy.deferred` (dependency change 1.5): the Blueprint's
   * deferred scope items (`DFSCP-…`) that wait for the change. */
  std::vector<std::string> neededByDeferred;
  SpecOptStr byContract, byImplementation, neededByRelease, state,
      plannedAvailability, providerRelease, providerReleaseStatus;
  std::vector<std::string> changeItems;
  std::vector<SpecGeneratedTodo> generated;
  /* The entry as read. */
  JsonRef entry;

  /* `<path>#<id>`, the entry's address. */
  std::string address() const { return path + "#" + id; }
  /* The product of `spec.neededBy.release` (`<product>@<version>`), or
   * nullopt. */
  SpecOptStr neededByProduct() const;
  /* The version of `spec.neededBy.release`, or nullopt. */
  SpecOptStr neededByVersion() const;
  /* Whether a later release (another version than `version`) needs it. */
  bool neededByOtherRelease(const SpecOptStr& version) const;
  std::string toJson() const;
};

/* A synchronization point with a partner product. */
struct SpecSyncPoint {
  std::string path, id;
  SpecOptStr partnerProduct, partnerRelease, position, state, agreedDate,
      decision;
  std::vector<std::string> sharedSections;
  SpecOptStr sharedSectionsPath;
  std::string toJson() const;
};

/* An entry of the delivery record. */
struct SpecDeliveredItem {
  std::string path, id;
  SpecOptStr changeItem;
  std::optional<bool> delivered, released, acceptancePassed,
      dependenciesInProduction, enabledForUsers, documentationUpdated;
  /* The conditions of a delivered item, by name, in order. */
  std::vector<std::pair<std::string, std::optional<bool>>> conditions() const;
  std::string toJson() const;
};

/* A feature switched off. */
struct SpecSwitchedOffFeature {
  std::string path, id;
  SpecOptStr feature, dependency;
  std::string toJson() const;
};

/* A feature's status. */
struct SpecFeatureStatus {
  std::string path, id;
  SpecOptStr feature, status;
  std::string toJson() const;
};

/* The delivery record. */
struct SpecDeliveryRecord {
  std::string path;
  bool present = false;
  std::vector<std::string> stagesDelivered;
  SpecOptStr changeReport;
  std::vector<SpecDeliveredItem> items;
  std::vector<SpecSwitchedOffFeature> switchedOff;
  std::vector<SpecFeatureStatus> featureStatus;
  std::string formPath() const { return path + "/content"; }
  std::string toJson() const;
};

/* A change item as a heading's change ids or an `origin` name it. */
struct SpecChangeItemRef {
  SpecOptStr version; // set for `<version>:CHI-ITEM-<n>`
  std::string id;

  static std::optional<SpecChangeItemRef> parse(const std::string& text);
  bool qualified() const { return version.has_value(); }
  std::string toString() const { return version ? *version + ":" + id : id; }
};

/* A release read from its set (SpecRelease::read). */
class SpecRelease {
public:
  /* The section id of the release document's root. */
  static constexpr const char* kPrmRootSectionId = "PRM";
  /* The section id of the Solution Blueprint's root. */
  static constexpr const char* kBlueprintRootSectionId = "SBP";

  /* The set the release was read from (a copy the release keeps). */
  std::shared_ptr<const SpecDocumentSet> set;
  /* The name of the `PRM` document in the set. */
  std::string prmName;
  /* The name of the Blueprint document in the set; nullopt when none. */
  SpecOptStr blueprintName;
  SpecReleasePart release;
  std::vector<SpecChangeItem> changeItems;
  std::string changeSetPath;
  std::vector<SpecProvider> providers;
  std::vector<SpecDependencyChange> dependencyChanges;
  std::string dependencyChangesPath;
  /* Why the embedded dependency change list did not read (a
   * SpecEmbeddedException code); nullopt when it read or holds nothing. */
  SpecOptStr dependencyChangesError;
  std::vector<SpecSyncPoint> syncPoints;
  std::string impactSetPath;
  SpecOptStr impactSet;
  SpecDeliveryRecord deliveryRecord;

  /* The `PRM` document. */
  const SpecDocument& prm() const { return *set->get(prmName); }
  /* The Blueprint document, or null. */
  const SpecDocument* blueprint() const;
  /* The change item `id`, or null. */
  const SpecChangeItem* item(const std::string& id) const;
  /* `<product>@<version>`, the release's name in a product's line. */
  std::string label() const;

  /* Reads the release of `set`: its `PRM` document (root section id `PRM`)
   * and its Blueprint (`SBP`). A set without a `PRM` answers nullopt. */
  static std::optional<SpecRelease> read(const SpecDocumentSet& set);

  /* The canonical JSON form the corpus compares. */
  std::string toJson() const;
};

/* A comma-separated value as its items, trimmed, empty ones dropped. */
std::vector<std::string> splitReleaseList(const SpecOptStr& value);

/* ---- the checks ---------------------------------------------------------- */

/* Which check found a finding, in the order findings sort by. */
enum class SpecReleaseFindingCode {
  PrmReference,
  PrmCategory,
  PrmBlockedFeature,
  PrmUnnamedChange,
  PrmUnchangedItem,
  PrmDefectDetail,
  PrmClarificationOrigin,
  PrmDelivery,
  PrmVersion,
  PrmBase,
  PrmLineInWork
};

/* The code's name (`prmReference`, …). */
const char* specReleaseFindingCodeName(SpecReleaseFindingCode code);

/* One finding of the release checks. */
struct SpecReleaseFinding {
  SpecReleaseFindingCode code = SpecReleaseFindingCode::PrmReference;
  std::string document; // the `PRM`'s name
  std::string path;
  std::string message;
  bool info = false; // severity `info`, else `finding`
  SpecOptStr field;
  SpecOptStr concerns;

  /* `finding` or `info`. */
  const char* severity() const { return info ? "info" : "finding"; }
  /* `{code, severity, document, path, field, concerns, message}`. */
  std::string toJson() const;
};

/* The release kinds, in the model's order (`ReleaseKind`). */
const std::vector<std::string>& specReleaseKinds();
/* The change categories A to F, in the model's order (`ChangeCategory`). */
const std::vector<std::string>& specChangeCategories();
/* Which categories each release kind takes (`tom_specs_release_cycles.md`
 * §RCY-MOD-KND): kind → (category, condition) in the model's order; the
 * conditions `yes`, `urgent`, `fixSized` and `notBlocked`. The initial
 * development accepts no category. */
const std::vector<
    std::pair<std::string, std::vector<std::pair<std::string, std::string>>>>&
kReleaseCategoryTable();
/* The condition on which a release of `kind` takes an item of `category`, or
 * nullopt when it does not take it. */
SpecOptStr releaseCategoryCondition(const std::string& kind,
                                    const std::string& category);
/* kReleaseCategoryTable as compact JSON. */
std::string releaseCategoryTableJson();

/* The ids the list entries of `documents` declare, by the section id of their
 * element class (`FPE`, `FRE`, `STAGE`, …): each entry's stored id, else its
 * positional one, in list order (lists sorted by path). */
std::map<std::string, std::vector<std::string>>
releaseRegistryIds(const SpecModel& model,
                   const std::vector<const SpecDocument*>& documents);

/* The checks of the release of `set` (`tom_specs_model_rules.md` §2.7, checks
 * 1 to 5 and 7). A set without a `PRM` answers no finding. `atGate`: the
 * defect details are complete at a gate, so a missing part is a finding;
 * before it, an info entry. Sorted by code, then path, field, concerns and
 * message. */
std::vector<SpecReleaseFinding> releaseChecks(const SpecDocumentSet& set,
                                              bool atGate = false);
/* releaseChecks of a release already read. */
std::vector<SpecReleaseFinding> releaseFindings(const SpecRelease& release,
                                                bool atGate = false);
/* `findings` in the order releaseChecks answers them. */
std::vector<SpecReleaseFinding>
sortReleaseFindings(std::vector<SpecReleaseFinding> findings);

/* Check 6 over a product's releases: every version unique in its product
 * (`prmVersion`), every base a released release of the product (`prmBase`),
 * at most one release that is not an emergency in work per line
 * (`prmLineInWork`). In the order given. */
std::vector<SpecReleaseFinding>
releaseLineFindings(const std::vector<SpecRelease>& releases);

/* The line of a release: its `line`, else `<major>.x` of its version, else
 * "". */
std::string releaseLineOf(const SpecReleasePart& release);

/* Whether the dependency change `d` is available for a release planned for
 * `plannedRelease`. */
bool dependencyChangeAvailable(const SpecDependencyChange& d,
                               const SpecOptStr& plannedRelease);

} // namespace som

#endif // SPEC_RELEASE_HPP
