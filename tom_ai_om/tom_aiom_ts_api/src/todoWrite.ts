/**
 * The `todos` module, its writing half: create, update, delete and archive, each a splice into the file's own text
 * (`TodoText`), written atomically (a temporary file renamed over the file) and read back to check it holds the
 * change. A write is refused when the todo changed since the caller read it. Every write reports what it changed and
 * calls the host's listener (decision DP-part-ts-api-2); the API runs no reaction itself.
 *
 * Delete and archive are moves to the file's `-deleted` / `-archived` sibling, stamped with the date; an archived
 * todo with decisions is recorded in the quest's decisions journal, in the format the workspace's tooling writes.
 */

import * as fs from 'fs';
import * as path from 'path';

import { AiomFormatError, TodoRecord } from 'tom_aiom_ts';

import { PomContext, resolvePomPath } from './context';
import { readQuestTodos, todoFileNameOf } from './todoRead';
import { plainEquals, TodoText, TodoTextFormatError, todoItemMap } from './todoText';
import { yamlScalar } from './yamlLines';
import { BlockingCache, BlockingChange, sharedBlockingCache, syncBlockingAfterWrite } from './todoBlocking';
import { writeFileAtomic } from './files';

export { writeFileAtomic } from './files';

/** The id pattern of a todo (tom_todo_model `tomTodoIdPattern`). */
export const TODO_ID_PATTERN = /^(?=.*[a-zäñößü])[a-z0-9][a-z0-9_äñößü-]*$/u;

/** The id pattern of an issue item (tom_todo_model `tomIssueIdPattern`). */
export const ISSUE_ID_PATTERN = /^[A-Z][A-Z0-9]{1,5}-[a-z][a-l][a-zßäñöü][a-x][A-Za-zÄÖÜäöüŒœ]{2}[a-z]?$/u;

/** Which sibling a todo moves to. */
export type TodoRelocationKind = 'archive' | 'delete';

const STAMP: Record<TodoRelocationKind, 'archived' | 'deleted'> = { archive: 'archived', delete: 'deleted' };

/** The sibling of [fileName] for [kind]: the first dot-segment suffixed (`todos-archived.q.todo.yaml`). */
export function todoSiblingName(fileName: string, kind: TodoRelocationKind): string {
    const base = path.basename(fileName);
    const dot = base.indexOf('.');
    const named = dot === -1 ? `${base}-${STAMP[kind]}` : `${base.slice(0, dot)}-${STAMP[kind]}${base.slice(dot)}`;
    return path.join(path.dirname(fileName), named);
}

/**
 * Why todo [index] of [source] (named [fileName]) cannot be relocated by [kind], or null: a sibling file keeps its
 * todos, only a completed todo is archived, and a completed todo is not deleted ([anyStatus]: any status moves, as the
 * todo panel's buttons move the user's selection).
 */
export function todoRelocationRefusal(
    source: TodoText,
    fileName: string,
    index: number,
    kind: TodoRelocationKind,
    anyStatus = false,
): string | null {
    if (todoFileNameOf(fileName).sibling !== 'live') return 'This is an archived or deleted todo file; its todos stay here.';
    if (anyStatus) return null;
    const completed = source.entries[index].raw.status === 'completed';
    if (kind === 'archive' && !completed) return 'Only a completed todo is archived.';
    if (kind === 'delete' && completed) return 'A completed todo is archived, not deleted.';
    return null;
}

/** The decisions journal's file name for [quest]. */
export function decisionsJournalName(quest: string): string {
    return `decisions.${quest}.md`;
}

/** The preamble a new decisions journal starts with. */
export function decisionsJournalHeader(quest: string): string {
    return [
        `# Decisions — ${quest}`,
        '',
        'What was decided on the todos of this quest, copied here when each todo',
        'was archived so the reasoning outlives the todo. Only todos that reached',
        '`completed` are recorded — one archived half-done was abandoned, not',
        'concluded. Entries that say _(not decided)_ were archived with the',
        'question still open.',
        'Appended to: the newest entry is at the bottom.',
        '',
        '',
    ].join('\n');
}

const inline = (text: string): string => text.replace(/\r\n/g, '\n').trim().split('\n').join('\n     ');

/** One journal entry for the todo [raw] archived at [at], ending in one newline, or `''` without decisions. */
export function decisionJournalEntry(raw: Readonly<Record<string, unknown>>, at: Date): string {
    const decisions = Array.isArray(raw.decisions) ? (raw.decisions as Array<Record<string, unknown>>) : [];
    if (decisions.length === 0) return '';
    const headline = typeof raw.title === 'string' ? raw.title : '';
    const title = (headline.trim() !== '' ? headline : typeof raw.description === 'string' ? raw.description : '').trim();
    const heading = title === '' ? `\`${String(raw.id)}\`` : `\`${String(raw.id)}\` — ${title}`;
    const lines = [`## ${at.toISOString()} — ${heading}`, ''];
    decisions.forEach((d, i) => {
        lines.push(`${i + 1}. **${String(d.summary ?? '')}**`);
        const needed = typeof d.decision_needed === 'string' ? d.decision_needed : '';
        if (needed.trim() !== '') lines.push(`   - **Needed:** ${inline(needed)}`);
        const decision = typeof d.decision === 'string' ? d.decision : '';
        lines.push(decision.trim() !== '' ? `   - **Decided:** ${inline(decision)}` : '   - **Decided:** _(not decided)_');
    });
    lines.push('');
    return lines.join('\n');
}

/** A calendar date `YYYY-MM-DD` of [date] in UTC. */
export function utcDate(date: Date): string {
    return date.toISOString().slice(0, 10);
}

/** The three files after todo [index] of [source] moves by [kind]; `targetText` and `sourceText` always. */
export interface TodoRelocationPlan {
    readonly targetText: string;
    readonly sourceText: string;
    /** The journal's text with the entry, or null when no entry is written. */
    readonly journalText: string | null;
}

/**
 * The texts after todo [index] of [source] moves by [kind] on [date] (`YYYY-MM-DD`), the journal stamped [now].
 * [target] is the sibling's current text (null: a new sibling); [journal] the journal's (null: a new one). The sibling
 * is keyed by id, so a run again after an interruption replaces the todo there. Throws when the move is refused.
 */
export function planTodoRelocation(options: {
    readonly source: TodoText;
    readonly fileName: string;
    readonly index: number;
    readonly kind: TodoRelocationKind;
    readonly date: string;
    readonly now: Date;
    readonly target?: string | null;
    readonly journal?: string | null;
    readonly anyStatus?: boolean;
}): TodoRelocationPlan {
    const { source, fileName, index, kind, date, now } = options;
    const refused = todoRelocationRefusal(source, fileName, index, kind, options.anyStatus === true);
    if (refused !== null) throw new Error(refused);
    const entry = source.entries[index];
    const block = source.blockWith(index, STAMP[kind], date);

    let targetText: string;
    if (options.target === undefined || options.target === null) {
        targetText = newSibling(source, date) + block;
    } else {
        let file = TodoText.parse(options.target);
        const existing = file.entryFor(entry.id);
        let at = file.entries.length;
        if (existing !== null) {
            at = existing.index;
            file = TodoText.parse(file.withoutTodo(existing.index));
        }
        file = TodoText.parse(file.withInsertedBlock(block, at));
        targetText = file.withFileKey('updated', date);
    }

    let journalText: string | null = null;
    const quest = journalQuest(source, fileName, index, kind);
    if (quest !== null) {
        journalText = (options.journal ?? decisionsJournalHeader(quest)) + decisionJournalEntry(entry.raw, now);
    }
    const sourceText = TodoText.parse(source.withoutTodo(index)).withFileKey('updated', date);
    return { targetText, sourceText, journalText };
}

function journalQuest(source: TodoText, fileName: string, index: number, kind: TodoRelocationKind): string | null {
    const decisions = source.entries[index].raw.decisions;
    if (kind !== 'archive' || !Array.isArray(decisions) || decisions.length === 0) return null;
    const quest = source.quest ?? todoFileNameOf(fileName).quest;
    return quest === null || quest === '' ? null : quest;
}

/** The header of a new todo file beside [source] on [date]: its schema line, its quest, `created`, `updated`, `todos:`. */
export function newTodoFileText(source: TodoText, date: string): string {
    return newSibling(source, date);
}

function newSibling(source: TodoText, date: string): string {
    const nl = source.newline;
    let out = '';
    if (source.schemaRef !== null) out += `# yaml-language-server: $schema=${source.schemaRef}${nl}`;
    if (source.quest !== null) out += `quest: ${yamlScalar(source.quest)}${nl}`;
    out += `created: ${yamlScalar(date)}${nl}`;
    out += `updated: ${yamlScalar(date)}${nl}`;
    out += `todos:${nl}`;
    return out;
}

// ── Writing files ───────────────────────────────────────────────────────────────────────────────────────────────

/** One file a write changed: its text before (null: it did not exist) and after. */
export interface TodoFileChange {
    readonly path: string;
    readonly before: string | null;
    readonly after: string;
}

/** What a write did: the todo before and after (its item map), and the files it changed; or why it was refused. */
export interface TodoWriteResult {
    readonly ok: boolean;
    /** Why the write was refused or failed; absent when it is done. */
    readonly error?: string;
    /** `notFound`, `changed` (the todo changed since it was read), `idInvalid`, `idTaken`, `invalid`, `refused`, `check`, `io`. */
    readonly code?: string;
    readonly before: Readonly<Record<string, unknown>> | null;
    readonly after: Readonly<Record<string, unknown>> | null;
    readonly files: readonly TodoFileChange[];
    /** The todos whose `blocking` the write's sync rewrote (in [files] too). */
    readonly blocking?: readonly BlockingChange[];
    /**
     * The todos that left the live corpus (archived or deleted; a suggestion never was in it), so the host can run its
     * retire listeners (a process in progress on one is ended there).
     */
    readonly retired?: readonly RetiredTodo[];
}

/** A todo that left the live corpus, with its `processes` entries as the file held them. */
export interface RetiredTodo {
    /** The quest whose folder holds the file. */
    readonly quest: string;
    readonly id: string;
    readonly processes: readonly unknown[];
    readonly kind: 'archived' | 'deleted';
    /** A reference entry's record (`<quest>/<id>`): a pointer left the live files. */
    readonly ref?: string;
}

/** The retired-todo entry of [raw] moved out of [file] by [kind], or null when the file is no live corpus file. */
export function retiredTodoOf(file: string, raw: Readonly<Record<string, unknown>>, kind: TodoRelocationKind): RetiredTodo | null {
    const name = todoFileNameOf(file);
    if (name.sibling !== 'live' || name.kind === 'suggested') return null;
    return {
        quest: name.quest ?? path.basename(path.dirname(file)),
        id: String(raw.id),
        processes: Array.isArray(raw.processes) ? [...(raw.processes as unknown[])] : [],
        kind: kind === 'archive' ? 'archived' : 'deleted',
        ...(typeof raw.ref === 'string' ? { ref: raw.ref } : {}),
    };
}

/** The host's listener: called with every write that changed something (DP-part-ts-api-2). */
export type TodoWriteListener = (result: TodoWriteResult) => void;

export const refused = (code: string, error: string, before: Readonly<Record<string, unknown>> | null = null): TodoWriteResult => ({
    ok: false,
    code,
    error,
    before,
    after: null,
    files: [],
});

export function readTextOrNull(filePath: string): string | null {
    try {
        return fs.readFileSync(filePath, 'utf8');
    } catch {
        return null;
    }
}

/** [filePath] (absolute, or relative to `_ai`) at the real path of its folder (`resolvePomPath`). */
export function absoluteTodoPath(context: PomContext, filePath: string): string {
    return resolvePomPath(context, filePath);
}

/**
 * Writes [after] over [filePath] (whose text was [before]) and reads it back: [holds] checks the re-read text. On a
 * failed check the old text is put back and the write reported as failed.
 */
function writeChecked(filePath: string, before: string | null, after: string, holds: (text: TodoText) => boolean): string | null {
    try {
        writeFileAtomic(filePath, after);
    } catch (e) {
        return `${filePath} could not be written: ${(e as Error).message}`;
    }
    const back = readTextOrNull(filePath);
    let ok = back === after;
    if (ok) {
        try {
            ok = holds(TodoText.parse(back as string));
        } catch {
            ok = false;
        }
    }
    if (ok) return null;
    if (before !== null) writeFileAtomic(filePath, before);
    return `${filePath} did not read back with the change; the old text is restored`;
}

/** Options every write takes. */
export interface TodoWriteOptions {
    /** Called with the result of a write that changed something. */
    readonly listener?: TodoWriteListener;
    /** The stat cache of the `blocking` sync; default the one the writes share. */
    readonly blockingCache?: BlockingCache;
    /** Recompute `blocking` after the write (default true). */
    readonly syncBlocking?: boolean;
}

/** What a committed write did: its error, or the files it changed (the `blocking` sync's included). */
export interface CommittedWrite {
    readonly error: string | null;
    readonly files: TodoFileChange[];
    readonly blocking: BlockingChange[];
}

/**
 * Writes [after] over [filePath] (whose text was [before]), reads it back ([holds] checks it; a failed check puts the
 * old text back), then keeps `blocking` in step across every quest. The write stands when the sync fails: the
 * failure is reported in `error` with the files changed so far.
 */
export function commitTodoText(
    context: PomContext,
    filePath: string,
    before: string | null,
    after: string,
    holds: (text: TodoText) => boolean,
    options: TodoWriteOptions = {},
): CommittedWrite {
    const failed = writeChecked(filePath, before, after, holds);
    if (failed !== null) return { error: failed, files: [], blocking: [] };
    const files: TodoFileChange[] = [{ path: filePath, before, after }];
    if (options.syncBlocking === false) return { error: null, files, blocking: [] };
    try {
        const blocking = syncBlockingAfterWrite(context, filePath, before, after, options.blockingCache ?? sharedBlockingCache);
        // The written file and every file the sync rewrote, once each: the text before the write, the text after all.
        for (const b of blocking) {
            const known = files.findIndex((f) => path.resolve(f.path) === path.resolve(b.file));
            if (known >= 0) files[known] = { ...files[known], after: b.after };
            else files.push({ path: b.file, before: b.before, after: b.after });
        }
        return { error: null, files, blocking };
    } catch (e) {
        return { error: `${filePath} is written; keeping blocking in step failed: ${(e as Error).message}`, files, blocking: [] };
    }
}

/**
 * Updates todo [id] of the file [filePath]: each key of [changes] replaces the todo's value as a whole; a `null`
 * removes it. With [expected] (the todo's item map or entry as the caller read it), the write is refused when the
 * todo changed since. Only the changed keys' lines differ.
 */
export function updateTodo(
    context: PomContext,
    filePath: string,
    id: string,
    changes: Readonly<Record<string, unknown>>,
    options: TodoWriteOptions & { readonly expected?: Readonly<Record<string, unknown>> } = {},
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
    if (options.expected !== undefined && !plainEquals(before, todoItemMap(options.expected))) {
        return refused('changed', `todo ${id} changed since it was read; read it again`, before);
    }
    const edited: Record<string, unknown> = { ...before };
    for (const [k, v] of Object.entries(changes)) {
        if (v === null || v === undefined) delete edited[k];
        else edited[k] = v;
    }
    const invalid = recordProblem({ ...entry.raw, ...edited }, Object.keys(changes));
    if (invalid !== null) return refused('invalid', invalid, before);
    const after = parsed.withItem(entry.index, edited);
    if (after === text) return { ok: true, before, after: before, files: [] };
    const done = commitTodoText(context, file, text, after, (back) => {
        const e = back.entryFor(id);
        return e !== null && plainEquals(todoItemMap(e.raw), todoItemMap(edited));
    }, options);
    return finish(done, before, todoItemMap(edited), options);
}

/**
 * The result of [done]: refused (`check` before anything was written, else `blocking` when the write stands and the
 * sync failed) or done; a write that changed files is reported to the listener.
 */
export function finish(
    done: CommittedWrite,
    before: Readonly<Record<string, unknown>> | null,
    after: Readonly<Record<string, unknown>> | null,
    options: TodoWriteOptions,
    retired?: readonly RetiredTodo[],
): TodoWriteResult {
    if (done.files.length === 0) return refused('check', done.error ?? 'nothing written', before);
    const extra = retired === undefined ? {} : { retired };
    const result: TodoWriteResult = done.error === null
        ? { ok: true, before, after, files: done.files, blocking: done.blocking, ...extra }
        : { ok: false, code: 'blocking', error: done.error, before, after, files: done.files, blocking: done.blocking, ...extra };
    options.listener?.(result);
    return result;
}

/** A problem of the todo [map] the generated record refuses (a wrong type, an unknown status), or null. */
export function recordProblem(map: Readonly<Record<string, unknown>>, keys: readonly string[]): string | null {
    const known: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(map)) if (TodoRecord.jsonKeys.includes(k) && v !== null) known[k] = v;
    try {
        const issues = TodoRecord.fromJson(known).validate().filter((i) => i.code === 'enumValue');
        return issues.length === 0 ? null : `${issues[0].path}: ${issues[0].message}`;
    } catch (e) {
        if (e instanceof AiomFormatError) return `${e.path}: ${e.code} ${e.detail}`.trim();
        return `${keys.join(', ')}: ${(e as Error).message}`;
    }
}

/**
 * Creates the todo [item] (its item map, `id` included) in the file [filePath] (created when missing, with [quest]),
 * at [at] (the end by default). The id must match the schema's pattern (an issue id for an issue item) and be used by
 * no todo of the quest — live, archived or deleted — nor be among [committedIds] (the ids the host found committed).
 * [filedBy] is written as the todo's `filed_by`, as the host passes it.
 */
export function createTodo(
    context: PomContext,
    filePath: string,
    item: Readonly<Record<string, unknown>>,
    options: TodoWriteOptions & {
        readonly at?: number;
        readonly quest?: string;
        readonly committedIds?: Iterable<string>;
        /** Who filed the todo (quest, run, session, todo, item, at): passed in by the host, written as `filed_by`. */
        readonly filedBy?: Readonly<Record<string, unknown>>;
    } = {},
): TodoWriteResult {
    const file = absoluteTodoPath(context, filePath);
    const id = typeof item.id === 'string' ? item.id : '';
    const types = Array.isArray(item.item_types) ? item.item_types : [];
    const pattern = types.includes('issue') ? ISSUE_ID_PATTERN : TODO_ID_PATTERN;
    if (!pattern.test(id)) return refused('idInvalid', `"${id}" is no ${types.includes('issue') ? 'issue' : 'todo'} id`);
    const text = readTextOrNull(file);
    let parsed: TodoText;
    try {
        parsed = TodoText.parse(text ?? `${options.quest ? `quest: ${yamlScalar(options.quest)}\n` : ''}todos:\n`);
    } catch (e) {
        return refused('invalid', `${file}: ${(e as Error).message}`);
    }
    const quest = parsed.quest ?? options.quest ?? questOfPath(context, file);
    const taken = new Set(options.committedIds ?? []);
    if (quest !== null) {
        for (const hit of readQuestTodos(context, quest, { siblings: ['live', 'archived', 'deleted'] }).entries()) {
            taken.add(hit.entry.id);
        }
    }
    for (const e of parsed.entries) taken.add(e.id);
    if (taken.has(id)) return refused('idTaken', `the id ${id} is used already (an id is never reused)`);
    const map = todoItemMap(options.filedBy === undefined ? item : { ...item, filed_by: { ...options.filedBy } });
    const invalid = recordProblem(map, Object.keys(map));
    if (invalid !== null) return refused('invalid', invalid);
    const after = parsed.withInserted(map, options.at);
    const done = commitTodoText(context, file, text, after, (back) => back.entryFor(id) !== null, options);
    return finish(done, null, map, options);
}

function questOfPath(context: PomContext, file: string): string | null {
    const root = path.join(context.aiFolder, 'quests') + path.sep;
    return file.startsWith(root) ? file.slice(root.length).split(path.sep)[0] : null;
}

/** Archives todo [id] of [filePath] (a completed todo): see [relocateTodo]. */
export function archiveTodo(
    context: PomContext,
    filePath: string,
    id: string,
    options: TodoWriteOptions & { readonly now?: Date; readonly date?: string; readonly anyStatus?: boolean } = {},
): TodoWriteResult {
    return relocateTodo(context, filePath, id, 'archive', options);
}

/** Deletes todo [id] of [filePath] (a todo not completed): see [relocateTodo]. */
export function deleteTodo(
    context: PomContext,
    filePath: string,
    id: string,
    options: TodoWriteOptions & { readonly now?: Date; readonly date?: string; readonly anyStatus?: boolean } = {},
): TodoWriteResult {
    return relocateTodo(context, filePath, id, 'delete', options);
}

/**
 * Moves todo [id] of [filePath] to its `-archived` / `-deleted` sibling, stamped with [date] (default: [now]'s UTC
 * date); an archived todo with decisions is recorded in the quest's decisions journal. Written in the tooling's order:
 * the sibling, the journal, then the source.
 */
export function relocateTodo(
    context: PomContext,
    filePath: string,
    id: string,
    kind: TodoRelocationKind,
    options: TodoWriteOptions & { readonly now?: Date; readonly date?: string; readonly anyStatus?: boolean } = {},
): TodoWriteResult {
    const file = absoluteTodoPath(context, filePath);
    const text = readTextOrNull(file);
    if (text === null) return refused('notFound', `${file} cannot be read`);
    let source: TodoText;
    try {
        source = TodoText.parse(text);
    } catch (e) {
        return refused('invalid', `${file}: ${(e as Error).message}`);
    }
    const entry = source.entryFor(id);
    if (entry === null) return refused('notFound', `${file} holds no todo ${id}`);
    const before = todoItemMap(entry.raw);
    const reason = todoRelocationRefusal(source, file, entry.index, kind, options.anyStatus === true);
    if (reason !== null) return refused('refused', reason, before);
    const now = options.now ?? new Date();
    const date = options.date ?? utcDate(now);
    const targetFile = todoSiblingName(file, kind);
    const targetBefore = readTextOrNull(targetFile);
    const quest = source.quest ?? todoFileNameOf(file).quest;
    const journalFile = quest === null ? null : path.join(path.dirname(file), decisionsJournalName(quest));
    const journalBefore = journalFile === null ? null : readTextOrNull(journalFile);
    let plan: TodoRelocationPlan;
    try {
        plan = planTodoRelocation({
            source,
            fileName: file,
            index: entry.index,
            kind,
            date,
            now,
            target: targetBefore,
            journal: journalBefore,
            anyStatus: options.anyStatus,
        });
    } catch (e) {
        return refused(e instanceof TodoTextFormatError ? 'invalid' : 'refused', (e as Error).message, before);
    }
    const moved = TodoText.parse(plan.targetText).entryFor(id);
    const after = moved === null ? null : todoItemMap(moved.raw);
    const target = commitTodoText(context, targetFile, targetBefore, plan.targetText, (back) => back.entryFor(id) !== null, options);
    if (target.files.length === 0) return refused('check', target.error ?? 'not written', before);
    const files = [...target.files];
    const blocking = [...target.blocking];
    if (plan.journalText !== null && journalFile !== null) {
        try {
            writeFileAtomic(journalFile, plan.journalText);
        } catch (e) {
            return { ...refused('io', `${journalFile}: ${(e as Error).message}`, before), files };
        }
        files.push({ path: journalFile, before: journalBefore, after: plan.journalText });
    }
    const source2 = commitTodoText(context, file, text, plan.sourceText, (back) => back.entryFor(id) === null, options);
    return finish(
        { error: target.error ?? source2.error, files: [...files, ...source2.files], blocking: [...blocking, ...source2.blocking] },
        before,
        after,
        options,
        [retiredTodoOf(file, entry.raw, kind)].filter((t): t is RetiredTodo => t !== null),
    );
}
