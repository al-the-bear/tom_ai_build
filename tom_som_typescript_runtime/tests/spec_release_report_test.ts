#!/usr/bin/env node
/**
 * A release's change report (BP-9): `releaseReport` and
 * `baseToReleaseReport` over the release of `section_history_scenario.ts` —
 * the release fixtures in `tests/fixtures/release/` as the base, three review
 * rounds ended with `roundEnd`, the documents as the last round left them. A
 * port of `tom_som_dart_runtime/test/spec_release_report_test.dart`; the
 * conformance tier `release_report_cases.json` replays the same functions
 * case by case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_release_report_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecModel,
  SpecReleaseArtefactPart,
  SpecReleaseReport,
  SpecSectionHistoryRefusal,
  SpecSectionHistoryRefusalCode,
  SpecVersionChangeKind,
  buildSomMetaTree,
  releaseReport,
} from '../src/index';
import { jsonText } from '../src/spec_json_schema';
import { sectionHistoryReports } from './section_history_scenario';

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
  const g = jsonText(got);
  const w = jsonText(want);
  _check(name, g === w, `got ${g}, want ${w}`);
}

function _contains(name: string, text: string, part: string): void {
  _check(name, text.includes(part), `${JSON.stringify(part)} not in ${JSON.stringify(text)}`);
}

const _DIR = path.normalize(path.join(__dirname, '..', '..', 'tests', 'fixtures', 'release'));
const _SBP = 'a.sbp.tomspecs.yaml';

const _model = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_DIR, 'release.meta.json'), 'utf8')),
);

function _load(name: string, rootType: string): SpecDocument {
  return SpecDocument.fromYaml(
    fs.readFileSync(path.join(_DIR, name), 'utf8'),
    buildSomMetaTree(_model, rootType),
  );
}

function _base(): SpecDocument {
  return _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');
}

const _states: SpecDocument[] = [];
const _rounds = sectionHistoryReports({
  model: _model,
  sbp: _base(),
  prm: _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement'),
  documents: _states,
});

function _report(
  init: {
    rounds?: Array<[string, string]>;
    release?: SpecDocument;
    initial?: boolean;
  } = {},
): SpecReleaseReport {
  const initial = init.initial ?? false;
  return releaseReport(_model, {
    rounds: init.rounds ?? _rounds,
    base: initial ? null : new Map([[_SBP, _base()]]),
    release: new Map([[_SBP, init.release ?? _states[_states.length - 1]]]),
    product: 'tom_uam',
    version: '1.1.0',
    kind: initial ? 'initial' : 'minor',
    baseVersion: initial ? null : '1.0.0',
    artefacts: [
      new SpecReleaseArtefactPart('extracts', false, 'no --extracts given'),
      new SpecReleaseArtefactPart('code', true, '2 file(s), +10 -2 lines'),
    ],
  });
}

// ---------------------------------------------------------------------------
// The rounds in order, the base-to-release report, every change covered
// ---------------------------------------------------------------------------

{
  const r = _report();
  _eq(
    'covered: the round files',
    r.rounds.map(([f]) => f),
    [
      'rounds/01_round-1.change-report.md',
      'rounds/02_round-2.change-report.md',
      'rounds/03_round-3.change-report.md',
    ],
  );
  _eq('covered: copied as written', r.rounds[0][1], _rounds[0][1]);
  const b2r = r.baseToRelease;
  _eq('covered: data kind', b2r.data.kind, 'base-to-release');
  _eq('covered: data base', b2r.data.base, '1.0.0');
  _contains('covered: Kind', b2r.report, 'Kind: base-to-release\n');
  _contains('covered: Base', b2r.report, 'Base: 1.0.0\n');
  _contains('covered: In the Base', b2r.report, 'In the Base');
  _check('covered: changes', b2r.changes.length > 0);
  _eq('covered: checked', r.checked, true);
  _eq('covered: escaped', r.escaped.length, 0);
  _contains('covered: index', r.index, 'Every change from the base is covered');
  const total = (r.toJson().diff as Record<string, number>).total;
  _check('covered: diff total', total > 0, `total ${total}`);
}

// ---------------------------------------------------------------------------
// A change no round report holds escapes (a place no round touched; one a
// round touched counts as covered by path and field)
// ---------------------------------------------------------------------------

{
  const release = new SpecDocument();
  release.loadJson(_states[_states.length - 1].toJson());
  release.setFormField(
    'SBP/requirements/TERQ-REQU-LST-1/content',
    'statement',
    'Signed archives, changed after the last round',
  );
  const r = _report({ release });
  _eq(
    'escaped: the path',
    r.escaped.map((e) => e.toJson().path),
    ['SBP/requirements/TERQ-REQU-LST-1/content'],
  );
  _eq('escaped: the code', r.escaped.length === 1 ? r.escaped[0].toJson().code : null, 'escapedChange');
  _contains('escaped: index count', r.index, '1 of ');
  _contains('escaped: index code', r.index, '(escapedChange)');
}

// ---------------------------------------------------------------------------
// Without round reports every change escapes
// ---------------------------------------------------------------------------

{
  const r = _report({ rounds: [] });
  _eq('no rounds: every change escapes', r.escaped.length, r.baseToRelease.changes.length);
  _eq('no rounds: no files', r.rounds.length, 0);
}

// ---------------------------------------------------------------------------
// An initial development: compared against nothing, not checked
// ---------------------------------------------------------------------------

{
  const r = _report({ initial: true, rounds: [] });
  _eq('initial: not checked', r.checked, false);
  _eq('initial: none escaped', r.escaped.length, 0);
  _eq('initial: no base', 'base' in r.baseToRelease.data, false);
  _eq('initial: none unattributed', r.baseToRelease.unattributedCount, 0);
  _contains('initial: index', r.index, 'Not checked: an initial development');
  _eq(
    'initial: every change added',
    Array.from(new Set(r.baseToRelease.changes.map((c) => c.change.kind))),
    [SpecVersionChangeKind.ADDED],
  );
}

// ---------------------------------------------------------------------------
// The index: the release, the files in order, part two covered
// ---------------------------------------------------------------------------

{
  const index = _report().index;
  _check(
    'index: docspec line',
    index.startsWith('<!-- docspec: change-report/1.1 -->\n'),
    index.substring(0, 60),
  );
  _contains('index: Kind', index, 'Kind: release\n');
  _contains('index: Base', index, 'Base: 1.0.0\n');
  _eq(
    'index: the files in order',
    Array.from(index.matchAll(/^- \[([^\]]+)\]/gm)).map((m) => m[1]),
    [
      'rounds/01_round-1.change-report.md',
      'rounds/02_round-2.change-report.md',
      'rounds/03_round-3.change-report.md',
      'base-to-release.change-report.md',
      'generated-artefacts.md',
    ],
  );
  _contains('index: a part not given', index, '- extracts: not given — no --extracts given\n');
  _contains('index: a part given', index, '- code: 2 file(s), +10 -2 lines\n');
}

// ---------------------------------------------------------------------------
// Refusals: a report of another kind, one that does not read
// ---------------------------------------------------------------------------

{
  const b2r = _report().baseToRelease.report;
  try {
    _report({ rounds: [['x.change-report.md', b2r]] });
    _check('refused: another kind', false, 'not refused');
  } catch (e) {
    _check(
      'refused: another kind',
      e instanceof SpecSectionHistoryRefusal && e.code === SpecSectionHistoryRefusalCode.NOT_ROUND,
      String(e),
    );
  }
  try {
    _report({ rounds: [['y.change-report.md', '# nothing\n']] });
    _check('refused: does not read', false, 'not refused');
  } catch (e) {
    _check('refused: does not read', e instanceof SpecSectionHistoryRefusal, String(e));
  }
}

if (_failed.length > 0) {
  process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
  for (const f of _failed) process.stdout.write(`  - ${f}\n`);
  process.exit(1);
}
process.stdout.write(`OK: ${_passed} release-report checks passed\n`);
