/**
 * The three-way merge of two versions of a specification document against
 * their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK, a take-in and a
 * merge of lines): {@link mergeThreeWay}. A port of
 * `tom_som_dart_runtime/lib/src/release/spec_three_way_merge.dart`.
 *
 * It works on the team review merge's engine pieces (`spec_review_merge.ts`)
 * — paths canonical by section id, the homes of blocks, text and typed
 * values, items copied whole and compared whole, moves found by the longest
 * common subsequence and the conflict block of SOM §11.9.8 — where the review
 * merge writes each copy's change as an attributed mark, the three-way merge
 * takes a change as written: it merges specifications, not reviews.
 */

import { SpecDocument } from '../spec_document';
import {
  SpecEmbeddedContent,
  embeddedCanonicalText,
  isEmbeddedRenditionText,
  parseEmbeddedYaml,
  specEmbeddedContentAt,
  writeEmbeddedYaml,
} from '../spec_embedded';
import { jsonText } from '../spec_json_schema';
import { SpecFieldKind, SpecModel } from '../spec_model';
import { specParentPath } from '../spec_paths';
import { SpecReflection } from '../spec_reflection';
import { formatConflictBlock, reviewPieces } from '../spec_review_annotations';
import {
  _CanonicalPaths,
  _blockHome,
  _classField,
  _copyDocument,
  _copyItem,
  _isText,
  _itemSignature,
  _moved,
  _rootOf,
  _under,
} from '../spec_review_merge';

/** The options of {@link mergeThreeWay}. */
export interface SpecThreeWayOptions {
  /** The model both sides are read with. */
  model: SpecModel;
  /** The name the conflict blocks give our side (a member id: lowercase letters, digits and `_`). Default `ours`. */
  oursLabel?: string;
  /** The name the conflict blocks give their side. Default `theirs`. */
  theirsLabel?: string;
  /**
   * Only their changes at or below this document path (of ours) are taken;
   * everywhere else ours stands. Null (the default): the whole document.
   */
  path?: string | null;
  /**
   * How a text is read when the three are compared (a release's change marks
   * accepted, for a take-in); the values are written as each side holds them.
   * Null (the default): as written.
   */
  view?: ((text: string) => string) | null;
  /**
   * What a value both sides changed differently keeps beside its block: the
   * base's (false, the default) or ours (true: a take-in keeps the release's
   * own change, marks and all).
   */
  conflictKeepsOurs?: boolean;
  /**
   * Whether heading change ids are merged as sets (true, the default); false
   * keeps ours (a take-in writes its own, qualified).
   */
  mergeChangeIds?: boolean;
}

/** One conflict of a three-way merge, written as the conflict block {@link id}. */
export class SpecThreeWayConflict {
  /** The block's id, `X-<n>`. */
  readonly id: string;
  /** The block's topic: `Conflicting changes`, `Value changed`, `Item removed`, `Item moved` or `Headline changed`. */
  readonly topic: string;
  /** The value's path (a structural conflict: the item's). */
  readonly path: string;
  /** The form field, `codeSpec` or `units`, or null. */
  readonly field: string | null;
  /** The unit's index among the value's paragraphs; null for a whole value. */
  readonly paragraph: number | null;
  /** The base's text, as the block names it. */
  readonly base: string;
  /** Our text. */
  readonly ours: string;
  /** Their text. */
  readonly theirs: string;

  constructor(init: {
    id: string;
    topic: string;
    path: string;
    field?: string | null;
    paragraph?: number | null;
    base: string;
    ours: string;
    theirs: string;
  }) {
    this.id = init.id;
    this.topic = init.topic;
    this.path = init.path;
    this.field = init.field ?? null;
    this.paragraph = init.paragraph ?? null;
    this.base = init.base;
    this.ours = init.ours;
    this.theirs = init.theirs;
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      id: this.id,
      topic: this.topic,
      path: this.path,
      field: this.field,
      paragraph: this.paragraph,
      base: this.base,
      ours: this.ours,
      theirs: this.theirs,
    };
  }
}

/**
 * A value or item a three-way merge took: from which side (`ours`, `theirs`,
 * or `both` alike) and how (`added`, `removed`, `changed`, `moved`).
 */
export class SpecThreeWayChange {
  constructor(
    /** Its path in the merged document (a removed item: in the base). */
    readonly path: string,
    /** The form field, `headline`, `codeSpec`, `units` or `changes`, or null for a content value or an item. */
    readonly field: string | null,
    /** `ours`, `theirs` or `both`. */
    readonly from: string,
    /** `added`, `removed`, `changed` or `moved`. */
    readonly kind: string,
  ) {}

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { path: this.path, field: this.field, from: this.from, kind: this.kind };
  }
}

/** What {@link mergeThreeWay} did. */
export class SpecThreeWayReport {
  /** The values changed on one side, or alike on both, and taken. */
  readonly merged: SpecThreeWayChange[] = [];
  /** The conflicts, in the order their blocks were written. */
  readonly conflicts: SpecThreeWayConflict[] = [];
  /** The items added (and taken). */
  readonly added: SpecThreeWayChange[] = [];
  /** The items removed (and taken). */
  readonly removed: SpecThreeWayChange[] = [];
  /** The items moved (and taken). */
  readonly moved: SpecThreeWayChange[] = [];
  /**
   * Their items taken under a new id: both sides added an item to one list
   * under the same id, with different content (ids numbered per list on two
   * lines collide), so theirs is added beside ours, not merged into it.
   */
  readonly renamed: SpecThreeWayRename[] = [];

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      merged: this.merged.map((x) => x.toJson()),
      conflicts: this.conflicts.map((x) => x.toJson()),
      added: this.added.map((x) => x.toJson()),
      removed: this.removed.map((x) => x.toJson()),
      moved: this.moved.map((x) => x.toJson()),
      ...(this.renamed.length > 0 ? { renamed: this.renamed.map((x) => x.toJson()) } : {}),
    };
  }
}

/** Their item taken under a new id ({@link SpecThreeWayReport.renamed}). */
export class SpecThreeWayRename {
  constructor(
    /** The id both sides gave their (different) items. */
    readonly from: string,
    /** The id their item has in the merged document. */
    readonly to: string,
    /** Its path in the merged document. */
    readonly path: string,
  ) {}

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return { from: this.from, to: this.to, path: this.path };
  }
}

/** What {@link mergeThreeWay} answers. */
export class SpecThreeWayResult {
  constructor(
    /** The merged document: ours with their changes taken and the conflicts written as blocks. */
    readonly merged: SpecDocument,
    /** What the merge did. */
    readonly report: SpecThreeWayReport,
  ) {}

  /** Whether the merge left no conflict. */
  get clean(): boolean {
    return this.report.conflicts.length === 0;
  }
}

/**
 * Merges two versions of one document, `ours` and `theirs`, against their
 * common `base` (`tom_specs_release_cycles.md` §RCY-PAR-TAK), per section and per
 * value — never as one text. None of the three is written; the result is ours
 * with their changes taken:
 *
 * - **Structure.** List items are matched by section id. An item added on one
 *   side is taken; added on both with different content, its values are
 *   merged against nothing (each difference a conflict). An item removed on
 *   one side and unchanged on the other is removed; removed on one side and
 *   changed on the other is kept, with an `Item removed` block naming both.
 *   An item moved on one side — within its list, or to another list, keeping
 *   its id — is moved; moved differently on both, it stays where ours put it,
 *   with an `Item moved` block; moved and changed, both are applied.
 * - **Values.** A value changed on one side is taken from it; changed alike on
 *   both, taken once; changed differently, the base value stays, followed by a
 *   conflict block: a content value paragraph by paragraph (whole when the
 *   paragraph counts differ), a form field (by name) or a typed value at its
 *   home with `Value changed`, a headline with `Headline changed`. A value one
 *   side holds only because its model version differs is added or removed
 *   like any other: both are read with the current runtime.
 * - **Embedded values** (SOM §11.3) are merged as data: a keyed list's entries
 *   by the section type's item key, a mapping's entries by key; a place
 *   changed differently on both sides keeps the base's, and one block at the
 *   nearest ancestor's content, naming the value, offers the three whole
 *   values (the YAML itself holds no block).
 * - **Marks** stay as each side wrote them; heading change ids are merged as
 *   sets.
 *
 * Conflict blocks are numbered after the highest `X-<n>` of ours and are
 * decided and applied as a review round's are.
 */
export function mergeThreeWay(
  base: SpecDocument,
  ours: SpecDocument,
  theirs: SpecDocument,
  options: SpecThreeWayOptions,
): SpecThreeWayResult {
  return new _ThreeWay(base, ours, theirs, options).run();
}

/**
 * `merged` (a document assembled from `fragments`, each holding part of it)
 * cut back into its fragments: every value goes to the fragment that holds
 * it, or its nearest ancestor, in `fragments` — by section id, so an item a
 * merge added or moved goes with its list — and to the first fragment when
 * none does. `model` resolves the paths.
 */
export function splitIntoFragments(
  model: SpecModel,
  merged: SpecDocument,
  fragments: ReadonlyMap<string, SpecDocument>,
): Map<string, SpecDocument> {
  const refl = new SpecReflection(model);
  const names = Array.from(fragments.keys());
  const owner = new Map<string, string>();
  for (const [name, doc] of fragments) {
    const canon = new _CanonicalPaths(doc, refl);
    for (const p of _allPaths(doc)) {
      const c = canon.of(p);
      if (!owner.has(c)) owner.set(c, name);
    }
  }
  const canon = new _CanonicalPaths(merged, refl);
  const ownerOf = (path: string): string => {
    const segs = canon.of(path).split('/');
    for (let k = segs.length; k > 0; k--) {
      const o = owner.get(segs.slice(0, k).join('/'));
      if (o !== undefined) return o;
    }
    return names[0];
  };

  const json = merged.toJson() as Record<string, unknown>;
  const out = new Map<string, Record<string, unknown>>();
  for (const n of names) out.set(n, { version: json.version });
  const store = (name: string, key: string): Record<string, unknown> => {
    const o = out.get(name) as Record<string, unknown>;
    if (o[key] === undefined || o[key] === null) o[key] = {};
    return o[key] as Record<string, unknown>;
  };
  for (const [key, entries] of Object.entries(json)) {
    if (!_isObject(entries)) continue;
    for (const [p, value] of Object.entries(entries)) {
      if (key === 'forms' && _isObject(value)) {
        for (const [f, v] of Object.entries(value)) {
          const fragment = owner.get(`${canon.of(p)}\u0000${f}`) ?? ownerOf(p);
          const s = store(fragment, key);
          if (s[p] === undefined || s[p] === null) s[p] = {};
          (s[p] as Record<string, unknown>)[f] = v;
        }
      } else {
        store(ownerOf(p), key)[p] = value;
      }
    }
  }
  const result = new Map<string, SpecDocument>();
  for (const n of names) {
    const d = new SpecDocument();
    d.loadJson(out.get(n));
    result.set(n, d);
  }
  return result;
}

function _isObject(v: unknown): v is Record<string, unknown> {
  return typeof v === 'object' && v !== null && !Array.isArray(v) && !(v instanceof Map);
}

/** Every path a document holds a value or a list at. */
function _allPaths(d: SpecDocument): Set<string> {
  const out = new Set<string>([
    ...d.contentPaths,
    ...d.formPaths,
    ...d.headlinePaths,
    ...d.codeSpecPaths,
    ...d.unitsPaths,
    ...d.changesPaths,
  ]);
  for (const l of d.listPaths) {
    out.add(l);
    for (const i of d.listItems(l)) out.add(i);
  }
  return out;
}

/** Whether `path` lies at or under any of `items`. */
export function _underAny(path: string, items: Iterable<string>): boolean {
  for (const a of items) if (_under(path, a)) return true;
  return false;
}

/**
 * One document of a three-way merge, with its paths canonical and an item's
 * identity: its section id when the base holds it once, so an item moved to
 * another list is still the same item.
 */
export class _Side {
  readonly canon: _CanonicalPaths;
  /** Section id → canonical item path, for ids the document holds once. */
  readonly byId = new Map<string, string>();

  constructor(
    readonly doc: SpecDocument,
    refl: SpecReflection,
  ) {
    this.canon = new _CanonicalPaths(doc, refl);
    const seen = new Map<string, number>();
    for (const l of doc.listPaths) {
      for (const item of doc.listItems(l)) {
        const id = this.canon.idOf(item);
        seen.set(id, (seen.get(id) ?? 0) + 1);
        this.byId.set(id, this.canon.of(item));
      }
    }
    for (const id of Array.from(this.byId.keys())) {
      if ((seen.get(id) as number) > 1) this.byId.delete(id);
    }
  }

  /** The canonical item paths of the list at canonical `list`, in order; null when the document lacks the list's parent. */
  items(list: string): string[] | null {
    const p = this.canon.pathOf(list);
    if (p === null) return null;
    return this.doc.listItems(p).map((i) => this.canon.of(i));
  }
}

/** The section id of a canonical item path (`<list>#<id>`). */
function _idOfCanonical(item: string): string {
  return item.substring(item.lastIndexOf('#') + 1);
}

/** The canonical list of a canonical item path. */
function _listOfCanonical(item: string): string {
  return item.substring(0, item.lastIndexOf('#'));
}

/** The number of `#`-separated parts of a canonical path (its item depth + 1). */
function _depth(x: string): number {
  return x.split('#').length;
}

class _ThreeWay {
  readonly refl: SpecReflection;
  readonly merged: SpecDocument;
  readonly b: _Side;
  readonly us: _Side;
  readonly th: _Side;
  readonly report = new SpecThreeWayReport();
  /** The last conflict id written; read from ours at the first conflict. */
  private _nextConflict: number | null = null;
  /** Blocks to append to a content value, by its path, in order. */
  readonly appends = new Map<string, string[]>();
  /**
   * Items both sides added under one id with different content (canonical):
   * theirs is added under a new id, so its values do not merge into ours.
   */
  readonly colliding = new Set<string>();
  /**
   * Their ids given a new one, old → new, and the merged paths of the items
   * taken from them, whose references to those ids follow.
   */
  readonly renames = new Map<string, string>();
  readonly fromTheirs: string[] = [];
  private _scopeRead = false;
  private _scopeValue: string | null = null;
  private readonly oursLabel: string;
  private readonly theirsLabel: string;

  /**
   * Base items (identities) one side removed while the other changed or
   * moved them: kept, with an `Item removed` block; their values are not
   * merged again.
   */
  readonly keptRemovedByUs = new Set<string>();
  readonly keptRemovedByThem = new Set<string>();

  constructor(
    base: SpecDocument,
    ours: SpecDocument,
    theirs: SpecDocument,
    readonly o: SpecThreeWayOptions,
  ) {
    this.refl = new SpecReflection(o.model);
    this.merged = _copyDocument(ours);
    this.oursLabel = o.oursLabel ?? 'ours';
    this.theirsLabel = o.theirsLabel ?? 'theirs';
    this.b = new _Side(base, this.refl);
    this.us = new _Side(ours, this.refl);
    this.th = new _Side(theirs, this.refl);
  }

  /**
   * The canonical form of `path` in `side`: an item the base holds once is
   * named by the base's canonical path wherever the side holds it.
   */
  identity(side: _Side, path: string): string {
    const c = side.canon.of(path);
    const hashes = Array.from(c.matchAll(/#([^/]+)/g));
    for (const m of hashes.reverse()) {
      const id = m[1];
      const there = this.b.byId.get(id);
      const own = side.byId.get(id);
      if (there === undefined || own === undefined) continue;
      const end = (m.index as number) + m[0].length;
      if (c.substring(0, end) !== own) continue;
      return `${there}${c.substring(end)}`;
    }
    return c;
  }

  private get _scope(): string | null {
    if (!this._scopeRead) {
      this._scopeValue =
        this.o.path === null || this.o.path === undefined ? null : this.identity(this.us, this.o.path);
      this._scopeRead = true;
    }
    return this._scopeValue;
  }

  /** Whether their change at canonical `node` is taken (`path` option). */
  inScope(node: string): boolean {
    const s = this._scope;
    return s === null || _under(node, s) || _under(s, node);
  }

  /** The merged document's path for an identity, or null when the merged document lacks one of its items. */
  mergedPath(node: string): string | null {
    const mergedSide = new _Side(this.merged, this.refl);
    const segs = node.split('/');
    for (let k = segs.length; k > 0; k--) {
      const m = /#([^/#]+)$/.exec(segs[k - 1]);
      if (m === null) continue;
      const prefix = segs.slice(0, k).join('/');
      const here = mergedSide.byId.get(m[1]);
      const item = mergedSide.canon.pathOf(here ?? prefix);
      if (item === null) continue;
      const rest = segs.slice(k).join('/');
      // An item below the one found that the merged document lacks: none.
      if (rest.includes('#')) return null;
      return rest.length === 0 ? item : `${item}/${rest}`;
    }
    return node.includes('#') ? null : node;
  }

  conflict(c: {
    topic: string;
    text: string;
    base: string;
    ours: string;
    theirs: string;
    path: string;
    field?: string | null;
    paragraph?: number | null;
  }): string {
    if (this._nextConflict === null) this._nextConflict = _highestConflictId(this.merged);
    const id = `X-${++this._nextConflict}`;
    this.report.conflicts.push(
      new SpecThreeWayConflict({
        id,
        topic: c.topic,
        path: c.path,
        field: c.field ?? null,
        paragraph: c.paragraph ?? null,
        base: c.base,
        ours: c.ours,
        theirs: c.theirs,
      }),
    );
    return formatConflictBlock({
      id,
      topic: c.topic,
      text: c.text,
      base: c.base,
      alternatives: [
        { letter: 'a', members: [this.oursLabel], text: c.ours },
        { letter: 'b', members: [this.theirsLabel], text: c.theirs },
      ],
    }).join('\n');
  }

  append(home: string, block: string): void {
    let l = this.appends.get(home);
    if (l === undefined) {
      l = [];
      this.appends.set(home, l);
    }
    l.push(block);
  }

  /** Where a block about the node at merged `path` goes. */
  homeOf(path: string): string {
    return _blockHome(this.merged, this.refl, path, true) ?? this._rootContent();
  }

  /**
   * Where a block about the value at merged `path` goes when the value cannot
   * hold it (a typed leaf, an embedded value): the content of the nearest
   * ancestor of the value's own section.
   */
  outsideOf(path: string): string {
    return _blockHome(this.merged, this.refl, specParentPath(path), false) ?? this._rootContent();
  }

  private _rootContent(): string {
    const root = _rootOf(this.merged, this.refl) as string;
    const cls = this.refl.classNamed(this.refl.rootForSegment(root)?.type);
    const content = _classField(cls, 'content', SpecFieldKind.CONTENT);
    return `${root}/${content === null ? 'content' : this.refl.fieldSegment(content)}`;
  }

  run(): SpecThreeWayResult {
    this.structure();
    this.values();
    this.applyRenames();
    for (const [path, blocks] of this.appends) {
      const value = this.merged.content(path) ?? '';
      this.merged.setContent(path, [...(value.length > 0 ? [value] : []), ...blocks].join('\n\n'));
    }
    return new SpecThreeWayResult(this.merged, this.report);
  }

  // -------------------------------------------------------------------------
  // Structure: items added, removed and moved.
  // -------------------------------------------------------------------------

  /** Where `side` holds base item `item` (a base canonical path): its canonical item path there, or null when it removed it. */
  whereIn(side: _Side, item: string): string | null {
    const id = _idOfCanonical(item);
    if (this.b.byId.get(id) === item) return side.byId.get(id) ?? null;
    return side.canon.pathOf(item) === null ? null : item;
  }

  /** The identity of the list `side` holds its item `at` (canonical) in. */
  listIdentity(side: _Side, at: string): string {
    return this.identity(side, side.canon.pathOf(_listOfCanonical(at)) as string);
  }

  structure(): void {
    const b = this.b;
    const us = this.us;
    const th = this.th;
    const baseItems: string[] = [];
    for (const l of b.doc.listPaths) {
      for (const i of b.doc.listItems(l)) baseItems.push(b.canon.of(i));
    }
    baseItems.sort((x, y) => _depth(x) - _depth(y));
    const gone = new Set<string>();
    for (const item of baseItems) {
      if (_underAny(item, gone)) continue;
      const baseList = _listOfCanonical(item);
      const inOurs = this.whereIn(us, item);
      const inTheirs = this.inScope(item) ? this.whereIn(th, item) : inOurs;
      const theirSide = this.inScope(item) ? th : us;
      const baseSig = _itemSignature(b.doc, b.canon.pathOf(item) as string);
      const changed = (s: _Side, at: string | null): boolean =>
        at !== null && _itemSignature(s.doc, s.canon.pathOf(at) as string) !== baseSig;
      const listO = inOurs === null ? null : this.listIdentity(us, inOurs);
      const listT = inTheirs === null ? null : this.listIdentity(theirSide, inTheirs);
      const basePath = b.canon.pathOf(item) as string;
      if (inOurs === null && inTheirs === null) {
        this.report.removed.push(new SpecThreeWayChange(basePath, null, 'both', 'removed'));
        gone.add(item);
      } else if (inTheirs === null) {
        const at = this.mergedPath(item) as string;
        if (changed(us, inOurs) || listO !== baseList) {
          this.keptRemovedByThem.add(item);
          this.append(
            this.homeOf(at),
            this.conflict({
              topic: 'Item removed',
              text: at,
              base: 'kept',
              ours: listO !== baseList ? 'moved' : 'changed',
              theirs: 'removed',
              path: at,
            }),
          );
        } else {
          this.merged.removeListItem(at);
          this.report.removed.push(new SpecThreeWayChange(basePath, null, 'theirs', 'removed'));
          gone.add(item);
        }
      } else if (inOurs === null) {
        if (changed(th, inTheirs) || listT !== baseList) {
          const added = this.insertFromTheirs(inTheirs, th.doc);
          if (added !== null) {
            this.keptRemovedByUs.add(item);
            this.append(
              this.homeOf(added),
              this.conflict({
                topic: 'Item removed',
                text: added,
                base: 'kept',
                ours: 'removed',
                theirs: listT !== baseList ? 'moved' : 'changed',
                path: added,
              }),
            );
          }
        } else {
          this.report.removed.push(new SpecThreeWayChange(basePath, null, 'ours', 'removed'));
          gone.add(item);
        }
      } else if (listO !== listT) {
        // Moved to another list on one side, or to different ones.
        if (listO === baseList) {
          this.moveToList(item, inTheirs);
        } else if (listT !== baseList) {
          const at = this.mergedPath(item) as string;
          this.append(
            this.homeOf(at),
            this.conflict({
              topic: 'Item moved',
              text: at,
              base: `in ${baseList}`,
              ours: `moved to ${listO}`,
              theirs: `moved to ${listT}`,
              path: at,
            }),
          );
        } else {
          this.report.moved.push(new SpecThreeWayChange(this.mergedPath(item) as string, null, 'ours', 'moved'));
        }
      } else if (listO !== baseList) {
        this.report.moved.push(new SpecThreeWayChange(this.mergedPath(item) as string, null, 'both', 'moved'));
      }
    }

    // Items added; order within each base list.
    const lists = Array.from(new Set(Array.from(th.doc.listPaths, (l) => th.canon.of(l))));
    lists.sort((x, y) => _depth(x) - _depth(y));
    for (const list of lists) this.addedItems(list);
    for (const l of b.doc.listPaths) this.order(b.canon.of(l));
    const theirIds = new Set<string>();
    for (const l of th.doc.listPaths) {
      for (const i of th.doc.listItems(l)) theirIds.add(this.identity(th, i));
    }
    for (const l of us.doc.listPaths) {
      for (const i of us.doc.listItems(l)) {
        const id = us.canon.idOf(i);
        if (b.byId.has(id) || b.canon.pathOf(us.canon.of(i)) !== null) continue;
        if (
          _underAny(
            us.canon.of(i),
            new Set(this.report.added.map((a) => us.canon.of(a.path))),
          )
        ) {
          continue;
        }
        const at = this.mergedPath(this.identity(us, i));
        if (at === null) continue;
        this.report.added.push(
          new SpecThreeWayChange(at, null, theirIds.has(this.identity(us, i)) ? 'both' : 'ours', 'added'),
        );
      }
    }
  }

  /**
   * Adds item `item` of `src` (canonical in theirs) to its merged list, after
   * the item that precedes it in theirs, with everything under it as `src`
   * holds it at `srcPath` (default: `item` in theirs); answers its merged
   * path, or null when the merged document lacks the list's parent.
   */
  insertFromTheirs(
    item: string,
    src: SpecDocument,
    srcPath: string | null = null,
    sectionId: string | null = null,
  ): string | null {
    const th = this.th;
    const list = _listOfCanonical(item);
    const listPath = this.mergedPath(this.identity(th, th.canon.pathOf(list) as string));
    if (listPath === null) return null;
    const theirsItems = th.items(list) as string[];
    const k = theirsItems.indexOf(item);
    const ids = [...this.merged.listItems(listPath)];
    let anchor: string | null = null;
    for (const p of theirsItems.slice(0, k).reverse()) {
      const at = this.mergedPath(this.identity(th, th.canon.pathOf(p) as string));
      if (at !== null && ids.includes(at)) {
        anchor = at;
        break;
      }
    }
    const at = anchor === null ? 0 : ids.indexOf(anchor) + 1;
    let path = this.merged.addListItem(listPath, sectionId ?? _idOfCanonical(item));
    if (at < ids.length) path = this.merged.moveListItem(this.o.model, path, at).path;
    _copyItem(src, srcPath ?? (th.canon.pathOf(item) as string), this.merged, path, null, this.refl);
    this.fromTheirs.push(path);
    return path;
  }

  /** Moves the merged item of base item `item` to the list they moved it to, as ours holds it: their value changes come with the values. */
  moveToList(item: string, theirsItem: string): void {
    const from = this.mergedPath(item) as string;
    const snapshot = _copyDocument(this.merged);
    this.merged.removeListItem(from);
    const to = this.insertFromTheirs(theirsItem, snapshot, from);
    if (to === null) {
      this.merged.loadJson(snapshot.toJson());
      return;
    }
    this.report.moved.push(new SpecThreeWayChange(to, null, 'theirs', 'moved'));
  }

  /** Takes the items they added to `list` (canonical). */
  addedItems(list: string): void {
    if (!this.inScope(list)) return;
    const theirs = this.th.items(list);
    if (theirs === null) return;
    const ours = this.us.items(list);
    for (const item of theirs) {
      const id = _idOfCanonical(item);
      if (this.b.byId.has(id) || this.b.canon.pathOf(item) !== null) continue;
      const theirSig = _itemSignature(this.th.doc, this.th.canon.pathOf(item) as string);
      if (ours !== null && ours.includes(item)) {
        // Both added an item under this id: alike, it is one item and its
        // values merge; different, the ids collided (numbered per list on
        // two lines) and theirs is added beside ours under a new id.
        if (_itemSignature(this.us.doc, this.us.canon.pathOf(item) as string) === theirSig) continue;
        const fresh = this._freshId(id);
        const at = this.insertFromTheirs(item, this.th.doc, null, fresh);
        if (at !== null) {
          this.colliding.add(item);
          this.renames.set(id, fresh);
          this.report.added.push(new SpecThreeWayChange(at, null, 'theirs', 'added'));
          this.report.renamed.push(new SpecThreeWayRename(id, fresh, at));
        }
        continue;
      }
      // Ours added the same item to another list: it is there already. An
      // item of ours elsewhere that only shares the id is another item: a new
      // item cannot have moved.
      const elsewhere = this.us.byId.get(id);
      if (
        elsewhere !== undefined &&
        _itemSignature(this.us.doc, this.us.canon.pathOf(elsewhere) as string) === theirSig
      ) {
        continue;
      }
      const at = this.insertFromTheirs(item, this.th.doc);
      if (at !== null) this.report.added.push(new SpecThreeWayChange(at, null, 'theirs', 'added'));
    }
  }

  /** Applies their moves within the base list `list` (canonical). */
  order(list: string): void {
    if (!this.inScope(list)) return;
    const listPath = this.mergedPath(list);
    const baseIds = this.b.items(list);
    if (listPath === null || baseIds === null) return;
    const kept = (s: _Side): string[] => (s.items(list) ?? []).filter((i) => baseIds.includes(i));
    const ok = kept(this.us);
    const tk = kept(this.th);
    const keptBase = baseIds.filter((i) => ok.includes(i) && tk.includes(i));
    const ok2 = ok.filter((i) => keptBase.includes(i));
    const tk2 = tk.filter((i) => keptBase.includes(i));
    const movedO = _moved(keptBase, ok2);
    const movedT = _moved(keptBase, tk2);
    for (const id of movedO) {
      if (!movedT.has(id)) {
        this.report.moved.push(new SpecThreeWayChange(this.mergedPath(id) as string, null, 'ours', 'moved'));
      }
    }
    for (const id of tk2) {
      if (!movedT.has(id)) continue;
      const at = this.mergedPath(id) as string;
      if (movedO.has(id)) {
        const before = (l: string[]): string | null => {
          const k = l.indexOf(id);
          return k === 0 ? null : l[k - 1];
        };
        if (before(ok2) === before(tk2)) {
          this.report.moved.push(new SpecThreeWayChange(at, null, 'both', 'moved'));
          continue;
        }
        this.append(
          this.homeOf(at),
          this.conflict({
            topic: 'Item moved',
            text: at,
            base: `position ${keptBase.indexOf(id) + 1}`,
            ours: `moved to position ${ok2.indexOf(id) + 1}`,
            theirs: `moved to position ${tk2.indexOf(id) + 1}`,
            path: at,
          }),
        );
        continue;
      }
      // Theirs alone moved it: after its predecessor in theirs.
      const k = tk2.indexOf(id);
      const items = this.merged.listItems(listPath);
      let to = 0;
      for (const p of tk2.slice(0, k).reverse()) {
        const pp = this.mergedPath(p);
        if (pp !== null && pp !== at && items.includes(pp)) {
          const without = [...items];
          const x = without.indexOf(at);
          if (x >= 0) without.splice(x, 1);
          to = without.indexOf(pp) + 1;
          break;
        }
      }
      this.merged.moveListItem(this.o.model, at, to);
      this.report.moved.push(new SpecThreeWayChange(this.mergedPath(id) as string, null, 'theirs', 'moved'));
    }
  }

  // -------------------------------------------------------------------------
  // Values.
  // -------------------------------------------------------------------------

  values(): void {
    // identity → (kind, field) → value, per side.
    const read = (s: _Side): Map<string, string> => {
      const d = s.doc;
      const out = new Map<string, string>();
      const key = (kind: string, path: string, field: string | null = null): string =>
        `${kind}\u0000${this.identity(s, path)}\u0000${field ?? ''}`;
      for (const p of d.contentPaths) out.set(key('c', p), d.content(p) as string);
      for (const p of d.formPaths) {
        for (const f of d.formFieldNames(p)) out.set(key('f', p, f), d.formField(p, f) as string);
      }
      for (const p of d.headlinePaths) out.set(key('h', p), d.headline(p) as string);
      for (const p of d.codeSpecPaths) out.set(key('s', p), d.codeSpec(p) as string);
      for (const p of d.unitsPaths) out.set(key('u', p), d.units(p) as string);
      for (const p of d.changesPaths) out.set(key('x', p), (d.changes(p) as string[]).join(','));
      return out;
    };

    const bv = read(this.b);
    const ov = read(this.us);
    const tv = read(this.th);
    const keys = Array.from(new Set([...bv.keys(), ...ov.keys(), ...tv.keys()])).sort((x, y) =>
      x < y ? -1 : x > y ? 1 : 0,
    );
    const kindOf = (from: string | null, to: string | null): string =>
      from === null ? 'added' : to === null ? 'removed' : 'changed';
    for (const k of keys) {
      const parts = k.split('\u0000');
      const kind = parts[0];
      const node = parts[1];
      const field = parts[2].length === 0 ? null : parts[2];
      const rawBase = bv.get(k) ?? null;
      let rawOurs = ov.get(k) ?? null;
      let rawTheirs = this.inScope(node) ? (tv.get(k) ?? null) : rawOurs;
      // An item one side removed and the other kept changed stands as the
      // keeping side holds it; its values are not merged again.
      if (_underAny(node, this.keptRemovedByThem)) rawTheirs = rawOurs;
      if (_underAny(node, this.keptRemovedByUs)) rawOurs = rawTheirs;
      // Their item under a colliding id was added under a new one.
      if (_underAny(node, this.colliding)) rawTheirs = rawOurs;
      if (kind === 'x' && this.o.mergeChangeIds === false) continue;
      // Compared as the view reads them, written as each side holds them.
      const view = this.o.view ?? null;
      const seen = (v: string | null): string | null => (v === null || kind === 'x' || view === null ? v : view(v));
      const base = seen(rawBase);
      const ours = seen(rawOurs);
      const theirs = seen(rawTheirs);
      const label =
        kind === 'h'
          ? 'headline'
          : kind === 's'
            ? 'codeSpec'
            : kind === 'u'
              ? 'units'
              : kind === 'x'
                ? 'changes'
                : field;
      const path = this.mergedPath(node);
      if (path === null) continue;
      if (ours === theirs) {
        if (ours !== base) {
          const from =
            _underAny(node, this.keptRemovedByThem) || _underAny(node, this.colliding)
            ? 'ours'
            : _underAny(node, this.keptRemovedByUs)
              ? 'theirs'
              : 'both';
          this.report.merged.push(new SpecThreeWayChange(path, label, from, kindOf(base, ours)));
        }
        continue;
      }
      if (theirs === base) {
        this.report.merged.push(new SpecThreeWayChange(path, label, 'ours', kindOf(base, ours)));
        continue;
      }
      if (kind === 'x') {
        this.mergeChanges(path, base, ours, theirs);
        continue;
      }
      // A derived value both sides changed (the header from the newest
      // revision entry) is no conflict: ours stands, and `deriveFields`
      // recomputes it from the merged sources.
      if (kind === 'f' && ours !== base && this._isDerived(path, field as string)) {
        this.report.merged.push(new SpecThreeWayChange(path, label, 'ours', kindOf(base, ours)));
        continue;
      }
      if (ours === base) {
        this.put(kind, path, field, rawTheirs);
        this.report.merged.push(new SpecThreeWayChange(path, label, 'theirs', kindOf(base, theirs)));
        continue;
      }
      // Both changed, differently: the base (or ours) stays, and a block.
      this.put(kind, path, field, this.o.conflictKeepsOurs === true ? rawOurs : rawBase);
      switch (kind) {
        case 'c':
          this.mergeContent(path, rawBase ?? '', rawOurs ?? '', rawTheirs ?? '');
          break;
        case 'f':
          this.append(
            path,
            this.conflict({
              topic: _isText(this.refl, path, field) ? 'Conflicting changes' : 'Value changed',
              text: `${path} ${field}`,
              base: base ?? '',
              ours: ours ?? '',
              theirs: theirs ?? '',
              path,
              field,
            }),
          );
          break;
        case 'h':
          this.append(
            this.homeOf(path),
            this.conflict({
              topic: 'Headline changed',
              text: path,
              base: base ?? '',
              ours: ours ?? '',
              theirs: theirs ?? '',
              path,
              field: 'headline',
            }),
          );
          break;
        default:
          this.append(
            this.homeOf(path),
            this.conflict({
              topic: 'Value changed',
              text: `${path} ${label}`,
              base: base ?? '',
              ours: ours ?? '',
              theirs: theirs ?? '',
              path,
              field: label,
            }),
          );
      }
    }
  }

  /** Whether `field` of the form at `path` is derived (`Field.derivedFrom`). */
  private _isDerived(path: string, field: string): boolean {
    const spec = this.refl.resolve(path)?.field?.formFields;
    if (spec === undefined || spec === null) return false;
    for (const f of spec) {
      if (f.name === field) return f.derivedFrom !== null && f.derivedFrom !== undefined;
    }
    return false;
  }

  /**
   * A new id for their item that collided with ours on `id`: the same stem,
   * numbered above every id of that stem in the merged document and in theirs
   * (`RQTSC-TEST-LX5` → `RQTSC-TEST-LX7`).
   */
  private _freshId(id: string): string {
    const stem = (/^(.*?)(\d*)$/.exec(id) as RegExpExecArray)[1];
    const escaped = stem.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const pattern = new RegExp(`^${escaped}(\\d+)$`);
    let top = 0;
    for (const d of [this.merged, this.th.doc, this.b.doc]) {
      const side = new _Side(d, this.refl);
      for (const l of d.listPaths) {
        for (const i of d.listItems(l)) {
          const m = pattern.exec(side.canon.idOf(i));
          if (m !== null) top = Math.max(top, Number.parseInt(m[1], 10));
        }
      }
    }
    for (const used of this.renames.values()) {
      const m = pattern.exec(used);
      if (m !== null) top = Math.max(top, Number.parseInt(m[1], 10));
    }
    return `${stem}${top + 1}`;
  }

  /** Carries the renames into the values of the items taken from them: an id they gave a new one is named by its new id where their items name it. */
  applyRenames(): void {
    if (this.renames.size === 0) return;
    const ids = [...this.renames.keys()].sort((a, b) => b.length - a.length);
    const esc = (s: string): string => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    const token = new RegExp(`(?<![A-Za-z0-9_-])(${ids.map(esc).join('|')})(?![A-Za-z0-9_-])`, 'g');
    const rename = (v: string): string => v.replace(token, (_m, g: string) => this.renames.get(g) as string);
    const taken = (p: string): boolean => this.fromTheirs.some((t) => _under(p, t));
    for (const p of [...this.merged.contentPaths]) {
      if (!taken(p)) continue;
      const v = this.merged.content(p) as string;
      const r = rename(v);
      if (r !== v) this.merged.setContent(p, r);
    }
    for (const p of [...this.merged.formPaths]) {
      if (!taken(p)) continue;
      for (const f of [...this.merged.formFieldNames(p)]) {
        const v = this.merged.formField(p, f) as string;
        const r = rename(v);
        if (r !== v) this.merged.setFormField(p, f, r);
      }
    }
  }

  put(kind: string, path: string, field: string | null, value: string | null): void {
    const v = value ?? '';
    switch (kind) {
      case 'c':
        this.merged.setContent(path, v);
        break;
      case 'f':
        this.merged.setFormField(path, field as string, v);
        break;
      case 'h':
        this.merged.setHeadline(path, v);
        break;
      case 's':
        this.merged.setCodeSpec(path, v);
        break;
      case 'u':
        this.merged.setUnits(path, v);
        break;
    }
  }

  /** Heading change ids, merged as sets: an id one side removed is removed, an id one side added is added. */
  mergeChanges(path: string, base: string | null, ours: string | null, theirs: string | null): void {
    const split = (v: string | null): string[] => (v === null || v.length === 0 ? [] : v.split(','));
    const b0 = split(base);
    const o0 = split(ours);
    const t0 = split(theirs);
    const out = [
      ...o0.filter((x) => !b0.includes(x) || t0.includes(x)),
      ...t0.filter((x) => !b0.includes(x) && !o0.includes(x)),
    ];
    this.merged.setChanges(path, out);
    this.report.merged.push(new SpecThreeWayChange(path, 'changes', 'both', 'changed'));
  }

  /** A content value both sides changed: an embedded value as data, a typed leaf as a value, a text paragraph by paragraph. */
  mergeContent(path: string, base: string, ours: string, theirs: string): void {
    const def = specEmbeddedContentAt(this.o.model, path);
    if (def !== null && this.mergeEmbedded(path, def, base, ours, theirs)) return;
    if (!_isText(this.refl, path, null)) {
      this.append(
        this.outsideOf(path),
        this.conflict({ topic: 'Value changed', text: path, base, ours, theirs, path }),
      );
      return;
    }
    const view = this.o.view ?? null;
    const seen = (v: string): string => (view === null ? v : view(v));
    const units = (v: string): string[] => reviewPieces(v).map((p) => p.text);
    const bu = units(seen(base));
    const ou = units(seen(ours));
    const tu = units(seen(theirs));
    const rb = units(base);
    const ro = units(ours);
    const rt = units(theirs);
    const aligned = rb.length === bu.length && ro.length === ou.length && rt.length === tu.length;
    if (!aligned || bu.length !== ou.length || bu.length !== tu.length) {
      const kept = this.o.conflictKeepsOurs === true ? ours : base;
      this.merged.setContent(
        path,
        [
          ...(kept.length > 0 ? [kept] : []),
          this.conflict({ topic: 'Conflicting changes', text: path, base, ours, theirs, path }),
        ].join('\n\n'),
      );
      return;
    }
    const out: string[] = [];
    for (let u = 0; u < bu.length; u++) {
      if (ou[u] === tu[u] || tu[u] === bu[u]) {
        out.push(ro[u]);
      } else if (ou[u] === bu[u]) {
        out.push(rt[u]);
      } else {
        out.push(this.o.conflictKeepsOurs === true ? ro[u] : rb[u]);
        out.push(
          this.conflict({
            topic: 'Conflicting changes',
            text: `${path}, paragraph ${u}`,
            base: rb[u],
            ours: ro[u],
            theirs: rt[u],
            path,
            paragraph: u,
          }),
        );
      }
    }
    this.merged.setContent(path, out.join('\n\n'));
    this.report.merged.push(new SpecThreeWayChange(path, null, 'both', 'changed'));
  }

  /** An embedded value both sides changed, merged as data; false when one of the three does not read as YAML. */
  mergeEmbedded(path: string, def: SpecEmbeddedContent, base: string, ours: string, theirs: string): boolean {
    const view = this.o.view ?? null;
    const data = (raw: string): unknown => {
      const v = view === null ? raw : view(raw);
      if (v.length === 0) return null;
      if (isEmbeddedRenditionText(v)) return _UNREAD;
      const p = parseEmbeddedYaml(v);
      return p.ok ? p.value : _UNREAD;
    };

    const bd = data(base);
    const od = data(ours);
    const td = data(theirs);
    if (bd === _UNREAD || od === _UNREAD || td === _UNREAD) return false;
    const places: string[] = [];
    const withBase = _mergeData(bd, od, td, def.itemKey, '', places, 'base');
    const text = (v: unknown): string => {
      if (v === null || v === undefined) return '';
      const yaml = writeEmbeddedYaml(v).trimEnd();
      return embeddedCanonicalText(this.o.model, path, yaml) ?? yaml;
    };

    if (places.length === 0) {
      this.merged.setContent(path, text(withBase));
      this.report.merged.push(new SpecThreeWayChange(path, null, 'both', 'changed'));
      return true;
    }
    const withOurs = _mergeData(bd, od, td, def.itemKey, '', [], 'ours');
    const withTheirs = _mergeData(bd, od, td, def.itemKey, '', [], 'theirs');
    // The YAML holds no block: the value keeps the base's places (or ours),
    // and the block, at the nearest ancestor's content, names the value, so
    // its decision writes the chosen whole value back.
    this.merged.setContent(path, this.o.conflictKeepsOurs === true ? ours : text(withBase));
    this.append(
      this.outsideOf(path),
      this.conflict({
        topic: 'Conflicting changes',
        text: path,
        base: text(withBase),
        ours: text(withOurs),
        theirs: text(withTheirs),
        path,
      }),
    );
    return true;
  }
}

/** A value that does not read. */
const _UNREAD: unknown = Object.freeze({ unread: true });

/** The value of `key` in the data map `m`, null when absent (Dart's `m[k]`). */
function _at(m: Map<unknown, unknown>, key: unknown): unknown {
  return m.has(key) ? m.get(key) : null;
}

/** A data value as a Dart string interpolation writes it. */
function _str(v: unknown): string {
  return v === null || v === undefined ? 'null' : String(v);
}

/**
 * `ours` and `theirs` (data) merged against `base`: a keyed list's entries by
 * `itemKey`, a mapping's entries by key, any other value whole. A place both
 * changed differently takes `prefer`'s value (`base`, `ours` or `theirs`) and
 * is added to `places` as its pointer.
 */
function _mergeData(
  base: unknown,
  ours: unknown,
  theirs: unknown,
  itemKey: string | null,
  at: string,
  places: string[],
  prefer: string,
): unknown {
  const j = jsonText;
  if (j(ours) === j(theirs) || j(theirs) === j(base)) return ours;
  if (j(ours) === j(base)) return theirs;
  const pick = (b: unknown, o: unknown, t: unknown): unknown =>
    prefer === 'ours' ? o : prefer === 'theirs' ? t : b;
  if (ours instanceof Map && theirs instanceof Map && (base === null || base instanceof Map)) {
    const b = (base as Map<unknown, unknown> | null) ?? new Map<unknown, unknown>();
    const out = new Map<string, unknown>();
    const keys = new Set<unknown>([...ours.keys(), ...theirs.keys()]);
    for (const k of keys) {
      const inO = ours.has(k);
      const inT = theirs.has(k);
      const v = _mergeData(
        _at(b, k),
        inO ? _at(ours, k) : null,
        inT ? _at(theirs, k) : null,
        null,
        `${at}/${_str(k)}`,
        places,
        prefer,
      );
      const removed =
        (!inO && b.has(k) && j(_at(theirs, k)) === j(_at(b, k))) ||
        (!inT && b.has(k) && j(_at(ours, k)) === j(_at(b, k)));
      if (!removed && v !== null && v !== undefined) out.set(_str(k), v);
    }
    return out;
  }
  if (itemKey !== null && Array.isArray(ours) && Array.isArray(theirs) && (base === null || Array.isArray(base))) {
    const keyOf = (e: unknown): string | null =>
      e instanceof Map && e.has(itemKey) ? _str(e.get(itemKey)) : null;
    const byKey = (l: unknown[]): Map<string, unknown> => {
      const m = new Map<string, unknown>();
      for (const e of l) {
        const key = keyOf(e);
        if (key !== null) m.set(key, e);
      }
      return m;
    };
    const lists: unknown[][] = [ours, theirs, ...(Array.isArray(base) ? [base] : [])];
    if (lists.some((l) => l.some((e) => keyOf(e) === null))) {
      places.push(at);
      return pick(base, ours, theirs);
    }
    const b = byKey((base as unknown[] | null) ?? []);
    const o = byKey(ours);
    const t = byKey(theirs);
    const out: unknown[] = [];
    const order = [...o.keys(), ...Array.from(t.keys()).filter((k) => !o.has(k))];
    for (const k of order) {
      const inO = o.has(k);
      const inT = t.has(k);
      const inB = b.has(k);
      if (inB && !inO && j(_at(t, k)) === j(_at(b, k))) continue;
      if (inB && !inT && j(_at(o, k)) === j(_at(b, k))) continue;
      if (inB && (!inO || !inT)) {
        // Removed on one side, changed on the other.
        places.push(`${at}/${k}`);
        const v = pick(_at(b, k), _at(o, k), _at(t, k));
        if (v !== null && v !== undefined) out.push(v);
        continue;
      }
      out.push(_mergeData(_at(b, k), _at(o, k), _at(t, k), null, `${at}/${k}`, places, prefer));
    }
    return out;
  }
  places.push(at);
  return pick(base, ours, theirs);
}

/** The highest `X-<n>` of the conflict blocks `doc` holds already. */
function _highestConflictId(doc: SpecDocument): number {
  let n = 0;
  for (const p of doc.contentPaths) {
    const v = doc.content(p) as string;
    for (const m of v.matchAll(/\*\*X-([0-9]+)/g)) {
      const k = parseInt(m[1], 10);
      if (k > n) n = k;
    }
  }
  return n;
}
