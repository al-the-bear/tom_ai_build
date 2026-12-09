#!/usr/bin/env node
/**
 * The change set of a release written (`tom_specs_release_cycles.md`
 * §RCY-MOD): `applyChangeSetOps` over the release tier's corpus documents
 * (`release/release.prm.tomspecs.yaml`, a minor release in work whose items
 * stand in every status, and `release/release.sbp.tomspecs.yaml`) — each
 * operation, each refusal code, the confirm flags, the category table through
 * `add`, all or nothing, the feature check run or not run, and the whole call
 * refused for a document without a release. The conformance tier
 * `change_set_cases.json` replays the same function case by case.
 *
 * Build with `tsc`, then run `node dist/tests/spec_change_set_test.js`.
 * Exit code 0 == all green.
 */

import * as fs from 'fs';
import * as path from 'path';

import {
  K_CHANGE_CATEGORIES,
  K_CHANGE_CATEGORY_LETTERS,
  K_RELEASE_KINDS,
  SpecChangeSetError,
  SpecChangeSetOp,
  SpecChangeSetRefusalCode,
  SpecChangeSetResult,
  SpecDocument,
  SpecDocumentSet,
  SpecModel,
  SpecRelease,
  applyChangeSetOps,
  releaseCategoryCondition,
} from '../src/index';
import { jsonText, parseOrderedJson } from '../src/spec_json_schema';
import { ReleaseCaseContext } from './release_case_runner';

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

const _CORPUS = path.normalize(
  path.join(__dirname, '..', '..', '..', 'tom_som_conformance', 'corpus'),
);
const _ctx = new ReleaseCaseContext(
  _CORPUS,
  SpecModel.fromJson(JSON.parse(fs.readFileSync(path.join(_CORPUS, 'release.meta.json'), 'utf8'))),
);
const _PRM_FILE = 'release/release.prm.tomspecs.yaml';
const _SBP_FILE = 'release/release.sbp.tomspecs.yaml';
const _REL = 'PRM/release/content';

type Edit = Map<string, unknown>;

function _ff(p: string, field: string, value: string): Edit {
  return new Map<string, unknown>([
    ['op', 'formField'],
    ['document', 'release.prm.tomspecs.yaml'],
    ['path', p],
    ['field', field],
    ['value', value],
  ]);
}

function _docs(edits: Edit[] = []): { prm: SpecDocument; sbp: SpecDocument } {
  const d = _ctx.documents([_PRM_FILE, _SBP_FILE], edits);
  return {
    prm: d.get('release.prm.tomspecs.yaml') as SpecDocument,
    sbp: d.get('release.sbp.tomspecs.yaml') as SpecDocument,
  };
}

function _run(
  ops: Array<Record<string, unknown>>,
  opts: { edits?: Edit[]; blueprint?: boolean } = {},
): { r: SpecChangeSetResult; prm: SpecDocument; before: string } {
  const { prm, sbp } = _docs(opts.edits ?? []);
  const before = jsonText(prm.toJson());
  const r = applyChangeSetOps(
    _ctx.model,
    prm,
    ops.map((o) => SpecChangeSetOp.fromJson(o)),
    { blueprint: opts.blueprint === false ? null : sbp },
  );
  return { r, prm, before };
}

function _items(doc: SpecDocument): Map<string, Record<string, unknown>> {
  const rel = SpecRelease.read(
    new SpecDocumentSet(_ctx.model, [['prm.tomspecs.yaml', doc]]),
  ) as SpecRelease;
  return new Map(rel.changeItems.map((i) => [i.id, i.toJson()]));
}

function _refusal(r: SpecChangeSetResult, i = 0): string | null {
  return r.ops[i].refused;
}

function _add(todo: string, category: string, extra: Record<string, unknown> = {}): Record<string, unknown> {
  return { op: 'add', todo, category, title: 'A new item', ...extra };
}

// ---------------------------------------------------------------------------
// The operations
// ---------------------------------------------------------------------------

{
  const { r, prm, before } = _run([
    _add('tom_uam/exp2_x-export-audit', 'C', {
      title: 'Export audit',
      source: 'stage',
      links: ['FPE-ITEM-2', 'FRE-REQU-1', 'STAGE-STAG-2', 'TERQ-REQU-1'],
    }),
  ]);
  _check('add.applied', r.applied);
  _eq('add.result', r.ops[0].toJson(), {
    index: 0,
    op: 'add',
    item: 'CHI-ITEM-7',
    status: 'proposed',
    confirm: [],
    refused: null,
  });
  const i = _items(r.prm as SpecDocument).get('CHI-ITEM-7') as Record<string, unknown>;
  _eq('add.title', i.title, 'Export audit');
  _eq('add.category', i.category, 'cFeature');
  _eq('add.todo', i.todo, 'tom_uam/exp2_x-export-audit');
  _eq('add.source', i.source, 'stage');
  _eq('add.features', i.features, ['FPE-ITEM-2']);
  _eq('add.requirements', i.requirements, ['FRE-REQU-1', 'TERQ-REQU-1']);
  _eq('add.stages', i.stages, ['STAGE-STAG-2']);
  _check('add.inputUnchanged', jsonText(prm.toJson()) === before);
}

{
  const { r } = _run([_add('tom_uam/t1_x-taken', 'D', { status: 'taken' })]);
  _eq('add.taken', r.ops[0].status, 'taken');
}

{
  const { r } = _run([{ op: 'take', item: 'CHI-ITEM-6' }]);
  _eq('take.status', r.ops[0].status, 'taken');
  _eq('take.item', (_items(r.prm as SpecDocument).get('CHI-ITEM-6') as Record<string, unknown>).status, 'taken');
}

{
  const { r } = _run([
    { op: 'remove', item: 'CHI-ITEM-3' },
    { op: 'remove', item: 'CHI-ITEM-6' },
    _add('tom_uam/new1_x-again', 'B', { source: 'team' }),
  ]);
  _eq('remove.statuses', r.ops.map((o) => o.status), ['removed', 'removed', 'proposed']);
  _eq('remove.idGivenAgain', r.ops[2].item, 'CHI-ITEM-6');
  _eq('remove.items', Array.from(_items(r.prm as SpecDocument).keys()), [
    'CHI-ITEM-1',
    'CHI-ITEM-2',
    'CHI-ITEM-4',
    'CHI-ITEM-5',
    'CHI-ITEM-6',
  ]);
}

{
  const { r } = _run([
    { op: 'drop', item: 'CHI-ITEM-1', reason: 'The export is out of scope.' },
    { op: 'move', item: 'CHI-ITEM-2', reason: 'Its test waits.', to: '1.2.0' },
  ]);
  const items = _items(r.prm as SpecDocument);
  const one = items.get('CHI-ITEM-1') as Record<string, unknown>;
  const two = items.get('CHI-ITEM-2') as Record<string, unknown>;
  _eq('drop.status', one.status, 'dropped');
  _eq('drop.reason', one.statusReason, 'The export is out of scope.');
  _eq('move.status', two.status, 'moved');
  _eq('move.reason', two.statusReason, 'to 1.2.0: Its test waits.');
}

// ---------------------------------------------------------------------------
// The confirm flags
// ---------------------------------------------------------------------------

{
  const { r } = _run([_add('tom_uam/req1_x-group-sync', 'A')], { edits: [_ff(_REL, 'kind', 'patch')] });
  _eq('confirm.patchA.fixSized', r.ops[0].confirm, ['fixSized']);
}
{
  const { r } = _run([_add('tom_uam/fix1_x-lockout', 'D')], { edits: [_ff(_REL, 'kind', 'patch')] });
  _eq('confirm.patchD.none', r.ops[0].confirm, []);
}
{
  const { r } = _run(
    [_add('tom_uam/fix1_x-lockout', 'D'), { op: 'take', item: 'CHI-ITEM-6' }],
    { edits: [_ff(_REL, 'kind', 'emergency')] },
  );
  _eq('confirm.emergency.urgent', r.ops.map((o) => o.confirm), [['urgent'], ['urgent']]);
}

// ---------------------------------------------------------------------------
// The category table through `add`
// ---------------------------------------------------------------------------

for (const kind of K_RELEASE_KINDS) {
  for (const category of K_CHANGE_CATEGORIES) {
    const { r } = _run([_add('tom_uam/cat1_x-table', category)], {
      edits: [_ff(_REL, 'kind', kind)],
    });
    const want =
      kind === 'initial'
        ? SpecChangeSetRefusalCode.INITIAL_DEVELOPMENT
        : releaseCategoryCondition(kind, category) === null
          ? SpecChangeSetRefusalCode.KIND_REFUSES_CATEGORY
          : null;
    _eq(`table.${kind}.${category}`, _refusal(r), want);
  }
}
for (const [letter, category] of K_CHANGE_CATEGORY_LETTERS) {
  const { r } = _run([_add('tom_uam/cat2_x-letter', letter)], { edits: [_ff(_REL, 'kind', 'major')] });
  _eq(
    `letter.${letter}`,
    (_items(r.prm as SpecDocument).get('CHI-ITEM-7') as Record<string, unknown>).category,
    category,
  );
}

// ---------------------------------------------------------------------------
// Each refusal code
// ---------------------------------------------------------------------------

const _invalid: Array<[string, Record<string, unknown>, string]> = [
  ['unknownOp', { op: 'rename', item: 'CHI-ITEM-1' }, '"rename" is no operation (add, take, remove, drop, move)'],
  ['noTodo', { op: 'add', category: 'D', title: 'No todo' }, 'add names no todo as <quest>/<id> (none)'],
  ['badTodo', _add('no-slash', 'D'), 'add names no todo as <quest>/<id> ("no-slash")'],
  ['twoLines', _add('tom_uam/t_x', 'D', { title: 'a\nb' }), 'add of tom_uam/t_x gives no title on one line'],
  ['category', _add('tom_uam/c1_x-g', 'G'), 'add of tom_uam/c1_x-g gives no category A to F ("G")'],
  [
    'source',
    _add('tom_uam/s1_x-s', 'D', { source: 'email' }),
    'the source "email" is none of request, issue, feature, stage, team',
  ],
  [
    'status',
    _add('tom_uam/s2_x-s', 'D', { status: 'specified' }),
    'an item is added proposed or taken, not "specified"',
  ],
  ['noItem', { op: 'take' }, 'take names no item'],
  ['noReason', { op: 'drop', item: 'CHI-ITEM-1' }, 'drop of CHI-ITEM-1 gives no reason'],
  [
    'noVersion',
    { op: 'move', item: 'CHI-ITEM-2', reason: 'Later.' },
    'move of CHI-ITEM-2 names no release version to move to (none)',
  ],
];
for (const [name, op, message] of _invalid) {
  const { r } = _run([op]);
  _eq(`invalidOp.${name}.code`, _refusal(r), SpecChangeSetRefusalCode.INVALID_OP);
  _eq(`invalidOp.${name}.message`, r.ops[0].message, message);
}

{
  const { r } = _run([{ op: 'take', item: 'CHI-ITEM-6' }], { edits: [_ff(_REL, 'status', 'released')] });
  _eq('releaseClosed.released', _refusal(r), SpecChangeSetRefusalCode.RELEASE_CLOSED);
  const { r: w } = _run([_add('tom_uam/x1_x-late', 'D')], { edits: [_ff(_REL, 'status', 'withdrawn')] });
  _eq('releaseClosed.withdrawn', _refusal(w), SpecChangeSetRefusalCode.RELEASE_CLOSED);
}
{
  const { r } = _run([_add('tom_uam/x2_x-first', 'D')], { edits: [_ff(_REL, 'kind', 'initial')] });
  _eq('initialDevelopment', _refusal(r), SpecChangeSetRefusalCode.INITIAL_DEVELOPMENT);
  _eq('initialDevelopment.message', r.ops[0].message, 'the initial development has no change set');
}
{
  const { r } = _run([_add('tom_uam/int1_x-refactor', 'B')], { edits: [_ff(_REL, 'kind', 'patch')] });
  _eq('kindRefusesCategory', _refusal(r), SpecChangeSetRefusalCode.KIND_REFUSES_CATEGORY);
  _eq('kindRefusesCategory.message', r.ops[0].message, 'a patch release takes no bInternal item');
}

// featureBlocked: DEP-1 still unavailable (its todo in progress, due after
// the planned release); without the Blueprint the check is not run.
const _blockEdit = ((): Edit => {
  const dep = (
    SpecRelease.read(
      new SpecDocumentSet(_ctx.model, [['release.prm.tomspecs.yaml', _ctx.load(_PRM_FILE)]]),
    ) as SpecRelease
  ).dependencyChanges[0].entry;
  const blocked = parseOrderedJson(jsonText(dep)) as Map<string, unknown>;
  blocked.set('due', '2027-06-01');
  const generated = (blocked.get('spec') as Map<string, unknown>).get('generated') as Array<Map<string, unknown>>;
  generated[0].set('status', 'in-progress');
  return new Map<string, unknown>([
    ['op', 'embedded'],
    ['document', 'release.prm.tomspecs.yaml'],
    ['path', 'PRM/dependencyChanges/content'],
    ['value', [blocked]],
  ]);
})();
{
  const op = _add('tom_uam/feat1_x-export', 'C', { links: ['FPE-ITEM-1'] });
  const { r } = _run([op], { edits: [_blockEdit] });
  _eq('featureBlocked', _refusal(r), SpecChangeSetRefusalCode.FEATURE_BLOCKED);
  _eq('featureCheck.run', r.featureCheck, 'run');
  const { r: n } = _run([op], { edits: [_blockEdit], blueprint: false });
  _check('featureCheck.notRun.applied', n.applied);
  _eq('featureCheck.notRun', n.featureCheck, 'notRun');
}
{
  const { r } = _run([
    _add('tom_uam/new2_x-twice', 'D'),
    _add('tom_uam/new2_x-twice', 'F'),
  ]);
  _eq('todoInSet', _refusal(r, 1), SpecChangeSetRefusalCode.TODO_IN_SET);
  _eq('todoInSet.item', r.ops[1].item, 'CHI-ITEM-7');
}
{
  const { r } = _run([
    { op: 'remove', item: 'CHI-ITEM-1' },
    { op: 'drop', item: 'CHI-ITEM-6', reason: 'Not needed.' },
    { op: 'move', item: 'CHI-ITEM-4', reason: 'Again.', to: '1.3.0' },
    { op: 'take', item: 'CHI-ITEM-3' },
  ]);
  _eq('wrongStatus.codes', r.ops.map((o) => o.refused), [
    'wrongStatus',
    'wrongStatus',
    'wrongStatus',
    'wrongStatus',
  ]);
  _eq(
    'wrongStatus.dropProposed',
    r.ops[1].message,
    'CHI-ITEM-6 is proposed; only an item from specified on is dropped (remove it instead)',
  );
}
{
  const { r } = _run([{ op: 'take', item: 'CHI-ITEM-99' }]);
  _eq('unknownItem', _refusal(r), SpecChangeSetRefusalCode.UNKNOWN_ITEM);
  _eq('unknownItem.item', r.ops[0].item, 'CHI-ITEM-99');
}
{
  const { r } = _run([
    _add('tom_uam/l1_x-a', 'D', { links: ['XYZ-1'] }),
    _add('tom_uam/l2_x-b', 'D', { links: ['FPE-ITEM-9'] }),
  ]);
  _eq('unknownLink.prefix', _refusal(r, 0), SpecChangeSetRefusalCode.UNKNOWN_LINK);
  _eq('unknownLink.blueprint', _refusal(r, 1), SpecChangeSetRefusalCode.UNKNOWN_LINK);
  const { r: n } = _run([_add('tom_uam/l2_x-b', 'D', { links: ['FPE-ITEM-9'] })], { blueprint: false });
  _check('unknownLink.withoutBlueprint.applied', n.applied);
}

// ---------------------------------------------------------------------------
// All or nothing; the whole call refused
// ---------------------------------------------------------------------------

{
  const { r, prm, before } = _run([_add('tom_uam/ok1_x-fine', 'D'), { op: 'take', item: 'CHI-ITEM-99' }]);
  _check('allOrNothing.notApplied', !r.applied && r.prm === null);
  _eq('allOrNothing.firstStillAnswered', r.ops[0].status, 'proposed');
  _eq('allOrNothing.refusals', r.refusals.map((o) => o.index), [1]);
  _check('allOrNothing.inputUnchanged', jsonText(prm.toJson()) === before);
  _eq('allOrNothing.json.applied', r.toJson().applied, false);
}

for (const [name, ops] of [
  ['noOps', []],
  ['withOps', [{ op: 'take', item: 'CHI-ITEM-6' }]],
] as Array<[string, Array<Record<string, unknown>>]>) {
  const { sbp } = _docs();
  let thrown: unknown = null;
  try {
    applyChangeSetOps(_ctx.model, sbp, ops.map((o) => SpecChangeSetOp.fromJson(o)));
  } catch (e) {
    thrown = e;
  }
  _check(`prmInvalid.${name}`, thrown instanceof SpecChangeSetError, String(thrown));
  if (thrown instanceof SpecChangeSetError) {
    _eq(`prmInvalid.${name}.json`, thrown.toJson(), {
      code: 'prmInvalid',
      message: 'the release document holds no release (PRM)',
    });
  }
}

// ---------------------------------------------------------------------------
// The operation's JSON form
// ---------------------------------------------------------------------------

{
  const o = SpecChangeSetOp.fromJson({ op: 'add', todo: 'q/x', links: 'FPE-ITEM-1, FRE-REQU-1' });
  _eq('op.links.split', o.links, ['FPE-ITEM-1', 'FRE-REQU-1']);
  _eq('op.toJson', o.toJson(), { op: 'add', todo: 'q/x', links: ['FPE-ITEM-1', 'FRE-REQU-1'] });
  _eq('op.toJson.minimal', new SpecChangeSetOp({ op: 'take', item: 'CHI-ITEM-1' }).toJson(), {
    op: 'take',
    item: 'CHI-ITEM-1',
  });
}

if (_failed.length > 0) {
  process.stdout.write(`FAIL: ${_failed.length}/${_passed + _failed.length} checks failed\n`);
  for (const f of _failed) process.stdout.write(`  - ${f}\n`);
  process.exit(1);
}
process.stdout.write(`OK: ${_passed} change-set checks passed\n`);
