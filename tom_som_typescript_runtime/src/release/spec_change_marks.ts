/**
 * The write path of a release in work (SOM §11.9.3, *Release change marks*;
 * SOM §11.2, the heading change ids `changes`) — a port of
 * `tom_som_dart_runtime/lib/src/release/spec_change_marks.dart`: once a
 * release is in work, every change a writer makes to its documents is a
 * release change mark naming its change items, and the section a changed
 * value belongs to accumulates the items in its heading change ids.
 *
 * {@link SpecChangeWriter} is the one API every writer goes through: the
 * editor (`SpecEditor` with `changes`), the review operations' marked writes
 * (`SpecReviewAnnotations` with `changeWriter`), and the document-set
 * operations (`backfill`, `prefill`, `deriveFields`, `renameId`) and the strip
 * merge, which run plain on the release's view of a document
 * ({@link SpecChangeWriter.releaseView}) and hand the result to
 * {@link SpecChangeWriter.adopt}. {@link specChangeMode} says, from the
 * release document `PRM`, whether a write is marked at all.
 */

import { SpecDocument, SpecListItemMove } from '../spec_document';
import { SpecDocumentSet } from '../spec_document_set';
import {
  embeddedCanonicalText,
  embeddedSchemaView,
  isEmbeddedRenditionText,
  parseEmbeddedYaml,
  specEmbeddedContentAt,
  toEmbeddedJson,
  writeEmbeddedYaml,
} from '../spec_embedded';
import { SpecSchemaResolver, SpecSchemaView } from '../spec_json_schema';
import { specRenamedPath } from '../spec_list_order';
import { SpecModel } from '../spec_model';
import { SpecReflection } from '../spec_reflection';
import { specValueIsMarkdown } from '../spec_value_markdown';
import {
  K_SPEC_HEADLINE_FIELD,
  SpecChangeMarkedText,
  acceptReleaseChangesText,
  changeMarkText,
  hasReleaseChangeMarks,
  isReviewMemberId,
  normalizeReviewTime,
  releaseCleanText,
  systemReviewTime,
} from '../spec_review_annotations';
import { changesProblem } from './spec_change_items';
import { SpecRelease } from './spec_release';

/** Why a write of a release is refused. */
export const SpecChangeRefusalCode = {
  /**
   * The release is `released` or `withdrawn`: its folder is closed to writes
   * unless the caller passes `allowReleased`.
   */
  RELEASED_FOLDER: 'releasedFolder',
  /**
   * The release is in work and marks its changes, but the write names no
   * change item: an unattributed change is never written.
   */
  NO_ACTIVE_CHANGE_ITEMS: 'noActiveChangeItems',
  /**
   * A change item of the write is neither `CHI-ITEM-<n>` nor
   * `<version>:CHI-ITEM-<n>`, or is named twice.
   */
  CHANGE_ITEM_INVALID: 'changeItemInvalid',
  /**
   * The write would change a passage a reviewer's proposal (a review mark
   * without a token) holds, so the proposal could not stay a mark of its own
   * (SOM §11.9.3).
   */
  REVIEW_MARK_IN_THE_WAY: 'reviewMarkInTheWay',
} as const;

/** A {@link SpecChangeRefusalCode} value. */
export type SpecChangeRefusalCodeValue =
  (typeof SpecChangeRefusalCode)[keyof typeof SpecChangeRefusalCode];

/** A write of a release refused; nothing was written. */
export class SpecChangeRefusal extends Error {
  /** Why. */
  readonly code: SpecChangeRefusalCodeValue;
  /** The value's path, when one value is concerned. */
  readonly path: string | null;
  /** The value's form field (`@headline` for a headline), or null. */
  readonly field: string | null;

  constructor(
    code: SpecChangeRefusalCodeValue,
    message: string,
    options: { path?: string | null; field?: string | null } = {},
  ) {
    super(message);
    this.name = 'SpecChangeRefusal';
    this.code = code;
    this.path = options.path ?? null;
    this.field = options.field ?? null;
    Object.setPrototypeOf(this, SpecChangeRefusal.prototype);
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { code: this.code, path: this.path, field: this.field, message: this.message };
  }

  toString(): string {
    return `SpecChangeRefusal(${this.code}): ${this.message}`;
  }
}

/** Whether the writes of a release are marked ({@link specChangeMode}). */
export const SpecChangeMode = {
  /**
   * Values are written as given: no release, a release not in work, the
   * initial development, a release without a change set, or a released one
   * written with `allowReleased`.
   */
  PLAIN: 'plain',
  /**
   * Values are written as release change marks naming the context's change
   * items, and the sections changed accumulate them in their heading change
   * ids.
   */
  MARKED: 'marked',
} as const;

/** A {@link SpecChangeMode} value. */
export type SpecChangeModeValue = (typeof SpecChangeMode)[keyof typeof SpecChangeMode];

/**
 * Whether the writes in the release `release` are marked (SOM §11.9.3, *Where
 * release change marks are written*):
 *
 * - no release (`release` null) → `plain`;
 * - status `released` or `withdrawn` → refused (`releasedFolder`) unless
 *   `allowReleased`, then `plain`;
 * - status `inWork`, kind not `initial`, and a change set with an item →
 *   `marked`;
 * - anything else (planned, the initial development, no change set) → `plain`.
 */
export function specChangeMode(
  release: SpecRelease | null,
  options: { allowReleased?: boolean } = {},
): SpecChangeModeValue {
  if (release === null) return SpecChangeMode.PLAIN;
  const status = release.release.status;
  if (status === 'released' || status === 'withdrawn') {
    if (options.allowReleased ?? false) return SpecChangeMode.PLAIN;
    throw new SpecChangeRefusal(
      SpecChangeRefusalCode.RELEASED_FOLDER,
      `the release ${release.label} is ${status}: its documents are not ` +
        'written (pass allowReleased to write them anyway)',
    );
  }
  if (
    status === 'inWork' &&
    release.release.kind !== 'initial' &&
    release.changeItems.length > 0
  ) {
    return SpecChangeMode.MARKED;
  }
  return SpecChangeMode.PLAIN;
}

/**
 * The release the release document `prm` of `model` records, read on its own
 * ({@link SpecRelease.read} of a set holding only it); null when `prm` is no
 * `PRM`.
 */
export function specReleaseOfPrm(model: SpecModel, prm: SpecDocument): SpecRelease | null {
  return SpecRelease.read(new SpecDocumentSet(model, [['prm.tomspecs.yaml', prm]]));
}

/** What a release write is attributed to: the active change items, and the author and time of its attribution tokens. */
export class SpecChangeContext {
  /** The change items a write serves, `CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>`, in order. */
  readonly changeItems: readonly string[];
  /** The review member the marks are attributed to (`{@author …}`), or null. */
  readonly author: string | null;
  /**
   * The change time the marks record (`2026-12-05T10:00+01:00`), or null for
   * the time the writer is made.
   */
  readonly at: string | null;

  constructor(
    changeItems: readonly string[],
    options: { author?: string | null; at?: string | null } = {},
  ) {
    this.changeItems = changeItems;
    this.author = options.author ?? null;
    this.at = options.at ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { changeItems: this.changeItems, author: this.author, at: this.at };
  }
}

/**
 * The section the value at `valuePath` belongs to (SOM §11.2: the heading
 * whose change ids its changes add to): a body (`…/content`, text or form)
 * belongs to its parent; any other value — a named content or scalar member,
 * a scalar list item, a headline's section — is a section of its own.
 */
export function specChangeSectionOf(valuePath: string): string {
  const slash = valuePath.lastIndexOf('/');
  if (slash > 0 && valuePath.substring(slash + 1) === 'content') {
    return valuePath.substring(0, slash);
  }
  return valuePath;
}

const _ITEM_PATH = /^(.*)-([0-9]+)$/;

/** The list an item path `<list>-<n>` belongs to, or null. */
function _listOf(itemPath: string): string | null {
  const m = _ITEM_PATH.exec(itemPath);
  return m === null ? null : m[1];
}

function _isUnder(path: string, prefix: string): boolean {
  return path === prefix || path.startsWith(`${prefix}/`);
}

function _sorted(paths: Iterable<string>): string[] {
  return Array.from(paths).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
}

function _slashes(s: string): number {
  let n = 0;
  for (let i = 0; i < s.length; i++) if (s[i] === '/') n++;
  return n;
}

/** A copy of `doc`'s stores. */
function _copy(doc: SpecDocument): SpecDocument {
  const out = new SpecDocument();
  out.loadJson(doc.toJson());
  return out;
}

/** A value of an embedded data model as Dart's string interpolation writes it. */
function _text(v: unknown): string {
  return v === null || v === undefined ? 'null' : String(v);
}

/**
 * The one write path of a release in work: every value it writes is marked
 * against the value's round original with the context's change items
 * ({@link changeMarkText}), and every section it changes accumulates the items
 * in its heading change ids, the section a value belongs to and no parent
 * ({@link specChangeSectionOf}).
 *
 * Structural writes: a new list item gets the items in its own heading's
 * change ids and its values are written plain; a removed list item puts them
 * on the heading of its list (the section holding the items); a moved item
 * keeps its ids and gets the items; a renamed item keeps its ids and gets the
 * items (the rename is a change of its item).
 */
export class SpecChangeWriter {
  /** The document written. */
  readonly document: SpecDocument;
  /** The change items, author and time the writes are attributed to. */
  readonly context: SpecChangeContext;
  /**
   * The model, for the embedded members (SOM §11.3 rule 7); without it an
   * embedded member is written as text.
   */
  readonly model: SpecModel | null;
  /** Where the embedded members' schemas are found (default: the bundled copies). */
  readonly schemas: SpecSchemaResolver | null;
  /** The change time every mark of this writer records. */
  readonly changedAt: string;

  private readonly _added = new Set<string>();

  /**
   * A writer for `document` attributing its writes to `context`. Refused
   * ({@link SpecChangeRefusal}) when the context names no change item
   * (`noActiveChangeItems`) or an item that is not one or twice
   * (`changeItemInvalid`); an author that is not a member id is an `Error`, a
   * time that is not a change time a `SpecReviewAnnotationError`.
   */
  constructor(
    document: SpecDocument,
    context: SpecChangeContext,
    options: {
      model?: SpecModel | null;
      schemas?: SpecSchemaResolver | null;
      clock?: (() => string) | null;
    } = {},
  ) {
    this.document = document;
    this.context = context;
    this.model = options.model ?? null;
    this.schemas = options.schemas ?? null;
    const clock = options.clock ?? null;
    this.changedAt =
      context.at !== null
        ? normalizeReviewTime(context.at)
        : clock !== null
          ? clock()
          : systemReviewTime();
    if (context.changeItems.length === 0) {
      throw new SpecChangeRefusal(
        SpecChangeRefusalCode.NO_ACTIVE_CHANGE_ITEMS,
        'the release marks its changes, and the write names no change item',
      );
    }
    const problem = changesProblem(context.changeItems);
    if (problem !== null) {
      throw new SpecChangeRefusal(
        SpecChangeRefusalCode.CHANGE_ITEM_INVALID,
        `the change items of the write are not a list of change items: ${problem}`,
      );
    }
    const author = context.author;
    if (author !== null && !isReviewMemberId(author)) {
      throw new Error('is not a member id');
    }
  }

  /**
   * The writer for `document` in `release`: null when its writes are plain
   * ({@link specChangeMode}), else a writer for `context`. Refused like
   * {@link specChangeMode} (`releasedFolder`), and with `noActiveChangeItems`
   * when the release marks its writes and `context` is null.
   */
  static forRelease(
    document: SpecDocument,
    release: SpecRelease | null,
    context: SpecChangeContext | null,
    options: {
      allowReleased?: boolean;
      model?: SpecModel | null;
      schemas?: SpecSchemaResolver | null;
    } = {},
  ): SpecChangeWriter | null {
    if (
      specChangeMode(release, { allowReleased: options.allowReleased ?? false }) ===
      SpecChangeMode.PLAIN
    ) {
      return null;
    }
    if (context === null) {
      throw new SpecChangeRefusal(
        SpecChangeRefusalCode.NO_ACTIVE_CHANGE_ITEMS,
        `the release ${(release as SpecRelease).label} is in work and marks its changes; ` +
          'name the change items the write serves',
      );
    }
    return new SpecChangeWriter(document, context, {
      model: options.model ?? null,
      schemas: options.schemas ?? null,
    });
  }

  // --- the heading change ids ----------------------------------------------

  /**
   * Adds the context's change items to the heading change ids of the section
   * `sectionPath` (SOM §11.2): first-written order, no item twice.
   */
  recordChange(sectionPath: string): void {
    const ids = [...(this.document.changes(sectionPath) ?? [])];
    let grew = false;
    for (const item of this.context.changeItems) {
      if (!ids.includes(item)) {
        ids.push(item);
        grew = true;
      }
    }
    if (grew) this.document.setChanges(sectionPath, ids);
  }

  private _isNew(path: string): boolean {
    for (const a of this._added) if (_isUnder(path, a)) return true;
    return false;
  }

  private _isEmbedded(path: string, field: string | null): boolean {
    return (
      field === null && this.model !== null && specEmbeddedContentAt(this.model, path) !== null
    );
  }

  // --- values --------------------------------------------------------------

  private _get(path: string, field: string | null): string {
    return (
      (field === K_SPEC_HEADLINE_FIELD
        ? this.document.headline(path)
        : field === null
          ? this.document.content(path)
          : this.document.formField(path, field)) ?? ''
    );
  }

  private _set(path: string, field: string | null, value: string): void {
    if (field === K_SPEC_HEADLINE_FIELD) {
      this.document.setHeadline(path, value);
    } else if (field === null) {
      this.document.setContent(path, value);
    } else {
      this.document.setFormField(path, field, value);
    }
  }

  /** The section a value at `path` / `field` belongs to: a headline's is its own section. */
  static sectionOf(path: string, field: string | null): string {
    return field === K_SPEC_HEADLINE_FIELD ? path : specChangeSectionOf(path);
  }

  private _reflectionCache: SpecReflection | null = null;

  /**
   * Whether the value at `path` / `field` is Markdown whose canonical form is
   * compared (SOM §11.3, *Markdown inside a value*); never without a model.
   */
  private _isMarkdown(path: string, field: string | null): boolean {
    if (this.model === null) return false;
    this._reflectionCache ??= new SpecReflection(this.model);
    return specValueIsMarkdown(this._reflectionCache, path, field);
  }

  private _mark(
    path: string,
    field: string | null,
    current: string,
    text: string,
  ): SpecChangeMarkedText {
    const r = changeMarkText(current, text, {
      changeItems: this.context.changeItems,
      author: this.context.author,
      changedAt: this.changedAt,
      canonical: this._isMarkdown(path, field),
    });
    if (r.refused) {
      throw new SpecChangeRefusal(
        SpecChangeRefusalCode.REVIEW_MARK_IN_THE_WAY,
        `the change at ${path}${field === null ? '' : ` / ${field}`} touches the ` +
          `proposal ${r.refusedMark}; decide it first, or change the text ` +
          'beside it',
        { path, field },
      );
    }
    return r;
  }

  /**
   * Writes `text` at `path` / `field` (null: content; `@headline`: the
   * headline) as release change marks against the value's round original, and
   * adds the items to its section's heading change ids when it changed. A
   * value under a list item this writer added is written plain. An embedded
   * member (with the model) is read as YAML and written through
   * {@link setEmbedded}.
   */
  setValue(path: string, field: string | null, text: string): SpecChangeMarkedText {
    const current = this._get(path, field);
    if (this._isNew(path)) {
      this._set(path, field, text);
      return new SpecChangeMarkedText(this._get(path, field), {
        exact: true,
        changed: current !== text,
      });
    }
    if (this._isEmbedded(path, field) && text.length > 0) {
      const parsed = parseEmbeddedYaml(text);
      if (parsed.ok) {
        this.setEmbedded(path, parsed.value);
        const now = this._get(path, field);
        return new SpecChangeMarkedText(now, { exact: true, changed: now !== current });
      }
    }
    const r = this._mark(path, field, current, text);
    if (r.changed) {
      this._set(path, field, r.text);
      this.recordChange(SpecChangeWriter.sectionOf(path, field));
    }
    return r;
  }

  /** {@link setValue} for the content at `path`. */
  setContent(path: string, text: string): SpecChangeMarkedText {
    return this.setValue(path, null, text);
  }

  /** {@link setValue} for the form field `field` of the form at `path`. */
  setFormField(path: string, field: string, text: string): SpecChangeMarkedText {
    return this.setValue(path, field, text);
  }

  /** {@link setValue} for the headline of the section at `path`. */
  setHeadline(path: string, text: string): SpecChangeMarkedText {
    return this.setValue(path, K_SPEC_HEADLINE_FIELD, text);
  }

  /**
   * Marks the value at `path` / `field`, already written, as a change against
   * `earlier` (its round original): the value is read clean (release change
   * marks accepted, proposals rejected) and marked against `earlier` like
   * {@link setValue}.
   */
  markAgainst(path: string, field: string | null, earlier: string): SpecChangeMarkedText {
    const current = this._get(path, field);
    const clean = releaseCleanText(current);
    const r = this._mark(path, field, earlier, clean);
    // No change: the value is its clean text — the earlier text itself, or,
    // for a Markdown value that only differs from it in form, the text as
    // written.
    const text = r.changed ? r.text : clean;
    if (text !== current) {
      this._set(path, field, text);
      this.recordChange(SpecChangeWriter.sectionOf(path, field));
    }
    return new SpecChangeMarkedText(text, { exact: r.exact, changed: text !== current });
  }

  // --- embedded members ----------------------------------------------------

  /**
   * Writes `value` (the JSON data model) at the embedded member `path` (SOM
   * §11.3 rule 7) as `setEmbedded` does, with the changes to its prose strings
   * — a string whose schema declares `contentMediaType: text/markdown`
   * (`K_SPEC_PROSE_MEDIA_TYPE`, TD-20) — written as release change marks
   * inside the string; every other changed key is written as given and
   * recorded only through the heading change ids of the embedded member's
   * section. Entries of the list are matched by the member's item key (else
   * by position), keys by name; a new entry is written plain. Needs the model.
   */
  setEmbedded(path: string, value: unknown): void {
    const m = this.model;
    if (m === null) throw new Error(`the change writer needs the model for ${path}`);
    const def = specEmbeddedContentAt(m, path);
    const current = this.document.content(path) ?? '';
    const json = toEmbeddedJson(value);
    if (this._isNew(path) || def === null) {
      this.document.setEmbedded(path, json, { model: m, schemas: this.schemas });
      return;
    }
    let old: unknown = null;
    if (current.length > 0 && !isEmbeddedRenditionText(current)) {
      const parsed = parseEmbeddedYaml(current);
      if (parsed.ok) old = parsed.value;
    }
    const view = embeddedSchemaView(def, this.schemas ?? new SpecSchemaResolver());
    const merged = old === null ? json : this._mergeEmbedded(path, old, json, view, def.itemKey);
    this.document.setEmbedded(path, merged, { model: m, schemas: this.schemas });
    if ((this.document.content(path) ?? '') !== current) {
      this.recordChange(specChangeSectionOf(path));
    }
  }

  private _mergeEmbedded(
    path: string,
    old: unknown,
    neu: unknown,
    view: SpecSchemaView | null,
    itemKey: string | null = null,
  ): unknown {
    if (typeof neu === 'string') {
      if (view !== null && view.isProse && (typeof old === 'string' || old === null || old === undefined)) {
        return this._mark(path, null, (old as string | null | undefined) ?? '', neu).text;
      }
      return neu;
    }
    if (neu instanceof Map) {
      if (!(old instanceof Map)) return neu;
      const out = new Map<string, unknown>();
      for (const [key, value] of neu) {
        out.set(
          String(key),
          this._mergeEmbedded(path, old.get(String(key)), value, view?.child(String(key)) ?? null),
        );
      }
      return out;
    }
    if (Array.isArray(neu)) {
      if (!Array.isArray(old)) return neu;
      const items = view?.items ?? null;
      return neu.map((item, i) => {
        let match: unknown = null;
        if (itemKey !== null && item instanceof Map && item.has(itemKey)) {
          for (const o of old) {
            if (o instanceof Map && _text(o.get(itemKey)) === _text(item.get(itemKey))) {
              match = o;
              break;
            }
          }
        } else if (itemKey === null && i < old.length) {
          match = old[i];
        }
        return match === null || match === undefined
          ? item
          : this._mergeEmbedded(path, match, item, items);
      });
    }
    return neu;
  }

  // --- structure -----------------------------------------------------------

  /**
   * Adds an item to the list at `listPath` ({@link SpecDocument.addListItem}):
   * the item gets the change items in its own heading's change ids, and the
   * values written under it afterwards are plain.
   */
  addListItem(listPath: string, options: { sectionId?: string | null } = {}): string {
    const item = this.document.addListItem(listPath, options.sectionId ?? null);
    this._added.add(item);
    this.recordChange(item);
    return item;
  }

  /**
   * Removes the list item at `itemPath` ({@link SpecDocument.removeListItem}):
   * its list's heading gets the change items, unless the list itself lies
   * under an item this writer added.
   */
  removeListItem(itemPath: string): boolean {
    const list = _listOf(itemPath);
    const ok = this.document.removeListItem(itemPath);
    if (!ok) return false;
    for (const a of Array.from(this._added)) {
      if (_isUnder(a, itemPath)) this._added.delete(a);
    }
    if (list !== null && !this._isNew(list)) this.recordChange(list);
    return true;
  }

  /**
   * Moves the list item at `itemPath` ({@link SpecDocument.moveListItem}): it
   * keeps its heading change ids and gets the change items.
   */
  moveListItem(
    model: SpecModel,
    itemPath: string,
    toIndex: number,
    options: { toList?: string | null } = {},
  ): SpecListItemMove {
    const move = this.document.moveListItem(model, itemPath, toIndex, options.toList ?? null);
    const added = Array.from(this._added);
    this._added.clear();
    for (const a of added) {
      this._added.add(specRenamedPath(move.renamed as Map<string, string>, a));
    }
    if (!this._isNew(move.path)) this.recordChange(move.path);
    return move;
  }

  /**
   * Renames the list item at `itemPath` to `sectionId`
   * ({@link SpecDocument.setItemSectionId}): it keeps its heading change ids
   * and gets the change items.
   */
  setItemSectionId(itemPath: string, sectionId: string): void {
    const before = this.document.itemSectionId(itemPath);
    this.document.setItemSectionId(itemPath, sectionId);
    if (before !== sectionId && !this._isNew(itemPath)) this.recordChange(itemPath);
  }

  /**
   * Clears the section at `path`: every list item beneath it removed
   * ({@link removeListItem}), every value beneath it written empty as a
   * deletion ({@link setValue}), its `codeSpec` and `units` cleared with the
   * change items on their sections. The heading change ids stay (SOM §11.2:
   * they stay for the whole release). All or nothing: refused
   * ({@link SpecChangeRefusal}), nothing is cleared.
   */
  clearSection(path: string): void {
    const before = this.document.toJson();
    const added = Array.from(this._added);
    try {
      this._clearSection(path);
    } catch (e) {
      if (!(e instanceof SpecChangeRefusal)) throw e;
      // All or nothing: the document as it was.
      const binding = this.document.embeddedBinding;
      this.document.embeddedBinding = null;
      try {
        this.document.loadJson(before);
      } finally {
        this.document.embeddedBinding = binding;
      }
      this._added.clear();
      for (const a of added) this._added.add(a);
      throw e;
    }
  }

  private _clearSection(path: string): void {
    const d = this.document;
    const lists = Array.from(d.listPaths)
      .filter((l) => _isUnder(l, path))
      .sort((a, b) => a.length - b.length);
    for (const list of lists) {
      for (const item of d.listItems(list)) this.removeListItem(item);
    }
    for (const p of _sorted(d.contentPaths)) {
      if (_isUnder(p, path)) this.setValue(p, null, '');
    }
    for (const p of _sorted(d.formPaths)) {
      if (!_isUnder(p, path)) continue;
      for (const f of _sorted(d.formFieldNames(p))) this.setValue(p, f, '');
    }
    for (const p of _sorted(d.headlinePaths)) {
      if (_isUnder(p, path)) this.setValue(p, K_SPEC_HEADLINE_FIELD, '');
    }
    for (const p of _sorted(d.codeSpecPaths)) {
      if (!_isUnder(p, path)) continue;
      d.setCodeSpec(p, '');
      if (!this._isNew(p)) this.recordChange(p);
    }
    for (const p of _sorted(d.unitsPaths)) {
      if (!_isUnder(p, path)) continue;
      d.setUnits(p, '');
      if (!this._isNew(p)) this.recordChange(p);
    }
  }

  // --- whole documents -----------------------------------------------------

  /**
   * A copy of `document` as the release has it so far: every release change
   * mark accepted, in content, form fields and headlines; the review marks
   * left as written. An embedded member of `model` is written canonically
   * again ({@link embeddedCanonicalText}). What an operation that does not
   * know release change marks runs on before its result is
   * {@link adopt}ed.
   */
  static releaseView(
    document: SpecDocument,
    options: { model?: SpecModel | null; schemas?: SpecSchemaResolver | null } = {},
  ): SpecDocument {
    const model = options.model ?? null;
    const view = _copy(document);
    for (const p of Array.from(view.contentPaths)) {
      const v = view.content(p) as string;
      if (!hasReleaseChangeMarks(v)) continue;
      let t = acceptReleaseChangesText(v);
      if (model !== null) {
        t = embeddedCanonicalText(model, p, t, { schemas: options.schemas ?? null }) ?? t;
      }
      view.setContent(p, t);
    }
    for (const p of Array.from(view.formPaths)) {
      for (const f of Array.from(view.formFieldNames(p))) {
        const v = view.formField(p, f) as string;
        if (hasReleaseChangeMarks(v)) view.setFormField(p, f, acceptReleaseChangesText(v));
      }
    }
    for (const p of Array.from(view.headlinePaths)) {
      const v = view.headline(p) as string;
      if (hasReleaseChangeMarks(v)) view.setHeadline(p, acceptReleaseChangesText(v));
    }
    return view;
  }

  /**
   * Writes `after` — what an operation made of `view`, this document's
   * {@link releaseView} as it was before the operation — into the document as
   * release change marks. `renamed` maps the item paths the operation
   * renumbered, old → new (as `deriveFields` answers them).
   *
   * The document takes `after`'s structure. A value `after` holds as `view`
   * did keeps the document's text, marks included; a changed one is marked
   * against the document's ({@link setValue}); a value cleared under a
   * surviving section is marked deleted. An item `after` adds gets the items
   * in its own heading change ids and its values plain; an item it removes
   * puts them on its list's heading; an item whose stored section id changed,
   * and a section whose `codeSpec` or `units` changed, get them too. A `view`
   * holding nothing (a new document) is written plain, its roots getting the
   * items. All or nothing: a value that cannot be written
   * ({@link SpecChangeRefusal}, `reviewMarkInTheWay`) leaves the document as
   * it was.
   */
  adopt(
    after: SpecDocument,
    options: { view: SpecDocument; renamed?: ReadonlyMap<string, string> },
  ): void {
    const view = options.view;
    const renamed = options.renamed ?? new Map<string, string>();
    const document = this.document;
    const original = _copy(document);
    // new path → old path, and back: renamed, then the items matched by their
    // stored section ids, outer lists first, so an inner list's old path
    // follows its item's.
    const inverse = new Map<string, string>();
    for (const [k, v] of renamed) inverse.set(v, k);
    const forward = new Map<string, string>(renamed);
    const oldOf = (p: string): string => specRenamedPath(inverse, p);
    const newOf = (p: string): string => specRenamedPath(forward, p);
    const fresh = view.isEmpty;

    // The items after keeps (by their old paths) and the ones it adds: an
    // item with a stored id is the old item of that id in its list; any other
    // is the old item at its path, unless that one went to another.
    const kept = new Set<string>();
    const added: string[] = [];
    const renamedIds: string[] = [];
    const lists = Array.from(after.listPaths).sort((a, b) => {
      const d = _slashes(a) - _slashes(b);
      return d !== 0 ? d : a < b ? -1 : a > b ? 1 : 0;
    });
    for (const list of lists) {
      const oldItems = view.listItems(oldOf(list));
      const byId = new Map<string, string>();
      for (const o of oldItems) {
        const id = view.itemSectionId(o);
        if (id !== null) byId.set(id, o);
      }
      const items = after.listItems(list);
      const match = new Map<string, string>();
      const claimed = new Set<string>();
      for (const item of items) {
        const id = after.itemSectionId(item);
        const o = id === null ? undefined : byId.get(id);
        if (o !== undefined && !claimed.has(o)) {
          claimed.add(o);
          match.set(item, o);
        }
      }
      for (const item of items) {
        if (match.has(item)) continue;
        const o = oldOf(item);
        if (oldItems.includes(o) && !claimed.has(o)) {
          claimed.add(o);
          match.set(item, o);
        }
      }
      for (const item of items) {
        const o = match.get(item);
        if (o === undefined) {
          added.push(item);
          continue;
        }
        kept.add(o);
        if (o !== oldOf(item)) {
          inverse.set(item, o);
          forward.set(o, item);
        }
        if (after.itemSectionId(item) !== view.itemSectionId(o)) renamedIds.push(item);
      }
    }
    const isNewHere = (p: string): boolean => fresh || added.some((a) => _isUnder(p, a));
    // Whether every item an old path lies under survives.
    const liveOld = (old: string): boolean => {
      let prefix = '';
      for (const s of old.split('/')) {
        prefix = prefix.length === 0 ? s : `${prefix}/${s}`;
        const list = _listOf(prefix);
        if (list !== null && view.listItems(list).includes(prefix) && !kept.has(prefix)) {
          return false;
        }
      }
      return true;
    };

    const binding = document.embeddedBinding;
    document.embeddedBinding = null;
    document.loadJson(after.toJson());
    const changedSections: string[] = [];
    try {
      const value = (p: string, field: string | null, a: string, v: string, o: string): void => {
        if (isNewHere(p)) return;
        if (a === v) {
          this._set(p, field, o);
          return;
        }
        if (field === null && this._isEmbedded(p, field) && a.length > 0) {
          const oldParsed = o.length === 0 ? null : parseEmbeddedYaml(o);
          const newParsed = parseEmbeddedYaml(a);
          const def = specEmbeddedContentAt(this.model as SpecModel, p);
          if (newParsed.ok && (oldParsed === null || oldParsed.ok)) {
            const schema = embeddedSchemaView(def, this.schemas ?? new SpecSchemaResolver());
            const merged =
              oldParsed === null
                ? newParsed.value
                : this._mergeEmbedded(
                    p,
                    oldParsed.value,
                    newParsed.value,
                    schema,
                    def === null ? null : def.itemKey,
                  );
            this._set(p, null, writeEmbeddedYaml(merged, schema));
            changedSections.push(specChangeSectionOf(p));
            return;
          }
        }
        const r = this._mark(p, field, o, a);
        this._set(p, field, r.text);
        if (r.changed) changedSections.push(SpecChangeWriter.sectionOf(p, field));
      };

      // Content, forms and headlines after holds.
      for (const p of _sorted(after.contentPaths)) {
        const old = oldOf(p);
        value(p, null, after.content(p) ?? '', view.content(old) ?? '', original.content(old) ?? '');
      }
      for (const p of _sorted(after.formPaths)) {
        const old = oldOf(p);
        for (const f of _sorted(after.formFieldNames(p))) {
          value(
            p,
            f,
            after.formField(p, f) ?? '',
            view.formField(old, f) ?? '',
            original.formField(old, f) ?? '',
          );
        }
      }
      for (const p of _sorted(after.headlinePaths)) {
        const old = oldOf(p);
        value(
          p,
          K_SPEC_HEADLINE_FIELD,
          after.headline(p) ?? '',
          view.headline(old) ?? '',
          original.headline(old) ?? '',
        );
      }
      // Values after cleared under a section it keeps.
      for (const old of _sorted(view.contentPaths)) {
        const p = newOf(old);
        if (!liveOld(old) || after.content(p) !== null) continue;
        value(p, null, '', view.content(old) ?? '', original.content(old) as string);
      }
      for (const old of _sorted(view.formPaths)) {
        const p = newOf(old);
        if (!liveOld(old)) continue;
        for (const f of _sorted(view.formFieldNames(old))) {
          if (after.formField(p, f) !== null) continue;
          value(p, f, '', view.formField(old, f) ?? '', original.formField(old, f) ?? '');
        }
      }
      for (const old of _sorted(view.headlinePaths)) {
        const p = newOf(old);
        if (!liveOld(old) || after.headline(p) !== null) continue;
        value(
          p,
          K_SPEC_HEADLINE_FIELD,
          '',
          view.headline(old) ?? '',
          original.headline(old) as string,
        );
      }
    } catch (e) {
      if (e instanceof SpecChangeRefusal) {
        // All or nothing: the document as it was.
        document.loadJson(original.toJson());
      }
      throw e;
    } finally {
      document.embeddedBinding = binding;
    }

    // The heading change ids.
    if (fresh) {
      const roots = new Set<string>();
      for (const p of [
        ...Array.from(after.contentPaths),
        ...Array.from(after.formPaths),
        ...Array.from(after.listPaths),
        ...Array.from(after.headlinePaths),
      ]) {
        roots.add(p.split('/')[0]);
      }
      for (const r of _sorted(roots)) this.recordChange(r);
      return;
    }
    for (const s of changedSections) this.recordChange(s);
    for (const item of added) {
      const list = _listOf(item);
      if (list !== null && isNewHere(list)) continue;
      this.recordChange(item);
    }
    for (const list of _sorted(view.listPaths)) {
      if (!liveOld(list)) continue;
      const removed = view.listItems(list).some((i) => !kept.has(i));
      if (removed) this.recordChange(newOf(list));
    }
    for (const item of renamedIds) this.recordChange(item);
    const places = new Set<string>([...Array.from(after.codeSpecPaths), ...Array.from(after.unitsPaths)]);
    for (const old of Array.from(view.codeSpecPaths)) if (liveOld(old)) places.add(newOf(old));
    for (const old of Array.from(view.unitsPaths)) if (liveOld(old)) places.add(newOf(old));
    for (const p of _sorted(places)) {
      if (isNewHere(p)) continue;
      const old = oldOf(p);
      if (after.codeSpec(p) !== view.codeSpec(old) || after.units(p) !== view.units(old)) {
        this.recordChange(p);
      }
    }
  }
}

/**
 * The release's view of every document of `set`
 * ({@link SpecChangeWriter.releaseView}), as it is before an operation runs,
 * and a set of copies of them the operation runs on. @internal
 */
export function specReleaseViews(
  set: SpecDocumentSet,
): [Map<string, SpecDocument>, SpecDocumentSet] {
  const befores = new Map<string, SpecDocument>();
  for (const n of set.names) {
    befores.set(n, SpecChangeWriter.releaseView(set.get(n) as SpecDocument, { model: set.model }));
  }
  const copies: Array<[string, SpecDocument]> = [];
  for (const [k, v] of befores) copies.push([k, _copy(v)]);
  return [befores, new SpecDocumentSet(set.model, copies)];
}
