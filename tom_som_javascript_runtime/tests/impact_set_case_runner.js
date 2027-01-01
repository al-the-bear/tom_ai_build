#!/usr/bin/env node
'use strict';

/**
 * The impact-set tier of the conformance corpus (RC-T4,
 * `tom_specs_release_cycles.md` §RCY-PTH-P0): `SpecImpactVerdicts.read`,
 * `readImpactTestsMap`, `impactSet` and `impactEvaluationMarkdown`. The case
 * file `tom_som_conformance/corpus/impact_set_cases.json` is built by the Dart
 * reference (`tom_som_dart_runtime/test/impact_set_case_runner.dart`) and
 * replayed here as it replays it.
 *
 * Every case runs over the walk of the shared Demo document (`specImpactWalk`
 * over `model.meta.json` with `state.json` as `Demo`, the absent `Sidecar`
 * walked too), the area catalogue of `codespecs_extract_cases.json`
 * (`catalog`) and, when the case says `extracts: true`, its extracts of the
 * same document (`extracts[].yaml`, read with `CodeSpecsExtract.fromYaml`).
 * A case: `name`, `verdicts` (the YAML text of `impact/verdicts.yaml`),
 * `extracts` (bool), `backlinks` (a `codespecs-backlinks` index, or null),
 * `tests` (the YAML text of a test mapping, or null), `product`, `version`,
 * and `expect`: `refused` (SpecImpactSetRefusal.toJson) or null; `result`
 * (SpecImpactSet.toJson) or null; `evaluation` (impactEvaluationMarkdown) or
 * null.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every finding and refusal code must have a case; and the log is
 * compared with the committed `golden/impact_set/javascript.log` and byte for
 * byte with `dart.log`. `UPDATE_IMPACT_SET=1` (or `UPDATE_CORPUS=1`) rewrites
 * `javascript.log` from the outcomes.
 *
 * Run alone with `node tests/impact_set_case_runner.js`; the
 * conformance runner runs it as one of its tiers ({@link runImpactSetTier}).
 */

const fs = require('fs');
const path = require('path');

const {
  CodeSpecsAreaCatalog,
  CodeSpecsExtract,
  SpecDocument,
  SpecImpactFindingCode,
  SpecImpactSetRefusal,
  SpecImpactSetRefusalCode,
  SpecImpactVerdicts,
  SpecModel,
  impactEvaluationMarkdown,
  impactSet,
  readImpactTestsMap,
  specImpactWalk,
  writeEmbeddedYaml,
} = require('../tom_som_runtime/index.js');
const { jsonText, parseOrderedJson } = require('../tom_som_runtime/spec_json_schema');

const _PKG_ROOT = path.dirname(__dirname);
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'impact_set');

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

/** The walk, catalogue and extracts of the corpus in `corpus`. */
function impactSetContext(corpus) {
  const read = (name) => JSON.parse(fs.readFileSync(path.join(corpus, name), 'utf8'));
  const codespecs = read('codespecs_extract_cases.json');
  const demo = new SpecDocument();
  demo.loadJson(read('state.json'));
  return {
    walk: specImpactWalk(SpecModel.fromJson(read('model.meta.json')), new Map([['Demo', demo]])),
    catalog: CodeSpecsAreaCatalog.fromJson(codespecs.catalog),
    extracts: codespecs.extracts.map((x) => CodeSpecsExtract.fromYaml(x.yaml)),
  };
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/** The outcome of case `c`, as its `expect`. */
function runImpactSetCase(c, ctx) {
  try {
    const verdicts = SpecImpactVerdicts.read(_str(c, 'verdicts'));
    const testsText = _optStr(c, 'tests');
    const tests = testsText === null ? null : readImpactTestsMap(testsText);
    const backlinks = _get(c, 'backlinks');
    const set = impactSet({
      walk: ctx.walk,
      verdicts,
      catalog: ctx.catalog,
      extracts: _get(c, 'extracts') === true ? ctx.extracts : null,
      backlinks: backlinks instanceof Map ? backlinks : null,
      tests,
      product: _optStr(c, 'product'),
      version: _optStr(c, 'version'),
    });
    return _o([
      ['refused', null],
      ['result', set.toJson()],
      [
        'evaluation',
        impactEvaluationMarkdown(verdicts, set, {
          product: _optStr(c, 'product'),
          version: _optStr(c, 'version'),
        }),
      ],
    ]);
  } catch (e) {
    if (!(e instanceof SpecImpactSetRefusal)) throw e;
    return _o([
      ['refused', e.toJson()],
      ['result', null],
      ['evaluation', null],
    ]);
  }
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

function _esc(s) {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/**
 * The log of every case, as `impactSetLog` of the Dart runner writes it: a
 * header, then per case its `CASE` line, the refusal, or the findings, the set
 * as YAML and the evaluation (`expects`, one per case, each read as the corpus
 * holds it: every object a `Map`).
 */
function impactSetLog(cases, expects) {
  const b = [];
  const w = (line) => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM impact set — corpus/impact_set_cases.json.');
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
    for (const f of _list(_get(result, 'findings'))) w(`FINDING\t${_esc(jsonText(f))}`);
    const set = _get(result, 'set');
    w(`SET\t${set === null || set === undefined ? '-' : _esc(writeEmbeddedYaml(set))}`);
    w(`EVALUATION\t${_esc(_str(e, 'evaluation'))}`);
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

function _sameSet(a, b) {
  return a.size === b.length && b.every((x) => a.has(x));
}

/**
 * Replays `impact_set_cases.json`: each case against its `expect`, the
 * coverage of the finding and refusal codes, and the log against
 * `javascript.log` (rewritten with `UPDATE_IMPACT_SET=1` or
 * `UPDATE_CORPUS=1`) and `dart.log`. `check` records each verdict.
 */
function runImpactSetTier(check) {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'impact_set_cases.json'), 'utf8'));
  const ctx = impactSetContext(_CORPUS);
  const cases = _get(data, 'cases');
  const expects = [];
  for (const c of cases) {
    const name = `impactSet.${_str(c, 'name')}`;
    let got;
    try {
      got = jsonText(runImpactSetCase(c, ctx));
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

  // Every finding and refusal code has a case.
  const findings = new Set();
  const refusals = new Set();
  for (const c of cases) {
    const e = _get(c, 'expect');
    const r = _get(e, 'refused');
    if (r instanceof Map) refusals.add(_str(r, 'code'));
    for (const f of _list(_get(_get(e, 'result'), 'findings'))) findings.add(_str(f, 'code'));
  }
  check(
    'impactSet.coverage.findingCodes',
    _sameSet(findings, Object.values(SpecImpactFindingCode)),
    Array.from(findings).join(','),
  );
  check(
    'impactSet.coverage.refusalCodes',
    _sameSet(refusals, Object.values(SpecImpactSetRefusalCode)),
    Array.from(refusals).join(','),
  );

  const log = impactSetLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'javascript.log');
  if (process.env.UPDATE_IMPACT_SET === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'impactSet.log == golden/impact_set/javascript.log',
    own === log,
    own === null ? 'javascript.log is missing (UPDATE_IMPACT_SET=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('impactSet.log == golden/impact_set/dart.log', log === dart, _firstDiff(log, dart));
}

function main() {
  let passed = 0;
  const failed = [];
  runImpactSetTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} impact-set checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}

module.exports = {
  impactSetContext,
  runImpactSetCase,
  impactSetLog,
  runImpactSetTier,
};
