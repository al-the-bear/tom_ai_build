/* spec_section_history — one section's history through a release, read from
 * the release's round change reports (`tom_specs_release_cycles.md`
 * §RCY-MRK-RND; the report format, `tom_specs_change_report.md`). A port of
 * the Dart reference `spec_section_history.dart`.
 *
 * spec_change_report_read reads a round report: its embedded section
 * (checked against `change-report/1.1`) and its changed sections as they
 * stood and stand. spec_section_history follows one section through the
 * reports of one release and writes the history document.
 *
 * Strings answered are owned unless said otherwise. */
#ifndef SPEC_SECTION_HISTORY_H
#define SPEC_SECTION_HISTORY_H

#include "som_json.h"
#include "som_util.h"
#include "spec_json_schema.h"

/* Why reports are not read, or no history is written from them. */
typedef enum {
  SPEC_SECTION_HISTORY_REFUSAL_NONE = 0,
  SPEC_SECTION_HISTORY_REFUSAL_REPORT_INVALID, /* `reportInvalid` */
  SPEC_SECTION_HISTORY_REFUSAL_NOT_ROUND,      /* `notRound` */
  SPEC_SECTION_HISTORY_REFUSAL_MIXED_RELEASES, /* `mixedReleases` */
} SpecSectionHistoryRefusalCode;

#define SPEC_SECTION_HISTORY_REFUSAL_CODE_COUNT 3
const char *
spec_section_history_refusal_code_name(SpecSectionHistoryRefusalCode c);

typedef struct {
  SpecSectionHistoryRefusalCode code;
  char *concerns; /* NULL for none */
  char *message;
} SpecSectionHistoryRefusal;

void spec_section_history_refusal_init(SpecSectionHistoryRefusal *r);
void spec_section_history_refusal_free(SpecSectionHistoryRefusal *r);
/* `{code, concerns, message}`. */
char *spec_section_history_refusal_to_json(const SpecSectionHistoryRefusal *r);

/* One changed section of a change report (`CS-<n>`). */
typedef struct {
  int number;
  char *document, *path, *chain;
  char *start; /* NULL when it did not exist then */
  char *now;   /* NULL when removed */
} SpecChangeReportSection;

/* `{number, document, path, chain, start, now}`. */
char *spec_change_report_section_to_json(const SpecChangeReportSection *s);

/* A change report as spec_change_report_read reads it. */
typedef struct {
  char *name;
  SomJson *data; /* the embedded section's value (an object) */
  SpecChangeReportSection *sections;
  size_t sections_len;
} SpecChangeReport;

void spec_change_report_free(SpecChangeReport *r);
/* A string member of the report's data (`kind`, `product`, `version`,
 * `round`, `step`, `fromCommit`, `toCommit`), NULL when absent or null.
 * Borrowed. */
const char *spec_change_report_str(const SpecChangeReport *r, const char *key);
/* The change entries (the data's `changes` array). Borrowed. */
const SomJson *spec_change_report_changes(const SpecChangeReport *r);
/* The planning writes (`planningWrites`), NULL when none. Borrowed. */
const SomJson *spec_change_report_planning_writes(const SpecChangeReport *r);

/* Reads the change report `markdown`, called `name`; its embedded section is
 * checked against `change-report.schema.json` found by `schemas` (NULL: the
 * bundled copies). Returns 1 filling `*out`; 0 with `*refusal`
 * (`reportInvalid`; initialised by the callee). */
int spec_change_report_read(const char *markdown, const char *name,
                            SpecSchemaResolver *schemas, SpecChangeReport *out,
                            SpecSectionHistoryRefusal *refusal);

/* One round of a section's history. */
typedef struct {
  const SpecChangeReport *report;         /* borrowed */
  const SpecChangeReportSection *section; /* borrowed */
  const SomJson **changes;                /* borrowed entries */
  size_t changes_len;
} SpecSectionRound;

/* What spec_section_history answers. */
typedef struct {
  char *section;
  char *document;                         /* NULL without history */
  char *chain;                            /* NULL without history */
  const SpecChangeReport *const *reports; /* borrowed */
  size_t reports_len;
  SpecSectionRound *rounds;
  size_t rounds_len;
  char *markdown; /* NULL without history */
} SpecSectionHistory;

void spec_section_history_free(SpecSectionHistory *h);
/* `{section, document, chain, reports, newestCommit, rounds, noHistory}`. */
char *spec_section_history_to_json(const SpecSectionHistory *h);

/* The history of the section `section` through the round reports `reports`
 * (borrowed; they must outlive `*out`) of one release, in round order;
 * `chain` and `document` may be NULL. Returns 1 filling `*out`; 0 with
 * `*refusal` (`notRound`, `mixedReleases`). */
int spec_section_history(const SpecChangeReport *const *reports,
                         size_t reports_len, const char *section,
                         const char *chain, const char *document,
                         SpecSectionHistory *out,
                         SpecSectionHistoryRefusal *refusal);

#endif /* SPEC_SECTION_HISTORY_H */
