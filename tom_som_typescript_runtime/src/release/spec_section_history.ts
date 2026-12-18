/**
 * One section's history through a release, read from the release's round
 * change reports (`tom_specs_release_cycles.md` §RCY-MRK-RND; the report
 * format, `tom_specs_change_report.md`) — a port of
 * `tom_som_dart_runtime/lib/src/release/spec_section_history.dart`.
 *
 * {@link SpecChangeReport.read} reads a round report: its embedded section
 * (checked against `change-report/1.1`) and its changed sections as they
 * stood and stand. {@link sectionHistory} takes the reports of one release, in
 * round order, follows one section through them — by its path, and once known
 * by its section-id chain, which a move keeps and whose renames the reports
 * record — and writes the history document: the section as it stood at the
 * release's base with every change of the release marked, then the section
 * round by round. Finding the reports, ordering them by their end commits and
 * writing the file are the caller's (`tomspecs :spec-section-history`).
 */

import { parseEmbeddedYaml } from '../spec_embedded';
import { SpecJsonSchemaChecker, SpecSchemaResolver } from '../spec_json_schema';
import {
  SpecReleaseChangeMark,
  conflictBlocksOf,
  formatChangeToken,
  releaseChangeMarksOf,
  releaseCleanText,
  removeAnnotationBlocksText,
} from '../spec_review_annotations';
import { specMarkdownTableRow } from '../spec_markdown_table';
import { K_CHANGE_REPORT_SCHEMA_ID } from './spec_round_end';

/** Why reports are not read, or no history is written from them. */
export const SpecSectionHistoryRefusalCode = {
  /**
   * A report does not read: no `CHANGES` section, YAML that does not parse,
   * or a value that fails `change-report.schema.json`.
   */
  REPORT_INVALID: 'reportInvalid',
  /** A report given is not a round report (`kind: base-to-release`). */
  NOT_ROUND: 'notRound',
  /** The reports are of more than one release: a history covers one. */
  MIXED_RELEASES: 'mixedReleases',
} as const;

/** A {@link SpecSectionHistoryRefusalCode} value. */
export type SpecSectionHistoryRefusalCodeValue =
  (typeof SpecSectionHistoryRefusalCode)[keyof typeof SpecSectionHistoryRefusalCode];

/** Reports {@link SpecChangeReport.read} or {@link sectionHistory} does not take. */
export class SpecSectionHistoryRefusal extends Error {
  /** Why. */
  readonly code: SpecSectionHistoryRefusalCodeValue;
  /** The report it concerns (its name), when one. */
  readonly concerns: string | null;

  constructor(
    code: SpecSectionHistoryRefusalCodeValue,
    message: string,
    options: { concerns?: string | null } = {},
  ) {
    super(message);
    this.name = 'SpecSectionHistoryRefusal';
    this.code = code;
    this.concerns = options.concerns ?? null;
    Object.setPrototypeOf(this, SpecSectionHistoryRefusal.prototype);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { code: this.code, concerns: this.concerns, message: this.message };
  }

  toString(): string {
    return `SpecSectionHistoryRefusal(${this.code}): ${this.message}`;
  }
}

/** One changed section of a change report (`CS-<n>`). */
export class SpecChangeReportSection {
  /** Its number in the report. */
  readonly number: number;
  /** The document. */
  readonly document: string;
  /** The section's path (the earlier one for a removed item). */
  readonly path: string;
  /** Its section-id chain. */
  readonly chain: string;
  /**
   * Its part of the rendition at the round start, every marker as written;
   * null when it did not exist then.
   */
  readonly start: string | null;
  /** The same as it stood at the round's end; null when it was removed. */
  readonly now: string | null;

  constructor(init: {
    number: number;
    document: string;
    path: string;
    chain: string;
    start: string | null;
    now: string | null;
  }) {
    this.number = init.number;
    this.document = init.document;
    this.path = init.path;
    this.chain = init.chain;
    this.start = init.start;
    this.now = init.now;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      number: this.number,
      document: this.document,
      path: this.path,
      chain: this.chain,
      start: this.start,
      now: this.now,
    };
  }
}

/** A value of a report's data as Dart reads `data[key] as String?`. */
function _optString(m: ReadonlyMap<string, unknown>, key: string): string | null {
  const v = m.get(key);
  return v === undefined || v === null ? null : (v as string);
}

const _CHANGES_HEADING = /^## <!--\[CHANGES\]-->/;
const _SECTION_HEADING = /^### <!--\[CS-([0-9]+)\]--> (.*)$/;
const _PART_HEADING = /^#### <!--\[(START|NOW)-[0-9]+\]-->/;
const _FENCE = /^(`{3,})([A-Za-z]*)$/;

/** A change report as {@link SpecChangeReport.read} reads it. */
export class SpecChangeReport {
  constructor(
    /** What the report is called (its file), for messages and the history's header. */
    readonly name: string,
    /** The embedded section's value (`change-report.schema.json`), every mapping a `Map`. */
    readonly data: ReadonlyMap<string, unknown>,
    /** The changed sections, in the report's order. */
    readonly sections: readonly SpecChangeReportSection[],
  ) {}

  /** `round` or `base-to-release`. */
  get kind(): string {
    return this.data.get('kind') as string;
  }

  /** The product of the release. */
  get product(): string {
    return this.data.get('product') as string;
  }

  /** The release's version. */
  get version(): string {
    return this.data.get('version') as string;
  }

  /** The round (`round-2`); null for a report that is no round report. */
  get round(): string | null {
    return _optString(this.data, 'round');
  }

  /** The review's step folder, or null. */
  get step(): string | null {
    return _optString(this.data, 'step');
  }

  /** The commit the round started at. */
  get fromCommit(): string | null {
    return _optString(this.data, 'fromCommit');
  }

  /** The commit the round ended at. */
  get toCommit(): string | null {
    return _optString(this.data, 'toCommit');
  }

  /** Every change entry (`$defs/change`), in the report's order. */
  get changes(): Map<string, unknown>[] {
    return (this.data.get('changes') as unknown[]).map((c) => c as Map<string, unknown>);
  }

  /**
   * The dependency update's planning writes (`$defs/planningWrite`,
   * `change-report.schema.json` 1.1), in the report's order; empty for a
   * report that lists none (every 1.0 report).
   */
  get planningWrites(): Map<string, unknown>[] {
    const list = this.data.get('planningWrites');
    return Array.isArray(list) ? list.map((w) => w as Map<string, unknown>) : [];
  }

  /**
   * Reads the change report `markdown` (`change-report/1.0` or `1.2`), called `name`.
   * Its embedded section is checked against `change-report.schema.json`,
   * found by `options.schemas` (default: the bundled copies). Throws a
   * {@link SpecSectionHistoryRefusal} (`reportInvalid`).
   */
  static read(
    markdown: string,
    name: string,
    options: { schemas?: SpecSchemaResolver | null } = {},
  ): SpecChangeReport {
    const invalid = (why: string): SpecSectionHistoryRefusal =>
      new SpecSectionHistoryRefusal(SpecSectionHistoryRefusalCode.REPORT_INVALID, `${name}: ${why}`, {
        concerns: name,
      });
    const lines = markdown.split('\n');

    // One pass over the lines, the report's own fenced blocks taken whole
    // (a part's fence is longer than any fence inside it, so a part's
    // headings and fences are never read as the report's).
    let yaml: string | null = null;
    let inChanges = false;
    const sections: SpecChangeReportSection[] = [];
    let cs: RegExpExecArray | null = null;
    let document: string | null = null;
    let path: string | null = null;
    let start: string | null = null;
    let now: string | null = null;
    let part: string | null = null;
    const finish = (): void => {
      if (cs === null) return;
      if (document === null || path === null) {
        throw invalid(`CS-${cs[1]} names no Document or Path`);
      }
      const title = cs[2];
      const prefix = `${document}: `;
      sections.push(
        new SpecChangeReportSection({
          number: parseInt(cs[1], 10),
          document,
          path,
          chain: title.startsWith(prefix) ? title.substring(prefix.length) : title,
          start,
          now,
        }),
      );
      cs = null;
      document = path = start = now = part = null;
    };

    for (let k = 0; k < lines.length; k++) {
      const line = lines[k];
      const open = _FENCE.exec(line);
      if (open !== null) {
        const close = lines.indexOf(open[1], k + 1);
        if (close < 0) {
          throw invalid(`the fenced block at line ${k + 1} is not closed`);
        }
        const text = lines.slice(k + 1, close).join('\n');
        if (cs !== null && part === 'START') {
          start = text;
        } else if (cs !== null && part === 'NOW') {
          now = text;
        } else if (inChanges) {
          yaml ??= text;
        }
        part = null;
        k = close;
        continue;
      }
      if (_CHANGES_HEADING.test(line)) {
        finish();
        inChanges = true;
        continue;
      }
      const h = _SECTION_HEADING.exec(line);
      if (h !== null) {
        finish();
        cs = h;
        continue;
      }
      const p = _PART_HEADING.exec(line);
      if (p !== null) {
        part = p[1];
        continue;
      }
      if (line.startsWith('#')) {
        finish();
        inChanges = false;
        continue;
      }
      if (cs === null) continue;
      if (line.startsWith('Document: ')) {
        document = line.substring('Document: '.length);
      } else if (line.startsWith('Path: ')) {
        path = line.substring('Path: '.length);
      }
    }
    finish();

    // The embedded section, checked against its schema.
    if (yaml === null) throw invalid('it has no CHANGES section with a block');
    const parsed = parseEmbeddedYaml(yaml);
    if (parsed.errors.length > 0 || !(parsed.value instanceof Map)) {
      throw invalid('its CHANGES block does not read as a YAML map');
    }
    const value = parsed.value as Map<string, unknown>;
    const resolver = options.schemas ?? new SpecSchemaResolver();
    const schema = resolver.resolve(K_CHANGE_REPORT_SCHEMA_ID);
    if (schema === null) {
      throw invalid(`the schema ${K_CHANGE_REPORT_SCHEMA_ID} is not found`);
    }
    const result = new SpecJsonSchemaChecker(resolver).check(value, schema, K_CHANGE_REPORT_SCHEMA_ID);
    if (result.errors.length > 0) {
      const e = result.errors[0];
      throw invalid(
        'its CHANGES block fails change-report/1.1 at ' +
          `${e.path.length === 0 ? '/' : e.path}: ${e.message}`,
      );
    }
    return new SpecChangeReport(name, value, sections);
  }
}

/** One round of a section's history. */
export class SpecSectionRound {
  constructor(
    /** The report it comes from. */
    readonly report: SpecChangeReport,
    /** The section as the report holds it. */
    readonly section: SpecChangeReportSection,
    /** The report's changes of the section, in the report's order. */
    readonly changes: readonly Map<string, unknown>[],
  ) {}

  /** The change items of its changes, in order, each once. */
  get changeItems(): string[] {
    const items: string[] = [];
    for (const c of this.changes) {
      for (const i of c.get('changeItems') as string[]) {
        if (!items.includes(i)) items.push(i);
      }
    }
    return items;
  }

  /** How many of its changes were made without a mark. */
  get unattributed(): number {
    return this.changes.filter((c) => c.get('unattributed') === true).length;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      report: this.report.name,
      round: this.report.round,
      step: this.report.step,
      fromCommit: this.report.fromCommit,
      toCommit: this.report.toCommit,
      path: this.section.path,
      chain: this.section.chain,
      changeItems: this.changeItems,
      unattributed: this.unattributed,
      added: this.section.start === null,
      removed: this.section.now === null,
    };
  }
}

/** What {@link sectionHistory} answers. */
export class SpecSectionHistory {
  /** The section's path as asked. */
  readonly section: string;
  /** The document, when the rounds name one; null without history. */
  readonly document: string | null;
  /** The section's section-id chain (its latest); null without history. */
  readonly chain: string | null;
  /** The reports read, in order. */
  readonly reports: readonly SpecChangeReport[];
  /** The rounds that changed the section, in order; empty: no history. */
  readonly rounds: readonly SpecSectionRound[];
  /** The history document; null without history. */
  readonly markdown: string | null;

  constructor(init: {
    section: string;
    document: string | null;
    chain: string | null;
    reports: readonly SpecChangeReport[];
    rounds: readonly SpecSectionRound[];
    markdown: string | null;
  }) {
    this.section = init.section;
    this.document = init.document;
    this.chain = init.chain;
    this.reports = init.reports;
    this.rounds = init.rounds;
    this.markdown = init.markdown;
  }

  /** Whether any report holds the section. */
  get hasHistory(): boolean {
    return this.rounds.length > 0;
  }

  /** The newest end commit of the reports read. */
  get newestCommit(): string | null {
    return this.reports.length === 0 ? null : this.reports[this.reports.length - 1].toCommit;
  }

  /** The canonical JSON form (without the document's text). */
  toJson(): Record<string, unknown> {
    return {
      section: this.section,
      document: this.document,
      chain: this.chain,
      reports: this.reports.map((r) => r.name),
      newestCommit: this.newestCommit,
      rounds: this.rounds.map((r) => r.toJson()),
      noHistory: !this.hasHistory,
    };
  }
}

/** The options of {@link sectionHistory}. */
export interface SectionHistoryOptions {
  /** The section: a document path, the root's section id first. */
  section: string;
  /** Its section-id chain, when known. */
  chain?: string | null;
  /** Only sections of this document. */
  document?: string | null;
}

/**
 * The history of the section `options.section` (a document path, the root's
 * section id first) through the round reports `reports` of one release, in
 * round order:
 *
 * 1. every report must be a round report (`notRound`) of the same product and
 *    version (`mixedReleases`);
 * 2. the section is followed from the newest report back: a changed section
 *    of a report is the section's when its path is `section` — or, once its
 *    section-id chain is known (`chain` when given, else that of the newest
 *    section found by path), when its chain is one the section has held: a
 *    move keeps the chain, a rename of its section id is recorded as an
 *    `itemId` change and adds the old chain; `document` narrows it to one
 *    document;
 * 3. the history document ({@link SpecSectionHistory.markdown}): a header (the
 *    release, the section's path and chain, the reports read, the newest end
 *    commit); the section as it stood at the release's base — the original of
 *    the earliest round holding it — with every change of the release marked,
 *    each mark naming the change items of the round marks it overlaps, the
 *    conflict blocks as the rounds recorded them and a removal; then each
 *    round's section as its report holds it, with the round, the step, the
 *    change items, the two commits and its changes, unattributed ones flagged.
 *
 * No report holding the section: no rounds, no document. Throws a
 * {@link SpecSectionHistoryRefusal}.
 */
export function sectionHistory(
  reports: readonly SpecChangeReport[],
  options: SectionHistoryOptions,
): SpecSectionHistory {
  const section = options.section;
  const chain = options.chain ?? null;
  const document = options.document ?? null;
  for (const r of reports) {
    if (r.kind !== 'round') {
      throw new SpecSectionHistoryRefusal(
        SpecSectionHistoryRefusalCode.NOT_ROUND,
        `${r.name} is a ${r.kind} report, not a round report`,
        { concerns: r.name },
      );
    }
  }
  for (const r of reports.slice(1)) {
    const first = reports[0];
    if (r.product !== first.product || r.version !== first.version) {
      throw new SpecSectionHistoryRefusal(
        SpecSectionHistoryRefusalCode.MIXED_RELEASES,
        `${r.name} is of ${r.product} ${r.version}, ${first.name} of ` +
          `${first.product} ${first.version}: a history covers one release`,
        { concerns: r.name },
      );
    }
  }

  const chains = new Set<string>(chain !== null ? [chain] : []);
  const found: SpecSectionRound[] = [];
  for (const r of [...reports].reverse()) {
    const changes = r.changes;
    for (const s of r.sections) {
      if (document !== null && s.document !== document) continue;
      const hit = chains.size === 0 ? s.path === section : chains.has(s.chain);
      if (!hit) continue;
      chains.add(s.chain);
      const own = changes.filter((c) => c.get('document') === s.document && c.get('section') === s.path);
      for (const c of own) {
        if (c.get('what') !== 'itemId') continue;
        const segments = s.chain.split(' > ');
        const old = c.get('old');
        if (segments[segments.length - 1] === c.get('new') && typeof old === 'string') {
          segments[segments.length - 1] = old;
          chains.add(segments.join(' > '));
        }
      }
      found.unshift(new SpecSectionRound(r, s, own));
      break;
    }
  }
  if (found.length === 0) {
    return new SpecSectionHistory({
      section,
      document,
      chain,
      reports,
      rounds: [],
      markdown: null,
    });
  }
  const last = found[found.length - 1].section;
  const ids = new Set<string>();
  for (const c of chains) {
    const segments = c.split(' > ');
    ids.add(segments[segments.length - 1]);
  }
  return new SpecSectionHistory({
    section,
    document: last.document,
    chain: last.chain,
    reports,
    rounds: found,
    markdown: _history(section, last, reports, found, ids),
  });
}

// ---------------------------------------------------------------------------
// The document
// ---------------------------------------------------------------------------

/** A value as Dart's string interpolation writes it (`null` for none). */
function _str(v: unknown): string {
  return v === undefined || v === null ? 'null' : String(v);
}

function _trimRight(s: string): string {
  return s.trimEnd();
}

function _history(
  section: string,
  last: SpecChangeReportSection,
  reports: readonly SpecChangeReport[],
  rounds: readonly SpecSectionRound[],
  ids: ReadonlySet<string>,
): string {
  const first = reports[0];
  const out: string[] = [];
  const w = (line = ''): void => {
    out.push(line, '\n');
  };
  w(`# <!--[SECTION-HISTORY]--> Section History: ${last.chain}`);
  w();
  w(`Product: ${first.product}`);
  w(`Version: ${first.version}`);
  w(`Document: ${last.document}`);
  w(`Section: ${section}`);
  w(`Chain: ${last.chain}`);
  w(`Reports: ${reports.map((r) => `${_str(r.round)} (${r.name})`).join(', ')}`);
  w(`NewestCommit: ${_str(reports[reports.length - 1].toCommit)}`);
  w(`Rounds: ${rounds.map((r) => _str(r.report.round)).join(', ')}`);

  // Through the release.
  const base = rounds[0].section.start;
  const lastRound = rounds[rounds.length - 1];
  const removed = lastRound.section.now === null;
  const newest = lastRound.section.now ?? lastRound.section.start ?? '';
  const marks: SpecReleaseChangeMark[] = [];
  for (const r of rounds) marks.push(...releaseChangeMarksOf(r.section.now ?? ''));
  w();
  w('## <!--[THROUGH-RELEASE]--> Through the Release');
  w();
  w(
    base === null
      ? "The section did not exist at the release's base: it was added in " +
          `${_str(rounds[0].report.round)}. Every change of the release is ` +
          'marked, each naming the change items of the round marks it ' +
          'overlaps.'
      : "The section as it stood at the release's base (the start of " +
          `${_str(rounds[0].report.round)}), every change of the release ` +
          'marked, each naming the change items of the round marks it ' +
          'overlaps.',
  );
  w();
  w(_trimRight(_markedDiff(_clean(base ?? '', ids), _clean(newest, ids), marks)));
  if (removed) {
    const items = lastRound.changeItems;
    w();
    w(
      `Removed in ${_str(lastRound.report.round)}` +
        `${items.length === 0 ? '' : ` (${items.join(', ')})`}` +
        `${lastRound.unattributed > 0 ? ', unattributed' : ''}.`,
    );
  }
  const conflicts: string[] = [];
  for (const r of rounds) {
    for (const c of conflictBlocksOf(r.section.now ?? '')) {
      if (conflicts.includes(c)) continue;
      conflicts.push(c);
      w();
      w(`Conflict recorded in ${_str(r.report.round)}:`);
      w();
      w(c);
    }
  }

  // Round by round.
  w();
  w('## <!--[ROUNDS]--> Round by Round');
  for (let k = 0; k < rounds.length; k++) {
    const r = rounds[k];
    const s = r.section;
    const items = r.changeItems;
    w();
    w(`### <!--[ROUND-${k + 1}]--> ${_str(r.report.round)}`);
    w();
    w(`Report: ${r.report.name}`);
    if (r.report.step !== null) w(`Step: ${r.report.step}`);
    w(`FromCommit: ${_str(r.report.fromCommit)}`);
    w(`ToCommit: ${_str(r.report.toCommit)}`);
    w(`Path: ${s.path}`);
    w(`ChangeItems: ${items.length === 0 ? '-' : items.join(', ')}`);
    w(`Unattributed: ${r.unattributed}`);
    w(`Changes: ${r.changes.map(_describe).join('; ')}`);
    w();
    if (s.start === null) w('Added in this round.\n');
    if (s.now !== null) {
      w(_trimRight(_display(s.now)));
    } else {
      w('Removed in this round; it stood:');
      w();
      w(_trimRight(_display(s.start ?? '')));
    }
  }
  return out.join('');
}

/** How a change entry reads in a round's `Changes:` field. */
function _describe(c: ReadonlyMap<string, unknown>): string {
  const w = c.get('what');
  let what: string;
  if (w === 'formField') {
    what = `form field ${_str(c.get('field'))}`;
  } else if (w === 'item') {
    const id = c.get('sectionId');
    what = `item ${_str(id === undefined || id === null ? c.get('path') : id)}`;
  } else if (w === 'itemId') {
    what = 'section id';
  } else if (typeof w === 'string') {
    what = w;
  } else {
    what = '';
  }
  const items = c.get('changeItems') as string[];
  return (
    `${_str(c.get('kind'))} ${what}` +
    `${items.length === 0 ? '' : ` (${items.join(', ')})`}` +
    `${c.get('unattributed') === true ? ', unattributed' : ''}`
  );
}

const _HASH_HEADING = /^#+ (.*)$/;
const _DIV_HEADING = /^<div class="heading[0-9]+"[^>]*>(.*)<\/div>$/;
const _KEY_VALUE = /<!--\[[^\]]*\][^>]*-->\s*/g;
const _ANCHOR = /<a id="[^"]*"><\/a>\s?/g;

/**
 * A section's part as the history shows it: its heading line a bold
 * `Heading:` line without its key-value region, every anchor removed — a part
 * is shown inside the history, whose own headings frame it.
 */
function _display(part: string): string {
  const lines = part.split('\n');
  for (let k = 0; k < lines.length; k++) {
    let line = lines[k];
    if (k === 0) {
      const h = _HASH_HEADING.exec(line) ?? _DIV_HEADING.exec(line);
      if (h !== null) {
        line = `**Heading:** ${h[1].replace(_KEY_VALUE, '')}`;
      }
    }
    lines[k] = line.replace(_ANCHOR, '');
  }
  return lines.join('\n');
}

const _HEADING_ID = /<!--\[([^\]]+)\]/;
const _CELL_SPLIT = /(?<!\\)\|/;

/**
 * `part` as the release has it, shown: its release change marks accepted, its
 * review marks rejected, its blocks removed — and, when `part` is its list's
 * part holding the section as a row of the list's table (an item without a
 * heading of its own: `ids` are the section ids it has held), cut to that
 * row, shown as its own section would show it, so that it compares with a
 * later part where the item has its own heading.
 */
function _clean(part: string, ids: ReadonlySet<string>): string {
  const m = _HEADING_ID.exec(part.split('\n')[0]);
  const own = m === null ? null : m[1];
  const shown = _display(removeAnnotationBlocksText(releaseCleanText(part)));
  if (own === null || ids.has(own)) return shown;
  return _rowView(shown, ids) ?? shown;
}

function _cells(row: string): string[] {
  const cells = row.trim().split(_CELL_SPLIT);
  return cells.slice(1, cells.length - 1).map((c) => c.trim());
}

/**
 * The row of `shown` (a list's part as {@link _display} shows it) whose first
 * cell is one of `ids`, as its item's own part: a heading naming the id and a
 * table of the row's other columns by their column labels; null when no table
 * row names one of `ids`.
 */
function _rowView(shown: string, ids: ReadonlySet<string>): string | null {
  const lines = shown.split('\n');
  for (let k = 0; k < lines.length; k++) {
    const line = lines[k];
    if (!line.startsWith('|')) continue;
    const cells = _cells(line);
    if (cells.length === 0 || !ids.has(cells[0])) continue;
    let h = k;
    while (h > 0 && lines[h - 1].startsWith('|')) {
      h--;
    }
    if (h >= k - 1) return null;
    const labels = _cells(lines[h]);
    let b = `**Heading:** ${cells[0]}\n\n| TomSpecField | Value |\n| --- | --- |`;
    for (let c = 1; c < cells.length && c < labels.length; c++) {
      b += `\n${specMarkdownTableRow([labels[c], cells[c]])}`;
    }
    return b;
  }
  return null;
}

// ---------------------------------------------------------------------------
// The marked difference
// ---------------------------------------------------------------------------

type _Op = [string, string];

/**
 * The operations of a longest common subsequence of `a` and `b`: `=` kept,
 * `-` only in `a`, `+` only in `b`; on a tie the one in `a` first.
 */
function _lcs(a: readonly string[], b: readonly string[]): _Op[] {
  const n = a.length;
  const m = b.length;
  const dp: Int32Array[] = [];
  for (let i = 0; i <= n; i++) dp.push(new Int32Array(m + 1));
  for (let i = n - 1; i >= 0; i--) {
    for (let j = m - 1; j >= 0; j--) {
      dp[i][j] =
        a[i] === b[j]
          ? dp[i + 1][j + 1] + 1
          : dp[i + 1][j] >= dp[i][j + 1]
            ? dp[i + 1][j]
            : dp[i][j + 1];
    }
  }
  const ops: _Op[] = [];
  let i = 0;
  let j = 0;
  while (i < n && j < m) {
    if (a[i] === b[j]) {
      ops.push(['=', a[i]]);
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      ops.push(['-', a[i++]]);
    } else {
      ops.push(['+', b[j++]]);
    }
  }
  while (i < n) {
    ops.push(['-', a[i++]]);
  }
  while (j < m) {
    ops.push(['+', b[j++]]);
  }
  return ops;
}

/**
 * `ops` with every run of one kind (only `+` or only `-`) that ends with the
 * whitespace kept right before it moved one token left, as long as it does:
 * the whitespace stays outside the mark (`export{++ with audit++} |`, not
 * `export {++with audit ++}|`).
 */
function _slide(ops: readonly _Op[]): _Op[] {
  const o: _Op[] = [...ops];
  for (let k = 1; k < o.length; k++) {
    if (o[k][0] === '=' || o[k - 1][0] !== '=') continue;
    let e = k;
    while (e + 1 < o.length && o[e + 1][0] === o[k][0]) {
      e++;
    }
    while (k >= 1 && o[k - 1][0] === '=' && o[k - 1][1].trim().length === 0 && o[e][1] === o[k - 1][1]) {
      // [= t][x … t] becomes [x' t … ][= t], the run read from t.
      const kind = o[k][0];
      const t = o[k - 1][1];
      const run: string[] = [];
      for (let i = k; i < e; i++) run.push(o[i][1]);
      const replacement: _Op[] = [[kind, t], ...run.map((r): _Op => [kind, r]), ['=', t]];
      o.splice(k - 1, e + 1 - (k - 1), ...replacement);
      k--;
      e--;
    }
    k = e;
  }
  return o;
}

const _TOKEN = /\s+|[A-Za-z0-9_]+|[^\sA-Za-z0-9_]/g;

function _tokens(s: string): string[] {
  return s.match(_TOKEN) ?? [];
}

/**
 * `newer` as `older` with every difference marked: lines compared first, a
 * changed line paired with the line it replaces and compared word by word, a
 * line only one side holds marked whole (an empty line is kept or dropped
 * unmarked).
 */
function _markedDiff(older: string, newer: string, marks: readonly SpecReleaseChangeMark[]): string {
  const out: string[] = [];
  const ops = _lcs(older.split('\n'), newer.split('\n'));
  let k = 0;
  while (k < ops.length) {
    if (ops[k][0] === '=') {
      out.push(ops[k][1]);
      k++;
      continue;
    }
    const gone: string[] = [];
    const come: string[] = [];
    while (k < ops.length && ops[k][0] !== '=') {
      (ops[k][0] === '-' ? gone : come).push(ops[k][1]);
      k++;
    }
    const paired = gone.length < come.length ? gone.length : come.length;
    for (let p = 0; p < paired; p++) {
      out.push(_markedLine(gone[p], come[p], marks));
    }
    for (const g of gone.slice(paired)) {
      if (g.trim().length > 0) out.push(_mark(g, '', marks));
    }
    for (const c of come.slice(paired)) {
      out.push(c.trim().length === 0 ? c : _mark('', c, marks));
    }
  }
  return out.join('\n');
}

/**
 * `newer` against `older`, one line, word by word; changes separated only by
 * whitespace are one mark.
 */
function _markedLine(older: string, newer: string, marks: readonly SpecReleaseChangeMark[]): string {
  const ops = _slide(_lcs(_tokens(older), _tokens(newer)));
  let b = '';
  let k = 0;
  while (k < ops.length) {
    if (ops[k][0] === '=') {
      b += ops[k][1];
      k++;
      continue;
    }
    let gone = '';
    let come = '';
    while (k < ops.length) {
      const [op, t] = ops[k];
      if (op === '=') {
        // Kept whitespace between two changes joins them.
        let e = k;
        while (e < ops.length && ops[e][0] === '=' && ops[e][1].trim().length === 0) {
          e++;
        }
        if (e === k || e === ops.length || ops[e][0] === '=') break;
        for (let w = k; w < e; w++) {
          gone += ops[w][1];
          come += ops[w][1];
        }
        k = e;
        continue;
      }
      if (op === '-') gone += t;
      else come += t;
      k++;
    }
    b += _mark(gone, come, marks);
  }
  return b;
}

/**
 * The mark replacing `gone` by `come`, with the change items of the round
 * marks it overlaps: a round mark whose removed text and `gone`, or whose
 * added text and `come`, hold one another word for word — every word (a token
 * that is no whitespace) of the one is a word of the other, neither without
 * words.
 */
function _mark(gone: string, come: string, marks: readonly SpecReleaseChangeMark[]): string {
  const words = (s: string): Set<string> => new Set(_tokens(s).filter((t) => t.trim().length > 0));
  const overlap = (a: string, b: string): boolean => {
    const x = words(a);
    const y = words(b);
    return (
      x.size > 0 &&
      y.size > 0 &&
      (Array.from(x).every((v) => y.has(v)) || Array.from(y).every((v) => x.has(v)))
    );
  };

  const items: string[] = [];
  for (const m of marks) {
    if (overlap(m.removed, gone) || overlap(m.added, come)) {
      for (const i of m.changeItems) {
        if (!items.includes(i)) items.push(i);
      }
    }
  }
  const mark =
    gone.length === 0 ? `{++${come}++}` : come.length === 0 ? `{--${gone}--}` : `{~~${gone}~>${come}~~}`;
  return items.length === 0 ? mark : `${mark}${formatChangeToken(items)}`;
}
