#!/usr/bin/env node
/**
 * The semantic-diff tier of the conformance corpus (RC-T1,
 * `tom_specs_release_cycles.md`): `specDiff` — two document sets compared
 * document by document, every change `added`, `removed`, `moved` or `changed`
 * with its old and new value, its text diff and its section's heading change
 * ids, embedded values by entry, the marks modes, a subtree — and
 * `specDiffMarkdown`, the report. The case file
 * `tom_som_conformance/corpus/diff_cases.json` is built by the Dart reference
 * (`tom_som_dart_runtime/test/diff_case_runner.dart`) and replayed here as it
 * replays it.
 *
 * The documents are the change-marks tier's (`change_marks.meta.json`,
 * `change_marks/change_marks.sbp.tomspecs.yaml`, `change_schemas/`), built as
 * the round-end tier builds them ({@link loadCaseDocument}: `{name, file,
 * edits}`, `file` null for an empty start).
 *
 * A case: `name`, `from` and `to` (lists of documents), `marks` (`accept`,
 * `reject`, `keep`), `path` (or null), and `expect`: `refused`
 * (SpecDiffRefusal.toJson) or null; `result` (SpecDiff.toJson) or null;
 * `markdown` (specDiffMarkdown) or null. The sides are named `from` / `to`.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every change kind, marks mode and refusal code must have a case;
 * and the log is compared with the committed `golden/diff/typescript.log` and
 * byte for byte with `dart.log`. `UPDATE_DIFF=1` (or `UPDATE_CORPUS=1`)
 * rewrites `typescript.log` from the outcomes.
 *
 * Build with `tsc`, then run `node dist/tests/diff_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runDiffTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDiffChangeKind,
  SpecDiffMarks,
  SpecDiffRefusal,
  SpecDiffRefusalCode,
  SpecDocument,
  SpecModel,
  specDiff,
  specDiffMarkdown,
} from '../src/index';
import type { SpecDiffMarksValue } from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ChangeMarksContext } from './change_mark_case_runner';
import { loadCaseDocument } from './round_end_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'diff');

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

function _optStr(m: Json, key: string): string | null {
  const v = _get(m, key);
  return typeof v === 'string' ? v : null;
}

function _list(v: Json): Json[] {
  return Array.isArray(v) ? v : [];
}

function _o(entries: Array<[string, Json]>): Outcome {
  return new Map(entries);
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/** The outcome of case `c`, as its `expect`. */
export function runDiffCase(c: Case, ctx: ChangeMarksContext): Outcome {
  const docs = (list: Json): Map<string, SpecDocument> => {
    const out = new Map<string, SpecDocument>();
    for (const d of _list(list)) out.set(_str(d, 'name'), loadCaseDocument(ctx, d));
    return out;
  };
  try {
    const diff = specDiff(ctx.model, {
      from: docs(_get(c, 'from')),
      to: docs(_get(c, 'to')),
      marks: _str(c, 'marks') as SpecDiffMarksValue,
      path: _optStr(c, 'path'),
      schemas: ctx.schemas,
    });
    return _o([
      ['refused', null],
      ['result', diff.toJson()],
      ['markdown', specDiffMarkdown(diff)],
    ]);
  } catch (e) {
    if (!(e instanceof SpecDiffRefusal)) throw e;
    return _o([
      ['refused', e.toJson()],
      ['result', null],
      ['markdown', null],
    ]);
  }
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/**
 * The log of every case, as `diffLog` of the Dart runner writes it: a header,
 * then per case its `CASE` line, the refusal or the changes one by one, the
 * counts and the report (`expects`, one per case, each read as the corpus
 * holds it: every object a `Map`).
 */
export function diffLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM semantic diff — corpus/diff_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const e = expects[i];
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    const r = _get(e, 'refused');
    if (r instanceof Map) {
      w(`REFUSED\t${String(_get(r, 'code'))}\t${_esc(String(_get(r, 'message')))}`);
      continue;
    }
    const result = _get(e, 'result');
    for (const d of _list(_get(result, 'documents'))) {
      w(`DOCUMENT\t${String(_get(d, 'document'))}\t${String(_get(d, 'root'))}`);
      for (const ch of _list(_get(d, 'changes'))) w(`CHANGE\t${_esc(jsonText(ch))}`);
    }
    w(`COUNTS\t${jsonText(_get(result, 'counts'))}`);
    w(`MARKDOWN\t${_esc(_str(e, 'markdown'))}`);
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

function _sameSet(a: Set<string>, b: string[]): boolean {
  return a.size === b.length && b.every((x) => a.has(x));
}

/**
 * Replays `diff_cases.json`: each case against its `expect`, the coverage of
 * the change kinds, marks modes and refusal codes, and the log against
 * `typescript.log` (rewritten with `UPDATE_DIFF=1` or `UPDATE_CORPUS=1`) and
 * `dart.log`. `check` records each verdict.
 */
export function runDiffTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'diff_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ChangeMarksContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `diff.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runDiffCase(c, ctx));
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

  // Every change kind, marks mode and refusal code has a case.
  const kinds = new Set<string>();
  const codes = new Set<string>();
  const marks = new Set<string>();
  for (const c of cases) {
    marks.add(_str(c, 'marks'));
    const e = _get(c, 'expect');
    const r = _get(e, 'refused');
    if (r instanceof Map) codes.add(_str(r, 'code'));
    for (const d of _list(_get(_get(e, 'result'), 'documents'))) {
      for (const ch of _list(_get(d, 'changes'))) kinds.add(_str(ch, 'kind'));
    }
  }
  check(
    'diff.coverage.changeKinds',
    _sameSet(kinds, Object.values(SpecDiffChangeKind)),
    Array.from(kinds).join(','),
  );
  check(
    'diff.coverage.refusalCodes',
    _sameSet(codes, Object.values(SpecDiffRefusalCode)),
    Array.from(codes).join(','),
  );
  check(
    'diff.coverage.marks',
    _sameSet(marks, Object.values(SpecDiffMarks)),
    Array.from(marks).join(','),
  );

  const log = diffLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_DIFF === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'diff.log == golden/diff/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_DIFF=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('diff.log == golden/diff/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runDiffTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} diff checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
