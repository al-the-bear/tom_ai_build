/**
 * The release the section-history and release-report tests read: three
 * review rounds of a Solution Blueprint, each ended with `roundEnd`, its
 * report kept — a port of `tom_som_dart_runtime/test/section_history_scenario.dart`.
 * Used by `spec_section_history_test.ts` and `spec_release_report_test.ts`
 * (over the release fixtures in `tests/fixtures/release/`).
 *
 * - round-1: FRE-REQU-1's statement (marked) and description (by hand,
 *   unattributed); EXTINT-ITEM-1's name; STAGE-STAG-1's name; the root's
 *   content.
 * - round-2: FRE-REQU-2 moved before FRE-REQU-1 (FRE-REQU-1 is now
 *   `FRE-REQU-LST-2`) and its statement changed; EXTINT-ITEM-1 renamed
 *   EXTINT-ITEM-9.
 * - round-3: FRE-REQU-1's statement again; STAGE-STAG-1 removed; the root's
 *   content changed and a take-in's conflict block added to it.
 *
 * A module only: run as a file it does nothing.
 */

import {
  SpecChangeContext,
  SpecChangeWriter,
  SpecDocument,
  SpecModel,
  SpecSchemaResolver,
  roundEnd,
} from '../src/index';

const _FRE = 'SBP/requirements/FRE-REQU-LST';
const _AT = '2027-03-01T10:00+01:00';

/** The conflict block a take-in leaves in the root's content. */
export const SECTION_HISTORY_CONFLICT =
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
export function sectionHistoryReports(init: {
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
  d.setContent('SBP/content', `${d.content('SBP/content')}\n\n${SECTION_HISTORY_CONFLICT}`);
  end(3, d);
  return reports;
}
