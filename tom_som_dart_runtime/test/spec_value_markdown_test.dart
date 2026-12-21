import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// `specNormalizeValueMarkdown` (SOM §11.3, *Markdown inside a value*): every
/// rule with its non-cases, and the fixed point.
void main() {
  String n(String s) => specNormalizeValueMarkdown(s);

  /// [input] normalizes to [output], and [output] is a fixed point.
  void canonical(String input, String output) {
    expect(n(input), output);
    expect(n(output), output, reason: 'idempotent');
  }

  /// [text] is already canonical: nothing changes.
  void unchanged(String text) => expect(n(text), text);

  group('tables', () {
    test('compact style, alignment colons kept', () {
      canonical(
        '|Name|Type|Size|\n|:---|:-:|--:|\n|a|`x|y`|3|',
        '| Name | Type | Size |\n| :--- | :---: | ---: |\n| a | `x | y` | 3 |',
      );
    });
    test('outer pipes optional, an empty cell is "| |"', () {
      canonical('a | b\n--|--\n1 |', '| a | b |\n| --- | --- |\n| 1 |');
      canonical('| a | |\n|---|---|', '| a | |\n| --- | --- |');
    });
    test('a blank line before and after', () {
      canonical(
        'Text above.\n| a |\n|---|\n| 1 |\nText below.',
        'Text above.\n\n| a |\n| --- |\n| 1 |\n\nText below.',
      );
    });
    test('an escaped pipe stays in its cell', () {
      canonical(
        r'|a\|b|c|'
            '\n|-|-|',
        '| a\\|b | c |\n| --- | --- |',
      );
    });
    test('non-cases: no delimiter row, other cell counts, code', () {
      unchanged('a | b\nc | d');
      unchanged('| a | b |\n| --- |');
      unchanged('```text\n|a|b|\n|-|-|\n```');
    });
  });

  group('emphasis', () {
    test('_x_ and __x__ become *x* and **x**', () {
      canonical('_No longer used._', '*No longer used.*');
      canonical('A __strong__ word.', 'A **strong** word.');
      canonical(
        '_Extrapolated — see iterations/sbpa05_notes.md._',
        '*Extrapolated — see iterations/sbpa05_notes.md.*',
      );
    });
    test('non-cases: intraword underscores, runs of three, code', () {
      unchanged('snake_case and x_notes.md and __init__x');
      unchanged('___check here___ the target');
      unchanged('`_kept_` in code');
      unchanged(r'\_not emphasis\_');
      canonical(r'\` _x_ \`', r'\` *x* \`');
      unchanged('_ spaced _');
    });
    test('an emphasis holding a star is left', () {
      unchanged('_a*b_');
    });
  });

  group('same-document references', () {
    test('[ID](#ID) and [ID](#…/ID) become [ID]', () {
      canonical('See [FRE-REQU-1](#FRE-REQU-1).', 'See [FRE-REQU-1].');
      canonical(
        'See [DAATT-ATTR-SLUG](#BJOEN-OBJE-TENANT/DAATT-ATTR-SLUG).',
        'See [DAATT-ATTR-SLUG].',
      );
    });
    test('non-cases: other text, other documents, plain links', () {
      unchanged('See [the slug](#DAATT-ATTR-SLUG).');
      unchanged('See [X](other.tomspecs.md#X).');
      unchanged('See [X](https://example.com/#X).');
      unchanged('See [X].');
    });
  });

  group('bold lines', () {
    test('a bold line followed by its paragraph becomes its lead-in', () {
      canonical(
        '**Security**\n\nTokens expire.',
        '**Security.** Tokens expire.',
      );
      canonical('**Security**\nTokens expire.', '**Security.** Tokens expire.');
      canonical('**Why?**\n\nBecause.', '**Why?** Because.');
      canonical(
        '__Security__\n\nTokens expire.',
        '**Security.** Tokens expire.',
      );
    });
    test('non-cases: no paragraph after it, inside a paragraph, a list', () {
      unchanged('**Security**');
      unchanged('**Security**\n\n- a list');
      unchanged('Text before.\n**Security**\nText after.');
      unchanged('**First**\n\n**Second.** Text.');
      unchanged('**Security**\n\n| a |\n| --- |');
    });
  });

  group('placeholders', () {
    test('<word> outside code becomes {word}', () {
      canonical('Ask the <owner>.', 'Ask the {owner}.');
      canonical('The <section id> heading.', 'The {section id} heading.');
      canonical(
        'Open https://host/t/<slug> now.',
        // A schematic URL (a placeholder in it) names no address: no autolink.
        'Open https://host/t/{slug} now.',
      );
    });
    test('non-cases: allowed HTML, autolinks, code, generics, spans', () {
      unchanged('Line one<br>line two and <a id="x"></a> anchor.');
      unchanged('<details><summary>More</summary>Hidden.</details>');
      unchanged('Mail <me@example.com> or <https://example.com>.');
      unchanged('`<owner>` in code');
      unchanged('A List<String> value.');
      unchanged('<!-- a comment -->');
      unchanged('a < b > c');
    });
  });

  group('bare URLs', () {
    test('become autolinks, the sentence punctuation outside', () {
      canonical('See https://semver.org.', 'See <https://semver.org>.');
      canonical(
        '(see https://example.com/a_(b))',
        '(see <https://example.com/a_(b)>)',
      );
      canonical(
        'At https://example.com/a_b_c here.',
        'At <https://example.com/a_b_c> here.',
      );
    });
    test('non-cases: links, autolinks, code', () {
      unchanged('[site](https://example.com)');
      unchanged('<https://example.com>');
      unchanged('`https://example.com`');
    });
  });

  group('blank lines and lists', () {
    test('single blank lines, none at the ends', () {
      canonical('\n\nA.\n\n\n\nB.\n   \n\nC.\n\n', 'A.\n\nB.\n\nC.');
    });
    test('bullet lists nested by four spaces get two', () {
      canonical(
        '- a\n    - b\n        - c\n    - d',
        '- a\n  - b\n    - c\n  - d',
      );
    });
    test('non-cases: continuation lines, ordered items, skipped levels', () {
      unchanged('- a\n    continued\n    - b');
      unchanged('1. a\n    - b');
      unchanged('- a\n        - b');
      unchanged('- a\n  - b');
    });
  });

  group('what is never touched', () {
    test('fenced code, also an embedded yaml block', () {
      unchanged('```yaml\n- id: _x_\n\n\n  url: https://a.b\n```');
      unchanged('~~~\n<owner> __x__\n~~~');
    });
    test('an unclosed fence protects the rest', () {
      unchanged('```\n_x_\n\n\n<y>');
    });
    test('blockquotes: comment and question blocks', () {
      unchanged('> ⬆️ **C-1** (Bea): see _this_ and <that>.');
      unchanged('> **❓ BQ-1 — Scope:** one?\n>\n> **Answer:**');
    });
    test('inline review marks and their tokens', () {
      unchanged('A {++ _new_ <x> ++}{@alice 2026-12-14T10:00+01:00} word.');
      unchanged('{== https://a.b ==}{>> why _this_? <<} and {-- __x__ --}.');
      unchanged('{~~ _a_ ~> _b_ ~~}{#CHI-ITEM-1}');
    });
    test('the reading notation: fences, attributes, citations', () {
      unchanged('::: {.editorial}\nText.\n:::');
      unchanged('An [aside]{.aside} here.');
      unchanged('Taken (<~ iterations/sbpa21_notes.md) from it.');
      unchanged('Backed (-> DQ-115 (b), RC_176) by it.');
    });
    test('the divs the codec writes: refs, records, rejected', () {
      unchanged('::: {.refs}\n- [FRE-1](#FRE-1)\n- [FRE-2](#A/FRE-2)\n:::');
      unchanged('::: {.records}\n|Id|Name|\n|-|-|\n|a_1_|<x>|\n:::');
      unchanged('::: {.rejected reason="unknownSection"}\n_x_\n:::');
      unchanged('::: refs\n- [FRE-1](#FRE-1)\n:::');
      canonical(
        '::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n_after_',
        '::: {.refs}\n- [FRE-1](#FRE-1)\n:::\n\n*after*',
      );
    });
    test('prose inside a div is still normalized', () {
      canonical('::: {.aside}\n_x_\n:::', '::: {.aside}\n*x*\n:::');
    });
  });

  test('an empty value stays empty', () => unchanged(''));
}
