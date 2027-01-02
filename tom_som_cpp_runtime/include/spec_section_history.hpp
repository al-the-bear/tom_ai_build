/* spec_section_history — one section's history through a release, read from
 * the release's round change reports (`tom_specs_release_cycles.md`
 * §RCY-MRK-RND; the report format, `tom_specs_change_report.md`).
 *
 * SpecChangeReport::read reads a round report: its embedded section (checked
 * against `change-report/1.1`) and its changed sections as they stood and
 * stand. sectionHistory takes the reports of one release, in round order,
 * follows one section through them — by its path, and once known by its
 * section-id chain, which a move keeps and whose renames the reports record —
 * and writes the history document: the section as it stood at the release's
 * base with every change of the release marked, then the section round by
 * round. Finding the reports, ordering them by their end commits and writing
 * the file are the caller's (`tomspecs :spec-section-history`).
 *
 * A port of the Dart reference `release/spec_section_history.dart`. */
#ifndef SPEC_SECTION_HISTORY_HPP
#define SPEC_SECTION_HISTORY_HPP

#include <optional>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"
#include "spec_json_schema.hpp"

namespace som {

/* Why reports are not read, or no history is written from them. */
enum class SpecSectionHistoryRefusalCode {
  /* A report does not read: no `CHANGES` section, YAML that does not parse,
   * or a value that fails `change-report.schema.json`. */
  ReportInvalid,
  /* A report given is not a round report (`kind: base-to-release`). */
  NotRound,
  /* The reports are of more than one release. */
  MixedReleases
};

/* `reportInvalid`, `notRound`, `mixedReleases`. */
const char*
specSectionHistoryRefusalCodeName(SpecSectionHistoryRefusalCode code);

/* Reports SpecChangeReport::read or sectionHistory does not take. */
class SpecSectionHistoryRefusal : public std::runtime_error {
public:
  SpecSectionHistoryRefusal(SpecSectionHistoryRefusalCode code,
                            const std::string& message,
                            std::optional<std::string> concerns = std::nullopt)
      : std::runtime_error(message), code(code), concerns(std::move(concerns)) {
  }

  SpecSectionHistoryRefusalCode code;
  /* The report it concerns (its name), when one. */
  std::optional<std::string> concerns;

  /* `{code, concerns, message}`. */
  std::string toJson() const;
};

/* One changed section of a change report (`CS-<n>`). */
struct SpecChangeReportSection {
  int number = 0;
  std::string document;
  /* The section's path (the earlier one for a removed item). */
  std::string path;
  /* Its section-id chain. */
  std::string chain;
  /* Its part of the rendition at the round start; nullopt when it did not
   * exist then. */
  std::optional<std::string> start;
  /* The same as it stood at the round's end; nullopt when it was removed. */
  std::optional<std::string> now;

  /* `{number, document, path, chain, start, now}`. */
  std::string toJson() const;
};

/* A change report as SpecChangeReport::read reads it. */
class SpecChangeReport {
public:
  SpecChangeReport(std::string name, JsonRef data,
                   std::vector<SpecChangeReportSection> sections)
      : name(std::move(name)), data(std::move(data)),
        sections(std::move(sections)) {}

  /* What the report is called (its file). */
  std::string name;
  /* The embedded section's value (`change-report.schema.json`). */
  JsonRef data;
  /* The changed sections, in the report's order. */
  std::vector<SpecChangeReportSection> sections;

  /* `round` or `base-to-release`. */
  std::string kind() const;
  std::string product() const;
  std::string version() const;
  /* The round (`round-2`); nullopt for a report that is no round report. */
  std::optional<std::string> round() const;
  std::optional<std::string> step() const;
  std::optional<std::string> fromCommit() const;
  std::optional<std::string> toCommit() const;
  /* Every change entry (`$defs/change`), in the report's order. */
  std::vector<JsonRef> changes() const;
  /* The dependency update's planning writes, in the report's order. */
  std::vector<JsonRef> planningWrites() const;

  /* Reads the change report `markdown` (`change-report/1.0` or `1.2`), called
   * `name`. Its embedded section is checked against
   * `change-report.schema.json`, found by `schemas` (null: the bundled
   * copies). Throws a SpecSectionHistoryRefusal (`reportInvalid`). */
  static SpecChangeReport read(const std::string& markdown,
                               const std::string& name,
                               const SpecSchemaResolver* schemas = nullptr);
};

/* One round of a section's history. */
struct SpecSectionRound {
  SpecChangeReport report;
  SpecChangeReportSection section;
  /* The report's changes of the section, in the report's order. */
  std::vector<JsonRef> changes;

  /* The change items of its changes, in order, each once. */
  std::vector<std::string> changeItems() const;
  /* How many of its changes were made without a mark. */
  int unattributed() const;

  /* `{report, round, step, fromCommit, toCommit, path, chain, changeItems,
   * unattributed, added, removed}`. */
  std::string toJson() const;
};

/* What sectionHistory answers. */
struct SpecSectionHistory {
  /* The section's path as asked. */
  std::string section;
  /* The document, when the rounds name one. */
  std::optional<std::string> document;
  /* The section's section-id chain (its latest). */
  std::optional<std::string> chain;
  /* The reports read, in order. */
  std::vector<SpecChangeReport> reports;
  /* The rounds that changed the section; empty: no history. */
  std::vector<SpecSectionRound> rounds;
  /* The history document; nullopt without history. */
  std::optional<std::string> markdown;

  bool hasHistory() const { return !rounds.empty(); }
  /* The newest end commit of the reports read. */
  std::optional<std::string> newestCommit() const;

  /* The canonical JSON form (without the document's text). */
  std::string toJson() const;
};

/* The history of the section `section` (a document path) through the round
 * reports `reports` of one release, in round order: every report must be a
 * round report (`notRound`) of the same product and version
 * (`mixedReleases`); the section is followed from the newest report back, by
 * its path and then by its section-id chain (`chain` when given); `document`
 * narrows it to one document; the history document is written. No report
 * holding the section: no rounds, no document. Throws a
 * SpecSectionHistoryRefusal. */
SpecSectionHistory
sectionHistory(const std::vector<SpecChangeReport>& reports,
               const std::string& section,
               const std::optional<std::string>& chain = std::nullopt,
               const std::optional<std::string>& document = std::nullopt);

} // namespace som

#endif // SPEC_SECTION_HISTORY_HPP
