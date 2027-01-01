/**
 * The `queue` module: the queue entries (`_ai/queue/<host>_<workspace>_<stamp>[-<token>]_<quest>.<kind>.entry.queue.yaml`),
 * the queue settings (`_ai/queue/queue-settings.yaml`), the quest inbox (`*.inbox.queue.yaml`) and a watch helper a
 * host uses to reload the running-state files that changed.
 *
 * Entries and settings are running state (DP-part-ts-api-4): every write takes the file's lock (`fileLock`), reads
 * the file again under it, checks the revision stamp the caller read (its content hash; a stale writer is refused,
 * `changed`, and reads again), applies only the caller's change to what the file holds now, checks the result with
 * the generated class, writes the whole file atomically and reads it back. The inbox is created atomically (a dot
 * file linked into place, never over an existing one) and claimed by an atomic rename to `<file>.claimed-<claimant>`:
 * of two windows claiming one file, exactly one gets it. The formats are the extension's
 * (src/storage/queueFileStorage.ts, src/utils/questInbox.ts, src/utils/queueStep5Utils.ts).
 */

import * as fs from 'fs';
import * as path from 'path';

import { QueueEntry, QueueInboxItem, QueueSettings } from 'tom_aiom_ts';
import { stringify as stringifyYaml } from 'yaml';

import { PomContext } from './context';
import { readRecordFile, readRecordText, RecordClass, RecordRead, RecordWriteListener, RecordWriteResult, textRevision } from './documentEdit';
import { acquireFileLock, FileLockHeldError, FileLockOptions, realTargetOf } from './fileLock';
import { writeFileAtomic } from './files';

type Json = Record<string, unknown>;

/** The queue folder of the machine's windows: `_ai/queue`. */
export const queueFolder = (context: PomContext): string => path.join(context.aiFolder, 'queue');

export const QUEUE_ENTRY_SUFFIX = '.entry.queue.yaml';
export const QUEUE_INBOX_SUFFIX = '.inbox.queue.yaml';
export const QUEUE_SETTINGS_FILE = 'queue-settings.yaml';
const CLAIM_MARK = '.claimed-';
const REJECTED_SUFFIX = '.rejected';
/** A claim older than this was left by a window that stopped mid-way; it is taken again. */
export const STALE_INBOX_CLAIM_MS = 2 * 60_000;
/** The schema line of an entry file, relative to the queue folder. */
export const QUEUE_ENTRY_SCHEMA_LINE = '# yaml-language-server: $schema=../../_ai/schemas/yaml/queue-entry.schema.json';

// ── File names ──────────────────────────────────────────────────────────────────────────────────────────────────

/** A host name as file names carry it: lower case, every character but `a-z`, `0-9`, `_`, `-` replaced by `_`. */
export function fileHost(host: string): string {
    return (host || '').trim().toLowerCase().replace(/[^a-z0-9_-]/g, '_') || 'unknown';
}

/** A part of a file name: every character but letters, digits, `_`, `-` replaced by `_`, lower case. */
export const filePart = (value: string): string => value.replace(/[^a-zA-Z0-9_-]/g, '_').toLowerCase();

/** `yymmdd_hhmmss` of [date] in local time. */
function fileStamp(date: Date): string {
    const p = (n: number): string => String(n).padStart(2, '0');
    return `${String(date.getFullYear()).slice(2)}${p(date.getMonth() + 1)}${p(date.getDate())}_${p(date.getHours())}${p(date.getMinutes())}${p(date.getSeconds())}`;
}

/** The prefix every queue file of [workspace]'s windows on [host] starts with. */
export const queueFilePrefix = (host: string, workspace: string): string => `${fileHost(host)}_${filePart(workspace || 'default')}_`;

/** An entry's file name: `<host>_<workspace>_<yymmdd_hhmmss>[-<token>]_<quest>.<kind>.entry.queue.yaml`. */
export function queueEntryFileName(input: { host: string; workspace: string; time: Date; quest?: string; kind?: string; token?: string }): string {
    const token = input.token ? `-${filePart(input.token)}` : '';
    return `${queueFilePrefix(input.host, input.workspace)}${fileStamp(input.time)}${token}_${filePart(input.quest || 'default')}.${filePart(input.kind || 'prompt')}${QUEUE_ENTRY_SUFFIX}`;
}

/** An inbox file's name: `<host>_<workspace>_<yymmdd_hhmmss>-<token>.inbox.queue.yaml`. */
export function queueInboxFileName(host: string, workspace: string, time: Date, token: string): string {
    return `${queueFilePrefix(host, workspace)}${fileStamp(time)}-${filePart(token)}${QUEUE_INBOX_SUFFIX}`;
}

const namesIn = (dir: string): string[] => {
    try {
        return fs.readdirSync(dir).filter((n) => !n.startsWith('.')).sort();
    } catch {
        return [];
    }
};

/** A file name inside the queue folder: no folder part, not a dot file. */
function inQueue(context: PomContext, fileName: string): string {
    if (fileName !== path.basename(fileName) || fileName.startsWith('.')) throw new Error(`${fileName} is no file name of the queue folder`);
    return path.join(queueFolder(context), fileName);
}

// ── The locked whole-file write ─────────────────────────────────────────────────────────────────────────────────

/** Options of a running-state write. */
export interface QueueWriteOptions {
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
function lockedRewrite<T>(
    context: PomContext,
    file: string,
    cls: RecordClass<T>,
    change: (current: Json | null) => Json | null | undefined,
    render: (json: Json) => string,
    options: QueueWriteOptions,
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

// ── Queue entries ───────────────────────────────────────────────────────────────────────────────────────────────

/** An entry file's text: the schema line and the entry (the extension's writer: YAML, lines up to 120 wide). */
export function renderQueueEntry(entry: QueueEntry | Json): string {
    const json = (entry instanceof QueueEntry ? entry.toJson() : entry) as Json;
    return `${QUEUE_ENTRY_SCHEMA_LINE}\n${stringifyYaml(json, { lineWidth: 120 })}`;
}

/** The queue entry [fileName] (a name in the queue folder), read; a missing or malformed file is a problem. */
export const readQueueEntry = (context: PomContext, fileName: string): RecordRead<QueueEntry> => readRecordFile(inQueue(context, fileName), QueueEntry);

/** The entry file names of [workspace]'s windows on [host] (default the context's host), oldest first. */
export function listQueueEntryFiles(context: PomContext, workspace: string, host: string = context.host): string[] {
    const prefix = queueFilePrefix(host, workspace);
    return namesIn(queueFolder(context)).filter((n) => n.startsWith(prefix) && n.endsWith(QUEUE_ENTRY_SUFFIX));
}

/** The entry with its `meta.updated` stamped [now] (and `meta.created` when it has none). */
function stamped(json: Json, now: Date): Json {
    const meta = { ...((json.meta as Json | undefined) ?? {}) };
    meta.updated = now.toISOString();
    if (meta.created === undefined) meta.created = meta.updated;
    return { ...json, meta };
}

/**
 * Writes the queue entry [fileName] as [entry] (a whole-file rewrite under the lock, `meta.updated` stamped). With
 * `expectedRevision` the write is refused when the file changed since it was read; `null` creates a new entry only.
 */
export function writeQueueEntry(
    context: PomContext,
    fileName: string,
    entry: QueueEntry | Json,
    options: QueueWriteOptions & { readonly now?: Date } = {},
): RecordWriteResult {
    const json = (entry instanceof QueueEntry ? entry.toJson() : { ...entry }) as Json;
    const now = options.now ?? new Date();
    return lockedRewrite(context, inQueue(context, fileName), QueueEntry, () => stamped(json, now), renderQueueEntry, options);
}

/**
 * Changes the queue entry [fileName] under the lock: [change] gets the entry as it is now (after other writers) and
 * answers the new entry (`undefined`: no change); only that change is applied, `meta.updated` stamped.
 */
export function updateQueueEntry(
    context: PomContext,
    fileName: string,
    change: (current: Json) => Json | undefined,
    options: QueueWriteOptions & { readonly now?: Date } = {},
): RecordWriteResult {
    const file = inQueue(context, fileName);
    const now = options.now ?? new Date();
    let missing = false;
    const result = lockedRewrite(context, file, QueueEntry, (current) => {
        if (current === null) {
            missing = true;
            return undefined;
        }
        const next = change(current);
        return next === undefined ? undefined : stamped(next, now);
    }, renderQueueEntry, options);
    return missing ? refusal(file, 'missing', `${file} does not exist`, null) : result;
}

/** Deletes the queue entry [fileName] under the lock (with `expectedRevision`: only when it did not change). */
export function deleteQueueEntry(context: PomContext, fileName: string, options: QueueWriteOptions = {}): RecordWriteResult {
    return lockedRewrite(context, inQueue(context, fileName), QueueEntry, () => null, renderQueueEntry, options);
}

// ── Queue settings ──────────────────────────────────────────────────────────────────────────────────────────────

/** The settings file's text (the extension's writer: YAML, lines up to 120 wide). */
export const renderQueueSettings = (settings: QueueSettings | Json): string =>
    stringifyYaml(settings instanceof QueueSettings ? settings.toJson() : settings, { lineWidth: 120 });

/** The queue settings file of the machine, read. */
export const readQueueSettings = (context: PomContext): RecordRead<QueueSettings> => readRecordFile(inQueue(context, QUEUE_SETTINGS_FILE), QueueSettings);

/**
 * Changes the queue settings under the lock: [change] gets the settings as they are now (`{}` without a file) and
 * answers the new ones (`undefined`: no change). Keys the caller does not touch — another quest's runs, keys a newer
 * writer knows — stay as the file holds them.
 */
export function updateQueueSettings(context: PomContext, change: (current: Json) => Json | undefined, options: QueueWriteOptions = {}): RecordWriteResult {
    return lockedRewrite(context, inQueue(context, QUEUE_SETTINGS_FILE), QueueSettings, (current) => change(current ?? {}), renderQueueSettings, options);
}

/** Sets the settings of run [run] of quest [quest] (`runs-by-quest.<quest>.<run>`), merged key by key; null removes it. */
export function setQueueRunSettings(context: PomContext, quest: string, run: string, settings: Json | null, options: QueueWriteOptions = {}): RecordWriteResult {
    return updateQueueSettings(context, (current) => {
        const byQuest = { ...((current['runs-by-quest'] as Json | undefined) ?? {}) };
        const runs = { ...((byQuest[quest] as Json | undefined) ?? {}) };
        if (settings === null) {
            if (!(run in runs)) return undefined;
            delete runs[run];
        } else {
            runs[run] = { ...((runs[run] as Json | undefined) ?? {}), ...settings };
        }
        if (Object.keys(runs).length === 0) delete byQuest[quest];
        else byQuest[quest] = runs;
        return { ...current, 'runs-by-quest': byQuest };
    }, options);
}

// ── The quest inbox ─────────────────────────────────────────────────────────────────────────────────────────────

/** An inbox file's text: the item's JSON form (kebab-case keys) as YAML. */
export const renderQueueInboxItem = (item: QueueInboxItem | Json): string =>
    stringifyYaml(item instanceof QueueInboxItem ? item.toJson() : item, { lineWidth: 120 });

/** What an inbox write or claim did. */
export interface InboxResult {
    readonly ok: boolean;
    /** `invalid`, `exists`, `taken` (another window claimed it first), `io`. */
    readonly code?: string;
    readonly error?: string;
    /** The file written, or the claimed file. */
    readonly path?: string;
}

/**
 * Creates the inbox file [fileName] with [item] atomically: written to a dot file (no watcher pattern matches it),
 * then linked into place — never over an existing file (`exists`) — and the dot file removed. An invalid item writes
 * nothing.
 */
export function writeQueueInboxItem(context: PomContext, fileName: string, item: QueueInboxItem | Json): InboxResult {
    const json = (item instanceof QueueInboxItem ? item.toJson() : { ...item }) as Json;
    const target = inQueue(context, fileName);
    const text = renderQueueInboxItem(json);
    const checked = readRecordText(target, text, QueueInboxItem);
    if (checked.problems.length > 0) return { ok: false, code: 'invalid', error: `${checked.problems[0].pointer || '/'}: ${checked.problems[0].message}` };
    fs.mkdirSync(path.dirname(target), { recursive: true });
    const temp = path.join(path.dirname(target), `.${fileName}.${process.pid}.${Date.now()}.tmp`);
    try {
        fs.writeFileSync(temp, text, 'utf8');
        fs.linkSync(temp, target);
    } catch (e) {
        const code = (e as NodeJS.ErrnoException).code === 'EEXIST' ? 'exists' : 'io';
        return { ok: false, code, error: code === 'exists' ? `${fileName} exists already` : (e as Error).message, path: target };
    } finally {
        fs.rmSync(temp, { force: true });
    }
    return { ok: true, path: target };
}

/** The unclaimed inbox files of [workspace]'s windows on [host] (default the context's host), oldest first. */
export function listQueueInboxFiles(context: PomContext, workspace: string, host: string = context.host): string[] {
    const prefix = queueFilePrefix(host, workspace);
    return namesIn(queueFolder(context)).filter((n) => n.startsWith(prefix) && n.endsWith(QUEUE_INBOX_SUFFIX));
}

/** The claims of [workspace] on [host] older than [staleMs]: left by a window that stopped before finishing. */
export function listStaleInboxClaims(context: PomContext, workspace: string, nowMs: number, staleMs = STALE_INBOX_CLAIM_MS, host: string = context.host): string[] {
    const prefix = queueFilePrefix(host, workspace);
    const dir = queueFolder(context);
    return namesIn(dir).filter((n) => {
        if (!n.startsWith(prefix) || !n.includes(QUEUE_INBOX_SUFFIX + CLAIM_MARK)) return false;
        try {
            return nowMs - fs.statSync(path.join(dir, n)).mtimeMs > staleMs;
        } catch {
            return false;
        }
    });
}

/** The inbox file name a (possibly claimed) file name started as. */
export function unclaimedInboxName(fileName: string): string {
    const at = fileName.indexOf(QUEUE_INBOX_SUFFIX + CLAIM_MARK);
    return at < 0 ? fileName : fileName.slice(0, at + QUEUE_INBOX_SUFFIX.length);
}

/**
 * Claims the inbox file [fileName] (unclaimed, or a stale claim) for [claimant] by an atomic rename to
 * `<file>.claimed-<claimant>`: exactly one of the windows claiming it gets it, the others `taken`.
 */
export function claimQueueInboxFile(context: PomContext, fileName: string, claimant: string): InboxResult {
    const dir = queueFolder(context);
    const claimed = path.join(dir, `${unclaimedInboxName(fileName)}${CLAIM_MARK}${filePart(claimant)}`);
    try {
        fs.renameSync(inQueue(context, fileName), claimed);
    } catch {
        return { ok: false, code: 'taken', error: `${fileName} is gone: another window claimed it` };
    }
    // A re-claimed stale file keeps its old time; touched, so it is not stale at once.
    const now = new Date();
    fs.utimesSync(claimed, now, now);
    return { ok: true, path: claimed };
}

/** The claimed (or unclaimed) inbox file at [filePath], read; a file that does not read is a problem. */
export const readQueueInboxFile = (filePath: string): RecordRead<QueueInboxItem> => readRecordFile(filePath, QueueInboxItem);

/** Sets a claimed file that cannot be read aside as `<inbox file>.rejected`, so it is not taken again. */
export function rejectClaimedInboxFile(claimedPath: string): string {
    const target = path.join(path.dirname(claimedPath), unclaimedInboxName(path.basename(claimedPath)) + REJECTED_SUFFIX);
    fs.renameSync(claimedPath, target);
    return target;
}

/** Deletes a claimed file once its item is queued. */
export function finishClaimedInboxFile(claimedPath: string): void {
    fs.rmSync(claimedPath, { force: true });
}

// ── Watching the running state ──────────────────────────────────────────────────────────────────────────────────

/** A running-state file that changed: its path and its revision now (null: it is gone). */
export interface RunningStateChange {
    readonly path: string;
    readonly revision: string | null;
}

/** A watch over running-state folders. */
export interface RunningStateWatch {
    /** Compares every watched file with the revisions known and reports those that changed (also called by events). */
    scan(): RunningStateChange[];
    /** Records a revision the host wrote itself, so its own write is not reported as a change. */
    noteOwnWrite(filePath: string, revision: string | null): void;
    close(): void;
}

/** What to watch and how. */
export interface RunningStateWatchOptions {
    /** The folders watched (default: the queue folder). */
    readonly folders?: readonly string[];
    /** Which file names count (default: every name but dot files and lock files). */
    readonly accept?: (fileName: string) => boolean;
    /** Called with the files whose revision changed, once per burst of events. */
    readonly onChange: (changes: RunningStateChange[]) => void;
    /** How long a burst of events is collected before the scan (default 50 ms). */
    readonly debounceMs?: number;
    /** A scan every so many ms as well, where file events are not reliable (network drives); default none. */
    readonly pollMs?: number;
}

/**
 * Watches the running-state folders and reports the files whose content changed — by their revision (content hash),
 * so a touch without a change and the host's own writes (`noteOwnWrite`) are not reported. The host reloads what it
 * reports (DP-part-ts-api-4: the files are the truth).
 */
export function watchRunningState(context: PomContext, options: RunningStateWatchOptions): RunningStateWatch {
    const folders = options.folders ?? [queueFolder(context)];
    const accept = options.accept ?? ((n: string) => !n.startsWith('.') && !n.endsWith('.lock'));
    const known = new Map<string, string | null>();
    const listFiles = (): string[] => folders.flatMap((dir) => namesIn(dir).filter(accept).map((n) => path.join(dir, n)));
    const revisionOf = (file: string): string | null => {
        try {
            return textRevision(fs.readFileSync(file, 'utf8'));
        } catch {
            return null;
        }
    };
    for (const file of listFiles()) known.set(file, revisionOf(file));
    const scan = (): RunningStateChange[] => {
        const changes: RunningStateChange[] = [];
        const present = new Set(listFiles());
        for (const file of new Set([...present, ...known.keys()])) {
            const revision = present.has(file) ? revisionOf(file) : null;
            if ((known.get(file) ?? null) === revision) continue;
            if (revision === null) known.delete(file);
            else known.set(file, revision);
            changes.push({ path: file, revision });
        }
        return changes;
    };
    let timer: NodeJS.Timeout | null = null;
    const fire = (): void => {
        timer = null;
        const changes = scan();
        if (changes.length > 0) options.onChange(changes);
    };
    const schedule = (): void => {
        if (timer === null) timer = setTimeout(fire, options.debounceMs ?? 50);
    };
    const watchers: fs.FSWatcher[] = [];
    for (const dir of folders) {
        fs.mkdirSync(dir, { recursive: true });
        watchers.push(fs.watch(dir, (_event, name) => {
            if (name === null || accept(String(name))) schedule();
        }));
    }
    const poll = options.pollMs !== undefined ? setInterval(schedule, options.pollMs) : null;
    return {
        scan,
        noteOwnWrite: (filePath, revision) => {
            if (revision === null) known.delete(path.resolve(filePath));
            else known.set(path.resolve(filePath), revision);
        },
        close: () => {
            for (const w of watchers) w.close();
            if (timer !== null) clearTimeout(timer);
            if (poll !== null) clearInterval(poll);
        },
    };
}
