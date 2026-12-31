/* The document-set part of the conformance suite (`tom_specs_model_rules.md`
 * §9.7), included by tests/conformance.c after conformance_links.h: the set,
 * its report and the global rename (`document_set_cases.json`),
 * `spec_derive_fields` (`derive_cases.json`), `spec_prefill` and
 * `spec_backfill` (`prefill_cases.json`, `backfill_cases.json`). A port of the
 * Rust runner's `conformance_document_set/mod.rs` (and the Go runner's
 * `conformance_document_set_test.go`).
 *
 * Uses the helpers of conformance.c and conformance_links.h (check,
 * read_json, json_canon, json_text_canon, lk_check_json, lk_load_meta,
 * lk_finding_pairs, doc_from_state). */

/* ---- reading the tables
 * ---------------------------------------------------------- */

/* The real model (11 MB), loaded once across the tables; freed at the end. */
static SpecModel *g_ds_real_model = NULL;

static const SpecModel *ds_real_model(void) {
  if (g_ds_real_model == NULL) {
    g_ds_real_model =
        lk_load_meta("../../tom_som_dart_v0/meta/spec_model.meta.json");
  }
  return g_ds_real_model;
}

/* The real model's Blueprint metadata tree (D00SolutionBlueprint), built once;
 * freed with the model. */
static SomMetaTree *g_ds_sbp_tree = NULL;

static const SomMetaTree *ds_sbp_tree(void) {
  if (g_ds_sbp_tree == NULL) {
    char *err = NULL;
    g_ds_sbp_tree =
        som_build_meta_tree(ds_real_model(), "D00SolutionBlueprint", &err);
    free(err);
  }
  return g_ds_sbp_tree;
}

static void ds_release_real_model(void) {
  if (g_ds_sbp_tree != NULL)
    som_meta_tree_free(g_ds_sbp_tree);
  g_ds_sbp_tree = NULL;
  if (g_ds_real_model != NULL)
    spec_model_free(g_ds_real_model);
  g_ds_real_model = NULL;
}

/* The fixture model a table names (`links.meta.json` by default). */
static SpecModel *ds_table_model(const SomJson *table) {
  const char *name = som_json_as_str(som_json_get(table, "model"));
  return lk_load_meta(name != NULL ? name : "links.meta.json");
}

/* A model given inline as JSON, or NULL. */
static SpecModel *ds_model_from(const SomJson *v) {
  if (v == NULL || v->type != SOM_JSON_OBJECT)
    return NULL;
  return spec_model_from_json(v);
}

/* The model a case runs against: an inline one, the real one for a case
 * marked `som`, or the fixture. */
static const SpecModel *ds_model_of(const SpecModel *fixture,
                                    const SpecModel *inline_model,
                                    const SomJson *cc) {
  if (inline_model != NULL)
    return inline_model;
  if (strcmp(som_json_str_or(cc, "model"), "som") == 0)
    return ds_real_model();
  return fixture;
}

/* The documents of a case, `[[name, state], ...]`. */
typedef struct {
  SpecDocument *docs;
  SpecNamedDocument *named;
  size_t len;
} DsDocs;

static void ds_docs_read(const SomJson *entries, DsDocs *out) {
  size_t n = som_json_array_len(entries);
  out->docs = (SpecDocument *)calloc(n ? n : 1, sizeof(SpecDocument));
  out->named =
      (SpecNamedDocument *)calloc(n ? n : 1, sizeof(SpecNamedDocument));
  out->len = 0;
  for (size_t i = 0; i < n; i++) {
    const SomJson *pair = som_json_array_at(entries, i);
    const char *name = som_json_as_str(som_json_array_at(pair, 0));
    if (name == NULL)
      continue;
    DocumentJson state;
    document_json_from_json(som_json_array_at(pair, 1), &state);
    doc_from_state(&out->docs[out->len], &state);
    document_json_free(&state);
    out->named[out->len].name = name;
    out->named[out->len].document = &out->docs[out->len];
    out->len++;
  }
}

static void ds_docs_free(DsDocs *d) {
  for (size_t i = 0; i < d->len; i++)
    spec_document_free(&d->docs[i]);
  free(d->docs);
  free(d->named);
}

/* The set of a case's documents: 1, or 0 with `*why` (owned). */
static int ds_must_set(const SpecModel *model, const SomJson *cc,
                       SpecDocumentSet *out, char **why) {
  DsDocs docs;
  ds_docs_read(som_json_get(cc, "documents"), &docs);
  SpecDocumentSetError err;
  spec_document_set_error_init(&err);
  int ok = spec_document_set_new(model, docs.named, docs.len, out, &err);
  if (!ok)
    *why = spec_document_set_error_display(&err);
  spec_document_set_error_free(&err);
  ds_docs_free(&docs);
  return ok;
}

/* The case's `pairs` list: 1 and `*out`, or 0 when it has none. */
static int ds_case_pairs(const SomJson *cc, SomStrList *out) {
  const SomJson *p = som_json_get(cc, "pairs");
  if (p == NULL || p->type != SOM_JSON_ARRAY)
    return 0;
  som_strlist_init(out);
  for (size_t i = 0; i < som_json_array_len(p); i++) {
    const SomJson *x = som_json_array_at(p, i);
    const char *s = som_json_as_str(x);
    if (s != NULL) {
      som_strlist_push_copy(out, s);
    } else {
      som_strlist_push(out, json_text(x));
    }
  }
  return 1;
}

static size_t ds_len(const SomJson *v) {
  return v != NULL && v->type == SOM_JSON_ARRAY ? som_json_array_len(v) : 0;
}

static int ds_json_eq(const SomJson *a, const SomJson *b) {
  char *x = json_canon(a);
  char *y = json_canon(b);
  int eq = strcmp(x, y) == 0;
  free(x);
  free(y);
  return eq;
}

/* Compares one case's output (JSON text, owned) with its expectation. */
static void ds_check_case(Checker *c, const char *tag, char *got,
                          const SomJson *want) {
  if (want == NULL) {
    char *g = json_text_canon(got);
    check(c, tag, strcmp(g, "null") == 0, g);
    free(g);
    free(got);
    return;
  }
  lk_check_json(c, tag, got, want);
}

static void ds_put_str(SomBuf *b, const char *s) { lk_str(b, s); }

static void ds_put_strs(SomBuf *b, const SomStrList *l) {
  som_buf_putc(b, '[');
  for (size_t i = 0; i < l->len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    ds_put_str(b, l->items[i]);
  }
  som_buf_putc(b, ']');
}

/* `{"threw": why}`, taking `why`: a case whose set cannot be built. */
static char *ds_threw(char *why) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"threw\":");
  ds_put_str(&b, why);
  som_buf_putc(&b, '}');
  free(why);
  return som_buf_take(&b);
}

/* ---- the set
 * ------------------------------------------------------------------- */

static char *ds_construction_case(const SpecModel *model, const SomJson *cc) {
  DsDocs docs;
  ds_docs_read(som_json_get(cc, "documents"), &docs);
  SpecDocumentSet s;
  SpecDocumentSetError err;
  spec_document_set_error_init(&err);
  int ok = som_json_bool_or(cc, "fragments")
               ? spec_document_set_from_fragments(model, docs.named, docs.len,
                                                  &s, &err)
               : spec_document_set_new(model, docs.named, docs.len, &s, &err);
  ds_docs_free(&docs);
  SomBuf b;
  som_buf_init(&b);
  if (!ok) {
    som_buf_puts(&b, "{\"refused\":");
    lk_take_raw(&b, spec_document_set_error_to_json(&err));
    som_buf_putc(&b, '}');
  } else {
    som_buf_puts(&b, "{\"blueprintRoot\":");
    if (s.blueprint_root[0] == '\0') {
      som_buf_puts(&b, "null");
    } else {
      ds_put_str(&b, s.blueprint_root);
    }
    SomStrList l;
    spec_document_set_names(&s, &l);
    som_buf_puts(&b, ",\"names\":");
    ds_put_strs(&b, &l);
    som_strlist_free(&l);
    spec_document_set_roots(&s, &l);
    som_buf_puts(&b, ",\"roots\":");
    ds_put_strs(&b, &l);
    som_strlist_free(&l);
    spec_document_set_missing_roots(&s, &l);
    som_buf_puts(&b, ",\"missingRoots\":");
    ds_put_strs(&b, &l);
    som_strlist_free(&l);
    som_buf_puts(&b, ",\"pairs\":[");
    for (size_t i = 0; i < s.pairs_len; i++) {
      if (i > 0)
        som_buf_putc(&b, ',');
      lk_take_raw(&b, spec_sync_pair_to_json(&s.pairs[i]));
    }
    som_buf_puts(&b, "]}");
    spec_document_set_free(&s);
  }
  spec_document_set_error_free(&err);
  return som_buf_take(&b);
}

static char *ds_report_case(const SpecModel *model, const SomJson *cc) {
  SpecDocumentSet s;
  char *why = NULL;
  if (!ds_must_set(model, cc, &s, &why))
    return ds_threw(why);
  SomStrList pairs;
  int scoped = ds_case_pairs(cc, &pairs);
  SpecSyncReport r;
  spec_sync_report(&s, scoped ? &pairs : NULL, &r);
  char *out = spec_sync_report_to_json(&r);
  spec_sync_report_free(&r);
  if (scoped)
    som_strlist_free(&pairs);
  spec_document_set_free(&s);
  return out;
}

static char *ds_rename_case(const SpecModel *model, const SomJson *cc) {
  SpecDocumentSet s;
  char *why = NULL;
  if (!ds_must_set(model, cc, &s, &why))
    return ds_threw(why);
  SpecRenameChanges changes;
  SpecRenameError err;
  spec_rename_error_init(&err);
  SomBuf b;
  som_buf_init(&b);
  if (!spec_rename_id(&s, som_json_str_or(cc, "from"),
                      som_json_str_or(cc, "to"), &changes, &err)) {
    som_buf_puts(&b, "{\"refused\":");
    ds_put_strs(&b, &err.documents);
    som_buf_putc(&b, '}');
  } else {
    SpecSyncReport after;
    spec_sync_report(&s, NULL, &after);
    size_t n = 0;
    for (size_t i = 0; i < after.findings_len; i++) {
      if (!spec_sync_finding_is_info(&after.findings[i]))
        n++;
    }
    som_buf_puts(&b, "{\"changes\":[");
    for (size_t i = 0; i < changes.len; i++) {
      if (i > 0)
        som_buf_putc(&b, ',');
      lk_take_raw(&b, spec_rename_change_to_json(&changes.items[i]));
    }
    som_buf_puts(&b, "],\"cleanAfter\":");
    som_buf_puts(&b, spec_sync_report_clean(&after) ? "true" : "false");
    som_buf_puts(&b, ",\"findingsAfter\":");
    som_buf_puti(&b, (long long)n);
    som_buf_putc(&b, '}');
    spec_sync_report_free(&after);
  }
  spec_rename_changes_free(&changes);
  spec_rename_error_free(&err);
  spec_document_set_free(&s);
  return som_buf_take(&b);
}

static void ds_add_token(SomStrList *out, const char *t) {
  if (t != NULL && !som_strlist_contains(out, t))
    som_strlist_push_copy(out, t);
}

/* Every token a document-set expectation shows (the Dart test's
 * `_setTokens`). */
static void ds_set_tokens(const SomJson *e, SomStrList *out) {
  som_strlist_init(out);
  if (e == NULL)
    return;
  const SomJson *refused = som_json_get(e, "refused");
  if (refused != NULL && refused->type == SOM_JSON_OBJECT) {
    ds_add_token(out, som_json_str_or(refused, "refusal"));
  }
  if (refused != NULL && refused->type == SOM_JSON_ARRAY)
    ds_add_token(out, "refused");
  const SomJson *pairs = som_json_get(e, "pairs");
  if (pairs != NULL && pairs->type != SOM_JSON_NULL && refused == NULL) {
    ds_add_token(out, "built");
    if (ds_len(som_json_get(e, "missingRoots")) > 0)
      ds_add_token(out, "missingRoots");
  }
  const SomJson *findings = som_json_get(e, "findings");
  if (findings != NULL && findings->type == SOM_JSON_ARRAY) {
    const SomJson *clean = som_json_get(e, "clean");
    if (clean != NULL && clean->type == SOM_JSON_BOOL && clean->as.boolean) {
      ds_add_token(out, "clean");
    }
    if (ds_len(som_json_get(e, "notStarted")) > 0)
      ds_add_token(out, "notStarted");
    if (ds_len(som_json_get(e, "notStartedPairs")) > 0) {
      ds_add_token(out, "notStartedPairs");
    }
    for (size_t i = 0; i < som_json_array_len(findings); i++) {
      const SomJson *f = som_json_array_at(findings, i);
      ds_add_token(out, som_json_str_or(f, "code"));
      ds_add_token(out, som_json_str_or(f, "resolution"));
    }
    const SomJson *docs = som_json_get(e, "documentFindings");
    for (size_t i = 0; i < ds_len(docs); i++) {
      const SomJson *errors = som_json_array_at(som_json_array_at(docs, i), 1);
      for (size_t k = 0; k < ds_len(errors); k++) {
        ds_add_token(out,
                     som_json_str_or(som_json_array_at(errors, k), "code"));
      }
    }
  }
  if (ds_len(som_json_get(e, "changes")) > 0)
    ds_add_token(out, "renamed");
}

static void test_document_set(Checker *c) {
  SomJson *table = read_json("document_set_cases.json");
  SpecModel *fixture = ds_table_model(table);
  static const char *const groups[3] = {"construction", "reports", "renames"};
  char tag[640];
  for (int g = 0; g < 3; g++) {
    const char *group = groups[g];
    const SomJson *cases = som_json_get(table, group);
    for (size_t i = 0; i < som_json_array_len(cases); i++) {
      const SomJson *cc = som_json_array_at(cases, i);
      const char *name = som_json_str_or(cc, "name");
      SpecModel *inline_model = NULL;
      const SpecModel *model = fixture;
      char *got;
      if (g == 0) {
        inline_model = ds_model_from(som_json_get(cc, "meta"));
        if (inline_model != NULL)
          model = inline_model;
        got = ds_construction_case(model, cc);
      } else if (g == 1) {
        inline_model = ds_model_from(som_json_get(cc, "inline"));
        model = ds_model_of(fixture, inline_model, cc);
        got = ds_report_case(model, cc);
      } else {
        got = ds_rename_case(model, cc);
      }
      snprintf(tag, sizeof(tag), "set.%s[%s]", group, name);
      ds_check_case(c, tag, got, som_json_get(cc, "expect"));
      SomStrList shown;
      ds_set_tokens(som_json_get(cc, "expect"), &shown);
      const SomJson *intent = som_json_get(cc, "intent");
      for (size_t k = 0; k < ds_len(intent); k++) {
        const char *token = som_json_as_str(som_json_array_at(intent, k));
        snprintf(tag, sizeof(tag), "set.%s.intent[%s: %s]", group, name,
                 token != NULL ? token : "");
        check(c, tag, token != NULL && som_strlist_contains(&shown, token), "");
      }
      som_strlist_free(&shown);
      if (inline_model != NULL)
        spec_model_free(inline_model);
    }
  }

  /* DSC4: the real model pairs every synced class. */
  SpecDocumentSet real;
  SpecDocumentSetError err;
  spec_document_set_error_init(&err);
  if (!spec_document_set_new(ds_real_model(), NULL, 0, &real, &err)) {
    char *why = spec_document_set_error_display(&err);
    check(c, "set.DSC4.blueprintRoot", 0, why);
    check(c, "set.DSC4.pairs", 0, why);
    free(why);
  } else {
    check(c, "set.DSC4.blueprintRoot",
          strcmp(real.blueprint_root, "D00SolutionBlueprint") == 0,
          real.blueprint_root);
    char count[32];
    snprintf(count, sizeof(count), "%zu", real.pairs_len);
    check(c, "set.DSC4.pairs", real.pairs_len == 133, count);
    spec_document_set_free(&real);
  }
  spec_document_set_error_free(&err);
  spec_model_free(fixture);
  som_json_free(table);
}

/* ---- derive fields
 * ---------------------------------------------------------------- */

static char *ds_derive_case(const SpecModel *model, const SomJson *cc) {
  DocumentJson state;
  document_json_from_json(som_json_get(cc, "state"), &state);
  SpecDocument doc;
  doc_from_state(&doc, &state);
  document_json_free(&state);
  SpecDeriveOptions options;
  memset(&options, 0, sizeof(options));
  int marked = 1;
  som_json_as_bool(som_json_get(cc, "marked"), &marked);
  options.marked = marked;
  options.author = som_json_str_or(cc, "author");
  options.at = som_json_str_or(cc, "at");
  options.dry_run = som_json_bool_or(cc, "dryRun");
  int propose = 1;
  som_json_as_bool(som_json_get(cc, "proposeUnbackedRows"), &propose);
  options.no_unbacked_rows = !propose;
  SpecDocument baseline;
  int has_baseline = som_json_get(cc, "baseline") != NULL;
  if (has_baseline) {
    DocumentJson bj;
    document_json_from_json(som_json_get(cc, "baseline"), &bj);
    doc_from_state(&baseline, &bj);
    document_json_free(&bj);
    options.baseline = &baseline;
  }
  SomStrList scope;
  som_strlist_init(&scope);
  const SomJson *scope_json = som_json_get(cc, "scope");
  if (scope_json != NULL) {
    for (size_t i = 0; i < som_json_array_len(scope_json); i++) {
      const char *sp = som_json_as_str(som_json_array_at(scope_json, i));
      if (sp != NULL)
        som_strlist_push_copy(&scope, sp);
    }
    options.scope = &scope;
  }
  SpecDeriveResult first, second;
  spec_derive_fields(model, &doc, &options, &first);
  spec_derive_fields(model, &doc, &options, &second);
  som_strlist_free(&scope);
  if (has_baseline)
    spec_document_free(&baseline);
  /* The first run's result is read after the second, as the reference runners
   * read it (the same document unless it is a dry run). */
  char *first_json = spec_derive_result_to_json(&first, &doc);
  const SpecDocument *written = spec_derive_result_written(&second, &doc);
  SpecValidationErrors after;
  validate_document(model, written, &after);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"first\":");
  lk_take_raw(&b, first_json);
  som_buf_puts(&b, ",\"second\":");
  lk_take_raw(&b, spec_derive_result_to_json(&second, &doc));
  som_buf_puts(&b, ",\"findingsAfter\":");
  lk_take_raw(&b, lk_finding_pairs(&after));
  som_buf_puts(&b, ",\"given\":");
  lk_take_raw(&b, spec_document_stores_json(&doc));
  som_buf_putc(&b, '}');
  spec_validation_errors_free(&after);
  spec_derive_result_free(&first);
  spec_derive_result_free(&second);
  spec_document_free(&doc);
  return som_buf_take(&b);
}

static int ds_num_is(const SomJson *v, long long want) {
  long long n;
  if (som_json_as_i64(v, &n))
    return n == want;
  return v != NULL && v->type == SOM_JSON_FLOAT && v->as.real == (double)want;
}

/* Whether the intent `token` holds for the case's expectation; -1 for an
 * unknown token. */
static int ds_derive_intent_holds(const char *token, const SomJson *cc) {
  const SomJson *e = som_json_get(cc, "expect");
  const SomJson *first = som_json_get(e, "first");
  if (e == NULL || first == NULL)
    return 0;
  const SomJson *changes = som_json_get(first, "changes");
  size_t n = ds_len(changes);
  if (strcmp(token, "nothing") == 0)
    return n == 0;
  if (strcmp(token, "step1") == 0 || strcmp(token, "step2") == 0 ||
      strcmp(token, "step3") == 0) {
    for (size_t i = 0; i < n; i++) {
      if (ds_num_is(som_json_get(som_json_array_at(changes, i), "step"),
                    token[4] - '0')) {
        return 1;
      }
    }
    return 0;
  }
  if (strcmp(token, "rowAdded") == 0 || strcmp(token, "rowRemoved") == 0) {
    for (size_t i = 0; i < n; i++) {
      if (strcmp(som_json_str_or(som_json_array_at(changes, i), "kind"),
                 token) == 0) {
        return 1;
      }
    }
    return 0;
  }
  if (strcmp(token, "marked") == 0) {
    for (size_t i = 0; i < n; i++) {
      if (strchr(som_json_str_or(som_json_array_at(changes, i), "new"), '{') !=
          NULL) {
        return 1;
      }
    }
    return 0;
  }
  if (strcmp(token, "clean") == 0)
    return ds_len(som_json_get(e, "findingsAfter")) == 0;
  if (strcmp(token, "idempotent") == 0) {
    const SomJson *second = som_json_get(e, "second");
    if (second == NULL)
      return 0;
    return ds_len(som_json_get(second, "changes")) == 0 &&
           ds_json_eq(som_json_get(second, "document"),
                      som_json_get(first, "document"));
  }
  if (strcmp(token, "unchanged") == 0) {
    return ds_json_eq(som_json_get(e, "given"), som_json_get(cc, "state"));
  }
  if (strcmp(token, "sameAsMismatch") == 0) {
    const SomJson *after = som_json_get(e, "findingsAfter");
    for (size_t i = 0; i < ds_len(after); i++) {
      if (strcmp(som_json_str_or(som_json_array_at(after, i), "code"),
                 "sameAsMismatch") == 0) {
        return 1;
      }
    }
    return 0;
  }
  if (strcmp(token, "inScope") == 0) {
    const SomJson *scope = som_json_get(cc, "scope");
    for (size_t i = 0; i < n; i++) {
      const char *p = som_json_str_or(som_json_array_at(changes, i), "path");
      int in = 0;
      for (size_t k = 0; k < som_json_array_len(scope) && !in; k++) {
        const char *sp = som_json_as_str(som_json_array_at(scope, k));
        size_t m = sp != NULL ? strlen(sp) : 0;
        in = sp != NULL && strncmp(p, sp, m) == 0 &&
             (p[m] == '\0' || p[m] == '/');
      }
      if (!in)
        return 0;
    }
    return 1;
  }
  if (strcmp(token, "precise") == 0) {
    /* No new value with a run of four 0s or 9s inside a decimal fraction
     * (`\d\.\d*(0000|9999)\d`). */
    if (n == 0)
      return 0;
    for (size_t i = 0; i < n; i++) {
      const char *v = som_json_str_or(som_json_array_at(changes, i), "new");
      for (const char *q = v; *q != '\0'; q++) {
        if (!(q > v && q[-1] >= '0' && q[-1] <= '9' && *q == '.'))
          continue;
        const char *r = q + 1;
        while (*r >= '0' && *r <= '9') {
          if ((strncmp(r, "0000", 4) == 0 || strncmp(r, "9999", 4) == 0) &&
              r[4] >= '0' && r[4] <= '9') {
            return 0;
          }
          r++;
        }
      }
    }
    return 1;
  }
  if (strcmp(token, "inverseMissing") == 0) {
    const SomJson *after = som_json_get(e, "findingsAfter");
    for (size_t i = 0; i < ds_len(after); i++) {
      if (strcmp(som_json_str_or(som_json_array_at(after, i), "code"),
                 "inverseMissing") == 0) {
        return 1;
      }
    }
    return 0;
  }
  if (strcmp(token, "storedIds") == 0) {
    /* Every row the run added stores an id no position can mean (not
     * `<prefix><number>`). */
    const SomJson *lists =
        som_json_get(som_json_get(first, "document"), "lists");
    int any = 0;
    for (size_t i = 0; i < n; i++) {
      const SomJson *x = som_json_array_at(changes, i);
      if (strcmp(som_json_str_or(x, "kind"), "rowAdded") != 0)
        continue;
      any = 1;
      const char *path = som_json_str_or(x, "path");
      const char *dash = strrchr(path, '-');
      if (dash == NULL)
        return 0;
      char list[1024];
      snprintf(list, sizeof(list), "%.*s", (int)(dash - path), path);
      const char *id = som_json_as_str(
          som_json_get(som_json_get(som_json_get(lists, list), "ids"), path));
      if (id == NULL)
        return 0;
      const char *idash = strrchr(id, '-');
      if (idash != NULL && idash[1] != '\0') {
        int digits = 1;
        for (const char *q = idash + 1; *q != '\0'; q++) {
          if (*q < '0' || *q > '9')
            digits = 0;
        }
        if (digits)
          return 0;
      }
    }
    return any;
  }
  if (strcmp(token, "unmarkable") == 0 ||
      strcmp(token, "derivedLookupMiss") == 0 ||
      strcmp(token, "derivedValueUnbacked") == 0 ||
      strcmp(token, "missingRequiredField") == 0) {
    const SomJson *u = som_json_get(first, "unresolved");
    for (size_t i = 0; i < ds_len(u); i++) {
      if (strcmp(som_json_str_or(som_json_array_at(u, i), "code"), token) == 0)
        return 1;
    }
    return 0;
  }
  return -1;
}

static const char *ds_intent_detail(int holds) {
  return holds < 0 ? "unknown intent token" : "does not hold";
}

static void test_derive_fields(Checker *c) {
  SomJson *table = read_json("derive_cases.json");
  SpecModel *model = ds_table_model(table);
  const SomJson *cases = som_json_get(table, "cases");
  char tag[640];
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *cc = som_json_array_at(cases, i);
    const char *name = som_json_str_or(cc, "name");
    snprintf(tag, sizeof(tag), "derive[%s]", name);
    ds_check_case(c, tag, ds_derive_case(model, cc),
                  som_json_get(cc, "expect"));
    const SomJson *intent = som_json_get(cc, "intent");
    for (size_t k = 0; k < ds_len(intent); k++) {
      const char *token = som_json_as_str(som_json_array_at(intent, k));
      if (token == NULL)
        continue;
      int holds = ds_derive_intent_holds(token, cc);
      snprintf(tag, sizeof(tag), "derive.intent[%s: %s]", name, token);
      check(c, tag, holds == 1, ds_intent_detail(holds));
    }
  }
  spec_model_free(model);
  som_json_free(table);
}

/* ---- prefill and backfill
 * ------------------------------------------------------------ */

static char *ds_prefill_run(SpecDocumentSet *s, const SomJson *cc,
                            const SpecPrefillOptions *options) {
  SpecPrefillResult r;
  SpecPrefillError err;
  spec_prefill_error_init(&err);
  char *out;
  if (spec_prefill(s, som_json_str_or(cc, "root"), options, &r, &err)) {
    out = spec_prefill_result_to_json(&r);
  } else {
    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, "{\"refused\":");
    ds_put_str(&b, spec_prefill_error_code_name(err.code));
    som_buf_putc(&b, '}');
    out = som_buf_take(&b);
  }
  spec_prefill_result_free(&r);
  spec_prefill_error_free(&err);
  return out;
}

static char *ds_prefill_case(const SpecModel *model, const SomJson *cc) {
  SpecDocumentSet s;
  char *why = NULL;
  if (!ds_must_set(model, cc, &s, &why))
    return ds_threw(why);
  SomStrList pairs;
  int scoped = ds_case_pairs(cc, &pairs);
  SpecPrefillOptions options;
  memset(&options, 0, sizeof(options));
  options.name = som_json_str_or(cc, "name_");
  options.pairs = scoped ? &pairs : NULL;
  options.date = som_json_str_or(cc, "date");
  char *first = ds_prefill_run(&s, cc, &options);
  char *second = ds_prefill_run(&s, cc, &options);
  SpecSyncReport after;
  spec_sync_report(&s, NULL, &after);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"first\":");
  lk_take_raw(&b, first);
  som_buf_puts(&b, ",\"second\":");
  lk_take_raw(&b, second);
  som_buf_puts(&b, ",\"reportAfter\":{\"countsByCode\":");
  lk_take_raw(&b, spec_sync_report_counts_by_code_json(&after));
  som_buf_puts(&b, ",\"notStartedPairs\":");
  ds_put_strs(&b, &after.not_started_pairs);
  som_buf_puts(&b, "}}");
  spec_sync_report_free(&after);
  if (scoped)
    som_strlist_free(&pairs);
  spec_document_set_free(&s);
  return som_buf_take(&b);
}

static int ds_prefill_intent_holds(const char *token, const SomJson *cc) {
  const SomJson *e = som_json_get(cc, "expect");
  const SomJson *first = som_json_get(e, "first");
  const SomJson *second = som_json_get(e, "second");
  if (e == NULL || first == NULL || second == NULL)
    return 0;
  if (strcmp(token, "created") == 0) {
    int v = 0;
    return som_json_as_bool(som_json_get(first, "created"), &v) && v;
  }
  if (strcmp(token, "filled") == 0)
    return ds_len(som_json_get(first, "filledPairs")) > 0;
  if (strcmp(token, "skipped") == 0)
    return ds_len(som_json_get(first, "skippedPairs")) > 0;
  if (strcmp(token, "derived") == 0) {
    return ds_len(som_json_get(som_json_get(first, "derived"), "changes")) > 0;
  }
  if (strcmp(token, "idempotent") == 0) {
    return ds_len(som_json_get(second, "filledPairs")) == 0 &&
           ds_len(som_json_get(som_json_get(second, "derived"), "changes")) ==
               0 &&
           ds_json_eq(som_json_get(second, "document"),
                      som_json_get(first, "document"));
  }
  if (strcmp(token, "agrees") == 0) {
    const SomJson *counts =
        som_json_get(som_json_get(e, "reportAfter"), "countsByCode");
    for (size_t i = 0; i < ds_len(counts); i++) {
      const char *k =
          som_json_as_str(som_json_array_at(som_json_array_at(counts, i), 0));
      if (k != NULL && strncmp(k, "shared", 6) == 0)
        return 0;
    }
    return 1;
  }
  if (strcmp(token, "noBlueprint") == 0 || strcmp(token, "unknownRoot") == 0) {
    const char *r = som_json_as_str(som_json_get(first, "refused"));
    return r != NULL && strcmp(r, token) == 0;
  }
  return -1;
}

static char *ds_backfill_run(SpecDocumentSet *s,
                             const SpecBackfillOptions *options) {
  SpecBackfillResult r;
  SpecBackfillError err;
  spec_backfill_error_init(&err);
  char *out;
  if (spec_backfill(s, options, &r, &err)) {
    out = spec_backfill_result_to_json(&r);
  } else {
    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, "{\"refused\":");
    lk_take_raw(&b, spec_backfill_error_to_json(&err));
    som_buf_putc(&b, '}');
    out = som_buf_take(&b);
  }
  spec_backfill_result_free(&r);
  spec_backfill_error_free(&err);
  return out;
}

static char *ds_backfill_case(const SpecModel *model, const SomJson *cc) {
  SpecDocumentSet s;
  char *why = NULL;
  if (!ds_must_set(model, cc, &s, &why))
    return ds_threw(why);
  SomStrList pairs;
  int scoped = ds_case_pairs(cc, &pairs);
  SpecBackfillOptions options;
  memset(&options, 0, sizeof(options));
  options.pairs = scoped ? &pairs : NULL;
  options.path = som_json_str_or(cc, "path");
  options.dry_run = som_json_bool_or(cc, "dryRun");
  options.author = som_json_str_or(cc, "author");
  options.date = som_json_str_or(cc, "date");
  char *first = ds_backfill_run(&s, &options);
  char *second = ds_backfill_run(&s, &options);
  SpecSyncReport after;
  spec_sync_report(&s, NULL, &after);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"first\":");
  lk_take_raw(&b, first);
  som_buf_puts(&b, ",\"second\":");
  lk_take_raw(&b, second);
  som_buf_puts(&b, ",\"reportAfter\":{\"countsByCode\":");
  lk_take_raw(&b, spec_sync_report_counts_by_code_json(&after));
  som_buf_puts(&b, ",\"clean\":");
  som_buf_puts(&b, spec_sync_report_clean(&after) ? "true" : "false");
  som_buf_puts(&b, "},\"given\":[");
  SomStrList names;
  spec_document_set_names(&s, &names);
  for (size_t i = 0; i < names.len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '[');
    ds_put_str(&b, names.items[i]);
    som_buf_putc(&b, ',');
    const SpecDocument *d = spec_document_set_get(&s, names.items[i]);
    if (d != NULL) {
      lk_take_raw(&b, spec_document_stores_json(d));
    } else {
      som_buf_puts(&b, "null");
    }
    som_buf_putc(&b, ']');
  }
  som_buf_puts(&b, "]}");
  som_strlist_free(&names);
  spec_sync_report_free(&after);
  if (scoped)
    som_strlist_free(&pairs);
  spec_document_set_free(&s);
  return som_buf_take(&b);
}

/* The Blueprint of a backfill case's `expect.given` (the document whose name
 * holds `.sbp.`), or NULL. */
static const SomJson *ds_given_blueprint(const SomJson *e) {
  const SomJson *given = som_json_get(e, "given");
  for (size_t i = 0; i < som_json_array_len(given); i++) {
    const SomJson *g = som_json_array_at(given, i);
    const char *name = som_json_as_str(som_json_array_at(g, 0));
    if (name != NULL && strstr(name, ".sbp.") != NULL)
      return som_json_array_at(g, 1);
  }
  return NULL;
}

/* The Blueprint after the case (the Dart test's `_blueprintPositional`): every
 * list numbered `<list>-1 ... <list>-n` with its counter at n, and its YAML
 * reading back as itself. */
static int ds_blueprint_positional(const SomJson *e) {
  const SomJson *bp = ds_given_blueprint(e);
  if (bp == NULL)
    return 0;
  const SomJson *lists = som_json_get(bp, "lists");
  if (lists != NULL && lists->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < lists->as.object.len; i++) {
      const char *list = lists->as.object.members[i].key;
      const SomJson *spec = lists->as.object.members[i].value;
      const SomJson *items = som_json_get(spec, "items");
      long long seq = -1;
      if (!som_json_as_i64(som_json_get(spec, "seq"), &seq) ||
          seq != (long long)som_json_array_len(items)) {
        return 0;
      }
      for (size_t k = 0; k < som_json_array_len(items); k++) {
        const char *item = som_json_as_str(som_json_array_at(items, k));
        char want[1024];
        snprintf(want, sizeof(want), "%s-%zu", list, k + 1);
        if (item == NULL || strcmp(item, want) != 0)
          return 0;
      }
    }
  }
  const SomMetaTree *tree = ds_sbp_tree();
  if (tree == NULL)
    return 0;
  DocumentJson state;
  document_json_from_json(bp, &state);
  SpecDocument doc;
  doc_from_state(&doc, &state);
  document_json_free(&state);
  int same = 0;
  char *err = NULL;
  char *yaml = encode_yaml(&doc, tree, "1.0", &err);
  if (yaml != NULL) {
    SpecYamlContents again;
    if (decode_yaml(yaml, tree, &again, &err)) {
      DocumentJson a, b;
      spec_document_to_json(&again.document, &a);
      spec_document_to_json(&doc, &b);
      char *x = document_json_to_canonical_json(&a);
      char *y = document_json_to_canonical_json(&b);
      same = strcmp(x, y) == 0;
      free(x);
      free(y);
      document_json_free(&a);
      document_json_free(&b);
      spec_yaml_contents_free(&again);
    }
    free(yaml);
  }
  free(err);
  spec_document_free(&doc);
  return same;
}

/* The stored ids of `list` in the Blueprint's JSON form, in item order (a
 * missing id as "null"). */
static void ds_list_ids(const SomJson *bp, const char *list, SomStrList *out) {
  som_strlist_init(out);
  const SomJson *spec = som_json_get(som_json_get(bp, "lists"), list);
  if (spec == NULL)
    return;
  const SomJson *ids = som_json_get(spec, "ids");
  const SomJson *items = som_json_get(spec, "items");
  for (size_t k = 0; k < som_json_array_len(items); k++) {
    const char *item = som_json_as_str(som_json_array_at(items, k));
    const char *id =
        item != NULL ? som_json_as_str(som_json_get(ids, item)) : NULL;
    som_strlist_push_copy(out, id != NULL ? id : "null");
  }
}

/* The fixture Blueprint's copy holds its holder's ids, in its order (the
 * Dart test's `_copyInHolderOrder`). */
static int ds_copy_in_holder_order(const SomJson *e) {
  const SomJson *bp = NULL;
  const SomJson *given = som_json_get(e, "given");
  for (size_t i = 0; i < som_json_array_len(given) && bp == NULL; i++) {
    const SomJson *g = som_json_array_at(given, i);
    const char *name = som_json_as_str(som_json_array_at(g, 0));
    if (name != NULL && strcmp(name, "blueprint") == 0)
      bp = som_json_array_at(g, 1);
  }
  if (bp == NULL)
    return 0;
  SomStrList holder, copy;
  ds_list_ids(bp, "BLU/acceptance/criteria/CRIT-ITEM-LST", &holder);
  ds_list_ids(bp, "BLU/criteriaSummary/criteria/CRIT-ITEM-LST", &copy);
  int same = holder.len > 0 && holder.len == copy.len;
  for (size_t k = 0; same && k < holder.len; k++) {
    same = strcmp(holder.items[k], copy.items[k]) == 0;
  }
  som_strlist_free(&holder);
  som_strlist_free(&copy);
  return same;
}

#define DS_UAM_PLAN "SBP/deliveryTransitionAndRollout/systemStagePlan"
#define DS_UAM_FEATURES                                                        \
  DS_UAM_PLAN "/featurePrioritization/featurePriorityRegister/FPE-ITEM-LST"
#define DS_UAM_MATRIX                                                          \
  DS_UAM_PLAN "/featurePrioritization/featureStageMatrix/FSM-ITEM-LST"
#define DS_UAM_SUMMARY                                                         \
  "SBP/qualityAndAcceptanceModel/systemQualityGoals/acceptanceCriteria/"       \
  "ACSUM-ITEM-LST"

/* A form field of a Blueprint's JSON form at `<item>/<sub>`, "" when unset. */
static const char *ds_item_form(const SomJson *bp, const char *item,
                                const char *sub, const char *field) {
  char path[1024];
  snprintf(path, sizeof(path), "%s/%s", item, sub);
  const char *v = som_json_as_str(
      som_json_get(som_json_get(som_json_get(bp, "forms"), path), field));
  return v != NULL ? v : "";
}

/* Every feature–stage matrix entry carries the target stage of the feature it
 * names (the Dart test's `_stagesDerived`). */
static int ds_stages_derived(const SomJson *e) {
  const SomJson *bp = ds_given_blueprint(e);
  if (bp == NULL)
    return 0;
  const SomJson *lists = som_json_get(bp, "lists");
  const SomJson *features = som_json_get(lists, DS_UAM_FEATURES);
  const SomJson *fitems = som_json_get(features, "items");
  const SomJson *fids = som_json_get(features, "ids");
  const SomJson *rows =
      som_json_get(som_json_get(lists, DS_UAM_MATRIX), "items");
  if (som_json_array_len(rows) == 0)
    return 0;
  for (size_t r = 0; r < som_json_array_len(rows); r++) {
    const char *row = som_json_as_str(som_json_array_at(rows, r));
    if (row == NULL)
      return 0;
    const char *stage = ds_item_form(bp, row, "content", "stage");
    const char *feature = ds_item_form(bp, row, "content", "featureId");
    const char *want = NULL;
    for (size_t f = 0; f < som_json_array_len(fitems) && want == NULL; f++) {
      const char *item = som_json_as_str(som_json_array_at(fitems, f));
      const char *id =
          item != NULL ? som_json_as_str(som_json_get(fids, item)) : NULL;
      if (id != NULL && strcmp(id, feature) == 0)
        want = ds_item_form(bp, item, "FESTAS", "targetStage");
    }
    if (stage[0] == '\0' || want == NULL || strcmp(stage, want) != 0)
      return 0;
  }
  return 1;
}

/* The acceptance-criteria summary keeps the texts it was given (the Dart
 * test's `_summaryKept`): the first three words of each criterion, in the
 * reversed order of `_uamCriteria`. */
static int ds_summary_kept(const SomJson *e) {
  static const char *const want[3] = {"No administrator locks",
                                      "An auditor answers", "A tenant is"};
  const SomJson *bp = ds_given_blueprint(e);
  if (bp == NULL)
    return 0;
  const SomJson *items = som_json_get(
      som_json_get(som_json_get(bp, "lists"), DS_UAM_SUMMARY), "items");
  if (som_json_array_len(items) != 3)
    return 0;
  for (size_t k = 0; k < 3; k++) {
    const char *item = som_json_as_str(som_json_array_at(items, k));
    if (item == NULL)
      return 0;
    char path[1024];
    snprintf(path, sizeof(path), "%s/content", item);
    const char *v = som_json_as_str(
        som_json_get(som_json_get(som_json_get(bp, "forms"), path), "summary"));
    if (v == NULL || strcmp(v, want[k]) != 0)
      return 0;
  }
  return 1;
}

/* The document of a backfill case's `expect.given` whose name holds `part`,
 * or NULL. */
static const SomJson *ds_given_named(const SomJson *e, const char *part) {
  const SomJson *given = som_json_get(e, "given");
  for (size_t i = 0; i < som_json_array_len(given); i++) {
    const SomJson *g = som_json_array_at(given, i);
    const char *name = som_json_as_str(som_json_array_at(g, 0));
    if (name != NULL && strstr(name, part) != NULL)
      return som_json_array_at(g, 1);
  }
  return NULL;
}

/* A form field of a document's stores JSON, "" when unset. */
static const char *ds_store_form(const SomJson *doc, const char *path,
                                 const char *field) {
  const char *v = som_json_as_str(
      som_json_get(som_json_get(som_json_get(doc, "forms"), path), field));
  return v != NULL ? v : "";
}

static int ds_backfill_intent_holds(const char *token, const SomJson *cc) {
  const SomJson *e = som_json_get(cc, "expect");
  const SomJson *first = som_json_get(e, "first");
  const SomJson *second = som_json_get(e, "second");
  if (e == NULL || first == NULL || second == NULL)
    return 0;
  const SomJson *changes = som_json_get(first, "changes");
  const SomJson *left = som_json_get(first, "left");
  if (strcmp(token, "nothing") == 0) {
    return som_json_get(first, "refused") == NULL && ds_len(changes) == 0;
  }
  if (strcmp(token, "value") == 0 || strcmp(token, "elementAdded") == 0 ||
      strcmp(token, "elementRemoved") == 0 || strcmp(token, "revision") == 0 ||
      strcmp(token, "derived") == 0) {
    for (size_t i = 0; i < ds_len(changes); i++) {
      if (strcmp(som_json_str_or(som_json_array_at(changes, i), "kind"),
                 token) == 0) {
        return 1;
      }
    }
    return 0;
  }
  if (strcmp(token, "heldHere") == 0 || strcmp(token, "mayBeAdded") == 0 ||
      strcmp(token, "agent") == 0) {
    for (size_t i = 0; i < ds_len(left); i++) {
      if (strcmp(som_json_str_or(som_json_array_at(left, i), "reason"),
                 token) == 0) {
        return 1;
      }
    }
    return 0;
  }
  if (strcmp(token, "setHasMarks") == 0) {
    const SomJson *r = som_json_get(first, "refused");
    return r != NULL &&
           strcmp(som_json_str_or(r, "code"), "setHasMarks") == 0 &&
           ds_len(som_json_get(r, "places")) > 0;
  }
  if (strcmp(token, "idempotent") == 0)
    return ds_len(som_json_get(second, "changes")) == 0;
  if (strcmp(token, "unchanged") == 0) {
    return ds_json_eq(som_json_get(e, "given"), som_json_get(cc, "documents"));
  }
  if (strcmp(token, "cleanAfter") == 0) {
    int v = 0;
    return som_json_as_bool(
               som_json_get(som_json_get(e, "reportAfter"), "clean"), &v) &&
           v;
  }
  if (strcmp(token, "within") == 0) {
    const SomJson *within = som_json_get(cc, "within");
    if (ds_len(changes) == 0)
      return 0;
    for (size_t i = 0; i < ds_len(changes); i++) {
      const char *p = som_json_str_or(som_json_array_at(changes, i), "path");
      int in = 0;
      for (size_t k = 0; k < som_json_array_len(within) && !in; k++) {
        const char *w = som_json_as_str(som_json_array_at(within, k));
        in = w != NULL && strncmp(p, w, strlen(w)) == 0;
      }
      if (!in)
        return 0;
    }
    return 1;
  }
  if (strcmp(token, "authorKept") == 0) {
    /* The Blueprint's revision entries: the newest names the author of the
     * oldest (the Dart test's `_revisionAuthors`). */
    const SomJson *bp = ds_given_named(e, "blueprint");
    const SomJson *items = som_json_get(
        som_json_get(som_json_get(bp, "lists"), "BLU/RVENT-REVS-LST"), "items");
    size_t len = som_json_array_len(items);
    if (len == 0)
      return 0;
    char *firstp = NULL, *lastp = NULL;
    const char *a = som_json_as_str(som_json_array_at(items, 0));
    const char *z = som_json_as_str(som_json_array_at(items, len - 1));
    if (a == NULL || z == NULL)
      return 0;
    size_t na = strlen(a) + 16, nz = strlen(z) + 16;
    firstp = (char *)malloc(na);
    lastp = (char *)malloc(nz);
    snprintf(firstp, na, "%s/content", a);
    snprintf(lastp, nz, "%s/content", z);
    int same = strcmp(ds_store_form(bp, firstp, "author"),
                      ds_store_form(bp, lastp, "author")) == 0;
    free(firstp);
    free(lastp);
    return same;
  }
  if (strcmp(token, "unbackedKept") == 0) {
    const SomJson *bp = ds_given_named(e, "blueprint");
    return strstr(ds_store_form(bp, "BLU/requirements/REQ-ITEM-LST-1/REQC",
                                "conflictsWith"),
                  "REQ-IMPORT") != NULL;
  }
  if (strcmp(token, "positional") == 0)
    return ds_blueprint_positional(e);
  if (strcmp(token, "copyInHolderOrder") == 0)
    return ds_copy_in_holder_order(e);
  if (strcmp(token, "stagesDerived") == 0)
    return ds_stages_derived(e);
  if (strcmp(token, "summaryKept") == 0)
    return ds_summary_kept(e);
  return -1;
}

static void test_prefill_backfill(Checker *c) {
  char tag[640];
  for (int g = 0; g < 2; g++) {
    const char *label = g == 0 ? "prefill" : "backfill";
    SomJson *table =
        read_json(g == 0 ? "prefill_cases.json" : "backfill_cases.json");
    SpecModel *fixture = ds_table_model(table);
    const SomJson *cases = som_json_get(table, "cases");
    for (size_t i = 0; i < som_json_array_len(cases); i++) {
      const SomJson *cc = som_json_array_at(cases, i);
      const char *name = som_json_str_or(cc, "name");
      SpecModel *inline_model = ds_model_from(som_json_get(cc, "inline"));
      const SpecModel *model =
          g == 1 ? ds_model_of(fixture, inline_model, cc) : fixture;
      snprintf(tag, sizeof(tag), "%s[%s]", label, name);
      ds_check_case(c, tag,
                    g == 0 ? ds_prefill_case(model, cc)
                           : ds_backfill_case(model, cc),
                    som_json_get(cc, "expect"));
      const SomJson *intent = som_json_get(cc, "intent");
      for (size_t k = 0; k < ds_len(intent); k++) {
        const char *token = som_json_as_str(som_json_array_at(intent, k));
        if (token == NULL)
          continue;
        int holds = g == 0 ? ds_prefill_intent_holds(token, cc)
                           : ds_backfill_intent_holds(token, cc);
        snprintf(tag, sizeof(tag), "%s.intent[%s: %s]", label, name, token);
        check(c, tag, holds == 1, ds_intent_detail(holds));
      }
      if (inline_model != NULL)
        spec_model_free(inline_model);
    }
    spec_model_free(fixture);
    som_json_free(table);
  }
}
