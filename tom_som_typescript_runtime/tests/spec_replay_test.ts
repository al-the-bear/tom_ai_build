#!/usr/bin/env node
/**
 * A replay (`replay`, `oweReplay`, `owedReplayStates`;
 * `tom_specs_release_cycles.md` §RCY-PAR-REP) over the release fixtures in
 * `tests/fixtures/release/` (copies of the conformance corpus's): the minor
 * 1.1.0 of tom_uam, released, receives the emergency 1.0.3 as the patch
 * 1.1.1. A port of `tom_som_dart_runtime/test/spec_replay_test.dart`; the
 * conformance tier `replay_cases.json` replays the same functions case by
 * case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_replay_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  SpecReleaseFolderBase,
  SpecReleaseFolderRefusal,
  SpecReleaseFolderRefusalCode,
  SpecReplayRefusal,
  SpecReplayRefusalCode,
  SpecReplayResult,
  buildSomMetaTree,
  oweReplay,
  owedReplayStates,
  replay,
} from '../src/index';
import type { SpecReleaseFolderRefusalCodeValue, SpecReplayRefusalCodeValue } from '../src/index';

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
const _SBP = 'release.sbp.tomspecs.yaml';
const _PRM = 'release.prm.tomspecs.yaml';
const _REL = 'PRM/release/content';
const _ITEMS = 'PRM/CHI-ITEM-LST';

const _model = SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_DIR, 'release.meta.json'), 'utf8')));

function _load(name: string, rootType: string): SpecDocument {
  return SpecDocument.fromYaml(fs.readFileSync(path.join(_DIR, name), 'utf8'), buildSomMetaTree(_model, rootType));
}

type Edit = ((d: SpecDocument) => void) | null;

/** The fixture's PRM (the minor 1.1.0, in work), then `edit`ed. */
function _prm(edit: Edit = null): SpecDocument {
  const d = _load(_PRM, 'D14ProductReleaseManagement');
  if (edit !== null) edit(d);
  return d;
}

/**
 * The emergency 1.0.3, released: the fixture's items, the feature and the
 * internal item turned into a fix and a request (a patch takes neither).
 */
function _emergency(edit: Edit = null): SpecDocument {
  return _prm((d) => {
    d.setFormField(_REL, 'version', '1.0.3');
    d.setFormField(_REL, 'kind', 'emergency');
    d.setFormField(_REL, 'status', 'released');
    d.setFormField(`${_ITEMS}-1/content`, 'category', 'dFix');
    d.setFormField(`${_ITEMS}-5/content`, 'category', 'aRequest');
    if (edit !== null) edit(d);
  });
}

/** The minor 1.1.0, released, with its Blueprint. */
function _onto(edit: Edit = null): SpecReleaseFolderBase {
  return new SpecReleaseFolderBase({
    documents: new Map([[_SBP, _load(_SBP, 'D00SolutionBlueprint')]]),
    prmName: _PRM,
    prm: _prm((d) => {
      d.setFormField(_REL, 'status', 'released');
      if (edit !== null) edit(d);
    }),
  });
}

function _replay(
  o: {
    items?: SpecDocument;
    onto?: SpecReleaseFolderBase;
    version?: string;
    select?: string[] | null;
    releases?: SpecRelease[];
  } = {},
): SpecReplayResult {
  return replay(_model, {
    items: o.items ?? _emergency(),
    onto: o.onto ?? _onto(),
    version: o.version ?? '1.1.1',
    select: o.select ?? null,
    releases: o.releases ?? [],
  });
}

function _read(prm: SpecDocument, name: string = _PRM): SpecRelease {
  const r = SpecRelease.read(new SpecDocumentSet(_model, [[name, prm]]));
  if (r === null) throw new Error('a release without a PRM');
  return r;
}

function _code(f: () => unknown): SpecReplayRefusalCodeValue | null {
  try {
    f();
  } catch (e) {
    if (e instanceof SpecReplayRefusal) return e.code;
    throw e;
  }
  return null;
}

function testReplay(): void {
  const t = 'replay onto a released minor';
  _test(t, () => {
    const r = _replay();
    const release = _read(r.folder.prm);
    _eq(`${t}: kind`, release.release.kind, 'patch');
    _eq(`${t}: version`, release.release.version, '1.1.1');
    _eq(`${t}: base`, release.release.base, '1.1.0');
    _eq(`${t}: line`, release.release.line, '1.x');
    _eq(
      `${t}: replays`,
      release.release.replays.map((p) => p.version),
      ['1.0.3'],
    );
    // CHI-ITEM-4 is moved: not replayed.
    _eq(
      `${t}: replaces`,
      release.changeItems.map((i) => i.replaces),
      ['1.0.3:CHI-ITEM-1', '1.0.3:CHI-ITEM-2', '1.0.3:CHI-ITEM-3', '1.0.3:CHI-ITEM-5', '1.0.3:CHI-ITEM-6'],
    );
    const first = release.changeItems[0];
    _eq(`${t}: first id`, first.id, 'CHI-ITEM-1');
    _eq(`${t}: first title`, first.title, 'Tenant export');
    _eq(`${t}: first category`, first.category, 'dFix');
    _eq(`${t}: first features`, first.features, ['FPE-ITEM-1']);
    _eq(`${t}: first requirements`, first.requirements, ['FRE-REQU-1', 'SECRQ-REQU-1']);
    _eq(`${t}: first stages`, first.stages, ['STAGE-STAG-2']);
    _eq(`${t}: statuses`, Array.from(new Set(release.changeItems.map((i) => i.status))), ['proposed']);
    _eq(`${t}: todos`, Array.from(new Set(release.changeItems.map((i) => i.todo))), [null]);
    // The Blueprint is copied with its heading change ids stripped.
    _eq(`${t}: documents`, Array.from(r.folder.documents.keys()), [_SBP]);
    _eq(`${t}: no change ids`, Array.from((r.folder.documents.get(_SBP) as SpecDocument).changesPaths), []);
  });
}

function testSelect(): void {
  const t = 'select: only the items named, once each, in the order named';
  _test(t, () => {
    const r = _replay({ select: ['CHI-ITEM-3', 'CHI-ITEM-2', 'CHI-ITEM-3'] });
    _eq(`${t}: replaces`, r.items.map((i) => i.replaces), ['1.0.3:CHI-ITEM-3', '1.0.3:CHI-ITEM-2']);
    _eq(`${t}: items`, r.items.map((i) => i.item), ['CHI-ITEM-1', 'CHI-ITEM-2']);
  });
}

function testOwed(): void {
  const t = 'owed in a release in work, settled by a release that replays it';
  _test(t, () => {
    const owed = oweReplay(_model, { release: _prm(), items: _emergency(), date: '2027-03-10' });
    _eq(`${t}: alreadyOwed`, owed.alreadyOwed, false);
    const debtor = _read(owed.prm);
    _eq(
      `${t}: owedReplays`,
      debtor.release.owedReplays.map((o) => `${o.version} ${o.date}`),
      ['1.0.3 2027-03-10'],
    );
    // Recording it again writes nothing new.
    const again = oweReplay(_model, { release: owed.prm, items: _emergency() });
    _eq(`${t}: again alreadyOwed`, again.alreadyOwed, true);
    _eq(`${t}: again entry`, again.entry, owed.entry);

    const open = owedReplayStates(debtor, [debtor]);
    _eq(`${t}: open`, open.map((s) => s.settled), [false]);
    // The replay at the release settles it.
    const patch = _replay().folder.prm;
    const settled = owedReplayStates(debtor, [debtor, _read(patch, `1.1.1/${_PRM}`)]);
    _eq(`${t}: settledBy`, settled.map((s) => s.settledBy), [[`1.1.1/${_PRM}`]]);
    // A release of another product does not settle it.
    const otherPrm = _replay().folder.prm;
    otherPrm.setFormField(_REL, 'product', 'tom_sqm');
    const states = owedReplayStates(debtor, [_read(otherPrm, 'other')]);
    _eq(`${t}: other product`, states.length === 1 && states[0].settled, false);
  });
}

function testRefusals(): void {
  const t = 'refusals: nothing is set up';
  _test(t, () => {
    _eq(
      `${t}: items in work`,
      _code(() => _replay({ items: _emergency((d) => d.setFormField(_REL, 'status', 'inWork')) })),
      SpecReplayRefusalCode.NOT_RELEASED,
    );
    _eq(
      `${t}: onto in work`,
      _code(() => _replay({ onto: _onto((d) => d.setFormField(_REL, 'status', 'inWork')) })),
      SpecReplayRefusalCode.NOT_RELEASED,
    );
    _eq(
      `${t}: other product`,
      _code(() => _replay({ items: _emergency((d) => d.setFormField(_REL, 'product', 'tom_sqm')) })),
      SpecReplayRefusalCode.PRODUCT_MISMATCH,
    );
    _eq(
      `${t}: taken in`,
      _code(() =>
        _replay({
          items: _emergency((d) => {
            d.setFormField(_REL, 'version', '1.0.1');
            d.setFormField(_REL, 'kind', 'patch');
          }),
        }),
      ),
      SpecReplayRefusalCode.ALREADY_TAKEN_IN,
    );
    _eq(
      `${t}: later`,
      _code(() => _replay({ items: _emergency((d) => d.setFormField(_REL, 'version', '1.1.4')) })),
      SpecReplayRefusalCode.WRONG_DIRECTION,
    );
    _eq(`${t}: no item`, _code(() => _replay({ select: ['CHI-ITEM-9'] })), SpecReplayRefusalCode.UNKNOWN_ITEM);
    _eq(`${t}: moved item`, _code(() => _replay({ select: ['CHI-ITEM-4'] })), SpecReplayRefusalCode.UNKNOWN_ITEM);
    _eq(`${t}: nothing`, _code(() => _replay({ select: [] })), SpecReplayRefusalCode.NOTHING_TO_REPLAY);
    _eq(
      `${t}: feature`,
      _code(() =>
        _replay({ items: _emergency((d) => d.setFormField(`${_ITEMS}-1/content`, 'category', 'cFeature')) }),
      ),
      SpecReplayRefusalCode.KIND_REFUSES_CATEGORY,
    );
    _eq(`${t}: no PRM`, _code(() => _replay({ items: new SpecDocument() })), SpecReplayRefusalCode.PRM_INVALID);
    _eq(
      `${t}: not in work`,
      _code(() =>
        oweReplay(_model, {
          release: _prm((d) => d.setFormField(_REL, 'status', 'released')),
          items: _emergency(),
        }),
      ),
      SpecReplayRefusalCode.NOT_IN_WORK,
    );
  });
}

function testFolderRefusals(): void {
  const t = "the release folder's refusals pass through";
  _test(t, () => {
    const folder = (f: () => unknown): SpecReleaseFolderRefusalCodeValue | null => {
      try {
        f();
      } catch (e) {
        if (e instanceof SpecReleaseFolderRefusal) return e.code;
        throw e;
      }
      return null;
    };
    const used = _read(
      _prm((d) => {
        d.setFormField(_REL, 'version', '1.1.1');
        d.setFormField(_REL, 'kind', 'patch');
      }),
      `1.1.1/${_PRM}`,
    );
    _eq(`${t}: used`, folder(() => _replay({ releases: [used] })), SpecReleaseFolderRefusalCode.VERSION_USED);
    _eq(`${t}: bump`, folder(() => _replay({ version: '1.2.0' })), SpecReleaseFolderRefusalCode.VERSION_BUMP);
  });
}

function main(): number {
  testReplay();
  testSelect();
  testOwed();
  testRefusals();
  testFolderRefusals();
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
