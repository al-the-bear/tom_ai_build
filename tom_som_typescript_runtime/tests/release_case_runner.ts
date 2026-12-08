#!/usr/bin/env node
/**
 * The release-checks tier of the conformance corpus (`tom_specs_model_rules.md`
 * §2.7, the release document `PRM` and its checks; SOM §11.2 and SOM §12.3,
 * the heading change ids `changes`): `tom_som_conformance/corpus/
 * release_check_cases.json`, its model `release.meta.json`, its documents
 * `release/release.sbp.tomspecs.yaml` and `release/release.prm.tomspecs.yaml`,
 * replayed as the Dart reference (`tom_som_dart_runtime/test/
 * release_case_runner.dart`) replays them: every case's outcome against its
 * `expect` (compared as compact JSON, key order included), and the log of the
 * outcomes — `golden/release/typescript.log` — against the committed file and
 * byte for byte against `golden/release/dart.log`.
 *
 * `UPDATE_RELEASE=1` rewrites `typescript.log` from the outcomes.
 *
 * A case's documents are corpus files, each named in the set by its file
 * name; its `edits` (`formField`, `content`, `embedded`, `changes`, `clear`,
 * `removeItem`) are applied in order before the operation. The case file is
 * read with every JSON object a `Map` in its written order, so an embedded
 * value keeps its key order.
 *
 * Build with `tsc`, then run `node dist/tests/release_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runReleaseTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  K_CHANGE_CATEGORIES,
  K_RELEASE_CATEGORY_TABLE,
  K_RELEASE_KINDS,
  SomMetaTree,
  SpecDocument,
  SpecDocumentSet,
  SpecDocumentSetError,
  SpecModel,
  SpecRelease,
  SpecValidationCode,
  buildSomMetaTree,
  releaseCategoryCondition,
  releaseChecks,
  releaseLineFindings,
  setEmbedded,
  validateDocument,
  yamlEncode,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN_DIR = path.join(_CONFORMANCE, 'golden', 'release');

/** The log format version. */
const _LOG_FORMAT = 1;

type Json = unknown;
type Case = Map<string, Json>;

function _get(m: Json, key: string): Json {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m: Json, key: string): string {
  return _get(m, key) as string;
}

function _strs(v: Json): string[] {
  return (v as Json[]).map((x) => String(x));
}

function _escapeRegExp(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/** What every case of the corpus is replayed with. */
export class ReleaseCaseContext {
  private readonly _trees = new Map<string, SomMetaTree>();

  constructor(
    /** The corpus folder (document paths are relative to it). */
    readonly corpusDir: string,
    /** The model of `release.meta.json`. */
    readonly model: SpecModel,
  ) {}

  /** The tree of `rootType`. */
  tree(rootType: string): SomMetaTree {
    let t = this._trees.get(rootType);
    if (t === undefined) {
      t = buildSomMetaTree(this.model, rootType);
      this._trees.set(rootType, t);
    }
    return t;
  }

  /** The document of the corpus file `file`, read from YAML. */
  load(file: string): SpecDocument {
    const text = fs.readFileSync(path.join(this.corpusDir, file), 'utf8');
    const root = this.model.roots.find((r) =>
      new RegExp(
        `^\\s*${_escapeRegExp(r.sectionId ?? '')} ${_escapeRegExp(r.type)}:`,
        'm',
      ).test(text),
    );
    if (root === undefined) throw new Error(`${file}: no root of the model`);
    return SpecDocument.fromYaml(text, this.tree(root.type));
  }

  /**
   * The documents of `files`, each named by its file name, with `edits`
   * applied; `name`, given for one file, renames its document after the edits.
   */
  documents(files: string[], edits: Json[], name: string | null = null): Map<string, SpecDocument> {
    const docs = new Map<string, SpecDocument>();
    for (const f of files) docs.set(f.split('/').pop() as string, this.load(f));
    for (const e of edits) {
      const d = docs.get(_str(e, 'document'));
      if (d === undefined) throw new Error(`edit of an unknown document ${_str(e, 'document')}`);
      const p = _str(e, 'path');
      switch (_str(e, 'op')) {
        case 'formField':
          d.setFormField(p, _str(e, 'field'), _str(e, 'value'));
          break;
        case 'content':
          d.setContent(p, _str(e, 'value'));
          break;
        case 'embedded':
          setEmbedded(d, p, _get(e, 'value'), { model: this.model });
          break;
        case 'changes':
          d.setChanges(p, _strs(_get(e, 'value')));
          break;
        case 'clear':
          d.removeValuesUnder(p);
          break;
        case 'removeItem':
          d.removeListItem(p);
          break;
        default:
          throw new Error(`unknown edit ${_str(e, 'op')}`);
      }
    }
    if (name !== null) {
      if (docs.size !== 1) throw new Error('a renamed release holds one document');
      return new Map([[name, docs.values().next().value as SpecDocument]]);
    }
    return docs;
  }

  /** The set of `files` with `edits` applied (`name`: see {@link documents}). */
  set(files: string[], edits: Json[], name: string | null = null): SpecDocumentSet {
    return SpecDocumentSet.fromFragments(this.model, this.documents(files, edits, name));
  }
}

function _changesOf(doc: SpecDocument): Map<string, string[]> {
  const out = new Map<string, string[]>();
  for (const p of Array.from(doc.changesPaths).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))) {
    out.set(p, doc.changes(p) as string[]);
  }
  return out;
}

/** The outcome of case `c`, in the shape of its `expect`. */
export function runReleaseCase(c: Case, ctx: ReleaseCaseContext): Map<string, Json> {
  const files = (v: Json): string[] => _strs(v);
  const edits = (v: Json): Json[] => (Array.isArray(v) ? v : []);
  switch (_str(c, 'kind')) {
    case 'categoryTable': {
      const cells: Json[] = [];
      for (const k of K_RELEASE_KINDS) {
        for (const g of K_CHANGE_CATEGORIES) cells.push([k, g, releaseCategoryCondition(k, g)]);
      }
      return new Map<string, Json>([
        ['kinds', K_RELEASE_KINDS],
        ['categories', K_CHANGE_CATEGORIES],
        ['cells', cells],
      ]);
    }
    case 'read': {
      const set = ctx.set(files(_get(c, 'documents')), edits(_get(c, 'edits')));
      const release = SpecRelease.read(set);
      return new Map<string, Json>([['release', release === null ? null : release.toJson()]]);
    }
    case 'checks': {
      const set = ctx.set(files(_get(c, 'documents')), edits(_get(c, 'edits')));
      return new Map<string, Json>([
        [
          'findings',
          releaseChecks(set, { atGate: _get(c, 'atGate') === true }).map((f) => f.toJson()),
        ],
      ]);
    }
    case 'line': {
      const releases = (_get(c, 'releases') as Json[]).map((r) => {
        const name = _get(r, 'name');
        const release = SpecRelease.read(
          ctx.set(
            files(_get(r, 'documents')),
            edits(_get(r, 'edits')),
            typeof name === 'string' ? name : null,
          ),
        );
        if (release === null) throw new Error('a line release without a PRM');
        return release;
      });
      return new Map<string, Json>([
        ['findings', releaseLineFindings(releases).map((f) => f.toJson())],
      ]);
    }
    case 'set': {
      const docs = new Map<string, SpecDocument>();
      for (const d of _get(c, 'documents') as Json[]) {
        docs.set(_str(d, 'name'), ctx.load(_str(d, 'file')));
      }
      try {
        if (_get(c, 'assemble') === true) {
          SpecDocumentSet.fromFragments(ctx.model, docs);
        } else {
          new SpecDocumentSet(ctx.model, docs);
        }
        return new Map<string, Json>([['refused', null]]);
      } catch (e) {
        if (!(e instanceof SpecDocumentSetError)) throw e;
        return new Map<string, Json>([['refused', e.toJson()]]);
      }
    }
    case 'changes': {
      const file = _str(c, 'document');
      const doc = ctx.documents([file], edits(_get(c, 'edits'))).values().next()
        .value as SpecDocument;
      const root = ctx.model.roots.find((r) => doc.hasValuesUnder(r.sectionId as string));
      if (root === undefined) throw new Error(`${file}: no root holds a value`);
      const yaml = yamlEncode(doc, ctx.tree(root.type));
      const markdown = doc.toMarkdown(ctx.model, root.type);
      const fromMd = SpecDocument.fromMarkdown(markdown, ctx.model).document;
      const again = yamlEncode(fromMd, ctx.tree(root.type));
      return new Map<string, Json>([
        ['yaml', yaml],
        ['markdown', markdown],
        ['changes', _changesOf(doc)],
        ['again', again === yaml],
      ]);
    }
    case 'parseChanges': {
      const doc = SpecDocument.fromMarkdown(_str(c, 'markdown'), ctx.model).document;
      return new Map<string, Json>([
        ['changes', _changesOf(doc)],
        ['yaml', yamlEncode(doc, ctx.tree('D00SolutionBlueprint'))],
      ]);
    }
    case 'validate': {
      const doc = ctx
        .documents([_str(c, 'document')], edits(_get(c, 'edits')))
        .values()
        .next().value as SpecDocument;
      return new Map<string, Json>([
        [
          'errors',
          validateDocument(ctx.model, doc)
            .filter((e) => e.code === SpecValidationCode.CHANGES_MALFORMED)
            .map(
              (e) =>
                new Map<string, Json>([
                  ['path', e.path],
                  ['code', e.code],
                  ['message', e.message],
                ]),
            ),
        ],
      ]);
    }
  }
  throw new Error(`unknown case kind ${_str(c, 'kind')}`);
}

// ---------------------------------------------------------------------------
// The log
// ---------------------------------------------------------------------------

/** `s` with `\`, line feed, carriage return and tab escaped. */
function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

function _opt(v: Json): string {
  return v === null || v === undefined ? '-' : _esc(String(v));
}

/** `m`'s entries, whether a `Map` (an outcome) or a plain object. */
function _entries(m: Json): [string, Json][] {
  if (m instanceof Map) return Array.from(m.entries()) as [string, Json][];
  return Object.entries(m as Record<string, Json>);
}

/** `m[key]`, whether a `Map` or a plain object (a `toJson`). */
function _at(m: Json, key: string): Json {
  if (m instanceof Map) return m.get(key);
  return (m as Record<string, Json>)[key];
}

/**
 * The log of every case (its kind and name from `cases`, its outcome from
 * `outcomes`), as `releaseLog` of the Dart runner writes it: a header, then
 * per case a `CASE` line and the lines of its outcome; every line ends with a
 * line feed, fields are tab-separated, text is escaped, a missing value is
 * `-`, a JSON value is compact JSON with its keys in their order.
 */
export function releaseLog(cases: Case[], outcomes: Map<string, Json>[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM release checks — corpus/release_check_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  const findings = (list: Json[]): void => {
    for (const f of list) {
      w(
        `F\t${_at(f, 'code')}\t${_at(f, 'severity')}\t${_opt(_at(f, 'document'))}\t` +
          `${_opt(_at(f, 'path'))}\t${_opt(_at(f, 'field'))}\t${_opt(_at(f, 'concerns'))}\t` +
          `${_opt(_at(f, 'message'))}`,
      );
    }
    w(`COUNT\t${list.length}`);
  };
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const e = outcomes[i];
    const kind = _str(c, 'kind');
    w(`CASE\t${i}\t${kind}\t${_str(c, 'name')}`);
    switch (kind) {
      case 'categoryTable':
        for (const cell of e.get('cells') as Json[][]) {
          w(`CELL\t${cell[0]}\t${cell[1]}\t${_opt(cell[2])}`);
        }
        break;
      case 'read':
        w(`RELEASE\t${jsonText(e.get('release'))}`);
        break;
      case 'checks':
      case 'line':
        findings(e.get('findings') as Json[]);
        break;
      case 'set': {
        const r = e.get('refused');
        w(
          r === null || r === undefined
            ? 'REFUSED\t-'
            : `REFUSED\t${_at(r, 'refusal')}\t${(_at(r, 'documents') as string[]).join(',')}`,
        );
        break;
      }
      case 'changes':
        for (const [key, value] of _entries(e.get('changes'))) {
          w(`CHANGES\t${key}\t${_esc((value as string[]).join(','))}`);
        }
        w(`YAML\t${_esc(e.get('yaml') as string)}`);
        w(`MARKDOWN\t${_esc(e.get('markdown') as string)}`);
        w(`AGAIN\t${e.get('again')}`);
        break;
      case 'parseChanges':
        for (const [key, value] of _entries(e.get('changes'))) {
          w(`CHANGES\t${key}\t${_esc((value as string[]).join(','))}`);
        }
        w(`YAML\t${_esc(e.get('yaml') as string)}`);
        break;
      case 'validate':
        for (const f of e.get('errors') as Json[]) {
          w(`E\t${_at(f, 'path')}\t${_at(f, 'code')}\t${_opt(_at(f, 'message'))}`);
        }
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
 * Replays `release_check_cases.json`: the file's category table against
 * `K_RELEASE_CATEGORY_TABLE`, each case against its `expect`, the log against
 * `golden/release/typescript.log` (rewritten with `UPDATE_RELEASE=1`) and
 * against `golden/release/dart.log`. `check` records each verdict.
 */
export function runReleaseTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const file = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'release_check_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(file, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));

  const table = new Map<string, Json>();
  for (const [k, row] of K_RELEASE_CATEGORY_TABLE) table.set(k, new Map(row));
  const fileTable = _get(file, 'categoryTable');
  check(
    'release.categoryTable == K_RELEASE_CATEGORY_TABLE',
    jsonText(table) === jsonText(fileTable),
    `got ${jsonText(table)} want ${jsonText(fileTable)}`,
  );

  const cases = _get(file, 'cases') as Case[];
  const outcomes: Map<string, Json>[] = [];
  for (const c of cases) {
    const name = `release.${_str(c, 'name')}`;
    let outcome: Map<string, Json>;
    try {
      outcome = runReleaseCase(c, ctx);
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      outcome = new Map();
    }
    outcomes.push(outcome);
    if (outcome.size > 0) {
      const got = jsonText(outcome);
      const want = jsonText(_get(c, 'expect'));
      check(name, got === want, `got ${got} want ${want}`);
    }
  }
  const log = releaseLog(cases, outcomes);
  const ownPath = path.join(_GOLDEN_DIR, 'typescript.log');
  if (process.env.UPDATE_RELEASE === '1') {
    fs.mkdirSync(_GOLDEN_DIR, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'release.log == golden/release/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_RELEASE=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN_DIR, 'dart.log'), 'utf8');
  check('release.log == golden/release/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runReleaseTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} release checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
