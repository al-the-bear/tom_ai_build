/**
 * The `attention` module: the Needs-attention store — what needs the user, kept in one machine-wide folder so a script
 * finds it with no VS Code running. The folder is the context's `attentionFolder`, passed in by the host (which reads
 * `TOM_ATTENTION_DIR`, default `~/.tom/attention`); this API never reads an environment variable.
 *
 * The store (the extension's `doc/needs_attention_store.md`, `src/services/attentionStore.ts`):
 * - `items/<id>.json` — an open item; `closed/<id>.json` — a closed one (an item in `items/` with `closed: true`
 *   counts as closed too);
 * - `answers/<id>.json` — the user's click `{id, action, at, by: {window, host}}`;
 * - `notified/<id>` — the marker of the one window that told the user about the item, created exclusively;
 * - `seen.json` — the windows' read marker `{seen: <ISO time>}`.
 *
 * **The NA Archive** (the Q&A editor's): an open `notify` item with `archived: {at, remindAt?}` is off the Needs
 * attention tab; at `remindAt` ({@link releaseDueAttentionReminders}) the mark goes, the item gets `reminded: <time>`
 * and is new again. An item in the archive is never pruned, and a returned one's age counts from `reminded`.
 *
 * Every JSON file is written atomically (a temporary dot file renamed over it); readers skip dot names and files that
 * do not read. Items, answers and markers older than 30 days are deleted by whichever reader lists next.
 */

import * as fs from 'fs';
import * as path from 'path';

import { AiomFormatError, AiomIssue, AttentionAnswer, AttentionItem, AttentionSeen } from 'tom_aiom_ts';

import { PomContext } from './context';
import { writeFileAtomic } from './files';

type Json = Record<string, unknown>;

/** The format version of a new item. */
export const ATTENTION_VERSION = 1;

/** What is older than this is deleted by the next reader that lists. */
export const ATTENTION_MAX_AGE_DAYS = 30;

/** An id is a file name: letters, digits, `.`, `_`, `-`, not starting with a dot. */
const ID = /^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$/;

/** The store's folders and files, under the context's attention folder. */
export const attentionPaths = (context: PomContext) => ({
    root: context.attentionFolder,
    items: path.join(context.attentionFolder, 'items'),
    closed: path.join(context.attentionFolder, 'closed'),
    answers: path.join(context.attentionFolder, 'answers'),
    notified: path.join(context.attentionFolder, 'notified'),
    seen: path.join(context.attentionFolder, 'seen.json'),
});

/** What a store write did; or why it was refused. */
export interface AttentionWriteResult<T> {
    readonly ok: boolean;
    /** `invalid`, `exists`, `missing`, `io`. */
    readonly code?: string;
    readonly error?: string;
    readonly value?: T;
}

/** A new item id: `att-<yymmdd>-<hhmmss>-<4 random>`. */
export function newAttentionId(now = new Date()): string {
    const p = (n: number): string => String(n).padStart(2, '0');
    const stamp = `${p(now.getFullYear() % 100)}${p(now.getMonth() + 1)}${p(now.getDate())}-${p(now.getHours())}${p(now.getMinutes())}${p(now.getSeconds())}`;
    return `att-${stamp}-${Math.random().toString(36).slice(2, 6).padEnd(4, '0')}`;
}

interface Checked {
    toJson(): unknown;
    validate(): readonly AiomIssue[];
}

/** [json] read with [cls]: the record, or the first problem. */
function checkWith<T>(cls: { fromJson(json: unknown): T }, json: unknown): { value: T } | { problem: AiomIssue } {
    try {
        const value = cls.fromJson(json);
        const issues = (value as unknown as Checked).validate();
        return issues.length > 0 ? { problem: issues[0] } : { value };
    } catch (e) {
        if (e instanceof AiomFormatError) return { problem: { code: e.code, path: e.path, message: e.detail || e.message } };
        throw e;
    }
}

function readJson(file: string): unknown {
    try {
        return JSON.parse(fs.readFileSync(file, 'utf8'));
    } catch {
        return undefined;
    }
}

function writeJson(file: string, value: unknown): void {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    writeFileAtomic(file, `${JSON.stringify(value, null, 2)}\n`);
}

const invalid = <T>(problem: AiomIssue): AttentionWriteResult<T> => ({ ok: false, code: 'invalid', error: `${problem.path || '/'}: ${problem.message}` });

/** The item in [file], or null when the file is missing or does not read as an item. */
function readItemFile(file: string): AttentionItem | null {
    const json = readJson(file);
    if (json === undefined) return null;
    const checked = checkWith(AttentionItem, json);
    return 'value' in checked ? checked.value : null;
}

// ── Items ───────────────────────────────────────────────────────────────────────────────────────────────────────

/** What a poster gives: the item without its version, id (unless chosen) and times, which are made here. */
export interface AttentionPost {
    readonly title: string;
    readonly text?: string;
    readonly mode?: 'notify' | 'wait';
    readonly actions?: readonly unknown[];
    /** Where it comes from; `host` defaults to the context's. */
    readonly source?: Json;
    readonly id?: string;
}

/**
 * Writes a new open item; refused (nothing written) when it is invalid, its title is only blanks (it names nothing), or
 * its id is taken, open or closed.
 */
export function postAttentionItem(context: PomContext, post: AttentionPost, now = new Date()): AttentionWriteResult<AttentionItem> {
    if (typeof post.title !== 'string' || post.title.trim() === '') return { ok: false, code: 'invalid', error: '/title: `title` is required (not only blanks)' };
    const p = attentionPaths(context);
    const id = post.id ?? newAttentionId(now);
    const json: Json = {
        version: ATTENTION_VERSION,
        id,
        created: now.toISOString(),
        source: { host: context.host, ...(post.source ?? {}) },
        title: post.title,
        text: post.text ?? '',
        mode: post.mode ?? 'notify',
        actions: [...(post.actions ?? [])],
    };
    const checked = checkWith(AttentionItem, json);
    if ('problem' in checked) return invalid(checked.problem);
    const ids = ((json.actions as Json[]) ?? []).map((a) => a.id);
    const twice = ids.find((x, i) => ids.indexOf(x) !== i);
    if (twice !== undefined) return { ok: false, code: 'invalid', error: `/actions: action id ${String(twice)} is there twice` };
    if (fs.existsSync(path.join(p.items, `${id}.json`)) || fs.existsSync(path.join(p.closed, `${id}.json`))) {
        return { ok: false, code: 'exists', error: `there is an item ${id} already` };
    }
    writeJson(path.join(p.items, `${id}.json`), checked.value.toJson());
    return { ok: true, value: checked.value };
}

/** An item as a reader lists it: whether it is closed, and its answer. */
export interface AttentionEntry {
    readonly item: AttentionItem;
    readonly closed: boolean;
    readonly answer?: AttentionAnswer;
}

/** Item [id], open or closed, with its answer; undefined when there is none. */
export function readAttentionEntry(context: PomContext, id: string): AttentionEntry | undefined {
    if (!ID.test(id)) return undefined;
    const p = attentionPaths(context);
    for (const [dir, inClosed] of [[p.items, false], [p.closed, true]] as const) {
        const item = readItemFile(path.join(dir, `${id}.json`));
        if (item === null) continue;
        const answer = readAttentionAnswer(context, id);
        return { item, closed: inClosed || item.closed === true, ...(answer ? { answer } : {}) };
    }
    return undefined;
}

/** Closes item [id]: written with `closed: true` into `closed/` and removed from `items/`. `missing` when not open. */
export function closeAttentionItem(context: PomContext, id: string, now = new Date()): AttentionWriteResult<AttentionItem> {
    const p = attentionPaths(context);
    const file = path.join(p.items, `${id}.json`);
    const item = ID.test(id) ? readItemFile(file) : null;
    if (item === null) return { ok: false, code: 'missing', error: `no open item ${id}` };
    const closed = AttentionItem.fromJson({ ...(item.toJson() as Json), closed: true, updated: now.toISOString() });
    writeJson(path.join(p.closed, `${id}.json`), closed.toJson());
    try {
        fs.unlinkSync(file);
    } catch {
        // Another reader moved it.
    }
    return { ok: true, value: closed };
}

/** Notes on the open item [id] that the todo [todoId] was created from it (`todos`). `missing` when not open. */
export function noteAttentionTodo(context: PomContext, id: string, todoId: string, now = new Date()): AttentionWriteResult<AttentionItem> {
    const file = path.join(attentionPaths(context).items, `${id}.json`);
    const item = ID.test(id) ? readItemFile(file) : null;
    if (item === null) return { ok: false, code: 'missing', error: `no open item ${id}` };
    const json = item.toJson() as Json;
    const todos = [...((json.todos as string[] | undefined) ?? []).filter((t) => t !== todoId), todoId];
    const next = AttentionItem.fromJson({ ...json, todos, updated: now.toISOString() });
    writeJson(file, next.toJson());
    return { ok: true, value: next };
}

// ── The NA Archive ──────────────────────────────────────────────────────────────────────────────────────────────

/** An archive mark: when the item was archived and, with a reminder, when it comes back (ISO times). */
export interface AttentionArchiveMarkJson {
    readonly at: string;
    readonly remindAt?: string;
}

/** The open item [id] and its file; null when it is not open. */
function openItem(context: PomContext, id: string): { file: string; item: AttentionItem } | null {
    if (!ID.test(id)) return null;
    const file = path.join(attentionPaths(context).items, `${id}.json`);
    const item = readItemFile(file);
    return item === null || item.closed === true ? null : { file, item };
}

/** [json] checked as an item and written to [file]; refused (nothing written) when it is no valid item. */
function rewriteItem(file: string, json: Json): AttentionWriteResult<AttentionItem> {
    const checked = checkWith(AttentionItem, json);
    if ('problem' in checked) return invalid(checked.problem);
    writeJson(file, checked.value.toJson());
    return { ok: true, value: checked.value };
}

/**
 * Moves the open `notify` item [id] to the NA Archive with [mark] (a mark it has is replaced: a new reminder; a
 * `reminded` time goes). `missing` when it is not open; `refused` for a `wait` item (someone waits on it).
 */
export function archiveAttentionItem(
    context: PomContext,
    id: string,
    mark: AttentionArchiveMarkJson,
    now = new Date(),
): AttentionWriteResult<AttentionItem> {
    const open = openItem(context, id);
    if (open === null) return { ok: false, code: 'missing', error: `no open item ${id}` };
    if (open.item.mode === 'wait') return { ok: false, code: 'refused', error: `item ${id} is waited on; it is not archived` };
    const { reminded: _reminded, ...json } = open.item.toJson() as Json;
    return rewriteItem(open.file, { ...json, archived: { at: mark.at, ...(mark.remindAt ? { remindAt: mark.remindAt } : {}) }, updated: now.toISOString() });
}

/** Takes the open item [id] out of the NA Archive (Restore): back on the Needs attention tab. `missing` when not archived. */
export function restoreAttentionItem(context: PomContext, id: string, now = new Date()): AttentionWriteResult<AttentionItem> {
    const open = openItem(context, id);
    if (open === null || open.item.archived === undefined) return { ok: false, code: 'missing', error: `no archived open item ${id}` };
    const { archived: _archived, ...json } = open.item.toJson() as Json;
    return rewriteItem(open.file, { ...json, updated: now.toISOString() });
}

/**
 * The archived items whose reminder is due at [now]: each back on the Needs attention tab with `reminded: now`, new
 * again. Answers their ids. Several windows may call it: an item already back is left as it is.
 */
export function releaseDueAttentionReminders(context: PomContext, now = new Date()): string[] {
    const out: string[] = [];
    for (const name of filesOf(attentionPaths(context).items)) {
        if (!name.endsWith('.json')) continue;
        const id = name.slice(0, -'.json'.length);
        const open = openItem(context, id);
        const remindAt = open?.item.archived?.remindAt;
        if (!open || !remindAt || !(Date.parse(remindAt) <= now.getTime())) continue;
        const { archived: _archived, ...json } = open.item.toJson() as Json;
        if (rewriteItem(open.file, { ...json, reminded: now.toISOString(), updated: now.toISOString() }).ok) out.push(id);
    }
    return out;
}

const filesOf = (dir: string): string[] => {
    try {
        return fs.readdirSync(dir).filter((n) => !n.startsWith('.'));
    } catch {
        return [];
    }
};

/**
 * Deletes what is older than 30 days in every folder of the store (by its `reminded` / `created` / `at`, else the file
 * time); an open item in the NA Archive stays.
 */
export function pruneAttentionStore(context: PomContext, now = Date.now()): number {
    const p = attentionPaths(context);
    const limit = now - ATTENTION_MAX_AGE_DAYS * 86_400_000;
    let removed = 0;
    for (const dir of [p.items, p.closed, p.answers, p.notified]) {
        for (const name of filesOf(dir)) {
            const file = path.join(dir, name);
            try {
                const json = name.endsWith('.json') ? (readJson(file) as { created?: string; at?: string; reminded?: string; archived?: unknown } | undefined) : undefined;
                if (dir === p.items && json?.archived) continue;
                const t = Date.parse(json?.reminded ?? json?.created ?? json?.at ?? '') || fs.statSync(file).mtimeMs;
                if (t < limit) {
                    fs.unlinkSync(file);
                    removed++;
                }
            } catch {
                // Gone meanwhile.
            }
        }
    }
    return removed;
}

/**
 * The items, newest first: the open ones, with `includeClosed` the closed ones too, each with its answer. Prunes what
 * is older than 30 days first; a file that does not read as an item is skipped.
 */
export function listAttentionItems(context: PomContext, options: { readonly includeClosed?: boolean; readonly now?: number } = {}): AttentionEntry[] {
    pruneAttentionStore(context, options.now);
    const p = attentionPaths(context);
    const entries: AttentionEntry[] = [];
    const seen = new Set<string>();
    const add = (dir: string, inClosed: boolean): void => {
        for (const name of filesOf(dir)) {
            if (!name.endsWith('.json')) continue;
            const item = readItemFile(path.join(dir, name));
            if (item === null || seen.has(item.id)) continue;
            const closed = inClosed || item.closed === true;
            if (closed && !options.includeClosed) continue;
            seen.add(item.id);
            const answer = readAttentionAnswer(context, item.id);
            entries.push({ item, closed, ...(answer ? { answer } : {}) });
        }
    };
    add(p.items, false);
    if (options.includeClosed) add(p.closed, true);
    return entries.sort((a, b) => b.item.created.localeCompare(a.item.created));
}

/** The items someone waits on: open, `mode: wait`, not answered yet. Newest first. */
export function listWaitingAttentionItems(context: PomContext, options: { readonly now?: number } = {}): AttentionItem[] {
    return listAttentionItems(context, options).filter((e) => e.item.mode === 'wait' && !e.answer).map((e) => e.item);
}

// ── Answers, the read marker, the notice claim ──────────────────────────────────────────────────────────────────

/** The user's answer of item [id], when there is one that reads. */
export function readAttentionAnswer(context: PomContext, id: string): AttentionAnswer | undefined {
    if (!ID.test(id)) return undefined;
    const json = readJson(path.join(attentionPaths(context).answers, `${id}.json`));
    if (json === undefined) return undefined;
    const checked = checkWith(AttentionAnswer, json);
    return 'value' in checked ? checked.value : undefined;
}

/** Records the user's click on item [id] (the action's id, or `dismiss`), by window and host. */
export function writeAttentionAnswer(
    context: PomContext,
    id: string,
    action: string,
    by: { readonly window: string; readonly host?: string },
    now = new Date(),
): AttentionWriteResult<AttentionAnswer> {
    const json = { id, action, at: now.toISOString(), by: { window: by.window, host: by.host ?? context.host } };
    const checked = checkWith(AttentionAnswer, json);
    if ('problem' in checked) return invalid(checked.problem);
    writeJson(path.join(attentionPaths(context).answers, `${id}.json`), checked.value.toJson());
    return { ok: true, value: checked.value };
}

/** The read marker: the items created after it are new. */
export function readAttentionSeen(context: PomContext): string | undefined {
    const json = readJson(attentionPaths(context).seen);
    if (json === undefined) return undefined;
    const checked = checkWith(AttentionSeen, json);
    return 'value' in checked ? checked.value.seen : undefined;
}

/** Moves the read marker up to [created] (the newest item shown); never back. */
export function markAttentionSeen(context: PomContext, created: string): boolean {
    const before = readAttentionSeen(context);
    if (before && before >= created) return false;
    writeJson(attentionPaths(context).seen, { seen: created });
    return true;
}

/** When an item came to the tab: the time it came back from the NA Archive, when later than its creation. */
export function attentionShownSince(item: AttentionItem): string {
    return item.reminded && item.reminded > item.created ? item.reminded : item.created;
}

/** Whether an open item is new: on the tab since after the read marker (created, or back from the NA Archive). */
export function isNewAttention(item: AttentionItem, seen: string | undefined): boolean {
    return !seen || attentionShownSince(item) > seen;
}

/** Claims telling the user about item [id]: true for exactly one caller on the machine (the marker created exclusively). */
export function claimAttentionNotice(context: PomContext, id: string): boolean {
    if (!ID.test(id)) return false;
    const dir = attentionPaths(context).notified;
    try {
        fs.mkdirSync(dir, { recursive: true });
        fs.closeSync(fs.openSync(path.join(dir, id), 'wx'));
        return true;
    } catch {
        return false;
    }
}
