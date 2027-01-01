/**
 * The whole-file write of a running-state file (`@WriteDiscipline(lockedRevision)`, DP-part-ts-api-4), shared by the
 * queue, sessions and the machine-local state: the file's lock taken (`fileLock`), the file read again under it, the
 * revision the caller read checked (a stale writer refused, `changed`), only the caller's change applied to what the
 * file holds now, the result checked with the generated class, the whole file written atomically and read back.
 */

import * as fs from 'fs';

import { PomContext } from './context';
import { readRecordText, RecordClass, RecordWriteListener, RecordWriteResult, textRevision } from './documentEdit';
import { acquireFileLock, FileLockHeldError, FileLockOptions, realTargetOf } from './fileLock';
import { writeFileAtomic } from './files';

type Json = Record<string, unknown>;

/** Options of a running-state write. */
export interface LockedWriteOptions {
    /** The revision the caller read; null: the file must not exist yet. A file that differs is refused (`changed`). */
    readonly expectedRevision?: string | null;
    /** Called with the result of a write that changed the file, while the lock is held. */
    readonly listener?: RecordWriteListener;
    /** How the lock is taken (its host is the context's). */
    readonly lock?: Omit<FileLockOptions, 'host'>;
}

const refusal = (file: string, code: string, error: string, revision: string | null, before: unknown = null): RecordWriteResult => ({
    ok: false, code, error, path: file, before, after: null, revision,
});

/**
 * The whole-file write of a running-state file under its lock: [change] gets the file's JSON form as it is under the
 * lock (null when there is none) and answers the new one (null deletes the file, `undefined` leaves it); the result is
 * checked with [cls], rendered with [render], written atomically and read back.
 */
export function lockedRewrite<T>(
    context: PomContext,
    file: string,
    cls: RecordClass<T>,
    change: (current: Json | null) => Json | null | undefined,
    render: (json: Json) => string,
    options: LockedWriteOptions,
): RecordWriteResult {
    const real = realTargetOf(file);
    let release: () => void;
    try {
        release = acquireFileLock(real, { host: context.host, ...options.lock });
    } catch (e) {
        if (e instanceof FileLockHeldError) return refusal(file, 'locked', e.message, null);
        throw e;
    }
    try {
        let text: string | null;
        try {
            text = fs.readFileSync(real, 'utf8');
        } catch {
            text = null;
        }
        const revision = text === null ? null : textRevision(text);
        if (options.expectedRevision !== undefined && options.expectedRevision !== revision) {
            return refusal(file, 'changed', `${file} changed since it was read; read it again`, revision);
        }
        let current: Json | null = null;
        if (text !== null) {
            const read = readRecordText(real, text, cls);
            if (read.json === null || typeof read.json !== 'object') return refusal(file, read.problems[0]?.code ?? 'parse', `${file}: ${read.problems[0]?.message ?? 'does not read'}`, revision);
            current = read.json as Json;
        }
        const next = change(current === null ? null : (JSON.parse(JSON.stringify(current)) as Json));
        if (next === undefined) return { ok: true, path: file, before: current, after: current, revision };
        if (next === null) {
            if (text === null) return { ok: true, path: file, before: null, after: null, revision: null };
            fs.rmSync(real, { force: true });
            const result: RecordWriteResult = { ok: true, path: file, before: current, after: null, file: { before: text, after: '' }, revision: null };
            options.listener?.(result);
            return result;
        }
        const after = render(next);
        const checked = readRecordText(real, after, cls);
        if (checked.problems.length > 0) {
            const p = checked.problems[0];
            return refusal(file, 'invalid', `${file}: ${p.pointer || '/'}: ${p.message}`, revision, current);
        }
        if (after === text) return { ok: true, path: file, before: current, after: current, revision };
        writeFileAtomic(real, after);
        const back = fs.readFileSync(real, 'utf8');
        if (back !== after) {
            if (text !== null) writeFileAtomic(real, text);
            return refusal(file, 'check', `${file} did not read back with the change; the old text is restored`, revision, current);
        }
        const result: RecordWriteResult = { ok: true, path: file, before: current, after: checked.json, file: { before: text, after }, revision: textRevision(after) };
        options.listener?.(result);
        return result;
    } finally {
        release();
    }
}

