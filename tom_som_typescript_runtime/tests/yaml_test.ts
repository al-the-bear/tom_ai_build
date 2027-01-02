#!/usr/bin/env node
/**
 * The document codec's YAML reader refuses text it cannot read instead of dropping it (src/yaml.ts `parse`).
 *
 * Found by vscode_extension markedold1: a script wrote a mark with a line break into a block scalar and left the next
 * line unindented (`DQ-219 (a) — …` at column 0). The reader skipped that line as "not a mapping entry", the dedent
 * after it ended the top-level mapping, and every line after it was silently left out: the form field after it read
 * empty, a marked write turned into an insertion, and the save dropped the rest. PyYAML and the Dart runtime's
 * package:yaml refuse such a file.
 *
 *   YR-1 a line of a mapping without a key is refused, naming its 1-based line
 *   YR-2 text left after the top-level node (a dedent back into nowhere) is refused, naming the line
 *   YR-3 the case of the finding: a block scalar ended by an unindented line, refused, not truncated
 *   YR-4 yamlDecode of a document holding such a line throws, so no tool reads it as a shorter document
 *   YR-5 well-formed YAML reads as before: block scalars with blank lines, comments, sequences of mappings, an empty text
 */

import { YamlSyntaxError, parse } from '../src/yaml';
import { SpecYamlFormatException, yamlDecode } from '../src/index';

let _passed = 0;
const _failed: string[] = [];

function _check(name: string, condition: boolean, detail = ''): void {
  if (condition) {
    _passed++;
  } else {
    _failed.push(`${name}${detail ? ': ' + detail : ''}`);
  }
}

/** The YamlSyntaxError `fn` throws, or null when it throws none (or another error). */
function _syntaxError(fn: () => unknown): YamlSyntaxError | null {
  try {
    fn();
    return null;
  } catch (e) {
    return e instanceof YamlSyntaxError ? e : null;
  }
}

function testKeylessLine(): void {
  const e = _syntaxError(() => parse(['a: 1', 'no key here', 'b: 2', ''].join('\n')));
  _check('YR-1 refused', e !== null);
  _check('YR-1 line', e?.line === 2, String(e?.line));
  _check('YR-1 message names the text', /no key here/.test(e?.message ?? ''), e?.message ?? '');
}

function testTextLeftOver(): void {
  const e = _syntaxError(() => parse(['  a: 1', 'b: 2', ''].join('\n')));
  _check('YR-2 refused', e !== null);
  _check('YR-2 line', e?.line === 2, String(e?.line));
}

function testTheFinding(): void {
  const text = [
    'a:',
    '  b:',
    '    source: |2-',
    '      first',
    '      BQ-421{++;',
    'DQ-219 (a) — x++}',
    '    rationale: |2-',
    '      r',
    '  c: |2-',
    '    Proposed',
    '',
  ].join('\n');
  const e = _syntaxError(() => parse(text));
  _check('YR-3 refused, not truncated', e !== null);
  _check('YR-3 the unindented line', e?.line === 6, String(e?.line));
}

function testDecode(): void {
  // The text is read before the tree is used: a tree of no document does.
  let threw = false;
  try {
    yamlDecode(['version: 2', 'document:', '  X x:', '    a: |2-', '      one', 'stray', ''].join('\n'), {} as never);
  } catch (e) {
    threw = e instanceof YamlSyntaxError || e instanceof SpecYamlFormatException;
  }
  _check('YR-4 yamlDecode throws', threw);
}

function testWellFormed(): void {
  const text = [
    '# a comment',
    'a:',
    '  b: |2-',
    '    one',
    '',
    '    two',
    '  # inside',
    '  c: plain',
    'list:',
    '  - x: 1',
    '    y: 2',
    '  - z',
    'd: |2-',
    '  last',
    '',
  ].join('\n');
  let v: unknown;
  try { v = parse(text); } catch (e) { v = e; }
  _check('YR-5 reads', JSON.stringify(v) === JSON.stringify({ a: { b: 'one\n\ntwo', c: 'plain' }, list: [{ x: 1, y: 2 }, 'z'], d: 'last' }), JSON.stringify(v));
  _check('YR-5 empty text', JSON.stringify(parse('')) === '{}');
}

function main(): number {
  testKeylessLine();
  testTextLeftOver();
  testTheFinding();
  testDecode();
  testWellFormed();

  const total = _passed + _failed.length;
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${total} checks failed`);
    for (const f of _failed) {
      console.log(`  - ${f}`);
    }
    return 1;
  }
  console.log(`OK: ${total} checks passed`);
  return 0;
}

process.exit(main());
