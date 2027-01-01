/**
 * The `config` module (AIOMTSAPI-CFG-*): the quest configuration layers, release-todo runs and partner placements
 * under the lock protocol — exclusive create with pid, host, time and token; a stale lock taken over; the file read
 * again under the lock and only the caller's change applied; atomic write; symbolic links resolved first.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import {
    editHostConfig,
    editQuestConfig,
    FileLockRecord,
    hostConfigFile,
    lockFileOf,
    partnerPlacementsFile,
    questConfigFile,
    readPartnerPlacements,
    readQuestConfig,
    readQuestConfigLayers,
    readReleaseTodoRun,
    releaseTodoRunFile,
    removePartnerPlacement,
    removeReleaseTodoRun,
    setPartnerPlacement,
    setQuestConfigKey,
    writeReleaseTodoRun,
} from '../src/config';
import { createPomContext, PomContext } from '../src/context';
import { RecordWriteResult } from '../src/documentEdit';

const QUEST_CONFIG = [
    '# The quest configuration (every host).',
    'workspaceFolder: inhouse/ws',
    'telegram:',
    '  chatId: 42 # the quest chat',
    'config:',
    '  leases:',
    '    enabled: true',
    'revisioning_mode: main',
    '',
].join('\n');

function workspace(): { context: PomContext; root: string; ai: string } {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-config-'));
    const ai = path.join(root, '_ai');
    fs.mkdirSync(path.join(ai, 'quests', 'demo', 'config'), { recursive: true });
    fs.writeFileSync(path.join(ai, 'quests', 'demo', 'config', 'extension_config.demo.yaml'), QUEST_CONFIG);
    return { context: createPomContext({ tomRoot: root, host: 'mbp', attentionFolder: path.join(root, 'attention') }), root, ai };
}

const read = (file: string): string => fs.readFileSync(file, 'utf8');

test('AIOMTSAPI-CFG-1: an edit under the lock changes only its key; the lock is gone afterwards', () => {
    const { context } = workspace();
    const file = questConfigFile(context, 'demo');
    const done = editQuestConfig(context, 'demo', [{ op: 'set', path: ['revisioning_mode'], value: 'releasebranch-free' }]);
    assert.equal(done.ok, true, done.error);
    assert.equal(read(file), QUEST_CONFIG.replace('revisioning_mode: main', 'revisioning_mode: releasebranch-free'));
    assert.equal(fs.existsSync(lockFileOf(file)), false);
});

test('AIOMTSAPI-CFG-2: the lock holds pid, host, time and token while the write runs', () => {
    const { context } = workspace();
    const file = questConfigFile(context, 'demo');
    let held: FileLockRecord | null = null;
    const done = editQuestConfig(context, 'demo', [{ op: 'set', path: ['config', 'leases', 'enabled'], value: false }], {
        // The listener runs while the lock is held.
        listener: () => { held = JSON.parse(read(lockFileOf(file))) as FileLockRecord; },
    });
    assert.equal(done.ok, true, done.error);
    const lock = held as unknown as FileLockRecord;
    assert.equal(lock.pid, process.pid);
    assert.equal(lock.host, 'mbp');
    assert.ok(!Number.isNaN(Date.parse(lock.at)));
    assert.match(lock.token, new RegExp(`^${process.pid}-`));
});

test('AIOMTSAPI-CFG-3: two writers in sequence: the second applies only its change to what the first wrote', () => {
    const { context } = workspace();
    const file = questConfigFile(context, 'demo');
    // Both read the same revision.
    const seenByA = readQuestConfig(context, 'demo');
    const seenByB = readQuestConfig(context, 'demo');
    assert.equal(seenByA.revision, seenByB.revision);
    assert.equal(editQuestConfig(context, 'demo', [{ op: 'set', path: ['workType', 'todo'], value: 'none' }]).ok, true);
    // B without a revision: its change is applied to the file as A left it; A's change stays.
    assert.equal(editQuestConfig(context, 'demo', [{ op: 'set', path: ['telegram', 'pollInterval'], value: 5 }]).ok, true);
    const now = readQuestConfig(context, 'demo').json as { workType?: { todo?: string }; telegram?: { pollInterval?: number } };
    assert.equal(now.workType?.todo, 'none');
    assert.equal(now.telegram?.pollInterval, 5);
    assert.match(read(file), /chatId: 42 # the quest chat\n {2}pollInterval: 5\n/);
    // A writer holding the old revision is refused and writes nothing.
    const before = read(file);
    const stale = editQuestConfig(context, 'demo', [{ op: 'set', path: ['workspaceFolder'], value: 'x' }], { expectedRevision: seenByB.revision as string });
    assert.equal(stale.code, 'changed');
    assert.equal(read(file), before);
    assert.equal(fs.existsSync(lockFileOf(file)), false);
});

test('AIOMTSAPI-CFG-4: a stale lock (older than 5 seconds) is taken over; a fresh one refuses after the wait', () => {
    const { context } = workspace();
    const file = questConfigFile(context, 'demo');
    const lock = lockFileOf(file);
    fs.writeFileSync(lock, JSON.stringify({ pid: 1, host: 'bomber', at: '2026-01-01T00:00:00.000Z', token: '1-0-1' }));
    const old = new Date(Date.now() - 6000);
    fs.utimesSync(lock, old, old);
    const taken = editQuestConfig(context, 'demo', [{ op: 'set', path: ['workspaceFolder'], value: 'inhouse/other' }]);
    assert.equal(taken.ok, true, taken.error);
    assert.equal(fs.existsSync(lock), false);

    fs.writeFileSync(lock, JSON.stringify({ pid: 4242, host: 'bomber', at: '2027-01-01T10:00:00.000Z', token: '4242-0-1' }));
    const before = read(file);
    const refused = editQuestConfig(context, 'demo', [{ op: 'set', path: ['workspaceFolder'], value: 'y' }], { lock: { maxWaitMs: 100 } });
    assert.equal(refused.code, 'locked');
    assert.match(refused.error as string, /held by pid 4242 on bomber/);
    assert.equal(read(file), before);
    // Another writer's lock is left as it is.
    assert.equal((JSON.parse(read(lock)) as FileLockRecord).token, '4242-0-1');
});

test('AIOMTSAPI-CFG-5: a symbolic link is resolved first: the target is written, the link stays, the lock is the target\'s', () => {
    const { context, root } = workspace();
    const file = questConfigFile(context, 'demo');
    const target = path.join(root, 'elsewhere', 'extension_config.demo.yaml');
    fs.mkdirSync(path.dirname(target));
    fs.renameSync(file, target);
    fs.symlinkSync(target, file);
    let lockAt = '';
    const done = editQuestConfig(context, 'demo', [{ op: 'set', path: ['revisioning_mode'], value: 'releasebranch-strict' }], {
        listener: () => { lockAt = fs.existsSync(lockFileOf(fs.realpathSync(target))) ? 'target' : fs.existsSync(lockFileOf(file)) ? 'link' : 'none'; },
    });
    assert.equal(done.ok, true, done.error);
    assert.equal(lockAt, 'target');
    assert.equal(fs.lstatSync(file).isSymbolicLink(), true);
    assert.match(read(target), /revisioning_mode: releasebranch-strict/);
});

test('AIOMTSAPI-CFG-6: an edit the class refuses writes nothing and releases the lock', () => {
    const { context } = workspace();
    const file = questConfigFile(context, 'demo');
    const done = editQuestConfig(context, 'demo', [{ op: 'set', path: ['revisioning_mode'], value: 'sometimes' }]);
    assert.equal(done.code, 'invalid');
    assert.equal(done.pointer, '/revisioning_mode');
    assert.equal(read(file), QUEST_CONFIG);
    assert.equal(fs.existsSync(lockFileOf(file)), false);
});

test('AIOMTSAPI-CFG-7: the layers: the host file\'s keys merged over the quest file\'s, set and removed per layer', () => {
    const { context } = workspace();
    assert.equal(setQuestConfigKey(context, 'demo', 'host', ['review', 'memberId'], 'alexis').ok, true);
    assert.equal(setQuestConfigKey(context, 'demo', 'quest', ['review', 'setting'], 'review').ok, true);
    assert.equal(read(hostConfigFile(context, 'demo')), 'config:\n  review:\n    memberId: alexis\n');
    const layers = readQuestConfigLayers(context, 'demo');
    assert.deepEqual(layers.overlay, { leases: { enabled: true }, review: { setting: 'review', memberId: 'alexis' } });
    assert.equal(setQuestConfigKey(context, 'demo', 'quest', ['review'], null).ok, true);
    assert.equal(setQuestConfigKey(context, 'demo', 'quest', ['review'], null).ok, true, 'a missing key is removed already');
    assert.equal(read(questConfigFile(context, 'demo')), QUEST_CONFIG);
    assert.equal(editHostConfig(context, 'demo', [{ op: 'set', path: ['cliServer', 'autostart'], value: true }], { host: 'bomber' }).ok, true);
    assert.equal(read(hostConfigFile(context, 'demo', 'bomber')), 'cliServer:\n  autostart: true\n');
});

const RUN = {
    release_phase_todo: 'uam_r1_2_0_p2_g1',
    release_todo: 'uam_r1_2_0',
    release: 'tom_uam@1.2.0',
    run: 'rel-tom_uam-1_2_0',
    way: 'process',
    process: 'tom_specs',
    revisioning_mode: 'releasebranch-strict',
    review: 'review',
    chosen_by: 'user',
    placements: [],
    queued_at: '2026-12-30T21:14:05.120Z',
};

test('AIOMTSAPI-CFG-8: a release-todo run written whole, changed in place, removed under the lock', () => {
    const { context } = workspace();
    const file = releaseTodoRunFile(context, 'demo', 'uam_r1_2_0_p2_g1');
    const seen: RecordWriteResult[] = [];
    assert.equal(writeReleaseTodoRun(context, 'demo', 'uam_r1_2_0_p2_g1', RUN, { listener: (r) => seen.push(r) }).ok, true);
    assert.equal(readReleaseTodoRun(context, 'demo', 'uam_r1_2_0_p2_g1').record?.run, 'rel-tom_uam-1_2_0');
    const first = read(file);
    assert.equal(writeReleaseTodoRun(context, 'demo', 'uam_r1_2_0_p2_g1', { ...RUN, review: 'no_review' }).ok, true);
    assert.equal(read(file), first.replace('review: review', 'review: no_review'));
    assert.equal(writeReleaseTodoRun(context, 'demo', 'uam_r1_2_0_p2_g1', { ...RUN, way: 'sideways' }).code, 'invalid');
    assert.equal(removeReleaseTodoRun(context, 'demo', 'uam_r1_2_0_p2_g1', { listener: (r) => seen.push(r) }).ok, true);
    assert.equal(fs.existsSync(file), false);
    assert.equal(removeReleaseTodoRun(context, 'demo', 'uam_r1_2_0_p2_g1').ok, true);
    assert.deepEqual(seen.map((r) => r.after === null), [false, true]);
});

test('AIOMTSAPI-CFG-9: partner placements: set and removed by key; an entry another writer added in between is kept', () => {
    const { context } = workspace();
    const file = partnerPlacementsFile(context, 'demo');
    const docs = { member: 'p2_docs', partner: 'tom_docs', release: 'tom_uam@1.2.0', state: 'placed' };
    assert.equal(setPartnerPlacement(context, 'demo', docs).ok, true);
    assert.equal(read(file), 'placements:\n  - member: p2_docs\n    partner: tom_docs\n    release: tom_uam@1.2.0\n    state: placed\n');
    // Another writer appends by hand between two of ours.
    fs.appendFileSync(file, '  - member: p3_ui # by hand\n    partner: tom_flutter_ui\n    release: tom_uam@1.2.0\n    state: held\n');
    assert.equal(setPartnerPlacement(context, 'demo', { ...docs, state: 'queued' }).ok, true);
    assert.deepEqual(readPartnerPlacements(context, 'demo').record?.placements.map((p) => [p.member, p.state]), [['p2_docs', 'queued'], ['p3_ui', 'held']]);
    assert.match(read(file), /member: p3_ui # by hand\n/);
    assert.equal(removePartnerPlacement(context, 'demo', docs).ok, true);
    assert.equal(removePartnerPlacement(context, 'demo', { member: 'p3_ui', partner: 'tom_flutter_ui', release: 'tom_uam@1.2.0' }).ok, true);
    assert.equal(read(file), 'placements: []\n');
    assert.equal(fs.existsSync(lockFileOf(file)), false);
});
