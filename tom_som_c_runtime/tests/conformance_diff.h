/* The semantic-diff tier of the conformance corpus (RC-T1,
 * `tom_specs_release_cycles.md`), included by tests/conformance.c:
 * `diff_cases.json` — spec_diff, two document sets compared document by
 * document, and spec_diff_markdown, the report — replayed as the Dart
 * reference (`diff_case_runner.dart`) replays it: every case against its
 * `expect` (compact JSON, key order included), every change kind, marks mode
 * and refusal code covered, the log `golden/diff/c.log` against the committed
 * file and byte for byte against `dart.log`. `UPDATE_DIFF=1` (or
 * `UPDATE_CORPUS=1`) rewrites `c.log`.
 *
 * It also holds the helpers the round-end, section-history and
 * release-report tiers share with it (the RcyA prefix): the change-marks
 * context and a case document built from `{name, file, edits}`, as the
 * round-end runner of the Dart reference builds it.
 *
 * Uses the helpers of conformance_change_marks.h (CmCtx, cm_load). */

#include "spec_diff.h"
#include "spec_version_compare.h"

#define RCYA_AT "2027-03-01T10:00+01:00"

/* `s` (owned) as a JSON string. */
static char *rcya_str_take(char *s) {
  char *out = som_json_encode_str(s);
  free(s);
  return out;
}

/* Adds a copy of `s` to `l` unless it holds it. */
static void rcya_add(SomStrList *l, const char *s) {
  if (!som_strlist_contains(l, s))
    som_strlist_push_copy(l, s);
}

/* The change-marks context of the case file `data` (its `model`, the corpus
 * `change_schemas/`). */
static void rcya_ctx(CmCtx *ctx, const SomJson *data) {
  memset(ctx, 0, sizeof *ctx);
  som_strlist_init(&ctx->rel.tree_types);
  ctx->rel.model = cj_load_model(som_json_str_or(data, "model"));
  char *corpus = cj_normalize(g_corpus_dir);
  char *dir = fmt("%s/change_schemas", corpus);
  const char *dirs[1] = {dir};
  ctx->schemas = spec_schema_resolver_new_bundled(dirs, 1, corpus);
  free(dir);
  free(corpus);
}

static void rcya_ctx_free(CmCtx *ctx) {
  spec_schema_resolver_free(ctx->schemas);
  rel_ctx_free(&ctx->rel);
}

static void rcya_refusal_exit(const char *what, const SpecChangeRefusal *r) {
  fprintf(stderr, "%s refused: %s %s\n", what, r->code ? r->code : "",
          r->message ? r->message : "");
  exit(3);
}

/* A writer of `doc` for the change items of the edit `e` (default
 * `CHI-ITEM-3`), by `alice` at RCYA_AT. */
static SpecChangeWriter *rcya_writer(CmCtx *ctx, SpecDocument *doc,
                                     const SomJson *e, SomStrList *items) {
  const SomJson *its = som_json_get(e, "items");
  som_strlist_init(items);
  if (its != NULL && its->type == SOM_JSON_ARRAY) {
    som_strlist_free(items);
    cj_str_list(its, items);
  } else {
    som_strlist_push_copy(items, "CHI-ITEM-3");
  }
  SpecChangeContext cc = {items, "alice", RCYA_AT};
  SpecChangeRefusal err;
  spec_change_refusal_init(&err);
  SpecChangeWriter *w = spec_change_writer_new(doc, &cc, ctx->rel.model,
                                               ctx->schemas, NULL, NULL, &err);
  if (w == NULL)
    rcya_refusal_exit("writer", &err);
  spec_change_refusal_free(&err);
  return w;
}

static long long rcya_int(const SomJson *e, const char *k) {
  long long n = 0;
  som_json_as_i64(som_json_get(e, k), &n);
  return n;
}

/* The case document `{name, file, edits}` (heap; `file` null: empty). */
static SpecDocument *rcya_load(CmCtx *ctx, const SomJson *d) {
  const char *file = cj_str_at(d, "file");
  SpecDocument *doc;
  if (file == NULL) {
    doc = malloc(sizeof *doc);
    spec_document_init(doc);
  } else {
    doc = cm_load(ctx, file, NULL);
  }
  const SomJson *edits = som_json_get(d, "edits");
  for (size_t i = 0; i < som_json_array_len(edits); i++) {
    const SomJson *e = som_json_array_at(edits, i);
    const char *p = som_json_str_or(e, "path");
    const char *op = som_json_str_or(e, "op");
    const char *value = cj_str_at(e, "value");
    const char *sid = cj_str_at(e, "sectionId");
    const SpecModel *model = ctx->rel.model;
    if (strcmp(op, "content") == 0) {
      spec_document_set_content(doc, p, value);
    } else if (strcmp(op, "formField") == 0) {
      spec_document_set_form_field(doc, p, som_json_str_or(e, "field"), value);
    } else if (strcmp(op, "headline") == 0) {
      spec_document_set_headline(doc, p, value);
    } else if (strcmp(op, "codeSpec") == 0) {
      spec_document_set_code_spec(doc, p, value);
    } else if (strcmp(op, "units") == 0) {
      spec_document_set_units(doc, p, value);
    } else if (strcmp(op, "changes") == 0) {
      SomStrList v;
      cj_str_list(som_json_get(e, "value"), &v);
      spec_document_set_changes(doc, p, &v);
      som_strlist_free(&v);
    } else if (strcmp(op, "embedded") == 0) {
      spec_set_embedded(doc, p, som_json_get(e, "value"), model, ctx->schemas,
                        NULL);
    } else if (strcmp(op, "addItem") == 0) {
      char *item =
          sid == NULL
              ? spec_document_add_list_item(doc, p)
              : spec_document_add_list_item_with_section_id(doc, p, sid, NULL);
      free(item);
    } else if (strcmp(op, "removeItem") == 0) {
      spec_document_remove_list_item(doc, p);
    } else if (strcmp(op, "moveItem") == 0) {
      SpecListItemMove mv;
      SpecListMoveError err;
      spec_list_move_error_init(&err);
      spec_document_move_list_item(doc, model, p, rcya_int(e, "toIndex"), NULL,
                                   &mv, &err);
      spec_list_item_move_free(&mv);
      spec_list_move_error_free(&err);
    } else if (strcmp(op, "itemId") == 0) {
      spec_document_set_item_section_id(doc, p, sid, NULL);
    } else if (strcmp(op, "clear") == 0) {
      spec_document_remove_values_under(doc, p);
    } else if (strncmp(op, "mark", 4) == 0) {
      SomStrList items;
      SpecChangeWriter *w = rcya_writer(ctx, doc, e, &items);
      SpecChangeRefusal err;
      spec_change_refusal_init(&err);
      int ok = 1;
      if (strcmp(op, "markContent") == 0 || strcmp(op, "markFormField") == 0 ||
          strcmp(op, "markHeadline") == 0) {
        const char *field = strcmp(op, "markContent") == 0 ? NULL
                            : strcmp(op, "markHeadline") == 0
                                ? SPEC_HEADLINE_FIELD
                                : som_json_str_or(e, "field");
        SpecChangeMarkedText t;
        ok = spec_change_writer_set_value(w, p, field, value, &t, &err);
        spec_change_marked_text_free(&t);
      } else if (strcmp(op, "markAddItem") == 0) {
        char *item = spec_change_writer_add_list_item(w, p, sid, &err);
        ok = item != NULL;
        free(item);
      } else if (strcmp(op, "markRemoveItem") == 0) {
        spec_change_writer_remove_list_item(w, p);
      } else if (strcmp(op, "markMoveItem") == 0) {
        SpecListItemMove mv;
        ok = spec_change_writer_move_list_item(
            w, model, p, rcya_int(e, "toIndex"), NULL, &mv, &err);
        spec_list_item_move_free(&mv);
      } else if (strcmp(op, "markItemId") == 0) {
        ok = spec_change_writer_set_item_section_id(w, p, sid, &err);
      } else if (strcmp(op, "markEmbedded") == 0) {
        ok = spec_change_writer_set_embedded(w, p, som_json_get(e, "value"),
                                             &err);
      } else {
        fprintf(stderr, "unknown edit %s\n", op);
        exit(3);
      }
      if (!ok)
        rcya_refusal_exit(op, &err);
      spec_change_refusal_free(&err);
      spec_change_writer_free(w);
      som_strlist_free(&items);
    } else {
      fprintf(stderr, "unknown edit %s\n", op);
      exit(3);
    }
  }
  return doc;
}

/* The documents of a case side (a list of `{name, file, edits}`). */
typedef struct {
  SpecNamedDocument *named;
  SpecDocument **docs;
  size_t len;
} RcyaDocs;

static void rcya_docs(CmCtx *ctx, const SomJson *list, RcyaDocs *out) {
  out->len = som_json_array_len(list);
  out->named = calloc(out->len + 1, sizeof *out->named);
  out->docs = calloc(out->len + 1, sizeof *out->docs);
  for (size_t i = 0; i < out->len; i++) {
    const SomJson *d = som_json_array_at(list, i);
    out->docs[i] = rcya_load(ctx, d);
    out->named[i].name = som_json_str_or(d, "name");
    out->named[i].document = out->docs[i];
  }
}

static void rcya_docs_free(RcyaDocs *d) {
  for (size_t i = 0; i < d->len; i++)
    rel_doc_free(d->docs[i]);
  free(d->docs);
  free(d->named);
}

/* `s` with the log escapes, appended. */
static void rcya_esc(SomBuf *b, const char *s) { cj_esc_into(b, s); }

/* The compact JSON of `v`, escaped, appended. */
static void rcya_json(SomBuf *b, const SomJson *v) {
  char *t = cj_text(v);
  cj_esc_into(b, t);
  free(t);
}

/* The string at `k` of `o` ("" when none). */
static const char *rcya_s(const SomJson *o, const char *k) {
  const char *s = cj_str_at(o, k);
  return s == NULL ? "" : s;
}

/* Whether every name of `names` (`n`) is in `seen`, and `seen` holds no
 * other. */
static int rcya_same_set(const SomStrList *seen, const char *const *names,
                         size_t n) {
  if (seen->len != n)
    return 0;
  for (size_t i = 0; i < n; i++) {
    if (!som_strlist_contains(seen, names[i]))
      return 0;
  }
  return 1;
}

/* Runs a case file: each case's outcome (`run`) against its `expect` (compact
 * JSON, key order included); answers the outcomes, parsed (NULL-terminated
 * array, owned). */
typedef char *(*RcyaRun)(const SomJson *c, void *ctx);

/* The folder of the clitool's schemas (`tom_specs_clitool/schemas`), owned;
 * NULL when it is not there. */
static char *rcya_clitool_schemas(void) {
  char *corpus = cj_normalize(g_corpus_dir);
  char *raw = fmt("%s/../../tom_specs_clitool/schemas", corpus);
  char *dir = cj_normalize(raw);
  free(raw);
  free(corpus);
  struct stat st;
  if (stat(dir, &st) != 0 || !S_ISDIR(st.st_mode)) {
    free(dir);
    return NULL;
  }
  return dir;
}

/* The messages of validating `markdown` against the clitool's
 * `change-report/<version>` DocSpecs schema in `dir`, joined by `; ` (owned;
 * "" when it passes). */
static char *rcya_report_findings(const char *dir, const char *version,
                                  const char *markdown) {
  char *file = fmt("%s/change-report/%s/change-report.%s.docspecs-schema.yaml",
                   dir, version, version);
  char *text = cj_read_file(file);
  free(file);
  if (text == NULL)
    return som_strdup("the schema file is missing");
  DocSpecsSchema *schema = NULL;
  char *err = NULL;
  if (!docspecs_schema_from_yaml_text(text, &schema, &err)) {
    free(text);
    return err != NULL ? err : som_strdup("the schema does not read");
  }
  free(text);
  const char *dirs[1] = {dir};
  SpecSchemaResolver *res = spec_schema_resolver_new_bundled(dirs, 1, dir);
  DocSpecsValidator val = docspecs_validator_new_with_schemas(schema, 0, res);
  DocSpecsViolationList list;
  docspecs_violation_list_init(&list);
  docspecs_validator_validate_markdown(&val, markdown, &list);
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < list.len; i++) {
    if (i > 0)
      som_buf_puts(&b, "; ");
    som_buf_puts(&b, list.items[i].message);
  }
  docspecs_violation_list_free(&list);
  spec_schema_resolver_free(res);
  docspecs_schema_free(schema);
  return som_buf_take(&b);
}

/* Checks `markdown` against the clitool's `change-report/<version>` schema:
 * the check `name` passes when it has no finding. */
static void rcya_check_report(Checker *c, const char *dir, const char *name,
                              const char *version, const char *markdown) {
  char *msgs = rcya_report_findings(dir, version, markdown);
  check(c, name, msgs[0] == '\0', msgs);
  free(msgs);
}

static SomJson **rcya_run_cases(Checker *c, const SomJson *cases,
                                const char *prefix, RcyaRun run, void *ctx) {
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[1024];
    snprintf(name, sizeof name, "%s.%s", prefix, som_json_str_or(kase, "name"));
    outcomes[i] = cj_expect(c, name, kase, run(kase, ctx), 1);
  }
  return outcomes;
}

static void rcya_outcomes_free(SomJson **outcomes, size_t n) {
  for (size_t i = 0; i < n; i++)
    som_json_free(outcomes[i]);
  free(outcomes);
}

/* ---- the diff tier --------------------------------------------------------
 */

static char *diff_case(const SomJson *c, void *vctx) {
  CmCtx *ctx = vctx;
  RcyaDocs from, to;
  rcya_docs(ctx, som_json_get(c, "from"), &from);
  rcya_docs(ctx, som_json_get(c, "to"), &to);
  SpecDiffMarks marks = SPEC_DIFF_MARKS_ACCEPT;
  spec_diff_marks_from_name(som_json_str_or(c, "marks"), &marks);
  SpecDiff diff;
  SpecDiffRefusal refusal;
  int ok = spec_diff(ctx->rel.model, from.named, from.len, to.named, to.len,
                     NULL, NULL, marks, cj_str_at(c, "path"), ctx->schemas,
                     &diff, &refusal);
  CjOut o;
  cj_obj(&o);
  if (ok) {
    cj_put(&o, "refused", som_strdup("null"));
    cj_put(&o, "result", spec_diff_to_json(&diff));
    cj_put(&o, "markdown", rcya_str_take(spec_diff_markdown(&diff)));
  } else {
    cj_put(&o, "refused", spec_diff_refusal_to_json(&refusal));
    cj_put(&o, "result", som_strdup("null"));
    cj_put(&o, "markdown", som_strdup("null"));
  }
  spec_diff_free(&diff);
  spec_diff_refusal_free(&refusal);
  rcya_docs_free(&from);
  rcya_docs_free(&to);
  return cj_take(&o);
}

static char *diff_log(const SomJson *cases, SomJson **expects) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM semantic diff \xe2\x80\x94 "
                   "corpus/diff_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *e = expects[i];
    char *line = fmt("CASE\t%zu\t%s\n", i,
                     som_json_str_or(som_json_array_at(cases, i), "name"));
    som_buf_puts(&b, line);
    free(line);
    const SomJson *r = som_json_get(e, "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT) {
      som_buf_puts(&b, "REFUSED\t");
      som_buf_puts(&b, rcya_s(r, "code"));
      som_buf_putc(&b, '\t');
      rcya_esc(&b, rcya_s(r, "message"));
      som_buf_putc(&b, '\n');
      continue;
    }
    const SomJson *result = som_json_get(e, "result");
    const SomJson *docs = som_json_get(result, "documents");
    for (size_t k = 0; k < som_json_array_len(docs); k++) {
      const SomJson *d = som_json_array_at(docs, k);
      som_buf_puts(&b, "DOCUMENT\t");
      som_buf_puts(&b, rcya_s(d, "document"));
      som_buf_putc(&b, '\t');
      som_buf_puts(&b, rcya_s(d, "root"));
      som_buf_putc(&b, '\n');
      const SomJson *ch = som_json_get(d, "changes");
      for (size_t j = 0; j < som_json_array_len(ch); j++) {
        som_buf_puts(&b, "CHANGE\t");
        rcya_json(&b, som_json_array_at(ch, j));
        som_buf_putc(&b, '\n');
      }
    }
    som_buf_puts(&b, "COUNTS\t");
    cj_text_into(&b, som_json_get(result, "counts"));
    som_buf_puts(&b, "\nMARKDOWN\t");
    rcya_esc(&b, rcya_s(e, "markdown"));
    som_buf_putc(&b, '\n');
  }
  return som_buf_take(&b);
}

static const char *rcya_update(const char *own) {
  const char *all = getenv("UPDATE_CORPUS");
  if (all != NULL && strcmp(all, "1") == 0)
    return "UPDATE_CORPUS";
  return own;
}

static void test_diff(Checker *c) {
  SomJson *data = read_json("diff_cases.json");
  CmCtx ctx;
  rcya_ctx(&ctx, data);
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = rcya_run_cases(c, cases, "diff", diff_case, &ctx);

  SomStrList kinds, codes, marks;
  som_strlist_init(&kinds);
  som_strlist_init(&codes);
  som_strlist_init(&marks);
  for (size_t i = 0; i < n; i++) {
    const SomJson *k = som_json_array_at(cases, i);
    rcya_add(&marks, som_json_str_or(k, "marks"));
    const SomJson *e = som_json_get(k, "expect");
    const SomJson *r = som_json_get(e, "refused");
    if (r != NULL && r->type == SOM_JSON_OBJECT)
      rcya_add(&codes, rcya_s(r, "code"));
    const SomJson *docs = som_json_get(som_json_get(e, "result"), "documents");
    for (size_t d = 0; d < som_json_array_len(docs); d++) {
      const SomJson *ch = som_json_get(som_json_array_at(docs, d), "changes");
      for (size_t j = 0; j < som_json_array_len(ch); j++)
        rcya_add(&kinds, rcya_s(som_json_array_at(ch, j), "kind"));
    }
  }
  const char *all_kinds[] = {"added", "removed", "moved", "changed"};
  const char *all_codes[] = {"fromDocuments", "toDocuments"};
  const char *all_marks[] = {"accept", "reject", "keep"};
  check(c, "diff.coverage.changeKinds", rcya_same_set(&kinds, all_kinds, 4),
        NULL);
  check(c, "diff.coverage.refusalCodes", rcya_same_set(&codes, all_codes, 2),
        NULL);
  check(c, "diff.coverage.marks", rcya_same_set(&marks, all_marks, 3), NULL);
  som_strlist_free(&kinds);
  som_strlist_free(&codes);
  som_strlist_free(&marks);

  char *log = diff_log(cases, outcomes);
  cj_check_log(c, "diff", "diff", log, rcya_update("UPDATE_DIFF"));
  free(log);
  rcya_outcomes_free(outcomes, n);
  rcya_ctx_free(&ctx);
  som_json_free(data);
}
