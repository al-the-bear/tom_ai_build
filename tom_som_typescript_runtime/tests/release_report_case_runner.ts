#!/usr/bin/env node
/**
 * The release-report tier of the conformance corpus (BP-9,
 * `tom_specs_release_cycles.md` §RCY-MRK-REP): `releaseReport` — the round
 * reports in the order given, the base-to-release report
 * (`baseToReleaseReport`), the completeness check (`escapedChange`) and the
 * index. The case file `tom_som_conformance/corpus/release_report_cases.json`
 * is built by the Dart reference
 * (`tom_som_dart_runtime/test/release_report_case_runner.dart`) and replayed
 * here as it replays it.
 *
 * The round reports are those of `section_history_cases.json` (`reports`, by
 * index). The base is the change-marks document
 * (`change_marks/change_marks.sbp.tomspecs.yaml`); the release is it as the
 * third round left it, `release_report/release.sbp.tomspecs.yaml`, which the
 * Dart builder writes and this runner reads as it stands. Documents are built
 * as the round-end tier builds them ({@link loadCaseDocument}:
 * `{name, file, edits}`).
 *
 * A case: `name`, `rounds` (indexes), `base` (documents, or null for an
 * initial development), `release` (documents), `kind`, `baseVersion`, and
 * `expect`: `refused` (`{code, message}`) or null; `result`
 * (SpecReleaseReport.toJson) or null; `files` (the round files' names) or
 * null; `baseToRelease` (its report text) or null; `index` or null.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every refusal code must have a case; every written report must
 * pass its schema with the clitool's schemas; and the log is compared with
 * the committed `golden/release_report/typescript.log` and byte for byte with
 * `dart.log`. `UPDATE_RELEASE_REPORT=1` (or `UPDATE_CORPUS=1`) rewrites
 * `typescript.log` from the outcomes.
 *
 * Build with `tsc`, then run `node dist/tests/release_report_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runReleaseReportTier}).
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  DocSpecsSchema,
  DocSpecsValidator,
  SpecDocument,
  SpecModel,
  SpecReleaseArtefactPart,
  SpecRoundEndRefusal,
  SpecSchemaResolver,
  SpecSectionHistoryRefusal,
  releaseReport,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ChangeMarksContext } from './change_mark_case_runner';
import { loadCaseDocument } from './round_end_case_runner';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'release_report');
const _CLITOOL_SCHEMAS = path.normalize(path.join(_PKG_ROOT, '..', 'tom_specs_clitool', 'schemas'));

/** The log format version. */
const _LOG_FORMAT = 1;

/** The refusal codes the tier must cover. */
const _REFUSAL_CODES = ['notRound', 'reportInvalid', 'fromDocuments', 'toDocuments'];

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

function _refused(code: string, message: string): Outcome {
  return _o([
    [
      'refused',
      _o([
        ['code', code],
        ['message', message],
      ]),
    ],
    ['result', null],
    ['files', null],
    ['baseToRelease', null],
    ['index', null],
  ]);
}

/**
 * The outcome of case `c` over the round `reports`
 * (`section_history_cases.json`'s), as its `expect`.
 */
export function runReleaseReportCase(c: Case, ctx: ChangeMarksContext, reports: Json[]): Outcome {
  const docs = (list: Json): Map<string, SpecDocument> =>
    new Map(_list(list).map((d) => [_str(d, 'name'), loadCaseDocument(ctx, d)]));
  try {
    const base = _get(c, 'base');
    const r = releaseReport(ctx.model, {
      rounds: _list(_get(c, 'rounds')).map((i) => {
        const report = reports[i as number];
        return [_str(report, 'name'), _str(report, 'text')] as [string, string];
      }),
      base: base === null || base === undefined ? null : docs(base),
      release: docs(_get(c, 'release')),
      product: 'tom_uam',
      version: '1.1.0',
      kind: _optStr(c, 'kind'),
      baseVersion: _optStr(c, 'baseVersion'),
      artefacts: [
        new SpecReleaseArtefactPart('extracts', false, 'no --extracts given'),
        new SpecReleaseArtefactPart('ir', true, '1 file(s), +3 -1 lines'),
      ],
      schemas: ctx.schemas,
      notCovered: (_get(c, 'notCovered') as string[] | null | undefined) ?? [],
    });
    return _o([
      ['refused', null],
      ['result', r.toJson()],
      ['files', r.rounds.map(([f]) => f)],
      ['baseToRelease', r.baseToRelease.report],
      ['index', r.index],
    ]);
  } catch (e) {
    if (e instanceof SpecSectionHistoryRefusal || e instanceof SpecRoundEndRefusal) {
      return _refused(e.code, e.message);
    }
    throw e;
  }
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

function _esc(s: string): string {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/**
 * The log of every case, as `releaseReportLog` of the Dart runner writes it:
 * a header, then per case a `CASE` line and the lines of its outcome
 * (`expects`, one per case, each read as the corpus holds it: every object a
 * `Map`).
 */
export function releaseReportLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM release report — corpus/release_report_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const e = expects[i];
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    const r = _get(e, 'refused');
    if (r instanceof Map) {
      w(`REFUSED\t${_str(r, 'code')}\t${_esc(_str(r, 'message'))}`);
      continue;
    }
    w(`RESULT\t${_esc(jsonText(_get(e, 'result')))}`);
    w(`FILES\t${_list(_get(e, 'files')).join(',')}`);
    w(`BASE-TO-RELEASE\t${_esc(_str(e, 'baseToRelease'))}`);
    w(`INDEX\t${_esc(_str(e, 'index'))}`);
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

/**
 * Replays `release_report_cases.json`: each case against its `expect`, the
 * coverage of the refusal codes, every written report against its schema
 * (`change-report/1.0` and `1.1` for the base-to-release report, `1.1` for
 * the index), and the log against `typescript.log` (rewritten with
 * `UPDATE_RELEASE_REPORT=1` or `UPDATE_CORPUS=1`) and `dart.log`. `check`
 * records each verdict.
 */
export function runReleaseReportTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'release_report_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ChangeMarksContext(_CORPUS, SpecModel.fromJson(meta));
  const reports = _list(
    _get(
      parseOrderedJson(fs.readFileSync(path.join(_CORPUS, _str(data, 'reports')), 'utf8')),
      'reports',
    ),
  );
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  for (const c of cases) {
    const name = `releaseReport.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runReleaseReportCase(c, ctx, reports));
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

  // Every refusal code has a case.
  const codes = new Set<string>();
  for (const c of cases) {
    const r = _get(_get(c, 'expect'), 'refused');
    if (r instanceof Map) codes.add(_str(r, 'code'));
  }
  check(
    'releaseReport.coverage.refusalCodes',
    codes.size === _REFUSAL_CODES.length && _REFUSAL_CODES.every((x) => codes.has(x)),
    Array.from(codes).join(','),
  );

  // Every written report passes its schema with the clitool's schemas.
  if (fs.existsSync(_CLITOOL_SCHEMAS)) {
    const validator = (version: string): DocSpecsValidator =>
      new DocSpecsValidator(
        DocSpecsSchema.fromYamlText(
          fs.readFileSync(
            path.join(
              _CLITOOL_SCHEMAS,
              'change-report',
              version,
              `change-report.${version}.docspecs-schema.yaml`,
            ),
            'utf8',
          ),
        ),
        { schemas: new SpecSchemaResolver({ overrideDirs: [_CLITOOL_SCHEMAS] }) },
      );
    const v10 = validator('1.0');
    const v11 = validator('1.1');
    const v12 = validator('1.2');
    for (let i = 0; i < cases.length; i++) {
      const e = _get(cases[i], 'expect');
      const index = _get(e, 'index');
      if (typeof index !== 'string') continue;
      const b2r = _str(e, 'baseToRelease');
      // A report declares 1.2 exactly when it lists planning writes; every
      // other one is a valid 1.0, 1.1 and 1.2 document.
      const planning = b2r.startsWith('<!-- docspec: change-report/1.2 -->');
      const counted = _get(_get(_get(e, 'result'), 'baseToRelease'), 'planningWrites') !== undefined;
      check(`releaseReport.${_str(cases[i], 'name')}.planningVersion`, planning === counted, b2r.slice(0, 40));
      const checks: Array<[string, DocSpecsValidator, string]> = [
        ...(planning
          ? []
          : ([
              ['baseToRelease@1.0', v10, b2r],
              ['baseToRelease@1.1', v11, b2r],
            ] as Array<[string, DocSpecsValidator, string]>)),
        ['baseToRelease@1.2', v12, b2r],
        ['index@1.1', v11, index],
        ['index@1.2', v12, index],
      ];
      for (const [what, v, text] of checks) {
        const messages = v.validateMarkdown(text).map((f) => f.message);
        check(`releaseReport.${_str(cases[i], 'name')}.${what}`, messages.length === 0, messages.join('; '));
      }
    }
  }

  const log = releaseReportLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_RELEASE_REPORT === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'releaseReport.log == golden/release_report/typescript.log',
    own === log,
    own === null
      ? 'typescript.log is missing (UPDATE_RELEASE_REPORT=1 writes it)'
      : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('releaseReport.log == golden/release_report/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runReleaseReportTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} release-report checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
