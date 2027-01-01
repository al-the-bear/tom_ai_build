/* spec_validator — validates a concrete SpecDocument's values against a
 * SpecModel via the SpecReflection resolver, an idiomatic-C++ port of the C
 * `spec_validator` module.
 *
 * The check is over the values a document holds: every set path must resolve to
 * a node of a compatible kind, every form sub-key must name a real form field,
 * and every populated list must meet its `@Min` item count. Schema completeness
 * (mandatory-but-absent nodes) is a separate concern and is not reported here.
 */
#ifndef SPEC_VALIDATOR_HPP
#define SPEC_VALIDATOR_HPP

#include <optional>
#include <string>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"

namespace som {

class SpecSchemaResolver;

inline constexpr const char* kSpecValidationCodeDanglingPath = "danglingPath";
inline constexpr const char* kSpecValidationCodeKindMismatch = "kindMismatch";
inline constexpr const char* kSpecValidationCodeUnknownFormField =
    "unknownFormField";
inline constexpr const char* kSpecValidationCodeMinItems = "minItems";
/* A populated `@Case` subsection the chosen `@OneOf` discriminator does not
 * select, or two selected-and-populated subsections in one container. */
inline constexpr const char* kSpecValidationCodeOneOfCaseMismatch =
    "oneOfCaseMismatch";
/* A `refersTo` form field naming an id no entry of its target registries
 * declares in this document. */
inline constexpr const char* kSpecValidationCodeDanglingReference =
    "danglingReference";
/* A form field whose model type is an enum holding a token the enum does not
 * declare. The typed read is forgiving (an unknown token reads as absent), and
 * a document is loaded far more often than it is written through a setter, so
 * without this the value is simply dropped. An EMPTY value is absence, not a
 * bad value, and is not reported. */
inline constexpr const char* kSpecValidationCodeEnumValueUnknown =
    "enumValueUnknown";
/* A form field that states a count (`Field.countOf`) holding a number that is
 * not the number of entries the document holds, or no whole number at all
 * (vsctsa43). A total kept by hand drifts from the list it describes the first
 * time the list changes and the total does not. */
inline constexpr const char* kSpecValidationCodeCountMismatch = "countMismatch";
/* A typed field (`int`, `double`, `num` or `bool`) — a form field or a scalar
 * leaf — holding text its type cannot read (`lots` in an `int`). The typed read
 * refuses such text rather than answering null, and the setters refuse to
 * store it, but a document edited by hand or by another tool can still carry
 * it; this is where it is reported. Empty text is absence, not a bad value,
 * and is not reported. A `countOf` form field is left to countMismatch, a
 * `productOf` / `rankOf` one to derivedValueMismatch. */
inline constexpr const char* kSpecValidationCodeValueTypeMismatch =
    "valueTypeMismatch";
/* A form field whose value is derived from other fields — a product
 * (`Field.productOf`) or a rank by a sibling field (`Field.rankOf`) — holding
 * a value the fields it is derived from do not give, or no number at all
 * (uamtc10). A risk score kept by hand drifts the first time probability or
 * impact changes and the score does not. A `productOf` / `rankOf` form field
 * is not reported as valueTypeMismatch. */
inline constexpr const char* kSpecValidationCodeDerivedValueMismatch =
    "derivedValueMismatch";
/* A form the document holds whose model-declared required field
 * (`formFields[].required`) is absent or empty after trimming (uamtc16). One
 * finding per required field, at the form path, in declared order. Checked on
 * every form the document holds — class-level `content` forms and member
 * forms, in list items or not — so an absent form is absence, not an
 * incomplete one. */
inline constexpr const char* kSpecValidationCodeMissingRequiredField =
    "missingRequiredField";
/* A reference form field (`refersTo`) not marked `multiple` whose value names
 * more than one id as a comma-separated list (uamtc17). One finding at the form
 * path; each id of the list is still resolved, so a dangling one is a
 * `danglingReference` as well. */
inline constexpr const char* kSpecValidationCodeMultipleReferences =
    "multipleReferences";
/* A comment block or a question block sits inside a form field's value —
 * between or below the form's fields — instead of in the form's preamble
 * (SOM §11.9.4). */
inline constexpr const char* kSpecValidationCodeAnnotationMisplaced =
    "annotationMisplaced";
/* An annotation does not follow the notation (SOM §11.9.5): an unclosed or
 * nested inline mark, a substitution without `~>`, a comment id that is not
 * `C-<n>`, a question header that is not `**❓ <ID> — <topic>:**`, or a
 * question or answer inside a comment block. */
inline constexpr const char* kSpecValidationCodeAnnotationMalformed =
    "annotationMalformed";
/* A comment id or a question id is used twice in one document
 * (SOM §11.9.5). */
inline constexpr const char* kSpecValidationCodeDuplicateAnnotationId =
    "duplicateAnnotationId";
/* A section's `units` (SOM §11.2) names an id no generation-unit entry of the
 * document declares. */
inline constexpr const char* kSpecValidationCodeUnknownUnit = "unknownUnit";
/* A section carries `units`, but neither its class nor any class reachable
 * beneath it routes anything to CodeSpecs (`@CodeSpecKind`), so the units would
 * place nothing. */
inline constexpr const char* kSpecValidationCodeUnitsUnrouted = "unitsUnrouted";
/* Two generation-unit entries declare one `unitId`; reported at the second. */
inline constexpr const char* kSpecValidationCodeDuplicateUnitId =
    "duplicateUnitId";
/* A generation-unit entry names neither a `deploymentTarget` nor a
 * `component`, so it builds nothing. */
inline constexpr const char* kSpecValidationCodeUnitBuildsNothing =
    "unitBuildsNothing";
/* A generation-unit mapping's `area` is not an area code (`CE-` followed by
 * capital letters). */
inline constexpr const char* kSpecValidationCodeUnitAreaMalformed =
    "unitAreaMalformed";
/* A generation-unit emitter names no standard emitter
 * (kSpecStandardEmitters: `openapi`, `jsonschema`, `icu`, `asyncapi`,
 * `markdown`). */
inline constexpr const char* kSpecValidationCodeUnitEmitterUnknown =
    "unitEmitterUnknown";
/* A section's heading change ids (SOM §11.2 `changes`, the YAML `changes:`
 * key of SOM §12.3) are not a list of change items — an empty item, an item
 * with a space, an item that is neither `CHI-ITEM-<n>` nor
 * `<version>:CHI-ITEM-<n>` — or name one item twice (SOM §11.9.5). That each
 * names an item of the release is the `PRM`'s check (releaseChecks,
 * `prmUnnamedChange`). */
inline constexpr const char* kSpecValidationCodeChangesMalformed =
    "changesMalformed";
/* A change-item token `{#…}` (SOM §11.9.3, a release change mark) with no
 * insert, delete or substitute mark — and its attribution token — directly
 * before it (SOM §11.9.5). Only a token naming a change item is read as one:
 * `{#n1}` is the reading notation's id attribute. */
inline constexpr const char* kSpecValidationCodeChangeTokenWithoutMark =
    "changeTokenWithoutMark";
/* A change-item token that does not read as a comma-separated list of items:
 * empty, an empty item, or a space (SOM §11.9.5). */
inline constexpr const char* kSpecValidationCodeChangeTokenMalformed =
    "changeTokenMalformed";
/* An item of a change-item token that is neither `CHI-ITEM-<n>` nor
 * `<version>:CHI-ITEM-<n>` (SOM §11.9.5). */
inline constexpr const char* kSpecValidationCodeChangeItemInvalid =
    "changeItemInvalid";

/* Every kSpecValidationCode* above, in declaration order — the enumerable
 * vocabulary Dart has from its enum, as kDocSpecsAllRules is for the §14
 * rules. A tool switches over it exhaustively instead of matching on message
 * text; tests/spec_validation_all_codes_test.cpp reads the constants above and
 * fails when one is missing here. */
/* The link checks of one document (validateLinks in
 * `spec_links_validator.hpp`, `tom_specs_model_rules.md` §9.7). A stored
 * derived value its sources do not give is reported as derivedValueMismatch
 * above. */

/* A `@DerivedFrom.lookup` finds no row for its key, or more than one. */
inline constexpr const char* kSpecValidationCodeDerivedLookupMiss =
    "derivedLookupMiss";
/* A stored reference list derived by `@DerivedFrom.rows` names ids that none
 * of its source rows give (uamsau3): the value holds what the rows lack, so
 * deriving it would drop those ids. Reported instead of derivedValueMismatch,
 * with the ids. deriveFields leaves the value and proposes one source row per
 * id, typed by the derivation's `where`; a row whose direction is wrong is
 * rejected and the id removed from the value. */
inline constexpr const char* kSpecValidationCodeDerivedValueUnbacked =
    "derivedValueUnbacked";
/* A list derived by `@DerivedFrom.rows` with `map` (one item per source row)
 * lacks the item a source row gives (uamsau3); reported at the list, once per
 * row. deriveFields adds the item. */
inline constexpr const char* kSpecValidationCodeDerivedItemMissing =
    "derivedItemMissing";
/* An item of a list derived by `@DerivedFrom.rows` with `map` that no source
 * row gives (uamsau3); reported at the item, which keeps its own subsections.
 * deriveFields proposes its deletion (marked): a reviewer who rejects it adds
 * the row the item stands for. */
inline constexpr const char* kSpecValidationCodeDerivedItemUnbacked =
    "derivedItemUnbacked";
/* Two link rows beneath one element name the same id with the same type (the
 * values `@ExtractsLinks` sets); reported at the second. */
inline constexpr const char* kSpecValidationCodeDuplicateLinkRow =
    "duplicateLinkRow";
/* A link names an entry whose other end (`inverseOf`) does not name it back,
 * or a symmetric row has no counterpart on the entry it names. An end whose
 * registry the document does not hold is skipped. */
inline constexpr const char* kSpecValidationCodeInverseMissing =
    "inverseMissing";
/* An id named in an `@ExtractsLinks` text has no row. An id that has a row of
 * any type is a reference to it and is not reported. */
inline constexpr const char* kSpecValidationCodeExtractedLinkMissing =
    "extractedLinkMissing";
/* A generated row (its `@ExtractsLinks` `set` values match) names an id the
 * text no longer names. */
inline constexpr const char* kSpecValidationCodeExtractedLinkStale =
    "extractedLinkStale";
/* A summary row (`@SummaryOf`) names no element of its detail list. */
inline constexpr const char* kSpecValidationCodeSummaryNotInDetail =
    "summaryNotInDetail";
/* Under `relation: equal`, a detail element no summary row names. */
inline constexpr const char* kSpecValidationCodeDetailNotInSummary =
    "detailNotInSummary";
/* Two summary rows name one detail element; reported at the second. */
inline constexpr const char* kSpecValidationCodeSummaryDuplicate =
    "summaryDuplicate";
/* A `@SameAs` copy holds a value its holder does not (or lacks one it holds):
 * the two positions of the section were edited apart. */
inline constexpr const char* kSpecValidationCodeSameAsMismatch =
    "sameAsMismatch";
/* A value a link check reads holds pending change marks. It is read with
 * every mark rejected (the reviewed state) and listed for the user. */
inline constexpr const char* kSpecValidationCodeLinkValuePending =
    "linkValuePending";
/* A change derive-fields would write in a document under review that cannot
 * be marked exactly (a difference inside fenced code, SOM §11.9.3); it is left
 * as it was, for the agent. */
inline constexpr const char* kSpecValidationCodeUnmarkable = "unmarkable";

/* Embedded content (SOM §11.3 rule 7, phase 11): an embedded member's YAML
 * parsed and checked against its schema as DocSpecs checks it
 * (checkEmbeddedStored). The finding's `line` is the line in the stored YAML
 * text. */

/* The member holds no value, or (rendition text kept from a Markdown section)
 * text that is not one fenced `yaml` block. */
inline constexpr const char* kSpecValidationCodeEmbeddedMissing =
    "embeddedMissing";
/* The YAML does not parse, or a map key is not a string. */
inline constexpr const char* kSpecValidationCodeEmbeddedParse = "embeddedParse";
/* One schema error, with its JSON path (`$[1].provider: …`); also a top level
 * that does not fit the member's `shape`. */
inline constexpr const char* kSpecValidationCodeEmbeddedSchema =
    "embeddedSchema";
/* A `shape: list` value with an `itemKey`: an entry without the key, or a key
 * value that repeats (reported at the repeat). */
inline constexpr const char* kSpecValidationCodeEmbeddedDuplicateKey =
    "embeddedDuplicateKey";
/* The schema the member names is neither a readable path nor a known `$id`,
 * or a schema it `$ref`s is not found. The rest still validates. */
inline constexpr const char* kSpecValidationCodeEmbeddedSchemaNotFound =
    "embeddedSchemaNotFound";
/* The schema uses a keyword the runtime's checker does not support; the rest
 * of the schema is still checked. */
inline constexpr const char* kSpecValidationCodeEmbeddedSchemaUnsupported =
    "embeddedSchemaUnsupported";
/* A warning, the one of validateDocument (SpecValidationError::isWarning):
 * the YAML holds comments, which the canonical writing drops. */
inline constexpr const char* kSpecValidationCodeEmbeddedComments =
    "embeddedComments";
/* A value's prose names a section that does not exist (phase 12): a
 * same-document reference `[ID]`, or a bare section id of a registry the
 * document reaches (`INEN-INTE-UC-12`), that names no section of the
 * document (`tom_specs_model_rules.md` §6.2.8). */
inline constexpr const char* kSpecValidationCodeDanglingProseReference =
    "danglingProseReference";
/* A use case's main-scenario step numbers, in list order, do not run 1 … n
 * (phase 13): a number is missing, repeated, out of order or no whole
 * number. */
inline constexpr const char* kSpecValidationCodeUseCaseStepNumbering =
    "useCaseStepNumbering";
/* An extension's label (the first word of its headline, `2a`: a number and
 * letters) names another step than its branch step's number, or is used by an
 * earlier extension of the same use case (phase 13). A headline without a
 * label is not read. */
inline constexpr const char* kSpecValidationCodeExtensionLabelMismatch =
    "extensionLabelMismatch";
/* An extension's branch or resume step is a step of another use case
 * (phase 13). */
inline constexpr const char* kSpecValidationCodeExtensionTargetForeign =
    "extensionTargetForeign";
/* An extension that resumes (`returnKind: resumeAtStep`) names no resume step,
 * or one that does not resume names one (phase 13). */
inline constexpr const char* kSpecValidationCodeResumeStepMissing =
    "resumeStepMissing";

inline constexpr const char* kSpecValidationAllCodes[] = {
    kSpecValidationCodeDanglingPath,
    kSpecValidationCodeKindMismatch,
    kSpecValidationCodeUnknownFormField,
    kSpecValidationCodeMinItems,
    kSpecValidationCodeOneOfCaseMismatch,
    kSpecValidationCodeDanglingReference,
    kSpecValidationCodeEnumValueUnknown,
    kSpecValidationCodeCountMismatch,
    kSpecValidationCodeValueTypeMismatch,
    kSpecValidationCodeDerivedValueMismatch,
    kSpecValidationCodeMissingRequiredField,
    kSpecValidationCodeMultipleReferences,
    kSpecValidationCodeAnnotationMisplaced,
    kSpecValidationCodeAnnotationMalformed,
    kSpecValidationCodeDuplicateAnnotationId,
    kSpecValidationCodeUnknownUnit,
    kSpecValidationCodeUnitsUnrouted,
    kSpecValidationCodeDuplicateUnitId,
    kSpecValidationCodeUnitBuildsNothing,
    kSpecValidationCodeUnitAreaMalformed,
    kSpecValidationCodeUnitEmitterUnknown,
    kSpecValidationCodeChangesMalformed,
    kSpecValidationCodeChangeTokenWithoutMark,
    kSpecValidationCodeChangeTokenMalformed,
    kSpecValidationCodeChangeItemInvalid,
    kSpecValidationCodeDerivedLookupMiss,
    kSpecValidationCodeDerivedValueUnbacked,
    kSpecValidationCodeDerivedItemMissing,
    kSpecValidationCodeDerivedItemUnbacked,
    kSpecValidationCodeDuplicateLinkRow,
    kSpecValidationCodeInverseMissing,
    kSpecValidationCodeExtractedLinkMissing,
    kSpecValidationCodeExtractedLinkStale,
    kSpecValidationCodeSummaryNotInDetail,
    kSpecValidationCodeDetailNotInSummary,
    kSpecValidationCodeSummaryDuplicate,
    kSpecValidationCodeSameAsMismatch,
    kSpecValidationCodeLinkValuePending,
    kSpecValidationCodeUnmarkable,
    kSpecValidationCodeEmbeddedMissing,
    kSpecValidationCodeEmbeddedParse,
    kSpecValidationCodeEmbeddedSchema,
    kSpecValidationCodeEmbeddedDuplicateKey,
    kSpecValidationCodeEmbeddedSchemaNotFound,
    kSpecValidationCodeEmbeddedSchemaUnsupported,
    kSpecValidationCodeEmbeddedComments,
    kSpecValidationCodeDanglingProseReference,
    kSpecValidationCodeUseCaseStepNumbering,
    kSpecValidationCodeExtensionLabelMismatch,
    kSpecValidationCodeExtensionTargetForeign,
    kSpecValidationCodeResumeStepMissing,
};

/* The declaration order of `code` in kSpecValidationAllCodes (Dart's
 * `SpecValidationCode.index`), which sorted finding lists follow; -1 for a
 * code that is not one. */
int specValidationCodeIndex(const std::string& code);

struct SpecValidationError {
  SpecValidationError() = default;
  SpecValidationError(std::string path, std::string code, std::string message,
                      std::optional<int> line = std::nullopt)
      : path(std::move(path)), code(std::move(code)),
        message(std::move(message)), line(line) {}

  std::string path;
  std::string code; // one of kSpecValidationCode*
  std::string message;
  /* The line in the stored YAML text of an embedded member's finding (phase
   * 11); std::nullopt otherwise. */
  std::optional<int> line;

  /* Whether the finding is a warning rather than an error: only
   * `embeddedComments` is. A warning does not make a document invalid. */
  bool isWarning() const { return code == kSpecValidationCodeEmbeddedComments; }
};

/* Validates `doc` against `model`, returning problems in stable order: content
 * paths, then forms, then lists, then `@OneOf` case instances, then `refersTo`
 * references, then `countOf` stated counts, then `productOf` / `rankOf`
 * derived values (one group), then the generation units (SOM §11.2 `units`,
 * phase 8), then the link checks of `validateLinks` (phases 9 and 10 of SOM
 * §9, one group sorted by path, then by code), then the section ids named in
 * prose (phase 12, `danglingProseReference`), then the shape of a use case
 * (phase 13: `useCaseStepNumbering`, `extensionLabelMismatch`,
 * `extensionTargetForeign`, `resumeStepMissing`), then the review annotations
 * (SOM §11.9.5, `validateReviewAnnotations`); each group sorted by path. An
 * empty list means the document is valid. The embedded members are checked as
 * phase 11 (against the bundled schema copies), and the heading change ids
 * (`changesMalformed`) last. */
std::vector<SpecValidationError> validateDocument(const SpecModel& model,
                                                  const SpecDocument& doc);

/* validateDocument with the JSON Schemas of embedded members (SOM §11.3 rule
 * 7) found by `schemas` (null: the copies bundled with the runtime). A
 * document holding release change marks (SOM §11.9.3) is checked as the
 * release has it so far (its release view, the marks read accepted); the
 * embedded members, the review annotations and the heading change ids stay on
 * the document as stored. A document whose findings are all warnings
 * (SpecValidationError::isWarning) is valid. */
std::vector<SpecValidationError>
validateDocument(const SpecModel& model, const SpecDocument& doc,
                 const SpecSchemaResolver* schemas);

/* One derived number specDerivedNumbers computes: the value the form field
 * `field` of the form at `path` should hold. */
struct SpecDerivedNumber {
  std::string path;
  std::string field;
  std::string value;
};

/* The value every derived number of `doc` should hold, by the rules the
 * instance tier checks (`countOf`, `productOf`, `rankOf`): one entry per form
 * field whose value is decidable, whether it is filled or not — counts first,
 * then products, then ranks (over the products just derived). With
 * `readProposed`, values holding pending marks are read with the marks
 * accepted (the proposal derive-fields writes in a document under review),
 * else with them rejected. derive-fields writes these (its step 3). */
std::vector<SpecDerivedNumber> specDerivedNumbers(const SpecModel& model,
                                                  const SpecDocument& doc,
                                                  bool readProposed);

/* One filled form field the model declares deprecated (`Field.deprecated`):
 * the form's path, the field's name, the value the document holds in it, and
 * why the field is deprecated and where its value belongs now. */
struct SpecDeprecatedField {
  std::string path;
  std::string field;
  std::string value;
  std::string reason;
};

/* The filled form fields of `doc` that `model` declares deprecated, in path
 * order, then field order.
 *
 * A warning, never a finding of `validateDocument`: a document written before
 * a field was deprecated stays valid until it is migrated, and the writers
 * refuse new values (`SpecEditor::setFormValue`), so the list only shrinks. */
std::vector<SpecDeprecatedField>
deprecatedFieldFindings(const SpecModel& model, const SpecDocument& doc);

/* One form whose preamble (the form's own content value) still holds prose
 * once its review annotations are left out (SOM §11.4 rule 7): the form's path
 * and that prose, `stripAnnotationsText` of the content, trimmed. */
struct SpecPreambleProse {
  std::string path;
  std::string text;
};

/* The forms of `doc` whose preamble holds prose, in path order.
 *
 * A warning, never a finding of `validateDocument` (SOM §9 *Warnings beside
 * the tiers*): prose in a preamble is legal, the warning says the form says
 * more than its fields. A preamble holding only annotations, and text that is
 * no form's preamble (a content value, a section's body), are never listed. */
std::vector<SpecPreambleProse> preambleProseFindings(const SpecModel& model,
                                                     const SpecDocument& doc);

} // namespace som

#endif // SPEC_VALIDATOR_HPP
