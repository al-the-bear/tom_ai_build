/* The canonical form of value Markdown (SOM §11.3, *Markdown inside a
 * value*) — a port of the Dart runtime's `spec_value_markdown_test.dart`
 * (every rule with its non-cases, and the fixed point) and of the parts of
 * `spec_value_markdown_apply_test.dart` this runtime has: reading a
 * rendition, the editor, and the review tools with a model.
 *
 * Reads the shared corpus model (`../tom_som_conformance/corpus/
 * model.meta.json`). Exit status 0 when every check passes. */
#include <cstdio>
#include <fstream>
#include <memory>
#include <optional>
#include <sstream>
#include <string>
#include <vector>

#include "tom_som_cpp_runtime.hpp"

namespace {

const std::string kAt = "2027-03-01T10:00+01:00";

std::size_t g_passed = 0;
std::vector<std::string> g_failed;

void checkEq(const std::string& name, const std::string& got,
             const std::string& want) {
  if (got == want) {
    g_passed++;
  } else {
    g_failed.push_back(name + ": got <" + got + ">, want <" + want + ">");
  }
}

void check(const std::string& name, bool cond) {
  if (cond)
    g_passed++;
  else
    g_failed.push_back(name);
}

/* `input` normalizes to `output`, and `output` is a fixed point. */
void canonical(const std::string& input, const std::string& output) {
  checkEq(input, som::specNormalizeValueMarkdown(input), output);
  checkEq(output, som::specNormalizeValueMarkdown(output), output);
}

/* `text` is already canonical: nothing changes. */
void unchanged(const std::string& text) { canonical(text, text); }

void normalizer() {
  // Tables.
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
  // Emphasis.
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
  // Same-document references.
  canonical("See [FRE-REQU-1](#FRE-REQU-1).", "See [FRE-REQU-1].");
  canonical("See [DAATT-ATTR-SLUG](#BJOEN-OBJE-TENANT/DAATT-ATTR-SLUG).",
            "See [DAATT-ATTR-SLUG].");
  unchanged("See [the slug](#DAATT-ATTR-SLUG).");
  unchanged("See [X](other.tomspecs.md#X).");
  unchanged("See [X](https://example.com/#X).");
  unchanged("See [X].");
  // Bold lines.
  canonical("**Security**\n\nTokens expire.", "**Security.** Tokens expire.");
  canonical("**Security**\nTokens expire.", "**Security.** Tokens expire.");
  canonical("**Why?**\n\nBecause.", "**Why?** Because.");
  canonical("__Security__\n\nTokens expire.", "**Security.** Tokens expire.");
  unchanged("**Security**");
  unchanged("**Security**\n\n- a list");
  unchanged("Text before.\n**Security**\nText after.");
  unchanged("**First**\n\n**Second.** Text.");
  unchanged("**Security**\n\n| a |\n| --- |");
  // Placeholders.
  canonical("Ask the <owner>.", "Ask the {owner}.");
  canonical("The <section id> heading.", "The {section id} heading.");
  // A schematic URL (a placeholder in it) names no address: no autolink.
  canonical("Open https://host/t/<slug> now.",
            "Open https://host/t/{slug} now.");
  unchanged("Line one<br>line two and <a id=\"x\"></a> anchor.");
  unchanged("<details><summary>More</summary>Hidden.</details>");
  unchanged("Mail <me@example.com> or <https://example.com>.");
  unchanged("`<owner>` in code");
  unchanged("A List<String> value.");
  unchanged("<!-- a comment -->");
  unchanged("a < b > c");
  // Bare URLs.
  canonical("See https://semver.org.", "See <https://semver.org>.");
  canonical("(see https://example.com/a_(b))",
            "(see <https://example.com/a_(b)>)");
  canonical("At https://example.com/a_b_c here.",
            "At <https://example.com/a_b_c> here.");
  unchanged("[site](https://example.com)");
  unchanged("<https://example.com>");
  unchanged("`https://example.com`");
  // Blank lines and lists.
  canonical("\n\nA.\n\n\n\nB.\n   \n\nC.\n\n", "A.\n\nB.\n\nC.");
  canonical("- a\n    - b\n        - c\n    - d", "- a\n  - b\n    - c\n  - d");
  unchanged("- a\n    continued\n    - b");
  unchanged("1. a\n    - b");
  unchanged("- a\n        - b");
  unchanged("- a\n  - b");
  // What is never touched.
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

void linkReferences() {
  checkEq("linkReferences",
          som::specLinkValueReferences(
              "See [A], [B] and [C]; `[A]` and [A](#A) stay.\n```\n[A]\n```",
              [](const std::string& id) -> std::optional<std::string> {
                if (id == "A")
                  return std::string("A");
                if (id == "B")
                  return std::string("X/B");
                return std::nullopt;
              }),
          "See [A](#A), [B](#X/B) and [C]; `[A]` and [A](#A) stay.\n```\n"
          "[A]\n```");
}

std::string formOf(const som::SpecMarkdownResult& r, const std::string& path,
                   const std::string& field) {
  const auto f = r.staged.forms.find(path);
  if (f == r.staged.forms.end())
    return "(none)";
  const auto v = f->second.find(field);
  return v == f->second.end() ? "(none)" : v->second;
}

void apply(const som::SpecModel& demo) {
  const som::SpecRoot& root = demo.roots.front();
  {
    // Reading a rendition: Markdown values staged canonically, a code field
    // as written.
    som::SpecDocument doc;
    doc.setContent("DEMO/SUM", "_x_ at https://a.b");
    doc.setFormField("DEMO/DET", "contact", "__desk__");
    doc.setFormField("DEMO/DET", "pattern", "^a_b_$");
    const som::SpecMarkdownResult r =
        som::markdownParse(demo, som::markdownExportRoot(demo, doc, root));
    checkEq("read.content", r.staged.content.at("DEMO/SUM"),
            "*x* at <https://a.b>");
    checkEq("read.contact", formOf(r, "DEMO/DET", "contact"), "**desk**");
    checkEq("read.pattern", formOf(r, "DEMO/DET", "pattern"), "^a_b_$");
  }
  {
    // A form preamble is Markdown too; specCanonicalValues agrees.
    som::SpecDocument doc;
    doc.setContent("DEMO/DET", "Captured _today_.");
    doc.setFormField("DEMO/DET", "owner", "Bob");
    const som::SpecReflection reflection(demo);
    check("preamble.markdown",
          som::specValueIsMarkdown(reflection, "DEMO/DET"));
    check("scalar.notMarkdown",
          !som::specValueIsMarkdown(reflection, "DEMO/CNT"));
    checkEq("preamble.read",
            som::markdownParse(demo, som::markdownExportRoot(demo, doc, root))
                .staged.content.at("DEMO/DET"),
            "Captured *today*.");
    const som::SpecDocument canonical = som::specCanonicalValues(demo, doc);
    checkEq("canonical.preamble", canonical.content("DEMO/DET"),
            "Captured *today*.");
    checkEq("canonical.copy", doc.content("DEMO/DET"), "Captured _today_.");
  }
  {
    // A url field: no Markdown, stored bare, written as an autolink.
    const som::SpecReflection reflection(demo);
    check("url.notMarkdown",
          !som::specValueIsMarkdown(reflection, "DEMO/DET", "site"));
    check("url.isUrl", som::specValueIsUrl(reflection, "DEMO/DET", "site"));
    check("url.contactNoUrl",
          !som::specValueIsUrl(reflection, "DEMO/DET", "contact"));
    som::SpecDocument doc;
    doc.setFormField("DEMO/DET", "owner", "Bob");
    doc.setFormField("DEMO/DET", "site", "<https://a.org/x_y_>");
    checkEq("url.canonical",
            som::specCanonicalValues(demo, doc).formField("DEMO/DET", "site"),
            "https://a.org/x_y_");
    const std::string md = som::markdownExportRoot(demo, doc, root);
    check("url.written",
          md.find("| Site | <https://a.org/x_y_> |") != std::string::npos);
    checkEq("url.read",
            formOf(som::markdownParse(demo, md), "DEMO/DET", "site"),
            "https://a.org/x_y_");
  }
  {
    // A stored [ID] is written as a link to its heading and read back.
    som::SpecDocument doc;
    doc.setContent("DEMO/SUM", "See [DET] and [NOPE].");
    doc.setFormField("DEMO/DET", "owner", "Bob");
    const std::string md = som::markdownExportRoot(demo, doc, root);
    check("link.written",
          md.find("See [DET](#DET) and [NOPE].") != std::string::npos);
    checkEq("link.read",
            som::markdownParse(demo, md).staged.content.at("DEMO/SUM"),
            "See [DET] and [NOPE].");
  }
  {
    // The editor stores a Markdown value canonically.
    som::SpecDocument doc;
    som::SpecEditor editor(doc, demo);
    editor.setValue("DEMO/SUM", som::SomValue::ofString("_x_\n\n\ny"));
    editor.setFormValue("DEMO/DET", "contact",
                        som::SomValue::ofString("<owner> desk"));
    editor.setFormValue("DEMO/DET", "pattern",
                        som::SomValue::ofString("^a_b_$"));
    checkEq("editor.content", doc.content("DEMO/SUM"), "*x*\n\ny");
    checkEq("editor.contact", doc.formField("DEMO/DET", "contact"),
            "{owner} desk");
    checkEq("editor.pattern", doc.formField("DEMO/DET", "pattern"), "^a_b_$");
  }
  {
    // The editor stores a url field bare, never as Markdown.
    som::SpecDocument doc;
    som::SpecEditor editor(doc, demo);
    editor.setFormValue("DEMO/DET", "site",
                        som::SomValue::ofString("<https://a.org/x_y_>"));
    checkEq("editor.urlBare", doc.formField("DEMO/DET", "site"),
            "https://a.org/x_y_");
    editor.setFormValue("DEMO/DET", "site",
                        som::SomValue::ofString("https://a.org/_x_"));
    checkEq("editor.urlAsWritten", doc.formField("DEMO/DET", "site"),
            "https://a.org/_x_");
  }
  {
    // setMarked with the model: a reformatting is no change mark.
    som::SpecDocument doc;
    doc.setContent("DEMO/SUM", "Tokens _expire_.");
    som::SpecReviewAnnotations api(doc, demo);
    som::SpecMarkedChange r =
        api.setMarked("DEMO/SUM", std::nullopt, "Tokens *expire*.", "bob", kAt);
    checkEq("setMarked.same", r.text, "Tokens *expire*.");
    checkEq("setMarked.stored", doc.content("DEMO/SUM"), "Tokens *expire*.");
    r = api.setMarked("DEMO/SUM", std::nullopt, "Tokens _expire_ soon.", "bob",
                      kAt);
    checkEq("setMarked.edit", r.text,
            "Tokens {~~ *expire*. ~> *expire* soon. ~~}{@bob " + kAt + "}");
  }
  {
    // setMarked without the model marks the text as written.
    som::SpecDocument doc;
    doc.setContent("DEMO/SUM", "Tokens _expire_.");
    const som::SpecMarkedChange r = som::SpecReviewAnnotations(doc).setMarked(
        "DEMO/SUM", std::nullopt, "Tokens *expire*.", "bob", kAt);
    check("setMarked.noModel", r.text.find("{~~") != std::string::npos);
  }
  {
    // markAgainst with the model: a reformatting is no change mark.
    som::SpecDocument doc;
    doc.setContent("DEMO/SUM", "Tokens *expire*.");
    const som::SpecMarkedChange r =
        som::SpecReviewAnnotations(doc, demo).markAgainst(
            "DEMO/SUM", std::nullopt, "Tokens _expire_.", "bob", kAt);
    checkEq("markAgainst", r.text, "Tokens *expire*.");
  }
}

} // namespace

int main() {
  normalizer();
  linkReferences();
  std::ifstream in("../tom_som_conformance/corpus/model.meta.json");
  std::stringstream ss;
  ss << in.rdbuf();
  std::string err;
  const std::unique_ptr<som::SpecModel> demo =
      som::SpecModel::fromJsonStr(ss.str(), &err);
  if (!demo) {
    std::fprintf(stderr, "fatal: model: %s\n", err.c_str());
    return 2;
  }
  apply(*demo);
  if (g_failed.empty()) {
    std::printf("spec_value_markdown_test: all %zu checks passed.\n", g_passed);
    return 0;
  }
  std::fprintf(stderr, "spec_value_markdown_test: %zu of %zu checks FAILED\n",
               g_failed.size(), g_passed + g_failed.size());
  for (const std::string& f : g_failed)
    std::fprintf(stderr, "  - %s\n", f.c_str());
  return 1;
}
