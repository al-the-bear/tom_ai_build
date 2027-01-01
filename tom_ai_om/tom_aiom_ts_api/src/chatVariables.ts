/**
 * The `chatVariables` module: the machine-local state of a window — the chat variables
 * (`_ai/chat_variables/<workspace>.<host>.chatvariable.yaml`, a run's custom set `<workspace>.<host>.<run>.chatvariable.yaml`)
 * and the panel state in `_ai/local/` (the prompt panels, the Chat Variables panel, the timed requests, the window
 * state). Machine-local, not tracked: rewritten whole as the extension writes them (managers/chatVariablesStore.ts,
 * utils/panelYamlStore.ts, utils/timedStore.ts, utils/windowHeartbeat.ts), under the file's lock with the revision
 * check (`lockedWrite`) so two windows or a window and agentkit never lose each other's change.
 */

import * as path from 'path';

import { ChatVariablesPanelState, ChatVariablesRunSet, ChatVariablesWindowSet, PromptPanelState, TimedRequestStore, WindowState } from 'tom_aiom_ts';
import { stringify as stringifyYaml } from 'yaml';

import { PomContext } from './context';
import { readRecordFile, RecordClass, RecordRead, RecordWriteResult } from './documentEdit';
import { lockedRewrite, LockedWriteOptions } from './lockedWrite';

type Json = Record<string, unknown>;

/** The chat variables every window keeps, beside the custom ones. */
export const BUILT_IN_CHAT_VARIABLES: readonly string[] = ['quest', 'role', 'activeProjects', 'todo', 'todoFile'];

/** The change log keeps this many entries. */
export const CHAT_VARIABLE_CHANGE_LOG_MAX = 100;

/** The run whose custom variables live in the window's own file. */
export const DEFAULT_CHAT_RUN = 'default';

/** The chat variables folder, `_ai/chat_variables`. */
export const chatVariablesFolder = (context: PomContext): string => path.join(context.aiFolder, 'chat_variables');

/** The window's chat variables file of [workspace] on [host] (default this machine's). */
export const chatVariablesFile = (context: PomContext, workspace: string, host: string = context.host): string =>
    path.join(chatVariablesFolder(context), `${workspace}.${host}.chatvariable.yaml`);

/** A run's custom chat variables file; the default run's are in the window's own file. */
export const chatVariablesRunFile = (context: PomContext, workspace: string, run: string, host: string = context.host): string =>
    run === DEFAULT_CHAT_RUN ? chatVariablesFile(context, workspace, host) : path.join(chatVariablesFolder(context), `${workspace}.${host}.${run}.chatvariable.yaml`);

/** A chat variables file's text: YAML as the extension writes it. */
export const renderChatVariables = (json: Json): string => stringifyYaml(json);

/** The window's chat variables of [workspace] on this host. */
export const readChatVariables = (context: PomContext, workspace: string): RecordRead<ChatVariablesWindowSet> =>
    readRecordFile(chatVariablesFile(context, workspace), ChatVariablesWindowSet);

/** Run [run]'s custom chat variables (not the default run: its are in the window's file). */
export const readRunChatVariables = (context: PomContext, workspace: string, run: string): RecordRead<ChatVariablesRunSet> =>
    readRecordFile(chatVariablesRunFile(context, workspace, run), ChatVariablesRunSet);

/** Who set a chat variable. */
export type ChatVariableSource = 'user' | 'localLlm' | 'agent' | 'anthropic' | 'mcp';

const EMPTY_WINDOW_SET: Json = { quest: '', role: '', activeProjects: [], todo: '', todoFile: 'all', custom: {}, changeLog: [] };

/**
 * Sets chat variables of [workspace] on this host under the lock: each key of [changes] to its value (null or `''`
 * removes a custom one); built-in keys in the window's file, custom keys in the run's set (`run`, default the default
 * run: the window's file). Each change is logged in the window's change log (the last 100 kept).
 */
export function setChatVariables(
    context: PomContext,
    workspace: string,
    changes: Readonly<Record<string, unknown>>,
    options: LockedWriteOptions & { readonly source: ChatVariableSource; readonly run?: string; readonly requestId?: string; readonly now?: Date },
): RecordWriteResult {
    const run = options.run ?? DEFAULT_CHAT_RUN;
    const now = (options.now ?? new Date()).toISOString();
    const custom = Object.entries(changes).filter(([k]) => !BUILT_IN_CHAT_VARIABLES.includes(k));
    const log: Json[] = [];
    // A run's custom set first (its own file), then the window's file with the built-ins and the log.
    if (run !== DEFAULT_CHAT_RUN && custom.length > 0) {
        const runResult = lockedRewrite(context, chatVariablesRunFile(context, workspace, run), ChatVariablesRunSet, (current) => {
            const set = { ...((current?.custom as Json | undefined) ?? {}) };
            for (const [k, v] of custom) {
                const old = set[k] ?? '';
                if (v === null || v === undefined || v === '') delete set[k];
                else set[k] = String(v);
                log.push({ timestamp: now, key: k, oldValue: old, newValue: set[k] ?? '', source: options.source, ...(options.requestId ? { requestId: options.requestId } : {}), run });
            }
            return { run, custom: set };
        }, renderChatVariables, { ...options, expectedRevision: undefined });
        if (!runResult.ok) return runResult;
    }
    return lockedRewrite(context, chatVariablesFile(context, workspace), ChatVariablesWindowSet, (current) => {
        const set: Json = { ...EMPTY_WINDOW_SET, ...(current ?? {}) };
        const customSet = { ...((set.custom as Json | undefined) ?? {}) };
        for (const [k, v] of Object.entries(changes)) {
            if (BUILT_IN_CHAT_VARIABLES.includes(k)) {
                const old = set[k];
                set[k] = k === 'activeProjects' ? (Array.isArray(v) ? v.map(String) : []) : String(v ?? (k === 'todoFile' ? 'all' : ''));
                log.push({ timestamp: now, key: k, oldValue: old, newValue: set[k], source: options.source, ...(options.requestId ? { requestId: options.requestId } : {}) });
            } else if (run === DEFAULT_CHAT_RUN) {
                const old = customSet[k] ?? '';
                if (v === null || v === undefined || v === '') delete customSet[k];
                else customSet[k] = String(v);
                log.push({ timestamp: now, key: k, oldValue: old, newValue: customSet[k] ?? '', source: options.source, ...(options.requestId ? { requestId: options.requestId } : {}) });
            }
        }
        set.custom = customSet;
        set.changeLog = [...((set.changeLog as Json[] | undefined) ?? []), ...log].slice(-CHAT_VARIABLE_CHANGE_LOG_MAX);
        return set;
    }, renderChatVariables, options);
}

// ── The panels and the window state in `_ai/local/` ─────────────────────────────────────────────────────────────

/** The machine-local panel folder, `_ai/local`. */
export const localFolder = (context: PomContext): string => path.join(context.aiFolder, 'local');

/** A file of the machine-local state: where it is, the class it reads into, how it is written. */
export interface LocalStateKind<T> {
    file(context: PomContext, ...names: string[]): string;
    readonly cls: RecordClass<T>;
    render(json: Json): string;
}

const panelYaml = (json: Json): string => stringifyYaml(json, { lineWidth: 120 });
const json2 = (json: Json): string => `${JSON.stringify(json, null, 2)}\n`;

/** The machine-local state files: the prompt panel of a section, the Chat Variables panel, the timed requests, a window's state. */
export const LOCAL_STATE_KINDS = {
    /** `<workspace>.<section>.prompt-panel.yaml`. */
    promptPanel: { file: (c: PomContext, workspace: string, section: string) => path.join(localFolder(c), `${workspace}.${section}.prompt-panel.yaml`), cls: PromptPanelState, render: panelYaml },
    /** `<workspace>.chatvars.yaml`. */
    chatVariablesPanel: { file: (c: PomContext, workspace: string) => path.join(localFolder(c), `${workspace}.chatvars.yaml`), cls: ChatVariablesPanelState, render: panelYaml },
    /** `<host>_<workspace>.timed.yaml`. */
    timedRequests: { file: (c: PomContext, workspace: string, host: string = c.host) => path.join(localFolder(c), `${host}_${workspace}.timed.yaml`), cls: TimedRequestStore, render: panelYaml },
    /** `<window>.window-state.json`. */
    windowState: { file: (c: PomContext, window: string) => path.join(localFolder(c), `${window}.window-state.json`), cls: WindowState, render: json2 },
} as const;

/** A machine-local state file, read. */
export function readLocalState<T>(context: PomContext, kind: LocalStateKind<T>, ...names: string[]): RecordRead<T> {
    return readRecordFile(kind.file(context, ...names), kind.cls);
}

/**
 * Changes a machine-local state file under the lock: [change] gets it as it is now (null without a file) and answers
 * the new state (`undefined`: no change; null deletes the file); written whole as the extension writes that file.
 */
export function updateLocalState<T>(
    context: PomContext,
    kind: LocalStateKind<T>,
    names: readonly string[],
    change: (current: Json | null) => Json | null | undefined,
    options: LockedWriteOptions = {},
): RecordWriteResult {
    return lockedRewrite(context, kind.file(context, ...names), kind.cls, change, (json) => kind.render(json), options);
}
