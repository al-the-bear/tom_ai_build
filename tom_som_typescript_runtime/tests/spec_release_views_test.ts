#!/usr/bin/env node
/**
 * Release views and notes over the release fixtures in
 * `tests/fixtures/release/` (copies of the conformance corpus's): the
 * features a release delivers (`releaseViewFeatures`) and its notes
 * (`releaseNotes`). A port of
 * `tom_som_dart_runtime/test/spec_release_views_test.dart`; the conformance
 * tier `release_views_cases.json` replays the view filter and the trace.
 *
 * Build with `tsc`, then run `node dist/tests/spec_release_views_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  buildSomMetaTree,
  releaseNotes,
  releaseViewFeatures,
  specDiff,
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

function _release(edit: (d: SpecDocument) => void = () => undefined): SpecRelease {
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

function main(): number {
  _test('features', () => {
    _eq('the features a release delivers', releaseViewFeatures(_release()), ['FPE-ITEM-1']);
    _eq(
      'a moved item delivers none',
      releaseViewFeatures(_release((d) => d.setFormField('PRM/CHI-ITEM-LST-1/content', 'status', 'moved'))),
      [],
    );
  });
  _test('notes in work', () => {
    const n = releaseNotes(_release());
    _eq('version', n.version, '1.1.0');
    _eq('not released', n.released, false);
    _eq(
      'the change set',
      n.items.map((i) => `${i.id} ${i.category} ${i.status}`),
      [
        'CHI-ITEM-1 cFeature specified',
        'CHI-ITEM-2 fDefect realized',
        'CHI-ITEM-3 dFix taken',
        'CHI-ITEM-4 aRequest moved',
        'CHI-ITEM-5 bInternal delivered',
        'CHI-ITEM-6 dFix proposed',
      ],
    );
    _eq('no delivery', [n.delivered.length, n.notDelivered.length, n.diff], [0, 0, null]);
  });
  _test('notes released', () => {
    const before = _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');
    const after = _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');
    after.setContent('SBP/content', 'Changed.');
    const diff = specDiff(_model, {
      from: new Map([['sbp', before]]),
      to: new Map([['sbp', after]]),
      fromLabel: '1.0.0',
      toLabel: '1.1.0',
    });
    const n = releaseNotes(
      _release((d) => d.setFormField(_REL, 'status', 'released')),
      { diff },
    );
    _eq('delivered', n.delivered.map((i) => i.id), ['CHI-ITEM-5']);
    _eq('not delivered', n.notDelivered.length, 5);
    _eq('changed', n.diff![0].counts['changed'], 1);
    _eq('one section', n.diff![0].sections.length, 1);
  });
  _test('initial', () => {
    const n = releaseNotes(
      _release((d) => d.setFormField(_REL, 'kind', 'initial')),
      {
        diff: specDiff(_model, {
          from: new Map(),
          to: new Map([['sbp', _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint')]]),
          toLabel: '1.0.0',
        }),
      },
    );
    _eq('no diff', n.diff, null);
    _eq('the change set', n.items.length, 6);
  });
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
