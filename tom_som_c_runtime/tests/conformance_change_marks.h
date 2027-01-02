/* The release-change-marks tier of the conformance corpus (SOM §11.9.3
 * *Release change marks*, SOM §11.9.5, SOM §11.9.6, SOM §11.2 `changes`),
 * included by tests/conformance.c: the two case files the Dart reference
 * (`change_mark_case_runner.dart`) builds, replayed as it replays them:
 *
 *  - `release_mark_cases.json` — the notation read: the change-item token
 *    parsed, listed, validated, never decided in a review; log
 *    `golden/release_marks/c.log`;
 *  - `change_write_cases.json` — the write path (SpecChangeWriter,
 *    spec_change_mark_text, spec_change_mode) and the writers on it; log
 *    `golden/change_write/c.log`.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included), and each log against the committed `c.log` and byte for byte
 * against `dart.log`. `UPDATE_CHANGE_MARKS=1` rewrites both `c.log` files.
 *
 * Uses the helpers of conformance_release.h (RelCtx). */

#include <stdarg.h>

static char *fmt(const char *f, ...) {
  va_list ap;
  va_start(ap, f);
  int n = vsnprintf(NULL, 0, f, ap);
  va_end(ap);
  char *out = malloc((size_t)(n < 0 ? 0 : n) + 1);
  va_start(ap, f);
  vsnprintf(out, (size_t)(n < 0 ? 0 : n) + 1, f, ap);
  va_end(ap);
  return out;
}

/* The strip_merge_cases.json runner's helpers (tests/conformance.c). */
static int strip_case_options(const SomJson *c, SpecStripOptions *o,
                              char **error);
static char *apply_case_edits(const char *text, const SomJson *edits,
                              const char **error);

#define CM_SBP_FILE "change_marks/change_marks.sbp.tomspecs.yaml"
#define CM_PRM_FILE "release/release.prm.tomspecs.yaml"

typedef struct {
  RelCtx rel;
  SpecSchemaResolver *schemas;
} CmCtx;

/* The document of the corpus file `file` (unbound) with `edits` applied
 * (heap). */
static SpecDocument *cm_load(CmCtx *ctx, const char *file,
                             const SomJson *edits) {
  SpecDocument *d = rel_load(&ctx->rel, file);
  spec_document_set_embedded_binding(d, NULL);
  for (size_t i = 0; i < som_json_array_len(edits); i++) {
    const SomJson *e = som_json_array_at(edits, i);
    const char *p = som_json_str_or(e, "path");
    const char *op = som_json_str_or(e, "op");
    if (strcmp(op, "content") == 0) {
      spec_document_set_content(d, p, som_json_str_or(e, "value"));
    } else if (strcmp(op, "formField") == 0) {
      spec_document_set_form_field(d, p, som_json_str_or(e, "field"),
                                   som_json_str_or(e, "value"));
    } else if (strcmp(op, "headline") == 0) {
      spec_document_set_headline(d, p, som_json_str_or(e, "value"));
    } else if (strcmp(op, "changes") == 0) {
      SomStrList v;
      cj_str_list(som_json_get(e, "value"), &v);
      spec_document_set_changes(d, p, &v);
      som_strlist_free(&v);
    } else if (strcmp(op, "embedded") == 0) {
      spec_set_embedded(d, p, som_json_get(e, "value"), ctx->rel.model,
                        ctx->schemas, NULL);
    } else if (strcmp(op, "removeItem") == 0) {
      spec_document_remove_list_item(d, p);
    } else {
      fprintf(stderr, "unknown edit %s\n", op);
      exit(3);
    }
  }
  return d;
}

/* The store entries of `doc`, flattened (`content|<path>`, ...), sorted by
 * key: `keys[i]` → `values[i]`. */
typedef struct {
  SomStrList keys, values;
} CmStores;

static void cm_put(CmStores *s, char *key, const char *value) {
  som_strlist_push(&s->keys, key);
  som_strlist_push_copy(&s->values, value);
}

static void cm_stores(const SpecDocument *doc, CmStores *out) {
  som_strlist_init(&out->keys);
  som_strlist_init(&out->values);
  SomStrList paths;
  spec_document_content_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++)
    cm_put(out, fmt("content|%s", paths.items[i]),
           spec_document_content(doc, paths.items[i]));
  som_strlist_free(&paths);
  spec_document_form_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    SomStrList fields;
    spec_document_form_field_names(doc, paths.items[i], &fields);
    for (size_t f = 0; f < fields.len; f++)
      cm_put(out, fmt("forms|%s|%s", paths.items[i], fields.items[f]),
             spec_document_form_field(doc, paths.items[i], fields.items[f]));
    som_strlist_free(&fields);
  }
  som_strlist_free(&paths);
  spec_document_headline_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++)
    cm_put(out, fmt("headlines|%s", paths.items[i]),
           spec_document_headline(doc, paths.items[i]));
  som_strlist_free(&paths);
  spec_document_list_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++) {
    const SomStrList *items = spec_document_list_items(doc, paths.items[i]);
    SomBuf b;
    som_buf_init(&b);
    for (size_t k = 0; items != NULL && k < items->len; k++) {
      if (k > 0)
        som_buf_putc(&b, ',');
      som_buf_puts(&b, items->items[k]);
      const char *id = spec_document_item_section_id(doc, items->items[k]);
      if (id != NULL) {
        som_buf_putc(&b, '=');
        som_buf_puts(&b, id);
      }
    }
    char *v = som_buf_take(&b);
    cm_put(out, fmt("lists|%s", paths.items[i]), v);
    free(v);
  }
  som_strlist_free(&paths);
  spec_document_code_spec_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++)
    cm_put(out, fmt("codeSpecs|%s", paths.items[i]),
           spec_document_code_spec(doc, paths.items[i]));
  som_strlist_free(&paths);
  spec_document_units_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++)
    cm_put(out, fmt("units|%s", paths.items[i]),
           spec_document_units(doc, paths.items[i]));
  som_strlist_free(&paths);
  spec_document_changes_paths(doc, &paths);
  for (size_t i = 0; i < paths.len; i++)
    cm_put(out, fmt("changes|%s", paths.items[i]),
           spec_document_changes_text(doc, paths.items[i]));
  som_strlist_free(&paths);
  /* sort by key (byte order), values along */
  for (size_t i = 1; i < out->keys.len; i++) {
    char *k = out->keys.items[i], *v = out->values.items[i];
    size_t j = i;
    while (j > 0 && strcmp(out->keys.items[j - 1], k) > 0) {
      out->keys.items[j] = out->keys.items[j - 1];
      out->values.items[j] = out->values.items[j - 1];
      j--;
    }
    out->keys.items[j] = k;
    out->values.items[j] = v;
  }
}

static void cm_stores_free(CmStores *s) {
  som_strlist_free(&s->keys);
  som_strlist_free(&s->values);
}

static const char *cm_value(const CmStores *s, const char *key) {
  for (size_t i = 0; i < s->keys.len; i++) {
    if (strcmp(s->keys.items[i], key) == 0)
      return s->values.items[i];
  }
  return NULL;
}

/* The entries `after` changed against `before`, `[key, before, after]`. */
static char *cm_diff(const CmStores *before, const SpecDocument *after) {
  CmStores now;
  cm_stores(after, &now);
  SomStrList keys;
  som_strlist_copy(&keys, &before->keys);
  for (size_t i = 0; i < now.keys.len; i++) {
    if (!som_strlist_contains(&keys, now.keys.items[i]))
      som_strlist_push_copy(&keys, now.keys.items[i]);
  }
  for (size_t i = 1; i < keys.len; i++) {
    char *k = keys.items[i];
    size_t j = i;
    while (j > 0 && strcmp(keys.items[j - 1], k) > 0) {
      keys.items[j] = keys.items[j - 1];
      j--;
    }
    keys.items[j] = k;
  }
  CjOut rows;
  cj_arr(&rows);
  for (size_t i = 0; i < keys.len; i++) {
    const char *b = cm_value(before, keys.items[i]);
    const char *a = cm_value(&now, keys.items[i]);
    if ((b == NULL) == (a == NULL) && (b == NULL || strcmp(a, b) == 0))
      continue;
    CjOut row;
    cj_arr(&row);
    cj_push(&row, cj_str(keys.items[i]));
    cj_push(&row, cj_opt_str(b));
    cj_push(&row, cj_opt_str(a));
    cj_push(&rows, cj_take(&row));
  }
  som_strlist_free(&keys);
  cm_stores_free(&now);
  return cj_take(&rows);
}

/* A change context of the case's `context` (strings borrowed from `co`;
 * `items` owned by the caller). */
static SpecChangeContext cm_context(const SomJson *co, SomStrList *items) {
  cj_str_list(som_json_get(co, "changeItems"), items);
  SpecChangeContext c = {items, cj_str_at(co, "author"), cj_str_at(co, "at")};
  return c;
}

static SomValue cm_value_of(const SomJson *v) {
  if (cj_is_null(v))
    return som_value_none();
  switch (v->type) {
  case SOM_JSON_INT:
    return som_value_int(v->as.integer);
  case SOM_JSON_FLOAT:
    return som_value_double(v->as.real);
  case SOM_JSON_BOOL:
    return som_value_bool(v->as.boolean);
  case SOM_JSON_STR:
    return som_value_str(v->as.str);
  default: {
    char *t = cj_text(v);
    SomValue out = som_value_str(t);
    free(t);
    return out;
  }
  }
}

static char *cm_marks_json(const SpecReviewAnnotations *api) {
  SpecMarkEntryList marks;
  spec_review_annotations_list_marks(api, NULL, &marks);
  CjOut a;
  cj_arr(&a);
  for (size_t i = 0; i < marks.len; i++)
    cj_push(&a, spec_mark_entry_to_team_json(&marks.items[i]));
  spec_mark_entry_list_free(&marks);
  return cj_take(&a);
}

/* The outcome of a refused review-annotations operation. */
static void cm_put_review_error(CjOut *o, const SpecReviewAnnotationError *e) {
  if (e->refusal_code != NULL) {
    SpecChangeRefusal r = {e->refusal_code, e->message, e->refusal_path,
                           e->refusal_field};
    cj_put(o, "refused", spec_change_refusal_to_json(&r));
  } else {
    cj_put(o, "error", cj_str(e->message != NULL ? e->message : ""));
  }
}

/* The outcome of a refused change-writer operation. */
static void cm_put_refusal(CjOut *o, const SpecChangeRefusal *r) {
  if (r->code != NULL)
    cj_put(o, "refused", spec_change_refusal_to_json(r));
  else
    cj_put(o, "error", cj_str(r->message != NULL ? r->message : ""));
}

/* The outcome of case `c` of `release_mark_cases.json`. */
static char *cm_release_mark_case(const SomJson *c, CmCtx *ctx) {
  const char *kind = som_json_str_or(c, "kind");
  CjOut o;
  cj_obj(&o);
  if (strcmp(kind, "text") == 0) {
    const char *v = som_json_str_or(c, "value");
    const char *op = som_json_str_or(c, "op");
    char *text;
    if (strcmp(op, "acceptAll") == 0)
      text = spec_decide_all_marks_text(v, 1);
    else if (strcmp(op, "rejectAll") == 0)
      text = spec_decide_all_marks_text(v, 0);
    else if (strcmp(op, "applyAccept") == 0)
      text = spec_apply_inline_marks_text(v, 1);
    else if (strcmp(op, "applyReject") == 0)
      text = spec_apply_inline_marks_text(v, 0);
    else if (strcmp(op, "applyAcceptSkip") == 0)
      text = spec_apply_inline_marks_text_skip(v, 1, 1);
    else if (strcmp(op, "strip") == 0)
      text = spec_strip_annotations_text(v);
    else if (strcmp(op, "acceptRelease") == 0)
      text = spec_accept_release_changes_text(v);
    else if (strcmp(op, "rejectRelease") == 0)
      text = spec_reject_release_changes_text(v);
    else if (strcmp(op, "releaseClean") == 0)
      text = spec_release_clean_text(v);
    else if (strcmp(op, "removeBlocks") == 0)
      text = spec_remove_annotation_blocks_text(v);
    else {
      fprintf(stderr, "unknown op %s\n", op);
      exit(3);
    }
    cj_put(&o, "text", cj_str(text));
    cj_put(&o, "hasReleaseChanges", cj_bool(spec_has_release_change_marks(v)));
    free(text);
    return cj_take(&o);
  }
  if (strcmp(kind, "list") == 0) {
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    SpecReviewAnnotations api = spec_review_annotations_make(d, "SBP");
    cj_put(&o, "marks", cm_marks_json(&api));
    SpecReviewAnnotationList all;
    spec_review_annotations_list(&api, &all);
    CjOut anns;
    cj_arr(&anns);
    for (size_t i = 0; i < all.len; i++) {
      if (all.items[i].kind == SPEC_REVIEW_ANNOTATION_MARK)
        cj_push(&anns, spec_review_annotation_to_team_json(&all.items[i]));
    }
    spec_review_annotation_list_free(&all);
    cj_put(&o, "annotations", cj_take(&anns));
    SpecReviewAnnotationCounts counts = spec_review_annotations_counts(&api);
    cj_put(&o, "counts", spec_review_annotation_counts_to_json(&counts));
    rel_doc_free(d);
    return cj_take(&o);
  }
  if (strcmp(kind, "roundTrip") == 0) {
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    const SomMetaTree *tree = rel_tree(&ctx->rel, "D00SolutionBlueprint");
    char *yaml = rel_encode(d, tree);
    const SpecRoot *root = NULL;
    for (size_t r = 0; r < ctx->rel.model->roots_len; r++) {
      if (strcmp(ctx->rel.model->roots[r].type, "D00SolutionBlueprint") == 0)
        root = &ctx->rel.model->roots[r];
    }
    char *err = NULL;
    char *markdown = spec_markdown_export_root(ctx->rel.model, d, root, &err);
    SpecDocument *back = rel_from_markdown(&ctx->rel, markdown);
    char *again = rel_encode(back, tree);
    cj_put(&o, "yaml", cj_str(yaml));
    cj_put(&o, "markdown", cj_str(markdown));
    cj_put(&o, "again", cj_bool(strcmp(again, yaml) == 0));
    free(again);
    rel_doc_free(back);
    free(markdown);
    free(yaml);
    rel_doc_free(d);
    return cj_take(&o);
  }
  if (strcmp(kind, "validate") == 0) {
    static const char *const codes[] = {
        "annotationMalformed",  "changeTokenWithoutMark",
        "changeTokenMalformed", "changeItemInvalid",
        "changesMalformed",     "embeddedSchema",
        "embeddedParse",        NULL};
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    SpecEmbeddedBinding *b = spec_embedded_binding_new(ctx->rel.model, NULL);
    spec_document_set_embedded_binding(d, b);
    spec_embedded_binding_release(b);
    SpecValidationErrors errs;
    validate_document_with_schemas(ctx->rel.model, d, ctx->schemas, &errs);
    CjOut a;
    cj_arr(&a);
    for (size_t i = 0; i < errs.len; i++) {
      int wanted = 0;
      for (size_t k = 0; codes[k] != NULL && !wanted; k++)
        wanted = strcmp(codes[k], errs.items[i].code) == 0;
      if (!wanted)
        continue;
      CjOut e;
      cj_obj(&e);
      cj_put(&e, "path", cj_str(errs.items[i].path));
      cj_put(&e, "code", cj_str(errs.items[i].code));
      cj_put(&e, "message", cj_str(errs.items[i].message));
      cj_push(&a, cj_take(&e));
    }
    cj_put(&o, "errors", cj_take(&a));
    spec_validation_errors_free(&errs);
    rel_doc_free(d);
    return cj_take(&o);
  }
  if (strcmp(kind, "decide") == 0) {
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    CmStores before;
    cm_stores(d, &before);
    const SomJson *co = som_json_get(c, "context");
    SpecReviewAnnotations api = spec_review_annotations_make(d, NULL);
    SpecChangeWriter *writer = NULL;
    SomStrList items;
    som_strlist_init(&items);
    if (!cj_is_null(co)) {
      som_strlist_free(&items);
      SpecChangeContext cc = cm_context(co, &items);
      SpecChangeRefusal r;
      spec_change_refusal_init(&r);
      writer = spec_change_writer_new(d, &cc, ctx->rel.model, ctx->schemas,
                                      NULL, NULL, &r);
      if (writer == NULL) {
        fprintf(stderr, "decide: the writer was refused: %s\n", r.message);
        exit(3);
      }
      api.change_writer = writer;
    }
    const char *op = som_json_str_or(c, "op");
    SpecMarkReport report;
    spec_mark_report_init(&report);
    SpecReviewAnnotationError err;
    spec_review_annotation_error_init(&err);
    int ok = 1;
    if (strcmp(op, "acceptAll") == 0) {
      ok = spec_review_annotations_accept_all_marks_checked(
          &api, cj_str_at(c, "path"), &report, &err);
    } else if (strcmp(op, "rejectAll") == 0) {
      spec_review_annotations_reject_all_marks(&api, cj_str_at(c, "path"),
                                               &report);
    } else if (strcmp(op, "removeAll") == 0) {
      ok = spec_review_annotations_remove_all_annotations(&api, &report, &err);
    } else if (strcmp(op, "decideMarks") == 0) {
      const SomJson *ds = som_json_get(c, "decisions");
      size_t n = ds->as.object.len;
      SpecMarkDecisionItem *decisions =
          calloc(n + 1, sizeof(SpecMarkDecisionItem));
      for (size_t k = 0; k < n; k++) {
        decisions[k].id = ds->as.object.members[k].key;
        spec_mark_decision_parse(
            som_json_as_str(ds->as.object.members[k].value),
            &decisions[k].decision);
      }
      char *revision = spec_review_annotations_revision(&api);
      ok = spec_review_annotations_decide_marks(&api, decisions, n, revision,
                                                &report, &err);
      free(revision);
      free(decisions);
    } else if (strcmp(op, "applyMark") == 0) {
      long long index = 0;
      som_json_as_i64(som_json_get(c, "index"), &index);
      ok = spec_review_annotations_apply_mark(
          &api, som_json_str_or(c, "path"), cj_str_at(c, "field"), index,
          som_json_bool_or(c, "accept"), &err);
    } else {
      fprintf(stderr, "unknown op %s\n", op);
      exit(3);
    }
    if (ok)
      cj_put(&o, "report", spec_mark_report_to_team_json(&report));
    else
      cm_put_review_error(&o, &err);
    cj_put(&o, "diff", cm_diff(&before, d));
    spec_review_annotation_error_free(&err);
    spec_mark_report_free(&report);
    spec_change_writer_free(writer);
    som_strlist_free(&items);
    cm_stores_free(&before);
    rel_doc_free(d);
    return cj_take(&o);
  }
  if (strcmp(kind, "propose") == 0) {
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    SpecReviewAnnotations api = spec_review_annotations_make(d, NULL);
    SpecMarkedChange result;
    SpecReviewAnnotationError err;
    spec_review_annotation_error_init(&err);
    if (spec_review_annotations_set_marked(
            &api, som_json_str_or(c, "path"), cj_str_at(c, "field"),
            som_json_str_or(c, "text"), cj_str_at(c, "author"),
            cj_str_at(c, "at"), &result, &err)) {
      cj_put(&o, "result", spec_marked_change_to_json(&result));
      spec_marked_change_free(&result);
    } else {
      cm_put_review_error(&o, &err);
    }
    spec_review_annotation_error_free(&err);
    cj_put(&o, "marks", cm_marks_json(&api));
    rel_doc_free(d);
    return cj_take(&o);
  }
  fprintf(stderr, "unknown case kind %s\n", kind);
  exit(3);
}

/* Applies the writer `op` with `w` (NULL: the document plainly) to `d`. */
static char *cm_writer_op(const SomJson *op, SpecDocument *d,
                          SpecChangeWriter *w, CmCtx *ctx) {
  const char *p = som_json_str_or(op, "path");
  const char *name = som_json_str_or(op, "op");
  CjOut o;
  cj_obj(&o);
  SpecChangeRefusal r;
  spec_change_refusal_init(&r);
  int ok = 1;
  if (strcmp(name, "setContent") == 0 || strcmp(name, "setFormField") == 0 ||
      strcmp(name, "setHeadline") == 0 || strcmp(name, "markAgainst") == 0) {
    const char *field =
        strcmp(name, "setFormField") == 0  ? som_json_str_or(op, "field")
        : strcmp(name, "setHeadline") == 0 ? SPEC_HEADLINE_FIELD
        : strcmp(name, "markAgainst") == 0 ? cj_str_at(op, "field")
                                           : NULL;
    if (w == NULL) {
      const char *text = som_json_str_or(op, "text");
      const char *now;
      if (field == NULL) {
        spec_document_set_content(d, p, text);
        now = spec_document_content(d, p);
      } else if (strcmp(field, SPEC_HEADLINE_FIELD) == 0) {
        spec_document_set_headline(d, p, text);
        now = spec_document_headline(d, p);
      } else {
        spec_document_set_form_field(d, p, field, text);
        now = spec_document_form_field(d, p, field);
      }
      cj_put(&o, "plain", cj_str(now != NULL ? now : ""));
    } else {
      SpecChangeMarkedText t;
      ok = strcmp(name, "markAgainst") == 0
               ? spec_change_writer_mark_against(
                     w, p, field, som_json_str_or(op, "earlier"), &t, &r)
               : spec_change_writer_set_value(
                     w, p, field, som_json_str_or(op, "text"), &t, &r);
      if (ok) {
        cj_put(&o, "result", spec_change_marked_text_to_json(&t));
        spec_change_marked_text_free(&t);
      }
    }
  } else if (strcmp(name, "addListItem") == 0) {
    const char *id = cj_str_at(op, "sectionId");
    char *item = NULL;
    if (w != NULL) {
      item = spec_change_writer_add_list_item(w, p, id, &r);
    } else if (id != NULL) {
      SpecSectionIdError e;
      spec_section_id_error_init(&e);
      item = spec_document_add_list_item_with_section_id(d, p, id, &e);
      spec_section_id_error_free(&e);
    } else {
      item = spec_document_add_list_item(d, p);
    }
    ok = item != NULL;
    if (ok)
      cj_put(&o, "path", cj_str(item));
    free(item);
  } else if (strcmp(name, "removeListItem") == 0) {
    cj_put(&o, "ok",
           cj_bool(w == NULL ? spec_document_remove_list_item(d, p)
                             : spec_change_writer_remove_list_item(w, p)));
  } else if (strcmp(name, "moveListItem") == 0) {
    long long to = 0;
    som_json_as_i64(som_json_get(op, "toIndex"), &to);
    SpecListItemMove move;
    if (w == NULL) {
      SpecListMoveError me;
      spec_list_move_error_init(&me);
      ok = spec_document_move_list_item(d, ctx->rel.model, p, to,
                                        cj_str_at(op, "toList"), &move, &me);
      if (!ok)
        r.message = som_strdup(me.message != NULL ? me.message : "");
      spec_list_move_error_free(&me);
    } else {
      ok = spec_change_writer_move_list_item(
          w, ctx->rel.model, p, to, cj_str_at(op, "toList"), &move, &r);
    }
    if (ok)
      cj_put(&o, "path", cj_str(move.path));
    spec_list_item_move_free(&move);
  } else if (strcmp(name, "setItemSectionId") == 0) {
    if (w == NULL) {
      SpecSectionIdError e;
      spec_section_id_error_init(&e);
      spec_document_set_item_section_id(d, p, som_json_str_or(op, "sectionId"),
                                        &e);
      spec_section_id_error_free(&e);
    } else {
      ok = spec_change_writer_set_item_section_id(
          w, p, som_json_str_or(op, "sectionId"), &r);
    }
    if (ok)
      cj_put(&o, "ok", som_strdup("true"));
  } else if (strcmp(name, "clearSection") == 0) {
    if (w == NULL)
      spec_document_remove_values_under(d, p);
    else
      ok = spec_change_writer_clear_section(w, p, &r);
    if (ok)
      cj_put(&o, "ok", som_strdup("true"));
  } else if (strcmp(name, "setEmbedded") == 0) {
    if (w == NULL) {
      SpecEmbeddedError e;
      spec_embedded_error_init(&e);
      ok = spec_set_embedded(d, p, som_json_get(op, "value"), ctx->rel.model,
                             ctx->schemas, &e);
      if (!ok)
        r.message = fmt("%s: %s", e.code, e.message);
      spec_embedded_error_free(&e);
    } else {
      ok = spec_change_writer_set_embedded(w, p, som_json_get(op, "value"), &r);
    }
    if (ok) {
      const char *now = spec_document_content(d, p);
      cj_put(&o, "text", cj_str(now != NULL ? now : ""));
    }
  } else {
    fprintf(stderr, "unknown op %s\n", name);
    exit(3);
  }
  if (!ok) {
    som_buf_free(&o.b);
    cj_obj(&o);
    cm_put_refusal(&o, &r);
  }
  spec_change_refusal_free(&r);
  return cj_take(&o);
}

/* The outcome of case `c` of `change_write_cases.json`. */
static char *cm_change_write_case(const SomJson *c, CmCtx *ctx) {
  const char *kind = som_json_str_or(c, "kind");
  CjOut o;
  cj_obj(&o);
  if (strcmp(kind, "text") == 0) {
    SomStrList items;
    cj_str_list(som_json_get(c, "changeItems"), &items);
    SpecChangeMarkedText t = spec_change_mark_text(
        som_json_str_or(c, "current"), som_json_str_or(c, "text"), &items,
        cj_str_at(c, "author"), cj_str_at(c, "at"), 0);
    som_strlist_free(&items);
    som_buf_free(&o.b);
    char *out = spec_change_marked_text_to_json(&t);
    spec_change_marked_text_free(&t);
    return out;
  }
  if (strcmp(kind, "mode") == 0) {
    SpecDocument *prm = cm_load(ctx, CM_PRM_FILE, som_json_get(c, "prmEdits"));
    SpecRelease *r = spec_release_of_prm(ctx->rel.model, prm);
    SpecChangeMode mode;
    SpecChangeRefusal refusal;
    spec_change_refusal_init(&refusal);
    if (spec_change_mode(r, som_json_bool_or(c, "allowReleased"), &mode,
                         &refusal))
      cj_put(&o, "mode", cj_str(spec_change_mode_name(mode)));
    else
      cj_put(&o, "refused", spec_change_refusal_to_json(&refusal));
    spec_change_refusal_free(&refusal);
    if (r != NULL) {
      spec_release_free(r);
      free(r);
    }
    rel_doc_free(prm);
    return cj_take(&o);
  }
  if (strcmp(kind, "writer") == 0) {
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    CmStores before;
    cm_stores(d, &before);
    SpecChangeWriter *w = NULL;
    SpecChangeRefusal refusal;
    spec_change_refusal_init(&refusal);
    const SomJson *prm = som_json_get(c, "prm");
    const SomJson *co = som_json_get(c, "context");
    SomStrList items;
    som_strlist_init(&items);
    int ok;
    if (cj_is_null(prm)) {
      som_strlist_free(&items);
      SpecChangeContext cc = cm_context(co, &items);
      w = spec_change_writer_new(d, &cc, ctx->rel.model, ctx->schemas, NULL,
                                 NULL, &refusal);
      ok = w != NULL;
    } else {
      SpecDocument *prm_doc =
          cm_load(ctx, CM_PRM_FILE, som_json_get(prm, "edits"));
      SpecRelease *release = spec_release_of_prm(ctx->rel.model, prm_doc);
      SpecChangeContext cc;
      if (!cj_is_null(co)) {
        som_strlist_free(&items);
        cc = cm_context(co, &items);
      }
      ok = spec_change_writer_for_release(
          d, release, cj_is_null(co) ? NULL : &cc,
          som_json_bool_or(prm, "allowReleased"), ctx->rel.model, ctx->schemas,
          &w, &refusal);
      if (release != NULL) {
        spec_release_free(release);
        free(release);
      }
      rel_doc_free(prm_doc);
    }
    if (!ok) {
      cj_put(&o, "writer", cj_str("refused"));
      cj_put(&o, "refused", spec_change_refusal_to_json(&refusal));
      cj_put(&o, "outcomes", som_strdup("[]"));
      cj_put(&o, "diff", som_strdup("[]"));
    } else {
      cj_put(&o, "writer", cj_str(w != NULL ? "marked" : "plain"));
      CjOut outs;
      cj_arr(&outs);
      const SomJson *ops = som_json_get(c, "ops");
      for (size_t i = 0; i < som_json_array_len(ops); i++)
        cj_push(&outs, cm_writer_op(som_json_array_at(ops, i), d, w, ctx));
      cj_put(&o, "outcomes", cj_take(&outs));
      cj_put(&o, "diff", cm_diff(&before, d));
    }
    spec_change_refusal_free(&refusal);
    spec_change_writer_free(w);
    som_strlist_free(&items);
    cm_stores_free(&before);
    rel_doc_free(d);
    return cj_take(&o);
  }
  if (strcmp(kind, "editor") == 0) {
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    CmStores before;
    cm_stores(d, &before);
    SomStrList items;
    SpecChangeContext cc = cm_context(som_json_get(c, "context"), &items);
    SpecChangeWriter *writer = spec_change_writer_new(
        d, &cc, ctx->rel.model, ctx->schemas, NULL, NULL, NULL);
    SpecEditor editor = spec_editor_for_model(d, ctx->rel.model);
    editor.schemas = ctx->schemas;
    editor.changes = writer;
    CjOut outs;
    cj_arr(&outs);
    const SomJson *ops = som_json_get(c, "ops");
    for (size_t i = 0; i < som_json_array_len(ops); i++) {
      const SomJson *op = som_json_array_at(ops, i);
      const char *p = som_json_str_or(op, "path");
      const char *name = som_json_str_or(op, "op");
      CjOut out;
      cj_obj(&out);
      char *err = NULL;
      int ok = 1;
      spec_editor_free(&editor);
      if (strcmp(name, "setValue") == 0) {
        SomValue v = cm_value_of(som_json_get(op, "value"));
        ok = spec_editor_set_value(&editor, p, &v, &err);
        som_value_free(&v);
        if (ok)
          cj_put(&out, "ok", som_strdup("true"));
      } else if (strcmp(name, "setFormValue") == 0) {
        SomValue v = cm_value_of(som_json_get(op, "value"));
        ok = spec_editor_set_form_value(&editor, p,
                                        som_json_str_or(op, "field"), &v, &err);
        som_value_free(&v);
        if (ok)
          cj_put(&out, "ok", som_strdup("true"));
      } else if (strcmp(name, "setHeadline") == 0) {
        const char *v = cj_str_at(op, "value");
        ok = spec_editor_set_headline(&editor, p, v != NULL ? v : "", &err);
        if (ok)
          cj_put(&out, "ok", som_strdup("true"));
      } else if (strcmp(name, "addListItem") == 0) {
        const char *id = cj_str_at(op, "sectionId");
        char *item = NULL;
        ok = spec_editor_add_list_item(&editor, p, id != NULL ? id : "", 0, 0,
                                       &item, NULL, &err);
        if (ok)
          cj_put(&out, "path", cj_str(item));
        free(item);
      } else if (strcmp(name, "removeListItem") == 0) {
        cj_put(&out, "ok", cj_bool(spec_editor_remove_list_item(&editor, p)));
      } else if (strcmp(name, "moveListItem") == 0) {
        long long to = 0;
        som_json_as_i64(som_json_get(op, "toIndex"), &to);
        SpecListItemMove move;
        ok = spec_editor_move_list_item(&editor, p, to, cj_str_at(op, "toList"),
                                        &move, &err);
        if (ok)
          cj_put(&out, "path", cj_str(move.path));
        spec_list_item_move_free(&move);
      } else if (strcmp(name, "clearSection") == 0) {
        ok = spec_editor_clear_section(&editor, p, &err);
        if (ok)
          cj_put(&out, "ok", som_strdup("true"));
      } else {
        fprintf(stderr, "unknown op %s\n", name);
        exit(3);
      }
      if (!ok) {
        if (editor.refusal_code == NULL) {
          fprintf(stderr, "editor %s: %s\n", name, err ? err : "");
          exit(3);
        }
        som_buf_free(&out.b);
        cj_obj(&out);
        SpecChangeRefusal r = {editor.refusal_code, err, editor.refusal_path,
                               editor.refusal_field};
        cj_put(&out, "refused", spec_change_refusal_to_json(&r));
      }
      free(err);
      cj_push(&outs, cj_take(&out));
    }
    spec_editor_free(&editor);
    cj_put(&o, "outcomes", cj_take(&outs));
    cj_put(&o, "diff", cm_diff(&before, d));
    spec_change_writer_free(writer);
    som_strlist_free(&items);
    cm_stores_free(&before);
    rel_doc_free(d);
    return cj_take(&o);
  }
  if (strcmp(kind, "annotations") == 0) {
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    CmStores before;
    cm_stores(d, &before);
    SomStrList items;
    SpecChangeContext cc = cm_context(som_json_get(c, "context"), &items);
    SpecChangeWriter *writer = spec_change_writer_new(
        d, &cc, ctx->rel.model, ctx->schemas, NULL, NULL, NULL);
    SpecReviewAnnotations api = spec_review_annotations_make(d, NULL);
    api.change_writer = writer;
    CjOut outs;
    cj_arr(&outs);
    const SomJson *ops = som_json_get(c, "ops");
    for (size_t i = 0; i < som_json_array_len(ops); i++) {
      const SomJson *op = som_json_array_at(ops, i);
      SpecMarkedChange result;
      SpecReviewAnnotationError err;
      spec_review_annotation_error_init(&err);
      int set_marked = strcmp(som_json_str_or(op, "op"), "setMarked") == 0;
      int ok =
          set_marked
              ? spec_review_annotations_set_marked(
                    &api, som_json_str_or(op, "path"), cj_str_at(op, "field"),
                    som_json_str_or(op, "text"), NULL, NULL, &result, &err)
              : spec_review_annotations_mark_against(
                    &api, som_json_str_or(op, "path"), cj_str_at(op, "field"),
                    som_json_str_or(op, "earlier"), NULL, NULL, &result, &err);
      CjOut out;
      cj_obj(&out);
      if (ok) {
        cj_put(&out, "result", spec_marked_change_to_json(&result));
        spec_marked_change_free(&result);
      } else {
        cm_put_review_error(&out, &err);
      }
      spec_review_annotation_error_free(&err);
      cj_push(&outs, cj_take(&out));
    }
    cj_put(&o, "outcomes", cj_take(&outs));
    cj_put(&o, "diff", cm_diff(&before, d));
    spec_change_writer_free(writer);
    som_strlist_free(&items);
    cm_stores_free(&before);
    rel_doc_free(d);
    return cj_take(&o);
  }
  if (strcmp(kind, "adopt") == 0) {
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    CmStores before;
    cm_stores(d, &before);
    SpecDocument *view = spec_release_view(d, ctx->rel.model, NULL);
    SpecDocument after;
    spec_document_init(&after);
    {
      DocumentJson j;
      document_json_init(&j);
      spec_document_to_json(view, &j);
      spec_document_load_json(&after, &j);
      document_json_free(&j);
    }
    const SomJson *view_ops = som_json_get(c, "viewOps");
    for (size_t i = 0; i < som_json_array_len(view_ops); i++)
      free(cm_writer_op(som_json_array_at(view_ops, i), &after, NULL, ctx));
    SomStrList from, to;
    som_strlist_init(&from);
    som_strlist_init(&to);
    const SomJson *renamed = som_json_get(c, "renamed");
    if (renamed != NULL && renamed->type == SOM_JSON_OBJECT) {
      for (size_t i = 0; i < renamed->as.object.len; i++) {
        som_strlist_push_copy(&from, renamed->as.object.members[i].key);
        SomBuf b;
        som_buf_init(&b);
        cj_dart_into(&b, renamed->as.object.members[i].value);
        som_strlist_push(&to, som_buf_take(&b));
      }
    }
    SomStrList items;
    SpecChangeContext cc = cm_context(som_json_get(c, "context"), &items);
    SpecChangeRefusal refusal;
    spec_change_refusal_init(&refusal);
    SpecChangeWriter *w = spec_change_writer_new(
        d, &cc, ctx->rel.model, ctx->schemas, NULL, NULL, &refusal);
    if (w == NULL ||
        !spec_change_writer_adopt(w, &after, view, &from, &to, &refusal))
      cj_put(&o, "refused", spec_change_refusal_to_json(&refusal));
    cj_put(&o, "diff", cm_diff(&before, d));
    spec_change_writer_free(w);
    spec_change_refusal_free(&refusal);
    som_strlist_free(&items);
    som_strlist_free(&from);
    som_strlist_free(&to);
    spec_document_free(&after);
    rel_doc_free(view);
    cm_stores_free(&before);
    rel_doc_free(d);
    return cj_take(&o);
  }
  if (strcmp(kind, "stripMerge") == 0) {
    /* A readable rendition of the document (the case's switches), edited with
     * `readableEdits` and merged back: with `context` as a release in work,
     * without one plainly. */
    SpecDocument *d =
        cm_load(ctx, som_json_str_or(c, "document"), som_json_get(c, "edits"));
    CmStores before;
    cm_stores(d, &before);
    SpecStripOptions so;
    char *err = NULL;
    if (!strip_case_options(c, &so, &err)) {
      fprintf(stderr, "stripMerge: %s\n", err != NULL ? err : "options");
      exit(3);
    }
    SpecDocumentStripOptions dso;
    memset(&dso, 0, sizeof dso);
    dso.model = ctx->rel.model;
    SpecStripResult sr;
    spec_document_strip(d, &so, &dso, &sr);
    if (sr.readable == NULL) {
      fprintf(stderr, "stripMerge: no readable rendition\n");
      exit(3);
    }
    const char *eerr = NULL;
    char *edited =
        apply_case_edits(sr.readable, som_json_get(c, "readableEdits"), &eerr);
    spec_strip_result_free(&sr);
    if (edited == NULL) {
      fprintf(stderr, "stripMerge: %s\n", eerr);
      exit(3);
    }
    const SomJson *co = som_json_get(c, "context");
    SomStrList items;
    som_strlist_init(&items);
    SpecChangeContext cc;
    if (!cj_is_null(co)) {
      som_strlist_free(&items);
      cc = cm_context(co, &items);
    }
    SpecStripMergeOptions mo;
    memset(&mo, 0, sizeof mo);
    mo.model = ctx->rel.model;
    mo.changes = cj_is_null(co) ? NULL : &cc;
    SpecStripMergeResult r;
    char *usage = NULL;
    if (!spec_strip_merge(d, edited, &mo, &r, &usage)) {
      fprintf(stderr, "stripMerge: %s\n", usage != NULL ? usage : "usage");
      exit(3);
    }
    cj_put(&o, "exitCode", cj_int(spec_strip_merge_result_exit_code(&r)));
    SomStrList report;
    spec_strip_merge_result_report(&r, &report);
    CjOut rep;
    cj_arr(&rep);
    for (size_t k = 0; k < report.len; k++)
      cj_push(&rep, cj_str(report.items[k]));
    cj_put(&o, "report", cj_take(&rep));
    som_strlist_free(&report);
    cj_put(&o, "diff", cm_diff(&before, r.document != NULL ? r.document : d));
    spec_strip_merge_result_free(&r);
    som_strlist_free(&items);
    free(edited);
    cm_stores_free(&before);
    rel_doc_free(d);
    return cj_take(&o);
  }
  if (strcmp(kind, "renameId") == 0) {
    const SomJson *edits = som_json_get(c, "edits");
    const char *files[2] = {CM_SBP_FILE, CM_PRM_FILE};
    SpecDocument *docs[2];
    CmStores before[2];
    SpecNamedDocument named[2];
    for (size_t k = 0; k < 2; k++) {
      const char *name = rel_base_name(files[k]);
      docs[k] = cm_load(ctx, files[k], som_json_get(edits, name));
      cm_stores(docs[k], &before[k]);
      named[k].name = name;
      named[k].document = docs[k];
    }
    SpecDocumentSet set;
    SpecDocumentSetError se;
    spec_document_set_error_init(&se);
    if (!spec_document_set_new(ctx->rel.model, named, 2, &set, &se)) {
      fprintf(stderr, "renameId: the set was refused\n");
      exit(3);
    }
    spec_document_set_error_free(&se);
    SomStrList items;
    SpecChangeContext cc = cm_context(som_json_get(c, "context"), &items);
    SpecRenameChanges changes;
    SpecRenameError re;
    spec_rename_error_init(&re);
    spec_rename_id_in_release(&set, som_json_str_or(c, "from"),
                              som_json_str_or(c, "to"), &cc, &changes, &re);
    spec_rename_error_free(&re);
    CjOut diffs;
    cj_obj(&diffs);
    for (size_t k = 0; k < 2; k++)
      cj_put(&diffs, named[k].name,
             cm_diff(&before[k], spec_document_set_get(&set, named[k].name)));
    CjOut cs;
    cj_arr(&cs);
    for (size_t i = 0; i < changes.len; i++)
      cj_push(&cs, spec_rename_change_to_json(&changes.items[i]));
    cj_put(&o, "changes", cj_take(&cs));
    cj_put(&o, "diffs", cj_take(&diffs));
    spec_rename_changes_free(&changes);
    som_strlist_free(&items);
    spec_document_set_free(&set);
    for (size_t k = 0; k < 2; k++) {
      cm_stores_free(&before[k]);
      rel_doc_free(docs[k]);
    }
    return cj_take(&o);
  }
  fprintf(stderr, "unknown case kind %s\n", kind);
  exit(3);
}

/* A log field: `-` for null, a string escaped, a boolean or integer as it is,
 * anything else as compact JSON; appended. */
static void cm_field(SomBuf *b, const SomJson *v) {
  if (cj_is_null(v)) {
    som_buf_putc(b, '-');
    return;
  }
  switch (v->type) {
  case SOM_JSON_STR:
    cj_esc_into(b, v->as.str);
    break;
  case SOM_JSON_BOOL:
    som_buf_puts(b, v->as.boolean ? "true" : "false");
    break;
  case SOM_JSON_INT:
    som_buf_puti(b, v->as.integer);
    break;
  default:
    cj_text_into(b, v);
  }
}

static void cm_diff_row(SomBuf *b, const char *doc, const SomJson *r) {
  som_buf_puts(b, "DIFF\t");
  if (doc != NULL) {
    som_buf_puts(b, doc);
    som_buf_putc(b, '\t');
  }
  cm_field(b, som_json_array_at(r, 0));
  som_buf_putc(b, '\t');
  cm_field(b, som_json_array_at(r, 1));
  som_buf_putc(b, '\t');
  cm_field(b, som_json_array_at(r, 2));
  som_buf_putc(b, '\n');
}

/* The log of `cases` (of the file `file`), as `changeMarksLog` of the Dart
 * runner writes it. */
static char *cm_log(const char *file, const SomJson *cases,
                    SomJson **outcomes) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM release change marks \xE2\x80\x94 corpus/");
  som_buf_puts(&b, file);
  som_buf_puts(&b,
               ".\n# Dart and TypeScript must emit byte-identical output.\n");
  som_buf_puts(&b, "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *c = som_json_array_at(cases, i);
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(c, "kind"));
    som_buf_putc(&b, '\t');
    cj_esc_into(&b, som_json_str_or(c, "name"));
    som_buf_putc(&b, '\n');
    const SomJson *e = outcomes[i];
    for (size_t k = 0; e != NULL && k < e->as.object.len; k++) {
      const char *key = e->as.object.members[k].key;
      const SomJson *value = e->as.object.members[k].value;
      if (strcmp(key, "diff") == 0) {
        for (size_t x = 0; x < som_json_array_len(value); x++)
          cm_diff_row(&b, NULL, som_json_array_at(value, x));
        som_buf_puts(&b, "DIFFS\t");
        som_buf_puti(&b, (long long)som_json_array_len(value));
        som_buf_putc(&b, '\n');
      } else if (strcmp(key, "outcomes") == 0) {
        for (size_t x = 0; x < som_json_array_len(value); x++) {
          som_buf_puts(&b, "OUTCOME\t");
          cj_text_into(&b, som_json_array_at(value, x));
          som_buf_putc(&b, '\n');
        }
      } else if (strcmp(key, "diffs") == 0) {
        for (size_t d = 0; d < value->as.object.len; d++) {
          const SomJson *rows = value->as.object.members[d].value;
          for (size_t x = 0; x < som_json_array_len(rows); x++)
            cm_diff_row(&b, value->as.object.members[d].key,
                        som_json_array_at(rows, x));
        }
      } else {
        som_buf_puts(&b, key);
        som_buf_putc(&b, '\t');
        cm_field(&b, value);
        som_buf_putc(&b, '\n');
      }
    }
  }
  return som_buf_take(&b);
}

typedef char *(*CmRun)(const SomJson *c, CmCtx *ctx);

static void cm_run_file(Checker *c, const char *file, const char *golden,
                        const char *prefix, CmRun run) {
  SomJson *data = read_json(file);
  CmCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.rel.tree_types);
  ctx.rel.model = cj_load_model(som_json_str_or(data, "model"));
  char *corpus = cj_normalize(g_corpus_dir);
  char *dir = fmt("%s/change_schemas", corpus);
  const char *dirs[1] = {dir};
  ctx.schemas = spec_schema_resolver_new_bundled(dirs, 1, corpus);
  free(dir);
  free(corpus);
  const SomJson *cases = som_json_get(data, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[1024];
    snprintf(name, sizeof name, "%s.%s", prefix, som_json_str_or(kase, "name"));
    outcomes[i] = cj_expect(c, name, kase, run(kase, &ctx), 1);
  }
  char *log = cm_log(file, cases, outcomes);
  cj_check_log(c, prefix, golden, log, "UPDATE_CHANGE_MARKS");
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(outcomes[i]);
  free(outcomes);
  spec_schema_resolver_free(ctx.schemas);
  rel_ctx_free(&ctx.rel);
  som_json_free(data);
}

/* The release-change-marks tier: release_mark_cases.json and
 * change_write_cases.json. */
static void test_release_change_marks(Checker *c) {
  cm_run_file(c, "release_mark_cases.json", "release_marks", "releaseMarks",
              cm_release_mark_case);
  cm_run_file(c, "change_write_cases.json", "change_write", "changeWrite",
              cm_change_write_case);
}
