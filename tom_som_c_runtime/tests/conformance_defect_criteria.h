/* The defect-tools tier of the conformance corpus: `spec_criteria`, the
 * document side of `tomspecs :spec-derivation-check` and `:spec-suite-check`,
 * included by tests/conformance.c. `defect_criteria_cases.json` (over its own
 * model and document) replayed as the Dart reference
 * (`defect_criteria_case_runner.dart`) replays it: every case against its
 * `expect`, every criterion list kind covered, and the log against
 * `golden/defect_criteria/c.log` and byte for byte against `dart.log`.
 * `UPDATE_DEFECT_CRITERIA=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`. */

#include "spec_defect_tools.h"

static char *defect_criteria_case(RelCtx *ctx, const SomJson *kase,
                                  const char *file) {
  char *text = read_corpus(file);
  char *err = NULL;
  SpecDocument *d = spec_document_from_yaml(
      text, rel_tree(ctx, "D00SolutionBlueprint"), &err);
  free(text);
  if (d == NULL) {
    fprintf(stderr, "%s: %s\n", file, err ? err : "");
    exit(3);
  }
  const SomJson *edits = som_json_get(kase, "edits");
  for (size_t i = 0; i < som_json_array_len(edits); i++) {
    const SomJson *e = som_json_array_at(edits, i);
    const char *p = som_json_str_or(e, "path");
    const char *op = som_json_str_or(e, "op");
    if (strcmp(op, "formField") == 0) {
      spec_document_set_form_field(d, p, som_json_str_or(e, "field"),
                                   som_json_str_or(e, "value"));
    } else if (strcmp(op, "clear") == 0) {
      spec_document_remove_values_under(d, p);
    } else {
      fprintf(stderr, "unknown edit %s\n", op);
      exit(3);
    }
  }
  SpecNamedDocument named = {"defect_criteria.sbp.tomspecs.yaml", d};
  SpecCriterionList list;
  spec_criteria(&named, 1, &list);
  SomJson *o = som_json_new_object();
  SomJson *cs = som_json_new_array(), *cl = som_json_new_array();
  for (size_t i = 0; i < list.len; i++) {
    som_json_array_push(cs, spec_criterion_to_json(&list.items[i]));
    if (spec_criterion_is_clarification(&list.items[i]))
      som_json_array_push(cl, som_json_new_str(list.items[i].section_id));
  }
  som_json_object_put(o, "criteria", cs);
  som_json_object_put(o, "clarifications", cl);
  spec_criterion_list_free(&list);
  rel_doc_free(d);
  char *out = cj_text(o);
  som_json_free(o);
  return out;
}

static void test_defect_criteria(Checker *c) {
  SomJson *data = read_json("defect_criteria_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  som_strlist_init(&ctx.tree_types);
  const char *file = som_json_str_or(data, "document");
  const SomJson *cases = som_json_get(data, "cases");
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM defect tools, the document side — "
                   "corpus/defect_criteria_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  SomStrList kinds;
  som_strlist_init(&kinds);
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "defect_criteria.%s",
             som_json_str_or(kase, "name"));
    SomJson *e =
        cj_expect(c, name, kase, defect_criteria_case(&ctx, kase, file), 1);
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(kase, "name"));
    som_buf_putc(&b, '\n');
    const SomJson *cs = som_json_get(e, "criteria");
    for (size_t k = 0; k < som_json_array_len(cs); k++) {
      const SomJson *x = som_json_array_at(cs, k);
      som_buf_puts(&b, "CRITERION\t");
      const char *keys[] = {"document", "sectionId", "kind", "itemId"};
      for (int q = 0; q < 4; q++) {
        som_buf_puts(&b, som_json_str_or(x, keys[q]));
        som_buf_putc(&b, '\t');
      }
      const SomJson *origin = som_json_get(x, "origin");
      if (cj_is_null(origin))
        som_buf_putc(&b, '-');
      else
        cj_dart_into(&b, origin);
      som_buf_putc(&b, '\n');
    }
    const SomJson *cl = som_json_get(e, "clarifications");
    som_buf_puts(&b, "CLARIFICATIONS\t");
    if (som_json_array_len(cl) == 0) {
      som_buf_putc(&b, '-');
    } else {
      for (size_t k = 0; k < som_json_array_len(cl); k++) {
        if (k > 0)
          som_buf_putc(&b, ',');
        cj_dart_into(&b, som_json_array_at(cl, k));
      }
    }
    som_buf_putc(&b, '\n');
    som_json_free(e);
    const SomJson *want =
        som_json_get(som_json_get(kase, "expect"), "criteria");
    for (size_t k = 0; k < som_json_array_len(want); k++) {
      const char *kind = som_json_str_or(som_json_array_at(want, k), "kind");
      if (!som_strlist_contains(&kinds, kind))
        som_strlist_push_copy(&kinds, kind);
    }
  }
  int every = 1;
  for (size_t i = 0; i < SPEC_CRITERION_LISTS_LEN; i++)
    every = every && som_strlist_contains(&kinds, SPEC_CRITERION_LISTS[i][1]);
  check(c, "defect_criteria.every criterion list kind has a case", every, NULL);
  som_strlist_free(&kinds);
  char *log = som_buf_take(&b);
  const char *flag = getenv("UPDATE_CORPUS");
  cj_check_log(c, "defect_criteria", "defect_criteria", log,
               flag != NULL && strcmp(flag, "1") == 0
                   ? "UPDATE_CORPUS"
                   : "UPDATE_DEFECT_CRITERIA");
  free(log);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
