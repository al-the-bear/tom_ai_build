#!/usr/bin/env node
/**
 * The dependency-update tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD; `tomspecs
 * :spec-dep-update`): `planDependencyUpdate` and `applyDependencyUpdate`.
 * The case file `tom_som_conformance/corpus/dep_update_cases.json` (model
 * `dep_update.meta.json`; documents the release tier's Blueprint,
 * `dep_update/dep_update.prm.tomspecs.yaml` and the dependency-check tier's
 * integration specification) is built by the Dart reference
 * (`tom_som_dart_runtime/test/dep_update_case_runner.dart`) and replayed
 * here as it replays it.
 *
 * A case: `name`; `documents` and `edits`; `todos`; `options`
 * (`ownerQuest`, `prmSource`, `interfaceBodies`, `providerReleases`,
 * `phaseDates`, `integrationAt`, `gate`, `applied`, `rawDepch`); `expect`
 * `{refused}` or `{plan, depch}`.
 *
 * Every case's outcome is compared with its `expect`; every provider kind is
 * filed and every proposal kind proposed; the log is compared with the
 * committed `golden/dep_update/typescript.log` and byte for byte with
 * `dart.log`. `UPDATE_DEP_UPDATE=1` (or `UPDATE_CORPUS=1`) rewrites
 * `typescript.log`.
 *
 * Build with `tsc`, then run `node dist/tests/dep_update_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runDepUpdateTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDepProposalKind,
  SpecDepTodo,
  SpecDepUpdateRefusal,
  SpecDepUpdateResult,
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  applyDependencyUpdate,
  planDependencyUpdate,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'dep_update');

const _IIS = 'dep_check.iis.tomspecs.yaml';
const _PRM = 'dep_update.prm.tomspecs.yaml';
const _DEPCH = 'PRM/dependencyChanges/content';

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

function _strings(v: Json): Map<string, string> {
  const out = new Map<string, string>();
  if (v instanceof Map) for (const [k, x] of v) out.set(String(k), String(x));
  return out;
}

/** A parsed JSON value as plain objects. */
function _plain(v: Json): unknown {
  if (v instanceof Map) {
    const out: Record<string, unknown> = {};
    for (const [k, x] of v) out[String(k)] = _plain(x);
    return out;
  }
  if (Array.isArray(v)) return v.map(_plain);
  return v;
}

/** The outcome of case `c`, as its `expect`. */
export function runDepUpdateCase(c: Case, ctx: ReleaseCaseContext): Record<string, unknown> {
  const docs = ctx.documents(_strs(_get(c, 'documents')), _list(_get(c, 'edits')));
  const o = _get(c, 'options');
  // A block a person edited that no longer reads: stored as written, past the
  // checks setContent makes (the Markdown reader keeps such a block).
  const raw = _get(o, 'rawDepch');
  if (typeof raw === 'string') {
    const prm = docs.get(_PRM) as SpecDocument;
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const json = prm.toJson() as any;
    json.content = { ...(json.content ?? {}), [_DEPCH]: raw };
    prm.loadJson(json);
  }
  const release = SpecRelease.read(new SpecDocumentSet(ctx.model, docs));
  if (release === null) throw new Error('a set without a PRM');
  const at = new Map<string, SpecDocument>();
  const integrationAt = _get(o, 'integrationAt');
  if (integrationAt instanceof Map) {
    for (const [commit, side] of integrationAt) {
      const d = ctx.documents(_strs(_get(side, 'documents')), _list(_get(side, 'edits')));
      at.set(String(commit), d.get(_IIS) as SpecDocument);
    }
  }
  const gate = _get(o, 'gate');
  const options = {
    todos: _list(_get(c, 'todos')).map((t) => SpecDepTodo.fromJson(t as Map<string, unknown>)),
    ownerQuest: _str(o, 'ownerQuest'),
    prmSource: _str(o, 'prmSource'),
    interfaceBodies: _strings(_get(o, 'interfaceBodies')),
    providerReleases: _strings(_get(o, 'providerReleases')),
    phaseDates: _strings(_get(o, 'phaseDates')),
    gate: typeof gate === 'string' ? gate : null,
    integrationAt: at,
  };
  let result: SpecDepUpdateResult;
  try {
    const applied = _get(o, 'applied');
    result =
      applied instanceof Map
        ? applyDependencyUpdate(release, _plain(applied) as Record<string, unknown>, options)
        : planDependencyUpdate(release, options);
  } catch (e) {
    if (e instanceof SpecDepUpdateRefusal) return { refused: { code: e.code } };
    throw e;
  }
  const prm = docs.get(_PRM) as SpecDocument;
  result.writeTo(prm, ctx.model);
  return { plan: result.plan.toJson(), depch: prm.content(release.dependencyChangesPath) };
}

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\t/g, '\\t');
}

function _dash(v: Json): string {
  return v === null || v === undefined ? '-' : String(v);
}

/** A plan entry as the log writes it: a body by its length. */
function _short(v: Json): Json {
  if (v instanceof Map) {
    const out = new Map<string, Json>();
    for (const [k, x] of v) {
      out.set(
        k,
        k === 'body' || k === 'ours' || k === 'theirs'
          ? typeof x === 'string'
            ? `<${x.length} chars>`
            : x
          : _short(x),
      );
    }
    return out;
  }
  if (Array.isArray(v)) return v.map(_short);
  return v;
}

/** The log of every case, as `depUpdateLog` of the Dart runner writes it. */
export function depUpdateLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM dependency update — corpus/dep_update_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w('FORMAT\t1');
  for (let i = 0; i < cases.length; i++) {
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    const e = expects[i];
    const refused = _get(e, 'refused');
    if (refused !== undefined && refused !== null) {
      w(`REFUSED\t${_str(refused, 'code')}`);
      continue;
    }
    const plan = _get(e, 'plan');
    for (const [tag, key] of [
      ['C', 'create'],
      ['U', 'update'],
      ['P', 'place'],
      ['PR', 'proposals'],
      ['M', 'messages'],
      ['W', 'prmWrites'],
    ]) {
      for (const x of _list(_get(plan, key))) w(`${tag}\t${jsonText(_short(x))}`);
    }
    for (const f of _list(_get(_get(plan, 'check'), 'findings'))) {
      w(
        `F\t${_str(f, 'code')}\t${_dash(_get(f, 'entry'))}\t${_dash(_get(f, 'todo'))}\t` +
          `${_dash(_get(f, 'side'))}`,
      );
    }
    w(`D\t${jsonText(_get(plan, 'derived'))}`);
    const depch = _get(e, 'depch');
    w(`T\t${_esc(depch === null || depch === undefined ? '' : String(depch))}`);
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
 * Replays `dep_update_cases.json`: every case to its `expect`, every provider
 * kind filed and every proposal kind proposed, and the log against
 * `typescript.log` (rewritten with `UPDATE_DEP_UPDATE=1` or
 * `UPDATE_CORPUS=1`) and `dart.log`. `check` records each verdict.
 */
export function runDepUpdateTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'dep_update_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `dep_update.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runDepUpdateCase(c, ctx));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      expects.push(new Map());
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, _firstDiff(got.replace(/,"/g, ',\n"'), want.replace(/,"/g, ',\n"')));
    expects.push(parseOrderedJson(got));
  }

  const roles = new Set<string>();
  const kinds = new Set<string>();
  for (const c of cases) {
    const plan = _get(_get(c, 'expect'), 'plan');
    for (const x of _list(_get(plan, 'create'))) roles.add(String(_get(x, 'role')));
    for (const x of _list(_get(plan, 'proposals'))) kinds.add(String(_get(x, 'kind')));
  }
  const wantRoles = ['candidate', 'group', 'change', 'pullRequest', 'recheck', 'negotiation', 'watch', 'request'];
  check(
    'dep_update.every provider kind is filed',
    wantRoles.every((r) => roles.has(r)),
    `missing ${wantRoles.filter((r) => !roles.has(r)).join(', ')}`,
  );
  const allKinds = Object.values(SpecDepProposalKind) as string[];
  check(
    'dep_update.every proposal kind is proposed',
    allKinds.every((k) => kinds.has(k)),
    `missing ${allKinds.filter((k) => !kinds.has(k)).join(', ')}`,
  );

  const log = depUpdateLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_DEP_UPDATE === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'dep_update.log == golden/dep_update/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_DEP_UPDATE=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('dep_update.log == golden/dep_update/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runDepUpdateTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} dep_update checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
