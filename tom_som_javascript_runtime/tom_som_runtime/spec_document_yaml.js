'use strict';

/**
 * Generic YAML codec for the native `*.tomspecs.yaml` document format —
 * **hierarchical format v2** (SOM §12); a faithful port of
 * `tom_som_dart_runtime/lib/src/spec_document_yaml.dart` (and
 * `spec_document_yaml.py`).
 *
 * One nested YAML tree whose indentation mirrors the document structure: every
 * model node becomes a mapping key (`<section-id> <member-name>`, SOM §12.2),
 * sections nest their children, list items appear under their container keyed
 * by their stored section id (or an anonymous positional `<member>-<n>` key), a
 * node's own body text uses the literal key `content`, a node's **stored
 * headline** (YRD3) uses the literal key `headline`, a node's stored
 * `codeSpec` the literal key `codeSpec`, its stored **units** (SOM §11.2, the
 * comma-joined generation-unit ids) the literal key `units` right after
 * `codeSpec`, and form fields use their bare field names. A `@Form` node's mapping carries its own preamble
 * text — the free text before the first field (SOM §11.4 rule 7) — under the
 * same literal `content` key, so a form section stores its body exactly as
 * every other section does. A scalar-valued node (content/scalar/enum leaf or
 * scalar list item) that carries a stored headline, codeSpec and/or units is
 * emitted as a `{headline?: …, codeSpec?: …, units?: …, content?: …}` mapping. The former flat two-level path-map format
 * (`document: {content: {"A/b": …}}`) is **retired**; readers reject
 * `version: 1` files with a clear error (no compatibility path).
 *
 * Text values are written as literal block scalars (`|2-`), with the SOM §12.4
 * escaping rules: the emitter is **self-verifying** (it re-parses each scalar
 * it produces via the hand-rolled {@link yaml} — the runtime ships no external
 * YAML library — and falls back to a double-quoted JSON-escaped flow scalar
 * when the parse differs). Text is written as stored: runs of empty lines are
 * kept, so a value round-trips exactly.
 * Non-text values (`int`/`double`/`bool`, enum member names) are plain scalars
 * when they self-verify (SOM §12.5).
 *
 * Both {@link encode} and {@link decode} walk the {@link SomMetaTree} of the
 * document root: the file carries **no paths** — the runtime reconstructs them
 * by matching keys against the metadata tree, and a key that matches nothing
 * at its position is a structured load error
 * ({@link SpecYamlFormatException}; no silent skips). Symmetrically,
 * {@link encode} throws when the document holds values the tree cannot place
 * (nothing is silently dropped).
 *
 * The optional `review:` pass is carried by the runtime uninterpreted, read and written back ({@link decode}
 * returns it as a raw map for the editor to interpret). Its plain scalars are
 * typed by the YAML 1.2 core schema (SOM §12.5, review scalars): ints are a
 * `Number` (a `BigInt` beyond `Number.isSafeInteger`), floats a `Number` — or a
 * {@link YamlFloat} when whole, so `3.0` stays apart from `3` — and
 * {@link reviewScalar} writes each back in its canonical form.
 */

const yaml = require('./yaml');
const { YamlFloat, floatText } = yaml;
const { SpecDocument, _remapUnder } = require('./spec_document');
const { SomFormMeta, SomMetaKind } = require('./spec_meta');
const { specPathJoin } = require('./spec_paths');
const { SpecNodeKind, SpecReflection } = require('./spec_reflection');
const { SpecSchemaResolver } = require('./spec_json_schema');

// spec_embedded requires this module: read lazily, so whichever loads first
// finds the other complete.
const _embedded = () => require('./spec_embedded');
const SpecEmbeddedContent = {
  ofMeta: (meta) => _embedded().SpecEmbeddedContent.ofMeta(meta),
};
const embeddedSchemaView = (c, r) => _embedded().embeddedSchemaView(c, r);
const embeddedValueOfYamlNode = (n) => _embedded().embeddedValueOfYamlNode(n);
const embeddedYamlLines = (v, s) => _embedded().embeddedYamlLines(v, s);
const isEmbeddedRenditionText = (t) => _embedded().isEmbeddedRenditionText(t);
const parseEmbeddedYaml = (t) => _embedded().parseEmbeddedYaml(t);
const writeEmbeddedYaml = (v, s) => _embedded().writeEmbeddedYaml(v, s);

/**
 * The on-disk format version (independent of the model-version stamp).
 * Version 2 is the hierarchical tree format; version-1 flat files are rejected
 * on read.
 */
const FORMAT_VERSION = 2;

/**
 * A structural error in a `*.tomspecs.yaml` file: wrong/unsupported format
 * version, a key that does not match the metadata tree at its position, a
 * malformed value shape, or (on encode) document values the tree cannot place.
 */
class SpecYamlFormatException extends Error {
  constructor(message) {
    super(message);
    this.name = 'SpecYamlFormatException';
    /** What went wrong, naming the offending path/key where applicable. */
    this.message = message;
  }

  toString() {
    return `SpecYamlFormatException: ${this.message}`;
  }
}

/**
 * The decoded passes of a `*.tomspecs.yaml` file: the `document:` pass as a
 * populated {@link SpecDocument}, the `review:` pass as a raw map (the runtime carries it
 * uninterpreted and writes it back), and the optional authoring model-version stamp.
 */
class SpecYamlContents {
  constructor(document, review = null, modelVersion = null) {
    /** The `document:` pass, loaded into a live document (its
     *  {@link SpecDocument#modelVersion} is already set from the file
     *  stamp). */
    this.document = document;
    /** The `review:` pass exactly as parsed: `null` when the file has no
     *  `review:` key, an empty object for an explicit `review: {}`. Passing
     *  it straight back to {@link encode} reproduces the file either way
     *  (SOM §12.1). The runtime does not interpret it; the editor maps it
     *  onto its own review entries. */
    this.review = review;
    /** The authoring object-model version (`major.minor`) this document was
     *  last written against, or `null` for an unstamped/hand-written file.
     *  Distinct from {@link FORMAT_VERSION} (the on-disk format version). */
    this.modelVersion = modelVersion;
  }
}

// --- Shared scalar machinery (public for the review-pass writer) ---------

/**
 * The mapping key a metadata node writes (SOM §12.2): its effective section id,
 * one space, then the exact member name (class name on the document root);
 * just the name when the node carries no id.
 *
 * The id is the field-level {@link SomMetaNode#sectionId} when present; for a
 * section/complex node whose field carries none, the target **class**'s id
 * ({@link SomMetaNode#classSectionId}) — the id its generated schema type is keyed
 * by. This mirrors the markdown codec's heading rule exactly. Content, scalar,
 * enum, form and list keys keep only their field-level id (no class fallback),
 * and the path {@link SomMetaNode#segment} is unaffected in every case.
 */
function nodeKey(node) {
  const name = node.memberName !== null && node.memberName !== undefined
    ? node.memberName
    : node.className;
  let id = node.sectionId;
  if ((id === null || id === undefined) &&
      (node.kind === SomMetaKind.SECTION || node.kind === SomMetaKind.COMPLEX)) {
    id = node.classSectionId;
  }
  return id === null || id === undefined ? name : `${id} ${name}`;
}

/**
 * A safely-quoted mapping key. JSON strings are valid YAML flow scalars, so
 * this both quotes and escapes any path/field name unambiguously.
 */
function yamlKey(key) {
  return JSON.stringify(key);
}

const _PLAIN_KEY_PATTERN = /^[A-Za-z0-9_][A-Za-z0-9_. -]*[A-Za-z0-9_.\-]$|^[A-Za-z0-9_]$/;

/**
 * A plain key when the key is YAML-safe by construction (section ids, member
 * names, `<id> <name>` pairs), else a JSON-quoted one.
 */
function plainKey(key) {
  return _PLAIN_KEY_PATTERN.test(key) ? key : yamlKey(key);
}

const _BLANK_RUNS = /\n{3,}/g;

/**
 * Collapses runs of two or more consecutive empty lines to a single empty
 * line. A helper for callers that want that normalisation; the codec itself
 * writes text as stored (SOM §12.4), so a value round-trips exactly.
 */
function dedupEmptyLines(value) {
  return value.replace(_BLANK_RUNS, '\n\n');
}

/**
 * The Dart-`toString`-compatible string of a parsed YAML scalar
 * (`true`/`false` for booleans, matching the document's string-typed stores).
 */
function _parsedScalarStr(v) {
  if (typeof v === 'boolean') {
    return v ? 'true' : 'false';
  }
  return String(v);
}

function _trailingNewlines(value) {
  let n = 0;
  let i = value.length;
  while (i > 0 && value.charAt(i - 1) === '\n') {
    n++;
    i--;
  }
  return n;
}

/**
 * Builds a literal block scalar (`|2<chomp>`) with body at relative indent 2,
 * or `null` when chomping can't reproduce the value's trailing newlines (two
 * or more) — those fall back to JSON quoting.
 */
function _literalBlock(value) {
  const trailing = _trailingNewlines(value);
  let chomp;
  let core;
  if (trailing === 0) {
    chomp = '-';
    core = value;
  } else if (trailing === 1) {
    chomp = '';
    core = value.slice(0, value.length - 1);
  } else {
    return null;
  }
  const parts = [`|2${chomp}`];
  for (const line of core.split('\n')) {
    parts.push('\n');
    if (line !== '') {
      parts.push(`  ${line}`);
    }
  }
  return parts.join('');
}

function _isMapping(v) {
  return v !== null && v !== undefined && typeof v === 'object' && !Array.isArray(v);
}

/**
 * Whether re-parsing `_v: <block>` yields exactly `value` (the emitter's
 * correctness guard).
 */
function _roundTrips(block, value) {
  try {
    const parsed = yaml.parse(`_v: ${block}\n`);
    return _isMapping(parsed) && parsed['_v'] === value;
  } catch (e) {
    return false;
  }
}

/**
 * The scalar representation of `value`: a literal block at relative indent 2
 * when that round-trips, else a JSON-quoted scalar.
 */
function _scalar(value) {
  const block = _literalBlock(value);
  if (block !== null && _roundTrips(block, value)) {
    return block;
  }
  return JSON.stringify(value);
}

/** The indicators a plain scalar may not start with (`-` is handled apart). */
const _PLAIN_INDICATORS = '?:,[]{}#&*!|>\'"%@`';

const _YAML11_WORDS = /^(y|Y|yes|Yes|YES|n|N|no|No|NO|on|On|ON|off|Off|OFF)$/;
const _YAML11_SEXAGESIMAL_INT = /^[-+]?[1-9][0-9_]*(:[0-5]?[0-9])+$/;
const _YAML11_SEXAGESIMAL_FLOAT = /^[-+]?[0-9][0-9_]*(:[0-5]?[0-9])+\.[0-9_]*$/;
const _CORE_NULL = /^(~|null|Null|NULL)$/;
const _CORE_BOOL = /^(true|True|TRUE|false|False|FALSE)$/;
const _CORE_INT = /^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$/;
const _CORE_FLOAT =
  /^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))$/;
const _CANONICAL_INT = /^-?(0|[1-9][0-9]{0,14})$/;
const _CANONICAL_FLOAT = /^-?(0|[1-9][0-9]*)\.([0-9]+)$/;

/**
 * Whether `value` may be written as a plain one-line YAML scalar (SOM §12.5):
 * a strict YAML 1.2 parser reads `_v: <value>` (and `- <value>`) back as
 * exactly `value`, and a YAML 1.1 parser does too. The rule, every part
 * needed by some reader:
 *
 * - not empty, no line break, no control character (below U+0020, U+007F to
 *   U+009F, U+FEFF, U+2028, U+2029), no space or tab at either end;
 * - not starting with an indicator — `?` `:` `,` `[` `]` `{` `}` `#` `&` `*`
 *   `!` `|` `>` `'` `"` `%` `@` `` ` `` — nor with `-` followed by a space or
 *   alone, nor with `---` or `...`;
 * - no `: `, no ` #`, not ending with `:`;
 * - not a YAML 1.1-only boolean word or sexagesimal number;
 * - a value the YAML 1.2 core schema reads as null, a bool or a number only
 *   in a form every runtime prints back the same: `true`, `false`, a decimal
 *   integer of up to 15 digits (not `-0`), or a decimal fraction with up to 15
 *   significant digits, no trailing zero (but `x.0`), no exponent and not
 *   below 0.000001 (`-0.0` excluded).
 *
 * Mirrors the Dart reference rule (`isPlainYamlScalar`) exactly.
 */
function isPlainYamlScalar(value) {
  if (value === '') {
    return false;
  }
  for (const ch of value) {
    const c = ch.codePointAt(0);
    if (
      c < 0x20 ||
      (c >= 0x7f && c <= 0x9f) ||
      c === 0xfeff ||
      c === 0x2028 ||
      c === 0x2029
    ) {
      return false;
    }
  }
  const first = value[0];
  const last = value[value.length - 1];
  if (first === ' ' || last === ' ') {
    return false;
  }
  if (value.startsWith('---') || value.startsWith('...')) {
    return false;
  }
  if (first === '-') {
    if (value.length === 1 || value[1] === ' ') {
      return false;
    }
  } else if (_PLAIN_INDICATORS.includes(first)) {
    return false;
  }
  if (value.includes(': ') || value.includes(' #') || last === ':') {
    return false;
  }
  if (
    _YAML11_WORDS.test(value) ||
    _YAML11_SEXAGESIMAL_INT.test(value) ||
    _YAML11_SEXAGESIMAL_FLOAT.test(value)
  ) {
    return false;
  }
  if (
    _CORE_NULL.test(value) ||
    _CORE_BOOL.test(value) ||
    _CORE_INT.test(value) ||
    _CORE_FLOAT.test(value)
  ) {
    return _isCanonicalCoreScalar(value);
  }
  return true;
}

/**
 * Whether a value the YAML 1.2 core schema types (null, bool, number) is in a
 * form every runtime prints back identically (see `isPlainYamlScalar`).
 */
function _isCanonicalCoreScalar(value) {
  if (value === 'true' || value === 'false') {
    return true;
  }
  if (value === '-0' || value === '-0.0') {
    return false;
  }
  if (_CANONICAL_INT.test(value)) {
    return true;
  }
  const m = _CANONICAL_FLOAT.exec(value);
  if (m === null) {
    return false;
  }
  const whole = m[1];
  const fraction = m[2];
  if (fraction.length > 1 && fraction.endsWith('0')) {
    return false;
  }
  if (whole === '0') {
    if (fraction === '0') {
      return true;
    }
    const significant = fraction.replace(/^0+/, '');
    const leadingZeros = fraction.length - significant.length;
    return leadingZeros <= 5 && significant.length <= 15;
  }
  const digits = whole.length + (fraction === '0' ? 0 : fraction.length);
  return digits <= 15;
}

/**
 * A plain one-line scalar for a non-text value (int/double/bool/enum member
 * name, scalar list item; SOM §12.5) when `isPlainYamlScalar` allows it;
 * `null` otherwise. The decision is the rule itself, never a re-parse with
 * this port's own reader, so every runtime writes the same bytes and every
 * plain scalar it writes is one a strict YAML 1.2 parser reads back as exactly
 * `value`.
 */
function _plainScalar(value) {
  return isPlainYamlScalar(value) ? value : null;
}

/** A minimal stand-in for Dart's `StringBuffer` (writeln semantics). */
class _Buffer {
  constructor() {
    this._parts = [];
  }

  writeln(text = '') {
    this._parts.push(text);
    this._parts.push('\n');
  }

  write(text) {
    this._parts.push(text);
  }

  toString() {
    return this._parts.join('');
  }
}

function _writeRendered(b, keyIndent, renderedKey, repr) {
  const pad = ' '.repeat(keyIndent);
  const lines = repr.split('\n');
  b.writeln(`${pad}${renderedKey}: ${lines[0]}`);
  for (let i = 1; i < lines.length; i++) {
    if (lines[i] === '') {
      b.writeln('');
    } else {
      b.writeln(`${pad}${lines[i]}`);
    }
  }
}

/**
 * Writes `<indent><key>: <scalar>` where the scalar is a self-verified block
 * scalar (or a JSON-quoted fallback). Block body lines, which the builder
 * emits at a relative indent of 2, are re-indented past `keyIndent`.
 */
function writeScalar(b, keyIndent, key, value) {
  _writeRendered(b, keyIndent, yamlKey(key), _scalar(value));
}

/**
 * Writes the file header comment + `version:` line, and the optional
 * `modelVersion:` stamp when `modelVersion` is non-empty.
 */
function writeHeader(b, modelVersion = null) {
  b.writeln('# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.');
  b.writeln(`version: ${FORMAT_VERSION}`);
  if (modelVersion) {
    b.writeln(`modelVersion: ${JSON.stringify(modelVersion)}`);
  }
}

// --- Encode -------------------------------------------------------------------

function _isNumericOrBool(typeName) {
  return (
    typeName === 'int' ||
    typeName === 'double' ||
    typeName === 'num' ||
    typeName === 'bool'
  );
}

/**
 * Serializes `document` to a header + `version:` (+ `modelVersion:`) +
 * hierarchical `document:` pass, walking `tree` (the metadata tree of the
 * document's root).
 *
 * Sibling order is the tree's child order (`@SerializationOrder`), list items
 * follow their stored sequence; emission is sparse (only populated subtrees
 * appear). Throws {@link SpecYamlFormatException} when the document holds
 * values `tree` cannot place — nothing is silently dropped.
 *
 * @param {import('./spec_document').SpecDocument} document
 * @param {import('./spec_meta').SomMetaTree} tree
 * `review` is written back as the `review:` pass when given — typically the
 * raw map {@link decode} returned, so that a load followed by a save keeps a
 * reviewed document's review state. The runtime does not interpret it
 * ({@link writeReviewPass}); without it the file carries no `review:` pass.
 *
 * An embedded member (SOM §12.3 rule 8) is written as the YAML list or
 * mapping itself, canonically (`embeddedYamlLines`, keys in the order of the
 * schema `options.schemas` finds — by default the bundled copies); stored
 * text that does not parse as YAML cannot be written as structure and throws
 * {@link SpecYamlFormatException}.
 *
 * @param {string|null} [modelVersion]
 * @param {Object|null} [review]
 * @param {{schemas?: import('./spec_json_schema').SpecSchemaResolver|null}} [options]
 * @returns {string}
 */
function encode(document, tree, modelVersion = null, review = null, options = {}) {
  const b = new _Buffer();
  writeHeader(b, modelVersion);
  new _Encoder(document, tree, options.schemas ?? null).writeDocumentPass(b);
  if (review !== null && review !== undefined) writeReviewPass(b, review);
  return b.toString();
}

/**
 * Writes `review` as the `review:` pass, passed through without
 * interpretation: entries sorted by path (JSON-quoted keys), each entry's
 * fields sorted by name. Sorting, rather than keeping the map's order, is what
 * makes the output the same in every port, and it keeps decode followed by
 * encode byte-identical. Booleans and numbers are written plain in their
 * canonical form ({@link reviewScalar}, SOM §12.5); identifier-like strings
 * that are not YAML words are written plain; any other string as a
 * self-verified block scalar
 * ({@link writeScalar}); a nested map one level deeper; a list as a JSON flow
 * sequence. An empty map writes `review: {}`.
 *
 * @param {{writeln: function(string=): void}} b
 * @param {Object} review
 */
function writeReviewPass(b, review) {
  const keys = Object.keys(review).map((k) => `${k}`).sort();
  if (keys.length === 0) {
    b.writeln('review: {}');
    return;
  }
  b.writeln('review:');
  for (const key of keys) {
    _writeReviewValue(b, 2, yamlKey(key), review[key]);
  }
}

function _writeReviewValue(b, indent, renderedKey, value) {
  const pad = ' '.repeat(indent);
  if (_isReviewScalar(value)) {
    b.writeln(`${pad}${renderedKey}: ${reviewScalar(value)}`);
  } else if (_isMapping(value)) {
    const fields = Object.keys(value).map((k) => `${k}`).sort();
    if (fields.length === 0) {
      b.writeln(`${pad}${renderedKey}: {}`);
      return;
    }
    b.writeln(`${pad}${renderedKey}:`);
    for (const field of fields) {
      _writeReviewValue(b, indent + 2, plainKey(field), value[field]);
    }
  } else if (value === null || value === undefined) {
    b.writeln(`${pad}${renderedKey}: null`);
  } else if (Array.isArray(value)) {
    b.writeln(`${pad}${renderedKey}: ${JSON.stringify(value)}`);
  } else if (
    _REVIEW_TOKEN_PATTERN.test(`${value}`) &&
    !_YAML_WORDS.has(`${value}`.toLowerCase())
  ) {
    b.writeln(`${pad}${renderedKey}: ${value}`);
  } else {
    _writeRendered(b, indent, renderedKey, _scalar(`${value}`));
  }
}

function _isReviewScalar(value) {
  return (
    typeof value === 'boolean' ||
    typeof value === 'number' ||
    typeof value === 'bigint' ||
    value instanceof YamlFloat
  );
}

/**
 * A decoded bool or number as the review-pass writer prints it (SOM §12.5,
 * review scalars): the form that reads back as the same value. `true`/`false`;
 * a `BigInt` or a safe-integer `Number` as a decimal int; any other `Number`
 * and a {@link YamlFloat} as a float ({@link floatText}: `.nan`, `.inf`,
 * `-.inf`, otherwise `Number.prototype.toString` with `.0` appended to a
 * whole fixed-notation value — `3.0`, `-0.0`, `1e+300`, `1e-7`).
 *
 * @param {boolean|number|bigint|YamlFloat} value
 * @returns {string}
 */
function reviewScalar(value) {
  if (typeof value === 'boolean') return value ? 'true' : 'false';
  if (typeof value === 'bigint') return value.toString();
  if (value instanceof YamlFloat) return floatText(value.value);
  if (Number.isSafeInteger(value) && !Object.is(value, -0)) return String(value);
  return floatText(value);
}

const _REVIEW_TOKEN_PATTERN = /^[A-Za-z_][A-Za-z0-9_]*$/;

/** Words a YAML parser (1.1 or 1.2) reads as something other than a string. */
const _YAML_WORDS = new Set(['true', 'false', 'null', 'yes', 'no', 'on', 'off', 'y', 'n']);

/**
 * The review paths in `review` that no longer resolve against `document`:
 * paths the model cannot resolve, and paths running through a list item the
 * document does not hold (an item that was removed). Sorted. Reports only —
 * it never edits `review` — so a consumer that removed a list item can tell
 * its user which review entries it left behind.
 *
 * @param {import('./spec_model').SpecModel} model
 * @param {SpecDocument} document
 * @param {Object} review
 * @returns {string[]}
 */
function staleReviewPaths(model, document, review) {
  const refl = new SpecReflection(model);
  const isStale = (path) => {
    const segments = path.split('/');
    for (let i = 1; i <= segments.length; i++) {
      const prefix = segments.slice(0, i).join('/');
      const res = refl.resolve(prefix);
      if (res === null || res === undefined) return true;
      if (
        res.kind === SpecNodeKind.LIST_ITEM_COMPLEX ||
        res.kind === SpecNodeKind.LIST_ITEM_SCALAR
      ) {
        const listPath = prefix.substring(0, prefix.lastIndexOf('-'));
        if (!document.listItems(listPath).includes(prefix)) return true;
      }
    }
    return false;
  };
  return Object.keys(review)
    .map((k) => `${k}`)
    .filter(isStale)
    .sort();
}

/**
 * `review` with every path `renamed` (old item path → new, as
 * {@link SpecDocument.moveListItem} returns it) re-keyed — the entry for an
 * item and every entry under it. Entries under no renamed path are kept as
 * they are. A new plain object; `review` is not changed. `renamed` may be a
 * `Map` or a plain object.
 *
 * @param {Object} review
 * @param {Map<string, string>|Object<string, string>} renamed
 * @returns {Object}
 */
function rekeyReview(review, renamed) {
  const moves = renamed instanceof Map ? renamed : new Map(Object.entries(renamed));
  const out = {};
  for (const key of Object.keys(review)) {
    out[_remapUnder(`${key}`, moves)] = review[key];
  }
  return out;
}

/**
 * The review-pass helpers under the Dart reference's class name
 * (`SpecDocumentYaml.staleReviewPaths` / `SpecDocumentYaml.rekeyReview`), so a
 * consumer ported from Dart finds them where it expects. The module-level
 * functions are the same implementations.
 */
class SpecDocumentYaml {
  /** See {@link staleReviewPaths}. */
  static staleReviewPaths(model, document, review) {
    return staleReviewPaths(model, document, review);
  }

  /** See {@link rekeyReview}. */
  static rekeyReview(review, renamed) {
    return rekeyReview(review, renamed);
  }

  /** See {@link reviewScalar}. */
  static reviewScalar(value) {
    return reviewScalar(value);
  }
}

/**
 * One encode run: walks the metadata tree, consuming values from snapshots of
 * the document's stores so anything left unconsumed at the end is a structured
 * error (nothing is silently dropped).
 */
class _Encoder {
  _content = new Map();
  _forms = new Map();
  _headlines = new Map();
  _codeSpecs = new Map();
  _units = new Map();
  _changes = new Map();
  _schemasMade = null;

  constructor(doc, tree, schemas = null) {
    this.doc = doc;
    this.tree = tree;
    this._schemasGiven = schemas;
    for (const p of doc.contentPaths) {
      const v = doc.content(p);
      this._content.set(p, v !== null ? v : '');
    }
    for (const p of doc.formPaths) {
      const fields = new Map();
      for (const f of doc.formFieldNames(p)) {
        const v = doc.formField(p, f);
        fields.set(f, v !== null ? v : '');
      }
      this._forms.set(p, fields);
    }
    this._lists = new Set(doc.listPaths);
    for (const p of doc.headlinePaths) {
      const h = doc.headline(p);
      this._headlines.set(p, h !== null ? h : '');
    }
    for (const p of doc.codeSpecPaths) {
      const cs = doc.codeSpec(p);
      this._codeSpecs.set(p, cs !== null ? cs : '');
    }
    for (const p of doc.unitsPaths) {
      const u = doc.units(p);
      this._units.set(p, u !== null ? u : '');
    }
    for (const p of doc.changesPaths) {
      this._changes.set(p, doc.changes(p) ?? []);
    }
  }

  /** The heading change ids at `path`, consumed; `null` when none. */
  _takeChanges(path) {
    const v = this._changes.get(path);
    if (v === undefined) return null;
    this._changes.delete(path);
    return v;
  }

  writeDocumentPass(b) {
    const root = this.tree.root;
    const body = this._mappingBody(root, root.segment, 4);
    this._assertNothingLeft();
    if (body === '') {
      // The root key is the only record of which document root the file is,
      // so an empty document keeps it, with an empty body (SOM §12.3 rule 4).
      b.writeln('document:');
      b.writeln(`  ${plainKey(nodeKey(root))}: {}`);
      return;
    }
    b.writeln('document:');
    b.writeln(`  ${plainKey(nodeKey(root))}:`);
    b.write(body);
  }

  /**
   * Renders the mapping body of `node` at `path` (root, a collapsed
   * section/complex field, or a list item's element), one line per populated
   * entry at `indent`. Empty when nothing under the node is populated.
   */
  _mappingBody(node, path, indent) {
    const b = new _Buffer();

    // The node's own stored headline — the literal `headline` key YRD3.
    if (this._headlines.has(path)) {
      const ownHeadline = this._headlines.get(path);
      this._headlines.delete(path);
      if (node.children.some((c) => nodeKey(c) === 'headline')) {
        throw new SpecYamlFormatException(
          `cannot emit the stored headline at \`${path}\`: a child of ` +
            `${node.debugName} also serializes as key \`headline\``,
        );
      }
      this._writeText(b, indent, 'headline', ownHeadline);
    }

    // The node's own codeSpec mapping — the literal `codeSpec` key
    // (codespecs_mapping.md §9.2).
    if (this._codeSpecs.has(path)) {
      const ownCodeSpec = this._codeSpecs.get(path);
      this._codeSpecs.delete(path);
      if (node.children.some((c) => nodeKey(c) === 'codeSpec')) {
        throw new SpecYamlFormatException(
          `cannot emit the stored codeSpec at \`${path}\`: a child of ` +
            `${node.debugName} also serializes as key \`codeSpec\``,
        );
      }
      this._writeText(b, indent, 'codeSpec', ownCodeSpec);
    }

    // The node's own generation units — the literal `units` key, right after
    // `codeSpec` (SOM §12.3 rule 6).
    if (this._units.has(path)) {
      const ownUnits = this._units.get(path);
      this._units.delete(path);
      if (node.children.some((c) => nodeKey(c) === 'units')) {
        throw new SpecYamlFormatException(
          `cannot emit the stored units at \`${path}\`: a child of ` +
            `${node.debugName} also serializes as key \`units\``,
        );
      }
      this._writeText(b, indent, 'units', ownUnits);
    }

    // The node's own heading change ids — the literal `changes` key, a YAML
    // list right after `units` (SOM §12.3 rule 6).
    const ownChanges = this._takeChanges(path);
    if (ownChanges !== null) {
      if (node.children.some((c) => nodeKey(c) === 'changes')) {
        throw new SpecYamlFormatException(
          `cannot emit the stored changes at \`${path}\`: a child of ` +
            `${node.debugName} also serializes as key \`changes\``,
        );
      }
      this._writeChanges(b, indent, ownChanges);
    }

    // The node's own body text — the literal `content` key (SOM §12.2).
    if (this._content.has(path)) {
      const own = this._content.get(path);
      this._content.delete(path);
      if (node.children.some((c) => nodeKey(c) === 'content')) {
        throw new SpecYamlFormatException(
          `cannot emit body text at \`${path}\`: a child of ` +
            `${node.debugName} also serializes as key \`content\``,
        );
      }
      this._writeText(b, indent, 'content', own);
    }

    for (const child of node.children) {
      const childPath = specPathJoin(path, child.segment);
      const key = nodeKey(child);
      if (child.kind === SomMetaKind.CONTENT) {
        const hasV = this._content.has(childPath);
        const v = hasV ? this._content.get(childPath) : null;
        this._content.delete(childPath);
        const hasH = this._headlines.has(childPath);
        const h = hasH ? this._headlines.get(childPath) : null;
        this._headlines.delete(childPath);
        const hasCs = this._codeSpecs.has(childPath);
        const cs = hasCs ? this._codeSpecs.get(childPath) : null;
        this._codeSpecs.delete(childPath);
        const hasU = this._units.has(childPath);
        const u = hasU ? this._units.get(childPath) : null;
        this._units.delete(childPath);
        const ch = this._takeChanges(childPath);
        const embedded = SpecEmbeddedContent.ofMeta(child.contentType);
        if (embedded !== null) {
          this._writeEmbeddedNode(b, indent, key, h, cs, u, ch, v, embedded, childPath);
        } else if (hasH || hasCs || hasU || ch !== null) {
          this._writeScalarWithMeta(b, indent, key, h, cs, u, ch, v, true);
        } else if (hasV) {
          this._writeText(b, indent, key, v);
        }
      } else if (
        child.kind === SomMetaKind.SCALAR ||
        child.kind === SomMetaKind.ENUM_VALUE
      ) {
        const hasV = this._content.has(childPath);
        const v = hasV ? this._content.get(childPath) : null;
        this._content.delete(childPath);
        const hasH = this._headlines.has(childPath);
        const h = hasH ? this._headlines.get(childPath) : null;
        this._headlines.delete(childPath);
        const hasCs = this._codeSpecs.has(childPath);
        const cs = hasCs ? this._codeSpecs.get(childPath) : null;
        this._codeSpecs.delete(childPath);
        const hasU = this._units.has(childPath);
        const u = hasU ? this._units.get(childPath) : null;
        this._units.delete(childPath);
        const ch = this._takeChanges(childPath);
        if (hasH || hasCs || hasU || ch !== null) {
          this._writeScalarWithMeta(b, indent, key, h, cs, u, ch, v, false);
        } else if (hasV) {
          this._writeValue(b, indent, key, v);
        }
      } else if (child.kind === SomMetaKind.FORM) {
        this._writeForm(b, indent, key, child, childPath);
      } else if (
        child.kind === SomMetaKind.SECTION ||
        child.kind === SomMetaKind.COMPLEX
      ) {
        const sub = this._mappingBody(child, childPath, indent + 2);
        if (sub !== '') {
          b.writeln(`${' '.repeat(indent)}${plainKey(key)}:`);
          b.write(sub);
        }
      } else if (child.kind === SomMetaKind.LIST) {
        this._writeList(b, indent, key, child, childPath);
      }
    }
    return b.toString();
  }

  get _schemas() {
    this._schemasMade ??= this._schemasGiven ?? new SpecSchemaResolver();
    return this._schemasMade;
  }

  /**
   * Emits an embedded member (SOM §12.3 rule 8): its value as YAML structure
   * under `key`, or — with a stored headline, codeSpec and/or units — under
   * the literal `content` key of the extended mapping.
   */
  _writeEmbeddedNode(
    b,
    indent,
    key,
    headline,
    codeSpec,
    units,
    changes,
    value,
    content,
    path,
  ) {
    if (headline === null && codeSpec === null && units === null && changes === null) {
      if (value !== null) this._writeEmbedded(b, indent, key, value, content, path);
      return;
    }
    b.writeln(`${' '.repeat(indent)}${plainKey(key)}:`);
    if (headline !== null) this._writeText(b, indent + 2, 'headline', headline);
    if (codeSpec !== null) this._writeText(b, indent + 2, 'codeSpec', codeSpec);
    if (units !== null) this._writeText(b, indent + 2, 'units', units);
    if (changes !== null) this._writeChanges(b, indent + 2, changes);
    if (value !== null) this._writeEmbedded(b, indent + 2, 'content', value, content, path);
  }

  _writeEmbedded(
    b,
    indent,
    key,
    text,
    content,
    path,
  ) {
    const parsed = isEmbeddedRenditionText(text) ? null : parseEmbeddedYaml(text);
    if (parsed === null || !parsed.ok) {
      throw new SpecYamlFormatException(
        `the embedded value at \`${path}\` does not parse as YAML` +
          (parsed === null
            ? ' (it is a section body, not one fenced yaml block)'
            : `: ${parsed.errors[0][0]}`) +
          '; it cannot be written as YAML structure',
      );
    }
    const value = parsed.value;
    const lines = embeddedYamlLines(value, embeddedSchemaView(content, this._schemas));
    const pad = ' '.repeat(indent);
    const rendered = plainKey(key);
    const indented = (line) => (line === '' ? '' : `${pad}  ${line}`);
    const nonEmpty =
      (Array.isArray(value) && value.length > 0) || (value instanceof Map && value.size > 0);
    if (nonEmpty) {
      b.writeln(`${pad}${rendered}:`);
      for (const line of lines) b.writeln(indented(line));
    } else {
      b.writeln(`${pad}${rendered}: ${lines[0]}`);
      for (const line of lines.slice(1)) b.writeln(indented(line));
    }
  }

  /**
   * Emits a scalar-valued node (content/scalar/enum leaf or scalar list item)
   * that carries a stored headline, a codeSpec mapping and/or units as a
   * `{headline?: …, codeSpec?: …, units?: …, content?: …}` mapping (YRD3 +
   * codespecs_mapping.md §9.2 + SOM §12.3 rule 6). At least one of
   * `headline`/`codeSpec`/`units` is non-null at every call site.
   */
  _writeScalarWithMeta(
    b,
    indent,
    key,
    headline,
    codeSpec,
    units,
    changes,
    value,
    text,
  ) {
    b.writeln(`${' '.repeat(indent)}${plainKey(key)}:`);
    if (headline !== null && headline !== undefined) {
      this._writeText(b, indent + 2, 'headline', headline);
    }
    if (codeSpec !== null && codeSpec !== undefined) {
      this._writeText(b, indent + 2, 'codeSpec', codeSpec);
    }
    if (units !== null && units !== undefined) {
      this._writeText(b, indent + 2, 'units', units);
    }
    if (changes !== null) this._writeChanges(b, indent + 2, changes);
    if (value !== null && value !== undefined) {
      if (text) {
        this._writeText(b, indent + 2, 'content', value);
      } else {
        this._writeValue(b, indent + 2, 'content', value);
      }
    }
  }

  _writeForm(
    b,
    indent,
    key,
    node,
    path,
  ) {
    const fields = this._forms.get(path) || new Map();
    this._forms.delete(path);
    const hasHeadline = this._headlines.has(path);
    const headline = hasHeadline ? this._headlines.get(path) : null;
    this._headlines.delete(path);
    const hasCodeSpec = this._codeSpecs.has(path);
    const codeSpec = hasCodeSpec ? this._codeSpecs.get(path) : null;
    this._codeSpecs.delete(path);
    const hasUnits = this._units.has(path);
    const units = hasUnits ? this._units.get(path) : null;
    this._units.delete(path);
    const changes = this._takeChanges(path);
    // The form's preamble — the free text before its first field (SOM §11.4
    // rule 7, the DocSpecs `${text[]}` region) — rides in the same mapping
    // under the literal `content` key, exactly as a section's body does.
    const hasContent = this._content.has(path);
    const content = hasContent ? this._content.get(path) : null;
    this._content.delete(path);
    if (
      fields.size === 0 &&
      !hasHeadline &&
      !hasCodeSpec &&
      !hasUnits &&
      changes === null &&
      !hasContent
    ) {
      return;
    }
    const meta = node.form !== null && node.form !== undefined
      ? node.form
      : new SomFormMeta([]);
    for (const name of fields.keys()) {
      const field = meta.fieldNamed(name);
      if (field === null) {
        throw new SpecYamlFormatException(
          `form \`${path}\` holds a field \`${name}\` unknown to the model`,
        );
      }
    }
    if (hasHeadline && meta.fieldNamed('headline') !== null) {
      throw new SpecYamlFormatException(
        `cannot emit the stored headline at \`${path}\`: the form declares a ` +
          'field literally named `headline`',
      );
    }
    if (hasCodeSpec && meta.fieldNamed('codeSpec') !== null) {
      throw new SpecYamlFormatException(
        `cannot emit the stored codeSpec at \`${path}\`: the form declares a ` +
          'field literally named `codeSpec`',
      );
    }
    if (hasUnits && meta.fieldNamed('units') !== null) {
      throw new SpecYamlFormatException(
        `cannot emit the stored units at \`${path}\`: the form declares a ` +
          'field literally named `units`',
      );
    }
    if (changes !== null && meta.fieldNamed('changes') !== null) {
      throw new SpecYamlFormatException(
        `cannot emit the stored changes at \`${path}\`: the form declares a ` +
          'field literally named `changes`',
      );
    }
    if (hasContent && meta.fieldNamed('content') !== null) {
      throw new SpecYamlFormatException(
        `cannot emit the preamble content at \`${path}\`: the form declares a ` +
          'field literally named `content`',
      );
    }
    b.writeln(`${' '.repeat(indent)}${plainKey(key)}:`);
    if (hasHeadline) {
      this._writeText(b, indent + 2, 'headline', headline);
    }
    if (hasCodeSpec) {
      this._writeText(b, indent + 2, 'codeSpec', codeSpec);
    }
    if (hasUnits) {
      this._writeText(b, indent + 2, 'units', units);
    }
    if (changes !== null) this._writeChanges(b, indent + 2, changes);
    if (hasContent) {
      this._writeText(b, indent + 2, 'content', content);
    }
    for (const f of meta.fields) {
      if (!fields.has(f.name)) {
        continue;
      }
      const v = fields.get(f.name);
      if (_isNumericOrBool(f.typeName)) {
        this._writeValue(b, indent + 2, f.name, v);
      } else {
        this._writeText(b, indent + 2, f.name, v);
      }
    }
  }

  _writeList(
    b,
    indent,
    key,
    node,
    path,
  ) {
    this._lists.delete(path);
    const hasHeadline = this._headlines.has(path);
    const headline = hasHeadline ? this._headlines.get(path) : null;
    this._headlines.delete(path);
    const hasCodeSpec = this._codeSpecs.has(path);
    const codeSpec = hasCodeSpec ? this._codeSpecs.get(path) : null;
    this._codeSpecs.delete(path);
    const hasUnits = this._units.has(path);
    const units = hasUnits ? this._units.get(path) : null;
    this._units.delete(path);
    const changes = this._takeChanges(path);
    const items = this.doc.listItems(path);
    if (items.length === 0 && !hasHeadline && !hasCodeSpec && !hasUnits && changes === null) {
      return;
    }
    b.writeln(`${' '.repeat(indent)}${plainKey(key)}:`);
    if (hasHeadline) {
      this._writeText(b, indent + 2, 'headline', headline);
    }
    if (hasCodeSpec) {
      this._writeText(b, indent + 2, 'codeSpec', codeSpec);
    }
    if (hasUnits) {
      this._writeText(b, indent + 2, 'units', units);
    }
    if (changes !== null) this._writeChanges(b, indent + 2, changes);
    const used = new Set(['headline', 'codeSpec', 'units', 'changes']);
    let pos = 0;
    for (const itemPath of items) {
      pos += 1;
      const storedId = this.doc.itemSectionId(itemPath);
      let itemKey = storedId !== null ? storedId : `${node.memberName}-${pos}`;
      if (storedId !== null) {
        if (used.has(itemKey)) {
          throw new SpecYamlFormatException(
            `duplicate list item key \`${itemKey}\` at \`${path}\``,
          );
        }
        used.add(itemKey);
      } else {
        let bump = pos;
        while (used.has(itemKey)) {
          bump += 1;
          itemKey = `${node.memberName}-${bump}`;
        }
        used.add(itemKey);
      }
      const element = node.elementNode;
      if (element === null || element === undefined) {
        // Scalar list: the item is a direct value — unless it carries a stored
        // headline, codeSpec and/or units, in which case it becomes a
        // `{headline?: …, codeSpec?: …, units?: …, content: …}` mapping (YRD3 +
        // codespecs_mapping.md §9.2 + SOM §12.3 rule 6).
        const hasV = this._content.has(itemPath);
        const v = hasV ? this._content.get(itemPath) : null;
        this._content.delete(itemPath);
        const hasIh = this._headlines.has(itemPath);
        const ih = hasIh ? this._headlines.get(itemPath) : null;
        this._headlines.delete(itemPath);
        const hasIcs = this._codeSpecs.has(itemPath);
        const ics = hasIcs ? this._codeSpecs.get(itemPath) : null;
        this._codeSpecs.delete(itemPath);
        const hasIu = this._units.has(itemPath);
        const iu = hasIu ? this._units.get(itemPath) : null;
        this._units.delete(itemPath);
        const ich = this._takeChanges(itemPath);
        if (hasIh || hasIcs || hasIu || ich !== null) {
          this._writeScalarWithMeta(
            b, indent + 2, itemKey, ih, ics, iu, ich, v, false,
          );
        } else {
          this._writeValue(b, indent + 2, itemKey, hasV ? v : '');
        }
      } else {
        const sub = this._mappingBody(element, itemPath, indent + 4);
        if (sub === '') {
          b.writeln(`${' '.repeat(indent + 2)}${plainKey(itemKey)}: {}`);
        } else {
          b.writeln(`${' '.repeat(indent + 2)}${plainKey(itemKey)}:`);
          b.write(sub);
        }
      }
    }
  }

  /**
   * The heading change ids as the literal `changes` key: a block YAML list,
   * one item per line, each a plain scalar when it self-verifies, else
   * JSON-quoted (SOM §12.3 rule 6).
   */
  _writeChanges(b, indent, items) {
    b.writeln(`${' '.repeat(indent)}changes:`);
    for (const item of items) {
      b.writeln(`${' '.repeat(indent + 2)}- ${_plainScalar(item) ?? JSON.stringify(item)}`);
    }
  }

  /**
   * Text value as stored: a self-verified block scalar (or the JSON-quoted
   * fallback).
   */
  _writeText(b, indent, key, value) {
    _writeRendered(b, indent, plainKey(key), _scalar(value));
  }

  /** Non-text value (SOM §12.5): plain when it self-verifies, else the text path. */
  _writeValue(b, indent, key, value) {
    const plain = _plainScalar(value);
    if (plain !== null) {
      b.writeln(`${' '.repeat(indent)}${plainKey(key)}: ${plain}`);
    } else {
      this._writeText(b, indent, key, value);
    }
  }

  _assertNothingLeft() {
    const leftovers = [
      ...Array.from(this._content.keys()).map((p) => `content at \`${p}\``),
      ...Array.from(this._forms.keys()).map((p) => `form values at \`${p}\``),
      ...Array.from(this._lists).map((p) => `list items at \`${p}\``),
      ...Array.from(this._headlines.keys()).map((p) => `headline at \`${p}\``),
      ...Array.from(this._codeSpecs.keys()).map((p) => `codeSpec at \`${p}\``),
      ...Array.from(this._units.keys()).map((p) => `units at \`${p}\``),
      ...Array.from(this._changes.keys()).map((p) => `changes at \`${p}\``),
    ].sort();
    if (leftovers.length > 0) {
      throw new SpecYamlFormatException(
        'document holds values the metadata tree cannot place: ' +
          leftovers.join('; '),
      );
    }
  }
}

// --- Decode -------------------------------------------------------------------

/**
 * Parses a `*.tomspecs.yaml` file into its passes, matching every `document:`
 * key against `tree`.
 *
 * Throws {@link SpecYamlFormatException} for a missing/unsupported `version:`
 * (version 1 is rejected explicitly — the flat format has no compatibility
 * path), for any key the metadata tree cannot place, and for malformed value
 * shapes. A missing/empty `document:` pass decodes as an empty document.
 *
 * An embedded member's node (SOM §12.3 rule 8) is read as its value and
 * stored as its canonical YAML text, keys in the order of the schema
 * `options.schemas` finds (by default the bundled copies).
 *
 * @param {string} yamlText
 * @param {import('./spec_meta').SomMetaTree} tree
 * @param {{schemas?: import('./spec_json_schema').SpecSchemaResolver|null}} [options]
 * @returns {SpecYamlContents}
 */
function decode(yamlText, tree, options = {}) {
  const root = yamlText.trim() === '' ? null : yaml.parse(yamlText);
  if (!_isMapping(root)) {
    throw new SpecYamlFormatException(
      'not a *.tomspecs.yaml mapping (expected version/document keys)',
    );
  }
  const version = root['version'];
  if (
    version === null ||
    version === undefined ||
    _parsedScalarStr(version) !== String(FORMAT_VERSION)
  ) {
    if (version === null || version === undefined) {
      throw new SpecYamlFormatException(
        `missing \`version:\` (expected version: ${FORMAT_VERSION})`,
      );
    }
    if (_parsedScalarStr(version) === '1') {
      throw new SpecYamlFormatException(
        'format version 1 (flat path-map) is no longer supported; ' +
          're-save the document in the hierarchical v2 format',
      );
    }
    throw new SpecYamlFormatException(
      `unsupported format version \`${version}\` (expected ${FORMAT_VERSION})`,
    );
  }

  const stampRaw = root['modelVersion'];
  const stamp =
    stampRaw !== null &&
    stampRaw !== undefined &&
    _parsedScalarStr(stampRaw) !== ''
      ? _parsedScalarStr(stampRaw)
      : null;
  // The `review:` pass is re-read with its plain scalars typed by the YAML 1.2
  // core schema (SOM §12.5) and its JSON flow lists as arrays; the document
  // pass keeps the untyped strings its stores expect.
  let rev = root['review'];
  if (_isMapping(rev) && Object.keys(rev).length > 0) {
    rev = yaml.parse(yamlText, { typed: true })['review'];
  }

  const document = new SpecDocument();
  document.modelVersion = stamp;
  const docPass = root['document'];
  if (docPass !== null && docPass !== undefined && !_isMapping(docPass)) {
    throw new SpecYamlFormatException('`document:` must be a mapping');
  }
  if (_isMapping(docPass) && Object.keys(docPass).length > 0) {
    const rootKey = nodeKey(tree.root);
    const keys = Object.keys(docPass);
    if (keys.length !== 1 || String(keys[0]) !== rootKey) {
      const found = keys.map((k) => `\`${k}\``).join(', ');
      throw new SpecYamlFormatException(
        `expected the single document root key \`${rootKey}\`, found: ${found}`,
      );
    }
    const body = docPass[keys[0]];
    if (body !== null && body !== undefined) {
      if (!_isMapping(body)) {
        throw new SpecYamlFormatException(
          `root \`${rootKey}\` must hold a mapping, not a scalar`,
        );
      }
      // An embedded member's node is any YAML (flow collections, anchors,
      // quoted and folded scalars), which the codec's own reader does not
      // cover: a document whose tree has one is also read by the full reader,
      // walked beside the first.
      const decoder = new _Decoder(document, tree, options.schemas ?? null);
      let full = null;
      if (_hasEmbedded(tree.root, new Set())) {
        try {
          const whole = yaml.parseYamlNode(yamlText);
          full = _Decoder._fullChild(_Decoder._fullChild(whole, 'document'), keys[0]);
        } catch (e) {
          decoder.fullError = e instanceof Error ? e.message : String(e);
        }
      }
      decoder.loadMapping(tree.root, tree.root.segment, body, full);
    }
  }

  // An absent key stays null so encode writes no pass; a present one —
  // `review: {}`, or a bare `review:` — is a pass, and is written back.
  const review = _isMapping(rev)
    ? rev
    : Object.prototype.hasOwnProperty.call(root, 'review')
      ? {}
      : null;
  return new SpecYamlContents(document, review, stamp);
}

/** Whether the metadata tree under `node` holds an embedded member. */
function _hasEmbedded(node, seen) {
  if (seen.has(node)) return false;
  seen.add(node);
  if (node.contentType !== null && node.contentType !== undefined && node.contentType.isEmbedded) {
    return true;
  }
  for (const c of node.children) if (_hasEmbedded(c, seen)) return true;
  const element = node.elementNode;
  return element !== null && element !== undefined && _hasEmbedded(element, seen);
}

/**
 * One decode run: walks a parsed YAML mapping alongside the metadata tree and
 * populates `doc`. Any key that matches nothing at its position throws.
 */
class _Decoder {
  /** Why the full reader did not read the document, when it did not. */
  fullError = null;
  _schemasMade = null;

  constructor(doc, tree, schemas = null) {
    this.doc = doc;
    this.tree = tree;
    this._schemasGiven = schemas;
  }

  get _schemas() {
    this._schemasMade ??= this._schemasGiven ?? new SpecSchemaResolver();
    return this._schemasMade;
  }

  /** The full reader's node under `key` of the mapping node `full`. */
  static _fullChild(full, key) {
    if (full === null || full.kind !== 'map') return null;
    for (const e of full.entries) {
      if (e.key.kind === 'scalar' && _parsedScalarStr(e.key.value) === key) return e.value;
    }
    return null;
  }

  loadMapping(node, path, body, full = null) {
    for (const [rawKey, value] of Object.entries(body)) {
      const key = String(rawKey);
      const child = _Decoder._childByKey(node, key);
      if (child !== null) {
        this._loadChild(
          child,
          specPathJoin(path, child.segment),
          key,
          value,
          _Decoder._fullChild(full, key),
        );
        continue;
      }
      if (key === 'content') {
        this.doc.setContent(path, _Decoder._scalarOf(value, `${path}/content`));
        continue;
      }
      if (key === 'headline') {
        this.doc.setHeadline(
          path,
          _Decoder._scalarOf(value, `${path} (headline)`),
        );
        continue;
      }
      if (key === 'codeSpec') {
        this.doc.setCodeSpec(
          path,
          _Decoder._scalarOf(value, `${path} (codeSpec)`),
        );
        continue;
      }
      if (key === 'units') {
        this.doc.setUnits(path, _Decoder._scalarOf(value, `${path} (units)`));
        continue;
      }
      if (key === 'changes') {
        this.doc.setChanges(path, _Decoder._changesOf(value, path));
        continue;
      }
      const expected = _Decoder._expectedKeys(node).join(', ');
      throw new SpecYamlFormatException(
        `key \`${key}\` under \`${path}\` matches no member of ` +
          `${node.debugName} (expected one of: ${expected})`,
      );
    }
  }

  static _childByKey(node, key) {
    return node.children.find((c) => nodeKey(c) === key) || null;
  }

  static _expectedKeys(node) {
    return node.children
      .map((c) => `\`${nodeKey(c)}\``)
      .concat(['`content`', '`headline`', '`codeSpec`', '`units`', '`changes`']);
  }

  _loadChild(
    child,
    path,
    key,
    value,
    full = null,
  ) {
    const embedded =
      child.kind === SomMetaKind.CONTENT ? SpecEmbeddedContent.ofMeta(child.contentType) : null;
    if (embedded !== null) {
      this._loadEmbedded(embedded, path, key, value, full);
    } else if (
      child.kind === SomMetaKind.CONTENT ||
      child.kind === SomMetaKind.SCALAR ||
      child.kind === SomMetaKind.ENUM_VALUE
    ) {
      // A populated mapping is a headline-/codeSpec-extended scalar node (YRD3
      // + codespecs_mapping.md §9.2): `{headline?: …, codeSpec?: …, content:
      // …}`. An empty mapping is the hand-rolled parser's spelling of a bare
      // `key:` and stays the empty scalar.
      if (_isMapping(value) && Object.keys(value).length > 0) {
        this._loadScalarWithMeta(path, key, value);
      } else {
        this.doc.setContent(path, _Decoder._scalarOf(value, path));
      }
    } else if (child.kind === SomMetaKind.FORM) {
      if (!_isMapping(value)) {
        throw new SpecYamlFormatException(
          `form \`${key}\` at \`${path}\` must hold a field mapping`,
        );
      }
      const meta = child.form !== null && child.form !== undefined
        ? child.form
        : new SomFormMeta([]);
      for (const [f, v] of Object.entries(value)) {
        const name = String(f);
        const field = meta.fieldNamed(name);
        if (field === null) {
          if (name === 'headline') {
            this.doc.setHeadline(
              path,
              _Decoder._scalarOf(v, `${path} (headline)`),
            );
            continue;
          }
          if (name === 'codeSpec') {
            this.doc.setCodeSpec(
              path,
              _Decoder._scalarOf(v, `${path} (codeSpec)`),
            );
            continue;
          }
          if (name === 'units') {
            this.doc.setUnits(path, _Decoder._scalarOf(v, `${path} (units)`));
            continue;
          }
          if (name === 'changes') {
            this.doc.setChanges(path, _Decoder._changesOf(v, path));
            continue;
          }
          if (name === 'content') {
            // The form's preamble (SOM §11.4 rule 7 / §12.2).
            this.doc.setContent(path, _Decoder._scalarOf(v, `${path}/content`));
            continue;
          }
          throw new SpecYamlFormatException(
            `form \`${path}\` has no field \`${name}\` in the model`,
          );
        }
        this.doc.setFormField(path, name, _Decoder._scalarOf(v, `${path}.${name}`));
      }
    } else if (
      child.kind === SomMetaKind.SECTION ||
      child.kind === SomMetaKind.COMPLEX
    ) {
      if (value === null || value === undefined) {
        return;
      }
      if (!_isMapping(value)) {
        throw new SpecYamlFormatException(
          `section \`${key}\` at \`${path}\` must hold a mapping, not a scalar`,
        );
      }
      this.loadMapping(child, path, value, full);
    } else if (child.kind === SomMetaKind.LIST) {
      if (value === null || value === undefined) {
        return;
      }
      if (!_isMapping(value)) {
        throw new SpecYamlFormatException(
          `list \`${key}\` at \`${path}\` must hold an item mapping`,
        );
      }
      this._loadList(child, path, value, full);
    }
  }

  /**
   * Loads an embedded member (SOM §12.3 rule 8): the node is the value. A
   * mapping holding `content` and at least one of `headline`, `codeSpec`,
   * `units`, and no other key, is the extended form of a member that carries
   * them; its `content` is the value. The value is stored as its canonical
   * YAML text ({@link writeEmbeddedYaml}, keys in its schema's order).
   */
  _loadEmbedded(
    content,
    path,
    key,
    value,
    full,
  ) {
    if (this.fullError !== null) {
      throw new SpecYamlFormatException(
        `embedded value \`${key}\` at \`${path}\`: the document does not read as YAML: ${this.fullError}`,
      );
    }
    if (full === null) {
      throw new SpecYamlFormatException(
        `embedded value \`${key}\` at \`${path}\`: its node was not found`,
      );
    }
    const reserved = new Set(['headline', 'codeSpec', 'units', 'changes', 'content']);
    let node = full;
    if (
      full.kind === 'map' &&
      full.entries.every((e) => e.key.kind === 'scalar' && reserved.has(String(e.key.value))) &&
      full.entries.some((e) => e.key.kind === 'scalar' && e.key.value === 'content') &&
      full.entries.some((e) => e.key.kind === 'scalar' && e.key.value !== 'content')
    ) {
      for (const e of full.entries) {
        const k = String(e.key.value);
        const v = _isMapping(value) ? value[k] : undefined;
        if (k === 'headline') {
          this.doc.setHeadline(path, _Decoder._scalarOf(v, `${path} (headline)`));
        } else if (k === 'codeSpec') {
          this.doc.setCodeSpec(path, _Decoder._scalarOf(v, `${path} (codeSpec)`));
        } else if (k === 'units') {
          this.doc.setUnits(path, _Decoder._scalarOf(v, `${path} (units)`));
        } else if (k === 'changes') {
          this.doc.setChanges(path, _Decoder._changesOf(v, path));
        } else {
          node = e.value;
        }
      }
    }
    let json;
    try {
      json = embeddedValueOfYamlNode(node);
    } catch (e) {
      throw new SpecYamlFormatException(
        `embedded value \`${key}\` at \`${path}\`: ${e instanceof Error ? e.message : String(e)}`,
      );
    }
    this.doc.setContent(path, writeEmbeddedYaml(json, embeddedSchemaView(content, this._schemas)));
  }

  _loadList(node, path, items, full = null) {
    const member = node.memberName !== null && node.memberName !== undefined
      ? node.memberName
      : '';
    const anonymous = new RegExp(
      '^' + member.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '-[0-9]+$',
    );
    for (const [rawKey, value] of Object.entries(items)) {
      const key = String(rawKey);
      if (key === 'headline') {
        // The list container's own stored headline (YRD3), not an item.
        this.doc.setHeadline(
          path,
          _Decoder._scalarOf(value, `${path} (headline)`),
        );
        continue;
      }
      if (key === 'codeSpec') {
        // The list container's own codeSpec mapping (codespecs_mapping.md
        // §9.2), not an item.
        this.doc.setCodeSpec(
          path,
          _Decoder._scalarOf(value, `${path} (codeSpec)`),
        );
        continue;
      }
      if (key === 'units') {
        // The list container's own generation units (SOM §11.2), not an item.
        this.doc.setUnits(path, _Decoder._scalarOf(value, `${path} (units)`));
        continue;
      }
      if (key === 'changes') {
        // The list container's own heading change ids (SOM §11.2).
        this.doc.setChanges(path, _Decoder._changesOf(value, path));
        continue;
      }
      const itemPath = this.doc.addListItem(
        path,
        anonymous.test(key) ? null : key,
      );
      const element = node.elementNode;
      if (element === null || element === undefined) {
        // Scalar list item: the value is the item itself — or a `{headline?: …,
        // codeSpec?: …, content: …}` mapping when it carries a stored headline
        // and/or codeSpec (YRD3 + codespecs_mapping.md §9.2). The hand-rolled
        // parser cannot distinguish a bare `key:` (null) from `key: {}`, so an
        // empty mapping counts as "no value" here (Python raises on an explicit
        // `{}`).
        if (Array.isArray(value)) {
          throw new SpecYamlFormatException(
            `scalar list item \`${key}\` at \`${path}\` must hold a scalar`,
          );
        }
        if (_isMapping(value) && Object.keys(value).length > 0) {
          this._loadScalarWithMeta(itemPath, key, value);
          continue;
        }
        if (value !== null && value !== undefined && !_isMapping(value)) {
          this.doc.setContent(itemPath, _parsedScalarStr(value));
        }
        continue;
      }
      if (value === null || value === undefined) {
        continue;
      }
      if (!_isMapping(value)) {
        throw new SpecYamlFormatException(
          `list item \`${key}\` at \`${path}\` must hold a mapping ` +
            '(use `{}` for an empty item)',
        );
      }
      this.loadMapping(element, itemPath, value, _Decoder._fullChild(full, key));
    }
  }

  /**
   * Loads a headline-/codeSpec-/units-extended scalar node (YRD3 +
   * codespecs_mapping.md §9.2 + SOM §12.3 rule 6): a mapping holding only the
   * literal keys `headline`, `codeSpec`, `units` and `content`.
   */
  _loadScalarWithMeta(path, key, value) {
    for (const [k, v] of Object.entries(value)) {
      const name = String(k);
      if (name === 'headline') {
        this.doc.setHeadline(
          path,
          _Decoder._scalarOf(v, `${path} (headline)`),
        );
      } else if (name === 'codeSpec') {
        this.doc.setCodeSpec(
          path,
          _Decoder._scalarOf(v, `${path} (codeSpec)`),
        );
      } else if (name === 'units') {
        this.doc.setUnits(path, _Decoder._scalarOf(v, `${path} (units)`));
      } else if (name === 'changes') {
        this.doc.setChanges(path, _Decoder._changesOf(v, path));
      } else if (name === 'content') {
        this.doc.setContent(path, _Decoder._scalarOf(v, `${path}/content`));
      } else {
        throw new SpecYamlFormatException(
          `scalar node \`${key}\` at \`${path}\` may only hold ` +
            `\`headline\`/\`codeSpec\`/\`units\`/\`changes\`/\`content\` keys when written ` +
            `as a mapping, found \`${name}\``,
        );
      }
    }
  }

  /**
   * The heading change ids of a `changes:` key (SOM §12.3 rule 6): a YAML
   * list of scalars, each kept as written; a scalar is read as the text of a
   * heading's `changes` value (the validator reports what is not a list of
   * change items, `changesMalformed`). A mapping, or a list item that is not
   * a scalar, does not read.
   */
  static _changesOf(value, path) {
    if (value === null || value === undefined) return [];
    if (Array.isArray(value)) {
      return value.map((item) => _Decoder._scalarOf(item, `${path} (changes)`));
    }
    const text = _Decoder._scalarOf(value, `${path} (changes)`);
    return text === '' ? [] : text.split(',');
  }

  /**
   * Coerces a parsed leaf value to the document's string store. The
   * hand-rolled parser yields an empty mapping for a bare `key:` (where a real
   * YAML parser yields null), so an *empty* mapping counts as the empty
   * string; a populated mapping or a sequence is still a structural error.
   */
  static _scalarOf(value, where) {
    if (value === null || value === undefined) {
      return '';
    }
    if (Array.isArray(value)) {
      throw new SpecYamlFormatException(`expected a scalar value at \`${where}\``);
    }
    if (_isMapping(value)) {
      if (Object.keys(value).length === 0) {
        return '';
      }
      throw new SpecYamlFormatException(`expected a scalar value at \`${where}\``);
    }
    return _parsedScalarStr(value);
  }
}

module.exports = {
  FORMAT_VERSION,
  isPlainYamlScalar,
  SpecYamlFormatException,
  SpecYamlContents,
  nodeKey,
  yamlKey,
  plainKey,
  dedupEmptyLines,
  writeScalar,
  writeHeader,
  writeReviewPass,
  reviewScalar,
  YamlFloat,
  staleReviewPaths,
  rekeyReview,
  SpecDocumentYaml,
  encode,
  decode,
};
