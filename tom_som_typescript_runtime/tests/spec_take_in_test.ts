#!/usr/bin/env node
/**
 * A take-in (`takeIn`): a released patch merged into a minor in work as
 * marked changes, over the conformance corpus's change-marks model and
 * documents (`change_marks.meta.json`,
 * `change_marks/change_marks.sbp.tomspecs.yaml`,
 * `release/release.prm.tomspecs.yaml`): the base 1.0.0, the patch 1.0.2, the
 * minor 1.1.0 in work. The conformance tier `take_in_cases.json` replays the
 * same function case by case. Mirrors
 * `tom_som_dart_runtime/test/spec_take_in_test.dart`.
 *
 * Build with `tsc`, then run `node dist/tests/spec_take_in_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecChangeContext,
  SpecChangeWriter,
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecReleaseFindingCode,
  SpecReleasePart,
  SpecReviewAnnotations,
  SpecTakeInRefusal,
  SpecTakeInRefusalCode,
  SpecTakeInResult,
  SpecTakeInSide,
  buildSomMetaTree,
  releaseChecks,
  specReleaseOfPrm,
  takeIn,
  takeInFlowsForward,
} from '../src/index';
import { jsonText } from '../src/spec_json_schema';

let _passed = 0;
const _failed: string[] = [];

function _check(name: string, ok: boolean, detail = ''): void {
  if (ok) _passed++;
  else _failed.push(detail ? `${name}: ${detail}` : name);
}

function _eq(name: string, got: unknown, want: unknown): void {
  const g = jsonText(got);
  const w = jsonText(want);
  _check(name, g === w, `got ${g}, want ${w}`);
}

function _contains(name: string, got: string | null, part: string): void {
  _check(name, (got ?? '').includes(part), `${JSON.stringify(got)} lacks ${JSON.stringify(part)}`);
}

function _test(name: string, body: () => void): void {
  try {
    body();
  } catch (e) {
    _check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
  }
}

const _CORPUS = path.normalize(path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'));
const _REL = 'PRM/release/content';
const _FRE1 = 'SBP/requirements/FRE-REQU-LST-1';
const _FRE2 = 'SBP/requirements/FRE-REQU-LST-2';
const _TERQ1 = 'SBP/requirements/TERQ-REQU-LST-1';
const _AT = '2027-03-01T10:00+01:00';
const _NAME = 'a.sbp.tomspecs.yaml';

const _model = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_CORPUS, 'change_marks.meta.json'), 'utf8')),
);

/** A corpus document, plain (no embedded binding: its schemas are not read here). */
function _load(file: string, root: string): SpecDocument {
  const d = new SpecDocument();
  d.loadJson(
    SpecDocument.fromYaml(fs.readFileSync(path.join(_CORPUS, file), 'utf8'), buildSomMetaTree(_model, root)).toJson(),
  );
  return d;
}

function _sbp(): SpecDocument {
  return _load('change_marks/change_marks.sbp.tomspecs.yaml', 'D00SolutionBlueprint');
}

function _prm(version: string, kind: string, status: string, base: string): SpecDocument {
  const d = _load('release/release.prm.tomspecs.yaml', 'D14ProductReleaseManagement');
  d.setFormField(_REL, 'version', version);
  d.setFormField(_REL, 'kind', kind);
  d.setFormField(_REL, 'status', status);
  d.setFormField(_REL, 'base', base);
  return d;
}

function _writer(d: SpecDocument, item: string): SpecChangeWriter {
  return new SpecChangeWriter(d, new SpecChangeContext([item], { author: 'alice', at: _AT }), { model: _model });
}

function _release(): SpecTakeInSide {
  const sbp = _sbp();
  _writer(sbp, 'CHI-ITEM-3').setFormField(
    `${_FRE1}/content`,
    'description',
    'A tenant administrator exports the whole tenant.',
  );
  return new SpecTakeInSide(new Map([[_NAME, sbp]]), _prm('1.1.0', 'minor', 'inWork', '1.0.0'));
}

function _from(more?: (d: SpecDocument) => void): SpecTakeInSide {
  const sbp = _sbp();
  sbp.setFormField(`${_FRE2}/content`, 'statement', 'Delegation expiry at noon');
  sbp.setChanges(_FRE2, ['CHI-ITEM-6']);
  sbp.setFormField(`${_TERQ1}/content`, 'statement', 'Signed and dated archives');
  more?.(sbp);
  return new SpecTakeInSide(new Map([[_NAME, sbp]]), _prm('1.0.2', 'patch', 'released', '1.0.0'));
}

function _base(): SpecTakeInSide {
  return new SpecTakeInSide(new Map([[_NAME, _sbp()]]), _prm('1.0.0', 'minor', 'released', ''));
}

function _take(
  p: {
    release?: SpecTakeInSide;
    from?: SpecTakeInSide;
    base?: SpecTakeInSide;
    impact?: Record<string, unknown> | null;
    phase?: number | null;
  } = {},
): SpecTakeInResult {
  return takeIn(_model, {
    release: p.release ?? _release(),
    from: p.from ?? _from(),
    base: p.base ?? _base(),
    date: '2027-03-01',
    author: 'alice',
    at: _AT,
    impact: p.impact ?? null,
    phase: p.phase ?? null,
  });
}

_test('marks', () => {
  const t = 'marks';
  const r = _take();
  const doc = r.documents.get(_NAME) as SpecDocument;
  _eq(`${t}.changed`, r.changed, [_NAME]);
  // A mark naming the qualified item, and the heading change id qualified.
  _contains(`${t}.fre2 mark`, doc.formField(`${_FRE2}/content`, 'statement'), '{#1.0.2:CHI-ITEM-6}');
  _eq(`${t}.fre2 changes`, doc.changes(_FRE2), ['1.0.2:CHI-ITEM-6']);
  // TERQ-REQU-1 names CHI-ITEM-5 and 1.0.1:CHI-ITEM-4 in the patch: the
  // item of a third release keeps its own qualifier.
  _contains(
    `${t}.terq1 mark`,
    doc.formField(`${_TERQ1}/content`, 'statement'),
    '{#1.0.2:CHI-ITEM-5,1.0.1:CHI-ITEM-4}',
  );
  _check(
    `${t}.terq1 changes`,
    (doc.changes(_TERQ1) ?? []).includes('1.0.1:CHI-ITEM-4') &&
      (doc.changes(_TERQ1) ?? []).includes('1.0.2:CHI-ITEM-5'),
    String(doc.changes(_TERQ1)),
  );
  // The release's own mark stays.
  _contains(`${t}.own mark`, doc.formField(`${_FRE1}/content`, 'description'), '{#CHI-ITEM-3}');
  _eq(
    `${t}.marks`,
    r.marks.map((m) => `${m.kind} ${m.path} ${m.field ?? ''} ${m.items.join(',')}`),
    [
      `changed ${_FRE2}/content statement 1.0.2:CHI-ITEM-6`,
      `changed ${_TERQ1}/content statement 1.0.2:CHI-ITEM-5,1.0.1:CHI-ITEM-4`,
    ],
  );
  // takenIn written.
  const prm = r.prm as SpecDocument;
  const release = (specReleaseOfPrm(_model, prm) as NonNullable<ReturnType<typeof specReleaseOfPrm>>).release;
  _eq(
    `${t}.takenIn`,
    release.takenIn.map((x) => x.version),
    ['1.0.1', '1.0.2'],
  );
  const entry = release.takenIn[release.takenIn.length - 1];
  _eq(`${t}.takenIn date`, entry.date, '2027-03-01');
  _eq(`${t}.takenIn headline`, prm.headline(entry.path), 'Patch 1.0.2 taken in');
  _check(`${t}.takenIn id`, /^TAKREL-TAKE-[0-9]+$/.test(entry.id), entry.id);
  // The qualified items are of a release taken in: no unnamed change.
  const set = new SpecDocumentSet(_model, [
    [_NAME, doc],
    ['prm', prm],
  ]);
  const unnamed = releaseChecks(set).filter(
    (f) => f.code === SpecReleaseFindingCode.PRM_UNNAMED_CHANGE && String(f.concerns).includes('1.0.2'),
  );
  _eq(`${t}.no unnamed change`, unnamed.length, 0);
  // No impact set: nothing checked, the changed paths listed.
  _eq(`${t}.impactChecked`, r.impactChecked, false);
  _eq(`${t}.overlaps`, r.overlaps.length, 0);
  _check(`${t}.changedPaths`, r.changedPaths.length > 0);
  _check(`${t}.checks`, r.checks !== null);
  _eq(`${t}.no conflicts`, r.conflictCount, 0);
});

_test('items added and removed', () => {
  const t = 'items';
  const r = _take({
    from: _from((d) => {
      const item = d.addListItem('SBP/FPE-ITEM-LST', 'FPE-ITEM-3');
      d.setFormField(`${item}/content`, 'name', 'Audit export');
      d.setChanges(item, ['CHI-ITEM-7']);
      d.removeListItem('SBP/STAGE-STAG-LST-1');
      d.setChanges('SBP/STAGE-STAG-LST', ['CHI-ITEM-8']);
    }),
  });
  const doc = r.documents.get(_NAME) as SpecDocument;
  const added = doc.listItems('SBP/FPE-ITEM-LST').find((i) => doc.itemSectionId(i) === 'FPE-ITEM-3');
  _check(`${t}.added`, added !== undefined);
  if (added !== undefined) _eq(`${t}.added changes`, doc.changes(added), ['1.0.2:CHI-ITEM-7']);
  _eq(
    `${t}.marks`,
    r.marks.filter((m) => m.kind === 'added' || m.kind === 'removed').map((m) => `${m.kind} ${m.items.join(',')}`),
    ['added 1.0.2:CHI-ITEM-7', 'removed 1.0.2:CHI-ITEM-8'],
  );
  _check(`${t}.list changes`, (doc.changes('SBP/STAGE-STAG-LST') ?? []).includes('1.0.2:CHI-ITEM-8'));
});

_test('conflict', () => {
  const t = 'conflict';
  const r = _take({
    from: _from((d) => {
      d.setFormField(`${_FRE1}/content`, 'description', 'An admin exports.');
      d.setChanges(_FRE1, ['CHI-ITEM-1', 'CHI-ITEM-9']);
    }),
  });
  _eq(`${t}.count`, r.conflictCount, 1);
  const doc = r.documents.get(_NAME) as SpecDocument;
  // The release's value, marks and all, beside the block.
  _contains(`${t}.release value`, doc.formField(`${_FRE1}/content`, 'description'), '{#CHI-ITEM-3}');
  for (const p of Array.from(doc.contentPaths)) {
    doc.setContent(p, (doc.content(p) as string).split('> **Decision:**').join('> **Decision:** (b)'));
  }
  new SpecReviewAnnotations(doc).removeAllAnnotations();
  _eq(`${t}.decided`, doc.formField(`${_FRE1}/content`, 'description'), 'An admin exports.');
});

_test('overlap', () => {
  const t = 'overlap';
  const r = _take({
    impact: {
      written: [{ path: _FRE2 }],
      reliedOn: [{ path: 'SBP/EXTINT-ITEM-LST' }],
    },
  });
  _eq(`${t}.impactChecked`, r.impactChecked, true);
  _eq(
    `${t}.overlaps`,
    r.overlaps.map((o) => `${o.overlap} ${o.root} ${o.section}`),
    [`written SBP ${_FRE2}`],
  );
  // The same as a Map.
  const m = _take({
    impact: new Map<string, unknown>([['reliedOn', [new Map([['path', _TERQ1]])]]]) as unknown as Record<
      string,
      unknown
    >,
  });
  _eq(
    `${t}.map overlaps`,
    m.overlaps.map((o) => `${o.overlap} ${o.path}`),
    [`reliedOn ${_TERQ1}/content`],
  );
});

_test('refusals', () => {
  const t = 'refusals';
  const code = (f: () => SpecTakeInResult): string | null => {
    try {
      f();
    } catch (e) {
      if (e instanceof SpecTakeInRefusal) return e.code;
      throw e;
    }
    return null;
  };
  const initial = _release();
  initial.prm.setFormField(_REL, 'kind', 'initial');
  _eq(`${t}.noBase`, code(() => _take({ release: initial })), SpecTakeInRefusalCode.NO_BASE);
  _eq(`${t}.pastPhase3`, code(() => _take({ phase: 4 })), SpecTakeInRefusalCode.PAST_PHASE3);
  _eq(`${t}.phase 3`, code(() => _take({ phase: 3 })), null);
  const inWork = _from();
  inWork.prm.setFormField(_REL, 'status', 'inWork');
  _eq(`${t}.notReleased`, code(() => _take({ from: inWork })), SpecTakeInRefusalCode.NOT_RELEASED);
  const minor = _from();
  minor.prm.setFormField(_REL, 'kind', 'minor');
  _eq(`${t}.wrongDirection`, code(() => _take({ from: minor })), SpecTakeInRefusalCode.WRONG_DIRECTION);
  const other = _base();
  other.prm.setFormField(_REL, 'version', '0.9.0');
  _eq(`${t}.baseMismatch`, code(() => _take({ base: other })), SpecTakeInRefusalCode.BASE_MISMATCH);
  _eq(
    `${t}.prmInvalid`,
    code(() => _take({ release: new SpecTakeInSide(_release().documents, new SpecDocument()) })),
    SpecTakeInRefusalCode.PRM_INVALID,
  );
  try {
    _take({ phase: 4 });
  } catch (e) {
    const r = e as SpecTakeInRefusal;
    _eq(`${t}.toJson`, r.toJson(), {
      code: 'pastPhase3',
      message: 'the release is in Phase 4, past Phase 3: replay 1.0.2 with tomspecs :spec-replay instead',
    });
  }
  const again = _from();
  again.prm.setFormField(_REL, 'version', '1.0.1');
  const r = _take({ from: again });
  _eq(`${t}.alreadyTakenIn`, r.alreadyTakenIn, true);
  _eq(`${t}.alreadyTakenIn changed`, r.changed, []);
  _eq(`${t}.alreadyTakenIn prm`, r.prm, null);
});

_test('flows forward', () => {
  const t = 'forward';
  const part = (v: string, kind: string): SpecReleasePart =>
    (specReleaseOfPrm(_model, _prm(v, kind, 'released', '1.0.0')) as NonNullable<ReturnType<typeof specReleaseOfPrm>>)
      .release;
  const cases: Array<[string, string, string, string, boolean]> = [
    ['1.0.2', 'patch', '1.1.0', 'minor', true],
    ['1.0.3', 'emergency', '1.1.0', 'minor', true],
    ['1.4.0', 'minor', '2.0.0', 'major', true],
    ['1.1.1', 'emergency', '1.1.2', 'patch', true],
    ['1.0.2', 'minor', '1.1.0', 'minor', false],
    ['2.0.1', 'patch', '1.1.0', 'minor', false],
    ['2.1.0', 'minor', '2.0.0', 'major', false],
    ['1.0.1', 'patch', '1.0.2', 'emergency', false],
    ['1.0.1', 'patch', '1.0.2', 'patch', false],
    ['1.2.1', 'emergency', '1.1.2', 'patch', false],
  ];
  for (const [fv, fk, iv, ik, want] of cases) {
    _eq(`${t}.${fk} ${fv} -> ${ik} ${iv}`, takeInFlowsForward(part(fv, fk), part(iv, ik)), want);
  }
});

if (_failed.length > 0) {
  process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
  for (const f of _failed) process.stdout.write(`  - ${f}\n`);
  process.exit(1);
}
process.stdout.write(`OK: ${_passed} take-in checks passed\n`);
