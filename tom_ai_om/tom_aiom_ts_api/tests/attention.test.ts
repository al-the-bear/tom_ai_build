/**
 * The `attention` module (AIOMTSAPI-ATT-*): the Needs-attention store in the folder the context names — never one the
 * environment names — items, answers, closing, the read marker, the notice claim and the 30-day pruning.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import {
    attentionPaths,
    claimAttentionNotice,
    closeAttentionItem,
    isNewAttention,
    listAttentionItems,
    listWaitingAttentionItems,
    markAttentionSeen,
    noteAttentionTodo,
    postAttentionItem,
    readAttentionEntry,
    readAttentionSeen,
    writeAttentionAnswer,
} from '../src/attention';
import { createPomContext, PomContext } from '../src/context';

function store(): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-attention-'));
    return createPomContext({ tomRoot: root, host: 'mbp', attentionFolder: path.join(root, 'store') });
}

const AT = new Date('2027-01-01T10:00:00.000Z');

test('AIOMTSAPI-ATT-1: an item is written into the context\'s folder, never the one TOM_ATTENTION_DIR names', () => {
    const context = store();
    const elsewhere = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-attention-env-'));
    const saved = process.env.TOM_ATTENTION_DIR;
    process.env.TOM_ATTENTION_DIR = elsewhere;
    try {
        const posted = postAttentionItem(context, { id: 'att-1', title: 'Run the reconcile', text: 'Only you can.', actions: [{ id: 'run', label: 'Run', kind: 'copy', command: 'tom_reconcile' }] }, AT);
        assert.equal(posted.ok, true, posted.error);
    } finally {
        if (saved === undefined) delete process.env.TOM_ATTENTION_DIR;
        else process.env.TOM_ATTENTION_DIR = saved;
    }
    assert.deepEqual(fs.readdirSync(elsewhere), []);
    const file = path.join(attentionPaths(context).items, 'att-1.json');
    const json = JSON.parse(fs.readFileSync(file, 'utf8')) as Record<string, unknown>;
    assert.equal(json.version, 1);
    assert.equal(json.created, '2027-01-01T10:00:00.000Z');
    assert.deepEqual(json.source, { host: 'mbp' });
    assert.ok(fs.readFileSync(file, 'utf8').endsWith('}\n'));
});

test('AIOMTSAPI-ATT-2: a taken id, an invalid mode and a doubled action id are refused, nothing written', () => {
    const context = store();
    assert.equal(postAttentionItem(context, { id: 'att-1', title: 'One' }, AT).ok, true);
    assert.equal(postAttentionItem(context, { id: 'att-1', title: 'Again' }, AT).code, 'exists');
    assert.equal(postAttentionItem(context, { id: 'att-2', title: 'Two', mode: 'shout' as 'wait' }, AT).code, 'invalid');
    const twice = [{ id: 'x', label: 'X', kind: 'answer' }, { id: 'x', label: 'Y', kind: 'answer' }];
    assert.equal(postAttentionItem(context, { id: 'att-3', title: 'Three', actions: twice }, AT).code, 'invalid');
    assert.deepEqual(fs.readdirSync(attentionPaths(context).items), ['att-1.json']);
});

test('AIOMTSAPI-ATT-3: waiting items, the answer, a noted todo, closing; listing newest first', () => {
    const context = store();
    postAttentionItem(context, { id: 'att-a', title: 'Notify' }, AT);
    postAttentionItem(context, { id: 'att-b', title: 'Wait', mode: 'wait', actions: [{ id: 'go', label: 'Go', kind: 'answer' }] }, new Date('2027-01-01T11:00:00.000Z'));
    const now = Date.parse('2027-01-02T00:00:00.000Z');
    assert.deepEqual(listWaitingAttentionItems(context, { now }).map((i) => i.id), ['att-b']);
    assert.equal(writeAttentionAnswer(context, 'att-b', 'go', { window: 'w1' }, new Date('2027-01-01T11:05:00.000Z')).ok, true);
    assert.deepEqual(listWaitingAttentionItems(context, { now }), []);
    assert.equal(readAttentionEntry(context, 'att-b')?.answer?.by.host, 'mbp');
    assert.deepEqual(noteAttentionTodo(context, 'att-a', 'ai_runtime/x1').value?.todos, ['ai_runtime/x1']);
    assert.equal(closeAttentionItem(context, 'att-a').ok, true);
    assert.equal(closeAttentionItem(context, 'att-a').code, 'missing');
    assert.deepEqual(listAttentionItems(context, { now }).map((e) => e.item.id), ['att-b']);
    assert.deepEqual(listAttentionItems(context, { now, includeClosed: true }).map((e) => [e.item.id, e.closed]), [['att-b', false], ['att-a', true]]);
});

test('AIOMTSAPI-ATT-4: the read marker only moves up; the notice is claimed once; a broken file is skipped', () => {
    const context = store();
    assert.equal(readAttentionSeen(context), undefined);
    assert.equal(markAttentionSeen(context, '2027-01-01T10:00:00.000Z'), true);
    assert.equal(markAttentionSeen(context, '2026-12-01T10:00:00.000Z'), false);
    assert.equal(readAttentionSeen(context), '2027-01-01T10:00:00.000Z');
    const item = postAttentionItem(context, { id: 'att-n', title: 'New' }, new Date('2027-01-01T12:00:00.000Z')).value!;
    assert.equal(isNewAttention(item, readAttentionSeen(context)), true);
    assert.equal(claimAttentionNotice(context, 'att-n'), true);
    assert.equal(claimAttentionNotice(context, 'att-n'), false);
    fs.writeFileSync(path.join(attentionPaths(context).items, 'broken.json'), '{ not json');
    assert.deepEqual(listAttentionItems(context, { now: Date.parse('2027-01-02T00:00:00.000Z') }).map((e) => e.item.id), ['att-n']);
});

test('AIOMTSAPI-ATT-5: what is older than 30 days is deleted by the next listing', () => {
    const context = store();
    postAttentionItem(context, { id: 'att-old', title: 'Old' }, new Date('2026-11-01T10:00:00.000Z'));
    postAttentionItem(context, { id: 'att-new', title: 'New' }, new Date('2026-12-20T10:00:00.000Z'));
    assert.deepEqual(listAttentionItems(context, { now: Date.parse('2027-01-01T00:00:00.000Z') }).map((e) => e.item.id), ['att-new']);
    assert.deepEqual(fs.readdirSync(attentionPaths(context).items), ['att-new.json']);
});
