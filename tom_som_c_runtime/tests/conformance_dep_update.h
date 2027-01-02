/* The dependency-update tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD; `tomspecs
 * :spec-dep-update`), included by tests/conformance.c after the
 * dependency-check tier: spec_plan_dependency_update and
 * spec_apply_dependency_update over `dep_update_cases.json` (model
 * `dep_update.meta.json`; documents the release tier's Blueprint,
 * `dep_update/dep_update.prm.tomspecs.yaml` and the dependency-check tier's
 * integration specification), replayed as the Dart reference
 * (`dep_update_case_runner.dart`) replays it: every case against its
 * `expect` (compact JSON, key order included), every provider kind filed and
 * every proposal kind proposed, and the log — `golden/dep_update/c.log` —
 * against the committed file and byte for byte against
 * `golden/dep_update/dart.log`.
 *
 * A case: `name`; `documents` and `edits`; `todos`; `options`
 * (`ownerQuest`, `prmSource`, `interfaceBodies`, `providerReleases`,
 * `phaseDates`, `integrationAt`, `gate`, `applied`, `rawDepch`); `expect`
 * `{refused}` or `{plan, depch}`.
 *
 * `UPDATE_DEP_UPDATE=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`. */

#include "spec_dep_update.h"

#define DPU_PRM "dep_update.prm.tomspecs.yaml"
#define DPU_IIS "dep_check.iis.tomspecs.yaml"
#define DPU_DEPCH "PRM/dependencyChanges/content"

/* The string map of the options at `key` (borrowed from `o`). */
static SpecDepUpdatePair *dpu_pairs(const SomJson *o, const char *key,
                                    size_t *len) {
  const SomJson *m = som_json_get(o, key);
  size_t n = m != NULL && m->type == SOM_JSON_OBJECT ? m->as.object.len : 0;
  SpecDepUpdatePair *out = calloc(n + 1, sizeof(SpecDepUpdatePair));
  for (size_t i = 0; i < n; i++) {
    out[i].key = m->as.object.members[i].key;
    out[i].value = som_json_as_str(m->as.object.members[i].value);
  }
  *len = n;
  return out;
}

static SpecDocument *dpu_doc(const RelDocs *docs, const char *name) {
  for (size_t k = 0; k < docs->names.len; k++) {
    if (strcmp(docs->names.items[k], name) == 0)
      return docs->docs[k];
  }
  return NULL;
}

static char *dpu_run_case(const SomJson *c, RelCtx *ctx) {
  SomStrList files;
  cj_str_list(som_json_get(c, "documents"), &files);
  RelDocs docs;
  rel_documents(ctx, &files, som_json_get(c, "edits"), NULL, &docs);
  som_strlist_free(&files);
  const SomJson *o = som_json_get(c, "options");
  /* A block a person edited that no longer reads: stored as written, past
   * the checks setContent makes (the Markdown reader keeps such a block). */
  const char *raw = cj_str_at(o, "rawDepch");
  SpecDocument *prm = dpu_doc(&docs, DPU_PRM);
  if (raw != NULL)
    spec_document_set_content_raw(prm, DPU_DEPCH, raw);
  SpecDocumentSet set;
  SpecDocumentSetError err;
  spec_document_set_error_init(&err);
  if (!rel_set_of(ctx, &docs, 0, &set, &err)) {
    fprintf(stderr, "dep_update: the documents do not form a set\n");
    exit(3);
  }
  spec_document_set_error_free(&err);
  SpecRelease release;
  if (!spec_release_read(&set, &release)) {
    fprintf(stderr, "dep_update: a set without a PRM\n");
    exit(3);
  }

  const SomJson *ia = som_json_get(o, "integrationAt");
  size_t na = ia != NULL && ia->type == SOM_JSON_OBJECT ? ia->as.object.len : 0;
  RelDocs *at_docs = calloc(na + 1, sizeof(RelDocs));
  SpecDepIntegrationAt *at = calloc(na + 1, sizeof(SpecDepIntegrationAt));
  for (size_t i = 0; i < na; i++) {
    const SomJson *side = ia->as.object.members[i].value;
    SomStrList sf;
    cj_str_list(som_json_get(side, "documents"), &sf);
    rel_documents(ctx, &sf, som_json_get(side, "edits"), NULL, &at_docs[i]);
    som_strlist_free(&sf);
    at[i].commit = ia->as.object.members[i].key;
    at[i].document = dpu_doc(&at_docs[i], DPU_IIS);
  }

  const SomJson *ts = som_json_get(c, "todos");
  size_t nt = som_json_array_len(ts);
  SpecDepTodo *todos = calloc(nt + 1, sizeof(SpecDepTodo));
  for (size_t i = 0; i < nt; i++)
    spec_dep_todo_from_json(som_json_array_at(ts, i), &todos[i]);

  SpecDepUpdateOptions opts;
  memset(&opts, 0, sizeof opts);
  opts.owner_quest = som_json_str_or(o, "ownerQuest");
  opts.prm_source = som_json_str_or(o, "prmSource");
  SpecDepUpdatePair *bodies =
      dpu_pairs(o, "interfaceBodies", &opts.interface_bodies_len);
  SpecDepUpdatePair *providers =
      dpu_pairs(o, "providerReleases", &opts.provider_releases_len);
  SpecDepUpdatePair *phases = dpu_pairs(o, "phaseDates", &opts.phase_dates_len);
  opts.interface_bodies = bodies;
  opts.provider_releases = providers;
  opts.phase_dates = phases;
  opts.check.gate = cj_str_at(o, "gate");
  opts.check.integration_at = at;
  opts.check.integration_at_len = na;

  SpecDepUpdateResult result;
  SpecDepUpdateRefusal refusal;
  const SomJson *applied = som_json_get(o, "applied");
  int ok = applied != NULL && applied->type == SOM_JSON_OBJECT
               ? spec_apply_dependency_update(&release, applied, todos, nt,
                                              &opts, &result, &refusal)
               : spec_plan_dependency_update(&release, todos, nt, &opts,
                                             &result, &refusal);
  SomBuf b;
  som_buf_init(&b);
  if (!ok) {
    som_buf_puts(&b, "{\"refused\":{\"code\":");
    char *code = som_json_encode_str(refusal.code);
    som_buf_puts(&b, code);
    free(code);
    som_buf_puts(&b, "}}");
  } else {
    SpecEmbeddedError werr;
    spec_embedded_error_init(&werr);
    spec_dep_update_result_write_to(&result, prm, ctx->model, NULL, &werr);
    spec_embedded_error_free(&werr);
    som_buf_puts(&b, "{\"plan\":");
    char *plan = spec_dep_update_plan_to_json(&result.plan);
    som_buf_puts(&b, plan);
    free(plan);
    som_buf_puts(&b, ",\"depch\":");
    const char *depch =
        spec_document_content(prm, release.dependency_changes_path);
    char *text =
        depch == NULL ? som_strdup("null") : som_json_encode_str(depch);
    som_buf_puts(&b, text);
    free(text);
    som_buf_putc(&b, '}');
    spec_dep_update_result_free(&result);
  }
  spec_dep_update_refusal_free(&refusal);
  free(bodies);
  free(providers);
  free(phases);
  for (size_t i = 0; i < nt; i++)
    spec_dep_todo_free(&todos[i]);
  free(todos);
  for (size_t i = 0; i < na; i++)
    rel_docs_free(&at_docs[i]);
  free(at_docs);
  free(at);
  spec_release_free(&release);
  spec_document_set_free(&set);
  rel_docs_free(&docs);
  return som_buf_take(&b);
}

/* The length of `s` in UTF-16 code units, as Dart's `String.length`. */
static size_t dpu_utf16_len(const char *s) {
  size_t n = 0;
  for (const unsigned char *p = (const unsigned char *)s; *p != '\0'; p++) {
    if ((*p & 0xC0) == 0x80)
      continue;
    n += *p >= 0xF0 ? 2 : 1;
  }
  return n;
}

/* A plan entry as the log writes it: a body by its length. Owned. */
static SomJson *dpu_short(const SomJson *v) {
  if (v == NULL)
    return som_json_new_null();
  if (v->type == SOM_JSON_OBJECT) {
    SomJson *out = som_json_new_object();
    for (size_t i = 0; i < v->as.object.len; i++) {
      const char *k = v->as.object.members[i].key;
      const SomJson *x = v->as.object.members[i].value;
      int body = strcmp(k, "body") == 0 || strcmp(k, "ours") == 0 ||
                 strcmp(k, "theirs") == 0;
      if (body && x != NULL && x->type == SOM_JSON_STR) {
        char tag[64];
        snprintf(tag, sizeof tag, "<%zu chars>", dpu_utf16_len(x->as.str));
        som_json_object_put(out, k, som_json_new_str(tag));
      } else {
        som_json_object_put(out, k, body ? som_json_clone(x) : dpu_short(x));
      }
    }
    return out;
  }
  if (v->type == SOM_JSON_ARRAY) {
    SomJson *out = som_json_new_array();
    for (size_t i = 0; i < v->as.array.len; i++)
      som_json_array_push(out, dpu_short(v->as.array.items[i]));
    return out;
  }
  return som_json_clone(v);
}

/* `\`, line feed and tab escaped, appended. */
static void dpu_esc(SomBuf *b, const char *s) {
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

static void dpu_dash(SomBuf *b, const SomJson *v) {
  if (cj_is_null(v))
    som_buf_putc(b, '-');
  else
    cj_dart_into(b, v);
}

static char *dpu_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM dependency update \xE2\x80\x94 "
                   "corpus/dep_update_cases.json.\n");
  som_buf_puts(&b, "# Dart and TypeScript must emit byte-identical output.\n");
  som_buf_puts(&b, "FORMAT\t1\n");
  static const char *const tags[][2] = {{"C", "create"},   {"U", "update"},
                                        {"P", "place"},    {"PR", "proposals"},
                                        {"M", "messages"}, {"W", "prmWrites"}};
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(som_json_array_at(cases, i), "name"));
    som_buf_putc(&b, '\n');
    const SomJson *e = expects[i];
    const SomJson *refused = som_json_get(e, "refused");
    if (!cj_is_null(refused)) {
      som_buf_puts(&b, "REFUSED\t");
      som_buf_puts(&b, som_json_str_or(refused, "code"));
      som_buf_putc(&b, '\n');
      continue;
    }
    const SomJson *plan = som_json_get(e, "plan");
    for (size_t t = 0; t < 6; t++) {
      const SomJson *xs = som_json_get(plan, tags[t][1]);
      for (size_t k = 0; k < som_json_array_len(xs); k++) {
        som_buf_puts(&b, tags[t][0]);
        som_buf_putc(&b, '\t');
        SomJson *s = dpu_short(som_json_array_at(xs, k));
        cj_text_into(&b, s);
        som_json_free(s);
        som_buf_putc(&b, '\n');
      }
    }
    const SomJson *fs = som_json_get(som_json_get(plan, "check"), "findings");
    for (size_t k = 0; k < som_json_array_len(fs); k++) {
      const SomJson *f = som_json_array_at(fs, k);
      som_buf_puts(&b, "F\t");
      som_buf_puts(&b, som_json_str_or(f, "code"));
      const char *keys[] = {"entry", "todo", "side"};
      for (size_t x = 0; x < 3; x++) {
        som_buf_putc(&b, '\t');
        dpu_dash(&b, som_json_get(f, keys[x]));
      }
      som_buf_putc(&b, '\n');
    }
    som_buf_puts(&b, "D\t");
    cj_text_into(&b, som_json_get(plan, "derived"));
    som_buf_puts(&b, "\nT\t");
    const SomJson *depch = som_json_get(e, "depch");
    if (!cj_is_null(depch)) {
      SomBuf t;
      som_buf_init(&t);
      cj_dart_into(&t, depch);
      char *text = som_buf_take(&t);
      dpu_esc(&b, text);
      free(text);
    }
    som_buf_putc(&b, '\n');
  }
  return som_buf_take(&b);
}

static void test_dep_update(Checker *c) {
  SomJson *data = read_json("dep_update_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.tree_types);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **expects = calloc(n + 1, sizeof(SomJson *));
  SomStrList roles, kinds;
  som_strlist_init(&roles);
  som_strlist_init(&kinds);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "dep_update.%s", som_json_str_or(kase, "name"));
    expects[i] = cj_expect(c, name, kase, dpu_run_case(kase, &ctx), 1);
    const SomJson *plan = som_json_get(som_json_get(kase, "expect"), "plan");
    const SomJson *cs = som_json_get(plan, "create");
    for (size_t k = 0; k < som_json_array_len(cs); k++) {
      const char *r = som_json_str_or(som_json_array_at(cs, k), "role");
      if (!som_strlist_contains(&roles, r))
        som_strlist_push_copy(&roles, r);
    }
    const SomJson *ps = som_json_get(plan, "proposals");
    for (size_t k = 0; k < som_json_array_len(ps); k++) {
      const char *r = som_json_str_or(som_json_array_at(ps, k), "kind");
      if (!som_strlist_contains(&kinds, r))
        som_strlist_push_copy(&kinds, r);
    }
  }
  static const char *const want_roles[] = {
      "candidate", "group",       "change", "pullRequest",
      "recheck",   "negotiation", "watch",  "request"};
  int all = 1;
  SomStrList missing;
  som_strlist_init(&missing);
  for (size_t k = 0; k < 8; k++) {
    if (!som_strlist_contains(&roles, want_roles[k])) {
      all = 0;
      som_strlist_push_copy(&missing, want_roles[k]);
    }
  }
  char *joined = som_strlist_join(&missing, ", ");
  check(c, "dep_update.every provider kind is filed", all, joined);
  free(joined);
  som_strlist_free(&missing);
  all = 1;
  som_strlist_init(&missing);
  for (int k = 0; k < SPEC_DEP_PROPOSAL_KIND_COUNT; k++) {
    const char *kind = spec_dep_proposal_kind_name((SpecDepProposalKind)k);
    if (!som_strlist_contains(&kinds, kind)) {
      all = 0;
      som_strlist_push_copy(&missing, kind);
    }
  }
  joined = som_strlist_join(&missing, ", ");
  check(c, "dep_update.every proposal kind is proposed", all, joined);
  free(joined);
  som_strlist_free(&missing);
  som_strlist_free(&roles);
  som_strlist_free(&kinds);
  char *log = dpu_log(cases, expects);
  const char *upd = getenv("UPDATE_CORPUS");
  cj_check_log(c, "dep_update", "dep_update", log,
               upd != NULL && strcmp(upd, "1") == 0 ? "UPDATE_CORPUS"
                                                    : "UPDATE_DEP_UPDATE");
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(expects[i]);
  free(expects);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
