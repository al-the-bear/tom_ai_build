#!/usr/bin/env node
'use strict';

/**
 * The three-way merge tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `mergeThreeWay` and
 * `splitIntoFragments`. The case file
 * `tom_som_conformance/corpus/three_way_merge_cases.json` (its model
 * `change_marks.meta.json`, the document
 * `change_marks/change_marks.sbp.tomspecs.yaml`) is built by the Dart
 * reference (`tom_som_dart_runtime/test/three_way_merge_case_runner.dart`)
 * and replayed here as it replays it, the documents built as the round-end
 * tier builds them ({@link loadCaseDocument}).
 *
 * A case: `name`, `kind` (`merge` or `split`), `base`, `ours`, `theirs`
 * (documents `{file, edits}`; with `split`, `ours` is a list of
 * `{name, file, edits}` fragments, assembled first), `path` (or null), and
 * `expect`: `result` (SpecThreeWayReport.toJson with `clean`), `yaml` (the
 * merged document's YAML) — with `split`, `fragments` ({name: YAML}) instead.
 *
 * Every case's outcome is compared with its `expect` (compact JSON, key order
 * included); every merged document must read back from its YAML; and the log
 * is compared with the committed `golden/three_way_merge/javascript.log` and
 * byte for byte with `dart.log`. `UPDATE_THREE_WAY_MERGE=1` (or
 * `UPDATE_CORPUS=1`) rewrites `javascript.log` from the outcomes.
 *
 * Run alone with `node tests/three_way_merge_case_runner.js`;
 * the conformance runner runs it as one of its tiers
 * ({@link runThreeWayMergeTier}).
 */

const fs = require('fs');
const path = require('path');

const {
  SpecDocument,
  SpecModel,
  mergeThreeWay,
  splitIntoFragments,
  yamlEncode,
} = require('../tom_som_runtime/index.js');
const { jsonText, parseOrderedJson } = require('../tom_som_runtime/spec_json_schema');
const { ChangeMarksContext } = require('./change_mark_case_runner');
const { loadCaseDocument } = require('./round_end_case_runner');

const _PKG_ROOT = path.dirname(__dirname);
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'three_way_merge');

/** The log format version. */
const _LOG_FORMAT = 1;

function _get(m, key) {
  return m instanceof Map ? m.get(key) : undefined;
}

function _str(m, key) {
  return _get(m, key);
}

function _list(v) {
  return Array.isArray(v) ? v : [];
}

function _yaml(ctx, doc) {
  return yamlEncode(doc, ctx.tree('D00SolutionBlueprint'));
}

/** The outcome of case `c`, as its `expect`. */
function runThreeWayMergeCase(c, ctx) {
  const base = loadCaseDocument(ctx, _get(c, 'base'));
  const theirs = loadCaseDocument(ctx, _get(c, 'theirs'));
  const p = _get(c, 'path');
  const options = { model: ctx.model, path: typeof p === 'string' ? p : null };
  const result = (r) => parseOrderedJson(jsonText({ clean: r.clean, ...r.report.toJson() }));
  if (_get(c, 'kind') === 'split') {
    const fragments = new Map();
    for (const f of _list(_get(c, 'ours'))) fragments.set(_str(f, 'name'), loadCaseDocument(ctx, f));
    const ours = SpecDocument.assemble(fragments).document;
    const r = mergeThreeWay(base, ours, theirs, options);
    const back = splitIntoFragments(ctx.model, r.merged, fragments);
    const out = new Map();
    for (const [k, v] of back) out.set(k, _yaml(ctx, v));
    return new Map([
      ['result', result(r)],
      ['fragments', out],
    ]);
  }
  const ours = loadCaseDocument(ctx, _get(c, 'ours'));
  const r = mergeThreeWay(base, ours, theirs, options);
  return new Map([
    ['result', result(r)],
    ['yaml', _yaml(ctx, r.merged)],
  ]);
}

function _esc(s) {
  return s.replace(/\\/g, '\\\\').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/\t/g, '\\t');
}

/**
 * The log of every case, as `threeWayMergeLog` of the Dart runner writes it
 * (`expects`, one per case, each read as the corpus holds it: every object a
 * `Map`).
 */
function threeWayMergeLog(cases, expects) {
  const b = [];
  const w = (line) => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM three-way merge — corpus/three_way_merge_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w(`FORMAT\t${_LOG_FORMAT}`);
  for (let i = 0; i < cases.length; i++) {
    const e = expects[i];
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    w(`RESULT\t${_esc(jsonText(_get(e, 'result')))}`);
    const f = _get(e, 'fragments');
    if (f instanceof Map) {
      for (const [k, v] of f) w(`FRAGMENT\t${k}\t${_esc(String(v))}`);
    } else {
      w(`YAML\t${_esc(String(_get(e, 'yaml')))}`);
    }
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

/**
 * Replays `three_way_merge_cases.json`: each case against its `expect`, every
 * merged document through YAML, and the log against `javascript.log`
 * (rewritten with `UPDATE_THREE_WAY_MERGE=1` or `UPDATE_CORPUS=1`) and
 * `dart.log`. `check` records each verdict.
 */
function runThreeWayMergeTier(check) {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'three_way_merge_cases.json'), 'utf8'));
  const meta = JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8'));
  const ctx = new ChangeMarksContext(_CORPUS, SpecModel.fromJson(meta));
  const cases = _get(data, 'cases');
  const expects = [];
  for (const c of cases) {
    const name = `threeWayMerge.${_str(c, 'name')}`;
    let got;
    try {
      got = jsonText(runThreeWayMergeCase(c, ctx));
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

  // Every merged document reads back from its YAML.
  const tree = ctx.tree('D00SolutionBlueprint');
  for (const c of cases) {
    const e = _get(c, 'expect');
    const yamls = [];
    const y = _get(e, 'yaml');
    if (typeof y === 'string') yamls.push(y);
    const f = _get(e, 'fragments');
    if (f instanceof Map) for (const v of f.values()) yamls.push(String(v));
    yamls.forEach((yaml, k) => {
      const name = `threeWayMerge.${_str(c, 'name')}.yaml${yamls.length > 1 ? `.${k}` : ''}`;
      try {
        const again = yamlEncode(SpecDocument.fromYaml(yaml, tree), tree);
        check(name, again === yaml, _firstDiff(again, yaml));
      } catch (err) {
        check(name, false, `threw ${err instanceof Error ? (err.stack ?? err.message) : String(err)}`);
      }
    });
  }

  const log = threeWayMergeLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'javascript.log');
  if (process.env.UPDATE_THREE_WAY_MERGE === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'threeWayMerge.log == golden/three_way_merge/javascript.log',
    own === log,
    own === null ? 'javascript.log is missing (UPDATE_THREE_WAY_MERGE=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('threeWayMerge.log == golden/three_way_merge/dart.log', log === dart, _firstDiff(log, dart));
}

function main() {
  let passed = 0;
  const failed = [];
  runThreeWayMergeTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} three-way merge checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}

module.exports = {
  runThreeWayMergeCase,
  threeWayMergeLog,
  runThreeWayMergeTier,
};
