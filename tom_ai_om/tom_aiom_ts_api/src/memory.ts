/**
 * Memory, part of the `records` module: a quest's memory folder `_ai/quests/<quest>/memory/` — the curated files
 * (`facts.md`, `facts-<suffix>.md`, any other name: sections under `## <heading>`, stamped fact bullets
 * `- <iso time> [<host>] <text>`) and one candidates file per host (`candidates.<host>.md`, written only by its host).
 * The formats and edits are the extension's (services/memory-service.ts, services/questMemoryFiles.ts): a section's
 * body is replaced where it stands (document edit); facts and candidates are merged, deduplicated by time and text and
 * written newest first. Every write is atomic.
 */

import * as fs from 'fs';
import * as path from 'path';

import { MemoryCandidate, MemoryCuratedSection, MemoryFactEntry } from 'tom_aiom_ts';

import { PomContext } from './context';
import { writeFileAtomic } from './files';
import { JournalFormatError, journalLines, JournalProblem, JournalWriteListener, JournalWriteResult } from './journals';

type Json = Record<string, unknown>;

/** The default curated file. */
export const DEFAULT_MEMORY_FILE = 'facts.md';

const ISO = String.raw`\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})`;
const memoryEntry = new RegExp(String.raw`^-\s+(${ISO})\s+\[([^\]]*)\]\s+(.+)$`);
const candidatePrefix = /^\{session=(\S*) file=([^}]+)\}\s+(.*)$/;
const fenceLine = /^\s{0,3}(```+|~~~+)/;
const percentDecoded = (v: string): string => v.replace(/%([0-9A-Fa-f]{2})/g, (_m, h: string) => String.fromCharCode(parseInt(h, 16)));
const percentEncoded = (v: string, alsoSpace: boolean): string =>
    v.replace(alsoSpace ? /[%}\s]/g : /[%}\r\n]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase().padStart(2, '0')}`);

/** The memory folder of [quest]. */
export const memoryFolder = (context: PomContext, quest: string): string => path.join(context.aiFolder, 'quests', quest, 'memory');

/** A memory file of [quest]: a name inside the memory folder (a relative path without `..`). */
export function memoryFile(context: PomContext, quest: string, file: string): string {
    const rel = path.normalize(file);
    if (path.isAbsolute(rel) || rel.startsWith('..') || rel === '.') throw new Error(`${file} is no file of the memory folder`);
    return path.join(memoryFolder(context, quest), rel);
}

/** A host name as the candidates file names it: lower case, every character but `a-z`, `0-9`, `_`, `-` replaced by `_`. */
export const memoryHost = (host: string): string => (host || '').trim().toLowerCase().replace(/[^a-z0-9_-]/g, '_') || 'unknown';

/** [host]'s candidates file name, `candidates.<host>.md`. */
export const candidatesFileName = (host: string): string => `candidates.${memoryHost(host)}.md`;

/** The memory files of [quest] (relative names), curated ones first, then the candidates files; sorted within. */
export function listMemoryFiles(context: PomContext, quest: string): string[] {
    const root = memoryFolder(context, quest);
    const out: string[] = [];
    const walk = (dir: string, rel: string): void => {
        let entries: fs.Dirent[];
        try {
            entries = fs.readdirSync(dir, { withFileTypes: true });
        } catch {
            return;
        }
        for (const e of entries) {
            if (e.name.startsWith('.')) continue;
            const r = rel ? `${rel}/${e.name}` : e.name;
            if (e.isDirectory()) {
                if (r !== 'history') walk(path.join(dir, e.name), r);
            } else if (e.name.endsWith('.md')) out.push(r);
        }
    };
    walk(root, '');
    const isCandidates = (n: string): boolean => /^candidates\.[^/]+\.md$/.test(n);
    return [...out.filter((n) => !isCandidates(n)).sort(), ...out.filter(isCandidates).sort()];
}

// ── Reading ─────────────────────────────────────────────────────────────────────────────────────────────────────

function checked<T>(cls: { fromJson(json: unknown): T }, json: Json, at: string): T {
    let entry: T;
    try {
        entry = cls.fromJson(json);
    } catch (e) {
        const err = e as { code?: string; path?: string; detail?: string; message: string };
        throw new JournalFormatError(err.code ?? 'typeMismatch', `${at}${err.path ?? ''}`, err.detail || err.message);
    }
    const issues = (entry as unknown as { validate(): Array<{ code: string; path: string; message: string }> }).validate();
    if (issues.length > 0) throw new JournalFormatError(issues[0].code, `${at}${issues[0].path}`, issues[0].message);
    return entry;
}

/** A curated memory text as its sections and its stamped fact entries (a `##` inside fenced code is no heading). */
export function parseMemoryCuratedText(text: string): { sections: MemoryCuratedSection[]; factEntries: MemoryFactEntry[] } {
    const sections: MemoryCuratedSection[] = [];
    const facts: MemoryFactEntry[] = [];
    let heading: string | null = null;
    let body: string[] = [];
    let fence: string | null = null;
    const counts = new Map<string, number>();
    const flush = (): void => {
        if (heading === null && !body.some((l) => l.trim() !== '')) return;
        const json: Json = {};
        if (heading !== null) {
            json.heading = heading;
            json.occurrence = counts.get(heading) ?? 0;
            counts.set(heading, (counts.get(heading) ?? 0) + 1);
        }
        json.body = body.join('\n').replace(/^\n+|\n+$/g, '');
        sections.push(checked(MemoryCuratedSection, json, `/sections/${sections.length}`));
    };
    for (const line of journalLines(text)) {
        const f = fenceLine.exec(line);
        if (fence !== null) {
            if (f !== null && f[1][0] === fence[0] && f[1].length >= fence.length) fence = null;
            body.push(line);
            continue;
        }
        if (f !== null) {
            fence = f[1];
            body.push(line);
            continue;
        }
        if (line.startsWith('## ')) {
            flush();
            heading = line.slice(3).trim();
            body = [];
            continue;
        }
        body.push(line);
        const m = memoryEntry.exec(line);
        if (m !== null) facts.push(checked(MemoryFactEntry, { ts: m[1], host: m[2], text: m[3].trim() }, `/factEntries/${facts.length}`));
    }
    flush();
    return { sections, factEntries: facts };
}

/** A candidates text as its entries, strictly: a line that is no `- <time> [<host>] <text>` entry refuses the file. */
export function parseMemoryCandidatesText(text: string): MemoryCandidate[] {
    const entries: MemoryCandidate[] = [];
    const lines = journalLines(text);
    for (let n = 0; n < lines.length; n++) {
        const line = lines[n];
        if (line.trim() === '') continue;
        const at = `/entries/${entries.length}`;
        const m = memoryEntry.exec(line);
        if (m === null) throw new JournalFormatError('parse', at, `line ${n + 1}: not \`- <time> [<host>] <text>\``, n + 1);
        const json: Json = { ts: m[1], host: m[2] };
        const p = candidatePrefix.exec(m[3].trim());
        if (p !== null) {
            const session = percentDecoded(p[1]);
            if (session !== '') json.session = session;
            json.targetFile = percentDecoded(p[2]).trim();
            json.text = p[3].trim();
        } else {
            json.text = m[3].trim();
        }
        entries.push(checked(MemoryCandidate, json, at));
    }
    return entries;
}

function readText(file: string): string | null {
    try {
        return fs.readFileSync(file, 'utf8');
    } catch {
        return null;
    }
}

function problemOf(file: string, e: unknown): JournalProblem {
    if (!(e instanceof JournalFormatError)) throw e;
    return { path: file, line: e.line, code: e.code, pointer: e.pointer, message: e.message };
}

/** A curated memory file of [quest], read (empty when missing). */
export function readMemoryCurated(context: PomContext, quest: string, file: string = DEFAULT_MEMORY_FILE):
    { path: string; sections: MemoryCuratedSection[]; factEntries: MemoryFactEntry[]; problems: JournalProblem[] } {
    const target = memoryFile(context, quest, file);
    const text = readText(target) ?? '';
    try {
        return { path: target, ...parseMemoryCuratedText(text), problems: [] };
    } catch (e) {
        return { path: target, sections: [], factEntries: [], problems: [problemOf(target, e)] };
    }
}

/** [host]'s candidates of [quest] (default this machine's), read (empty when missing). */
export function readMemoryCandidates(context: PomContext, quest: string, host: string = context.host):
    { path: string; entries: MemoryCandidate[]; problems: JournalProblem[] } {
    const target = memoryFile(context, quest, candidatesFileName(host));
    const text = readText(target) ?? '';
    try {
        return { path: target, entries: parseMemoryCandidatesText(text), problems: [] };
    } catch (e) {
        return { path: target, entries: [], problems: [problemOf(target, e)] };
    }
}

// ── Pure edits of the text ──────────────────────────────────────────────────────────────────────────────────────

const escapeRegex = (s: string): string => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/**
 * [text] with the body under `## [heading]` replaced by [content] (the first heading of that text, any level, outside
 * fenced code; the section ends at the next heading of the same or a higher level outside fenced code, so a `##` line
 * in a code block stays part of its section); without that heading, a new `## ` section at the end. Only the
 * section's lines change. (The extension's `replaceSection` does not know fences and cuts such a section in two.)
 */
export function withMemorySection(text: string, heading: string, content: string): string {
    const normalized = heading.replace(/^#+\s*/, '').trim();
    if (!text) return `## ${normalized}\n\n${content.trimEnd()}\n`;
    const lines = text.split(/\r?\n/);
    // Which lines are inside fenced code.
    const fenced: boolean[] = [];
    let fence: string | null = null;
    for (const line of lines) {
        const f = fenceLine.exec(line);
        if (fence !== null) {
            fenced.push(true);
            if (f !== null && f[1][0] === fence[0] && f[1].length >= fence.length) fence = null;
        } else if (f !== null) {
            fenced.push(true);
            fence = f[1];
        } else fenced.push(false);
    }
    const headingRegex = new RegExp(`^(#{1,6})\\s+${escapeRegex(normalized)}\\s*$`, 'i');
    const start = lines.findIndex((l, i) => !fenced[i] && headingRegex.test(l));
    if (start < 0) return `${text}${text.endsWith('\n') ? '' : '\n'}\n## ${normalized}\n\n${content.trimEnd()}\n`;
    const level = (headingRegex.exec(lines[start]) as RegExpExecArray)[1].length;
    const sameOrHigher = new RegExp(`^#{1,${level}}\\s+`);
    let end = lines.length;
    for (let i = start + 1; i < lines.length; i++) {
        if (!fenced[i] && sameOrHigher.test(lines[i])) {
            end = i;
            break;
        }
    }
    const next = [...lines.slice(0, start), lines[start], '', content.trimEnd(), '', ...lines.slice(end)].join('\n');
    return next.endsWith('\n') ? next : `${next}\n`;
}

/** A stamped entry: time, host, text. */
interface Stamped {
    readonly ts: string;
    readonly host: string;
    readonly text: string;
}

const entriesOf = (text: string): Stamped[] =>
    journalLines(text).map((l) => memoryEntry.exec(l)).filter((m): m is RegExpExecArray => m !== null).map((m) => ({ ts: m[1], host: m[2], text: m[3].trim() }));

/** [entries] deduplicated by time and text and sorted newest first, one bullet each, ending with a newline. */
function serialised(entries: readonly Stamped[]): string {
    const seen = new Map<string, Stamped>();
    for (const e of entries) if (!seen.has(`${e.ts}\u0000${e.text}`)) seen.set(`${e.ts}\u0000${e.text}`, e);
    const sorted = [...seen.values()].sort((a, b) => b.ts.localeCompare(a.ts));
    return sorted.length === 0 ? '' : `${sorted.map((e) => `- ${e.ts} [${e.host}] ${e.text}`).join('\n')}\n`;
}

/** The lines of [facts] as stamped entries: a line already stamped is kept, a plain one stamped [now] by [host]. */
function stampedLines(facts: readonly string[], now: string, host: string): Stamped[] {
    const out: Stamped[] = [];
    for (const raw of facts.flatMap((f) => f.split(/\r?\n/))) {
        const line = raw.trim();
        if (!line) continue;
        const m = memoryEntry.exec(line);
        if (m) out.push({ ts: m[1], host: m[2], text: m[3].trim() });
        else {
            const text = line.replace(/^[-*+]\s+/, '').trim();
            if (text) out.push({ ts: now, host, text });
        }
    }
    return out;
}

/**
 * A fact file's text with [facts] added: every stamped entry of the file and the new ones, deduplicated and newest
 * first (the extension's "prepend": lines that are no stamped entry are not kept).
 */
export function withMemoryFacts(text: string, facts: readonly string[], now: string, host: string): string {
    return serialised([...stampedLines(facts, now, host), ...entriesOf(text)]);
}

/** The text of a candidate entry: the prefix naming its session and curated file, then the fact. */
export function formatCandidateText(candidate: { session?: string; targetFile?: string; text: string }): string {
    const session = percentEncoded(candidate.session ?? '', true);
    const file = percentEncoded((candidate.targetFile ?? '').trim() || DEFAULT_MEMORY_FILE, false);
    return `{session=${session} file=${file}} ${candidate.text.trim()}`;
}

/** A candidates text with [facts] added, each naming [origin]'s session and curated file, merged newest first. */
export function withMemoryCandidates(text: string, facts: readonly string[], origin: { session?: string; targetFile?: string }, now: string, host: string): string {
    const fresh = stampedLines(facts, now, host).map((e) => ({
        ...e,
        text: candidatePrefix.test(e.text) ? e.text : formatCandidateText({ session: origin.session, targetFile: origin.targetFile, text: e.text }),
    }));
    return serialised([...fresh, ...entriesOf(text)]);
}

// ── Writing ─────────────────────────────────────────────────────────────────────────────────────────────────────

function commit(file: string, before: string | null, after: string, listener?: JournalWriteListener): JournalWriteResult {
    if (after === before) return { ok: true, path: file };
    try {
        writeFileAtomic(file, after);
    } catch (e) {
        return { ok: false, code: 'io', error: `${file} could not be written: ${(e as Error).message}`, path: file };
    }
    const result: JournalWriteResult = { ok: true, path: file, written: after };
    listener?.(result);
    return result;
}

/** Replaces the body under `## [heading]` of the curated file [file] of [quest] (created when missing). */
export function replaceMemorySection(
    context: PomContext,
    quest: string,
    file: string,
    heading: string,
    content: string,
    options: { readonly listener?: JournalWriteListener } = {},
): JournalWriteResult {
    const target = memoryFile(context, quest, file);
    const before = readText(target);
    return commit(target, before, withMemorySection(before ?? '', heading, content), options.listener);
}

/** Adds [facts] (one per line; stamped now by this host unless already stamped) to the fact file [file] of [quest]. */
export function addMemoryFacts(
    context: PomContext,
    quest: string,
    file: string,
    facts: readonly string[],
    options: { readonly now?: Date; readonly listener?: JournalWriteListener } = {},
): JournalWriteResult {
    const target = memoryFile(context, quest, file);
    const before = readText(target);
    return commit(target, before, withMemoryFacts(before ?? '', facts, (options.now ?? new Date()).toISOString(), context.host), options.listener);
}

/**
 * Adds extracted [facts] to this host's candidates file of [quest], each naming the session it was extracted in and
 * the curated file it is meant for (default `facts.md`); only this host writes its candidates file.
 */
export function addMemoryCandidates(
    context: PomContext,
    quest: string,
    facts: readonly string[],
    options: { readonly session?: string; readonly targetFile?: string; readonly now?: Date; readonly listener?: JournalWriteListener } = {},
): JournalWriteResult {
    const target = memoryFile(context, quest, candidatesFileName(context.host));
    const before = readText(target);
    const after = withMemoryCandidates(before ?? '', facts, { session: options.session, targetFile: options.targetFile }, (options.now ?? new Date()).toISOString(), context.host);
    return commit(target, before, after, options.listener);
}

/** Removes this host's candidates for which [drop] answers true (e.g. promoted into a curated file). */
export function removeMemoryCandidates(
    context: PomContext,
    quest: string,
    drop: (candidate: MemoryCandidate) => boolean,
    options: { readonly listener?: JournalWriteListener } = {},
): JournalWriteResult {
    const read = readMemoryCandidates(context, quest);
    if (read.problems.length > 0) return { ok: false, code: 'invalid', error: read.problems[0].message, path: read.path };
    const before = readText(read.path);
    const kept = read.entries.filter((c) => !drop(c)).map((c) => {
        const j = c.toJson() as Json;
        const text = j.targetFile !== undefined ? formatCandidateText({ session: j.session as string | undefined, targetFile: j.targetFile as string, text: String(j.text) }) : String(j.text);
        return { ts: String(j.ts), host: String(j.host), text };
    });
    return commit(read.path, before, serialised(kept), options.listener);
}

/** Deletes the memory file [file] of [quest]; a missing file is no error. */
export function deleteMemoryFile(context: PomContext, quest: string, file: string): JournalWriteResult {
    const target = memoryFile(context, quest, file);
    fs.rmSync(target, { force: true });
    return { ok: true, path: target };
}
