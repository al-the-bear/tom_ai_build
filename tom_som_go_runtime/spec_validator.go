package somruntime

// spec_validator.go — validates a concrete SpecDocument's values against a
// SpecModel via the SpecReflection resolver, a faithful port of
// `tom_som_dart_runtime/lib/src/spec_validator.dart` (and the TypeScript
// `spec_validator.ts`).
//
// The check is over the values a document holds: every set path must resolve to
// a node of a compatible kind, every form sub-key must name a real form field,
// and every populated list must meet its @Min item count. Schema completeness
// (mandatory-but-absent nodes) is a separate concern and is not reported here.

import (
	"math"
	"math/big"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

// Why a single value in a document is invalid against the model.
const (
	SpecValidationCodeDanglingPath      = "danglingPath"
	SpecValidationCodeKindMismatch      = "kindMismatch"
	SpecValidationCodeUnknownFormField  = "unknownFormField"
	SpecValidationCodeMinItems          = "minItems"
	SpecValidationCodeOneOfCaseMismatch = "oneOfCaseMismatch"
	SpecValidationCodeDanglingReference = "danglingReference"
	// A form field whose model type is an enum holds a token the enum does not
	// declare. The typed read is forgiving (an unknown token answers the zero
	// value), and a document is loaded far more often than it is written through
	// a setter, so without this the value is simply dropped. An EMPTY value is
	// absence, not a bad value, and is not reported.
	SpecValidationCodeEnumValueUnknown = "enumValueUnknown"
	// A form field that states a count (`FormFieldSpec.CountOf`) holds a number
	// that is not the number of entries the document holds, or no whole number
	// at all (vsctsa43). A total kept by hand drifts from the list it describes
	// the first time the list changes and the total does not.
	SpecValidationCodeCountMismatch = "countMismatch"
	// A typed field (`int`, `double`, `num` or `bool`) — a form field or a
	// scalar leaf — holds text its type cannot read (`lots` in an `int`). The
	// typed read refuses such text rather than answering nil, and the setters
	// refuse to store it, but a document edited by hand or by another tool can
	// still carry it; this is where it is reported. Empty text is absence, not
	// a bad value, and is not reported.
	SpecValidationCodeValueTypeMismatch = "valueTypeMismatch"
	// A form field whose value is derived from other fields — a product
	// (`FormFieldSpec.ProductOf`) or a rank by a sibling field
	// (`FormFieldSpec.RankOf`) — holds a value the fields it is derived from do
	// not give, or no number at all (uamtc10). A risk score kept by hand drifts
	// the first time probability or impact changes and the score does not.
	SpecValidationCodeDerivedValueMismatch = "derivedValueMismatch"
	// A form the document holds leaves a `required` field empty (uamtc16).
	// Checked for every form instance the document holds — a class-level form,
	// a form declared on a section member, in a list item or not — so an absent
	// form is absence, not an incomplete one. The schema tier checks
	// class-level forms of the rendition only; this is the check that reaches
	// every form.
	SpecValidationCodeMissingRequiredField = "missingRequiredField"
	// A reference field that holds one id (no `Field.multiple`) holds a
	// comma-separated list (uamtc17). A field meant for one reference must not
	// silently hold several; each id of the list is still resolved, so a
	// dangling one is a `danglingReference` as well.
	SpecValidationCodeMultipleReferences = "multipleReferences"
	// A comment block or a question block sits inside a form field's value —
	// between or below the form's fields — instead of in the form's preamble
	// (SOM §11.9.4).
	SpecValidationCodeAnnotationMisplaced = "annotationMisplaced"
	// An annotation does not follow the notation (SOM §11.9.5): an unclosed or
	// nested inline mark, a substitution without `~>`, a comment id that is
	// not `C-<n>`, a question header that is not `**❓ <ID> — <topic>:**`, or a
	// question or answer inside a comment block.
	SpecValidationCodeAnnotationMalformed = "annotationMalformed"
	// A comment id or a question id is used twice in one document
	// (SOM §11.9.5).
	SpecValidationCodeDuplicateAnnotationID = "duplicateAnnotationId"
	// A section's `units` (SOM §11.2) names an id no generation-unit entry of
	// the document declares.
	SpecValidationCodeUnknownUnit = "unknownUnit"
	// A section carries `units`, but neither its class nor any class reachable
	// beneath it routes anything to CodeSpecs (`@CodeSpecKind`), so the units
	// would place nothing.
	SpecValidationCodeUnitsUnrouted = "unitsUnrouted"
	// Two generation-unit entries declare one `unitId`; reported at the second.
	SpecValidationCodeDuplicateUnitID = "duplicateUnitId"
	// A generation-unit entry names neither a `deploymentTarget` nor a
	// `component`, so it builds nothing.
	SpecValidationCodeUnitBuildsNothing = "unitBuildsNothing"
	// A generation-unit mapping's `area` is not an area code (`CE-` followed by
	// capital letters).
	SpecValidationCodeUnitAreaMalformed = "unitAreaMalformed"
	// A generation-unit emitter names no standard emitter
	// (SpecStandardEmitters: `openapi`, `jsonschema`, `icu`, `asyncapi`, `markdown`).
	SpecValidationCodeUnitEmitterUnknown = "unitEmitterUnknown"
	// A section's heading change ids (SOM §11.2 `changes`, the YAML `changes:`
	// key of SOM §12.3) are not a list of change items — an empty item, an
	// item with a space, an item that is neither `CHI-ITEM-<n>` nor
	// `<version>:CHI-ITEM-<n>` — or name one item twice (SOM §11.9.5). That
	// each names an item of the release is the `PRM`'s check (ReleaseChecks,
	// `prmUnnamedChange`).
	SpecValidationCodeChangesMalformed = "changesMalformed"
	// A change-item token `{#…}` (SOM §11.9.3, a release change mark) with no
	// insert, delete or substitute mark — and its attribution token — directly
	// before it (SOM §11.9.5). Only a token naming a change item is read as
	// one: `{#n1}` is the reading notation's id attribute.
	SpecValidationCodeChangeTokenWithoutMark = "changeTokenWithoutMark"
	// A change-item token that does not read as a comma-separated list of
	// items: empty, an empty item, or a space (SOM §11.9.5).
	SpecValidationCodeChangeTokenMalformed = "changeTokenMalformed"
	// An item of a change-item token that is neither `CHI-ITEM-<n>` nor
	// `<version>:CHI-ITEM-<n>` (SOM §11.9.5).
	SpecValidationCodeChangeItemInvalid = "changeItemInvalid"

	// The link checks of one document (ValidateLinks,
	// `tom_specs_model_rules.md` §9.7). A stored derived value its sources do
	// not give is reported as derivedValueMismatch above.

	// A `@DerivedFrom.lookup` finds no row for its key, or more than one.
	SpecValidationCodeDerivedLookupMiss = "derivedLookupMiss"
	// A stored reference list derived by `@DerivedFrom.rows` names ids that
	// none of its source rows give (uamsau3): the value holds what the rows
	// lack, so deriving it would drop those ids. Reported instead of
	// derivedValueMismatch, with the ids. `deriveFields` leaves the value and
	// proposes one source row per id, typed by the derivation's `where`; a row
	// whose direction is wrong is rejected and the id removed from the value.
	SpecValidationCodeDerivedValueUnbacked = "derivedValueUnbacked"
	// A list derived by `@DerivedFrom.rows` with `map` (one item per source
	// row) lacks the item a source row gives (uamsau3); reported at the list,
	// once per row. `deriveFields` adds the item.
	SpecValidationCodeDerivedItemMissing = "derivedItemMissing"
	// An item of a list derived by `@DerivedFrom.rows` with `map` that no
	// source row gives (uamsau3); reported at the item, which keeps its own
	// subsections. `deriveFields` proposes its deletion (marked): a reviewer
	// who rejects it adds the row the item stands for.
	SpecValidationCodeDerivedItemUnbacked = "derivedItemUnbacked"
	// Two link rows beneath one element name the same id with the same type
	// (the values `@ExtractsLinks` sets); reported at the second.
	SpecValidationCodeDuplicateLinkRow = "duplicateLinkRow"
	// A link names an entry whose other end (`inverseOf`) does not name it
	// back, or a symmetric row has no counterpart on the entry it names. An
	// end whose registry the document does not hold is skipped.
	SpecValidationCodeInverseMissing = "inverseMissing"
	// An id named in an `@ExtractsLinks` text has no row. An id that has a row
	// of any type is a reference to it and is not reported.
	SpecValidationCodeExtractedLinkMissing = "extractedLinkMissing"
	// A generated row (its `@ExtractsLinks` `set` values match) names an id the
	// text no longer names.
	SpecValidationCodeExtractedLinkStale = "extractedLinkStale"
	// A summary row (`@SummaryOf`) names no element of its detail list.
	SpecValidationCodeSummaryNotInDetail = "summaryNotInDetail"
	// Under `relation: equal`, a detail element no summary row names.
	SpecValidationCodeDetailNotInSummary = "detailNotInSummary"
	// Two summary rows name one detail element; reported at the second.
	SpecValidationCodeSummaryDuplicate = "summaryDuplicate"
	// A `@SameAs` copy holds a value its holder does not (or lacks one it
	// holds): the two positions of the section were edited apart.
	SpecValidationCodeSameAsMismatch = "sameAsMismatch"
	// A value a link check reads holds pending change marks. It is read with
	// every mark rejected (the reviewed state) and listed for the user.
	SpecValidationCodeLinkValuePending = "linkValuePending"
	// A change `deriveFields` would write in a document under review that
	// cannot be marked exactly (a difference inside fenced code, SOM §11.9.3);
	// it is left as it was, for the agent.
	SpecValidationCodeUnmarkable = "unmarkable"

	// Embedded content (SOM §11.3 rule 7, phase 11): an embedded member's
	// YAML parsed and checked against its schema as DocSpecs checks it
	// (CheckEmbeddedStored). The finding's Line is the line in the stored
	// YAML text.

	// The member holds no value, or (rendition text kept from a Markdown
	// section) text that is not one fenced `yaml` block.
	SpecValidationCodeEmbeddedMissing = "embeddedMissing"
	// The YAML does not parse, or a map key is not a string.
	SpecValidationCodeEmbeddedParse = "embeddedParse"
	// One schema error, with its JSON path (`$[1].provider: …`); also a top
	// level that does not fit the member's `shape`.
	SpecValidationCodeEmbeddedSchema = "embeddedSchema"
	// A `shape: list` value with an `itemKey`: an entry without the key, or a
	// key value that repeats (reported at the repeat).
	SpecValidationCodeEmbeddedDuplicateKey = "embeddedDuplicateKey"
	// The schema the member names is neither a readable path nor a known
	// `$id`, or a schema it `$ref`s is not found. The rest still validates.
	SpecValidationCodeEmbeddedSchemaNotFound = "embeddedSchemaNotFound"
	// The schema uses a keyword the runtime's checker does not support (this
	// runtime's regular expressions have no lookaround: the `pattern` of the
	// todo schemas 1.0 to 1.3); the rest of the schema is still checked.
	SpecValidationCodeEmbeddedSchemaUnsupported = "embeddedSchemaUnsupported"
	// A warning, the one of ValidateDocument (SpecValidationError.IsWarning):
	// the YAML holds comments, which the canonical writing drops.
	SpecValidationCodeEmbeddedComments = "embeddedComments"
	// A value's prose names a section that does not exist (phase 12): a
	// same-document reference `[ID]`, or a bare section id of a registry the
	// document reaches (`INEN-INTE-UC-12`), that names no section of the
	// document (`tom_specs_model_rules.md` §6.2.8).
	SpecValidationCodeDanglingProseReference = "danglingProseReference"
	// A use case's main-scenario step numbers, in list order, do not run
	// 1 … n (phase 13): a number is missing, repeated, out of order or no
	// whole number.
	SpecValidationCodeUseCaseStepNumbering = "useCaseStepNumbering"
	// An extension's label (the first word of its headline, `2a`: a number
	// and letters) names another step than its branch step's number, or is
	// used by an earlier extension of the same use case (phase 13). A headline
	// without a label is not read.
	SpecValidationCodeExtensionLabelMismatch = "extensionLabelMismatch"
	// An extension's branch or resume step is a step of another use case
	// (phase 13).
	SpecValidationCodeExtensionTargetForeign = "extensionTargetForeign"
	// An extension that resumes (`returnKind: resumeAtStep`) names no resume
	// step, or one that does not resume names one (phase 13).
	SpecValidationCodeResumeStepMissing = "resumeStepMissing"
)

// SpecValidationAllCodes is the complete SpecValidationCode vocabulary, in
// declaration order — the enumerable form of what Dart gets for free from its
// enum, as DocSpecsAllRules is for the §14 rules. A tool switches over it
// exhaustively instead of matching on message text; the runtime test reads the
// constant block above and fails when a code is missing here.
var SpecValidationAllCodes = []string{
	SpecValidationCodeDanglingPath,
	SpecValidationCodeKindMismatch,
	SpecValidationCodeUnknownFormField,
	SpecValidationCodeMinItems,
	SpecValidationCodeOneOfCaseMismatch,
	SpecValidationCodeDanglingReference,
	SpecValidationCodeEnumValueUnknown,
	SpecValidationCodeCountMismatch,
	SpecValidationCodeValueTypeMismatch,
	SpecValidationCodeDerivedValueMismatch,
	SpecValidationCodeMissingRequiredField,
	SpecValidationCodeMultipleReferences,
	SpecValidationCodeAnnotationMisplaced,
	SpecValidationCodeAnnotationMalformed,
	SpecValidationCodeDuplicateAnnotationID,
	SpecValidationCodeUnknownUnit,
	SpecValidationCodeUnitsUnrouted,
	SpecValidationCodeDuplicateUnitID,
	SpecValidationCodeUnitBuildsNothing,
	SpecValidationCodeUnitAreaMalformed,
	SpecValidationCodeUnitEmitterUnknown,
	SpecValidationCodeChangesMalformed,
	SpecValidationCodeChangeTokenWithoutMark,
	SpecValidationCodeChangeTokenMalformed,
	SpecValidationCodeChangeItemInvalid,
	SpecValidationCodeDerivedLookupMiss,
	SpecValidationCodeDerivedValueUnbacked,
	SpecValidationCodeDerivedItemMissing,
	SpecValidationCodeDerivedItemUnbacked,
	SpecValidationCodeDuplicateLinkRow,
	SpecValidationCodeInverseMissing,
	SpecValidationCodeExtractedLinkMissing,
	SpecValidationCodeExtractedLinkStale,
	SpecValidationCodeSummaryNotInDetail,
	SpecValidationCodeDetailNotInSummary,
	SpecValidationCodeSummaryDuplicate,
	SpecValidationCodeSameAsMismatch,
	SpecValidationCodeLinkValuePending,
	SpecValidationCodeUnmarkable,
	SpecValidationCodeEmbeddedMissing,
	SpecValidationCodeEmbeddedParse,
	SpecValidationCodeEmbeddedSchema,
	SpecValidationCodeEmbeddedDuplicateKey,
	SpecValidationCodeEmbeddedSchemaNotFound,
	SpecValidationCodeEmbeddedSchemaUnsupported,
	SpecValidationCodeEmbeddedComments,
	SpecValidationCodeDanglingProseReference,
	SpecValidationCodeUseCaseStepNumbering,
	SpecValidationCodeExtensionLabelMismatch,
	SpecValidationCodeExtensionTargetForeign,
	SpecValidationCodeResumeStepMissing,
}

// SpecValidationCodeIndex returns the declaration order of code (Dart's
// `SpecValidationCode.index`), which sorted finding lists follow; -1 for a
// code that is not one.
func SpecValidationCodeIndex(code string) int {
	for i, c := range SpecValidationAllCodes {
		if c == code {
			return i
		}
	}
	return -1
}

// SpecValidationError is one problem found while validating a document.
type SpecValidationError struct {
	Path    string
	Code    string
	Message string
	// Line is the line in the stored YAML text of an embedded member's finding
	// (phase 11); 0 otherwise.
	Line int
}

// IsWarning reports whether the finding is a warning rather than an error:
// only `embeddedComments` is. A warning does not make a document invalid.
func (e SpecValidationError) IsWarning() bool {
	return e.Code == SpecValidationCodeEmbeddedComments
}

// String renders the error as "[code] path: message".
func (e SpecValidationError) String() string {
	return "[" + e.Code + "] " + e.Path + ": " + e.Message
}

func dangling(path string) SpecValidationError {
	return SpecValidationError{
		Path:    path,
		Code:    SpecValidationCodeDanglingPath,
		Message: "path does not resolve to any model node",
	}
}

func sortedCopy(in []string) []string {
	out := make([]string, len(in))
	copy(out, in)
	sort.Strings(out)
	return out
}

// ValidateDocument validates doc against model. Returns nil/empty when the
// document is valid; otherwise one SpecValidationError per problem, in a stable
// order: the ten phases of SOM §9 (content paths, forms, lists, @OneOf cases,
// references, stated counts, derived values, generation units, then the link
// checks of ValidateLinks as phases 9 and 10), then the review-annotation
// findings.
func ValidateDocument(model *SpecModel, doc *SpecDocument) []SpecValidationError {
	return ValidateDocumentWithSchemas(model, doc, nil)
}

// ValidateDocumentWithSchemas is ValidateDocument with the JSON Schemas of
// embedded members (SOM §11.3 rule 7) found by schemas (nil: the copies
// bundled with the runtime). The embedded members are checked as phase 11,
// and the heading change ids (`changesMalformed`) last. A document holding
// release change marks (SOM §11.9.3) is checked as the release has it so far
// (its release view, the marks read accepted); the embedded members, the
// review annotations and the heading change ids stay on the document as
// stored. A document whose findings are all warnings
// (SpecValidationError.IsWarning) is valid.
func ValidateDocumentWithSchemas(model *SpecModel, stored *SpecDocument, schemas *SpecSchemaResolver) []SpecValidationError {
	doc := stored
	if specHoldsReleaseChangeMarks(stored) {
		doc = SpecReleaseView(stored, model, schemas)
	}
	refl := NewSpecReflection(model)
	var errors []SpecValidationError

	// 1. Content/scalar/enum leaves.
	for _, path := range sortedCopy(doc.ContentPaths()) {
		res := refl.Resolve(path)
		if res == nil {
			errors = append(errors, dangling(path))
			continue
		}
		// A form node is the one non-leaf that legitimately carries content: it
		// is the form's preamble, the free text before the first field line
		// (SOM §11.4 rule 7), in the same slot a plain section's body uses.
		// A wrapper section (TextSection, ...) is the other: its class is not
		// exported, so it resolves to no class and its text is stored at its
		// own path, the way the YAML codec writes it.
		isWrapperSection := res.Kind == SpecNodeKindSection && res.TargetClass == nil
		if !res.IsValueLeaf() && res.Kind != SpecNodeKindForm && !isWrapperSection {
			errors = append(errors, SpecValidationError{
				Path:    path,
				Code:    SpecValidationCodeKindMismatch,
				Message: "expected a value leaf but path resolves to " + res.Kind,
			})
			continue
		}
		if res.Kind == SpecNodeKindScalar {
			typ := fieldType(res.Field)
			value := doc.ContentOr(path)
			if !SomTypedTextReadable(typ, value) {
				errors = append(errors, SpecValidationError{
					Path: path,
					Code: SpecValidationCodeValueTypeMismatch,
					Message: "holds \"" + value + "\", which is not readable as " +
						SomScalarBase(typ),
				})
			}
		}
	}

	// 2. Form sections.
	for _, path := range sortedCopy(doc.FormPaths()) {
		res := refl.Resolve(path)
		if res == nil {
			errors = append(errors, dangling(path))
			continue
		}
		if res.Kind != SpecNodeKindForm || res.Field == nil {
			errors = append(errors, SpecValidationError{
				Path:    path,
				Code:    SpecValidationCodeKindMismatch,
				Message: "expected a form section but path resolves to " + res.Kind,
			})
			continue
		}
		declared := map[string]*FormFieldSpec{}
		for _, ff := range res.Field.FormFields {
			declared[ff.Name] = ff
		}
		for _, name := range sortedCopy(doc.FormFieldNames(path)) {
			spec, ok := declared[name]
			if !ok {
				errors = append(errors, SpecValidationError{
					Path:    path,
					Code:    SpecValidationCodeUnknownFormField,
					Message: "form field \"" + name + "\" is not declared on " + res.Field.Name,
				})
				continue
			}
			if len(spec.EnumValues) == 0 {
				text := typedValue(doc.FormFieldOr(path, name), spec)
				// A stated count (CountOf) is checked by countMismatch, a derived
				// value (ProductOf, RankOf) by derivedValueMismatch; both already
				// report text that is no number, and one finding is enough.
				if len(spec.CountOf) == 0 && len(spec.ProductOf) == 0 && spec.RankOf == "" &&
					!SomTypedTextReadable(spec.Type, text) {
					errors = append(errors, SpecValidationError{
						Path: path,
						Code: SpecValidationCodeValueTypeMismatch,
						Message: "form field \"" + name + "\" holds \"" + text +
							"\", which is not readable as " + SomScalarBase(spec.Type),
					})
				}
				continue
			}
			value := typedValue(doc.FormFieldOr(path, name), spec)
			// Absence is not a bad value.
			if value == "" {
				continue
			}
			known := false
			for _, v := range spec.EnumValues {
				if v == value {
					known = true
					break
				}
			}
			if !known {
				errors = append(errors, SpecValidationError{
					Path: path,
					Code: SpecValidationCodeEnumValueUnknown,
					Message: "form field \"" + name + "\" holds \"" + value +
						"\", which " + spec.Type + " does not declare (" +
						strings.Join(spec.EnumValues, ", ") + ")",
				})
			}
		}
		// A form the document holds must fill its required fields; the
		// declared order makes the findings for one form stable (uamtc16).
		formName := res.Field.Name
		if slash := strings.LastIndex(path, "/"); slash > 0 {
			if owner := refl.Resolve(path[:slash]); owner != nil && owner.TargetClass != nil {
				formName = owner.TargetClass.Name + "." + res.Field.Name
			}
		}
		for _, ff := range res.Field.FormFields {
			if !ff.Required {
				continue
			}
			if strings.TrimSpace(typedValue(doc.FormFieldOr(path, ff.Name), ff)) == "" {
				errors = append(errors, SpecValidationError{
					Path:    path,
					Code:    SpecValidationCodeMissingRequiredField,
					Message: "form field \"" + ff.Name + "\" is required on " + formName + " but empty",
				})
			}
		}
	}

	// 3. Lists (container kind + @Min count on populated lists).
	for _, path := range sortedCopy(doc.ListPaths()) {
		res := refl.Resolve(path)
		if res == nil {
			errors = append(errors, dangling(path))
			continue
		}
		if res.Kind != SpecNodeKindList || res.Field == nil {
			errors = append(errors, SpecValidationError{
				Path:    path,
				Code:    SpecValidationCodeKindMismatch,
				Message: "expected a list but path resolves to " + res.Kind,
			})
			continue
		}
		if res.Field.Min != nil {
			count := doc.ListItemCount(path)
			if count < *res.Field.Min {
				errors = append(errors, SpecValidationError{
					Path:    path,
					Code:    SpecValidationCodeMinItems,
					Message: "list holds " + itoa(count) + " item(s) but requires at least " + itoa(*res.Field.Min),
				})
			}
		}
	}

	// 4. @OneOf/@Case closed choice (csmb6).
	//
	// The static tier checks the group is well formed; only here can we see which
	// case a document actually chose and whether the subsections it populated are
	// the ones that choice selects.
	errors = append(errors, validateOneOfInstances(refl, doc)...)

	// 5. Cross-registry references (csrb3).
	//
	// A reference form field holds an id that must already be declared by some
	// entry of a target registry. The static tier has checked the `refersTo`
	// targets are resolvable; only here can we see whether the id a document
	// actually wrote is one the document also declares.
	errors = append(errors, validateReferenceInstances(refl, doc)...)

	// 6. Stated counts (instance tier, vsctsa43).
	//
	// A form field declaring `countOf` states how many entries the document
	// holds; only the instance tier can count them.
	errors = append(errors, validateCountInstances(refl, doc)...)
	// 7. Derived values (instance tier, uamtc10).
	errors = append(errors, validateDerivedValues(refl, doc)...)

	// 8. Generation units (SOM §11.2 `units`, instance-tier phase 8): the ids a
	// section names must be declared, a section carrying units must route
	// something, and the register itself must be well-formed.
	errors = append(errors, validateGenerationUnits(refl, doc)...)

	// 9 and 10. The link checks of one document (`tom_specs_model_rules.md`
	// §9.7): phase 9 the derivations (@DerivedFrom, in dependency order),
	// phase 10 the links read against them (summaries, extracted links,
	// inverse ends, @SameAs copies). Phase 10 reads the values phase 9 derives
	// and a pending value is listed once for both, so the two report together,
	// as ValidateLinks returns them: sorted by path, then by code.
	errors = append(errors, ValidateLinks(model, doc)...)

	// 11. Embedded members (SOM §11.3 rule 7): each filled embedded content
	// leaf, in path order, parsed and checked against its schema as DocSpecs
	// checks it.
	errors = append(errors, validateEmbedded(model, refl, stored, schemas)...)

	// 12. Section ids named in prose (`danglingProseReference`): a `[ID]` or a
	// bare id of a registry the document reaches that names no section of it.
	errors = append(errors, validateProseReferences(refl, doc)...)

	// 13. The shape of a use case: its step numbers, its extensions' labels,
	// branch and resume steps (`useCaseStepNumbering`, `extensionLabelMismatch`,
	// `extensionTargetForeign`, `resumeStepMissing`).
	errors = append(errors, validateUseCases(refl, doc)...)

	// Last: review annotations (SOM §11.9.5): malformed, misplaced or duplicated
	// comment blocks, question blocks and inline marks. Findings, never parse
	// rejections — the rest of the document still validates.
	errors = append(errors, NewSpecReviewAnnotations(stored, "").Validate()...)

	// And the heading change ids (SOM §11.2 `changes`, SOM §11.9.5
	// `changesMalformed`), in path order.
	errors = append(errors, validateChanges(stored)...)

	return errors
}

// specHoldsReleaseChangeMarks reports whether a value of doc (content, form
// field or headline) holds a release change mark.
func specHoldsReleaseChangeMarks(doc *SpecDocument) bool {
	for _, p := range doc.ContentPaths() {
		if HasReleaseChangeMarks(doc.ContentOr(p)) {
			return true
		}
	}
	for _, p := range doc.FormPaths() {
		for _, f := range doc.FormFieldNames(p) {
			if HasReleaseChangeMarks(doc.FormFieldOr(p, f)) {
				return true
			}
		}
	}
	for _, p := range doc.HeadlinePaths() {
		if HasReleaseChangeMarks(doc.HeadlineOr(p)) {
			return true
		}
	}
	return false
}

// validateChanges is one `changesMalformed` per section whose heading change
// ids are not a list of distinct change items, naming the first problem.
func validateChanges(doc *SpecDocument) []SpecValidationError {
	var out []SpecValidationError
	for _, path := range doc.ChangesPaths() {
		items, _ := doc.Changes(path)
		if problem := ChangesProblem(items); problem != "" {
			out = append(out, SpecValidationError{
				Path: path, Code: SpecValidationCodeChangesMalformed,
				Message: "heading change ids \"" + JoinChanges(items) + "\": " + problem,
			})
		}
	}
	return out
}

// validateEmbedded is phase 11: the findings of every filled embedded content
// leaf of doc.
func validateEmbedded(model *SpecModel, refl *SpecReflection, doc *SpecDocument,
	schemas *SpecSchemaResolver) []SpecValidationError {
	var out []SpecValidationError
	for _, path := range sortedCopy(doc.ContentPaths()) {
		res := refl.Resolve(path)
		if res == nil || res.Kind != SpecNodeKindContent {
			continue
		}
		def := SpecEmbeddedContentOfField(res.Field)
		if def == nil {
			continue
		}
		if schemas == nil {
			schemas = NewSpecSchemaResolver(nil, "", nil)
		}
		for _, f := range CheckEmbeddedStored(doc.ContentOr(path), def, schemas,
			SpecEmbeddedSectionID(model, doc, path)) {
			out = append(out, SpecValidationError{Path: path, Code: f.Code, Message: f.Message, Line: f.Line})
		}
	}
	return out
}

// caseConstant returns the constant part of a qualified `EnumType.constant`
// @Case token (or the whole string when it is not qualified).
func caseConstant(token string) string {
	if dot := strings.Index(token, "."); dot >= 0 {
		return token[dot+1:]
	}
	return token
}

// documentSectionPaths returns every section-instance path present in doc: each
// stored value path plus all of its ancestor prefixes (a container's own
// discriminator form lives at `<container>/content`, so the container path is
// always a prefix of a populated path), sorted.
func documentSectionPaths(doc *SpecDocument) []string {
	seen := map[string]bool{}
	for _, group := range [][]string{
		doc.ContentPaths(), doc.FormPaths(), doc.ListPaths(), doc.HeadlinePaths(),
	} {
		for _, full := range group {
			segs := strings.Split(full, "/")
			buf := ""
			for i, seg := range segs {
				if i > 0 {
					buf += "/"
				}
				buf += seg
				seen[buf] = true
			}
		}
	}
	out := make([]string, 0, len(seen))
	for p := range seen {
		out = append(out, p)
	}
	sort.Strings(out)
	return out
}

// validateOneOfInstances is the instance-tier @OneOf/@Case check (csmb6): for
// every @OneOf container instance present in doc, verify the populated case
// subsections match the chosen discriminator value.
func validateOneOfInstances(refl *SpecReflection, doc *SpecDocument) []SpecValidationError {
	var errors []SpecValidationError

	for _, path := range documentSectionPaths(doc) {
		res := refl.Resolve(path)
		if res == nil || res.TargetClass == nil {
			continue
		}
		cls := res.TargetClass
		oneOf := cls.Annotation("OneOf")
		if oneOf == nil {
			continue
		}
		discriminator, _ := oneOf.Argument("discriminator").(string)
		if discriminator == "" {
			continue
		}

		// Read the chosen discriminator value from the container's own @Form.
		var formHolder *SpecField
		for _, f := range cls.Fields {
			if f.Kind != SpecFieldKindForm {
				continue
			}
			for _, ff := range f.FormFields {
				if ff.Name == discriminator {
					formHolder = f
					break
				}
			}
			if formHolder != nil {
				break
			}
		}
		if formHolder == nil {
			continue // static tier flagged the mismatch
		}
		// The discriminator is an enum: under review it reads as its old value.
		chosen := SomTypedReading(doc.FormFieldOr(path+"/"+refl.FieldSegment(formHolder), discriminator))
		if chosen == "" {
			continue // no case chosen yet
		}

		// Inspect each case-bound subsection: present + not-selected → mismatch.
		var presentForChosen []string
		for _, f := range cls.Fields {
			caseSet := map[string]bool{}
			for _, a := range f.Annotations {
				if a.Name != "Case" {
					continue
				}
				if v, ok := a.Argument("value").(string); ok {
					caseSet[caseConstant(v)] = true
				}
			}
			if len(caseSet) == 0 {
				continue // common subsection — always allowed
			}
			childPath := path + "/" + refl.FieldSegment(f)
			if !doc.HasValuesUnder(childPath) {
				continue
			}
			if caseSet[chosen] {
				presentForChosen = append(presentForChosen, f.Name)
				continue
			}
			cases := make([]string, 0, len(caseSet))
			for c := range caseSet {
				cases = append(cases, c)
			}
			sort.Strings(cases)
			errors = append(errors, SpecValidationError{
				Path: childPath,
				Code: SpecValidationCodeOneOfCaseMismatch,
				Message: "subsection \"" + f.Name + "\" is present but the chosen " +
					discriminator + "=\"" + chosen + "\" does not select it (cases: " +
					strings.Join(cases, ", ") + ")",
			})
		}
		if len(presentForChosen) > 1 {
			sort.Strings(presentForChosen)
			errors = append(errors, SpecValidationError{
				Path: path,
				Code: SpecValidationCodeOneOfCaseMismatch,
				Message: "chosen " + discriminator + "=\"" + chosen +
					"\" selects more than one populated subsection (" +
					strings.Join(presentForChosen, ", ") +
					") — at most one case subsection may be present",
			})
		}
	}

	return errors
}

// formInstance is one resolved form section: its path, the class it sits on, and
// its field.
type formInstance struct {
	path  string
	cls   *SpecClass
	field *SpecField
}

// validateReferenceInstances is the instance-tier cross-registry reference check
// (csrb3): every id written into a `refersTo` form field must be declared by some
// entry of one of its target registries *in this document*.
//
// The pass is two sweeps over the document's form sections, so it costs one extra
// walk rather than a resolve per reference:
//
//  1. Declare. Every form instance whose class carries @SectionId(X) and declares
//     form field `f` contributes its value of `f` to the registry key `X.f`. Every
//     item of a list whose element class carries @SectionId(X) additionally
//     contributes its *effective* section id — stored, else positional, see
//     EffectiveListItemSectionID — to the reserved key `X.@sectionId`. That second
//     half is what makes a registry keeping its id nowhere but the section id (a
//     functional requirement) referenceable at all.
//  2. Resolve. Every form instance holding a `refersTo` field checks its value
//     against those sets. A value naming several ids writes them comma-separated,
//     so each segment resolves independently.
//
// A value is valid when it resolves in *any* listed registry: some fields
// legitimately accept an id from more than one. An empty value is not a dangling
// reference — it means "not filled in yet".
//
// Cross-document references (csre2). A reference whose target registry the
// document's own root cannot reach is skipped rather than reported. Such a
// reference is a *cross-document* one and the registry it names is absent from
// the document by construction, not undeclared; see registryScope.
func validateReferenceInstances(refl *SpecReflection, doc *SpecDocument) []SpecValidationError {
	var errors []SpecValidationError
	scope := registryScope(refl, doc)

	// Resolve every form path once; both sweeps read the same resolutions.
	//
	// A form resolution names the form *field*, not a class — the section id a
	// registry key is written against belongs to the class the form sits on, so
	// the owner is resolved from the parent path.
	forms := resolvedForms(refl, doc)

	// 1. Declare.
	declared, headlines := referenceDeclarations(refl, doc, forms)

	// The aliases of a field's `@sectionId` registries (rule 8): computed over
	// the union of its targets, so a name two of them carry names neither.
	aliasCache := map[string]map[string]string{}
	aliasesOf := func(targets []string) map[string]string {
		key := strings.Join(targets, ",")
		if hit, ok := aliasCache[key]; ok {
			return hit
		}
		union := map[string]string{}
		for _, t := range targets {
			for id, headline := range headlines[t] {
				union[id] = headline
			}
		}
		hit := specReferenceAliases(union)
		aliasCache[key] = hit
		return hit
	}

	// 2. Resolve.
	for _, form := range forms {
		for _, ff := range form.field.FormFields {
			if len(ff.RefersTo) == 0 {
				continue
			}
			value := strings.TrimSpace(typedValue(doc.FormFieldOr(form.path, ff.Name), ff))
			if value == "" {
				continue
			}

			// One id, unless the field says it holds several. Decidable without
			// the registries, so it is checked before the scope test below.
			if !ff.Multiple {
				ids := []string{}
				for _, part := range strings.Split(value, ",") {
					if p := strings.TrimSpace(part); p != "" {
						ids = append(ids, p)
					}
				}
				if len(ids) > 1 {
					errors = append(errors, SpecValidationError{
						Path: form.path,
						Code: SpecValidationCodeMultipleReferences,
						Message: "form field \"" + ff.Name + "\" holds " +
							strconv.Itoa(len(ids)) + " references (" +
							strings.Join(ids, ", ") + ") but takes one",
					})
				}
			}

			// Every target must be in scope, not merely one of them: a disjunction
			// says the id may come from any of the listed registries, so one absent
			// registry is enough to make "no registry declares it" unsound.
			allInScope := true
			for _, target := range ff.RefersTo {
				if !scope[registrySectionID(target)] {
					allInScope = false
					break
				}
			}
			if !allInScope {
				continue
			}

			for _, segment := range strings.Split(value, ",") {
				id := strings.TrimSpace(segment)
				if id == "" {
					continue
				}
				resolves := false
				for _, target := range ff.RefersTo {
					if declared[target][id] {
						resolves = true
						break
					}
				}
				if !resolves {
					_, resolves = aliasesOf(ff.RefersTo)[id]
				}
				if resolves {
					continue
				}
				noun := "registries"
				if len(ff.RefersTo) == 1 {
					noun = "registry"
				}
				errors = append(errors, SpecValidationError{
					Path: form.path,
					Code: SpecValidationCodeDanglingReference,
					Message: "form field \"" + ff.Name + "\" references \"" + id +
						"\", which no entry of " + noun + " " +
						strings.Join(ff.RefersTo, ", ") + " declares",
				})
			}
		}
	}

	return errors
}

// validateCountInstances is the instance-tier stated-count check (vsctsa43):
// every non-empty value of a `countOf` form field must be a whole number equal
// to the number of entries the document holds.
//
// An *entry* is a list item whose element class carries @SectionId(X). A target
// `X` counts every such entry; `X.f=v` counts only the entries one of whose own
// forms — a form member of the entry, at `<item>/<member>` — holds `v` in form
// field `f`, and `X.f=a|b` those holding either alternative. A target is read as
// a SpecPlaceFilter. The count is the sum over the targets. As with the
// reference check, a target whose section id the document's root cannot reach —
// or that is no filter at all — makes the field undecidable here, so it is
// skipped rather than reported, and an empty value is completeness, not a count.
func validateCountInstances(refl *SpecReflection, doc *SpecDocument) []SpecValidationError {
	forms := resolvedForms(refl, doc)
	anyCount := false
	for _, form := range forms {
		for _, ff := range form.field.FormFields {
			if len(ff.CountOf) > 0 {
				anyCount = true
			}
		}
	}
	if !anyCount {
		return nil
	}
	scope := registryScope(refl, doc)

	// Every entry, by its class's section id, with the form values its own form
	// members hold.
	entriesByID := map[string][]string{}
	for _, listPath := range sortedCopy(doc.ListPaths()) {
		for _, item := range doc.ListItems(listPath) {
			res := refl.Resolve(item)
			if res == nil || res.TargetClass == nil || res.TargetClass.SectionID == "" {
				continue
			}
			id := res.TargetClass.SectionID
			entriesByID[id] = append(entriesByID[id], item)
		}
	}
	valuesByItem := map[string]map[string]map[string]bool{}
	for _, path := range doc.FormPaths() {
		slash := strings.LastIndex(path, "/")
		if slash <= 0 {
			continue
		}
		owner := path[:slash]
		res := refl.Resolve(path)
		if res == nil || res.Field == nil {
			continue
		}
		for _, ff := range res.Field.FormFields {
			v := strings.TrimSpace(typedValue(doc.FormFieldOr(path, ff.Name), ff))
			if v == "" {
				continue
			}
			if valuesByItem[owner] == nil {
				valuesByItem[owner] = map[string]map[string]bool{}
			}
			if valuesByItem[owner][ff.Name] == nil {
				valuesByItem[owner][ff.Name] = map[string]bool{}
			}
			valuesByItem[owner][ff.Name][v] = true
		}
	}

	// A target written `./…` counts only the entries beneath owner, the section
	// holding the form, one written `../…` those beneath its parent; any other
	// target counts the whole document. `X.f=a|b` counts the entries whose `f`
	// holds one of the alternatives.
	countTarget := func(target *SpecPlaceFilter, owner string) int {
		n := 0
		within, inScope := target.Within(owner)
		for _, item := range entriesByID[target.SectionID] {
			if inScope && !strings.HasPrefix(item, within+"/") {
				continue
			}
			if target.Field != "" && !target.matchesSet(valuesByItem[item][target.Field]) {
				continue
			}
			n++
		}
		return n
	}

	var errors []SpecValidationError
	for _, form := range forms {
		for _, ff := range form.field.FormFields {
			if len(ff.CountOf) == 0 {
				continue
			}
			stated := strings.TrimSpace(typedValue(doc.FormFieldOr(form.path, ff.Name), ff))
			if stated == "" {
				continue
			}
			// A target that is no filter, or whose entries the root cannot
			// reach, makes the count undecidable here: skipped, never reported.
			filters, ok := countFilters(ff.CountOf, scope)
			if !ok {
				continue
			}
			owner := form.path[:strings.LastIndex(form.path, "/")]
			counted := 0
			for _, target := range filters {
				counted += countTarget(target, owner)
			}
			targets := strings.Join(ff.CountOf, " + ")
			countedText := strconv.Itoa(counted)
			if !isWholeNumber(stated) {
				errors = append(errors, SpecValidationError{
					Path: form.path,
					Code: SpecValidationCodeCountMismatch,
					Message: "form field \"" + ff.Name + "\" states \"" + stated +
						"\", which is not a whole number — it counts " + targets +
						", of which the document holds " + countedText,
				})
			} else if n, err := strconv.Atoi(stated); err != nil || n != counted {
				// A digit string too large for an int cannot equal any count.
				errors = append(errors, SpecValidationError{
					Path: form.path,
					Code: SpecValidationCodeCountMismatch,
					Message: "form field \"" + ff.Name + "\" states " + stated +
						", but the document holds " + countedText +
						" (counting " + targets + ")",
				})
			}
		}
	}
	return errors
}

// isWholeNumber reports whether s is one or more ASCII digits — the reference's
// `^[0-9]+$`.
func isWholeNumber(s string) bool {
	if s == "" {
		return false
	}
	for i := 0; i < len(s); i++ {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return true
}

// countFilters reads every `countOf` target as a SpecPlaceFilter (`../…`
// included, TryParseSpecPlaceCountFilter); ok=false
// when one is no filter or names entries the document's root cannot reach
// (scope), which makes the count undecidable.
func countFilters(countOf []string, scope map[string]bool) ([]*SpecPlaceFilter, bool) {
	filters := make([]*SpecPlaceFilter, 0, len(countOf))
	for _, t := range countOf {
		f := TryParseSpecPlaceCountFilter(t)
		if f == nil || !scope[registrySectionID(f.SectionID)] {
			return nil, false
		}
		filters = append(filters, f)
	}
	return filters, true
}

// typedValue is a form field's value as the instance tier reads it: a typed
// value (an enum, `int`, `double`, `num`, `bool`) or a reference (`refersTo`)
// holding inline marks reads as its old value (SOM §11.9.3); any other value
// as stored.
func typedValue(raw string, spec *FormFieldSpec) string {
	if SomIsTypedField(spec.Type, spec.EnumValues) || len(spec.RefersTo) > 0 {
		return SomTypedReading(raw)
	}
	return raw
}

// validateDerivedValues is the instance-tier derived-value check (uamtc10): a
// `productOf` field must hold the product of its operands, and a `rankOf` field
// must rank the instances of its form by their score, highest first.
//
// Operands. A plain operand is a field of the same form; `F.x` is field `x` of
// the form `F` beside it, at `<owner>/F` where `<owner>` is the section holding
// this form. A numeric operand contributes its number, an enum operand its
// 1-based position among the enum's values. When the value or any operand is
// empty — or an operand is unreadable, which other checks report — the product
// is undecidable and is skipped; a stated value that is no number at all is
// still reported.
//
// Precision. The stated number is held to the precision it is written in: `2.8`
// matches 0.7 × 4.0, and `15` matches 3 × 5, but `2.9` does not.
//
// Ranks. Over every instance of the same form whose rank and score are both
// filled, the ranks must be the whole numbers 1 to n, each once, and an
// instance may not rank below one that scores lower. Equal scores take their
// ranks in any order. Each offending instance is reported once.
func validateDerivedValues(refl *SpecReflection, doc *SpecDocument) []SpecValidationError {
	forms := resolvedForms(refl, doc)
	anyDerived := false
	for _, form := range forms {
		for _, ff := range form.field.FormFields {
			if len(ff.ProductOf) > 0 || ff.RankOf != "" {
				anyDerived = true
			}
		}
	}
	if !anyDerived {
		return nil
	}

	// The number a filled form field contributes, or ok=false when it is empty
	// or unreadable.
	numberOf := func(formPath string, spec *FormFieldSpec) (float64, bool) {
		v := strings.TrimSpace(typedValue(doc.FormFieldOr(formPath, spec.Name), spec))
		if v == "" {
			return 0, false
		}
		if len(spec.EnumValues) > 0 {
			for i, e := range spec.EnumValues {
				if e == v {
					return float64(i + 1), true
				}
			}
			return 0, false
		}
		if !isDecimalNumber(v) {
			return 0, false
		}
		f, err := strconv.ParseFloat(v, 64)
		if err != nil {
			return 0, false
		}
		return f, true
	}

	// The spec of field name on the form at path, or nil.
	specAt := func(path, name string) *FormFieldSpec {
		res := refl.Resolve(path)
		if res == nil || res.Kind != SpecNodeKindForm || res.Field == nil {
			return nil
		}
		for i := range res.Field.FormFields {
			if res.Field.FormFields[i].Name == name {
				return res.Field.FormFields[i]
			}
		}
		return nil
	}

	type rankedEntry struct {
		path, name, stated string
		score              float64
	}
	ranked := map[string][]rankedEntry{}
	var rankedOrder []string

	var errors []SpecValidationError
	for _, form := range forms {
		owner := form.path[:strings.LastIndex(form.path, "/")]
		for i := range form.field.FormFields {
			ff := form.field.FormFields[i]
			if len(ff.ProductOf) > 0 {
				stated := strings.TrimSpace(typedValue(doc.FormFieldOr(form.path, ff.Name), ff))
				if stated != "" {
					product := 1.0
					decidable := true
					for _, operand := range ff.ProductOf {
						path, name := form.path, operand
						if dot := strings.Index(operand, "."); dot >= 0 {
							path = owner + "/" + operand[:dot]
							name = operand[dot+1:]
						}
						spec := specAt(path, name)
						if spec == nil {
							decidable = false
							break
						}
						n, ok := numberOf(path, spec)
						if !ok {
							decidable = false
							break
						}
						product *= n
					}
					operands := strings.Join(ff.ProductOf, " × ")
					if !isDecimalNumber(stated) {
						errors = append(errors, SpecValidationError{
							Path: form.path,
							Code: SpecValidationCodeDerivedValueMismatch,
							Message: "form field \"" + ff.Name + "\" states \"" + stated +
								"\", which is not a number — it is the product " + operands,
						})
					} else if decidable {
						decimals := 0
						if dot := strings.Index(stated, "."); dot >= 0 {
							decimals = len(stated) - dot - 1
						}
						tolerance := 0.5*pow10(-decimals) + 1e-9
						value, _ := strconv.ParseFloat(stated, 64)
						if math.Abs(value-product) > tolerance {
							errors = append(errors, SpecValidationError{
								Path: form.path,
								Code: SpecValidationCodeDerivedValueMismatch,
								Message: "form field \"" + ff.Name + "\" states " + stated +
									", but " + operands + " gives " + formatNumber(product),
							})
						}
					}
				}
			}
			if ff.RankOf != "" {
				stated := strings.TrimSpace(typedValue(doc.FormFieldOr(form.path, ff.Name), ff))
				scoreSpec := specAt(form.path, ff.RankOf)
				if stated != "" && scoreSpec != nil {
					if score, ok := numberOf(form.path, scoreSpec); ok {
						key := form.cls.Name + "#" + form.field.Name + "#" + ff.Name
						if _, seen := ranked[key]; !seen {
							rankedOrder = append(rankedOrder, key)
						}
						ranked[key] = append(ranked[key], rankedEntry{
							path: form.path, name: ff.Name, stated: stated, score: score,
						})
					}
				}
			}
		}
	}

	for _, key := range rankedOrder {
		group := ranked[key]
		n := len(group)
		rankOf := map[string]int{}
		seen := map[int]int{}
		for _, e := range group {
			if !isWholeNumber(e.stated) {
				continue
			}
			r, err := strconv.Atoi(e.stated)
			if err != nil {
				// Too large for an int: out of range either way.
				r = n + 1
			}
			rankOf[e.path] = r
			seen[r]++
		}
		for _, e := range group {
			r, valid := rankOf[e.path]
			problem := ""
			if !valid {
				problem = "states \"" + e.stated + "\", which is not a whole number"
			} else if r < 1 || r > n || seen[r] > 1 {
				problem = "states rank " + strconv.Itoa(r) + ", but the " + strconv.Itoa(n) +
					" ranked entries take the ranks 1 to " + strconv.Itoa(n) + ", each once"
			} else {
				for _, o := range group {
					ro, ok := rankOf[o.path]
					if ok && o.score < e.score && ro < r {
						problem = "ranks " + strconv.Itoa(r) + " with score " + formatNumber(e.score) +
							", below an entry ranked " + strconv.Itoa(ro) +
							" with the lower score " + formatNumber(o.score)
						break
					}
				}
			}
			if problem != "" {
				errors = append(errors, SpecValidationError{
					Path:    e.path,
					Code:    SpecValidationCodeDerivedValueMismatch,
					Message: "form field \"" + e.name + "\" " + problem,
				})
			}
		}
	}
	// Like every phase's group, the findings are ordered by path; the sort is
	// stable, so a path's own findings keep the order they were found in.
	sort.SliceStable(errors, func(i, j int) bool { return errors[i].Path < errors[j].Path })
	return errors
}

// validateGenerationUnits is the instance-tier generation-unit check (SOM
// §11.2, phase 8).
//
// A **generation-unit entry** is a list item whose class carries
// `@NoArtifact(generation)` and declares a form field `unitId`; a **mapping**
// is a list item whose class carries `@NoArtifact(generation)` and declares a
// form field `area`; an **emitter** is such a list item declaring a form field
// `emitter`. All three are recognised by these facts, never by class name.
// Entries and mappings are visited in sorted list-path order, each list's
// items in their stored order — that order decides which of two entries
// declaring one `unitId` is "the second". An entry or mapping whose form holds
// no value at all is absence (an item just added), not a finding.
//
// Findings, all at the list item's path for the register and at the section's
// path for `units`: `duplicateUnitId`, `unitBuildsNothing`,
// `unitAreaMalformed`, `unitEmitterUnknown`, then per section carrying `units` one `unknownUnit` per
// undeclared id (in the order written) and `unitsUnrouted`. The group is
// sorted by path, stably, like every phase's.
func validateGenerationUnits(refl *SpecReflection, doc *SpecDocument) []SpecValidationError {
	var errors []SpecValidationError
	declared := map[string]bool{}
	for _, listPath := range sortedCopy(doc.ListPaths()) {
		for _, item := range doc.ListItems(listPath) {
			res := refl.Resolve(item)
			if res == nil || res.TargetClass == nil {
				continue
			}
			cls := res.TargetClass
			if na := cls.NoArtifact(); na == nil || na.Reason != "generation" {
				continue
			}

			if unitForm := formDeclaring(cls, "unitId"); unitForm != nil {
				formPath := SpecPathJoin(item, refl.FieldSegment(unitForm))
				value := func(f string) string {
					return strings.TrimSpace(doc.FormFieldOr(formPath, f))
				}
				if len(doc.FormFieldNames(formPath)) > 0 {
					id := value("unitId")
					if id != "" {
						if declared[id] {
							errors = append(errors, SpecValidationError{
								Path:    item,
								Code:    SpecValidationCodeDuplicateUnitID,
								Message: "generation unit \"" + id + "\" is declared twice",
							})
						}
						declared[id] = true
					}
					if value("deploymentTarget") == "" && value("component") == "" {
						errors = append(errors, SpecValidationError{
							Path: item,
							Code: SpecValidationCodeUnitBuildsNothing,
							Message: "generation unit \"" + id + "\" builds neither a " +
								"deploymentTarget nor a component",
						})
					}
				}
			}

			if areaForm := formDeclaring(cls, "area"); areaForm != nil {
				formPath := SpecPathJoin(item, refl.FieldSegment(areaForm))
				area := strings.TrimSpace(doc.FormFieldOr(formPath, "area"))
				if area != "" && !unitAreaCodeRE.MatchString(area) {
					errors = append(errors, SpecValidationError{
						Path:    item,
						Code:    SpecValidationCodeUnitAreaMalformed,
						Message: "mapping area \"" + area + "\" is not an area code (CE-…)",
					})
				}
			}

			if emitterForm := formDeclaring(cls, "emitter"); emitterForm != nil {
				formPath := SpecPathJoin(item, refl.FieldSegment(emitterForm))
				emitter := strings.TrimSpace(doc.FormFieldOr(formPath, "emitter"))
				if emitter != "" && !specIsStandardEmitter(emitter) {
					errors = append(errors, SpecValidationError{
						Path: item,
						Code: SpecValidationCodeUnitEmitterUnknown,
						Message: "emitter \"" + emitter + "\" is no standard emitter (" +
							strings.Join(SpecStandardEmitters, ", ") + ")",
					})
				}
			}
		}
	}

	for _, path := range sortedCopy(doc.UnitsPaths()) {
		for _, id := range cseSplitUnits(doc.UnitsOr(path)) {
			if !declared[id] {
				errors = append(errors, SpecValidationError{
					Path:    path,
					Code:    SpecValidationCodeUnknownUnit,
					Message: "units names \"" + id + "\", which no generation unit declares",
				})
			}
		}
		if res := refl.Resolve(path); res != nil && !routesToCodeSpecs(refl, res) {
			errors = append(errors, SpecValidationError{
				Path:    path,
				Code:    SpecValidationCodeUnitsUnrouted,
				Message: "units is set on a section that routes nothing to CodeSpecs",
			})
		}
	}

	sort.SliceStable(errors, func(i, j int) bool { return errors[i].Path < errors[j].Path })
	return errors
}

// unitAreaCodeRE is `CE-` followed by one or more capital letters — the
// area-code shape.
var unitAreaCodeRE = regexp.MustCompile(`^CE-[A-Z]+$`)

// formDeclaring returns the form field of cls that declares a form field named
// name, or nil.
func formDeclaring(cls *SpecClass, name string) *SpecField {
	for _, f := range cls.Fields {
		if f.Kind != SpecFieldKindForm {
			continue
		}
		for _, ff := range f.FormFields {
			if ff.Name == name {
				return f
			}
		}
	}
	return nil
}

// routesToCodeSpecs reports whether the section res resolves to routes
// anything to CodeSpecs — the `unitsUnrouted` test.
//
// A class *routes* when it carries `@CodeSpecKind` or declares a field that
// carries one (a field-level override routes that field's values). A class node
// (root, section, complex, complex list item) routes when any class reachable
// from its class (SpecReflection.ReachableClassNames, itself included) routes.
// Any other node (a content, scalar or enum leaf, a form, a list, a scalar list
// item) routes when its field carries `@CodeSpecKind`, when the class declaring
// it — the class at the parent path — carries one, or when it is a list of
// complex items some class reachable from whose element class routes.
func routesToCodeSpecs(refl *SpecReflection, res *SpecResolution) bool {
	routes := func(name string) bool {
		cls := refl.ClassNamed(name)
		if cls == nil {
			return false
		}
		if cls.CodeSpecKind() != nil {
			return true
		}
		for _, f := range cls.Fields {
			if f.CodeSpecKind() != nil {
				return true
			}
		}
		return false
	}
	reachRoutes := func(typeName string) bool {
		for name := range refl.ReachableClassNames(typeName) {
			if routes(name) {
				return true
			}
		}
		return false
	}

	if res.TargetClass != nil {
		return reachRoutes(res.TargetClass.Name)
	}
	field := res.Field
	if field == nil {
		return false
	}
	if field.CodeSpecKind() != nil {
		return true
	}
	if slash := strings.LastIndex(res.Path, "/"); slash > 0 {
		if owner := refl.Resolve(res.Path[:slash]); owner != nil &&
			owner.TargetClass != nil && owner.TargetClass.CodeSpecKind() != nil {
			return true
		}
	}
	return field.Kind == SpecFieldKindList && field.ElementIsComplex &&
		field.ElementType != "" && reachRoutes(field.ElementType)
}

// isDecimalNumber reports whether s matches the reference's
// `^-?[0-9]+(\.[0-9]+)?$`.
func isDecimalNumber(s string) bool {
	s = strings.TrimPrefix(s, "-")
	intPart, frac, hasDot := strings.Cut(s, ".")
	if !isWholeNumber(intPart) {
		return false
	}
	return !hasDot || isWholeNumber(frac)
}

// pow10 returns 10^exponent by repeated multiplication, as the reference does.
func pow10(exponent int) float64 {
	v := 1.0
	abs := exponent
	if abs < 0 {
		abs = -abs
	}
	for i := 0; i < abs; i++ {
		v *= 10
	}
	if exponent < 0 {
		return 1 / v
	}
	return v
}

// formatNumber renders a whole number without a fraction, any other number in
// its shortest form.
func formatNumber(v float64) string {
	if v == math.Round(v) && math.Abs(v) < 1e15 {
		return strconv.FormatInt(int64(v), 10)
	}
	return strconv.FormatFloat(v, 'g', -1, 64)
}

// resolvedForms returns every form instance in doc with its field and the class
// it sits on, in path order — the shape both the reference and the count check
// sweep.
func resolvedForms(refl *SpecReflection, doc *SpecDocument) []formInstance {
	var forms []formInstance
	for _, path := range sortedCopy(doc.FormPaths()) {
		res := refl.Resolve(path)
		if res == nil || res.Kind != SpecNodeKindForm || res.Field == nil {
			continue
		}
		slash := strings.LastIndex(path, "/")
		if slash <= 0 {
			continue
		}
		owner := refl.Resolve(path[:slash])
		if owner == nil || owner.TargetClass == nil {
			continue
		}
		forms = append(forms, formInstance{path: path, cls: owner.TargetClass, field: res.Field})
	}
	return forms
}

// SpecDeprecatedField is one filled form field the model declares deprecated
// (`Field.deprecated`).
type SpecDeprecatedField struct {
	// Path is the form's document path.
	Path string
	// Field is the form field's name.
	Field string
	// Value is the value the document holds in it.
	Value string
	// Reason is why the field is deprecated and where its value belongs now.
	Reason string
}

func (f SpecDeprecatedField) String() string {
	return "[deprecatedField] " + f.Path + " " + f.Field + ": " + f.Reason
}

// DeprecatedFieldFindings returns the filled form fields of doc that model
// declares deprecated, in path order, then field order.
//
// A warning, never a finding of ValidateDocument: a document written before a
// field was deprecated stays valid until it is migrated, and the writers refuse
// new values (SpecEditor.SetFormValue), so the list only shrinks.
func DeprecatedFieldFindings(model *SpecModel, doc *SpecDocument) []SpecDeprecatedField {
	refl := NewSpecReflection(model)
	out := []SpecDeprecatedField{}
	for _, form := range resolvedForms(refl, doc) {
		for _, ff := range form.field.FormFields {
			if ff.Deprecated == "" {
				continue
			}
			value, ok := doc.FormField(form.path, ff.Name)
			if !ok || value == "" {
				continue
			}
			out = append(out, SpecDeprecatedField{
				Path:   form.path,
				Field:  ff.Name,
				Value:  value,
				Reason: ff.Deprecated,
			})
		}
	}
	return out
}

// SpecPreambleProse is one form whose preamble holds prose (SOM §11.4 rule 7).
type SpecPreambleProse struct {
	// Path is the form's document path.
	Path string
	// Text is the preamble's prose: its review annotations left out
	// (StripAnnotationsText), trimmed.
	Text string
}

func (f SpecPreambleProse) String() string {
	return "[preambleProse] " + f.Path + ": " + f.Text
}

// PreambleProseFindings returns the forms of doc whose preamble holds text
// once its review annotations are left out, in path order.
//
// A warning, never a finding of ValidateDocument: prose in a preamble is
// legal; the warning says the form says more than its fields. A preamble
// holding only annotations, and text that is no form's preamble (a content
// value, a section's body), are never listed.
func PreambleProseFindings(model *SpecModel, doc *SpecDocument) []SpecPreambleProse {
	refl := NewSpecReflection(model)
	out := []SpecPreambleProse{}
	for _, path := range doc.SortedContentPaths() {
		res := refl.Resolve(path)
		if res == nil || res.Kind != SpecNodeKindForm {
			continue
		}
		content, _ := doc.Content(path)
		text := strings.TrimSpace(StripAnnotationsText(content))
		if text == "" {
			continue
		}
		out = append(out, SpecPreambleProse{Path: path, Text: text})
	}
	return out
}

// referenceDeclarations is what doc declares for the reference check: per
// registry key (`<SECTIONID>.<formField>` or `<SECTIONID>.@sectionId`) the ids
// its entries carry, and per `@sectionId` key the headline of each entry (the
// source of the references by name, rule 8); forms are doc's resolved forms.
// The instance tier resolves a document's references against its own; the
// document-set check against those of every document of the set.
func referenceDeclarations(refl *SpecReflection, doc *SpecDocument, forms []formInstance) (map[string]map[string]bool, map[string]map[string]string) {
	declared := map[string]map[string]bool{}
	declare := func(key, value string) {
		if declared[key] == nil {
			declared[key] = map[string]bool{}
		}
		declared[key][value] = true
	}
	// The headlines of the entries of each `@sectionId` registry: id → headline.
	headlines := map[string]map[string]string{}
	for _, form := range forms {
		if form.cls.SectionID == "" {
			continue
		}
		for _, ff := range form.field.FormFields {
			value := strings.TrimSpace(typedValue(doc.FormFieldOr(form.path, ff.Name), ff))
			if value == "" {
				continue
			}
			declare(form.cls.SectionID+"."+ff.Name, value)
		}
	}

	// 1b. Declare the per-item section ids under the reserved `@sectionId` slot.
	// The key is the *element class's* section id, not the `-LST` container's: a
	// target names the entry, so `FRE.@sectionId` reads as "an id of some
	// functional-requirement entry".
	for _, listPath := range sortedCopy(doc.ListPaths()) {
		listRes := refl.Resolve(listPath)
		pattern := ""
		stem := ""
		if listRes != nil && listRes.Field != nil {
			pattern = listRes.Field.SectionIDPattern
			stem = listRes.Field.Name
		}
		if stem == "" {
			segs := strings.Split(listPath, "/")
			stem = segs[len(segs)-1]
		}
		for i, itemPath := range doc.ListItems(listPath) {
			itemRes := refl.Resolve(itemPath)
			if itemRes == nil || itemRes.TargetClass == nil || itemRes.TargetClass.SectionID == "" {
				continue
			}
			storedID, hasStored := doc.ItemSectionID(itemPath)
			key := itemRes.TargetClass.SectionID + "." + KSectionIDSlot
			id := EffectiveListItemSectionID(storedID, hasStored, pattern, i+1, stem)
			declare(key, id)
			if headlines[key] == nil {
				headlines[key] = map[string]string{}
			}
			headlines[key][id] = ApplyInlineMarksText(doc.HeadlineOr(itemPath), false)
		}
	}

	return declared, headlines
}

// specReferenceValue is one filled reference field of a document: the form's
// path, its field and its value as the reference check reads it.
type specReferenceValue struct {
	path  string
	field *FormFieldSpec
	value string
}

// specReferenceValues is every filled reference (`refersTo`) form field of
// doc, in path order.
func specReferenceValues(refl *SpecReflection, doc *SpecDocument) []specReferenceValue {
	var out []specReferenceValue
	for _, form := range resolvedForms(refl, doc) {
		for _, ff := range form.field.FormFields {
			if len(ff.RefersTo) == 0 {
				continue
			}
			v := typedValue(doc.FormFieldOr(form.path, ff.Name), ff)
			if strings.TrimSpace(v) == "" {
				continue
			}
			out = append(out, specReferenceValue{path: form.path, field: ff, value: v})
		}
	}
	return out
}

// registrySectionID returns the section id part of a registry key written
// `<SECTIONID>.<slot>`. A key with no dot is malformed — the static tier reports
// it — and is treated whole here so it simply fails to match any section id.
func registrySectionID(target string) string {
	dot := strings.Index(target, ".")
	if dot <= 0 {
		return target
	}
	return target[:dot]
}

// registryScope returns the registry section ids that are *in scope* for doc: the
// @SectionId of every class reachable from a document root the document actually
// uses (csre2).
//
// A `refersTo` target names its registry by section id, and a document can only
// ever declare entries of registries its own root reaches. Anything outside this
// set is absent from the document by construction — which is precisely the case
// the dangling-reference check must not call an error.
//
// The roots are read off the document rather than passed in: every path begins
// with its root's segment, so the document already says which root(s) it belongs
// to. A document spanning several roots contributes the union.
func registryScope(refl *SpecReflection, doc *SpecDocument) map[string]bool {
	ids := map[string]bool{}
	for rootType := range documentRootTypes(refl, doc) {
		for name := range refl.ReachableClassNames(rootType) {
			if cls := refl.ClassNamed(name); cls != nil && cls.SectionID != "" {
				ids[cls.SectionID] = true
			}
		}
	}
	return ids
}

// documentRootTypes returns the root types doc uses: the root of every path's
// first segment.
func documentRootTypes(refl *SpecReflection, doc *SpecDocument) map[string]bool {
	rootTypes := map[string]bool{}
	for _, group := range [][]string{
		doc.ContentPaths(), doc.FormPaths(), doc.ListPaths(), doc.HeadlinePaths(),
	} {
		for _, path := range group {
			segment := path
			if slash := strings.Index(path, "/"); slash >= 0 {
				segment = path[:slash]
			}
			if root := refl.RootForSegment(segment); root != nil {
				rootTypes[root.Type] = true
			}
		}
	}
	return rootTypes
}

// SpecDerivedNumber is one derived number SpecDerivedNumbers computes: the
// value the form field Field of the form at Path should hold.
type SpecDerivedNumber struct {
	Path  string
	Field string
	Value string
}

// SpecDerivedNumbers returns the value every derived number of doc should
// hold, by the rules the instance tier checks (`countOf`, `productOf`,
// `rankOf`): one entry per form field whose value is decidable, whether it is
// filled or not. With readProposed, values holding pending marks are read with
// the marks accepted (the proposal `deriveFields` writes in a document under
// review), else with them rejected. `deriveFields` writes these (step 3).
func SpecDerivedNumbers(model *SpecModel, doc *SpecDocument, readProposed bool) []SpecDerivedNumber {
	refl := NewSpecReflection(model)
	forms := resolvedForms(refl, doc)

	// read is the trimmed value, ok=false when the form holds no such field.
	read := func(path string, ff *FormFieldSpec) (string, bool) {
		raw, ok := doc.FormField(path, ff.Name)
		if !ok {
			return "", false
		}
		if !strings.Contains(raw, "{") {
			return strings.TrimSpace(raw), true
		}
		return strings.TrimSpace(ApplyInlineMarksText(raw, readProposed)), true
	}

	out := []SpecDerivedNumber{}

	// countOf.
	scope := registryScope(refl, doc)
	entriesByID := map[string][]string{}
	for _, listPath := range sortedCopy(doc.ListPaths()) {
		for _, item := range doc.ListItems(listPath) {
			r := refl.Resolve(item)
			if r == nil || r.TargetClass == nil || r.TargetClass.SectionID == "" {
				continue
			}
			id := r.TargetClass.SectionID
			entriesByID[id] = append(entriesByID[id], item)
		}
	}
	valuesByItem := map[string]map[string]map[string]bool{}
	for _, path := range doc.FormPaths() {
		slash := strings.LastIndex(path, "/")
		if slash <= 0 {
			continue
		}
		res := refl.Resolve(path)
		if res == nil || res.Field == nil {
			continue
		}
		for _, ff := range res.Field.FormFields {
			v, _ := read(path, ff)
			if v == "" {
				continue
			}
			owner := path[:slash]
			if valuesByItem[owner] == nil {
				valuesByItem[owner] = map[string]map[string]bool{}
			}
			if valuesByItem[owner][ff.Name] == nil {
				valuesByItem[owner][ff.Name] = map[string]bool{}
			}
			valuesByItem[owner][ff.Name][v] = true
		}
	}
	for _, form := range forms {
		owner := form.path[:strings.LastIndex(form.path, "/")]
		for _, ff := range form.field.FormFields {
			if len(ff.CountOf) == 0 {
				continue
			}
			targets, ok := countFilters(ff.CountOf, scope)
			if !ok {
				continue
			}
			counted := 0
			for _, t := range targets {
				within, inScope := t.Within(owner)
				for _, item := range entriesByID[t.SectionID] {
					if inScope && !strings.HasPrefix(item, within+"/") {
						continue
					}
					if t.Field != "" && !t.matchesSet(valuesByItem[item][t.Field]) {
						continue
					}
					counted++
				}
			}
			out = append(out, SpecDerivedNumber{Path: form.path, Field: ff.Name, Value: strconv.Itoa(counted)})
		}
	}

	// productOf, then rankOf over the products just derived.
	products := map[string]float64{}
	// The fraction digits each product carries: the sum of its operands', so
	// a product of decimals is written exactly (0.7 × 3 = 2.1, never
	// 2.0999999999999996).
	productDigits := map[string]int{}
	digitsOf := func(text string) int {
		dot := strings.Index(text, ".")
		if dot < 0 {
			return 0
		}
		return len(text) - dot - 1
	}
	specAt := func(path, name string) *FormFieldSpec {
		res := refl.Resolve(path)
		if res == nil || res.Kind != SpecNodeKindForm || res.Field == nil {
			return nil
		}
		for _, ff := range res.Field.FormFields {
			if ff.Name == name {
				return ff
			}
		}
		return nil
	}
	numberOf := func(path string, spec *FormFieldSpec) (float64, bool) {
		if derived, ok := products[path+"#"+spec.Name]; ok {
			return derived, true
		}
		v, _ := read(path, spec)
		if v == "" {
			return 0, false
		}
		if len(spec.EnumValues) > 0 {
			for i, e := range spec.EnumValues {
				if e == v {
					return float64(i + 1), true
				}
			}
			return 0, false
		}
		if !isDecimalNumber(v) {
			return 0, false
		}
		f, err := strconv.ParseFloat(v, 64)
		return f, err == nil
	}

	// fractionDigitsOf is the fraction digits of the operand spec at path (0
	// for an enum).
	fractionDigitsOf := func(path string, spec *FormFieldSpec) int {
		if derived, ok := productDigits[path+"#"+spec.Name]; ok {
			return derived
		}
		if len(spec.EnumValues) > 0 {
			return 0
		}
		v, _ := read(path, spec)
		return digitsOf(v)
	}

	for _, form := range forms {
		owner := form.path[:strings.LastIndex(form.path, "/")]
		for _, ff := range form.field.FormFields {
			if len(ff.ProductOf) == 0 {
				continue
			}
			product := 1.0
			digits := 0
			decidable := true
			for _, operand := range ff.ProductOf {
				path, name := form.path, operand
				if dot := strings.Index(operand, "."); dot >= 0 {
					path = owner + "/" + operand[:dot]
					name = operand[dot+1:]
				}
				spec := specAt(path, name)
				if spec == nil {
					decidable = false
					break
				}
				n, ok := numberOf(path, spec)
				if !ok {
					decidable = false
					break
				}
				product *= n
				digits += fractionDigitsOf(path, spec)
			}
			if !decidable {
				continue
			}
			if digits > 15 {
				digits = 15
			}
			product = specToFixed(product, digits)
			products[form.path+"#"+ff.Name] = product
			productDigits[form.path+"#"+ff.Name] = digits
			// Written as the field's type writes it (`3.0` in a double).
			var text string
			switch base := SomScalarBase(ff.Type); {
			case base == "double":
				text = SomFormatDouble(product)
			case base == "int" && product == math.Round(product):
				text = strconv.FormatInt(int64(math.Round(product)), 10)
			default:
				text = formatNumber(product)
			}
			out = append(out, SpecDerivedNumber{Path: form.path, Field: ff.Name, Value: text})
		}
	}

	type rankEntry struct {
		path, name string
		score      float64
		had        int
		hasHad     bool
	}
	groups := map[string][]rankEntry{}
	var groupOrder []string
	for _, form := range forms {
		for _, ff := range form.field.FormFields {
			if ff.RankOf == "" {
				continue
			}
			scoreSpec := specAt(form.path, ff.RankOf)
			if scoreSpec == nil {
				continue
			}
			score, ok := numberOf(form.path, scoreSpec)
			if !ok {
				continue
			}
			hadText, _ := read(form.path, ff)
			e := rankEntry{path: form.path, name: ff.Name, score: score}
			if intText.MatchString(hadText) {
				if n, err := strconv.Atoi(strings.TrimPrefix(hadText, "+")); err == nil {
					e.had, e.hasHad = n, true
				}
			}
			key := form.cls.Name + "#" + form.field.Name + "#" + ff.Name
			if _, seen := groups[key]; !seen {
				groupOrder = append(groupOrder, key)
			}
			groups[key] = append(groups[key], e)
		}
	}
	for _, key := range groupOrder {
		group := append([]rankEntry{}, groups[key]...)
		// Highest score first; equal scores keep the order their ranks give
		// (the rule leaves it open), then path order.
		hadKey := func(e rankEntry) int {
			if e.hasHad {
				return e.had
			}
			return 1 << 30
		}
		sort.SliceStable(group, func(i, j int) bool {
			a, b := group[i], group[j]
			if a.score != b.score {
				return a.score > b.score
			}
			if hadKey(a) != hadKey(b) {
				return hadKey(a) < hadKey(b)
			}
			return a.path < b.path
		})
		for i, e := range group {
			out = append(out, SpecDerivedNumber{Path: e.path, Field: e.name, Value: strconv.Itoa(i + 1)})
		}
	}
	return out
}

// specToFixed is Dart's `double.parse(value.toStringAsFixed(digits))`: the
// exact binary value rounded to digits fraction digits, a half away from
// zero.
func specToFixed(value float64, digits int) float64 {
	if math.IsNaN(value) || math.IsInf(value, 0) {
		return value
	}
	r := new(big.Rat).SetFloat64(value)
	neg := r.Sign() < 0
	if neg {
		r.Neg(r)
	}
	scale := new(big.Int).Exp(big.NewInt(10), big.NewInt(int64(digits)), nil)
	r.Mul(r, new(big.Rat).SetInt(scale))
	r.Add(r, big.NewRat(1, 2))
	q := new(big.Int).Quo(r.Num(), r.Denom())
	out, _ := new(big.Rat).SetFrac(q, scale).Float64()
	if neg {
		out = -out
	}
	return out
}

// ---------------------------------------------------------------------------
// Phase 12: section ids named in prose.
// ---------------------------------------------------------------------------

// validateProseReferences is phase 12: the section ids a value's prose names
// (`danglingProseReference`, `tom_specs_model_rules.md` §6.2.8). A
// same-document reference `[ID]` must name a section of the document: a
// section the document's roots reach in the model (its fixed section id) or a
// list item it holds (its effective id). A candidate is section-id shaped, its
// first segment a section id of the model (an `[x]` or `[1]` names no
// section). A bare id counts only when it starts with the item-id stem of a
// list whose entries the document can hold (`INEN-INTE-` of `INEN-INTE-xxx`);
// one of a registry out of scope is another document's, resolved in the set
// (`crossProseReferenceDangling`). Read: content leaves and form preambles
// holding prose, and the text form fields that are no reference, enum, code,
// URL or stated value; embedded members are not prose.
func validateProseReferences(refl *SpecReflection, doc *SpecDocument) []SpecValidationError {
	roots := documentRootTypes(refl, doc)
	if len(roots) == 0 {
		return nil
	}
	names := specSectionIDNamesOf(refl, roots)
	known := map[string]bool{}
	for id := range names.fixed {
		known[id] = true
	}
	for id := range specItemSectionIDs(refl, doc) {
		known[id] = true
	}
	var errors []SpecValidationError

	for _, v := range specProseValuesOf(refl, doc) {
		if !strings.Contains(v.text, "-") && !strings.Contains(v.text, "[") {
			continue
		}
		where := "the text"
		if v.field != "" {
			where = `form field "` + v.field + `"`
		}
		refs := specProseReferencesOf(v.text)
		seen := map[string]bool{}
		for _, id := range refs.sameDocument {
			if !names.isModelID(id) || known[id] || seen[id] {
				continue
			}
			seen[id] = true
			errors = append(errors, SpecValidationError{
				Path:    v.path,
				Code:    SpecValidationCodeDanglingProseReference,
				Message: where + " names [" + id + "], which names no section of the document",
			})
		}
		for _, id := range refs.bare {
			if !names.inScopeStem(id) || known[id] || seen[id] {
				continue
			}
			seen[id] = true
			errors = append(errors, SpecValidationError{
				Path:    v.path,
				Code:    SpecValidationCodeDanglingProseReference,
				Message: where + " names " + id + ", which names no section of the document",
			})
		}
	}
	return errors
}

// specProseFormField reports whether form field ff holds prose the
// prose-reference checks read: text, no reference (`refersTo`, checked as
// one), enum, code, URL or stated value.
func specProseFormField(ff *FormFieldSpec) bool {
	base := SomScalarBase(ff.Type)
	return len(ff.EnumValues) == 0 &&
		len(ff.RefersTo) == 0 &&
		!ff.Code &&
		!ff.URL &&
		len(ff.CountOf) == 0 &&
		len(ff.ProductOf) == 0 &&
		ff.RankOf == "" &&
		(base == "" || base == "String")
}

// specProseValue is one value holding prose: its path, its form field (""
// for a content leaf or a form preamble) and its text.
type specProseValue struct {
	path  string
	field string
	text  string
}

// specProseValuesOf returns the values of doc holding prose, in path order:
// content leaves and form preambles that are no embedded member, and the form
// fields specProseFormField accepts, empty ones left out.
func specProseValuesOf(refl *SpecReflection, doc *SpecDocument) []specProseValue {
	var out []specProseValue
	contentPaths := doc.ContentPaths()
	sort.Strings(contentPaths)
	for _, path := range contentPaths {
		res := refl.Resolve(path)
		if res == nil {
			continue
		}
		prose := res.Kind == SpecNodeKindContent ||
			res.Kind == SpecNodeKindForm ||
			(res.Kind == SpecNodeKindSection && res.TargetClass == nil)
		if !prose || vmdIsEmbedded(res.Field) {
			continue
		}
		if text, _ := doc.Content(path); text != "" {
			out = append(out, specProseValue{path: path, text: text})
		}
	}
	formPaths := doc.FormPaths()
	sort.Strings(formPaths)
	for _, path := range formPaths {
		res := refl.Resolve(path)
		if res == nil || res.Kind != SpecNodeKindForm || res.Field == nil {
			continue
		}
		for _, ff := range res.Field.FormFields {
			if !specProseFormField(ff) {
				continue
			}
			if value, _ := doc.FormField(path, ff.Name); value != "" {
				out = append(out, specProseValue{path: path, field: ff.Name, text: value})
			}
		}
	}
	return out
}

// specItemSectionIDs returns the effective section id of every list item doc
// holds.
func specItemSectionIDs(refl *SpecReflection, doc *SpecDocument) map[string]bool {
	ids := map[string]bool{}
	for _, listPath := range doc.ListPaths() {
		pattern := ""
		stem := listPath[strings.LastIndex(listPath, "/")+1:]
		if res := refl.Resolve(listPath); res != nil && res.Field != nil {
			pattern = res.Field.SectionIDPattern
			stem = res.Field.Name
		}
		for i, item := range doc.ListItems(listPath) {
			stored, has := doc.ItemSectionID(item)
			ids[EffectiveListItemSectionID(stored, has, pattern, i+1, stem)] = true
		}
	}
	return ids
}

// specSectionIDNames holds the section ids of a model as the prose-reference
// checks read them, for a set of roots.
type specSectionIDNames struct {
	// fixed holds the fixed section ids of every class the roots reach and of
	// its fields.
	fixed map[string]bool
	// modelIDs holds the fixed section ids of the whole model.
	modelIDs map[string]bool
	// stems holds the item-id stems (`INEN-INTE-`) of the lists the roots
	// reach.
	stems []string
}

// isModelID reports whether id is section-id shaped
// (`^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*$`) with a first segment the model knows.
func (n specSectionIDNames) isModelID(id string) bool {
	if id == "" || id[0] < 'A' || id[0] > 'Z' {
		return false
	}
	for k := 1; k < len(id); k++ {
		c := id[k]
		if c == '-' {
			if k+1 >= len(id) || !vmdSectionIDChar(id[k+1]) {
				return false
			}
			continue
		}
		if !vmdSectionIDChar(c) {
			return false
		}
	}
	first := id
	if dash := strings.IndexByte(id, '-'); dash >= 0 {
		first = id[:dash]
	}
	return n.modelIDs[first] || n.modelIDs[id]
}

// inScopeStem reports whether id carries one of the stems, with something
// after it.
func (n specSectionIDNames) inScopeStem(id string) bool {
	for _, s := range n.stems {
		if len(id) > len(s) && strings.HasPrefix(id, s) {
			return true
		}
	}
	return false
}

// specSectionIDNamesOf returns the specSectionIDNames of refl's model for
// roots (root type names).
func specSectionIDNamesOf(refl *SpecReflection, roots map[string]bool) specSectionIDNames {
	fixed := map[string]bool{}
	stemSet := map[string]bool{}
	for rootType := range roots {
		for name := range refl.ReachableClassNames(rootType) {
			c := refl.ClassNamed(name)
			if c == nil {
				continue
			}
			if c.SectionID != "" {
				fixed[c.SectionID] = true
			}
			for _, f := range c.Fields {
				if f.SectionID != "" {
					fixed[f.SectionID] = true
				}
				p := f.SectionIDPattern
				if strings.HasSuffix(p, "xxx") && len(p) > 3 {
					stemSet[p[:len(p)-3]] = true
				}
			}
		}
	}
	model := map[string]bool{}
	for _, c := range refl.Model.Classes {
		if c.SectionID != "" {
			model[c.SectionID] = true
		}
		for _, f := range c.Fields {
			if f.SectionID != "" {
				model[f.SectionID] = true
			}
		}
	}
	stems := make([]string, 0, len(stemSet))
	for s := range stemSet {
		stems = append(stems, s)
	}
	sort.Strings(stems)
	return specSectionIDNames{fixed: fixed, modelIDs: model, stems: stems}
}

// ---------------------------------------------------------------------------
// Phase 13: the shape of a use case.
// ---------------------------------------------------------------------------

// extensionLabel is an extension's label: a number and lower-case letters
// (`2a`).
var extensionLabel = regexp.MustCompile(`^([0-9]+)([a-z]+)$`)

// useCaseFormWith returns the first form field of c whose form fields include
// name, or nil.
func useCaseFormWith(c *SpecClass, name string) *SpecField {
	for _, f := range c.Fields {
		if f.Kind != SpecFieldKindForm {
			continue
		}
		for _, ff := range f.FormFields {
			if ff.Name == name {
				return f
			}
		}
	}
	return nil
}

// validateUseCases is phase 13: the shape of a use case (SOM §9). Recognised
// by the model's facts, never by class name: an extension is a list item
// whose class has a form field `branchPoint` referring to `S.@sectionId`, and
// may hold a `returnKind` (`resumeAtStep` resumes) and, in a member form, a
// `resumeStep`; a step is a list item of class `S` holding the form field
// `stepNumber`; a use case is the nearest list item above a step list. Steps
// and extensions are read in path order, the use cases' steps in list order.
func validateUseCases(refl *SpecReflection, doc *SpecDocument) []SpecValidationError {
	listPaths := doc.ListPaths()
	sort.Strings(listPaths)

	// Every list item, with its class (items in path order, as read).
	itemClass := map[string]*SpecClass{}
	var classedItems []string
	listOf := map[string]string{}
	for _, listPath := range listPaths {
		for _, item := range doc.ListItems(listPath) {
			if res := refl.Resolve(item); res != nil && res.TargetClass != nil {
				if _, seen := itemClass[item]; !seen {
					classedItems = append(classedItems, item)
				}
				itemClass[item] = res.TargetClass
			}
			listOf[item] = listPath
		}
	}
	nearestItem := func(path string) string {
		p := path
		for {
			slash := strings.LastIndex(p, "/")
			if slash < 0 {
				return ""
			}
			p = p[:slash]
			if _, ok := listOf[p]; ok {
				return p
			}
		}
	}

	// The step classes the model's `branchPoint` fields name, and the
	// extensions the document holds.
	stepClasses := map[string]bool{}
	extensionClasses := map[string]bool{}
	slotSuffix := "." + KSectionIDSlot
	for _, c := range refl.Model.Classes {
		branchForm := useCaseFormWith(c, "branchPoint")
		if branchForm == nil {
			continue
		}
		var targets []string
		for _, ff := range branchForm.FormFields {
			if ff.Name != "branchPoint" {
				continue
			}
			for _, t := range ff.RefersTo {
				if strings.HasSuffix(t, slotSuffix) {
					targets = append(targets, t[:len(t)-len(slotSuffix)])
				}
			}
			break
		}
		if len(targets) == 0 || c.SectionID == "" {
			continue
		}
		for _, t := range targets {
			stepClasses[t] = true
		}
		extensionClasses[c.SectionID] = true
	}
	var extensions []string
	for _, item := range classedItems {
		if sid := itemClass[item].SectionID; sid != "" && extensionClasses[sid] {
			extensions = append(extensions, item)
		}
	}
	if len(stepClasses) == 0 {
		return nil
	}

	// The steps, by use case (in list order), with their effective ids.
	steps := map[string][]string{}
	stepID := map[string]string{}
	stepOwner := map[string]string{}
	var stepOrder []string
	for _, listPath := range listPaths {
		items := doc.ListItems(listPath)
		pattern := ""
		stem := listPath[strings.LastIndex(listPath, "/")+1:]
		if res := refl.Resolve(listPath); res != nil && res.Field != nil {
			pattern = res.Field.SectionIDPattern
			stem = res.Field.Name
		}
		for i, item := range items {
			cls := itemClass[item]
			if cls == nil || cls.SectionID == "" || !stepClasses[cls.SectionID] {
				continue
			}
			if useCaseFormWith(cls, "stepNumber") == nil {
				continue
			}
			owner := nearestItem(item)
			if owner == "" {
				continue
			}
			steps[owner] = append(steps[owner], item)
			if _, seen := stepOwner[item]; !seen {
				stepOrder = append(stepOrder, item)
			}
			stepOwner[item] = owner
			stored, has := doc.ItemSectionID(item)
			stepID[item] = EffectiveListItemSectionID(stored, has, pattern, i+1, stem)
		}
	}

	formPath := func(item, field string) string {
		f := useCaseFormWith(itemClass[item], field)
		return item + "/" + refl.FieldSegment(f)
	}
	value := func(item, field string) string {
		f := useCaseFormWith(itemClass[item], field)
		if f == nil {
			return ""
		}
		v, _ := doc.FormField(item+"/"+refl.FieldSegment(f), field)
		return strings.TrimSpace(ApplyInlineMarksText(v, false))
	}

	var errors []SpecValidationError

	// 1. The step numbers of each use case run 1 … n.
	owners := make([]string, 0, len(steps))
	for owner := range steps {
		owners = append(owners, owner)
	}
	sort.Strings(owners)
	for _, owner := range owners {
		list := steps[owner]
		numbers := make([]string, len(list))
		shown := make([]string, len(list))
		for i, s := range list {
			numbers[i] = value(s, "stepNumber")
			shown[i] = numbers[i]
			if shown[i] == "" {
				shown[i] = "?"
			}
		}
		for i := range list {
			if numbers[i] == strconv.Itoa(i+1) {
				continue
			}
			errors = append(errors, SpecValidationError{
				Path: formPath(list[i], "stepNumber"),
				Code: SpecValidationCodeUseCaseStepNumbering,
				Message: "step " + strconv.Itoa(i+1) + " of the use case is numbered \"" +
					numbers[i] + "\"; the steps are numbered " + strings.Join(shown, ", ") +
					", not 1 … " + strconv.Itoa(len(list)),
			})
			break
		}
	}

	// 2–4. Each extension's label, branch and resume steps, and return.
	labels := map[string]map[string]string{}
	for _, ext := range extensions {
		owner := nearestItem(ext)
		resolve := func(id string) string {
			if owner == "" {
				return ""
			}
			for _, s := range steps[owner] {
				if stepID[s] == id {
					return s
				}
			}
			return ""
		}
		elsewhere := func(id string) bool {
			for _, s := range stepOrder {
				if stepID[s] == id && stepOwner[s] != owner {
					return true
				}
			}
			return false
		}

		type target struct{ kind, id, path string }
		branch := value(ext, "branchPoint")
		branchStep := ""
		var targets []target
		if branch != "" {
			branchStep = resolve(branch)
			targets = append(targets, target{"branch", branch, formPath(ext, "branchPoint")})
		}
		resumeForm := useCaseFormWith(itemClass[ext], "resumeStep")
		resume := ""
		if resumeForm != nil {
			resume = value(ext, "resumeStep")
		}
		if resume != "" {
			targets = append(targets, target{"resume", resume, formPath(ext, "resumeStep")})
		}
		for _, t := range targets {
			if resolve(t.id) == "" && elsewhere(t.id) {
				errors = append(errors, SpecValidationError{
					Path:    t.path,
					Code:    SpecValidationCodeExtensionTargetForeign,
					Message: "the " + t.kind + " step " + t.id + " is a step of another use case, not of this one",
				})
			}
		}

		// The label names the branch step's number, once per use case.
		headline, _ := doc.Headline(ext)
		word := ""
		if words := strings.Fields(strings.TrimSpace(ApplyInlineMarksText(headline, false))); len(words) > 0 {
			word = words[0]
		}
		if m := extensionLabel.FindStringSubmatch(word); m != nil {
			seen := labels[owner]
			if seen == nil {
				seen = map[string]string{}
				labels[owner] = seen
			}
			if first, ok := seen[word]; ok {
				errors = append(errors, SpecValidationError{
					Path:    ext,
					Code:    SpecValidationCodeExtensionLabelMismatch,
					Message: "the label " + word + " is used by " + first + " too",
				})
			} else {
				seen[word] = ext
			}
			if branchStep != "" {
				number := value(branchStep, "stepNumber")
				if number != "" && number != m[1] {
					errors = append(errors, SpecValidationError{
						Path: ext,
						Code: SpecValidationCodeExtensionLabelMismatch,
						Message: "the label " + word + " names step " + m[1] +
							", but the branch step " + branch + " is step " + number,
					})
				}
			}
		}

		// A resuming extension names its resume step; no other one does.
		returnKind := value(ext, "returnKind")
		if resumeForm == nil || returnKind == "" {
			continue
		}
		resumes := returnKind == "resumeAtStep"
		if resumes && resume == "" {
			errors = append(errors, SpecValidationError{
				Path:    formPath(ext, "resumeStep"),
				Code:    SpecValidationCodeResumeStepMissing,
				Message: "the extension resumes at a step but names no resume step",
			})
		} else if !resumes && resume != "" {
			errors = append(errors, SpecValidationError{
				Path:    formPath(ext, "resumeStep"),
				Code:    SpecValidationCodeResumeStepMissing,
				Message: "the extension does not resume (" + returnKind + ") but names the resume step " + resume,
			})
		}
	}
	return errors
}
