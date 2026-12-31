/**
 * The archive behaviour of the extension, ported (AIOMTSAPI-AP-*): the cases of the extension's `todoArchive.test.ts`
 * (decisions of archived todos; an archive already holding duplicates; the schema line of a new sibling; a malformed
 * source or target), `questTodoStringRoundTrip.test.ts` (SRT-2), `todoPanelScope.test.ts` (TOPASC-8 Restore) and
 * `questTodoReleaseModel.test.ts` (TRM-1, `resources: []`), each on a temporary folder.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import { parseDocument } from 'yaml';

import { createPomContext, PomContext } from '../src/context';
import {
    archiveAllCompleted,
    archiveTodos,
    createTodo,
    deleteTodos,
    restoreTodos,
    TodoText,
    updateTodo,
} from '../src/todos';

const SCHEMA_LINE = '# yaml-language-server: $schema=../../schemas/yaml/todo.schema.json';

const BODY = `quest: "myquest"
created: "2026-01-01"
updated: "2026-01-02"
todos:
  - id: t1
    description: First completed todo
    status: completed
    completed_date: 2026-02-01
    notes: keep these notes
    decisions:
      - summary: Which way
        decision: (a)
      - summary: How far
        decision: (b)
  - id: t2
    description: In progress
    status: in-progress
  - id: t3
    description: Not started
    status: not-started
  - id: t4
    description: Second completed todo
    status: completed
  - id: t5
    description: Cancelled
    status: cancelled
`;
const SOURCE_YAML = `${SCHEMA_LINE}\n${BODY}`;

const LIVE = 'quests/myquest/todos.myquest.todo.yaml';
const ARCHIVED = 'quests/myquest/todos-archived.myquest.todo.yaml';
const DELETED = 'quests/myquest/todos-deleted.myquest.todo.yaml';

function workspace(source: string = SOURCE_YAML): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-ap-'));
    fs.mkdirSync(path.join(root, '_ai', 'quests', 'myquest'), { recursive: true });
    fs.writeFileSync(path.join(root, '_ai', LIVE), source);
    return createPomContext({ tomRoot: root, host: 'h', attentionFolder: root });
}

const abs = (ctx: PomContext, rel: string) => path.join(ctx.aiFolder, rel);
const read = (ctx: PomContext, rel: string) => fs.readFileSync(abs(ctx, rel), 'utf8');
const write = (ctx: PomContext, rel: string, text: string) => fs.writeFileSync(abs(ctx, rel), text);
const ids = (ctx: PomContext, rel: string) => TodoText.parse(read(ctx, rel)).entries.map((e) => e.id);
const raw = (ctx: PomContext, rel: string, id: string) => TodoText.parse(read(ctx, rel)).entryFor(id)?.raw ?? {};
const parseProblems = (text: string) => parseDocument(text).errors.map((e) => `${e.linePos?.[0]?.line ?? '?'}:${e.code}`);

test('AIOMTSAPI-AP-1: archiving writes no decisions journal; the todo keeps its decisions in the archive file', () => {
    const ctx = workspace();
    const res = archiveTodos(ctx, LIVE, ['t1']);
    assert.equal(res.ok, true, res.error);
    archiveAllCompleted(ctx, LIVE);
    const folder = path.dirname(abs(ctx, LIVE));
    assert.equal(fs.existsSync(path.join(folder, 'decisions.myquest.md')), false);
    assert.deepEqual(fs.readdirSync(folder).filter((n) => n.endsWith('.md')), []);
    const decisions = raw(ctx, ARCHIVED, 't1').decisions as unknown[];
    assert.equal(decisions.length, 2);
});

test('AIOMTSAPI-AP-2: an archive that already holds duplicates is reconciled to one; the survivor keeps its position', () => {
    const ctx = workspace();
    write(ctx, ARCHIVED, `${SCHEMA_LINE}
quest: "myquest"
created: "2026-01-01"
updated: "2026-01-02"
todos:
  - id: t1
    description: stale copy one
    status: completed
    archived: 2026-01-02
  - id: t1
    description: stale copy two
    status: completed
    archived: 2026-01-03
  - id: t4
    description: unrelated archived todo
    status: completed
    archived: 2026-01-03
  - id: t1
    description: stale copy three
    status: completed
    archived: 2026-01-04
`);
    const res = archiveTodos(ctx, LIVE, ['t1']);
    assert.equal(res.ok, true, res.error);
    assert.deepEqual(res.replaced, ['t1']);
    assert.deepEqual(ids(ctx, ARCHIVED), ['t1', 't4'], 'one t1, t4 kept in place');
    assert.equal(raw(ctx, ARCHIVED, 't1').description, 'First completed todo');
    assert.deepEqual(parseProblems(read(ctx, ARCHIVED)), []);

    // The surviving entry keeps its position, so unrelated todos do not move.
    const again = workspace();
    archiveTodos(again, LIVE, ['t1']);
    archiveTodos(again, LIVE, ['t4']);
    write(again, LIVE, SOURCE_YAML);
    const rerun = archiveTodos(again, LIVE, ['t1']);
    assert.deepEqual(rerun.replaced, ['t1']);
    assert.deepEqual(ids(again, ARCHIVED), ['t1', 't4']);

    // The same for a delete into a sibling holding duplicates.
    const del = workspace();
    write(del, DELETED, 'quest: myquest\ntodos:\n  - id: t2\n    status: x\n  - id: t3\n    status: y\n  - id: t2\n    status: z\n');
    assert.deepEqual(deleteTodos(del, LIVE, ['t2']).replaced, ['t2']);
    assert.deepEqual(ids(del, DELETED), ['t2', 't3']);
    assert.equal(raw(del, DELETED, 't2').description, 'In progress');
});

test('AIOMTSAPI-AP-3: the schema line of a new sibling comes only from the leading comment lines, written first', () => {
    const cases: Array<[string, string, boolean]> = [
        ['second, after a title comment', `# Webwork Quest - Todo List\n${SCHEMA_LINE}\n\n${BODY}`, true],
        ['first', `${SCHEMA_LINE}\n${BODY}`, true],
        ['absent', `# Just a title\n${BODY}`, false],
    ];
    for (const [name, source, hasSchema] of cases) {
        const ctx = workspace(source);
        for (const res of [archiveTodos(ctx, LIVE, ['t1']), deleteTodos(ctx, LIVE, ['t2'])]) {
            assert.equal(res.ok, true, `${name}: ${res.error}`);
            const text = fs.readFileSync(res.targetFile, 'utf8');
            if (hasSchema) {
                assert.ok(text.startsWith(`${SCHEMA_LINE}\n`), `${name}: ${text.slice(0, 200)}`);
                assert.equal(text.split(SCHEMA_LINE).length - 1, 1, `${name}: once`);
            } else {
                assert.doesNotMatch(text, /yaml-language-server/, name);
            }
        }
    }
    // A schema line after the first YAML line is no header: it is not taken.
    const ctx = workspace(`quest: "myquest"\n${SCHEMA_LINE}\n${BODY.replace(/^quest: "myquest"\n/, '')}`);
    const res = archiveTodos(ctx, LIVE, ['t1']);
    assert.equal(res.ok, true, res.error);
    assert.doesNotMatch(fs.readFileSync(res.targetFile, 'utf8').split('\n')[0], /yaml-language-server/);
});

test('AIOMTSAPI-AP-4: a malformed target or source is refused with its file, line and message; nothing is written', () => {
    const ctx = workspace();
    const broken = `${SCHEMA_LINE}
quest: "myquest"
created: "2026-01-01"
todos:
  - id: old
    description: previously archived
    status: completed
    completed_date: 2026-08-09
    notes: some notes
    completed_date: 2026-08-09
    archived: 2026-08-09
`;
    write(ctx, ARCHIVED, broken);
    const res = archiveTodos(ctx, LIVE, ['t1']);
    assert.equal(res.ok, false);
    assert.ok(res.error, 'the operation is refused, not silently half-done');
    assert.match(res.error!, /todos-archived\.myquest\.todo\.yaml: /);
    assert.match(res.error!, /line 10/);
    assert.match(res.error!, /Map keys must be unique/);
    assert.doesNotMatch(res.error!, /cannot be stringified/);
    assert.deepEqual(res.moved, []);
    assert.deepEqual(ids(ctx, LIVE), ['t1', 't2', 't3', 't4', 't5'], 'the source still holds t1');
    assert.equal(read(ctx, ARCHIVED), broken, 'the broken target is left exactly as found');
    assert.deepEqual(parseProblems(broken), ['10:DUPLICATE_KEY']);

    const src = workspace(`${SCHEMA_LINE}
quest: "myquest"
created: "2026-01-01"
todos:
  - id: t1
    description: done
    status: completed
    status: completed
    created: 2026-01-01
`);
    const r2 = archiveTodos(src, LIVE, ['t1']);
    assert.ok(r2.error, 'error is set');
    assert.match(r2.error!, /todos\.myquest\.todo\.yaml: /);
    assert.match(r2.error!, /line 8/);
    assert.match(r2.error!, /Map keys must be unique/);
    assert.deepEqual(r2.moved, []);
    assert.equal(fs.existsSync(abs(src, ARCHIVED)), false);
});

const RT_FIXTURE = `quest: rtquest
todos:
  - id: p1
    title: Plain
    description: one line
    status: not-started
    notes: old plain note
  - id: q1
    title: "Quoted"
    description: "quoted text"
    status: not-started
    notes: "quoted: note"
  - id: b1
    title: Block
    description: |-
      a block
      of two lines
    status: not-started
    notes: |-
      block
      note
`;

const REPORTED = 'Line one.\n\nDone:\n- `code` item one\n- item two';

const CORPUS: string[] = [
    REPORTED,
    'Filed by the walk (2026-11-18); from `part-addtests`.\n\n- `dart run tool/x.dart` passes\n- 7 classes',
    '`code` at the start',
    '- a list line alone',
    '- one\n- two',
    '\n\n- after blank lines',
    'a\n\n\nb',
    'key: value\nother: x',
    '# not a comment\n#also not',
    '[flow] {map} & anchor * alias ! tag % directive @ reserved',
    '"double" and \'single\'',
    '  leading spaces\n  kept',
    'trailing spaces   \nand more  ',
    'tab\there\n\tindented by a tab',
    'windows\r\nline endings',
    '---\nnot a document start',
    'text\n...\nnot an end',
    'ends with a newline\n',
    'ends with blank lines\n\n',
    'ends with more blank lines\n\n\n',
    '\nstarts with a newline',
    'null',
    'true',
    '12',
    '',
    'ümlaut and emoji 🙂\n- ✓ done',
    'x: y\n  - nested-looking\n    - deeper',
];

test('AIOMTSAPI-AP-5 (SRT-2): every string, every field, every starting style round-trips; blank lines at the end kept', () => {
    const rel = 'quests/rtquest/todos.rtquest.todo.yaml';
    const ctx = workspace();
    fs.mkdirSync(path.dirname(abs(ctx, rel)), { recursive: true });
    const assertParses = () => assert.deepEqual(parseProblems(read(ctx, rel)), [], `the todo file parses:\n${read(ctx, rel)}`);
    for (const id of ['p1', 'q1', 'b1']) {
        for (const value of CORPUS) {
            for (const field of ['notes', 'description', 'title']) {
                if (field === 'title' && value === '') continue; // an empty title is removed, not written
                write(ctx, rel, RT_FIXTURE);
                const res = updateTodo(ctx, rel, id, { [field]: value }, { syncBlocking: false });
                assert.equal(res.ok, true, `${id}.${field} = ${JSON.stringify(value)}: ${res.error}`);
                assertParses();
                assert.equal(raw(ctx, rel, id)[field] ?? '', value, `${id}.${field} = ${JSON.stringify(value)}`);
            }
        }
    }
    write(ctx, rel, RT_FIXTURE);
    for (const [i, value] of CORPUS.entries()) {
        if (value === '') continue;
        const res = createTodo(ctx, rel, { id: `n${i}`, title: `New ${i}`, description: value, status: 'not-started', notes: value }, { syncBlocking: false });
        assert.equal(res.ok, true, `created with ${JSON.stringify(value)}: ${res.error}`);
        assertParses();
        const back = raw(ctx, rel, `n${i}`);
        assert.deepEqual([back.description, back.notes], [value, value], `created with ${JSON.stringify(value)}`);
    }
    // A value with trailing blank lines keeps them as the last key of an item, through a move as well.
    write(ctx, rel, RT_FIXTURE);
    updateTodo(ctx, rel, 'q1', { status: 'completed', notes: 'kept\n\n\n' }, { syncBlocking: false });
    assert.match(read(ctx, rel), /notes: \|\+\n {6}kept\n\n\n/);
    archiveTodos(ctx, rel, ['q1']);
    assert.equal(raw(ctx, 'quests/rtquest/todos-archived.rtquest.todo.yaml', 'q1').notes, 'kept\n\n\n');
});

test('AIOMTSAPI-AP-6 (TOPASC-8): Restore; moving the last todo out leaves `todos: []`', () => {
    const ctx = workspace('quest: vx\ntodos:\n  - id: a1\n    title: Live\n    status: not-started\n');
    write(ctx, ARCHIVED, 'quest: vx\ntodos:\n  - id: a2\n    title: Done\n    status: completed\n    notes: kept\n    archived: 2026-11-01\n  - id: a1\n    title: Twin\n    status: completed\n    archived: 2026-11-01\n');
    write(ctx, DELETED, 'quest: vx\ntodos:\n  - id: a3\n    title: Dropped\n    status: not-started\n    deleted: 2026-11-02\n');
    const plainIds = (rel: string): string[] =>
        ((parseDocument(read(ctx, rel)).toJSON() as { todos: Array<{ id: string }> }).todos).map((t) => t.id);

    const r1 = restoreTodos(ctx, ARCHIVED, ['a2']);
    assert.deepEqual(r1.moved, ['a2']);
    assert.equal(r1.targetFile, abs(ctx, LIVE));
    assert.deepEqual(plainIds(LIVE), ['a1', 'a2']);
    assert.deepEqual(plainIds(ARCHIVED), ['a1']);
    const back = raw(ctx, LIVE, 'a2');
    assert.equal(back.archived, undefined, 'no archive stamp');
    assert.equal(back.notes, 'kept', 'every other field travels');
    assert.equal(back.status, 'completed');

    const r2 = restoreTodos(ctx, DELETED, ['a3']);
    assert.deepEqual(r2.moved, ['a3']);
    assert.equal(raw(ctx, LIVE, 'a3').deleted, undefined);
    assert.deepEqual(plainIds(DELETED), [], 'the emptied file still holds a list');
    assert.match(read(ctx, DELETED), /\ntodos: \[\]\n/);

    const r3 = restoreTodos(ctx, ARCHIVED, ['a1']);
    assert.deepEqual(r3.moved, [], 'the live file holds a1');
    assert.match(r3.skipped[0].reason, /already holds a todo a1/);
    assert.deepEqual(plainIds(ARCHIVED), ['a1'], 'nothing written');

    assert.match(restoreTodos(ctx, LIVE, ['a1']).error ?? '', /Only an archived or deleted todo/);
    assert.match(restoreTodos(ctx, ARCHIVED, ['zz']).skipped[0].reason, /not found/);

    // An emptied list takes a todo again.
    write(ctx, DELETED, 'quest: vx\ntodos: [] # none left\n');
    assert.deepEqual(deleteTodos(ctx, LIVE, ['a1']).moved, ['a1']);
    assert.deepEqual(plainIds(DELETED), ['a1']);
});

test('AIOMTSAPI-AP-7: an empty `resources` list claims nothing and is kept: created, edited around, read back', () => {
    const rel = 'quests/rq/todos.rq.todo.yaml';
    const ctx = workspace();
    fs.mkdirSync(path.dirname(abs(ctx, rel)), { recursive: true });
    write(ctx, rel, 'quest: rq\ntodos:\n');
    const created = createTodo(ctx, rel, { id: 'r1', title: 'Runs without a lease', status: 'not-started', description: 'D', resources: [] }, { syncBlocking: false });
    assert.equal(created.ok, true, created.error);
    assert.deepEqual(created.after?.resources, []);
    assert.match(read(ctx, rel), /\n {4}resources: \[\]\n/, 'written in its place');
    assert.deepEqual(parseProblems(read(ctx, rel)), []);

    const edited = updateTodo(ctx, rel, 'r1', { status: 'in-progress', notes: 'edited' }, { syncBlocking: false });
    assert.equal(edited.ok, true, edited.error);
    assert.deepEqual(raw(ctx, rel, 'r1').resources, [], 'kept on an edit of another field');
    assert.deepEqual(edited.after?.resources, []);
    assert.equal(raw(ctx, rel, 'r1').status, 'in-progress');

    // Set on an existing todo, then removed with null.
    write(ctx, rel, 'quest: rq\ntodos:\n  - id: r2\n    title: T\n    status: not-started\n    description: D\n');
    assert.equal(updateTodo(ctx, rel, 'r2', { resources: [] }, { syncBlocking: false }).ok, true);
    assert.deepEqual(raw(ctx, rel, 'r2').resources, []);
    assert.equal(updateTodo(ctx, rel, 'r2', { resources: null }, { syncBlocking: false }).ok, true);
    assert.equal('resources' in raw(ctx, rel, 'r2'), false, 'null removes it');

    // `item_types: []` (an item with no stored type) is kept too; other empty values still go on an edit.
    write(ctx, rel, 'quest: rq\ntodos:\n  - id: r3\n    item_types: []\n    title: T\n    status: not-started\n    description: D\n    tags: []\n    notes: ""\n');
    const r3 = updateTodo(ctx, rel, 'r3', { title: 'U' }, { syncBlocking: false });
    assert.equal(r3.ok, true, r3.error);
    assert.equal(read(ctx, rel), 'quest: rq\ntodos:\n  - id: r3\n    item_types: []\n    title: U\n    status: not-started\n    description: D\n');
});

test('AIOMTSAPI-AP-8: a group todo\'s leases and ordered are model keys: kept on an edit, set in their place after claim_free', () => {
    const rel = 'quests/gq/todos.gq.todo.yaml';
    const ctx = workspace();
    fs.mkdirSync(path.dirname(abs(ctx, rel)), { recursive: true });
    const text = 'quest: gq\ntodos:\n  - id: g1\n    title: G\n    status: group\n    description: D\n    claim_free: true\n    notes: n\n';
    write(ctx, rel, text);
    assert.equal(updateTodo(ctx, rel, 'g1', { leases: 'whole-group', ordered: true }, { syncBlocking: false }).ok, true);
    assert.equal(
        read(ctx, rel),
        'quest: gq\ntodos:\n  - id: g1\n    title: G\n    status: group\n    description: D\n    claim_free: true\n    leases: whole-group\n    ordered: true\n    notes: n\n',
        'after claim_free, as tom_todo_model orders them',
    );
    const edited = updateTodo(ctx, rel, 'g1', { title: 'H' }, { syncBlocking: false });
    assert.equal(edited.ok, true, edited.error);
    assert.deepEqual([edited.after?.leases, edited.after?.ordered], ['whole-group', true], 'in the item map');
    assert.match(read(ctx, rel), /\n {4}leases: whole-group\n {4}ordered: true\n/);
});
