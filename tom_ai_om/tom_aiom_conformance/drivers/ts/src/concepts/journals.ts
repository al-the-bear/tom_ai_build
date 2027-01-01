/**
 * The POM journals written as Markdown entries, on the TypeScript side: the host trail, the Q&A journal, a curated
 * memory file, a memory candidates file and a review record. The host trail and the Q&A journal are read and appended
 * through tom_aiom_ts_api's `journals` module (their `append` edit cases); the others are read here, their edits skipped
 * until their module comes. Each file is parsed by its entry grammar (the
 * definition's doc comments, `tom_aiom_definition/lib/src/pom/journals.dart`) into the JSON form of its entries, and
 * each entry is read and checked with the generated class of `tom_aiom_ts`.
 *
 * The reader is strict: a line the grammar does not allow is refused (`parse`), an entry the generated class refuses
 * with the class's code at `/entries/<n>/...` (`/...` for a review record, one entry per file). A file read and
 * written without an edit is its text (the round-trip cases).
 */

import { AiomFormatError, AiomIssue, MemoryCandidate, MemoryCuratedSection, MemoryFactEntry, ReviewRecord } from 'tom_aiom_ts';
import { formatHostTrailEntry, JournalFormatError, parseHostTrailText, parseQaJournalText, qaJournalBlocksText } from 'tom_aiom_ts_api';

import { CaseEdit } from '../caseTable';
import { ConceptDocument, ConceptImplementation, ConformanceRejection } from '../runner';

type Json = Record<string, unknown>;

/** A generated entry class: read from its JSON form, checked, written back. */
interface EntryClass {
    fromJson(json: unknown): { toJson(): unknown; validate(): readonly AiomIssue[] };
}

/** The lines of [text]: a leading BOM dropped, `\r\n` read as `\n`. */
export function journalLines(text: string): string[] {
    return (text.startsWith('﻿') ? text.slice(1) : text).replace(/\r\n/g, '\n').split('\n');
}

function refuse(path: string, message: string): never {
    throw new ConformanceRejection('parse', path, message);
}

function checked(cls: EntryClass, json: Json, at: string): unknown {
    let entry: { toJson(): unknown; validate(): readonly AiomIssue[] };
    try {
        entry = cls.fromJson(json);
    } catch (e) {
        if (e instanceof AiomFormatError) { throw new ConformanceRejection(e.code, `${at}${e.path}`, e.detail); }
        throw e;
    }
    const issues = entry.validate();
    if (issues.length > 0) { throw new ConformanceRejection(issues[0].code, `${at}${issues[0].path}`, issues[0].message); }
    return entry.toJson();
}

/** A Markdown journal concept: [parse] turns a file's text into its JSON form. */
export class JournalConcept implements ConceptImplementation {
    constructor(private readonly parse: (text: string) => unknown) {}

    read(text: string): ConceptDocument {
        const json = this.parse(text);
        return {
            toJson: () => json,
            applyEdit: (_edit: CaseEdit) => { throw new Error('the journals have no writer yet'); },
            write: () => text,
        };
    }

    /** Only reading and writing back unchanged: edits come with the journal writers. */
    supports(op: string): boolean {
        return op !== 'edit';
    }
}

const str = (v: unknown): v is string => typeof v === 'string';

// ── The host trail and the Q&A journal: tom_aiom_ts_api's `journals` ──────────────────────────────────────────────

/** A journal read by the API's strict parser: its grammar errors and refused entries are the case's rejections. */
function apiParse(parse: () => unknown[]): Json {
    try {
        return { entries: parse().map((e) => (e as { toJson(): unknown }).toJson()) };
    } catch (e) {
        if (e instanceof JournalFormatError) { throw new ConformanceRejection(e.code, e.pointer, e.message); }
        throw e;
    }
}

/** A host trail file (`trail.<host>.md`) as `{entries: [HostTrailEntry]}`. */
export const parseHostTrail = (text: string): Json => apiParse(() => parseHostTrailText(text));

/** A Q&A journal (`qa.<host>.<quest>.md`) as `{entries: [QaJournalEntry]}`; [host] (the file name's) fills an entry without one. */
export const parseQaJournal = (text: string, host = ''): Json => apiParse(() => parseQaJournalText(text, host));

/**
 * An append-only journal through tom_aiom_ts_api: its one edit is `append` at `/entries`, the entry's text added at
 * the end of the file as the API's writer appends it ([appendText]); the file is read again and must hold it.
 */
export class AppendJournalConcept implements ConceptImplementation {
    constructor(private readonly parse: (text: string) => Json, private readonly appendText: (entry: Json) => string) {}

    read(text: string): ConceptDocument {
        let current = text;
        let json = this.parse(text);
        return {
            toJson: () => json,
            applyEdit: (edit: CaseEdit) => {
                if (edit.op !== 'append' || edit.path !== '/entries') {
                    throw new ConformanceRejection('editUnsupported', edit.path, `${edit.op} at ${edit.path}: a journal is only appended to`);
                }
                const next = current + this.appendText(edit.value as Json);
                json = this.parse(next);
                current = next;
            },
            write: () => current,
        };
    }
}

// ── Memory ──────────────────────────────────────────────────────────────────────────────────────────────────────

const ISO = String.raw`\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})`;
const memoryEntry = new RegExp(String.raw`^-\s+(${ISO})\s+\[([^\]]*)\]\s+(.+)$`);
const candidatePrefix = /^\{session=(\S*) file=([^}]+)\}\s+(.*)$/;
const fenceLine = /^\s{0,3}(```+|~~~+)/;
const percentDecoded = (v: string): string => v.replace(/%([0-9A-Fa-f]{2})/g, (_m, h: string) => String.fromCharCode(parseInt(h, 16)));

/** A memory candidates file (`candidates.<host>.md`) as `{entries: [MemoryCandidate]}`. */
export function parseMemoryCandidates(text: string): Json {
    const entries: unknown[] = [];
    const lines = journalLines(text);
    for (let n = 0; n < lines.length; n++) {
        const line = lines[n];
        if (line.trim() === '') { continue; }
        const at = `/entries/${entries.length}`;
        const m = memoryEntry.exec(line);
        if (m === null) { refuse(at, `line ${n + 1}: not \`- <time> [<host>] <text>\``); }
        const json: Json = { ts: m[1], host: m[2] };
        const p = candidatePrefix.exec(m[3].trim());
        if (p !== null) {
            const session = percentDecoded(p[1]);
            if (session !== '') { json.session = session; }
            json.targetFile = percentDecoded(p[2]).trim();
            json.text = p[3].trim();
        } else {
            json.text = m[3].trim();
        }
        entries.push(checked(MemoryCandidate, json, at));
    }
    return { entries };
}

/** A curated memory file as `{sections: [MemoryCuratedSection], factEntries: [MemoryFactEntry]}`. */
export function parseMemoryCurated(text: string): Json {
    const sections: unknown[] = [];
    const facts: unknown[] = [];
    let heading: string | null = null;
    let body: string[] = [];
    let fence: string | null = null;
    const counts = new Map<string, number>();
    const flush = () => {
        if (heading === null && !body.some((l) => l.trim() !== '')) { return; }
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
            if (f !== null && f[1][0] === fence[0] && f[1].length >= fence.length) { fence = null; }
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
        if (m !== null) {
            facts.push(checked(MemoryFactEntry, { ts: m[1], host: m[2], text: m[3].trim() }, `/factEntries/${facts.length}`));
        }
    }
    flush();
    return { sections, factEntries: facts };
}

// ── Review records ──────────────────────────────────────────────────────────────────────────────────────────────

const CHECKS = ['completeness', 'correctness', 'analysis', 'tests', 'documentation', 'scope', 'commits'];
const reviewTitle = /^# Review round ([1-9]\d*) of (\S+)$/;
const reviewQuest = /^- \*\*Quest:\*\* (.+)$/;
const reviewVerdict = /^- \*\*Verdict:\*\* (.+)$/;
const reviewRecorded = /^- \*\*Recorded:\*\* (\S+?)(?: by (.+))?$/;
const reviewRange = /^- `([^`]+)` \((branch|main)(?: ([^)]+))?\): `([0-9a-f]*)\.\.([0-9a-f]*)`, (\d+) commits?(?:, (\d+) by others)?$/;
const reviewRow = /^\| ([1-7]) \| (\w+) \| (passed|failed|n\/a|—) \| (.*) \|$/;
const reviewFinding = /^- \*\*(R[1-9]\d*-[1-9]\d*)\*\* \((blocking|advisory)((?:, [^,)]+)*)\): (.*)$/;
const reviewChange = /^ {2}- Required change: (.*)$/;
const reviewEarlier = /^- \*\*(R[1-9]\d*-[1-9]\d*)\*\* (fixed|still open): (.*)$/;

/** A review record (`review-<round>.md`) as a `ReviewRecord`. */
export function parseReviewRecord(text: string): unknown {
    const lines = journalLines(text);
    const need = (n: number, rx: RegExp, field: string): RegExpExecArray => {
        const m = n < lines.length ? rx.exec(lines[n]) : null;
        if (m === null) { refuse(`/${field}`, `line ${n + 1}: not the ${field} line`); }
        return m;
    };
    const title = need(0, reviewTitle, 'round');
    const quest = need(2, reviewQuest, 'quest');
    const verdict = need(3, reviewVerdict, 'verdict');
    const recorded = need(4, reviewRecorded, 'at');
    const record: Json = { unit: title[2], quest: quest[1], round: Number(title[1]), verdict: verdict[1], at: recorded[1] };
    if (recorded[2] !== undefined) { record.by = recorded[2]; }
    const ranges: Json[] = [];
    const checks: Json[] = [];
    const findings: Json[] = [];
    const earlier: Json[] = [];
    let section: string | null = null;
    for (let n = 5; n < lines.length; n++) {
        const line = lines[n];
        if (line.startsWith('## ')) {
            section = line.slice(3);
            continue;
        }
        if (line.trim() === '') { continue; }
        if (section === 'Ranges') {
            const m = reviewRange.exec(line);
            if (m !== null) {
                const r: Json = { repository: m[1], on: m[2] };
                if (m[3] !== undefined) { r.branch = m[3]; }
                Object.assign(r, { from: m[4], to: m[5], commits: Number(m[6]) });
                if (m[7] !== undefined) { r.byOthers = Number(m[7]); }
                ranges.push(r);
                continue;
            }
            if (line === '- (none recorded)') { continue; }
        } else if (section === 'Checks') {
            const m = reviewRow.exec(line);
            if (m !== null && CHECKS.includes(m[2])) {
                const row: Json = { check: m[2] };
                if (m[3] !== '—') { row.result = m[3]; }
                const note = m[4].replace(/\\\|/g, '|').trim();
                if (note !== '') { row.note = note; }
                checks.push(row);
                continue;
            }
            if (line === '| # | Check | Result | Note |' || line === '| --- | --- | --- | --- |') { continue; }
        } else if (section === 'Findings') {
            const m = reviewFinding.exec(line);
            if (m !== null) {
                const parts = m[3].split(',').map((p) => p.trim()).filter((p) => p !== '');
                const check = parts.length > 0 && CHECKS.includes(parts[parts.length - 1]) ? parts.pop() : undefined;
                const f: Json = { id: m[1], severity: m[2] };
                if (parts.length > 0) { f.repository = parts.join(', '); }
                if (check !== undefined) { f.check = check; }
                f.text = m[4];
                findings.push(f);
                continue;
            }
            const c = reviewChange.exec(line);
            if (c !== null && findings.length > 0) {
                findings[findings.length - 1].change = c[1];
                continue;
            }
            if (line === '- none') { continue; }
        } else if (section === 'Earlier findings') {
            const m = reviewEarlier.exec(line);
            if (m !== null) {
                earlier.push({ id: m[1], status: m[2], text: m[3] });
                continue;
            }
        }
        refuse('', `line ${n + 1}: a line the ${section ?? 'record'} section does not allow`);
    }
    record.ranges = ranges;
    record.checks = checks;
    record.findings = findings;
    if (earlier.length > 0) { record.earlierFindings = earlier; }
    return checked(ReviewRecord, record, '');
}

/** The Markdown journal concepts, by concept name. */
export function journalConcepts(): Array<[string, ConceptImplementation]> {
    return [
        ['host_trail', new AppendJournalConcept(parseHostTrail, (entry) => formatHostTrailEntry(entry))],
        ['qa_journal', new AppendJournalConcept((text) => parseQaJournal(text), (entry) => qaJournalBlocksText([entry]))],
        ['memory_curated', new JournalConcept(parseMemoryCurated)],
        ['memory_candidates', new JournalConcept(parseMemoryCandidates)],
        ['review_record', new JournalConcept(parseReviewRecord)],
    ];
}
