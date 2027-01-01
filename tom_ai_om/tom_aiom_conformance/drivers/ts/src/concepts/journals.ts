/**
 * The POM journals written as Markdown entries, on the TypeScript side: the host trail, the Q&A journal, a curated
 * memory file, a memory candidates file and a review record, every one read and edited through tom_aiom_ts_api (the
 * host trail and the Q&A journal through `journals`, memory and review records through `records`). Each file is parsed by its entry grammar (the
 * definition's doc comments, `tom_aiom_definition/lib/src/pom/journals.dart`) into the JSON form of its entries, and
 * each entry is read and checked with the generated class of `tom_aiom_ts`.
 *
 * The reader is strict: a line the grammar does not allow is refused (`parse`), an entry the generated class refuses
 * with the class's code at `/entries/<n>/...` (`/...` for a review record, one entry per file). A file read and
 * written without an edit is its text (the round-trip cases).
 */

import {
    editJsonValue,
    formatHostTrailEntry,
    JournalFormatError,
    parseHostTrailText,
    parseMemoryCandidatesText,
    parseMemoryCuratedText,
    parseQaJournalText,
    parseReviewRecordText,
    pathOfPointer,
    qaJournalBlocksText,
    renderReviewRecord,
    withMemoryCandidates,
    withMemorySection,
} from 'tom_aiom_ts_api';

import { CaseEdit } from '../caseTable';
import { ConceptDocument, ConceptImplementation, ConformanceRejection } from '../runner';

type Json = Record<string, unknown>;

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

// ── Memory and review records: tom_aiom_ts_api's `records` ────────────────────────────────────────────────────

/** The API's strict reader: its grammar errors and refused entries are the case's rejections. */
function apiRead<T>(read: () => T): T {
    try {
        return read();
    } catch (e) {
        if (e instanceof JournalFormatError) { throw new ConformanceRejection(e.code, e.pointer, e.message); }
        throw e;
    }
}

const toJson = (x: { toJson(): unknown }): unknown => x.toJson();

/** A memory candidates file (`candidates.<host>.md`) as `{entries: [MemoryCandidate]}`. */
export const parseMemoryCandidates = (text: string): Json => ({ entries: apiRead(() => parseMemoryCandidatesText(text)).map(toJson) });

/** A curated memory file as `{sections: [MemoryCuratedSection], factEntries: [MemoryFactEntry]}`. */
export function parseMemoryCurated(text: string): Json {
    const read = apiRead(() => parseMemoryCuratedText(text));
    return { sections: read.sections.map(toJson), factEntries: read.factEntries.map(toJson) };
}

/** A review record (`review-<round>.md`) as a `ReviewRecord`. */
export const parseReviewRecord = (text: string): unknown => apiRead(() => parseReviewRecordText(text)).toJson();

/**
 * A journal file edited as the API edits it: [edit] gives the new text for an edit and the text as it is (refusing
 * what the file does not take), and the file is read again and must still read.
 */
export class EditedJournalConcept implements ConceptImplementation {
    constructor(private readonly parse: (text: string) => unknown, private readonly edit: (text: string, json: unknown, edit: CaseEdit) => string) {}

    read(text: string): ConceptDocument {
        let current = text;
        let json = this.parse(text);
        return {
            toJson: () => json,
            applyEdit: (edit: CaseEdit) => {
                const next = this.edit(current, json, edit);
                json = this.parse(next);
                current = next;
            },
            write: () => current,
        };
    }
}

/** A curated memory file takes `set` of a section's body (`/sections/<n>/body`): the body replaced where it stands. */
function editMemoryCurated(text: string, json: unknown, edit: CaseEdit): string {
    const m = /^\/sections\/(\d+)\/body$/.exec(edit.path);
    const section = m === null ? undefined : ((json as { sections: Array<{ heading?: string }> }).sections[Number(m[1])]);
    if (edit.op !== 'set' || section === undefined || section.heading === undefined) {
        throw new ConformanceRejection('editUnsupported', edit.path, `${edit.op} at ${edit.path}: a section's body is set`);
    }
    return withMemorySection(text, section.heading, String(edit.value));
}

/** A candidates file takes `append` at `/entries`: the candidate merged in, newest first, as the extraction adds it. */
function editMemoryCandidates(text: string, _json: unknown, edit: CaseEdit): string {
    if (edit.op !== 'append' || edit.path !== '/entries') {
        throw new ConformanceRejection('editUnsupported', edit.path, `${edit.op} at ${edit.path}: a candidates file is only added to`);
    }
    const c = edit.value as { ts: string; host: string; text: string; session?: string; targetFile?: string };
    return withMemoryCandidates(text, [c.text], { session: c.session, targetFile: c.targetFile }, c.ts, c.host);
}

/** A review record takes `set`, `remove` and `append` on its JSON form and is written whole. */
function editReviewRecord(_text: string, json: unknown, edit: CaseEdit): string {
    if (edit.op !== 'set' && edit.op !== 'remove' && edit.op !== 'append') {
        throw new ConformanceRejection('editUnsupported', edit.path, `${edit.op} at ${edit.path}`);
    }
    return renderReviewRecord(editJsonValue(json, [{ op: edit.op, path: pathOfPointer(edit.path), value: edit.value }]) as Record<string, unknown>);
}

/** The Markdown journal concepts, by concept name. */
export function journalConcepts(): Array<[string, ConceptImplementation]> {
    return [
        ['host_trail', new AppendJournalConcept(parseHostTrail, (entry) => formatHostTrailEntry(entry))],
        ['qa_journal', new AppendJournalConcept((text) => parseQaJournal(text), (entry) => qaJournalBlocksText([entry]))],
        ['memory_curated', new EditedJournalConcept(parseMemoryCurated, editMemoryCurated)],
        ['memory_candidates', new EditedJournalConcept(parseMemoryCandidates, editMemoryCandidates)],
        ['review_record', new EditedJournalConcept(parseReviewRecord, editReviewRecord)],
    ];
}
