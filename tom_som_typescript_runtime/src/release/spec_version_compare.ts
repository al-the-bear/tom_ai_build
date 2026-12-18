/**
 * Two versions of one TomSpecs document compared value by value
 * (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format,
 * `tom_specs_change_report.md`) — a port of
 * `tom_som_dart_runtime/lib/src/release/spec_version_compare.dart`.
 *
 * {@link compareSpecVersions} works per document and per section, never on
 * the whole document's text: content values, form fields by name, headlines,
 * `codeSpec` and `units`, list items matched by their section id, and
 * embedded values (SOM §11.3 rule 7) by their entries' item key. Every change
 * is `added`, `removed` or `changed`. The round end (`spec_round_end.ts`) and
 * the semantic diff build on its result.
 */

import { SpecDocument } from '../spec_document';
import {
  SpecEmbeddedContent,
  isEmbeddedRenditionText,
  parseEmbeddedYaml,
  specEmbeddedContentAt,
} from '../spec_embedded';
import { SpecSchemaResolver, isJsonNumber, jsonNumberValue } from '../spec_json_schema';
import { SomMetaNode, SomMetaTree } from '../spec_meta';
import { buildSomMetaTree } from '../spec_meta_bridge';
import { SpecModel } from '../spec_model';
import { SpecReflection } from '../spec_reflection';
import {
  K_SPEC_HEADLINE_FIELD,
  applyInlineMarksText,
  releaseCleanText,
  removeAnnotationBlocksText,
} from '../spec_review_annotations';
import { effectiveListItemSectionId } from '../spec_section_id';
import { specNormalizeValueMarkdown, specValueIsMarkdown } from '../spec_value_markdown';
import { formatYamlFloat, YamlFloat } from '../yaml';
import { specChangeSectionOf } from './spec_change_marks';

/** How {@link compareSpecVersions} reads a value before it compares it. */
export const SpecCompareView = {
  /**
   * As the release has it: every release change mark accepted, every review
   * mark rejected, the comment, question and conflict blocks removed (SOM
   * §11.9.3, §11.9.5) — an annotation is review state, not a change of the
   * specification.
   */
  RELEASE: 'release',
  /** As written: marks and annotation blocks are part of the text. */
  RAW: 'raw',
} as const;

/** A {@link SpecCompareView} value. */
export type SpecCompareViewValue = (typeof SpecCompareView)[keyof typeof SpecCompareView];

/** What happened to a value, an item or a list. */
export const SpecVersionChangeKind = {
  /** It is in the later version only. */
  ADDED: 'added',
  /** It is in the earlier version only. */
  REMOVED: 'removed',
  /** It is in both, different. */
  CHANGED: 'changed',
} as const;

/** A {@link SpecVersionChangeKind} value. */
export type SpecVersionChangeKindValue =
  (typeof SpecVersionChangeKind)[keyof typeof SpecVersionChangeKind];

/** What a {@link SpecVersionChange} is about, in the order changes sort by. */
export const SpecVersionValueKind = {
  /**
   * A content or scalar leaf (`…/content`, a named content member, a scalar
   * list item); an embedded value too.
   */
  CONTENT: 'content',
  /** A form field, by its name ({@link SpecVersionChange.field}). */
  FORM_FIELD: 'formField',
  /** A stored headline. */
  HEADLINE: 'headline',
  /** A section's `codeSpec` routing marker. */
  CODE_SPEC: 'codeSpec',
  /** A section's generation units. */
  UNITS: 'units',
  /** A list item, added or removed with everything under it. */
  ITEM: 'item',
  /** A list item kept whose section id changed (a rename). */
  ITEM_ID: 'itemId',
  /** A list whose items kept in both versions stand in another order. */
  ORDER: 'order',
} as const;

/** A {@link SpecVersionValueKind} value. */
export type SpecVersionValueKindValue =
  (typeof SpecVersionValueKind)[keyof typeof SpecVersionValueKind];

/** The value kinds in their declared order (the sort order of changes). */
const _WHAT_ORDER: readonly SpecVersionValueKindValue[] = Object.values(SpecVersionValueKind);

function _cmp(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/**
 * One change of an embedded value (SOM §11.3 rule 7), by the item key of its
 * entry: a whole entry added or removed, or one place in an entry (or in a
 * value that is no keyed list) changed, added or removed.
 */
export class SpecEmbeddedChange {
  /** What happened. */
  readonly kind: SpecVersionChangeKindValue;
  /**
   * The entry's item-key value (`DEP-2`), or null when the value is no list
   * keyed by an item key.
   */
  readonly key: string | null;
  /**
   * The JSON Pointer of the place inside the entry (or the value): `''` for
   * the whole entry, `/spec/form`.
   */
  readonly pointer: string;
  /** The value before (the JSON data model), or null when added. */
  readonly oldValue: unknown;
  /** The value after, or null when removed. */
  readonly newValue: unknown;

  constructor(init: {
    kind: SpecVersionChangeKindValue;
    key: string | null;
    pointer: string;
    oldValue?: unknown;
    newValue?: unknown;
  }) {
    this.kind = init.kind;
    this.key = init.key;
    this.pointer = init.pointer;
    this.oldValue = init.oldValue ?? null;
    this.newValue = init.newValue ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      kind: this.kind,
      key: this.key,
      pointer: this.pointer,
      old: this.oldValue,
      new: this.newValue,
    };
  }
}

/** One change between two versions of a document. */
export class SpecVersionChange {
  /** What happened. */
  readonly kind: SpecVersionChangeKindValue;
  /** What it is about. */
  readonly what: SpecVersionValueKindValue;
  /**
   * The value's path in the later version (an item's path; a list's path for
   * `order`); in the earlier version for a removal.
   */
  readonly path: string;
  /**
   * The same place's path in the earlier version, null when added. It differs
   * from {@link path} when an item was renumbered or moved.
   */
  readonly fromPath: string | null;
  /**
   * A form field's name; `@headline`, `@codeSpec`, `@units` for those values;
   * null otherwise.
   */
  readonly field: string | null;
  /**
   * The section the change belongs to — the section whose heading change ids
   * record it (SOM §11.2): a body's parent ({@link specChangeSectionOf}), a
   * headline's, `codeSpec`'s and `units`' own section, an item's own path, a
   * list's path for an order. In the later version; in the earlier one for a
   * removal.
   */
  readonly section: string;
  /**
   * For `item` and `itemId`: the item's section id (stored, else positional),
   * in the later version (the earlier one for a removal).
   */
  readonly sectionId: string | null;
  /**
   * The text before as written (null when added); for `itemId` the old
   * section id, for `order` the old order of the items' section ids,
   * comma-joined; null for an item.
   */
  readonly oldValue: string | null;
  /** The text after as written (null when removed); as {@link oldValue}. */
  readonly newValue: string | null;
  /**
   * For an embedded value: its changes by entry, in order; null for any other
   * value and when either side does not read.
   */
  readonly embedded: readonly SpecEmbeddedChange[] | null;

  constructor(init: {
    kind: SpecVersionChangeKindValue;
    what: SpecVersionValueKindValue;
    path: string;
    section: string;
    fromPath?: string | null;
    field?: string | null;
    sectionId?: string | null;
    oldValue?: string | null;
    newValue?: string | null;
    embedded?: readonly SpecEmbeddedChange[] | null;
  }) {
    this.kind = init.kind;
    this.what = init.what;
    this.path = init.path;
    this.section = init.section;
    this.fromPath = init.fromPath ?? null;
    this.field = init.field ?? null;
    this.sectionId = init.sectionId ?? null;
    this.oldValue = init.oldValue ?? null;
    this.newValue = init.newValue ?? null;
    this.embedded = init.embedded ?? null;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      kind: this.kind,
      what: this.what,
      path: this.path,
      fromPath: this.fromPath,
      field: this.field,
      section: this.section,
      sectionId: this.sectionId,
      old: this.oldValue,
      new: this.newValue,
      embedded: this.embedded === null ? null : this.embedded.map((e) => e.toJson()),
    };
  }
}

/** What {@link compareSpecVersions} answers. */
export class SpecVersionComparison {
  constructor(
    /**
     * Every change, ordered by {@link SpecVersionChange.path}, then the kind
     * of value ({@link SpecVersionValueKind} order), then the field.
     */
    readonly changes: readonly SpecVersionChange[],
    /** The items matched in both versions whose path differs: earlier path → later path. */
    readonly renamed: ReadonlyMap<string, string>,
  ) {}

  /** Whether the two versions are equal (as the view reads them). */
  get isEmpty(): boolean {
    return this.changes.length === 0;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    const renamed: Record<string, string> = {};
    for (const [k, v] of this.renamed) renamed[k] = v;
    return { changes: this.changes.map((c) => c.toJson()), renamed };
  }
}

/** `value` read as `view` reads it ({@link SpecCompareView}). */
export function specCompareViewText(value: string, view: SpecCompareViewValue): string {
  if (view === SpecCompareView.RAW) return value;
  return value.includes('{') || value.includes('>')
    ? releaseCleanText(removeAnnotationBlocksText(value))
    : value;
}

/**
 * `value` as the round began: every inline mark rejected — the release's
 * change marks and the reviewers' proposals alike — and every comment,
 * question and conflict block removed. Two values equal here differ only in
 * marks and annotations; one that differs here was changed without a mark.
 */
export function specRoundOriginalText(value: string): string {
  return value.includes('{') || value.includes('>')
    ? applyInlineMarksText(removeAnnotationBlocksText(value), { accept: false })
    : value;
}

/** The item path of a list item: `<list>-<n>`. */
const _ITEM_PATH = /^(.*)-([0-9]+)$/;

function _isUnder(path: string, prefix: string): boolean {
  return path === prefix || path.startsWith(`${prefix}/`);
}

function _slashes(s: string): number {
  let n = 0;
  for (let i = 0; i < s.length; i++) if (s[i] === '/') n++;
  return n;
}

function _byDepth(a: string, b: string): number {
  const d = _slashes(a) - _slashes(b);
  return d !== 0 ? d : _cmp(a, b);
}

/** `path` carried through `renamed` by its longest renamed prefix. */
function _renamedPath(renamed: ReadonlyMap<string, string>, path: string): string {
  if (renamed.size === 0) return path;
  let best: string | null = null;
  for (const old of renamed.keys()) {
    if (_isUnder(path, old) && (best === null || old.length > best.length)) best = old;
  }
  return best === null ? path : `${renamed.get(best)}${path.substring(best.length)}`;
}

/**
 * `from` and `to`, two versions of one document, compared value by value
 * (`tom_specs_release_cycles.md` §RCY-MRK-RND):
 *
 * - **List items** are matched by their section id (stored, else the
 *   positional id their list's `@SectionIdPattern` gives them — the id the
 *   rendition and the YAML show), then an unmatched item by its path. An item
 *   of one version only is one change of kind `item`; the values under it are
 *   not listed again. A matched item whose id differs is `itemId`; a list
 *   whose matched items stand in another order is `order`.
 * - **Values** of the items both hold, and of every other section, are
 *   compared one by one: content values, form fields by name, headlines,
 *   `codeSpec`, `units`. An empty value is no value. Heading change ids are
 *   the record of a change, never a change.
 * - **Embedded values** (`model` given): both sides read as YAML and compared
 *   as data; a changed one carries its changes by entry
 *   ({@link SpecVersionChange.embedded}), entries matched by the member's item
 *   key.
 *
 * `view` reads each text before it is compared (default `release`); the
 * change keeps both texts as written. Without `model` items match by stored
 * id and path only, and embedded values compare as text. `schemas` is not
 * needed to compare; it is taken for the embedded definitions' schemas when
 * given.
 */
export function compareSpecVersions(
  from: SpecDocument,
  to: SpecDocument,
  options: {
    model?: SpecModel | null;
    view?: SpecCompareViewValue;
    schemas?: SpecSchemaResolver | null;
  } = {},
): SpecVersionComparison {
  const model = options.model ?? null;
  const view = options.view ?? SpecCompareView.RELEASE;
  const ids = new _ItemIds(model);

  // --- the items -------------------------------------------------------
  // later path → earlier path, and back, for the matched items whose path
  // differs; applied by the longest prefix (_renamedPath).
  const inverse = new Map<string, string>();
  const forward = new Map<string, string>();
  const oldOf = (p: string): string => _renamedPath(inverse, p);
  const newOf = (p: string): string => _renamedPath(forward, p);

  const kept = new Set<string>(); // earlier item paths matched
  const added: string[] = []; // later item paths
  const changes: SpecVersionChange[] = [];
  const underAdded = (p: string): boolean => added.some((a) => _isUnder(p, a));

  const lists = Array.from(to.listPaths).sort(_byDepth);
  for (const list of lists) {
    if (underAdded(list)) continue;
    const oldList = oldOf(list);
    const oldItems = from.listItems(oldList);
    const newItems = to.listItems(list);
    const byId = new Map<string, string>();
    for (let i = 0; i < oldItems.length; i++) {
      const id = ids.of(from, oldList, oldItems[i], i + 1);
      if (id !== null && !byId.has(id)) byId.set(id, oldItems[i]);
    }
    const match = new Map<string, string>();
    const claimed = new Set<string>();
    const claim = (o: string): boolean => {
      if (claimed.has(o)) return false;
      claimed.add(o);
      return true;
    };
    for (let i = 0; i < newItems.length; i++) {
      const id = ids.of(to, list, newItems[i], i + 1);
      const o = id === null ? undefined : byId.get(id);
      if (o !== undefined && claim(o)) match.set(newItems[i], o);
    }
    for (const item of newItems) {
      if (match.has(item)) continue;
      const o = oldOf(item);
      if (oldItems.includes(o) && claim(o)) match.set(item, o);
    }
    const common: string[] = [];
    for (let i = 0; i < newItems.length; i++) {
      const item = newItems[i];
      const o = match.get(item);
      if (o === undefined) {
        added.push(item);
        changes.push(
          new SpecVersionChange({
            kind: SpecVersionChangeKind.ADDED,
            what: SpecVersionValueKind.ITEM,
            path: item,
            section: item,
            sectionId: ids.of(to, list, item, i + 1),
          }),
        );
        continue;
      }
      kept.add(o);
      common.push(item);
      if (o !== item) {
        inverse.set(item, o);
        forward.set(o, item);
      }
      const oldId = ids.of(from, oldList, o, oldItems.indexOf(o) + 1);
      const newId = ids.of(to, list, item, i + 1);
      if (oldId !== newId) {
        changes.push(
          new SpecVersionChange({
            kind: SpecVersionChangeKind.CHANGED,
            what: SpecVersionValueKind.ITEM_ID,
            path: item,
            fromPath: o,
            section: item,
            sectionId: newId,
            oldValue: oldId,
            newValue: newId,
          }),
        );
      }
    }
    // The order of the items both versions hold.
    const oldOrder = oldItems.filter((o) => claimed.has(o));
    const newOrder = common.map((n) => match.get(n) as string);
    if (oldOrder.join('\u0000') !== newOrder.join('\u0000')) {
      changes.push(
        new SpecVersionChange({
          kind: SpecVersionChangeKind.CHANGED,
          what: SpecVersionValueKind.ORDER,
          path: list,
          fromPath: oldList,
          section: list,
          oldValue: oldOrder
            .map((o) => ids.of(from, oldList, o, oldItems.indexOf(o) + 1) ?? o)
            .join(','),
          newValue: common.map((n) => ids.of(to, list, n, newItems.indexOf(n) + 1) ?? n).join(','),
        }),
      );
    }
  }

  // Whether every item an earlier path lies under is kept.
  const oldItemsAll = new Set<string>();
  for (const l of from.listPaths) for (const i of from.listItems(l)) oldItemsAll.add(i);
  const liveOld = (old: string): boolean => {
    let prefix = '';
    for (const s of old.split('/')) {
      prefix = prefix === '' ? s : `${prefix}/${s}`;
      if (oldItemsAll.has(prefix) && !kept.has(prefix)) return false;
    }
    return true;
  };

  // The removed items: the outermost of each removed subtree.
  const removedItems: string[] = [];
  for (const list of Array.from(from.listPaths).sort(_byDepth)) {
    if (!liveOld(list)) continue;
    const items = from.listItems(list);
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (kept.has(item)) continue;
      if (removedItems.some((r) => _isUnder(item, r))) continue;
      removedItems.push(item);
      changes.push(
        new SpecVersionChange({
          kind: SpecVersionChangeKind.REMOVED,
          what: SpecVersionValueKind.ITEM,
          path: item,
          fromPath: item,
          section: item,
          sectionId: ids.of(from, list, item, i + 1),
        }),
      );
    }
  }

  // --- the values --------------------------------------------------------
  const reflection = model === null ? null : new SpecReflection(model);
  const markdown = (p: string, field: string | null): boolean =>
    reflection !== null && specValueIsMarkdown(reflection, p, field);
  const embeddedDefs = new Map<string, SpecEmbeddedContent | null>();
  const embeddedAt = (p: string): SpecEmbeddedContent | null => {
    if (model === null) return null;
    if (!embeddedDefs.has(p)) embeddedDefs.set(p, specEmbeddedContentAt(model, p));
    return embeddedDefs.get(p) ?? null;
  };

  const value = (
    what: SpecVersionValueKindValue,
    p: string,
    field: string | null,
    a: string | null, // later
    b: string | null, // earlier
    old: string,
  ): void => {
    const na = a ?? '';
    const nb = b ?? '';
    const textual =
      what === SpecVersionValueKind.CONTENT ||
      what === SpecVersionValueKind.FORM_FIELD ||
      what === SpecVersionValueKind.HEADLINE;
    const va = textual ? specCompareViewText(na, view) : na;
    const vb = textual ? specCompareViewText(nb, view) : nb;
    const def = what === SpecVersionValueKind.CONTENT ? embeddedAt(p) : null;
    let embedded: SpecEmbeddedChange[] | null = null;
    if (def !== null && va.length > 0 && vb.length > 0) {
      const pa = _readEmbedded(va);
      const pb = _readEmbedded(vb);
      if (pa !== null && pb !== null) {
        embedded = diffEmbeddedValues(pb.value, pa.value, { itemKey: def.itemKey });
        if (embedded.length === 0) return;
      }
    }
    if (embedded === null && va === vb) return;
    // A Markdown value that differs only in form is no change (SOM §11.3,
    // *Markdown inside a value*): a normalization is never an edit.
    if (
      embedded === null &&
      what !== SpecVersionValueKind.HEADLINE &&
      textual &&
      markdown(p, field) &&
      specNormalizeValueMarkdown(va) === specNormalizeValueMarkdown(vb)
    ) {
      return;
    }
    const kind =
      nb.length === 0
        ? SpecVersionChangeKind.ADDED
        : na.length === 0
          ? SpecVersionChangeKind.REMOVED
          : SpecVersionChangeKind.CHANGED;
    const at = kind === SpecVersionChangeKind.REMOVED ? old : p;
    changes.push(
      new SpecVersionChange({
        kind,
        what,
        path: at,
        fromPath: kind === SpecVersionChangeKind.ADDED ? null : old,
        field,
        section:
          what === SpecVersionValueKind.CONTENT || what === SpecVersionValueKind.FORM_FIELD
            ? specChangeSectionOf(at)
            : at,
        oldValue: nb.length === 0 ? null : nb,
        newValue: na.length === 0 ? null : na,
        embedded,
      }),
    );
  };

  const store = (
    what: SpecVersionValueKindValue,
    newPaths: Iterable<string>,
    oldPaths: Iterable<string>,
    field: string | null,
    read: (d: SpecDocument, p: string) => string | null,
  ): void => {
    const seen = new Set<string>();
    for (const p of Array.from(newPaths).sort(_cmp)) {
      if (underAdded(p)) continue;
      const o = oldOf(p);
      seen.add(o);
      value(what, p, field, read(to, p), read(from, o), o);
    }
    for (const o of Array.from(oldPaths).sort(_cmp)) {
      if (seen.has(o) || !liveOld(o)) continue;
      const p = newOf(o);
      if ((read(to, p) ?? '').length > 0) continue;
      value(what, p, field, null, read(from, o), o);
    }
  };

  store(SpecVersionValueKind.CONTENT, to.contentPaths, from.contentPaths, null, (d, p) =>
    d.content(p),
  );
  // Form fields: every field of every form path either version holds.
  const formPaths = new Set<string>(to.formPaths);
  for (const o of from.formPaths) {
    if (liveOld(o)) formPaths.add(newOf(o));
  }
  const formFields: Array<[string, string]> = [];
  for (const p of formPaths) {
    if (underAdded(p)) continue;
    const names = new Set<string>([...to.formFieldNames(p), ...from.formFieldNames(oldOf(p))]);
    for (const f of names) formFields.push([p, f]);
  }
  formFields.sort((x, y) => {
    const c = _cmp(x[0], y[0]);
    return c !== 0 ? c : _cmp(x[1], y[1]);
  });
  for (const [p, f] of formFields) {
    const o = oldOf(p);
    value(SpecVersionValueKind.FORM_FIELD, p, f, to.formField(p, f), from.formField(o, f), o);
  }
  store(
    SpecVersionValueKind.HEADLINE,
    to.headlinePaths,
    from.headlinePaths,
    K_SPEC_HEADLINE_FIELD,
    (d, p) => d.headline(p),
  );
  store(SpecVersionValueKind.CODE_SPEC, to.codeSpecPaths, from.codeSpecPaths, '@codeSpec', (d, p) =>
    d.codeSpec(p),
  );
  store(SpecVersionValueKind.UNITS, to.unitsPaths, from.unitsPaths, '@units', (d, p) =>
    d.units(p),
  );

  // A stable sort, as Dart's List.sort on these keys (ties keep insertion
  // order; no two changes tie on all three keys).
  changes.sort((x, y) => {
    let c = _cmp(x.path, y.path);
    if (c !== 0) return c;
    c = _WHAT_ORDER.indexOf(x.what) - _WHAT_ORDER.indexOf(y.what);
    if (c !== 0) return c;
    return _cmp(x.field ?? '', y.field ?? '');
  });
  const renamed = new Map<string, string>();
  for (const k of Array.from(forward.keys()).sort(_cmp)) renamed.set(k, forward.get(k) as string);
  return new SpecVersionComparison(Object.freeze(changes.slice()), renamed);
}

function _isMap(v: unknown): v is Map<string, unknown> {
  return v instanceof Map;
}

/**
 * Two embedded values (the JSON data model) compared as data: with
 * `itemKey`, two lists whose entries are matched by that key — an entry of
 * one version only is added or removed whole, a matched entry compared place
 * by place — else the two values compared place by place from the top. A
 * place is a mapping's key (keys of the later version first, in its order,
 * then those of the earlier only); a list that is no keyed list is compared
 * whole, as a scalar is. Entries come in the later version's order, then the
 * removed ones in the earlier version's; an entry without the key (or
 * repeating one) is matched by its position among those.
 */
export function diffEmbeddedValues(
  from: unknown,
  to: unknown,
  options: { itemKey?: string | null } = {},
): SpecEmbeddedChange[] {
  const itemKey = options.itemKey ?? null;
  const out: SpecEmbeddedChange[] = [];
  if (itemKey !== null && Array.isArray(from) && Array.isArray(to)) {
    const keyOf = (e: unknown): string | null =>
      _isMap(e) && e.has(itemKey) ? _keyText(e.get(itemKey)) : null;
    const oldByKey = new Map<string, number>();
    const oldKeyless: number[] = [];
    for (let i = 0; i < from.length; i++) {
      const k = keyOf(from[i]);
      if (k === null || oldByKey.has(k)) {
        oldKeyless.push(i);
      } else {
        oldByKey.set(k, i);
      }
    }
    const matched = new Set<number>();
    let keyless = 0;
    const newSeen = new Set<string>();
    for (const e of to) {
      let k = keyOf(e);
      let o: number | null;
      if (k !== null && !newSeen.has(k)) {
        newSeen.add(k);
        o = oldByKey.get(k) ?? null;
      } else {
        k = null;
        o = keyless < oldKeyless.length ? oldKeyless[keyless] : null;
        keyless++;
      }
      if (o === null) {
        out.push(
          new SpecEmbeddedChange({
            kind: SpecVersionChangeKind.ADDED,
            key: k,
            pointer: '',
            newValue: e,
          }),
        );
        continue;
      }
      matched.add(o);
      _diffPlace(from[o], e, '', k, out);
    }
    for (let i = 0; i < from.length; i++) {
      if (matched.has(i)) continue;
      out.push(
        new SpecEmbeddedChange({
          kind: SpecVersionChangeKind.REMOVED,
          key: keyOf(from[i]),
          pointer: '',
          oldValue: from[i],
        }),
      );
    }
    return out;
  }
  _diffPlace(from, to, '', null, out);
  return out;
}

function _diffPlace(
  from: unknown,
  to: unknown,
  pointer: string,
  key: string | null,
  out: SpecEmbeddedChange[],
): void {
  if (_isMap(from) && _isMap(to)) {
    for (const k of to.keys()) {
      const p = `${pointer}/${_escapePointer(`${k}`)}`;
      if (!from.has(k)) {
        out.push(
          new SpecEmbeddedChange({
            kind: SpecVersionChangeKind.ADDED,
            key,
            pointer: p,
            newValue: to.get(k),
          }),
        );
      } else {
        _diffPlace(from.get(k), to.get(k), p, key, out);
      }
    }
    for (const k of from.keys()) {
      if (to.has(k)) continue;
      out.push(
        new SpecEmbeddedChange({
          kind: SpecVersionChangeKind.REMOVED,
          key,
          pointer: `${pointer}/${_escapePointer(`${k}`)}`,
          oldValue: from.get(k),
        }),
      );
    }
    return;
  }
  if (!embeddedValuesEqual(from, to)) {
    out.push(
      new SpecEmbeddedChange({
        kind: SpecVersionChangeKind.CHANGED,
        key,
        pointer,
        oldValue: from,
        newValue: to,
      }),
    );
  }
}

/**
 * JSON equality of two embedded values: numbers by value, lists item by item,
 * mappings by key set and value (key order ignored).
 */
export function embeddedValuesEqual(a: unknown, b: unknown): boolean {
  if (isJsonNumber(a) && isJsonNumber(b)) {
    if (typeof a === 'bigint' && typeof b === 'bigint') return a === b;
    return jsonNumberValue(a) === jsonNumberValue(b);
  }
  if (Array.isArray(a) && Array.isArray(b)) {
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) {
      if (!embeddedValuesEqual(a[i], b[i])) return false;
    }
    return true;
  }
  if (_isMap(a) && _isMap(b)) {
    if (a.size !== b.size) return false;
    for (const [k, v] of a) {
      if (!b.has(k) || !embeddedValuesEqual(v, b.get(k))) return false;
    }
    return true;
  }
  if (a === undefined) a = null;
  if (b === undefined) b = null;
  return a === b;
}

/**
 * The text of an item-key value: a string as it is, any other scalar as Dart's
 * `'$v'` writes it (a whole float `1.0`).
 */
function _keyText(v: unknown): string {
  if (typeof v === 'string') return v;
  if (v instanceof YamlFloat) return formatYamlFloat(v.value);
  if (v === undefined || v === null) return 'null';
  return String(v);
}

function _escapePointer(key: string): string {
  return key.replace(/~/g, '~0').replace(/\//g, '~1');
}

/** The embedded text `text` read, or null when it is rendition text or does not read. */
function _readEmbedded(text: string): { value: unknown } | null {
  if (isEmbeddedRenditionText(text)) return null;
  const parsed = parseEmbeddedYaml(text);
  return parsed.ok ? { value: parsed.value } : null;
}

/**
 * The section id of the list item `itemPath` of `doc` (a document of
 * `model`): its stored id, else the one its list's pattern gives its
 * position; null when the path names no list item of the model.
 */
export function specListItemSectionId(
  model: SpecModel,
  doc: SpecDocument,
  itemPath: string,
): string | null {
  const m = /^(.*)-([0-9]+)$/.exec(itemPath);
  if (m === null) return null;
  return new _ItemIds(model).of(doc, m[1], itemPath, parseInt(m[2], 10));
}

/**
 * The section ids of list items: stored, else the positional id the list's
 * `@SectionIdPattern` gives (as the rendition writes it), else the path.
 */
class _ItemIds {
  private readonly refl: SpecReflection | null;
  private readonly _trees = new Map<string, SomMetaTree>();
  private readonly _nodes = new Map<string, SomMetaNode | null>();

  constructor(private readonly model: SpecModel | null) {
    this.refl = model === null ? null : new SpecReflection(model);
  }

  of(doc: SpecDocument, list: string, item: string, position: number): string | null {
    const stored = doc.itemSectionId(item);
    if (stored !== null) return stored;
    const node = this._node(list);
    if (node === null) return null;
    return effectiveListItemSectionId(
      null,
      node.sectionIdPattern ?? node.elementNode?.sectionIdPattern ?? null,
      position,
      node.memberName ?? node.segment,
    );
  }

  private _node(list: string): SomMetaNode | null {
    if (this._nodes.has(list)) return this._nodes.get(list) ?? null;
    let node: SomMetaNode | null = null;
    const m = this.model;
    if (m !== null) {
      const root = this.refl!.rootForSegment(list.split('/')[0]);
      if (root !== null) {
        let tree = this._trees.get(root.type);
        if (tree === undefined) {
          tree = buildSomMetaTree(m, root.type);
          this._trees.set(root.type, tree);
        }
        // The list path with its items' sequence numbers kept: byPath reads
        // a `-<n>` segment as an item of its list.
        node = tree.byPath(list);
      }
    }
    this._nodes.set(list, node);
    return node;
  }
}

/** The list an item path `<list>-<n>` belongs to, or null. */
export function specListOfItem(itemPath: string): string | null {
  const m = _ITEM_PATH.exec(itemPath);
  return m === null ? null : m[1];
}
