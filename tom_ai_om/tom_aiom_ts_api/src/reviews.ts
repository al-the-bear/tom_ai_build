/**
 * Review records, part of the `records` module: `_ai/quests/<quest>/reviews/<unit>/review-<round>.md`, one file per
 * review round (the extension's utils/reviewRecords.ts `reviewFileText`, services/reviewTools.ts). Written whole
 * (plain rewrite, atomic) from the record's JSON form; read strictly by the record's grammar.
 */

import * as fs from 'fs';
import * as path from 'path';

import { ReviewRecord } from 'tom_aiom_ts';

import { PomContext } from './context';
import { writeFileAtomic } from './files';
import { JournalFormatError, journalLines, JournalProblem, JournalWriteListener, JournalWriteResult } from './journals';

type Json = Record<string, unknown>;

/** The checks of a review round, in their order. */
export const REVIEW_CHECKS: readonly string[] = ['completeness', 'correctness', 'analysis', 'tests', 'documentation', 'scope', 'commits'];

/** The folder of [unit]'s reviews in [quest]. */
export const reviewFolder = (context: PomContext, quest: string, unit: string): string => path.join(context.aiFolder, 'quests', quest, 'reviews', unit);

/** The record of round [round] of [unit]. */
export const reviewFile = (context: PomContext, quest: string, unit: string, round: number): string => path.join(reviewFolder(context, quest, unit), `review-${round}.md`);

const reviewTitle = /^# Review round ([1-9]\d*) of (\S+)$/;
const reviewQuest = /^- \*\*Quest:\*\* (.+)$/;
const reviewVerdict = /^- \*\*Verdict:\*\* (.+)$/;
const reviewRecorded = /^- \*\*Recorded:\*\* (\S+?)(?: by (.+))?$/;
const reviewRange = /^- `([^`]+)` \((branch|main)(?: ([^)]+))?\): `([0-9a-f]*)\.\.([0-9a-f]*)`, (\d+) commits?(?:, (\d+) by others)?$/;
const reviewRow = /^\| ([1-7]) \| (\w+) \| (passed|failed|n\/a|—) \| (.*) \|$/;
const reviewFinding = /^- \*\*(R[1-9]\d*-[1-9]\d*)\*\* \((blocking|advisory)((?:, [^,)]+)*)\): (.*)$/;
const reviewChange = /^ {2}- Required change: (.*)$/;
const reviewEarlier = /^- \*\*(R[1-9]\d*-[1-9]\d*)\*\* (fixed|still open): (.*)$/;

/** A review record's text as its record, strictly: a line the grammar does not allow refuses the file. */
export function parseReviewRecordText(text: string): ReviewRecord {
    const lines = journalLines(text);
    const need = (n: number, rx: RegExp, field: string): RegExpExecArray => {
        const m = n < lines.length ? rx.exec(lines[n]) : null;
        if (m === null) throw new JournalFormatError('parse', `/${field}`, `line ${n + 1}: not the ${field} line`, n + 1);
        return m;
    };
    const title = need(0, reviewTitle, 'round');
    const quest = need(2, reviewQuest, 'quest');
    const verdict = need(3, reviewVerdict, 'verdict');
    const recorded = need(4, reviewRecorded, 'at');
    const record: Json = { unit: title[2], quest: quest[1], round: Number(title[1]), verdict: verdict[1], at: recorded[1] };
    if (recorded[2] !== undefined) record.by = recorded[2];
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
        if (line.trim() === '') continue;
        if (section === 'Ranges') {
            const m = reviewRange.exec(line);
            if (m !== null) {
                const r: Json = { repository: m[1], on: m[2] };
                if (m[3] !== undefined) r.branch = m[3];
                Object.assign(r, { from: m[4], to: m[5], commits: Number(m[6]) });
                if (m[7] !== undefined) r.byOthers = Number(m[7]);
                ranges.push(r);
                continue;
            }
            if (line === '- (none recorded)') continue;
        } else if (section === 'Checks') {
            const m = reviewRow.exec(line);
            if (m !== null && REVIEW_CHECKS.includes(m[2])) {
                const row: Json = { check: m[2] };
                if (m[3] !== '—') row.result = m[3];
                const note = m[4].replace(/\\\|/g, '|').trim();
                if (note !== '') row.note = note;
                checks.push(row);
                continue;
            }
            if (line === '| # | Check | Result | Note |' || line === '| --- | --- | --- | --- |') continue;
        } else if (section === 'Findings') {
            const m = reviewFinding.exec(line);
            if (m !== null) {
                const parts = m[3].split(',').map((p) => p.trim()).filter((p) => p !== '');
                const check = parts.length > 0 && REVIEW_CHECKS.includes(parts[parts.length - 1]) ? parts.pop() : undefined;
                const f: Json = { id: m[1], severity: m[2] };
                if (parts.length > 0) f.repository = parts.join(', ');
                if (check !== undefined) f.check = check;
                f.text = m[4];
                findings.push(f);
                continue;
            }
            const c = reviewChange.exec(line);
            if (c !== null && findings.length > 0) {
                findings[findings.length - 1].change = c[1];
                continue;
            }
            if (line === '- none') continue;
        } else if (section === 'Earlier findings') {
            const m = reviewEarlier.exec(line);
            if (m !== null) {
                earlier.push({ id: m[1], status: m[2], text: m[3] });
                continue;
            }
        }
        throw new JournalFormatError('parse', '', `line ${n + 1}: a line the ${section ?? 'record'} section does not allow`, n + 1);
    }
    record.ranges = ranges;
    record.checks = checks;
    record.findings = findings;
    if (earlier.length > 0) record.earlierFindings = earlier;
    let parsed: ReviewRecord;
    try {
        parsed = ReviewRecord.fromJson(record);
    } catch (e) {
        const err = e as { code?: string; path?: string; detail?: string; message: string };
        throw new JournalFormatError(err.code ?? 'typeMismatch', err.path ?? '', err.detail || err.message);
    }
    const issues = parsed.validate();
    if (issues.length > 0) throw new JournalFormatError(issues[0].code, issues[0].path, issues[0].message);
    return parsed;
}

/** A review record's text from its JSON form, as the extension writes it. */
export function renderReviewRecord(record: ReviewRecord | Json): string {
    const r = (record instanceof ReviewRecord ? record.toJson() : record) as Json;
    const ranges = (r.ranges as Json[] | undefined) ?? [];
    const checks = (r.checks as Json[] | undefined) ?? [];
    const findings = (r.findings as Json[] | undefined) ?? [];
    const earlier = (r.earlierFindings as Json[] | undefined) ?? [];
    const lines = [
        `# Review round ${String(r.round)} of ${String(r.unit)}`,
        '',
        `- **Quest:** ${String(r.quest)}`,
        `- **Verdict:** ${String(r.verdict)}`,
        `- **Recorded:** ${String(r.at)}${r.by ? ` by ${String(r.by)}` : ''}`,
        '',
        '## Ranges',
        '',
        ...(ranges.length
            ? ranges.map((g) => {
                const commits = Number(g.commits ?? 0);
                return `- \`${String(g.repository)}\` (${String(g.on)}${g.branch ? ` ${String(g.branch)}` : ''}): \`${String(g.from)}..${String(g.to)}\`, ${commits} commit${commits === 1 ? '' : 's'}${g.byOthers ? `, ${String(g.byOthers)} by others` : ''}`;
            })
            : ['- (none recorded)']),
        '',
        '## Checks',
        '',
        '| # | Check | Result | Note |',
        '| --- | --- | --- | --- |',
        ...REVIEW_CHECKS.map((c, i) => {
            const row = checks.find((x) => x.check === c);
            return `| ${i + 1} | ${c} | ${String(row?.result ?? '—')} | ${String(row?.note ?? '').replace(/\|/g, '\\|').replace(/\n/g, ' ')} |`;
        }),
        '',
        '## Findings',
        '',
        ...(findings.length
            ? findings.flatMap((f) => [
                `- **${String(f.id)}** (${String(f.severity)}${f.repository ? `, ${String(f.repository)}` : ''}${f.check ? `, ${String(f.check)}` : ''}): ${String(f.text)}`,
                ...(f.change ? [`  - Required change: ${String(f.change)}`] : []),
            ])
            : ['- none']),
        ...(earlier.length ? ['', '## Earlier findings', '', ...earlier.map((e) => `- **${String(e.id)}** ${String(e.status)}: ${String(e.text)}`)] : []),
        '',
    ];
    return lines.join('\n');
}

/** Round [round] of [unit]'s review, read; a missing or malformed file is a problem. */
export function readReviewRecord(context: PomContext, quest: string, unit: string, round: number): { path: string; record: ReviewRecord | null; problems: JournalProblem[] } {
    const file = reviewFile(context, quest, unit, round);
    let text: string;
    try {
        text = fs.readFileSync(file, 'utf8');
    } catch {
        return { path: file, record: null, problems: [{ path: file, line: null, code: 'missing', pointer: '', message: `${file} does not exist` }] };
    }
    try {
        return { path: file, record: parseReviewRecordText(text), problems: [] };
    } catch (e) {
        if (!(e instanceof JournalFormatError)) throw e;
        return { path: file, record: null, problems: [{ path: file, line: e.line, code: e.code, pointer: e.pointer, message: e.message }] };
    }
}

/** The rounds of [unit]'s reviews in [quest], ascending. */
export function listReviewRounds(context: PomContext, quest: string, unit: string): number[] {
    let names: string[];
    try {
        names = fs.readdirSync(reviewFolder(context, quest, unit));
    } catch {
        return [];
    }
    return names.map((n) => /^review-([1-9]\d*)\.md$/.exec(n)).filter((m): m is RegExpExecArray => m !== null).map((m) => Number(m[1])).sort((a, b) => a - b);
}

/** Writes [record] as its round's review file (whole, atomic); an invalid record writes nothing. */
export function writeReviewRecord(context: PomContext, record: ReviewRecord | Json, options: { readonly listener?: JournalWriteListener } = {}): JournalWriteResult {
    const json = (record instanceof ReviewRecord ? record.toJson() : record) as Json;
    const file = reviewFile(context, String(json.quest), String(json.unit), Number(json.round));
    const text = renderReviewRecord(json);
    try {
        parseReviewRecordText(text);
    } catch (e) {
        if (!(e instanceof JournalFormatError)) throw e;
        return { ok: false, code: 'invalid', error: `${e.pointer || '/'}: ${e.message}`, path: file };
    }
    try {
        writeFileAtomic(file, text);
    } catch (e) {
        return { ok: false, code: 'io', error: `${file} could not be written: ${(e as Error).message}`, path: file };
    }
    const result: JournalWriteResult = { ok: true, path: file, written: text };
    options.listener?.(result);
    return result;
}
