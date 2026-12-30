/**
 * The POM record concepts on the TypeScript side, read with the generated classes of tom_aiom_ts: the quest record,
 * the process definition and its flow facet, the role type and the role, the aspect guideline (YAML), and the headers
 * of the quest documents (Markdown: a document's DocSpec line and title, a quest's short description).
 *
 * The records are edited in place (`documentEdit`): a document read and written without an edit is its text, byte for
 * byte — the round-trip cases. Edits come with tom_aiom_ts_api's record writers; until then the edit cases of these
 * concepts are reported skipped.
 */

import {
    AiWorkspace,
    AiomFormatError,
    AiomIssue,
    AspectGuideline,
    AspectGuidelineSection,
    AttentionAnswer,
    AttentionItem,
    AttentionSeen,
    BuildArtefactsFile,
    BuildRunRecord,
    BuildkitFile,
    BuildkitMasterFile,
    BuildkitModel,
    BuildkitProjects,
    ChatVariablesPanelState,
    ChatVariablesRunSet,
    ChatVariablesWindowSet,
    FlowFacet,
    LeaseTable,
    LegacyProcessStateFile,
    PackageTypesFile,
    PartnerPlacements,
    ProcessDefinition,
    PromptPanelState,
    QaTrail,
    QuestDocumentHeader,
    QuestExtensionConfig,
    QuestHostExtensionConfig,
    QuestRecord,
    QuestShortDescription,
    QueueEntry,
    QueueInboxItem,
    QueueSettings,
    ReleaseTodoRunRecord,
    ReposFile,
    RoleConfig,
    RoleType,
    Session,
    TimedRequestStore,
    TomRootFile,
    WindowState,
    WorkspaceAspects,
} from 'tom_aiom_ts';
import { parse } from 'yaml';

import { CaseEdit } from '../caseTable';
import { ConceptDocument, ConceptImplementation, ConformanceRejection } from '../runner';

/** A record read into its generated class: its JSON form and its problems. */
interface CheckedRecord {
    readonly json: unknown;
    readonly issues: readonly AiomIssue[];
}

/** Reads a record's JSON form into its generated class and checks it. */
type RecordReader = (json: unknown) => CheckedRecord;

/** A generated record class: read from its JSON form, checked, written back. */
interface RecordClass {
    fromJson(json: unknown): { toJson(): unknown; validate(): readonly AiomIssue[] };
}

const readerOf = (cls: RecordClass): RecordReader => (json) => {
    const record = cls.fromJson(json);
    return { json: record.toJson(), issues: record.validate() };
};

function checked(read: () => CheckedRecord): unknown {
    let result: CheckedRecord;
    try {
        result = read();
    } catch (e) {
        if (e instanceof AiomFormatError) { throw new ConformanceRejection(e.code, e.path, e.detail); }
        throw e;
    }
    if (result.issues.length > 0) {
        const first = result.issues[0];
        throw new ConformanceRejection(first.code, first.path, first.message);
    }
    return result.json;
}

/** A document edited in place and not changed is written as it was read. */
function recordDocument(text: string, json: unknown): ConceptDocument {
    return {
        toJson: () => json,
        applyEdit: (_edit: CaseEdit) => { throw new Error('the POM records have no writer yet'); },
        write: () => text,
    };
}

/** A YAML record read with the generated class [reader] reads it into. */
export class YamlRecordConcept implements ConceptImplementation {
    constructor(private readonly reader: RecordReader) {}

    read(text: string): ConceptDocument {
        let json: unknown;
        try {
            json = parse(text);
        } catch (e) {
            throw new ConformanceRejection('parse', '', (e as Error).message);
        }
        if (json === null || typeof json !== 'object' || Array.isArray(json)) {
            throw new ConformanceRejection('typeMismatch', '', 'expected an object');
        }
        return recordDocument(text, checked(() => this.reader(json)));
    }

    /** Only reading and writing back unchanged: edits come with the record writers. */
    supports(op: string): boolean {
        return op !== 'edit';
    }
}

/** A quest document's header: its DocSpec line and its title. */
export class QuestDocumentHeaderConcept implements ConceptImplementation {
    read(text: string): ConceptDocument {
        return recordDocument(text, checked(() => readerOf(QuestDocumentHeader)(parseDocumentHeader(text))));
    }

    supports(op: string): boolean {
        return op !== 'edit';
    }
}

/** A quest's short description: its title, summary, repositories and state. */
export class QuestShortDescriptionConcept implements ConceptImplementation {
    read(text: string): ConceptDocument {
        return recordDocument(text, checked(() => readerOf(QuestShortDescription)(parseShortDescription(text))));
    }

    supports(op: string): boolean {
        return op !== 'edit';
    }
}

/**
 * The record concepts, by concept name: the POM records, runtime state, journals with a JSON form and the lease table,
 * the WSOM, the FOM's build artefacts, buildkit's configuration files and output documents (a JSON file is read as YAML).
 */
export function recordConcepts(): Array<[string, ConceptImplementation]> {
    return [
        ['quest_record', new YamlRecordConcept(readerOf(QuestRecord))],
        ['process', new YamlRecordConcept(readerOf(ProcessDefinition))],
        ['flow_facet', new YamlRecordConcept(readerOf(FlowFacet))],
        ['role_type', new YamlRecordConcept(readerOf(RoleType))],
        ['role', new YamlRecordConcept(readerOf(RoleConfig))],
        ['aspect_guideline', new YamlRecordConcept(readerOf(AspectGuideline))],
        ['quest_document_header', new QuestDocumentHeaderConcept()],
        ['quest_short_description', new QuestShortDescriptionConcept()],
        ['quest_config', new YamlRecordConcept(readerOf(QuestExtensionConfig))],
        ['quest_host_config', new YamlRecordConcept(readerOf(QuestHostExtensionConfig))],
        ['legacy_process_state', new YamlRecordConcept(readerOf(LegacyProcessStateFile))],
        ['release_todo_run', new YamlRecordConcept(readerOf(ReleaseTodoRunRecord))],
        ['partner_placements', new YamlRecordConcept(readerOf(PartnerPlacements))],
        ['session', new YamlRecordConcept(readerOf(Session))],
        ['chat_variables', new YamlRecordConcept(readerOf(ChatVariablesWindowSet))],
        ['chat_variables_run', new YamlRecordConcept(readerOf(ChatVariablesRunSet))],
        ['prompt_panel', new YamlRecordConcept(readerOf(PromptPanelState))],
        ['chat_variables_panel', new YamlRecordConcept(readerOf(ChatVariablesPanelState))],
        ['timed_requests', new YamlRecordConcept(readerOf(TimedRequestStore))],
        ['window_state', new YamlRecordConcept(readerOf(WindowState))],
        ['queue_entry', new YamlRecordConcept(readerOf(QueueEntry))],
        ['queue_settings', new YamlRecordConcept(readerOf(QueueSettings))],
        ['queue_inbox', new YamlRecordConcept(readerOf(QueueInboxItem))],
        ['qa_trail', new YamlRecordConcept(readerOf(QaTrail))],
        ['attention_item', new YamlRecordConcept(readerOf(AttentionItem))],
        ['attention_answer', new YamlRecordConcept(readerOf(AttentionAnswer))],
        ['attention_seen', new YamlRecordConcept(readerOf(AttentionSeen))],
        ['lease_table', new YamlRecordConcept(readerOf(LeaseTable))],
        ['tom_root', new YamlRecordConcept(readerOf(TomRootFile))],
        ['repos', new YamlRecordConcept(readerOf(ReposFile))],
        ['ai_workspace', new YamlRecordConcept(readerOf(AiWorkspace))],
        ['build_artefacts', new YamlRecordConcept(readerOf(BuildArtefactsFile))],
        ['buildkit', new YamlRecordConcept(readerOf(BuildkitFile))],
        ['buildkit_master', new YamlRecordConcept(readerOf(BuildkitMasterFile))],
        ['buildkit_model', new YamlRecordConcept(readerOf(BuildkitModel))],
        ['buildkit_projects', new YamlRecordConcept(readerOf(BuildkitProjects))],
        ['run_record', new YamlRecordConcept(readerOf(BuildRunRecord))],
        ['package_types', new YamlRecordConcept(readerOf(PackageTypesFile))],
        ['workspace_aspects', new YamlRecordConcept(readerOf(WorkspaceAspects))],
        ['aspect_guideline_section', new YamlRecordConcept(readerOf(AspectGuidelineSection))],
    ];
}

const docspecLine = /^<!--\s*docspec:\s*([^/\s]+)\/(\S+)\s*-->\s*$/;
const heading = /^#\s+(.*?)\s*$/;
const anchor = /^<!--\[([^\]]+)\]-->\s*/;
const fence = /^\s*(```|~~~)/;

const linesOf = (text: string): string[] => text.split('\n').map((l) => (l.endsWith('\r') ? l.slice(0, -1) : l));

/**
 * The header of a quest document in the JSON form of `QuestDocumentHeader`: the DocSpec line's schema id and version
 * (when the first line is one) and the first level-1 heading outside a fence, an anchor before it kept apart.
 */
export function parseDocumentHeader(text: string): Record<string, unknown> {
    const lines = linesOf(text);
    const json: Record<string, unknown> = {};
    const docspec = lines.length === 0 ? null : docspecLine.exec(lines[0]);
    if (docspec !== null) {
        json.docspec_id = docspec[1];
        json.docspec_version = docspec[2];
    }
    const title = firstHeading(lines);
    if (title !== null) {
        const a = anchor.exec(title);
        if (a !== null) { json.title_id = a[1]; }
        json.title = a === null ? title : title.slice(a[0].length);
    }
    return json;
}

function firstHeading(lines: readonly string[]): string | null {
    let inFence = false;
    for (const line of lines) {
        if (fence.test(line)) { inFence = !inFence; }
        if (inFence) { continue; }
        const m = heading.exec(line);
        if (m !== null) { return m[1]; }
    }
    return null;
}

const titleWithId = /^(.*?)\s+\(`([^`]+)`\)$/;
const repositoriesLine = /^\*\*Repositories:\*\*\s*(.*)$/;
const stateLine = /^\*\*State:\*\*\s*(.*)$/;
const codeSpan = /`([^`]+)`/g;

/**
 * A quest's short description in the JSON form of `QuestShortDescription`: the title line (a `#` heading: the name,
 * then the quest id in backticks in parentheses), the first paragraph after it, and the `**Repositories:**` and
 * `**State:**` lines.
 */
export function parseShortDescription(text: string): Record<string, unknown> {
    const lines = linesOf(text);
    const json: Record<string, unknown> = {};
    const titleAt = lines.findIndex((l) => heading.test(l));
    if (titleAt >= 0) {
        const title = (heading.exec(lines[titleAt]) as RegExpExecArray)[1];
        const withId = titleWithId.exec(title);
        json.name = withId === null ? title : withId[1];
        if (withId !== null) { json.quest = withId[2]; }
    }
    const summary: string[] = [];
    const has = (key: string) => Object.prototype.hasOwnProperty.call(json, key);
    for (const line of lines.slice(titleAt + 1)) {
        const repositories = repositoriesLine.exec(line);
        const state = stateLine.exec(line);
        if (repositories !== null) {
            json.repositories = [...repositories[1].matchAll(codeSpan)].map((m) => m[1]);
        } else if (state !== null) {
            json.state = state[1];
        } else if (line.trim() === '') {
            if (summary.length > 0 && !has('summary')) { json.summary = summary.join('\n'); }
        } else if (!has('summary') && !has('repositories') && !has('state')) {
            summary.push(line);
        }
    }
    if (summary.length > 0 && !has('summary')) { json.summary = summary.join('\n'); }
    return json;
}
