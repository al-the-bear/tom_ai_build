/**
 * A todo file over its text, and every change to it as a splice into that text (decision DP-part-ts-api-3): the logic
 * of `tom_todo_model`'s `todo_file.dart`, not its code. Each todo's YAML is located by the parser's spans; an edit
 * rebuilds only the keys that changed and copies every other key's text — comments, quoting, block scalars —
 * verbatim. Every other todo, the header comments and the line endings keep their bytes; a key the edit rewrites keeps
 * its inline comment when its new value is still one line.
 */

import { isMap, isScalar, isSeq, Node, Pair, parseDocument, Scalar, YAMLMap, YAMLSeq } from 'yaml';

import { yamlEntry, yamlListItem, yamlNewlineOf, yamlSchemaRefOf } from './yamlLines';

/**
 * The item model's flat field set in its order (`TomItem.fields` of `tom_todo_model`): a key a todo does not hold yet
 * is written after the nearest key before it in this order that the todo holds.
 */
export const TODO_FIELD_ORDER: readonly string[] = [
    'id', 'ref', 'item_types', 'title', 'summary', 'description', 'work_analysis', 'status', 'priority', 'flag',
    'start', 'due', 'estimate', 'reminders', 'tags', 'categories', 'product', 'release', 'release_phase',
    'change_item', 'scope', 'decisions', 'references', 'related', 'dependencies', 'blocked_by', 'blocking',
    'comprised_of', 'phases', 'generated', 'group_kind', 'work_type', 'blocked_until', 'assignees', 'memberships',
    'user_action', 'repeat', 'next_repeat', 'repeat_count', 'remind', 'next_remind', 'remind_count', 'remind_target',
    'remind_prompt', 'due_reminded', 'notes', 'source', 'spec', 'origin_correlation_id', 'internal_correlation_id',
    'created', 'updated', 'completed_date', 'author', 'edited_by', 'completed_by', 'last_answer', 'archived', 'deleted',
    'execution_role', 'qa_role', 'orchestration_role', 'bundle_id', 'role', 'guidelines', 'guidelines_text', 'profile',
    'chat_variables', 'revisioning_mode', 'review', 'review_round', 'rework_round', 'derived_from', 'feedback_source',
    'on_done', 'on_event', 'migrated_from', 'processes', 'filed_by', 'resources', 'claim_hold', 'claim_free',
    'leases', 'ordered', 'body_type', 'body', 'presentation', 'template', 'children', 'people', 'mail', 'issue',
];

/** The file-level keys of the workspace schema, in the order a new one is placed among them. */
export const TODO_FILE_KEYS: readonly string[] = ['quest', 'scope', 'references', 'created', 'updated', 'author'];

/** A todo file the splice cannot work on: no YAML, or YAML without a `todos` list. */
export class TodoTextFormatError extends Error {}

interface KeySpan {
    readonly key: string;
    /** The entry's first offset: the key itself for the first key (it shares the dash line), else its line start. */
    readonly start: number;
    /** Just past the line the value ends on. */
    readonly valueEnd: number;
    /** Where the next entry starts; between `valueEnd` and here are only comment and blank lines. */
    segmentEnd: number;
    /** The comment after a one-line scalar value, with the blanks before it, or null. */
    readonly inlineComment: string | null;
}

/** One item of the file's `todos:` list, located in the text. */
export interface TodoTextEntry {
    readonly index: number;
    /** The item as YAML gave it (unknown keys and nulls included). */
    readonly raw: Readonly<Record<string, unknown>>;
    /** Offset of the line holding the dash. */
    readonly lineStart: number;
    /** Offset of the first key. */
    readonly itemStart: number;
    /** Just past the item's last line. */
    readonly end: number;
    readonly keyColumn: number;
    readonly dashColumn: number;
    /** Whether it is a block mapping, the only shape edited key by key. */
    readonly block: boolean;
    readonly keys: readonly KeySpan[];
    /** Its id as written, or `''`. */
    readonly id: string;
}

const keyName = (pair: Pair): string => String(isScalar(pair.key) ? (pair.key as Scalar).value : pair.key);
const startOf = (node: unknown): number => (node as Node).range![0];
const endOf = (node: unknown): number => (node as Node).range![1];

function lineStart(text: string, offset: number): number {
    return offset <= 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
}

/** Just past the end of the line holding `offset - 1`. */
function lineEndAfter(text: string, offset: number): number {
    if (offset > 0 && text[offset - 1] === '\n') return offset;
    const nl = text.indexOf('\n', offset);
    return nl === -1 ? text.length : nl + 1;
}

/** A block scalar header with keep chomping (`|+`, `>+`, `|2+`, `|+2`): its trailing blank lines are its content. */
const keepHeader = /^[|>](?:[1-9]?\+|\+[1-9])/;

/**
 * The last offset a value occupies: a block scalar runs on over the blank lines after it; they are not its — unless
 * it keeps them (keep chomping), when they are its last lines.
 */
function contentEnd(text: string, key: unknown, value: unknown): number {
    let end = value === null || value === undefined ? endOf(key) : endOf(value);
    if (end <= endOf(key)) return endOf(key);
    if (isScalar(value) && keepHeader.test(text.slice(startOf(value), startOf(value) + 3))) return end;
    while (end > 0 && ' \t\r\n'.includes(text[end - 1])) end--;
    return end;
}

function inlineComment(text: string, key: unknown, value: unknown): string | null {
    if (!isScalar(value)) return null;
    const type = (value as Scalar).type;
    if (type === Scalar.BLOCK_LITERAL || type === Scalar.BLOCK_FOLDED) return null;
    const end = endOf(value);
    if (end < endOf(key)) return null;
    const nl = text.indexOf('\n', end);
    const tail = text.slice(end, nl === -1 ? text.length : nl);
    if (text.slice(startOf(key), end).includes('\n')) return null;
    return /^[ \t]+#[^\r]*/.exec(tail)?.[0] ?? null;
}

/**
 * The keys whose empty list is a value, not the absence of one (tom_todo_model's flat form): `resources: []` claims
 * nothing (a todo that runs without any lease), `item_types: []` is an item with no stored type.
 */
export const TODO_KEPT_EMPTY_LISTS: readonly string[] = ['resources', 'item_types'];

/** Whether [value] of [key] is no value: null, `''`, `{}`, or `[]` except under a key of TODO_KEPT_EMPTY_LISTS. */
function isEmptyValue(key: string, value: unknown): boolean {
    if (Array.isArray(value) && value.length === 0 && TODO_KEPT_EMPTY_LISTS.includes(key)) return false;
    return (
        value === null ||
        value === undefined ||
        value === '' ||
        (Array.isArray(value) && value.length === 0) ||
        (typeof value === 'object' && !Array.isArray(value) && Object.keys(value as object).length === 0)
    );
}

/** Deep equality of plain JSON values (maps regardless of key order). */
export function plainEquals(a: unknown, b: unknown): boolean {
    if (Array.isArray(a) && Array.isArray(b)) return a.length === b.length && a.every((x, i) => plainEquals(x, b[i]));
    if (a !== null && b !== null && typeof a === 'object' && typeof b === 'object' && !Array.isArray(a) && !Array.isArray(b)) {
        const ka = Object.keys(a as object);
        const kb = Object.keys(b as object);
        return (
            ka.length === kb.length &&
            ka.every(
                (k) => Object.prototype.hasOwnProperty.call(b, k) &&
                    plainEquals((a as Record<string, unknown>)[k], (b as Record<string, unknown>)[k]),
            )
        );
    }
    return a === b;
}

/**
 * A todo's item map as the model holds it: the keys of [TODO_FIELD_ORDER] it has, without the ones that hold no value
 * (null, `''`, `[]`, `{}`) — an empty `resources` or `item_types` list is a value and stays.
 */
export function todoItemMap(raw: Readonly<Record<string, unknown>>): Record<string, unknown> {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(raw)) {
        if (TODO_FIELD_ORDER.includes(k) && !isEmptyValue(k, v)) out[k] = v;
    }
    return out;
}

/** A parsed todo file over its text. Immutable: every edit returns the new text. */
export class TodoText {
    private constructor(
        readonly text: string,
        /** The newline a key added to this file is written with. */
        readonly newline: string,
        readonly entries: readonly TodoTextEntry[],
        /** The file-level keys other than `todos`, as YAML gave them. */
        readonly header: Readonly<Record<string, unknown>>,
        /** The schema the `# yaml-language-server: $schema=` comment names, or null. */
        readonly schemaRef: string | null,
        private readonly root: YAMLMap,
    ) {}

    /** The `quest:` key, or null. */
    get quest(): string | null {
        const q = this.header.quest;
        return q === undefined || q === null ? null : String(q);
    }

    /** The entry with [id], or null. */
    entryFor(id: string): TodoTextEntry | null {
        return this.entries.find((e) => e.id === id) ?? null;
    }

    /** Parses [text]; throws a TodoTextFormatError when it is not a todo file at all. */
    static parse(text: string): TodoText {
        const doc = parseDocument(text, { uniqueKeys: true });
        // The parser's first line names the problem and its line; the code frame under it is left out.
        if (doc.errors.length > 0) throw new TodoTextFormatError(doc.errors[0].message.split('\n')[0].replace(/:$/, ''));
        const root = doc.contents;
        if (!isMap(root)) throw new TodoTextFormatError('A todo file is a mapping with a "todos" list.');
        const plain = (doc.toJS({ maxAliasCount: -1 }) ?? {}) as Record<string, unknown>;
        let todos: unknown = undefined;
        const header: Record<string, unknown> = {};
        for (const pair of (root as YAMLMap).items) {
            const k = keyName(pair);
            if (k === 'todos') todos = pair.value;
            else header[k] = plain[k] ?? null;
        }
        if (todos !== undefined && todos !== null && !isSeq(todos) && !(isScalar(todos) && (todos as Scalar).value === null)) {
            throw new TodoTextFormatError('"todos" is not a list.');
        }
        const items = isSeq(todos) ? (todos as YAMLSeq).items : [];
        const rawItems = Array.isArray(plain.todos) ? (plain.todos as unknown[]) : [];
        const entries = items.map((node, index) => TodoText.entry(text, index, node, rawItems[index]));
        return new TodoText(text, yamlNewlineOf(text), entries, header, yamlSchemaRefOf(text), root as YAMLMap);
    }

    private static entry(text: string, index: number, node: unknown, rawValue: unknown): TodoTextEntry {
        const raw = rawValue !== null && typeof rawValue === 'object' && !Array.isArray(rawValue)
            ? (rawValue as Record<string, unknown>)
            : {};
        const itemStart = startOf(node);
        const ls = lineStart(text, itemStart);
        const dash = text.lastIndexOf('-', itemStart);
        const dashColumn = dash >= ls ? dash - ls : 0;
        let end = lineEndAfter(text, endOf(node));
        const block = isMap(node) && !(node as YAMLMap).flow;
        const keys: KeySpan[] = [];
        if (isMap(node) && block) {
            const ordered = [...(node as YAMLMap).items].sort((a, b) => startOf(a.key) - startOf(b.key));
            ordered.forEach((pair, k) => {
                const keyOffset = startOf(pair.key);
                const start = k === 0 ? keyOffset : lineStart(text, keyOffset);
                const valueEnd = lineEndAfter(text, contentEnd(text, pair.key, pair.value));
                keys.push({
                    key: keyName(pair),
                    start,
                    valueEnd,
                    segmentEnd: valueEnd,
                    inlineComment: inlineComment(text, pair.key, pair.value),
                });
            });
            for (let k = 0; k + 1 < keys.length; k++) keys[k].segmentEnd = keys[k + 1].start;
            if (keys.length > 0) end = keys[keys.length - 1].valueEnd;
        }
        const id = raw.id === undefined || raw.id === null ? '' : String(raw.id);
        return { index, raw, lineStart: ls, itemStart, end, keyColumn: itemStart - ls, dashColumn, block, keys, id };
    }

    // ── Edits: each returns the new text. ────────────────────────────────────────────────────────────────────────

    /** The `todos` list when it is a flow list holding entries (`todos: [ {...} ]`), else null. */
    private get flowTodos(): YAMLSeq | null {
        const pair = this.root.items.find((p) => keyName(p) === 'todos');
        const value = pair?.value;
        return isSeq(value) && (value as YAMLSeq).flow === true && (value as YAMLSeq).items.length > 0 ? (value as YAMLSeq) : null;
    }

    /**
     * This file with its flow list of todos written as a block list: every entry a block mapping (each key as YAML
     * gave it, in its order), the other keys of the file and a comment after the list kept; comments inside the flow
     * list go. An entry that is no mapping cannot be written so: refused with a TodoTextFormatError.
     */
    private asBlockList(): TodoText {
        const pair = this.root.items.find((p) => keyName(p) === 'todos') as Pair;
        const value = pair.value as YAMLSeq;
        value.items.forEach((item, i) => {
            if (!isMap(item)) throw new TodoTextFormatError(`Entry ${i} of the flow list "todos" is no mapping; edit the file as text.`);
        });
        const keyLine = lineStart(this.text, startOf(pair.key));
        const column = startOf(pair.key) - keyLine;
        const end = lineEndAfter(this.text, contentEnd(this.text, pair.key, value));
        const tail = this.text.slice(endOf(value), end).replace(/\r?\n$/, '');
        const comment = /^\s+#/.test(tail) ? tail.trimEnd() : '';
        const body = this.entries.map((e) => yamlListItem(e.raw, column + 2, this.newline)).join('');
        return TodoText.parse(
            `${this.text.slice(0, keyLine)}${' '.repeat(column)}todos:${comment}${this.newline}${body}${this.text.slice(end)}`,
        );
    }

    /**
     * [edit] applied to this file, a flow list of todos first written as a block list (no splice can keep a flow
     * list's text); an edit that changes nothing leaves the file as it is.
     */
    private onBlockList(edit: (file: TodoText) => string): string {
        const block = this.asBlockList();
        const out = edit(block);
        return out === block.text ? this.text : out;
    }

    /**
     * The text with item [index]'s fields changed to [edited] (its item map, as `todoItemMap` gives it). Only keys
     * whose value differs are rewritten; a key the model does not know keeps its text. When the item changes at all,
     * keys the file holds with no value that [edited] does not hold are dropped with the change.
     */
    withItem(
        index: number,
        edited: Readonly<Record<string, unknown>>,
        /** For a key the todo does not hold yet: the keys it goes after, the first the todo holds; else the last key. */
        anchors: Readonly<Record<string, readonly string[]>> = {},
    ): string {
        if (this.flowTodos !== null) return this.onBlockList((f) => f.withItem(index, edited, anchors));
        const entry = this.entries[index];
        const oldMap = todoItemMap(entry.raw);
        const newMap = todoItemMap(edited);
        const set: Record<string, unknown> = {};
        const remove = new Set<string>();
        for (const key of new Set([...Object.keys(oldMap), ...Object.keys(newMap)])) {
            if (plainEquals(oldMap[key], newMap[key])) continue;
            if (key in newMap) set[key] = newMap[key];
            else if (key in entry.raw) remove.add(key);
        }
        if (Object.keys(set).length === 0 && remove.size === 0) return this.text;
        for (const [k, v] of Object.entries(entry.raw)) {
            if (TODO_FIELD_ORDER.includes(k) && !(k in newMap) && isEmptyValue(k, v)) remove.add(k);
        }
        return this.rewriteItem(entry, set, remove, TODO_FIELD_ORDER, anchors);
    }

    /** The text with file-level [key] set to [value], or removed when [value] is null. */
    withFileKey(key: string, value: unknown): string {
        if (key === 'todos') throw new Error('todos is edited through items');
        const current = this.header[key];
        if ((value === null || value === undefined) && !(key in this.header)) return this.text;
        if (value !== null && value !== undefined && plainEquals(current, value)) return this.text;
        const ordered = [...this.root.items].sort((a, b) => startOf(a.key) - startOf(b.key));
        for (const pair of ordered) {
            if (keyName(pair) !== key) continue;
            const start = lineStart(this.text, startOf(pair.key));
            const end = lineEndAfter(this.text, contentEnd(this.text, pair.key, pair.value));
            const column = startOf(pair.key) - start;
            return this.text.slice(0, start) +
                (value === null || value === undefined ? '' : yamlEntry(key, value, column, this.newline)) +
                this.text.slice(end);
        }
        // Absent: after the last header key before `todos:`, never between `todos:` and the comments above it.
        let at = 0;
        let column = 0;
        for (const pair of ordered) {
            if (keyName(pair) === 'todos') {
                if (at === 0) {
                    at = lineStart(this.text, startOf(pair.key));
                    column = startOf(pair.key) - at;
                }
                break;
            }
            at = lineEndAfter(this.text, contentEnd(this.text, pair.key, pair.value));
            column = startOf(pair.key) - lineStart(this.text, startOf(pair.key));
        }
        const prefix = at > 0 && this.text[at - 1] !== '\n' ? this.newline : '';
        return this.text.slice(0, at) + prefix + yamlEntry(key, value, column, this.newline) + this.text.slice(at);
    }

    /** The text with the todo [item] (an item map) inserted at [at] (the end when absent), every value it holds. */
    withInserted(item: Readonly<Record<string, unknown>>, at?: number): string {
        return this.withInsertedBlock(yamlListItem(item, 0, this.newline), at);
    }

    /** The text with an already-written item [block] (dash included, any indentation) inserted at [at]. */
    withInsertedBlock(block: string, at?: number): string {
        if (this.flowTodos !== null) return this.onBlockList((f) => f.withInsertedBlock(block, at));
        const position = at ?? this.entries.length;
        const todosPair = this.root.items.find((p) => keyName(p) === 'todos');
        if (todosPair === undefined) throw new TodoTextFormatError('This file has no "todos" key.');
        const value = todosPair.value;
        const flowList = isSeq(value) && (value as YAMLSeq).flow === true;
        if (this.entries.length === 0 || (flowList && (value as YAMLSeq).items.length === 0)) {
            const keyLine = lineStart(this.text, startOf(todosPair.key));
            const column = startOf(todosPair.key) - keyLine;
            const end = lineEndAfter(this.text, contentEnd(this.text, todosPair.key, value));
            return this.text.slice(0, keyLine) +
                `${' '.repeat(column)}todos:${this.newline}${reindent(block, column + 2)}` +
                this.text.slice(end);
        }
        const body = reindent(block, this.entries[0].dashColumn);
        if (position >= this.entries.length) {
            const offset = this.entries[this.entries.length - 1].end;
            const prefix = offset > 0 && this.text[offset - 1] !== '\n' ? this.newline : '';
            // A file without a final newline keeps having none.
            const tail = offset === this.text.length && prefix !== '' ? body.replace(/\r?\n$/, '') : body;
            return this.text.slice(0, offset) + prefix + tail + this.text.slice(offset);
        }
        const offset = this.entries[position].lineStart;
        return this.text.slice(0, offset) + body + this.text.slice(offset);
    }

    /**
     * The text with item [index] removed; the comment lines around it stay. The last todo leaves `todos: []`, so the
     * file still holds a list.
     */
    withoutTodo(index: number): string {
        if (this.flowTodos !== null) return this.onBlockList((f) => f.withoutTodo(index));
        const entry = this.entries[index];
        const without = this.text.slice(0, entry.lineStart) + this.text.slice(entry.end);
        if (this.entries.length > 1) return without;
        const todosPair = this.root.items.find((p) => keyName(p) === 'todos') as Pair;
        const keyLine = lineStart(this.text, startOf(todosPair.key));
        const value = todosPair.value as YAMLSeq;
        if (value.flow === true || entry.lineStart < lineEndAfter(this.text, endOf(todosPair.key))) {
            // A flow list, or an item on the key's own line: the whole value becomes `[]`.
            const end = lineEndAfter(this.text, contentEnd(this.text, todosPair.key, value));
            return `${this.text.slice(0, keyLine)}${' '.repeat(startOf(todosPair.key) - keyLine)}todos: []${this.newline}${this.text.slice(end)}`;
        }
        const colon = this.text.indexOf(':', endOf(todosPair.key)) + 1;
        return `${without.slice(0, colon)} []${without.slice(colon)}`;
    }

    /** Item [index]'s own text, dash line to last line. */
    blockOf(index: number): string {
        if (this.flowTodos !== null) return this.asBlockList().blockOf(index);
        const entry = this.entries[index];
        let block = this.text.slice(entry.lineStart, entry.end);
        if (!block.endsWith('\n')) block += this.newline;
        return block;
    }

    /** Item [index]'s text with [key] set to [value]: the archive and delete stamps, written into the block. */
    blockWith(index: number, key: string, value: unknown): string {
        if (this.flowTodos !== null) return this.asBlockList().blockWith(index, key, value);
        const rewritten = this.rewriteItem(this.entries[index], { [key]: value }, new Set(), TODO_FIELD_ORDER);
        return TodoText.parse(rewritten).blockOf(index);
    }

    /** The text with item [from] moved to position [to] (the index it has afterwards), its own text kept. */
    withMoved(from: number, to: number): string {
        if (from === to) return this.text;
        if (this.flowTodos !== null) return this.onBlockList((f) => f.withMoved(from, to));
        const block = this.blockOf(from);
        return TodoText.parse(this.withoutTodo(from)).withInsertedBlock(block, to);
    }

    /** Rewrites [entry]'s keys: [set] replaces or adds, [remove] drops; every key in neither keeps its text. */
    private rewriteItem(
        entry: TodoTextEntry,
        set: Readonly<Record<string, unknown>>,
        remove: ReadonlySet<string>,
        order: readonly string[],
        anchors: Readonly<Record<string, readonly string[]>> = {},
    ): string {
        const text = this.text;
        const nl = this.newline;
        const firstRemoved = entry.keys.length > 0 && remove.has(entry.keys[0].key);
        if (!entry.block || entry.keys.length === 0 || firstRemoved) {
            // Not a shape a key can be edited in: the item is written afresh, its unknown keys with it.
            const merged: Record<string, unknown> = {};
            for (const [k, v] of Object.entries(entry.raw)) if (!remove.has(k)) merged[k] = v;
            Object.assign(merged, set);
            return text.slice(0, entry.lineStart) + yamlListItem(merged, entry.dashColumn, nl) + text.slice(entry.end);
        }
        const present = new Set(entry.keys.map((k) => k.key));
        const added = Object.keys(set).filter((k) => !present.has(k));
        // Each absent key goes after the nearest key before it in [order] the item has; with none, after the last key.
        const insertAfter = new Map<string, string[]>();
        for (const key of added) {
            const at = order.indexOf(key);
            let anchor: string | null = null;
            const named = anchors[key];
            if (named !== undefined) {
                anchor = named.find((k) => present.has(k) && !remove.has(k)) ?? entry.keys[entry.keys.length - 1].key;
            }
            for (let i = at - 1; anchor === null && i >= 0; i--) {
                if (present.has(order[i]) && !remove.has(order[i])) anchor = order[i];
            }
            anchor ??= entry.keys[entry.keys.length - 1].key;
            insertAfter.set(anchor, [...(insertAfter.get(anchor) ?? []), key]);
        }
        let out = text.slice(0, entry.keys[0].start);
        entry.keys.forEach((span, i) => {
            const first = i === 0;
            if (remove.has(span.key)) {
                // dropped; the comments after it stay
            } else if (span.key in set) {
                let written = yamlEntry(span.key, set[span.key], entry.keyColumn, nl);
                // A value still written on one line keeps the comment it had.
                const comment = span.inlineComment;
                if (comment !== null && written.endsWith(nl) && !written.slice(0, written.length - nl.length).includes('\n')) {
                    written = `${written.slice(0, written.length - nl.length)}${comment}${nl}`;
                }
                out += first ? written.slice(entry.keyColumn) : written;
            } else {
                out += text.slice(span.start, span.valueEnd);
            }
            const needsBreak = !out.endsWith('\n');
            for (const key of insertAfter.get(span.key) ?? []) {
                if (needsBreak) out += nl;
                out += yamlEntry(key, set[key], entry.keyColumn, nl);
            }
            out += text.slice(span.valueEnd, span.segmentEnd);
        });
        out += text.slice(entry.keys[entry.keys.length - 1].segmentEnd);
        return out;
    }
}

/** [block] moved so its dash sits at [column]. */
function reindent(block: string, column: number): string {
    const lines = block.split('\n');
    const first = lines[0];
    const current = first.length - first.trimStart().length;
    const delta = column - current;
    if (delta === 0) return block;
    return lines
        .map((line) => {
            if (line.trim() === '') return line;
            if (delta > 0) return ' '.repeat(delta) + line;
            const lead = line.length - line.trimStart().length;
            return line.slice(Math.min(Math.max(lead, 0), -delta));
        })
        .join('\n');
}

