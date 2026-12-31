import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, PomContext } from '../src/context';
import {
    archiveTodo,
    createTodo,
    deleteTodo,
    TodoText,
    todoItemMap,
    todoSiblingName,
    TodoWriteResult,
    updateTodo,
    writeFileAtomic,
    yamlEntry,
    yamlScalar,
} from '../src/todos';

const OWN = 'quests/demo/todos.demo.todo.yaml';
const TEXT = [
    '# yaml-language-server: $schema=../../schemas/yaml/todo.schema.json',
    'quest: demo',
    'updated: 2026-12-01',
    'todos:',
    '  # the first todo',
    '  - id: a1_alöu-first',
    '    title: First',
    '    status: not-started   # waits',
    '    description: |-',
    '      Two lines',
    '      of text.',
    '    x-unknown: kept',
    '',
    '  - id: a2_alöu-second',
    '    title: Second',
    '    status: completed',
    '    description: Done.',
    '    decisions:',
    '      - summary: Which',
    '        decision_needed: (a) or (b)',
    '        decision: (a)',
    '',
].join('\n');

function workspace(text = TEXT): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-write-'));
    const file = path.join(root, '_ai', OWN);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, text);
    return createPomContext({ tomRoot: root, host: 'h', attentionFolder: root });
}

const read = (ctx: PomContext, rel: string) => fs.readFileSync(path.join(ctx.aiFolder, rel), 'utf8');

test('AIOMTSAPI-YL-1: a string is written plain only when every YAML reader takes it back as that string', () => {
    for (const plain of ['hello', 'a1_alöu-x', 'with space', 'ends-dash-', 'say "hi"']) assert.equal(yamlScalar(plain), plain);
    assert.equal(yamlScalar('"quoted"'), '"\\"quoted\\""');
    for (const [value, quoted] of [
        ['2026-12-30', '"2026-12-30"'],
        ['yes', '"yes"'],
        ['', '""'],
        ['key: value', '"key: value"'],
        ['a # b', '"a # b"'],
        ['-dash', '"-dash"'],
        ['tab\there', '"tab\\there"'],
    ]) {
        assert.equal(yamlScalar(value), quoted, value);
    }
    assert.equal(yamlEntry('notes', 'one\ntwo', 4, '\n'), '    notes: |-\n      one\n      two\n');
    assert.equal(yamlEntry('tags', [], 2, '\n'), '  tags: []\n');
    assert.equal(yamlEntry('m', { a: 1, b: [true] }, 0, '\r\n'), 'm:\r\n  a: 1\r\n  b:\r\n    - true\r\n');
});

test('AIOMTSAPI-TX-1: list edits keep every other byte: insert into an empty list, remove, move', () => {
    const empty = TodoText.parse('quest: q\ntodos: []\n');
    const inserted = empty.withInserted({ id: 'n1', title: 'New', status: 'not-started', description: 'd' });
    assert.equal(inserted, 'quest: q\ntodos:\n  - id: n1\n    title: New\n    status: not-started\n    description: d\n');
    const text = TodoText.parse(TEXT);
    assert.equal(text.entries.map((e) => e.id).join(), 'a1_alöu-first,a2_alöu-second');
    const moved = TodoText.parse(text.withMoved(1, 0));
    assert.deepEqual(moved.entries.map((e) => e.id), ['a2_alöu-second', 'a1_alöu-first']);
    assert.equal(TodoText.parse(moved.withMoved(0, 1)).text.replace(/\n+/g, '\n'), TEXT.replace(/\n+/g, '\n'));
    assert.ok(!text.withoutTodo(0).includes('a1_alöu-first'));
    assert.ok(text.withoutTodo(0).includes('# the first todo'), 'the comment above stays');
});

test('AIOMTSAPI-WR-1: an update rewrites only the changed keys, keeps comments and unknown keys, null removes', () => {
    const ctx = workspace();
    const results: TodoWriteResult[] = [];
    const result = updateTodo(ctx, OWN, 'a1_alöu-first', { status: 'in-progress', notes: 'A note.' }, {
        listener: (r) => results.push(r),
    });
    assert.equal(result.ok, true, result.error);
    assert.equal(results.length, 1, 'the listener hears of the write');
    assert.equal(
        read(ctx, OWN),
        // A new key goes after the nearest key before it in the model's field order (here `status`).
        TEXT.replace('status: not-started   # waits\n', 'status: in-progress   # waits\n    notes: A note.\n'),
    );
    assert.equal(result.before?.status, 'not-started');
    assert.equal(result.after?.status, 'in-progress');
    assert.equal(result.files.length, 1);

    const removed = updateTodo(ctx, OWN, 'a1_alöu-first', { notes: null });
    assert.equal(removed.ok, true);
    assert.ok(!read(ctx, OWN).includes('A note.'));
    assert.deepEqual(fs.readdirSync(path.dirname(path.join(ctx.aiFolder, OWN))).filter((f) => f.includes('.tmp')), []);

    const same = updateTodo(ctx, OWN, 'a1_alöu-first', { status: 'in-progress' }, { listener: (r) => results.push(r) });
    assert.equal(same.ok, true);
    assert.equal(same.files.length, 0, 'nothing to write');
    assert.equal(results.length, 1, 'no write, no report');
});

test('AIOMTSAPI-WR-2: a write is refused when the todo changed since it was read, or for a value the model refuses', () => {
    const ctx = workspace();
    const asRead = todoItemMap(TodoText.parse(read(ctx, OWN)).entryFor('a1_alöu-first')!.raw);
    assert.equal(updateTodo(ctx, OWN, 'a1_alöu-first', { title: 'Changed elsewhere' }).ok, true);
    const stale = updateTodo(ctx, OWN, 'a1_alöu-first', { status: 'completed' }, { expected: asRead });
    assert.equal(stale.ok, false);
    assert.equal(stale.code, 'changed');
    assert.ok(read(ctx, OWN).includes('status: not-started'), 'nothing written');

    const bad = updateTodo(ctx, OWN, 'a1_alöu-first', { status: 'finished' });
    assert.equal(bad.code, 'invalid');
    const wrongType = updateTodo(ctx, OWN, 'a1_alöu-first', { tags: 'one' });
    assert.equal(wrongType.code, 'invalid');
    assert.equal(updateTodo(ctx, OWN, 'nope', { status: 'completed' }).code, 'notFound');
});

test('AIOMTSAPI-WR-3: create checks the id against the pattern and every id of the quest, the committed ones too', () => {
    const ctx = workspace();
    fs.writeFileSync(
        path.join(ctx.aiFolder, 'quests/demo/todos-archived.demo.todo.yaml'),
        'quest: demo\ntodos:\n  - id: old1_alöu-x\n    title: Old\n    status: completed\n    description: d\n',
    );
    const item = (id: string) => ({ id, title: 'New', status: 'not-started', description: 'New todo.' });
    assert.equal(createTodo(ctx, OWN, item('Bad Id')).code, 'idInvalid');
    assert.equal(createTodo(ctx, OWN, item('a2_alöu-second')).code, 'idTaken');
    assert.equal(createTodo(ctx, OWN, item('old1_alöu-x')).code, 'idTaken', 'an archived id is never reused');
    assert.equal(createTodo(ctx, OWN, item('c9_alöu-x'), { committedIds: ['c9_alöu-x'] }).code, 'idTaken');
    assert.equal(createTodo(ctx, OWN, { ...item('n1_alöu-x'), status: 'odd' }).code, 'invalid');

    const created = createTodo(ctx, OWN, item('n1_alöu-new'));
    assert.equal(created.ok, true, created.error);
    assert.ok(read(ctx, OWN).endsWith('  - id: n1_alöu-new\n    title: New\n    status: not-started\n    description: New todo.\n'));
    assert.ok(read(ctx, OWN).startsWith(TEXT), 'the existing text is kept byte for byte');

    const issue = createTodo(ctx, 'quests/demo/issues.demo.todo.yaml', {
        id: 'AB-alßtxy',
        item_types: ['issue'],
        title: 'An issue',
        status: 'not-started',
        description: 'd',
    });
    assert.equal(issue.ok, true, issue.error);
    assert.ok(read(ctx, 'quests/demo/issues.demo.todo.yaml').startsWith('todos:\n  - id: AB-alßtxy\n'), 'a new file');
});

test('AIOMTSAPI-WR-4: archive and delete move the todo to the stamped sibling, its decisions with it; no journal', () => {
    const ctx = workspace();
    const now = new Date('2026-12-30T00:00:00Z');
    assert.equal(archiveTodo(ctx, OWN, 'a1_alöu-first', { now }).code, 'refused', 'only a completed todo is archived');
    assert.equal(deleteTodo(ctx, OWN, 'a2_alöu-second', { now }).code, 'refused', 'a completed todo is not deleted');

    const archived = archiveTodo(ctx, OWN, 'a2_alöu-second', { now });
    assert.equal(archived.ok, true, archived.error);
    assert.equal(archived.files.length, 2, 'the sibling and the source, no journal');
    assert.equal(archived.after?.archived, '2026-12-30');
    const sibling = read(ctx, 'quests/demo/todos-archived.demo.todo.yaml');
    assert.ok(sibling.startsWith('# yaml-language-server: $schema=../../schemas/yaml/todo.schema.json\nquest: demo\n'));
    assert.ok(sibling.includes('    archived: "2026-12-30"\n'));
    assert.ok(!read(ctx, OWN).includes('a2_alöu-second'));
    assert.ok(read(ctx, OWN).includes('updated: "2026-12-30"'));
    assert.deepEqual(archived.after?.decisions, [{ summary: 'Which', decision_needed: '(a) or (b)', decision: '(a)' }]);
    assert.equal(fs.existsSync(path.join(ctx.aiFolder, 'quests/demo/decisions.demo.md')), false, 'no decisions journal');

    const deleted = deleteTodo(ctx, OWN, 'a1_alöu-first', { now });
    assert.equal(deleted.ok, true, deleted.error);
    assert.equal(deleted.files.length, 2);
    assert.ok(read(ctx, 'quests/demo/todos-deleted.demo.todo.yaml').includes('    deleted: "2026-12-30"\n'));
    assert.equal(TodoText.parse(read(ctx, OWN)).entries.length, 0);
    assert.match(read(ctx, OWN), /\ntodos: \[\]\n/, 'the last todo leaves an empty list');

    assert.equal(todoSiblingName('/x/todos.q.todo.yaml', 'archive'), '/x/todos-archived.q.todo.yaml');
    const again = archiveTodo(ctx, 'quests/demo/todos-archived.demo.todo.yaml', 'a2_alöu-second', { now });
    assert.equal(again.code, 'refused', 'a sibling keeps its todos');
});

test('AIOMTSAPI-WR-5: CRLF stays CRLF; a file reached through a link is written at its real path', () => {
    const crlf = TEXT.replace(/\n/g, '\r\n');
    const ctx = workspace(crlf);
    assert.equal(updateTodo(ctx, OWN, 'a1_alöu-first', { status: 'completed' }).ok, true);
    const after = read(ctx, OWN);
    assert.ok(after.includes('status: completed   # waits\r\n'));
    assert.equal(after.replace(/\r\n/g, '').includes('\n'), false);

    const real = path.join(ctx.tomRoot, 'real.todo.yaml');
    fs.writeFileSync(real, 'todos: []\n');
    const link = path.join(ctx.tomRoot, 'link.todo.yaml');
    fs.symlinkSync(real, link);
    writeFileAtomic(link, 'todos:\n');
    assert.equal(fs.lstatSync(link).isSymbolicLink(), true, 'the link stays a link');
    assert.equal(fs.readFileSync(real, 'utf8'), 'todos:\n');
});
