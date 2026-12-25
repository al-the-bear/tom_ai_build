#!/usr/bin/env node
/**
 * The release-folder tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI, §RCY-PAR-ONE;
 * `tom_specs_model_rules.md` §2.7): `createReleaseFolder` — the base's
 * documents stripped of their heading change ids, the new `PRM` with its
 * release part and the base's open state, and the refusals —
 * `tom_som_conformance/corpus/release_folder_cases.json`, replayed as the Dart
 * reference (`tom_som_dart_runtime/test/release_folder_case_runner.dart`)
 * replays it: every case's outcome against its `expect` (compared as compact
 * JSON, key order included), and the log of the outcomes —
 * `golden/release_folder/typescript.log` — against the committed file and
 * byte for byte against `golden/release_folder/dart.log`.
 *
 * `UPDATE_RELEASE_FOLDER=1` rewrites `typescript.log` from the outcomes.
 *
 * The cases use the release tier's model and documents (`release.meta.json`,
 * `release/release.sbp.tomspecs.yaml`, `release/release.prm.tomspecs.yaml`).
 * A document of a case is `{name, file, edits}`: the corpus file read from
 * YAML, named `name`, its `edits` (`formField`, `embedded`, `raw`, `changes`,
 * `clear`, `addItem`) applied in order. The case file is read with every JSON
 * object a `Map` in its written order, so an embedded value keeps its key
 * order.
 *
 * Build with `tsc`, then run `node dist/tests/release_folder_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runReleaseFolderTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  SpecReleaseFolderBase,
  SpecReleaseFolderRefusal,
  compareReleaseVersions,
  createReleaseFolder,
  releaseVersionBump,
  setEmbedded,
  yamlEncode,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN_DIR = path.join(_CONFORMANCE, 'golden', 'release_folder');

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

function _optStr(m: Json, key: string): string | null {
  const v = _get(m, key);
  return typeof v === 'string' ? v : null;
}

/** The document `d` (`{name, file, edits}`) of a case, read and edited. */
function _load(ctx: ReleaseCaseContext, d: Json): SpecDocument {
  const doc = ctx.load(_str(d, 'file'));
  for (const e of _get(d, 'edits') as Json[]) {
    const p = _str(e, 'path');
    switch (_str(e, 'op')) {
      case 'formField':
        doc.setFormField(p, _str(e, 'field'), _str(e, 'value'));
        break;
      case 'embedded':
        setEmbedded(doc, p, _get(e, 'value'), { model: ctx.model });
        break;
      case 'raw': {
        const binding = doc.embeddedBinding;
        doc.embeddedBinding = null;
        doc.setContent(p, _str(e, 'value'));
        doc.embeddedBinding = binding;
        break;
      }
      case 'changes':
        doc.setChanges(p, (_get(e, 'value') as Json[]).map((x) => String(x)));
        break;
      case 'clear':
        doc.removeValuesUnder(p);
        break;
      case 'addItem':
        doc.addListItem(p, _str(e, 'sectionId'));
        break;
      default:
        throw new Error(`unknown edit ${_str(e, 'op')}`);
    }
  }
  return doc;
}

function _yaml(ctx: ReleaseCaseContext, doc: SpecDocument): string {
  const root = ctx.model.roots.find((r) => doc.hasValuesUnder(r.sectionId as string));
  if (root === undefined) throw new Error('a document without a root');
  return yamlEncode(doc, ctx.tree(root.type));
}

/** The outcome of case `c`, in the shape of its `expect`. */
export function runReleaseFolderCase(c: Case, ctx: ReleaseCaseContext): Map<string, Json> {
  switch (_str(c, 'kind')) {
    case 'versions': {
      const rows = (_get(c, 'pairs') as Json[][]).map((p) => {
        const base = p[0] as string;
        const version = p[1] as string;
        const order = compareReleaseVersions(version, base);
        return [
          base,
          version,
          order < 0 ? 'below' : order === 0 ? 'equal' : 'above',
          releaseVersionBump(base, version),
        ];
      });
      return new Map<string, Json>([['rows', rows]]);
    }
    case 'create': {
      const request = _get(c, 'request');
      const b = _get(c, 'base');
      const base =
        b instanceof Map
          ? new SpecReleaseFolderBase({
              documents: new Map(
                (_get(b, 'documents') as Json[]).map((d) => [_str(d, 'name'), _load(ctx, d)]),
              ),
              prmName: _str(_get(b, 'prm'), 'name'),
              prm: _load(ctx, _get(b, 'prm')),
            })
          : null;
      const releases = (_get(c, 'releases') as Json[]).map((r) => {
        const release = SpecRelease.read(
          new SpecDocumentSet(ctx.model, [[_str(r, 'name'), _load(ctx, r)]]),
        );
        if (release === null) throw new Error('a release without a PRM');
        return release;
      });
      try {
        const folder = createReleaseFolder(ctx.model, {
          product: _str(request, 'product'),
          version: _str(request, 'version'),
          kind: _str(request, 'kind'),
          line: _optStr(request, 'line'),
          prmName: _optStr(request, 'prmName'),
          date: _optStr(request, 'date'),
          author: _optStr(request, 'author'),
          base,
          releases,
        });
        const documents = new Map<string, Json>();
        for (const [key, value] of folder.documents) documents.set(key, _yaml(ctx, value));
        return new Map<string, Json>([
          ['refused', null],
          ['folder', folder.toJson()],
          ['documents', documents],
          ['prm', _yaml(ctx, folder.prm)],
        ]);
      } catch (e) {
        if (!(e instanceof SpecReleaseFolderRefusal)) throw e;
        return new Map<string, Json>([
          ['refused', e.toJson()],
          ['folder', null],
          ['documents', null],
          ['prm', null],
        ]);
      }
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

/** `m`'s entries, whether a `Map` or a plain object. */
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
 * `outcomes`), as `releaseFolderLog` of the Dart runner writes it: a header,
 * then per case a `CASE` line and the lines of its outcome; every line ends
 * with a line feed, fields are tab-separated, text is escaped, a missing value
 * is `-`, a list is joined with `,`, a JSON value is compact JSON with its keys
 * in their order.
 */
export function releaseFolderLog(cases: Case[], outcomes: Map<string, Json>[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM release folders — corpus/release_folder_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  const ids = (v: Json): string => ((v as Json[]).length === 0 ? '-' : (v as Json[]).join(','));
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const e = outcomes[i];
    const kind = _str(c, 'kind');
    w(`CASE\t${i}\t${kind}\t${_str(c, 'name')}`);
    switch (kind) {
      case 'versions': {
        const rows = e.get('rows') as Json[][];
        for (const r of rows) w(`VERSION\t${r[0]}\t${r[1]}\t${r[2]}\t${_opt(r[3])}`);
        w(`COUNT\t${rows.length}`);
        break;
      }
      case 'create': {
        const r = e.get('refused');
        if (r !== null && r !== undefined) {
          w(`REFUSED\t${_at(r, 'code')}\t${_opt(_at(r, 'concerns'))}\t${_opt(_at(r, 'message'))}`);
          const set = _at(r, 'set');
          if (set !== null && set !== undefined) w(`SET\t${jsonText(set)}`);
          break;
        }
        w('REFUSED\t-');
        const f = e.get('folder');
        for (const [key, value] of _entries(_at(f, 'release'))) w(`RELEASE\t${key}\t${_opt(value)}`);
        for (const k of ['carried', 'left']) {
          for (const [key, value] of _entries(_at(f, k))) {
            w(`${k.toUpperCase()}\t${key}\t${ids(value)}`);
          }
        }
        for (const [key, value] of _entries(_at(f, 'stripped'))) {
          w(`STRIPPED\t${key}\t${ids(value)}`);
        }
        const docs = _entries(e.get('documents'));
        for (const [key, value] of docs) w(`DOCUMENT\t${key}\t${_esc(value as string)}`);
        w(`COUNT\t${docs.length}`);
        w(`PRM\t${_at(f, 'prm')}\t${_esc(e.get('prm') as string)}`);
        break;
      }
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
 * Replays `release_folder_cases.json`: each case against its `expect`, the
 * log against `golden/release_folder/typescript.log` (rewritten with
 * `UPDATE_RELEASE_FOLDER=1`) and against `golden/release_folder/dart.log`.
 * `check` records each verdict.
 */
export function runReleaseFolderTier(
  check: (name: string, ok: boolean, detail?: string) => void,
): void {
  const file = parseOrderedJson(
    fs.readFileSync(path.join(_CORPUS, 'release_folder_cases.json'), 'utf8'),
  );
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(file, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));

  const cases = _get(file, 'cases') as Case[];
  const outcomes: Map<string, Json>[] = [];
  for (const c of cases) {
    const name = `releaseFolder.${_str(c, 'name')}`;
    let outcome: Map<string, Json>;
    try {
      outcome = runReleaseFolderCase(c, ctx);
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
  const log = releaseFolderLog(cases, outcomes);
  const ownPath = path.join(_GOLDEN_DIR, 'typescript.log');
  if (process.env.UPDATE_RELEASE_FOLDER === '1') {
    fs.mkdirSync(_GOLDEN_DIR, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'releaseFolder.log == golden/release_folder/typescript.log',
    own === log,
    own === null
      ? 'typescript.log is missing (UPDATE_RELEASE_FOLDER=1 writes it)'
      : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN_DIR, 'dart.log'), 'utf8');
  check(
    'releaseFolder.log == golden/release_folder/dart.log',
    log === dart,
    _firstDiff(log, dart),
  );
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runReleaseFolderTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} release folder checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
