"""``spec_normalize_value_markdown`` (SOM §11.3, *Markdown inside a value*):
every rule with its non-cases, and the fixed point — a port of the Dart
reference ``spec_value_markdown_test.dart`` (through its TypeScript twin).

Run with ``python3 tests/spec_value_markdown_test.py``. Exit code 0 == green.
"""

from __future__ import annotations

import json
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(_HERE))

from tom_som_runtime import spec_normalize_value_markdown as n  # noqa: E402

_passed = 0
_failed: list[str] = []


def _eq(name: str, got: object, want: object) -> None:
    global _passed
    if got == want:
        _passed += 1
    else:
        _failed.append(f"{name}: expected {want!r}, got {got!r}")


def canonical(text: str, output: str) -> None:
    """*text* normalizes to *output*, and *output* is a fixed point."""
    _eq(json.dumps(text, ensure_ascii=False), n(text), output)
    _eq(f"{json.dumps(output, ensure_ascii=False)} again", n(output), output)


def unchanged(text: str) -> None:
    """*text* is already canonical: nothing changes."""
    _eq(json.dumps(text, ensure_ascii=False), n(text), text)


def test_rules() -> None:
    # Tables.
    canonical(
        "|Name|Type|Size|\n|:---|:-:|--:|\n|a|`x|y`|3|",
        "| Name | Type | Size |\n| :--- | :---: | ---: |\n| a | `x | y` | 3 |",
    )
    canonical("a | b\n--|--\n1 |", "| a | b |\n| --- | --- |\n| 1 |")
    canonical("| a | |\n|---|---|", "| a | |\n| --- | --- |")
    canonical(
        "Text above.\n| a |\n|---|\n| 1 |\nText below.",
        "Text above.\n\n| a |\n| --- |\n| 1 |\n\nText below.",
    )
    canonical("|a\\|b|c|\n|-|-|", "| a\\|b | c |\n| --- | --- |")
    unchanged("a | b\nc | d")
    unchanged("| a | b |\n| --- |")
    unchanged("```text\n|a|b|\n|-|-|\n```")

    # Emphasis.
    canonical("_No longer used._", "*No longer used.*")
    canonical("A __strong__ word.", "A **strong** word.")
    canonical(
        "_Extrapolated — see iterations/sbpa05_notes.md._",
        "*Extrapolated — see iterations/sbpa05_notes.md.*",
    )
    canonical("\\` _x_ \\`", "\\` *x* \\`")
    unchanged("snake_case and x_notes.md and __init__x")
    unchanged("___check here___ the target")
    unchanged("`_kept_` in code")
    unchanged("\\_not emphasis\\_")
    unchanged("_ spaced _")
    unchanged("_a*b_")

    # Same-document references.
    canonical("See [FRE-REQU-1](#FRE-REQU-1).", "See [FRE-REQU-1].")
    canonical(
        "See [DAATT-ATTR-SLUG](#BJOEN-OBJE-TENANT/DAATT-ATTR-SLUG).",
        "See [DAATT-ATTR-SLUG].",
    )
    unchanged("See [the slug](#DAATT-ATTR-SLUG).")
    unchanged("See [X](other.tomspecs.md#X).")
    unchanged("See [X](https://example.com/#X).")
    unchanged("See [X].")

    # Bold lines.
    canonical("**Security**\n\nTokens expire.", "**Security.** Tokens expire.")
    canonical("**Security**\nTokens expire.", "**Security.** Tokens expire.")
    canonical("**Why?**\n\nBecause.", "**Why?** Because.")
    canonical("__Security__\n\nTokens expire.", "**Security.** Tokens expire.")
    unchanged("**Security**")
    unchanged("**Security**\n\n- a list")
    unchanged("Text before.\n**Security**\nText after.")
    unchanged("**First**\n\n**Second.** Text.")
    unchanged("**Security**\n\n| a |\n| --- |")

    # Placeholders.
    canonical("Ask the <owner>.", "Ask the {owner}.")
    canonical("The <section id> heading.", "The {section id} heading.")
    # A schematic URL (a placeholder in it) names no address: no autolink.
    canonical("Open https://host/t/<slug> now.", "Open https://host/t/{slug} now.")
    unchanged("Line one<br>line two and <a id=\"x\"></a> anchor.")
    unchanged("<details><summary>More</summary>Hidden.</details>")
    unchanged("Mail <me@example.com> or <https://example.com>.")
    unchanged("`<owner>` in code")
    unchanged("A List<String> value.")
    unchanged("<!-- a comment -->")
    unchanged("a < b > c")

    # Bare URLs.
    canonical("See https://semver.org.", "See <https://semver.org>.")
    canonical("(see https://example.com/a_(b))", "(see <https://example.com/a_(b)>)")
    canonical("At https://example.com/a_b_c here.", "At <https://example.com/a_b_c> here.")
    unchanged("[site](https://example.com)")
    unchanged("<https://example.com>")
    unchanged("`https://example.com`")

    # Blank lines and lists.
    canonical("\n\nA.\n\n\n\nB.\n   \n\nC.\n\n", "A.\n\nB.\n\nC.")
    canonical("- a\n    - b\n        - c\n    - d", "- a\n  - b\n    - c\n  - d")
    unchanged("- a\n    continued\n    - b")
    unchanged("1. a\n    - b")
    unchanged("- a\n        - b")
    unchanged("- a\n  - b")

    # What is never touched.
    unchanged("```yaml\n- id: _x_\n\n\n  url: https://a.b\n```")
    unchanged("~~~\n<owner> __x__\n~~~")
    unchanged("```\n_x_\n\n\n<y>")
    unchanged("> ⬆️ **C-1** (Bea): see _this_ and <that>.")
    unchanged("> **❓ BQ-1 — Scope:** one?\n>\n> **Answer:**")
    unchanged("A {++ _new_ <x> ++}{@alice 2026-12-14T10:00+01:00} word.")
    unchanged("{== https://a.b ==}{>> why _this_? <<} and {-- __x__ --}.")
    unchanged("{~~ _a_ ~> _b_ ~~}{#CHI-ITEM-1}")
    unchanged("::: {.editorial}\nText.\n:::")
    unchanged("An [aside]{.aside} here.")
    unchanged("Taken (<~ iterations/sbpa21_notes.md) from it.")
    unchanged("Backed (-> DQ-115 (b), RC_176) by it.")
    canonical("::: {.aside}\n_x_\n:::", "::: {.aside}\n*x*\n:::")
    unchanged("::: {.refs}\n- [FRE-1](#FRE-1)\n- [FRE-2](#A/FRE-2)\n:::")
    unchanged("::: {.records}\n|Id|Name|\n|-|-|\n|a_1_|<x>|\n:::")
    unchanged("::: {.rejected reason=\"unknownSection\"}\n_x_\n:::")
    unchanged("::: refs\n- [FRE-1](#FRE-1)\n:::")
    canonical(
        "::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n_after_",
        "::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n*after*",
    )
    unchanged("")


def main() -> int:
    test_rules()
    total = _passed + len(_failed)
    if _failed:
        print(f"FAIL: {len(_failed)}/{total} checks failed")
        for f in _failed:
            print(f"  - {f}")
        return 1
    print(f"OK: {total} checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
