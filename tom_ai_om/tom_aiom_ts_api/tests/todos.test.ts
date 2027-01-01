import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, PomContext } from '../src/context';
import {
    listQuests,
    parseTodoFile,
    readAllTodos,
    readArchivedTodos,
    readCandidates,
    readDeletedTodos,
    readIssueItems,
    readQuestTodos,
    readSessionTodos,
    readSuggestedTodos,
    readTodoFile,
    readWorkspaceTodos,
    todoFileJson,
    todoFileNameOf,
} from '../src/todos';

const todo = (id: string, extra = ''): string =>
    `  - id: ${id}\n    title: T ${id}\n    status: not-started\n    description: D ${id}\n${extra}`;
const file = (quest: string | null, ...todos: string[]): string =>
    `${quest === null ? '' : `quest: ${quest}\n`}todos:\n${todos.join('')}`;

/** A Tom root with `_ai` holding two quests and every todo file kind. */
function workspace(): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-todos-'));
    const write = (rel: string, text: string) => {
        const p = path.join(root, rel);
        fs.mkdirSync(path.dirname(p), { recursive: true });
        fs.writeFileSync(p, text);
    };
    const q = '_ai/quests/alpha';
    write(`${q}/todos.alpha.todo.yaml`, file('alpha', todo('a1'), todo('a2'), '  - id: p1\n    ref: beta/b1\n'));
    write(`${q}/20260101_topic.todo.yaml`, file(null, todo('t1')));
    write(`${q}/todos-archived.alpha.todo.yaml`, file('alpha', todo('old1', '    archived: 2026-01-01\n')));
    write(`${q}/todos-deleted.alpha.todo.yaml`, file('alpha', todo('gone1')));
    write(`${q}/todos-suggested.alpha.todo.yaml`, file('alpha', todo('s1')));
    write(`${q}/todos-suggested-deleted.alpha.todo.yaml`, file('alpha', todo('s0')));
    write(`${q}/candidates.alpha.todo.yaml`, file('alpha', todo('c1')));
    write(`${q}/issues.alpha.todo.yaml`, file('alpha', todo('AB-alcdxyz')));
    write(`${q}/issues.prod.alpha.todo.yaml`, file('alpha', todo('AB-alcdxya')));
    write(`${q}/history/h1/sessions/default@default/session-todos.todo.yaml`, file(null, todo('wt-1')));
    write(`${q}/history/h2/sessions/other/session-todos.todo.yaml`, file(null, todo('wt-9')));
    write(`${q}/notes.md`, '# not a todo file\n');
    write('_ai/quests/beta/todos.beta.todo.yaml', file('beta', todo('b1'), '  - id: p2\n    ref: alpha/p1\n'));
    write('_ai/quests/beta/broken.todo.yaml', 'todos:\n  - id: x\n    title: "unterminated\n');
    write('_ai/quests/gamma/todos.gamma.todo.yaml', file('gamma', '  - id: l1\n    ref: gamma/l2\n', '  - id: l2\n    ref: gamma/l1\n', '  - id: d1\n    ref: nowhere/zz\n'));
    write('ws/workspace.todo.yaml', file(null, todo('w1')));
    return createPomContext({ tomRoot: root, host: 'h1', attentionFolder: path.join(root, 'att') });
}

test('AIOMTSAPI-TD-1: a file name says its kind, sibling, quest and product', () => {
    const cases: Array<[string, string, string, string | null, string | null]> = [
        ['todos.q.todo.yaml', 'own', 'live', 'q', null],
        ['todos-archived.q.todo.yaml', 'archived', 'archived', 'q', null],
        ['todos-deleted.q.todo.yaml', 'deleted', 'deleted', 'q', null],
        ['todos-suggested.q.todo.yaml', 'suggested', 'live', 'q', null],
        ['todos-suggested-archived.q.todo.yaml', 'suggested', 'archived', 'q', null],
        ['candidates.q.todo.yaml', 'candidates', 'live', 'q', null],
        ['candidates-archived.q.todo.yaml', 'candidates', 'archived', 'q', null],
        ['issues.q.todo.yaml', 'issueItems', 'live', 'q', null],
        ['issues.prod.q.todo.yaml', 'issueItems', 'live', 'q', 'prod'],
        ['/a/b/session-todos.todo.yaml', 'session', 'live', null, null],
        ['workspace.todo.yaml', 'workspace', 'live', null, null],
        ['20260421_0942_win-x.todo.yaml', 'topic', 'live', null, null],
        ['20260421_0942_win-x-archived.todo.yaml', 'topic', 'archived', null, null],
    ];
    for (const [name, kind, sibling, quest, product] of cases) {
        assert.deepEqual(todoFileNameOf(name), { kind, sibling, quest, product }, name);
    }
});

test('AIOMTSAPI-TD-2: a malformed file comes back with its problem (path, line, code, pointer), never a throw', () => {
    const parse = parseTodoFile('todos:\n  - id: a\n    title: "open\n', 'x/todos.q.todo.yaml');
    assert.equal(parse.ok, false);
    assert.equal(parse.problems[0].code, 'parse');
    assert.equal(parse.problems[0].path, 'x/todos.q.todo.yaml');
    assert.equal(typeof parse.problems[0].line, 'number');

    assert.deepEqual(
        parseTodoFile('', 'e.todo.yaml').problems.map((p) => [p.code, p.pointer]),
        [['typeMismatch', '']],
    );
    assert.deepEqual(
        parseTodoFile('quest: q\ntodos: 3\n', 'n.todo.yaml').problems.map((p) => [p.code, p.pointer, p.line]),
        [['typeMismatch', '/todos', 2]],
    );

    const entries = parseTodoFile(
        file('q', todo('ok1'), '  - id: bad1\n    title: x\n    status: finished\n    description: d\n', todo('UPPER')),
        'q.todo.yaml',
    );
    assert.equal(entries.ok, false);
    const [status, pattern] = entries.problems;
    assert.deepEqual([status.code, status.pointer, status.line, status.severity], ['enumValue', '/todos/1/status', 9, 'error']);
    assert.deepEqual([pattern.code, pattern.pointer, pattern.severity], ['rulePattern', '/todos/2/id', 'warning']);
    assert.equal(entries.entries[1].record, null, 'a todo with an error is not given as a record');
    assert.equal(entries.entries[2].record?.id, 'UPPER', 'a broken rule leaves the record readable');

    const missing = parseTodoFile('todos:\n  - title: no id\n    status: not-started\n    description: d\n', 'm.todo.yaml');
    assert.deepEqual(missing.problems.map((p) => [p.code, p.pointer]), [['required', '/todos/0/id']]);

    // A record holding none of the keys it needs one of is refused, as tom_todo_model refuses it.
    const keySets = parseTodoFile(
        file(
            'q',
            todo('r1', '    references:\n      - lines: 45-60\n'),
            todo('r2', '    item_types: [issue]\n    issue:\n      reporter: {}\n'),
        ),
        'k.todo.yaml',
    );
    assert.deepEqual(
        keySets.problems.filter((p) => p.code === 'anyPresent').map((p) => [p.pointer, p.severity]),
        [
            ['/todos/0/references/0', 'error'],
            ['/todos/1/issue/reporter', 'error'],
        ],
    );
    assert.equal(keySets.entries[0].record, null, 'a reference without path, url or description refuses the todo');
});

test('AIOMTSAPI-TD-3: unknown keys are kept as written, a null is no value, the JSON form is the file\'s', () => {
    const read = parseTodoFile(
        'quest: q\nx-file: kept\ntodos:\n  - id: u1\n    title: T\n    status: not-started\n    description: D\n' +
            '    notes:\n    x-custom: {a: 1}\n',
        'todos.q.todo.yaml',
    );
    assert.equal(read.ok, true);
    assert.deepEqual(read.entries[0].extra, { 'x-custom': { a: 1 } });
    assert.equal(read.entries[0].record?.notes, undefined);
    assert.deepEqual(todoFileJson(read), {
        quest: 'q',
        'x-file': 'kept',
        todos: [{ id: 'u1', title: 'T', status: 'not-started', description: 'D', 'x-custom': { a: 1 } }],
    });
});

test('AIOMTSAPI-TD-4: a quest\'s live files, its siblings, suggested, candidates and issue items, each by kind', () => {
    const ctx = workspace();
    const live = readQuestTodos(ctx, 'alpha');
    assert.deepEqual(
        live.files.map((f) => `${f.name.kind}:${path.basename(f.path)}`),
        [
            'topic:20260101_topic.todo.yaml',
            'candidates:candidates.alpha.todo.yaml',
            'issueItems:issues.alpha.todo.yaml',
            'issueItems:issues.prod.alpha.todo.yaml',
            'suggested:todos-suggested.alpha.todo.yaml',
            'own:todos.alpha.todo.yaml',
        ],
    );
    assert.ok(live.files.every((f) => f.quest === 'alpha'), 'a topic file takes its quest from its folder');
    assert.deepEqual(readArchivedTodos(ctx, 'alpha').files.flatMap((f) => f.entries.map((e) => e.id)), ['old1']);
    assert.deepEqual(readDeletedTodos(ctx, 'alpha').files.flatMap((f) => f.entries.map((e) => e.id)), ['gone1', 's0']);
    assert.deepEqual(readSuggestedTodos(ctx, 'alpha').files.flatMap((f) => f.entries.map((e) => e.id)), ['s1']);
    assert.deepEqual(readSuggestedTodos(ctx, 'alpha', ['deleted']).files.flatMap((f) => f.entries.map((e) => e.id)), ['s0']);
    assert.deepEqual(readCandidates(ctx, 'alpha').files.flatMap((f) => f.entries.map((e) => e.id)), ['c1']);
    assert.deepEqual(readIssueItems(ctx, 'alpha').files.flatMap((f) => f.entries.map((e) => e.id)), ['AB-alcdxyz', 'AB-alcdxya']);
    assert.equal(readIssueItems(ctx, 'alpha').files[1].name.product, 'prod');
});

test('AIOMTSAPI-TD-5: session todos of this machine\'s host, workspace.todo.yaml, every quest', () => {
    const ctx = workspace();
    const sessions = readSessionTodos(ctx, 'alpha');
    assert.deepEqual(sessions.files.flatMap((f) => f.entries.map((e) => e.id)), ['wt-1'], 'only host h1\'s sessions');
    assert.equal(sessions.files[0].name.kind, 'session');
    assert.equal(sessions.files[0].quest, 'alpha');
    const one = readSessionTodos(ctx, 'alpha', 'missing');
    assert.equal(one.files[0].problems[0].code, 'read', 'a named session without a file is a problem');

    const ws = readWorkspaceTodos(ctx, 'ws');
    assert.equal(ws.name.kind, 'workspace');
    assert.deepEqual(ws.entries.map((e) => e.id), ['w1']);
    assert.equal(ws.quest, null);

    assert.deepEqual(listQuests(ctx), ['alpha', 'beta', 'gamma']);
    const all = readAllTodos(ctx);
    assert.deepEqual(all.quests, ['alpha', 'beta', 'gamma']);
    const broken = all.problems.filter((p) => p.code === 'parse');
    assert.equal(broken.length, 1);
    assert.ok(broken[0].path.endsWith('broken.todo.yaml'));
    assert.equal(readTodoFile(ctx, 'quests/alpha/todos.alpha.todo.yaml').entries.length, 3, 'a path relative to _ai');
});

test('AIOMTSAPI-TD-6: lookups by id in a quest and by <quest>/<id>; reference entries resolved, through chains', () => {
    const ctx = workspace();
    const corpus = readAllTodos(ctx, { siblings: ['live', 'archived', 'deleted'] });
    assert.equal(corpus.find('alpha', 'a2')?.entry.record?.title, 'T a2');
    assert.equal(corpus.find('alpha', 'old1')?.file.name.sibling, 'archived', 'a live file first, then the siblings');
    assert.equal(corpus.find('alpha', 'nope'), null);
    assert.equal(corpus.lookup('beta/b1')?.file.quest, 'beta');
    assert.equal(corpus.lookup('a1', 'alpha')?.entry.id, 'a1');
    assert.equal(corpus.lookup('a1'), null, 'a bare id needs a quest');

    const pointer = corpus.find('alpha', 'p1')!;
    assert.equal(pointer.entry.record, null);
    assert.equal(pointer.entry.pointer?.ref, 'beta/b1');
    const resolved = corpus.resolve(pointer);
    assert.equal(resolved.problem, null);
    assert.equal(resolved.record?.id, 'b1');
    assert.equal(resolved.hit.file.quest, 'beta');

    assert.equal(corpus.resolve(corpus.find('beta', 'p2')!).record?.id, 'b1', 'a pointer to a pointer');
    assert.match(corpus.resolve(corpus.find('gamma', 'l1')!).problem?.message ?? '', /loops/);
    const dangling = corpus.resolve(corpus.find('gamma', 'd1')!);
    assert.equal(dangling.record, null);
    assert.equal(dangling.problem?.code, 'reference');
    assert.equal(dangling.problem?.pointer, '/todos/2/ref');
});

test('AIOMTSAPI-TD-7: each module has its own entry point beside the package root', () => {
    const pkg = JSON.parse(fs.readFileSync(path.join(__dirname, '..', '..', 'package.json'), 'utf8')) as {
        exports: Record<string, unknown>;
    };
    assert.deepEqual(Object.keys(pkg.exports).sort(), ['.', './attention', './chatVariables', './config', './context', './journals', './package.json', './processes', './queue', './records', './sessions', './todos']);
    for (const entry of ['attention', 'chatVariables', 'config', 'context', 'journals', 'processes', 'queue', 'records', 'sessions', 'todos']) {
        assert.ok(fs.existsSync(path.join(__dirname, '..', 'src', `${entry}.js`)), entry);
    }
});
