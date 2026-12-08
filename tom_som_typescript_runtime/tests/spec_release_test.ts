#!/usr/bin/env node
/**
 * The release document `PRM` read with its Blueprint and checked
 * (`tom_specs_model_rules.md` §2.7), and the heading change ids (SOM §11.2
 * `changes`, SOM §12.3 rule 6). A port of
 * `tom_som_dart_runtime/test/spec_release_test.dart` (the cases this runtime
 * has the surface for: it has no state capture, so the snapshot/restore step
 * of the store case is left out). The fixtures in `tests/fixtures/release/`
 * are copies of the conformance corpus's (`release.meta.json`,
 * `release/release.{sbp,prm}.tomspecs.yaml`); the conformance tier
 * `release_check_cases.json` replays the same checks case by case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_release_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  K_RELEASE_CATEGORY_TABLE,
  SpecChangeItemRef,
  SpecDocument,
  SpecDocumentMarkdown,
  SpecDocumentSet,
  SpecDocumentSetError,
  SpecDocumentSetRefusal,
  SpecModel,
  SpecRelease,
  SpecReleaseFindingCode,
  SpecValidationCode,
  SpecYamlFormatException,
  buildSomMetaTree,
  changesProblem,
  releaseCategoryCondition,
  releaseChecks,
  releaseLineFindings,
  releaseLineOf,
  setEmbedded,
  validateDocument,
  yamlEncode,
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

function _throws(name: string, fn: () => unknown, accept: (e: unknown) => boolean): void {
  try {
    fn();
    _check(name, false, 'did not throw');
  } catch (e) {
    _check(name, accept(e), String(e));
  }
}

const _DIR = path.normalize(path.join(__dirname, '..', '..', 'tests', 'fixtures', 'release'));
const _SBP = 'release.sbp.tomspecs.yaml';
const _PRM = 'release.prm.tomspecs.yaml';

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
const _prm = (): SpecDocument => _load(_PRM, 'D14ProductReleaseManagement');

/** The set of the fixtures, after `edit` changed them. */
function _set(
  edit: ((sbp: SpecDocument, prm: SpecDocument) => void) | null = null,
  blueprint = true,
): SpecDocumentSet {
  const sbp = _sbp();
  const prm = _prm();
  if (edit !== null) edit(sbp, prm);
  const docs: [string, SpecDocument][] = [];
  if (blueprint) docs.push([_SBP, sbp]);
  docs.push([_PRM, prm]);
  return SpecDocumentSet.fromFragments(_model, docs);
}

function _codes(set: SpecDocumentSet, atGate = false, infos = false): string[] {
  return releaseChecks(set, { atGate })
    .filter((f) => infos || !f.isInfo)
    .map((f) => f.code);
}

const _REL = 'PRM/release/content';
const _CHI = 'PRM/CHI-ITEM-LST';
const _DEFECT = `${_CHI}-2/defectDetail`;
const _CRIT = 'SBP/requirements/FRE-REQU-LST-2/FACRIT-CRIT-LST-1';
const _DELITE = 'PRM/deliveryRecord/DELITE-ITEM-LST-1/content';

// ---------------------------------------------------------------------------
// SpecRelease.read
// ---------------------------------------------------------------------------

function testRead(): void {
  const r = SpecRelease.read(_set()) as SpecRelease;
  _eq('read.prmName', r.prmName, _PRM);
  _eq('read.blueprintName', r.blueprintName, _SBP);
  _eq('read.product', r.release.product, 'tom_uam');
  _eq('read.version', r.release.version, '1.1.0');
  _eq('read.kind', r.release.kind, 'minor');
  _eq('read.status', r.release.status, 'inWork');
  _eq('read.base', r.release.base, '1.0.0');
  _eq('read.plannedRelease', r.release.plannedRelease, '2027-04-30');
  _eq('read.takenIn', r.release.takenIn.map((t) => t.version), ['1.0.1']);
  _eq('read.replays', r.release.replays.map((t) => t.version), ['1.0.2']);
  _eq('read.label', r.label, 'tom_uam@1.1.0');

  _eq(
    'read.changeItems',
    r.changeItems.map((i) => i.id),
    [1, 2, 3, 4, 5, 6].map((n) => `CHI-ITEM-${n}`),
  );
  const feature = r.item('CHI-ITEM-1');
  _eq('read.feature.title', feature?.title, 'Tenant export');
  _eq('read.feature.category', feature?.category, 'cFeature');
  _eq('read.feature.requirements', feature?.requirements, ['FRE-REQU-1', 'SECRQ-REQU-1']);
  _eq('read.feature.defect', feature?.defect, null);
  const defect = r.item('CHI-ITEM-2')?.defect;
  _eq('read.defect.rootCause', defect?.rootCause, 'f3SpecificationImplicit');
  _eq('read.defect.regressionTests', defect?.regressionTests, ['UAM-412-1', 'UAM-412-2']);
  _eq(
    'read.defect.evidence',
    defect?.evidence.map((e) => `${e.side}:${e.result}`),
    ['base:fail', 'release:pass'],
  );
  _eq('read.defect.closedBy', defect?.sameGapElsewhere.map((g) => g.closedBy), ['CHI-ITEM-3']);
  _eq('read.replaces', r.item('CHI-ITEM-6')?.replaces, '1.0.2:CHI-ITEM-1');

  _eq('read.providers', r.providers.map((p) => [p.id, p.name]), [['PRV-PROV-1', 'Tom Core']]);
  _eq('read.sync.count', r.syncPoints.length, 1);
  _eq('read.sync.partnerProduct', r.syncPoints[0].partnerProduct, 'PRV-PROV-1');
  _eq('read.sync.sharedSections', r.syncPoints[0].sharedSections, ['SHSEC-SHAR-1']);

  _eq('read.deps.count', r.dependencyChanges.length, 1);
  const dep = r.dependencyChanges[0];
  _eq('read.dep.id', dep.id, 'DEP-1');
  _eq('read.dep.address', dep.address, 'PRM/dependencyChanges/content#DEP-1');
  _eq('read.dep.provider', dep.provider, 'PRV-PROV-1');
  _eq('read.dep.neededByFeatures', dep.neededByFeatures, ['FPE-ITEM-1']);
  _eq('read.dep.due', dep.due, '2027-03-15');
  _eq('read.dep.generated', dep.generated.map((g) => g.status), ['completed']);
  _eq('read.dep.error', r.dependencyChangesError, null);

  _eq('read.impactSet', r.impactSet, 'impact/impact_set.yaml');
  const dlr = r.deliveryRecord;
  _eq('read.dlr.present', dlr.present, true);
  _eq('read.dlr.items', dlr.items.map((i) => i.changeItem), ['CHI-ITEM-5']);
  _eq(
    'read.dlr.conditions',
    Array.from(dlr.items[0].conditions.values()).every((v) => v === true),
    true,
  );
  _eq('read.dlr.switchedOff', dlr.switchedOff.map((s) => s.feature), ['FPE-ITEM-2']);
  _eq('read.dlr.featureStatus', dlr.featureStatus.map((s) => s.status), ['InDevelopment']);
}

function testNoPrm(): void {
  const set = SpecDocumentSet.fromFragments(_model, [[_SBP, _sbp()]]);
  _eq('noPrm.read', SpecRelease.read(set), null);
  _eq('noPrm.checks', releaseChecks(set).length, 0);
}

function testTwoPrm(): void {
  _throws(
    'twoPrm.sameRoot',
    () =>
      new SpecDocumentSet(_model, [
        ['a.prm', _prm()],
        ['b.prm', _prm()],
      ]),
    (e) => e instanceof SpecDocumentSetError && e.refusal === SpecDocumentSetRefusal.SAME_ROOT,
  );
  _throws(
    'twoPrm.overlap',
    () =>
      SpecDocumentSet.fromFragments(_model, [
        ['a.prm', _prm()],
        ['b.prm', _prm()],
      ]),
    (e) => e instanceof SpecDocumentSetError && e.refusal === SpecDocumentSetRefusal.OVERLAP,
  );
}

// ---------------------------------------------------------------------------
// releaseChecks
// ---------------------------------------------------------------------------

function testPass(): void {
  _eq('pass.before', releaseChecks(_set()).length, 0);
  _eq('pass.atGate', releaseChecks(_set(), { atGate: true }).length, 0);
}

function testReferences(): void {
  _eq(
    'ref.unresolved',
    _codes(
      _set((_, p) => {
        p.setFormField(`${_CHI}-1/content`, 'features', 'FPE-ITEM-9');
        p.setFormField(_REL, 'base', '1.0');
      }),
    ),
    ['prmReference', 'prmReference'],
  );
  _eq('ref.noBase', _codes(_set((_, p) => p.setFormField(_REL, 'base', ''))), ['prmReference']);
  const noBlueprint = releaseChecks(_set(null, false));
  _eq(
    'ref.noBlueprint.info',
    noBlueprint
      .filter((f) => f.code === SpecReleaseFindingCode.PRM_REFERENCE)
      .every((f) => f.isInfo),
    true,
  );
}

function testCategories(): void {
  _eq('category.patch', _codes(_set((_, p) => p.setFormField(_REL, 'kind', 'patch'))), [
    'prmCategory',
    'prmCategory',
  ]);
  // An emergency takes D and F only when urgent: info, for a person.
  const emergency = releaseChecks(_set((_, p) => p.setFormField(_REL, 'kind', 'emergency')));
  _eq(
    'category.emergency',
    emergency.filter((f) => f.isInfo).map((f) => f.concerns),
    ['fDefect', 'dFix', 'dFix'],
  );
  _eq('category.major', _codes(_set((_, p) => p.setFormField(_REL, 'kind', 'major'))), []);
  _eq('category.condition.minor', releaseCategoryCondition('minor', 'cFeature'), 'notBlocked');
  _eq('category.condition.patch', releaseCategoryCondition('patch', 'bInternal'), null);
  _eq('category.condition.prototype', releaseCategoryCondition('constructor', 'aRequest'), null);
  _eq('category.table.initial', K_RELEASE_CATEGORY_TABLE.get('initial')?.size, 0);
}

function testBlockedFeatures(): void {
  const deps = (due: string, status: string): unknown => [
    new Map<string, unknown>([
      ['id', 'DEP-1'],
      ['title', 'Tenant export API'],
      ['description', 'The export endpoint.'],
      ['status', 'in-progress'],
      ['due', due],
      ['item_types', ['dependency-change']],
      [
        'spec',
        new Map<string, unknown>([
          ['provider', 'PRV-PROV-1'],
          ['form', 'candidate'],
          ['interface', 'SBP/EXTINT-ITEM-LST-1'],
          ['neededBy', new Map<string, unknown>([['features', ['FPE-ITEM-1']]])],
          [
            'generated',
            [
              new Map<string, unknown>([
                ['todo', 'tom_core/cand_x'],
                ['status', status],
              ]),
            ],
          ],
        ]),
      ],
    ]),
  ];
  const dep = (p: SpecDocument, due: string, status: string): void =>
    setEmbedded(p, 'PRM/dependencyChanges/content', deps(due, status), { model: _model });
  _eq('blocked.late', _codes(_set((_, p) => dep(p, '2027-06-01', 'in-progress'))), [
    'prmBlockedFeature',
  ]);
  _eq('blocked.inTime', _codes(_set((_, p) => dep(p, '2027-04-30', 'in-progress'))), []);
  _eq('blocked.completed', _codes(_set((_, p) => dep(p, '2027-06-01', 'completed'))), []);
}

function testChangeIds(): void {
  _eq(
    'changeIds.unnamed',
    _codes(
      _set((s) => {
        s.setChanges('SBP/FPE-ITEM-LST-1', ['CHI-ITEM-9']);
        s.setChanges('SBP/STAGE-STAG-LST-1', ['1.0.5:CHI-ITEM-1']);
      }),
    ),
    ['prmUnnamedChange', 'prmUnnamedChange'],
  );
  _eq(
    'changeIds.unchanged',
    _codes(_set((s) => s.setChanges('SBP/requirements/FRE-REQU-LST-1', []))),
    ['prmUnchangedItem'],
  );
  // A defect of root cause F1 or F2 may change only code.
  _eq(
    'changeIds.codeOnly',
    _codes(
      _set((s, p) => {
        s.setChanges(_CRIT, []);
        p.setFormField(`${_DEFECT}/content`, 'rootCause', 'f2TestWrong');
      }),
    ),
    [],
  );
}

function testDefects(): void {
  const strip = (_: SpecDocument, p: SpecDocument): void =>
    p.setFormField(`${_DEFECT}/content`, 'escapeNote', '');
  const before = releaseChecks(_set(strip));
  _eq('defect.before.count', before.length, 1);
  _eq('defect.before.code', before[0]?.code, SpecReleaseFindingCode.PRM_DEFECT_DETAIL);
  _eq('defect.before.info', before[0]?.isInfo, true);
  _eq('defect.before.field', before[0]?.field, 'escapeNote');
  const at = releaseChecks(_set(strip), { atGate: true });
  _eq('defect.atGate.count', at.length, 1);
  _eq('defect.atGate.info', at[0]?.isInfo, false);

  _eq(
    'origin.notADefect',
    _codes(_set((s) => s.setFormField(`${_CRIT}/content`, 'origin', '1.1.0:CHI-ITEM-3'))),
    ['prmClarificationOrigin'],
  );
  _eq(
    'origin.anotherRelease',
    _codes(_set((s) => s.setFormField(`${_CRIT}/content`, 'origin', '1.0.9:CHI-ITEM-3'))),
    [],
  );
}

function testDelivery(): void {
  _eq(
    'delivery.condition',
    _codes(_set((_, p) => p.setFormField(_DELITE, 'documentationUpdated', 'false'))),
    ['prmDelivery'],
  );
  _eq('delivery.released', _codes(_set((_, p) => p.setFormField(_REL, 'status', 'released'))), [
    'prmDelivery',
  ]);
  _eq(
    'delivery.releasedWithReport',
    _codes(
      _set((_, p) => {
        p.setFormField(_REL, 'status', 'released');
        p.setFormField('PRM/deliveryRecord/content', 'changeReport', 'change_report/r.md');
      }),
    ),
    [],
  );
}

function testSorted(): void {
  const findings = releaseChecks(
    _set((_, p) => {
      p.setFormField(_DELITE, 'released', 'false');
      p.setFormField(_REL, 'kind', 'patch');
      p.setFormField(`${_CHI}-3/content`, 'features', 'FPE-ITEM-9');
    }),
  );
  _eq(
    'sorted',
    findings.map((f) => f.code),
    ['prmReference', 'prmCategory', 'prmCategory', 'prmDelivery'],
  );
}

// ---------------------------------------------------------------------------
// releaseLineFindings (check 6)
// ---------------------------------------------------------------------------

function testLine(): void {
  const release = (
    name: string,
    version: string,
    o: { status?: string; kind?: string; base?: string } = {},
  ): SpecRelease => {
    const p = _prm();
    p.setFormField(_REL, 'version', version);
    p.setFormField(_REL, 'status', o.status ?? 'inWork');
    p.setFormField(_REL, 'kind', o.kind ?? 'minor');
    p.setFormField(_REL, 'base', o.base ?? '1.0.0');
    return SpecRelease.read(SpecDocumentSet.fromFragments(_model, [[name, p]])) as SpecRelease;
  };
  const initial = release('a', '1.0.0', { status: 'released', kind: 'initial', base: '' });
  _eq(
    'line.pass',
    releaseLineFindings([
      initial,
      release('b', '1.1.0'),
      release('c', '1.0.1', { kind: 'emergency' }),
    ]).length,
    0,
  );
  const findings = releaseLineFindings([
    initial,
    release('b', '1.1.0'),
    release('c', '1.1.0', { status: 'planned' }),
    release('d', '1.2.0', { base: '1.1.0' }),
    release('e', '1.0.2', { kind: 'emergency', base: '1.0.9' }),
  ]);
  _eq(
    'line.findings',
    findings.map((f) => `${f.document} ${f.code}`),
    ['c prmVersion', 'd prmBase', 'd prmLineInWork', 'e prmBase'],
  );
  _eq('line.lineOf', releaseLineOf(initial.release), '1.x');
}

// ---------------------------------------------------------------------------
// Heading change ids (SOM §11.2, SOM §12.3 rule 6)
// ---------------------------------------------------------------------------

function testStore(): void {
  const d = new SpecDocument();
  d.setChanges('A/b', ['CHI-ITEM-3', '1.4.1:CHI-ITEM-2']);
  _eq('store.read', d.changes('A/b'), ['CHI-ITEM-3', '1.4.1:CHI-ITEM-2']);
  _eq('store.absent', d.changes('A/c'), null);
  _eq('store.hasValuesUnder', d.hasValuesUnder('A'), true);
  const json = d.toJson();
  _eq('store.toJson', json.changes, { 'A/b': ['CHI-ITEM-3', '1.4.1:CHI-ITEM-2'] });
  const copy = new SpecDocument();
  copy.loadJson(JSON.parse(JSON.stringify(json)));
  _eq('store.loadJson', copy.changes('A/b'), ['CHI-ITEM-3', '1.4.1:CHI-ITEM-2']);
  // A Markdown parse stages the comma-joined text; loadJson reads it too.
  const staged = new SpecDocument();
  staged.loadJson({ changes: { 'A/b': 'CHI-ITEM-1,CHI-ITEM-2' } });
  _eq('store.loadJson.text', staged.changes('A/b'), ['CHI-ITEM-1', 'CHI-ITEM-2']);
  d.setChanges('A/b', []);
  _eq('store.cleared', d.changes('A/b'), null);
  _eq('store.isEmpty', d.isEmpty, true);
  d.setChanges('A/b', ['CHI-ITEM-1']);
  d.removeValuesUnder('A');
  _eq('store.purged', Array.from(d.changesPaths), []);
}

function testMoveAndAssembly(): void {
  const d = new SpecDocument();
  const a = d.addListItem('SBP/FPE-ITEM-LST');
  d.addListItem('SBP/FPE-ITEM-LST');
  d.setFormField(`${a}/content`, 'name', 'x');
  d.setChanges(a, ['CHI-ITEM-1']);
  d.moveListItem(_model, a, 1);
  _eq('move.moved', d.changes('SBP/FPE-ITEM-LST-2'), ['CHI-ITEM-1']);
  _eq('move.left', d.changes('SBP/FPE-ITEM-LST-1'), null);

  const one = new SpecDocument();
  one.setContent('SBP/content', 'x');
  one.setChanges('SBP', ['CHI-ITEM-1']);
  const two = new SpecDocument();
  two.setContent('SBP/SCOPE', 'y');
  two.setChanges('SBP/SCOPE', ['CHI-ITEM-2']);
  const assembled = SpecDocument.assemble([
    ['one', one],
    ['two', two],
  ]);
  _eq('assembly.ok', assembled.ok, true);
  _eq('assembly.SBP', assembled.document?.changes('SBP'), ['CHI-ITEM-1']);
  _eq('assembly.SCOPE', assembled.document?.changes('SBP/SCOPE'), ['CHI-ITEM-2']);
  const clash = new SpecDocument();
  clash.setChanges('SBP', ['CHI-ITEM-3']);
  const overlap = SpecDocument.assemble([
    ['one', one],
    ['clash', clash],
  ]);
  _eq('assembly.overlap', overlap.overlaps.map((o) => [o.store, o.path]), [['changes', 'SBP']]);
}

function testRoundTrip(): void {
  const tree = buildSomMetaTree(_model, 'D00SolutionBlueprint');
  const d = _sbp();
  d.setChanges('SBP', ['CHI-ITEM-1']);
  d.setContent('SBP/SCOPE', 'Scope.');
  d.setChanges('SBP/SCOPE', ['CHI-ITEM-2', '1.0.1:CHI-ITEM-4']);
  d.setChanges('SBP/requirements/FRE-REQU-LST', ['CHI-ITEM-1']);
  const yaml = yamlEncode(d, tree);
  _check('yaml.root', yaml.includes('    changes:\n      - CHI-ITEM-1\n'), yaml);
  _check(
    'yaml.scalarWithMeta',
    yaml.includes(
      '    SCOPE scopeNote:\n' +
        '      changes:\n' +
        '        - CHI-ITEM-2\n' +
        '        - 1.0.1:CHI-ITEM-4\n' +
        '      content: |2-\n',
    ),
    yaml,
  );
  const md = d.toMarkdown(_model, 'D00SolutionBlueprint');
  _check('md.root', md.includes('# <!--[SBP] changes="CHI-ITEM-1"-->'), md);
  _check('md.item', md.includes('<!--[FRE-REQU-1] changes="CHI-ITEM-1"-->'), md);
  const back = SpecDocument.fromMarkdown(md, _model);
  _eq('md.rejections', back.result.rejections.length, 0);
  _eq('md.back', back.document.changes('SBP/SCOPE'), ['CHI-ITEM-2', '1.0.1:CHI-ITEM-4']);
  _eq('md.again', yamlEncode(back.document, tree) === yaml, true);
  const decoded = SpecDocument.fromYaml(yaml, tree);
  _eq('yaml.decoded', JSON.stringify(decoded.toJson()), JSON.stringify(d.toJson()));
}

function testMarkdownKey(): void {
  _eq(
    'changesOf.double',
    SpecDocumentMarkdown.changesOf(' codeSpec="A" units="server" changes="CHI-ITEM-3,CHI-ITEM-7"'),
    'CHI-ITEM-3,CHI-ITEM-7',
  );
  _eq('changesOf.single', SpecDocumentMarkdown.changesOf(" changes='CHI-ITEM-1'"), 'CHI-ITEM-1');
  _eq('changesOf.bare', SpecDocumentMarkdown.changesOf(' changes=CHI-ITEM-2'), 'CHI-ITEM-2');
  _eq('changesOf.inCodeSpec', SpecDocumentMarkdown.changesOf(' codeSpec="changes=x"'), '');
}

function testYamlScalar(): void {
  const tree = buildSomMetaTree(_model, 'D00SolutionBlueprint');
  const d = SpecDocument.fromYaml(
    'version: 2\n' +
      'document:\n' +
      '  SBP D00SolutionBlueprint:\n' +
      '    changes: CHI-ITEM-1,CHI-ITEM-2\n' +
      '    content: x\n',
    tree,
  );
  _eq('yaml.scalar', d.changes('SBP'), ['CHI-ITEM-1', 'CHI-ITEM-2']);
  // A mapping does not read. (This runtime's codec reader takes the flow
  // spelling `{a: b}` as plain text, as it does for `units`, which the
  // validator then reports as `changesMalformed`; Dart refuses it here.)
  _throws(
    'yaml.mapping',
    () =>
      SpecDocument.fromYaml(
        'version: 2\n' +
          'document:\n' +
          '  SBP D00SolutionBlueprint:\n' +
          '    changes:\n' +
          '      a: b\n',
        tree,
      ),
    (e) => e instanceof SpecYamlFormatException,
  );
  const flow = SpecDocument.fromYaml(
    'version: 2\n' + 'document:\n' + '  SBP D00SolutionBlueprint:\n' + '    changes: {a: b}\n',
    tree,
  );
  _eq(
    'yaml.flowMapping.malformed',
    validateDocument(_model, flow)
      .filter((e) => e.code === SpecValidationCode.CHANGES_MALFORMED)
      .map((e) => e.path),
    ['SBP'],
  );
}

function testCollisionGuard(): void {
  const model = SpecModel.fromJson({
    metaSchemaVersion: 1,
    modelVersion: 1,
    modelVersionLabel: 'guard-1.0',
    generatedAt: '2026-12-08T08:00:00.000000Z',
    classCount: 1,
    rootCount: 1,
    roots: [{ type: 'Guard', title: 'Guard', sectionId: 'GRD' }],
    classes: {
      Guard: {
        name: 'Guard',
        sectionId: 'GRD',
        annotations: [{ name: 'Document', arguments: { title: 'Guard' } }],
        fields: [{ name: 'changes', kind: 'content', contentType: 'text' }],
      },
    },
  });
  const d = new SpecDocument();
  d.setContent('GRD/changes', 'text');
  d.setChanges('GRD', ['CHI-ITEM-1']);
  _throws(
    'yaml.collision',
    () => yamlEncode(d, buildSomMetaTree(model, 'Guard')),
    (e) => e instanceof SpecYamlFormatException,
  );
}

function testValidation(): void {
  const d = _sbp();
  d.setChanges('SBP', ['CHI-ITEM-1', '']);
  d.setChanges('SBP/FPE-ITEM-LST-1', ['CI-3']);
  d.setChanges('SBP/FPE-ITEM-LST-2', ['CHI-ITEM-2', 'CHI-ITEM-2']);
  _eq(
    'validate.paths',
    validateDocument(_model, d)
      .filter((e) => e.code === SpecValidationCode.CHANGES_MALFORMED)
      .map((e) => e.path),
    ['SBP', 'SBP/FPE-ITEM-LST-1', 'SBP/FPE-ITEM-LST-2'],
  );
  _eq('changesProblem.none', changesProblem(['CHI-ITEM-3', '1.4.1:CHI-ITEM-2']), null);
  _eq('ref.version', SpecChangeItemRef.parse('1.4.1:CHI-ITEM-2')?.version, '1.4.1');
  _eq('ref.unqualified', SpecChangeItemRef.parse('CHI-ITEM-7')?.qualified, false);
  _eq('ref.string', String(SpecChangeItemRef.parse('2.0.0-rc.1:CHI-ITEM-2')), '2.0.0-rc.1:CHI-ITEM-2');
  _eq('ref.zero', SpecChangeItemRef.parse('CHI-ITEM-0'), null);
}

function main(): number {
  testRead();
  testNoPrm();
  testTwoPrm();
  testPass();
  testReferences();
  testCategories();
  testBlockedFeatures();
  testChangeIds();
  testDefects();
  testDelivery();
  testSorted();
  testLine();
  testStore();
  testMoveAndAssembly();
  testRoundTrip();
  testMarkdownKey();
  testYamlScalar();
  testCollisionGuard();
  testValidation();
  if (_failed.length > 0) {
    console.log(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed`);
    for (const f of _failed) console.log(`  - ${f}`);
    return 1;
  }
  console.log(`OK: ${_passed} checks passed`);
  return 0;
}

process.exit(main());
