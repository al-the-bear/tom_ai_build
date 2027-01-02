'use strict';

/**
 * The document codec's YAML reader refuses text it cannot read instead of
 * dropping it (`tom_som_runtime/yaml.js` `parse`) — a port of the TypeScript
 * runtime's `tests/yaml_test.ts` (tom_specs yamlstrict1).
 *
 * Found by vscode_extension markedold1: a script wrote a mark with a line
 * break into a block scalar and left the next line unindented. The reader
 * skipped that line as "not a mapping entry", the dedent after it ended the
 * top-level mapping, and every line after it was silently left out. PyYAML and
 * the Dart runtime's package:yaml refuse such a file.
 *
 *   YR-1 a line of a mapping without a key is refused, naming its 1-based line
 *   YR-2 text left after the top-level node (a dedent back into nowhere) is refused, naming the line
 *   YR-3 the case of the finding: a block scalar ended by an unindented line, refused, not truncated
 *   YR-4 yamlDecode of a document holding such a line throws, so no tool reads it as a shorter document
 *   YR-5 well-formed YAML reads as before: block scalars with blank lines, comments, sequences of mappings, an empty text
 */

const { test } = require('node:test');
const assert = require('node:assert');

const { YamlSyntaxError, parse } = require('../tom_som_runtime/yaml.js');
const { SpecYamlFormatException, yamlDecode } = require('../tom_som_runtime/index.js');

/** The YamlSyntaxError `fn` throws, or null when it throws none (or another error). */
function syntaxError(fn) {
  try {
    fn();
    return null;
  } catch (e) {
    return e instanceof YamlSyntaxError ? e : null;
  }
}

test('YR-1 a keyless line of a mapping is refused', () => {
  const e = syntaxError(() => parse(['a: 1', 'no key here', 'b: 2', ''].join('\n')));
  assert.ok(e !== null);
  assert.strictEqual(e.line, 2);
  assert.strictEqual(e.message, 'line 2 cannot be read: a mapping entry needs a key: no key here');
});

test('YR-2 text left after the top-level node is refused', () => {
  const e = syntaxError(() => parse(['  a: 1', 'b: 2', ''].join('\n')));
  assert.ok(e !== null);
  assert.strictEqual(e.line, 2);
  assert.strictEqual(
    e.message,
    "line 2 cannot be read: it is not inside the document's top-level node: b: 2",
  );
});

test('YR-3 a block scalar ended by an unindented line is refused, not truncated', () => {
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
  const e = syntaxError(() => parse(text));
  assert.ok(e !== null);
  assert.strictEqual(e.line, 6);
});

test('a refused line longer than 80 characters is cut with …', () => {
  const long = 'x'.repeat(100);
  const e = syntaxError(() => parse(['a: 1', long, ''].join('\n')));
  assert.ok(e !== null);
  assert.strictEqual(e.message, `line 2 cannot be read: a mapping entry needs a key: ${'x'.repeat(79)}…`);
});

test('YR-4 yamlDecode of a document holding a stray line throws', () => {
  // The text is read before the tree is used: a tree of no document does.
  assert.throws(
    () => yamlDecode(['version: 2', 'document:', '  X x:', '    a: |2-', '      one', 'stray', ''].join('\n'), {}),
    (e) => e instanceof YamlSyntaxError || e instanceof SpecYamlFormatException,
  );
});

test('YR-5 well-formed YAML reads as before', () => {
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
  assert.strictEqual(
    JSON.stringify(parse(text)),
    JSON.stringify({ a: { b: 'one\n\ntwo', c: 'plain' }, list: [{ x: 1, y: 2 }, 'z'], d: 'last' }),
  );
  assert.strictEqual(JSON.stringify(parse('')), '{}');
});
