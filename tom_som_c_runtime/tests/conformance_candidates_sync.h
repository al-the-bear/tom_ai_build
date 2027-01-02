/* The candidates-sync tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
 * :spec-candidates-sync`), included by tests/conformance.c after the
 * dependency-update tier: spec_plan_candidates_sync over
 * `candidates_sync_cases.json` (model `candidates_sync.meta.json`; documents
 * under `candidates_sync/`: the Blueprint, the released `PRM` 1.0.0 and the
 * `PRM` 1.1.0 still in work), replayed as the Dart reference
 * (`candidates_sync_case_runner.dart`) replays it: every case against its
 * `expect` (compact JSON, key order included), and the log —
 * `golden/candidates_sync/c.log` — against the committed file and byte for
 * byte against `golden/candidates_sync/dart.log`.
 *
 * A case: `name`; `documents` and `edits` (the Blueprint); `releases`
 * [{documents, edits}]; `todos`; `options` (`quest`, `product`,
 * `blueprintSource`); `expect` `{plan}`.
 *
 * `UPDATE_CANDIDATES_SYNC=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`. */

#include "spec_candidates_sync.h"

#define CSY_SBP "candidates_sync.sbp.tomspecs.yaml"

static char *csy_run_case(const SomJson *c, RelCtx *ctx) {
  SomStrList files;
  cj_str_list(som_json_get(c, "documents"), &files);
  RelDocs docs;
  rel_documents(ctx, &files, som_json_get(c, "edits"), NULL, &docs);
  som_strlist_free(&files);
  const SpecDocument *sbp = NULL;
  for (size_t k = 0; k < docs.names.len; k++) {
    if (strcmp(docs.names.items[k], CSY_SBP) == 0)
      sbp = docs.docs[k];
  }
  if (sbp == NULL) {
    fprintf(stderr, "candidates_sync: a case without the Blueprint\n");
    exit(3);
  }

  const SomJson *rs = som_json_get(c, "releases");
  size_t nr = som_json_array_len(rs);
  DpcRelease **releases = calloc(nr + 1, sizeof(DpcRelease *));
  const SpecRelease **ptrs = calloc(nr + 1, sizeof(SpecRelease *));
  for (size_t i = 0; i < nr; i++) {
    releases[i] = dpc_read(ctx, som_json_array_at(rs, i));
    ptrs[i] = &releases[i]->release;
  }

  const SomJson *ts = som_json_get(c, "todos");
  size_t nt = som_json_array_len(ts);
  SpecDepTodo *todos = calloc(nt + 1, sizeof(SpecDepTodo));
  for (size_t i = 0; i < nt; i++)
    spec_dep_todo_from_json(som_json_array_at(ts, i), &todos[i]);

  const SomJson *o = som_json_get(c, "options");
  SpecCandidatesSyncOptions opts;
  memset(&opts, 0, sizeof opts);
  opts.quest = som_json_str_or(o, "quest");
  opts.product = som_json_str_or(o, "product");
  opts.blueprint_source = som_json_str_or(o, "blueprintSource");
  opts.releases = ptrs;
  opts.releases_len = nr;
  opts.todos = todos;
  opts.todos_len = nt;
  SpecCandidatesSyncPlan plan;
  spec_plan_candidates_sync(sbp, ctx->model, &opts, &plan);

  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"plan\":");
  char *json = spec_candidates_sync_plan_to_json(&plan);
  som_buf_puts(&b, json);
  free(json);
  som_buf_putc(&b, '}');
  spec_candidates_sync_plan_free(&plan);

  for (size_t i = 0; i < nt; i++)
    spec_dep_todo_free(&todos[i]);
  free(todos);
  for (size_t i = 0; i < nr; i++)
    dpc_release_free(releases[i]);
  free(releases);
  free(ptrs);
  rel_docs_free(&docs);
  return som_buf_take(&b);
}

static char *csy_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM candidates sync \xE2\x80\x94 "
                   "corpus/candidates_sync_cases.json.\n");
  som_buf_puts(&b, "# Dart and TypeScript must emit byte-identical output.\n");
  som_buf_puts(&b, "FORMAT\t1\n");
  static const char *const tags[][2] = {
      {"G", "ensureGroups"}, {"C", "create"}, {"U", "update"},
      {"MV", "move"},        {"X", "cancel"}, {"F", "findings"}};
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(som_json_array_at(cases, i), "name"));
    som_buf_putc(&b, '\n');
    const SomJson *plan = som_json_get(expects[i], "plan");
    SomStrList releases;
    cj_str_list(som_json_get(plan, "releases"), &releases);
    char *joined = som_strlist_join(&releases, ",");
    som_buf_puts(&b, "R\t");
    som_buf_puts(&b, joined);
    free(joined);
    som_strlist_free(&releases);
    som_buf_putc(&b, '\t');
    const SomJson *group = som_json_get(plan, "candidatesGroup");
    if (cj_is_null(group))
      som_buf_putc(&b, '-');
    else
      cj_dart_into(&b, group);
    som_buf_putc(&b, '\n');
    for (size_t t = 0; t < 6; t++) {
      const SomJson *xs = som_json_get(plan, tags[t][1]);
      for (size_t k = 0; k < som_json_array_len(xs); k++) {
        som_buf_puts(&b, tags[t][0]);
        som_buf_putc(&b, '\t');
        cj_text_into(&b, som_json_array_at(xs, k));
        som_buf_putc(&b, '\n');
      }
    }
  }
  return som_buf_take(&b);
}

static void test_candidates_sync(Checker *c) {
  SomJson *data = read_json("candidates_sync_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.tree_types);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **expects = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "candidates_sync.%s",
             som_json_str_or(kase, "name"));
    expects[i] = cj_expect(c, name, kase, csy_run_case(kase, &ctx), 1);
  }
  char *log = csy_log(cases, expects);
  const char *upd = getenv("UPDATE_CORPUS");
  cj_check_log(c, "candidates_sync", "candidates_sync", log,
               upd != NULL && strcmp(upd, "1") == 0 ? "UPDATE_CORPUS"
                                                    : "UPDATE_CANDIDATES_SYNC");
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(expects[i]);
  free(expects);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
