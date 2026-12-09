#!/usr/bin/env node
/**
 * The history-reset tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-MAJ): `majorBaseline`. The case file
 * `tom_som_conformance/corpus/major_baseline_cases.json` (over its own model
 * and documents: `major_baseline.meta.json`,
 * `major_baseline/major_baseline.sbp.tomspecs.yaml`,
 * `major_baseline/major_baseline.prm.tomspecs.yaml`) is built by the Dart
 * reference (`tom_som_dart_runtime/test/major_baseline_case_runner.dart`)
 * and replayed here as it replays it.
 *
 * A case: `name`; `release` and `previous` (version, kind, status, tag);
 * `reachable`, the revisions the git check confirms at the tag (the git check
 * stubbed); `deliveryRecord`, `date`, `author`; `edits` to the two documents;
 * and `expect`, the result plus each written document's revision list, or
 * the refusal.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every refusal code and document status has a case; the log is
 * compared with the committed `golden/major_baseline/typescript.log` and byte
 * for byte with `dart.log`. `UPDATE_MAJOR_BASELINE=1` (or `UPDATE_CORPUS=1`)
 * rewrites `typescript.log`.
 *
 * Build with `tsc`, then run `node dist/tests/major_baseline_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runMajorBaselineTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecBaselineStatus,
  SpecDocument,
  SpecMajorBaselineRefusal,
  SpecMajorBaselineRefusalCode,
  SpecModel,
  SpecReleasePart,
  majorBaseline,
  specItemIdOf,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'major_baseline');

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

function _nstr(m: Json, key: string): string | null {
  const v = _get(m, key);
  return v === null || v === undefined ? null : String(v);
}

function _list(v: Json): Json[] {
  return Array.isArray(v) ? v : [];
}

function _part(r: Json): SpecReleasePart {
  return new SpecReleasePart({
    path: 'PRM/release/content',
    version: _nstr(r, 'version'),
    kind: _nstr(r, 'kind'),
    status: _nstr(r, 'status'),
    tag: _nstr(r, 'tag'),
  });
}

/** The values of every entry of `list` in `doc`: its id and form. */
export function revisionEntriesOf(doc: SpecDocument, list: string): Record<string, unknown>[] {
  return doc.listItems(list).map((item) => {
    const fields: Record<string, unknown> = {};
    for (const f of [...doc.formFieldNames(`${item}/content`)].sort()) {
      fields[f] = doc.formField(`${item}/content`, f);
    }
    return { path: item, id: specItemIdOf(doc, item), fields };
  });
}

/** The outcome of case `c`, as its `expect`. */
export function runMajorBaselineCase(c: Case, ctx: ReleaseCaseContext, files: string[]): Record<string, unknown> {
  const docs = new Map<string, SpecDocument>();
  for (const f of files) docs.set(f.split('/').pop() as string, ctx.load(f));
  for (const e of _list(_get(c, 'edits'))) {
    const d = docs.get(_str(e, 'document'))!;
    const p = _str(e, 'path');
    switch (_str(e, 'op')) {
      case 'formField':
        d.setFormField(p, _str(e, 'field'), _str(e, 'value'));
        break;
      case 'clear':
        d.removeValuesUnder(p);
        break;
      case 'addItem':
        d.addListItem(p, _str(e, 'sectionId'));
        break;
      default:
        throw new Error(`unknown edit ${_str(e, 'op')}`);
    }
  }
  const reachable = new Set(_list(_get(c, 'reachable')).map((x) => String(x)));
  try {
    const r = majorBaseline(ctx.model, {
      documents: docs,
      release: _part(_get(c, 'release')),
      previous: _part(_get(c, 'previous')),
      reachable: (x) => reachable.has(x),
      deliveryRecord: _str(c, 'deliveryRecord'),
      date: _str(c, 'date'),
      author: _nstr(c, 'author'),
    });
    const written: Record<string, unknown> = {};
    for (const d of r.documents) {
      const w = r.written.get(d.name);
      if (w !== undefined) written[d.name] = revisionEntriesOf(w, d.list!);
    }
    return { ...r.toJson(), written };
  } catch (x) {
    if (x instanceof SpecMajorBaselineRefusal) return { refused: x.toJson() };
    throw x;
  }
}

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

function _opt(v: Json): string {
  return v === null || v === undefined ? '-' : _esc(String(v));
}

/** The log of every case, as `majorBaselineLog` of the Dart runner writes it. */
export function majorBaselineLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM history reset at a major — corpus/major_baseline_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const e = expects[i];
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    const refused = _get(e, 'refused');
    if (refused instanceof Map) {
      w(
        `REFUSED\t${String(_get(refused, 'code'))}\t${_opt(_get(refused, 'concerns'))}\t` +
          `${_esc(String(_get(refused, 'message')))}`,
      );
      for (const x of _list(_get(refused, 'entries'))) {
        w(`UNREACHABLE\t${String(_get(x, 'document'))}\t${String(_get(x, 'id'))}\t${_opt(_get(x, 'changeId'))}`);
      }
      continue;
    }
    const entry = _get(e, 'entry');
    w(
      `BASELINE\t${String(_get(e, 'major'))}\t${String(_get(e, 'release'))}\t${String(_get(e, 'previous'))}\t` +
        `${String(_get(e, 'tag'))}\t${String(_get(entry, 'id'))}`,
    );
    w(
      `ENTRY\t${String(_get(entry, 'version'))}\t${String(_get(entry, 'date'))}\t${String(_get(entry, 'changeId'))}\t` +
        `${_esc(String(_get(entry, 'summary')))}`,
    );
    const written = _get(e, 'written');
    for (const d of _list(_get(e, 'documents'))) {
      w(
        `DOCUMENT\t${String(_get(d, 'name'))}\t${String(_get(d, 'status'))}\t${_opt(_get(d, 'entry'))}\t` +
          `${_opt(_get(d, 'author'))}`,
      );
      for (const x of _list(_get(d, 'dropped'))) {
        w(`DROPPED\t${String(_get(x, 'id'))}\t${_opt(_get(x, 'version'))}\t${_opt(_get(x, 'changeId'))}`);
      }
      for (const x of _list(_get(written, String(_get(d, 'name'))))) {
        const f = _get(x, 'fields');
        w(
          `KEPT\t${String(_get(x, 'id'))}\t${_opt(_get(f, 'version'))}\t${_opt(_get(f, 'author'))}\t` +
            `${_opt(_get(f, 'changeId'))}`,
        );
      }
    }
  }
  return b.join('');
}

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
 * Replays `major_baseline_cases.json`: each case against its `expect`, every
 * refusal code and document status covered, and the log against
 * `typescript.log` (rewritten with `UPDATE_MAJOR_BASELINE=1` or
 * `UPDATE_CORPUS=1`) and `dart.log`. `check` records each verdict.
 */
export function runMajorBaselineTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'major_baseline_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));
  const files = _list(_get(data, 'documents')).map((x) => String(x));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `major_baseline.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runMajorBaselineCase(c, ctx, files));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      expects.push(new Map());
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, `got ${got} want ${want}`);
    expects.push(parseOrderedJson(got));
  }

  const codes = new Set<string>();
  const statuses = new Set<string>();
  for (const c of cases) {
    const r = _get(_get(c, 'expect'), 'refused');
    if (r instanceof Map) codes.add(String(_get(r, 'code')));
    for (const d of _list(_get(_get(c, 'expect'), 'documents'))) statuses.add(String(_get(d, 'status')));
  }
  for (const [what, all, seen] of [
    ['refusal code', Object.values(SpecMajorBaselineRefusalCode) as string[], codes],
    ['document status', Object.values(SpecBaselineStatus) as string[], statuses],
  ] as const) {
    const missing = all.filter((x) => !seen.has(x));
    const extra = Array.from(seen).filter((x) => !all.includes(x));
    check(
      `major_baseline.every ${what} has a case`,
      missing.length === 0 && extra.length === 0,
      `missing ${missing.join(', ')}; unknown ${extra.join(', ')}`,
    );
  }

  const log = majorBaselineLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_MAJOR_BASELINE === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'major_baseline.log == golden/major_baseline/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_MAJOR_BASELINE=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('major_baseline.log == golden/major_baseline/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runMajorBaselineTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} major_baseline checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
