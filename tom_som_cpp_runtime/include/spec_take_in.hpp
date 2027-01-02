/* spec_take_in — a take-in: another line's released release merged into a
 * release in work, as marked changes, up to the end of its Phase 3
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK): takeIn. An idiomatic-C++ port
 * of the Dart `spec_take_in.dart`, built on the three-way merge
 * (spec_three_way_merge) and, like it, on the team review merge's paths
 * canonical by section id. */
#ifndef SPEC_TAKE_IN_HPP
#define SPEC_TAKE_IN_HPP

#include <exception>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"
#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_release.hpp"
#include "spec_three_way_merge.hpp"

namespace som {

class SpecSchemaResolver;

/* Why takeIn refuses. */
enum class SpecTakeInRefusalCode {
  /* The release is the initial development: it has no base. */
  NoBase,
  /* The release is past Phase 3: its results are replayed, not taken in. */
  PastPhase3,
  /* The release taken in is not released. */
  NotReleased,
  /* Results flow forward only (takeInFlowsForward). */
  WrongDirection,
  /* The base given is not in the base chains of both releases. */
  BaseMismatch,
  /* A document of the release does not hold a release (`PRM`), or the
   * documents do not form a set. */
  PrmInvalid
};

/* The code's name as the corpus writes it (`noBase`, `pastPhase3`, ...). */
const char* specTakeInRefusalCodeName(SpecTakeInRefusalCode code);

/* A refused take-in: nothing is written. */
class SpecTakeInRefusal : public std::exception {
public:
  SpecTakeInRefusal(SpecTakeInRefusalCode code, std::string message);
  SpecTakeInRefusalCode code;
  std::string message;
  /* `{code, message}`. */
  std::string toJson() const;
  const char* what() const noexcept override { return what_.c_str(); }

private:
  std::string what_;
};

/* One side of a take-in: its documents (one per root; fragments are the
 * caller's to assemble), by name, and its release document. */
struct SpecTakeInSide {
  std::vector<std::pair<std::string, SpecDocument>> documents;
  SpecDocument prm;
};

/* A taken-in change written as release change marks. */
struct SpecTakeInMark {
  std::string document;
  std::string path; // the value's path (an item: its path)
  /* The form field, `headline`, `codeSpec` or `units`; nullopt for content or
   * an item. */
  std::optional<std::string> field;
  std::string kind; // `added`, `removed`, `changed` or `moved`
  /* The qualified items it is attributed to (`1.0.2:CHI-ITEM-1`); empty when
   * the released folder names none for its section (written plain). */
  std::vector<std::string> items;
  std::string toJson() const;
};

/* A taken-in change that meets a section of the release's impact set. */
struct SpecTakeInOverlap {
  std::string path;    // the taken-in path
  std::string root;    // its document root's section id
  std::string overlap; // `written` or `reliedOn`
  std::string section; // the impact set's section
  std::string toJson() const;
};

/* What takeIn answers. */
struct SpecTakeInResult {
  /* The version taken in. */
  std::string version;
  /* Whether the version was taken in already (nothing written). */
  bool alreadyTakenIn = false;
  /* The release's documents after the take-in, by name. */
  std::vector<std::pair<std::string, SpecDocument>> documents;
  /* The `PRM` with the take-in recorded. */
  std::optional<SpecDocument> prm;
  /* The names of the documents the take-in changed. */
  std::vector<std::string> changed;
  /* Per document, what the merge did. */
  std::vector<std::pair<std::string, SpecThreeWayReport>> merges;
  /* The marks written. */
  std::vector<SpecTakeInMark> marks;
  /* The document-set checks over the merged set (syncReport, canonical
   * JSON). */
  std::optional<std::string> checks;
  /* Whether an impact set was given. */
  bool impactChecked = false;
  /* Every taken-in path (document, path). */
  std::vector<std::pair<std::string, std::string>> changedPaths;
  /* The overlaps with the impact set. */
  std::vector<SpecTakeInOverlap> overlaps;

  /* The conflicts the take-in left, over every document. */
  std::size_t conflictCount() const;
  /* The document `name` of `documents`, or null. */
  const SpecDocument* document(const std::string& name) const;
  /* The canonical JSON form (without the documents). */
  std::string toJson() const;
};

/* The inputs of takeIn besides the three sides. */
struct SpecTakeInOptions {
  /* The date the `PRM`'s `takenIn` entry records. */
  std::string date;
  /* The product's other release documents, walked for the base chains. */
  std::vector<SpecDocument> others;
  /* The release's impact set (`written` and `reliedOn` rows), or null. */
  JsonRef impact;
  /* The release's phase, or nullopt. */
  std::optional<int> phase;
  /* The author and change time of the marks. */
  std::optional<std::string> author, at;
  const SpecSchemaResolver* schemas = nullptr;
};

/* Whether results may flow from release `from` into release `into`
 * (`tom_specs_release_cycles.md` §RCY-PAR-FWD): forward only — an earlier
 * patch or emergency of the same major into a minor in work, an emergency of
 * the same line into a patch in work, an earlier major's line into a major in
 * work. */
bool takeInFlowsForward(const SpecReleasePart& from,
                        const SpecReleasePart& into);

/* Takes the released release `from` into the release in work `release`,
 * against their common `base` (`tom_specs_release_cycles.md` §RCY-PAR-TAK):
 * every document (per root, the `PRM` aside) merged three-way (compared with
 * the release's own change marks accepted and keeping them, a value both
 * changed differently keeping the release's beside an `X-<n>` block); every
 * change taken from `from` written as release change marks naming the
 * qualified items of its section's heading change ids in `from`; the `PRM`'s
 * `takenIn` entry; the document-set checks over the merged set; every
 * taken-in path set against the impact set. Throws SpecTakeInRefusal
 * (nothing changed): noBase, pastPhase3, notReleased, wrongDirection,
 * baseMismatch, prmInvalid. A version taken in already answers
 * SpecTakeInResult::alreadyTakenIn. */
SpecTakeInResult takeIn(const SpecModel& model, const SpecTakeInSide& release,
                        const SpecTakeInSide& from, const SpecTakeInSide& base,
                        const SpecTakeInOptions& options);

} // namespace som

#endif // SPEC_TAKE_IN_HPP
