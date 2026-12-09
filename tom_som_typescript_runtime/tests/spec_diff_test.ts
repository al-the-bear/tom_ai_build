#!/usr/bin/env node
/**
 * The semantic diff of two specification versions (RC-T1): `specDiff` and
 * `specDiffMarkdown` over the release fixtures in `tests/fixtures/release/`
 * (copies of the conformance corpus's). A port of
 * `tom_som_dart_runtime/test/spec_diff_test.dart`; the conformance tier
 * `diff_cases.json` replays the same functions case by case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_diff_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecChangeContext,
  SpecChangeWriter,
  SpecDiffChangeKind,
  SpecDiffMarks,
  SpecDiffRefusal,
  SpecDiffRefusalCode,
  SpecDocument,
  SpecModel,
  buildSomMetaTree,
  specDiff,
  specDiffMarkdown,
} from '../src/index';
import type { SpecDiffMarksValue } from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';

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
const _FRE = 'SBP/requirements/FRE-REQU-LST';
const _SBP_NAME = 'a.sbp.tomspecs.yaml';
const _PRM_NAME = 'a.prm.tomspecs.yaml';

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
const _prm = (): SpecDocument =>
  _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement');

function _copy(d: SpecDocument): SpecDocument {
  const c = new SpecDocument();
  c.loadJson(d.toJson());
  return c;
}

function _one(name: string, d: SpecDocument): Map<string, SpecDocument> {
  return new Map([[name, d]]);
}

/** The changes of `to` against `from` (each one Blueprint), as JSON. */
function _changes(
  from: SpecDocument,
  to: SpecDocument,
  options: { marks?: SpecDiffMarksValue; path?: string | null } = {},
): Record<string, unknown>[] {
  const d = specDiff(_model, {
    from: _one(_SBP_NAME, from),
    to: _one(_SBP_NAME, to),
    marks: options.marks,
    path: options.path,
  });
  if (d.documents.length !== 1) throw new Error(`${d.documents.length} documents`);
  return d.documents[0].changes.map((c) => c.toJson());
}

const _s = (v: unknown): string => (v === undefined ? 'null' : String(v));

// --- equal sides -----------------------------------------------------------
{
  const d = specDiff(_model, { from: _one(_SBP_NAME, _sbp()), to: _one(_SBP_NAME, _sbp()) });
  _check('equal: isEmpty', d.isEmpty);
  _eq('equal: counts', d.counts, { added: 0, removed: 0, moved: 0, changed: 0, total: 0 });
}

// --- values ------------------------------------------------------------------
{
  const to = _sbp();
  to.setContent('SBP/content', 'The Tom UAM Solution Blueprint, cut more.');
  to.setFormField(`${_FRE}-1/content`, 'statement', 'Tenant export v2');
  to.setFormField(`${_FRE}-1/content`, 'description', '');
  to.setFormField(`${_FRE}-1/content`, 'owner', 'platform');
  to.setHeadline(`${_FRE}-2`, 'Delegation expiry');
  to.setCodeSpec(`${_FRE}-1`, 'CsTenant');
  to.setUnits(`${_FRE}-1`, 'server');
  const changes = _changes(_sbp(), to);
  _eq(
    'values: kinds, paths, fields',
    changes.map((c) => `${_s(c.kind)} ${_s(c.path)} ${_s(c.field)}`),
    [
      'changed SBP/content null',
      `added ${_FRE}-1 @codeSpec`,
      `added ${_FRE}-1 @units`,
      `removed ${_FRE}-1/content description`,
      `added ${_FRE}-1/content owner`,
      `changed ${_FRE}-1/content statement`,
      `added ${_FRE}-2 @headline`,
    ],
  );
  _eq(
    'values: the statement with its word diff and change ids',
    changes.find((c) => c.field === 'statement'),
    {
      path: `${_FRE}-1/content`,
      kind: 'changed',
      field: 'statement',
      old: 'Tenant export',
      new: 'Tenant export v2',
      textDiff: 'Tenant export {++ v2 ++}',
      changeIds: ['CHI-ITEM-1'],
    },
  );
}

// --- items -------------------------------------------------------------------
{
  const to = _sbp();
  const added = to.addListItem('SBP/FPE-ITEM-LST', 'FPE-ITEM-9');
  to.setFormField(`${added}/content`, 'name', 'Audit export');
  to.removeListItem('SBP/STAGE-STAG-LST-1');
  to.setItemSectionId('SBP/EXTINT-ITEM-LST-1', 'EXTINT-ITEM-5');
  _eq('items: added, removed, renamed', _changes(_sbp(), to), [
    {
      path: 'SBP/EXTINT-ITEM-LST-1',
      kind: 'changed',
      field: '@sectionId',
      old: 'EXTINT-ITEM-1',
      new: 'EXTINT-ITEM-5',
    },
    { path: added, kind: 'added' },
    { path: 'SBP/STAGE-STAG-LST-1', kind: 'removed' },
  ]);
}

// --- moved and changed -----------------------------------------------------------
{
  const to = _sbp();
  to.moveListItem(_model, `${_FRE}-2`, 0);
  to.setFormField(`${_FRE}-1/content`, 'statement', 'Delegation expiry v2');
  const changes = _changes(_sbp(), to);
  _eq(
    'moved and changed: kinds and paths',
    changes.map((c) => `${_s(c.kind)} ${_s(c.path)}`),
    [`moved ${_FRE}-1`, `changed ${_FRE}-1/content`, `moved ${_FRE}-2`],
  );
  _eq('moved and changed: from', changes[0].from, `${_FRE}-2`);
  _eq('moved and changed: to', changes[0].to, `${_FRE}-1`);
}

// --- moved to another list ------------------------------------------------------
{
  const crit = 'FACRIT-CRIT-LST';
  const from = _sbp();
  from.setItemSectionId(`${_FRE}-2/${crit}-1`, 'FACRIT-CRIT-AUDIT');
  const to = _copy(from);
  const moved = to.addListItem(`${_FRE}-1/${crit}`, 'FACRIT-CRIT-AUDIT');
  for (const f of ['given', 'when', 'then', 'origin']) {
    const v = from.formField(`${_FRE}-2/${crit}-1/content`, f) as string;
    to.setFormField(`${moved}/content`, f, f === 'then' ? `${v} at once` : v);
  }
  to.removeListItem(`${_FRE}-2/${crit}-1`);
  _eq('moved to another list', _changes(from, to), [
    { path: moved, kind: 'moved', from: `${_FRE}-2/${crit}-1`, to: moved },
    {
      path: `${moved}/content`,
      kind: 'changed',
      field: 'then',
      old: 'the delegate loses access',
      new: 'the delegate loses access at once',
      textDiff: 'the delegate loses access {++ at once ++}',
    },
  ]);
}

// --- an embedded entry by key -----------------------------------------------------
{
  const p = 'PRM/dependencyChanges/content';
  const to = _prm();
  const deps = parseOrderedJson(jsonText(to.embedded(p))) as Array<Map<string, unknown>>;
  deps[0].set('status', 'blocked');
  to.setEmbedded(p, deps, { model: _model });
  const d = specDiff(_model, { from: _one(_PRM_NAME, _prm()), to: _one(_PRM_NAME, to) });
  _eq('embedded: one document', d.documents.length, 1);
  _eq('embedded: root', d.documents[0].root, 'PRM');
  _eq(
    'embedded: changed by key',
    d.documents[0].changes.map((c) => c.toJson()),
    [{ path: p, kind: 'changed', field: '#DEP-1/status', old: 'in-progress', new: 'blocked' }],
  );
}

// --- the marks modes ---------------------------------------------------------------
{
  const to = _sbp();
  new SpecChangeWriter(
    to,
    new SpecChangeContext(['CHI-ITEM-3'], { author: 'alice', at: '2027-03-01T10:00+01:00' }),
    { model: _model },
  ).setFormField(`${_FRE}-1/content`, 'statement', 'Tenant export, signed');
  const accepted = _changes(_sbp(), to);
  _eq('marks accept: one change', accepted.length, 1);
  _eq('marks accept: the new value', accepted[0]?.new, 'Tenant export, signed');
  _eq('marks accept: change ids', accepted[0]?.changeIds, ['CHI-ITEM-1', 'CHI-ITEM-3']);
  _eq('marks reject: no change', _changes(_sbp(), to, { marks: SpecDiffMarks.REJECT }), []);
  const kept = _changes(_sbp(), to, { marks: SpecDiffMarks.KEEP });
  _eq('marks keep: one change', kept.length, 1);
  _check(
    'marks keep: the token kept',
    String(kept[0]?.new).includes('{#CHI-ITEM-3}'),
    String(kept[0]?.new),
  );
}

// --- path ------------------------------------------------------------------------
{
  const to = _sbp();
  to.setFormField(`${_FRE}-1/content`, 'statement', 'Tenant export v2');
  to.setFormField(`${_FRE}-2/content`, 'statement', 'Delegation expiry v2');
  _eq(
    'path keeps a subtree',
    _changes(_sbp(), to, { path: `${_FRE}-2` }).map((c) => c.path),
    [`${_FRE}-2/content`],
  );
}

// --- an empty side; a document of one side only --------------------------------
{
  const d = specDiff(_model, { from: new Map(), to: _one(_SBP_NAME, _sbp()) });
  _eq('empty side: one document', d.documents.length, 1);
  _eq(
    'empty side: every change added',
    Array.from(new Set(d.documents[0].changes.map((c) => c.kind))),
    [SpecDiffChangeKind.ADDED],
  );
  const gone = specDiff(_model, {
    from: new Map([
      [_SBP_NAME, _sbp()],
      [_PRM_NAME, _prm()],
    ]),
    to: _one(_SBP_NAME, _sbp()),
  });
  _eq(
    'one side only: the documents',
    gone.documents.map((x) => x.document),
    [_SBP_NAME, _PRM_NAME],
  );
  _eq(
    'one side only: every change removed',
    Array.from(new Set(gone.documents[gone.documents.length - 1].changes.map((c) => c.kind))),
    [SpecDiffChangeKind.REMOVED],
  );
}

// --- a field of one side only ---------------------------------------------------
{
  const from = _sbp();
  from.setFormField(`${_FRE}-1/content`, 'legacy', 'old');
  const to = _sbp();
  to.setFormField(`${_FRE}-1/content`, 'successor', 'new');
  _eq(
    'a field of one side only: added or removed',
    _changes(from, to).map((c) => `${_s(c.kind)} ${_s(c.field)}`),
    ['removed legacy', 'added successor'],
  );
}

// --- fragments ------------------------------------------------------------------
{
  const whole = _sbp();
  const rest = _sbp();
  rest.removeValuesUnder('SBP/STAGE-STAG-LST');
  const stages = new SpecDocument();
  for (const n of [1, 2]) {
    const item = stages.addListItem('SBP/STAGE-STAG-LST', `STAGE-STAG-${n}`);
    stages.setFormField(`${item}/content`, 'name', n === 1 ? 'Stage 1' : 'Stage 2, piloted');
  }
  const d = specDiff(_model, {
    from: _one(_SBP_NAME, whole),
    to: new Map([
      [_SBP_NAME, rest],
      ['a.sbp.stages.tomspecs.yaml', stages],
    ]),
  });
  _eq('fragments: one document', d.documents.length, 1);
  _eq(
    'fragments: assembled first',
    d.documents[0].changes.map((c) => c.toJson()),
    [
      {
        path: 'SBP/STAGE-STAG-LST-2/content',
        kind: 'changed',
        field: 'name',
        old: 'Stage 2',
        new: 'Stage 2, piloted',
        textDiff: 'Stage {~~ 2 ~> 2, piloted ~~}',
      },
    ],
  );
  let code: string | null = null;
  try {
    specDiff(_model, {
      from: new Map([
        [_SBP_NAME, _sbp()],
        ['b.sbp.tomspecs.yaml', _sbp()],
      ]),
      to: _one(_SBP_NAME, _sbp()),
    });
  } catch (e) {
    if (!(e instanceof SpecDiffRefusal)) throw e;
    code = e.code;
  }
  _eq('fragments: overlapping fragments refused', code, SpecDiffRefusalCode.FROM_DOCUMENTS);
}

// --- the report -----------------------------------------------------------------
{
  const to = _sbp();
  to.setFormField(`${_FRE}-1/content`, 'statement', 'Tenant export v2');
  const md = specDiffMarkdown(
    specDiff(_model, {
      from: _one(_SBP_NAME, _sbp()),
      to: _one(_SBP_NAME, to),
      fromLabel: '1.0.0',
      toLabel: '1.1.0',
    }),
  );
  _eq(
    'the report',
    md,
    '# Specification Diff\n' +
      '\n' +
      'From: 1.0.0\n' +
      'To: 1.1.0\n' +
      'Summary: 1 change(s): 0 added, 0 removed, 0 moved, 1 changed\n' +
      '\n' +
      `## ${_SBP_NAME} (SBP)\n` +
      '\n' +
      `### \`${_FRE}-1\`\n` +
      '\n' +
      'Change ids: CHI-ITEM-1\n' +
      '\n' +
      `- **changed** \`${_FRE}-1/content\` \`statement\`\n` +
      '  - Old: Tenant export\n' +
      '  - New: Tenant export v2\n' +
      '  - Diff: Tenant export {++ v2 ++}\n',
  );
}

if (_failed.length > 0) {
  process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
  for (const f of _failed) process.stdout.write(`  - ${f}\n`);
  process.exit(1);
}
process.stdout.write(`OK: ${_passed} diff checks passed\n`);
