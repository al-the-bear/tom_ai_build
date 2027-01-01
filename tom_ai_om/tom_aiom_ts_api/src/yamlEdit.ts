/**
 * The document edit of a YAML file (`@WriteDiscipline(documentEdit)`): a change applied to the file's own text, so
 * the text stays as it was wherever the change does not reach — comments, key order, blank lines, quoting, block
 * scalars and the line breaks of long flow scalars. The concepts written this way are the records (quest record,
 * roles, aspects) and the process definitions with their flow facets.
 *
 * A change is a list of {@link YamlEdit}s on the record's JSON form. Each is broken down into the smallest text
 * changes that bring the document to the new value: a scalar replaced where it stands, a key or list item inserted
 * or removed with its lines, a collection rewritten only where its shape changes (a scalar becomes a map, a list is
 * reordered, a flow collection changes). After every edit the text is read again and must hold exactly the new value.
 */

import { Document, isAlias, isMap, isScalar, isSeq, parse, parseDocument, Scalar, visit, YAMLMap, YAMLSeq } from 'yaml';
import type { Node as YamlNode, Pair } from 'yaml';

/** A key (map) or an index (list) on the way from the document's root to a value. */
export type YamlPathSegment = string | number;

/** One change: `set` a value (created with the maps on its way), `remove` it, or `append` an item to a list. */
export interface YamlEdit {
    readonly op: 'set' | 'remove' | 'append';
    readonly path: readonly YamlPathSegment[];
    /** The value `set` writes or `append` adds. */
    readonly value?: unknown;
}

/** Why an edit could not be applied: `parse` (the text does not read), `path` (it names nothing there), `check`. */
export class YamlEditError extends Error {
    constructor(readonly code: 'parse' | 'path' | 'check', readonly pointer: string, message: string) {
        super(message);
    }
}

/** [path] as a JSON Pointer (RFC 6901). */
export function pointerOf(path: readonly YamlPathSegment[]): string {
    return path.map((s) => `/${String(s).replace(/~/g, '~0').replace(/\//g, '~1')}`).join('');
}

/** The path a JSON Pointer names; a segment of digits is a list index. */
export function pathOfPointer(pointer: string): YamlPathSegment[] {
    if (pointer === '') return [];
    if (!pointer.startsWith('/')) throw new YamlEditError('path', pointer, `${pointer} is no JSON Pointer`);
    return pointer
        .slice(1)
        .split('/')
        .map((s) => s.replace(/~1/g, '/').replace(/~0/g, '~'))
        .map((s) => (/^(0|[1-9][0-9]*)$/.test(s) ? Number(s) : s));
}

/** [text] with every edit of [edits] applied in order. */
export function editYamlText(text: string, edits: readonly YamlEdit[]): string {
    let current = text;
    for (const edit of edits) current = applyEdit(current, edit);
    return current;
}

/** [text] brought to [value] as a whole: only what differs is rewritten (the writer of a whole definition). */
export function mergeYamlText(text: string, value: unknown): string {
    return editYamlText(text, [{ op: 'set', path: [], value }]);
}

// ── Plain values ────────────────────────────────────────────────────────────────────────────────────────────────

type Plain = Record<string, unknown>;

const isPlainObject = (v: unknown): v is Plain => typeof v === 'object' && v !== null && !Array.isArray(v);

/** Deep equality of JSON values, key order ignored. */
export function sameJson(a: unknown, b: unknown): boolean {
    if (a === b) return true;
    if (Array.isArray(a) || Array.isArray(b)) {
        return Array.isArray(a) && Array.isArray(b) && a.length === b.length && a.every((v, i) => sameJson(v, b[i]));
    }
    if (isPlainObject(a) && isPlainObject(b)) {
        const ka = Object.keys(a).filter((k) => a[k] !== undefined);
        const kb = Object.keys(b).filter((k) => b[k] !== undefined);
        return ka.length === kb.length && ka.every((k) => Object.prototype.hasOwnProperty.call(b, k) && sameJson(a[k], b[k]));
    }
    return false;
}

/** [value] without `undefined` members, as JSON holds it. */
const jsonOf = (value: unknown): unknown => (value === undefined ? undefined : JSON.parse(JSON.stringify(value)));

/** The value at [path] of [root]; undefined when the path leads nowhere. */
function valueAt(root: unknown, path: readonly YamlPathSegment[]): unknown {
    let node = root;
    for (const seg of path) {
        if (Array.isArray(node) && typeof seg === 'number') node = node[seg];
        else if (isPlainObject(node) && typeof seg === 'string') node = node[seg];
        else return undefined;
    }
    return node;
}

/** [root] with [edit] applied, as plain JSON (what the text must read as afterwards). */
function editedJson(root: unknown, edit: YamlEdit): unknown {
    const value = jsonOf(edit.value);
    const change = (node: unknown, i: number): unknown => {
        if (i === edit.path.length) {
            if (edit.op === 'set') return value;
            if (edit.op === 'append') {
                if (node !== undefined && node !== null && !Array.isArray(node)) {
                    throw new YamlEditError('path', pointerOf(edit.path), `${pointerOf(edit.path)} is no list`);
                }
                return [...((node as unknown[] | null | undefined) ?? []), value];
            }
            throw new YamlEditError('path', pointerOf(edit.path), 'remove names the whole document');
        }
        const seg = edit.path[i];
        const last = i === edit.path.length - 1;
        if (Array.isArray(node)) {
            if (typeof seg !== 'number' || seg > node.length || (seg === node.length && (last ? edit.op !== 'set' : true))) {
                throw new YamlEditError('path', pointerOf(edit.path.slice(0, i + 1)), `${pointerOf(edit.path)} names no item`);
            }
            if (last && edit.op === 'remove') return node.filter((_, j) => j !== seg);
            const copy = [...node];
            copy[seg] = change(node[seg], i + 1);
            return copy;
        }
        if (typeof seg === 'number' && !(isPlainObject(node))) {
            throw new YamlEditError('path', pointerOf(edit.path.slice(0, i + 1)), `${pointerOf(edit.path)} names no item`);
        }
        const map: Plain = isPlainObject(node) ? { ...node } : {};
        const key = String(seg);
        if (last && edit.op === 'remove') {
            if (!(key in map)) throw new YamlEditError('path', pointerOf(edit.path), `${pointerOf(edit.path)} is not there`);
            delete map[key];
            return map;
        }
        if (!isPlainObject(node) && edit.op === 'remove') {
            throw new YamlEditError('path', pointerOf(edit.path), `${pointerOf(edit.path)} is not there`);
        }
        map[key] = change(map[key], i + 1);
        return map;
    };
    return change(root, 0);
}

// ── Text positions ──────────────────────────────────────────────────────────────────────────────────────────────

/** The offset where the line holding [pos] starts. */
const lineStart = (text: string, pos: number): number => text.lastIndexOf('\n', pos - 1) + 1;

/** The offset after the line that holds [pos] (its newline included); [pos] itself when it starts a line. */
function lineEndAfter(text: string, pos: number): number {
    if (pos > 0 && text[pos - 1] === '\n') return pos;
    const nl = text.indexOf('\n', pos);
    return nl < 0 ? text.length : nl + 1;
}

/** The column of [pos] in its line. */
const columnOf = (text: string, pos: number): number => pos - lineStart(text, pos);

/** Whether only spaces stand before [pos] in its line. */
function startsLine(text: string, pos: number): boolean {
    return text.slice(lineStart(text, pos), pos).trim() === '';
}

/** The text's line break: `\r\n` when its first line ends with one. */
const newlineOf = (text: string): string => (/^[^\n]*\r\n/.test(text) ? '\r\n' : '\n');

// ── Rendering new values in the file's own style ────────────────────────────────────────────────────────────────

/** How the file writes what it writes: the indentation, a list under its key indented or not, flow padding. */
interface Style {
    readonly indent: number;
    readonly indentSeq: boolean;
    readonly flowPadding: boolean;
    readonly newline: string;
}

function styleOf(text: string): Style {
    // A nested key's indentation over its parent key's; 2 when the file has none.
    const nested = /^( *)[^\s#-][^\n]*:[ \t]*\r?\n((?: *#[^\n]*\r?\n)*)( +)[^\s#-]/m.exec(text);
    const indent = nested !== null && nested[3].length > nested[1].length ? nested[3].length - nested[1].length : 2;
    let padded = 0;
    let tight = 0;
    for (const m of text.matchAll(/(?:^|:[ \t]|-[ \t])[[{](.)/gm)) {
        if (m[1] === ' ') padded++;
        else if (m[1] !== ']' && m[1] !== '}') tight++;
    }
    return {
        indent: Math.min(Math.max(indent, 1), 8),
        indentSeq: !/^( *)[^\s#-][^\n]*:\r?\n\1- /m.test(text),
        flowPadding: padded >= tight,
        newline: newlineOf(text),
    };
}

/** True when a YAML 1.1 reader takes the plain scalar [text] for something other than a string. */
export function yaml11ReadsAsNonString(text: string): boolean {
    if (text === '' || text.includes('\n')) return false;
    try {
        const v: unknown = parse(text, { version: '1.1' });
        return v === null || typeof v === 'boolean' || typeof v === 'number' || typeof v === 'bigint';
    } catch {
        return false;
    }
}

/** How a new node is written: as flow, and the node it replaces (a scalar's style and a flow collection's form kept). */
interface RenderHints {
    readonly flow?: boolean;
    readonly oldNode?: unknown;
}

/** [value] as a node of [doc], keeping the style of the node it replaces where it can. */
function nodeFor(doc: Document, value: unknown, hints: RenderHints): YamlNode {
    const node = doc.createNode(value) as YamlNode;
    const old = hints.oldNode;
    if (isScalar(node) && isScalar(old) && typeof node.value === 'string' && typeof old.value === 'string' && old.type !== undefined) {
        const flowType = old.type === Scalar.PLAIN || old.type === Scalar.QUOTE_SINGLE || old.type === Scalar.QUOTE_DOUBLE;
        if (!(flowType && (node.value as string).includes('\n'))) node.type = old.type;
    }
    // A flow collection that held something stays one; an empty one (`[]`, `{}`) becomes a block.
    const keepsFlow = isFlowCollection(old) && (old as YAMLMap | YAMLSeq).items.length > 0 && (isMap(old) ? isMap(node) : isSeq(node));
    if ((hints.flow === true || keepsFlow) && (isMap(node) || isSeq(node))) (node as YAMLMap | YAMLSeq).flow = true;
    visit(node, {
        // eslint-disable-next-line @typescript-eslint/naming-convention -- the yaml visitor's node-kind key
        Scalar(_key, s) {
            if (typeof s.value !== 'string') return;
            if (s.type !== undefined && s.type !== Scalar.PLAIN) return;
            if (yaml11ReadsAsNonString(s.value)) s.type = Scalar.QUOTE_DOUBLE;
        },
    });
    return node;
}

/** [node] written alone, in [style]: its lines, the first without indentation. */
function renderNode(node: YamlNode, style: Style): string[] {
    const holder = new Document();
    holder.contents = node as never;
    const text = holder.toString({
        indent: style.indent,
        indentSeq: style.indentSeq,
        lineWidth: 0,
        flowCollectionPadding: style.flowPadding,
    });
    return text.replace(/\n$/, '').split('\n');
}

const KEY_HOLDER = '__aiom_key__';

/** `key: value` written at [column]: the first line without indentation, the others indented to it. */
function renderPair(key: string, value: unknown, column: number, style: Style, hints: RenderHints, keyText?: string): string {
    const doc = new Document();
    const map = new YAMLMap();
    map.items.push(doc.createPair(KEY_HOLDER, null) as Pair);
    (map.items[0] as Pair).value = nodeFor(doc, value, hints);
    const lines = renderNode(map as unknown as YamlNode, style);
    lines[0] = (keyText ?? renderKey(key, style)) + lines[0].slice(KEY_HOLDER.length);
    return indentFollowing(lines, column, style);
}

/** `- value` written with its dash at [column]. */
function renderItem(value: unknown, column: number, style: Style, hints: RenderHints): string {
    const doc = new Document();
    const seq = new YAMLSeq();
    seq.items.push(nodeFor(doc, value, hints));
    return indentFollowing(renderNode(seq as unknown as YamlNode, style), column, style);
}

/** [value] written where a node of the same line starts at [column] (a value replaced in place). */
function renderValue(value: unknown, column: number, style: Style, hints: RenderHints): string {
    const doc = new Document();
    return indentFollowing(renderNode(nodeFor(doc, value, hints), style), column, style);
}

/** A map key as YAML writes it (quoted when it must be). */
function renderKey(key: string, style: Style): string {
    const doc = new Document();
    return renderNode(nodeFor(doc, key, {}), style)[0];
}

function indentFollowing(lines: string[], column: number, style: Style): string {
    const pad = ' '.repeat(column);
    return lines.map((l, i) => (i === 0 || l === '' ? l : pad + l)).join(style.newline);
}

// ── The edit, broken down into text changes ─────────────────────────────────────────────────────────────────────

/** A smallest change of the document's tree: each is a text change of its own. */
type Step =
    | { readonly kind: 'replace'; readonly path: readonly YamlPathSegment[]; readonly value: unknown }
    | { readonly kind: 'remove'; readonly path: readonly YamlPathSegment[] }
    | { readonly kind: 'insertKey'; readonly path: readonly YamlPathSegment[]; readonly key: string; readonly after: string | null; readonly value: unknown }
    | { readonly kind: 'insertItem'; readonly path: readonly YamlPathSegment[]; readonly index: number; readonly value: unknown };

const idOf = (v: unknown): string | undefined => (isPlainObject(v) && typeof v.id === 'string' ? v.id : undefined);

/** The steps that bring [before] (at [path]) to [after]. */
function stepsBetween(before: unknown, after: unknown, path: readonly YamlPathSegment[]): Step[] {
    if (sameJson(before, after)) return [];
    if (isPlainObject(before) && isPlainObject(after) && Object.keys(before).length > 0) {
        const steps: Step[] = [];
        const wanted = Object.keys(after).filter((k) => after[k] !== undefined);
        for (const k of Object.keys(before)) if (!wanted.includes(k)) steps.push({ kind: 'remove', path: [...path, k] });
        wanted.forEach((k, i) => {
            if (k in before) steps.push(...stepsBetween(before[k], after[k], [...path, k]));
            else {
                let prev: string | null = null;
                for (let j = i - 1; j >= 0; j--) if (wanted[j] in before || steps.some((s) => s.kind === 'insertKey' && s.key === wanted[j] && sameJsonPath(s.path, path))) { prev = wanted[j]; break; }
                steps.push({ kind: 'insertKey', path, key: k, after: prev, value: after[k] });
            }
        });
        return steps;
    }
    if (Array.isArray(before) && Array.isArray(after) && before.length > 0) return listSteps(before, after, path);
    return [{ kind: 'replace', path, value: after }];
}

const sameJsonPath = (a: readonly YamlPathSegment[], b: readonly YamlPathSegment[]): boolean =>
    a.length === b.length && a.every((s, i) => s === b[i]);

/**
 * The steps of a list: entries with an `id` matched by it (the others by position); removals from the end first, so
 * the indices of the steps after stay right. A list whose kept entries change order is replaced.
 */
function listSteps(before: unknown[], after: unknown[], path: readonly YamlPathSegment[]): Step[] {
    const byId = after.length > 0 && after.every((v) => idOf(v) !== undefined) && before.every((v) => idOf(v) !== undefined);
    if (!byId) {
        const steps: Step[] = [];
        const common = Math.min(before.length, after.length);
        for (let i = before.length - 1; i >= after.length; i--) steps.push({ kind: 'remove', path: [...path, i] });
        for (let i = 0; i < common; i++) steps.push(...stepsBetween(before[i], after[i], [...path, i]));
        for (let i = common; i < after.length; i++) steps.push({ kind: 'insertItem', path, index: i, value: after[i] });
        return steps;
    }
    const afterIds = after.map((v) => idOf(v) as string);
    const kept = before.map((v) => idOf(v) as string).filter((id) => afterIds.includes(id));
    if (kept.join('\u0000') !== afterIds.filter((id) => kept.includes(id)).join('\u0000')) {
        return [{ kind: 'replace', path, value: after }];
    }
    const steps: Step[] = [];
    for (let i = before.length - 1; i >= 0; i--) {
        if (!afterIds.includes(idOf(before[i]) as string)) steps.push({ kind: 'remove', path: [...path, i] });
    }
    // Indices after the removals: the kept entries, in order; new ones inserted where [after] has them.
    after.forEach((v, i) => {
        const at = kept.indexOf(idOf(v) as string);
        if (at < 0) steps.push({ kind: 'insertItem', path, index: i, value: v });
    });
    after.forEach((v, i) => {
        const old = before.find((b) => idOf(b) === idOf(v));
        if (old !== undefined) steps.push(...stepsBetween(old, v, [...path, i]));
    });
    return steps;
}

/** [text] with [edit] applied. */
function applyEdit(text: string, edit: YamlEdit): string {
    const before = readJson(text);
    const after = editedJson(before, edit);
    let current = text;
    // The steps are taken one by one on the text as it is then: every step reads the document again.
    for (const step of stepsBetween(before, after, [])) current = applyStep(current, step);
    const back = readJson(current);
    if (!sameJson(back, after)) {
        throw new YamlEditError('check', pointerOf(edit.path), `the edit at ${pointerOf(edit.path)} did not read back as written`);
    }
    return current;
}

function readJson(text: string): unknown {
    const doc = parseDocument(text);
    if (doc.errors.length > 0) throw new YamlEditError('parse', '', doc.errors[0].message.split('\n')[0]);
    return jsonOf(doc.toJS()) ?? null;
}

/** The node at [path] of [doc], with the pair or item holding it and the collection holding that. */
interface Located {
    readonly node: unknown;
    readonly pair?: Pair;
    readonly parent?: YAMLMap | YAMLSeq;
}

function locate(doc: Document, path: readonly YamlPathSegment[]): Located {
    let located: Located = { node: doc.contents };
    for (const seg of path) {
        const node = located.node;
        if (isAlias(node)) {
            // An alias stands for another node's value: an edit through it would change that node too.
            throw new YamlEditError('path', pointerOf(path), `${pointerOf(path)} goes through an alias; edit its anchor`);
        }
        if (isMap(node)) {
            const pair = node.items.find((p) => (isScalar(p.key) ? String(p.key.value) : String(p.key)) === String(seg));
            if (pair === undefined) throw new YamlEditError('path', pointerOf(path), `${pointerOf(path)} is not there`);
            located = { node: pair.value, pair, parent: node };
        } else if (isSeq(node) && typeof seg === 'number' && seg < node.items.length) {
            located = { node: node.items[seg], parent: node };
        } else {
            throw new YamlEditError('path', pointerOf(path), `${pointerOf(path)} is not there`);
        }
    }
    return located;
}

const isFlowCollection = (n: unknown): boolean => (isMap(n) || isSeq(n)) && (n as YAMLMap | YAMLSeq).flow === true;
const isBlockScalar = (n: unknown): boolean => isScalar(n) && (n.type === Scalar.BLOCK_LITERAL || n.type === Scalar.BLOCK_FOLDED);
const rangeOf = (n: unknown): [number, number, number] | undefined => (n as { range?: [number, number, number] } | null)?.range;

/** The value at [path] in [text] as JSON. */
const jsonAt = (text: string, path: readonly YamlPathSegment[]): unknown => valueAt(readJson(text), path);

function applyStep(text: string, step: Step): string {
    const doc = parseDocument(text);
    const style = styleOf(text);
    switch (step.kind) {
        case 'replace': return replaceAt(text, doc, style, step.path, step.value);
        case 'remove': return removeAt(text, doc, style, step.path);
        case 'insertKey': return insertKey(text, doc, style, step);
        case 'insertItem': return insertItem(text, doc, style, step);
    }
}

/**
 * The step done on the collection holding [path] instead: it is replaced as a whole (a flow collection, a key on a
 * list item's dash line, the last entry of a collection).
 */
function onParent(text: string, doc: Document, style: Style, path: readonly YamlPathSegment[], value: unknown): string {
    return replaceAt(text, doc, style, path.slice(0, -1), value);
}

function replaceAt(text: string, doc: Document, style: Style, path: readonly YamlPathSegment[], value: unknown): string {
    const { node, pair, parent } = locate(doc, path);
    if (path.length === 0) {
        // The whole document: everything from its first node on, comments before it kept.
        const range = rangeOf(node);
        const start = range === undefined ? text.length : range[0];
        const end = range === undefined ? text.length : lineEndAfter(text, range[1]);
        const body = renderValue(value, 0, style, { oldNode: node });
        return text.slice(0, start) + body + style.newline + text.slice(end);
    }
    if (parent !== undefined && isFlowCollection(parent)) {
        const parentValue = jsonAt(text, path.slice(0, -1)) as Plain | unknown[];
        const changed = Array.isArray(parentValue)
            ? parentValue.map((v, i) => (i === path[path.length - 1] ? value : v))
            : { ...parentValue, [String(path[path.length - 1])]: value };
        return onParent(text, doc, style, path, changed);
    }
    const range = rangeOf(node);
    const oneLine = (s: string): boolean => !s.includes('\n');
    // A flow scalar replaced by a scalar that fits on its line: only the scalar's text changes (a comment after it stays).
    if (range !== undefined && isScalar(node) && !isBlockScalar(node) && (value === null || typeof value !== 'object') && range[1] > range[0]) {
        const rendered = renderValue(value, columnOf(text, range[0]), style, { oldNode: node });
        if (oneLine(rendered)) return text.slice(0, range[0]) + rendered + text.slice(range[1]);
    }
    if (pair !== undefined) {
        const keyRange = rangeOf(pair.key) as [number, number, number];
        if (!startsLine(text, keyRange[0]) && !dashLine(text, keyRange[0])) return replaceAt(text, doc, style, path.slice(0, -1), replacedIn(text, path, value));
        const keyText = text.slice(keyRange[0], keyRange[1]);
        const end = lineEndAfter(text, range === undefined ? keyRange[1] : range[1]);
        const body = renderPair(String(path[path.length - 1]), value, columnOf(text, keyRange[0]), style, { oldNode: node }, keyText);
        return text.slice(0, keyRange[0]) + body + style.newline + text.slice(end);
    }
    // A list item: from its first node to the end of its last line.
    if (range === undefined) return replaceAt(text, doc, style, path.slice(0, -1), replacedIn(text, path, value));
    const end = lineEndAfter(text, range[1]);
    const body = renderValue(value, columnOf(text, range[0]), style, { oldNode: node });
    return text.slice(0, range[0]) + body + style.newline + text.slice(end);
}

/** Whether [pos] follows a list item's dash at the start of its line (`- key: ...`). */
function dashLine(text: string, pos: number): boolean {
    return /^ *- +$/.test(text.slice(lineStart(text, pos), pos));
}

/** The value of the collection holding [path] with [value] at [path]. */
function replacedIn(text: string, path: readonly YamlPathSegment[], value: unknown): unknown {
    const parentValue = jsonAt(text, path.slice(0, -1));
    const last = path[path.length - 1];
    if (Array.isArray(parentValue)) return parentValue.map((v, i) => (i === last ? value : v));
    return { ...(parentValue as Plain), [String(last)]: value };
}

function removeAt(text: string, doc: Document, style: Style, path: readonly YamlPathSegment[]): string {
    const { node, pair, parent } = locate(doc, path);
    const last = path[path.length - 1];
    const parentValue = jsonAt(text, path.slice(0, -1));
    const without = Array.isArray(parentValue)
        ? parentValue.filter((_, i) => i !== last)
        : Object.fromEntries(Object.entries(parentValue as Plain).filter(([k]) => k !== String(last)));
    if (parent === undefined || isFlowCollection(parent) || parent.items.length === 1) {
        return onParent(text, doc, style, path, without);
    }
    const startNode = pair !== undefined ? pair.key : node;
    const startRange = rangeOf(startNode);
    const endRange = rangeOf(node) ?? rangeOf(pair?.key);
    if (startRange === undefined || endRange === undefined) return onParent(text, doc, style, path, without);
    let start = startRange[0];
    if (pair === undefined) {
        // A list item starts at its dash.
        const dash = text.lastIndexOf('-', start - 1);
        if (dash < 0 || !startsLine(text, dash)) return onParent(text, doc, style, path, without);
        start = dash;
    }
    if (!startsLine(text, start)) return onParent(text, doc, style, path, without);
    const end = lineEndAfter(text, Math.max(endRange[1], startRange[1]));
    const kept = pair !== undefined ? detachedHeadComments(text, lineEndAfter(text, startRange[1]), end, columnOf(text, start)) : '';
    return text.slice(0, attachedCommentsStart(text, lineStart(text, start))) + kept + text.slice(end);
}

/**
 * The comment lines a removed key's block holds before its first content line, as far as a blank line separates them
 * from what follows (the last blank line included): they are no comment of the entry below them, so they stay where
 * the block was, at the key's column [column]; '' when there are none. The lines directly above the first content
 * line go with the block.
 */
function detachedHeadComments(text: string, from: number, end: number, column: number): string {
    const lines: string[] = [];
    let at = from;
    while (at < end) {
        const next = lineEndAfter(text, at + 1 > end ? end : at + 1);
        const line = text.slice(at, next);
        if (!/^[ \t]*(#.*)?\r?\n?$/.test(line)) break;
        lines.push(line);
        at = next;
    }
    let lastBlank = -1;
    lines.forEach((l, i) => { if (l.trim() === '') lastBlank = i; });
    if (lastBlank < 0) return '';
    const indent = ' '.repeat(column);
    return lines.slice(0, lastBlank + 1).map((l) => {
        const eol = l.endsWith('\r\n') ? '\r\n' : l.endsWith('\n') ? '\n' : '';
        const body = l.trim();
        return (body === '' ? '' : indent + body) + eol;
    }).join('');
}

/**
 * Where the comment lines directly attached above the line at [from] start: comment lines without a blank line
 * between them and the node, which go with it when it is removed. A comment separated by a blank line stays, and so
 * does a trailing comment of the node before (it is on that node's line). The file's leading comment block (nothing
 * but comments above, such as the `$schema` line) describes the file and stays too.
 */
function attachedCommentsStart(text: string, from: number): number {
    let start = from;
    while (start > 0) {
        const prev = lineStart(text, start - 1);
        if (!/^[ \t]*#/.test(text.slice(prev, start))) break;
        start = prev;
    }
    return start === 0 ? from : start;
}

function insertKey(text: string, doc: Document, style: Style, step: Extract<Step, { kind: 'insertKey' }>): string {
    const { node } = locate(doc, step.path);
    const current = jsonAt(text, step.path);
    if (!isMap(node) || isFlowCollection(node) || node.items.length === 0) {
        return replaceAt(text, doc, style, step.path, withKey(current as Plain | null, step.key, step.after, step.value));
    }
    const pairs = node.items;
    const first = rangeOf(pairs[0].key) as [number, number, number];
    const column = columnOf(text, first[0]);
    if (!startsLine(text, first[0]) && !dashLine(text, first[0])) {
        return replaceAt(text, doc, style, step.path, withKey(current as Plain, step.key, step.after, step.value));
    }
    const body = renderPair(step.key, step.value, column, style, {});
    if (step.after === null) {
        // Before the first key: on its line, which keeps a dash before it.
        if (dashLine(text, first[0])) {
            return text.slice(0, first[0]) + body + style.newline + ' '.repeat(column) + text.slice(first[0]);
        }
        const at = lineStart(text, first[0]);
        return text.slice(0, at) + ' '.repeat(column) + body + style.newline + text.slice(at);
    }
    const prev = pairs.find((p) => (isScalar(p.key) ? String(p.key.value) : String(p.key)) === step.after) ?? pairs[pairs.length - 1];
    const prevEnd = rangeOf(prev.value) ?? rangeOf(prev.key);
    let at = lineEndAfter(text, (prevEnd as [number, number, number])[1]);
    let prefix = '';
    if (at === text.length && !text.endsWith('\n')) prefix = style.newline;
    // A block collection's range ends after its trailing blank lines and comments: the new key goes before them.
    at = backOverTrailing(text, (prevEnd as [number, number, number])[0], at);
    return text.slice(0, at) + prefix + ' '.repeat(column) + body + style.newline + text.slice(at);
}

/** [at] moved back over blank lines that end a range starting at [start], so new text goes before them. */
function backOverTrailing(text: string, start: number, at: number): number {
    let pos = at;
    while (pos > start) {
        const ls = lineStart(text, pos - 1);
        if (text.slice(ls, pos).trim() !== '') break;
        pos = ls;
    }
    return pos;
}

function withKey(current: Plain | null, key: string, after: string | null, value: unknown): Plain {
    const entries = Object.entries(current ?? {});
    const at = after === null ? 0 : entries.findIndex(([k]) => k === after) + 1 || entries.length;
    entries.splice(at, 0, [key, value]);
    return Object.fromEntries(entries);
}

function insertItem(text: string, doc: Document, style: Style, step: Extract<Step, { kind: 'insertItem' }>): string {
    const { node } = locate(doc, step.path);
    const current = (jsonAt(text, step.path) as unknown[] | null) ?? [];
    const inserted = [...current.slice(0, step.index), step.value, ...current.slice(step.index)];
    if (!isSeq(node) || isFlowCollection(node) || node.items.length === 0) {
        return replaceAt(text, doc, style, step.path, inserted);
    }
    const firstRange = rangeOf(node.items[0]);
    const firstDash = firstRange === undefined ? -1 : text.lastIndexOf('-', firstRange[0] - 1);
    if (firstDash < 0 || !startsLine(text, firstDash)) return replaceAt(text, doc, style, step.path, inserted);
    const column = columnOf(text, firstDash);
    // A list of flow collections (`- {id: a, label: A}`) gets its new item in the same form.
    const flowItems = node.items.every((n) => isFlowCollection(n) && (isMap(n) ? isPlainObject(step.value) : Array.isArray(step.value)));
    const body = renderItem(step.value, column, style, { flow: flowItems });
    if (step.index < node.items.length) {
        const range = rangeOf(node.items[step.index]) as [number, number, number];
        const dash = text.lastIndexOf('-', range[0] - 1);
        const at = lineStart(text, dash);
        return text.slice(0, at) + ' '.repeat(column) + body + style.newline + text.slice(at);
    }
    const lastRange = rangeOf(node.items[node.items.length - 1]) as [number, number, number];
    let at = lineEndAfter(text, lastRange[1]);
    const prefix = at === text.length && !text.endsWith('\n') ? style.newline : '';
    at = backOverTrailing(text, lastRange[0], at);
    return text.slice(0, at) + prefix + ' '.repeat(column) + body + style.newline + text.slice(at);
}

/** [root] with every edit of [edits] applied, as plain JSON (the writers of records that are not YAML use it). */
export function editJsonValue(root: unknown, edits: readonly YamlEdit[]): unknown {
    return edits.reduce<unknown>((value, edit) => editedJson(value, edit), jsonOf(root) ?? null);
}
