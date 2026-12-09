#!/usr/bin/env node
/**
 * The document side of the defect tools (`specCriteria`) over the
 * defect-tools tier's fixture in the conformance corpus. A port of
 * `tom_som_dart_runtime/test/spec_defect_tools_test.dart`.
 *
 * Build with `tsc`, then run `node dist/tests/spec_defect_tools_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import { SpecDocument, SpecModel, buildSomMetaTree, specCriteria } from '../src/index';

let _passed = 0;
const _failed: string[] = [];

function _eq(name: string, got: unknown, want: unknown): void {
  const g = JSON.stringify(got);
  const w = JSON.stringify(want);
  if (g === w) _passed++;
  else _failed.push(`${name}: got ${g}, want ${w}`);
}

const _CORPUS = path.normalize(path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'));
const _model = SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_CORPUS, 'defect_criteria.meta.json'), 'utf8')));
const _doc = SpecDocument.fromYaml(
  fs.readFileSync(path.join(_CORPUS, 'defect_criteria', 'defect_criteria.sbp.tomspecs.yaml'), 'utf8'),
  buildSomMetaTree(_model, 'D00SolutionBlueprint'),
);

function main(): number {
  const criteria = specCriteria(new Map([['sbp', _doc]]));
  _eq(
    'every place counted',
    criteria.map((c) => `${c.sectionId} ${c.kind} ${c.itemId}`),
    [
      'RULEXM-EXAM-1 example BRULE-RULE-LIMIT',
      'FACRIT-CRIT-1 criterion BRULE-RULE-LIMIT',
      'FACRIT-CRIT-2 criterion BRULE-RULE-LIMIT',
      'FAEXM-EXAM-1 example BRULE-RULE-LIMIT',
      'INTESC-TEST-1 scenario EXTINT-INTF-ERP',
      'ACE-CRIT-1 criterion FRE-REQU-ORDER',
      'RQTSC-TEST-1 testCase FRE-REQU-ORDER',
    ],
  );
  _eq(
    'the clarifications',
    criteria.filter((c) => c.isClarification).map((c) => `${c.sectionId} ${c.origin}`),
    ['FACRIT-CRIT-2 1.0.1:CHI-ITEM-1', 'ACE-CRIT-1 1.1.0:CHI-ITEM-2'],
  );
  _eq('empty', specCriteria(new Map([['empty', new SpecDocument()]])).length, 0);
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
