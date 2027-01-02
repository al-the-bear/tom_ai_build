#!/usr/bin/env node
/**
 * The clarification-merge tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-DEF-MRG): `clarificationWorklist`,
 * `testMappingsOfBacklinks` and `checkClarifications`. The case file
 * `tom_som_conformance/corpus/clarification_cases.json` (over the history
 * reset's model and documents: `major_baseline.meta.json`,
 * `major_baseline/major_baseline.sbp.tomspecs.yaml`,
 * `major_baseline/major_baseline.prm.tomspecs.yaml`) is built by the Dart
 * reference (`tom_som_dart_runtime/test/clarification_case_runner.dart`) and
 * replayed here as it replays it.
 *
 * A case: `name`; `kind` (`worklist` or `check`); `tests` (the test mapping)
 * or `backlinks` (a back-link index read by `testMappingsOfBacklinks`); for a
 * worklist `changeItem` and `edits`; for a check `worklistTests` or
 * `worklistBacklinks` (the mapping the worklist was written with, from the
 * documents as they are), `decisions` (what the author wrote into it) and
 * `edits` (the merge). `expect`: `tests` (the mapping a back-link index gave)
 * and `worklist` or `check`.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every finding code and outcome has a case; the log is compared
 * with the committed `golden/clarification/typescript.log` and byte for byte
 * with `dart.log`. `UPDATE_CLARIFICATION=1` (or `UPDATE_CORPUS=1`) rewrites
 * `typescript.log`.
 *
 * Build with `tsc`, then run `node dist/tests/clarification_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runClarificationTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecClarificationFindingCode,
  SpecClarificationOutcome,
  SpecDocument,
  SpecImpactTestMapping,
  SpecModel,
  checkClarifications,
  clarificationWorklist,
  testMappingsOfBacklinks,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'clarification');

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

/** An ordered-JSON value as plain JSON objects. */
function _plain(v: Json): Record<string, unknown> {
  return JSON.parse(jsonText(v)) as Record<string, unknown>;
}

function _mappings(v: Json): SpecImpactTestMapping[] {
  return _list(v).map(
    (t) =>
      new SpecImpactTestMapping(
        _str(t, 'test'),
        _list(_get(t, 'sections')).map((x) => String(x)),
      ),
  );
}

function _documents(ctx: ReleaseCaseContext, files: string[], edits: Json[]): Map<string, SpecDocument> {
  const docs = new Map<string, SpecDocument>();
  for (const f of files) docs.set(f.split('/').pop() as string, ctx.load(f));
  for (const e of edits) {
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
      case 'removeItem':
        d.removeListItem(p);
        break;
      default:
        throw new Error(`unknown edit ${_str(e, 'op')}`);
    }
  }
  return docs;
}

/** The outcome of case `c`, as its `expect`. */
export function runClarificationCase(c: Case, ctx: ReleaseCaseContext, files: string[]): Record<string, unknown> {
  const backlinks = _get(c, 'backlinks');
  const tests = backlinks instanceof Map ? testMappingsOfBacklinks(_plain(backlinks)) : _mappings(_get(c, 'tests'));
  const edits = _list(_get(c, 'edits'));
  const out: Record<string, unknown> = {};
  if (backlinks instanceof Map) {
    out['tests'] = tests.map((t) => ({ test: t.test, sections: t.sections }));
  }
  switch (_str(c, 'kind')) {
    case 'worklist':
      out['worklist'] = clarificationWorklist(_documents(ctx, files, edits), {
        tests,
        changeItem: _nstr(c, 'changeItem'),
      }).toJson();
      break;
    case 'check': {
      const wb = _get(c, 'worklistBacklinks');
      const worklist = JSON.parse(
        JSON.stringify(
          clarificationWorklist(_documents(ctx, files, []), {
            tests: wb instanceof Map ? testMappingsOfBacklinks(_plain(wb)) : _mappings(_get(c, 'worklistTests')),
          }).toJson(),
        ),
      ) as Record<string, unknown>;
      for (const d of _list(_get(c, 'decisions'))) {
        for (const it of (worklist['items'] as Record<string, unknown>[]) ?? []) {
          for (const x of (it['clarifications'] as Record<string, unknown>[]) ?? []) {
            if (x['sectionId'] === _str(d, 'sectionId')) {
              x['decision'] = _get(d, 'decision');
              x['reason'] = _get(d, 'reason');
            }
          }
        }
      }
      out['check'] = checkClarifications(_documents(ctx, files, edits), worklist, { tests }).toJson();
      break;
    }
    default:
      throw new Error(`unknown kind ${_str(c, 'kind')}`);
  }
  return out;
}

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

function _opt(v: Json): string {
  return v === null || v === undefined ? '-' : _esc(String(v));
}

function _joined(v: Json): string {
  const l = _list(v).map((x) => String(x));
  return l.length === 0 ? '-' : _esc(l.join(','));
}

function _fields(v: Json): string {
  if (!(v instanceof Map) || v.size === 0) return '-';
  return _esc(Array.from(v.entries(), ([k, x]) => `${String(k)}=${String(x)}`).join('; '));
}

/** The log of every case, as `clarificationLog` of the Dart runner writes it. */
export function clarificationLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM clarification merge — corpus/clarification_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const e = expects[i];
    w(`CASE\t${i}\t${_str(cases[i], 'kind')}\t${_esc(_str(cases[i], 'name'))}`);
    for (const t of _list(_get(e, 'tests'))) {
      w(`TEST\t${_esc(String(_get(t, 'test')))}\t${_joined(_get(t, 'sections'))}`);
    }
    const wl = _get(e, 'worklist');
    if (wl instanceof Map) {
      const items = _list(_get(wl, 'items'));
      const count = items.reduce<number>((n, it) => n + _list(_get(it, 'clarifications')).length, 0);
      w(`WORKLIST\t${_opt(_get(wl, 'changeItem'))}\t${items.length}\t${count}`);
      for (const it of items) {
        w(
          `ITEM\t${String(_get(it, 'document'))}\t${String(_get(it, 'sectionId'))}\t${String(_get(it, 'path'))}\t` +
            `${_opt(_get(it, 'headline'))}\t${_fields(_get(it, 'mainText'))}`,
        );
        for (const x of _list(_get(it, 'clarifications'))) {
          w(
            `CLARIFICATION\t${String(_get(x, 'sectionId'))}\t${String(_get(x, 'kind'))}\t` +
              `${_esc(String(_get(x, 'origin')))}\t${_joined(_get(x, 'tests'))}\t${_fields(_get(x, 'fields'))}`,
          );
        }
        for (const g of _list(_get(it, 'overlaps'))) w(`OVERLAP\t${_joined(g)}`);
      }
    }
    const k = _get(e, 'check');
    if (k instanceof Map) {
      for (const o of _list(_get(k, 'clarifications'))) {
        w(`OUTCOME\t${String(_get(o, 'document'))}\t${String(_get(o, 'sectionId'))}\t${String(_get(o, 'outcome'))}`);
      }
      for (const f of _list(_get(k, 'findings'))) {
        w(
          `FINDING\t${String(_get(f, 'code'))}\t${String(_get(f, 'document'))}\t${String(_get(f, 'sectionId'))}\t` +
            `${_opt(_get(f, 'test'))}\t${_esc(String(_get(f, 'message')))}`,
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
 * Replays `clarification_cases.json`: each case against its `expect`, every
 * finding code and outcome covered, and the log against `typescript.log`
 * (rewritten with `UPDATE_CLARIFICATION=1` or `UPDATE_CORPUS=1`) and
 * `dart.log`. `check` records each verdict.
 */
export function runClarificationTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'clarification_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));
  const files = _list(_get(data, 'documents')).map((x) => String(x));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `clarification.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runClarificationCase(c, ctx, files));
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
  const outcomes = new Set<string>();
  for (const c of cases) {
    const k = _get(_get(c, 'expect'), 'check');
    for (const f of _list(_get(k, 'findings'))) codes.add(String(_get(f, 'code')));
    for (const o of _list(_get(k, 'clarifications'))) outcomes.add(String(_get(o, 'outcome')));
  }
  for (const [what, all, seen] of [
    ['finding code', Object.values(SpecClarificationFindingCode) as string[], codes],
    ['outcome', Object.values(SpecClarificationOutcome) as string[], outcomes],
  ] as const) {
    const missing = all.filter((x) => !seen.has(x));
    const extra = Array.from(seen).filter((x) => !all.includes(x));
    check(
      `clarification.every ${what} has a case`,
      missing.length === 0 && extra.length === 0,
      `missing ${missing.join(', ')}; unknown ${extra.join(', ')}`,
    );
  }

  const log = clarificationLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_CLARIFICATION === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'clarification.log == golden/clarification/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_CLARIFICATION=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('clarification.log == golden/clarification/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runClarificationTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} clarification checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
