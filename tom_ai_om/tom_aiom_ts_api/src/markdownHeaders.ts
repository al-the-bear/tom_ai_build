/**
 * The Markdown records: a quest document's header (its DocSpec line and title) and a quest's short description (its
 * title line, summary paragraph, `**Repositories:**` and `**State:**` lines). Only these lines are read and written;
 * the rest of the document is its own and stays byte for byte.
 */

import { RecordFormat } from './documentEdit';
import { editJsonValue, YamlEdit, YamlEditError } from './yamlEdit';

const docspecLine = /^<!--\s*docspec:\s*([^/\s]+)\/(\S+)\s*-->\s*$/;
const heading = /^#\s+(.*?)\s*$/;
const anchor = /^<!--\[([^\]]+)\]-->\s*/;
const fence = /^\s*(```|~~~)/;

/** The text's lines without their line ends, and its line break. */
function split(text: string): { lines: string[]; nl: string } {
    const nl = /^[^\n]*\r\n/.test(text) ? '\r\n' : '\n';
    return { lines: text.split('\n').map((l) => (l.endsWith('\r') ? l.slice(0, -1) : l)), nl };
}

const join = (lines: readonly string[], nl: string): string => lines.join(nl);

/** The index of the first level-1 heading outside a fence, or -1. */
function firstHeadingAt(lines: readonly string[]): number {
    let inFence = false;
    for (let i = 0; i < lines.length; i++) {
        if (fence.test(lines[i])) inFence = !inFence;
        if (!inFence && heading.test(lines[i])) return i;
    }
    return -1;
}

const str = (v: unknown): string | undefined => (typeof v === 'string' ? v : undefined);

// ── Quest document header ───────────────────────────────────────────────────────────────────────────────────────

/**
 * The header of a quest document in the JSON form of `QuestDocumentHeader`: the DocSpec line's schema id and version
 * (when the first line is one) and the first level-1 heading outside a fence, an anchor before it kept apart.
 */
export function parseDocumentHeader(text: string): Record<string, unknown> {
    const { lines } = split(text);
    const json: Record<string, unknown> = {};
    const docspec = lines.length === 0 ? null : docspecLine.exec(lines[0]);
    if (docspec !== null) {
        json.docspec_id = docspec[1];
        json.docspec_version = docspec[2];
    }
    const at = firstHeadingAt(lines);
    if (at >= 0) {
        const title = (heading.exec(lines[at]) as RegExpExecArray)[1];
        const a = anchor.exec(title);
        if (a !== null) json.title_id = a[1];
        json.title = a === null ? title : title.slice(a[0].length);
    }
    return json;
}

/** [text] with its header brought to the header [edits] give: only the DocSpec line and the title line change. */
export function editDocumentHeader(text: string, edits: readonly YamlEdit[]): string {
    const before = parseDocumentHeader(text);
    const after = editJsonValue(before, edits) as Record<string, unknown>;
    const { lines, nl } = split(text);
    const id = str(after.docspec_id);
    const version = str(after.docspec_version);
    if ((id === undefined) !== (version === undefined)) {
        throw new YamlEditError('check', id === undefined ? '/docspec_id' : '/docspec_version', 'a DocSpec line names both its schema id and its version');
    }
    const hadDocspec = before.docspec_id !== undefined;
    if (id !== before.docspec_id || version !== before.docspec_version) {
        if (id === undefined) {
            lines.splice(0, lines[1] === '' ? 2 : 1);
        } else if (hadDocspec) {
            lines[0] = `<!-- docspec: ${id}/${version} -->`;
        } else {
            lines.unshift(`<!-- docspec: ${id}/${version} -->`);
        }
    }
    const title = str(after.title);
    const titleId = str(after.title_id);
    if (title !== before.title || titleId !== before.title_id) {
        if (title === undefined) throw new YamlEditError('check', '/title', 'a quest document keeps its title');
        const line = `# ${titleId === undefined ? '' : `<!--[${titleId}]--> `}${title}`;
        const at = firstHeadingAt(lines);
        if (at >= 0) {
            lines[at] = line;
        } else {
            const after = id === undefined ? 0 : 1;
            lines.splice(after, 0, line, ...(lines.length > after && lines[after] !== '' ? [''] : []));
        }
    }
    return join(lines, nl);
}

// ── Quest short description ─────────────────────────────────────────────────────────────────────────────────────

const titleWithId = /^(.*?)\s+\(`([^`]+)`\)$/;
const repositoriesLine = /^\*\*Repositories:\*\*\s*(.*)$/;
const stateLine = /^\*\*State:\*\*\s*(.*)$/;
const codeSpan = /`([^`]+)`/g;

/** Where the parts of a short description stand: the title line, the summary's lines, the two marked lines. */
interface ShortDescriptionLayout {
    readonly title: number;
    readonly summary: [number, number] | null;
    readonly repositories: number;
    readonly state: number;
}

function layoutOf(lines: readonly string[]): ShortDescriptionLayout {
    const title = lines.findIndex((l) => heading.test(l));
    let summary: [number, number] | null = null;
    let repositories = -1;
    let state = -1;
    for (let i = title + 1; i < lines.length; i++) {
        const line = lines[i];
        if (repositoriesLine.test(line)) {
            if (repositories < 0) repositories = i;
        } else if (stateLine.test(line)) {
            if (state < 0) state = i;
        } else if (line.trim() === '') {
            continue;
        } else if (summary === null && repositories < 0 && state < 0) {
            let end = i;
            while (end + 1 < lines.length && lines[end + 1].trim() !== '' && !repositoriesLine.test(lines[end + 1]) && !stateLine.test(lines[end + 1])) end++;
            summary = [i, end];
            i = end;
        }
    }
    return { title, summary, repositories, state };
}

/**
 * A quest's short description in the JSON form of `QuestShortDescription`: the title line (a `#` heading: the name,
 * then the quest id in backticks in parentheses), the first paragraph after it, and the `**Repositories:**` and
 * `**State:**` lines.
 */
export function parseShortDescription(text: string): Record<string, unknown> {
    const { lines } = split(text);
    const json: Record<string, unknown> = {};
    const layout = layoutOf(lines);
    if (layout.title >= 0) {
        const title = (heading.exec(lines[layout.title]) as RegExpExecArray)[1];
        const withId = titleWithId.exec(title);
        json.name = withId === null ? title : withId[1];
        if (withId !== null) json.quest = withId[2];
    }
    if (layout.summary !== null) json.summary = lines.slice(layout.summary[0], layout.summary[1] + 1).join('\n');
    if (layout.repositories >= 0) {
        json.repositories = [...(repositoriesLine.exec(lines[layout.repositories]) as RegExpExecArray)[1].matchAll(codeSpan)].map((m) => m[1]);
    }
    if (layout.state >= 0) json.state = (stateLine.exec(lines[layout.state]) as RegExpExecArray)[1];
    return json;
}

/** [text] with its short description brought to what [edits] give: only the changed parts' lines differ. */
export function editShortDescription(text: string, edits: readonly YamlEdit[]): string {
    const before = parseShortDescription(text);
    const after = editJsonValue(before, edits) as Record<string, unknown>;
    const { lines, nl } = split(text);
    const same = (k: string): boolean => JSON.stringify(before[k]) === JSON.stringify(after[k]);
    // Bottom up, so the places of the parts above stay right.
    const layout = layoutOf(lines);
    const lastFilled = (): number => {
        let end = layout.title;
        if (layout.summary !== null) end = Math.max(end, layout.summary[1]);
        if (layout.repositories >= 0) end = Math.max(end, layout.repositories);
        return end;
    };
    if (!same('state')) {
        const state = str(after.state);
        const line = state === undefined ? null : `**State:** ${state}`;
        placeLine(lines, layout.state, line, lastFilled());
    }
    if (!same('repositories')) {
        const repos = Array.isArray(after.repositories) ? (after.repositories as unknown[]).map(String) : undefined;
        const line = repos === undefined ? null : `**Repositories:** ${repos.map((r) => `\`${r}\``).join(', ')}`;
        placeLine(lines, layout.repositories, line, layout.summary !== null ? layout.summary[1] : layout.title);
    }
    if (!same('summary')) {
        const summary = str(after.summary);
        if (summary === undefined) throw new YamlEditError('check', '/summary', 'a short description keeps its summary');
        const summaryLines = summary.split('\n');
        if (layout.summary !== null) lines.splice(layout.summary[0], layout.summary[1] - layout.summary[0] + 1, ...summaryLines);
        else lines.splice(layout.title + 1, 0, '', ...summaryLines);
    }
    if (!same('name') || !same('quest')) {
        const name = str(after.name);
        if (name === undefined) throw new YamlEditError('check', '/name', 'a short description keeps its name');
        const quest = str(after.quest);
        const line = `# ${name}${quest === undefined ? '' : ` (\`${quest}\`)`}`;
        if (layout.title >= 0) lines[layout.title] = line;
        else lines.unshift(line, '');
    }
    return join(lines, nl);
}

/**
 * The marked line at [at] replaced by [line] (null: removed with the blank line before it), or inserted after the
 * line [after] with a blank line before it.
 */
function placeLine(lines: string[], at: number, line: string | null, after: number): void {
    if (at >= 0) {
        if (line !== null) lines[at] = line;
        else lines.splice(at > 0 && lines[at - 1] === '' ? at - 1 : at, at > 0 && lines[at - 1] === '' ? 2 : 1);
        return;
    }
    if (line === null) return;
    lines.splice(after + 1, 0, '', line);
}

/** The quest document header's format: the DocSpec line and the title. */
export const DOCUMENT_HEADER_RECORD: RecordFormat = {
    parse: (text) => ({ json: parseDocumentHeader(text) }),
    edit: editDocumentHeader,
    lineOf: (text, pointer) => {
        const { lines } = split(text);
        if (pointer.startsWith('/docspec')) return docspecLine.test(lines[0] ?? '') ? 1 : null;
        const at = firstHeadingAt(lines);
        return at < 0 ? null : at + 1;
    },
};

/** The short description's format: the title line, the summary, the marked lines. */
export const SHORT_DESCRIPTION_RECORD: RecordFormat = {
    parse: (text) => ({ json: parseShortDescription(text) }),
    edit: editShortDescription,
    lineOf: (text, pointer) => {
        const layout = layoutOf(split(text).lines);
        const at = pointer.startsWith('/summary') ? layout.summary?.[0] ?? -1
            : pointer.startsWith('/repositories') ? layout.repositories
                : pointer.startsWith('/state') ? layout.state : layout.title;
        return at < 0 ? null : at + 1;
    },
};
