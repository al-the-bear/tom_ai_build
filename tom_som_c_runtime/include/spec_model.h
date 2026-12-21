/* spec_model — in-memory representation of the exported TomSpecs class graph
 * (the spec-model meta-data file), a faithful port of the Rust `spec_model.rs`.
 *
 * The model is a class graph, not an expanded tree: each class appears once and
 * field `elementType`/`type` references are followed on demand by a traversal.
 *
 * Ownership: the model owns its whole structure plus the parsed source JSON
 * tree (annotation argument objects are borrowed pointers into it). Free with
 * `spec_model_free`.
 */
#ifndef SPEC_MODEL_H
#define SPEC_MODEL_H

#include "som_json.h"
#include "som_util.h"
#include "spec_model_links.h"

#define SPEC_FIELD_KIND_LIST "list"
#define SPEC_FIELD_KIND_FORM "form"
#define SPEC_FIELD_KIND_SECTION "section"
#define SPEC_FIELD_KIND_CONTENT "content"
#define SPEC_FIELD_KIND_ENUM "enum"
#define SPEC_FIELD_KIND_COMPLEX "complex"
#define SPEC_FIELD_KIND_SCALAR "scalar"

/* Returns the canonical kind for `raw`, falling back to "scalar". The returned
 * pointer is a static string literal. */
const char *spec_parse_field_kind(const char *raw);

typedef struct {
  char *name; /* owned */
  const SomJson
      *arguments; /* borrowed object node into the model source (or NULL) */
} SpecAnnotation;

typedef struct {
  SpecAnnotation *items;
  size_t len;
} SpecAnnotationList;

/* Returns the argument value for `key` on `ann`, or NULL. */
const SomJson *spec_annotation_argument(const SpecAnnotation *ann,
                                        const char *key);

/* ---- annotation lookups shared by classes and fields --------------------- */

/* Classes and fields both carry a `SpecAnnotationList`, and the same questions
 * are asked of both. C has no mixin, so the shared behaviour of the Dart
 * reference's `AnnotatedSpecNode` is written once as functions **over the
 * annotation array** — `cls->annotations` / `field->annotations` — rather than
 * duplicated per node type. */

/* Returns the annotation named `name`, or NULL when absent. */
const SpecAnnotation *spec_annotations_named(const SpecAnnotationList *l,
                                             const char *name);

/* Reports whether the annotation named `name` is present. For markers that
 * carry no arguments, presence *is* the whole statement. */
int spec_annotations_have(const SpecAnnotationList *l, const char *name);

/* `CodeSpecPart.validation` → `validation`. A name already given bare is
 * returned unchanged, so readers do not depend on how the exporter chose to
 * spell the enum constant. Splitting on the last dot rather than a fixed prefix
 * keeps this working for any code enum the model adds. Returns a **borrowed**
 * pointer into `raw` ("" when `raw` is NULL). */
const char *spec_strip_enum_prefix(const char *raw);

/* A list-valued taxonomy annotation: a set of enum codes plus an optional
 * explanatory note.
 *
 * The model states where a subtree is headed with two such annotations, which
 * share this shape exactly — `@CodeSpecKind(List<CodeSpecPart>, {note})` names
 * the CodeSpecs part(s) a section type must be realised as
 * (`codespecs_mapping.md` §9.1/§9.5), and
 * `@FollowUpKind(List<FollowUpProcess>, {note})` names the downstream
 * *process(es)* a non-code subtree feeds (`codespecs_mapping.md` §8.3). One
 * reader serves both; which annotation a link came from is expressed by which
 * function produced it.
 *
 * Obtaining a link at all means the annotation is present. That matters: a node
 * with no link has not been classified yet, whereas a link with empty `kinds`
 * is a recorded decision that the section belongs to no member of that
 * taxonomy. The two are different statements, which is why the readers below
 * return 1/0 for presence instead of an empty list for both. */
typedef struct {
  /* The enum code names with their type prefix stripped — `validation`, not
   * `CodeSpecPart.validation`; `doc`, not `FollowUpProcess.doc`.
   *
   * Both annotations are list-valued because one section can be realised as
   * several parts, or feed several processes; consumers must handle all of
   * them, not just the first. */
  SomStrList kinds;
  /* The annotation's free-text `note`, explaining the classification; NULL when
   * it carries none (distinct from a note authored as ""). */
  char *note;
} SpecKindLink;

/* Frees the owned members of `*l`. Safe on a zeroed struct. */
void spec_kind_link_free(SpecKindLink *l);

/* The third routing verdict: `@NoArtifact(NoArtifactReason, {note})` — the
 * section feeds neither a CodeSpecs part nor a follow-up process
 * (`codespecs_mapping.md` §8.3).
 *
 * Single-valued where `SpecKindLink` is a list, and the asymmetry is the point:
 * a section can feed several parts or several processes at once, but it is
 * unrouted for exactly one reason. That reason is what makes the absence of the
 * other two markers readable as a decision rather than an omission, which is
 * what `tom_specs_model_rules.md` §10.2 invariant `ROUTE-TOTAL` checks. */
typedef struct {
  /* The `NoArtifactReason` code name with its type prefix stripped —
   * `container`, not `NoArtifactReason.container`. One of `container`,
   * `overview`, `view`; `container` when the argument is absent. Owned. */
  char *reason;
  /* The annotation's free-text `note`. On an `overview` this customarily names
   * the routed section that states the material normatively. NULL when absent.
   */
  char *note;
} SpecNoArtifactLink;

/* Frees the owned members of `*l`. Safe on a zeroed struct. */
void spec_no_artifact_link_free(SpecNoArtifactLink *l);

/* The `@CodeSpecKind` link — which CodeSpecs part(s) this node must be realised
 * as. Its list argument is named `kinds`. Returns 1 and fills `*out` (release
 * with `spec_kind_link_free`) when the annotation is present, 0 when it is
 * absent, leaving `*out` untouched. */
int spec_annotations_code_spec_kind(const SpecAnnotationList *l,
                                    SpecKindLink *out);

/* The `@FollowUpKind` link — which downstream process(es) this subtree feeds
 * instead of becoming CodeSpecs code (`codespecs_mapping.md` §8.3). Its list
 * argument is named `processes`, not `kinds`. Same return contract as
 * `spec_annotations_code_spec_kind`. */
int spec_annotations_follow_up_kind(const SpecAnnotationList *l,
                                    SpecKindLink *out);

/* The `@NoArtifact` verdict — the recorded decision that the section produces
 * nothing downstream. Returns 1 and fills `*out` (release with
 * `spec_no_artifact_link_free`) when present, 0 when absent. */
int spec_annotations_no_artifact(const SpecAnnotationList *l,
                                 SpecNoArtifactLink *out);

typedef struct {
  char *name;
  char *label;
  char *type; /* defaults to "String" */
  char *hint;
  int required;
  /* Enum constant names when `type` is a model enum; empty for non-enum field
     types. Lets consumers validate and convert values without the analyzer. */
  SomStrList enum_values;
  /* The registry key(s) this field's value is an id drawn from, each written
     `<SECTIONID>.<formFieldName>`; empty for a non-reference field. A reference
     field holds a free-text id that must already be declared by some entry of
     the named registry, so a runtime can resolve it and report a dangling id
     instead of generating broken code. */
  SomStrList refers_to;
  /* The entries this field's value counts (`Field.countOf`, vsctsa43), each
     written `<SECTIONID>` (every entry) or `<SECTIONID>.<field>=<value>` (the
     entries whose own form holds that value); empty for a field that states no
     count. The stated number must equal the count the document holds
     (`countMismatch`). A target written `./<SECTIONID>...` counts only the
     entries beneath the section holding the form (uamtc10). */
  SomStrList count_of;
  /* The operands this field's value is the product of (`Field.productOf`,
     uamtc10): `name` (a field of the same form) or `FORMSID.name` (field
     `name` of the sibling form `FORMSID`); empty for a field that states no
     product. The instance tier holds the stated number to it
     (`derivedValueMismatch`). */
  SomStrList product_of;
  /* The sibling field whose score this field ranks, highest first
     (`Field.rankOf`, uamtc10); NULL for a field that states no rank. */
  char *rank_of;
  /* Whether the value is code rather than prose (`Field.code`): the markdown
     codec writes it as an inline code span and unwraps it on import (SOM
     §11.4 rule 8). Read from the `code` key; omitted from the export when
     false. */
  int code;
  /* Whether the value is a URL (`Field.url`): stored bare and never
     normalized as Markdown; the markdown codec writes a value that is one URL
     as an autolink and reads the autolink back bare (SOM §11.3, §11.4). Read
     from the `url` key; absent means false. */
  int url;
  /* Whether a reference field holds a comma-separated list of ids
     (`Field.multiple`, uamtc17). Read from the `multiple` key; absent means
     false. A reference field without it holds one id, and the instance tier
     reports a list in it (`multipleReferences`). */
  int multiple;
  /* Whether the value may hold several paragraphs (`Field.multiParagraph`):
     the reading view writes it as a `Field:` block. Read from the
     `multiParagraph` key; absent means false. */
  int multi_paragraph;
  /* The derivation this field's value follows (`Field.derivedFrom`,
     `tom_specs_model_rules.md` §9.7), NULL when it states none. Owned. */
  SpecDerivation *derived_from;
  /* The other ends of the link this reference field is one end of
     (`Field.inverseOf`), NULL when it states none. Owned. */
  SpecInverseOf *inverse_of;
  /* The detailed list this multi-valued reference field summarises
     (`Field.summaryOf`), NULL when it states none. Owned. */
  SpecSummaryOf *summary_of;
  /* Why the field is deprecated and where its value belongs now
     (`Field.deprecated`), NULL for a live field. Read from the `deprecated`
     key. The writers refuse a non-empty value for a deprecated field
     (`spec_editor_set_form_value`) and `spec_deprecated_field_findings`
     reports a filled one as a warning. Owned. */
  char *deprecated;
} FormFieldSpec;

/* Whether the form field is closed to new values (`deprecated` is set). */
int spec_form_field_is_deprecated(const FormFieldSpec *ff);

typedef struct {
  char *name;
  char *kind;
  char *doc;
  char *help;
  char *headline; /* @Headline(text) default headline (YRD4), "" when
                     unannotated */
  char *section_id;
  char *section_id_pattern;
  char *element_type;
  int element_is_complex;
  int has_min;
  long long min;
  char *content_type;
  char *section_type;
  char *enum_type;
  SomStrList enum_values;
  char *type;
  int has_serialization_order;
  long long serialization_order;
  FormFieldSpec *form_fields;
  size_t form_fields_len;
  SpecAnnotationList annotations;
} SpecField;

/* Reports whether expanding this field reveals further tree nodes. */
int spec_field_is_expandable(const SpecField *f);

typedef struct {
  char *name;
  char *section_id;
  char *doc;
  char *help;
  char *headline; /* class-level @Headline(text) default (YRD4), "" when
                     unannotated */
  char *maps_to;
  char *detailed_in;
  SpecField *fields;
  size_t fields_len;
  SpecAnnotationList annotations;
} SpecClass;

/* Returns the field named `name` on `cls`, or NULL. */
const SpecField *spec_class_field_named(const SpecClass *cls, const char *name);

/* ---- the link readers (`tom_specs_model_rules.md` §9.7) ------------------
 *
 * Over a class's or a field's annotation list, like the kind links above; the
 * value types are in `spec_model_links.h`. Each `int` reader returns 1 and
 * fills `*out` (release with the type's free function) when the annotation is
 * present, 0 when absent, leaving `*out` untouched. */

/* `@SyncedWith` — the sync of a section with its detail document. On a class,
 * absent means "not declared yet", not "nothing shared". */
int spec_annotations_synced_with(const SpecAnnotationList *l, SpecSync *out);
/* `@SummaryOf` — the detailed list this member summarises. */
int spec_annotations_summary_of(const SpecAnnotationList *l,
                                SpecSummaryOf *out);
/* `@DerivedFrom` — the derivation this member follows. */
int spec_annotations_derived_from(const SpecAnnotationList *l,
                                  SpecDerivation *out);
/* Every `@ExtractsLinks`, in source order (the annotation is repeatable);
 * `*out` is initialised by the callee (empty when there is none), release
 * with `spec_extracts_links_list_free`. */
void spec_annotations_extracts_links(const SpecAnnotationList *l,
                                     SpecExtractsLinksList *out);
/* `@SameAs` — the copy of a section held at another position. */
int spec_annotations_same_as(const SpecAnnotationList *l, SpecSameAs *out);
/* Whether `@SameAs` is present (without reading it). */
int spec_annotations_has_same_as(const SpecAnnotationList *l);

/* Reads the link qualifiers (`derivedFrom`, `inverseOf`, `summaryOf`) of one
 * `formFields[]` entry into `out`; a qualifier that is no object reads as
 * absent. */
void spec_form_field_links_from_json(const SomJson *ff, FormFieldSpec *out);
/* Frees the qualifiers of `ff` (they are freed with the model). */
void spec_form_field_links_free(FormFieldSpec *ff);

typedef struct {
  char *type;
  char *title;
  char *section_id;
  char *description;
  char *doc;
} SpecRoot;

typedef struct {
  char *name;
  SpecClass *cls;
} SpecClassEntry;

typedef struct {
  SpecRoot *roots;
  size_t roots_len;
  SpecClassEntry *classes; /* sorted by name (binary-searchable) */
  size_t classes_len;
  /* The same classes in the order the meta-data lists them (TS and Dart
   * `model.classes`); `classes_len` entries. The array is owned, the classes
   * are the ones `classes` owns. */
  const SpecClass **classes_in_order;
  long long model_version;
  char *model_version_label;
  /* Generation stamp. Every key is optional — a pre-stamp snapshot leaves the
   * `has_*` flag 0, which is *not* the same as a declared count of zero. C has
   * no calendar type, so the instant is carried as epoch seconds and the
   * sub-second part of the stamp is accepted but discarded. */
  int has_generated_at;
  long long generated_at; /* seconds since 1970-01-01T00:00:00Z */
  int has_meta_schema_version;
  long long meta_schema_version;
  int has_class_count;
  long long class_count;
  int has_root_count;
  long long root_count;
  char *container_root;
  SomJson *source; /* owned parsed tree; annotations borrow from it */
} SpecModel;

/* ---- generation stamp ---------------------------------------------------- */

#define SPEC_SECONDS_PER_DAY 86400LL
#define SPEC_DEFAULT_MAX_SNAPSHOT_AGE_SECONDS (14LL * SPEC_SECONDS_PER_DAY)

/* Parses the exporter's ISO-8601 stamp grammar
 * `YYYY-MM-DD[T ]hh:mm:ss[.fraction][Z|(+|-)hh[:]mm]` and writes the resulting
 * epoch seconds to `*out`. Returns 1 on success, 0 when `raw` does not match.
 *
 * The grammar is walked explicitly rather than handed to a platform parser, so
 * that all nine runtimes accept exactly the same set of strings: a zone-less
 * stamp is read as UTC (never local time), a day that does not exist in its
 * month is rejected rather than rolled over, and a date-only string is outside
 * the grammar. The fractional part is accepted and discarded. */
int spec_parse_stamp_timestamp(const char *raw, long long *out);

/* The verdict of comparing a snapshot's stamp against the world. */
typedef struct {
  int has_age;
  long long age_seconds;
  long long max_age_seconds;
  int has_declared_class_count;
  long long declared_class_count;
  long long actual_class_count;
  int has_declared_root_count;
  long long declared_root_count;
  long long actual_root_count;
} SpecModelStampCheck;

/* The snapshot is older than the threshold. */
int spec_stamp_check_is_aged(const SpecModelStampCheck *c);
/* The stamp's declared class count disagrees with what the snapshot carries. */
int spec_stamp_check_class_count_disagrees(const SpecModelStampCheck *c);
/* The stamp's declared root count disagrees with what the snapshot carries. */
int spec_stamp_check_root_count_disagrees(const SpecModelStampCheck *c);
/* Either count disagrees — the file was edited after export. */
int spec_stamp_check_counts_disagree(const SpecModelStampCheck *c);
/* Aged or edited: the snapshot should not be trusted as-is. */
int spec_stamp_check_is_stale(const SpecModelStampCheck *c);
/* Human-readable warnings, one per failed check, in age -> classes -> roots
 * order. Empty when the snapshot is sound. `out` is initialised by the callee;
 * the caller frees it with `som_strlist_free`. */
void spec_stamp_check_warnings(const SpecModelStampCheck *c, SomStrList *out);

/* Compares this model's stamp against `now_epoch_seconds` (seconds since the
 * Unix epoch) with `max_age_seconds` as the staleness threshold. */
SpecModelStampCheck spec_model_check_stamp(const SpecModel *m,
                                           long long max_age_seconds,
                                           long long now_epoch_seconds);

/* Whether `cls` is the CodeSpecs projection root (`@CodeSpecsProjection`). */
int spec_class_is_code_specs_projection(const SpecClass *cls);

/* Returns the class named `name`, or NULL. */
const SpecClass *spec_model_class_named(const SpecModel *m, const char *name);

/* Reports whether `root` is a generation input rather than a specification
 * document: its class carries the `@CodeSpecsProjection` marker, so it defines
 * what generation reaches and is neither filled nor extracted
 * (`codespecs_mapping.md` §8.4). Keyed on the annotation, never on a type name,
 * so the next projection is classified too. A root whose class is absent from
 * the model (a synthetic or truncated snapshot) is not a generation input: an
 * unknown class is not evidence. */
int spec_model_is_generation_input(const SpecModel *m, const SpecRoot *root);

/* Returns the document root whose `type` equals `type` (SOM §21), or NULL when
 * no root carries that type. On the NULL path, when `err` is non-NULL, writes
 * an owned message naming the missing type and the ones that do exist (caller
 * frees with `free`); on success `*err` is left untouched. Replaces the
 * recurring `roots.firstWhere((r) => r.type == …)` boilerplate. */
const SpecRoot *spec_model_root_by_type(const SpecModel *m, const char *type,
                                        char **err);

/* Decodes a meta-data JSON document. On failure returns NULL and, when `err` is
 * non-NULL, writes an owned error message. */
SpecModel *spec_model_from_json_str(const char *data, char **err);

/* Builds a model from an already-parsed meta-data JSON node. The node is
 * *borrowed* (annotation arguments point into it) and must outlive the model;
 * `spec_model_free` does not free it (unlike `spec_model_from_json_str`, which
 * owns the parsed tree). */
SpecModel *spec_model_from_json(const SomJson *root);

void spec_model_free(SpecModel *m);

/* Derives the `major.minor` DocSpecs version string from a model's integer
 * version and its optional free-form label (port of the Go
 * `SomModelVersionString` / Python `som_model_version_string`).
 *
 * When the label's `+`-stripped core has at least two dot-separated integer
 * components, those become `major.minor`; otherwise the result is `<major>.0`.
 * Owned result (caller frees with `free`). */
char *som_model_version_string(long long major, const char *label);

#endif /* SPEC_MODEL_H */
