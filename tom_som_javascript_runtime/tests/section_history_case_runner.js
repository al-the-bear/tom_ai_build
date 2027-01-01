#!/usr/bin/env node
'use strict';

/**
 * The section-history tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format,
 * `tom_specs_model/doc/tom_specs_change_report.md`): `releaseChangeMarksOf`
 * and `conflictBlocksOf` (the text readers), `SpecChangeReport.read` and
 * `sectionHistory`. The case file
 * `tom_som_conformance/corpus/section_history_cases.json` is built by the Dart
 * reference (`tom_som_dart_runtime/test/section_history_case_runner.dart`)
 * and replayed here as it replays it.
 *
 * The case file holds the round reports once, as `reports` ([{name, text}]);
 * a case names them by index. Case kinds (each case: `name`, `kind`, the
 * inputs below, `expect`):
 *
 * | kind | inputs | expect |
 * | --- | --- | --- |
 * | marks | texts [text] | rows [[text, marks (SpecReleaseChangeMark.toJson), conflict blocks]] |
 * | read | report (index into `reports`) | refused (SpecSectionHistoryRefusal.toJson) or null; report {data, sections (SpecChangeReportSection.toJson)} or null |
 * | history | reports [index], section, chain?, document? | refused or null; result (SpecSectionHistory.toJson) or null; markdown or null |
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every refusal code must have a case; and the log is compared
 * with the committed `golden/section_history/javascript.log` and byte for
 * byte with `dart.log`. `UPDATE_SECTION_HISTORY=1` (or `UPDATE_CORPUS=1`)
 * rewrites `javascript.log` from the outcomes.
 *
 * Run alone with `node tests/section_history_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runSectionHistoryTier}).
 */

const fs = require('fs');
const path = require('path');

const {
  SpecChangeReport,
  SpecSectionHistoryRefusal,
  SpecSectionHistoryRefusalCode,
  conflictBlocksOf,
  releaseChangeMarksOf,
  sectionHistory,
} = require('../tom_som_runtime/index.js');
const { jsonText, parseOrderedJson } = require('../tom_som_runtime/spec_json_schema');

const _PKG_ROOT = path.dirname(__dirname);
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'section_history');

/** The log format version. */
const _LOG_FORMAT = 1;

function _get(m, key) {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m, key) {
  return _get(m, key);
}

function _optStr(m, key) {
  const v = _get(m, key);
  return typeof v === 'string' ? v : null;
}

function _list(v) {
  return Array.isArray(v) ? v : [];
}

function _o(entries) {
  return new Map(entries);
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/** The outcome of case `c` over the case file's `reports`, as its `expect`. */
function runSectionHistoryCase(c, reports) {
  const report = (i) => SpecChangeReport.read(_str(reports[i], 'text'), _str(reports[i], 'name'));
  switch (_str(c, 'kind')) {
    case 'marks':
      return _o([
        [
          'rows',
          _list(_get(c, 'texts')).map((t) => [t, releaseChangeMarksOf(t).map((m) => m.toJson()), conflictBlocksOf(t)]),
        ],
      ]);
    case 'read':
      try {
        const r = report(_get(c, 'report'));
        return _o([
          ['refused', null],
          [
            'report',
            _o([
              ['name', r.name],
              ['data', r.data],
              ['sections', r.sections.map((s) => s.toJson())],
            ]),
          ],
        ]);
      } catch (e) {
        if (!(e instanceof SpecSectionHistoryRefusal)) throw e;
        return _o([
          ['refused', e.toJson()],
          ['report', null],
        ]);
      }
    case 'history':
      try {
        const h = sectionHistory(
          _list(_get(c, 'reports')).map((i) => report(i)),
          {
            section: _str(c, 'section'),
            chain: _optStr(c, 'chain'),
            document: _optStr(c, 'document'),
          },
        );
        return _o([
          ['refused', null],
          ['result', h.toJson()],
          ['markdown', h.markdown],
        ]);
      } catch (e) {
        if (!(e instanceof SpecSectionHistoryRefusal)) throw e;
        return _o([
          ['refused', e.toJson()],
          ['result', null],
          ['markdown', null],
        ]);
      }
  }
  throw new Error(`unknown case kind ${_str(c, 'kind')}`);
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

function _esc(s) {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/**
 * The log of every case, as `sectionHistoryLog` of the Dart runner writes it:
 * a header, then per case a `CASE` line and the lines of its outcome
 * (`expects`, one per case, each read as the corpus holds it: every object a
 * `Map`).
 */
function sectionHistoryLog(cases, expects) {
  const b = [];
  const w = (line) => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM section history — corpus/section_history_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const e = expects[i];
    const kind = _str(c, 'kind');
    w(`CASE\t${i}\t${kind}\t${_str(c, 'name')}`);
    switch (kind) {
      case 'marks':
        for (const r of _list(_get(e, 'rows'))) {
          w(`ROW\t${_esc(r[0])}\t${_esc(jsonText(r[1]))}\t${_esc(jsonText(r[2]))}`);
        }
        break;
      case 'read': {
        w(`REFUSED\t${_esc(jsonText(_get(e, 'refused')))}`);
        const r = _get(e, 'report');
        if (r !== null && r !== undefined) {
          w(`DATA\t${_esc(jsonText(_get(r, 'data')))}`);
          w(`SECTIONS\t${_esc(jsonText(_get(r, 'sections')))}`);
        }
        break;
      }
      case 'history': {
        w(`REFUSED\t${_esc(jsonText(_get(e, 'refused')))}`);
        w(`RESULT\t${_esc(jsonText(_get(e, 'result')))}`);
        const md = _get(e, 'markdown');
        w(`MARKDOWN\t${md === null || md === undefined ? '-' : _esc(md)}`);
        break;
      }
    }
  }
  return b.join('');
}

// ---------------------------------------------------------------------------
// The tier
// ---------------------------------------------------------------------------

function _firstDiff(actual, expected) {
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
 * Replays `section_history_cases.json`: each case against its `expect`, the
 * coverage of the refusal codes, and the log against `javascript.log`
 * (rewritten with `UPDATE_SECTION_HISTORY=1` or `UPDATE_CORPUS=1`) and
 * `dart.log`. `check` records each verdict.
 */
function runSectionHistoryTier(check) {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'section_history_cases.json'), 'utf8'));
  const reports = _list(_get(data, 'reports'));
  const cases = _get(data, 'cases');
  const expects = [];
  for (const c of cases) {
    const name = `sectionHistory.${_str(c, 'name')}`;
    let got;
    try {
      got = jsonText(runSectionHistoryCase(c, reports));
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
  const codes = new Set();
  for (const c of cases) {
    const r = _get(_get(c, 'expect'), 'refused');
    if (r instanceof Map) codes.add(_str(r, 'code'));
  }
  const all = Object.values(SpecSectionHistoryRefusalCode);
  check(
    'sectionHistory.coverage.refusalCodes',
    codes.size === all.length && all.every((x) => codes.has(x)),
    Array.from(codes).join(','),
  );

  const log = sectionHistoryLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'javascript.log');
  if (process.env.UPDATE_SECTION_HISTORY === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'sectionHistory.log == golden/section_history/javascript.log',
    own === log,
    own === null ? 'javascript.log is missing (UPDATE_SECTION_HISTORY=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('sectionHistory.log == golden/section_history/dart.log', log === dart, _firstDiff(log, dart));
}

function main() {
  let passed = 0;
  const failed = [];
  runSectionHistoryTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} section-history checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}

module.exports = {
  runSectionHistoryCase,
  sectionHistoryLog,
  runSectionHistoryTier,
};
