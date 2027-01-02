/* spec_defect_tools — the document side of the defect tools
 * (`tom_specs_release_cycles.md` §RCY-DEF-CLA, §RCY-DEF-RED): every criterion
 * and example of a document set, with its section id, the item it belongs to
 * and its `origin` — a criterion or example with an origin is a
 * clarification. A port of the Dart `spec_defect_tools.dart`.
 *
 * The places counted are the examples-and-criteria facet (`FACRIT`,
 * `FAEXM`) and the places that count as it: a requirement's acceptance
 * criteria (`ACE`) and test cases (`RQTSC`), a business rule's examples
 * (`RULEXM`), an interface's test scenarios (`INTESC`). Joining them with the
 * tests (`tomspecs :spec-derivation-check`, `:spec-suite-check`) is the
 * caller's. */
#ifndef SPEC_DEFECT_TOOLS_H
#define SPEC_DEFECT_TOOLS_H

#include <stddef.h>

#include "som_json.h"
#include "spec_document_set.h"

/* The lists whose items are criteria or examples, by list section id, with
 * the kind each item is: `{list, kind}` rows, SPEC_CRITERION_LISTS_LEN of
 * them. */
extern const char *const SPEC_CRITERION_LISTS[][2];
#define SPEC_CRITERION_LISTS_LEN 6

/* The kind of the list whose last segment is `list`, NULL when it is none of
 * SPEC_CRITERION_LISTS. */
const char *spec_criterion_list_kind(const char *list);

/* One criterion or example. Strings owned; `origin` NULL when it has none. */
typedef struct {
  char *document, *path, *section_id;
  /* `criterion`, `example`, `testCase` or `scenario`. */
  char *kind;
  /* The item it belongs to (its path and id; the root's segment for an entry
   * directly under the root). */
  char *item, *item_id;
  char *origin;
} SpecCriterion;

/* Whether it is a clarification: it carries an origin. */
int spec_criterion_is_clarification(const SpecCriterion *c);
/* `{document, path, sectionId, kind, item, itemId, origin}`. Owned. */
SomJson *spec_criterion_to_json(const SpecCriterion *c);

typedef struct {
  SpecCriterion *items;
  size_t len;
} SpecCriterionList;

void spec_criterion_list_free(SpecCriterionList *l);

/* Every criterion and example of `documents` (by name), by document name then
 * document order: each item of a list SPEC_CRITERION_LISTS names, with the
 * nearest list item above it as its item and the `origin` its form holds.
 * `*out` initialised by the callee. */
void spec_criteria(const SpecNamedDocument *documents, size_t documents_len,
                   SpecCriterionList *out);

#endif /* SPEC_DEFECT_TOOLS_H */
