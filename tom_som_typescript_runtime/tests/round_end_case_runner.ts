#!/usr/bin/env node
/**
 * The round-end tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-MRK-RND; the change report format,
 * `tom_specs_model/doc/tom_specs_change_report.md`): `compareSpecVersions`
 * (two versions of a document, value by value), the views it reads values
 * through, `diffEmbeddedValues`, and `roundEnd` — the changes with their
 * change items and attribution, the changed sections as they stood and stand,
 * the change report, the documents with their release change marks removed,
 * and the refusals. The case file `tom_som_conformance/corpus/round_end_cases.json`
 * is built by the Dart reference
 * (`tom_som_dart_runtime/test/round_end_case_runner.dart`) and replayed here
 * as it replays it.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every refusal code, change kind and value kind must have a case;
 * every report must pass `change-report/1.0` with the clitool's schemas (when
 * `tom_specs_clitool` lies beside the corpus); and the log is compared with
 * the committed `golden/round_end/typescript.log` and byte for byte with
 * `dart.log`. `UPDATE_ROUND_END=1` (or `UPDATE_CORPUS=1`) rewrites
 * `typescript.log` from the outcomes.
 *
 * A document of a case is `{name, file, edits}`: the corpus file read from
 * YAML (unbound: `embeddedBinding` null), its `edits` applied in order — a
 * plain edit directly, a `mark…` edit through a `SpecChangeWriter` with the
 * context `{items (default [CHI-ITEM-3]), author alice, at
 * 2027-03-01T10:00+01:00}`, the model and the corpus schemas.
 *
 * Build with `tsc`, then run `node dist/tests/round_end_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runRoundEndTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  DocSpecsSchema,
  DocSpecsValidator,
  SpecChangeContext,
  SpecChangeWriter,
  SpecCompareView,
  SpecDocument,
  SpecModel,
  SpecRoundEndRefusal,
  SpecRoundEndRefusalCode,
  SpecSchemaResolver,
  SpecVersionChangeKind,
  SpecVersionValueKind,
  compareSpecVersions,
  diffEmbeddedValues,
  roundEnd,
  specCompareViewText,
  specRoundOriginalText,
  yamlEncode,
} from '../src/index';
import type { SpecCompareViewValue } from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ChangeMarksContext } from './change_mark_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'round_end');
const _CLITOOL_SCHEMAS = path.normalize(path.join(_PKG_ROOT, '..', 'tom_specs_clitool', 'schemas'));

/** The change time of every marked edit. */
const _AT = '2027-03-01T10:00+01:00';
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

/**
 * The document `d` (`{name, file, edits}`) of a case, read and edited; a
 * `file` of null starts from an empty document. Shared with
 * `diff_case_runner.ts`.
 */
export function loadCaseDocument(ctx: ChangeMarksContext, d: Json): SpecDocument {
  const file = _optStr(d, 'file');
  const doc = file === null ? new SpecDocument() : ctx.load(file);
  const writer = (e: Json): SpecChangeWriter => {
    const items = _get(e, 'items');
    return new SpecChangeWriter(
      doc,
      new SpecChangeContext(
        Array.isArray(items) ? items.map((x) => String(x)) : ['CHI-ITEM-3'],
        { author: 'alice', at: _AT },
      ),
      { model: ctx.model, schemas: ctx.schemas },
    );
  };
  for (const e of _list(_get(d, 'edits'))) {
    const p = _str(e, 'path');
    const value = _get(e, 'value');
    switch (_str(e, 'op')) {
      case 'content':
        doc.setContent(p, value as string);
        break;
      case 'formField':
        doc.setFormField(p, _str(e, 'field'), value as string);
        break;
      case 'headline':
        doc.setHeadline(p, value as string);
        break;
      case 'codeSpec':
        doc.setCodeSpec(p, value as string);
        break;
      case 'units':
        doc.setUnits(p, value as string);
        break;
      case 'changes':
        doc.setChanges(p, _list(value).map((x) => String(x)));
        break;
      case 'embedded':
        doc.setEmbedded(p, value, { model: ctx.model, schemas: ctx.schemas });
        break;
      case 'addItem':
        doc.addListItem(p, _optStr(e, 'sectionId'));
        break;
      case 'removeItem':
        doc.removeListItem(p);
        break;
      case 'moveItem':
        doc.moveListItem(ctx.model, p, _get(e, 'toIndex') as number);
        break;
      case 'itemId':
        doc.setItemSectionId(p, _str(e, 'sectionId'));
        break;
      case 'clear':
        doc.removeValuesUnder(p);
        break;
      case 'markContent':
        writer(e).setContent(p, value as string);
        break;
      case 'markFormField':
        writer(e).setFormField(p, _str(e, 'field'), value as string);
        break;
      case 'markHeadline':
        writer(e).setHeadline(p, value as string);
        break;
      case 'markAddItem':
        writer(e).addListItem(p, { sectionId: _optStr(e, 'sectionId') });
        break;
      case 'markRemoveItem':
        writer(e).removeListItem(p);
        break;
      case 'markMoveItem':
        writer(e).moveListItem(ctx.model, p, _get(e, 'toIndex') as number);
        break;
      case 'markItemId':
        writer(e).setItemSectionId(p, _str(e, 'sectionId'));
        break;
      case 'markEmbedded':
        writer(e).setEmbedded(p, value);
        break;
      default:
        throw new Error(`unknown edit ${_str(e, 'op')}`);
    }
  }
  return doc;
}

function _yaml(ctx: ChangeMarksContext, doc: SpecDocument): string {
  const root = ctx.model.roots.find((r) => doc.hasValuesUnder(r.sectionId ?? r.type));
  if (root === undefined) throw new Error('no root of the model');
  return yamlEncode(doc, ctx.tree(root.type));
}

/** The outcome of case `c`, as its `expect`. */
export function runRoundEndCase(c: Case, ctx: ChangeMarksContext): Outcome {
  switch (_str(c, 'kind')) {
    case 'views':
      return _o([
        [
          'rows',
          _list(_get(c, 'texts')).map((t) => [
            t,
            specCompareViewText(t as string, SpecCompareView.RELEASE),
            specRoundOriginalText(t as string),
          ]),
        ],
      ]);
    case 'embeddedDiff':
      return _o([
        [
          'changes',
          diffEmbeddedValues(_get(c, 'from'), _get(c, 'to'), {
            itemKey: _optStr(c, 'itemKey'),
          }).map((e) => e.toJson()),
        ],
      ]);
    case 'compare':
      return _o([
        [
          'comparison',
          compareSpecVersions(
            loadCaseDocument(ctx, _get(c, 'from')),
            loadCaseDocument(ctx, _get(c, 'to')),
            {
              model: _get(c, 'model') === true ? ctx.model : null,
              view: _str(c, 'view') as SpecCompareViewValue,
              schemas: ctx.schemas,
            },
          ).toJson(),
        ],
      ]);
    case 'roundEnd': {
      const docs = (list: Json): Map<string, SpecDocument> => {
        const out = new Map<string, SpecDocument>();
        for (const d of _list(list)) out.set(_str(d, 'name'), loadCaseDocument(ctx, d));
        return out;
      };
      try {
        const result = roundEnd(ctx.model, {
          prm: loadCaseDocument(ctx, _get(c, 'prm')),
          from: docs(_get(c, 'from')),
          to: docs(_get(c, 'to')),
          round: _str(c, 'round'),
          step: _optStr(c, 'step'),
          fromCommit: _str(c, 'fromCommit'),
          toCommit: _str(c, 'toCommit'),
          reportOnly: _get(c, 'reportOnly') === true,
          schemas: ctx.schemas,
        });
        const documents = new Map<string, Json>();
        for (const [k, v] of result.cleaned) documents.set(k, _yaml(ctx, v));
        return _o([
          ['refused', null],
          ['result', result.toJson()],
          ['report', result.report],
          ['documents', documents],
        ]);
      } catch (e) {
        if (!(e instanceof SpecRoundEndRefusal)) throw e;
        return _o([
          ['refused', e.toJson()],
          ['result', null],
          ['report', null],
          ['documents', null],
        ]);
      }
    }
  }
  throw new Error(`unknown case kind ${_str(c, 'kind')}`);
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/** A value as Dart's `'$v'` writes it, escaped; `-` for null. */
function _opt(v: Json): string {
  return v === null || v === undefined ? '-' : _esc(String(v));
}

function _json(v: Json): string {
  return _esc(jsonText(v));
}

function _joined(v: Json): string {
  return v === null || v === undefined || (v as Json[]).length === 0
    ? '-'
    : _esc((v as Json[]).map((x) => String(x)).join(','));
}

function _embedded(w: (line: string) => void, list: Json): void {
  if (list === null || list === undefined) return;
  for (const e of list as Json[]) {
    w(
      `EMBEDDED\t${_str(e, 'kind')}\t${_opt(_get(e, 'key'))}\t${_opt(_get(e, 'address'))}\t` +
        `${_esc(_str(e, 'pointer'))}\t${_json(_get(e, 'old'))}\t${_json(_get(e, 'new'))}` +
        (_get(e, 'planning') === true ? '\tplanning' : ''),
    );
  }
}

/**
 * The log of every case, as `roundEndLog` of the Dart runner writes it: a
 * header, then per case a `CASE` line and the lines of its outcome (`expects`,
 * one per case, each read as the corpus holds it: every object a `Map`).
 */
export function roundEndLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM round end — corpus/round_end_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const e = expects[i];
    const kind = _str(c, 'kind');
    w(`CASE\t${i}\t${kind}\t${_str(c, 'name')}`);
    switch (kind) {
      case 'views': {
        const rows = _list(_get(e, 'rows')) as string[][];
        for (const r of rows) w(`VIEW\t${_esc(r[0])}\t${_esc(r[1])}\t${_esc(r[2])}`);
        w(`COUNT\t${rows.length}`);
        break;
      }
      case 'embeddedDiff': {
        const list = _list(_get(e, 'changes'));
        _embedded(w, list);
        w(`COUNT\t${list.length}`);
        break;
      }
      case 'compare': {
        const cmp = _get(e, 'comparison');
        const changes = _list(_get(cmp, 'changes'));
        for (const ch of changes) {
          w(
            `CHANGE\t${_str(ch, 'kind')}\t${_str(ch, 'what')}\t${_esc(_str(ch, 'path'))}` +
              `\t${_opt(_get(ch, 'fromPath'))}\t${_opt(_get(ch, 'field'))}\t` +
              `${_esc(_str(ch, 'section'))}\t${_opt(_get(ch, 'sectionId'))}\t` +
              `${_opt(_get(ch, 'old'))}\t${_opt(_get(ch, 'new'))}`,
          );
          _embedded(w, _get(ch, 'embedded'));
        }
        for (const [k, v] of _get(cmp, 'renamed') as Map<string, Json>) w(`RENAMED\t${k}\t${v}`);
        w(`COUNT\t${changes.length}`);
        break;
      }
      case 'roundEnd': {
        const r = _get(e, 'refused');
        if (r !== null && r !== undefined) {
          w(
            `REFUSED\t${_str(r, 'code')}\t${_opt(_get(r, 'concerns'))}\t` +
              `${_opt(_get(r, 'message'))}`,
          );
          const set = _get(r, 'set');
          if (set !== null && set !== undefined) w(`SET\t${jsonText(set)}`);
          break;
        }
        w('REFUSED\t-');
        const res = _get(e, 'result');
        for (const [k, v] of _get(res, 'release') as Map<string, Json>) w(`RELEASE\t${k}\t${_opt(v)}`);
        w(
          `ROUND\t${_str(res, 'round')}\t${_opt(_get(res, 'step'))}\t` +
            `${_str(res, 'fromCommit')}\t${_str(res, 'toCommit')}`,
        );
        w(`DOCUMENTS\t${_joined(_get(res, 'documents'))}`);
        const changes = _list(_get(res, 'changes'));
        for (const ch of changes) {
          w(
            `ROUNDCHANGE\t${_str(ch, 'document')}\t${_str(ch, 'kind')}\t${_str(ch, 'what')}\t` +
              `${_esc(_str(ch, 'path'))}\t${_opt(_get(ch, 'fromPath'))}\t` +
              `${_opt(_get(ch, 'field'))}\t${_esc(_str(ch, 'section'))}\t` +
              `${_esc(_str(ch, 'chain'))}\t${_opt(_get(ch, 'sectionId'))}\t` +
              `${_joined(_get(ch, 'changeItems'))}\t${String(_get(ch, 'unattributed'))}\t` +
              `${_opt(_get(ch, 'old'))}\t${_opt(_get(ch, 'new'))}`,
          );
          _embedded(w, _get(ch, 'embedded'));
        }
        for (const s of _list(_get(res, 'sections'))) {
          const n = String(_get(s, 'number'));
          w(
            `SECTION\t${n}\t${_str(s, 'document')}\t` +
              `${_esc(_str(s, 'path'))}\t${_esc(_str(s, 'chain'))}\t` +
              `${_joined(_get(s, 'changes'))}`,
          );
          const start = _get(s, 'start');
          if (start !== null && start !== undefined) w(`START\t${n}\t${_esc(start as string)}`);
          const now = _get(s, 'now');
          if (now !== null && now !== undefined) w(`NOW\t${n}\t${_esc(now as string)}`);
        }
        const planning = _get(res, 'planningWrites');
        for (const pw of Array.isArray(planning) ? planning : []) {
          w(
            `PLANNING\t${_str(pw, 'document')}\t${_esc(_str(pw, 'path'))}\t` +
              `${_opt(_get(pw, 'address'))}\t${_esc(_str(pw, 'pointer'))}\t` +
              `${_str(pw, 'kind')}\t${_json(_get(pw, 'old'))}\t${_json(_get(pw, 'new'))}`,
          );
        }
        for (const [k, v] of _get(res, 'removed') as Map<string, Json>) {
          for (const m of _list(v)) {
            w(`REMOVED\t${k}\t${_esc(_str(m, 'path'))}\t${_opt(_get(m, 'field'))}`);
          }
        }
        for (const [k, v] of _get(e, 'documents') as Map<string, Json>) {
          w(`DOCUMENT\t${k}\t${_esc(v as string)}`);
        }
        w(`REPORT\t${_esc(_str(e, 'report'))}`);
        w(`COUNT\t${changes.length}`);
        break;
      }
    }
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
 * Replays `round_end_cases.json`: each case against its `expect`, the
 * coverage of the refusal codes, change kinds and value kinds, each report
 * against `change-report/1.0`, and the log against `typescript.log`
 * (rewritten with `UPDATE_ROUND_END=1` or `UPDATE_CORPUS=1`) and `dart.log`.
 * `check` records each verdict.
 */
export function runRoundEndTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'round_end_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ChangeMarksContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `roundEnd.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runRoundEndCase(c, ctx));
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

  // Every refusal code, change kind and value kind has a case.
  const codes = new Set<string>();
  const kinds = new Set<string>();
  const whats = new Set<string>();
  for (const c of cases) {
    const e = _get(c, 'expect');
    const r = _get(e, 'refused');
    if (r instanceof Map) codes.add(_str(r, 'code'));
    for (const ch of _list(_get(_get(e, 'comparison'), 'changes'))) {
      kinds.add(_str(ch, 'kind'));
      whats.add(_str(ch, 'what'));
    }
  }
  check(
    'roundEnd.coverage.refusalCodes',
    _sameSet(codes, Object.values(SpecRoundEndRefusalCode)),
    Array.from(codes).join(','),
  );
  check(
    'roundEnd.coverage.changeKinds',
    _sameSet(kinds, Object.values(SpecVersionChangeKind)),
    Array.from(kinds).join(','),
  );
  check(
    'roundEnd.coverage.valueKinds',
    _sameSet(whats, Object.values(SpecVersionValueKind)),
    Array.from(whats).join(','),
  );

  // Every report passes the change-report version it declares with the
  // clitool's schemas: 1.2 exactly when it lists planning writes, else 1.0.
  if (fs.existsSync(_CLITOOL_SCHEMAS)) {
    const validators = new Map<string, DocSpecsValidator>();
    const validator = (version: string): DocSpecsValidator => {
      let v = validators.get(version);
      if (v === undefined) {
        v = new DocSpecsValidator(
          DocSpecsSchema.fromYamlText(
            fs.readFileSync(
              path.join(_CLITOOL_SCHEMAS, 'change-report', version, `change-report.${version}.docspecs-schema.yaml`),
              'utf8',
            ),
          ),
          { schemas: new SpecSchemaResolver({ overrideDirs: [_CLITOOL_SCHEMAS] }) },
        );
        validators.set(version, v);
      }
      return v;
    };
    for (let i = 0; i < cases.length; i++) {
      const report = _get(expects[i], 'report');
      if (typeof report !== 'string') continue;
      const name = `roundEnd.${_str(cases[i], 'name')}.report`;
      const version = (/^<!-- docspec: change-report\/([0-9.]+) -->/.exec(report) ?? [])[1] ?? '?';
      const planning = _get(_get(expects[i], 'result'), 'planningWrites') !== undefined;
      check(`${name}.version`, version === (planning ? '1.2' : '1.0'), `declares ${version}`);
      if (version !== '1.0' && version !== '1.2') continue;
      const messages = validator(version).validateMarkdown(report).map((v) => v.message);
      check(name, messages.length === 0, messages.join('; '));
    }
  }

  const log = roundEndLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_ROUND_END === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'roundEnd.log == golden/round_end/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_ROUND_END=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('roundEnd.log == golden/round_end/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runRoundEndTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} round-end checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
