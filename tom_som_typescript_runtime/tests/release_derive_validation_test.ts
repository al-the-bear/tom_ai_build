#!/usr/bin/env node
/**
 * A document of a release in work, mid-round (SOM §11.9.3, *Release change
 * marks*): what `deriveFields` and the instance tier read of it. A port of
 * `tom_som_dart_runtime/test/release_derive_validation_test.dart`.
 *
 * - A derive in a release in work (`changes`) reads the review marks still
 *   pending as proposed, as the document set's scan does when it reports
 *   `derivedChangePending`: the two name the same changes.
 * - A document whose only marks are release change marks validates: they are
 *   the release's own values, read accepted by every instance phase.
 * - A place following the revision history (a lookup with `newest`) is
 *   written plain in a release, the rest as release change marks.
 *
 * Build with `tsc`, then run `node dist/tests/release_derive_validation_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecChangeContext,
  SpecDeriveResult,
  SpecDocument,
  SpecModel,
  SpecReviewAnnotations,
  deriveFields,
  validateDocument,
} from '../src/index';

let _passed = 0;
const _failed: string[] = [];

function _check(name: string, ok: boolean, detail = ''): void {
  if (ok) {
    _passed++;
  } else {
    _failed.push(detail ? `${name}: ${detail}` : name);
  }
}

function _eq(name: string, got: unknown, want: unknown): void {
  const g = JSON.stringify(got);
  const w = JSON.stringify(want);
  _check(name, g === w, `got ${g}, want ${w}`);
}

const _AT = '2026-12-07T08:00+01:00';
const _CONTEXT = new SpecChangeContext(['CHI-ITEM-9'], { author: 'agent_spec_author', at: _AT });

const _CORPUS = path.normalize(
  path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'),
);

const _model = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_CORPUS, 'links.meta.json'), 'utf8')),
);

const _state = (
  JSON.parse(fs.readFileSync(path.join(_CORPUS, 'derive_cases.json'), 'utf8')) as {
    cases: Array<{ name: string; state: unknown }>;
  }
).cases.find((c) => c.name.startsWith('step 2: a copy, collected rows, a lookup'))!.state;

function _load(): SpecDocument {
  const d = new SpecDocument();
  d.loadJson(_state);
  return d;
}

function _places(r: SpecDeriveResult): string[] {
  return r.changes.map((c) => `${c.kind} ${c.path} ${c.field ?? ''}`).sort();
}

/** Derived throughout, then a review proposal on a lookup's source row. */
function _proposed(): SpecDocument {
  const doc = deriveFields(_model, _load(), { marked: false }).document;
  new SpecReviewAnnotations(doc).setMarked({
    path: 'BLU/REV-ITEM-LST-1/content',
    field: 'version',
    text: '1.2',
    author: 'agent_spec_author',
    at: _AT,
  });
  return doc;
}

function _releaseDeriveReadsProposals(): void {
  const doc = _proposed();
  // What the document set's scan runs for `derivedChangePending`.
  const scan = deriveFields(_model, doc, { dryRun: true });
  // What `tomAi_specDeriveFields` runs in a release in work.
  const release = deriveFields(_model, doc, { dryRun: true, changes: _CONTEXT });
  _check(
    'the scan finds the lookup',
    scan.changes.some(
      (c) => c.path === 'BLU/requirements/REQ-ITEM-LST-1/content' && c.field === 'lastVersion',
    ),
  );
  _eq('the release derive names the scan\'s changes', _places(release), _places(scan));
  _eq(
    'the release derive reads the proposal',
    release.changes.find((c) => c.field === 'lastVersion')?.newValue,
    '1.2',
  );
}

function _releaseMarksValidate(): void {
  const plain = deriveFields(_model, _load(), { marked: false }).document;
  const released = deriveFields(_model, _load(), { changes: _CONTEXT }).document;
  const marks = new SpecReviewAnnotations(released).list();
  _check('the derive wrote marks', marks.length > 0);
  _check('only release change marks', marks.every((a) => a.releaseChange));
  const errors = validateDocument(_model, released);
  _eq(
    'no pending link value',
    errors.filter((e) => e.code === 'linkValuePending').map((e) => e.path),
    [],
  );
  _eq(
    'no missing required field',
    errors.filter((e) => e.code === 'missingRequiredField').map((e) => e.path),
    [],
  );
  _eq(
    'the findings of the plain document',
    errors.map((e) => `${e.code} ${e.path}`),
    validateDocument(_model, plain).map((e) => `${e.code} ${e.path}`),
  );
}

function _historyPlaceWrittenPlain(): void {
  const doc = deriveFields(_model, _load(), { marked: false }).document;
  // A newer revision entry: the newest version moves to 1.1; and a lookup
  // source changed: the requirement's lastVersion moves too.
  const r = doc.addListItem('BLU/RVENT-REVS-LST');
  doc.setFormField(`${r}/content`, 'version', '1.1');
  doc.setFormField('BLU/REV-ITEM-LST-1/content', 'version', '1.3');
  const out = deriveFields(_model, doc, { changes: _CONTEXT }).document;

  // The history place: plain, no mark, the new value.
  _eq('the history place is plain', out.formField('BLU/STA', 'newestVersion'), '1.1');
  // The other derived place: a release change mark naming the item.
  const last = out.formField('BLU/requirements/REQ-ITEM-LST-1/content', 'lastVersion')!;
  _check('the other place names the item', last.includes('CHI-ITEM-9'), `got ${last}`);
  _eq(
    'no mark at the history place',
    new SpecReviewAnnotations(out)
      .list()
      .filter((a) => a.path === 'BLU/STA')
      .map((a) => a.path),
    [],
  );
}

function _reviewMarkStillPending(): void {
  _check(
    'a review proposal is still pending',
    validateDocument(_model, _proposed()).some((e) => e.code === 'linkValuePending'),
  );
}

function main(): number {
  for (const [name, fn] of [
    ['a release derive reads a pending review proposal as the set scan does', _releaseDeriveReadsProposals],
    ['a document holding only release change marks validates', _releaseMarksValidate],
    [
      'a place following the revision history (a lookup with newest) is ' +
        'written plain in a release, the rest as release change marks',
      _historyPlaceWrittenPlain,
    ],
    ['a pending review mark is still read as pending', _reviewMarkStillPending],
  ] as Array<[string, () => void]>) {
    try {
      fn();
    } catch (e) {
      _check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
    }
  }
  if (_failed.length > 0) {
    process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
    for (const f of _failed) process.stdout.write(`  - ${f}\n`);
    return 1;
  }
  process.stdout.write(`OK: ${_passed} release derive and validation checks passed\n`);
  return 0;
}

process.exit(main());
