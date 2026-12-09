#!/usr/bin/env node
/**
 * A release folder created from its base (`tom_specs_release_cycles.md`
 * §RCY-FLD-CRE): `createReleaseFolder` over the release fixtures in
 * `tests/fixtures/release/` (copies of the conformance corpus's). A port of
 * `tom_som_dart_runtime/test/spec_release_folder_test.dart`; the conformance
 * tier `release_folder_cases.json` replays the same function case by case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_release_folder_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  SpecReleaseFolder,
  SpecReleaseFolderBase,
  SpecReleaseFolderRefusal,
  SpecReleaseFolderRefusalCode,
  buildSomMetaTree,
  compareReleaseVersions,
  createReleaseFolder,
  releaseVersionBump,
  setEmbedded,
} from '../src/index';
import type { SpecReleaseFolderRefusalCodeValue } from '../src/index';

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

const _DIR = path.normalize(path.join(__dirname, '..', '..', 'tests', 'fixtures', 'release'));
const _SBP = 'release.sbp.tomspecs.yaml';
const _PRM = 'release.prm.tomspecs.yaml';
const _REL = 'PRM/release/content';

const _model = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_DIR, 'release.meta.json'), 'utf8')),
);

function _load(name: string, rootType: string): SpecDocument {
  return SpecDocument.fromYaml(
    fs.readFileSync(path.join(_DIR, name), 'utf8'),
    buildSomMetaTree(_model, rootType),
  );
}

const _sbp = (): SpecDocument => _load(_SBP, 'D00SolutionBlueprint');

/** The fixture's PRM (the minor 1.1.0), released, then `edit`ed. */
function _prm(edit: ((d: SpecDocument) => void) | null = null): SpecDocument {
  const d = _load(_PRM, 'D14ProductReleaseManagement');
  d.setFormField(_REL, 'status', 'released');
  if (edit !== null) edit(d);
  return d;
}

function _base(
  p: { prm?: SpecDocument; documents?: Map<string, SpecDocument> } = {},
): SpecReleaseFolderBase {
  return new SpecReleaseFolderBase({
    documents: p.documents ?? new Map([[_SBP, _sbp()]]),
    prmName: _PRM,
    prm: p.prm ?? _prm(),
  });
}

function _create(
  version: string,
  kind: string,
  o: { base?: SpecReleaseFolderBase; releases?: SpecRelease[]; line?: string } = {},
): SpecReleaseFolder {
  return createReleaseFolder(_model, {
    product: 'tom_uam',
    version,
    kind,
    line: o.line ?? null,
    base: o.base ?? null,
    releases: o.releases ?? [],
  });
}

function _refusal(f: () => unknown): SpecReleaseFolderRefusalCodeValue | string {
  try {
    f();
  } catch (e) {
    if (e instanceof SpecReleaseFolderRefusal) return e.code;
    return `threw ${String(e)}`;
  }
  return 'not refused';
}

function _release(version: string, fields: Record<string, string>): SpecRelease {
  const d = _prm((d) => {
    d.setFormField(_REL, 'version', version);
    for (const [k, v] of Object.entries(fields)) d.setFormField(_REL, k, v);
  });
  return SpecRelease.read(
    new SpecDocumentSet(_model, [[`${version}/${_PRM}`, d]]),
  ) as SpecRelease;
}

function testStripped(): void {
  const base = _base();
  const sbp = base.documents.get(_SBP) as SpecDocument;
  const before = JSON.stringify(sbp.toJson());
  const prmBefore = JSON.stringify(base.prm.toJson());
  const folder = _create('1.2.0', 'minor', { base });
  const copy = folder.documents.get(_SBP) as SpecDocument;
  _eq('stripped: the copy holds no change ids', Array.from(copy.changesPaths), []);
  _eq('stripped: the paths', folder.stripped.get(_SBP), [
    'SBP/requirements/FRE-REQU-LST-1',
    'SBP/requirements/FRE-REQU-LST-2/FACRIT-CRIT-LST-1',
    'SBP/requirements/TERQ-REQU-LST-1',
  ]);
  // Everything but the heading change ids is the base's.
  const stripped = sbp.toJson();
  delete stripped.changes;
  _eq('stripped: the rest is the base', copy.toJson(), stripped);
  _eq('stripped: the base document unchanged', JSON.stringify(sbp.toJson()), before);
  _eq('stripped: the base PRM unchanged', JSON.stringify(base.prm.toJson()), prmBefore);
}

function testNewPrm(): void {
  const folder = _create('1.2.0', 'minor', { base: _base() });
  _eq('prm: name', folder.prmName, 'tom_uam.prm.tomspecs.yaml');
  const release = SpecRelease.read(
    new SpecDocumentSet(_model, [[folder.prmName, folder.prm]]),
  ) as SpecRelease;
  _eq('prm: product', release.release.product, 'tom_uam');
  _eq('prm: version', release.release.version, '1.2.0');
  _eq('prm: kind', release.release.kind, 'minor');
  _eq('prm: line', release.release.line, '1.x');
  _eq('prm: status', release.release.status, 'planned');
  _eq('prm: base', release.release.base, '1.1.0');
  _eq('prm: tag', release.release.tag, null);
  _eq('prm: no change items', release.changeItems.length, 0);
  _eq('prm: no delivery record', release.deliveryRecord.present, false);
  _eq('prm: providers', release.providers.map((p) => p.id), ['PRV-PROV-1']);
  _eq('prm: sync points', release.syncPoints.map((s) => s.id), ['SYNPOI-SYNC-1']);
  _eq('prm: shared sections', release.syncPoints[0]?.sharedSections, ['SHSEC-SHAR-1']);
  _eq('prm: dependency changes', release.dependencyChanges.map((d) => d.id), ['DEP-1']);
  _eq('prm: no change ids', Array.from(folder.prm.changesPaths), []);
}

function testLeftBehind(): void {
  const prm = _prm((d) => {
    d.setFormField('PRM/SYNPOI-SYNC-LST-1/content', 'state', 'decided');
    const deps = d.embedded('PRM/dependencyChanges/content') as Map<string, unknown>[];
    _eq('left: one dependency change in the fixture', deps.length, 1);
    const dep = new Map(deps[0]);
    dep.set('status', 'completed');
    setEmbedded(d, 'PRM/dependencyChanges/content', [dep], { model: _model });
  });
  const folder = _create('1.1.1', 'patch', { base: _base({ prm }) });
  _eq('left: carried dependency changes', folder.carriedDependencyChanges, []);
  _eq('left: left dependency changes', folder.leftDependencyChanges, ['DEP-1']);
  _eq('left: carried sync points', folder.carriedSyncPoints, []);
  _eq('left: left sync points', folder.leftSyncPoints, ['SYNPOI-SYNC-1']);
  const content = folder.prm.content('PRM/dependencyChanges/content');
  _check('left: no dependency changes written', content === null || content === '', String(content));
}

function testInitial(): void {
  const folder = _create('1.0.0', 'initial');
  _eq('initial: no documents', folder.documents.size, 0);
  _eq('initial: no base', folder.release.base, null);
  _eq('initial: no base field', folder.prm.formField(_REL, 'base'), null);
  _eq('initial: planned', folder.prm.formField(_REL, 'status'), 'planned');
}

function testFragments(): void {
  const registers = _sbp();
  registers.removeValuesUnder('SBP/requirements');
  const requirements = _sbp();
  for (const p of [
    'SBP/content',
    'SBP/FPE-ITEM-LST',
    'SBP/STAGE-STAG-LST',
    'SBP/SHSEC-SHAR-LST',
    'SBP/EXTINT-ITEM-LST',
  ]) {
    requirements.removeValuesUnder(p);
  }
  const folder = _create('1.2.0', 'minor', {
    base: _base({
      documents: new Map([
        ['a.sbp.tomspecs.yaml', registers],
        ['b.sbp.tomspecs.yaml', requirements],
      ]),
    }),
  });
  _eq('fragments: the names in order', Array.from(folder.documents.keys()), [
    'a.sbp.tomspecs.yaml',
    'b.sbp.tomspecs.yaml',
  ]);
  _eq('fragments: stripped', Array.from(folder.stripped.keys()), ['b.sbp.tomspecs.yaml']);
  for (const [n, d] of folder.documents) {
    _eq(`fragments: ${n} holds no change ids`, Array.from(d.changesPaths), []);
  }
}

function testLine(): void {
  const releases = [
    _release('1.0.0', { status: 'released', kind: 'initial', base: '' }),
    _release('1.1.0', { status: 'inWork' }),
  ];
  const base = _base({
    prm: _prm((d) => {
      d.setFormField(_REL, 'version', '1.0.0');
      d.setFormField(_REL, 'kind', 'initial');
      d.setFormField(_REL, 'base', '');
    }),
  });
  _eq(
    'line: an emergency beside a minor in work',
    _create('1.0.1', 'emergency', { base, releases }).release.kind,
    'emergency',
  );
  _eq(
    'line: a second minor refused',
    _refusal(() => _create('1.2.0', 'minor', { base, releases })),
    SpecReleaseFolderRefusalCode.LINE_IN_WORK,
  );
  _eq(
    'line: a used version refused',
    _refusal(() => _create('1.1.0', 'minor', { base, releases })),
    SpecReleaseFolderRefusalCode.VERSION_USED,
  );
}

function testRefusals(): void {
  const C = SpecReleaseFolderRefusalCode;
  _eq('refused: kind', _refusal(() => _create('1.2.0', 'hotfix', { base: _base() })), C.KIND_INVALID);
  _eq(
    'refused: version',
    _refusal(() => _create('v1.2.0', 'minor', { base: _base() })),
    C.VERSION_INVALID,
  );
  _eq(
    'refused: initial with base',
    _refusal(() => _create('1.0.0', 'initial', { base: _base() })),
    C.INITIAL_WITH_BASE,
  );
  _eq('refused: no base', _refusal(() => _create('1.2.0', 'minor')), C.BASE_MISSING);
  _eq(
    'refused: withdrawn base',
    _refusal(() =>
      _create('1.2.0', 'minor', {
        base: _base({ prm: _prm((d) => d.setFormField(_REL, 'status', 'withdrawn')) }),
      }),
    ),
    C.BASE_NOT_RELEASED,
  );
  _eq(
    'refused: not above',
    _refusal(() => _create('1.1.0', 'patch', { base: _base() })),
    C.VERSION_NOT_ABOVE,
  );
  _eq(
    'refused: bump',
    _refusal(() => _create('1.2.0', 'emergency', { base: _base() })),
    C.VERSION_BUMP,
  );
}

function testVersions(): void {
  _check('compare: 1.0.10 > 1.0.9', compareReleaseVersions('1.0.10', '1.0.9') > 0);
  _check('compare: 1.2.0-rc.1 < 1.2.0', compareReleaseVersions('1.2.0-rc.1', '1.2.0') < 0);
  _check(
    'compare: 1.2.0-rc.10 > 1.2.0-rc.2',
    compareReleaseVersions('1.2.0-rc.10', '1.2.0-rc.2') > 0,
  );
  _eq('compare: the build part is ignored', compareReleaseVersions('1.2.0+a', '1.2.0+b'), 0);
  _eq('bump: major', releaseVersionBump('1.4.2', '2.0.0'), 'major');
  _eq('bump: minor', releaseVersionBump('1.4.2', '1.5.0'), 'minor');
  _eq('bump: patch', releaseVersionBump('1.4.2', '1.4.7'), 'patch');
  _eq('bump: none', releaseVersionBump('1.4.2', '1.5.1'), null);
  _eq('bump: equal', releaseVersionBump('1.4.2', '1.4.2'), null);
}

function main(): number {
  testStripped();
  testNewPrm();
  testLeftBehind();
  testInitial();
  testFragments();
  testLine();
  testRefusals();
  testVersions();
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
