#!/usr/bin/env node
/**
 * The impact set of a release (RC-T4) and the impact walk's documents
 * (`specImpactDocumentFiles`): over the Demo document of the conformance
 * corpus (`tom_som_conformance/corpus/model.meta.json`, `state.json`) with a
 * small area catalogue and the extracts the runtime's extractor makes of it.
 * A port of `tom_som_dart_runtime/test/spec_impact_set_test.dart`; the
 * conformance tiers `impact_set_cases.json` and `impact_walk_cases.json`
 * replay the same functions case by case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_impact_set_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  CodeSpecsAreaCatalog,
  CodeSpecsExtractor,
  SpecDocument,
  SpecImpactFindingCode,
  SpecImpactRootWalk,
  SpecImpactSetRefusal,
  SpecImpactSetRefusalCode,
  SpecImpactVerdicts,
  SpecModel,
  impactEvaluationMarkdown,
  impactSet,
  readImpactTestsMap,
  specImpactDocumentFiles,
  specImpactWalk,
} from '../src/index';
import type { SpecImpactSetRefusalCodeValue } from '../src/index';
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

function _contains(name: string, text: string, part: string): void {
  _check(name, text.includes(part), `${JSON.stringify(part)} not in ${JSON.stringify(text)}`);
}

function _refused(name: string, code: SpecImpactSetRefusalCodeValue, f: () => unknown): void {
  try {
    f();
    _check(name, false, 'not refused');
  } catch (e) {
    _check(
      name,
      e instanceof SpecImpactSetRefusal && e.code === code,
      e instanceof SpecImpactSetRefusal ? `refused ${e.code}` : String(e),
    );
  }
}

const _DIR = path.normalize(
  path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'),
);

const _model = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_DIR, 'model.meta.json'), 'utf8')),
);

const _demo = new SpecDocument();
_demo.loadJson(JSON.parse(fs.readFileSync(path.join(_DIR, 'state.json'), 'utf8')));

const _catalog = CodeSpecsAreaCatalog.fromJson({
  areas: [
    { code: 'CE-FM', part: 'form', canonicalId: 'Form' },
    { code: 'CE-TX', part: 'text', canonicalId: 'Text' },
    { code: 'CE-DB', part: 'dataAccess', canonicalId: 'DataAccess' },
    { code: 'CE-ST', part: 'viewState', canonicalId: 'ViewState' },
  ],
});

function _walk(): SpecImpactRootWalk[] {
  return specImpactWalk(_model, new Map([['Demo', _demo]]));
}

const _BASIC = `changeItems: [CHI-ITEM-1, CHI-ITEM-2]
verdicts:
  - path: DEMO
    verdict: unaffected
  - path: SIDE
    verdict: unaffected
  - path: DEMO/items
    verdict: affected
    changeItems: [CHI-ITEM-1]
    reason: The items gain a status.
  - path: DEMO/CARD-LST
    verdict: needed
    changeItems: [CHI-ITEM-1]
  - path: DEMO/CARD-LST-2
    verdict: unaffected
    changeItems: [CHI-ITEM-1]
  - path: DEMO/notes
    verdict: affected
    changeItems: [CHI-ITEM-2]
`;

function _paths(rows: unknown): string[] {
  return (rows as Record<string, unknown>[]).map((r) => r.path as string);
}

function _byItem(data: Record<string, unknown>, item: string): Record<string, unknown> {
  return (data.byChangeItem as Map<string, unknown>).get(item) as Record<string, unknown>;
}

// --- specImpactDocumentFiles ------------------------------------------------

_eq(
  'documentFiles: a documents/ folder first',
  specImpactDocumentFiles([
    'documents/a.sbp.tomspecs.yaml',
    'documents/a.sbp.tomspecs.md',
    'documents/drafts/b.tomspecs.yaml',
    'phase2_solution_blueprint/a.sbp.tomspecs.yaml',
  ]),
  ['documents/a.sbp.tomspecs.yaml'],
);
_eq(
  'documentFiles: the phase layout only without one',
  specImpactDocumentFiles([
    'documents/README.md',
    './phase3_x/b.rsp.tomspecs.yaml',
    'phase2_y/a.sbp.tomspecs.yaml',
    'phase2_y/01_Initial Version/a.sbp.tomspecs.yaml',
  ]),
  ['phase2_y/a.sbp.tomspecs.yaml', 'phase3_x/b.rsp.tomspecs.yaml'],
);

// --- a walk reads back from its JSON ------------------------------------------

{
  const walk = _walk();
  const back = walk.map((w) => SpecImpactRootWalk.fromJson(JSON.parse(JSON.stringify(w.toJson()))));
  _eq(
    'walk.fromJson',
    back.map((w) => w.toJson()),
    walk.map((w) => w.toJson()),
  );
}

// --- impactSet ----------------------------------------------------------------

{
  // Written and relied on, per subtree, per change item; before Phase 4 the
  // areas from the routing alone.
  const set = impactSet({
    walk: _walk(),
    verdicts: SpecImpactVerdicts.read(_BASIC),
    catalog: _catalog,
    product: 'demo',
    version: '1.1.0',
  });
  _eq('basic.findings', set.findings.length, 0);
  const data = set.data as Record<string, unknown>;
  _eq('basic.format', data.format, 'impact-set');
  _eq('basic.written', _paths(data.written), [
    'DEMO/items',
    'DEMO/items-1',
    'DEMO/items-2',
    'DEMO/notes',
  ]);
  // CARD-LST-2 overrides its list's verdict.
  _eq('basic.reliedOn', _paths(data.reliedOn), ['DEMO/CARD-LST', 'DEMO/CARD-LST-1']);
  const first = (data.written as Record<string, unknown>[])[0];
  _eq('basic.first.changeItems', first.changeItems, ['CHI-ITEM-1']);
  _eq('basic.first.routing', first.routing, 'feedsCode');
  _eq(
    'basic.areas',
    (data.areas as Record<string, unknown>[]).map((a) => `${a.area} ${a.ir}`),
    [
      'CE-FM irspecs/CE-FM_form.ir.yaml',
      'CE-TX irspecs/CE-TX_text.ir.yaml',
      'CE-ST irspecs/CE-ST_view_state.ir.yaml',
    ],
  );
  _eq('basic.tests', data.tests, []);
  _eq('basic.code', data.code, []);
  _eq('basic.notes', (data.notes as string[]).length, 3);
  _eq('basic.byItem.written', _byItem(data, 'CHI-ITEM-2').written, ['DEMO/notes']);
  _eq('basic.byItem.areas', _byItem(data, 'CHI-ITEM-2').areas, ['CE-TX']);
}

{
  // With extracts, back-links and a test mapping.
  const extracts = new CodeSpecsExtractor(_model, _demo, _catalog).extractAll();
  const set = impactSet({
    walk: _walk(),
    verdicts: SpecImpactVerdicts.read(_BASIC),
    catalog: _catalog,
    extracts,
    backlinks: {
      format: 'codespecs-backlinks',
      declarations: [
        {
          locus: 'client',
          package: 'demo_codespec_client',
          name: 'DemoCardsView',
          file: 'lib/src/view_state/demo_cards_view.dart',
          line: 14,
          tokens: ['CARD-ALPHA'],
        },
        {
          locus: 'shared',
          package: 'demo_codespec_shared',
          name: 'Unrelated',
          file: 'lib/src/x.dart',
          line: 1,
          tokens: ['NOPE'],
        },
      ],
    },
    tests: readImpactTestsMap(`tests:
  - test: test/items_test.dart
    sections: [DEMO/items]
  - test: test/card_alpha_test.dart
    sections: [CARD-ALPHA]
  - test: test/meta_test.dart
    sections: [DEMO/META]
`),
  });
  const data = set.data as Record<string, unknown>;
  _eq('full.notes', data.notes, []);
  _eq(
    'full.tests',
    (data.tests as Record<string, unknown>[]).map((t) => t.test),
    ['test/items_test.dart', 'test/card_alpha_test.dart'],
  );
  const code = data.code as Record<string, unknown>[];
  _eq('full.code.count', code.length, 1);
  _eq('full.code.name', code[0]?.name, 'DemoCardsView');
  _eq('full.code.reliedOn', code[0]?.reliedOn, ['DEMO/CARD-LST-1']);
  _eq('full.byItem.code', _byItem(data, 'CHI-ITEM-1').code, [
    'lib/src/view_state/demo_cards_view.dart:14',
  ]);
}

{
  // Findings: a missing verdict, an unknown path, an invalid verdict, an
  // unknown change item, a duplicate; nothing answered.
  const missing = impactSet({
    walk: _walk(),
    verdicts: SpecImpactVerdicts.read(`changeItems: [CHI-ITEM-1]
verdicts:
  - path: DEMO/items
    verdict: affected
`),
    catalog: _catalog,
  });
  _eq('missing.data', missing.data, null);
  _eq(
    'missing.findings',
    missing.findings.map((f) => `${f.code} ${f.path}`),
    ['missingVerdict DEMO', 'missingVerdict SIDE'],
  );
  const wrong = impactSet({
    walk: _walk(),
    verdicts: SpecImpactVerdicts.read(`changeItems: [CHI-ITEM-1]
verdicts:
  - path: DEMO
    verdict: unaffected
  - path: SIDE
    verdict: unaffected
  - path: DEMO/nowhere
    verdict: affected
  - path: DEMO/items
    verdict: changed
  - path: DEMO/notes
    verdict: needed
    changeItems: [CHI-ITEM-9]
  - path: DEMO
    verdict: affected
`),
    catalog: _catalog,
  });
  _eq(
    'wrong.findings',
    wrong.findings.map((f) => f.code),
    [
      SpecImpactFindingCode.UNKNOWN_PATH,
      SpecImpactFindingCode.INVALID_VERDICT,
      SpecImpactFindingCode.UNKNOWN_CHANGE_ITEM,
      SpecImpactFindingCode.DUPLICATE_VERDICT,
    ],
  );
}

// Refusals: verdicts or a test mapping that do not read.
_refused('refused: verdicts', SpecImpactSetRefusalCode.VERDICTS_INVALID, () =>
  SpecImpactVerdicts.read('verdicts: 3'),
);
_refused('refused: test mapping', SpecImpactSetRefusalCode.TESTS_MAP_INVALID, () =>
  readImpactTestsMap('tests:\n  - test: x\n'),
);

{
  // evaluation.md is generated from the verdicts.
  const verdicts = SpecImpactVerdicts.read(_BASIC);
  const md = impactEvaluationMarkdown(
    verdicts,
    impactSet({ walk: _walk(), verdicts, catalog: _catalog }),
    { product: 'demo', version: '1.1.0' },
  );
  _check('evaluation.start', md.startsWith('# Impact Evaluation\n'), md);
  _contains('evaluation.release', md, 'Release: demo 1.1.0\n');
  _contains(
    'evaluation.verdict',
    md,
    '| `DEMO/items` | affected | CHI-ITEM-1 | The items gain a status. |',
  );
  _contains('evaluation.item', md, '### CHI-ITEM-2\n\n- Written: 1 section(s)\n');
}

if (_failed.length > 0) {
  process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
  for (const f of _failed) process.stdout.write(`  - ${f}\n`);
  process.exit(1);
}
process.stdout.write(`OK: ${_passed} impact-set checks passed\n`);
