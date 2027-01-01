/**
 * Reading and writing the files written by document edit (`@WriteDiscipline(documentEdit)`): the records and the
 * process definitions. A reader never throws on a malformed file: it returns the file's problems with path, line and
 * message. A writer takes a change (a list of {@link YamlEdit}s on the record's JSON form), applies it to the file's
 * own text, checks the result with the generated class, writes it atomically, reads it back and reports what it
 * changed to the host's listener (DP-part-ts-api-2). A content-hash revision the caller read refuses a write over a
 * file that changed since (DP-part-ts-api-4).
 */

import { createHash } from 'crypto';
import * as fs from 'fs';

import { AiomFormatError, AiomIssue } from 'tom_aiom_ts';
import { isMap, isSeq, LineCounter, parseDocument } from 'yaml';

import { acquireFileLock, FileLockHeldError, FileLockOptions, realTargetOf } from './fileLock';
import { writeFileAtomic } from './files';
import { editYamlText, pathOfPointer, sameJson, YamlEdit, YamlEditError } from './yamlEdit';

/** A problem of a read record file: where (the file, its 1-based line, the field's JSON Pointer) and what. */
export interface RecordProblem {
    readonly path: string;
    /** The 1-based line, or null when it cannot be placed. */
    readonly line: number | null;
    readonly message: string;
    /** `missing`, `parse`, `typeMismatch`, `required`, `enumValue`, `unknownField`, `pattern`, ... */
    readonly code: string;
    /** The JSON Pointer of the field in the record's JSON form (`""` the whole record). */
    readonly pointer: string;
}

/** A record file as read: the record (null when it cannot be read), its JSON form, text, revision and problems. */
export interface RecordRead<T> {
    readonly path: string;
    readonly record: T | null;
    readonly json: unknown;
    /** The text as read; null when the file does not exist. */
    readonly text: string | null;
    /** The text's revision (a content hash), for a write's `expectedRevision`; null when the file does not exist. */
    readonly revision: string | null;
    readonly problems: readonly RecordProblem[];
}

/** A generated record class: read from its JSON form (throwing `AiomFormatError`), checked, written back. */
export interface RecordClass<T> {
    fromJson(json: unknown): T;
}

/** A record as the generated classes give it: its JSON form and its problems. */
interface Checked {
    toJson(): unknown;
    validate(): readonly AiomIssue[];
}

/** How a record's file is read into its JSON form and changed: YAML, or a Markdown header. */
export interface RecordFormat {
    /** The file's JSON form, or a problem (`parse`). */
    parse(text: string): { json: unknown } | { problem: { code: string; message: string; line: number | null } };
    /** The text with [edits] applied. */
    edit(text: string, edits: readonly YamlEdit[]): string;
    /** The 1-based line of the field at [pointer], or null. */
    lineOf(text: string, pointer: string): number | null;
}

/** The YAML format: the document edit of `yamlEdit`. */
export const YAML_RECORD: RecordFormat = {
    parse(text) {
        const counter = new LineCounter();
        const doc = parseDocument(text, { lineCounter: counter });
        if (doc.errors.length > 0) {
            const e = doc.errors[0];
            return { problem: { code: 'parse', message: e.message.split('\n')[0], line: e.linePos?.[0]?.line ?? null } };
        }
        const json = doc.toJS() as unknown;
        if (json === null || typeof json !== 'object' || Array.isArray(json)) {
            return { problem: { code: 'typeMismatch', message: 'expected an object', line: 1 } };
        }
        return { json: JSON.parse(JSON.stringify(json)) };
    },
    edit: editYamlText,
    lineOf(text, pointer) {
        const counter = new LineCounter();
        const doc = parseDocument(text, { lineCounter: counter });
        let node: unknown = doc.contents;
        let at: number | null = null;
        const range = (n: unknown): number | null => (n as { range?: number[] } | null)?.range?.[0] ?? null;
        try {
            for (const seg of pathOfPointer(pointer)) {
                if (isMap(node)) {
                    const pair = node.items.find((p) => String((p.key as { value?: unknown })?.value ?? p.key) === String(seg));
                    if (pair === undefined) break;
                    at = range(pair.key);
                    node = pair.value;
                } else if (isSeq(node) && typeof seg === 'number' && seg < node.items.length) {
                    node = node.items[seg];
                    at = range(node);
                } else break;
            }
        } catch {
            return null;
        }
        const pos = at ?? range(doc.contents);
        return pos === null ? null : counter.linePos(pos).line;
    },
};

/** The revision of [text]: a hash of its content. */
export function textRevision(text: string): string {
    return createHash('sha256').update(text).digest('hex').slice(0, 16);
}

function readText(filePath: string): string | null {
    try {
        return fs.readFileSync(filePath, 'utf8');
    } catch {
        return null;
    }
}

/** The record [cls] reads from [json], with its problems (from reading and from validation). */
function check<T>(cls: RecordClass<T>, json: unknown): { record: T | null; issues: AiomIssue[] } {
    try {
        const record = cls.fromJson(json);
        return { record, issues: [...(record as unknown as Checked).validate()] };
    } catch (e) {
        if (e instanceof AiomFormatError) return { record: null, issues: [{ code: e.code, path: e.path, message: e.detail || e.message }] };
        throw e;
    }
}

/** The record file at [filePath] read with [cls] in [format]; a missing or malformed file is a problem, never a throw. */
export function readRecordFile<T>(filePath: string, cls: RecordClass<T>, format: RecordFormat = YAML_RECORD): RecordRead<T> {
    const text = readText(filePath);
    if (text === null) {
        return { path: filePath, record: null, json: null, text: null, revision: null, problems: [{ path: filePath, line: null, message: `${filePath} does not exist`, code: 'missing', pointer: '' }] };
    }
    return readRecordText(filePath, text, cls, format);
}

/** [text] (of the file [filePath]) read with [cls] in [format]. */
export function readRecordText<T>(filePath: string, text: string, cls: RecordClass<T>, format: RecordFormat = YAML_RECORD): RecordRead<T> {
    const revision = textRevision(text);
    const parsed = format.parse(text);
    if ('problem' in parsed) {
        const p = parsed.problem;
        return { path: filePath, record: null, json: null, text, revision, problems: [{ path: filePath, line: p.line, message: p.message, code: p.code, pointer: '' }] };
    }
    const { record, issues } = check(cls, parsed.json);
    const problems = issues.map((i) => ({ path: filePath, line: format.lineOf(text, i.path), message: i.message, code: i.code, pointer: i.path }));
    return { path: filePath, record: issues.length === 0 ? record : null, json: parsed.json, text, revision, problems };
}

/** What a record write did: its JSON form before and after, the file's text before and after; or why it was refused. */
export interface RecordWriteResult {
    readonly ok: boolean;
    /** `changed` (the file changed since `expectedRevision`), `locked`, `missing`, `exists`, `parse`, `path`, `invalid`, `check`, `io`. */
    readonly code?: string;
    readonly error?: string;
    /** The JSON Pointer a refusal names (`path`, `invalid`). */
    readonly pointer?: string;
    readonly path: string;
    readonly before: unknown;
    readonly after: unknown;
    /** The file's text before (null: it did not exist) and after; absent when nothing was written. */
    readonly file?: { readonly before: string | null; readonly after: string };
    /** The revision of the file as it is now. */
    readonly revision: string | null;
}

/** The host's listener: called with every record write that changed a file (DP-part-ts-api-2). */
export type RecordWriteListener = (result: RecordWriteResult) => void;

/** Options every record write takes. */
export interface RecordWriteOptions {
    /** The revision the caller read; a file that changed since is not written (`changed`). */
    readonly expectedRevision?: string;
    /** Called with the result of a write that changed the file. */
    readonly listener?: RecordWriteListener;
    /** `true`: the file may be new (created from an empty document); `'only'`: it must be new. Default false. */
    readonly create?: boolean | 'only';
    /**
     * Write under the file's lock (`fileLock`, `@WriteDiscipline(lockedRevision)`): the real path resolved first, the
     * lock taken (a stale one taken over), the file read again under it and only these edits applied to what it
     * holds then, written atomically, the lock released. A fresh lock held past `maxWaitMs` refuses the write
     * (`locked`). The listener is called while the lock is held.
     */
    readonly lock?: FileLockOptions;
}

const refusal = (filePath: string, code: string, error: string, before: unknown, revision: string | null, pointer?: string): RecordWriteResult => ({
    ok: false, code, error, path: filePath, before, after: null, revision, ...(pointer !== undefined ? { pointer } : {}),
});

/**
 * Applies [edits] to the record file [filePath] (read with [cls] in [format]): the file's own text changed only where
 * the edits reach, the result checked with [cls], written atomically and read back. Nothing is written when the
 * edits change nothing. With `lock`, all of it happens under the file's lock.
 */
export function editRecordFile<T>(
    filePath: string,
    cls: RecordClass<T>,
    edits: readonly YamlEdit[],
    options: RecordWriteOptions = {},
    format: RecordFormat = YAML_RECORD,
): RecordWriteResult {
    if (options.lock === undefined) return editRecordFileNow(filePath, cls, edits, options, format);
    const real = realTargetOf(filePath);
    let release: () => void;
    try {
        release = acquireFileLock(real, options.lock);
    } catch (e) {
        if (e instanceof FileLockHeldError) return refusal(filePath, 'locked', e.message, null, null);
        throw e;
    }
    try {
        return editRecordFileNow(real, cls, edits, options, format);
    } finally {
        release();
    }
}

function editRecordFileNow<T>(
    filePath: string,
    cls: RecordClass<T>,
    edits: readonly YamlEdit[],
    options: RecordWriteOptions,
    format: RecordFormat,
): RecordWriteResult {
    const text = readText(filePath);
    if (text === null && !options.create) return refusal(filePath, 'missing', `${filePath} does not exist`, null, null);
    if (text !== null && options.create === 'only') return refusal(filePath, 'exists', `${filePath} exists already`, null, textRevision(text));
    const revision = text === null ? null : textRevision(text);
    if (options.expectedRevision !== undefined && options.expectedRevision !== revision) {
        return refusal(filePath, 'changed', `${filePath} changed since it was read; read it again`, null, revision);
    }
    let before: unknown = null;
    if (text !== null) {
        const parsed = format.parse(text);
        if ('problem' in parsed) return refusal(filePath, parsed.problem.code, `${filePath}: ${parsed.problem.message}`, null, revision);
        before = parsed.json;
    }
    let after: string;
    try {
        after = format.edit(text ?? '', edits);
    } catch (e) {
        if (e instanceof YamlEditError) return refusal(filePath, e.code, `${filePath}: ${e.message}`, before, revision, e.pointer);
        throw e;
    }
    const read = readRecordText(filePath, after, cls, format);
    if (read.problems.length > 0) {
        const p = read.problems[0];
        return refusal(filePath, 'invalid', `${filePath}: ${p.pointer || '/'}: ${p.message}`, before, revision, p.pointer);
    }
    if (after === text) return { ok: true, path: filePath, before, after: before, revision };
    return commitRecordText(filePath, text, after, before, read.json, options, format);
}

/** Writes [after] over [filePath] (whose text was [before]) atomically, reads it back and reports the write. */
export function commitRecordText(
    filePath: string,
    before: string | null,
    after: string,
    beforeJson: unknown,
    afterJson: unknown,
    options: RecordWriteOptions = {},
    format: RecordFormat = YAML_RECORD,
): RecordWriteResult {
    try {
        writeFileAtomic(filePath, after);
    } catch (e) {
        return refusal(filePath, 'io', `${filePath} could not be written: ${(e as Error).message}`, beforeJson, before === null ? null : textRevision(before));
    }
    const back = readText(filePath);
    const parsed = back === null ? null : format.parse(back);
    if (back !== after || parsed === null || 'problem' in parsed || !sameJson(parsed.json, afterJson)) {
        if (before !== null) writeFileAtomic(filePath, before);
        else fs.rmSync(filePath, { force: true });
        return refusal(filePath, 'check', `${filePath} did not read back with the change; the old text is restored`, beforeJson, before === null ? null : textRevision(before));
    }
    const result: RecordWriteResult = {
        ok: true,
        path: filePath,
        before: beforeJson,
        after: afterJson,
        file: { before, after },
        revision: textRevision(after),
    };
    options.listener?.(result);
    return result;
}
