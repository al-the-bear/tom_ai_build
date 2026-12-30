import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, PomContext } from '../src/context';
import {
    addDecision,
    addGroupMember,
    answerDecision,
    BlockingCache,
    createTodo,
    deleteTodo,
    moveTodo,
    removeGroupMember,
    renameTodo,
    renameTodoPrefix,
    stampReminder,
    syncBlockingAfterWrite,
    TodoText,
    todoIdPrefix,
    TodoWriteResult,
    transferTodos,
    updateTodo,
} from '../src/todos';

const todo = (id: string, extra = ''): string =>
    `  - id: ${id}\n    title: T ${id}\n    status: not-started\n    description: D ${id}\n${extra}`;
const file = (quest: string, ...todos: string[]): string => `quest: ${quest}\ntodos:\n${todos.join('')}`;

function workspace(files: Record<string, string>): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-ops-'));
    for (const [rel, text] of Object.entries(files)) {
        const p = path.join(root, '_ai', rel);
        fs.mkdirSync(path.dirname(p), { recursive: true });
        fs.writeFileSync(p, text);
    }
    return createPomContext({ tomRoot: root, host: 'h', attentionFolder: root });
}

const own = (q: string) => `quests/${q}/todos.${q}.todo.yaml`;
const read = (ctx: PomContext, rel: string) => fs.readFileSync(path.join(ctx.aiFolder, rel), 'utf8');
const entry = (ctx: PomContext, rel: string, id: string) => TodoText.parse(read(ctx, rel)).entryFor(id)?.raw ?? null;

test('AIOMTSAPI-BL-1: blocking follows blocked_by across quests after every write, with a stat cache', () => {
    const ctx = workspace({
        [own('qa')]: file('qa', todo('a1'), todo('a2')),
        [own('qb')]: file('qb', todo('b1')),
        'quests/qa/todos-suggested.qa.todo.yaml': file('qa', todo('s1', '    blocked_by:\n      - a1\n')),
    });
    const results: TodoWriteResult[] = [];
    const r = updateTodo(ctx, own('qa'), 'a2', { blocked_by: ['a1', 'qb/b1'] }, { listener: (x) => results.push(x) });
    assert.equal(r.ok, true, r.error);
    assert.deepEqual(entry(ctx, own('qa'), 'a1')?.blocking, ['a2'], 'a bare id in the same quest');
    assert.deepEqual(entry(ctx, own('qb'), 'b1')?.blocking, ['qa/a2'], '<quest>/<id> from another quest');
    assert.equal(r.blocking?.length, 2);
    assert.deepEqual(r.files.map((f) => path.basename(f.path)).sort(), ['todos.qa.todo.yaml', 'todos.qb.todo.yaml']);
    assert.equal(results.length, 1, 'one report with every file it changed');
    // A new key goes after its nearest predecessor in the model's field order (status), as tom_todo_model places it.
    assert.ok(read(ctx, own('qa')).includes('    status: not-started\n    blocked_by:\n      - a1\n      - qb/b1\n    description: D a2\n'));
    // A new blocking goes right after blocked_by, else last (the extension's place).
    assert.ok(read(ctx, own('qa')).includes('  - id: a1\n    title: T a1\n    status: not-started\n    description: D a1\n    blocking:\n      - a2\n'));

    // The suggested todo naming a1 is no live todo: a1's blocking holds only a2.
    assert.deepEqual(entry(ctx, own('qa'), 'a1')?.blocking, ['a2']);

    const back = updateTodo(ctx, own('qa'), 'a2', { blocked_by: null });
    assert.equal(back.ok, true);
    assert.equal(entry(ctx, own('qa'), 'a1')?.blocking, undefined, 'an empty blocking is removed');
    assert.equal(entry(ctx, own('qb'), 'b1')?.blocking, undefined);

    const cache = new BlockingCache();
    const text = read(ctx, own('qa'));
    assert.deepEqual(syncBlockingAfterWrite(ctx, path.join(ctx.aiFolder, own('qa')), text, text, cache), []);
    assert.ok(cache.size >= 2, 'the live files are cached');
});

test('AIOMTSAPI-BL-2: a deleted todo no longer blocks; the sync off leaves blocking alone', () => {
    const ctx = workspace({ [own('qa')]: file('qa', todo('a1', '    blocking:\n      - a2\n'), todo('a2', '    blocked_by:\n      - a1\n')) });
    const r = deleteTodo(ctx, own('qa'), 'a2', { now: new Date('2026-12-30T00:00:00Z') });
    assert.equal(r.ok, true, r.error);
    assert.equal(entry(ctx, own('qa'), 'a1')?.blocking, undefined);
    const off = updateTodo(ctx, own('qa'), 'a1', { blocked_by: ['zz'] }, { syncBlocking: false });
    assert.equal(off.blocking?.length ?? 0, 0);
});

test('AIOMTSAPI-MV-1: move between files of a quest keeps the todo\'s text; refusals write nothing', () => {
    const block = '  - id: m1  # a comment\n    title: Moved\n    status: not-started\n    description: |-\n      Kept\n      as written.\n';
    const ctx = workspace({ [own('qa')]: file('qa', block, todo('m2')), 'quests/qa/topic.todo.yaml': file('qa', todo('t1')) });
    const r = moveTodo(ctx, 'qa', 'm1', 'quests/qa/topic.todo.yaml');
    assert.equal(r.ok, true, r.error);
    assert.ok(read(ctx, 'quests/qa/topic.todo.yaml').endsWith(block));
    assert.equal(entry(ctx, own('qa'), 'm1'), null);
    assert.equal(moveTodo(ctx, 'qa', 'm1', 'quests/qa/topic.todo.yaml').code, 'refused', 'already there');
    assert.equal(moveTodo(ctx, 'qa', 'gone', 'quests/qa/topic.todo.yaml').code, 'notFound');
    assert.equal(moveTodo(ctx, 'qa', 'm2', own('qa')).code, 'refused', 'the target is the source');
    assert.equal(moveTodo(ctx, 'qa', 'm2', 'quests/qb/todos.qb.todo.yaml').code, 'refused', 'another quest');
});

test('AIOMTSAPI-TR-1: a transfer takes group members along, notes the origin, and relinks both ways', () => {
    const ctx = workspace({
        [own('qa')]: file(
            'qa',
            todo('g1', '    comprised_of:\n      - m1\n      - qa/m2\n'),
            todo('m1', '    blocked_by:\n      - stay1\n'),
            todo('m2'),
            todo('stay1', '    blocked_by:\n      - m1\n'),
        ),
        [own('qb')]: file('qb', todo('b1', '    blocked_by:\n      - qa/m2\n')),
        [own('qc')]: file('qc', todo('c1', '    blocked_by:\n      - qa/m1\n'), '  - id: p1\n    ref: qa/m2\n'),
    });
    const r = transferTodos(ctx, { fromQuest: 'qa', ids: ['g1', 'nope'], toQuest: 'qb' });
    assert.equal(r.ok, true, r.error);
    assert.deepEqual(r.moved, ['g1', 'm1', 'm2']);
    assert.deepEqual(r.withMembers, ['m1', 'm2']);
    assert.deepEqual(r.skipped.map((s) => s.id), ['nope']);
    assert.ok(String(entry(ctx, own('qb'), 'm1')?.notes).includes('[moved from quest: qa]'));
    assert.deepEqual(entry(ctx, own('qb'), 'm1')?.blocked_by, ['qa/stay1'], 'a moved todo names the one that stayed');
    assert.deepEqual(entry(ctx, own('qb'), 'g1')?.comprised_of, ['m1', 'm2'], 'members moved along keep bare ids');
    assert.deepEqual(entry(ctx, own('qa'), 'stay1')?.blocked_by, ['qb/m1'], 'the one that stayed names it in qb');
    assert.deepEqual(entry(ctx, own('qb'), 'b1')?.blocked_by, ['qa/m2'], 'qb own todos are not rewritten');
    assert.deepEqual(entry(ctx, own('qc'), 'c1')?.blocked_by, ['qb/m1'], 'another quest follows');
    assert.equal(entry(ctx, own('qc'), 'p1')?.ref, 'qb/m2', 'a reference entry follows its record');
    assert.ok(r.relinked >= 4);
    assert.equal(entry(ctx, own('qa'), 'g1'), null);

    const same = transferTodos(ctx, { fromQuest: 'qb', ids: ['b1'], toQuest: 'qb' });
    assert.equal(same.ok, false);
    assert.match(same.skipped[0].reason, /already in/);

    const ws = transferTodos(ctx, { fromQuest: 'qb', ids: ['b1'], toFile: path.join(ctx.tomRoot, 'ws', 'workspace.todo.yaml') });
    assert.equal(ws.ok, true, ws.error);
    assert.ok(fs.readFileSync(path.join(ctx.tomRoot, 'ws', 'workspace.todo.yaml'), 'utf8').includes('id: b1'));
});

test('AIOMTSAPI-RN-1: a rename notes the old id, the references follow, a committed id keeps a stub', () => {
    const ctx = workspace({
        [own('qa')]: file('qa', todo('old1', '    notes: Before.\n'), todo('x1', '    blocked_by:\n      - old1\n    on_done:\n      todos:\n        - old1\n')),
        [own('qb')]: file('qb', todo('b1', '    dependencies:\n      - qa/old1\n    filed_by:\n      quest: qa\n      todo: old1\n'), '  - id: old1\n    ref: qa/old1\n'),
    });
    assert.equal(renameTodo(ctx, 'qa', 'old1', 'Bad Id').code, 'idInvalid');
    assert.equal(renameTodo(ctx, 'qa', 'old1', 'x1').code, 'idTaken');
    const r = renameTodo(ctx, 'qa', 'old1', 'new1', { committedIds: ['old1'], date: '2026-12-30' });
    assert.equal(r.ok, true, r.error);
    const renamed = entry(ctx, own('qa'), 'new1')!;
    assert.equal(renamed.notes, 'Before.\n[renamed from old1]');
    assert.equal(renamed.updated, '2026-12-30');
    assert.deepEqual(entry(ctx, own('qa'), 'x1')?.blocked_by, ['new1']);
    assert.deepEqual((entry(ctx, own('qa'), 'x1')?.on_done as { todos: string[] }).todos, ['new1']);
    assert.deepEqual(entry(ctx, own('qb'), 'b1')?.dependencies, ['qa/new1']);
    assert.equal((entry(ctx, own('qb'), 'b1')?.filed_by as { todo: string }).todo, 'new1');
    assert.equal(entry(ctx, own('qb'), 'new1')?.ref, 'qa/new1', 'the reference entry takes the new id');
    assert.equal(r.references, 5);
    assert.equal(path.basename(r.stubFile ?? ''), 'todos-deleted.qa.todo.yaml');
    const stub = entry(ctx, 'quests/qa/todos-deleted.qa.todo.yaml', 'old1')!;
    assert.equal(stub.status, 'cancelled');
    assert.equal(stub.title, 'old1: renamed to new1');
    assert.equal(stub.deleted, '2026-12-30');
    assert.deepEqual(entry(ctx, own('qa'), 'new1')?.blocking, ['x1'], 'blocking follows by the sync');

    const uncommitted = renameTodo(ctx, 'qa', 'x1', 'x2');
    assert.equal(uncommitted.stubFile, null, 'an id never committed needs no stub');
});

test('AIOMTSAPI-RN-2: a prefix rename renames the live group, keeps archived ones, names the documents', () => {
    const ctx = workspace({
        [own('qa')]: file('qa', todo('ww1_akfd-a'), todo('ww2_akfd-b', '    blocked_by:\n      - ww1_akfd-a\n'), todo('other1')),
        'quests/qa/todos-archived.qa.todo.yaml': file('qa', todo('ww0_akfd-old')),
        'quests/qa/notes.qa.md': 'See ww1 and ww2 here.\n',
    });
    assert.equal(todoIdPrefix('001_cleanup2_akki-x'), '001_cleanup');
    assert.equal(todoIdPrefix('ww3_akfd-x'), 'ww');
    assert.equal(todoIdPrefix('noid'), null);
    assert.equal(renameTodoPrefix(ctx, 'qa', 'ww', 'w9').code, 'refused', 'a digit after the prefix');
    assert.equal(renameTodoPrefix(ctx, 'qa', 'zz', 'yy').code, 'notFound');
    const r = renameTodoPrefix(ctx, 'qa', 'ww', 'xx', { committedIds: ['ww1_akfd-a'], date: '2026-12-30' });
    assert.equal(r.ok, true, r.error);
    assert.deepEqual(r.renames, [
        { from: 'ww1_akfd-a', to: 'xx1_akfd-a' },
        { from: 'ww2_akfd-b', to: 'xx2_akfd-b' },
    ]);
    assert.equal(r.stubs, 1);
    assert.equal(r.keptArchived, 1);
    assert.deepEqual(r.documents, [{ file: 'notes.qa.md', count: 2 }]);
    assert.deepEqual(entry(ctx, own('qa'), 'xx2_akfd-b')?.blocked_by, ['xx1_akfd-a']);
    assert.ok(entry(ctx, 'quests/qa/todos-archived.qa.todo.yaml', 'ww0_akfd-old') !== null);
});

test('AIOMTSAPI-GR-1: group membership, decisions, reminder stamps and filed_by', () => {
    const ctx = workspace({
        [own('qa')]: file(
            'qa',
            '  - id: g1\n    title: G\n    status: group\n    description: d\n    comprised_of:\n      - m1\n    phases:\n      - - m1\n',
            todo('m1', '    due: 2026-12-31\n    reminders:\n      - at: 2026-12-30T09:00+01:00\n    remind:\n      rule: daily\n'),
        ),
    });
    assert.equal(addGroupMember(ctx, own('qa'), 'g1', 'qb/x1', { at: 0 }).ok, true);
    assert.deepEqual(entry(ctx, own('qa'), 'g1')?.comprised_of, ['qb/x1', 'm1']);
    assert.equal(addGroupMember(ctx, own('qa'), 'g1', 'm1').code, 'refused');
    assert.equal(removeGroupMember(ctx, own('qa'), 'g1', 'm1').ok, true);
    assert.deepEqual(entry(ctx, own('qa'), 'g1')?.comprised_of, ['qb/x1']);
    assert.equal(entry(ctx, own('qa'), 'g1')?.phases, undefined, 'an emptied phase goes');

    assert.equal(addDecision(ctx, own('qa'), 'm1', { summary: 'Which', decision_needed: '(a) or (b)' }).ok, true);
    assert.equal(entry(ctx, own('qa'), 'm1')?.status, 'decision-needed');
    assert.equal(answerDecision(ctx, own('qa'), 'm1', 0, '(a)').ok, true);
    const decided = entry(ctx, own('qa'), 'm1')!;
    assert.equal((decided.decisions as Array<{ decision: string }>)[0].decision, '(a)');
    assert.equal(decided.status, 'decision-needed', 'an answer never changes the status');
    assert.equal(answerDecision(ctx, own('qa'), 'm1', 3, 'x').code, 'refused');

    assert.equal(
        stampReminder(ctx, own('qa'), 'm1', {
            dueReminded: '2026-12-30T08:00+01:00',
            reminder: { index: 0, acknowledged: '2026-12-30T09:00+01:00' },
            remind: { nextRemind: '2026-12-31T00:00+01:00' },
        }).ok,
        true,
    );
    const stamped = entry(ctx, own('qa'), 'm1')!;
    assert.equal(stamped.due_reminded, '2026-12-30T08:00+01:00');
    assert.equal((stamped.reminders as Array<{ acknowledged: string }>)[0].acknowledged, '2026-12-30T09:00+01:00');
    assert.equal(stamped.next_remind, '2026-12-31T00:00+01:00');
    assert.equal(stamped.remind_count, 1);

    const filed = createTodo(ctx, own('qa'), { id: 'f1', title: 'F', status: 'not-started', description: 'd' }, {
        filedBy: { quest: 'qa', run: 'r1', session: 'default', at: '2026-12-30T10:00+01:00' },
    });
    assert.equal(filed.ok, true, filed.error);
    assert.deepEqual(entry(ctx, own('qa'), 'f1')?.filed_by, {
        quest: 'qa',
        run: 'r1',
        session: 'default',
        at: '2026-12-30T10:00+01:00',
    });
});
