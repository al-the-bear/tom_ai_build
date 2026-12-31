/**
 * Keeps `blocking` in step with `blocked_by` after a todo file is written: the behaviour of the extension's
 * `todoBlockingSync.ts` and `todoBlocking.ts`, written new. The sync reads the live todo files of every quest (a stat
 * cache keeps unchanged files from being parsed again) and rewrites the `blocking` of the todos the write can have
 * changed, and nothing else.
 *
 * - A todo's scope is its quest when its file lies directly in `_ai/quests/<quest>/`, else the file itself.
 * - A `blocked_by` entry names a bare id in its own scope, or `<quest>/<id>` in another quest.
 * - A todo's `blocking` lists every live todo whose `blocked_by` names it: by bare id from its own scope, as
 *   `<quest>/<id>` from another quest (a todo in a file scope cannot be named from elsewhere), sorted, no repeats.
 * - The live corpus is every quest's live files: not the `-archived` / `-deleted` siblings, not the suggested todos,
 *   not the session files (they lie below the quest folder).
 */

import * as fs from 'fs';
import * as path from 'path';

import { PomContext, resolvePomPath } from './context';
import { todoFileNameOf } from './todoRead';
import { TodoText, todoItemMap } from './todoText';
import { writeFileAtomic } from './files';

/** A todo as the sync sees it: its scope, its id and both ends of the relation. */
export interface TodoRelation {
    /** `quest:<quest>` or `file:<absolute path>`. */
    readonly scopeKey: string;
    readonly quest: string | null;
    readonly id: string;
    readonly blockedBy: readonly string[];
    readonly blocking: readonly string[];
    /** A reference entry's record, `<quest>/<id>`: the relation belongs to it, never to the entry. */
    readonly ref?: string;
}

/** A todo's place: its scope and its id. */
export interface TodoAddress {
    readonly scopeKey: string;
    readonly id: string;
}

/** One todo whose `blocking` the sync rewrote. */
export interface BlockingChange {
    readonly file: string;
    readonly id: string;
    readonly blocking: readonly string[];
    /** The file's text before and after the rewrite. */
    readonly before: string;
    readonly after: string;
}

/** The key of a todo's place: its scope and its id, one string. */
export function addressKey(a: TodoAddress): string {
    return `${a.scopeKey}\u0000${a.id}`;
}

/**
 * The scope of the todo file [filePath]: its quest when it lies directly in `<aiFolder>/quests/<quest>/`. The path is
 * resolved against the context first (`resolvePomPath`), so a path through a linked `_ai` is scoped to its quest.
 */
export function todoScopeOf(context: PomContext, filePath: string): { scopeKey: string; quest: string | null } {
    const file = resolvePomPath(context, filePath);
    const rel = path.relative(path.join(context.aiFolder, 'quests'), file);
    const parts = rel.split(path.sep);
    if (!rel.startsWith('..') && !path.isAbsolute(rel) && parts.length === 2 && parts[0] !== '') {
        return { scopeKey: `quest:${parts[0]}`, quest: parts[0] };
    }
    return { scopeKey: `file:${file}`, quest: null };
}

/** What a `blocked_by` entry written in [from]'s scope names, or null for an entry that names nothing. */
export function resolveTodoRef(ref: string, from: { scopeKey: string }): TodoAddress | null {
    const value = ref.trim();
    if (value === '') return null;
    const slash = value.indexOf('/');
    if (slash < 0) return { scopeKey: from.scopeKey, id: value };
    const quest = value.slice(0, slash);
    const id = value.slice(slash + 1);
    if (quest === '' || id === '' || id.includes('/')) return null;
    return { scopeKey: `quest:${quest}`, id };
}

const strings = (v: unknown): string[] =>
    Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string' && x.trim() !== '') : [];

/** The relations of a todo file's [text] (none when it cannot be read). */
export function relationsOfText(context: PomContext, filePath: string, text: string | null): TodoRelation[] {
    if (text === null || text === '') return [];
    let parsed: TodoText;
    try {
        parsed = TodoText.parse(text);
    } catch {
        return [];
    }
    const scope = todoScopeOf(context, filePath);
    return parsed.entries
        .filter((e) => e.id !== '')
        .map((e) => ({
            ...scope,
            id: e.id,
            blockedBy: strings(e.raw.blocked_by),
            blocking: strings(e.raw.blocking),
            ...(typeof e.raw.ref === 'string' && e.raw.ref.trim() !== '' ? { ref: e.raw.ref } : {}),
        }));
}

/**
 * How [blocker] is named in the `blocking` list of a todo in the scope [targetScopeKey]: its bare id in the same
 * scope, `<quest>/<id>` from another; null when it lies in a file scope (no other scope can name it).
 */
export function blockingRefFor(blocker: Pick<TodoRelation, 'scopeKey' | 'quest' | 'id'>, targetScopeKey: string): string | null {
    if (blocker.scopeKey === targetScopeKey) return blocker.id;
    return blocker.quest !== null ? `${blocker.quest}/${blocker.id}` : null;
}

/**
 * The address [address] stands for: the record a reference entry of [records] names (`ref`), else [address] itself.
 * A `blocked_by` naming a reference entry blocks its record.
 */
export function recordAddress(address: TodoAddress, records: readonly TodoRelation[]): TodoAddress {
    const key = addressKey(address);
    const pointer = records.find((r) => r.ref !== undefined && addressKey(r) === key);
    return (pointer === undefined ? null : resolveTodoRef(pointer.ref as string, pointer)) ?? address;
}

/** The `blocking` list [target] should carry, from every relation in [records] (references followed to their records). */
export function expectedBlocking(target: TodoAddress, records: readonly TodoRelation[]): string[] {
    const refs = new Set<string>();
    const key = addressKey(target);
    for (const r of records) {
        for (const ref of r.blockedBy) {
            const resolved = resolveTodoRef(ref, r);
            const named = resolved === null ? null : recordAddress(resolved, records);
            if (named === null || addressKey(named) !== key) continue;
            const name = blockingRefFor(r, target.scopeKey);
            if (name !== null) refs.add(name);
        }
    }
    return [...refs].sort();
}

/**
 * The todos whose `blocking` a write can have changed: those named by a `blocked_by` of the written file before or
 * after it, and (unless the file is an archived or deleted sibling) the file's own todos.
 */
export function affectedByWrite(
    before: readonly TodoRelation[],
    after: readonly TodoRelation[],
    ownTodos: boolean,
): TodoAddress[] {
    const out = new Map<string, TodoAddress>();
    const add = (a: TodoAddress | null) => {
        if (a !== null) out.set(addressKey(a), a);
    };
    for (const r of [...before, ...after]) for (const ref of r.blockedBy) add(resolveTodoRef(ref, r));
    if (ownTodos) for (const r of after) add({ scopeKey: r.scopeKey, id: r.id });
    return [...out.values()];
}

/** The parsed relations of the live files, kept while a file's modification time and size are unchanged. */
export class BlockingCache {
    private readonly files = new Map<string, { mtimeMs: number; size: number; records: TodoRelation[] }>();

    /** The relations of [filePath], parsed again only when it changed. */
    recordsOf(context: PomContext, filePath: string): TodoRelation[] {
        let st: fs.Stats;
        try {
            st = fs.statSync(filePath);
        } catch {
            this.files.delete(filePath);
            return [];
        }
        const hit = this.files.get(filePath);
        if (hit !== undefined && hit.mtimeMs === st.mtimeMs && hit.size === st.size) return hit.records;
        let text: string;
        try {
            text = fs.readFileSync(filePath, 'utf8');
        } catch {
            return [];
        }
        const records = relationsOfText(context, filePath, text);
        this.files.set(filePath, { mtimeMs: st.mtimeMs, size: st.size, records });
        return records;
    }

    /** Forgets [filePath] (it was just written). */
    forget(filePath: string): void {
        this.files.delete(filePath);
    }

    /** How many files it holds (for tests). */
    get size(): number {
        return this.files.size;
    }
}

/** The cache the writes share when the host passes none. */
export const sharedBlockingCache = new BlockingCache();

/** Every live todo file of every quest: not the siblings, not the suggested todos. */
export function liveQuestTodoFiles(context: PomContext): string[] {
    const root = path.join(context.aiFolder, 'quests');
    let quests: fs.Dirent[];
    try {
        quests = fs.readdirSync(root, { withFileTypes: true });
    } catch {
        return [];
    }
    const files: string[] = [];
    for (const q of quests) {
        if (!q.isDirectory()) continue;
        const dir = path.join(root, q.name);
        let names: string[];
        try {
            names = fs.readdirSync(dir);
        } catch {
            continue;
        }
        for (const n of names) {
            if (!n.endsWith('.todo.yaml')) continue;
            const name = todoFileNameOf(n);
            if (name.sibling === 'live' && name.kind !== 'suggested') files.push(path.join(dir, n));
        }
    }
    return files.sort();
}

/**
 * After [filePath] went from [beforeText] (null: it did not exist) to [afterText], rewrites the `blocking` of every
 * live todo the write can have changed. Answers what it rewrote. A file it cannot rewrite is reported by the caller;
 * the original write stands.
 */
export function syncBlockingAfterWrite(
    context: PomContext,
    filePath: string,
    beforeText: string | null,
    afterText: string | null,
    cache: BlockingCache = sharedBlockingCache,
): BlockingChange[] {
    const resolved = resolvePomPath(context, filePath);
    cache.forget(resolved);
    const terminal = todoFileNameOf(resolved).sibling !== 'live';
    const targets = affectedByWrite(
        relationsOfText(context, resolved, beforeText),
        relationsOfText(context, resolved, afterText),
        !terminal,
    );
    if (targets.length === 0) return [];
    const files = liveQuestTodoFiles(context);
    if (!terminal && !files.includes(resolved) && todoScopeOf(context, resolved).quest === null) files.push(resolved);
    const records: TodoRelation[] = [];
    const where = new Map<string, { file: string; record: TodoRelation }>();
    for (const f of files) {
        for (const r of cache.recordsOf(context, f)) {
            records.push(r);
            where.set(addressKey(r), { file: f, record: r });
        }
    }
    const byFile = new Map<string, Map<string, string[]>>();
    const schedule = (file: string, id: string, blocking: string[]) => {
        const perFile = byFile.get(file) ?? new Map<string, string[]>();
        perFile.set(id, blocking);
        byFile.set(file, perFile);
    };
    for (const named of targets) {
        // A reference entry carries no `blocking` (a stray one goes); the relation belongs to its record.
        const pointer = where.get(addressKey(named));
        if (pointer !== undefined && pointer.record.ref !== undefined && pointer.record.blocking.length > 0) {
            schedule(pointer.file, named.id, []);
        }
        const target = recordAddress(named, records);
        const found = where.get(addressKey(target));
        if (found === undefined || found.record.ref !== undefined) continue;
        const expected = expectedBlocking(target, records);
        if (sameRefs(found.record.blocking, expected)) continue;
        schedule(found.file, target.id, expected);
    }
    const changes: BlockingChange[] = [];
    for (const [file, perId] of byFile) {
        const before = fs.readFileSync(file, 'utf8');
        let text = TodoText.parse(before);
        for (const [id, blocking] of perId) {
            const entry = text.entryFor(id);
            if (entry === null) continue;
            const map = todoItemMap(entry.raw);
            if (blocking.length === 0) delete map.blocking;
            else map.blocking = blocking;
            // A new `blocking` goes right after `blocked_by` (else `blocked_until`), so the two ends of the relation
            // sit together; without either it goes last — where the extension's writer has always put it.
            text = TodoText.parse(text.withItem(entry.index, map, { blocking: ['blocked_by', 'blocked_until'] }));
        }
        writeFileAtomic(file, text.text);
        cache.forget(file);
        for (const [id, blocking] of perId) changes.push({ file, id, blocking, before, after: text.text });
    }
    return changes;
}

/** Whether two reference lists name the same todos, in any order and with any repeats. */
export function sameRefs(a: readonly string[], b: readonly string[]): boolean {
    const sa = new Set(a);
    const sb = new Set(b);
    return sa.size === sb.size && [...sa].every((x) => sb.has(x));
}
