/**
 * In-memory representation of the exported TomSpecs class graph (the spec-model
 * meta-data file) — a faithful port of
 * `tom_som_dart_runtime/lib/src/spec_model.dart` (and the JavaScript
 * `spec_model.js`).
 *
 * The model is a *class graph*, not an expanded tree: each class appears once and
 * field `elementType` / `type` references are followed on demand by a traversal.
 * This is the "reflection" surface — it describes any document's structure,
 * independent of the values a concrete document holds.
 */

/** The render kind of a field, mirroring the exporter's classification. */
export const SpecFieldKind = {
  LIST: 'list',
  FORM: 'form',
  SECTION: 'section',
  CONTENT: 'content',
  ENUM: 'enum',
  COMPLEX: 'complex',
  SCALAR: 'scalar',
} as const;

export type SpecFieldKindValue =
  (typeof SpecFieldKind)[keyof typeof SpecFieldKind];

const _FIELD_KIND_VALUES = new Set<string>(Object.values(SpecFieldKind));

/** Parses a raw kind string, falling back to `scalar`. */
export function parseFieldKind(raw: string): SpecFieldKindValue {
  return _FIELD_KIND_VALUES.has(raw)
    ? (raw as SpecFieldKindValue)
    : SpecFieldKind.SCALAR;
}

/**
 * A single annotation captured losslessly from the model source (som_multiplatform_spec_model.md §5.3): its
 * name and the resolved argument map.
 */
export class SpecAnnotation {
  name: string;
  arguments: Record<string, unknown>;

  constructor(name: string, args?: Record<string, unknown>) {
    this.name = name;
    this.arguments = args || {};
  }

  argument(key: string): unknown {
    return this.arguments[key];
  }

  static fromJson(j: any): SpecAnnotation {
    return new SpecAnnotation(j.name, { ...(j.arguments || {}) });
  }

  static listFromJson(raw: any): SpecAnnotation[] {
    if (!Array.isArray(raw)) {
      return [];
    }
    return raw.map((e) => SpecAnnotation.fromJson(e));
  }
}

/** A single form field within a `@Form` content section. */
export class FormFieldSpec {
  name: string;
  label: string;
  type: string;
  hint: string | null;
  required: boolean;
  /**
   * Enum constant names when {@link type} is a model enum; empty for non-enum
   * field types. Lets consumers validate and convert values without the
   * analyzer.
   */
  enumValues: string[];
  /**
   * The registry key(s) this field's value is an id drawn from, each written
   * `<SECTIONID>.<formFieldName>`; empty for a non-reference field. A reference
   * field holds a free-text id that must already be declared by some entry of
   * the named registry, so a runtime can resolve it and report a dangling id
   * instead of generating broken code.
   */
  refersTo: string[];
  /**
   * The entries this field's value counts (`Field.countOf`, vsctsa43), each
   * `<SECTIONID>` or `<SECTIONID>.<formField>=<value>`; empty for a field that
   * states no count. The instance tier holds the stated number to the document
   * (`countMismatch`).
   */
  countOf: string[];
  /**
   * The operands this field's value is the product of (`Field.productOf`,
   * uamtc10), each a form field of the same form or `<FORMSECTIONID>.<field>`
   * of a sibling form; empty for a field that states no product. The instance
   * tier holds the stated number to it (`derivedValueMismatch`).
   */
  productOf: string[];
  /**
   * The form field of the same form this field's value ranks by, highest first
   * (`Field.rankOf`, uamtc10); `null` for a field that states no rank.
   */
  rankOf: string | null;
  /**
   * Whether the value is code rather than prose (`Field.code`): the markdown
   * codec writes it as an inline code span and unwraps it on import (SOM
   * §11.4 rule 8). Omitted from the export when `false`.
   */
  code: boolean;
  /**
   * Whether a reference field holds several ids, comma-separated
   * (`Field.multiple`, uamtc17); a reference field without it holds one, and
   * the instance tier reports a list in it (`multipleReferences`).
   */
  multiple: boolean;
  /**
   * Whether the value is a URL (`Field.url`): stored bare and never
   * normalized as Markdown; the markdown codec writes a value that is one URL
   * as an autolink and reads the autolink back bare (SOM §11.3, §11.4).
   */
  url: boolean;
  /**
   * Whether the field's values hold paragraphs or blocks
   * (`Field.multiParagraph`): the markdown renderer writes them as a `Field:`
   * paragraph, never as a row of the form table. Omitted from the export when
   * `false`.
   */
  multiParagraph: boolean;
  /**
   * The derivation this field's value follows (`Field.derivedFrom`,
   * `tom_specs_model_rules.md` §9.7), or `null` when it states none.
   */
  derivedFrom: SpecDerivation | null;
  /**
   * The other ends of the link this reference field is one end of
   * (`Field.inverseOf`), or `null` when it states none.
   */
  inverseOf: SpecInverseOf | null;
  /**
   * The detailed list this multi-valued reference field summarises
   * (`Field.summaryOf`), or `null` when it states none.
   */
  summaryOf: SpecSummaryOf | null;
  /**
   * Why the field is deprecated and where its value belongs now
   * (`Field.deprecated`), or `null` for a live field. The writers refuse a
   * non-empty value for it (`SpecEditor.setFormValue`) and
   * `deprecatedFieldFindings` reports a filled one as a warning.
   */
  deprecated: string | null;

  constructor(props: {
    name: string;
    label: string;
    type?: string;
    hint?: string | null;
    required?: boolean;
    enumValues?: string[];
    refersTo?: string[];
    countOf?: string[];
    productOf?: string[];
    rankOf?: string | null;
    code?: boolean;
    multiple?: boolean;
    url?: boolean;
    multiParagraph?: boolean;
    derivedFrom?: SpecDerivation | null;
    inverseOf?: SpecInverseOf | null;
    summaryOf?: SpecSummaryOf | null;
    deprecated?: string | null;
  }) {
    this.name = props.name;
    this.label = props.label;
    this.type = props.type != null ? props.type : 'String';
    this.hint = props.hint != null ? props.hint : null;
    this.required = Boolean(props.required || false);
    this.enumValues = props.enumValues || [];
    this.refersTo = props.refersTo || [];
    this.countOf = props.countOf || [];
    this.productOf = props.productOf || [];
    this.rankOf = props.rankOf != null ? props.rankOf : null;
    this.code = Boolean(props.code || false);
    this.multiple = Boolean(props.multiple || false);
    this.url = Boolean(props.url || false);
    this.multiParagraph = Boolean(props.multiParagraph || false);
    this.derivedFrom = props.derivedFrom != null ? props.derivedFrom : null;
    this.inverseOf = props.inverseOf != null ? props.inverseOf : null;
    this.summaryOf = props.summaryOf != null ? props.summaryOf : null;
    this.deprecated = props.deprecated != null ? props.deprecated : null;
  }

  static fromJson(j: any): FormFieldSpec {
    return new FormFieldSpec({
      name: j.name,
      label: j.label || j.name,
      type: j.type || 'String',
      hint: j.hint != null ? j.hint : null,
      required: Boolean(j.required || false),
      enumValues: (j.enumValues || []).map((e: unknown) => String(e)),
      refersTo: (j.refersTo || []).map((e: unknown) => String(e)),
      countOf: (j.countOf || []).map((e: unknown) => String(e)),
      productOf: (j.productOf || []).map((e: unknown) => String(e)),
      rankOf: typeof j.rankOf === 'string' ? j.rankOf : null,
      code: j.code === true,
      multiple: j.multiple === true,
      url: j.url === true,
      multiParagraph: j.multiParagraph === true,
      derivedFrom: _isObject(j.derivedFrom)
        ? SpecDerivation.fromArguments(_objectMap(j.derivedFrom))
        : null,
      inverseOf: _isObject(j.inverseOf)
        ? SpecInverseOf.fromArguments(_objectMap(j.inverseOf))
        : null,
      summaryOf: _isObject(j.summaryOf)
        ? SpecSummaryOf.fromArguments(_objectMap(j.summaryOf))
        : null,
      deprecated: typeof j.deprecated === 'string' ? j.deprecated : null,
    });
  }
}

/**
 * `CodeSpecPart.validation` → `validation`. A name already given bare is
 * returned unchanged, so readers do not depend on how the exporter chose to
 * spell the enum constant. Splitting on the last dot rather than a fixed prefix
 * keeps this working for any code enum the model adds.
 */
function stripEnumPrefix(raw: string): string {
  const dot = raw.lastIndexOf('.');
  return dot < 0 ? raw : raw.slice(dot + 1);
}

// ---------------------------------------------------------------------------
// The link vocabulary (`tom_specs_model_rules.md` §9.7)
// ---------------------------------------------------------------------------
//
// Typed readers of the link annotations, read from the lossless `annotations`
// block (member and class annotations) or from the curated `formFields[]` keys
// (the `Field` qualifiers). They follow {@link KindLink}: an enum constant is
// read with its type prefix stripped (`LinkRelation.subset` → `subset`), a key
// the reader does not know is ignored, and an absent key takes the
// annotation's default — so a meta written before a key existed loads
// unchanged.

/** Whether `raw` is a JSON object (not an array, not null). */
function _isObject(raw: unknown): raw is Record<string, unknown> {
  return raw != null && typeof raw === 'object' && !Array.isArray(raw);
}

/** A JSON list read as strings; anything else as empty. */
function _stringList(raw: unknown): string[] {
  return Array.isArray(raw)
    ? raw.filter((e) => e != null).map((e) => String(e))
    : [];
}

/** A JSON object read with string keys; anything else as empty. */
function _objectMap(raw: unknown): Record<string, unknown> {
  return _isObject(raw) ? { ...raw } : {};
}

/** A JSON object read as string → string; anything else as empty. */
function _stringMap(raw: unknown): Record<string, string> {
  const out: Record<string, string> = {};
  if (_isObject(raw)) {
    for (const [k, v] of Object.entries(raw)) {
      out[k] = String(v);
    }
  }
  return out;
}

/** An optional string argument: the string, or `null` for anything else. */
function _optString(raw: unknown): string | null {
  return typeof raw === 'string' ? raw : null;
}

/** A string argument with a default when absent. */
function _str(raw: unknown, fallback: string): string {
  return raw != null ? String(raw) : fallback;
}

/**
 * The relation of the elements of a list on two sides of a link, as the
 * annotated side reads it (`ListRelation`, `tom_specs_model_rules.md` §9.7).
 */
export class SpecListRelation {
  /** The list or multi-valued reference field the relation is about. */
  place: string;
  /** `equal`, `subset` or `superset` (the `LinkRelation` constant name). */
  relation: string;
  /**
   * The filter selecting the elements the relation applies to, or `null` for
   * all of them (the {@link SpecPlaceFilter} grammar).
   */
  where: string | null;

  constructor(props: { place: string; relation: string; where?: string | null }) {
    this.place = props.place;
    this.relation = props.relation;
    this.where = props.where != null ? props.where : null;
  }

  /** Reads one `relations[]` entry of a `@SyncedWith`. */
  static fromArguments(a: Record<string, unknown>): SpecListRelation {
    return new SpecListRelation({
      place: _str(a.place, ''),
      relation: stripEnumPrefix(_str(a.relation, 'equal')),
      where: _optString(a.where),
    });
  }

  /** The canonical JSON form, keys in declaration order, null left out. */
  toJson(): Record<string, unknown> {
    return {
      place: this.place,
      relation: this.relation,
      ...(this.where != null ? { where: this.where } : {}),
    };
  }
}

/**
 * `@SyncedWith(document, {detailOnly, heldHere, relations, note})`: the
 * annotated section is kept in sync with the section of the same id in
 * {@link document} (`tom_specs_model_rules.md` §9.7).
 */
export class SpecSync {
  /** The other document's root class name. */
  document: string;
  /** The places only {@link document} carries. */
  detailOnly: string[];
  /** The places whose value this document holds. */
  heldHere: string[];
  /** The lists whose relation is not `equal`. */
  relations: SpecListRelation[];
  /** The annotation's free-text note. */
  note: string | null;

  constructor(props: {
    document: string;
    detailOnly?: string[];
    heldHere?: string[];
    relations?: SpecListRelation[];
    note?: string | null;
  }) {
    this.document = props.document;
    this.detailOnly = props.detailOnly || [];
    this.heldHere = props.heldHere || [];
    this.relations = props.relations || [];
    this.note = props.note != null ? props.note : null;
  }

  /** Reads the sync out of `annotation`. */
  static fromAnnotation(annotation: SpecAnnotation): SpecSync {
    const a = annotation.arguments;
    const relations = Array.isArray(a.relations) ? a.relations : [];
    return new SpecSync({
      document: _str(a.document, ''),
      detailOnly: _stringList(a.detailOnly),
      heldHere: _stringList(a.heldHere),
      relations: relations
        .filter((r) => _isObject(r))
        .map((r) => SpecListRelation.fromArguments(_objectMap(r))),
      note: _optString(a.note),
    });
  }

  /** The canonical JSON form, keys in declaration order, null left out. */
  toJson(): Record<string, unknown> {
    return {
      document: this.document,
      detailOnly: this.detailOnly,
      heldHere: this.heldHere,
      relations: this.relations.map((r) => r.toJson()),
      ...(this.note != null ? { note: this.note } : {}),
    };
  }
}

/**
 * `@SummaryOf` on a member, or the `summaryOf:` qualifier of a form field: the
 * annotated list or reference field summarises a detailed list
 * (`tom_specs_model_rules.md` §9.7).
 */
export class SpecSummaryOf {
  /** The detailed list, `<LIST-ID>` (a `/` path where needed). */
  detail: string;
  /** The root class name of the document holding {@link detail}; `null`: this one. */
  document: string | null;
  /**
   * The summary element's field naming its detail element; `null`: the
   * summary element carries the detail element's own section id.
   */
  match: string | null;
  /** `equal`, `subset` (the default) or `superset`. */
  relation: string;
  /** Summary place → detail place for every value the summary repeats. */
  repeats: Record<string, string>;
  /** The annotation's free-text note. */
  note: string | null;

  constructor(props: {
    detail: string;
    document?: string | null;
    match?: string | null;
    relation?: string;
    repeats?: Record<string, string>;
    note?: string | null;
  }) {
    this.detail = props.detail;
    this.document = props.document != null ? props.document : null;
    this.match = props.match != null ? props.match : null;
    this.relation = props.relation != null ? props.relation : 'subset';
    this.repeats = props.repeats || {};
    this.note = props.note != null ? props.note : null;
  }

  /** Reads the arguments of a `SummaryOf` (annotation or qualifier). */
  static fromArguments(a: Record<string, unknown>): SpecSummaryOf {
    return new SpecSummaryOf({
      detail: _str(a.detail, ''),
      document: _optString(a.document),
      match: _optString(a.match),
      relation: stripEnumPrefix(_str(a.relation, 'subset')),
      repeats: _stringMap(a.repeats),
      note: _optString(a.note),
    });
  }

  /** The canonical JSON form, keys in declaration order, null left out. */
  toJson(): Record<string, unknown> {
    return {
      detail: this.detail,
      ...(this.document != null ? { document: this.document } : {}),
      ...(this.match != null ? { match: this.match } : {}),
      relation: this.relation,
      repeats: this.repeats,
      ...(this.note != null ? { note: this.note } : {}),
    };
  }
}

/**
 * `@DerivedFrom` on a member, or the `derivedFrom:` qualifier of a form field:
 * the value is derived from other places (`tom_specs_model_rules.md` §9.7).
 */
export class SpecDerivation {
  /** `copy`, `rows` or `lookup` (the `DerivationKind` constant name). */
  kind: string;
  /** copy: the place copied; rows / lookup: the rows read. */
  source: string;
  /** rows: which rows count (the {@link SpecPlaceFilter} grammar). */
  where: string | null;
  /** rows / lookup: the row places collected. */
  take: string[];
  /** rows / lookup: the row field compared with this element's {@link by}. */
  key: string | null;
  /** rows / lookup: this element's field holding the key. */
  by: string | null;
  /** For a list member: target element place ← row place. */
  map: Record<string, string>;
  /**
   * lookup: the row field ordering the rows, compared as a version
   * ({@link specCompareVersions}); the row holding the highest wins. Null: the
   * last row in list order.
   */
  newest: string | null;
  /** The annotation's free-text note. */
  note: string | null;

  constructor(props: {
    kind: string;
    source: string;
    where?: string | null;
    take?: string[];
    key?: string | null;
    by?: string | null;
    map?: Record<string, string>;
    newest?: string | null;
    note?: string | null;
  }) {
    this.kind = props.kind;
    this.source = props.source;
    this.where = props.where != null ? props.where : null;
    this.take = props.take || [];
    this.key = props.key != null ? props.key : null;
    this.by = props.by != null ? props.by : null;
    this.map = props.map || {};
    this.newest = props.newest != null ? props.newest : null;
    this.note = props.note != null ? props.note : null;
  }

  /** Reads the arguments of a `DerivedFrom` (annotation or qualifier). */
  static fromArguments(a: Record<string, unknown>): SpecDerivation {
    return new SpecDerivation({
      kind: stripEnumPrefix(_str(a.kind, 'copy')),
      source: _str(a.source, ''),
      where: _optString(a.where),
      take: _stringList(a.take),
      key: _optString(a.key),
      by: _optString(a.by),
      map: _stringMap(a.map),
      newest: _optString(a.newest),
      note: _optString(a.note),
    });
  }

  /** The canonical JSON form, keys in declaration order, null left out. */
  toJson(): Record<string, unknown> {
    return {
      kind: this.kind,
      source: this.source,
      ...(this.where != null ? { where: this.where } : {}),
      take: this.take,
      ...(this.key != null ? { key: this.key } : {}),
      ...(this.by != null ? { by: this.by } : {}),
      map: this.map,
      ...(this.newest != null ? { newest: this.newest } : {}),
      ...(this.note != null ? { note: this.note } : {}),
    };
  }
}

/**
 * The `inverseOf:` qualifier of a reference form field: the other ends of the
 * link (`tom_specs_model_rules.md` §9.7).
 */
export class SpecInverseOf {
  /**
   * The other ends, `<FORMSECTIONID>.<field>`; `['@self']` for the symmetric
   * form.
   */
  fields: string[];
  /** Only values (or rows) matching this filter have an inverse. */
  where: string | null;

  constructor(props: { fields?: string[]; where?: string | null } = {}) {
    this.fields = props.fields || [];
    this.where = props.where != null ? props.where : null;
  }

  /** Reads the `inverseOf` key of a `formFields[]` entry. */
  static fromArguments(a: Record<string, unknown>): SpecInverseOf {
    return new SpecInverseOf({
      fields: _stringList(a.fields),
      where: _optString(a.where),
    });
  }

  /**
   * Whether the link is stored on both entries in the same field
   * (`InverseOf.symmetric`).
   */
  get symmetric(): boolean {
    return this.fields.length === 1 && this.fields[0] === '@self';
  }

  /** The canonical JSON form, null left out. */
  toJson(): Record<string, unknown> {
    return {
      fields: this.fields,
      ...(this.where != null ? { where: this.where } : {}),
    };
  }
}

/**
 * `@ExtractsLinks` on a list of link rows: ids named in text get rows
 * (`tom_specs_model_rules.md` §9.7). A member may carry it more than once.
 */
export class SpecExtractsLinks {
  /** The text places searched for ids. */
  from: string[];
  /** The row's `refersTo` field receiving a found id. */
  ref: string;
  /** The values every generated row gets. */
  set: Record<string, string>;
  /** `generate` (the default) or `warn` (the `ExtractMode` constant name). */
  mode: string;
  /** The annotation's free-text note. */
  note: string | null;

  constructor(props: {
    from?: string[];
    ref: string;
    set?: Record<string, string>;
    mode?: string;
    note?: string | null;
  }) {
    this.from = props.from || [];
    this.ref = props.ref;
    this.set = props.set || {};
    this.mode = props.mode != null ? props.mode : 'generate';
    this.note = props.note != null ? props.note : null;
  }

  /** Reads one `ExtractsLinks` annotation. */
  static fromAnnotation(annotation: SpecAnnotation): SpecExtractsLinks {
    const a = annotation.arguments;
    return new SpecExtractsLinks({
      from: _stringList(a.from),
      ref: _str(a.ref, ''),
      set: _stringMap(a.set),
      mode: stripEnumPrefix(_str(a.mode, 'generate')),
      note: _optString(a.note),
    });
  }

  /** The canonical JSON form, keys in declaration order, null left out. */
  toJson(): Record<string, unknown> {
    return {
      from: this.from,
      ref: this.ref,
      set: this.set,
      mode: this.mode,
      ...(this.note != null ? { note: this.note } : {}),
    };
  }
}

/**
 * `@SameAs({holder, note})` on a section member: the member holds a copy of
 * the section the same document holds at another position, the holder
 * (`tom_specs_model_rules.md` §9.7). `specSameAsBindings` finds the holder per
 * document.
 */
export class SpecSameAs {
  /**
   * The holder's section-id path, its last ids as far as needed
   * (`ACPLN/ACRITL`); `null`: the one other position of the class.
   */
  holder: string | null;
  /** The annotation's free-text note. */
  note: string | null;

  constructor(props: { holder?: string | null; note?: string | null } = {}) {
    this.holder = props.holder != null ? props.holder : null;
    this.note = props.note != null ? props.note : null;
  }

  /** Reads the copy out of `annotation`. */
  static fromAnnotation(annotation: SpecAnnotation): SpecSameAs {
    return new SpecSameAs({
      holder: _optString(annotation.argument('holder')),
      note: _optString(annotation.argument('note')),
    });
  }

  /** The canonical JSON form, null left out. */
  toJson(): Record<string, unknown> {
    return {
      ...(this.holder != null ? { holder: this.holder } : {}),
      ...(this.note != null ? { note: this.note } : {}),
    };
  }
}

/** The `@SyncedWith` sync carried by `annotations`, or `null`. */
function syncOf(annotations: SpecAnnotation[]): SpecSync | null {
  const a = annotations.find((x) => x.name === 'SyncedWith');
  return a === undefined ? null : SpecSync.fromAnnotation(a);
}

/** The `@SummaryOf` link carried by `annotations`, or `null`. */
function summaryOfOf(annotations: SpecAnnotation[]): SpecSummaryOf | null {
  const a = annotations.find((x) => x.name === 'SummaryOf');
  return a === undefined ? null : SpecSummaryOf.fromArguments(a.arguments);
}

/** The `@DerivedFrom` derivation carried by `annotations`, or `null`. */
function derivedFromOf(annotations: SpecAnnotation[]): SpecDerivation | null {
  const a = annotations.find((x) => x.name === 'DerivedFrom');
  return a === undefined ? null : SpecDerivation.fromArguments(a.arguments);
}

/** Every `@ExtractsLinks` carried by `annotations`, in source order. */
function extractsLinksOf(annotations: SpecAnnotation[]): SpecExtractsLinks[] {
  return annotations
    .filter((x) => x.name === 'ExtractsLinks')
    .map((a) => SpecExtractsLinks.fromAnnotation(a));
}

/** The `@SameAs` copy carried by `annotations`, or `null`. */
function sameAsOf(annotations: SpecAnnotation[]): SpecSameAs | null {
  const a = annotations.find((x) => x.name === 'SameAs');
  return a === undefined ? null : SpecSameAs.fromAnnotation(a);
}

/**
 * A list-valued taxonomy annotation: a set of enum codes plus an optional
 * explanatory note.
 *
 * The model states where a subtree is headed with two such annotations, which
 * share this shape exactly — `@CodeSpecKind(List<CodeSpecPart>, {note})` names
 * the CodeSpecs part(s) a section type must be realised as
 * (`codespecs_mapping.md` §9.1/§9.5), and
 * `@FollowUpKind(List<FollowUpProcess>, {note})` names the downstream
 * *process(es)* a non-code subtree feeds (`codespecs_mapping.md` §8.3). One
 * reader serves both; which annotation a link came from is expressed by which
 * accessor produced it.
 *
 * Obtaining a link at all means the annotation is present. That matters: a node
 * with no link has not been classified yet, whereas a link with empty
 * {@link kinds} is a recorded decision that the section belongs to no member of
 * that taxonomy. The two are different statements, so they are different values
 * rather than one nullable list.
 */
export class KindLink {
  /**
   * The enum code names with their type prefix stripped — `validation`, not
   * `CodeSpecPart.validation`; `doc`, not `FollowUpProcess.doc`.
   *
   * Both annotations are list-valued because one section can be realised as
   * several parts, or feed several processes; consumers must handle all of
   * them, not just the first.
   */
  kinds: string[];

  /** The annotation's free-text `note`, explaining the classification. */
  note: string | null;

  constructor(props: { kinds?: string[]; note?: string | null }) {
    this.kinds = props.kinds || [];
    this.note = props.note != null ? props.note : null;
  }

  /**
   * Reads a link out of `annotation`, taking the code list from the argument
   * named `listArgument` — `kinds` for `@CodeSpecKind`, `processes` for
   * `@FollowUpKind`.
   */
  static fromAnnotation(
    annotation: SpecAnnotation,
    listArgument: string,
  ): KindLink {
    const raw = annotation.argument(listArgument);
    const note = annotation.argument('note');
    return new KindLink({
      kinds: Array.isArray(raw)
        ? raw
            .filter((k) => k != null)
            .map((k) => stripEnumPrefix(String(k)))
        : [],
      note: typeof note === 'string' ? note : null,
    });
  }
}

/**
 * The third routing verdict: `@NoArtifact(NoArtifactReason, {note})` — the
 * section feeds neither a CodeSpecs part nor a follow-up process
 * (`codespecs_mapping.md` §8.3).
 *
 * Single-valued where {@link KindLink} is a list, and the asymmetry is the
 * point: a section can feed several parts or several processes at once, but it
 * is unrouted for exactly one reason. That reason is what makes the absence of
 * the other two markers readable as a decision rather than an omission, which
 * is what `tom_specs_model_rules.md` §10.2 invariant `ROUTE-TOTAL` checks.
 */
export class NoArtifactLink {
  /**
   * The `NoArtifactReason` code name with its type prefix stripped —
   * `container`, not `NoArtifactReason.container`. One of `container`,
   * `overview`, `view`, `generation`.
   */
  reason: string;

  /**
   * The annotation's free-text `note`. On an `overview` this customarily names
   * the routed section that states the material normatively.
   */
  note: string | null;

  constructor(props: { reason: string; note?: string | null }) {
    this.reason = props.reason;
    this.note = props.note != null ? props.note : null;
  }

  /** Reads the verdict out of `annotation`. */
  static fromAnnotation(annotation: SpecAnnotation): NoArtifactLink {
    const reason = annotation.argument('reason');
    const note = annotation.argument('note');
    return new NoArtifactLink({
      reason: stripEnumPrefix(reason != null ? String(reason) : 'container'),
      note: typeof note === 'string' ? note : null,
    });
  }
}

/**
 * The `@CodeSpecKind` / `@FollowUpKind` link carried by `annotations`, or
 * `null` when the node carries no such annotation.
 *
 * Shared by {@link SpecField} and {@link SpecClass} — the two model nodes that
 * carry annotations — so the lookup is defined once rather than per node type
 * (the Dart reference's `AnnotatedSpecNode` mixin).
 */
function kindLinkOf(
  annotations: SpecAnnotation[],
  name: string,
  listArgument: string,
): KindLink | null {
  const a = annotations.find((x) => x.name === name);
  return a === undefined ? null : KindLink.fromAnnotation(a, listArgument);
}

/** The `@NoArtifact` verdict carried by `annotations`, or `null`. */
function noArtifactLinkOf(annotations: SpecAnnotation[]): NoArtifactLink | null {
  const a = annotations.find((x) => x.name === 'NoArtifact');
  return a === undefined ? null : NoArtifactLink.fromAnnotation(a);
}

/** A single field of a {@link SpecClass}. */
export class SpecField {
  name: string;
  kind: SpecFieldKindValue;
  doc: string | null;
  help: string | null;
  /**
   * The `@Headline(text)` default headline (YRD4), or `null`. Render
   * precedence: stored headline > this default > name derivation.
   */
  headline: string | null;
  sectionId: string | null;
  sectionIdPattern: string | null;
  serializationOrder: number | null;
  elementType: string | null;
  elementIsComplex: boolean;
  min: number | null;
  contentType: string | null;
  sectionType: string | null;
  enumType: string | null;
  enumValues: string[];
  type: string | null;
  formFields: FormFieldSpec[];
  annotations: SpecAnnotation[];

  constructor(props: {
    name: string;
    kind: SpecFieldKindValue;
    doc?: string | null;
    help?: string | null;
    headline?: string | null;
    sectionId?: string | null;
    sectionIdPattern?: string | null;
    serializationOrder?: number | null;
    elementType?: string | null;
    elementIsComplex?: boolean;
    min?: number | null;
    contentType?: string | null;
    sectionType?: string | null;
    enumType?: string | null;
    enumValues?: string[];
    type?: string | null;
    formFields?: FormFieldSpec[];
    annotations?: SpecAnnotation[];
  }) {
    this.name = props.name;
    this.kind = props.kind;
    this.doc = props.doc != null ? props.doc : null;
    this.help = props.help != null ? props.help : null;
    this.headline = props.headline != null ? props.headline : null;
    this.sectionId = props.sectionId != null ? props.sectionId : null;
    this.sectionIdPattern =
      props.sectionIdPattern != null ? props.sectionIdPattern : null;
    this.serializationOrder =
      props.serializationOrder != null ? props.serializationOrder : null;
    this.elementType = props.elementType != null ? props.elementType : null;
    this.elementIsComplex = Boolean(props.elementIsComplex || false);
    this.min = props.min != null ? props.min : null;
    this.contentType = props.contentType != null ? props.contentType : null;
    this.sectionType = props.sectionType != null ? props.sectionType : null;
    this.enumType = props.enumType != null ? props.enumType : null;
    this.enumValues = props.enumValues || [];
    this.type = props.type != null ? props.type : null;
    this.formFields = props.formFields || [];
    this.annotations = props.annotations || [];
  }

  static fromJson(j: any): SpecField {
    return new SpecField({
      name: j.name,
      kind: parseFieldKind(j.kind),
      doc: j.doc,
      help: j.help,
      headline: j.headline,
      sectionId: j.sectionId,
      sectionIdPattern: j.sectionIdPattern,
      serializationOrder:
        j.serializationOrder != null
          ? parseInt(j.serializationOrder, 10)
          : null,
      elementType: j.elementType,
      elementIsComplex: Boolean(j.elementIsComplex || false),
      min: j.min,
      contentType: j.contentType,
      sectionType: j.sectionType,
      enumType: j.enumType,
      enumValues: (j.enumValues || []).map((e: unknown) => String(e)),
      type: j.type,
      formFields: (j.formFields || []).map((e: any) => FormFieldSpec.fromJson(e)),
      annotations: SpecAnnotation.listFromJson(j.annotations),
    });
  }

  /** Whether expanding this field reveals further tree nodes. */
  get isExpandable(): boolean {
    return (
      this.kind === SpecFieldKind.LIST || this.kind === SpecFieldKind.COMPLEX
    );
  }

  annotation(name: string): SpecAnnotation | null {
    return this.annotations.find((a) => a.name === name) || null;
  }

  /**
   * Whether the annotation named `name` is present. For markers that carry no
   * arguments, presence *is* the whole statement.
   */
  hasAnnotation(name: string): boolean {
    return this.annotation(name) !== null;
  }

  /**
   * The `@CodeSpecKind` link, or `null` when this node carries no such
   * annotation. A field-level link overrides its class's routing for that field
   * alone. See {@link KindLink} for why absent and empty differ.
   */
  get codeSpecKind(): KindLink | null {
    return kindLinkOf(this.annotations, 'CodeSpecKind', 'kinds');
  }

  /**
   * The `@FollowUpKind` link, or `null` when this node carries no such
   * annotation — which downstream process(es) this subtree feeds instead of
   * becoming CodeSpecs code (`codespecs_mapping.md` §8.3).
   */
  get followUpKind(): KindLink | null {
    return kindLinkOf(this.annotations, 'FollowUpKind', 'processes');
  }

  /**
   * The `@NoArtifact` verdict, or `null` when this node carries no such
   * annotation — the recorded decision that the section produces nothing
   * downstream (`codespecs_mapping.md` §8.3).
   */
  get noArtifact(): NoArtifactLink | null {
    return noArtifactLinkOf(this.annotations);
  }

  /**
   * Every annotation named `name`, in source order. Distinct from
   * {@link annotation} because some annotations are repeatable.
   */
  annotationsNamed(name: string): SpecAnnotation[] {
    return this.annotations.filter((a) => a.name === name);
  }

  /**
   * The `@SyncedWith` sync, or `null` when this node carries none — a
   * `@DetailedIn` without one is "not declared yet", not "nothing shared".
   */
  get syncedWith(): SpecSync | null {
    return syncOf(this.annotations);
  }

  /** The `@SummaryOf` link of this member, or `null` when it carries none. */
  get summaryOf(): SpecSummaryOf | null {
    return summaryOfOf(this.annotations);
  }

  /**
   * The `@DerivedFrom` derivation of this member, or `null` when it carries
   * none.
   */
  get derivedFrom(): SpecDerivation | null {
    return derivedFromOf(this.annotations);
  }

  /**
   * Every `@ExtractsLinks` of this member, in source order; empty when it
   * carries none.
   */
  get extractsLinks(): SpecExtractsLinks[] {
    return extractsLinksOf(this.annotations);
  }

  /** The `@SameAs` copy of this member, or `null` when it carries none. */
  get sameAs(): SpecSameAs | null {
    return sameAsOf(this.annotations);
  }
}

/** A model class with its fields. */
export class SpecClass {
  name: string;
  sectionId: string | null;
  doc: string | null;
  help: string | null;
  /**
   * The class-level `@Headline(text)` default headline (YRD4), or `null`.
   * A field-level `@Headline` on the instantiating field wins over this.
   */
  headline: string | null;
  mapsTo: string | null;
  detailedIn: string | null;
  fields: SpecField[];
  annotations: SpecAnnotation[];

  constructor(props: {
    name: string;
    sectionId?: string | null;
    doc?: string | null;
    help?: string | null;
    headline?: string | null;
    mapsTo?: string | null;
    detailedIn?: string | null;
    fields?: SpecField[];
    annotations?: SpecAnnotation[];
  }) {
    this.name = props.name;
    this.sectionId = props.sectionId != null ? props.sectionId : null;
    this.doc = props.doc != null ? props.doc : null;
    this.help = props.help != null ? props.help : null;
    this.headline = props.headline != null ? props.headline : null;
    this.mapsTo = props.mapsTo != null ? props.mapsTo : null;
    this.detailedIn = props.detailedIn != null ? props.detailedIn : null;
    this.fields = props.fields || [];
    this.annotations = props.annotations || [];
  }

  static fromJson(j: any): SpecClass {
    return new SpecClass({
      name: j.name,
      sectionId: j.sectionId,
      doc: j.doc,
      help: j.help,
      headline: j.headline,
      mapsTo: j.mapsTo,
      detailedIn: j.detailedIn,
      fields: j.fields.map((e: any) => SpecField.fromJson(e)),
      annotations: SpecAnnotation.listFromJson(j.annotations),
    });
  }

  fieldNamed(name: string): SpecField | null {
    return this.fields.find((f) => f.name === name) || null;
  }

  /** Whether this class is the CodeSpecs projection root (`@CodeSpecsProjection`). */
  get isCodeSpecsProjection(): boolean {
    return this.hasAnnotation('CodeSpecsProjection');
  }

  annotation(name: string): SpecAnnotation | null {
    return this.annotations.find((a) => a.name === name) || null;
  }

  /**
   * Whether the annotation named `name` is present. For markers that carry no
   * arguments, presence *is* the whole statement.
   */
  hasAnnotation(name: string): boolean {
    return this.annotation(name) !== null;
  }

  /**
   * The `@CodeSpecKind` link, or `null` when this node carries no such
   * annotation. See {@link KindLink} for why absent and empty differ.
   */
  get codeSpecKind(): KindLink | null {
    return kindLinkOf(this.annotations, 'CodeSpecKind', 'kinds');
  }

  /**
   * The `@FollowUpKind` link, or `null` when this node carries no such
   * annotation — which downstream process(es) this subtree feeds instead of
   * becoming CodeSpecs code (`codespecs_mapping.md` §8.3).
   */
  get followUpKind(): KindLink | null {
    return kindLinkOf(this.annotations, 'FollowUpKind', 'processes');
  }

  /**
   * The `@NoArtifact` verdict, or `null` when this node carries no such
   * annotation — the recorded decision that the section produces nothing
   * downstream (`codespecs_mapping.md` §8.3).
   */
  get noArtifact(): NoArtifactLink | null {
    return noArtifactLinkOf(this.annotations);
  }

  /**
   * Every annotation named `name`, in source order. Distinct from
   * {@link annotation} because some annotations are repeatable.
   */
  annotationsNamed(name: string): SpecAnnotation[] {
    return this.annotations.filter((a) => a.name === name);
  }

  /**
   * The `@SyncedWith` sync, or `null` when this node carries none — a
   * `@DetailedIn` without one is "not declared yet", not "nothing shared".
   */
  get syncedWith(): SpecSync | null {
    return syncOf(this.annotations);
  }

  /** The `@SummaryOf` link of this member, or `null` when it carries none. */
  get summaryOf(): SpecSummaryOf | null {
    return summaryOfOf(this.annotations);
  }

  /**
   * The `@DerivedFrom` derivation of this member, or `null` when it carries
   * none.
   */
  get derivedFrom(): SpecDerivation | null {
    return derivedFromOf(this.annotations);
  }

  /**
   * Every `@ExtractsLinks` of this member, in source order; empty when it
   * carries none.
   */
  get extractsLinks(): SpecExtractsLinks[] {
    return extractsLinksOf(this.annotations);
  }

  /** The `@SameAs` copy of this member, or `null` when it carries none. */
  get sameAs(): SpecSameAs | null {
    return sameAsOf(this.annotations);
  }
}

/** A document root (a class carrying `@Document`). */
export class SpecRoot {
  type: string;
  title: string;
  sectionId: string | null;
  description: string | null;
  doc: string | null;

  constructor(props: {
    type: string;
    title: string;
    sectionId?: string | null;
    description?: string | null;
    doc?: string | null;
  }) {
    this.type = props.type;
    this.title = props.title;
    this.sectionId = props.sectionId != null ? props.sectionId : null;
    this.description = props.description != null ? props.description : null;
    this.doc = props.doc != null ? props.doc : null;
  }

  static fromJson(j: any): SpecRoot {
    return new SpecRoot({
      type: j.type,
      title: j.title,
      sectionId: j.sectionId != null ? j.sectionId : null,
      description: j.description != null ? j.description : null,
      doc: j.doc != null ? j.doc : null,
    });
  }
}

/** One day in milliseconds — the unit thresholds and ages are reported in. */
export const MILLIS_PER_DAY = 86400000;

/**
 * How old a snapshot may get before {@link SpecModel.checkStamp} calls it aged.
 *
 * A fortnight: long enough that a healthy working copy is never nagged, short
 * enough that structural feedback keyed to a snapshot's paths is not recorded
 * against a model that has moved past them.
 */
export const DEFAULT_MAX_SNAPSHOT_AGE_MS = 14 * MILLIS_PER_DAY;

/**
 * The generation-stamp timestamp grammar, spelled out rather than delegated to
 * `Date.parse`: `YYYY-MM-DDTHH:MM:SS`, an optional fractional part, and an
 * optional `Z` / `±HH:MM` / `±HHMM` offset.
 *
 * Every SOM runtime carries this same grammar. Delegating to each platform's
 * own parser would make the accepted set differ by language — several of the
 * nine have no date library at all — and a stamp that reads on one platform and
 * not another is exactly the divergence the shared corpus exists to catch.
 */
const STAMP_PATTERN =
  /^(\d{4})-(\d{2})-(\d{2})[Tt ](\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?(Z|z|[+-]\d{2}:?\d{2})?$/;

/**
 * The length of `month` in `year`, Gregorian. Used to reject a day that does
 * not exist rather than letting it roll into the next month: `Date.UTC` would
 * turn 31 February into 3 March, while several other SOM runtimes' date types
 * reject it outright — so the grammar rejects it everywhere.
 */
function daysInMonth(year: number, month: number): number {
  if (month !== 2) {
    return [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1];
  }
  const isLeap = year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0);
  return isLeap ? 29 : 28;
}

/**
 * Parses a generation-stamp timestamp to a UTC `Date`, or returns `null`.
 *
 * A timestamp carrying **no** zone is read as UTC. `new Date(string)` would
 * read it as the reader's local time, which would make a staleness verdict
 * depend on where the reader sits — a defect in its own right, and one the
 * other eight SOM runtimes could not mirror anyway (several have no timezone
 * database). Fixing the fallback here is what lets all nine agree.
 *
 * Anything outside the grammar — or carrying an out-of-range field — degrades
 * to `null` rather than throwing: an unreadable stamp is not worth failing a
 * whole model over.
 */
export function parseStampTimestamp(raw: string | null | undefined): Date | null {
  if (raw == null) {
    return null;
  }
  const m = STAMP_PATTERN.exec(String(raw).trim());
  if (m === null) {
    return null;
  }
  const year = parseInt(m[1], 10);
  const month = parseInt(m[2], 10);
  const day = parseInt(m[3], 10);
  const hour = parseInt(m[4], 10);
  const minute = parseInt(m[5], 10);
  const second = parseInt(m[6], 10);
  if (month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month)) {
    return null;
  }
  if (hour > 23 || minute > 59 || second > 59) {
    return null;
  }
  // Right-pad the fraction to milliseconds; a longer fraction is truncated.
  const millis = parseInt((m[7] || '').padEnd(3, '0').slice(0, 3), 10);
  let epochMs = Date.UTC(year, month - 1, day, hour, minute, second, millis);
  const zone = m[8];
  if (zone != null && zone !== 'Z' && zone !== 'z') {
    const digits = zone.slice(1).replace(':', '');
    const offsetMs =
      (parseInt(digits.slice(0, 2), 10) * 60 + parseInt(digits.slice(2), 10)) *
      60000;
    epochMs += zone[0] === '-' ? offsetMs : -offsetMs;
  }
  return new Date(epochMs);
}

/**
 * A stamp count as a number, or `null` when the key is absent.
 *
 * Absent must stay `null` rather than becoming `0`: a snapshot predating the
 * stamp keys would otherwise declare zero classes and read as corrupt.
 */
function optionalInt(raw: unknown): number | null {
  if (typeof raw !== 'number' || !Number.isFinite(raw)) {
    return null;
  }
  return Math.trunc(raw);
}

/**
 * The outcome of checking a loaded snapshot's generation stamp against its own
 * payload and against the clock — see {@link SpecModel.checkStamp}.
 *
 * The two findings are independent and can both hold at once: `isAged` says the
 * snapshot is probably behind the live model, while `countsDisagree` says the
 * file no longer describes itself correctly. Only the second is a defect in the
 * file.
 */
export class SpecModelStampCheck {
  /** How long ago the snapshot was generated, or null when it carries no
   * `generatedAt` (an older export, or a hand-built model). */
  ageMs: number | null;
  /** The threshold {@link ageMs} was judged against. */
  maxAgeMs: number;
  declaredClassCount: number | null;
  actualClassCount: number;
  declaredRootCount: number | null;
  actualRootCount: number;

  constructor(props: {
    ageMs: number | null;
    maxAgeMs: number;
    declaredClassCount: number | null;
    actualClassCount: number;
    declaredRootCount: number | null;
    actualRootCount: number;
  }) {
    this.ageMs = props.ageMs;
    this.maxAgeMs = props.maxAgeMs;
    this.declaredClassCount = props.declaredClassCount;
    this.actualClassCount = props.actualClassCount;
    this.declaredRootCount = props.declaredRootCount;
    this.actualRootCount = props.actualRootCount;
  }

  /** Whether the snapshot is older than {@link maxAgeMs}. Always false when it
   * carries no `generatedAt` — an unknown age is not evidence of a stale one. */
  get isAged(): boolean {
    return this.ageMs != null && this.ageMs > this.maxAgeMs;
  }

  /**
   * Whether the declared and actual class counts differ.
   *
   * An absent declaration is not a disagreement: older snapshots predate the
   * stamp keys, and reading absent as `0` would make every one of them look
   * corrupt.
   */
  get classCountDisagrees(): boolean {
    return (
      this.declaredClassCount != null &&
      this.declaredClassCount !== this.actualClassCount
    );
  }

  /** Whether the declared and actual root counts differ. Absent declarations
   * are ignored, as for {@link classCountDisagrees}. */
  get rootCountDisagrees(): boolean {
    return (
      this.declaredRootCount != null &&
      this.declaredRootCount !== this.actualRootCount
    );
  }

  /**
   * Whether either declared size disagrees with the payload.
   *
   * The exporter derives both counts *from* the payload it writes, so a
   * disagreement cannot arise from a normal export — it means the file was
   * edited or truncated afterwards.
   */
  get countsDisagree(): boolean {
    return this.classCountDisagrees || this.rootCountDisagrees;
  }

  /** Whether anything at all was found. */
  get isStale(): boolean {
    return this.isAged || this.countsDisagree;
  }

  /** The findings as ready-to-display sentences, empty when there are none.
   * The wording is identical in all nine runtimes. */
  get warnings(): string[] {
    const out: string[] = [];
    if (this.isAged) {
      const days = Math.trunc((this.ageMs as number) / MILLIS_PER_DAY);
      const threshold = Math.trunc(this.maxAgeMs / MILLIS_PER_DAY);
      out.push(
        `Snapshot is ${days} days old (threshold ${threshold} days) — the ` +
          'model may have moved on since it was exported.',
      );
    }
    if (this.classCountDisagrees) {
      out.push(
        `Stamp declares ${this.declaredClassCount} classes but the snapshot ` +
          `carries ${this.actualClassCount} — it was edited after export.`,
      );
    }
    if (this.rootCountDisagrees) {
      out.push(
        `Stamp declares ${this.declaredRootCount} document roots but the ` +
          `snapshot carries ${this.actualRootCount} — it was edited after ` +
          'export.',
      );
    }
    return out;
  }
}

/** The complete exported model. */
export class SpecModel {
  roots: SpecRoot[];
  classes: Map<string, SpecClass>;
  modelVersion: number;
  modelVersionLabel: string | null;
  /** When the snapshot was exported (UTC), or null when it carries no
   * `generatedAt` — an export predating the key, or a hand-built model. */
  generatedAt: Date | null;
  /** The *file format's* own version, distinct from {@link modelVersion} (which
   * model the snapshot describes). Null when undeclared. */
  metaSchemaVersion: number | null;
  /** The class count the snapshot declares, or null when undeclared. Kept
   * separate from `classes.size`: the declared value is what the exporter
   * recorded, the actual value is what survived to the reader, and comparing
   * them is the point ({@link checkStamp}). */
  classCount: number | null;
  /** The document-root count the snapshot declares, or null when undeclared. */
  rootCount: number | null;
  /** The canonical container class — the single true tree root, which is not
   * itself a document and so does not appear in {@link roots}. Null when the
   * model has no container (e.g. a synthetic export). */
  containerRoot: string | null;

  constructor(props: {
    roots: SpecRoot[];
    classes: Map<string, SpecClass>;
    modelVersion?: number;
    modelVersionLabel?: string | null;
    generatedAt?: Date | null;
    metaSchemaVersion?: number | null;
    classCount?: number | null;
    rootCount?: number | null;
    containerRoot?: string | null;
  }) {
    this.roots = props.roots;
    this.classes = props.classes;
    this.modelVersion = props.modelVersion != null ? props.modelVersion : 0;
    this.modelVersionLabel =
      props.modelVersionLabel != null ? props.modelVersionLabel : null;
    this.generatedAt = props.generatedAt != null ? props.generatedAt : null;
    this.metaSchemaVersion =
      props.metaSchemaVersion != null ? props.metaSchemaVersion : null;
    this.classCount = props.classCount != null ? props.classCount : null;
    this.rootCount = props.rootCount != null ? props.rootCount : null;
    this.containerRoot =
      props.containerRoot != null ? props.containerRoot : null;
  }

  /**
   * Checks the generation stamp against the payload and the clock.
   *
   * `now` is injectable so callers (and tests) can evaluate age against a fixed
   * instant instead of the wall clock.
   */
  checkStamp(
    options: { maxAgeMs?: number; now?: Date | null } = {},
  ): SpecModelStampCheck {
    const maxAgeMs =
      options.maxAgeMs != null ? options.maxAgeMs : DEFAULT_MAX_SNAPSHOT_AGE_MS;
    const moment = options.now != null ? options.now : new Date();
    return new SpecModelStampCheck({
      ageMs:
        this.generatedAt == null
          ? null
          : moment.getTime() - this.generatedAt.getTime(),
      maxAgeMs,
      declaredClassCount: this.classCount,
      actualClassCount: this.classes.size,
      declaredRootCount: this.rootCount,
      actualRootCount: this.roots.length,
    });
  }

  classNamed(name: string | null | undefined): SpecClass | null {
    if (name == null) {
      return null;
    }
    return this.classes.get(name) || null;
  }

  /**
   * Whether `root` is a **generation input** rather than an authored document.
   *
   * A generation input is an `@Document` root whose audience is a generator,
   * not a spec author: it projects existing Solution Blueprint sections into
   * the shape a downstream phase consumes. `D13CodeSpecsProjection` is the
   * only one today — it is `@CodeSpecKind`-driven, flat, locus-grouped, and
   * carries no document identity anybody would sit down and write.
   *
   * Derived from the class's `@CodeSpecsProjection()` marker, which the export
   * already carries losslessly in `classes[type].annotations`. Reading it here
   * keeps the classification single-sourced in the model — a consumer that
   * hard-coded the root's type name would silently misclassify the next
   * projection to be added.
   *
   * A root whose class is absent from {@link classes} (a synthetic or
   * truncated model) is *not* a generation input: an unknown class is not
   * evidence.
   */
  isGenerationInput(root: SpecRoot): boolean {
    return (
      this.classNamed(root.type)?.hasAnnotation('CodeSpecsProjection') ?? false
    );
  }

  /**
   * The `major.minor` version string used in the DocSpecs markdown declaration
   * (Dart / Python parity — mirrors Python's `SpecModel.model_version_string`).
   */
  get modelVersionString(): string {
    return somModelVersionString(this.modelVersion, this.modelVersionLabel);
  }

  /**
   * The document root whose {@link SpecRoot.type} equals `type` (SOM §21).
   *
   * Replaces the recurring `roots.find((r) => r.type === …)` boilerplate.
   * Throws a {@link TypeError} when no root carries that type — with a message
   * that names the missing type and the ones that do exist. A `TypeError` (the
   * argument-error class) marks a caller-supplied bad `type`, distinct from the
   * plain {@link Error} {@link SpecDocument.toMarkdown} throws for an ambiguous
   * document *state* (CS12-D3 split).
   */
  rootByType(type: string): SpecRoot {
    for (const r of this.roots) {
      if (r.type === type) {
        return r;
      }
    }
    throw new TypeError(
      `no document root with type '${type}' (have: ` +
        `${this.roots.map((r) => r.type).join(', ')})`,
    );
  }

  static fromJson(j: any): SpecModel {
    const classes = new Map<string, SpecClass>();
    for (const [name, value] of Object.entries(j.classes)) {
      classes.set(name, SpecClass.fromJson(value));
    }
    const roots = j.roots.map((e: any) => SpecRoot.fromJson(e));
    const label = j.modelVersionLabel;
    const container = j.containerRoot;
    return new SpecModel({
      roots,
      classes,
      modelVersion: parseInt(j.modelVersion || 0, 10) || 0,
      modelVersionLabel: label ? label : null,
      generatedAt: parseStampTimestamp(j.generatedAt),
      metaSchemaVersion: optionalInt(j.metaSchemaVersion),
      classCount: optionalInt(j.classCount),
      rootCount: optionalInt(j.rootCount),
      containerRoot: container ? container : null,
    });
  }
}

/**
 * Derives the `major.minor` DocSpecs version string from a model's integer
 * version and its optional free-form label (port of Python's
 * `som_model_version_string`).
 *
 * When the label's `+`-stripped core has at least two dot-separated integer
 * components, those become `major.minor`; otherwise the result is
 * `<major>.0`.
 */
export function somModelVersionString(
  major: number,
  label: string | null,
): string {
  if (label) {
    const core = label.split('+')[0].trim();
    const parts = core.split('.');
    if (parts.length >= 2) {
      const maj = parts[0].trim();
      const minor = parts[1].trim();
      if (/^[+-]?[0-9]+$/.test(maj) && /^[+-]?[0-9]+$/.test(minor)) {
        return `${parseInt(maj, 10)}.${parseInt(minor, 10)}`;
      }
    }
  }
  return `${major}.0`;
}

/**
 * Compares two version strings as `DerivedFrom.lookup(newest:)` orders
 * rows: split at `.`, `-` and `+`; two numeric parts compare as numbers,
 * any other pair as text; a version that is a prefix of the other is the
 * lower (`1.2` before `1.2.1`), and an empty value is lower than any other.
 * Answers a negative number, zero or a positive number.
 */
export function specCompareVersions(a: string, b: string): number {
  const x = a.trim(),
    y = b.trim();
  if (x === '' || y === '') return (x === '' ? 0 : 1) - (y === '' ? 0 : 1);
  const pa = x.split(/[.\-+]/),
    pb = y.split(/[.\-+]/);
  for (let i = 0; i < pa.length && i < pb.length; i++) {
    const na = _versionInt(pa[i]),
      nb = _versionInt(pb[i]);
    const c =
      na !== null && nb !== null
        ? _compareNumber(na, nb)
        : _compareCodeUnits(pa[i], pb[i]);
    if (c !== 0) return c;
  }
  return _compareNumber(pa.length, pb.length);
}

/**
 * Dart's `int.tryParse` on a version part: surrounding whitespace ignored,
 * decimal digits or a `0x` hex number, null outside the 64-bit range.
 */
function _versionInt(s: string): bigint | null {
  const t = s.trim();
  let v: bigint;
  if (/^[0-9]+$/.test(t)) v = BigInt(t);
  else if (/^0[xX][0-9a-fA-F]+$/.test(t)) v = BigInt(t);
  else return null;
  return v <= 0x7fffffffffffffffn ? v : null;
}

function _compareNumber(a: number | bigint, b: number | bigint): number {
  return a < b ? -1 : a > b ? 1 : 0;
}

/** Dart's `String.compareTo`: code-unit order. */
function _compareCodeUnits(a: string, b: string): number {
  return a < b ? -1 : a > b ? 1 : 0;
}
