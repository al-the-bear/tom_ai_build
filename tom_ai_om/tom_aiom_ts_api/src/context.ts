/**
 * The `context` module: the paths every call of the API needs, passed in by its host. The API reads no environment
 * variable, no VS Code setting and no global; `TOM_ATTENTION_DIR` and the like are read by the host and passed here.
 * Also the format-major check that tells the host whether the API can work with a workspace (decision
 * DP-part-definition-4): the API never migrates a format, the migrator does.
 */

import * as fs from 'fs';
import * as path from 'path';

import { AIOM_FORMAT_MAJOR } from 'tom_aiom_ts';
import { parse } from 'yaml';

/** The major version of the object models this API works with: the generated model's. */
export const SUPPORTED_FORMAT_MAJOR: number = AIOM_FORMAT_MAJOR;

/** The file under `_ai` that records the format version of its files. */
export const FORMAT_VERSION_FILE = 'format-version.yaml';

/** What the host passes in: the Tom root, the `_ai` folder, this machine's host name and the attention folder. */
export interface PomContextOptions {
    /** The Tom root (the folder holding `.tom/tom_root.yaml`). */
    readonly tomRoot: string;
    /** The `_ai` folder; default `<tomRoot>/_ai`. A workspace's `_ai` mount (a link) is resolved once. */
    readonly aiFolder?: string;
    /** This machine's host name, as the machine-local files carry it in their paths. */
    readonly host: string;
    /** The Needs-attention folder (the host reads `TOM_ATTENTION_DIR`; default `~/.tom/attention`). */
    readonly attentionFolder: string;
}

/** The paths every call needs, resolved: absolute, `_ai` at its real path, so a todo is never seen twice. */
export interface PomContext {
    readonly tomRoot: string;
    readonly aiFolder: string;
    readonly host: string;
    readonly attentionFolder: string;
}

/** The context from the host's [options]: every path absolute, the `_ai` folder resolved through links. */
export function createPomContext(options: PomContextOptions): PomContext {
    const tomRoot = path.resolve(options.tomRoot);
    const ai = path.resolve(options.aiFolder ?? path.join(tomRoot, '_ai'));
    let aiFolder = ai;
    try {
        aiFolder = fs.realpathSync(ai);
    } catch {
        // An `_ai` that does not exist stays as given; reading it reports the missing file.
    }
    return { tomRoot, aiFolder, host: options.host, attentionFolder: path.resolve(options.attentionFolder) };
}

/** Whether this API can work with a workspace whose files are of the major version `found`. */
export function canWorkWith(found: number): boolean {
    return found === SUPPORTED_FORMAT_MAJOR;
}

/** The outcome of the format check: the major found (null when none can be read), the one supported, and why not. */
export interface FormatCheck {
    readonly found: number | null;
    readonly supported: number;
    readonly canWork: boolean;
    /** Why the API cannot work with the workspace; absent when it can. */
    readonly reason?: string;
}

/**
 * Reads `_ai/format-version.yaml` and says whether this API can work with the workspace: the major it finds against
 * the major it supports. Never throws; a missing or unreadable file is a reason.
 */
export function checkFormat(context: PomContext): FormatCheck {
    const file = path.join(context.aiFolder, FORMAT_VERSION_FILE);
    const supported = SUPPORTED_FORMAT_MAJOR;
    let text: string;
    try {
        text = fs.readFileSync(file, 'utf8');
    } catch {
        return { found: null, supported, canWork: false, reason: `${file} cannot be read` };
    }
    let version: unknown;
    try {
        version = (parse(text) as { version?: unknown } | null)?.version;
    } catch (e) {
        return { found: null, supported, canWork: false, reason: `${file} is no YAML: ${(e as Error).message}` };
    }
    if (typeof version !== 'number' || !Number.isInteger(version)) {
        return { found: null, supported, canWork: false, reason: `${file} names no whole-number version` };
    }
    if (!canWorkWith(version)) {
        return {
            found: version,
            supported,
            canWork: false,
            reason: `the workspace's files are format ${version}, this API works with format ${supported}: ${
                version > supported ? 'a newer API is needed' : 'the migrator brings the workspace up to date'
            }`,
        };
    }
    return { found: version, supported, canWork: true };
}
