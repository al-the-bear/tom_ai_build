/**
 * A todo's `decisions`: the things the user has to decide before the todo can start, as pure functions over the
 * values the files hold (written new from the extension's behaviour; no file is read or written here).
 *
 * A todo waiting on one carries the stored `decision-needed` status. Answering a decision never changes the status:
 * the todo leaves `decision-needed` only by an explicit status ([releasedStatus] for the Q&A editor's Answer done).
 * Every decision [normaliseTodoDecisions] returns has a non-empty `summary`; an entry with nothing to say is dropped
 * on its own, so one bad hand-written entry does not cost the good ones.
 */

import { AiomFormatError, TodoDecisionAction } from 'tom_aiom_ts';

/** One decision in the file's JSON form (`TodoDecision` of the generated model, its keys as written). */
export interface TodoDecisionEntry {
    /** One-line label: what has to be decided. Never blank. */
    readonly summary: string;
    /** The full question, its context and options. */
    readonly decision_needed?: string;
    /** What the user decided; absent while open. */
    readonly decision?: string;
    /** The buttons the Q&A editor shows on it (each a `TodoDecisionAction`). */
    readonly actions?: readonly Readonly<Record<string, unknown>>[];
}

/** The longest summary derived from `decision_needed`, so the collapsed row stays one line. */
export const MAX_DERIVED_SUMMARY = 120;

/** The most actions one decision carries. */
export const MAX_DECISION_ACTIONS = 8;

/** The kinds of a decision's action. */
export const DECISION_ACTION_KINDS: readonly string[] = [
    'suggestTodo', 'fileIntoGroup', 'queueTodo', 'sendPrompt', 'sendToQuestMaster', 'answer', 'run', 'copy',
];

/** Where in a queue an action's item goes. */
export const DECISION_ACTION_PLACES: readonly string[] = ['end', 'top', 'next'];

const ACTION_ID = /^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$/;
const TODO_REF = /^[^/\s]+\/[^/\s]+$/;

const text = (value: unknown): string | undefined => {
    if (typeof value !== 'string') return undefined;
    const trimmed = value.trim();
    return trimmed === '' ? undefined : trimmed;
};

const filled = (value: unknown): value is string => typeof value === 'string' && value.trim() !== '';

/**
 * Why the action [raw] does not read, or null: an object read by the generated `TodoDecisionAction`, an id of
 * letters, digits, `.`, `_`, `-` that is not `dismiss`, a label, a known kind with the fields that kind needs, a known
 * queue place.
 */
export function decisionActionError(raw: unknown): string | null {
    if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) return 'an action is an object {id, label, kind, ...}';
    const r = raw as Record<string, unknown>;
    const id = filled(r.id) ? r.id : undefined;
    if (id === undefined || !ACTION_ID.test(id) || id === 'dismiss') {
        return `action id ${JSON.stringify(r.id)}: letters, digits, '.', '_', '-' (not 'dismiss')`;
    }
    if (!filled(r.label)) return `action ${id}: \`label\` is required`;
    const kind = r.kind;
    if (typeof kind !== 'string' || !DECISION_ACTION_KINDS.includes(kind)) {
        return `action ${id}: \`kind\` is one of ${DECISION_ACTION_KINDS.join(', ')}`;
    }
    if ((kind === 'run' || kind === 'copy') && !filled(r.command)) return `action ${id}: a ${kind} action needs \`command\``;
    if (kind === 'queueTodo' && !TODO_REF.test(String(r.todo ?? ''))) {
        return `action ${id}: a queueTodo action needs \`todo\` as <quest>/<todo id>`;
    }
    if ((kind === 'sendPrompt' || kind === 'sendToQuestMaster') && !filled(r.prompt)) {
        return `action ${id}: a ${kind} action needs \`prompt\``;
    }
    if (kind === 'suggestTodo' || kind === 'fileIntoGroup') {
        const record = r.record;
        if (record === null || typeof record !== 'object' || Array.isArray(record) || !filled((record as Record<string, unknown>).id)) {
            return `action ${id}: a ${kind} action needs \`record\`: the complete todo record with its id`;
        }
    }
    if (r.position !== undefined && !DECISION_ACTION_PLACES.includes(r.position as string)) {
        return `action ${id}: \`position\` is one of ${DECISION_ACTION_PLACES.join(', ')}`;
    }
    try {
        const issues = TodoDecisionAction.fromJson(r).validate();
        if (issues.length > 0) return `action ${id}: ${issues[0].path} ${issues[0].message}`.trim();
    } catch (e) {
        if (e instanceof AiomFormatError) return `action ${id}: ${e.path} ${e.code} ${e.detail}`.trim();
        throw e;
    }
    return null;
}

/** Why the list [raw] (undefined or null: none) is no list of actions, or null. */
export function decisionActionsListError(raw: unknown): string | null {
    if (raw === undefined || raw === null) return null;
    if (!Array.isArray(raw)) return '`actions` is a list of {id, label, kind, ...}';
    if (raw.length > MAX_DECISION_ACTIONS) return `at most ${MAX_DECISION_ACTIONS} actions`;
    const ids = new Set<string>();
    for (const a of raw) {
        const problem = decisionActionError(a);
        if (problem !== null) return problem;
        const id = (a as Record<string, unknown>).id as string;
        if (ids.has(id)) return `action id ${id} twice`;
        ids.add(id);
    }
    return null;
}

/** Why the `actions` of a `decisions` list [raw] do not read (naming the decision), or undefined. */
export function decisionActionsError(raw: unknown): string | undefined {
    if (!Array.isArray(raw)) return undefined;
    for (const [i, d] of raw.entries()) {
        if (d === null || typeof d !== 'object' || (d as { actions?: unknown }).actions === undefined) continue;
        const problem = decisionActionsListError((d as { actions?: unknown }).actions);
        if (problem !== null) return `decisions[${i}].actions: ${problem}.`;
    }
    return undefined;
}

function deriveSummary(decisionNeeded: string): string {
    const firstLine = decisionNeeded.split('\n')[0].trim();
    return firstLine.length > MAX_DERIVED_SUMMARY ? `${firstLine.slice(0, MAX_DERIVED_SUMMARY)}…` : firstLine;
}

function normaliseOne(raw: unknown): TodoDecisionEntry | undefined {
    // A bare string is a decision with a summary only.
    if (typeof raw === 'string') {
        const summary = text(raw);
        return summary === undefined ? undefined : { summary };
    }
    if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
    const source = raw as Record<string, unknown>;
    const decisionNeeded = text(source.decision_needed);
    // An explicit summary is the writer's own label; only a missing one is derived.
    const summary = text(source.summary) ?? (decisionNeeded === undefined ? undefined : deriveSummary(decisionNeeded));
    if (summary === undefined) return undefined;
    const decision = text(source.decision);
    // A list of actions that does not read is left out whole (writers refuse one first: decisionActionsError).
    const actions = Array.isArray(source.actions) && source.actions.length > 0 && decisionActionsListError(source.actions) === null
        ? (source.actions as Record<string, unknown>[]).map((a) => ({ ...a }))
        : undefined;
    return {
        summary,
        ...(decisionNeeded === undefined ? {} : { decision_needed: decisionNeeded }),
        ...(decision === undefined ? {} : { decision }),
        ...(actions === undefined ? {} : { actions }),
    };
}

/**
 * The `decisions` value of a todo [raw] as read: every entry with a summary, the others dropped. Undefined — never
 * `[]` — when there is nothing, so a todo without decisions does not grow a `decisions: []` key on its next write.
 */
export function normaliseTodoDecisions(raw: unknown): TodoDecisionEntry[] | undefined {
    if (!Array.isArray(raw)) return undefined;
    const out: TodoDecisionEntry[] = [];
    for (const entry of raw) {
        const decision = normaliseOne(entry);
        if (decision !== undefined) out.push(decision);
    }
    return out.length > 0 ? out : undefined;
}

/** Whether the user has recorded what they decided. */
export function isDecisionResolved(decision: Pick<TodoDecisionEntry, 'decision'>): boolean {
    return text(decision.decision) !== undefined;
}

/** Whether at least one of [decisions] still waits for the user. */
export function hasUnresolvedDecisions(decisions: readonly TodoDecisionEntry[] | undefined): boolean {
    return Array.isArray(decisions) && decisions.some((d) => !isDecisionResolved(d));
}

/** How many decisions of [raw] (any form the files hold) are still open. */
export function openDecisionCount(raw: unknown): number {
    return (normaliseTodoDecisions(raw) ?? []).filter((d) => !isDecisionResolved(d)).length;
}

/** The option letters a decision text offers — `(a)`, `(b)`, … — in order of first appearance, lower case. */
export function decisionOptionLetters(decisionText: string | undefined): string[] {
    const out: string[] = [];
    for (const m of (decisionText ?? '').matchAll(/(?:^|[\s*_])\(([a-z])\)/gim)) {
        const letter = m[1].toLowerCase();
        if (!out.includes(letter)) out.push(letter);
    }
    return out;
}

/**
 * The decisions of [raw] with decision [index]'s answer set to [answer] (trimmed; empty clears it): the whole list,
 * nothing else. Undefined for an unknown index.
 */
export function setDecisionText(raw: unknown, index: number, answer: string): TodoDecisionEntry[] | undefined {
    const decisions = normaliseTodoDecisions(raw);
    if (decisions === undefined || !Number.isInteger(index) || index < 0 || index >= decisions.length) return undefined;
    const value = answer.trim();
    return decisions.map((d, i) => {
        if (i !== index) return d;
        const { decision: _old, ...rest } = d;
        return value === '' ? rest : { ...rest, decision: value };
    });
}

/** The status a todo leaves `decision-needed` for by hand: `group` for a group todo (it has members), else `not-started`. */
export function releasedStatus(todo: { readonly comprised_of?: unknown }): 'group' | 'not-started' {
    return Array.isArray(todo.comprised_of) && todo.comprised_of.length > 0 ? 'group' : 'not-started';
}

/** The statuses a todo leaves by itself for `decision-needed` when it gets an open decision. */
const INTO_DECISION_NEEDED: ReadonlySet<string> = new Set(['not-started', 'in-progress']);

/**
 * The status a todo is filed with: `decision-needed` when it carries an open decision and was given no status or
 * `not-started` / `in-progress`; else the status it was given (blocked, group and closed todos keep theirs).
 */
export function filedStatus(status: string | undefined, decisions: unknown): string | undefined {
    if (status !== undefined && !INTO_DECISION_NEEDED.has(status)) return status;
    return openDecisionCount(decisions) > 0 ? 'decision-needed' : status;
}

/**
 * The status an update moves a todo into by itself: `decision-needed` when the update writes `decisions` with more
 * open entries than the todo had, names no status of its own, and the todo is `not-started` / `in-progress`.
 * Undefined otherwise: answering a decision (fewer open entries) never changes the status.
 */
export function statusForNewOpenDecision(
    before: { readonly status?: unknown; readonly decisions?: unknown },
    updates: { readonly status?: unknown; readonly decisions?: unknown },
): 'decision-needed' | undefined {
    if (updates.status !== undefined || updates.decisions === undefined) return undefined;
    if (!INTO_DECISION_NEEDED.has(String(before.status ?? 'not-started'))) return undefined;
    return openDecisionCount(updates.decisions) > openDecisionCount(before.decisions) ? 'decision-needed' : undefined;
}

/** What answering decisions writes: the whole `decisions` list, never the status. */
export interface DecisionAnswerUpdate {
    readonly decisions: TodoDecisionEntry[];
}

/**
 * Answers decision [index] of [raw] with [answer] (trimmed; the option letter first when one was picked,
 * `(b) because …`). Undefined for an unknown index or an empty answer.
 */
export function answerTodoDecision(raw: unknown, index: number, answer: string): DecisionAnswerUpdate | undefined {
    const decisions = normaliseTodoDecisions(raw);
    const value = answer.trim();
    if (decisions === undefined || value === '' || !Number.isInteger(index) || index < 0 || index >= decisions.length) {
        return undefined;
    }
    return { decisions: decisions.map((d, i) => (i === index ? { ...d, decision: value } : d)) };
}

/**
 * Answers several decisions of [raw] at once: [answers] maps an index to its answer; empty answers and unknown indexes
 * are passed by. Undefined when nothing was answered.
 */
export function answerTodoDecisions(raw: unknown, answers: Readonly<Record<number, string>>): DecisionAnswerUpdate | undefined {
    let decisions = normaliseTodoDecisions(raw);
    if (decisions === undefined) return undefined;
    let changed = false;
    for (const [key, answer] of Object.entries(answers)) {
        const next = answerTodoDecision(decisions, Number(key), answer);
        if (next !== undefined) {
            decisions = next.decisions;
            changed = true;
        }
    }
    return changed ? { decisions } : undefined;
}
