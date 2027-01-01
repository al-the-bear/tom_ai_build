//! `spec_validator` — validates a concrete [`SpecDocument`]'s values against a
//! [`SpecModel`] via the [`SpecReflection`] resolver, a faithful port of the Go
//! `spec_validator.go`.
//!
//! The check is over the values a document holds: every set path must resolve to
//! a node of a compatible kind, every form sub-key must name a real form field,
//! and every populated list must meet its `@Min` item count. Schema completeness
//! (mandatory-but-absent nodes) is a separate concern and is not reported here.

use crate::spec_document::SpecDocument;
use crate::spec_generation_units::SPEC_STANDARD_EMITTERS;
use crate::spec_model::{
    FormFieldSpec, SpecClass, SpecField, SpecModel, SPEC_FIELD_KIND_FORM, SPEC_FIELD_KIND_LIST,
};
use crate::spec_paths::spec_path_join;
use crate::spec_place::SpecPlaceFilter;
use crate::spec_reference_aliases::spec_reference_aliases;
use crate::spec_reflection::{
    SpecReflection, SpecResolution, SPEC_NODE_KIND_CONTENT, SPEC_NODE_KIND_FORM,
    SPEC_NODE_KIND_LIST, SPEC_NODE_KIND_SCALAR, SPEC_NODE_KIND_SECTION,
};
use crate::spec_review_annotations::{apply_inline_marks_text, strip_annotations_text};
use crate::spec_section_id::{effective_list_item_section_id, K_SECTION_ID_SLOT};
use crate::spec_typed_values::{
    is_int_text, som_format_double, som_is_typed_field, som_scalar_base, som_typed_reading,
    som_typed_text_readable,
};
use crate::spec_value_markdown::{is_embedded, spec_prose_references};
use std::collections::{BTreeMap, BTreeSet};

/// Why a single value in a document is invalid against the model.
pub const SPEC_VALIDATION_CODE_DANGLING_PATH: &str = "danglingPath";
pub const SPEC_VALIDATION_CODE_KIND_MISMATCH: &str = "kindMismatch";
pub const SPEC_VALIDATION_CODE_UNKNOWN_FORM_FIELD: &str = "unknownFormField";
pub const SPEC_VALIDATION_CODE_MIN_ITEMS: &str = "minItems";
pub const SPEC_VALIDATION_CODE_ONE_OF_CASE_MISMATCH: &str = "oneOfCaseMismatch";
pub const SPEC_VALIDATION_CODE_DANGLING_REFERENCE: &str = "danglingReference";
/// A form field whose model type is an enum holds a token the enum does not
/// declare. The typed read is forgiving (an unknown token answers `None`), and a
/// document is loaded far more often than it is written through a setter, so
/// without this the value is simply dropped. An EMPTY value is absence, not a
/// bad value, and is not reported.
pub const SPEC_VALIDATION_CODE_ENUM_VALUE_UNKNOWN: &str = "enumValueUnknown";
/// A form field that states a count (`Field.countOf`) holds a number that is
/// not the number of entries the document holds, or no whole number at all
/// (vsctsa43). A total kept by hand drifts from the list it describes the first
/// time the list changes and the total does not.
pub const SPEC_VALIDATION_CODE_COUNT_MISMATCH: &str = "countMismatch";
/// A typed field (`int`, `double`, `num` or `bool`) — a form field or a scalar
/// leaf — holds text its type cannot read (`lots` in an `int`). The typed read
/// refuses such text rather than answering `None`, and the setters refuse to
/// store it, but a document edited by hand or by another tool can still carry
/// it; this is where it is reported. Empty text is absence, not a bad value,
/// and is not reported.
pub const SPEC_VALIDATION_CODE_VALUE_TYPE_MISMATCH: &str = "valueTypeMismatch";
/// A form field whose value is derived from other fields — a product
/// (`Field.productOf`) or a rank by a sibling field (`Field.rankOf`) — holds a
/// value the fields it is derived from do not give, or no number at all
/// (uamtc10). A risk score kept by hand drifts the first time probability or
/// impact changes and the score does not.
pub const SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH: &str = "derivedValueMismatch";
/// A form the document holds leaves a `required` field empty (uamtc16).
///
/// Checked for every form instance the document holds — a class-level form, a
/// form declared on a section member, in a list item or not — so an absent
/// form is absence, not an incomplete one. The schema tier checks class-level
/// forms of the rendition only; this is the check that reaches every form.
pub const SPEC_VALIDATION_CODE_MISSING_REQUIRED_FIELD: &str = "missingRequiredField";
/// A reference field that holds one id (no `Field.multiple`) holds a
/// comma-separated list (uamtc17). A field meant for one reference must not
/// silently hold several; each id of the list is still resolved, so a dangling
/// one is a `danglingReference` as well.
pub const SPEC_VALIDATION_CODE_MULTIPLE_REFERENCES: &str = "multipleReferences";
/// A comment block or a question block sits inside a form field's value —
/// between or below the form's fields — instead of in the form's preamble
/// (SOM §11.9.4).
pub const SPEC_VALIDATION_CODE_ANNOTATION_MISPLACED: &str = "annotationMisplaced";
/// An annotation does not follow the notation (SOM §11.9.5): an unclosed or
/// nested inline mark, a substitution without `~>`, a comment id that is not
/// `C-<n>`, a question header that is not `**❓ <ID> — <topic>:**`, or a
/// question or answer inside a comment block.
pub const SPEC_VALIDATION_CODE_ANNOTATION_MALFORMED: &str = "annotationMalformed";
/// A comment id or a question id is used twice in one document (SOM §11.9.5).
pub const SPEC_VALIDATION_CODE_DUPLICATE_ANNOTATION_ID: &str = "duplicateAnnotationId";
/// A section's `units` (SOM §11.2) names an id no generation-unit entry of the
/// document declares.
pub const SPEC_VALIDATION_CODE_UNKNOWN_UNIT: &str = "unknownUnit";
/// A section carries `units`, but neither its class nor any class reachable
/// beneath it routes anything to CodeSpecs (`@CodeSpecKind`), so the units
/// would place nothing.
pub const SPEC_VALIDATION_CODE_UNITS_UNROUTED: &str = "unitsUnrouted";
/// Two generation-unit entries declare one `unitId`; reported at the second.
pub const SPEC_VALIDATION_CODE_DUPLICATE_UNIT_ID: &str = "duplicateUnitId";
/// A generation-unit entry names neither a `deploymentTarget` nor a
/// `component`, so it builds nothing.
pub const SPEC_VALIDATION_CODE_UNIT_BUILDS_NOTHING: &str = "unitBuildsNothing";
/// A generation-unit mapping's `area` is not an area code (`CE-` followed by
/// capital letters).
pub const SPEC_VALIDATION_CODE_UNIT_AREA_MALFORMED: &str = "unitAreaMalformed";
/// A generation-unit emitter names no standard emitter
/// ([`SPEC_STANDARD_EMITTERS`]: `openapi`, `jsonschema`, `icu`, `asyncapi`, `markdown`).
pub const SPEC_VALIDATION_CODE_UNIT_EMITTER_UNKNOWN: &str = "unitEmitterUnknown";
/// A section's heading change ids (SOM §11.2 `changes`, the YAML `changes:`
/// key of SOM §12.3) are not a list of change items — an empty item, an item
/// with a space, an item that is neither `CHI-ITEM-<n>` nor
/// `<version>:CHI-ITEM-<n>` — or name one item twice (SOM §11.9.5). That each
/// names an item of the release is the `PRM`'s check
/// ([`release_checks`](crate::release_checks), `prmUnnamedChange`).
pub const SPEC_VALIDATION_CODE_CHANGES_MALFORMED: &str = "changesMalformed";
/// A change-item token `{#…}` (SOM §11.9.3, a release change mark) with no
/// insert, delete or substitute mark — and its attribution token — directly
/// before it (SOM §11.9.5). Only a token naming a change item is read as one:
/// `{#n1}` is the reading notation's id attribute.
pub const SPEC_VALIDATION_CODE_CHANGE_TOKEN_WITHOUT_MARK: &str = "changeTokenWithoutMark";
/// A change-item token that does not read as a comma-separated list of items:
/// empty, an empty item, or a space (SOM §11.9.5).
pub const SPEC_VALIDATION_CODE_CHANGE_TOKEN_MALFORMED: &str = "changeTokenMalformed";
/// An item of a change-item token that is neither `CHI-ITEM-<n>` nor
/// `<version>:CHI-ITEM-<n>` (SOM §11.9.5).
pub const SPEC_VALIDATION_CODE_CHANGE_ITEM_INVALID: &str = "changeItemInvalid";

// The link checks of one document (`validate_links`,
// `tom_specs_model_rules.md` §9.7). A stored derived value its sources do not
// give is reported as derivedValueMismatch above.

/// A `@DerivedFrom.lookup` finds no row for its key, or more than one.
pub const SPEC_VALIDATION_CODE_DERIVED_LOOKUP_MISS: &str = "derivedLookupMiss";
/// A stored reference list derived by `@DerivedFrom.rows` names ids that none
/// of its source rows give (uamsau3): the value holds what the rows lack, so
/// deriving it would drop those ids. Reported instead of
/// [`SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH`], with the ids.
/// `derive_fields` leaves the value and proposes one source row per id, typed
/// by the derivation's `where`; a row whose direction is wrong is rejected and
/// the id removed from the value.
pub const SPEC_VALIDATION_CODE_DERIVED_VALUE_UNBACKED: &str = "derivedValueUnbacked";
/// A list derived by `@DerivedFrom.rows` with `map` (one item per source row)
/// lacks the item a source row gives (uamsau3); reported at the list, once per
/// row. `derive_fields` adds the item.
pub const SPEC_VALIDATION_CODE_DERIVED_ITEM_MISSING: &str = "derivedItemMissing";
/// An item of a list derived by `@DerivedFrom.rows` with `map` that no source
/// row gives (uamsau3); reported at the item, which keeps its own subsections.
/// `derive_fields` proposes its deletion (marked): a reviewer who rejects it
/// adds the row the item stands for.
pub const SPEC_VALIDATION_CODE_DERIVED_ITEM_UNBACKED: &str = "derivedItemUnbacked";
/// Two link rows beneath one element name the same id with the same type (the
/// values `@ExtractsLinks` sets); reported at the second.
pub const SPEC_VALIDATION_CODE_DUPLICATE_LINK_ROW: &str = "duplicateLinkRow";
/// A link names an entry whose other end (`inverseOf`) does not name it back,
/// or a symmetric row has no counterpart on the entry it names. An end whose
/// registry the document does not hold is skipped.
pub const SPEC_VALIDATION_CODE_INVERSE_MISSING: &str = "inverseMissing";
/// An id named in an `@ExtractsLinks` text has no row. An id that has a row of
/// any type is a reference to it and is not reported.
pub const SPEC_VALIDATION_CODE_EXTRACTED_LINK_MISSING: &str = "extractedLinkMissing";
/// A generated row (its `@ExtractsLinks` `set` values match) names an id the
/// text no longer names.
pub const SPEC_VALIDATION_CODE_EXTRACTED_LINK_STALE: &str = "extractedLinkStale";
/// A summary row (`@SummaryOf`) names no element of its detail list.
pub const SPEC_VALIDATION_CODE_SUMMARY_NOT_IN_DETAIL: &str = "summaryNotInDetail";
/// Under `relation: equal`, a detail element no summary row names.
pub const SPEC_VALIDATION_CODE_DETAIL_NOT_IN_SUMMARY: &str = "detailNotInSummary";
/// Two summary rows name one detail element; reported at the second.
pub const SPEC_VALIDATION_CODE_SUMMARY_DUPLICATE: &str = "summaryDuplicate";
/// A `@SameAs` copy holds a value its holder does not (or lacks one it holds):
/// the two positions of the section were edited apart.
pub const SPEC_VALIDATION_CODE_SAME_AS_MISMATCH: &str = "sameAsMismatch";
/// A value a link check reads holds pending change marks. It is read with
/// every mark rejected (the reviewed state) and listed for the user.
pub const SPEC_VALIDATION_CODE_LINK_VALUE_PENDING: &str = "linkValuePending";
/// A change `deriveFields` would write in a document under review that cannot
/// be marked exactly (a difference inside fenced code, SOM §11.9.3); it is
/// left as it was, for the agent.
pub const SPEC_VALIDATION_CODE_UNMARKABLE: &str = "unmarkable";

// Embedded content (SOM §11.3 rule 7, phase 11): an embedded member's YAML
// parsed and checked against its schema as DocSpecs checks it
// (`check_embedded_stored`). The finding's `line` is the line in the stored
// YAML text.

/// The member holds no value, or (rendition text kept from a Markdown
/// section) text that is not one fenced `yaml` block.
pub const SPEC_VALIDATION_CODE_EMBEDDED_MISSING: &str = "embeddedMissing";
/// The YAML does not parse, or a map key is not a string.
pub const SPEC_VALIDATION_CODE_EMBEDDED_PARSE: &str = "embeddedParse";
/// One schema error, with its JSON path (`$[1].provider: …`); also a top
/// level that does not fit the member's `shape`.
pub const SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA: &str = "embeddedSchema";
/// A `shape: list` value with an `itemKey`: an entry without the key, or a
/// key value that repeats (reported at the repeat).
pub const SPEC_VALIDATION_CODE_EMBEDDED_DUPLICATE_KEY: &str = "embeddedDuplicateKey";
/// The schema the member names is neither a readable path nor a known `$id`,
/// or a schema it `$ref`s is not found. The rest still validates.
pub const SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA_NOT_FOUND: &str = "embeddedSchemaNotFound";
/// The schema uses a keyword the runtime's checker does not support (this
/// runtime's regular expressions have no lookaround: the `pattern` of the
/// todo schemas 1.0 to 1.3); the rest of the schema is still checked.
pub const SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA_UNSUPPORTED: &str = "embeddedSchemaUnsupported";
/// A warning, the one of `validate_document`
/// ([`SpecValidationError::is_warning`]): the YAML holds comments, which the
/// canonical writing drops.
pub const SPEC_VALIDATION_CODE_EMBEDDED_COMMENTS: &str = "embeddedComments";
/// A value's prose names a section that does not exist (phase 12): a
/// same-document reference `[ID]`, or a bare section id of a registry the
/// document reaches (`INEN-INTE-UC-12`), that names no section of the
/// document (`tom_specs_model_rules.md` §6.2.8).
pub const SPEC_VALIDATION_CODE_DANGLING_PROSE_REFERENCE: &str = "danglingProseReference";
/// A use case's main-scenario step numbers, in list order, do not run 1 … n
/// (phase 13): a number is missing, repeated, out of order or no whole number.
pub const SPEC_VALIDATION_CODE_USE_CASE_STEP_NUMBERING: &str = "useCaseStepNumbering";
/// An extension's label (the first word of its headline, `2a`: a number and
/// letters) names another step than its branch step's number, or is used by an
/// earlier extension of the same use case (phase 13). A headline without a
/// label is not read.
pub const SPEC_VALIDATION_CODE_EXTENSION_LABEL_MISMATCH: &str = "extensionLabelMismatch";
/// An extension's branch or resume step is a step of another use case
/// (phase 13).
pub const SPEC_VALIDATION_CODE_EXTENSION_TARGET_FOREIGN: &str = "extensionTargetForeign";
/// An extension that resumes (`returnKind: resumeAtStep`) names no resume
/// step, or one that does not resume names one (phase 13).
pub const SPEC_VALIDATION_CODE_RESUME_STEP_MISSING: &str = "resumeStepMissing";

/// Every `SPEC_VALIDATION_CODE_*` constant, in declaration order — the
/// enumerable vocabulary Dart has from its enum, as [`DOCSPECS_ALL_RULES`](crate::DOCSPECS_ALL_RULES)
/// is for the §14 rules. A tool switches over it exhaustively instead of
/// matching on message text; a runtime test reads the constants above and
/// fails when one is missing here.
pub const SPEC_VALIDATION_ALL_CODES: [&str; 51] = [
    SPEC_VALIDATION_CODE_DANGLING_PATH,
    SPEC_VALIDATION_CODE_KIND_MISMATCH,
    SPEC_VALIDATION_CODE_UNKNOWN_FORM_FIELD,
    SPEC_VALIDATION_CODE_MIN_ITEMS,
    SPEC_VALIDATION_CODE_ONE_OF_CASE_MISMATCH,
    SPEC_VALIDATION_CODE_DANGLING_REFERENCE,
    SPEC_VALIDATION_CODE_ENUM_VALUE_UNKNOWN,
    SPEC_VALIDATION_CODE_COUNT_MISMATCH,
    SPEC_VALIDATION_CODE_VALUE_TYPE_MISMATCH,
    SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH,
    SPEC_VALIDATION_CODE_MISSING_REQUIRED_FIELD,
    SPEC_VALIDATION_CODE_MULTIPLE_REFERENCES,
    SPEC_VALIDATION_CODE_ANNOTATION_MISPLACED,
    SPEC_VALIDATION_CODE_ANNOTATION_MALFORMED,
    SPEC_VALIDATION_CODE_DUPLICATE_ANNOTATION_ID,
    SPEC_VALIDATION_CODE_UNKNOWN_UNIT,
    SPEC_VALIDATION_CODE_UNITS_UNROUTED,
    SPEC_VALIDATION_CODE_DUPLICATE_UNIT_ID,
    SPEC_VALIDATION_CODE_UNIT_BUILDS_NOTHING,
    SPEC_VALIDATION_CODE_UNIT_AREA_MALFORMED,
    SPEC_VALIDATION_CODE_UNIT_EMITTER_UNKNOWN,
    SPEC_VALIDATION_CODE_CHANGES_MALFORMED,
    SPEC_VALIDATION_CODE_CHANGE_TOKEN_WITHOUT_MARK,
    SPEC_VALIDATION_CODE_CHANGE_TOKEN_MALFORMED,
    SPEC_VALIDATION_CODE_CHANGE_ITEM_INVALID,
    SPEC_VALIDATION_CODE_DERIVED_LOOKUP_MISS,
    SPEC_VALIDATION_CODE_DERIVED_VALUE_UNBACKED,
    SPEC_VALIDATION_CODE_DERIVED_ITEM_MISSING,
    SPEC_VALIDATION_CODE_DERIVED_ITEM_UNBACKED,
    SPEC_VALIDATION_CODE_DUPLICATE_LINK_ROW,
    SPEC_VALIDATION_CODE_INVERSE_MISSING,
    SPEC_VALIDATION_CODE_EXTRACTED_LINK_MISSING,
    SPEC_VALIDATION_CODE_EXTRACTED_LINK_STALE,
    SPEC_VALIDATION_CODE_SUMMARY_NOT_IN_DETAIL,
    SPEC_VALIDATION_CODE_DETAIL_NOT_IN_SUMMARY,
    SPEC_VALIDATION_CODE_SUMMARY_DUPLICATE,
    SPEC_VALIDATION_CODE_SAME_AS_MISMATCH,
    SPEC_VALIDATION_CODE_LINK_VALUE_PENDING,
    SPEC_VALIDATION_CODE_UNMARKABLE,
    SPEC_VALIDATION_CODE_EMBEDDED_MISSING,
    SPEC_VALIDATION_CODE_EMBEDDED_PARSE,
    SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA,
    SPEC_VALIDATION_CODE_EMBEDDED_DUPLICATE_KEY,
    SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA_NOT_FOUND,
    SPEC_VALIDATION_CODE_EMBEDDED_SCHEMA_UNSUPPORTED,
    SPEC_VALIDATION_CODE_EMBEDDED_COMMENTS,
    SPEC_VALIDATION_CODE_DANGLING_PROSE_REFERENCE,
    SPEC_VALIDATION_CODE_USE_CASE_STEP_NUMBERING,
    SPEC_VALIDATION_CODE_EXTENSION_LABEL_MISMATCH,
    SPEC_VALIDATION_CODE_EXTENSION_TARGET_FOREIGN,
    SPEC_VALIDATION_CODE_RESUME_STEP_MISSING,
];

/// The declaration order of `code` (Dart's `SpecValidationCode.index`), which
/// sorted finding lists follow; `-1` for a code that is not one.
pub fn spec_validation_code_index(code: &str) -> i64 {
    SPEC_VALIDATION_ALL_CODES
        .iter()
        .position(|c| *c == code)
        .map_or(-1, |i| i as i64)
}

/// One problem found while validating a document.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct SpecValidationError {
    pub path: String,
    pub code: String,
    pub message: String,
    /// The line in the stored YAML text of an embedded member's finding
    /// (phase 11); `None` otherwise.
    pub line: Option<usize>,
}

impl SpecValidationError {
    /// Whether the finding is a warning rather than an error: only
    /// `embeddedComments` is. A warning does not make a document invalid.
    pub fn is_warning(&self) -> bool {
        self.code == SPEC_VALIDATION_CODE_EMBEDDED_COMMENTS
    }

    /// Renders the error as `[code] path: message`.
    pub fn to_display(&self) -> String {
        format!("[{}] {}: {}", self.code, self.path, self.message)
    }
}

impl std::fmt::Display for SpecValidationError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.to_display())
    }
}

fn dangling(path: &str) -> SpecValidationError {
    SpecValidationError {
        path: path.to_string(),
        code: SPEC_VALIDATION_CODE_DANGLING_PATH.to_string(),
        message: "path does not resolve to any model node".to_string(),
        line: None,
    }
}

/// Validates `doc` against `model`. Returns an empty vector when the document is
/// valid; otherwise one error per problem, in a stable order: the ten phases of
/// SOM §9 (content paths, forms, lists, `@OneOf` cases, references, stated
/// counts, derived values, generation units, then the link checks of
/// [`crate::spec_links_validator::validate_links`] as phases 9 and 10), the
/// section ids named in prose (phase 12), the shape of a use case (phase 13),
/// then the review-annotation findings.
pub fn validate_document(model: &SpecModel, doc: &SpecDocument) -> Vec<SpecValidationError> {
    validate_document_with_schemas(model, doc, None)
}

/// [`validate_document`] with the JSON Schemas of embedded members (SOM §11.3
/// rule 7) found by `schemas` (`None`: the copies bundled with the runtime).
/// The embedded members are checked as phase 11, and the heading change ids
/// (`changesMalformed`) last. A document holding release change marks (SOM
/// §11.9.3) is checked as the release has it so far (its release view, the
/// marks read accepted); the embedded members, the review annotations and the
/// heading change ids stay on the document as stored. A document whose
/// findings are all warnings ([`SpecValidationError::is_warning`]) is valid.
pub fn validate_document_with_schemas(
    model: &SpecModel,
    stored: &SpecDocument,
    schemas: Option<&crate::spec_json_schema::SpecSchemaResolver>,
) -> Vec<SpecValidationError> {
    let view;
    let doc = if holds_release_change_marks(stored) {
        view = crate::spec_change_marks::spec_release_view(stored, Some(model), schemas);
        &view
    } else {
        stored
    };
    let refl = SpecReflection::new(model);
    let mut errors = Vec::new();

    // 1. Content/scalar/enum leaves. (content_paths is already sorted.)
    for path in doc.content_paths() {
        match refl.resolve(&path) {
            None => errors.push(dangling(&path)),
            Some(res) => {
                // A form node is the one non-leaf that legitimately carries
                // content: it is the form's preamble, the free text before the
                // first field line (SOM §11.4 rule 7), in the same slot a plain
                // section's body uses.
                // A wrapper section (TextSection, ...) is the other: its class
                // is not exported, so it resolves to no class and its text is
                // stored at its own path, the way the YAML codec writes it.
                let is_wrapper_section =
                    res.kind == SPEC_NODE_KIND_SECTION && res.target_class.is_none();
                if !res.is_value_leaf() && res.kind != SPEC_NODE_KIND_FORM && !is_wrapper_section {
                    errors.push(SpecValidationError {
                        path: path.clone(),
                        code: SPEC_VALIDATION_CODE_KIND_MISMATCH.to_string(),
                        message: format!("expected a value leaf but path resolves to {}", res.kind),
                        line: None,
                    });
                } else if res.kind == SPEC_NODE_KIND_SCALAR {
                    let ty = res.field.as_ref().map(|f| f.type_.as_str());
                    let value = doc.content(&path).cloned();
                    if !som_typed_text_readable(ty, value.as_deref()) {
                        errors.push(SpecValidationError {
                            path: path.clone(),
                            code: SPEC_VALIDATION_CODE_VALUE_TYPE_MISMATCH.to_string(),
                            message: format!(
                                "holds \"{}\", which is not readable as {}",
                                value.as_deref().unwrap_or(""),
                                som_scalar_base(ty).unwrap_or("")
                            ),
                            line: None,
                        });
                    }
                }
            }
        }
    }

    // 2. Form sections.
    for path in doc.form_paths() {
        let res = match refl.resolve(&path) {
            None => {
                errors.push(dangling(&path));
                continue;
            }
            Some(r) => r,
        };
        let field = match &res.field {
            Some(f) if res.kind == SPEC_NODE_KIND_FORM => f.clone(),
            _ => {
                errors.push(SpecValidationError {
                    path: path.clone(),
                    code: SPEC_VALIDATION_CODE_KIND_MISMATCH.to_string(),
                    message: format!("expected a form section but path resolves to {}", res.kind),
                    line: None,
                });
                continue;
            }
        };
        let declared: std::collections::HashMap<&str, _> = field
            .form_fields
            .iter()
            .map(|ff| (ff.name.as_str(), ff))
            .collect();
        for name in doc.form_field_names(&path) {
            let spec = match declared.get(name.as_str()) {
                Some(spec) => *spec,
                None => {
                    errors.push(SpecValidationError {
                        path: path.clone(),
                        code: SPEC_VALIDATION_CODE_UNKNOWN_FORM_FIELD.to_string(),
                        message: format!(
                            "form field \"{}\" is not declared on {}",
                            name, field.name
                        ),
                        line: None,
                    });
                    continue;
                }
            };
            if spec.enum_values.is_empty() {
                let text = typed_value(doc.form_field_or(&path, &name), spec);
                // A stated count (`count_of`) is checked by countMismatch, a
                // derived value (`product_of`, `rank_of`) by
                // derivedValueMismatch; both already report text that is no
                // number, and one finding is enough.
                if spec.count_of.is_empty()
                    && spec.product_of.is_empty()
                    && spec.rank_of.is_none()
                    && !som_typed_text_readable(Some(&spec.type_), Some(&text))
                {
                    errors.push(SpecValidationError {
                        path: path.clone(),
                        code: SPEC_VALIDATION_CODE_VALUE_TYPE_MISMATCH.to_string(),
                        message: format!(
                            "form field \"{}\" holds \"{}\", which is not readable as {}",
                            name,
                            text,
                            som_scalar_base(Some(&spec.type_)).unwrap_or("")
                        ),
                        line: None,
                    });
                }
                continue;
            }
            let value = typed_value(doc.form_field_or(&path, &name), spec);
            // Absence is not a bad value.
            if value.is_empty() {
                continue;
            }
            if !spec.enum_values.iter().any(|v| v == &value) {
                errors.push(SpecValidationError {
                    path: path.clone(),
                    code: SPEC_VALIDATION_CODE_ENUM_VALUE_UNKNOWN.to_string(),
                    message: format!(
                        "form field \"{}\" holds \"{}\", which {} does not declare ({})",
                        name,
                        value,
                        spec.type_,
                        spec.enum_values.join(", ")
                    ),
                    line: None,
                });
            }
        }
        // A form the document holds must fill its required fields; the
        // declared order makes the findings for one form stable (uamtc16).
        let owner = match path.rfind('/') {
            Some(slash) if slash > 0 => refl
                .resolve(&path[..slash])
                .and_then(|r| r.target_class.map(|c| c.name)),
            _ => None,
        };
        let form_name = match owner {
            Some(owner) => format!("{}.{}", owner, field.name),
            None => field.name.clone(),
        };
        for ff in &field.form_fields {
            if !ff.required {
                continue;
            }
            if typed_value(doc.form_field_or(&path, &ff.name), ff)
                .trim()
                .is_empty()
            {
                errors.push(SpecValidationError {
                    path: path.clone(),
                    code: SPEC_VALIDATION_CODE_MISSING_REQUIRED_FIELD.to_string(),
                    message: format!(
                        "form field \"{}\" is required on {} but empty",
                        ff.name, form_name
                    ),
                    line: None,
                });
            }
        }
    }

    // 3. Lists (container kind + @Min count on populated lists).
    for path in doc.list_paths() {
        let res = match refl.resolve(&path) {
            None => {
                errors.push(dangling(&path));
                continue;
            }
            Some(r) => r,
        };
        let field = match &res.field {
            Some(f) if res.kind == SPEC_NODE_KIND_LIST => f.clone(),
            _ => {
                errors.push(SpecValidationError {
                    path: path.clone(),
                    code: SPEC_VALIDATION_CODE_KIND_MISMATCH.to_string(),
                    message: format!("expected a list but path resolves to {}", res.kind),
                    line: None,
                });
                continue;
            }
        };
        if let Some(min) = field.min {
            let count = doc.list_item_count(&path) as i64;
            if count < min {
                errors.push(SpecValidationError {
                    path: path.clone(),
                    code: SPEC_VALIDATION_CODE_MIN_ITEMS.to_string(),
                    message: format!("list holds {} item(s) but requires at least {}", count, min),
                    line: None,
                });
            }
        }
    }

    // 4. @OneOf/@Case closed choice (csmb6).
    //
    // The static tier checks the group is well formed; only here can we see which
    // case a document actually chose and whether the subsections it populated are
    // the ones that choice selects.
    errors.extend(validate_one_of_instances(&refl, doc));

    // 5. Cross-registry references (csrb3).
    //
    // A reference form field holds an id that must already be declared by some
    // entry of a target registry. The static tier has checked the `refersTo`
    // targets are resolvable; only here can we see whether the id a document
    // actually wrote is one the document also declares.
    errors.extend(validate_reference_instances(&refl, doc));

    // 6. Stated counts (instance tier, vsctsa43).
    //
    // A form field declaring `countOf` states how many entries the document
    // holds; only the instance tier can count them.
    errors.extend(validate_count_instances(&refl, doc));
    // 7. Derived values (instance tier, uamtc10).
    errors.extend(validate_derived_values(&refl, doc));

    // 8. Generation units (SOM §11.2 `units`, instance-tier phase 8): the ids a
    // section names must be declared, a section carrying units must route
    // something, and the register itself must be well-formed.
    errors.extend(validate_generation_units(&refl, doc));

    // 9 and 10. The link checks of one document (`tom_specs_model_rules.md`
    // §9.7): phase 9 the derivations (`@DerivedFrom`, in dependency order),
    // phase 10 the links read against them (summaries, extracted links,
    // inverse ends, `@SameAs` copies). Phase 10 reads the values phase 9
    // derives and a pending value is listed once for both, so the two report
    // together, as `validate_links` returns them: sorted by path, then by code.
    errors.extend(crate::spec_links_validator::validate_links(model, doc));

    // 11. Embedded members (SOM §11.3 rule 7): each filled embedded content
    // leaf, in path order, parsed and checked against its schema as DocSpecs
    // checks it.
    errors.extend(validate_embedded(model, &refl, stored, schemas));

    // 12. Section ids named in prose (`danglingProseReference`): a `[ID]` or a
    // bare id of a registry the document reaches that names no section of it.
    errors.extend(validate_prose_references(&refl, doc));

    // 13. The shape of a use case: its step numbers, its extensions' labels,
    // branch and resume steps (`useCaseStepNumbering`, `extensionLabelMismatch`,
    // `extensionTargetForeign`, `resumeStepMissing`).
    errors.extend(validate_use_cases(&refl, doc));

    // Last: review annotations (SOM §11.9.5): malformed, misplaced or duplicated
    // comment blocks, question blocks and inline marks. Findings, never parse
    // rejections — the rest of the document still validates.
    errors.extend(crate::spec_review_annotations::validate_review_annotations(
        stored,
    ));

    // And the heading change ids (SOM §11.2 `changes`, SOM §11.9.5
    // `changesMalformed`), in path order.
    errors.extend(validate_changes(stored));

    errors
}

/// Whether a value of `doc` (content, form field or headline) holds a release
/// change mark.
fn holds_release_change_marks(doc: &SpecDocument) -> bool {
    use crate::spec_review_annotations::has_release_change_marks;
    doc.content_paths()
        .iter()
        .any(|p| has_release_change_marks(&doc.content_or(p)))
        || doc.form_paths().iter().any(|p| {
            doc.form_field_names(p)
                .iter()
                .any(|f| has_release_change_marks(&doc.form_field_or(p, f)))
        })
        || doc
            .headline_paths()
            .iter()
            .any(|p| has_release_change_marks(&doc.headline_or(p)))
}

/// One `changesMalformed` per section whose heading change ids are not a list
/// of distinct change items, naming the first problem.
fn validate_changes(doc: &SpecDocument) -> Vec<SpecValidationError> {
    let mut out = Vec::new();
    for path in doc.changes_paths() {
        let items = doc.changes(&path).unwrap_or_default();
        let problem = crate::spec_change_items::changes_problem(&items);
        if !problem.is_empty() {
            out.push(SpecValidationError {
                message: format!(
                    "heading change ids \"{}\": {}",
                    crate::spec_document::join_changes(&items),
                    problem
                ),
                path,
                code: SPEC_VALIDATION_CODE_CHANGES_MALFORMED.to_string(),
                line: None,
            });
        }
    }
    out
}

/// Phase 11: the findings of every filled embedded content leaf of `doc`.
fn validate_embedded(
    model: &SpecModel,
    refl: &SpecReflection,
    doc: &SpecDocument,
    schemas: Option<&crate::spec_json_schema::SpecSchemaResolver>,
) -> Vec<SpecValidationError> {
    use crate::spec_embedded_api::{
        check_embedded_stored, spec_embedded_content_of_field, spec_embedded_section_id,
    };
    let mut out = Vec::new();
    let default_resolver;
    let schemas = match schemas {
        Some(s) => s,
        None => {
            default_resolver = crate::spec_json_schema::SpecSchemaResolver::default();
            &default_resolver
        }
    };
    for path in doc.content_paths() {
        let Some(res) = refl.resolve(&path) else {
            continue;
        };
        if res.kind != SPEC_NODE_KIND_CONTENT {
            continue;
        }
        let Some(def) = spec_embedded_content_of_field(res.field.as_ref()) else {
            continue;
        };
        for f in check_embedded_stored(
            &doc.content_or(&path),
            &def,
            schemas,
            &spec_embedded_section_id(model, doc, &path),
        ) {
            out.push(SpecValidationError {
                path: path.clone(),
                code: f.code.to_string(),
                message: f.message,
                line: f.line,
            });
        }
    }
    out
}

/// The constant part of a qualified `EnumType.constant` `@Case` token (or the
/// whole string when it is not qualified).
fn case_constant(token: &str) -> String {
    match token.find('.') {
        Some(dot) => token[dot + 1..].to_string(),
        None => token.to_string(),
    }
}

/// Every section-instance path present in `doc`: each stored value path plus all
/// of its ancestor prefixes (a container's own discriminator form lives at
/// `<container>/content`, so the container path is always a prefix of a
/// populated path), sorted.
fn document_section_paths(doc: &SpecDocument) -> BTreeSet<String> {
    let mut paths: BTreeSet<String> = BTreeSet::new();
    for group in [
        doc.content_paths(),
        doc.form_paths(),
        doc.list_paths(),
        doc.headline_paths(),
    ] {
        for full in group {
            let mut buf = String::new();
            for (i, seg) in full.split('/').enumerate() {
                if i > 0 {
                    buf.push('/');
                }
                buf.push_str(seg);
                paths.insert(buf.clone());
            }
        }
    }
    paths
}

/// Instance-tier `@OneOf`/`@Case` check (csmb6): for every `@OneOf` container
/// instance present in `doc`, verifies the populated case subsections match the
/// chosen discriminator value.
fn validate_one_of_instances(
    refl: &SpecReflection,
    doc: &SpecDocument,
) -> Vec<SpecValidationError> {
    let mut errors = Vec::new();

    for path in document_section_paths(doc) {
        let cls: SpecClass = match refl.resolve(&path).and_then(|r| r.target_class) {
            Some(c) => c,
            None => continue,
        };
        let discriminator = match cls
            .annotation("OneOf")
            .and_then(|a| a.argument("discriminator"))
        {
            Some(v) => match v.as_str() {
                Some(s) if !s.is_empty() => s.to_string(),
                _ => continue,
            },
            None => continue,
        };

        // Read the chosen discriminator value from the container's own @Form.
        let form_holder: &SpecField = match cls.fields.iter().find(|f| {
            f.kind == SPEC_FIELD_KIND_FORM
                && f.form_fields.iter().any(|ff| ff.name == discriminator)
        }) {
            Some(f) => f,
            None => continue, // static tier flagged the mismatch
        };
        // The discriminator is an enum: under review it reads as its old
        // value.
        let chosen = som_typed_reading(&doc.form_field_or(
            &format!("{}/{}", path, refl.field_segment(form_holder)),
            &discriminator,
        ));
        if chosen.is_empty() {
            continue; // no case chosen yet
        }

        // Inspect each case-bound subsection: present + not-selected → mismatch.
        let mut present_for_chosen: Vec<String> = Vec::new();
        for f in &cls.fields {
            let cases: BTreeSet<String> = f
                .annotations
                .iter()
                .filter(|a| a.name == "Case")
                .filter_map(|a| a.argument("value").and_then(|v| v.as_str()))
                .map(case_constant)
                .collect();
            if cases.is_empty() {
                continue; // common subsection — always allowed
            }
            let child_path = format!("{}/{}", path, refl.field_segment(f));
            if !doc.has_values_under(&child_path) {
                continue;
            }
            if cases.contains(&chosen) {
                present_for_chosen.push(f.name.clone());
                continue;
            }
            errors.push(SpecValidationError {
                path: child_path,
                code: SPEC_VALIDATION_CODE_ONE_OF_CASE_MISMATCH.to_string(),
                message: format!(
                    "subsection \"{}\" is present but the chosen {}=\"{}\" does not select it \
                     (cases: {})",
                    f.name,
                    discriminator,
                    chosen,
                    cases.iter().cloned().collect::<Vec<_>>().join(", ")
                ),
                line: None,
            });
        }
        if present_for_chosen.len() > 1 {
            present_for_chosen.sort();
            errors.push(SpecValidationError {
                path: path.clone(),
                code: SPEC_VALIDATION_CODE_ONE_OF_CASE_MISMATCH.to_string(),
                message: format!(
                    "chosen {}=\"{}\" selects more than one populated subsection ({}) — at most \
                     one case subsection may be present",
                    discriminator,
                    chosen,
                    present_for_chosen.join(", ")
                ),
                line: None,
            });
        }
    }

    errors
}

/// One resolved form section: its path, the class it sits on, and its field.
struct FormInstance {
    path: String,
    cls: SpecClass,
    field: SpecField,
}

/// Instance-tier cross-registry reference check (csrb3): every id written into a
/// `refersTo` form field must be declared by some entry of one of its target
/// registries *in this document*.
///
/// The pass is two sweeps over the document's form sections, so it costs one
/// extra walk rather than a resolve per reference:
///
///  1. **Declare.** Every form instance whose class carries `@SectionId(X)` and
///     declares form field `f` contributes its value of `f` to the registry key
///     `X.f`. Every item of a list whose element class carries `@SectionId(X)`
///     additionally contributes its *effective* section id — stored, else
///     positional, see [`effective_list_item_section_id`] — to the reserved key
///     `X.@sectionId`. That second half is what makes a registry keeping its id
///     nowhere but the section id (a functional requirement) referenceable at
///     all.
///  2. **Resolve.** Every form instance holding a `refersTo` field checks its
///     value against those sets. A value naming several ids writes them
///     comma-separated, so each segment resolves independently.
///
/// A value is valid when it resolves in **any** listed registry: some fields
/// legitimately accept an id from more than one. An empty value is not a dangling
/// reference — it means "not filled in yet".
///
/// **Cross-document references (csre2).** A reference whose target registry the
/// document's own root cannot reach is skipped rather than reported. Such a
/// reference is a *cross-document* one and the registry it names is absent from
/// the document by construction, not undeclared; see [`registry_scope`].
fn validate_reference_instances(
    refl: &SpecReflection,
    doc: &SpecDocument,
) -> Vec<SpecValidationError> {
    let mut errors = Vec::new();
    let scope = registry_scope(refl, doc);

    // Resolve every form path once; both sweeps read the same resolutions.
    //
    // A form resolution names the form *field*, not a class — the section id a
    // registry key is written against belongs to the class the form sits on, so
    // the owner is resolved from the parent path.
    let forms = resolved_forms(refl, doc);

    // 1. Declare.
    let SpecReferenceDeclarations {
        declared,
        headlines,
    } = reference_declarations(refl, doc, &forms);

    // The aliases of a field's `@sectionId` registries (rule 8): computed over
    // the union of its targets, so a name two of them carry names neither.
    let mut alias_cache: BTreeMap<String, BTreeMap<String, String>> = BTreeMap::new();

    // 2. Resolve.
    for form in &forms {
        for ff in &form.field.form_fields {
            if ff.refers_to.is_empty() {
                continue;
            }
            let value = typed_value(doc.form_field_or(&form.path, &ff.name), ff)
                .trim()
                .to_string();
            if value.is_empty() {
                continue;
            }

            // One id, unless the field says it holds several. Decidable
            // without the registries, so it is checked before the scope test.
            if !ff.multiple {
                let ids: Vec<&str> = value
                    .split(',')
                    .map(|s| s.trim())
                    .filter(|s| !s.is_empty())
                    .collect();
                if ids.len() > 1 {
                    errors.push(SpecValidationError {
                        path: form.path.clone(),
                        code: SPEC_VALIDATION_CODE_MULTIPLE_REFERENCES.to_string(),
                        message: format!(
                            "form field \"{}\" holds {} references ({}) but takes one",
                            ff.name,
                            ids.len(),
                            ids.join(", ")
                        ),
                        line: None,
                    });
                }
            }

            // Every target must be in scope, not merely one of them: a
            // disjunction says the id may come from any of the listed registries,
            // so one absent registry is enough to make "no registry declares it"
            // unsound.
            if !ff
                .refers_to
                .iter()
                .all(|t| scope.contains(registry_section_id(t)))
            {
                continue;
            }

            for segment in value.split(',') {
                let id = segment.trim();
                if id.is_empty() {
                    continue;
                }
                let resolves = ff
                    .refers_to
                    .iter()
                    .any(|t| declared.get(t).is_some_and(|ids| ids.contains(id)))
                    || alias_cache
                        .entry(ff.refers_to.join(","))
                        .or_insert_with(|| {
                            let mut union = BTreeMap::new();
                            for t in &ff.refers_to {
                                if let Some(h) = headlines.get(t) {
                                    union.extend(h.iter().map(|(k, v)| (k.clone(), v.clone())));
                                }
                            }
                            spec_reference_aliases(&union)
                        })
                        .contains_key(id);
                if resolves {
                    continue;
                }
                errors.push(SpecValidationError {
                    path: form.path.clone(),
                    code: SPEC_VALIDATION_CODE_DANGLING_REFERENCE.to_string(),
                    message: format!(
                        "form field \"{}\" references \"{}\", which no entry of {} {} declares",
                        ff.name,
                        id,
                        if ff.refers_to.len() == 1 {
                            "registry"
                        } else {
                            "registries"
                        },
                        ff.refers_to.join(", ")
                    ),
                    line: None,
                });
            }
        }
    }

    errors
}

/// Instance-tier stated-count check (vsctsa43): every non-empty value of a
/// `countOf` form field must be a whole number equal to the number of entries
/// the document holds.
///
/// An **entry** is a list item whose element class carries `@SectionId(X)`. A
/// target `X` counts every such entry; `X.f=v` counts only the entries one of
/// whose own forms — a form member of the entry, at `<item>/<member>` — holds
/// `v` in form field `f`. The count is the sum over the targets. As with the
/// reference check, a target whose section id the document's root cannot reach
/// makes the field undecidable here, so it is skipped rather than reported, and
/// an empty value is completeness, not a count.
fn validate_count_instances(refl: &SpecReflection, doc: &SpecDocument) -> Vec<SpecValidationError> {
    let forms = resolved_forms(refl, doc);
    if !forms
        .iter()
        .any(|f| f.field.form_fields.iter().any(|ff| !ff.count_of.is_empty()))
    {
        return Vec::new();
    }
    let scope = registry_scope(refl, doc);

    // Every entry, by its class's section id, with the form values its own form
    // members hold.
    let mut entries_by_id: BTreeMap<String, Vec<String>> = BTreeMap::new();
    let mut list_paths = doc.list_paths();
    list_paths.sort();
    for list_path in list_paths {
        for item in doc.list_items(&list_path) {
            let id = match refl.resolve(&item).and_then(|r| r.target_class) {
                Some(c) if !c.section_id.is_empty() => c.section_id,
                _ => continue,
            };
            entries_by_id.entry(id).or_default().push(item);
        }
    }
    let mut values_by_item: BTreeMap<String, BTreeMap<String, BTreeSet<String>>> = BTreeMap::new();
    for path in doc.form_paths() {
        let slash = match path.rfind('/') {
            Some(s) if s > 0 => s,
            _ => continue,
        };
        let owner = &path[..slash];
        let field = match refl.resolve(&path).and_then(|r| r.field) {
            Some(f) => f,
            None => continue,
        };
        for ff in &field.form_fields {
            let v = typed_value(doc.form_field_or(&path, &ff.name), ff)
                .trim()
                .to_string();
            if v.is_empty() {
                continue;
            }
            values_by_item
                .entry(owner.to_string())
                .or_default()
                .entry(ff.name.clone())
                .or_default()
                .insert(v);
        }
    }

    // A target written `./…` counts only the entries beneath `owner`, the
    // section holding the form; any other target counts the whole document.
    // `X.f=a|b` counts the entries whose `f` holds one of the alternatives.
    let count_target = |target: &SpecPlaceFilter, owner: &str| -> usize {
        count_filter_entries(target, owner, &entries_by_id, &values_by_item)
    };

    let mut errors = Vec::new();
    for form in &forms {
        for ff in &form.field.form_fields {
            if ff.count_of.is_empty() {
                continue;
            }
            let stated = typed_value(doc.form_field_or(&form.path, &ff.name), ff)
                .trim()
                .to_string();
            if stated.is_empty() {
                continue;
            }
            // A target that is no filter, or whose entries the root cannot
            // reach, makes the count undecidable here: skipped, never
            // reported.
            let filters = match count_filters(&ff.count_of, &scope) {
                Some(f) => f,
                None => continue,
            };
            let owner = &form.path[..form.path.rfind('/').unwrap_or(0)];
            let counted: usize = filters.iter().map(|t| count_target(t, owner)).sum();
            let targets = ff.count_of.join(" + ");
            if !stated.bytes().all(|b| b.is_ascii_digit()) {
                errors.push(SpecValidationError {
                    path: form.path.clone(),
                    code: SPEC_VALIDATION_CODE_COUNT_MISMATCH.to_string(),
                    message: format!(
                        "form field \"{}\" states \"{}\", which is not a whole number — it counts {}, of which the document holds {}",
                        ff.name, stated, targets, counted
                    ),
                    line: None,
                });
            } else if stated.trim_start_matches('0') != counted.to_string().trim_start_matches('0')
            {
                errors.push(SpecValidationError {
                    path: form.path.clone(),
                    code: SPEC_VALIDATION_CODE_COUNT_MISMATCH.to_string(),
                    message: format!(
                        "form field \"{}\" states {}, but the document holds {} (counting {})",
                        ff.name, stated, counted, targets
                    ),
                    line: None,
                });
            }
        }
    }
    errors
}

/// Every `countOf` target read as a [`SpecPlaceFilter`] (`../…` included,
/// [`SpecPlaceFilter::try_parse_count`]); `None` when one is no
/// filter or names entries the document's root cannot reach (`scope`), which
/// makes the count undecidable.
fn count_filters(count_of: &[String], scope: &BTreeSet<String>) -> Option<Vec<SpecPlaceFilter>> {
    count_of
        .iter()
        .map(|t| {
            SpecPlaceFilter::try_parse_count(t)
                .filter(|f| scope.contains(registry_section_id(&f.section_id)))
        })
        .collect()
}

/// The entries one `countOf` filter selects beneath `owner` (a `./` filter),
/// beneath its parent (a `../` filter) or in the whole document.
fn count_filter_entries(
    target: &SpecPlaceFilter,
    owner: &str,
    entries_by_id: &BTreeMap<String, Vec<String>>,
    values_by_item: &BTreeMap<String, BTreeMap<String, BTreeSet<String>>>,
) -> usize {
    let prefix = target.within(owner).map(|w| format!("{}/", w));
    entries_by_id.get(&target.section_id).map_or(0, |items| {
        items
            .iter()
            .filter(|item| {
                prefix
                    .as_ref()
                    .map_or(true, |p| item.starts_with(p.as_str()))
            })
            .filter(|item| {
                if target.field.is_empty() {
                    return true;
                }
                let stored: Vec<&String> = values_by_item
                    .get(item.as_str())
                    .and_then(|m| m.get(&target.field))
                    .map(|vs| vs.iter().collect())
                    .unwrap_or_default();
                target.matches(&stored)
            })
            .count()
    })
}

/// A form field's value as the instance tier reads it: a typed value (an
/// enum, `int`, `double`, `num`, `bool`) or a reference (`refersTo`) holding
/// inline marks reads as its old value (SOM §11.9.3); any other value as
/// stored.
fn typed_value(raw: String, spec: &FormFieldSpec) -> String {
    if som_is_typed_field(&spec.type_, &spec.enum_values) || !spec.refers_to.is_empty() {
        return som_typed_reading(&raw);
    }
    raw
}

/// Instance-tier derived-value check (uamtc10): a `productOf` field must hold
/// the product of its operands, and a `rankOf` field must rank the instances of
/// its form by their score, highest first.
///
/// **Operands.** A plain operand is a field of the same form; `F.x` is field `x`
/// of the form `F` beside it, at `<owner>/F` where `<owner>` is the section
/// holding this form. A numeric operand contributes its number, an enum operand
/// its 1-based position among the enum's values. When the value or any operand
/// is empty — or an operand is unreadable, which other checks report — the
/// product is undecidable and is skipped; a stated value that is no number at
/// all is still reported.
///
/// **Precision.** The stated number is held to the precision it is written in:
/// `2.8` matches 0.7 × 4.0, and `15` matches 3 × 5, but `2.9` does not.
///
/// **Ranks.** Over every instance of the same form whose rank and score are
/// both filled, the ranks must be the whole numbers 1 to n, each once, and an
/// instance may not rank below one that scores lower. Equal scores take their
/// ranks in any order. Each offending instance is reported once.
fn validate_derived_values(refl: &SpecReflection, doc: &SpecDocument) -> Vec<SpecValidationError> {
    let forms = resolved_forms(refl, doc);
    if !forms.iter().any(|f| {
        f.field
            .form_fields
            .iter()
            .any(|ff| !ff.product_of.is_empty() || ff.rank_of.is_some())
    }) {
        return Vec::new();
    }

    // The number a filled form field contributes, or `None` when it is empty or
    // unreadable.
    let number_of = |form_path: &str, spec: &FormFieldSpec| -> Option<f64> {
        let v = typed_value(doc.form_field_or(form_path, &spec.name), spec)
            .trim()
            .to_string();
        if v.is_empty() {
            return None;
        }
        if !spec.enum_values.is_empty() {
            return spec
                .enum_values
                .iter()
                .position(|e| *e == v)
                .map(|i| (i + 1) as f64);
        }
        if !is_decimal_number(&v) {
            return None;
        }
        v.parse::<f64>().ok()
    };

    // The spec of field `name` on the form at `path`, or `None`.
    let spec_at = |path: &str, name: &str| -> Option<FormFieldSpec> {
        let res = refl.resolve(path)?;
        if res.kind != SPEC_NODE_KIND_FORM {
            return None;
        }
        res.field?
            .form_fields
            .into_iter()
            .find(|ff| ff.name == name)
    };

    struct Ranked {
        path: String,
        name: String,
        stated: String,
        score: f64,
    }
    let mut ranked: Vec<(String, Vec<Ranked>)> = Vec::new();

    let mut errors = Vec::new();
    for form in &forms {
        let owner = &form.path[..form.path.rfind('/').unwrap_or(0)];
        for ff in &form.field.form_fields {
            if !ff.product_of.is_empty() {
                let stated = typed_value(doc.form_field_or(&form.path, &ff.name), ff)
                    .trim()
                    .to_string();
                if !stated.is_empty() {
                    let mut product: Option<f64> = Some(1.0);
                    for operand in &ff.product_of {
                        let (path, name) = match operand.find('.') {
                            Some(dot) => (
                                format!("{}/{}", owner, &operand[..dot]),
                                &operand[dot + 1..],
                            ),
                            None => (form.path.clone(), operand.as_str()),
                        };
                        let n = spec_at(&path, name).and_then(|spec| number_of(&path, &spec));
                        match n {
                            Some(n) => product = product.map(|p| p * n),
                            None => {
                                product = None;
                                break;
                            }
                        }
                    }
                    let operands = ff.product_of.join(" × ");
                    if !is_decimal_number(&stated) {
                        errors.push(SpecValidationError {
                            path: form.path.clone(),
                            code: SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH.to_string(),
                            message: format!(
                                "form field \"{}\" states \"{}\", which is not a number — it is the product {}",
                                ff.name, stated, operands
                            ),
                            line: None,
                        });
                    } else if let Some(product) = product {
                        let decimals = stated.find('.').map_or(0, |dot| stated.len() - dot - 1);
                        let tolerance = 0.5 * pow10(-(decimals as i32)) + 1e-9;
                        let value: f64 = stated.parse().unwrap_or(f64::NAN);
                        if !((value - product).abs() <= tolerance) {
                            errors.push(SpecValidationError {
                                path: form.path.clone(),
                                code: SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH.to_string(),
                                message: format!(
                                    "form field \"{}\" states {}, but {} gives {}",
                                    ff.name,
                                    stated,
                                    operands,
                                    format_number(product)
                                ),
                                line: None,
                            });
                        }
                    }
                }
            }
            if let Some(by) = &ff.rank_of {
                let stated = typed_value(doc.form_field_or(&form.path, &ff.name), ff)
                    .trim()
                    .to_string();
                let score = spec_at(&form.path, by).and_then(|spec| number_of(&form.path, &spec));
                if let (false, Some(score)) = (stated.is_empty(), score) {
                    let key = format!("{}#{}#{}", form.cls.name, form.field.name, ff.name);
                    let entry = Ranked {
                        path: form.path.clone(),
                        name: ff.name.clone(),
                        stated,
                        score,
                    };
                    match ranked.iter_mut().find(|(k, _)| *k == key) {
                        Some((_, group)) => group.push(entry),
                        None => ranked.push((key, vec![entry])),
                    }
                }
            }
        }
    }

    for (_, group) in &ranked {
        let n = group.len();
        let mut rank_of: BTreeMap<&str, usize> = BTreeMap::new();
        let mut seen: BTreeMap<usize, usize> = BTreeMap::new();
        for e in group {
            if e.stated.is_empty() || !e.stated.bytes().all(|b| b.is_ascii_digit()) {
                continue;
            }
            // Too large for a usize: out of range either way.
            let r = e.stated.parse::<usize>().unwrap_or(n + 1);
            rank_of.insert(e.path.as_str(), r);
            *seen.entry(r).or_insert(0) += 1;
        }
        for e in group {
            let problem = match rank_of.get(e.path.as_str()) {
                None => Some(format!(
                    "states \"{}\", which is not a whole number",
                    e.stated
                )),
                Some(&r) if r < 1 || r > n || seen[&r] > 1 => Some(format!(
                    "states rank {}, but the {} ranked entries take the ranks 1 to {}, each once",
                    r, n, n
                )),
                Some(&r) => group
                    .iter()
                    .find_map(|o| match rank_of.get(o.path.as_str()) {
                        Some(&ro) if o.score < e.score && ro < r => Some(format!(
                        "ranks {} with score {}, below an entry ranked {} with the lower score {}",
                        r,
                        format_number(e.score),
                        ro,
                        format_number(o.score)
                    )),
                        _ => None,
                    }),
            };
            if let Some(problem) = problem {
                errors.push(SpecValidationError {
                    path: e.path.clone(),
                    code: SPEC_VALIDATION_CODE_DERIVED_VALUE_MISMATCH.to_string(),
                    message: format!("form field \"{}\" {}", e.name, problem),
                    line: None,
                });
            }
        }
    }
    // Like every phase's group, the findings are ordered by path; the sort is
    // stable, so a path's own findings keep the order they were found in.
    errors.sort_by(|a, b| a.path.cmp(&b.path));
    errors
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
/// `unitAreaMalformed`, `unitEmitterUnknown`, then per section carrying
/// `units` one `unknownUnit` per undeclared id (in the order written) and `unitsUnrouted`. The group is
/// sorted by path, stably, like every phase's.
fn validate_generation_units(
    refl: &SpecReflection,
    doc: &SpecDocument,
) -> Vec<SpecValidationError> {
    let mut errors: Vec<SpecValidationError> = Vec::new();
    let mut declared: BTreeSet<String> = BTreeSet::new();
    for list_path in doc.list_paths() {
        for item in doc.list_items(&list_path) {
            let cls = match refl.resolve(&item).and_then(|r| r.target_class) {
                Some(c) => c,
                None => continue,
            };
            if cls.no_artifact().map(|n| n.reason) != Some("generation".to_string()) {
                continue;
            }

            if let Some(unit_form) = form_declaring(&cls, "unitId") {
                let form_path = spec_path_join(&item, &refl.field_segment(unit_form));
                let value = |f: &str| {
                    doc.form_field(&form_path, f)
                        .map(|v| v.trim().to_string())
                        .unwrap_or_default()
                };
                if !doc.form_field_names(&form_path).is_empty() {
                    let id = value("unitId");
                    if !id.is_empty() && !declared.insert(id.clone()) {
                        errors.push(SpecValidationError {
                            path: item.clone(),
                            code: SPEC_VALIDATION_CODE_DUPLICATE_UNIT_ID.to_string(),
                            message: format!("generation unit \"{}\" is declared twice", id),
                            line: None,
                        });
                    }
                    if value("deploymentTarget").is_empty() && value("component").is_empty() {
                        errors.push(SpecValidationError {
                            path: item.clone(),
                            code: SPEC_VALIDATION_CODE_UNIT_BUILDS_NOTHING.to_string(),
                            message: format!(
                                "generation unit \"{}\" builds neither a deploymentTarget nor a component",
                                id
                            ),
                            line: None,
                        });
                    }
                }
            }

            if let Some(area_form) = form_declaring(&cls, "area") {
                let form_path = spec_path_join(&item, &refl.field_segment(area_form));
                let area = doc
                    .form_field(&form_path, "area")
                    .map(|v| v.trim().to_string())
                    .unwrap_or_default();
                if !area.is_empty() && !is_unit_area_code(&area) {
                    errors.push(SpecValidationError {
                        path: item.clone(),
                        code: SPEC_VALIDATION_CODE_UNIT_AREA_MALFORMED.to_string(),
                        message: format!("mapping area \"{}\" is not an area code (CE-…)", area),
                        line: None,
                    });
                }
            }

            if let Some(emitter_form) = form_declaring(&cls, "emitter") {
                let form_path = spec_path_join(&item, &refl.field_segment(emitter_form));
                let emitter = doc
                    .form_field(&form_path, "emitter")
                    .map(|v| v.trim().to_string())
                    .unwrap_or_default();
                if !emitter.is_empty() && !SPEC_STANDARD_EMITTERS.contains(&emitter.as_str()) {
                    errors.push(SpecValidationError {
                        path: item.clone(),
                        code: SPEC_VALIDATION_CODE_UNIT_EMITTER_UNKNOWN.to_string(),
                        message: format!(
                            "emitter \"{}\" is no standard emitter ({})",
                            emitter,
                            SPEC_STANDARD_EMITTERS.join(", ")
                        ),
                        line: None,
                    });
                }
            }
        }
    }

    for path in doc.units_paths() {
        for id in split_units(doc.units(&path).map(|s| s.as_str())) {
            if !declared.contains(&id) {
                errors.push(SpecValidationError {
                    path: path.clone(),
                    code: SPEC_VALIDATION_CODE_UNKNOWN_UNIT.to_string(),
                    message: format!("units names \"{}\", which no generation unit declares", id),
                    line: None,
                });
            }
        }
        if let Some(res) = refl.resolve(&path) {
            if !routes_to_code_specs(refl, &res) {
                errors.push(SpecValidationError {
                    path: path.clone(),
                    code: SPEC_VALIDATION_CODE_UNITS_UNROUTED.to_string(),
                    message: "units is set on a section that routes nothing to CodeSpecs"
                        .to_string(),
                    line: None,
                });
            }
        }
    }

    // Like every phase's group, the findings are ordered by path; the sort is
    // stable, so a path's own findings keep the order they were found in.
    errors.sort_by(|a, b| a.path.cmp(&b.path));
    errors
}

/// A stored comma-joined `units` value (SOM §11.2) as its unit ids: split at
/// the commas, each trimmed, empty pieces dropped; `None` reads as none.
pub(crate) fn split_units(units: Option<&str>) -> Vec<String> {
    match units {
        None => Vec::new(),
        Some(u) => u
            .split(',')
            .map(str::trim)
            .filter(|p| !p.is_empty())
            .map(str::to_string)
            .collect(),
    }
}

/// `^CE-[A-Z]+$` — `CE-` followed by one or more capital letters, the
/// area-code shape.
fn is_unit_area_code(s: &str) -> bool {
    match s.strip_prefix("CE-") {
        Some(rest) => !rest.is_empty() && rest.bytes().all(|b| b.is_ascii_uppercase()),
        None => false,
    }
}

/// The form field of `cls` that declares a form field named `name`, or `None`.
pub(crate) fn form_declaring<'c>(cls: &'c SpecClass, name: &str) -> Option<&'c SpecField> {
    cls.fields
        .iter()
        .find(|f| f.kind == SPEC_FIELD_KIND_FORM && f.form_fields.iter().any(|ff| ff.name == name))
}

/// Whether the section `res` resolves to routes anything to CodeSpecs — the
/// `unitsUnrouted` test.
///
/// A class *routes* when it carries `@CodeSpecKind` or declares a field that
/// carries one (a field-level override routes that field's values). A class
/// node (root, section, complex, complex list item) routes when any class
/// reachable from its class ([`SpecReflection::reachable_class_names`], itself
/// included) routes. Any other node (a content, scalar or enum leaf, a form, a
/// list, a scalar list item) routes when its field carries `@CodeSpecKind`,
/// when the class declaring it — the class at the parent path — carries one,
/// or when it is a list of complex items some class reachable from whose
/// element class routes.
fn routes_to_code_specs(refl: &SpecReflection, res: &SpecResolution) -> bool {
    let routes = |name: &str| {
        refl.class_named(name).is_some_and(|cls| {
            cls.code_spec_kind().is_some()
                || cls.fields.iter().any(|f| f.code_spec_kind().is_some())
        })
    };
    let reach_routes = |type_name: &str| {
        refl.reachable_class_names(type_name)
            .iter()
            .any(|n| routes(n))
    };

    if let Some(target) = &res.target_class {
        return reach_routes(&target.name);
    }
    let field = match &res.field {
        Some(f) => f,
        None => return false,
    };
    if field.code_spec_kind().is_some() {
        return true;
    }
    let owner = match res.path.rfind('/') {
        Some(slash) if slash > 0 => refl
            .resolve(&res.path[..slash])
            .and_then(|r| r.target_class),
        _ => None,
    };
    if owner.is_some_and(|o| o.code_spec_kind().is_some()) {
        return true;
    }
    field.kind == SPEC_FIELD_KIND_LIST
        && field.element_is_complex
        && !field.element_type.is_empty()
        && reach_routes(&field.element_type)
}

/// Whether `s` matches the reference's `^-?[0-9]+(\.[0-9]+)?$`.
fn is_decimal_number(s: &str) -> bool {
    let s = s.strip_prefix('-').unwrap_or(s);
    let digits = |p: &str| !p.is_empty() && p.bytes().all(|b| b.is_ascii_digit());
    match s.split_once('.') {
        Some((int_part, frac)) => digits(int_part) && digits(frac),
        None => digits(s),
    }
}

/// 10^`exponent` by repeated multiplication, as the reference computes it.
fn pow10(exponent: i32) -> f64 {
    let mut v = 1.0;
    for _ in 0..exponent.unsigned_abs() {
        v *= 10.0;
    }
    if exponent < 0 {
        1.0 / v
    } else {
        v
    }
}

/// A whole number without a fraction, any other number in its shortest form.
fn format_number(v: f64) -> String {
    if v == v.round() && v.abs() < 1e15 {
        format!("{}", v as i64)
    } else {
        format!("{}", v)
    }
}

/// Every form instance in `doc` with its field and the class it sits on, in
/// path order — the shape both the reference and the count check sweep.
fn resolved_forms(refl: &SpecReflection, doc: &SpecDocument) -> Vec<FormInstance> {
    let mut form_paths = doc.form_paths();
    form_paths.sort();
    let mut forms: Vec<FormInstance> = Vec::new();
    for path in form_paths {
        let res = match refl.resolve(&path) {
            Some(r) => r,
            None => continue,
        };
        if res.kind != SPEC_NODE_KIND_FORM {
            continue;
        }
        let field = match res.field {
            Some(f) => f,
            None => continue,
        };
        let slash = match path.rfind('/') {
            Some(s) if s > 0 => s,
            _ => continue,
        };
        let cls = match refl.resolve(&path[..slash]).and_then(|r| r.target_class) {
            Some(c) => c,
            None => continue,
        };
        forms.push(FormInstance { path, cls, field });
    }
    forms
}

/// What `doc` declares for the reference check: per registry key
/// (`<SECTIONID>.<formField>` or `<SECTIONID>.@sectionId`) the ids its entries
/// carry, and per `@sectionId` key the headline of each entry (the source of
/// the references by name, rule 8). The instance tier resolves a document's
/// references against its own; the document-set check against those of every
/// document of the set.
pub(crate) struct SpecReferenceDeclarations {
    /// Registry key → the ids declared under it.
    pub declared: BTreeMap<String, BTreeSet<String>>,
    /// `@sectionId` registry key → entry id → headline.
    pub headlines: BTreeMap<String, BTreeMap<String, String>>,
}

/// The reference declarations of `doc` ([`SpecReferenceDeclarations`]).
pub(crate) fn spec_reference_declarations(
    refl: &SpecReflection,
    doc: &SpecDocument,
) -> SpecReferenceDeclarations {
    reference_declarations(refl, doc, &resolved_forms(refl, doc))
}

fn reference_declarations(
    refl: &SpecReflection,
    doc: &SpecDocument,
    forms: &[FormInstance],
) -> SpecReferenceDeclarations {
    let mut declared: BTreeMap<String, BTreeSet<String>> = BTreeMap::new();
    // The headlines of the entries of each `@sectionId` registry: id → headline.
    let mut headlines: BTreeMap<String, BTreeMap<String, String>> = BTreeMap::new();
    for form in forms {
        if form.cls.section_id.is_empty() {
            continue;
        }
        for ff in &form.field.form_fields {
            let value = typed_value(doc.form_field_or(&form.path, &ff.name), ff)
                .trim()
                .to_string();
            if value.is_empty() {
                continue;
            }
            declared
                .entry(format!("{}.{}", form.cls.section_id, ff.name))
                .or_default()
                .insert(value);
        }
    }

    // 1b. Declare the per-item section ids under the reserved `@sectionId` slot.
    // The key is the *element class's* section id, not the `-LST` container's: a
    // target names the entry, so `FRE.@sectionId` reads as "an id of some
    // functional-requirement entry".
    let mut list_paths = doc.list_paths();
    list_paths.sort();
    for list_path in list_paths {
        let list_field = refl.resolve(&list_path).and_then(|r| r.field);
        let pattern = list_field
            .as_ref()
            .map(|f| f.section_id_pattern.clone())
            .unwrap_or_default();
        let mut stem = list_field
            .as_ref()
            .map(|f| f.name.clone())
            .unwrap_or_default();
        if stem.is_empty() {
            stem = list_path
                .rsplit('/')
                .next()
                .unwrap_or(&list_path)
                .to_string();
        }
        for (i, item_path) in doc.list_items(&list_path).iter().enumerate() {
            let section_id = match refl.resolve(item_path).and_then(|r| r.target_class) {
                Some(c) if !c.section_id.is_empty() => c.section_id,
                _ => continue,
            };
            let stored = doc.item_section_id(item_path).cloned();
            let id = effective_list_item_section_id(stored.as_deref(), &pattern, i + 1, &stem);
            let key = format!("{}.{}", section_id, K_SECTION_ID_SLOT);
            declared.entry(key.clone()).or_default().insert(id.clone());
            let headline = doc.headline(item_path).map(String::as_str).unwrap_or("");
            headlines
                .entry(key)
                .or_default()
                .insert(id, apply_inline_marks_text(headline, false));
        }
    }

    SpecReferenceDeclarations {
        declared,
        headlines,
    }
}

/// One filled reference field of a document: the form's path, its field and
/// its value as the reference check reads it.
pub(crate) struct SpecReferenceValue {
    pub path: String,
    pub field: FormFieldSpec,
    pub value: String,
}

/// Every filled reference (`refersTo`) form field of `doc`, in path order.
pub(crate) fn spec_reference_values(
    refl: &SpecReflection,
    doc: &SpecDocument,
) -> Vec<SpecReferenceValue> {
    let mut out = Vec::new();
    for form in resolved_forms(refl, doc) {
        for ff in &form.field.form_fields {
            if ff.refers_to.is_empty() {
                continue;
            }
            let value = typed_value(doc.form_field_or(&form.path, &ff.name), ff);
            if value.trim().is_empty() {
                continue;
            }
            out.push(SpecReferenceValue {
                path: form.path.clone(),
                field: ff.clone(),
                value,
            });
        }
    }
    out
}

/// The registry section ids in scope for `doc` ([`registry_scope`]): those of
/// every class its roots reach.
pub(crate) fn spec_registry_scope(refl: &SpecReflection, doc: &SpecDocument) -> BTreeSet<String> {
    registry_scope(refl, doc)
}

/// The section id of the registry a `refersTo` target names.
pub(crate) fn spec_registry_section_id(target: &str) -> &str {
    registry_section_id(target)
}

/// The section id part of a registry key written `<SECTIONID>.<slot>`. A key with
/// no dot is malformed — the static tier reports it — and is treated whole here
/// so it simply fails to match any section id.
fn registry_section_id(target: &str) -> &str {
    match target.find('.') {
        Some(dot) if dot > 0 => &target[..dot],
        _ => target,
    }
}

/// The registry section ids that are **in scope** for `doc`: the `@SectionId` of
/// every class reachable from a document root the document actually uses (csre2).
///
/// A `refersTo` target names its registry by section id, and a document can only
/// ever declare entries of registries its own root reaches. Anything outside this
/// set is absent from the document by construction — which is precisely the case
/// the dangling-reference check must not call an error.
///
/// The roots are read off the document rather than passed in: every path begins
/// with its root's segment, so the document already says which root(s) it belongs
/// to. A document spanning several roots contributes the union.
fn registry_scope(refl: &SpecReflection, doc: &SpecDocument) -> BTreeSet<String> {
    let mut ids: BTreeSet<String> = BTreeSet::new();
    for root_type in document_root_types(refl, doc) {
        for name in refl.reachable_class_names(&root_type) {
            if let Some(cls) = refl.class_named(&name) {
                if !cls.section_id.is_empty() {
                    ids.insert(cls.section_id.clone());
                }
            }
        }
    }
    ids
}

/// The root types `doc` uses: the root of every path's first segment.
fn document_root_types(refl: &SpecReflection, doc: &SpecDocument) -> BTreeSet<String> {
    let mut root_types: BTreeSet<String> = BTreeSet::new();
    for group in [
        doc.content_paths(),
        doc.form_paths(),
        doc.list_paths(),
        doc.headline_paths(),
    ] {
        for path in group {
            let segment = match path.find('/') {
                Some(slash) => &path[..slash],
                None => path.as_str(),
            };
            if let Some(root) = refl.root_for_segment(segment) {
                root_types.insert(root.type_.clone());
            }
        }
    }
    root_types
}

/// One derived number [`spec_derived_numbers`] computes: the value the form
/// field `field` of the form at `path` should hold.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecDerivedNumber {
    pub path: String,
    pub field: String,
    pub value: String,
}

/// The value every derived number of `doc` should hold, by the rules the
/// instance tier checks (`countOf`, `productOf`, `rankOf`): one entry per form
/// field whose value is decidable, whether it is filled or not. With
/// `read_proposed`, values holding pending marks are read with the marks
/// accepted (the proposal `deriveFields` writes in a document under review),
/// else with them rejected. `deriveFields` writes these (step 3).
pub fn spec_derived_numbers(
    model: &SpecModel,
    doc: &SpecDocument,
    read_proposed: bool,
) -> Vec<SpecDerivedNumber> {
    let refl = SpecReflection::new(model);
    let forms = resolved_forms(&refl, doc);

    // The trimmed value, `None` when the form holds no such field.
    let read = |path: &str, name: &str| -> Option<String> {
        let raw = doc.form_field(path, name)?;
        if !raw.contains('{') {
            return Some(raw.trim().to_string());
        }
        Some(
            apply_inline_marks_text(raw, read_proposed)
                .trim()
                .to_string(),
        )
    };

    let mut out = Vec::new();

    // countOf.
    let scope = registry_scope(&refl, doc);
    let mut entries_by_id: BTreeMap<String, Vec<String>> = BTreeMap::new();
    let mut list_paths = doc.list_paths();
    list_paths.sort();
    for list_path in list_paths {
        for item in doc.list_items(&list_path) {
            if let Some(c) = refl.resolve(&item).and_then(|r| r.target_class) {
                if !c.section_id.is_empty() {
                    entries_by_id.entry(c.section_id).or_default().push(item);
                }
            }
        }
    }
    let mut values_by_item: BTreeMap<String, BTreeMap<String, BTreeSet<String>>> = BTreeMap::new();
    for path in doc.form_paths() {
        let slash = match path.rfind('/') {
            Some(s) if s > 0 => s,
            _ => continue,
        };
        let field = match refl.resolve(&path).and_then(|r| r.field) {
            Some(f) => f,
            None => continue,
        };
        for ff in &field.form_fields {
            let v = read(&path, &ff.name).unwrap_or_default();
            if v.is_empty() {
                continue;
            }
            values_by_item
                .entry(path[..slash].to_string())
                .or_default()
                .entry(ff.name.clone())
                .or_default()
                .insert(v);
        }
    }
    for form in &forms {
        let owner = &form.path[..form.path.rfind('/').unwrap_or(0)];
        for ff in &form.field.form_fields {
            if ff.count_of.is_empty() {
                continue;
            }
            let targets = match count_filters(&ff.count_of, &scope) {
                Some(t) => t,
                None => continue,
            };
            let counted: usize = targets
                .iter()
                .map(|t| count_filter_entries(t, owner, &entries_by_id, &values_by_item))
                .sum();
            out.push(SpecDerivedNumber {
                path: form.path.clone(),
                field: ff.name.clone(),
                value: counted.to_string(),
            });
        }
    }

    // productOf, then rankOf over the products just derived.
    let mut products: BTreeMap<String, f64> = BTreeMap::new();
    // The fraction digits each product carries: the sum of its operands', so
    // a product of decimals is written exactly (0.7 × 3 = 2.1, never
    // 2.0999999999999996).
    let mut product_digits: BTreeMap<String, usize> = BTreeMap::new();
    let digits_of = |text: &str| -> usize {
        match text.find('.') {
            Some(dot) => text.encode_utf16().count() - text[..dot].encode_utf16().count() - 1,
            None => 0,
        }
    };
    // The fraction digits of the operand `spec` at `path` (0 for an enum).
    let fraction_digits_of =
        |product_digits: &BTreeMap<String, usize>, path: &str, spec: &FormFieldSpec| -> usize {
            if let Some(derived) = product_digits.get(&format!("{}#{}", path, spec.name)) {
                return *derived;
            }
            if !spec.enum_values.is_empty() {
                return 0;
            }
            digits_of(&read(path, &spec.name).unwrap_or_default())
        };
    let spec_at = |path: &str, name: &str| -> Option<FormFieldSpec> {
        let res = refl.resolve(path)?;
        if res.kind != SPEC_NODE_KIND_FORM {
            return None;
        }
        res.field?
            .form_fields
            .into_iter()
            .find(|ff| ff.name == name)
    };
    let number_of =
        |products: &BTreeMap<String, f64>, path: &str, spec: &FormFieldSpec| -> Option<f64> {
            if let Some(derived) = products.get(&format!("{}#{}", path, spec.name)) {
                return Some(*derived);
            }
            let v = read(path, &spec.name).unwrap_or_default();
            if v.is_empty() {
                return None;
            }
            if !spec.enum_values.is_empty() {
                return spec
                    .enum_values
                    .iter()
                    .position(|e| *e == v)
                    .map(|i| (i + 1) as f64);
            }
            if !is_decimal_number(&v) {
                return None;
            }
            v.parse::<f64>().ok()
        };

    for form in &forms {
        let owner = &form.path[..form.path.rfind('/').unwrap_or(0)];
        for ff in &form.field.form_fields {
            if ff.product_of.is_empty() {
                continue;
            }
            let mut product = Some(1.0);
            let mut digits = 0usize;
            for operand in &ff.product_of {
                let (path, name) = match operand.find('.') {
                    Some(dot) => (
                        format!("{}/{}", owner, &operand[..dot]),
                        &operand[dot + 1..],
                    ),
                    None => (form.path.clone(), operand.as_str()),
                };
                let spec = spec_at(&path, name);
                match spec
                    .as_ref()
                    .and_then(|spec| number_of(&products, &path, spec))
                {
                    Some(n) => {
                        product = product.map(|p| p * n);
                        digits +=
                            fraction_digits_of(&product_digits, &path, spec.as_ref().unwrap());
                    }
                    None => {
                        product = None;
                        break;
                    }
                }
            }
            let product = match product {
                Some(p) => p,
                None => continue,
            };
            let digits = digits.min(15);
            let product = to_string_as_fixed(product, digits)
                .parse::<f64>()
                .unwrap_or(product);
            products.insert(format!("{}#{}", form.path, ff.name), product);
            product_digits.insert(format!("{}#{}", form.path, ff.name), digits);
            // Written as the field's type writes it (`3.0` in a double).
            let text = match som_scalar_base(Some(&ff.type_)) {
                Some("double") => som_format_double(Some(product)),
                Some("int") if product == product.round() => format!("{}", product.round() as i64),
                _ => format_number(product),
            };
            out.push(SpecDerivedNumber {
                path: form.path.clone(),
                field: ff.name.clone(),
                value: text,
            });
        }
    }

    struct RankEntry {
        path: String,
        name: String,
        score: f64,
        had: Option<i64>,
    }
    let mut groups: Vec<(String, Vec<RankEntry>)> = Vec::new();
    for form in &forms {
        for ff in &form.field.form_fields {
            let by = match &ff.rank_of {
                Some(by) => by,
                None => continue,
            };
            let score = match spec_at(&form.path, by)
                .and_then(|spec| number_of(&products, &form.path, &spec))
            {
                Some(s) => s,
                None => continue,
            };
            let had_text = read(&form.path, &ff.name).unwrap_or_default();
            let had = if is_int_text(&had_text) {
                had_text.trim_start_matches('+').parse::<i64>().ok()
            } else {
                None
            };
            let entry = RankEntry {
                path: form.path.clone(),
                name: ff.name.clone(),
                score,
                had,
            };
            let key = format!("{}#{}#{}", form.cls.name, form.field.name, ff.name);
            match groups.iter_mut().find(|(k, _)| *k == key) {
                Some((_, group)) => group.push(entry),
                None => groups.push((key, vec![entry])),
            }
        }
    }
    for (_, mut group) in groups {
        // Highest score first; equal scores keep the order their ranks give
        // (the rule leaves it open), then path order.
        let had_key = |e: &RankEntry| e.had.unwrap_or(1 << 30);
        group.sort_by(|a, b| {
            b.score
                .partial_cmp(&a.score)
                .unwrap_or(std::cmp::Ordering::Equal)
                .then_with(|| had_key(a).cmp(&had_key(b)))
                .then_with(|| a.path.cmp(&b.path))
        });
        for (i, e) in group.into_iter().enumerate() {
            out.push(SpecDerivedNumber {
                path: e.path,
                field: e.name,
                value: (i + 1).to_string(),
            });
        }
    }
    out
}

/// Dart's `double.toStringAsFixed(digits)` for a finite value: the exact
/// binary value rounded to `digits` fraction digits, a tie away from zero
/// (Rust's own formatting rounds a tie to even).
fn to_string_as_fixed(v: f64, digits: usize) -> String {
    if !v.is_finite() {
        return format!("{}", v);
    }
    // Rust prints the exact expansion at a large precision: a tie is a 5
    // followed by zeros only.
    let exact = format!("{:.1100}", v.abs());
    let dot = exact.find('.').unwrap_or(exact.len());
    let tail = &exact[dot + 1 + digits..];
    let tie = tail.starts_with('5') && tail[1..].bytes().all(|b| b == b'0');
    if !tie {
        return format!("{:.*}", digits, v);
    }
    // Round the truncated digits up by one unit in the last place.
    let mut kept: Vec<u8> = exact[..dot + 1 + digits].bytes().collect();
    if digits == 0 {
        kept.pop(); // the dot
    }
    let mut i = kept.len();
    loop {
        if i == 0 {
            kept.insert(0, b'1');
            break;
        }
        i -= 1;
        match kept[i] {
            b'.' => continue,
            b'9' => kept[i] = b'0',
            d => {
                kept[i] = d + 1;
                break;
            }
        }
    }
    let text = String::from_utf8(kept).unwrap_or_default();
    if v < 0.0 {
        format!("-{}", text)
    } else {
        text
    }
}

/// One filled form field the model declares deprecated (`Field.deprecated`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecDeprecatedField {
    /// The form's document path.
    pub path: String,
    /// The form field's name.
    pub field: String,
    /// The value the document holds in it.
    pub value: String,
    /// Why the field is deprecated and where its value belongs now.
    pub reason: String,
}

impl std::fmt::Display for SpecDeprecatedField {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "[deprecatedField] {} {}: {}",
            self.path, self.field, self.reason
        )
    }
}

/// The filled form fields of `doc` that `model` declares deprecated, in path
/// order, then field order.
///
/// A warning, never a finding of [`validate_document`]: a document written
/// before a field was deprecated stays valid until it is migrated, and the
/// writers refuse new values (`SpecEditor::set_form_value`), so the list only
/// shrinks.
pub fn deprecated_field_findings(
    model: &SpecModel,
    doc: &SpecDocument,
) -> Vec<SpecDeprecatedField> {
    let refl = SpecReflection::new(model);
    let mut out = Vec::new();
    for form in resolved_forms(&refl, doc) {
        for ff in &form.field.form_fields {
            let reason = match &ff.deprecated {
                Some(r) => r,
                None => continue,
            };
            let value = match doc.form_field(&form.path, &ff.name) {
                Some(v) if !v.is_empty() => v.clone(),
                _ => continue,
            };
            out.push(SpecDeprecatedField {
                path: form.path.clone(),
                field: ff.name.clone(),
                value,
                reason: reason.clone(),
            });
        }
    }
    out
}

/// One form whose preamble holds prose (SOM §11.4 rule 7).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SpecPreambleProse {
    /// The form's document path.
    pub path: String,
    /// The preamble's prose: its review annotations left out
    /// (`strip_annotations_text`), trimmed.
    pub text: String,
}

impl std::fmt::Display for SpecPreambleProse {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "[preambleProse] {}: {}", self.path, self.text)
    }
}

/// The forms of `doc` whose preamble holds text once its review annotations
/// are left out, in path order.
///
/// A warning, never a finding of [`validate_document`]: prose in a preamble is
/// legal; the warning says the form says more than its fields. A preamble
/// holding only annotations, and text that is no form's preamble (a content
/// value, a section's body), are never listed.
pub fn preamble_prose_findings(model: &SpecModel, doc: &SpecDocument) -> Vec<SpecPreambleProse> {
    let refl = SpecReflection::new(model);
    let mut paths = doc.content_paths();
    paths.sort();
    let mut out = Vec::new();
    for path in paths {
        match refl.resolve(&path) {
            Some(res) if res.kind == SPEC_NODE_KIND_FORM => {}
            _ => continue,
        }
        let content = doc.content(&path).map(|s| s.as_str()).unwrap_or("");
        let text = strip_annotations_text(content).trim().to_string();
        if text.is_empty() {
            continue;
        }
        out.push(SpecPreambleProse { path, text });
    }
    out
}

// --- section ids named in prose (phase 12) ----------------------------------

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
fn validate_prose_references(
    refl: &SpecReflection,
    doc: &SpecDocument,
) -> Vec<SpecValidationError> {
    let roots = document_root_types(refl, doc);
    if roots.is_empty() {
        return Vec::new();
    }
    let names = spec_section_id_names(refl, &roots);
    let mut known = names.fixed.clone();
    known.extend(spec_item_section_ids(refl, doc));
    let mut errors = Vec::new();

    for v in spec_prose_values(refl, doc) {
        if !v.text.contains('-') && !v.text.contains('[') {
            continue;
        }
        let where_ = match &v.field {
            None => "the text".to_string(),
            Some(f) => format!("form field \"{}\"", f),
        };
        let refs = spec_prose_references(&v.text);
        let mut seen: BTreeSet<String> = BTreeSet::new();
        for id in &refs.same_document {
            if !names.is_model_id(id) || known.contains(id) || !seen.insert(id.clone()) {
                continue;
            }
            errors.push(SpecValidationError {
                path: v.path.clone(),
                code: SPEC_VALIDATION_CODE_DANGLING_PROSE_REFERENCE.to_string(),
                message: format!(
                    "{} names [{}], which names no section of the document",
                    where_, id
                ),
                line: None,
            });
        }
        for id in &refs.bare {
            if !names.in_scope_stem(id) || known.contains(id) || !seen.insert(id.clone()) {
                continue;
            }
            errors.push(SpecValidationError {
                path: v.path.clone(),
                code: SPEC_VALIDATION_CODE_DANGLING_PROSE_REFERENCE.to_string(),
                message: format!(
                    "{} names {}, which names no section of the document",
                    where_, id
                ),
                line: None,
            });
        }
    }
    errors
}

/// Whether form field `ff` holds prose the prose-reference checks read: text,
/// no reference (`refersTo`, checked as one), enum, code, URL or stated value.
pub(crate) fn spec_prose_form_field(ff: &FormFieldSpec) -> bool {
    ff.enum_values.is_empty()
        && ff.refers_to.is_empty()
        && !ff.code
        && !ff.url
        && ff.count_of.is_empty()
        && ff.product_of.is_empty()
        && ff.rank_of.is_none()
        && som_scalar_base(Some(&ff.type_)).unwrap_or("String") == "String"
}

/// One value holding prose: its path, its form field (`None` for a content
/// leaf or a form preamble) and its text.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct SpecProseValue {
    pub(crate) path: String,
    pub(crate) field: Option<String>,
    pub(crate) text: String,
}

/// The values of `doc` holding prose, in path order: content leaves and form
/// preambles that are no embedded member, and the form fields
/// [`spec_prose_form_field`] accepts, empty ones left out.
pub(crate) fn spec_prose_values(refl: &SpecReflection, doc: &SpecDocument) -> Vec<SpecProseValue> {
    let mut out = Vec::new();
    // content_paths and form_paths are already sorted.
    for path in doc.content_paths() {
        let Some(res) = refl.resolve(&path) else {
            continue;
        };
        let prose = res.kind == SPEC_NODE_KIND_CONTENT
            || res.kind == SPEC_NODE_KIND_FORM
            || (res.kind == SPEC_NODE_KIND_SECTION && res.target_class.is_none());
        if !prose || is_embedded(res.field.as_ref()) {
            continue;
        }
        let text = doc.content(&path).cloned().unwrap_or_default();
        if !text.is_empty() {
            out.push(SpecProseValue {
                path,
                field: None,
                text,
            });
        }
    }
    for path in doc.form_paths() {
        let Some(res) = refl.resolve(&path) else {
            continue;
        };
        if res.kind != SPEC_NODE_KIND_FORM {
            continue;
        }
        let Some(field) = res.field.as_ref() else {
            continue;
        };
        for ff in &field.form_fields {
            if !spec_prose_form_field(ff) {
                continue;
            }
            let Some(value) = doc.form_field(&path, &ff.name) else {
                continue;
            };
            if value.is_empty() {
                continue;
            }
            out.push(SpecProseValue {
                path: path.clone(),
                field: Some(ff.name.clone()),
                text: value.clone(),
            });
        }
    }
    out
}

/// The effective section id of every list item `doc` holds.
pub(crate) fn spec_item_section_ids(refl: &SpecReflection, doc: &SpecDocument) -> BTreeSet<String> {
    let mut ids = BTreeSet::new();
    for list_path in doc.list_paths() {
        let field = refl.resolve(&list_path).and_then(|r| r.field);
        let pattern = field
            .as_ref()
            .map(|f| f.section_id_pattern.clone())
            .unwrap_or_default();
        let stem = match &field {
            Some(f) => f.name.clone(),
            None => list_path.rsplit('/').next().unwrap_or("").to_string(),
        };
        for (i, item) in doc.list_items(&list_path).iter().enumerate() {
            ids.insert(effective_list_item_section_id(
                doc.item_section_id(item).map(String::as_str),
                &pattern,
                i + 1,
                &stem,
            ));
        }
    }
    ids
}

/// The section ids of a model as the prose-reference checks read them, for a
/// set of roots.
#[derive(Debug, Clone)]
pub(crate) struct SpecSectionIdNames {
    /// The fixed section ids of every class the roots reach and of its fields.
    pub(crate) fixed: BTreeSet<String>,
    /// The fixed section ids of the whole model.
    model_ids: BTreeSet<String>,
    /// The item-id stems (`INEN-INTE-`) of the lists the roots reach.
    stems: Vec<String>,
}

impl SpecSectionIdNames {
    /// Whether `id` is section-id shaped with a first segment the model knows.
    pub(crate) fn is_model_id(&self, id: &str) -> bool {
        if !section_id_shaped(id) {
            return false;
        }
        let first = id.split('-').next().unwrap_or(id);
        self.model_ids.contains(first) || self.model_ids.contains(id)
    }

    /// Whether `id` carries one of the stems, with something after it.
    pub(crate) fn in_scope_stem(&self, id: &str) -> bool {
        self.stems
            .iter()
            .any(|s| id.len() > s.len() && id.starts_with(s.as_str()))
    }
}

/// `^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*$`.
fn section_id_shaped(id: &str) -> bool {
    let mut segments = id.split('-');
    let Some(first) = segments.next() else {
        return false;
    };
    let upper_or_digit = |c: u8| c.is_ascii_uppercase() || c.is_ascii_digit();
    first.as_bytes().first().is_some_and(u8::is_ascii_uppercase)
        && first.bytes().all(upper_or_digit)
        && segments.all(|s| !s.is_empty() && s.bytes().all(upper_or_digit))
}

/// [`SpecSectionIdNames`] of `refl`'s model for `roots` (root type names).
pub(crate) fn spec_section_id_names(
    refl: &SpecReflection,
    roots: &BTreeSet<String>,
) -> SpecSectionIdNames {
    let mut fixed = BTreeSet::new();
    let mut stems = BTreeSet::new();
    for root_type in roots {
        for name in refl.reachable_class_names(root_type) {
            let Some(c) = refl.class_named(&name) else {
                continue;
            };
            if !c.section_id.is_empty() {
                fixed.insert(c.section_id.clone());
            }
            for f in &c.fields {
                if !f.section_id.is_empty() {
                    fixed.insert(f.section_id.clone());
                }
                let pattern = &f.section_id_pattern;
                if pattern.ends_with("xxx") && pattern.len() > 3 {
                    stems.insert(pattern[..pattern.len() - 3].to_string());
                }
            }
        }
    }
    let mut model_ids = BTreeSet::new();
    for c in refl.classes() {
        if !c.section_id.is_empty() {
            model_ids.insert(c.section_id.clone());
        }
        for f in &c.fields {
            if !f.section_id.is_empty() {
                model_ids.insert(f.section_id.clone());
            }
        }
    }
    SpecSectionIdNames {
        fixed,
        model_ids,
        stems: stems.into_iter().collect(),
    }
}

// --- the shape of a use case (phase 13) -------------------------------------

/// The first form field of `c` whose form fields include `name`.
fn form_with<'c>(c: &'c SpecClass, name: &str) -> Option<&'c SpecField> {
    c.fields
        .iter()
        .find(|f| f.kind == SPEC_FIELD_KIND_FORM && f.form_fields.iter().any(|ff| ff.name == name))
}

/// The nearest list item above `path` (`list_of` maps every list item to its
/// list), or `None`.
fn nearest_item(list_of: &BTreeMap<String, String>, path: &str) -> Option<String> {
    let mut p = path;
    while let Some(slash) = p.rfind('/') {
        p = &p[..slash];
        if list_of.contains_key(p) {
            return Some(p.to_string());
        }
    }
    None
}

/// An extension label (`^(\d+)([a-z]+)$`): its number, or `None`.
fn extension_label_number(word: &str) -> Option<&str> {
    let digits = word.bytes().take_while(u8::is_ascii_digit).count();
    let rest = &word[digits..];
    if digits == 0 || rest.is_empty() || !rest.bytes().all(|b| b.is_ascii_lowercase()) {
        return None;
    }
    Some(&word[..digits])
}

/// Phase 13: the shape of a use case (SOM §9). Recognised by the model's
/// facts, never by class name: an **extension** is a list item whose class has
/// a form field `branchPoint` referring to `S.@sectionId`, and may hold a
/// `returnKind` (`resumeAtStep` resumes) and, in a member form, a
/// `resumeStep`; a **step** is a list item of class `S` holding the form field
/// `stepNumber`; a **use case** is the nearest list item above a step list.
/// Steps and extensions are read in path order, the use cases' steps in list
/// order.
fn validate_use_cases(refl: &SpecReflection, doc: &SpecDocument) -> Vec<SpecValidationError> {
    // Every list item, with its class (`item_order` keeps the reading order).
    let mut item_class: BTreeMap<String, SpecClass> = BTreeMap::new();
    let mut item_order: Vec<String> = Vec::new();
    let mut list_of: BTreeMap<String, String> = BTreeMap::new();
    // list_paths is already sorted.
    for list_path in doc.list_paths() {
        for item in doc.list_items(&list_path) {
            if let Some(cls) = refl.resolve(&item).and_then(|r| r.target_class) {
                if !item_class.contains_key(&item) {
                    item_order.push(item.clone());
                }
                item_class.insert(item.clone(), cls);
            }
            list_of.insert(item, list_path.clone());
        }
    }

    // The step classes the model's `branchPoint` fields name, and the
    // extensions the document holds.
    let slot_suffix = format!(".{}", K_SECTION_ID_SLOT);
    let mut step_classes: BTreeSet<String> = BTreeSet::new();
    let mut extension_classes: BTreeSet<String> = BTreeSet::new();
    for c in refl.classes() {
        let Some(branch) = form_with(c, "branchPoint") else {
            continue;
        };
        let Some(ff) = branch.form_fields.iter().find(|x| x.name == "branchPoint") else {
            continue;
        };
        let targets: Vec<String> = ff
            .refers_to
            .iter()
            .filter_map(|t| t.strip_suffix(slot_suffix.as_str()).map(str::to_string))
            .collect();
        if targets.is_empty() || c.section_id.is_empty() {
            continue;
        }
        step_classes.extend(targets);
        extension_classes.insert(c.section_id.clone());
    }
    let extensions: Vec<String> = item_order
        .iter()
        .filter(|i| extension_classes.contains(&item_class[*i].section_id))
        .cloned()
        .collect();
    if step_classes.is_empty() {
        return Vec::new();
    }

    // The steps, by use case (in list order), with their effective ids.
    let mut steps: BTreeMap<String, Vec<String>> = BTreeMap::new();
    let mut step_id: Vec<(String, String)> = Vec::new();
    let mut step_owner: BTreeMap<String, String> = BTreeMap::new();
    for list_path in doc.list_paths() {
        let items = doc.list_items(&list_path);
        let list_field = refl.resolve(&list_path).and_then(|r| r.field);
        for (i, item) in items.iter().enumerate() {
            let Some(cls) = item_class.get(item) else {
                continue;
            };
            if !step_classes.contains(&cls.section_id) || form_with(cls, "stepNumber").is_none() {
                continue;
            }
            let Some(owner) = nearest_item(&list_of, item) else {
                continue;
            };
            steps.entry(owner.clone()).or_default().push(item.clone());
            step_owner.insert(item.clone(), owner);
            let pattern = list_field
                .as_ref()
                .map(|f| f.section_id_pattern.clone())
                .unwrap_or_default();
            let stem = match &list_field {
                Some(f) => f.name.clone(),
                None => list_path.rsplit('/').next().unwrap_or("").to_string(),
            };
            step_id.push((
                item.clone(),
                effective_list_item_section_id(
                    doc.item_section_id(item).map(String::as_str),
                    &pattern,
                    i + 1,
                    &stem,
                ),
            ));
        }
    }
    let id_of = |s: &str| {
        step_id
            .iter()
            .find(|(k, _)| k == s)
            .map(|(_, v)| v.as_str())
    };

    let form_path = |item: &str, field: &str| -> String {
        let f = form_with(&item_class[item], field).expect("the class holds the field");
        format!("{}/{}", item, refl.field_segment(f))
    };
    let value = |item: &str, field: &str| -> String {
        let Some(f) = form_with(&item_class[item], field) else {
            return String::new();
        };
        let raw = doc
            .form_field(&format!("{}/{}", item, refl.field_segment(f)), field)
            .cloned()
            .unwrap_or_default();
        apply_inline_marks_text(&raw, false).trim().to_string()
    };

    let mut errors = Vec::new();

    // 1. The step numbers of each use case run 1 … n.
    for list in steps.values() {
        let numbers: Vec<String> = list.iter().map(|s| value(s, "stepNumber")).collect();
        for (i, step) in list.iter().enumerate() {
            if numbers[i] == (i + 1).to_string() {
                continue;
            }
            let shown: Vec<&str> = numbers
                .iter()
                .map(|n| if n.is_empty() { "?" } else { n.as_str() })
                .collect();
            errors.push(SpecValidationError {
                path: form_path(step, "stepNumber"),
                code: SPEC_VALIDATION_CODE_USE_CASE_STEP_NUMBERING.to_string(),
                message: format!(
                    "step {} of the use case is numbered \"{}\"; the steps are numbered {}, \
                     not 1 … {}",
                    i + 1,
                    numbers[i],
                    shown.join(", "),
                    list.len()
                ),
                line: None,
            });
            break;
        }
    }

    // 2–4. Each extension's label, branch and resume steps, and return.
    let mut labels: BTreeMap<String, BTreeMap<String, String>> = BTreeMap::new();
    for ext in &extensions {
        let owner = nearest_item(&list_of, ext);
        let own_steps: &[String] = owner
            .as_ref()
            .and_then(|o| steps.get(o))
            .map_or(&[], Vec::as_slice);
        let resolve = |id: &str| -> Option<String> {
            own_steps.iter().find(|s| id_of(s) == Some(id)).cloned()
        };
        let elsewhere = |id: &str| -> bool {
            step_id
                .iter()
                .any(|(k, v)| v == id && step_owner.get(k) != owner.as_ref())
        };

        let branch = value(ext, "branchPoint");
        let branch_step = if branch.is_empty() {
            None
        } else {
            resolve(&branch)
        };
        let mut targets: Vec<(&str, String, String)> = Vec::new();
        if !branch.is_empty() {
            targets.push(("branch", branch.clone(), form_path(ext, "branchPoint")));
        }
        let resume_form = form_with(&item_class[ext], "resumeStep");
        let resume = if resume_form.is_none() {
            String::new()
        } else {
            value(ext, "resumeStep")
        };
        if !resume.is_empty() {
            targets.push(("resume", resume.clone(), form_path(ext, "resumeStep")));
        }
        for (kind, id, path) in &targets {
            if resolve(id).is_none() && elsewhere(id) {
                errors.push(SpecValidationError {
                    path: path.clone(),
                    code: SPEC_VALIDATION_CODE_EXTENSION_TARGET_FOREIGN.to_string(),
                    message: format!(
                        "the {} step {} is a step of another use case, not of this one",
                        kind, id
                    ),
                    line: None,
                });
            }
        }

        // The label names the branch step's number, once per use case.
        let headline =
            apply_inline_marks_text(doc.headline(ext).map(String::as_str).unwrap_or(""), false);
        let word = headline.split_whitespace().next().unwrap_or("");
        if let Some(label_number) = extension_label_number(word) {
            let seen = labels.entry(owner.clone().unwrap_or_default()).or_default();
            if let Some(first) = seen.get(word) {
                errors.push(SpecValidationError {
                    path: ext.clone(),
                    code: SPEC_VALIDATION_CODE_EXTENSION_LABEL_MISMATCH.to_string(),
                    message: format!("the label {} is used by {} too", word, first),
                    line: None,
                });
            } else {
                seen.insert(word.to_string(), ext.clone());
            }
            if let Some(step) = &branch_step {
                let number = value(step, "stepNumber");
                if !number.is_empty() && number != label_number {
                    errors.push(SpecValidationError {
                        path: ext.clone(),
                        code: SPEC_VALIDATION_CODE_EXTENSION_LABEL_MISMATCH.to_string(),
                        message: format!(
                            "the label {} names step {}, but the branch step {} is step {}",
                            word, label_number, branch, number
                        ),
                        line: None,
                    });
                }
            }
        }

        // A resuming extension names its resume step; no other one does.
        let return_kind = value(ext, "returnKind");
        if resume_form.is_none() || return_kind.is_empty() {
            continue;
        }
        let resumes = return_kind == "resumeAtStep";
        if resumes && resume.is_empty() {
            errors.push(SpecValidationError {
                path: form_path(ext, "resumeStep"),
                code: SPEC_VALIDATION_CODE_RESUME_STEP_MISSING.to_string(),
                message: "the extension resumes at a step but names no resume step".to_string(),
                line: None,
            });
        } else if !resumes && !resume.is_empty() {
            errors.push(SpecValidationError {
                path: form_path(ext, "resumeStep"),
                code: SPEC_VALIDATION_CODE_RESUME_STEP_MISSING.to_string(),
                message: format!(
                    "the extension does not resume ({}) but names the resume step {}",
                    return_kind, resume
                ),
                line: None,
            });
        }
    }
    errors
}
