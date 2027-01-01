/**
 * The `config` module: the quest configuration layers (`config/extension_config.<quest>.yaml`, every host, and
 * `config/extension_config.<host>.<quest>.yaml`, this host), the release-todo runs (`config/release-todo-run.<todo>.yaml`)
 * and the partner placements (`config/partner-placements.<quest>.yaml`).
 *
 * Every write is made under the file's lock (`fileLock`, the protocol of the extension's `lockedConfigWrite.ts`):
 * the real path resolved first, the lock `<file>.lock` taken (stale after 5 seconds and taken over), the file read
 * again under it and only the caller's change applied to what it holds then — by document edit, so the sections of
 * other subsystems, comments and key order stay —, checked with the generated class, written atomically and read
 * back, the lock released. A write with `expectedRevision` (the content hash the caller read) is refused when the
 * file changed since (DP-part-ts-api-4).
 */

import * as fs from 'fs';
import * as path from 'path';

import { PartnerPlacementEntry, PartnerPlacements, QuestExtensionConfig, QuestHostExtensionConfig, ReleaseTodoRunRecord } from 'tom_aiom_ts';

import { PomContext } from './context';
import { editRecordFile, readRecordFile, RecordRead, RecordWriteOptions, RecordWriteResult, textRevision } from './documentEdit';
import { acquireFileLock, FileLockHeldError, FileLockOptions, realTargetOf } from './fileLock';
import { YamlEdit } from './yamlEdit';

export * from './fileLock';

/** The section of a quest configuration file that holds its configuration keys (the quest layer's overlay). */
export const QUEST_CONFIG_SECTION = 'config';

/** The quest's `config/` folder. */
export const questConfigFolder = (context: PomContext, quest: string): string => path.join(context.aiFolder, 'quests', quest, 'config');

/** The quest's configuration file, the same on every host. */
export const questConfigFile = (context: PomContext, quest: string): string =>
    path.join(questConfigFolder(context, quest), `extension_config.${quest}.yaml`);

/** One host's configuration file of the quest; default this machine's host (the context's). */
export const hostConfigFile = (context: PomContext, quest: string, host: string = context.host): string =>
    path.join(questConfigFolder(context, quest), `extension_config.${host}.${quest}.yaml`);

/** The run record of release phase todo [todo], queued with the release-todo queuing. */
export const releaseTodoRunFile = (context: PomContext, quest: string, todo: string): string =>
    path.join(questConfigFolder(context, quest), `release-todo-run.${todo}.yaml`);

/** The quest's partner placements. */
export const partnerPlacementsFile = (context: PomContext, quest: string): string =>
    path.join(questConfigFolder(context, quest), `partner-placements.${quest}.yaml`);

/** Options of a configuration write: the record write's, and how the lock is taken (its host is the context's). */
export interface ConfigWriteOptions extends Omit<RecordWriteOptions, 'lock' | 'create'> {
    readonly lock?: Omit<FileLockOptions, 'host'>;
}

const lockOf = (context: PomContext, options: ConfigWriteOptions): FileLockOptions => ({ host: context.host, ...options.lock });

// ── The configuration layers ────────────────────────────────────────────────────────────────────────────────────

/** The quest's configuration file, read. A missing file is a problem `missing` (the quest has no configuration yet). */
export const readQuestConfig = (context: PomContext, quest: string): RecordRead<QuestExtensionConfig> =>
    readRecordFile(questConfigFile(context, quest), QuestExtensionConfig);

/** A host's configuration file of the quest, read; default this machine's. */
export const readHostConfig = (context: PomContext, quest: string, host: string = context.host): RecordRead<QuestHostExtensionConfig> =>
    readRecordFile(hostConfigFile(context, quest, host), QuestHostExtensionConfig);

/** The quest's configuration changed by [edits] under the lock (created when missing). */
export const editQuestConfig = (context: PomContext, quest: string, edits: readonly YamlEdit[], options: ConfigWriteOptions = {}): RecordWriteResult =>
    editRecordFile(questConfigFile(context, quest), QuestExtensionConfig, edits, { ...options, create: true, lock: lockOf(context, options) });

/** A host's configuration of the quest changed by [edits] under the lock (created when missing). */
export function editHostConfig(
    context: PomContext,
    quest: string,
    edits: readonly YamlEdit[],
    options: ConfigWriteOptions & { readonly host?: string } = {},
): RecordWriteResult {
    return editRecordFile(hostConfigFile(context, quest, options.host), QuestHostExtensionConfig, edits, {
        ...options,
        create: true,
        lock: lockOf(context, options),
    });
}

/** The two layers of a quest's configuration and the overlay they give together. */
export interface QuestConfigLayers {
    readonly quest: RecordRead<QuestExtensionConfig>;
    readonly host: RecordRead<QuestHostExtensionConfig>;
    /**
     * The quest layer's keys (the `config` sections), the host file's merged over the quest file's: objects key by
     * key, arrays and scalars replaced. A layer that does not read adds nothing (its problems are in its read).
     */
    readonly overlay: Record<string, unknown>;
}

type Plain = Record<string, unknown>;
const isPlain = (v: unknown): v is Plain => typeof v === 'object' && v !== null && !Array.isArray(v);

/** [over] merged over [base]: objects key by key, arrays and scalars replaced. */
export function mergeConfigLayers(base: Plain, over: Plain): Plain {
    const out: Plain = { ...base };
    for (const [k, v] of Object.entries(over)) out[k] = isPlain(v) && isPlain(out[k]) ? mergeConfigLayers(out[k] as Plain, v) : v;
    return out;
}

/** The configuration section of a read layer, or `{}` when it has none or does not read. */
const sectionOf = (read: RecordRead<unknown>): Plain => {
    const json = read.problems.length === 0 ? read.json : null;
    const section = isPlain(json) ? json[QUEST_CONFIG_SECTION] : undefined;
    return isPlain(section) ? section : {};
};

/** Quest [quest]'s two configuration layers (the host's default this machine's) and their overlay. */
export function readQuestConfigLayers(context: PomContext, quest: string, host: string = context.host): QuestConfigLayers {
    const questRead = readQuestConfig(context, quest);
    const hostRead = readHostConfig(context, quest, host);
    return { quest: questRead, host: hostRead, overlay: mergeConfigLayers(sectionOf(questRead), sectionOf(hostRead)) };
}

/**
 * Sets the configuration key [keyPath] of the quest layer in the quest file (`layer: 'quest'`) or this host's file
 * (`'host'`): `value` null removes it. Only that key changes; the file's other sections stay.
 */
export function setQuestConfigKey(
    context: PomContext,
    quest: string,
    layer: 'quest' | 'host',
    keyPath: readonly string[],
    value: unknown,
    options: ConfigWriteOptions & { readonly host?: string } = {},
): RecordWriteResult {
    const target = [QUEST_CONFIG_SECTION, ...keyPath];
    const removing = value === null || value === undefined;
    const edit: YamlEdit = removing ? { op: 'remove', path: target } : { op: 'set', path: target, value };
    const result = layer === 'quest' ? editQuestConfig(context, quest, [edit], options) : editHostConfig(context, quest, [edit], options);
    // A key that is not there is removed already: read under the lock, nothing written.
    if (removing && result.code === 'path') return { ok: true, path: result.path, before: result.before, after: result.before, revision: result.revision };
    return result;
}

// ── Release-todo runs ───────────────────────────────────────────────────────────────────────────────────────────

/** The run record of release phase todo [todo]. */
export const readReleaseTodoRun = (context: PomContext, quest: string, todo: string): RecordRead<ReleaseTodoRunRecord> =>
    readRecordFile(releaseTodoRunFile(context, quest, todo), ReleaseTodoRunRecord);

/** Writes the run record of [todo] as [record] under the lock: a new file whole, else only what differs. */
export function writeReleaseTodoRun(
    context: PomContext,
    quest: string,
    todo: string,
    record: ReleaseTodoRunRecord | Plain,
    options: ConfigWriteOptions = {},
): RecordWriteResult {
    const json = record instanceof ReleaseTodoRunRecord ? (record.toJson() as Plain) : { ...record };
    return editRecordFile(releaseTodoRunFile(context, quest, todo), ReleaseTodoRunRecord, [{ op: 'set', path: [], value: json }], {
        ...options,
        create: true,
        lock: lockOf(context, options),
    });
}

/** The run record of [todo] changed by [edits] under the lock. */
export const editReleaseTodoRun = (context: PomContext, quest: string, todo: string, edits: readonly YamlEdit[], options: ConfigWriteOptions = {}): RecordWriteResult =>
    editRecordFile(releaseTodoRunFile(context, quest, todo), ReleaseTodoRunRecord, edits, { ...options, lock: lockOf(context, options) });

/** Removes the run record of [todo] under the lock (its release todo ended or was reset); a missing one is no error. */
export function removeReleaseTodoRun(context: PomContext, quest: string, todo: string, options: ConfigWriteOptions = {}): RecordWriteResult {
    const file = releaseTodoRunFile(context, quest, todo);
    const real = realTargetOf(file);
    let release: () => void;
    try {
        release = acquireFileLock(real, lockOf(context, options));
    } catch (e) {
        if (e instanceof FileLockHeldError) return { ok: false, code: 'locked', error: e.message, path: file, before: null, after: null, revision: null };
        throw e;
    }
    try {
        let text: string;
        try {
            text = fs.readFileSync(real, 'utf8');
        } catch {
            return { ok: true, path: file, before: null, after: null, revision: null };
        }
        if (options.expectedRevision !== undefined && options.expectedRevision !== textRevision(text)) {
            return { ok: false, code: 'changed', error: `${file} changed since it was read; read it again`, path: file, before: null, after: null, revision: textRevision(text) };
        }
        const before = readRecordFile(real, ReleaseTodoRunRecord).json;
        fs.rmSync(real, { force: true });
        const result: RecordWriteResult = { ok: true, path: file, before, after: null, revision: null };
        options.listener?.(result);
        return result;
    } finally {
        release();
    }
}

// ── Partner placements ──────────────────────────────────────────────────────────────────────────────────────────

/** The quest's partner placements. */
export const readPartnerPlacements = (context: PomContext, quest: string): RecordRead<PartnerPlacements> =>
    readRecordFile(partnerPlacementsFile(context, quest), PartnerPlacements);

/** A placement's key: its member, partner quest and release. */
export interface PartnerPlacementKey {
    readonly member: string;
    readonly partner: string;
    readonly release: string;
}

const sameKey = (e: Plain, k: PartnerPlacementKey): boolean => e.member === k.member && e.partner === k.partner && e.release === k.release;

/**
 * Sets placement [entry] (keyed by member, partner and release) under the lock: replaced when it is there (merged,
 * so its unchanged lines stay), else appended. The list is read again under the lock, so a placement another writer
 * added in between is kept.
 */
export function setPartnerPlacement(
    context: PomContext,
    quest: string,
    entry: PartnerPlacementEntry | Plain,
    options: ConfigWriteOptions = {},
): RecordWriteResult {
    const json = entry instanceof PartnerPlacementEntry ? (entry.toJson() as Plain) : { ...entry };
    const key = json as unknown as PartnerPlacementKey;
    return editPlacements(context, quest, options, (placements) => {
        const at = placements.findIndex((p) => sameKey(p, key));
        if (at >= 0) return [{ op: 'set', path: ['placements', at], value: json }];
        return [{ op: 'append', path: ['placements'], value: json }];
    });
}

/** Removes the placement of [key] under the lock; the file keeps `placements: []` when it was the last. */
export function removePartnerPlacement(context: PomContext, quest: string, key: PartnerPlacementKey, options: ConfigWriteOptions = {}): RecordWriteResult {
    return editPlacements(context, quest, options, (placements) => {
        const at = placements.findIndex((p) => sameKey(p, key));
        return at < 0 ? [] : [{ op: 'remove', path: ['placements', at] }];
    });
}

/**
 * The placements changed by the edits [change] gives for the list as it is under the lock: the index of an entry is
 * looked up after the lock is taken, never from an earlier read.
 */
function editPlacements(context: PomContext, quest: string, options: ConfigWriteOptions, change: (placements: Plain[]) => YamlEdit[]): RecordWriteResult {
    const file = partnerPlacementsFile(context, quest);
    const real = realTargetOf(file);
    let release: () => void;
    try {
        release = acquireFileLock(real, lockOf(context, options));
    } catch (e) {
        if (e instanceof FileLockHeldError) return { ok: false, code: 'locked', error: e.message, path: file, before: null, after: null, revision: null };
        throw e;
    }
    try {
        const current = readRecordFile(real, PartnerPlacements);
        const json = current.json as Plain | null;
        const placements = Array.isArray(json?.placements) ? (json?.placements as Plain[]) : [];
        const edits = change(placements);
        if (current.text === null && edits.length > 0) {
            // A new file: the list and the first entry together.
            const first = edits[0];
            if (first.op !== 'append') return { ok: true, path: file, before: null, after: null, revision: null };
            return editRecordFile(real, PartnerPlacements, [{ op: 'set', path: ['placements'], value: [first.value] }], { ...options, create: true, lock: undefined });
        }
        if (edits.length === 0) return { ok: true, path: file, before: current.json, after: current.json, revision: current.revision };
        // The lock is held: the record write runs without taking it again.
        return editRecordFile(real, PartnerPlacements, edits, { ...options, lock: undefined });
    } finally {
        release();
    }
}
