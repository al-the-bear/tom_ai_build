/**
 * The `attention` module (AIOMTSAPI-ATT-*): the Needs-attention store in the folder the context names — never one the
 * environment names — items, answers, closing, the read marker, the notice claim and the 30-day pruning; the NA Archive
 * (archive, restore, reminders due, the age and newness of an item back from it).
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import {
    archiveAttentionItem,
    attentionPaths,
    attentionShownSince,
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
    releaseDueAttentionReminders,
    restoreAttentionItem,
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

test('AIOMTSAPI-ATT-6: the NA Archive: archived and restored, a wait item never; a due reminder brings it back new', () => {
    const context = store();
    postAttentionItem(context, { id: 'att-n', title: 'Notify' }, AT);
    postAttentionItem(context, { id: 'att-w', title: 'Wait', mode: 'wait' }, AT);
    assert.equal(archiveAttentionItem(context, 'att-w', { at: '2027-01-01T10:10:00.000Z' }).code, 'refused');
    assert.equal(archiveAttentionItem(context, 'att-gone', { at: '2027-01-01T10:10:00.000Z' }).code, 'missing');
    const archived = archiveAttentionItem(context, 'att-n', { at: '2027-01-01T10:10:00.000Z' }, new Date('2027-01-01T10:10:00.000Z'));
    assert.equal(archived.ok, true, archived.error);
    assert.deepEqual(readAttentionEntry(context, 'att-n')?.item.archived?.toJson(), { at: '2027-01-01T10:10:00.000Z' });
    assert.equal(restoreAttentionItem(context, 'att-n').ok, true);
    assert.equal(readAttentionEntry(context, 'att-n')?.item.archived, undefined);
    assert.equal(restoreAttentionItem(context, 'att-n').code, 'missing');

    archiveAttentionItem(context, 'att-n', { at: '2027-01-01T10:20:00.000Z', remindAt: '2027-01-01T12:00:00.000Z' });
    assert.deepEqual(releaseDueAttentionReminders(context, new Date('2027-01-01T11:59:00.000Z')), [], 'not yet due');
    assert.deepEqual(releaseDueAttentionReminders(context, new Date('2027-01-01T12:00:00.000Z')), ['att-n']);
    const back = readAttentionEntry(context, 'att-n')!.item;
    assert.equal(back.archived, undefined);
    assert.equal(back.reminded, '2027-01-01T12:00:00.000Z');
    assert.equal(attentionShownSince(back), '2027-01-01T12:00:00.000Z');
    assert.equal(isNewAttention(back, '2027-01-01T11:00:00.000Z'), true, 'new again after its reminder');
    assert.deepEqual(releaseDueAttentionReminders(context, new Date('2027-01-01T13:00:00.000Z')), [], 'an item already back is left as it is');
});

test('AIOMTSAPI-ATT-7: pruning keeps an archived item, and counts a returned item\'s age from its reminder', () => {
    const context = store();
    postAttentionItem(context, { id: 'att-arch', title: 'Archived' }, new Date('2026-10-01T10:00:00.000Z'));
    archiveAttentionItem(context, 'att-arch', { at: '2026-10-01T11:00:00.000Z' });
    postAttentionItem(context, { id: 'att-back', title: 'Back' }, new Date('2026-10-01T10:00:00.000Z'));
    archiveAttentionItem(context, 'att-back', { at: '2026-10-01T11:00:00.000Z', remindAt: '2026-12-20T10:00:00.000Z' });
    releaseDueAttentionReminders(context, new Date('2026-12-20T10:00:00.000Z'));
    postAttentionItem(context, { id: 'att-old', title: 'Old' }, new Date('2026-10-01T10:00:00.000Z'));
    assert.deepEqual(listAttentionItems(context, { now: Date.parse('2027-01-01T00:00:00.000Z') }).map((e) => e.item.id).sort(), ['att-arch', 'att-back']);
});

test('AIOMTSAPI-ATT-8: a title of blanks is refused, nothing written', () => {
    const context = store();
    const blank = postAttentionItem(context, { id: 'att-blank', title: '  \t ' }, AT);
    assert.deepEqual([blank.ok, blank.code], [false, 'invalid']);
    assert.equal(fs.existsSync(path.join(attentionPaths(context).items, 'att-blank.json')), false);
});
