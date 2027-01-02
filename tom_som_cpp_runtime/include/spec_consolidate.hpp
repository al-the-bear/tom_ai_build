/* spec_consolidate — the consolidation of a major
 * (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): what its released
 * releases delivered, read from their release documents' delivery records
 * (`DLR`), the one place delivery is recorded.
 *
 * consolidate is pure: it takes the releases as read (SpecRelease, each with
 * its release's Blueprint copy) and answers a SpecConsolidation. Finding the
 * folders and writing the report are the caller's (`tomspecs
 * :spec-consolidate`). The registries of the newest Blueprint are read with
 * releaseRegistryIds (spec_release.hpp).
 *
 * A port of the Dart reference `release/spec_consolidate.dart`. */
#ifndef SPEC_CONSOLIDATE_HPP
#define SPEC_CONSOLIDATE_HPP

#include <optional>
#include <string>
#include <vector>

#include "spec_release.hpp"

namespace som {

/* Why a consolidation reports a release or an item, in the order findings
 * sort by. */
enum class SpecConsolidationFindingCode {
  /* A delivery record names an item delivered while its release is not
   * `released`. */
  DeliveredWithoutRelease,
  /* One feature or change item delivered by two releases of one line, a
   * replay excepted. */
  DeliveredTwice,
  /* A release given whose `PRM` is not `released`: reported, its content
   * left out. */
  NotReleased,
  /* A release whose base is neither among the releases given nor the
   * major's first release. */
  BaseMissing
};

/* The code's name (`deliveredWithoutRelease`, …). */
const char* specConsolidationFindingCodeName(SpecConsolidationFindingCode code);

/* One finding of a consolidation. */
struct SpecConsolidationFinding {
  SpecConsolidationFindingCode code =
      SpecConsolidationFindingCode::DeliveredWithoutRelease;
  /* The release it concerns (`<product>@<version>`) and its release
   * document's name. */
  std::string release, document;
  /* What it concerns: an item, a feature, a version. */
  SpecOptStr concerns;
  /* In words. */
  std::string message;
  /* `{code, release, document, concerns, message}`. */
  std::string toJson() const;
};

/* What delivered one feature, requirement or stage. */
struct SpecConsolidatedEntry {
  std::string id;
  /* The version of the release that delivered it first, or nullopt. */
  SpecOptStr deliveredBy;
  /* Every release that delivered it, in version order. */
  std::vector<std::string> deliveredIn;
  /* The releases that switched it off (features only), in version order. */
  std::vector<std::string> switchedOffIn;
  /* Whether the major plans it. */
  bool planned = true;
  /* `{id, deliveredBy, deliveredIn, switchedOffIn, planned}`. */
  std::string toJson() const;
};

/* One change item of the major: `<version>:CHI-ITEM-<n>`, at its original
 * release. */
struct SpecConsolidatedItem {
  std::string item;
  /* The version of the release whose change set holds it. */
  std::string release;
  /* Its title and status as that change set holds them. */
  SpecOptStr title, status;
  /* The item it replays, for a replay. */
  SpecOptStr replaces;
  /* Whether a delivery record says it was delivered. */
  bool delivered = false;
  /* The releases that delivered it, in version order. */
  std::vector<std::string> deliveredIn;
  /* The lines (`<major>.<minor>`) it was delivered on. */
  std::vector<std::string> lines;
  /* The items replaying it, in version order. */
  std::vector<std::string> replayedBy;
  /* `{item, release, title, status, replaces, delivered, deliveredIn, lines,
   * replayedBy}`. */
  std::string toJson() const;
};

/* An item `taken` or later whose delivery record does not say delivered. */
struct SpecNotDeliveredItem {
  std::string item;
  SpecOptStr title, status;
  /* Whether the record has an entry for it. */
  bool recorded = false;
  std::string toJson() const;
};

/* A feature switched off and delivered by no release. */
struct SpecNotDeliveredFeature {
  std::string feature;
  SpecOptStr release, dependency;
  std::string toJson() const;
};

/* What a major planned and did not deliver. */
struct SpecNotDelivered {
  std::vector<SpecNotDeliveredItem> items;
  std::vector<SpecNotDeliveredFeature> switchedOff;
  std::vector<std::string> stages;
  /* `{items, switchedOff, stages}`. */
  std::string toJson() const;
};

/* A dependency change open in the newest released `PRM`. */
struct SpecOpenDependencyChange {
  SpecOptStr release;
  std::string id;
  SpecOptStr title, status, provider;
  std::string toJson() const;
};

/* What consolidate answers. */
struct SpecConsolidation {
  SpecOptStr product;
  /* The major, from the released releases' versions; nullopt when none was
   * released. */
  std::optional<long long> major;
  /* The released releases consolidated, in version order, and the ones left
   * out (not released), by their document's name. */
  std::vector<std::string> releases, leftOut;
  std::vector<SpecConsolidatedEntry> features, requirements, stages;
  std::vector<SpecConsolidatedItem> items;
  SpecNotDelivered notDelivered;
  std::vector<SpecOpenDependencyChange> openDependencyChanges;
  std::vector<SpecConsolidationFinding> findings;
  /* The canonical JSON form. */
  std::string toJson() const;
};

/* The change item statuses from `taken` on. */
const std::vector<std::string>& kTakenItemStatuses();

/* The line of `version`: `<major>.<minor>`, or nullopt. */
SpecOptStr releaseMinorLine(const SpecOptStr& version);

/* What the released releases among `releases` — the releases of one major,
 * each read with its release's Blueprint copy — delivered
 * (`tom_specs_release_cycles.md` §RCY-PRM-DLV): per feature, requirement and
 * stage the releases that delivered it; per change item, at its original
 * release, the releases and lines it was delivered on (a replay adds its own
 * release, a taken-in item counts once at its original release); what was
 * planned and not delivered; the dependency changes open in the newest
 * released `PRM`; and the findings. */
SpecConsolidation consolidate(const std::vector<SpecRelease>& releases);

} // namespace som

#endif // SPEC_CONSOLIDATE_HPP
