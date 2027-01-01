'use strict';

/**
 * Embedded sections (SOM §11.3 rule 7, SOM §12.3 rule 8): a member annotated
 * `@ContentType('Embedded', …)` holds a YAML value checked against a JSON
 * Schema — the release document's dependency changes (`DEPCH`, a list of
 * todos keyed by `id`) are one. A port of
 * `tom_som_dart_runtime/lib/src/spec_embedded.dart` (by way of the TypeScript
 * runtime's `spec_embedded.ts`); the conformance corpus `embedded_cases.json`
 * holds the runtimes to the same bytes.
 *
 * - **Stored as text.** A {@link SpecDocument} keeps the value as its YAML
 *   text in the content store, so `content(path)` answers the text and every
 *   text-level tool (review marks, diffs) keeps working; {@link embedded}
 *   answers the parsed value.
 * - **Written canonically.** {@link setEmbedded} writes a value as canonical
 *   YAML ({@link writeEmbeddedYaml}): the keys of a mapping in the order its
 *   schema declares them, two-space indent, block style only, strings quoted
 *   only where YAML needs it — so rewriting an unchanged value changes no
 *   byte. It refuses a value its schema does not accept and a stored block it
 *   cannot read.
 * - **Checked** as DocSpecs checks it ({@link checkEmbeddedYaml}), under the
 *   same finding names: `embeddedMissing`, `embeddedParse`, `embeddedSchema`,
 *   `embeddedDuplicateKey`, `embeddedSchemaNotFound`, the runtime's own
 *   `embeddedSchemaUnsupported`, and the warning `embeddedComments`.
 *
 * **The data model.** A value is JSON with ordered mappings: `null`, a
 * boolean, a string, a number (`number`; `bigint` past the safe integer
 * range; a {@link YamlFloat} for a whole float such as `1.0`), an array, or a
 * `Map<string, unknown>` — a `Map`, not a plain object, because JavaScript
 * moves an object's integer-like keys to the front and the key order is part
 * of the value as written. {@link toEmbeddedJson} also takes plain objects
 * (in their own key order).
 *
 * The value is read as DocSpecs reads it: YAML 1.2 with the core schema,
 * aliases expanded, a date kept as the string written, a map key that is not
 * a string a parse finding. Review marks inside a string are part of the
 * string and are checked as written.
 */

const { SomMetaKind } = require('./spec_meta');
const { SpecNodeKind, SpecReflection } = require('./spec_reflection');
// spec_document_yaml and spec_review_annotations require this module: read
// lazily, so whichever loads first finds the other complete.
const isPlainYamlScalar = (s) => require('./spec_document_yaml').isPlainYamlScalar(s);
const reviewScalar = (v) => require('./spec_document_yaml').reviewScalar(v);
const reviewMarks = (text) => require('./spec_review_annotations').reviewMarks(text);
const {
  SpecJsonSchemaChecker,
  SpecSchemaResolver,
  SpecSchemaView,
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

  constructor(init = {}) {
    this.mediaType = init.mediaType ?? null;
    this.schema = init.schema ?? null;
    this.shape = init.shape ?? 'value';
    this.itemKey = init.itemKey ?? null;
  }

  /** The definition of a model member annotated `@ContentType('Embedded',
   *  …)`; `null` for any other member. */
  static ofField(field) {
    if (field === null || field === undefined) return null;
    const annotation = field.annotation('ContentType');
    const type = field.contentType ?? annotation?.argument('type');
    if (type !== 'Embedded') return null;
    const arg = (name) => {
      const v = annotation?.argument(name);
      return typeof v === 'string' && v !== '' ? v : null;
    };
    return new SpecEmbeddedContent({
      mediaType: arg('mediaType'),
      schema: arg('schema'),
      shape: arg('shape') ?? 'value',
      itemKey: arg('itemKey'),
    });
  }

  /** The definition carried by a metadata node's content type; `null` unless
   *  it is embedded. */
  static ofMeta(meta) {
    if (meta === null || meta === undefined || !meta.isEmbedded) return null;
    return new SpecEmbeddedContent({
      mediaType: meta.mediaType,
      schema: meta.schema,
      shape: meta.shape ?? 'value',
      itemKey: meta.itemKey,
    });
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

/** The definition of the embedded member at `path` of a document of `model`;
 *  `null` when `path` is no embedded content leaf. */
function specEmbeddedContentAt(model, path) {
  const res = new SpecReflection(model).resolve(path);
  if (res === null || res.kind !== SpecNodeKind.CONTENT) return null;
  return SpecEmbeddedContent.ofField(res.field);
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
// Canonical writing
// ---------------------------------------------------------------------------

/**
 * The view of `content`'s schema the canonical writing orders keys by; `null`
 * when the content names no schema or it is not found (keys then keep their
 * given order).
 */
function embeddedSchemaView(content, resolver) {
  const name = content?.schema ?? null;
  if (name === null) return null;
  const found = resolver.resolve(name);
  return found === null ? null : SpecSchemaView.of(resolver, found, name);
}

function _isCollection(v) {
  return Array.isArray(v) || v instanceof Map || _isPlainObject(v);
}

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

/**
 * `value` (the data model) as canonical YAML text, without a final line
 * break (SOM §11.3 rule 7):
 *
 * - the keys of a mapping in the order `schema` declares its `properties`
 *   ({@link SpecSchemaView.propertyOrder}; a `$ref`'d schema's first), then
 *   the keys it does not name in their given order;
 * - block style, two-space indent: a nested mapping or list under its key
 *   indented by two, a list item `- ` with the rest of its lines indented by
 *   two (`- id: DEP-1` / `  title: …`, `- - a`); an empty list `[]`, an empty
 *   mapping `{}` — the only flow style written;
 * - `null`, `true` / `false`, an integer in decimal, a float as the review
 *   pass prints it ({@link reviewScalar});
 * - a string plain when {@link isPlainYamlScalar} allows it and the YAML 1.2
 *   core schema reads it as a string; a string with line breaks as a `|-`
 *   block when {@link isEmbeddedBlockString} allows it (verified by reading it
 *   back); every other string double-quoted ({@link embeddedDoubleQuoted}). A
 *   mapping key is written the same way, never as a block.
 */
function writeEmbeddedYaml(value, schema = null) {
  const lines = embeddedYamlLines(value, schema);
  if (_isCollection(value)) return lines.join('\n');
  return [lines[0], ...lines.slice(1).map(_indent)].join('\n');
}

/**
 * The canonical lines of `value` as a mapping value or list item lays them
 * out: the first line follows `key: ` or `- `; every further line is indented
 * by two by the caller (a block scalar's text lines come unindented). A
 * non-empty list or mapping starts on its own line under its key.
 */
function embeddedYamlLines(value, schema = null) {
  if (Array.isArray(value)) {
    if (value.length === 0) return ['[]'];
    const items = schema?.items ?? null;
    const out = [];
    for (const item of value) {
      const lines = embeddedYamlLines(item, items);
      out.push(`- ${lines[0]}`);
      out.push(...lines.slice(1).map(_indent));
    }
    return out;
  }
  if (value instanceof Map || _isPlainObject(value)) {
    const entries = _entries(value);
    if (entries.length === 0) return ['{}'];
    const byKey = new Map(entries);
    const order = schema?.propertyOrder ?? [];
    const keys = [
      ...order.filter((k) => byKey.has(k)),
      ...entries.map(([k]) => k).filter((k) => !order.includes(k)),
    ];
    const out = [];
    for (const key of keys) {
      const child = byKey.get(key);
      const lines = embeddedYamlLines(child, schema?.child(key) ?? null);
      const rendered = _keyText(key);
      const nonEmpty =
        (Array.isArray(child) && child.length > 0) ||
        ((child instanceof Map || _isPlainObject(child)) &&
          _entries(child).length > 0);
      if (nonEmpty) {
        out.push(`${rendered}:`);
        out.push(...lines.map(_indent));
      } else {
        out.push(`${rendered}: ${lines[0]}`);
        out.push(...lines.slice(1).map(_indent));
      }
    }
    return out;
  }
  return _scalarLines(value);
}

function _indent(line) {
  return line === '' ? '' : `  ${line}`;
}

function _keyText(key) {
  return _isPlainString(key) ? key : embeddedDoubleQuoted(key);
}

function _scalarLines(value) {
  if (value === null || value === undefined) return ['null'];
  if (typeof value === 'boolean' || isJsonNumber(value)) {
    return [reviewScalar(value)];
  }
  if (typeof value === 'string') {
    if (_isPlainString(value)) return [value];
    if (isEmbeddedBlockString(value)) {
      const lines = value.split('\n');
      if (_blockReadsBack(lines, value)) return ['|-', ...lines];
    }
    return [embeddedDoubleQuoted(value)];
  }
  throw new TypeError(`${String(value)}: not a JSON value`);
}

const _CORE_NULL = /^(~|null|Null|NULL)$/;
const _CORE_BOOL = /^(true|True|TRUE|false|False|FALSE)$/;
const _CORE_INT = /^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$/;
const _CORE_FLOAT =
  /^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))$/;

/** Whether `s` is written plain: {@link isPlainYamlScalar} allows it and the
 *  YAML 1.2 core schema reads it as a string (not `true`, `42`, `null`, …). */
function _isPlainString(s) {
  return (
    isPlainYamlScalar(s) &&
    !_CORE_NULL.test(s) &&
    !_CORE_BOOL.test(s) &&
    !_CORE_INT.test(s) &&
    !_CORE_FLOAT.test(s)
  );
}

/**
 * Whether the string `s` may be written as a `|-` block: it holds a line
 * break and does not end with one; it holds no control character but the
 * line break and tab (none below U+0020 otherwise, none from U+007F to
 * U+009F, no U+FEFF, U+2028, U+2029); its first non-empty line does not
 * start with a space; and no line is made of spaces and tabs alone.
 */
function isEmbeddedBlockString(s) {
  if (!s.includes('\n') || s.endsWith('\n')) return false;
  for (const ch of s) {
    const c = ch.codePointAt(0);
    if (c === 0x0a || c === 0x09) continue;
    if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c === 0xfeff || c === 0x2028 || c === 0x2029) {
      return false;
    }
  }
  const lines = s.split('\n');
  for (const line of lines) {
    if (line !== '' && line.trim() === '') return false;
  }
  const first = lines.find((l) => l !== '') ?? '';
  return !first.startsWith(' ');
}

function _blockReadsBack(lines, value) {
  try {
    const text = `_v: |-\n${lines.map(_indent).join('\n')}\n`;
    const parsed = parseYamlNode(text);
    if (parsed.kind !== 'map') return false;
    const entry = parsed.entries.find((e) => e.key.kind === 'scalar' && e.key.value === '_v');
    return entry !== undefined && entry.value.kind === 'scalar' && entry.value.value === value;
  } catch {
    return false;
  }
}

function _hex(c) {
  return `\\u${c.toString(16).padStart(4, '0')}`;
}

/**
 * `s` as a double-quoted YAML scalar: `"` and `\` escaped with a backslash;
 * line feed, tab, carriage return, backspace and form feed as `\n`, `\t`,
 * `\r`, `\b`, `\f`; every other character below U+0020, from U+007F to
 * U+009F, U+FEFF, U+2028, U+2029 and an unpaired surrogate as `\u` and four
 * lower-case hex digits; everything else as it is.
 */
function embeddedDoubleQuoted(s) {
  let b = '"';
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (c >= 0xd800 && c <= 0xdbff) {
      if (i + 1 < s.length) {
        const next = s.charCodeAt(i + 1);
        if (next >= 0xdc00 && next <= 0xdfff) {
          b += s[i] + s[i + 1];
          i++;
          continue;
        }
      }
      b += _hex(c);
      continue;
    }
    if (c >= 0xdc00 && c <= 0xdfff) {
      b += _hex(c);
      continue;
    }
    switch (c) {
      case 0x22:
        b += '\\"';
        break;
      case 0x5c:
        b += '\\\\';
        break;
      case 0x0a:
        b += '\\n';
        break;
      case 0x09:
        b += '\\t';
        break;
      case 0x0d:
        b += '\\r';
        break;
      case 0x08:
        b += '\\b';
        break;
      case 0x0c:
        b += '\\f';
        break;
      default:
        if (c < 0x20 || (c >= 0x7f && c <= 0x9f) || c === 0xfeff || c === 0x2028 || c === 0x2029) {
          b += _hex(c);
        } else {
          b += s[i];
        }
    }
  }
  return `${b}"`;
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
        entry instanceof Map ? entry.get(itemKey) : entry[itemKey],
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

// ---------------------------------------------------------------------------
// The API on SpecDocument
// ---------------------------------------------------------------------------

/** An embedded value that was not read or not written; nothing was changed. */
class SpecEmbeddedException extends Error {
  constructor(
    /** Why: `embeddedParse` (the stored text does not read), `embeddedMissing`
     *  (rendition text), `embeddedSchema`, `embeddedDuplicateKey` or
     *  `embeddedSchemaNotFound` (the value was not written). */
    code,
    /** The document path. */
    path,
    message,
    /** The findings behind it, in order. */
    findings = [],
  ) {
    super(message);
    this.code = code;
    this.path = path;
    this.findings = findings;
    this.name = 'SpecEmbeddedException';
  }

  toString() {
    return `SpecEmbeddedException(${this.code}) ${this.path}: ${this.message}`;
  }
}

/**
 * The section id an embedded value at `path` reports its entries under
 * (`DEPCH` in `DEPCH#DEP-3`): the stored id of the item it belongs to, else
 * the owner's section id, else the owner's path segment.
 */
function specEmbeddedSectionId(model, doc, path) {
  const slash = path.lastIndexOf('/');
  if (slash <= 0) return path;
  const owner = path.slice(0, slash);
  const stored = doc.itemSectionId(owner);
  if (stored !== null) return stored;
  const res = new SpecReflection(model).resolve(owner);
  return (
    res?.field?.sectionId ??
    res?.targetClass?.sectionId ??
    (res !== null && res.field === null ? res.root.sectionId : null) ??
    owner.slice(owner.lastIndexOf('/') + 1)
  );
}

/**
 * The parsed value at `path` (arrays, `Map`s, strings, numbers, booleans,
 * null); `null` when the path holds nothing. Throws a
 * {@link SpecEmbeddedException} — `embeddedParse`, or `embeddedMissing` for
 * rendition text — when the stored text does not read.
 */
function embedded(doc, path) {
  const text = doc.content(path);
  if (text === null || text === '') return null;
  if (isEmbeddedRenditionText(text)) {
    throw new SpecEmbeddedException(
      SpecEmbeddedFindingCode.EMBEDDED_MISSING,
      path,
      'the stored text is not YAML but a section body that is not one fenced yaml block',
    );
  }
  const parsed = parseEmbeddedYaml(text);
  if (!parsed.ok) {
    throw new SpecEmbeddedException(
      SpecEmbeddedFindingCode.EMBEDDED_PARSE,
      path,
      parsed.errors[0][0],
      parsed.errors.map(([m, l]) => new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_PARSE, m, l)),
    );
  }
  return parsed.value;
}

/**
 * Writes `value` (the data model, {@link toEmbeddedJson}) at the embedded
 * member `path` of a document of `model` as canonical YAML
 * ({@link writeEmbeddedYaml}, keys in its schema's order). Every runtime
 * writer of an embedded value goes through here.
 *
 * Refused with a {@link SpecEmbeddedException}, nothing written:
 * `embeddedParse` when the text stored there does not read (it is never
 * rewritten unread); `embeddedSchema`, `embeddedDuplicateKey` or
 * `embeddedSchemaNotFound` when `value` does not pass
 * {@link checkEmbeddedValue} (an unsupported keyword alone does not refuse
 * it). Throws an `Error` when `path` is no embedded member and a `TypeError`
 * when `value` is no JSON value. `schemas` finds the schema (default: the
 * bundled copies).
 */
function setEmbedded(doc, path, value, options) {
  const def = specEmbeddedContentAt(options.model, path);
  if (def === null) throw new Error(`${path}: is no embedded member`);
  const existing = doc.content(path);
  if (existing !== null && existing !== '') {
    const parsed = isEmbeddedRenditionText(existing) ? null : parseEmbeddedYaml(existing);
    if (parsed === null || !parsed.ok) {
      throw new SpecEmbeddedException(
        SpecEmbeddedFindingCode.EMBEDDED_PARSE,
        path,
        'the stored block does not parse; it is not overwritten',
        (parsed?.errors ?? []).map(
          ([m, l]) => new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_PARSE, m, l),
        ),
      );
    }
  }
  const json = toEmbeddedJson(value);
  const resolver = options.schemas ?? new SpecSchemaResolver();
  const refusing = checkEmbeddedValue(json, def, {
    resolver,
    sectionId: specEmbeddedSectionId(options.model, doc, path),
  }).filter((f) => f.code !== SpecEmbeddedFindingCode.EMBEDDED_SCHEMA_UNSUPPORTED);
  if (refusing.length > 0) {
    throw new SpecEmbeddedException(refusing[0].code, path, refusing[0].message, refusing);
  }
  doc.setContent(path, writeEmbeddedYaml(json, embeddedSchemaView(def, resolver)));
}

/**
 * The entry of the list at the embedded member `path` whose item key value is
 * `key` (the `DEPCH#DEP-3` address); `null` when none has it. Throws an
 * `Error` when the member has no item key, and what {@link embedded} throws.
 */
function embeddedEntry(doc, path, key, options) {
  const itemKey = specEmbeddedContentAt(options.model, path)?.itemKey ?? null;
  if (itemKey === null) throw new Error(`${path}: is no embedded list with a key`);
  const value = embedded(doc, path);
  if (!Array.isArray(value)) return null;
  for (const entry of value) {
    if (entry instanceof Map && entry.has(itemKey) && _keyString(entry.get(itemKey)) === key) {
      return entry;
    }
  }
  return null;
}

/**
 * @internal The data-model value of a node of the full YAML reader (an alias
 * is its anchored node). Throws a `TypeError` for a map key that is not a
 * string, as {@link toEmbeddedJson} does.
 */
function embeddedValueOfYamlNode(node) {
  if (node.kind === 'map') {
    const out = new Map();
    for (const { key, value } of node.entries) {
      const k = key.kind === 'scalar' ? key.value : null;
      if (typeof k !== 'string') throw new TypeError('a map key is not a string');
      out.set(k, embeddedValueOfYamlNode(value));
    }
    return out;
  }
  if (node.kind === 'seq') return node.items.map(embeddedValueOfYamlNode);
  return node.value;
}

// ---------------------------------------------------------------------------
// Every writer through the canonical writing
// ---------------------------------------------------------------------------

/**
 * The embedded members of a document's model, bound to the document
 * ({@link SpecDocument.embeddedBinding}) so that every write of one goes
 * through the canonical writing: `doc.embeddedBinding = new
 * SpecEmbeddedBinding(model)`.
 */
class SpecEmbeddedBinding {
  _defs = new Map();

  /** Binds `model`'s embedded members; `options.schemas` defaults to the
   *  bundled copies. */
  constructor(model, options = {}) {
    this.model = model;
    this.tree = null;
    this.schemas = options.schemas ?? new SpecSchemaResolver();
  }

  /**
   * Binds the embedded members of the root `tree` describes — what a typed
   * facade holds. {@link SpecDocument.fromYaml} binds a document this way
   * when its tree has an embedded member.
   */
  static ofTree(tree, options = {}) {
    const b = Object.create(SpecEmbeddedBinding.prototype);
    Object.assign(b, {
      model: null,
      tree,
      schemas: options.schemas ?? new SpecSchemaResolver(),
      _defs: new Map(),
    });
    return b;
  }

  /** Whether `tree` holds an embedded member anywhere. */
  static treeHasEmbedded(tree) {
    const walk = (n) => {
      if (n.contentType?.isEmbedded ?? false) return true;
      for (const c of n.children) {
        if (!c.recursive && walk(c)) return true;
      }
      const e = n.elementNode;
      return e !== null && e !== undefined && walk(e);
    };
    return walk(tree.root);
  }

  /** The definition of the embedded member at `path`; `null` for any other
   *  path. */
  contentAt(path) {
    if (this._defs.has(path)) return this._defs.get(path) ?? null;
    let def;
    if (this.model !== null) {
      def = specEmbeddedContentAt(this.model, path);
    } else {
      const node = this.tree.byPath(path);
      def =
        node === null || node.kind !== SomMetaKind.CONTENT
          ? null
          : SpecEmbeddedContent.ofMeta(node.contentType);
    }
    this._defs.set(path, def);
    return def;
  }

  /** The section id the entries of the member at `path` are addressed under
   *  ({@link specEmbeddedSectionId}). */
  sectionIdAt(doc, path) {
    if (this.model !== null) return specEmbeddedSectionId(this.model, doc, path);
    const slash = path.lastIndexOf('/');
    if (slash <= 0) return path;
    const owner = path.slice(0, slash);
    const node = this.tree.byPath(owner);
    return (
      doc.itemSectionId(owner) ??
      node?.sectionId ??
      node?.classSectionId ??
      owner.slice(owner.lastIndexOf('/') + 1)
    );
  }

  /**
   * The canonical text of `text` written at the embedded member `path` of
   * `doc`, checked as {@link setEmbedded} checks a value. Throws a
   * {@link SpecEmbeddedException}: `embeddedParse` when `text` is not YAML
   * (rendition text, a parse error) or a review mark in it stands outside a
   * text value (the canonical writing would not keep it as written,
   * {@link embeddedCanonicalText}); `embeddedSchema`, `embeddedDuplicateKey`
   * or `embeddedSchemaNotFound` when the value does not pass.
   */
  canonical(doc, path, text) {
    const def = this.contentAt(path);
    if (def === null) return text;
    const parsed = _readOrThrow(path, text);
    const refusing = checkEmbeddedValue(parsed.value, def, {
      resolver: this.schemas,
      sectionId: this.sectionIdAt(doc, path),
      lineOf: (pointer) => parsed.lineOf(pointer),
    }).filter((f) => f.code !== SpecEmbeddedFindingCode.EMBEDDED_SCHEMA_UNSUPPORTED);
    if (refusing.length > 0) {
      throw new SpecEmbeddedException(refusing[0].code, path, refusing[0].message, refusing);
    }
    const out = writeEmbeddedYaml(parsed.value, embeddedSchemaView(def, this.schemas));
    if (!_sameMarks(text, out)) {
      throw new SpecEmbeddedException(
        SpecEmbeddedFindingCode.EMBEDDED_PARSE,
        path,
        'a review mark stands outside a text value of the YAML; the value ' +
          'cannot be written canonically',
      );
    }
    return out;
  }
}

function _readOrThrow(path, text) {
  if (isEmbeddedRenditionText(text)) {
    throw new SpecEmbeddedException(
      SpecEmbeddedFindingCode.EMBEDDED_PARSE,
      path,
      'the value is a section body, not YAML',
    );
  }
  const parsed = parseEmbeddedYaml(text);
  if (!parsed.ok) {
    throw new SpecEmbeddedException(
      SpecEmbeddedFindingCode.EMBEDDED_PARSE,
      path,
      parsed.errors[0][0],
      parsed.errors.map(([m, l]) => new SpecEmbeddedFinding(SpecEmbeddedFindingCode.EMBEDDED_PARSE, m, l)),
    );
  }
  return parsed;
}

/** Whether `a` and `b` hold the same review marks, markup for markup. */
function _sameMarks(a, b) {
  if (!a.includes('{') && !b.includes('{')) return true;
  const ma = reviewMarks(a).map((m) => m.markup);
  const mb = reviewMarks(b).map((m) => m.markup);
  return ma.length === mb.length && ma.every((m, i) => m === mb[i]);
}

/**
 * The canonical text of `text` at `path` of a document of `model`, for the
 * writers that carry a value over as it is (a rename of an id, a merge of
 * review copies, a strip of the notation): the canonical writing
 * ({@link writeEmbeddedYaml}, keys in the schema's order) when `path` is an
 * embedded member, `text` reads as YAML and every review mark in it stays as
 * written; `null` otherwise — the text is then kept as written and the
 * validators report it. The schema is not checked here.
 */
function embeddedCanonicalText(model, path, text, options = {}) {
  const def = specEmbeddedContentAt(model, path);
  if (def === null || text === '' || isEmbeddedRenditionText(text)) return null;
  const parsed = parseEmbeddedYaml(text);
  if (!parsed.ok) return null;
  const out = writeEmbeddedYaml(
    parsed.value,
    embeddedSchemaView(def, options.schemas ?? new SpecSchemaResolver()),
  );
  return _sameMarks(text, out) ? out : null;
}

module.exports = {
  SpecEmbeddedFindingCode,
  SpecEmbeddedContent,
  specEmbeddedContentAt,
  SpecEmbeddedBlock,
  findEmbeddedYamlBlock,
  isEmbeddedRenditionText,
  embeddedYamlFence,
  embeddedTextOfRendition,
  SpecEmbeddedParse,
  parseEmbeddedYaml,
  toEmbeddedJson,
  embeddedSchemaView,
  writeEmbeddedYaml,
  embeddedYamlLines,
  isEmbeddedBlockString,
  embeddedDoubleQuoted,
  SpecEmbeddedFinding,
  checkEmbeddedYaml,
  checkEmbeddedValue,
  checkEmbeddedStored,
  SpecEmbeddedException,
  specEmbeddedSectionId,
  embedded,
  setEmbedded,
  embeddedEntry,
  embeddedValueOfYamlNode,
  SpecEmbeddedBinding,
  embeddedCanonicalText,
};
