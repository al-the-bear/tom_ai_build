#!/usr/bin/env node
/**
 * The take-in tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-PAR-TAK): `takeIn`. The case file
 * `tom_som_conformance/corpus/take_in_cases.json` (its model
 * `change_marks.meta.json`, the documents
 * `change_marks/change_marks.sbp.tomspecs.yaml` and
 * `release/release.prm.tomspecs.yaml`) is built by the Dart reference
 * (`tom_som_dart_runtime/test/take_in_case_runner.dart`) and replayed here as
 * it replays it, the documents built as the round-end tier builds them
 * ({@link loadCaseDocument}, mark edits included).
 *
 * A case: `name`; `release`, `from`, `base` (each `{sbp, prm}`, documents
 * `{file, edits}`); `others` (release documents); `impact` (an impact set's
 * data, or null); `phase` (or null); and `expect`: `refused` ({code, message})
 * or null; `result` (SpecTakeInResult.toJson) or null; `documents` ({name:
 * YAML} of the changed documents) and `prm` (YAML) or null.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every refusal code has a case, and one case answers
 * `alreadyTakenIn`; every written document reads back from its YAML; and the
 * log is compared with the committed `golden/take_in/typescript.log` and byte
 * for byte with `dart.log`. `UPDATE_TAKE_IN=1` (or `UPDATE_CORPUS=1`) rewrites
 * `typescript.log` from the outcomes.
 *
 * Build with `tsc`, then run `node dist/tests/take_in_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runTakeInTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecModel,
  SpecTakeInRefusal,
  SpecTakeInRefusalCode,
  SpecTakeInSide,
  takeIn,
  yamlEncode,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ChangeMarksContext } from './change_mark_case_runner';
import { loadCaseDocument } from './round_end_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'take_in');

/** The log format version. */
const _LOG_FORMAT = 1;

/** The change time the marks record. */
const _AT = '2027-03-01T10:00+01:00';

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
  const root = ctx.model.roots.find((r) => doc.hasValuesUnder(r.sectionId ?? r.type));
  if (root === undefined) throw new Error('no root of the model');
  return yamlEncode(doc, ctx.tree(root.type));
}

/** The outcome of case `c`, as its `expect`. */
export function runTakeInCase(c: Case, ctx: ChangeMarksContext): Outcome {
  const side = (s: Json): SpecTakeInSide =>
    new SpecTakeInSide(
      new Map([['a.sbp.tomspecs.yaml', loadCaseDocument(ctx, _get(s, 'sbp'))]]),
      loadCaseDocument(ctx, _get(s, 'prm')),
    );
  const impact = _get(c, 'impact');
  const phase = _get(c, 'phase');
  try {
    const r = takeIn(ctx.model, {
      release: side(_get(c, 'release')),
      from: side(_get(c, 'from')),
      base: side(_get(c, 'base')),
      others: _list(_get(c, 'others')).map((o) => loadCaseDocument(ctx, o)),
      impact: impact instanceof Map ? (impact as Map<string, unknown>) : null,
      phase: typeof phase === 'number' ? phase : null,
      date: '2027-03-01',
      author: 'alice',
      at: _AT,
      schemas: ctx.schemas,
    });
    const documents = new Map<string, Json>();
    for (const n of r.changed) documents.set(n, _yaml(ctx, r.documents.get(n) as SpecDocument));
    return new Map<string, Json>([
      ['refused', null],
      ['result', r.toJson()],
      ['documents', documents],
      ['prm', r.prm === null ? null : _yaml(ctx, r.prm)],
    ]);
  } catch (e) {
    if (!(e instanceof SpecTakeInRefusal)) throw e;
    return new Map<string, Json>([
      ['refused', e.toJson()],
      ['result', null],
      ['documents', null],
      ['prm', null],
    ]);
  }
}

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/**
 * The log of every case, as `takeInLog` of the Dart runner writes it
 * (`expects`, one per case, each read as the corpus holds it: every object a
 * `Map`).
 */
export function takeInLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM take-in — corpus/take_in_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const e = expects[i];
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    const r = _get(e, 'refused');
    if (r instanceof Map) {
      w(`REFUSED\t${String(r.get('code'))}\t${_esc(String(r.get('message')))}`);
      continue;
    }
    w(`RESULT\t${_esc(jsonText(_get(e, 'result')))}`);
    const docs = _get(e, 'documents');
    if (docs instanceof Map) {
      for (const [k, v] of docs) w(`DOCUMENT\t${k}\t${_esc(String(v))}`);
    }
    const prm = _get(e, 'prm');
    w(`PRM\t${_esc(prm === null || prm === undefined ? '-' : String(prm))}`);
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
 * Replays `take_in_cases.json`: each case against its `expect`, the refusal
 * codes and `alreadyTakenIn` covered, every written document through YAML,
 * and the log against `typescript.log` (rewritten with `UPDATE_TAKE_IN=1` or
 * `UPDATE_CORPUS=1`) and `dart.log`. `check` records each verdict.
 */
export function runTakeInTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'take_in_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ChangeMarksContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `takeIn.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runTakeInCase(c, ctx));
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

  // Every refusal code has a case, and one case answers alreadyTakenIn.
  const codes = new Set<string>();
  let already = false;
  for (const c of cases) {
    const e = _get(c, 'expect');
    const r = _get(e, 'refused');
    if (r instanceof Map) codes.add(String(r.get('code')));
    if (_get(_get(e, 'result'), 'alreadyTakenIn') === true) already = true;
  }
  const missing = Object.values(SpecTakeInRefusalCode).filter((x) => !codes.has(x));
  check('takeIn.every refusal code has a case', missing.length === 0, `missing ${missing.join(', ')}`);
  check('takeIn.an alreadyTakenIn case', already, 'no case answers alreadyTakenIn');

  // Every written document reads back from its YAML.
  for (const c of cases) {
    const e = _get(c, 'expect');
    const yamls: Array<[string, string]> = [];
    const docs = _get(e, 'documents');
    if (docs instanceof Map) for (const [k, v] of docs) yamls.push([String(k), String(v)]);
    const prm = _get(e, 'prm');
    if (typeof prm === 'string') yamls.push(['prm', prm]);
    for (const [k, yaml] of yamls) {
      const name = `takeIn.${_str(c, 'name')}.yaml.${k}`;
      try {
        const tree = ctx.tree(ctx.rootOf(yaml));
        const again = yamlEncode(SpecDocument.fromYaml(yaml, tree), tree);
        check(name, again === yaml, _firstDiff(again, yaml));
      } catch (err) {
        check(name, false, `threw ${err instanceof Error ? (err.stack ?? err.message) : String(err)}`);
      }
    }
  }

  const log = takeInLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_TAKE_IN === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'takeIn.log == golden/take_in/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_TAKE_IN=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('takeIn.log == golden/take_in/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runTakeInTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} take-in checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
