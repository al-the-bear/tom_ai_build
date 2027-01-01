/* Review annotations in the YAML form behave exactly as in the Markdown
 * rendition (SOM §11.9, §12): `review_form_cases.json`, included by
 * tests/conformance.c before main. Each case runs its ops once on the
 * document read from the YAML form of `state` and once on the document read
 * from its Markdown rendition; the results and the renditions of the two must
 * be equal byte for byte. A team-round case builds each copy in either form,
 * merges the copies with the runtime's review merge and compares the merged
 * renditions and reports. A port of the Dart reference's
 * `_runReviewFormCase` (the TypeScript runner's `_runReviewFormCase`).
 *
 * Uses the helpers of conformance.c (check, read_json, byte_diff, json_canon,
 * json_text_canon, heap_doc_from_json, release_doc, run_annotation_op,
 * fixed_clock, CORPUS_NOW, member_from_json). */

/* The two forms a document is read from. */
typedef enum { RF_YAML, RF_MARKDOWN } RfForm;

/* The YAML form of `d` (modelVersion 1.0). Owned; NULL with `*err`. */
static char *rf_yaml_of(const SpecDocument *d, const SomMetaTree *tree,
                        char **err) {
  return encode_yaml(d, tree, MODEL_VERSION, err);
}

/* The rendition of `d`: the Markdown export of the model's first root. */
static char *rf_rendition_of(const SpecModel *model, const SpecDocument *d) {
  return spec_markdown_export_root(model, d, &model->roots[0], NULL);
}

/* `d` written in `form` and read back: a new heap document (release with
 * release_doc); NULL with `*err` (owned) when it does not read back. */
static SpecDocument *rf_read(RfForm form, const SpecModel *model,
                             const SomMetaTree *tree, const SpecDocument *d,
                             char **err) {
  if (form == RF_YAML) {
    char *yaml = rf_yaml_of(d, tree, err);
    if (yaml == NULL)
      return NULL;
    SpecYamlContents contents;
    int ok = decode_yaml(yaml, tree, &contents, err);
    free(yaml);
    if (!ok)
      return NULL;
    SpecDocument *out = malloc(sizeof(SpecDocument));
    *out = contents.document;
    spec_document_init(&contents.document);
    spec_yaml_contents_free(&contents);
    return out;
  }
  char *md = rf_rendition_of(model, d);
  SpecMarkdownImport imported;
  spec_document_from_markdown(md, model, &imported);
  free(md);
  if (imported.result.rejections_len > 0) {
    spec_markdown_import_free(&imported);
    *err = som_strdup("the fixture does not read back from its rendition");
    return NULL;
  }
  SpecDocument *out = imported.document;
  imported.document = NULL;
  spec_markdown_import_free(&imported);
  return out;
}

/* The annotation ops of `ops[from, to)` run on `d` through one annotation
 * API with the corpus clock, as Dart's `_applyAnnotationOps`; each result
 * appended to `b` (comma-separated, `*first` tracking the first). */
static void rf_flush(const SpecModel *model, const SomMetaTree *tree,
                     SpecDocument *d, const SomJson *ops, size_t from,
                     size_t to, SomBuf *b, int *first) {
  if (from >= to)
    return;
  SpecReviewAnnotations api = spec_review_annotations_make_with_clock(
      d, NULL, fixed_clock, (void *)CORPUS_NOW);
  for (size_t k = from; k < to; k++) {
    SpecDocument *stripped = NULL;
    char *r = run_annotation_op(model, tree, &api, som_json_array_at(ops, k),
                                &stripped, 0);
    if (!*first)
      som_buf_putc(b, ',');
    *first = 0;
    if (r == NULL) {
      char *canon = doc_canonical(stripped);
      som_buf_puts(b, canon);
      free(canon);
      release_doc(stripped);
    } else {
      som_buf_puts(b, r);
      free(r);
    }
  }
}

/* `ops` applied to `d` as a reviewer types them into a copy: `setContent` and
 * `setFormField` written plainly (result null), every other op through the
 * annotation ops, flushed in order. Returns the results as a JSON array text
 * (owned). */
static char *rf_apply(const SpecModel *model, const SomMetaTree *tree,
                      SpecDocument *d, const SomJson *ops) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '[');
  int first = 1;
  size_t pending = 0;
  size_t n = som_json_array_len(ops);
  for (size_t k = 0; k < n; k++) {
    const SomJson *op = som_json_array_at(ops, k);
    const char *name = som_json_str_or(op, "op");
    int content = strcmp(name, "setContent") == 0;
    if (!content && strcmp(name, "setFormField") != 0)
      continue;
    rf_flush(model, tree, d, ops, pending, k, &b, &first);
    pending = k + 1;
    if (content)
      spec_document_set_content(d, som_json_str_or(op, "path"),
                                som_json_str_or(op, "text"));
    else
      spec_document_set_form_field(d, som_json_str_or(op, "path"),
                                   som_json_str_or(op, "field"),
                                   som_json_str_or(op, "text"));
    if (!first)
      som_buf_putc(&b, ',');
    first = 0;
    som_buf_puts(&b, "null");
  }
  rf_flush(model, tree, d, ops, pending, n, &b, &first);
  som_buf_putc(&b, ']');
  char *raw = som_buf_take(&b);
  char *canon = json_text_canon(raw);
  free(raw);
  return canon;
}

/* A team round merged in `form`: the rendition, YAML form and report of the
 * merged document (each owned). Returns 0 with `*err` on failure. */
static int rf_merge(RfForm form, const SpecModel *model,
                    const SomMetaTree *tree, const SomJson *kase,
                    char **rendition, char **yaml, char **report, char **err) {
  const SomJson *team = som_json_get(kase, "team");
  size_t tn = som_json_array_len(team);
  SpecReviewMember *members = calloc(tn ? tn : 1, sizeof(*members));
  for (size_t i = 0; i < tn; i++)
    members[i] = member_from_json(som_json_array_at(team, i));
  SpecReviewMergeOptions options = {members, tn, "2026-11-07", "alice", NULL};
  const SomJson *copies = som_json_get(kase, "copies");
  size_t cn = som_json_array_len(copies);
  SpecDocument **docs = calloc(cn ? cn : 1, sizeof(*docs));
  SpecReviewedDocument *cs = calloc(cn ? cn : 1, sizeof(*cs));
  int ok = 1;
  SpecDocument *state = heap_doc_from_json(som_json_get(kase, "state"));
  SpecDocument *base = rf_read(form, model, tree, state, err);
  release_doc(state);
  ok = base != NULL;
  for (size_t i = 0; ok && i < cn; i++) {
    const SomJson *x = som_json_array_at(copies, i);
    state = heap_doc_from_json(som_json_get(kase, "state"));
    SpecDocument *d = rf_read(form, model, tree, state, err);
    release_doc(state);
    if (d == NULL) {
      ok = 0;
      break;
    }
    free(rf_apply(model, tree, d, som_json_get(x, "ops")));
    /* A returned copy arrives as a file in its own form. */
    docs[i] = rf_read(form, model, tree, d, err);
    release_doc(d);
    if (docs[i] == NULL) {
      ok = 0;
      break;
    }
    cs[i].member = member_from_json(x);
    cs[i].document = docs[i];
  }
  if (ok) {
    SpecDocument merged;
    SpecReviewMergeReport rep;
    SpecReviewMergeError merr;
    spec_review_merge_error_init(&merr);
    ok = spec_review_merge_documents(model, base, cs, cn, &options, &merged,
                                     &rep, &merr);
    if (ok) {
      *rendition = rf_rendition_of(model, &merged);
      *yaml = rf_yaml_of(&merged, tree, err);
      char *j = spec_review_merge_report_to_json(&rep);
      *report = json_text_canon(j);
      free(j);
      ok = *yaml != NULL;
    } else {
      *err = som_strdup(merr.message ? merr.message : "merge refused");
    }
    spec_document_free(&merged);
    spec_review_merge_report_free(&rep);
    spec_review_merge_error_free(&merr);
  }
  release_doc(base);
  for (size_t i = 0; i < cn; i++)
    release_doc(docs[i]);
  free(docs);
  free(cs);
  free(members);
  return ok;
}

/* One case, as Dart's `_runReviewFormCase`: the expect form as canonical JSON
 * text (owned), `*same` its `sameAsMarkdown`. NULL with `*err` on failure. */
static char *rf_run_case(const SpecModel *model, const SomMetaTree *tree,
                         const SomJson *kase, int *same, char **err) {
  SomBuf b;
  som_buf_init(&b);
  if (som_json_get(kase, "copies") == NULL) {
    SpecDocument *sy = heap_doc_from_json(som_json_get(kase, "state"));
    SpecDocument *sm = heap_doc_from_json(som_json_get(kase, "state"));
    SpecDocument *y = rf_read(RF_YAML, model, tree, sy, err);
    SpecDocument *m =
        y == NULL ? NULL : rf_read(RF_MARKDOWN, model, tree, sm, err);
    release_doc(sy);
    release_doc(sm);
    if (y == NULL || m == NULL) {
      release_doc(y);
      release_doc(m);
      som_buf_free(&b);
      return NULL;
    }
    const SomJson *ops = som_json_get(kase, "ops");
    char *ry = rf_apply(model, tree, y, ops);
    char *rm = rf_apply(model, tree, m, ops);
    SpecDocument *again = rf_read(RF_YAML, model, tree, y, err);
    char *yaml = again == NULL ? NULL : rf_yaml_of(y, tree, err);
    char *rendition = NULL, *rendition_m = NULL;
    if (yaml != NULL) {
      rendition = rf_rendition_of(model, again);
      rendition_m = rf_rendition_of(model, m);
      *same = strcmp(ry, rm) == 0 && strcmp(rendition, rendition_m) == 0;
      som_buf_puts(&b, "{\"results\":");
      som_buf_puts(&b, ry);
      som_buf_puts(&b, ",\"yaml\":");
      char *q = som_json_encode_str(yaml);
      som_buf_puts(&b, q);
      free(q);
      som_buf_puts(&b, ",\"rendition\":");
      q = som_json_encode_str(rendition);
      som_buf_puts(&b, q);
      free(q);
      som_buf_puts(&b, ",\"sameAsMarkdown\":");
      som_buf_puts(&b, *same ? "true" : "false");
      som_buf_putc(&b, '}');
    }
    free(ry);
    free(rm);
    free(yaml);
    free(rendition);
    free(rendition_m);
    release_doc(again);
    release_doc(y);
    release_doc(m);
    if (rendition == NULL) {
      som_buf_free(&b);
      return NULL;
    }
  } else {
    char *yr = NULL, *yy = NULL, *yrep = NULL;
    char *mr = NULL, *my = NULL, *mrep = NULL;
    int ok = rf_merge(RF_YAML, model, tree, kase, &yr, &yy, &yrep, err) &&
             rf_merge(RF_MARKDOWN, model, tree, kase, &mr, &my, &mrep, err);
    if (ok) {
      *same = strcmp(yr, mr) == 0 && strcmp(yrep, mrep) == 0;
      som_buf_puts(&b, "{\"yaml\":");
      char *q = som_json_encode_str(yy);
      som_buf_puts(&b, q);
      free(q);
      som_buf_puts(&b, ",\"rendition\":");
      q = som_json_encode_str(yr);
      som_buf_puts(&b, q);
      free(q);
      som_buf_puts(&b, ",\"report\":");
      som_buf_puts(&b, yrep);
      som_buf_puts(&b, ",\"sameAsMarkdown\":");
      som_buf_puts(&b, *same ? "true" : "false");
      som_buf_putc(&b, '}');
    }
    free(yr);
    free(yy);
    free(yrep);
    free(mr);
    free(my);
    free(mrep);
    if (!ok) {
      som_buf_free(&b);
      return NULL;
    }
  }
  char *raw = som_buf_take(&b);
  char *canon = json_text_canon(raw);
  free(raw);
  return canon;
}

/* review_form_cases.json: each case equals its `expect`, and its YAML and
 * Markdown sides agree (`sameAsMarkdown`). */
static void test_review_form(Checker *c, const SpecModel *model,
                             const SomMetaTree *tree) {
  SomJson *table = read_json("review_form_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "reviewForm.cases", n > 0, "no cases in review_form_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char label[512], tag[640];
    snprintf(label, sizeof(label), "reviewForm[%s]",
             som_json_str_or(kase, "name"));
    int same = 0;
    char *err = NULL;
    char *got = rf_run_case(model, tree, kase, &same, &err);
    if (got == NULL) {
      char detail[1024];
      snprintf(detail, sizeof(detail), "threw %s", err ? err : "(no message)");
      check(c, label, 0, detail);
      free(err);
      continue;
    }
    snprintf(tag, sizeof(tag), "%s.sameAsMarkdown", label);
    check(c, tag, same, "the YAML and Markdown forms differ");
    char *want = json_canon(som_json_get(kase, "expect"));
    char *d = byte_diff(label, got, want);
    check(c, label, strcmp(got, want) == 0, d);
    free(d);
    free(want);
    free(got);
    free(err);
  }
  som_json_free(table);
}
