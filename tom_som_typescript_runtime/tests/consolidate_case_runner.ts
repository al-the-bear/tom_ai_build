#!/usr/bin/env node
/**
 * The consolidation tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): `consolidate`. The
 * case file `tom_som_conformance/corpus/consolidate_cases.json` (over the
 * release tier's model and documents: `release.meta.json`,
 * `release/release.sbp.tomspecs.yaml`, `release/release.prm.tomspecs.yaml`)
 * is built by the Dart reference
 * (`tom_som_dart_runtime/test/consolidate_case_runner.dart`) and replayed
 * here as it replays it.
 *
 * A case: `name`; `releases`, each `{name, edits}` — the corpus `PRM` read
 * and edited (ops formField, clear, addItem, as the release-folder tier
 * reads them), read with the corpus Blueprint as its release's copy; and
 * `expect`, the result (SpecConsolidation.toJson).
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every finding code has a case; the log is compared with the
 * committed `golden/consolidate/typescript.log` and byte for byte with
 * `dart.log`. `UPDATE_CONSOLIDATE=1` (or `UPDATE_CORPUS=1`) rewrites
 * `typescript.log` from the outcomes.
 *
 * Build with `tsc`, then run `node dist/tests/consolidate_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runConsolidateTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecConsolidationFindingCode,
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  consolidate,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'consolidate');

const _SBP_FILE = 'release/release.sbp.tomspecs.yaml';
const _PRM_FILE = 'release/release.prm.tomspecs.yaml';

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

function _list(v: Json): Json[] {
  return Array.isArray(v) ? v : [];
}

/** The corpus `PRM`, read and edited by `edits`. */
function _load(ctx: ReleaseCaseContext, file: string, edits: Json): SpecDocument {
  const doc = ctx.load(file);
  for (const e of _list(edits)) {
    const p = _str(e, 'path');
    switch (_str(e, 'op')) {
      case 'formField':
        doc.setFormField(p, _str(e, 'field'), _str(e, 'value'));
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

/** The outcome of case `c`, as its `expect`. */
export function runConsolidateCase(c: Case, ctx: ReleaseCaseContext): Record<string, unknown> {
  const releases = _list(_get(c, 'releases')).map((r) => {
    const read = SpecRelease.read(
      new SpecDocumentSet(ctx.model, [
        [_str(r, 'name'), _load(ctx, _PRM_FILE, _get(r, 'edits'))],
        ['release.sbp.tomspecs.yaml', ctx.load(_SBP_FILE)],
      ]),
    );
    if (read === null) throw new Error('a release without a PRM');
    return read;
  });
  return consolidate(releases).toJson();
}

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

function _opt(v: Json): string {
  return v === null || v === undefined ? '-' : _esc(String(v));
}

function _ids(v: Json): string {
  const l = _list(v);
  return l.length === 0 ? '-' : l.map((x) => String(x)).join(',');
}

/**
 * The log of every case, as `consolidateLog` of the Dart runner writes it
 * (`expects`, one per case, each read as the corpus holds it: every object a
 * `Map`).
 */
export function consolidateLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM consolidation — corpus/consolidate_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const e = expects[i];
    w(`CASE\t${i}\t${_str(c, 'name')}`);
    w(`MAJOR\t${_opt(_get(e, 'product'))}\t${_opt(_get(e, 'major'))}`);
    w(`RELEASES\t${_ids(_get(e, 'releases'))}`);
    w(`LEFTOUT\t${_ids(_get(e, 'leftOut'))}`);
    for (const [tag, key] of [
      ['FEATURE', 'features'],
      ['REQUIREMENT', 'requirements'],
      ['STAGE', 'stages'],
    ]) {
      for (const x of _list(_get(e, key))) {
        w(
          `${tag}\t${String(_get(x, 'id'))}\t${_opt(_get(x, 'deliveredBy'))}\t` +
            `${_ids(_get(x, 'deliveredIn'))}\t${_ids(_get(x, 'switchedOffIn'))}\t` +
            `${String(_get(x, 'planned'))}`,
        );
      }
    }
    for (const x of _list(_get(e, 'items'))) {
      w(
        `ITEM\t${String(_get(x, 'item'))}\t${_opt(_get(x, 'status'))}\t${_opt(_get(x, 'replaces'))}\t` +
          `${_ids(_get(x, 'deliveredIn'))}\t${_ids(_get(x, 'lines'))}\t` +
          `${_ids(_get(x, 'replayedBy'))}`,
      );
    }
    const nd = _get(e, 'notDelivered');
    for (const x of _list(_get(nd, 'items'))) {
      w(`NOTITEM\t${String(_get(x, 'item'))}\t${_opt(_get(x, 'status'))}\t${String(_get(x, 'recorded'))}`);
    }
    for (const x of _list(_get(nd, 'switchedOff'))) {
      w(
        `NOTFEATURE\t${String(_get(x, 'feature'))}\t${String(_get(x, 'release'))}\t` +
          `${_opt(_get(x, 'dependency'))}`,
      );
    }
    for (const s of _list(_get(nd, 'stages'))) {
      w(`NOTSTAGE\t${String(s)}`);
    }
    for (const x of _list(_get(e, 'openDependencyChanges'))) {
      w(
        `OPEN\t${String(_get(x, 'release'))}\t${String(_get(x, 'id'))}\t${_opt(_get(x, 'status'))}\t` +
          `${_opt(_get(x, 'title'))}`,
      );
    }
    for (const f of _list(_get(e, 'findings'))) {
      w(
        `FINDING\t${String(_get(f, 'code'))}\t${String(_get(f, 'release'))}\t${_opt(_get(f, 'concerns'))}\t` +
          `${_esc(String(_get(f, 'message')))}`,
      );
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
 * Replays `consolidate_cases.json`: each case against its `expect`, every
 * finding code covered, and the log against `typescript.log` (rewritten with
 * `UPDATE_CONSOLIDATE=1` or `UPDATE_CORPUS=1`) and `dart.log`. `check`
 * records each verdict.
 */
export function runConsolidateTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'consolidate_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ReleaseCaseContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `consolidate.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runConsolidateCase(c, ctx));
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

  // Every finding code has a case.
  const codes = new Set<string>();
  for (const c of cases) {
    for (const f of _list(_get(_get(c, 'expect'), 'findings'))) codes.add(String(_get(f, 'code')));
  }
  const all = Object.values(SpecConsolidationFindingCode) as string[];
  const missing = all.filter((x) => !codes.has(x));
  const extra = Array.from(codes).filter((x) => !all.includes(x));
  check(
    'consolidate.every finding code has a case',
    missing.length === 0 && extra.length === 0,
    `missing ${missing.join(', ')}; unknown ${extra.join(', ')}`,
  );

  const log = consolidateLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_CONSOLIDATE === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'consolidate.log == golden/consolidate/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_CONSOLIDATE=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('consolidate.log == golden/consolidate/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runConsolidateTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} consolidate checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
