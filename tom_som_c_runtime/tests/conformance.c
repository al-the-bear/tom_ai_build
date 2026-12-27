/* Shared-corpus conformance suite for the C generic runtime
 * (`tom_som_c_runtime`), a faithful port of the Rust `tests/conformance.rs`.
 *
 * It loads the language-agnostic conformance corpus produced from the Dart
 * reference (`tom_som_conformance/corpus`) and asserts the C port reproduces
 * every golden byte-for-byte and matches every behavioural case:
 *   - model meta-data loads (root + class structure);
 *   - state.json loads and re-serialises identically;
 *   - YAML encode == expected.tomspecs.yaml (byte-for-byte);
 *   - YAML decode -> memory -> encode is byte-stable + preserves the stamp;
 *   - Markdown export == expected.tables.md (byte-for-byte);
 *   - Markdown parse -> memory -> export is clean + byte-stable;
 *   - the Markdown route lands the fixture in the same memory as the YAML
 * route;
 *   - the Markdown apply/one-call import cases (full overwrite of covered
 * roots);
 *   - the YAML `review:` pass (sorted byte-stable round trip, stale paths);
 *   - the SOM §4.2/§21 editability contract (classification + refusal message);
 *   - reflection resolution cases;
 *   - validation cases;
 *   - the imperative operations script;
 *   - the generic editing script (SpecEditor, YRD7);
 *   - the SOM §14 DocSpecs tier (one case per violation rule);
 *   - the portable text-pattern subset (SOM §9);
 *   - the lexical/structural query, its cursor and the node projection;
 *   - the Phase-4 CodeSpecs extract generator (routing verdicts, the YAML and
 *     Markdown goldens, the verbatim-copy guard and the ROUTE-TOTAL errors);
 *   - reading extracts and the Stage-B gate record back, writing the gate
 *     record, and scoping a set of extracts by it;
 *   - the meta-model-validated node-creation gate and its creator;
 *   - assembling one document from ordered fragments (refusing overlaps);
 *   - the review annotations (SOM §11.9): listing, counting and editing
 *     comment blocks, question blocks and inline marks;
 *   - team reviews (SOM §11.9.8): attribution tokens, individual answers,
 *     conflict blocks, `open:`, and their findings;
 *   - merging reviewed copies (SOM §11.9.9), SOM documents and Markdown;
 *   - extracting a review round's answers for a step folder (SOM §11.9.7);
 *   - the impact walk of the change mode (`impact_walk_cases.json`);
 *   - the document set, its report and the global rename, `deriveFields`,
 *     `prefill` and `backfill` (`document_set_cases.json`,
 *     `derive_cases.json`, `prefill_cases.json`, `backfill_cases.json`);
 *   - embedded YAML sections (`embedded_cases.json`): the YAML read, the
 *     checks, the schema lookup, the DocSpecs findings and the `content:`
 *     refusals (the SOM embedded API's cases skipped, named).
 *
 * The corpus directory is argv[1], defaulting to
 * "../tom_som_conformance/corpus" relative to the runner's cwd. Exit 0 == all
 * green; non-zero on the first failed group of checks.
 */
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "tom_som_c_runtime.h"

#define MODEL_VERSION "1.0"

static char g_corpus_dir[4096] = "../tom_som_conformance/corpus";

/* ---- corpus IO ---------------------------------------------------------- */

static char *read_corpus(const char *name) {
  char path[4608];
  snprintf(path, sizeof(path), "%s/%s", g_corpus_dir, name);
  FILE *f = fopen(path, "rb");
  if (f == NULL) {
    fprintf(stderr, "read corpus %s: cannot open\n", path);
    exit(2);
  }
  fseek(f, 0, SEEK_END);
  long n = ftell(f);
  fseek(f, 0, SEEK_SET);
  if (n < 0) {
    fclose(f);
    fprintf(stderr, "read corpus %s: ftell failed\n", path);
    exit(2);
  }
  char *buf = (char *)malloc((size_t)n + 1);
  size_t got = fread(buf, 1, (size_t)n, f);
  fclose(f);
  buf[got] = '\0';
  return buf;
}

static SomJson *read_json(const char *name) {
  char *text = read_corpus(name);
  char *err = NULL;
  SomJson *v = som_json_parse(text, &err);
  if (v == NULL) {
    fprintf(stderr, "parse corpus %s: %s\n", name, err ? err : "(null)");
    free(err);
    free(text);
    exit(2);
  }
  free(text);
  return v;
}

/* ---- Checker ------------------------------------------------------------ */

typedef struct {
  size_t passed;
  char **failed;
  size_t failed_len;
  size_t failed_cap;
} Checker;

static void checker_init(Checker *c) {
  c->passed = 0;
  c->failed = NULL;
  c->failed_len = 0;
  c->failed_cap = 0;
}

static void checker_fail(Checker *c, const char *line) {
  if (c->failed_len == c->failed_cap) {
    c->failed_cap = c->failed_cap ? c->failed_cap * 2 : 16;
    c->failed = (char **)realloc(c->failed, c->failed_cap * sizeof(char *));
  }
  c->failed[c->failed_len++] = som_strdup(line);
}

static void check(Checker *c, const char *name, int cond, const char *detail) {
  if (cond) {
    c->passed++;
    return;
  }
  if (detail == NULL || detail[0] == '\0') {
    checker_fail(c, name);
  } else {
    char buf[4352];
    snprintf(buf, sizeof(buf), "%s: %s", name, detail);
    checker_fail(c, buf);
  }
}

static int checker_finish(Checker *c) {
  size_t total = c->passed + c->failed_len;
  if (c->failed_len > 0) {
    for (size_t i = 0; i < c->failed_len; i++) {
      fprintf(stderr, "  - %s\n", c->failed[i]);
      free(c->failed[i]);
    }
    free(c->failed);
    fprintf(stderr, "FAIL: %zu/%zu checks failed\n", c->failed_len, total);
    return 1;
  }
  free(c->failed);
  printf("OK: %zu checks passed\n", total);
  return 0;
}

/* ---- helpers ------------------------------------------------------------ */

static char *byte_diff(const char *label, const char *actual,
                       const char *expected) {
  if (strcmp(actual, expected) == 0) {
    return som_strdup("");
  }
  /* find first differing line */
  size_t ai = 0, ei = 0;
  size_t line = 1;
  while (1) {
    size_t as = ai, es = ei;
    while (actual[ai] != '\0' && actual[ai] != '\n')
      ai++;
    while (expected[ei] != '\0' && expected[ei] != '\n')
      ei++;
    size_t alen = ai - as, elen = ei - es;
    if (alen != elen || memcmp(actual + as, expected + es, alen) != 0) {
      char *got = som_strdup_n(actual + as, alen);
      char *want = som_strdup_n(expected + es, elen);
      char buf[2048];
      snprintf(buf, sizeof(buf),
               "%s: first diff at line %zu: got \"%s\" want \"%s\"", label,
               line, got, want);
      free(got);
      free(want);
      return som_strdup(buf);
    }
    if (actual[ai] == '\0' && expected[ei] == '\0')
      break;
    if (actual[ai] == '\n')
      ai++;
    if (expected[ei] == '\n')
      ei++;
    line++;
  }
  char buf[256];
  snprintf(buf, sizeof(buf), "%s: differ (len got %zu want %zu)", label,
           strlen(actual), strlen(expected));
  return som_strdup(buf);
}

static SpecModel *load_model(void) {
  char *text = read_corpus("model.meta.json");
  char *err = NULL;
  SpecModel *m = spec_model_from_json_str(text, &err);
  if (m == NULL) {
    fprintf(stderr, "load model: %s\n", err ? err : "(null)");
    exit(2);
  }
  free(text);
  return m;
}

static void doc_from_state(SpecDocument *doc, const DocumentJson *state) {
  spec_document_init(doc);
  spec_document_load_json(doc, state);
}

/* Builds a SomStrList from a JSON array of strings (init by callee). */
static void json_str_list(const SomJson *arr, SomStrList *out) {
  som_strlist_init(out);
  size_t n = som_json_array_len(arr);
  for (size_t i = 0; i < n; i++) {
    const char *s = som_json_as_str(som_json_array_at(arr, i));
    if (s != NULL) {
      som_strlist_push_copy(out, s);
    }
  }
}

static int strlist_eq(const SomStrList *a, const SomStrList *b) {
  if (a->len != b->len) {
    return 0;
  }
  for (size_t i = 0; i < a->len; i++) {
    if (strcmp(a->items[i], b->items[i]) != 0) {
      return 0;
    }
  }
  return 1;
}

/* ---- groups ------------------------------------------------------------- */

static void test_model_meta(Checker *c, const SpecModel *model) {
  const SpecRoot *root = &model->roots[0];
  check(c, "model.root.sectionId", strcmp(root->section_id, "DEMO") == 0,
        root->section_id);
  check(c, "model.root.type", strcmp(root->type, "Demo") == 0, root->type);
  char cnt[32];
  snprintf(cnt, sizeof(cnt), "%zu", model->classes_len);
  check(c, "model.classCount", model->classes_len == 20, cnt);
  const SpecClass *demo = spec_model_class_named(model, "Demo");
  check(c, "model.Demo.found", demo != NULL, "");
  if (demo != NULL) {
    const char *want[] = {"title", "summary", "priority", "count",
                          "ratio", "score",   "details",  "items",
                          "refs",  "cards",   "meta",     "control",
                          "notes", "mixed",   "registry", "deliverables"};
    int ok = demo->fields_len == 16;
    SomBuf names;
    som_buf_init(&names);
    for (size_t i = 0; i < demo->fields_len; i++) {
      if (i > 0)
        som_buf_putc(&names, ',');
      som_buf_puts(&names, demo->fields[i].name);
      if (ok && i < 16 && strcmp(demo->fields[i].name, want[i]) != 0)
        ok = 0;
    }
    char *joined = som_buf_take(&names);
    check(c, "model.Demo.fields", ok, joined);
    free(joined);
  }
}

/* Compares an optional long long against an optional JSON integer under `key`:
 * both absent, or both present and equal. */
static int opt_i64_eq(int has, long long value, const SomJson *v,
                      const char *key) {
  long long want = 0;
  int want_has = som_json_as_i64(som_json_get(v, key), &want);
  return has == want_has && (!has || value == want);
}

/* The generation stamp: the five keys the exporter writes, and the staleness
 * verdict every runtime must reach from the same input. */
static void test_stamp(Checker *c, const SpecModel *model) {
  /* The shared model fixture carries the stamp, minus `containerRoot` (it is a
   * single synthetic document with no container class). */
  check(c, "stamp.meta.generatedAt",
        model->has_generated_at && model->generated_at == 1784534400LL, "");
  check(c, "stamp.meta.metaSchemaVersion",
        model->has_meta_schema_version && model->meta_schema_version == 1, "");
  check(c, "stamp.meta.classCount",
        model->has_class_count &&
            model->class_count == (long long)model->classes_len,
        "");
  check(c, "stamp.meta.rootCount",
        model->has_root_count &&
            model->root_count == (long long)model->roots_len,
        "");
  check(c, "stamp.meta.containerRoot", model->container_root[0] == '\0',
        model->container_root);

  SomJson *table = read_json("stamp_cases.json");
  long long default_days = 0;
  check(c, "stamp.defaultMaxAgeDays",
        som_json_as_i64(som_json_get(table, "defaultMaxAgeDays"),
                        &default_days) &&
            default_days ==
                SPEC_DEFAULT_MAX_SNAPSHOT_AGE_SECONDS / SPEC_SECONDS_PER_DAY,
        "");

  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    SpecModel *loaded = spec_model_from_json(som_json_get(kase, "model"));
    const SomJson *want = som_json_get(kase, "expect");
    char label[160];

    snprintf(label, sizeof(label), "stamp[%s].generatedAt", name);
    check(c, label,
          opt_i64_eq(loaded->has_generated_at, loaded->generated_at, want,
                     "generatedAtEpochSeconds"),
          "");
    snprintf(label, sizeof(label), "stamp[%s].metaSchemaVersion", name);
    check(c, label,
          opt_i64_eq(loaded->has_meta_schema_version,
                     loaded->meta_schema_version, want, "metaSchemaVersion"),
          "");
    snprintf(label, sizeof(label), "stamp[%s].classCount", name);
    check(c, label,
          opt_i64_eq(loaded->has_class_count, loaded->class_count, want,
                     "classCount"),
          "");
    snprintf(label, sizeof(label), "stamp[%s].rootCount", name);
    check(c, label,
          opt_i64_eq(loaded->has_root_count, loaded->root_count, want,
                     "rootCount"),
          "");
    snprintf(label, sizeof(label), "stamp[%s].containerRoot", name);
    check(c, label,
          strcmp(loaded->container_root,
                 som_json_str_or(want, "containerRoot")) == 0,
          loaded->container_root);
    snprintf(label, sizeof(label), "stamp[%s].actualClassCount", name);
    check(
        c, label,
        opt_i64_eq(1, (long long)loaded->classes_len, want, "actualClassCount"),
        "");
    snprintf(label, sizeof(label), "stamp[%s].actualRootCount", name);
    check(c, label,
          opt_i64_eq(1, (long long)loaded->roots_len, want, "actualRootCount"),
          "");

    const SomJson *wc = som_json_get(kase, "check");
    long long max_age_days = 0, now = 0;
    som_json_as_i64(som_json_get(wc, "maxAgeDays"), &max_age_days);
    som_json_as_i64(som_json_get(wc, "nowEpochSeconds"), &now);
    SpecModelStampCheck got = spec_model_check_stamp(
        loaded, max_age_days * SPEC_SECONDS_PER_DAY, now);

    snprintf(label, sizeof(label), "stamp[%s].ageSeconds", name);
    check(c, label, opt_i64_eq(got.has_age, got.age_seconds, wc, "ageSeconds"),
          "");

    const char *keys[] = {"isAged", "classCountDisagrees", "rootCountDisagrees",
                          "countsDisagree", "isStale"};
    int actuals[] = {spec_stamp_check_is_aged(&got),
                     spec_stamp_check_class_count_disagrees(&got),
                     spec_stamp_check_root_count_disagrees(&got),
                     spec_stamp_check_counts_disagree(&got),
                     spec_stamp_check_is_stale(&got)};
    for (size_t k = 0; k < sizeof(keys) / sizeof(keys[0]); k++) {
      snprintf(label, sizeof(label), "stamp[%s].%s", name, keys[k]);
      check(c, label, (actuals[k] != 0) == (som_json_bool_or(wc, keys[k]) != 0),
            "");
    }

    SomStrList got_warnings;
    spec_stamp_check_warnings(&got, &got_warnings);
    SomStrList want_warnings;
    json_str_list(som_json_get(wc, "warnings"), &want_warnings);
    char *joined = som_strlist_join(&got_warnings, " | ");
    snprintf(label, sizeof(label), "stamp[%s].warnings", name);
    check(c, label, strlist_eq(&got_warnings, &want_warnings), joined);
    free(joined);
    som_strlist_free(&got_warnings);
    som_strlist_free(&want_warnings);

    spec_model_free(loaded);
  }
  som_json_free(table);
}

/* Maps a corpus token — spelled as the Dart constant name — to the C port's own
 * spelling. */
static SomEditability editability_token(const char *token) {
  if (strcmp(token, "editable") == 0)
    return SOM_EDITABILITY_EDITABLE;
  if (strcmp(token, "readOnlyCrossMajor") == 0) {
    return SOM_EDITABILITY_READ_ONLY_CROSS_MAJOR;
  }
  if (strcmp(token, "rejectedNewerMinor") == 0) {
    return SOM_EDITABILITY_REJECTED_NEWER_MINOR;
  }
  if (strcmp(token, "invalidVersion") == 0) {
    return SOM_EDITABILITY_INVALID_VERSION;
  }
  fprintf(stderr, "unknown editability token: %s\n", token);
  exit(2);
}

/* The SOM §4.2/§21 version check. The classifier and the check are one rule
 * seen twice — `rejects` is just "the classification is not editable" — so
 * asserting both is what makes a port that classifies right and refuses wrong
 * fail. The message is pinned because `invalidVersion` is one outcome with two
 * causes, and the message is where they separate. The corpus spells "no stamp"
 * and "no refusal" as JSON null; `som_json_str_or` maps both to "" — for the
 * stamp that is exactly the CS4-D2 sentinel this port's signature uses. */
static void test_editability(Checker *c) {
  SomJson *table = read_json("editability_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    const char *generated = som_json_str_or(kase, "generated");
    const char *document_version = som_json_str_or(kase, "documentVersion");
    const char *want_message = som_json_str_or(kase, "message");
    SomEditability want =
        editability_token(som_json_str_or(kase, "editability"));
    char label[160];

    SomEditability got = som_editability_for(generated, document_version);
    snprintf(label, sizeof(label), "editability[%s].classification", name);
    check(c, label, got == want, "");

    char *raised = NULL;
    check_som_model_version(generated, document_version, &raised);
    snprintf(label, sizeof(label), "editability[%s].rejects", name);
    check(c, label, (raised != NULL) == som_json_bool_or(kase, "rejects"),
          raised != NULL ? raised : "");
    snprintf(label, sizeof(label), "editability[%s].message", name);
    check(c, label, strcmp(raised != NULL ? raised : "", want_message) == 0,
          raised != NULL ? raised : "");
    free(raised);
    /* A JSON null ("may not be written") reads as "" here, NULL from the port.
     */
    const char *stamp = som_write_stamp(generated, document_version, 0);
    snprintf(label, sizeof(label), "editability[%s].writeStamp", name);
    check(c, label,
          strcmp(stamp != NULL ? stamp : "",
                 som_json_str_or(kase, "writeStamp")) == 0,
          stamp != NULL ? stamp : "(null)");
    const char *kept = som_write_stamp(generated, document_version, 1);
    snprintf(label, sizeof(label), "editability[%s].keepWriteStamp", name);
    check(c, label,
          strcmp(kept != NULL ? kept : "",
                 som_json_str_or(kase, "keepWriteStamp")) == 0,
          kept != NULL ? kept : "(null)");
  }
  som_json_free(table);
}

static void test_state_round_trip(Checker *c) {
  SomJson *sj = read_json("state.json");
  DocumentJson state;
  document_json_from_json(sj, &state);
  SpecDocument doc;
  doc_from_state(&doc, &state);
  DocumentJson dj;
  spec_document_to_json(&doc, &dj);
  char *got = document_json_to_canonical_json(&dj);
  char *want = document_json_to_canonical_json(&state);
  char detail[2048];
  snprintf(detail, sizeof(detail), "got %s want %s", got, want);
  check(c, "state.toJson", strcmp(got, want) == 0, detail);
  free(got);
  free(want);
  document_json_free(&dj);
  spec_document_free(&doc);
  document_json_free(&state);
  som_json_free(sj);
}

static void test_yaml_encode(Checker *c, const SomMetaTree *tree) {
  SomJson *sj = read_json("state.json");
  DocumentJson state;
  document_json_from_json(sj, &state);
  SpecDocument doc;
  doc_from_state(&doc, &state);
  char *expected = read_corpus("expected.tomspecs.yaml");
  char *err = NULL;
  char *actual = encode_yaml(&doc, tree, MODEL_VERSION, &err);
  if (actual == NULL) {
    check(c, "yaml.encode", 0, err ? err : "(no message)");
    free(err);
  } else {
    char *d = byte_diff("yaml.encode", actual, expected);
    check(c, "yaml.encode", strcmp(actual, expected) == 0, d);
    free(d);
    free(actual);
  }
  free(expected);
  spec_document_free(&doc);
  document_json_free(&state);
  som_json_free(sj);
}

static void test_yaml_decode_round_trip(Checker *c, const SomMetaTree *tree) {
  char *expected = read_corpus("expected.tomspecs.yaml");
  SpecYamlContents contents;
  char *err = NULL;
  if (!decode_yaml(expected, tree, &contents, &err)) {
    check(c, "yaml.decode.stamp", 0, err ? err : "(no message)");
    free(err);
    free(expected);
    return;
  }
  check(c, "yaml.decode.stamp",
        strcmp(contents.model_version, MODEL_VERSION) == 0,
        contents.model_version);

  /* The decoded memory equals the canonical state (the hierarchical decode
   * lands the same sparse stores state.json describes). */
  {
    SomJson *sj = read_json("state.json");
    DocumentJson canonical;
    document_json_from_json(sj, &canonical);
    DocumentJson dj;
    spec_document_to_json(&contents.document, &dj);
    char *got = document_json_to_canonical_json(&dj);
    char *want = document_json_to_canonical_json(&canonical);
    char detail[2048];
    snprintf(detail, sizeof(detail), "got %s want %s", got, want);
    check(c, "yaml.decode.memory", strcmp(got, want) == 0, detail);
    free(got);
    free(want);
    document_json_free(&dj);
    document_json_free(&canonical);
    som_json_free(sj);
  }

  const char *stamp = (contents.model_version[0] == '\0')
                          ? MODEL_VERSION
                          : contents.model_version;
  char *err2 = NULL;
  char *actual = encode_yaml(&contents.document, tree, stamp, &err2);
  if (actual == NULL) {
    check(c, "yaml.decode.reencode", 0, err2 ? err2 : "(no message)");
    free(err2);
  } else {
    char *d = byte_diff("yaml.decode.reencode", actual, expected);
    check(c, "yaml.decode.reencode", strcmp(actual, expected) == 0, d);
    free(d);
    free(actual);
  }
  spec_yaml_contents_free(&contents);
  free(expected);
}

/* The layout this runtime emits: `tables` (the reading view's form, record
 * and section tables of SOM §11.4, §11.5), held to expected.tables.md like
 * Dart and TypeScript. expected.tomspecs.md, the older `Field:`-line layout,
 * stays a parse-only fixture: it lands the same document. */
#define EXPORT_GOLDEN "expected.tables.md"

/* Markdown conformance (md.export / md.parse.* / md.land.*). */
static void test_markdown_export(Checker *c, const SpecModel *model) {
  SomJson *sj = read_json("state.json");
  DocumentJson state;
  document_json_from_json(sj, &state);
  SpecDocument doc;
  doc_from_state(&doc, &state);
  char *expected = read_corpus(EXPORT_GOLDEN);
  char *actual = spec_markdown_export_root(model, &doc, &model->roots[0], NULL);
  char *d = byte_diff("md.export", actual, expected);
  check(c, "md.export", strcmp(actual, expected) == 0, d);
  free(d);
  free(actual);
  free(expected);
  spec_document_free(&doc);
  document_json_free(&state);
  som_json_free(sj);
}

static char *rej_str(const SpecMarkdownResult *r) {
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < r->rejections_len; i++) {
    if (i > 0)
      som_buf_puts(&b, "; ");
    char *d = spec_markdown_rejection_display(&r->rejections[i]);
    som_buf_puts(&b, d);
    free(d);
  }
  return som_buf_take(&b);
}

static void test_markdown_round_trip(Checker *c, const SpecModel *model) {
  char *expected = read_corpus(EXPORT_GOLDEN);
  SpecMarkdownResult result;
  spec_markdown_parse(model, expected, &result);
  char *rs = rej_str(&result);
  check(c, "md.parse.clean", spec_markdown_result_is_clean(&result), rs);
  free(rs);
  SpecDocument applied;
  spec_document_init(&applied);
  spec_document_load_json(&applied, spec_markdown_result_document(&result));
  /* YRD3: the stored item id and stored headline round-trip through md. */
  {
    const char *sid = spec_document_item_section_id(&applied, "DEMO/REF-LST-1");
    check(c, "md.parse.storedId", sid != NULL && strcmp(sid, "REF-SPEC") == 0,
          sid != NULL ? sid : "");
    const char *hl = spec_document_headline(&applied, "DEMO/REF-LST-1");
    check(c, "md.parse.headline",
          hl != NULL && strcmp(hl, "Reference to the Spec") == 0,
          hl != NULL ? hl : "");
  }
  char *actual =
      spec_markdown_export_root(model, &applied, &model->roots[0], NULL);
  char *d = byte_diff("md.parse.reexport", actual, expected);
  check(c, "md.parse.reexport", strcmp(actual, expected) == 0, d);
  free(d);
  free(actual);
  spec_document_free(&applied);
  spec_markdown_result_free(&result);
  free(expected);
}

static void test_markdown_memory_landing(Checker *c, const SpecModel *model) {
  char *expected_md = read_corpus(EXPORT_GOLDEN);
  SomJson *sj = read_json("state.json");
  DocumentJson canonical;
  document_json_from_json(sj, &canonical);
  SpecMarkdownImport imported;
  spec_document_from_markdown(expected_md, model, &imported);
  char *rs = rej_str(&imported.result);
  check(c, "md.land.clean", spec_markdown_result_is_clean(&imported.result),
        rs);
  free(rs);
  DocumentJson dj;
  spec_document_to_json(imported.document, &dj);
  char *got = document_json_to_canonical_json(&dj);
  char *want = document_json_to_canonical_json(&canonical);
  char detail[2048];
  snprintf(detail, sizeof(detail), "got %s want %s", got, want);
  check(c, "md.land.memory", strcmp(got, want) == 0, detail);
  free(got);
  document_json_free(&dj);
  spec_markdown_import_free(&imported);

  /* The frozen `Field:`-layout fixture lands the same document as the
   * emitted golden: the parser reads both layouts. */
  char *tables_md = read_corpus("expected.tomspecs.md");
  SpecMarkdownImport tables;
  spec_document_from_markdown(tables_md, model, &tables);
  char *trs = rej_str(&tables.result);
  check(c, "md.land.fields.clean",
        spec_markdown_result_is_clean(&tables.result), trs);
  free(trs);
  DocumentJson tj;
  spec_document_to_json(tables.document, &tj);
  char *tgot = document_json_to_canonical_json(&tj);
  char *tdiff = byte_diff("md.land.fields.memory", tgot, want);
  check(c, "md.land.fields.memory", strcmp(tgot, want) == 0, tdiff);
  free(tdiff);
  free(tgot);
  document_json_free(&tj);
  spec_markdown_import_free(&tables);
  free(tables_md);

  free(want);
  document_json_free(&canonical);
  som_json_free(sj);
  free(expected_md);
}

/* markdown_apply_cases.json: the one-call import (`fromMarkdown`) and the
 * full-overwrite apply (`apply`) of a parse result onto a base document,
 * run exactly like the Dart reference's `_runMarkdownApplyCase` — refusal,
 * rejection count and the resulting document (canonical JSON) all compared. */
static void put_json_str(SomBuf *b, const char *s);
static char *json_canonical(const SomJson *v);

static void test_markdown_apply(Checker *c, const SpecModel *model) {
  SomJson *table = read_json("markdown_apply_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  /* The table's DocSpecs schema: the `readingView` cases validate the applied
   * document and compare its `rejectedBlock` findings (DocSpecs RN-11). */
  DocSpecsSchema *schema = NULL;
  {
    char *serr = NULL;
    const char *yaml = som_json_str_or(table, "schema");
    if (yaml[0] != '\0' &&
        !docspecs_schema_from_yaml_text(yaml, &schema, &serr)) {
      fprintf(stderr, "markdown_apply_cases schema: %s\n", serr ? serr : "?");
      exit(2);
    }
    free(serr);
  }
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    int reading_view = som_json_bool_or(kase, "readingView");
    char *blocks_got = NULL;
    const char *op = som_json_str_or(kase, "op");
    const char *markdown = som_json_str_or(kase, "markdown");
    int refused = 0;
    size_t rejection_count = 0;
    DocumentJson dj;
    if (strcmp(op, "fromMarkdown") == 0) {
      SpecMarkdownImport imported;
      spec_document_from_markdown(markdown, model, &imported);
      rejection_count = imported.result.rejections_len;
      spec_document_to_json(imported.document, &dj);
      spec_markdown_import_free(&imported);
    } else {
      DocumentJson base;
      document_json_from_json(som_json_get(kase, "base"), &base);
      SpecDocument document;
      doc_from_state(&document, &base);
      document_json_free(&base);
      SpecMarkdownResult parsed;
      spec_markdown_parse(model, markdown, &parsed);
      const SomJson *allow = som_json_get(kase, "allowRejections");
      int allow_rejections =
          allow != NULL && allow->type == SOM_JSON_BOOL && allow->as.boolean;
      char *err = NULL;
      refused = spec_document_apply_markdown_result(
                    &document, &parsed, allow_rejections, &err) != 0;
      free(err);
      rejection_count = parsed.rejections_len;
      spec_document_to_json(&document, &dj);
      if (reading_view && schema != NULL) {
        /* The validator reports every kept block as `rejectedBlock`, with the
         * document path it stands in. */
        DocSpecsViolationList vl;
        docspecs_violation_list_init(&vl);
        char *verr = NULL;
        validate_spec_document(model, &document, schema, "Demo", &vl, &verr);
        free(verr);
        SomBuf bb;
        som_buf_init(&bb);
        som_buf_putc(&bb, '[');
        int first = 1;
        for (size_t k = 0; k < vl.len; k++) {
          if (strcmp(vl.items[k].rule, DOCSPECS_RULE_REJECTED_BLOCK) != 0)
            continue;
          if (!first)
            som_buf_putc(&bb, ',');
          first = 0;
          som_buf_puts(&bb, "{\"line\":");
          som_buf_puti(&bb, vl.items[k].line);
          som_buf_puts(&bb, ",\"path\":");
          put_json_str(&bb, vl.items[k].path);
          som_buf_putc(&bb, '}');
        }
        som_buf_putc(&bb, ']');
        blocks_got = som_buf_take(&bb);
        docspecs_violation_list_free(&vl);
      }
      spec_markdown_result_free(&parsed);
      spec_document_free(&document);
    }

    const SomJson *expect = som_json_get(kase, "expect");
    const SomJson *want_refused = som_json_get(expect, "refused");
    int want_ref = want_refused != NULL &&
                   want_refused->type == SOM_JSON_BOOL &&
                   want_refused->as.boolean;
    long long want_count = -1;
    som_json_as_i64(som_json_get(expect, "rejectionCount"), &want_count);
    char label[256];
    char detail[2048];
    snprintf(label, sizeof(label), "mdApply[%s].refused", name);
    snprintf(detail, sizeof(detail), "got %d want %d", refused, want_ref);
    check(c, label, refused == want_ref, detail);
    snprintf(label, sizeof(label), "mdApply[%s].rejectionCount", name);
    snprintf(detail, sizeof(detail), "got %zu want %lld", rejection_count,
             want_count);
    check(c, label, (long long)rejection_count == want_count, detail);

    DocumentJson wanted;
    document_json_from_json(som_json_get(expect, "document"), &wanted);
    char *got_json = document_json_to_canonical_json(&dj);
    char *want_json = document_json_to_canonical_json(&wanted);
    snprintf(detail, sizeof(detail), "got %s want %s", got_json, want_json);
    snprintf(label, sizeof(label), "mdApply[%s].document", name);
    check(c, label, strcmp(got_json, want_json) == 0, detail);
    free(got_json);
    free(want_json);
    document_json_free(&wanted);
    document_json_free(&dj);
    const SomJson *want_blocks = som_json_get(expect, "rejectedBlocks");
    if (want_blocks != NULL) {
      char *perr = NULL;
      SomJson *gj =
          som_json_parse(blocks_got != NULL ? blocks_got : "null", &perr);
      char *g = json_canonical(gj);
      char *w = json_canonical(want_blocks);
      char bd[4096];
      snprintf(bd, sizeof(bd), "got %s want %s", g, w);
      snprintf(label, sizeof(label), "mdApply[%s].rejectedBlocks", name);
      check(c, label, strcmp(g, w) == 0, bd);
      free(g);
      free(w);
      free(perr);
      som_json_free(gj);
    }
    free(blocks_got);
  }
  docspecs_schema_free(schema);
  som_json_free(table);
}

/* yaml_review_cases.json, run like the Dart reference's `_runYamlReviewCase`:
 * `roundTrip` re-encodes the decoded document with its decoded stamp and
 * review pass (must equal `expect` byte for byte); `stale` removes the named
 * list items, then asks which review entries no longer resolve (must equal
 * the sorted `expect` list). */
static int typed_key_cmp(const void *a, const void *b) {
  return strcmp(*(const char *const *)a, *(const char *const *)b);
}

static void put_json_str(SomBuf *b, const char *s) {
  char *q = som_json_encode_str(s);
  som_buf_puts(b, q);
  free(q);
}

/* The typed reading of a review value in the corpus's tagged form
 * (yaml_review_cases.json, op typedReview), as canonical JSON text (object
 * keys sorted): a map as [key, value] pairs sorted by key, a list in order, an
 * int as its decimal text, a float as the review writer prints it
 * (spec_yaml_review_scalar), a string as itself. */
static void typed_review(SomBuf *b, const YamlValue *v) {
  if (v == NULL || v->type == YAML_NULL) {
    som_buf_puts(b, "{\"type\":\"null\"}");
    return;
  }
  switch (v->type) {
  case YAML_BOOL:
    som_buf_puts(b, v->as.boolean ? "{\"type\":\"bool\",\"value\":true}"
                                  : "{\"type\":\"bool\",\"value\":false}");
    return;
  case YAML_INT:
    som_buf_puts(b, "{\"type\":\"int\",\"value\":\"");
    som_buf_puti(b, v->as.integer);
    som_buf_puts(b, "\"}");
    return;
  case YAML_FLOAT: {
    char *t = spec_yaml_review_scalar(v);
    som_buf_puts(b, "{\"type\":\"float\",\"value\":");
    put_json_str(b, t);
    som_buf_putc(b, '}');
    free(t);
    return;
  }
  case YAML_STR:
    som_buf_puts(b, "{\"type\":\"string\",\"value\":");
    put_json_str(b, v->as.str);
    som_buf_putc(b, '}');
    return;
  case YAML_SEQ:
    som_buf_puts(b, "{\"type\":\"list\",\"value\":[");
    for (size_t i = 0; i < v->as.seq.len; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      typed_review(b, v->as.seq.items[i]);
    }
    som_buf_puts(b, "]}");
    return;
  case YAML_MAP: {
    size_t n = v->as.map.len;
    const char **keys = n > 0 ? (const char **)malloc(n * sizeof(*keys)) : NULL;
    for (size_t i = 0; i < n; i++)
      keys[i] = v->as.map.entries[i].key;
    if (n > 1)
      qsort(keys, n, sizeof(*keys), typed_key_cmp);
    som_buf_puts(b, "{\"type\":\"map\",\"value\":[");
    for (size_t i = 0; i < n; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      som_buf_putc(b, '[');
      put_json_str(b, keys[i]);
      som_buf_putc(b, ',');
      typed_review(b, yaml_get(v, keys[i]));
      som_buf_putc(b, ']');
    }
    som_buf_puts(b, "]}");
    free((void *)keys);
    return;
  }
  default:
    som_buf_puts(b, "{\"type\":\"null\"}");
    return;
  }
}

/* `v` as JSON text with every object's keys sorted, numbers as integers when
 * integral — the form typed_review writes, so the two compare as strings. */
static void canonical_json(SomBuf *b, const SomJson *v) {
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  switch (v->type) {
  case SOM_JSON_NULL:
    som_buf_puts(b, "null");
    return;
  case SOM_JSON_BOOL:
    som_buf_puts(b, v->as.boolean ? "true" : "false");
    return;
  case SOM_JSON_INT:
    som_buf_puti(b, v->as.integer);
    return;
  case SOM_JSON_FLOAT: {
    char t[64];
    snprintf(t, sizeof t, "%.17g", v->as.real);
    som_buf_puts(b, t);
    return;
  }
  case SOM_JSON_STR:
    put_json_str(b, v->as.str);
    return;
  case SOM_JSON_ARRAY:
    som_buf_putc(b, '[');
    for (size_t i = 0; i < v->as.array.len; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      canonical_json(b, v->as.array.items[i]);
    }
    som_buf_putc(b, ']');
    return;
  case SOM_JSON_OBJECT: {
    size_t n = v->as.object.len;
    const char **keys = n > 0 ? (const char **)malloc(n * sizeof(*keys)) : NULL;
    for (size_t i = 0; i < n; i++)
      keys[i] = v->as.object.members[i].key;
    if (n > 1)
      qsort(keys, n, sizeof(*keys), typed_key_cmp);
    som_buf_putc(b, '{');
    for (size_t i = 0; i < n; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      put_json_str(b, keys[i]);
      som_buf_putc(b, ':');
      canonical_json(b, som_json_get(v, keys[i]));
    }
    som_buf_putc(b, '}');
    free((void *)keys);
    return;
  }
  }
}

static void test_yaml_review(Checker *c, const SpecModel *model,
                             const SomMetaTree *tree) {
  SomJson *table = read_json("yaml_review_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    const char *op = som_json_str_or(kase, "op");
    const SomJson *expect = som_json_get(kase, "expect");
    char label[256];
    snprintf(label, sizeof(label), "yamlReview[%s]", name);
    SpecYamlContents contents;
    char *err = NULL;
    if (!decode_yaml(som_json_str_or(kase, "yaml"), tree, &contents, &err)) {
      check(c, label, 0, err ? err : "(no message)");
      free(err);
      continue;
    }
    if (strcmp(op, "roundTrip") == 0) {
      const char *want = som_json_as_str(expect);
      char *got = encode_yaml_with_review(&contents.document, tree,
                                          contents.model_version,
                                          contents.review, &err);
      if (got == NULL || want == NULL) {
        check(c, label, 0, err ? err : "(no output / no expect)");
        free(err);
      } else {
        char *d = byte_diff(label, got, want);
        check(c, label, strcmp(got, want) == 0, d);
        free(d);
      }
      free(got);
    } else if (strcmp(op, "stale") == 0) {
      const SomJson *remove = som_json_get(kase, "removeItems");
      for (size_t j = 0; j < som_json_array_len(remove); j++) {
        const char *item = som_json_as_str(som_json_array_at(remove, j));
        if (item != NULL) {
          spec_document_remove_list_item(&contents.document, item);
        }
      }
      SomStrList stale;
      spec_yaml_stale_review_paths(model, &contents.document, contents.review,
                                   &stale);
      int ok = som_json_array_len(expect) == stale.len;
      for (size_t j = 0; ok && j < stale.len; j++) {
        const char *w = som_json_as_str(som_json_array_at(expect, j));
        ok = w != NULL && strcmp(w, stale.items[j]) == 0;
      }
      char *got = som_strlist_join(&stale, ", ");
      char detail[2048];
      snprintf(detail, sizeof(detail), "got [%s]", got);
      check(c, label, ok, detail);
      free(got);
      som_strlist_free(&stale);
    } else if (strcmp(op, "typedReview") == 0) {
      SomBuf gb;
      som_buf_init(&gb);
      typed_review(&gb, contents.review);
      char *got = som_buf_take(&gb);
      SomBuf wb;
      som_buf_init(&wb);
      canonical_json(&wb, expect);
      char *want = som_buf_take(&wb);
      char *d = byte_diff(label, got, want);
      check(c, label, strcmp(got, want) == 0, d);
      free(d);
      free(got);
      free(want);
    } else {
      check(c, label, 0, op);
    }
    spec_yaml_contents_free(&contents);
  }
  som_json_free(table);
}

/* The SOM §11.7 rejection protocol: nothing is silently dropped. Each case
 * asserts both halves together — the full `(line, reason, anchor, message)`
 * report *and* the document that still landed. A port that drops an unplaceable
 * block fails the first; one that reports it and abandons the rest of the parse
 * fails the second. The corpus spells "no anchor" as JSON null;
 * `som_json_str_or` maps that to "", which is exactly this port's no-anchor
 * sentinel. */
/* A string map against a corpus JSON object of strings: the same keys, each
 * with the same value. Writes an owned `{"k":"v",...}` rendering of `got`. */
static int str_map_equals_json(const SomMap *got, const SomJson *want,
                               char **got_out) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  for (size_t k = 0; k < got->len; k++) {
    char *ek = som_json_encode_str(got->entries[k].key);
    char *ev = som_json_encode_str(got->entries[k].val);
    if (k > 0)
      som_buf_putc(&b, ',');
    som_buf_puts(&b, ek);
    som_buf_putc(&b, ':');
    som_buf_puts(&b, ev);
    free(ek);
    free(ev);
  }
  som_buf_putc(&b, '}');
  *got_out = som_buf_take(&b);
  if (want == NULL || want->type != SOM_JSON_OBJECT)
    return 0;
  if (want->as.object.len != got->len)
    return 0;
  for (size_t k = 0; k < want->as.object.len; k++) {
    const SomJsonMember *m = &want->as.object.members[k];
    const char *v = som_map_get(got, m->key);
    const char *w = som_json_as_str(m->value);
    if (v == NULL || w == NULL || strcmp(v, w) != 0)
      return 0;
  }
  return 1;
}

static void test_markdown_import_rejections(Checker *c,
                                            const SpecModel *model) {
  SomJson *table = read_json("markdown_import_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    const SomJson *want_rejections = som_json_get(kase, "rejections");
    size_t want_n = som_json_array_len(want_rejections);
    char label[256];
    SpecMarkdownResult result;
    spec_markdown_parse(model, som_json_str_or(kase, "markdown"), &result);

    char *rs = rej_str(&result);
    snprintf(label, sizeof(label), "md.reject[%s].count", name);
    check(c, label, result.rejections_len == want_n, rs);
    free(rs);
    for (size_t j = 0; j < want_n && j < result.rejections_len; j++) {
      const SomJson *want = som_json_array_at(want_rejections, j);
      const SpecMarkdownRejection *got = &result.rejections[j];
      long long want_line = -1;
      char got_line[32];
      som_json_as_i64(som_json_get(want, "line"), &want_line);
      snprintf(got_line, sizeof(got_line), "%zu", got->line);
      snprintf(label, sizeof(label), "md.reject[%s][%zu].line", name, j);
      check(c, label, (long long)got->line == want_line, got_line);
      snprintf(label, sizeof(label), "md.reject[%s][%zu].reason", name, j);
      check(c, label, strcmp(got->reason, som_json_str_or(want, "reason")) == 0,
            got->reason);
      snprintf(label, sizeof(label), "md.reject[%s][%zu].anchor", name, j);
      check(c, label, strcmp(got->anchor, som_json_str_or(want, "anchor")) == 0,
            got->anchor);
      snprintf(label, sizeof(label), "md.reject[%s][%zu].message", name, j);
      check(c, label,
            strcmp(got->message, som_json_str_or(want, "message")) == 0,
            got->message);
    }

    SpecDocument landed;
    spec_document_init(&landed);
    spec_document_load_json(&landed, spec_markdown_result_document(&result));
    DocumentJson dj;
    spec_document_to_json(&landed, &dj);
    /* Like the TS runner, the landed document is the parse's content, forms,
     * lists and headlines; codeSpecs and units are checked on their own below.
     */
    som_map_clear(&dj.code_specs);
    som_map_clear(&dj.units);
    DocumentJson wanted;
    document_json_from_json(som_json_get(kase, "document"), &wanted);
    char *got_json = document_json_to_canonical_json(&dj);
    char *want_json = document_json_to_canonical_json(&wanted);
    char detail[2048];
    snprintf(detail, sizeof(detail), "got %s want %s", got_json, want_json);
    snprintf(label, sizeof(label), "md.reject[%s].landed", name);
    check(c, label, strcmp(got_json, want_json) == 0, detail);
    free(got_json);
    free(want_json);
    document_json_free(&wanted);
    document_json_free(&dj);
    spec_document_free(&landed);

    /* A case naming the readable header holds it (null: none was read). */
    const SomJson *want_header = som_json_get(kase, "readableHeader");
    if (want_header != NULL) {
      const char *wh = som_json_as_str(want_header);
      const char *gh = result.readable_header;
      int same = (wh == NULL && gh == NULL) ||
                 (wh != NULL && gh != NULL && strcmp(wh, gh) == 0);
      snprintf(label, sizeof(label), "md.reject[%s].readableHeader", name);
      check(c, label, same, gh != NULL ? gh : "null");
    }

    /* A case naming heading-comment values holds them too (read trimmed). */
    const DocumentJson *staged = spec_markdown_result_document(&result);
    const char *map_keys[2] = {"codeSpecs", "units"};
    const SomMap *map_got[2] = {&staged->code_specs, &staged->units};
    for (size_t k = 0; k < 2; k++) {
      const SomJson *want_map = som_json_get(kase, map_keys[k]);
      if (want_map == NULL)
        continue;
      char *got_map = NULL;
      int same = str_map_equals_json(map_got[k], want_map, &got_map);
      snprintf(label, sizeof(label), "md.reject[%s].%s", name, map_keys[k]);
      check(c, label, same, got_map);
      free(got_map);
    }
    spec_markdown_result_free(&result);
  }
  som_json_free(table);
}

static void test_reflection(Checker *c, const SpecModel *model) {
  SpecReflection refl = spec_reflection_make(model);
  SomJson *cases = read_json("reflection_cases.json");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *cc = som_json_array_at(cases, i);
    const char *path = som_json_str_or(cc, "path");
    int resolves = som_json_bool_or(cc, "resolves");
    SpecResolution res;
    int ok = spec_reflection_resolve(&refl, path, &res);
    char tag[1024];
    if (!resolves) {
      snprintf(tag, sizeof(tag), "reflect[%s].none", path);
      check(c, tag, !ok, "expected no resolution");
      if (ok)
        spec_resolution_free(&res);
      continue;
    }
    if (!ok) {
      snprintf(tag, sizeof(tag), "reflect[%s].some", path);
      check(c, tag, 0, "expected resolution, got nil");
      continue;
    }

    const char *want_kind = som_json_str_or(cc, "kind");
    snprintf(tag, sizeof(tag), "reflect[%s].kind", path);
    char kd[512];
    snprintf(kd, sizeof(kd), "%s != %s", res.kind, want_kind);
    check(c, tag, strcmp(res.kind, want_kind) == 0, kd);

    const char *field_name = res.field != NULL ? res.field->name : "";
    const SomJson *wf = som_json_get(cc, "field");
    const char *want_field = som_json_as_str(wf); /* NULL if absent/non-str */
    int field_eq = (want_field == NULL) ? (field_name[0] == '\0')
                                        : (strcmp(field_name, want_field) == 0);
    snprintf(tag, sizeof(tag), "reflect[%s].field", path);
    check(c, tag, field_eq, field_name);

    const char *target = res.target_class != NULL ? res.target_class->name : "";
    const SomJson *wt = som_json_get(cc, "targetClass");
    const char *want_target = som_json_as_str(wt);
    int target_eq = (want_target == NULL) ? (target[0] == '\0')
                                          : (strcmp(target, want_target) == 0);
    snprintf(tag, sizeof(tag), "reflect[%s].target", path);
    check(c, tag, target_eq, target);

    snprintf(tag, sizeof(tag), "reflect[%s].leaf", path);
    check(c, tag,
          spec_resolution_is_value_leaf(&res) ==
              som_json_bool_or(cc, "isValueLeaf"),
          "");
    spec_resolution_free(&res);
  }
  som_json_free(cases);
}

static void test_validation(Checker *c, const SpecModel *model) {
  SomJson *cases = read_json("validation_cases.json");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *cc = som_json_array_at(cases, i);
    const char *name = som_json_str_or(cc, "name");
    DocumentJson state;
    document_json_from_json(som_json_get(cc, "state"), &state);
    SpecDocument doc;
    doc_from_state(&doc, &state);
    /* A case naming another corpus model (`model`) is validated with it. */
    const char *model_file = som_json_str_or(cc, "model");
    SpecModel *case_model = NULL;
    if (model_file != NULL && model_file[0] != '\0') {
      char *text = read_corpus(model_file);
      char *err = NULL;
      case_model = spec_model_from_json_str(text, &err);
      free(text);
      if (case_model == NULL) {
        fprintf(stderr, "load model %s: %s\n", model_file,
                err ? err : "(null)");
        exit(2);
      }
    }
    SpecValidationErrors errs;
    validate_document(case_model != NULL ? case_model : model, &doc, &errs);
    if (case_model != NULL)
      spec_model_free(case_model);

    /* build got string: "path:code|path:code|..." */
    SomBuf got;
    som_buf_init(&got);
    for (size_t e = 0; e < errs.len; e++) {
      if (e > 0)
        som_buf_putc(&got, '|');
      som_buf_puts(&got, errs.items[e].path);
      som_buf_putc(&got, ':');
      som_buf_puts(&got, errs.items[e].code);
    }
    char *got_s = som_buf_take(&got);

    SomBuf want;
    som_buf_init(&want);
    const SomJson *warr = som_json_get(cc, "errors");
    size_t wlen = som_json_array_len(warr);
    for (size_t e = 0; e < wlen; e++) {
      const SomJson *we = som_json_array_at(warr, e);
      if (e > 0)
        som_buf_putc(&want, '|');
      som_buf_puts(&want, som_json_str_or(we, "path"));
      som_buf_putc(&want, ':');
      som_buf_puts(&want, som_json_str_or(we, "code"));
    }
    char *want_s = som_buf_take(&want);

    char tag[512], detail[2048];
    snprintf(tag, sizeof(tag), "validate[%s]", name);
    snprintf(detail, sizeof(detail), "%s != %s", got_s, want_s);
    check(c, tag, strcmp(got_s, want_s) == 0, detail);
    free(got_s);
    free(want_s);
    spec_validation_errors_free(&errs);
    spec_document_free(&doc);
    document_json_free(&state);
  }
  som_json_free(cases);
}

/* ---- the generic editing API (YRD7) ------------------------------------- */

/* The corpus's typed value positions as a `SomValue`. The distinctions the
 * typed contract rests on live in the JSON types themselves — the integer `2`
 * is not the float `2.5` is not the string `"12"`, `true` is not
 * `"not-a-bool"` — so they are carried across, not flattened to text. */
static SomValue json_som_value(const SomJson *v) {
  if (v == NULL) {
    return som_value_none();
  }
  switch (v->type) {
  case SOM_JSON_BOOL:
    return som_value_bool(v->as.boolean);
  case SOM_JSON_INT:
    return som_value_int(v->as.integer);
  case SOM_JSON_FLOAT:
    return som_value_double(v->as.real);
  case SOM_JSON_STR:
    return som_value_str(v->as.str);
  default:
    return som_value_none();
  }
}

/* Asserts `got` equals the JSON expectation under `key`, reporting the actual
 * value on a mismatch. Consumes nothing; the caller still owns `got`. */
static void check_value(Checker *c, const char *tag, const SomValue *got,
                        const SomJson *step, const char *key) {
  SomValue want = json_som_value(som_json_get(step, key));
  char *shown = som_value_debug(got);
  char *wanted = som_value_debug(&want);
  char detail[512];
  snprintf(detail, sizeof(detail), "%s != %s", shown, wanted);
  check(c, tag, som_value_equals(got, &want), detail);
  free(shown);
  free(wanted);
  som_value_free(&want);
}

/* Asserts an optional string reads as the JSON expectation under `key` (a JSON
 * null / absent key means "unset"). */
static void check_opt_str(Checker *c, const char *tag, const char *got,
                          const SomJson *step, const char *key) {
  const char *want = som_json_as_str(som_json_get(step, key));
  if (want == NULL) {
    check(c, tag, got == NULL, got != NULL ? got : "");
  } else {
    check(c, tag, got != NULL && strcmp(got, want) == 0,
          got != NULL ? got : "");
  }
}

/* Asserts a fallible editor call failed, and releases the message it produced.
 * The strict-write half of the typed contract: every `*Throws` op must be
 * rejected, not silently absorbed. */
static void check_rejected(Checker *c, const char *tag, int ok, char *err) {
  check(c, tag, !ok, "did not fail");
  free(err);
}

/* YRD7: the generic, meta-validated modification API (SpecEditor) — typed
 * value/form-field round-trips through the shared boundary helpers, enum domain
 * validation, and structural create/clear ops.
 *
 * A stateful, ordered script: one document, each step building on the last.
 * Executed against the corpus model, so every language's generic editor replays
 * the identical sequence. */
static void test_editor(Checker *c, const SpecModel *model) {
  SpecDocument doc;
  spec_document_init(&doc);
  SpecEditor ed = spec_editor_for_model(&doc, model);
  SomJson *steps = read_json("editor_cases.json");
  size_t n = som_json_array_len(steps);
  for (size_t i = 0; i < n; i++) {
    const SomJson *s = som_json_array_at(steps, i);
    const char *op = som_json_str_or(s, "op");
    const char *path = som_json_str_or(s, "path");
    const char *field = som_json_str_or(s, "field");
    char tag[640];
    char *err = NULL;

    if (strcmp(op, "setValue") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].setValue %s", i, path);
      SomValue v = json_som_value(som_json_get(s, "value"));
      int ok = spec_editor_set_value(&ed, path, &v, &err);
      check(c, tag, ok, err != NULL ? err : "");
      free(err);
      som_value_free(&v);
    } else if (strcmp(op, "value") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].value %s", i, path);
      SomValue got = som_value_none();
      if (!spec_editor_value(&ed, path, &got, &err)) {
        check(c, tag, 0, err != NULL ? err : "");
        free(err);
      } else {
        check_value(c, tag, &got, s, "expect");
      }
      som_value_free(&got);
    } else if (strcmp(op, "setValueThrows") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].setValueThrows %s", i, path);
      SomValue v = json_som_value(som_json_get(s, "value"));
      check_rejected(c, tag, spec_editor_set_value(&ed, path, &v, &err), err);
      som_value_free(&v);
    } else if (strcmp(op, "valueThrows") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].valueThrows %s", i, path);
      SomValue got = som_value_none();
      check_rejected(c, tag, spec_editor_value(&ed, path, &got, &err), err);
      som_value_free(&got);
    } else if (strcmp(op, "setContent") == 0) {
      /* raw store write — deliberately bypasses the typed boundary */
      spec_document_set_content(&doc, path, som_json_str_or(s, "value"));
    } else if (strcmp(op, "setRawFormField") == 0) {
      /* raw form write — deliberately bypasses the typed boundary */
      spec_document_set_form_field(&doc, path, field,
                                   som_json_str_or(s, "value"));
    } else if (strcmp(op, "valueUnreadable") == 0) {
      /* stored text the declared type cannot read: the typed read fails
         rather than answering none */
      snprintf(tag, sizeof(tag), "editor[%zu].valueUnreadable %s", i, path);
      SomValue got = som_value_none();
      check_rejected(c, tag, spec_editor_value(&ed, path, &got, &err), err);
      som_value_free(&got);
    } else if (strcmp(op, "formValueUnreadable") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].formValueUnreadable %s#%s", i,
               path, field);
      SomValue got = som_value_none();
      check_rejected(c, tag,
                     spec_editor_form_value(&ed, path, field, &got, &err), err);
      som_value_free(&got);
    } else if (strcmp(op, "rawContent") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].rawContent %s", i, path);
      check_opt_str(c, tag, spec_document_content(&doc, path), s, "expect");
    } else if (strcmp(op, "setFormValue") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].setFormValue %s#%s", i, path,
               field);
      SomValue v = json_som_value(som_json_get(s, "value"));
      int ok = spec_editor_set_form_value(&ed, path, field, &v, &err);
      check(c, tag, ok, err != NULL ? err : "");
      free(err);
      som_value_free(&v);
    } else if (strcmp(op, "formValue") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].formValue %s#%s", i, path, field);
      SomValue got = som_value_none();
      if (!spec_editor_form_value(&ed, path, field, &got, &err)) {
        check(c, tag, 0, err != NULL ? err : "");
        free(err);
      } else {
        check_value(c, tag, &got, s, "expect");
      }
      som_value_free(&got);
    } else if (strcmp(op, "setFormValueThrows") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].setFormValueThrows %s#%s", i,
               path, field);
      SomValue v = json_som_value(som_json_get(s, "value"));
      check_rejected(
          c, tag, spec_editor_set_form_value(&ed, path, field, &v, &err), err);
      som_value_free(&v);
    } else if (strcmp(op, "formValueThrows") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].formValueThrows %s#%s", i, path,
               field);
      SomValue got = som_value_none();
      check_rejected(c, tag,
                     spec_editor_form_value(&ed, path, field, &got, &err), err);
      som_value_free(&got);
    } else if (strcmp(op, "rawFormField") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].rawFormField %s#%s", i, path,
               field);
      check_opt_str(c, tag, spec_document_form_field(&doc, path, field), s,
                    "expect");
    } else if (strcmp(op, "formFieldNames") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].formFieldNames %s", i, path);
      const FormFieldSpec *ffs = NULL;
      size_t ffs_len = 0;
      if (!spec_editor_form_fields(&ed, path, &ffs, &ffs_len, &err)) {
        check(c, tag, 0, err != NULL ? err : "");
        free(err);
      } else {
        SomStrList got;
        som_strlist_init(&got);
        for (size_t k = 0; k < ffs_len; k++) {
          som_strlist_push_copy(&got, ffs[k].name);
        }
        SomStrList want;
        json_str_list(som_json_get(s, "expect"), &want);
        char *gj = som_strlist_join(&got, ",");
        check(c, tag, strlist_eq(&got, &want), gj);
        free(gj);
        som_strlist_free(&got);
        som_strlist_free(&want);
      }
    } else if (strcmp(op, "formFieldNamesThrows") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].formFieldNamesThrows %s", i,
               path);
      check_rejected(c, tag,
                     spec_editor_form_fields(&ed, path, NULL, NULL, &err), err);
    } else if (strcmp(op, "setHeadline") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].setHeadline %s", i, path);
      int ok = spec_editor_set_headline(
          &ed, path, som_json_as_str(som_json_get(s, "value")), &err);
      check(c, tag, ok, err != NULL ? err : "");
      free(err);
    } else if (strcmp(op, "headline") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].headline %s", i, path);
      const char *got = NULL;
      if (!spec_editor_headline(&ed, path, &got, &err)) {
        check(c, tag, 0, err != NULL ? err : "");
        free(err);
      } else {
        check_opt_str(c, tag, got, s, "expect");
      }
    } else if (strcmp(op, "headlineThrows") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].headlineThrows %s", i, path);
      check_rejected(c, tag, spec_editor_headline(&ed, path, NULL, &err), err);
    } else if (strcmp(op, "itemSectionId") == 0) {
      const char *item_path = som_json_str_or(s, "itemPath");
      snprintf(tag, sizeof(tag), "editor[%zu].itemSectionId %s", i, item_path);
      check_opt_str(c, tag, spec_document_item_section_id(&doc, item_path), s,
                    "expect");
    } else if (strcmp(op, "addListItem") == 0 ||
               strcmp(op, "addListItemThrows") == 0) {
      const char *list_path = som_json_str_or(s, "listPath");
      long long month = 0, day = 0;
      som_json_as_i64(som_json_get(s, "month"), &month);
      som_json_as_i64(som_json_get(s, "day"), &day);
      char *item_path = NULL;
      SpecSectionIdError id_err;
      spec_section_id_error_init(&id_err);
      int ok = spec_editor_add_list_item(&ed, list_path, NULL, month, day,
                                         &item_path, &id_err, &err);
      spec_section_id_error_free(&id_err);
      if (strcmp(op, "addListItemThrows") == 0) {
        snprintf(tag, sizeof(tag), "editor[%zu].addListItemThrows %s", i,
                 list_path);
        check_rejected(c, tag, ok, err);
        free(item_path);
        continue;
      }
      snprintf(tag, sizeof(tag), "editor[%zu].addListItem %s", i, list_path);
      if (!ok) {
        check(c, tag, 0, err != NULL ? err : "");
        free(err);
        continue;
      }
      const char *expect_path = som_json_str_or(s, "expectPath");
      char detail[1024];
      snprintf(detail, sizeof(detail), "%s != %s", item_path, expect_path);
      check(c, tag, strcmp(item_path, expect_path) == 0, detail);
      if (som_json_get(s, "expectId") != NULL) {
        char idtag[672];
        snprintf(idtag, sizeof(idtag), "%s id", tag);
        check_opt_str(c, idtag, spec_document_item_section_id(&doc, item_path),
                      s, "expectId");
      }
      free(item_path);
    } else if (strcmp(op, "removeListItem") == 0) {
      const char *item_path = som_json_str_or(s, "itemPath");
      snprintf(tag, sizeof(tag), "editor[%zu].removeListItem %s", i, item_path);
      check(c, tag,
            spec_editor_remove_list_item(&ed, item_path) ==
                som_json_bool_or(s, "expect"),
            "");
    } else if (strcmp(op, "clearSection") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].clearSection %s", i, path);
      int ok = spec_editor_clear_section(&ed, path, &err);
      check(c, tag, ok, err != NULL ? err : "");
      free(err);
    } else if (strcmp(op, "clearSectionThrows") == 0) {
      snprintf(tag, sizeof(tag), "editor[%zu].clearSectionThrows %s", i, path);
      check_rejected(c, tag, spec_editor_clear_section(&ed, path, &err), err);
    } else if (strcmp(op, "hasValuesUnder") == 0) {
      const char *prefix = som_json_str_or(s, "prefix");
      snprintf(tag, sizeof(tag), "editor[%zu].hasValuesUnder %s", i, prefix);
      check(c, tag,
            spec_document_has_values_under(&doc, prefix) ==
                som_json_bool_or(s, "expect"),
            "");
    } else {
      snprintf(tag, sizeof(tag), "editor[%zu].unknown", i);
      check(c, tag, 0, op);
    }
  }
  som_json_free(steps);
  spec_document_free(&doc);
}

/* Deprecated form fields (`Field.deprecated`): the corpus model with DEMO/DET's
 * `contact` and `pattern` fields deprecated. One ordered script on one
 * document, like editor_cases.json: the form field spec's reason, the editor
 * refusing a non-empty value (and writing nothing) while clearing stays
 * allowed, `spec_deprecated_field_findings` listing the filled deprecated
 * fields, and `validate_document` never reporting them. */
static void test_deprecated_fields(Checker *c) {
  SomJson *table = read_json("deprecated_field_cases.json");
  char *model_text = read_corpus(som_json_str_or(table, "model"));
  char *merr = NULL;
  SpecModel *model = spec_model_from_json_str(model_text, &merr);
  free(model_text);
  if (model == NULL) {
    check(c, "deprecatedFields.model", 0, merr != NULL ? merr : "");
    free(merr);
    som_json_free(table);
    return;
  }
  SpecDocument doc;
  spec_document_init(&doc);
  SpecEditor ed = spec_editor_for_model(&doc, model);
  const SomJson *steps = som_json_get(table, "steps");
  size_t n = som_json_array_len(steps);
  for (size_t i = 0; i < n; i++) {
    const SomJson *s = som_json_array_at(steps, i);
    const char *op = som_json_str_or(s, "op");
    const char *path = som_json_str_or(s, "path");
    const char *field = som_json_str_or(s, "field");
    char tag[640];
    snprintf(tag, sizeof(tag), "deprecatedFields[%zu].%s %s#%s", i, op, path,
             field);
    char *err = NULL;
    if (strcmp(op, "formFieldDeprecated") == 0) {
      const FormFieldSpec *ffs = NULL;
      size_t ffs_len = 0;
      if (!spec_editor_form_fields(&ed, path, &ffs, &ffs_len, &err)) {
        check(c, tag, 0, err != NULL ? err : "");
        free(err);
        continue;
      }
      const FormFieldSpec *ff = NULL;
      for (size_t k = 0; k < ffs_len; k++) {
        if (strcmp(ffs[k].name, field) == 0) {
          ff = &ffs[k];
        }
      }
      if (ff == NULL) {
        check(c, tag, 0, "no such form field");
        continue;
      }
      check_opt_str(c, tag, ff->deprecated, s, "expect");
      check(c, tag,
            spec_form_field_is_deprecated(ff) == (ff->deprecated != NULL), "");
    } else if (strcmp(op, "setFormValueThrows") == 0) {
      SomValue v = json_som_value(som_json_get(s, "value"));
      int ok = spec_editor_set_form_value(&ed, path, field, &v, &err);
      som_value_free(&v);
      check(c, tag, !ok, "did not fail");
      const SomJson *contains = som_json_get(s, "messageContains");
      size_t cn = som_json_array_len(contains);
      for (size_t k = 0; k < cn; k++) {
        const char *want = som_json_as_str(som_json_array_at(contains, k));
        char detail[1024];
        snprintf(detail, sizeof(detail), "message \"%s\" lacks \"%s\"",
                 err != NULL ? err : "", want != NULL ? want : "");
        check(c, tag, err != NULL && want != NULL && strstr(err, want) != NULL,
              detail);
      }
      free(err);
    } else if (strcmp(op, "setFormValue") == 0) {
      SomValue v = json_som_value(som_json_get(s, "value"));
      int ok = spec_editor_set_form_value(&ed, path, field, &v, &err);
      check(c, tag, ok, err != NULL ? err : "");
      free(err);
      som_value_free(&v);
    } else if (strcmp(op, "setRawFormField") == 0) {
      /* raw form write — a document written before the field was
         deprecated */
      spec_document_set_form_field(&doc, path, field,
                                   som_json_str_or(s, "value"));
    } else if (strcmp(op, "rawFormField") == 0) {
      check_opt_str(c, tag, spec_document_form_field(&doc, path, field), s,
                    "expect");
    } else if (strcmp(op, "deprecatedFieldFindings") == 0) {
      SpecDeprecatedFields got;
      spec_deprecated_field_findings(model, &doc, &got);
      const SomJson *want = som_json_get(s, "expect");
      size_t wn = som_json_array_len(want);
      char detail[256];
      snprintf(detail, sizeof(detail), "%zu findings != %zu", got.len, wn);
      check(c, tag, got.len == wn, detail);
      for (size_t k = 0; k < got.len && k < wn; k++) {
        const SomJson *w = som_json_array_at(want, k);
        const SpecDeprecatedField *g = &got.items[k];
        char line[2048];
        snprintf(line, sizeof(line), "%s %s %s %s", g->path, g->field, g->value,
                 g->reason);
        check(c, tag,
              strcmp(g->path, som_json_str_or(w, "path")) == 0 &&
                  strcmp(g->field, som_json_str_or(w, "field")) == 0 &&
                  strcmp(g->value, som_json_str_or(w, "value")) == 0 &&
                  strcmp(g->reason, som_json_str_or(w, "reason")) == 0,
              line);
      }
      spec_deprecated_fields_free(&got);
    } else if (strcmp(op, "validateDocument") == 0) {
      SpecValidationErrors errs;
      validate_document(model, &doc, &errs);
      const SomJson *want = som_json_get(s, "expect");
      size_t wn = som_json_array_len(want);
      char detail[1024];
      snprintf(detail, sizeof(detail), "%zu findings != %zu: %s", errs.len, wn,
               errs.len > 0 ? errs.items[0].message : "");
      check(c, tag, errs.len == wn, detail);
      for (size_t k = 0; k < errs.len && k < wn; k++) {
        const char *w = som_json_as_str(som_json_array_at(want, k));
        check(c, tag,
              w != NULL && strstr(w, errs.items[k].message) != NULL &&
                  strstr(w, errs.items[k].path) != NULL,
              errs.items[k].message);
      }
      spec_validation_errors_free(&errs);
    } else {
      check(c, tag, 0, "unknown op");
    }
  }
  spec_document_free(&doc);
  spec_model_free(model);
  som_json_free(table);
}

/* Form preambles holding prose (SOM §11.4 rule 7): the corpus model, one
 * ordered script on one document, like deprecated_field_cases.json. Raw
 * writes, `spec_preamble_prose_findings` listing every form whose preamble
 * holds text once its review annotations are left out (trimmed), and
 * `validate_document` never reporting it. */
static void test_preamble_prose(Checker *c) {
  SomJson *table = read_json("preamble_prose_cases.json");
  char *model_text = read_corpus(som_json_str_or(table, "model"));
  char *merr = NULL;
  SpecModel *model = spec_model_from_json_str(model_text, &merr);
  free(model_text);
  if (model == NULL) {
    check(c, "preambleProse.model", 0, merr != NULL ? merr : "");
    free(merr);
    som_json_free(table);
    return;
  }
  SpecDocument doc;
  spec_document_init(&doc);
  const SomJson *steps = som_json_get(table, "steps");
  size_t n = som_json_array_len(steps);
  for (size_t i = 0; i < n; i++) {
    const SomJson *s = som_json_array_at(steps, i);
    const char *op = som_json_str_or(s, "op");
    const char *path = som_json_str_or(s, "path");
    char tag[640];
    snprintf(tag, sizeof(tag), "preambleProse[%zu].%s %s", i, op, path);
    if (strcmp(op, "setFormField") == 0) {
      spec_document_set_form_field(&doc, path, som_json_str_or(s, "field"),
                                   som_json_str_or(s, "value"));
    } else if (strcmp(op, "setContent") == 0) {
      spec_document_set_content(&doc, path, som_json_str_or(s, "value"));
    } else if (strcmp(op, "preambleProseFindings") == 0) {
      SpecPreambleProses got;
      spec_preamble_prose_findings(model, &doc, &got);
      const SomJson *want = som_json_get(s, "expect");
      size_t wn = som_json_array_len(want);
      char detail[256];
      snprintf(detail, sizeof(detail), "%zu findings != %zu", got.len, wn);
      check(c, tag, got.len == wn, detail);
      for (size_t k = 0; k < got.len && k < wn; k++) {
        const SomJson *w = som_json_array_at(want, k);
        const SpecPreambleProse *g = &got.items[k];
        char line[2048];
        snprintf(line, sizeof(line), "%s %s", g->path, g->text);
        check(c, tag,
              strcmp(g->path, som_json_str_or(w, "path")) == 0 &&
                  strcmp(g->text, som_json_str_or(w, "text")) == 0,
              line);
      }
      spec_preamble_proses_free(&got);
    } else if (strcmp(op, "validateDocument") == 0) {
      SpecValidationErrors errs;
      validate_document(model, &doc, &errs);
      const SomJson *want = som_json_get(s, "expect");
      size_t wn = som_json_array_len(want);
      char detail[1024];
      snprintf(detail, sizeof(detail), "%zu findings != %zu: %s", errs.len, wn,
               errs.len > 0 ? errs.items[0].message : "");
      check(c, tag, errs.len == wn, detail);
      for (size_t k = 0; k < errs.len && k < wn; k++) {
        const char *w = som_json_as_str(som_json_array_at(want, k));
        check(c, tag,
              w != NULL && strstr(w, errs.items[k].message) != NULL &&
                  strstr(w, errs.items[k].path) != NULL,
              errs.items[k].message);
      }
      spec_validation_errors_free(&errs);
    } else {
      check(c, tag, 0, "unknown op");
    }
  }
  spec_document_free(&doc);
  spec_model_free(model);
  som_json_free(table);
}

static void test_operations(Checker *c) {
  SpecDocument doc;
  spec_document_init(&doc);
  SomJson *cases = read_json("operations_cases.json");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *op = som_json_array_at(cases, i);
    const char *op_name = som_json_str_or(op, "op");
    char tag[512];
    snprintf(tag, sizeof(tag), "op[%zu].%s", i, op_name);

    if (strcmp(op_name, "isEmpty") == 0) {
      int exp = som_json_bool_or(op, "expect");
      check(c, tag, spec_document_is_empty(&doc) == exp, "");
    } else if (strcmp(op_name, "setContent") == 0) {
      spec_document_set_content(&doc, som_json_str_or(op, "path"),
                                som_json_str_or(op, "value"));
    } else if (strcmp(op_name, "content") == 0) {
      const char *val =
          spec_document_content(&doc, som_json_str_or(op, "path"));
      const SomJson *e = som_json_get(op, "expect");
      const char *exp = som_json_as_str(e);
      if (exp == NULL) {
        check(c, tag, val == NULL, "expected unset");
      } else {
        check(c, tag, val != NULL && strcmp(val, exp) == 0, val ? val : "");
      }
    } else if (strcmp(op_name, "setFormField") == 0) {
      spec_document_set_form_field(&doc, som_json_str_or(op, "path"),
                                   som_json_str_or(op, "field"),
                                   som_json_str_or(op, "value"));
    } else if (strcmp(op_name, "formField") == 0) {
      const char *val = spec_document_form_field(
          &doc, som_json_str_or(op, "path"), som_json_str_or(op, "field"));
      const SomJson *e = som_json_get(op, "expect");
      const char *exp = som_json_as_str(e);
      if (exp == NULL) {
        check(c, tag, val == NULL, "expected unset");
      } else {
        check(c, tag, val != NULL && strcmp(val, exp) == 0, val ? val : "");
      }
    } else if (strcmp(op_name, "addListItem") == 0) {
      const char *exp = som_json_str_or(op, "expect");
      char *got =
          spec_document_add_list_item(&doc, som_json_str_or(op, "listPath"));
      char detail[1024];
      snprintf(detail, sizeof(detail), "%s != %s", got, exp);
      check(c, tag, strcmp(got, exp) == 0, detail);
      free(got);
    } else if (strcmp(op_name, "listItems") == 0) {
      const SomStrList *got =
          spec_document_list_items(&doc, som_json_str_or(op, "listPath"));
      SomBuf gb;
      som_buf_init(&gb);
      if (got != NULL) {
        for (size_t k = 0; k < got->len; k++) {
          if (k > 0)
            som_buf_putc(&gb, ',');
          som_buf_puts(&gb, got->items[k]);
        }
      }
      char *got_s = som_buf_take(&gb);
      const SomJson *arr = som_json_get(op, "expect");
      SomBuf wb;
      som_buf_init(&wb);
      size_t alen = som_json_array_len(arr);
      for (size_t k = 0; k < alen; k++) {
        if (k > 0)
          som_buf_putc(&wb, ',');
        som_buf_puts(&wb, som_json_as_str(som_json_array_at(arr, k)));
      }
      char *want_s = som_buf_take(&wb);
      check(c, tag, strcmp(got_s, want_s) == 0, got_s);
      free(got_s);
      free(want_s);
    } else if (strcmp(op_name, "listItemCount") == 0) {
      long long exp = 0;
      som_json_as_i64(som_json_get(op, "expect"), &exp);
      size_t got =
          spec_document_list_item_count(&doc, som_json_str_or(op, "listPath"));
      char detail[64];
      snprintf(detail, sizeof(detail), "%zu", got);
      check(c, tag, got == (size_t)exp, detail);
    } else if (strcmp(op_name, "setHeadline") == 0) {
      spec_document_set_headline(&doc, som_json_str_or(op, "path"),
                                 som_json_str_or(op, "value"));
    } else if (strcmp(op_name, "headline") == 0) {
      const char *val =
          spec_document_headline(&doc, som_json_str_or(op, "path"));
      const SomJson *e = som_json_get(op, "expect");
      const char *exp = som_json_as_str(e);
      if (exp == NULL) {
        check(c, tag, val == NULL, "expected unset");
      } else {
        check(c, tag, val != NULL && strcmp(val, exp) == 0, val ? val : "");
      }
    } else if (strcmp(op_name, "hasValuesUnder") == 0) {
      int exp = som_json_bool_or(op, "expect");
      check(c, tag,
            spec_document_has_values_under(
                &doc, som_json_str_or(op, "prefix")) == exp,
            "");
    } else if (strcmp(op_name, "removeListItem") == 0) {
      int exp = som_json_bool_or(op, "expect");
      check(c, tag,
            spec_document_remove_list_item(
                &doc, som_json_str_or(op, "itemPath")) == exp,
            "");
    } else {
      char t2[600];
      snprintf(t2, sizeof(t2), "%s.unknown", tag);
      check(c, t2, 0, op_name);
    }
  }
  som_json_free(cases);
  spec_document_free(&doc);
}

/* ---- section-id conformance (AA1 criteria 3–6) -------------------------- */

static char *json_canon(const SomJson *v);
static char *json_text_canon(const char *text);

/* Appends `v` as a JSON string literal, or `null` when `v` is NULL. */
static void list_add_put_opt_str(SomBuf *b, const char *v) {
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *e = som_json_encode_str(v);
  som_buf_puts(b, e);
  free(e);
}

/* Appends `l` as a JSON array of strings. */
static void list_add_put_str_list(SomBuf *b, const SomStrList *l) {
  som_buf_putc(b, '[');
  for (size_t i = 0; i < l->len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    list_add_put_opt_str(b, l->items[i]);
  }
  som_buf_putc(b, ']');
}

/* AA1 criterion 5 through the SomList facade (`listAdd`): add / addContent
 * with an explicit section id, generated ids for a date, and a pattern-less
 * list ignoring the id — one fresh document, the steps in order. */
static void test_section_id_list_add(Checker *c, const SomJson *cases) {
  SpecDocument doc;
  spec_document_init(&doc);
  const SomJson *steps = som_json_get(som_json_get(cases, "listAdd"), "steps");
  size_t n = som_json_array_len(steps);
  for (size_t i = 0; i < n; i++) {
    const SomJson *s = som_json_array_at(steps, i);
    const char *op = som_json_str_or(s, "op");
    const char *list_path = som_json_str_or(s, "listPath");
    const char *pattern = som_json_as_str(som_json_get(s, "pattern"));
    const char *section_id = som_json_as_str(som_json_get(s, "sectionId"));
    const char *content = som_json_str_or(s, "content");
    long long month = 0, day = 0;
    int dated = som_json_as_i64(som_json_get(s, "month"), &month);
    som_json_as_i64(som_json_get(s, "day"), &day);
    int is_add = strcmp(op, "add") == 0;

    SomList list;
    som_list_init_pattern(&list, &doc, list_path, pattern);
    char *path = NULL;
    int collision = 0;
    if (section_id != NULL) {
      SpecSectionIdError err;
      spec_section_id_error_init(&err);
      int ok = is_add ? som_list_add_with_id(&list, section_id, &path, &err)
                      : som_list_add_content_with_id(&list, content, section_id,
                                                     &path, &err);
      collision = !ok && spec_section_id_is_collision(&err);
      spec_section_id_error_free(&err);
    } else if (dated) {
      path = is_add ? som_list_add_on(&list, month, day)
                    : som_list_add_content_on(&list, content, month, day);
    } else {
      path =
          is_add ? som_list_add(&list) : som_list_add_content(&list, content);
    }

    SomBuf b;
    som_buf_init(&b);
    som_buf_putc(&b, '{');
    if (path != NULL) {
      som_buf_puts(&b, "\"path\":");
      list_add_put_opt_str(&b, path);
      SomBuf leaf;
      som_buf_init(&leaf);
      som_buf_puts(&leaf, path);
      som_buf_puts(&leaf, "/content");
      char *leaf_path = som_buf_take(&leaf);
      som_buf_puts(&b, ",\"content\":");
      list_add_put_opt_str(&b, spec_document_content(&doc, leaf_path));
      free(leaf_path);
    } else {
      som_buf_puts(&b, "\"error\":");
      list_add_put_opt_str(&b, collision ? "collision" : "failed");
    }
    SomStrList ids;
    som_list_section_ids(&list, &ids);
    som_buf_puts(&b, ",\"sectionIds\":");
    list_add_put_str_list(&b, &ids);
    som_strlist_free(&ids);
    SomStrList items;
    som_list_item_paths(&list, &items);
    som_buf_puts(&b, ",\"items\":");
    list_add_put_str_list(&b, &items);
    som_strlist_free(&items);
    som_buf_putc(&b, '}');

    char *got_text = som_buf_take(&b);
    char *got = json_text_canon(got_text);
    char *want = json_canon(som_json_get(s, "expect"));
    char tag[256];
    snprintf(tag, sizeof(tag), "sectionId.listAdd[%zu].%s", i, op);
    SomBuf d;
    som_buf_init(&d);
    som_buf_puts(&d, got);
    som_buf_puts(&d, " != ");
    som_buf_puts(&d, want);
    char *detail = som_buf_take(&d);
    check(c, tag, strcmp(got, want) == 0, detail);
    free(detail);
    free(got_text);
    free(got);
    free(want);
    free(path);
    som_list_free(&list);
  }
  spec_document_free(&doc);
}

/* schema_id_cases.json: the DocSpecs schema id of a `@Document` title
 * (SOM §11.1). */
static void test_schema_id(Checker *c) {
  SomJson *cases = read_json("schema_id_cases.json");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *tc = som_json_array_at(cases, i);
    const char *title = som_json_str_or(tc, "title");
    const char *expect = som_json_str_or(tc, "expect");
    char *got = spec_markdown_kebab_case(title);
    char tag[256], detail[512];
    snprintf(tag, sizeof(tag), "schemaId[%s]", title);
    snprintf(detail, sizeof(detail), "%s != %s", got, expect);
    check(c, tag, strcmp(got, expect) == 0, detail);
    free(got);
  }
  som_json_free(cases);
}

static void test_section_id(Checker *c) {
  SomJson *cases = read_json("section_id_cases.json");

  /* Criterion 4: the two-letter day code. */
  const SomJson *tld = som_json_get(cases, "twoLetterDate");
  size_t tn = som_json_array_len(tld);
  for (size_t i = 0; i < tn; i++) {
    const SomJson *tc = som_json_array_at(tld, i);
    long long month = 0, day = 0;
    som_json_as_i64(som_json_get(tc, "month"), &month);
    som_json_as_i64(som_json_get(tc, "day"), &day);
    const char *expect = som_json_str_or(tc, "expect");
    char *got = spec_encode_two_letter_date(month, day);
    char tag[128], detail[256];
    snprintf(tag, sizeof(tag), "sectionId.twoLetterDate[%lld/%lld]", month,
             day);
    snprintf(detail, sizeof(detail), "%s != %s", got, expect);
    check(c, tag, strcmp(got, expect) == 0, detail);
    free(got);
  }

  /* Criteria 3 & 6: generated id = prefix + day + (max-for-day + 1). */
  const SomJson *gen = som_json_get(cases, "generate");
  size_t gn = som_json_array_len(gen);
  for (size_t i = 0; i < gn; i++) {
    const SomJson *tc = som_json_array_at(gen, i);
    const char *pattern = som_json_str_or(tc, "pattern");
    long long month = 0, day = 0;
    som_json_as_i64(som_json_get(tc, "month"), &month);
    som_json_as_i64(som_json_get(tc, "day"), &day);
    SomStrList existing;
    json_str_list(som_json_get(tc, "existing"), &existing);
    const char *expect = som_json_str_or(tc, "expect");
    char *got =
        spec_generate_list_item_section_id(pattern, month, day, &existing);
    char tag[256], detail[512];
    snprintf(tag, sizeof(tag), "sectionId.generate[%s]", pattern);
    snprintf(detail, sizeof(detail), "%s != %s", got, expect);
    check(c, tag, strcmp(got, expect) == 0, detail);
    free(got);
    som_strlist_free(&existing);
  }

  /* Criteria 5 & 6 at the document level. */
  SpecDocument doc;
  spec_document_init(&doc);
  const SomJson *ops = som_json_get(cases, "documentOps");
  size_t on = som_json_array_len(ops);
  for (size_t i = 0; i < on; i++) {
    const SomJson *s = som_json_array_at(ops, i);
    const char *op = som_json_str_or(s, "op");
    char tag[256];
    snprintf(tag, sizeof(tag), "sectionId.op[%zu].%s", i, op);
    if (strcmp(op, "addGen") == 0) {
      const char *list_path = som_json_str_or(s, "listPath");
      const char *pattern = som_json_str_or(s, "pattern");
      long long month = 0, day = 0;
      som_json_as_i64(som_json_get(s, "month"), &month);
      som_json_as_i64(som_json_get(s, "day"), &day);
      const char *expect_id = som_json_str_or(s, "expectId");
      const char *expect_path = som_json_str_or(s, "expectPath");
      SomStrList existing;
      spec_document_list_item_section_ids(&doc, list_path, &existing);
      char *gen_id =
          spec_generate_list_item_section_id(pattern, month, day, &existing);
      som_strlist_free(&existing);
      char idtag[288], iddetail[512];
      snprintf(idtag, sizeof(idtag), "%s.id", tag);
      snprintf(iddetail, sizeof(iddetail), "%s != %s", gen_id, expect_id);
      check(c, idtag, strcmp(gen_id, expect_id) == 0, iddetail);
      SpecSectionIdError err;
      spec_section_id_error_init(&err);
      char *path = spec_document_add_list_item_with_section_id(&doc, list_path,
                                                               gen_id, &err);
      char ptag[288];
      snprintf(ptag, sizeof(ptag), "%s.path", tag);
      if (path == NULL) {
        check(c, ptag, 0, "unexpected add failure");
      } else {
        char pdetail[512];
        snprintf(pdetail, sizeof(pdetail), "%s != %s", path, expect_path);
        check(c, ptag, strcmp(path, expect_path) == 0, pdetail);
        free(path);
      }
      spec_section_id_error_free(&err);
      free(gen_id);
    } else if (strcmp(op, "sectionIds") == 0) {
      SomStrList exp;
      json_str_list(som_json_get(s, "expect"), &exp);
      SomStrList got;
      spec_document_list_item_section_ids(&doc, som_json_str_or(s, "listPath"),
                                          &got);
      char *gj = som_strlist_join(&got, ",");
      check(c, tag, strlist_eq(&got, &exp), gj);
      free(gj);
      som_strlist_free(&got);
      som_strlist_free(&exp);
    } else if (strcmp(op, "removeListItem") == 0) {
      int exp = som_json_bool_or(s, "expect");
      check(c, tag,
            spec_document_remove_list_item(
                &doc, som_json_str_or(s, "itemPath")) == exp,
            "");
    } else if (strcmp(op, "override") == 0) {
      SpecSectionIdError err;
      spec_section_id_error_init(&err);
      int ok = spec_document_set_item_section_id(
          &doc, som_json_str_or(s, "itemPath"), som_json_str_or(s, "id"), &err);
      check(c, tag, ok, "unexpected error");
      spec_section_id_error_free(&err);
    } else if (strcmp(op, "overrideThrows") == 0) {
      SpecSectionIdError err;
      spec_section_id_error_init(&err);
      int ok = spec_document_set_item_section_id(
          &doc, som_json_str_or(s, "itemPath"), som_json_str_or(s, "id"), &err);
      check(c, tag, !ok && spec_section_id_is_collision(&err),
            "expected collision");
      spec_section_id_error_free(&err);
    } else if (strcmp(op, "addExplicitThrows") == 0) {
      SpecSectionIdError err;
      spec_section_id_error_init(&err);
      char *path = spec_document_add_list_item_with_section_id(
          &doc, som_json_str_or(s, "listPath"), som_json_str_or(s, "id"), &err);
      check(c, tag, path == NULL && spec_section_id_is_collision(&err),
            "expected collision");
      free(path);
      spec_section_id_error_free(&err);
    } else {
      char t2[300];
      snprintf(t2, sizeof(t2), "%s.unknown", tag);
      check(c, t2, 0, op);
    }
  }
  spec_document_free(&doc);
  test_section_id_list_add(c, cases);
  som_json_free(cases);
}

/* ---- serialization-order conformance (AA1 criterion 7) ------------------ */

static void test_serialization_order(Checker *c) {
  SomJson *cases = read_json("serialization_order_cases.json");
  SpecModel *model = spec_model_from_json(som_json_get(cases, "model"));
  SpecSerializationOrder order = spec_serialization_order_make(model);

  SomStrList content_paths, expected_order, got_paths;
  json_str_list(som_json_get(cases, "contentPaths"), &content_paths);
  json_str_list(som_json_get(cases, "expectedOrder"), &expected_order);
  spec_serialization_order_paths(&order, &content_paths, &got_paths);
  char *gj = som_strlist_join(&got_paths, ",");
  char *ej = som_strlist_join(&expected_order, ",");
  char detail[1024];
  snprintf(detail, sizeof(detail), "%s != %s", gj, ej);
  check(c, "serialOrder.orderPaths", strlist_eq(&got_paths, &expected_order),
        detail);
  free(gj);
  free(ej);
  som_strlist_free(&content_paths);
  som_strlist_free(&expected_order);
  som_strlist_free(&got_paths);

  SomStrList form_fields, expected_form_order, got_fields;
  json_str_list(som_json_get(cases, "formFields"), &form_fields);
  json_str_list(som_json_get(cases, "expectedFormOrder"), &expected_form_order);
  spec_serialization_order_form_fields(
      &order, som_json_str_or(cases, "formPath"), &form_fields, &got_fields);
  char *gf = som_strlist_join(&got_fields, ",");
  char *ef = som_strlist_join(&expected_form_order, ",");
  char fdetail[1024];
  snprintf(fdetail, sizeof(fdetail), "%s != %s", gf, ef);
  check(c, "serialOrder.orderFormFields",
        strlist_eq(&got_fields, &expected_form_order), fdetail);
  free(gf);
  free(ef);
  som_strlist_free(&form_fields);
  som_strlist_free(&expected_form_order);
  som_strlist_free(&got_fields);

  spec_model_free(model);
  som_json_free(cases);
}

/* The SOM §14 DocSpecs tier: one shared schema, one case per violation rule.
 *
 * The corpus carries the rule/sectionId/line triples the Dart reference
 * produces; matching them is what proves this port implements each rule at all,
 * rather than merely declaring its name. `som_json_str_or` yields "" for the
 * corpus's JSON null, which is exactly this port's absent-section-id value. */
static void test_docspecs(Checker *c) {
  char *yaml = read_corpus("docspecs_schema.yaml");
  DocSpecsSchema *schema = NULL;
  char *serr = NULL;
  if (!docspecs_schema_from_yaml_text(yaml, &schema, &serr)) {
    fprintf(stderr, "docspecs schema: %s\n", serr ? serr : "(no message)");
    exit(2);
  }
  free(yaml);
  check(c, "docspecs.schemaWarnings", schema->warnings.len == 0, "");
  char *root_id = docspecs_schema_root_section_id(schema);
  check(c, "docspecs.rootSectionId", strcmp(root_id, "D00") == 0, root_id);
  free(root_id);

  DocSpecsValidator val = docspecs_validator_new(schema);
  /* A case with `tomSpecs: true` is read as a TomSpecs rendition (the
   * reading notation's TomSpecs-only rules). */
  DocSpecsValidator tom_val = docspecs_validator_new_with(schema, 1);
  SomJson *cases = read_json("docspecs_cases.json");
  int covered[DOCSPECS_ALL_RULES_COUNT] = {0};
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *cc = som_json_array_at(cases, i);
    const char *name = som_json_str_or(cc, "name");

    DocSpecsViolationList got_list;
    docspecs_violation_list_init(&got_list);
    int tom_specs = 0;
    som_json_as_bool(som_json_get(cc, "tomSpecs"), &tom_specs);
    docspecs_validator_validate_markdown(tom_specs ? &tom_val : &val,
                                         som_json_str_or(cc, "markdown"),
                                         &got_list);
    /* "rule|sectionId|line" joined by '/' — one string per side, so a length
     * mismatch is as visible as a value mismatch. */
    SomBuf got;
    som_buf_init(&got);
    for (size_t k = 0; k < got_list.len; k++) {
      if (k > 0)
        som_buf_putc(&got, '/');
      char *line = som_format_i64(got_list.items[k].line);
      som_buf_puts(&got, got_list.items[k].rule);
      som_buf_putc(&got, '|');
      som_buf_puts(&got, got_list.items[k].section_id);
      som_buf_putc(&got, '|');
      som_buf_puts(&got, line);
      free(line);
    }
    char *got_s = som_buf_take(&got);
    docspecs_violation_list_free(&got_list);

    SomBuf want;
    som_buf_init(&want);
    const SomJson *warr = som_json_get(cc, "violations");
    size_t wlen = som_json_array_len(warr);
    for (size_t k = 0; k < wlen; k++) {
      const SomJson *wv = som_json_array_at(warr, k);
      const char *rule = som_json_str_or(wv, "rule");
      for (size_t r = 0; r < DOCSPECS_ALL_RULES_COUNT; r++) {
        if (strcmp(rule, DOCSPECS_ALL_RULES[r]) == 0)
          covered[r] = 1;
      }
      long long line_no = 0;
      som_json_as_i64(som_json_get(wv, "line"), &line_no);
      char *line = som_format_i64(line_no);
      if (k > 0)
        som_buf_putc(&want, '/');
      som_buf_puts(&want, rule);
      som_buf_putc(&want, '|');
      som_buf_puts(&want, som_json_str_or(wv, "sectionId"));
      som_buf_putc(&want, '|');
      som_buf_puts(&want, line);
      free(line);
    }
    char *want_s = som_buf_take(&want);

    char tag[512], detail[4096];
    snprintf(tag, sizeof(tag), "docspecs[%s]", name);
    snprintf(detail, sizeof(detail), "%s != %s", got_s, want_s);
    check(c, tag, strcmp(got_s, want_s) == 0, detail);
    free(got_s);
    free(want_s);
  }

  /* The embedded rules are covered by the embedded cases (test_embedded). */
  SomBuf uncovered;
  som_buf_init(&uncovered);
  for (size_t r = 0; r < DOCSPECS_ALL_RULES_COUNT; r++) {
    if (covered[r] || strncmp(DOCSPECS_ALL_RULES[r], "embedded", 8) == 0)
      continue;
    if (uncovered.len > 0)
      som_buf_putc(&uncovered, ',');
    som_buf_puts(&uncovered, DOCSPECS_ALL_RULES[r]);
  }
  char *uncovered_s = som_buf_take(&uncovered);
  char cov_detail[1024];
  snprintf(cov_detail, sizeof(cov_detail), "uncovered: %s", uncovered_s);
  check(c, "docspecs.ruleCoverage", uncovered_s[0] == '\0', cov_detail);
  free(uncovered_s);

  som_json_free(cases);
  docspecs_schema_free(schema);
}

/* The embedded-sections tier (`embedded_cases.json`; SOM §11.3 rule 7, the
 * DocSpecs specification's *Embedded YAML*), replayed as the Dart runner
 * `embedded_case_runner.dart` does for the kinds this runtime implements:
 * `parse` (the YAML read: value, errors, comment line, node lines), `check`
 * (spec_check_embedded_yaml's findings), `resolve` (the schema lookup),
 * `docspecs` (the embedded findings of a DocSpecs validation against the
 * file's `docspecsSchema`) and `docspecsSchema` (the `content:` refusals).
 * Every case's resolver reads the case's `overrideDirs` (else the file's)
 * and paths from the file's `baseDir`, both relative to the corpus; this
 * runtime ships no bundled schema copies, so a case that needs them is
 * skipped and says so, as is every case of the SOM embedded API (writing,
 * setEmbedded, bindings), which this runtime does not implement. A finding's
 * message is compared unless the YAML reader words it (`embeddedParse` with
 * the parser prefix; `null` in the corpus). */

#define EMBEDDED_BUNDLED_PREFIX                                                \
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/"

/* Rules covered by the embedded cases replayed (DocSpecs rule names). */
static int g_embedded_covered[DOCSPECS_ALL_RULES_COUNT];

static int embedded_rule_index(const char *rule) {
  for (size_t r = 0; r < DOCSPECS_ALL_RULES_COUNT; r++) {
    if (strcmp(rule, DOCSPECS_ALL_RULES[r]) == 0)
      return (int)r;
  }
  return -1;
}

static int embedded_is_rule(const char *rule) {
  return strncmp(rule, "embedded", 8) == 0;
}

static SpecSchemaResolver *embedded_resolver(const SomJson *file,
                                             const SomJson *kase) {
  const SomJson *dirs = som_json_get(kase, "overrideDirs");
  if (dirs == NULL || dirs->type != SOM_JSON_ARRAY)
    dirs = som_json_get(file, "overrideDirs");
  size_t n = som_json_array_len(dirs);
  char **paths = calloc(n + 1, sizeof(char *));
  for (size_t i = 0; i < n; i++) {
    const char *d = som_json_as_str(som_json_array_at(dirs, i));
    size_t len = strlen(g_corpus_dir) + strlen(d != NULL ? d : "") + 2;
    paths[i] = malloc(len);
    snprintf(paths[i], len, "%s/%s", g_corpus_dir, d != NULL ? d : "");
  }
  const char *base = som_json_str_or(file, "baseDir");
  char base_dir[4608];
  if (base[0] == '\0' || strcmp(base, ".") == 0)
    snprintf(base_dir, sizeof(base_dir), "%s", g_corpus_dir);
  else
    snprintf(base_dir, sizeof(base_dir), "%s/%s", g_corpus_dir, base);
  SpecSchemaResolver *r = spec_schema_resolver_new((const char *const *)paths,
                                                   n, base_dir, NULL, NULL, 0);
  for (size_t i = 0; i < n; i++)
    free(paths[i]);
  free(paths);
  return r;
}

/* Whether `schema` is a `$id` only the bundled copies hold. */
static int embedded_needs_bundled(SpecSchemaResolver *r, const char *schema) {
  return strncmp(schema, EMBEDDED_BUNDLED_PREFIX,
                 strlen(EMBEDDED_BUNDLED_PREFIX)) == 0 &&
         spec_schema_resolver_resolve(r, schema) == NULL;
}

static void embedded_content(const SomJson *json, SpecEmbeddedContent *out) {
  spec_embedded_content_init(
      out, som_json_str_or(json, "mediaType"), som_json_str_or(json, "schema"),
      som_json_str_or(json, "shape"), som_json_str_or(json, "itemKey"));
}

/* A corpus line: a number, or 0 for null. */
static long long embedded_line(const SomJson *v) {
  long long n = 0;
  som_json_as_i64(v, &n);
  return n;
}

/* A message as the corpus writes it: "" for one the YAML reader words. */
static const char *embedded_message(const char *message) {
  return strncmp(message, SPEC_EMBEDDED_PARSER_PREFIX,
                 strlen(SPEC_EMBEDDED_PARSER_PREFIX)) == 0
             ? ""
             : message;
}

/* `rule|line|message` and, with `with_warning`, `|sectionId|warning`. */
static void embedded_put_finding(SomBuf *b, const char *code, long long line,
                                 const char *message) {
  if (b->len > 0)
    som_buf_puts(b, " // ");
  som_buf_puts(b, code);
  som_buf_putc(b, '|');
  som_buf_puti(b, line);
  som_buf_putc(b, '|');
  som_buf_puts(b, message);
}

static void embedded_case_parse(Checker *c, const char *tag,
                                const SomJson *kase) {
  SpecEmbeddedParse p;
  spec_embedded_parse_yaml(som_json_str_or(kase, "text"), &p);
  const SomJson *expect = som_json_get(kase, "expect");
  int ok = p.errors_len == 0;
  int want_ok = som_json_bool_or(expect, "ok");
  SomBuf got, want;
  som_buf_init(&got);
  som_buf_init(&want);
  som_buf_puts(&got, ok ? "ok" : "failed");
  som_buf_puts(&want, want_ok ? "ok" : "failed");
  if (ok) {
    char *v = spec_json_encode(p.value);
    som_buf_puts(&got, " value=");
    som_buf_puts(&got, v);
    free(v);
  } else {
    som_buf_puts(&got, " errors=");
    for (size_t i = 0; i < p.errors_len; i++) {
      if (i > 0)
        som_buf_putc(&got, ',');
      som_buf_puti(&got, p.errors[i].line);
    }
  }
  if (want_ok) {
    char *v = spec_json_encode(som_json_get(expect, "value"));
    som_buf_puts(&want, " value=");
    som_buf_puts(&want, v);
    free(v);
  } else {
    som_buf_puts(&want, " errors=");
    const SomJson *errors = som_json_get(expect, "errors");
    for (size_t i = 0; i < som_json_array_len(errors); i++) {
      if (i > 0)
        som_buf_putc(&want, ',');
      som_buf_puti(&want, embedded_line(som_json_array_at(errors, i)));
    }
  }
  som_buf_puts(&got, " comment=");
  som_buf_puti(&got, p.comment_line);
  som_buf_puts(&want, " comment=");
  som_buf_puti(&want, embedded_line(som_json_get(expect, "commentLine")));
  if (som_json_bool_or(kase, "lines") && ok) {
    /* the node lines, in the corpus's order */
    const SomJson *lines = som_json_get(expect, "lines");
    size_t n = lines != NULL && lines->type == SOM_JSON_OBJECT
                   ? lines->as.object.len
                   : 0;
    som_buf_puts(&got, " lines=");
    som_buf_puts(&want, " lines=");
    for (size_t i = 0; i < n; i++) {
      const char *pointer = lines->as.object.members[i].key;
      long long line = 0;
      for (size_t k = 0; k < p.lines_len; k++) {
        if (strcmp(p.lines[k].pointer, pointer) == 0)
          line = p.lines[k].line;
      }
      som_buf_puts(&got, pointer);
      som_buf_putc(&got, '=');
      som_buf_puti(&got, line);
      som_buf_putc(&got, ';');
      som_buf_puts(&want, pointer);
      som_buf_putc(&want, '=');
      som_buf_puti(&want, embedded_line(lines->as.object.members[i].value));
      som_buf_putc(&want, ';');
    }
    som_buf_puts(&got, " count=");
    som_buf_puti(&got, (long long)p.lines_len);
    som_buf_puts(&want, " count=");
    som_buf_puti(&want, (long long)n);
  }
  char *g = som_buf_take(&got), *w = som_buf_take(&want);
  char detail[4096];
  snprintf(detail, sizeof(detail), "%s != %s", g, w);
  check(c, tag, strcmp(g, w) == 0, detail);
  free(g);
  free(w);
  spec_embedded_parse_free(&p);
}

static void embedded_case_check(Checker *c, const char *tag,
                                const SomJson *kase, SpecSchemaResolver *r) {
  SpecEmbeddedContent content;
  embedded_content(som_json_get(kase, "content"), &content);
  long long first_line = 1;
  som_json_as_i64(som_json_get(kase, "firstLine"), &first_line);
  SpecEmbeddedFindingList findings;
  spec_embedded_finding_list_init(&findings);
  spec_check_embedded_yaml(som_json_str_or(kase, "text"), &content, r,
                           som_json_str_or(kase, "sectionId"), (int)first_line,
                           &findings);
  SomBuf got, want;
  som_buf_init(&got);
  som_buf_init(&want);
  for (size_t i = 0; i < findings.len; i++) {
    embedded_put_finding(&got, findings.items[i].code, findings.items[i].line,
                         embedded_message(findings.items[i].message));
  }
  const SomJson *expected =
      som_json_get(som_json_get(kase, "expect"), "findings");
  for (size_t i = 0; i < som_json_array_len(expected); i++) {
    const SomJson *f = som_json_array_at(expected, i);
    embedded_put_finding(&want, som_json_str_or(f, "code"),
                         embedded_line(som_json_get(f, "line")),
                         som_json_str_or(f, "message"));
  }
  char *g = som_buf_take(&got), *w = som_buf_take(&want);
  char detail[4096];
  snprintf(detail, sizeof(detail), "%s != %s", g, w);
  check(c, tag, strcmp(g, w) == 0, detail);
  free(g);
  free(w);
  spec_embedded_finding_list_free(&findings);
  spec_embedded_content_free(&content);
}

static void embedded_case_docspecs(Checker *c, const char *tag,
                                   const SomJson *kase,
                                   const DocSpecsSchema *schema,
                                   SpecSchemaResolver *r) {
  DocSpecsValidator val = docspecs_validator_new_with_schemas(schema, 0, r);
  DocSpecsViolationList list;
  docspecs_violation_list_init(&list);
  docspecs_validator_validate_markdown(&val, som_json_str_or(kase, "markdown"),
                                       &list);
  SomBuf got, want;
  som_buf_init(&got);
  som_buf_init(&want);
  for (size_t i = 0; i < list.len; i++) {
    const DocSpecsViolation *v = &list.items[i];
    if (!embedded_is_rule(v->rule))
      continue;
    embedded_put_finding(&got, v->rule, v->line, embedded_message(v->message));
    som_buf_putc(&got, '|');
    som_buf_puts(&got, v->section_id);
    som_buf_puts(&got, strcmp(v->rule, DOCSPECS_RULE_EMBEDDED_COMMENTS) == 0
                           ? "|warning"
                           : "|error");
  }
  const SomJson *expected =
      som_json_get(som_json_get(kase, "expect"), "violations");
  for (size_t i = 0; i < som_json_array_len(expected); i++) {
    const SomJson *v = som_json_array_at(expected, i);
    const char *rule = som_json_str_or(v, "rule");
    embedded_put_finding(&want, rule, embedded_line(som_json_get(v, "line")),
                         som_json_str_or(v, "message"));
    som_buf_putc(&want, '|');
    som_buf_puts(&want, som_json_str_or(v, "sectionId"));
    som_buf_puts(&want, som_json_bool_or(v, "warning") ? "|warning" : "|error");
    int r_index = embedded_rule_index(rule);
    if (r_index >= 0)
      g_embedded_covered[r_index] = 1;
  }
  char *g = som_buf_take(&got), *w = som_buf_take(&want);
  char detail[4096];
  snprintf(detail, sizeof(detail), "%s != %s", g, w);
  check(c, tag, strcmp(g, w) == 0, detail);
  free(g);
  free(w);
  docspecs_violation_list_free(&list);
}

static void embedded_case_docspecs_schema(Checker *c, const char *tag,
                                          const SomJson *kase) {
  DocSpecsSchema *schema = NULL;
  char *err = NULL;
  int ok = docspecs_schema_from_yaml_text(som_json_str_or(kase, "schema"),
                                          &schema, &err);
  const char *got = ok ? "" : (err != NULL ? err : "(no message)");
  const char *want = som_json_str_or(som_json_get(kase, "expect"), "error");
  char detail[4096];
  snprintf(detail, sizeof(detail), "'%s' != '%s'", got, want);
  check(c, tag, strcmp(got, want) == 0, detail);
  free(err);
  docspecs_schema_free(schema);
}

static void embedded_case_resolve(Checker *c, const char *tag,
                                  const SomJson *kase, SpecSchemaResolver *r) {
  const SpecResolvedSchema *found =
      spec_schema_resolver_resolve(r, som_json_str_or(kase, "schema"));
  const SomJson *expect = som_json_get(kase, "expect");
  SomBuf got, want;
  som_buf_init(&got);
  som_buf_init(&want);
  if (found == NULL) {
    som_buf_puts(&got, "not found");
  } else {
    som_buf_puts(&got, found->source);
    if (strncmp(found->uri, "file:", 5) != 0) {
      som_buf_puts(&got, " uri=");
      som_buf_puts(&got, found->uri);
    }
  }
  if (!som_json_bool_or(expect, "found")) {
    som_buf_puts(&want, "not found");
  } else {
    som_buf_puts(&want, som_json_str_or(expect, "source"));
    if (som_json_get(expect, "uri") != NULL) {
      som_buf_puts(&want, " uri=");
      som_buf_puts(&want, som_json_str_or(expect, "uri"));
    }
  }
  /* the file, relative to the corpus: the found file ends with it */
  const char *want_file = som_json_str_or(expect, "file");
  int file_ok = 1;
  if (found != NULL && want_file[0] != '\0') {
    size_t fl = strlen(found->file), wl = strlen(want_file);
    file_ok = fl > wl && strcmp(found->file + fl - wl, want_file) == 0 &&
              found->file[fl - wl - 1] == '/';
  }
  char *g = som_buf_take(&got), *w = som_buf_take(&want);
  char detail[4096];
  snprintf(detail, sizeof(detail), "%s != %s (file %s, want %s)", g, w,
           found != NULL && found->file != NULL ? found->file : "-", want_file);
  check(c, tag, strcmp(g, w) == 0 && file_ok, detail);
  free(g);
  free(w);
}

static void test_embedded(Checker *c) {
  SomJson *file = read_json("embedded_cases.json");
  DocSpecsSchema *schema = NULL;
  char *serr = NULL;
  if (!docspecs_schema_from_yaml_text(som_json_str_or(file, "docspecsSchema"),
                                      &schema, &serr)) {
    fprintf(stderr, "embedded docspecs schema: %s\n",
            serr ? serr : "(no message)");
    exit(2);
  }
  const SomJson *cases = som_json_get(file, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "embedded.cases", n > 0, "no cases in embedded_cases.json");
  size_t run = 0, skipped = 0;
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    const char *kind = som_json_str_or(kase, "kind");
    char tag[512];
    snprintf(tag, sizeof(tag), "embedded[%s]", name);
    SpecSchemaResolver *r = embedded_resolver(file, kase);
    const char *skip = NULL;
    if (strcmp(kind, "check") == 0) {
      if (embedded_needs_bundled(
              r, som_json_str_or(som_json_get(kase, "content"), "schema")))
        skip = "bundled schema copies: 14_rcy2";
    } else if (strcmp(kind, "resolve") == 0) {
      if (strcmp(som_json_str_or(som_json_get(kase, "expect"), "source"),
                 "bundled") == 0)
        skip = "bundled schema copies: 14_rcy2";
    } else if (strcmp(kind, "docspecs") == 0) {
      const char *markdown = som_json_str_or(kase, "markdown");
      for (size_t t = 0; t < schema->section_types_len && skip == NULL; t++) {
        const DocSpecsSectionType *st = &schema->section_types[t];
        if (st->content == NULL ||
            !embedded_needs_bundled(r, st->content->schema))
          continue;
        char anchor[512];
        snprintf(anchor, sizeof(anchor), "<!--[%s", st->prefix);
        if (strstr(markdown, anchor) != NULL)
          skip = "bundled schema copies: 14_rcy2";
      }
    } else if (strcmp(kind, "parse") != 0 &&
               strcmp(kind, "docspecsSchema") != 0) {
      skip = "SOM embedded API: 14_rcy2";
    }
    if (skip != NULL) {
      printf("  skip %s (%s): %s\n", tag, kind, skip);
      skipped++;
    } else {
      run++;
      if (strcmp(kind, "parse") == 0)
        embedded_case_parse(c, tag, kase);
      else if (strcmp(kind, "check") == 0)
        embedded_case_check(c, tag, kase, r);
      else if (strcmp(kind, "docspecs") == 0)
        embedded_case_docspecs(c, tag, kase, schema, r);
      else if (strcmp(kind, "docspecsSchema") == 0)
        embedded_case_docspecs_schema(c, tag, kase);
      else
        embedded_case_resolve(c, tag, kase, r);
    }
    spec_schema_resolver_free(r);
  }
  printf("  embedded cases: %zu replayed, %zu skipped\n", run, skipped);

  /* every embedded rule is reached by a replayed docspecs case */
  SomBuf uncovered;
  som_buf_init(&uncovered);
  for (size_t r = 0; r < DOCSPECS_ALL_RULES_COUNT; r++) {
    if (!embedded_is_rule(DOCSPECS_ALL_RULES[r]) || g_embedded_covered[r])
      continue;
    if (uncovered.len > 0)
      som_buf_putc(&uncovered, ',');
    som_buf_puts(&uncovered, DOCSPECS_ALL_RULES[r]);
  }
  char *uncovered_s = som_buf_take(&uncovered);
  char detail[1024];
  snprintf(detail, sizeof(detail), "uncovered: %s", uncovered_s);
  check(c, "embedded.ruleCoverage", uncovered_s[0] == '\0', detail);
  free(uncovered_s);

  docspecs_schema_free(schema);
  som_json_free(file);
}

/* docspecs_path_cases.json, run like the Dart reference: for each case the
 * document loaded from `state` renders with a heading map equal to
 * `headingPaths`, and `validate_spec_document` against the table's schema
 * yields `violations` ({rule, line, sectionId, path}) in order. */
static void test_docspecs_path(Checker *c, const SpecModel *model) {
  SomJson *table = read_json("docspecs_path_cases.json");
  DocSpecsSchema *schema = NULL;
  char *serr = NULL;
  if (!docspecs_schema_from_yaml_text(som_json_str_or(table, "schema"), &schema,
                                      &serr)) {
    fprintf(stderr, "docspecs path schema: %s\n", serr ? serr : "(no message)");
    exit(2);
  }
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "docspecsPath.cases", n > 0, "no cases in docspecs_path_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    const char *root_type = som_json_str_or(kase, "rootType");
    DocumentJson state;
    document_json_from_json(som_json_get(kase, "state"), &state);
    SpecDocument doc;
    doc_from_state(&doc, &state);
    document_json_free(&state);

    /* Heading map: "line=path" joined by '/', in ascending line order. */
    char tag[512];
    snprintf(tag, sizeof(tag), "docspecsPath[%s].headingPaths", name);
    SpecMarkdownRendition r;
    char *err = NULL;
    if (!spec_document_to_markdown_with_map(&doc, model, root_type, &r, &err)) {
      check(c, tag, 0, err != NULL ? err : "render failed");
      free(err);
      spec_document_free(&doc);
      continue;
    }
    SomBuf got;
    som_buf_init(&got);
    for (size_t k = 0; k < r.headings_len; k++) {
      if (k > 0)
        som_buf_putc(&got, '/');
      som_buf_puti(&got, r.headings[k].line);
      som_buf_putc(&got, '=');
      som_buf_puts(&got, r.headings[k].path);
    }
    spec_markdown_rendition_free(&r);
    char *got_s = som_buf_take(&got);
    SomBuf want;
    som_buf_init(&want);
    const SomJson *hp = som_json_get(kase, "headingPaths");
    size_t hn =
        hp != NULL && hp->type == SOM_JSON_OBJECT ? hp->as.object.len : 0;
    /* JSON object keys are decimal line numbers; order them numerically. */
    long long prev = 0;
    for (size_t k = 0; k < hn; k++) {
      long long best = -1;
      size_t best_i = 0;
      for (size_t m = 0; m < hn; m++) {
        long long ln = atoll(hp->as.object.members[m].key);
        if (ln > prev && (best < 0 || ln < best)) {
          best = ln;
          best_i = m;
        }
      }
      if (best < 0)
        break;
      if (k > 0)
        som_buf_putc(&want, '/');
      som_buf_puti(&want, best);
      som_buf_putc(&want, '=');
      const char *pv = som_json_as_str(hp->as.object.members[best_i].value);
      som_buf_puts(&want, pv != NULL ? pv : "");
      prev = best;
    }
    char *want_s = som_buf_take(&want);
    char detail[4096];
    snprintf(detail, sizeof(detail), "%s != %s", got_s, want_s);
    check(c, tag, strcmp(got_s, want_s) == 0, detail);
    free(got_s);
    free(want_s);

    /* Violations: "rule|line|sectionId|path" joined by '/'. */
    snprintf(tag, sizeof(tag), "docspecsPath[%s].violations", name);
    DocSpecsViolationList vl;
    docspecs_violation_list_init(&vl);
    if (!validate_spec_document(model, &doc, schema, root_type, &vl, &err)) {
      check(c, tag, 0, err != NULL ? err : "validate failed");
      free(err);
      docspecs_violation_list_free(&vl);
      spec_document_free(&doc);
      continue;
    }
    som_buf_init(&got);
    for (size_t k = 0; k < vl.len; k++) {
      if (k > 0)
        som_buf_putc(&got, '/');
      som_buf_puts(&got, vl.items[k].rule);
      som_buf_putc(&got, '|');
      som_buf_puti(&got, vl.items[k].line);
      som_buf_putc(&got, '|');
      som_buf_puts(&got, vl.items[k].section_id);
      som_buf_putc(&got, '|');
      som_buf_puts(&got, vl.items[k].path);
    }
    docspecs_violation_list_free(&vl);
    got_s = som_buf_take(&got);
    som_buf_init(&want);
    const SomJson *warr = som_json_get(kase, "violations");
    size_t wn = som_json_array_len(warr);
    for (size_t k = 0; k < wn; k++) {
      const SomJson *wv = som_json_array_at(warr, k);
      long long line_no = 0;
      som_json_as_i64(som_json_get(wv, "line"), &line_no);
      if (k > 0)
        som_buf_putc(&want, '/');
      som_buf_puts(&want, som_json_str_or(wv, "rule"));
      som_buf_putc(&want, '|');
      som_buf_puti(&want, line_no);
      som_buf_putc(&want, '|');
      som_buf_puts(&want, som_json_str_or(wv, "sectionId"));
      som_buf_putc(&want, '|');
      som_buf_puts(&want, som_json_str_or(wv, "path"));
    }
    want_s = som_buf_take(&want);
    snprintf(detail, sizeof(detail), "%s != %s", got_s, want_s);
    check(c, tag, strcmp(got_s, want_s) == 0, detail);
    free(got_s);
    free(want_s);
    spec_document_free(&doc);
  }
  docspecs_schema_free(schema);
  som_json_free(table);
}

/* docspecs_replace_cases.json, run like the Dart reference's
 * `_runDocSpecsReplaceCase`: the error flag must match; for a success the
 * resulting text must equal the expected text exactly. */
static void test_docspecs_replace(Checker *c) {
  SomJson *table = read_json("docspecs_replace_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    char *got = NULL;
    char *err = NULL;
    int refused = docspecs_replace_section_body(
                      som_json_str_or(kase, "markdown"),
                      som_json_str_or(kase, "sectionId"),
                      som_json_str_or(kase, "body"), &got, &err) != 0;
    const SomJson *expect = som_json_get(kase, "expect");
    int want_error = som_json_bool_or(expect, "error") != 0;
    char label[512];
    snprintf(label, sizeof(label), "docspecsReplace[%s]", name);
    if (refused != want_error) {
      char detail[1024];
      snprintf(detail, sizeof(detail), "error got %d want %d%s%s", refused,
               want_error, err != NULL ? ": " : "", err != NULL ? err : "");
      check(c, label, 0, detail);
    } else if (!want_error) {
      const char *want = som_json_str_or(expect, "text");
      char *d = byte_diff(label, got, want);
      check(c, label, strcmp(got, want) == 0, d);
      free(d);
    } else {
      check(c, label, 1, "");
    }
    free(got);
    free(err);
  }
  som_json_free(table);
}

/* ---- the query surfaces (llm_and_d4rt_tools.md §5–6, SOM §9/§15) -------- */

/* The fixture document every query/creation group starts from — the same one
 * the Dart reference's `_buildDocument()` produces, which is exactly what
 * `state.json` records (list sequence counters included), so re-loading it is a
 * genuinely fresh build and not a replay of an earlier group's mutations.
 * `spec_document_load_json` copies, so the JSON behind it is released here. */
static void fresh_document(SpecDocument *doc) {
  SomJson *sj = read_json("state.json");
  DocumentJson state;
  document_json_from_json(sj, &state);
  doc_from_state(doc, &state);
  document_json_free(&state);
  som_json_free(sj);
}

/* Null and the empty string are different answers here — an absent headline is
 * not a blank one — so they must not both render as "". This port spells the
 * other ports' `null` as `""`, so the marker stands in for both. */
static const char *const K_NULL_TEXT = "<null>";

static const char *opt_text(const char *v) {
  return (v == NULL || v[0] == '\0') ? K_NULL_TEXT : v;
}

static const char *json_opt_text(const SomJson *v) {
  const char *s = som_json_as_str(v);
  return s == NULL ? K_NULL_TEXT : s;
}

/* `start-end,start-end, …` — one string per side, so an extra, missing or
 * reordered span is as visible as a wrong offset. Owned result. */
static char *spans_text(const SpecMatchSpanList *spans) {
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < spans->len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    char *s = som_format_i64(spans->items[i].start);
    char *e = som_format_i64(spans->items[i].end);
    som_buf_puts(&b, s);
    som_buf_putc(&b, '-');
    som_buf_puts(&b, e);
    free(s);
    free(e);
  }
  return som_buf_take(&b);
}

/* The corpus writes spans as `[[start, end], …]`. */
static char *json_spans_text(const SomJson *arr) {
  SomBuf b;
  som_buf_init(&b);
  size_t n = som_json_array_len(arr);
  for (size_t i = 0; i < n; i++) {
    const SomJson *pair = som_json_array_at(arr, i);
    long long s = -1, e = -1;
    som_json_as_i64(som_json_array_at(pair, 0), &s);
    som_json_as_i64(som_json_array_at(pair, 1), &e);
    if (i > 0)
      som_buf_putc(&b, ',');
    char *ss = som_format_i64(s);
    char *es = som_format_i64(e);
    som_buf_puts(&b, ss);
    som_buf_putc(&b, '-');
    som_buf_puts(&b, es);
    free(ss);
    free(es);
  }
  return som_buf_take(&b);
}

/* SOM §9's portable pattern subset: every match case's spans, and every
 * rejection case's refusal to compile at all. `regex: false` exercises the
 * literal constructor, where `.` `*` `[` are plain characters. */
static void test_text_pattern(Checker *c) {
  SomJson *cases = read_json("pattern_cases.json");
  size_t n = som_json_array_len(cases);
  size_t match_cases = 0, rejection_cases = 0, literal_cases = 0;

  for (size_t i = 0; i < n; i++) {
    const SomJson *k = som_json_array_at(cases, i);
    const char *source = som_json_str_or(k, "pattern");
    int regex = som_json_bool_or(k, "regex");
    int case_insensitive = som_json_bool_or(k, "caseInsensitive");
    char *shown = som_json_encode_str(source);
    char tag[1024];
    snprintf(tag, sizeof(tag), "pattern[%zu] %s", i, shown);
    free(shown);

    SomPatternError perr;
    som_pattern_error_init(&perr);
    SomTextPattern pattern;

    if (som_json_bool_or(k, "error")) {
      rejection_cases++;
      /* A malformed pattern must fail *at compile*, not match nothing later. */
      char t[1100];
      snprintf(t, sizeof(t), "%s.rejected", tag);
      if (spec_text_pattern_compile(&pattern, source, case_insensitive,
                                    &perr)) {
        check(c, t, 0, "compiled without error");
        spec_text_pattern_free(&pattern);
      } else {
        check(c, t, perr.pattern != NULL && strcmp(perr.pattern, source) == 0,
              perr.pattern != NULL ? perr.pattern : "(no pattern)");
      }
      som_pattern_error_free(&perr);
      continue;
    }

    match_cases++;
    if (regex) {
      char t[1100];
      snprintf(t, sizeof(t), "%s.compiles", tag);
      if (!spec_text_pattern_compile(&pattern, source, case_insensitive,
                                     &perr)) {
        check(c, t, 0, perr.message != NULL ? perr.message : "(no message)");
        som_pattern_error_free(&perr);
        continue;
      }
    } else {
      literal_cases++;
      spec_text_pattern_literal(&pattern, source, case_insensitive);
    }
    som_pattern_error_free(&perr);

    const char *text = som_json_str_or(k, "text");
    SpecMatchSpanList spans;
    spec_match_span_list_init(&spans);
    spec_text_pattern_all_matches(&pattern, text, &spans);
    char *got = spans_text(&spans);
    char *want = json_spans_text(som_json_get(k, "spans"));
    char t[1100], detail[2048];
    snprintf(t, sizeof(t), "%s.spans", tag);
    snprintf(detail, sizeof(detail), "%s != %s", got, want);
    check(c, t, strcmp(got, want) == 0, detail);
    snprintf(t, sizeof(t), "%s.hasMatch", tag);
    check(c, t,
          spec_text_pattern_has_match(&pattern, text) == (want[0] != '\0'), "");
    free(got);
    free(want);
    spec_match_span_list_free(&spans);
    spec_text_pattern_free(&pattern);
  }

  /* A table of only-matches (or only-rejections) would leave half the contract
   * unexercised while still reporting green. */
  char detail[64];
  snprintf(detail, sizeof(detail), "%zu", match_cases);
  check(c, "pattern.hasMatchCases", match_cases > 0, detail);
  snprintf(detail, sizeof(detail), "%zu", rejection_cases);
  check(c, "pattern.hasRejectionCases", rejection_cases > 0, detail);
  snprintf(detail, sizeof(detail), "%zu", literal_cases);
  check(c, "pattern.hasLiteralCases", literal_cases > 0, detail);

  som_json_free(cases);
}

/* Decodes one corpus query. An **absent** key leaves the dimension unset — it
 * must never become a default that happens to match, which is why every string
 * dimension is read through `som_json_as_str(som_json_get(...))` (NULL when
 * absent) rather than through `som_json_str_or` (which would yield `""`, a
 * meaningful "set to empty").
 *
 * The query *borrows*: its strings point into the parsed corpus JSON and its
 * `kinds` at the caller-owned `*kinds` (always initialised, so the caller frees
 * it unconditionally). Both must outlive every cursor built from `*out`. */
static void query_from_json(const SomJson *q, SpecQuery *out,
                            SomStrList *kinds) {
  spec_query_init(out);
  som_strlist_init(kinds);
  if (q == NULL) {
    return;
  }
  out->text = som_json_as_str(som_json_get(q, "text"));
  out->regex = som_json_bool_or(q, "regex");
  out->case_insensitive = som_json_bool_or(q, "caseInsensitive");
  const SomJson *ks = som_json_get(q, "kinds");
  if (ks != NULL && ks->type == SOM_JSON_ARRAY) {
    json_str_list(ks, kinds);
    out->kinds = kinds;
  }
  out->class_name = som_json_as_str(som_json_get(q, "className"));
  out->section_id_exact = som_json_as_str(som_json_get(q, "sectionIdExact"));
  out->section_id_prefix = som_json_as_str(som_json_get(q, "sectionIdPrefix"));
  out->path_glob = som_json_as_str(som_json_get(q, "pathGlob"));
  out->maps_to = som_json_as_str(som_json_get(q, "mapsTo"));
  out->detailed_in = som_json_as_str(som_json_get(q, "detailedIn"));
  const char *state = som_json_as_str(som_json_get(q, "state"));
  if (state != NULL) {
    if (!spec_state_filter_parse(state, &out->state)) {
      fprintf(stderr, "corpus query: unknown state filter \"%s\"\n", state);
      exit(2);
    }
    out->has_state = 1;
  }
}

/* One match rendered as a single line, so an extra/missing/reordered match is
 * as visible as a wrong field. Owned result. */
static char *match_text(const SpecQueryMatch *m) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, m->path);
  som_buf_putc(&b, '|');
  som_buf_puts(&b, m->kind);
  som_buf_putc(&b, '|');
  som_buf_puts(&b, opt_text(m->class_id));
  som_buf_putc(&b, '|');
  som_buf_puts(&b, opt_text(m->headline));
  som_buf_putc(&b, '|');
  som_buf_puts(&b, opt_text(m->snippet));
  som_buf_putc(&b, '|');
  char *sp = spans_text(&m->spans);
  som_buf_puts(&b, sp);
  free(sp);
  return som_buf_take(&b);
}

static char *json_match_text(const SomJson *m) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, som_json_str_or(m, "path"));
  som_buf_putc(&b, '|');
  som_buf_puts(&b, som_json_str_or(m, "kind"));
  som_buf_putc(&b, '|');
  som_buf_puts(&b, json_opt_text(som_json_get(m, "classId")));
  som_buf_putc(&b, '|');
  som_buf_puts(&b, json_opt_text(som_json_get(m, "headline")));
  som_buf_putc(&b, '|');
  som_buf_puts(&b, json_opt_text(som_json_get(m, "snippet")));
  som_buf_putc(&b, '|');
  char *sp = json_spans_text(som_json_get(m, "spans"));
  som_buf_puts(&b, sp);
  free(sp);
  return som_buf_take(&b);
}

/* Drains `cur` into `out` (initialised by the callee) as one line per match. */
static void drain_match_lines(SpecQueryCursor *cur, SomStrList *out) {
  som_strlist_init(out);
  SpecQueryMatchList matches;
  spec_query_match_list_init(&matches);
  spec_query_cursor_to_list(cur, &matches);
  for (size_t i = 0; i < matches.len; i++) {
    char *line = match_text(&matches.items[i]);
    som_strlist_push_copy(out, line);
    free(line);
  }
  spec_query_match_list_free(&matches);
}

/* The AND-combined query surface: every dimension, alone and in combination,
 * replayed against a freshly-built fixture. Match **order** is part of the
 * contract (document order), so the drained cursor is compared as an ordered
 * list. `count` is asserted separately on a second cursor: it must agree with
 * the number of committed matches while consuming nothing. */
static void test_query(Checker *c, const SpecModel *model) {
  SpecDocument doc;
  fresh_document(&doc);
  SpecQueryEngine engine = spec_query_engine_make(model, &doc);
  SomJson *cases = read_json("query_cases.json");
  size_t n = som_json_array_len(cases);

  for (size_t i = 0; i < n; i++) {
    const SomJson *k = som_json_array_at(cases, i);
    char tag[512];
    snprintf(tag, sizeof(tag), "query[%s]", som_json_str_or(k, "name"));

    SpecQuery q;
    SomStrList kinds;
    query_from_json(som_json_get(k, "query"), &q, &kinds);

    SomPatternError perr;
    som_pattern_error_init(&perr);
    SpecQueryCursor cur;
    if (!spec_query_engine_query(&engine, &q, &cur, &perr)) {
      check(c, tag, 0, perr.message != NULL ? perr.message : "pattern refused");
      som_pattern_error_free(&perr);
      som_strlist_free(&kinds);
      continue;
    }
    som_pattern_error_free(&perr);

    SomStrList got;
    drain_match_lines(&cur, &got);
    spec_query_cursor_free(&cur);

    SomStrList want;
    som_strlist_init(&want);
    const SomJson *arr = som_json_get(k, "matches");
    size_t wn = som_json_array_len(arr);
    for (size_t j = 0; j < wn; j++) {
      char *line = json_match_text(som_json_array_at(arr, j));
      som_strlist_push_copy(&want, line);
      free(line);
    }

    char *gj = som_strlist_join(&got, " ~ ");
    char *wj = som_strlist_join(&want, " ~ ");
    char detail[4096];
    snprintf(detail, sizeof(detail), "%s != %s", gj, wj);
    check(c, tag, strlist_eq(&got, &want), detail);
    free(gj);
    free(wj);

    /* A fresh cursor: count must see the same matches without consuming them.
     */
    if (spec_query_engine_query(&engine, &q, &cur, NULL)) {
      size_t cnt = spec_query_cursor_count(&cur);
      char ctag[544], cdetail[128];
      snprintf(ctag, sizeof(ctag), "%s.count", tag);
      snprintf(cdetail, sizeof(cdetail), "%zu != %zu", cnt, want.len);
      check(c, ctag, cnt == want.len, cdetail);
      spec_query_cursor_free(&cur);
    }

    som_strlist_free(&got);
    som_strlist_free(&want);
    som_strlist_free(&kinds);
  }

  som_json_free(cases);
  spec_document_free(&doc);
}

/* The tier-1 index source: the full project-nodes walk in document order. */
static void test_projection(Checker *c, const SpecModel *model) {
  SpecDocument doc;
  fresh_document(&doc);
  SpecQueryEngine engine = spec_query_engine_make(model, &doc);
  SomJson *cases = read_json("projection_cases.json");
  size_t n = som_json_array_len(cases);

  SpecNodeProjectionList got;
  spec_query_engine_project_nodes(&engine, &got);
  char cdetail[64];
  snprintf(cdetail, sizeof(cdetail), "%zu != %zu", got.len, n);
  check(c, "projection.count", got.len == n, cdetail);

  size_t limit = got.len < n ? got.len : n;
  for (size_t i = 0; i < limit; i++) {
    const SomJson *w = som_json_array_at(cases, i);
    const SpecNodeProjection *p = &got.items[i];
    char tag[640], t[704], detail[2048];
    snprintf(tag, sizeof(tag), "projection[%zu] %s", i, p->path);

    struct {
      const char *field;
      const char *got;
      const char *want;
    } strs[] = {
        {"path", p->path, som_json_str_or(w, "path")},
        {"kind", p->kind, som_json_str_or(w, "kind")},
        {"classId", opt_text(p->class_id),
         json_opt_text(som_json_get(w, "classId"))},
        {"sectionId", opt_text(p->section_id),
         json_opt_text(som_json_get(w, "sectionId"))},
        {"mapsTo", opt_text(p->maps_to),
         json_opt_text(som_json_get(w, "mapsTo"))},
        {"detailedIn", opt_text(p->detailed_in),
         json_opt_text(som_json_get(w, "detailedIn"))},
        {"headline", opt_text(p->headline),
         json_opt_text(som_json_get(w, "headline"))},
    };
    for (size_t f = 0; f < sizeof(strs) / sizeof(strs[0]); f++) {
      snprintf(t, sizeof(t), "%s.%s", tag, strs[f].field);
      snprintf(detail, sizeof(detail), "%s != %s", strs[f].got, strs[f].want);
      check(c, t, strcmp(strs[f].got, strs[f].want) == 0, detail);
    }

    SomStrList want_strings;
    json_str_list(som_json_get(w, "searchableStrings"), &want_strings);
    char *gj = som_strlist_join(&p->searchable_strings, " ~ ");
    char *wj = som_strlist_join(&want_strings, " ~ ");
    snprintf(t, sizeof(t), "%s.searchableStrings", tag);
    snprintf(detail, sizeof(detail), "%s != %s", gj, wj);
    check(c, t, strlist_eq(&p->searchable_strings, &want_strings), detail);
    free(gj);
    free(wj);
    som_strlist_free(&want_strings);

    snprintf(t, sizeof(t), "%s.hasValue", tag);
    check(c, t, p->has_value == som_json_bool_or(w, "hasValue"),
          p->has_value ? "true" : "false");
  }

  /* project-node must agree with the walk for every path it visited. */
  for (size_t i = 0; i < got.len; i++) {
    const SpecNodeProjection *p = &got.items[i];
    SpecNodeProjection one;
    int ok = spec_query_engine_project_node(&engine, p->path, &one);
    char tag[640];
    snprintf(tag, sizeof(tag), "projection.single %s", p->path);
    check(c, tag,
          ok && strcmp(one.kind, p->kind) == 0 &&
              strlist_eq(&one.searchable_strings, &p->searchable_strings),
          p->path);
    if (ok) {
      spec_node_projection_free(&one);
    }
  }

  spec_node_projection_list_free(&got);
  som_json_free(cases);
  spec_document_free(&doc);
}

/* Every value the fixture document stores — the `content` map plus each `forms`
 * section's fields — collected into one list to test membership against. Read
 * off `state.json` rather than off the loaded document so the extract is
 * checked against the corpus, not against the same code path that produced it.
 */
static void stored_values(const SomJson *state, SomStrList *out) {
  som_strlist_init(out);
  const SomJson *content = som_json_get(state, "content");
  if (content != NULL && content->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < content->as.object.len; i++) {
      const char *s = som_json_as_str(content->as.object.members[i].value);
      if (s != NULL) {
        som_strlist_push_copy(out, s);
      }
    }
  }
  const SomJson *forms = som_json_get(state, "forms");
  if (forms != NULL && forms->type == SOM_JSON_OBJECT) {
    for (size_t i = 0; i < forms->as.object.len; i++) {
      const SomJson *section = forms->as.object.members[i].value;
      if (section == NULL || section->type != SOM_JSON_OBJECT) {
        continue;
      }
      for (size_t f = 0; f < section->as.object.len; f++) {
        const char *s = som_json_as_str(section->as.object.members[f].value);
        if (s != NULL) {
          som_strlist_push_copy(out, s);
        }
      }
    }
  }
}

/* Whether any entry of any committed extract carries `value` verbatim. */
static int any_extract_emits(const SomJson *extracts, const char *value) {
  for (size_t i = 0; i < som_json_array_len(extracts); i++) {
    const SomJson *entries =
        som_json_get(som_json_array_at(extracts, i), "entries");
    for (size_t e = 0; e < som_json_array_len(entries); e++) {
      const char *got = som_json_str_or(som_json_array_at(entries, e), "value");
      if (strcmp(got, value) == 0) {
        return 1;
      }
    }
  }
  return 0;
}

/* Renders the `stepCases` shape of `catalog` as one line per fact — the steps
 * as read back, `steps_for` per area in catalogue order, then the same for
 * `legacy` (the catalogue with its `steps` key removed). Owned. */
static char *render_step_cases(const CodeSpecsAreaCatalog *catalog,
                               const CodeSpecsAreaCatalog *legacy) {
  SomBuf b;
  som_buf_init(&b);
  char num[64];
  for (size_t i = 0; i < catalog->steps_len; i++) {
    const CodeSpecsStep *s = &catalog->steps[i];
    char *codes = som_strlist_join(&s->area_codes, ",");
    snprintf(num, sizeof(num), "step %lld slice %lld | ", s->number, s->slice);
    som_buf_puts(&b, num);
    som_buf_puts(&b, s->title);
    som_buf_puts(&b, " | ");
    som_buf_puts(&b, s->placed_by);
    som_buf_puts(&b, " | ");
    som_buf_puts(&b, codes);
    som_buf_puts(&b, "\n");
    free(codes);
  }
  const CodeSpecsAreaCatalog *cats[2] = {catalog, legacy};
  for (size_t k = 0; k < 2; k++) {
    const CodeSpecsAreaCatalog *cat = cats[k];
    if (k == 1) {
      snprintf(num, sizeof(num), "legacy steps %zu areas %zu\n", cat->steps_len,
               cat->areas_len);
      som_buf_puts(&b, num);
    }
    for (size_t i = 0; i < cat->areas_len; i++) {
      const CodeSpecsStep **steps = NULL;
      size_t n = spec_codespecs_catalog_steps_for(cat, &cat->areas[i], &steps);
      som_buf_puts(&b, k == 0 ? "area " : "legacy area ");
      som_buf_puts(&b, cat->areas[i].code);
      som_buf_puts(&b, ":");
      for (size_t j = 0; j < n; j++) {
        snprintf(num, sizeof(num), " %lld", steps[j]->number);
        som_buf_puts(&b, num);
      }
      som_buf_puts(&b, "\n");
      free(steps);
    }
  }
  char *out = som_buf_take(&b);
  som_buf_free(&b);
  return out;
}

/* The committed `stepCases` rendered in `render_step_cases`'s shape. The
 * `stepsByArea` objects are walked in their own member order, which is the
 * catalogue's area order the Dart reference wrote them in. */
static char *render_want_step_cases(const SomJson *want) {
  SomBuf b;
  som_buf_init(&b);
  char num[64];
  const SomJson *steps = som_json_get(want, "steps");
  for (size_t i = 0; i < som_json_array_len(steps); i++) {
    const SomJson *s = som_json_array_at(steps, i);
    long long number = 0, slice = 0;
    som_json_as_i64(som_json_get(s, "number"), &number);
    som_json_as_i64(som_json_get(s, "slice"), &slice);
    SomStrList codes_list;
    json_str_list(som_json_get(s, "areaCodes"), &codes_list);
    char *codes = som_strlist_join(&codes_list, ",");
    snprintf(num, sizeof(num), "step %lld slice %lld | ", number, slice);
    som_buf_puts(&b, num);
    som_buf_puts(&b, som_json_str_or(s, "title"));
    som_buf_puts(&b, " | ");
    som_buf_puts(&b, som_json_str_or(s, "placedBy"));
    som_buf_puts(&b, " | ");
    som_buf_puts(&b, codes);
    som_buf_puts(&b, "\n");
    free(codes);
    som_strlist_free(&codes_list);
  }
  const SomJson *legacy = som_json_get(want, "legacy");
  const SomJson *by_area[2] = {som_json_get(want, "stepsByArea"),
                               som_json_get(legacy, "stepsByArea")};
  for (size_t k = 0; k < 2; k++) {
    if (k == 1) {
      long long ls = -1, la = -1;
      som_json_as_i64(som_json_get(legacy, "steps"), &ls);
      som_json_as_i64(som_json_get(legacy, "areas"), &la);
      snprintf(num, sizeof(num), "legacy steps %lld areas %lld\n", ls, la);
      som_buf_puts(&b, num);
    }
    const SomJson *obj = by_area[k];
    if (obj == NULL || obj->type != SOM_JSON_OBJECT) {
      continue;
    }
    for (size_t i = 0; i < obj->as.object.len; i++) {
      const SomJsonMember *m = &obj->as.object.members[i];
      som_buf_puts(&b, k == 0 ? "area " : "legacy area ");
      som_buf_puts(&b, m->key);
      som_buf_puts(&b, ":");
      for (size_t j = 0; j < som_json_array_len(m->value); j++) {
        long long v = 0;
        som_json_as_i64(som_json_array_at(m->value, j), &v);
        snprintf(num, sizeof(num), " %lld", v);
        som_buf_puts(&b, num);
      }
      som_buf_puts(&b, "\n");
    }
  }
  char *out = som_buf_take(&b);
  som_buf_free(&b);
  return out;
}

/* The catalogue's §4.4.6 authoring steps read back as committed: the step rows,
 * `steps_for` per area, and a legacy catalogue — the same JSON with `steps`
 * removed — which must still load, with no steps. */
static void test_codespecs_steps(Checker *c, const SomJson *table,
                                 const CodeSpecsAreaCatalog *catalog) {
  const SomJson *catalog_json = som_json_get(table, "catalog");
  /* The legacy catalogue: a shallow copy of the object minus its `steps`
   * member. The members' values stay owned by `table`. */
  SomJson legacy_json;
  memset(&legacy_json, 0, sizeof(legacy_json));
  legacy_json.type = SOM_JSON_OBJECT;
  size_t member_n =
      catalog_json != NULL && catalog_json->type == SOM_JSON_OBJECT
          ? catalog_json->as.object.len
          : 0;
  SomJsonMember *members =
      member_n > 0 ? (SomJsonMember *)calloc(member_n, sizeof(SomJsonMember))
                   : NULL;
  for (size_t i = 0; i < member_n; i++) {
    const SomJsonMember *m = &catalog_json->as.object.members[i];
    if (strcmp(m->key, "steps") != 0) {
      members[legacy_json.as.object.len++] = *m;
    }
  }
  legacy_json.as.object.members = members;
  CodeSpecsAreaCatalog legacy;
  char *legacy_err = NULL;
  check(
      c, "codespecs.stepCases.legacyLoads",
      spec_codespecs_area_catalog_from_json(&legacy_json, &legacy, &legacy_err),
      legacy_err);
  free(legacy_err);
  free(members);

  char *got = render_step_cases(catalog, &legacy);
  char *want = render_want_step_cases(som_json_get(table, "stepCases"));
  char *diff = byte_diff("stepCases", got, want);
  check(c, "codespecs.stepCases", diff[0] == '\0', diff);
  check(c, "codespecs.stepCases.nonEmpty", catalog->steps_len > 0,
        "the corpus catalogue carries no steps");

  /* `step_numbered` misses cleanly on a number the catalogue lacks. */
  check(c, "codespecs.stepNumbered.missing",
        spec_codespecs_catalog_step_numbered(catalog, -1) == NULL,
        "found a step numbered -1");
  free(diff);
  free(got);
  free(want);
  spec_codespecs_area_catalog_free(&legacy);
}

/* The Phase-4 CodeSpecs extract generator (`codespecs_mapping.md` §1.1.1): the
 * routing diagnostic, the goldens byte for byte, the `codespecs_derivation
 * _contract.md` §2.8 C1 verbatim guard, the `@FollowUpKind` exclusion, and the
 * `ROUTE-TOTAL` error cases. */
static void test_codespecs_extract(Checker *c, const SpecModel *model) {
  SpecDocument doc;
  fresh_document(&doc);
  SomJson *table = read_json("codespecs_extract_cases.json");
  CodeSpecsAreaCatalog catalog;
  char *catalog_err = NULL;
  check(c, "codespecs.catalog.loads",
        spec_codespecs_area_catalog_from_json(som_json_get(table, "catalog"),
                                              &catalog, &catalog_err),
        catalog_err);
  free(catalog_err);
  CodeSpecsExtractor ex =
      spec_codespecs_extractor_make(model, &doc, &catalog, NULL, NULL);

  /* 0. the §4.4.6 authoring steps read back as committed. */
  test_codespecs_steps(c, table, &catalog);

  /* 1. the routing verdicts reproduce the committed diagnostic. */
  const SomJson *want_routings = som_json_get(table, "routings");
  size_t routing_n = som_json_array_len(want_routings);
  CodeSpecsRoutingList routings;
  spec_codespecs_extractor_routings(&ex, &routings);
  {
    char detail[128];
    snprintf(detail, sizeof(detail), "%zu != %zu", routings.len, routing_n);
    check(c, "codespecs.routings.count", routings.len == routing_n, detail);
  }
  size_t routing_limit = routings.len < routing_n ? routings.len : routing_n;
  for (size_t i = 0; i < routing_limit; i++) {
    const CodeSpecsRouting *r = &routings.items[i];
    const SomJson *w = som_json_array_at(want_routings, i);
    char tag[640], t[704], detail[2048];
    snprintf(tag, sizeof(tag), "codespecs.routing[%zu] %s", i, r->path);

    struct {
      const char *field;
      const char *got;
      const char *want;
    } strs[] = {
        {"path", r->path, som_json_str_or(w, "path")},
        {"className", r->class_name, som_json_str_or(w, "className")},
        {"verdict", spec_codespecs_verdict_name(r->verdict),
         som_json_str_or(w, "verdict")},
        {"note", opt_text(r->note), json_opt_text(som_json_get(w, "note"))},
        {"declaredAt", r->declared_at, som_json_str_or(w, "declaredAt")},
    };
    for (size_t f = 0; f < sizeof(strs) / sizeof(strs[0]); f++) {
      snprintf(t, sizeof(t), "%s.%s", tag, strs[f].field);
      snprintf(detail, sizeof(detail), "%s != %s", strs[f].got, strs[f].want);
      check(c, t, strcmp(strs[f].got, strs[f].want) == 0, detail);
    }

    SomStrList want_values;
    json_str_list(som_json_get(w, "values"), &want_values);
    char *gj = som_strlist_join(&r->values, " ~ ");
    char *wj = som_strlist_join(&want_values, " ~ ");
    snprintf(t, sizeof(t), "%s.values", tag);
    snprintf(detail, sizeof(detail), "%s != %s", gj, wj);
    check(c, t, strlist_eq(&r->values, &want_values), detail);
    free(gj);
    free(wj);
    som_strlist_free(&want_values);
  }
  spec_codespecs_routing_list_free(&routings);

  /* 2. the extracts reproduce the committed goldens byte for byte. */
  const SomJson *want_extracts = som_json_get(table, "extracts");
  size_t extract_n = som_json_array_len(want_extracts);
  CodeSpecsExtractList extracts;
  CodeSpecsExtractError err;
  spec_codespecs_extract_error_init(&err);
  int extracted = spec_codespecs_extractor_extract_all(&ex, &extracts, &err);
  {
    char *msg = spec_codespecs_extract_error_string(&err);
    check(c, "codespecs.extractAll.succeeds", extracted, msg);
    free(msg);
    char detail[128];
    snprintf(detail, sizeof(detail), "%zu != %zu", extracts.len, extract_n);
    check(c, "codespecs.extracts.count", extracts.len == extract_n, detail);
  }
  spec_codespecs_extract_error_free(&err);

  size_t extract_limit = extracts.len < extract_n ? extracts.len : extract_n;
  for (size_t i = 0; i < extract_limit; i++) {
    const CodeSpecsExtract *x = &extracts.items[i];
    const SomJson *w = som_json_array_at(want_extracts, i);
    char tag[256], t[384], detail[2048];
    snprintf(tag, sizeof(tag), "codespecs.extract[%s]", x->area->code);

    char *part = spec_codespecs_area_kind_value(x->area);
    char *stem = spec_codespecs_extract_file_stem(x);
    struct {
      const char *field;
      const char *got;
      const char *want;
    } strs[] = {
        {"area", x->area->code, som_json_str_or(w, "area")},
        {"canonicalId", x->area->canonical_id,
         som_json_str_or(w, "canonicalId")},
        {"part", part, som_json_str_or(w, "part")},
        {"documentRoot", x->document_root, som_json_str_or(w, "documentRoot")},
        {"fileStem", stem, som_json_str_or(w, "fileStem")},
    };
    for (size_t f = 0; f < sizeof(strs) / sizeof(strs[0]); f++) {
      snprintf(t, sizeof(t), "%s.%s", tag, strs[f].field);
      snprintf(detail, sizeof(detail), "%s != %s", strs[f].got, strs[f].want);
      check(c, t, strcmp(strs[f].got, strs[f].want) == 0, detail);
    }
    free(part);
    free(stem);

    struct {
      const char *field;
      const SomStrList *got;
    } lists[] = {
        {"projects", &x->projects},
        {"citableParts", &x->citable_parts},
    };
    for (size_t f = 0; f < sizeof(lists) / sizeof(lists[0]); f++) {
      SomStrList want_list;
      json_str_list(som_json_get(w, lists[f].field), &want_list);
      char *gj = som_strlist_join(lists[f].got, " ~ ");
      char *wj = som_strlist_join(&want_list, " ~ ");
      snprintf(t, sizeof(t), "%s.%s", tag, lists[f].field);
      snprintf(detail, sizeof(detail), "%s != %s", gj, wj);
      check(c, t, strlist_eq(lists[f].got, &want_list), detail);
      free(gj);
      free(wj);
      som_strlist_free(&want_list);
    }

    const SomJson *want_entries = som_json_get(w, "entries");
    size_t entry_n = som_json_array_len(want_entries);
    snprintf(t, sizeof(t), "%s.entries.count", tag);
    snprintf(detail, sizeof(detail), "%zu != %zu", x->entries_len, entry_n);
    check(c, t, x->entries_len == entry_n, detail);
    size_t entry_limit = x->entries_len < entry_n ? x->entries_len : entry_n;
    for (size_t k = 0; k < entry_limit; k++) {
      const CodeSpecsExtractEntry *e = &x->entries[k];
      const SomJson *we = som_json_array_at(want_entries, k);
      char etag[640];
      snprintf(etag, sizeof(etag), "%s.entry[%zu] %s", tag, k, e->path);
      struct {
        const char *field;
        const char *got;
        const char *want;
      } efs[] = {
          {"sectionId", e->section_id, som_json_str_or(we, "sectionId")},
          {"headline", opt_text(e->headline),
           json_opt_text(som_json_get(we, "headline"))},
          {"instanceId", opt_text(e->instance_id),
           json_opt_text(som_json_get(we, "instanceId"))},
          {"path", e->path, som_json_str_or(we, "path")},
          {"className", e->class_name, som_json_str_or(we, "className")},
          {"fieldName", e->field_name, som_json_str_or(we, "fieldName")},
          {"formField", opt_text(e->form_field),
           json_opt_text(som_json_get(we, "formField"))},
          {"routedBy", e->routed_by, som_json_str_or(we, "routedBy")},
          {"routedAt", e->routed_at, som_json_str_or(we, "routedAt")},
          {"routingNote", opt_text(e->routing_note),
           json_opt_text(som_json_get(we, "routingNote"))},
          {"value", e->value, som_json_str_or(we, "value")},
      };
      for (size_t f = 0; f < sizeof(efs) / sizeof(efs[0]); f++) {
        char et[768];
        snprintf(et, sizeof(et), "%s.%s", etag, efs[f].field);
        snprintf(detail, sizeof(detail), "%s != %s", efs[f].got, efs[f].want);
        check(c, et, strcmp(efs[f].got, efs[f].want) == 0, detail);
      }
      /* The units the entry goes to: the nearest stored ones, else the
       * register's default for the area (SOM §11.2). */
      SomStrList want_units;
      json_str_list(som_json_get(we, "units"), &want_units);
      char *gu = som_strlist_join(&e->units, " ~ ");
      char *wu = som_strlist_join(&want_units, " ~ ");
      char ut[768];
      snprintf(ut, sizeof(ut), "%s.units", etag);
      snprintf(detail, sizeof(detail), "%s != %s", gu, wu);
      check(c, ut, strlist_eq(&e->units, &want_units), detail);
      free(gu);
      free(wu);
      som_strlist_free(&want_units);
    }

    char *yaml = spec_codespecs_extract_to_yaml(x);
    char *markdown = spec_codespecs_extract_to_markdown(x);
    struct {
      const char *field;
      char *got;
    } blobs[] = {{"yaml", yaml}, {"markdown", markdown}};
    for (size_t f = 0; f < sizeof(blobs) / sizeof(blobs[0]); f++) {
      snprintf(t, sizeof(t), "%s.%s", tag, blobs[f].field);
      const char *expected = som_json_str_or(w, blobs[f].field);
      char *diff = byte_diff(t, blobs[f].got, expected);
      check(c, t, strcmp(blobs[f].got, expected) == 0, diff);
      free(diff);
    }
    free(yaml);
    free(markdown);
  }
  spec_codespecs_extract_list_free(&extracts);

  /* 3. every emitted value occurs verbatim in the source document.
   *
   * The guard `codespecs_derivation_contract.md` §2.8 C1 rests on, carried in
   * the corpus rather than left to each port's own conscience: the generator
   * may copy and index, it may not compose. Membership, not substring — that is
   * what makes "verbatim" mean verbatim rather than "derived from". */
  SomJson *state = read_json("state.json");
  SomStrList stored;
  stored_values(state, &stored);
  check(c, "codespecs.verbatim.storedValues", stored.len > 0,
        "no stored values");
  for (size_t i = 0; i < extract_n; i++) {
    const SomJson *w = som_json_array_at(want_extracts, i);
    const char *area = som_json_str_or(w, "area");
    const SomJson *entries = som_json_get(w, "entries");
    for (size_t k = 0; k < som_json_array_len(entries); k++) {
      const SomJson *e = som_json_array_at(entries, k);
      const char *value = som_json_str_or(e, "value");
      char t[768];
      snprintf(t, sizeof(t), "codespecs.verbatim %s %s", area,
               som_json_str_or(e, "path"));
      check(c, t, som_strlist_contains(&stored, value), value);
    }
  }
  som_strlist_free(&stored);
  som_json_free(state);

  /* 4. a @FollowUpKind subtree contributes to no extract. `Control` is
   * populated, and populated distinctively, so its absence cannot be an
   * accident of an empty section. `alice` covers the other half: a @NoArtifact
   * section's own leaf. */
  {
    const char *absent[] = {"Controlled summary", "ctrl-owner", "alice"};
    for (size_t i = 0; i < sizeof(absent) / sizeof(absent[0]); i++) {
      char t[256];
      snprintf(t, sizeof(t), "codespecs.excluded \"%s\"", absent[i]);
      check(c, t, !any_extract_emits(want_extracts, absent[i]), "was emitted");
    }
  }

  /* 5. the `ROUTE-TOTAL` error cases.
   *
   * Each case carries its own model and state rather than mutating the shared
   * fixture: `model.meta.json` is a VALID model by construction (§10.2
   * `ROUTE-TOTAL` holds over it), and a port should not have to break it to run
   * this case. `state` is the ordinary `state.json` shape, so the loader is
   * already at hand. */
  const SomJson *error_cases = som_json_get(table, "errorCases");
  for (size_t i = 0; i < som_json_array_len(error_cases); i++) {
    const SomJson *ec = som_json_array_at(error_cases, i);
    const SomJson *want = som_json_get(ec, "expect");
    const char *want_path = som_json_str_or(want, "path");
    char tag[512];
    snprintf(tag, sizeof(tag), "codespecs.errorCase[%s]",
             som_json_str_or(ec, "name"));

    /* The model borrows its annotation arguments from `table`, which outlives
     * this scope. */
    SpecModel *err_model = spec_model_from_json(som_json_get(ec, "model"));
    char t[640];
    snprintf(t, sizeof(t), "%s.model", tag);
    check(c, t, err_model != NULL, "model did not load");
    if (err_model == NULL) {
      continue;
    }
    SpecDocument err_doc;
    DocumentJson err_state;
    document_json_from_json(som_json_get(ec, "state"), &err_state);
    doc_from_state(&err_doc, &err_state);
    document_json_free(&err_state);
    CodeSpecsExtractor err_ex = spec_codespecs_extractor_make(
        err_model, &err_doc, &catalog, NULL, NULL);

    CodeSpecsExtractList out;
    CodeSpecsExtractError got;
    spec_codespecs_extract_error_init(&got);
    int ok = spec_codespecs_extractor_extract_all(&err_ex, &out, &got);
    snprintf(t, sizeof(t), "%s.fails", tag);
    check(c, t, !ok && got.failed, ok ? "extraction succeeded" : "no error");
    if (!ok && got.failed) {
      snprintf(t, sizeof(t), "%s.path", tag);
      check(c, t, strcmp(got.path, want_path) == 0, got.path);
      snprintf(t, sizeof(t), "%s.className", tag);
      check(c, t,
            strcmp(got.class_name, som_json_str_or(want, "className")) == 0,
            got.class_name);
      snprintf(t, sizeof(t), "%s.message", tag);
      check(c, t,
            strstr(got.message, som_json_str_or(want, "messageContains")) !=
                NULL,
            got.message);
    }
    spec_codespecs_extract_error_free(&got);
    spec_codespecs_extract_list_free(&out);

    /* …and the diagnostic reports it rather than failing on it. */
    CodeSpecsRoutingList err_routings;
    spec_codespecs_extractor_routings(&err_ex, &err_routings);
    SomStrList verdicts;
    som_strlist_init(&verdicts);
    for (size_t k = 0; k < err_routings.len; k++) {
      if (strcmp(err_routings.items[k].path, want_path) == 0) {
        som_strlist_push_copy(&verdicts, spec_codespecs_verdict_name(
                                             err_routings.items[k].verdict));
      }
    }
    char *joined = som_strlist_join(&verdicts, " ~ ");
    snprintf(t, sizeof(t), "%s.routingVerdict", tag);
    check(c, t,
          verdicts.len == 1 &&
              strcmp(verdicts.items[0],
                     som_json_str_or(want, "routingVerdict")) == 0,
          joined);
    free(joined);
    som_strlist_free(&verdicts);
    spec_codespecs_routing_list_free(&err_routings);

    spec_document_free(&err_doc);
    spec_model_free(err_model);
  }

  /* 5b. the catalogue error cases: a malformed slice, step or area row fails
   * the load with a message that names the row. */
  const SomJson *catalog_error_cases = som_json_get(table, "catalogErrorCases");
  check(c, "codespecs.catalogErrorCases.nonEmpty",
        som_json_array_len(catalog_error_cases) > 0, "");
  for (size_t i = 0; i < som_json_array_len(catalog_error_cases); i++) {
    const SomJson *cc = som_json_array_at(catalog_error_cases, i);
    const char *want =
        som_json_str_or(som_json_get(cc, "expect"), "messageContains");
    char tag[512], t[640];
    snprintf(tag, sizeof(tag), "codespecs.catalogErrorCase[%s]",
             som_json_str_or(cc, "name"));
    CodeSpecsAreaCatalog bad;
    char *bad_err = NULL;
    int ok = spec_codespecs_area_catalog_from_json(som_json_get(cc, "catalog"),
                                                   &bad, &bad_err);
    snprintf(t, sizeof(t), "%s.fails", tag);
    check(c, t, !ok && bad_err != NULL, ok ? "catalogue loaded" : "no message");
    if (!ok && bad_err != NULL) {
      snprintf(t, sizeof(t), "%s.message", tag);
      check(c, t, strstr(bad_err, want) != NULL, bad_err);
    }
    if (ok) {
      spec_codespecs_area_catalog_free(&bad);
    }
    free(bad_err);
  }

  /* 6. Root scoping (`codespecs_prompt.md` §5): the walk starts at ONE root.
   * The models here carry two, because over a single-root model "walks the
   * named root" and "walks every root" give the same answer. */
  const SomJson *root_cases = som_json_get(table, "rootCases");
  for (size_t i = 0; i < som_json_array_len(root_cases); i++) {
    const SomJson *rc = som_json_array_at(root_cases, i);
    const SomJson *want = som_json_get(rc, "expect");
    char tag[512], t[640];
    snprintf(tag, sizeof(tag), "codespecs.root[%s]",
             som_json_str_or(rc, "name"));

    SpecModel *rc_model = spec_model_from_json(som_json_get(rc, "model"));
    snprintf(t, sizeof(t), "%s.model", tag);
    check(c, t, rc_model != NULL, "model did not load");
    if (rc_model == NULL) {
      continue;
    }
    SpecDocument rc_doc;
    DocumentJson rc_state;
    document_json_from_json(som_json_get(rc, "state"), &rc_state);
    doc_from_state(&rc_doc, &rc_state);
    document_json_free(&rc_state);

    const SomJson *root_type_json = som_json_get(rc, "rootType");
    const char *root_type = som_json_as_str(root_type_json);
    CodeSpecsExtractError made;
    CodeSpecsExtractor rc_ex = spec_codespecs_extractor_make(
        rc_model, &rc_doc, &catalog, root_type, &made);

    if (som_json_bool_or(want, "fails")) {
      snprintf(t, sizeof(t), "%s.fails", tag);
      check(c, t, made.failed && rc_ex.root == NULL,
            made.failed ? "root resolved anyway" : "no error");
      if (made.failed) {
        snprintf(t, sizeof(t), "%s.path", tag);
        check(c, t, strcmp(made.path, som_json_str_or(want, "path")) == 0,
              made.path);
        snprintf(t, sizeof(t), "%s.className", tag);
        check(c, t,
              strcmp(made.class_name, som_json_str_or(want, "className")) == 0,
              made.class_name);
        snprintf(t, sizeof(t), "%s.message", tag);
        check(c, t,
              strstr(made.message, som_json_str_or(want, "messageContains")) !=
                  NULL,
              made.message);
      }
      spec_codespecs_extract_error_free(&made);
      spec_document_free(&rc_doc);
      spec_model_free(rc_model);
      continue;
    }

    snprintf(t, sizeof(t), "%s.root", tag);
    check(c, t,
          rc_ex.root != NULL &&
              strcmp(rc_ex.root->type, som_json_str_or(want, "root")) == 0,
          rc_ex.root == NULL ? "(unresolved)" : rc_ex.root->type);

    /* `routings` and `extract_all` walk the same resolved root, so the verdict
     * sequence is scoped too — that is what makes the bare `@Document` root of
     * case 2 the corpus's `documentRoot` producer. */
    CodeSpecsRoutingList rc_routings;
    spec_codespecs_extractor_routings(&rc_ex, &rc_routings);
    SomStrList got_verdicts, want_verdicts;
    som_strlist_init(&got_verdicts);
    for (size_t k = 0; k < rc_routings.len; k++) {
      som_strlist_push_copy(&got_verdicts, spec_codespecs_verdict_name(
                                               rc_routings.items[k].verdict));
    }
    json_str_list(som_json_get(want, "routingVerdicts"), &want_verdicts);
    {
      char *gv = som_strlist_join(&got_verdicts, " ~ ");
      char *wv = som_strlist_join(&want_verdicts, " ~ ");
      snprintf(t, sizeof(t), "%s.routingVerdicts", tag);
      check(c, t, strcmp(gv, wv) == 0, gv);
      free(gv);
      free(wv);
    }
    som_strlist_free(&got_verdicts);
    som_strlist_free(&want_verdicts);
    spec_codespecs_routing_list_free(&rc_routings);

    CodeSpecsExtractList rc_out;
    CodeSpecsExtractError rc_err;
    spec_codespecs_extract_error_init(&rc_err);
    int rc_ok = spec_codespecs_extractor_extract_all(&rc_ex, &rc_out, &rc_err);
    snprintf(t, sizeof(t), "%s.extracts", tag);
    check(c, t, rc_ok && rc_out.len > 0, rc_ok ? "no extract" : rc_err.message);
    if (rc_ok && rc_out.len > 0) {
      snprintf(t, sizeof(t), "%s.documentRoot", tag);
      check(c, t,
            strcmp(rc_out.items[0].document_root,
                   som_json_str_or(want, "documentRoot")) == 0,
            rc_out.items[0].document_root);

      SomStrList got_paths;
      som_strlist_init(&got_paths);
      for (size_t k = 0; k < rc_out.len; k++) {
        for (size_t p = 0; p < rc_out.items[k].entries_len; p++) {
          som_strlist_push_copy(&got_paths, rc_out.items[k].entries[p].path);
        }
      }
      SomStrList want_paths;
      json_str_list(som_json_get(want, "paths"), &want_paths);
      char *gj = som_strlist_join(&got_paths, " ~ ");
      char *wj = som_strlist_join(&want_paths, " ~ ");
      snprintf(t, sizeof(t), "%s.paths", tag);
      check(c, t, strcmp(gj, wj) == 0, gj);
      free(gj);
      free(wj);
      som_strlist_free(&got_paths);
      som_strlist_free(&want_paths);
    }
    spec_codespecs_extract_error_free(&rc_err);
    spec_codespecs_extract_list_free(&rc_out);
    spec_codespecs_extract_error_free(&made);
    spec_document_free(&rc_doc);
    spec_model_free(rc_model);
  }

  spec_codespecs_area_catalog_free(&catalog);
  som_json_free(table);
  spec_document_free(&doc);
}

/* ---- CodeSpecs records: reading extracts and the gate record ------------- */

/* Compact JSON text of a corpus value, keys in source order — the form the
 * summaries below are rendered in, so one string comparison checks a summary.
 */
static void json_text_into(SomBuf *b, const SomJson *v) {
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  switch (v->type) {
  case SOM_JSON_NULL:
    som_buf_puts(b, "null");
    break;
  case SOM_JSON_BOOL:
    som_buf_puts(b, v->as.boolean ? "true" : "false");
    break;
  case SOM_JSON_INT:
    som_buf_puti(b, v->as.integer);
    break;
  case SOM_JSON_FLOAT: {
    char num[64];
    snprintf(num, sizeof(num), "%.17g", v->as.real);
    som_buf_puts(b, num);
    break;
  }
  case SOM_JSON_STR: {
    char *q = som_json_encode_str(v->as.str);
    som_buf_puts(b, q);
    free(q);
    break;
  }
  case SOM_JSON_ARRAY:
    som_buf_putc(b, '[');
    for (size_t i = 0; i < v->as.array.len; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      json_text_into(b, v->as.array.items[i]);
    }
    som_buf_putc(b, ']');
    break;
  case SOM_JSON_OBJECT:
    som_buf_putc(b, '{');
    for (size_t i = 0; i < v->as.object.len; i++) {
      if (i > 0)
        som_buf_putc(b, ',');
      char *q = som_json_encode_str(v->as.object.members[i].key);
      som_buf_puts(b, q);
      free(q);
      som_buf_putc(b, ':');
      json_text_into(b, v->as.object.members[i].value);
    }
    som_buf_putc(b, '}');
    break;
  }
}

static char *json_text(const SomJson *v) {
  SomBuf b;
  som_buf_init(&b);
  json_text_into(&b, v);
  char *out = som_buf_take(&b);
  som_buf_free(&b);
  return out;
}

/* Summary writers, in the key order of the Dart `_extractSummary`,
 * `_gateSummary` and `_scopeSummary`. */
static void sum_key(SomBuf *b, int first, const char *key) {
  if (!first)
    som_buf_putc(b, ',');
  char *q = som_json_encode_str(key);
  som_buf_puts(b, q);
  free(q);
  som_buf_putc(b, ':');
}

static void sum_str(SomBuf *b, const char *s) {
  if (s == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *q = som_json_encode_str(s);
  som_buf_puts(b, q);
  free(q);
}

static void sum_strlist(SomBuf *b, const SomStrList *l) {
  som_buf_putc(b, '[');
  for (size_t i = 0; i < l->len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    sum_str(b, l->items[i]);
  }
  som_buf_putc(b, ']');
}

/* One string field of every entry, as a JSON array. */
static void sum_entry_field(SomBuf *b, const CodeSpecsExtract *x,
                            size_t offset) {
  som_buf_putc(b, '[');
  for (size_t i = 0; i < x->entries_len; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    const char *const *field =
        (const char *const *)((const char *)&x->entries[i] + offset);
    sum_str(b, *field);
  }
  som_buf_putc(b, ']');
}

static char *extract_summary(const CodeSpecsExtract *x) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  sum_key(&b, 1, "area");
  sum_str(&b, x->area->code);
  sum_key(&b, 0, "canonicalId");
  sum_str(&b, x->area->canonical_id);
  sum_key(&b, 0, "part");
  sum_str(&b, x->area->part);
  sum_key(&b, 0, "documentRoot");
  sum_str(&b, x->document_root);
  sum_key(&b, 0, "projects");
  sum_strlist(&b, &x->projects);
  sum_key(&b, 0, "citableParts");
  sum_strlist(&b, &x->citable_parts);
  sum_key(&b, 0, "entryCount");
  som_buf_puti(&b, (long long)x->entries_len);
  sum_key(&b, 0, "sectionIds");
  sum_entry_field(&b, x, offsetof(CodeSpecsExtractEntry, section_id));
  sum_key(&b, 0, "values");
  sum_entry_field(&b, x, offsetof(CodeSpecsExtractEntry, value));
  sum_key(&b, 0, "classNames");
  sum_entry_field(&b, x, offsetof(CodeSpecsExtractEntry, class_name));
  sum_key(&b, 0, "headlines");
  sum_entry_field(&b, x, offsetof(CodeSpecsExtractEntry, headline));
  som_buf_putc(&b, '}');
  char *out = som_buf_take(&b);
  som_buf_free(&b);
  return out;
}

static char *gate_summary(const CodeSpecsGateRecord *g) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"verdicts\":[");
  for (size_t i = 0; i < g->verdicts_len; i++) {
    const CodeSpecsGateEntry *e = &g->verdicts[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '{');
    sum_key(&b, 1, "area");
    sum_str(&b, e->area);
    sum_key(&b, 0, "verdict");
    sum_str(&b, spec_codespecs_gate_verdict_word(e->verdict));
    sum_key(&b, 0, "resolution");
    sum_str(&b, e->resolution);
    sum_key(&b, 0, "note");
    sum_str(&b, e->note);
    /* Only when present, so a gap-less entry's summary is unchanged. */
    if (e->gaps_len > 0) {
      sum_key(&b, 0, "gaps");
      som_buf_putc(&b, '[');
      for (size_t g = 0; g < e->gaps_len; g++) {
        if (g > 0)
          som_buf_putc(&b, ',');
        som_buf_putc(&b, '{');
        sum_key(&b, 1, "sectionId");
        sum_str(&b, e->gaps[g].section_id);
        sum_key(&b, 0, "required");
        sum_str(&b, e->gaps[g].required);
        sum_key(&b, 0, "carrier");
        sum_str(&b, e->gaps[g].carrier);
        som_buf_putc(&b, '}');
      }
      som_buf_putc(&b, ']');
    }
    som_buf_putc(&b, '}');
  }
  som_buf_puts(&b, "]}");
  char *out = som_buf_take(&b);
  som_buf_free(&b);
  return out;
}

static char *scope_summary(const CodeSpecsExtractSet *s) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_putc(&b, '{');
  sum_key(&b, 1, "inScope");
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < s->extracts.len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    sum_str(&b, s->extracts.items[i].area->code);
  }
  som_buf_putc(&b, ']');
  sum_key(&b, 0, "sources");
  sum_strlist(&b, &s->sources);
  sum_key(&b, 0, "hasGate");
  som_buf_puts(&b, s->has_gate ? "true" : "false");
  sum_key(&b, 0, "excluded");
  som_buf_putc(&b, '[');
  for (size_t i = 0; i < s->excluded_len; i++) {
    const CodeSpecsExcludedArea *e = &s->excluded[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_putc(&b, '{');
    sum_key(&b, 1, "area");
    sum_str(&b, e->area);
    sum_key(&b, 0, "verdict");
    sum_str(&b, spec_codespecs_gate_verdict_word(e->verdict));
    sum_key(&b, 0, "descoped");
    som_buf_puts(&b, e->descoped ? "true" : "false");
    sum_key(&b, 0, "entryCount");
    som_buf_puti(&b, (long long)e->entry_count);
    sum_key(&b, 0, "source");
    sum_str(&b, e->source);
    som_buf_putc(&b, '}');
  }
  som_buf_puts(&b, "]}");
  char *out = som_buf_take(&b);
  som_buf_free(&b);
  return out;
}

/* A gate entry from its corpus form, borrowing the corpus strings. The gap
 * array itself is allocated — release it with `gate_entry_json_release`. */
static CodeSpecsGateEntry gate_entry_json(const SomJson *v) {
  CodeSpecsGateEntry e;
  e.area = (char *)som_json_str_or(v, "area");
  e.verdict = CODESPECS_GATE_SUFFICIENT;
  spec_codespecs_gate_verdict_parse(som_json_str_or(v, "verdict"), &e.verdict);
  e.resolution = (char *)som_json_as_str(som_json_get(v, "resolution"));
  e.note = (char *)som_json_as_str(som_json_get(v, "note"));
  e.gaps = NULL;
  e.gaps_len = 0;
  const SomJson *gaps = som_json_get(v, "gaps");
  size_t n = gaps != NULL && gaps->type == SOM_JSON_ARRAY
                 ? som_json_array_len(gaps)
                 : 0;
  if (n > 0) {
    e.gaps = (CodeSpecsGateGap *)calloc(n, sizeof(CodeSpecsGateGap));
    for (size_t i = 0; i < n; i++) {
      const SomJson *g = som_json_array_at(gaps, i);
      e.gaps[i].section_id = (char *)som_json_str_or(g, "sectionId");
      e.gaps[i].required = (char *)som_json_str_or(g, "required");
      e.gaps[i].carrier = (char *)som_json_str_or(g, "carrier");
    }
    e.gaps_len = n;
  }
  return e;
}

/* Frees what `gate_entry_json` allocated — the gap array, not the borrowed
 * strings. */
static void gate_entry_json_release(CodeSpecsGateEntry *e) {
  free(e->gaps);
  e->gaps = NULL;
  e->gaps_len = 0;
}

/* Compares `got` with the corpus value `want` (rendered the same way). */
static void check_summary(Checker *c, const char *tag, const char *got,
                          const SomJson *want) {
  char *w = json_text(want);
  char *diff = byte_diff(tag, got, w);
  check(c, tag, strcmp(got, w) == 0, diff);
  free(diff);
  free(w);
}

/* Checks that `err` failed with a message containing `want`. */
static void check_record_error(Checker *c, const char *tag, int ok,
                               const CodeSpecsRecordError *err,
                               const char *want) {
  char detail[4096];
  if (ok) {
    snprintf(detail, sizeof(detail), "no error; want \"%s\"", want);
    check(c, tag, 0, detail);
    return;
  }
  const char *msg = err->message != NULL ? err->message : "";
  snprintf(detail, sizeof(detail), "got \"%s\" want \"%s\"", msg, want);
  check(c, tag, err->failed && strstr(msg, want) != NULL, detail);
}

/* Builds and checks a record from a corpus list of verdicts. */
static int gate_from_json_list(const SomJson *list, CodeSpecsGateRecord *out,
                               CodeSpecsRecordError *err) {
  size_t n = som_json_array_len(list);
  CodeSpecsGateEntry *entries =
      n > 0 ? (CodeSpecsGateEntry *)calloc(n, sizeof(CodeSpecsGateEntry))
            : NULL;
  for (size_t i = 0; i < n; i++) {
    entries[i] = gate_entry_json(som_json_array_at(list, i));
  }
  int ok = spec_codespecs_gate_record_make(entries, n, NULL, out, err);
  for (size_t i = 0; i < n; i++) {
    gate_entry_json_release(&entries[i]);
  }
  free(entries); /* the strings are borrowed from the corpus */
  return ok;
}

/* ---- CodeSpecs gate: Stage A, A1–A5 ------------------------------------- */

/* The report in the corpus's `expect` shape, as compact JSON text in the key
 * order of the Dart `_runGateCase`. */
static char *gate_report_text(const CodeSpecsGateReport *r) {
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"passed\":");
  som_buf_puts(&b, spec_codespecs_gate_report_passed(r) ? "true" : "false");
  som_buf_puts(&b, ",\"results\":[");
  for (size_t i = 0; i < CODESPECS_GATE_CHECK_COUNT; i++) {
    const CodeSpecsGateCheckResult *res = &r->results[i];
    if (i > 0)
      som_buf_putc(&b, ',');
    som_buf_puts(&b, "{\"check\":");
    sum_str(&b, spec_codespecs_gate_check_label(res->check));
    som_buf_puts(&b, ",\"ran\":");
    som_buf_puts(&b, res->ran ? "true" : "false");
    som_buf_puts(&b, ",\"notRunReason\":");
    sum_str(&b, res->not_run_reason);
    som_buf_puts(&b, ",\"findings\":[");
    for (size_t k = 0; k < res->findings_len; k++) {
      const CodeSpecsGateFinding *f = &res->findings[k];
      if (k > 0)
        som_buf_putc(&b, ',');
      som_buf_puts(&b, "{\"code\":");
      sum_str(&b, f->code);
      som_buf_puts(&b, ",\"location\":");
      sum_str(&b, f->location);
      som_buf_puts(&b, ",\"message\":");
      sum_str(&b, f->message);
      som_buf_putc(&b, '}');
    }
    som_buf_puts(&b, "]}");
  }
  som_buf_puts(&b, "]}");
  char *out = som_buf_take(&b);
  som_buf_free(&b);
  return out;
}

/* One gate case, like the Dart `_runGateCase`. A case key that is PRESENT
 * overrides the table default — `schema: null` means no schema, `gate: null` a
 * catalogue without gate tables. */
static char *run_gate_case(const SomJson *table, const SomJson *cc,
                           const SomJson *meta) {
  /* The catalogue JSON: `catalog` plus `gate` unless that is null. */
  const SomJson *gate = som_json_get(cc, "gate") != NULL
                            ? som_json_get(cc, "gate")
                            : som_json_get(table, "gate");
  char *catalog_text = json_text(som_json_get(table, "catalog"));
  if (gate != NULL && gate->type != SOM_JSON_NULL) {
    size_t n = strlen(catalog_text);
    char *gate_text = json_text(gate);
    SomBuf b;
    som_buf_init(&b);
    som_buf_putn(&b, catalog_text, n - 1); /* drop the closing brace */
    som_buf_puts(&b, n > 2 ? ",\"gate\":" : "\"gate\":");
    som_buf_puts(&b, gate_text);
    som_buf_putc(&b, '}');
    free(catalog_text);
    free(gate_text);
    catalog_text = som_buf_take(&b);
    som_buf_free(&b);
  }
  char *perr = NULL;
  SomJson *catalog_json = som_json_parse(catalog_text, &perr);
  free(catalog_text);
  if (catalog_json == NULL) {
    char *msg = perr;
    return msg != NULL ? msg : som_strdup("catalogue JSON did not parse");
  }
  CodeSpecsAreaCatalog catalog;
  char *catalog_err = NULL;
  int catalog_ok = spec_codespecs_area_catalog_from_json(catalog_json, &catalog,
                                                         &catalog_err);
  som_json_free(catalog_json);
  if (!catalog_ok) {
    return catalog_err != NULL ? catalog_err
                               : som_strdup("catalogue did not load");
  }

  const SomJson *schema_yaml = som_json_get(cc, "schema") != NULL
                                   ? som_json_get(cc, "schema")
                                   : som_json_get(table, "schema");
  DocSpecsSchema *schema = NULL;
  if (som_json_as_str(schema_yaml) != NULL) {
    char *serr = NULL;
    if (!docspecs_schema_from_yaml_text(som_json_as_str(schema_yaml), &schema,
                                        &serr)) {
      spec_codespecs_area_catalog_free(&catalog);
      return serr != NULL ? serr : som_strdup("schema did not parse");
    }
  }

  const SomJson *model_json = som_json_get(cc, "model");
  SpecModel *model =
      spec_model_from_json(model_json != NULL ? model_json : meta);
  DocumentJson state;
  document_json_from_json(som_json_get(cc, "state"), &state);
  SpecDocument doc;
  doc_from_state(&doc, &state);

  CodeSpecsGate gate_run =
      spec_codespecs_gate_make(model, &doc, &catalog, schema, NULL);
  CodeSpecsGateReport report;
  char *err = NULL;
  char *got;
  if (spec_codespecs_gate_run(&gate_run, &report, &err)) {
    got = gate_report_text(&report);
    spec_codespecs_gate_report_free(&report);
  } else {
    got = err != NULL ? err : som_strdup("gate run failed");
  }

  spec_document_free(&doc);
  document_json_free(&state);
  spec_model_free(model);
  if (schema != NULL)
    docspecs_schema_free(schema);
  spec_codespecs_area_catalog_free(&catalog);
  return got;
}

/* `codespecs_gate_cases.json`: the Stage-A gate, A1–A5, every case. */
static void test_codespecs_gate(Checker *c) {
  SomJson *table = read_json("codespecs_gate_cases.json");
  SomJson *meta = read_json("model.meta.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "codespecsGate.cases.nonEmpty", n > 0, "no cases");
  for (size_t i = 0; i < n; i++) {
    const SomJson *cc = som_json_array_at(cases, i);
    char tag[512];
    snprintf(tag, sizeof(tag), "codespecsGate[%s]",
             som_json_str_or(cc, "name"));
    char *got = run_gate_case(table, cc, meta);
    char *want = json_text(som_json_get(cc, "expect"));
    char *d = byte_diff(tag, got, want);
    check(c, tag, strcmp(got, want) == 0, d);
    free(d);
    free(got);
    free(want);
  }
  som_json_free(meta);
  som_json_free(table);
}

/* `codespecs_record_cases.json`: reading extracts and the gate record back,
 * writing the gate record, and scoping a set of extracts by it. */
static void test_codespecs_records(Checker *c) {
  SomJson *table = read_json("codespecs_record_cases.json");
  SomJson *extract_table = read_json("codespecs_extract_cases.json");
  CodeSpecsAreaCatalog catalog;
  char *catalog_err = NULL;
  check(c, "codespecsRecords.catalog.loads",
        spec_codespecs_area_catalog_from_json(
            som_json_get(extract_table, "catalog"), &catalog, &catalog_err),
        catalog_err);
  free(catalog_err);
  char tag[512];

  /* 1. Extract reads: the summary, and the byte-stable round trip. */
  const SomJson *reads = som_json_get(table, "extractReads");
  check(c, "codespecsRecords.extractReads.nonEmpty",
        som_json_array_len(reads) > 0, "");
  for (size_t i = 0; i < som_json_array_len(reads); i++) {
    const SomJson *k = som_json_array_at(reads, i);
    const char *yaml = som_json_str_or(k, "yaml");
    snprintf(tag, sizeof(tag), "codespecsRecords.extractRead[%s]",
             som_json_str_or(k, "source"));
    CodeSpecsExtract x;
    CodeSpecsRecordError err;
    spec_codespecs_record_error_init(&err);
    if (!spec_codespecs_extract_from_yaml(yaml, som_json_str_or(k, "source"),
                                          &x, &err)) {
      check(c, tag, 0, err.message);
      spec_codespecs_record_error_free(&err);
      continue;
    }
    char *got = extract_summary(&x);
    check_summary(c, tag, got, som_json_get(k, "expect"));
    free(got);
    char *again = spec_codespecs_extract_to_yaml(&x);
    char t2[600];
    snprintf(t2, sizeof(t2), "%s.roundTrip", tag);
    char *diff = byte_diff(t2, again, yaml);
    check(c, t2, strcmp(again, yaml) == 0, diff);
    free(diff);
    free(again);
    spec_codespecs_extract_free(&x);
  }

  /* 2. A minimal hand-written extract: absent keys read as empty. */
  {
    const SomJson *k = som_json_get(table, "extractMinimal");
    CodeSpecsExtract x;
    CodeSpecsRecordError err;
    spec_codespecs_record_error_init(&err);
    if (spec_codespecs_extract_from_yaml(som_json_str_or(k, "yaml"),
                                         som_json_str_or(k, "source"), &x,
                                         &err)) {
      char *got = extract_summary(&x);
      check_summary(c, "codespecsRecords.extractMinimal", got,
                    som_json_get(k, "expect"));
      free(got);
      spec_codespecs_extract_free(&x);
    } else {
      check(c, "codespecsRecords.extractMinimal", 0, err.message);
    }
    spec_codespecs_record_error_free(&err);
  }

  /* 3. Extract errors. */
  const SomJson *xerrs = som_json_get(table, "extractErrors");
  for (size_t i = 0; i < som_json_array_len(xerrs); i++) {
    const SomJson *k = som_json_array_at(xerrs, i);
    snprintf(tag, sizeof(tag), "codespecsRecords.extractError[%s]",
             som_json_str_or(k, "name"));
    CodeSpecsExtract x;
    CodeSpecsRecordError err;
    spec_codespecs_record_error_init(&err);
    int ok = spec_codespecs_extract_from_yaml(
        som_json_str_or(k, "yaml"), som_json_str_or(k, "source"), &x, &err);
    check_record_error(c, tag, ok, &err, som_json_str_or(k, "messageContains"));
    if (ok)
      spec_codespecs_extract_free(&x);
    spec_codespecs_record_error_free(&err);
  }

  /* 4. Gate records: parse, summary, byte-stable write, valid against the
   * catalogue. */
  const SomJson *records = som_json_get(table, "gateRecords");
  for (size_t i = 0; i < som_json_array_len(records); i++) {
    const SomJson *k = som_json_array_at(records, i);
    const char *yaml = som_json_str_or(k, "yaml");
    snprintf(tag, sizeof(tag), "codespecsRecords.gateRecord[%s]",
             som_json_str_or(k, "name"));
    CodeSpecsGateRecord g;
    CodeSpecsRecordError err;
    spec_codespecs_record_error_init(&err);
    if (!spec_codespecs_gate_record_from_yaml(yaml, NULL, &g, &err)) {
      check(c, tag, 0, err.message);
      spec_codespecs_record_error_free(&err);
      continue;
    }
    char *got = gate_summary(&g);
    check_summary(c, tag, got, som_json_get(k, "expect"));
    free(got);
    char *again = spec_codespecs_gate_record_to_yaml(&g);
    char t2[600];
    snprintf(t2, sizeof(t2), "%s.toYaml", tag);
    char *diff = byte_diff(t2, again, yaml);
    check(c, t2, strcmp(again, yaml) == 0, diff);
    free(diff);
    free(again);
    snprintf(t2, sizeof(t2), "%s.checkAgainst", tag);
    int ok = spec_codespecs_gate_record_check_against(&g, &catalog, NULL, &err);
    check(c, t2, ok, err.message);
    spec_codespecs_record_error_free(&err);
    spec_codespecs_gate_record_free(&g);
  }

  /* 5. Gate writes: built from verdicts, then one recorded with withVerdict. */
  const SomJson *writes = som_json_get(table, "gateWrites");
  for (size_t i = 0; i < som_json_array_len(writes); i++) {
    const SomJson *k = som_json_array_at(writes, i);
    snprintf(tag, sizeof(tag), "codespecsRecords.gateWrite[%s]",
             som_json_str_or(k, "name"));
    CodeSpecsGateRecord g;
    CodeSpecsRecordError err;
    spec_codespecs_record_error_init(&err);
    if (!gate_from_json_list(som_json_get(k, "verdicts"), &g, &err)) {
      check(c, tag, 0, err.message);
      spec_codespecs_record_error_free(&err);
      continue;
    }
    char *yaml = spec_codespecs_gate_record_to_yaml(&g);
    char *diff = byte_diff(tag, yaml, som_json_str_or(k, "yaml"));
    check(c, tag, strcmp(yaml, som_json_str_or(k, "yaml")) == 0, diff);
    free(diff);
    free(yaml);
    const SomJson *then = som_json_get(k, "then");
    if (then != NULL && then->type == SOM_JSON_OBJECT) {
      char t2[600];
      snprintf(t2, sizeof(t2), "%s.then", tag);
      CodeSpecsGateEntry e = gate_entry_json(then);
      CodeSpecsGateRecord g2;
      if (spec_codespecs_gate_record_with_verdict(&g, &e, &g2, &err)) {
        char *y2 = spec_codespecs_gate_record_to_yaml(&g2);
        char *d2 = byte_diff(t2, y2, som_json_str_or(k, "thenYaml"));
        check(c, t2, strcmp(y2, som_json_str_or(k, "thenYaml")) == 0, d2);
        free(d2);
        free(y2);
        spec_codespecs_gate_record_free(&g2);
      } else {
        check(c, t2, 0, err.message);
      }
      gate_entry_json_release(&e);
    }
    spec_codespecs_record_error_free(&err);
    spec_codespecs_gate_record_free(&g);
  }

  /* 6. Gate errors — some only against the catalogue. */
  const SomJson *gerrs = som_json_get(table, "gateErrors");
  for (size_t i = 0; i < som_json_array_len(gerrs); i++) {
    const SomJson *k = som_json_array_at(gerrs, i);
    snprintf(tag, sizeof(tag), "codespecsRecords.gateError[%s]",
             som_json_str_or(k, "name"));
    CodeSpecsGateRecord g;
    CodeSpecsRecordError err;
    spec_codespecs_record_error_init(&err);
    int ok = spec_codespecs_gate_record_from_yaml(som_json_str_or(k, "yaml"),
                                                  NULL, &g, &err);
    if (ok) {
      if (som_json_bool_or(k, "againstCatalog")) {
        ok = spec_codespecs_gate_record_check_against(&g, &catalog, NULL, &err);
      }
      spec_codespecs_gate_record_free(&g);
    }
    check_record_error(c, tag, ok, &err, som_json_str_or(k, "messageContains"));
    spec_codespecs_record_error_free(&err);
  }

  /* 7. Scoping a set of files (an ordered list of [name, text] pairs). */
  const SomJson *scopes = som_json_get(table, "scopeCases");
  for (size_t i = 0; i < som_json_array_len(scopes); i++) {
    const SomJson *k = som_json_array_at(scopes, i);
    snprintf(tag, sizeof(tag), "codespecsRecords.scope[%s]",
             som_json_str_or(k, "name"));
    const SomJson *list = som_json_get(k, "files");
    size_t n = som_json_array_len(list);
    CodeSpecsRecordFile *files =
        n > 0 ? (CodeSpecsRecordFile *)calloc(n, sizeof(CodeSpecsRecordFile))
              : NULL;
    for (size_t f = 0; f < n; f++) {
      const SomJson *pair = som_json_array_at(list, f);
      files[f].name = som_json_as_str(som_json_array_at(pair, 0));
      files[f].text = som_json_as_str(som_json_array_at(pair, 1));
    }
    CodeSpecsExtractSet set;
    CodeSpecsRecordError err;
    spec_codespecs_record_error_init(&err);
    int ok = spec_codespecs_extract_set_from_files(files, n, &set, &err);
    const SomJson *want = som_json_get(k, "expect");
    const char *want_error = som_json_as_str(som_json_get(want, "error"));
    if (want_error != NULL) {
      check_record_error(c, tag, ok, &err, want_error);
      if (!ok) {
        char t2[600];
        snprintf(t2, sizeof(t2), "%s.exactMessage", tag);
        check(c, t2, strcmp(err.message, want_error) == 0, err.message);
      }
    } else if (ok) {
      char *got = scope_summary(&set);
      check_summary(c, tag, got, want);
      free(got);
      /* The lookups agree with the scope. */
      for (size_t x = 0; x < set.extracts.len; x++) {
        const CodeSpecsExtract *ex = &set.extracts.items[x];
        char t2[600];
        snprintf(t2, sizeof(t2), "%s.byArea[%s]", tag, ex->area->code);
        check(c, t2,
              spec_codespecs_extract_set_by_area(&set, ex->area->code) == ex,
              "");
      }
    } else {
      check(c, tag, 0, err.message);
    }
    if (ok)
      spec_codespecs_extract_set_free(&set);
    spec_codespecs_record_error_free(&err);
    free(files);
  }

  /* 8. The lookups across a scoped set: every entry is found by its section id
   * and by its path, and a token no entry carries finds nothing. */
  {
    size_t n = som_json_array_len(reads);
    CodeSpecsRecordFile *files =
        n > 0 ? (CodeSpecsRecordFile *)calloc(n, sizeof(CodeSpecsRecordFile))
              : NULL;
    for (size_t f = 0; f < n; f++) {
      const SomJson *k = som_json_array_at(reads, f);
      files[f].name = som_json_str_or(k, "source");
      files[f].text = som_json_str_or(k, "yaml");
    }
    CodeSpecsExtractSet set;
    CodeSpecsRecordError err;
    spec_codespecs_record_error_init(&err);
    int ok = spec_codespecs_extract_set_from_files(files, n, &set, &err);
    check(c, "codespecsRecords.lookups.read", ok, err.message);
    if (ok) {
      size_t total = 0, by_section = 0, by_path = 0;
      for (size_t x = 0; x < set.extracts.len; x++) {
        const CodeSpecsExtract *ex = &set.extracts.items[x];
        for (size_t e = 0; e < ex->entries_len; e++) {
          const CodeSpecsExtractEntry *entry = &ex->entries[e];
          const CodeSpecsExtractEntry **hits = NULL;
          size_t m = spec_codespecs_extract_set_entries_for_section(
              &set, entry->section_id, &hits);
          for (size_t h = 0; h < m; h++)
            by_section += hits[h] == entry;
          free((void *)hits);
          m = spec_codespecs_extract_set_entries_at_path(&set, entry->path,
                                                         &hits);
          for (size_t h = 0; h < m; h++)
            by_path += hits[h] == entry;
          free((void *)hits);
          total++;
        }
      }
      check(c, "codespecsRecords.lookups.entriesForSection",
            total > 0 && by_section == total, "");
      check(c, "codespecsRecords.lookups.entriesAtPath",
            total > 0 && by_path == total, "");
      const CodeSpecsExtractEntry **none = NULL;
      check(c, "codespecsRecords.lookups.none",
            spec_codespecs_extract_set_entries_for_section(&set, "NO-SUCH",
                                                           &none) == 0 &&
                none == NULL,
            "");
      check(c, "codespecsRecords.lookups.byArea.missing",
            spec_codespecs_extract_set_by_area(&set, "CE-NONE") == NULL, "");
      spec_codespecs_extract_set_free(&set);
    }
    spec_codespecs_record_error_free(&err);
    free(files);
  }

  spec_codespecs_area_catalog_free(&catalog);
  som_json_free(extract_table);
  som_json_free(table);
}

/* The cursor's laziness and its view of a **mutating** document: the script
 * removes a list item between opening a cursor and draining it, and the removed
 * item must not surface. */
static void test_cursor(Checker *c, const SpecModel *model) {
  SpecDocument doc;
  fresh_document(&doc);
  SpecQueryEngine engine = spec_query_engine_make(model, &doc);
  SomJson *steps = read_json("cursor_cases.json");
  size_t n = som_json_array_len(steps);

  /* The open cursor and the state it borrows: the query's strings point into
   * `steps`, its kinds at `kinds`, so both outlive every cursor here. */
  SpecQuery q;
  SomStrList kinds;
  som_strlist_init(&kinds);
  SpecQueryCursor cur;
  int open = 0;

  for (size_t i = 0; i < n; i++) {
    const SomJson *s = som_json_array_at(steps, i);
    const char *op = som_json_str_or(s, "op");
    char tag[512], detail[2048];
    snprintf(tag, sizeof(tag), "cursor[%zu].%s", i, op);

    if (strcmp(op, "open") == 0) {
      if (open) {
        spec_query_cursor_free(&cur);
        open = 0;
      }
      som_strlist_free(&kinds);
      query_from_json(som_json_get(s, "query"), &q, &kinds);
      SomPatternError perr;
      som_pattern_error_init(&perr);
      open = spec_query_engine_query(&engine, &q, &cur, &perr);
      check(c, tag, open,
            perr.message != NULL ? perr.message : "pattern refused");
      som_pattern_error_free(&perr);
    } else if (strcmp(op, "count") == 0) {
      long long want = -1;
      som_json_as_i64(som_json_get(s, "expect"), &want);
      long long gotc = open ? (long long)spec_query_cursor_count(&cur) : -1;
      snprintf(detail, sizeof(detail), "%lld != %lld", gotc, want);
      check(c, tag, gotc == want, detail);
    } else if (strcmp(op, "take") == 0 || strcmp(op, "toList") == 0) {
      SpecQueryMatchList matches;
      spec_query_match_list_init(&matches);
      if (open) {
        if (strcmp(op, "take") == 0) {
          long long take = 0;
          som_json_as_i64(som_json_get(s, "n"), &take);
          spec_query_cursor_take(&cur, take < 0 ? 0 : (size_t)take, &matches);
        } else {
          spec_query_cursor_to_list(&cur, &matches);
        }
      }
      SomStrList gotp;
      som_strlist_init(&gotp);
      for (size_t j = 0; j < matches.len; j++) {
        som_strlist_push_copy(&gotp, matches.items[j].path);
      }
      spec_query_match_list_free(&matches);
      SomStrList wantp;
      json_str_list(som_json_get(s, "expect"), &wantp);
      char *gj = som_strlist_join(&gotp, ",");
      char *wj = som_strlist_join(&wantp, ",");
      snprintf(detail, sizeof(detail), "%s != %s", gj, wj);
      check(c, tag, strlist_eq(&gotp, &wantp), detail);
      free(gj);
      free(wj);
      som_strlist_free(&gotp);
      som_strlist_free(&wantp);
    } else if (strcmp(op, "next") == 0) {
      SpecQueryMatch m;
      int has = open ? spec_query_cursor_next(&cur, &m) : 0;
      const char *gotp = has ? m.path : K_NULL_TEXT;
      const char *wantp = json_opt_text(som_json_get(s, "expect"));
      snprintf(detail, sizeof(detail), "%s != %s", gotp, wantp);
      check(c, tag, strcmp(gotp, wantp) == 0, detail);
      if (has) {
        spec_query_match_free(&m);
      }
    } else if (strcmp(op, "removeListItem") == 0) {
      const char *item_path = som_json_str_or(s, "itemPath");
      char t[544];
      snprintf(t, sizeof(t), "%s %s", tag, item_path);
      check(c, t, spec_document_remove_list_item(&doc, item_path), item_path);
    } else {
      char t2[544];
      snprintf(t2, sizeof(t2), "%s.unknown", tag);
      check(c, t2, 0, op);
    }
  }

  if (open) {
    spec_query_cursor_free(&cur);
  }
  som_strlist_free(&kinds);
  som_json_free(steps);
  spec_document_free(&doc);
}

/* llm_and_d4rt_tools.md §5: the stateless rule check. Every probe runs against
 * a *freshly built* document, so an accepted add in one case cannot change the
 * verdict of the next. A rejection is asserted on its code and the pair it
 * names — not on the message text, which is prose and not part of the contract.
 */
static void test_node_creation_cases(Checker *c, const SpecModel *model) {
  SomJson *cases = read_json("node_creation_cases.json");
  size_t n = som_json_array_len(cases);
  int covered[SPEC_CREATION_ALL_CODES_COUNT] = {0};

  for (size_t i = 0; i < n; i++) {
    const SomJson *k = som_json_array_at(cases, i);
    const char *name = som_json_str_or(k, "name");
    const char *parent_path = som_json_str_or(k, "parentPath");
    const char *child_segment = som_json_str_or(k, "childSegment");
    /* An absent `itemId` is "no id proposed", not the empty id. */
    const char *item_id = som_json_as_str(som_json_get(k, "itemId"));

    SpecDocument doc;
    fresh_document(&doc);
    SpecCreationError err;
    spec_check_add_node(model, &doc, parent_path, child_segment, item_id, &err);
    spec_document_free(&doc);

    int accepted = som_json_bool_or(k, "accepted");
    int ok = spec_creation_error_is_ok(&err);
    char tag[512], detail[1024];
    char *shown =
        ok ? som_strdup("accepted") : spec_creation_error_string(&err);
    snprintf(tag, sizeof(tag), "nodeCreation[%s].accepted", name);
    check(c, tag, ok == accepted, shown);
    free(shown);
    if (accepted || ok) {
      spec_creation_error_free(&err);
      continue;
    }

    const char *want_code = som_json_str_or(k, "code");
    const char *got_code = spec_creation_code_name(err.code);
    for (size_t r = 0; r < SPEC_CREATION_ALL_CODES_COUNT; r++) {
      if (strcmp(spec_creation_code_name(SPEC_CREATION_ALL_CODES[r]),
                 want_code) == 0) {
        covered[r] = 1;
      }
    }
    snprintf(tag, sizeof(tag), "nodeCreation[%s].code", name);
    snprintf(detail, sizeof(detail), "%s != %s", got_code, want_code);
    check(c, tag, strcmp(got_code, want_code) == 0, detail);
    snprintf(tag, sizeof(tag), "nodeCreation[%s].parentPath", name);
    check(c, tag,
          err.parent_path != NULL && strcmp(err.parent_path, parent_path) == 0,
          err.parent_path != NULL ? err.parent_path : "");
    snprintf(tag, sizeof(tag), "nodeCreation[%s].childSegment", name);
    check(c, tag,
          err.child_segment != NULL &&
              strcmp(err.child_segment, child_segment) == 0,
          err.child_segment != NULL ? err.child_segment : "");
    spec_creation_error_free(&err);
  }

  SomBuf uncovered;
  som_buf_init(&uncovered);
  for (size_t r = 0; r < SPEC_CREATION_ALL_CODES_COUNT; r++) {
    if (covered[r])
      continue;
    if (uncovered.len > 0)
      som_buf_putc(&uncovered, ',');
    som_buf_puts(&uncovered,
                 spec_creation_code_name(SPEC_CREATION_ALL_CODES[r]));
  }
  char *uncovered_s = som_buf_take(&uncovered);
  char cov_detail[512];
  snprintf(cov_detail, sizeof(cov_detail), "uncovered: %s", uncovered_s);
  check(c, "nodeCreation.codeCoverage", uncovered_s[0] == '\0', cov_detail);
  free(uncovered_s);

  som_json_free(cases);
}

/* The stateful companion: one document, each add building on the last, then the
 * whole document state compared as canonical JSON. */
static void test_node_creation_script(Checker *c, const SpecModel *model) {
  SpecDocument doc;
  fresh_document(&doc);
  SpecNodeCreator creator = spec_node_creator_make(model, &doc);
  SomJson *steps = read_json("node_creation_script.json");
  size_t n = som_json_array_len(steps);

  for (size_t i = 0; i < n; i++) {
    const SomJson *s = som_json_array_at(steps, i);
    const char *op = som_json_str_or(s, "op");
    char tag[512], detail[2048];
    snprintf(tag, sizeof(tag), "nodeScript[%zu].%s", i, op);

    if (strcmp(op, "add") == 0 || strcmp(op, "addThrows") == 0) {
      const char *parent_path = som_json_str_or(s, "parentPath");
      const char *child_segment = som_json_str_or(s, "childSegment");
      const char *item_id = som_json_as_str(som_json_get(s, "itemId"));
      /* `addThrows` names no date: the gate rejects before an id is minted, so
       * any valid date does — the corpus's own 2026-03-04. */
      long long month = 3, day = 4;
      som_json_as_i64(som_json_get(s, "month"), &month);
      som_json_as_i64(som_json_get(s, "day"), &day);

      char *path = NULL;
      SpecCreationError err;
      spec_creation_error_init(&err);
      int ok = spec_node_creator_add(&creator, parent_path, child_segment,
                                     item_id, month, day, &path, &err);

      if (strcmp(op, "addThrows") == 0) {
        const char *want_code = som_json_str_or(s, "expectCode");
        const char *got_code = spec_creation_code_name(err.code);
        snprintf(detail, sizeof(detail), "%s != %s",
                 ok ? "(accepted)" : got_code, want_code);
        check(c, tag, !ok && strcmp(got_code, want_code) == 0, detail);
      } else {
        char t[544];
        snprintf(t, sizeof(t), "%s.path", tag);
        const char *want_path = som_json_str_or(s, "expectPath");
        snprintf(detail, sizeof(detail), "%s != %s",
                 path != NULL ? path : "(rejected)", want_path);
        check(c, t, ok && path != NULL && strcmp(path, want_path) == 0, detail);
        if (ok && path != NULL) {
          snprintf(t, sizeof(t), "%s.id", tag);
          const char *got_id =
              opt_text(spec_document_item_section_id(&doc, path));
          const char *want_id = json_opt_text(som_json_get(s, "expectId"));
          snprintf(detail, sizeof(detail), "%s != %s", got_id, want_id);
          check(c, t, strcmp(got_id, want_id) == 0, detail);
        }
      }
      free(path);
      spec_creation_error_free(&err);
    } else if (strcmp(op, "finalState") == 0) {
      DocumentJson dj;
      spec_document_to_json(&doc, &dj);
      char *got = document_json_to_canonical_json(&dj);
      DocumentJson want_state;
      document_json_from_json(som_json_get(s, "expect"), &want_state);
      char *want = document_json_to_canonical_json(&want_state);
      char *diff = byte_diff("finalState", got, want);
      check(c, tag, strcmp(got, want) == 0, diff);
      free(diff);
      free(got);
      free(want);
      document_json_free(&dj);
      document_json_free(&want_state);
    } else {
      char t2[544];
      snprintf(t2, sizeof(t2), "%s.unknown", tag);
      check(c, t2, 0, op);
    }
  }

  som_json_free(steps);
  spec_document_free(&doc);
}

/* ---- assembling a document from fragments (spec_document_assembly) ------- */

/* Canonical JSON of a document's plain-data stores. Owned result. */
static char *doc_canonical(const SpecDocument *doc) {
  DocumentJson dj;
  spec_document_to_json(doc, &dj);
  char *s = document_json_to_canonical_json(&dj);
  document_json_free(&dj);
  return s;
}

/* Canonical JSON of a corpus `toJson()` value. Owned result. */
static char *state_canonical(const SomJson *v) {
  DocumentJson dj;
  document_json_from_json(v, &dj);
  char *s = document_json_to_canonical_json(&dj);
  document_json_free(&dj);
  return s;
}

/* assembly_cases.json, run like the Dart reference's `_runAssemblyCase`: each
 * fragment state is loaded into a fresh document, the ordered fragments are
 * assembled, and `ok`, the document (as toJson) and every overlap — store,
 * path, field, fragments and message — must match `expect`. */
static void test_assembly(Checker *c) {
  SomJson *table = read_json("assembly_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "assembly.cases", n > 0, "no cases in assembly_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char label[512];
    snprintf(label, sizeof(label), "assembly[%s]",
             som_json_str_or(kase, "name"));
    const SomJson *frags = som_json_get(kase, "fragments");
    size_t fn = som_json_array_len(frags);
    SpecDocument *docs =
        (SpecDocument *)calloc(fn ? fn : 1, sizeof(SpecDocument));
    SpecAssemblyFragment *fragments = (SpecAssemblyFragment *)calloc(
        fn ? fn : 1, sizeof(SpecAssemblyFragment));
    for (size_t f = 0; f < fn; f++) {
      const SomJson *pair = som_json_array_at(frags, f);
      DocumentJson state;
      document_json_from_json(som_json_array_at(pair, 1), &state);
      doc_from_state(&docs[f], &state);
      document_json_free(&state);
      fragments[f].name = som_json_as_str(som_json_array_at(pair, 0));
      fragments[f].document = &docs[f];
    }
    SpecDocumentAssembly result;
    spec_document_assemble(fragments, fn, &result);

    const SomJson *expect = som_json_get(kase, "expect");
    char tag[640];
    int want_ok = som_json_bool_or(expect, "ok");
    int got_ok = spec_document_assembly_ok(&result);
    snprintf(tag, sizeof(tag), "%s.ok", label);
    check(c, tag, got_ok == want_ok, got_ok ? "got true" : "got false");

    const SomJson *want_doc = som_json_get(expect, "document");
    snprintf(tag, sizeof(tag), "%s.document", label);
    if (want_doc == NULL || want_doc->type == SOM_JSON_NULL) {
      check(c, tag, result.document == NULL, "expected no document");
    } else if (result.document == NULL) {
      check(c, tag, 0, "expected a document, got none");
    } else {
      char *got = doc_canonical(result.document);
      char *want = state_canonical(want_doc);
      char *d = byte_diff(tag, got, want);
      check(c, tag, strcmp(got, want) == 0, d);
      free(d);
      if (i == 0) {
        /* The first case's fragments were cut from `whole`: assembled, they
         * are the whole again. */
        char *whole = state_canonical(som_json_get(table, "whole"));
        snprintf(tag, sizeof(tag), "%s.whole", label);
        check(c, tag, strcmp(got, whole) == 0, "differs from `whole`");
        free(whole);
      }
      free(got);
      free(want);
    }

    const SomJson *want_ov = som_json_get(expect, "overlaps");
    size_t wn = som_json_array_len(want_ov);
    snprintf(tag, sizeof(tag), "%s.overlaps", label);
    char detail[128];
    snprintf(detail, sizeof(detail), "got %zu want %zu", result.overlaps_len,
             wn);
    check(c, tag, result.overlaps_len == wn, detail);
    for (size_t k = 0; k < wn && k < result.overlaps_len; k++) {
      const SomJson *w = som_json_array_at(want_ov, k);
      const SpecAssemblyOverlap *o = &result.overlaps[k];
      snprintf(tag, sizeof(tag), "%s.overlaps[%zu].store", label, k);
      check_opt_str(c, tag, o->store, w, "store");
      snprintf(tag, sizeof(tag), "%s.overlaps[%zu].path", label, k);
      check_opt_str(c, tag, o->path, w, "path");
      snprintf(tag, sizeof(tag), "%s.overlaps[%zu].field", label, k);
      check_opt_str(c, tag, o->field, w, "field");
      SomStrList want_frags;
      json_str_list(som_json_get(w, "fragments"), &want_frags);
      snprintf(tag, sizeof(tag), "%s.overlaps[%zu].fragments", label, k);
      char *gj = som_strlist_join(&o->fragments, ",");
      check(c, tag, strlist_eq(&o->fragments, &want_frags), gj);
      free(gj);
      som_strlist_free(&want_frags);
      char *msg = spec_assembly_overlap_message(o);
      snprintf(tag, sizeof(tag), "%s.overlaps[%zu].message", label, k);
      check_opt_str(c, tag, msg, w, "message");
      free(msg);
    }

    spec_document_assembly_free(&result);
    for (size_t f = 0; f < fn; f++) {
      spec_document_free(&docs[f]);
    }
    free(docs);
    free(fragments);
  }
  som_json_free(table);
}

/* ---- moving a list item (spec_document_move_list_item, vsctsa44) -------- */

/* Asserts parallel `keys` / `vals` lists equal the JSON object `want` as a
 * map (order-insensitive, like the Dart reference's map equality). */
static void check_pairs(Checker *c, const char *tag, const SomStrList *keys,
                        const SomStrList *vals, const SomJson *want) {
  SomMap got;
  som_map_init(&got);
  for (size_t i = 0; i < keys->len; i++) {
    som_map_set(&got, keys->items[i], vals->items[i]);
  }
  int eq = keys->len == got.len && want != NULL &&
           want->type == SOM_JSON_OBJECT && want->as.object.len == got.len;
  for (size_t i = 0; eq && i < want->as.object.len; i++) {
    const SomJsonMember *m = &want->as.object.members[i];
    const char *g = som_map_get(&got, m->key);
    const char *w = som_json_as_str(m->value);
    eq = g != NULL && w != NULL && strcmp(g, w) == 0;
  }
  SomBuf b;
  som_buf_init(&b);
  for (size_t i = 0; i < got.len; i++) {
    som_buf_puts(&b, got.entries[i].key);
    som_buf_puts(&b, "=");
    som_buf_puts(&b, got.entries[i].val);
    som_buf_puts(&b, ";");
  }
  char *detail = som_buf_take(&b);
  check(c, tag, eq, detail);
  free(detail);
  som_map_free(&got);
}

/* The `review:` pass of `v` as written (entries sorted), for comparing two
 * review maps as maps. Owned result. */
static char *review_text(const YamlValue *v) {
  SomBuf b;
  som_buf_init(&b);
  spec_yaml_write_review_pass(&b, v);
  return som_buf_take(&b);
}

/* list_move_cases.json, run like the Dart reference's `_runListMoveCase`:
 * each case loads its state, moves the item, and the outcome — the moved
 * path, renames, pins and resulting document, or the refusal's name — must
 * match `expect`. Each review case re-keys a review map by the renames. */
static void test_list_move(Checker *c, const SpecModel *model) {
  SomJson *table = read_json("list_move_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "listMove.cases", n > 0, "no cases in list_move_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char label[512];
    snprintf(label, sizeof(label), "listMove[%s]",
             som_json_str_or(kase, "name"));
    DocumentJson state;
    document_json_from_json(som_json_get(kase, "state"), &state);
    SpecDocument doc;
    doc_from_state(&doc, &state);
    document_json_free(&state);

    const SomJson *move = som_json_get(kase, "move");
    long long to_index = 0;
    som_json_as_i64(som_json_get(move, "toIndex"), &to_index);
    SpecListItemMove result;
    SpecListMoveError err;
    spec_list_move_error_init(&err);
    int got_ok = spec_document_move_list_item(
        &doc, model, som_json_str_or(move, "itemPath"), to_index,
        som_json_as_str(som_json_get(move, "toList")), &result, &err);

    const SomJson *expect = som_json_get(kase, "expect");
    char tag[640];
    int want_ok = som_json_bool_or(expect, "ok");
    snprintf(tag, sizeof(tag), "%s.ok", label);
    check(c, tag, got_ok == want_ok,
          got_ok ? "got ok" : spec_list_move_error_name(err.kind));
    if (want_ok && got_ok) {
      snprintf(tag, sizeof(tag), "%s.path", label);
      check_opt_str(c, tag, result.path, expect, "path");
      snprintf(tag, sizeof(tag), "%s.renamed", label);
      check_pairs(c, tag, &result.renamed_from, &result.renamed_to,
                  som_json_get(expect, "renamed"));
      snprintf(tag, sizeof(tag), "%s.pinnedIds", label);
      check_pairs(c, tag, &result.pinned_paths, &result.pinned_ids,
                  som_json_get(expect, "pinnedIds"));
      char *got = doc_canonical(&doc);
      char *want = state_canonical(som_json_get(expect, "document"));
      snprintf(tag, sizeof(tag), "%s.document", label);
      char *d = byte_diff(tag, got, want);
      check(c, tag, strcmp(got, want) == 0, d);
      free(d);
      free(got);
      free(want);
    } else if (!want_ok && !got_ok) {
      snprintf(tag, sizeof(tag), "%s.error", label);
      check_opt_str(c, tag, spec_list_move_error_name(err.kind), expect,
                    "error");
      snprintf(tag, sizeof(tag), "%s.unchanged", label);
      char *got = doc_canonical(&doc);
      char *want = state_canonical(som_json_get(kase, "state"));
      check(c, tag, strcmp(got, want) == 0,
            "a refused move changed the document");
      free(got);
      free(want);
    }
    spec_list_item_move_free(&result);
    spec_list_move_error_free(&err);
    spec_document_free(&doc);
  }

  const SomJson *review_cases = som_json_get(table, "reviewCases");
  size_t rn = som_json_array_len(review_cases);
  check(c, "listMove.reviewCases", rn > 0, "no reviewCases");
  for (size_t i = 0; i < rn; i++) {
    const SomJson *kase = som_json_array_at(review_cases, i);
    char tag[640];
    snprintf(tag, sizeof(tag), "listMove.review[%s]",
             som_json_str_or(kase, "name"));
    SomStrList from, to;
    som_strlist_init(&from);
    som_strlist_init(&to);
    const SomJson *renamed = som_json_get(kase, "renamed");
    for (size_t k = 0; renamed != NULL && renamed->type == SOM_JSON_OBJECT &&
                       k < renamed->as.object.len;
         k++) {
      const SomJsonMember *m = &renamed->as.object.members[k];
      som_strlist_push_copy(&from, m->key);
      som_strlist_push_copy(&to, som_json_as_str(m->value));
    }
    YamlValue *review = yaml_value_from_json(som_json_get(kase, "review"));
    YamlValue *want = yaml_value_from_json(som_json_get(kase, "expect"));
    YamlValue *got = spec_yaml_rekey_review(review, &from, &to);
    char *gt = review_text(got);
    char *wt = review_text(want);
    int same_len = got->as.map.len == want->as.map.len;
    char *d = byte_diff(tag, gt, wt);
    check(c, tag, same_len && strcmp(gt, wt) == 0, d);
    free(d);
    free(gt);
    free(wt);
    yaml_value_free(got);
    yaml_value_free(want);
    yaml_value_free(review);
    som_strlist_free(&from);
    som_strlist_free(&to);
  }
  som_json_free(table);
}

/* ---- review annotations (spec_review_annotations, SOM §11.9) ------------- */

/* `v` as JSON text with every object's keys byte-sorted, so two values compare
 * structurally (JSON equality) by comparing their texts. */
static int cmp_member(const void *a, const void *b) {
  return strcmp((*(const SomJsonMember *const *)a)->key,
                (*(const SomJsonMember *const *)b)->key);
}

static void json_canon_into(SomBuf *b, const SomJson *v) {
  if (v == NULL || v->type != SOM_JSON_OBJECT) {
    if (v != NULL && v->type == SOM_JSON_ARRAY) {
      som_buf_putc(b, '[');
      for (size_t i = 0; i < v->as.array.len; i++) {
        if (i > 0)
          som_buf_putc(b, ',');
        json_canon_into(b, v->as.array.items[i]);
      }
      som_buf_putc(b, ']');
      return;
    }
    json_text_into(b, v);
    return;
  }
  size_t n = v->as.object.len;
  const SomJsonMember **ms =
      (const SomJsonMember **)malloc((n ? n : 1) * sizeof(SomJsonMember *));
  for (size_t i = 0; i < n; i++)
    ms[i] = &v->as.object.members[i];
  qsort(ms, n, sizeof(SomJsonMember *), cmp_member);
  som_buf_putc(b, '{');
  for (size_t i = 0; i < n; i++) {
    if (i > 0)
      som_buf_putc(b, ',');
    char *q = som_json_encode_str(ms[i]->key);
    som_buf_puts(b, q);
    free(q);
    som_buf_putc(b, ':');
    json_canon_into(b, ms[i]->value);
  }
  som_buf_putc(b, '}');
  free(ms);
}

static char *json_canon(const SomJson *v) {
  SomBuf b;
  som_buf_init(&b);
  json_canon_into(&b, v);
  return som_buf_take(&b);
}

/* The canonical form of JSON `text` this runner wrote. Owned. */
static char *json_text_canon(const char *text) {
  char *err = NULL;
  SomJson *v = som_json_parse(text, &err);
  if (v == NULL) {
    char *s = som_strdup(err ? err : "(unparsable)");
    free(err);
    return s;
  }
  char *s = json_canon(v);
  som_json_free(v);
  return s;
}

static const char *json_opt_str(const SomJson *o, const char *key) {
  return som_json_as_str(som_json_get(o, key));
}

static long long json_i64_or(const SomJson *o, const char *key, long long d) {
  long long v;
  return som_json_as_i64(som_json_get(o, key), &v) ? v : d;
}

/* A `SpecQuestionDraft` borrowing from the corpus JSON; `*options` owned. */
static SpecQuestionDraft draft_from_json(const SomJson *j,
                                         const char ***options) {
  SpecQuestionDraft d;
  memset(&d, 0, sizeof(d));
  d.id = som_json_str_or(j, "id");
  d.topic = som_json_str_or(j, "topic");
  d.text = som_json_str_or(j, "text");
  const SomJson *opts = som_json_get(j, "options");
  size_t n = som_json_array_len(opts);
  *options = (const char **)calloc(n ? n : 1, sizeof(char *));
  for (size_t i = 0; i < n; i++) {
    const char *s = som_json_as_str(som_json_array_at(opts, i));
    (*options)[i] = s ? s : "";
  }
  d.options = *options;
  d.options_len = n;
  d.recommendation = json_opt_str(j, "recommendation");
  d.assumption = json_opt_str(j, "assumption");
  d.starred = som_json_bool_or(j, "starred");
  d.recommended = json_opt_str(j, "recommended");
  return d;
}

#include "conformance_links.h"
#include "conformance_document_set.h"
#include "conformance_rendition.h"

/* Runs one op; returns its result as JSON text (owned) — `{"error":true}`
 * when it raised the annotation error. For `strip` writes the stripped
 * document into `*stripped` (owned) instead and returns NULL. `team` renders
 * the results in the extended form `team_annotation_cases.json` pins (SOM
 * §11.9.8). */
static char *run_annotation_op(const SpecModel *model, const SomMetaTree *tree,
                               SpecReviewAnnotations *api, const SomJson *op,
                               SpecDocument **stripped, int team) {
  const char *name = som_json_str_or(op, "op");
  SpecReviewAnnotationError err;
  spec_review_annotation_error_init(&err);
  SomBuf b;
  som_buf_init(&b);
  int ok = 1;
  if (strcmp(name, "list") == 0) {
    SpecReviewAnnotationList l;
    spec_review_annotations_list(api, &l);
    som_buf_putc(&b, '[');
    for (size_t i = 0; i < l.len; i++) {
      if (i > 0)
        som_buf_putc(&b, ',');
      char *j = team ? spec_review_annotation_to_team_json(&l.items[i])
                     : spec_review_annotation_to_json(&l.items[i]);
      som_buf_puts(&b, j);
      free(j);
    }
    som_buf_putc(&b, ']');
    spec_review_annotation_list_free(&l);
  } else if (strcmp(name, "counts") == 0) {
    SpecReviewAnnotationCounts c = spec_review_annotations_counts(api);
    char *j = team ? spec_review_annotation_counts_to_team_json(&c)
                   : spec_review_annotation_counts_to_json(&c);
    som_buf_puts(&b, j);
    free(j);
  } else if (strcmp(name, "nextId") == 0) {
    char *id = spec_review_annotations_next_comment_id(
        api, json_i64_or(op, "floor", 0));
    char *q = som_json_encode_str(id);
    som_buf_puts(&b, q);
    free(q);
    free(id);
  } else if (strcmp(name, "assignIds") == 0) {
    SomStrList ids;
    spec_review_annotations_assign_comment_ids(api, json_i64_or(op, "floor", 0),
                                               &ids);
    som_buf_putc(&b, '[');
    for (size_t i = 0; i < ids.len; i++) {
      if (i > 0)
        som_buf_putc(&b, ',');
      char *q = som_json_encode_str(ids.items[i]);
      som_buf_puts(&b, q);
      free(q);
    }
    som_buf_putc(&b, ']');
    som_strlist_free(&ids);
  } else if (strcmp(name, "insertComment") == 0) {
    char *id = spec_review_annotations_insert_comment(
        api, som_json_str_or(op, "path"), json_opt_str(op, "field"),
        json_i64_or(op, "afterParagraph", 0), som_json_str_or(op, "text"),
        json_opt_str(op, "author"), json_opt_str(op, "id"),
        json_opt_str(op, "at"), &err);
    if (id == NULL) {
      ok = 0;
    } else {
      char *q = som_json_encode_str(id);
      som_buf_puts(&b, q);
      free(q);
      free(id);
    }
  } else if (strcmp(name, "insertQuestion") == 0) {
    const char **opts = NULL;
    SpecQuestionDraft d = draft_from_json(som_json_get(op, "question"), &opts);
    ok = spec_review_annotations_insert_question(
        api, som_json_str_or(op, "path"), json_opt_str(op, "field"),
        json_i64_or(op, "afterParagraph", 0), &d, json_opt_str(op, "at"), &err);
    free(opts);
    som_buf_puts(&b, "null");
  } else if (strcmp(name, "insertQuestionAfterComment") == 0) {
    const char **opts = NULL;
    SpecQuestionDraft d = draft_from_json(som_json_get(op, "question"), &opts);
    ok = spec_review_annotations_insert_question_after_comment(
        api, som_json_str_or(op, "commentId"), &d, json_opt_str(op, "at"),
        &err);
    free(opts);
    som_buf_puts(&b, "null");
  } else if (strcmp(name, "setAnswer") == 0) {
    const char *author = json_opt_str(op, "author");
    ok = author != NULL
             ? spec_review_annotations_set_member_answer(
                   api, som_json_str_or(op, "id"), author,
                   som_json_str_or(op, "answer"), json_opt_str(op, "at"), &err)
             : spec_review_annotations_set_answer(
                   api, som_json_str_or(op, "id"),
                   som_json_str_or(op, "answer"), json_opt_str(op, "at"), &err);
    som_buf_puts(&b, "null");
  } else if (strcmp(name, "editComment") == 0) {
    ok = spec_review_annotations_edit_comment(api, som_json_str_or(op, "id"),
                                              som_json_str_or(op, "text"),
                                              json_opt_str(op, "at"), &err);
    som_buf_puts(&b, "null");
  } else if (strcmp(name, "resolve") == 0) {
    ok = spec_review_annotations_resolve(api, som_json_str_or(op, "id"), &err);
    som_buf_puts(&b, "null");
  } else if (strcmp(name, "applyMark") == 0) {
    int accept = 1;
    som_json_as_bool(som_json_get(op, "accept"), &accept);
    ok = spec_review_annotations_apply_mark(
        api, som_json_str_or(op, "path"), json_opt_str(op, "field"),
        json_i64_or(op, "index", 0), accept, &err);
    som_buf_puts(&b, "null");
  } else if (strcmp(name, "commentChange") == 0 ||
             strcmp(name, "editMarkComment") == 0) {
    const char *rev = json_opt_str(op, "revision");
    char *current = NULL;
    if (rev != NULL && strcmp(rev, "@current") == 0) {
      current = spec_review_annotations_revision(api);
      rev = current;
    }
    if (strcmp(name, "commentChange") == 0) {
      char *id = spec_review_annotations_comment_change(
          api, som_json_str_or(op, "id"), som_json_str_or(op, "text"),
          json_opt_str(op, "author"), rev, json_opt_str(op, "at"), &err);
      if (id == NULL) {
        ok = 0;
      } else {
        char *q = som_json_encode_str(id);
        som_buf_puts(&b, q);
        free(q);
        free(id);
      }
    } else {
      ok = spec_review_annotations_edit_mark_comment(
          api, som_json_str_or(op, "id"), som_json_str_or(op, "text"), rev,
          json_opt_str(op, "at"), &err);
      som_buf_puts(&b, "null");
    }
    free(current);
  } else if (strcmp(name, "revision") == 0) {
    char *rev = spec_review_annotations_revision(api);
    char *q = som_json_encode_str(rev);
    som_buf_puts(&b, q);
    free(q);
    free(rev);
  } else if (strcmp(name, "paragraphs") == 0) {
    SpecParagraphList l;
    ok = spec_review_annotations_paragraphs(
        api, som_json_str_or(op, "path"), json_opt_str(op, "field"), &l, &err);
    som_buf_putc(&b, '[');
    for (size_t i = 0; i < l.len; i++) {
      if (i > 0)
        som_buf_putc(&b, ',');
      char *j = spec_paragraph_to_json(&l.items[i]);
      som_buf_puts(&b, j);
      free(j);
    }
    som_buf_putc(&b, ']');
    spec_paragraph_list_free(&l);
  } else if (strcmp(name, "listMarks") == 0) {
    SpecMarkEntryList l;
    spec_review_annotations_list_marks(api, json_opt_str(op, "path"), &l);
    som_buf_putc(&b, '[');
    for (size_t i = 0; i < l.len; i++) {
      if (i > 0)
        som_buf_putc(&b, ',');
      char *j = team ? spec_mark_entry_to_team_json(&l.items[i])
                     : spec_mark_entry_to_json(&l.items[i]);
      som_buf_puts(&b, j);
      free(j);
    }
    som_buf_putc(&b, ']');
    spec_mark_entry_list_free(&l);
  } else if (strcmp(name, "decideMarks") == 0 ||
             strcmp(name, "acceptAll") == 0 || strcmp(name, "rejectAll") == 0 ||
             strcmp(name, "removeAll") == 0) {
    SpecMarkReport report;
    if (strcmp(name, "decideMarks") == 0) {
      const SomJson *ds = som_json_get(op, "decisions");
      size_t dn =
          (ds != NULL && ds->type == SOM_JSON_OBJECT) ? ds->as.object.len : 0;
      SpecMarkDecisionItem *items =
          (SpecMarkDecisionItem *)calloc(dn ? dn : 1, sizeof(*items));
      for (size_t i = 0; i < dn; i++) {
        items[i].id = ds->as.object.members[i].key;
        const char *dname = som_json_as_str(ds->as.object.members[i].value);
        if (!spec_mark_decision_parse(dname, &items[i].decision)) {
          fprintf(stderr, "unknown mark decision %s\n", dname ? dname : "");
          exit(2);
        }
      }
      const char *rev = json_opt_str(op, "revision");
      char *current = NULL;
      if (rev != NULL && strcmp(rev, "@current") == 0) {
        current = spec_review_annotations_revision(api);
        rev = current;
      }
      ok = spec_review_annotations_decide_marks(api, items, dn, rev, &report,
                                                &err);
      free(current);
      free(items);
    } else if (strcmp(name, "acceptAll") == 0) {
      spec_review_annotations_accept_all_marks(api, json_opt_str(op, "path"),
                                               &report);
    } else if (strcmp(name, "rejectAll") == 0) {
      spec_review_annotations_reject_all_marks(api, json_opt_str(op, "path"),
                                               &report);
    } else {
      ok = spec_review_annotations_remove_all_annotations(api, &report, &err);
    }
    char *j = team ? spec_mark_report_to_team_json(&report)
                   : spec_mark_report_to_json(&report);
    som_buf_puts(&b, j);
    free(j);
    spec_mark_report_free(&report);
  } else if (strcmp(name, "setMarked") == 0 ||
             strcmp(name, "markAgainst") == 0) {
    SpecMarkedChange mc;
    ok = strcmp(name, "setMarked") == 0
             ? spec_review_annotations_set_marked(
                   api, som_json_str_or(op, "path"), json_opt_str(op, "field"),
                   som_json_str_or(op, "text"), json_opt_str(op, "author"),
                   json_opt_str(op, "at"), &mc, &err)
             : spec_review_annotations_mark_against(
                   api, som_json_str_or(op, "path"), json_opt_str(op, "field"),
                   som_json_str_or(op, "earlier"), json_opt_str(op, "author"),
                   json_opt_str(op, "at"), &mc, &err);
    if (ok) {
      char *j = spec_marked_change_to_json(&mc);
      som_buf_puts(&b, j);
      free(j);
    }
    spec_marked_change_free(&mc);
  } else if (strcmp(name, "validate") == 0) {
    /* The instance tier's findings as `{path, code}`: a marked typed value
     * is read as its old value (SOM §11.9.3). */
    char *j = lk_validate_pairs(model, api->doc);
    som_buf_puts(&b, j);
    free(j);
  } else if (strcmp(name, "typedRead") == 0) {
    /* The typed reading of one value, as the typed accessors read it. */
    char *j = lk_typed_read(model, api->doc, op);
    som_buf_puts(&b, j);
    free(j);
  } else if (strcmp(name, "strip") == 0) {
    *stripped = spec_review_annotations_stripped(api);
    som_buf_free(&b);
    return NULL;
  } else if (strcmp(name, "roundTrip") == 0) {
    char *before = doc_canonical(api->doc);
    int yaml_ok = 0, md_ok = 0;
    char *yerr = NULL;
    char *yaml = encode_yaml(api->doc, tree, MODEL_VERSION, &yerr);
    if (yaml != NULL) {
      SpecYamlContents contents;
      char *derr = NULL;
      if (decode_yaml(yaml, tree, &contents, &derr)) {
        char *after = doc_canonical(&contents.document);
        yaml_ok = strcmp(after, before) == 0;
        free(after);
        spec_yaml_contents_free(&contents);
      }
      free(derr);
      free(yaml);
    }
    free(yerr);
    char *md =
        spec_markdown_export_root(model, api->doc, &model->roots[0], NULL);
    SpecMarkdownImport imported;
    spec_document_from_markdown(md, model, &imported);
    char *after = doc_canonical(imported.document);
    md_ok = imported.result.rejections_len == 0 && strcmp(after, before) == 0;
    free(after);
    spec_markdown_import_free(&imported);
    free(md);
    free(before);
    som_buf_puts(&b, "{\"yaml\":");
    som_buf_puts(&b, yaml_ok ? "true" : "false");
    som_buf_puts(&b, ",\"markdown\":");
    som_buf_puts(&b, md_ok ? "true" : "false");
    som_buf_putc(&b, '}');
  } else {
    fprintf(stderr, "unknown annotation op %s\n", name);
    exit(2);
  }
  spec_review_annotation_error_free(&err);
  if (!ok) {
    som_buf_free(&b);
    return som_strdup("{\"error\":true}");
  }
  return som_buf_take(&b);
}

/* The change time every annotation write records in the conformance cases
 * (SOM §11.9.10) unless a case names its own `now` — the Dart reference's
 * `_corpusNow`. */
#define CORPUS_NOW "2026-11-07T14:05+01:00"

/* A fixed clock: the time its context names. */
static char *fixed_clock(void *context) {
  return som_strdup((const char *)context);
}

/* annotation_cases.json, run like the Dart reference's `_runAnnotationCase`:
 * every op runs in order on one document loaded from `state`; each op's
 * result and the final state must equal `expect` (JSON equality). `team`
 * renders the results in their extended form (team_annotation_cases.json). */
static void run_annotation_cases_keyed(Checker *c, const SpecModel *model,
                                       const SomMetaTree *tree,
                                       const char *file, const char *key,
                                       const char *prefix, int team) {
  SomJson *table = read_json(file);
  const SomJson *cases = som_json_get(table, key);
  size_t n = som_json_array_len(cases);
  char ctag[256];
  snprintf(ctag, sizeof(ctag), "%s.cases", prefix);
  char cmsg[256];
  snprintf(cmsg, sizeof(cmsg), "no %s in %s", key, file);
  check(c, ctag, n > 0, cmsg);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char label[512];
    snprintf(label, sizeof(label), "%s[%s]", prefix,
             som_json_str_or(kase, "name"));
    DocumentJson state;
    document_json_from_json(som_json_get(kase, "state"), &state);
    SpecDocument doc;
    doc_from_state(&doc, &state);
    document_json_free(&state);
    /* A fixed clock, so a write's change time (SOM §11.9.10) is the same in
     * every runtime: the case's `now`, else the corpus default. */
    const char *now = json_opt_str(kase, "now");
    SpecReviewAnnotations api = spec_review_annotations_make_with_clock(
        &doc, json_opt_str(kase, "qualifier"), fixed_clock,
        (void *)(now != NULL ? now : CORPUS_NOW));
    const SomJson *ops = som_json_get(kase, "ops");
    const SomJson *expect = som_json_get(kase, "expect");
    const SomJson *want_results = som_json_get(expect, "results");
    size_t on = som_json_array_len(ops);
    char tag[640];
    snprintf(tag, sizeof(tag), "%s.results", label);
    char detail[64];
    snprintf(detail, sizeof(detail), "got %zu want %zu", on,
             som_json_array_len(want_results));
    check(c, tag, on == som_json_array_len(want_results), detail);
    for (size_t k = 0; k < on; k++) {
      const SomJson *op = som_json_array_at(ops, k);
      const SomJson *want = som_json_array_at(want_results, k);
      SpecDocument *stripped = NULL;
      char *got_text =
          run_annotation_op(model, tree, &api, op, &stripped, team);
      char *got, *w;
      if (got_text == NULL) {
        got = doc_canonical(stripped);
        w = state_canonical(want);
        spec_document_free(stripped);
        free(stripped);
      } else {
        got = json_text_canon(got_text);
        w = json_canon(want);
        free(got_text);
      }
      snprintf(tag, sizeof(tag), "%s.op[%zu:%s]", label, k,
               som_json_str_or(op, "op"));
      char *d = byte_diff(tag, got, w);
      check(c, tag, strcmp(got, w) == 0, d);
      free(d);
      free(got);
      free(w);
    }
    char *got = doc_canonical(&doc);
    char *w = state_canonical(som_json_get(expect, "state"));
    snprintf(tag, sizeof(tag), "%s.state", label);
    char *d = byte_diff(tag, got, w);
    check(c, tag, strcmp(got, w) == 0, d);
    free(d);
    free(got);
    free(w);
    spec_document_free(&doc);
  }
  som_json_free(table);
}

static void run_annotation_cases_in(Checker *c, const SpecModel *model,
                                    const SomMetaTree *tree, const char *file,
                                    const char *prefix, int team) {
  run_annotation_cases_keyed(c, model, tree, file, "cases", prefix, team);
}

static void run_annotation_cases(Checker *c, const SpecModel *model,
                                 const SomMetaTree *tree, const char *file,
                                 const char *prefix) {
  run_annotation_cases_in(c, model, tree, file, prefix, 0);
}

static void test_annotations(Checker *c, const SpecModel *model,
                             const SomMetaTree *tree) {
  run_annotation_cases(c, model, tree, "annotation_cases.json", "annotations");
}

/* Team-review annotations (SOM §11.9.8): team_annotation_cases.json's `cases`
 * run like annotation_cases.json with the results in their extended form; its
 * `validationCases` run like validation_cases.json over the corpus model. */
static void test_team_annotations(Checker *c, const SpecModel *model,
                                  const SomMetaTree *tree) {
  run_annotation_cases_in(c, model, tree, "team_annotation_cases.json",
                          "teamAnnotation", 1);
  SomJson *table = read_json("team_annotation_cases.json");
  const SomJson *cases = som_json_get(table, "validationCases");
  size_t n = som_json_array_len(cases);
  check(c, "teamValidate.cases", n > 0,
        "no validationCases in team_annotation_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *cc = som_json_array_at(cases, i);
    DocumentJson state;
    document_json_from_json(som_json_get(cc, "state"), &state);
    SpecDocument doc;
    doc_from_state(&doc, &state);
    document_json_free(&state);
    SpecValidationErrors errs;
    validate_document(model, &doc, &errs);
    SomBuf got;
    som_buf_init(&got);
    for (size_t e = 0; e < errs.len; e++) {
      if (e > 0)
        som_buf_putc(&got, '|');
      som_buf_puts(&got, errs.items[e].path);
      som_buf_putc(&got, ':');
      som_buf_puts(&got, errs.items[e].code);
    }
    char *got_s = got.data ? som_buf_take(&got) : som_strdup("");
    som_buf_free(&got);
    SomBuf want;
    som_buf_init(&want);
    const SomJson *warr = som_json_get(cc, "errors");
    for (size_t e = 0; e < som_json_array_len(warr); e++) {
      const SomJson *we = som_json_array_at(warr, e);
      if (e > 0)
        som_buf_putc(&want, '|');
      som_buf_puts(&want, som_json_str_or(we, "path"));
      som_buf_putc(&want, ':');
      som_buf_puts(&want, som_json_str_or(we, "code"));
    }
    char *want_s = want.data ? som_buf_take(&want) : som_strdup("");
    som_buf_free(&want);
    char tag[512], detail[2048];
    snprintf(tag, sizeof(tag), "teamValidate[%s]", som_json_str_or(cc, "name"));
    snprintf(detail, sizeof(detail), "%s != %s", got_s, want_s);
    check(c, tag, strcmp(got_s, want_s) == 0, detail);
    free(got_s);
    free(want_s);
    spec_validation_errors_free(&errs);
    spec_document_free(&doc);
  }
  som_json_free(table);
}

/* The members of a review_merge_cases.json `team` list or copy, borrowing
 * from the corpus JSON. */
static SpecReviewMember member_from_json(const SomJson *j) {
  SpecReviewMember m = {som_json_str_or(j, "memberId"),
                        som_json_str_or(j, "displayName"),
                        som_json_str_or(j, "role")};
  return m;
}

/* One review_merge_cases.json case: `{"merged": <canonical state or the
 * Markdown text>, "report": ...}` as JSON text (owned); a refused merge
 * answers `{"error":true}`. */
static char *run_review_merge_case(const SpecModel *demo, const SpecModel *real,
                                   const SomJson *kase) {
  const SomJson *opts = som_json_get(kase, "options");
  const SomJson *team = som_json_get(opts, "team");
  size_t tn = som_json_array_len(team);
  SpecReviewMember *members = calloc(tn ? tn : 1, sizeof(*members));
  for (size_t i = 0; i < tn; i++)
    members[i] = member_from_json(som_json_array_at(team, i));
  SpecReviewMergeOptions options = {members, tn, som_json_str_or(opts, "date"),
                                    som_json_str_or(opts, "author"),
                                    json_opt_str(opts, "questionPrefix")};
  const SomJson *copies = som_json_get(kase, "copies");
  size_t cn = som_json_array_len(copies);
  SpecReviewMergeReport report;
  SpecReviewMergeError err;
  spec_review_merge_error_init(&err);
  SomBuf b;
  som_buf_init(&b);
  int ok;
  if (strcmp(som_json_str_or(kase, "format"), "markdown") == 0) {
    SpecReviewedMarkdown *cs = calloc(cn ? cn : 1, sizeof(*cs));
    for (size_t i = 0; i < cn; i++) {
      const SomJson *c = som_json_array_at(copies, i);
      cs[i].member = member_from_json(c);
      cs[i].document = som_json_str_or(c, "document");
    }
    char *merged = spec_review_merge_markdown(som_json_str_or(kase, "base"), cs,
                                              cn, &options, &report, &err);
    ok = merged != NULL;
    if (ok) {
      char *q = som_json_encode_str(merged);
      som_buf_puts(&b, "{\"merged\":");
      som_buf_puts(&b, q);
      free(q);
    }
    free(merged);
    free(cs);
  } else {
    SpecDocument *docs = calloc(cn ? cn : 1, sizeof(SpecDocument));
    SpecReviewedDocument *cs = calloc(cn ? cn : 1, sizeof(*cs));
    for (size_t i = 0; i < cn; i++) {
      const SomJson *c = som_json_array_at(copies, i);
      DocumentJson state;
      document_json_from_json(som_json_get(c, "document"), &state);
      doc_from_state(&docs[i], &state);
      document_json_free(&state);
      cs[i].member = member_from_json(c);
      cs[i].document = &docs[i];
    }
    DocumentJson state;
    document_json_from_json(som_json_get(kase, "base"), &state);
    SpecDocument base;
    doc_from_state(&base, &state);
    document_json_free(&state);
    const char *which = som_json_as_str(som_json_get(kase, "model"));
    const SpecModel *model =
        which != NULL && strcmp(which, "som") == 0 ? real : demo;
    SpecDocument merged;
    ok = spec_review_merge_documents(model, &base, cs, cn, &options, &merged,
                                     &report, &err);
    if (ok) {
      char *canon = doc_canonical(&merged);
      som_buf_puts(&b, "{\"merged\":");
      som_buf_puts(&b, canon);
      free(canon);
    }
    spec_document_free(&merged);
    spec_document_free(&base);
    for (size_t i = 0; i < cn; i++)
      spec_document_free(&docs[i]);
    free(docs);
    free(cs);
  }
  if (ok) {
    char *j = spec_review_merge_report_to_json(&report);
    som_buf_puts(&b, ",\"report\":");
    som_buf_puts(&b, j);
    som_buf_putc(&b, '}');
    free(j);
  } else {
    som_buf_puts(&b, "{\"error\":true}");
  }
  spec_review_merge_report_free(&report);
  spec_review_merge_error_free(&err);
  free(members);
  char *raw = som_buf_take(&b);
  char *canon = json_text_canon(raw);
  free(raw);
  return canon;
}

/* Merging reviewed copies (SOM §11.9.9), SOM documents and plain Markdown:
 * review_merge_cases.json. A `som` case runs against the real model,
 * `tom_som_dart_v0/meta/spec_model.meta.json`, beside the corpus's DEMO
 * model. */
static void test_review_merge(Checker *c, const SpecModel *demo) {
  char *text = read_corpus("../../tom_som_dart_v0/meta/spec_model.meta.json");
  char *merr = NULL;
  SpecModel *real = spec_model_from_json_str(text, &merr);
  free(text);
  check(c, "reviewMerge.somModel", real != NULL, merr ? merr : "");
  free(merr);
  if (real == NULL)
    return;
  SomJson *table = read_json("review_merge_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "reviewMerge.cases", n > 0, "no cases in review_merge_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char label[512];
    snprintf(label, sizeof(label), "reviewMerge[%s]",
             som_json_str_or(kase, "name"));
    const SomJson *expect = som_json_get(kase, "expect");
    char *want;
    if (som_json_bool_or(expect, "error")) {
      want = json_text_canon("{\"error\":true}");
    } else if (strcmp(som_json_str_or(kase, "format"), "markdown") == 0) {
      want = json_canon(expect);
    } else {
      char *state = state_canonical(som_json_get(expect, "merged"));
      char *rep = json_canon(som_json_get(expect, "report"));
      char *raw = NULL;
      SomBuf w;
      som_buf_init(&w);
      som_buf_puts(&w, "{\"merged\":");
      som_buf_puts(&w, state);
      som_buf_puts(&w, ",\"report\":");
      som_buf_puts(&w, rep);
      som_buf_putc(&w, '}');
      raw = som_buf_take(&w);
      want = json_text_canon(raw);
      free(raw);
      free(rep);
      free(state);
    }
    char *got = run_review_merge_case(demo, real, kase);
    char *d = byte_diff(label, got, want);
    check(c, label, strcmp(got, want) == 0, d);
    free(d);
    free(got);
    free(want);
  }
  som_json_free(table);
  spec_model_free(real);
}

/* inline_mark_cases.json: `textCases` pin `spec_apply_inline_marks_text`
 * (accept and reject); `cases` run like annotation_cases.json. */
static void test_inline_marks(Checker *c, const SpecModel *model,
                              const SomMetaTree *tree) {
  SomJson *table = read_json("inline_mark_cases.json");
  const SomJson *texts = som_json_get(table, "textCases");
  size_t n = som_json_array_len(texts);
  check(c, "inlineMarks.textCases", n > 0,
        "no textCases in inline_mark_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *t = som_json_array_at(texts, i);
    const char *text = som_json_str_or(t, "text");
    for (int accept = 1; accept >= 0; accept--) {
      const char *want = som_json_str_or(t, accept ? "accept" : "reject");
      char *got = spec_apply_inline_marks_text(text, accept);
      char tag[512];
      snprintf(tag, sizeof(tag), "inlineMarks.text[%s].%s",
               som_json_str_or(t, "name"), accept ? "accept" : "reject");
      char *d = byte_diff(tag, got, want);
      check(c, tag, strcmp(got, want) == 0, d);
      free(d);
      free(got);
    }
  }
  /* `changeCommentTextCases` pin change comments (SOM §11.9.3): `accept` /
   * `reject` are accept all / reject all on the text
   * (`spec_decide_all_marks_text`), `removed` the text once every annotation
   * is gone (`spec_apply_inline_marks_text`). */
  const SomJson *cc = som_json_get(table, "changeCommentTextCases");
  size_t ccn = som_json_array_len(cc);
  check(c, "inlineMarks.changeCommentTextCases", ccn > 0,
        "no changeCommentTextCases in inline_mark_cases.json");
  for (size_t i = 0; i < ccn; i++) {
    const SomJson *t = som_json_array_at(cc, i);
    const char *text = som_json_str_or(t, "text");
    static const char *const keys[3] = {"accept", "reject", "removed"};
    for (int k = 0; k < 3; k++) {
      const char *want = som_json_str_or(t, keys[k]);
      char *got = k == 2 ? spec_apply_inline_marks_text(text, 1)
                         : spec_decide_all_marks_text(text, k == 0);
      char tag[512];
      snprintf(tag, sizeof(tag), "inlineMarks.changeComments[%s].%s",
               som_json_str_or(t, "name"), keys[k]);
      char *d = byte_diff(tag, got, want);
      check(c, tag, strcmp(got, want) == 0, d);
      free(d);
      free(got);
    }
  }
  som_json_free(table);
  /* Typed values and headlines under review (SOM §11.9.3). */
  run_annotation_cases_keyed(c, model, tree, "inline_mark_cases.json",
                             "typedCases", "typedInlineMark", 0);
  run_annotation_cases(c, model, tree, "inline_mark_cases.json", "inlineMarks");
}

/* `v`, or "" when it is white space alone (a value of white space alone
 * reads as empty). Borrowed. */
static const char *read_blank(const char *v) {
  for (const char *p = v; *p != '\0'; p++) {
    if (strchr(" \t\n\r\v\f", *p) == NULL)
      return v;
  }
  return "";
}

/* change_mark_cases.json: `textCases` pin `spec_mark_change_text` (the
 * marked text, `exact`, and accepting / rejecting it); `cases` run like
 * annotation_cases.json. */
static void test_change_marks(Checker *c, const SpecModel *model,
                              const SomMetaTree *tree) {
  SomJson *table = read_json("change_mark_cases.json");
  const SomJson *texts = som_json_get(table, "textCases");
  size_t n = som_json_array_len(texts);
  check(c, "changeMarks.textCases", n > 0,
        "no textCases in change_mark_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *t = som_json_array_at(texts, i);
    const char *name = som_json_str_or(t, "name");
    SpecMarkedChange r = spec_mark_change_text(som_json_str_or(t, "old"),
                                               som_json_str_or(t, "new"));
    char tag[512];
    snprintf(tag, sizeof(tag), "changeMarks.text[%s].marked", name);
    const char *want = som_json_str_or(t, "marked");
    char *d = byte_diff(tag, r.text, want);
    check(c, tag, strcmp(r.text, want) == 0, d);
    free(d);
    snprintf(tag, sizeof(tag), "changeMarks.text[%s].exact", name);
    int want_exact = som_json_bool_or(t, "exact");
    check(c, tag, (r.exact != 0) == (want_exact != 0),
          r.exact ? "got exact true" : "got exact false");
    for (int accept = 1; accept >= 0; accept--) {
      const char *w = som_json_str_or(t, accept ? "accept" : "reject");
      char *got = spec_apply_inline_marks_text(r.text, accept);
      snprintf(tag, sizeof(tag), "changeMarks.text[%s].%s", name,
               accept ? "accept" : "reject");
      char *dd = byte_diff(tag, got, w);
      check(c, tag, strcmp(got, w) == 0, dd);
      free(dd);
      free(got);
      /* An exact case gives the new value back on accepting and the old one
       * on rejecting; a value of white space alone reads as empty. */
      if (r.exact) {
        const char *v = som_json_str_or(t, accept ? "new" : "old");
        snprintf(tag, sizeof(tag), "changeMarks.text[%s].%s.roundTrip", name,
                 accept ? "accept" : "reject");
        check(c, tag, strcmp(read_blank(w), read_blank(v)) == 0,
              accept ? "accept differs from new" : "reject differs from old");
      }
    }
    spec_marked_change_free(&r);
  }
  /* A stretch of a line, the line's text around it: marked inline and
   * checked in its line (`spec_mark_change_text_in_line`). */
  const SomJson *stretches = som_json_get(table, "stretchCases");
  size_t sn = som_json_array_len(stretches);
  check(c, "changeMarks.stretchCases", sn > 0,
        "no stretchCases in change_mark_cases.json");
  for (size_t i = 0; i < sn; i++) {
    const SomJson *t = som_json_array_at(stretches, i);
    const char *name = som_json_str_or(t, "name");
    const char *before = som_json_str_or(t, "before");
    const char *after = som_json_str_or(t, "after");
    SpecMarkedChange r = spec_mark_change_text_in_line(
        som_json_str_or(t, "old"), som_json_str_or(t, "new"), before, after);
    char tag[512];
    snprintf(tag, sizeof(tag), "changeMarks.stretch[%s].marked", name);
    const char *want = som_json_str_or(t, "marked");
    char *d = byte_diff(tag, r.text, want);
    check(c, tag, strcmp(r.text, want) == 0, d);
    free(d);
    snprintf(tag, sizeof(tag), "changeMarks.stretch[%s].exact", name);
    int want_exact = som_json_bool_or(t, "exact");
    check(c, tag, (r.exact != 0) == (want_exact != 0),
          r.exact ? "got exact true" : "got exact false");
    SomBuf lb;
    som_buf_init(&lb);
    som_buf_puts(&lb, before);
    som_buf_puts(&lb, r.text);
    som_buf_puts(&lb, after);
    char *line = som_buf_take(&lb);
    for (int accept = 1; accept >= 0; accept--) {
      const char *w = som_json_str_or(t, accept ? "acceptLine" : "rejectLine");
      char *got = spec_apply_inline_marks_text(line, accept);
      snprintf(tag, sizeof(tag), "changeMarks.stretch[%s].%s", name,
               accept ? "acceptLine" : "rejectLine");
      char *dd = byte_diff(tag, got, w);
      check(c, tag, strcmp(got, w) == 0, dd);
      free(dd);
      free(got);
      /* An exact case gives the line with the new stretch back on accepting
       * and the line with the old one on rejecting. */
      if (r.exact) {
        som_buf_init(&lb);
        som_buf_puts(&lb, before);
        som_buf_puts(&lb, som_json_str_or(t, accept ? "new" : "old"));
        som_buf_puts(&lb, after);
        char *plain_line = som_buf_take(&lb);
        char *plain = spec_apply_inline_marks_text(plain_line, accept);
        snprintf(tag, sizeof(tag), "changeMarks.stretch[%s].%s.roundTrip", name,
                 accept ? "accept" : "reject");
        check(c, tag, strcmp(plain, w) == 0,
              accept ? "acceptLine differs from the line with new"
                     : "rejectLine differs from the line with old");
        free(plain);
        free(plain_line);
      }
    }
    free(line);
    spec_marked_change_free(&r);
  }
  som_json_free(table);
  /* Typed values and headlines written as marks (SOM §11.9.3). */
  run_annotation_cases_keyed(c, model, tree, "change_mark_cases.json",
                             "typedCases", "typedChangeMark", 0);
  run_annotation_cases(c, model, tree, "change_mark_cases.json", "changeMarks");
}

/* What parsing `text` stages, as JSON: the content and forms (byte-sorted),
 * the rejections counted. Owned. */
static char *value_markdown_staged(const SpecModel *model, const char *text) {
  SpecMarkdownResult r;
  spec_markdown_parse(model, text, &r);
  SomBuf b;
  som_buf_init(&b);
  som_buf_puts(&b, "{\"content\":{");
  for (size_t i = 0; i < r.staged.content.len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    char *k = som_json_encode_str(r.staged.content.entries[i].key);
    char *v = som_json_encode_str(r.staged.content.entries[i].val);
    som_buf_puts(&b, k);
    som_buf_putc(&b, ':');
    som_buf_puts(&b, v);
    free(k);
    free(v);
  }
  som_buf_puts(&b, "},\"forms\":{");
  for (size_t i = 0; i < r.staged.forms_len; i++) {
    if (i > 0)
      som_buf_putc(&b, ',');
    char *k = som_json_encode_str(r.staged.forms[i].key);
    som_buf_puts(&b, k);
    free(k);
    som_buf_puts(&b, ":{");
    const SomMap *f = &r.staged.forms[i].fields;
    for (size_t j = 0; j < f->len; j++) {
      if (j > 0)
        som_buf_putc(&b, ',');
      char *fk = som_json_encode_str(f->entries[j].key);
      char *fv = som_json_encode_str(f->entries[j].val);
      som_buf_puts(&b, fk);
      som_buf_putc(&b, ':');
      som_buf_puts(&b, fv);
      free(fk);
      free(fv);
    }
    som_buf_putc(&b, '}');
  }
  som_buf_puts(&b, "},\"rejections\":");
  som_buf_puti(&b, (long long)r.rejections_len);
  som_buf_putc(&b, '}');
  spec_markdown_result_free(&r);
  char *raw = som_buf_take(&b);
  char *canon = json_text_canon(raw);
  free(raw);
  return canon;
}

/* value_markdown_cases.json: the canonical form of value Markdown (SOM §11.3,
 * *Markdown inside a value*). `cases` pin `spec_normalize_value_markdown`
 * (and its fixed point); `renditionCases` render a document, read it back
 * and read an edit that changes only the form of its values. */
static void test_value_markdown(Checker *c, const SpecModel *model) {
  SomJson *table = read_json("value_markdown_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "valueMarkdown.cases", n > 0, "no cases");
  for (size_t i = 0; i < n; i++) {
    const SomJson *t = som_json_array_at(cases, i);
    const char *name = som_json_str_or(t, "name");
    const char *input = som_json_str_or(t, "input");
    const char *want = som_json_str_or(t, "expect");
    char tag[512];
    char *got = spec_normalize_value_markdown(input);
    snprintf(tag, sizeof(tag), "valueMarkdown[%s]", name);
    char *d = byte_diff(tag, got, want);
    check(c, tag, strcmp(got, want) == 0, d);
    free(d);
    free(got);
    char *again = spec_normalize_value_markdown(want);
    snprintf(tag, sizeof(tag), "valueMarkdown[%s].fixedPoint", name);
    d = byte_diff(tag, again, want);
    check(c, tag, strcmp(again, want) == 0, d);
    free(d);
    free(again);
    snprintf(tag, sizeof(tag), "valueMarkdown[%s].unchanged", name);
    check(c, tag,
          (strcmp(want, input) == 0) == (som_json_bool_or(t, "unchanged") != 0),
          "unchanged differs");
  }
  /* `urlCases` pin a `url` field's stored form (`spec_normalize_url_value`)
   * and the form a rendition writes (`spec_url_autolink`), SOM §11.3, §11.4. */
  const SomJson *ucases = som_json_get(table, "urlCases");
  size_t un = som_json_array_len(ucases);
  check(c, "valueMarkdown.urlCases", un > 0, "no url cases");
  for (size_t i = 0; i < un; i++) {
    const SomJson *t = som_json_array_at(ucases, i);
    const char *value = som_json_str_or(t, "value");
    const char *stored = som_json_str_or(t, "stored");
    const char *rendered = som_json_str_or(t, "rendered");
    char tag[512];
    char *got = spec_normalize_url_value(value);
    snprintf(tag, sizeof(tag), "urlValue[%zu].stored", i);
    check(c, tag, strcmp(got, stored) == 0, got);
    free(got);
    got = spec_url_autolink(stored);
    snprintf(tag, sizeof(tag), "urlValue[%zu].rendered", i);
    check(c, tag, strcmp(got, rendered) == 0, got);
    free(got);
    got = spec_normalize_url_value(rendered);
    snprintf(tag, sizeof(tag), "urlValue[%zu].readBack", i);
    check(c, tag, strcmp(got, stored) == 0, got);
    free(got);
    got = spec_normalize_url_value(stored);
    snprintf(tag, sizeof(tag), "urlValue[%zu].fixedPoint", i);
    check(c, tag, strcmp(got, stored) == 0, got);
    free(got);
  }
  const SomJson *rcases = som_json_get(table, "renditionCases");
  size_t rn = som_json_array_len(rcases);
  check(c, "valueMarkdown.renditionCases", rn > 0, "no rendition cases");
  for (size_t i = 0; i < rn; i++) {
    const SomJson *t = som_json_array_at(rcases, i);
    const char *name = som_json_str_or(t, "name");
    const SomJson *expect = som_json_get(t, "expect");
    char tag[512];
    DocumentJson state;
    document_json_from_json(som_json_get(t, "state"), &state);
    SpecDocument doc;
    doc_from_state(&doc, &state);
    document_json_free(&state);
    char *err = NULL;
    char *rendition =
        spec_markdown_export_root(model, &doc, &model->roots[0], &err);
    if (rendition == NULL) {
      snprintf(tag, sizeof(tag), "valueMarkdown.rendition[%s]", name);
      check(c, tag, 0, err ? err : "export failed");
      free(err);
      spec_document_free(&doc);
      continue;
    }
    const char *want_md = som_json_str_or(expect, "rendition");
    snprintf(tag, sizeof(tag), "valueMarkdown.rendition[%s].rendition", name);
    char *d = byte_diff(tag, rendition, want_md);
    check(c, tag, strcmp(rendition, want_md) == 0, d);
    free(d);
    char *read = value_markdown_staged(model, rendition);
    char *want_staged = json_canon(som_json_get(expect, "staged"));
    snprintf(tag, sizeof(tag), "valueMarkdown.rendition[%s].staged", name);
    d = byte_diff(tag, read, want_staged);
    check(c, tag, strcmp(read, want_staged) == 0, d);
    free(d);
    free(want_staged);
    /* Each edit `[from, to]` replaces the first `from`. */
    const SomJson *edits = som_json_get(t, "edits");
    for (size_t e = 0; e < som_json_array_len(edits); e++) {
      const SomJson *pair = som_json_array_at(edits, e);
      const char *from = som_json_as_str(som_json_array_at(pair, 0));
      const char *to = som_json_as_str(som_json_array_at(pair, 1));
      const char *hit = strstr(rendition, from);
      if (hit == NULL)
        continue;
      SomBuf b;
      som_buf_init(&b);
      som_buf_putn(&b, rendition, (size_t)(hit - rendition));
      som_buf_puts(&b, to);
      som_buf_puts(&b, hit + strlen(from));
      free(rendition);
      rendition = som_buf_take(&b);
    }
    char *edited = value_markdown_staged(model, rendition);
    int same = strcmp(edited, read) == 0;
    int want_same = som_json_bool_or(expect, "editedStagesTheSame");
    snprintf(tag, sizeof(tag),
             "valueMarkdown.rendition[%s].editedStagesTheSame", name);
    check(c, tag, same == want_same, edited);
    free(edited);
    free(read);
    free(rendition);
    spec_document_free(&doc);
  }
  som_json_free(table);
}

/* answer_cases.json, run like the Dart reference's `_runAnswerCase`: every
 * document is loaded from its `state` and extracted with the case's `path`;
 * the extracts must equal `expect.extracts` (JSON equality) and the rendered
 * `answers.md` must equal `expect.markdown` byte for byte. */
static void test_answers(Checker *c, const SpecModel *model) {
  SomJson *table = read_json("answer_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "answers.cases", n > 0, "no cases in answer_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    char label[512];
    snprintf(label, sizeof(label), "answers[%s]",
             som_json_str_or(kase, "name"));
    const SomJson *docs = som_json_get(kase, "documents");
    size_t dn = som_json_array_len(docs);
    SpecAnswerExtract *xs =
        (SpecAnswerExtract *)calloc(dn ? dn : 1, sizeof(SpecAnswerExtract));
    const char *path = json_opt_str(kase, "path");
    int ok = 1;
    SomBuf got_json;
    som_buf_init(&got_json);
    som_buf_putc(&got_json, '[');
    for (size_t k = 0; k < dn; k++) {
      const SomJson *d = som_json_array_at(docs, k);
      DocumentJson state;
      document_json_from_json(som_json_get(d, "state"), &state);
      SpecDocument doc;
      doc_from_state(&doc, &state);
      document_json_free(&state);
      char *err = NULL;
      if (!spec_extract_answers(model, &doc, som_json_str_or(d, "label"), path,
                                &xs[k], &err)) {
        char tag[640];
        snprintf(tag, sizeof(tag), "%s.extract[%zu]", label, k);
        check(c, tag, 0, err ? err : "extraction failed");
        free(err);
        ok = 0;
      }
      spec_document_free(&doc);
      if (k > 0)
        som_buf_putc(&got_json, ',');
      char *xj = spec_answer_extract_to_json(&xs[k]);
      som_buf_puts(&got_json, xj);
      free(xj);
    }
    som_buf_putc(&got_json, ']');
    const SomJson *expect = som_json_get(kase, "expect");
    char *got_text = som_buf_take(&got_json);
    char *got = json_text_canon(got_text);
    char *w = json_canon(som_json_get(expect, "extracts"));
    char tag[640];
    snprintf(tag, sizeof(tag), "%s.extracts", label);
    char *d = byte_diff(tag, got, w);
    check(c, tag, ok && strcmp(got, w) == 0, d);
    free(d);
    free(got);
    free(w);
    free(got_text);

    SpecAnswerRenderOptions o = spec_answer_render_options_default();
    int flag;
    if (som_json_as_bool(som_json_get(kase, "includeOpen"), &flag)) {
      o.include_open = flag;
    }
    if (som_json_as_bool(som_json_get(kase, "includeMarks"), &flag)) {
      o.include_marks = flag;
    }
    if (som_json_as_bool(som_json_get(kase, "includeCommentThreads"), &flag)) {
      o.include_comment_threads = flag;
    }
    const char *title = json_opt_str(kase, "title");
    if (title != NULL)
      o.title = title;
    char *md = spec_render_answers(xs, dn, &o);
    const char *want_md = som_json_str_or(expect, "markdown");
    snprintf(tag, sizeof(tag), "%s.markdown", label);
    d = byte_diff(tag, md, want_md);
    check(c, tag, strcmp(md, want_md) == 0, d);
    free(d);
    free(md);
    for (size_t k = 0; k < dn; k++)
      spec_answer_extract_free(&xs[k]);
    free(xs);
  }
  som_json_free(table);
}

/* ---- the generation-unit register (spec_generation_units, SOM §11.2) ---- */

/* Writes `v` as canonical JSON into `b`: object members sorted by key (so two
 * values compare as the reference's deep equality does), arrays in order. */
static void json_canonical_into(SomBuf *b, const SomJson *v) {
  if (v == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  switch (v->type) {
  case SOM_JSON_NULL:
    som_buf_puts(b, "null");
    break;
  case SOM_JSON_BOOL:
    som_buf_puts(b, v->as.boolean ? "true" : "false");
    break;
  case SOM_JSON_INT:
    som_buf_puti(b, v->as.integer);
    break;
  case SOM_JSON_FLOAT: {
    char num[64];
    snprintf(num, sizeof(num), "%.17g", v->as.real);
    som_buf_puts(b, num);
    break;
  }
  case SOM_JSON_STR: {
    char *e = som_json_encode_str(v->as.str);
    som_buf_puts(b, e);
    free(e);
    break;
  }
  case SOM_JSON_ARRAY:
    som_buf_putc(b, '[');
    for (size_t i = 0; i < v->as.array.len; i++) {
      if (i > 0) {
        som_buf_putc(b, ',');
      }
      json_canonical_into(b, v->as.array.items[i]);
    }
    som_buf_putc(b, ']');
    break;
  case SOM_JSON_OBJECT: {
    size_t n = v->as.object.len;
    size_t *order = (size_t *)malloc((n ? n : 1) * sizeof(size_t));
    for (size_t i = 0; i < n; i++) {
      order[i] = i;
    }
    for (size_t i = 1; i < n; i++) { /* insertion sort: small n */
      size_t x = order[i];
      size_t j = i;
      while (j > 0 && strcmp(v->as.object.members[order[j - 1]].key,
                             v->as.object.members[x].key) > 0) {
        order[j] = order[j - 1];
        j--;
      }
      order[j] = x;
    }
    som_buf_putc(b, '{');
    for (size_t i = 0; i < n; i++) {
      const SomJsonMember *m = &v->as.object.members[order[i]];
      if (i > 0) {
        som_buf_putc(b, ',');
      }
      char *k = som_json_encode_str(m->key);
      som_buf_puts(b, k);
      free(k);
      som_buf_putc(b, ':');
      json_canonical_into(b, m->value);
    }
    som_buf_putc(b, '}');
    free(order);
    break;
  }
  }
}

/* The canonical JSON of `v`. Owned result. */
static char *json_canonical(const SomJson *v) {
  SomBuf b;
  som_buf_init(&b);
  json_canonical_into(&b, v);
  return som_buf_take(&b);
}

/* ---- the reading notation (notation_cases.json, RN-1 to RN-13) ---------- */

/* `cases`: spec_scan_notation's elements (UTF-16 offsets, source / content,
 * nesting) and findings, as canonical JSON against the corpus's. Then
 * `validatorCases`: the DocSpecs validator's notation rules over whole
 * documents, with and without `tomSpecs`. Hand-maintained in the corpus. */
static void test_notation(Checker *c) {
  SomJson *table = read_json("notation_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "notation.cases", n > 0, "no cases");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    SpecNotationScan scan;
    spec_scan_notation(som_json_str_or(kase, "text"),
                       som_json_bool_or(kase, "tomSpecs"), &scan);
    char *parts[2] = {spec_notation_scan_elements_json(&scan),
                      spec_notation_scan_findings_json(&scan)};
    const char *keys[2] = {"elements", "findings"};
    for (int p = 0; p < 2; p++) {
      char *perr = NULL;
      SomJson *got_json = som_json_parse(parts[p], &perr);
      char *got = got_json != NULL ? json_canonical(got_json)
                                   : som_strdup(perr != NULL ? perr : "?");
      char *want = json_canonical(som_json_get(kase, keys[p]));
      char tag[512], detail[8192];
      snprintf(tag, sizeof(tag), "notation scan[%s].%s", name, keys[p]);
      snprintf(detail, sizeof(detail), "%s != %s", got, want);
      check(c, tag, strcmp(got, want) == 0, detail);
      free(got);
      free(want);
      free(perr);
      som_json_free(got_json);
      free(parts[p]);
    }
    spec_notation_scan_free(&scan);
  }

  char *yaml = read_corpus("docspecs_schema.yaml");
  DocSpecsSchema *schema = NULL;
  char *serr = NULL;
  if (!docspecs_schema_from_yaml_text(yaml, &schema, &serr)) {
    fprintf(stderr, "docspecs schema: %s\n", serr ? serr : "(no message)");
    exit(2);
  }
  free(yaml);
  const SomJson *vcases = som_json_get(table, "validatorCases");
  size_t vn = som_json_array_len(vcases);
  int seen[SPEC_NOTATION_FINDING_CODE_COUNT] = {0};
  for (size_t i = 0; i < vn; i++) {
    const SomJson *kase = som_json_array_at(vcases, i);
    const char *name = som_json_str_or(kase, "name");
    DocSpecsValidator val =
        docspecs_validator_new_with(schema, som_json_bool_or(kase, "tomSpecs"));
    DocSpecsViolationList got_list;
    docspecs_violation_list_init(&got_list);
    docspecs_validator_validate_markdown(
        &val, som_json_str_or(kase, "markdown"), &got_list);
    SomBuf got;
    som_buf_init(&got);
    for (size_t k = 0; k < got_list.len; k++) {
      if (k > 0)
        som_buf_putc(&got, '/');
      som_buf_puts(&got, got_list.items[k].rule);
      som_buf_putc(&got, '|');
      som_buf_puts(&got, got_list.items[k].section_id);
      som_buf_putc(&got, '|');
      som_buf_puti(&got, got_list.items[k].line);
    }
    docspecs_violation_list_free(&got_list);
    SomBuf want;
    som_buf_init(&want);
    const SomJson *warr = som_json_get(kase, "violations");
    for (size_t k = 0; k < som_json_array_len(warr); k++) {
      const SomJson *wv = som_json_array_at(warr, k);
      const char *rule = som_json_str_or(wv, "rule");
      for (int code = 0; code < SPEC_NOTATION_FINDING_CODE_COUNT; code++) {
        if (strcmp(rule, spec_notation_finding_code_name(
                             (SpecNotationFindingCode)code)) == 0) {
          seen[code] = 1;
        }
      }
      long long line_no = 0;
      som_json_as_i64(som_json_get(wv, "line"), &line_no);
      if (k > 0)
        som_buf_putc(&want, '/');
      som_buf_puts(&want, rule);
      som_buf_putc(&want, '|');
      som_buf_puts(&want, som_json_str_or(wv, "sectionId"));
      som_buf_putc(&want, '|');
      som_buf_puti(&want, line_no);
    }
    char *got_s = som_buf_take(&got);
    char *want_s = som_buf_take(&want);
    char tag[512], detail[4096];
    snprintf(tag, sizeof(tag), "notation validate[%s]", name);
    snprintf(detail, sizeof(detail), "%s != %s", got_s, want_s);
    check(c, tag, strcmp(got_s, want_s) == 0, detail);
    free(got_s);
    free(want_s);
  }
  SomBuf missing;
  som_buf_init(&missing);
  for (int code = 0; code < SPEC_NOTATION_FINDING_CODE_COUNT; code++) {
    if (seen[code])
      continue;
    if (missing.len > 0)
      som_buf_putc(&missing, ',');
    som_buf_puts(&missing, spec_notation_finding_code_name(
                               (SpecNotationFindingCode)code));
  }
  char *missing_s = som_buf_take(&missing);
  check(c, "notation.validatorCases report every notation rule",
        missing_s[0] == '\0', missing_s);
  free(missing_s);
  docspecs_schema_free(schema);
  som_json_free(table);
}

/* ---- stripped renditions (strip_cases.json, SOM §11.10) ------------------ */

/* A case's strip options, from its name lists (`drop`, `unmark`, `appendix`)
 * and flags; 0 with `*error` on a usage error. */
static int strip_case_options(const SomJson *c, SpecStripOptions *o,
                              char **error) {
  SomStrList lists[3];
  const char *keys[3] = {"drop", "unmark", "appendix"};
  for (int l = 0; l < 3; l++)
    json_str_list(som_json_get(c, keys[l]), &lists[l]);
  int ok = spec_strip_options_from_names(
      &lists[0], &lists[1], &lists[2],
      som_json_bool_or(c, "appendixReferences"),
      som_json_bool_or(c, "headingDivs"), o, error);
  for (int l = 0; l < 3; l++)
    som_strlist_free(&lists[l]);
  return ok;
}

/* `stripped` with every piece's removed text put back: the original value.
 * The pieces' offsets count UTF-16 units, so the walk counts them too. */
static char *strip_unstrip(const char *stripped, const SpecStripTextResult *r) {
  SomBuf b;
  som_buf_init(&b);
  size_t byte = 0, u16 = 0;
  size_t n = strlen(stripped);
  for (size_t i = 0; i < r->pieces_len; i++) {
    const SpecStripPiece *pc = &r->pieces[i];
    while (byte < n && u16 < pc->anchor) {
      unsigned char ch = (unsigned char)stripped[byte];
      som_buf_putc(&b, stripped[byte]);
      byte++;
      if ((ch & 0xC0) != 0x80)
        u16 += ch >= 0xF0 ? 2 : 1;
      while (byte < n && ((unsigned char)stripped[byte] & 0xC0) == 0x80) {
        som_buf_putc(&b, stripped[byte]);
        byte++;
      }
    }
    som_buf_puts(&b, pc->removed);
    byte += strlen(pc->inserted);
    size_t ins16 = 0;
    for (const char *q = pc->inserted; *q != '\0'; q++) {
      unsigned char ch = (unsigned char)*q;
      if ((ch & 0xC0) != 0x80)
        ins16 += ch >= 0xF0 ? 2 : 1;
    }
    u16 += ins16;
  }
  if (byte < n)
    som_buf_puts(&b, stripped + byte);
  return som_buf_take(&b);
}

static void buf_json_str(SomBuf *b, const char *s);

/* A `headerCases` entry's parse as the corpus writes it, or "null". Owned. */
static char *strip_header_json(const char *line) {
  SpecReadableHeader h;
  if (!spec_readable_header_parse(line, &h))
    return som_strdup("null");
  char *opts = spec_strip_options_to_json(&h.options);
  SomBuf b;
  som_buf_init(&b);
  som_buf_putn(&b, opts, strlen(opts) - 1); /* without the closing brace */
  free(opts);
  if (h.source != NULL) {
    som_buf_puts(&b, ",\"source\":{\"file\":");
    buf_json_str(&b, h.source->file);
    som_buf_puts(&b, ",\"revision\":");
    buf_json_str(&b, h.source->revision);
    som_buf_puts(&b, ",\"commit\":");
    buf_json_str(&b, h.source->commit);
    som_buf_puts(&b,
                 h.source->dirty ? ",\"dirty\":true}" : ",\"dirty\":false}");
  }
  char *f = spec_readable_header_format(&h.options, h.source);
  som_buf_puts(&b, ",\"format\":");
  buf_json_str(&b, f);
  som_buf_putc(&b, '}');
  free(f);
  spec_readable_header_free(&h);
  return som_buf_take(&b);
}

static void test_strip(Checker *c, const SpecModel *model) {
  SomJson *table = read_json("strip_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "strip.cases", n > 0, "no cases");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    char tag[512];
    snprintf(tag, sizeof(tag), "strip[%s]", name);
    SpecStripOptions o;
    char *err = NULL;
    if (!strip_case_options(kase, &o, &err)) {
      check(c, tag, 0, err != NULL ? err : "options refused");
      free(err);
      continue;
    }
    const char *text = som_json_str_or(kase, "text");
    SpecStripTextResult r;
    spec_strip_notation_text(text, &o, &r);
    char *got_text = spec_strip_text_result_to_json(&r);
    char *perr = NULL;
    SomJson *got_json = som_json_parse(got_text, &perr);
    char *got = json_canonical(got_json);
    char *want = json_canonical(som_json_get(kase, "expect"));
    char *d = byte_diff(tag, got, want);
    check(c, tag, strcmp(got, want) == 0, d);
    free(d);
    char *back = strip_unstrip(r.text, &r);
    snprintf(tag, sizeof(tag), "strip[%s].pieces", name);
    check(c, tag, strcmp(back, text) == 0, back);
    free(back);
    const SomJson *drop = som_json_get(kase, "drop");
    if (som_json_array_len(drop) == 1 &&
        strcmp(som_json_as_str(som_json_array_at(drop, 0)) != NULL
                   ? som_json_as_str(som_json_array_at(drop, 0))
                   : "",
               "comments") == 0) {
      char *plain = spec_strip_annotations_text(text);
      snprintf(tag, sizeof(tag), "strip[%s].stripAnnotationsText", name);
      check(c, tag, strcmp(plain, r.text) == 0, plain);
      free(plain);
    }
    free(got);
    free(want);
    free(perr);
    som_json_free(got_json);
    free(got_text);
    spec_strip_text_result_free(&r);
  }
  const SomJson *usage = som_json_get(table, "usageCases");
  size_t un = som_json_array_len(usage);
  check(c, "strip.usageCases", un > 0, "no usage cases");
  for (size_t i = 0; i < un; i++) {
    const SomJson *kase = som_json_array_at(usage, i);
    char tag[512];
    snprintf(tag, sizeof(tag), "strip.usage[%s]",
             som_json_str_or(kase, "name"));
    SpecStripOptions o;
    char *err = NULL;
    char *got_text;
    if (strip_case_options(kase, &o, &err)) {
      got_text = spec_strip_options_to_json(&o);
    } else {
      SomBuf b;
      som_buf_init(&b);
      som_buf_puts(&b, "{\"error\":");
      put_json_str(&b, err != NULL ? err : "");
      som_buf_putc(&b, '}');
      got_text = som_buf_take(&b);
    }
    free(err);
    char *perr = NULL;
    SomJson *got_json = som_json_parse(got_text, &perr);
    char *got = json_canonical(got_json);
    char *want = json_canonical(som_json_get(kase, "expect"));
    char detail[4096];
    snprintf(detail, sizeof(detail), "got %s want %s", got, want);
    check(c, tag, strcmp(got, want) == 0, detail);
    free(got);
    free(want);
    free(perr);
    som_json_free(got_json);
    free(got_text);
  }

  /* headerCases: the readable header's parse, and format and parse are
   * inverse. */
  const SomJson *headers = som_json_get(table, "headerCases");
  size_t hn = som_json_array_len(headers);
  check(c, "strip.headerCases", hn > 0, "no header cases");
  for (size_t i = 0; i < hn; i++) {
    const SomJson *kase = som_json_array_at(headers, i);
    char tag[512];
    snprintf(tag, sizeof(tag), "strip.header[%s]",
             som_json_str_or(kase, "name"));
    char *got_text = strip_header_json(som_json_str_or(kase, "line"));
    char *perr = NULL;
    SomJson *got_json = som_json_parse(got_text, &perr);
    char *got = json_canonical(got_json);
    char *want = json_canonical(som_json_get(kase, "expect"));
    char detail[4096];
    snprintf(detail, sizeof(detail), "got %s want %s", got, want);
    check(c, tag, strcmp(got, want) == 0, detail);
    const char *format = som_json_str_or(got_json, "format");
    if (format[0] != '\0') {
      char *again = strip_header_json(format);
      SomJson *again_json = som_json_parse(again, &perr);
      snprintf(tag, sizeof(tag), "strip.header[%s].inverse",
               som_json_str_or(kase, "name"));
      check(c, tag, strcmp(som_json_str_or(again_json, "format"), format) == 0,
            again);
      som_json_free(again_json);
      free(again);
    }
    free(got);
    free(want);
    free(perr);
    som_json_free(got_json);
    free(got_text);
  }

  /* documentCases: the document strip over the corpus model and the shared
   * schema, unless the case says `model: false`. */
  char *yaml = read_corpus("docspecs_schema.yaml");
  DocSpecsSchema *schema = NULL;
  char *serr = NULL;
  if (!docspecs_schema_from_yaml_text(yaml, &schema, &serr)) {
    fprintf(stderr, "docspecs schema: %s\n", serr ? serr : "(no message)");
    exit(2);
  }
  free(yaml);
  free(serr);
  const SomJson *docs = som_json_get(table, "documentCases");
  size_t dn = som_json_array_len(docs);
  check(c, "strip.documentCases", dn > 0, "no document cases");
  for (size_t i = 0; i < dn; i++) {
    const SomJson *kase = som_json_array_at(docs, i);
    const char *name = som_json_str_or(kase, "name");
    char tag[512];
    snprintf(tag, sizeof(tag), "strip.document[%s]", name);
    SpecStripOptions o;
    char *err = NULL;
    if (!strip_case_options(kase, &o, &err)) {
      check(c, tag, 0, err != NULL ? err : "options refused");
      free(err);
      continue;
    }
    DocumentJson state;
    document_json_from_json(som_json_get(kase, "state"), &state);
    SpecDocument doc;
    doc_from_state(&doc, &state);
    document_json_free(&state);
    const SomJson *model_flag = som_json_get(kase, "model");
    int with_model = !(model_flag != NULL && !som_json_bool_or(kase, "model"));
    SpecReadableSource src;
    const SomJson *sj = som_json_get(kase, "source");
    if (sj != NULL) {
      src.file = (char *)som_json_str_or(sj, "file");
      src.revision = (char *)som_json_as_str(som_json_get(sj, "revision"));
      src.commit = (char *)som_json_as_str(som_json_get(sj, "commit"));
      src.dirty = som_json_bool_or(sj, "dirty");
    }
    const SomJson *rt = som_json_get(kase, "rootType");
    SpecDocumentStripOptions extra;
    memset(&extra, 0, sizeof(extra));
    extra.model = with_model ? model : NULL;
    extra.schema = with_model ? schema : NULL;
    extra.root_type = rt != NULL ? som_json_as_str(rt) : NULL;
    extra.source = sj != NULL ? &src : NULL;
    SpecStripResult r;
    spec_document_strip(&doc, &o, &extra, &r);
    char *got_text = spec_strip_result_to_json(&r);
    char *perr = NULL;
    SomJson *got_json = som_json_parse(got_text, &perr);
    const SomJson *want_json = som_json_get(kase, "expect");
    const char *keys[] = {
        "kept",     "removedItems", "appendix",       "dropped",  "unmarked",
        "appended", "marksDropped", "readableHeader", "readable", "findings"};
    for (size_t k = 0; k < sizeof(keys) / sizeof(keys[0]); k++) {
      char *got = json_canonical(som_json_get(got_json, keys[k]));
      char *want = json_canonical(som_json_get(want_json, keys[k]));
      snprintf(tag, sizeof(tag), "strip.document[%s].%s", name, keys[k]);
      char *d = byte_diff(tag, got, want);
      check(c, tag, strcmp(got, want) == 0, d);
      free(d);
      free(got);
      free(want);
    }
    DocumentJson gd, wd;
    document_json_from_json(som_json_get(got_json, "document"), &gd);
    document_json_from_json(som_json_get(want_json, "document"), &wd);
    char *g = document_json_to_canonical_json(&gd);
    char *w = document_json_to_canonical_json(&wd);
    char detail[4096];
    snprintf(detail, sizeof(detail), "got %s want %s", g, w);
    snprintf(tag, sizeof(tag), "strip.document[%s].document", name);
    check(c, tag, strcmp(g, w) == 0, detail);
    /* The readable rendition reads back with its header (SOM §11.1). */
    if (r.readable != NULL) {
      SpecMarkdownResult parsed;
      spec_markdown_parse(model, r.readable, &parsed);
      snprintf(tag, sizeof(tag), "strip.document[%s].readsBackHeader", name);
      check(c, tag,
            parsed.readable_header != NULL &&
                strcmp(parsed.readable_header, r.readable_header) == 0,
            parsed.readable_header != NULL ? parsed.readable_header : "null");
      spec_markdown_result_free(&parsed);
    }
    /* stripped() is the strip with `drop: [comments]` alone. */
    if (!with_model && o.drop == (1u << spec_strip_kind_index("comments")) &&
        o.unmark == 0 && o.appendix == 0) {
      SpecReviewAnnotations ra = spec_review_annotations_make(&doc, NULL);
      SpecDocument *plain = spec_review_annotations_stripped(&ra);
      DocumentJson pj;
      spec_document_to_json(plain, &pj);
      char *pc = document_json_to_canonical_json(&pj);
      snprintf(tag, sizeof(tag), "strip.document[%s].stripped()", name);
      check(c, tag, strcmp(pc, w) == 0, pc);
      free(pc);
      document_json_free(&pj);
      spec_document_free(plain);
      free(plain);
    }
    free(g);
    free(w);
    document_json_free(&gd);
    document_json_free(&wd);
    free(perr);
    som_json_free(got_json);
    free(got_text);
    spec_strip_result_free(&r);
    spec_document_free(&doc);
  }
  docspecs_schema_free(schema);
  som_json_free(table);
}

/* ---- the merge back (strip_merge_cases.json, SOM §11.10) ----------------- */

/* `text` with each `[find, replace]` of `edits` applied; each `find` must
 * occur exactly once (an empty `find` fills an empty text). NULL with
 * `*error` when an edit does not apply. Owned. */
static char *apply_case_edits(const char *text, const SomJson *edits,
                              const char **error) {
  char *out = som_strdup(text);
  size_t n = som_json_array_len(edits);
  for (size_t i = 0; i < n; i++) {
    const SomJson *e = som_json_array_at(edits, i);
    const char *find = som_json_as_str(som_json_array_at(e, 0));
    const char *replace = som_json_as_str(som_json_array_at(e, 1));
    if (find == NULL || replace == NULL) {
      *error = "an edit is not a [find, replace] pair";
      free(out);
      return NULL;
    }
    if (find[0] == '\0') {
      if (out[0] != '\0') {
        *error = "an empty find needs an empty text";
        free(out);
        return NULL;
      }
      free(out);
      out = som_strdup(replace);
      continue;
    }
    const char *at = strstr(out, find);
    if (at == NULL || strstr(at + 1, find) != NULL) {
      *error = "an edit's find does not occur exactly once";
      free(out);
      return NULL;
    }
    SomBuf b;
    som_buf_init(&b);
    som_buf_putn(&b, out, (size_t)(at - out));
    som_buf_puts(&b, replace);
    som_buf_puts(&b, at + strlen(find));
    free(out);
    out = som_buf_take(&b);
  }
  return out;
}

/* A case's readable source, borrowing its strings. */
static int case_source(const SomJson *kase, SpecReadableSource *src) {
  const SomJson *sj = som_json_get(kase, "source");
  if (sj == NULL)
    return 0;
  src->file = (char *)som_json_str_or(sj, "file");
  src->revision = (char *)som_json_as_str(som_json_get(sj, "revision"));
  src->commit = (char *)som_json_as_str(som_json_get(sj, "commit"));
  src->dirty = som_json_bool_or(sj, "dirty");
  return 1;
}

static SpecDocument *heap_doc_from_json(const SomJson *v) {
  DocumentJson j;
  document_json_from_json(v, &j);
  SpecDocument *d = malloc(sizeof(SpecDocument));
  doc_from_state(d, &j);
  document_json_free(&j);
  return d;
}

static void release_doc(SpecDocument *d) {
  if (d == NULL)
    return;
  spec_document_free(d);
  free(d);
}

/* `commits[source.commit]`, as the header's commit loads it. */
static SpecDocument *case_load_base(const SpecReadableSource *source,
                                    void *context) {
  const SomJson *commits = context;
  if (commits == NULL || source->commit == NULL)
    return NULL;
  const SomJson *state = som_json_get(commits, source->commit);
  return state == NULL ? NULL : heap_doc_from_json(state);
}

static void test_strip_merge(Checker *c, const SpecModel *model) {
  SomJson *table = read_json("strip_merge_cases.json");
  char *yaml = read_corpus("docspecs_schema.yaml");
  DocSpecsSchema *schema = NULL;
  char *serr = NULL;
  if (!docspecs_schema_from_yaml_text(yaml, &schema, &serr)) {
    fprintf(stderr, "docspecs schema: %s\n", serr ? serr : "(no message)");
    exit(2);
  }
  free(yaml);
  free(serr);

  /* valueCases: the original stripped with the case's switches, the edits
   * applied to the stripped text, and the merge of that onto the original. */
  const SomJson *values = som_json_get(table, "valueCases");
  size_t vn = som_json_array_len(values);
  check(c, "merge.valueCases", vn > 0, "no value cases");
  for (size_t i = 0; i < vn; i++) {
    const SomJson *kase = som_json_array_at(values, i);
    char tag[512];
    snprintf(tag, sizeof(tag), "merge.value[%s]",
             som_json_str_or(kase, "name"));
    SpecStripOptions o;
    char *err = NULL;
    if (!strip_case_options(kase, &o, &err)) {
      check(c, tag, 0, err != NULL ? err : "options refused");
      free(err);
      continue;
    }
    const char *original = som_json_str_or(kase, "original");
    SpecStripTextResult st;
    spec_strip_notation_text(original, &o, &st);
    const char *eerr = NULL;
    char *edited =
        apply_case_edits(st.text, som_json_get(kase, "edits"), &eerr);
    if (edited == NULL) {
      check(c, tag, 0, eerr);
      spec_strip_text_result_free(&st);
      continue;
    }
    SpecStripValueMerge m;
    spec_merge_stripped_value(original, st.text, edited, st.pieces,
                              st.pieces_len, &m);
    char *got_text = spec_strip_value_merge_to_json(&m);
    char *perr = NULL;
    SomJson *got_json = som_json_parse(got_text, &perr);
    char *got = json_canonical(got_json);
    char *want = json_canonical(som_json_get(kase, "expect"));
    char *d = byte_diff(tag, got, want);
    check(c, tag, strcmp(got, want) == 0, d);
    free(d);
    free(got);
    free(want);
    free(perr);
    som_json_free(got_json);
    free(got_text);
    spec_strip_value_merge_free(&m);
    free(edited);
    spec_strip_text_result_free(&st);
  }

  /* documentCases: `state` stripped (with the case's switches and `source`)
   * into a readable rendition, the edits applied to it, and the merge of that
   * onto `current` (else `state`); `options` names switches given beside the
   * header, `base` a base given by hand, `commits` what the header's commit
   * loads. A usage error gives `{error}`. */
  const SomJson *docs = som_json_get(table, "documentCases");
  size_t dn = som_json_array_len(docs);
  check(c, "merge.documentCases", dn > 0, "no document cases");
  for (size_t i = 0; i < dn; i++) {
    const SomJson *kase = som_json_array_at(docs, i);
    const char *name = som_json_str_or(kase, "name");
    char tag[512];
    snprintf(tag, sizeof(tag), "merge.document[%s]", name);
    SpecStripOptions o;
    char *err = NULL;
    if (!strip_case_options(kase, &o, &err)) {
      check(c, tag, 0, err != NULL ? err : "options refused");
      free(err);
      continue;
    }
    SpecDocument *state = heap_doc_from_json(som_json_get(kase, "state"));
    SpecReadableSource src;
    int has_source = case_source(kase, &src);
    SpecDocumentStripOptions so = {
        model, schema, NULL, has_source ? &src : NULL, NULL, NULL, NULL};
    SpecStripResult sr;
    spec_document_strip(state, &o, &so, &sr);
    if (sr.readable == NULL) {
      check(c, tag, 0, "the state renders no readable rendition");
      spec_strip_result_free(&sr);
      release_doc(state);
      continue;
    }
    const char *eerr = NULL;
    char *edited =
        apply_case_edits(sr.readable, som_json_get(kase, "edits"), &eerr);
    spec_strip_result_free(&sr);
    if (edited == NULL) {
      check(c, tag, 0, eerr);
      release_doc(state);
      continue;
    }
    const SomJson *given = som_json_get(kase, "options");
    SpecStripOptions go;
    if (given != NULL && !strip_case_options(given, &go, &err)) {
      check(c, tag, 0, err != NULL ? err : "given options refused");
      free(err);
      free(edited);
      release_doc(state);
      continue;
    }
    SpecDocument *current =
        som_json_get(kase, "current") != NULL
            ? heap_doc_from_json(som_json_get(kase, "current"))
            : NULL;
    SpecDocument *base = som_json_get(kase, "base") != NULL
                             ? heap_doc_from_json(som_json_get(kase, "base"))
                             : NULL;
    SpecStripMergeOptions mo;
    memset(&mo, 0, sizeof(mo));
    mo.model = model;
    mo.schema = schema;
    mo.options = given != NULL ? &go : NULL;
    mo.current_revision =
        som_json_as_str(som_json_get(kase, "currentRevision"));
    mo.base = base;
    mo.load_base = case_load_base;
    mo.load_base_context = (void *)som_json_get(kase, "commits");
    SpecStripMergeResult r;
    char *usage = NULL;
    SomBuf b;
    som_buf_init(&b);
    if (spec_strip_merge(current != NULL ? current : state, edited, &mo, &r,
                         &usage)) {
      som_buf_puts(&b, "{\"exitCode\":");
      som_buf_puti(&b, spec_strip_merge_result_exit_code(&r));
      som_buf_puts(&b, r.stale ? ",\"stale\":true" : ",\"stale\":false");
      som_buf_puts(&b, ",\"report\":[");
      SomStrList report;
      spec_strip_merge_result_report(&r, &report);
      for (size_t k = 0; k < report.len; k++) {
        if (k > 0)
          som_buf_putc(&b, ',');
        put_json_str(&b, report.items[k]);
      }
      som_strlist_free(&report);
      som_buf_putc(&b, ']');
      som_buf_puts(&b, "}");
    } else {
      som_buf_puts(&b, "{\"error\":");
      put_json_str(&b, usage != NULL ? usage : "");
      som_buf_putc(&b, '}');
    }
    char *got_text = som_buf_take(&b);
    char *perr = NULL;
    SomJson *got_json = som_json_parse(got_text, &perr);
    const SomJson *want_json = som_json_get(kase, "expect");
    const char *keys[] = {"exitCode", "stale", "report", "error"};
    for (size_t k = 0; k < sizeof(keys) / sizeof(keys[0]); k++) {
      char *g = json_canonical(som_json_get(got_json, keys[k]));
      char *w = json_canonical(som_json_get(want_json, keys[k]));
      snprintf(tag, sizeof(tag), "merge.document[%s].%s", name, keys[k]);
      char *d = byte_diff(tag, g, w);
      check(c, tag, strcmp(g, w) == 0, d);
      free(d);
      free(g);
      free(w);
    }
    /* The merged document, or null when nothing may be written. */
    if (usage == NULL) {
      const SomJson *wd = som_json_get(want_json, "document");
      int want_null = wd == NULL || wd->type == SOM_JSON_NULL;
      snprintf(tag, sizeof(tag), "merge.document[%s].document", name);
      if (want_null) {
        check(c, tag, r.document == NULL, "a document where none was expected");
      } else if (r.document == NULL) {
        check(c, tag, 0, "no document");
      } else {
        DocumentJson gj, wj;
        spec_document_to_json(r.document, &gj);
        document_json_from_json(wd, &wj);
        char *g = document_json_to_canonical_json(&gj);
        char *w = document_json_to_canonical_json(&wj);
        char detail[4096];
        snprintf(detail, sizeof(detail), "got %s want %s", g, w);
        check(c, tag, strcmp(g, w) == 0, detail);
        free(g);
        free(w);
        document_json_free(&gj);
        document_json_free(&wj);
      }
      spec_strip_merge_result_free(&r);
    }
    free(usage);
    free(perr);
    som_json_free(got_json);
    free(got_text);
    release_doc(current);
    release_doc(base);
    free(edited);
    release_doc(state);
  }
  docspecs_schema_free(schema);
  som_json_free(table);
}

/* Appends `s` as a JSON string literal, or `null` when `s` is NULL. */
static void buf_json_str(SomBuf *b, const char *s) {
  if (s == NULL) {
    som_buf_puts(b, "null");
    return;
  }
  char *e = som_json_encode_str(s);
  som_buf_puts(b, e);
  free(e);
}

/* generation_unit_cases.json, run like the TypeScript reference's
 * `testGenerationUnits`: the standard emitters in order, then per case the
 * register's units (id, kind, path, mappings, emitters), each unit's mapper
 * per area, the default units per area and each section's stored units
 * override, compared with `expect` as one JSON value. */
static void test_generation_units(Checker *c, const SpecModel *model) {
  SomJson *table = read_json("generation_unit_cases.json");

  SomStrList want_emitters;
  json_str_list(som_json_get(table, "standardEmitters"), &want_emitters);
  int emitters_ok = want_emitters.len == SPEC_STANDARD_EMITTERS_LEN;
  for (size_t i = 0; emitters_ok && i < want_emitters.len; i++) {
    emitters_ok =
        strcmp(want_emitters.items[i], SPEC_STANDARD_EMITTERS[i]) == 0;
  }
  SomBuf eb;
  som_buf_init(&eb);
  for (size_t i = 0; i < SPEC_STANDARD_EMITTERS_LEN; i++) {
    som_buf_puts(&eb, i > 0 ? "," : "");
    som_buf_puts(&eb, SPEC_STANDARD_EMITTERS[i]);
  }
  char *edetail = som_buf_take(&eb);
  check(c, "generationUnits.standardEmitters", emitters_ok, edetail);
  free(edetail);
  som_strlist_free(&want_emitters);

  const SomJson *areas = som_json_get(table, "areas");
  size_t areas_len = som_json_array_len(areas);
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "generationUnits.cases", n > 0,
        "no cases in generation_unit_cases.json");
  for (size_t ci = 0; ci < n; ci++) {
    const SomJson *kase = som_json_array_at(cases, ci);
    DocumentJson state;
    document_json_from_json(som_json_get(kase, "state"), &state);
    SpecDocument doc;
    doc_from_state(&doc, &state);
    document_json_free(&state);

    SpecGenerationUnitList units;
    spec_generation_units(model, &doc, &units);

    SomBuf b;
    som_buf_init(&b);
    som_buf_puts(&b, "{\"units\":[");
    for (size_t i = 0; i < units.len; i++) {
      const SpecGenerationUnit *u = &units.items[i];
      som_buf_puts(&b, i > 0 ? ",{\"unitId\":" : "{\"unitId\":");
      buf_json_str(&b, u->unit_id);
      som_buf_puts(&b, ",\"kind\":");
      buf_json_str(&b, u->kind);
      som_buf_puts(&b, ",\"path\":");
      buf_json_str(&b, u->path);
      som_buf_puts(&b, ",\"mappings\":[");
      for (size_t k = 0; k < u->mappings_len; k++) {
        som_buf_puts(&b, k > 0 ? ",{\"area\":" : "{\"area\":");
        buf_json_str(&b, u->mappings[k].area);
        som_buf_puts(&b, ",\"mapping\":");
        buf_json_str(&b, u->mappings[k].mapping);
        som_buf_putc(&b, '}');
      }
      som_buf_puts(&b, "],\"emitters\":[");
      for (size_t k = 0; k < u->emitters_len; k++) {
        som_buf_puts(&b, k > 0 ? "," : "");
        buf_json_str(&b, u->emitters[k]);
      }
      som_buf_puts(&b, "]}");
    }
    som_buf_puts(&b, "],\"mappingFor\":{");
    for (size_t i = 0; i < units.len; i++) {
      const SpecGenerationUnit *u = &units.items[i];
      som_buf_puts(&b, i > 0 ? "," : "");
      buf_json_str(&b, u->unit_id);
      som_buf_puts(&b, ":{");
      for (size_t a = 0; a < areas_len; a++) {
        const char *area = som_json_as_str(som_json_array_at(areas, a));
        som_buf_puts(&b, a > 0 ? "," : "");
        buf_json_str(&b, area);
        som_buf_putc(&b, ':');
        buf_json_str(&b, spec_generation_unit_mapping_for(u, area));
      }
      som_buf_putc(&b, '}');
    }
    som_buf_puts(&b, "},\"defaultUnits\":{");
    for (size_t a = 0; a < areas_len; a++) {
      const char *area = som_json_as_str(som_json_array_at(areas, a));
      SomStrList ids;
      spec_default_units(&units, area, &ids);
      som_buf_puts(&b, a > 0 ? "," : "");
      buf_json_str(&b, area);
      som_buf_puts(&b, ":[");
      for (size_t k = 0; k < ids.len; k++) {
        som_buf_puts(&b, k > 0 ? "," : "");
        buf_json_str(&b, ids.items[k]);
      }
      som_buf_putc(&b, ']');
      som_strlist_free(&ids);
    }
    som_buf_puts(&b, "},\"sectionUnits\":{");
    const SomJson *sections = som_json_get(kase, "sections");
    for (size_t k = 0; k < som_json_array_len(sections); k++) {
      const char *p = som_json_as_str(som_json_array_at(sections, k));
      som_buf_puts(&b, k > 0 ? "," : "");
      buf_json_str(&b, p);
      som_buf_putc(&b, ':');
      buf_json_str(&b, spec_document_units(&doc, p));
    }
    som_buf_puts(&b, "}}");
    char *raw = som_buf_take(&b);

    char *perr = NULL;
    SomJson *got_json = som_json_parse(raw, &perr);
    char *got = got_json != NULL ? json_canonical(got_json)
                                 : som_strdup(perr ? perr : "(unparsable)");
    char *want = json_canonical(som_json_get(kase, "expect"));
    char tag[640];
    snprintf(tag, sizeof(tag), "generationUnits[%s]",
             som_json_str_or(kase, "name"));
    char *d = byte_diff(tag, got, want);
    check(c, tag, got_json != NULL && strcmp(got, want) == 0, d);
    free(d);
    free(got);
    free(want);
    free(perr);
    if (got_json != NULL) {
      som_json_free(got_json);
    }
    free(raw);
    spec_generation_unit_list_free(&units);
    spec_document_free(&doc);
  }
  som_json_free(table);
}

/* ---- the impact walk (spec_impact_walk, impact_walk_cases.json) --------- */

/* A folder list from the case's `tests` / `code` (`null`: none given, NULL
 * returned; else `*l` is filled and returned). */
static const SpecImpactFolderList *impact_folders(const SomJson *v,
                                                  SpecImpactFolderList *l) {
  spec_impact_folder_list_init(l);
  if (v == NULL || v->type != SOM_JSON_ARRAY) {
    return NULL;
  }
  for (size_t i = 0; i < som_json_array_len(v); i++) {
    const SomJson *f = som_json_array_at(v, i);
    spec_impact_folder_list_push(l, som_json_str_or(f, "path"),
                                 som_json_bool_or(f, "present"));
  }
  return l;
}

/* Compares JSON text `got` with the case's expectation canonically. */
static void check_impact_json(Checker *c, const char *tag, const char *got,
                              const SomJson *want) {
  char *perr = NULL;
  SomJson *got_json = som_json_parse(got, &perr);
  char *g = got_json != NULL ? json_canonical(got_json)
                             : som_strdup(perr ? perr : "(unparsable)");
  char *w = json_canonical(want);
  char *d = byte_diff(tag, g, w);
  check(c, tag, got_json != NULL && strcmp(g, w) == 0, d);
  free(d);
  free(g);
  free(w);
  free(perr);
  if (got_json != NULL) {
    som_json_free(got_json);
  }
}

/* impact_walk_cases.json, run like the TypeScript reference's
 * `testImpactWalk`: the walk, the level, the document files and the
 * Markdown of each case, against its `expect`. */
static void test_impact_walk(Checker *c) {
  SomJson *table = read_json("impact_walk_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  check(c, "impactWalk.cases", n > 0, "no cases in impact_walk_cases.json");
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *name = som_json_str_or(kase, "name");
    const SomJson *model_json = som_json_get(kase, "model");
    SomJson *model_file = NULL;
    if (som_json_as_str(model_json) != NULL) {
      model_file = read_json(som_json_as_str(model_json));
      model_json = model_file;
    }
    SpecModel *model = spec_model_from_json(model_json);
    char tag[640];
    snprintf(tag, sizeof(tag), "impactWalk[%s].model", name);
    check(c, tag, model != NULL, "model did not load");
    if (model == NULL) {
      if (model_file != NULL)
        som_json_free(model_file);
      continue;
    }

    const SomJson *docs = som_json_get(kase, "documents");
    size_t docs_len =
        docs != NULL && docs->type == SOM_JSON_OBJECT ? docs->as.object.len : 0;
    const char **types =
        (const char **)calloc(docs_len ? docs_len : 1, sizeof(char *));
    SpecDocument *store =
        (SpecDocument *)calloc(docs_len ? docs_len : 1, sizeof(SpecDocument));
    const SpecDocument **documents = (const SpecDocument **)calloc(
        docs_len ? docs_len : 1, sizeof(SpecDocument *));
    for (size_t d = 0; d < docs_len; d++) {
      const SomJsonMember *m = &docs->as.object.members[d];
      const SomJson *state_json = m->value;
      SomJson *state_file = NULL;
      if (som_json_as_str(state_json) != NULL) {
        state_file = read_json(som_json_as_str(state_json));
        state_json = state_file;
      }
      DocumentJson state;
      document_json_from_json(state_json, &state);
      doc_from_state(&store[d], &state);
      document_json_free(&state);
      if (state_file != NULL)
        som_json_free(state_file);
      types[d] = m->key;
      documents[d] = &store[d];
    }

    SpecImpactWalk walk;
    char *err = NULL;
    int ok = spec_impact_walk(model, types, documents, docs_len, &walk, &err);
    snprintf(tag, sizeof(tag), "impactWalk[%s].ok", name);
    check(c, tag, ok, err != NULL ? err : "");
    free(err);
    if (ok) {
      SomStrList listing;
      json_str_list(som_json_get(kase, "listing"), &listing);
      SpecImpactFolderList tests_l, code_l;
      const SpecImpactFolderList *tests =
          impact_folders(som_json_get(kase, "tests"), &tests_l);
      const SpecImpactFolderList *code =
          impact_folders(som_json_get(kase, "code"), &code_l);
      SpecImpactLevel level;
      spec_impact_level(model, &walk, &listing, tests, code, &level);
      const SomJson *expect = som_json_get(kase, "expect");

      char *walk_json = spec_impact_walk_to_json(&walk);
      snprintf(tag, sizeof(tag), "impactWalk[%s].walk", name);
      check_impact_json(c, tag, walk_json, som_json_get(expect, "walk"));
      free(walk_json);

      char *level_json = spec_impact_level_to_json(&level);
      snprintf(tag, sizeof(tag), "impactWalk[%s].level", name);
      check_impact_json(c, tag, level_json, som_json_get(expect, "level"));
      free(level_json);

      SomStrList files;
      spec_impact_document_files(&listing, &files);
      SomStrList want_files;
      json_str_list(som_json_get(expect, "documentFiles"), &want_files);
      snprintf(tag, sizeof(tag), "impactWalk[%s].documentFiles", name);
      char *got_joined = som_strlist_join(&files, ", ");
      check(c, tag, strlist_eq(&files, &want_files), got_joined);
      free(got_joined);
      som_strlist_free(&files);
      som_strlist_free(&want_files);

      char *markdown = spec_impact_walk_markdown(&walk, &level);
      const char *want_md = som_json_str_or(expect, "markdown");
      snprintf(tag, sizeof(tag), "impactWalk[%s].markdown", name);
      char *d = byte_diff(tag, markdown, want_md != NULL ? want_md : "");
      check(c, tag, want_md != NULL && strcmp(markdown, want_md) == 0, d);
      free(d);
      free(markdown);

      spec_impact_level_free(&level);
      spec_impact_folder_list_free(&tests_l);
      spec_impact_folder_list_free(&code_l);
      som_strlist_free(&listing);
      spec_impact_walk_free(&walk);
    }

    for (size_t d = 0; d < docs_len; d++) {
      spec_document_free(&store[d]);
    }
    free(store);
    free(documents);
    free(types);
    spec_model_free(model);
    if (model_file != NULL)
      som_json_free(model_file);
  }

  /* A document keyed by a type the model has no root for is refused. */
  {
    SpecModel *model = load_model();
    SpecDocument doc;
    spec_document_init(&doc);
    const char *types[] = {"NoSuchRoot"};
    const SpecDocument *documents[] = {&doc};
    SpecImpactWalk walk;
    char *err = NULL;
    int ok = spec_impact_walk(model, types, documents, 1, &walk, &err);
    check(c, "impactWalk.unknownRoot",
          !ok && err != NULL &&
              strstr(err, "no document root NoSuchRoot") != NULL,
          err != NULL ? err : "accepted");
    free(err);
    spec_impact_walk_free(&walk);
    spec_document_free(&doc);
    spec_model_free(model);
  }
  som_json_free(table);
}

/* ---- typed values (typed_value_cases.json) ----------------------------- */

/* Compares a formatted reading (owned, NULL when refused) with the case's
 * expectation (a string, or JSON null); frees `got`. */
static void check_typed_reading(Checker *c, const char *tag, char *got,
                                const SomJson *want) {
  const char *w = som_json_as_str(want);
  int ok = (got == NULL) ? (want != NULL && want->type == SOM_JSON_NULL)
                         : (w != NULL && strcmp(got, w) == 0);
  char detail[512];
  snprintf(detail, sizeof(detail), "got %s, want %s", got ? got : "null",
           w ? w : "null");
  check(c, tag, ok, detail);
  free(got);
}

static void test_typed_values(Checker *c) {
  SomJson *table = read_json("typed_value_cases.json");
  const SomJson *cases = som_json_get(table, "cases");
  size_t n = som_json_array_len(cases);
  for (size_t i = 0; i < n; i++) {
    const SomJson *kase = som_json_array_at(cases, i);
    const char *input = som_json_as_str(som_json_get(kase, "input"));
    char *quoted = som_json_encode_str(input);
    char tag[512];

    long long iv = 0;
    snprintf(tag, sizeof(tag), "typedValues[%s].int", quoted);
    check_typed_reading(c, tag,
                        som_parse_int(input, &iv) ? som_format_int(iv) : NULL,
                        som_json_get(kase, "int"));

    double dv = 0.0;
    snprintf(tag, sizeof(tag), "typedValues[%s].double", quoted);
    check_typed_reading(
        c, tag, som_parse_double(input, &dv) ? som_format_double(dv) : NULL,
        som_json_get(kase, "double"));

    /* A case without a `num` key carries no num expectation. */
    const SomJson *want_num = som_json_get(kase, "num");
    if (want_num != NULL) {
      SomValue nv = som_value_none();
      char *got = som_parse_num(input, &nv) ? som_format_num(&nv) : NULL;
      som_value_free(&nv);
      snprintf(tag, sizeof(tag), "typedValues[%s].num", quoted);
      check_typed_reading(c, tag, got, want_num);
    }

    const SomJson *readable = som_json_get(kase, "readable");
    static const char *const types[3][2] = {
        {"int", "int"}, {"double", "double"}, {"num", "num?"}};
    for (size_t t = 0; t < 3; t++) {
      int want = som_json_bool_or(readable, types[t][0]);
      int got = som_typed_text_readable(types[t][1], input) ? 1 : 0;
      snprintf(tag, sizeof(tag), "typedValues[%s].readable.%s", quoted,
               types[t][0]);
      check(c, tag, got == want, got ? "readable" : "not readable");
    }
    free(quoted);
  }
  som_json_free(table);
}

int main(int argc, char **argv) {
  if (argc > 1) {
    snprintf(g_corpus_dir, sizeof(g_corpus_dir), "%s", argv[1]);
  }
  Checker c;
  checker_init(&c);
  SpecModel *model = load_model();
  char *tree_err = NULL;
  SomMetaTree *tree = som_build_meta_tree(model, "", &tree_err);
  if (tree == NULL) {
    fprintf(stderr, "build meta tree: %s\n",
            tree_err ? tree_err : "(no message)");
    free(tree_err);
    spec_model_free(model);
    return 2;
  }

  test_model_meta(&c, model);
  test_stamp(&c, model);
  test_editability(&c);
  test_state_round_trip(&c);
  test_yaml_encode(&c, tree);
  test_yaml_decode_round_trip(&c, tree);
  test_markdown_export(&c, model);
  test_markdown_round_trip(&c, model);
  test_markdown_memory_landing(&c, model);
  test_markdown_import_rejections(&c, model);
  test_markdown_apply(&c, model);
  test_yaml_review(&c, model, tree);
  test_reflection(&c, model);
  test_validation(&c, model);
  test_operations(&c);
  test_editor(&c, model);
  test_deprecated_fields(&c);
  test_preamble_prose(&c);
  test_section_id(&c);
  test_schema_id(&c);
  test_serialization_order(&c);
  test_docspecs(&c);
  test_embedded(&c);
  test_notation(&c);
  test_strip(&c, model);
  test_strip_merge(&c, model);
  test_docspecs_replace(&c);
  test_docspecs_path(&c, model);
  test_text_pattern(&c);
  test_query(&c, model);
  test_projection(&c, model);
  test_codespecs_extract(&c, model);
  test_codespecs_records(&c);
  test_codespecs_gate(&c);
  test_cursor(&c, model);
  test_node_creation_cases(&c, model);
  test_node_creation_script(&c, model);
  test_assembly(&c);
  test_list_move(&c, model);
  test_annotations(&c, model, tree);
  test_team_annotations(&c, model, tree);
  test_review_merge(&c, model);
  test_inline_marks(&c, model, tree);
  test_change_marks(&c, model, tree);
  test_answers(&c, model);
  test_value_markdown(&c, model);
  test_generation_units(&c, model);
  test_impact_walk(&c);
  test_typed_values(&c);
  test_link_readers(&c);
  test_link_validation(&c);
  test_document_set(&c);
  test_derive_fields(&c);
  test_prefill_backfill(&c);
  test_link_rendition(&c);
  test_set_rendition(&c);
  test_rendition_schema_tier(&c);
  ds_release_real_model();

  int rc = checker_finish(&c);
  som_meta_tree_free(tree);
  spec_model_free(model);
  return rc;
}
