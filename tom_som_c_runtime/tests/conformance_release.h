/* The release-checks tier of the conformance corpus (`tom_specs_model_rules.md`
 * §2.7, the release document `PRM` and its checks; SOM §11.2 and SOM §12.3,
 * the heading change ids `changes`), included by tests/conformance.c:
 * `release_check_cases.json`, its model `release.meta.json`, its documents
 * `release/release.sbp.tomspecs.yaml` and `release/release.prm.tomspecs.yaml`,
 * replayed as the Dart reference (`release_case_runner.dart`) replays them:
 * every case's outcome against its `expect` (compact JSON, key order
 * included), and the log of the outcomes — `golden/release/c.log` — against
 * the committed file and byte for byte against `golden/release/dart.log`.
 *
 * `UPDATE_RELEASE=1` rewrites `c.log` from the outcomes.
 *
 * The documents are loaded with the helpers shared with the change-marks
 * tier (RelCtx). */

typedef struct {
  SpecModel *model;
  SomStrList tree_types;
  SomMetaTree **trees;
  size_t trees_cap;
} RelCtx;

static const SomMetaTree *rel_tree(RelCtx *ctx, const char *root_type) {
  for (size_t i = 0; i < ctx->tree_types.len; i++) {
    if (strcmp(ctx->tree_types.items[i], root_type) == 0)
      return ctx->trees[i];
  }
  char *err = NULL;
  SomMetaTree *t = som_build_meta_tree(ctx->model, root_type, &err);
  if (t == NULL) {
    fprintf(stderr, "meta tree %s: %s\n", root_type, err ? err : "");
    exit(3);
  }
  if (ctx->tree_types.len == ctx->trees_cap) {
    ctx->trees_cap = ctx->trees_cap ? ctx->trees_cap * 2 : 4;
    ctx->trees = realloc(ctx->trees, ctx->trees_cap * sizeof(SomMetaTree *));
  }
  ctx->trees[ctx->tree_types.len] = t;
  som_strlist_push_copy(&ctx->tree_types, root_type);
  return t;
}

static void rel_ctx_free(RelCtx *ctx) {
  for (size_t i = 0; i < ctx->tree_types.len; i++)
    som_meta_tree_free(ctx->trees[i]);
  free(ctx->trees);
  som_strlist_free(&ctx->tree_types);
  spec_model_free(ctx->model);
}

/* The root type of the YAML `text`: the root whose `<id> <type>:` key it
 * holds at the start of a line. */
static const char *rel_root_of(const RelCtx *ctx, const char *text) {
  for (size_t r = 0; r < ctx->model->roots_len; r++) {
    const SpecRoot *root = &ctx->model->roots[r];
    char key[512];
    snprintf(key, sizeof key, "%s %s:", root->section_id, root->type);
    for (const char *at = strstr(text, key); at != NULL;
         at = strstr(at + 1, key)) {
      const char *s = at;
      while (s > text && (s[-1] == ' ' || s[-1] == '\t'))
        s--;
      if (s == text || s[-1] == '\n')
        return root->type;
    }
  }
  fprintf(stderr, "no root of the model\n");
  exit(3);
}

/* The document of the corpus file `file`, read from YAML (heap). */
static SpecDocument *rel_load(RelCtx *ctx, const char *file) {
  char *text = read_corpus(file);
  char *err = NULL;
  SpecDocument *d =
      spec_document_from_yaml(text, rel_tree(ctx, rel_root_of(ctx, text)), &err);
  if (d == NULL) {
    fprintf(stderr, "%s: %s\n", file, err ? err : "");
    exit(3);
  }
  free(text);
  return d;
}

static void rel_doc_free(SpecDocument *d) {
  spec_document_free(d);
  free(d);
}

static const char *rel_base_name(const char *file) {
  const char *slash = strrchr(file, '/');
  return slash == NULL ? file : slash + 1;
}

typedef struct {
  SomStrList names;
  SpecDocument **docs;
} RelDocs;

static void rel_docs_free(RelDocs *d) {
  for (size_t i = 0; i < d->names.len; i++)
    rel_doc_free(d->docs[i]);
  free(d->docs);
  som_strlist_free(&d->names);
}

/* The documents of `files`, each named by its file name, with `edits`
 * applied; `name`, given for one file, renames its document. */
static void rel_documents(RelCtx *ctx, const SomStrList *files,
                          const SomJson *edits, const char *name,
                          RelDocs *out) {
  som_strlist_init(&out->names);
  out->docs = calloc(files->len + 1, sizeof(SpecDocument *));
  for (size_t i = 0; i < files->len; i++) {
    som_strlist_push_copy(&out->names, rel_base_name(files->items[i]));
    out->docs[i] = rel_load(ctx, files->items[i]);
  }
  for (size_t i = 0; i < som_json_array_len(edits); i++) {
    const SomJson *e = som_json_array_at(edits, i);
    SpecDocument *d = NULL;
    for (size_t k = 0; k < out->names.len; k++) {
      if (strcmp(out->names.items[k], som_json_str_or(e, "document")) == 0)
        d = out->docs[k];
    }
    if (d == NULL) {
      fprintf(stderr, "edit of an unknown document %s\n",
              som_json_str_or(e, "document"));
      exit(3);
    }
    const char *p = som_json_str_or(e, "path");
    const char *op = som_json_str_or(e, "op");
    if (strcmp(op, "formField") == 0) {
      spec_document_set_form_field(d, p, som_json_str_or(e, "field"),
                                   som_json_str_or(e, "value"));
    } else if (strcmp(op, "content") == 0) {
      spec_document_set_content(d, p, som_json_str_or(e, "value"));
    } else if (strcmp(op, "embedded") == 0) {
      spec_set_embedded(d, p, som_json_get(e, "value"), ctx->model, NULL, NULL);
    } else if (strcmp(op, "changes") == 0) {
      SomStrList v;
      cj_str_list(som_json_get(e, "value"), &v);
      spec_document_set_changes(d, p, &v);
      som_strlist_free(&v);
    } else if (strcmp(op, "clear") == 0) {
      spec_document_remove_values_under(d, p);
    } else if (strcmp(op, "removeItem") == 0) {
      spec_document_remove_list_item(d, p);
    } else {
      fprintf(stderr, "unknown edit %s\n", op);
      exit(3);
    }
  }
  if (name != NULL) {
    free(out->names.items[0]);
    out->names.items[0] = som_strdup(name);
  }
}

/* A set of the documents (from fragments); 0 with `*err` when refused. */
static int rel_set_of(RelCtx *ctx, const RelDocs *docs, int fragments,
                      SpecDocumentSet *set, SpecDocumentSetError *err) {
  SpecNamedDocument *named =
      calloc(docs->names.len + 1, sizeof(SpecNamedDocument));
  for (size_t i = 0; i < docs->names.len; i++) {
    named[i].name = docs->names.items[i];
    named[i].document = docs->docs[i];
  }
  int ok = fragments ? spec_document_set_from_fragments(
                           ctx->model, named, docs->names.len, set, err)
                     : spec_document_set_new(ctx->model, named,
                                             docs->names.len, set, err);
  free(named);
  return ok;
}

static char *rel_findings_json(const SpecReleaseFindings *f) {
  CjOut a;
  cj_arr(&a);
  for (size_t i = 0; i < f->len; i++)
    cj_push(&a, spec_release_finding_to_json(&f->items[i]));
  return cj_take(&a);
}

static char *rel_changes_of(const SpecDocument *doc) {
  SomStrList paths;
  spec_document_changes_paths(doc, &paths);
  CjOut o;
  cj_obj(&o);
  for (size_t i = 0; i < paths.len; i++) {
    SomStrList items;
    spec_document_changes(doc, paths.items[i], &items);
    cj_put(&o, paths.items[i], cj_strs(&items));
    som_strlist_free(&items);
  }
  som_strlist_free(&paths);
  return cj_take(&o);
}

static char *rel_encode(const SpecDocument *doc, const SomMetaTree *tree) {
  char *err = NULL;
  char *y = encode_yaml(doc, tree, "", &err);
  if (y == NULL) {
    fprintf(stderr, "encode: %s\n", err ? err : "");
    exit(3);
  }
  return y;
}

/* A document read from Markdown (heap). */
static SpecDocument *rel_from_markdown(const RelCtx *ctx, const char *text) {
  SpecMarkdownImport imp;
  spec_document_from_markdown(text, ctx->model, &imp);
  SpecDocument *d = imp.document;
  imp.document = NULL;
  spec_markdown_import_free(&imp);
  return d;
}

static char *rel_run_case(const SomJson *c, RelCtx *ctx) {
  const char *kind = som_json_str_or(c, "kind");
  CjOut o;
  cj_obj(&o);
  if (strcmp(kind, "categoryTable") == 0) {
    CjOut cells;
    cj_arr(&cells);
    for (size_t k = 0; k < SPEC_RELEASE_KINDS_COUNT; k++) {
      for (size_t g = 0; g < SPEC_CHANGE_CATEGORIES_COUNT; g++) {
        CjOut cell;
        cj_arr(&cell);
        cj_push(&cell, cj_str(SPEC_RELEASE_KINDS[k]));
        cj_push(&cell, cj_str(SPEC_CHANGE_CATEGORIES[g]));
        cj_push(&cell, cj_opt_str(spec_release_category_condition(
                           SPEC_RELEASE_KINDS[k], SPEC_CHANGE_CATEGORIES[g])));
        cj_push(&cells, cj_take(&cell));
      }
    }
    CjOut kinds, cats;
    cj_arr(&kinds);
    for (size_t k = 0; k < SPEC_RELEASE_KINDS_COUNT; k++)
      cj_push(&kinds, cj_str(SPEC_RELEASE_KINDS[k]));
    cj_arr(&cats);
    for (size_t g = 0; g < SPEC_CHANGE_CATEGORIES_COUNT; g++)
      cj_push(&cats, cj_str(SPEC_CHANGE_CATEGORIES[g]));
    cj_put(&o, "kinds", cj_take(&kinds));
    cj_put(&o, "categories", cj_take(&cats));
    cj_put(&o, "cells", cj_take(&cells));
    return cj_take(&o);
  }
  if (strcmp(kind, "read") == 0 || strcmp(kind, "checks") == 0) {
    SomStrList files;
    cj_str_list(som_json_get(c, "documents"), &files);
    RelDocs docs;
    rel_documents(ctx, &files, som_json_get(c, "edits"), NULL, &docs);
    SpecDocumentSet set;
    SpecDocumentSetError e;
    spec_document_set_error_init(&e);
    if (!rel_set_of(ctx, &docs, 1, &set, &e)) {
      fprintf(stderr, "set refused\n");
      exit(3);
    }
    spec_document_set_error_free(&e);
    if (strcmp(kind, "read") == 0) {
      SpecRelease r;
      if (spec_release_read(&set, &r)) {
        cj_put(&o, "release", spec_release_to_json(&r));
        spec_release_free(&r);
      } else {
        cj_put(&o, "release", som_strdup("null"));
      }
    } else {
      SpecReleaseFindings f;
      spec_release_checks(&set, som_json_bool_or(c, "atGate"), &f);
      cj_put(&o, "findings", rel_findings_json(&f));
      spec_release_findings_free(&f);
    }
    spec_document_set_free(&set);
    rel_docs_free(&docs);
    som_strlist_free(&files);
    return cj_take(&o);
  }
  if (strcmp(kind, "line") == 0) {
    const SomJson *rs = som_json_get(c, "releases");
    size_t n = som_json_array_len(rs);
    SpecDocumentSet *sets = calloc(n + 1, sizeof(SpecDocumentSet));
    SpecRelease *releases = calloc(n + 1, sizeof(SpecRelease));
    const SpecRelease **ptrs = calloc(n + 1, sizeof(SpecRelease *));
    for (size_t i = 0; i < n; i++) {
      const SomJson *r = som_json_array_at(rs, i);
      SomStrList files;
      cj_str_list(som_json_get(r, "documents"), &files);
      RelDocs docs;
      rel_documents(ctx, &files, som_json_get(r, "edits"), cj_str_at(r, "name"),
                    &docs);
      SpecDocumentSetError e;
      spec_document_set_error_init(&e);
      if (!rel_set_of(ctx, &docs, 1, &sets[i], &e) ||
          !spec_release_read(&sets[i], &releases[i])) {
        fprintf(stderr, "a line release without a PRM\n");
        exit(3);
      }
      spec_document_set_error_free(&e);
      ptrs[i] = &releases[i];
      rel_docs_free(&docs);
      som_strlist_free(&files);
    }
    SpecReleaseFindings f;
    spec_release_line_findings(ptrs, n, &f);
    cj_put(&o, "findings", rel_findings_json(&f));
    spec_release_findings_free(&f);
    for (size_t i = 0; i < n; i++) {
      spec_release_free(&releases[i]);
      spec_document_set_free(&sets[i]);
    }
    free(ptrs);
    free(releases);
    free(sets);
    return cj_take(&o);
  }
  if (strcmp(kind, "set") == 0) {
    const SomJson *ds = som_json_get(c, "documents");
    RelDocs docs;
    som_strlist_init(&docs.names);
    docs.docs = calloc(som_json_array_len(ds) + 1, sizeof(SpecDocument *));
    for (size_t i = 0; i < som_json_array_len(ds); i++) {
      const SomJson *d = som_json_array_at(ds, i);
      som_strlist_push_copy(&docs.names, som_json_str_or(d, "name"));
      docs.docs[i] = rel_load(ctx, som_json_str_or(d, "file"));
    }
    SpecDocumentSet set;
    SpecDocumentSetError e;
    spec_document_set_error_init(&e);
    if (rel_set_of(ctx, &docs, som_json_bool_or(c, "assemble"), &set, &e)) {
      cj_put(&o, "refused", som_strdup("null"));
      spec_document_set_free(&set);
    } else {
      cj_put(&o, "refused", spec_document_set_error_to_json(&e));
    }
    spec_document_set_error_free(&e);
    rel_docs_free(&docs);
    return cj_take(&o);
  }
  if (strcmp(kind, "changes") == 0) {
    SomStrList files;
    som_strlist_init(&files);
    som_strlist_push_copy(&files, som_json_str_or(c, "document"));
    RelDocs docs;
    rel_documents(ctx, &files, som_json_get(c, "edits"), NULL, &docs);
    SpecDocument *doc = docs.docs[0];
    const SpecRoot *root = NULL;
    for (size_t r = 0; r < ctx->model->roots_len && root == NULL; r++) {
      if (spec_document_has_values_under(doc, ctx->model->roots[r].section_id))
        root = &ctx->model->roots[r];
    }
    const SomMetaTree *tree = rel_tree(ctx, root->type);
    char *yaml = rel_encode(doc, tree);
    char *err = NULL;
    char *markdown = spec_markdown_export_root(ctx->model, doc, root, &err);
    SpecDocument *from_md = rel_from_markdown(ctx, markdown);
    char *again = rel_encode(from_md, tree);
    cj_put(&o, "yaml", cj_str(yaml));
    cj_put(&o, "markdown", cj_str(markdown));
    cj_put(&o, "changes", rel_changes_of(doc));
    cj_put(&o, "again", cj_bool(strcmp(again, yaml) == 0));
    free(again);
    rel_doc_free(from_md);
    free(markdown);
    free(yaml);
    rel_docs_free(&docs);
    som_strlist_free(&files);
    return cj_take(&o);
  }
  if (strcmp(kind, "parseChanges") == 0) {
    SpecDocument *doc = rel_from_markdown(ctx, som_json_str_or(c, "markdown"));
    cj_put(&o, "changes", rel_changes_of(doc));
    char *yaml = rel_encode(doc, rel_tree(ctx, "D00SolutionBlueprint"));
    cj_put(&o, "yaml", cj_str(yaml));
    free(yaml);
    rel_doc_free(doc);
    return cj_take(&o);
  }
  if (strcmp(kind, "validate") == 0) {
    SomStrList files;
    som_strlist_init(&files);
    som_strlist_push_copy(&files, som_json_str_or(c, "document"));
    RelDocs docs;
    rel_documents(ctx, &files, som_json_get(c, "edits"), NULL, &docs);
    SpecValidationErrors errs;
    validate_document(ctx->model, docs.docs[0], &errs);
    CjOut a;
    cj_arr(&a);
    for (size_t i = 0; i < errs.len; i++) {
      if (strcmp(errs.items[i].code, SPEC_VALIDATION_CODE_CHANGES_MALFORMED) !=
          0)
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
    rel_docs_free(&docs);
    som_strlist_free(&files);
    return cj_take(&o);
  }
  fprintf(stderr, "unknown case kind %s\n", kind);
  exit(3);
}

/* The log of every case, as `releaseLog` of the Dart runner writes it. */
static char *rel_log(const SomJson *cases, SomJson **outcomes) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM release checks \xE2\x80\x94 "
                   "corpus/release_check_cases.json.\n");
  som_buf_puts(&b, "# Dart and TypeScript must emit byte-identical output.\n");
  som_buf_puts(&b, "FORMAT\t1\n");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *c = som_json_array_at(cases, i);
    const SomJson *e = outcomes[i];
    const char *kind = som_json_str_or(c, "kind");
    som_buf_puts(&b, "CASE\t");
    som_buf_puti(&b, (long long)i);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, kind);
    som_buf_putc(&b, '\t');
    som_buf_puts(&b, som_json_str_or(c, "name"));
    som_buf_putc(&b, '\n');
    if (strcmp(kind, "categoryTable") == 0) {
      const SomJson *cells = som_json_get(e, "cells");
      for (size_t k = 0; k < som_json_array_len(cells); k++) {
        const SomJson *l = som_json_array_at(cells, k);
        som_buf_puts(&b, "CELL\t");
        cj_dart_into(&b, som_json_array_at(l, 0));
        som_buf_putc(&b, '\t');
        cj_dart_into(&b, som_json_array_at(l, 1));
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_array_at(l, 2));
        som_buf_putc(&b, '\n');
      }
    } else if (strcmp(kind, "read") == 0) {
      som_buf_puts(&b, "RELEASE\t");
      cj_text_into(&b, som_json_get(e, "release"));
      som_buf_putc(&b, '\n');
    } else if (strcmp(kind, "checks") == 0 || strcmp(kind, "line") == 0) {
      const SomJson *findings = som_json_get(e, "findings");
      for (size_t k = 0; k < som_json_array_len(findings); k++) {
        const SomJson *f = som_json_array_at(findings, k);
        som_buf_puts(&b, "F\t");
        cj_dart_into(&b, som_json_get(f, "code"));
        som_buf_putc(&b, '\t');
        cj_dart_into(&b, som_json_get(f, "severity"));
        const char *keys[] = {"document", "path", "field", "concerns",
                              "message"};
        for (size_t x = 0; x < 5; x++) {
          som_buf_putc(&b, '\t');
          cj_opt_into(&b, som_json_get(f, keys[x]));
        }
        som_buf_putc(&b, '\n');
      }
      som_buf_puts(&b, "COUNT\t");
      som_buf_puti(&b, (long long)som_json_array_len(findings));
      som_buf_putc(&b, '\n');
    } else if (strcmp(kind, "set") == 0) {
      const SomJson *r = som_json_get(e, "refused");
      if (cj_is_null(r)) {
        som_buf_puts(&b, "REFUSED\t-\n");
      } else {
        som_buf_puts(&b, "REFUSED\t");
        cj_dart_into(&b, som_json_get(r, "refusal"));
        som_buf_putc(&b, '\t');
        SomStrList ds;
        cj_str_list(som_json_get(r, "documents"), &ds);
        char *joined = som_strlist_join(&ds, ",");
        som_buf_puts(&b, joined);
        free(joined);
        som_strlist_free(&ds);
        som_buf_putc(&b, '\n');
      }
    } else if (strcmp(kind, "changes") == 0 ||
               strcmp(kind, "parseChanges") == 0) {
      const SomJson *changes = som_json_get(e, "changes");
      if (changes != NULL && changes->type == SOM_JSON_OBJECT) {
        for (size_t k = 0; k < changes->as.object.len; k++) {
          SomStrList v;
          cj_str_list(changes->as.object.members[k].value, &v);
          char *items = som_strlist_join(&v, ",");
          som_buf_puts(&b, "CHANGES\t");
          som_buf_puts(&b, changes->as.object.members[k].key);
          som_buf_putc(&b, '\t');
          cj_esc_into(&b, items);
          som_buf_putc(&b, '\n');
          free(items);
          som_strlist_free(&v);
        }
      }
      som_buf_puts(&b, "YAML\t");
      cj_esc_into(&b, som_json_str_or(e, "yaml"));
      som_buf_putc(&b, '\n');
      if (strcmp(kind, "changes") == 0) {
        som_buf_puts(&b, "MARKDOWN\t");
        cj_esc_into(&b, som_json_str_or(e, "markdown"));
        som_buf_puts(&b, "\nAGAIN\t");
        cj_dart_into(&b, som_json_get(e, "again"));
        som_buf_putc(&b, '\n');
      }
    } else if (strcmp(kind, "validate") == 0) {
      const SomJson *errors = som_json_get(e, "errors");
      for (size_t k = 0; k < som_json_array_len(errors); k++) {
        const SomJson *f = som_json_array_at(errors, k);
        som_buf_puts(&b, "E\t");
        cj_dart_into(&b, som_json_get(f, "path"));
        som_buf_putc(&b, '\t');
        cj_dart_into(&b, som_json_get(f, "code"));
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_get(f, "message"));
        som_buf_putc(&b, '\n');
      }
    }
  }
  return som_buf_take(&b);
}

/* The release tier: release_check_cases.json, every case kind. */
static void test_release(Checker *c) {
  SomJson *file = read_json("release_check_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  som_strlist_init(&ctx.tree_types);
  ctx.model = cj_load_model(som_json_str_or(file, "model"));
  char *table = spec_release_category_table_json();
  char *file_table = cj_text(som_json_get(file, "categoryTable"));
  check(c, "release.categoryTable == kReleaseCategoryTable",
        strcmp(table, file_table) == 0, table);
  free(table);
  free(file_table);
  const SomJson *cases = som_json_get(file, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "release.%s", som_json_str_or(kase, "name"));
    outcomes[i] = cj_expect(c, name, kase, rel_run_case(kase, &ctx), 1);
  }
  char *log = rel_log(cases, outcomes);
  cj_check_log(c, "release", "release", log, "UPDATE_RELEASE");
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(outcomes[i]);
  free(outcomes);
  rel_ctx_free(&ctx);
  som_json_free(file);
}
