/* The replay tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-PAR-REP): spec_replay, spec_owe_replay and spec_owed_replay_states,
 * included by tests/conformance.c. The case file `replay_cases.json` (over
 * the release tier's model and documents) is built by the Dart reference
 * (`replay_case_runner.dart`) and replayed as it replays it: every case's
 * outcome against its `expect` (compact JSON, key order included); every
 * refusal code has a case, one case answers `alreadyOwed`, and the `states`
 * cases hold a settled and an open debt; the log — `golden/replay/c.log` —
 * against the committed file and byte for byte against `dart.log`.
 * `UPDATE_REPLAY=1` (or `UPDATE_CORPUS=1`) rewrites `c.log` from the
 * outcomes.
 *
 * Uses the helpers of conformance_release.h (RelCtx). */

#include "spec_replay.h"

/* The document `d` (`{name, file, edits}`) of a case, read and edited; a
 * `null` file is an empty document (heap). */
static SpecDocument *rp_load(RelCtx *ctx, const SomJson *d) {
  const char *file = cj_str_at(d, "file");
  SpecDocument *doc;
  if (file == NULL) {
    doc = malloc(sizeof *doc);
    spec_document_init(doc);
  } else {
    doc = rel_load(ctx, file);
  }
  const SomJson *edits = som_json_get(d, "edits");
  for (size_t i = 0; i < som_json_array_len(edits); i++) {
    const SomJson *e = som_json_array_at(edits, i);
    const char *p = som_json_str_or(e, "path");
    const char *op = som_json_str_or(e, "op");
    if (strcmp(op, "formField") == 0) {
      spec_document_set_form_field(doc, p, som_json_str_or(e, "field"),
                                   som_json_str_or(e, "value"));
    } else if (strcmp(op, "embedded") == 0) {
      spec_set_embedded(doc, p, som_json_get(e, "value"), ctx->model, NULL,
                        NULL);
    } else if (strcmp(op, "raw") == 0) {
      spec_document_set_content_raw(doc, p, som_json_str_or(e, "value"));
    } else if (strcmp(op, "changes") == 0) {
      SomStrList v;
      cj_str_list(som_json_get(e, "value"), &v);
      spec_document_set_changes(doc, p, &v);
      som_strlist_free(&v);
    } else if (strcmp(op, "clear") == 0) {
      spec_document_remove_values_under(doc, p);
    } else if (strcmp(op, "addItem") == 0) {
      free(spec_document_add_list_item_with_section_id(
          doc, p, som_json_str_or(e, "sectionId"), NULL));
    } else {
      fprintf(stderr, "unknown edit %s\n", op);
      exit(3);
    }
  }
  return doc;
}

/* The YAML of a document of the release model. Owned. */
static char *rp_yaml(RelCtx *ctx, const SpecDocument *doc) {
  for (size_t r = 0; r < ctx->model->roots_len; r++) {
    const SpecRoot *root = &ctx->model->roots[r];
    if (root->section_id != NULL &&
        spec_document_has_values_under(doc, root->section_id))
      return rel_encode(doc, rel_tree(ctx, root->type));
  }
  fprintf(stderr, "a document without a root\n");
  exit(3);
}

/* A release read from a set of the one document `d` (its set kept in
 * `*set`, heap). */
typedef struct {
  SpecDocument *doc;
  SpecDocumentSet set;
  SpecRelease release;
} RpRead;

static RpRead *rp_read(RelCtx *ctx, const SomJson *d) {
  RpRead *r = calloc(1, sizeof *r);
  r->doc = rp_load(ctx, d);
  SpecNamedDocument named = {som_json_str_or(d, "name"), r->doc};
  SpecDocumentSetError err;
  spec_document_set_error_init(&err);
  if (!spec_document_set_new(ctx->model, &named, 1, &r->set, &err) ||
      !spec_release_read(&r->set, &r->release)) {
    fprintf(stderr, "a release without a PRM\n");
    exit(3);
  }
  spec_document_set_error_free(&err);
  return r;
}

static void rp_read_free(RpRead *r) {
  spec_release_free(&r->release);
  spec_document_set_free(&r->set);
  tw_free_document(r->doc);
  free(r);
}

static char *rp_refused(char *refusal_json, const char *source) {
  SomJson *r = cj_parse(refusal_json);
  free(refusal_json);
  CjOut o, x;
  cj_obj(&x);
  cj_put(&x, "source", cj_str(source));
  cj_put(&x, "code", cj_text(som_json_get(r, "code")));
  cj_put(&x, "concerns", cj_text(som_json_get(r, "concerns")));
  cj_put(&x, "message", cj_text(som_json_get(r, "message")));
  som_json_free(r);
  cj_obj(&o);
  cj_put(&o, "refused", cj_take(&x));
  cj_put(&o, "result", som_strdup("null"));
  cj_put(&o, "prm", som_strdup("null"));
  return cj_take(&o);
}

static char *rp_run_case(const SomJson *c, RelCtx *ctx) {
  const char *kind = som_json_str_or(c, "kind");
  if (strcmp(kind, "replay") == 0) {
    const SomJson *request = som_json_get(c, "request");
    const SomJson *onto = som_json_get(c, "onto");
    const SomJson *docs_json = som_json_get(onto, "documents");
    size_t nd = som_json_array_len(docs_json);
    SpecDocument **docs = calloc(nd + 1, sizeof *docs);
    SpecNamedDocument *named = calloc(nd + 1, sizeof *named);
    for (size_t i = 0; i < nd; i++) {
      const SomJson *d = som_json_array_at(docs_json, i);
      docs[i] = rp_load(ctx, d);
      named[i].name = som_json_str_or(d, "name");
      named[i].document = docs[i];
    }
    SpecDocument *onto_prm = rp_load(ctx, som_json_get(onto, "prm"));
    SpecReleaseFolderBase base = {
        named, nd, som_json_str_or(som_json_get(onto, "prm"), "name"),
        onto_prm};
    SpecDocument *items = rp_load(ctx, som_json_get(c, "items"));
    const SomJson *rels = som_json_get(c, "releases");
    size_t nr = som_json_array_len(rels);
    RpRead **reads = calloc(nr + 1, sizeof *reads);
    const SpecRelease **releases = calloc(nr + 1, sizeof *releases);
    for (size_t i = 0; i < nr; i++) {
      reads[i] = rp_read(ctx, som_json_array_at(rels, i));
      releases[i] = &reads[i]->release;
    }
    const SomJson *select = som_json_get(request, "select");
    SomStrList sel;
    int has_select = select != NULL && select->type == SOM_JSON_ARRAY;
    if (has_select)
      cj_str_list(select, &sel);
    SpecReplayRequest rq;
    memset(&rq, 0, sizeof rq);
    rq.items = items;
    rq.onto = &base;
    rq.version = som_json_str_or(request, "version");
    rq.line = cj_str_at(request, "line");
    rq.select = has_select ? &sel : NULL;
    rq.releases = releases;
    rq.releases_len = nr;
    SpecReplayResult r;
    SpecReplayRefusal err;
    SpecReleaseFolderRefusal ferr;
    spec_replay_refusal_init(&err);
    spec_release_folder_refusal_init(&ferr);
    int which = 0;
    char *out;
    if (spec_replay(ctx->model, &rq, &r, &err, &ferr, &which)) {
      CjOut o;
      cj_obj(&o);
      cj_put(&o, "refused", som_strdup("null"));
      cj_put(&o, "result", spec_replay_result_to_json(&r));
      cj_put(&o, "prm", tw_str_owned(rp_yaml(ctx, r.folder.prm)));
      out = cj_take(&o);
      spec_replay_result_free(&r);
    } else if (which == 1) {
      out = rp_refused(spec_release_folder_refusal_to_json(&ferr), "folder");
    } else {
      out = rp_refused(spec_replay_refusal_to_json(&err), "replay");
    }
    spec_replay_refusal_free(&err);
    spec_release_folder_refusal_free(&ferr);
    if (has_select)
      som_strlist_free(&sel);
    for (size_t i = 0; i < nr; i++)
      rp_read_free(reads[i]);
    free(reads);
    free(releases);
    tw_free_document(items);
    tw_free_document(onto_prm);
    for (size_t i = 0; i < nd; i++)
      tw_free_document(docs[i]);
    free(docs);
    free(named);
    return out;
  }
  if (strcmp(kind, "owe") == 0) {
    SpecDocument *release = rp_load(ctx, som_json_get(c, "release"));
    SpecDocument *items = rp_load(ctx, som_json_get(c, "items"));
    SpecOweReplayResult r;
    SpecReplayRefusal err;
    spec_replay_refusal_init(&err);
    char *out;
    if (spec_owe_replay(ctx->model, release, items, cj_str_at(c, "date"), &r,
                        &err)) {
      CjOut o;
      cj_obj(&o);
      cj_put(&o, "refused", som_strdup("null"));
      cj_put(&o, "result", spec_owe_replay_result_to_json(&r));
      cj_put(&o, "prm",
             tw_str_owned(rp_yaml(ctx, r.prm != NULL ? r.prm : release)));
      out = cj_take(&o);
      spec_owe_replay_result_free(&r);
    } else {
      out = rp_refused(spec_replay_refusal_to_json(&err), "replay");
    }
    spec_replay_refusal_free(&err);
    tw_free_document(release);
    tw_free_document(items);
    return out;
  }
  if (strcmp(kind, "states") == 0) {
    RpRead *release = rp_read(ctx, som_json_get(c, "release"));
    const SomJson *product = som_json_get(c, "product");
    size_t np = som_json_array_len(product);
    RpRead **reads = calloc(np + 1, sizeof *reads);
    const SpecRelease **releases = calloc(np + 1, sizeof *releases);
    for (size_t i = 0; i < np; i++) {
      reads[i] = rp_read(ctx, som_json_array_at(product, i));
      releases[i] = &reads[i]->release;
    }
    SpecOwedReplayState *states;
    size_t n;
    spec_owed_replay_states(&release->release, releases, np, &states, &n);
    CjOut a, o;
    cj_arr(&a);
    for (size_t i = 0; i < n; i++)
      cj_push(&a, spec_owed_replay_state_to_json(&states[i]));
    spec_owed_replay_states_free(states, n);
    cj_obj(&o);
    cj_put(&o, "states", cj_take(&a));
    for (size_t i = 0; i < np; i++)
      rp_read_free(reads[i]);
    free(reads);
    free(releases);
    rp_read_free(release);
    return cj_take(&o);
  }
  fprintf(stderr, "unknown case kind %s\n", kind);
  exit(3);
}

/* The log of every case, as `replayLog` of the Dart runner writes it. Owned. */
static char *rp_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM replays — corpus/replay_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *c = som_json_array_at(cases, i);
    const SomJson *e = expects[i];
    const char *kind = som_json_str_or(c, "kind");
    char head[64];
    snprintf(head, sizeof head, "CASE\t%zu\t", i);
    som_buf_puts(&b, head);
    som_buf_puts(&b, kind);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(c, "name"));
    som_buf_putc(&b, '\n');
    if (strcmp(kind, "states") == 0) {
      const SomJson *states = som_json_get(e, "states");
      for (size_t k = 0; k < som_json_array_len(states); k++) {
        const SomJson *s = som_json_array_at(states, k);
        som_buf_puts(&b, "STATE\t");
        cj_opt_into(&b, som_json_get(som_json_get(s, "owed"), "version"));
        som_buf_putc(&b, '\t');
        cj_dart_into(&b, som_json_get(s, "settled"));
        som_buf_putc(&b, '\t');
        SomStrList by;
        cj_str_list(som_json_get(s, "settledBy"), &by);
        if (by.len == 0) {
          som_buf_putc(&b, '-');
        } else {
          char *j = som_strlist_join(&by, ",");
          cj_esc_into(&b, j);
          free(j);
        }
        som_strlist_free(&by);
        som_buf_putc(&b, '\n');
      }
      continue;
    }
    const SomJson *r = som_json_get(e, "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT) {
      som_buf_puts(&b, "REFUSED\t");
      cj_dart_into(&b, som_json_get(r, "source"));
      som_buf_putc(&b, '\t');
      cj_dart_into(&b, som_json_get(r, "code"));
      som_buf_putc(&b, '\t');
      cj_opt_into(&b, som_json_get(r, "concerns"));
      som_buf_putc(&b, '\t');
      cj_opt_into(&b, som_json_get(r, "message"));
      som_buf_putc(&b, '\n');
      continue;
    }
    char *res = cj_text(som_json_get(e, "result"));
    tw_line(&b, "RESULT", res);
    free(res);
    som_buf_puts(&b, "PRM\t");
    SomBuf t;
    som_buf_init(&t);
    cj_dart_into(&t, som_json_get(e, "prm"));
    char *v = som_buf_take(&t);
    cj_esc_into(&b, v);
    free(v);
    som_buf_putc(&b, '\n');
  }
  return som_buf_take(&b);
}

static void test_replay(Checker *c) {
  SomJson *data = read_json("replay_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.tree_types);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[1024];
    snprintf(name, sizeof name, "replay.%s", som_json_str_or(kase, "name"));
    outcomes[i] = cj_expect(c, name, kase, rp_run_case(kase, &ctx), 1);
  }
  /* Every refusal code has a case; alreadyOwed and settlement too. */
  int seen[SPEC_REPLAY_REFUSAL_CODES_COUNT] = {0};
  int already = 0, settled_true = 0, settled_false = 0;
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const SomJson *e = som_json_get(kase, "expect");
    const SomJson *r = som_json_get(e, "refused");
    const char *source = cj_str_at(r, "source");
    const char *code = cj_str_at(r, "code");
    if (source != NULL && strcmp(source, "replay") == 0 && code != NULL) {
      for (int k = 0; k < SPEC_REPLAY_REFUSAL_CODES_COUNT; k++)
        if (strcmp(code, spec_replay_refusal_code_name(k)) == 0)
          seen[k] = 1;
    }
    int b = 0;
    if (som_json_as_bool(som_json_get(som_json_get(e, "result"), "alreadyOwed"),
                         &b) &&
        b)
      already = 1;
    if (strcmp(som_json_str_or(kase, "kind"), "states") == 0) {
      const SomJson *states = som_json_get(e, "states");
      for (size_t k = 0; k < som_json_array_len(states); k++) {
        int s = 0;
        som_json_as_bool(som_json_get(som_json_array_at(states, k), "settled"),
                         &s);
        if (s)
          settled_true = 1;
        else
          settled_false = 1;
      }
    }
  }
  SomBuf missing;
  som_buf_init(&missing);
  for (int k = 0; k < SPEC_REPLAY_REFUSAL_CODES_COUNT; k++) {
    if (!seen[k]) {
      if (missing.len > 0)
        som_buf_puts(&missing, ", ");
      som_buf_puts(&missing, spec_replay_refusal_code_name(k));
    }
  }
  char *m = som_buf_take(&missing);
  char *detail = fmt("missing %s", m);
  check(c, "replay.every refusal code has a case", m[0] == '\0', detail);
  free(detail);
  free(m);
  check(c, "replay.an alreadyOwed case", already,
        "no case answers alreadyOwed");
  check(c, "replay.a settled and an open owed replay",
        settled_true && settled_false, "settled values missing");
  char *log = rp_log(cases, outcomes);
  cj_check_log(c, "replay", "replay", log, tw_update_flag("UPDATE_REPLAY"));
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(outcomes[i]);
  free(outcomes);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
