/**
 * The history reset at a major (`tom_specs_release_cycles.md` §RCY-MAJ) and
 * the clarification merge that follows it (`tom_specs_release_cycles.md`
 * §RCY-DEF-MRG); the port of the
 * Dart runtime's `spec_major_baseline.dart`.
 *
 * - {@link majorBaseline} writes the **baseline entry** into each document's
 *   revision history (`RVENT`) and **drops the previous major's revision
 *   entries**, each only after its revision (`changeId`, a commit) is
 *   confirmed reachable at the previous major's tag. It never writes change
 *   marks: the reset is not a change of the release.
 * - {@link clarificationWorklist} lists, per item that holds clarifications
 *   (a criterion or example with an `origin`), the item's main text, each
 *   clarification with its mapped tests, and the clarifications that
 *   overlap; {@link checkClarifications} checks the documents after the merge
 *   against it.
 *
 * All three are pure: the git check is the caller's (`reachable`), and so
 * are reading and writing the files (`tomspecs :spec-major-baseline`).
 */

import { deriveFields } from '../spec_derive_fields';
import { SpecDocument } from '../spec_document';
import { specRenamedPath, specRenumberLists } from '../spec_list_order';
import { SpecFieldKind, SpecModel, SpecRoot } from '../spec_model';
import { specSectionPositions } from '../spec_place';
import { SpecReflection } from '../spec_reflection';
import { effectiveListItemSectionId } from '../spec_section_id';
import { SpecImpactTestMapping } from './spec_impact_set';
import { SpecReleasePart } from './spec_release';

/** The stem of a baseline entry's section id: `RVENT-REVS-BASELINE-<major>`. */
export const K_BASELINE_ENTRY_STEM = 'RVENT-REVS-BASELINE-';

/** The section id of the baseline entry of `major`. */
export function baselineEntryId(major: number): string {
  return `${K_BASELINE_ENTRY_STEM}${major}`;
}

/** Why {@link majorBaseline} refuses. */
export const SpecMajorBaselineRefusalCode = {
  /** The new major's release is released already: its history is final. */
  RELEASE_RELEASED: 'releaseReleased',
  /** The new release is not of kind `major`. */
  NOT_MAJOR: 'notMajor',
  /** The previous major's last release is not released. */
  PREVIOUS_NOT_RELEASED: 'previousNotReleased',
  /** The previous major's last release has no tag. */
  PREVIOUS_NO_TAG: 'previousNoTag',
  /**
   * A revision entry to be dropped is not reachable at the previous major's
   * tag (or names no revision): the whole write is refused.
   */
  UNREACHABLE_REVISION: 'unreachableRevision',
} as const;

/** A {@link SpecMajorBaselineRefusalCode} value. */
export type SpecMajorBaselineRefusalCodeValue =
  (typeof SpecMajorBaselineRefusalCode)[keyof typeof SpecMajorBaselineRefusalCode];

/** A revision entry the baseline drops. */
export class SpecDroppedRevision {
  readonly document: string;
  readonly path: string;
  readonly id: string;
  readonly version: string | null;
  readonly date: string | null;
  readonly changeId: string | null;
  /** Whether its revision is reachable at the previous major's tag. */
  readonly reachable: boolean;

  constructor(p: {
    document: string;
    path: string;
    id: string;
    version: string | null;
    date: string | null;
    changeId: string | null;
    reachable: boolean;
  }) {
    this.document = p.document;
    this.path = p.path;
    this.id = p.id;
    this.version = p.version;
    this.date = p.date;
    this.changeId = p.changeId;
    this.reachable = p.reachable;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      document: this.document,
      path: this.path,
      id: this.id,
      version: this.version,
      date: this.date,
      changeId: this.changeId,
      reachable: this.reachable,
    };
  }
}

/** A refused baseline: nothing is written. */
export class SpecMajorBaselineRefusal extends Error {
  readonly code: SpecMajorBaselineRefusalCodeValue;
  readonly concerns: string | null;
  /** With `unreachableRevision`: every entry that is not reachable. */
  readonly entries: readonly SpecDroppedRevision[];

  constructor(
    code: SpecMajorBaselineRefusalCodeValue,
    message: string,
    concerns: string | null = null,
    entries: readonly SpecDroppedRevision[] = [],
  ) {
    super(message);
    this.name = 'SpecMajorBaselineRefusal';
    this.code = code;
    this.concerns = concerns;
    this.entries = entries;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      code: this.code,
      concerns: this.concerns,
      message: this.message,
      entries: this.entries.map((e) => e.toJson()),
    };
  }
}

/** What {@link majorBaseline} does to one document. */
export const SpecBaselineStatus = {
  /** The baseline entry written, the previous entries dropped. */
  WRITTEN: 'written',
  /** The document has the baseline entry of this major already. */
  UNCHANGED: 'unchanged',
  /** The document's root has no revision history. */
  NO_REVISION_HISTORY: 'noRevisionHistory',
} as const;

/** A {@link SpecBaselineStatus} value. */
export type SpecBaselineStatusValue = (typeof SpecBaselineStatus)[keyof typeof SpecBaselineStatus];

/** The baseline of one document. */
export class SpecBaselineDocument {
  readonly name: string;
  readonly status: SpecBaselineStatusValue;
  readonly list: string | null;
  readonly entry: string | null;
  readonly author: string | null;
  readonly dropped: readonly SpecDroppedRevision[];

  constructor(p: {
    name: string;
    status: SpecBaselineStatusValue;
    list?: string | null;
    entry?: string | null;
    author?: string | null;
    dropped?: readonly SpecDroppedRevision[];
  }) {
    this.name = p.name;
    this.status = p.status;
    this.list = p.list ?? null;
    this.entry = p.entry ?? null;
    this.author = p.author ?? null;
    this.dropped = p.dropped ?? [];
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      name: this.name,
      status: this.status,
      list: this.list,
      entry: this.entry,
      author: this.author,
      dropped: this.dropped.map((d) => d.toJson()),
    };
  }
}

/** What {@link majorBaseline} answers. */
export class SpecMajorBaseline {
  readonly major: number;
  readonly release: string;
  readonly previous: string;
  readonly tag: string;
  readonly deliveryRecord: string;
  readonly entryId: string;
  readonly version: string;
  readonly date: string;
  readonly summary: string;
  readonly changeId: string;
  /** Per document, in name order. */
  readonly documents: readonly SpecBaselineDocument[];
  /** The documents written, by name (only those with status `written`). */
  readonly written: Map<string, SpecDocument>;

  constructor(p: {
    major: number;
    release: string;
    previous: string;
    tag: string;
    deliveryRecord: string;
    entryId: string;
    version: string;
    date: string;
    summary: string;
    changeId: string;
    documents: readonly SpecBaselineDocument[];
    written: Map<string, SpecDocument>;
  }) {
    this.major = p.major;
    this.release = p.release;
    this.previous = p.previous;
    this.tag = p.tag;
    this.deliveryRecord = p.deliveryRecord;
    this.entryId = p.entryId;
    this.version = p.version;
    this.date = p.date;
    this.summary = p.summary;
    this.changeId = p.changeId;
    this.documents = p.documents;
    this.written = p.written;
  }

  /** The entries dropped, over every document. */
  get droppedCount(): number {
    return this.documents.reduce((n, d) => n + d.dropped.length, 0);
  }

  /** The canonical JSON form (the documents' values are not part of it). */
  toJson(): Record<string, unknown> {
    return {
      major: this.major,
      release: this.release,
      previous: this.previous,
      tag: this.tag,
      deliveryRecord: this.deliveryRecord,
      entry: {
        id: this.entryId,
        version: this.version,
        date: this.date,
        summary: this.summary,
        changeId: this.changeId,
      },
      documents: this.documents.map((d) => d.toJson()),
    };
  }
}

/** The major of `version` (its first number), null when it has none. */
export function releaseMajorOf(version: string | null | undefined): number | null {
  const m = /^\s*(\d+)/.exec(version ?? '');
  return m === null ? null : parseInt(m[1], 10);
}

function _rootOf(model: SpecModel, doc: SpecDocument): SpecRoot | null {
  try {
    return doc.rootToExport(model);
  } catch {
    return null;
  }
}

/**
 * The path of the revision list (`RVENT` entries) of `doc`'s root, null when
 * the root has none.
 */
export function revisionListPath(model: SpecModel, doc: SpecDocument): string | null {
  const root = _rootOf(model, doc);
  if (root === null) return null;
  const refl = new SpecReflection(model);
  for (const p of specSectionPositions(refl, root.type)) {
    if (!p.isMember || p.member?.kind !== SpecFieldKind.LIST) continue;
    if (p.path.includes('-*')) continue;
    if (refl.classNamed(p.member.elementType)?.sectionId !== 'RVENT') continue;
    return p.path;
  }
  return null;
}

function _headerPath(model: SpecModel, root: SpecRoot): string | null {
  const refl = new SpecReflection(model);
  for (const p of specSectionPositions(refl, root.type)) {
    if (p.isMember || p.path.includes('-*')) continue;
    if (refl.classNamed(p.className)?.sectionId === 'DOCHD') return p.path;
  }
  return null;
}

/**
 * The id a list item is identified by: its stored id, else the positional id
 * its list's pattern gives (`<stem>-LST-<n>` → `<stem>-<n>`).
 */
export function specItemIdOf(doc: SpecDocument, itemPath: string): string {
  const stored = doc.itemSectionId(itemPath);
  if (stored !== null) return stored;
  const segments = itemPath.split('/');
  const last = segments[segments.length - 1];
  const m = /^(.*)-(\d+)$/.exec(last);
  if (m === null) return last;
  const list = m[1];
  return effectiveListItemSectionId(
    null,
    list.endsWith('-LST') ? `${list.substring(0, list.length - 3)}xxx` : null,
    parseInt(m[2], 10),
    list,
  );
}

/**
 * The baseline the major `release` starts with (`tom_specs_release_cycles.md`
 * §RCY-MAJ) over `documents`
 * (by name, the release document included), `previous` being the last
 * release of the previous major. The Dart runtime's `majorBaseline`, step by
 * step.
 */
export function majorBaseline(
  model: SpecModel,
  options: {
    documents: Map<string, SpecDocument>;
    release: SpecReleasePart;
    previous: SpecReleasePart;
    reachable: (revision: string) => boolean;
    deliveryRecord: string;
    date: string;
    author?: string | null;
  },
): SpecMajorBaseline {
  const { documents, release, previous, reachable, deliveryRecord, date } = options;
  const version = release.version ?? '';
  if (release.status === 'released') {
    throw new SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.RELEASE_RELEASED,
      `the release ${version} is released; its history is final`,
      version,
    );
  }
  const major = releaseMajorOf(version);
  if (release.kind !== 'major' || major === null) {
    throw new SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.NOT_MAJOR,
      `the release ${version} is of kind ${release.kind ?? '(none)'}, not ` +
        'major: only a major starts clean',
      version,
    );
  }
  const prev = previous.version ?? '';
  if (previous.status !== 'released') {
    throw new SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.PREVIOUS_NOT_RELEASED,
      `the previous release ${prev} is ${previous.status ?? 'without a status'}` +
        ', not released',
      prev,
    );
  }
  const tag = (previous.tag ?? '').trim();
  if (tag.length === 0) {
    throw new SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.PREVIOUS_NO_TAG,
      `the previous release ${prev} has no tag: the dropped entries are ` + 'confirmed at it',
      prev,
    );
  }

  const entryId = baselineEntryId(major);
  const previousMajor = releaseMajorOf(prev);
  const pm = previousMajor === null ? '?' : String(previousMajor);
  const summary =
    `Baseline of major ${major}: it starts from ${prev} (tag ${tag}). The ` +
    `delivery record of major ${pm}: ${deliveryRecord}. The ` +
    `revision entries of major ${pm} are kept in git at ` +
    `${tag}.`;

  const plans = new Map<string, [string | null, SpecDroppedRevision[], boolean]>();
  const names = [...documents.keys()].sort();
  const unreachable: SpecDroppedRevision[] = [];
  const reached = new Map<string, boolean>();
  for (const name of names) {
    const doc = documents.get(name)!;
    const list = revisionListPath(model, doc);
    if (list === null) {
      plans.set(name, [null, [], false]);
      continue;
    }
    const items = doc.listItems(list);
    if (items.some((i) => specItemIdOf(doc, i) === entryId)) {
      plans.set(name, [list, [], true]);
      continue;
    }
    const dropped: SpecDroppedRevision[] = [];
    for (const item of items) {
      const field = (f: string): string | null => {
        const v = doc.formField(`${item}/content`, f);
        return v === null || v.length === 0 ? null : v;
      };
      const raw = field('changeId');
      const change = raw === null ? null : raw.trim();
      let ok = false;
      if (change !== null && change.length > 0) {
        if (!reached.has(change)) reached.set(change, reachable(change));
        ok = reached.get(change)!;
      }
      const d = new SpecDroppedRevision({
        document: name,
        path: item,
        id: specItemIdOf(doc, item),
        version: field('version'),
        date: field('date'),
        changeId: change,
        reachable: ok,
      });
      dropped.push(d);
      if (!ok) unreachable.push(d);
    }
    plans.set(name, [list, dropped, false]);
  }
  if (unreachable.length > 0) {
    const n = unreachable.length;
    throw new SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.UNREACHABLE_REVISION,
      `${n} revision entr${n === 1 ? 'y is' : 'ies are'} not reachable at ` +
        `${tag}: ${unreachable
          .map((u) => `${u.document} ${u.id} (${u.changeId ?? 'no revision'})`)
          .join(', ')}`,
      tag,
      unreachable,
    );
  }

  const results: SpecBaselineDocument[] = [];
  const written = new Map<string, SpecDocument>();
  for (const name of names) {
    const [list, dropped, done] = plans.get(name)!;
    const doc = documents.get(name)!;
    if (list === null) {
      results.push(new SpecBaselineDocument({ name, status: SpecBaselineStatus.NO_REVISION_HISTORY }));
      continue;
    }
    if (done) {
      const entry = doc.listItems(list).find((i) => specItemIdOf(doc, i) === entryId)!;
      results.push(
        new SpecBaselineDocument({
          name,
          status: SpecBaselineStatus.UNCHANGED,
          list,
          entry,
          author: doc.formField(`${entry}/content`, 'author'),
        }),
      );
      continue;
    }
    const copy = new SpecDocument();
    copy.loadJson(doc.toJson());
    const newest =
      dropped.length === 0 ? null : copy.formField(`${dropped[dropped.length - 1].path}/content`, 'author');
    const given = (options.author ?? '').trim();
    const by = given.length > 0 ? given : (newest ?? '').trim().length > 0 ? newest!.trim() : 'release_master';
    for (const d of dropped) copy.removeListItem(d.path);
    let entry = copy.addListItem(list, entryId);
    for (const [f, v] of [
      ['version', version],
      ['date', date],
      ['author', by],
      ['summary', summary],
      ['changeId', tag],
    ] as const) {
      copy.setFormField(`${entry}/content`, f, v);
    }
    entry = specRenamedPath(specRenumberLists(model, copy), entry);
    const root = _rootOf(model, copy);
    const header = root === null ? null : _headerPath(model, root);
    if (header !== null) deriveFields(model, copy, { marked: false, scope: [header] });
    written.set(name, copy);
    results.push(
      new SpecBaselineDocument({ name, status: SpecBaselineStatus.WRITTEN, list, entry, author: by, dropped }),
    );
  }
  return new SpecMajorBaseline({
    major,
    release: version,
    previous: prev,
    tag,
    deliveryRecord,
    entryId,
    version,
    date,
    summary,
    changeId: tag,
    documents: results,
    written,
  });
}

// ---------------------------------------------------------------------------
// The clarification merge
// ---------------------------------------------------------------------------

/** The `format` of a clarification worklist's data. */
export const K_CLARIFICATION_WORKLIST_FORMAT = 'clarification-worklist';

/** Its `formatVersion`. */
export const K_CLARIFICATION_WORKLIST_FORMAT_VERSION = 1;

/** One clarification: a criterion or example with an `origin`. */
export class SpecClarification {
  readonly path: string;
  readonly sectionId: string;
  /** `criterion`, `example`, else its list's stem. */
  readonly kind: string;
  readonly origin: string;
  /** Its form's values, by field (origin included). */
  readonly fields: Record<string, string>;
  /** The tests mapped to it. */
  readonly tests: string[];

  constructor(p: {
    path: string;
    sectionId: string;
    kind: string;
    origin: string;
    fields: Record<string, string>;
    tests: string[];
  }) {
    this.path = p.path;
    this.sectionId = p.sectionId;
    this.kind = p.kind;
    this.origin = p.origin;
    this.fields = p.fields;
    this.tests = p.tests;
  }

  /** The canonical JSON form, as the worklist holds it. */
  toJson(): Record<string, unknown> {
    return {
      sectionId: this.sectionId,
      path: this.path,
      kind: this.kind,
      origin: this.origin,
      fields: this.fields,
      tests: this.tests,
      decision: 'fold',
      reason: '',
    };
  }
}

/** An item that holds clarifications. */
export class SpecClarificationItem {
  readonly document: string;
  readonly path: string;
  readonly sectionId: string;
  readonly headline: string | null;
  /** Its own form's values, or `content` for a text. */
  readonly mainText: Record<string, string>;
  readonly clarifications: readonly SpecClarification[];
  /** The clarifications that overlap (same item, same `when`), by section id. */
  readonly overlaps: string[][];

  constructor(p: {
    document: string;
    path: string;
    sectionId: string;
    headline: string | null;
    mainText: Record<string, string>;
    clarifications: readonly SpecClarification[];
    overlaps: string[][];
  }) {
    this.document = p.document;
    this.path = p.path;
    this.sectionId = p.sectionId;
    this.headline = p.headline;
    this.mainText = p.mainText;
    this.clarifications = p.clarifications;
    this.overlaps = p.overlaps;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      document: this.document,
      path: this.path,
      sectionId: this.sectionId,
      headline: this.headline,
      mainText: this.mainText,
      clarifications: this.clarifications.map((c) => c.toJson()),
      overlaps: this.overlaps,
    };
  }
}

/** The worklist of the clarification merge. */
export class SpecClarificationWorklist {
  readonly items: readonly SpecClarificationItem[];
  readonly changeItem: string | null;

  constructor(items: readonly SpecClarificationItem[], changeItem: string | null = null) {
    this.items = items;
    this.changeItem = changeItem;
  }

  /** The clarifications over every item. */
  get clarificationCount(): number {
    return this.items.reduce((n, i) => n + i.clarifications.length, 0);
  }

  /** The canonical JSON form: the worklist's data. */
  toJson(): Record<string, unknown> {
    return {
      format: K_CLARIFICATION_WORKLIST_FORMAT,
      formatVersion: K_CLARIFICATION_WORKLIST_FORMAT_VERSION,
      changeItem: this.changeItem,
      items: this.items.map((i) => i.toJson()),
    };
  }
}

/**
 * The test mapping a back-link index (`codespecs-backlinks`) gives: one
 * mapping per declaration citing section ids, named
 * `<package>/<file>#<name>`.
 */
export function testMappingsOfBacklinks(backlinks: Record<string, unknown>): SpecImpactTestMapping[] {
  const out: SpecImpactTestMapping[] = [];
  const decls = Array.isArray(backlinks['declarations']) ? (backlinks['declarations'] as unknown[]) : [];
  for (const d of decls) {
    if (d === null || typeof d !== 'object' || Array.isArray(d)) continue;
    const r = d as Record<string, unknown>;
    const sections: string[] = [];
    for (const x of Array.isArray(r['docSpec']) ? (r['docSpec'] as unknown[]) : []) {
      if (x !== null && typeof x === 'object' && typeof (x as Record<string, unknown>)['token'] === 'string') {
        sections.push((x as Record<string, unknown>)['token'] as string);
      }
    }
    for (const t of Array.isArray(r['tokens']) ? (r['tokens'] as unknown[]) : []) {
      if (typeof t === 'string' && !sections.includes(t)) sections.push(t);
    }
    if (sections.length === 0) continue;
    const s = (k: string): string => (r[k] === null || r[k] === undefined ? '' : String(r[k]));
    out.push(new SpecImpactTestMapping(`${s('package')}/${s('file')}#${s('name')}`, sections));
  }
  return out;
}

function _maps(t: SpecImpactTestMapping, path: string, sectionId: string): boolean {
  return t.sections.some((s) => s === sectionId || s === path || s.startsWith(`${path}/`));
}

function _ownerOf(itemPath: string): string {
  const segments = itemPath.split('/');
  for (let i = segments.length - 2; i > 0; i--) {
    if (/-LST-\d+$/.test(segments[i])) return segments.slice(0, i + 1).join('/');
  }
  return segments[0];
}

function _cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

function _formOf(doc: SpecDocument, formPath: string): Record<string, string> {
  const out: Record<string, string> = {};
  for (const f of [...doc.formFieldNames(formPath)].sort(_cmp)) {
    const v = doc.formField(formPath, f) ?? '';
    if (v.length > 0) out[f] = v;
  }
  return out;
}

function _mainTextOf(doc: SpecDocument, item: string): Record<string, string> {
  const form = _formOf(doc, `${item}/content`);
  if (Object.keys(form).length > 0) return form;
  const text = doc.content(`${item}/content`) ?? '';
  return text.length === 0 ? {} : { content: text };
}

function _kindOf(clarificationPath: string): string {
  const segments = clarificationPath.split('/');
  const list = segments[segments.length - 1].replace(/-LST-\d+$/, '');
  const stem = list.split('-')[0];
  switch (stem) {
    case 'FACRIT':
    case 'ACCRI':
      return 'criterion';
    case 'FAEXM':
    case 'RULEX':
      return 'example';
    default:
      return stem;
  }
}

/** Paths compared segment by segment, a list item's number numerically. */
function _byDocumentOrder(a: string, b: string): number {
  const x = a.split('/');
  const y = b.split('/');
  for (let i = 0; i < x.length && i < y.length; i++) {
    if (x[i] === y[i]) continue;
    const mx = /^(.*)-(\d+)$/.exec(x[i]);
    const my = /^(.*)-(\d+)$/.exec(y[i]);
    if (mx !== null && my !== null && mx[1] === my[1]) {
      return parseInt(mx[2], 10) - parseInt(my[2], 10);
    }
    return _cmp(x[i], y[i]);
  }
  return x.length - y.length;
}

function _clarificationsOf(
  doc: SpecDocument,
  tests: readonly SpecImpactTestMapping[],
): Map<string, SpecClarification[]> {
  const out = new Map<string, SpecClarification[]>();
  for (const form of [...doc.formPaths].sort(_byDocumentOrder)) {
    if (!form.endsWith('/content')) continue;
    const origin = (doc.formField(form, 'origin') ?? '').trim();
    if (origin.length === 0) continue;
    const item = form.substring(0, form.length - '/content'.length);
    if (!/-\d+$/.test(item)) continue;
    const id = specItemIdOf(doc, item);
    const owner = _ownerOf(item);
    if (!out.has(owner)) out.set(owner, []);
    out.get(owner)!.push(
      new SpecClarification({
        path: item,
        sectionId: id,
        kind: _kindOf(item),
        origin,
        fields: _formOf(doc, form),
        tests: tests.filter((t) => _maps(t, item, id)).map((t) => t.test),
      }),
    );
  }
  return out;
}

/**
 * The worklist of the clarification merge over `documents` (by name); the
 * Dart runtime's `clarificationWorklist`.
 */
export function clarificationWorklist(
  documents: Map<string, SpecDocument>,
  options: { tests?: readonly SpecImpactTestMapping[]; changeItem?: string | null } = {},
): SpecClarificationWorklist {
  const tests = options.tests ?? [];
  const items: SpecClarificationItem[] = [];
  for (const name of [...documents.keys()].sort()) {
    const doc = documents.get(name)!;
    const byItem = _clarificationsOf(doc, tests);
    for (const owner of [...byItem.keys()].sort(_byDocumentOrder)) {
      const cs = byItem.get(owner)!;
      const byWhen = new Map<string, string[]>();
      for (const c of cs) {
        const when = (c.fields['when'] ?? '').trim();
        if (when.length === 0) continue;
        if (!byWhen.has(when)) byWhen.set(when, []);
        byWhen.get(when)!.push(c.sectionId);
      }
      const isRoot = !owner.includes('/');
      items.push(
        new SpecClarificationItem({
          document: name,
          path: owner,
          sectionId: isRoot ? owner : specItemIdOf(doc, owner),
          headline: doc.headline(owner),
          mainText: isRoot ? {} : _mainTextOf(doc, owner),
          clarifications: cs,
          overlaps: [...byWhen.values()].filter((g) => g.length > 1),
        }),
      );
    }
  }
  return new SpecClarificationWorklist(items, options.changeItem ?? null);
}

/** What {@link checkClarifications} finds. */
export const SpecClarificationFindingCode = {
  /** A test mapped to a clarification is mapped to no existing section id any more. */
  CLARIFICATION_TEST_UNMAPPED: 'clarificationTestUnmapped',
  /** A clarification is neither folded, combined nor kept with a reason. */
  CLARIFICATION_NOT_FOLDED: 'clarificationNotFolded',
} as const;

/** A {@link SpecClarificationFindingCode} value. */
export type SpecClarificationFindingCodeValue =
  (typeof SpecClarificationFindingCode)[keyof typeof SpecClarificationFindingCode];

/** One finding of {@link checkClarifications}. */
export class SpecClarificationFinding {
  readonly code: SpecClarificationFindingCodeValue;
  readonly document: string;
  readonly sectionId: string;
  readonly message: string;
  readonly test: string | null;

  constructor(
    code: SpecClarificationFindingCodeValue,
    document: string,
    sectionId: string,
    message: string,
    test: string | null = null,
  ) {
    this.code = code;
    this.document = document;
    this.sectionId = sectionId;
    this.message = message;
    this.test = test;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      code: this.code,
      document: this.document,
      sectionId: this.sectionId,
      test: this.test,
      message: this.message,
    };
  }
}

/** How one clarification of the worklist stands after the merge. */
export const SpecClarificationOutcome = {
  FOLDED: 'folded',
  COMBINED: 'combined',
  KEPT: 'kept',
  NOT_FOLDED: 'notFolded',
} as const;

/** A {@link SpecClarificationOutcome} value. */
export type SpecClarificationOutcomeValue = (typeof SpecClarificationOutcome)[keyof typeof SpecClarificationOutcome];

/** What {@link checkClarifications} answers. */
export class SpecClarificationCheck {
  /** Per clarification of the worklist: document, section id, outcome. */
  readonly outcomes: readonly [string, string, SpecClarificationOutcomeValue][];
  readonly findings: readonly SpecClarificationFinding[];

  constructor(
    outcomes: readonly [string, string, SpecClarificationOutcomeValue][],
    findings: readonly SpecClarificationFinding[],
  ) {
    this.outcomes = outcomes;
    this.findings = findings;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      clarifications: this.outcomes.map(([d, id, o]) => ({ document: d, sectionId: id, outcome: o })),
      findings: this.findings.map((f) => f.toJson()),
    };
  }
}

function _itemsById(doc: SpecDocument): Map<string, string> {
  const out = new Map<string, string>();
  for (const list of [...doc.listPaths].sort(_byDocumentOrder)) {
    for (const item of doc.listItems(list)) {
      const id = specItemIdOf(doc, item);
      if (!out.has(id)) out.set(id, item);
    }
  }
  return out;
}

function _str(v: unknown, fallback = ''): string {
  return v === null || v === undefined ? fallback : String(v);
}

function _obj(v: unknown): Record<string, unknown> | null {
  if (v instanceof Map) return Object.fromEntries(v) as Record<string, unknown>;
  return v !== null && typeof v === 'object' && !Array.isArray(v) ? (v as Record<string, unknown>) : null;
}

function _arr(v: unknown): unknown[] {
  return Array.isArray(v) ? v : [];
}

/**
 * The documents after the clarification merge against `worklist` (its data,
 * as {@link SpecClarificationWorklist.toJson} wrote it and the author edited
 * it); the Dart runtime's `checkClarifications`.
 */
export function checkClarifications(
  documents: Map<string, SpecDocument>,
  worklist: Record<string, unknown>,
  options: { tests?: readonly SpecImpactTestMapping[] } = {},
): SpecClarificationCheck {
  const tests = options.tests ?? [];
  const outcomes: [string, string, SpecClarificationOutcomeValue][] = [];
  const findings: SpecClarificationFinding[] = [];
  const index = new Map<string, Map<string, string>>();
  for (const [k, v] of documents) index.set(k, _itemsById(v));
  const allIds = new Set<string>();
  const allPaths: string[] = [];
  for (const m of index.values()) {
    for (const [id, p] of m) {
      allIds.add(id);
      allPaths.push(p);
    }
  }
  const resolves = (s: string): boolean =>
    allIds.has(s) ||
    allPaths.some((p) => p === s || s.startsWith(`${p}/`)) ||
    [...documents.values()].some((d) => d.hasValuesUnder(s));

  for (const raw of _arr(_obj(worklist)?.['items'])) {
    const it = _obj(raw);
    if (it === null) continue;
    const name = _str(it['document']);
    const doc = documents.get(name) ?? null;
    const ids = index.get(name) ?? new Map<string, string>();
    const itemId = _str(it['sectionId']);
    const itemPath = itemId.includes('-') ? ids.get(itemId) ?? null : itemId;
    const before: Record<string, string> = {};
    for (const [k, v] of Object.entries(_obj(it['mainText']) ?? {})) before[k] = _str(v);
    const after =
      doc === null || itemPath === null ? null : itemPath.includes('/') ? _mainTextOf(doc, itemPath) : {};
    const rewritten =
      after !== null &&
      (Object.keys(after).length !== Object.keys(before).length ||
        Object.entries(after).some(([k, v]) => before[k] !== v));
    const groups = _arr(it['overlaps'])
      .filter((g) => Array.isArray(g))
      .map((g) => (g as unknown[]).map((x) => _str(x)));
    const present = (id: string): boolean => {
      const p = ids.get(id);
      return doc !== null && p !== undefined && (doc.formField(`${p}/content`, 'origin') ?? '').trim().length > 0;
    };

    for (const rc of _arr(it['clarifications'])) {
      const c = _obj(rc);
      if (c === null) continue;
      const id = _str(c['sectionId']);
      const origin = _str(c['origin']).trim();
      const decision = _str(c['decision'], 'fold').trim();
      const reason = _str(c['reason']).trim();

      for (const t of _arr(c['tests'])) {
        const test = _str(t);
        const mapping = tests.find((m) => m.test === test) ?? null;
        if (mapping === null || !mapping.sections.some(resolves)) {
          findings.push(
            new SpecClarificationFinding(
              SpecClarificationFindingCode.CLARIFICATION_TEST_UNMAPPED,
              name,
              id,
              mapping === null
                ? `the test ${test} of ${id} is mapped to nothing any more`
                : `the test ${test} of ${id} is mapped to ` +
                    `${mapping.sections.join(', ')}, none of which the ` +
                    'documents hold',
              test,
            ),
          );
        }
      }

      let outcome: SpecClarificationOutcomeValue;
      let why: string | null = null;
      const at = ids.get(id);
      if (decision === 'kept') {
        if (reason.length === 0) {
          outcome = SpecClarificationOutcome.NOT_FOLDED;
          why = `${id} is listed as kept without a reason`;
        } else {
          outcome = SpecClarificationOutcome.KEPT;
        }
      } else if (doc !== null && at !== undefined) {
        const now = (doc.formField(`${at}/content`, 'origin') ?? '').trim();
        if (now !== origin) {
          outcome = SpecClarificationOutcome.NOT_FOLDED;
          why = `${id} lost its origin ${origin} (now ${now.length === 0 ? 'none' : now})`;
        } else if (!rewritten) {
          outcome = SpecClarificationOutcome.NOT_FOLDED;
          why =
            `the main text of ${itemId} is not rewritten around ${id}; fold it, ` +
            'or list it as kept with a reason';
        } else {
          outcome = SpecClarificationOutcome.FOLDED;
        }
      } else if (groups.some((g) => g.includes(id) && g.some(present))) {
        outcome = SpecClarificationOutcome.COMBINED;
      } else {
        outcome = SpecClarificationOutcome.NOT_FOLDED;
        why = `${id} is gone, and no overlapping clarification it was combined ` + 'into is kept';
      }
      outcomes.push([name, id, outcome]);
      if (why !== null) {
        findings.push(new SpecClarificationFinding(SpecClarificationFindingCode.CLARIFICATION_NOT_FOLDED, name, id, why));
      }
    }
  }
  return new SpecClarificationCheck(outcomes, findings);
}
