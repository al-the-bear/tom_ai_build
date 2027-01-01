/* The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7, SOM
 * §12.3 rule 8; the DocSpecs specification, *Embedded YAML*), included by
 * tests/conformance.c: `embedded_cases.json`, its model `embedded.meta.json`,
 * its schemas (`embedded_schemas/`, the override folder of every case, and
 * `embedded_override/`, one case's), replayed as the Dart reference
 * (`tom_som_dart_runtime/test/embedded_case_runner.dart`) replays them: every
 * case's outcome against its `expect` (key order aside), and the log of the
 * outcomes — `golden/embedded/c.log` — against the committed file and byte for
 * byte against `golden/embedded/dart.log`.
 *
 * `UPDATE_EMBEDDED=1` rewrites `c.log` from the outcomes.
 *
 * Uses the helpers of conformance.c and conformance_json.h. */

typedef struct {
  char *corpus_dir; /* absolute */
  SpecModel *model;
  SomMetaTree *tree; /* the model's first root, lazy */
  SomStrList override_dirs;
  const char *docspecs_schema;
} EmbCtx;

static SpecSchemaResolver *emb_resolver(const SomJson *c, const EmbCtx *ctx) {
  SomStrList dirs;
  const SomJson *own = som_json_get(c, "overrideDirs");
  if (own != NULL && own->type == SOM_JSON_ARRAY)
    cj_str_list(own, &dirs);
  else
    som_strlist_copy(&dirs, &ctx->override_dirs);
  for (size_t i = 0; i < dirs.len; i++) {
    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, ctx->corpus_dir);
    som_buf_putc(&b, '/');
    som_buf_puts(&b, dirs.items[i]);
    free(dirs.items[i]);
    dirs.items[i] = som_buf_take(&b);
  }
  SpecSchemaResolver *r = spec_schema_resolver_new_bundled(
      (const char *const *)dirs.items, dirs.len, ctx->corpus_dir);
  som_strlist_free(&dirs);
  return r;
}

/* The content definition of a case, 0 for null. */
static int emb_content(const SomJson *j, SpecEmbeddedContent *out) {
  if (cj_is_null(j))
    return 0;
  const char *shape = som_json_str_or(j, "shape");
  spec_embedded_content_init(out, som_json_str_or(j, "mediaType"),
                             som_json_str_or(j, "schema"),
                             shape[0] == '\0' ? NULL : shape,
                             som_json_str_or(j, "itemKey"));
  return 1;
}

static char *emb_message(const char *m) {
  return strncmp(m, SPEC_EMBEDDED_PARSER_PREFIX,
                 strlen(SPEC_EMBEDDED_PARSER_PREFIX)) == 0
             ? som_strdup("null")
             : cj_str(m);
}

static char *emb_findings(const SpecEmbeddedFindingList *l) {
  CjOut a;
  cj_arr(&a);
  for (size_t i = 0; i < l->len; i++) {
    CjOut o;
    cj_obj(&o);
    cj_put(&o, "code", cj_str(l->items[i].code));
    cj_put(&o, "line", cj_opt_line(l->items[i].line));
    cj_put(&o, "message", emb_message(l->items[i].message));
    cj_push(&a, cj_take(&o));
  }
  return cj_take(&a);
}

/* The content store of `doc`, sorted by path. */
static char *emb_content_of(const SpecDocument *doc) {
  SomStrList paths;
  spec_document_content_paths(doc, &paths);
  CjOut o;
  cj_obj(&o);
  for (size_t i = 0; i < paths.len; i++)
    cj_put(&o, paths.items[i],
           cj_str(spec_document_content(doc, paths.items[i])));
  som_strlist_free(&paths);
  return cj_take(&o);
}

static char *emb_relative(const char *file, const char *dir) {
  char *abs = cj_normalize(file);
  char *base = cj_normalize(dir);
  size_t n = strlen(base);
  char *out = strncmp(abs, base, n) == 0 && abs[n] == '/'
                  ? som_strdup(abs + n + 1)
                  : som_strdup(file);
  free(abs);
  free(base);
  return out;
}

/* A document holding the case's `content` map. */
static void emb_with_content(const SomJson *c, SpecDocument *doc) {
  spec_document_init(doc);
  const SomJson *m = som_json_get(c, "content");
  if (m == NULL || m->type != SOM_JSON_OBJECT)
    return;
  for (size_t i = 0; i < m->as.object.len; i++) {
    SomBuf b;
    som_buf_init(&b);
    cj_dart_into(&b, m->as.object.members[i].value);
    char *v = som_buf_take(&b);
    spec_document_set_content(doc, m->as.object.members[i].key, v);
    free(v);
  }
}

/* A document holding the case's `stored` text at its `path`. */
static void emb_stored(const SomJson *c, SpecDocument *doc) {
  spec_document_init(doc);
  const char *text = cj_str_at(c, "stored");
  if (text != NULL)
    spec_document_set_content(doc, som_json_str_or(c, "path"), text);
}

static const SomMetaTree *emb_tree(EmbCtx *ctx) {
  if (ctx->tree == NULL) {
    char *err = NULL;
    ctx->tree = som_build_meta_tree(ctx->model, "", &err);
    if (ctx->tree == NULL) {
      fprintf(stderr, "meta tree: %s\n", err ? err : "");
      exit(2);
    }
  }
  return ctx->tree;
}

static char *emb_parse_case(const SomJson *c) {
  SpecEmbeddedParse p;
  spec_embedded_parse_yaml(som_json_str_or(c, "text"), &p);
  CjOut o;
  cj_obj(&o);
  int ok = p.errors_len == 0;
  cj_put(&o, "ok", cj_bool(ok));
  if (ok) {
    cj_put(&o, "value", cj_text(p.value));
  } else {
    CjOut e;
    cj_arr(&e);
    for (size_t i = 0; i < p.errors_len; i++)
      cj_push(&e, cj_opt_line(p.errors[i].line));
    cj_put(&o, "errors", cj_take(&e));
  }
  cj_put(&o, "commentLine", cj_opt_line(p.comment_line));
  if (som_json_bool_or(c, "lines") && ok) {
    /* a later line of the same pointer replaces the earlier one in place */
    SomStrList keys, values;
    som_strlist_init(&keys);
    som_strlist_init(&values);
    for (size_t i = 0; i < p.lines_len; i++) {
      size_t k = 0;
      while (k < keys.len && strcmp(keys.items[k], p.lines[i].pointer) != 0)
        k++;
      char *line = cj_int(p.lines[i].line);
      if (k < keys.len) {
        free(values.items[k]);
        values.items[k] = line;
      } else {
        som_strlist_push_copy(&keys, p.lines[i].pointer);
        som_strlist_push(&values, line);
      }
    }
    CjOut l;
    cj_obj(&l);
    for (size_t k = 0; k < keys.len; k++)
      cj_put(&l, keys.items[k], som_strdup(values.items[k]));
    cj_put(&o, "lines", cj_take(&l));
    som_strlist_free(&keys);
    som_strlist_free(&values);
  }
  spec_embedded_parse_free(&p);
  return cj_take(&o);
}

static char *emb_refusal(const SpecEmbeddedError *e, const SpecDocument *doc,
                         const char *path) {
  CjOut o;
  cj_obj(&o);
  cj_put(&o, "refused", cj_str(e->code));
  cj_put(&o, "findings", emb_findings(&e->findings));
  cj_put(&o, "stored", cj_opt_str(spec_document_content(doc, path)));
  return cj_take(&o);
}

/* The outcome of case `c`, as the JSON text of its `expect`'s shape; NULL for
 * a case that could not run (reported). */
static char *emb_run_case(Checker *ck, const SomJson *c, EmbCtx *ctx) {
  SpecSchemaResolver *res = emb_resolver(c, ctx);
  const char *path = som_json_str_or(c, "path");
  const char *kind = som_json_str_or(c, "kind");
  char *out = NULL;
  CjOut o;
  cj_obj(&o);
  if (strcmp(kind, "parse") == 0) {
    out = emb_parse_case(c);
  } else if (strcmp(kind, "write") == 0 || strcmp(kind, "rewrite") == 0) {
    SpecEmbeddedContent def;
    int has = emb_content(som_json_get(c, "content"), &def);
    SpecSchemaView *view = spec_embedded_schema_view(has ? &def : NULL, res);
    if (strcmp(kind, "write") == 0) {
      const SomJson *value = som_json_get(c, "value");
      char *text = spec_write_embedded_yaml(value, view);
      SpecEmbeddedParse back;
      spec_embedded_parse_yaml(text != NULL ? text : "", &back);
      if (text == NULL || back.errors_len > 0 || !cj_same(back.value, value)) {
        char name[512];
        snprintf(name, sizeof name, "embedded.%s reads back",
                 som_json_str_or(c, "name"));
        check(ck, name, 0, "the written text does not read back");
      }
      spec_embedded_parse_free(&back);
      cj_put(&o, "text", cj_str(text != NULL ? text : ""));
      free(text);
    } else {
      const char *text = som_json_str_or(c, "text");
      SpecEmbeddedParse parsed;
      spec_embedded_parse_yaml(text, &parsed);
      char *written = spec_write_embedded_yaml(parsed.value, view);
      spec_embedded_parse_free(&parsed);
      cj_put(&o, "text", cj_str(written != NULL ? written : ""));
      cj_put(&o, "unchanged",
             cj_bool(written != NULL && strcmp(written, text) == 0));
      free(written);
    }
    spec_schema_view_free(view);
    if (has)
      spec_embedded_content_free(&def);
    out = cj_take(&o);
  } else if (strcmp(kind, "check") == 0) {
    SpecEmbeddedContent def;
    emb_content(som_json_get(c, "content"), &def);
    long long first = 1;
    som_json_as_i64(som_json_get(c, "firstLine"), &first);
    SpecEmbeddedFindingList f;
    spec_embedded_finding_list_init(&f);
    spec_check_embedded_yaml(som_json_str_or(c, "text"), &def, res,
                             som_json_str_or(c, "sectionId"), (int)first, &f);
    cj_put(&o, "findings", emb_findings(&f));
    spec_embedded_finding_list_free(&f);
    spec_embedded_content_free(&def);
    out = cj_take(&o);
  } else if (strcmp(kind, "setEmbedded") == 0) {
    SpecDocument doc;
    emb_stored(c, &doc);
    SpecEmbeddedError e;
    spec_embedded_error_init(&e);
    if (spec_set_embedded(&doc, path, som_json_get(c, "value"), ctx->model,
                          res, &e)) {
      cj_put(&o, "text", cj_opt_str(spec_document_content(&doc, path)));
      out = cj_take(&o);
    } else {
      out = emb_refusal(&e, &doc, path);
      som_buf_free(&o.b);
    }
    spec_embedded_error_free(&e);
    spec_document_free(&doc);
  } else if (strcmp(kind, "embedded") == 0) {
    SpecDocument doc;
    emb_stored(c, &doc);
    SpecEmbeddedError e;
    spec_embedded_error_init(&e);
    SomJson *value = NULL;
    if (spec_embedded(&doc, path, &value, &e))
      cj_put(&o, "value", cj_text(value));
    else
      cj_put(&o, "error", cj_str(e.code));
    som_json_free(value);
    spec_embedded_error_free(&e);
    spec_document_free(&doc);
    out = cj_take(&o);
  } else if (strcmp(kind, "entry") == 0) {
    SpecDocument doc;
    emb_stored(c, &doc);
    SomJson *entry = NULL;
    spec_embedded_entry(&doc, path, som_json_str_or(c, "key"), ctx->model,
                        &entry, NULL);
    cj_put(&o, "entry", cj_text(entry));
    som_json_free(entry);
    spec_document_free(&doc);
    out = cj_take(&o);
  } else if (strcmp(kind, "validate") == 0) {
    SpecDocument doc;
    emb_with_content(c, &doc);
    SpecValidationErrors errs;
    validate_document_with_schemas(ctx->model, &doc, res, &errs);
    CjOut a;
    cj_arr(&a);
    for (size_t i = 0; i < errs.len; i++) {
      CjOut e;
      cj_obj(&e);
      cj_put(&e, "path", cj_str(errs.items[i].path));
      cj_put(&e, "code", cj_str(errs.items[i].code));
      cj_put(&e, "line", cj_opt_line(errs.items[i].line));
      cj_put(&e, "message", emb_message(errs.items[i].message));
      cj_put(&e, "warning",
             cj_bool(spec_validation_error_is_warning(&errs.items[i])));
      cj_push(&a, cj_take(&e));
    }
    cj_put(&o, "errors", cj_take(&a));
    spec_validation_errors_free(&errs);
    spec_document_free(&doc);
    out = cj_take(&o);
  } else if (strcmp(kind, "yaml") == 0 || strcmp(kind, "yamlMarkdown") == 0) {
    const SomMetaTree *tree = emb_tree(ctx);
    const char *yaml = som_json_str_or(c, "yaml");
    SpecYamlContents decoded;
    char *err = NULL;
    if (!decode_yaml_with_schemas(yaml, tree, res, &decoded, &err)) {
      fprintf(stderr, "decode: %s\n", err ? err : "");
      exit(3);
    }
    if (strcmp(kind, "yaml") == 0) {
      char *encoded = encode_yaml_with_schemas(&decoded.document, tree, "",
                                               NULL, res, &err);
      if (encoded == NULL) {
        fprintf(stderr, "encode: %s\n", err ? err : "");
        exit(3);
      }
      cj_put(&o, "content", emb_content_of(&decoded.document));
      cj_put(&o, "encoded", cj_str(encoded));
      free(encoded);
    } else {
      char *markdown = spec_markdown_export_root(
          ctx->model, &decoded.document, &ctx->model->roots[0], &err);
      SpecMarkdownResult parsed;
      spec_markdown_parse(ctx->model, markdown, &parsed);
      SpecDocument back;
      spec_document_init(&back);
      spec_document_apply_markdown_result(&back, &parsed, 0, NULL);
      spec_markdown_result_free(&parsed);
      char *again = encode_yaml_with_schemas(
          &back, tree, decoded.model_version, NULL, res, &err);
      if (again == NULL) {
        fprintf(stderr, "encode: %s\n", err ? err : "");
        exit(3);
      }
      cj_put(&o, "markdown", cj_str(markdown));
      cj_put(&o, "yaml", cj_str(again));
      cj_put(&o, "unchanged", cj_bool(strcmp(again, yaml) == 0));
      free(again);
      free(markdown);
      spec_document_free(&back);
    }
    spec_yaml_contents_free(&decoded);
    out = cj_take(&o);
  } else if (strcmp(kind, "markdown") == 0) {
    SpecMarkdownResult parsed;
    spec_markdown_parse(ctx->model, som_json_str_or(c, "markdown"), &parsed);
    SpecDocument doc;
    spec_document_init(&doc);
    spec_document_apply_markdown_result(&doc, &parsed, 1, NULL);
    spec_markdown_result_free(&parsed);
    char *err = NULL;
    char *exported = spec_markdown_export_root(ctx->model, &doc,
                                               &ctx->model->roots[0], &err);
    cj_put(&o, "content", emb_content_of(&doc));
    cj_put(&o, "exported", cj_str(exported != NULL ? exported : ""));
    free(exported);
    free(err);
    spec_document_free(&doc);
    out = cj_take(&o);
  } else if (strcmp(kind, "docspecs") == 0) {
    DocSpecsSchema *schema = NULL;
    char *err = NULL;
    if (!docspecs_schema_from_yaml_text(ctx->docspecs_schema, &schema, &err)) {
      fprintf(stderr, "docspecs schema: %s\n", err ? err : "");
      exit(3);
    }
    DocSpecsValidator val = docspecs_validator_new_with_schemas(schema, 0, res);
    DocSpecsViolationList list;
    docspecs_violation_list_init(&list);
    docspecs_validator_validate_markdown(&val, som_json_str_or(c, "markdown"),
                                         &list);
    CjOut a;
    cj_arr(&a);
    for (size_t i = 0; i < list.len; i++) {
      const DocSpecsViolation *v = &list.items[i];
      if (strncmp(v->rule, "embedded", 8) != 0)
        continue;
      CjOut e;
      cj_obj(&e);
      cj_put(&e, "rule", cj_str(v->rule));
      cj_put(&e, "sectionId",
             v->section_id[0] == '\0' ? som_strdup("null")
                                      : cj_str(v->section_id));
      cj_put(&e, "line", cj_int(v->line));
      cj_put(&e, "message", emb_message(v->message));
      cj_put(&e, "warning",
             cj_bool(strcmp(v->rule, DOCSPECS_RULE_EMBEDDED_COMMENTS) == 0));
      cj_push(&a, cj_take(&e));
    }
    cj_put(&o, "violations", cj_take(&a));
    docspecs_violation_list_free(&list);
    docspecs_schema_free(schema);
    out = cj_take(&o);
  } else if (strcmp(kind, "docspecsSchema") == 0) {
    DocSpecsSchema *s = NULL;
    char *err = NULL;
    int ok = docspecs_schema_from_yaml_text(som_json_str_or(c, "schema"), &s,
                                            &err);
    cj_put(&o, "error",
           ok ? som_strdup("null") : cj_str(err != NULL ? err : ""));
    free(err);
    docspecs_schema_free(s);
    out = cj_take(&o);
  } else if (strcmp(kind, "boundWrite") == 0) {
    SpecDocument doc;
    emb_with_content(c, &doc);
    SpecEmbeddedBinding *b = spec_embedded_binding_new(ctx->model, res);
    spec_document_set_embedded_binding(&doc, b);
    spec_embedded_binding_release(b);
    CjOut a;
    cj_arr(&a);
    const SomJson *writes = som_json_get(c, "writes");
    for (size_t i = 0; i < som_json_array_len(writes); i++) {
      const SomJson *w = som_json_array_at(writes, i);
      const char *p = som_json_str_or(w, "path");
      SpecEmbeddedError e;
      spec_embedded_error_init(&e);
      CjOut r;
      cj_obj(&r);
      if (spec_document_try_set_content(&doc, p, som_json_str_or(w, "text"),
                                        &e)) {
        cj_put(&r, "text", cj_opt_str(spec_document_content(&doc, p)));
      } else {
        cj_put(&r, "refused", cj_str(e.code));
        cj_put(&r, "message", emb_message(e.message));
      }
      cj_push(&a, cj_take(&r));
      spec_embedded_error_free(&e);
    }
    cj_put(&o, "results", cj_take(&a));
    spec_document_free(&doc);
    out = cj_take(&o);
  } else if (strcmp(kind, "review") == 0) {
    SpecDocument doc;
    emb_with_content(c, &doc);
    SpecEmbeddedBinding *b = spec_embedded_binding_new(ctx->model, res);
    spec_document_set_embedded_binding(&doc, b);
    spec_embedded_binding_release(b);
    SpecReviewAnnotations review = spec_review_annotations_make(&doc, NULL);
    const char *op = som_json_str_or(c, "op");
    SpecMarkReport report;
    if (strcmp(op, "acceptAll") == 0) {
      spec_review_annotations_accept_all_marks(&review, NULL, &report);
    } else if (strcmp(op, "rejectAll") == 0) {
      spec_review_annotations_reject_all_marks(&review, NULL, &report);
    } else {
      SpecReviewAnnotationError rerr;
      spec_review_annotation_error_init(&rerr);
      spec_review_annotations_remove_all_annotations(&review, &report, &rerr);
      spec_review_annotation_error_free(&rerr);
    }
    CjOut applied, refused;
    cj_arr(&applied);
    for (size_t i = 0; i < report.applied_len; i++)
      cj_push(&applied, cj_str(report.applied[i].path));
    cj_arr(&refused);
    for (size_t i = 0; i < report.refused_len; i++)
      cj_push(&refused, spec_mark_refusal_to_json(&report.refused[i]));
    cj_put(&o, "applied", cj_take(&applied));
    cj_put(&o, "refused", cj_take(&refused));
    cj_put(&o, "content", emb_content_of(&doc));
    spec_mark_report_free(&report);
    spec_document_free(&doc);
    out = cj_take(&o);
  } else if (strcmp(kind, "resolve") == 0) {
    const SpecResolvedSchema *found =
        spec_schema_resolver_resolve(res, som_json_str_or(c, "schema"));
    if (found == NULL) {
      cj_put(&o, "found", som_strdup("false"));
    } else {
      cj_put(&o, "found", som_strdup("true"));
      cj_put(&o, "source", cj_str(found->source));
      char *rel = found->file != NULL
                      ? emb_relative(found->file, ctx->corpus_dir)
                      : NULL;
      if (strncmp(found->uri, "file:", 5) == 0)
        cj_put(&o, "file", cj_str(rel != NULL ? rel : ""));
      else
        cj_put(&o, "uri", cj_str(found->uri));
      if (strcmp(found->source, "override") == 0 &&
          strncmp(found->uri, "file:", 5) != 0)
        cj_put(&o, "file", cj_str(rel != NULL ? rel : ""));
      free(rel);
    }
    out = cj_take(&o);
  } else {
    fprintf(stderr, "unknown case kind %s\n", kind);
    exit(3);
  }
  som_buf_free(&o.b);
  spec_schema_resolver_free(res);
  return out;
}

static void emb_finding_lines(SomBuf *b, const char *tag,
                              const SomJson *list) {
  for (size_t i = 0; i < som_json_array_len(list); i++) {
    const SomJson *f = som_json_array_at(list, i);
    const SomJson *code = som_json_get(f, "code");
    if (code == NULL)
      code = som_json_get(f, "rule");
    som_buf_puts(b, tag);
    som_buf_putc(b, '\t');
    cj_dart_into(b, code);
    som_buf_putc(b, '\t');
    cj_opt_into(b, som_json_get(f, "line"));
    som_buf_putc(b, '\t');
    cj_opt_into(b, som_json_get(f, "message"));
    som_buf_putc(b, '\n');
  }
}

/* The content lines `C\t<path>\t<value>` of an outcome's `content`. */
static void emb_content_lines(SomBuf *b, const SomJson *content) {
  if (content == NULL || content->type != SOM_JSON_OBJECT)
    return;
  for (size_t k = 0; k < content->as.object.len; k++) {
    som_buf_puts(b, "C\t");
    som_buf_puts(b, content->as.object.members[k].key);
    som_buf_putc(b, '\t');
    SomBuf t;
    som_buf_init(&t);
    cj_dart_into(&t, content->as.object.members[k].value);
    char *s = som_buf_take(&t);
    cj_esc_into(b, s);
    free(s);
    som_buf_putc(b, '\n');
  }
}

/* The log of every case, as `embeddedLog` of the Dart runner writes it. */
static char *emb_log(const SomJson *cases, SomJson **outcomes) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM embedded sections \xE2\x80\x94 "
                   "corpus/embedded_cases.json.\n");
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
#define G(k) som_json_get(e, k)
    if (strcmp(kind, "parse") == 0) {
      som_buf_puts(&b, "OK\t");
      cj_dart_into(&b, G("ok"));
      som_buf_putc(&b, '\n');
      if (som_json_bool_or(e, "ok")) {
        som_buf_puts(&b, "VALUE\t");
        cj_text_into(&b, G("value"));
        som_buf_putc(&b, '\n');
      }
      const SomJson *errors = G("errors");
      for (size_t k = 0; k < som_json_array_len(errors); k++) {
        som_buf_puts(&b, "ERROR\t");
        cj_opt_into(&b, som_json_array_at(errors, k));
        som_buf_putc(&b, '\n');
      }
      som_buf_puts(&b, "COMMENT\t");
      cj_opt_into(&b, G("commentLine"));
      som_buf_putc(&b, '\n');
      const SomJson *lines = G("lines");
      if (lines != NULL && lines->type == SOM_JSON_OBJECT) {
        for (size_t k = 0; k < lines->as.object.len; k++) {
          const char *key = lines->as.object.members[k].key;
          som_buf_puts(&b, "LINE\t");
          som_buf_puts(&b, key[0] == '\0' ? "/" : key);
          som_buf_putc(&b, '\t');
          cj_dart_into(&b, lines->as.object.members[k].value);
          som_buf_putc(&b, '\n');
        }
      }
    } else if (strcmp(kind, "write") == 0) {
      som_buf_puts(&b, "TEXT\t");
      cj_esc_into(&b, som_json_str_or(e, "text"));
      som_buf_putc(&b, '\n');
    } else if (strcmp(kind, "rewrite") == 0) {
      som_buf_puts(&b, "TEXT\t");
      cj_esc_into(&b, som_json_str_or(e, "text"));
      som_buf_puts(&b, "\nUNCHANGED\t");
      cj_dart_into(&b, G("unchanged"));
      som_buf_putc(&b, '\n');
    } else if (strcmp(kind, "check") == 0) {
      emb_finding_lines(&b, "F", G("findings"));
    } else if (strcmp(kind, "setEmbedded") == 0) {
      if (cj_has(e, "refused")) {
        som_buf_puts(&b, "REFUSED\t");
        cj_dart_into(&b, G("refused"));
        som_buf_putc(&b, '\n');
        emb_finding_lines(&b, "F", G("findings"));
        som_buf_puts(&b, "STORED\t");
        cj_opt_into(&b, G("stored"));
        som_buf_putc(&b, '\n');
      } else {
        som_buf_puts(&b, "TEXT\t");
        cj_opt_into(&b, G("text"));
        som_buf_putc(&b, '\n');
      }
    } else if (strcmp(kind, "embedded") == 0) {
      if (cj_has(e, "error")) {
        som_buf_puts(&b, "ERROR\t");
        cj_dart_into(&b, G("error"));
      } else {
        som_buf_puts(&b, "VALUE\t");
        cj_text_into(&b, G("value"));
      }
      som_buf_putc(&b, '\n');
    } else if (strcmp(kind, "entry") == 0) {
      som_buf_puts(&b, "ENTRY\t");
      cj_text_into(&b, G("entry"));
      som_buf_putc(&b, '\n');
    } else if (strcmp(kind, "validate") == 0) {
      const SomJson *errors = G("errors");
      for (size_t k = 0; k < som_json_array_len(errors); k++) {
        const SomJson *f = som_json_array_at(errors, k);
        som_buf_puts(&b, "E\t");
        cj_dart_into(&b, som_json_get(f, "path"));
        som_buf_putc(&b, '\t');
        cj_dart_into(&b, som_json_get(f, "code"));
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_get(f, "line"));
        som_buf_putc(&b, '\t');
        cj_dart_into(&b, som_json_get(f, "warning"));
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_get(f, "message"));
        som_buf_putc(&b, '\n');
      }
    } else if (strcmp(kind, "yaml") == 0 || strcmp(kind, "markdown") == 0) {
      emb_content_lines(&b, G("content"));
      if (strcmp(kind, "yaml") == 0) {
        som_buf_puts(&b, "ENCODED\t");
        cj_esc_into(&b, som_json_str_or(e, "encoded"));
      } else {
        som_buf_puts(&b, "EXPORTED\t");
        cj_esc_into(&b, som_json_str_or(e, "exported"));
      }
      som_buf_putc(&b, '\n');
    } else if (strcmp(kind, "yamlMarkdown") == 0) {
      som_buf_puts(&b, "MARKDOWN\t");
      cj_esc_into(&b, som_json_str_or(e, "markdown"));
      som_buf_puts(&b, "\nYAML\t");
      cj_esc_into(&b, som_json_str_or(e, "yaml"));
      som_buf_puts(&b, "\nUNCHANGED\t");
      cj_dart_into(&b, G("unchanged"));
      som_buf_putc(&b, '\n');
    } else if (strcmp(kind, "docspecs") == 0) {
      const SomJson *vs = G("violations");
      for (size_t k = 0; k < som_json_array_len(vs); k++) {
        const SomJson *f = som_json_array_at(vs, k);
        som_buf_puts(&b, "V\t");
        cj_dart_into(&b, som_json_get(f, "rule"));
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_get(f, "sectionId"));
        som_buf_putc(&b, '\t');
        cj_dart_into(&b, som_json_get(f, "line"));
        som_buf_putc(&b, '\t');
        cj_dart_into(&b, som_json_get(f, "warning"));
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_get(f, "message"));
        som_buf_putc(&b, '\n');
      }
    } else if (strcmp(kind, "docspecsSchema") == 0) {
      som_buf_puts(&b, "ERROR\t");
      cj_opt_into(&b, G("error"));
      som_buf_putc(&b, '\n');
    } else if (strcmp(kind, "boundWrite") == 0) {
      const SomJson *results = G("results");
      for (size_t k = 0; k < som_json_array_len(results); k++) {
        const SomJson *r = som_json_array_at(results, k);
        som_buf_puts(&b, "W\t");
        som_buf_puti(&b, (long long)k);
        if (som_json_get(r, "refused") != NULL) {
          som_buf_puts(&b, "\tREFUSED\t");
          cj_dart_into(&b, som_json_get(r, "refused"));
          som_buf_putc(&b, '\t');
          cj_opt_into(&b, som_json_get(r, "message"));
        } else {
          som_buf_puts(&b, "\tTEXT\t");
          cj_opt_into(&b, som_json_get(r, "text"));
        }
        som_buf_putc(&b, '\n');
      }
    } else if (strcmp(kind, "review") == 0) {
      const SomJson *applied = G("applied");
      for (size_t k = 0; k < som_json_array_len(applied); k++) {
        som_buf_puts(&b, "APPLIED\t");
        cj_dart_into(&b, som_json_array_at(applied, k));
        som_buf_putc(&b, '\n');
      }
      const SomJson *refused = G("refused");
      for (size_t k = 0; k < som_json_array_len(refused); k++) {
        const SomJson *r = som_json_array_at(refused, k);
        som_buf_puts(&b, "REFUSED\t");
        cj_dart_into(&b, som_json_get(r, "path"));
        som_buf_putc(&b, '\t');
        cj_dart_into(&b, som_json_get(r, "code"));
        som_buf_putc(&b, '\t');
        cj_opt_into(&b, som_json_get(r, "message"));
        som_buf_putc(&b, '\n');
      }
      emb_content_lines(&b, G("content"));
    } else if (strcmp(kind, "resolve") == 0) {
      som_buf_puts(&b, "FOUND\t");
      cj_dart_into(&b, G("found"));
      som_buf_putc(&b, '\t');
      cj_opt_into(&b, G("source"));
      som_buf_putc(&b, '\t');
      cj_opt_into(&b, G("uri"));
      som_buf_putc(&b, '\t');
      cj_opt_into(&b, G("file"));
      som_buf_putc(&b, '\n');
    }
#undef G
  }
  return som_buf_take(&b);
}

/* The embedded-sections tier: embedded_cases.json, every case kind. */
static void test_embedded(Checker *c) {
  SomJson *file = read_json("embedded_cases.json");
  EmbCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  ctx.corpus_dir = cj_normalize(g_corpus_dir);
  ctx.model = cj_load_model(som_json_str_or(file, "model"));
  cj_str_list(som_json_get(file, "overrideDirs"), &ctx.override_dirs);
  ctx.docspecs_schema = som_json_str_or(file, "docspecsSchema");
  const SomJson *cases = som_json_get(file, "cases");
  size_t n = som_json_array_len(cases);
  SomJson **outcomes = calloc(n + 1, sizeof(SomJson *));
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "embedded.%s", som_json_str_or(kase, "name"));
    outcomes[i] = cj_expect(c, name, kase, emb_run_case(c, kase, &ctx), 0);
  }
  char *log = emb_log(cases, outcomes);
  cj_check_log(c, "embedded", "embedded", log, "UPDATE_EMBEDDED");
  free(log);
  for (size_t i = 0; i < n; i++)
    som_json_free(outcomes[i]);
  free(outcomes);
  som_strlist_free(&ctx.override_dirs);
  som_meta_tree_free(ctx.tree);
  spec_model_free(ctx.model);
  free(ctx.corpus_dir);
  som_json_free(file);
}
