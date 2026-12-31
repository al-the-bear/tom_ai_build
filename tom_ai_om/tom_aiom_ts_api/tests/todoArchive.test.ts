/**
 * The bulk moves, restore, retired-todo reporting, the blocking helpers and paths through a linked `_ai`
 * (AIOMTSAPI-AR-*, AIOMTSAPI-BH-*, AIOMTSAPI-LN-*), each on a temporary folder.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, PomContext, resolvePomPath } from '../src/context';
import {
    absoluteTodoPath,
    addressKey,
    archiveAllCompleted,
    archiveTodo,
    archiveTodos,
    blockingRefFor,
    completedWrappersOf,
    completionDateOf,
    deleteAllCancelled,
    deleteTodo,
    deleteTodos,
    expectedBlocking,
    liveQuestTodoFiles,
    liveTodoFileName,
    relationsOfText,
    resolveTodoRef,
    restoreTodos,
    sameRefs,
    TodoMoveResult,
    todoScopeOf,
    TodoText,
    TodoWriteResult,
    updateTodo,
} from '../src/todos';

const todo = (id: string, status = 'not-started', extra = ''): string =>
    `  - id: ${id}\n    title: T ${id}\n    status: ${status}\n    description: D ${id}\n${extra}`;
const file = (quest: string, ...todos: string[]): string => `quest: ${quest}\ntodos:\n${todos.join('')}`;

function tempRoot(): string {
    return fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-ar-'));
}

function writeFiles(ai: string, files: Record<string, string>): void {
    for (const [rel, text] of Object.entries(files)) {
        const p = path.join(ai, rel);
        fs.mkdirSync(path.dirname(p), { recursive: true });
        fs.writeFileSync(p, text);
    }
}

function workspace(files: Record<string, string>): PomContext {
    const root = tempRoot();
    writeFiles(path.join(root, '_ai'), files);
    return createPomContext({ tomRoot: root, host: 'h', attentionFolder: root });
}

const own = (q: string) => `quests/${q}/todos.${q}.todo.yaml`;
const archived = (q: string) => `quests/${q}/todos-archived.${q}.todo.yaml`;
const deleted = (q: string) => `quests/${q}/todos-deleted.${q}.todo.yaml`;
const read = (ctx: PomContext, rel: string) => fs.readFileSync(path.join(ctx.aiFolder, rel), 'utf8');
const ids = (ctx: PomContext, rel: string) => TodoText.parse(read(ctx, rel)).entries.map((e) => e.id);
const entry = (ctx: PomContext, rel: string, id: string) => TodoText.parse(read(ctx, rel)).entryFor(id)?.raw ?? null;

test('AIOMTSAPI-AR-1: archiveTodos moves completed todos in one call, with a skip and its reason per id', () => {
    const ctx = workspace({
        [own('qa')]: file('qa',
            todo('a1', 'completed', '    processes:\n      - process: p\n'),
            todo('a2', 'in-progress'),
            todo('a3', 'completed', '    decisions:\n      - summary: S\n        decision: (a)\n'),
            todo('w1', 'completed', '    generated: true\n    comprised_of:\n      - a1\n')),
    });
    const reports: TodoWriteResult[] = [];
    const r = archiveTodos(ctx, own('qa'), ['a1', 'a2', 'a3', 'nope'], { date: '2026-12-30', listener: (x) => reports.push(x) });
    assert.equal(r.ok, true, r.error);
    assert.deepEqual(r.moved, ['a1', 'a3', 'w1'], 'the completed wrapper of a1 goes along');
    assert.deepEqual(r.skipped, [
        { id: 'a2', reason: 'Only completed todos can be archived' },
        { id: 'nope', reason: 'Todo not found in source file' },
    ]);
    assert.deepEqual(ids(ctx, own('qa')), ['a2']);
    assert.deepEqual(ids(ctx, archived('qa')), ['a1', 'a3', 'w1']);
    assert.equal(entry(ctx, archived('qa'), 'a1')?.archived, '2026-12-30');
    assert.equal(r.targetFile, path.join(ctx.aiFolder, archived('qa')));
    assert.deepEqual(entry(ctx, archived('qa'), 'a3')?.decisions, [{ summary: 'S', decision: '(a)' }], 'its decisions go along');
    assert.equal(fs.existsSync(path.join(ctx.aiFolder, 'quests/qa/decisions.qa.md')), false, 'no decisions journal');
    assert.deepEqual(r.retired.map((t) => [t.quest, t.id, t.kind, t.processes.length]), [
        ['qa', 'a1', 'archived', 1], ['qa', 'a3', 'archived', 0], ['qa', 'w1', 'archived', 0],
    ]);
    assert.equal(reports.length, 1, 'one report for the whole move');
    assert.deepEqual(r.files.map((f) => path.basename(f.path)), ['todos-archived.qa.todo.yaml', 'todos.qa.todo.yaml']);
});

test('AIOMTSAPI-AR-2: anyStatus, last_answer dropped and an undated completion dated; a re-run replaces in place', () => {
    const ctx = workspace({
        [own('qa')]: file('qa',
            todo('a1', 'in-progress'),
            todo('a2', 'completed', '    updated: 2026-11-07\n    last_answer: done\n'),
            todo('a3', 'completed')),
        [archived('qa')]: file('qa', todo('a3', 'completed', '    archived: 2026-01-01\n')),
    });
    const r = archiveTodos(ctx, own('qa'), ['a1', 'a2', 'a3'], { anyStatus: true, dropLastAnswer: true, dateCompleted: true, date: '2026-12-30' });
    assert.equal(r.ok, true, r.error);
    assert.deepEqual(r.moved, ['a1', 'a2', 'a3']);
    assert.deepEqual(r.replaced, ['a3'], 'the copy an interrupted move left is replaced');
    assert.deepEqual(ids(ctx, archived('qa')), ['a3', 'a1', 'a2']);
    assert.equal(entry(ctx, archived('qa'), 'a2')?.last_answer, undefined);
    assert.equal(entry(ctx, archived('qa'), 'a2')?.completed_date, '2026-11-07', 'its updated date');
    assert.equal(entry(ctx, archived('qa'), 'a3')?.completed_date, '2026-12-30', 'else the move date');
    assert.equal(entry(ctx, archived('qa'), 'a1')?.completed_date, undefined, 'only a completed todo is dated');
});

test('AIOMTSAPI-AR-3: deleteTodos, archiveAllCompleted and deleteAllCancelled', () => {
    const ctx = workspace({
        [own('qa')]: file('qa', todo('a1', 'completed'), todo('a2', 'cancelled'), todo('a3'), todo('a4', 'cancelled')),
    });
    const del = deleteTodos(ctx, own('qa'), ['a1', 'a3']);
    assert.deepEqual(del.moved, ['a3']);
    assert.deepEqual(del.skipped, [{ id: 'a1', reason: 'Completed todos can only be archived, not deleted' }]);
    assert.deepEqual(del.retired.map((t) => t.kind), ['deleted']);
    const all = deleteAllCancelled(ctx, own('qa'));
    assert.deepEqual(all.moved, ['a2', 'a4']);
    assert.deepEqual(all.skipped, [], 'a bulk move skips nothing it was not asked for');
    const arch = archiveAllCompleted(ctx, own('qa'));
    assert.deepEqual(arch.moved, ['a1']);
    assert.deepEqual(ids(ctx, own('qa')), []);
    assert.deepEqual(ids(ctx, deleted('qa')), ['a3', 'a2', 'a4']);
    const none = archiveAllCompleted(ctx, own('qa'));
    assert.equal(none.ok, true);
    assert.deepEqual(none.moved, []);
    assert.deepEqual(none.files, [], 'nothing moved, nothing written');
});

test('AIOMTSAPI-AR-4: a sibling or a missing source refuses the whole move; a suggestion retires nothing', () => {
    const ctx = workspace({
        [archived('qa')]: file('qa', todo('a1', 'completed')),
        'quests/qa/todos-suggested.qa.todo.yaml': file('qa', todo('s1', 'cancelled')),
    });
    const r = archiveTodos(ctx, archived('qa'), ['a1']);
    assert.equal(r.ok, false);
    assert.equal(r.targetFile, '');
    assert.deepEqual(r.skipped, [{ id: 'a1', reason: 'Source file is already an archived/deleted todo file' }]);
    assert.equal(deleteTodos(ctx, own('qx'), ['x']).code, 'notFound');
    const s = deleteTodos(ctx, 'quests/qa/todos-suggested.qa.todo.yaml', ['s1']);
    assert.deepEqual(s.moved, ['s1']);
    assert.deepEqual(s.retired, [], 'a suggestion was never in the live corpus');
});

test('AIOMTSAPI-AR-5: the single archive and delete report the todo that retired', () => {
    const ctx = workspace({
        [own('qa')]: file('qa', todo('a1', 'completed'), todo('a2'), '  - id: p1\n    ref: qb/b1\n'),
    });
    const a = archiveTodo(ctx, own('qa'), 'a1');
    assert.deepEqual(a.retired, [{ quest: 'qa', id: 'a1', processes: [], kind: 'archived' }]);
    const d = deleteTodo(ctx, own('qa'), 'p1');
    assert.equal(d.ok, true, d.error);
    assert.deepEqual(d.retired, [{ quest: 'qa', id: 'p1', processes: [], kind: 'deleted', ref: 'qb/b1' }]);
    assert.equal(archiveTodo(ctx, own('qa'), 'a2').code, 'refused', 'only a completed todo is archived');
    assert.equal(archiveTodo(ctx, own('qa'), 'a2', { anyStatus: true }).ok, true, 'unless any status moves');
});

test('AIOMTSAPI-AR-6: restoreTodos puts todos back into their live file, the stamp removed, blocking synced', () => {
    const ctx = workspace({
        [own('qa')]: file('qa', todo('a1'), todo('a9')),
        [archived('qa')]: file('qa',
            todo('a2', 'completed', '    blocked_by:\n      - a1\n    archived: 2026-12-01\n'),
            todo('a9', 'completed', '    archived: 2026-12-01\n')),
        [deleted('qb')]: file('qb', todo('b1', 'cancelled', '    deleted: 2026-12-02\n')),
        'quests/qa/topic.qa.todo.yaml': file('qa', todo('a3')),
        [archived('qa').replace('todos-archived', 'topic-archived')]: file('qa', todo('a3', 'completed', '    archived: 2026-12-01\n')),
    });
    const reports: TodoWriteResult[] = [];
    const r = restoreTodos(ctx, archived('qa'), ['a2', 'a9', 'zz'], { date: '2026-12-30', listener: (x) => reports.push(x) });
    assert.equal(r.ok, true, r.error);
    assert.deepEqual(r.moved, ['a2']);
    assert.deepEqual(r.skipped.map((s) => s.id), ['a9', 'zz']);
    assert.match(r.skipped[0].reason, /already holds a todo a9/);
    assert.equal(r.skipped[1].reason, 'Todo not found in the archived / deleted file');
    assert.deepEqual(ids(ctx, own('qa')), ['a1', 'a9', 'a2']);
    assert.equal(entry(ctx, own('qa'), 'a2')?.archived, undefined, 'the stamp is removed');
    assert.deepEqual(ids(ctx, archived('qa')), ['a9']);
    assert.deepEqual(entry(ctx, own('qa'), 'a1')?.blocking, ['a2'], 'blocking is synced');
    assert.equal(reports.length, 1);

    // A live file that does not exist is created; an id live in another file of the quest is refused.
    const b = restoreTodos(ctx, deleted('qb'), ['b1']);
    assert.deepEqual(b.moved, ['b1']);
    assert.deepEqual(ids(ctx, own('qb')), ['b1']);
    assert.ok(read(ctx, own('qb')).startsWith('quest: qb\n'));
    const t = restoreTodos(ctx, archived('qa').replace('todos-archived', 'topic-archived'), ['a3']);
    assert.deepEqual(t.moved, [], 'a3 is live in topic.qa.todo.yaml');
    const live = restoreTodos(ctx, own('qa'), ['a1']);
    assert.equal(live.ok, false);
    assert.equal(live.error, 'Only an archived or deleted todo can be restored');
});

test('AIOMTSAPI-AR-7: the move helpers', () => {
    assert.equal(liveTodoFileName('/a/todos-archived.q.todo.yaml'), '/a/todos.q.todo.yaml');
    assert.equal(liveTodoFileName('/a/topic-deleted.q.todo.yaml'), '/a/topic.q.todo.yaml');
    assert.equal(completionDateOf('2026-11-07T10:00:00Z', '2026-12-30'), '2026-11-07');
    assert.equal(completionDateOf('2026-02-30', '2026-12-30'), '2026-12-30', 'no such day');
    assert.equal(completionDateOf(undefined, '2026-12-30'), '2026-12-30');
    const text = file('q', todo('m1', 'completed'), todo('m2'),
        todo('w1', 'completed', '    generated: true\n    comprised_of:\n      - m1\n'),
        todo('w2', 'completed', '    generated: true\n    comprised_of:\n      - m2\n'),
        todo('w3', 'completed', '    comprised_of:\n      - m1\n'));
    assert.deepEqual(completedWrappersOf(text, ['m1', 'm2'], false), ['w1'], 'a wrapper of a member that stays, and a hand-made group, stay');
    assert.deepEqual(completedWrappersOf(text, ['m1', 'm2'], true), ['w1', 'w2']);
    assert.deepEqual(completedWrappersOf('not: [yaml', ['m1'], false), []);
});

test('AIOMTSAPI-BH-1: the blocking helpers', () => {
    const ctx = workspace({});
    const qa = todoScopeOf(ctx, own('qa'));
    assert.deepEqual(qa, { scopeKey: 'quest:qa', quest: 'qa' });
    assert.equal(todoScopeOf(ctx, 'quests/qa/history/h/x.todo.yaml').quest, null, 'below the quest folder: a file scope');
    assert.deepEqual(resolveTodoRef('qb/b1', qa), { scopeKey: 'quest:qb', id: 'b1' });
    assert.equal(resolveTodoRef('a/b/c', qa), null);
    assert.equal(addressKey({ scopeKey: 'quest:qa', id: 'a1' }), 'quest:qa\u0000a1');
    assert.equal(blockingRefFor({ scopeKey: 'quest:qa', quest: 'qa', id: 'a2' }, 'quest:qa'), 'a2');
    assert.equal(blockingRefFor({ scopeKey: 'quest:qa', quest: 'qa', id: 'a2' }, 'quest:qb'), 'qa/a2');
    assert.equal(blockingRefFor({ scopeKey: 'file:/x', quest: null, id: 'f1' }, 'quest:qb'), null);
    assert.equal(sameRefs(['a', 'b', 'a'], ['b', 'a']), true);
    assert.equal(sameRefs(['a'], ['a', 'b']), false);
    const records = relationsOfText(ctx, own('qb'), file('qb', todo('b1', 'not-started', '    blocked_by:\n      - qa/a1\n')));
    assert.deepEqual(expectedBlocking({ scopeKey: 'quest:qa', id: 'a1' }, records), ['qb/b1']);
    assert.deepEqual(liveQuestTodoFiles(ctx), []);
});

test('AIOMTSAPI-LN-1: paths through a linked _ai are scoped and synced as the real ones', () => {
    // The shared clone and a workspace whose `_ai` links onto it (as every workspace folder of the fleet).
    const shared = tempRoot();
    writeFiles(path.join(shared, '_ai'), {
        [own('qa')]: file('qa', todo('a1'), todo('a2')),
        [own('qb')]: file('qb', todo('b1')),
    });
    const ws = tempRoot();
    fs.symlinkSync(path.join(shared, '_ai'), path.join(ws, '_ai'), 'dir');
    const ctx = createPomContext({ tomRoot: ws, host: 'h', attentionFolder: ws });
    const throughLink = path.join(ws, '_ai', own('qa'));
    const real = fs.realpathSync(path.join(shared, '_ai', own('qa')));

    assert.equal(resolvePomPath(ctx, throughLink), real);
    assert.equal(absoluteTodoPath(ctx, throughLink), real);
    assert.deepEqual(todoScopeOf(ctx, throughLink), { scopeKey: 'quest:qa', quest: 'qa' }, 'scoped to its quest');
    assert.equal(resolvePomPath(ctx, path.join(ws, '_ai', 'quests', 'qa', 'new-archived.qa.todo.yaml')),
        path.join(path.dirname(real), 'new-archived.qa.todo.yaml'), 'a file not there yet, below its real folder');

    const r = updateTodo(ctx, throughLink, 'a2', { blocked_by: ['a1', 'qb/b1'] });
    assert.equal(r.ok, true, r.error);
    assert.deepEqual(entry(ctx, own('qa'), 'a1')?.blocking, ['a2'], 'a bare id: the same quest, not a file scope');
    assert.deepEqual(entry(ctx, own('qb'), 'b1')?.blocking, ['qa/a2']);
    assert.ok(r.files.every((f) => f.path.startsWith(ctx.aiFolder)), 'reported at their real paths');

    const moved: TodoMoveResult = archiveTodos(ctx, throughLink, ['a2'], { anyStatus: true });
    assert.equal(moved.ok, true, moved.error);
    assert.equal(entry(ctx, own('qa'), 'a1')?.blocking, undefined, 'an archived blocker no longer blocks');
    assert.equal(entry(ctx, own('qb'), 'b1')?.blocking, undefined);
});

test('AIOMTSAPI-BH-2: a blocked_by naming a reference entry blocks its record; the reference entry keeps no blocking', () => {
    const ctx = workspace({
        [own('b')]: file('b', todo('p1', 'not-started')),
        [own('a')]: file('a',
            '  - id: p1\n    ref: b/p1\n    blocking:\n      - x1\n',
            todo('x1', 'not-started', '    blocked_by:\n      - p1\n')),
    });
    // Any write of a's file syncs the relations it names.
    const r = updateTodo(ctx, own('a'), 'x1', { title: 'T x1, renamed' });
    assert.equal(r.ok, true, r.error);
    assert.deepEqual(entry(ctx, own('b'), 'p1')?.blocking, ['a/x1'], 'the record is blocked from quest a');
    const pointer = entry(ctx, own('a'), 'p1');
    assert.deepEqual(Object.keys(pointer ?? {}), ['id', 'ref'], 'a reference entry has exactly id and ref');
});
