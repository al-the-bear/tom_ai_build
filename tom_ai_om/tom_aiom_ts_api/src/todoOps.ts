/**
 * The rest of the `todos` module's writes: move between files of a quest, transfer between quests (group members
 * along, links relinked), rename a todo and a whole id prefix (stubs for the commit guard, references followed),
 * group membership, decisions and reminder stamps. The behaviour of the extension's todo manager, written new on the
 * text splice; every write goes through `commitTodoText` (atomic, read back, `blocking` kept in step) and reports what
 * it changed to the host's listener (DP-part-ts-api-2).
 */

import * as fs from 'fs';
import * as path from 'path';

import { PomContext } from './context';
import { questFolder, todoFileNameOf, TodoSibling } from './todoRead';
import { TodoText, todoItemMap } from './todoText';
import {
    absoluteTodoPath,
    commitTodoText,
    CommittedWrite,
    finish,
    readTextOrNull,
    recordProblem,
    refused,
    TODO_ID_PATTERN,
    TodoFileChange,
    TodoWriteOptions,
    TodoWriteResult,
    utcDate,
} from './todoWrite';
import { decisionActionsError, statusForNewOpenDecision } from './todoDecisions';
import { BlockingChange } from './todoBlocking';
import { yamlScalar } from './yamlLines';

/** The todo fields that name other todos by id (`<id>` in the quest, `<quest>/<id>` across quests). */
export const TODO_LINK_FIELDS: readonly string[] = ['blocked_by', 'dependencies', 'comprised_of'];

/** The todo files of [quest]'s folder with the [siblings] asked for (live by default), sorted. */
export function questTodoFiles(context: PomContext, quest: string, siblings: readonly TodoSibling[] = ['live']): string[] {
    const dir = questFolder(context, quest);
    let names: string[];
    try {
        names = fs.readdirSync(dir);
    } catch {
        return [];
    }
    return names
        .filter((n) => n.endsWith('.todo.yaml') && siblings.includes(todoFileNameOf(n).sibling))
        .map((n) => path.join(dir, n))
        .sort();
}

/** The quests of the context's `_ai`. */
function quests(context: PomContext): string[] {
    try {
        return fs
            .readdirSync(path.join(context.aiFolder, 'quests'), { withFileTypes: true })
            .filter((d) => d.isDirectory())
            .map((d) => d.name)
            .sort();
    } catch {
        return [];
    }
}

/** The first file of [files] holding todo [id], with its text, or null. */
function locate(files: readonly string[], id: string): { file: string; text: string; parsed: TodoText } | null {
    for (const file of files) {
        const text = readTextOrNull(file);
        if (text === null) continue;
        let parsed: TodoText;
        try {
            parsed = TodoText.parse(text);
        } catch {
            continue;
        }
        if (parsed.entryFor(id) !== null) return { file, text, parsed };
    }
    return null;
}

/** Every id of [quest]: live, archived and deleted. */
function questIds(context: PomContext, quest: string): Set<string> {
    const ids = new Set<string>();
    for (const file of questTodoFiles(context, quest, ['live', 'archived', 'deleted'])) {
        try {
            for (const e of TodoText.parse(readTextOrNull(file) ?? 'todos:\n').entries) ids.add(e.id);
        } catch {
            // An unreadable file holds no id the API can see.
        }
    }
    return ids;
}

/** Collects committed writes into one result. */
class WriteLog {
    readonly files: TodoFileChange[] = [];
    readonly blocking: BlockingChange[] = [];
    error: string | null = null;

    add(done: CommittedWrite): boolean {
        this.files.push(...done.files);
        this.blocking.push(...done.blocking);
        if (done.error !== null && this.error === null) this.error = done.error;
        return done.files.length > 0;
    }

    get done(): CommittedWrite {
        return { error: this.error, files: this.files, blocking: this.blocking };
    }
}

/**
 * Rewrites the entries of [file] that [edit] changes: it gets each entry's item map (and raw form) and answers the new
 * map, or null to leave it. One write for the whole file; null when nothing changed.
 */
function editFile(
    context: PomContext,
    file: string,
    edit: (map: Record<string, unknown>, raw: Readonly<Record<string, unknown>>) => Record<string, unknown> | null,
    options: TodoWriteOptions,
): CommittedWrite | null {
    const before = readTextOrNull(file);
    if (before === null) return null;
    let text: TodoText;
    try {
        text = TodoText.parse(before);
    } catch {
        return null;
    }
    for (let i = 0; i < text.entries.length; i++) {
        const entry = text.entries[i];
        const next = edit(todoItemMap(entry.raw), entry.raw);
        if (next !== null) text = TodoText.parse(text.withItem(i, next));
    }
    if (text.text === before) return null;
    return commitTodoText(context, file, before, text.text, () => true, options);
}

const appendNote = (notes: unknown, line: string): string =>
    typeof notes === 'string' && notes.trim() !== '' ? `${notes.trimEnd()}\n${line}` : line;

// ── Move within a quest ─────────────────────────────────────────────────────────────────────────────────────────

/**
 * Moves todo [id] of [quest] from the live file holding it to [targetFile] (a todo file of the same quest's folder),
 * its own text kept. Written target first, source second. Refused, nothing written: no live file holds the id, the
 * target is the source, the target holds the id already, a target outside the quest's folder.
 */
export function moveTodo(
    context: PomContext,
    quest: string,
    id: string,
    targetFile: string,
    options: TodoWriteOptions = {},
): TodoWriteResult {
    const target = absoluteTodoPath(context, targetFile);
    if (path.dirname(target) !== questFolder(context, quest) || !target.endsWith('.todo.yaml')) {
        return refused('refused', `${target} is no todo file of quest ${quest}`);
    }
    const source = locate(questTodoFiles(context, quest), id);
    if (source === null) return refused('notFound', `no live todo file of quest ${quest} holds ${id}`);
    if (path.resolve(source.file) === path.resolve(target)) return refused('refused', `${id} is already in ${target}`);
    const entry = source.parsed.entryFor(id)!;
    const before = todoItemMap(entry.raw);
    const targetBefore = readTextOrNull(target);
    let targetText: TodoText;
    try {
        targetText = TodoText.parse(targetBefore ?? `quest: ${yamlScalar(quest)}\ntodos:\n`);
    } catch (e) {
        return refused('invalid', `${target}: ${(e as Error).message}`, before);
    }
    if (targetText.entryFor(id) !== null) return refused('refused', `${target} already holds a todo ${id}`, before);
    const log = new WriteLog();
    const into = targetText.withInsertedBlock(source.parsed.blockOf(entry.index));
    if (!log.add(commitTodoText(context, target, targetBefore, into, (b) => b.entryFor(id) !== null, options))) {
        return refused('check', log.error ?? 'not written', before);
    }
    log.add(commitTodoText(context, source.file, source.text, source.parsed.withoutTodo(entry.index), (b) => b.entryFor(id) === null, options));
    return finish(log.done, before, before, options);
}

// ── Transfer between quests ─────────────────────────────────────────────────────────────────────────────────────

/** What a transfer did. */
export interface TodoTransferResult extends TodoWriteResult {
    /** The ids moved, in order. */
    readonly moved: readonly string[];
    /** The group members that went along with a moved group todo. */
    readonly withMembers: readonly string[];
    /** The link entries rewritten so the moved todos and those that stayed still name each other. */
    readonly relinked: number;
    /** Ids not moved, with why. */
    readonly skipped: readonly { readonly id: string; readonly reason: string }[];
}

/**
 * Transfers todos [ids] from [fromQuest]'s files (live, archived, deleted, suggested) to [toQuest]'s own file
 * (`todos.<quest>.todo.yaml`) or to the todo file [toFile] (a `workspace.todo.yaml`). Every key travels, its text
 * kept; a todo that leaves its quest gets `[moved from quest: <quest>]` in its notes. A group todo takes its members
 * of the quest along (and theirs). Into another quest, the links follow: a moved todo naming one that stayed names it
 * `<fromQuest>/<id>`, one naming a todo of [toQuest] or another moved todo by its quest names it by its id; a todo of [fromQuest] naming a
 * moved todo names it `<toQuest>/<id>`; another quest's `<fromQuest>/<id>` becomes `<toQuest>/<id>`; reference entries
 * to a moved todo follow it. Refused per id (the others move): an id the quest does not hold, a target that is the
 * source file, a target already holding the id.
 */
export function transferTodos(
    context: PomContext,
    request: { readonly fromQuest: string; readonly ids: readonly string[]; readonly toQuest?: string; readonly toFile?: string },
    options: TodoWriteOptions = {},
): TodoTransferResult {
    const { fromQuest, toQuest } = request;
    const target =
        request.toFile !== undefined
            ? absoluteTodoPath(context, request.toFile)
            : path.join(questFolder(context, toQuest ?? ''), `todos.${toQuest}.todo.yaml`);
    const sourceFiles = questTodoFiles(context, fromQuest, ['live', 'archived', 'deleted']);
    const leaves = toQuest !== fromQuest;
    const withMembers = leaves ? groupMembersOf(context, fromQuest, request.ids).filter((m) => !request.ids.includes(m)) : [];
    const log = new WriteLog();
    const moved: string[] = [];
    const skipped: { id: string; reason: string }[] = [];
    for (const id of [...request.ids, ...withMembers]) {
        const source = locate(sourceFiles, id);
        if (source === null) {
            skipped.push({ id, reason: `${fromQuest} holds no todo ${id}` });
            continue;
        }
        if (path.resolve(source.file) === path.resolve(target)) {
            skipped.push({ id, reason: `${id} is already in ${path.basename(target)}` });
            continue;
        }
        const targetBefore = readTextOrNull(target);
        let targetText: TodoText;
        try {
            targetText = TodoText.parse(targetBefore ?? (toQuest !== undefined ? `quest: ${yamlScalar(toQuest)}\ntodos:\n` : 'todos:\n'));
        } catch (e) {
            skipped.push({ id, reason: `${target}: ${(e as Error).message}` });
            continue;
        }
        if (targetText.entryFor(id) !== null) {
            skipped.push({ id, reason: `${path.basename(target)} already holds a todo ${id}` });
            continue;
        }
        const entry = source.parsed.entryFor(id)!;
        let placed = TodoText.parse(targetText.withInsertedBlock(source.parsed.blockOf(entry.index)));
        if (leaves) {
            const at = placed.entryFor(id)!;
            const map = todoItemMap(at.raw);
            map.notes = appendNote(map.notes, `[moved from quest: ${fromQuest}]`);
            placed = TodoText.parse(placed.withItem(at.index, map));
        }
        if (!log.add(commitTodoText(context, target, targetBefore, placed.text, (b) => b.entryFor(id) !== null, options))) {
            skipped.push({ id, reason: log.error ?? 'not written' });
            continue;
        }
        const sourceNow = TodoText.parse(readTextOrNull(source.file) ?? source.text);
        const at = sourceNow.entryFor(id);
        if (at !== null) {
            const without = TodoText.parse(sourceNow.withoutTodo(at.index)).withFileKey('updated', utcDate(new Date()));
            log.add(commitTodoText(context, source.file, sourceNow.text, without, (b) => b.entryFor(id) === null, options));
        }
        moved.push(id);
    }
    let relinked = 0;
    if (toQuest !== undefined && leaves && moved.length > 0) {
        relinked = relinkAfterTransfer(context, fromQuest, toQuest, new Set(moved), log, options);
    }
    const base = log.files.length === 0
        ? refused(moved.length === 0 && skipped.length > 0 ? 'refused' : 'check', skipped.map((s) => s.reason).join('; ') || 'nothing moved')
        : finish(log.done, null, null, options);
    return { ...base, moved, withMembers: withMembers.filter((m) => moved.includes(m)), relinked, skipped };
}

/** The members of the group todos among [ids] in [quest]'s live files, and theirs, in order. */
function groupMembersOf(context: PomContext, quest: string, ids: readonly string[]): string[] {
    const comprised = new Map<string, string[]>();
    for (const file of questTodoFiles(context, quest)) {
        try {
            for (const e of TodoText.parse(readTextOrNull(file) ?? 'todos:\n').entries) {
                if (Array.isArray(e.raw.comprised_of)) comprised.set(e.id, e.raw.comprised_of.map(String));
            }
        } catch {
            // skipped
        }
    }
    const out: string[] = [];
    const visit = (id: string) => {
        for (const member of comprised.get(id) ?? []) {
            const bare = member.startsWith(`${quest}/`) ? member.slice(quest.length + 1) : member;
            if (bare.includes('/') || out.includes(bare) || ids.includes(bare)) continue;
            out.push(bare);
            visit(bare);
        }
    };
    ids.forEach(visit);
    return out;
}

/** Rewrites one link entry, or keeps it (undefined). */
type LinkRewrite = (entry: string) => string | undefined;

function rewriteLinks(map: Record<string, unknown>, rewrite: LinkRewrite): number {
    let n = 0;
    for (const field of TODO_LINK_FIELDS) {
        const list = map[field];
        if (!Array.isArray(list)) continue;
        map[field] = list.map((entry) => {
            if (typeof entry !== 'string') return entry;
            const next = rewrite(entry);
            if (next === undefined || next === entry) return entry;
            n++;
            return next;
        });
    }
    return n;
}

function relinkAfterTransfer(
    context: PomContext,
    from: string,
    to: string,
    moved: ReadonlySet<string>,
    log: WriteLog,
    options: TodoWriteOptions,
): number {
    let count = 0;
    const apply = (file: string, select: (raw: Readonly<Record<string, unknown>>) => boolean, rewrite: LinkRewrite) => {
        const done = editFile(context, file, (map, raw) => {
            if (!select(raw)) return null;
            let n = rewriteLinks(map, rewrite);
            // A reference entry to a moved todo follows it.
            if (typeof map.ref === 'string' && map.ref.startsWith(`${from}/`) && moved.has(map.ref.slice(from.length + 1))) {
                map.ref = `${to}/${map.ref.slice(from.length + 1)}`;
                n++;
            }
            count += n;
            return n > 0 ? map : null;
        }, options);
        if (done !== null) log.add(done);
    };
    for (const file of questTodoFiles(context, to)) {
        apply(file, (raw) => moved.has(String(raw.id)), (entry) => {
            if (entry.startsWith(`${to}/`)) return entry.slice(to.length + 1);
            // A moved todo naming another moved todo by its old quest names it by its id.
            if (entry.startsWith(`${from}/`) && moved.has(entry.slice(from.length + 1))) return entry.slice(from.length + 1);
            if (entry.includes('/')) return undefined;
            return moved.has(entry) ? undefined : `${from}/${entry}`;
        });
    }
    for (const file of questTodoFiles(context, from, ['live', 'archived', 'deleted'])) {
        apply(file, () => true, (entry) => {
            const id = entry.startsWith(`${from}/`) ? entry.slice(from.length + 1) : entry.includes('/') ? undefined : entry;
            return id !== undefined && moved.has(id) ? `${to}/${id}` : undefined;
        });
    }
    for (const quest of quests(context)) {
        if (quest === from || quest === to) continue;
        for (const file of questTodoFiles(context, quest, ['live', 'archived', 'deleted'])) {
            apply(file, () => true, (entry) => {
                if (!entry.startsWith(`${from}/`)) return undefined;
                const id = entry.slice(from.length + 1);
                return moved.has(id) ? `${to}/${id}` : undefined;
            });
        }
    }
    return count;
}

// ── Renames ─────────────────────────────────────────────────────────────────────────────────────────────────────

/** What a rename did: the references that followed and the stub file written (or that would be). */
export interface TodoRenameResult extends TodoWriteResult {
    readonly references: number;
    readonly stubFile: string | null;
}

/** A todo id's group prefix: everything before its number, a leading number included (`001_cleanup2` → `001_cleanup`). */
export function todoIdPrefix(id: string): string | null {
    const m = /^([0-9]*[^0-9]+)[0-9]/.exec(id);
    return m === null ? null : m[1];
}

/**
 * Renames todo [oldId] of [quest] to [newId]: the todo keeps every key, its notes gain `[renamed from <old>]`, its
 * `updated` is [date]; every `blocked_by` / `dependencies` / `comprised_of` entry naming it follows (`<old>` and
 * `<quest>/<old>` in the quest's live files, `<quest>/<old>` in other quests'), as do `on_done.todos`, `filed_by.todo`
 * and reference entries. An old id among [committedIds] (the host found it committed) keeps a cancelled stub naming
 * the new id in the `-deleted` sibling of its file, for the commit guard (an id may not vanish). Refused, nothing
 * written: an id the schema refuses, an id the quest has already (archived and deleted included), no live todo
 * [oldId].
 */
export function renameTodo(
    context: PomContext,
    quest: string,
    oldId: string,
    newId: string,
    options: TodoWriteOptions & { readonly committedIds?: Iterable<string>; readonly date?: string } = {},
): TodoRenameResult {
    const none = (r: TodoWriteResult): TodoRenameResult => ({ ...r, references: 0, stubFile: null });
    const id = newId.trim();
    if (!TODO_ID_PATTERN.test(id)) return none(refused('idInvalid', `"${id}" is no todo id`));
    const source = locate(questTodoFiles(context, quest), oldId);
    if (source === null) return none(refused('notFound', `${oldId} is in no live todo file of quest ${quest}`));
    if (id === oldId) return none(refused('refused', 'the same id'));
    if (questIds(context, quest).has(id)) {
        return none(refused('idTaken', `quest ${quest} already has a todo ${id} (archived and deleted todos count)`));
    }
    const date = options.date ?? utcDate(new Date());
    const entry = source.parsed.entryFor(oldId)!;
    const before = todoItemMap(entry.raw);
    const map = { ...before, id, notes: appendNote(before.notes, `[renamed from ${oldId}]`), updated: date };
    const log = new WriteLog();
    const renamedText = source.parsed.withItem(entry.index, map);
    if (!log.add(commitTodoText(context, source.file, source.text, renamedText, (b) => b.entryFor(id) !== null, options))) {
        return none(refused('check', log.error ?? 'not written', before));
    }
    const references = followRename(context, quest, oldId, id, log, options);
    const committed = new Set(options.committedIds ?? []);
    let stubFile: string | null = null;
    if (committed.has(oldId)) {
        stubFile = path.join(path.dirname(source.file), siblingName(path.basename(source.file), 'deleted'));
        writeStub(context, quest, stubFile, oldId, id, date, log, options);
    }
    return { ...finish(log.done, before, todoItemMap(map), options), references, stubFile };
}

function siblingName(base: string, stamp: 'deleted' | 'archived'): string {
    const dot = base.indexOf('.');
    return dot === -1 ? `${base}-${stamp}` : `${base.slice(0, dot)}-${stamp}${base.slice(dot)}`;
}

function followRename(context: PomContext, quest: string, oldId: string, newId: string, log: WriteLog, options: TodoWriteOptions): number {
    let count = 0;
    const qualifiedOld = `${quest}/${oldId}`;
    const qualifiedNew = `${quest}/${newId}`;
    const edit = (inQuest: boolean) => (map: Record<string, unknown>): Record<string, unknown> | null => {
        let n = rewriteLinks(map, (e) => (e === qualifiedOld ? qualifiedNew : inQuest && e === oldId ? newId : undefined));
        const onDone = map.on_done as Record<string, unknown> | undefined;
        if (onDone !== undefined && Array.isArray(onDone.todos)) {
            const todos = onDone.todos.map((t) => (t === qualifiedOld ? qualifiedNew : inQuest && t === oldId ? newId : t));
            if (todos.some((t, i) => t !== (onDone.todos as unknown[])[i])) {
                map.on_done = { ...onDone, todos };
                n++;
            }
        }
        const filedBy = map.filed_by as Record<string, unknown> | undefined;
        if (filedBy !== undefined && filedBy.todo === oldId && (String(filedBy.quest ?? '') || (inQuest ? quest : '')) === quest) {
            map.filed_by = { ...filedBy, todo: newId };
            n++;
        }
        if (map.ref === qualifiedOld) {
            map.ref = qualifiedNew;
            if (map.id === oldId) map.id = newId;
            n++;
        }
        count += n;
        return n > 0 ? map : null;
    };
    for (const q of quests(context)) {
        for (const file of questTodoFiles(context, q)) {
            const done = editFile(context, file, edit(q === quest), options);
            if (done !== null) log.add(done);
        }
    }
    return count;
}

function writeStub(
    context: PomContext,
    quest: string,
    stubFile: string,
    oldId: string,
    newId: string,
    date: string,
    log: WriteLog,
    options: TodoWriteOptions,
): void {
    const before = readTextOrNull(stubFile);
    const text = TodoText.parse(before ?? `quest: ${yamlScalar(quest)}\ntodos:\n`);
    if (text.entryFor(oldId) !== null) return;
    const after = text.withInserted({
        id: oldId,
        title: `${oldId}: renamed to ${newId}`,
        description: `Renamed ${date} to ${newId}. The todo lives on under the new id; this entry keeps the old id in the todo corpus.`,
        status: 'cancelled',
        updated: date,
        deleted: date,
    });
    log.add(commitTodoText(context, stubFile, before, after, (b) => b.entryFor(oldId) !== null, options));
}

/** What a prefix rename did. */
export interface TodoPrefixRenameResult extends TodoWriteResult {
    readonly renames: readonly { readonly from: string; readonly to: string }[];
    readonly references: number;
    readonly stubs: number;
    /** Archived or deleted todos of the group, left as they are. */
    readonly keptArchived: number;
    /** The quest's documents (Markdown and YAML, not its todo files or history) still naming `<from><number>`. */
    readonly documents: readonly { readonly file: string; readonly count: number }[];
}

/**
 * Renames the id group [from] of [quest] to [to]: every live todo whose prefix (`todoIdPrefix`) is [from] becomes
 * `<to><rest of its id>` through `renameTodo` — references follow, committed old ids keep stubs. Archived and deleted
 * todos of the group stay. Refused, nothing written: a [to] that is no prefix (empty, a digit after its leading
 * number, a space or path character), the same prefix, a group without live todos, a new id the schema refuses or the
 * quest has already.
 */
export function renameTodoPrefix(
    context: PomContext,
    quest: string,
    from: string,
    to: string,
    options: TodoWriteOptions & { readonly committedIds?: Iterable<string>; readonly date?: string } = {},
): TodoPrefixRenameResult {
    const empty = { renames: [], references: 0, stubs: 0, keptArchived: 0, documents: [] };
    const target = to.trim();
    if (target === '' || /\s|[/\\:*?"<>|#]/.test(target) || /^[0-9]*[^0-9]+[0-9]/.test(target)) {
        return { ...refused('refused', `"${to}" is no id prefix`), ...empty };
    }
    if (target === from) return { ...refused('refused', `the group is already ${from}`), ...empty };
    const live: string[] = [];
    for (const file of questTodoFiles(context, quest)) {
        try {
            for (const e of TodoText.parse(readTextOrNull(file) ?? 'todos:\n').entries) {
                if (todoIdPrefix(e.id) === from) live.push(e.id);
            }
        } catch {
            // skipped
        }
    }
    if (live.length === 0) return { ...refused('notFound', `quest ${quest} has no live todo in group ${from}`), ...empty };
    const renames = live.map((id) => ({ from: id, to: `${target}${id.slice(from.length)}` }));
    const invalid = renames.find((r) => !TODO_ID_PATTERN.test(r.to));
    if (invalid !== undefined) return { ...refused('idInvalid', `"${invalid.to}" is no todo id`), ...empty, renames };
    const all = questIds(context, quest);
    const collisions = renames.map((r) => r.to).filter((id) => all.has(id));
    if (collisions.length > 0) {
        return { ...refused('idTaken', `quest ${quest} already has ${collisions.join(', ')}`), ...empty, renames };
    }
    const keptArchived = [...all].filter((id) => todoIdPrefix(id) === from).length - live.length;
    const documents = documentsNamingPrefix(context, quest, from);
    const log = new WriteLog();
    let references = 0;
    let stubs = 0;
    for (const r of renames) {
        const done = renameTodo(context, quest, r.from, r.to, { ...options, listener: undefined });
        log.add({ error: done.ok ? null : done.error ?? 'refused', files: [...done.files], blocking: [...(done.blocking ?? [])] });
        if (!done.ok && done.files.length === 0) {
            return { ...refused(done.code ?? 'refused', `${r.from}: ${done.error} (the todos before it are renamed)`), ...empty, renames };
        }
        references += done.references;
        if (done.stubFile !== null) stubs++;
    }
    return { ...finish(log.done, null, null, options), renames, references, stubs, keptArchived, documents };
}

function documentsNamingPrefix(context: PomContext, quest: string, prefix: string): { file: string; count: number }[] {
    const root = questFolder(context, quest);
    const pattern = new RegExp(`(?<![A-Za-z0-9_-])${prefix.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}[0-9]`, 'g');
    const found: { file: string; count: number }[] = [];
    const walk = (dir: string, rel: string): void => {
        let entries: fs.Dirent[];
        try {
            entries = fs.readdirSync(dir, { withFileTypes: true });
        } catch {
            return;
        }
        for (const e of entries.sort((a, b) => a.name.localeCompare(b.name))) {
            if (e.name.startsWith('.')) continue;
            const relPath = rel === '' ? e.name : `${rel}/${e.name}`;
            if (e.isDirectory()) {
                if (e.name !== 'history' && e.name !== 'trail') walk(path.join(dir, e.name), relPath);
                continue;
            }
            if (!/\.(md|ya?ml)$/i.test(e.name) || e.name.endsWith('.todo.yaml')) continue;
            const count = (fs.readFileSync(path.join(dir, e.name), 'utf8').match(pattern) ?? []).length;
            if (count > 0) found.push({ file: relPath, count });
        }
    };
    walk(root, '');
    return found;
}

// ── Group membership, decisions, reminder stamps ────────────────────────────────────────────────────────────────

/**
 * Edits todo [id] of [filePath]: [change] gets its item map and answers the new one (or a refusal reason). The
 * change is checked against the model and written through `commitTodoText`.
 */
function editTodo(
    context: PomContext,
    filePath: string,
    id: string,
    change: (map: Record<string, unknown>) => Record<string, unknown> | string,
    options: TodoWriteOptions,
): TodoWriteResult {
    const file = absoluteTodoPath(context, filePath);
    const text = readTextOrNull(file);
    if (text === null) return refused('notFound', `${file} cannot be read`);
    let parsed: TodoText;
    try {
        parsed = TodoText.parse(text);
    } catch (e) {
        return refused('invalid', `${file}: ${(e as Error).message}`);
    }
    const entry = parsed.entryFor(id);
    if (entry === null) return refused('notFound', `${file} holds no todo ${id}`);
    const before = todoItemMap(entry.raw);
    const next = change({ ...before });
    if (typeof next === 'string') return refused('refused', next, before);
    const invalid = recordProblem({ ...entry.raw, ...next }, Object.keys(next));
    if (invalid !== null) return refused('invalid', invalid, before);
    const after = parsed.withItem(entry.index, next);
    if (after === text) return { ok: true, before, after: before, files: [] };
    return finish(commitTodoText(context, file, text, after, (b) => b.entryFor(id) !== null, options), before, todoItemMap(next), options);
}

/** Adds [member] (an id of the group's quest or `<quest>/<id>`) to the group todo [groupId]'s `comprised_of`, at [at]. */
export function addGroupMember(
    context: PomContext,
    filePath: string,
    groupId: string,
    member: string,
    options: TodoWriteOptions & { readonly at?: number } = {},
): TodoWriteResult {
    return editTodo(context, filePath, groupId, (map) => {
        const members = Array.isArray(map.comprised_of) ? [...(map.comprised_of as unknown[])] : [];
        if (members.includes(member)) return `${member} is a member of ${groupId} already`;
        members.splice(options.at ?? members.length, 0, member);
        return { ...map, comprised_of: members };
    }, options);
}

/** Removes [member] from the group todo [groupId]'s `comprised_of` (and from its `phases`). */
export function removeGroupMember(
    context: PomContext,
    filePath: string,
    groupId: string,
    member: string,
    options: TodoWriteOptions = {},
): TodoWriteResult {
    return editTodo(context, filePath, groupId, (map) => {
        const members = Array.isArray(map.comprised_of) ? (map.comprised_of as unknown[]) : [];
        if (!members.includes(member)) return `${member} is no member of ${groupId}`;
        const next: Record<string, unknown> = { ...map, comprised_of: members.filter((m) => m !== member) };
        if (Array.isArray(map.phases)) {
            next.phases = (map.phases as unknown[][]).map((p) => p.filter((m) => m !== member)).filter((p) => p.length > 0);
        }
        return next;
    }, options);
}

/** A decision as it is filed: what has to be decided, the question with its options, and the host's buttons. */
export interface TodoDecisionInput {
    readonly summary: string;
    readonly decision_needed?: string;
    readonly actions?: readonly Record<string, unknown>[];
}

/**
 * Adds an open decision to todo [id] (its actions checked, `decisionActionsError`); a `not-started` or `in-progress`
 * todo goes to `decision-needed` (`statusForNewOpenDecision`), every other status stays.
 */
export function addDecision(
    context: PomContext,
    filePath: string,
    id: string,
    decision: TodoDecisionInput,
    options: TodoWriteOptions = {},
): TodoWriteResult {
    return editTodo(context, filePath, id, (map) => {
        if (decision.summary.trim() === '') return 'a decision needs a summary';
        const problem = decisionActionsError([decision]);
        if (problem !== undefined) return problem;
        const decisions = Array.isArray(map.decisions) ? [...(map.decisions as unknown[])] : [];
        decisions.push({ ...decision });
        const status = statusForNewOpenDecision(map, { decisions }) ?? map.status;
        return status === undefined ? { ...map, decisions } : { ...map, decisions, status };
    }, options);
}

/** Writes the answer of decision [index] of todo [id]; an answer never changes the status ("" reopens it). */
export function answerDecision(
    context: PomContext,
    filePath: string,
    id: string,
    index: number,
    answer: string,
    options: TodoWriteOptions = {},
): TodoWriteResult {
    return editTodo(context, filePath, id, (map) => {
        const decisions = Array.isArray(map.decisions) ? [...(map.decisions as Record<string, unknown>[])] : [];
        if (index < 0 || index >= decisions.length) return `todo ${id} has no decision ${index}`;
        const d = { ...decisions[index] };
        if (answer === '') delete d.decision;
        else d.decision = answer;
        decisions[index] = d;
        return { ...map, decisions };
    }, options);
}

/** The reminder stamps a host writes after it rang. */
export interface TodoReminderStamp {
    /** The one reminder for `due` was sent (an instant with its offset). */
    readonly dueReminded?: string;
    /** A one-shot reminder (by its position in `reminders`) rang or was dismissed, or is snoozed. */
    readonly reminder?: { readonly index: number; readonly acknowledged?: string; readonly snoozedUntil?: string };
    /** The `remind` schedule rang: when it rings next (null: it ended), and its count goes up by one. */
    readonly remind?: { readonly nextRemind: string | null };
}

/** Writes reminder [stamp] onto todo [id]. */
export function stampReminder(
    context: PomContext,
    filePath: string,
    id: string,
    stamp: TodoReminderStamp,
    options: TodoWriteOptions = {},
): TodoWriteResult {
    return editTodo(context, filePath, id, (map) => {
        const next: Record<string, unknown> = { ...map };
        if (stamp.dueReminded !== undefined) next.due_reminded = stamp.dueReminded;
        if (stamp.reminder !== undefined) {
            const reminders = Array.isArray(map.reminders) ? [...(map.reminders as Record<string, unknown>[])] : [];
            const r = reminders[stamp.reminder.index];
            if (r === undefined) return `todo ${id} has no reminder ${stamp.reminder.index}`;
            reminders[stamp.reminder.index] = {
                ...r,
                ...(stamp.reminder.acknowledged !== undefined ? { acknowledged: stamp.reminder.acknowledged } : {}),
                ...(stamp.reminder.snoozedUntil !== undefined ? { snoozed_until: stamp.reminder.snoozedUntil } : {}),
            };
            next.reminders = reminders;
        }
        if (stamp.remind !== undefined) {
            if (map.remind === undefined) return `todo ${id} has no remind schedule`;
            if (stamp.remind.nextRemind === null) delete next.next_remind;
            else next.next_remind = stamp.remind.nextRemind;
            next.remind_count = (typeof map.remind_count === 'number' ? map.remind_count : 0) + 1;
        }
        return next;
    }, options);
}
