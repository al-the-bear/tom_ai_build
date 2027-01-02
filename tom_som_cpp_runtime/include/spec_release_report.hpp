/* spec_release_report — a release's change report (BP-9,
 * `tom_specs_release_cycles.md` §RCY-MRK-REP): the round reports of the
 * release in order, the base-to-release report, the check that every change
 * from the base is covered by some round report, and the index naming the
 * files.
 *
 * releaseReport is pure: the round reports (as texts, in the order the caller
 * found them), the base's and the release's documents and what part two — the
 * generated artefacts, which need git — covers are given to it. Finding and
 * ordering the reports, reading the base, writing the folder and part two
 * itself are the caller's (`tomspecs :spec-release-report`).
 *
 * A port of the Dart reference `release/spec_release_report.dart`. */
#ifndef SPEC_RELEASE_REPORT_HPP
#define SPEC_RELEASE_REPORT_HPP

#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "spec_diff.hpp"
#include "spec_document.hpp"
#include "spec_json_schema.hpp"
#include "spec_model.hpp"
#include "spec_round_end.hpp"
#include "spec_section_history.hpp"

namespace som {

/* The DocSpecs schema of a release report's index: `change-report/1.1`,
 * which adds the release's index (`Kind: release`) to `change-report/1.0`.
 * The index and the base-to-release report a release report writes declare
 * it alike — `change-report/1.2` (kChangeReportPlanningDocSpec) when the
 * base-to-release report lists planning writes. */
inline constexpr const char* kReleaseReportIndexDocSpec = "change-report/1.1";

/* One change from the base that no round report covers (`escapedChange`). */
struct SpecEscapedChange {
  /* The change, as the base-to-release report lists it. */
  SpecRoundChange change;

  /* The finding's message. */
  std::string message() const;
  /* `{code, document, path, field, kind, what, message}`. */
  std::string toJson() const;
};

/* One part of the generated artefacts (part two) as the caller rendered it:
 * `extracts`, `ir`, `code`, `tests`. */
struct SpecReleaseArtefactPart {
  std::string part;
  /* Whether its folder was given; a part not given is listed as such. */
  bool given = false;
  /* One line on what it holds, or why it was not given. */
  std::string summary;

  /* `{part, given, summary}`. */
  std::string toJson() const;
};

/* What releaseReport answers. */
struct SpecReleaseReport {
  /* The round reports, in order, as (file name, text): the file
   * `rounds/<nn>_<round>.change-report.md`, the text as the round wrote it. */
  std::vector<std::pair<std::string, std::string>> rounds;
  /* The base-to-release report. */
  SpecRoundEnd baseToRelease;
  /* The semantic diff from the base to the release. */
  SpecDiff diff;
  /* The changes from the base that no round report covers. */
  std::vector<SpecEscapedChange> escaped;
  /* Whether the completeness check ran (not in an initial development). */
  bool checked = false;
  /* Part two's coverage, as given. */
  std::vector<SpecReleaseArtefactPart> artefacts;
  /* The index (`index.md`, `Kind: release`). */
  std::string index;
  /* The documents the report does not cover, as given. */
  std::vector<std::string> notCovered;

  /* The canonical JSON form (without the texts). */
  std::string toJson() const;
};

/* The change report of a release: the round reports `rounds` ((name, text),
 * in the order found) each read (SpecChangeReport::read, `reportInvalid`; a
 * report of another kind `notRound`) and named
 * `rounds/<nn>_<round>.change-report.md`; the base-to-release report from
 * `base` (nullopt: an initial development, compared against nothing) to
 * `release`; the completeness check (not in an initial development); the
 * index. Throws a SpecSectionHistoryRefusal for a round report and a
 * SpecRoundEndRefusal for documents that do not form a set. */
SpecReleaseReport
releaseReport(const SpecModel& model,
              const std::vector<std::pair<std::string, std::string>>& rounds,
              const std::optional<std::vector<SpecNamedDocument>>& base,
              const std::vector<SpecNamedDocument>& release,
              const std::string& product, const std::string& version,
              const std::optional<std::string>& kind = std::nullopt,
              const std::optional<std::string>& baseVersion = std::nullopt,
              const std::vector<SpecReleaseArtefactPart>& artefacts = {},
              const SpecSchemaResolver* schemas = nullptr,
              const std::vector<std::string>& notCovered = {});

} // namespace som

#endif // SPEC_RELEASE_REPORT_HPP
