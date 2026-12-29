/**
 * The TypeScript driver, held to the same self-test as the Dart driver:
 *   AIOMC-CT-1..5  the case-table format (the shared findings of the invalid tables, JSON Pointers, file names)
 *   AIOMC-RUN-1..5 the runner (every operation of the toy concept, skipped and failed cases, the suite's own tables)
 */

import test, { describe } from 'node:test';
import assert from 'node:assert/strict';
import * as fs from 'fs';
import * as os from 'os';
import * as path from 'path';

import {
    CaseEdit, ConceptDocument, ConceptImplementation, ConformanceRejection, ConformanceSuite,
    conceptOfTableFile, isJsonPointer, readCaseTables, tsConceptImplementations,
} from '../src/index';

const DRIVER_ROOT = path.resolve(__dirname, '..', '..');
const SELFTEST = path.resolve(DRIVER_ROOT, '..', 'selftest');
const SUITE = path.resolve(DRIVER_ROOT, '..', '..');
const SELFTEST_ROOTS = { fixturesRoot: path.join(SELFTEST, 'fixtures'), expectedRoot: path.join(SELFTEST, 'expected') };

/** The self-test's toy concept: a JSON record whose `status` is `open` or `done`, written canonically. */
class SampleImplementation implements ConceptImplementation {
    read(text: string): ConceptDocument {
        const record = JSON.parse(text) as Record<string, unknown>;
        if (record.status !== 'open' && record.status !== 'done') {
            throw new ConformanceRejection('enumValue', '/status', `status ${String(record.status)}`);
        }
        return {
            toJson: () => record,
            applyEdit: (edit: CaseEdit) => {
                if (edit.op !== 'set') { throw new ConformanceRejection('editUnsupported', edit.path); }
                record[edit.path.slice(1)] = edit.value;
            },
            write: () => `${JSON.stringify(Object.fromEntries(Object.keys(record).sort().map((k) => [k, record[k]])), null, 2)}\n`,
        };
    }
}

const sample = new Map<string, ConceptImplementation>([['sample', new SampleImplementation()]]);

function tempSuite(prefix: string): string {
    return fs.mkdtempSync(path.join(os.tmpdir(), prefix));
}

describe('case tables', () => {
    test("AIOMC-CT-1: the self-test's invalid tables give exactly the shared findings, in order", () => {
        const expected = JSON.parse(fs.readFileSync(path.join(SELFTEST, 'invalid_expected.json'), 'utf8')) as Record<string, unknown>;
        const tables = readCaseTables(path.join(SELFTEST, 'invalid'), SELFTEST_ROOTS);
        assert.deepEqual(tables.map((t) => t.file), Object.keys(expected).sort());
        for (const t of tables) {
            assert.ok(t.errors.length > 0, t.file);
            assert.deepEqual(t.errors.map((e) => ({ case: e.caseId, code: e.code })), expected[t.file], t.file);
        }
    });

    test("AIOMC-CT-2: the self-test's sample table is valid, with every case parsed", () => {
        const tables = readCaseTables(path.join(SELFTEST, 'cases'), SELFTEST_ROOTS);
        assert.equal(tables.length, 1);
        const t = tables[0];
        assert.deepEqual(t.errors, []);
        assert.deepEqual([t.model, t.concept], ['pom', 'sample']);
        assert.deepEqual(t.cases.map((c) => c.op), ['read', 'roundTrip', 'roundTrip', 'edit', 'reject']);
        assert.deepEqual([t.cases[3].edits[0].op, t.cases[3].edits[0].path, t.cases[3].edits[0].value], ['set', '/status', 'done']);
        assert.deepEqual(t.cases[4].error, { code: 'enumValue', path: '/status' });
    });

    test('AIOMC-CT-3: JSON Pointers', () => {
        for (const ok of ['', '/', '/a', '/a/0/b', '/a~0b', '/a~1b']) { assert.equal(isJsonPointer(ok), true, ok); }
        for (const bad of ['a', 'a/b', '/a~2', '/a~']) { assert.equal(isJsonPointer(bad), false, bad); }
    });

    test('AIOMC-CT-4: the concept of a table file', () => {
        assert.equal(conceptOfTableFile('todo_cases.json'), 'todo');
        assert.equal(conceptOfTableFile('fleet_file_cases.json'), 'fleet_file');
        assert.equal(conceptOfTableFile('todo.json'), null);
    });

    test('AIOMC-CT-5: a missing cases folder gives no tables', () => {
        assert.deepEqual(readCaseTables(path.join(SELFTEST, 'no_such_folder')), []);
    });
});

describe('runner', () => {
    test("AIOMC-RUN-1: every case of the self-test's sample table passes", () => {
        const report = new ConformanceSuite(SELFTEST).run(sample);
        assert.deepEqual(report.invalidTables, []);
        assert.deepEqual(report.cases.map((c) => `${c.case} ${c.result} ${c.detail}`), [
            'sample-read pass ',
            'sample-round-trip pass ',
            'sample-round-trip-canonical pass ',
            'sample-edit-status pass ',
            'sample-reject-status pass ',
        ]);
        assert.equal(report.passed, true);
        assert.equal(report.summary, '5 case(s): 5 pass, 0 fail, 0 skipped; 0 invalid table(s)');
    });

    test('AIOMC-RUN-2: a concept without an implementation has its cases skipped, not failed', () => {
        const report = new ConformanceSuite(SELFTEST).run(new Map());
        assert.deepEqual([...new Set(report.cases.map((c) => `${c.result} ${c.detail}`))], ['skipped noImplementation']);
        assert.equal(report.passed, true);
    });

    test('AIOMC-RUN-3: a wrong result fails its case and the run, with a reason', () => {
        const tmp = tempSuite('aiomc_run3_');
        try {
            for (const dir of ['fixtures', 'expected', 'cases']) {
                fs.cpSync(path.join(SELFTEST, dir), path.join(tmp, dir), { recursive: true });
            }
            fs.writeFileSync(path.join(tmp, 'expected', 'pom', 'sample', 'record.json.json'), '{"a":"y"}\n');
            fs.writeFileSync(path.join(tmp, 'fixtures', 'pom', 'sample', 'bad-status.json'), '{"status":"open"}\n');
            const report = new ConformanceSuite(tmp).run(sample);
            const failed = new Map(report.cases.filter((c) => c.result === 'fail').map((c) => [c.case, c.detail]));
            assert.deepEqual([...failed.keys()], ['sample-read', 'sample-reject-status']);
            assert.match(failed.get('sample-read') ?? '', /^read gave /);
            assert.match(failed.get('sample-reject-status') ?? '', /accepted the file/);
            assert.equal(report.passed, false);
            assert.equal(report.toJsonLines().split('\n').length, 5);
        } finally {
            fs.rmSync(tmp, { recursive: true, force: true });
        }
    });

    test('AIOMC-RUN-4: an invalid table fails the run and is reported, not run', () => {
        const tmp = tempSuite('aiomc_run4_');
        try {
            fs.mkdirSync(path.join(tmp, 'cases'));
            fs.copyFileSync(path.join(SELFTEST, 'invalid', 'header_cases.json'), path.join(tmp, 'cases', 'header_cases.json'));
            const report = new ConformanceSuite(tmp).run(new Map());
            assert.deepEqual(report.cases, []);
            assert.equal(report.invalidTables[0].file, 'header_cases.json');
            assert.equal(report.passed, false);
            assert.match(report.toJsonLines().split('\n')[0], /"result":"invalid"/);
        } finally {
            fs.rmSync(tmp, { recursive: true, force: true });
        }
    });

    test("AIOMC-RUN-5: the suite's own case tables are valid and none fails", () => {
        const report = new ConformanceSuite(SUITE).run(tsConceptImplementations());
        console.log(report.summary);
        if (report.cases.length > 0 || report.invalidTables.length > 0) { console.log(report.toJsonLines()); }
        assert.deepEqual(report.invalidTables, [], report.toJsonLines());
        assert.equal(report.count('fail'), 0, report.toJsonLines());
    });
});
