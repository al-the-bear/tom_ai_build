/* The release-views tier of the conformance corpus, included by
 * tests/conformance.c: `spec_release_view_build` (the view filter over feature
 * membership) and `spec_trace` (the trace and its strip) over
 * `release_views_cases.json` (its own model and document), replayed as the
 * Dart reference (`release_views_case_runner.dart`) replays it — every case
 * against its `expect` (compact JSON, key order included), every view state
 * and trace state covered, and the log against `golden/release_views/c.log`
 * and byte for byte against `dart.log`. `UPDATE_RELEASE_VIEWS=1` (or
 * `UPDATE_CORPUS=1`) rewrites `c.log`. */

#include "spec_release_views.h"

/* The items `doc` keeps, in path order, with their headlines. */
static SomJson *rv_kept(const SpecDocument *doc) {
  SomJson *a = som_json_new_array();
  SomStrList lists;
  spec_document_list_paths(doc, &lists);
  for (size_t l = 0; l < lists.len; l++) {
    const SomStrList *items = spec_document_list_items(doc, lists.items[l]);
    for (size_t i = 0; items != NULL && i < items->len; i++) {
      SomJson *o = som_json_new_object();
      som_json_object_put(o, "path", som_json_new_str(items->items[i]));
      char *id = spec_item_id_of(doc, items->items[i]);
      som_json_object_put(o, "id", som_json_new_str(id));
      free(id);
      const char *h = spec_document_headline(doc, items->items[i]);
      som_json_object_put(
          o, "headline", h == NULL ? som_json_new_null() : som_json_new_str(h));
      som_json_array_push(a, o);
    }
  }
  som_strlist_free(&lists);
  return a;
}

static int rv_given(const SomJson *v) {
  return v != NULL && v->type != SOM_JSON_NULL;
}

static char *release_views_case(RelCtx *ctx, const SomJson *kase,
                                const char *file) {
  char *text = read_corpus(file);
  char *err = NULL;
  SpecDocument *doc = spec_document_from_yaml(
      text, rel_tree(ctx, "D00SolutionBlueprint"), &err);
  free(text);
  if (doc == NULL) {
    fprintf(stderr, "%s: %s\n", file, err ? err : "");
    exit(3);
  }
  SpecNamedDocument named = {"release_views.sbp.tomspecs.yaml", doc};
  SomJson *o;
  if (strcmp(som_json_str_or(kase, "kind"), "view") == 0) {
    SomStrList features;
    cj_str_list(som_json_get(kase, "features"), &features);
    SpecReleaseViewLater later = SPEC_RELEASE_VIEW_LATER_MARKED;
    spec_release_view_later_from_name(som_json_str_or(kase, "later"), &later);
    SpecReleaseView v;
    spec_release_view_build(&named, 1, &features, later,
                            cj_str_at(kase, "path"), &v);
    o = spec_release_view_to_json(&v);
    SomJson *documents = som_json_new_object();
    for (size_t i = 0; i < v.names.len; i++)
      som_json_object_put(documents, v.names.items[i], rv_kept(v.documents[i]));
    som_json_object_put(o, "documents", documents);
    spec_release_view_free(&v);
    som_strlist_free(&features);
  } else {
    SpecTraceInput in;
    memset(&in, 0, sizeof in);
    in.item = cj_str_at(kase, "item");
    in.section = cj_str_at(kase, "section");
    const SomJson *routes = som_json_get(kase, "routes");
    const SomJson *extracts = som_json_get(kase, "extracts");
    const SomJson *tests = som_json_get(kase, "tests");
    const SomJson *runs = som_json_get(kase, "runs");
    const SomJson *backlinks = som_json_get(kase, "backlinks");
    const SomJson *phase = som_json_get(kase, "phase");
    SpecTraceRoute *r = calloc(som_json_array_len(routes) + 1, sizeof *r);
    SpecTraceExtractEntry *x =
        calloc(som_json_array_len(extracts) + 1, sizeof *x);
    SpecTraceRun *u = calloc(som_json_array_len(runs) + 1, sizeof *u);
    if (rv_given(routes)) {
      in.routes = r;
      in.routes_len = som_json_array_len(routes);
      for (size_t i = 0; i < in.routes_len; i++) {
        const SomJson *e = som_json_array_at(routes, i);
        r[i].path = som_json_str_or(e, "path");
        r[i].area = som_json_str_or(e, "area");
        r[i].ir_document = som_json_str_or(e, "irDocument");
      }
    }
    if (rv_given(extracts)) {
      in.extracts = x;
      in.extracts_len = som_json_array_len(extracts);
      for (size_t i = 0; i < in.extracts_len; i++) {
        const SomJson *e = som_json_array_at(extracts, i);
        x[i].area = som_json_str_or(e, "area");
        x[i].path = som_json_str_or(e, "path");
        x[i].section_id = som_json_str_or(e, "sectionId");
      }
    }
    if (rv_given(runs)) {
      in.runs = u;
      in.runs_len = som_json_array_len(runs);
      for (size_t i = 0; i < in.runs_len; i++) {
        const SomJson *e = som_json_array_at(runs, i);
        u[i].test = som_json_str_or(e, "test");
        u[i].result = som_json_str_or(e, "result");
      }
    }
    SpecImpactTestMappingList tl = {NULL, 0};
    if (rv_given(tests)) {
      cl_mappings(tests, &tl);
      in.tests = &tl;
    }
    if (backlinks != NULL && backlinks->type == SOM_JSON_OBJECT)
      in.backlinks = backlinks;
    if (rv_given(phase)) {
      in.has_phase = 1;
      som_json_as_i64(phase, &in.phase);
    }
    const SomJson *cis = som_json_get(kase, "changeItems");
    size_t nci = som_json_array_len(cis);
    SpecChangeItem *items = calloc(nci + 1, sizeof(SpecChangeItem));
    SpecDefectDetail *defects = calloc(nci + 1, sizeof(SpecDefectDetail));
    SpecEvidenceRun **evidence = calloc(nci + 1, sizeof(SpecEvidenceRun *));
    for (size_t i = 0; i < nci; i++) {
      const SomJson *ci = som_json_array_at(cis, i);
      items[i].path = "";
      items[i].id = som_json_str_or(ci, "id");
      items[i].category = cj_str_at(ci, "category");
      const SomJson *ev = som_json_get(ci, "evidence");
      size_t ne = som_json_array_len(ev);
      evidence[i] = calloc(ne + 1, sizeof(SpecEvidenceRun));
      for (size_t k = 0; k < ne; k++) {
        evidence[i][k].path = "";
        evidence[i][k].id = "";
        evidence[i][k].side = cj_str_at(som_json_array_at(ev, k), "side");
        evidence[i][k].result = cj_str_at(som_json_array_at(ev, k), "result");
      }
      defects[i].path = "";
      defects[i].evidence = evidence[i];
      defects[i].evidence_len = ne;
      items[i].defect = &defects[i];
    }
    in.change_items = items;
    in.change_items_len = nci;
    char *terr = NULL;
    o = spec_trace(&named, 1, &in, &terr);
    if (o == NULL) {
      fprintf(stderr, "trace: %s\n", terr ? terr : "");
      exit(3);
    }
    for (size_t i = 0; i < nci; i++)
      free(evidence[i]);
    free(evidence);
    free(defects);
    free(items);
    spec_impact_test_mapping_list_free(&tl);
    free(r);
    free(x);
    free(u);
  }
  rel_doc_free(doc);
  char *out = cj_text(o);
  som_json_free(o);
  return out;
}

/* `String(v)` for a non-list, `-` for an empty list, else `a,b`. */
static void rv_ids(SomBuf *b, const SomJson *v) {
  if (v == NULL || v->type != SOM_JSON_ARRAY) {
    cj_dart_into(b, v);
    return;
  }
  if (v->as.array.len == 0) {
    som_buf_putc(b, '-');
    return;
  }
  for (size_t i = 0; i < v->as.array.len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    cj_dart_into(b, v->as.array.items[i]);
  }
}

static void release_views_log_case(SomBuf *b, size_t i, const SomJson *kase,
                                   const SomJson *e) {
  som_buf_puts(b, "CASE\t");
  som_buf_puti(b, (long long)i);
  som_buf_putc(b, '\t');
  som_buf_puts(b, som_json_str_or(kase, "kind"));
  som_buf_putc(b, '\t');
  som_buf_puts(b, som_json_str_or(kase, "name"));
  som_buf_putc(b, '\n');
  if (strcmp(som_json_str_or(kase, "kind"), "view") == 0) {
    som_buf_puts(b, "FEATURES\t");
    rv_ids(b, som_json_get(e, "features"));
    som_buf_puts(b, "\nDEFERRED\t");
    rv_ids(b, som_json_get(e, "deferred"));
    som_buf_putc(b, '\n');
    const SomJson *items = som_json_get(e, "items");
    for (size_t k = 0; k < som_json_array_len(items); k++) {
      const SomJson *x = som_json_array_at(items, k);
      som_buf_puts(b, "ITEM\t");
      som_buf_puts(b, som_json_str_or(x, "document"));
      som_buf_putc(b, '\t');
      som_buf_puts(b, som_json_str_or(x, "id"));
      som_buf_putc(b, '\t');
      som_buf_puts(b, som_json_str_or(x, "state"));
      som_buf_putc(b, '\t');
      rv_ids(b, som_json_get(x, "features"));
      som_buf_putc(b, '\n');
    }
    const SomJson *docs = som_json_get(e, "documents");
    for (size_t d = 0; docs != NULL && docs->type == SOM_JSON_OBJECT &&
                       d < docs->as.object.len;
         d++) {
      const SomJson *kept = docs->as.object.members[d].value;
      for (size_t k = 0; k < som_json_array_len(kept); k++) {
        const SomJson *x = som_json_array_at(kept, k);
        som_buf_puts(b, "KEPT\t");
        som_buf_puts(b, docs->as.object.members[d].key);
        som_buf_putc(b, '\t');
        som_buf_puts(b, som_json_str_or(x, "id"));
        som_buf_putc(b, '\t');
        cj_opt_into(b, som_json_get(x, "headline"));
        som_buf_putc(b, '\n');
      }
    }
    return;
  }
  const SomJson *sections = som_json_get(e, "sections");
  for (size_t k = 0; k < som_json_array_len(sections); k++) {
    const SomJson *s = som_json_array_at(sections, k);
    som_buf_puts(b, "SECTION\t");
    som_buf_puts(b, som_json_str_or(s, "document"));
    som_buf_putc(b, '\t');
    som_buf_puts(b, som_json_str_or(s, "path"));
    som_buf_putc(b, '\t');
    som_buf_puts(b, som_json_str_or(s, "sectionId"));
    som_buf_putc(b, '\t');
    rv_ids(b, som_json_get(s, "changeItems"));
    som_buf_putc(b, '\n');
  }
  som_buf_puts(b, "ITEMS\t");
  rv_ids(b, som_json_get(e, "items"));
  som_buf_puts(b, "\nAREAS\t");
  const SomJson *areas = som_json_get(e, "areas");
  if (areas != NULL && areas->type == SOM_JSON_ARRAY) {
    if (areas->as.array.len == 0)
      som_buf_putc(b, '-');
    for (size_t k = 0; k < areas->as.array.len; k++) {
      if (k > 0)
        som_buf_putc(b, ',');
      som_buf_puts(b, som_json_str_or(areas->as.array.items[k], "area"));
      som_buf_putc(b, ':');
      som_buf_puts(b, som_json_str_or(areas->as.array.items[k], "irDocument"));
    }
  } else {
    cj_dart_into(b, areas);
  }
  som_buf_puts(b, "\nEXTRACTS\t");
  rv_ids(b, som_json_get(e, "extractAreas"));
  som_buf_puts(b, "\nCODE\t");
  rv_ids(b, som_json_get(e, "code"));
  som_buf_puts(b, "\nTESTS\t");
  rv_ids(b, som_json_get(e, "tests"));
  som_buf_puts(b, "\nSTRIP\t");
  const SomJson *strip = som_json_get(e, "strip");
  for (size_t k = 0; k < SPEC_TRACE_STRIP_COLUMNS_LEN; k++) {
    if (k > 0)
      som_buf_putc(b, ',');
    som_buf_puts(b, SPEC_TRACE_STRIP_COLUMNS[k]);
    som_buf_putc(b, '=');
    cj_dart_into(b, som_json_get(strip, SPEC_TRACE_STRIP_COLUMNS[k]));
  }
  som_buf_putc(b, '\n');
}

static void test_release_views(Checker *c) {
  SomJson *data = read_json("release_views_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  som_strlist_init(&ctx.tree_types);
  const char *file = som_json_str_or(data, "document");
  const SomJson *cases = som_json_get(data, "cases");
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM release views and traces — "
                   "corpus/release_views_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  SomStrList views, traces;
  som_strlist_init(&views);
  som_strlist_init(&traces);
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "release_views.%s",
             som_json_str_or(kase, "name"));
    SomJson *e =
        cj_expect(c, name, kase, release_views_case(&ctx, kase, file), 1);
    release_views_log_case(&b, i, kase, e);
    som_json_free(e);
    const SomJson *want = som_json_get(kase, "expect");
    if (strcmp(som_json_str_or(kase, "kind"), "view") == 0) {
      const SomJson *items = som_json_get(want, "items");
      for (size_t k = 0; k < som_json_array_len(items); k++) {
        const char *s = som_json_str_or(som_json_array_at(items, k), "state");
        if (!som_strlist_contains(&views, s))
          som_strlist_push_copy(&views, s);
      }
    } else {
      const SomJson *strip = som_json_get(want, "strip");
      for (size_t k = 0; strip != NULL && strip->type == SOM_JSON_OBJECT &&
                         k < strip->as.object.len;
           k++) {
        const char *s = som_json_as_str(strip->as.object.members[k].value);
        if (s != NULL && !som_strlist_contains(&traces, s))
          som_strlist_push_copy(&traces, s);
      }
    }
  }
  check(c, "release_views.every view state has a case",
        views.len == SPEC_RELEASE_VIEW_STATE_COUNT, NULL);
  check(c, "release_views.every trace state has a case",
        traces.len == SPEC_TRACE_STATE_COUNT, NULL);
  som_strlist_free(&views);
  som_strlist_free(&traces);
  char *log = som_buf_take(&b);
  cj_check_log(c, "release_views", "release_views", log,
               mb_update_switch("UPDATE_RELEASE_VIEWS"));
  free(log);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
