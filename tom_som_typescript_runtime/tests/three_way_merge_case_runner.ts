#!/usr/bin/env node
/**
 * The three-way merge tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `mergeThreeWay` and
 * `splitIntoFragments`. The case file
 * `tom_som_conformance/corpus/three_way_merge_cases.json` (its model
 * `change_marks.meta.json`, the document
 * `change_marks/change_marks.sbp.tomspecs.yaml`) is built by the Dart
 * reference (`tom_som_dart_runtime/test/three_way_merge_case_runner.dart`)
 * and replayed here as it replays it, the documents built as the round-end
 * tier builds them ({@link loadCaseDocument}).
 *
 * A case: `name`, `kind` (`merge` or `split`), `base`, `ours`, `theirs`
 * (documents `{file, edits}`; with `split`, `ours` is a list of
 * `{name, file, edits}` fragments, assembled first), `path` (or null), and
 * `expect`: `result` (SpecThreeWayReport.toJson with `clean`), `yaml` (the
 * merged document's YAML) — with `split`, `fragments` ({name: YAML}) instead.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every merged document must read back from its YAML; and the log
 * is compared with the committed `golden/three_way_merge/typescript.log` and
 * byte for byte with `dart.log`. `UPDATE_THREE_WAY_MERGE=1` (or
 * `UPDATE_CORPUS=1`) rewrites `typescript.log` from the outcomes.
 *
 * Build with `tsc`, then run `node dist/tests/three_way_merge_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runThreeWayMergeTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecModel,
  SpecThreeWayResult,
  mergeThreeWay,
  splitIntoFragments,
  yamlEncode,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ChangeMarksContext } from './change_mark_case_runner';
import { loadCaseDocument } from './round_end_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'three_way_merge');

/** The log format version. */
const _LOG_FORMAT = 1;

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

function _yaml(ctx: ChangeMarksContext, doc: SpecDocument): string {
  return yamlEncode(doc, ctx.tree('D00SolutionBlueprint'));
}

/** The outcome of case `c`, as its `expect`. */
export function runThreeWayMergeCase(c: Case, ctx: ChangeMarksContext): Outcome {
  const base = loadCaseDocument(ctx, _get(c, 'base'));
  const theirs = loadCaseDocument(ctx, _get(c, 'theirs'));
  const p = _get(c, 'path');
  const options = { model: ctx.model, path: typeof p === 'string' ? p : null };
  const result = (r: SpecThreeWayResult): Json =>
    parseOrderedJson(jsonText({ clean: r.clean, ...r.report.toJson() }));
  if (_get(c, 'kind') === 'split') {
    const fragments = new Map<string, SpecDocument>();
    for (const f of _list(_get(c, 'ours'))) fragments.set(_str(f, 'name'), loadCaseDocument(ctx, f));
    const ours = SpecDocument.assemble(fragments).document as SpecDocument;
    const r = mergeThreeWay(base, ours, theirs, options);
    const back = splitIntoFragments(ctx.model, r.merged, fragments);
    const out = new Map<string, Json>();
    for (const [k, v] of back) out.set(k, _yaml(ctx, v));
    return new Map<string, Json>([
      ['result', result(r)],
      ['fragments', out],
    ]);
  }
  const ours = loadCaseDocument(ctx, _get(c, 'ours'));
  const r = mergeThreeWay(base, ours, theirs, options);
  return new Map<string, Json>([
    ['result', result(r)],
    ['yaml', _yaml(ctx, r.merged)],
  ]);
}

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/**
 * The log of every case, as `threeWayMergeLog` of the Dart runner writes it
 * (`expects`, one per case, each read as the corpus holds it: every object a
 * `Map`).
 */
export function threeWayMergeLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM three-way merge — corpus/three_way_merge_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const e = expects[i];
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    w(`RESULT\t${_esc(jsonText(_get(e, 'result')))}`);
    const f = _get(e, 'fragments');
    if (f instanceof Map) {
      for (const [k, v] of f) w(`FRAGMENT\t${k}\t${_esc(String(v))}`);
    } else {
      w(`YAML\t${_esc(String(_get(e, 'yaml')))}`);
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
 * Replays `three_way_merge_cases.json`: each case against its `expect`, every
 * merged document through YAML, and the log against `typescript.log`
 * (rewritten with `UPDATE_THREE_WAY_MERGE=1` or `UPDATE_CORPUS=1`) and
 * `dart.log`. `check` records each verdict.
 */
export function runThreeWayMergeTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'three_way_merge_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ChangeMarksContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `threeWayMerge.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runThreeWayMergeCase(c, ctx));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      expects.push(new Map());
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, `got ${got} want ${want}`);
    // The outcome as the corpus would hold it: every object a `Map`, in order.
    expects.push(parseOrderedJson(got));
  }

  // Every merged document reads back from its YAML.
  const tree = ctx.tree('D00SolutionBlueprint');
  for (const c of cases) {
    const e = _get(c, 'expect');
    const yamls: string[] = [];
    const y = _get(e, 'yaml');
    if (typeof y === 'string') yamls.push(y);
    const f = _get(e, 'fragments');
    if (f instanceof Map) for (const v of f.values()) yamls.push(String(v));
    yamls.forEach((yaml, k) => {
      const name = `threeWayMerge.${_str(c, 'name')}.yaml${yamls.length > 1 ? `.${k}` : ''}`;
      try {
        const again = yamlEncode(SpecDocument.fromYaml(yaml, tree), tree);
        check(name, again === yaml, _firstDiff(again, yaml));
      } catch (err) {
        check(name, false, `threw ${err instanceof Error ? (err.stack ?? err.message) : String(err)}`);
      }
    });
  }

  const log = threeWayMergeLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_THREE_WAY_MERGE === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'threeWayMerge.log == golden/three_way_merge/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_THREE_WAY_MERGE=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('threeWayMerge.log == golden/three_way_merge/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runThreeWayMergeTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} three-way merge checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
