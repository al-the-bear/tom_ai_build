/* spec_round_end — the end of a review round of a release
 * (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format,
 * `tom_specs_change_report.md`): the round change report, then every release
 * change mark removed.
 *
 * roundEnd is pure: it takes the release document `PRM`, the release's
 * documents as they were at the round start and as they are now (each a list
 * of file name and document; the files of one root are fragments), and
 * answers the round's changes with their change items and attribution, the
 * changed sections as they stood and stand, the report (a DocSpecs Markdown
 * document `change-report/1.0` with its embedded YAML section) and the
 * documents with their release change marks removed. Reading the documents at
 * the round start (`git show`), validating the report and writing the files
 * are the caller's (`tomspecs :spec-round-end`). baseToReleaseReport compares
 * a release with its base release the same way.
 *
 * Also here: specPlanningWrites, the dependency update's planning writes
 * among the changes of an embedded value (the Dart
 * `release/spec_dep_update.dart` keeps it).
 *
 * A port of the Dart reference `release/spec_round_end.dart`. */
#ifndef SPEC_ROUND_END_HPP
#define SPEC_ROUND_END_HPP

#include <map>
#include <optional>
#include <set>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"
#include "spec_document.hpp"
#include "spec_embedded.hpp"
#include "spec_json_schema.hpp"
#include "spec_model.hpp"
#include "spec_release.hpp"
#include "spec_version_compare.hpp"

namespace som {

/* The DocSpecs schema of a change report (`<!-- docspec: … -->`). */
inline constexpr const char* kChangeReportDocSpec = "change-report/1.0";

/* The DocSpecs schema of a change report that lists the dependency update's
 * planning writes (its section `PLANNING`): `change-report/1.2`, which adds
 * that section to 1.1. A report without planning writes declares
 * kChangeReportDocSpec. */
inline constexpr const char* kChangeReportPlanningDocSpec = "change-report/1.2";

/* The `$id` of the JSON Schema of a change report's embedded section
 * (`schemas/change-report/1.1/change-report.schema.json` in `tom_binaries`):
 * 1.1 adds the planning writes to 1.0, and every value written by 1.0 is
 * valid under it. */
inline constexpr const char* kChangeReportSchemaId =
    "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"
    "change-report/1.1/change-report.schema.json";

/* The media type of a change report's embedded section. */
inline constexpr const char* kChangeReportMediaType =
    "application/vnd.tom.tomspecs.change-report+yaml";

/* ---- the dependency update's planning writes ---------------------------- */

/* The media type of the release document's dependency changes (`DEPCH`). */
inline constexpr const char* kDepChangesMediaType =
    "application/vnd.tom.tomspecs.dependency-changes+yaml";

/* The places of a dependency change entry the dependency update writes on its
 * own (planning state, dependency change 1.2), as JSON Pointers into the
 * entry. */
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

/* ---- refusals ----------------------------------------------------------- */

/* Why a round is not ended. */
enum class SpecRoundEndRefusalCode {
  /* The release document holds no release (`PRM`). */
  PrmInvalid,
  /* The release is not in work. */
  NotInWork,
  /* The documents at the round start do not form a document set. */
  FromDocuments,
  /* The documents as they are now do not form a document set. */
  ToDocuments
};

/* `prmInvalid`, `notInWork`, `fromDocuments`, `toDocuments`. */
const char* specRoundEndRefusalCodeName(SpecRoundEndRefusalCode code);

/* A round roundEnd does not end; nothing is answered. */
class SpecRoundEndRefusal : public std::runtime_error {
public:
  SpecRoundEndRefusal(SpecRoundEndRefusalCode code, const std::string& message,
                      std::optional<std::string> concerns = std::nullopt,
                      std::optional<std::string> setJson = std::nullopt)
      : std::runtime_error(message), code(code), concerns(std::move(concerns)),
        setJson(std::move(setJson)) {}

  SpecRoundEndRefusalCode code;
  /* What it concerns, when one thing (a release's label). */
  std::optional<std::string> concerns;
  /* The refusal of a document set (its JSON), for FromDocuments and
   * ToDocuments. */
  std::optional<std::string> setJson;

  /* `{code, concerns, set, message}`. */
  std::string toJson() const;
};

/* The release a round of `prm` ends in: read and in work. Throws a
 * SpecRoundEndRefusal (`prmInvalid`, `notInWork`, in that order). The
 * initial development ends its rounds too. */
SpecRelease specRoundEndRelease(const SpecModel& model,
                                const SpecDocument& prm);

/* ---- the result --------------------------------------------------------- */

/* One change of the round: a SpecVersionChange of a document with its
 * attribution. */
struct SpecRoundChange {
  /* The document (its set name). */
  std::string document;
  /* The change. */
  SpecVersionChange change;
  /* The section-id chain of the change's section (`SBP > REQS > FRE-REQU-1`).
   */
  std::string chain;
  /* The change items it serves. */
  std::vector<std::string> changeItems;
  /* Whether it was made without a mark. */
  bool unattributed = false;
  /* The section-id address of the embedded member (`DEPCH`); nullopt for any
   * other value. */
  std::optional<std::string> embeddedSection;
  /* The dependency update's planning writes among the embedded changes, by
   * index. */
  std::set<int> planning;

  /* The entry of the report's embedded section (`$defs/change`). */
  JsonPtr toReportEntry() const;
  /* toReportEntry as JSON text. */
  std::string toJson() const;
};

/* A section the round changed, as it stood and as it stands. */
struct SpecRoundSection {
  /* Its number in the report (`CS-<n>`), from 1. */
  int number = 0;
  std::string document;
  /* The section's path (the earlier one for a removed item). */
  std::string path;
  /* Its section-id chain. */
  std::string chain;
  /* Its own part of the rendition at the round start; nullopt when it did
   * not exist then. */
  std::optional<std::string> start;
  /* The same, as it stands now; nullopt when it was removed. */
  std::optional<std::string> now;
  /* The changes of the section, by their index in SpecRoundEnd::changes. */
  std::vector<int> changes;

  /* `{number, document, path, chain, start, now, changes}`. */
  std::string toJson() const;
};

/* A value whose release change marks roundEnd removed. */
struct SpecRemovedMarks {
  std::string path;
  /* A form field's name, `@headline` for a headline, nullopt for content. */
  std::optional<std::string> field;

  /* `{path, field}`. */
  std::string toJson() const;
};

/* One planning write of the dependency update: one planning place of a
 * dependency change entry, listed apart from the specification's changes. */
struct SpecPlanningWrite {
  std::string document;
  /* The path of the embedded member. */
  std::string path;
  /* The member's section id (`DEPCH`), or nullopt. */
  std::optional<std::string> section;
  /* The embedded change. */
  SpecEmbeddedChange change;

  /* The entry's address (`DEPCH#DEP-2`), or nullopt. */
  std::optional<std::string> address() const;
  /* The entry of the report's `planningWrites`. */
  JsonPtr toJsonValue() const;
  std::string toJson() const;
};

/* What roundEnd answers. */
struct SpecRoundEnd {
  /* The release part the report names: `product`, `version`, `kind`. */
  std::vector<std::pair<std::string, std::optional<std::string>>> release;
  /* The round's name (`round-2`). */
  std::string round;
  /* The review's step, or nullopt. */
  std::optional<std::string> step;
  std::string fromCommit;
  std::string toCommit;
  /* The documents compared, by name. */
  std::vector<std::string> documents;
  /* Every change. */
  std::vector<SpecRoundChange> changes;
  /* The changed sections, in the order of their first change. */
  std::vector<SpecRoundSection> sections;
  /* The dependency update's planning writes, listed apart from changes. */
  std::vector<SpecPlanningWrite> planningWrites;
  /* The report's embedded value (`change-report.schema.json`). */
  JsonRef data;
  /* The report: a DocSpecs Markdown document, ending with a line break. */
  std::string report;
  /* The files whose release change marks were removed, with their documents
   * (in the order of the `to` files). */
  std::vector<std::pair<std::string, SpecDocument>> cleaned;
  /* Per file of cleaned, the values whose marks were removed. */
  std::vector<std::pair<std::string, std::vector<SpecRemovedMarks>>> removed;

  /* How many changes were made without a mark. */
  int unattributedCount() const;

  /* The canonical JSON form (without the report's text and the documents). */
  std::string toJson() const;
};

/* Ends the round `round` of the release `prm` (§RCY-MRK-RND): the release is
 * checked (specRoundEndRelease); `from` and `to` are assembled per root
 * (refused `fromDocuments` / `toDocuments`) and each document compared with
 * its earlier version; each change gets its change items and attribution;
 * the report is written; unless `reportOnly`, every release change mark of
 * `to`'s files is accepted (specReleaseView). `schemas` null: the bundled
 * copies. Throws a SpecRoundEndRefusal. */
SpecRoundEnd
roundEnd(const SpecModel& model, const SpecDocument& prm,
         const std::vector<std::pair<std::string, SpecDocument>>& from,
         const std::vector<std::pair<std::string, SpecDocument>>& to,
         const std::string& round, const std::optional<std::string>& step,
         const std::string& fromCommit, const std::string& toCommit,
         bool reportOnly = false, const SpecSchemaResolver* schemas = nullptr);

/* The base-to-release report of a release (§RCY-MRK-REP; `kind:
 * base-to-release`): the release's documents `release` compared with its base
 * release's `base` (an initial development compares against an empty base),
 * each change attributed by its section's heading change ids. Throws a
 * SpecRoundEndRefusal (`fromDocuments` for the base, `toDocuments` for the
 * release). */
SpecRoundEnd baseToReleaseReport(
    const SpecModel& model,
    const std::vector<std::pair<std::string, SpecDocument>>& base,
    const std::vector<std::pair<std::string, SpecDocument>>& release,
    const std::string& product, const std::string& version,
    const std::optional<std::string>& kind = std::nullopt,
    const std::optional<std::string>& baseVersion = std::nullopt,
    const SpecSchemaResolver* schemas = nullptr);

/* The section-id chain of the section `section` of `document` as a round
 * report names a changed section; nullopt when no root of `model` has the
 * section's first segment. */
std::optional<std::string> specSectionChain(const SpecModel& model,
                                            const SpecDocument& document,
                                            const std::string& section);

} // namespace som

#endif // SPEC_ROUND_END_HPP
