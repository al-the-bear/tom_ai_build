/* The dependency double-check tier of the conformance corpus
 * (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs
 * :spec-dep-check`), included by tests/conformance.c: spec_check_dependencies
 * over `dep_check_cases.json` (model `dep_check.meta.json`; documents the
 * release tier's Blueprint and `PRM` and
 * `dep_check/dep_check.iis.tomspecs.yaml`), replayed as the Dart reference
 * (`dep_check_case_runner.dart`) replays it: every case against its `expect`
 * (compact JSON, key order included), every finding code covered, and the log —
 * `golden/dep_check/c.log` — against the committed file and byte for byte
 * against `golden/dep_check/dart.log`.
 *
 * A case: `name`; `documents` and `edits` (as the release tier applies
 * them); `todos` (the todo snapshot); `options` (`unreadable`, `excused`,
 * `gate`, `prmFile`, `otherReleases` [{documents, edits}], `integrationAt`
 * {commit: {documents, edits}}); `expect` `{findings}`.
 *
 * `UPDATE_DEP_CHECK=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`. */

#include "spec_dep_check.h"

#define DPC_IIS "dep_check.iis.tomspecs.yaml"

/* A release read from a side `{documents, edits}`: its set and release. */
typedef struct {
  SpecDocumentSet set;
  SpecRelease release;
} DpcRelease;

static DpcRelease *dpc_read(RelCtx *ctx, const SomJson *side) {
  SomStrList files;
  cj_str_list(som_json_get(side, "documents"), &files);
  RelDocs docs;
  rel_documents(ctx, &files, som_json_get(side, "edits"), NULL, &docs);
  som_strlist_free(&files);
  DpcRelease *r = calloc(1, sizeof(DpcRelease));
  SpecDocumentSetError err;
  spec_document_set_error_init(&err);
  if (!rel_set_of(ctx, &docs, 1, &r->set, &err)) {
    fprintf(stderr, "dep_check: the documents do not form a set\n");
    exit(3);
  }
  spec_document_set_error_free(&err);
  rel_docs_free(&docs);
  if (!spec_release_read(&r->set, &r->release)) {
    fprintf(stderr, "dep_check: a set without a PRM\n");
    exit(3);
  }
  return r;
}

static void dpc_release_free(DpcRelease *r) {
  spec_release_free(&r->release);
  spec_document_set_free(&r->set);
  free(r);
}

static char *dpc_run_case(const SomJson *c, RelCtx *ctx) {
  DpcRelease *release = dpc_read(ctx, c);
  const SomJson *o = som_json_get(c, "options");

  const SomJson *ts = som_json_get(c, "todos");
  size_t nt = som_json_array_len(ts);
  SpecDepTodo *todos = calloc(nt + 1, sizeof(SpecDepTodo));
  for (size_t i = 0; i < nt; i++)
    spec_dep_todo_from_json(som_json_array_at(ts, i), &todos[i]);

  SomStrList unreadable, excused;
  cj_str_list(som_json_get(o, "unreadable"), &unreadable);
  cj_str_list(som_json_get(o, "excused"), &excused);

  const SomJson *os = som_json_get(o, "otherReleases");
  size_t no = som_json_array_len(os);
  DpcRelease **others = calloc(no + 1, sizeof(DpcRelease *));
  const SpecRelease **other_releases = calloc(no + 1, sizeof(SpecRelease *));
  for (size_t i = 0; i < no; i++) {
    others[i] = dpc_read(ctx, som_json_array_at(os, i));
    other_releases[i] = &others[i]->release;
  }

  const SomJson *ia = som_json_get(o, "integrationAt");
  size_t na = ia != NULL && ia->type == SOM_JSON_OBJECT ? ia->as.object.len : 0;
  RelDocs *at_docs = calloc(na + 1, sizeof(RelDocs));
  SpecDepIntegrationAt *at = calloc(na + 1, sizeof(SpecDepIntegrationAt));
  for (size_t i = 0; i < na; i++) {
    const SomJson *side = ia->as.object.members[i].value;
    SomStrList files;
    cj_str_list(som_json_get(side, "documents"), &files);
    rel_documents(ctx, &files, som_json_get(side, "edits"), NULL, &at_docs[i]);
    som_strlist_free(&files);
    at[i].commit = ia->as.object.members[i].key;
    for (size_t k = 0; k < at_docs[i].names.len; k++) {
      if (strcmp(at_docs[i].names.items[k], DPC_IIS) == 0)
        at[i].document = at_docs[i].docs[k];
    }
  }

  SpecDepCheckOptions opts;
  memset(&opts, 0, sizeof opts);
  opts.unreadable = (const char *const *)unreadable.items;
  opts.unreadable_len = unreadable.len;
  opts.other_releases = other_releases;
  opts.other_releases_len = no;
  opts.excused_entries = (const char *const *)excused.items;
  opts.excused_entries_len = excused.len;
  opts.gate = cj_str_at(o, "gate");
  opts.prm_file = cj_str_at(o, "prmFile");
  opts.integration_at = at;
  opts.integration_at_len = na;

  SpecDepCheckResult result;
  spec_check_dependencies(&release->release, todos, nt, &opts, &result);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"findings\":[");
  for (size_t i = 0; i < result.len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    char *f = spec_dep_check_finding_to_json(&result.findings[i]);
    som_buf_puts(&b, f);
    free(f);
  }
  som_buf_puts(&b, "]}");
  spec_dep_check_result_free(&result);

  for (size_t i = 0; i < na; i++)
    rel_docs_free(&at_docs[i]);
  free(at_docs);
  free(at);
  for (size_t i = 0; i < no; i++)
    dpc_release_free(others[i]);
  free(others);
  free(other_releases);
  som_strlist_free(&unreadable);
  som_strlist_free(&excused);
  for (size_t i = 0; i < nt; i++)
    spec_dep_todo_free(&todos[i]);
  free(todos);
  dpc_release_free(release);
  return som_buf_take(&b);
}

/* The text as the log writes it: `\`, line feed and tab escaped. */
static void dpc_esc(SomBuf *b, const char *s) {
  for (const char *p = s; *p != '\0'; p++) {
    if (*p == '\\')
      som_buf_puts(b, "\\\\");
    else if (*p == '\n')
      som_buf_puts(b, "\\n");
    else if (*p == '\t')
      som_buf_puts(b, "\\t");
    else
      som_buf_putc(b, *p);
  }
}

/* `-` for an absent value, else the value's text. */
static void dpc_dash(SomBuf *b, const SomJson *v) {
  if (cj_is_null(v))
    som_buf_putc(b, '-');
  else
    cj_dart_into(b, v);
}

static char *dpc_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM dependency double check \xE2\x80\x94 "
                   "corpus/dep_check_cases.json.\n");
  som_buf_puts(&b, "# Dart and TypeScript must emit byte-identical output.\n");
  som_buf_puts(&b, "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(som_json_array_at(cases, i), "name"));
    som_buf_putc(&b, '\n');
    const SomJson *fs = som_json_get(expects[i], "findings");
    for (size_t k = 0; k < som_json_array_len(fs); k++) {
      const SomJson *f = som_json_array_at(fs, k);
      som_buf_puts(&b, "F\t");
      som_buf_puts(&b, som_json_str_or(f, "code"));
      const char *keys[] = {"entry", "item", "todo", "side"};
      for (size_t x = 0; x < 4; x++) {
        som_buf_putc(&b, '\t');
        dpc_dash(&b, som_json_get(f, keys[x]));
      }
      som_buf_putc(&b, '\t');
      SomBuf t;
      som_buf_init(&t);
      cj_dart_into(&t, som_json_get(f, "detail"));
      char *detail = som_buf_take(&t);
      dpc_esc(&b, detail);
      free(detail);
      som_buf_putc(&b, '\n');
    }
    som_buf_puts(&b, "COUNT\t");
    som_buf_puti(&b, (long long)som_json_array_len(fs));
    som_buf_putc(&b, '\n');
  }
  return som_buf_take(&b);
}

static void test_dep_check(Checker *c) {
  SomJson *data = read_json("dep_check_cases.json");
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
    snprintf(name, sizeof name, "dep_check.%s", som_json_str_or(kase, "name"));
    expects[i] = cj_expect(c, name, kase, dpc_run_case(kase, &ctx), 1);
    const SomJson *fs = som_json_get(som_json_get(kase, "expect"), "findings");
    for (size_t k = 0; k < som_json_array_len(fs); k++) {
      const char *code = som_json_str_or(som_json_array_at(fs, k), "code");
      if (!som_strlist_contains(&codes, code))
        som_strlist_push_copy(&codes, code);
    }
  }
  int all = codes.len == SPEC_DEP_CHECK_CODE_COUNT;
  for (int k = 0; k < SPEC_DEP_CHECK_CODE_COUNT; k++)
    all &= som_strlist_contains(&codes,
                                spec_dep_check_code_name((SpecDepCheckCode)k));
  char *joined = som_strlist_join(&codes, ", ");
  check(c, "dep_check.every finding code has a case", all, joined);
  free(joined);
  som_strlist_free(&codes);
  char *log = dpc_log(cases, expects);
  const char *upd = getenv("UPDATE_CORPUS");
  cj_check_log(c, "dep_check", "dep_check", log,
               upd != NULL && strcmp(upd, "1") == 0 ? "UPDATE_CORPUS"
                                                    : "UPDATE_DEP_CHECK");
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(expects[i]);
  free(expects);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
