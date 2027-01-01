/**
 * The `processes` module: the process definitions (`processes/<id>/<id>.process.yaml`), their flow facets
 * (`processes/<id>/<id>.flow.yaml`), and the position entries inside todos (a todo's `processes` list: one entry per
 * process and owner, with its position, lane, variables and history).
 *
 * A definition is written keeping the old text where unchanged: a whole definition is merged into the file's text
 * (`mergeYamlText`), so only the lines of what changed differ — comments, key order, quoting and block scalars stay.
 * A position entry is written through the todo writer (`updateTodo`): the todo's other fields keep their lines, a
 * reference entry's record is written, and `blocking` stays in step.
 */

import * as fs from 'fs';
import * as path from 'path';

import { AiomFormatError, AiomIssue, FlowFacet, ProcessDefinition, TodoProcessEntry } from 'tom_aiom_ts';

import { PomContext } from './context';
import { editRecordFile, readRecordFile, RecordRead, RecordWriteOptions, RecordWriteResult } from './documentEdit';
import { readQuestTodos, TodoHit } from './todoRead';
import { refused, TodoWriteOptions, TodoWriteResult, updateTodo } from './todoWrite';
import { YamlEdit } from './yamlEdit';

/** The folder of the process definitions, `_ai/processes`. */
export const processesFolder = (context: PomContext): string => path.join(context.aiFolder, 'processes');

/** Process [id]'s definition file. */
export const processDefinitionFile = (context: PomContext, id: string): string => path.join(processesFolder(context), id, `${id}.process.yaml`);

/** Process [id]'s flow facet file. */
export const flowFacetFile = (context: PomContext, id: string): string => path.join(processesFolder(context), id, `${id}.flow.yaml`);

/** The ids of the processes: the folders under `_ai/processes` holding a definition or a flow facet, sorted. */
export function listProcessIds(context: PomContext): string[] {
    let names: string[];
    try {
        names = fs.readdirSync(processesFolder(context));
    } catch {
        return [];
    }
    return names
        .filter((id) => !id.startsWith('.') && (fs.existsSync(processDefinitionFile(context, id)) || fs.existsSync(flowFacetFile(context, id))))
        .sort();
}

// ── Definitions and flow facets ─────────────────────────────────────────────────────────────────────────────────

/** Process [id]'s definition; a missing or malformed file is a problem, never a throw. */
export const readProcessDefinition = (context: PomContext, id: string): RecordRead<ProcessDefinition> =>
    readRecordFile(processDefinitionFile(context, id), ProcessDefinition);

/** Process [id]'s flow facet. */
export const readFlowFacet = (context: PomContext, id: string): RecordRead<FlowFacet> => readRecordFile(flowFacetFile(context, id), FlowFacet);

/** The JSON form of a definition or facet given as its class or as JSON. */
function jsonOf(value: { toJson(): unknown } | Record<string, unknown>): Record<string, unknown> {
    return typeof (value as { toJson?: unknown }).toJson === 'function'
        ? ((value as { toJson(): unknown }).toJson() as Record<string, unknown>)
        : { ...(value as Record<string, unknown>) };
}

/** A write whose record names another id than its file. */
function idMismatch(file: string, id: string, named: unknown): RecordWriteResult {
    return { ok: false, code: 'invalid', pointer: '/id', error: `${file}: id "${String(named)}" differs from the process "${id}"`, path: file, before: null, after: null, revision: null };
}

/**
 * Writes process [id]'s definition as [definition], keeping the old text where unchanged: only what differs from the
 * file is rewritten (a new file is written whole). Refused when the definition names another id or is not valid.
 */
export function writeProcessDefinition(
    context: PomContext,
    id: string,
    definition: ProcessDefinition | Record<string, unknown>,
    options: RecordWriteOptions = {},
): RecordWriteResult {
    const file = processDefinitionFile(context, id);
    const json = jsonOf(definition);
    if (json.id !== id) return idMismatch(file, id, json.id);
    return editRecordFile(file, ProcessDefinition, [{ op: 'set', path: [], value: json }], { create: true, ...options });
}

/** Process [id]'s definition changed by [edits] (JSON Pointer paths into its JSON form). */
export const editProcessDefinition = (context: PomContext, id: string, edits: readonly YamlEdit[], options: RecordWriteOptions = {}): RecordWriteResult =>
    editRecordFile(processDefinitionFile(context, id), ProcessDefinition, edits, options);

/** Writes process [id]'s flow facet as [facet], keeping the old text where unchanged. */
export function writeFlowFacet(context: PomContext, id: string, facet: FlowFacet | Record<string, unknown>, options: RecordWriteOptions = {}): RecordWriteResult {
    const file = flowFacetFile(context, id);
    const json = jsonOf(facet);
    if (json.id !== id) return idMismatch(file, id, json.id);
    return editRecordFile(file, FlowFacet, [{ op: 'set', path: [], value: json }], { create: true, ...options });
}

/** Process [id]'s flow facet changed by [edits]. */
export const editFlowFacet = (context: PomContext, id: string, edits: readonly YamlEdit[], options: RecordWriteOptions = {}): RecordWriteResult =>
    editRecordFile(flowFacetFile(context, id), FlowFacet, edits, options);

// ── Position entries inside todos ───────────────────────────────────────────────────────────────────────────────

/** A todo's process: the entry of [process] (and [owner]) on todo [todoId] of [quest]. */
export interface TodoProcessKey {
    readonly quest: string;
    /** The todo's id in [quest]; a reference entry's record is read and written. */
    readonly todoId: string;
    readonly process: string;
    readonly owner?: string;
}

/** Where a todo is held: the hit of its record (a reference entry followed), or why it cannot be found. */
function todoRecordHit(context: PomContext, quest: string, todoId: string): { hit: TodoHit } | { error: TodoWriteResult } {
    const hit = readQuestTodos(context, quest).find(quest, todoId);
    if (hit === null) return { error: refused('notFound', `quest ${quest} has no todo ${todoId}`) };
    const ref = hit.entry.ref;
    if (ref === null) return { hit };
    const slash = ref.indexOf('/');
    const recordQuest = slash < 0 ? quest : ref.slice(0, slash);
    const recordId = slash < 0 ? ref : ref.slice(slash + 1);
    const record = readQuestTodos(context, recordQuest).find(recordQuest, recordId);
    if (record === null || record.entry.ref !== null) return { error: refused('notFound', `the reference ${quest}/${todoId} names ${ref}, which holds no todo`) };
    return { hit: record };
}

const sameKey = (entry: Record<string, unknown>, process: string, owner: string | undefined): boolean =>
    entry.process === process && (typeof entry.owner === 'string' && entry.owner !== '' ? entry.owner : undefined) === (owner || undefined);

/** The `processes` entries of todo [todoId] of [quest] (a reference entry's record), read with the generated class. */
export function readTodoProcessEntries(context: PomContext, quest: string, todoId: string): { entries: TodoProcessEntry[]; error?: string } {
    const found = todoRecordHit(context, quest, todoId);
    if ('error' in found) return { entries: [], error: found.error.error };
    const raw = found.hit.entry.json?.processes;
    if (!Array.isArray(raw)) return { entries: [] };
    return { entries: raw.map((e) => TodoProcessEntry.fromJson(e)) };
}

/** The entry of [key], or null when the todo carries none. */
export function readTodoProcessEntry(context: PomContext, key: TodoProcessKey): TodoProcessEntry | null {
    return readTodoProcessEntries(context, key.quest, key.todoId).entries.find((e) => sameKey(e.toJson() as Record<string, unknown>, key.process, key.owner)) ?? null;
}

/** The todo's `processes` list changed by [change] and written through the todo writer. */
function writeEntries(
    context: PomContext,
    quest: string,
    todoId: string,
    change: (entries: Record<string, unknown>[]) => Record<string, unknown>[] | TodoWriteResult,
    options: TodoWriteOptions,
): TodoWriteResult {
    const found = todoRecordHit(context, quest, todoId);
    if ('error' in found) return found.error;
    const { file, entry } = found.hit;
    const current = Array.isArray(entry.json?.processes) ? (entry.json?.processes as Record<string, unknown>[]) : [];
    const next = change(JSON.parse(JSON.stringify(current)) as Record<string, unknown>[]);
    if (!Array.isArray(next)) return next;
    return updateTodo(context, file.path, entry.id, { processes: next.length === 0 ? null : next }, options);
}

/** Sets the entry of [entry]'s process and owner on todo [todoId] of [quest]: replaced when it is there, else added. */
export function setTodoProcessEntry(
    context: PomContext,
    quest: string,
    todoId: string,
    entry: TodoProcessEntry | Record<string, unknown>,
    options: TodoWriteOptions = {},
): TodoWriteResult {
    const json = jsonOf(entry);
    let problems: readonly AiomIssue[];
    try {
        problems = TodoProcessEntry.fromJson(json).validate();
    } catch (e) {
        if (!(e instanceof AiomFormatError)) throw e;
        problems = [{ code: e.code, path: e.path, message: e.detail || e.message }];
    }
    if (problems.length > 0) return refused('invalid', `processes entry ${problems[0].path || '/'}: ${problems[0].message}`);
    return writeEntries(context, quest, todoId, (entries) => {
        const at = entries.findIndex((e) => sameKey(e, String(json.process), typeof json.owner === 'string' ? json.owner : undefined));
        if (at >= 0) entries[at] = json;
        else entries.push(json);
        return entries;
    }, options);
}

/** Moves the process of [key] to [position] (its whole stack, as the entry holds it). */
export function moveTodoProcess(context: PomContext, key: TodoProcessKey, position: unknown, options: TodoWriteOptions = {}): TodoWriteResult {
    return writeEntries(context, key.quest, key.todoId, (entries) => {
        const at = entries.findIndex((e) => sameKey(e, key.process, key.owner));
        if (at < 0) return refused('notFound', `todo ${key.quest}/${key.todoId} carries no process ${key.process}${key.owner ? `@${key.owner}` : ''}`);
        entries[at] = { ...entries[at], position };
        return entries;
    }, options);
}

/** Removes the entry of [key] from its todo; the last one removes `processes`. */
export function removeTodoProcessEntry(context: PomContext, key: TodoProcessKey, options: TodoWriteOptions = {}): TodoWriteResult {
    return writeEntries(context, key.quest, key.todoId, (entries) => {
        const kept = entries.filter((e) => !sameKey(e, key.process, key.owner));
        if (kept.length === entries.length) {
            return refused('notFound', `todo ${key.quest}/${key.todoId} carries no process ${key.process}${key.owner ? `@${key.owner}` : ''}`);
        }
        return kept;
    }, options);
}
