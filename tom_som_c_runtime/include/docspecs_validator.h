/* docspecs_validator — DocSpecs markdown validation, a faithful C port of the
 * Go `tom_som_go_runtime/docspecs_validator.go` (itself a port of the
 * TypeScript / JavaScript / Python / Dart parity chain, SOM §14).
 *
 * Three cooperating pieces:
 *
 *  1. DocSpecsDocument — a schema-free structural parse of a DocSpecs markdown
 *     document into a heading tree (fence-aware, never fails).
 *  2. DocSpecsSchema — loader for `*.docspecs-schema.yaml` files with SOM
 * §14-style warnings for unsupported keys (never fails on extra keys).
 *  3. DocSpecsValidator — never-fail-fast validation of a parsed document
 *     against a schema, emitting DocSpecsViolations whose messages are
 *     golden-identical to the Dart implementation.
 *
 * Plus docspecs_bind_markdown, which lands a DocSpecs markdown text in a typed
 * SpecDocument via the SOM markdown codec.
 *
 * C conventions (shared with the rest of the runtime): "" stands in for the
 * other ports' null strings; optional ints use a paired `has_*` flag; owned
 * `char *` results are freed with `free`; the one throwing entry point
 * (docspecs_schema_from_yaml_text's "must be a YAML map" and a document
 * section's bad `position`) reports via a `char **err` out-param and a 0
 * return.
 */
#ifndef DOCSPECS_VALIDATOR_H
#define DOCSPECS_VALIDATOR_H

#include <stddef.h>

#include "som_util.h"
#include "spec_document.h"
#include "spec_document_markdown.h"
#include "spec_embedded.h"
#include "spec_json_schema.h"
#include "spec_model.h"
#include "yaml.h"

/* ---- violation rules (Dart-parity names) --------------------------------- */

#define DOCSPECS_RULE_UNKNOWN_SECTION "unknownSection"
#define DOCSPECS_RULE_MISSING_REQUIRED_SECTION "missingRequiredSection"
#define DOCSPECS_RULE_ID_PATTERN_MISMATCH "idPatternMismatch"
#define DOCSPECS_RULE_TOO_FEW_ITEMS "tooFewItems"
#define DOCSPECS_RULE_TOO_MANY_ITEMS "tooManyItems"
#define DOCSPECS_RULE_MISSING_REQUIRED_FIELD "missingRequiredField"
#define DOCSPECS_RULE_FIELD_PATTERN_MISMATCH "fieldPatternMismatch"
#define DOCSPECS_RULE_TEXT_REQUIRED "textRequired"
#define DOCSPECS_RULE_TEXT_LENGTH_OUT "textLengthOut"
#define DOCSPECS_RULE_FORMAT_MISMATCH "formatMismatch"
#define DOCSPECS_RULE_MALFORMED_HEADING "malformedHeading"
/* A root child stands before a `document: sections:` slot taken earlier (the
 * slots' order; a `position: any` slot's type stands anywhere). */
#define DOCSPECS_RULE_SECTION_OUT_OF_ORDER "sectionOutOfOrder"
/* A section's id repeats an earlier sibling's, so its id path (the ids from
 * the root down to it) is not unique. */
#define DOCSPECS_RULE_DUPLICATE_ID_PATH "duplicateIdPath"
/* The reading notation's findings (DocSpecs specification, RN-10), reported
 * by spec_scan_notation per value: a section's own body, and in a TomSpecs
 * rendition each form field's value apart. The names are the scan's finding
 * codes (spec_notation.h). */
#define DOCSPECS_RULE_UNCLOSED_DIV "unclosedDiv"
#define DOCSPECS_RULE_STRAY_CLOSING_FENCE "strayClosingFence"
#define DOCSPECS_RULE_UNCLOSED_SPAN "unclosedSpan"
#define DOCSPECS_RULE_DIV_WITHOUT_KIND "divWithoutKind"
#define DOCSPECS_RULE_UNKNOWN_KIND "unknownKind"
#define DOCSPECS_RULE_MARK_ACROSS_NOTATION "markAcrossNotation"
#define DOCSPECS_RULE_ANNOTATION_INSIDE_DIV "annotationInsideDiv"
#define DOCSPECS_RULE_DIV_INSIDE_ANNOTATION "divInsideAnnotation"
#define DOCSPECS_RULE_REJECTED_BLOCK "rejectedBlock"
/* The reading view's list bodies and tables (DocSpecs specification, Findings
 * in list bodies and tables): a form, section or record table without a
 * matching delimiter row, a row of another cell count, a field given twice
 * (the first kept), a refs / records div beside other text or item headings,
 * a records div holding no table or one whose first column is not Id, an
 * unclosed refs / records fence. */
#define DOCSPECS_RULE_MALFORMED_BLOCK "malformedBlock"
/* A form-table row or a record-table column naming no field of its form. */
#define DOCSPECS_RULE_UNKNOWN_FIELD "unknownField"
/* The embedded YAML findings (DocSpecs specification, *Embedded YAML*; SOM
 * §11.3 rule 7) of a section type with `format: yaml` and a `content:` block
 * (spec_embedded.h): the section holds no fenced `yaml` block, more than one,
 * or text beside it (at the heading); the YAML does not read, or a map key is
 * no string (at the line the reader names); one per schema error, and a top
 * level that does not fit `shape` (at the offending node's line); a list
 * entry without its `item-key`, or a key value that repeats (at the entry);
 * `schema` is neither a readable path nor a known `$id` (at the heading); the
 * schema uses a keyword the checker does not support (at the heading); and
 * the warning: the block holds YAML comments, which a canonical write drops
 * (at the first comment's line). */
#define DOCSPECS_RULE_EMBEDDED_MISSING SPEC_EMBEDDED_MISSING
#define DOCSPECS_RULE_EMBEDDED_PARSE SPEC_EMBEDDED_PARSE
#define DOCSPECS_RULE_EMBEDDED_SCHEMA SPEC_EMBEDDED_SCHEMA
#define DOCSPECS_RULE_EMBEDDED_DUPLICATE_KEY SPEC_EMBEDDED_DUPLICATE_KEY
#define DOCSPECS_RULE_EMBEDDED_SCHEMA_NOT_FOUND SPEC_EMBEDDED_SCHEMA_NOT_FOUND
#define DOCSPECS_RULE_EMBEDDED_SCHEMA_UNSUPPORTED                              \
  SPEC_EMBEDDED_SCHEMA_UNSUPPORTED
#define DOCSPECS_RULE_EMBEDDED_COMMENTS SPEC_EMBEDDED_COMMENTS

/* The complete §14 vocabulary, in declaration order — the enumerable form of
 * what Dart gets for free from its enum. The conformance runner diffs it
 * against the rules the shared corpus exercises, so a rule added here without a
 * corpus case fails the suite instead of going unnoticed. */
#define DOCSPECS_ALL_RULES_COUNT 31
extern const char *const DOCSPECS_ALL_RULES[DOCSPECS_ALL_RULES_COUNT];

/* ---- violation ----------------------------------------------------------- */

/* DocSpecsViolation is one validation finding. `section_id` / `path` are ""
 * when absent. The validator works on Markdown alone, so it never resolves a
 * document `path` itself — `validate_spec_document` (spec_schema_validation.h)
 * does, for a SOM document it renders. */
typedef struct {
  char *rule; /* owned; one of the rule literals */
  int line;
  char *message;    /* owned */
  char *section_id; /* owned, "" when none */
  char *path;       /* owned, "" when none */
} DocSpecsViolation;

/* Renders the violation as `line N: rule [section] (path) — message` (the
 * bracket / paren parts are omitted when empty). Owned result. */
char *docspecs_violation_string(const DocSpecsViolation *v);

/* An owning, growable list of violations. */
typedef struct {
  DocSpecsViolation *items;
  size_t len;
  size_t cap;
} DocSpecsViolationList;

void docspecs_violation_list_init(DocSpecsViolationList *l);
void docspecs_violation_list_free(DocSpecsViolationList *l);

/* ---- document parse (schema-free) ---------------------------------------- */

/* DocSpecsSection is one heading-delimited section of a schema-free parse. */
typedef struct DocSpecsSection DocSpecsSection;
struct DocSpecsSection {
  char *id;    /* owned; the headline-comment id, "" for a malformed heading */
  char *title; /* owned */
  int level;
  int line;
  SomStrList body_lines;      /* raw body lines between this heading and next */
  DocSpecsSection **children; /* owned */
  size_t children_len;
  size_t children_cap;
};

/* The 1-based line number of the first body line. */
int docspecs_section_body_start_line(const DocSpecsSection *s);

/* The body text with leading/trailing blank lines trimmed. Owned result. */
char *docspecs_section_text(const DocSpecsSection *s);

/* DocSpecsDocument is a schema-free structural parse of a DocSpecs markdown
 * document. */
typedef struct {
  char *declared_schema; /* owned; the `<!-- docspec: … -->` id, "" absent */
  DocSpecsSection **sections; /* owned; top-level (root) sections */
  size_t sections_len;
  size_t sections_cap;
  DocSpecsViolationList violations; /* structural findings from the parse */
} DocSpecsDocument;

/* Parses `text` into a heading tree. Never fails — structural problems are
 * recorded as violations. Free with docspecs_document_free. */
DocSpecsDocument *docspecs_parse_document(const char *text);

void docspecs_document_free(DocSpecsDocument *doc);

/* Every section of `doc` in document order — each section followed by its
 * descendants, depth first (TS `DocSpecsDocument.allSections`).
 *
 * Returns a newly allocated array of `*out_len` pointers, which the caller
 * frees with free(); the sections themselves stay owned by `doc` and live as
 * long as it does. NULL (and `*out_len` 0) for a document without sections. */
const DocSpecsSection **
docspecs_document_all_sections(const DocSpecsDocument *doc, size_t *out_len);

/* The DocSpecs id transform: every run of non-alphanumeric/underscore
 * characters becomes a single `_`. Owned result. */
char *docspecs_id_transform(const char *id);

/* Replaces the body of the one section (any level, depth-first) whose id is
 * `section_id` with `body`; every other byte of `text` is kept. The body is the
 * section's own region: the lines after its heading up to the next heading of
 * any level (its children are untouched). Leading/trailing whitespace-only
 * lines of `body` are dropped, and the new region is framed by one blank line
 * on each side (a single blank line when the body is empty).
 *
 * Refuses (non-zero return, owned message to `*error_out` when non-NULL) when
 * the id names no section or several (the message lists their lines), when the
 * body holds a heading line outside a fenced block, or when it leaves a fence
 * open. On success returns 0 and writes the owned new text to `*out`. */
int docspecs_replace_section_body(const char *text, const char *section_id,
                                  const char *body, char **out,
                                  char **error_out);

/* ---- schema -------------------------------------------------------------- */

/* A regex pattern check with an optional custom error message ("" when none).
 */
typedef struct {
  char *pattern;       /* owned */
  char *error_message; /* owned, "" when none */
} DocSpecsPatternCheck;

/* Reports whether `value` matches the check's (hand-rolled) pattern. */
int docspecs_pattern_check_matches(const DocSpecsPatternCheck *c,
                                   const char *value);

/* Occurrence bounds for one subsection type. `has_max` == 0 means infinite. */
typedef struct {
  char *name; /* owned; the subsection-type key */
  int min_count;
  int has_max;
  int max_count;
} DocSpecsSubsectionRule;

/* One `section-types` entry of a schema. */
typedef struct {
  char *name;                               /* owned */
  char *prefix;                             /* owned */
  DocSpecsPatternCheck *pattern_check;      /* owned, NULL when none */
  DocSpecsSubsectionRule *subsection_types; /* owned, file order */
  size_t subsection_types_len;
  char *format; /* owned, "" when none */
  int text_required;
  int has_min_text_length;
  int min_text_length;
  int has_max_text_length;
  int max_text_length;
  char *description;       /* owned, "" when none */
  char *validation_prompt; /* owned, "" when none */
  /* The `content:` block of a `format: yaml` type: what its embedded YAML
   * must be (DocSpecs specification, *The `content:` block*); owned, NULL for
   * any other type. */
  SpecEmbeddedContent *content;
} DocSpecsSectionType;

/* Returns the subsection rule named `name`, or NULL. */
const DocSpecsSubsectionRule *
docspecs_section_type_subsection(const DocSpecsSectionType *t,
                                 const char *name);

/* One field of a `form-types` entry. */
typedef struct {
  char *name; /* owned */
  int required;
  char *description;                   /* owned, "" when none */
  DocSpecsPatternCheck *pattern_check; /* owned, NULL when none */
} DocSpecsFormField;

/* One `form-types` entry of a schema. */
typedef struct {
  char *name;                /* owned */
  DocSpecsFormField *fields; /* owned */
  size_t fields_len;
} DocSpecsFormType;

/* The `position` values a document section may take. */
#define DOCSPECS_POSITION_RELATIVE "relative"
#define DOCSPECS_POSITION_ANY "any"

/* One `document.sections` slot of a schema. `position` is `relative` (the
 * default: in the order of `document: sections:`) or `any` (anywhere among
 * the root's children; the order check leaves it out). */
typedef struct {
  char *key;          /* owned; the slot key */
  char *section_type; /* owned */
  int optional;
  char *position; /* owned; "relative" or "any" */
} DocSpecsDocumentSection;

/* Whether the slot's section may stand anywhere among the root's children. */
int docspecs_document_section_any_position(const DocSpecsDocumentSection *ds);

/* A loaded `*.docspecs-schema.yaml` schema. */
typedef struct {
  char *title_format;                 /* owned, "" when absent */
  DocSpecsSectionType *section_types; /* owned, file order */
  size_t section_types_len;
  DocSpecsFormType *form_types; /* owned */
  size_t form_types_len;
  DocSpecsDocumentSection *document_sections; /* owned, file order */
  size_t document_sections_len;
  SomStrList warnings; /* SOM §14 warnings for unsupported keys */
} DocSpecsSchema;

/* Returns the section type named `name`, or NULL. */
const DocSpecsSectionType *
docspecs_schema_section_type_by_name(const DocSpecsSchema *s, const char *name);

/* Returns the form type named `name`, or NULL. */
const DocSpecsFormType *docspecs_schema_form_type(const DocSpecsSchema *s,
                                                  const char *name);

/* Returns the document slot keyed `key`, or NULL. */
const DocSpecsDocumentSection *
docspecs_schema_document_section(const DocSpecsSchema *s, const char *key);

/* The section id embedded in title-format, "" when none. Owned result. */
char *docspecs_schema_root_section_id(const DocSpecsSchema *s);

/* Resolves a section id to its section-type by first-startsWith prefix match
 * over id-transformed ids. Borrowed pointer, or NULL. */
const DocSpecsSectionType *
docspecs_schema_resolve_section_type(const DocSpecsSchema *s, const char *id);

/* Loads a schema from YAML text. Unknown keys warn; a non-map root, a
 * document section whose `position` is not `relative` / `any`, or a
 * section type's `content:` block that is refused (one without `format:
 * yaml`, not a mapping, or refused by spec_embedded_content_from_docspecs),
 * returns 0
 * (writing an owned message to `*err` when non-NULL). On success writes an
 * owned schema to `*out` (free with docspecs_schema_free) and returns 1. */
int docspecs_schema_from_yaml_text(const char *text, DocSpecsSchema **out,
                                   char **err);

void docspecs_schema_free(DocSpecsSchema *s);

/* `title` without the section's own anchor (*Section Anchors*): a leading
 * `<a id="ID"></a>` whose id is `id` or a qualified `<A>/…/<id>`, with the
 * whitespace after it. Owned. */
char *docspecs_strip_own_anchor(const char *title, const char *id);

/* ---- validator ----------------------------------------------------------- */

/* A never-fail-fast validator of a parsed document against a schema. */
typedef struct {
  const DocSpecsSchema *schema; /* borrowed */
  int tom_specs; /* whether the documents are TomSpecs renditions: the reading
                  * notation is then scanned value by value (a form field's
                  * value apart from the next), and a div without a class and
                  * an unregistered kind are reported too */
  /* Where the JSON Schemas of embedded YAML sections are found (borrowed;
   * must outlive the validator): a relative `schema:` path is read from its
   * base folder, which should be the DocSpecs schema file's folder. NULL: a
   * resolver of each validation's own, reading paths from the current folder,
   * with no override folders and no bundled copies (this runtime ships
   * none). */
  SpecSchemaResolver *schemas;
} DocSpecsValidator;

/* Binds a schema to the validator (borrowed; must outlive the validator);
 * `tom_specs` off, no schema resolver. */
DocSpecsValidator docspecs_validator_new(const DocSpecsSchema *schema);

/* The same, with `tom_specs` set as given. */
DocSpecsValidator docspecs_validator_new_with(const DocSpecsSchema *schema,
                                              int tom_specs);

/* The same, with the resolver of embedded sections' JSON Schemas (borrowed;
 * NULL as docspecs_validator_new). */
DocSpecsValidator
docspecs_validator_new_with_schemas(const DocSpecsSchema *schema, int tom_specs,
                                    SpecSchemaResolver *schemas);

/* Parses + validates in one step, writing ALL findings to `*out`
 * (init/free with docspecs_violation_list_*). */
void docspecs_validator_validate_markdown(const DocSpecsValidator *val,
                                          const char *markdown,
                                          DocSpecsViolationList *out);

/* Validates a parsed document, appending ALL findings to `*out` (never
 * fail-fast). */
void docspecs_validator_validate(const DocSpecsValidator *val,
                                 const DocSpecsDocument *doc,
                                 DocSpecsViolationList *out);

/* ---- bind ---------------------------------------------------------------- */

/* Lands a DocSpecs markdown text in staged values + a rejection report via the
 * SOM markdown codec — the "bind" entry point (SOM §14). Writes `*out` (init by
 * the callee; free with spec_markdown_result_free). */
void docspecs_bind_markdown(const SpecModel *model, const char *text,
                            SpecMarkdownResult *out);

#endif /* DOCSPECS_VALIDATOR_H */
