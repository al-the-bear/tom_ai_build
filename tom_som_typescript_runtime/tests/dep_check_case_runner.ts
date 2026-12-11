#!/usr/bin/env node
/**
 * The dependency double-check tier of the conformance corpus
 * (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs
 * :spec-dep-check`): `checkDependencies`. The case file
 * `tom_som_conformance/corpus/dep_check_cases.json` (model
 * `dep_check.meta.json`; documents the release tier's Blueprint and `PRM`
 * and `dep_check/dep_check.iis.tomspecs.yaml`) is built by the Dart reference
 * (`tom_som_dart_runtime/test/dep_check_case_runner.dart`) and replayed here
 * as it replays it.
 *
 * A case: `name`; `documents` and `edits` (as the release tier applies
 * them); `todos` (the todo snapshot); `options` (`unreadable`, `excused`,
 * `gate`, `prmFile`, `otherReleases` [{documents, edits}], `integrationAt`
 * {commit: {documents, edits}}); `expect` `{findings}`.
 *
 * Every case's outcome is compared with its `expect`; every finding code has
 * a case; the log is compared with the committed
 * `golden/dep_check/typescript.log` and byte for byte with `dart.log`.
 * `UPDATE_DEP_CHECK=1` (or `UPDATE_CORPUS=1`) rewrites `typescript.log`.
 *
 * Build with `tsc`, then run `node dist/tests/dep_check_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runDepCheckTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDepCheckCode,
  SpecDepTodo,
  SpecDocument,
  SpecModel,
  SpecRelease,
  checkDependencies,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'dep_check');

const _IIS = 'dep_check.iis.tomspecs.yaml';

type Json = unknown;
type Case = Map<string, Json>;

function _get(m: Json, key: string): Json {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m: Json, key: string): string {
  return _get(m, key) as string;
}

function _list(v: Json): Json[] {
  return Array.isArray(v) ? v : [];
}

function _strs(v: Json): string[] {
  return _list(v).map((x) => String(x));
}

/** The outcome of case `c`, as its `expect`. */
export function runDepCheckCase(c: Case, ctx: ReleaseCaseContext): Record<string, unknown> {
  const read = (side: Json): SpecRelease => {
    const r = SpecRelease.read(ctx.set(_strs(_get(side, 'documents')), _list(_get(side, 'edits'))));
    if (r === null) throw new Error('a set without a PRM');
    return r;
  };
  const release = read(c);
  const o = _get(c, 'options');
  const at = new Map<string, SpecDocument>();
  const integrationAt = _get(o, 'integrationAt');
  if (integrationAt instanceof Map) {
    for (const [commit, side] of integrationAt) {
      const docs = ctx.documents(_strs(_get(side, 'documents')), _list(_get(side, 'edits')));
      at.set(String(commit), docs.get(_IIS) as SpecDocument);
    }
  }
  const gate = _get(o, 'gate');
  const prmFile = _get(o, 'prmFile');
  const result = checkDependencies(release, {
    todos: _list(_get(c, 'todos')).map((t) => SpecDepTodo.fromJson(t as Map<string, unknown>)),
    unreadable: _strs(_get(o, 'unreadable')),
    otherReleases: _list(_get(o, 'otherReleases')).map(read),
    excusedEntries: new Set(_strs(_get(o, 'excused'))),
    gate: typeof gate === 'string' ? gate : null,
    prmFile: typeof prmFile === 'string' ? prmFile : null,
    integrationAt: at,
  });
  return { findings: result.findings.map((f) => f.toJson()) };
}

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\t/g, '\\t');
}

function _dash(v: Json): string {
  return v === null || v === undefined ? '-' : String(v);
}

/** The log of every case, as `depCheckLog` of the Dart runner writes it. */
export function depCheckLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM dependency double check — corpus/dep_check_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w('FORMAT\t1');
  for (let i = 0; i < cases.length; i++) {
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    const findings = _list(_get(expects[i], 'findings'));
    for (const f of findings) {
      w(
        `F\t${_str(f, 'code')}\t${_dash(_get(f, 'entry'))}\t${_dash(_get(f, 'item'))}\t` +
          `${_dash(_get(f, 'todo'))}\t${_dash(_get(f, 'side'))}\t${_esc(String(_get(f, 'detail')))}`,
      );
    }
    w(`COUNT\t${findings.length}`);
  }
  return b.join('');
}

function _firstDiff(a: string, b: string): string {
  const la = a.split('\n');
  const lb = b.split('\n');
  for (let i = 0; i < Math.max(la.length, lb.length); i++) {
    if (la[i] !== lb[i]) return `line ${i + 1}: got ${JSON.stringify(la[i])} want ${JSON.stringify(lb[i])}`;
  }
  return 'equal';
}

/**
 * Replays `dep_check_cases.json`: every case to its `expect`, every finding
 * code covered, and the log against `typescript.log` (rewritten with
 * `UPDATE_DEP_CHECK=1` or `UPDATE_CORPUS=1`) and `dart.log`. `check` records
 * each verdict.
 */
export function runDepCheckTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'dep_check_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `dep_check.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runDepCheckCase(c, ctx));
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
  for (const c of cases) {
    for (const f of _list(_get(_get(c, 'expect'), 'findings'))) codes.add(String(_get(f, 'code')));
  }
  const all = Object.values(SpecDepCheckCode) as string[];
  const missing = all.filter((x) => !codes.has(x));
  const extra = Array.from(codes).filter((x) => !all.includes(x));
  check(
    'dep_check.every finding code has a case',
    missing.length === 0 && extra.length === 0,
    `missing ${missing.join(', ')}; unknown ${extra.join(', ')}`,
  );

  const log = depCheckLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_DEP_CHECK === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'dep_check.log == golden/dep_check/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_DEP_CHECK=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('dep_check.log == golden/dep_check/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runDepCheckTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} dep_check checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
