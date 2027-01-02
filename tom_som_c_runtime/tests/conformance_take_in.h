/* The take-in tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-PAR-TAK): spec_take_in, included by tests/conformance.c. The case file
 * `take_in_cases.json` (its model `change_marks.meta.json`) is built by the
 * Dart reference (`take_in_case_runner.dart`) and replayed as it replays it:
 * every case's outcome against its `expect` (compact JSON, key order
 * included); every refusal code has a case, and one case answers
 * `alreadyTakenIn`; every written document reads back from its YAML; and the
 * log — `golden/take_in/c.log` — against the committed file and byte for byte
 * against `dart.log`. `UPDATE_TAKE_IN=1` (or `UPDATE_CORPUS=1`) rewrites
 * `c.log` from the outcomes.
 *
 * The case documents are built as the three-way merge tier builds them
 * (tw_load_case_document). */

#include "spec_take_in.h"

/* One side `{sbp, prm}` of a case: its documents (heap). */
typedef struct {
  const char *name;
  SpecDocument *sbp, *prm;
} TiSide;

static void ti_side(CmCtx *ctx, const SomJson *s, TiSide *out) {
  out->name = "a.sbp.tomspecs.yaml";
  out->sbp = tw_load_case_document(ctx, som_json_get(s, "sbp"));
  out->prm = tw_load_case_document(ctx, som_json_get(s, "prm"));
}

static void ti_side_free(TiSide *s) {
  tw_free_document(s->sbp);
  tw_free_document(s->prm);
}

static SpecTakeInSide ti_view(const TiSide *s) {
  SpecTakeInSide v;
  v.names = &s->name;
  v.documents = (const SpecDocument *const *)&s->sbp;
  v.len = 1;
  v.prm = s->prm;
  return v;
}

static char *ti_run_case(const SomJson *c, CmCtx *ctx) {
  TiSide rel, frm, bas;
  ti_side(ctx, som_json_get(c, "release"), &rel);
  ti_side(ctx, som_json_get(c, "from"), &frm);
  ti_side(ctx, som_json_get(c, "base"), &bas);
  const SomJson *others_json = som_json_get(c, "others");
  size_t n = som_json_array_len(others_json);
  SpecDocument **others = calloc(n + 1, sizeof *others);
  for (size_t i = 0; i < n; i++)
    others[i] = tw_load_case_document(ctx, som_json_array_at(others_json, i));
  const SomJson *impact = som_json_get(c, "impact");
  long long phase = 0;
  som_json_as_i64(som_json_get(c, "phase"), &phase);
  SpecTakeInOptions o;
  memset(&o, 0, sizeof o);
  o.date = "2027-03-01";
  o.others = (const SpecDocument *const *)others;
  o.others_len = n;
  o.impact = impact != NULL && impact->type == SOM_JSON_OBJECT ? impact : NULL;
  o.phase = (int)phase;
  o.author = "alice";
  o.at = TW_AT;
  o.schemas = ctx->schemas;
  SpecTakeInSide rs = ti_view(&rel), fs = ti_view(&frm), bs = ti_view(&bas);
  SpecTakeInResult r;
  SpecTakeInRefusal err;
  spec_take_in_refusal_init(&err);
  CjOut out;
  cj_obj(&out);
  if (spec_take_in(ctx->rel.model, &rs, &fs, &bs, &o, &r, &err)) {
    cj_put(&out, "refused", som_strdup("null"));
    cj_put(&out, "result", spec_take_in_result_to_json(&r));
    CjOut docs;
    cj_obj(&docs);
    for (size_t i = 0; i < r.changed.len; i++) {
      long long at = -1;
      for (size_t k = 0; k < r.names.len; k++) {
        if (strcmp(r.names.items[k], r.changed.items[i]) == 0)
          at = (long long)k;
      }
      cj_put(&docs, r.changed.items[i],
             tw_str_owned(tw_yaml(ctx, r.documents[at])));
    }
    cj_put(&out, "documents", cj_take(&docs));
    cj_put(&out, "prm",
           r.prm == NULL ? som_strdup("null")
                         : tw_str_owned(tw_yaml(ctx, r.prm)));
    spec_take_in_result_free(&r);
  } else {
    cj_put(&out, "refused", spec_take_in_refusal_to_json(&err));
    cj_put(&out, "result", som_strdup("null"));
    cj_put(&out, "documents", som_strdup("null"));
    cj_put(&out, "prm", som_strdup("null"));
  }
  spec_take_in_refusal_free(&err);
  for (size_t i = 0; i < n; i++)
    tw_free_document(others[i]);
  free(others);
  ti_side_free(&rel);
  ti_side_free(&frm);
  ti_side_free(&bas);
  return cj_take(&out);
}

/* The log of every case, as `takeInLog` of the Dart runner writes it.
 * Owned. */
static char *ti_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM take-in — corpus/take_in_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *e = expects[i];
    char head[64];
    snprintf(head, sizeof head, "CASE\t%zu\t", i);
    som_buf_puts(&b, head);
    som_buf_puts(&b, som_json_str_or(som_json_array_at(cases, i), "name"));
    som_buf_putc(&b, '\n');
    const SomJson *r = som_json_get(e, "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT) {
      som_buf_puts(&b, "REFUSED\t");
      cj_dart_into(&b, som_json_get(r, "code"));
      som_buf_putc(&b, '\t');
      SomBuf t;
      som_buf_init(&t);
      cj_dart_into(&t, som_json_get(r, "message"));
      char *m = som_buf_take(&t);
      cj_esc_into(&b, m);
      free(m);
      som_buf_putc(&b, '\n');
      continue;
    }
    char *res = cj_text(som_json_get(e, "result"));
    tw_line(&b, "RESULT", res);
    free(res);
    const SomJson *docs = som_json_get(e, "documents");
    for (size_t k = 0; docs != NULL && docs->type == SOM_JSON_OBJECT &&
                       k < docs->as.object.len;
         k++) {
      som_buf_puts(&b, "DOCUMENT\t");
      som_buf_puts(&b, docs->as.object.members[k].key);
      som_buf_putc(&b, '\t');
      SomBuf t;
      som_buf_init(&t);
      cj_dart_into(&t, docs->as.object.members[k].value);
      char *v = som_buf_take(&t);
      cj_esc_into(&b, v);
      free(v);
      som_buf_putc(&b, '\n');
    }
    som_buf_puts(&b, "PRM\t");
    cj_opt_into(&b, som_json_get(e, "prm"));
    som_buf_putc(&b, '\n');
  }
  return som_buf_take(&b);
}

static void test_take_in(Checker *c) {
  SomJson *data = read_json("take_in_cases.json");
  CmCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.rel.tree_types);
  ctx.rel.model = cj_load_model(som_json_str_or(data, "model"));
  char *corpus = cj_normalize(g_corpus_dir);
  char *dir = fmt("%s/%s", corpus, som_json_str_or(data, "schemas"));
  const char *dirs[1] = {dir};
  ctx.schemas = spec_schema_resolver_new_bundled(dirs, 1, corpus);
  free(dir);
  free(corpus);
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[1024];
    snprintf(name, sizeof name, "takeIn.%s", som_json_str_or(kase, "name"));
    outcomes[i] = cj_expect(c, name, kase, ti_run_case(kase, &ctx), 1);
  }
  /* Every refusal code has a case, and one case answers alreadyTakenIn. */
  int seen[SPEC_TAKE_IN_REFUSAL_CODES_COUNT] = {0};
  int already = 0;
  for (size_t i = 0; i < n; i++) {
    const SomJson *e = som_json_get(som_json_array_at(cases, i), "expect");
    const char *code = cj_str_at(som_json_get(e, "refused"), "code");
    for (int k = 0; code != NULL && k < SPEC_TAKE_IN_REFUSAL_CODES_COUNT; k++)
      if (strcmp(code, spec_take_in_refusal_code_name(k)) == 0)
        seen[k] = 1;
    int b = 0;
    if (som_json_as_bool(
            som_json_get(som_json_get(e, "result"), "alreadyTakenIn"), &b) &&
        b)
      already = 1;
  }
  SomBuf missing;
  som_buf_init(&missing);
  for (int k = 0; k < SPEC_TAKE_IN_REFUSAL_CODES_COUNT; k++) {
    if (!seen[k]) {
      if (missing.len > 0)
        som_buf_puts(&missing, ", ");
      som_buf_puts(&missing, spec_take_in_refusal_code_name(k));
    }
  }
  char *m = som_buf_take(&missing);
  char *detail = fmt("missing %s", m);
  check(c, "takeIn.every refusal code has a case", m[0] == '\0', detail);
  free(detail);
  free(m);
  check(c, "takeIn.an alreadyTakenIn case", already,
        "no case answers alreadyTakenIn");
  /* Every written document reads back from its YAML. */
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const SomJson *e = som_json_get(kase, "expect");
    const SomJson *docs = som_json_get(e, "documents");
    char name[1200];
    for (size_t k = 0; docs != NULL && docs->type == SOM_JSON_OBJECT &&
                       k < docs->as.object.len;
         k++) {
      const char *y = som_json_as_str(docs->as.object.members[k].value);
      snprintf(name, sizeof name, "takeIn.%s.yaml.%s",
               som_json_str_or(kase, "name"), docs->as.object.members[k].key);
      tw_check_yaml(c, name, y ? y : "",
                    rel_tree(&ctx.rel, rel_root_of(&ctx.rel, y ? y : "")));
    }
    const char *prm = cj_str_at(e, "prm");
    if (prm != NULL) {
      snprintf(name, sizeof name, "takeIn.%s.yaml.prm",
               som_json_str_or(kase, "name"));
      tw_check_yaml(c, name, prm,
                    rel_tree(&ctx.rel, rel_root_of(&ctx.rel, prm)));
    }
  }
  char *log = ti_log(cases, outcomes);
  cj_check_log(c, "takeIn", "take_in", log, tw_update_flag("UPDATE_TAKE_IN"));
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(outcomes[i]);
  free(outcomes);
  spec_schema_resolver_free(ctx.schemas);
  rel_ctx_free(&ctx.rel);
  som_json_free(data);
}
