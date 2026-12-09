#!/usr/bin/env node
/**
 * The cross-product check's readers (`sharedSectionsOf`,
 * `sharedSectionValues`, `sectionExtract`; `tom_specs_model_rules.md`
 * §9.7.1) over the release fixtures in `tests/fixtures/release/` (copies of
 * the conformance corpus's). A port of
 * `tom_som_dart_runtime/test/spec_sync_check_test.dart`; the verdicts are the
 * conformance tier `sync_check_cases.json`'s.
 *
 * Build with `tsc`, then run `node dist/tests/spec_sync_check_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  buildSomMetaTree,
  sectionExtract,
  sharedSectionValues,
  sharedSectionsOf,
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

/** A map's entries sorted by key: map equality regardless of order. */
function _entries(m: Map<string, string> | Record<string, string>): [string, string][] {
  const e = m instanceof Map ? Array.from(m.entries()) : Object.entries(m);
  return e.sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0));
}

function _test(name: string, body: () => void): void {
  try {
    body();
  } catch (e) {
    _check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
  }
}

const _DIR = path.normalize(path.join(__dirname, '..', '..', 'tests', 'fixtures', 'release'));
const _EXT1 = 'SBP/EXTINT-ITEM-LST-1';

const _model = SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_DIR, 'release.meta.json'), 'utf8')));

function _sbp(): SpecDocument {
  return SpecDocument.fromYaml(
    fs.readFileSync(path.join(_DIR, 'release.sbp.tomspecs.yaml'), 'utf8'),
    buildSomMetaTree(_model, 'D00SolutionBlueprint'),
  );
}

function testRegister(): void {
  const t = 'the register: its entries with their values, relation equal by default';
  _test(t, () => {
    const doc = _sbp();
    doc.setFormField('SBP/SHSEC-SHAR-LST-1/content', 'role', 'consumer');
    const entries = sharedSectionsOf(new SpecDocumentSet(_model, [['sbp', doc]]));
    _eq(`${t}: count`, entries.length, 1);
    const e = entries[0];
    _eq(`${t}: id`, e.id, 'SHSEC-SHAR-1');
    _eq(`${t}: localSection`, e.localSection, _EXT1);
    _eq(`${t}: partnerProduct`, e.partnerProduct, 'tom_core');
    _eq(`${t}: relation`, e.relation, 'equal');
    _eq(`${t}: role`, e.role, 'consumer');
    _eq(`${t}: agreedVersion`, e.agreedVersion, null);
  });
}

function testValues(): void {
  const t = 'the values of a section: keyed relative to it, list items by stored id, release change marks accepted';
  _test(t, () => {
    const doc = _sbp();
    doc.setFormField(`${_EXT1}/content`, 'description', 'Exports a tenant as {~~JSON~>CSV~~}{#CHI-ITEM-3}.');
    _eq(
      `${t}: values`,
      _entries(sharedSectionValues(_model, doc, _EXT1)),
      _entries({
        'content#name': 'Tenant export API',
        'content#provider': 'tom_core',
        'content#description': 'Exports a tenant as CSV.',
      }),
    );
    const list = sharedSectionValues(_model, doc, 'SBP/FPE-ITEM-LST');
    _eq(`${t}: list keys`, Array.from(list.keys()), [
      'FPE-ITEM-LST[FPE-ITEM-1]/content#name',
      'FPE-ITEM-LST[FPE-ITEM-2]/content#name',
    ]);
  });
}

function testExtract(): void {
  const t = 'the extract holds the section and nothing else of the document';
  _test(t, () => {
    const x = sectionExtract(_model, _sbp(), _EXT1);
    _eq(`${t}: path`, x.path, _EXT1);
    _eq(`${t}: section`, x.document.hasValuesUnder(_EXT1), true);
    _eq(`${t}: features`, x.document.hasValuesUnder('SBP/FPE-ITEM-LST'), false);
    _eq(`${t}: register`, x.document.hasValuesUnder('SBP/SHSEC-SHAR-LST'), false);
    _eq(
      `${t}: values`,
      _entries(sharedSectionValues(_model, x.document, _EXT1)),
      _entries(sharedSectionValues(_model, _sbp(), _EXT1)),
    );
    _eq(`${t}: referenced`, x.referenced, []);
    _eq(`${t}: external`, x.external, []);
  });
}

function main(): number {
  testRegister();
  testValues();
  testExtract();
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
