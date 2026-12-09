/**
 * The semantic diff of two specification versions (RC-T1,
 * `tom_specs_release_cycles.md`): two document sets compared document by
 * document and section by section, built on {@link compareSpecVersions} — a
 * port of `tom_som_dart_runtime/lib/src/release/spec_diff.dart`.
 *
 * {@link specDiff} is pure: it takes both sides as documents (each a map of
 * file name to document; the files of one root are fragments of one
 * document) and answers every change by document path — `added`, `removed`,
 * `moved` (list items matched by section id; an item moved to another list
 * keeping its stored section id), `changed` — with the old and new value, a
 * word diff for text, embedded values by entry and the heading change ids of
 * the changed section beside it. {@link specDiffMarkdown} writes the report.
 * Reading files, folders and git versions is the caller's
 * (`tomspecs :spec-diff`).
 */

import { SpecDocument } from '../spec_document';
import { SpecDocumentSet, SpecDocumentSetError } from '../spec_document_set';
import { writeEmbeddedYaml } from '../spec_embedded';
import { SpecSchemaResolver } from '../spec_json_schema';
import { SpecModel } from '../spec_model';
import { SpecReflection } from '../spec_reflection';
import {
  applyInlineMarksText,
  markChangeText,
  removeAnnotationBlocksText,
} from '../spec_review_annotations';
import { specChangeSectionOf } from './spec_change_marks';
import {
  SpecCompareView,
  SpecVersionChange,
  SpecVersionChangeKind,
  SpecVersionChangeKindValue,
  SpecVersionValueKind,
  SpecVersionValueKindValue,
  compareSpecVersions,
} from './spec_version_compare';

/** How the inline marks of both sides are read before they are compared. */
export const SpecDiffMarks = {
  /**
   * Every mark accepted and every comment, question and conflict block
   * removed: the clean new state of each side.
   */
  ACCEPT: 'accept',
  /** Every mark rejected and every block removed: the state before the marked changes. */
  REJECT: 'reject',
  /** As written: marks and blocks are part of the text. */
  KEEP: 'keep',
} as const;

/** A {@link SpecDiffMarks} value. */
export type SpecDiffMarksValue = (typeof SpecDiffMarks)[keyof typeof SpecDiffMarks];

/** What happened at a place. */
export const SpecDiffChangeKind = {
  /** Only the later side holds it. */
  ADDED: 'added',
  /** Only the earlier side holds it. */
  REMOVED: 'removed',
  /** A list item standing at another path (matched by its section id). */
  MOVED: 'moved',
  /** Both hold it, different. */
  CHANGED: 'changed',
} as const;

/** A {@link SpecDiffChangeKind} value. */
export type SpecDiffChangeKindValue = (typeof SpecDiffChangeKind)[keyof typeof SpecDiffChangeKind];

/** Why two sides are not compared. */
export const SpecDiffRefusalCode = {
  /** The earlier side's documents do not form a document set. */
  FROM_DOCUMENTS: 'fromDocuments',
  /** The later side's documents do not form a document set. */
  TO_DOCUMENTS: 'toDocuments',
} as const;

/** A {@link SpecDiffRefusalCode} value. */
export type SpecDiffRefusalCodeValue =
  (typeof SpecDiffRefusalCode)[keyof typeof SpecDiffRefusalCode];

/** Two sides {@link specDiff} does not compare. */
export class SpecDiffRefusal extends Error {
  /** Why. */
  readonly code: SpecDiffRefusalCodeValue;
  /** The refusal of the document set. */
  readonly set: Record<string, unknown> | null;

  constructor(
    code: SpecDiffRefusalCodeValue,
    message: string,
    options: { set?: Record<string, unknown> | null } = {},
  ) {
    super(message);
    this.name = 'SpecDiffRefusal';
    this.code = code;
    this.set = options.set ?? null;
    Object.setPrototypeOf(this, SpecDiffRefusal.prototype);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { code: this.code, set: this.set, message: this.message };
  }

  toString(): string {
    return `SpecDiffRefusal(${this.code}): ${this.message}`;
  }
}

/** One change of the diff. */
export class SpecDiffChange {
  /** The place: a value's path, an item's path (its later one for a move). */
  readonly path: string;
  /** What happened. */
  readonly kind: SpecDiffChangeKindValue;
  /**
   * A form field's name; `@headline`, `@codeSpec`, `@units`, `@sectionId`
   * (an item's section id); for an embedded value `#<key><pointer>` (the
   * entry by its item key and the place inside it, `#DEP-2/status`), or the
   * pointer alone for a value that is no keyed list; null otherwise.
   */
  readonly field: string | null;
  /** For a move: the earlier path. */
  readonly from: string | null;
  /** For a move: the later path. */
  readonly to: string | null;
  /**
   * The value before (null when added): a text as read, or for an embedded
   * value any JSON value.
   */
  readonly oldValue: unknown;
  /** The value after (null when removed). */
  readonly newValue: unknown;
  /**
   * For a changed text: the later text with its differences marked as review
   * marks render them ({@link markChangeText}).
   */
  readonly textDiff: string | null;
  /**
   * The heading change ids of the section the change belongs to, in the
   * later side (the earlier one for a removal); null when it holds none.
   */
  readonly changeIds: readonly string[] | null;
  /** The section the change belongs to (its group in the report). */
  readonly section: string;

  constructor(init: {
    path: string;
    kind: SpecDiffChangeKindValue;
    section: string;
    field?: string | null;
    from?: string | null;
    to?: string | null;
    oldValue?: unknown;
    newValue?: unknown;
    textDiff?: string | null;
    changeIds?: readonly string[] | null;
  }) {
    this.path = init.path;
    this.kind = init.kind;
    this.section = init.section;
    this.field = init.field ?? null;
    this.from = init.from ?? null;
    this.to = init.to ?? null;
    this.oldValue = init.oldValue ?? null;
    this.newValue = init.newValue ?? null;
    this.textDiff = init.textDiff ?? null;
    this.changeIds = init.changeIds ?? null;
  }

  /** The canonical JSON form: `path` and `kind`, then each other key that has a value. */
  toJson(): Record<string, unknown> {
    const out: Record<string, unknown> = { path: this.path, kind: this.kind };
    if (this.field !== null) out.field = this.field;
    if (this.from !== null) out.from = this.from;
    if (this.to !== null) out.to = this.to;
    if (this.oldValue !== null) out.old = this.oldValue;
    if (this.newValue !== null) out.new = this.newValue;
    if (this.textDiff !== null) out.textDiff = this.textDiff;
    if (this.changeIds !== null) out.changeIds = this.changeIds.slice();
    return out;
  }
}

/** One document of the diff. */
export class SpecDiffDocument {
  constructor(
    /** Its name: the first fragment's file name (the later side's). */
    readonly document: string,
    /** Its root's section id (`SBP`). */
    readonly root: string,
    /** Its changes, by path. */
    readonly changes: readonly SpecDiffChange[],
  ) {}

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      document: this.document,
      root: this.root,
      changes: this.changes.map((c) => c.toJson()),
    };
  }
}

/** What {@link specDiff} answers. */
export class SpecDiff {
  constructor(
    /** The earlier side, as named. */
    readonly from: string,
    /** The later side, as named. */
    readonly to: string,
    /** Every document either side holds, the later side's first. */
    readonly documents: readonly SpecDiffDocument[],
  ) {}

  /** How many changes of each kind, and in all. */
  get counts(): Record<string, number> {
    const c: Record<string, number> = {};
    for (const k of Object.values(SpecDiffChangeKind)) c[k] = 0;
    let total = 0;
    for (const d of this.documents) {
      for (const ch of d.changes) {
        c[ch.kind] = c[ch.kind] + 1;
        total++;
      }
    }
    return { ...c, total };
  }

  /** Whether the two sides are equal. */
  get isEmpty(): boolean {
    return this.documents.every((d) => d.changes.length === 0);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      from: this.from,
      to: this.to,
      documents: this.documents.map((d) => d.toJson()),
      counts: this.counts,
    };
  }
}

/** The options of {@link specDiff}. */
export interface SpecDiffOptions {
  /** The earlier side: file name → document (fragments of one root assembled). */
  from: ReadonlyMap<string, SpecDocument>;
  /** The later side: file name → document. */
  to: ReadonlyMap<string, SpecDocument>;
  /** The earlier side's name. Default `from`. */
  fromLabel?: string;
  /** The later side's name. Default `to`. */
  toLabel?: string;
  /** How the inline marks are read. Default `accept`. */
  marks?: SpecDiffMarksValue;
  /** Keep the changes at or below this document path (a move by either of its paths). */
  path?: string | null;
  /** Where the embedded members' schemas are found. */
  schemas?: SpecSchemaResolver | null;
}

/**
 * The semantic diff of `options.from` and `options.to` (each a map of file
 * name to document; the files of one root are fragments of one document,
 * assembled first — refused `fromDocuments` / `toDocuments`), named
 * `fromLabel` and `toLabel`:
 *
 * - documents are matched by their root; a document of one side only is
 *   compared with nothing;
 * - each side's inline marks are read as `marks` says first;
 * - each pair is compared value by value ({@link compareSpecVersions}):
 *   content values, form fields by name, headlines, `codeSpec`, `units`
 *   (changed ones with the word diff {@link SpecDiffChange.textDiff} where
 *   they are text), embedded values as data by entry, list items by section
 *   id — an item of one side only `added` / `removed`, its values not listed
 *   again; an item standing at another path `moved` (and its changed values
 *   listed under its later path: moved and changed is both); an item of one
 *   side only whose stored section id the other side holds in another list
 *   `moved` there, its values compared by their place inside it; a renamed
 *   item's section id `changed` (`@sectionId`); the order of a list is its
 *   items' moves;
 * - `path` keeps the changes at or below a document path (a move by either
 *   of its paths);
 * - beside each change the heading change ids of its section
 *   ({@link SpecDiffChange.changeIds}); they are never a change themselves.
 *
 * `model` reads both sides (a field of one side only is added or removed);
 * `schemas` finds the embedded members' schemas. Throws a
 * {@link SpecDiffRefusal}.
 */
export function specDiff(model: SpecModel, options: SpecDiffOptions): SpecDiff {
  const fromLabel = options.fromLabel ?? 'from';
  const toLabel = options.toLabel ?? 'to';
  const marks = options.marks ?? SpecDiffMarks.ACCEPT;
  const path = options.path ?? null;
  const schemas = options.schemas ?? null;
  const assemble = (
    docs: ReadonlyMap<string, SpecDocument>,
    code: SpecDiffRefusalCodeValue,
  ): SpecDocumentSet => {
    try {
      return SpecDocumentSet.fromFragments(model, docs);
    } catch (e) {
      if (!(e instanceof SpecDocumentSetError)) throw e;
      throw new SpecDiffRefusal(
        code,
        `the ${code === SpecDiffRefusalCode.FROM_DOCUMENTS ? fromLabel : toLabel} ` +
          `documents do not form a set: ${e.message}`,
        { set: e.toJson() },
      );
    }
  };

  const fromSet = assemble(options.from, SpecDiffRefusalCode.FROM_DOCUMENTS);
  const toSet = assemble(options.to, SpecDiffRefusalCode.TO_DOCUMENTS);
  const refl = new SpecReflection(model);
  const pairs: Array<[string, string, SpecDocument, SpecDocument]> = [];
  for (const name of toSet.names) {
    const root = toSet.rootOf(name) as string;
    const old = fromSet.nameOf(root);
    pairs.push([
      name,
      root,
      old === null ? new SpecDocument() : (fromSet.get(old) as SpecDocument),
      toSet.get(name) as SpecDocument,
    ]);
  }
  for (const name of fromSet.names) {
    const root = fromSet.rootOf(name) as string;
    if (toSet.nameOf(root) !== null) continue;
    pairs.push([name, root, fromSet.get(name) as SpecDocument, new SpecDocument()]);
  }

  const documents: SpecDiffDocument[] = [];
  for (const [name, rootType, before, after] of pairs) {
    const a = _resolved(before, marks);
    const b = _resolved(after, marks);
    const changes = _diffDocument(model, a, b, schemas);
    const kept =
      path === null
        ? changes
        : changes.filter(
            (c) => _under(c.path, path) || (c.from !== null && _under(c.from, path)),
          );
    documents.push(
      new SpecDiffDocument(name, refl.rootSegment(model.rootByType(rootType)), kept),
    );
  }
  return new SpecDiff(fromLabel, toLabel, documents);
}

function _under(p: string, prefix: string): boolean {
  return p === prefix || p.startsWith(`${prefix}/`);
}

/** Dart's `String.compareTo`: UTF-16 code-unit order. */
function _cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/** A copy of `doc` with every text read as `marks` says. */
function _resolved(doc: SpecDocument, marks: SpecDiffMarksValue): SpecDocument {
  if (marks === SpecDiffMarks.KEEP) return doc;
  const accept = marks === SpecDiffMarks.ACCEPT;
  const read = (v: string): string =>
    v.includes('{') || v.includes('>')
      ? applyInlineMarksText(removeAnnotationBlocksText(v), { accept })
      : v;
  const copy = new SpecDocument();
  copy.loadJson(doc.toJson());
  for (const p of Array.from(copy.contentPaths)) {
    copy.setContent(p, read(copy.content(p) as string));
  }
  for (const p of Array.from(copy.formPaths)) {
    for (const f of Array.from(copy.formFieldNames(p))) {
      copy.setFormField(p, f, read(copy.formField(p, f) as string));
    }
  }
  for (const p of Array.from(copy.headlinePaths)) {
    copy.setHeadline(p, read(copy.headline(p) as string));
  }
  return copy;
}

/** The changes of `b` against `a`, one document's two versions. */
function _diffDocument(
  model: SpecModel,
  a: SpecDocument,
  b: SpecDocument,
  schemas: SpecSchemaResolver | null,
): SpecDiffChange[] {
  const cmp = compareSpecVersions(a, b, {
    model,
    view: SpecCompareView.RAW,
    schemas,
  });
  const ids = (d: SpecDocument, section: string): string[] | null => {
    const v = d.changes(section);
    return v === null || v.length === 0 ? null : v;
  };

  const out: SpecDiffChange[] = [];
  const value = (c: SpecVersionChange, at: string | null = null, section: string | null = null): void => {
    const p = at ?? c.path;
    const s = section ?? c.section;
    const removed = c.kind === SpecVersionChangeKind.REMOVED;
    const changeIds = ids(removed ? a : b, s);
    const kind = c.kind as SpecDiffChangeKindValue;
    const entries = c.embedded;
    if (entries !== null && entries.length > 0) {
      for (const e of entries) {
        out.push(
          new SpecDiffChange({
            path: p,
            kind: e.kind as SpecDiffChangeKindValue,
            section: s,
            field: e.key === null ? e.pointer : `#${e.key}${e.pointer}`,
            oldValue: e.oldValue,
            newValue: e.newValue,
            changeIds,
          }),
        );
      }
      return;
    }
    const text =
      c.what === SpecVersionValueKind.CONTENT ||
      c.what === SpecVersionValueKind.FORM_FIELD ||
      c.what === SpecVersionValueKind.HEADLINE;
    out.push(
      new SpecDiffChange({
        path: p,
        kind,
        section: s,
        field: c.field,
        oldValue: c.oldValue,
        newValue: c.newValue,
        textDiff:
          text &&
          c.kind === SpecVersionChangeKind.CHANGED &&
          c.oldValue !== null &&
          c.newValue !== null
            ? markChangeText(c.oldValue, c.newValue).text
            : null,
        changeIds,
      }),
    );
  };

  // Items of one side only whose stored section id the other side holds
  // elsewhere: moved to another list.
  const added = new Map<string, SpecVersionChange>();
  const removed = new Map<string, SpecVersionChange>();
  const addedTwice = new Set<string>();
  const removedTwice = new Set<string>();
  for (const c of cmp.changes) {
    if (c.what !== SpecVersionValueKind.ITEM) continue;
    const isAdded = c.kind === SpecVersionChangeKind.ADDED;
    const id = isAdded ? b.itemSectionId(c.path) : a.itemSectionId(c.path);
    if (id === null) continue;
    const map = isAdded ? added : removed;
    const twice = isAdded ? addedTwice : removedTwice;
    if (map.has(id)) twice.add(id);
    map.set(id, c);
  }
  const crossMoved = new Set<string>();
  for (const id of added.keys()) {
    if (removed.has(id) && !addedTwice.has(id) && !removedTwice.has(id)) crossMoved.add(id);
  }

  for (const c of cmp.changes) {
    switch (c.what) {
      case SpecVersionValueKind.ORDER:
        continue;
      case SpecVersionValueKind.ITEM: {
        const id =
          c.kind === SpecVersionChangeKind.ADDED
            ? b.itemSectionId(c.path)
            : a.itemSectionId(c.path);
        if (id !== null && crossMoved.has(id)) {
          if (c.kind === SpecVersionChangeKind.REMOVED) continue;
          const old = (removed.get(id) as SpecVersionChange).path;
          out.push(
            new SpecDiffChange({
              path: c.path,
              kind: SpecDiffChangeKind.MOVED,
              section: c.path,
              from: old,
              to: c.path,
              changeIds: ids(b, c.path),
            }),
          );
          _subtree(a, old, b, c.path, (vc, at, section) => {
            value(vc, at, section);
          });
          continue;
        }
        out.push(
          new SpecDiffChange({
            path: c.path,
            kind: c.kind as SpecDiffChangeKindValue,
            section: c.section,
            changeIds: ids(c.kind === SpecVersionChangeKind.REMOVED ? a : b, c.section),
          }),
        );
        break;
      }
      case SpecVersionValueKind.ITEM_ID:
        out.push(
          new SpecDiffChange({
            path: c.path,
            kind: SpecDiffChangeKind.CHANGED,
            section: c.section,
            field: '@sectionId',
            oldValue: c.oldValue,
            newValue: c.newValue,
            changeIds: ids(b, c.section),
          }),
        );
        break;
      default:
        value(c);
    }
  }

  // Items standing at another path in the same list; an item moved only
  // because the item holding it moved is not listed again.
  const renamed = cmp.renamed;
  for (const [o, n] of renamed) {
    if (o === n) continue;
    let parent: string | null = null;
    for (const k of renamed.keys()) {
      if (k !== o && o.startsWith(`${k}/`) && (parent === null || k.length > parent.length)) {
        parent = k;
      }
    }
    if (parent !== null && `${renamed.get(parent)}${o.substring(parent.length)}` === n) {
      continue;
    }
    out.push(
      new SpecDiffChange({
        path: n,
        kind: SpecDiffChangeKind.MOVED,
        section: n,
        from: o,
        to: n,
        changeIds: ids(b, n),
      }),
    );
  }

  // By path; on the same path in the order they were found.
  const indexed = out.map((c, i): [number, SpecDiffChange] => [i, c]);
  indexed.sort((x, y) => {
    const c = _cmp(x[1].path, y[1].path);
    return c !== 0 ? c : x[0] - y[0];
  });
  return indexed.map((x) => x[1]);
}

type _Value = [SpecVersionValueKindValue, string, string | null, string];

/**
 * The values under `oldItem` of `a` compared with those under `newItem` of
 * `b` by their place inside the item, each change given to `emit` at its
 * later path (the earlier one for a removal) with its section.
 */
function _subtree(
  a: SpecDocument,
  oldItem: string,
  b: SpecDocument,
  newItem: string,
  emit: (c: SpecVersionChange, at: string, section: string) => void,
): void {
  const values = (d: SpecDocument, item: string): Map<string, _Value> => {
    const m = new Map<string, _Value>();
    const rel = (p: string): string => p.substring(item.length);
    for (const p of d.contentPaths) {
      if (!_under(p, item)) continue;
      const v = d.content(p);
      if (v === null || v.length === 0) continue;
      m.set(`c${rel(p)}`, [SpecVersionValueKind.CONTENT, p, null, v]);
    }
    for (const p of d.formPaths) {
      if (!_under(p, item)) continue;
      for (const f of d.formFieldNames(p)) {
        const v = d.formField(p, f);
        if (v === null || v.length === 0) continue;
        m.set(`f${rel(p)}\u0000${f}`, [SpecVersionValueKind.FORM_FIELD, p, f, v]);
      }
    }
    for (const p of d.headlinePaths) {
      if (!_under(p, item)) continue;
      const v = d.headline(p);
      if (v === null || v.length === 0) continue;
      m.set(`h${rel(p)}`, [SpecVersionValueKind.HEADLINE, p, '@headline', v]);
    }
    for (const p of d.codeSpecPaths) {
      if (!_under(p, item)) continue;
      const v = d.codeSpec(p);
      if (v === null || v.length === 0) continue;
      m.set(`s${rel(p)}`, [SpecVersionValueKind.CODE_SPEC, p, '@codeSpec', v]);
    }
    for (const p of d.unitsPaths) {
      if (!_under(p, item)) continue;
      const v = d.units(p);
      if (v === null || v.length === 0) continue;
      m.set(`u${rel(p)}`, [SpecVersionValueKind.UNITS, p, '@units', v]);
    }
    return m;
  };

  const before = values(a, oldItem);
  const after = values(b, newItem);
  const keys = Array.from(new Set<string>([...before.keys(), ...after.keys()])).sort();
  for (const k of keys) {
    const x = before.get(k);
    const y = after.get(k);
    if (x !== undefined && y !== undefined && x[3] === y[3]) continue;
    const kind: SpecVersionChangeKindValue =
      x === undefined
        ? SpecVersionChangeKind.ADDED
        : y === undefined
          ? SpecVersionChangeKind.REMOVED
          : SpecVersionChangeKind.CHANGED;
    const v = (y ?? x) as _Value;
    const at = v[1];
    const section = specChangeSectionOf(at);
    emit(
      new SpecVersionChange({
        kind,
        what: v[0],
        path: at,
        fromPath: x === undefined ? null : x[1],
        field: v[2],
        section,
        oldValue: x === undefined ? null : x[3],
        newValue: y === undefined ? null : y[3],
      }),
      at,
      v[0] === SpecVersionValueKind.HEADLINE ||
        v[0] === SpecVersionValueKind.CODE_SPEC ||
        v[0] === SpecVersionValueKind.UNITS
        ? at
        : section,
    );
  }
}

// ---------------------------------------------------------------------------
// The report
// ---------------------------------------------------------------------------

/**
 * `diff` as a Markdown report: a header with the two sides and the counts,
 * then per document and per section its changes, each with its old and new
 * value and its text diff.
 */
export function specDiffMarkdown(diff: SpecDiff): string {
  const counts = diff.counts;
  const b: string[] = [];
  const w = (line = ''): void => {
    b.push(line, '\n');
  };
  w('# Specification Diff');
  w();
  w(`From: ${diff.from}`);
  w(`To: ${diff.to}`);
  w(
    `Summary: ${counts.total} change(s): ${counts.added} added, ` +
      `${counts.removed} removed, ${counts.moved} moved, ` +
      `${counts.changed} changed`,
  );
  for (const d of diff.documents) {
    w();
    w(`## ${d.document} (${d.root})`);
    w();
    if (d.changes.length === 0) {
      w('No change.');
      continue;
    }
    const sections = new Map<string, SpecDiffChange[]>();
    for (const c of d.changes) {
      let list = sections.get(c.section);
      if (list === undefined) {
        list = [];
        sections.set(c.section, list);
      }
      list.push(c);
    }
    let first = true;
    for (const [section, changes] of sections) {
      if (!first) w();
      first = false;
      w(`### \`${section}\``);
      const ids = changes[0].changeIds;
      if (ids !== null) {
        w();
        w(`Change ids: ${ids.join(', ')}`);
      }
      for (const c of changes) {
        w();
        w(`- ${_describe(c)}`);
        if (c.oldValue !== null) w(_value('Old', c.oldValue));
        if (c.newValue !== null) w(_value('New', c.newValue));
        if (c.textDiff !== null) w(_value('Diff', c.textDiff));
      }
    }
  }
  return b.join('');
}

function _describe(c: SpecDiffChange): string {
  const where = c.field === null ? `\`${c.path}\`` : `\`${c.path}\` \`${c.field}\``;
  if (c.kind === SpecDiffChangeKind.MOVED) return `**moved** \`${c.from}\` → \`${c.to}\``;
  return `**${c.kind}** ${where}`;
}

/** A value under a change: one line inline, several lines fenced. */
function _value(label: string, value: unknown): string {
  const text = typeof value === 'string' ? value : writeEmbeddedYaml(value).trimEnd();
  if (!text.includes('\n')) return `  - ${label}: ${text}`;
  let longest = 0;
  for (const line of text.split('\n')) {
    const m = /^`+/.exec(line.trimStart());
    if (m !== null && m[0].length > longest) longest = m[0].length;
  }
  const fence = '`'.repeat(longest + 1 < 3 ? 3 : longest + 1);
  const body = text.split('\n').map((l) => (l.length === 0 ? '' : `    ${l}`));
  return `  - ${label}:\n\n    ${fence}text\n${body.join('\n')}\n    ${fence}`;
}
