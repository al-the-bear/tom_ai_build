#!/usr/bin/env node
/**
 * The change-set tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-MOD, the planning of a release): `applyChangeSetOps` over the release
 * tier's documents. The case file
 * `tom_som_conformance/corpus/change_set_cases.json` (its model
 * `release.meta.json`, the documents `release/release.prm.tomspecs.yaml` and
 * `release/release.sbp.tomspecs.yaml`) is built by the Dart reference
 * (`tom_som_dart_runtime/test/change_set_case_runner.dart`) and replayed here
 * as it replays it, with the release tier's case context
 * ({@link ReleaseCaseContext}).
 *
 * A case: `name`, `edits` (the release tier's edits, applied to the PRM before
 * the operations), `blueprint` (bool: the Blueprint given), `ops`
 * (SpecChangeSetOp.toJson each), and `expect`: `refused` (`{code, message}`:
 * the whole call refused) or null; `result` (SpecChangeSetResult.toJson) or
 * null; `changeSet` (every item of the new PRM, SpecChangeItem.toJson without
 * `defect` and `path`) or null.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); the input PRM must stay unchanged; every refusal code must have
 * a case; every new PRM must write and read back through YAML (the text
 * re-encoded equal, the change items equal); and the log is compared with the
 * committed `golden/change_set/typescript.log` and byte for byte with
 * `dart.log`. `UPDATE_CHANGE_SET=1` (or `UPDATE_CORPUS=1`) rewrites
 * `typescript.log` from the outcomes.
 *
 * Build with `tsc`, then run `node dist/tests/change_set_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runChangeSetTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecChangeSetError,
  SpecChangeSetOp,
  SpecChangeSetRefusalCode,
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  applyChangeSetOps,
  yamlEncode,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'change_set');

/** The log format version. */
const _LOG_FORMAT = 1;

const _PRM = 'release.prm.tomspecs.yaml';
const _SBP = 'release.sbp.tomspecs.yaml';

type Json = unknown;
type Case = Map<string, Json>;
type Outcome = Map<string, Json>;

function _get(m: Json, key: string): Json {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m: Json, key: string): string {
  return _get(m, key) as string;
}

function _list(v: Json): Json[] {
  return Array.isArray(v) ? v : [];
}

function _ops(c: Case): SpecChangeSetOp[] {
  return _list(_get(c, 'ops')).map((o) => SpecChangeSetOp.fromJson(o as Map<string, unknown>));
}

/** The change items of `doc` as the case's `changeSet` holds them. */
function _changeSet(ctx: ReleaseCaseContext, doc: SpecDocument, drop: string[]): Json[] {
  const r = SpecRelease.read(new SpecDocumentSet(ctx.model, [[_PRM, doc]])) as SpecRelease;
  return r.changeItems.map((i) => {
    const j = i.toJson();
    for (const k of drop) delete j[k];
    return j;
  });
}

/** The outcome of case `c`, as its `expect`. */
export function runChangeSetCase(c: Case, ctx: ReleaseCaseContext, files: string[]): Outcome {
  const docs = ctx.documents(files, _list(_get(c, 'edits')));
  const prm = docs.get(_PRM) as SpecDocument;
  const before = jsonText(prm.toJson());
  try {
    const r = applyChangeSetOps(ctx.model, prm, _ops(c), {
      blueprint: _get(c, 'blueprint') === true ? (docs.get(_SBP) ?? null) : null,
    });
    if (jsonText(prm.toJson()) !== before) {
      throw new Error('applyChangeSetOps changed its input');
    }
    const out = r.prm;
    return new Map<string, Json>([
      ['refused', null],
      ['result', r.toJson()],
      ['changeSet', out === null ? null : _changeSet(ctx, out, ['defect', 'path'])],
    ]);
  } catch (e) {
    if (e instanceof SpecChangeSetError) {
      return new Map<string, Json>([
        ['refused', e.toJson()],
        ['result', null],
        ['changeSet', null],
      ]);
    }
    throw e;
  }
}

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/**
 * The log of every case, as `changeSetLog` of the Dart runner writes it
 * (`expects`, one per case, each read as the corpus holds it: every object a
 * `Map`).
 */
export function changeSetLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM change set — corpus/change_set_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const e = expects[i];
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    const r = _get(e, 'refused');
    if (r instanceof Map) {
      w(`REFUSED\t${_str(r, 'code')}\t${_esc(String(_get(r, 'message')))}`);
      continue;
    }
    const result = _get(e, 'result');
    w(`RESULT\t${String(_get(result, 'applied'))}\t${String(_get(result, 'featureCheck'))}`);
    for (const o of _list(_get(result, 'ops'))) w(`OP\t${_esc(jsonText(o))}`);
    const cs = _get(e, 'changeSet');
    w(`CHANGESET\t${cs === null || cs === undefined ? '-' : _esc(jsonText(cs))}`);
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
 * Replays `change_set_cases.json`: each case against its `expect`, the
 * coverage of the refusal codes, every new PRM through YAML, and the log
 * against `typescript.log` (rewritten with `UPDATE_CHANGE_SET=1` or
 * `UPDATE_CORPUS=1`) and `dart.log`. `check` records each verdict.
 */
export function runChangeSetTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'change_set_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));
  const files = _list(_get(data, 'documents')).map((f) => String(f));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `changeSet.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runChangeSetCase(c, ctx, files));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      expects.push(new Map());
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, `got ${got} want ${want}`);
    expects.push(parseOrderedJson(got));
  }

  // Every refusal code has a case.
  const codes = new Set<string>();
  for (const c of cases) {
    for (const o of _list(_get(_get(_get(c, 'expect'), 'result'), 'ops'))) {
      const r = _get(o, 'refused');
      if (r instanceof Map) codes.add(_str(r, 'code'));
    }
  }
  const all: string[] = Object.values(SpecChangeSetRefusalCode);
  check(
    'changeSet.coverage.refusalCodes',
    codes.size === all.length && all.every((x) => codes.has(x)),
    Array.from(codes).join(','),
  );

  // Every new PRM writes and reads back through YAML. YAML numbers list items
  // by position, so the paths of a removed item's followers move; the text
  // and the items do not.
  const tree = ctx.tree('D14ProductReleaseManagement');
  for (const c of cases) {
    const name = `changeSet.${_str(c, 'name')}.yaml`;
    try {
      const docs = ctx.documents(files, _list(_get(c, 'edits')));
      const r = applyChangeSetOps(ctx.model, docs.get(_PRM) as SpecDocument, _ops(c), {
        blueprint: docs.get(_SBP) ?? null,
      });
      const out = r.prm;
      if (out === null) continue;
      const yaml = yamlEncode(out, tree);
      const again = SpecDocument.fromYaml(yaml, tree);
      const yaml2 = yamlEncode(again, tree);
      check(`${name}.text`, yaml2 === yaml, _firstDiff(yaml2, yaml));
      const a = jsonText(_changeSet(ctx, again, ['path']));
      const b = jsonText(_changeSet(ctx, out, ['path']));
      check(`${name}.items`, a === b, `got ${a} want ${b}`);
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
    }
  }

  const log = changeSetLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_CHANGE_SET === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'changeSet.log == golden/change_set/typescript.log',
    own === log,
    own === null
      ? 'typescript.log is missing (UPDATE_CHANGE_SET=1 writes it)'
      : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('changeSet.log == golden/change_set/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runChangeSetTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} change-set checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
