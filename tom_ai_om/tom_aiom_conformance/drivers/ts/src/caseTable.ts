/**
 * The case tables of the conformance suite (`cases/<concept>_cases.json`): their parsed form and their validation,
 * with the error codes every driver shares (the format is defined in the suite's README).
 */

import * as fs from 'fs';
import * as path from 'path';

/** The case-table format this driver reads. */
export const CASE_TABLE_FORMAT_VERSION = 1;

/** The models a table may name. */
export const CASE_TABLE_MODELS: ReadonlySet<string> = new Set(['bkom', 'wsom', 'fom', 'pom']);

/** The operations a case may name. */
export const CASE_OPERATIONS: ReadonlySet<string> = new Set(['read', 'roundTrip', 'edit', 'reject']);

/** The suffix of a case table's file name. */
export const CASE_TABLE_SUFFIX = '_cases.json';

/** One validation finding: its shared `code`, the case it belongs to (null for the table) and a readable message. */
export interface CaseTableError {
    readonly code: string;
    readonly caseId: string | null;
    readonly message: string;
}

/** One edit of an `edit` case. */
export interface CaseEdit {
    readonly op: string;
    readonly path: string;
    readonly value?: unknown;
    readonly hasValue: boolean;
}

/** The error a `reject` case expects. */
export interface CaseError {
    readonly code: string;
    readonly path: string;
}

/** One case of a table. */
export interface ConformanceCase {
    readonly id: string;
    readonly op: string;
    readonly fixture: string;
    readonly description?: string;
    readonly expected?: string;
    readonly edits: readonly CaseEdit[];
    readonly error?: CaseError;
}

/** A case table read from a file: its well-formed cases and its findings. A table with findings is not run. */
export interface CaseTable {
    readonly file: string;
    readonly model: string | null;
    readonly concept: string | null;
    readonly cases: readonly ConformanceCase[];
    readonly errors: readonly CaseTableError[];
}

/** The roots the files a table names are checked against. */
export interface CaseTableRoots {
    readonly fixturesRoot?: string;
    readonly expectedRoot?: string;
}

/** The concept a case table's file name names, or null when it does not end with the suffix. */
export function conceptOfTableFile(fileName: string): string | null {
    return fileName.endsWith(CASE_TABLE_SUFFIX) ? fileName.slice(0, -CASE_TABLE_SUFFIX.length) : null;
}

/** Whether `p` is a JSON Pointer (RFC 6901): empty, or `/` followed by tokens whose `~` is always `~0` or `~1`. */
export function isJsonPointer(p: string): boolean {
    if (p === '') { return true; }
    if (!p.startsWith('/')) { return false; }
    return !/~(?![01])/.test(p);
}

function isRelativeSlashPath(value: unknown): value is string {
    return typeof value === 'string' && value !== '' && !value.startsWith('/') && !value.includes('\\')
        && !value.split('/').some((s) => s === '' || s === '..');
}

function isObject(value: unknown): value is Record<string, unknown> {
    return typeof value === 'object' && value !== null && !Array.isArray(value);
}

/** Reads and validates the case table `file`; with roots, the files its cases name must exist there. */
export function readCaseTable(file: string, roots: CaseTableRoots = {}): CaseTable {
    const name = path.basename(file);
    let json: unknown;
    try {
        json = JSON.parse(fs.readFileSync(file, 'utf8'));
    } catch (e) {
        return { file: name, model: null, concept: null, cases: [], errors: [{ code: 'tableNotObject', caseId: null, message: `not JSON: ${(e as Error).message}` }] };
    }
    return validateCaseTable(name, json, roots);
}

/** Validates the decoded case table `json` of the file `fileName`. */
export function validateCaseTable(fileName: string, json: unknown, roots: CaseTableRoots = {}): CaseTable {
    if (!isObject(json)) {
        return { file: fileName, model: null, concept: null, cases: [], errors: [{ code: 'tableNotObject', caseId: null, message: 'the table is no JSON object' }] };
    }
    const errors: CaseTableError[] = [];
    const tableError = (code: string, message: string) => errors.push({ code, caseId: null, message });
    if (json.formatVersion !== CASE_TABLE_FORMAT_VERSION) {
        tableError('formatVersion', `formatVersion is ${String(json.formatVersion)}, this driver reads ${CASE_TABLE_FORMAT_VERSION}`);
    }
    const model = json.model;
    if (typeof model !== 'string' || !CASE_TABLE_MODELS.has(model)) {
        tableError('modelUnknown', `model "${String(model)}" is none of ${[...CASE_TABLE_MODELS].join(', ')}`);
    }
    const concept = json.concept;
    const fileConcept = conceptOfTableFile(fileName);
    if (typeof concept !== 'string' || concept !== fileConcept) {
        tableError('conceptMismatch', `concept "${String(concept)}" differs from the file name's "${String(fileConcept)}"`);
    }
    const cases: ConformanceCase[] = [];
    if (!Array.isArray(json.cases)) {
        tableError('casesMissing', 'cases is missing or no list');
    } else {
        const seen = new Set<string>();
        for (const raw of json.cases) {
            const parsed = validateCase(raw, seen, errors, roots);
            if (parsed) { cases.push(parsed); }
        }
    }
    return {
        file: fileName,
        model: typeof model === 'string' ? model : null,
        concept: typeof concept === 'string' ? concept : null,
        cases,
        errors,
    };
}

function validateCase(raw: unknown, seen: Set<string>, errors: CaseTableError[], roots: CaseTableRoots): ConformanceCase | undefined {
    if (!isObject(raw)) {
        errors.push({ code: 'caseNotObject', caseId: null, message: 'a case is no JSON object' });
        return undefined;
    }
    const id = raw.id;
    if (typeof id !== 'string' || id === '') {
        errors.push({ code: 'caseIdMissing', caseId: null, message: 'a case has no id' });
        return undefined;
    }
    const before = errors.length;
    const add = (code: string, message: string) => errors.push({ code, caseId: id, message });
    if (seen.has(id)) { add('caseIdDuplicate', 'the id is used twice'); } else { seen.add(id); }

    const op = raw.op;
    if (typeof op !== 'string' || !CASE_OPERATIONS.has(op)) { add('opUnknown', `op "${String(op)}" is none of ${[...CASE_OPERATIONS].join(', ')}`); }
    const fixture = raw.fixture;
    if (!isRelativeSlashPath(fixture)) {
        add('fixtureMissing', 'fixture is missing or no relative / path');
    } else if (roots.fixturesRoot !== undefined && !fs.existsSync(path.join(roots.fixturesRoot, fixture))) {
        add('fixtureNotFound', `no file fixtures/${fixture}`);
    }

    const hasExpected = Object.prototype.hasOwnProperty.call(raw, 'expected');
    const expected = raw.expected;
    if ((op === 'read' || op === 'edit') && !hasExpected) { add('expectedMissing', `${String(op)} needs expected`); }
    if (op === 'reject' && hasExpected) { add('expectedForbidden', 'reject has no expected file'); }
    if (hasExpected && op !== 'reject') {
        if (!isRelativeSlashPath(expected)) {
            add('expectedMissing', 'expected is no relative / path');
        } else if (roots.expectedRoot !== undefined && !fs.existsSync(path.join(roots.expectedRoot, expected))) {
            add('expectedNotFound', `no file expected/${expected}`);
        }
    }

    const edits: CaseEdit[] = [];
    if (op === 'edit') {
        const rawEdits = raw.edits;
        if (!Array.isArray(rawEdits) || rawEdits.length === 0) {
            add('editsMissing', 'edit needs a non-empty edits list');
        } else {
            for (const e of rawEdits) {
                const edit = validateEdit(e, add);
                if (edit) { edits.push(edit); }
            }
        }
    }

    let error: CaseError | undefined;
    if (op === 'reject') {
        const rawError = isObject(raw.error) ? raw.error : {};
        const code = rawError.code;
        const errorPath = rawError.path;
        if (typeof code !== 'string' || code === '') {
            add('errorMissing', 'reject needs error.code');
        } else if (typeof errorPath !== 'string' || !isJsonPointer(errorPath)) {
            add('pathInvalid', `error.path "${String(errorPath)}" is no JSON Pointer`);
        } else {
            error = { code, path: errorPath };
        }
    }

    if (errors.length > before) { return undefined; }
    return {
        id,
        op: op as string,
        fixture: fixture as string,
        ...(typeof raw.description === 'string' ? { description: raw.description } : {}),
        ...(hasExpected ? { expected: expected as string } : {}),
        edits,
        ...(error ? { error } : {}),
    };
}

function validateEdit(raw: unknown, add: (code: string, message: string) => void): CaseEdit | undefined {
    if (!isObject(raw) || typeof raw.op !== 'string' || raw.op === '') {
        add('editInvalid', 'an edit has no op');
        return undefined;
    }
    const op = raw.op;
    const hasValue = Object.prototype.hasOwnProperty.call(raw, 'value');
    if ((op === 'set' || op === 'append') && !hasValue) {
        add('editInvalid', `${op} needs a value`);
        return undefined;
    }
    if (typeof raw.path !== 'string' || !isJsonPointer(raw.path)) {
        add('pathInvalid', `edit path "${String(raw.path)}" is no JSON Pointer`);
        return undefined;
    }
    return { op, path: raw.path, value: raw.value, hasValue };
}

/** Reads every case table `*_cases.json` in `casesDir`, sorted by file name. */
export function readCaseTables(casesDir: string, roots: CaseTableRoots = {}): CaseTable[] {
    if (!fs.existsSync(casesDir)) { return []; }
    return fs.readdirSync(casesDir)
        .filter((f) => f.endsWith(CASE_TABLE_SUFFIX) && fs.statSync(path.join(casesDir, f)).isFile())
        .sort()
        .map((f) => readCaseTable(path.join(casesDir, f), roots));
}
