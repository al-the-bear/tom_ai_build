/**
 * A minimal, dependency-free YAML reader for the constrained `*.tomspecs.yaml`
 * subset the {@link SpecDocumentYaml} codec emits — the runtime ships with no
 * external libraries (no js-yaml), so this hand-rolled indentation parser stands
 * in for `package:yaml` / PyYAML. It is a faithful port of the JavaScript
 * `yaml.js` (itself ported from the Java runtime's hand-rolled `Yaml.java`).
 *
 * It supports exactly what the encoder produces (and what the self-verify
 * round-trip probe needs): block mappings, block sequences (`- item`), literal
 * block scalars (`|`, `|-`, `|2`, `|2-` …), JSON-quoted flow scalars, plain
 * integers, and the empty flow collections `{}` / `[]`. Mappings are plain
 * objects (prototype-free), sequences are arrays, and scalars are strings or
 * numbers (or, in the typed reading of the `review:` pass, the
 * {@link YamlReviewScalar} values of SOM §12.5). JSON-quoted scalars are parsed
 * with the native `JSON.parse`.
 *
 * The dynamic value model is intentionally untyped (`any`): a YAML document is a
 * heterogeneous tree of maps, arrays, strings and numbers, mirroring the JS port.
 */

/* eslint-disable @typescript-eslint/no-explicit-any */

type YamlValue = any;

function _newMap(): YamlValue {
  return Object.create(null);
}

function _splitLines(text: string): string[] {
  return text.split('\n');
}

function _leading(line: string): number {
  let n = 0;
  while (n < line.length && line.charAt(n) === ' ') {
    n++;
  }
  return n;
}

function _isInteger(s: string): boolean {
  if (s.length === 0) {
    return false;
  }
  let i = 0;
  if (s.charAt(0) === '-' || s.charAt(0) === '+') {
    i = 1;
    if (s.length === 1) {
      return false;
    }
  }
  for (; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (c < 48 || c > 57) {
      return false;
    }
  }
  return true;
}

function _findColon(content: string): number {
  if (content.startsWith('"')) {
    let i = 1;
    while (i < content.length) {
      const c = content.charAt(i);
      if (c === '\\') {
        i += 2;
        continue;
      }
      if (c === '"') {
        i++;
        break;
      }
      i++;
    }
    return content.indexOf(':', i);
  }
  return content.indexOf(':');
}

function _parseScalarKey(keyPart: string): string {
  if (keyPart.startsWith('"')) {
    const v = JSON.parse(keyPart);
    return v == null ? '' : String(v);
  }
  return keyPart;
}

const _FLOAT_PATTERN = /^[-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?$/;
const _DEC_INT_PATTERN = /^[-+]?[0-9]+$/;
const _OCT_INT_PATTERN = /^0o[0-7]+$/;
const _HEX_INT_PATTERN = /^0x[0-9a-fA-F]+$/;
const _INF_PATTERN = /^[-+]?\.(inf|Inf|INF)$/;
const _NAN_PATTERN = /^\.(nan|NaN|NAN)$/;
const _INT64_MIN = -(BigInt(1) << BigInt(63));
const _INT64_MAX = (BigInt(1) << BigInt(63)) - BigInt(1);

/**
 * A float whose value is whole (`3.0`, `-0.0`, `1e+300`), decoded from the
 * uninterpreted `review:` pass. A JavaScript `number` cannot tell `3` from
 * `3.0`, so a whole float is wrapped to stay a float through decode and encode
 * (SOM §12.5). Floats with a fraction, `NaN` and the infinities stay plain
 * `number`s — no integer reads as one.
 */
export class YamlFloat {
  constructor(readonly value: number) {}

  valueOf(): number {
    return this.value;
  }

  toString(): string {
    return formatYamlFloat(this.value);
  }
}

/**
 * A decoded review-pass scalar (SOM §12.5): `null`, a boolean, an integer
 * (`number` when `Number.isSafeInteger`, else `bigint` — always within the
 * signed 64-bit range), a float (`number` that is not a safe integer, or a
 * {@link YamlFloat} when whole), or a string.
 */
export type YamlReviewScalar = null | boolean | number | bigint | YamlFloat | string;

/** An integer as the narrowest exact JavaScript value. */
function _intValue(n: bigint): number | bigint {
  const asNumber = Number(n);
  return Number.isSafeInteger(asNumber) ? asNumber : n;
}

/** A float, wrapped when whole so it stays distinguishable from an int. */
function _floatValue(x: number): number | YamlFloat {
  return Number.isInteger(x) ? new YamlFloat(x) : x;
}

/**
 * The YAML 1.2 core-schema reading of a plain scalar `t` (SOM §12.5, the
 * schema `package:yaml` applies): `~`/`null`/`Null`/`NULL` are null;
 * `true|True|TRUE|false|False|FALSE` are booleans; `[-+]?[0-9]+`, `0o[0-7]+`
 * and `0x[0-9a-fA-F]+` are integers — a decimal outside the signed 64-bit
 * range becomes a float; `[-+]?(.[0-9]+|[0-9]+(.[0-9]*)?)([eE][-+]?[0-9]+)?`,
 * `[-+]?.inf` and `.nan` are floats. A JSON flow collection is parsed as
 * JSON. Anything else stays the string it is. Quoted and block scalars never
 * reach here: they are always strings.
 */
function _typedPlain(t: string): YamlValue {
  if (t === '' || t === '~' || t === 'null' || t === 'Null' || t === 'NULL') return null;
  if (t === 'true' || t === 'True' || t === 'TRUE') return true;
  if (t === 'false' || t === 'False' || t === 'FALSE') return false;
  if (_DEC_INT_PATTERN.test(t)) {
    const n = BigInt(t);
    if (n < _INT64_MIN || n > _INT64_MAX) return _floatValue(Number(t));
    return _intValue(n);
  }
  if (_OCT_INT_PATTERN.test(t)) return _intValue(BigInt('0o' + t.slice(2)));
  if (_HEX_INT_PATTERN.test(t)) return _intValue(BigInt(t));
  if (_FLOAT_PATTERN.test(t)) return _floatValue(Number(t));
  if (_INF_PATTERN.test(t)) return t.startsWith('-') ? -Infinity : Infinity;
  if (_NAN_PATTERN.test(t)) return NaN;
  if (t.startsWith('[') || t.startsWith('{')) {
    try {
      return JSON.parse(t);
    } catch (_) {
      return t;
    }
  }
  return t;
}

/**
 * A float in the canonical review-pass spelling (SOM §12.5): `.nan`, `.inf`,
 * `-.inf`; otherwise the shortest round-tripping digits in JavaScript's
 * `Number.prototype.toString` layout (fixed notation for 0 and
 * 1e-6 <= |x| < 1e21, else exponent notation such as `1e+300`), with `.0`
 * appended in fixed notation when there is no fraction (`3.0`, `-0.0`).
 */
export function formatYamlFloat(x: number): string {
  if (Number.isNaN(x)) return '.nan';
  if (x === Infinity) return '.inf';
  if (x === -Infinity) return '-.inf';
  if (Object.is(x, -0)) return '-0.0';
  const s = String(x);
  return s.includes('e') || s.includes('.') ? s : s + '.0';
}

class _Yaml {
  lines: string[];
  idx: number;
  typed: boolean;

  constructor(lines: string[], typed = false) {
    this.lines = lines;
    this.idx = 0;
    this.typed = typed;
  }

  _nextSignificant(from: number): number {
    for (let i = from; i < this.lines.length; i++) {
      const t = this.lines[i].trim();
      if (t === '' || t.startsWith('#')) {
        continue;
      }
      return i;
    }
    return -1;
  }

  parseNode(minIndent: number): YamlValue {
    const i = this._nextSignificant(this.idx);
    if (i === -1) {
      return _newMap();
    }
    const line = this.lines[i];
    const indent = _leading(line);
    if (indent < minIndent) {
      return _newMap();
    }
    const content = line.slice(indent);
    if (content === '-' || content.startsWith('- ')) {
      return this.parseSequence(indent);
    }
    return this.parseMapping(indent);
  }

  parseMapping(indent: number): YamlValue {
    const map = _newMap();
    while (true) {
      const i = this._nextSignificant(this.idx);
      if (i === -1) {
        break;
      }
      const line = this.lines[i];
      const curIndent = _leading(line);
      if (curIndent !== indent) {
        break; // dedent → belongs to the parent; over-indent shouldn't occur.
      }
      this.idx = i + 1;
      const content = line.slice(indent);
      const colon = _findColon(content);
      if (colon < 0) {
        // A line of a mapping without a key: refused, never skipped — skipping
        // it reads a shorter document than the file holds (markedold1).
        throw _unreadLine(this.lines, i, 'a mapping entry needs a key');
      }
      const key = _parseScalarKey(content.slice(0, colon).trim());
      const rest = content.slice(colon + 1).trim();
      let value: YamlValue;
      if (rest === '') {
        value = this.parseNestedAfterKey(indent);
      } else if (rest.startsWith('|') || rest.startsWith('>')) {
        value = this.parseBlockScalar(rest, indent);
      } else {
        value = this.parseFlowScalar(rest);
      }
      map[key] = value;
    }
    return map;
  }

  parseSequence(indent: number): YamlValue {
    const list: YamlValue[] = [];
    while (true) {
      const i = this._nextSignificant(this.idx);
      if (i === -1) {
        break;
      }
      const line = this.lines[i];
      const curIndent = _leading(line);
      if (curIndent !== indent) {
        break;
      }
      const content = line.slice(indent);
      if (content !== '-' && !content.startsWith('- ')) {
        break;
      }
      this.idx = i + 1;
      const itemText = content === '-' ? '' : content.slice(2).trim();
      if (itemText === '') {
        list.push(this.parseNestedAfterKey(indent));
      } else if (itemText.startsWith('|') || itemText.startsWith('>')) {
        list.push(this.parseBlockScalar(itemText, indent));
      } else {
        // A `- key: …` item is a mapping whose first entry sits on the dash
        // line; rewrite the dash as indentation and re-parse as a mapping.
        const colon = _findColon(itemText);
        const isMapEntry =
          colon >= 0 &&
          (colon === itemText.length - 1 || itemText.charAt(colon + 1) === ' ');
        if (isMapEntry) {
          this.idx = i;
          this.lines[i] = ' '.repeat(indent + 2) + line.slice(indent + 2);
          list.push(this.parseMapping(indent + 2));
        } else {
          list.push(this.parseFlowScalar(itemText));
        }
      }
    }
    return list;
  }

  parseNestedAfterKey(parentIndent: number): YamlValue {
    const i = this._nextSignificant(this.idx);
    if (i === -1) {
      return _newMap();
    }
    const childIndent = _leading(this.lines[i]);
    if (childIndent <= parentIndent) {
      // An empty value: null in the YAML 1.2 core schema (the typed reading).
      return this.typed ? null : _newMap();
    }
    return this.parseNode(childIndent);
  }

  parseFlowScalar(s: string): YamlValue {
    const t = s.trim();
    if (t === '{}') {
      return _newMap();
    }
    if (t === '[]') {
      return [];
    }
    if (t.startsWith('"')) {
      return JSON.parse(t); // a JSON string literal is a valid YAML flow scalar.
    }
    if (this.typed) {
      return _typedPlain(t);
    }
    if (_isInteger(t)) {
      return parseInt(t, 10);
    }
    return t;
  }

  /**
   * Parses a literal block scalar starting at `header` (e.g. `|2-`) whose body
   * lines follow. `keyIndent` is the indentation of the owning key/sequence line.
   */
  parseBlockScalar(header: string, keyIndent: number): string {
    let p = 1; // skip the leading '|' (or '>').
    let explicitIndent = -1;
    const digitsStart = p;
    while (
      p < header.length &&
      header.charCodeAt(p) >= 48 &&
      header.charCodeAt(p) <= 57
    ) {
      p++;
    }
    if (p > digitsStart) {
      explicitIndent = parseInt(header.slice(digitsStart, p), 10);
    }
    let chomp = ' ';
    while (p < header.length) {
      const c = header.charAt(p);
      if (c === '-' || c === '+') {
        chomp = c;
      }
      p++;
    }

    // Collect the raw body: blank lines plus any line indented past the key.
    const rawBody: string[] = [];
    while (this.idx < this.lines.length) {
      const l = this.lines[this.idx];
      if (l.trim() === '') {
        rawBody.push('');
        this.idx++;
        continue;
      }
      if (_leading(l) <= keyIndent) {
        break;
      }
      rawBody.push(l);
      this.idx++;
    }
    // Drop trailing blank lines that actually belong to the following node.
    while (rawBody.length > 0 && rawBody[rawBody.length - 1] === '') {
      rawBody.pop();
    }

    let contentIndent: number;
    if (explicitIndent >= 0) {
      contentIndent = keyIndent + explicitIndent;
    } else {
      contentIndent = Number.MAX_SAFE_INTEGER;
      for (const l of rawBody) {
        if (l !== '') {
          contentIndent = Math.min(contentIndent, _leading(l));
        }
      }
      if (contentIndent === Number.MAX_SAFE_INTEGER) {
        contentIndent = keyIndent + 1;
      }
    }

    const body: string[] = [];
    for (const l of rawBody) {
      if (l === '') {
        body.push('');
      } else {
        const strip = Math.min(contentIndent, l.length);
        body.push(l.slice(strip));
      }
    }

    const joined = body.join('\n');
    if (chomp === '-') {
      let end = joined.length;
      while (end > 0 && joined.charAt(end - 1) === '\n') {
        end--;
      }
      return joined.slice(0, end);
    }
    if (chomp === '+') {
      return joined;
    }
    // Clip (default): exactly one trailing newline when non-empty.
    let end = joined.length;
    while (end > 0 && joined.charAt(end - 1) === '\n') {
      end--;
    }
    const clipped = joined.slice(0, end);
    return clipped === '' ? '' : clipped + '\n';
  }
}

/**
 * Parses `text` into the value model (a mapping object or array). With
 * `typed`, plain scalars are read by the YAML 1.2 core schema (SOM §12.5:
 * null, booleans, 64-bit integers, floats, JSON flow collections — see
 * {@link YamlReviewScalar}) and an empty value is null, instead of the
 * document codec's strings and plain integers — the reading the uninterpreted
 * `review:` pass needs to round-trip its values' types.
 */
export function parse(text: string, typed = false): YamlValue {
  const lines = _splitLines(text);
  const y = new _Yaml(lines, typed);
  const first = y._nextSignificant(0);
  if (first === -1) {
    return _newMap();
  }
  const value = y.parseNode(0);
  // Every line is read, or the text is refused: a line the reader cannot place
  // (a dedent back past the top-level node) would otherwise drop it and all
  // after it without a word (markedold1).
  const left = y._nextSignificant(y.idx);
  if (left !== -1) {
    throw _unreadLine(lines, left, 'it is not inside the document\'s top-level node');
  }
  return value;
}

/** The refusal of line `i` (0-based) of `lines`: the 1-based line, why, and the line's text. */
function _unreadLine(lines: string[], i: number, why: string): YamlSyntaxError {
  const text = lines[i].trim();
  return new YamlSyntaxError(
    `line ${i + 1} cannot be read: ${why}: ${text.length > 80 ? text.slice(0, 79) + '…' : text}`,
    i + 1,
  );
}

/** Parses `text`, returning a mapping object (empty when not a mapping). */
export function parseMap(text: string): YamlValue {
  const v = parse(text);
  if (v !== null && typeof v === 'object' && !Array.isArray(v)) {
    return v;
  }
  return _newMap();
}

// ---------------------------------------------------------------------------
// The full reader: YAML 1.2 nodes with their source spans
// ---------------------------------------------------------------------------
//
// The reader above covers the codec's own output. Embedded sections (SOM §11.3
// rule 7) hold YAML a person writes — flow collections, anchors and aliases,
// quoted and folded scalars, comments — and the checks report each node's
// line, so they read it with this one: a recursive-descent reader of one
// YAML 1.2 document into nodes that keep their place in the text, as
// `package:yaml`'s `loadYamlNode` does for the Dart reference.

/** A YAML text that does not read: the reason and its 1-based line. */
export class YamlSyntaxError extends Error {
  /** The 1-based line the reader stopped at. */
  readonly line: number;

  constructor(message: string, line: number) {
    super(message);
    this.name = 'YamlSyntaxError';
    this.line = line;
  }
}

/** Where a node stands in the text: offsets and its first line (0-based). */
interface YamlSpan {
  /** The offset of the node's first character. */
  start: number;
  /** The offset after its last character. */
  end: number;
  /** The 0-based line of {@link start}. */
  line: number;
}

/** A scalar node: its value under the YAML 1.2 core schema. */
export interface YamlScalarNode extends YamlSpan {
  kind: 'scalar';
  /** `null`, a boolean, a number (`bigint` past the safe range, a
   *  {@link YamlFloat} for a whole float) or a string. */
  value: YamlReviewScalar;
  /** How it was written. */
  style: 'plain' | 'single' | 'double' | 'literal' | 'folded';
}

/** A mapping node: its entries in the order written. */
export interface YamlMapNode extends YamlSpan {
  kind: 'map';
  entries: { key: YamlNode; value: YamlNode }[];
}

/** A sequence node. */
export interface YamlSeqNode extends YamlSpan {
  kind: 'seq';
  items: YamlNode[];
}

/** One node of {@link parseYamlNode}; an alias is the anchored node itself. */
export type YamlNode = YamlScalarNode | YamlMapNode | YamlSeqNode;

const _FLOW_INDICATORS = ',[]{}';

/** The properties written before a node: anchor and tag. */
interface _Props {
  anchor: string | null;
  tag: string | null;
}

class _FullReader {
  private readonly src: string;
  private pos = 0;
  private readonly lineStarts: number[] = [0];
  private readonly anchors = new Map<string, YamlNode>();

  constructor(src: string) {
    this.src = src;
    for (let i = 0; i < src.length; i++) {
      if (src.charCodeAt(i) === 10) this.lineStarts.push(i + 1);
    }
  }

  // --- positions -----------------------------------------------------------

  private lineOf(p: number): number {
    let lo = 0;
    let hi = this.lineStarts.length - 1;
    while (lo < hi) {
      const mid = (lo + hi + 1) >> 1;
      if (this.lineStarts[mid] <= p) lo = mid;
      else hi = mid - 1;
    }
    return lo;
  }

  private colOf(p: number): number {
    return p - this.lineStarts[this.lineOf(p)];
  }

  private fail(message: string, at: number = this.pos): never {
    throw new YamlSyntaxError(message, this.lineOf(Math.min(at, this.src.length)) + 1);
  }

  private ch(p: number = this.pos): string {
    return p < this.src.length ? this.src[p] : '';
  }

  private static isBlank(c: string): boolean {
    return c === '' || c === ' ' || c === '\t' || c === '\n' || c === '\r';
  }

  private static isSpace(c: string): boolean {
    return c === ' ' || c === '\t';
  }

  /** Skips spaces and tabs on the current line. */
  private skipInline(): void {
    while (_FullReader.isSpace(this.ch())) this.pos++;
  }

  /** Whether the rest of the current line holds nothing but a comment. */
  private atLineEnd(): boolean {
    const c = this.ch();
    return c === '' || c === '\n' || c === '\r' || c === '#';
  }

  /**
   * The first significant position at or after `p`: spaces, line breaks and
   * comments skipped.
   */
  private nextSig(p: number): number {
    let i = p;
    while (i < this.src.length) {
      const c = this.src[i];
      if (c === ' ' || c === '\t' || c === '\n' || c === '\r') {
        i++;
        continue;
      }
      if (c === '#' && (i === 0 || _FullReader.isBlank(this.src[i - 1]))) {
        while (i < this.src.length && this.src[i] !== '\n') i++;
        continue;
      }
      return i;
    }
    return this.src.length;
  }

  /** Whether `p` opens a document marker (`---` / `...`) at column 0. */
  private isDocMarker(p: number): boolean {
    if (this.colOf(p) !== 0) return false;
    const three = this.src.substr(p, 3);
    return (three === '---' || three === '...') && _FullReader.isBlank(this.ch(p + 3));
  }

  // --- the document --------------------------------------------------------

  parseDocument(): YamlNode {
    let p = this.nextSig(0);
    // Directives.
    while (p < this.src.length && this.src[p] === '%' && this.colOf(p) === 0) {
      while (p < this.src.length && this.src[p] !== '\n') p++;
      p = this.nextSig(p);
    }
    let explicitStart = false;
    if (p < this.src.length && this.isDocMarker(p) && this.src.substr(p, 3) === '---') {
      this.pos = p + 3;
      explicitStart = true;
    } else {
      this.pos = p;
    }
    let node: YamlNode;
    const q = this.nextSig(this.pos);
    if (q >= this.src.length || this.isDocMarker(q)) {
      node = this.emptyScalar(explicitStart ? this.pos : q >= this.src.length ? 0 : q, null);
    } else {
      node = this.parseNode(-1, false, true);
    }
    let r = this.nextSig(this.pos);
    if (r < this.src.length && this.isDocMarker(r) && this.src.substr(r, 3) === '...') {
      r = this.nextSig(r + 3);
    }
    if (r < this.src.length) {
      if (this.isDocMarker(r)) this.fail('Only expected one document.', r);
      this.fail('Expected end of document.', r);
    }
    return node;
  }

  // --- properties ----------------------------------------------------------

  /** Reads an anchor and / or a tag at the position, each followed by spaces. */
  private parseProps(): _Props {
    const props: _Props = { anchor: null, tag: null };
    for (;;) {
      const c = this.ch();
      if (c === '&' && props.anchor === null) {
        const start = ++this.pos;
        while (!_FullReader.isBlank(this.ch()) && !_FLOW_INDICATORS.includes(this.ch())) {
          this.pos++;
        }
        if (this.pos === start) this.fail('Expected an anchor name.');
        props.anchor = this.src.slice(start, this.pos);
        this.skipInline();
        continue;
      }
      if (c === '!' && props.tag === null) {
        const start = this.pos;
        if (this.ch(this.pos + 1) === '<') {
          const close = this.src.indexOf('>', this.pos);
          if (close < 0) this.fail('Expected ">".');
          this.pos = close + 1;
        } else {
          while (!_FullReader.isBlank(this.ch()) && !_FLOW_INDICATORS.includes(this.ch())) {
            this.pos++;
          }
        }
        props.tag = this.src.slice(start, this.pos);
        this.skipInline();
        continue;
      }
      return props;
    }
  }

  private finish<T extends YamlNode>(node: T, props: _Props | null): YamlNode {
    let result: YamlNode = node;
    if (props !== null && props.tag !== null) result = this.applyTag(node, props.tag);
    if (props !== null && props.anchor !== null) this.anchors.set(props.anchor, result);
    return result;
  }

  private applyTag(node: YamlNode, tag: string): YamlNode {
    const name =
      tag === '!'
        ? '!'
        : tag.startsWith('!!')
          ? `tag:yaml.org,2002:${tag.slice(2)}`
          : tag.startsWith('!<') && tag.endsWith('>')
            ? tag.slice(2, -1)
            : tag;
    const fail = (): never =>
      this.fail(`Invalid value for tag ${tag}.`, node.start);
    switch (name) {
      case '!':
      case 'tag:yaml.org,2002:str':
        if (node.kind !== 'scalar') return name === '!' ? node : fail();
        if (node.style === 'plain') return { ...node, value: this.plainText(node) };
        return node;
      case 'tag:yaml.org,2002:map':
        return node.kind === 'map' ? node : fail();
      case 'tag:yaml.org,2002:seq':
        return node.kind === 'seq' ? node : fail();
      case 'tag:yaml.org,2002:null':
      case 'tag:yaml.org,2002:bool':
      case 'tag:yaml.org,2002:int':
      case 'tag:yaml.org,2002:float': {
        if (node.kind !== 'scalar') return fail();
        const text = node.style === 'plain' ? this.plainText(node) : String(node.value ?? '');
        let v: unknown = _typedPlain(text);
        if (name.endsWith(':float') && typeof v === 'number' && Number.isInteger(v)) {
          v = new YamlFloat(v);
        } else if (name.endsWith(':float') && typeof v === 'bigint') {
          v = new YamlFloat(Number(v));
        }
        const ok = name.endsWith(':null')
          ? v === null
          : name.endsWith(':bool')
            ? typeof v === 'boolean'
            : name.endsWith(':int')
              ? (typeof v === 'number' && Number.isInteger(v)) || typeof v === 'bigint'
              : typeof v === 'number' || v instanceof YamlFloat;
        if (!ok) return fail();
        return { ...node, value: v as YamlReviewScalar };
      }
      default:
        return this.fail(`Undefined tag: ${tag}.`, node.start);
    }
  }

  /** The text of a plain scalar as the reader folded it. */
  private plainText(node: YamlScalarNode): string {
    const v = node.value;
    if (typeof v === 'string') return v;
    return this.src.slice(node.start, node.end);
  }

  private emptyScalar(at: number, props: _Props | null): YamlNode {
    return this.finish<YamlScalarNode>(
      { kind: 'scalar', value: null, style: 'plain', start: at, end: at, line: this.lineOf(at) },
      props,
    );
  }

  // --- block nodes ---------------------------------------------------------

  /**
   * Reads the node that follows an indicator (`key:`, `- `, the document
   * start) at the position: on the same line, or on the lines below, more
   * indented than `parentIndent` (a mapping value may also be a sequence at
   * its key's indent, `indentlessSeq`).
   */
  private parseNode(parentIndent: number, indentlessSeq: boolean, docLevel = false): YamlNode {
    this.skipInline();
    // Properties on an earlier line than the content are the node's; those
    // on the content's own line may belong to a key there.
    const outer: _Props = { anchor: null, tag: null };
    let sameLine = !docLevel;
    for (;;) {
      if (!this.atLineEnd()) {
        const props = this.parseProps();
        if (!this.atLineEnd()) {
          return this.parseBlockContent(this.colOf(this.pos), parentIndent, outer, props, sameLine);
        }
        for (const k of ['anchor', 'tag'] as const) {
          if (props[k] !== null) {
            if (outer[k] !== null) this.fail(`A node may have only one ${k}.`);
            outer[k] = props[k];
          }
        }
      }
      const at = this.pos;
      const p = this.nextSig(this.pos);
      if (p >= this.src.length || this.isDocMarker(p)) return this.emptyScalar(at, outer);
      const col = this.colOf(p);
      const seqHere =
        indentlessSeq && col === parentIndent && this.ch(p) === '-' &&
        _FullReader.isBlank(this.ch(p + 1));
      if (col <= parentIndent && !seqHere) return this.emptyScalar(at, outer);
      this.pos = p;
      sameLine = false;
    }
  }

  /**
   * Reads a node whose first character is at the position (column `col`),
   * after its properties.
   */
  private parseBlockContent(
    col: number,
    parentIndent: number,
    outer: _Props,
    lineProps: _Props,
    sameLine: boolean,
  ): YamlNode {
    const start = this.pos;
    const props: _Props = { anchor: outer.anchor, tag: outer.tag };
    for (const k of ['anchor', 'tag'] as const) {
      if (lineProps[k] !== null) {
        if (props[k] !== null) this.fail(`A node may have only one ${k}.`);
        props[k] = lineProps[k];
      }
    }
    const c = this.ch();
    const next = this.ch(this.pos + 1);
    if (c === '-' && _FullReader.isBlank(next) && !this.isDocMarker(this.pos)) {
      if (sameLine && parentIndent >= 0 && !this.afterDash(start)) {
        this.fail('Block sequence entries are not allowed in this context.');
      }
      return this.finish(this.parseBlockSeq(col), props);
    }
    if (c === '|' || c === '>') {
      return this.finish(this.parseBlockScalar(parentIndent), props);
    }
    if (c === '?' && _FullReader.isBlank(next)) {
      this.fail('Complex keys are not supported.');
    }
    if (c === ':' && _FullReader.isBlank(next)) {
      this.fail('Mapping values are not allowed here.');
    }
    if (c === '@' || c === '`') this.fail(`Unexpected character "${c}".`);
    if (c === '%' ) this.fail('Unexpected "%".');
    // A key on this line makes the node a block mapping at this column.
    const key = this.tryImplicitKey(lineProps);
    if (key !== null) {
      if (sameLine && !this.afterDash(start)) {
        this.fail('Mapping values are not allowed here.', this.pos - 1);
      }
      return this.parseBlockMapping(col, key.keyNode, outer, start);
    }
    this.pos = start;
    if (c === '[' || c === '{') {
      return this.finish(c === '[' ? this.parseFlowSeq() : this.parseFlowMap(), props);
    }
    if (c === '*') return this.parseAlias(props);
    if (c === '"' || c === "'") {
      return this.finish(this.parseQuoted(), props);
    }
    return this.finish(this.parsePlainBlock(parentIndent), props);
  }

  /** Whether `p` follows `- ` on its line (a compact nested node). */
  private afterDash(p: number): boolean {
    let i = p - 1;
    while (i >= 0 && _FullReader.isSpace(this.src[i])) i--;
    return i >= 0 && this.src[i] === '-' && this.lineOf(i) === this.lineOf(p);
  }

  /**
   * When the position starts an implicit key (`key:` on one line), reads it
   * and stops after the `:`; else changes nothing and answers null. `props`
   * written before it on the same line belong to the key.
   */
  private tryImplicitKey(props: _Props): { keyNode: YamlNode } | null {
    const start = this.pos;
    const line = this.lineOf(start);
    const c = this.ch();
    let keyNode: YamlNode | null = null;
    try {
      if (c === '*') {
        keyNode = this.parseAlias({ anchor: null, tag: null });
      } else if (c === '"' || c === "'") {
        keyNode = this.parseQuoted();
        if (this.lineOf(this.pos) !== line) {
          this.pos = start;
          return null;
        }
      } else if (c === '[' || c === '{') {
        this.pos = start;
        return null;
      } else {
        const seg = this.scanPlainLine(start, false);
        if (seg.stop !== ':' || seg.end === start) {
          this.pos = start;
          return null;
        }
        this.pos = seg.end;
        keyNode = {
          kind: 'scalar',
          value: _typedPlain(this.src.slice(start, seg.end)) as YamlReviewScalar,
          style: 'plain',
          start,
          end: seg.end,
          line,
        };
      }
    } catch (e) {
      if (c === '"' || c === "'" || c === '*') {
        this.pos = start;
        if (c === '*') throw e;
        return null;
      }
      throw e;
    }
    const afterKey = this.pos;
    this.skipInline();
    if (this.ch() === ':' && _FullReader.isBlank(this.ch(this.pos + 1))) {
      this.pos++;
      // Props written on the key's line belong to the key.
      return { keyNode: this.finish(keyNode as YamlScalarNode, props) };
    }
    this.pos = afterKey;
    this.pos = start;
    return null;
  }

  private parseBlockMapping(
    mapCol: number,
    firstKey: YamlNode,
    mapProps: _Props,
    start: number,
  ): YamlNode {
    const node: YamlMapNode = {
      kind: 'map',
      entries: [],
      start,
      end: start,
      line: this.lineOf(start),
    };
    let key: YamlNode | null = firstKey;
    for (;;) {
      if (key === null) {
        // The position is at the next key, at the mapping's column.
        const keyStart = this.pos;
        const props = this.parseProps();
        const found = this.tryImplicitKey(props);
        if (found === null) this.fail('Expected a key while parsing a block mapping.', keyStart);
        key = found.keyNode;
      }
      for (const e of node.entries) {
        if (_nodeEqual(e.key, key)) this.fail('Duplicate mapping key.', key.start);
      }
      const value = this.parseNode(mapCol, true);
      node.entries.push({ key, value });
      node.end = Math.max(value.end, key.end);
      key = null;
      const p = this.nextSig(this.pos);
      if (p >= this.src.length || this.isDocMarker(p)) break;
      const col = this.colOf(p);
      if (this.lineOf(p) === this.lineOf(this.pos) && p !== this.pos && this.colOf(this.pos) !== 0) {
        // Something after the value on its own line.
        this.fail('Expected a key while parsing a block mapping.', p);
      }
      if (col < mapCol) break;
      if (col > mapCol) this.fail('Mapping values are not allowed here.', p);
      this.pos = p;
    }
    return this.finish(node, mapProps);
  }

  private parseBlockSeq(seqCol: number): YamlSeqNode {
    const node: YamlSeqNode = {
      kind: 'seq',
      items: [],
      start: this.pos,
      end: this.pos,
      line: this.lineOf(this.pos),
    };
    for (;;) {
      // The position is at the `-`.
      this.pos++;
      const item = this.parseNode(seqCol, false);
      node.items.push(item);
      node.end = item.end;
      const p = this.nextSig(this.pos);
      if (p >= this.src.length || this.isDocMarker(p)) break;
      if (this.lineOf(p) === this.lineOf(this.pos) && p !== this.pos && this.colOf(this.pos) !== 0) {
        this.fail("Expected '-' while parsing a block sequence.", p);
      }
      const col = this.colOf(p);
      if (col < seqCol) break;
      if (col > seqCol) this.fail('Bad indentation of a sequence entry.', p);
      if (!(this.ch(p) === '-' && _FullReader.isBlank(this.ch(p + 1)))) break;
      this.pos = p;
    }
    return node;
  }

  private parseAlias(props: _Props): YamlNode {
    const at = this.pos;
    if (props.anchor !== null || props.tag !== null) {
      this.fail('An alias may not have properties.', at);
    }
    const start = ++this.pos;
    while (!_FullReader.isBlank(this.ch()) && !_FLOW_INDICATORS.includes(this.ch())) {
      this.pos++;
    }
    const name = this.src.slice(start, this.pos);
    const target = this.anchors.get(name);
    if (target === undefined) this.fail('Undefined alias.', at);
    return target;
  }

  // --- scalars -------------------------------------------------------------

  /**
   * One line's run of a plain scalar from `p`: its end (trailing spaces
   * dropped) and why it stopped — `:` before a key's value, `#` before a
   * comment, a flow indicator, or the end of the line.
   */
  private scanPlainLine(p: number, flow: boolean): { end: number; stop: string; at: number } {
    let i = p;
    let end = p;
    while (i < this.src.length) {
      const c = this.src[i];
      if (c === '\n' || c === '\r') return { end, stop: 'eol', at: i };
      if (c === ':') {
        const n = this.ch(i + 1);
        if (_FullReader.isBlank(n) || (flow && _FLOW_INDICATORS.includes(n))) {
          return { end, stop: ':', at: i };
        }
      }
      if (c === '#' && i > p && _FullReader.isSpace(this.src[i - 1])) {
        return { end, stop: '#', at: i };
      }
      if (flow && _FLOW_INDICATORS.includes(c)) return { end, stop: 'flow', at: i };
      if (!_FullReader.isSpace(c)) end = i + 1;
      i++;
    }
    return { end, stop: 'eol', at: i };
  }

  /** A plain scalar in block context, folded over its continuation lines. */
  private parsePlainBlock(parentIndent: number): YamlNode {
    const start = this.pos;
    let seg = this.scanPlainLine(start, false);
    if (seg.end === start) this.fail('Expected a scalar.', start);
    let text = this.src.slice(start, seg.end);
    let end = seg.end;
    while (seg.stop === 'eol') {
      // The next non-empty line, counting the empty lines before it.
      let i = seg.at;
      let breaks = 0;
      let lineStart = i;
      let found = -1;
      while (i < this.src.length) {
        if (this.src[i] === '\n') {
          breaks++;
          i++;
          lineStart = i;
          continue;
        }
        if (_FullReader.isSpace(this.src[i]) || this.src[i] === '\r') {
          i++;
          continue;
        }
        found = i;
        break;
      }
      if (found < 0 || breaks === 0) break;
      const col = found - lineStart;
      if (col <= parentIndent) break;
      if (this.src[found] === '#') break;
      if (this.isDocMarker(found)) break;
      const next = this.scanPlainLine(found, false);
      if (next.stop === ':' ) {
        this.fail('Mapping values are not allowed here.', next.at);
      }
      if (next.end === found) break;
      text += breaks === 1 ? ' ' : '\n'.repeat(breaks - 1);
      text += this.src.slice(found, next.end);
      end = next.end;
      seg = next;
    }
    this.pos = end;
    const value = _typedPlain(text) as YamlReviewScalar;
    return {
      kind: 'scalar',
      value,
      style: 'plain',
      start,
      end,
      line: this.lineOf(start),
    };
  }

  /** A single- or double-quoted scalar at the position. */
  private parseQuoted(): YamlScalarNode {
    const start = this.pos;
    const quote = this.src[start];
    let i = start + 1;
    let out = '';
    for (;;) {
      if (i >= this.src.length) this.fail(`Unclosed quoted scalar.`, this.src.length);
      const c = this.src[i];
      if (c === quote) {
        if (quote === "'" && this.ch(i + 1) === "'") {
          out += "'";
          i += 2;
          continue;
        }
        i++;
        break;
      }
      if (c === '\\' && quote === '"') {
        const e = this.ch(i + 1);
        if (e === '\n' || e === '\r') {
          // An escaped line break: joined with nothing between.
          i += 1;
          if (this.src[i] === '\r') i++;
          if (this.src[i] === '\n') i++;
          while (_FullReader.isSpace(this.ch(i))) i++;
          continue;
        }
        const simple: Record<string, string> = {
          '0': '\0', a: '\x07', b: '\b', t: '\t', '\t': '\t', n: '\n', v: '\v',
          f: '\f', r: '\r', e: '\x1b', ' ': ' ', '"': '"', '/': '/', '\\': '\\',
          N: '\u0085', _: ' ', L: ' ', P: ' ',
        };
        if (e in simple) {
          out += simple[e];
          i += 2;
          continue;
        }
        const width = e === 'x' ? 2 : e === 'u' ? 4 : e === 'U' ? 8 : 0;
        if (width === 0) this.fail(`Unknown escape character "${e}".`, i);
        const hex = this.src.substr(i + 2, width);
        if (hex.length !== width || !/^[0-9a-fA-F]+$/.test(hex)) {
          this.fail('Expected hexadecimal digits.', i);
        }
        const code = parseInt(hex, 16);
        if (code > 0x10ffff) this.fail('Invalid Unicode character escape.', i);
        out += String.fromCodePoint(code);
        i += 2 + width;
        continue;
      }
      if (c === ' ' || c === '\t') {
        let j = i;
        while (_FullReader.isSpace(this.ch(j))) j++;
        const n = this.ch(j);
        if (n === '\n' || n === '\r') {
          i = j;
          continue;
        }
        out += this.src.slice(i, j);
        i = j;
        continue;
      }
      if (c === '\n' || c === '\r') {
        // A line break inside: folded to a space, empty lines kept.
        let breaks = 0;
        while (i < this.src.length) {
          const d = this.src[i];
          if (d === '\n') {
            breaks++;
            i++;
          } else if (d === '\r' || d === ' ' || d === '\t') {
            i++;
          } else {
            break;
          }
        }
        if (i < this.src.length && this.isDocMarker(i)) {
          this.fail('Unexpected document marker in a quoted scalar.', i);
        }
        out += breaks === 1 ? ' ' : '\n'.repeat(breaks - 1);
        continue;
      }
      out += c;
      i++;
    }
    this.pos = i;
    return {
      kind: 'scalar',
      value: out,
      style: quote === '"' ? 'double' : 'single',
      start,
      end: i,
      line: this.lineOf(start),
    };
  }

  /** A literal (`|`) or folded (`>`) block scalar at the position. */
  private parseBlockScalar(parentIndent: number): YamlScalarNode {
    const start = this.pos;
    const literal = this.src[start] === '|';
    let i = start + 1;
    let chomp = '';
    let explicit = 0;
    for (let k = 0; k < 2; k++) {
      const c = this.ch(i);
      if ((c === '+' || c === '-') && chomp === '') {
        chomp = c;
        i++;
      } else if (c >= '1' && c <= '9' && explicit === 0) {
        explicit = c.charCodeAt(0) - 48;
        i++;
      }
    }
    while (_FullReader.isSpace(this.ch(i))) i++;
    if (this.ch(i) === '#' && _FullReader.isSpace(this.src[i - 1])) {
      while (i < this.src.length && this.src[i] !== '\n') i++;
    }
    const c = this.ch(i);
    if (c !== '' && c !== '\n' && c !== '\r') {
      this.fail('Expected a comment or a line break after the block scalar header.', i);
    }
    let end = i;
    if (c === '\r') i++;
    if (this.ch(i) === '\n') i++;
    // The lines of the body.
    const base = parentIndent < 0 ? -1 : parentIndent;
    let indent = explicit > 0 ? (base < 0 ? explicit : base + explicit) : 0;
    const lines: { text: string; empty: boolean }[] = [];
    let p = i;
    if (indent === 0) {
      // Auto-detect: the first non-empty line's indentation.
      let q = p;
      let maxEmpty = 0;
      while (q < this.src.length) {
        let s = 0;
        while (this.ch(q + s) === ' ') s++;
        const d = this.ch(q + s);
        if (d === '\n' || d === '\r' || d === '') {
          maxEmpty = Math.max(maxEmpty, s);
          if (d === '') break;
          q += s + (d === '\r' && this.ch(q + s + 1) === '\n' ? 2 : 1);
          continue;
        }
        indent = s;
        if (maxEmpty > indent) this.fail('Leading empty lines are more indented than the content.', q);
        break;
      }
      const min = base + 1 < 1 ? 1 : base + 1;
      if (indent < min) indent = min;
    }
    while (p < this.src.length) {
      let s = 0;
      while (this.ch(p + s) === ' ' && s < indent) s++;
      const lineEnd = (() => {
        let e = p;
        while (e < this.src.length && this.src[e] !== '\n') e++;
        return e;
      })();
      const rest = this.src.slice(p + s, lineEnd).replace(/\r$/, '');
      if (s < indent) {
        if (rest.trim() === '' && !rest.includes('\t')) {
          lines.push({ text: '', empty: true });
          p = lineEnd + 1;
          if (lineEnd >= this.src.length) break;
          continue;
        }
        break;
      }
      if (this.isDocMarker(p)) break;
      lines.push({ text: rest, empty: rest === '' });
      end = lineEnd;
      p = lineEnd + 1;
      if (lineEnd >= this.src.length) break;
    }
    // Lines after the last content line are trailing breaks.
    let last = -1;
    for (let k = 0; k < lines.length; k++) if (!lines[k].empty) last = k;
    const trailing = lines.length - 1 - last;
    const content = lines.slice(0, last + 1).map((l) => l.text);
    let text: string;
    if (literal) {
      text = content.join('\n');
    } else {
      // Folded: a line break between two lines that start with no space
      // becomes a space, or the empty lines between them; around a
      // more-indented line every break is kept.
      text = '';
      let k = 0;
      while (k < content.length && content[k] === '') {
        text += '\n';
        k++;
      }
      let prevMore = false;
      if (k < content.length) {
        text += content[k];
        prevMore = _FullReader.isSpace(content[k][0]);
        k++;
      }
      while (k < content.length) {
        let empties = 0;
        while (content[k] === '') {
          empties++;
          k++;
        }
        const line = content[k];
        const more = _FullReader.isSpace(line[0]);
        if (!prevMore && !more) text += empties === 0 ? ' ' : '\n'.repeat(empties);
        else text += '\n'.repeat(empties + 1);
        text += line;
        prevMore = more;
        k++;
      }
    }
    if (last >= 0) {
      if (chomp === '') text += '\n';
      else if (chomp === '+') text += '\n' + '\n'.repeat(trailing);
    } else if (chomp === '+') {
      text = '\n'.repeat(lines.length);
    }
    // The reader goes on at the line that ended the scalar.
    this.pos = Math.min(end, this.src.length);
    return {
      kind: 'scalar',
      value: text,
      style: literal ? 'literal' : 'folded',
      start,
      end,
      line: this.lineOf(start),
    };
  }

  // --- flow collections ----------------------------------------------------

  /** Skips spaces, line breaks and comments inside a flow collection. */
  private skipFlow(): void {
    this.pos = this.nextSig(this.pos);
  }

  private parseFlowSeq(): YamlSeqNode {
    const start = this.pos++;
    const node: YamlSeqNode = { kind: 'seq', items: [], start, end: start, line: this.lineOf(start) };
    for (;;) {
      this.skipFlow();
      if (this.pos >= this.src.length) this.fail("Expected ']'.", this.src.length);
      if (this.ch() === ']') {
        this.pos++;
        break;
      }
      let item = this.parseFlowNode();
      this.skipFlow();
      if (this.ch() === ':') {
        // A single-pair mapping: `[key: value]`.
        this.pos++;
        this.skipFlow();
        const value =
          this.ch() === ',' || this.ch() === ']'
            ? this.emptyScalar(this.pos, null)
            : this.parseFlowNode();
        item = {
          kind: 'map',
          entries: [{ key: item, value }],
          start: item.start,
          end: value.end,
          line: item.line,
        };
        this.skipFlow();
      }
      node.items.push(item);
      if (this.ch() === ',') {
        this.pos++;
        continue;
      }
      if (this.ch() === ']') continue;
      if (this.pos >= this.src.length) this.fail("Expected ']'.", this.src.length);
      this.fail("Expected ',' or ']'.");
    }
    node.end = this.pos;
    return node;
  }

  private parseFlowMap(): YamlMapNode {
    const start = this.pos++;
    const node: YamlMapNode = { kind: 'map', entries: [], start, end: start, line: this.lineOf(start) };
    for (;;) {
      this.skipFlow();
      if (this.pos >= this.src.length) this.fail("Expected '}'.", this.src.length);
      if (this.ch() === '}') {
        this.pos++;
        break;
      }
      if (this.ch() === '?' && _FullReader.isBlank(this.ch(this.pos + 1))) {
        this.fail('Complex keys are not supported.');
      }
      const key =
        this.ch() === ':' ? this.emptyScalar(this.pos, null) : this.parseFlowNode();
      this.skipFlow();
      let value: YamlNode;
      if (this.ch() === ':') {
        this.pos++;
        this.skipFlow();
        value =
          this.ch() === ',' || this.ch() === '}'
            ? this.emptyScalar(this.pos, null)
            : this.parseFlowNode();
        this.skipFlow();
      } else {
        value = this.emptyScalar(key.end, null);
      }
      for (const e of node.entries) {
        if (_nodeEqual(e.key, key)) this.fail('Duplicate mapping key.', key.start);
      }
      node.entries.push({ key, value });
      if (this.ch() === ',') {
        this.pos++;
        continue;
      }
      if (this.ch() === '}') continue;
      if (this.pos >= this.src.length) this.fail("Expected '}'.", this.src.length);
      this.fail("Expected ',' or '}'.");
    }
    node.end = this.pos;
    return node;
  }

  /** A node inside a flow collection. */
  private parseFlowNode(): YamlNode {
    const props = this.parseProps();
    this.skipFlow();
    const c = this.ch();
    if (c === '' ) this.fail('Unexpected end of input.', this.src.length);
    if (c === ',' || c === ']' || c === '}') {
      return this.emptyScalar(this.pos, props);
    }
    if (c === '[') return this.finish(this.parseFlowSeq(), props);
    if (c === '{') return this.finish(this.parseFlowMap(), props);
    if (c === '*') return this.parseAlias(props);
    if (c === '"' || c === "'") return this.finish(this.parseQuoted(), props);
    if ((c === '-' || c === '?' || c === ':') && _FullReader.isBlank(this.ch(this.pos + 1))) {
      this.fail(`Unexpected "${c}".`);
    }
    if ('#&!|>%@`'.includes(c)) this.fail(`Unexpected character "${c}".`);
    const start = this.pos;
    let seg = this.scanPlainLine(start, true);
    if (seg.end === start) this.fail('Expected a scalar.', start);
    let text = this.src.slice(start, seg.end);
    let end = seg.end;
    while (seg.stop === 'eol') {
      let i = seg.at;
      let breaks = 0;
      while (i < this.src.length && (this.src[i] === '\n' || this.src[i] === '\r' || _FullReader.isSpace(this.src[i]))) {
        if (this.src[i] === '\n') breaks++;
        i++;
      }
      if (i >= this.src.length) break;
      const d = this.src[i];
      if (d === '#' || _FLOW_INDICATORS.includes(d) || (d === ':' && _FullReader.isBlank(this.ch(i + 1)))) break;
      const next = this.scanPlainLine(i, true);
      if (next.end === i) break;
      text += breaks === 1 ? ' ' : '\n'.repeat(breaks - 1);
      text += this.src.slice(i, next.end);
      end = next.end;
      seg = next;
    }
    this.pos = end;
    return this.finish<YamlScalarNode>(
      {
        kind: 'scalar',
        value: _typedPlain(text) as YamlReviewScalar,
        style: 'plain',
        start,
        end,
        line: this.lineOf(start),
      },
      props,
    );
  }
}

/** Whether two key nodes hold equal values (a duplicate key). */
function _nodeEqual(a: YamlNode, b: YamlNode): boolean {
  if (a.kind !== b.kind) return false;
  if (a.kind === 'scalar' && b.kind === 'scalar') {
    const x = a.value instanceof YamlFloat ? a.value.value : a.value;
    const y = b.value instanceof YamlFloat ? b.value.value : b.value;
    if (typeof x !== typeof y && !(typeof x === 'number' && typeof y === 'number')) return false;
    return x === y || (typeof x === 'number' && typeof y === 'number' && Number.isNaN(x) && Number.isNaN(y));
  }
  if (a.kind === 'seq' && b.kind === 'seq') {
    return a.items.length === b.items.length && a.items.every((n, i) => _nodeEqual(n, b.items[i]));
  }
  if (a.kind === 'map' && b.kind === 'map') {
    return (
      a.entries.length === b.entries.length &&
      a.entries.every((e) => b.entries.some((f) => _nodeEqual(e.key, f.key) && _nodeEqual(e.value, f.value)))
    );
  }
  return false;
}

/**
 * Reads one YAML 1.2 document into its nodes, each with its place in `text`
 * (the core schema; an alias is the anchored node itself; an empty text is a
 * null scalar at offset 0). Throws a {@link YamlSyntaxError} naming the line
 * where the text stops reading.
 */
export function parseYamlNode(text: string): YamlNode {
  return new _FullReader(text).parseDocument();
}
