/* The YAML reader tier of the conformance corpus (tom_specs yamlstrict1),
 * included by tests/conformance.c: `yaml_reader_cases.json`, replayed as the
 * Dart reference (`conformance_test.dart`, group `yaml_reader_cases.json`)
 * replays it. A `parse` case runs the YAML reader (`yaml_parse_checked`) on
 * `text`, a `decode` case the document decoder (`decode_yaml`) with the tree
 * of the corpus model for `rootType`. `expect.refused: true`: the call fails —
 * the reader's YamlSyntaxError, or the decoder's format error — and yields no
 * value; `expect.value`: the value read, compared as JSON with every scalar a
 * string. The line a refusal names is pinned by tests/yaml_reader_test.c. One
 * check per case. */

/* `v` as JSON text, object keys byte-sorted and every scalar a string, so it
 * compares with `json_canon` of the expected value. */
static void yr_json_into(SomBuf *b, const YamlValue *v) {
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  switch (v->type) {
  case YAML_MAP: {
    size_t n = v->as.map.len;
    const char **keys =
        (const char **)malloc((n ? n : 1) * sizeof(const char *));
    for (size_t i = 0; i < n; i++)
      keys[i] = v->as.map.entries[i].key;
    if (n > 1)
      qsort(keys, n, sizeof(const char *), typed_key_cmp);
    som_buf_putc(b, '{');
    for (size_t i = 0; i < n; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      put_json_str(b, keys[i]);
      som_buf_putc(b, ':');
      yr_json_into(b, yaml_get(v, keys[i]));
    }
    som_buf_putc(b, '}');
    free((void *)keys);
    return;
  }
  case YAML_SEQ:
    som_buf_putc(b, '[');
    for (size_t i = 0; i < v->as.seq.len; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      yr_json_into(b, v->as.seq.items[i]);
    }
    som_buf_putc(b, ']');
    return;
  default: {
    char *s = yaml_scalar_string(v);
    put_json_str(b, s);
    free(s);
    return;
  }
  }
}

static void test_yaml_reader(Checker *c, const SpecModel *model) {
  SomJson *table = read_json("yaml_reader_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  for (size_t i = 0; i < som_json_array_len(cases); i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    const char *kind = som_json_str_or(kase, "kind");
    const char *text = som_json_str_or(kase, "text");
    const SomJson *expect = som_json_get(kase, "expect");
    const SomJson *refused = som_json_get(expect, "refused");
    int want_refused = refused != NULL && refused->type == SOM_JSON_BOOL &&
                       refused->as.boolean;
    char tag[256];
    snprintf(tag, sizeof tag, "yamlReader.%s", name);

    if (strcmp(kind, "parse") == 0) {
      YamlSyntaxError e;
      YamlValue *v = yaml_parse_checked(text, &e);
      if (want_refused) {
        char *got = NULL;
        if (v != NULL) {
          SomBuf b;
          som_buf_init(&b);
          yr_json_into(&b, v);
          got = som_buf_take(&b);
        }
        char detail[512];
        snprintf(detail, sizeof detail, "read %s", got ? got : "(null)");
        check(c, tag, v == NULL && e.message != NULL, detail);
        free(got);
      } else if (v == NULL) {
        check(c, tag, 0, e.message ? e.message : "(refused)");
      } else {
        SomBuf b;
        som_buf_init(&b);
        yr_json_into(&b, v);
        char *got = som_buf_take(&b);
        char *want = json_canon(som_json_get(expect, "value"));
        char detail[1024];
        snprintf(detail, sizeof detail, "got %s want %s", got, want);
        check(c, tag, strcmp(got, want) == 0, detail);
        free(got);
        free(want);
      }
      yaml_value_free(v);
      yaml_syntax_error_free(&e);
    } else if (strcmp(kind, "decode") == 0) {
      char *tree_err = NULL;
      SomMetaTree *tree = som_build_meta_tree(
          model, som_json_str_or(kase, "rootType"), &tree_err);
      if (tree == NULL) {
        check(c, tag, 0, tree_err ? tree_err : "(no tree)");
        free(tree_err);
        continue;
      }
      SpecYamlContents contents;
      char *err = NULL;
      int ok = decode_yaml(text, tree, &contents, &err);
      if (want_refused) {
        check(c, tag, !ok && err != NULL, ok ? "decoded" : "(no message)");
      } else {
        check(c, tag, 0, "a decode case expects a refusal");
      }
      if (ok)
        spec_yaml_contents_free(&contents);
      free(err);
      som_meta_tree_free(tree);
    } else {
      check(c, tag, 0, "unknown kind");
    }
  }
  som_json_free(table);
}
