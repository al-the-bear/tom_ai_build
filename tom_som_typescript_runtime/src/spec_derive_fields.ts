/**
 * deriveFields: the derived places of one document, written
 * (`tom_specs_model_rules.md` §9.7). A port of
 * `tom_som_dart_runtime/lib/src/spec_derive_fields.dart`.
 */

import { SpecChangeContext, SpecChangeWriter } from './release/spec_change_marks';
import { SpecDocument } from './spec_document';
import { specItemId, specRenamedPath, specRenumberLists } from './spec_list_order';
import { SpecLinkFix, SpecLinkValidator } from './spec_links_validator';
import { SpecModel } from './spec_model';
import { SpecReflection } from './spec_reflection';
import { generateListItemSectionId } from './spec_section_id';
import {
  K_SPEC_HEADLINE_FIELD,
  SpecReviewAnnotations,
  applyInlineMarksText,
  markChangeText,
} from './spec_review_annotations';
import {
  SpecValidationCode,
  SpecValidationError,
  specDerivedNumbers,
} from './spec_validator';

/** One place {@link deriveFields} wrote. */
export class SpecDeriveChange {
  /**
   * The step that wrote it: 1 (link ends and rows), 2 (derived values,
   * repeats, `@SameAs` copies), 3 (counts, products, ranks).
   */
  readonly step: number;
  /** `value` (a value written), `rowAdded`, `rowRemoved`. */
  readonly kind: string;
  /** The value's path, or the row's. */
  readonly path: string;
  /** The form field ({@link K_SPEC_HEADLINE_FIELD} for a headline), or null. */
  readonly field: string | null;
  /** The value before (for a row, empty). */
  readonly oldValue: string;
  /** The value after (for a row, empty). */
  readonly newValue: string;

  constructor(props: {
    step: number;
    kind: string;
    path: string;
    field?: string | null;
    oldValue?: string;
    newValue?: string;
  }) {
    this.step = props.step;
    this.kind = props.kind;
    this.path = props.path;
    this.field = props.field != null ? props.field : null;
    this.oldValue = props.oldValue ?? '';
    this.newValue = props.newValue ?? '';
  }

  /** The canonical JSON form. */
  toJson(): Record<string, unknown> {
    return {
      step: this.step,
      kind: this.kind,
      path: this.path,
      ...(this.field !== null ? { field: this.field } : {}),
      old: this.oldValue,
      new: this.newValue,
    };
  }
}

/** What {@link deriveFields} did. */
export class SpecDeriveResult {
  /** The document written: the one given, or its copy on a dry run. */
  readonly document: SpecDocument;
  /** Every place written, in the order written. */
  readonly changes: SpecDeriveChange[];
  /**
   * What it could not write, with the code: `unmarkable` (a change it cannot
   * mark exactly in a document under review, left as it was),
   * `derivedLookupMiss` (a lookup without exactly one row).
   */
  readonly unresolved: SpecValidationError[];
  /**
   * The list items it renumbered, old path → new: the document ends with
   * every list numbered `<list>-1 … <list>-n` (as its YAML reads back), so an
   * item that moved up after a removal, or a row it added, has a new path.
   * `changes` and `unresolved` name the new paths already; a caller holding
   * paths of its own carries them through this map.
   */
  readonly renamed: Map<string, string>;

  constructor(props: {
    document: SpecDocument;
    changes: SpecDeriveChange[];
    unresolved: SpecValidationError[];
    renamed?: Map<string, string>;
  }) {
    this.document = props.document;
    this.changes = props.changes;
    this.unresolved = props.unresolved;
    this.renamed = props.renamed ?? new Map();
  }

  /** The canonical JSON form (the document as its stores). */
  toJson(): Record<string, unknown> {
    return {
      changes: this.changes.map((c) => c.toJson()),
      unresolved: this.unresolved.map((e) => ({
        path: e.path,
        code: e.code,
        message: e.message,
      })),
      document: this.document.toJson(),
    };
  }
}

/**
 * Recomputes the derived places of `doc` (`tom_specs_model_rules.md` §9.7)
 * in three steps, each reading the result of the one before:
 *
 * 1. the missing `inverseOf` ends inside the document, the missing
 *    `@ExtractsLinks` rows in `generate` mode, and the stale generated rows
 *    removed (a link row left with no value at all goes too);
 * 2. `@DerivedFrom` values and lists, `@SummaryOf` `repeats`, and every
 *    `@SameAs` copy from its holder;
 * 3. `countOf`, `productOf` and `rankOf`.
 *
 * Then each `@SameAs` copy's lists take their holder's order, and the
 * document's lists are numbered `<list>-1 … <list>-n`, so the result is the
 * document its YAML reads back as (SOM §12); the paths it reports are the new
 * ones, and {@link SpecDeriveResult.renamed} maps the old.
 *
 * `marked` (default true; a document under review) writes every change as
 * inline marks (SOM §11.9.3) attributed to `author` at `at`, and reads values
 * as proposed (pending marks accepted). Without it values are written plain.
 * A change it cannot mark exactly is left as it was and listed as
 * `unmarkable`. It never writes another document. A second run right after
 * the first writes nothing. `dryRun` works on a copy.
 * `proposeUnbackedRows` (default true): a stored reference list naming ids no
 * source row gives keeps its value and gets the missing rows proposed;
 * without it no row is proposed, the value is left as it is and the ids are
 * listed in {@link SpecDeriveResult.unresolved} (`derivedValueUnbacked`) —
 * except an id a row of `baseline` gave: the caller removed that row, and the
 * value follows the rows (as after `backfill` has levelled them from the
 * document that holds them).
 *
 * `scope` (paths): only places at or below one of them are written, the
 * derived numbers included; a derivation outside stays as it is.
 *
 * `readProposed` (default `marked`): values holding pending review marks
 * are read with the marks accepted, as proposed, else with them rejected.
 *
 * `changes` (a release in work, SOM §11.9.3 *Release change marks*): the
 * derivation runs plain on the release's view of the document
 * ({@link SpecChangeWriter.releaseView}), reading the review marks still
 * pending as proposed — what the document set's scan reports as
 * `derivedChangePending` —, and every change is written as release change
 * marks of the context's items, attributed to its author and time
 * ({@link SpecChangeWriter.adopt}); `marked`, `author` and `at` then do not
 * apply to the marks (`at` still dates generated ids). A place that follows
 * the revision history — derived by a lookup with `newest`, the header's
 * version, date and author — is written plain instead: the revision entry it
 * follows is the change of record.
 */
export function deriveFields(
  model: SpecModel,
  doc: SpecDocument,
  options: {
    marked?: boolean;
    author?: string | null;
    at?: string | null;
    dryRun?: boolean;
    proposeUnbackedRows?: boolean;
    baseline?: SpecDocument | null;
    scope?: Iterable<string> | null;
    changes?: SpecChangeContext | null;
    readProposed?: boolean;
  } = {},
): SpecDeriveResult {
  let target = doc;
  if (options.dryRun === true) {
    target = new SpecDocument();
    target.loadJson(doc.toJson());
  }
  const changes = options.changes ?? null;
  if (changes !== null) {
    const writer = new SpecChangeWriter(target, changes, { model });
    const before = SpecChangeWriter.releaseView(target, { model });
    const view = new SpecDocument();
    view.loadJson(before.toJson());
    const r = deriveFields(model, view, {
      marked: false,
      readProposed: true,
      at: options.at ?? null,
      proposeUnbackedRows: options.proposeUnbackedRows,
      baseline: options.baseline ?? null,
      scope: options.scope ?? null,
    });
    // A place that follows the revision history (a lookup with `newest`,
    // the header's version, date and author) is written plain: the revision
    // entry it follows is the change of record, and no change item made it.
    const history = new SpecLinkValidator(model, view, {
      readProposed: true,
    }).run().historyPlaces;
    for (const c of r.changes) {
      if (c.field === null || !history.has(`${c.path}#${c.field}`)) {
        continue;
      }
      const value = view.formField(c.path, c.field) ?? '';
      target.setFormField(c.path, c.field, value);
      before.setFormField(c.path, c.field, value);
    }
    if (r.changes.length > 0 || r.renamed.size > 0) {
      writer.adopt(view, { view: before, renamed: r.renamed });
    }
    return new SpecDeriveResult({
      document: target,
      changes: r.changes,
      unresolved: r.unresolved,
      renamed: r.renamed,
    });
  }
  const d = new _Deriver(
    model,
    target,
    options.marked !== false,
    options.author ?? null,
    options.at ?? null,
  );
  d.readProposed = options.readProposed ?? options.marked !== false;
  d.proposeUnbackedRows = options.proposeUnbackedRows !== false;
  d.scope = options.scope != null ? Array.from(options.scope) : null;
  if (options.baseline != null && !d.proposeUnbackedRows) {
    d.baselineValues = new SpecLinkValidator(model, options.baseline, {
      readProposed: d.readProposed,
    }).run().derivedValues;
  }
  d.run();
  const renamed = d.renumber();
  return new SpecDeriveResult({
    document: target,
    changes:
      renamed.size === 0
        ? d.changes
        : d.changes.map(
            (c) =>
              new SpecDeriveChange({
                step: c.step,
                kind: c.kind,
                path: specRenamedPath(renamed, c.path),
                field: c.field,
                oldValue: c.oldValue,
                newValue: c.newValue,
              }),
          ),
    unresolved:
      renamed.size === 0
        ? d.unresolved
        : d.unresolved.map(
            (e) => new SpecValidationError(specRenamedPath(renamed, e.path), e.code, e.message),
          ),
    renamed,
  });
}

function _sorted(values: Iterable<string>): string[] {
  return Array.from(values).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
}

class _Deriver {
  readonly api: SpecReviewAnnotations;
  readonly changes: SpecDeriveChange[] = [];
  readonly unresolved: SpecValidationError[] = [];
  private readonly _unresolvedKeys = new Set<string>();

  constructor(
    readonly model: SpecModel,
    readonly doc: SpecDocument,
    readonly marked: boolean,
    readonly author: string | null,
    readonly at: string | null,
  ) {
    const fixed = at;
    this.api = new SpecReviewAnnotations(doc, {
      clock: fixed === null ? null : () => fixed,
    });
  }

  /** See {@link deriveFields}' `readProposed`. */
  readProposed = true;

  /** See {@link deriveFields}' `proposeUnbackedRows`. */
  proposeUnbackedRows = true;

  /** The derived values of {@link deriveFields}' `baseline`, by `<path>#<field>`. */
  baselineValues: Map<string, string> | null = null;

  /** See {@link deriveFields}' `scope`; null: everywhere. */
  scope: string[] | null = null;

  private _inScope(path: string): boolean {
    return this.scope === null || this.scope.some((s) => path === s || path.startsWith(`${s}/`));
  }

  private _check(): SpecLinkValidator {
    return new SpecLinkValidator(this.model, this.doc, {
      readProposed: this.readProposed,
      proposeUnbackedRows: this.proposeUnbackedRows,
      baselineValues: this.baselineValues,
    }).run();
  }

  run(): void {
    // Step 1: link ends and rows. Removals first, so a row removed and a row
    // added for the same id do not cancel out.
    let v = this._check();
    const step1 = v.fixes.filter((f) => f.step === 1);
    for (const f of step1.filter((f) => f.kind === 'removeRow')) {
      if (!this._inScope(f.path)) {
        continue;
      }
      this._removeRow(1, f.path, f.empty);
    }
    for (const f of step1.filter((f) => f.kind !== 'removeRow')) {
      this._apply(f, v);
    }
    // A row step 1 added may need rows of its own — the other end of a
    // symmetric row proposed for an unbacked derived id: the additions again
    // until nothing moves. Removals are not repeated: a row whose values are
    // proposed for deletion reads as empty and must stay for the review.
    for (let round = 0; round < 4; round++) {
      const before = this.changes.length;
      v = this._check();
      for (const f of v.fixes.filter((f) => f.step === 1 && f.kind !== 'removeRow')) {
        this._apply(f, v);
      }
      if (this.changes.length === before) {
        break;
      }
    }

    // Step 2: derived values and lists, then (reading them) the repeats and
    // the copies; again until nothing moves, which DERIVE-ACYCLIC bounds.
    for (let round = 0; round < 4; round++) {
      v = this._check();
      const before = this.changes.length;
      for (const f of v.fixes.filter((f) => f.step === 2 && f.kind !== 'copy')) {
        this._apply(f, v);
      }
      v = this._check();
      for (const f of v.fixes.filter((f) => f.kind === 'copy')) {
        this._apply(f, v);
      }
      if (this.changes.length === before) {
        break;
      }
    }
    for (const e of v.errors) {
      if (
        e.code === SpecValidationCode.DERIVED_LOOKUP_MISS ||
        (!this.proposeUnbackedRows &&
          e.code === SpecValidationCode.DERIVED_VALUE_UNBACKED &&
          this._inScope(e.path))
      ) {
        this._unresolved(e);
      }
    }

    // Step 3: counts, products, ranks.
    for (const n of specDerivedNumbers(this.model, this.doc, { readProposed: this.readProposed })) {
      if (!this._inScope(n.path)) {
        continue;
      }
      this._write(3, n.path, n.field, n.value);
    }
  }

  /**
   * Puts each `@SameAs` copy's lists in its holder's order and numbers the
   * document's lists positionally, when it changed anything or a copy's order
   * differs; answers the item paths renamed.
   */
  renumber(): Map<string, string> {
    const doc = this.doc;
    const refl = new SpecReflection(this.model);
    const orders = new Map<string, string[]>();
    const isItem = (path: string): boolean => {
      const dash = path.lastIndexOf('-');
      return dash > 0 && doc.listItems(path.substring(0, dash)).includes(path);
    };
    for (const [copy, holder] of this._check().sameAsPairs()) {
      // A copy's list → its holder's list, matching items by id on the way.
      const holderOf = (copyList: string): string | null => {
        let c = copy;
        let h = holder;
        for (const seg of copyList.substring(copy.length + 1).split('/')) {
          c = `${c}/${seg}`;
          if (!isItem(c)) {
            h = `${h}/${seg}`;
            continue;
          }
          const id = specItemId(refl, doc, c);
          const list = `${h}/${seg.substring(0, seg.lastIndexOf('-'))}`;
          const match = doc.listItems(list).find((i) => specItemId(refl, doc, i) === id);
          if (match === undefined) {
            return null;
          }
          h = match;
        }
        return h;
      };
      for (const list of Array.from(doc.listPaths)) {
        if (!list.startsWith(`${copy}/`)) {
          continue;
        }
        const theirs = holderOf(list);
        if (theirs === null) {
          continue;
        }
        const rank = new Map<string, number>();
        doc.listItems(theirs).forEach((item, i) => rank.set(specItemId(refl, doc, item), i));
        const items = doc.listItems(list);
        const rankOf = (item: string): number => rank.get(specItemId(refl, doc, item)) ?? rank.size;
        const order = [...items].sort((a, b) => {
          const ra = rankOf(a);
          const rb = rankOf(b);
          return ra !== rb ? ra - rb : items.indexOf(a) - items.indexOf(b);
        });
        if (order.some((x, i) => x !== items[i])) {
          orders.set(list, order);
        }
      }
    }
    if (this.changes.length === 0 && orders.size === 0) {
      return new Map();
    }
    return specRenumberLists(this.model, doc, orders);
  }

  private _unresolved(e: SpecValidationError): void {
    const key = `${e.code} ${e.path} ${e.message}`;
    if (!this._unresolvedKeys.has(key)) {
      this._unresolvedKeys.add(key);
      this.unresolved.push(e);
    }
  }

  // --- the writes ----------------------------------------------------------

  private _get(path: string, field: string | null): string {
    const v =
      field === K_SPEC_HEADLINE_FIELD
        ? this.doc.headline(path)
        : field === null
          ? this.doc.content(path)
          : this.doc.formField(path, field);
    return v ?? '';
  }

  private _setPlain(path: string, field: string | null, value: string): void {
    if (field === K_SPEC_HEADLINE_FIELD) {
      this.doc.setHeadline(path, value);
    } else if (field === null) {
      this.doc.setContent(path, value);
    } else {
      this.doc.setFormField(path, field, value);
    }
  }

  /**
   * Writes `value` at `path` / `field`: plainly, or marked against the value
   * there (compared from its original, so a change already proposed is not
   * proposed again).
   */
  private _write(step: number, path: string, field: string | null, value: string): void {
    const current = this._get(path, field);
    if (!this.marked) {
      const reading = this.readProposed ? applyInlineMarksText(current, { accept: true }) : current;
      if (reading.trim() === value.trim()) {
        return;
      }
      this._setPlain(path, field, value);
    } else {
      if (applyInlineMarksText(current, { accept: true }).trim() === value.trim()) {
        return;
      }
      const original = applyInlineMarksText(current, { accept: false });
      if (!markChangeText(original, value).exact) {
        this._unresolved(
          new SpecValidationError(
            path,
            SpecValidationCode.UNMARKABLE,
            `${field === null ? 'the content' : `form field "${field}"`} ` +
              `would become "${value}", a change that cannot be marked ` +
              'exactly; it is left for the agent',
          ),
        );
        return;
      }
      this.api.setMarked({ path, field, text: value, author: this.author, at: this.at });
    }
    const now = this._get(path, field);
    if (now !== current) {
      this.changes.push(
        new SpecDeriveChange({ step, kind: 'value', path, field, oldValue: current, newValue: now }),
      );
    }
  }

  private _addRow(
    step: number,
    list: string,
    values: Record<string, string>,
    sectionId: string | null = null,
  ): void {
    const item = this.doc.addListItem(list, sectionId ?? this._newId(list));
    this.changes.push(new SpecDeriveChange({ step, kind: 'rowAdded', path: item }));
    for (const [k, value] of Object.entries(values)) {
      const hash = k.indexOf('#');
      const rel = hash < 0 ? k : k.substring(0, hash);
      const field = hash < 0 ? null : k.substring(hash + 1);
      this._write(step, `${item}/${rel}`, field, value);
    }
    this._reportRequiredGaps(item);
  }

  /**
   * The required fields of a row it added that no source gives: listed in
   * `unresolved` (`missingRequiredField`), so the agent fills them rather
   * than the row failing the required-fields check unexplained.
   */
  private _reportRequiredGaps(item: string): void {
    const refl = new SpecReflection(this.model);
    for (const form of _sorted(this.doc.formPaths)) {
      if (!form.startsWith(`${item}/`)) {
        continue;
      }
      const res = refl.resolve(form);
      const field = res !== null ? res.field : null;
      if (field === null) {
        continue;
      }
      for (const ff of field.formFields) {
        if (!ff.required) {
          continue;
        }
        if ((this.doc.formField(form, ff.name) ?? '').trim() !== '') {
          continue;
        }
        this._unresolved(
          new SpecValidationError(
            form,
            SpecValidationCode.MISSING_REQUIRED_FIELD,
            `form field "${ff.name}" is required, but no source gives it ` +
              'for the row deriveFields added: fill it',
          ),
        );
      }
    }
  }

  /**
   * The id a row added to `list` stores: the list's generated id
   * (`<prefix><two-letter date><n>`, dated `at`, else today), which no
   * position can mean — an anonymous item would take the positional id
   * `<prefix><position>`, which a sibling may store already and which a
   * later insert moves; null for a list without a section-id pattern.
   */
  private _newId(list: string): string | null {
    const refl = new SpecReflection(this.model);
    const res = refl.resolve(list);
    const pattern = res !== null && res.field !== null ? res.field.sectionIdPattern : null;
    if (pattern === null || pattern === undefined) {
      return null;
    }
    const day = this.at !== null && this.at.length >= 10 ? this.at.substring(0, 10) : null;
    const m = day === null ? null : /^(\d{4})-(\d{2})-(\d{2})$/.exec(day);
    let month = m === null ? 0 : parseInt(m[2], 10);
    let dayOfMonth = m === null ? 0 : parseInt(m[3], 10);
    if (month < 1 || month > 12 || dayOfMonth < 1 || dayOfMonth > 31) {
      const now = new Date();
      month = now.getMonth() + 1;
      dayOfMonth = now.getDate();
    }
    return generateListItemSectionId(
      pattern,
      month,
      dayOfMonth,
      this.doc.listItems(list).map((i) => specItemId(refl, this.doc, i)),
    );
  }

  private _removeRow(step: number, row: string, empty = false): void {
    if (!this.marked || empty) {
      if (!this.doc.removeListItem(row)) {
        return;
      }
      this.changes.push(new SpecDeriveChange({ step, kind: 'rowRemoved', path: row }));
      return;
    }
    // Under review: every value of the row is proposed for deletion; once
    // accepted, the empty row goes with the next run.
    const before = this.changes.length;
    const under = (p: string): boolean => p === row || p.startsWith(`${row}/`);
    for (const p of _sorted(this.doc.contentPaths)) {
      if (under(p)) {
        this._write(step, p, null, '');
      }
    }
    for (const p of _sorted(this.doc.formPaths)) {
      if (!under(p)) {
        continue;
      }
      for (const f of _sorted(this.doc.formFieldNames(p))) {
        this._write(step, p, f, '');
      }
    }
    if (this.changes.length > before) {
      this.changes.splice(
        before,
        0,
        new SpecDeriveChange({ step, kind: 'rowRemoved', path: row }),
      );
    }
  }

  private _apply(f: SpecLinkFix, v: SpecLinkValidator): void {
    if (!this._inScope(f.path)) {
      return;
    }
    switch (f.kind) {
      case 'set':
        this._write(f.step, f.path, f.field, f.value!);
        return;
      case 'append': {
        const ids = SpecLinkValidator.ids(v.formValue(f.path, f.field!));
        if (ids.includes(f.value!)) {
          return;
        }
        this._write(f.step, f.path, f.field, [...ids, f.value!].join(', '));
        return;
      }
      case 'addRow':
        this._addRow(f.step, f.path, f.values!);
        return;
      case 'removeRow':
        this._removeRow(f.step, f.path, f.empty);
        return;
      case 'list':
        this._applyList(f, v);
        return;
      case 'copy':
        this._applyCopy(f.path, f.holder!, v);
        return;
    }
  }

  /**
   * Makes the list hold one element per wanted tuple: elements matching no
   * tuple removed, tuples matching no element added.
   */
  private _applyList(f: SpecLinkFix, v: SpecLinkValidator): void {
    const tuples = f.tuples!;
    const places = tuples.length === 0 ? [] : Object.keys(tuples[0]);
    const key = (t: Record<string, string>): string => places.map((p) => t[p]).join(' | ');
    const wanted = tuples.map(key);
    const keep: string[] = [];
    for (const el of this.doc.listItems(f.path).slice()) {
      const t: Record<string, string> = {};
      for (const p of places) {
        t[p] = v.placeValue(p, el);
      }
      const k = key(t);
      const i = wanted.indexOf(k);
      if (i < 0) {
        this._removeRow(2, el);
      } else {
        wanted.splice(i, 1);
        keep.push(k);
      }
    }
    for (const t of tuples) {
      const k = key(t);
      const ki = keep.indexOf(k);
      if (ki >= 0) {
        keep.splice(ki, 1);
        continue;
      }
      const values: Record<string, string> = {};
      const probe = `${f.path}-0`;
      for (const p of places) {
        const r = v.at(p, probe);
        if (r === null) {
          continue;
        }
        const rel = r.path.substring(probe.length + 1);
        values[r.field === null ? rel : `${rel}#${r.field}`] = t[p];
      }
      this._addRow(2, f.path, values);
    }
  }

  /**
   * Fills the copy at `copy` from its `holder`: every value and element the
   * holder has and the copy lacks. A value the copy holds already, and an
   * element only the copy holds, stay as they are.
   */
  private _applyCopy(copy: string, holder: string, v: SpecLinkValidator): void {
    const theirs = v.subtree(holder);
    const mine = v.subtree(copy);
    const doc = this.doc;
    const pathIn = (rel: string, create: boolean): string | null => {
      let cur = copy;
      if (rel === '') {
        return cur;
      }
      for (const seg of rel.split('/')) {
        const bracket = seg.indexOf('[');
        if (bracket < 0) {
          cur = `${cur}/${seg}`;
          continue;
        }
        const list = `${cur}/${seg.substring(0, bracket)}`;
        const id = seg.substring(bracket + 1, seg.length - 1);
        const found = doc.listItems(list).find((i) => v.itemId(i) === id);
        if (found !== undefined) {
          cur = found;
        } else if (!create) {
          return null;
        } else {
          cur = doc.addListItem(list, id);
          v.itemIds.set(cur, id);
          this.changes.push(new SpecDeriveChange({ step: 2, kind: 'rowAdded', path: cur }));
        }
      }
      return cur;
    };

    const split = (key: string): [string, string | null] | null => {
      const kind = key[0];
      const body = key.substring(2);
      switch (kind) {
        case 'f':
          return [body.substring(0, body.indexOf('#')), body.substring(body.indexOf('#') + 1)];
        case 'c':
          return [body, null];
        case 'h':
          return [body, K_SPEC_HEADLINE_FIELD];
        default:
          return null;
      }
    };

    // The copy is filled, never overwritten: a place it holds a value at,
    // or an element only it holds, may be the newer side (the Blueprint
    // ahead of its holder); the validator reports it (`sameAsMismatch`).
    for (const k of _sorted(theirs.keys())) {
      if (k.startsWith('i:')) {
        pathIn(k.substring(2), true);
        continue;
      }
      if (mine.has(k)) {
        continue;
      }
      const s = split(k);
      if (s === null) {
        continue;
      }
      const path = pathIn(s[0], true);
      if (path === null) {
        continue;
      }
      this._write(2, path, s[1], theirs.get(k)!.value);
    }
  }
}
