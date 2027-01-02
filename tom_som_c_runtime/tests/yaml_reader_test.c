/* The document codec's YAML reader refuses text it cannot read instead of
 * dropping it (src/yaml.c `yaml_parse_checked`, tom_specs yamlstrict1), as
 * the TypeScript runtime's tests/yaml_test.ts pins it.
 *
 * Found by vscode_extension markedold1: a script wrote a mark with a line
 * break into a block scalar and left the next line unindented. The reader
 * skipped that line as "not a mapping entry", the dedent after it ended the
 * top-level mapping, and every line after it was silently left out.
 *
 *   YR-1 a line of a mapping without a key is refused, naming its 1-based line
 *   YR-2 text left after the top-level node (a dedent back into nowhere) is
 *        refused, naming the line
 *   YR-3 the case of the finding: a block scalar ended by an unindented line,
 *        refused, not truncated
 *   YR-4 decode_yaml of a document holding such a line fails, so no tool reads
 *        it as a shorter document
 *   YR-5 well-formed YAML reads as before: block scalars with blank lines,
 *        comments, sequences of mappings, an empty text
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "tom_som_c_runtime.h"

static int g_checks = 0;
static int g_failures = 0;

static void check(const char *name, int cond, const char *detail) {
  ++g_checks;
  if (cond)
    return;
  ++g_failures;
  if (detail != NULL && detail[0] != '\0')
    fprintf(stderr, "FAIL %s: %s\n", name, detail);
  else
    fprintf(stderr, "FAIL %s\n", name);
}

/* Parses `text`, expecting a refusal at `line` whose message is `message`
 * (NULL: not compared). */
static void check_refused(const char *name, const char *text, size_t line,
                          const char *message) {
  YamlSyntaxError e;
  YamlValue *v = yaml_parse_checked(text, &e);
  char detail[512];
  snprintf(detail, sizeof detail, "line %zu, message <%s>", e.line,
           e.message ? e.message : "(null)");
  check(name, v == NULL && e.message != NULL, detail);
  check(name, e.line == line, detail);
  if (message != NULL) {
    check(name, e.message != NULL && strcmp(e.message, message) == 0, detail);
  }
  yaml_value_free(v);
  yaml_syntax_error_free(&e);
  check(name, yaml_parse(text) == NULL, "yaml_parse reads it");
}

static void test_keyless_line(void) {
  check_refused("YR-1", "a: 1\nno key here\nb: 2\n", 2,
                "line 2 cannot be read: a mapping entry needs a key: "
                "no key here");
}

static void test_text_left_over(void) {
  check_refused("YR-2", "  a: 1\nb: 2\n", 2,
                "line 2 cannot be read: it is not inside the document's "
                "top-level node: b: 2");
}

static void test_the_finding(void) {
  check_refused("YR-3",
                "a:\n"
                "  b:\n"
                "    source: |2-\n"
                "      first\n"
                "      BQ-421{++;\n"
                "DQ-219 (a) \xE2\x80\x94 x++}\n"
                "    rationale: |2-\n"
                "      r\n"
                "  c: |2-\n"
                "    Proposed\n",
                6, NULL);
}

static void test_long_line_cut(void) {
  /* 90 characters, the last ten after the cut: 79 kept, then `…`. */
  char text[256];
  char want[256];
  char line[91];
  for (int i = 0; i < 90; i++)
    line[i] = (char)('a' + i % 26);
  line[90] = '\0';
  snprintf(text, sizeof text, "a: 1\n%s\n", line);
  snprintf(want, sizeof want,
           "line 2 cannot be read: a mapping entry needs a key: %.79s"
           "\xE2\x80\xA6",
           line);
  check_refused("YR-1 cut", text, 2, want);
}

static void test_decode(void) {
  /* The text is read before the tree is used: no tree is needed. */
  SpecYamlContents contents;
  char *err = NULL;
  int ok = decode_yaml(
      "version: 2\ndocument:\n  X x:\n    a: |2-\n      one\nstray\n", NULL,
      &contents, &err);
  check("YR-4 decode_yaml fails", !ok, "");
  check("YR-4 names the line",
        err != NULL && strncmp(err, "line 6 cannot be read: ", 23) == 0,
        err ? err : "(null)");
  free(err);
}

static int str_is(const YamlValue *v, const char *want) {
  const char *s = yaml_as_str(v);
  return s != NULL && strcmp(s, want) == 0;
}

static void test_well_formed(void) {
  const char *text = "# a comment\n"
                     "a:\n"
                     "  b: |2-\n"
                     "    one\n"
                     "\n"
                     "    two\n"
                     "  # inside\n"
                     "  c: plain\n"
                     "list:\n"
                     "  - x: 1\n"
                     "    y: 2\n"
                     "  - z\n"
                     "d: |2-\n"
                     "  last\n";
  YamlSyntaxError e;
  YamlValue *v = yaml_parse_checked(text, &e);
  check("YR-5 reads", v != NULL && e.message == NULL,
        e.message ? e.message : "");
  if (v != NULL) {
    const YamlValue *a = yaml_get(v, "a");
    const YamlValue *list = yaml_get(v, "list");
    long long n = 0;
    check("YR-5 keys", v->type == YAML_MAP && v->as.map.len == 3, "");
    check("YR-5 a.b", str_is(yaml_get(a, "b"), "one\n\ntwo"), "");
    check("YR-5 a.c", str_is(yaml_get(a, "c"), "plain"), "");
    check("YR-5 a keys", a != NULL && a->type == YAML_MAP && a->as.map.len == 2,
          "");
    check("YR-5 list",
          list != NULL && list->type == YAML_SEQ && list->as.seq.len == 2, "");
    if (list != NULL && list->type == YAML_SEQ && list->as.seq.len == 2) {
      const YamlValue *first = list->as.seq.items[0];
      check("YR-5 list[0].x", yaml_as_int(yaml_get(first, "x"), &n) && n == 1,
            "");
      check("YR-5 list[0].y", yaml_as_int(yaml_get(first, "y"), &n) && n == 2,
            "");
      check("YR-5 list[1]", str_is(list->as.seq.items[1], "z"), "");
    }
    check("YR-5 d", str_is(yaml_get(v, "d"), "last"), "");
  }
  yaml_value_free(v);
  yaml_syntax_error_free(&e);

  YamlValue *empty = yaml_parse_checked("", &e);
  check("YR-5 empty text",
        empty != NULL && empty->type == YAML_MAP && empty->as.map.len == 0 &&
            e.message == NULL,
        "");
  yaml_value_free(empty);
}

int main(void) {
  test_keyless_line();
  test_text_left_over();
  test_the_finding();
  test_long_line_cut();
  test_decode();
  test_well_formed();
  if (g_failures == 0) {
    printf("yaml_reader_test: all %d checks passed.\n", g_checks);
    return 0;
  }
  fprintf(stderr, "yaml_reader_test: %d of %d checks FAILED\n", g_failures,
          g_checks);
  return 1;
}
