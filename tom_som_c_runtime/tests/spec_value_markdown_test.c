/* The canonical form of value Markdown (SOM §11.3, *Markdown inside a
 * value*) — a port of the Dart runtime's `spec_value_markdown_test.dart`
 * (every rule with its non-cases, and the fixed point) and of the parts of
 * `spec_value_markdown_apply_test.dart` this runtime has: reading a
 * rendition, the editor, and the review tools with a model.
 *
 * Reads the shared corpus model (`../tom_som_conformance/corpus/
 * model.meta.json`). Exit status 0 when every check passes. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "tom_som_c_runtime.h"

#define AT "2027-03-01T10:00+01:00"

static int g_checks = 0;
static int g_failures = 0;

static void check_str(const char *name, const char *got, const char *want) {
  ++g_checks;
  if (got != NULL && strcmp(got, want) == 0)
    return;
  ++g_failures;
  fprintf(stderr, "FAIL %s: got <%s>, want <%s>\n", name, got ? got : "(null)",
          want);
}

static void check(const char *name, int cond) {
  ++g_checks;
  if (cond)
    return;
  ++g_failures;
  fprintf(stderr, "FAIL %s\n", name);
}

/* `input` normalizes to `output`, and `output` is a fixed point. */
static void canonical(const char *input, const char *output) {
  char *a = spec_normalize_value_markdown(input);
  check_str(input, a, output);
  char *b = spec_normalize_value_markdown(output);
  check_str(output, b, output);
  free(a);
  free(b);
}

/* `text` is already canonical: nothing changes. */
static void unchanged(const char *text) { canonical(text, text); }

static void normalizer(void) {
  /* Tables. */
  canonical(
      "|Name|Type|Size|\n|:---|:-:|--:|\n|a|`x|y`|3|",
      "| Name | Type | Size |\n| :--- | :---: | ---: |\n| a | `x | y` | 3 |");
  canonical("a | b\n--|--\n1 |", "| a | b |\n| --- | --- |\n| 1 |");
  canonical("| a | |\n|---|---|", "| a | |\n| --- | --- |");
  canonical("Text above.\n| a |\n|---|\n| 1 |\nText below.",
            "Text above.\n\n| a |\n| --- |\n| 1 |\n\nText below.");
  canonical("|a\\|b|c|\n|-|-|", "| a\\|b | c |\n| --- | --- |");
  unchanged("a | b\nc | d");
  unchanged("| a | b |\n| --- |");
  unchanged("```text\n|a|b|\n|-|-|\n```");
  /* Emphasis. */
  canonical("_No longer used._", "*No longer used.*");
  canonical("A __strong__ word.", "A **strong** word.");
  canonical("_Extrapolated — see iterations/sbpa05_notes.md._",
            "*Extrapolated — see iterations/sbpa05_notes.md.*");
  unchanged("snake_case and x_notes.md and __init__x");
  unchanged("___check here___ the target");
  unchanged("`_kept_` in code");
  unchanged("\\_not emphasis\\_");
  canonical("\\` _x_ \\`", "\\` *x* \\`");
  unchanged("_ spaced _");
  unchanged("_a*b_");
  /* Same-document references. */
  canonical("See [FRE-REQU-1](#FRE-REQU-1).", "See [FRE-REQU-1].");
  canonical("See [DAATT-ATTR-SLUG](#BJOEN-OBJE-TENANT/DAATT-ATTR-SLUG).",
            "See [DAATT-ATTR-SLUG].");
  unchanged("See [the slug](#DAATT-ATTR-SLUG).");
  unchanged("See [X](other.tomspecs.md#X).");
  unchanged("See [X](https://example.com/#X).");
  unchanged("See [X].");
  /* Bold lines. */
  canonical("**Security**\n\nTokens expire.", "**Security.** Tokens expire.");
  canonical("**Security**\nTokens expire.", "**Security.** Tokens expire.");
  canonical("**Why?**\n\nBecause.", "**Why?** Because.");
  canonical("__Security__\n\nTokens expire.", "**Security.** Tokens expire.");
  unchanged("**Security**");
  unchanged("**Security**\n\n- a list");
  unchanged("Text before.\n**Security**\nText after.");
  unchanged("**First**\n\n**Second.** Text.");
  unchanged("**Security**\n\n| a |\n| --- |");
  /* Placeholders. */
  canonical("Ask the <owner>.", "Ask the {owner}.");
  canonical("The <section id> heading.", "The {section id} heading.");
  /* A schematic URL (a placeholder in it) names no address: no autolink. */
  canonical("Open https://host/t/<slug> now.",
            "Open https://host/t/{slug} now.");
  unchanged("Line one<br>line two and <a id=\"x\"></a> anchor.");
  unchanged("<details><summary>More</summary>Hidden.</details>");
  unchanged("Mail <me@example.com> or <https://example.com>.");
  unchanged("`<owner>` in code");
  unchanged("A List<String> value.");
  unchanged("<!-- a comment -->");
  unchanged("a < b > c");
  /* Bare URLs. */
  canonical("See https://semver.org.", "See <https://semver.org>.");
  canonical("(see https://example.com/a_(b))",
            "(see <https://example.com/a_(b)>)");
  canonical("At https://example.com/a_b_c here.",
            "At <https://example.com/a_b_c> here.");
  unchanged("[site](https://example.com)");
  unchanged("<https://example.com>");
  unchanged("`https://example.com`");
  /* Blank lines and lists. */
  canonical("\n\nA.\n\n\n\nB.\n   \n\nC.\n\n", "A.\n\nB.\n\nC.");
  canonical("- a\n    - b\n        - c\n    - d", "- a\n  - b\n    - c\n  - d");
  unchanged("- a\n    continued\n    - b");
  unchanged("1. a\n    - b");
  unchanged("- a\n        - b");
  unchanged("- a\n  - b");
  /* What is never touched. */
  unchanged("```yaml\n- id: _x_\n\n\n  url: https://a.b\n```");
  unchanged("~~~\n<owner> __x__\n~~~");
  unchanged("```\n_x_\n\n\n<y>");
  unchanged("> ⬆️ **C-1** (Bea): see _this_ and <that>.");
  unchanged("> **❓ BQ-1 — Scope:** one?\n>\n> **Answer:**");
  unchanged("A {++ _new_ <x> ++}{@alice 2026-12-14T10:00+01:00} word.");
  unchanged("{== https://a.b ==}{>> why _this_? <<} and {-- __x__ --}.");
  unchanged("{~~ _a_ ~> _b_ ~~}{#CHI-ITEM-1}");
  unchanged("::: {.editorial}\nText.\n:::");
  unchanged("An [aside]{.aside} here.");
  unchanged("Taken (<~ iterations/sbpa21_notes.md) from it.");
  unchanged("Backed (-> DQ-115 (b), RC_176) by it.");
  unchanged("::: {.refs}\n- [FRE-1](#FRE-1)\n- [FRE-2](#A/FRE-2)\n:::");
  unchanged("::: {.records}\n|Id|Name|\n|-|-|\n|a_1_|<x>|\n:::");
  unchanged("::: {.rejected reason=\"unknownSection\"}\n_x_\n:::");
  unchanged("::: refs\n- [FRE-1](#FRE-1)\n:::");
  canonical("::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n_after_",
            "::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n*after*");
  canonical("::: {.aside}\n_x_\n:::", "::: {.aside}\n*x*\n:::");
  unchanged("");
}

static char *anchor_of(const char *id, void *ctx) {
  (void)ctx;
  if (strcmp(id, "A") == 0)
    return som_strdup("A");
  if (strcmp(id, "B") == 0)
    return som_strdup("X/B");
  return NULL;
}

static void link_references(void) {
  char *got = spec_link_value_references(
      "See [A], [B] and [C]; `[A]` and [A](#A) stay.\n```\n[A]\n```", anchor_of,
      NULL);
  check_str("linkReferences", got,
            "See [A](#A), [B](#X/B) and [C]; `[A]` and [A](#A) stay.\n```\n"
            "[A]\n```");
  free(got);
}

static char *read_file(const char *path) {
  FILE *f = fopen(path, "rb");
  if (f == NULL) {
    fprintf(stderr, "fatal: cannot read %s\n", path);
    exit(2);
  }
  fseek(f, 0, SEEK_END);
  long n = ftell(f);
  rewind(f);
  char *buf = (char *)malloc((size_t)n + 1);
  size_t got = fread(buf, 1, (size_t)n, f);
  buf[got] = '\0';
  fclose(f);
  return buf;
}

static const char *form_of(const SpecMarkdownResult *r, const char *path,
                           const char *field) {
  for (size_t i = 0; i < r->staged.forms_len; i++) {
    if (strcmp(r->staged.forms[i].key, path) == 0)
      return som_map_get(&r->staged.forms[i].fields, field);
  }
  return NULL;
}

static void apply(const SpecModel *demo) {
  /* Reading a rendition: Markdown values staged canonically, a code field as
   * written. */
  SpecDocument doc;
  spec_document_init(&doc);
  spec_document_set_content(&doc, "DEMO/SUM", "_x_ at https://a.b");
  spec_document_set_form_field(&doc, "DEMO/DET", "contact", "__desk__");
  spec_document_set_form_field(&doc, "DEMO/DET", "pattern", "^a_b_$");
  char *md = spec_markdown_export_root(demo, &doc, &demo->roots[0], NULL);
  SpecMarkdownResult r;
  spec_markdown_parse(demo, md, &r);
  check_str("read.content", som_map_get(&r.staged.content, "DEMO/SUM"),
            "*x* at <https://a.b>");
  check_str("read.contact", form_of(&r, "DEMO/DET", "contact"), "**desk**");
  check_str("read.pattern", form_of(&r, "DEMO/DET", "pattern"), "^a_b_$");
  spec_markdown_result_free(&r);
  free(md);
  spec_document_free(&doc);

  /* A form preamble is Markdown too; spec_canonical_values agrees. */
  spec_document_init(&doc);
  spec_document_set_content(&doc, "DEMO/DET", "Captured _today_.");
  spec_document_set_form_field(&doc, "DEMO/DET", "owner", "Bob");
  SpecReflection refl = spec_reflection_make(demo);
  check("preamble.markdown", spec_value_is_markdown(&refl, "DEMO/DET", NULL));
  check("scalar.notMarkdown", !spec_value_is_markdown(&refl, "DEMO/CNT", NULL));
  md = spec_markdown_export_root(demo, &doc, &demo->roots[0], NULL);
  spec_markdown_parse(demo, md, &r);
  check_str("preamble.read", som_map_get(&r.staged.content, "DEMO/DET"),
            "Captured *today*.");
  spec_markdown_result_free(&r);
  free(md);
  SpecDocument canonical;
  spec_canonical_values(demo, &doc, &canonical);
  check_str("canonical.preamble", spec_document_content(&canonical, "DEMO/DET"),
            "Captured *today*.");
  check_str("canonical.copy", spec_document_content(&doc, "DEMO/DET"),
            "Captured _today_.");
  spec_document_free(&canonical);
  spec_document_free(&doc);

  /* A url field: no Markdown, stored bare, written as an autolink. */
  check("url.notMarkdown", !spec_value_is_markdown(&refl, "DEMO/DET", "site"));
  check("url.isUrl", spec_value_is_url(&refl, "DEMO/DET", "site"));
  check("url.contactNoUrl", !spec_value_is_url(&refl, "DEMO/DET", "contact"));
  spec_document_init(&doc);
  spec_document_set_form_field(&doc, "DEMO/DET", "owner", "Bob");
  spec_document_set_form_field(&doc, "DEMO/DET", "site",
                               "<https://a.org/x_y_>");
  spec_canonical_values(demo, &doc, &canonical);
  check_str("url.canonical",
            spec_document_form_field(&canonical, "DEMO/DET", "site"),
            "https://a.org/x_y_");
  spec_document_free(&canonical);
  md = spec_markdown_export_root(demo, &doc, &demo->roots[0], NULL);
  check("url.written", strstr(md, "| Site | <https://a.org/x_y_> |") != NULL);
  spec_markdown_parse(demo, md, &r);
  check_str("url.read", form_of(&r, "DEMO/DET", "site"), "https://a.org/x_y_");
  spec_markdown_result_free(&r);
  free(md);
  spec_document_free(&doc);

  /* A stored [ID] is written as a link to its heading and read back. */
  spec_document_init(&doc);
  spec_document_set_content(&doc, "DEMO/SUM", "See [DET] and [NOPE].");
  spec_document_set_form_field(&doc, "DEMO/DET", "owner", "Bob");
  md = spec_markdown_export_root(demo, &doc, &demo->roots[0], NULL);
  check("link.written", strstr(md, "See [DET](#DET) and [NOPE].") != NULL);
  spec_markdown_parse(demo, md, &r);
  check_str("link.read", som_map_get(&r.staged.content, "DEMO/SUM"),
            "See [DET] and [NOPE].");
  spec_markdown_result_free(&r);
  free(md);
  spec_document_free(&doc);

  /* The editor stores a Markdown value canonically. */
  spec_document_init(&doc);
  SpecEditor editor = spec_editor_make(&doc, spec_reflection_make(demo));
  SomValue v = som_value_str("_x_\n\n\ny");
  spec_editor_set_value(&editor, "DEMO/SUM", &v, NULL);
  som_value_free(&v);
  v = som_value_str("<owner> desk");
  spec_editor_set_form_value(&editor, "DEMO/DET", "contact", &v, NULL);
  som_value_free(&v);
  v = som_value_str("^a_b_$");
  spec_editor_set_form_value(&editor, "DEMO/DET", "pattern", &v, NULL);
  som_value_free(&v);
  check_str("editor.content", spec_document_content(&doc, "DEMO/SUM"),
            "*x*\n\ny");
  check_str("editor.contact",
            spec_document_form_field(&doc, "DEMO/DET", "contact"),
            "{owner} desk");
  check_str("editor.pattern",
            spec_document_form_field(&doc, "DEMO/DET", "pattern"), "^a_b_$");
  spec_document_free(&doc);

  /* The editor stores a url field bare, never as Markdown. */
  spec_document_init(&doc);
  editor = spec_editor_make(&doc, spec_reflection_make(demo));
  v = som_value_str("<https://a.org/x_y_>");
  spec_editor_set_form_value(&editor, "DEMO/DET", "site", &v, NULL);
  som_value_free(&v);
  check_str("editor.urlBare",
            spec_document_form_field(&doc, "DEMO/DET", "site"),
            "https://a.org/x_y_");
  v = som_value_str("https://a.org/_x_");
  spec_editor_set_form_value(&editor, "DEMO/DET", "site", &v, NULL);
  som_value_free(&v);
  check_str("editor.urlAsWritten",
            spec_document_form_field(&doc, "DEMO/DET", "site"),
            "https://a.org/_x_");
  spec_document_free(&doc);

  /* setMarked with the model: a reformatting is no change mark. */
  spec_document_init(&doc);
  spec_document_set_content(&doc, "DEMO/SUM", "Tokens _expire_.");
  SpecReviewAnnotations api = spec_review_annotations_make(&doc, NULL);
  api.model = demo;
  SpecReviewAnnotationError err;
  spec_review_annotation_error_init(&err);
  SpecMarkedChange m;
  spec_review_annotations_set_marked(&api, "DEMO/SUM", NULL, "Tokens *expire*.",
                                     "bob", AT, &m, &err);
  check_str("setMarked.same", m.text, "Tokens *expire*.");
  check_str("setMarked.stored", spec_document_content(&doc, "DEMO/SUM"),
            "Tokens *expire*.");
  spec_marked_change_free(&m);
  spec_review_annotations_set_marked(
      &api, "DEMO/SUM", NULL, "Tokens _expire_ soon.", "bob", AT, &m, &err);
  check_str("setMarked.edit", m.text,
            "Tokens {~~ *expire*. ~> *expire* soon. ~~}{@bob " AT "}");
  spec_marked_change_free(&m);
  spec_document_free(&doc);

  /* setMarked without the model marks the text as written. */
  spec_document_init(&doc);
  spec_document_set_content(&doc, "DEMO/SUM", "Tokens _expire_.");
  api = spec_review_annotations_make(&doc, NULL);
  spec_review_annotations_set_marked(&api, "DEMO/SUM", NULL, "Tokens *expire*.",
                                     "bob", AT, &m, &err);
  check("setMarked.noModel", m.text != NULL && strstr(m.text, "{~~") != NULL);
  spec_marked_change_free(&m);
  spec_document_free(&doc);

  /* markAgainst with the model: a reformatting is no change mark. */
  spec_document_init(&doc);
  spec_document_set_content(&doc, "DEMO/SUM", "Tokens *expire*.");
  api = spec_review_annotations_make(&doc, NULL);
  api.model = demo;
  spec_review_annotations_mark_against(&api, "DEMO/SUM", NULL,
                                       "Tokens _expire_.", "bob", AT, &m, &err);
  check_str("markAgainst", m.text, "Tokens *expire*.");
  spec_marked_change_free(&m);
  spec_document_free(&doc);
  spec_review_annotation_error_free(&err);
}

int main(void) {
  normalizer();
  link_references();
  char *json = read_file("../tom_som_conformance/corpus/model.meta.json");
  char *err = NULL;
  SpecModel *demo = spec_model_from_json_str(json, &err);
  free(json);
  if (demo == NULL) {
    fprintf(stderr, "fatal: model: %s\n", err ? err : "?");
    return 2;
  }
  apply(demo);
  spec_model_free(demo);
  if (g_failures == 0) {
    printf("spec_value_markdown_test: all %d checks passed.\n", g_checks);
    return 0;
  }
  fprintf(stderr, "spec_value_markdown_test: %d of %d checks FAILED\n",
          g_failures, g_checks);
  return 1;
}
