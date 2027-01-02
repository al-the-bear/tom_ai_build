/* The round-end tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-MRK-RND), included by tests/conformance.c: `round_end_cases.json` —
 * the views (spec_compare_view_text, spec_round_original_text), the embedded
 * diff (spec_diff_embedded_values), the comparison of two versions
 * (spec_compare_spec_versions) and the round end (spec_round_end) — replayed
 * as the Dart reference (`round_end_case_runner.dart`) replays it: every case
 * against its `expect` (compact JSON, key order included), every refusal
 * code, change kind and value kind covered, the log `golden/round_end/c.log`
 * against the committed file and byte for byte against `dart.log`.
 * `UPDATE_ROUND_END=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`.
 *
 * Uses the helpers of conformance_diff.h (RcyA). */

#include "spec_round_end.h"

/* The YAML of `doc`, encoded at the first root it holds values under. */
static char *rcya_yaml(CmCtx *ctx, const SpecDocument *doc) {
  const SpecModel *m = ctx->rel.model;
  for (size_t r = 0; r < m->roots_len; r++) {
    const SpecRoot *root = &m->roots[r];
    const char *seg = root->section_id != NULL && root->section_id[0] != '\0'
                          ? root->section_id
                          : root->type;
    if (spec_document_has_values_under(doc, seg))
      return rel_encode(doc, rel_tree(&ctx->rel, root->type));
  }
  fprintf(stderr, "no root of the model\n");
  exit(3);
}

static char *round_end_case(const SomJson *c, void *vctx) {
  CmCtx *ctx = vctx;
  const char *kind = som_json_str_or(c, "kind");
  CjOut o;
  cj_obj(&o);
  if (strcmp(kind, "views") == 0) {
    CjOut rows;
    cj_arr(&rows);
    const SomJson *texts = som_json_get(c, "texts");
    for (size_t i = 0; i < som_json_array_len(texts); i++) {
      const char *t = som_json_as_str(som_json_array_at(texts, i));
      CjOut row;
      cj_arr(&row);
      cj_push(&row, cj_str(t));
      cj_push(&row, rcya_str_take(
                        spec_compare_view_text(t, SPEC_COMPARE_VIEW_RELEASE)));
      cj_push(&row, rcya_str_take(spec_round_original_text(t)));
      cj_push(&rows, cj_take(&row));
    }
    cj_put(&o, "rows", cj_take(&rows));
  } else if (strcmp(kind, "embeddedDiff") == 0) {
    SpecEmbeddedChanges changes;
    spec_diff_embedded_values(som_json_get(c, "from"), som_json_get(c, "to"),
                              cj_str_at(c, "itemKey"), &changes);
    CjOut list;
    cj_arr(&list);
    for (size_t i = 0; i < changes.len; i++)
      cj_push(&list, spec_embedded_change_to_json(&changes.items[i]));
    cj_put(&o, "changes", cj_take(&list));
    spec_embedded_changes_free(&changes);
  } else if (strcmp(kind, "compare") == 0) {
    SpecDocument *from = rcya_load(ctx, som_json_get(c, "from"));
    SpecDocument *to = rcya_load(ctx, som_json_get(c, "to"));
    SpecCompareView view = SPEC_COMPARE_VIEW_RELEASE;
    spec_compare_view_from_name(som_json_str_or(c, "view"), &view);
    int with_model = som_json_bool_or(c, "model");
    SpecVersionComparison cmp;
    spec_compare_spec_versions(from, to, with_model ? ctx->rel.model : NULL,
                               view, ctx->schemas, &cmp);
    cj_put(&o, "comparison", spec_version_comparison_to_json(&cmp));
    spec_version_comparison_free(&cmp);
    rel_doc_free(from);
    rel_doc_free(to);
  } else if (strcmp(kind, "roundEnd") == 0) {
    SpecDocument *prm = rcya_load(ctx, som_json_get(c, "prm"));
    RcyaDocs from, to;
    rcya_docs(ctx, som_json_get(c, "from"), &from);
    rcya_docs(ctx, som_json_get(c, "to"), &to);
    SpecRoundEnd r;
    SpecRoundEndRefusal refusal;
    int ok = spec_round_end(
        ctx->rel.model, prm, from.named, from.len, to.named, to.len,
        som_json_str_or(c, "round"), cj_str_at(c, "step"),
        som_json_str_or(c, "fromCommit"), som_json_str_or(c, "toCommit"),
        som_json_bool_or(c, "reportOnly"), ctx->schemas, &r, &refusal);
    if (ok) {
      cj_put(&o, "refused", som_strdup("null"));
      cj_put(&o, "result", spec_round_end_to_json(&r));
      cj_put(&o, "report", cj_str(r.report));
      CjOut docs;
      cj_obj(&docs);
      for (size_t i = 0; i < r.cleaned_len; i++)
        cj_put(&docs, r.cleaned[i].file,
               rcya_str_take(rcya_yaml(ctx, r.cleaned[i].document)));
      cj_put(&o, "documents", cj_take(&docs));
      spec_round_end_free(&r);
    } else {
      cj_put(&o, "refused", spec_round_end_refusal_to_json(&refusal));
      cj_put(&o, "result", som_strdup("null"));
      cj_put(&o, "report", som_strdup("null"));
      cj_put(&o, "documents", som_strdup("null"));
    }
    spec_round_end_refusal_free(&refusal);
    rcya_docs_free(&from);
    rcya_docs_free(&to);
    rel_doc_free(prm);
  } else {
    fprintf(stderr, "unknown case kind %s\n", kind);
    exit(3);
  }
  return cj_take(&o);
}

/* `-` for null / absent, else the escaped text (a string as it is). */
static void rcya_opt(SomBuf *b, const SomJson *v) {
  if (cj_is_null(v)) {
    som_buf_putc(b, '-');
    return;
  }
  SomBuf t;
  som_buf_init(&t);
  cj_dart_into(&t, v);
  char *s = som_buf_take(&t);
  cj_esc_into(b, s);
  free(s);
}

/* `-` for null or an empty list, else the items joined by `,`, escaped. */
static void rcya_joined(SomBuf *b, const SomJson *v) {
  if (cj_is_null(v) || som_json_array_len(v) == 0) {
    som_buf_putc(b, '-');
    return;
  }
  SomBuf t;
  som_buf_init(&t);
  for (size_t i = 0; i < som_json_array_len(v); i++) {
    if (i > 0)
      som_buf_putc(&t, ',');
    cj_dart_into(&t, som_json_array_at(v, i));
  }
  char *s = som_buf_take(&t);
  cj_esc_into(b, s);
  free(s);
}

static void rcya_tab(SomBuf *b) { som_buf_putc(b, '\t'); }

static void re_embedded(SomBuf *b, const SomJson *list) {
  for (size_t i = 0; i < som_json_array_len(list); i++) {
    const SomJson *e = som_json_array_at(list, i);
    som_buf_puts(b, "EMBEDDED\t");
    som_buf_puts(b, rcya_s(e, "kind"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(e, "key"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(e, "address"));
    rcya_tab(b);
    rcya_esc(b, rcya_s(e, "pointer"));
    rcya_tab(b);
    rcya_json(b, som_json_get(e, "old"));
    rcya_tab(b);
    rcya_json(b, som_json_get(e, "new"));
    const SomJson *p = som_json_get(e, "planning");
    if (p != NULL && p->type == SOM_JSON_BOOL && p->as.boolean)
      som_buf_puts(b, "\tplanning");
    som_buf_putc(b, '\n');
  }
}

static void re_count(SomBuf *b, size_t n) {
  char *t = fmt("COUNT\t%zu\n", n);
  som_buf_puts(b, t);
  free(t);
}

static void re_round_end(SomBuf *b, const SomJson *e) {
  const SomJson *r = som_json_get(e, "refused");
  if (!cj_is_null(r)) {
    som_buf_puts(b, "REFUSED\t");
    som_buf_puts(b, rcya_s(r, "code"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(r, "concerns"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(r, "message"));
    som_buf_putc(b, '\n');
    const SomJson *set = som_json_get(r, "set");
    if (!cj_is_null(set)) {
      som_buf_puts(b, "SET\t");
      cj_text_into(b, set);
      som_buf_putc(b, '\n');
    }
    return;
  }
  som_buf_puts(b, "REFUSED\t-\n");
  const SomJson *res = som_json_get(e, "result");
  const SomJson *rel = som_json_get(res, "release");
  for (size_t i = 0; rel != NULL && i < rel->as.object.len; i++) {
    som_buf_puts(b, "RELEASE\t");
    som_buf_puts(b, rel->as.object.members[i].key);
    rcya_tab(b);
    rcya_opt(b, rel->as.object.members[i].value);
    som_buf_putc(b, '\n');
  }
  som_buf_puts(b, "ROUND\t");
  som_buf_puts(b, rcya_s(res, "round"));
  rcya_tab(b);
  rcya_opt(b, som_json_get(res, "step"));
  rcya_tab(b);
  som_buf_puts(b, rcya_s(res, "fromCommit"));
  rcya_tab(b);
  som_buf_puts(b, rcya_s(res, "toCommit"));
  som_buf_puts(b, "\nDOCUMENTS\t");
  rcya_joined(b, som_json_get(res, "documents"));
  som_buf_putc(b, '\n');
  const SomJson *changes = som_json_get(res, "changes");
  for (size_t i = 0; i < som_json_array_len(changes); i++) {
    const SomJson *ch = som_json_array_at(changes, i);
    som_buf_puts(b, "ROUNDCHANGE\t");
    som_buf_puts(b, rcya_s(ch, "document"));
    rcya_tab(b);
    som_buf_puts(b, rcya_s(ch, "kind"));
    rcya_tab(b);
    som_buf_puts(b, rcya_s(ch, "what"));
    rcya_tab(b);
    rcya_esc(b, rcya_s(ch, "path"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(ch, "fromPath"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(ch, "field"));
    rcya_tab(b);
    rcya_esc(b, rcya_s(ch, "section"));
    rcya_tab(b);
    rcya_esc(b, rcya_s(ch, "chain"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(ch, "sectionId"));
    rcya_tab(b);
    rcya_joined(b, som_json_get(ch, "changeItems"));
    rcya_tab(b);
    cj_dart_into(b, som_json_get(ch, "unattributed"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(ch, "old"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(ch, "new"));
    som_buf_putc(b, '\n');
    re_embedded(b, som_json_get(ch, "embedded"));
  }
  const SomJson *sections = som_json_get(res, "sections");
  for (size_t i = 0; i < som_json_array_len(sections); i++) {
    const SomJson *s = som_json_array_at(sections, i);
    SomBuf nb;
    som_buf_init(&nb);
    cj_dart_into(&nb, som_json_get(s, "number"));
    char *n = som_buf_take(&nb);
    som_buf_puts(b, "SECTION\t");
    som_buf_puts(b, n);
    rcya_tab(b);
    som_buf_puts(b, rcya_s(s, "document"));
    rcya_tab(b);
    rcya_esc(b, rcya_s(s, "path"));
    rcya_tab(b);
    rcya_esc(b, rcya_s(s, "chain"));
    rcya_tab(b);
    rcya_joined(b, som_json_get(s, "changes"));
    som_buf_putc(b, '\n');
    const SomJson *start = som_json_get(s, "start");
    if (!cj_is_null(start)) {
      som_buf_puts(b, "START\t");
      som_buf_puts(b, n);
      rcya_tab(b);
      rcya_esc(b, start->as.str);
      som_buf_putc(b, '\n');
    }
    const SomJson *now = som_json_get(s, "now");
    if (!cj_is_null(now)) {
      som_buf_puts(b, "NOW\t");
      som_buf_puts(b, n);
      rcya_tab(b);
      rcya_esc(b, now->as.str);
      som_buf_putc(b, '\n');
    }
    free(n);
  }
  const SomJson *planning = som_json_get(res, "planningWrites");
  for (size_t i = 0; i < som_json_array_len(planning); i++) {
    const SomJson *pw = som_json_array_at(planning, i);
    som_buf_puts(b, "PLANNING\t");
    som_buf_puts(b, rcya_s(pw, "document"));
    rcya_tab(b);
    rcya_esc(b, rcya_s(pw, "path"));
    rcya_tab(b);
    rcya_opt(b, som_json_get(pw, "address"));
    rcya_tab(b);
    rcya_esc(b, rcya_s(pw, "pointer"));
    rcya_tab(b);
    som_buf_puts(b, rcya_s(pw, "kind"));
    rcya_tab(b);
    rcya_json(b, som_json_get(pw, "old"));
    rcya_tab(b);
    rcya_json(b, som_json_get(pw, "new"));
    som_buf_putc(b, '\n');
  }
  const SomJson *removed = som_json_get(res, "removed");
  for (size_t i = 0; removed != NULL && i < removed->as.object.len; i++) {
    const SomJson *v = removed->as.object.members[i].value;
    for (size_t k = 0; k < som_json_array_len(v); k++) {
      const SomJson *m = som_json_array_at(v, k);
      som_buf_puts(b, "REMOVED\t");
      som_buf_puts(b, removed->as.object.members[i].key);
      rcya_tab(b);
      rcya_esc(b, rcya_s(m, "path"));
      rcya_tab(b);
      rcya_opt(b, som_json_get(m, "field"));
      som_buf_putc(b, '\n');
    }
  }
  const SomJson *docs = som_json_get(e, "documents");
  for (size_t i = 0; docs != NULL && i < docs->as.object.len; i++) {
    som_buf_puts(b, "DOCUMENT\t");
    som_buf_puts(b, docs->as.object.members[i].key);
    rcya_tab(b);
    rcya_esc(b, som_json_as_str(docs->as.object.members[i].value));
    som_buf_putc(b, '\n');
  }
  som_buf_puts(b, "REPORT\t");
  rcya_esc(b, rcya_s(e, "report"));
  som_buf_putc(b, '\n');
  re_count(b, som_json_array_len(changes));
}

static char *round_end_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM round end \xe2\x80\x94 "
                   "corpus/round_end_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *c = som_json_array_at(cases, i);
    const SomJson *e = expects[i];
    const char *kind = som_json_str_or(c, "kind");
    char *line =
        fmt("CASE\t%zu\t%s\t%s\n", i, kind, som_json_str_or(c, "name"));
    som_buf_puts(&b, line);
    free(line);
    if (strcmp(kind, "views") == 0) {
      const SomJson *rows = som_json_get(e, "rows");
      for (size_t k = 0; k < som_json_array_len(rows); k++) {
        const SomJson *r = som_json_array_at(rows, k);
        som_buf_puts(&b, "VIEW");
        for (size_t j = 0; j < 3; j++) {
          rcya_tab(&b);
          rcya_esc(&b, som_json_as_str(som_json_array_at(r, j)));
        }
        som_buf_putc(&b, '\n');
      }
      re_count(&b, som_json_array_len(rows));
    } else if (strcmp(kind, "embeddedDiff") == 0) {
      const SomJson *list = som_json_get(e, "changes");
      re_embedded(&b, list);
      re_count(&b, som_json_array_len(list));
    } else if (strcmp(kind, "compare") == 0) {
      const SomJson *cmp = som_json_get(e, "comparison");
      const SomJson *changes = som_json_get(cmp, "changes");
      for (size_t k = 0; k < som_json_array_len(changes); k++) {
        const SomJson *ch = som_json_array_at(changes, k);
        som_buf_puts(&b, "CHANGE\t");
        som_buf_puts(&b, rcya_s(ch, "kind"));
        rcya_tab(&b);
        som_buf_puts(&b, rcya_s(ch, "what"));
        rcya_tab(&b);
        rcya_esc(&b, rcya_s(ch, "path"));
        const char *keys[] = {"fromPath",  "field", "section",
                              "sectionId", "old",   "new"};
        for (int j = 0; j < 6; j++) {
          rcya_tab(&b);
          if (j == 2)
            rcya_esc(&b, rcya_s(ch, keys[j]));
          else
            rcya_opt(&b, som_json_get(ch, keys[j]));
        }
        som_buf_putc(&b, '\n');
        re_embedded(&b, som_json_get(ch, "embedded"));
      }
      const SomJson *ren = som_json_get(cmp, "renamed");
      for (size_t k = 0; ren != NULL && k < ren->as.object.len; k++) {
        som_buf_puts(&b, "RENAMED\t");
        som_buf_puts(&b, ren->as.object.members[k].key);
        rcya_tab(&b);
        cj_dart_into(&b, ren->as.object.members[k].value);
        som_buf_putc(&b, '\n');
      }
      re_count(&b, som_json_array_len(changes));
    } else if (strcmp(kind, "roundEnd") == 0) {
      re_round_end(&b, e);
    }
  }
  return som_buf_take(&b);
}

static void test_round_end(Checker *c) {
  SomJson *data = read_json("round_end_cases.json");
  CmCtx ctx;
  rcya_ctx(&ctx, data);
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes =
      rcya_run_cases(c, cases, "roundEnd", round_end_case, &ctx);

  SomStrList codes, kinds, whats;
  som_strlist_init(&codes);
  som_strlist_init(&kinds);
  som_strlist_init(&whats);
  for (size_t i = 0; i < n; i++) {
    const SomJson *e = som_json_get(som_json_array_at(cases, i), "expect");
    const SomJson *r = som_json_get(e, "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT)
      rcya_add(&codes, rcya_s(r, "code"));
    const SomJson *ch = som_json_get(som_json_get(e, "comparison"), "changes");
    for (size_t k = 0; k < som_json_array_len(ch); k++) {
      rcya_add(&kinds, rcya_s(som_json_array_at(ch, k), "kind"));
      rcya_add(&whats, rcya_s(som_json_array_at(ch, k), "what"));
    }
  }
  const char *all_codes[] = {"prmInvalid", "notInWork", "fromDocuments",
                             "toDocuments"};
  const char *all_kinds[] = {"added", "removed", "changed"};
  const char *all_whats[] = {"content", "formField", "headline", "codeSpec",
                             "units",   "item",      "itemId",   "order"};
  check(c, "roundEnd.coverage.refusalCodes",
        rcya_same_set(&codes, all_codes, 4), NULL);
  check(c, "roundEnd.coverage.changeKinds", rcya_same_set(&kinds, all_kinds, 3),
        NULL);
  check(c, "roundEnd.coverage.valueKinds", rcya_same_set(&whats, all_whats, 8),
        NULL);
  som_strlist_free(&codes);
  som_strlist_free(&kinds);
  som_strlist_free(&whats);

  /* Every report passes the change-report version it declares with the
   * clitool's schemas: 1.2 exactly when it lists planning writes, else 1.0. */
  char *clitool = rcya_clitool_schemas();
  for (size_t i = 0; clitool != NULL && i < n; i++) {
    const char *report = cj_str_at(outcomes[i], "report");
    if (report == NULL)
      continue;
    char name[1024];
    snprintf(name, sizeof name, "roundEnd.%s.report",
             som_json_str_or(som_json_array_at(cases, i), "name"));
    const char *prefix = "<!-- docspec: change-report/";
    char version[32] = "?";
    if (strncmp(report, prefix, strlen(prefix)) == 0) {
      const char *p = report + strlen(prefix);
      size_t k = 0;
      while (k + 1 < sizeof version &&
             ((p[k] >= '0' && p[k] <= '9') || p[k] == '.'))
        k++;
      if (strncmp(p + k, " -->", 4) == 0) {
        memcpy(version, p, k);
        version[k] = '\0';
      }
    }
    int planning = som_json_get(som_json_get(outcomes[i], "result"),
                                "planningWrites") != NULL;
    char vname[1100];
    snprintf(vname, sizeof vname, "%s.version", name);
    check(c, vname, strcmp(version, planning ? "1.2" : "1.0") == 0, version);
    if (strcmp(version, "1.0") != 0 && strcmp(version, "1.2") != 0)
      continue;
    rcya_check_report(c, clitool, name, version, report);
  }
  free(clitool);

  char *log = round_end_log(cases, outcomes);
  cj_check_log(c, "roundEnd", "round_end", log,
               rcya_update("UPDATE_ROUND_END"));
  free(log);
  rcya_outcomes_free(outcomes, n);
  rcya_ctx_free(&ctx);
  som_json_free(data);
}
