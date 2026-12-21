//! [`spec_normalize_value_markdown`] (SOM §11.3, *Markdown inside a value*):
//! every rule with its non-cases and the fixed point, and where the canonical
//! form applies — reading a rendition, writing a value through the editor and
//! the review tools. A port of the Dart runtime's
//! `spec_value_markdown_test.dart` and of the parts of
//! `spec_value_markdown_apply_test.dart` this runtime has (it has no release
//! change writer, version compare or round end). The rendition tier itself is
//! `value_markdown_cases.json` (`renditionCases`).

use std::path::PathBuf;

use tom_som_rust_runtime::spec_reflection::SpecReflection;
use tom_som_rust_runtime::spec_review_annotations::SpecReviewAnnotations;
use tom_som_rust_runtime::{
    spec_canonical_values, spec_link_value_references, spec_normalize_value_markdown,
    spec_value_is_markdown, Json, SomValue, SpecDocument, SpecDocumentMarkdown, SpecEditor,
    SpecModel,
};

/// `input` normalizes to `output`, and `output` is a fixed point.
fn canonical(input: &str, output: &str) {
    assert_eq!(spec_normalize_value_markdown(input), output, "{:?}", input);
    assert_eq!(
        spec_normalize_value_markdown(output),
        output,
        "idempotent: {:?}",
        output
    );
}

/// Every text is already canonical: nothing changes.
fn unchanged(texts: &[&str]) {
    for text in texts {
        assert_eq!(spec_normalize_value_markdown(text), *text, "{:?}", text);
    }
}

#[test]
fn tables() {
    // Compact style, alignment colons kept.
    canonical(
        "|Name|Type|Size|\n|:---|:-:|--:|\n|a|`x|y`|3|",
        "| Name | Type | Size |\n| :--- | :---: | ---: |\n| a | `x | y` | 3 |",
    );
    // Outer pipes optional, an empty cell is "| |".
    canonical("a | b\n--|--\n1 |", "| a | b |\n| --- | --- |\n| 1 |");
    canonical("| a | |\n|---|---|", "| a | |\n| --- | --- |");
    // A blank line before and after.
    canonical(
        "Text above.\n| a |\n|---|\n| 1 |\nText below.",
        "Text above.\n\n| a |\n| --- |\n| 1 |\n\nText below.",
    );
    // An escaped pipe stays in its cell.
    canonical("|a\\|b|c|\n|-|-|", "| a\\|b | c |\n| --- | --- |");
    // Non-cases: no delimiter row, other cell counts, code.
    unchanged(&[
        "a | b\nc | d",
        "| a | b |\n| --- |",
        "```text\n|a|b|\n|-|-|\n```",
    ]);
}

#[test]
fn emphasis() {
    canonical("_No longer used._", "*No longer used.*");
    canonical("A __strong__ word.", "A **strong** word.");
    canonical(
        "_Extrapolated — see iterations/sbpa05_notes.md._",
        "*Extrapolated — see iterations/sbpa05_notes.md.*",
    );
    // Non-cases: intraword underscores, runs of three, code; an emphasis
    // holding a star is left.
    unchanged(&[
        "snake_case and x_notes.md and __init__x",
        "___check here___ the target",
        "`_kept_` in code",
        "\\_not emphasis\\_",
        "_ spaced _",
        "_a*b_",
    ]);
    canonical("\\` _x_ \\`", "\\` *x* \\`");
}

#[test]
fn same_document_references() {
    canonical("See [FRE-REQU-1](#FRE-REQU-1).", "See [FRE-REQU-1].");
    canonical(
        "See [DAATT-ATTR-SLUG](#BJOEN-OBJE-TENANT/DAATT-ATTR-SLUG).",
        "See [DAATT-ATTR-SLUG].",
    );
    // Non-cases: other text, other documents, plain links.
    unchanged(&[
        "See [the slug](#DAATT-ATTR-SLUG).",
        "See [X](other.tomspecs.md#X).",
        "See [X](https://example.com/#X).",
        "See [X].",
    ]);
}

#[test]
fn bold_lines() {
    canonical(
        "**Security**\n\nTokens expire.",
        "**Security.** Tokens expire.",
    );
    canonical(
        "**Security**\nTokens expire.",
        "**Security.** Tokens expire.",
    );
    canonical("**Why?**\n\nBecause.", "**Why?** Because.");
    canonical(
        "__Security__\n\nTokens expire.",
        "**Security.** Tokens expire.",
    );
    // Non-cases: no paragraph after it, inside a paragraph, a list.
    unchanged(&[
        "**Security**",
        "**Security**\n\n- a list",
        "Text before.\n**Security**\nText after.",
        "**First**\n\n**Second.** Text.",
        "**Security**\n\n| a |\n| --- |",
    ]);
}

#[test]
fn placeholders() {
    canonical("Ask the <owner>.", "Ask the {owner}.");
    canonical("The <section id> heading.", "The {section id} heading.");
    canonical(
        "Open https://host/t/<slug> now.",
        // A schematic URL (a placeholder in it) names no address: no autolink.
        "Open https://host/t/{slug} now.",
    );
    // Non-cases: allowed HTML, autolinks, code, generics, spans.
    unchanged(&[
        "Line one<br>line two and <a id=\"x\"></a> anchor.",
        "<details><summary>More</summary>Hidden.</details>",
        "Mail <me@example.com> or <https://example.com>.",
        "`<owner>` in code",
        "A List<String> value.",
        "<!-- a comment -->",
        "a < b > c",
    ]);
}

#[test]
fn bare_urls() {
    canonical("See https://semver.org.", "See <https://semver.org>.");
    canonical(
        "(see https://example.com/a_(b))",
        "(see <https://example.com/a_(b)>)",
    );
    canonical(
        "At https://example.com/a_b_c here.",
        "At <https://example.com/a_b_c> here.",
    );
    // Non-cases: links, autolinks, code.
    unchanged(&[
        "[site](https://example.com)",
        "<https://example.com>",
        "`https://example.com`",
    ]);
}

#[test]
fn blank_lines_and_lists() {
    canonical("\n\nA.\n\n\n\nB.\n   \n\nC.\n\n", "A.\n\nB.\n\nC.");
    canonical(
        "- a\n    - b\n        - c\n    - d",
        "- a\n  - b\n    - c\n  - d",
    );
    // Non-cases: continuation lines, ordered items, skipped levels.
    unchanged(&[
        "- a\n    continued\n    - b",
        "1. a\n    - b",
        "- a\n        - b",
        "- a\n  - b",
    ]);
}

#[test]
fn what_is_never_touched() {
    // Fenced code, also an embedded yaml block; an unclosed fence protects
    // the rest.
    unchanged(&[
        "```yaml\n- id: _x_\n\n\n  url: https://a.b\n```",
        "~~~\n<owner> __x__\n~~~",
        "```\n_x_\n\n\n<y>",
    ]);
    // Blockquotes: comment and question blocks.
    unchanged(&[
        "> ⬆️ **C-1** (Bea): see _this_ and <that>.",
        "> **❓ BQ-1 — Scope:** one?\n>\n> **Answer:**",
    ]);
    // Inline review marks and their tokens.
    unchanged(&[
        "A {++ _new_ <x> ++}{@alice 2026-12-14T10:00+01:00} word.",
        "{== https://a.b ==}{>> why _this_? <<} and {-- __x__ --}.",
        "{~~ _a_ ~> _b_ ~~}{#CHI-ITEM-1}",
    ]);
    // The reading notation: fences, attributes, citations.
    unchanged(&[
        "::: {.editorial}\nText.\n:::",
        "An [aside]{.aside} here.",
        "Taken (<~ iterations/sbpa21_notes.md) from it.",
        "Backed (-> DQ-115 (b), RC_176) by it.",
    ]);
    // The divs the codec writes: refs, records, rejected.
    unchanged(&[
        "::: {.refs}\n- [FRE-1](#FRE-1)\n- [FRE-2](#A/FRE-2)\n:::",
        "::: {.records}\n|Id|Name|\n|-|-|\n|a_1_|<x>|\n:::",
        "::: {.rejected reason=\"unknownSection\"}\n_x_\n:::",
        "::: refs\n- [FRE-1](#FRE-1)\n:::",
    ]);
    canonical(
        "::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n_after_",
        "::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n*after*",
    );
    // Prose inside a div is still normalized.
    canonical("::: {.aside}\n_x_\n:::", "::: {.aside}\n*x*\n:::");
    // An empty value stays empty.
    unchanged(&[""]);
}

#[test]
fn link_value_references() {
    let anchor_of = |id: &str| match id {
        "DET" => Some("DET".to_string()),
        "SLUG" => Some("OBJ/SLUG".to_string()),
        _ => None,
    };
    for (input, output) in [
        (
            "See [DET] and [SLUG] and [NOPE].",
            "See [DET](#DET) and [SLUG](#OBJ/SLUG) and [NOPE].",
        ),
        (
            "`[DET]` and ![DET] and [DET](#x) and [DET]: def",
            "`[DET]` and ![DET] and [DET](#x) and [DET]: def",
        ),
        ("```\n[DET]\n```", "```\n[DET]\n```"),
    ] {
        let got = spec_link_value_references(input, anchor_of);
        assert_eq!(got, output);
        assert_eq!(
            spec_normalize_value_markdown(&got),
            spec_normalize_value_markdown(input),
            "reads back"
        );
    }
}

// --- where it applies ---------------------------------------------------------

const AT: &str = "2027-03-01T10:00+01:00";

fn demo() -> SpecModel {
    let corpus = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("tom_som_conformance")
        .join("corpus");
    let text =
        std::fs::read_to_string(corpus.join("model.meta.json")).expect("read model.meta.json");
    SpecModel::from_json(&Json::parse(&text).expect("parse model.meta.json"))
}

#[test]
fn reading_a_rendition_stages_markdown_values_canonically() {
    let model = demo();
    let mut doc = SpecDocument::new();
    doc.set_content("DEMO/SUM", "_x_ at https://a.b");
    doc.set_form_field("DEMO/DET", "contact", "__desk__");
    doc.set_form_field("DEMO/DET", "pattern", "^a_b_$");
    let codec = SpecDocumentMarkdown::new(&model, &doc);
    let r = codec.parse(&codec.export_root(&model.roots[0]).expect("export"));
    assert_eq!(r.content["DEMO/SUM"], "*x* at <https://a.b>");
    assert_eq!(r.forms["DEMO/DET"]["contact"], "**desk**");
    assert_eq!(r.forms["DEMO/DET"]["pattern"], "^a_b_$");
}

#[test]
fn a_form_preamble_is_markdown_too_and_canonical_values_agree() {
    let model = demo();
    let mut doc = SpecDocument::new();
    doc.set_content("DEMO/DET", "Captured _today_.");
    doc.set_form_field("DEMO/DET", "owner", "Bob");
    let reflection = SpecReflection::new(&model);
    assert!(spec_value_is_markdown(&reflection, "DEMO/DET", None));
    assert!(!spec_value_is_markdown(&reflection, "DEMO/CNT", None));
    let codec = SpecDocumentMarkdown::new(&model, &doc);
    let r = codec.parse(&codec.export_root(&model.roots[0]).expect("export"));
    assert_eq!(r.content["DEMO/DET"], "Captured *today*.");
    let canonical = spec_canonical_values(&model, &doc);
    assert_eq!(
        canonical.content("DEMO/DET").map(String::as_str),
        Some("Captured *today*.")
    );
    assert_eq!(
        canonical
            .form_field("DEMO/DET", "owner")
            .map(String::as_str),
        Some("Bob")
    );
    assert_eq!(
        doc.content("DEMO/DET").map(String::as_str),
        Some("Captured _today_."),
        "a copy"
    );
}

#[test]
fn a_stored_reference_is_written_as_a_link_and_read_back() {
    let model = demo();
    let mut doc = SpecDocument::new();
    doc.set_content("DEMO/SUM", "See [DET] and [NOPE].");
    doc.set_form_field("DEMO/DET", "owner", "Bob");
    let codec = SpecDocumentMarkdown::new(&model, &doc);
    let md = codec.export_root(&model.roots[0]).expect("export");
    assert!(md.contains("See [DET](#DET) and [NOPE]."), "{}", md);
    assert_eq!(
        codec.parse(&md).content["DEMO/SUM"],
        "See [DET] and [NOPE]."
    );
}

#[test]
fn the_editor_stores_a_markdown_value_canonically() {
    let model = demo();
    let mut doc = SpecDocument::new();
    {
        let mut editor = SpecEditor::for_model(&mut doc, &model);
        let str = |s: &str| Some(SomValue::Str(s.to_string()));
        editor
            .set_value("DEMO/SUM", str("_x_\n\n\ny"))
            .expect("set_value");
        editor
            .set_form_value("DEMO/DET", "contact", str("<owner> desk"))
            .expect("contact");
        editor
            .set_form_value("DEMO/DET", "pattern", str("^a_b_$"))
            .expect("pattern");
    }
    assert_eq!(
        doc.content("DEMO/SUM").map(String::as_str),
        Some("*x*\n\ny")
    );
    assert_eq!(
        doc.form_field("DEMO/DET", "contact").map(String::as_str),
        Some("{owner} desk")
    );
    assert_eq!(
        doc.form_field("DEMO/DET", "pattern").map(String::as_str),
        Some("^a_b_$")
    );
}

#[test]
fn set_marked_with_the_model_a_reformatting_is_no_change_mark() {
    let model = demo();
    let mut doc = SpecDocument::new();
    doc.set_content("DEMO/SUM", "Tokens _expire_.");
    let mut api = SpecReviewAnnotations::new(&mut doc).with_model(&model);
    let r = api
        .set_marked("DEMO/SUM", None, "Tokens *expire*.", Some("bob"), Some(AT))
        .expect("set_marked");
    assert_eq!(r.text, "Tokens *expire*.");
    assert_eq!(
        api.doc().content("DEMO/SUM").map(String::as_str),
        Some("Tokens *expire*.")
    );
    let edit = api
        .set_marked(
            "DEMO/SUM",
            None,
            "Tokens _expire_ soon.",
            Some("bob"),
            Some(AT),
        )
        .expect("set_marked");
    // The edit is marked against the value's canonical form: the change holds
    // the added word and never the emphasis written with `_`.
    assert_eq!(
        edit.text,
        format!(
            "Tokens {{~~ *expire*. ~> *expire* soon. ~~}}{{@bob {}}}",
            AT
        )
    );
}

#[test]
fn set_marked_without_the_model_marks_the_text_as_written() {
    let mut doc = SpecDocument::new();
    doc.set_content("DEMO/SUM", "Tokens _expire_.");
    let r = SpecReviewAnnotations::new(&mut doc)
        .set_marked("DEMO/SUM", None, "Tokens *expire*.", Some("bob"), Some(AT))
        .expect("set_marked");
    assert!(r.text.contains("{~~"), "{}", r.text);
}

#[test]
fn mark_against_with_the_model_a_reformatting_is_no_change_mark() {
    let model = demo();
    let mut doc = SpecDocument::new();
    doc.set_content("DEMO/SUM", "Tokens *expire*.");
    let r = SpecReviewAnnotations::new(&mut doc)
        .with_model(&model)
        .mark_against("DEMO/SUM", None, "Tokens _expire_.", Some("bob"), Some(AT))
        .expect("mark_against");
    assert_eq!(r.text, "Tokens *expire*.");
}
