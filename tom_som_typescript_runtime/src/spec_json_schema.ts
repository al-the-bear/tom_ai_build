/**
 * The JSON Schemas of embedded sections (SOM §11.3 rule 7): where a schema is
 * found ({@link SpecSchemaResolver}), a checker of the keywords the bundled
 * schemas use ({@link SpecJsonSchemaChecker}), and the key order a schema
 * declares ({@link SpecSchemaView}), which the canonical writing follows — a
 * line-for-line port of `tom_som_dart_runtime/lib/src/spec_json_schema.dart`,
 * so the conformance cases decide both.
 *
 * No dependency: the checker is hand-written. A schema is read into the
 * embedded data model with every JSON object a `Map<string, unknown>`, so the
 * order of its `properties` survives (a plain object would move integer-like
 * keys to the front).
 *
 * **Versions.** A schema's version is part of its `$id`
 * (`…/schemas/<id>/<version>/<id>.schema.json`), so an older or newer version
 * of a schema is simply another `$id`: it is resolved like any other, and
 * found when an override folder or the bundled copies hold it.
 */

import * as fs from 'fs';
import * as nodePath from 'path';
import { fileURLToPath, pathToFileURL } from 'url';

import { specBundledJsonSchemas } from './spec_bundled_schemas';
import { YamlFloat, formatYamlFloat } from './yaml';

/* eslint-disable @typescript-eslint/no-explicit-any */

// ---------------------------------------------------------------------------
// The data model: JSON with ordered objects
// ---------------------------------------------------------------------------

/** Whether `v` is a number of the data model: `number`, `bigint` or a whole
 *  float ({@link YamlFloat}). */
export function isJsonNumber(v: unknown): v is number | bigint | YamlFloat {
  return typeof v === 'number' || typeof v === 'bigint' || v instanceof YamlFloat;
}

/** The numeric value of a data-model number. */
export function jsonNumberValue(v: number | bigint | YamlFloat): number {
  return v instanceof YamlFloat ? v.value : Number(v);
}

/**
 * `text` (JSON) read with every object a `Map<string, unknown>` in the order
 * written, every whole number written with a fraction or exponent a
 * {@link YamlFloat}. Throws a `SyntaxError` for text that is not JSON.
 */
export function parseOrderedJson(text: string): unknown {
  // Validated by the engine first, so the reader below may trust the syntax.
  JSON.parse(text);
  let i = 0;
  const ws = (): void => {
    while (i < text.length && ' \t\n\r'.includes(text[i])) i++;
  };
  const value = (): unknown => {
    ws();
    const c = text[i];
    if (c === '{') {
      i++;
      const m = new Map<string, unknown>();
      ws();
      if (text[i] === '}') {
        i++;
        return m;
      }
      for (;;) {
        ws();
        const k = value() as string;
        ws();
        i++; // ':'
        m.set(k, value());
        ws();
        if (text[i++] === '}') return m;
      }
    }
    if (c === '[') {
      i++;
      const a: unknown[] = [];
      ws();
      if (text[i] === ']') {
        i++;
        return a;
      }
      for (;;) {
        a.push(value());
        ws();
        if (text[i++] === ']') return a;
      }
    }
    if (c === '"') {
      let j = i + 1;
      while (text[j] !== '"') j += text[j] === '\\' ? 2 : 1;
      const s = JSON.parse(text.slice(i, j + 1)) as string;
      i = j + 1;
      return s;
    }
    if (text.startsWith('true', i)) {
      i += 4;
      return true;
    }
    if (text.startsWith('false', i)) {
      i += 5;
      return false;
    }
    if (text.startsWith('null', i)) {
      i += 4;
      return null;
    }
    const m = /^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][-+]?[0-9]+)?/.exec(text.slice(i));
    const literal = (m as RegExpExecArray)[0];
    i += literal.length;
    const n = Number(literal);
    if (m![2] === undefined && m![3] === undefined) return n;
    return Number.isInteger(n) ? new YamlFloat(n) : n;
  };
  return value();
}

/**
 * `v` as compact JSON, as Dart's `jsonEncode` writes it: a `Map` as an object
 * in its key order, a whole float with `.0`.
 */
export function jsonText(v: unknown): string {
  if (v === null || v === undefined) return 'null';
  if (typeof v === 'boolean') return v ? 'true' : 'false';
  if (typeof v === 'string') return JSON.stringify(v);
  if (typeof v === 'bigint') return v.toString();
  if (v instanceof YamlFloat) return formatYamlFloat(v.value);
  if (typeof v === 'number') return Number.isFinite(v) ? String(v) : 'null';
  if (Array.isArray(v)) return `[${v.map(jsonText).join(',')}]`;
  if (v instanceof Map) {
    return `{${Array.from(v.entries())
      .map(([k, x]) => `${JSON.stringify(String(k))}:${jsonText(x)}`)
      .join(',')}}`;
  }
  if (typeof v === 'object') {
    return `{${Object.entries(v as Record<string, unknown>)
      .map(([k, x]) => `${JSON.stringify(k)}:${jsonText(x)}`)
      .join(',')}}`;
  }
  return JSON.stringify(v);
}

function _escapePointer(key: string): string {
  return key.replace(/~/g, '~0').replace(/\//g, '~1');
}

function _isMap(v: unknown): v is Map<string, unknown> {
  return v instanceof Map;
}

// ---------------------------------------------------------------------------
// Resolving
// ---------------------------------------------------------------------------

/** A JSON Schema {@link SpecSchemaResolver} found. */
export class SpecResolvedSchema {
  /** The decoded schema: a JSON object (`Map<string, unknown>`) or a boolean
   *  schema. */
  readonly schema: unknown;

  /** The URI the schema is known by: its `$id` (without a fragment), else the
   *  `file:` URI of the file it was read from. A `$ref` in it resolves
   *  against this URI. */
  readonly uri: string;

  /** Where it was found: `override` (an override folder), `bundled` (the
   *  copies bundled with the runtime) or `path` (a file named by path). */
  readonly source: string;

  /** The file it was read from; `null` for a bundled copy. */
  readonly file: string | null;

  constructor(init: { schema: unknown; uri: string; source: string; file?: string | null }) {
    this.schema = init.schema;
    this.uri = init.uri;
    this.source = init.source;
    this.file = init.file ?? null;
  }
}

/** Options of {@link SpecSchemaResolver}. */
export interface SpecSchemaResolverInit {
  /** The folders searched for a `$id` before the bundled copies, in order. */
  overrideDirs?: readonly string[];
  /** The folder a relative schema path is read from; default the current
   *  folder. */
  baseDir?: string | null;
  /** The bundled copies, `$id` → JSON text; default
   *  {@link specBundledJsonSchemas}. An empty object resolves from the
   *  override folders and paths alone. */
  bundled?: Readonly<Record<string, string>>;
}

const _SCHEME = /^[A-Za-z][A-Za-z0-9+.-]+:/;

/**
 * Finds the JSON Schemas of embedded sections. It never reads from the
 * network.
 *
 * A `schema` value is resolved as follows:
 *
 * 1. **A `$id`** (a value with a URI scheme of two or more letters,
 *    {@link isSchemaId}) is looked up, the first match winning:
 *    1. in each of {@link overrideDirs}, in order, the published layout
 *       `<dir>/<id>/<version>/<id>.schema.json` — the `$id`'s last three path
 *       segments name the file ({@link overrideRelativePath}), and the file
 *       matches only when its own `$id` is the one asked for;
 *    2. in the bundled copies ({@link specBundledJsonSchemas}), by `$id`.
 *
 *    A `file:` URI is read from its file.
 * 2. **A path** is read relative to {@link baseDir} (the DocSpecs schema
 *    file's folder; the current folder when none is given).
 *
 * A `$ref` to another schema resolves through the same lookup.
 */
export class SpecSchemaResolver {
  /** The folders searched for a `$id` before the bundled copies, in order. */
  readonly overrideDirs: readonly string[];

  /** The folder a relative schema path is read from; `null` reads it from the
   *  current folder. */
  readonly baseDir: string | null;

  /** The bundled copies, `$id` → JSON text. */
  readonly bundled: Readonly<Record<string, string>>;

  private readonly _cache = new Map<string, SpecResolvedSchema | null>();

  constructor(init: SpecSchemaResolverInit = {}) {
    this.overrideDirs = init.overrideDirs ?? [];
    this.baseDir = init.baseDir ?? null;
    this.bundled = init.bundled ?? specBundledJsonSchemas;
  }

  /** The `$id`s of the bundled copies. */
  static get bundledIds(): string[] {
    return Object.keys(specBundledJsonSchemas);
  }

  /** Whether a `schema` value is a `$id`: a URI with a scheme of two or more
   *  letters (so a Windows drive letter `C:` stays a path). */
  static isSchemaId(value: string): boolean {
    return _SCHEME.test(value);
  }

  /** The path below an override folder of the schema `id`: its last three
   *  path segments, `<id>/<version>/<id>.schema.json`. `null` when the `$id`
   *  does not end that way. */
  static overrideRelativePath(id: string): string | null {
    const bare = SpecSchemaResolver.withoutFragment(id);
    let pathPart: string;
    try {
      pathPart = new URL(bare).pathname;
    } catch {
      const q = bare.indexOf('?');
      pathPart = q < 0 ? bare : bare.slice(0, q);
      const scheme = _SCHEME.exec(pathPart);
      if (scheme) pathPart = pathPart.slice(scheme[0].length);
    }
    const segments = pathPart
      .split('/')
      .filter((s) => s !== '')
      .map((s) => {
        try {
          return decodeURIComponent(s);
        } catch {
          return s;
        }
      });
    if (segments.length < 3) return null;
    const last = segments.slice(segments.length - 3);
    if (last[2] !== `${last[0]}.schema.json`) return null;
    return last.join('/');
  }

  /** `uri` without its fragment. */
  static withoutFragment(uri: string): string {
    const hash = uri.indexOf('#');
    return hash < 0 ? uri : uri.slice(0, hash);
  }

  /** Resolves a `schema` value: a `$id` by {@link lookupId}, a path by
   *  reading the file. `null` when it is neither a readable path nor a known
   *  `$id`. */
  resolve(schemaValue: string): SpecResolvedSchema | null {
    const value = schemaValue.trim();
    if (SpecSchemaResolver.isSchemaId(value)) {
      if (value.toLowerCase().startsWith('file:')) {
        try {
          return this.readFile(fileURLToPath(SpecSchemaResolver.withoutFragment(value)), 'path');
        } catch {
          return null;
        }
      }
      return this.lookupId(value);
    }
    const base = this.baseDir ?? process.cwd();
    return this.readFile(value.startsWith('/') ? value : `${base}/${value}`, 'path');
  }

  /** The schema whose `$id` is `id` (a fragment is ignored), from the override
   *  folders or the bundled copies; `null` when none holds it. */
  lookupId(id: string): SpecResolvedSchema | null {
    const key = `id:${SpecSchemaResolver.withoutFragment(id)}`;
    if (this._cache.has(key)) return this._cache.get(key) ?? null;
    const found = this._lookupIdUncached(SpecSchemaResolver.withoutFragment(id));
    this._cache.set(key, found);
    return found;
  }

  private _lookupIdUncached(id: string): SpecResolvedSchema | null {
    const relative = SpecSchemaResolver.overrideRelativePath(id);
    if (relative !== null) {
      for (const dir of this.overrideDirs) {
        const found = this.readFile(`${dir}/${relative}`, 'override');
        const schema = found?.schema;
        if (_isMap(schema) && typeof schema.get('$id') === 'string') {
          if (SpecSchemaResolver.withoutFragment(schema.get('$id') as string) === id) {
            return found;
          }
        }
      }
    }
    if (!Object.prototype.hasOwnProperty.call(this.bundled, id)) return null;
    const decoded = SpecSchemaResolver._decode(this.bundled[id]);
    if (decoded === undefined) return null;
    return new SpecResolvedSchema({ schema: decoded, uri: id, source: 'bundled' });
  }

  /** The schema in the file `path`, known by its `$id` when it has one, else
   *  by the file's URI; `null` when the file is missing or no JSON object or
   *  boolean. */
  readFile(path: string, source = 'path'): SpecResolvedSchema | null {
    const absolute = nodePath.resolve(path);
    const key = `file:${source}:${absolute}`;
    if (this._cache.has(key)) return this._cache.get(key) ?? null;
    let result: SpecResolvedSchema | null = null;
    try {
      if (fs.existsSync(absolute) && fs.statSync(absolute).isFile()) {
        const decoded = SpecSchemaResolver._decode(fs.readFileSync(absolute, 'utf8'));
        if (decoded !== undefined) {
          const id = _isMap(decoded) ? decoded.get('$id') : null;
          result = new SpecResolvedSchema({
            schema: decoded,
            uri:
              typeof id === 'string'
                ? SpecSchemaResolver.withoutFragment(id)
                : pathToFileURL(absolute).href,
            source,
            file: absolute,
          });
        }
      }
    } catch {
      result = null;
    }
    this._cache.set(key, result);
    return result;
  }

  /** The decoded schema; `undefined` when the text is no JSON object or
   *  boolean. */
  private static _decode(text: string): unknown {
    try {
      const decoded = parseOrderedJson(text);
      if (_isMap(decoded) || typeof decoded === 'boolean') return decoded;
    } catch {
      return undefined;
    }
    return undefined;
  }
}

// ---------------------------------------------------------------------------
// Checking
// ---------------------------------------------------------------------------

/**
 * One schema error: the instance's JSON Pointer ({@link pointer}, `''` the
 * root, `/0/provider`), its JSON path ({@link path}, `$`, `$[0].provider`)
 * and the message.
 */
export class SpecJsonSchemaError {
  constructor(
    /** The JSON Pointer of the instance node the error is about. */
    readonly pointer: string,
    /** The DocSpecs JSON path of the same node ({@link specJsonPath}). */
    readonly path: string,
    /** What is wrong, in the checker's words. */
    readonly message: string,
  ) {}

  toString(): string {
    return `${this.path}: ${this.message}`;
  }
}

/**
 * A schema keyword the checker met but does not support. Reported, never
 * silently ignored (`embeddedSchemaUnsupported`).
 */
export class SpecJsonSchemaUnsupported {
  constructor(
    /** The keyword (`patternProperties`), or `format: <name>`, or `items` for
     *  the array form of `items`, or `pattern` for a pattern the regular
     *  expression engine cannot read. */
    readonly keyword: string,
    /** Where it stands: the schema it was reached by (the value named, else
     *  its `$id`), `#`, and the JSON Pointer into that schema. */
    readonly location: string,
  ) {}

  /** The finding's message. */
  get message(): string {
    return `the schema keyword "${this.keyword}" is not supported (at ${this.location})`;
  }
}

/** The result of {@link SpecJsonSchemaChecker.check}. */
export class SpecJsonSchemaResult {
  constructor(
    /** The schema errors, in the checker's order. */
    readonly errors: SpecJsonSchemaError[],
    /** The unsupported keywords met, in the order met, each once. */
    readonly unsupported: SpecJsonSchemaUnsupported[],
  ) {}

  /** Whether the value passed (unsupported keywords aside). */
  get passed(): boolean {
    return this.errors.length === 0;
  }
}

/** One schema document: its root, the URI its `$ref`s resolve against, the
 *  name it is shown by in a finding, and whether it is draft-07. */
class _Resource {
  readonly draft07: boolean;

  constructor(
    readonly root: unknown,
    readonly uri: string,
    readonly display: string,
  ) {
    this.draft07 = _isMap(root) && String(root.get('$schema')).includes('draft-07');
  }
}

/** One schema as the checker walks it: the resource and the node at a JSON
 *  Pointer of it. */
class _Loc {
  constructor(
    readonly res: _Resource,
    readonly node: unknown,
    readonly pointer: string,
  ) {}

  at(key: string, node: unknown): _Loc {
    return new _Loc(this.res, node, `${this.pointer}/${_escapePointer(key)}`);
  }
}

const _SUPPORTED_KEYWORDS: ReadonlySet<string> = new Set([
  '$ref',
  'type',
  'enum',
  'const',
  'minLength',
  'pattern',
  'format',
  'minimum',
  'maximum',
  'minItems',
  'uniqueItems',
  'items',
  'contains',
  'required',
  'minProperties',
  'properties',
  'additionalProperties',
  'propertyNames',
  'allOf',
  'anyOf',
  'oneOf',
  'if',
  'then',
  'else',
]);

const _ANNOTATION_KEYWORDS: ReadonlySet<string> = new Set([
  '$schema',
  '$id',
  'title',
  'description',
  '$defs',
  'default',
  'examples',
  '$comment',
  // The media type of a string's content: `text/markdown` marks a prose
  // field, which takes release change marks (SOM §11.9.3; TD-20).
  'contentMediaType',
]);

const _SUPPORTED_FORMATS: ReadonlySet<string> = new Set(['date', 'uri']);

const _DATE = /^([0-9]{4})-([0-9]{2})-([0-9]{2})$/;
const _URI = /^[A-Za-z][A-Za-z0-9+.-]*:[^\s]*$/;

/**
 * Checks a JSON value against a JSON Schema, supporting exactly the keywords
 * the bundled schemas use:
 *
 * - applicators and references: `$ref` (within a schema, `#/…` JSON
 *   Pointers, and to another schema by `$id` or path, with a fragment),
 *   `allOf`, `anyOf`, `oneOf`, `if` / `then` / `else`, `properties`,
 *   `additionalProperties` (boolean or schema), `propertyNames`, `items` (a
 *   schema), `contains`;
 * - assertions: `type` (a name or a list; `integer` is a number without a
 *   fraction), `enum`, `const`, `minLength` (Unicode code points), `pattern`
 *   (ECMAScript, read as a Unicode regular expression, searched anywhere in
 *   the string), `format` (`date`: `YYYY-MM-DD`, a real calendar date; `uri`:
 *   a scheme, `:`, and no whitespace), `minimum`, `maximum`, `minItems`,
 *   `uniqueItems`, `minProperties`, `required`;
 * - annotations, ignored by design: `$schema`, `$id`, `title`,
 *   `description`, `$defs`, `default`, `examples`, `$comment`,
 *   `contentMediaType`.
 *
 * Every other keyword is reported as unsupported
 * ({@link SpecJsonSchemaResult.unsupported}) where the check meets it, and so
 * is another `format` and the array form of `items`. A schema whose `$schema`
 * names draft-07 reads a `$ref` as replacing its siblings; every other schema
 * applies them beside it (2020-12). A `$id` below a schema's root is an
 * annotation, not a new base URI.
 *
 * **The order of the errors** is part of the cross-runtime contract. At one
 * schema: `$ref`; `type`; `enum`; `const`; for a string `minLength`,
 * `pattern`, `format`; for a number `minimum`, `maximum`; for an array
 * `minItems`, `uniqueItems`, `items` (item by item), `contains`; for an object
 * `required` (in the schema's order), `minProperties`, then each of the
 * value's keys in the value's order — its `properties` schema, else
 * `additionalProperties` — then `propertyNames` key by key; then `allOf`
 * member by member, `anyOf`, `oneOf`, `if` / `then` / `else`. `anyOf` and
 * `oneOf` report one error of their own, never their branches' errors.
 */
export class SpecJsonSchemaChecker {
  /** The keywords the checker evaluates. */
  static readonly supportedKeywords: ReadonlySet<string> = _SUPPORTED_KEYWORDS;

  /** The annotation keywords, ignored by design. */
  static readonly annotationKeywords: ReadonlySet<string> = _ANNOTATION_KEYWORDS;

  /** The formats `format` checks. */
  static readonly supportedFormats: ReadonlySet<string> = _SUPPORTED_FORMATS;

  private readonly _resources = new Map<string, _Resource | null>();
  private readonly _unsupported: SpecJsonSchemaUnsupported[] = [];
  private readonly _unsupportedSeen = new Set<string>();

  /** Creates a checker that follows `$ref`s through `resolver`. */
  constructor(readonly resolver: SpecSchemaResolver) {}

  /**
   * The first `$ref` reachable from `root` (transitively, through the other
   * schemas it names) that resolves to no schema, as a message naming it;
   * `null` when every one resolves. `name` is the `schema` value `root` was
   * found by.
   */
  missingReference(root: SpecResolvedSchema, name: string): string | null {
    const start = this._resource(root, name);
    const pending: _Resource[] = [start];
    const seen = new Set<string>([start.uri]);
    while (pending.length > 0) {
      const res = pending.shift() as _Resource;
      for (const ref of SpecJsonSchemaChecker._references(res.root)) {
        const target = this._resolveRef(res, ref);
        if (target === null) {
          return (
            `the schema ${name} refers to ${ref}, which is neither a ` +
            'readable path nor a known $id'
          );
        }
        if (!seen.has(target.res.uri)) {
          seen.add(target.res.uri);
          pending.push(target.res);
        }
      }
    }
    return null;
  }

  /** Checks `instance` against `root` (found by the `schema` value `name`). */
  check(instance: unknown, root: SpecResolvedSchema, name: string): SpecJsonSchemaResult {
    this._unsupported.length = 0;
    this._unsupportedSeen.clear();
    const res = this._resource(root, name);
    const errors: SpecJsonSchemaError[] = [];
    this._validate(new _Loc(res, res.root, ''), instance, '', instance, errors);
    return new SpecJsonSchemaResult(errors, this._unsupported.slice());
  }

  /** @internal The resource of a root schema. */
  _resource(schema: SpecResolvedSchema, name: string): _Resource {
    const key = `root:${schema.uri}`;
    let res = this._resources.get(key);
    if (res === undefined || res === null) {
      res = new _Resource(schema.schema, schema.uri, name);
      this._resources.set(key, res);
    }
    return res;
  }

  /** The `$ref` strings of `node` (every object at any depth; `enum` and
   *  `const` hold data and are skipped), in document order. */
  private static _references(node: unknown): string[] {
    const out: string[] = [];
    const walk = (n: unknown): void => {
      if (_isMap(n)) {
        const ref = n.get('$ref');
        if (typeof ref === 'string') out.push(ref);
        for (const [k, v] of n) {
          if (k === 'enum' || k === 'const') continue;
          walk(v);
        }
      } else if (Array.isArray(n)) {
        n.forEach(walk);
      }
    };
    walk(node);
    return out;
  }

  /** @internal The schema a `$ref` `ref` in `from` names, or `null` when its
   *  document or its fragment resolves to nothing. */
  _resolveRef(from: _Resource, ref: string): _Loc | null {
    const hash = ref.indexOf('#');
    const docPart = hash < 0 ? ref : ref.slice(0, hash);
    const fragment = hash < 0 ? '' : ref.slice(hash + 1);
    let res: _Resource | null;
    if (docPart === '') {
      res = from;
    } else {
      let absolute: string;
      try {
        absolute = SpecSchemaResolver.withoutFragment(new URL(docPart, from.uri).href);
      } catch {
        try {
          absolute = SpecSchemaResolver.withoutFragment(new URL(docPart).href);
        } catch {
          return null;
        }
      }
      if (this._resources.has(absolute)) {
        res = this._resources.get(absolute) ?? null;
      } else {
        let found: SpecResolvedSchema | null;
        if (absolute.startsWith('file:')) {
          try {
            found = this.resolver.readFile(fileURLToPath(absolute));
          } catch {
            found = null;
          }
        } else {
          found = this.resolver.lookupId(absolute);
        }
        res = found === null ? null : new _Resource(found.schema, found.uri, absolute);
        this._resources.set(absolute, res);
      }
      if (res === null) return null;
    }
    if (fragment === '') return new _Loc(res, res.root, '');
    if (!fragment.startsWith('/')) return null;
    let node: unknown = res.root;
    let pointer = '';
    for (const raw of fragment.slice(1).split('/')) {
      let key: string;
      try {
        key = decodeURIComponent(raw.replace(/~1/g, '/').replace(/~0/g, '~'));
      } catch {
        return null;
      }
      pointer = `${pointer}/${_escapePointer(key)}`;
      if (_isMap(node) && node.has(key)) {
        node = node.get(key);
      } else if (Array.isArray(node) && /^[+-]?[0-9]+$/.test(key)) {
        const i = parseInt(key, 10);
        if (i < 0 || i >= node.length) return null;
        node = node[i];
      } else {
        return null;
      }
    }
    return new _Loc(res, node, pointer);
  }

  private _unsupportedAt(loc: _Loc, keyword: string): void {
    const location = `${loc.res.display}#${loc.pointer}`;
    const key = `${location} ${keyword}`;
    if (!this._unsupportedSeen.has(key)) {
      this._unsupportedSeen.add(key);
      this._unsupported.push(new SpecJsonSchemaUnsupported(keyword, location));
    }
  }

  /** Whether `instance` passes `loc` (errors discarded). */
  private _passes(loc: _Loc, instance: unknown, pointer: string, root: unknown): boolean {
    const errors: SpecJsonSchemaError[] = [];
    this._validate(loc, instance, pointer, root, errors);
    return errors.length === 0;
  }

  private _validate(
    loc: _Loc,
    instance: unknown,
    pointer: string,
    root: unknown,
    errors: SpecJsonSchemaError[],
  ): void {
    const schema = loc.node;
    const error = (message: string, at?: string): void => {
      const p = at ?? pointer;
      errors.push(new SpecJsonSchemaError(p, specJsonPath(p, root), message));
    };

    if (typeof schema === 'boolean') {
      if (!schema) error('No value is allowed by this false schema.');
      return;
    }
    if (!_isMap(schema)) return;

    const ref = schema.get('$ref');
    const refOnly = typeof ref === 'string' && loc.res.draft07;
    if (!refOnly) {
      for (const k of schema.keys()) {
        if (!_SUPPORTED_KEYWORDS.has(k) && !_ANNOTATION_KEYWORDS.has(k)) {
          this._unsupportedAt(loc, k);
        }
      }
    }
    if (typeof ref === 'string') {
      const target = this._resolveRef(loc.res, ref);
      if (target !== null) this._validate(target, instance, pointer, root, errors);
      if (refOnly) return;
    }

    // type
    const type = schema.get('type');
    if (type !== undefined && type !== null) {
      const types = Array.isArray(type) ? type.map((t) => _dartString(t)) : [_dartString(type)];
      if (!types.some((t) => SpecJsonSchemaChecker._isType(instance, t))) {
        error(`Expected ${types.join(' or ')}; received ${SpecJsonSchemaChecker._typeName(instance)}.`);
      }
    }
    // enum, const
    const enumValues = schema.get('enum');
    if (Array.isArray(enumValues) && !enumValues.some((e) => SpecJsonSchemaChecker._equal(e, instance))) {
      error(`Value must be one of ${jsonText(enumValues)}.`);
    }
    if (schema.has('const') && !SpecJsonSchemaChecker._equal(schema.get('const'), instance)) {
      error(`Value must equal ${jsonText(schema.get('const'))}.`);
    }
    // strings
    if (typeof instance === 'string') {
      const minLength = schema.get('minLength');
      if (isJsonNumber(minLength)) {
        const length = Array.from(instance).length;
        const min = jsonNumberValue(minLength);
        if (length < min) {
          error(
            `Text must contain at least ${_number(min)} ` +
              `${min === 1 ? 'Unicode character' : 'Unicode characters'}; ` +
              `received ${length}.`,
          );
        }
      }
      const pattern = schema.get('pattern');
      if (typeof pattern === 'string') {
        let re: RegExp | null = null;
        try {
          re = new RegExp(pattern, 'u');
        } catch {
          this._unsupportedAt(loc.at('pattern', pattern), 'pattern');
        }
        if (re !== null && !re.test(instance)) {
          error(`Text must match the pattern ${jsonText(pattern)}.`);
        }
      }
      const format = schema.get('format');
      if (typeof format === 'string') {
        if (!_SUPPORTED_FORMATS.has(format)) {
          this._unsupportedAt(loc, `format: ${format}`);
        } else if (!SpecJsonSchemaChecker._formatHolds(format, instance)) {
          error(`Text must be a valid ${jsonText(format)} value.`);
        }
      }
    } else if (
      typeof schema.get('format') === 'string' &&
      !_SUPPORTED_FORMATS.has(schema.get('format') as string)
    ) {
      this._unsupportedAt(loc, `format: ${schema.get('format')}`);
    }
    // numbers
    if (isJsonNumber(instance)) {
      const value = jsonNumberValue(instance);
      const minimum = schema.get('minimum');
      if (isJsonNumber(minimum) && value < jsonNumberValue(minimum)) {
        error(
          `Number must be at least ${_number(jsonNumberValue(minimum))}; ` +
            `received ${_number(value, instance)}.`,
        );
      }
      const maximum = schema.get('maximum');
      if (isJsonNumber(maximum) && value > jsonNumberValue(maximum)) {
        error(
          `Number must be at most ${_number(jsonNumberValue(maximum))}; ` +
            `received ${_number(value, instance)}.`,
        );
      }
    }
    // arrays
    if (Array.isArray(instance)) {
      const minItems = schema.get('minItems');
      if (isJsonNumber(minItems) && instance.length < jsonNumberValue(minItems)) {
        const min = jsonNumberValue(minItems);
        error(
          `Array must contain at least ${_number(min)} ` +
            `${min === 1 ? 'item' : 'items'}; received ${instance.length}.`,
        );
      }
      if (schema.get('uniqueItems') === true) {
        outer: for (let i = 0; i < instance.length; i++) {
          for (let j = i + 1; j < instance.length; j++) {
            if (SpecJsonSchemaChecker._equal(instance[i], instance[j])) {
              error(`Array items must be unique; indexes ${i} and ${j} contain equal values.`);
              break outer;
            }
          }
        }
      }
      const items = schema.get('items');
      if (Array.isArray(items)) {
        this._unsupportedAt(loc, 'items');
      } else if (_isMap(items) || typeof items === 'boolean') {
        for (let i = 0; i < instance.length; i++) {
          this._validate(loc.at('items', items), instance[i], `${pointer}/${i}`, root, errors);
        }
      }
      const contains = schema.get('contains');
      if (_isMap(contains) || typeof contains === 'boolean') {
        const at = loc.at('contains', contains);
        let matches = 0;
        for (let i = 0; i < instance.length; i++) {
          if (this._passes(at, instance[i], `${pointer}/${i}`, root)) matches++;
        }
        if (matches === 0) {
          error('Array must contain at least 1 item matching the "contains" schema; 0 matched.');
        }
      }
    }
    // objects
    if (_isMap(instance)) {
      const required = schema.get('required');
      if (Array.isArray(required)) {
        for (const name of required) {
          if (!instance.has(name as string)) {
            error(`Property ${jsonText(name)} is required.`);
          }
        }
      }
      const minProperties = schema.get('minProperties');
      if (isJsonNumber(minProperties) && instance.size < jsonNumberValue(minProperties)) {
        const min = jsonNumberValue(minProperties);
        error(
          `Object must contain at least ${_number(min)} ` +
            `${min === 1 ? 'property' : 'properties'}; received ${instance.size}.`,
        );
      }
      const properties = schema.get('properties');
      const additional = schema.get('additionalProperties');
      for (const [rawKey, value] of instance) {
        const key = String(rawKey);
        const childPointer = `${pointer}/${_escapePointer(key)}`;
        if (_isMap(properties) && properties.has(key)) {
          this._validate(
            loc.at('properties', properties).at(key, properties.get(key)),
            value,
            childPointer,
            root,
            errors,
          );
        } else if (additional === false) {
          error(`Additional property ${jsonText(key)} is not allowed.`);
        } else if (_isMap(additional)) {
          this._validate(loc.at('additionalProperties', additional), value, childPointer, root, errors);
        }
      }
      const propertyNames = schema.get('propertyNames');
      if (_isMap(propertyNames) || typeof propertyNames === 'boolean') {
        for (const rawKey of instance.keys()) {
          const key = String(rawKey);
          const nameErrors: SpecJsonSchemaError[] = [];
          this._validate(loc.at('propertyNames', propertyNames), key, pointer, root, nameErrors);
          for (const e of nameErrors) {
            error(`Property name ${jsonText(key)}: ${e.message}`);
          }
        }
      }
    }
    // combinators
    const allOf = schema.get('allOf');
    if (Array.isArray(allOf)) {
      const at = loc.at('allOf', allOf);
      for (let i = 0; i < allOf.length; i++) {
        this._validate(at.at(`${i}`, allOf[i]), instance, pointer, root, errors);
      }
    }
    const anyOf = schema.get('anyOf');
    if (Array.isArray(anyOf)) {
      const at = loc.at('anyOf', anyOf);
      let any = false;
      for (let i = 0; i < anyOf.length; i++) {
        if (this._passes(at.at(`${i}`, anyOf[i]), instance, pointer, root)) any = true;
      }
      if (!any) {
        error(`Value must match at least one of ${anyOf.length} schemas; none matched.`);
      }
    }
    const oneOf = schema.get('oneOf');
    if (Array.isArray(oneOf)) {
      const at = loc.at('oneOf', oneOf);
      let matches = 0;
      for (let i = 0; i < oneOf.length; i++) {
        if (this._passes(at.at(`${i}`, oneOf[i]), instance, pointer, root)) matches++;
      }
      if (matches !== 1) {
        error(
          `Value must match exactly one of ${oneOf.length} schemas; ` +
            `${matches === 0 ? 'none matched' : 'more than one matched'}.`,
        );
      }
    }
    const ifSchema = schema.get('if');
    if (_isMap(ifSchema) || typeof ifSchema === 'boolean') {
      const branch = this._passes(loc.at('if', ifSchema), instance, pointer, root) ? 'then' : 'else';
      const next = schema.get(branch);
      if (_isMap(next) || typeof next === 'boolean') {
        this._validate(loc.at(branch, next), instance, pointer, root, errors);
      }
    }
  }

  private static _isType(v: unknown, type: string): boolean {
    switch (type) {
      case 'null':
        return v === null || v === undefined;
      case 'boolean':
        return typeof v === 'boolean';
      case 'string':
        return typeof v === 'string';
      case 'array':
        return Array.isArray(v);
      case 'object':
        return _isMap(v);
      case 'number':
        return isJsonNumber(v);
      case 'integer':
        return SpecJsonSchemaChecker._isInteger(v);
      default:
        return false;
    }
  }

  private static _isInteger(v: unknown): boolean {
    if (typeof v === 'bigint' || v instanceof YamlFloat) return true;
    return typeof v === 'number' && Number.isFinite(v) && Number.isInteger(v);
  }

  /** The JSON type name of `v` (`integer` for a number without a fraction). */
  private static _typeName(v: unknown): string {
    if (v === null || v === undefined) return 'null';
    if (typeof v === 'boolean') return 'boolean';
    if (typeof v === 'string') return 'string';
    if (Array.isArray(v)) return 'array';
    if (_isMap(v)) return 'object';
    if (isJsonNumber(v)) return SpecJsonSchemaChecker._isInteger(v) ? 'integer' : 'number';
    return 'value';
  }

  private static _formatHolds(format: string, value: string): boolean {
    switch (format) {
      case 'date': {
        const m = _DATE.exec(value);
        if (m === null) return false;
        const year = parseInt(m[1], 10);
        const month = parseInt(m[2], 10);
        const day = parseInt(m[3], 10);
        if (month < 1 || month > 12 || day < 1) return false;
        const days = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
        const leap = (year % 4 === 0 && year % 100 !== 0) || year % 400 === 0;
        const max = month === 2 && leap ? 29 : days[month - 1];
        return day <= max;
      }
      case 'uri':
        return _URI.test(value);
      default:
        return true;
    }
  }

  /** JSON equality: numbers by value, lists by item, objects by key set. */
  static _equal(a: unknown, b: unknown): boolean {
    if (isJsonNumber(a) && isJsonNumber(b)) return jsonNumberValue(a) === jsonNumberValue(b);
    if (Array.isArray(a) && Array.isArray(b)) {
      if (a.length !== b.length) return false;
      for (let i = 0; i < a.length; i++) {
        if (!SpecJsonSchemaChecker._equal(a[i], b[i])) return false;
      }
      return true;
    }
    if (_isMap(a) && _isMap(b)) {
      if (a.size !== b.size) return false;
      for (const k of a.keys()) {
        if (!b.has(k) || !SpecJsonSchemaChecker._equal(a.get(k), b.get(k))) return false;
      }
      return true;
    }
    return (a ?? null) === (b ?? null);
  }
}

/** A value as Dart's string interpolation prints it (for `type` names). */
function _dartString(v: unknown): string {
  if (typeof v === 'string') return v;
  if (v === null || v === undefined) return 'null';
  return jsonText(v);
}

/** A number as the messages print it: an integral value as a whole number. */
function _number(n: number, original?: unknown): string {
  if (Number.isInteger(n) && Math.abs(n) < 1e15) return String(n);
  if (original instanceof YamlFloat) return formatYamlFloat(original.value);
  if (typeof original === 'bigint') return original.toString();
  return Number.isInteger(n) ? formatYamlFloat(n) : String(n);
}

// ---------------------------------------------------------------------------
// The schema view of the canonical writing
// ---------------------------------------------------------------------------

/**
 * The `contentMediaType` of a prose string (TD-20): a string field whose
 * schema declares it takes release change marks inside an embedded value
 * (SOM §11.9.3).
 */
export const K_SPEC_PROSE_MEDIA_TYPE = 'text/markdown';

/**
 * The view of a schema the canonical writing reads (SOM §11.3 rule 7): the
 * order a schema declares its `properties` in, and the schema of a key or a
 * list item. A view holds every schema that applies at a place — the one
 * there, the targets of its `$ref`s and the members of its `allOf` — so the
 * properties a `$ref`'d schema declares come first, then those of the `allOf`
 * members, then the schema's own.
 */
export class SpecSchemaView {
  private constructor(
    private readonly _checker: SpecJsonSchemaChecker,
    private readonly _locs: _Loc[],
  ) {}

  /** The view of the whole of `root` (found by the `schema` value `name`). */
  static of(resolver: SpecSchemaResolver, root: SpecResolvedSchema, name: string): SpecSchemaView {
    const checker = new SpecJsonSchemaChecker(resolver);
    const res = checker._resource(root, name);
    return new SpecSchemaView(checker, [new _Loc(res, res.root, '')]);
  }

  /** Every schema applying at this view: each location, then its `$ref`
   *  target (unfolded the same way), then its `allOf` members. */
  private _expanded(): _Loc[] {
    const out: _Loc[] = [];
    const seen = new Set<string>();
    const add = (loc: _Loc, depth: number): void => {
      if (depth > 32) return;
      const node = loc.node;
      if (!_isMap(node)) return;
      const key = `${loc.res.uri}#${loc.pointer}`;
      if (seen.has(key)) return;
      seen.add(key);
      const ref = node.get('$ref');
      if (typeof ref === 'string') {
        const target = this._checker._resolveRef(loc.res, ref);
        if (target !== null) add(target, depth + 1);
        if (loc.res.draft07) return;
      }
      const allOf = node.get('allOf');
      if (Array.isArray(allOf)) {
        for (let i = 0; i < allOf.length; i++) {
          add(loc.at('allOf', allOf).at(`${i}`, allOf[i]), depth + 1);
        }
      }
      out.push(loc);
    };
    for (const loc of this._locs) add(loc, 0);
    return out;
  }

  /** The property names the schemas declare, in declaration order: a
   *  `$ref`'d schema's first, then the `allOf` members', then the schema's
   *  own; each once. */
  get propertyOrder(): string[] {
    const out: string[] = [];
    const seen = new Set<string>();
    for (const loc of this._expanded()) {
      const properties = (loc.node as Map<string, unknown>).get('properties');
      if (!_isMap(properties)) continue;
      for (const key of properties.keys()) {
        if (!seen.has(key)) {
          seen.add(key);
          out.push(key);
        }
      }
    }
    return out;
  }

  /** The view of the value under `key`; `null` when no schema declares it. */
  child(key: string): SpecSchemaView | null {
    const locs: _Loc[] = [];
    for (const loc of this._expanded()) {
      const properties = (loc.node as Map<string, unknown>).get('properties');
      if (_isMap(properties) && properties.has(key)) {
        locs.push(loc.at('properties', properties).at(key, properties.get(key)));
      }
    }
    return locs.length === 0 ? null : new SpecSchemaView(this._checker, locs);
  }

  /**
   * The `contentMediaType` the schemas declare here (the first one, in the
   * order of {@link propertyOrder}); `null` when none does. A string whose
   * schema declares `text/markdown` is prose: it takes release change marks
   * (SOM §11.9.3, *Embedded values*; {@link K_SPEC_PROSE_MEDIA_TYPE}).
   */
  get contentMediaType(): string | null {
    for (const loc of this._expanded()) {
      const v = (loc.node as Map<string, unknown>).get('contentMediaType');
      if (typeof v === 'string') return v;
    }
    return null;
  }

  /** Whether the schemas declare this place prose ({@link contentMediaType} `text/markdown`). */
  get isProse(): boolean {
    return this.contentMediaType === K_SPEC_PROSE_MEDIA_TYPE;
  }

  /** The view of a list item; `null` when no schema declares `items`. */
  get items(): SpecSchemaView | null {
    const locs: _Loc[] = [];
    for (const loc of this._expanded()) {
      const items = (loc.node as Map<string, unknown>).get('items');
      if (_isMap(items)) locs.push(loc.at('items', items));
    }
    return locs.length === 0 ? null : new SpecSchemaView(this._checker, locs);
  }
}

const _PLAIN_SEGMENT = /^[A-Za-z_][A-Za-z0-9_-]*$/;

/**
 * The DocSpecs JSON path of the JSON Pointer `pointer` into `value`: `$`,
 * `$[0].provider`, `$['a key']` — a list index in brackets, a key matching
 * `[A-Za-z_][A-Za-z0-9_-]*` after a dot, any other key quoted with `'` (a
 * `'` in it escaped as `\'`).
 */
export function specJsonPath(pointer: string, value: unknown): string {
  if (pointer === '') return '$';
  let out = '$';
  let current: unknown = value;
  for (const raw of pointer.slice(1).split('/')) {
    const segment = raw.replace(/~1/g, '/').replace(/~0/g, '~');
    if (Array.isArray(current)) {
      out += `[${segment}]`;
      const index = /^[+-]?[0-9]+$/.test(segment) ? parseInt(segment, 10) : null;
      current = index !== null && index >= 0 && index < current.length ? current[index] : null;
    } else {
      if (_PLAIN_SEGMENT.test(segment)) {
        out += `.${segment}`;
      } else {
        out += `['${segment.replace(/'/g, "\\'")}']`;
      }
      current = _isMap(current) ? current.get(segment) : null;
    }
  }
  return out;
}

/* eslint-enable @typescript-eslint/no-explicit-any */
export type { _Loc as SpecSchemaLocation };
