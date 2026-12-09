#!/usr/bin/env node
/**
 * The defect-tools tier of the conformance corpus: `specCriteria`, the
 * document side of `tomspecs :spec-derivation-check` and `:spec-suite-check`.
 * The case file `tom_som_conformance/corpus/defect_criteria_cases.json` (over
 * its own model and document) is built by the Dart reference
 * (`tom_som_dart_runtime/test/defect_criteria_case_runner.dart`) and replayed
 * here as it replays it: every case against its `expect`, every criterion
 * list kind covered, the log against `golden/defect_criteria/typescript.log`
 * (rewritten with `UPDATE_DEFECT_CRITERIA=1` or `UPDATE_CORPUS=1`) and byte
 * for byte against `dart.log`.
 *
 * Build with `tsc`, then run `node dist/tests/defect_criteria_case_runner.js`;
 * the conformance runner runs it as one of its tiers.
 */

import * as fs from 'fs';
import * as path from 'path';

import { K_CRITERION_LISTS, SpecDocument, SpecModel, buildSomMetaTree, specCriteria } from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';

const _PKG_ROOT = path.dirname(path.dirname(__dirname));
const _CONFORMANCE = path.normalize(path.join(_PKG_ROOT, '..', 'tom_som_conformance'));
const _CORPUS = path.join(_CONFORMANCE, 'corpus');
const _GOLDEN = path.join(_CONFORMANCE, 'golden', 'defect_criteria');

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

/** The outcome of case `c`, as its `expect`. */
export function runDefectCriteriaCase(c: Case, model: SpecModel, file: string): Record<string, unknown> {
  const d = SpecDocument.fromYaml(
    fs.readFileSync(path.join(_CORPUS, file), 'utf8'),
    buildSomMetaTree(model, 'D00SolutionBlueprint'),
  );
  for (const e of _list(_get(c, 'edits'))) {
    const p = _str(e, 'path');
    switch (_str(e, 'op')) {
      case 'formField':
        d.setFormField(p, _str(e, 'field'), _str(e, 'value'));
        break;
      case 'clear':
        d.removeValuesUnder(p);
        break;
      default:
        throw new Error(`unknown edit ${_str(e, 'op')}`);
    }
  }
  const criteria = specCriteria(new Map([['defect_criteria.sbp.tomspecs.yaml', d]]));
  return {
    criteria: criteria.map((x) => x.toJson()),
    clarifications: criteria.filter((x) => x.isClarification).map((x) => x.sectionId),
  };
}

function _opt(v: Json): string {
  return v === null || v === undefined ? '-' : String(v);
}

/** The log of every case, as `defectCriteriaLog` of the Dart runner writes it. */
export function defectCriteriaLog(cases: Case[], expects: Json[]): string {
  const b: string[] = [];
  const w = (line: string): void => {
    b.push(line, '\n');
  };
  w('# TomSpecs SOM defect tools, the document side — corpus/defect_criteria_cases.json.');
  w('# Dart and TypeScript must emit byte-identical output.');
  w('FORMAT\t1');
  for (let i = 0; i < cases.length; i++) {
    const e = expects[i];
    w(`CASE\t${i}\t${_str(cases[i], 'name')}`);
    for (const x of _list(_get(e, 'criteria'))) {
      w(
        `CRITERION\t${_str(x, 'document')}\t${_str(x, 'sectionId')}\t${_str(x, 'kind')}\t` +
          `${_str(x, 'itemId')}\t${_opt(_get(x, 'origin'))}`,
      );
    }
    const cl = _list(_get(e, 'clarifications'));
    w(`CLARIFICATIONS\t${cl.length === 0 ? '-' : cl.map(String).join(',')}`);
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

/** Replays `defect_criteria_cases.json`; `check` records each verdict. */
export function runDefectCriteriaTier(check: (name: string, ok: boolean, detail?: string) => void): void {
  const data = parseOrderedJson(fs.readFileSync(path.join(_CORPUS, 'defect_criteria_cases.json'), 'utf8'));
  const model = SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_CORPUS, _str(data, 'model')), 'utf8')));
  const file = _str(data, 'document');
  const cases = _get(data, 'cases') as Case[];
  const expects: Json[] = [];
  const kinds = new Set<string>();
  for (const c of cases) {
    const name = `defect_criteria.${_str(c, 'name')}`;
    let got: string;
    try {
      got = jsonText(runDefectCriteriaCase(c, model, file));
    } catch (e) {
      check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
      expects.push(new Map());
      continue;
    }
    const want = jsonText(_get(c, 'expect'));
    check(name, got === want, `got ${got} want ${want}`);
    expects.push(parseOrderedJson(got));
    for (const x of _list(_get(_get(c, 'expect'), 'criteria'))) kinds.add(_str(x, 'kind'));
  }
  const missing = [...new Set(Object.values(K_CRITERION_LISTS))].filter((k) => !kinds.has(k));
  check('defect_criteria.every criterion list kind has a case', missing.length === 0, `missing ${missing.join(', ')}`);
  const log = defectCriteriaLog(cases, expects);
  const ownPath = path.join(_GOLDEN, 'typescript.log');
  if (process.env.UPDATE_DEFECT_CRITERIA === '1' || process.env.UPDATE_CORPUS === '1') {
    fs.mkdirSync(_GOLDEN, { recursive: true });
    fs.writeFileSync(ownPath, log);
  }
  const own = fs.existsSync(ownPath) ? fs.readFileSync(ownPath, 'utf8') : null;
  check(
    'defect_criteria.log == golden/defect_criteria/typescript.log',
    own === log,
    own === null ? 'typescript.log is missing (UPDATE_DEFECT_CRITERIA=1 writes it)' : _firstDiff(log, own),
  );
  const dart = fs.readFileSync(path.join(_GOLDEN, 'dart.log'), 'utf8');
  check('defect_criteria.log == golden/defect_criteria/dart.log', log === dart, _firstDiff(log, dart));
}

function main(): number {
  let passed = 0;
  const failed: string[] = [];
  runDefectCriteriaTier((name, ok, detail = '') => {
    if (ok) passed++;
    else failed.push(detail ? `${name}: ${detail}` : name);
  });
  if (failed.length > 0) {
    process.stdout.write(`FAIL: ${failed.length}/${passed + failed.length} checks failed\n`);
    for (const f of failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${passed} defect criteria checks passed\n`);
  return 0;
}

if (require.main === module) {
  process.exit(main());
}
