/* spec_round_end — the end of a review round of a release in work
 * (`tom_specs_release_cycles.md` §RCY-MRK-RND): the round change report's
 * data and the `change-report/1.0` DocSpecs Markdown with its embedded YAML
 * section, then every release change mark of the documents removed while
 * reviewers' proposals stay; and the base-to-release report of a release
 * (§RCY-MRK-REP). A port of the Dart reference `spec_round_end.dart` (with
 * `specPlanningWrites` of `spec_dep_update.dart`).
 *
 * Strings answered are owned unless said otherwise. */
#ifndef SPEC_ROUND_END_H
#define SPEC_ROUND_END_H

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_document_set.h"
#include "spec_embedded.h"
#include "spec_json_schema.h"
#include "spec_model.h"
#include "spec_release.h"
#include "spec_version_compare.h"

/* The DocSpecs schema of a change report. */
#define SPEC_CHANGE_REPORT_DOCSPEC "change-report/1.0"
/* The DocSpecs schema of a change report listing planning writes. */
#define SPEC_CHANGE_REPORT_PLANNING_DOCSPEC "change-report/1.2"
/* The `$id` of the JSON Schema of a change report's embedded section. */
#define SPEC_CHANGE_REPORT_SCHEMA_ID                                           \
  "https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/"   \
  "change-report/1.1/change-report.schema.json"
/* The media type of a change report's embedded section. */
#define SPEC_CHANGE_REPORT_MEDIA_TYPE                                          \
  "application/vnd.tom.tomspecs.change-report+yaml"
/* The media type of the dependency changes (`DEPCH`). */
#define SPEC_DEP_CHANGES_MEDIA_TYPE                                            \
  "application/vnd.tom.tomspecs.dependency-changes+yaml"

/* The planning places of a dependency change entry. */
extern const char *const SPEC_DEP_PLANNING_PLACES[];
#define SPEC_DEP_PLANNING_PLACES_COUNT 5

/* The planning writes among `changes` (spec_diff_embedded_values of a value
 * of the content `def`, may be NULL): by index, ascending, into `out`
 * (`*out_len`; owned, NULL when none). */
void spec_planning_writes(const SpecEmbeddedContent *def,
                          const SpecEmbeddedChanges *changes, size_t **out,
                          size_t *out_len);

/* Why a round is not ended. */
typedef enum {
  SPEC_ROUND_END_REFUSAL_NONE = 0,
  SPEC_ROUND_END_REFUSAL_PRM_INVALID,    /* `prmInvalid` */
  SPEC_ROUND_END_REFUSAL_NOT_IN_WORK,    /* `notInWork` */
  SPEC_ROUND_END_REFUSAL_FROM_DOCUMENTS, /* `fromDocuments` */
  SPEC_ROUND_END_REFUSAL_TO_DOCUMENTS,   /* `toDocuments` */
} SpecRoundEndRefusalCode;

#define SPEC_ROUND_END_REFUSAL_CODE_COUNT 4
const char *spec_round_end_refusal_code_name(SpecRoundEndRefusalCode c);

typedef struct {
  SpecRoundEndRefusalCode code;
  char *concerns; /* NULL for none */
  char *set;      /* the document set's refusal (JSON), NULL for none */
  char *message;
} SpecRoundEndRefusal;

void spec_round_end_refusal_init(SpecRoundEndRefusal *r);
void spec_round_end_refusal_free(SpecRoundEndRefusal *r);
/* `{code, concerns, set, message}`. */
char *spec_round_end_refusal_to_json(const SpecRoundEndRefusal *r);

/* The release a round of `prm` ends in: read and in work. NULL with
 * `*refusal` (`prmInvalid`, `notInWork`). Free with spec_release_free and
 * free(). */
SpecRelease *spec_round_end_release(const SpecModel *model,
                                    const SpecDocument *prm,
                                    SpecRoundEndRefusal *refusal);

/* One change of the round with its attribution. */
typedef struct {
  char *document;
  SpecVersionChange change;
  char *chain;
  SomStrList change_items;
  int unattributed;
  char *embedded_section; /* NULL for none */
  size_t *planning;       /* planning writes among the embedded changes */
  size_t planning_len;
} SpecRoundChange;

/* The report entry (`$defs/change`), a JSON object (owned). */
SomJson *spec_round_change_report_entry(const SpecRoundChange *c);

/* A section the round changed. */
typedef struct {
  int number;
  char *document, *path, *chain;
  char *start; /* NULL when it did not exist then */
  char *now;   /* NULL when removed */
  size_t *changes;
  size_t changes_len, changes_cap;
} SpecRoundSection;

/* A value whose release change marks were removed. */
typedef struct {
  char *path;
  char *field; /* NULL for content */
} SpecRemovedMarks;

/* One planning write of the dependency update. */
typedef struct {
  char *document, *path;
  char *section; /* NULL for none */
  SpecEmbeddedChange change;
} SpecPlanningWrite;

/* The entry address (`DEPCH#DEP-2`) or NULL. */
char *spec_planning_write_address(const SpecPlanningWrite *w);
/* The entry of the report's `planningWrites` (owned JSON object). */
SomJson *spec_planning_write_to_json_value(const SpecPlanningWrite *w);

/* A file whose release change marks were removed. */
typedef struct {
  char *file;
  SpecDocument *document; /* heap, owned */
  SpecRemovedMarks *removed;
  size_t removed_len;
} SpecRoundEndCleaned;

/* What spec_round_end answers. */
typedef struct {
  char *product, *version, *kind; /* the release part; each may be NULL */
  char *round;
  char *step; /* NULL for none */
  char *from_commit, *to_commit;
  SomStrList documents;
  SpecRoundChange *changes;
  size_t changes_len;
  SpecRoundSection *sections;
  size_t sections_len;
  SpecPlanningWrite *planning_writes;
  size_t planning_writes_len;
  SomJson *data; /* the report's embedded value */
  char *report;  /* the report, ending with a line break */
  SpecRoundEndCleaned *cleaned;
  size_t cleaned_len;
} SpecRoundEnd;

void spec_round_end_free(SpecRoundEnd *r);
/* How many changes were made without a mark. */
size_t spec_round_end_unattributed(const SpecRoundEnd *r);
/* The canonical JSON form (without the report's text and the documents). */
char *spec_round_end_to_json(const SpecRoundEnd *r);

/* Ends the round `round` of the release `prm` (see the Dart reference
 * `roundEnd`). `step` may be NULL; `schemas` NULL: the bundled copies.
 * Returns 1 filling `*out`; 0 with `*refusal` (initialised by the callee). */
int spec_round_end(const SpecModel *model, const SpecDocument *prm,
                   const SpecNamedDocument *from, size_t from_len,
                   const SpecNamedDocument *to, size_t to_len,
                   const char *round, const char *step, const char *from_commit,
                   const char *to_commit, int report_only,
                   SpecSchemaResolver *schemas, SpecRoundEnd *out,
                   SpecRoundEndRefusal *refusal);

/* The base-to-release report of a release (see the Dart reference
 * `baseToReleaseReport`): `base` may be empty (an initial development);
 * `kind` and `base_version` may be NULL. */
int spec_base_to_release_report(const SpecModel *model,
                                const SpecNamedDocument *base, size_t base_len,
                                const SpecNamedDocument *release,
                                size_t release_len, const char *product,
                                const char *version, const char *kind,
                                const char *base_version,
                                SpecSchemaResolver *schemas, SpecRoundEnd *out,
                                SpecRoundEndRefusal *refusal);

/* The section-id chain of the section `section` of `document`; NULL when no
 * root of `model` has its first segment. */
char *spec_section_chain(const SpecModel *model, const SpecDocument *document,
                         const char *section);

#endif /* SPEC_ROUND_END_H */
