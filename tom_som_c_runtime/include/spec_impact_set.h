/* spec_impact_set — the impact set of a release's change set (RC-T4,
 * `tom_specs_release_cycles.md` §RCY-PTH-P0): the impact walk's rows with the
 * change analyst's verdicts, turned into the sections a release writes and
 * relies on, the CodeSpecs areas and IR documents they route to, the tests
 * mapped to them and the code citing them — per change item and in total,
 * with the size measure. A port of the Dart `spec_impact_set.dart`.
 *
 * The verdicts are given per subtree: a verdict on a path applies to
 * everything below it unless a deeper path overrides it, for the change items
 * it names (all of the file's when it names none). `spec_impact_set` is pure:
 * the walk, the verdicts, the area catalogue and — where the release has
 * reached them — the extracts, the back-link index and the test mapping are
 * given to it. Reading and writing files is the caller's.
 *
 * Ownership: every struct a function here fills is owned by the caller and
 * released with its `*_free`; every `char *` returned is owned (`free`). */
#ifndef SPEC_IMPACT_SET_H
#define SPEC_IMPACT_SET_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_codespecs_extract.h"
#include "spec_impact_walk.h"

/* The format of the impact set file. */
#define SPEC_IMPACT_SET_FORMAT "impact-set"
/* The impact set file's format version. */
#define SPEC_IMPACT_SET_FORMAT_VERSION 1

/* A verdict of the change analyst. */
typedef enum {
  SPEC_IMPACT_VERDICT_AFFECTED = 0,
  SPEC_IMPACT_VERDICT_NEEDED = 1,
  SPEC_IMPACT_VERDICT_UNAFFECTED = 2,
} SpecImpactVerdictKind;

/* `affected`, `needed`, `unaffected`. */
const char *spec_impact_verdict_kind_name(SpecImpactVerdictKind k);

/* Why verdicts or a test mapping are not read. */
typedef enum {
  SPEC_IMPACT_SET_REFUSAL_VERDICTS_INVALID = 0,
  SPEC_IMPACT_SET_REFUSAL_TESTS_MAP_INVALID = 1,
} SpecImpactSetRefusalCode;

/* `verdictsInvalid`, `testsMapInvalid`. */
const char *spec_impact_set_refusal_code_name(SpecImpactSetRefusalCode c);

/* Input the readers do not take. `message` owned (NULL when none). */
typedef struct {
  SpecImpactSetRefusalCode code;
  char *message;
} SpecImpactSetRefusal;

void spec_impact_set_refusal_free(SpecImpactSetRefusal *r);
/* `{code, message}`. Owned. */
SomJson *spec_impact_set_refusal_to_json(const SpecImpactSetRefusal *r);

/* One verdict: a path and everything below it, for some change items. */
typedef struct {
  char *path;
  /* As written; anything but affected / needed / unaffected is the finding
   * `invalidVerdict`. */
  char *verdict;
  /* 0: every change item of the file (the Dart null). */
  int has_change_items;
  SomStrList change_items;
  /* NULL when none. */
  char *reason;
} SpecImpactVerdict;

/* The change analyst's verdicts (`impact/verdicts.yaml`). */
typedef struct {
  SomStrList change_items;
  SpecImpactVerdict *verdicts;
  size_t verdicts_len;
} SpecImpactVerdicts;

void spec_impact_verdicts_free(SpecImpactVerdicts *v);
SomJson *spec_impact_verdicts_to_json(const SpecImpactVerdicts *v);

/* Reads the verdicts of the YAML `text` into `*out`. 1 on success; 0 with
 * `*refusal` filled (`verdictsInvalid`). */
int spec_impact_verdicts_read(const char *text, SpecImpactVerdicts *out,
                              SpecImpactSetRefusal *refusal);

/* One test of the Phase 5 test mapping and the sections it tests. */
typedef struct {
  char *test;
  SomStrList sections;
} SpecImpactTestMapping;

typedef struct {
  SpecImpactTestMapping *items;
  size_t len;
} SpecImpactTestMappingList;

void spec_impact_test_mapping_list_free(SpecImpactTestMappingList *l);

/* Reads the test mapping of the YAML (or JSON) `text`. 1 on success; 0 with
 * `*refusal` filled (`testsMapInvalid`). */
int spec_read_impact_tests_map(const char *text, SpecImpactTestMappingList *out,
                               SpecImpactSetRefusal *refusal);

/* What is wrong with the verdicts against the walk. */
typedef enum {
  SPEC_IMPACT_FINDING_MISSING_VERDICT = 0,
  SPEC_IMPACT_FINDING_UNKNOWN_PATH = 1,
  SPEC_IMPACT_FINDING_INVALID_VERDICT = 2,
  SPEC_IMPACT_FINDING_UNKNOWN_CHANGE_ITEM = 3,
  SPEC_IMPACT_FINDING_DUPLICATE_VERDICT = 4,
  SPEC_IMPACT_FINDING_NO_CHANGE_ITEMS = 5,
} SpecImpactFindingCode;

#define SPEC_IMPACT_FINDING_CODE_COUNT 6

/* `missingVerdict`, `unknownPath`, ... */
const char *spec_impact_finding_code_name(SpecImpactFindingCode c);

/* One finding: the set is not written while there is one. */
typedef struct {
  SpecImpactFindingCode code;
  char *path; /* NULL for the file as a whole */
  SomStrList change_items;
  char *message;
} SpecImpactFinding;

/* What spec_impact_set answers. */
typedef struct {
  SpecImpactFinding *findings;
  size_t findings_len;
  /* The impact set (the file's value); NULL with findings. Owned. */
  SomJson *data;
} SpecImpactSet;

void spec_impact_set_free(SpecImpactSet *s);
/* `{findings, set}`. Owned. */
SomJson *spec_impact_set_to_json(const SpecImpactSet *s);

/* The IR document of `area`: `<CE-CODE>_<canonical id in snake case>.ir.yaml`
 * (`CE-DB_data_access.ir.yaml`). Owned. */
char *spec_codespecs_ir_document(const CodeSpecsArea *area);

/* The inputs of spec_impact_set (borrowed). */
typedef struct {
  const SpecImpactWalk *walk;
  const SpecImpactVerdicts *verdicts;
  const CodeSpecsAreaCatalog *catalog;
  /* NULL: no extracts (the areas come from the routing alone). */
  const CodeSpecsExtract *extracts;
  size_t extracts_len;
  int has_extracts;
  /* A `codespecs-backlinks` index; NULL: none. */
  const SomJson *backlinks;
  /* NULL: no test mapping. */
  const SpecImpactTestMappingList *tests;
  const char *product; /* NULL: none */
  const char *version; /* NULL: none */
} SpecImpactSetInput;

/* The impact set of the walk under the verdicts, into `*out` (see the Dart
 * `impactSet`: verdicts checked, written and relied-on rows, areas, tests,
 * code, per change item, the size measure, notes). */
void spec_impact_set(const SpecImpactSetInput *in, SpecImpactSet *out);

/* `impact/evaluation.md`, generated from the verdicts and the set computed
 * from them. `product` / `version` may be NULL. Owned. */
char *spec_impact_evaluation_markdown(const SpecImpactVerdicts *verdicts,
                                      const SpecImpactSet *set,
                                      const char *product, const char *version);

#endif /* SPEC_IMPACT_SET_H */
