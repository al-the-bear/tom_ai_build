#!/usr/bin/env node
/**
 * The history reset at a major and the clarification merge (`majorBaseline`,
 * `clarificationWorklist`, `checkClarifications`;
 * `tom_specs_release_cycles.md` §RCY-MAJ, §RCY-DEF-MRG) over the
 * history-reset tier's model and Blueprint in the conformance corpus. A port
 * of `tom_som_dart_runtime/test/spec_major_baseline_test.dart`; the
 * conformance tier `major_baseline_cases.json` replays the baseline case by
 * case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_major_baseline_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecClarificationFindingCode,
  SpecDocument,
  SpecImpactTestMapping,
  SpecModel,
  SpecReleasePart,
  buildSomMetaTree,
  checkClarifications,
  clarificationWorklist,
  majorBaseline,
  testMappingsOfBacklinks,
} from '../src/index';
import { revisionEntriesOf } from './major_baseline_case_runner';

let _passed = 0;
const _failed: string[] = [];

function _check(name: string, ok: boolean, detail = ''): void {
  if (ok) _passed++;
  else _failed.push(detail ? `${name}: ${detail}` : name);
}

function _eq(name: string, got: unknown, want: unknown): void {
  const g = JSON.stringify(got);
  const w = JSON.stringify(want);
  _check(name, g === w, `got ${g}, want ${w}`);
}

function _test(name: string, body: () => void): void {
  try {
    body();
  } catch (e) {
    _check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
  }
}

const _CORPUS = path.normalize(path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'));
const _model = SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_CORPUS, 'major_baseline.meta.json'), 'utf8')));
const _RULE = 'SBP/BRULE-RULE-LST-1';
const _CRIT = `${_RULE}/examplesAndCriteria/FACRIT-CRIT-LST`;

function _blueprint(): SpecDocument {
  return SpecDocument.fromYaml(
    fs.readFileSync(path.join(_CORPUS, 'major_baseline', 'major_baseline.sbp.tomspecs.yaml'), 'utf8'),
    buildSomMetaTree(_model, 'D00SolutionBlueprint'),
  );
}

const _TESTS = [
  new SpecImpactTestMapping('test/limit_test.dart', ['FACRIT-CRIT-2']),
  new SpecImpactTestMapping('test/limit_warning_test.dart', ['FACRIT-CRIT-3']),
  new SpecImpactTestMapping('test/limit_cents_test.dart', [`${_RULE}/examplesAndCriteria/FAEXM-EXAM-LST-1`]),
];

function testBaseline(): void {
  _test('majorBaseline', () => {
    const asked: string[] = [];
    const r = majorBaseline(_model, {
      documents: new Map([
        ['a', _blueprint()],
        ['b', _blueprint()],
      ]),
      release: new SpecReleasePart({ path: '', version: '2.0.0', kind: 'major', status: 'inWork' }),
      previous: new SpecReleasePart({ path: '', version: '1.4.0', status: 'released', tag: 'v1.4.0' }),
      reachable: (x) => {
        asked.push(x);
        return true;
      },
      deliveryRecord: 'DLR',
      date: '2026-12-09',
    });
    _eq('the git check is asked once per revision', asked, ['c1', 'c2']);
    _eq('dropped', r.droppedCount, 4);
    const doc = r.written.get('a')!;
    _eq('no change mark', [...doc.changesPaths], []);
    _eq(
      'the one entry',
      revisionEntriesOf(doc, 'SBP/documentControl/RVENT-REVS-LST').map((e) => e['id']),
      ['RVENT-REVS-BASELINE-2'],
    );
    _eq('the clarifications untouched', doc.formField(`${_CRIT}-2/content`, 'origin'), '1.0.1:CHI-ITEM-1');
  });
}

function testWorklist(): void {
  _test('clarificationWorklist', () => {
    const w = clarificationWorklist(new Map([['sbp', _blueprint()]]), { tests: _TESTS, changeItem: 'CHI-ITEM-4' });
    const item = w.items[0];
    _eq('one item', w.items.length, 1);
    _eq('its id', item.sectionId, 'BRULE-RULE-LIMIT');
    _eq('its headline', item.headline, 'The order limit');
    _eq('its main text', item.mainText, { statement: 'An order above the limit is refused.' });
    _eq(
      'the clarifications',
      item.clarifications.map((c) => [c.sectionId, c.kind, c.tests]),
      [
        ['FACRIT-CRIT-2', 'criterion', ['test/limit_test.dart']],
        ['FACRIT-CRIT-3', 'criterion', ['test/limit_warning_test.dart']],
        ['FAEXM-EXAM-1', 'example', ['test/limit_cents_test.dart']],
      ],
    );
    _eq('the overlaps', item.overlaps, [['FACRIT-CRIT-2', 'FACRIT-CRIT-3']]);
    _eq('the change item', w.toJson()['changeItem'], 'CHI-ITEM-4');
  });
  _test('testMappingsOfBacklinks', () => {
    const m = testMappingsOfBacklinks({
      declarations: [
        {
          package: 'shop_shared',
          file: 'lib/limit.dart',
          name: 'OrderLimit',
          docSpec: [{ token: 'FACRIT-CRIT-2', description: 'the limit' }],
          tokens: ['FACRIT-CRIT-2', 'BRULE-RULE-LIMIT'],
        },
        { package: 'x', file: 'y', name: 'Z', tokens: [] },
      ],
    });
    _eq('one mapping', m.map((x) => [x.test, x.sections]), [
      ['shop_shared/lib/limit.dart#OrderLimit', ['FACRIT-CRIT-2', 'BRULE-RULE-LIMIT']],
    ]);
  });
}

function _worklist(): Record<string, unknown> {
  return JSON.parse(
    JSON.stringify(clarificationWorklist(new Map([['sbp', _blueprint()]]), { tests: _TESTS }).toJson()),
  ) as Record<string, unknown>;
}

function _example(w: Record<string, unknown>): Record<string, unknown> {
  const item = (w['items'] as Record<string, unknown>[])[0];
  return (item['clarifications'] as Record<string, unknown>[])[2];
}

function testCheck(): void {
  _test('nothing merged', () => {
    const c = checkClarifications(new Map([['sbp', _blueprint()]]), _worklist(), { tests: _TESTS });
    _eq('three not folded', c.findings.map((f) => f.code), [
      SpecClarificationFindingCode.CLARIFICATION_NOT_FOLDED,
      SpecClarificationFindingCode.CLARIFICATION_NOT_FOLDED,
      SpecClarificationFindingCode.CLARIFICATION_NOT_FOLDED,
    ]);
  });
  _test('the merge', () => {
    const doc = _blueprint();
    doc.setFormField(
      `${_RULE}/content`,
      'statement',
      'An order above the limit is refused; an order of exactly the limit is accepted without a ' +
        'warning; the limit is compared to the cent.',
    );
    doc.removeListItem(`${_CRIT}-3`);
    const w = _worklist();
    const e = _example(w);
    e['decision'] = 'kept';
    e['reason'] = 'the example is the boundary the main text names';
    const c = checkClarifications(new Map([['sbp', doc]]), w, {
      tests: [_TESTS[0], new SpecImpactTestMapping('test/limit_warning_test.dart', ['FACRIT-CRIT-2']), _TESTS[2]],
    });
    _eq('no finding', c.findings.length, 0);
    _eq('the outcomes', c.outcomes.map(([, id, o]) => `${id} ${o}`), [
      'FACRIT-CRIT-2 folded',
      'FACRIT-CRIT-3 combined',
      'FAEXM-EXAM-1 kept',
    ]);
  });
  _test('the findings', () => {
    const doc = _blueprint();
    doc.setFormField(`${_RULE}/content`, 'statement', 'Rewritten.');
    doc.setFormField(`${_CRIT}-2/content`, 'origin', '');
    const w = _worklist();
    _example(w)['decision'] = 'kept';
    const c = checkClarifications(new Map([['sbp', doc]]), w, {
      tests: [_TESTS[0], new SpecImpactTestMapping('test/limit_warning_test.dart', ['FACRIT-CRIT-9'])],
    });
    _eq('the findings', c.findings.map((f) => `${f.code} ${f.sectionId}`), [
      'clarificationNotFolded FACRIT-CRIT-2',
      'clarificationTestUnmapped FACRIT-CRIT-3',
      'clarificationTestUnmapped FAEXM-EXAM-1',
      'clarificationNotFolded FAEXM-EXAM-1',
    ]);
  });
}

function main(): number {
  testBaseline();
  testWorklist();
  testCheck();
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
