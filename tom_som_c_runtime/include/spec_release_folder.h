/* spec_release_folder — a release folder created from its base release's
 * folder (`tom_specs_release_cycles.md` §RCY-FLD-CRE, §RCY-FLD-INI; the
 * release document `PRM`, `tom_specs_model_rules.md` §2.7).
 *
 * spec_create_release_folder is pure: it takes the base folder's documents
 * and its `PRM` as data and answers what the new folder holds — every base
 * document with its heading change ids stripped, and a new `PRM` with its
 * release part filled in and the base's open state carried over. Reading and
 * writing the files is the caller's (`tomspecs :spec-release-create`).
 *
 * A port of the Dart reference `release/spec_release_folder.dart`. */
#ifndef SPEC_RELEASE_FOLDER_H
#define SPEC_RELEASE_FOLDER_H

#include <stddef.h>

#include "som_util.h"
#include "spec_document.h"
#include "spec_document_set.h"
#include "spec_json_schema.h"
#include "spec_model.h"
#include "spec_release.h"

/* Why a release folder is not created, in the order the checks run. */
typedef enum {
  SPEC_RELEASE_FOLDER_KIND_INVALID,
  SPEC_RELEASE_FOLDER_PRODUCT_MISSING,
  SPEC_RELEASE_FOLDER_VERSION_INVALID,
  SPEC_RELEASE_FOLDER_INITIAL_WITH_BASE,
  SPEC_RELEASE_FOLDER_BASE_MISSING,
  SPEC_RELEASE_FOLDER_BASE_PRM_INVALID,
  SPEC_RELEASE_FOLDER_PRODUCT_MISMATCH,
  SPEC_RELEASE_FOLDER_BASE_NOT_RELEASED,
  SPEC_RELEASE_FOLDER_BASE_VERSION_INVALID,
  SPEC_RELEASE_FOLDER_VERSION_NOT_ABOVE,
  SPEC_RELEASE_FOLDER_VERSION_BUMP,
  SPEC_RELEASE_FOLDER_VERSION_USED,
  SPEC_RELEASE_FOLDER_LINE_IN_WORK,
  SPEC_RELEASE_FOLDER_BASE_DOCUMENTS,
  SPEC_RELEASE_FOLDER_BASE_DEPENDENCY_CHANGES
} SpecReleaseFolderRefusalCode;

/* The code's name (`kindInvalid`, …); static. */
const char *
spec_release_folder_refusal_code_name(SpecReleaseFolderRefusalCode code);

/* A release folder spec_create_release_folder does not create. Strings owned;
 * `concerns` and `set_json` may be NULL. */
typedef struct {
  SpecReleaseFolderRefusalCode code;
  char *concerns;
  /* The refusal of the base's document set as compact JSON, for
   * SPEC_RELEASE_FOLDER_BASE_DOCUMENTS. */
  char *set_json;
  char *message;
} SpecReleaseFolderRefusal;

void spec_release_folder_refusal_init(SpecReleaseFolderRefusal *r);
void spec_release_folder_refusal_free(SpecReleaseFolderRefusal *r);
/* `{code, concerns, set, message}`. Owned. */
char *spec_release_folder_refusal_to_json(const SpecReleaseFolderRefusal *r);

/* The base release of a new release folder: its documents (by file name, in
 * the order read; the files of one root are fragments of one document) and
 * its `PRM`. Borrowed. */
typedef struct {
  const SpecNamedDocument *documents;
  size_t documents_len;
  const char *prm_name;
  const SpecDocument *prm;
} SpecReleaseFolderBase;

/* What spec_create_release_folder is asked for. `line`, `prm_name`, `date`,
 * `author` may be NULL; `base` NULL for the initial development; `releases`
 * (may be empty) are the product's other releases; `schemas` may be NULL. */
typedef struct {
  const char *product, *version, *kind, *line;
  const SpecReleaseFolderBase *base;
  const SpecRelease *const *releases;
  size_t releases_len;
  const char *prm_name;
  SpecSchemaResolver *schemas;
  const char *date, *author;
} SpecReleaseFolderRequest;

/* The release part's keys, in the order written. */
#define SPEC_RELEASE_FOLDER_PART_LEN 6
extern const char *const SPEC_RELEASE_FOLDER_PART_KEYS[];

/* What a new release folder holds. Everything owned. */
typedef struct {
  char *prm_name;
  SpecDocument *prm;
  /* The documents, by the base's file names in the base's order. */
  SomStrList document_names;
  SpecDocument **documents;
  /* Per document (or fragment) that held some, the paths whose heading
   * change ids were stripped, sorted. */
  SomStrList stripped_names;
  SomStrList *stripped;
  /* The release part: product, version, kind, line, status, base (NULL for
   * the initial development); SPEC_RELEASE_FOLDER_PART_KEYS' order. */
  char *release[SPEC_RELEASE_FOLDER_PART_LEN];
  SomStrList carried_dependency_changes, left_dependency_changes;
  SomStrList carried_sync_points, left_sync_points;
  SomStrList carried_providers;
} SpecReleaseFolder;

void spec_release_folder_free(SpecReleaseFolder *f);
/* The canonical JSON form (without the documents). Owned. */
char *spec_release_folder_to_json(const SpecReleaseFolder *f);

/* The dependency change statuses of a finished change (not carried over). */
extern const char *const SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES[];
#define SPEC_FINISHED_DEPENDENCY_CHANGE_STATUSES_COUNT 2
/* The synchronization point states of a point not yet reached (carried). */
extern const char *const SPEC_OPEN_SYNC_POINT_STATES[];
#define SPEC_OPEN_SYNC_POINT_STATES_COUNT 2
/* The author a new `PRM`'s first revision entry names by default. */
#define SPEC_RELEASE_FOLDER_AUTHOR "tomspecs :spec-release-create"
/* The status a new release folder's `PRM` is written with. */
#define SPEC_NEW_RELEASE_STATUS "planned"

/* The release folder of `request` (`tom_specs_release_cycles.md`
 * §RCY-FLD-CRE): 1 with `*out` filled, or 0 with `*refusal` filled (the
 * checks run in the order of SpecReleaseFolderRefusalCode, the first that
 * fails refuses). */
int spec_create_release_folder(const SpecModel *model,
                               const SpecReleaseFolderRequest *request,
                               SpecReleaseFolder *out,
                               SpecReleaseFolderRefusal *refusal);

/* Compares two semantic versions by precedence (Semantic Versioning, item
 * 11): negative, 0 or positive. */
int spec_compare_release_versions(const char *a, const char *b);

/* Which part of `base`'s `major.minor.patch` rises to `version`: `major`,
 * `minor`, `patch` (static), or NULL. */
const char *spec_release_version_bump(const char *base, const char *version);

#endif /* SPEC_RELEASE_FOLDER_H */
