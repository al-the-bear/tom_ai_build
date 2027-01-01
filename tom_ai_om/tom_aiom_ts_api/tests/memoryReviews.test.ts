/**
 * Memory and review records in the `records` module (AIOMTSAPI-MEM-*, AIOMTSAPI-REV-*): sections replaced where they
 * stand, facts and candidates merged newest first, candidates only by their host, review records rendered and read.
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import { createPomContext, PomContext } from '../src/context';
import {
    addMemoryCandidates,
    addMemoryFacts,
    candidatesFileName,
    deleteMemoryFile,
    listMemoryFiles,
    listReviewRounds,
    memoryFile,
    readMemoryCandidates,
    readMemoryCurated,
    readReviewRecord,
    removeMemoryCandidates,
    replaceMemorySection,
    reviewFile,
    writeReviewRecord,
} from '../src/records';

function quest(): PomContext {
    const root = fs.mkdtempSync(path.join(os.tmpdir(), 'aiom-memory-'));
    fs.mkdirSync(path.join(root, '_ai', 'quests', 'demo'), { recursive: true });
    return createPomContext({ tomRoot: root, host: 'MBP.local', attentionFolder: path.join(root, 'attention') });
}

const read = (file: string): string => fs.readFileSync(file, 'utf8');

test('AIOMTSAPI-MEM-1: a section is replaced where it stands; a new one goes at the end; a fenced ## is no heading', () => {
    const context = quest();
    const file = memoryFile(context, 'demo', 'facts.md');
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, 'Preamble.\n\n## Build\n\nOld build notes.\n\n## Tests\n\n```md\n## not a heading\n```\n');
    assert.equal(replaceMemorySection(context, 'demo', 'facts.md', 'Build', 'New build notes.').ok, true);
    assert.equal(read(file), 'Preamble.\n\n## Build\n\nNew build notes.\n\n## Tests\n\n```md\n## not a heading\n```\n');
    assert.equal(replaceMemorySection(context, 'demo', 'facts.md', 'Release', 'Tag after publishing.').ok, true);
    assert.ok(read(file).endsWith('```\n\n## Release\n\nTag after publishing.\n'));
    const curated = readMemoryCurated(context, 'demo');
    assert.deepEqual(curated.sections.map((s) => s.heading ?? null), [null, 'Build', 'Tests', 'Release']);
    assert.match(curated.sections[2].body, /## not a heading/);
    // A section holding a fenced `##` line is replaced as a whole, the fence with it.
    fs.writeFileSync(file, '## Tests\n\n```md\n## not a heading\n```\n\n## Next\n\nKept.\n');
    assert.equal(replaceMemorySection(context, 'demo', 'facts.md', 'Tests', 'Replaced.').ok, true);
    assert.equal(read(file), '## Tests\n\nReplaced.\n\n## Next\n\nKept.\n');
});

test('AIOMTSAPI-MEM-2: facts merged with the file\'s, deduplicated and newest first, stamped by this host', () => {
    const context = quest();
    const file = memoryFile(context, 'demo', 'facts-opus.md');
    assert.equal(addMemoryFacts(context, 'demo', 'facts-opus.md', ['- Uses tabs.'], { now: new Date('2027-01-01T10:00:00.000Z') }).ok, true);
    assert.equal(addMemoryFacts(context, 'demo', 'facts-opus.md', ['Prefers terse commits.\n- 2027-01-01T10:00:00.000Z [MBP.local] Uses tabs.'], { now: new Date('2027-01-02T10:00:00.000Z') }).ok, true);
    assert.equal(read(file), '- 2027-01-02T10:00:00.000Z [MBP.local] Prefers terse commits.\n- 2027-01-01T10:00:00.000Z [MBP.local] Uses tabs.\n');
    assert.deepEqual(readMemoryCurated(context, 'demo', 'facts-opus.md').factEntries.map((f) => f.text), ['Prefers terse commits.', 'Uses tabs.']);
});

test('AIOMTSAPI-MEM-3: candidates in this host\'s file, naming session and curated file; removed when promoted', () => {
    const context = quest();
    assert.equal(candidatesFileName('MBP.local'), 'candidates.mbp_local.md');
    assert.equal(addMemoryCandidates(context, 'demo', ['The build needs Java 21.'], { session: 'default@r1', targetFile: 'facts-java.md', now: new Date('2027-01-01T10:00:00.000Z') }).ok, true);
    assert.equal(addMemoryCandidates(context, 'demo', ['Another fact.'], { now: new Date('2027-01-01T11:00:00.000Z') }).ok, true);
    const file = memoryFile(context, 'demo', 'candidates.mbp_local.md');
    assert.equal(read(file), '- 2027-01-01T11:00:00.000Z [MBP.local] {session= file=facts.md} Another fact.\n- 2027-01-01T10:00:00.000Z [MBP.local] {session=default@r1 file=facts-java.md} The build needs Java 21.\n');
    const entries = readMemoryCandidates(context, 'demo').entries;
    assert.deepEqual(entries.map((e) => [e.session ?? null, e.targetFile, e.text]), [[null, 'facts.md', 'Another fact.'], ['default@r1', 'facts-java.md', 'The build needs Java 21.']]);
    assert.equal(removeMemoryCandidates(context, 'demo', (c) => c.targetFile === 'facts.md').ok, true);
    assert.equal(read(file), '- 2027-01-01T10:00:00.000Z [MBP.local] {session=default@r1 file=facts-java.md} The build needs Java 21.\n');
    fs.writeFileSync(memoryFile(context, 'demo', 'facts.md'), '## A\n\nx\n');
    assert.deepEqual(listMemoryFiles(context, 'demo'), ['facts.md', 'candidates.mbp_local.md']);
    deleteMemoryFile(context, 'demo', 'facts.md');
    assert.deepEqual(listMemoryFiles(context, 'demo'), ['candidates.mbp_local.md']);
    assert.throws(() => memoryFile(context, 'demo', '../escape.md'));
});

const RECORD = {
    unit: '05a_agkit', quest: 'demo', round: 1, verdict: 'failed', at: '2027-01-01T10:00:00.000Z', by: 'reviewer',
    ranges: [{ repository: 'tom_ai_build', on: 'branch', branch: 'ai_build_api_migration', from: '5dfc6fc4ab', to: '3a5e36ee09', commits: 3, byOthers: 1 }],
    checks: [{ check: 'tests', result: 'failed', note: 'one | red' }, { check: 'scope', result: 'passed' }],
    findings: [{ id: 'R1-1', severity: 'blocking', repository: 'tom_ai_build', check: 'tests', text: 'A test fails.', change: 'Fix it.' }],
};

test('AIOMTSAPI-REV-1: a review record is written as the extension writes it and read back; an invalid one writes nothing', () => {
    const context = quest();
    assert.equal(writeReviewRecord(context, RECORD).ok, true);
    const text = read(reviewFile(context, 'demo', '05a_agkit', 1));
    assert.match(text, /^# Review round 1 of 05a_agkit\n\n- \*\*Quest:\*\* demo\n- \*\*Verdict:\*\* failed\n- \*\*Recorded:\*\* 2027-01-01T10:00:00\.000Z by reviewer\n/);
    assert.match(text, /- `tom_ai_build` \(branch ai_build_api_migration\): `5dfc6fc4ab\.\.3a5e36ee09`, 3 commits, 1 by others\n/);
    assert.match(text, /\| 4 \| tests \| failed \| one \\\| red \|\n/);
    assert.match(text, /- \*\*R1-1\*\* \(blocking, tom_ai_build, tests\): A test fails\.\n {2}- Required change: Fix it\.\n/);
    const back = readReviewRecord(context, 'demo', '05a_agkit', 1);
    assert.deepEqual(back.problems, []);
    assert.equal(back.record?.checks.find((c) => c.check === 'tests')?.note, 'one | red');
    assert.deepEqual(listReviewRounds(context, 'demo', '05a_agkit'), [1]);
    assert.equal(writeReviewRecord(context, { ...RECORD, round: 2, verdict: 'maybe' }).code, 'invalid');
    assert.deepEqual(listReviewRounds(context, 'demo', '05a_agkit'), [1]);
    assert.equal(readReviewRecord(context, 'demo', '05a_agkit', 3).problems[0].code, 'missing');
});
