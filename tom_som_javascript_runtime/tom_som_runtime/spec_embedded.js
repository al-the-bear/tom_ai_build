'use strict';

/**
 * Embedded sections (SOM §11.3 rule 7): a DocSpecs section type with
 * `format: yaml` and a `content:` block holds a YAML value checked against a
 * JSON Schema — the release document's dependency changes (`DEPCH`, a list
 * of todos keyed by `id`) are one. A port of the DocSpecs side of
 * `tom_som_dart_runtime/lib/src/spec_embedded.dart` (by way of the TypeScript
 * runtime's `spec_embedded.ts`); the conformance corpus `embedded_cases.json`
 * holds them to the same findings.
 *
 * - **The definition** ({@link SpecEmbeddedContent}): media type, schema,
 *   shape and item key, read from a DocSpecs `content:` block.
 * - **The block** ({@link findEmbeddedYamlBlock}): the one fenced `yaml`
 *   block of a section's body.
 * - **Checked** as DocSpecs checks it ({@link checkEmbeddedYaml}), under the
 *   same finding names: `embeddedMissing`, `embeddedParse`, `embeddedSchema`,
 *   `embeddedDuplicateKey`, `embeddedSchemaNotFound`, the runtime's own
 *   `embeddedSchemaUnsupported`, and the warning `embeddedComments`.
 *
 * The SOM side of embedded members (a model member annotated
 * `@ContentType('Embedded', …)`, `embedded` / `setEmbedded` on a
 * `SpecDocument`, the canonical writing) is not ported to this runtime.
 *
 * **The data model.** A value is JSON with ordered mappings: `null`, a
 * boolean, a string, a number (`number`; `BigInt` past the safe integer
 * range; a {@link YamlFloat} for a whole float such as `1.0`), an array, or a
 * `Map` with string keys — a `Map`, not a plain object, because JavaScript
 * moves an object's integer-like keys to the front and the key order is part
 * of the value as written. {@link toEmbeddedJson} also takes plain objects
 * (in their own key order).
 *
 * The value is read as DocSpecs reads it: YAML 1.2 with the core schema,
 * aliases expanded, a date kept as the string written, a map key that is not
 * a string a parse finding. Review marks inside a string are part of the
 * string and are checked as written.
 */

const { reviewScalar } = require('./spec_document_yaml');
const {
  SpecJsonSchemaChecker,
  isJsonNumber,
} = require('./spec_json_schema');
const { YamlFloat, YamlSyntaxError, parseYamlNode } = require('./yaml');

/**
 * The codes of the embedded findings ({@link SpecEmbeddedFinding.code}): the
 * DocSpecs rule names (`DocSpecsViolationRule`) they are reported under.
 */
const SpecEmbeddedFindingCode = Object.freeze({
  EMBEDDED_MISSING: 'embeddedMissing',
  EMBEDDED_PARSE: 'embeddedParse',
  EMBEDDED_SCHEMA: 'embeddedSchema',
  EMBEDDED_DUPLICATE_KEY: 'embeddedDuplicateKey',
  EMBEDDED_SCHEMA_NOT_FOUND: 'embeddedSchemaNotFound',
  EMBEDDED_SCHEMA_UNSUPPORTED: 'embeddedSchemaUnsupported',
  EMBEDDED_COMMENTS: 'embeddedComments',
});

/** The shapes a value's top level may take. */
const _SHAPES = ['list', 'map', 'value'];

/** The keys a DocSpecs `content:` block may hold. */
const _DOCSPECS_KEYS = ['media-type', 'schema', 'shape', 'item-key'];

/**
 * What the YAML of an embedded member must be: the `@ContentType('Embedded',
 * …)` arguments of a model member, or the `content:` block of a DocSpecs
 * section type with `format: yaml`.
 */
class SpecEmbeddedContent {
  /** The shapes a value's top level may take. */
  static shapes = _SHAPES;

  /** The keys a DocSpecs `content:` block may hold. */
  static docSpecsKeys = _DOCSPECS_KEYS;

  /** The content's media type, e.g.
   *  `application/vnd.tom.tomspecs.dependency-changes+yaml`. */
  mediaType;

  /** The JSON Schema the value satisfies: a `$id` or a path relative to the
   *  DocSpecs schema file; `null` when the member names none. */
  schema;

  /** The top level: `list`, `map` or `value` (any value, the default). */
  shape;

  /** With {@link shape} `list`: the key whose value identifies an entry. */
  itemKey;

  constructor(init = {}) {
    this.mediaType = init.mediaType ?? null;
    this.schema = init.schema ?? null;
    this.shape = init.shape ?? 'value';
    this.itemKey = init.itemKey ?? null;
  }

  /**
   * Reads the DocSpecs `content:` block of section type `typeName` (DocSpecs
   * specification, *The `content:` block*): a `Map` or a plain object.
   *
   * Throws an `Error` naming the type for an unknown key, a missing
   * `media-type` or `schema`, a `shape` other than `list`, `map` or `value`,
   * and an `item-key` without `shape: list`.
   */
  static fromDocSpecs(typeName, yaml) {
    const fail = (message) => {
      throw new Error(`Section type '${typeName}': content: ${message}`);
    };
    const entries =
      yaml instanceof Map
        ? Array.from(yaml.entries()).map(([k, v]) => [String(k), v])
        : Object.entries(yaml);
    const get = (key) => entries.find(([k]) => k === key)?.[1];
    const unknown = entries.map(([k]) => k).filter((k) => !_DOCSPECS_KEYS.includes(k));
    if (unknown.length > 0) {
      fail(
        `unknown key${unknown.length === 1 ? '' : 's'} ` +
          `${unknown.map((k) => `'${k}'`).join(', ')} ` +
          `(known: ${_DOCSPECS_KEYS.join(', ')})`,
      );
    }
    const required = (key) => {
      const value = get(key);
      if (typeof value !== 'string' || value.trim() === '') {
        fail(`'${key}' is required and must be a string`);
      }
      return value.trim();
    };
    const mediaType = required('media-type');
    const schema = required('schema');
    const shapeValue = get('shape');
    let shape = 'value';
    if (shapeValue !== null && shapeValue !== undefined) {
      if (typeof shapeValue !== 'string' || !_SHAPES.includes(shapeValue)) {
        fail(`shape '${_dartString(shapeValue)}' is not one of list, map, value`);
      }
      shape = shapeValue;
    }
    const itemKeyValue = get('item-key');
    let itemKey = null;
    if (itemKeyValue !== null && itemKeyValue !== undefined) {
      if (typeof itemKeyValue !== 'string' || itemKeyValue.trim() === '') {
        fail("'item-key' must be a string");
      }
      if (shape !== 'list') fail("'item-key' is allowed only with 'shape: list'");
      itemKey = itemKeyValue.trim();
    }
    return new SpecEmbeddedContent({ mediaType, schema, shape, itemKey });
  }

  /** The address of the list entry whose {@link itemKey} value is `keyValue`
   *  in the section `sectionId`: `<SECTION-ID>#<key value>` (`DEPCH#DEP-3`). */
  static entryAddress(sectionId, keyValue) {
    return `${sectionId}#${_dartString(keyValue)}`;
  }
}

// ---------------------------------------------------------------------------
// The fenced block of a rendition
// ---------------------------------------------------------------------------

/**
 * The fenced `yaml` block of an embedded section's text: its content and the
 * line of its first content line; or why the text holds no single block.
 */
class SpecEmbeddedBlock {
  constructor(
    /** The YAML between the fences. */
    content,
    /** The line (1-based, in the numbering the caller gave) of
     *  {@link content}'s first line. */
    contentLine,
    /** Why there is no single block; `null` when there is one. */
    problem,
  ) {
    this.content = content;
    this.contentLine = contentLine;
    this.problem = problem;
  }

  /** @internal */
  static _of(content, contentLine) {
    return new SpecEmbeddedBlock(content, contentLine, null);
  }

  /** @internal */
  static _problem(problem) {
    return new SpecEmbeddedBlock('', 0, problem);
  }
}

const _OPENING = /^ {0,3}(`{3,}|~{3,})\s*([^\s`]*)/;

function _escapeRegExp(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/**
 * The one fenced `yaml` block of an embedded section's text `lines` (the
 * DocSpecs specification, *Embedded YAML*: exactly one block whose language
 * is `yaml`, nothing beside it but blank lines), or why there is none.
 * `firstLine` is the line number of `lines[0]`.
 */
function findEmbeddedYamlBlock(lines, firstLine = 1) {
  const blocks = [];
  let i = 0;
  let outside = false;
  while (i < lines.length) {
    const match = _OPENING.exec(lines[i]);
    if (match === null) {
      if (lines[i].trim() !== '') outside = true;
      i++;
      continue;
    }
    const fence = match[1];
    const language = match[2].toLowerCase();
    const closing = new RegExp(`^ {0,3}${_escapeRegExp(fence[0])}{${fence.length},}\\s*$`);
    let end = i + 1;
    while (end < lines.length && !closing.test(lines[end])) end++;
    if (end >= lines.length) {
      return SpecEmbeddedBlock._problem(
        `the fenced block opened on line ${firstLine + i} is never closed`,
      );
    }
    blocks.push([i, end, language]);
    i = end + 1;
  }
  const yamlBlocks = blocks.filter((b) => b[2] === 'yaml');
  if (yamlBlocks.length === 0) {
    return SpecEmbeddedBlock._problem('the section holds no fenced yaml block');
  }
  if (yamlBlocks.length > 1) {
    return SpecEmbeddedBlock._problem(
      `the section holds ${yamlBlocks.length} fenced yaml blocks; it must hold exactly one`,
    );
  }
  if (blocks.length > 1 || outside) {
    return SpecEmbeddedBlock._problem(
      'the section holds text beside its fenced yaml block; it must hold the block alone',
    );
  }
  const [start, end] = yamlBlocks[0];
  return SpecEmbeddedBlock._of(lines.slice(start + 1, end).join('\n'), firstLine + start + 1);
}

const _FENCE_AT_COLUMN_0 = /^(```|~~~)/m;

/**
 * Whether a stored embedded value is rendition text rather than YAML: it holds
 * a line opening a fence at column 0 (```` ``` ```` or `~~~`), which no YAML
 * text of a value holds. Such text comes from a Markdown section whose
 * content was not one fenced `yaml` block; it is kept as written.
 */
function isEmbeddedRenditionText(text) {
  return _FENCE_AT_COLUMN_0.test(text);
}

/**
 * The fenced block the Markdown rendition writes for the stored YAML `text`:
 * a `yaml` fence of backticks one longer than the longest run of backticks
 * starting any line of `text` (at least three), so no line of the value can
 * close it. Rendition text ({@link isEmbeddedRenditionText}) is written as it
 * is.
 */
function embeddedYamlFence(text) {
  if (isEmbeddedRenditionText(text)) return text;
  let longest = 0;
  for (const line of text.split('\n')) {
    const m = /^`+/.exec(line.replace(/^\s+/, ''));
    if (m !== null && m[0].length > longest) longest = m[0].length;
  }
  const fence = '`'.repeat(longest + 1 < 3 ? 3 : longest + 1);
  return `${fence}yaml\n${text}\n${fence}`;
}

/**
 * The stored text of a Markdown section's body `value` for an embedded
 * member: the inner text of its one fenced `yaml` block, else `value` as
 * written (reported by the validators as `embeddedMissing`).
 */
function embeddedTextOfRendition(value) {
  const block = findEmbeddedYamlBlock(value.split('\n'));
  return block.problem === null ? block.content : value;
}

// ---------------------------------------------------------------------------
// Parsing
// ---------------------------------------------------------------------------

/** An embedded YAML text read into the data model. */
class SpecEmbeddedParse {
  /** @internal */
  constructor(
    /** The value: `Map`s with string keys, arrays, strings, numbers, booleans
     *  and null. `null` too when {@link errors} is not empty. */
    value,
    /** The line (1-based, in the text) of each node, by its JSON Pointer
     *  (`''` the root, `/0/provider`), in the order read. */
    lines,
    /** Why the text does not read, in order. A message from the YAML reader
     *  itself is the reader's own and differs between runtimes; the line is
     *  the contract. */
    errors,
    /** The line (1-based) of the first YAML comment, or `null`. */
    commentLine,
  ) {
    this.value = value;
    this.lines = lines;
    this.errors = errors;
    this.commentLine = commentLine;
  }

  /** Whether the text reads. */
  get ok() {
    return this.errors.length === 0;
  }

  /** The line of the node at `pointer`, else of its nearest ancestor that has
   *  one. */
  lineOf(pointer) {
    let current = pointer;
    for (;;) {
      const line = this.lines.get(current);
      if (line !== undefined) return line;
      if (current === '') return null;
      current = current.slice(0, current.lastIndexOf('/'));
    }
  }
}

/**
 * Reads the YAML `text` of an embedded value (YAML 1.2 core schema, aliases
 * expanded, dates kept as the string written). A map key that is not a string
 * is an error at its line.
 */
function parseEmbeddedYaml(text) {
  let node;
  try {
    node = parseYamlNode(text);
  } catch (e) {
    if (e instanceof YamlSyntaxError) {
      return new SpecEmbeddedParse(null, new Map(), [[`the YAML does not parse: ${e.message}`, e.line]], null);
    }
    return new SpecEmbeddedParse(null, new Map(), [[`the YAML does not parse: ${String(e)}`, null]], null);
  }
  const scalarSpans = [];
  const errors = [];
  const lines = new Map();
  const convert = (n, pointer) => {
    lines.set(pointer, n.line + 1);
    if (n.kind === 'map') {
      const result = new Map();
      for (const { key: keyNode, value } of n.entries) {
        if (keyNode.kind === 'scalar') scalarSpans.push([keyNode.start, keyNode.end]);
        const key = keyNode.kind === 'scalar' ? keyNode.value : null;
        if (typeof key !== 'string') {
          errors.push([`map key ${text.slice(keyNode.start, keyNode.end).trim()} is not a string`, keyNode.line + 1]);
          continue;
        }
        result.set(key, convert(value, `${pointer}/${_escapePointer(key)}`));
      }
      return result;
    }
    if (n.kind === 'seq') {
      return n.items.map((item, i) => convert(item, `${pointer}/${i}`));
    }
    scalarSpans.push([n.start, n.end]);
    return n.value;
  };
  const value = convert(node, '');
  if (errors.length > 0) return new SpecEmbeddedParse(null, lines, errors, null);
  return new SpecEmbeddedParse(value, lines, [], _firstCommentLine(text, scalarSpans));
}

/** The 1-based line of the first comment in `content`: a `#` at the start of
 *  a line or after a space or tab that lies inside no scalar. */
function _firstCommentLine(content, scalarSpans) {
  let offset = 0;
  const lines = content.split('\n');
  for (let line = 0; line < lines.length; line++) {
    const text = lines[line];
    for (let c = 0; c < text.length; c++) {
      if (text[c] !== '#') continue;
      if (c > 0 && text[c - 1] !== ' ' && text[c - 1] !== '\t') continue;
      const at = offset + c;
      if (!scalarSpans.some(([s, e]) => at >= s && at < e)) return line + 1;
    }
    offset += text.length + 1;
  }
  return null;
}

function _escapePointer(key) {
  return key.replace(/~/g, '~0').replace(/\//g, '~1');
}

/**
 * `value` in the data model, checked: `null`, a boolean, a string, a finite
 * number (`number`, `bigint`, {@link YamlFloat}), an array of such values, or
 * a `Map` / plain object with string keys (a new `Map` in the given key
 * order). Throws a `TypeError` for anything else.
 */
function toEmbeddedJson(value) {
  if (value === null || value === undefined) return null;
  if (typeof value === 'boolean' || typeof value === 'string' || typeof value === 'bigint') {
    return value;
  }
  if (value instanceof YamlFloat) {
    if (!Number.isFinite(value.value)) throw new TypeError(`${value.value}: not a finite number`);
    return value;
  }
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) throw new TypeError(`${value}: not a finite number`);
    return value;
  }
  if (Array.isArray(value)) return value.map(toEmbeddedJson);
  if (value instanceof Map) {
    const out = new Map();
    for (const [k, v] of value) {
      if (typeof k !== 'string') throw new TypeError(`${String(k)}: a map key is not a string`);
      out.set(k, toEmbeddedJson(v));
    }
    return out;
  }
  if (typeof value === 'object' && Object.getPrototypeOf(value) !== null &&
      Object.getPrototypeOf(value) !== Object.prototype) {
    throw new TypeError(
      `${String(value)}: not a JSON value (list, map, string, number, boolean or null)`,
    );
  }
  if (typeof value === 'object') {
    const out = new Map();
    for (const [k, v] of Object.entries(value)) {
      out.set(k, toEmbeddedJson(v));
    }
    return out;
  }
  throw new TypeError(
    `${String(value)}: not a JSON value (list, map, string, number, boolean or null)`,
  );
}

// ---------------------------------------------------------------------------
// Helpers of the data model
// ---------------------------------------------------------------------------

function _isPlainObject(v) {
  return (
    typeof v === 'object' &&
    v !== null &&
    !Array.isArray(v) &&
    !(v instanceof Map) &&
    !(v instanceof YamlFloat) &&
    (Object.getPrototypeOf(v) === Object.prototype || Object.getPrototypeOf(v) === null)
  );
}

function _entries(v) {
  return v instanceof Map
    ? Array.from(v.entries()).map(([k, x]) => [String(k), x])
    : Object.entries(v);
}

// ---------------------------------------------------------------------------
// Checking
// ---------------------------------------------------------------------------

/**
 * One finding of an embedded value: its {@link code}, its {@link message} and
 * the {@link line} it concerns (in the numbering the check was given), when
 * known.
 */
class SpecEmbeddedFinding {
  constructor(
    /** The finding's code: one of the `embedded…` {@link SpecEmbeddedFindingCode}s. */
    code,
    /** What is wrong. For `embeddedParse` from the YAML reader the text after
     *  `the YAML does not parse: ` is the reader's own. */
    message,
    /** The line it concerns, or `null` (the section as a whole). */
    line = null,
  ) {
    this.code = code;
    this.message = message;
    this.line = line;
  }

  /** Whether it is a warning: only `embeddedComments` is. */
  get isWarning() {
    return this.code === SpecEmbeddedFindingCode.EMBEDDED_COMMENTS;
  }

  toString() {
    return `[${this.code}]${this.line === null ? '' : ` line ${this.line}`}: ${this.message}`;
  }
}

/**
 * The findings of an embedded YAML `text` (the content of its fenced block,
 * whose first line is line `firstLine`) of a member defined by `content` in
 * the section `sectionId` — the DocSpecs checks, in this order: the parse
 * (`embeddedParse`, and nothing else then), the comments
 * (`embeddedComments`), then {@link checkEmbeddedValue}.
 *
 * @param {string} text
 * @param {SpecEmbeddedContent} content
 * @param {{resolver: SpecSchemaResolver, sectionId: string, firstLine?: number}} options
 *   `resolver` finds the schema and the schemas it `$ref`s; `sectionId` is
 *   the section entries are addressed under (`DEPCH` in `DEPCH#DEP-3`).
 * @returns {SpecEmbeddedFinding[]}
 */
function checkEmbeddedYaml(text, content, options) {
  const firstLine = options.firstLine ?? 1;
  const doc = (yamlLine) =>
    yamlLine === null ? null : firstLine + yamlLine - 1;
  const parsed = parseEmbeddedYaml(text);
  if (!parsed.ok) {
    return parsed.errors.map(
      ([message, line]) => new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_PARSE, message, doc(line)),
    );
  }
  const out = [];
  if (parsed.commentLine !== null) {
    out.push(
      new SpecEmbeddedFinding(
        SpecEmbeddedFindingCode.EMBEDDED_COMMENTS,
        'the YAML block holds comments, which a canonical write drops; a ' +
          'remark belongs in a notes field',
        doc(parsed.commentLine),
      ),
    );
  }
  out.push(
    ...checkEmbeddedValue(parsed.value, content, {
      resolver: options.resolver,
      sectionId: options.sectionId,
      lineOf: (pointer) => doc(parsed.lineOf(pointer)),
    }),
  );
  return out;
}

/**
 * The findings of a parsed embedded `value`, in this order: the shape (an
 * `embeddedSchema` at `$`), the item key (`embeddedDuplicateKey`: an entry
 * without the key, a key value that repeats — reported at the repeat), then
 * the schema — `embeddedSchemaNotFound` when it or a schema it `$ref`s is not
 * found, else each unsupported keyword met (`embeddedSchemaUnsupported`) and
 * each error (`embeddedSchema`, `<JSON path>: <message>`). `lineOf` maps a
 * JSON Pointer to its line.
 */
function checkEmbeddedValue(value, content, options) {
  const line = (pointer) => (options.lineOf ? options.lineOf(pointer) : null);
  const findings = [];
  const isMap = (v) => v instanceof Map || _isPlainObject(v);

  const fits =
    content.shape === 'list' ? Array.isArray(value) : content.shape === 'map' ? isMap(value) : true;
  if (!fits) {
    findings.push(
      new SpecEmbeddedFinding(
        SpecEmbeddedFindingCode.EMBEDDED_SCHEMA,
        `$: the value must be a ${content.shape} (shape: ${content.shape}), ` +
          `not ${_jsonTypeArticle(value)}`,
        line(''),
      ),
    );
  }

  const itemKey = content.itemKey;
  if (itemKey !== null && Array.isArray(value)) {
    const seen = new Map();
    for (let i = 0; i < value.length; i++) {
      const entry = value[i];
      const entryLine = line(`/${i}`);
      const has =
        entry instanceof Map ? entry.has(itemKey) : _isPlainObject(entry) && itemKey in entry;
      if (!has) {
        findings.push(
          new SpecEmbeddedFinding(
            SpecEmbeddedFindingCode.EMBEDDED_DUPLICATE_KEY,
            `$[${i}]: the entry has no ${itemKey}`,
            entryLine,
          ),
        );
        continue;
      }
      const keyValue = _keyString(
        entry instanceof Map ? entry.get(itemKey) : (entry)[itemKey],
      );
      if (seen.has(keyValue)) {
        findings.push(
          new SpecEmbeddedFinding(
            SpecEmbeddedFindingCode.EMBEDDED_DUPLICATE_KEY,
            `${SpecEmbeddedContent.entryAddress(options.sectionId, keyValue)}: ` +
              `${itemKey} ${keyValue} repeats${_lines(seen.get(keyValue) ?? null, entryLine)}`,
            entryLine,
          ),
        );
      } else {
        seen.set(keyValue, entryLine);
      }
    }
  }

  const name = content.schema;
  if (name === null) {
    findings.push(
      new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_SCHEMA_NOT_FOUND, 'the member names no schema'),
    );
    return findings;
  }
  const resolver = options.resolver;
  const root = resolver.resolve(name);
  if (root === null) {
    findings.push(
      new SpecEmbeddedFinding(
        SpecEmbeddedFindingCode.EMBEDDED_SCHEMA_NOT_FOUND,
        `the schema ${name} is neither a readable path nor a known $id`,
      ),
    );
    return findings;
  }
  const checker = new SpecJsonSchemaChecker(resolver);
  const missing = checker.missingReference(root, name);
  if (missing !== null) {
    findings.push(new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_SCHEMA_NOT_FOUND, missing));
    return findings;
  }
  const result = checker.check(_asMaps(value), root, name);
  for (const u of result.unsupported) {
    findings.push(new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_SCHEMA_UNSUPPORTED, u.message));
  }
  for (const e of result.errors) {
    findings.push(
      new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_SCHEMA, `${e.path}: ${e.message}`, line(e.pointer)),
    );
  }
  return findings;
}

/** `value` with every plain object a `Map` (the checker reads `Map`s). */
function _asMaps(value) {
  if (Array.isArray(value)) return value.map(_asMaps);
  if (value instanceof Map) {
    return new Map(Array.from(value.entries()).map(([k, v]) => [k, _asMaps(v)]));
  }
  if (_isPlainObject(value)) {
    return new Map(Object.entries(value).map(([k, v]) => [k, _asMaps(v)]));
  }
  return value;
}

/** ` (lines A and B)` naming the lines of a repeated key, `?` for one not
 *  known; empty when neither is (a value written by {@link setEmbedded}). */
function _lines(first, second) {
  return first === null && second === null ? '' : ` (lines ${first ?? '?'} and ${second ?? '?'})`;
}

/** A value as Dart's string interpolation prints it. */
function _dartString(v) {
  if (v === null || v === undefined) return 'null';
  if (typeof v === 'string') return v;
  if (typeof v === 'boolean' || isJsonNumber(v)) {
    return reviewScalar(v);
  }
  if (Array.isArray(v)) return `[${v.map(_dartString).join(', ')}]`;
  if (v instanceof Map || _isPlainObject(v)) {
    return `{${_entries(v)
      .map(([k, x]) => `${k}: ${_dartString(x)}`)
      .join(', ')}}`;
  }
  return String(v);
}

/** An item key value as the address and the messages write it: a string as
 *  it is, any other value as canonical YAML. */
function _keyString(v) {
  return _dartString(v);
}

function _jsonTypeArticle(value) {
  if (value === null || value === undefined) return 'null';
  if (Array.isArray(value)) return 'a list';
  if (value instanceof Map || _isPlainObject(value)) return 'a map';
  if (typeof value === 'string') return 'a string';
  if (typeof value === 'boolean') return 'a boolean';
  if (isJsonNumber(value)) return 'a number';
  return 'a value';
}

/**
 * The findings of a stored embedded value `text` of the member `content` in
 * section `sectionId` (the instance tier, SOM §9 phase 11): `embeddedMissing`
 * for an empty value, and for rendition text ({@link isEmbeddedRenditionText})
 * whose content is not one fenced `yaml` block (else its block is checked,
 * lines counted in `text`); otherwise {@link checkEmbeddedYaml}, lines counted
 * in the YAML text.
 */
function checkEmbeddedStored(text, content, options) {
  if (text.trim() === '') {
    return [new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_MISSING, 'the member holds no value')];
  }
  if (isEmbeddedRenditionText(text)) {
    const block = findEmbeddedYamlBlock(text.split('\n'));
    if (block.problem !== null) {
      return [new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_MISSING, block.problem)];
    }
    return checkEmbeddedYaml(block.content, content, { ...options, firstLine: block.contentLine });
  }
  return checkEmbeddedYaml(text, content, options);
}

module.exports = {
  SpecEmbeddedFindingCode,
  SpecEmbeddedContent,
  SpecEmbeddedBlock,
  findEmbeddedYamlBlock,
  isEmbeddedRenditionText,
  embeddedYamlFence,
  embeddedTextOfRendition,
  SpecEmbeddedParse,
  parseEmbeddedYaml,
  toEmbeddedJson,
  SpecEmbeddedFinding,
  checkEmbeddedYaml,
  checkEmbeddedValue,
  checkEmbeddedStored,
};
