/* spec_release_report — a release's change report
 * (`tom_specs_release_cycles.md` §RCY-MRK-REP): its round reports in order, the
 * base-to-release report, the completeness check (every change from the base is
 * in a round report) and the index `change-report/1.1`. A port of the Dart
 * reference `spec_release_report.dart`. Git access and writing the files stay
 * in `tomspecs :spec-release-report`.
 *
 * Strings answered are owned unless said otherwise. */
#ifndef SPEC_RELEASE_REPORT_H
#define SPEC_RELEASE_REPORT_H

#include "som_util.h"
#include "spec_diff.h"
#include "spec_document_set.h"
#include "spec_json_schema.h"
#include "spec_model.h"
#include "spec_round_end.h"

/* The DocSpecs schema of the release report's index. */
#define SPEC_RELEASE_REPORT_INDEX_DOCSPEC "change-report/1.1"

/* A part of the generated artefacts the report covers. */
typedef struct {
  const char *part;
  int given;
  const char *summary;
} SpecReleaseArtefactPart;

/* A round report given to spec_release_report: its file name and text. */
typedef struct {
  const char *name;
  const char *text;
} SpecNamedReport;

/* Why no release report is written: a round report refused
 * (`reportInvalid`, `notRound`) or a document set refused (`fromDocuments`,
 * `toDocuments`). */
typedef struct {
  const char *code; /* static; NULL for none */
  char *message;
} SpecReleaseReportRefusal;

void spec_release_report_refusal_free(SpecReleaseReportRefusal *r);

/* What spec_release_report answers. */
typedef struct {
  SomStrList round_files; /* `rounds/<nn>_<round>.change-report.md` */
  SomStrList round_texts; /* their texts */
  SpecRoundEnd base_to_release;
  SpecDiff diff;
  size_t *escaped; /* indices into base_to_release.changes */
  size_t escaped_len;
  int checked;
  SpecReleaseArtefactPart *artefacts; /* borrowed strings */
  size_t artefacts_len;
  char *index;
  SomStrList not_covered;
} SpecReleaseReport;

void spec_release_report_free(SpecReleaseReport *r);
/* The escape entry of the change `i` of the base-to-release report
 * (`{code, document, path, field, kind, what, message}`). */
char *spec_escaped_change_to_json(const SpecRoundChange *c);
/* The canonical JSON form. */
char *spec_release_report_to_json(const SpecReleaseReport *r);

/* The release report (see the Dart reference `releaseReport`): `rounds` the
 * round reports in order; `base` NULL for an initial development; `kind`,
 * `base_version` may be NULL; `artefacts` (borrowed) and `not_covered` as
 * given. Returns 1 filling `*out`; 0 with `*refusal`. */
int spec_release_report(const SpecModel *model, const SpecNamedReport *rounds,
                        size_t rounds_len, const SpecNamedDocument *base,
                        size_t base_len, int has_base,
                        const SpecNamedDocument *release, size_t release_len,
                        const char *product, const char *version,
                        const char *kind, const char *base_version,
                        const SpecReleaseArtefactPart *artefacts,
                        size_t artefacts_len, const SomStrList *not_covered,
                        SpecSchemaResolver *schemas, SpecReleaseReport *out,
                        SpecReleaseReportRefusal *refusal);

#endif /* SPEC_RELEASE_REPORT_H */
