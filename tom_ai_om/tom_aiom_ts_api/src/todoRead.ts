/**
 * The `todos` module, its reading half: a todo file, one quest's files, every quest's, `workspace.todo.yaml`, the
 * archived and deleted siblings, the suggested todos, session todos, candidates and issue items; reference entries
 * resolved to their record; lookups by id in a quest and by `<quest>/<id>`.
 *
 * Synchronous (decision DP-part-ts-api-1). A reader never throws on a malformed file: the file comes back with its
 * problems (path, line, message). The behaviour follows the reference, `tom_todo_model`: a todo the model cannot read
 * (a missing id, a value of the wrong type, a status or priority it does not know) is an error and is not given as a
 * record; a value that breaks only a rule of the definition (an id pattern, a bound) is a warning and the record is
 * read; keys the definition does not know are kept as written (`extra`); a key written as `null` is no value.
 */

import * as fs from 'fs';
import * as path from 'path';

import { AiomFormatError, TodoPointer, TodoRecord } from 'tom_aiom_ts';
import { isMap, isSeq, LineCounter, parseDocument, YAMLMap, YAMLSeq } from 'yaml';

import { PomContext, resolvePomPath } from './context';

/** The suffix of every todo file. */
export const TODO_FILE_SUFFIX = '.todo.yaml';

/** The kinds of todo file, by the location names of the definition's `TodoFile`. */
export type TodoFileKind =
    | 'own'
    | 'topic'
    | 'archived'
    | 'deleted'
    | 'suggested'
    | 'session'
    | 'candidates'
    | 'issueItems'
    | 'workspace';

/** Whether a file holds live todos or is an `-archived` / `-deleted` sibling. */
export type TodoSibling = 'live' | 'archived' | 'deleted';

/** What a todo file's name says: its kind, whether it is a sibling, and the quest (and product) it names. */
export interface TodoFileName {
    readonly kind: TodoFileKind;
    readonly sibling: TodoSibling;
    /** The quest the name carries (`todos.<quest>.todo.yaml`), or null (a topic, session or workspace file). */
    readonly quest: string | null;
    /** The product of a product's issue file (`issues.<product>.<quest>.todo.yaml`), or null. */
    readonly product: string | null;
}

/**
 * What the name [fileName] (the base name) says. The sibling suffix is on the first dot-segment
 * (`todos-archived.<quest>.todo.yaml`, `candidates-deleted.<quest>.todo.yaml`); the own file's siblings are the
 * kinds `archived` and `deleted`; every other kind keeps its kind and says its sibling.
 */
export function todoFileNameOf(fileName: string): TodoFileName {
    const base = path.basename(fileName);
    const stem = base.endsWith(TODO_FILE_SUFFIX) ? base.slice(0, -TODO_FILE_SUFFIX.length) : base;
    const segments = stem.split('.');
    let first = segments[0];
    let sibling: TodoSibling = 'live';
    for (const s of ['archived', 'deleted'] as const) {
        if (first.endsWith(`-${s}`)) {
            sibling = s;
            first = first.slice(0, -s.length - 1);
        }
    }
    const rest = segments.slice(1);
    const quest = rest.length > 0 ? rest[rest.length - 1] : null;
    const named = (kind: TodoFileKind, product: string | null = null): TodoFileName => ({ kind, sibling, quest, product });
    if (rest.length === 0 && first === 'workspace') return { kind: 'workspace', sibling, quest: null, product: null };
    if (rest.length === 0 && first === 'session-todos') return { kind: 'session', sibling, quest: null, product: null };
    if (first === 'todos' && rest.length === 1) {
        return named(sibling === 'live' ? 'own' : sibling);
    }
    if (first === 'todos-suggested' && rest.length === 1) return named('suggested');
    if (first === 'candidates' && rest.length === 1) return named('candidates');
    if (first === 'issues' && (rest.length === 1 || rest.length === 2)) {
        return named('issueItems', rest.length === 2 ? rest[0] : null);
    }
    return { kind: 'topic', sibling, quest: null, product: null };
}

/** A problem of a read file: where (the file, its 1-based line, the JSON Pointer of the field) and what. */
export interface TodoProblem {
    /** The file. */
    readonly path: string;
    /** The 1-based line, or null when it cannot be placed. */
    readonly line: number | null;
    /** What is wrong, for a person. */
    readonly message: string;
    /** The shared code: `parse`, `typeMismatch`, `required`, `enumValue`, `unknownField`, `pattern`, ... */
    readonly code: string;
    /** The JSON Pointer of the field in the file's JSON form (`""` the whole file). */
    readonly pointer: string;
    /** An error leaves the todo (or the file) unread; a warning is reported beside the record. */
    readonly severity: 'error' | 'warning';
}

/** One entry of a file's `todos:` list. */
export interface TodoEntry {
    /** Its position in `todos:`. */
    readonly index: number;
    /** The 1-based line of its dash, or null. */
    readonly line: number | null;
    /** Its id as written, or `''`. */
    readonly id: string;
    /** A reference entry (`{id, ref}`): the todo it points to, `<quest>/<id>`. */
    readonly ref: string | null;
    /** The reference entry, read (null for a full todo or when it cannot be read). */
    readonly pointer: TodoPointer | null;
    /** The todo, read (null for a reference entry or a todo with an error). */
    readonly record: TodoRecord | null;
    /** The keys the definition does not know, as written. */
    readonly extra: Readonly<Record<string, unknown>>;
    /** The entry's JSON form (the read record's, with `extra`), or null when it could not be read. */
    readonly json: Readonly<Record<string, unknown>> | null;
    /** Its problems (also in the file's). */
    readonly problems: readonly TodoProblem[];
}

/** A todo file as read. */
export interface TodoFileRead {
    /** The path it was read from (as given). */
    readonly path: string;
    /** What its name says. */
    readonly name: TodoFileName;
    /** The quest it belongs to: its `quest:` key, else the name's, else the quest folder it is in; or null. */
    readonly quest: string | null;
    /** Its text (line endings kept); `''` when it cannot be read. */
    readonly text: string;
    /** The file-level keys other than `todos`, as written. */
    readonly header: Readonly<Record<string, unknown>>;
    readonly entries: readonly TodoEntry[];
    /** Every problem: the file's and its entries'. */
    readonly problems: readonly TodoProblem[];
    /** Whether it holds no error. */
    readonly ok: boolean;
}

/** The file's JSON form: its header and each entry's JSON form (null for an entry that could not be read). */
export function todoFileJson(file: TodoFileRead): Record<string, unknown> {
    return { ...file.header, todos: file.entries.map((e) => e.json) };
}

/** Parses a todo file's [text]; [filePath] names it in the problems and gives its name and quest. Never throws. */
export function parseTodoFile(text: string, filePath = '', questFolder: string | null = null): TodoFileRead {
    const name = todoFileNameOf(filePath || 'unnamed.todo.yaml');
    const lineCounter = new LineCounter();
    const problems: TodoProblem[] = [];
    const lineAt = (offset: number | undefined): number | null =>
        offset === undefined ? null : lineCounter.linePos(offset).line;
    const problem = (
        code: string,
        pointer: string,
        message: string,
        offset?: number,
        severity: 'error' | 'warning' = 'error',
    ): TodoProblem => ({ path: filePath, line: lineAt(offset), message, code, pointer, severity });
    const fail = (p: TodoProblem): TodoFileRead => ({
        path: filePath,
        name,
        quest: name.quest ?? questFolder,
        text,
        header: {},
        entries: [],
        problems: [p],
        ok: false,
    });

    const doc = parseDocument(text, { lineCounter, prettyErrors: false, uniqueKeys: true });
    if (doc.errors.length > 0) {
        const e = doc.errors[0];
        return fail(problem('parse', '', e.message, e.pos[0]));
    }
    const root = doc.contents;
    if (!isMap(root)) {
        return fail(problem('typeMismatch', '', 'A todo file is a mapping with a "todos" list.', root?.range?.[0]));
    }
    // The whole document as plain values, aliases resolved against their anchors.
    const plain = (doc.toJS({ maxAliasCount: -1 }) ?? {}) as Record<string, unknown>;
    const header: Record<string, unknown> = {};
    let todosNode: unknown = undefined;
    for (const pair of (root as YAMLMap).items) {
        const key = String((pair.key as { value?: unknown } | null)?.value ?? pair.key);
        if (key === 'todos') {
            todosNode = pair.value;
        } else {
            header[key] = plain[key] ?? null;
        }
    }
    const todosValue = plain.todos ?? null;
    if (todosNode !== undefined && todosValue !== null && !Array.isArray(todosValue)) {
        return fail(
            problem('typeMismatch', '/todos', '"todos" is not a list.', (todosNode as { range?: number[] }).range?.[0]),
        );
    }
    const entries: TodoEntry[] = [];
    const items = isSeq(todosNode) ? (todosNode as YAMLSeq).items : [];
    items.forEach((node, index) => {
        entries.push(readEntry(node, (todosValue as unknown[])[index] ?? null, index, filePath, lineAt));
    });
    for (const e of entries) problems.push(...e.problems);
    const quest = typeof header.quest === 'string' && header.quest !== '' ? header.quest : (name.quest ?? questFolder);
    return {
        path: filePath,
        name,
        quest,
        text,
        header,
        entries,
        problems,
        ok: problems.every((p) => p.severity !== 'error'),
    };
}

/** The validation issues that refuse a todo, as tom_todo_model refuses it. */
const REFUSING_ISSUES: ReadonlySet<string> = new Set(['enumValue', 'anyPresent']);

function readEntry(
    node: unknown,
    raw: unknown,
    index: number,
    filePath: string,
    lineAt: (offset: number | undefined) => number | null,
): TodoEntry {
    const at = `/todos/${index}`;
    const offset = (node as { range?: number[] } | null)?.range?.[0];
    const line = lineAt(offset);
    const problemsOf: TodoProblem[] = [];
    const entryProblem = (code: string, pointer: string, message: string, severity: 'error' | 'warning' = 'error') => {
        problemsOf.push({ path: filePath, line: lineOfPointer(node, at, pointer, lineAt) ?? line, message, code, pointer, severity });
    };
    if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
        entryProblem('typeMismatch', at, 'This item is not a mapping.');
        return { index, line, id: '', ref: null, pointer: null, record: null, extra: {}, json: null, problems: problemsOf };
    }
    const map = raw as Record<string, unknown>;
    const id = map.id === undefined || map.id === null ? '' : String(map.id);
    const isRef = map.ref !== undefined && map.ref !== null;
    const known = isRef ? TodoPointer.jsonKeys : TodoRecord.jsonKeys;
    const own: Record<string, unknown> = {};
    const extra: Record<string, unknown> = {};
    for (const [key, value] of Object.entries(map)) {
        if (!known.includes(key)) {
            extra[key] = value;
        } else if (value !== null) {
            own[key] = value;
        }
    }
    let record: TodoRecord | null = null;
    let pointer: TodoPointer | null = null;
    try {
        if (isRef) {
            pointer = TodoPointer.fromJson(own, at);
        } else {
            record = TodoRecord.fromJson(own, at);
        }
    } catch (e) {
        if (!(e instanceof AiomFormatError)) throw e;
        entryProblem(e.code, e.path, e.detail || e.message);
        return { index, line, id, ref: isRef ? String(map.ref) : null, pointer: null, record: null, extra, json: null, problems: problemsOf };
    }
    const issues = (record ?? pointer)!.validate(at);
    for (const issue of issues) {
        // What tom_todo_model refuses refuses the todo — a value the model cannot interpret, a record holding none of
        // the keys it needs one of (a reference's path, url or description; a reporter's login or name); a broken
        // rule is reported.
        entryProblem(issue.code, issue.path, issue.message, REFUSING_ISSUES.has(issue.code) ? 'error' : 'warning');
    }
    if (problemsOf.some((p) => p.severity === 'error')) {
        return { index, line, id, ref: isRef ? String(map.ref) : null, pointer: null, record: null, extra, json: null, problems: problemsOf };
    }
    const json = { ...(record ?? pointer)!.toJson(), ...extra };
    return { index, line, id, ref: isRef ? String(map.ref) : null, pointer, record, extra, json, problems: problemsOf };
}

/** The line of the node at [pointer] under the entry [node] (at [at]), or null. */
function lineOfPointer(
    node: unknown,
    at: string,
    pointer: string,
    lineAt: (offset: number | undefined) => number | null,
): number | null {
    if (!pointer.startsWith(at)) return null;
    const segments = pointer
        .slice(at.length)
        .split('/')
        .filter((s) => s !== '')
        .map((s) => s.replace(/~1/g, '/').replace(/~0/g, '~'));
    let current: unknown = node;
    let offset: number | undefined = (node as { range?: number[] } | null)?.range?.[0];
    for (const s of segments) {
        if (isMap(current)) {
            const pair = (current as YAMLMap).items.find(
                (p) => String((p.key as { value?: unknown } | null)?.value ?? p.key) === s,
            );
            if (!pair) break;
            offset = (pair.key as { range?: number[] } | null)?.range?.[0] ?? offset;
            current = pair.value;
        } else if (isSeq(current)) {
            const item = (current as YAMLSeq).items[Number(s)];
            if (item === undefined) break;
            offset = (item as { range?: number[] } | null)?.range?.[0] ?? offset;
            current = item;
        } else {
            break;
        }
    }
    return lineAt(offset);
}

// ── Reading files and folders ────────────────────────────────────────────────────────────────────────────────────

/** The folder of [quest] under the context's `_ai`. */
export function questFolder(context: PomContext, quest: string): string {
    return path.join(context.aiFolder, 'quests', quest);
}

/**
 * Reads the todo file at [filePath] (absolute, or relative to the `_ai` folder). A file that cannot be read is a
 * problem (`read`), never a throw.
 */
export function readTodoFile(context: PomContext, filePath: string): TodoFileRead {
    const abs = resolvePomPath(context, filePath);
    const questsRoot = path.join(context.aiFolder, 'quests') + path.sep;
    const folderQuest = abs.startsWith(questsRoot) ? abs.slice(questsRoot.length).split(path.sep)[0] : null;
    let text: string;
    try {
        text = fs.readFileSync(abs, 'utf8');
    } catch (e) {
        return {
            path: abs,
            name: todoFileNameOf(abs),
            quest: folderQuest,
            text: '',
            header: {},
            entries: [],
            problems: [
                { path: abs, line: null, message: (e as Error).message, code: 'read', pointer: '', severity: 'error' },
            ],
            ok: false,
        };
    }
    return parseTodoFile(text, abs, folderQuest);
}

/** Which files a folder read takes. */
export interface TodoReadOptions {
    /** The siblings taken; default only the live files. */
    readonly siblings?: readonly TodoSibling[];
    /** The kinds taken; default every kind. */
    readonly kinds?: readonly TodoFileKind[];
}

function wanted(name: TodoFileName, options: TodoReadOptions): boolean {
    const siblings = options.siblings ?? ['live'];
    return siblings.includes(name.sibling) && (options.kinds === undefined || options.kinds.includes(name.kind));
}

function todoFilesIn(folder: string): string[] {
    try {
        return fs
            .readdirSync(folder, { withFileTypes: true })
            .filter((d) => (d.isFile() || d.isSymbolicLink()) && d.name.endsWith(TODO_FILE_SUFFIX))
            .map((d) => path.join(folder, d.name))
            .sort();
    } catch {
        return [];
    }
}

/** A set of read files, in the order read, with lookups. */
export class TodoCorpus {
    constructor(readonly files: readonly TodoFileRead[]) {}

    /** Every problem of every file. */
    get problems(): TodoProblem[] {
        return this.files.flatMap((f) => [...f.problems]);
    }

    /** The quests the corpus holds, sorted. */
    get quests(): string[] {
        return [...new Set(this.files.map((f) => f.quest).filter((q): q is string => q !== null))].sort();
    }

    /** Every entry, with its file. */
    *entries(): Iterable<TodoHit> {
        for (const file of this.files) {
            for (const entry of file.entries) yield { file, entry };
        }
    }

    /**
     * The entry with [id] in [quest]: a live file first (own, topic, suggested, candidates, issue items, session), then
     * an archived, then a deleted sibling; null when the quest holds none.
     */
    find(quest: string, id: string): TodoHit | null {
        const order: TodoSibling[] = ['live', 'archived', 'deleted'];
        for (const sibling of order) {
            for (const file of this.files) {
                if (file.quest !== quest || file.name.sibling !== sibling) continue;
                const entry = file.entries.find((e) => e.id === id);
                if (entry) return { file, entry };
            }
        }
        return null;
    }

    /**
     * The entry [ref] names: `<quest>/<id>`, or a bare id in [fromQuest] (a bare id without a quest finds nothing).
     */
    lookup(ref: string, fromQuest: string | null = null): TodoHit | null {
        const slash = ref.indexOf('/');
        if (slash < 0) return fromQuest === null ? null : this.find(fromQuest, ref);
        return this.find(ref.slice(0, slash), ref.slice(slash + 1));
    }

    /**
     * The record behind [hit]: the hit itself for a full todo; for a reference entry the todo its `ref` names, followed
     * through further reference entries. A reference that names nothing, or a loop, is a problem.
     */
    resolve(hit: TodoHit): TodoResolution {
        const seen = new Set<string>();
        let current: TodoHit = hit;
        for (;;) {
            if (current.entry.ref === null) return { hit: current, record: current.entry.record, problem: null };
            const ref = current.entry.ref;
            if (seen.has(ref)) {
                return { hit: current, record: null, problem: refProblem(current, `the reference ${ref} loops`) };
            }
            seen.add(ref);
            const next = this.lookup(ref);
            if (next === null) {
                return { hit: current, record: null, problem: refProblem(current, `the reference ${ref} names no todo`) };
            }
            current = next;
        }
    }
}

function refProblem(hit: TodoHit, message: string): TodoProblem {
    return {
        path: hit.file.path,
        line: hit.entry.line,
        message,
        code: 'reference',
        pointer: `/todos/${hit.entry.index}/ref`,
        severity: 'error',
    };
}

/** An entry with the file it is in. */
export interface TodoHit {
    readonly file: TodoFileRead;
    readonly entry: TodoEntry;
}

/** What a reference entry resolves to: the entry holding the record (or the one that failed), and why not. */
export interface TodoResolution {
    readonly hit: TodoHit;
    readonly record: TodoRecord | null;
    readonly problem: TodoProblem | null;
}

// ── Addressing a todo from a quest ──────────────────────────────────────────────────────────────────────────────

/** Every sibling: a todo is found in a live file first, then in an archived, then in a deleted one. */
const EVERY_SIBLING: readonly TodoSibling[] = ['live', 'archived', 'deleted'];

/**
 * The todo [id] names when it is `<quest>/<id>` of another quest than [quest] (a member of another quest's group, as
 * a walk in [quest] runs it): that quest and id; null for an id of [quest] itself.
 */
export function qualifiedTodoAddress(quest: string, id: string): { quest: string; id: string } | null {
    const slash = id.indexOf('/');
    if (slash <= 0) return null;
    const other = id.slice(0, slash);
    const bare = id.slice(slash + 1);
    return other !== quest && bare !== '' && !bare.includes('/') ? { quest: other, id: bare } : null;
}

/** A todo found from a quest: the quest it lies in and its entry. */
export interface QuestTodoHit {
    readonly quest: string;
    readonly hit: TodoHit;
}

/**
 * Todo [id] as [quest] addresses it: its own id in [quest], or `<quest>/<id>` of another quest (read in that quest);
 * a live file first, then an archived, then a deleted one (a retired todo is still found). The entry as its file
 * holds it (a reference entry is not followed: {@link resolveQuestTodo}); null when there is none.
 */
export function findQuestTodo(context: PomContext, quest: string, id: string): QuestTodoHit | null {
    const address = qualifiedTodoAddress(quest, id) ?? { quest, id };
    const hit = readQuestTodos(context, address.quest, { siblings: EVERY_SIBLING }).find(address.quest, address.id);
    return hit === null ? null : { quest: address.quest, hit };
}

/**
 * The record todo [id] of [quest] stands for ({@link findQuestTodo}): the todo itself, or — a reference entry — the
 * record its `ref` names, followed through further reference entries and across quests. Null when there is no such
 * todo, a reference names nothing, or the references loop.
 */
export function resolveQuestTodo(context: PomContext, quest: string, id: string): QuestTodoHit | null {
    let current = findQuestTodo(context, quest, id);
    const seen = new Set<string>();
    while (current !== null && current.hit.entry.ref !== null) {
        const ref = current.hit.entry.ref;
        if (seen.has(ref)) return null;
        seen.add(ref);
        const slash = ref.indexOf('/');
        current = slash < 0 ? findQuestTodo(context, current.quest, ref) : findQuestTodo(context, ref.slice(0, slash), ref.slice(slash + 1));
    }
    return current;
}

/** The todo files of [quest]'s folder (live files by default; `options` takes siblings and kinds). */
export function readQuestTodos(context: PomContext, quest: string, options: TodoReadOptions = {}): TodoCorpus {
    const files = todoFilesIn(questFolder(context, quest))
        .filter((f) => wanted(todoFileNameOf(f), options))
        .map((f) => readTodoFile(context, f));
    return new TodoCorpus(files);
}

/** The quests of the context's `_ai` (the folders under `quests/`), sorted. */
export function listQuests(context: PomContext): string[] {
    try {
        return fs
            .readdirSync(path.join(context.aiFolder, 'quests'), { withFileTypes: true })
            .filter((d) => d.isDirectory() && !d.name.startsWith('.'))
            .map((d) => d.name)
            .sort();
    } catch {
        return [];
    }
}

/** The todo files of every quest (live files by default). */
export function readAllTodos(context: PomContext, options: TodoReadOptions = {}): TodoCorpus {
    return new TodoCorpus(listQuests(context).flatMap((q) => [...readQuestTodos(context, q, options).files]));
}

/** [quest]'s archived siblings. */
export function readArchivedTodos(context: PomContext, quest: string): TodoCorpus {
    return readQuestTodos(context, quest, { siblings: ['archived'] });
}

/** [quest]'s deleted siblings. */
export function readDeletedTodos(context: PomContext, quest: string): TodoCorpus {
    return readQuestTodos(context, quest, { siblings: ['deleted'] });
}

/** [quest]'s suggested todos (`todos-suggested.<quest>.todo.yaml`; with `siblings` its archived and deleted ones). */
export function readSuggestedTodos(
    context: PomContext,
    quest: string,
    siblings: readonly TodoSibling[] = ['live'],
): TodoCorpus {
    return readQuestTodos(context, quest, { siblings, kinds: ['suggested'] });
}

/** [quest]'s candidates (`candidates.<quest>.todo.yaml`). */
export function readCandidates(context: PomContext, quest: string, siblings: readonly TodoSibling[] = ['live']): TodoCorpus {
    return readQuestTodos(context, quest, { siblings, kinds: ['candidates'] });
}

/** [quest]'s issue items (`issues.<quest>.todo.yaml`, `issues.<product>.<quest>.todo.yaml`). */
export function readIssueItems(context: PomContext, quest: string, siblings: readonly TodoSibling[] = ['live']): TodoCorpus {
    return readQuestTodos(context, quest, { siblings, kinds: ['issueItems'] });
}

/**
 * The session todos of [quest] on this machine (`history/<host>/sessions/<session>/session-todos.todo.yaml`): of one
 * [session], or of every session of the context's host.
 */
export function readSessionTodos(context: PomContext, quest: string, session?: string): TodoCorpus {
    const sessions = path.join(questFolder(context, quest), 'history', context.host, 'sessions');
    let names: string[];
    if (session !== undefined) {
        names = [session];
    } else {
        try {
            names = fs
                .readdirSync(sessions, { withFileTypes: true })
                .filter((d) => d.isDirectory())
                .map((d) => d.name)
                .sort();
        } catch {
            names = [];
        }
    }
    const files = names
        .map((s) => path.join(sessions, s, 'session-todos.todo.yaml'))
        .filter((f) => session !== undefined || fs.existsSync(f))
        .map((f) => readTodoFile(context, f));
    return new TodoCorpus(files);
}

/** `workspace.todo.yaml` of [workspaceFolder] (relative to the Tom root, or absolute). */
export function readWorkspaceTodos(context: PomContext, workspaceFolder: string): TodoFileRead {
    const folder = path.isAbsolute(workspaceFolder) ? workspaceFolder : path.join(context.tomRoot, workspaceFolder);
    return readTodoFile(context, path.join(folder, 'workspace.todo.yaml'));
}
