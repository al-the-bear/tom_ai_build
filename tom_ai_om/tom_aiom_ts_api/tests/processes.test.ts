/**
 * The `processes` module (AIOMTSAPI-PRC-*): process definitions written keeping the old text where unchanged, flow
 * facets, and the position entries inside todos written through the todo writer (a reference entry's record).
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, PomContext } from '../src/context';
import {
    editFlowFacet,
    editProcessDefinition,
    listProcessIds,
    moveTodoProcess,
    readFlowFacet,
    readProcessDefinition,
    readTodoProcessEntries,
    readTodoProcessEntry,
    removeTodoProcessEntry,
    setTodoProcessEntry,
    writeFlowFacet,
    writeProcessDefinition,
} from '../src/processes';

const FIXTURES = path.join(__dirname, '..', '..', '..', 'tom_aiom_conformance', 'fixtures', 'pom');
const IDEA = fs.readFileSync(path.join(FIXTURES, 'process', 'idea_to_todos.process.yaml'), 'utf8');
const TRACKING = fs.readFileSync(path.join(FIXTURES, 'flow_facet', 'tracking.flow.yaml'), 'utf8');

const TODOS = [
    'quest: demo',
    'todos:',
    '  - id: a1_x',
    '    title: A todo with a process',
    '    description: Its process moves.',
    '    status: in-progress # claimed',
    '    processes:',
    '      - process: idea_to_todos',
    '        run: ideas',
    '        position:',
    '          - phase: idea',
    '            step: start',
    '  - id: b2_x',
    '    ref: other/c3_x',
    '',
].join('\n');

const OTHER = ['quest: other', 'todos:', '  - id: c3_x', '    title: The record', '    description: The record of a reference entry.', '    status: not-started', ''].join('\n');

function workspace(): { context: PomContext; ai: string } {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-processes-'));
    const ai = path.join(root, '_ai');
    const put = (rel: string, text: string) => {
        fs.mkdirSync(path.dirname(path.join(ai, rel)), { recursive: true });
        fs.writeFileSync(path.join(ai, rel), text);
    };
    put('processes/idea_to_todos/idea_to_todos.process.yaml', IDEA);
    put('processes/tracking/tracking.flow.yaml', TRACKING);
    put('quests/demo/todos.demo.todo.yaml', TODOS);
    put('quests/other/todos.other.todo.yaml', OTHER);
    return { context: createPomContext({ tomRoot: root, host: 'testhost', attentionFolder: path.join(root, 'attention') }), ai };
}

const text = (ai: string, rel: string): string => fs.readFileSync(path.join(ai, rel), 'utf8');

test('AIOMTSAPI-PRC-1: definitions and facets are listed and read into their generated classes', () => {
    const { context } = workspace();
    assert.deepEqual(listProcessIds(context), ['idea_to_todos', 'tracking']);
    const def = readProcessDefinition(context, 'idea_to_todos');
    assert.deepEqual(def.problems, []);
    assert.equal(def.record?.phases[0].id, 'idea');
    assert.equal(readFlowFacet(context, 'tracking').record?.start, 'filed');
    assert.equal(readProcessDefinition(context, 'nowhere').problems[0].code, 'missing');
});

test('AIOMTSAPI-PRC-2: a whole definition is written keeping the old text where unchanged', () => {
    const { context, ai } = workspace();
    const json = readProcessDefinition(context, 'idea_to_todos').json as Record<string, unknown>;
    // The same definition writes nothing.
    const same = writeProcessDefinition(context, 'idea_to_todos', json);
    assert.equal(same.ok, true);
    assert.equal(same.file, undefined);
    // One step renamed: only its line differs, every comment, flow list and block scalar stays.
    const changed = JSON.parse(JSON.stringify(json)) as { phases: Array<{ steps: Array<Record<string, unknown>> }> };
    changed.phases[0].steps[0].name = '00 Begin';
    assert.equal(writeProcessDefinition(context, 'idea_to_todos', changed).ok, true);
    assert.equal(text(ai, 'processes/idea_to_todos/idea_to_todos.process.yaml'), IDEA.replace('        name: 00 Start\n', '        name: 00 Begin\n'));
});

test('AIOMTSAPI-PRC-3: a new definition is written whole; another id or an invalid definition is refused', () => {
    const { context, ai } = workspace();
    const fresh = { id: 'fresh', name: 'Fresh', phases: [{ id: 'one', steps: [{ id: 'first', name: 'First' }] }] };
    assert.equal(writeProcessDefinition(context, 'fresh', fresh).ok, true, 'written');
    assert.equal(text(ai, 'processes/fresh/fresh.process.yaml'), 'id: fresh\nname: Fresh\nphases:\n  - id: one\n    steps:\n      - id: first\n        name: First\n');
    assert.equal(writeProcessDefinition(context, 'fresh', { ...fresh, id: 'other' }).code, 'invalid');
    assert.equal(editProcessDefinition(context, 'fresh', [{ op: 'remove', path: ['phases'] }]).code, 'invalid');
    assert.equal(text(ai, 'processes/fresh/fresh.process.yaml').includes('phases:'), true);
});

test('AIOMTSAPI-PRC-4: a flow facet keeps its flow mappings; a transition appended in the same form (tight, as the file writes them)', () => {
    const { context, ai } = workspace();
    assert.equal(editFlowFacet(context, 'tracking', [{ op: 'set', path: ['statuses', 0, 'label'], value: 'Filed in' }]).ok, true);
    assert.equal(text(ai, 'processes/tracking/tracking.flow.yaml'), TRACKING.replace('{id: filed, label: Filed}', '{id: filed, label: Filed in}'));
    const json = readFlowFacet(context, 'tracking').json as { transitions: unknown[] };
    json.transitions.push({ from: 'refused', to: 'withdrawn', by: ['user'] });
    assert.equal(writeFlowFacet(context, 'tracking', json).ok, true);
    assert.match(text(ai, 'processes/tracking/tracking.flow.yaml'), /reopen: true\}\n {2}- \{from: refused, to: withdrawn, by: \[user\]\}\nendMapping:/);
});

test('AIOMTSAPI-PRC-5: a position entry moved, set and removed through the todo writer; other lines kept', () => {
    const { context, ai } = workspace();
    const key = { quest: 'demo', todoId: 'a1_x', process: 'idea_to_todos' };
    assert.equal(readTodoProcessEntry(context, key)?.run, 'ideas');
    const moved = moveTodoProcess(context, key, [{ phase: 'idea', step: 'questions' }]);
    assert.equal(moved.ok, true, moved.error);
    assert.equal(text(ai, 'quests/demo/todos.demo.todo.yaml'), TODOS.replace('step: start', 'step: questions'));
    assert.equal(moveTodoProcess(context, { ...key, process: 'none' }, []).code, 'notFound');
    assert.equal(setTodoProcessEntry(context, 'demo', 'a1_x', { process: 'tracking', status: 'filed' }).ok, true);
    assert.deepEqual(readTodoProcessEntries(context, 'demo', 'a1_x').entries.map((e) => e.process), ['idea_to_todos', 'tracking']);
    assert.equal(removeTodoProcessEntry(context, key).ok, true);
    assert.equal(removeTodoProcessEntry(context, { ...key, process: 'tracking' }).ok, true);
    assert.equal(text(ai, 'quests/demo/todos.demo.todo.yaml').includes('processes:'), false);
    assert.equal(setTodoProcessEntry(context, 'demo', 'a1_x', { run: 'x' }).code, 'invalid');
});

test('AIOMTSAPI-PRC-6: a reference entry\'s record carries the entry', () => {
    const { context, ai } = workspace();
    assert.equal(setTodoProcessEntry(context, 'demo', 'b2_x', { process: 'tracking', status: 'filed' }).ok, true);
    assert.equal(text(ai, 'quests/demo/todos.demo.todo.yaml'), TODOS);
    assert.match(text(ai, 'quests/other/todos.other.todo.yaml'), /processes:\n {6}- process: tracking\n {8}status: filed\n/);
    assert.equal(readTodoProcessEntries(context, 'demo', 'b2_x').entries[0].status, 'filed');
    assert.equal(readTodoProcessEntries(context, 'demo', 'zz_x').error, 'quest demo has no todo zz_x');
});
