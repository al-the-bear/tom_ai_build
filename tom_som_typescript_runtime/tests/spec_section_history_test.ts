#!/usr/bin/env node
/**
 * A section's history from a release's round reports
 * (`tom_specs_release_cycles.md` §RCY-MRK-RND): `SpecChangeReport.read` and
 * `sectionHistory` over three review rounds of a Solution Blueprint, built
 * with `roundEnd` from the release fixtures in `tests/fixtures/release/`
 * (copies of the conformance corpus's), and `specSectionChain` /
 * `specListItemSectionId` on the Blueprint as the last round left it. A port
 * of `tom_som_dart_runtime/test/spec_section_history_test.dart` and its
 * scenario `section_history_scenario.dart`; the conformance tier
 * `section_history_cases.json` replays the same functions case by case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_section_history_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecChangeContext,
  SpecChangeReport,
  SpecChangeWriter,
  SpecDocument,
  SpecModel,
  SpecSchemaResolver,
  SpecSectionHistoryRefusal,
  SpecSectionHistoryRefusalCode,
  buildSomMetaTree,
  conflictBlocksOf,
  releaseChangeMarksOf,
  roundEnd,
  sectionHistory,
  specListItemSectionId,
  specSectionChain,
} from '../src/index';
import type { SpecSectionHistoryRefusalCodeValue } from '../src/index';
import { jsonText } from '../src/spec_json_schema';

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

function _contains(name: string, text: string | null, part: string): void {
  _check(name, text !== null && text.includes(part), `${JSON.stringify(part)} not in ${JSON.stringify(text)}`);
}

function _refused(name: string, code: SpecSectionHistoryRefusalCodeValue, f: () => unknown): void {
  try {
    f();
    _check(name, false, 'not refused');
  } catch (e) {
    _check(
      name,
      e instanceof SpecSectionHistoryRefusal && e.code === code,
      e instanceof SpecSectionHistoryRefusal ? `refused ${e.code}` : String(e),
    );
  }
}

const _DIR = path.normalize(path.join(__dirname, '..', '..', 'tests', 'fixtures', 'release'));
const _FRE = 'SBP/requirements/FRE-REQU-LST';
const _AT = '2027-03-01T10:00+01:00';

const _model = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_DIR, 'release.meta.json'), 'utf8')),
);

function _load(name: string, rootType: string): SpecDocument {
  return SpecDocument.fromYaml(
    fs.readFileSync(path.join(_DIR, name), 'utf8'),
    buildSomMetaTree(_model, rootType),
  );
}

// ---------------------------------------------------------------------------
// The scenario (section_history_scenario.dart)
// ---------------------------------------------------------------------------

/** The conflict block a take-in leaves in the root's content. */
const _CONFLICT =
  '> ⚖️ **X-1 — Conflicting changes:** SBP, paragraph 0\n' +
  '> - (base) The Tom UAM Solution Blueprint, cut down for the export.\n' +
  '> - (a) **1.0.1:** The Tom UAM Solution Blueprint, cut down for the ' +
  'patch.\n' +
  '>\n' +
  '> **Decision:**';

/**
 * The three round reports of the release, in round order, as `[name, text]`;
 * `sbp` and `prm` are fresh copies of the documents (the release in work).
 * `documents` receives the Blueprint as each round left it (its marks
 * removed).
 *
 * - round-1: FRE-REQU-1's statement (marked) and description (by hand,
 *   unattributed); EXTINT-ITEM-1's name; STAGE-STAG-1's name; the root's
 *   content.
 * - round-2: FRE-REQU-2 moved before FRE-REQU-1 (FRE-REQU-1 is now
 *   `FRE-REQU-LST-2`) and its statement changed; EXTINT-ITEM-1 renamed
 *   EXTINT-ITEM-9.
 * - round-3: FRE-REQU-1's statement again; STAGE-STAG-1 removed; the root's
 *   content changed and a take-in's conflict block added to it.
 */
function _sectionHistoryReports(init: {
  model: SpecModel;
  sbp: SpecDocument;
  prm: SpecDocument;
  schemas?: SpecSchemaResolver | null;
  documents?: SpecDocument[] | null;
}): Array<[string, string]> {
  const { model, prm } = init;
  const schemas = init.schemas ?? null;
  const writer = (d: SpecDocument, item: string): SpecChangeWriter =>
    new SpecChangeWriter(d, new SpecChangeContext([item], { author: 'alice', at: _AT }), {
      model,
      schemas,
    });
  const copy = (d: SpecDocument): SpecDocument => {
    const c = new SpecDocument();
    c.loadJson(d.toJson());
    return c;
  };

  const reports: Array<[string, string]> = [];
  let current = init.sbp;
  const end = (n: number, to: SpecDocument): void => {
    const result = roundEnd(model, {
      prm,
      from: new Map([['a.sbp.tomspecs.yaml', current]]),
      to: new Map([['a.sbp.tomspecs.yaml', to]]),
      round: `round-${n}`,
      step: `03_review/${n}`,
      fromCommit: `${String(n).repeat(8)}a`,
      toCommit: `${String(n + 1).repeat(8)}a`,
      schemas,
    });
    reports.push([`phase3/03_review/${n}/round-${n}.change-report.md`, result.report]);
    current = result.cleaned.get('a.sbp.tomspecs.yaml') ?? to;
    init.documents?.push(current);
  };

  // round-1
  let d = copy(current);
  writer(d, 'CHI-ITEM-3').setFormField(`${_FRE}-1/content`, 'statement', 'Tenant export with audit');
  d.setFormField(`${_FRE}-1/content`, 'description', 'A tenant administrator exports the whole tenant.');
  writer(d, 'CHI-ITEM-3').setFormField('SBP/EXTINT-ITEM-LST-1/content', 'name', 'Tenant export API v2');
  writer(d, 'CHI-ITEM-1').setFormField('SBP/STAGE-STAG-LST-1/content', 'name', 'Stage 1: pilot');
  writer(d, 'CHI-ITEM-3').setContent(
    'SBP/content',
    'The Tom UAM Solution Blueprint, cut down for the export.',
  );
  end(1, d);

  // round-2
  d = copy(current);
  writer(d, 'CHI-ITEM-5').moveListItem(model, `${_FRE}-2`, 0);
  writer(d, 'CHI-ITEM-5').setItemSectionId('SBP/EXTINT-ITEM-LST-1', 'EXTINT-ITEM-9');
  writer(d, 'CHI-ITEM-5').setFormField(`${_FRE}-1/content`, 'statement', 'Delegation expiry at midnight');
  end(2, d);

  // round-3
  d = copy(current);
  writer(d, 'CHI-ITEM-5').setFormField(`${_FRE}-2/content`, 'statement', 'Tenant export with signed audit');
  writer(d, 'CHI-ITEM-1').removeListItem('SBP/STAGE-STAG-LST-1');
  writer(d, 'CHI-ITEM-3').setContent(
    'SBP/content',
    'The Tom UAM Solution Blueprint, cut down for the export of tenants.',
  );
  d.setContent('SBP/content', `${d.content('SBP/content')}\n\n${_CONFLICT}`);
  end(3, d);
  return reports;
}

const _rounds: SpecDocument[] = [];
const _texts = _sectionHistoryReports({
  model: _model,
  sbp: _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint'),
  prm: _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement'),
  documents: _rounds,
});

function _reports(): SpecChangeReport[] {
  return _texts.map(([n, t]) => SpecChangeReport.read(t, n));
}

// ---------------------------------------------------------------------------
// The text readers
// ---------------------------------------------------------------------------

_eq(
  'releaseChangeMarksOf reads the release change marks only',
  releaseChangeMarksOf(
    'Keep {++ this ++}{#CHI-ITEM-3} and {~~ a ~> b ~~}{@alice ' +
      '2027-03-01T10:00+01:00}{#CHI-ITEM-1,1.0.1:CHI-ITEM-4}, ' +
      '{--gone--}{#CHI-ITEM-2}, not {++ a proposal ++}.',
  ).map((m) => m.toJson()),
  [
    { kind: 'insertion', removed: '', added: 'this', changeItems: ['CHI-ITEM-3'] },
    { kind: 'substitution', removed: 'a', added: 'b', changeItems: ['CHI-ITEM-1', '1.0.1:CHI-ITEM-4'] },
    { kind: 'deletion', removed: 'gone', added: '', changeItems: ['CHI-ITEM-2'] },
  ],
);
_eq('releaseChangeMarksOf: none without a token', releaseChangeMarksOf('No {++ token ++} here.'), []);
_eq(
  'conflictBlocksOf reads every conflict block as written',
  conflictBlocksOf(`Text.\n\n${_CONFLICT}\n\nMore.`),
  [_CONFLICT],
);
_eq('conflictBlocksOf: none', conflictBlocksOf('No block.'), []);

// ---------------------------------------------------------------------------
// specSectionChain
// ---------------------------------------------------------------------------

{
  const now = _rounds[_rounds.length - 1];
  _eq(
    'specSectionChain: a moved item by its own id',
    specSectionChain(_model, now, `${_FRE}-2`),
    'SBP > REQS > FRE-REQU-LST > FRE-REQU-1',
  );
  _eq(
    'specSectionChain: a renamed item',
    specSectionChain(_model, now, 'SBP/EXTINT-ITEM-LST-1'),
    'SBP > EXTINT-ITEM-LST > EXTINT-ITEM-9',
  );
  // A removal renumbers no item: STAGE-STAG-2 keeps its path.
  _eq(
    'specSectionChain: an item after a removal',
    specSectionChain(_model, now, 'SBP/STAGE-STAG-LST-2'),
    'SBP > STAGE-STAG-LST > STAGE-STAG-2',
  );
  _eq('specSectionChain: no root', specSectionChain(_model, now, 'XYZ/a'), null);
  _eq('specListItemSectionId: an item', specListItemSectionId(_model, now, `${_FRE}-1`), 'FRE-REQU-2');
  _eq('specListItemSectionId: no item', specListItemSectionId(_model, now, 'SBP'), null);
}

// ---------------------------------------------------------------------------
// SpecChangeReport.read
// ---------------------------------------------------------------------------

{
  const r = _reports()[0];
  _eq('read: kind', r.kind, 'round');
  _eq('read: product', r.product, 'tom_uam');
  _eq('read: version', r.version, '1.1.0');
  _eq('read: round', r.round, 'round-1');
  _eq('read: step', r.step, '03_review/1');
  _eq('read: fromCommit', r.fromCommit, '11111111a');
  _eq('read: toCommit', r.toCommit, '22222222a');
  const fre = r.sections.find((s) => s.path === `${_FRE}-1`);
  _eq('read: chain', fre?.chain ?? null, 'SBP > REQS > FRE-REQU-LST > FRE-REQU-1');
  _eq('read: document', fre?.document ?? null, 'a.sbp.tomspecs.yaml');
  _contains('read: start', fre?.start ?? null, '| Statement | Tenant export |');
  _contains('read: now', fre?.now ?? null, '{++ with audit ++}');
  _eq(
    'read: every change',
    r.changes.length,
    (r.data.get('summary') as Map<string, unknown>).get('changes'),
  );

  const text = _texts[0][1];
  _refused('read: no CHANGES block', SpecSectionHistoryRefusalCode.REPORT_INVALID, () =>
    SpecChangeReport.read(text.substring(0, text.indexOf('## <!--[CHANGES]')), 'x.md'),
  );
  _refused('read: fails its schema', SpecSectionHistoryRefusalCode.REPORT_INVALID, () =>
    SpecChangeReport.read(text.replace('\nkind: round\n', '\nkind: weekly\n'), 'x.md'),
  );
  _refused('read: a fence not closed', SpecSectionHistoryRefusalCode.REPORT_INVALID, () =>
    SpecChangeReport.read(text.substring(0, text.lastIndexOf('```')), 'x.md'),
  );
}

// ---------------------------------------------------------------------------
// sectionHistory
// ---------------------------------------------------------------------------

{
  // A section changed in two of three rounds, moved in between.
  const h = sectionHistory(_reports(), { section: `${_FRE}-2` });
  _eq('moved: chain', h.chain, 'SBP > REQS > FRE-REQU-LST > FRE-REQU-1');
  _eq('moved: rounds', h.rounds.map((r) => r.report.round), ['round-1', 'round-3']);
  _eq('moved: paths', h.rounds.map((r) => r.section.path), [`${_FRE}-1`, `${_FRE}-2`]);
  _eq('moved: newestCommit', h.newestCommit, '44444444a');
  const md = h.markdown;
  _contains('moved: section', md, `Section: ${_FRE}-2\n`);
  _contains('moved: newest commit', md, 'NewestCommit: 44444444a\n');
  _contains('moved: rounds line', md, 'Rounds: round-1, round-3\n');
  // The release's changes from the base, each naming the items of the round
  // marks it overlaps; the hand edit names none.
  _contains(
    'moved: marked through the release',
    md,
    '| Statement | Tenant export{++ with signed audit++}{#CHI-ITEM-3,CHI-ITEM-5} |',
  );
  _contains('moved: the hand edit', md, 'exports the{++ whole++} tenant.');
  // Round by round, the unattributed change flagged.
  _contains(
    'moved: changes',
    md,
    'Changes: changed form field description, unattributed; ' +
      'changed form field statement (CHI-ITEM-3)',
  );
  _contains('moved: unattributed', md, 'Unattributed: 1\n');
  _contains('moved: round view', md, 'Tenant export with {++ signed ++}');
}

{
  // The chain given finds the same rounds; another section's chain at the
  // same path finds none.
  const h = sectionHistory(_reports(), {
    section: `${_FRE}-2`,
    chain: 'SBP > REQS > FRE-REQU-LST > FRE-REQU-1',
  });
  _eq('chain given: rounds', h.rounds.length, 2);
  const other = sectionHistory(_reports(), {
    section: 'SBP/STAGE-STAG-LST-1',
    chain: 'SBP > STAGE-STAG-LST > STAGE-STAG-2',
  });
  _eq('another chain: no history', other.hasHistory, false);
  _eq('another chain: no markdown', other.markdown, null);
}

{
  // A renamed item is followed through its section ids.
  const h = sectionHistory(_reports(), { section: 'SBP/EXTINT-ITEM-LST-1' });
  _eq(
    'renamed: chains',
    h.rounds.map((r) => r.section.chain),
    ['SBP > EXTINT-ITEM-LST > EXTINT-ITEM-1', 'SBP > EXTINT-ITEM-LST > EXTINT-ITEM-9'],
  );
  _contains('renamed: changes', h.markdown, 'Changes: changed section id');
  _contains('renamed: marked', h.markdown, '| Name | Tenant export API{++ v2++}{#CHI-ITEM-3} |');
}

{
  // An item removed in a later round shows its last state and the removal.
  const h = sectionHistory(_reports(), { section: 'SBP/STAGE-STAG-LST-1' });
  _eq('removed: last round', h.rounds[h.rounds.length - 1].toJson().removed, true);
  const md = h.markdown;
  _contains('removed: marked', md, '| Name | Stage 1{++: pilot++}{#CHI-ITEM-1} |');
  _contains('removed: removal', md, 'Removed in round-3 (CHI-ITEM-1).\n');
  _contains('removed: round view', md, 'Removed in this round; it stood:');
}

{
  // A take-in's conflict block as the round recorded it.
  const md = sectionHistory(_reports(), { section: 'SBP' }).markdown;
  _contains('conflict: marked', md, 'cut down{++ for the export of tenants++}');
  _contains('conflict: block', md, `Conflict recorded in round-3:\n\n${_CONFLICT}\n`);
}

{
  // A section no report holds has no history.
  const h = sectionHistory(_reports(), { section: 'SBP/STAGE-STAG-LST-2' });
  _eq('no history', h.hasHistory, false);
  _eq('no history: toJson', h.toJson().noHistory, true);
  _eq(
    'no history: another document',
    sectionHistory(_reports(), { section: `${_FRE}-2`, document: 'b.rsp.tomspecs.yaml' }).hasHistory,
    false,
  );
}

{
  // Refusals: a report that is no round report, two releases.
  const reports = _reports();
  const first = reports[0];
  const notRoundData = new Map(first.data);
  notRoundData.set('kind', 'base-to-release');
  const notRound = new SpecChangeReport(first.name, notRoundData, first.sections);
  _refused('refused: not a round report', SpecSectionHistoryRefusalCode.NOT_ROUND, () =>
    sectionHistory([notRound], { section: 'SBP' }),
  );
  const last = reports[reports.length - 1];
  const otherData = new Map(last.data);
  otherData.set('version', '1.2.0');
  const other = new SpecChangeReport(last.name, otherData, last.sections);
  _refused('refused: two releases', SpecSectionHistoryRefusalCode.MIXED_RELEASES, () =>
    sectionHistory([first, other], { section: 'SBP' }),
  );
}

if (_failed.length > 0) {
  process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
  for (const f of _failed) process.stdout.write(`  - ${f}\n`);
  process.exit(1);
}
process.stdout.write(`OK: ${_passed} section-history checks passed\n`);
