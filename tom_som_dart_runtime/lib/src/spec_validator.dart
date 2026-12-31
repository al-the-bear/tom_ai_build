/// Validates a concrete [SpecDocument]'s values against a [SpecModel] via the
/// [SpecReflection] resolver ("validation against meta-data").
///
/// The check is over the values a document *holds*: every set path must resolve
/// to a node of a compatible kind, every form sub-key must name a real form
/// field, and every populated list must meet its `@Min` item count. Schema
/// completeness (mandatory-but-absent nodes) is a separate concern and is not
/// reported here.
library;

import 'spec_review_annotations.dart';
import 'spec_document.dart';
import 'spec_embedded.dart';
import 'spec_json_schema.dart';
import 'spec_generation_units.dart' show kSpecStandardEmitters;
import 'spec_links_validator.dart' show validateLinks;
import 'spec_model.dart';
import 'spec_paths.dart';
import 'spec_place.dart';
import 'spec_reference_aliases.dart';
import 'spec_reflection.dart';
import 'release/spec_change_items.dart';
import 'release/spec_change_marks.dart' show SpecChangeWriter;
import 'spec_section_id.dart';
import 'spec_typed_values.dart';
import 'spec_value_markdown.dart' show specProseReferences;

/// Why a single value in a document is invalid against the model.
enum SpecValidationCode {
  /// The path does not resolve to any reachable model node.
  danglingPath,

  /// The path resolves, but to a node that cannot hold this kind of value.
  kindMismatch,

  /// A form sub-key names a field the form section does not declare.
  unknownFormField,

  /// A populated list holds fewer items than its `@Min` requires.
  minItems,

  /// A `@OneOf` container carries a case-bound subsection that the chosen
  /// discriminator value does not select, or more than one subsection for the
  /// chosen case (`codespecs_mapping.md` §8.2).
  oneOfCaseMismatch,

  /// A reference form field (`Field.refersTo`) holds an id that no entry of any
  /// of its target registries declares.
  danglingReference,

  /// A form field whose model type is an enum holds a token the enum does not
  /// declare.
  ///
  /// A closed vocabulary that nothing closes is a documentation convention
  /// rather than a type: the typed accessor's read is deliberately forgiving
  /// (an unknown token answers null), and since a document is *loaded* far more
  /// often than it is written through a setter, the forgiving half is the one
  /// that runs. Seven such values sat in a committed sample from the day they
  /// were written, each silently absent to every typed reader.
  ///
  /// The **empty** value is not reported: an absent field is absence, not a bad
  /// value, and every other tier treats it that way.
  enumValueUnknown,

  /// A form field that states a count (`Field.countOf`) holds a number that
  /// is not the number of entries the document holds, or no whole number at
  /// all. A total kept by hand drifts from the list it describes
  /// the first time the list changes and the total does not.
  countMismatch,

  /// A typed field (`int`, `double`, `num` or `bool`) — a form field or a
  /// scalar leaf — holds text its type cannot read (`lots` in an `int`).
  ///
  /// The typed read refuses such text rather than answering null, and the
  /// setters refuse to store it, but a document edited by hand or by another
  /// tool can still carry it; this is where it is reported. Empty text is
  /// absence, not a bad value, and is not reported.
  valueTypeMismatch,

  /// A form field whose value is derived from other fields — a product
  /// (`Field.productOf`) or a rank by a sibling field (`Field.rankOf`) — holds
  /// a value the fields it is derived from do not give, or no number at all.
  /// A risk score kept by hand drifts the first time probability or
  /// impact changes and the score does not.
  ///
  /// The link checks (`validateLinks`) report it too: a value or list derived
  /// by `@DerivedFrom` / `derivedFrom:` that its sources do not give, and a
  /// value a `@SummaryOf` row repeats that its detail element does not hold.
  derivedValueMismatch,

  /// A form the document holds leaves a `required` field empty.
  ///
  /// Checked for every form instance that holds at least one field value —
  /// a class-level form, a form declared on a section member, in a list item
  /// or not — so an absent form is absence, not an incomplete one. The schema
  /// tier checks class-level forms of the rendition only; this is the check
  /// that reaches every form.
  missingRequiredField,

  /// A reference field that holds one id (no `Field.multiple`) holds a
  /// comma-separated list. A field meant for one reference must not
  /// silently hold several; each id of the list is still resolved, so a
  /// dangling one is a `danglingReference` as well.
  multipleReferences,

  /// A comment block or a question block sits inside a form field's value —
  /// between or below the form's fields — instead of in the form's preamble
  /// (SOM §11.9.4).
  annotationMisplaced,

  /// An annotation does not follow the notation (SOM §11.9.5): an unclosed or
  /// nested inline mark, a substitution without `~>`, a comment id that is
  /// not `C-<n>`, a question header that is not `**❓ <ID> — <topic>:**`, or a
  /// question or answer inside a comment block.
  annotationMalformed,

  /// A comment id or a question id is used twice in one document
  /// (SOM §11.9.5).
  duplicateAnnotationId,

  /// A section's `units` (SOM §11.2) names an id no generation-unit entry of
  /// the document declares.
  unknownUnit,

  /// A section carries `units`, but neither its class nor any class reachable
  /// beneath it routes anything to CodeSpecs (`@CodeSpecKind`), so the units
  /// would place nothing.
  unitsUnrouted,

  /// Two generation-unit entries declare one `unitId`; reported at the second.
  duplicateUnitId,

  /// A generation-unit entry names neither a `deploymentTarget` nor a
  /// `component`, so it builds nothing.
  unitBuildsNothing,

  /// A generation-unit mapping's `area` is not an area code (`CE-` followed by
  /// capital letters).
  unitAreaMalformed,

  /// A generation-unit emitter names no standard emitter
  /// ([kSpecStandardEmitters]: `openapi`, `jsonschema`, `icu`, `asyncapi`, `markdown`).
  unitEmitterUnknown,

  /// A section's heading change ids (SOM §11.2 `changes`, the YAML
  /// `changes:` key of SOM §12.3) are not a list of change items — an empty
  /// item, an item with a space, an item that is neither `CHI-ITEM-<n>` nor
  /// `<version>:CHI-ITEM-<n>` — or name one item twice (SOM §11.9.5). That
  /// each names an item of the release is the `PRM`'s check
  /// (`releaseChecks`, `prmUnnamedChange`).
  changesMalformed,

  /// A change-item token `{#…}` (SOM §11.9.3, a release change mark) with no
  /// insert, delete or substitute mark — and its attribution token — directly
  /// before it (SOM §11.9.5). Only a token naming a change item is read as
  /// one: `{#n1}` is the reading notation's id attribute.
  changeTokenWithoutMark,

  /// A change-item token that does not read as a comma-separated list of
  /// items: empty, an empty item, or a space (SOM §11.9.5).
  changeTokenMalformed,

  /// An item of a change-item token that is neither `CHI-ITEM-<n>` nor
  /// `<version>:CHI-ITEM-<n>` (SOM §11.9.5).
  changeItemInvalid,

  // The link checks of one document (`validateLinks`,
  // `tom_specs_model_rules.md` §9.7). A stored derived value its sources do
  // not give is reported as [derivedValueMismatch] above.

  /// A `@DerivedFrom.lookup` finds no row for its key, or more than one.
  derivedLookupMiss,

  /// A stored reference list derived by `@DerivedFrom.rows` names ids that
  /// none of its source rows give: the value holds what the rows
  /// lack, so deriving it would drop those ids. Reported instead of
  /// [derivedValueMismatch], with the ids. `deriveFields` leaves the value and
  /// proposes one source row per id, typed by the derivation's `where`; a row
  /// whose direction is wrong is rejected and the id removed from the value.
  derivedValueUnbacked,

  /// A list derived by `@DerivedFrom.rows` with `map` (one item per source
  /// row) lacks the item a source row gives; reported at the list,
  /// once per row. `deriveFields` adds the item.
  derivedItemMissing,

  /// An item of a list derived by `@DerivedFrom.rows` with `map` that no
  /// source row gives; reported at the item, which keeps its own
  /// subsections. `deriveFields` proposes its deletion (marked): a reviewer
  /// who rejects it adds the row the item stands for.
  derivedItemUnbacked,

  /// Two link rows beneath one element name the same id with the same type
  /// (the values `@ExtractsLinks` sets); reported at the second.
  duplicateLinkRow,

  /// A link names an entry whose other end (`inverseOf`) does not name it
  /// back, or a symmetric row has no counterpart on the entry it names. An end
  /// whose registry the document does not hold is skipped.
  inverseMissing,

  /// An id named in an `@ExtractsLinks` text has no row. An id that has a row
  /// of any type is a reference to it and is not reported.
  extractedLinkMissing,

  /// A generated row (its `@ExtractsLinks` `set` values match) names an id
  /// the text no longer names.
  extractedLinkStale,

  /// A summary row (`@SummaryOf`) names no element of its detail list.
  summaryNotInDetail,

  /// Under `relation: equal`, a detail element no summary row names.
  detailNotInSummary,

  /// Two summary rows name one detail element; reported at the second.
  summaryDuplicate,

  /// A `@SameAs` copy holds a value its holder does not (or lacks one it
  /// holds): the two positions of the section were edited apart.
  sameAsMismatch,

  /// A value a link check reads holds pending change marks. It is read with
  /// every mark rejected (the reviewed state) and listed for the user.
  linkValuePending,

  /// A change `deriveFields` would write in a document under review that
  /// cannot be marked exactly (a difference inside fenced code, SOM §11.9.3);
  /// it is left as it was, for the agent.
  unmarkable,

  // Embedded content (SOM §11.3 rule 7, phase 11): an embedded member's YAML
  // parsed and checked against its schema as DocSpecs checks it
  // (`checkEmbeddedStored`). The finding's [SpecValidationError.line] is the
  // line in the stored YAML text.

  /// The member holds no value, or (rendition text kept from a Markdown
  /// section) text that is not one fenced `yaml` block.
  embeddedMissing,

  /// The YAML does not parse, or a map key is not a string.
  embeddedParse,

  /// One schema error, with its JSON path (`$[1].provider: …`); also a top
  /// level that does not fit the member's `shape`.
  embeddedSchema,

  /// A `shape: list` value with an `itemKey`: an entry without the key, or a
  /// key value that repeats (reported at the repeat).
  embeddedDuplicateKey,

  /// The schema the member names is neither a readable path nor a known
  /// `$id`, or a schema it `$ref`s is not found. The rest still validates.
  embeddedSchemaNotFound,

  /// The schema uses a keyword the runtime's checker does not support; the
  /// rest of the schema is still checked.
  embeddedSchemaUnsupported,

  /// A warning, the one of [validateDocument]
  /// ([SpecValidationError.isWarning]): the YAML holds comments, which the
  /// canonical writing drops.
  embeddedComments,

  /// A value's prose names a section that does not exist (phase 12): a
  /// same-document reference `[ID]`, or a bare section id of a registry the
  /// document reaches (`INEN-INTE-UC-12`), that names no section of the
  /// document (`tom_specs_model_rules.md` §6.2.8).
  danglingProseReference,

  /// A use case's main-scenario step numbers, in list order, do not run
  /// 1 … n (phase 13): a number is missing, repeated, out of order or no
  /// whole number.
  useCaseStepNumbering,

  /// An extension's label (the first word of its headline, `2a`: a number
  /// and letters) names another step than its branch step's number, or is
  /// used by an earlier extension of the same use case (phase 13). A headline
  /// without a label is not read.
  extensionLabelMismatch,

  /// An extension's branch or resume step is a step of another use case
  /// (phase 13).
  extensionTargetForeign,

  /// An extension that resumes (`returnKind: resumeAtStep`) names no resume
  /// step, or one that does not resume names one (phase 13).
  resumeStepMissing,
}

/// One problem found while validating a document.
class SpecValidationError {
  /// The document path the problem is anchored at.
  final String path;

  /// The category of problem.
  final SpecValidationCode code;

  /// A human-readable description.
  final String message;

  /// All three are required, so no finding can be reported without saying
  /// where it is — validation returns a list rather than throwing, and an
  /// entry with no [path] would be unactionable among dozens. [code] is the
  /// stable half of the pair: the wording of [message] is free to improve, so
  /// callers that group, count or suppress findings must key on the code.
  const SpecValidationError({
    required this.path,
    required this.code,
    required this.message,
    this.line,
  });

  /// The line the finding concerns inside the value at [path], 1-based, when
  /// it has one: the line of an embedded member's stored YAML text (phase
  /// 11). `null` for every other finding.
  final int? line;

  /// Whether the finding is a warning rather than an error: only
  /// [SpecValidationCode.embeddedComments] is (the precedent of the DocSpecs
  /// tier, whose one warning is `unknownKind`). A warning does not make a
  /// document invalid.
  bool get isWarning => code == SpecValidationCode.embeddedComments;

  @override
  String toString() => '[${code.name}] $path: $message';
}

/// Validates [stored] against [model]. Returns an empty list when the document is
/// valid; otherwise one [SpecValidationError] per problem, in a stable order:
/// the ten phases of SOM §9 (content paths, forms, lists, `@OneOf` cases,
/// references, stated counts, derived values, generation units, then the link
/// checks of [validateLinks] as phases 9 and 10), the embedded members as
/// phase 11, then the review-annotation findings. A document whose findings
/// are all warnings ([SpecValidationError.isWarning]) is valid.
///
/// [schemas] finds the JSON Schemas of embedded members (SOM §11.3 rule 7);
/// by default the copies bundled with the runtime.
///
/// A document of a release in work is checked as the release has it so far
/// ([SpecChangeWriter.releaseView]): its release change marks (SOM §11.9.3)
/// are the release's own values — no review decides them, a round end only
/// removes them — so phases 1–10 read them accepted. Review marks stay
/// pending as before. The embedded members (phase 11: checked as written,
/// SOM §11.3), the review annotations and the heading change ids are checked
/// on the document as stored.
List<SpecValidationError> validateDocument(
  SpecModel model,
  SpecDocument stored, {
  SpecSchemaResolver? schemas,
}) {
  final doc = _holdsReleaseChangeMarks(stored)
      ? SpecChangeWriter.releaseView(stored, model: model, schemas: schemas)
      : stored;
  final refl = SpecReflection(model);
  final errors = <SpecValidationError>[];

  List<String> sorted(Iterable<String> keys) => keys.toList()..sort();

  // 1. Content/scalar/enum leaves.
  for (final path in sorted(doc.contentPaths)) {
    final res = refl.resolve(path);
    if (res == null) {
      errors.add(_dangling(path));
      continue;
    }
    // A form node is the one non-leaf that legitimately carries content: it is
    // the form's preamble, the free text before the first field line (SOM §11.4
    // rule 7), stored in the same `content` slot a plain section's body uses.
    // A wrapper section (`TextSection`, …) is the other: its class is not
    // exported, so it resolves to no class and its text is stored at its own
    // path, the way the YAML codec writes it (SpecFieldKind.section).
    final isWrapperSection =
        res.kind == SpecNodeKind.section && res.targetClass == null;
    if (!res.isValueLeaf &&
        res.kind != SpecNodeKind.form &&
        !isWrapperSection) {
      errors.add(
        SpecValidationError(
          path: path,
          code: SpecValidationCode.kindMismatch,
          message:
              'expected a value leaf but path resolves to ${res.kind.name}',
        ),
      );
      continue;
    }
    if (res.kind == SpecNodeKind.scalar) {
      final type = res.field?.type;
      final value = doc.content(path);
      if (!somTypedTextReadable(type, value)) {
        errors.add(
          SpecValidationError(
            path: path,
            code: SpecValidationCode.valueTypeMismatch,
            message:
                'holds "$value", which is not readable as '
                '${somScalarBase(type)}',
          ),
        );
      }
    }
  }

  // 2. Form sections.
  for (final path in sorted(doc.formPaths)) {
    final res = refl.resolve(path);
    if (res == null) {
      errors.add(_dangling(path));
      continue;
    }
    if (res.kind != SpecNodeKind.form || res.field == null) {
      errors.add(
        SpecValidationError(
          path: path,
          code: SpecValidationCode.kindMismatch,
          message:
              'expected a form section but path resolves to ${res.kind.name}',
        ),
      );
      continue;
    }
    final declared = {for (final ff in res.field!.formFields) ff.name: ff};
    for (final name in sorted(doc.formFieldNames(path))) {
      final spec = declared[name];
      if (spec == null) {
        errors.add(
          SpecValidationError(
            path: path,
            code: SpecValidationCode.unknownFormField,
            message: 'form field "$name" is not declared on ${res.field!.name}',
          ),
        );
        continue;
      }
      if (spec.enumValues.isEmpty) {
        final text = _typedValue(doc.formField(path, name), spec);
        // A stated count (`countOf`) is checked by `countMismatch`, which
        // already reports text that is no whole number; one finding is enough.
        if (spec.countOf.isEmpty &&
            spec.productOf.isEmpty &&
            spec.rankOf == null &&
            !somTypedTextReadable(spec.type, text)) {
          errors.add(
            SpecValidationError(
              path: path,
              code: SpecValidationCode.valueTypeMismatch,
              message:
                  'form field "$name" holds "$text", which is not readable '
                  'as ${somScalarBase(spec.type)}',
            ),
          );
        }
        continue;
      }
      final value = _typedValue(doc.formField(path, name), spec);
      // Absence is not a bad value: an empty field is what every other tier
      // reads as "not set", and reporting it here would make a half-filled
      // document unloadable rather than incomplete.
      if (value == null || value.isEmpty) continue;
      if (!spec.enumValues.contains(value)) {
        errors.add(
          SpecValidationError(
            path: path,
            code: SpecValidationCode.enumValueUnknown,
            message:
                'form field "$name" holds "$value", which ${spec.type} does '
                'not declare (${spec.enumValues.join(', ')})',
          ),
        );
      }
    }
    // A form the document holds must fill its required fields; the declared
    // order makes the findings for one form stable.
    final slash = path.lastIndexOf('/');
    final owner = slash > 0
        ? refl.resolve(path.substring(0, slash))?.targetClass?.name
        : null;
    final formName = owner == null
        ? res.field!.name
        : '$owner.${res.field!.name}';
    for (final ff in res.field!.formFields) {
      if (!ff.required) continue;
      final value = _typedValue(doc.formField(path, ff.name), ff)?.trim();
      if (value == null || value.isEmpty) {
        errors.add(
          SpecValidationError(
            path: path,
            code: SpecValidationCode.missingRequiredField,
            message:
                'form field "${ff.name}" is required on $formName but empty',
          ),
        );
      }
    }
  }

  // 3. Lists (container kind + `@Min` count on populated lists).
  for (final path in sorted(doc.listPaths)) {
    final res = refl.resolve(path);
    if (res == null) {
      errors.add(_dangling(path));
      continue;
    }
    if (res.kind != SpecNodeKind.list || res.field == null) {
      errors.add(
        SpecValidationError(
          path: path,
          code: SpecValidationCode.kindMismatch,
          message: 'expected a list but path resolves to ${res.kind.name}',
        ),
      );
      continue;
    }
    final min = res.field!.min;
    final count = doc.listItemCount(path);
    if (min != null && count < min) {
      errors.add(
        SpecValidationError(
          path: path,
          code: SpecValidationCode.minItems,
          message: 'list holds $count item(s) but requires at least $min',
        ),
      );
    }
  }

  // 4. @OneOf discriminated subsection groups (instance tier).
  //
  // A concrete `@OneOf` container must carry ONLY the subsections whose `@Case`
  // matches the chosen discriminator value (plus the common, un-`@Case`d ones),
  // and at most one case subsection for the chosen case
  // (`codespecs_mapping.md` §8.2). The static tier (validator.dart) has
  // already checked the annotations are well-formed; here we check a document's
  // *values* against them.
  errors.addAll(_validateOneOfInstances(refl, doc));

  // 5. Cross-registry id references (instance tier).
  //
  // A reference form field holds an id that must already be declared by some
  // entry of a target registry. The static tier (validator.dart) has checked
  // the `refersTo` targets are resolvable; only here can we see whether the id
  // a document actually wrote is one the document also declares.
  errors.addAll(_validateReferenceInstances(refl, doc));

  // 6. Stated counts (instance tier).
  //
  // A form field declaring `countOf` states how many entries the document
  // holds; only the instance tier can count them.
  errors.addAll(_validateCountInstances(refl, doc));
  // 7. Derived values (instance tier).
  errors.addAll(_validateDerivedValues(refl, doc));

  // 8. Generation units (SOM §11.2 `units`, instance-tier phase 8): the ids a
  // section names must be declared, a section carrying units must route
  // something, and the register itself must be well-formed.
  errors.addAll(_validateGenerationUnits(refl, doc));

  // 9 and 10. The link checks of one document (`tom_specs_model_rules.md`
  // §9.7): phase 9 the derivations (`@DerivedFrom`, in dependency order),
  // phase 10 the links read against them (summaries, extracted links, inverse
  // ends, `@SameAs` copies). Phase 10 reads the values phase 9 derives and a
  // pending value is listed once for both, so the two report together, as
  // [validateLinks] returns them: sorted by path, then by code.
  errors.addAll(validateLinks(model, doc));

  // 11. Embedded members (SOM §11.3 rule 7): each filled embedded content
  // leaf, in path order, parsed and checked against its schema as DocSpecs
  // checks it.
  errors.addAll(_validateEmbedded(model, refl, stored, schemas));

  // 12. Section ids named in prose (`danglingProseReference`): a `[ID]` or a
  // bare id of a registry the document reaches that names no section of it.
  errors.addAll(_validateProseReferences(refl, doc));

  // 13. The shape of a use case: its step numbers, its extensions' labels,
  // branch and resume steps (`useCaseStepNumbering`, `extensionLabelMismatch`,
  // `extensionTargetForeign`, `resumeStepMissing`).
  errors.addAll(_validateUseCases(refl, doc));

  // Last: review annotations (SOM §11.9.5): malformed, misplaced or duplicated
  // comment blocks, question blocks and inline marks. Findings, never parse
  // rejections — the rest of the document still validates.
  errors.addAll(SpecReviewAnnotations(stored).validate());

  // And the heading change ids (SOM §11.2 `changes`, SOM §11.9.5
  // `changesMalformed`), in path order.
  errors.addAll(_validateChanges(stored));

  return errors;
}

/// Whether a value of [doc] (content, form field or headline) holds a release
/// change mark.
bool _holdsReleaseChangeMarks(SpecDocument doc) {
  for (final p in doc.contentPaths) {
    if (hasReleaseChangeMarks(doc.content(p)!)) return true;
  }
  for (final p in doc.formPaths) {
    for (final f in doc.formFieldNames(p)) {
      if (hasReleaseChangeMarks(doc.formField(p, f)!)) return true;
    }
  }
  for (final p in doc.headlinePaths) {
    if (hasReleaseChangeMarks(doc.headline(p)!)) return true;
  }
  return false;
}

/// One `changesMalformed` per section whose heading change ids are not a
/// list of distinct change items ([kChangeItemPattern]), naming the first
/// problem.
List<SpecValidationError> _validateChanges(SpecDocument doc) {
  final out = <SpecValidationError>[];
  for (final path in doc.changesPaths.toList()..sort()) {
    final items = doc.changes(path)!;
    final problem = changesProblem(items);
    if (problem == null) continue;
    out.add(
      SpecValidationError(
        path: path,
        code: SpecValidationCode.changesMalformed,
        message: 'heading change ids "${items.join(',')}": $problem',
      ),
    );
  }
  return out;
}

/// Phase 11: the findings of every filled embedded content leaf of [doc].
List<SpecValidationError> _validateEmbedded(
  SpecModel model,
  SpecReflection refl,
  SpecDocument doc,
  SpecSchemaResolver? schemas,
) {
  final out = <SpecValidationError>[];
  SpecSchemaResolver? resolver = schemas;
  for (final path in doc.contentPaths.toList()..sort()) {
    final res = refl.resolve(path);
    if (res == null || res.kind != SpecNodeKind.content) continue;
    final def = SpecEmbeddedContent.ofField(res.field);
    if (def == null) continue;
    resolver ??= SpecSchemaResolver();
    for (final f in checkEmbeddedStored(
      doc.content(path) ?? '',
      def,
      resolver: resolver,
      sectionId: specEmbeddedSectionId(model, doc, path),
    )) {
      out.add(
        SpecValidationError(
          path: path,
          code: f.code,
          message: f.message,
          line: f.line,
        ),
      );
    }
  }
  return out;
}

/// The constant part of a qualified `EnumType.constant` `@Case` token (or the
/// whole string when it is not qualified).
String _caseConstant(String token) {
  final dot = token.indexOf('.');
  return dot >= 0 ? token.substring(dot + 1) : token;
}

/// Instance-tier `@OneOf`/`@Case` check: for every `@OneOf` container
/// instance present in [doc], verify the populated case subsections match the
/// chosen discriminator value.
List<SpecValidationError> _validateOneOfInstances(
  SpecReflection refl,
  SpecDocument doc,
) {
  final errors = <SpecValidationError>[];

  // Every section-instance path present in the document: each stored value path
  // plus all of its ancestor prefixes (a container's own discriminator form
  // lives at `<container>/content`, so the container path is always a prefix of
  // a populated path).
  final sectionPaths = <String>{};
  void addPrefixes(String full) {
    final segs = full.split('/');
    final buf = StringBuffer();
    for (var i = 0; i < segs.length; i++) {
      if (i > 0) buf.write('/');
      buf.write(segs[i]);
      sectionPaths.add(buf.toString());
    }
  }

  for (final p in doc.contentPaths) {
    addPrefixes(p);
  }
  for (final p in doc.formPaths) {
    addPrefixes(p);
  }
  for (final p in doc.listPaths) {
    addPrefixes(p);
  }
  for (final p in doc.headlinePaths) {
    addPrefixes(p);
  }

  for (final path in sectionPaths.toList()..sort()) {
    final res = refl.resolve(path);
    final cls = res?.targetClass;
    if (cls == null) continue;
    final oneOf = cls.annotation('OneOf');
    if (oneOf == null) continue;
    final discriminator = oneOf.argument('discriminator') as String?;
    if (discriminator == null || discriminator.isEmpty) continue;

    // Read the chosen discriminator value from the container's own @Form.
    SpecField? formHolder;
    for (final f in cls.fields) {
      if (f.kind == SpecFieldKind.form &&
          f.formFields.any((ff) => ff.name == discriminator)) {
        formHolder = f;
        break;
      }
    }
    if (formHolder == null) continue; // static tier flagged the mismatch
    // The discriminator is an enum: under review it reads as its old value.
    final chosen = somTypedReading(
      doc.formField('$path/${refl.fieldSegment(formHolder)}', discriminator),
    );
    if (chosen == null || chosen.isEmpty) continue; // no case chosen yet

    // Inspect each case-bound subsection: present + not-selected → mismatch.
    final presentForChosen = <String>[];
    for (final f in cls.fields) {
      final caseConstants = <String>{
        for (final a in f.annotations)
          if (a.name == 'Case' && a.argument('value') is String)
            _caseConstant(a.argument('value') as String),
      };
      if (caseConstants.isEmpty) continue; // common subsection — always allowed
      final childPath = '$path/${refl.fieldSegment(f)}';
      if (!doc.hasValuesUnder(childPath)) continue;
      if (caseConstants.contains(chosen)) {
        presentForChosen.add(f.name);
      } else {
        errors.add(
          SpecValidationError(
            path: childPath,
            code: SpecValidationCode.oneOfCaseMismatch,
            message:
                'subsection "${f.name}" is present but the chosen '
                '$discriminator="$chosen" does not select it '
                '(cases: ${(caseConstants.toList()..sort()).join(', ')})',
          ),
        );
      }
    }
    if (presentForChosen.length > 1) {
      presentForChosen.sort();
      errors.add(
        SpecValidationError(
          path: path,
          code: SpecValidationCode.oneOfCaseMismatch,
          message:
              'chosen $discriminator="$chosen" selects more than one '
              'populated subsection (${presentForChosen.join(', ')}) — at most '
              'one case subsection may be present',
        ),
      );
    }
  }

  return errors;
}

/// Instance-tier cross-registry reference check: every id written into
/// a `refersTo` form field must be declared by some entry of one of its target
/// registries *in this document*.
///
/// The pass is two sweeps over the document's form sections, so it costs one
/// extra walk rather than a resolve per reference:
///
///  1. **Declare.** Every form instance whose class carries `@SectionId(X)` and
///     declares form field `f` contributes its value of `f` to the registry key
///     `X.f`. Every item of a list whose element class carries `@SectionId(X)`
///     additionally contributes its *effective* section id — stored, else
///     positional, see [effectiveListItemSectionId] — to the reserved key
///     `X.@sectionId`. That second half is what makes a registry keeping its id
///     nowhere but the section id (a functional requirement) referenceable at
///     all. Registries are keyed by `<SECTIONID>.<slot>` exactly as
///     `Field.refersTo` writes them, so the lookup is a map hit.
///  2. **Resolve.** Every form instance holding a `refersTo` field checks its
///     value against those sets. A value naming several ids writes them
///     comma-separated, so each segment resolves independently — a single- and
///     a multi-valued reference need no different declaration.
///
/// A value is valid when it resolves in **any** listed registry: some fields
/// legitimately accept an id from more than one (a screen transition outcome is
/// a system error code *or* a validation message template).
///
/// An empty value is not a dangling reference — it means "not filled in yet",
/// which is the schema-completeness concern this validator deliberately leaves
/// to its caller.
///
/// **Cross-document references.** A reference whose target registry the
/// document's own root cannot reach is skipped rather than reported. Such a
/// reference is a *cross-document* one — a delivery acceptance criterion citing
/// a functional requirement, a screen citing an authorization role — and the
/// registry it names is absent from the document by construction, not
/// undeclared. Reporting it would fail a specification the author wrote
/// correctly. The check therefore runs only where it can actually decide, which
/// is where every target registry is in scope; see [_registryScope]. Its
/// counterpart is a static rule (`tom_specs_model_rules.md` §6.2): every target
/// must be reachable from at least one root that reaches the referring field,
/// so no declaration ends up unverifiable everywhere.
List<SpecValidationError> _validateReferenceInstances(
  SpecReflection refl,
  SpecDocument doc,
) {
  final errors = <SpecValidationError>[];
  final scope = _registryScope(refl, doc);

  // Resolve every form path once; both sweeps read the same resolutions.
  // A form resolution names the form *field*, not a class — the section id a
  // registry key is written against belongs to the class the form sits on, so
  // [_resolvedForms] resolves the owner from the parent path.
  final forms = _resolvedForms(refl, doc);

  // 1. Declare.
  final decl = _referenceDeclarations(refl, doc, forms);
  final declared = decl.declared;
  final headlines = decl.headlines;

  // The aliases of a field's `@sectionId` registries (rule 8): computed over
  // the union of its targets, so a name two of them carry names neither.
  final aliasCache = <String, Map<String, String>>{};
  Map<String, String> aliasesOf(List<String> targets) => aliasCache.putIfAbsent(
    targets.join(','),
    () => specReferenceAliases({for (final t in targets) ...?headlines[t]}),
  );

  // 2. Resolve.
  for (final form in forms) {
    for (final ff in form.field.formFields) {
      if (ff.refersTo.isEmpty) continue;
      final value = _typedValue(doc.formField(form.path, ff.name), ff);
      if (value == null || value.trim().isEmpty) continue;

      // One id, unless the field says it holds several. Decidable without the
      // registries, so it is checked before the scope test below.
      if (!ff.multiple) {
        final ids = [
          for (final s in value.split(','))
            if (s.trim().isNotEmpty) s.trim(),
        ];
        if (ids.length > 1) {
          errors.add(
            SpecValidationError(
              path: form.path,
              code: SpecValidationCode.multipleReferences,
              message:
                  'form field "${ff.name}" holds ${ids.length} references '
                  '(${ids.join(', ')}) but takes one',
            ),
          );
        }
      }

      // Every target must be in scope, not merely one of them: a disjunction
      // says the id may come from any of the listed registries, so one absent
      // registry is enough to make "no registry declares it" unsound — the id
      // could legitimately be declared by the one this document cannot see.
      if (!ff.refersTo.every((t) => scope.contains(_registrySectionId(t)))) {
        continue;
      }

      for (final segment in value.split(',')) {
        final id = segment.trim();
        if (id.isEmpty) continue;
        final resolves =
            ff.refersTo.any(
              (target) => declared[target]?.contains(id) ?? false,
            ) ||
            aliasesOf(ff.refersTo).containsKey(id);
        if (resolves) continue;
        errors.add(
          SpecValidationError(
            path: form.path,
            code: SpecValidationCode.danglingReference,
            message:
                'form field "${ff.name}" references "$id", which no entry of '
                '${ff.refersTo.length == 1 ? 'registry' : 'registries'} '
                '${ff.refersTo.join(', ')} declares',
          ),
        );
      }
    }
  }

  return errors;
}

/// Instance-tier stated-count check: every non-empty value of a
/// `countOf` form field must be a whole number equal to the number of entries
/// the document holds.
///
/// An **entry** is a list item whose element class carries `@SectionId(X)`.
/// A target `X` counts every such entry; `X.f=v` counts only the entries one of
/// whose own forms — a form member of the entry, at `<item>/<member>` — holds
/// `v` in form field `f`, and `X.f=a|b` those holding either alternative. A
/// target is read as a [SpecPlaceFilter]. The count is the sum over the
/// targets. As with the reference check, a target whose section id the
/// document's root cannot reach — or that is no filter at all — makes the
/// field undecidable here, so it is skipped rather than reported, and an
/// empty value is completeness, not a count.
List<SpecValidationError> _validateCountInstances(
  SpecReflection refl,
  SpecDocument doc,
) {
  final forms = _resolvedForms(refl, doc);
  if (!forms.any(
    (f) => f.field.formFields.any((ff) => ff.countOf.isNotEmpty),
  )) {
    return const [];
  }
  final scope = _registryScope(refl, doc);

  // Every entry, by its class's section id, with the form values its own form
  // members hold.
  final entriesById = <String, List<String>>{};
  for (final listPath in doc.listPaths.toList()..sort()) {
    for (final item in doc.listItems(listPath)) {
      final id = refl.resolve(item)?.targetClass?.sectionId;
      if (id == null || id.isEmpty) continue;
      (entriesById[id] ??= []).add(item);
    }
  }
  final valuesByItem = <String, Map<String, Set<String>>>{};
  for (final path in doc.formPaths) {
    final slash = path.lastIndexOf('/');
    if (slash <= 0) continue;
    final owner = path.substring(0, slash);
    final res = refl.resolve(path);
    if (res == null || res.field == null) continue;
    for (final ff in res.field!.formFields) {
      final v = _typedValue(doc.formField(path, ff.name), ff)?.trim();
      if (v == null || v.isEmpty) continue;
      ((valuesByItem[owner] ??= {})[ff.name] ??= {}).add(v);
    }
  }

  // A target written `./…` counts only the entries beneath [owner], the
  // section holding the form, one written `../…` those beneath its parent;
  // any other target counts the whole document. `X.f=a|b` counts the
  // entries whose `f` holds one of the alternatives.
  int countTarget(SpecPlaceFilter target, String owner) {
    final within = target.within(owner);
    bool inScope(String item) => within == null || item.startsWith('$within/');
    final field = target.field;
    return (entriesById[target.sectionId] ?? const <String>[])
        .where(inScope)
        .where(
          (item) =>
              field == null ||
              target.matches(valuesByItem[item]?[field] ?? const <String>{}),
        )
        .length;
  }

  final errors = <SpecValidationError>[];
  for (final form in forms) {
    for (final ff in form.field.formFields) {
      if (ff.countOf.isEmpty) continue;
      final stated = _typedValue(doc.formField(form.path, ff.name), ff)?.trim();
      if (stated == null || stated.isEmpty) continue;
      // A target that is no filter, or whose entries the root cannot reach,
      // makes the count undecidable here: skipped, never reported.
      final targets = [
        for (final t in ff.countOf) SpecPlaceFilter.tryParseCount(t),
      ];
      if (!targets.every(
        (t) => t != null && scope.contains(_registrySectionId(t.sectionId)),
      )) {
        continue;
      }
      final owner = form.path.substring(0, form.path.lastIndexOf('/'));
      final counted = targets
          .map((t) => countTarget(t!, owner))
          .fold(0, (a, b) => a + b);
      final written = ff.countOf.join(' + ');
      if (!RegExp(r'^[0-9]+$').hasMatch(stated)) {
        errors.add(
          SpecValidationError(
            path: form.path,
            code: SpecValidationCode.countMismatch,
            message:
                'form field "${ff.name}" states "$stated", which is not a whole '
                'number — it counts $written, of which the document holds '
                '$counted',
          ),
        );
      } else if (int.parse(stated) != counted) {
        errors.add(
          SpecValidationError(
            path: form.path,
            code: SpecValidationCode.countMismatch,
            message:
                'form field "${ff.name}" states $stated, but the document '
                'holds $counted (counting $written)',
          ),
        );
      }
    }
  }
  return errors;
}

/// Instance-tier derived-value check: a `productOf` field must hold
/// the product of its operands, and a `rankOf` field must rank the instances
/// of its form by their score, highest first.
///
/// **Operands.** A plain operand is a field of the same form; `F.x` is field
/// `x` of the form `F` beside it, at `<owner>/F` where `<owner>` is the
/// section holding this form. A numeric operand contributes its number, an
/// enum operand its 1-based position among the enum's values. When the value
/// or any operand is empty — or an operand is unreadable, which other checks
/// report — the product is undecidable and is skipped.
///
/// **Precision.** The stated number is held to the precision it is written
/// in: `2.8` matches 0.7 × 4.0, and `15` matches 3 × 5, but `2.9` does not.
///
/// **Ranks.** Over every instance of the same form whose rank and score are
/// both filled, the ranks must be the whole numbers 1 to n, each once, and an
/// instance may not rank below one that scores lower. Equal scores take their
/// ranks in any order. Each offending instance is reported once.
List<SpecValidationError> _validateDerivedValues(
  SpecReflection refl,
  SpecDocument doc,
) {
  final forms = _resolvedForms(refl, doc);
  if (!forms.any(
    (f) => f.field.formFields.any(
      (ff) => ff.productOf.isNotEmpty || ff.rankOf != null,
    ),
  )) {
    return const [];
  }
  final errors = <SpecValidationError>[];
  final numberPattern = RegExp(r'^-?[0-9]+(\.[0-9]+)?$');

  // The number a filled form field contributes, or null when it is empty or
  // unreadable.
  double? numberOf(String formPath, FormFieldSpec spec) {
    final v = _typedValue(doc.formField(formPath, spec.name), spec)?.trim();
    if (v == null || v.isEmpty) return null;
    if (spec.enumValues.isNotEmpty) {
      final i = spec.enumValues.indexOf(v);
      return i < 0 ? null : (i + 1).toDouble();
    }
    return numberPattern.hasMatch(v) ? double.parse(v) : null;
  }

  // The form at [path] and the spec of its field [name], or null.
  FormFieldSpec? specAt(String path, String name) {
    final res = refl.resolve(path);
    if (res == null || res.kind != SpecNodeKind.form) return null;
    for (final ff in res.field?.formFields ?? const <FormFieldSpec>[]) {
      if (ff.name == name) return ff;
    }
    return null;
  }

  final ranked =
      <
        String,
        List<({String path, String name, String stated, double score})>
      >{};

  for (final form in forms) {
    final owner = form.path.substring(0, form.path.lastIndexOf('/'));
    for (final ff in form.field.formFields) {
      if (ff.productOf.isNotEmpty) {
        final stated = _typedValue(
          doc.formField(form.path, ff.name),
          ff,
        )?.trim();
        if (stated != null && stated.isNotEmpty) {
          double? product = 1;
          for (final operand in ff.productOf) {
            final dot = operand.indexOf('.');
            final path = dot < 0
                ? form.path
                : '$owner/${operand.substring(0, dot)}';
            final name = dot < 0 ? operand : operand.substring(dot + 1);
            final spec = specAt(path, name);
            final n = spec == null ? null : numberOf(path, spec);
            if (n == null) {
              product = null;
              break;
            }
            product = product! * n;
          }
          final operands = ff.productOf.join(' × ');
          if (!numberPattern.hasMatch(stated)) {
            errors.add(
              SpecValidationError(
                path: form.path,
                code: SpecValidationCode.derivedValueMismatch,
                message:
                    'form field "${ff.name}" states "$stated", which is not a '
                    'number — it is the product $operands',
              ),
            );
          } else if (product != null) {
            final dot = stated.indexOf('.');
            final decimals = dot < 0 ? 0 : stated.length - dot - 1;
            final tolerance = 0.5 * _pow10(-decimals) + 1e-9;
            if ((double.parse(stated) - product).abs() > tolerance) {
              errors.add(
                SpecValidationError(
                  path: form.path,
                  code: SpecValidationCode.derivedValueMismatch,
                  message:
                      'form field "${ff.name}" states $stated, but $operands '
                      'gives ${_formatNumber(product)}',
                ),
              );
            }
          }
        }
      }
      final by = ff.rankOf;
      if (by != null) {
        final stated = _typedValue(
          doc.formField(form.path, ff.name),
          ff,
        )?.trim();
        final scoreSpec = specAt(form.path, by);
        final score = scoreSpec == null ? null : numberOf(form.path, scoreSpec);
        if (stated != null && stated.isNotEmpty && score != null) {
          (ranked['${form.cls.name}#${form.field.name}#${ff.name}'] ??= []).add(
            (path: form.path, name: ff.name, stated: stated, score: score),
          );
        }
      }
    }
  }

  for (final group in ranked.values) {
    final n = group.length;
    final rankOf = <String, int>{};
    final seen = <int, int>{};
    for (final e in group) {
      if (!RegExp(r'^[0-9]+$').hasMatch(e.stated)) continue;
      final r = int.parse(e.stated);
      rankOf[e.path] = r;
      seen[r] = (seen[r] ?? 0) + 1;
    }
    for (final e in group) {
      final r = rankOf[e.path];
      String? problem;
      if (r == null) {
        problem = 'states "${e.stated}", which is not a whole number';
      } else if (r < 1 || r > n || seen[r]! > 1) {
        problem =
            'states rank $r, but the $n ranked entries take the ranks '
            '1 to $n, each once';
      } else {
        for (final o in group) {
          final ro = rankOf[o.path];
          if (ro != null && o.score < e.score && ro < r) {
            problem =
                'ranks $r with score ${_formatNumber(e.score)}, below '
                'an entry ranked $ro with the lower score '
                '${_formatNumber(o.score)}';
            break;
          }
        }
      }
      if (problem != null) {
        errors.add(
          SpecValidationError(
            path: e.path,
            code: SpecValidationCode.derivedValueMismatch,
            message: 'form field "${e.name}" $problem',
          ),
        );
      }
    }
  }
  // Like every phase's group, the findings are ordered by path; the sort is
  // stable, so a path's own findings keep the order they were found in.
  final ordered = [for (var i = 0; i < errors.length; i++) (i, errors[i])]
    ..sort((a, b) {
      final byPath = a.$2.path.compareTo(b.$2.path);
      return byPath != 0 ? byPath : a.$1.compareTo(b.$1);
    });
  return [for (final e in ordered) e.$2];
}

/// Instance-tier generation-unit check (SOM §11.2, phase 8).
///
/// A **generation-unit entry** is a list item whose class carries
/// `@NoArtifact(generation)` and declares a form field `unitId`; a **mapping**
/// is a list item whose class carries `@NoArtifact(generation)` and declares a
/// form field `area`; an **emitter** is such a list item declaring a form
/// field `emitter`. All three are recognised by these facts, never by class
/// name. Entries and mappings are visited in sorted list-path order, each
/// list's items in their stored order — that order decides which of two
/// entries declaring one `unitId` is "the second". An entry or mapping whose
/// form holds no value at all is absence (an item just added), not a finding.
///
/// Findings, all at the list item's path for the register and at the section's
/// path for `units`: `duplicateUnitId`, `unitBuildsNothing`,
/// `unitAreaMalformed`, `unitEmitterUnknown`, then per section carrying `units` one `unknownUnit`
/// per undeclared id (in the order written) and `unitsUnrouted`. The group is
/// sorted by path, stably, like every phase's.
List<SpecValidationError> _validateGenerationUnits(
  SpecReflection refl,
  SpecDocument doc,
) {
  final errors = <SpecValidationError>[];
  final declared = <String>{};
  for (final listPath in doc.listPaths.toList()..sort()) {
    for (final item in doc.listItems(listPath)) {
      final cls = refl.resolve(item)?.targetClass;
      if (cls == null || cls.noArtifact?.reason != 'generation') continue;

      final unitForm = _formDeclaring(cls, 'unitId');
      if (unitForm != null) {
        final formPath = specPathJoin(item, refl.fieldSegment(unitForm));
        String value(String f) => doc.formField(formPath, f)?.trim() ?? '';
        if (doc.formFieldNames(formPath).isNotEmpty) {
          final id = value('unitId');
          if (id.isNotEmpty && !declared.add(id)) {
            errors.add(
              SpecValidationError(
                path: item,
                code: SpecValidationCode.duplicateUnitId,
                message: 'generation unit "$id" is declared twice',
              ),
            );
          }
          if (value('deploymentTarget').isEmpty && value('component').isEmpty) {
            errors.add(
              SpecValidationError(
                path: item,
                code: SpecValidationCode.unitBuildsNothing,
                message:
                    'generation unit "$id" builds neither a deploymentTarget '
                    'nor a component',
              ),
            );
          }
        }
      }

      final areaForm = _formDeclaring(cls, 'area');
      if (areaForm != null) {
        final formPath = specPathJoin(item, refl.fieldSegment(areaForm));
        final area = doc.formField(formPath, 'area')?.trim() ?? '';
        if (area.isNotEmpty && !_unitAreaCode.hasMatch(area)) {
          errors.add(
            SpecValidationError(
              path: item,
              code: SpecValidationCode.unitAreaMalformed,
              message: 'mapping area "$area" is not an area code (CE-…)',
            ),
          );
        }
      }

      final emitterForm = _formDeclaring(cls, 'emitter');
      if (emitterForm != null) {
        final formPath = specPathJoin(item, refl.fieldSegment(emitterForm));
        final emitter = doc.formField(formPath, 'emitter')?.trim() ?? '';
        if (emitter.isNotEmpty && !kSpecStandardEmitters.contains(emitter)) {
          errors.add(
            SpecValidationError(
              path: item,
              code: SpecValidationCode.unitEmitterUnknown,
              message:
                  'emitter "$emitter" is no standard emitter '
                  '(${kSpecStandardEmitters.join(', ')})',
            ),
          );
        }
      }
    }
  }

  for (final path in doc.unitsPaths.toList()..sort()) {
    for (final id in _splitUnits(doc.units(path))) {
      if (!declared.contains(id)) {
        errors.add(
          SpecValidationError(
            path: path,
            code: SpecValidationCode.unknownUnit,
            message: 'units names "$id", which no generation unit declares',
          ),
        );
      }
    }
    final res = refl.resolve(path);
    if (res != null && !_routesToCodeSpecs(refl, res)) {
      errors.add(
        SpecValidationError(
          path: path,
          code: SpecValidationCode.unitsUnrouted,
          message: 'units is set on a section that routes nothing to CodeSpecs',
        ),
      );
    }
  }

  final ordered = [for (var i = 0; i < errors.length; i++) (i, errors[i])]
    ..sort((a, b) {
      final byPath = a.$2.path.compareTo(b.$2.path);
      return byPath != 0 ? byPath : a.$1.compareTo(b.$1);
    });
  return [for (final e in ordered) e.$2];
}

/// A stored comma-joined `units` value (SOM §11.2) as its unit ids: split at
/// the commas, each trimmed, empty pieces dropped; `null` reads as none.
List<String> _splitUnits(String? units) => [
  if (units != null)
    for (final u in units.split(','))
      if (u.trim().isNotEmpty) u.trim(),
];

/// `CE-` followed by one or more capital letters — the area-code shape.
final RegExp _unitAreaCode = RegExp(r'^CE-[A-Z]+$');

/// The form field of [cls] that declares a form field named [name], or `null`.
SpecField? _formDeclaring(SpecClass cls, String name) {
  for (final f in cls.fields) {
    if (f.kind == SpecFieldKind.form &&
        f.formFields.any((ff) => ff.name == name)) {
      return f;
    }
  }
  return null;
}

/// Whether the section [res] resolves to routes anything to CodeSpecs — the
/// `unitsUnrouted` test.
///
/// A class *routes* when it carries `@CodeSpecKind` or declares a field that
/// carries one (a field-level override routes that field's values). A class
/// node (root, section, complex, complex list item) routes when any class
/// reachable from its class ([SpecReflection.reachableClassNames], itself
/// included) routes. Any other node (a content, scalar or enum leaf, a form, a
/// list, a scalar list item) routes when its field carries `@CodeSpecKind`,
/// when the class declaring it — the class at the parent path — carries one,
/// or when it is a list of complex items some class reachable from whose
/// element class routes.
bool _routesToCodeSpecs(SpecReflection refl, SpecResolution res) {
  bool routes(String name) {
    final cls = refl.classNamed(name);
    return cls != null &&
        (cls.codeSpecKind != null ||
            cls.fields.any((f) => f.codeSpecKind != null));
  }

  bool reachRoutes(String type) => refl.reachableClassNames(type).any(routes);

  final target = res.targetClass;
  if (target != null) return reachRoutes(target.name);
  final field = res.field;
  if (field == null) return false;
  if (field.codeSpecKind != null) return true;
  final slash = res.path.lastIndexOf('/');
  final owner = slash > 0
      ? refl.resolve(res.path.substring(0, slash))?.targetClass
      : null;
  if (owner?.codeSpecKind != null) return true;
  final element = field.elementType;
  return field.kind == SpecFieldKind.list &&
      field.elementIsComplex &&
      element != null &&
      reachRoutes(element);
}

double _pow10(int exponent) {
  var v = 1.0;
  for (var i = 0; i < exponent.abs(); i++) {
    v *= 10;
  }
  return exponent < 0 ? 1 / v : v;
}

String _formatNumber(double v) =>
    v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Every form instance in [doc] with its field and the class it sits on, in
/// path order — the shape both the reference and the count check sweep.
List<({String path, SpecClass cls, SpecField field})> _resolvedForms(
  SpecReflection refl,
  SpecDocument doc,
) {
  final forms = <({String path, SpecClass cls, SpecField field})>[];
  for (final path in doc.formPaths.toList()..sort()) {
    final res = refl.resolve(path);
    if (res == null || res.kind != SpecNodeKind.form || res.field == null) {
      continue;
    }
    final slash = path.lastIndexOf('/');
    if (slash <= 0) continue;
    final cls = refl.resolve(path.substring(0, slash))?.targetClass;
    if (cls == null) continue;
    forms.add((path: path, cls: cls, field: res.field!));
  }
  return forms;
}

/// What [doc] declares for the reference check: per registry key
/// (`<SECTIONID>.<formField>` or `<SECTIONID>.@sectionId`) the ids its entries
/// carry, and per `@sectionId` key the headline of each entry (the source of
/// the references by name, rule 8). The instance tier resolves a document's
/// references against its own; the document-set check against those of every
/// document of the set.
class SpecReferenceDeclarations {
  /// Registry key → the ids declared under it.
  final Map<String, Set<String>> declared;

  /// `@sectionId` registry key → entry id → headline.
  final Map<String, Map<String, String>> headlines;

  /// Both maps.
  const SpecReferenceDeclarations(this.declared, this.headlines);
}

/// The reference declarations of [doc] ([SpecReferenceDeclarations]);
/// [forms] its resolved forms, when the caller has them.
SpecReferenceDeclarations specReferenceDeclarations(
  SpecReflection refl,
  SpecDocument doc,
) => _referenceDeclarations(refl, doc, _resolvedForms(refl, doc));

SpecReferenceDeclarations _referenceDeclarations(
  SpecReflection refl,
  SpecDocument doc,
  List<({String path, SpecClass cls, SpecField field})> forms,
) {
  final declared = <String, Set<String>>{};
  // The headlines of the entries of each `@sectionId` registry: id → headline.
  final headlines = <String, Map<String, String>>{};
  for (final form in forms) {
    final sectionId = form.cls.sectionId;
    if (sectionId == null || sectionId.isEmpty) continue;
    for (final ff in form.field.formFields) {
      final value = _typedValue(doc.formField(form.path, ff.name), ff);
      if (value == null || value.trim().isEmpty) continue;
      declared
          .putIfAbsent('$sectionId.${ff.name}', () => <String>{})
          .add(value.trim());
    }
  }

  // 1b. Declare the per-item section ids under the reserved `@sectionId` slot.
  // The key is the *element class's* section id, not the `-LST` container's:
  // a target names the entry, so `FRE.@sectionId` reads as "an id of some
  // functional-requirement entry".
  for (final listPath in doc.listPaths.toList()..sort()) {
    final listRes = refl.resolve(listPath);
    final pattern = listRes?.field?.sectionIdPattern;
    final stem = listRes?.field?.name ?? listPath.split('/').last;
    final items = doc.listItems(listPath);
    for (var i = 0; i < items.length; i++) {
      final elementClass = refl.resolve(items[i])?.targetClass;
      final sectionId = elementClass?.sectionId;
      if (sectionId == null || sectionId.isEmpty) continue;
      final id = effectiveListItemSectionId(
        storedId: doc.itemSectionId(items[i]),
        pattern: pattern,
        position: i + 1,
        fallbackStem: stem,
      );
      declared
          .putIfAbsent('$sectionId.$kSectionIdSlot', () => <String>{})
          .add(id);
      headlines.putIfAbsent('$sectionId.$kSectionIdSlot', () => {})[id] =
          applyInlineMarksText(doc.headline(items[i]) ?? '', accept: false);
    }
  }

  return SpecReferenceDeclarations(declared, headlines);
}

/// One filled reference field of a document: the form's path, its field and
/// its value as the reference check reads it.
typedef SpecReferenceValue = ({String path, FormFieldSpec field, String value});

/// Every filled reference (`refersTo`) form field of [doc], in path order.
List<SpecReferenceValue> specReferenceValues(
  SpecReflection refl,
  SpecDocument doc,
) => [
  for (final form in _resolvedForms(refl, doc))
    for (final ff in form.field.formFields)
      if (ff.refersTo.isNotEmpty)
        if (_typedValue(doc.formField(form.path, ff.name), ff) case final v?
            when v.trim().isNotEmpty)
          (path: form.path, field: ff, value: v),
];

/// The registry section ids in scope for [doc] (`_registryScope`): those of
/// every class its roots reach.
Set<String> specRegistryScope(SpecReflection refl, SpecDocument doc) =>
    _registryScope(refl, doc);

/// The section id of the registry a `refersTo` target names.
String specRegistrySectionId(String target) => _registrySectionId(target);

/// The section id part of a registry key written `<SECTIONID>.<slot>`. A key
/// with no dot is malformed — the static tier reports it — and is treated whole
/// here so it simply fails to match any section id.
String _registrySectionId(String target) {
  final dot = target.indexOf('.');
  return dot <= 0 ? target : target.substring(0, dot);
}

/// The registry section ids that are **in scope** for [doc]: the `@SectionId`
/// of every class reachable from a document root the document actually uses.
///
/// A `refersTo` target names its registry by section id, and a document can
/// only ever declare entries of registries its own root reaches. Anything
/// outside this set is absent from the document by construction — which is
/// precisely the case the dangling-reference check must not call an error.
///
/// The roots are read off the document rather than passed in: every path begins
/// with its root's segment, so the document already says which root(s) it
/// belongs to and no caller has to know. A document spanning several roots
/// (the whole-project container) contributes the union, which is what makes a
/// project-wide validation see every sibling registry.
Set<String> _registryScope(SpecReflection refl, SpecDocument doc) {
  final ids = <String>{};
  for (final type in _documentRootTypes(refl, doc)) {
    for (final name in refl.reachableClassNames(type)) {
      final id = refl.classNamed(name)?.sectionId;
      if (id != null && id.isNotEmpty) ids.add(id);
    }
  }
  return ids;
}

/// The root types [doc] uses: the root of every path's first segment.
Set<String> _documentRootTypes(SpecReflection refl, SpecDocument doc) {
  final rootTypes = <String>{};
  void addRootOf(String path) {
    final slash = path.indexOf('/');
    final segment = slash < 0 ? path : path.substring(0, slash);
    final root = refl.rootForSegment(segment);
    if (root != null) rootTypes.add(root.type);
  }

  for (final p in doc.contentPaths) {
    addRootOf(p);
  }
  for (final p in doc.formPaths) {
    addRootOf(p);
  }
  for (final p in doc.listPaths) {
    addRootOf(p);
  }
  for (final p in doc.headlinePaths) {
    addRootOf(p);
  }
  return rootTypes;
}

SpecValidationError _dangling(String path) => SpecValidationError(
  path: path,
  code: SpecValidationCode.danglingPath,
  message: 'path does not resolve to any model node',
);

/// A form field's value as the instance tier reads it: a typed value (an
/// enum, `int`, `double`, `num`, `bool`) or a reference (`refersTo`) holding
/// inline marks reads as its old value (SOM §11.9.3); any other value as
/// stored.
String? _typedValue(String? raw, FormFieldSpec spec) =>
    somIsTypedField(spec.type, spec.enumValues) || spec.refersTo.isNotEmpty
    ? somTypedReading(raw)
    : raw;

/// The value every derived number of [doc] should hold, by the rules the
/// instance tier checks (`countOf`, `productOf`, `rankOf`): one entry per form
/// field whose value is decidable, whether it is filled or not. With
/// [readProposed], values holding pending marks are read with the marks
/// accepted (the proposal `deriveFields` writes in a document under review),
/// else with them rejected. `deriveFields` writes these (step 3).
List<({String path, String field, String value})> specDerivedNumbers(
  SpecModel model,
  SpecDocument doc, {
  bool readProposed = false,
}) {
  final refl = SpecReflection(model);
  final forms = _resolvedForms(refl, doc);
  String? read(String path, FormFieldSpec ff) {
    final raw = doc.formField(path, ff.name);
    if (raw == null || !raw.contains('{')) return raw?.trim();
    return applyInlineMarksText(raw, accept: readProposed).trim();
  }

  final out = <({String path, String field, String value})>[];

  // countOf.
  final scope = _registryScope(refl, doc);
  final entriesById = <String, List<String>>{};
  for (final listPath in doc.listPaths.toList()..sort()) {
    for (final item in doc.listItems(listPath)) {
      final id = refl.resolve(item)?.targetClass?.sectionId;
      if (id == null || id.isEmpty) continue;
      (entriesById[id] ??= []).add(item);
    }
  }
  final valuesByItem = <String, Map<String, Set<String>>>{};
  for (final path in doc.formPaths) {
    final slash = path.lastIndexOf('/');
    if (slash <= 0) continue;
    final res = refl.resolve(path);
    if (res == null || res.field == null) continue;
    for (final ff in res.field!.formFields) {
      final v = read(path, ff);
      if (v == null || v.isEmpty) continue;
      ((valuesByItem[path.substring(0, slash)] ??= {})[ff.name] ??= {}).add(v);
    }
  }
  for (final form in forms) {
    final owner = form.path.substring(0, form.path.lastIndexOf('/'));
    for (final ff in form.field.formFields) {
      if (ff.countOf.isEmpty) continue;
      final targets = [
        for (final t in ff.countOf) SpecPlaceFilter.tryParseCount(t),
      ];
      if (!targets.every(
        (t) => t != null && scope.contains(_registrySectionId(t.sectionId)),
      )) {
        continue;
      }
      var counted = 0;
      for (final t in targets) {
        for (final item in entriesById[t!.sectionId] ?? const <String>[]) {
          final within = t.within(owner);
          if (within != null && !item.startsWith('$within/')) continue;
          if (t.field != null &&
              !t.matches(valuesByItem[item]?[t.field] ?? const <String>{})) {
            continue;
          }
          counted++;
        }
      }
      out.add((path: form.path, field: ff.name, value: '$counted'));
    }
  }

  // productOf, then rankOf over the products just derived.
  final numberPattern = RegExp(r'^-?[0-9]+(\.[0-9]+)?$');
  final products = <String, double>{};
  // The fraction digits each product carries: the sum of its operands', so
  // a product of decimals is written exactly (0.7 × 3 = 2.1, never
  // 2.0999999999999996).
  final productDigits = <String, int>{};
  int digitsOf(String text) {
    final dot = text.indexOf('.');
    return dot < 0 ? 0 : text.length - dot - 1;
  }

  FormFieldSpec? specAt(String path, String name) {
    final res = refl.resolve(path);
    if (res == null || res.kind != SpecNodeKind.form) return null;
    for (final ff in res.field?.formFields ?? const <FormFieldSpec>[]) {
      if (ff.name == name) return ff;
    }
    return null;
  }

  double? numberOf(String path, FormFieldSpec spec) {
    final derived = products['$path#${spec.name}'];
    if (derived != null) return derived;
    final v = read(path, spec);
    if (v == null || v.isEmpty) return null;
    if (spec.enumValues.isNotEmpty) {
      final i = spec.enumValues.indexOf(v);
      return i < 0 ? null : (i + 1).toDouble();
    }
    return numberPattern.hasMatch(v) ? double.parse(v) : null;
  }

  /// The fraction digits of the operand [spec] at [path] (0 for an enum).
  int fractionDigitsOf(String path, FormFieldSpec spec) {
    final derived = productDigits['$path#${spec.name}'];
    if (derived != null) return derived;
    if (spec.enumValues.isNotEmpty) return 0;
    return digitsOf(read(path, spec) ?? '');
  }

  for (final form in forms) {
    final owner = form.path.substring(0, form.path.lastIndexOf('/'));
    for (final ff in form.field.formFields) {
      if (ff.productOf.isEmpty) continue;
      double? product = 1;
      var digits = 0;
      for (final operand in ff.productOf) {
        final dot = operand.indexOf('.');
        final path = dot < 0
            ? form.path
            : '$owner/${operand.substring(0, dot)}';
        final name = dot < 0 ? operand : operand.substring(dot + 1);
        final spec = specAt(path, name);
        final n = spec == null ? null : numberOf(path, spec);
        if (n == null) {
          product = null;
          break;
        }
        product = product! * n;
        digits += fractionDigitsOf(path, spec!);
      }
      if (product == null) continue;
      if (digits > 15) digits = 15;
      product = double.parse(product.toStringAsFixed(digits));
      products['${form.path}#${ff.name}'] = product;
      productDigits['${form.path}#${ff.name}'] = digits;
      // Written as the field's type writes it (`3.0` in a double).
      final text = switch (somScalarBase(ff.type)) {
        'double' => somFormatDouble(product),
        'int' when product == product.roundToDouble() => '${product.round()}',
        _ => _formatNumber(product),
      };
      out.add((path: form.path, field: ff.name, value: text));
    }
  }
  final groups =
      <String, List<({String path, String name, double score, int? had})>>{};
  for (final form in forms) {
    for (final ff in form.field.formFields) {
      final by = ff.rankOf;
      if (by == null) continue;
      final scoreSpec = specAt(form.path, by);
      final score = scoreSpec == null ? null : numberOf(form.path, scoreSpec);
      if (score == null) continue;
      final had = int.tryParse(read(form.path, ff) ?? '');
      (groups['${form.cls.name}#${form.field.name}#${ff.name}'] ??= []).add((
        path: form.path,
        name: ff.name,
        score: score,
        had: had,
      ));
    }
  }
  for (final group in groups.values) {
    // Highest score first; equal scores keep the order their ranks give
    // (the rule leaves it open), then path order.
    final ordered = group.toList()
      ..sort((a, b) {
        final s = b.score.compareTo(a.score);
        if (s != 0) return s;
        final r = (a.had ?? 1 << 30).compareTo(b.had ?? 1 << 30);
        return r != 0 ? r : a.path.compareTo(b.path);
      });
    for (var i = 0; i < ordered.length; i++) {
      out.add((
        path: ordered[i].path,
        field: ordered[i].name,
        value: '${i + 1}',
      ));
    }
  }
  return out;
}

/// One filled form field the model declares deprecated (`Field.deprecated`).
class SpecDeprecatedField {
  /// The form's document path.
  final String path;

  /// The form field's name.
  final String field;

  /// The value the document holds in it.
  final String value;

  /// Why the field is deprecated and where its value belongs now.
  final String reason;

  /// Every part is required: a warning names the place, the value it would
  /// lose and where the value goes instead.
  const SpecDeprecatedField({
    required this.path,
    required this.field,
    required this.value,
    required this.reason,
  });

  @override
  String toString() => '[deprecatedField] $path $field: $reason';
}

/// The filled form fields of [doc] that [model] declares deprecated, in path
/// order, then field order.
///
/// A warning, never a finding of [validateDocument]: a document written before
/// a field was deprecated stays valid until it is migrated, and the writers
/// refuse new values ([SpecEditor.setFormValue]), so the list only shrinks.
List<SpecDeprecatedField> deprecatedFieldFindings(
  SpecModel model,
  SpecDocument doc,
) {
  final refl = SpecReflection(model);
  final out = <SpecDeprecatedField>[];
  for (final form in _resolvedForms(refl, doc)) {
    for (final ff in form.field.formFields) {
      final reason = ff.deprecated;
      if (reason == null) continue;
      final value = doc.formField(form.path, ff.name);
      if (value == null || value.isEmpty) continue;
      out.add(
        SpecDeprecatedField(
          path: form.path,
          field: ff.name,
          value: value,
          reason: reason,
        ),
      );
    }
  }
  return out;
}

/// One form preamble that holds prose (SOM §11.4 rule 7).
class SpecPreambleProse {
  /// The form's document path.
  final String path;

  /// The prose the preamble holds once its review annotations are left out:
  /// its comment, question and conflict blocks removed, its inline marks
  /// accepted ([stripAnnotationsText]), trimmed.
  final String text;

  /// Both parts are required: a warning names the place and the text a
  /// reader of the form's fields would miss.
  const SpecPreambleProse({required this.path, required this.text});

  @override
  String toString() => '[preambleProse] $path: $text';
}

/// The forms of [doc] whose preamble holds prose, in path order.
///
/// A form's preamble — the free text before its first field — is legal SOM
/// text (SOM §11.4 rule 7), the home of review annotations about the form's
/// fields. Prose there is allowed too: it may say what no field holds, or
/// qualify what the fields say. A warning, never a finding of
/// [validateDocument]: it tells a reader, and the steps of a process, that
/// the form says more than its fields, so the prose is read with them.
List<SpecPreambleProse> preambleProseFindings(
  SpecModel model,
  SpecDocument doc,
) {
  final refl = SpecReflection(model);
  final out = <SpecPreambleProse>[];
  for (final path in doc.contentPaths.toList()..sort()) {
    if (refl.resolve(path)?.kind != SpecNodeKind.form) continue;
    final text = stripAnnotationsText(doc.content(path) ?? '').trim();
    if (text.isEmpty) continue;
    out.add(SpecPreambleProse(path: path, text: text));
  }
  return out;
}

/// Phase 12: the section ids a value's prose names (`danglingProseReference`,
/// `tom_specs_model_rules.md` §6.2.8). A same-document reference `[ID]` must
/// name a section of the document: a section the document's roots reach in
/// the model (its fixed section id) or a list item it holds (its effective
/// id). A candidate is section-id shaped, its first segment a section id of
/// the model (an `[x]` or `[1]` names no section). A bare id counts only when
/// it starts with the item-id stem of a list whose entries the document can
/// hold (`INEN-INTE-` of `INEN-INTE-xxx`); one of a registry out of scope is
/// another document's, resolved in the set (`crossProseReferenceDangling`).
/// Read: content leaves and form preambles holding prose, and the text form
/// fields that are no reference, enum, code, URL or stated value; embedded
/// members are not prose.
List<SpecValidationError> _validateProseReferences(
  SpecReflection refl,
  SpecDocument doc,
) {
  final roots = _documentRootTypes(refl, doc);
  if (roots.isEmpty) return const [];
  final names = specSectionIdNames(refl, roots);
  final known = {...names.fixed, ...specItemSectionIds(refl, doc)};
  final errors = <SpecValidationError>[];

  for (final v in specProseValues(refl, doc)) {
    if (!v.text.contains('-') && !v.text.contains('[')) continue;
    final where = v.field == null ? 'the text' : 'form field "${v.field}"';
    final refs = specProseReferences(v.text);
    final seen = <String>{};
    for (final id in refs.sameDocument) {
      if (!names.isModelId(id) || known.contains(id) || !seen.add(id)) {
        continue;
      }
      errors.add(
        SpecValidationError(
          path: v.path,
          code: SpecValidationCode.danglingProseReference,
          message: '$where names [$id], which names no section of the document',
        ),
      );
    }
    for (final id in refs.bare) {
      if (!names.inScopeStem(id) || known.contains(id) || !seen.add(id)) {
        continue;
      }
      errors.add(
        SpecValidationError(
          path: v.path,
          code: SpecValidationCode.danglingProseReference,
          message: '$where names $id, which names no section of the document',
        ),
      );
    }
  }
  return errors;
}

/// Whether form field [ff] holds prose the prose-reference checks read: text,
/// no reference (`refersTo`, checked as one), enum, code, URL or stated value.
bool specProseFormField(FormFieldSpec ff) =>
    ff.enumValues.isEmpty &&
    ff.refersTo.isEmpty &&
    !ff.code &&
    !ff.url &&
    ff.countOf.isEmpty &&
    ff.productOf.isEmpty &&
    ff.rankOf == null &&
    (somScalarBase(ff.type) ?? 'String') == 'String';

/// One value holding prose: its path, its form field (null for a content
/// leaf or a form preamble) and its text.
typedef SpecProseValue = ({String path, String? field, String text});

/// The values of [doc] holding prose, in path order: content leaves and form
/// preambles that are no embedded member, and the form fields
/// [specProseFormField] accepts, empty ones left out.
Iterable<SpecProseValue> specProseValues(
  SpecReflection refl,
  SpecDocument doc,
) sync* {
  for (final path in doc.contentPaths.toList()..sort()) {
    final res = refl.resolve(path);
    if (res == null) continue;
    final prose =
        res.kind == SpecNodeKind.content ||
        res.kind == SpecNodeKind.form ||
        (res.kind == SpecNodeKind.section && res.targetClass == null);
    if (!prose || SpecEmbeddedContent.ofField(res.field) != null) continue;
    final text = doc.content(path) ?? '';
    if (text.isNotEmpty) yield (path: path, field: null, text: text);
  }
  for (final path in doc.formPaths.toList()..sort()) {
    final res = refl.resolve(path);
    if (res == null || res.kind != SpecNodeKind.form || res.field == null) {
      continue;
    }
    for (final ff in res.field!.formFields) {
      if (!specProseFormField(ff)) continue;
      final value = doc.formField(path, ff.name);
      if (value == null || value.isEmpty) continue;
      yield (path: path, field: ff.name, text: value);
    }
  }
}

/// The effective section id of every list item [doc] holds.
Set<String> specItemSectionIds(SpecReflection refl, SpecDocument doc) {
  final ids = <String>{};
  for (final listPath in doc.listPaths) {
    final listRes = refl.resolve(listPath);
    final pattern = listRes?.field?.sectionIdPattern;
    final stem = listRes?.field?.name ?? listPath.split('/').last;
    final items = doc.listItems(listPath);
    for (var i = 0; i < items.length; i++) {
      ids.add(
        effectiveListItemSectionId(
          storedId: doc.itemSectionId(items[i]),
          pattern: pattern,
          position: i + 1,
          fallbackStem: stem,
        ),
      );
    }
  }
  return ids;
}

/// The section ids of a model as the prose-reference checks read them, for
/// the roots [roots].
class SpecSectionIdNames {
  SpecSectionIdNames._(this.fixed, this._modelIds, this._stems);

  /// The fixed section ids of every class the roots reach and of its fields.
  final Set<String> fixed;

  /// The fixed section ids of the whole model.
  final Set<String> _modelIds;

  /// The item-id stems (`INEN-INTE-`) of the lists the roots reach.
  final List<String> _stems;

  /// Whether [id] is section-id shaped with a first segment the model knows.
  bool isModelId(String id) {
    if (!_sectionIdShape.hasMatch(id)) return false;
    final dash = id.indexOf('-');
    return _modelIds.contains(dash < 0 ? id : id.substring(0, dash)) ||
        _modelIds.contains(id);
  }

  /// Whether [id] carries one of the stems, with something after it.
  bool inScopeStem(String id) =>
      _stems.any((s) => id.length > s.length && id.startsWith(s));
}

final _sectionIdShape = RegExp(r'^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*$');

/// [SpecSectionIdNames] of [refl]'s model for [roots] (root type names).
SpecSectionIdNames specSectionIdNames(SpecReflection refl, Set<String> roots) {
  final fixed = <String>{};
  final stems = <String>{};
  for (final type in roots) {
    for (final name in refl.reachableClassNames(type)) {
      final c = refl.classNamed(name);
      if (c == null) continue;
      if (c.sectionId != null && c.sectionId!.isNotEmpty)
        fixed.add(c.sectionId!);
      for (final f in c.fields) {
        if (f.sectionId != null && f.sectionId!.isNotEmpty) {
          fixed.add(f.sectionId!);
        }
        final pattern = f.sectionIdPattern;
        if (pattern != null && pattern.endsWith('xxx') && pattern.length > 3) {
          stems.add(pattern.substring(0, pattern.length - 3));
        }
      }
    }
  }
  final model = <String>{};
  for (final c in refl.model.classes.values) {
    if (c.sectionId != null && c.sectionId!.isNotEmpty) model.add(c.sectionId!);
    for (final f in c.fields) {
      if (f.sectionId != null && f.sectionId!.isNotEmpty)
        model.add(f.sectionId!);
    }
  }
  return SpecSectionIdNames._(fixed, model, stems.toList()..sort());
}

/// Phase 13: the shape of a use case (SOM §9). Recognised by the model's
/// facts, never by class name: an **extension** is a list item whose class
/// has a form field `branchPoint` referring to `S.@sectionId`, and may hold a
/// `returnKind` (`resumeAtStep` resumes) and, in a member form, a
/// `resumeStep`; a **step** is a list item of class `S` holding the form field
/// `stepNumber`; a **use case** is the nearest list item above a step list.
/// Steps and extensions are read in path order, the use cases' steps in list
/// order.
List<SpecValidationError> _validateUseCases(
  SpecReflection refl,
  SpecDocument doc,
) {
  // Every list item, with its class.
  final itemClass = <String, SpecClass>{};
  final listOf = <String, String>{};
  for (final listPath in doc.listPaths.toList()..sort()) {
    for (final item in doc.listItems(listPath)) {
      final cls = refl.resolve(item)?.targetClass;
      if (cls != null) itemClass[item] = cls;
      listOf[item] = listPath;
    }
  }
  String? nearestItem(String path) {
    var p = path;
    while (true) {
      final slash = p.lastIndexOf('/');
      if (slash < 0) return null;
      p = p.substring(0, slash);
      if (listOf.containsKey(p)) return p;
    }
  }

  // The extensions, and the step classes their branch points name.
  ({SpecField form, String field})? formWith(SpecClass c, String name) {
    for (final f in c.fields) {
      if (f.kind != SpecFieldKind.form) continue;
      if (f.formFields.any((ff) => ff.name == name)) {
        return (form: f, field: name);
      }
    }
    return null;
  }

  // The step classes the model's `branchPoint` fields name, and the
  // extensions the document holds.
  final stepClasses = <String>{};
  final extensionClasses = <String>{};
  for (final c in refl.model.classes.values) {
    final branch = formWith(c, 'branchPoint');
    if (branch == null) continue;
    final ff = branch.form.formFields.firstWhere(
      (x) => x.name == 'branchPoint',
    );
    final targets = [
      for (final t in ff.refersTo)
        if (t.endsWith('.$kSectionIdSlot'))
          t.substring(0, t.length - kSectionIdSlot.length - 1),
    ];
    if (targets.isEmpty || c.sectionId == null) continue;
    stepClasses.addAll(targets);
    extensionClasses.add(c.sectionId!);
  }
  final extensions = [
    for (final e in itemClass.entries)
      if (extensionClasses.contains(e.value.sectionId)) e.key,
  ];
  if (stepClasses.isEmpty) return const [];

  // The steps, by use case (in list order), with their effective ids.
  final steps = <String, List<String>>{};
  final stepId = <String, String>{};
  final stepOwner = <String, String>{};
  for (final listPath in doc.listPaths.toList()..sort()) {
    final items = doc.listItems(listPath);
    final res = refl.resolve(listPath);
    for (var i = 0; i < items.length; i++) {
      final cls = itemClass[items[i]];
      if (cls == null || !stepClasses.contains(cls.sectionId)) continue;
      if (formWith(cls, 'stepNumber') == null) continue;
      final owner = nearestItem(items[i]);
      if (owner == null) continue;
      steps.putIfAbsent(owner, () => []).add(items[i]);
      stepOwner[items[i]] = owner;
      stepId[items[i]] = effectiveListItemSectionId(
        storedId: doc.itemSectionId(items[i]),
        pattern: res?.field?.sectionIdPattern,
        position: i + 1,
        fallbackStem: res?.field?.name ?? listPath.split('/').last,
      );
    }
  }

  String formPath(String item, String field) {
    final f = formWith(itemClass[item]!, field)!;
    return '$item/${refl.fieldSegment(f.form)}';
  }

  String value(String item, String field) {
    final f = formWith(itemClass[item]!, field);
    if (f == null) return '';
    return applyInlineMarksText(
      doc.formField('$item/${refl.fieldSegment(f.form)}', field) ?? '',
      accept: false,
    ).trim();
  }

  final errors = <SpecValidationError>[];

  // 1. The step numbers of each use case run 1 … n.
  for (final owner in steps.keys.toList()..sort()) {
    final list = steps[owner]!;
    final numbers = [for (final s in list) value(s, 'stepNumber')];
    for (var i = 0; i < list.length; i++) {
      if (numbers[i] == '${i + 1}') continue;
      errors.add(
        SpecValidationError(
          path: formPath(list[i], 'stepNumber'),
          code: SpecValidationCode.useCaseStepNumbering,
          message:
              'step ${i + 1} of the use case is numbered '
              '"${numbers[i]}"; the steps are numbered '
              '${numbers.map((n) => n.isEmpty ? '?' : n).join(', ')}, not '
              '1 … ${list.length}',
        ),
      );
      break;
    }
  }

  // 2–4. Each extension's label, branch and resume steps, and return.
  final labels = <String, Map<String, String>>{};
  final label = RegExp(r'^(\d+)([a-z]+)$');
  for (final ext in extensions) {
    final owner = nearestItem(ext);
    String? resolve(String id) {
      for (final s in steps[owner] ?? const <String>[]) {
        if (stepId[s] == id) return s;
      }
      return null;
    }

    bool elsewhere(String id) =>
        stepId.entries.any((e) => e.value == id && stepOwner[e.key] != owner);

    final branch = value(ext, 'branchPoint');
    final branchStep = branch.isEmpty ? null : resolve(branch);
    final targets = [
      if (branch.isNotEmpty) ('branch', branch, formPath(ext, 'branchPoint')),
    ];
    final resumeForm = formWith(itemClass[ext]!, 'resumeStep');
    final resume = resumeForm == null ? '' : value(ext, 'resumeStep');
    if (resume.isNotEmpty) {
      targets.add(('resume', resume, formPath(ext, 'resumeStep')));
    }
    for (final (kind, id, path) in targets) {
      if (resolve(id) == null && elsewhere(id)) {
        errors.add(
          SpecValidationError(
            path: path,
            code: SpecValidationCode.extensionTargetForeign,
            message:
                'the $kind step $id is a step of another use case, not of '
                'this one',
          ),
        );
      }
    }

    // The label names the branch step's number, once per use case.
    final headline = applyInlineMarksText(
      doc.headline(ext) ?? '',
      accept: false,
    ).trim();
    final word = headline.split(RegExp(r'\s+')).first;
    final m = label.firstMatch(word);
    if (m != null) {
      final seen = labels.putIfAbsent(owner ?? '', () => {});
      final first = seen[word];
      if (first != null) {
        errors.add(
          SpecValidationError(
            path: ext,
            code: SpecValidationCode.extensionLabelMismatch,
            message: 'the label $word is used by $first too',
          ),
        );
      } else {
        seen[word] = ext;
      }
      if (branchStep != null) {
        final number = value(branchStep, 'stepNumber');
        if (number.isNotEmpty && number != m.group(1)) {
          errors.add(
            SpecValidationError(
              path: ext,
              code: SpecValidationCode.extensionLabelMismatch,
              message:
                  'the label $word names step ${m.group(1)}, but the branch '
                  'step $branch is step $number',
            ),
          );
        }
      }
    }

    // A resuming extension names its resume step; no other one does.
    final returnKind = value(ext, 'returnKind');
    if (resumeForm == null || returnKind.isEmpty) continue;
    final resumes = returnKind == 'resumeAtStep';
    if (resumes && resume.isEmpty) {
      errors.add(
        SpecValidationError(
          path: formPath(ext, 'resumeStep'),
          code: SpecValidationCode.resumeStepMissing,
          message: 'the extension resumes at a step but names no resume step',
        ),
      );
    } else if (!resumes && resume.isNotEmpty) {
      errors.add(
        SpecValidationError(
          path: formPath(ext, 'resumeStep'),
          code: SpecValidationCode.resumeStepMissing,
          message:
              'the extension does not resume ($returnKind) but names the '
              'resume step $resume',
        ),
      );
    }
  }
  return errors;
}
