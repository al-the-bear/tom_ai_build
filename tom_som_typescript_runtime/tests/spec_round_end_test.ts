#!/usr/bin/env node
/**
 * The end of a review round (`tom_specs_release_cycles.md` §RCY-MRK-RND):
 * `compareSpecVersions` on every kind of change and `roundEnd` over the
 * release fixtures in `tests/fixtures/release/` (copies of the conformance
 * corpus's). A port of `tom_som_dart_runtime/test/spec_round_end_test.dart`;
 * the conformance tier `round_end_cases.json` replays the same functions case
 * by case, and checks every report against `change-report/1.0` (whose JSON
 * Schema is among the bundled copies).
 *
 * Build with `tsc`, then run `node dist/tests/spec_round_end_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  K_CHANGE_REPORT_SCHEMA_ID,
  SpecChangeContext,
  SpecChangeWriter,
  SpecCompareView,
  SpecDocument,
  SpecModel,
  SpecRoundEnd,
  SpecRoundEndRefusal,
  SpecRoundEndRefusalCode,
  SpecSchemaResolver,
  SpecVersionValueKind,
  buildSomMetaTree,
  compareSpecVersions,
  roundEnd,
} from '../src/index';
import type { SpecCompareViewValue, SpecRoundEndRefusalCodeValue } from '../src/index';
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

const _DIR = path.normalize(path.join(__dirname, '..', '..', 'tests', 'fixtures', 'release'));
const _REL = 'PRM/release/content';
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

const _sbp = (): SpecDocument => _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');

function _prm(fields: Record<string, string> = {}): SpecDocument {
  const d = _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement');
  for (const [k, v] of Object.entries(fields)) d.setFormField(_REL, k, v);
  return d;
}

function _writer(d: SpecDocument, item = 'CHI-ITEM-3'): SpecChangeWriter {
  return new SpecChangeWriter(d, new SpecChangeContext([item], { author: 'alice', at: _AT }), {
    model: _model,
  });
}

/** The changes of `to` against the fixture, as `kind what path field`. */
function _changes(to: SpecDocument, view: SpecCompareViewValue = SpecCompareView.RELEASE): string[] {
  return compareSpecVersions(_sbp(), to, { model: _model, view }).changes.map(
    (c) => `${c.kind} ${c.what} ${c.path}${c.field === null ? '' : ` ${c.field}`}`,
  );
}

// --- compareSpecVersions ---------------------------------------------------

_check(
  'compare: equal versions compare empty',
  compareSpecVersions(_sbp(), _sbp(), { model: _model }).isEmpty,
);

{
  const d = _sbp();
  d.setContent('SBP/content', 'The Blueprint, cut further.');
  d.setFormField(`${_FRE}-1/content`, 'statement', 'Tenant export v2');
  d.setFormField(`${_FRE}-1/content`, 'description', '');
  d.setFormField(`${_FRE}-1/content`, 'owner', 'platform');
  d.setHeadline(`${_FRE}-2`, 'Delegation expiry');
  d.setCodeSpec(`${_FRE}-1`, 'CsTenant');
  d.setUnits(`${_FRE}-1`, 'server');
  _eq('compare: values', _changes(d), [
    'changed content SBP/content',
    `added codeSpec ${_FRE}-1 @codeSpec`,
    `added units ${_FRE}-1 @units`,
    `removed formField ${_FRE}-1/content description`,
    `added formField ${_FRE}-1/content owner`,
    `changed formField ${_FRE}-1/content statement`,
    `added headline ${_FRE}-2 @headline`,
  ]);
  const c = compareSpecVersions(_sbp(), d, { model: _model }).changes.find(
    (x) => x.field === 'statement',
  );
  _eq('compare: values: section', c?.section, `${_FRE}-1`);
  _eq('compare: values: old', c?.oldValue, 'Tenant export');
  _eq('compare: values: new', c?.newValue, 'Tenant export v2');
}

{
  const d = _sbp();
  d.addListItem('SBP/FPE-ITEM-LST', 'FPE-ITEM-9');
  d.removeListItem('SBP/STAGE-STAG-LST-1');
  d.setItemSectionId('SBP/EXTINT-ITEM-LST-1', 'EXTINT-ITEM-5');
  d.moveListItem(_model, `${_FRE}-2`, 0);
  _eq('compare: items by section id', _changes(d), [
    'changed itemId SBP/EXTINT-ITEM-LST-1',
    'added item SBP/FPE-ITEM-LST-3',
    'removed item SBP/STAGE-STAG-LST-1',
    `changed order ${_FRE}`,
  ]);
  const cmp = compareSpecVersions(_sbp(), d, { model: _model });
  const order = cmp.changes.find((c) => c.what === SpecVersionValueKind.ORDER);
  _eq('compare: items: old order', order?.oldValue, 'FRE-REQU-1,FRE-REQU-2');
  _eq('compare: items: new order', order?.newValue, 'FRE-REQU-2,FRE-REQU-1');
  // The moved items' values are compared with their own.
  _eq('compare: items: renamed', cmp.renamed.get(`${_FRE}-2`), `${_FRE}-1`);
}

{
  const d = _sbp();
  _writer(d).setFormField(`${_FRE}-1/content`, 'statement', 'Tenant export!');
  d.setFormField(
    `${_FRE}-2/content`,
    'description',
    'A delegation ends at the end of its validity window.{++ Soon.++}',
  );
  _eq('compare: the release view', _changes(d), [`changed formField ${_FRE}-1/content statement`]);
  _eq('compare: the raw view', _changes(d, SpecCompareView.RAW), [
    `changed formField ${_FRE}-1/content statement`,
    `changed formField ${_FRE}-2/content description`,
  ]);
}

{
  const from = _prm();
  const to = _prm();
  const p = 'PRM/dependencyChanges/content';
  const deps = to.embedded(p) as Array<Map<string, unknown>>;
  deps[0].set('status', 'blocked');
  to.setEmbedded(p, deps, { model: _model });
  const changes = compareSpecVersions(from, to, { model: _model }).changes;
  _eq('compare: embedded: one change', changes.length, 1);
  _eq('compare: embedded: content', changes[0]?.what, SpecVersionValueKind.CONTENT);
  _eq(
    'compare: embedded: by item key',
    (changes[0]?.embedded ?? []).map((e) => e.toJson()),
    [{ kind: 'changed', key: 'DEP-1', pointer: '/status', old: 'in-progress', new: 'blocked' }],
  );
}

// --- roundEnd --------------------------------------------------------------

function _end(to: SpecDocument, prm: SpecDocument | null = null, only = false): SpecRoundEnd {
  return roundEnd(_model, {
    prm: prm ?? _prm(),
    from: new Map([['a.sbp.tomspecs.yaml', _sbp()]]),
    to: new Map([['a.sbp.tomspecs.yaml', to]]),
    round: 'round-1',
    step: '03_review',
    fromCommit: 'a1',
    toCommit: 'b2',
    reportOnly: only,
  });
}

{
  const d = _sbp();
  _writer(d).setFormField(`${_FRE}-1/content`, 'statement', 'Tenant export!');
  d.setFormField(`${_FRE}-2/content`, 'statement', 'By hand');
  d.setFormField(
    `${_FRE}-2/content`,
    'description',
    'A delegation ends at the end of its validity window.{++ Soon.++}',
  );
  const r = _end(d);
  _eq('roundEnd: attribution', r.changes.map((c) => c.unattributed), [false, true]);
  _eq('roundEnd: change items', r.changes[0].changeItems, ['CHI-ITEM-3']);
  _eq('roundEnd: unattributed count', r.unattributedCount, 1);
  _eq(
    'roundEnd: chains',
    r.sections.map((s) => s.chain),
    ['SBP > REQS > FRE-REQU-LST > FRE-REQU-1', 'SBP > REQS > FRE-REQU-LST > FRE-REQU-2'],
  );
  _check('roundEnd: now holds the token', (r.sections[0].now ?? '').includes('{#CHI-ITEM-3}'));
  _check(
    'roundEnd: now holds the heading change ids',
    (r.sections[0].now ?? '').includes('changes="CHI-ITEM-1,CHI-ITEM-3"'),
  );
  _check(
    'roundEnd: the report is a change report',
    r.report.startsWith('<!-- docspec: change-report/1.0 -->\n'),
  );
  _eq('roundEnd: summary', r.data.summary, { changes: 2, sections: 2, unattributed: 1 });

  const clean = r.cleaned.get('a.sbp.tomspecs.yaml') as SpecDocument;
  _eq('roundEnd: cleaned value', clean.formField(`${_FRE}-1/content`, 'statement'), 'Tenant export!');
  _eq('roundEnd: heading ids kept', clean.changes(`${_FRE}-1`), ['CHI-ITEM-1', 'CHI-ITEM-3']);
  _eq(
    'roundEnd: proposals kept',
    clean.formField(`${_FRE}-2/content`, 'description'),
    'A delegation ends at the end of its validity window.{++ Soon.++}',
  );
  _eq(
    'roundEnd: removed',
    (r.removed.get('a.sbp.tomspecs.yaml') ?? []).map((m) => m.toJson()),
    [{ path: `${_FRE}-1/content`, field: 'statement' }],
  );
}

{
  const d = _sbp();
  _writer(d).setFormField(`${_FRE}-1/content`, 'statement', 'Tenant export!');
  const r = _end(d, null, true);
  _eq('roundEnd: reportOnly: one change', r.changes.length, 1);
  _eq('roundEnd: reportOnly removes nothing', r.cleaned.size, 0);
}

{
  const code = (prm: SpecDocument): SpecRoundEndRefusalCodeValue | null => {
    try {
      _end(_sbp(), prm);
    } catch (e) {
      if (e instanceof SpecRoundEndRefusal) return e.code;
      throw e;
    }
    return null;
  };
  _eq('roundEnd: refused prmInvalid', code(_sbp()), SpecRoundEndRefusalCode.PRM_INVALID);
  _eq(
    'roundEnd: refused notInWork',
    code(_prm({ status: 'released' })),
    SpecRoundEndRefusalCode.NOT_IN_WORK,
  );
}

{
  const d = _sbp();
  d.setFormField(`${_FRE}-2/content`, 'statement', 'By hand');
  const r = _end(d, _prm({ kind: 'initial' }));
  _eq('roundEnd: initial: one change', r.changes.length, 1);
  _eq('roundEnd: initial: not unattributed', r.changes[0].unattributed, false);
  _eq('roundEnd: initial: count', r.unattributedCount, 0);
}

// The change report's JSON Schema is bundled (no override folder needed).
_check(
  'the change report schema is bundled',
  SpecSchemaResolver.bundledIds.includes(K_CHANGE_REPORT_SCHEMA_ID),
);

if (_failed.length > 0) {
  process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
  for (const f of _failed) process.stdout.write(`  - ${f}\n`);
  process.exit(1);
}
process.stdout.write(`OK: ${_passed} round-end checks passed\n`);
