package tests

// SpecNormalizeValueMarkdown (SOM §11.3, *Markdown inside a value*): every
// rule with its non-cases, and the fixed point — a port of the Dart runtime's
// spec_value_markdown_test.dart.

import (
	"strconv"
	"testing"

	som "github.com/al-the-bear/tom_ai_build/tom_som_go_runtime"
)

// vmdCanonical checks that input normalizes to output and output is a fixed
// point.
func vmdCanonical(t *testing.T, input, output string) {
	t.Helper()
	if got := som.SpecNormalizeValueMarkdown(input); got != output {
		t.Errorf("%s: got %s want %s", strconv.Quote(input), strconv.Quote(got), strconv.Quote(output))
	}
	if got := som.SpecNormalizeValueMarkdown(output); got != output {
		t.Errorf("%s is no fixed point: got %s", strconv.Quote(output), strconv.Quote(got))
	}
}

// vmdUnchanged checks that text is already canonical.
func vmdUnchanged(t *testing.T, texts ...string) {
	t.Helper()
	for _, text := range texts {
		if got := som.SpecNormalizeValueMarkdown(text); got != text {
			t.Errorf("%s changed: got %s", strconv.Quote(text), strconv.Quote(got))
		}
	}
}

func TestValueMarkdownTables(t *testing.T) {
	// Compact style, alignment colons kept.
	vmdCanonical(t, "|Name|Type|Size|\n|:---|:-:|--:|\n|a|`x|y`|3|",
		"| Name | Type | Size |\n| :--- | :---: | ---: |\n| a | `x | y` | 3 |")
	// Outer pipes optional, an empty cell is "| |".
	vmdCanonical(t, "a | b\n--|--\n1 |", "| a | b |\n| --- | --- |\n| 1 |")
	vmdCanonical(t, "| a | |\n|---|---|", "| a | |\n| --- | --- |")
	// A blank line before and after.
	vmdCanonical(t, "Text above.\n| a |\n|---|\n| 1 |\nText below.",
		"Text above.\n\n| a |\n| --- |\n| 1 |\n\nText below.")
	// An escaped pipe stays in its cell.
	vmdCanonical(t, "|a\\|b|c|\n|-|-|", "| a\\|b | c |\n| --- | --- |")
	// Non-cases: no delimiter row, other cell counts, code.
	vmdUnchanged(t, "a | b\nc | d", "| a | b |\n| --- |", "```text\n|a|b|\n|-|-|\n```")
}

func TestValueMarkdownEmphasis(t *testing.T) {
	vmdCanonical(t, "_No longer used._", "*No longer used.*")
	vmdCanonical(t, "A __strong__ word.", "A **strong** word.")
	vmdCanonical(t, "_Extrapolated — see iterations/sbpa05_notes.md._",
		"*Extrapolated — see iterations/sbpa05_notes.md.*")
	// Non-cases: intraword underscores, runs of three, code.
	vmdUnchanged(t,
		"snake_case and x_notes.md and __init__x",
		"___check here___ the target",
		"`_kept_` in code",
		`\_not emphasis\_`,
		"_ spaced _",
		// An emphasis holding a star is left.
		"_a*b_",
	)
	vmdCanonical(t, "\\` _x_ \\`", "\\` *x* \\`")
}

func TestValueMarkdownSameDocumentReferences(t *testing.T) {
	vmdCanonical(t, "See [FRE-REQU-1](#FRE-REQU-1).", "See [FRE-REQU-1].")
	vmdCanonical(t, "See [DAATT-ATTR-SLUG](#BJOEN-OBJE-TENANT/DAATT-ATTR-SLUG).",
		"See [DAATT-ATTR-SLUG].")
	// Non-cases: other text, other documents, plain links.
	vmdUnchanged(t,
		"See [the slug](#DAATT-ATTR-SLUG).",
		"See [X](other.tomspecs.md#X).",
		"See [X](https://example.com/#X).",
		"See [X].",
	)
}

func TestValueMarkdownBoldLines(t *testing.T) {
	vmdCanonical(t, "**Security**\n\nTokens expire.", "**Security.** Tokens expire.")
	vmdCanonical(t, "**Security**\nTokens expire.", "**Security.** Tokens expire.")
	vmdCanonical(t, "**Why?**\n\nBecause.", "**Why?** Because.")
	vmdCanonical(t, "__Security__\n\nTokens expire.", "**Security.** Tokens expire.")
	// Non-cases: no paragraph after it, inside a paragraph, a list.
	vmdUnchanged(t,
		"**Security**",
		"**Security**\n\n- a list",
		"Text before.\n**Security**\nText after.",
		"**First**\n\n**Second.** Text.",
		"**Security**\n\n| a |\n| --- |",
	)
}

func TestValueMarkdownPlaceholders(t *testing.T) {
	vmdCanonical(t, "Ask the <owner>.", "Ask the {owner}.")
	vmdCanonical(t, "The <section id> heading.", "The {section id} heading.")
	// A schematic URL (a placeholder in it) names no address: no autolink.
	vmdCanonical(t, "Open https://host/t/<slug> now.", "Open https://host/t/{slug} now.")
	// Non-cases: allowed HTML, autolinks, code, generics, spans.
	vmdUnchanged(t,
		`Line one<br>line two and <a id="x"></a> anchor.`,
		"<details><summary>More</summary>Hidden.</details>",
		"Mail <me@example.com> or <https://example.com>.",
		"`<owner>` in code",
		"A List<String> value.",
		"<!-- a comment -->",
		"a < b > c",
	)
}

func TestValueMarkdownBareURLs(t *testing.T) {
	vmdCanonical(t, "See https://semver.org.", "See <https://semver.org>.")
	vmdCanonical(t, "(see https://example.com/a_(b))", "(see <https://example.com/a_(b)>)")
	vmdCanonical(t, "At https://example.com/a_b_c here.", "At <https://example.com/a_b_c> here.")
	// Non-cases: links, autolinks, code.
	vmdUnchanged(t, "[site](https://example.com)", "<https://example.com>", "`https://example.com`")
}

func TestValueMarkdownBlankLinesAndLists(t *testing.T) {
	vmdCanonical(t, "\n\nA.\n\n\n\nB.\n   \n\nC.\n\n", "A.\n\nB.\n\nC.")
	vmdCanonical(t, "- a\n    - b\n        - c\n    - d", "- a\n  - b\n    - c\n  - d")
	// Non-cases: continuation lines, ordered items, skipped levels.
	vmdUnchanged(t, "- a\n    continued\n    - b", "1. a\n    - b", "- a\n        - b", "- a\n  - b")
}

func TestValueMarkdownWhatIsNeverTouched(t *testing.T) {
	// Fenced code, also an embedded yaml block; an unclosed fence protects
	// the rest.
	vmdUnchanged(t,
		"```yaml\n- id: _x_\n\n\n  url: https://a.b\n```",
		"~~~\n<owner> __x__\n~~~",
		"```\n_x_\n\n\n<y>",
	)
	// Blockquotes: comment and question blocks.
	vmdUnchanged(t,
		"> ⬆️ **C-1** (Bea): see _this_ and <that>.",
		"> **❓ BQ-1 — Scope:** one?\n>\n> **Answer:**",
	)
	// Inline review marks and their tokens.
	vmdUnchanged(t,
		"A {++ _new_ <x> ++}{@alice 2026-12-14T10:00+01:00} word.",
		"{== https://a.b ==}{>> why _this_? <<} and {-- __x__ --}.",
		"{~~ _a_ ~> _b_ ~~}{#CHI-ITEM-1}",
	)
	// The reading notation: fences, attributes, citations.
	vmdUnchanged(t,
		"::: {.editorial}\nText.\n:::",
		"An [aside]{.aside} here.",
		"Taken (<~ iterations/sbpa21_notes.md) from it.",
		"Backed (-> DQ-115 (b), RC_176) by it.",
	)
	// The divs the codec writes: refs, records, rejected.
	vmdUnchanged(t,
		"::: {.refs}\n- [FRE-1](#FRE-1)\n- [FRE-2](#A/FRE-2)\n:::",
		"::: {.records}\n|Id|Name|\n|-|-|\n|a_1_|<x>|\n:::",
		"::: {.rejected reason=\"unknownSection\"}\n_x_\n:::",
		"::: refs\n- [FRE-1](#FRE-1)\n:::",
	)
	vmdCanonical(t, "::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n_after_",
		"::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n*after*")
	// Prose inside a div is still normalized.
	vmdCanonical(t, "::: {.aside}\n_x_\n:::", "::: {.aside}\n*x*\n:::")
	// An empty value stays empty.
	vmdUnchanged(t, "")
}

func TestLinkValueReferences(t *testing.T) {
	anchors := map[string]string{"DET": "DET", "SLUG": "OBJ/SLUG"}
	anchorOf := func(id string) (string, bool) {
		a, ok := anchors[id]
		return a, ok
	}
	cases := [][2]string{
		{"See [DET] and [SLUG] and [NOPE].", "See [DET](#DET) and [SLUG](#OBJ/SLUG) and [NOPE]."},
		{"`[DET]` and ![DET] and [DET](#x) and [DET]: def", "`[DET]` and ![DET] and [DET](#x) and [DET]: def"},
		{"```\n[DET]\n```", "```\n[DET]\n```"},
	}
	for _, c := range cases {
		got := som.SpecLinkValueReferences(c[0], anchorOf)
		if got != c[1] {
			t.Errorf("%s: got %s want %s", strconv.Quote(c[0]), strconv.Quote(got), strconv.Quote(c[1]))
		}
		if back := som.SpecNormalizeValueMarkdown(got); back != som.SpecNormalizeValueMarkdown(c[0]) {
			t.Errorf("%s does not read back: %s", strconv.Quote(got), strconv.Quote(back))
		}
	}
}
