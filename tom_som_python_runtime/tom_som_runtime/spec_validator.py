"""Validates a concrete :class:`SpecDocument`'s values against a
:class:`SpecModel` via the :class:`SpecReflection` resolver — a faithful port of
`tom_som_dart_runtime/lib/src/spec_validator.dart`.

The check is over the values a document *holds*: every set path must resolve to a
node of a compatible kind, every form sub-key must name a real form field, and
every populated list must meet its ``@Min`` item count. Schema completeness
(mandatory-but-absent nodes) is a separate concern and is not reported here.
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from enum import Enum
from typing import Any, NamedTuple, Optional

from .spec_document import SpecDocument
from .spec_model import (
    FormFieldSpec,
    SpecClass,
    SpecField,
    SpecFieldKind,
    SpecModel,
)
from .spec_paths import spec_path_join
from .spec_reflection import SpecNodeKind, SpecReflection, SpecResolution
from .spec_reference_aliases import spec_reference_aliases
from .spec_section_id import K_SECTION_ID_SLOT, effective_list_item_section_id
from .spec_place import SpecPlaceFilter
from .spec_typed_values import (
    som_format_double,
    som_is_typed_field,
    som_scalar_base,
    som_typed_reading,
    som_typed_text_readable,
)
from .spec_value_markdown import _is_embedded, spec_prose_references


class SpecValidationCode(Enum):
    """Why a single value in a document is invalid against the model."""

    DANGLING_PATH = "danglingPath"
    KIND_MISMATCH = "kindMismatch"
    UNKNOWN_FORM_FIELD = "unknownFormField"
    MIN_ITEMS = "minItems"
    #: A ``@OneOf`` container carries a case-bound subsection that the chosen
    #: discriminator value does not select, or more than one subsection for the
    #: chosen case (``codespecs_mapping.md`` §8.2).
    ONE_OF_CASE_MISMATCH = "oneOfCaseMismatch"
    #: A reference form field (``FormFieldSpec.refers_to``) holds an id that no
    #: entry of any of its target registries declares.
    DANGLING_REFERENCE = "danglingReference"
    #: A form field whose model type is an enum holds a token the enum does not
    #: declare. The typed read is forgiving (an unknown token answers ``None``),
    #: and a document is loaded far more often than it is written through a
    #: setter, so without this the value is simply dropped. An **empty** value
    #: is absence, not a bad value, and is not reported.
    ENUM_VALUE_UNKNOWN = "enumValueUnknown"
    #: A form field that states a count (``FormFieldSpec.count_of``) holds a
    #: number that is not the number of entries the document holds, or no whole
    #: number at all (vsctsa43). A total kept by hand drifts from the list it
    #: describes the first time the list changes and the total does not.
    COUNT_MISMATCH = "countMismatch"
    #: A typed field (``int``, ``double``, ``num`` or ``bool``) — a form field
    #: or a scalar leaf — holds text its type cannot read (``lots`` in an
    #: ``int``). The typed read refuses such text and the setters refuse to
    #: store it, but a document edited by hand or by another tool can still
    #: carry it; this is where it is reported. Empty text is absence, not a bad
    #: value, and is not reported.
    VALUE_TYPE_MISMATCH = "valueTypeMismatch"
    #: A form field whose value is derived from other fields — a product
    #: (``FormFieldSpec.product_of``) or a rank by a sibling field
    #: (``FormFieldSpec.rank_of``) — holds a value the fields it is derived
    #: from do not give, or no number at all (uamtc10). A risk score kept by
    #: hand drifts the first time probability or impact changes and the score
    #: does not.
    DERIVED_VALUE_MISMATCH = "derivedValueMismatch"
    #: A form the document holds leaves a ``required`` field empty (uamtc16).
    #: Checked for every form instance that holds at least one field value — a
    #: class-level form, a form declared on a section member, in a list item
    #: or not — so an absent form is absence, not an incomplete one. The schema
    #: tier checks class-level forms of the rendition only; this is the check
    #: that reaches every form.
    MISSING_REQUIRED_FIELD = "missingRequiredField"
    #: A reference field that does not declare ``multiple`` holds a
    #: comma-separated list of ids (uamtc17). A field meant for one reference
    #: must not silently hold several; each id of the list is still resolved,
    #: so a dangling one is a ``danglingReference`` as well.
    MULTIPLE_REFERENCES = "multipleReferences"
    #: A comment block or a question block sits inside a form field's value —
    #: between or below the form's fields — instead of in the form's preamble
    #: (SOM §11.9.4).
    ANNOTATION_MISPLACED = "annotationMisplaced"
    #: An annotation does not follow the notation (SOM §11.9.5): an unclosed or
    #: nested inline mark, a substitution without ``~>``, a comment id that is
    #: not ``C-<n>``, a question header that is not ``**❓ <ID> — <topic>:**``,
    #: or a question or answer inside a comment block.
    ANNOTATION_MALFORMED = "annotationMalformed"
    #: A comment id or a question id is used twice in one document
    #: (SOM §11.9.5).
    DUPLICATE_ANNOTATION_ID = "duplicateAnnotationId"
    #: A section's ``units`` (SOM §11.2) names an id no generation-unit entry
    #: of the document declares.
    UNKNOWN_UNIT = "unknownUnit"
    #: A section carries ``units``, but neither its class nor any class
    #: reachable beneath it routes anything to CodeSpecs (``@CodeSpecKind``),
    #: so the units would place nothing.
    UNITS_UNROUTED = "unitsUnrouted"
    #: Two generation-unit entries declare one ``unitId``; reported at the
    #: second.
    DUPLICATE_UNIT_ID = "duplicateUnitId"
    #: A generation-unit entry names neither a ``deploymentTarget`` nor a
    #: ``component``, so it builds nothing.
    UNIT_BUILDS_NOTHING = "unitBuildsNothing"
    #: A generation-unit mapping's ``area`` is not an area code (``CE-``
    #: followed by capital letters).
    UNIT_AREA_MALFORMED = "unitAreaMalformed"
    #: A generation-unit emitter names no standard emitter
    #: (:data:`K_SPEC_STANDARD_EMITTERS`: ``openapi``, ``jsonschema``, ``icu``,
    #: ``asyncapi``, ``markdown``).
    UNIT_EMITTER_UNKNOWN = "unitEmitterUnknown"
    #: A section's heading change ids (SOM §11.2 ``changes``, the YAML
    #: ``changes:`` key of SOM §12.3) are not a list of change items — an
    #: empty item, an item with a space, an item that is neither
    #: ``CHI-ITEM-<n>`` nor ``<version>:CHI-ITEM-<n>`` — or name one item
    #: twice (SOM §11.9.5). That each names an item of the release is the
    #: ``PRM``'s check (``release_checks``, ``prmUnnamedChange``).
    CHANGES_MALFORMED = "changesMalformed"
    #: A change-item token ``{#…}`` (SOM §11.9.3, a release change mark) with
    #: no insert, delete or substitute mark — and its attribution token —
    #: directly before it (SOM §11.9.5). Only a token naming a change item is
    #: read as one: ``{#n1}`` is the reading notation's id attribute.
    CHANGE_TOKEN_WITHOUT_MARK = "changeTokenWithoutMark"
    #: A change-item token that does not read as a comma-separated list of
    #: items: empty, an empty item, or a space (SOM §11.9.5).
    CHANGE_TOKEN_MALFORMED = "changeTokenMalformed"
    #: An item of a change-item token that is neither ``CHI-ITEM-<n>`` nor
    #: ``<version>:CHI-ITEM-<n>`` (SOM §11.9.5).
    CHANGE_ITEM_INVALID = "changeItemInvalid"

    # The link checks of one document (:func:`validate_links`,
    # `tom_specs_model_rules.md` §9.7). A stored derived value its sources do
    # not give is reported as ``derivedValueMismatch`` above.

    #: A ``@DerivedFrom.lookup`` finds no row for its key, or more than one.
    DERIVED_LOOKUP_MISS = "derivedLookupMiss"
    #: A stored reference list derived by ``@DerivedFrom.rows`` names ids that
    #: none of its source rows give (uamsau3): the value holds what the rows
    #: lack, so deriving it would drop those ids. Reported instead of
    #: ``derivedValueMismatch``, with the ids. ``deriveFields`` leaves the value
    #: and proposes one source row per id, typed by the derivation's ``where``;
    #: a row whose direction is wrong is rejected and the id removed from the
    #: value.
    DERIVED_VALUE_UNBACKED = "derivedValueUnbacked"
    #: A list derived by ``@DerivedFrom.rows`` with ``map`` (one item per
    #: source row) lacks the item a source row gives (uamsau3); reported at the
    #: list, once per row. ``deriveFields`` adds the item.
    DERIVED_ITEM_MISSING = "derivedItemMissing"
    #: An item of a list derived by ``@DerivedFrom.rows`` with ``map`` that no
    #: source row gives (uamsau3); reported at the item, which keeps its own
    #: subsections. ``deriveFields`` proposes its deletion (marked): a reviewer
    #: who rejects it adds the row the item stands for.
    DERIVED_ITEM_UNBACKED = "derivedItemUnbacked"
    #: Two link rows beneath one element name the same id with the same type
    #: (the values ``@ExtractsLinks`` sets); reported at the second.
    DUPLICATE_LINK_ROW = "duplicateLinkRow"
    #: A link names an entry whose other end (``inverseOf``) does not name it
    #: back, or a symmetric row has no counterpart on the entry it names. An
    #: end whose registry the document does not hold is skipped.
    INVERSE_MISSING = "inverseMissing"
    #: An id named in an ``@ExtractsLinks`` text has no row. An id that has a
    #: row of any type is a reference to it and is not reported.
    EXTRACTED_LINK_MISSING = "extractedLinkMissing"
    #: A generated row (its ``@ExtractsLinks`` ``set`` values match) names an
    #: id the text no longer names.
    EXTRACTED_LINK_STALE = "extractedLinkStale"
    #: A summary row (``@SummaryOf``) names no element of its detail list.
    SUMMARY_NOT_IN_DETAIL = "summaryNotInDetail"
    #: Under ``relation: equal``, a detail element no summary row names.
    DETAIL_NOT_IN_SUMMARY = "detailNotInSummary"
    #: Two summary rows name one detail element; reported at the second.
    SUMMARY_DUPLICATE = "summaryDuplicate"
    #: A ``@SameAs`` copy holds a value its holder does not (or lacks one it
    #: holds): the two positions of the section were edited apart.
    SAME_AS_MISMATCH = "sameAsMismatch"
    #: A value a link check reads holds pending change marks. It is read with
    #: every mark rejected (the reviewed state) and listed for the user.
    LINK_VALUE_PENDING = "linkValuePending"
    #: A change ``deriveFields`` would write in a document under review that
    #: cannot be marked exactly (a difference inside fenced code, SOM
    #: §11.9.3); it is left as it was, for the agent.
    UNMARKABLE = "unmarkable"

    # Embedded content (SOM §11.3 rule 7, phase 11): an embedded member's YAML
    # parsed and checked against its schema as DocSpecs checks it
    # (`check_embedded_stored`). The finding's `line` is the line in the
    # stored YAML text.

    #: The member holds no value, or (rendition text kept from a Markdown
    #: section) text that is not one fenced ``yaml`` block.
    EMBEDDED_MISSING = "embeddedMissing"
    #: The YAML does not parse, or a map key is not a string.
    EMBEDDED_PARSE = "embeddedParse"
    #: One schema error, with its JSON path (``$[1].provider: …``); also a
    #: top level that does not fit the member's ``shape``.
    EMBEDDED_SCHEMA = "embeddedSchema"
    #: A ``shape: list`` value with an ``itemKey``: an entry without the key,
    #: or a key value that repeats (reported at the repeat).
    EMBEDDED_DUPLICATE_KEY = "embeddedDuplicateKey"
    #: The schema the member names is neither a readable path nor a known
    #: ``$id``, or a schema it ``$ref``s is not found. The rest still
    #: validates.
    EMBEDDED_SCHEMA_NOT_FOUND = "embeddedSchemaNotFound"
    #: The schema uses a keyword the runtime's checker does not support; the
    #: rest of the schema is still checked.
    EMBEDDED_SCHEMA_UNSUPPORTED = "embeddedSchemaUnsupported"
    #: A warning, the one of :func:`validate_document`
    #: (:attr:`SpecValidationError.is_warning`): the YAML holds comments,
    #: which the canonical writing drops.
    EMBEDDED_COMMENTS = "embeddedComments"
    #: A value's prose names a section that does not exist (phase 12): a
    #: same-document reference ``[ID]``, or a bare section id of a registry the
    #: document reaches (``INEN-INTE-UC-12``), that names no section of the
    #: document (``tom_specs_model_rules.md`` §6.2.8).
    DANGLING_PROSE_REFERENCE = "danglingProseReference"
    #: A use case's main-scenario step numbers, in list order, do not run
    #: 1 … n (phase 13): a number is missing, repeated, out of order or no
    #: whole number.
    USE_CASE_STEP_NUMBERING = "useCaseStepNumbering"
    #: An extension's label (the first word of its headline, ``2a``: a number
    #: and letters) names another step than its branch step's number, or is
    #: used by an earlier extension of the same use case (phase 13). A
    #: headline without a label is not read.
    EXTENSION_LABEL_MISMATCH = "extensionLabelMismatch"
    #: An extension's branch or resume step is a step of another use case
    #: (phase 13).
    EXTENSION_TARGET_FOREIGN = "extensionTargetForeign"
    #: An extension that resumes (``returnKind: resumeAtStep``) names no resume
    #: step, or one that does not resume names one (phase 13).
    RESUME_STEP_MISSING = "resumeStepMissing"


def spec_validation_code_index(code: SpecValidationCode) -> int:
    """The declaration order of *code* (Dart's ``SpecValidationCode.index``),
    which sorted finding lists follow."""
    return list(SpecValidationCode).index(code)


@dataclass(frozen=True)
class SpecValidationError:
    """One problem found while validating a document."""

    path: str
    code: SpecValidationCode
    message: str
    #: The line in the stored YAML text of an embedded member's finding
    #: (phase 11); ``None`` otherwise.
    line: Optional[int] = None

    @property
    def is_warning(self) -> bool:
        """Whether the finding is a warning rather than an error: only
        ``embeddedComments`` is. A warning does not make a document
        invalid."""
        return self.code == SpecValidationCode.EMBEDDED_COMMENTS

    def __str__(self) -> str:
        return f"[{self.code.value}] {self.path}: {self.message}"


def _dangling(path: str) -> SpecValidationError:
    return SpecValidationError(
        path=path,
        code=SpecValidationCode.DANGLING_PATH,
        message="path does not resolve to any model node",
    )


def validate_document(
    model: SpecModel, stored: SpecDocument, *, schemas: Any = None
) -> list[SpecValidationError]:
    """Validates *stored* against *model*. Returns an empty list when the
    document is valid; otherwise one :class:`SpecValidationError` per problem,
    in a stable order: the ten phases of SOM §9 (content paths, forms, lists,
    ``@OneOf`` cases, references, stated counts, derived values, generation
    units, then the link checks of :func:`validate_links` as phases 9 and
    10), the embedded members as phase 11, then the review-annotation findings
    and the heading change ids. A document whose findings are all warnings
    (:attr:`SpecValidationError.is_warning`) is valid.

    *schemas* finds the JSON Schemas of embedded members (SOM §11.3 rule 7);
    by default the copies bundled with the runtime.

    A document of a release in work is checked as the release has it so far
    (``SpecChangeWriter.release_view``): its release change marks (SOM
    §11.9.3) are the release's own values — no review decides them, a round
    end only removes them — so phases 1–10 read them accepted. Review marks
    stay pending as before. The embedded members (phase 11: checked as
    written, SOM §11.3), the review annotations and the heading change ids
    are checked on the document as stored."""
    from .release.spec_change_marks import SpecChangeWriter

    doc = (
        SpecChangeWriter.release_view(stored, model=model, schemas=schemas)
        if _holds_release_change_marks(stored)
        else stored
    )
    refl = SpecReflection(model)
    errors: list[SpecValidationError] = []

    # 1. Content/scalar/enum leaves.
    for path in sorted(doc.content_paths):
        res = refl.resolve(path)
        if res is None:
            errors.append(_dangling(path))
            continue
        # A form node is the one non-leaf that legitimately carries content: it
        # is the form's preamble, the free text before the first field line
        # (SOM §11.4 rule 7), in the same slot a plain section's body uses.
        # A wrapper section (TextSection, ...) is the other: its class is not
        # exported, so it resolves to no class and its text is stored at its
        # own path, the way the YAML codec writes it.
        is_wrapper_section = (
            res.kind == SpecNodeKind.SECTION and res.target_class is None
        )
        if (
            not res.is_value_leaf
            and res.kind != SpecNodeKind.FORM
            and not is_wrapper_section
        ):
            errors.append(
                SpecValidationError(
                    path=path,
                    code=SpecValidationCode.KIND_MISMATCH,
                    message=(
                        "expected a value leaf but path resolves to "
                        f"{res.kind.value}"
                    ),
                )
            )
            continue
        if res.kind == SpecNodeKind.SCALAR:
            type_name = res.field.type if res.field else None
            value = doc.content(path)
            if not som_typed_text_readable(type_name, value):
                errors.append(
                    SpecValidationError(
                        path=path,
                        code=SpecValidationCode.VALUE_TYPE_MISMATCH,
                        message=(
                            f'holds "{value}", which is not readable as '
                            f"{som_scalar_base(type_name)}"
                        ),
                    )
                )

    # 2. Form sections.
    for path in sorted(doc.form_paths):
        res = refl.resolve(path)
        if res is None:
            errors.append(_dangling(path))
            continue
        if res.kind != SpecNodeKind.FORM or res.field is None:
            errors.append(
                SpecValidationError(
                    path=path,
                    code=SpecValidationCode.KIND_MISMATCH,
                    message=(
                        "expected a form section but path resolves to "
                        f"{res.kind.value}"
                    ),
                )
            )
            continue
        declared = {ff.name: ff for ff in res.field.form_fields}
        for name in sorted(doc.form_field_names(path)):
            spec = declared.get(name)
            if spec is None:
                errors.append(
                    SpecValidationError(
                        path=path,
                        code=SpecValidationCode.UNKNOWN_FORM_FIELD,
                        message=(
                            f'form field "{name}" is not declared on '
                            f"{res.field.name}"
                        ),
                    )
                )
                continue
            if not spec.enum_values:
                text = _typed_value(doc.form_field(path, name), spec)
                # A stated count (`count_of`) is checked by `countMismatch`, a
                # product or rank (`product_of`, `rank_of`) by
                # `derivedValueMismatch`; both already report text that is no
                # number, and one finding is enough.
                if (
                    not spec.count_of
                    and not spec.product_of
                    and spec.rank_of is None
                ) and not som_typed_text_readable(
                    spec.type, text
                ):
                    errors.append(
                        SpecValidationError(
                            path=path,
                            code=SpecValidationCode.VALUE_TYPE_MISMATCH,
                            message=(
                                f'form field "{name}" holds "{text}", which is '
                                f"not readable as {som_scalar_base(spec.type)}"
                            ),
                        )
                    )
                continue
            value = _typed_value(doc.form_field(path, name), spec)
            # Absence is not a bad value.
            if not value:
                continue
            if value not in spec.enum_values:
                errors.append(
                    SpecValidationError(
                        path=path,
                        code=SpecValidationCode.ENUM_VALUE_UNKNOWN,
                        message=(
                            f'form field "{name}" holds "{value}", which '
                            f"{spec.type} does not declare "
                            f"({', '.join(spec.enum_values)})"
                        ),
                    )
                )
        # A form the document holds must fill its required fields; the
        # declared order makes the findings for one form stable.
        slash = path.rfind("/")
        owner = None
        if slash > 0:
            owner_res = refl.resolve(path[:slash])
            if owner_res is not None and owner_res.target_class is not None:
                owner = owner_res.target_class.name
        form_name = res.field.name if owner is None else f"{owner}.{res.field.name}"
        for ff in res.field.form_fields:
            if not ff.required:
                continue
            value = _typed_value(doc.form_field(path, ff.name), ff)
            if value is None or not value.strip():
                errors.append(
                    SpecValidationError(
                        path=path,
                        code=SpecValidationCode.MISSING_REQUIRED_FIELD,
                        message=(
                            f'form field "{ff.name}" is required on '
                            f"{form_name} but empty"
                        ),
                    )
                )

    # 3. Lists (container kind + `@Min` count on populated lists).
    for path in sorted(doc.list_paths):
        res = refl.resolve(path)
        if res is None:
            errors.append(_dangling(path))
            continue
        if res.kind != SpecNodeKind.LIST or res.field is None:
            errors.append(
                SpecValidationError(
                    path=path,
                    code=SpecValidationCode.KIND_MISMATCH,
                    message=f"expected a list but path resolves to {res.kind.value}",
                )
            )
            continue
        minimum = res.field.min
        count = doc.list_item_count(path)
        if minimum is not None and count < minimum:
            errors.append(
                SpecValidationError(
                    path=path,
                    code=SpecValidationCode.MIN_ITEMS,
                    message=f"list holds {count} item(s) but requires at least {minimum}",
                )
            )

    # 4. @OneOf discriminated subsection groups (instance tier).
    #
    # A concrete `@OneOf` container must carry ONLY the subsections whose
    # `@Case` matches the chosen discriminator value (plus the common,
    # un-`@Case`d ones), and at most one case subsection for the chosen case
    # (`codespecs_mapping.md` §8.2). The static tier (validator.dart) has
    # already checked the annotations are well-formed; here we check a
    # document's *values* against them.
    errors.extend(_validate_one_of_instances(refl, doc))

    # 5. Cross-registry id references (instance tier).
    #
    # A reference form field holds an id that must already be declared by some
    # entry of a target registry. The static tier has checked the `refersTo`
    # targets are resolvable; only here can we see whether the id a document
    # actually wrote is one the document also declares.
    errors.extend(_validate_reference_instances(refl, doc))

    # 6. Stated counts (instance tier, vsctsa43).
    #
    # A form field declaring `countOf` states how many entries the document
    # holds; only the instance tier can count them.
    errors.extend(_validate_count_instances(refl, doc))

    # 7. Derived values (instance tier, uamtc10).
    #
    # A `productOf` field must hold the product of its operands, a `rankOf`
    # field must rank the instances of its form by their score.
    errors.extend(_validate_derived_values(refl, doc))

    # 8. Generation units (SOM §11.2 `units`, instance-tier phase 8): the ids
    # a section names must be declared, a section carrying units must route
    # something, and the register itself must be well-formed.
    errors.extend(_validate_generation_units(refl, doc))

    # 9 and 10. The link checks of one document (`tom_specs_model_rules.md`
    # §9.7): phase 9 the derivations (``@DerivedFrom``, in dependency order),
    # phase 10 the links read against them (summaries, extracted links, inverse
    # ends, ``@SameAs`` copies). Phase 10 reads the values phase 9 derives and a
    # pending value is listed once for both, so the two report together, as
    # ``validate_links`` returns them: sorted by path, then by code.
    # Lazy import: spec_links_validator imports this module.
    from .spec_links_validator import validate_links

    errors.extend(validate_links(model, doc))

    # 11. Embedded members (SOM §11.3 rule 7): each filled embedded content
    # leaf, in path order, parsed and checked against its schema as DocSpecs
    # checks it.
    errors.extend(_validate_embedded(model, refl, stored, schemas))

    # 12. Section ids named in prose (`danglingProseReference`): a `[ID]` or a
    # bare id of a registry the document reaches that names no section of it.
    errors.extend(_validate_prose_references(refl, doc))

    # 13. The shape of a use case: its step numbers, its extensions' labels,
    # branch and resume steps (`useCaseStepNumbering`, `extensionLabelMismatch`,
    # `extensionTargetForeign`, `resumeStepMissing`).
    errors.extend(_validate_use_cases(refl, doc))

    # Last: review annotations (SOM §11.9.5): malformed, misplaced or duplicated
    # comment blocks, question blocks and inline marks. Findings, never parse
    # rejections — the rest of the document still validates.
    # Lazy import: spec_review_annotations imports this module.
    from .spec_review_annotations import SpecReviewAnnotations

    errors.extend(SpecReviewAnnotations(stored).validate())

    # And the heading change ids (SOM §11.2 ``changes``, SOM §11.9.5
    # ``changesMalformed``), in path order.
    errors.extend(_validate_changes(stored))

    return errors


def _validate_changes(doc: SpecDocument) -> list[SpecValidationError]:
    """One ``changesMalformed`` per section whose heading change ids are not
    a list of distinct change items (``K_CHANGE_ITEM_PATTERN``), naming the
    first problem."""
    from .release.spec_change_items import changes_problem

    out: list[SpecValidationError] = []
    for path in sorted(doc.changes_paths):
        items = doc.changes(path) or []
        problem = changes_problem(items)
        if problem is None:
            continue
        out.append(
            SpecValidationError(
                path=path,
                code=SpecValidationCode.CHANGES_MALFORMED,
                message=f'heading change ids "{",".join(items)}": {problem}',
            )
        )
    return out


def _holds_release_change_marks(doc: SpecDocument) -> bool:
    """Whether a value of *doc* (content, form field or headline) holds a
    release change mark."""
    from .spec_review_annotations import has_release_change_marks

    for p in doc.content_paths:
        if has_release_change_marks(doc.content(p) or ""):
            return True
    for p in doc.form_paths:
        for f in doc.form_field_names(p):
            if has_release_change_marks(doc.form_field(p, f) or ""):
                return True
    for p in doc.headline_paths:
        if has_release_change_marks(doc.headline(p) or ""):
            return True
    return False


def _validate_embedded(
    model: SpecModel, refl: SpecReflection, doc: SpecDocument, schemas: Any
) -> list[SpecValidationError]:
    """Phase 11: the findings of every filled embedded content leaf of
    *doc*."""
    from .spec_embedded import (
        SpecEmbeddedContent,
        check_embedded_stored,
        spec_embedded_section_id,
    )
    from .spec_json_schema import SpecSchemaResolver

    out: list[SpecValidationError] = []
    resolver = schemas
    for path in sorted(doc.content_paths):
        res = refl.resolve(path)
        if res is None or res.kind != SpecNodeKind.CONTENT:
            continue
        definition = SpecEmbeddedContent.of_field(res.field)
        if definition is None:
            continue
        if resolver is None:
            resolver = SpecSchemaResolver()
        for f in check_embedded_stored(
            doc.content(path) or "",
            definition,
            resolver=resolver,
            section_id=spec_embedded_section_id(model, doc, path),
        ):
            out.append(
                SpecValidationError(
                    path=path,
                    code=SpecValidationCode(f.code),
                    message=f.message,
                    line=f.line,
                )
            )
    return out


def _case_constant(token: str) -> str:
    """The constant part of a qualified ``EnumType.constant`` ``@Case`` token
    (or the whole string when it is not qualified)."""
    dot = token.find(".")
    return token[dot + 1:] if dot >= 0 else token


def _validate_one_of_instances(
    refl: SpecReflection, doc: SpecDocument
) -> list[SpecValidationError]:
    """Instance-tier ``@OneOf``/``@Case`` check: for every ``@OneOf`` container
    instance present in *doc*, verify the populated case subsections match the
    chosen discriminator value."""
    errors: list[SpecValidationError] = []

    # Every section-instance path present in the document: each stored value
    # path plus all of its ancestor prefixes (a container's own discriminator
    # form lives at `<container>/<form>`, so the container path is always a
    # prefix of a populated path).
    section_paths: set[str] = set()

    def add_prefixes(full: str) -> None:
        segs = full.split("/")
        buf = ""
        for i, seg in enumerate(segs):
            buf = seg if i == 0 else f"{buf}/{seg}"
            section_paths.add(buf)

    for p in doc.content_paths:
        add_prefixes(p)
    for p in doc.form_paths:
        add_prefixes(p)
    for p in doc.list_paths:
        add_prefixes(p)
    for p in doc.headline_paths:
        add_prefixes(p)

    for path in sorted(section_paths):
        res = refl.resolve(path)
        cls = res.target_class if res is not None else None
        if cls is None:
            continue
        one_of = cls.annotation("OneOf")
        if one_of is None:
            continue
        discriminator = one_of.argument("discriminator")
        if not isinstance(discriminator, str) or not discriminator:
            continue

        # Read the chosen discriminator value from the container's own @Form.
        form_holder: Optional[SpecField] = None
        for f in cls.fields:
            if f.kind == SpecFieldKind.FORM and any(
                ff.name == discriminator for ff in f.form_fields
            ):
                form_holder = f
                break
        if form_holder is None:
            continue  # static tier flagged the mismatch
        # The discriminator is an enum: under review it reads as its old value.
        chosen = som_typed_reading(
            doc.form_field(f"{path}/{refl.field_segment(form_holder)}", discriminator)
        )
        if not chosen:
            continue  # no case chosen yet

        # Inspect each case-bound subsection: present + not-selected → mismatch.
        present_for_chosen: list[str] = []
        for f in cls.fields:
            case_constants = {
                _case_constant(a.argument("value"))
                for a in f.annotations
                if a.name == "Case" and isinstance(a.argument("value"), str)
            }
            if not case_constants:
                continue  # common subsection — always allowed
            child_path = f"{path}/{refl.field_segment(f)}"
            if not doc.has_values_under(child_path):
                continue
            if chosen in case_constants:
                present_for_chosen.append(f.name)
            else:
                errors.append(
                    SpecValidationError(
                        path=child_path,
                        code=SpecValidationCode.ONE_OF_CASE_MISMATCH,
                        message=(
                            f'subsection "{f.name}" is present but the chosen '
                            f'{discriminator}="{chosen}" does not select it '
                            f"(cases: {', '.join(sorted(case_constants))})"
                        ),
                    )
                )
        if len(present_for_chosen) > 1:
            present_for_chosen.sort()
            errors.append(
                SpecValidationError(
                    path=path,
                    code=SpecValidationCode.ONE_OF_CASE_MISMATCH,
                    message=(
                        f'chosen {discriminator}="{chosen}" selects more than '
                        f"one populated subsection "
                        f"({', '.join(present_for_chosen)}) — at most one case "
                        "subsection may be present"
                    ),
                )
            )

    return errors


class SpecReferenceDeclarations(NamedTuple):
    """What a document declares for the reference check: per registry key
    (``<SECTIONID>.<formField>`` or ``<SECTIONID>.@sectionId``) the ids its
    entries carry, and per ``@sectionId`` key the headline of each entry (the
    source of the references by name, rule 8). The instance tier resolves a
    document's references against its own; the document-set check against
    those of every document of the set."""

    #: Registry key -> the ids declared under it.
    declared: dict[str, set[str]]
    #: ``@sectionId`` registry key -> entry id -> headline.
    headlines: dict[str, dict[str, str]]


def spec_reference_declarations(
    refl: SpecReflection, doc: SpecDocument
) -> SpecReferenceDeclarations:
    """The reference declarations of *doc* (:class:`SpecReferenceDeclarations`)."""
    return _reference_declarations(refl, doc, _resolved_forms(refl, doc))


def _reference_declarations(
    refl: SpecReflection,
    doc: SpecDocument,
    forms: list[tuple[str, SpecClass, SpecField]],
) -> SpecReferenceDeclarations:
    # Imported here: spec_review_annotations imports this module.
    from .spec_review_annotations import apply_inline_marks_text

    declared: dict[str, set[str]] = {}
    # The headlines of the entries of each `@sectionId` registry: id → headline.
    headlines: dict[str, dict[str, str]] = {}
    for form_path, cls, field in forms:
        section_id = cls.section_id
        if not section_id:
            continue
        for ff in field.form_fields:
            value = _typed_value(doc.form_field(form_path, ff.name), ff)
            if value is None or not value.strip():
                continue
            declared.setdefault(f"{section_id}.{ff.name}", set()).add(value.strip())

    # 1b. Declare the per-item section ids under the reserved `@sectionId` slot.
    # The key is the *element class's* section id, not the `-LST` container's:
    # a target names the entry, so `FRE.@sectionId` reads as "an id of some
    # functional-requirement entry".
    for list_path in sorted(doc.list_paths):
        list_res = refl.resolve(list_path)
        list_field = list_res.field if list_res is not None else None
        pattern = list_field.section_id_pattern if list_field is not None else None
        stem = (
            list_field.name
            if list_field is not None
            else list_path.split("/")[-1]
        )
        items = doc.list_items(list_path)
        for i, item_path in enumerate(items):
            item_res = refl.resolve(item_path)
            element_class = item_res.target_class if item_res is not None else None
            section_id = element_class.section_id if element_class is not None else None
            if not section_id:
                continue
            id_ = effective_list_item_section_id(
                stored_id=doc.item_section_id(item_path),
                pattern=pattern,
                position=i + 1,
                fallback_stem=stem,
            )
            key = f"{section_id}.{K_SECTION_ID_SLOT}"
            declared.setdefault(key, set()).add(id_)
            headlines.setdefault(key, {})[id_] = apply_inline_marks_text(
                doc.headline(item_path) or "", accept=False
            )

    return SpecReferenceDeclarations(declared, headlines)


class SpecReferenceValue(NamedTuple):
    """One filled reference field of a document: the form's path, its field
    and its value as the reference check reads it."""

    path: str
    field: FormFieldSpec
    value: str


def spec_reference_values(
    refl: SpecReflection, doc: SpecDocument
) -> list[SpecReferenceValue]:
    """Every filled reference (``refersTo``) form field of *doc*, in path
    order."""
    out: list[SpecReferenceValue] = []
    for form_path, _cls, field in _resolved_forms(refl, doc):
        for ff in field.form_fields:
            if not ff.refers_to:
                continue
            v = _typed_value(doc.form_field(form_path, ff.name), ff)
            if v is not None and v.strip():
                out.append(SpecReferenceValue(form_path, ff, v))
    return out


def spec_registry_scope(refl: SpecReflection, doc: SpecDocument) -> set[str]:
    """The registry section ids in scope for *doc* (:func:`_registry_scope`):
    those of every class its roots reach."""
    return _registry_scope(refl, doc)


def spec_registry_section_id(target: str) -> str:
    """The section id of the registry a ``refersTo`` target names."""
    return _registry_section_id(target)


def _registry_section_id(target: str) -> str:
    """The section id part of a registry key written ``<SECTIONID>.<slot>``. A
    key with no dot is malformed — the static tier reports it — and is treated
    whole here so it simply fails to match any section id."""
    dot = target.find(".")
    return target if dot <= 0 else target[:dot]


def _registry_scope(refl: SpecReflection, doc: SpecDocument) -> set[str]:
    """The registry section ids that are **in scope** for *doc*: the
    ``@SectionId`` of every class reachable from a document root the document
    actually uses.

    A ``refersTo`` target names its registry by section id, and a document can
    only ever declare entries of registries its own root reaches. Anything
    outside this set is absent from the document by construction — which is
    precisely the case the dangling-reference check must not call an error.

    The roots are read off the document rather than passed in: every path begins
    with its root's segment, so the document already says which root(s) it
    belongs to and no caller has to know. A document spanning several roots (the
    whole-project container) contributes the union, which is what makes a
    project-wide validation see every sibling registry.
    """
    ids: set[str] = set()
    for type_name in _document_root_types(refl, doc):
        for name in refl.reachable_class_names(type_name):
            cls = refl.class_named(name)
            if cls is not None and cls.section_id:
                ids.add(cls.section_id)
    return ids


def _document_root_types(refl: SpecReflection, doc: SpecDocument) -> set[str]:
    """The root types *doc* uses: the root of every path's first segment."""
    root_types: set[str] = set()

    def add_root_of(path: str) -> None:
        slash = path.find("/")
        segment = path if slash < 0 else path[:slash]
        root = refl.root_for_segment(segment)
        if root is not None:
            root_types.add(root.type)

    for p in doc.content_paths:
        add_root_of(p)
    for p in doc.form_paths:
        add_root_of(p)
    for p in doc.list_paths:
        add_root_of(p)
    for p in doc.headline_paths:
        add_root_of(p)
    return root_types


def _validate_reference_instances(
    refl: SpecReflection, doc: SpecDocument
) -> list[SpecValidationError]:
    """Instance-tier cross-registry reference check: every id written into a
    ``refersTo`` form field must be declared by some entry of one of its target
    registries *in this document*.

    The pass is two sweeps over the document's form sections, so it costs one
    extra walk rather than a resolve per reference:

    1. **Declare.** Every form instance whose class carries ``@SectionId(X)``
       and declares form field ``f`` contributes its value of ``f`` to the
       registry key ``X.f``. Every item of a list whose element class carries
       ``@SectionId(X)`` additionally contributes its *effective* section id —
       stored, else positional, see :func:`effective_list_item_section_id` — to
       the reserved key ``X.@sectionId``. That second half is what makes a
       registry keeping its id nowhere but the section id (a functional
       requirement) referenceable at all.
    2. **Resolve.** Every form instance holding a ``refersTo`` field checks its
       value against those sets. A value naming several ids writes them
       comma-separated, so each segment resolves independently. A field that
       does not declare ``multiple`` and holds more than one id is reported as
       ``multipleReferences`` (uamtc17), before the scope test; its ids are
       still resolved.

    A value is valid when it resolves in **any** listed registry: some fields
    legitimately accept an id from more than one. An empty value is not a
    dangling reference — it means "not filled in yet".

    **Cross-document references.** A reference whose target registry the
    document's own root cannot reach is skipped rather than reported; see
    :func:`_registry_scope`.
    """
    errors: list[SpecValidationError] = []
    scope = _registry_scope(refl, doc)

    # Resolve every form path once; both sweeps read the same resolutions.
    #
    # A form resolution names the form *field*, not a class — the section id a
    # registry key is written against belongs to the class the form sits on, so
    # the owner is resolved from the parent path.
    forms = _resolved_forms(refl, doc)

    # 1. Declare.
    declared, headlines = _reference_declarations(refl, doc, forms)

    # The aliases of a field's `@sectionId` registries (rule 8): computed over
    # the union of its targets, so a name two of them carry names neither.
    alias_cache: dict[str, dict[str, str]] = {}

    def aliases_of(targets: list[str]) -> dict[str, str]:
        key = ",".join(targets)
        hit = alias_cache.get(key)
        if hit is None:
            union: dict[str, str] = {}
            for t in targets:
                union.update(headlines.get(t, {}))
            hit = spec_reference_aliases(union)
            alias_cache[key] = hit
        return hit

    # 2. Resolve.
    for form_path, cls, field in forms:
        for ff in field.form_fields:
            if not ff.refers_to:
                continue
            value = _typed_value(doc.form_field(form_path, ff.name), ff)
            if value is None or not value.strip():
                continue

            # One id, unless the field says it holds several. Decidable without
            # the registries, so it is checked before the scope test below.
            if not ff.multiple:
                ids = [s.strip() for s in value.split(",") if s.strip()]
                if len(ids) > 1:
                    errors.append(
                        SpecValidationError(
                            path=form_path,
                            code=SpecValidationCode.MULTIPLE_REFERENCES,
                            message=(
                                f'form field "{ff.name}" holds {len(ids)} '
                                f"references ({', '.join(ids)}) but takes one"
                            ),
                        )
                    )

            # Every target must be in scope, not merely one of them: a
            # disjunction says the id may come from any of the listed
            # registries, so one absent registry is enough to make "no registry
            # declares it" unsound.
            if not all(_registry_section_id(t) in scope for t in ff.refers_to):
                continue

            for segment in value.split(","):
                id = segment.strip()
                if not id:
                    continue
                if any(
                    id in declared.get(target, ()) for target in ff.refers_to
                ) or id in aliases_of(ff.refers_to):
                    continue
                errors.append(
                    SpecValidationError(
                        path=form_path,
                        code=SpecValidationCode.DANGLING_REFERENCE,
                        message=(
                            f'form field "{ff.name}" references "{id}", which no '
                            "entry of "
                            f"{'registry' if len(ff.refers_to) == 1 else 'registries'} "
                            f"{', '.join(ff.refers_to)} declares"
                        ),
                    )
                )

    return errors


def _validate_count_instances(
    refl: SpecReflection, doc: SpecDocument
) -> list[SpecValidationError]:
    """Instance-tier stated-count check (vsctsa43): every non-empty value of a
    ``countOf`` form field must be a whole number equal to the number of entries
    the document holds.

    An **entry** is a list item whose element class carries ``@SectionId(X)``.
    A target ``X`` counts every such entry; ``X.f=v`` counts only the entries
    one of whose own forms — a form member of the entry, at ``<item>/<member>``
    — holds ``v`` in form field ``f``, and ``X.f=a|b`` those holding either
    alternative. A target is read as a :class:`SpecPlaceFilter`. The count is
    the sum over the targets. As with the reference check, a target whose
    section id the document's root cannot reach — or that is no filter at all
    — makes the field undecidable here, so it is skipped rather than reported,
    and an empty value is completeness, not a count.
    """
    forms = _resolved_forms(refl, doc)
    if not any(ff.count_of for _, _, field in forms for ff in field.form_fields):
        return []
    scope = _registry_scope(refl, doc)

    # Every entry, by its class's section id, with the form values its own form
    # members hold.
    entries_by_id: dict[str, list[str]] = {}
    for list_path in sorted(doc.list_paths):
        for item in doc.list_items(list_path):
            item_res = refl.resolve(item)
            cls = item_res.target_class if item_res is not None else None
            section_id = cls.section_id if cls is not None else None
            if not section_id:
                continue
            entries_by_id.setdefault(section_id, []).append(item)
    values_by_item: dict[str, dict[str, set[str]]] = {}
    for path in doc.form_paths:
        slash = path.rfind("/")
        if slash <= 0:
            continue
        owner = path[:slash]
        res = refl.resolve(path)
        if res is None or res.field is None:
            continue
        for ff in res.field.form_fields:
            raw = _typed_value(doc.form_field(path, ff.name), ff)
            v = raw.strip() if raw is not None else None
            if not v:
                continue
            values_by_item.setdefault(owner, {}).setdefault(ff.name, set()).add(v)

    # A target written `./…` counts only the entries beneath *owner*, the
    # section holding the form, one written `../…` those beneath its parent;
    # any other target counts the whole document. `X.f=a|b` counts the
    # entries whose `f` holds one of the alternatives.
    def count_target(target: SpecPlaceFilter, owner: str) -> int:
        within = target.within(owner)

        def selected(item: str) -> bool:
            if within is not None and not item.startswith(within + "/"):
                return False
            if target.field is None:
                return True
            return target.matches(
                values_by_item.get(item, {}).get(target.field, set())
            )

        return sum(1 for item in entries_by_id.get(target.section_id, []) if selected(item))

    errors: list[SpecValidationError] = []
    for form_path, _cls, field in forms:
        for ff in field.form_fields:
            if not ff.count_of:
                continue
            raw = _typed_value(doc.form_field(form_path, ff.name), ff)
            stated = raw.strip() if raw is not None else None
            if not stated:
                continue
            # A target that is no filter, or whose entries the root cannot
            # reach, makes the count undecidable here: skipped, never reported.
            parsed = [SpecPlaceFilter.try_parse_count(t) for t in ff.count_of]
            filters = [t for t in parsed if t is not None]
            if len(filters) != len(parsed) or not all(
                _registry_section_id(t.section_id) in scope for t in filters
            ):
                continue
            owner = form_path[: form_path.rfind("/")]
            counted = sum(count_target(t, owner) for t in filters)
            targets = " + ".join(ff.count_of)
            if not _WHOLE_NUMBER.fullmatch(stated):
                errors.append(
                    SpecValidationError(
                        path=form_path,
                        code=SpecValidationCode.COUNT_MISMATCH,
                        message=(
                            f'form field "{ff.name}" states "{stated}", which is '
                            f"not a whole number — it counts {targets}, of which "
                            f"the document holds {counted}"
                        ),
                    )
                )
            elif int(stated) != counted:
                errors.append(
                    SpecValidationError(
                        path=form_path,
                        code=SpecValidationCode.COUNT_MISMATCH,
                        message=(
                            f'form field "{ff.name}" states {stated}, but the '
                            f"document holds {counted} (counting {targets})"
                        ),
                    )
                )
    return errors


#: A stated count: ASCII digits only, as the reference's ``^[0-9]+$``.
_WHOLE_NUMBER = re.compile(r"[0-9]+")


def _validate_derived_values(
    refl: SpecReflection, doc: SpecDocument
) -> list[SpecValidationError]:
    """Instance-tier derived-value check (uamtc10): a ``productOf`` field must
    hold the product of its operands, and a ``rankOf`` field must rank the
    instances of its form by their score, highest first.

    **Operands.** A plain operand is a field of the same form; ``F.x`` is field
    ``x`` of the form ``F`` beside it, at ``<owner>/F`` where ``<owner>`` is the
    section holding this form. A numeric operand contributes its number, an
    enum operand its 1-based position among the enum's values. When the value
    or any operand is empty — or an operand is unreadable, which other checks
    report — the product is undecidable and is skipped.

    **Precision.** The stated number is held to the precision it is written
    in: ``2.8`` matches 0.7 × 4.0, and ``15`` matches 3 × 5, but ``2.9`` does
    not.

    **Ranks.** Over every instance of the same form whose rank and score are
    both filled, the ranks must be the whole numbers 1 to n, each once, and an
    instance may not rank below one that scores lower. Equal scores take their
    ranks in any order. Each offending instance is reported once.
    """
    forms = _resolved_forms(refl, doc)
    if not any(
        ff.product_of or ff.rank_of is not None
        for _, _, field in forms
        for ff in field.form_fields
    ):
        return []
    errors: list[SpecValidationError] = []

    def number_of(form_path: str, spec: FormFieldSpec) -> Optional[float]:
        """The number a filled form field contributes, or ``None`` when it is
        empty or unreadable."""
        raw = _typed_value(doc.form_field(form_path, spec.name), spec)
        v = raw.strip() if raw is not None else None
        if not v:
            return None
        if spec.enum_values:
            try:
                return float(spec.enum_values.index(v) + 1)
            except ValueError:
                return None
        return float(v) if _DECIMAL_NUMBER.fullmatch(v) else None

    def spec_at(path: str, name: str) -> Optional[FormFieldSpec]:
        """The spec of field *name* of the form at *path*, or ``None``."""
        res = refl.resolve(path)
        if res is None or res.kind != SpecNodeKind.FORM or res.field is None:
            return None
        for ff in res.field.form_fields:
            if ff.name == name:
                return ff
        return None

    # (path, field name, stated rank, score) per (class, form, rank field).
    ranked: dict[tuple[str, str, str], list[tuple[str, str, str, float]]] = {}

    for form_path, cls, field in forms:
        owner = form_path[: form_path.rfind("/")]
        for ff in field.form_fields:
            if ff.product_of:
                raw = _typed_value(doc.form_field(form_path, ff.name), ff)
                stated = raw.strip() if raw is not None else None
                if stated:
                    product: Optional[float] = 1.0
                    for operand in ff.product_of:
                        dot = operand.find(".")
                        path = (
                            form_path if dot < 0 else f"{owner}/{operand[:dot]}"
                        )
                        name = operand if dot < 0 else operand[dot + 1:]
                        spec = spec_at(path, name)
                        n = None if spec is None else number_of(path, spec)
                        if n is None:
                            product = None
                            break
                        product *= n
                    operands = " × ".join(ff.product_of)
                    if not _DECIMAL_NUMBER.fullmatch(stated):
                        errors.append(
                            SpecValidationError(
                                path=form_path,
                                code=SpecValidationCode.DERIVED_VALUE_MISMATCH,
                                message=(
                                    f'form field "{ff.name}" states "{stated}", '
                                    f"which is not a number — it is the product "
                                    f"{operands}"
                                ),
                            )
                        )
                    elif product is not None:
                        dot = stated.find(".")
                        decimals = 0 if dot < 0 else len(stated) - dot - 1
                        tolerance = 0.5 * 10.0 ** (-decimals) + 1e-9
                        if abs(float(stated) - product) > tolerance:
                            errors.append(
                                SpecValidationError(
                                    path=form_path,
                                    code=SpecValidationCode.DERIVED_VALUE_MISMATCH,
                                    message=(
                                        f'form field "{ff.name}" states {stated}, '
                                        f"but {operands} gives "
                                        f"{_format_number(product)}"
                                    ),
                                )
                            )
            by = ff.rank_of
            if by is not None:
                raw = _typed_value(doc.form_field(form_path, ff.name), ff)
                stated = raw.strip() if raw is not None else None
                score_spec = spec_at(form_path, by)
                score = (
                    None if score_spec is None else number_of(form_path, score_spec)
                )
                if stated and score is not None:
                    ranked.setdefault((cls.name, field.name, ff.name), []).append(
                        (form_path, ff.name, stated, score)
                    )

    for group in ranked.values():
        n = len(group)
        rank_by_path: dict[str, int] = {}
        seen: dict[int, int] = {}
        for path, _name, stated, _score in group:
            if not _WHOLE_NUMBER.fullmatch(stated):
                continue
            r = int(stated)
            rank_by_path[path] = r
            seen[r] = seen.get(r, 0) + 1
        for path, name, stated, score in group:
            r = rank_by_path.get(path)
            problem: Optional[str] = None
            if r is None:
                problem = f'states "{stated}", which is not a whole number'
            elif r < 1 or r > n or seen[r] > 1:
                problem = (
                    f"states rank {r}, but the {n} ranked entries take the "
                    f"ranks 1 to {n}, each once"
                )
            else:
                for o_path, _o_name, _o_stated, o_score in group:
                    ro = rank_by_path.get(o_path)
                    if ro is not None and o_score < score and ro < r:
                        problem = (
                            f"ranks {r} with score {_format_number(score)}, "
                            f"below an entry ranked {ro} with the lower score "
                            f"{_format_number(o_score)}"
                        )
                        break
            if problem is not None:
                errors.append(
                    SpecValidationError(
                        path=path,
                        code=SpecValidationCode.DERIVED_VALUE_MISMATCH,
                        message=f'form field "{name}" {problem}',
                    )
                )
    # Like every phase's group, the findings are ordered by path; the sort is
    # stable, so a path's own findings keep the order they were found in.
    return sorted(errors, key=lambda e: e.path)


def _validate_generation_units(
    refl: SpecReflection, doc: SpecDocument
) -> list[SpecValidationError]:
    """Instance-tier generation-unit check (SOM §11.2, phase 8).

    A **generation-unit entry** is a list item whose class carries
    ``@NoArtifact(generation)`` and declares a form field ``unitId``; a
    **mapping** is a list item whose class carries ``@NoArtifact(generation)``
    and declares a form field ``area``; an **emitter** is such a list item
    declaring a form field ``emitter``. All three are recognised by these
    facts, never by class name. Entries and mappings are visited in sorted list-path
    order, each list's items in their stored order — that order decides which
    of two entries declaring one ``unitId`` is "the second". An entry or
    mapping whose form holds no value at all is absence (an item just added),
    not a finding.

    Findings, all at the list item's path for the register and at the
    section's path for ``units``: ``duplicateUnitId``, ``unitBuildsNothing``,
    ``unitAreaMalformed``, ``unitEmitterUnknown``, then per section carrying
    ``units`` one
    ``unknownUnit`` per undeclared id (in the order written) and
    ``unitsUnrouted``. The group is sorted by path, stably, like every
    phase's."""
    from .spec_generation_units import K_SPEC_STANDARD_EMITTERS

    errors: list[SpecValidationError] = []
    declared: set[str] = set()
    for list_path in sorted(doc.list_paths):
        for item in doc.list_items(list_path):
            res = refl.resolve(item)
            cls = res.target_class if res is not None else None
            if cls is None:
                continue
            no_artifact = cls.no_artifact
            if no_artifact is None or no_artifact.reason != "generation":
                continue

            unit_form = _form_declaring(cls, "unitId")
            if unit_form is not None:
                form_path = spec_path_join(item, refl.field_segment(unit_form))

                def value(f: str, form_path: str = form_path) -> str:
                    return (doc.form_field(form_path, f) or "").strip()

                if list(doc.form_field_names(form_path)):
                    id = value("unitId")
                    if id:
                        if id in declared:
                            errors.append(
                                SpecValidationError(
                                    path=item,
                                    code=SpecValidationCode.DUPLICATE_UNIT_ID,
                                    message=(
                                        f'generation unit "{id}" is declared '
                                        "twice"
                                    ),
                                )
                            )
                        declared.add(id)
                    if not value("deploymentTarget") and not value("component"):
                        errors.append(
                            SpecValidationError(
                                path=item,
                                code=SpecValidationCode.UNIT_BUILDS_NOTHING,
                                message=(
                                    f'generation unit "{id}" builds neither a '
                                    "deploymentTarget nor a component"
                                ),
                            )
                        )

            area_form = _form_declaring(cls, "area")
            if area_form is not None:
                form_path = spec_path_join(item, refl.field_segment(area_form))
                area = (doc.form_field(form_path, "area") or "").strip()
                if area and _UNIT_AREA_CODE.fullmatch(area) is None:
                    errors.append(
                        SpecValidationError(
                            path=item,
                            code=SpecValidationCode.UNIT_AREA_MALFORMED,
                            message=(
                                f'mapping area "{area}" is not an area code '
                                "(CE-…)"
                            ),
                        )
                    )

            emitter_form = _form_declaring(cls, "emitter")
            if emitter_form is not None:
                form_path = spec_path_join(
                    item, refl.field_segment(emitter_form)
                )
                emitter = (doc.form_field(form_path, "emitter") or "").strip()
                if emitter and emitter not in K_SPEC_STANDARD_EMITTERS:
                    errors.append(
                        SpecValidationError(
                            path=item,
                            code=SpecValidationCode.UNIT_EMITTER_UNKNOWN,
                            message=(
                                f'emitter "{emitter}" is no standard emitter '
                                f"({', '.join(K_SPEC_STANDARD_EMITTERS)})"
                            ),
                        )
                    )

    for path in sorted(doc.units_paths):
        for id in _split_units(doc.units(path)):
            if id not in declared:
                errors.append(
                    SpecValidationError(
                        path=path,
                        code=SpecValidationCode.UNKNOWN_UNIT,
                        message=(
                            f'units names "{id}", which no generation unit '
                            "declares"
                        ),
                    )
                )
        res = refl.resolve(path)
        if res is not None and not _routes_to_code_specs(refl, res):
            errors.append(
                SpecValidationError(
                    path=path,
                    code=SpecValidationCode.UNITS_UNROUTED,
                    message=(
                        "units is set on a section that routes nothing to "
                        "CodeSpecs"
                    ),
                )
            )

    return sorted(errors, key=lambda e: e.path)


def _split_units(units: Optional[str]) -> list[str]:
    """A stored comma-joined ``units`` value (SOM §11.2) as its unit ids: split
    at the commas, each trimmed, empty pieces dropped; ``None`` reads as
    none."""
    if units is None:
        return []
    return [u.strip() for u in units.split(",") if u.strip()]


#: ``CE-`` followed by one or more capital letters — the area-code shape.
_UNIT_AREA_CODE = re.compile(r"CE-[A-Z]+")


def _form_declaring(cls: SpecClass, name: str) -> Optional[SpecField]:
    """The form field of *cls* that declares a form field named *name*, or
    ``None``."""
    for f in cls.fields:
        if f.kind is SpecFieldKind.FORM and any(
            ff.name == name for ff in f.form_fields
        ):
            return f
    return None


def _routes_to_code_specs(refl: SpecReflection, res: SpecResolution) -> bool:
    """Whether the section *res* resolves to routes anything to CodeSpecs —
    the ``unitsUnrouted`` test.

    A class *routes* when it carries ``@CodeSpecKind`` or declares a field that
    carries one (a field-level override routes that field's values). A class
    node (root, section, complex, complex list item) routes when any class
    reachable from its class (:meth:`SpecReflection.reachable_class_names`,
    itself included) routes. Any other node (a content, scalar or enum leaf, a
    form, a list, a scalar list item) routes when its field carries
    ``@CodeSpecKind``, when the class declaring it — the class at the parent
    path — carries one, or when it is a list of complex items some class
    reachable from whose element class routes."""

    def routes(name: str) -> bool:
        cls = refl.class_named(name)
        return cls is not None and (
            cls.code_spec_kind is not None
            or any(f.code_spec_kind is not None for f in cls.fields)
        )

    def reach_routes(type_name: str) -> bool:
        return any(routes(n) for n in refl.reachable_class_names(type_name))

    target = res.target_class
    if target is not None:
        return reach_routes(target.name)
    field = res.field
    if field is None:
        return False
    if field.code_spec_kind is not None:
        return True
    slash = res.path.rfind("/")
    owner_res = refl.resolve(res.path[:slash]) if slash > 0 else None
    owner = owner_res.target_class if owner_res is not None else None
    if owner is not None and owner.code_spec_kind is not None:
        return True
    element = field.element_type
    return (
        field.kind is SpecFieldKind.LIST
        and field.element_is_complex
        and element is not None
        and reach_routes(element)
    )


#: A stated or operand number, as the reference's ``^-?[0-9]+(\.[0-9]+)?$``.
_DECIMAL_NUMBER = re.compile(r"-?[0-9]+(\.[0-9]+)?")


def _format_number(v: float) -> str:
    """*v* without a trailing ``.0`` when it is whole."""
    return str(int(v)) if v == round(v) else repr(v)


def _typed_value(raw: Optional[str], spec: FormFieldSpec) -> Optional[str]:
    """A form field's value as the instance tier reads it: a typed value (an
    enum, ``int``, ``double``, ``num``, ``bool``) or a reference
    (``refersTo``) holding inline marks reads as its old value (SOM
    §11.9.3); any other value as stored."""
    if som_is_typed_field(spec.type, spec.enum_values) or spec.refers_to:
        return som_typed_reading(raw)
    return raw


def _resolved_forms(
    refl: SpecReflection, doc: SpecDocument
) -> list[tuple[str, SpecClass, SpecField]]:
    """Every form instance in *doc* with the class it sits on and its field, in
    path order — the shape both the reference and the count check sweep."""
    forms: list[tuple[str, SpecClass, SpecField]] = []
    for path in sorted(doc.form_paths):
        res = refl.resolve(path)
        if res is None or res.kind != SpecNodeKind.FORM or res.field is None:
            continue
        slash = path.rfind("/")
        if slash <= 0:
            continue
        owner = refl.resolve(path[:slash])
        cls = owner.target_class if owner is not None else None
        if cls is None:
            continue
        forms.append((path, cls, res.field))
    return forms


class SpecDeprecatedField(NamedTuple):
    """One filled form field the model declares deprecated
    (``Field.deprecated``): the place, the value it would lose and where the
    value goes instead."""

    #: The form's document path.
    path: str
    #: The form field's name.
    field: str
    #: The value the document holds in it.
    value: str
    #: Why the field is deprecated and where its value belongs now.
    reason: str

    def __str__(self) -> str:
        return f"[deprecatedField] {self.path} {self.field}: {self.reason}"


def deprecated_field_findings(
    model: SpecModel, doc: SpecDocument
) -> list[SpecDeprecatedField]:
    """The filled form fields of *doc* that *model* declares deprecated, in
    path order, then field order.

    A warning, never a finding of :func:`validate_document`: a document
    written before a field was deprecated stays valid until it is migrated,
    and the editor refuses new values (:meth:`SpecEditor.set_form_value`), so
    the list only shrinks."""
    refl = SpecReflection(model)
    out: list[SpecDeprecatedField] = []
    for path, _cls, field in _resolved_forms(refl, doc):
        for ff in field.form_fields:
            reason = ff.deprecated
            if reason is None:
                continue
            value = doc.form_field(path, ff.name)
            if value is None or value == "":
                continue
            out.append(SpecDeprecatedField(path, ff.name, value, reason))
    return out


class SpecPreambleProse(NamedTuple):
    """One form whose preamble (the content stored at the form's own path,
    SOM §11.4 rule 7) holds prose beside its review annotations."""

    #: The form's document path.
    path: str
    #: The preamble's prose, its review annotations stripped and trimmed.
    text: str

    def __str__(self) -> str:
        return f"[preambleProse] {self.path}: {self.text}"


def preamble_prose_findings(
    model: SpecModel, doc: SpecDocument
) -> list[SpecPreambleProse]:
    """The forms of *doc* whose preamble holds prose, in path order.

    A warning beside the tiers (SOM §9, *Warnings beside the tiers*), never a
    finding of :func:`validate_document`: prose in a preamble is legal, it may
    say what no field holds or qualify what the fields say; the warning says
    the form says more than its fields. A preamble holding only annotations,
    and text that is no form's preamble, are never listed."""
    # Imported here: spec_review_annotations imports this module.
    from .spec_review_annotations import strip_annotations_text

    refl = SpecReflection(model)
    out: list[SpecPreambleProse] = []
    for path in sorted(doc.content_paths):
        res = refl.resolve(path)
        if res is None or res.kind != SpecNodeKind.FORM:
            continue
        text = strip_annotations_text(doc.content(path) or "").strip()
        if not text:
            continue
        out.append(SpecPreambleProse(path, text))
    return out


class SpecDerivedNumber(NamedTuple):
    """One derived number :func:`spec_derived_numbers` computes: the value the
    form field *field* of the form at *path* should hold."""

    path: str
    field: str
    value: str


def spec_derived_numbers(
    model: SpecModel, doc: SpecDocument, read_proposed: bool = False
) -> list[SpecDerivedNumber]:
    """The value every derived number of *doc* should hold, by the rules the
    instance tier checks (``countOf``, ``productOf``, ``rankOf``): one entry
    per form field whose value is decidable, whether it is filled or not.
    With *read_proposed*, values holding pending marks are read with the marks
    accepted (the proposal ``deriveFields`` writes in a document under
    review), else with them rejected. ``deriveFields`` writes these (step
    3)."""
    from .spec_review_annotations import apply_inline_marks_text

    refl = SpecReflection(model)
    forms = _resolved_forms(refl, doc)

    def read(path: str, ff: FormFieldSpec) -> Optional[str]:
        raw = doc.form_field(path, ff.name)
        if raw is None:
            return None
        if "{" not in raw:
            return raw.strip()
        return apply_inline_marks_text(raw, accept=read_proposed).strip()

    out: list[SpecDerivedNumber] = []

    # countOf.
    scope = _registry_scope(refl, doc)
    entries_by_id: dict[str, list[str]] = {}
    for list_path in sorted(doc.list_paths):
        for item in doc.list_items(list_path):
            r = refl.resolve(item)
            id_ = r.target_class.section_id if r is not None and r.target_class is not None else None
            if not id_:
                continue
            entries_by_id.setdefault(id_, []).append(item)
    values_by_item: dict[str, dict[str, set[str]]] = {}
    for path in doc.form_paths:
        slash = path.rfind("/")
        if slash <= 0:
            continue
        res = refl.resolve(path)
        if res is None or res.field is None:
            continue
        for ff in res.field.form_fields:
            v = read(path, ff)
            if not v:
                continue
            values_by_item.setdefault(path[:slash], {}).setdefault(ff.name, set()).add(v)
    for form_path, _cls, field in forms:
        owner = form_path[: form_path.rfind("/")]
        for ff in field.form_fields:
            if not ff.count_of:
                continue
            parsed = [SpecPlaceFilter.try_parse_count(t) for t in ff.count_of]
            targets = [t for t in parsed if t is not None]
            if len(targets) != len(parsed) or not all(
                _registry_section_id(t.section_id) in scope for t in targets
            ):
                continue
            counted = 0
            for t in targets:
                for item in entries_by_id.get(t.section_id, []):
                    within = t.within(owner)
                    if within is not None and not item.startswith(within + "/"):
                        continue
                    if t.field is not None and not t.matches(
                        values_by_item.get(item, {}).get(t.field, set())
                    ):
                        continue
                    counted += 1
            out.append(SpecDerivedNumber(form_path, ff.name, str(counted)))

    # productOf, then rankOf over the products just derived.
    products: dict[str, float] = {}
    # The fraction digits each product carries: the sum of its operands', so
    # a product of decimals is written exactly (0.7 × 3 = 2.1, never
    # 2.0999999999999996).
    product_digits: dict[str, int] = {}

    def digits_of(text: str) -> int:
        dot = text.find(".")
        return 0 if dot < 0 else len(text) - dot - 1

    def spec_at(path: str, name: str) -> Optional[FormFieldSpec]:
        res = refl.resolve(path)
        if res is None or res.kind != SpecNodeKind.FORM or res.field is None:
            return None
        return next((ff for ff in res.field.form_fields if ff.name == name), None)

    def number_of(path: str, spec: FormFieldSpec) -> Optional[float]:
        derived = products.get(f"{path}#{spec.name}")
        if derived is not None:
            return derived
        v = read(path, spec)
        if not v:
            return None
        if spec.enum_values:
            return float(spec.enum_values.index(v) + 1) if v in spec.enum_values else None
        return float(v) if _DECIMAL_NUMBER.fullmatch(v) else None

    def fraction_digits_of(path: str, spec: FormFieldSpec) -> int:
        """The fraction digits of the operand *spec* at *path* (0 for an
        enum)."""
        derived = product_digits.get(f"{path}#{spec.name}")
        if derived is not None:
            return derived
        if spec.enum_values:
            return 0
        return digits_of(read(path, spec) or "")

    for form_path, _cls, field in forms:
        owner = form_path[: form_path.rfind("/")]
        for ff in field.form_fields:
            if not ff.product_of:
                continue
            product: Optional[float] = 1.0
            digits = 0
            for operand in ff.product_of:
                dot = operand.find(".")
                path = form_path if dot < 0 else f"{owner}/{operand[:dot]}"
                name = operand if dot < 0 else operand[dot + 1:]
                spec = spec_at(path, name)
                n = None if spec is None else number_of(path, spec)
                if n is None:
                    product = None
                    break
                product *= n
                assert spec is not None
                digits += fraction_digits_of(path, spec)
            if product is None:
                continue
            if digits > 15:
                digits = 15
            product = _to_fixed(product, digits)
            products[f"{form_path}#{ff.name}"] = product
            product_digits[f"{form_path}#{ff.name}"] = digits
            # Written as the field's type writes it (`3.0` in a double).
            base = som_scalar_base(ff.type)
            if base == "double":
                text = som_format_double(product)
            elif base == "int" and product == round(product):
                text = str(int(round(product)))
            else:
                text = _format_number(product)
            out.append(SpecDerivedNumber(form_path, ff.name, text))

    groups: dict[str, list[tuple[str, str, float, Optional[int]]]] = {}
    for form_path, cls, field in forms:
        for ff in field.form_fields:
            by = ff.rank_of
            if by is None:
                continue
            score_spec = spec_at(form_path, by)
            score = None if score_spec is None else number_of(form_path, score_spec)
            if score is None:
                continue
            had_text = (read(form_path, ff) or "").strip()
            had = int(had_text) if _SIGNED_WHOLE.fullmatch(had_text) else None
            groups.setdefault(f"{cls.name}#{field.name}#{ff.name}", []).append(
                (form_path, ff.name, score, had)
            )
    for group in groups.values():
        # Highest score first; equal scores keep the order their ranks give
        # (the rule leaves it open), then path order.
        ordered = sorted(
            group,
            key=lambda g: (-g[2], g[3] if g[3] is not None else 1 << 30, g[0]),
        )
        for i, (path, name, _score, _had) in enumerate(ordered):
            out.append(SpecDerivedNumber(path, name, str(i + 1)))
    return out


def _to_fixed(value: float, digits: int) -> float:
    """Dart's ``double.parse(value.toStringAsFixed(digits))``: the exact
    binary value rounded to *digits* fraction digits, a half away from
    zero."""
    import decimal

    q = decimal.Decimal(value).quantize(
        decimal.Decimal(1).scaleb(-digits), rounding=decimal.ROUND_HALF_UP
    )
    return float(q)


#: A stated rank read back: an optionally signed run of ASCII digits.
_SIGNED_WHOLE = re.compile(r"[+-]?[0-9]+")


# ---------------------------------------------------------------------------
# Phase 12: section ids named in prose
# ---------------------------------------------------------------------------


def _validate_prose_references(
    refl: SpecReflection, doc: SpecDocument
) -> list[SpecValidationError]:
    """Phase 12: the section ids a value's prose names
    (``danglingProseReference``, ``tom_specs_model_rules.md`` §6.2.8). A
    same-document reference ``[ID]`` must name a section of the document: a
    section the document's roots reach in the model (its fixed section id) or
    a list item it holds (its effective id). A candidate is section-id shaped,
    its first segment a section id of the model (an ``[x]`` or ``[1]`` names no
    section). A bare id counts only when it starts with the item-id stem of a
    list whose entries the document can hold (``INEN-INTE-`` of
    ``INEN-INTE-xxx``); one of a registry out of scope is another document's,
    resolved in the set (``crossProseReferenceDangling``). Read: content leaves
    and form preambles holding prose, and the text form fields that are no
    reference, enum, code, URL or stated value; embedded members are not
    prose."""
    roots = _document_root_types(refl, doc)
    if not roots:
        return []
    names = spec_section_id_names(refl, roots)
    known = names.fixed | spec_item_section_ids(refl, doc)
    errors: list[SpecValidationError] = []

    for v in spec_prose_values(refl, doc):
        if "-" not in v.text and "[" not in v.text:
            continue
        where = "the text" if v.field is None else f'form field "{v.field}"'
        refs = spec_prose_references(v.text)
        seen: set[str] = set()
        for id_ in refs.same_document:
            if not names.is_model_id(id_) or id_ in known or id_ in seen:
                continue
            seen.add(id_)
            errors.append(
                SpecValidationError(
                    path=v.path,
                    code=SpecValidationCode.DANGLING_PROSE_REFERENCE,
                    message=f"{where} names [{id_}], which names no section of "
                    "the document",
                )
            )
        for id_ in refs.bare:
            if not names.in_scope_stem(id_) or id_ in known or id_ in seen:
                continue
            seen.add(id_)
            errors.append(
                SpecValidationError(
                    path=v.path,
                    code=SpecValidationCode.DANGLING_PROSE_REFERENCE,
                    message=f"{where} names {id_}, which names no section of the "
                    "document",
                )
            )
    return errors


def spec_prose_form_field(ff: FormFieldSpec) -> bool:
    """Whether form field *ff* holds prose the prose-reference checks read:
    text, no reference (``refersTo``, checked as one), enum, code, URL or
    stated value."""
    return (
        not ff.enum_values
        and not ff.refers_to
        and not ff.code
        and not ff.url
        and not ff.count_of
        and not ff.product_of
        and ff.rank_of is None
        and (som_scalar_base(ff.type) or "String") == "String"
    )


class SpecProseValue(NamedTuple):
    """One value holding prose: its path, its form field (``None`` for a
    content leaf or a form preamble) and its text."""

    path: str
    field: Optional[str]
    text: str


def spec_prose_values(refl: SpecReflection, doc: SpecDocument) -> list[SpecProseValue]:
    """The values of *doc* holding prose, in path order: content leaves and
    form preambles that are no embedded member, and the form fields
    :func:`spec_prose_form_field` accepts, empty ones left out."""
    out: list[SpecProseValue] = []
    for path in sorted(doc.content_paths):
        res = refl.resolve(path)
        if res is None:
            continue
        prose = (
            res.kind == SpecNodeKind.CONTENT
            or res.kind == SpecNodeKind.FORM
            or (res.kind == SpecNodeKind.SECTION and res.target_class is None)
        )
        if not prose or _is_embedded(res.field):
            continue
        text = doc.content(path) or ""
        if text:
            out.append(SpecProseValue(path, None, text))
    for path in sorted(doc.form_paths):
        res = refl.resolve(path)
        if res is None or res.kind != SpecNodeKind.FORM or res.field is None:
            continue
        for ff in res.field.form_fields:
            if not spec_prose_form_field(ff):
                continue
            value = doc.form_field(path, ff.name)
            if not value:
                continue
            out.append(SpecProseValue(path, ff.name, value))
    return out


def spec_item_section_ids(refl: SpecReflection, doc: SpecDocument) -> set[str]:
    """The effective section id of every list item *doc* holds."""
    ids: set[str] = set()
    for list_path in doc.list_paths:
        list_res = refl.resolve(list_path)
        fld = list_res.field if list_res is not None else None
        pattern = fld.section_id_pattern if fld is not None else None
        stem = fld.name if fld is not None else list_path.split("/")[-1]
        for i, item in enumerate(doc.list_items(list_path)):
            ids.add(
                effective_list_item_section_id(
                    stored_id=doc.item_section_id(item),
                    pattern=pattern,
                    position=i + 1,
                    fallback_stem=stem,
                )
            )
    return ids


_SECTION_ID_SHAPE = re.compile(r"[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*")


class SpecSectionIdNames:
    """The section ids of a model as the prose-reference checks read them, for
    a set of roots."""

    def __init__(
        self, fixed: set[str], model_ids: set[str], stems: list[str]
    ) -> None:
        #: The fixed section ids of every class the roots reach and of its
        #: fields.
        self.fixed = fixed
        #: The fixed section ids of the whole model.
        self._model_ids = model_ids
        #: The item-id stems (``INEN-INTE-``) of the lists the roots reach.
        self._stems = stems

    def is_model_id(self, id_: str) -> bool:
        """Whether *id_* is section-id shaped with a first segment the model
        knows."""
        if _SECTION_ID_SHAPE.fullmatch(id_) is None:
            return False
        dash = id_.find("-")
        return (id_ if dash < 0 else id_[:dash]) in self._model_ids or (
            id_ in self._model_ids
        )

    def in_scope_stem(self, id_: str) -> bool:
        """Whether *id_* carries one of the stems, with something after it."""
        return any(len(id_) > len(s) and id_.startswith(s) for s in self._stems)


def spec_section_id_names(refl: SpecReflection, roots: set[str]) -> SpecSectionIdNames:
    """:class:`SpecSectionIdNames` of *refl*'s model for *roots* (root type
    names)."""
    fixed: set[str] = set()
    stems: set[str] = set()
    for type_name in roots:
        for name in refl.reachable_class_names(type_name):
            cls = refl.class_named(name)
            if cls is None:
                continue
            if cls.section_id:
                fixed.add(cls.section_id)
            for f in cls.fields:
                if f.section_id:
                    fixed.add(f.section_id)
                pattern = f.section_id_pattern
                if pattern is not None and pattern.endswith("xxx") and len(pattern) > 3:
                    stems.add(pattern[:-3])
    model: set[str] = set()
    for cls in refl.model.classes.values():
        if cls.section_id:
            model.add(cls.section_id)
        for f in cls.fields:
            if f.section_id:
                model.add(f.section_id)
    return SpecSectionIdNames(fixed, model, sorted(stems))


# ---------------------------------------------------------------------------
# Phase 13: the shape of a use case
# ---------------------------------------------------------------------------

#: An extension's label: a number and lower-case letters (``2a``).
_EXTENSION_LABEL = re.compile(r"([0-9]+)([a-z]+)")


def _validate_use_cases(
    refl: SpecReflection, doc: SpecDocument
) -> list[SpecValidationError]:
    """Phase 13: the shape of a use case (SOM §9). Recognised by the model's
    facts, never by class name: an **extension** is a list item whose class
    has a form field ``branchPoint`` referring to ``S.@sectionId``, and may
    hold a ``returnKind`` (``resumeAtStep`` resumes) and, in a member form, a
    ``resumeStep``; a **step** is a list item of class ``S`` holding the form
    field ``stepNumber``; a **use case** is the nearest list item above a step
    list. Steps and extensions are read in path order, the use cases' steps in
    list order."""
    # Imported here: spec_review_annotations imports this module.
    from .spec_review_annotations import apply_inline_marks_text

    # Every list item, with its class.
    item_class: dict[str, SpecClass] = {}
    list_of: dict[str, str] = {}
    for list_path in sorted(doc.list_paths):
        for item in doc.list_items(list_path):
            res = refl.resolve(item)
            cls = res.target_class if res is not None else None
            if cls is not None:
                item_class[item] = cls
            list_of[item] = list_path

    def nearest_item(path: str) -> Optional[str]:
        p = path
        while True:
            slash = p.rfind("/")
            if slash < 0:
                return None
            p = p[:slash]
            if p in list_of:
                return p

    def form_with(c: SpecClass, name: str) -> Optional[SpecField]:
        for f in c.fields:
            if f.kind != SpecFieldKind.FORM:
                continue
            if any(ff.name == name for ff in f.form_fields):
                return f
        return None

    # The step classes the model's `branchPoint` fields name, and the
    # extensions the document holds.
    step_classes: set[str] = set()
    extension_classes: set[str] = set()
    slot_suffix = f".{K_SECTION_ID_SLOT}"
    for c in refl.model.classes.values():
        branch_form = form_with(c, "branchPoint")
        if branch_form is None:
            continue
        ff = next(x for x in branch_form.form_fields if x.name == "branchPoint")
        targets = [
            t[: len(t) - len(slot_suffix)]
            for t in ff.refers_to
            if t.endswith(slot_suffix)
        ]
        if not targets or c.section_id is None:
            continue
        step_classes.update(targets)
        extension_classes.add(c.section_id)
    extensions = [
        item for item, cls in item_class.items() if cls.section_id in extension_classes
    ]
    if not step_classes:
        return []

    # The steps, by use case (in list order), with their effective ids.
    steps: dict[str, list[str]] = {}
    step_id: dict[str, str] = {}
    step_owner: dict[str, str] = {}
    for list_path in sorted(doc.list_paths):
        items = doc.list_items(list_path)
        res = refl.resolve(list_path)
        fld = res.field if res is not None else None
        for i, item in enumerate(items):
            cls = item_class.get(item)
            if cls is None or cls.section_id not in step_classes:
                continue
            if form_with(cls, "stepNumber") is None:
                continue
            owner = nearest_item(item)
            if owner is None:
                continue
            steps.setdefault(owner, []).append(item)
            step_owner[item] = owner
            step_id[item] = effective_list_item_section_id(
                stored_id=doc.item_section_id(item),
                pattern=fld.section_id_pattern if fld is not None else None,
                position=i + 1,
                fallback_stem=fld.name if fld is not None else list_path.split("/")[-1],
            )

    def form_path(item: str, field: str) -> str:
        f = form_with(item_class[item], field)
        assert f is not None
        return f"{item}/{refl.field_segment(f)}"

    def value(item: str, field: str) -> str:
        f = form_with(item_class[item], field)
        if f is None:
            return ""
        return apply_inline_marks_text(
            doc.form_field(f"{item}/{refl.field_segment(f)}", field) or "",
            accept=False,
        ).strip()

    errors: list[SpecValidationError] = []

    # 1. The step numbers of each use case run 1 … n.
    for owner in sorted(steps):
        lst = steps[owner]
        numbers = [value(s, "stepNumber") for s in lst]
        for i in range(len(lst)):
            if numbers[i] == str(i + 1):
                continue
            shown = ", ".join("?" if n == "" else n for n in numbers)
            errors.append(
                SpecValidationError(
                    path=form_path(lst[i], "stepNumber"),
                    code=SpecValidationCode.USE_CASE_STEP_NUMBERING,
                    message=f'step {i + 1} of the use case is numbered '
                    f'"{numbers[i]}"; the steps are numbered {shown}, not '
                    f"1 … {len(lst)}",
                )
            )
            break

    # 2–4. Each extension's label, branch and resume steps, and return.
    labels: dict[str, dict[str, str]] = {}
    for ext in extensions:
        owner = nearest_item(ext)

        def resolve(id_: str, owner: Optional[str] = owner) -> Optional[str]:
            for s in steps.get(owner, []) if owner is not None else []:
                if step_id[s] == id_:
                    return s
            return None

        def elsewhere(id_: str, owner: Optional[str] = owner) -> bool:
            return any(
                v == id_ and step_owner.get(k) != owner for k, v in step_id.items()
            )

        branch = value(ext, "branchPoint")
        branch_step = None if branch == "" else resolve(branch)
        targets: list[tuple[str, str, str]] = []
        if branch:
            targets.append(("branch", branch, form_path(ext, "branchPoint")))
        resume_form = form_with(item_class[ext], "resumeStep")
        resume = "" if resume_form is None else value(ext, "resumeStep")
        if resume:
            targets.append(("resume", resume, form_path(ext, "resumeStep")))
        for kind, id_, path in targets:
            if resolve(id_) is None and elsewhere(id_):
                errors.append(
                    SpecValidationError(
                        path=path,
                        code=SpecValidationCode.EXTENSION_TARGET_FOREIGN,
                        message=f"the {kind} step {id_} is a step of another use "
                        "case, not of this one",
                    )
                )

        # The label names the branch step's number, once per use case.
        headline = apply_inline_marks_text(
            doc.headline(ext) or "", accept=False
        ).strip()
        word = re.split(r"\s+", headline)[0]
        m = _EXTENSION_LABEL.fullmatch(word)
        if m is not None:
            seen = labels.setdefault(owner or "", {})
            first = seen.get(word)
            if first is not None:
                errors.append(
                    SpecValidationError(
                        path=ext,
                        code=SpecValidationCode.EXTENSION_LABEL_MISMATCH,
                        message=f"the label {word} is used by {first} too",
                    )
                )
            else:
                seen[word] = ext
            if branch_step is not None:
                number = value(branch_step, "stepNumber")
                if number and number != m.group(1):
                    errors.append(
                        SpecValidationError(
                            path=ext,
                            code=SpecValidationCode.EXTENSION_LABEL_MISMATCH,
                            message=f"the label {word} names step {m.group(1)}, "
                            f"but the branch step {branch} is step {number}",
                        )
                    )

        # A resuming extension names its resume step; no other one does.
        return_kind = value(ext, "returnKind")
        if resume_form is None or not return_kind:
            continue
        resumes = return_kind == "resumeAtStep"
        if resumes and not resume:
            errors.append(
                SpecValidationError(
                    path=form_path(ext, "resumeStep"),
                    code=SpecValidationCode.RESUME_STEP_MISSING,
                    message="the extension resumes at a step but names no resume "
                    "step",
                )
            )
        elif not resumes and resume:
            errors.append(
                SpecValidationError(
                    path=form_path(ext, "resumeStep"),
                    code=SpecValidationCode.RESUME_STEP_MISSING,
                    message=f"the extension does not resume ({return_kind}) but "
                    f"names the resume step {resume}",
                )
            )
    return errors
