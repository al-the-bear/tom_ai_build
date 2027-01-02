/* The change-set tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-MOD, the planning of a release), included by tests/conformance.c:
 * spec_apply_change_set_ops over `change_set_cases.json` (the release tier's
 * model and documents), replayed as the Dart reference
 * (`change_set_case_runner.dart`) replays it: every case against its
 * `expect` (compact JSON, key order included), every refusal code covered,
 * each applied `PRM` round-tripped through YAML, and the log —
 * `golden/change_set/c.log` — against the committed file and byte for byte
 * against `golden/change_set/dart.log`.
 *
 * `UPDATE_CHANGE_SET=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`. */

#include "spec_change_set.h"

#define CST_PRM "release.prm.tomspecs.yaml"
#define CST_SBP "release.sbp.tomspecs.yaml"

static void cst_ops(const SomJson *c, SpecChangeSetOp **ops, size_t *len) {
  const SomJson *list = som_json_get(c, "ops");
  *len = som_json_array_len(list);
  *ops = calloc(*len + 1, sizeof(SpecChangeSetOp));
  for (size_t i = 0; i < *len; i++)
    spec_change_set_op_from_json(som_json_array_at(list, i), &(*ops)[i]);
}

static void cst_ops_free(SpecChangeSetOp *ops, size_t len) {
  for (size_t i = 0; i < len; i++)
    spec_change_set_op_free(&ops[i]);
  free(ops);
}

/* The change items of `doc`'s release as JSON, without the keys `drop`. */
static char *cst_change_set(RelCtx *ctx, const SpecDocument *doc,
                            const char *const *drop, size_t drop_len) {
  SpecNamedDocument named = {CST_PRM, doc};
  SpecDocumentSet set;
  SpecDocumentSetError e;
  spec_document_set_error_init(&e);
  SpecRelease r;
  if (!spec_document_set_new(ctx->model, &named, 1, &set, &e) ||
      !spec_release_read(&set, &r)) {
    fprintf(stderr, "a change set without a release\n");
    exit(3);
  }
  spec_document_set_error_free(&e);
  CjOut a;
  cj_arr(&a);
  for (size_t i = 0; i < r.change_items_len; i++) {
    SomJson *item =
        cj_parse_owned(spec_change_item_to_json(&r.change_items[i]));
    CjOut o;
    cj_obj(&o);
    for (size_t k = 0; k < item->as.object.len; k++) {
      int skip = 0;
      for (size_t d = 0; d < drop_len; d++)
        skip |= strcmp(item->as.object.members[k].key, drop[d]) == 0;
      if (!skip)
        cj_put(&o, item->as.object.members[k].key,
               cj_text(item->as.object.members[k].value));
    }
    cj_push(&a, cj_take(&o));
    som_json_free(item);
  }
  spec_release_free(&r);
  spec_document_set_free(&set);
  return cj_take(&a);
}

static SpecDocument *cst_doc(RelDocs *docs, const char *name) {
  for (size_t i = 0; i < docs->names.len; i++) {
    if (strcmp(docs->names.items[i], name) == 0)
      return docs->docs[i];
  }
  return NULL;
}

static char *cst_run_case(const SomJson *c, RelCtx *ctx,
                          const SomStrList *files) {
  RelDocs docs;
  rel_documents(ctx, files, som_json_get(c, "edits"), NULL, &docs);
  SpecDocument *prm = cst_doc(&docs, CST_PRM);
  DocumentJson bj;
  spec_document_to_json(prm, &bj);
  char *before = document_json_to_canonical_json(&bj);
  document_json_free(&bj);
  SpecChangeSetOp *ops;
  size_t len;
  cst_ops(c, &ops, &len);
  int with_bp = som_json_bool_or(c, "blueprint");
  SpecChangeSetResult r;
  char *error = NULL;
  CjOut o;
  cj_obj(&o);
  if (spec_apply_change_set_ops(ctx->model, prm, ops, len,
                                with_bp ? cst_doc(&docs, CST_SBP) : NULL, &r,
                                &error)) {
    spec_document_to_json(prm, &bj);
    char *after = document_json_to_canonical_json(&bj);
    document_json_free(&bj);
    if (strcmp(before, after) != 0) {
      fprintf(stderr, "spec_apply_change_set_ops changed its input\n");
      exit(3);
    }
    free(after);
    static const char *const drop[] = {"defect", "path"};
    cj_put(&o, "refused", som_strdup("null"));
    cj_put(&o, "result", spec_change_set_result_to_json(&r));
    cj_put(&o, "changeSet",
           r.prm == NULL ? som_strdup("null")
                         : cst_change_set(ctx, r.prm, drop, 2));
    spec_change_set_result_free(&r);
  } else {
    cj_put(&o, "refused", spec_change_set_error_to_json(error));
    cj_put(&o, "result", som_strdup("null"));
    cj_put(&o, "changeSet", som_strdup("null"));
    free(error);
  }
  free(before);
  cst_ops_free(ops, len);
  rel_docs_free(&docs);
  return cj_take(&o);
}

static char *cst_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM change set \xE2\x80\x94 "
                   "corpus/change_set_cases.json.\n");
  som_buf_puts(&b, "# Dart and TypeScript must emit byte-identical output.\n");
  som_buf_puts(&b, "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *e = expects[i];
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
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
      char *s = som_buf_take(&t);
      cj_esc_into(&b, s);
      free(s);
      som_buf_putc(&b, '\n');
      continue;
    }
    const SomJson *result = som_json_get(e, "result");
    som_buf_puts(&b, "RESULT\t");
    cj_dart_into(&b, som_json_get(result, "applied"));
    som_buf_putc(&b, '\t');
    cj_dart_into(&b, som_json_get(result, "featureCheck"));
    som_buf_putc(&b, '\n');
    const SomJson *ops = som_json_get(result, "ops");
    for (size_t k = 0; k < som_json_array_len(ops); k++) {
      char *t = cj_text(som_json_array_at(ops, k));
      som_buf_puts(&b, "OP\t");
      cj_esc_into(&b, t);
      som_buf_putc(&b, '\n');
      free(t);
    }
    const SomJson *cs = som_json_get(e, "changeSet");
    som_buf_puts(&b, "CHANGESET\t");
    if (cj_is_null(cs)) {
      som_buf_putc(&b, '-');
    } else {
      char *t = cj_text(cs);
      cj_esc_into(&b, t);
      free(t);
    }
    som_buf_putc(&b, '\n');
  }
  return som_buf_take(&b);
}

static void test_change_set(Checker *c) {
  SomJson *data = read_json("change_set_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.tree_types);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  SomStrList files;
  cj_str_list(som_json_get(data, "documents"), &files);
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **expects = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "changeSet.%s", som_json_str_or(kase, "name"));
    expects[i] = cj_expect(c, name, kase, cst_run_case(kase, &ctx, &files), 1);
  }

  /* Every refusal code has a case. */
  SomStrList codes;
  som_strlist_init(&codes);
  for (size_t i = 0; i < n; i++) {
    const SomJson *ops = som_json_get(
        som_json_get(som_json_get(som_json_array_at(cases, i), "expect"),
                     "result"),
        "ops");
    for (size_t k = 0; k < som_json_array_len(ops); k++) {
      const SomJson *r = som_json_get(som_json_array_at(ops, k), "refused");
      if (r != NULL && r->type == SOM_JSON_OBJECT &&
          !som_strlist_contains(&codes, som_json_str_or(r, "code")))
        som_strlist_push_copy(&codes, som_json_str_or(r, "code"));
    }
  }
  int all = codes.len == SPEC_CHANGE_SET_REFUSAL_CODE_COUNT;
  for (int k = 0; k < SPEC_CHANGE_SET_REFUSAL_CODE_COUNT; k++)
    all &= som_strlist_contains(
        &codes, spec_change_set_refusal_code_name((SpecChangeSetRefusalCode)k));
  char *joined = som_strlist_join(&codes, ",");
  check(c, "changeSet.coverage.refusalCodes", all, joined);
  free(joined);
  som_strlist_free(&codes);

  /* Each applied PRM reads back from its YAML. */
  const SomMetaTree *tree = rel_tree(&ctx, "D14ProductReleaseManagement");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[600];
    RelDocs docs;
    rel_documents(&ctx, &files, som_json_get(kase, "edits"), NULL, &docs);
    SpecChangeSetOp *ops;
    size_t len;
    cst_ops(kase, &ops, &len);
    SpecChangeSetResult r;
    char *error = NULL;
    if (spec_apply_change_set_ops(ctx.model, cst_doc(&docs, CST_PRM), ops, len,
                                  cst_doc(&docs, CST_SBP), &r, &error)) {
      if (r.prm != NULL) {
        char *yaml = rel_encode(r.prm, tree);
        char *err = NULL;
        SpecDocument *again = spec_document_from_yaml(yaml, tree, &err);
        free(err);
        char *yaml2 = rel_encode(again, tree);
        snprintf(name, sizeof name, "changeSet.%s.yaml.text",
                 som_json_str_or(kase, "name"));
        check(c, name, strcmp(yaml, yaml2) == 0, "differs");
        static const char *const drop[] = {"path"};
        char *a = cst_change_set(&ctx, again, drop, 1);
        char *b = cst_change_set(&ctx, r.prm, drop, 1);
        snprintf(name, sizeof name, "changeSet.%s.yaml.items",
                 som_json_str_or(kase, "name"));
        check(c, name, strcmp(a, b) == 0, a);
        free(a);
        free(b);
        free(yaml);
        free(yaml2);
        rel_doc_free(again);
      }
      spec_change_set_result_free(&r);
    } else {
      free(error);
    }
    cst_ops_free(ops, len);
    rel_docs_free(&docs);
  }

  char *log = cst_log(cases, expects);
  const char *upd = getenv("UPDATE_CORPUS");
  cj_check_log(c, "changeSet", "change_set", log,
               upd != NULL && strcmp(upd, "1") == 0 ? "UPDATE_CORPUS"
                                                    : "UPDATE_CHANGE_SET");
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(expects[i]);
  free(expects);
  som_strlist_free(&files);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
