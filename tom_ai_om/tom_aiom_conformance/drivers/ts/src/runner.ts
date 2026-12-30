/** Runs the case tables of the conformance suite against the TypeScript side's concept implementations. */

import * as fs from 'fs';
import * as path from 'path';

import { CaseEdit, CaseTable, ConformanceCase, readCaseTables } from './caseTable';

/** Thrown by a reader that refuses an invalid file: the error code and the JSON Pointer of the refused field. */
export class ConformanceRejection extends Error {
    constructor(readonly code: string, readonly path: string, message = '') {
        super(`ConformanceRejection(${code} at "${path}"${message ? `: ${message}` : ''})`);
    }
}

/** A file read by a concept's reader: its record in the definition's JSON form, edits, and the file written back. */
export interface ConceptDocument {
    toJson(): unknown;
    /** Applies `edit`; throws ConformanceRejection when the edit is refused. */
    applyEdit(edit: CaseEdit): void;
    write(): string;
}

/** What a language provides for one concept: its reader (`text` with its line endings kept). */
export interface ConceptImplementation {
    read(text: string): ConceptDocument;
    /**
     * Whether the implementation runs cases of operation `op` (`read`, `roundTrip`, `edit`, `reject`); absent: every
     * one. A case of an operation it does not run yet is reported skipped (`noImplementation`), like a concept without
     * an implementation.
     */
    supports?(op: string): boolean;
}

/** The outcome of a case. */
export type CaseResult = 'pass' | 'fail' | 'skipped';

/** One line of the report, in the shared format. */
export interface CaseReport {
    readonly table: string;
    readonly case: string;
    readonly op: string;
    readonly result: CaseResult;
    readonly detail: string;
}

/** The report of a run: the invalid tables and one line per case. */
export class ConformanceReport {
    constructor(readonly invalidTables: readonly CaseTable[], readonly cases: readonly CaseReport[]) {}

    count(result: CaseResult): number { return this.cases.filter((c) => c.result === result).length; }

    /** Whether no table is invalid and no case failed. */
    get passed(): boolean { return this.invalidTables.length === 0 && this.count('fail') === 0; }

    /** The report as JSON lines: the invalid tables' findings, then the cases. */
    toJsonLines(): string {
        return [
            ...this.invalidTables.flatMap((t) => t.errors.map((e) => JSON.stringify({
                table: t.file, case: e.caseId, result: 'invalid', detail: e.caseId === null ? `${e.code}: ${e.message}` : `${e.code} (${e.caseId}): ${e.message}`,
            }))),
            ...this.cases.map((c) => JSON.stringify(c)),
        ].join('\n');
    }

    get summary(): string {
        return `${this.cases.length} case(s): ${this.count('pass')} pass, ${this.count('fail')} fail, `
            + `${this.count('skipped')} skipped; ${this.invalidTables.length} invalid table(s)`;
    }
}

/** Whether two decoded JSON values are equal (objects regardless of key order). */
export function jsonEquals(a: unknown, b: unknown): boolean {
    if (Array.isArray(a) && Array.isArray(b)) {
        return a.length === b.length && a.every((x, i) => jsonEquals(x, b[i]));
    }
    if (a && b && typeof a === 'object' && typeof b === 'object' && !Array.isArray(a) && !Array.isArray(b)) {
        const ka = Object.keys(a as object);
        const kb = Object.keys(b as object);
        return ka.length === kb.length && ka.every((k) => Object.prototype.hasOwnProperty.call(b, k)
            && jsonEquals((a as Record<string, unknown>)[k], (b as Record<string, unknown>)[k]));
    }
    return a === b;
}

/** The suite's folders: `fixtures/`, `expected/` and `cases/` under `root`. */
export class ConformanceSuite {
    constructor(readonly root: string) {}

    get fixturesRoot(): string { return path.join(this.root, 'fixtures'); }
    get expectedRoot(): string { return path.join(this.root, 'expected'); }
    get casesRoot(): string { return path.join(this.root, 'cases'); }

    /** Reads every case table, the files they name checked. */
    readTables(): CaseTable[] {
        return readCaseTables(this.casesRoot, { fixturesRoot: this.fixturesRoot, expectedRoot: this.expectedRoot });
    }

    /** Runs every case of every valid table; a concept without an implementation has its cases skipped. */
    run(implementations: ReadonlyMap<string, ConceptImplementation>): ConformanceReport {
        const tables = this.readTables();
        const lines: CaseReport[] = [];
        for (const table of tables.filter((t) => t.errors.length === 0)) {
            const impl = table.concept === null ? undefined : implementations.get(table.concept);
            for (const c of table.cases) {
                lines.push(impl && (impl.supports === undefined || impl.supports(c.op))
                    ? this.runCase(table.file, c, impl)
                    : { table: table.file, case: c.id, op: c.op, result: 'skipped', detail: 'noImplementation' });
            }
        }
        return new ConformanceReport(tables.filter((t) => t.errors.length > 0), lines);
    }

    private readText(root: string, rel: string): string {
        return fs.readFileSync(path.join(root, rel)).toString('utf8');
    }

    private runCase(table: string, c: ConformanceCase, impl: ConceptImplementation): CaseReport {
        const result = (r: CaseResult, detail = ''): CaseReport => ({ table, case: c.id, op: c.op, result: r, detail });
        const text = this.readText(this.fixturesRoot, c.fixture);
        try {
            const doc = impl.read(text);
            switch (c.op) {
                case 'read': {
                    const expected: unknown = JSON.parse(this.readText(this.expectedRoot, c.expected as string));
                    return jsonEquals(doc.toJson(), expected) ? result('pass') : result('fail', `read gave ${JSON.stringify(doc.toJson())}`);
                }
                case 'roundTrip': {
                    const want = c.expected === undefined ? text : this.readText(this.expectedRoot, c.expected);
                    return doc.write() === want ? result('pass') : result('fail', `the written file differs from ${c.expected ?? 'the fixture'}`);
                }
                case 'edit':
                    for (const e of c.edits) { doc.applyEdit(e); }
                    return doc.write() === this.readText(this.expectedRoot, c.expected as string)
                        ? result('pass') : result('fail', `the edited file differs from ${String(c.expected)}`);
                case 'reject':
                    return result('fail', `the reader accepted the file; expected ${c.error?.code} at "${c.error?.path}"`);
            }
        } catch (e) {
            if (!(e instanceof ConformanceRejection)) { throw e; }
            if (c.op === 'reject' && e.code === c.error?.code && e.path === c.error?.path) { return result('pass'); }
            return result('fail', `refused with ${e.code} at "${e.path}"`);
        }
        return result('fail', `unknown op ${c.op}`);
    }
}
