/**
 * The `journals` module: the host trail (`history/trail.<host>.md`) and the Q&A journal (`qa.<host>.<quest>.md`),
 * append-only with one writer per host; and the Q&A trail (`question_and_answers/*.qa.yaml`), one file per ask and per
 * answer, created exclusively and completed in place atomically, rewritten only by the host that wrote it.
 *
 * One writer per host: a host appends only to its own files (the context's host); an entry naming another host is
 * refused (`notOwnHost`), and so is a Q&A trail record another host wrote. A reader never throws: a file that does
 * not read is returned with its problems (path, line, pointer, message). The formats are the extension's
 * (src/services/hostTrail.ts, src/utils/qaJournal.ts, src/utils/qaTrail.ts) and the definition's entry grammars
 * (tom_aiom_definition `pom/journals.dart`, `pom/journal_records.dart`).
 */

import * as fs from 'fs';
import * as path from 'path';

import { AiomFormatError, AiomIssue, HostTrailEntry, QaJournalEntry, QaTrail } from 'tom_aiom_ts';
import { parse as parseYaml, stringify as stringifyYaml } from 'yaml';

import { PomContext } from './context';
import { writeFileAtomic } from './files';

type Json = Record<string, unknown>;

/** A problem of a read journal: where (the file, its 1-based line when known, the JSON Pointer) and what. */
export interface JournalProblem {
    readonly path: string;
    readonly line: number | null;
    readonly code: string;
    readonly pointer: string;
    readonly message: string;
}

/** A journal that does not follow its grammar, or an entry its generated class refuses. */
export class JournalFormatError extends Error {
    constructor(readonly code: string, readonly pointer: string, message: string, readonly line: number | null = null) {
        super(message);
    }
}

/** What a journal write did; or why it was refused. */
export interface JournalWriteResult {
    readonly ok: boolean;
    /** `notOwnHost`, `invalid`, `missing`, `exists`, `io`. */
    readonly code?: string;
    readonly error?: string;
    /** The file written (or that would have been). */
    readonly path: string;
    /** The text appended or written; absent when nothing was written. */
    readonly written?: string;
}

/** The host's listener: called with every journal write that changed a file (DP-part-ts-api-2). */
export type JournalWriteListener = (result: JournalWriteResult) => void;

const refused = (file: string, code: string, error: string): JournalWriteResult => ({ ok: false, code, error, path: file });

/** The lines of [text]: a leading BOM dropped, `\r\n` read as `\n`. */
export function journalLines(text: string): string[] {
    return (text.startsWith('\uFEFF') ? text.slice(1) : text).replace(/\r\n/g, '\n').split('\n');
}

interface EntryClass<T> {
    fromJson(json: unknown): T;
}

/** [json] read with [cls] and checked; a refusal is thrown as a JournalFormatError at [at]. */
function checkedEntry<T>(cls: EntryClass<T>, json: Json, at: string): T {
    let entry: T;
    try {
        entry = cls.fromJson(json);
    } catch (e) {
        if (e instanceof AiomFormatError) throw new JournalFormatError(e.code, `${at}${e.path}`, e.detail || e.message);
        throw e;
    }
    const issues = (entry as unknown as { validate(): readonly AiomIssue[] }).validate();
    if (issues.length > 0) throw new JournalFormatError(issues[0].code, `${at}${issues[0].path}`, issues[0].message);
    return entry;
}

const str = (v: unknown): v is string => typeof v === 'string';

function readText(file: string): string | null {
    try {
        return fs.readFileSync(file, 'utf8');
    } catch {
        return null;
    }
}

/** The quest folder of [quest]. */
const questFolderOf = (context: PomContext, quest: string): string => path.join(context.aiFolder, 'quests', quest);

// ── The host trail ──────────────────────────────────────────────────────────────────────────────────────────────

const TRAIL_MARK = '<!--tom-trail-';
const TRAIL_TURN = `${TRAIL_MARK}turn `;
const TRAIL_PROMPT = `${TRAIL_MARK}prompt-->`;
const TRAIL_ANSWER = `${TRAIL_MARK}answer-->`;
const TRAIL_END = `${TRAIL_MARK}end-->`;
const trailHead = /^<!--tom-trail-turn (\{.*\})-->$/;
const trailEscaped = /^(\\*)<!--tom-trail-/;
const TRAIL_KEYS = ['id', 'time', 'host', 'session', 'profile', 'model'];
const trailUnescape = (line: string): string => (trailEscaped.test(line) && line.startsWith('\\') ? line.slice(1) : line);
const trailEscape = (text: string): string => text.split('\n').map((l) => (trailEscaped.test(l) ? `\\${l}` : l)).join('\n');

/** The file of [host]'s trail of [quest]; default this machine's host. */
export const hostTrailFile = (context: PomContext, quest: string, host: string = context.host): string =>
    path.join(questFolderOf(context, quest), 'history', `trail.${host}.md`);

/** The quest's history watermark (written by the history build). */
export const historyWatermarkFile = (context: PomContext, quest: string): string => path.join(questFolderOf(context, quest), 'history', 'history.watermark.json');

/**
 * A host trail text as its entries, strictly by the grammar: a line outside an entry block, a header that does not
 * read, a block without its markers refuse the file (`parse`); an entry the class refuses, its code.
 *
 * With [problems] (a reader's), a damaged block or a run of lines outside the blocks is not fatal: it goes into the list
 * (its code, pointer, line) and reading goes on at the next entry's header.
 */
export function parseHostTrailText(text: string, problems?: JournalProblem[]): HostTrailEntry[] {
    const lines = journalLines(text);
    const entries: HostTrailEntry[] = [];
    let i = 0;
    const isTurn = (line: string): boolean => line.startsWith(TRAIL_TURN);
    while (i < lines.length) {
        const m = trailHead.exec(lines[i]);
        if (m === null) {
            if (lines[i].trim() !== '') {
                const error = new JournalFormatError('parse', '', `line ${i + 1}: a line outside an entry block`, i + 1);
                if (problems === undefined) throw error;
                // A run of stray lines is one problem (its first line); reading goes on at the next entry's header.
                problems.push({ path: '', line: i + 1, code: error.code, pointer: error.pointer, message: error.message });
                while (i < lines.length && trailHead.exec(lines[i]) === null) i++;
                continue;
            }
            i++;
            continue;
        }
        if (problems === undefined) {
            i = hostTrailBlock(lines, i, m[1], entries);
            continue;
        }
        try {
            i = hostTrailBlock(lines, i, m[1], entries);
        } catch (e) {
            if (!(e instanceof JournalFormatError)) throw e;
            problems.push({ path: '', line: e.line ?? i + 1, code: e.code, pointer: e.pointer, message: e.message });
            i++;
            while (i < lines.length && !isTurn(lines[i])) i++;
        }
    }
    return entries;
}

/** The entry whose header (JSON [headJson]) is line [i] of [lines], added to [entries]; answers the next line. */
function hostTrailBlock(lines: string[], i: number, headJson: string, entries: HostTrailEntry[]): number {
    const isTurn = (line: string): boolean => line.startsWith(TRAIL_TURN);
    const at = `/entries/${entries.length}`;
    let head: unknown;
    try {
        head = JSON.parse(headJson);
    } catch {
        throw new JournalFormatError('parse', at, `line ${i + 1}: the header JSON does not parse`, i + 1);
    }
    if (head === null || typeof head !== 'object' || Array.isArray(head)) throw new JournalFormatError('parse', at, `line ${i + 1}: the header is no JSON object`, i + 1);
    const h = head as Json;
    let j = i + 1;
    while (j < lines.length && lines[j] !== TRAIL_PROMPT && !isTurn(lines[j])) j++;
    if (j >= lines.length || lines[j] !== TRAIL_PROMPT) throw new JournalFormatError('parse', at, `line ${i + 1}: no prompt marker`, i + 1);
    j++;
    const prompt: string[] = [];
    while (j < lines.length && lines[j] !== TRAIL_ANSWER && lines[j] !== TRAIL_END && !isTurn(lines[j])) prompt.push(trailUnescape(lines[j++]));
    if (j >= lines.length || lines[j] !== TRAIL_ANSWER) throw new JournalFormatError('parse', at, `line ${i + 1}: no answer marker`, i + 1);
    j++;
    const answer: string[] = [];
    while (j < lines.length && lines[j] !== TRAIL_END && !isTurn(lines[j])) answer.push(trailUnescape(lines[j++]));
    if (j >= lines.length || lines[j] !== TRAIL_END) throw new JournalFormatError('parse', at, `line ${i + 1}: no end marker`, i + 1);
    const json: Json = {};
    for (const k of TRAIL_KEYS) if (str(h[k])) json[k] = h[k];
    json.prompt = prompt.join('\n');
    json.answer = answer.join('\n');
    entries.push(checkedEntry(HostTrailEntry, json, at));
    return j + 1;
}

/** One entry as its block: the header, the reader's title line, the markers, then a blank line. */
export function formatHostTrailEntry(entry: HostTrailEntry | Json): string {
    const e = (entry instanceof HostTrailEntry ? entry.toJson() : entry) as Json;
    const head = { id: e.id, time: e.time, host: e.host, session: e.session, profile: e.profile, model: e.model };
    // `--` cannot end the comment early: written `-\u002d`.
    const json = JSON.stringify(head).replace(/--/g, '-\\u002d');
    const title = [e.time, e.session, e.model].filter((x) => x).join(' · ');
    return [`${TRAIL_TURN}${json}-->`, `### ${String(title).replace(/\n/g, ' ')}`, TRAIL_PROMPT, trailEscape(String(e.prompt ?? '')), TRAIL_ANSWER, trailEscape(String(e.answer ?? '')), TRAIL_END, '', ''].join('\n');
}

/** A journal file as read: its entries (empty when it does not read) and its problems. */
export interface JournalRead<T> {
    readonly path: string;
    readonly entries: T[];
    readonly problems: readonly JournalProblem[];
}

/**
 * A journal file read block by block: the entries that read, and a problem for each damaged block (the reader goes on
 * at the next block, as the extension's readers always did), or for the file when it does not read at all.
 */
function readJournal<T>(file: string, parse: (text: string, problems: JournalProblem[]) => T[]): JournalRead<T> {
    const text = readText(file);
    if (text === null) return { path: file, entries: [], problems: [] };
    try {
        const problems: JournalProblem[] = [];
        const entries = parse(text, problems);
        return { path: file, entries, problems: problems.map((p) => ({ ...p, path: file })) };
    } catch (e) {
        if (!(e instanceof JournalFormatError)) throw e;
        return { path: file, entries: [], problems: [{ path: file, line: e.line, code: e.code, pointer: e.pointer, message: e.message }] };
    }
}

/** [host]'s trail of [quest] (default this machine's); a missing file has no entries. */
export const readHostTrail = (context: PomContext, quest: string, host: string = context.host): JournalRead<HostTrailEntry> =>
    readJournal(hostTrailFile(context, quest, host), (text, problems) => parseHostTrailText(text, problems));

/** Every host's trail of [quest], by host. */
export function readHostTrails(context: PomContext, quest: string): Map<string, JournalRead<HostTrailEntry>> {
    const out = new Map<string, JournalRead<HostTrailEntry>>();
    let names: string[] = [];
    try {
        names = fs.readdirSync(path.join(questFolderOf(context, quest), 'history'));
    } catch {
        return out;
    }
    for (const name of names.sort()) {
        const m = /^trail\.([^.]+)\.md$/.exec(name);
        if (m) out.set(m[1], readHostTrail(context, quest, m[1]));
    }
    return out;
}

/** The history watermark's time of each host; undefined when there is no readable watermark. */
export function readWatermarkHosts(context: PomContext, quest: string): Record<string, string> | undefined {
    try {
        const raw = JSON.parse(fs.readFileSync(historyWatermarkFile(context, quest), 'utf8')) as { hosts?: unknown };
        if (!raw || typeof raw.hosts !== 'object' || raw.hosts === null || Array.isArray(raw.hosts)) return undefined;
        return Object.fromEntries(Object.entries(raw.hosts as Json).filter((e): e is [string, string] => str(e[1])));
    } catch {
        return undefined;
    }
}

/** Whether the watermark covers [entry]: its time is at or before its host's watermark time. */
function coveredByWatermark(entry: { host: string; time: string }, hosts: Record<string, string> | undefined): boolean {
    const at = hosts?.[entry.host];
    if (!at) return false;
    const mark = Date.parse(at);
    const time = Date.parse(entry.time);
    return Number.isFinite(mark) && Number.isFinite(time) && time <= mark;
}

/**
 * Appends [entry] to this host's trail of [quest] (created when missing), then, with `maxEntries`, trims the file to
 * that many turns removing only the oldest the history watermark covers. An entry naming another host is refused.
 */
export function appendHostTrailEntry(
    context: PomContext,
    quest: string,
    entry: HostTrailEntry | Json,
    options: { readonly maxEntries?: number; readonly listener?: JournalWriteListener } = {},
): JournalWriteResult {
    const file = hostTrailFile(context, quest);
    const json = (entry instanceof HostTrailEntry ? entry.toJson() : { ...entry }) as Json;
    if (json.host !== context.host) return refused(file, 'notOwnHost', `the entry names host ${String(json.host)}; ${context.host} appends only to its own trail`);
    try {
        checkedEntry(HostTrailEntry, json, '');
    } catch (e) {
        if (e instanceof JournalFormatError) return refused(file, 'invalid', `${e.pointer || '/'}: ${e.message}`);
        throw e;
    }
    const block = formatHostTrailEntry(json);
    try {
        fs.mkdirSync(path.dirname(file), { recursive: true });
        fs.appendFileSync(file, block, 'utf8');
    } catch (e) {
        return refused(file, 'io', `${file} could not be written: ${(e as Error).message}`);
    }
    if (options.maxEntries !== undefined) trimHostTrail(context, quest, options.maxEntries);
    const result: JournalWriteResult = { ok: true, path: file, written: block };
    options.listener?.(result);
    return result;
}

/**
 * Trims this host's trail of [quest] to [maxEntries] turns, removing only the oldest ones the history watermark covers
 * (a turn not yet in the history is never lost). Answers the number removed.
 */
export function trimHostTrail(context: PomContext, quest: string, maxEntries: number): number {
    const file = hostTrailFile(context, quest);
    const read = readHostTrail(context, quest);
    const max = Math.max(1, Math.floor(maxEntries));
    if (read.problems.length > 0 || read.entries.length <= max) return 0;
    const hosts = readWatermarkHosts(context, quest);
    if (!hosts) return 0;
    let drop = 0;
    while (drop < read.entries.length - max && coveredByWatermark(read.entries[drop], hosts)) drop++;
    if (drop === 0) return 0;
    writeFileAtomic(file, read.entries.slice(drop).map((e) => formatHostTrailEntry(e)).join(''));
    return drop;
}

// ── The Q&A journal ─────────────────────────────────────────────────────────────────────────────────────────────

const qaMeta = /^<!-- qa (\{.*\}) -->$/;
const qaSection = /^#### (.+)$/;
const qaQuestion = /^Question (\d+)$/;
const QA_STRINGS = ['id', 'kind', 'time', 'host', 'session', 'run', 'queueItemId', 'tool', 'title', 'questionId', 'source', 'answerId'];
const QA_META_KEYS = ['session', 'run', 'queueItemId', 'tool', 'title', 'choices', 'questionId', 'source', 'answerId', 'suggestedPrompts', 'suggestedTodos'];
const QA_LISTS = ['choices', 'suggestedPrompts', 'suggestedTodos'];
const qaUnquote = (line: string): string => (line === '>' ? '' : line.startsWith('> ') ? line.slice(2) : line.slice(1));
const QA_KIND_LABEL: Record<string, string> = { question: 'Question', answer: 'Answer', answerGiven: 'Answer given', decision: 'Process decision' };

/** The file of [host]'s Q&A journal of [quest]; default this machine's host. */
export const qaJournalFile = (context: PomContext, quest: string, host: string = context.host): string =>
    path.join(questFolderOf(context, quest), `qa.${host}.${quest}.md`);

/** The preamble written once, when a host's journal file is created. */
export function qaJournalHeader(quest: string, host: string): string {
    return [
        `# Q&A — ${quest} (${host})`,
        '',
        `The questions asked of the user on ${host} with the answers, the answers agents gave`,
        'with tomAi_answerUser and the process decisions, one block each, appended in time order.',
        'The Q&A editor (`@T: Questions and Answers`) shows every host\'s journal of the quest together.',
        '',
        '',
    ].join('\n');
}

/**
 * A Q&A journal text as its entries; [host] (the file name's) fills an entry without one. Strict: a metadata line that
 * does not read, or an entry the class refuses, refuses the text. With [problems] (a reader's), such a block goes into
 * the list instead and the others are read.
 */
export function parseQaJournalText(text: string, host = '', problems?: JournalProblem[]): QaJournalEntry[] {
    const blocks: Json[] = [];
    let current: Json | null = null;
    let label: string | null = null;
    let content: string[] | null = null;
    const close = (): void => {
        if (current !== null && label !== null && content !== null) {
            const value = content.join('\n');
            const q = qaQuestion.exec(label);
            if (q !== null) {
                const questions = (current.questions as Array<string | null> | undefined) ?? [];
                const n = Number(q[1]) - 1;
                while (questions.length <= n) questions.push(null);
                questions[n] = value;
                current.questions = questions;
            } else if (label === 'Answer') current.answer = value;
            else if (label === "User's question") current.userQuestion = value;
            else if (label === 'Details') current.details = value;
        }
        label = null;
        content = null;
    };
    const lines = journalLines(text);
    for (let n = 0; n < lines.length; n++) {
        const line = lines[n];
        const m = qaMeta.exec(line);
        if (m !== null) {
            close();
            let meta: unknown;
            try {
                meta = JSON.parse(m[1]);
            } catch {
                meta = undefined;
            }
            if (meta === null || meta === undefined || typeof meta !== 'object' || Array.isArray(meta)) {
                const message = `line ${n + 1}: ${meta === undefined ? 'the metadata JSON does not parse' : 'the metadata is no JSON object'}`;
                if (problems === undefined) throw new JournalFormatError('parse', `/entries/${blocks.length}`, message, n + 1);
                // The damaged block is left out: its lines up to the next metadata line are not read.
                problems.push({ path: '', line: n + 1, code: 'parse', pointer: `/entries/${blocks.length}`, message });
                current = null;
                continue;
            }
            const mm = meta as Json;
            const block: Json = {};
            for (const k of QA_STRINGS) if (str(mm[k])) block[k] = mm[k];
            for (const k of QA_LISTS) if (Array.isArray(mm[k])) block[k] = (mm[k] as unknown[]).filter(str);
            if (!str(block.host) || block.host === '') block.host = host;
            blocks.push(block);
            current = block;
            continue;
        }
        if (current === null) continue;
        const s = qaSection.exec(line);
        if (s !== null) {
            close();
            label = s[1].trim();
            content = [];
            continue;
        }
        if (label === null || content === null) continue;
        if (line.startsWith('>')) {
            (content as string[]).push(qaUnquote(line));
            continue;
        }
        if (line.trim() === '' && (content as string[]).length === 0) continue;
        close();
    }
    close();
    const entries: QaJournalEntry[] = [];
    blocks.forEach((b, i) => {
        if (Array.isArray(b.questions)) b.questions = (b.questions as Array<string | null>).map((q) => q ?? '');
        try {
            entries.push(checkedEntry(QaJournalEntry, b, `/entries/${i}`));
        } catch (e) {
            if (!(e instanceof JournalFormatError) || problems === undefined) throw e;
            problems.push({ path: '', line: e.line, code: e.code, pointer: e.pointer, message: e.message });
        }
    });
    return entries;
}

const quoteText = (text: string): string[] => text.replace(/\r\n/g, '\n').replace(/\n+$/, '').split('\n').map((l) => (l.length ? `> ${l}` : '>'));
const oneLine = (text: unknown, max = 160): string => {
    const t = String(text ?? '').replace(/\s+/g, ' ').trim();
    return t.length > max ? `${t.slice(0, max - 1)}…` : t;
};

/** One appendable block, ending in a blank line: the metadata line, the readable heading and facts, the sections. */
export function formatQaJournalEntry(entry: QaJournalEntry | Json): string {
    const b = (entry instanceof QaJournalEntry ? entry.toJson() : entry) as Json;
    const meta: Json = { id: b.id, kind: b.kind, time: b.time, host: b.host };
    for (const k of QA_META_KEYS) {
        const v = b[k];
        if (v === undefined || v === '' || (Array.isArray(v) && v.length === 0)) continue;
        meta[k] = v;
    }
    const metaJson = JSON.stringify(meta).replace(/</g, '\\u003c').replace(/>/g, '\\u003e');
    const lines = [`<!-- qa ${metaJson} -->`, `### ${String(b.time)} · ${QA_KIND_LABEL[String(b.kind)] ?? String(b.kind)}${b.title ? `: ${oneLine(b.title)}` : ''}`, ''];
    const facts = [
        b.tool ? `**Tool:** \`${String(b.tool)}\`` : '',
        b.session ? `**Session:** ${String(b.session)}` : '',
        b.run ? `**Run:** ${String(b.run)}` : '',
        b.queueItemId ? `**Queue item:** ${String(b.queueItemId)}` : '',
        b.questionId ? `**Answers:** ${String(b.questionId)}` : '',
        b.source ? `**Via:** ${String(b.source)}` : '',
    ].filter(Boolean);
    if (facts.length) lines.push(`- ${facts.join(' · ')}`);
    const list = (k: string, label: string, max: number): void => {
        const v = b[k];
        if (Array.isArray(v) && v.length) lines.push(`- **${label}:** ${v.map((c) => oneLine(c, max)).join(' / ')}`);
    };
    list('choices', 'Choices', 80);
    list('suggestedPrompts', 'Suggested prompts', 80);
    list('suggestedTodos', 'Suggested todos', 120);
    if (lines.length > 3) lines.push('');
    const section = (label: string, text: string): void => {
        lines.push(`#### ${label}`, '', ...quoteText(text), '');
    };
    ((b.questions as string[] | undefined) ?? []).forEach((q, i) => section(`Question ${i + 1}`, q));
    if (str(b.userQuestion)) section("User's question", b.userQuestion);
    if (str(b.answer)) section('Answer', b.answer);
    if (str(b.details)) section('Details', b.details);
    return `${lines.join('\n')}\n`;
}

/** The text appended for [entries]: their blocks, separated and followed by a blank line. */
export function qaJournalBlocksText(entries: ReadonlyArray<QaJournalEntry | Json>): string {
    return `${entries.map((e) => formatQaJournalEntry(e)).join('\n')}\n`;
}

/** [host]'s Q&A journal of [quest] (default this machine's). */
export function readQaJournal(context: PomContext, quest: string, host: string = context.host): JournalRead<QaJournalEntry> {
    return readJournal(qaJournalFile(context, quest, host), (text, problems) => parseQaJournalText(text, host, problems));
}

/** Every host's Q&A journal of [quest], by host. */
export function readQaJournals(context: PomContext, quest: string): Map<string, JournalRead<QaJournalEntry>> {
    const out = new Map<string, JournalRead<QaJournalEntry>>();
    let names: string[] = [];
    try {
        names = fs.readdirSync(questFolderOf(context, quest));
    } catch {
        return out;
    }
    const suffix = `.${quest}.md`;
    for (const name of names.sort()) {
        if (!name.startsWith('qa.') || !name.endsWith(suffix)) continue;
        const host = name.slice(3, name.length - suffix.length);
        if (host && !host.includes('.')) out.set(host, readQaJournal(context, quest, host));
    }
    return out;
}

/**
 * Appends [entries] to this host's Q&A journal of [quest], creating it with its preamble the first time. Every entry
 * must name this host and be valid, else nothing is appended.
 */
export function appendQaJournalEntries(
    context: PomContext,
    quest: string,
    entries: ReadonlyArray<QaJournalEntry | Json>,
    options: { readonly listener?: JournalWriteListener } = {},
): JournalWriteResult {
    const file = qaJournalFile(context, quest);
    const jsons = entries.map((e) => (e instanceof QaJournalEntry ? e.toJson() : { ...e }) as Json);
    for (const [i, json] of jsons.entries()) {
        if (json.host !== context.host) return refused(file, 'notOwnHost', `entry ${i} names host ${String(json.host)}; ${context.host} appends only to its own journal`);
        try {
            checkedEntry(QaJournalEntry, json, `/${i}`);
        } catch (e) {
            if (e instanceof JournalFormatError) return refused(file, 'invalid', `${e.pointer}: ${e.message}`);
            throw e;
        }
    }
    if (jsons.length === 0) return { ok: true, path: file };
    const head = fs.existsSync(file) ? '' : qaJournalHeader(quest, context.host);
    const text = `${head}${qaJournalBlocksText(jsons)}`;
    try {
        fs.mkdirSync(path.dirname(file), { recursive: true });
        fs.appendFileSync(file, text, 'utf8');
    } catch (e) {
        return refused(file, 'io', `${file} could not be written: ${(e as Error).message}`);
    }
    const result: JournalWriteResult = { ok: true, path: file, written: text };
    options.listener?.(result);
    return result;
}

// ── The Q&A trail ───────────────────────────────────────────────────────────────────────────────────────────────

export const QA_TRAIL_FOLDER = 'question_and_answers';
export const QA_TRAIL_EXTENSION = '.qa.yaml';
export const QA_TRAIL_DESCRIPTION_MAX = 60;
const QA_TRAIL_SCHEMA = 'json-schema/ai/qa-trail.schema.json';
const QA_TRAIL_ORDER = [
    'format', 'formatVersion', 'id', 'kind', 'status', 'quest', 'host', 'run', 'session', 'todo', 'queueItem', 'tool', 'time', 'title',
    'questions', 'choices', 'document', 'answer', 'userQuestion', 'text', 'suggestedPrompts', 'suggestedTodos',
];

/** The trail folder of [quest]. */
export const qaTrailFolder = (context: PomContext, quest: string): string => path.join(questFolderOf(context, quest), QA_TRAIL_FOLDER);

const pad = (n: number): string => String(n).padStart(2, '0');

/** `yyyymmdd_hhmmss` of [date] in local time. */
export function qaTrailTimestamp(date: Date): string {
    return `${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}_${pad(date.getHours())}${pad(date.getMinutes())}${pad(date.getSeconds())}`;
}

/** The description part of a name: letters, digits and `-` from [title], at most 60 characters. */
export function qaTrailDescription(title: string, fallback: string): string {
    const slug = title
        .replace(/ß/g, 'ss')
        .normalize('NFKD')
        .replace(/[\u0300-\u036f]/g, '')
        .replace(/[^A-Za-z0-9]+/g, '-')
        .replace(/^-+|-+$/g, '')
        .slice(0, QA_TRAIL_DESCRIPTION_MAX)
        .replace(/-+$/, '');
    return slug || fallback;
}

/**
 * The `$schema` line of a trail file in [dir]: the schema of the Tom root — the nearest folder above the REAL folder
 * (links resolved, e.g. a workspace folder's `_ai` mount) holding `.tom/tom_root.yaml`; a `.tom` without it (such as
 * `~/.tom`) is passed over — relative to the real file. Undefined without a root (no line).
 */
export function qaTrailSchemaLine(dir: string): string | undefined {
    let real: string;
    try {
        real = fs.realpathSync(dir);
    } catch {
        real = path.resolve(dir);
    }
    for (let cur = real; ; cur = path.dirname(cur)) {
        if (fs.existsSync(path.join(cur, '.tom', 'tom_root.yaml'))) {
            const rel = path.relative(real, path.join(cur, '.tom', QA_TRAIL_SCHEMA)).split(path.sep).join('/');
            return `# yaml-language-server: $schema=${rel}`;
        }
        if (path.dirname(cur) === cur) return undefined;
    }
}

/** A trail record's JSON form with its keys in the fixed order (unknown keys after them) and no empty values. */
export function orderedQaTrail(record: Json): Json {
    const out: Json = {};
    const put = (k: string): void => {
        const v = record[k];
        if (v !== undefined && !(Array.isArray(v) && v.length === 0)) out[k] = v;
    };
    QA_TRAIL_ORDER.forEach(put);
    Object.keys(record).filter((k) => !QA_TRAIL_ORDER.includes(k)).forEach(put);
    return out;
}

/** The text of a trail file: the schema line (when [head] is given) and the record, keys in order. */
export function renderQaTrail(record: QaTrail | Json, head?: string): string {
    const json = orderedQaTrail((record instanceof QaTrail ? record.toJson() : record) as Json);
    const body = stringifyYaml(json, { lineWidth: 0, blockQuote: 'literal' });
    return `${head ? `${head}\n` : ''}${body}`;
}

/** A trail text as its record, strictly: a text that is no YAML object is refused (`parse`), a refused record its code. */
export function parseQaTrailText(text: string): QaTrail {
    let json: unknown;
    try {
        json = parseYaml(text);
    } catch (e) {
        throw new JournalFormatError('parse', '', (e as Error).message.split('\n')[0]);
    }
    if (json === null || typeof json !== 'object' || Array.isArray(json)) throw new JournalFormatError('typeMismatch', '', 'expected an object');
    return checkedEntry(QaTrail, json as Json, '');
}

/** One trail file as read. */
export interface QaTrailRead {
    readonly path: string;
    readonly record: QaTrail | null;
    readonly problems: readonly JournalProblem[];
}

function readTrailFile(file: string): QaTrailRead {
    const text = readText(file);
    if (text === null) return { path: file, record: null, problems: [{ path: file, line: null, code: 'missing', pointer: '', message: `${file} does not exist` }] };
    try {
        return { path: file, record: parseQaTrailText(text), problems: [] };
    } catch (e) {
        if (!(e instanceof JournalFormatError)) throw e;
        return { path: file, record: null, problems: [{ path: file, line: e.line, code: e.code, pointer: e.pointer, message: e.message }] };
    }
}

/**
 * The order of two trail file names: the order the records were written. A name taken in the same second gets `-2`,
 * `-3`, ... ({@link writeQaTrailRecord}), so `<desc>` comes before `<desc>-2` and `<desc>-9` before `<desc>-10`; other
 * names compare by code points (a name starts with its time stamp).
 */
export function compareQaTrailFileNames(a: string, b: string): number {
    const stem = (n: string): string => (n.endsWith(QA_TRAIL_EXTENSION) ? n.slice(0, -QA_TRAIL_EXTENSION.length) : n);
    const sa = stem(a);
    const sb = stem(b);
    if (sa === sb) return 0;
    // Why the stems, not the names: `-` sorts before the extension's `.`, which put `<desc>-2` first.
    const counter = (s: string): { base: string; n: number } | undefined => {
        const m = /^(.*)-(\d+)$/.exec(s);
        return m ? { base: m[1], n: Number(m[2]) } : undefined;
    };
    const ca = counter(sa);
    const cb = counter(sb);
    if (cb && cb.base === sa && cb.n >= 2) return -1;
    if (ca && ca.base === sb && ca.n >= 2) return 1;
    if (ca && cb && ca.base === cb.base && ca.n !== cb.n) return ca.n - cb.n;
    return sa < sb ? -1 : 1;
}

const trailFiles = (dir: string): string[] => {
    try {
        return fs.readdirSync(dir).filter((n) => n.endsWith(QA_TRAIL_EXTENSION) && !n.startsWith('.')).sort(compareQaTrailFileNames);
    } catch {
        return [];
    }
};

/** Every file of [quest]'s trail (every host's), oldest first: by the record's time, then in the order written. */
export function readQaTrail(context: PomContext, quest: string): QaTrailRead[] {
    const dir = qaTrailFolder(context, quest);
    const reads = trailFiles(dir).map((n) => readTrailFile(path.join(dir, n)));
    const time = (r: QaTrailRead): string => r.record?.time ?? '';
    return reads.sort((a, b) => (time(a) < time(b) ? -1 : time(a) > time(b) ? 1 : compareQaTrailFileNames(path.basename(a.path), path.basename(b.path))));
}

/** The fields a new trail record is written from (format, version and status filled in). */
export type QaTrailDraft = Omit<Json, 'format' | 'formatVersion'> & { readonly id: string; readonly kind: 'question' | 'answer'; readonly title: string; readonly time: string };

/**
 * Writes a new trail record of this host as a file of its own, never over an existing one: created exclusively, a name
 * taken gets `-2`, `-3`, ... The name's time stamp is the record's time; a time that does not parse is `now` (default
 * the clock). With `maxFiles`, this host's oldest files past it are deleted. A draft naming another host is refused; an
 * invalid record writes nothing.
 */
export function writeQaTrailRecord(
    context: PomContext,
    quest: string,
    draft: QaTrailDraft,
    options: { readonly maxFiles?: number; readonly listener?: JournalWriteListener; readonly now?: Date } = {},
): JournalWriteResult {
    const dir = qaTrailFolder(context, quest);
    const record: Json = { format: 'tom-qa-trail', formatVersion: 1, quest, host: context.host, ...draft, status: draft.status ?? (draft.kind === 'answer' ? 'given' : 'open') };
    if (record.host !== context.host) return refused(dir, 'notOwnHost', `the record names host ${String(record.host)}; ${context.host} writes only its own`);
    try {
        checkedEntry(QaTrail, record, '');
    } catch (e) {
        if (e instanceof JournalFormatError) return refused(dir, 'invalid', `${e.pointer || '/'}: ${e.message}`);
        throw e;
    }
    fs.mkdirSync(dir, { recursive: true });
    const text = renderQaTrail(record, qaTrailSchemaLine(dir));
    const parsed = Date.parse(draft.time);
    const time = Number.isFinite(parsed) ? new Date(parsed) : (options.now ?? new Date());
    for (let n = 1; ; n++) {
        const file = path.join(dir, `${qaTrailTimestamp(time)}_${qaTrailDescription(draft.title, draft.kind)}${n > 1 ? `-${n}` : ''}${QA_TRAIL_EXTENSION}`);
        try {
            fs.writeFileSync(file, text, { flag: 'wx' });
        } catch (e) {
            if ((e as NodeJS.ErrnoException).code === 'EEXIST') continue;
            return refused(file, 'io', `${file} could not be written: ${(e as Error).message}`);
        }
        if (options.maxFiles !== undefined) pruneQaTrail(context, quest, options.maxFiles);
        const result: JournalWriteResult = { ok: true, path: file, written: text };
        options.listener?.(result);
        return result;
    }
}

/** The file of entry [id] this host wrote in [quest]'s trail, newest first; undefined when there is none. */
export function findQaTrailFile(context: PomContext, quest: string, id: string): string | undefined {
    const dir = qaTrailFolder(context, quest);
    for (const name of trailFiles(dir).reverse()) {
        const read = readTrailFile(path.join(dir, name));
        if (read.record?.id === id && read.record.host === context.host) return path.join(dir, name);
    }
    return undefined;
}

/**
 * Completes the trail record of entry [id] this host wrote: [patch] merged over it and written back to the same file
 * atomically. Another host's record is never rewritten (`missing`); an invalid result writes nothing.
 */
export function updateQaTrailRecord(
    context: PomContext,
    quest: string,
    id: string,
    patch: Json,
    options: { readonly listener?: JournalWriteListener } = {},
): JournalWriteResult {
    const file = findQaTrailFile(context, quest, id);
    if (file === undefined) return refused(qaTrailFolder(context, quest), 'missing', `${context.host} wrote no trail record ${id} in ${quest}`);
    const current = readTrailFile(file).record as QaTrail;
    const before = current.toJson() as Json;
    const next: Json = { ...before, ...patch, id: before.id, host: before.host, format: before.format, formatVersion: before.formatVersion };
    try {
        checkedEntry(QaTrail, next, '');
    } catch (e) {
        if (e instanceof JournalFormatError) return refused(file, 'invalid', `${e.pointer || '/'}: ${e.message}`);
        throw e;
    }
    const text = renderQaTrail(next, qaTrailSchemaLine(path.dirname(file)));
    try {
        writeFileAtomic(file, text);
    } catch (e) {
        return refused(file, 'io', `${file} could not be written: ${(e as Error).message}`);
    }
    const result: JournalWriteResult = { ok: true, path: file, written: text };
    options.listener?.(result);
    return result;
}

/** Deletes this host's oldest trail files of [quest] past [maxFiles] (by name). Answers how many went. */
export function pruneQaTrail(context: PomContext, quest: string, maxFiles: number): number {
    const dir = qaTrailFolder(context, quest);
    if (!(maxFiles >= 1)) return 0;
    const own = trailFiles(dir).filter((n) => readTrailFile(path.join(dir, n)).record?.host === context.host);
    let removed = 0;
    for (const name of own.slice(0, Math.max(0, own.length - Math.floor(maxFiles)))) {
        try {
            fs.unlinkSync(path.join(dir, name));
            removed++;
        } catch {
            // Gone meanwhile.
        }
    }
    return removed;
}
