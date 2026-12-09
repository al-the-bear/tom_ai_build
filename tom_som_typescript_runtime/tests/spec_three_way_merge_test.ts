#!/usr/bin/env node
/**
 * The three-way merge of two versions of a specification (`mergeThreeWay`,
 * `splitIntoFragments`) over the conformance corpus's change-marks document
 * (`change_marks.meta.json`, `change_marks/change_marks.sbp.tomspecs.yaml`):
 * its conflict blocks decided and applied as a review round applies them, the
 * ids numbered after ours, the inputs left as they were, the options. The
 * conformance tier `three_way_merge_cases.json` replays every structural and
 * value case. Mirrors `tom_som_dart_runtime/test/spec_three_way_merge_test.dart`.
 *
 * Build with `tsc`, then run `node dist/tests/spec_three_way_merge_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  SpecDocument,
  SpecModel,
  SpecReviewAnnotations,
  SpecThreeWayResult,
  buildSomMetaTree,
  mergeThreeWay,
  splitIntoFragments,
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

const _CORPUS = path.normalize(path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'));
const _FRE1 = 'SBP/requirements/FRE-REQU-LST-1';
const _SCOPE = 'SBP/SCOPE';
const _TASKS = 'SBP/tasks/content';

const _model = SpecModel.fromJson(
  JSON.parse(fs.readFileSync(path.join(_CORPUS, 'change_marks.meta.json'), 'utf8')),
);

const _json = JSON.stringify(
  SpecDocument.fromYaml(
    fs.readFileSync(path.join(_CORPUS, 'change_marks', 'change_marks.sbp.tomspecs.yaml'), 'utf8'),
    buildSomMetaTree(_model, 'D00SolutionBlueprint'),
  ).toJson(),
);

/** The corpus document, plain: without the embedded binding, whose schema is not read here. */
function _doc(): SpecDocument {
  const d = new SpecDocument();
  d.loadJson(JSON.parse(_json));
  return d;
}

function _merge(
  ours: (d: SpecDocument) => void,
  theirs: (d: SpecDocument) => void,
  p: string | null = null,
): SpecThreeWayResult {
  const o = _doc();
  const t = _doc();
  ours(o);
  theirs(t);
  return mergeThreeWay(_doc(), o, t, { model: _model, path: p });
}

/** `doc` with every conflict decided `letter`, then applied. */
function _decide(doc: SpecDocument, letter: string): SpecDocument {
  for (const p of Array.from(doc.contentPaths)) {
    doc.setContent(p, (doc.content(p) as string).split('> **Decision:**').join(`> **Decision:** (${letter})`));
  }
  new SpecReviewAnnotations(doc).removeAllAnnotations();
  return doc;
}

function _tasksText(t1Title: string): string {
  return (
    `- id: T-1\n  title: ${t1Title}\n  description: Write the export to the ` +
    'audit log.\n  status: open\n  due: 2027-03-01\n  details:\n    ' +
    'rationale: Auditors ask for it.\n    owner: platform\n- id: T-2\n  ' +
    'title: Expiry job\n  description: Run the expiry job every hour.\n  ' +
    'status: open\n  due: 2027-03-15'
  );
}

function _test(name: string, body: () => void): void {
  try {
    body();
  } catch (e) {
    _check(name, false, `threw ${e instanceof Error ? (e.stack ?? e.message) : String(e)}`);
  }
}

_test('every kind of conflict applies its decision', () => {
  const t = 'decisions';
  const r = _merge(
    (d) => {
      d.setContent(_SCOPE, 'The release covers the export.\n\nSessions expire after 15 minutes.');
      d.setFormField(`${_FRE1}/content`, 'description', 'Ours.');
      d.setFormField(`${_FRE1}/content`, 'effort', '5');
      d.setContent(_TASKS, _tasksText('Export audit (ours)'));
    },
    (d) => {
      d.setContent(_SCOPE, 'The release covers the export.\n\nSessions expire after 60 minutes.');
      d.setFormField(`${_FRE1}/content`, 'description', 'Theirs.');
      d.setFormField(`${_FRE1}/content`, 'effort', '13');
      d.setContent(_TASKS, _tasksText('Export audit (theirs)'));
    },
  );
  _eq(
    `${t}.conflicts`,
    r.report.conflicts.map((c) => `${c.topic} ${c.field ?? ''}`).sort(),
    ['Conflicting changes ', 'Conflicting changes ', 'Conflicting changes description', 'Value changed effort'],
  );
  // Before a decision the base values stand.
  _eq(`${t}.base effort`, r.merged.formField(`${_FRE1}/content`, 'effort'), '8');
  const theirs = _decide(r.merged, 'b');
  _eq(`${t}.description`, theirs.formField(`${_FRE1}/content`, 'description'), 'Theirs.');
  _eq(`${t}.effort`, theirs.formField(`${_FRE1}/content`, 'effort'), '13');
  _eq(
    `${t}.scope`,
    theirs.content(_SCOPE),
    'The release covers the export.\n\nSessions expire after 60 minutes.',
  );
  _check(`${t}.tasks`, (theirs.content(_TASKS) ?? '').includes('Export audit (theirs)'), String(theirs.content(_TASKS)));
  _check(`${t}.no blocks left`, !(theirs.content('SBP/content') ?? '').includes('X-'));
});

_test('a codeSpec changed differently applies to the heading', () => {
  const t = 'codeSpec';
  const r = _merge(
    (d) => d.setCodeSpec(_FRE1, 'CsOurs'),
    (d) => d.setCodeSpec(_FRE1, 'CsTheirs'),
  );
  _eq(`${t}.conflicts`, r.report.conflicts.map((c) => c.field), ['codeSpec']);
  _eq(`${t}.base`, r.merged.codeSpec(_FRE1), null);
  const decided = _decide(r.merged, 'b');
  _eq(`${t}.decided`, decided.codeSpec(_FRE1), 'CsTheirs');
});

_test('conflict ids follow ours; the inputs stay; labels name the sides', () => {
  const t = 'ids';
  const o = _doc();
  o.setContent(
    'SBP/content',
    'The blueprint.\n\n> ⚖️ **X-7 — Conflicting changes:** SBP/content\n' +
      '> - (base) a\n> - (a) **alice:** b\n>\n> **Decision:**',
  );
  o.setFormField(`${_FRE1}/content`, 'statement', 'Ours');
  const th = _doc();
  th.setFormField(`${_FRE1}/content`, 'statement', 'Theirs');
  const before = jsonText(o.toJson());
  const r = mergeThreeWay(_doc(), o, th, { model: _model, oursLabel: 'line_1_x', theirsLabel: 'line_2_x' });
  _eq(`${t}.id`, r.report.conflicts.map((c) => c.id), ['X-8']);
  _check(
    `${t}.label`,
    (r.merged.content(`${_FRE1}/content`) ?? '').includes('(a) **line_1_x:** Ours'),
    String(r.merged.content(`${_FRE1}/content`)),
  );
  _eq(`${t}.input`, jsonText(o.toJson()), before);
  _eq(`${t}.clean`, r.clean, false);
});

_test('a clean merge reports what it took from each side', () => {
  const t = 'clean';
  const r = _merge(
    (d) => d.setFormField(`${_FRE1}/content`, 'statement', 'Ours'),
    (d) => {
      d.setFormField(`${_FRE1}/content`, 'description', 'Theirs');
      d.removeListItem('SBP/STAGE-STAG-LST-1');
    },
  );
  _eq(`${t}.clean`, r.clean, true);
  _eq(`${t}.merged`, r.report.merged.map((m) => `${m.field} ${m.from}`), ['description theirs', 'statement ours']);
  _eq(`${t}.removed`, r.report.removed.map((m) => m.path), ['SBP/STAGE-STAG-LST-1']);
  _eq(`${t}.items`, r.merged.listItems('SBP/STAGE-STAG-LST').length, 1);
});

_test('--path takes their changes at or below it only', () => {
  const t = 'path';
  const r = _merge(
    () => {},
    (d) => {
      d.setFormField(`${_FRE1}/content`, 'description', 'Theirs');
      d.setContent(_SCOPE, 'Theirs.');
    },
    'SBP/requirements',
  );
  _eq(`${t}.taken`, r.merged.formField(`${_FRE1}/content`, 'description'), 'Theirs');
  _eq(`${t}.kept`, r.merged.content(_SCOPE), _doc().content(_SCOPE));
});

_test('fragments: written back to the fragment holding each value', () => {
  const t = 'fragments';
  const a = _doc();
  a.removeValuesUnder('SBP/requirements');
  const b = _doc();
  for (const p of Array.from(b.contentPaths)) {
    if (!p.startsWith('SBP/requirements')) b.setContent(p, '');
  }
  for (const l of ['SBP/FPE-ITEM-LST', 'SBP/STAGE-STAG-LST', 'SBP/SHSEC-SHAR-LST', 'SBP/EXTINT-ITEM-LST']) {
    b.removeValuesUnder(l);
  }
  const fragments = new Map<string, SpecDocument>([
    ['a', a],
    ['b', b],
  ]);
  const ours = SpecDocument.assemble(fragments).document as SpecDocument;
  const th = _doc();
  th.setFormField(`${_FRE1}/content`, 'statement', 'Theirs');
  const r = mergeThreeWay(_doc(), ours, th, { model: _model });
  const back = splitIntoFragments(_model, r.merged, fragments);
  _eq(`${t}.b`, (back.get('b') as SpecDocument).formField(`${_FRE1}/content`, 'statement'), 'Theirs');
  _eq(`${t}.a`, (back.get('a') as SpecDocument).formField(`${_FRE1}/content`, 'statement'), null);
  _eq(`${t}.a scope`, (back.get('a') as SpecDocument).content(_SCOPE), _doc().content(_SCOPE));
  _eq(
    `${t}.reassembled`,
    jsonText((SpecDocument.assemble(back).document as SpecDocument).toJson()),
    jsonText(r.merged.toJson()),
  );
});

if (_failed.length > 0) {
  process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
  for (const f of _failed) process.stdout.write(`  - ${f}\n`);
  process.exit(1);
}
process.stdout.write(`OK: ${_passed} three-way merge checks passed\n`);
