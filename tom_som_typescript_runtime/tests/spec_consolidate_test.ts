#!/usr/bin/env node
/**
 * The consolidation of a major (`consolidate`, `tom_specs_release_cycles.md`
 * §RCY-PRM-DLV) over the release fixtures in `tests/fixtures/release/`
 * (copies of the conformance corpus's): the corpus release document as the
 * minor 1.1.0, released, beside the initial development. A port of
 * `tom_som_dart_runtime/test/spec_consolidate_test.dart`; the conformance
 * tier `consolidate_cases.json` replays the function case by case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_consolidate_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecConsolidatedItem,
  SpecConsolidationFindingCode,
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  buildSomMetaTree,
  consolidate,
  releaseMinorLine,
} from '../src/index';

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

const _DIR = path.normalize(path.join(__dirname, '..', '..', 'tests', 'fixtures', 'release'));
const _REL = 'PRM/release/content';

const _model = SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_DIR, 'release.meta.json'), 'utf8')));

function _load(name: string, rootType: string): SpecDocument {
  return SpecDocument.fromYaml(fs.readFileSync(path.join(_DIR, name), 'utf8'), buildSomMetaTree(_model, rootType));
}

function _release(edit: (d: SpecDocument) => void): SpecRelease {
  const prm = _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement');
  edit(prm);
  const r = SpecRelease.read(
    new SpecDocumentSet(_model, [
      ['prm', prm],
      ['sbp', _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint')],
    ]),
  );
  if (r === null) throw new Error('a release without a PRM');
  return r;
}

function _item(items: readonly SpecConsolidatedItem[], key: string): SpecConsolidatedItem {
  const i = items.find((x) => x.item === key);
  if (i === undefined) throw new Error(`no item ${key}`);
  return i;
}

const minor = _release((d) => d.setFormField(_REL, 'status', 'released'));
const initial = _release((d) => {
  d.setFormField(_REL, 'version', '1.0.0');
  d.setFormField(_REL, 'kind', 'initial');
  d.setFormField(_REL, 'status', 'released');
  d.setFormField(_REL, 'base', '');
  d.removeValuesUnder('PRM/CHI-ITEM-LST');
  d.removeValuesUnder('PRM/deliveryRecord');
});

function testDelivered(): void {
  const t = 'the delivered item, the switched-off feature, what is open';
  _test(t, () => {
    const c = consolidate([minor, initial]);
    _eq(`${t}: releases`, c.releases, ['1.0.0', '1.1.0']);
    _eq(`${t}: major`, c.major, 1);
    _eq(`${t}: findings`, c.findings.length, 0);
    // CHI-ITEM-5 is delivered; its feature-less internal change delivers no
    // feature.
    const i5 = _item(c.items, '1.1.0:CHI-ITEM-5');
    _eq(`${t}: i5 delivered`, i5.delivered, true);
    _eq(`${t}: i5 lines`, i5.lines, ['1.1']);
    // CHI-ITEM-6 replays an item of 1.0.2, a release not given.
    const i6 = _item(c.items, '1.1.0:CHI-ITEM-6');
    _eq(`${t}: i6 replaces`, i6.replaces, '1.0.2:CHI-ITEM-1');
    _eq(`${t}: replayedBy`, _item(c.items, '1.0.2:CHI-ITEM-1').replayedBy, ['1.1.0:CHI-ITEM-6']);
    // FPE-ITEM-2 is switched off and delivered by no release.
    _eq(
      `${t}: switched off`,
      c.notDelivered.switchedOff.map((s) => s.feature),
      ['FPE-ITEM-2'],
    );
    _eq(`${t}: switchedOffIn`, c.features.find((f) => f.id === 'FPE-ITEM-2')?.switchedOffIn, ['1.1.0']);
    // Items taken or later not delivered.
    _eq(
      `${t}: not delivered`,
      c.notDelivered.items.map((n) => n.item),
      ['1.1.0:CHI-ITEM-1', '1.1.0:CHI-ITEM-2', '1.1.0:CHI-ITEM-3'],
    );
    _eq(
      `${t}: open`,
      c.openDependencyChanges.map((d) => d.id),
      ['DEP-1'],
    );
  });
}

function testInWork(): void {
  const t = 'a release in work is left out and reported';
  _test(t, () => {
    const inWork = _release((d) => d.setFormField(_REL, 'version', '1.2.0'));
    const c = consolidate([initial, minor, inWork]);
    _eq(`${t}: leftOut`, c.leftOut, ['prm']);
    _eq(
      `${t}: codes`,
      c.findings.map((f) => f.code),
      [SpecConsolidationFindingCode.DELIVERED_WITHOUT_RELEASE, SpecConsolidationFindingCode.NOT_RELEASED],
    );
  });
}

function testMinorLine(): void {
  _test('releaseMinorLine', () => {
    _eq('releaseMinorLine: 1.4.2', releaseMinorLine('1.4.2'), '1.4');
    _eq('releaseMinorLine: null', releaseMinorLine(null), null);
  });
}

function main(): number {
  testDelivered();
  testInWork();
  testMinorLine();
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
