'use strict';

/**
 * Validates a concrete {@link SpecDocument}'s values against a {@link SpecModel}
 * via the {@link SpecReflection} resolver — a faithful port of
 * `tom_som_dart_runtime/lib/src/spec_validator.dart` (and `spec_validator.py`).
 *
 * The check is over the values a document *holds*: every set path must resolve to
 * a node of a compatible kind, every form sub-key must name a real form field,
 * and every populated list must meet its `@Min` item count. Schema completeness
 * (mandatory-but-absent nodes) is a separate concern and is not reported here.
 */

const { SpecFieldKind } = require('./spec_model');
const { specPathJoin } = require('./spec_paths');
const { SpecNodeKind, SpecReflection } = require('./spec_reflection');
const { K_SECTION_ID_SLOT, effectiveListItemSectionId } = require('./spec_section_id');
const {
  applyInlineMarksText,
  hasReleaseChangeMarks,
  stripAnnotationsText,
} = require('./spec_review_annotations');
const {
  SpecEmbeddedContent,
  checkEmbeddedStored,
  specEmbeddedSectionId,
} = require('./spec_embedded');
const { SpecSchemaResolver } = require('./spec_json_schema');
const { changesProblem } = require('./release/spec_change_items');
const { specReferenceAliases } = require('./spec_reference_aliases');
const { SpecPlaceFilter } = require('./spec_place');
const {
  somFormatDouble,
  somIsTypedField,
  somScalarBase,
  somTypedReading,
  somTypedTextReadable,
} = require('./spec_typed_values');
const { K_SPEC_STANDARD_EMITTERS } = require('./spec_generation_units');
const { specProseReferences, specFieldIsEmbedded } = require('./spec_value_markdown');

/** Why a single value in a document is invalid against the model. */
const SpecValidationCode = Object.freeze({
  DANGLING_PATH: 'danglingPath',
  KIND_MISMATCH: 'kindMismatch',
  UNKNOWN_FORM_FIELD: 'unknownFormField',
  MIN_ITEMS: 'minItems',
  /**
   * A `@OneOf` container carries a case-bound subsection that the chosen
   * discriminator value does not select, or more than one subsection for the
   * chosen case (`codespecs_mapping.md` §8.2).
   */
  ONE_OF_CASE_MISMATCH: 'oneOfCaseMismatch',
  /**
   * A reference form field (`FormFieldSpec.refersTo`) holds an id that no entry
   * of any of its target registries declares.
   */
  DANGLING_REFERENCE: 'danglingReference',
  /**
   * A form field whose model type is an enum holds a token the enum does not
   * declare. The typed read is forgiving (an unknown token answers null), and a
   * document is loaded far more often than it is written through a setter, so
   * without this the value is simply dropped. An **empty** value is absence,
   * not a bad value, and is not reported.
   */
  ENUM_VALUE_UNKNOWN: 'enumValueUnknown',
  /**
   * A form field that states a count (`Field.countOf`) holds a number that is
   * not the number of entries the document holds, or no whole number at all
   * (vsctsa43). A total kept by hand drifts from the list it describes the
   * first time the list changes and the total does not.
   */
  COUNT_MISMATCH: 'countMismatch',
  /**
   * A typed field (`int`, `double`, `num` or `bool`) — a form field or a scalar
   * leaf — holds text its type cannot read (`lots` in an `int`). The typed read
   * refuses such text and the setters refuse to store it, but a document edited
   * by hand or by another tool can still carry it; this is where it is
   * reported. Empty text is absence, not a bad value, and is not reported.
   */
  VALUE_TYPE_MISMATCH: 'valueTypeMismatch',
  /**
   * A form field whose value is derived from other fields — a product
   * (`Field.productOf`) or a rank by a sibling field (`Field.rankOf`) — holds
   * a value the fields it is derived from do not give, or no number at all
   * (uamtc10). A risk score kept by hand drifts the first time probability or
   * impact changes and the score does not.
   */
  DERIVED_VALUE_MISMATCH: 'derivedValueMismatch',
  /**
   * A form the document holds leaves a `required` field empty (uamtc16).
   *
   * Checked for every form instance that holds at least one field value — a
   * class-level form, a form declared on a section member, in a list item or
   * not — so an absent form is absence, not an incomplete one. The schema
   * tier checks class-level forms of the rendition only; this is the check
   * that reaches every form.
   */
  MISSING_REQUIRED_FIELD: 'missingRequiredField',
  /**
   * A reference field that holds one id (no `Field.multiple`) holds a
   * comma-separated list (uamtc17). A field meant for one reference must not
   * silently hold several; each id of the list is still resolved, so a
   * dangling one is a `danglingReference` as well.
   */
  MULTIPLE_REFERENCES: 'multipleReferences',
  /**
   * A comment or question block sits inside a form field's value (SOM
   * §11.9.4); it belongs in the form's preamble, above the first field.
   */
  ANNOTATION_MISPLACED: 'annotationMisplaced',
  /**
   * An annotation does not follow the notation (SOM §11.9.5): an unclosed or
   * nested inline mark, a substitution without `~>`, a comment id that is not
   * `C-<n>`, a question header that is not `**❓ <ID> — <topic>:**`, or a
   * question or answer inside a comment block.
   */
  ANNOTATION_MALFORMED: 'annotationMalformed',
  /** A comment or question id is used more than once in one document. */
  DUPLICATE_ANNOTATION_ID: 'duplicateAnnotationId',
  /**
   * A section's `units` (SOM §11.2) names an id no generation-unit entry of
   * the document declares.
   */
  UNKNOWN_UNIT: 'unknownUnit',
  /**
   * A section carries `units`, but neither its class nor any class reachable
   * beneath it routes anything to CodeSpecs (`@CodeSpecKind`), so the units
   * would place nothing.
   */
  UNITS_UNROUTED: 'unitsUnrouted',
  /** Two generation-unit entries declare one `unitId`; reported at the second. */
  DUPLICATE_UNIT_ID: 'duplicateUnitId',
  /**
   * A generation-unit entry names neither a `deploymentTarget` nor a
   * `component`, so it builds nothing.
   */
  UNIT_BUILDS_NOTHING: 'unitBuildsNothing',
  /**
   * A generation-unit mapping's `area` is not an area code (`CE-` followed by
   * capital letters).
   */
  UNIT_AREA_MALFORMED: 'unitAreaMalformed',
  /**
   * A generation-unit emitter names no standard emitter
   * (`K_SPEC_STANDARD_EMITTERS`: `openapi`, `jsonschema`, `icu`, `asyncapi`, `markdown`).
   */
  UNIT_EMITTER_UNKNOWN: 'unitEmitterUnknown',
  /**
   * A section's heading change ids (SOM §11.2 `changes`, the YAML `changes:`
   * key of SOM §12.3) are not a list of change items — an empty item, an item
   * with a space, an item that is neither `CHI-ITEM-<n>` nor
   * `<version>:CHI-ITEM-<n>` — or name one item twice (SOM §11.9.5). That each
   * names an item of the release is the `PRM`'s check (`releaseChecks`,
   * `prmUnnamedChange`).
   */
  CHANGES_MALFORMED: 'changesMalformed',
  /**
   * A change-item token `{#…}` (SOM §11.9.3, a release change mark) with no
   * insert, delete or substitute mark — and its attribution token — directly
   * before it (SOM §11.9.5). Only a token naming a change item is read as
   * one: `{#n1}` is the reading notation's id attribute.
   */
  CHANGE_TOKEN_WITHOUT_MARK: 'changeTokenWithoutMark',
  /**
   * A change-item token that does not read as a comma-separated list of
   * items: empty, an empty item, or a space (SOM §11.9.5).
   */
  CHANGE_TOKEN_MALFORMED: 'changeTokenMalformed',
  /**
   * An item of a change-item token that is neither `CHI-ITEM-<n>` nor
   * `<version>:CHI-ITEM-<n>` (SOM §11.9.5).
   */
  CHANGE_ITEM_INVALID: 'changeItemInvalid',

  // The link checks of one document (`validateLinks`,
  // `tom_specs_model_rules.md` §9.7). A stored derived value its sources do
  // not give is reported as `derivedValueMismatch` above.

  /** A `@DerivedFrom.lookup` finds no row for its key, or more than one. */
  DERIVED_LOOKUP_MISS: 'derivedLookupMiss',
  /**
   * A stored reference list derived by `@DerivedFrom.rows` names ids that
   * none of its source rows give (uamsau3): the value holds what the rows
   * lack, so deriving it would drop those ids. Reported instead of
   * `derivedValueMismatch`, with the ids. `deriveFields` leaves the value and
   * proposes one source row per id, typed by the derivation's `where`; a row
   * whose direction is wrong is rejected and the id removed from the value.
   */
  DERIVED_VALUE_UNBACKED: 'derivedValueUnbacked',
  /**
   * A list derived by `@DerivedFrom.rows` with `map` (one item per source
   * row) lacks the item a source row gives (uamsau3); reported at the list,
   * once per row. `deriveFields` adds the item.
   */
  DERIVED_ITEM_MISSING: 'derivedItemMissing',
  /**
   * An item of a list derived by `@DerivedFrom.rows` with `map` that no
   * source row gives (uamsau3); reported at the item, which keeps its own
   * subsections. `deriveFields` proposes its deletion (marked): a reviewer
   * who rejects it adds the row the item stands for.
   */
  DERIVED_ITEM_UNBACKED: 'derivedItemUnbacked',
  /**
   * Two link rows beneath one element name the same id with the same type
   * (the values `@ExtractsLinks` sets); reported at the second.
   */
  DUPLICATE_LINK_ROW: 'duplicateLinkRow',
  /**
   * A link names an entry whose other end (`inverseOf`) does not name it
   * back, or a symmetric row has no counterpart on the entry it names. An end
   * whose registry the document does not hold is skipped.
   */
  INVERSE_MISSING: 'inverseMissing',
  /**
   * An id named in an `@ExtractsLinks` text has no row. An id that has a row
   * of any type is a reference to it and is not reported.
   */
  EXTRACTED_LINK_MISSING: 'extractedLinkMissing',
  /**
   * A generated row (its `@ExtractsLinks` `set` values match) names an id
   * the text no longer names.
   */
  EXTRACTED_LINK_STALE: 'extractedLinkStale',
  /** A summary row (`@SummaryOf`) names no element of its detail list. */
  SUMMARY_NOT_IN_DETAIL: 'summaryNotInDetail',
  /** Under `relation: equal`, a detail element no summary row names. */
  DETAIL_NOT_IN_SUMMARY: 'detailNotInSummary',
  /** Two summary rows name one detail element; reported at the second. */
  SUMMARY_DUPLICATE: 'summaryDuplicate',
  /**
   * A `@SameAs` copy holds a value its holder does not (or lacks one it
   * holds): the two positions of the section were edited apart.
   */
  SAME_AS_MISMATCH: 'sameAsMismatch',
  /**
   * A value a link check reads holds pending change marks. It is read with
   * every mark rejected (the reviewed state) and listed for the user.
   */
  LINK_VALUE_PENDING: 'linkValuePending',
  /**
   * A change `deriveFields` would write in a document under review that
   * cannot be marked exactly (a difference inside fenced code, SOM §11.9.3);
   * it is left as it was, for the agent.
   */
  UNMARKABLE: 'unmarkable',

  // Embedded content (SOM §11.3 rule 7, phase 11): an embedded member's YAML
  // parsed and checked against its schema as DocSpecs checks it
  // (`checkEmbeddedStored`). The finding's `line` is the line in the stored
  // YAML text.

  /**
   * The member holds no value, or (rendition text kept from a Markdown
   * section) text that is not one fenced `yaml` block.
   */
  EMBEDDED_MISSING: 'embeddedMissing',
  /** The YAML does not parse, or a map key is not a string. */
  EMBEDDED_PARSE: 'embeddedParse',
  /**
   * One schema error, with its JSON path (`$[1].provider: …`); also a top
   * level that does not fit the member's `shape`.
   */
  EMBEDDED_SCHEMA: 'embeddedSchema',
  /**
   * A `shape: list` value with an `itemKey`: an entry without the key, or a
   * key value that repeats (reported at the repeat).
   */
  EMBEDDED_DUPLICATE_KEY: 'embeddedDuplicateKey',
  /**
   * The schema the member names is neither a readable path nor a known
   * `$id`, or a schema it `$ref`s is not found. The rest still validates.
   */
  EMBEDDED_SCHEMA_NOT_FOUND: 'embeddedSchemaNotFound',
  /**
   * The schema uses a keyword the runtime's checker does not support; the
   * rest of the schema is still checked.
   */
  EMBEDDED_SCHEMA_UNSUPPORTED: 'embeddedSchemaUnsupported',
  /**
   * A warning, the one of {@link validateDocument}
   * ({@link SpecValidationError.isWarning}): the YAML holds comments, which
   * the canonical writing drops.
   */
  EMBEDDED_COMMENTS: 'embeddedComments',
  /**
   * A value's prose names a section that does not exist (phase 12): a
   * same-document reference `[ID]`, or a bare section id of a registry the
   * document reaches (`INEN-INTE-UC-12`), that names no section of the
   * document (`tom_specs_model_rules.md` §6.2.8).
   */
  DANGLING_PROSE_REFERENCE: 'danglingProseReference',
  /**
   * A use case's main-scenario step numbers, in list order, do not run
   * 1 … n (phase 13): a number is missing, repeated, out of order or no
   * whole number.
   */
  USE_CASE_STEP_NUMBERING: 'useCaseStepNumbering',
  /**
   * An extension's label (the first word of its headline, `2a`: a number
   * and letters) names another step than its branch step's number, or is
   * used by an earlier extension of the same use case (phase 13). A headline
   * without a label is not read.
   */
  EXTENSION_LABEL_MISMATCH: 'extensionLabelMismatch',
  /**
   * An extension's branch or resume step is a step of another use case
   * (phase 13).
   */
  EXTENSION_TARGET_FOREIGN: 'extensionTargetForeign',
  /**
   * An extension that resumes (`returnKind: resumeAtStep`) names no resume
   * step, or one that does not resume names one (phase 13).
   */
  RESUME_STEP_MISSING: 'resumeStepMissing',
});

const _CODE_ORDER = Object.values(SpecValidationCode);

/**
 * The declaration order of `code` (Dart's `SpecValidationCode.index`), which
 * sorted finding lists follow.
 *
 * @param {string} code
 * @returns {number}
 */
function specValidationCodeIndex(code) {
  return _CODE_ORDER.indexOf(code);
}

/** One problem found while validating a document. */
class SpecValidationError {
  /**
   * @param {string} path
   * @param {string} code
   * @param {string} message
   * @param {number|null} [line] the line in the stored YAML text of an
   *   embedded member's finding (phase 11); `null` otherwise.
   */
  constructor(path, code, message, line = null) {
    this.path = path;
    this.code = code;
    this.message = message;
    this.line = line;
  }

  /**
   * Whether the finding is a warning rather than an error: only
   * `embeddedComments` is (the precedent of the DocSpecs tier, whose one
   * warning is `unknownKind`). A warning does not make a document invalid.
   */
  get isWarning() {
    return this.code === SpecValidationCode.EMBEDDED_COMMENTS;
  }

  toString() {
    return `[${this.code}] ${this.path}: ${this.message}`;
  }
}

function _dangling(path) {
  return new SpecValidationError(
    path,
    SpecValidationCode.DANGLING_PATH,
    'path does not resolve to any model node',
  );
}

function _sorted(iterable) {
  return Array.from(iterable).sort();
}

/**
 * Validates `stored` against `model`. Returns an empty array when the document
 * is valid; otherwise one {@link SpecValidationError} per problem, in a stable
 * order: the ten phases of SOM §9 (content paths, forms, lists, `@OneOf`
 * cases, references, stated counts, derived values, generation units, then the
 * link checks of `validateLinks` as phases 9 and 10), the embedded members as
 * phase 11, then the review-annotation findings and the heading change ids. A
 * document whose findings are all warnings
 * ({@link SpecValidationError.isWarning}) is valid.
 *
 * `options.schemas` finds the JSON Schemas of embedded members (SOM §11.3
 * rule 7); by default the copies bundled with the runtime.
 *
 * A document of a release in work is checked as the release has it so far
 * (`SpecChangeWriter.releaseView`): its release change marks (SOM §11.9.3)
 * are the release's own values — no review decides them, a round end only
 * removes them — so phases 1–10 read them accepted. Review marks stay pending
 * as before. The embedded members (phase 11: checked as written, SOM §11.3),
 * the review annotations and the heading change ids are checked on the
 * document as stored.
 *
 * @param {import('./spec_model').SpecModel} model
 * @param {import('./spec_document').SpecDocument} stored
 * @param {{schemas?: import('./spec_json_schema').SpecSchemaResolver|null}} [options]
 * @returns {SpecValidationError[]}
 */
function validateDocument(model, stored, options = {}) {
  const { SpecChangeWriter } = require('./release/spec_change_marks');
  const doc = _holdsReleaseChangeMarks(stored)
    ? SpecChangeWriter.releaseView(stored, { model, schemas: options.schemas ?? null })
    : stored;
  const refl = new SpecReflection(model);
  const errors = [];

  // 1. Content/scalar/enum leaves.
  for (const path of _sorted(doc.contentPaths)) {
    const res = refl.resolve(path);
    if (res === null) {
      errors.push(_dangling(path));
      continue;
    }
    // A form node is the one non-leaf that legitimately carries content: it is
    // the form's preamble, the free text before the first field line (SOM §11.4
    // rule 7), in the same slot a plain section's body uses.
    // A wrapper section (TextSection, …) is the other: its class is not
    // exported, so it resolves to no class and its text is stored at its own
    // path, the way the YAML codec writes it.
    const isWrapperSection =
      res.kind === SpecNodeKind.SECTION && res.targetClass == null;
    if (!res.isValueLeaf && res.kind !== SpecNodeKind.FORM && !isWrapperSection) {
      errors.push(
        new SpecValidationError(
          path,
          SpecValidationCode.KIND_MISMATCH,
          `expected a value leaf but path resolves to ${res.kind}`,
        ),
      );
      continue;
    }
    if (res.kind === SpecNodeKind.SCALAR) {
      const type = res.field !== null && res.field !== undefined ? res.field.type : null;
      const value = doc.content(path);
      if (!somTypedTextReadable(type, value)) {
        errors.push(
          new SpecValidationError(
            path,
            SpecValidationCode.VALUE_TYPE_MISMATCH,
            `holds "${value}", which is not readable as ${somScalarBase(type)}`,
          ),
        );
      }
    }
  }

  // 2. Form sections.
  for (const path of _sorted(doc.formPaths)) {
    const res = refl.resolve(path);
    if (res === null) {
      errors.push(_dangling(path));
      continue;
    }
    if (res.kind !== SpecNodeKind.FORM || res.field === null) {
      errors.push(
        new SpecValidationError(
          path,
          SpecValidationCode.KIND_MISMATCH,
          `expected a form section but path resolves to ${res.kind}`,
        ),
      );
      continue;
    }
    const declared = new Map(res.field.formFields.map((ff) => [ff.name, ff]));
    for (const name of _sorted(doc.formFieldNames(path))) {
      const spec = declared.get(name);
      if (spec === undefined) {
        errors.push(
          new SpecValidationError(
            path,
            SpecValidationCode.UNKNOWN_FORM_FIELD,
            `form field "${name}" is not declared on ${res.field.name}`,
          ),
        );
        continue;
      }
      if (spec.enumValues.length === 0) {
        const text = _typedValue(doc.formField(path, name), spec);
        // A stated count (`countOf`) is checked by `countMismatch`, a derived
        // value (`productOf`, `rankOf`) by `derivedValueMismatch`; both
        // already report text that is no number; one finding is enough.
        const countOf = spec.countOf || [];
        const productOf = spec.productOf || [];
        const rankOf = spec.rankOf == null ? null : spec.rankOf;
        if (
          countOf.length === 0 &&
          productOf.length === 0 &&
          rankOf === null &&
          !somTypedTextReadable(spec.type, text)
        ) {
          errors.push(
            new SpecValidationError(
              path,
              SpecValidationCode.VALUE_TYPE_MISMATCH,
              `form field "${name}" holds "${text}", which is not readable ` +
                `as ${somScalarBase(spec.type)}`,
            ),
          );
        }
        continue;
      }
      const value = _typedValue(doc.formField(path, name), spec);
      // Absence is not a bad value.
      if (value === null || value === undefined || value === '') continue;
      if (!spec.enumValues.includes(value)) {
        errors.push(
          new SpecValidationError(
            path,
            SpecValidationCode.ENUM_VALUE_UNKNOWN,
            `form field "${name}" holds "${value}", which ${spec.type} does ` +
              `not declare (${spec.enumValues.join(', ')})`,
          ),
        );
      }
    }
    // A form the document holds must fill its required fields; the declared
    // order makes the findings for one form stable.
    const slash = path.lastIndexOf('/');
    const ownerRes = slash > 0 ? refl.resolve(path.substring(0, slash)) : null;
    const owner =
      ownerRes !== null && ownerRes !== undefined && ownerRes.targetClass
        ? ownerRes.targetClass.name
        : null;
    const formName =
      owner === null ? res.field.name : `${owner}.${res.field.name}`;
    for (const ff of res.field.formFields) {
      if (!ff.required) continue;
      const raw = _typedValue(doc.formField(path, ff.name), ff);
      const value = raw === null || raw === undefined ? '' : String(raw).trim();
      if (value === '') {
        errors.push(
          new SpecValidationError(
            path,
            SpecValidationCode.MISSING_REQUIRED_FIELD,
            `form field "${ff.name}" is required on ${formName} but empty`,
          ),
        );
      }
    }
  }

  // 3. Lists (container kind + `@Min` count on populated lists).
  for (const path of _sorted(doc.listPaths)) {
    const res = refl.resolve(path);
    if (res === null) {
      errors.push(_dangling(path));
      continue;
    }
    if (res.kind !== SpecNodeKind.LIST || res.field === null) {
      errors.push(
        new SpecValidationError(
          path,
          SpecValidationCode.KIND_MISMATCH,
          `expected a list but path resolves to ${res.kind}`,
        ),
      );
      continue;
    }
    const minimum = res.field.min;
    const count = doc.listItemCount(path);
    if (minimum !== null && minimum !== undefined && count < minimum) {
      errors.push(
        new SpecValidationError(
          path,
          SpecValidationCode.MIN_ITEMS,
          `list holds ${count} item(s) but requires at least ${minimum}`,
        ),
      );
    }
  }

  // 4. @OneOf discriminated subsection groups (instance tier).
  //
  // A concrete `@OneOf` container must carry ONLY the subsections whose `@Case`
  // matches the chosen discriminator value (plus the common, un-`@Case`d ones),
  // and at most one case subsection for the chosen case
  // (`codespecs_mapping.md` §8.2). The static tier has already checked the
  // annotations are well-formed; here we check a document's *values* against
  // them.
  errors.push(..._validateOneOfInstances(refl, doc));

  // 5. Cross-registry id references (instance tier).
  //
  // A reference form field holds an id that must already be declared by some
  // entry of a target registry. The static tier has checked the `refersTo`
  // targets are resolvable; only here can we see whether the id a document
  // actually wrote is one the document also declares.
  errors.push(..._validateReferenceInstances(refl, doc));

  // 6. Stated counts (instance tier, vsctsa43).
  //
  // A form field declaring `countOf` states how many entries the document
  // holds; only the instance tier can count them.
  errors.push(..._validateCountInstances(refl, doc));

  // 7. Derived values (instance tier, uamtc10).
  //
  // A `productOf` field must hold the product of its operands, a `rankOf`
  // field must rank its form's instances by their score.
  errors.push(..._validateDerivedValues(refl, doc));

  // 8. Generation units (SOM §11.2 `units`, instance-tier phase 8): the ids a
  // section names must be declared, a section carrying units must route
  // something, and the register itself must be well-formed.
  errors.push(..._validateGenerationUnits(refl, doc));

  // 9 and 10. The link checks of one document (`tom_specs_model_rules.md`
  // §9.7): phase 9 the derivations (`@DerivedFrom`, in dependency order),
  // phase 10 the links read against them (summaries, extracted links, inverse
  // ends, `@SameAs` copies). Phase 10 reads the values phase 9 derives and a
  // pending value is listed once for both, so the two report together, as
  // `validateLinks` returns them: sorted by path, then by code. Required here,
  // not at the top: the links module reads this one's codes.
  const { validateLinks } = require('./spec_links_validator');
  errors.push(...validateLinks(model, doc));

  // 11. Embedded members (SOM §11.3 rule 7): each filled embedded content
  // leaf, in path order, parsed and checked against its schema as DocSpecs
  // checks it.
  errors.push(..._validateEmbedded(model, refl, stored, options.schemas ?? null));

  // 12. Section ids named in prose (`danglingProseReference`): a `[ID]` or a
  // bare id of a registry the document reaches that names no section of it.
  errors.push(..._validateProseReferences(refl, doc));

  // 13. The shape of a use case: its step numbers, its extensions' labels,
  // branch and resume steps (`useCaseStepNumbering`, `extensionLabelMismatch`,
  // `extensionTargetForeign`, `resumeStepMissing`).
  errors.push(..._validateUseCases(refl, doc));

  // Last: review annotations (SOM §11.9.5): malformed, misplaced or duplicated
  // comment blocks, question blocks and inline marks. Findings, never parse
  // rejections — the rest of the document still validates. Required here, not
  // at the top: the annotations module reads this one's codes.
  const { SpecReviewAnnotations } = require('./spec_review_annotations');
  errors.push(...new SpecReviewAnnotations(stored).validate());

  // And the heading change ids (SOM §11.2 `changes`, SOM §11.9.5
  // `changesMalformed`), in path order.
  errors.push(..._validateChanges(stored));

  return errors;
}

/**
 * One `changesMalformed` per section whose heading change ids are not a list
 * of distinct change items (`K_CHANGE_ITEM_PATTERN`), naming the first
 * problem.
 */
function _validateChanges(doc) {
  const out = [];
  const paths = Array.from(doc.changesPaths).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  for (const path of paths) {
    const items = doc.changes(path);
    const problem = changesProblem(items);
    if (problem === null) continue;
    out.push(
      new SpecValidationError(
        path,
        SpecValidationCode.CHANGES_MALFORMED,
        `heading change ids "${items.join(',')}": ${problem}`,
      ),
    );
  }
  return out;
}

/** Phase 11: the findings of every filled embedded content leaf of `doc`. */
/** Whether a value of `doc` (content, form field or headline) holds a release change mark. */
function _holdsReleaseChangeMarks(doc) {
  for (const p of doc.contentPaths) {
    if (hasReleaseChangeMarks(doc.content(p))) return true;
  }
  for (const p of doc.formPaths) {
    for (const f of doc.formFieldNames(p)) {
      if (hasReleaseChangeMarks(doc.formField(p, f))) return true;
    }
  }
  for (const p of doc.headlinePaths) {
    if (hasReleaseChangeMarks(doc.headline(p))) return true;
  }
  return false;
}

function _validateEmbedded(model, refl, doc, schemas) {
  const out = [];
  let resolver = schemas;
  for (const path of _sorted(doc.contentPaths)) {
    const res = refl.resolve(path);
    if (res === null || res.kind !== SpecNodeKind.CONTENT) continue;
    const def = SpecEmbeddedContent.ofField(res.field);
    if (def === null) continue;
    resolver ??= new SpecSchemaResolver();
    for (const f of checkEmbeddedStored(doc.content(path) ?? '', def, {
      resolver,
      sectionId: specEmbeddedSectionId(model, doc, path),
    })) {
      out.push(new SpecValidationError(path, f.code, f.message, f.line));
    }
  }
  return out;
}

/**
 * The constant part of a qualified `EnumType.constant` `@Case` token (or the
 * whole string when it is not qualified).
 */
function _caseConstant(token) {
  const dot = token.indexOf('.');
  return dot >= 0 ? token.substring(dot + 1) : token;
}

/**
 * Instance-tier `@OneOf`/`@Case` check: for every `@OneOf` container instance
 * present in `doc`, verify the populated case subsections match the chosen
 * discriminator value.
 *
 * @returns {SpecValidationError[]}
 */
function _validateOneOfInstances(refl, doc) {
  const errors = [];

  // Every section-instance path present in the document: each stored value path
  // plus all of its ancestor prefixes (a container's own discriminator form
  // lives at `<container>/<form>`, so the container path is always a prefix of a
  // populated path).
  const sectionPaths = new Set();
  const addPrefixes = (full) => {
    const segs = full.split('/');
    let buf = '';
    for (let i = 0; i < segs.length; i++) {
      buf = i === 0 ? segs[i] : `${buf}/${segs[i]}`;
      sectionPaths.add(buf);
    }
  };
  for (const p of doc.contentPaths) addPrefixes(p);
  for (const p of doc.formPaths) addPrefixes(p);
  for (const p of doc.listPaths) addPrefixes(p);
  for (const p of doc.headlinePaths) addPrefixes(p);

  for (const path of _sorted(sectionPaths)) {
    const res = refl.resolve(path);
    const cls = res ? res.targetClass : null;
    if (cls === null || cls === undefined) {
      continue;
    }
    const oneOf = cls.annotation('OneOf');
    if (oneOf === null || oneOf === undefined) {
      continue;
    }
    const discriminator = oneOf.argument('discriminator');
    if (typeof discriminator !== 'string' || discriminator === '') {
      continue;
    }

    // Read the chosen discriminator value from the container's own @Form.
    let formHolder = null;
    for (const f of cls.fields) {
      if (
        f.kind === SpecFieldKind.FORM &&
        f.formFields.some((ff) => ff.name === discriminator)
      ) {
        formHolder = f;
        break;
      }
    }
    if (formHolder === null) {
      continue; // static tier flagged the mismatch
    }
    // The discriminator is an enum: under review it reads as its old value.
    const chosen = somTypedReading(
      doc.formField(`${path}/${refl.fieldSegment(formHolder)}`, discriminator),
    );
    if (chosen === null || chosen === undefined || chosen === '') {
      continue; // no case chosen yet
    }

    // Inspect each case-bound subsection: present + not-selected → mismatch.
    const presentForChosen = [];
    for (const f of cls.fields) {
      const caseConstants = new Set();
      for (const a of f.annotations) {
        if (a.name === 'Case' && typeof a.argument('value') === 'string') {
          caseConstants.add(_caseConstant(a.argument('value')));
        }
      }
      if (caseConstants.size === 0) {
        continue; // common subsection — always allowed
      }
      const childPath = `${path}/${refl.fieldSegment(f)}`;
      if (!doc.hasValuesUnder(childPath)) {
        continue;
      }
      if (caseConstants.has(chosen)) {
        presentForChosen.push(f.name);
      } else {
        errors.push(
          new SpecValidationError(
            childPath,
            SpecValidationCode.ONE_OF_CASE_MISMATCH,
            `subsection "${f.name}" is present but the chosen ` +
              `${discriminator}="${chosen}" does not select it ` +
              `(cases: ${_sorted(caseConstants).join(', ')})`,
          ),
        );
      }
    }
    if (presentForChosen.length > 1) {
      presentForChosen.sort();
      errors.push(
        new SpecValidationError(
          path,
          SpecValidationCode.ONE_OF_CASE_MISMATCH,
          `chosen ${discriminator}="${chosen}" selects more than one ` +
            `populated subsection (${presentForChosen.join(', ')}) — at most ` +
            'one case subsection may be present',
        ),
      );
    }
  }

  return errors;
}

/**
 * What `doc` declares for the reference check: per registry key
 * (`<SECTIONID>.<formField>` or `<SECTIONID>.@sectionId`) the ids its entries
 * carry, and per `@sectionId` key the headline of each entry (the source of the
 * references by name, rule 8). The instance tier resolves a document's
 * references against its own; the document-set check against those of every
 * document of the set.
 *
 * @returns {{declared: Map<string, Set<string>>, headlines: Map<string, Map<string, string>>}}
 */
function specReferenceDeclarations(refl, doc) {
  return _referenceDeclarations(refl, doc, _resolvedForms(refl, doc));
}

function _referenceDeclarations(refl, doc, forms) {
  const declared = new Map();
  const declare = (key, value) => {
    if (!declared.has(key)) {
      declared.set(key, new Set());
    }
    declared.get(key).add(value);
  };
  // The headlines of the entries of each `@sectionId` registry: id → headline.
  const headlines = new Map();
  for (const form of forms) {
    const sectionId = form.cls.sectionId;
    if (!sectionId) {
      continue;
    }
    for (const ff of form.field.formFields) {
      const value = _typedValue(doc.formField(form.path, ff.name), ff);
      if (value === null || value === undefined || value.trim() === '') {
        continue;
      }
      declare(`${sectionId}.${ff.name}`, value.trim());
    }
  }

  // 1b. Declare the per-item section ids under the reserved `@sectionId` slot.
  // The key is the *element class's* section id, not the `-LST` container's: a
  // target names the entry, so `FRE.@sectionId` reads as "an id of some
  // functional-requirement entry".
  for (const listPath of _sorted(doc.listPaths)) {
    const listRes = refl.resolve(listPath);
    const listField = listRes ? listRes.field : null;
    const pattern = listField ? listField.sectionIdPattern : null;
    const stem = listField ? listField.name : listPath.split('/').pop();
    const items = doc.listItems(listPath);
    for (let i = 0; i < items.length; i++) {
      const itemRes = refl.resolve(items[i]);
      const elementClass = itemRes ? itemRes.targetClass : null;
      const sectionId = elementClass ? elementClass.sectionId : null;
      if (!sectionId) {
        continue;
      }
      const id = effectiveListItemSectionId(doc.itemSectionId(items[i]), pattern, i + 1, stem);
      const key = `${sectionId}.${K_SECTION_ID_SLOT}`;
      declare(key, id);
      if (!headlines.has(key)) {
        headlines.set(key, new Map());
      }
      headlines
        .get(key)
        .set(id, applyInlineMarksText(doc.headline(items[i]) ?? '', { accept: false }));
    }
  }

  return { declared, headlines };
}

/**
 * Every filled reference (`refersTo`) form field of `doc`, in path order: the
 * form's path, its field and its value as the reference check reads it.
 *
 * @returns {{path: string, field: object, value: string}[]}
 */
function specReferenceValues(refl, doc) {
  const out = [];
  for (const form of _resolvedForms(refl, doc)) {
    for (const ff of form.field.formFields) {
      if (ff.refersTo.length === 0) {
        continue;
      }
      const v = _typedValue(doc.formField(form.path, ff.name), ff);
      if (v !== null && v !== undefined && v.trim() !== '') {
        out.push({ path: form.path, field: ff, value: v });
      }
    }
  }
  return out;
}

/** The registry section ids in scope for `doc` ({@link _registryScope}). */
function specRegistryScope(refl, doc) {
  return _registryScope(refl, doc);
}

/** The section id of the registry a `refersTo` target names. */
function specRegistrySectionId(target) {
  return _registrySectionId(target);
}

/**
 * The section id part of a registry key written `<SECTIONID>.<slot>`. A key with
 * no dot is malformed — the static tier reports it — and is treated whole here
 * so it simply fails to match any section id.
 */
function _registrySectionId(target) {
  const dot = target.indexOf('.');
  return dot <= 0 ? target : target.substring(0, dot);
}

/**
 * The registry section ids that are **in scope** for `doc`: the `@SectionId` of
 * every class reachable from a document root the document actually uses.
 *
 * A `refersTo` target names its registry by section id, and a document can only
 * ever declare entries of registries its own root reaches. Anything outside this
 * set is absent from the document by construction — which is precisely the case
 * the dangling-reference check must not call an error.
 *
 * The roots are read off the document rather than passed in: every path begins
 * with its root's segment, so the document already says which root(s) it belongs
 * to and no caller has to know. A document spanning several roots (the
 * whole-project container) contributes the union.
 *
 * @returns {Set<string>}
 */
function _registryScope(refl, doc) {
  const ids = new Set();
  for (const type of _documentRootTypes(refl, doc)) {
    for (const name of refl.reachableClassNames(type)) {
      const cls = refl.classNamed(name);
      if (cls && cls.sectionId) {
        ids.add(cls.sectionId);
      }
    }
  }
  return ids;
}

/**
 * The root types `doc` uses: the root of every path's first segment.
 *
 * @returns {Set<string>}
 */
function _documentRootTypes(refl, doc) {
  const rootTypes = new Set();
  const addRootOf = (path) => {
    const slash = path.indexOf('/');
    const segment = slash < 0 ? path : path.substring(0, slash);
    const root = refl.rootForSegment(segment);
    if (root !== null && root !== undefined) {
      rootTypes.add(root.type);
    }
  };
  for (const p of doc.contentPaths) addRootOf(p);
  for (const p of doc.formPaths) addRootOf(p);
  for (const p of doc.listPaths) addRootOf(p);
  for (const p of doc.headlinePaths) addRootOf(p);
  return rootTypes;
}

/**
 * Instance-tier cross-registry reference check: every id written into a
 * `refersTo` form field must be declared by some entry of one of its target
 * registries *in this document*.
 *
 * The pass is two sweeps over the document's form sections, so it costs one
 * extra walk rather than a resolve per reference:
 *
 *  1. **Declare.** Every form instance whose class carries `@SectionId(X)` and
 *     declares form field `f` contributes its value of `f` to the registry key
 *     `X.f`. Every item of a list whose element class carries `@SectionId(X)`
 *     additionally contributes its *effective* section id — stored, else
 *     positional — to the reserved key `X.@sectionId`. That second half is what
 *     makes a registry keeping its id nowhere but the section id referenceable
 *     at all.
 *  2. **Resolve.** Every form instance holding a `refersTo` field checks its
 *     value against those sets, comma-segment by comma-segment.
 *
 * A value is valid when it resolves in **any** listed registry. An empty value
 * is not a dangling reference — it means "not filled in yet".
 *
 * **Cross-document references.** A reference whose target registry the
 * document's own root cannot reach is skipped rather than reported; see
 * {@link _registryScope}.
 *
 * @returns {SpecValidationError[]}
 */
function _validateReferenceInstances(refl, doc) {
  const errors = [];
  const scope = _registryScope(refl, doc);

  // Resolve every form path once; both sweeps read the same resolutions.
  const forms = _resolvedForms(refl, doc);

  // 1. Declare.
  const decl = _referenceDeclarations(refl, doc, forms);
  const declared = decl.declared;
  const headlines = decl.headlines;

  // The aliases of a field's `@sectionId` registries (rule 8): computed over
  // the union of its targets, so a name two of them carry names neither.
  const aliasCache = new Map();
  const aliasesOf = (targets) => {
    const key = targets.join(',');
    let aliases = aliasCache.get(key);
    if (aliases === undefined) {
      const union = new Map();
      for (const t of targets) {
        for (const [id, headline] of headlines.get(t) ?? []) {
          union.set(id, headline);
        }
      }
      aliases = specReferenceAliases(union);
      aliasCache.set(key, aliases);
    }
    return aliases;
  };

  // 2. Resolve.
  for (const form of forms) {
    for (const ff of form.field.formFields) {
      if (ff.refersTo.length === 0) {
        continue;
      }
      const value = _typedValue(doc.formField(form.path, ff.name), ff);
      if (value === null || value === undefined || value.trim() === '') {
        continue;
      }

      // One id, unless the field says it holds several. Decidable without the
      // registries, so it is checked before the scope test below.
      if (!ff.multiple) {
        const ids = value
          .split(',')
          .map((part) => part.trim())
          .filter((part) => part !== '');
        if (ids.length > 1) {
          errors.push(
            new SpecValidationError(
              form.path,
              SpecValidationCode.MULTIPLE_REFERENCES,
              `form field "${ff.name}" holds ${ids.length} references ` +
                `(${ids.join(', ')}) but takes one`,
            ),
          );
        }
      }

      // Every target must be in scope, not merely one of them: a disjunction
      // says the id may come from any of the listed registries, so one absent
      // registry is enough to make "no registry declares it" unsound.
      if (!ff.refersTo.every((t) => scope.has(_registrySectionId(t)))) {
        continue;
      }

      for (const segment of value.split(',')) {
        const id = segment.trim();
        if (id === '') {
          continue;
        }
        const resolves =
          ff.refersTo.some((target) => {
            const set = declared.get(target);
            return set !== undefined && set.has(id);
          }) || aliasesOf(ff.refersTo).has(id);
        if (resolves) {
          continue;
        }
        errors.push(
          new SpecValidationError(
            form.path,
            SpecValidationCode.DANGLING_REFERENCE,
            `form field "${ff.name}" references "${id}", which no entry of ` +
              `${ff.refersTo.length === 1 ? 'registry' : 'registries'} ` +
              `${ff.refersTo.join(', ')} declares`,
          ),
        );
      }
    }
  }

  return errors;
}

/**
 * Every form instance in `doc` with its field and the class it sits on, in path
 * order — the shape both the reference and the count check sweep.
 *
 * A form resolution names the form *field*, not a class — the section id a
 * registry key is written against belongs to the class the form sits on, so the
 * owner is resolved from the parent path.
 *
 * @returns {{path: string, cls: object, field: object}[]}
 */
function _resolvedForms(refl, doc) {
  const forms = [];
  for (const path of _sorted(doc.formPaths)) {
    const res = refl.resolve(path);
    if (res === null || res.kind !== SpecNodeKind.FORM || res.field === null) {
      continue;
    }
    const slash = path.lastIndexOf('/');
    if (slash <= 0) {
      continue;
    }
    const owner = refl.resolve(path.substring(0, slash));
    const cls = owner ? owner.targetClass : null;
    if (cls === null || cls === undefined) {
      continue;
    }
    forms.push({ path, cls, field: res.field });
  }
  return forms;
}

/**
 * Instance-tier stated-count check (vsctsa43): every non-empty value of a
 * `countOf` form field must be a whole number equal to the number of entries
 * the document holds.
 *
 * An **entry** is a list item whose element class carries `@SectionId(X)`. A
 * target `X` counts every such entry; `X.f=v` counts only the entries one of
 * whose own forms — a form member of the entry, at `<item>/<member>` — holds
 * `v` in form field `f`, and `X.f=a|b` those holding either alternative. A
 * target is read as a {@link SpecPlaceFilter}. The count is the sum over the
 * targets. As with the reference check, a target whose section id the
 * document's root cannot reach — or that is no filter at all — makes the field
 * undecidable here, so it is skipped rather than reported, and an empty value
 * is completeness, not a count.
 *
 * @returns {SpecValidationError[]}
 */
function _validateCountInstances(refl, doc) {
  const forms = _resolvedForms(refl, doc);
  if (
    !forms.some((f) => f.field.formFields.some((ff) => ff.countOf.length > 0))
  ) {
    return [];
  }
  const scope = _registryScope(refl, doc);

  // Every entry, by its class's section id, with the form values its own form
  // members hold.
  const entriesById = new Map();
  for (const listPath of _sorted(doc.listPaths)) {
    for (const item of doc.listItems(listPath)) {
      const itemRes = refl.resolve(item);
      const cls = itemRes ? itemRes.targetClass : null;
      const id = cls ? cls.sectionId : null;
      if (!id) {
        continue;
      }
      if (!entriesById.has(id)) {
        entriesById.set(id, []);
      }
      entriesById.get(id).push(item);
    }
  }
  const valuesByItem = new Map();
  for (const path of doc.formPaths) {
    const slash = path.lastIndexOf('/');
    if (slash <= 0) {
      continue;
    }
    const owner = path.substring(0, slash);
    const res = refl.resolve(path);
    if (res === null || res === undefined || !res.field) {
      continue;
    }
    for (const ff of res.field.formFields) {
      const raw = _typedValue(doc.formField(path, ff.name), ff);
      const v = raw === null || raw === undefined ? '' : raw.trim();
      if (v === '') {
        continue;
      }
      if (!valuesByItem.has(owner)) {
        valuesByItem.set(owner, new Map());
      }
      const byField = valuesByItem.get(owner);
      if (!byField.has(ff.name)) {
        byField.set(ff.name, new Set());
      }
      byField.get(ff.name).add(v);
    }
  }

  // A target written `./…` counts only the entries beneath `owner`, the
  // section holding the form, one written `../…` those beneath its parent;
  // any other target counts the whole document. `X.f=a|b` counts the
  // entries whose `f` holds one of the alternatives.
  const countTarget = (target, owner) => {
    const within = target.within(owner);
    const inScope = (item) => within === null || item.startsWith(`${within}/`);
    const field = target.field;
    return (entriesById.get(target.sectionId) || [])
      .filter(inScope)
      .filter((item) => {
        if (field === null) {
          return true;
        }
        const byField = valuesByItem.get(item);
        const values = byField ? byField.get(field) : undefined;
        return target.matches(values || new Set());
      }).length;
  };

  const errors = [];
  for (const form of forms) {
    for (const ff of form.field.formFields) {
      if (ff.countOf.length === 0) {
        continue;
      }
      const raw = _typedValue(doc.formField(form.path, ff.name), ff);
      const stated = raw === null || raw === undefined ? '' : raw.trim();
      if (stated === '') {
        continue;
      }
      // A target that is no filter, or whose entries the root cannot reach,
      // makes the count undecidable here: skipped, never reported.
      const targets = ff.countOf.map((t) => SpecPlaceFilter.tryParseCount(t));
      if (
        !targets.every(
          (t) => t !== null && scope.has(_registrySectionId(t.sectionId)),
        )
      ) {
        continue;
      }
      const owner = form.path.substring(0, form.path.lastIndexOf('/'));
      const counted = targets
        .map((t) => countTarget(t, owner))
        .reduce((a, b) => a + b, 0);
      const written = ff.countOf.join(' + ');
      if (!/^[0-9]+$/.test(stated)) {
        errors.push(
          new SpecValidationError(
            form.path,
            SpecValidationCode.COUNT_MISMATCH,
            `form field "${ff.name}" states "${stated}", which is not a whole ` +
              `number — it counts ${written}, of which the document holds ` +
              `${counted}`,
          ),
        );
      } else if (Number(stated) !== counted) {
        errors.push(
          new SpecValidationError(
            form.path,
            SpecValidationCode.COUNT_MISMATCH,
            `form field "${ff.name}" states ${stated}, but the document ` +
              `holds ${counted} (counting ${written})`,
          ),
        );
      }
    }
  }
  return errors;
}

/**
 * Instance-tier derived-value check (uamtc10): a `productOf` field must hold
 * the product of its operands, and a `rankOf` field must rank the instances of
 * its form by their score, highest first.
 *
 * **Operands.** A plain operand is a field of the same form; `F.x` is field
 * `x` of the form `F` beside it, at `<owner>/F` where `<owner>` is the section
 * holding this form. A numeric operand contributes its number, an enum operand
 * its 1-based position among the enum's values. When the value or any operand
 * is empty — or an operand is unreadable, which other checks report — the
 * product is undecidable and is skipped.
 *
 * **Precision.** The stated number is held to the precision it is written in:
 * `2.8` matches 0.7 × 4.0, and `15` matches 3 × 5, but `2.9` does not.
 *
 * **Ranks.** Over every instance of the same form whose rank and score are
 * both filled, the ranks must be the whole numbers 1 to n, each once, and an
 * instance may not rank below one that scores lower. Equal scores take their
 * ranks in any order. Each offending instance is reported once.
 *
 * @returns {SpecValidationError[]}
 */
function _validateDerivedValues(refl, doc) {
  const forms = _resolvedForms(refl, doc);
  if (
    !forms.some((f) =>
      f.field.formFields.some(
        (ff) => (ff.productOf || []).length > 0 || ff.rankOf != null,
      ),
    )
  ) {
    return [];
  }
  const errors = [];
  const numberPattern = /^-?[0-9]+(\.[0-9]+)?$/;
  const trimmed = (formPath, spec) => {
    const raw = _typedValue(doc.formField(formPath, spec.name), spec);
    return raw === null || raw === undefined ? '' : raw.trim();
  };

  // The number a filled form field contributes, or null when it is empty or
  // unreadable.
  const numberOf = (formPath, spec) => {
    const v = trimmed(formPath, spec);
    if (v === '') {
      return null;
    }
    if (spec.enumValues.length > 0) {
      const i = spec.enumValues.indexOf(v);
      return i < 0 ? null : i + 1;
    }
    return numberPattern.test(v) ? Number(v) : null;
  };

  // The spec of field `name` of the form at `path`, or null.
  const specAt = (path, name) => {
    const res = refl.resolve(path);
    if (res === null || res === undefined || res.kind !== SpecNodeKind.FORM) {
      return null;
    }
    for (const ff of (res.field && res.field.formFields) || []) {
      if (ff.name === name) {
        return ff;
      }
    }
    return null;
  };

  const ranked = new Map();

  for (const form of forms) {
    const owner = form.path.substring(0, form.path.lastIndexOf('/'));
    for (const ff of form.field.formFields) {
      const productOf = ff.productOf || [];
      if (productOf.length > 0) {
        const stated = trimmed(form.path, ff);
        if (stated !== '') {
          let product = 1;
          for (const operand of productOf) {
            const dot = operand.indexOf('.');
            const path =
              dot < 0 ? form.path : `${owner}/${operand.substring(0, dot)}`;
            const name = dot < 0 ? operand : operand.substring(dot + 1);
            const spec = specAt(path, name);
            const n = spec === null ? null : numberOf(path, spec);
            if (n === null) {
              product = null;
              break;
            }
            product *= n;
          }
          const operands = productOf.join(' × ');
          if (!numberPattern.test(stated)) {
            errors.push(
              new SpecValidationError(
                form.path,
                SpecValidationCode.DERIVED_VALUE_MISMATCH,
                `form field "${ff.name}" states "${stated}", which is not a ` +
                  `number — it is the product ${operands}`,
              ),
            );
          } else if (product !== null) {
            const dot = stated.indexOf('.');
            const decimals = dot < 0 ? 0 : stated.length - dot - 1;
            const tolerance = 0.5 * _pow10(-decimals) + 1e-9;
            if (Math.abs(Number(stated) - product) > tolerance) {
              errors.push(
                new SpecValidationError(
                  form.path,
                  SpecValidationCode.DERIVED_VALUE_MISMATCH,
                  `form field "${ff.name}" states ${stated}, but ${operands} ` +
                    `gives ${_formatNumber(product)}`,
                ),
              );
            }
          }
        }
      }
      const by = ff.rankOf;
      if (by !== null && by !== undefined) {
        const stated = trimmed(form.path, ff);
        const scoreSpec = specAt(form.path, by);
        const score =
          scoreSpec === null ? null : numberOf(form.path, scoreSpec);
        if (stated !== '' && score !== null) {
          const key = `${form.cls.name}#${form.field.name}#${ff.name}`;
          if (!ranked.has(key)) {
            ranked.set(key, []);
          }
          ranked.get(key).push({ path: form.path, name: ff.name, stated, score });
        }
      }
    }
  }

  for (const group of ranked.values()) {
    const n = group.length;
    const rankOf = new Map();
    const seen = new Map();
    for (const e of group) {
      if (!/^[0-9]+$/.test(e.stated)) {
        continue;
      }
      const r = parseInt(e.stated, 10);
      rankOf.set(e.path, r);
      seen.set(r, (seen.get(r) || 0) + 1);
    }
    for (const e of group) {
      const r = rankOf.has(e.path) ? rankOf.get(e.path) : null;
      let problem = null;
      if (r === null) {
        problem = `states "${e.stated}", which is not a whole number`;
      } else if (r < 1 || r > n || seen.get(r) > 1) {
        problem =
          `states rank ${r}, but the ${n} ranked entries take the ranks ` +
          `1 to ${n}, each once`;
      } else {
        for (const o of group) {
          const ro = rankOf.has(o.path) ? rankOf.get(o.path) : null;
          if (ro !== null && o.score < e.score && ro < r) {
            problem =
              `ranks ${r} with score ${_formatNumber(e.score)}, below an ` +
              `entry ranked ${ro} with the lower score ` +
              `${_formatNumber(o.score)}`;
            break;
          }
        }
      }
      if (problem !== null) {
        errors.push(
          new SpecValidationError(
            e.path,
            SpecValidationCode.DERIVED_VALUE_MISMATCH,
            `form field "${e.name}" ${problem}`,
          ),
        );
      }
    }
  }
  // Like every phase's group, the findings are ordered by path (code-unit
  // order); Array.prototype.sort is stable, so a path's own findings keep the
  // order they were found in.
  return errors.sort((a, b) =>
    a.path < b.path ? -1 : a.path > b.path ? 1 : 0,
  );
}

/**
 * Instance-tier generation-unit check (SOM §11.2, phase 8).
 *
 * A **generation-unit entry** is a list item whose class carries
 * `@NoArtifact(generation)` and declares a form field `unitId`; a **mapping**
 * is a list item whose class carries `@NoArtifact(generation)` and declares a
 * form field `area`; an **emitter** is such a list item declaring a form
 * field `emitter`. All three are recognised by these facts, never by class
 * name. Entries and mappings are visited in sorted list-path order, each
 * list's items in their stored order — that order decides which of two
 * entries declaring one `unitId` is "the second". An entry or mapping whose
 * form holds no value at all is absence (an item just added), not a finding.
 *
 * Findings, all at the list item's path for the register and at the section's
 * path for `units`: `duplicateUnitId`, `unitBuildsNothing`,
 * `unitAreaMalformed`, `unitEmitterUnknown`, then per section carrying `units` one `unknownUnit`
 * per undeclared id (in the order written) and `unitsUnrouted`. The group is
 * sorted by path, stably, like every phase's.
 *
 * @returns {SpecValidationError[]}
 */
function _validateGenerationUnits(refl, doc) {
  const errors = [];
  const declared = new Set();
  for (const listPath of _sorted(doc.listPaths)) {
    for (const item of doc.listItems(listPath)) {
      const res = refl.resolve(item);
      const cls = res === null || res === undefined ? null : res.targetClass;
      if (cls === null || cls === undefined) continue;
      const noArtifact = cls.noArtifact;
      if (noArtifact === null || noArtifact.reason !== 'generation') continue;

      const unitForm = _formDeclaring(cls, 'unitId');
      if (unitForm !== null) {
        const formPath = specPathJoin(item, refl.fieldSegment(unitForm));
        const value = (f) => {
          const v = doc.formField(formPath, f);
          return v === null || v === undefined ? '' : v.trim();
        };
        if (Array.from(doc.formFieldNames(formPath)).length > 0) {
          const id = value('unitId');
          if (id !== '') {
            if (declared.has(id)) {
              errors.push(
                new SpecValidationError(
                  item,
                  SpecValidationCode.DUPLICATE_UNIT_ID,
                  `generation unit "${id}" is declared twice`,
                ),
              );
            } else {
              declared.add(id);
            }
          }
          if (value('deploymentTarget') === '' && value('component') === '') {
            errors.push(
              new SpecValidationError(
                item,
                SpecValidationCode.UNIT_BUILDS_NOTHING,
                `generation unit "${id}" builds neither a deploymentTarget ` +
                  'nor a component',
              ),
            );
          }
        }
      }

      const areaForm = _formDeclaring(cls, 'area');
      if (areaForm !== null) {
        const formPath = specPathJoin(item, refl.fieldSegment(areaForm));
        const raw = doc.formField(formPath, 'area');
        const area = raw === null || raw === undefined ? '' : raw.trim();
        if (area !== '' && !_UNIT_AREA_CODE.test(area)) {
          errors.push(
            new SpecValidationError(
              item,
              SpecValidationCode.UNIT_AREA_MALFORMED,
              `mapping area "${area}" is not an area code (CE-…)`,
            ),
          );
        }
      }

      const emitterForm = _formDeclaring(cls, 'emitter');
      if (emitterForm !== null) {
        const formPath = specPathJoin(item, refl.fieldSegment(emitterForm));
        const raw = doc.formField(formPath, 'emitter');
        const emitter = raw === null || raw === undefined ? '' : raw.trim();
        if (emitter !== '' && !K_SPEC_STANDARD_EMITTERS.includes(emitter)) {
          errors.push(
            new SpecValidationError(
              item,
              SpecValidationCode.UNIT_EMITTER_UNKNOWN,
              `emitter "${emitter}" is no standard emitter ` +
                `(${K_SPEC_STANDARD_EMITTERS.join(', ')})`,
            ),
          );
        }
      }
    }
  }

  for (const path of _sorted(doc.unitsPaths)) {
    for (const id of _splitUnits(doc.units(path))) {
      if (!declared.has(id)) {
        errors.push(
          new SpecValidationError(
            path,
            SpecValidationCode.UNKNOWN_UNIT,
            `units names "${id}", which no generation unit declares`,
          ),
        );
      }
    }
    const res = refl.resolve(path);
    if (res !== null && res !== undefined && !_routesToCodeSpecs(refl, res)) {
      errors.push(
        new SpecValidationError(
          path,
          SpecValidationCode.UNITS_UNROUTED,
          'units is set on a section that routes nothing to CodeSpecs',
        ),
      );
    }
  }

  // Ordered by path (code-unit order); Array.prototype.sort is stable, so a
  // path's own findings keep the order they were found in.
  return errors.sort((a, b) =>
    a.path < b.path ? -1 : a.path > b.path ? 1 : 0,
  );
}

/**
 * A stored comma-joined `units` value (SOM §11.2) as its unit ids: split at
 * the commas, each trimmed, empty pieces dropped; `null` reads as none.
 *
 * @param {?string} units
 * @returns {string[]}
 */
function _splitUnits(units) {
  if (units === null || units === undefined) return [];
  return units
    .split(',')
    .map((u) => u.trim())
    .filter((u) => u !== '');
}

/** `CE-` followed by one or more capital letters — the area-code shape. */
const _UNIT_AREA_CODE = /^CE-[A-Z]+$/;

/** The form field of `cls` that declares a form field named `name`, or `null`. */
function _formDeclaring(cls, name) {
  for (const f of cls.fields) {
    if (
      f.kind === SpecFieldKind.FORM &&
      (f.formFields || []).some((ff) => ff.name === name)
    ) {
      return f;
    }
  }
  return null;
}

/**
 * Whether the section `res` resolves to routes anything to CodeSpecs — the
 * `unitsUnrouted` test.
 *
 * A class *routes* when it carries `@CodeSpecKind` or declares a field that
 * carries one (a field-level override routes that field's values). A class
 * node (root, section, complex, complex list item) routes when any class
 * reachable from its class ({@link SpecReflection#reachableClassNames}, itself
 * included) routes. Any other node (a content, scalar or enum leaf, a form, a
 * list, a scalar list item) routes when its field carries `@CodeSpecKind`,
 * when the class declaring it — the class at the parent path — carries one,
 * or when it is a list of complex items some class reachable from whose
 * element class routes.
 */
function _routesToCodeSpecs(refl, res) {
  const routes = (name) => {
    const cls = refl.classNamed(name);
    return (
      cls !== null &&
      cls !== undefined &&
      (cls.codeSpecKind !== null || cls.fields.some((f) => f.codeSpecKind !== null))
    );
  };
  const reachRoutes = (type) =>
    Array.from(refl.reachableClassNames(type)).some(routes);

  const target = res.targetClass;
  if (target !== null && target !== undefined) return reachRoutes(target.name);
  const field = res.field;
  if (field === null || field === undefined) return false;
  if (field.codeSpecKind !== null) return true;
  const slash = res.path.lastIndexOf('/');
  const ownerRes = slash > 0 ? refl.resolve(res.path.substring(0, slash)) : null;
  const owner =
    ownerRes === null || ownerRes === undefined ? null : ownerRes.targetClass;
  if (owner !== null && owner !== undefined && owner.codeSpecKind !== null) {
    return true;
  }
  const element = field.elementType;
  return (
    field.kind === SpecFieldKind.LIST &&
    field.elementIsComplex &&
    element !== null &&
    element !== undefined &&
    reachRoutes(element)
  );
}

function _pow10(exponent) {
  let v = 1;
  for (let i = 0; i < Math.abs(exponent); i++) {
    v *= 10;
  }
  return exponent < 0 ? 1 / v : v;
}

/** `15` for a whole number, `2.8` otherwise (JS already prints it so). */
function _formatNumber(v) {
  return String(v);
}

/**
 * A form field's value as the instance tier reads it: a typed value (an enum,
 * `int`, `double`, `num`, `bool`) or a reference (`refersTo`) holding inline
 * marks reads as its old value (SOM §11.9.3); any other value as stored.
 */
function _typedValue(raw, spec) {
  return somIsTypedField(spec.type, spec.enumValues) || spec.refersTo.length > 0
    ? (somTypedReading(raw) ?? null)
    : raw;
}

/**
 * The value every derived number of `doc` should hold, by the rules the
 * instance tier checks (`countOf`, `productOf`, `rankOf`): one entry per form
 * field whose value is decidable, whether it is filled or not. With
 * `readProposed`, values holding pending marks are read with the marks
 * accepted (the proposal `deriveFields` writes in a document under review),
 * else with them rejected. `deriveFields` writes these (step 3).
 */
function specDerivedNumbers(model, doc, options = {}) {
  const readProposed = options.readProposed === true;
  const refl = new SpecReflection(model);
  const forms = _resolvedForms(refl, doc);
  const read = (path, ff) => {
    const raw = doc.formField(path, ff.name);
    if (raw === null || raw === undefined) {
      return null;
    }
    if (!raw.includes('{')) {
      return raw.trim();
    }
    return applyInlineMarksText(raw, { accept: readProposed }).trim();
  };

  const out = [];

  // countOf.
  const scope = _registryScope(refl, doc);
  const entriesById = new Map();
  for (const listPath of _sorted(doc.listPaths)) {
    for (const item of doc.listItems(listPath)) {
      const r = refl.resolve(item);
      const id = r !== null && r.targetClass !== null ? r.targetClass.sectionId : null;
      if (!id) {
        continue;
      }
      let list = entriesById.get(id);
      if (list === undefined) {
        list = [];
        entriesById.set(id, list);
      }
      list.push(item);
    }
  }
  const valuesByItem = new Map();
  for (const path of doc.formPaths) {
    const slash = path.lastIndexOf('/');
    if (slash <= 0) {
      continue;
    }
    const res = refl.resolve(path);
    if (res === null || res.field === null) {
      continue;
    }
    for (const ff of res.field.formFields) {
      const v = read(path, ff);
      if (v === null || v === '') {
        continue;
      }
      const owner = path.substring(0, slash);
      let byField = valuesByItem.get(owner);
      if (byField === undefined) {
        byField = new Map();
        valuesByItem.set(owner, byField);
      }
      let values = byField.get(ff.name);
      if (values === undefined) {
        values = new Set();
        byField.set(ff.name, values);
      }
      values.add(v);
    }
  }
  for (const form of forms) {
    const owner = form.path.substring(0, form.path.lastIndexOf('/'));
    for (const ff of form.field.formFields) {
      if (ff.countOf.length === 0) {
        continue;
      }
      const targets = ff.countOf.map((t) => SpecPlaceFilter.tryParseCount(t));
      if (!targets.every((t) => t !== null && scope.has(_registrySectionId(t.sectionId)))) {
        continue;
      }
      let counted = 0;
      for (const t of targets) {
        for (const item of entriesById.get(t.sectionId) || []) {
          const within = t.within(owner);
          if (within !== null && !item.startsWith(`${within}/`)) {
            continue;
          }
          if (t.field !== null) {
            const byField = valuesByItem.get(item);
            const have = (byField !== undefined ? byField.get(t.field) : undefined) || new Set();
            if (!t.matches(have)) {
              continue;
            }
          }
          counted++;
        }
      }
      out.push({ path: form.path, field: ff.name, value: `${counted}` });
    }
  }

  // productOf, then rankOf over the products just derived.
  const numberPattern = /^-?[0-9]+(\.[0-9]+)?$/;
  const products = new Map();
  // The fraction digits each product carries: the sum of its operands', so
  // a product of decimals is written exactly (0.7 × 3 = 2.1, never
  // 2.0999999999999996).
  const productDigits = new Map();
  const digitsOf = (text) => {
    const dot = text.indexOf('.');
    return dot < 0 ? 0 : text.length - dot - 1;
  };
  const specAt = (path, name) => {
    const res = refl.resolve(path);
    if (res === null || res.kind !== SpecNodeKind.FORM || res.field === null) {
      return null;
    }
    return res.field.formFields.find((ff) => ff.name === name) || null;
  };
  const numberOf = (path, spec) => {
    const derived = products.get(`${path}#${spec.name}`);
    if (derived !== undefined) {
      return derived;
    }
    const v = read(path, spec);
    if (v === null || v === '') {
      return null;
    }
    if (spec.enumValues.length > 0) {
      const i = spec.enumValues.indexOf(v);
      return i < 0 ? null : i + 1;
    }
    return numberPattern.test(v) ? parseFloat(v) : null;
  };
  /** The fraction digits of the operand `spec` at `path` (0 for an enum). */
  const fractionDigitsOf = (path, spec) => {
    const derived = productDigits.get(`${path}#${spec.name}`);
    if (derived !== undefined) {
      return derived;
    }
    if (spec.enumValues.length > 0) {
      return 0;
    }
    return digitsOf(read(path, spec) ?? '');
  };

  for (const form of forms) {
    const owner = form.path.substring(0, form.path.lastIndexOf('/'));
    for (const ff of form.field.formFields) {
      if (ff.productOf.length === 0) {
        continue;
      }
      let product = 1;
      let digits = 0;
      for (const operand of ff.productOf) {
        const dot = operand.indexOf('.');
        const path = dot < 0 ? form.path : `${owner}/${operand.substring(0, dot)}`;
        const name = dot < 0 ? operand : operand.substring(dot + 1);
        const spec = specAt(path, name);
        const n = spec === null ? null : numberOf(path, spec);
        if (n === null) {
          product = null;
          break;
        }
        product = product * n;
        digits += fractionDigitsOf(path, spec);
      }
      if (product === null) {
        continue;
      }
      if (digits > 15) {
        digits = 15;
      }
      product = parseFloat(product.toFixed(digits));
      products.set(`${form.path}#${ff.name}`, product);
      productDigits.set(`${form.path}#${ff.name}`, digits);
      // Written as the field's type writes it (`3.0` in a double).
      const base = somScalarBase(ff.type);
      const text =
        base === 'double'
          ? somFormatDouble(product)
          : base === 'int' && product === Math.round(product)
            ? `${Math.round(product)}`
            : _formatNumber(product);
      out.push({ path: form.path, field: ff.name, value: text });
    }
  }
  const groups = new Map();
  for (const form of forms) {
    for (const ff of form.field.formFields) {
      const by = ff.rankOf;
      if (by === null) {
        continue;
      }
      const scoreSpec = specAt(form.path, by);
      const score = scoreSpec === null ? null : numberOf(form.path, scoreSpec);
      if (score === null) {
        continue;
      }
      const hadText = (read(form.path, ff) || '').trim();
      const had = /^[+-]?[0-9]+$/.test(hadText) ? parseInt(hadText, 10) : null;
      const key = `${form.cls.name}#${form.field.name}#${ff.name}`;
      let group = groups.get(key);
      if (group === undefined) {
        group = [];
        groups.set(key, group);
      }
      group.push({ path: form.path, name: ff.name, score, had });
    }
  }
  for (const group of groups.values()) {
    // Highest score first; equal scores keep the order their ranks give
    // (the rule leaves it open), then path order.
    const ordered = group.slice().sort((a, b) => {
      if (a.score !== b.score) {
        return b.score > a.score ? 1 : -1;
      }
      const ah = a.had !== null ? a.had : 1 << 30;
      const bh = b.had !== null ? b.had : 1 << 30;
      if (ah !== bh) {
        return ah - bh;
      }
      return a.path < b.path ? -1 : a.path > b.path ? 1 : 0;
    });
    for (let i = 0; i < ordered.length; i++) {
      out.push({ path: ordered[i].path, field: ordered[i].name, value: `${i + 1}` });
    }
  }
  return out;
}

/**
 * The filled form fields of `doc` that `model` declares deprecated
 * (`Field.deprecated`), in path order, then field order.
 *
 * A warning, never a finding of {@link validateDocument}: a document written
 * before a field was deprecated stays valid until it is migrated, and the
 * writers refuse new values (`SpecEditor.setFormValue`), so the list only
 * shrinks.
 *
 * @returns {{path: string, field: string, value: string, reason: string}[]}
 */
function deprecatedFieldFindings(model, doc) {
  const refl = new SpecReflection(model);
  const out = [];
  for (const form of _resolvedForms(refl, doc)) {
    for (const ff of form.field.formFields) {
      if (ff.deprecated == null) {
        continue;
      }
      const value = doc.formField(form.path, ff.name);
      if (value === null || value === undefined || value === '') {
        continue;
      }
      out.push({ path: form.path, field: ff.name, value, reason: ff.deprecated });
    }
  }
  return out;
}

/**
 * The forms of `doc` whose preamble still holds text once its review
 * annotations are left out (`stripAnnotationsText`), in path order
 * (SOM §11.4 rule 7).
 *
 * A warning, never a finding of {@link validateDocument} (SOM §9, *Warnings
 * beside the tiers*): prose in a preamble is legal, the warning says the form
 * says more than its fields. A preamble holding only annotations, and text that
 * is no form's preamble, are never listed.
 *
 * @returns {{path: string, text: string}[]}
 */
function preambleProseFindings(model, doc) {
  const refl = new SpecReflection(model);
  const out = [];
  for (const path of Array.from(doc.contentPaths).sort()) {
    const res = refl.resolve(path);
    if (!res || res.kind !== SpecNodeKind.FORM) {
      continue;
    }
    const text = stripAnnotationsText(doc.content(path) ?? '').trim();
    if (text === '') {
      continue;
    }
    out.push({ path, text });
  }
  return out;
}

/**
 * Phase 12: the section ids a value's prose names (`danglingProseReference`,
 * `tom_specs_model_rules.md` §6.2.8). A same-document reference `[ID]` must
 * name a section of the document: a section the document's roots reach in
 * the model (its fixed section id) or a list item it holds (its effective
 * id). A candidate is section-id shaped, its first segment a section id of
 * the model (an `[x]` or `[1]` names no section). A bare id counts only when
 * it starts with the item-id stem of a list whose entries the document can
 * hold (`INEN-INTE-` of `INEN-INTE-xxx`); one of a registry out of scope is
 * another document's, resolved in the set (`crossProseReferenceDangling`).
 * Read: content leaves and form preambles holding prose, and the text form
 * fields that are no reference, enum, code, URL or stated value; embedded
 * members are not prose.
 *
 * @returns {SpecValidationError[]}
 */
function _validateProseReferences(refl, doc) {
  const roots = _documentRootTypes(refl, doc);
  if (roots.size === 0) return [];
  const names = specSectionIdNames(refl, roots);
  const known = new Set([...names.fixed, ...specItemSectionIds(refl, doc)]);
  const errors = [];

  for (const v of specProseValues(refl, doc)) {
    if (!v.text.includes('-') && !v.text.includes('[')) continue;
    const where = v.field === null ? 'the text' : `form field "${v.field}"`;
    const refs = specProseReferences(v.text);
    const seen = new Set();
    for (const id of refs.sameDocument) {
      if (!names.isModelId(id) || known.has(id) || seen.has(id)) continue;
      seen.add(id);
      errors.push(
        new SpecValidationError(
          v.path,
          SpecValidationCode.DANGLING_PROSE_REFERENCE,
          `${where} names [${id}], which names no section of the document`,
        ),
      );
    }
    for (const id of refs.bare) {
      if (!names.inScopeStem(id) || known.has(id) || seen.has(id)) continue;
      seen.add(id);
      errors.push(
        new SpecValidationError(
          v.path,
          SpecValidationCode.DANGLING_PROSE_REFERENCE,
          `${where} names ${id}, which names no section of the document`,
        ),
      );
    }
  }
  return errors;
}

/**
 * Whether form field `ff` holds prose the prose-reference checks read: text,
 * no reference (`refersTo`, checked as one), enum, code, URL or stated value.
 * Internal: not part of the package surface.
 *
 * @returns {boolean}
 */
function specProseFormField(ff) {
  return (
    (ff.enumValues ?? []).length === 0 &&
    (ff.refersTo ?? []).length === 0 &&
    !ff.code &&
    !ff.url &&
    (ff.countOf ?? []).length === 0 &&
    (ff.productOf ?? []).length === 0 &&
    (ff.rankOf ?? null) === null &&
    (somScalarBase(ff.type) ?? 'String') === 'String'
  );
}

/**
 * The values of `doc` holding prose, in path order, each `{path, field,
 * text}` (`field` null for a content leaf or a form preamble): content leaves
 * and form preambles that are no embedded member, and the form fields
 * `specProseFormField` accepts, empty ones left out. Internal.
 *
 * @returns {{path: string, field: string|null, text: string}[]}
 */
function specProseValues(refl, doc) {
  const out = [];
  for (const path of _sorted(doc.contentPaths)) {
    const res = refl.resolve(path);
    if (res === null) continue;
    const prose =
      res.kind === SpecNodeKind.CONTENT ||
      res.kind === SpecNodeKind.FORM ||
      (res.kind === SpecNodeKind.SECTION && res.targetClass === null);
    if (!prose || specFieldIsEmbedded(res.field)) continue;
    const text = doc.content(path) ?? '';
    if (text.length > 0) out.push({ path, field: null, text });
  }
  for (const path of _sorted(doc.formPaths)) {
    const res = refl.resolve(path);
    if (res === null || res.kind !== SpecNodeKind.FORM || res.field === null) continue;
    for (const ff of res.field.formFields) {
      if (!specProseFormField(ff)) continue;
      const value = doc.formField(path, ff.name);
      if (value === null || value === undefined || value.length === 0) continue;
      out.push({ path, field: ff.name, text: value });
    }
  }
  return out;
}

/**
 * The effective section id of every list item `doc` holds. Internal.
 *
 * @returns {Set<string>}
 */
function specItemSectionIds(refl, doc) {
  const ids = new Set();
  for (const listPath of doc.listPaths) {
    const listRes = refl.resolve(listPath);
    const listField = listRes ? listRes.field : null;
    const pattern = listField ? listField.sectionIdPattern : null;
    const stem = listField ? listField.name : listPath.split('/').pop();
    const items = doc.listItems(listPath);
    for (let i = 0; i < items.length; i++) {
      ids.add(effectiveListItemSectionId(doc.itemSectionId(items[i]), pattern, i + 1, stem));
    }
  }
  return ids;
}

const _sectionIdShape = /^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*$/;

/**
 * The section ids of a model as the prose-reference checks read them, for
 * a set of roots. Internal.
 */
class SpecSectionIdNames {
  /**
   * @param {Set<string>} fixed the fixed section ids of every class the roots
   *   reach and of its fields
   * @param {Set<string>} modelIds the fixed section ids of the whole model
   * @param {string[]} stems the item-id stems (`INEN-INTE-`) of the lists the
   *   roots reach
   */
  constructor(fixed, modelIds, stems) {
    this.fixed = fixed;
    this._modelIds = modelIds;
    this._stems = stems;
  }

  /** Whether `id` is section-id shaped with a first segment the model knows. */
  isModelId(id) {
    if (!_sectionIdShape.test(id)) return false;
    const dash = id.indexOf('-');
    return this._modelIds.has(dash < 0 ? id : id.substring(0, dash)) || this._modelIds.has(id);
  }

  /** Whether `id` carries one of the stems, with something after it. */
  inScopeStem(id) {
    return this._stems.some((s) => id.length > s.length && id.startsWith(s));
  }
}

/**
 * `SpecSectionIdNames` of `refl`'s model for `roots` (root type names).
 * Internal.
 *
 * @param {Iterable<string>} roots
 * @returns {SpecSectionIdNames}
 */
function specSectionIdNames(refl, roots) {
  const fixed = new Set();
  const stems = new Set();
  for (const type of roots) {
    for (const name of refl.reachableClassNames(type)) {
      const c = refl.classNamed(name);
      if (!c) continue;
      if (c.sectionId) fixed.add(c.sectionId);
      for (const f of c.fields) {
        if (f.sectionId) fixed.add(f.sectionId);
        const pattern = f.sectionIdPattern;
        if (pattern && pattern.endsWith('xxx') && pattern.length > 3) {
          stems.add(pattern.substring(0, pattern.length - 3));
        }
      }
    }
  }
  const model = new Set();
  for (const c of refl.model.classes.values()) {
    if (c.sectionId) model.add(c.sectionId);
    for (const f of c.fields) {
      if (f.sectionId) model.add(f.sectionId);
    }
  }
  return new SpecSectionIdNames(fixed, model, Array.from(stems).sort());
}

/**
 * Phase 13: the shape of a use case (SOM §9). Recognised by the model's
 * facts, never by class name: an **extension** is a list item whose class
 * has a form field `branchPoint` referring to `S.@sectionId`, and may hold a
 * `returnKind` (`resumeAtStep` resumes) and, in a member form, a
 * `resumeStep`; a **step** is a list item of class `S` holding the form field
 * `stepNumber`; a **use case** is the nearest list item above a step list.
 * Steps and extensions are read in path order, the use cases' steps in list
 * order.
 *
 * @param {SpecReflection} refl
 * @param {import('./spec_document').SpecDocument} doc
 * @returns {SpecValidationError[]}
 */
function _validateUseCases(refl, doc) {
  // Every list item, with its class.
  const itemClass = new Map();
  const listOf = new Map();
  for (const listPath of _sorted(doc.listPaths)) {
    for (const item of doc.listItems(listPath)) {
      const res = refl.resolve(item);
      const cls = res ? res.targetClass : null;
      if (cls) itemClass.set(item, cls);
      listOf.set(item, listPath);
    }
  }
  const nearestItem = (path) => {
    let p = path;
    for (;;) {
      const slash = p.lastIndexOf('/');
      if (slash < 0) return null;
      p = p.substring(0, slash);
      if (listOf.has(p)) return p;
    }
  };

  // The form of `c` that holds form field `name`.
  const formWith = (c, name) => {
    for (const f of c.fields) {
      if (f.kind !== SpecFieldKind.FORM) continue;
      if (f.formFields.some((ff) => ff.name === name)) return f;
    }
    return null;
  };

  // The step classes the model's `branchPoint` fields name, and the
  // extensions the document holds.
  const stepClasses = new Set();
  const extensionClasses = new Set();
  for (const c of refl.model.classes.values()) {
    const branch = formWith(c, 'branchPoint');
    if (branch === null) continue;
    const ff = branch.formFields.find((x) => x.name === 'branchPoint');
    const suffix = `.${K_SECTION_ID_SLOT}`;
    const targets = (ff.refersTo || [])
      .filter((t) => t.endsWith(suffix))
      .map((t) => t.substring(0, t.length - suffix.length));
    if (targets.length === 0 || c.sectionId == null) continue;
    for (const t of targets) stepClasses.add(t);
    extensionClasses.add(c.sectionId);
  }
  const extensions = [];
  for (const [item, cls] of itemClass) {
    if (cls.sectionId != null && extensionClasses.has(cls.sectionId)) extensions.push(item);
  }
  if (stepClasses.size === 0) return [];

  // The steps, by use case (in list order), with their effective ids.
  const steps = new Map();
  const stepId = new Map();
  const stepOwner = new Map();
  for (const listPath of _sorted(doc.listPaths)) {
    const items = doc.listItems(listPath);
    const res = refl.resolve(listPath);
    const field = res ? res.field : null;
    for (let i = 0; i < items.length; i++) {
      const cls = itemClass.get(items[i]);
      if (cls === undefined || cls.sectionId == null || !stepClasses.has(cls.sectionId)) continue;
      if (formWith(cls, 'stepNumber') === null) continue;
      const owner = nearestItem(items[i]);
      if (owner === null) continue;
      let list = steps.get(owner);
      if (list === undefined) {
        list = [];
        steps.set(owner, list);
      }
      list.push(items[i]);
      stepOwner.set(items[i], owner);
      stepId.set(
        items[i],
        effectiveListItemSectionId(
          doc.itemSectionId(items[i]),
          field ? field.sectionIdPattern : null,
          i + 1,
          field ? field.name : listPath.split('/').pop(),
        ),
      );
    }
  }

  const formPath = (item, name) => {
    const f = formWith(itemClass.get(item), name);
    return `${item}/${refl.fieldSegment(f)}`;
  };
  const value = (item, name) => {
    const f = formWith(itemClass.get(item), name);
    if (f === null) return '';
    return applyInlineMarksText(doc.formField(`${item}/${refl.fieldSegment(f)}`, name) ?? '', {
      accept: false,
    }).trim();
  };

  const errors = [];

  // 1. The step numbers of each use case run 1 … n.
  for (const owner of _sorted(steps.keys())) {
    const list = steps.get(owner);
    const numbers = list.map((s) => value(s, 'stepNumber'));
    for (let i = 0; i < list.length; i++) {
      if (numbers[i] === `${i + 1}`) continue;
      errors.push(
        new SpecValidationError(
          formPath(list[i], 'stepNumber'),
          SpecValidationCode.USE_CASE_STEP_NUMBERING,
          `step ${i + 1} of the use case is numbered "${numbers[i]}"; the steps are numbered ` +
            `${numbers.map((n) => (n.length === 0 ? '?' : n)).join(', ')}, not 1 … ${list.length}`,
        ),
      );
      break;
    }
  }

  // 2–4. Each extension's label, branch and resume steps, and return.
  const labels = new Map();
  const label = /^(\d+)([a-z]+)$/;
  for (const ext of extensions) {
    const owner = nearestItem(ext);
    const resolve = (id) => {
      for (const s of (owner !== null ? steps.get(owner) : undefined) ?? []) {
        if (stepId.get(s) === id) return s;
      }
      return null;
    };
    const elsewhere = (id) => {
      for (const [s, sid] of stepId) {
        if (sid === id && stepOwner.get(s) !== owner) return true;
      }
      return false;
    };

    const branch = value(ext, 'branchPoint');
    const branchStep = branch.length === 0 ? null : resolve(branch);
    const targets = [];
    if (branch.length > 0) targets.push(['branch', branch, formPath(ext, 'branchPoint')]);
    const resumeForm = formWith(itemClass.get(ext), 'resumeStep');
    const resume = resumeForm === null ? '' : value(ext, 'resumeStep');
    if (resume.length > 0) targets.push(['resume', resume, formPath(ext, 'resumeStep')]);
    for (const [kind, id, path] of targets) {
      if (resolve(id) === null && elsewhere(id)) {
        errors.push(
          new SpecValidationError(
            path,
            SpecValidationCode.EXTENSION_TARGET_FOREIGN,
            `the ${kind} step ${id} is a step of another use case, not of this one`,
          ),
        );
      }
    }

    // The label names the branch step's number, once per use case.
    const headline = applyInlineMarksText(doc.headline(ext) ?? '', { accept: false }).trim();
    const word = headline.split(/\s+/)[0];
    const m = label.exec(word);
    if (m !== null) {
      const key = owner ?? '';
      let seen = labels.get(key);
      if (seen === undefined) {
        seen = new Map();
        labels.set(key, seen);
      }
      const first = seen.get(word);
      if (first !== undefined) {
        errors.push(
          new SpecValidationError(
            ext,
            SpecValidationCode.EXTENSION_LABEL_MISMATCH,
            `the label ${word} is used by ${first} too`,
          ),
        );
      } else {
        seen.set(word, ext);
      }
      if (branchStep !== null) {
        const number = value(branchStep, 'stepNumber');
        if (number.length > 0 && number !== m[1]) {
          errors.push(
            new SpecValidationError(
              ext,
              SpecValidationCode.EXTENSION_LABEL_MISMATCH,
              `the label ${word} names step ${m[1]}, but the branch step ${branch} is step ${number}`,
            ),
          );
        }
      }
    }

    // A resuming extension names its resume step; no other one does.
    const returnKind = value(ext, 'returnKind');
    if (resumeForm === null || returnKind.length === 0) continue;
    const resumes = returnKind === 'resumeAtStep';
    if (resumes && resume.length === 0) {
      errors.push(
        new SpecValidationError(
          formPath(ext, 'resumeStep'),
          SpecValidationCode.RESUME_STEP_MISSING,
          'the extension resumes at a step but names no resume step',
        ),
      );
    } else if (!resumes && resume.length > 0) {
      errors.push(
        new SpecValidationError(
          formPath(ext, 'resumeStep'),
          SpecValidationCode.RESUME_STEP_MISSING,
          `the extension does not resume (${returnKind}) but names the resume step ${resume}`,
        ),
      );
    }
  }
  return errors;
}

module.exports = {
  SpecValidationCode,
  SpecValidationError,
  validateDocument,
  specValidationCodeIndex,
  specDerivedNumbers,
  deprecatedFieldFindings,
  preambleProseFindings,
  // Internal: the prose-reference helpers the document set reads (not
  // re-exported by index.js).
  SpecSectionIdNames,
  specSectionIdNames,
  specProseFormField,
  specProseValues,
  specItemSectionIds,
  specReferenceDeclarations,
  specReferenceValues,
  specRegistryScope,
  specRegistrySectionId,
};
