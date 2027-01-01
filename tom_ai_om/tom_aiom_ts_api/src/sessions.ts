/**
 * The `sessions` module: the named sessions of a quest on a host, `_ai/quests/<quest>/history/<host>/<session>.session.json`
 * (the extension's services/agentSdkSessionStore.ts). Running state (DP-part-ts-api-4): every write takes the file's
 * lock, reads it again, checks the revision the caller read (a stale writer refused, `changed`), applies only the
 * caller's change, checks it with the generated `Session`, and writes the whole file atomically as two-space JSON with
 * a final newline, `updatedAt` stamped.
 */

import * as fs from 'fs';
import * as path from 'path';

import { Session } from 'tom_aiom_ts';

import { PomContext } from './context';
import { readRecordFile, RecordRead, RecordWriteResult } from './documentEdit';
import { lockedRewrite, LockedWriteOptions } from './lockedWrite';

type Json = Record<string, unknown>;

export const SESSION_SUFFIX = '.session.json';

/** A session name: letters, digits, `_` and `-`, starting with a letter or digit; a run's session adds `@<run>`. */
export const SESSION_NAME_PATTERN = /^[A-Za-z0-9][A-Za-z0-9_-]*(?:@[A-Za-z0-9][A-Za-z0-9_-]*)?$/;

/** The folder of [host]'s sessions of [quest] (default this machine's host). */
export const sessionFolder = (context: PomContext, quest: string, host: string = context.host): string =>
    path.join(context.aiFolder, 'quests', quest, 'history', host);

/** The file of session [session]; a name that is no session name is refused. */
export function sessionFile(context: PomContext, quest: string, session: string, host: string = context.host): string {
    if (!SESSION_NAME_PATTERN.test(session)) throw new Error(`"${session}" is not a session name`);
    return path.join(sessionFolder(context, quest, host), `${session}${SESSION_SUFFIX}`);
}

/** A session file's text: two-space JSON with a final newline. */
export const renderSession = (session: Session | Json): string =>
    `${JSON.stringify(session instanceof Session ? session.toJson() : session, null, 2)}\n`;

/** The session names of [quest] on [host] (default this machine's), sorted. */
export function listSessions(context: PomContext, quest: string, host: string = context.host): string[] {
    let names: string[];
    try {
        names = fs.readdirSync(sessionFolder(context, quest, host));
    } catch {
        return [];
    }
    return names.filter((n) => n.endsWith(SESSION_SUFFIX) && !n.startsWith('.')).map((n) => n.slice(0, -SESSION_SUFFIX.length)).filter((n) => SESSION_NAME_PATTERN.test(n)).sort();
}

/** Session [session] of [quest] on this host, read; a missing or malformed file is a problem. */
export const readSession = (context: PomContext, quest: string, session: string): RecordRead<Session> =>
    readRecordFile(sessionFile(context, quest, session), Session);

const stamped = (json: Json, now: Date, created: boolean): Json => ({
    ...json,
    ...(created && json.createdAt === undefined ? { createdAt: now.toISOString() } : {}),
    updatedAt: now.toISOString(),
});

/**
 * Writes session [session] of [quest] on this host as [record] (the whole file, `updatedAt` stamped, `createdAt` on a
 * new one). `expectedRevision: null` creates a new session only.
 */
export function writeSession(
    context: PomContext,
    quest: string,
    session: string,
    record: Session | Json,
    options: LockedWriteOptions & { readonly now?: Date } = {},
): RecordWriteResult {
    const json = (record instanceof Session ? record.toJson() : { ...record }) as Json;
    const now = options.now ?? new Date();
    return lockedRewrite(context, sessionFile(context, quest, session), Session, (current) => stamped(json, now, current === null), renderSession, options);
}

/**
 * Changes session [session] under the lock: [change] gets the session as it is now and answers the new record
 * (`undefined`: no change); `missing` when there is no such session.
 */
export function updateSession(
    context: PomContext,
    quest: string,
    session: string,
    change: (current: Json) => Json | undefined,
    options: LockedWriteOptions & { readonly now?: Date } = {},
): RecordWriteResult {
    const file = sessionFile(context, quest, session);
    const now = options.now ?? new Date();
    let missing = false;
    const result = lockedRewrite(context, file, Session, (current) => {
        if (current === null) {
            missing = true;
            return undefined;
        }
        const next = change(current);
        return next === undefined ? undefined : stamped(next, now, false);
    }, renderSession, options);
    return missing ? { ok: false, code: 'missing', error: `${file} does not exist`, path: file, before: null, after: null, revision: null } : result;
}

/** Deletes session [session]'s file under the lock (only the `.session.json`; a history folder beside it stays). */
export const deleteSession = (context: PomContext, quest: string, session: string, options: LockedWriteOptions = {}): RecordWriteResult =>
    lockedRewrite(context, sessionFile(context, quest, session), Session, () => null, renderSession, options);
