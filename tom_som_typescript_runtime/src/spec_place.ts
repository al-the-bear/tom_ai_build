/**
 * Places and filters of the link vocabulary (`tom_specs_model_rules.md` §9.7):
 * the grammar every link annotation names places in, parsed once and resolved
 * under an anchor through {@link SpecReflection} — a port of
 * `tom_som_dart_runtime/lib/src/spec_place.dart`.
 *
 * * A **place** names a section, a list, a form field, a heading, a content
 *   value or a registry id: `FRED.description`, `FRE.@headline`,
 *   `FRE-REQU-LST`, `./RQDEP`, `FRE/REQDEP/RQDEP.description`,
 *   `<SECTIONID>.@content`, `<SECTIONID>.@sectionId` ({@link SpecPlace}).
 * * A **filter** selects entries by one of their form values: `<SECTIONID>`,
 *   `./<SECTIONID>`, `<SECTIONID>.<field>=<value>` with `|` between
 *   alternatives (`FRE.priority=must|should`) ({@link SpecPlaceFilter}).
 *   `countOf` and every `where:` read it.
 *
 * Resolution is value-free, like {@link SpecReflection}: it says where in a
 * document the place is stored, with every list item below the anchor written
 * `<list>-*`, and never reads a value.
 */

import { FormFieldSpec, SpecClass, SpecField, SpecFieldKind, SpecModel } from './spec_model';
import { specPathSegments } from './spec_paths';
import { SpecNodeKind, SpecReflection } from './spec_reflection';

/** What a resolved place is. */
export const SpecPlaceKind = {
  /** A section (a class's own node or a complex member), whole. */
  SECTION: 'section',
  /** A `-LST` list container. */
  LIST: 'list',
  /** A form member, every field of it. */
  FORM: 'form',
  /** One field of a form. */
  FORM_FIELD: 'formField',
  /** The stored headline of a section (`.@headline`). */
  HEADLINE: 'headline',
  /** The content value of a section (`.@content`, or a content member). */
  CONTENT: 'content',
  /** The stored section id of a list element (`.@sectionId`). */
  SECTION_ID: 'sectionId',
} as const;

export type SpecPlaceKindValue =
  (typeof SpecPlaceKind)[keyof typeof SpecPlaceKind];

/** Why a place or a filter does not parse or does not resolve. */
export const SpecPlaceProblem = {
  /** The text is not a place (or not a filter) of the grammar. */
  MALFORMED: 'malformed',
  /** The anchor path resolves to no section of the model. */
  ANCHOR_UNRESOLVED: 'anchorUnresolved',
  /** The place is `./`-scoped, but no list element lies at or above the anchor. */
  NOT_SCOPED: 'notScoped',
  /** No section with the place's id (and `/` path) lies in the scope. */
  UNRESOLVED: 'unresolved',
  /** The place's id is reached at more than one position in the scope. */
  AMBIGUOUS: 'ambiguous',
  /** The named field is no form field of the section. */
  NO_SUCH_FIELD: 'noSuchField',
  /** `.@content` names a section that holds no content value. */
  NO_CONTENT: 'noContent',
  /** `.@sectionId` names a section that is no list element. */
  NOT_LIST_ELEMENT: 'notListElement',
  /** A slot starting with `@` other than `@headline`, `@content`, `@sectionId`. */
  RESERVED_SLOT: 'reservedSlot',
} as const;

export type SpecPlaceProblemValue =
  (typeof SpecPlaceProblem)[keyof typeof SpecPlaceProblem];

/** A place or filter that does not parse or resolve, with the reason. */
export class SpecPlaceException extends Error {
  /** What went wrong; the corpus compares this, never the message. */
  problem: SpecPlaceProblemValue;
  /** The place or filter as written. */
  text: string;

  /** `message` is the prose for the reader, as the Dart field is. */
  constructor(problem: SpecPlaceProblemValue, text: string, message: string) {
    super(message);
    this.name = 'SpecPlaceException';
    this.problem = problem;
    this.text = text;
  }

  toString(): string {
    return `SpecPlaceException(${this.problem}): "${this.text}" ${this.message}`;
  }
}

const _SEGMENT = /^[A-Za-z0-9][A-Za-z0-9-]*$/;
const _SLOT = /^@?[A-Za-z_][A-Za-z0-9_]*$/;
const _FIELD = /^[A-Za-z_][A-Za-z0-9_]*$/;

/** A place as written: `./` scope, `/` segments, section id and slot. */
export class SpecPlace {
  /** The text it was parsed from. */
  text: string;
  /**
   * Whether it is written `./…`: resolved beneath the nearest list element at
   * or above the anchor.
   */
  scoped: boolean;
  /**
   * The section ids written before the last `/`, which the path to the place
   * holds in this order.
   */
  prefix: string[];
  /** The section id the place names. */
  sectionId: string;
  /**
   * The part after the dot: a form field name, `@headline`, `@content`,
   * `@sectionId`; `null` for the section, list or form itself.
   */
  slot: string | null;

  constructor(props: {
    text: string;
    scoped: boolean;
    prefix: string[];
    sectionId: string;
    slot?: string | null;
  }) {
    this.text = props.text;
    this.scoped = props.scoped;
    this.prefix = props.prefix;
    this.sectionId = props.sectionId;
    this.slot = props.slot != null ? props.slot : null;
  }

  /**
   * Parses `text`; throws a {@link SpecPlaceException} (`malformed`) when it is
   * not a place.
   */
  static parse(text: string): SpecPlace {
    const place = SpecPlace.tryParse(text);
    if (place === null) {
      throw new SpecPlaceException(
        SpecPlaceProblem.MALFORMED,
        text,
        'is not a place (`<SECTIONID>[.<field>|.@headline|.@content|' +
          '.@sectionId]`, optionally `./`-scoped or a `/` path)',
      );
    }
    return place;
  }

  /** Parses `text`, or returns `null` when it is not a place. */
  static tryParse(text: string): SpecPlace | null {
    const scoped = text.startsWith('./');
    const body = scoped ? text.substring(2) : text;
    if (body === '') {
      return null;
    }
    const segments = body.split('/');
    const last = segments.pop() as string;
    const dot = last.indexOf('.');
    const id = dot < 0 ? last : last.substring(0, dot);
    const slot = dot < 0 ? null : last.substring(dot + 1);
    if (!_SEGMENT.test(id) || segments.some((s) => !_SEGMENT.test(s))) {
      return null;
    }
    if (slot !== null && !_SLOT.test(slot)) {
      return null;
    }
    return new SpecPlace({
      text,
      scoped,
      prefix: Object.freeze(segments) as string[],
      sectionId: id,
      slot,
    });
  }

  /** The parsed parts, for the corpus. */
  toJson(): Record<string, unknown> {
    return {
      scoped: this.scoped,
      prefix: [...this.prefix],
      sectionId: this.sectionId,
      ...(this.slot !== null ? { slot: this.slot } : {}),
    };
  }

  /**
   * Resolves the place under `anchor`, a document path of a section (a root, a
   * complex or section member, or a list item). Throws a
   * {@link SpecPlaceException} when it does not resolve.
   *
   * The place is looked for in the subtree of the anchor's class — beneath the
   * nearest list element at or above the anchor when it is `./`-scoped — among
   * the positions whose section id is {@link sectionId} and whose path holds
   * the {@link prefix} ids in order (only `-LST` containers and the scope's own
   * id may lie between them). More than one such position is `ambiguous`.
   */
  resolve(refl: SpecReflection, anchor: string): SpecPlaceResolution {
    const scope = _scopeOf(refl, anchor, this.scoped, this.text);
    const candidates = _positionsWithId(refl, scope, this.sectionId).filter(
      (p) => _pathMatches(p.ids.slice(0, p.ids.length - 1), this.prefix),
    );
    if (candidates.length === 0) {
      throw new SpecPlaceException(
        SpecPlaceProblem.UNRESOLVED,
        this.text,
        `resolves to no section beneath ${scope.path}`,
      );
    }
    const byPath = new Map<string, _Position>();
    for (const p of candidates) {
      byPath.set(p.node.path, p);
    }
    if (byPath.size > 1) {
      throw new SpecPlaceException(
        SpecPlaceProblem.AMBIGUOUS,
        this.text,
        `is ambiguous: ${this.sectionId} is reached at ` +
          `${[...byPath.keys()].sort().join(', ')} — write it as a \`/\` path`,
      );
    }
    return this._withSlot(byPath.values().next().value as _Position);
  }

  private _withSlot(p: _Position): SpecPlaceResolution {
    const n = p.node;
    const result = (
      kind: SpecPlaceKindValue,
      path: string,
      field: FormFieldSpec | null = null,
    ): SpecPlaceResolution =>
      new SpecPlaceResolution({
        place: this,
        kind,
        path,
        formField: field,
        className: n.className,
        // A copy: the position is shared by every later use of its scope.
        sectionIds: [...p.ids],
      });

    const slot = this.slot;
    if (slot === null) {
      switch (n.shape) {
        case 'list':
          return result(SpecPlaceKind.LIST, n.path);
        case 'form':
          return result(SpecPlaceKind.FORM, n.path);
        case 'content':
          return result(SpecPlaceKind.CONTENT, n.path);
        default:
          return result(SpecPlaceKind.SECTION, n.path);
      }
    }
    if (slot === '@headline') {
      return result(SpecPlaceKind.HEADLINE, n.path);
    }
    if (slot === '@content') {
      if (n.contentPath === null) {
        throw new SpecPlaceException(
          SpecPlaceProblem.NO_CONTENT,
          this.text,
          `names @content of ${this.sectionId}, which holds no content value`,
        );
      }
      return result(SpecPlaceKind.CONTENT, n.contentPath);
    }
    if (slot === '@sectionId') {
      if (!n.isListElement) {
        throw new SpecPlaceException(
          SpecPlaceProblem.NOT_LIST_ELEMENT,
          this.text,
          `names @sectionId of ${this.sectionId}, which is no list element`,
        );
      }
      return result(SpecPlaceKind.SECTION_ID, n.path);
    }
    if (slot.startsWith('@')) {
      throw new SpecPlaceException(
        SpecPlaceProblem.RESERVED_SLOT,
        this.text,
        `names the slot ${slot} — "@" is reserved for @headline, @content and ` +
          '@sectionId',
      );
    }
    const field = n.formFields.find((f) => f.name === slot);
    if (field === undefined || n.formPath === null) {
      throw new SpecPlaceException(
        SpecPlaceProblem.NO_SUCH_FIELD,
        this.text,
        `names ${this.sectionId}.${slot}, which is no form field`,
      );
    }
    return result(SpecPlaceKind.FORM_FIELD, n.formPath, field);
  }

  toString(): string {
    return this.text;
  }
}

/** Where a place is stored in a document. */
export class SpecPlaceResolution {
  /** The place resolved. */
  place: SpecPlace;
  /** What the place is. */
  kind: SpecPlaceKindValue;
  /**
   * The document path the value lives at, with every list item beneath the
   * anchor written `<list>-*`: the section (or list item) for a section, a
   * headline or a section id; the list for a list; the form for a form or a
   * form field; the content leaf for a content value.
   */
  path: string;
  /** For {@link SpecPlaceKind.FORM_FIELD}, the field. */
  formField: FormFieldSpec | null;
  /** The class of the section the place sits on (for a member, its owner). */
  className: string;
  /**
   * The section ids on the way from the scope to the place, the place's own
   * last.
   */
  sectionIds: string[];

  constructor(props: {
    place: SpecPlace;
    kind: SpecPlaceKindValue;
    path: string;
    className: string;
    sectionIds: string[];
    formField?: FormFieldSpec | null;
  }) {
    this.place = props.place;
    this.kind = props.kind;
    this.path = props.path;
    this.className = props.className;
    this.sectionIds = props.sectionIds;
    this.formField = props.formField != null ? props.formField : null;
  }

  /** The form field name for {@link SpecPlaceKind.FORM_FIELD}, else `null`. */
  get field(): string | null {
    return this.formField !== null ? this.formField.name : null;
  }

  /** The canonical JSON form the corpus compares. */
  toJson(): Record<string, unknown> {
    const field = this.field;
    return {
      kind: this.kind,
      path: this.path,
      ...(field !== null ? { field } : {}),
    };
  }
}

/**
 * An entry filter: `<SECTIONID>`, `./<SECTIONID>` or
 * `<SECTIONID>.<field>=<value>[|<value>…]`, optionally `./`-scoped; a
 * `countOf` target may also be `../`-scoped ({@link SpecPlaceFilter.tryParseCount}).
 *
 * It selects the entries (list elements of the class with that section id)
 * one of whose own forms holds one of {@link values} in {@link field}; without
 * a field every entry. `countOf` counts the entries it selects, a `where:`
 * keeps the elements or rows it selects.
 */
export class SpecPlaceFilter {
  /** The text it was parsed from. */
  text: string;
  /**
   * Whether it is written `./…`: only the entries beneath the nearest list
   * element (for `countOf`: beneath the section holding the form).
   */
  scoped: boolean;
  /**
   * Whether it is written `../…` (a `countOf` target only): the entries
   * beneath the parent of the section holding the form — a summary section
   * beside the list it counts.
   */
  parent: boolean;
  /** The section id of the entries. */
  sectionId: string;
  /** The form field compared, or `null` for every entry. */
  field: string | null;
  /**
   * The values accepted, in written order; empty exactly when {@link field} is
   * `null`.
   */
  values: string[];

  constructor(props: {
    text: string;
    scoped: boolean;
    sectionId: string;
    field?: string | null;
    values?: string[];
    parent?: boolean;
  }) {
    this.text = props.text;
    this.scoped = props.scoped;
    this.parent = props.parent === true;
    this.sectionId = props.sectionId;
    this.field = props.field != null ? props.field : null;
    this.values = props.values || [];
  }

  /**
   * Parses `text`; throws a {@link SpecPlaceException} (`malformed`) when it is
   * not a filter.
   */
  static parse(text: string): SpecPlaceFilter {
    const filter = SpecPlaceFilter.tryParse(text);
    if (filter === null) {
      throw new SpecPlaceException(
        SpecPlaceProblem.MALFORMED,
        text,
        'is not a filter (`<SECTIONID>[.<field>=<value>[|<value>…]]`, ' +
          'optionally `./`-scoped)',
      );
    }
    return filter;
  }

  /**
   * Parses a `countOf` target, which may also be written `../…`, or returns
   * `null` when it is not one.
   */
  static tryParseCount(text: string): SpecPlaceFilter | null {
    if (!text.startsWith('../')) {
      return SpecPlaceFilter.tryParse(text);
    }
    const f = SpecPlaceFilter.tryParse(text.substring(3));
    if (f === null || f.scoped) {
      return null;
    }
    return new SpecPlaceFilter({
      text,
      scoped: false,
      parent: true,
      sectionId: f.sectionId,
      field: f.field,
      values: f.values,
    });
  }

  /**
   * The path the entries a `countOf` target counts must lie beneath, for a
   * form whose section is `owner`: `owner` for `./`, its parent for `../`,
   * `null` (the whole document) otherwise.
   */
  within(owner: string): string | null {
    if (this.scoped) {
      return owner;
    }
    if (!this.parent) {
      return null;
    }
    const slash = owner.lastIndexOf('/');
    return slash < 0 ? '' : owner.substring(0, slash);
  }

  /** Parses `text`, or returns `null` when it is not a filter. */
  static tryParse(text: string): SpecPlaceFilter | null {
    const scoped = text.startsWith('./');
    const body = scoped ? text.substring(2) : text;
    const dot = body.indexOf('.');
    const id = dot < 0 ? body : body.substring(0, dot);
    if (!_SEGMENT.test(id)) {
      return null;
    }
    if (dot < 0) {
      return new SpecPlaceFilter({ text, scoped, sectionId: id });
    }
    const eq = body.indexOf('=', dot);
    if (eq < 0) {
      return null;
    }
    const field = body.substring(dot + 1, eq);
    if (!_FIELD.test(field)) {
      return null;
    }
    const values = body.substring(eq + 1).split('|');
    if (values.some((v) => v === '')) {
      return null;
    }
    return new SpecPlaceFilter({
      text,
      scoped,
      sectionId: id,
      field,
      values: Object.freeze(values) as string[],
    });
  }

  /**
   * Whether an entry whose {@link field} holds `stored` (trimmed values, as
   * many as its forms hold) is selected.
   */
  matches(stored: Iterable<string>): boolean {
    if (this.field === null) {
      return true;
    }
    for (const v of stored) {
      if (this.values.includes(v.trim())) {
        return true;
      }
    }
    return false;
  }

  /** The place of the entries: {@link sectionId}, scoped as the filter is. */
  get place(): SpecPlace {
    return new SpecPlace({
      text: this.scoped ? `./${this.sectionId}` : this.sectionId,
      scoped: this.scoped,
      prefix: [],
      sectionId: this.sectionId,
    });
  }

  /**
   * Resolves the entries under `anchor` as {@link SpecPlace.resolve} does, and
   * checks that {@link field} is a field of one of the entry's own forms (a
   * form member of the entry, or its content form). Throws a
   * {@link SpecPlaceException} when it does not resolve.
   */
  resolve(refl: SpecReflection, anchor: string): SpecPlaceResolution {
    let r: SpecPlaceResolution;
    try {
      r = this.place.resolve(refl, anchor);
    } catch (e) {
      if (e instanceof SpecPlaceException) {
        throw new SpecPlaceException(e.problem, this.text, e.message);
      }
      throw e;
    }
    const field = this.field;
    if (field !== null) {
      const cls = refl.classNamed(r.className);
      const own: FormFieldSpec[] = [];
      if (r.kind === SpecPlaceKind.SECTION && cls !== null) {
        for (const f of cls.fields) {
          if (f.kind === SpecFieldKind.FORM) {
            own.push(...f.formFields);
          }
        }
      }
      if (!own.some((f) => f.name === field)) {
        throw new SpecPlaceException(
          SpecPlaceProblem.NO_SUCH_FIELD,
          this.text,
          `names ${this.sectionId}.${field}, which no form of ` +
            `${this.sectionId} holds`,
        );
      }
    }
    return r;
  }

  /** The parsed parts, for the corpus. */
  toJson(): Record<string, unknown> {
    return {
      scoped: this.scoped,
      sectionId: this.sectionId,
      ...(this.field !== null ? { field: this.field, values: [...this.values] } : {}),
    };
  }

  toString(): string {
    return this.text;
  }
}

/** A `@SameAs` copy at one position of a document root, with its holder. */
export class SpecSameAsBinding {
  /** The root the positions are in. */
  root: string;
  /** The class both positions hold. */
  className: string;
  /** The copy's document path (list items written `<list>-*`). */
  copyPath: string;
  /** The copy's section-id path from the root. */
  copySectionIds: string[];
  /** The holder's document path, or `null` when {@link problem} is set. */
  holderPath: string | null;
  /** The holder's section-id path from the root, or `null`. */
  holderSectionIds: string[] | null;
  /**
   * Why no single holder was found: `unresolved` (no position fits) or
   * `ambiguous` (several do); `null` when {@link holderPath} is set.
   */
  problem: SpecPlaceProblemValue | null;

  constructor(props: {
    root: string;
    className: string;
    copyPath: string;
    copySectionIds: string[];
    holderPath?: string | null;
    holderSectionIds?: string[] | null;
    problem?: SpecPlaceProblemValue | null;
  }) {
    this.root = props.root;
    this.className = props.className;
    this.copyPath = props.copyPath;
    this.copySectionIds = props.copySectionIds;
    this.holderPath = props.holderPath != null ? props.holderPath : null;
    this.holderSectionIds =
      props.holderSectionIds != null ? props.holderSectionIds : null;
    this.problem = props.problem != null ? props.problem : null;
  }

  /** The canonical JSON form the corpus compares. */
  toJson(): Record<string, unknown> {
    return {
      root: this.root,
      className: this.className,
      copy: this.copyPath,
      ...(this.holderPath !== null ? { holder: this.holderPath } : {}),
      ...(this.problem !== null ? { problem: this.problem } : {}),
    };
  }
}

/**
 * Every `@SameAs` copy the document root `rootType` reaches, each with its
 * holder (`tom_specs_model_rules.md` §9.7, invariant `SAME-AS`): among the
 * positions of the copy's class in the root that are no copy themselves, the
 * one whose section-id path ends with `holder`, or — without `holder` — the
 * one there is. In position order.
 */
export function specSameAsBindings(
  refl: SpecReflection,
  rootType: string,
): SpecSameAsBinding[] {
  const root = refl.model.roots.find((r) => r.type === rootType);
  const cls = refl.classNamed(rootType);
  if (root === undefined || cls === null) {
    return [];
  }
  const scope: _Scope = { path: refl.rootSegment(root), cls, isListElement: false };
  const sections = _positions(refl, scope).filter(
    (p) => p.node.shape === 'section' && p.node.ownNode,
  );
  const out: SpecSameAsBinding[] = [];
  for (const copy of sections) {
    const sameAs = copy.member !== null ? copy.member.sameAs : null;
    if (sameAs === null) {
      continue;
    }
    const type = copy.node.className;
    const holderTail = sameAs.holder !== null ? sameAs.holder.split('/') : null;
    const holders = sections.filter(
      (p) =>
        p.node.className === type &&
        (p.member === null || p.member.sameAs === null) &&
        (holderTail === null || _endsWith(p.ids, holderTail)),
    );
    const single = holders.length === 1 ? holders[0] : null;
    out.push(
      new SpecSameAsBinding({
        root: rootType,
        className: type,
        copyPath: copy.node.path,
        copySectionIds: copy.ids,
        holderPath: single !== null ? single.node.path : null,
        holderSectionIds: single !== null ? single.ids : null,
        problem:
          holders.length === 0
            ? SpecPlaceProblem.UNRESOLVED
            : holders.length > 1
              ? SpecPlaceProblem.AMBIGUOUS
              : null,
      }),
    );
  }
  return out;
}

/**
 * One position of a section in a document root: a class reached there (its
 * own node), or a member of a class that carries a section id of its own.
 */
export class SpecSectionPosition {
  /** The document path, list items written `<list>-*`. */
  path: string;
  /** The class reached ({@link member} null), or the class the member belongs to. */
  className: string;
  /** The section ids from the root to here, this position's own last. */
  sectionIds: string[];
  /**
   * For a class position, the member it is reached through (null at the
   * root); for a member position, the member itself.
   */
  member: SpecField | null;
  /**
   * Whether this is a member position (a form, list, content or section member
   * with its own section id) rather than a class reached.
   */
  isMember: boolean;

  constructor(props: {
    path: string;
    className: string;
    sectionIds: string[];
    isMember: boolean;
    member?: SpecField | null;
  }) {
    this.path = props.path;
    this.className = props.className;
    this.sectionIds = props.sectionIds;
    this.isMember = props.isMember;
    this.member = props.member != null ? props.member : null;
  }
}

/**
 * Every section position of the document root `rootType`, in walk order: a
 * class reached again on its own path is not descended into, and a
 * `@Reference` member's target is not walked.
 */
export function specSectionPositions(
  refl: SpecReflection,
  rootType: string,
): SpecSectionPosition[] {
  const root = refl.model.roots.find((r) => r.type === rootType);
  const cls = refl.classNamed(rootType);
  if (root === undefined || cls === null) {
    return [];
  }
  return _positions(refl, {
    path: refl.rootSegment(root),
    cls,
    isListElement: false,
  }).map(
    (p) =>
      new SpecSectionPosition({
        path: p.node.path,
        className: p.node.className,
        // A copy: the position is shared by every later use of its scope.
        sectionIds: [...p.ids],
        member: p.member,
        isMember: !p.node.ownNode,
      }),
  );
}

// ---------------------------------------------------------------------------
// The positions of a subtree
// ---------------------------------------------------------------------------

type _Shape = 'section' | 'list' | 'form' | 'content';

/** An addressable section at one position. */
interface _Node {
  id: string;
  path: string;
  className: string;
  shape: _Shape;
  /**
   * Whether this is a class's own node (a section reached at `path`), as
   * against a member of the class.
   */
  ownNode: boolean;
  formFields: FormFieldSpec[];
  formPath: string | null;
  contentPath: string | null;
  isListElement: boolean;
}

/**
 * A node with the section ids on the way to it, and the member that holds it
 * (for a class's own node, the member it is reached through).
 */
interface _Position {
  node: _Node;
  ids: string[];
  member: SpecField | null;
}

/** Where a resolution walks from. */
interface _Scope {
  path: string;
  cls: SpecClass;
  isListElement: boolean;
}

function _scopeOf(
  refl: SpecReflection,
  anchor: string,
  scoped: boolean,
  text: string,
): _Scope {
  const segs = specPathSegments(anchor);
  for (let n = segs.length; n >= 1; n--) {
    const path = segs.slice(0, n).join('/');
    const r = refl.resolve(path);
    if (n === segs.length && (r === null || r.targetClass === null)) {
      throw new SpecPlaceException(
        SpecPlaceProblem.ANCHOR_UNRESOLVED,
        text,
        `has the anchor ${anchor}, which resolves to no section`,
      );
    }
    const isItem = r !== null && r.kind === SpecNodeKind.LIST_ITEM_COMPLEX;
    if (!scoped || isItem) {
      // As in Dart (`r!.targetClass!`): an ancestor that resolves to no class
      // cannot be a scope.
      if (r === null || r.targetClass === null) {
        throw new TypeError(`no class at ${path}`);
      }
      return { path, cls: r.targetClass, isListElement: isItem };
    }
  }
  throw new SpecPlaceException(
    SpecPlaceProblem.NOT_SCOPED,
    text,
    `is \`./\`-scoped, but no list element lies at or above ${anchor}`,
  );
}

/**
 * The positions of each scope of a model, with their index by section id. The
 * walk reads only the model, which nothing changes once it is loaded, so a
 * scope's positions are computed once per model: a document resolves a place
 * per reference, most of them under the same few scopes, and every validation
 * makes a reflection of its own (as the Dart runtime's `_positionCache`). A
 * model loaded again is a new key.
 */
const _positionCache = new WeakMap<SpecModel, Map<string, _Positions>>();

interface _Positions {
  readonly all: readonly _Position[];
  readonly byId: ReadonlyMap<string, readonly _Position[]>;
}

/** How many times a scope's positions were walked (not served from the cache). */
let _positionWalks = 0;

/**
 * The number of position walks so far: a scope's first use
 * per model walks, every later one is served from the cache. For the
 * package's tests.
 */
export function _specPlacePositionWalks(): number {
  return _positionWalks;
}

function _cachedPositions(refl: SpecReflection, scope: _Scope): _Positions {
  let byScope = _positionCache.get(refl.model);
  if (byScope === undefined) {
    byScope = new Map();
    _positionCache.set(refl.model, byScope);
  }
  const key = `${scope.path}\u0000${scope.cls.name}\u0000${scope.isListElement}`;
  let cached = byScope.get(key);
  if (cached === undefined) {
    const all = Object.freeze(_walkPositions(refl, scope));
    const byId = new Map<string, _Position[]>();
    for (const p of all) {
      const list = byId.get(p.node.id);
      if (list === undefined) {
        byId.set(p.node.id, [p]);
      } else {
        list.push(p);
      }
    }
    cached = { all, byId };
    byScope.set(key, cached);
  }
  return cached;
}

/**
 * Every addressable position beneath (and including) `scope`, in model order.
 * A class reached again on its own path is not descended into, and a
 * `@Reference` member is a place whose target is not walked.
 */
function _positions(refl: SpecReflection, scope: _Scope): readonly _Position[] {
  return _cachedPositions(refl, scope).all;
}

/** The positions of {@link _positions} whose section id is `id`, in model order. */
function _positionsWithId(
  refl: SpecReflection,
  scope: _Scope,
  id: string,
): readonly _Position[] {
  return _cachedPositions(refl, scope).byId.get(id) ?? [];
}

function _walkPositions(refl: SpecReflection, scope: _Scope): _Position[] {
  _positionWalks++;
  const out: _Position[] = [];

  const walk = (
    cls: SpecClass,
    path: string,
    ids: string[],
    isItem: boolean,
    via: SpecField | null,
    onPath: Set<string>,
  ): void => {
    if (onPath.has(cls.name)) {
      return;
    }
    onPath.add(cls.name);
    const content = cls.fields.find((f) => f.name === 'content') || null;
    let here = ids;
    const ownId = cls.sectionId;
    if (ownId != null && ownId !== '') {
      here = [...ids, ownId];
      const contentSeg = content === null ? null : refl.fieldSegment(content);
      const contentIsForm = content !== null && content.kind === SpecFieldKind.FORM;
      const contentIsContent =
        content !== null && content.kind === SpecFieldKind.CONTENT;
      out.push({
        node: {
          id: ownId,
          path,
          className: cls.name,
          shape: 'section',
          ownNode: true,
          formFields: contentIsForm ? content.formFields : [],
          formPath: contentIsForm ? `${path}/${contentSeg}` : null,
          contentPath: contentIsContent ? `${path}/${contentSeg}` : null,
          isListElement: isItem,
        },
        ids: here,
        member: via,
      });
    }
    for (const field of cls.fields) {
      const seg = refl.fieldSegment(field);
      const memberPath = `${path}/${seg}`;
      const sid = field.sectionId;
      let below = here;
      if (field.name !== 'content' && sid != null && sid !== '') {
        below = [...here, sid];
        let shape: _Shape;
        switch (field.kind) {
          case SpecFieldKind.LIST:
            shape = 'list';
            break;
          case SpecFieldKind.FORM:
            shape = 'form';
            break;
          case SpecFieldKind.COMPLEX:
          case SpecFieldKind.SECTION:
            shape = 'section';
            break;
          default:
            shape = 'content';
        }
        out.push({
          node: {
            id: sid,
            path: memberPath,
            className: cls.name,
            shape,
            ownNode: false,
            formFields: field.kind === SpecFieldKind.FORM ? field.formFields : [],
            formPath: field.kind === SpecFieldKind.FORM ? memberPath : null,
            contentPath: shape === 'content' ? memberPath : null,
            isListElement: false,
          },
          ids: below,
          member: field,
        });
      }
      if (field.hasAnnotation('Reference')) {
        continue;
      }
      if (field.kind === SpecFieldKind.LIST && field.elementIsComplex) {
        const el = refl.classNamed(field.elementType);
        if (el !== null) {
          walk(el, `${memberPath}-*`, below, true, field, onPath);
        }
      } else if (
        field.kind === SpecFieldKind.COMPLEX ||
        field.kind === SpecFieldKind.SECTION
      ) {
        const child = refl.classNamed(
          field.type != null ? field.type.split('?').join('') : null,
        );
        if (child !== null) {
          walk(child, memberPath, below, false, field, onPath);
        }
      }
    }
    onPath.delete(cls.name);
  };

  walk(scope.cls, scope.path, [], scope.isListElement, null, new Set<string>());
  return out;
}

/**
 * Whether the `/` `segments` lead to a position whose ancestors are `path`:
 * they name every section on the way, leaving out only `-LST` containers and
 * the scope's own id. No segments: any position.
 */
function _pathMatches(path: string[], segments: string[]): boolean {
  if (segments.length === 0) {
    return true;
  }
  const from = (start: number): boolean => {
    let j = 0;
    for (let i = start; i < path.length; i++) {
      if (j < segments.length && path[i] === segments[j]) {
        j++;
      } else if (!path[i].endsWith('-LST')) {
        return false;
      }
    }
    return j === segments.length;
  };
  return from(0) || (path.length > 0 && from(1));
}

/**
 * Whether `path` ends with exactly the ids of `tail`, as the static validator's
 * `SAME-AS` reads a holder.
 */
function _endsWith(path: string[], tail: string[]): boolean {
  if (path.length < tail.length) {
    return false;
  }
  for (let i = 0; i < tail.length; i++) {
    if (path[path.length - tail.length + i] !== tail[i]) {
      return false;
    }
  }
  return true;
}
