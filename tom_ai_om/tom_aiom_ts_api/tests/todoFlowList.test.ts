/**
 * A flow list of todos (`todos: [ {...} ]`, AIOMTSAPI-FL-*): every edit writes the list as a block list first, so no
 * edit leaves text that does not parse. The cases and the expected text are tom_todo_model's (todo_file_test.dart,
 * WONETESTA11-L6): the two writers give the same bytes (DP-part-ts-api-3).
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext } from '../src/context';
import { archiveTodos, planTodoRelocation, TodoText, TodoTextFormatError, updateTodo } from '../src/todos';

const ONE = 'quest: q\ntodos: [ { id: a1, title: Do a1, status: not-started, notes: from a walk } ]\n';
const SEVERAL = 'quest: q\ntodos: [ { id: a1, title: Do a1, status: not-started }, { id: a2, title: Two, status: not-started } ] # the list\n';
const A1 = '  - id: a1\n    title: Do a1\n    status: not-started\n';
const A2 = '  - id: a2\n    title: Two\n    status: not-started\n';

const parsed = (text: string): string => {
    TodoText.parse(text);
    return text;
};

test('AIOMTSAPI-FL-1: one todo: edit, removal, insert, move', () => {
    const f = TodoText.parse(ONE);
    assert.equal(
        parsed(f.withItem(0, { ...f.entries[0].raw, status: 'completed' })),
        'quest: q\ntodos:\n  - id: a1\n    title: Do a1\n    status: completed\n    notes: from a walk\n',
    );
    assert.equal(parsed(f.withoutTodo(0)), 'quest: q\ntodos: []\n');
    assert.equal(
        parsed(f.withInsertedBlock('- id: b3\n  title: Three\n')),
        `quest: q\ntodos:\n${A1}    notes: from a walk\n  - id: b3\n    title: Three\n`,
    );
    assert.equal(f.withMoved(0, 0), ONE);
    assert.equal(f.withItem(0, f.entries[0].raw), ONE, 'an edit that changes nothing changes no byte');
});

test('AIOMTSAPI-FL-2: several todos: edit, removal, insert, move; a comment after the list kept', () => {
    const f = TodoText.parse(SEVERAL);
    assert.equal(
        parsed(f.withItem(1, { ...f.entries[1].raw, status: 'completed' })),
        `quest: q\ntodos: # the list\n${A1}  - id: a2\n    title: Two\n    status: completed\n`,
    );
    assert.equal(parsed(f.withoutTodo(0)), `quest: q\ntodos: # the list\n${A2}`);
    assert.equal(
        parsed(f.withInsertedBlock('- id: b3\n  title: Three\n', 1)),
        `quest: q\ntodos: # the list\n${A1}  - id: b3\n    title: Three\n${A2}`,
    );
    assert.equal(parsed(f.withMoved(0, 1)), `quest: q\ntodos: # the list\n${A2}${A1}`);
    assert.equal(f.blockOf(1), A2);
    assert.equal(f.blockWith(0, 'archived', '2026-12-31'), `${A1}    archived: "2026-12-31"\n`);
});

test('AIOMTSAPI-FL-3: a relocation out of a flow list', () => {
    const plan = planTodoRelocation({
        source: TodoText.parse(SEVERAL), fileName: 'todos.q.todo.yaml', index: 0, kind: 'delete', date: '2026-12-31',
    });
    TodoText.parse(plan.sourceText);
    TodoText.parse(plan.targetText);
    assert.ok(plan.sourceText.includes(`todos: # the list\n${A2}`), plan.sourceText);
    assert.ok(plan.targetText.endsWith(`todos:\n${A1}    deleted: "2026-12-31"\n`), plan.targetText);
});

test('AIOMTSAPI-FL-4: a flow list holding something other than mappings is refused', () => {
    const f = TodoText.parse('quest: q\ntodos: [ { id: a1 }, 3 ]\n');
    assert.throws(() => f.withoutTodo(0), TodoTextFormatError);
});

test('AIOMTSAPI-FL-5: the writes on files: an update and an archive of a flow-list file leave files that parse', () => {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-fl-'));
    fs.mkdirSync(path.join(root, '_ai', 'quests', 'q'), { recursive: true });
    const rel = 'quests/q/todos.q.todo.yaml';
    const file = path.join(root, '_ai', rel);
    fs.writeFileSync(file, 'quest: q\ntodos: [ { id: a1, title: Do a1, status: not-started, description: D }, { id: a2, title: Two, status: completed, description: E } ]\n');
    const ctx = createPomContext({ tomRoot: root, host: 'h', attentionFolder: root });
    const updated = updateTodo(ctx, rel, 'a1', { status: 'in-progress' }, { syncBlocking: false });
    assert.equal(updated.ok, true, updated.error);
    assert.equal(TodoText.parse(fs.readFileSync(file, 'utf8')).entryFor('a1')?.raw.status, 'in-progress');
    const archived = archiveTodos(ctx, rel, ['a2'], { date: '2026-12-31', syncBlocking: false });
    assert.equal(archived.ok, true, archived.error);
    assert.deepEqual(TodoText.parse(fs.readFileSync(file, 'utf8')).entries.map((e) => e.id), ['a1']);
    assert.deepEqual(TodoText.parse(fs.readFileSync(archived.targetFile, 'utf8')).entries.map((e) => e.id), ['a2']);
});
