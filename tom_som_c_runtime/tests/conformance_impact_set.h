/* The impact-set tier of the conformance corpus (RC-T4,
 * `tom_specs_release_cycles.md` §RCY-PTH-P0), included by tests/conformance.c:
 * `impact_set_cases.json` replayed as the Dart reference
 * (`impact_set_case_runner.dart`) replays it — every case over the walk of the
 * shared Demo document (`state.json` as `Demo`, the absent `Sidecar` walked
 * too), the area catalogue of `codespecs_extract_cases.json` and, with
 * `extracts: true`, its extracts; each outcome against its `expect` (compact
 * JSON, key order included), every finding and refusal code covered, and the
 * log against `golden/impact_set/c.log` and byte for byte against
 * `golden/impact_set/dart.log`. `UPDATE_IMPACT_SET=1` (or `UPDATE_CORPUS=1`)
 * rewrites `c.log`. */

#include "spec_impact_set.h"

typedef struct {
  SpecModel *model;
  SpecDocument demo;
  SpecImpactWalk walk;
  CodeSpecsAreaCatalog catalog;
  CodeSpecsExtract *extracts;
  size_t extracts_len;
} ImpactSetCtx;

static void impact_set_ctx(ImpactSetCtx *ctx) {
  memset(ctx, 0, sizeof *ctx);
  ctx->model = cj_load_model("model.meta.json");
  SomJson *sj = read_json("state.json");
  DocumentJson state;
  document_json_from_json(sj, &state);
  doc_from_state(&ctx->demo, &state);
  document_json_free(&state);
  som_json_free(sj);
  const char *types[] = {"Demo"};
  const SpecDocument *docs[] = {&ctx->demo};
  char *err = NULL;
  if (!spec_impact_walk(ctx->model, types, docs, 1, &ctx->walk, &err)) {
    fprintf(stderr, "impact walk: %s\n", err ? err : "");
    exit(3);
  }
  SomJson *cs = read_json("codespecs_extract_cases.json");
  char *cerr = NULL;
  spec_codespecs_area_catalog_from_json(som_json_get(cs, "catalog"),
                                        &ctx->catalog, &cerr);
  free(cerr);
  const SomJson *xs = som_json_get(cs, "extracts");
  ctx->extracts_len = som_json_array_len(xs);
  ctx->extracts = calloc(ctx->extracts_len + 1, sizeof(CodeSpecsExtract));
  for (size_t i = 0; i < ctx->extracts_len; i++) {
    CodeSpecsRecordError e;
    spec_codespecs_record_error_init(&e);
    spec_codespecs_extract_from_yaml(
        som_json_str_or(som_json_array_at(xs, i), "yaml"), NULL,
        &ctx->extracts[i], &e);
    spec_codespecs_record_error_free(&e);
  }
  som_json_free(cs);
}

static void impact_set_ctx_free(ImpactSetCtx *ctx) {
  for (size_t i = 0; i < ctx->extracts_len; i++)
    spec_codespecs_extract_free(&ctx->extracts[i]);
  free(ctx->extracts);
  spec_codespecs_area_catalog_free(&ctx->catalog);
  spec_impact_walk_free(&ctx->walk);
  spec_document_free(&ctx->demo);
  spec_model_free(ctx->model);
}

/* The outcome of one case as JSON text (owned). */
static char *impact_set_case(const SomJson *kase, const ImpactSetCtx *ctx) {
  SomJson *o = som_json_new_object();
  SpecImpactVerdicts verdicts;
  SpecImpactSetRefusal refusal = {0, NULL};
  const char *product = cj_str_at(kase, "product");
  const char *version = cj_str_at(kase, "version");
  if (!spec_impact_verdicts_read(som_json_str_or(kase, "verdicts"), &verdicts,
                                 &refusal)) {
    goto refused;
  }
  SpecImpactTestMappingList tests = {NULL, 0};
  const char *tests_text = cj_str_at(kase, "tests");
  if (tests_text != NULL &&
      !spec_read_impact_tests_map(tests_text, &tests, &refusal)) {
    spec_impact_verdicts_free(&verdicts);
    goto refused;
  }
  const SomJson *backlinks = som_json_get(kase, "backlinks");
  SpecImpactSetInput in;
  memset(&in, 0, sizeof in);
  in.walk = &ctx->walk;
  in.verdicts = &verdicts;
  in.catalog = &ctx->catalog;
  in.has_extracts = som_json_bool_or(kase, "extracts");
  in.extracts = ctx->extracts;
  in.extracts_len = ctx->extracts_len;
  in.backlinks = backlinks != NULL && backlinks->type == SOM_JSON_OBJECT
                     ? backlinks
                     : NULL;
  in.tests = tests_text != NULL ? &tests : NULL;
  in.product = product;
  in.version = version;
  SpecImpactSet set;
  spec_impact_set(&in, &set);
  som_json_object_put(o, "refused", som_json_new_null());
  som_json_object_put(o, "result", spec_impact_set_to_json(&set));
  char *md = spec_impact_evaluation_markdown(&verdicts, &set, product, version);
  som_json_object_put(o, "evaluation", som_json_new_str(md));
  free(md);
  spec_impact_set_free(&set);
  spec_impact_test_mapping_list_free(&tests);
  spec_impact_verdicts_free(&verdicts);
  goto done;
refused:
  som_json_object_put(o, "refused", spec_impact_set_refusal_to_json(&refusal));
  som_json_object_put(o, "result", som_json_new_null());
  som_json_object_put(o, "evaluation", som_json_new_null());
  spec_impact_set_refusal_free(&refusal);
done:;
  char *text = cj_text(o);
  som_json_free(o);
  return text;
}

static void test_impact_set(Checker *c) {
  SomJson *data = read_json("impact_set_cases.json");
  ImpactSetCtx ctx;
  impact_set_ctx(&ctx);
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM impact set — corpus/impact_set_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  SomStrList findings, refusals;
  som_strlist_init(&findings);
  som_strlist_init(&refusals);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "impactSet.%s", som_json_str_or(kase, "name"));
    SomJson *e = cj_expect(c, name, kase, impact_set_case(kase, &ctx), 1);
    const SomJson *want = som_json_get(kase, "expect");
    const SomJson *wr = som_json_get(want, "refused");
    if (!cj_is_null(wr) &&
        !som_strlist_contains(&refusals, som_json_str_or(wr, "code")))
      som_strlist_push_copy(&refusals, som_json_str_or(wr, "code"));
    const SomJson *wf = som_json_get(som_json_get(want, "result"), "findings");
    for (size_t k = 0; k < som_json_array_len(wf); k++) {
      const char *code = som_json_str_or(som_json_array_at(wf, k), "code");
      if (!som_strlist_contains(&findings, code))
        som_strlist_push_copy(&findings, code);
    }
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(kase, "name"));
    som_buf_putc(&b, '\n');
    const SomJson *r = som_json_get(e, "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT) {
      som_buf_puts(&b, "REFUSED\t");
      cj_dart_into(&b, som_json_get(r, "code"));
      som_buf_putc(&b, '\t');
      SomBuf t;
      som_buf_init(&t);
      cj_dart_into(&t, som_json_get(r, "message"));
      char *s = som_buf_take(&t);
      cj_esc_into(&b, s);
      free(s);
      som_buf_putc(&b, '\n');
      som_json_free(e);
      continue;
    }
    const SomJson *result = som_json_get(e, "result");
    const SomJson *fs = som_json_get(result, "findings");
    for (size_t k = 0; k < som_json_array_len(fs); k++) {
      som_buf_puts(&b, "FINDING\t");
      char *t = cj_text(som_json_array_at(fs, k));
      cj_esc_into(&b, t);
      free(t);
      som_buf_putc(&b, '\n');
    }
    const SomJson *set = som_json_get(result, "set");
    som_buf_puts(&b, "SET\t");
    if (cj_is_null(set)) {
      som_buf_putc(&b, '-');
    } else {
      char *y = spec_write_embedded_yaml(set, NULL);
      cj_esc_into(&b, y);
      free(y);
    }
    som_buf_puts(&b, "\nEVALUATION\t");
    cj_esc_into(&b, som_json_str_or(e, "evaluation"));
    som_buf_putc(&b, '\n');
    som_json_free(e);
  }
  check(c, "impactSet.coverage.findingCodes",
        findings.len == SPEC_IMPACT_FINDING_CODE_COUNT, NULL);
  check(c, "impactSet.coverage.refusalCodes", refusals.len == 2, NULL);
  som_strlist_free(&findings);
  som_strlist_free(&refusals);
  char *log = som_buf_take(&b);
  const char *flag = getenv("UPDATE_CORPUS");
  cj_check_log(c, "impactSet", "impact_set", log,
               flag != NULL && strcmp(flag, "1") == 0 ? "UPDATE_CORPUS"
                                                      : "UPDATE_IMPACT_SET");
  free(log);
  impact_set_ctx_free(&ctx);
  som_json_free(data);
}
