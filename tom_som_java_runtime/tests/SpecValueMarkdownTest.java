import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

import tom_som_runtime.Json;
import tom_som_runtime.SpecDocument;
import tom_som_runtime.SpecDocumentMarkdown;
import tom_som_runtime.SpecEditor;
import tom_som_runtime.SpecMarkdownResult;
import tom_som_runtime.SpecMarkedChange;
import tom_som_runtime.SpecModel;
import tom_som_runtime.SpecReflection;
import tom_som_runtime.SpecReviewAnnotations;
import tom_som_runtime.SpecValueMarkdown;

/**
 * The canonical form of value Markdown (SOM §11.3, <i>Markdown inside a value</i>) — a port of the
 * Dart runtime's {@code spec_value_markdown_test.dart} (every rule with its non-cases, and the
 * fixed point) and of the parts of {@code spec_value_markdown_apply_test.dart} this runtime has:
 * reading a rendition, the editor, and the review tools with a model. A plain {@code main()} that
 * exits 0 on success and 1 on failure.
 */
public final class SpecValueMarkdownTest {
  private static final Path CORPUS = Path.of("../tom_som_conformance/corpus");
  private static final String AT = "2027-03-01T10:00+01:00";

  private static int passed = 0;
  private static final List<String> failed = new ArrayList<>();

  private static void eq(String name, Object got, Object want) {
    if (Objects.equals(got, want)) {
      passed++;
    } else {
      failed.add(name + ": got " + Json.write(got) + ", want " + Json.write(want));
    }
  }

  private static String n(String s) {
    return SpecValueMarkdown.specNormalizeValueMarkdown(s);
  }

  /** {@code input} normalizes to {@code output}, and {@code output} is a fixed point. */
  private static void canonical(String input, String output) {
    eq("canonical " + Json.write(input), n(input), output);
    eq("idempotent " + Json.write(output), n(output), output);
  }

  /** {@code text} is already canonical: nothing changes. */
  private static void unchanged(String text) {
    eq("unchanged " + Json.write(text), n(text), text);
  }

  private static void normalizer() {
    // Tables.
    canonical(
        "|Name|Type|Size|\n|:---|:-:|--:|\n|a|`x|y`|3|",
        "| Name | Type | Size |\n| :--- | :---: | ---: |\n| a | `x | y` | 3 |");
    canonical("a | b\n--|--\n1 |", "| a | b |\n| --- | --- |\n| 1 |");
    canonical("| a | |\n|---|---|", "| a | |\n| --- | --- |");
    canonical(
        "Text above.\n| a |\n|---|\n| 1 |\nText below.",
        "Text above.\n\n| a |\n| --- |\n| 1 |\n\nText below.");
    canonical("|a\\|b|c|\n|-|-|", "| a\\|b | c |\n| --- | --- |");
    unchanged("a | b\nc | d");
    unchanged("| a | b |\n| --- |");
    unchanged("```text\n|a|b|\n|-|-|\n```");
    // Emphasis.
    canonical("_No longer used._", "*No longer used.*");
    canonical("A __strong__ word.", "A **strong** word.");
    canonical(
        "_Extrapolated — see iterations/sbpa05_notes.md._",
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
    canonical("See [DAATT-ATTR-SLUG](#BJOEN-OBJE-TENANT/DAATT-ATTR-SLUG).", "See [DAATT-ATTR-SLUG].");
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
    canonical("Open https://host/t/<slug> now.", "Open https://host/t/{slug} now.");
    unchanged("Line one<br>line two and <a id=\"x\"></a> anchor.");
    unchanged("<details><summary>More</summary>Hidden.</details>");
    unchanged("Mail <me@example.com> or <https://example.com>.");
    unchanged("`<owner>` in code");
    unchanged("A List<String> value.");
    unchanged("<!-- a comment -->");
    unchanged("a < b > c");
    // Bare URLs.
    canonical("See https://semver.org.", "See <https://semver.org>.");
    canonical("(see https://example.com/a_(b))", "(see <https://example.com/a_(b)>)");
    canonical("At https://example.com/a_b_c here.", "At <https://example.com/a_b_c> here.");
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
    canonical(
        "::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n_after_",
        "::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n*after*");
    canonical("::: {.aside}\n_x_\n:::", "::: {.aside}\n*x*\n:::");
    unchanged("");
  }

  private static void linkReferences() {
    eq(
        "linkReferences",
        SpecValueMarkdown.specLinkValueReferences(
            "See [A], [B] and [C]; `[A]` and [A](#A) stay.\n```\n[A]\n```",
            id -> id.equals("A") ? "A" : id.equals("B") ? "X/B" : null),
        "See [A](#A), [B](#X/B) and [C]; `[A]` and [A](#A) stay.\n```\n[A]\n```");
  }

  private static void apply(SpecModel demo) {
    // Reading a rendition: Markdown values staged canonically, a code field as written.
    SpecDocument doc = new SpecDocument();
    doc.setContent("DEMO/SUM", "_x_ at https://a.b");
    doc.setFormField("DEMO/DET", "contact", "__desk__");
    doc.setFormField("DEMO/DET", "pattern", "^a_b_$");
    SpecDocumentMarkdown codec = new SpecDocumentMarkdown(demo, doc);
    SpecMarkdownResult r = codec.parse(codec.exportRoot(demo.roots.get(0)));
    eq("read.content", r.content.get("DEMO/SUM"), "*x* at <https://a.b>");
    eq("read.contact", r.forms.get("DEMO/DET").get("contact"), "**desk**");
    eq("read.pattern", r.forms.get("DEMO/DET").get("pattern"), "^a_b_$");

    // A stored [ID] is written as a link to its heading and read back.
    doc = new SpecDocument();
    doc.setContent("DEMO/SUM", "See [DET] and [NOPE].");
    doc.setFormField("DEMO/DET", "owner", "Bob");
    codec = new SpecDocumentMarkdown(demo, doc);
    String md = codec.exportRoot(demo.roots.get(0));
    eq("link.written", md.contains("See [DET](#DET) and [NOPE]."), true);
    eq("link.read", codec.parse(md).content.get("DEMO/SUM"), "See [DET] and [NOPE].");

    // A section's own body and a form's preamble are Markdown too; a copy of the document holds
    // what reading its rendition stages.
    doc = new SpecDocument();
    doc.setContent("DEMO/DET", "Captured _today_.");
    doc.setFormField("DEMO/DET", "owner", "Bob");
    SpecReflection reflection = new SpecReflection(demo);
    eq("preamble.markdown", SpecValueMarkdown.specValueIsMarkdown(reflection, "DEMO/DET", null), true);
    eq("scalar.notMarkdown", SpecValueMarkdown.specValueIsMarkdown(reflection, "DEMO/CNT", null), false);
    codec = new SpecDocumentMarkdown(demo, doc);
    eq(
        "preamble.read",
        codec.parse(codec.exportRoot(demo.roots.get(0))).content.get("DEMO/DET"),
        "Captured *today*.");
    SpecDocument canonical = SpecValueMarkdown.specCanonicalValues(demo, doc);
    eq("canonicalValues.preamble", canonical.content("DEMO/DET"), "Captured *today*.");
    eq("canonicalValues.copy", doc.content("DEMO/DET"), "Captured _today_.");

    // The editor stores a Markdown value canonically.
    doc = new SpecDocument();
    SpecEditor editor = new SpecEditor(doc, new SpecReflection(demo));
    editor.setValue("DEMO/SUM", "_x_\n\n\ny");
    editor.setFormValue("DEMO/DET", "contact", "<owner> desk");
    editor.setFormValue("DEMO/DET", "pattern", "^a_b_$");
    eq("editor.content", doc.content("DEMO/SUM"), "*x*\n\ny");
    eq("editor.contact", doc.formField("DEMO/DET", "contact"), "{owner} desk");
    eq("editor.pattern", doc.formField("DEMO/DET", "pattern"), "^a_b_$");

    // setMarked with the model: a reformatting is no change mark.
    doc = new SpecDocument();
    doc.setContent("DEMO/SUM", "Tokens _expire_.");
    SpecReviewAnnotations api = new SpecReviewAnnotations(doc, null, null, demo);
    SpecMarkedChange m = api.setMarked("DEMO/SUM", null, "Tokens *expire*.", "bob", AT);
    eq("setMarked.same", m.text, "Tokens *expire*.");
    eq("setMarked.stored", doc.content("DEMO/SUM"), "Tokens *expire*.");
    SpecMarkedChange edit = api.setMarked("DEMO/SUM", null, "Tokens _expire_ soon.", "bob", AT);
    eq("setMarked.edit", edit.text, "Tokens {~~ *expire*. ~> *expire* soon. ~~}{@bob " + AT + "}");

    // setMarked without the model marks the text as written.
    doc = new SpecDocument();
    doc.setContent("DEMO/SUM", "Tokens _expire_.");
    m = new SpecReviewAnnotations(doc).setMarked("DEMO/SUM", null, "Tokens *expire*.", "bob", AT);
    eq("setMarked.noModel", m.text.contains("{~~"), true);

    // markAgainst with the model: a reformatting is no change mark.
    doc = new SpecDocument();
    doc.setContent("DEMO/SUM", "Tokens *expire*.");
    m = new SpecReviewAnnotations(doc, null, null, demo)
        .markAgainst("DEMO/SUM", null, "Tokens _expire_.", "bob", AT);
    eq("markAgainst", m.text, "Tokens *expire*.");
  }

  public static void main(String[] args) throws IOException {
    SpecModel demo =
        SpecModel.fromJson(
            Json.parseObject(
                Files.readString(CORPUS.resolve("model.meta.json"), StandardCharsets.UTF_8)));
    normalizer();
    linkReferences();
    apply(demo);
    if (failed.isEmpty()) {
      System.out.println("SpecValueMarkdownTest: all " + passed + " checks passed.");
      System.exit(0);
    }
    System.err.println(
        "SpecValueMarkdownTest: " + failed.size() + " FAILED (of " + (passed + failed.size()) + "):");
    for (String f : failed) {
      System.err.println("  - " + f);
    }
    System.exit(1);
  }
}
