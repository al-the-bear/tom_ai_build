/**
 * The lock protocol of the files every window and tool may write at once (`@WriteDiscipline(lockedRevision)`: the
 * quest configuration layers, release-todo runs, partner placements) — the same protocol as the extension's
 * `lockedConfigWrite.ts`, so the extension, agentkit and the runtime can write the same file at once:
 *
 * 1. the file is resolved to its real path first (a symbolic link is followed, so the rename replaces the file and
 *    not the link; a new file's folder is resolved);
 * 2. the lock `<real file>.lock` is taken by exclusive create, holding the pid, host, time and a token; a lock older
 *    than {@link FILE_LOCK_STALE_MS} is a crashed writer's and is taken over, a fresh one is waited for;
 * 3. the caller re-reads the file under the lock and applies only its change (documentEdit);
 * 4. the file is written atomically and the lock removed — only while it is still this caller's (its token).
 *
 * Synchronous (DP-part-ts-api-1): the lock is held for the few milliseconds of a read and a write.
 */

import * as fs from 'fs';
import * as path from 'path';

/** A lock older than this (by its modification time) is a crashed writer's: taken over. */
export const FILE_LOCK_STALE_MS = 5000;

/** How a lock is taken. */
export interface FileLockOptions {
    /** The host written into the lock (the host's name, passed in with the context). */
    readonly host: string;
    /** Default {@link FILE_LOCK_STALE_MS}. */
    readonly staleMs?: number;
    /** The longest a write waits for a fresh lock before it is refused. Default: twice the stale time and a second. */
    readonly maxWaitMs?: number;
}

/** What a lock file holds. */
export interface FileLockRecord {
    readonly pid: number;
    readonly host: string;
    /** When it was taken, ISO. */
    readonly at: string;
    readonly token: string;
}

/** A fresh lock another writer holds longer than the caller waits. */
export class FileLockHeldError extends Error {
    constructor(readonly lockFile: string, readonly holder: FileLockRecord | null) {
        super(`the lock ${lockFile} is held${holder ? ` by pid ${holder.pid} on ${holder.host} since ${holder.at}` : ''}`);
    }
}

let tokens = 0;

function sleep(ms: number): void {
    if (ms > 0) Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

/** The lock file of the file at the real path [realFile]. */
export const lockFileOf = (realFile: string): string => `${realFile}.lock`;

/** The lock record [lockFile] holds, or null when there is none or it does not read. */
export function readFileLock(lockFile: string): FileLockRecord | null {
    try {
        return JSON.parse(fs.readFileSync(lockFile, 'utf8')) as FileLockRecord;
    } catch {
        return null;
    }
}

/** [filePath] at its real path: a link followed; a file that does not exist yet named in its folder's real path. */
export function realTargetOf(filePath: string): string {
    const abs = path.resolve(filePath);
    try {
        return fs.realpathSync(abs);
    } catch {
        const dir = path.dirname(abs);
        return dir === abs ? abs : path.join(realTargetOf(dir), path.basename(abs));
    }
}

/**
 * Takes the lock of [realFile] (its real path, {@link realTargetOf}); answers the function that releases it. Throws
 * {@link FileLockHeldError} when a fresh lock is not released within `maxWaitMs`.
 */
export function acquireFileLock(realFile: string, options: FileLockOptions): () => void {
    const staleMs = options.staleMs ?? FILE_LOCK_STALE_MS;
    const maxWaitMs = options.maxWaitMs ?? staleMs * 2 + 1000;
    const lockFile = lockFileOf(realFile);
    const token = `${process.pid}-${Date.now()}-${++tokens}`;
    const record: FileLockRecord = { pid: process.pid, host: options.host, at: new Date().toISOString(), token };
    fs.mkdirSync(path.dirname(realFile), { recursive: true });
    const started = Date.now();
    for (let attempt = 0; ; attempt++) {
        try {
            const fd = fs.openSync(lockFile, 'wx');
            try {
                fs.writeSync(fd, JSON.stringify(record));
            } finally {
                fs.closeSync(fd);
            }
            return () => {
                if (readFileLock(lockFile)?.token !== token) return;
                try {
                    fs.unlinkSync(lockFile);
                } catch {
                    // Already gone.
                }
            };
        } catch (e) {
            if ((e as NodeJS.ErrnoException).code !== 'EEXIST') throw e;
        }
        let age: number;
        try {
            age = Date.now() - fs.statSync(lockFile).mtimeMs;
        } catch {
            continue; // Released meanwhile.
        }
        if (age > staleMs) {
            // A crashed writer's lock: removed, then taken by the exclusive create above.
            try {
                fs.unlinkSync(lockFile);
            } catch {
                // Another writer took it over first.
            }
            continue;
        }
        if (Date.now() - started > maxWaitMs) throw new FileLockHeldError(lockFile, readFileLock(lockFile));
        sleep(Math.min(5 + attempt * 2, 25));
    }
}

/** Runs [body] with the lock of [realFile] held; the lock is released however [body] ends. */
export function withFileLock<T>(realFile: string, options: FileLockOptions, body: () => T): T {
    const release = acquireFileLock(realFile, options);
    try {
        return body();
    } finally {
        release();
    }
}
