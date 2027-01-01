/**
 * Addressing a todo from a quest (`qualifiedTodoAddress`, `findQuestTodo`, `resolveQuestTodo`, `updateQuestTodo`) and
 * the `blocking` sync following reference entries (`recordAddress`, `expectedBlocking`, `syncBlockingAfterWrite`).
 *
 *   TADR-1 `<quest>/<id>` of another quest is an address there; an own id, the own quest qualified, a bare id and a
 *          deeper path are none
 *   TADR-2 find: an own id, `<quest>/<id>` of another quest read in that quest, an archived todo found after the live
 *          ones, a reference entry answered as the entry (not followed); nothing for an unknown id
 *   TADR-3 resolve: a reference entry followed to its record across quests, through a chain; a `<quest>/<id>` of a
 *          reference entry in another quest followed; a broken and a looping reference resolve to nothing
 *   TADR-4 update: `<quest>/<id>` writes the todo in its own quest's file; a reference entry's update lands on its
 *          record and the entry keeps only `id` and `ref`; an unknown id and a broken reference are refused
 *          `notFound`, nothing written
 *   TADR-5 the rules: recordAddress follows a reference entry to its record (a plain todo is itself); expectedBlocking
 *          counts a `blocked_by` naming the reference entry for the record, and gives the entry nothing
 *   TADR-6 the sync: a `blocked_by` naming a reference entry puts the `blocking` on its record; a stray `blocking` on
 *          the entry goes when the sync touches it; the `blocked_by` removed removes the record's entry again
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import { parse } from 'yaml';

import { createPomContext, PomContext } from '../src/context';
import {
    expectedBlocking,
    findQuestTodo,
    qualifiedTodoAddress,
    recordAddress,
    resolveQuestTodo,
    syncBlockingAfterWrite,
    TodoRelation,
    updateQuestTodo,
} from '../src/todos';

const todo = (id: string, extra = ''): string => `  - id: ${id}\n    title: ${id}\n    status: not-started\n    description: Do ${id}.\n${extra}`;
const pointer = (id: string, ref: string): string => `  - id: ${id}\n    ref: ${ref}\n`;

/** A root with quests qa and qb (and their files, `<quest>/<file>` → its todos). */
function workspace(files: Record<string, string>): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-address-'));
    for (const [rel, todos] of Object.entries(files)) {
        const file = path.join(root, '_ai', 'quests', rel);
        fs.mkdirSync(path.dirname(file), { recursive: true });
        fs.writeFileSync(file, `todos:\n${todos}`);
    }
    return createPomContext({ tomRoot: root, host: 'h', attentionFolder: root });
}

const fileOf = (ctx: PomContext, rel: string): string => path.join(ctx.aiFolder, 'quests', rel);
const read = (ctx: PomContext, rel: string): string => fs.readFileSync(fileOf(ctx, rel), 'utf8');
const todoIn = (ctx: PomContext, rel: string, id: string): Record<string, unknown> =>
    (parse(read(ctx, rel)) as { todos: Record<string, unknown>[] }).todos.find((t) => t.id === id)!;

const corpus = (): PomContext => workspace({
    'qa/todos.qa.todo.yaml': todo('a1') + pointer('p1', 'qb/b1') + pointer('p2', 'qa/p3') + pointer('p3', 'qb/b1') + pointer('gone', 'qb/nothing') + pointer('l1', 'qa/l2') + pointer('l2', 'qa/l1'),
    'qa/todos-archived.qa.todo.yaml': todo('old1'),
    'qb/todos.qb.todo.yaml': todo('b1') + todo('b2') + pointer('pb', 'qb/b2'),
});

test('TADR-1: a qualified id of another quest', () => {
    assert.deepEqual(qualifiedTodoAddress('qa', 'qb/b1'), { quest: 'qb', id: 'b1' });
    assert.equal(qualifiedTodoAddress('qa', 'a1'), null, 'an own id');
    assert.equal(qualifiedTodoAddress('qa', 'qa/a1'), null, 'the own quest qualified');
    assert.equal(qualifiedTodoAddress('qa', 'qb/'), null);
    assert.equal(qualifiedTodoAddress('qa', '/b1'), null);
    assert.equal(qualifiedTodoAddress('qa', 'qb/x/y'), null, 'a deeper path');
});

test('TADR-2: find', () => {
    const ctx = corpus();
    const own = findQuestTodo(ctx, 'qa', 'a1');
    assert.deepEqual([own?.quest, own?.hit.entry.id, path.basename(own!.hit.file.path)], ['qa', 'a1', 'todos.qa.todo.yaml']);
    const other = findQuestTodo(ctx, 'qa', 'qb/b2');
    assert.deepEqual([other?.quest, other?.hit.entry.id, path.basename(other!.hit.file.path)], ['qb', 'b2', 'todos.qb.todo.yaml']);
    assert.equal(path.basename(findQuestTodo(ctx, 'qa', 'old1')!.hit.file.path), 'todos-archived.qa.todo.yaml', 'an archived todo is found');
    const entry = findQuestTodo(ctx, 'qa', 'p1');
    assert.deepEqual([entry?.quest, entry?.hit.entry.id, entry?.hit.entry.ref], ['qa', 'p1', 'qb/b1'], 'the reference entry itself');
    assert.equal(findQuestTodo(ctx, 'qa', 'nothing'), null);
    assert.equal(findQuestTodo(ctx, 'qa', 'qb/nothing'), null);
});

test('TADR-3: resolve', () => {
    const ctx = corpus();
    const at = (id: string): [string, string] | null => {
        const r = resolveQuestTodo(ctx, 'qa', id);
        return r === null ? null : [r.quest, r.hit.entry.id];
    };
    assert.deepEqual(at('a1'), ['qa', 'a1'], 'a plain todo is itself');
    assert.deepEqual(at('p1'), ['qb', 'b1'], 'across quests');
    assert.deepEqual(at('p2'), ['qb', 'b1'], 'through a chain');
    assert.deepEqual(at('qb/pb'), ['qb', 'b2'], 'a qualified reference entry of another quest, followed there');
    assert.equal(at('gone'), null, 'a reference that names nothing');
    assert.equal(at('l1'), null, 'a loop');
    assert.equal(at('nothing'), null);
});

test('TADR-4: update', () => {
    const ctx = corpus();
    const qualified = updateQuestTodo(ctx, 'qa', 'qb/b2', { status: 'completed' });
    assert.equal(qualified.ok, true, qualified.error ?? '');
    assert.equal(todoIn(ctx, 'qb/todos.qb.todo.yaml', 'b2').status, 'completed', 'written in its own quest');

    const viaPointer = updateQuestTodo(ctx, 'qa', 'p1', { notes: 'through the reference' });
    assert.equal(viaPointer.ok, true, viaPointer.error ?? '');
    assert.equal(todoIn(ctx, 'qb/todos.qb.todo.yaml', 'b1').notes, 'through the reference', 'the record written');
    assert.deepEqual(Object.keys(todoIn(ctx, 'qa/todos.qa.todo.yaml', 'p1')), ['id', 'ref'], 'the entry keeps only id and ref');

    const before = read(ctx, 'qa/todos.qa.todo.yaml');
    const missing = updateQuestTodo(ctx, 'qa', 'nothing', { status: 'completed' });
    assert.deepEqual([missing.ok, missing.code], [false, 'notFound']);
    const broken = updateQuestTodo(ctx, 'qa', 'gone', { status: 'completed' });
    assert.deepEqual([broken.ok, broken.code], [false, 'notFound']);
    assert.match(broken.error ?? '', /does not resolve/);
    assert.equal(read(ctx, 'qa/todos.qa.todo.yaml'), before, 'nothing written');
});

const rel = (scopeKey: string, id: string, blockedBy: string[] = [], ref?: string): TodoRelation => ({
    scopeKey, quest: scopeKey.startsWith('quest:') ? scopeKey.slice(6) : null, id, blockedBy, blocking: [], ...(ref ? { ref } : {}),
});

test('TADR-5: the rules follow a reference entry', () => {
    const records = [rel('quest:qa', 'p1', [], 'qb/p1'), rel('quest:qa', 'x1', ['p1']), rel('quest:qb', 'p1'), rel('quest:qb', 'y1', ['p1'])];
    assert.deepEqual(recordAddress({ scopeKey: 'quest:qa', id: 'p1' }, records), { scopeKey: 'quest:qb', id: 'p1' });
    assert.deepEqual(recordAddress({ scopeKey: 'quest:qa', id: 'x1' }, records), { scopeKey: 'quest:qa', id: 'x1' }, 'a plain todo is itself');
    assert.deepEqual(expectedBlocking({ scopeKey: 'quest:qb', id: 'p1' }, records), ['qa/x1', 'y1']);
    assert.deepEqual(expectedBlocking({ scopeKey: 'quest:qa', id: 'p1' }, records), [], 'nothing for the reference entry');
});

test('TADR-6: the sync follows a reference entry', () => {
    const ctx = workspace({ 'qb/todos.qb.todo.yaml': todo('p1'), 'qa/todos.qa.todo.yaml': pointer('p1', 'qb/p1') + todo('x1') });
    const qa = 'qa/todos.qa.todo.yaml';
    const qb = 'qb/todos.qb.todo.yaml';
    const write = (text: string): void => {
        const before = read(ctx, qa);
        fs.writeFileSync(fileOf(ctx, qa), text);
        syncBlockingAfterWrite(ctx, fileOf(ctx, qa), before, text);
    };
    const blockedX1 = todo('x1', '    blocked_by:\n      - p1\n');
    write(`todos:\n${pointer('p1', 'qb/p1')}${blockedX1}`);
    assert.deepEqual(todoIn(ctx, qb, 'p1').blocking, ['qa/x1'], 'the record carries it');
    assert.deepEqual(Object.keys(todoIn(ctx, qa, 'p1')), ['id', 'ref'], 'the reference entry keeps id and ref only');
    write(`todos:\n${pointer('p1', 'qb/p1')}    blocking:\n      - x1\n${blockedX1}`);
    assert.deepEqual(Object.keys(todoIn(ctx, qa, 'p1')), ['id', 'ref'], 'a stray blocking on the entry removed');
    assert.deepEqual(todoIn(ctx, qb, 'p1').blocking, ['qa/x1']);
    write(`todos:\n${pointer('p1', 'qb/p1')}${todo('x1')}`);
    assert.equal('blocking' in todoIn(ctx, qb, 'p1'), false, 'the blocked_by removed removes the record\'s entry');
});
