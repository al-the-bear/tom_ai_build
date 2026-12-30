/** The decision helpers (AIOMTSAPI-DC-*): pure functions over the values the todo files hold. */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext } from '../src/context';
import {
    addDecision,
    answerTodoDecision,
    answerTodoDecisions,
    decisionActionsError,
    decisionOptionLetters,
    filedStatus,
    hasUnresolvedDecisions,
    isDecisionResolved,
    MAX_DERIVED_SUMMARY,
    normaliseTodoDecisions,
    openDecisionCount,
    releasedStatus,
    setDecisionText,
    statusForNewOpenDecision,
    TodoText,
} from '../src/todos';

test('AIOMTSAPI-DC-1: normaliseTodoDecisions keeps every entry with a summary and drops the rest', () => {
    const long = `Q ${'x'.repeat(200)}\nsecond line`;
    const out = normaliseTodoDecisions([
        '  bare summary  ',
        { summary: ' S ', decision_needed: ' N ', decision: ' (a) ' },
        { decision_needed: long },
        { summary: '' },
        42,
        { summary: 'with actions', actions: [{ id: 'ok', label: 'OK', kind: 'answer' }] },
        { summary: 'bad actions', actions: [{ id: 'dismiss', label: 'x', kind: 'answer' }] },
    ]);
    assert.deepEqual(out, [
        { summary: 'bare summary' },
        { summary: 'S', decision_needed: 'N', decision: '(a)' },
        { summary: `${long.split('\n')[0].slice(0, MAX_DERIVED_SUMMARY)}…`, decision_needed: long },
        { summary: 'with actions', actions: [{ id: 'ok', label: 'OK', kind: 'answer' }] },
        { summary: 'bad actions' },
    ]);
    assert.equal(normaliseTodoDecisions([]), undefined, 'never []');
    assert.equal(normaliseTodoDecisions('x'), undefined);
});

test('AIOMTSAPI-DC-2: resolved, open, option letters, setting a text', () => {
    assert.equal(isDecisionResolved({ decision: '  ' }), false);
    assert.equal(isDecisionResolved({ decision: '(b)' }), true);
    assert.equal(hasUnresolvedDecisions([{ summary: 'a', decision: 'x' }, { summary: 'b' }]), true);
    assert.equal(hasUnresolvedDecisions(undefined), false);
    assert.equal(openDecisionCount([{ summary: 'a' }, { summary: 'b', decision: 'x' }, 'c']), 2);
    assert.deepEqual(decisionOptionLetters('(a) one\n- (B) two\n**(c)** three, not(d), (a) again'), ['a', 'b', 'c']);
    assert.deepEqual(decisionOptionLetters(undefined), []);
    assert.deepEqual(setDecisionText([{ summary: 'a' }, { summary: 'b', decision: 'old' }], 1, ' new '), [
        { summary: 'a' }, { summary: 'b', decision: 'new' },
    ]);
    assert.deepEqual(setDecisionText([{ summary: 'b', decision: 'old' }], 0, ''), [{ summary: 'b' }], 'empty clears it');
    assert.equal(setDecisionText([{ summary: 'a' }], 3, 'x'), undefined);
});

test('AIOMTSAPI-DC-3: the statuses of a filed, a released and an updated todo', () => {
    assert.equal(releasedStatus({ comprised_of: ['m'] }), 'group');
    assert.equal(releasedStatus({}), 'not-started');
    assert.equal(filedStatus(undefined, [{ summary: 'a' }]), 'decision-needed');
    assert.equal(filedStatus('in-progress', [{ summary: 'a' }]), 'decision-needed');
    assert.equal(filedStatus('blocked', [{ summary: 'a' }]), 'blocked', 'a blocked todo keeps its status');
    assert.equal(filedStatus('not-started', [{ summary: 'a', decision: 'x' }]), 'not-started');
    assert.equal(statusForNewOpenDecision({ status: 'in-progress', decisions: [] }, { decisions: [{ summary: 'a' }] }), 'decision-needed');
    assert.equal(statusForNewOpenDecision({ status: 'group' }, { decisions: [{ summary: 'a' }] }), undefined);
    assert.equal(statusForNewOpenDecision({}, { status: 'blocked', decisions: [{ summary: 'a' }] }), undefined, 'its own status wins');
    assert.equal(
        statusForNewOpenDecision({ status: 'decision-needed', decisions: [{ summary: 'a' }] }, { decisions: [{ summary: 'a', decision: 'x' }] }),
        undefined,
        'an answer never changes the status',
    );
});

test('AIOMTSAPI-DC-4: answering one or several decisions', () => {
    const raw = [{ summary: 'a' }, { summary: 'b' }];
    assert.deepEqual(answerTodoDecision(raw, 1, ' (b) because '), { decisions: [{ summary: 'a' }, { summary: 'b', decision: '(b) because' }] });
    assert.equal(answerTodoDecision(raw, 1, '  '), undefined);
    assert.equal(answerTodoDecision(raw, 2, 'x'), undefined);
    assert.deepEqual(answerTodoDecisions(raw, { 0: 'x', 1: '', 5: 'y' }), { decisions: [{ summary: 'a', decision: 'x' }, { summary: 'b' }] });
    assert.equal(answerTodoDecisions(raw, { 1: '' }), undefined);
    assert.equal(answerTodoDecisions(undefined, { 0: 'x' }), undefined);
});

test("AIOMTSAPI-DC-5: decisionActionsError checks a decision's actions", () => {
    assert.equal(decisionActionsError([{ summary: 'a' }, { summary: 'b', actions: [{ id: 'ok', label: 'OK', kind: 'answer' }] }]), undefined);
    assert.equal(decisionActionsError('x'), undefined);
    const err = (actions: unknown) => decisionActionsError([{ summary: 'a' }, { summary: 'b', actions }]);
    assert.equal(err('x'), 'decisions[1].actions: `actions` is a list of {id, label, kind, ...}.');
    assert.equal(err([{ id: 'dismiss', label: 'L', kind: 'answer' }]), `decisions[1].actions: action id "dismiss": letters, digits, '.', '_', '-' (not 'dismiss').`);
    assert.match(err([{ id: 'a', kind: 'answer' }]) ?? '', /`label` is required/);
    assert.match(err([{ id: 'a', label: 'L', kind: 'fly' }]) ?? '', /`kind` is one of/);
    assert.match(err([{ id: 'a', label: 'L', kind: 'run' }]) ?? '', /needs `command`/);
    assert.match(err([{ id: 'a', label: 'L', kind: 'queueTodo', todo: 'nope' }]) ?? '', /<quest>\/<todo id>/);
    assert.match(err([{ id: 'a', label: 'L', kind: 'sendPrompt' }]) ?? '', /needs `prompt`/);
    assert.match(err([{ id: 'a', label: 'L', kind: 'suggestTodo', record: {} }]) ?? '', /needs `record`/);
    assert.match(err([{ id: 'a', label: 'L', kind: 'answer', position: 'side' }]) ?? '', /`position` is one of/);
    assert.match(err([{ id: 'a', label: 'L', kind: 'answer' }, { id: 'a', label: 'M', kind: 'answer' }]) ?? '', /action id a twice/);
    assert.match(err(Array.from({ length: 9 }, (_, i) => ({ id: `a${i}`, label: 'L', kind: 'answer' }))) ?? '', /at most 8 actions/);
    assert.match(err([{ id: 'a', label: 'L', kind: 'run', command: 'ls', cwd: 3 }]) ?? '', /^decisions\[1\]\.actions: action a: \/cwd/, 'the generated type reads it');
});

test('AIOMTSAPI-DC-6: addDecision files decision-needed only from not-started / in-progress, and checks the actions', () => {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiomtsapi-dc-'));
    const rel = 'quests/qa/todos.qa.todo.yaml';
    fs.mkdirSync(path.join(root, '_ai', 'quests', 'qa'), { recursive: true });
    fs.writeFileSync(path.join(root, '_ai', rel),
        'quest: qa\ntodos:\n  - id: a1\n    status: blocked\n    description: D\n  - id: a2\n    status: in-progress\n    description: D\n');
    const ctx = createPomContext({ tomRoot: root, host: 'h', attentionFolder: root });
    assert.equal(addDecision(ctx, rel, 'a1', { summary: 'S' }).ok, true);
    assert.equal(addDecision(ctx, rel, 'a2', { summary: 'S' }).ok, true);
    const bad = addDecision(ctx, rel, 'a2', { summary: 'T', actions: [{ id: 'x', label: 'L', kind: 'run' }] });
    assert.equal(bad.ok, false);
    assert.match(bad.error ?? '', /needs `command`/);
    const text = TodoText.parse(fs.readFileSync(path.join(root, '_ai', rel), 'utf8'));
    assert.equal(text.entryFor('a1')?.raw.status, 'blocked', 'a blocked todo keeps its status');
    assert.equal(text.entryFor('a2')?.raw.status, 'decision-needed');
});
