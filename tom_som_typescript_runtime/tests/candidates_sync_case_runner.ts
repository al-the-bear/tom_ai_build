#!/usr/bin/env node
/**
 * The candidates-sync tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
 * :spec-candidates-sync`): `planCandidatesSync`. The case file
 * `tom_som_conformance/corpus/candidates_sync_cases.json` (model
 * `candidates_sync.meta.json`; documents under `candidates_sync/`: the
 * Blueprint, the released `PRM` 1.0.0 and the `PRM` 1.1.0 still in work) is
 * built by the Dart reference
 * (`tom_som_dart_runtime/test/candidates_sync_case_runner.dart`) and replayed
 * here as it replays it.
 *
 * A case: `name`; `documents` and `edits` (the Blueprint); `releases`
 * [{documents, edits}]; `todos`; `options` (`quest`, `product`,
 * `blueprintSource`); `expect` `{plan}`.
 *
 * Every case's outcome is compared with its `expect`; the log is compared
 * with the committed `golden/candidates_sync/typescript.log` and byte for
 * byte with `dart.log`. `UPDATE_CANDIDATES_SYNC=1` (or `UPDATE_CORPUS=1`)
 * rewrites `typescript.log`.
 *
 * Build with `tsc`, then run `node dist/tests/candidates_sync_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runCandidatesSyncTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import { SpecDepTodo, SpecDocument, SpecModel, SpecRelease, planCandidatesSync } from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'candidates_sync');

const _SBP = 'candidates_sync.sbp.tomspecs.yaml';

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
export function runCandidatesSyncCase(c: Case, ctx: ReleaseCaseContext): Record<string, unknown> {
  const docs = ctx.documents(_strs(_get(c, 'documents')), _list(_get(c, 'edits')));
  const releases = _list(_get(c, 'releases')).map((r) => {
    const release = SpecRelease.read(ctx.set(_strs(_get(r, 'documents')), _list(_get(r, 'edits'))));
    if (release === null) throw new Error('a release without a PRM');
    return release;
  });
  const o = _get(c, 'options');
  const plan = planCandidatesSync(docs.get(_SBP) as SpecDocument, ctx.model, {
    quest: _str(o, 'quest'),
    product: _str(o, 'product'),
    blueprintSource: _str(o, 'blueprintSource'),
    releases,
    todos: _list(_get(c, 'todos')).map((t) => SpecDepTodo.fromJson(t as Map<string, unknown>)),
  });
  return { plan: plan.toJson() };
}

/** The log of every case, as `candidatesSyncLog` of the Dart runner writes it. */
export function candidatesSyncLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM candidates sync — corpus/candidates_sync_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w('FORMAT\t1');
  for (let i = 0; i < cases.length; i++) {
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    const plan = _get(expects[i], 'plan');
    const group = _get(plan, 'candidatesGroup');
    w(`R\t${_strs(_get(plan, 'releases')).join(',')}\t${group === null || group === undefined ? '-' : String(group)}`);
    for (const [tag, key] of [
      ['G', 'ensureGroups'],
      ['C', 'create'],
      ['U', 'update'],
      ['MV', 'move'],
      ['X', 'cancel'],
      ['F', 'findings'],
    ]) {
      for (const x of _list(_get(plan, key))) w(`${tag}\t${jsonText(x)}`);
    }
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
 * Replays `candidates_sync_cases.json`: every case to its `expect`, and the
 * log against `typescript.log` (rewritten with `UPDATE_CANDIDATES_SYNC=1` or
 * `UPDATE_CORPUS=1`) and `dart.log`. `check` records each verdict.
 */
export function runCandidatesSyncTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'candidates_sync_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `candidates_sync.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runCandidatesSyncCase(c, ctx));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      expects.push(new Map());
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, _firstDiff(got.replace(/,"/g, ',\n"'), want.replace(/,"/g, ',\n"')));
    expects.push(parseOrderedJson(got));
  }

  const log = candidatesSyncLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_CANDIDATES_SYNC === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'candidates_sync.log == golden/candidates_sync/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_CANDIDATES_SYNC=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('candidates_sync.log == golden/candidates_sync/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runCandidatesSyncTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} candidates_sync checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
