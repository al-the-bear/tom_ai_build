/* The clarification-merge tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-DEF-MRG), included by
 * tests/conformance.c after the major-baseline tier (whose helpers it uses):
 * `clarification_cases.json` over the documents of `major_baseline_cases.json`,
 * replayed as the Dart reference (`clarification_case_runner.dart`) replays
 * it — every case against its `expect` (compact JSON, key order included),
 * every finding code and outcome covered, and the log against
 * `golden/clarification/c.log` and byte for byte against `dart.log`.
 * `UPDATE_CLARIFICATION=1` (or `UPDATE_CORPUS=1`) rewrites `c.log`. */

/* The test mapping of a case's `tests` list. */
static void cl_mappings(const SomJson *v, SpecImpactTestMappingList *out) {
  size_t n = som_json_array_len(v);
  out->items = calloc(n + 1, sizeof(SpecImpactTestMapping));
  out->len = n;
  for (size_t i = 0; i < n; i++) {
    const SomJson *t = som_json_array_at(v, i);
    out->items[i].test = som_strdup(som_json_str_or(t, "test"));
    cj_str_list(som_json_get(t, "sections"), &out->items[i].sections);
  }
}

static int cl_is_map(const SomJson *v) {
  return v != NULL && v->type == SOM_JSON_OBJECT;
}

static char *clarification_case(RelCtx *ctx, const SomJson *kase,
                                const SomJson *files) {
  const SomJson *backlinks = som_json_get(kase, "backlinks");
  SpecImpactTestMappingList tests;
  if (cl_is_map(backlinks))
    spec_test_mappings_of_backlinks(backlinks, &tests);
  else
    cl_mappings(som_json_get(kase, "tests"), &tests);
  SomJson *out = som_json_new_object();
  if (cl_is_map(backlinks)) {
    SomJson *a = som_json_new_array();
    for (size_t i = 0; i < tests.len; i++) {
      SomJson *o = som_json_new_object();
      som_json_object_put(o, "test", som_json_new_str(tests.items[i].test));
      SomJson *s = som_json_new_array();
      for (size_t k = 0; k < tests.items[i].sections.len; k++)
        som_json_array_push(s,
                            som_json_new_str(tests.items[i].sections.items[k]));
      som_json_object_put(o, "sections", s);
      som_json_array_push(a, o);
    }
    som_json_object_put(out, "tests", a);
  }
  const char *kind = som_json_str_or(kase, "kind");
  RelDocs docs;
  mb_documents(ctx, files, som_json_get(kase, "edits"), &docs);
  SpecNamedDocument *named = mb_named(&docs);
  if (strcmp(kind, "worklist") == 0) {
    som_json_object_put(
        out, "worklist",
        spec_clarification_worklist(named, docs.names.len, &tests,
                                    cj_str_at(kase, "changeItem")));
  } else if (strcmp(kind, "check") == 0) {
    const SomJson *wb = som_json_get(kase, "worklistBacklinks");
    SpecImpactTestMappingList wtests;
    if (cl_is_map(wb))
      spec_test_mappings_of_backlinks(wb, &wtests);
    else
      cl_mappings(som_json_get(kase, "worklistTests"), &wtests);
    RelDocs before;
    mb_documents(ctx, files, NULL, &before);
    SpecNamedDocument *bnamed = mb_named(&before);
    SomJson *worklist =
        spec_clarification_worklist(bnamed, before.names.len, &wtests, NULL);
    free(bnamed);
    rel_docs_free(&before);
    spec_impact_test_mapping_list_free(&wtests);
    const SomJson *decisions = som_json_get(kase, "decisions");
    const SomJson *items = som_json_get(worklist, "items");
    for (size_t d = 0; d < som_json_array_len(decisions); d++) {
      const SomJson *dec = som_json_array_at(decisions, d);
      for (size_t i = 0; i < som_json_array_len(items); i++) {
        const SomJson *cs =
            som_json_get(som_json_array_at(items, i), "clarifications");
        for (size_t k = 0; k < som_json_array_len(cs); k++) {
          SomJson *x = (SomJson *)som_json_array_at(cs, k);
          if (strcmp(som_json_str_or(x, "sectionId"),
                     som_json_str_or(dec, "sectionId")) != 0)
            continue;
          const SomJson *dv = som_json_get(dec, "decision");
          const SomJson *rv = som_json_get(dec, "reason");
          som_json_object_put(x, "decision",
                              dv ? som_json_clone(dv) : som_json_new_null());
          som_json_object_put(x, "reason",
                              rv ? som_json_clone(rv) : som_json_new_null());
        }
      }
    }
    som_json_object_put(
        out, "check",
        spec_check_clarifications(named, docs.names.len, worklist, &tests));
    som_json_free(worklist);
  } else {
    fprintf(stderr, "unknown kind %s\n", kind);
    exit(3);
  }
  free(named);
  rel_docs_free(&docs);
  spec_impact_test_mapping_list_free(&tests);
  char *text = cj_text(out);
  som_json_free(out);
  return text;
}

/* `-` for an empty list, else its items joined by `,`, escaped; appended. */
static void cl_joined(SomBuf *b, const SomJson *v) {
  size_t n = som_json_array_len(v);
  if (n == 0) {
    som_buf_putc(b, '-');
    return;
  }
  SomBuf t;
  som_buf_init(&t);
  for (size_t i = 0; i < n; i++) {
    if (i > 0)
      som_buf_putc(&t, ',');
    cj_dart_into(&t, som_json_array_at(v, i));
  }
  char *s = som_buf_take(&t);
  cj_esc_into(b, s);
  free(s);
}

/* `-` for no or an empty map, else `k=v; ...`, escaped; appended. */
static void cl_fields(SomBuf *b, const SomJson *v) {
  if (!cl_is_map(v) || v->as.object.len == 0) {
    som_buf_putc(b, '-');
    return;
  }
  SomBuf t;
  som_buf_init(&t);
  for (size_t i = 0; i < v->as.object.len; i++) {
    if (i > 0)
      som_buf_puts(&t, "; ");
    som_buf_puts(&t, v->as.object.members[i].key);
    som_buf_putc(&t, '=');
    cj_dart_into(&t, v->as.object.members[i].value);
  }
  char *s = som_buf_take(&t);
  cj_esc_into(b, s);
  free(s);
}

static void clarification_log_case(SomBuf *b, size_t i, const SomJson *kase,
                                   const SomJson *e) {
  som_buf_puts(b, "CASE\t");
  som_buf_puti(b, (long long)i);
  mb_tab(b);
  som_buf_puts(b, som_json_str_or(kase, "kind"));
  mb_tab(b);
  cj_esc_into(b, som_json_str_or(kase, "name"));
  som_buf_putc(b, '\n');
  const SomJson *tests = som_json_get(e, "tests");
  for (size_t k = 0; k < som_json_array_len(tests); k++) {
    const SomJson *t = som_json_array_at(tests, k);
    som_buf_puts(b, "TEST\t");
    mb_esc(b, som_json_get(t, "test"));
    mb_tab(b);
    cl_joined(b, som_json_get(t, "sections"));
    som_buf_putc(b, '\n');
  }
  const SomJson *wl = som_json_get(e, "worklist");
  if (cl_is_map(wl)) {
    const SomJson *items = som_json_get(wl, "items");
    size_t count = 0;
    for (size_t k = 0; k < som_json_array_len(items); k++)
      count += som_json_array_len(
          som_json_get(som_json_array_at(items, k), "clarifications"));
    som_buf_puts(b, "WORKLIST\t");
    mb_opt(b, som_json_get(wl, "changeItem"));
    mb_tab(b);
    som_buf_puti(b, (long long)som_json_array_len(items));
    mb_tab(b);
    som_buf_puti(b, (long long)count);
    som_buf_putc(b, '\n');
    for (size_t k = 0; k < som_json_array_len(items); k++) {
      const SomJson *it = som_json_array_at(items, k);
      som_buf_puts(b, "ITEM\t");
      cj_dart_into(b, som_json_get(it, "document"));
      mb_tab(b);
      cj_dart_into(b, som_json_get(it, "sectionId"));
      mb_tab(b);
      cj_dart_into(b, som_json_get(it, "path"));
      mb_tab(b);
      mb_opt(b, som_json_get(it, "headline"));
      mb_tab(b);
      cl_fields(b, som_json_get(it, "mainText"));
      som_buf_putc(b, '\n');
      const SomJson *cs = som_json_get(it, "clarifications");
      for (size_t x = 0; x < som_json_array_len(cs); x++) {
        const SomJson *cl = som_json_array_at(cs, x);
        som_buf_puts(b, "CLARIFICATION\t");
        cj_dart_into(b, som_json_get(cl, "sectionId"));
        mb_tab(b);
        cj_dart_into(b, som_json_get(cl, "kind"));
        mb_tab(b);
        mb_esc(b, som_json_get(cl, "origin"));
        mb_tab(b);
        cl_joined(b, som_json_get(cl, "tests"));
        mb_tab(b);
        cl_fields(b, som_json_get(cl, "fields"));
        som_buf_putc(b, '\n');
      }
      const SomJson *ov = som_json_get(it, "overlaps");
      for (size_t x = 0; x < som_json_array_len(ov); x++) {
        som_buf_puts(b, "OVERLAP\t");
        cl_joined(b, som_json_array_at(ov, x));
        som_buf_putc(b, '\n');
      }
    }
  }
  const SomJson *k = som_json_get(e, "check");
  if (cl_is_map(k)) {
    const SomJson *os = som_json_get(k, "clarifications");
    for (size_t x = 0; x < som_json_array_len(os); x++) {
      const SomJson *o = som_json_array_at(os, x);
      som_buf_puts(b, "OUTCOME\t");
      cj_dart_into(b, som_json_get(o, "document"));
      mb_tab(b);
      cj_dart_into(b, som_json_get(o, "sectionId"));
      mb_tab(b);
      cj_dart_into(b, som_json_get(o, "outcome"));
      som_buf_putc(b, '\n');
    }
    const SomJson *fs = som_json_get(k, "findings");
    for (size_t x = 0; x < som_json_array_len(fs); x++) {
      const SomJson *f = som_json_array_at(fs, x);
      som_buf_puts(b, "FINDING\t");
      cj_dart_into(b, som_json_get(f, "code"));
      mb_tab(b);
      cj_dart_into(b, som_json_get(f, "document"));
      mb_tab(b);
      cj_dart_into(b, som_json_get(f, "sectionId"));
      mb_tab(b);
      mb_opt(b, som_json_get(f, "test"));
      mb_tab(b);
      mb_esc(b, som_json_get(f, "message"));
      som_buf_putc(b, '\n');
    }
  }
}

static void test_clarification(Checker *c) {
  SomJson *data = read_json("clarification_cases.json");
  RelCtx ctx;
  memset(&ctx, 0, sizeof ctx);
  ctx.model = cj_load_model(som_json_str_or(data, "model"));
  som_strlist_init(&ctx.tree_types);
  const SomJson *files = som_json_get(data, "documents");
  const SomJson *cases = som_json_get(data, "cases");
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "# TomSpecs SOM clarification merge — "
                   "corpus/clarification_cases.json.\n"
                   "# Dart and TypeScript must emit byte-identical output.\n"
                   "FORMAT\t1\n");
  SomStrList codes, outcomes;
  som_strlist_init(&codes);
  som_strlist_init(&outcomes);
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char name[512];
    snprintf(name, sizeof name, "clarification.%s",
             som_json_str_or(kase, "name"));
    SomJson *e =
        cj_expect(c, name, kase, clarification_case(&ctx, kase, files), 1);
    clarification_log_case(&b, i, kase, e);
    som_json_free(e);
    const SomJson *k = som_json_get(som_json_get(kase, "expect"), "check");
    const SomJson *os = som_json_get(k, "clarifications");
    for (size_t x = 0; x < som_json_array_len(os); x++) {
      const char *s = som_json_str_or(som_json_array_at(os, x), "outcome");
      if (!som_strlist_contains(&outcomes, s))
        som_strlist_push_copy(&outcomes, s);
    }
    const SomJson *fs = som_json_get(k, "findings");
    for (size_t x = 0; x < som_json_array_len(fs); x++) {
      const char *s = som_json_str_or(som_json_array_at(fs, x), "code");
      if (!som_strlist_contains(&codes, s))
        som_strlist_push_copy(&codes, s);
    }
  }
  check(c, "clarification.every finding code has a case",
        codes.len == SPEC_CLARIFICATION_FINDING_CODE_COUNT, NULL);
  check(c, "clarification.every outcome has a case",
        outcomes.len == SPEC_CLARIFICATION_OUTCOME_COUNT, NULL);
  som_strlist_free(&codes);
  som_strlist_free(&outcomes);
  char *log = som_buf_take(&b);
  cj_check_log(c, "clarification", "clarification", log,
               mb_update_switch("UPDATE_CLARIFICATION"));
  free(log);
  rel_ctx_free(&ctx);
  som_json_free(data);
}
