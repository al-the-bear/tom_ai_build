/* spec_impact_set — the impact set of a release's change set (RC-T4,
 * `tom_specs_release_cycles.md` §RCY-PTH-P0): the impact walk's rows with the
 * change analyst's verdicts, turned into the sections a release **writes**
 * and **relies on**, the CodeSpecs areas and IR documents they route to, the
 * tests mapped to them and the code citing them — per change item and in
 * total, with the size measure.
 *
 * The verdicts are given **per subtree**: a verdict on a path applies to
 * everything below it unless a deeper path overrides it, for the change items
 * it names (all of the file's when it names none). They live in the release
 * folder's `impact/verdicts.yaml` (SpecImpactVerdicts::read);
 * `impact/evaluation.md` is generated from them (impactEvaluationMarkdown).
 *
 * impactSet is pure: the walk, the verdicts, the area catalogue and — where
 * the release has reached them — the extracts, the back-link index and the
 * test mapping are given to it. Reading and writing files is the caller's
 * (`tomspecs :spec-impact-set`).
 *
 * A port of the Dart reference `release/spec_impact_set.dart`; the JSON forms
 * are the corpus's, key order included. */
#ifndef SPEC_IMPACT_SET_HPP
#define SPEC_IMPACT_SET_HPP

#include <optional>
#include <stdexcept>
#include <string>
#include <vector>

#include "som_json.hpp"
#include "spec_codespecs_extract.hpp"
#include "spec_impact_walk.hpp"

namespace som {

/* The format of the impact set file. */
inline constexpr const char* kImpactSetFormat = "impact-set";

/* The impact set file's format version. */
inline constexpr int kImpactSetFormatVersion = 1;

/* A verdict of the change analyst. */
enum class SpecImpactVerdictKind {
  /* The change items write the section. */
  Affected,
  /* The change items read the section without writing it. */
  Needed,
  /* The change items do not touch the section. */
  Unaffected
};

/* `affected`, `needed`, `unaffected`. */
const char* specImpactVerdictKindName(SpecImpactVerdictKind kind);

/* Why verdicts or a test mapping are not read. */
enum class SpecImpactSetRefusalCode {
  /* The verdicts file does not read as the verdicts shape. */
  VerdictsInvalid,
  /* The test mapping does not read as its shape. */
  TestsMapInvalid
};

/* `verdictsInvalid`, `testsMapInvalid`. */
const char* specImpactSetRefusalCodeName(SpecImpactSetRefusalCode code);

/* Input SpecImpactVerdicts::read or readImpactTestsMap does not take. */
class SpecImpactSetRefusal : public std::runtime_error {
public:
  SpecImpactSetRefusal(SpecImpactSetRefusalCode code,
                       const std::string& message)
      : std::runtime_error(message), code(code), message(message) {}

  SpecImpactSetRefusalCode code;
  std::string message;

  /* `{code, message}`. */
  std::string toJson() const;
};

/* One verdict: a path and everything below it, for some change items. */
struct SpecImpactVerdict {
  /* The document path the verdict is given on. */
  std::string path;
  /* The verdict as written (`affected`, `needed`, `unaffected`); anything
   * else is the finding `invalidVerdict`. */
  std::string verdict;
  /* The change items it is given for; unset: every change item of the file.
   */
  std::optional<std::vector<std::string>> changeItems;
  /* Why, in words (carried into `evaluation.md`). */
  std::optional<std::string> reason;

  /* `{path, verdict, changeItems?, reason?}`. */
  std::string toJson() const;
};

/* The change analyst's verdicts (`impact/verdicts.yaml`): `changeItems` (the
 * change set judged) and `verdicts` (`path`, `verdict`, optional
 * `changeItems` and `reason`). */
struct SpecImpactVerdicts {
  /* The change items judged, in order. */
  std::vector<std::string> changeItems;
  /* The verdicts, in the file's order. */
  std::vector<SpecImpactVerdict> verdicts;

  /* The verdicts of the YAML `text`. Throws SpecImpactSetRefusal
   * (`verdictsInvalid`). */
  static SpecImpactVerdicts read(const std::string& text);

  /* `{changeItems, verdicts}`. */
  std::string toJson() const;
};

/* One test of the Phase 5 test mapping and the sections it tests. */
struct SpecImpactTestMapping {
  /* The test (its name or file). */
  std::string test;
  /* The sections it tests: document paths or section ids. */
  std::vector<std::string> sections;
};

/* The test mapping of the YAML (or JSON) `text` (`tests:` a list of
 * `{test, sections}`). Throws SpecImpactSetRefusal (`testsMapInvalid`). */
std::vector<SpecImpactTestMapping> readImpactTestsMap(const std::string& text);

/* What is wrong with the verdicts against the walk. */
enum class SpecImpactFindingCode {
  /* A section of the walk without a verdict for a change item (the topmost
   * such section is named, not each one below it). */
  MissingVerdict,
  /* A verdict on a path the walk does not hold. */
  UnknownPath,
  /* A verdict that is none of `affected`, `needed`, `unaffected`. */
  InvalidVerdict,
  /* A verdict naming a change item the file does not judge. */
  UnknownChangeItem,
  /* Two verdicts on one path for one change item. */
  DuplicateVerdict,
  /* No change item is judged. */
  NoChangeItems
};

/* The camelCase name of `code` (`missingVerdict`, ...). */
const char* specImpactFindingCodeName(SpecImpactFindingCode code);

/* One finding of impactSet: the set is not written while there is one. */
struct SpecImpactFinding {
  SpecImpactFindingCode code;
  /* The path it concerns, unset for the file as a whole. */
  std::optional<std::string> path;
  /* The change items it concerns. */
  std::vector<std::string> changeItems;
  /* What is wrong, in words. */
  std::string message;

  /* `{code, path, changeItems, message}`. */
  std::string toJson() const;
};

/* What impactSet answers. */
struct SpecImpactSet {
  /* The findings; the set is written only without any. */
  std::vector<SpecImpactFinding> findings;
  /* The impact set (the file's value, a JSON object); null with findings. */
  JsonRef data;

  /* `{findings, set}`. */
  std::string toJson() const;
};

/* The IR document of `area`: `<CE-CODE>_<canonical id in snake case>.ir.yaml`
 * (`CE-DB_data_access.ir.yaml`). */
std::string codeSpecsIrDocument(const CodeSpecsArea& area);

/* The optional inputs of impactSet. */
struct SpecImpactSetInputs {
  /* The CodeSpecs extracts; unset before Phase 4 (the areas come from the
   * walk's routing only). */
  std::optional<std::vector<CodeSpecsExtract>> extracts;
  /* The back-link index (`codespecs-backlinks`); null: none. */
  JsonRef backlinks;
  /* The test mapping; unset: none. */
  std::optional<std::vector<SpecImpactTestMapping>> tests;
  std::optional<std::string> product;
  std::optional<std::string> version;
};

/* The impact set of `walk` under `verdicts`:
 *
 * 1. the verdicts are checked against the walk (`unknownPath`,
 *    `invalidVerdict`, `unknownChangeItem`, `duplicateVerdict`,
 *    `noChangeItems`), and every row gets, per change item, the verdict of
 *    the deepest verdict path above it (a verdict on a list covers its
 *    items); a row without one is `missingVerdict` (the topmost such row);
 *    with any finding nothing else is answered;
 * 2. **written**: the rows some change item gives `affected`; **relied on**:
 *    the rows some gives `needed` and none `affected`;
 * 3. **areas**: the CodeSpecs areas of `catalog` the rows route to, with
 *    their IR documents;
 * 4. **tests**: the mapped tests whose sections name a row;
 * 5. **code**: the declarations of the back-link index citing a row;
 * 6. per change item the same;
 * 7. the size measure (`measure`): the subtrees written — one per `affected`
 *    verdict —, the sections and documents written, and the new documents.
 */
SpecImpactSet impactSet(const std::vector<SpecImpactRootWalk>& walk,
                        const SpecImpactVerdicts& verdicts,
                        const CodeSpecsAreaCatalog& catalog,
                        const SpecImpactSetInputs& inputs = {});

/* `impact/evaluation.md`, generated from the verdicts and the set computed
 * from them: the verdicts with their reasons, then per change item what it
 * writes and relies on and the size measure, and the findings when there are
 * any. */
std::string
impactEvaluationMarkdown(const SpecImpactVerdicts& verdicts,
                         const SpecImpactSet& set,
                         const std::optional<std::string>& product = {},
                         const std::optional<std::string>& version = {});

} // namespace som

#endif // SPEC_IMPACT_SET_HPP
