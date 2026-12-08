#!/usr/bin/env node
/**
 * The embedded-sections tier of the conformance corpus (SOM §11.3 rule 7,
 * SOM §12.3 rule 8): `tom_som_conformance/corpus/embedded_cases.json`, its model
 * `embedded.meta.json`, its schemas (`embedded_schemas/`, the override folder
 * of every case, and `embedded_override/`, one case's), replayed as the Dart
 * reference (`tom_som_dart_runtime/test/embedded_case_runner.dart`) replays
 * them: every case's outcome against its `expect` (key order aside), and the
 * log of the outcomes — `golden/embedded/typescript.log` — against the
 * committed file and byte for byte against `golden/embedded/dart.log`.
 *
 * `UPDATE_EMBEDDED=1` rewrites `typescript.log` from the outcomes.
 *
 * The case file is read with every JSON object a `Map` in its written order:
 * a value's key order is part of what the canonical writing is checked
 * against, and `JSON.parse` would move integer-like keys (`"1"`) to the front.
 *
 * Build with `tsc`, then run `node dist/tests/embedded_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runEmbeddedTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  DocSpecsSchema,
  DocSpecsValidator,
  SpecDocument,
  SpecDocumentMarkdown,
  SpecEmbeddedBinding,
  SpecEmbeddedContent,
  SpecEmbeddedException,
  SpecEmbeddedFinding,
  SpecModel,
  SpecReviewAnnotations,
  SpecSchemaResolver,
  YamlFloat,
  buildSomMetaTree,
  checkEmbeddedYaml,
  embedded,
  embeddedEntry,
  embeddedSchemaView,
  parseEmbeddedYaml,
  setEmbedded,
  validateDocument,
  writeEmbeddedYaml,
  yamlDecode,
  yamlEncode,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN_DIR = path.join(_CONFORMANCE, 'golden', 'embedded');

/** The log format version. */
const _LOG_FORMAT = 1;

const _PARSER_PREFIX = 'the YAML does not parse: ';

type Json = unknown;
type Case = Map<string, Json>;

function _get(m: Json, key: string): Json {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m: Json, key: string): string {
  return _get(m, key) as string;
}

/** The context the cases run in: the corpus folder, the model and the
 *  file's default override folders. */
interface _Context {
  corpusDir: string;
  model: SpecModel;
  overrideDirs: string[];
  docSpecsSchema: string;
}

function _resolver(c: Case, ctx: _Context): SpecSchemaResolver {
  const own = _get(c, 'overrideDirs');
  const dirs = Array.isArray(own) ? (own as string[]) : ctx.overrideDirs;
  return new SpecSchemaResolver({
    overrideDirs: dirs.map((d) => `${ctx.corpusDir}/${d}`),
    baseDir: ctx.corpusDir,
  });
}

function _content(json: Json): SpecEmbeddedContent {
  return new SpecEmbeddedContent({
    mediaType: (_get(json, 'mediaType') as string | undefined) ?? null,
    schema: (_get(json, 'schema') as string | undefined) ?? null,
    shape: (_get(json, 'shape') as string | undefined) ?? 'value',
    itemKey: (_get(json, 'itemKey') as string | undefined) ?? null,
  });
}

function _finding(f: SpecEmbeddedFinding): Map<string, Json> {
  return new Map<string, Json>([
    ['code', f.code],
    ['line', f.line],
    ['message', f.message.startsWith(_PARSER_PREFIX) ? null : f.message],
  ]);
}

function _obj(entries: [string, Json][]): Map<string, Json> {
  return new Map(entries);
}

function _contentOf(doc: SpecDocument): Map<string, Json> {
  const out = new Map<string, Json>();
  for (const p of Array.from(doc.contentPaths).sort()) out.set(p, doc.content(p));
  return out;
}

function _relative(file: string, dir: string): string {
  const base = path.resolve(dir) + path.sep;
  const abs = path.resolve(file);
  return abs.startsWith(base) ? abs.slice(base.length).split(path.sep).join('/') : abs;
}

/** The outcome of case `c`, in the shape of its `expect`. */
export function runEmbeddedCase(c: Case, ctx: _Context): Map<string, Json> {
  const resolver = _resolver(c, ctx);
  const stored = (): SpecDocument => {
    const doc = new SpecDocument();
    const text = _get(c, 'stored');
    if (typeof text === 'string') doc.setContent(_str(c, 'path'), text);
    return doc;
  };
  switch (_str(c, 'kind')) {
    case 'parse': {
      const p = parseEmbeddedYaml(_str(c, 'text'));
      const out: [string, Json][] = [['ok', p.ok]];
      if (p.ok) out.push(['value', p.value]);
      if (!p.ok) out.push(['errors', p.errors.map(([, l]) => l)]);
      out.push(['commentLine', p.commentLine]);
      if (_get(c, 'lines') === true && p.ok) out.push(['lines', new Map(p.lines)]);
      return _obj(out);
    }
    case 'write': {
      const contentJson = _get(c, 'content');
      const content = contentJson == null ? null : _content(contentJson);
      const value = _get(c, 'value');
      const text = writeEmbeddedYaml(value, embeddedSchemaView(content, resolver));
      const back = parseEmbeddedYaml(text);
      if (!back.ok || !_sameJson(back.value, value)) {
        throw new Error(`${_str(c, 'name')}: the written text does not read back`);
      }
      return _obj([['text', text]]);
    }
    case 'rewrite': {
      const contentJson = _get(c, 'content');
      const content = contentJson == null ? null : _content(contentJson);
      const text = _str(c, 'text');
      const out = writeEmbeddedYaml(
        parseEmbeddedYaml(text).value,
        embeddedSchemaView(content, resolver),
      );
      return _obj([
        ['text', out],
        ['unchanged', out === text],
      ]);
    }
    case 'check': {
      const firstLine = _get(c, 'firstLine');
      return _obj([
        [
          'findings',
          checkEmbeddedYaml(_str(c, 'text'), _content(_get(c, 'content')), {
            resolver,
            sectionId: _str(c, 'sectionId'),
            firstLine: typeof firstLine === 'number' ? firstLine : 1,
          }).map(_finding),
        ],
      ]);
    }
    case 'setEmbedded': {
      const doc = stored();
      const p = _str(c, 'path');
      try {
        setEmbedded(doc, p, _get(c, 'value'), { model: ctx.model, schemas: resolver });
        return _obj([['text', doc.content(p)]]);
      } catch (e) {
        if (!(e instanceof SpecEmbeddedException)) throw e;
        return _obj([
          ['refused', e.code],
          ['findings', e.findings.map(_finding)],
          ['stored', doc.content(p)],
        ]);
      }
    }
    case 'embedded':
      try {
        return _obj([['value', embedded(stored(), _str(c, 'path'))]]);
      } catch (e) {
        if (!(e instanceof SpecEmbeddedException)) throw e;
        return _obj([['error', e.code]]);
      }
    case 'entry':
      return _obj([
        ['entry', embeddedEntry(stored(), _str(c, 'path'), _str(c, 'key'), { model: ctx.model })],
      ]);
    case 'validate': {
      const doc = new SpecDocument();
      for (const [p, t] of _get(c, 'content') as Map<string, Json>) doc.setContent(p, String(t));
      return _obj([
        [
          'errors',
          validateDocument(ctx.model, doc, { schemas: resolver }).map((e) =>
            _obj([
              ['path', e.path],
              ['code', e.code],
              ['line', e.line],
              ['message', e.message.startsWith(_PARSER_PREFIX) ? null : e.message],
              ['warning', e.isWarning],
            ]),
          ),
        ],
      ]);
    }
    case 'yaml': {
      const tree = buildSomMetaTree(ctx.model);
      const decoded = yamlDecode(_str(c, 'yaml'), tree, { schemas: resolver });
      const encoded = yamlEncode(decoded.document, tree, null, null, { schemas: resolver });
      return _obj([
        ['content', _contentOf(decoded.document)],
        ['encoded', encoded],
      ]);
    }
    case 'markdown': {
      const doc = new SpecDocument();
      const result = new SpecDocumentMarkdown(ctx.model, doc).parse(_str(c, 'markdown'));
      doc.applyMarkdownResult(result, true);
      return _obj([
        ['content', _contentOf(doc)],
        ['exported', new SpecDocumentMarkdown(ctx.model, doc).exportRoot(ctx.model.roots[0])],
      ]);
    }
    case 'yamlMarkdown': {
      const tree = buildSomMetaTree(ctx.model);
      const yaml = _str(c, 'yaml');
      const first = yamlDecode(yaml, tree, { schemas: resolver });
      const markdown = new SpecDocumentMarkdown(ctx.model, first.document).exportRoot(
        ctx.model.roots[0],
      );
      const back = new SpecDocument();
      back.applyMarkdownResult(new SpecDocumentMarkdown(ctx.model, back).parse(markdown));
      const again = yamlEncode(back, tree, first.modelVersion, null, { schemas: resolver });
      return _obj([
        ['markdown', markdown],
        ['yaml', again],
        ['unchanged', again === yaml],
      ]);
    }
    case 'docspecs': {
      const schema = DocSpecsSchema.fromYamlText(ctx.docSpecsSchema);
      return _obj([
        [
          'violations',
          new DocSpecsValidator(schema, { schemas: resolver })
            .validateMarkdown(_str(c, 'markdown'))
            .filter((v) => v.rule.startsWith('embedded'))
            .map((v) =>
              _obj([
                ['rule', v.rule],
                ['sectionId', v.sectionId],
                ['line', v.line],
                ['message', v.message.startsWith(_PARSER_PREFIX) ? null : v.message],
                ['warning', v.isWarning],
              ]),
            ),
        ],
      ]);
    }
    case 'docspecsSchema':
      try {
        DocSpecsSchema.fromYamlText(_str(c, 'schema'));
        return _obj([['error', null]]);
      } catch (e) {
        return _obj([['error', e instanceof Error ? e.message : String(e)]]);
      }
    case 'boundWrite': {
      const doc = new SpecDocument();
      for (const [p, t] of _get(c, 'content') as Map<string, Json>) doc.setContent(p, String(t));
      doc.embeddedBinding = new SpecEmbeddedBinding(ctx.model, { schemas: resolver });
      const results: Map<string, Json>[] = [];
      for (const w of _get(c, 'writes') as Map<string, Json>[]) {
        const p = _str(w, 'path');
        try {
          doc.setContent(p, _str(w, 'text'));
          results.push(_obj([['text', doc.content(p)]]));
        } catch (e) {
          if (!(e instanceof SpecEmbeddedException)) throw e;
          results.push(
            _obj([
              ['refused', e.code],
              ['message', e.message.startsWith(_PARSER_PREFIX) ? null : e.message],
            ]),
          );
        }
      }
      return _obj([['results', results]]);
    }
    case 'review': {
      const doc = new SpecDocument();
      for (const [p, t] of _get(c, 'content') as Map<string, Json>) doc.setContent(p, String(t));
      doc.embeddedBinding = new SpecEmbeddedBinding(ctx.model, { schemas: resolver });
      const review = new SpecReviewAnnotations(doc);
      const op = _str(c, 'op');
      const report =
        op === 'acceptAll'
          ? review.acceptAllMarks()
          : op === 'rejectAll'
            ? review.rejectAllMarks()
            : review.removeAllAnnotations();
      return _obj([
        ['applied', report.applied.map((a) => a.path)],
        [
          'refused',
          report.refused.map((r) =>
            _obj([
              ['path', r.path],
              ['code', r.code],
              ['message', r.message],
            ]),
          ),
        ],
        ['content', _contentOf(doc)],
      ]);
    }
    case 'resolve': {
      const found = resolver.resolve(_str(c, 'schema'));
      if (found === null) return _obj([['found', false]]);
      const out: [string, Json][] = [
        ['found', true],
        ['source', found.source],
      ];
      if (found.uri.startsWith('file:')) {
        out.push(['file', _relative(found.file as string, ctx.corpusDir)]);
      } else {
        out.push(['uri', found.uri]);
      }
      if (found.source === 'override') {
        out.push(['file', _relative(found.file as string, ctx.corpusDir)]);
      }
      return _obj(out);
    }
  }
  throw new Error(`unknown case kind ${_str(c, 'kind')}`);
}

function _num(v: Json): number | null {
  if (typeof v === 'number') return v;
  if (typeof v === 'bigint') return Number(v);
  if (v instanceof YamlFloat) return v.value;
  return null;
}

/** JSON equality, key order aside. */
function _sameJson(a: Json, b: Json): boolean {
  const an = _num(a);
  const bn = _num(b);
  if (an !== null || bn !== null) return an === bn;
  if (Array.isArray(a) && Array.isArray(b)) {
    return a.length === b.length && a.every((x, i) => _sameJson(x, b[i]));
  }
  if (a instanceof Map && b instanceof Map) {
    if (a.size !== b.size) return false;
    for (const [k, v] of a) {
      if (!b.has(k) || !_sameJson(v, b.get(k))) return false;
    }
    return true;
  }
  return (a ?? null) === (b ?? null);
}

// ---------------------------------------------------------------------------
// The log
// ---------------------------------------------------------------------------

/** `s` with `\`, line feed, carriage return and tab escaped. */
function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

function _dart(v: Json): string {
  if (typeof v === 'string') return v;
  if (v instanceof YamlFloat) return jsonText(v);
  return String(v);
}

function _opt(v: Json): string {
  return v === null || v === undefined ? '-' : _esc(_dart(v));
}

/**
 * The log of every case (its kind and name from `cases`, its outcome from
 * `outcomes`), as `embeddedLog` of the Dart runner writes it.
 */
export function embeddedLog(cases: Case[], outcomes: Map<string, Json>[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM embedded sections — corpus/embedded_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const e = outcomes[i];
    w(`CASE\t${i}\t${_str(c, 'kind')}\t${_str(c, 'name')}`);
    const findings = (tag: string, list: Json): void => {
      for (const f of (list as Map<string, Json>[] | undefined) ?? []) {
        w(`${tag}\t${_dart(f.get('code') ?? f.get('rule'))}\t${_opt(f.get('line'))}\t${_opt(f.get('message'))}`);
      }
    };
    switch (_str(c, 'kind')) {
      case 'parse':
        w(`OK\t${e.get('ok')}`);
        if (e.get('ok') === true) w(`VALUE\t${jsonText(e.get('value'))}`);
        for (const l of (e.get('errors') as Json[] | undefined) ?? []) w(`ERROR\t${_opt(l)}`);
        w(`COMMENT\t${_opt(e.get('commentLine'))}`);
        if (e.get('lines') instanceof Map) {
          for (const [k, v] of e.get('lines') as Map<string, Json>) {
            w(`LINE\t${k === '' ? '/' : k}\t${_dart(v)}`);
          }
        }
        break;
      case 'write':
        w(`TEXT\t${_esc(e.get('text') as string)}`);
        break;
      case 'rewrite':
        w(`TEXT\t${_esc(e.get('text') as string)}`);
        w(`UNCHANGED\t${e.get('unchanged')}`);
        break;
      case 'check':
        findings('F', e.get('findings'));
        break;
      case 'setEmbedded':
        if (e.has('refused')) {
          w(`REFUSED\t${e.get('refused')}`);
          findings('F', e.get('findings'));
          w(`STORED\t${_opt(e.get('stored'))}`);
        } else {
          w(`TEXT\t${_opt(e.get('text'))}`);
        }
        break;
      case 'embedded':
        if (e.has('error')) w(`ERROR\t${e.get('error')}`);
        else w(`VALUE\t${jsonText(e.get('value'))}`);
        break;
      case 'entry':
        w(`ENTRY\t${jsonText(e.get('entry'))}`);
        break;
      case 'validate':
        for (const f of e.get('errors') as Map<string, Json>[]) {
          w(
            `E\t${f.get('path')}\t${f.get('code')}\t${_opt(f.get('line'))}\t` +
              `${f.get('warning')}\t${_opt(f.get('message'))}`,
          );
        }
        break;
      case 'yaml':
        for (const [k, v] of e.get('content') as Map<string, Json>) w(`C\t${k}\t${_esc(_dart(v))}`);
        w(`ENCODED\t${_esc(e.get('encoded') as string)}`);
        break;
      case 'markdown':
        for (const [k, v] of e.get('content') as Map<string, Json>) w(`C\t${k}\t${_esc(_dart(v))}`);
        w(`EXPORTED\t${_esc(e.get('exported') as string)}`);
        break;
      case 'yamlMarkdown':
        w(`MARKDOWN\t${_esc(e.get('markdown') as string)}`);
        w(`YAML\t${_esc(e.get('yaml') as string)}`);
        w(`UNCHANGED\t${e.get('unchanged')}`);
        break;
      case 'docspecs':
        for (const f of e.get('violations') as Map<string, Json>[]) {
          w(
            `V\t${f.get('rule')}\t${_opt(f.get('sectionId'))}\t${f.get('line')}\t` +
              `${f.get('warning')}\t${_opt(f.get('message'))}`,
          );
        }
        break;
      case 'docspecsSchema':
        w(`ERROR\t${_opt(e.get('error'))}`);
        break;
      case 'boundWrite': {
        const results = e.get('results') as Map<string, Json>[];
        for (let k = 0; k < results.length; k++) {
          const r = results[k];
          if (r.has('refused')) w(`W\t${k}\tREFUSED\t${r.get('refused')}\t${_opt(r.get('message'))}`);
          else w(`W\t${k}\tTEXT\t${_opt(r.get('text'))}`);
        }
        break;
      }
      case 'review':
        for (const p of e.get('applied') as Json[]) w(`APPLIED\t${p}`);
        for (const r of e.get('refused') as Map<string, Json>[]) {
          w(`REFUSED\t${r.get('path')}\t${r.get('code')}\t${_opt(r.get('message'))}`);
        }
        for (const [k, v] of e.get('content') as Map<string, Json>) w(`C\t${k}\t${_esc(_dart(v))}`);
        break;
      case 'resolve':
        w(
          `FOUND\t${e.get('found')}\t${_opt(e.get('source'))}\t${_opt(e.get('uri'))}\t` +
            `${_opt(e.get('file'))}`,
        );
        break;
    }
  }
  return b.join('');
}

// ---------------------------------------------------------------------------
// The tier
// ---------------------------------------------------------------------------

function _firstDiff(actual: string, expected: string): string {
  const a = actual.split('\n');
  const e = expected.split('\n');
  for (let i = 0; i < Math.max(a.length, e.length); i++) {
    if (a[i] !== e[i]) {
      return `first diff at line ${i + 1}: got ${JSON.stringify(a[i] ?? '<EOF>')} want ${JSON.stringify(e[i] ?? '<EOF>')}`;
    }
  }
  return '';
}

/**
 * Replays `embedded_cases.json`: each case against its `expect`, the log
 * against `golden/embedded/typescript.log` (rewritten with
 * `UPDATE_EMBEDDED=1`) and against `golden/embedded/dart.log`. `check`
 * records each verdict.
 */
export function runEmbeddedTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const file = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'embedded_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(file, 'model')), 'utf8'));
  const ctx: _Context = {
    corpusDir: _CORPUS,
    model: SpecModel.fromJson(meta),
    overrideDirs: _get(file, 'overrideDirs') as string[],
    docSpecsSchema: _str(file, 'docspecsSchema'),
  };
  const cases = _get(file, 'cases') as Case[];
  const outcomes: Map<string, Json>[] = [];
  for (const c of cases) {
    const name = `embedded.${_str(c, 'name')}`;
    let outcome: Map<string, Json>;
    try {
      outcome = runEmbeddedCase(c, ctx);
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      outcome = new Map();
    }
    outcomes.push(outcome);
    const expect = _get(c, 'expect');
    if (outcome.size > 0) {
      check(
        name,
        _sameJson(outcome, expect),
        `got ${jsonText(outcome)} want ${jsonText(expect)}`,
      );
    }
  }
  const log = embeddedLog(cases, outcomes);
  const ownPath = path.join(_GOLDEN_DIR, 'typescript.log');
  if (process.env.UPDATE_EMBEDDED === '1') {
    fs.mkdirSync(_GOLDEN_DIR, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'embedded.log == golden/embedded/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_EMBEDDED=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN_DIR, 'dart.log'), 'utf8');
  check('embedded.log == golden/embedded/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runEmbeddedTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} embedded checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
