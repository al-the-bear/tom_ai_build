/**
 * The `todos` module's bulk moves and restore (written new from the extension's behaviour): archive or delete a list
 * of todos of one file in one call, with a skip and its reason per id; archive every completed todo, delete every
 * cancelled one; restore todos from an `-archived` / `-deleted` sibling into their live file.
 *
 * Each is one splice per file: the target written first, then the decisions journal, then the source — the order that
 * cannot lose a todo (an interruption leaves it in both files, and running the move again replaces the copy in the
 * target, keyed by id). Every write is read back, keeps `blocking` in step, reports the files it changed and the todos
 * that left the live corpus, and calls the host's listener (DP-part-ts-api-2).
 */

import * as path from 'path';

import { PomContext } from './context';
import { readQuestTodos, todoFileNameOf } from './todoRead';
import { TodoText, todoItemMap } from './todoText';
import { writeFileAtomic } from './files';
import { BlockingChange } from './todoBlocking';
import {
    absoluteTodoPath,
    commitTodoText,
    decisionsJournalName,
    newTodoFileText,
    planTodoRelocation,
    readTextOrNull,
    RetiredTodo,
    retiredTodoOf,
    TodoFileChange,
    TodoRelocationKind,
    todoRelocationRefusal,
    todoSiblingName,
    TodoWriteOptions,
    TodoWriteResult,
    utcDate,
} from './todoWrite';

/** An id a move did not move, and why. */
export interface TodoMoveSkip {
    readonly id: string;
    readonly reason: string;
}

/** What a bulk move or a restore did: what moved, what was skipped and why, and the files it changed. */
export interface TodoMoveResult extends TodoWriteResult {
    /** The ids moved, in file order. */
    readonly moved: readonly string[];
    /** The moved ids the target held already (a copy left by an interrupted move), replaced in place. */
    readonly replaced: readonly string[];
    /** The ids asked for but not moved, each with its reason. */
    readonly skipped: readonly TodoMoveSkip[];
    /** The file the todos went to; `''` when the whole move was refused. */
    readonly targetFile: string;
    readonly files: readonly TodoFileChange[];
    readonly blocking: readonly BlockingChange[];
    readonly retired: readonly RetiredTodo[];
}

/** Options of the bulk moves. */
export interface TodoMoveOptions extends TodoWriteOptions {
    /** Move whatever the status (the todo panel's Archive / Delete on the user's selection). Default false. */
    readonly anyStatus?: boolean;
    /** Archive: drop the queue run's `last_answer` (the archive keeps the todo, not the answer). Default false. */
    readonly dropLastAnswer?: boolean;
    /**
     * Archive: a completed todo without `completed_date` gets its `updated` date, else the move's date, so nothing
     * reaches the archive undated. Default false.
     */
    readonly dateCompleted?: boolean;
    readonly now?: Date;
    /** The stamp's date `YYYY-MM-DD`; default [now]'s UTC date. */
    readonly date?: string;
}

const moveRefused = (code: string, error: string, ids: readonly string[], reason = error): TodoMoveResult => ({
    ok: false,
    code,
    error,
    before: null,
    after: null,
    moved: [],
    replaced: [],
    skipped: ids.map((id) => ({ id, reason })),
    targetFile: '',
    files: [],
    blocking: [],
    retired: [],
});

/** The completion date of a todo last changed [updated]: that date when it is one, else [fallback]. */
export function completionDateOf(updated: unknown, fallback: string): string {
    const value = updated instanceof Date ? updated.toISOString() : typeof updated === 'string' ? updated : '';
    const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(value.trim());
    if (m === null) return fallback;
    const d = new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3])));
    return d.getUTCFullYear() === Number(m[1]) && d.getUTCMonth() === Number(m[2]) - 1 && d.getUTCDate() === Number(m[3])
        ? m[0]
        : fallback;
}

/**
 * The completed generated wrappers (`generated: true`, completed, one member) of [text] whose member is among [ids]
 * and goes along (completed, or any status with [anyStatus]): a wrapper a process item filed around a todo is archived
 * with it. Unreadable text: none.
 */
export function completedWrappersOf(text: string, ids: readonly string[], anyStatus: boolean): string[] {
    let file: TodoText;
    try {
        file = TodoText.parse(text);
    } catch {
        return [];
    }
    const statusOf = new Map(file.entries.map((e) => [e.id, String(e.raw.status ?? '')]));
    return file.entries
        .filter((e) => {
            const members = Array.isArray(e.raw.comprised_of) ? (e.raw.comprised_of as unknown[]).map(String) : [];
            if (e.raw.generated !== true || e.raw.status !== 'completed' || members.length !== 1 || ids.includes(e.id)) return false;
            return ids.includes(members[0]) && (anyStatus || statusOf.get(members[0]) === 'completed');
        })
        .map((e) => e.id);
}

interface MoveSpec {
    readonly kind: TodoRelocationKind;
    /** The ids asked for; undefined for a move of every eligible todo. */
    readonly ids?: readonly string[];
    readonly eligible: (status: string) => boolean;
    readonly ineligibleReason: string;
}

/**
 * Archives the todos [ids] of [filePath] to its `-archived` sibling, each stamped `archived: <date>`; a todo not
 * completed is skipped (unless `anyStatus`), and a completed generated wrapper of a moved todo goes along. A sibling
 * file as source refuses the whole move.
 */
export function archiveTodos(context: PomContext, filePath: string, ids: readonly string[], options: TodoMoveOptions = {}): TodoMoveResult {
    const file = absoluteTodoPath(context, filePath);
    const text = readTextOrNull(file);
    const wrappers = text === null ? [] : completedWrappersOf(text, ids, options.anyStatus === true);
    return moveTodos(context, file, {
        kind: 'archive',
        ids: [...ids, ...wrappers],
        eligible: options.anyStatus === true ? () => true : (s) => s === 'completed',
        ineligibleReason: 'Only completed todos can be archived',
    }, options);
}

/**
 * Deletes the todos [ids] of [filePath] to its `-deleted` sibling, each stamped `deleted: <date>`; a completed todo is
 * skipped (it is archived; unless `anyStatus`).
 */
export function deleteTodos(context: PomContext, filePath: string, ids: readonly string[], options: TodoMoveOptions = {}): TodoMoveResult {
    return moveTodos(context, absoluteTodoPath(context, filePath), {
        kind: 'delete',
        ids,
        eligible: options.anyStatus === true ? () => true : (s) => s !== 'completed',
        ineligibleReason: 'Completed todos can only be archived, not deleted',
    }, options);
}

/** Archives every completed todo of [filePath]. */
export function archiveAllCompleted(context: PomContext, filePath: string, options: TodoMoveOptions = {}): TodoMoveResult {
    return moveTodos(context, absoluteTodoPath(context, filePath), {
        kind: 'archive',
        eligible: (s) => s === 'completed',
        ineligibleReason: 'Only completed todos can be archived',
    }, { ...options, anyStatus: false });
}

/** Deletes every cancelled todo of [filePath]. */
export function deleteAllCancelled(context: PomContext, filePath: string, options: TodoMoveOptions = {}): TodoMoveResult {
    return moveTodos(context, absoluteTodoPath(context, filePath), {
        kind: 'delete',
        eligible: (s) => s === 'cancelled',
        ineligibleReason: 'Only cancelled todos are moved by delete-all-cancelled',
    }, { ...options, anyStatus: true });
}

function moveTodos(context: PomContext, file: string, spec: MoveSpec, options: TodoMoveOptions): TodoMoveResult {
    const asked = spec.ids ?? [];
    const sourceName = todoFileNameOf(file);
    if (sourceName.sibling !== 'live') {
        return moveRefused('refused', 'Source file is already an archived/deleted todo file', asked);
    }
    const text = readTextOrNull(file);
    if (text === null) return moveRefused('notFound', `Source todo file not found: ${file}`, asked);
    let source: TodoText;
    try {
        source = TodoText.parse(text);
    } catch (e) {
        return moveRefused('invalid', `${file}: ${(e as Error).message}`, asked, `Todo file is malformed: ${file}`);
    }
    const now = options.now ?? new Date();
    const date = options.date ?? utcDate(now);
    const targetFile = todoSiblingName(file, spec.kind);
    const targetBefore = readTextOrNull(targetFile);
    const quest = source.quest ?? sourceName.quest;
    const journalFile = quest === null ? null : path.join(path.dirname(file), decisionsJournalName(quest));
    const journalBefore = journalFile === null ? null : readTextOrNull(journalFile);

    const wanted = spec.ids === undefined ? null : new Set(spec.ids);
    const skipped: TodoMoveSkip[] = [];
    const chosen: string[] = [];
    const seen = new Set<string>();
    for (const e of source.entries) {
        if (wanted !== null && !wanted.has(e.id)) continue;
        if (seen.has(e.id)) continue;
        seen.add(e.id);
        if (!spec.eligible(String(e.raw.status ?? 'not-started'))) {
            if (wanted !== null) skipped.push({ id: e.id, reason: spec.ineligibleReason });
            continue;
        }
        chosen.push(e.id);
    }
    if (wanted !== null) for (const id of wanted) if (!seen.has(id)) skipped.push({ id, reason: 'Todo not found in source file' });

    const moved: string[] = [];
    const replaced: string[] = [];
    const retired: RetiredTodo[] = [];
    let targetText: string | null = targetBefore;
    let journalText: string | null = journalBefore;
    let journalChanged = false;
    try {
        for (const id of chosen) {
            source = prepared(source, id, spec.kind, date, options);
            const entry = source.entryFor(id);
            if (entry === null) continue;
            const refusal = todoRelocationRefusal(source, file, entry.index, spec.kind, true);
            if (refusal !== null) {
                skipped.push({ id, reason: refusal });
                continue;
            }
            if (targetText !== null && TodoText.parse(targetText).entryFor(id) !== null) replaced.push(id);
            const plan = planTodoRelocation({
                source, fileName: file, index: entry.index, kind: spec.kind, date, now,
                target: targetText, journal: journalText, anyStatus: true,
            });
            const leaving = retiredTodoOf(file, entry.raw, spec.kind);
            if (leaving !== null) retired.push(leaving);
            targetText = plan.targetText;
            if (plan.journalText !== null) {
                journalText = plan.journalText;
                journalChanged = true;
            }
            source = TodoText.parse(plan.sourceText);
            moved.push(id);
        }
    } catch (e) {
        return moveRefused('invalid', (e as Error).message, asked, (e as Error).message);
    }
    const base = { before: null, after: null, moved, replaced, skipped, targetFile };
    if (moved.length === 0 || targetText === null) return { ...base, ok: true, files: [], blocking: [], retired: [] };

    const target = commitTodoText(context, targetFile, targetBefore, targetText, (back) => moved.every((id) => back.entryFor(id) !== null), options);
    if (target.files.length === 0) {
        return { ...moveRefused('check', target.error ?? 'not written', asked), skipped };
    }
    const files = [...target.files];
    const blocking = [...target.blocking];
    if (journalChanged && journalFile !== null && journalText !== null) {
        try {
            writeFileAtomic(journalFile, journalText);
            files.push({ path: journalFile, before: journalBefore, after: journalText });
        } catch (e) {
            const result: TodoMoveResult = {
                ...base, ok: false, code: 'io', error: `${journalFile}: ${(e as Error).message}`, files, blocking, retired: [],
            };
            options.listener?.(result);
            return result;
        }
    }
    const written = commitTodoText(context, file, text, source.text, (back) => moved.every((id) => back.entryFor(id) === null), options);
    files.push(...written.files);
    blocking.push(...written.blocking);
    const error = target.error ?? written.error;
    const result: TodoMoveResult = written.files.length === 0 || error !== null
        ? { ...base, ok: false, code: written.files.length === 0 ? 'check' : 'blocking', error: error ?? 'source not written', files, blocking, retired: written.files.length === 0 ? [] : retired }
        : { ...base, ok: true, files, blocking, retired };
    options.listener?.(result);
    return result;
}

/** Todo [id] of [source] made ready for the move: its `last_answer` dropped and its completion dated, as asked. */
function prepared(source: TodoText, id: string, kind: TodoRelocationKind, date: string, options: TodoMoveOptions): TodoText {
    if (kind !== 'archive') return source;
    const entry = source.entryFor(id);
    if (entry === null) return source;
    const map = todoItemMap(entry.raw);
    let changed = false;
    if (options.dropLastAnswer === true && 'last_answer' in map) {
        delete map.last_answer;
        changed = true;
    }
    if (options.dateCompleted === true && map.status === 'completed' && (map.completed_date === undefined || map.completed_date === '')) {
        map.completed_date = completionDateOf(map.updated, date);
        changed = true;
    }
    return changed ? TodoText.parse(source.withItem(entry.index, map)) : source;
}

/** The live file an `-archived` / `-deleted` sibling [file] belongs to (the suffix of its first dot-segment dropped). */
export function liveTodoFileName(file: string): string {
    const base = path.basename(file);
    const dot = base.indexOf('.');
    const head = dot === -1 ? base : base.slice(0, dot);
    const live = head.replace(/-(archived|deleted)$/, '');
    return path.join(path.dirname(file), dot === -1 ? live : live + base.slice(dot));
}

/**
 * Restores the todos [ids] of the `-archived` / `-deleted` sibling [filePath] into its live file (created when
 * missing): the `archived:` / `deleted:` stamp removed, every other key kept as written. Skipped per id: one the
 * sibling does not hold, and one already live in the quest (an id is never live twice). A source that is no sibling
 * refuses the whole restore.
 */
export function restoreTodos(context: PomContext, filePath: string, ids: readonly string[], options: TodoMoveOptions = {}): TodoMoveResult {
    const file = absoluteTodoPath(context, filePath);
    const name = todoFileNameOf(file);
    if (name.sibling === 'live') return moveRefused('refused', 'Only an archived or deleted todo can be restored', ids);
    const text = readTextOrNull(file);
    if (text === null) return moveRefused('notFound', `Todo file not found: ${file}`, ids);
    let source: TodoText;
    try {
        source = TodoText.parse(text);
    } catch (e) {
        return moveRefused('invalid', `${file}: ${(e as Error).message}`, ids, `Todo file is malformed: ${file}`);
    }
    const now = options.now ?? new Date();
    const date = options.date ?? utcDate(now);
    const targetFile = liveTodoFileName(file);
    const targetBefore = readTextOrNull(targetFile);
    let target: TodoText;
    try {
        target = TodoText.parse(targetBefore ?? `${newTodoFileText(source, date)}`);
    } catch (e) {
        return moveRefused('invalid', `${targetFile}: ${(e as Error).message}`, ids, `Todo file is malformed: ${targetFile}`);
    }
    const live = new Set(target.entries.map((e) => e.id));
    const quest = source.quest ?? name.quest;
    if (quest !== null) for (const hit of readQuestTodos(context, quest).entries()) live.add(hit.entry.id);

    const wanted = new Set(ids);
    const moved: string[] = [];
    const skipped: TodoMoveSkip[] = [];
    for (const e of [...source.entries]) {
        if (!wanted.has(e.id)) continue;
        wanted.delete(e.id);
        if (live.has(e.id)) {
            skipped.push({ id: e.id, reason: `The live file ${path.basename(targetFile)} or another live file of the quest already holds a todo ${e.id}` });
            continue;
        }
        const entry = source.entryFor(e.id);
        if (entry === null) continue;
        const map = todoItemMap(entry.raw);
        delete map.archived;
        delete map.deleted;
        const block = TodoText.parse(source.withItem(entry.index, map)).blockOf(entry.index);
        target = TodoText.parse(target.withInsertedBlock(block));
        source = TodoText.parse(source.withoutTodo(entry.index));
        live.add(e.id);
        moved.push(e.id);
    }
    for (const id of wanted) skipped.push({ id, reason: 'Todo not found in the archived / deleted file' });
    const base = { before: null, after: null, moved, replaced: [] as string[], skipped, targetFile, retired: [] as RetiredTodo[] };
    if (moved.length === 0) return { ...base, ok: true, files: [], blocking: [] };

    const targetText = target.withFileKey('updated', date);
    const sourceText = source.withFileKey('updated', date);
    const into = commitTodoText(context, targetFile, targetBefore, targetText, (back) => moved.every((id) => back.entryFor(id) !== null), options);
    if (into.files.length === 0) return { ...moveRefused('check', into.error ?? 'not written', ids), skipped };
    const out = commitTodoText(context, file, text, sourceText, (back) => moved.every((id) => back.entryFor(id) === null), options);
    const files = [...into.files, ...out.files];
    const blocking = [...into.blocking, ...out.blocking];
    const error = into.error ?? out.error;
    const result: TodoMoveResult = out.files.length === 0 || error !== null
        ? { ...base, ok: false, code: out.files.length === 0 ? 'check' : 'blocking', error: error ?? 'source not written', files, blocking }
        : { ...base, ok: true, files, blocking };
    options.listener?.(result);
    return result;
}
