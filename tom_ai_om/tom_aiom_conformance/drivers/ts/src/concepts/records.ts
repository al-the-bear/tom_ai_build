/**
 * The POM record concepts on the TypeScript side, read with the generated classes of tom_aiom_ts: the quest record,
 * the process definition and its flow facet, the role type and the role, the aspect guideline (YAML), and the headers
 * of the quest documents (Markdown: a document's DocSpec line and title, a quest's short description).
 *
 * The records are edited in place (`documentEdit`): a document read and written without an edit is its text, byte for
 * byte — the round-trip cases. The POM records and the process definitions are read and edited through
 * tom_aiom_ts_api's `records`, `processes` and `config` modules (the document edit of `yamlEdit`, the Markdown
 * headers; the configuration's lock protocol is the module's, not the text's); the
 * other concepts here are read with their generated classes, their edits reported skipped until their module comes.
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
import {
    DOCUMENT_HEADER_RECORD,
    LOCAL_STATE_KINDS,
    renderChatVariables,
    renderSession,
    editJsonValue,
    JournalFormatError,
    parseQaTrailText,
    pathOfPointer,
    readRecordText,
    RecordClass as ApiRecordClass,
    renderQaTrail,
    renderQueueEntry,
    renderQueueInboxItem,
    renderQueueSettings,
    RecordFormat,
    SHORT_DESCRIPTION_RECORD,
    YAML_RECORD,
    YamlEditError,
} from 'tom_aiom_ts_api';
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

/**
 * A record written by document edit, read and edited through tom_aiom_ts_api: its generated class [cls] in [format]
 * (YAML, or a Markdown header). An edit is applied to the document's text and checked with the class.
 */
export class ApiRecordConcept<T> implements ConceptImplementation {
    constructor(private readonly cls: ApiRecordClass<T>, private readonly format: RecordFormat = YAML_RECORD) {}

    read(text: string): ConceptDocument {
        return new ApiRecordDocument(text, this.cls, this.format);
    }
}

class ApiRecordDocument<T> implements ConceptDocument {
    private json: unknown;

    constructor(private text: string, private readonly cls: ApiRecordClass<T>, private readonly format: RecordFormat) {
        this.json = this.check(text);
    }

    /** The record's JSON form as its class writes it; a problem is the case's rejection. */
    private check(text: string): unknown {
        const read = readRecordText('fixture', text, this.cls, this.format);
        if (read.problems.length > 0) {
            const first = read.problems[0];
            throw new ConformanceRejection(first.code, first.pointer, first.message);
        }
        return (read.record as unknown as { toJson(): unknown }).toJson();
    }

    toJson(): unknown {
        return this.json;
    }

    applyEdit(edit: CaseEdit): void {
        if (edit.op !== 'set' && edit.op !== 'remove' && edit.op !== 'append') {
            throw new ConformanceRejection('editUnsupported', edit.path, `${edit.op} at ${edit.path}`);
        }
        let next: string;
        try {
            next = this.format.edit(this.text, [{ op: edit.op, path: pathOfPointer(edit.path), value: edit.value }]);
        } catch (e) {
            if (e instanceof YamlEditError) throw new ConformanceRejection(e.code, e.pointer, e.message);
            throw e;
        }
        this.json = this.check(next);
        this.text = next;
    }

    write(): string {
        return this.text;
    }
}

/** A record's JSON form after [edit] (set, remove, append at a JSON Pointer), checked with [cls]. */
function editedRecord(cls: ApiRecordClass<unknown>, json: unknown, edit: CaseEdit): unknown {
    if (edit.op !== 'set' && edit.op !== 'remove' && edit.op !== 'append') {
        throw new ConformanceRejection('editUnsupported', edit.path, `${edit.op} at ${edit.path}`);
    }
    let next: unknown;
    try {
        next = editJsonValue(json, [{ op: edit.op, path: pathOfPointer(edit.path), value: edit.value }]);
    } catch (e) {
        if (e instanceof YamlEditError) throw new ConformanceRejection(e.code, e.pointer, e.message);
        throw e;
    }
    return checked(() => readerOf(cls as unknown as RecordClass)(next));
}

/**
 * A Q&A trail file through tom_aiom_ts_api's `journals`: read strictly; completed in place as the API rewrites it
 * (`renderQaTrail`: the keys in their order, the schema line the file had kept, as its folder gives it again).
 */
export class QaTrailConcept implements ConceptImplementation {
    read(text: string): ConceptDocument {
        let json: unknown;
        try {
            json = parseQaTrailText(text).toJson();
        } catch (e) {
            if (e instanceof JournalFormatError) throw new ConformanceRejection(e.code, e.pointer, e.message);
            throw e;
        }
        const first = text.split('\n')[0];
        const head = first.startsWith('# yaml-language-server:') ? first.replace(/\r$/, '') : undefined;
        let written = text;
        return {
            toJson: () => json,
            applyEdit: (edit: CaseEdit) => {
                json = editedRecord(QaTrail as unknown as ApiRecordClass<unknown>, json, edit);
                written = renderQaTrail(json as Record<string, unknown>, head);
            },
            write: () => written,
        };
    }
}

/** A JSON file of the Needs-attention store: edited and written whole as the API writes it (two-space JSON, a newline). */
export class AttentionFileConcept implements ConceptImplementation {
    constructor(private readonly cls: ApiRecordClass<unknown>) {}

    read(text: string): ConceptDocument {
        let json: unknown;
        try {
            json = JSON.parse(text);
        } catch (e) {
            throw new ConformanceRejection('parse', '', (e as Error).message);
        }
        if (json === null || typeof json !== 'object' || Array.isArray(json)) throw new ConformanceRejection('typeMismatch', '', 'expected an object');
        json = checked(() => readerOf(this.cls as unknown as RecordClass)(json));
        let written = text;
        return {
            toJson: () => json,
            applyEdit: (edit: CaseEdit) => {
                json = editedRecord(this.cls, json, edit);
                written = `${JSON.stringify(json, null, 2)}\n`;
            },
            write: () => written,
        };
    }
}

/**
 * A running-state file of tom_aiom_ts_api's `queue`, `sessions` and `chatVariables` modules (YAML, or JSON read as YAML): read with its class, edited and rewritten whole as
 * the module writes it ([render]: an entry with its schema line, the settings, an inbox item, a session, the chat
 * variables, the panel state).
 */
export class QueueFileConcept implements ConceptImplementation {
    constructor(private readonly cls: ApiRecordClass<unknown>, private readonly render: (json: Record<string, unknown>) => string) {}

    read(text: string): ConceptDocument {
        let json: unknown;
        try {
            json = parse(text);
        } catch (e) {
            throw new ConformanceRejection('parse', '', (e as Error).message);
        }
        if (json === null || typeof json !== 'object' || Array.isArray(json)) throw new ConformanceRejection('typeMismatch', '', 'expected an object');
        // The file as written: the module renders the JSON it was given, in its key order; the class only checks it.
        let raw: unknown = json;
        json = checked(() => readerOf(this.cls as unknown as RecordClass)(raw));
        let written = text;
        return {
            toJson: () => json,
            applyEdit: (edit: CaseEdit) => {
                json = editedRecord(this.cls, raw, edit);
                raw = editJsonValue(raw, [{ op: edit.op as 'set' | 'remove' | 'append', path: pathOfPointer(edit.path), value: edit.value }]);
                written = this.render(raw as Record<string, unknown>);
            },
            write: () => written,
        };
    }
}

/**
 * The record concepts, by concept name: the POM records, runtime state, journals with a JSON form and the lease table,
 * the WSOM, the FOM's build artefacts, buildkit's configuration files and output documents (a JSON file is read as YAML).
 */
export function recordConcepts(): Array<[string, ConceptImplementation]> {
    return [
        ['quest_record', new ApiRecordConcept(QuestRecord)],
        ['process', new ApiRecordConcept(ProcessDefinition)],
        ['flow_facet', new ApiRecordConcept(FlowFacet)],
        ['role_type', new ApiRecordConcept(RoleType)],
        ['role', new ApiRecordConcept(RoleConfig)],
        ['aspect_guideline', new ApiRecordConcept(AspectGuideline)],
        ['quest_document_header', new ApiRecordConcept(QuestDocumentHeader, DOCUMENT_HEADER_RECORD)],
        ['quest_short_description', new ApiRecordConcept(QuestShortDescription, SHORT_DESCRIPTION_RECORD)],
        ['quest_config', new ApiRecordConcept(QuestExtensionConfig)],
        ['quest_host_config', new ApiRecordConcept(QuestHostExtensionConfig)],
        ['legacy_process_state', new YamlRecordConcept(readerOf(LegacyProcessStateFile))],
        ['release_todo_run', new ApiRecordConcept(ReleaseTodoRunRecord)],
        ['partner_placements', new ApiRecordConcept(PartnerPlacements)],
        ['session', new QueueFileConcept(Session as unknown as ApiRecordClass<unknown>, renderSession)],
        ['chat_variables', new QueueFileConcept(ChatVariablesWindowSet as unknown as ApiRecordClass<unknown>, renderChatVariables)],
        ['chat_variables_run', new QueueFileConcept(ChatVariablesRunSet as unknown as ApiRecordClass<unknown>, renderChatVariables)],
        ['prompt_panel', new QueueFileConcept(PromptPanelState as unknown as ApiRecordClass<unknown>, LOCAL_STATE_KINDS.promptPanel.render)],
        ['chat_variables_panel', new QueueFileConcept(ChatVariablesPanelState as unknown as ApiRecordClass<unknown>, LOCAL_STATE_KINDS.chatVariablesPanel.render)],
        ['timed_requests', new QueueFileConcept(TimedRequestStore as unknown as ApiRecordClass<unknown>, LOCAL_STATE_KINDS.timedRequests.render)],
        ['window_state', new QueueFileConcept(WindowState as unknown as ApiRecordClass<unknown>, LOCAL_STATE_KINDS.windowState.render)],
        ['queue_entry', new QueueFileConcept(QueueEntry as unknown as ApiRecordClass<unknown>, renderQueueEntry)],
        ['queue_settings', new QueueFileConcept(QueueSettings as unknown as ApiRecordClass<unknown>, renderQueueSettings)],
        ['queue_inbox', new QueueFileConcept(QueueInboxItem as unknown as ApiRecordClass<unknown>, renderQueueInboxItem)],
        ['qa_trail', new QaTrailConcept()],
        ['attention_item', new AttentionFileConcept(AttentionItem as unknown as ApiRecordClass<unknown>)],
        ['attention_answer', new AttentionFileConcept(AttentionAnswer as unknown as ApiRecordClass<unknown>)],
        ['attention_seen', new AttentionFileConcept(AttentionSeen as unknown as ApiRecordClass<unknown>)],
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
        ['package_types', new ApiRecordConcept(PackageTypesFile)],
        ['workspace_aspects', new ApiRecordConcept(WorkspaceAspects)],
        ['aspect_guideline_section', new ApiRecordConcept(AspectGuidelineSection)],
    ];
}
