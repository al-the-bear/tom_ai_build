/* The consolidation tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ), included by
 * tests/conformance.c: spec_consolidate over `consolidate_cases.json` (the
 * release tier's model and documents), replayed as the Dart reference
 * (`consolidate_case_runner.dart`) replays it: every case against its
 * `expect` (compact JSON, key order included), every finding code covered,
 * and the log — `golden/consolidate/c.log` — against the committed file and
 * byte for byte against `golden/consolidate/dart.log`.
 *
 * `UPDATE_CONSOLIDATE=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`. */

#include "spec_consolidate.h"

static char *cns_run_case(const SomJson *c, RelCtx *ctx) {
  const SomJson *rs = som_json_get(c, "releases");
  size_t n = som_json_array_len(rs);
  SpecDocument **docs = calloc(2 * n + 1, sizeof(SpecDocument *));
  SpecDocumentSet *sets = calloc(n + 1, sizeof(SpecDocumentSet));
  SpecRelease *releases = calloc(n + 1, sizeof(SpecRelease));
  const SpecRelease **ptrs = calloc(n + 1, sizeof(SpecRelease *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *r = som_json_array_at(rs, i);
    SomJson *spec = cj_parse("{}");
    som_json_object_put(spec, "file",
                        som_json_new_str("release/release.prm.tomspecs.yaml"));
    const SomJson *edits = som_json_get(r, "edits");
    som_json_object_put(spec, "edits",
                        edits != NULL ? som_json_clone(edits)
                                      : som_json_new_array());
    docs[2 * i] = rlf_load(ctx, spec);
    som_json_free(spec);
    docs[2 * i + 1] = rel_load(ctx, "release/release.sbp.tomspecs.yaml");
    SpecNamedDocument named[2] = {
        {som_json_str_or(r, "name"), docs[2 * i]},
        {"release.sbp.tomspecs.yaml", docs[2 * i + 1]}};
    SpecDocumentSetError e;
    spec_document_set_error_init(&e);
    if (!spec_document_set_new(ctx->model, named, 2, &sets[i], &e) ||
        !spec_release_read(&sets[i], &releases[i])) {
      fprintf(stderr, "a release without a PRM\n");
      exit(3);
    }
    spec_document_set_error_free(&e);
    ptrs[i] = &releases[i];
  }
  SpecConsolidation out;
  spec_consolidate(ptrs, n, &out);
  char *json = spec_consolidation_to_json(&out);
  spec_consolidation_free(&out);
  for (size_t i = 0; i < n; i++) {
    spec_release_free(&releases[i]);
    spec_document_set_free(&sets[i]);
    rel_doc_free(docs[2 * i]);
    rel_doc_free(docs[2 * i + 1]);
  }
  free(docs);
  free(sets);
  free(releases);
  free(ptrs);
  return json;
}

/* `-` for an empty list, else its items joined with `,`; appended. */
static void cns_ids(SomBuf *b, const SomJson *v) {
  if (som_json_array_len(v) == 0) {
    som_buf_putc(b, '-');
    return;
  }
  for (size_t i = 0; i < som_json_array_len(v); i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    cj_dart_into(b, som_json_array_at(v, i));
  }
}

static void cns_tab(SomBuf *b) { som_buf_putc(b, '\t'); }

static char *cns_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM consolidation \xE2\x80\x94 "
                   "corpus/consolidate_cases.json.\n");
  som_buf_puts(&b, "# Dart and TypeScript must emit byte-identical output.\n");
  som_buf_puts(&b, "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *e = expects[i];
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    cns_tab(&b);
    som_buf_puts(&b, som_json_str_or(som_json_array_at(cases, i), "name"));
    som_buf_puts(&b, "\nMAJOR\t");
    cj_opt_into(&b, som_json_get(e, "product"));
    cns_tab(&b);
    cj_opt_into(&b, som_json_get(e, "major"));
    som_buf_puts(&b, "\nRELEASES\t");
    cns_ids(&b, som_json_get(e, "releases"));
    som_buf_puts(&b, "\nLEFTOUT\t");
    cns_ids(&b, som_json_get(e, "leftOut"));
    som_buf_putc(&b, '\n');
    const char *tags[][2] = {{"FEATURE", "features"},
                             {"REQUIREMENT", "requirements"},
                             {"STAGE", "stages"}};
    for (size_t t = 0; t < 3; t++) {
      const SomJson *l = som_json_get(e, tags[t][1]);
      for (size_t k = 0; k < som_json_array_len(l); k++) {
        const SomJson *x = som_json_array_at(l, k);
        som_buf_puts(&b, tags[t][0]);
        cns_tab(&b);
        cj_dart_into(&b, som_json_get(x, "id"));
        cns_tab(&b);
        cj_opt_into(&b, som_json_get(x, "deliveredBy"));
        cns_tab(&b);
        cns_ids(&b, som_json_get(x, "deliveredIn"));
        cns_tab(&b);
        cns_ids(&b, som_json_get(x, "switchedOffIn"));
        cns_tab(&b);
        cj_dart_into(&b, som_json_get(x, "planned"));
        som_buf_putc(&b, '\n');
      }
    }
    const SomJson *items = som_json_get(e, "items");
    for (size_t k = 0; k < som_json_array_len(items); k++) {
      const SomJson *x = som_json_array_at(items, k);
      som_buf_puts(&b, "ITEM\t");
      cj_dart_into(&b, som_json_get(x, "item"));
      cns_tab(&b);
      cj_opt_into(&b, som_json_get(x, "status"));
      cns_tab(&b);
      cj_opt_into(&b, som_json_get(x, "replaces"));
      cns_tab(&b);
      cns_ids(&b, som_json_get(x, "deliveredIn"));
      cns_tab(&b);
      cns_ids(&b, som_json_get(x, "lines"));
      cns_tab(&b);
      cns_ids(&b, som_json_get(x, "replayedBy"));
      som_buf_putc(&b, '\n');
    }
    const SomJson *nd = som_json_get(e, "notDelivered");
    const SomJson *ni = som_json_get(nd, "items");
    for (size_t k = 0; k < som_json_array_len(ni); k++) {
      const SomJson *x = som_json_array_at(ni, k);
      som_buf_puts(&b, "NOTITEM\t");
      cj_dart_into(&b, som_json_get(x, "item"));
      cns_tab(&b);
      cj_opt_into(&b, som_json_get(x, "status"));
      cns_tab(&b);
      cj_dart_into(&b, som_json_get(x, "recorded"));
      som_buf_putc(&b, '\n');
    }
    const SomJson *ns = som_json_get(nd, "switchedOff");
    for (size_t k = 0; k < som_json_array_len(ns); k++) {
      const SomJson *x = som_json_array_at(ns, k);
      som_buf_puts(&b, "NOTFEATURE\t");
      cj_dart_into(&b, som_json_get(x, "feature"));
      cns_tab(&b);
      cj_dart_into(&b, som_json_get(x, "release"));
      cns_tab(&b);
      cj_opt_into(&b, som_json_get(x, "dependency"));
      som_buf_putc(&b, '\n');
    }
    const SomJson *st = som_json_get(nd, "stages");
    for (size_t k = 0; k < som_json_array_len(st); k++) {
      som_buf_puts(&b, "NOTSTAGE\t");
      cj_dart_into(&b, som_json_array_at(st, k));
      som_buf_putc(&b, '\n');
    }
    const SomJson *op = som_json_get(e, "openDependencyChanges");
    for (size_t k = 0; k < som_json_array_len(op); k++) {
      const SomJson *x = som_json_array_at(op, k);
      som_buf_puts(&b, "OPEN\t");
      cj_dart_into(&b, som_json_get(x, "release"));
      cns_tab(&b);
      cj_dart_into(&b, som_json_get(x, "id"));
      cns_tab(&b);
      cj_opt_into(&b, som_json_get(x, "status"));
      cns_tab(&b);
      cj_opt_into(&b, som_json_get(x, "title"));
      som_buf_putc(&b, '\n');
    }
    const SomJson *fs = som_json_get(e, "findings");
    for (size_t k = 0; k < som_json_array_len(fs); k++) {
      const SomJson *x = som_json_array_at(fs, k);
      som_buf_puts(&b, "FINDING\t");
      cj_dart_into(&b, som_json_get(x, "code"));
      cns_tab(&b);
      cj_dart_into(&b, som_json_get(x, "release"));
      cns_tab(&b);
      cj_opt_into(&b, som_json_get(x, "concerns"));
      cns_tab(&b);
      SomBuf t;
      som_buf_init(&t);
      cj_dart_into(&t, som_json_get(x, "message"));
      char *s = som_buf_take(&t);
      cj_esc_into(&b, s);
      free(s);
      som_buf_putc(&b, '\n');
    }
  }
  return som_buf_take(&b);
}

static void test_consolidate(Checker *c) {
  SomJson *data = read_json("consolidate_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.tree_types);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **expects = calloc(n + 1, sizeof(SomJson *));
  SomStrList codes;
  som_strlist_init(&codes);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "consolidate.%s",
             som_json_str_or(kase, "name"));
    expects[i] = cj_expect(c, name, kase, cns_run_case(kase, &ctx), 1);
    const SomJson *fs = som_json_get(som_json_get(kase, "expect"), "findings");
    for (size_t k = 0; k < som_json_array_len(fs); k++) {
      const char *code = som_json_str_or(som_json_array_at(fs, k), "code");
      if (!som_strlist_contains(&codes, code))
        som_strlist_push_copy(&codes, code);
    }
  }
  int all = codes.len == SPEC_CONSOLIDATION_FINDING_CODE_COUNT;
  for (int k = 0; k < SPEC_CONSOLIDATION_FINDING_CODE_COUNT; k++)
    all &= som_strlist_contains(&codes, spec_consolidation_finding_code_name(
                                            (SpecConsolidationFindingCode)k));
  char *joined = som_strlist_join(&codes, ", ");
  check(c, "consolidate.every finding code has a case", all, joined);
  free(joined);
  som_strlist_free(&codes);
  char *log = cns_log(cases, expects);
  const char *upd = getenv("UPDATE_CORPUS");
  cj_check_log(c, "consolidate", "consolidate", log,
               upd != NULL && strcmp(upd, "1") == 0 ? "UPDATE_CORPUS"
                                                    : "UPDATE_CONSOLIDATE");
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(expects[i]);
  free(expects);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
