#!/usr/bin/env node
/**
 * specNormalizeValueMarkdown (SOM §11.3, *Markdown inside a value*): every
 * rule with its non-cases, and the fixed point — the TypeScript port of the
 * Dart reference `spec_value_markdown_test.dart`.
 *
 * Build with `tsc`, then run `node dist/tests/spec_value_markdown_test.js`.
 */

import { specNormalizeValueMarkdown as n } from '../src/index';

let _passed = 0;
const _failed: string[] = [];

function _eq(name: string, actual: unknown, expected: unknown): void {
  if (actual === expected) {
    _passed += 1;
  } else {
    _failed.push(`${name}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
}

/** `input` normalizes to `output`, and `output` is a fixed point. */
function canonical(input: string, output: string): void {
  _eq(JSON.stringify(input), n(input), output);
  _eq(`${JSON.stringify(output)} again`, n(output), output);
}

/** `text` is already canonical: nothing changes. */
function unchanged(text: string): void {
  _eq(JSON.stringify(text), n(text), text);
}

// Tables.
canonical(
  '|Name|Type|Size|\n|:---|:-:|--:|\n|a|`x|y`|3|',
  '| Name | Type | Size |\n| :--- | :---: | ---: |\n| a | `x | y` | 3 |',
);
canonical('a | b\n--|--\n1 |', '| a | b |\n| --- | --- |\n| 1 |');
canonical('| a | |\n|---|---|', '| a | |\n| --- | --- |');
canonical(
  'Text above.\n| a |\n|---|\n| 1 |\nText below.',
  'Text above.\n\n| a |\n| --- |\n| 1 |\n\nText below.',
);
canonical('|a\\|b|c|\n|-|-|', '| a\\|b | c |\n| --- | --- |');
unchanged('a | b\nc | d');
unchanged('| a | b |\n| --- |');
unchanged('```text\n|a|b|\n|-|-|\n```');

// Emphasis.
canonical('_No longer used._', '*No longer used.*');
canonical('A __strong__ word.', 'A **strong** word.');
canonical(
  '_Extrapolated — see iterations/sbpa05_notes.md._',
  '*Extrapolated — see iterations/sbpa05_notes.md.*',
);
canonical('\\` _x_ \\`', '\\` *x* \\`');
unchanged('snake_case and x_notes.md and __init__x');
unchanged('___check here___ the target');
unchanged('`_kept_` in code');
unchanged('\\_not emphasis\\_');
unchanged('_ spaced _');
unchanged('_a*b_');

// Same-document references.
canonical('See [FRE-REQU-1](#FRE-REQU-1).', 'See [FRE-REQU-1].');
canonical('See [DAATT-ATTR-SLUG](#BJOEN-OBJE-TENANT/DAATT-ATTR-SLUG).', 'See [DAATT-ATTR-SLUG].');
unchanged('See [the slug](#DAATT-ATTR-SLUG).');
unchanged('See [X](other.tomspecs.md#X).');
unchanged('See [X](https://example.com/#X).');
unchanged('See [X].');

// Bold lines.
canonical('**Security**\n\nTokens expire.', '**Security.** Tokens expire.');
canonical('**Security**\nTokens expire.', '**Security.** Tokens expire.');
canonical('**Why?**\n\nBecause.', '**Why?** Because.');
canonical('__Security__\n\nTokens expire.', '**Security.** Tokens expire.');
unchanged('**Security**');
unchanged('**Security**\n\n- a list');
unchanged('Text before.\n**Security**\nText after.');
unchanged('**First**\n\n**Second.** Text.');
unchanged('**Security**\n\n| a |\n| --- |');

// Placeholders.
canonical('Ask the <owner>.', 'Ask the {owner}.');
canonical('The <section id> heading.', 'The {section id} heading.');
// A schematic URL (a placeholder in it) names no address: no autolink.
canonical('Open https://host/t/<slug> now.', 'Open https://host/t/{slug} now.');
unchanged('Line one<br>line two and <a id="x"></a> anchor.');
unchanged('<details><summary>More</summary>Hidden.</details>');
unchanged('Mail <me@example.com> or <https://example.com>.');
unchanged('`<owner>` in code');
unchanged('A List<String> value.');
unchanged('<!-- a comment -->');
unchanged('a < b > c');

// Bare URLs.
canonical('See https://semver.org.', 'See <https://semver.org>.');
canonical('(see https://example.com/a_(b))', '(see <https://example.com/a_(b)>)');
canonical('At https://example.com/a_b_c here.', 'At <https://example.com/a_b_c> here.');
unchanged('[site](https://example.com)');
unchanged('<https://example.com>');
unchanged('`https://example.com`');

// Blank lines and lists.
canonical('\n\nA.\n\n\n\nB.\n   \n\nC.\n\n', 'A.\n\nB.\n\nC.');
canonical('- a\n    - b\n        - c\n    - d', '- a\n  - b\n    - c\n  - d');
unchanged('- a\n    continued\n    - b');
unchanged('1. a\n    - b');
unchanged('- a\n        - b');
unchanged('- a\n  - b');

// What is never touched.
unchanged('```yaml\n- id: _x_\n\n\n  url: https://a.b\n```');
unchanged('~~~\n<owner> __x__\n~~~');
unchanged('```\n_x_\n\n\n<y>');
unchanged('> ⬆️ **C-1** (Bea): see _this_ and <that>.');
unchanged('> **❓ BQ-1 — Scope:** one?\n>\n> **Answer:**');
unchanged('A {++ _new_ <x> ++}{@alice 2026-12-14T10:00+01:00} word.');
unchanged('{== https://a.b ==}{>> why _this_? <<} and {-- __x__ --}.');
unchanged('{~~ _a_ ~> _b_ ~~}{#CHI-ITEM-1}');
unchanged('::: {.editorial}\nText.\n:::');
unchanged('An [aside]{.aside} here.');
unchanged('Taken (<~ iterations/sbpa21_notes.md) from it.');
unchanged('Backed (-> DQ-115 (b), RC_176) by it.');
canonical('::: {.aside}\n_x_\n:::', '::: {.aside}\n*x*\n:::');
unchanged('::: {.refs}\n- [FRE-1](#FRE-1)\n- [FRE-2](#A/FRE-2)\n:::');
unchanged('::: {.records}\n|Id|Name|\n|-|-|\n|a_1_|<x>|\n:::');
unchanged('::: {.rejected reason="unknownSection"}\n_x_\n:::');
unchanged('::: refs\n- [FRE-1](#FRE-1)\n:::');
canonical('::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n_after_', '::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n*after*');
unchanged('');

if (_failed.length === 0) {
  console.log(`spec_value_markdown_test: all ${_passed} checks passed.`);
  process.exit(0);
} else {
  console.error(`spec_value_markdown_test: ${_failed.length} FAILED (of ${_passed + _failed.length}):`);
  for (const f of _failed) {
    console.error(`  - ${f}`);
  }
  process.exit(1);
}
