/* spec_change_set — the change set of a release written: change items added,
 * taken, removed, dropped and moved in its `PRM`
 * (`tom_specs_release_cycles.md` §RCY-MOD, the planning of a release).
 *
 * spec_apply_change_set_ops is the `PRM` half of a change item: the
 * extension's planning tool writes the todo half (`change_item` on the
 * todo). It is planning state, not a specification change: no change marks
 * and no heading change ids are written.
 *
 * A port of the Dart reference `release/spec_change_set.dart`. */
#ifndef SPEC_CHANGE_SET_H
#define SPEC_CHANGE_SET_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_model.h"

/* Why an operation is refused. */
typedef enum {
  SPEC_CHANGE_SET_INVALID_OP,
  SPEC_CHANGE_SET_RELEASE_CLOSED,
  SPEC_CHANGE_SET_INITIAL_DEVELOPMENT,
  SPEC_CHANGE_SET_KIND_REFUSES_CATEGORY,
  SPEC_CHANGE_SET_FEATURE_BLOCKED,
  SPEC_CHANGE_SET_TODO_IN_SET,
  SPEC_CHANGE_SET_WRONG_STATUS,
  SPEC_CHANGE_SET_UNKNOWN_ITEM,
  SPEC_CHANGE_SET_UNKNOWN_LINK
} SpecChangeSetRefusalCode;
#define SPEC_CHANGE_SET_REFUSAL_CODE_COUNT 9

/* The code's name (`invalidOp`, …); static. */
const char *spec_change_set_refusal_code_name(SpecChangeSetRefusalCode code);

/* The categories as the operations write them, A to F, and the model's
 * names they stand for (`aRequest` …), in order. */
extern const char *const SPEC_CHANGE_CATEGORY_LETTERS[][2];
#define SPEC_CHANGE_CATEGORY_LETTERS_COUNT 6
/* The sources a change item comes from (`ChangeSource`). */
extern const char *const SPEC_CHANGE_SOURCES[];
#define SPEC_CHANGE_SOURCES_COUNT 5
/* The link prefixes and the form field each goes to. */
extern const char *const SPEC_CHANGE_LINK_FIELDS[][2];
#define SPEC_CHANGE_LINK_FIELDS_COUNT 6
/* The statuses an item may be `remove`d in. */
extern const char *const SPEC_REMOVABLE_ITEM_STATUSES[];
#define SPEC_REMOVABLE_ITEM_STATUSES_COUNT 2

/* One operation on a change set (`{op: add, todo: …}`). Strings owned, NULL
 * when absent; `op` is never NULL. */
typedef struct {
  char *op, *item, *todo, *category, *title, *source;
  SomStrList links;
  char *status, *reason, *to;
} SpecChangeSetOp;

/* `json` read as an operation; values are taken as written. */
void spec_change_set_op_from_json(const SomJson *json, SpecChangeSetOp *out);
void spec_change_set_op_free(SpecChangeSetOp *op);
/* The canonical JSON form. Owned. */
char *spec_change_set_op_to_json(const SpecChangeSetOp *op);

/* What one operation did, or why it was refused. Strings owned. */
typedef struct {
  size_t index;
  char *op;
  char *item;   /* NULL: none */
  char *status; /* NULL when refused; `removed` for a remove */
  SomStrList confirm;
  int refused; /* 1 when refused: `code` and `message` say why */
  SpecChangeSetRefusalCode code;
  char *message;
} SpecChangeSetOpResult;

/* What spec_apply_change_set_ops answers. */
typedef struct {
  SpecChangeSetOpResult *ops;
  size_t ops_len;
  /* The new `PRM` when every operation was applied; NULL when one was
   * refused. Owned. */
  SpecDocument *prm;
  /* `run` with a Blueprint, else `notRun` (static). */
  const char *feature_check;
} SpecChangeSetResult;

void spec_change_set_result_free(SpecChangeSetResult *r);
/* `{applied, featureCheck, ops}`. Owned. */
char *spec_change_set_result_to_json(const SpecChangeSetResult *r);

/* Applies `ops` to the change set of the release document `prm` (never
 * changed), in order and all or nothing (`tom_specs_release_cycles.md`
 * §RCY-MOD). `blueprint` may be NULL (the feature check is not run). 1 with
 * `*out` filled; 0 with `*error` (owned) when `prm` holds no release
 * (`prmInvalid`). */
int spec_apply_change_set_ops(const SpecModel *model, const SpecDocument *prm,
                              const SpecChangeSetOp *ops, size_t len,
                              const SpecDocument *blueprint,
                              SpecChangeSetResult *out, char **error);

/* `{code: prmInvalid, message}` of an error `message`. Owned. */
char *spec_change_set_error_to_json(const char *message);

#endif /* SPEC_CHANGE_SET_H */
