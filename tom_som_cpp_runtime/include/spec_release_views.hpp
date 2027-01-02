/* spec_release_views — release views and traces: what a release's documents
 * say for that release, its notes, and the trace from a change item to its
 * sections (the heading change ids, `tom_specs_release_cycles.md`
 * §RCY-MRK-HDG), CodeSpecs areas, code and tests.
 *
 * - releaseViewFeatures and releaseView: the documents filtered by the
 *   features (`FPE`) the release delivers — the items of other features
 *   marked as later (or deferred) or left out.
 * - releaseNotes: the change set, what was delivered, and the summary of the
 *   base-to-release diff (SpecDiff).
 * - specTrace: from a change item (or a section) to the sections whose
 *   heading change ids name it, the areas and IR documents they route to,
 *   the code citing them and the tests mapped to them, with the trace strip
 *   (`specified`, `codeSpecs`, `test`, `implemented`, `verified`).
 *
 * All are pure: reading the folders, routing the sections, and writing the
 * files are the caller's (`tomspecs :spec-release-view`,
 * `:spec-release-notes`, `:spec-trace`). A port of the Dart reference
 * `release/spec_release_views.dart`; the JSON forms are the corpus's, key
 * order included. */
#ifndef SPEC_RELEASE_VIEWS_HPP
#define SPEC_RELEASE_VIEWS_HPP

#include <map>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"
#include "spec_diff.hpp"
#include "spec_document.hpp"
#include "spec_impact_set.hpp"
#include "spec_release.hpp"

namespace som {

/* The change item statuses whose features a release does not deliver
 * (`dropped`, `moved`). */
const std::vector<std::string>& releaseViewExcludedStatuses();

/* ---- the release view ---------------------------------------------------- */

/* What the view does with an item of a feature the release does not deliver.
 */
enum class SpecReleaseViewLater {
  /* Shown, its headline marked `(later)` or `(deferred)`. */
  Marked,
  /* Left out. */
  Omitted,
};

/* `marked`, `omitted`. */
const char* specReleaseViewLaterName(SpecReleaseViewLater later);
/* The value named `name`; nullopt for any other name. */
std::optional<SpecReleaseViewLater>
specReleaseViewLaterByName(const std::string& name);

/* How an item stands in the release view. */
enum class SpecReleaseViewState {
  /* It belongs to a feature the release delivers. */
  Release,
  /* It belongs only to features of later stages. */
  Later,
  /* It belongs only to features whose prioritization status is `Deferred`. */
  Deferred,
};

/* `release`, `later`, `deferred`. */
const char* specReleaseViewStateName(SpecReleaseViewState state);

/* One item the view judged: an item that belongs to features. */
struct SpecReleaseViewItem {
  std::string document, path, id;
  std::vector<std::string> features;
  SpecReleaseViewState state = SpecReleaseViewState::Release;
  std::string toJson() const;
};

/* What releaseView answers. */
struct SpecReleaseView {
  /* The features the release delivers, sorted. */
  std::vector<std::string> features;
  /* The features deferred, sorted. */
  std::vector<std::string> deferred;
  SpecReleaseViewLater later = SpecReleaseViewLater::Marked;
  /* The path the view is restricted to, when one. */
  std::optional<std::string> path;
  /* Every item judged, by document then path. */
  std::vector<SpecReleaseViewItem> items;
  /* The filtered documents, by name. */
  std::map<std::string, SpecDocument> documents;
  /* The canonical JSON form (the documents' values are not part of it). */
  std::string toJson() const;
};

/* The features `release` delivers: those its change items link (an item
 * `dropped` or `moved` delivers none), and for an initial development also
 * the features the stages it targets include. Sorted. */
std::vector<std::string> releaseViewFeatures(const SpecRelease& release);

/* The view of `documents` (by name) for a release delivering `features`:
 * every item that belongs to features is judged `release`, `deferred` or
 * `later`; with Marked a later or deferred item keeps its place and its
 * headline gets ` (later)` / ` (deferred)`; with Omitted it is removed.
 * `path` restricts the view to that subtree. The documents given are not
 * changed. */
SpecReleaseView
releaseView(const std::map<std::string, SpecDocument>& documents,
            const std::vector<std::string>& features,
            SpecReleaseViewLater later = SpecReleaseViewLater::Marked,
            const std::optional<std::string>& path = std::nullopt);

/* ---- the release notes --------------------------------------------------- */

/* One change item of the notes. */
struct SpecReleaseNoteItem {
  std::string id;
  std::optional<std::string> title, category, status;
  /* Whether the delivery record says it was delivered; unset when the release
   * is not released. */
  std::optional<bool> delivered;
  std::string toJson() const;
};

/* One document of the diff summary. */
struct SpecReleaseNoteDocument {
  std::string document, root;
  /* The changes counted by kind (`added`, `removed`, `moved`, `changed`). */
  std::vector<std::pair<std::string, int>> counts;
  /* The sections changed, in the diff's order, each once. */
  std::vector<std::string> sections;
  std::string toJson() const;
};

/* What releaseNotes answers. */
struct SpecReleaseNotes {
  std::optional<std::string> product, version, kind, status, base;
  std::vector<SpecReleaseNoteItem> items;
  /* Whether the release is released, so the delivery record counts. */
  bool released = false;
  /* The diff summary per document; unset for an initial development. */
  std::optional<std::vector<SpecReleaseNoteDocument>> diff;

  /* The items delivered. */
  std::vector<SpecReleaseNoteItem> delivered() const;
  /* The items not delivered (released only). */
  std::vector<SpecReleaseNoteItem> notDelivered() const;
  std::string toJson() const;
};

/* The notes of `release`: its change set; once released, what its delivery
 * record says was delivered and what not; and, given `diff` (the
 * base-to-release SpecDiff, null: none), per document the changes counted by
 * kind and the sections changed. */
SpecReleaseNotes releaseNotes(const SpecRelease& release,
                              const SpecDiff* diff = nullptr);

/* ---- the trace ----------------------------------------------------------- */

/* A state of the trace strip. */
enum class SpecTraceState {
  /* The column holds. */
  Yes,
  /* It does not. */
  No,
  /* The release is not at the phase that produces it. */
  NotApplicable,
  /* The input it is read from was not given. */
  NotAvailable,
};

/* `yes`, `no`, `notApplicable`, `notAvailable`. */
const char* specTraceStateName(SpecTraceState state);

/* One section's routing to a CodeSpecs area: its path, the area code and the
 * area's IR document. */
struct SpecTraceRoute {
  std::string path, area, irDocument;
  std::string toJson() const;
};

/* One extract entry as the trace reads it. */
struct SpecTraceExtractEntry {
  std::string area, path, sectionId;
};

/* One test of the release's last recorded run and its result (`pass` or
 * `fail`). */
struct SpecTraceRun {
  std::string test, result;
};

/* One section the trace reached. */
struct SpecTraceSection {
  std::string document, path, sectionId;
  std::optional<std::string> headline;
  std::vector<std::string> changeItems;
  /* The canonical JSON form; `history` is the input of
   * `:spec-section-history`. */
  std::string toJson() const;
};

/* The columns of the trace strip, in order. */
const std::vector<std::string>& traceStripColumns();

/* What specTrace answers. */
struct SpecTrace {
  std::optional<std::string> item, section;
  std::vector<SpecTraceSection> sections;
  std::vector<std::string> items;
  /* Unset: the input was not given (`notAvailable` in JSON). */
  std::optional<std::vector<SpecTraceRoute>> areas;
  std::optional<std::vector<std::string>> extractAreas;
  std::optional<std::vector<std::string>> code;
  std::optional<std::vector<std::string>> tests;
  /* The trace strip, in the order of traceStripColumns. */
  std::vector<std::pair<std::string, SpecTraceState>> strip;
  std::string toJson() const;
};

/* The inputs of specTrace besides the documents. Each optional input left
 * unset makes its column `notAvailable`. */
struct SpecTraceInputs {
  std::vector<SpecChangeItem> changeItems;
  std::optional<std::vector<SpecTraceRoute>> routes;
  std::optional<std::vector<SpecTraceExtractEntry>> extracts;
  /* A `codespecs-backlinks` document; null: not given. */
  JsonRef backlinks;
  std::optional<std::vector<SpecImpactTestMapping>> tests;
  std::optional<std::vector<SpecTraceRun>> runs;
  std::optional<int> phase;
};

/* The trace of `item` (a change item, own or qualified) or of `section` (a
 * document path) over `documents` (by name); exactly one of the two is given
 * (std::invalid_argument otherwise). See the Dart `specTrace`. */
SpecTrace specTrace(const std::map<std::string, SpecDocument>& documents,
                    const std::optional<std::string>& item,
                    const std::optional<std::string>& section,
                    const SpecTraceInputs& inputs = {});

} // namespace som

#endif // SPEC_RELEASE_VIEWS_HPP
