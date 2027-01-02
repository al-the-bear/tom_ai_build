#!/usr/bin/env node
'use strict';

/**
 * The release-views tier of the conformance corpus: `releaseView` (the view
 * filter over feature membership) and `specTrace` (the trace and its strip).
 * The case file `tom_som_conformance/corpus/release_views_cases.json` (over
 * its own model and document: `release_views.meta.json`,
 * `release_views/release_views.sbp.tomspecs.yaml`) is built by the Dart
 * reference (`tom_som_dart_runtime/test/release_views_case_runner.dart`) and
 * replayed here as it replays it.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every view state and trace state has a case; the log is
 * compared with the committed `golden/release_views/javascript.log` and byte
 * for byte with `dart.log`. `UPDATE_RELEASE_VIEWS=1` (or `UPDATE_CORPUS=1`)
 * rewrites `javascript.log`.
 *
 * Run alone with `node tests/release_views_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runReleaseViewsTier}).
 */

const fs = require('fs');
const path = require('path');

const {
  K_TRACE_STRIP_COLUMNS,
  SpecChangeItem,
  SpecDefectDetail,
  SpecDocument,
  SpecEvidenceRun,
  SpecImpactTestMapping,
  SpecModel,
  SpecReleaseViewState,
  SpecTraceExtractEntry,
  SpecTraceRoute,
  SpecTraceRun,
  SpecTraceState,
  buildSomMetaTree,
  releaseView,
  specItemIdOf,
  specTrace,
} = require('../tom_som_runtime/index.js');
const { jsonText, parseOrderedJson } = require('../tom_som_runtime/spec_json_schema');

const _PKG_ROOT = path.dirname(__dirname);
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'release_views');

const _LOG_FORMAT = 1;

function _get(m, key) {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m, key) {
  return _get(m, key);
}

function _nstr(m, key) {
  const v = _get(m, key);
  return v === null || v === undefined ? null : String(v);
}

function _list(v) {
  return Array.isArray(v) ? v : [];
}

function _plain(v) {
  if (v instanceof Map) {
    const o = {};
    for (const [k, x] of v) o[String(k)] = _plain(x);
    return o;
  }
  if (Array.isArray(v)) return v.map(_plain);
  return v;
}

function _cmp(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

/** The items `doc` keeps, in path order, with their headlines. */
function releaseViewKept(doc) {
  const out = [];
  for (const list of [...doc.listPaths].sort(_cmp)) {
    for (const item of doc.listItems(list)) {
      out.push({ path: item, id: specItemIdOf(doc, item), headline: doc.headline(item) });
    }
  }
  return out;
}

/** The outcome of case `c`, as its `expect`. */
function runReleaseViewsCase(c, model, docFile) {
  const doc = SpecDocument.fromYaml(
    fs.readFileSync(path.join(_CORPUS, docFile), 'utf8'),
    buildSomMetaTree(model, 'D00SolutionBlueprint'),
  );
  const docs = new Map([['release_views.sbp.tomspecs.yaml', doc]]);
  if (_str(c, 'kind') === 'view') {
    const v = releaseView(docs, {
      features: _list(_get(c, 'features')).map(String),
      later: _str(c, 'later'),
      path: _nstr(c, 'path'),
    });
    const documents = {};
    for (const [k, d] of v.documents) documents[k] = releaseViewKept(d);
    return { ...v.toJson(), documents };
  }
  const given = (key) => {
    const v = _get(c, key);
    return v === null || v === undefined ? null : _list(v);
  };
  const routes = given('routes');
  const extracts = given('extracts');
  const tests = given('tests');
  const runs = given('runs');
  const backlinks = _get(c, 'backlinks');
  const phase = _get(c, 'phase');
  const trace = specTrace(docs, {
    item: _nstr(c, 'item'),
    section: _nstr(c, 'section'),
    routes:
      routes === null
        ? null
        : routes.map((r) => new SpecTraceRoute(_str(r, 'path'), _str(r, 'area'), _str(r, 'irDocument'))),
    extracts:
      extracts === null
        ? null
        : extracts.map((e) => new SpecTraceExtractEntry(_str(e, 'area'), _str(e, 'path'), _str(e, 'sectionId'))),
    backlinks: backlinks instanceof Map ? _plain(backlinks) : null,
    tests:
      tests === null
        ? null
        : tests.map((t) => new SpecImpactTestMapping(_str(t, 'test'), _list(_get(t, 'sections')).map(String))),
    runs: runs === null ? null : runs.map((r) => new SpecTraceRun(_str(r, 'test'), _str(r, 'result'))),
    phase: phase === null || phase === undefined ? null : Number(phase),
    changeItems: _list(_get(c, 'changeItems')).map(
      (i) =>
        new SpecChangeItem({
          path: '',
          id: _str(i, 'id'),
          category: _nstr(i, 'category'),
          defect: new SpecDefectDetail({
            path: '',
            evidence: _list(_get(i, 'evidence')).map(
              (e) => new SpecEvidenceRun({ path: '', id: '', side: _nstr(e, 'side'), result: _nstr(e, 'result') }),
            ),
          }),
        }),
    ),
  });
  return trace.toJson();
}

function _esc(s) {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

function _opt(v) {
  return v === null || v === undefined ? '-' : _esc(String(v));
}

function _ids(v) {
  if (!Array.isArray(v)) return String(v);
  return v.length === 0 ? '-' : v.map(String).join(',');
}

/** The log of every case, as `releaseViewsLog` of the Dart runner writes it. */
function releaseViewsLog(cases, expects) {
  const b = [];
  const w = (line) => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM release views and traces — corpus/release_views_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const c = cases[i];
    const e = expects[i];
    w(`CASE\t${i}\t${_str(c, 'kind')}\t${_str(c, 'name')}`);
    if (_str(c, 'kind') === 'view') {
      w(`FEATURES\t${_ids(_get(e, 'features'))}`);
      w(`DEFERRED\t${_ids(_get(e, 'deferred'))}`);
      for (const x of _list(_get(e, 'items'))) {
        w(`ITEM\t${_str(x, 'document')}\t${_str(x, 'id')}\t${_str(x, 'state')}\t${_ids(_get(x, 'features'))}`);
      }
      const docs = _get(e, 'documents');
      if (docs instanceof Map) {
        for (const [name, kept] of docs) {
          for (const x of _list(kept)) w(`KEPT\t${String(name)}\t${_str(x, 'id')}\t${_opt(_get(x, 'headline'))}`);
        }
      }
      continue;
    }
    for (const s of _list(_get(e, 'sections'))) {
      w(
        `SECTION\t${_str(s, 'document')}\t${_str(s, 'path')}\t${_str(s, 'sectionId')}\t${_ids(_get(s, 'changeItems'))}`,
      );
    }
    const areas = _get(e, 'areas');
    w(`ITEMS\t${_ids(_get(e, 'items'))}`);
    w(
      `AREAS\t${
        Array.isArray(areas)
          ? areas.length === 0
            ? '-'
            : areas.map((a) => `${_str(a, 'area')}:${_str(a, 'irDocument')}`).join(',')
          : String(areas)
      }`,
    );
    w(`EXTRACTS\t${_ids(_get(e, 'extractAreas'))}`);
    w(`CODE\t${_ids(_get(e, 'code'))}`);
    w(`TESTS\t${_ids(_get(e, 'tests'))}`);
    const strip = _get(e, 'strip');
    w(`STRIP\t${K_TRACE_STRIP_COLUMNS.map((k) => `${k}=${String(_get(strip, k))}`).join(',')}`);
  }
  return b.join('');
}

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

/** Replays `release_views_cases.json`; `check` records each verdict. */
function runReleaseViewsTier(check) {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'release_views_cases.json'), 'utf8'));
  const model = SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8')));
  const docFile = _str(data, 'document');
  const cases = _get(data, 'cases');
  const expects = [];
  for (const c of cases) {
    const name = `release_views.${_str(c, 'name')}`;
    let got;
    try {
      got = jsonText(runReleaseViewsCase(c, model, docFile));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      expects.push(new Map());
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, `got ${got} want ${want}`);
    expects.push(parseOrderedJson(got));
  }

  const views = new Set();
  const traces = new Set();
  for (const c of cases) {
    const e = _get(c, 'expect');
    if (_str(c, 'kind') === 'view') {
      for (const x of _list(_get(e, 'items'))) views.add(_str(x, 'state'));
    } else {
      const strip = _get(e, 'strip');
      if (strip instanceof Map) for (const v of strip.values()) traces.add(String(v));
    }
  }
  for (const [what, all, seen] of [
    ['view state', Object.values(SpecReleaseViewState), views],
    ['trace state', Object.values(SpecTraceState), traces],
  ]) {
    const missing = all.filter((x) => !seen.has(x));
    check(`release_views.every ${what} has a case`, missing.length === 0, `missing ${missing.join(', ')}`);
  }

  const log = releaseViewsLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'javascript.log');
  if (process.env.UPDATE_RELEASE_VIEWS === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'release_views.log == golden/release_views/javascript.log',
    own === log,
    own === null ? 'javascript.log is missing (UPDATE_RELEASE_VIEWS=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('release_views.log == golden/release_views/dart.log', log === dart, _firstDiff(log, dart));
}

function main() {
  let passed = 0;
  const failed = [];
  runReleaseViewsTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} release views checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}

module.exports = {
  releaseViewKept,
  runReleaseViewsCase,
  releaseViewsLog,
  runReleaseViewsTier,
};
