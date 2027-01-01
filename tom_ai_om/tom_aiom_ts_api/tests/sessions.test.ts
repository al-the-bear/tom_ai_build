/**
 * The `sessions` and `chatVariables` modules (AIOMTSAPI-SES-*, AIOMTSAPI-CHV-*): session files and the machine-local
 * state written whole under the lock, the revision stamp checked, a stale writer refused.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import {
    chatVariablesFile,
    chatVariablesRunFile,
    LOCAL_STATE_KINDS,
    readChatVariables,
    readLocalState,
    readRunChatVariables,
    setChatVariables,
    updateLocalState,
} from '../src/chatVariables';
import { createPomContext, PomContext } from '../src/context';
import { deleteSession, listSessions, readSession, sessionFile, updateSession, writeSession } from '../src/sessions';

function machine(): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-sessions-'));
    fs.mkdirSync(path.join(root, '_ai'), { recursive: true });
    return createPomContext({ tomRoot: root, host: 'mbp', attentionFolder: path.join(root, 'attention') });
}

const NOW = new Date('2027-01-01T10:00:00.000Z');

test('AIOMTSAPI-SES-1: a session is written whole as JSON, stamped; a stale writer is refused; listed and deleted', () => {
    const context = machine();
    assert.equal(writeSession(context, 'demo', 'default@r1', { mode: 'continue', profileId: 'opus' }, { now: NOW, expectedRevision: null }).ok, true);
    const file = sessionFile(context, 'demo', 'default@r1');
    assert.equal(fs.readFileSync(file, 'utf8'), '{\n  "mode": "continue",\n  "profileId": "opus",\n  "createdAt": "2027-01-01T10:00:00.000Z",\n  "updatedAt": "2027-01-01T10:00:00.000Z"\n}\n');
    const seen = readSession(context, 'demo', 'default@r1').revision as string;
    const later = new Date('2027-01-01T11:00:00.000Z');
    assert.equal(updateSession(context, 'demo', 'default@r1', (s) => ({ ...s, sessionId: 'sdk-1' }), { now: later }).ok, true);
    assert.equal(updateSession(context, 'demo', 'default@r1', (s) => ({ ...s, model: 'x' }), { expectedRevision: seen }).code, 'changed');
    const read = readSession(context, 'demo', 'default@r1');
    assert.equal(read.record?.sessionId, 'sdk-1');
    assert.equal(read.record?.createdAt, '2027-01-01T10:00:00.000Z', 'createdAt stays');
    assert.equal(read.record?.updatedAt, '2027-01-01T11:00:00.000Z');
    assert.equal(updateSession(context, 'demo', 'default@r1', (s) => ({ ...s, mode: 'forever' })).code, 'invalid');
    assert.equal(updateSession(context, 'demo', 'nope', (s) => s).code, 'missing');
    assert.deepEqual(listSessions(context, 'demo'), ['default@r1']);
    assert.throws(() => sessionFile(context, 'demo', '../escape'));
    assert.equal(deleteSession(context, 'demo', 'default@r1').ok, true);
    assert.deepEqual(listSessions(context, 'demo'), []);
});

test('AIOMTSAPI-CHV-1: chat variables: built-ins and custom keys set under the lock, each change logged', () => {
    const context = machine();
    assert.equal(setChatVariables(context, 'ws', { quest: 'demo', 'review-unit': 'g1' }, { source: 'agent', now: NOW }).ok, true);
    const read = readChatVariables(context, 'ws');
    assert.deepEqual(read.problems, []);
    assert.equal(read.record?.quest, 'demo');
    assert.deepEqual(read.record?.custom, { 'review-unit': 'g1' });
    assert.deepEqual((read.json as { changeLog: unknown[] }).changeLog, [
        { timestamp: '2027-01-01T10:00:00.000Z', key: 'quest', oldValue: '', newValue: 'demo', source: 'agent' },
        { timestamp: '2027-01-01T10:00:00.000Z', key: 'review-unit', oldValue: '', newValue: 'g1', source: 'agent' },
    ]);
    assert.ok(fs.readFileSync(chatVariablesFile(context, 'ws'), 'utf8').startsWith('quest: demo\nrole: ""\nactiveProjects: []\n'));
    assert.equal(setChatVariables(context, 'ws', { 'review-unit': null }, { source: 'user' }).ok, true);
    assert.deepEqual(readChatVariables(context, 'ws').record?.custom, {});
});

test('AIOMTSAPI-CHV-2: a run\'s custom variables go into its own file; the log names the run; the log keeps 100', () => {
    const context = machine();
    assert.equal(setChatVariables(context, 'ws', { subject: 'release 1.2' }, { source: 'agent', run: 'rel-1', now: NOW }).ok, true);
    assert.equal(fs.existsSync(chatVariablesRunFile(context, 'ws', 'rel-1')), true);
    assert.deepEqual(readRunChatVariables(context, 'ws', 'rel-1').record?.custom, { subject: 'release 1.2' });
    assert.deepEqual(readChatVariables(context, 'ws').record?.custom, {});
    assert.equal((readChatVariables(context, 'ws').json as { changeLog: Array<{ run?: string }> }).changeLog[0].run, 'rel-1');
    for (let i = 0; i < 105; i++) setChatVariables(context, 'ws', { todo: `t${i}` }, { source: 'agent' });
    const log = (readChatVariables(context, 'ws').json as { changeLog: Array<{ newValue: string }> }).changeLog;
    assert.equal(log.length, 100);
    assert.equal(log[99].newValue, 't104');
});

test('AIOMTSAPI-CHV-3: the local state files: written whole as the extension writes them, under the lock', () => {
    const context = machine();
    const fixture = JSON.parse(fs.readFileSync(path.join(__dirname, '..', '..', '..', 'tom_aiom_conformance', 'fixtures', 'pom', 'window_state', 'window-state.json'), 'utf8')) as Record<string, unknown>;
    const done = updateLocalState(context, LOCAL_STATE_KINDS.windowState, ['0123abcd_4567ef01'], () => ({ ...fixture, windowId: '0123abcd_4567ef01' }));
    assert.equal(done.ok, true, done.error);
    assert.equal(readLocalState(context, LOCAL_STATE_KINDS.windowState, '0123abcd_4567ef01').record?.windowId, '0123abcd_4567ef01');
    assert.match(fs.readFileSync(LOCAL_STATE_KINDS.windowState.file(context, '0123abcd_4567ef01'), 'utf8'), /^\{\n {2}"windowId": "0123abcd_4567ef01",/);
    const stale = readLocalState(context, LOCAL_STATE_KINDS.windowState, '0123abcd_4567ef01').revision as string;
    updateLocalState(context, LOCAL_STATE_KINDS.windowState, ['0123abcd_4567ef01'], (s) => ({ ...(s ?? {}), activeQuest: 'other' }));
    assert.equal(updateLocalState(context, LOCAL_STATE_KINDS.windowState, ['0123abcd_4567ef01'], (s) => s, { expectedRevision: stale }).code, 'changed');
});
