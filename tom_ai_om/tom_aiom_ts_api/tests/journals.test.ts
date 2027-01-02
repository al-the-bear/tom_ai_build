/**
 * The `journals` module (AIOMTSAPI-JNL-*): the host trail and the Q&A journal appended by their own host only, the
 * Q&A trail created exclusively and completed atomically by the host that wrote it, with the Tom root's schema line.
 * A journal file is read block by block (a damaged block a problem, the others read); the trail's records of one
 * second in the order written.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, PomContext } from '../src/context';
import {
    appendHostTrailEntry,
    appendQaJournalEntries,
    formatHostTrailEntry,
    hostTrailFile,
    JournalWriteResult,
    parseHostTrailText,
    parseQaJournalText,
    compareQaTrailFileNames,
    pruneQaTrail,
    qaJournalFile,
    qaJournalHeader,
    qaTrailFolder,
    qaTrailSchemaLine,
    readHostTrail,
    readHostTrails,
    readQaJournal,
    readQaJournals,
    readQaTrail,
    trimHostTrail,
    updateQaTrailRecord,
    qaTrailTimestamp,
    writeQaTrailRecord,
} from '../src/journals';

const readQaJournalTextStrict = (text: string): unknown => parseQaJournalText(text, 'mbp');

function workspace(host = 'mbp'): { context: PomContext; root: string } {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-journals-'));
    fs.mkdirSync(path.join(root, '.tom'), { recursive: true });
    fs.writeFileSync(path.join(root, '.tom', 'tom_root.yaml'), 'root: true\n');
    fs.mkdirSync(path.join(root, '_ai', 'quests', 'demo'), { recursive: true });
    return { context: createPomContext({ tomRoot: root, host, attentionFolder: path.join(root, 'attention') }), root };
}

const turn = (id: string, time: string, host = 'mbp') => ({
    id, time, host, session: 'default@default', profile: 'opus', model: 'claude-opus-5-5',
    prompt: 'Do it.\n<!--tom-trail-end-->', answer: 'Done.',
});

test('AIOMTSAPI-JNL-1: a host trail entry is appended to its own host\'s file; markers in the text are escaped', () => {
    const { context } = workspace();
    const seen: JournalWriteResult[] = [];
    assert.equal(appendHostTrailEntry(context, 'demo', turn('a1', '2027-01-01T10:00:00.000Z'), { listener: (r) => seen.push(r) }).ok, true);
    assert.equal(appendHostTrailEntry(context, 'demo', turn('a2', '2027-01-01T11:00:00.000Z')).ok, true);
    const text = fs.readFileSync(hostTrailFile(context, 'demo'), 'utf8');
    assert.equal(text, formatHostTrailEntry(turn('a1', '2027-01-01T10:00:00.000Z')) + formatHostTrailEntry(turn('a2', '2027-01-01T11:00:00.000Z')));
    assert.match(text, /^Do it\.\n\\<!--tom-trail-end-->$/m);
    assert.deepEqual(parseHostTrailText(text).map((e) => [e.id, e.prompt]), [['a1', 'Do it.\n<!--tom-trail-end-->'], ['a2', 'Do it.\n<!--tom-trail-end-->']]);
    assert.equal(seen.length, 1);
    assert.deepEqual([...readHostTrails(context, 'demo').keys()], ['mbp']);
});

test('AIOMTSAPI-JNL-2: one writer per host: another host\'s entry and an invalid entry are refused, nothing written', () => {
    const { context } = workspace();
    assert.equal(appendHostTrailEntry(context, 'demo', turn('b1', '2027-01-01T10:00:00.000Z', 'bomber')).code, 'notOwnHost');
    assert.equal(appendHostTrailEntry(context, 'demo', { ...turn('b2', '2027-01-01T10:00:00.000Z'), session: 'no spaces allowed' }).code, 'invalid');
    assert.equal(fs.existsSync(hostTrailFile(context, 'demo')), false);
});

test('AIOMTSAPI-JNL-3: the trail is trimmed to maxEntries, only turns the history watermark covers go', () => {
    const { context } = workspace();
    for (let i = 1; i <= 4; i++) appendHostTrailEntry(context, 'demo', turn(`t${i}`, `2027-01-0${i}T10:00:00.000Z`));
    assert.equal(trimHostTrail(context, 'demo', 2), 0, 'no watermark, nothing goes');
    fs.writeFileSync(path.join(context.aiFolder, 'quests', 'demo', 'history', 'history.watermark.json'), JSON.stringify({ hosts: { mbp: '2027-01-01T12:00:00.000Z' } }));
    assert.equal(trimHostTrail(context, 'demo', 2), 1, 'only t1 is covered');
    assert.deepEqual(readHostTrail(context, 'demo').entries.map((e) => e.id), ['t2', 't3', 't4']);
});

test('AIOMTSAPI-JNL-4: a damaged block and a run of stray lines are read as problems, the blocks around them are read; the strict parse refuses them', () => {
    const { context } = workspace();
    const badHead = formatHostTrailEntry(turn('t2', '2027-01-01T11:00:00.000Z')).replace(/^<!--tom-trail-turn \{/, '<!--tom-trail-turn {broken');
    const noEnd = formatHostTrailEntry(turn('t3', '2027-01-01T12:00:00.000Z')).replace('Done.\n<!--tom-trail-end-->', 'Done.');
    const text = formatHostTrailEntry(turn('t1', '2027-01-01T10:00:00.000Z')) + 'stray line\n' + badHead + noEnd + formatHostTrailEntry(turn('t4', '2027-01-01T13:00:00.000Z'));
    fs.mkdirSync(path.dirname(hostTrailFile(context, 'demo')), { recursive: true });
    fs.writeFileSync(hostTrailFile(context, 'demo'), text);
    const read = readHostTrail(context, 'demo');
    assert.deepEqual(read.entries.map((e) => e.id), ['t1', 't4']);
    const lineOf = (needle: string): number => text.split('\n').findIndex((l) => l.includes(needle)) + 1;
    assert.deepEqual(read.problems.map((p) => [p.code, p.line, p.path]), [
        ['parse', lineOf('stray line'), hostTrailFile(context, 'demo')],
        ['parse', lineOf('{broken'), hostTrailFile(context, 'demo')],
        ['parse', lineOf('"id":"t3"'), hostTrailFile(context, 'demo')],
    ]);
    assert.throws(() => parseHostTrailText(text), new RegExp(`line ${lineOf('stray line')}: a line outside an entry block`));
    assert.equal(trimHostTrail(context, 'demo', 1), 0, 'a trail with a damaged block is never rewritten');
});

const question = {
    id: 'q1', kind: 'question', time: '2027-01-01T10:00:00.000Z', host: 'mbp', tool: 'tomAi_askUser', title: 'Which one?',
    questions: ['Pick a or b.'], choices: ['a', 'b'],
};
const answer = { id: 'a1', kind: 'answer', time: '2027-01-01T10:05:00.000Z', host: 'mbp', questionId: 'q1', answer: 'b\nbecause', source: 'vscode' };

test('AIOMTSAPI-JNL-9: a Q&A journal block whose metadata does not read, or that its class refuses, is a problem; the others are read', () => {
    const { context } = workspace();
    const file = qaJournalFile(context, 'demo');
    const good = (id: string, time: string): Record<string, unknown> => ({ ...question, id, time });
    appendQaJournalEntries(context, 'demo', [good('q1', '2027-01-01T10:00:00.000Z')]);
    fs.appendFileSync(file, '<!-- qa {broken json} -->\n### x\n\n#### Question 1\n\n> lost\n\n<!-- qa {"id":"q2","kind":"shout","time":"2027-01-01T11:00:00.000Z","host":"mbp"} -->\n\n');
    appendQaJournalEntries(context, 'demo', [good('q3', '2027-01-01T12:00:00.000Z')]);
    const read = readQaJournal(context, 'demo');
    assert.deepEqual(read.entries.map((e) => e.id), ['q1', 'q3']);
    assert.deepEqual(read.problems.map((p) => p.code), ['parse', 'enumValue']);
    assert.throws(() => readQaJournalTextStrict(fs.readFileSync(file, 'utf8')), /metadata JSON does not parse/);
});

test('AIOMTSAPI-JNL-5: the Q&A journal: the preamble once when created, blocks appended, read back by every host', () => {
    const { context } = workspace();
    assert.equal(appendQaJournalEntries(context, 'demo', [question]).ok, true);
    assert.equal(appendQaJournalEntries(context, 'demo', [answer]).ok, true);
    const text = fs.readFileSync(qaJournalFile(context, 'demo'), 'utf8');
    assert.ok(text.startsWith(qaJournalHeader('demo', 'mbp')));
    assert.equal(text.split('# Q&A — demo').length, 2, 'the preamble is written once');
    assert.match(text, /#### Answer\n\n> b\n> because\n/);
    const read = readQaJournal(context, 'demo');
    assert.deepEqual(read.problems, []);
    assert.deepEqual(read.entries.map((e) => [e.id, e.kind, e.answer ?? null]), [['q1', 'question', null], ['a1', 'answer', 'b\nbecause']]);
    assert.deepEqual([...readQaJournals(context, 'demo').keys()], ['mbp']);
    assert.equal(appendQaJournalEntries(context, 'demo', [{ ...question, id: 'q2', host: 'bomber' }]).code, 'notOwnHost');
    assert.equal(appendQaJournalEntries(context, 'demo', [{ ...question, id: 'q3', kind: 'rumour' }]).code, 'invalid');
    assert.equal(readQaJournal(context, 'demo').entries.length, 2);
});

const ask = { id: 'q-ask_1', kind: 'question' as const, run: 'default', tool: 'tomAi_askUser', time: '2027-01-01T10:00:00.000Z', title: 'Which one? (a/b)', questions: ['Pick one.'] };

test('AIOMTSAPI-JNL-6: a Q&A trail record: created exclusively with the Tom root\'s schema line; a taken name gets -2', () => {
    const { context } = workspace();
    const first = writeQaTrailRecord(context, 'demo', ask);
    assert.equal(first.ok, true, first.error);
    const second = writeQaTrailRecord(context, 'demo', { ...ask, id: 'q-ask_2' });
    assert.match(path.basename(first.path), /^\d{8}_\d{6}_Which-one-a-b\.qa\.yaml$/);
    assert.equal(path.basename(second.path), path.basename(first.path).replace('.qa.yaml', '-2.qa.yaml'));
    const text = fs.readFileSync(first.path, 'utf8');
    assert.equal(text.split('\n')[0], '# yaml-language-server: $schema=../../../../.tom/json-schema/ai/qa-trail.schema.json');
    assert.match(text, /^format: tom-qa-trail\nformatVersion: 1\nid: q-ask_1\nkind: question\nstatus: open\nquest: demo\nhost: mbp\n/m);
    assert.deepEqual(readQaTrail(context, 'demo').map((r) => r.record?.id).sort(), ['q-ask_1', 'q-ask_2']);
});

test('AIOMTSAPI-JNL-7: the schema line from the real folder through an _ai link; a .tom without tom_root.yaml is passed over', () => {
    const { context, root } = workspace();
    const ws = path.join(root, 'workspaces', 'one');
    fs.mkdirSync(path.join(ws, '.tom'), { recursive: true }); // a .tom without tom_root.yaml, like ~/.tom
    fs.symlinkSync(path.join(root, '_ai'), path.join(ws, '_ai'));
    const viaLink = createPomContext({ tomRoot: ws, host: 'mbp', attentionFolder: path.join(root, 'attention') });
    const done = writeQaTrailRecord(viaLink, 'demo', ask);
    assert.equal(fs.readFileSync(done.path, 'utf8').split('\n')[0], '# yaml-language-server: $schema=../../../../.tom/json-schema/ai/qa-trail.schema.json');
    const bare = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-noroot-'));
    assert.equal(qaTrailSchemaLine(bare), undefined);
    void context;
});

test('AIOMTSAPI-JNL-8: a record is completed in place by its host only; an invalid patch writes nothing; prune keeps the newest', () => {
    const { context } = workspace();
    const file = writeQaTrailRecord(context, 'demo', ask).path;
    const done = updateQaTrailRecord(context, 'demo', 'q-ask_1', { status: 'answered', answer: { text: 'a', by: 'vscode', at: '2027-01-01T10:01:00.000Z' } });
    assert.equal(done.ok, true, done.error);
    assert.equal(done.path, file);
    assert.equal(readQaTrail(context, 'demo')[0].record?.status, 'answered');
    const before = fs.readFileSync(file, 'utf8');
    assert.equal(updateQaTrailRecord(context, 'demo', 'q-ask_1', { status: 'pondering' }).code, 'invalid');
    assert.equal(fs.readFileSync(file, 'utf8'), before);
    const bomber = createPomContext({ tomRoot: context.tomRoot, host: 'bomber', attentionFolder: context.attentionFolder });
    assert.equal(updateQaTrailRecord(bomber, 'demo', 'q-ask_1', { status: 'closed' }).code, 'missing');
    assert.equal(writeQaTrailRecord(context, 'demo', { ...ask, host: 'bomber' }).code, 'notOwnHost');
    writeQaTrailRecord(bomber, 'demo', { ...ask, id: 'q-b1', time: '2027-01-02T10:00:00.000Z' });
    writeQaTrailRecord(context, 'demo', { ...ask, id: 'q-ask_3', time: '2027-01-03T10:00:00.000Z' });
    assert.equal(pruneQaTrail(context, 'demo', 1), 1, 'this host\'s oldest goes, another host\'s file stays');
    assert.deepEqual(fs.readdirSync(qaTrailFolder(context, 'demo')).length, 2);
    assert.deepEqual(readQaTrail(context, 'demo').map((r) => r.record?.id).sort(), ['q-ask_3', 'q-b1']);
});

test('AIOMTSAPI-JNL-10: trail records of the same second are read and pruned in the order they were written', () => {
    const { context } = workspace();
    const time = '2027-01-01T10:00:00.000Z';
    for (let i = 1; i <= 11; i++) {
        assert.equal(writeQaTrailRecord(context, 'demo', { ...ask, id: `r${i}`, title: 'Same second', time }).ok, true);
    }
    assert.deepEqual(readQaTrail(context, 'demo').map((r) => r.record?.id), ['r1', 'r2', 'r3', 'r4', 'r5', 'r6', 'r7', 'r8', 'r9', 'r10', 'r11']);
    assert.equal(pruneQaTrail(context, 'demo', 9), 2);
    assert.deepEqual(readQaTrail(context, 'demo').map((r) => r.record?.id), ['r3', 'r4', 'r5', 'r6', 'r7', 'r8', 'r9', 'r10', 'r11']);
    const names = ['x-10.qa.yaml', 'x.qa.yaml', 'x-2.qa.yaml', 'x-9.qa.yaml', 'w.qa.yaml'];
    assert.deepEqual([...names].sort(compareQaTrailFileNames), ['w.qa.yaml', 'x.qa.yaml', 'x-2.qa.yaml', 'x-9.qa.yaml', 'x-10.qa.yaml']);
});

test('AIOMTSAPI-JNL-12: a record whose time does not parse is named by the caller\'s now', () => {
    const { context } = workspace();
    const now = new Date('2026-01-02T03:04:05.000Z');
    const written = writeQaTrailRecord(context, 'demo', { ...ask, id: 'q-undated', time: 'not a time', title: 'Undated' }, { now });
    assert.equal(written.ok, true, written.error);
    assert.equal(path.basename(written.path), `${qaTrailTimestamp(now)}_Undated.qa.yaml`);
});
