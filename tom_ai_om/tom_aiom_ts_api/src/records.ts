/**
 * The `records` module: the quest record (`quests/<quest>/quest.yaml`, and the descriptor
 * `quest_repos/<quest>.quest.yaml` of a repository quest) with its products, the headers of the quest documents (the
 * DocSpec line and title, the short description), the roles and role types, and the aspect guidelines (`aspect.yaml`,
 * `section.yaml`, `package_types.yaml`, `workspace_aspects.yaml`), memory (`memory`) and the review records (`reviews`).
 *
 * Every record is written by document edit: a change applied to the file's own text (`documentEdit`, `yamlEdit`),
 * checked with its generated class, written atomically and read back, reported to the host's listener.
 */

import * as path from 'path';

import {
    AspectGuideline,
    AspectGuidelineSection,
    PackageTypesFile,
    QuestDocumentHeader,
    QuestRecord,
    QuestRecordProduct,
    QuestShortDescription,
    RoleConfig,
    RoleType,
    WorkspaceAspects,
} from 'tom_aiom_ts';

import { PomContext } from './context';
import {
    editRecordFile,
    readRecordFile,
    RecordClass,
    RecordFormat,
    RecordProblem,
    RecordRead,
    RecordWriteOptions,
    RecordWriteResult,
    YAML_RECORD,
} from './documentEdit';
import { DOCUMENT_HEADER_RECORD, SHORT_DESCRIPTION_RECORD } from './markdownHeaders';
import { YamlEdit } from './yamlEdit';

export * from './documentEdit';
export * from './markdownHeaders';
export * from './memory';
export * from './reviews';
export * from './yamlEdit';

/** A record kind: where its file is, the generated class it reads into, its format. */
export interface RecordKind<T> {
    readonly name: string;
    /** The file of the record named by [names] (e.g. the quest, the role). */
    file(context: PomContext, ...names: string[]): string;
    readonly cls: RecordClass<T>;
    readonly format: RecordFormat;
}

const inAi = (...parts: string[]) => (context: PomContext): string => path.join(context.aiFolder, ...parts);

function kind<T>(name: string, file: (context: PomContext, ...names: string[]) => string, cls: RecordClass<T>, format: RecordFormat = YAML_RECORD): RecordKind<T> {
    return { name, file, cls, format };
}

/** The record kinds, by concept name. */
export const RECORD_KINDS = {
    questRecord: kind<QuestRecord>('quest_record', (c, quest) => inAi('quests', quest, 'quest.yaml')(c), QuestRecord),
    questDescriptor: kind<QuestRecord>('quest_record', (c, quest) => inAi('quest_repos', `${quest}.quest.yaml`)(c), QuestRecord),
    questDocumentHeader: kind<QuestDocumentHeader>(
        'quest_document_header',
        (c, quest, document) => inAi('quests', quest, document.endsWith('.md') ? document : `${document}.md`)(c),
        QuestDocumentHeader,
        DOCUMENT_HEADER_RECORD,
    ),
    questShortDescription: kind<QuestShortDescription>(
        'quest_short_description',
        (c, quest) => inAi('quests', quest, `short_description.${quest}.md`)(c),
        QuestShortDescription,
        SHORT_DESCRIPTION_RECORD,
    ),
    role: kind<RoleConfig>('role', (c, role) => inAi('roles', role, 'role-config.yaml')(c), RoleConfig),
    roleType: kind<RoleType>('role_type', (c, roleType) => inAi('role-types', roleType, 'role-type.yaml')(c), RoleType),
    aspectGuideline: kind<AspectGuideline>('aspect_guideline', (c, aspect) => inAi('aspect_guidelines', aspect, 'aspect.yaml')(c), AspectGuideline),
    aspectGuidelineSection: kind<AspectGuidelineSection>(
        'aspect_guideline_section',
        (c, aspect) => inAi('aspect_guidelines', aspect, 'section.yaml')(c),
        AspectGuidelineSection,
    ),
    packageTypes: kind<PackageTypesFile>('package_types', (c) => inAi('aspect_guidelines', 'package_types', 'package_types.yaml')(c), PackageTypesFile),
    /** The root's `workspace_aspects.yaml`, or a workspace folder's (its path relative to the Tom root). */
    workspaceAspects: kind<WorkspaceAspects>(
        'workspace_aspects',
        (c, workspaceFolder) => path.join(c.tomRoot, workspaceFolder ?? '', 'workspace_aspects.yaml'),
        WorkspaceAspects,
    ),
} as const;

/** The record of [recordKind] named by [names], read; a missing or malformed file is a problem, never a throw. */
export function readRecord<T>(context: PomContext, recordKind: RecordKind<T>, ...names: string[]): RecordRead<T> {
    return readRecordFile(recordKind.file(context, ...names), recordKind.cls, recordKind.format);
}

/** The record of [recordKind] named by [names], changed by [edits] (JSON Pointer paths into its JSON form). */
export function editRecord<T>(
    context: PomContext,
    recordKind: RecordKind<T>,
    names: readonly string[],
    edits: readonly YamlEdit[],
    options: RecordWriteOptions = {},
): RecordWriteResult {
    return editRecordFile(recordKind.file(context, ...names), recordKind.cls, edits, options, recordKind.format);
}

// ── The quest record ────────────────────────────────────────────────────────────────────────────────────────────

/**
 * Quest [quest]'s record: its own `quest.yaml`, else (a repository quest whose checkout is not here) its descriptor
 * `quest_repos/<quest>.quest.yaml`.
 */
export function readQuestRecord(context: PomContext, quest: string): RecordRead<QuestRecord> {
    const own = readRecord(context, RECORD_KINDS.questRecord, quest);
    if (own.text !== null) return own;
    const descriptor = readRecord(context, RECORD_KINDS.questDescriptor, quest);
    return descriptor.text !== null ? descriptor : own;
}

/** Quest [quest]'s record changed by [edits]; the file that holds it (own record, else descriptor) is written. */
export function editQuestRecord(context: PomContext, quest: string, edits: readonly YamlEdit[], options: RecordWriteOptions = {}): RecordWriteResult {
    const read = readQuestRecord(context, quest);
    return editRecordFile(read.path, QuestRecord, edits, options);
}

/** Quest [quest]'s products as its record holds them, with the record's problems. */
export function readQuestProducts(context: PomContext, quest: string): { products: QuestRecordProduct[]; problems: readonly RecordProblem[]; revision: string | null } {
    const read = readQuestRecord(context, quest);
    return { products: read.record?.products ?? [], problems: read.problems, revision: read.revision };
}

/** The JSON form of a product given as its class or as JSON. */
const productJson = (product: QuestRecordProduct | Record<string, unknown>): Record<string, unknown> =>
    product instanceof QuestRecordProduct ? (product.toJson() as Record<string, unknown>) : { ...product };

/**
 * Adds product [product] to quest [quest]'s record, or replaces the product with its id (`mode`: `add` refuses an id
 * that is there, `update` one that is not; default `upsert`). Only the product's lines change; a changed product is
 * merged, so its unchanged lines stay.
 */
export function setQuestProduct(
    context: PomContext,
    quest: string,
    product: QuestRecordProduct | Record<string, unknown>,
    options: RecordWriteOptions & { readonly mode?: 'add' | 'update' | 'upsert' } = {},
): RecordWriteResult {
    const json = productJson(product);
    const read = readQuestRecord(context, quest);
    const products = Array.isArray((read.json as Record<string, unknown> | null)?.products)
        ? ((read.json as Record<string, unknown>).products as Record<string, unknown>[])
        : null;
    const at = products === null ? -1 : products.findIndex((p) => p.id === json.id);
    const mode = options.mode ?? 'upsert';
    if (at >= 0 && mode === 'add') {
        return { ok: false, code: 'exists', error: `quest ${quest} has a product ${String(json.id)} already`, path: read.path, before: read.json, after: null, revision: read.revision };
    }
    if (at < 0 && mode === 'update') {
        return { ok: false, code: 'missing', error: `quest ${quest} has no product ${String(json.id)}`, path: read.path, before: read.json, after: null, revision: read.revision };
    }
    const edit: YamlEdit = at >= 0
        ? { op: 'set', path: ['products', at], value: json }
        : products === null
            ? { op: 'set', path: ['products'], value: [json] }
            : { op: 'append', path: ['products'], value: json };
    return editRecordFile(read.path, QuestRecord, [edit], options);
}

/** Removes product [id] from quest [quest]'s record; the last one removes `products`. */
export function removeQuestProduct(context: PomContext, quest: string, id: string, options: RecordWriteOptions = {}): RecordWriteResult {
    const read = readQuestRecord(context, quest);
    const products = (read.json as Record<string, unknown> | null)?.products;
    const at = Array.isArray(products) ? (products as Record<string, unknown>[]).findIndex((p) => p.id === id) : -1;
    if (at < 0) {
        return { ok: false, code: 'missing', error: `quest ${quest} has no product ${id}`, path: read.path, before: read.json, after: null, revision: read.revision };
    }
    const edit: YamlEdit = (products as unknown[]).length === 1 ? { op: 'remove', path: ['products'] } : { op: 'remove', path: ['products', at] };
    return editRecordFile(read.path, QuestRecord, [edit], options);
}

// ── Documents' headers ──────────────────────────────────────────────────────────────────────────────────────────

/** The header of quest document [document] (its file name in the quest folder, `.md` optional). */
export function readQuestDocumentHeader(context: PomContext, quest: string, document: string): RecordRead<QuestDocumentHeader> {
    return readRecord(context, RECORD_KINDS.questDocumentHeader, quest, document);
}

/** The header of quest document [document] changed by [edits]: only its DocSpec line and title line change. */
export function editQuestDocumentHeader(
    context: PomContext,
    quest: string,
    document: string,
    edits: readonly YamlEdit[],
    options: RecordWriteOptions = {},
): RecordWriteResult {
    return editRecord(context, RECORD_KINDS.questDocumentHeader, [quest, document], edits, options);
}

/** Quest [quest]'s short description. */
export function readQuestShortDescription(context: PomContext, quest: string): RecordRead<QuestShortDescription> {
    return readRecord(context, RECORD_KINDS.questShortDescription, quest);
}

/** Quest [quest]'s short description changed by [edits]: only the changed parts' lines differ. */
export function editQuestShortDescription(context: PomContext, quest: string, edits: readonly YamlEdit[], options: RecordWriteOptions = {}): RecordWriteResult {
    return editRecord(context, RECORD_KINDS.questShortDescription, [quest], edits, options);
}

// ── Roles and aspects ───────────────────────────────────────────────────────────────────────────────────────────

/** Role [role]'s `role-config.yaml`. */
export const readRole = (context: PomContext, role: string): RecordRead<RoleConfig> => readRecord(context, RECORD_KINDS.role, role);

/** Role [role]'s configuration changed by [edits]. */
export const editRole = (context: PomContext, role: string, edits: readonly YamlEdit[], options: RecordWriteOptions = {}): RecordWriteResult =>
    editRecord(context, RECORD_KINDS.role, [role], edits, options);

/** Role type [roleType]'s `role-type.yaml`. */
export const readRoleType = (context: PomContext, roleType: string): RecordRead<RoleType> => readRecord(context, RECORD_KINDS.roleType, roleType);

/** Role type [roleType] changed by [edits]. */
export const editRoleType = (context: PomContext, roleType: string, edits: readonly YamlEdit[], options: RecordWriteOptions = {}): RecordWriteResult =>
    editRecord(context, RECORD_KINDS.roleType, [roleType], edits, options);

/** Aspect [aspect]'s `aspect.yaml`. */
export const readAspectGuideline = (context: PomContext, aspect: string): RecordRead<AspectGuideline> =>
    readRecord(context, RECORD_KINDS.aspectGuideline, aspect);

/** Aspect [aspect]'s `aspect.yaml` changed by [edits]. */
export const editAspectGuideline = (context: PomContext, aspect: string, edits: readonly YamlEdit[], options: RecordWriteOptions = {}): RecordWriteResult =>
    editRecord(context, RECORD_KINDS.aspectGuideline, [aspect], edits, options);

/** Aspect section [aspect]'s `section.yaml`. */
export const readAspectGuidelineSection = (context: PomContext, aspect: string): RecordRead<AspectGuidelineSection> =>
    readRecord(context, RECORD_KINDS.aspectGuidelineSection, aspect);

/** The package types (`aspect_guidelines/package_types/package_types.yaml`). */
export const readPackageTypes = (context: PomContext): RecordRead<PackageTypesFile> => readRecord(context, RECORD_KINDS.packageTypes);

/** The root's `workspace_aspects.yaml`, or a workspace folder's (relative to the Tom root). */
export const readWorkspaceAspects = (context: PomContext, workspaceFolder = ''): RecordRead<WorkspaceAspects> =>
    readRecord(context, RECORD_KINDS.workspaceAspects, workspaceFolder);
