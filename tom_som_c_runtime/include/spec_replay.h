/* spec_replay — a replay: another line's released release run again as a new
 * patch release once the release that receives it is past Phase 3
 * (`tom_specs_release_cycles.md` §RCY-PAR-REP), and the debt recorded before
 * it. A port of the Dart reference `release/spec_replay.dart`: spec_replay
 * (`replay`), spec_owe_replay (`oweReplay`) and spec_owed_replay_states
 * (`owedReplayStates`), on the release folder (spec_release_folder) and the
 * release reader's `owedReplays` (SpecOwedReplay).
 *
 * Every string a record holds is owned by it; every input is borrowed. */
#ifndef SPEC_REPLAY_H
#define SPEC_REPLAY_H

#include <stddef.h>

#include "som_util.h"
#include "spec_document.h"
#include "spec_json_schema.h"
#include "spec_model.h"
#include "spec_release.h"
#include "spec_release_folder.h"

/* Why spec_replay or spec_owe_replay refuses (SpecReplayRefusalCode). */
typedef enum {
  SPEC_REPLAY_PRM_INVALID,
  SPEC_REPLAY_NOT_RELEASED,
  SPEC_REPLAY_PRODUCT_MISMATCH,
  SPEC_REPLAY_ALREADY_TAKEN_IN,
  SPEC_REPLAY_WRONG_DIRECTION,
  SPEC_REPLAY_UNKNOWN_ITEM,
  SPEC_REPLAY_NOTHING_TO_REPLAY,
  SPEC_REPLAY_KIND_REFUSES_CATEGORY,
  SPEC_REPLAY_NOT_IN_WORK
} SpecReplayRefusalCode;
#define SPEC_REPLAY_REFUSAL_CODES_COUNT 9

/* `prmInvalid`, `notReleased`, …; static. */
const char *spec_replay_refusal_code_name(SpecReplayRefusalCode code);

/* A refused replay: nothing is set up. `concerns` NULL when it concerns no one
 * thing. */
typedef struct {
  SpecReplayRefusalCode code;
  char *concerns;
  char *message; /* NULL while none */
} SpecReplayRefusal;

void spec_replay_refusal_init(SpecReplayRefusal *r);
void spec_replay_refusal_free(SpecReplayRefusal *r);
/* `{code, concerns, message}`. Owned. */
char *spec_replay_refusal_to_json(const SpecReplayRefusal *r);

/* One item set up by a replay; `title` and `category` may be NULL. */
typedef struct {
  char *item, *replaces, *title, *category;
} SpecReplayedItem;

/* What spec_replay sets up: the new patch release folder (its `prm` holds the
 * replayed items and the version in its `replays`). */
typedef struct {
  SpecReleaseFolder folder;
  char *replayed;
  SpecReplayedItem *items;
  size_t items_len;
} SpecReplayResult;

void spec_replay_result_free(SpecReplayResult *r);
/* `{folder, replayed, items}` (without the documents). Owned. */
char *spec_replay_result_to_json(const SpecReplayResult *r);

/* What spec_replay is asked for. `line` NULL: the line of `onto`; `select`
 * NULL: every item not dropped or moved; `prm_name`, `date`, `author` and
 * `schemas` may be NULL. */
typedef struct {
  const SpecDocument *items; /* the replayed release's `PRM` */
  const SpecReleaseFolderBase *onto;
  const char *version;
  const char *line;
  const SomStrList *select;
  const SpecRelease *const *releases;
  size_t releases_len;
  const char *prm_name;
  SpecSchemaResolver *schemas;
  const char *date, *author;
} SpecReplayRequest;

/* Sets up a replay of the released release `items` as a new patch release on
 * the released release `onto` (the Dart `replay`): 1 with `*out` filled; 0
 * with `*refusal` (a replay refusal) or `*folder_refusal` (the release
 * folder's) filled — `*which` says which: 0 replay, 1 folder. */
int spec_replay(const SpecModel *model, const SpecReplayRequest *request,
                SpecReplayResult *out, SpecReplayRefusal *refusal,
                SpecReleaseFolderRefusal *folder_refusal, int *which);

/* What spec_owe_replay records. */
typedef struct {
  /* The release document with the owed replay recorded (heap); NULL when it
   * was owed already (the given document stands). */
  SpecDocument *prm;
  char *version;
  char *entry; /* the entry's id, new or the one recording it already */
  int already_owed;
} SpecOweReplayResult;

void spec_owe_replay_result_free(SpecOweReplayResult *r);
/* `{version, entry, alreadyOwed}`. Owned. */
char *spec_owe_replay_result_to_json(const SpecOweReplayResult *r);

/* Records in the release document `release` of a release in work that it
 * owes a replay of the released release `items` (the Dart `oweReplay`): 1
 * with `*out`, 0 with `*refusal`. `date` may be NULL. */
int spec_owe_replay(const SpecModel *model, const SpecDocument *release,
                    const SpecDocument *items, const char *date,
                    SpecOweReplayResult *out, SpecReplayRefusal *refusal);

/* An owed replay and the release documents settling it (SpecOwedReplayState):
 * `owed` borrowed from the release; `settled_by` the names of the product's
 * release documents whose `replays` name the version. */
typedef struct {
  const SpecOwedReplay *owed;
  SomStrList settled_by;
} SpecOwedReplayState;

/* `{owed, settled, settledBy}`. Owned. */
char *spec_owed_replay_state_to_json(const SpecOwedReplayState *s);
/* `{path, id, version, date}`. Owned. */
char *spec_owed_replay_to_json(const SpecOwedReplay *o);

/* The owed replays of `release`, each settled once a release document of its
 * product among `product` names the version in its `replays` (the Dart
 * `owedReplayStates`). `*out` (length `*out_len`) owned: free with
 * spec_owed_replay_states_free. */
void spec_owed_replay_states(const SpecRelease *release,
                             const SpecRelease *const *product,
                             size_t product_len, SpecOwedReplayState **out,
                             size_t *out_len);
void spec_owed_replay_states_free(SpecOwedReplayState *states, size_t len);

#endif /* SPEC_REPLAY_H */
