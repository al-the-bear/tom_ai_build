/**
 * Every YAML writer of the API writes a value as text that parses back as that value (AIOMTSAPI-YRT-*).
 *
 * npm `yaml` 2.9.1 writes some strings as text that parses back as another string: a folded block whose first line is
 * more-indented, a folded block holding a whitespace-only line, double quotes with a single-space line between line
 * breaks, a whitespace-only value. The API takes `yaml` from the fork `al-the-bear/tom_yaml` (tag `v2.9.1-tom.1`),
 * which fixes `stringify()`; `yaml-npm` is npm's 2.9.1, the reference the fork must equal wherever 2.9.1 is right.
 *
 * `fixtures/yaml_round_trip/departures.json` holds the three strings the Dart POM's tests found (tom_aibuild_base
 * `test/fixtures/yaml_folding/departures.json`): the document and npm's text that does not parse back.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';
import { parse, stringify } from 'yaml';
import * as npmYaml from 'yaml-npm';

import { LOCAL_STATE_KINDS, readChatVariables, readLocalState, setChatVariables, updateLocalState } from '../src/chatVariables';
import { createPomContext, PomContext } from '../src/context';
import {
    queueInboxFileName,
    readQueueEntry,
    readQueueInboxFile,
    renderQueueEntry,
    renderQueueInboxItem,
    writeQueueEntry,
    writeQueueInboxItem,
} from '../src/queue';
import { editYamlText } from '../src/yamlEdit';

interface Departure {
    readonly doc: { t: string };
    readonly npm: string;
}

const DEPARTURES = JSON.parse(
    fs.readFileSync(path.join(__dirname, '..', '..', 'tests', 'fixtures', 'yaml_round_trip', 'departures.json'), 'utf8'),
) as Departure[];

/** The departures' strings and the other strings 2.9.1 loses: a whitespace-only value, a leading space. */
const LOST_BY_NPM: readonly string[] = [...DEPARTURES.map((d) => d.doc.t), ' \n', ' \t\n', '  a\n  b'];

function machine(): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-yaml-'));
    fs.mkdirSync(path.join(root, '_ai'), { recursive: true });
    return createPomContext({ tomRoot: root, host: 'MBP.local', attentionFolder: path.join(root, 'attention') });
}

const NOW = new Date('2027-01-01T10:00:00.000Z');

test('AIOMTSAPI-YRT-1: the fixture is what 2.9.1 gets wrong: its text parses back as another value', () => {
    assert.equal(DEPARTURES.length, 3);
    for (const d of DEPARTURES) {
        assert.equal(npmYaml.stringify(d.doc, { lineWidth: 120 }), d.npm, '2.9.1 writes the recorded text');
        assert.notDeepEqual(npmYaml.parse(d.npm), d.doc);
        assert.deepEqual(parse(stringify(d.doc, { lineWidth: 120 })), d.doc, 'the fork keeps the value');
    }
});

test('AIOMTSAPI-YRT-2: a queue entry and an inbox item keep every such text', () => {
    const context = machine();
    LOST_BY_NPM.forEach((text, i) => {
        const entry = {
            meta: { id: `e${i}`, quest: 'demo', status: 'pending', 'main-prompt': 'P1' },
            'prompt-queue': [{ id: 'P1', name: 'Main Prompt', type: 'main', 'prompt-text': text }],
        };
        assert.deepEqual(parse(renderQueueEntry(entry)), entry);
        const name = `mbp_local_ws_270101_10000${i}_demo.prompt.entry.queue.yaml`;
        assert.equal(writeQueueEntry(context, name, entry, { now: NOW }).ok, true);
        const read = readQueueEntry(context, name);
        assert.deepEqual(read.problems, []);
        assert.equal((read.json as { 'prompt-queue': { 'prompt-text': string }[] })['prompt-queue'][0]['prompt-text'], text);

        const item = { inbox: 1, from: { quest: 'sender', 'window-id': 'w1', host: 'mbp', 'sent-at': '2027-01-01T10:00:00.000Z' }, text };
        assert.deepEqual(parse(renderQueueInboxItem(item)), item);
        const written = writeQueueInboxItem(context, queueInboxFileName('MBP.local', 'ws', NOW, `k${i}`), item);
        assert.equal(written.ok, true, written.error);
        assert.equal((readQueueInboxFile(written.path as string).json as { text: string }).text, text);
    });
});

test('AIOMTSAPI-YRT-3: the chat variables and the panel state (locked whole-file writes) keep every such text', () => {
    const context = machine();
    LOST_BY_NPM.forEach((text, i) => {
        assert.equal(setChatVariables(context, 'ws', { [`note${i}`]: text }, { source: 'agent', now: NOW }).ok, true);
        assert.equal((readChatVariables(context, 'ws').json as { custom: Record<string, string> }).custom[`note${i}`], text);

        const done = updateLocalState(context, LOCAL_STATE_KINDS.promptPanel, [`ws${i}`, 'anthropic'], () => ({ section: 'anthropic', text }));
        assert.equal(done.ok, true, done.error);
        assert.equal((readLocalState(context, LOCAL_STATE_KINDS.promptPanel, `ws${i}`, 'anthropic').json as { text: string }).text, text);
    });
});

test('AIOMTSAPI-YRT-4: a record\'s document edit keeps every such text', () => {
    for (const text of LOST_BY_NPM) {
        const edited = editYamlText('# a record\nid: r1\nnote: short\n', [{ op: 'set', path: ['note'], value: text }]);
        assert.deepEqual(parse(edited), { id: 'r1', note: text });
        assert.ok(edited.startsWith('# a record\nid: r1\n'), 'the rest of the file stays');
    }
});

// ── The random comparison with 2.9.1 ─────────────────────────────────────────────────────────────────────────────

/** A deterministic generator of strings rich in what the fold and the quoting look at. */
function randomStrings(seed: number): () => string {
    let s = seed;
    const rnd = (): number => (s = (s * 1103515245 + 12345) % 2147483648) / 2147483648;
    const pick = <T>(a: readonly T[]): T => a[Math.floor(rnd() * a.length)];
    const words = ['a', 'bb', 'ccc', 'dddd', ' ', ' ', ' '];
    const atoms = ['word', 'x'.repeat(30), '  ', '   ', '\t', '\n', '\n\n', '\n  ', '\n \n', ' \n ', ': ', '#', '"', "'", '\\', '\u0007', '%', '---', '|', '>', ' \n', '\n ', '0'];
    return () => {
        const n = Math.floor(rnd() * (rnd() < 0.4 ? 160 : 30));
        let out = rnd() < 0.2 ? pick([' ', '  ', '\t', '\n ', ' \n']) : '';
        for (let i = 0; i < n; i++) out += rnd() < 0.6 ? pick(words) : pick(atoms);
        return out;
    };
}

const reads = (lib: typeof npmYaml, text: string, value: unknown): boolean => {
    try {
        return JSON.stringify(lib.parse(text)) === JSON.stringify(value);
    } catch {
        return false;
    }
};

test('AIOMTSAPI-YRT-5: random values at the widths the writers use: the fork never loses one, and writes 2.9.1\'s text wherever 2.9.1\'s parses back', () => {
    const next = randomStrings(4242);
    const shapes: ((s: string) => unknown)[] = [(s) => ({ t: s }), (s) => ({ a: { b: s } }), (s) => ({ list: [s, { k: s }] })];
    let npmLost = 0;
    for (let i = 0; i < 1500; i++) {
        const value = shapes[i % shapes.length](next());
        for (const lineWidth of [0, 80, 120]) {
            const fork = stringify(value, { lineWidth });
            const npm = npmYaml.stringify(value, { lineWidth });
            assert.ok(reads(npmYaml, fork, value), `the fork loses ${JSON.stringify(value)} at width ${lineWidth}: ${JSON.stringify(fork)}`);
            if (reads(npmYaml, npm, value)) assert.equal(fork, npm, `width ${lineWidth}: ${JSON.stringify(value)}`);
            else npmLost++;
        }
    }
    assert.ok(npmLost > 0, 'the input reaches the cases 2.9.1 gets wrong');
});
