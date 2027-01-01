/**
 * The `queue` module (AIOMTSAPI-QUE-*): queue entries and settings written under the lock with the revision stamp
 * checked (a stale writer refused), concurrent writers in separate processes losing nothing, the inbox created
 * atomically and claimed by rename, and the watch helper reporting changed running-state files.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'child_process';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, PomContext } from '../src/context';
import {
    claimQueueInboxFile,
    deleteQueueEntry,
    finishClaimedInboxFile,
    listQueueEntryFiles,
    listQueueInboxFiles,
    listStaleInboxClaims,
    queueEntryFileName,
    queueFolder,
    queueInboxFileName,
    readQueueEntry,
    readQueueInboxFile,
    readQueueSettings,
    rejectClaimedInboxFile,
    RunningStateChange,
    setQueueRunSettings,
    updateQueueEntry,
    updateQueueSettings,
    watchRunningState,
    writeQueueEntry,
    writeQueueInboxItem,
} from '../src/queue';

function machine(): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-queue-'));
    fs.mkdirSync(path.join(root, '_ai'), { recursive: true });
    return createPomContext({ tomRoot: root, host: 'MBP.local', attentionFolder: path.join(root, 'attention') });
}

const ENTRY = {
    meta: { id: 'e1', quest: 'demo', status: 'pending', 'main-prompt': 'P1' },
    'prompt-queue': [{ id: 'P1', name: 'Main Prompt', type: 'main', 'prompt-text': 'Do it.' }],
};
const NOW = new Date('2027-01-01T10:00:00.000Z');

test('AIOMTSAPI-QUE-1: entry file names follow the extension\'s pattern; an entry is written whole, stamped, with its schema line', () => {
    const context = machine();
    const name = queueEntryFileName({ host: 'MBP.local', workspace: 'Tom Agent', time: new Date(2027, 0, 1, 9, 5, 7), quest: 'ai_runtime', kind: 'prompt', token: 'ab12' });
    assert.equal(name, 'mbp_local_tom_agent_270101_090507-ab12_ai_runtime.prompt.entry.queue.yaml');
    const done = writeQueueEntry(context, name, ENTRY, { now: NOW, expectedRevision: null });
    assert.equal(done.ok, true, done.error);
    const text = fs.readFileSync(path.join(queueFolder(context), name), 'utf8');
    assert.ok(text.startsWith('# yaml-language-server: $schema=../../_ai/schemas/yaml/queue-entry.schema.json\nmeta:\n'));
    const read = readQueueEntry(context, name);
    assert.deepEqual(read.problems, []);
    assert.equal(read.revision, done.revision);
    assert.equal((read.json as { meta: Record<string, unknown> }).meta.updated, '2027-01-01T10:00:00.000Z');
    assert.equal((read.json as { meta: Record<string, unknown> }).meta.created, '2027-01-01T10:00:00.000Z');
    assert.deepEqual(listQueueEntryFiles(context, 'Tom Agent'), [name]);
    assert.equal(writeQueueEntry(context, name, ENTRY, { expectedRevision: null }).code, 'changed', 'null: only a new entry');
});

test('AIOMTSAPI-QUE-2: a stale writer is refused and re-reads; a change is applied to the entry as it is now', () => {
    const context = machine();
    const name = 'mbp_local_ws_270101_100000_demo.prompt.entry.queue.yaml';
    writeQueueEntry(context, name, ENTRY, { now: NOW });
    const seenByA = readQueueEntry(context, name).revision as string;
    assert.equal(updateQueueEntry(context, name, (e) => ({ ...e, meta: { ...(e.meta as object), status: 'sending' } }), { now: NOW }).ok, true);
    const stale = writeQueueEntry(context, name, { ...ENTRY, meta: { ...ENTRY.meta, status: 'staged' } }, { expectedRevision: seenByA });
    assert.equal(stale.code, 'changed');
    assert.equal((readQueueEntry(context, name).json as { meta: { status: string } }).meta.status, 'sending');
    // Read again, then the write goes through.
    const fresh = readQueueEntry(context, name).revision as string;
    assert.equal(updateQueueEntry(context, name, (e) => ({ ...e, meta: { ...(e.meta as object), status: 'sent' } }), { expectedRevision: fresh }).ok, true);
    assert.equal(updateQueueEntry(context, 'mbp_local_ws_270101_100000_none.prompt.entry.queue.yaml', (e) => e).code, 'missing');
    assert.equal(updateQueueEntry(context, name, (e) => ({ ...e, 'prompt-queue': 'not a list' })).code, 'invalid');
    assert.equal(deleteQueueEntry(context, name, { expectedRevision: fresh }).code, 'changed');
    assert.equal(deleteQueueEntry(context, name).ok, true);
    assert.deepEqual(listQueueEntryFiles(context, 'ws'), []);
    assert.throws(() => readQueueEntry(context, '../escape.entry.queue.yaml'));
});

test('AIOMTSAPI-QUE-3: the settings: one quest\'s run changed, other quests\' runs and unknown keys kept', () => {
    const context = machine();
    fs.mkdirSync(queueFolder(context), { recursive: true });
    fs.writeFileSync(path.join(queueFolder(context), 'queue-settings.yaml'), 'auto-send-enabled: true\nfuture-key: kept\nruns-by-quest:\n  other:\n    default:\n      auto-send-enabled: false\n');
    assert.equal(setQueueRunSettings(context, 'demo', 'r1', { 'auto-send-enabled': true }).ok, true);
    assert.equal(setQueueRunSettings(context, 'demo', 'r1', { 'auto-pause-enabled': true }).ok, true);
    const json = readQueueSettings(context).json as Record<string, unknown>;
    assert.equal(json['future-key'], 'kept');
    assert.deepEqual(json['runs-by-quest'], { other: { default: { 'auto-send-enabled': false } }, demo: { r1: { 'auto-send-enabled': true, 'auto-pause-enabled': true } } });
    assert.equal(setQueueRunSettings(context, 'demo', 'r1', null).ok, true);
    assert.deepEqual((readQueueSettings(context).json as Record<string, unknown>)['runs-by-quest'], { other: { default: { 'auto-send-enabled': false } } });
    assert.equal(updateQueueSettings(context, (s) => ({ ...s, 'auto-send-enabled': 'yes' })).code, 'invalid');
});

test('AIOMTSAPI-QUE-4: concurrent writers in four processes: every change lands, no write is lost', async () => {
    const context = machine();
    const queueJs = path.join(__dirname, '..', 'src', 'queue.js');
    const contextJs = path.join(__dirname, '..', 'src', 'context.js');
    // Each writer sets 25 runs of its own under the lock; a lost update would drop another writer's runs.
    const script = `
        const { createPomContext } = require(${JSON.stringify(contextJs)});
        const { setQueueRunSettings } = require(${JSON.stringify(queueJs)});
        const context = createPomContext({ tomRoot: ${JSON.stringify(context.tomRoot)}, host: 'w' + process.argv[1], attentionFolder: '/nowhere' });
        for (let i = 0; i < 25; i++) {
            const r = setQueueRunSettings(context, 'demo', 'w' + process.argv[1] + '_' + i, { 'auto-send-enabled': true }, { lock: { maxWaitMs: 30000 } });
            if (!r.ok) { console.error(r.error); process.exit(1); }
        }`;
    const codes = await Promise.all([0, 1, 2, 3].map((n) => new Promise<number>((resolve) => {
        const child = spawn(process.execPath, ['-e', script, String(n)], { stdio: ['ignore', 'ignore', 'inherit'] });
        child.on('exit', (code) => resolve(code ?? 1));
    })));
    assert.deepEqual(codes, [0, 0, 0, 0]);
    const runs = ((readQueueSettings(context).json as Record<string, Record<string, Record<string, unknown>>>)['runs-by-quest'].demo);
    assert.equal(Object.keys(runs).length, 100);
    assert.equal(fs.existsSync(path.join(queueFolder(context), 'queue-settings.yaml.lock')), false);
});

const ITEM = { inbox: 1, from: { quest: 'sender', 'window-id': 'w1', host: 'mbp', 'sent-at': '2027-01-01T10:00:00.000Z' }, text: 'Look at ${senderQuest}.' };

test('AIOMTSAPI-QUE-5: the inbox: created atomically (never over a file), claimed by exactly one window, rejected or finished', () => {
    const context = machine();
    const name = queueInboxFileName('MBP.local', 'Tom Agent', new Date(2027, 0, 1, 10, 0, 0), 'k9');
    assert.equal(name, 'mbp_local_tom_agent_270101_100000-k9.inbox.queue.yaml');
    assert.equal(writeQueueInboxItem(context, name, ITEM).ok, true);
    assert.equal(writeQueueInboxItem(context, name, { ...ITEM, text: 'Another.' }).code, 'exists');
    assert.equal(writeQueueInboxItem(context, 'mbp_local_tom_agent_270101_100001-k8.inbox.queue.yaml', { ...ITEM, text: '' }).code, 'invalid');
    assert.deepEqual(fs.readdirSync(queueFolder(context)).filter((n) => n.startsWith('.')), [], 'no dot file left');
    assert.deepEqual(listQueueInboxFiles(context, 'Tom Agent'), [name]);
    const first = claimQueueInboxFile(context, name, 'window A');
    const second = claimQueueInboxFile(context, name, 'window B');
    assert.equal(first.ok, true);
    assert.equal(second.code, 'taken');
    assert.equal(path.basename(first.path as string), `${name}.claimed-window_a`);
    assert.equal(readQueueInboxFile(first.path as string).record?.text, 'Look at ${senderQuest}.');
    assert.deepEqual(listQueueInboxFiles(context, 'Tom Agent'), []);
    // A claim left behind is stale after two minutes and claimed again.
    const old = new Date(Date.now() - 3 * 60_000);
    fs.utimesSync(first.path as string, old, old);
    const stale = listStaleInboxClaims(context, 'Tom Agent', Date.now());
    assert.deepEqual(stale, [`${name}.claimed-window_a`]);
    const again = claimQueueInboxFile(context, stale[0], 'window B');
    assert.equal(path.basename(again.path as string), `${name}.claimed-window_b`);
    assert.deepEqual(listStaleInboxClaims(context, 'Tom Agent', Date.now()), []);
    assert.equal(path.basename(rejectClaimedInboxFile(again.path as string)), `${name}.rejected`);
    writeQueueInboxItem(context, name, ITEM);
    const claimed = claimQueueInboxFile(context, name, 'w').path as string;
    finishClaimedInboxFile(claimed);
    assert.equal(fs.existsSync(claimed), false);
});

test('AIOMTSAPI-QUE-6: the watch reports the files whose content changed, not a touch and not the host\'s own write', async () => {
    const context = machine();
    const name = 'mbp_local_ws_270101_100000_demo.prompt.entry.queue.yaml';
    const file = path.join(queueFolder(context), name);
    const seen: RunningStateChange[][] = [];
    const watch = watchRunningState(context, { onChange: (c) => seen.push(c), debounceMs: 20 });
    try {
        const own = writeQueueEntry(context, name, ENTRY, { now: NOW });
        watch.noteOwnWrite(file, own.revision);
        assert.deepEqual(watch.scan(), [], 'the host\'s own write is not a change');
        // Another writer changes it.
        updateQueueEntry(context, name, (e) => ({ ...e, meta: { ...(e.meta as object), status: 'sent' } }), { now: NOW });
        const touched = new Date();
        const waitFor = async (cond: () => boolean): Promise<void> => {
            for (let i = 0; i < 100 && !cond(); i++) await new Promise((r) => setTimeout(r, 20));
        };
        await waitFor(() => seen.length > 0);
        assert.equal(seen.length, 1);
        assert.deepEqual(seen[0].map((c) => path.basename(c.path)), [name]);
        assert.equal(seen[0][0].revision, readQueueEntry(context, name).revision);
        fs.utimesSync(file, touched, touched);
        assert.deepEqual(watch.scan(), [], 'a touch without a change is none');
        fs.rmSync(file);
        assert.deepEqual(watch.scan().map((c) => [path.basename(c.path), c.revision]), [[name, null]]);
    } finally {
        watch.close();
    }
});
