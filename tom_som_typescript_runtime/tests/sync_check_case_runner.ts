#!/usr/bin/env node
/**
 * The cross-product check tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md`
 * §9.7.1): `syncCheck`. The case file
 * `tom_som_conformance/corpus/sync_check_cases.json` (over the release
 * tier's model and Blueprint, `release.meta.json` and
 * `release/release.sbp.tomspecs.yaml`, and a second model version,
 * `sync_partner.meta.json`: the release model with a field `protocol` on the
 * external interface's form) is built by the Dart reference
 * (`tom_som_dart_runtime/test/sync_check_case_runner.dart`) and replayed
 * here as it replays it.
 *
 * A case: `name`; `ours` and `partner` (`{product, model, documents}`, the
 * partner `null` when not given; `model` `release` or `partner`, the
 * documents `{name, file, edits}` with the ops formField, clear, addItem,
 * itemId and changes); `partnerProduct`; `agreed` (`{<entry id>: {document,
 * path}}`, read with our model); `only` (or null); and `expect`, the result
 * (SpecSyncResult.toJson).
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every verdict has a case; the log is compared with the committed
 * `golden/sync_check/typescript.log` and byte for byte with `dart.log`.
 * `UPDATE_SYNC_CHECK=1` (or `UPDATE_CORPUS=1`) rewrites `typescript.log`
 * from the outcomes.
 *
 * Build with `tsc`, then run `node dist/tests/sync_check_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runSyncCheckTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecSyncAgreed,
  SpecSyncSide,
  SpecSyncVerdict,
  syncCheck,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'sync_check');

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

function _optStr(m: Json, key: string): string | null {
  const v = _get(m, key);
  return typeof v === 'string' ? v : null;
}

function _list(v: Json): Json[] {
  return Array.isArray(v) ? v : [];
}

/** The models of the tier: `release` and `partner`. */
export class SyncCheckModels {
  constructor(
    /** The release tier's context. */
    readonly ctx: ReleaseCaseContext,
    /** The second model version. */
    readonly partner: SpecModel,
  ) {}

  /** The model named `name`. */
  model(name: string): SpecModel {
    return name === 'partner' ? this.partner : this.ctx.model;
  }
}

/** The document `d` (`{name, file, edits}`) of a case, read and edited; a `null` file is an empty document. */
function _load(ctx: ReleaseCaseContext, d: Json): SpecDocument {
  const file = _optStr(d, 'file');
  const doc = file === null ? new SpecDocument() : ctx.load(file);
  for (const e of _list(_get(d, 'edits'))) {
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
      case 'itemId':
        doc.setItemSectionId(p, _str(e, 'value'));
        break;
      case 'changes':
        doc.setChanges(p, (_get(e, 'value') as Json[]).map((x) => String(x)));
        break;
      default:
        throw new Error(`unknown edit ${_str(e, 'op')}`);
    }
  }
  return doc;
}

function _side(m: SyncCheckModels, s: Json): SpecSyncSide {
  const model = m.model(_str(s, 'model'));
  return new SpecSyncSide(
    _str(s, 'product'),
    new SpecDocumentSet(
      model,
      _list(_get(s, 'documents')).map((d) => [_str(d, 'name'), _load(m.ctx, d)] as const),
    ),
  );
}

/** The outcome of case `c`, as its `expect`. */
export function runSyncCheckCase(c: Case, m: SyncCheckModels): Record<string, unknown> {
  const partner = _get(c, 'partner');
  const agreed = new Map<string, SpecSyncAgreed>();
  const a = _get(c, 'agreed');
  if (a instanceof Map) {
    for (const [key, value] of a as Map<string, Json>) {
      agreed.set(key, new SpecSyncAgreed(_load(m.ctx, _get(value, 'document')), _str(value, 'path')));
    }
  }
  const only = _get(c, 'only');
  return syncCheck(_side(m, _get(c, 'ours')), partner instanceof Map ? _side(m, partner) : null, {
    partnerProduct: _str(c, 'partnerProduct'),
    agreed,
    only: Array.isArray(only) ? only.map((x) => String(x)) : null,
  }).toJson();
}

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

function _opt(v: Json): string {
  return v === null || v === undefined ? '-' : _esc(String(v));
}

/**
 * The log of every case, as `syncCheckLog` of the Dart runner writes it
 * (`expects`, one per case, each read as the corpus holds it: every object a
 * `Map`).
 */
export function syncCheckLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM cross-product check — corpus/sync_check_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const e = expects[i];
    w(`CASE\t${i}\t${_str(c, 'name')}`);
    for (const s of _list(_get(e, 'sections'))) {
      w(
        `SECTION\t${String(_get(s, 'section'))}\t${String(_get(s, 'side'))}\t${String(_get(s, 'verdict'))}\t` +
          `${_opt(_get(s, 'reason'))}`,
      );
      for (const x of _list(_get(s, 'entries'))) {
        w(`ENTRY\t${_esc(String(_get(x, 'path')))}\t${_opt(_get(x, 'old'))}\t${_opt(_get(x, 'new'))}`);
      }
      const nc = _list(_get(s, 'notComparable'));
      if (nc.length > 0) w(`NOTCOMPARABLE\t${_esc(nc.join(','))}`);
      const ours = _list(_get(s, 'ourChangeItems'));
      const theirs = _list(_get(s, 'partnerChangeItems'));
      if (ours.length > 0 || theirs.length > 0) {
        w(
          `ITEMS\t${ours.length === 0 ? '-' : ours.join(',')}\t` +
            `${theirs.length === 0 ? '-' : theirs.join(',')}`,
        );
      }
    }
    w(`CLEAN\t${String(_get(e, 'clean'))}`);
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
 * Replays `sync_check_cases.json`: each case against its `expect`, every
 * verdict covered, and the log against `typescript.log` (rewritten with
 * `UPDATE_SYNC_CHECK=1` or `UPDATE_CORPUS=1`) and `dart.log`. `check`
 * records each verdict.
 */
export function runSyncCheckTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'sync_check_cases.json'), 'utf8'));
  const read = (file: string): SpecModel =>
    SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_CORPUS, file), 'utf8')));
  const m = new SyncCheckModels(
    new ReleaseCaseContext(_CORPUS, read(_str(data, 'model'))),
    read(_str(data, 'partnerModel')),
  );
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `sync_check.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runSyncCheckCase(c, m));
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

  // Every verdict has a case.
  const verdicts = new Set<string>();
  for (const c of cases) {
    for (const s of _list(_get(_get(c, 'expect'), 'sections'))) verdicts.add(String(_get(s, 'verdict')));
  }
  const missing = Object.values(SpecSyncVerdict).filter((v) => !verdicts.has(v));
  const unknown = Array.from(verdicts).filter((v) => !(Object.values(SpecSyncVerdict) as string[]).includes(v));
  check(
    'sync_check.every verdict has a case',
    missing.length === 0 && unknown.length === 0,
    `missing ${missing.join(', ')}; unknown ${unknown.join(', ')}`,
  );

  const log = syncCheckLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_SYNC_CHECK === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'sync_check.log == golden/sync_check/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_SYNC_CHECK=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('sync_check.log == golden/sync_check/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runSyncCheckTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} sync check checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
