/* spec_dep_check — the dependency double check
 * (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs
 * :spec-dep-check`): the two records of every dependency change and every
 * change item — the release document `PRM` and the todo files — compared,
 * read-only.
 *
 * The `PRM` side is a SpecRelease; the todo side is a neutral snapshot,
 * SpecDepTodo, which the caller reads from the todo files, so the check
 * itself reads no file and runs alike in every runtime.
 *
 * A port of the Dart reference `release/spec_dep_check.dart`: its
 * `checkDependencies` is spec_check_dependencies, its `phaseAfterGate`
 * spec_phase_after_gate. */
#ifndef SPEC_DEP_CHECK_H
#define SPEC_DEP_CHECK_H

#include <stddef.h>

#include "som_json.h"
#include "som_util.h"
#include "spec_document.h"
#include "spec_release.h"

/* The code of a double-check finding, in the reference's order. */
typedef enum {
  /* A dependency change with no generated todo that resolves to a live
   * record (an entry absent at `--since` is excused). */
  SPEC_DEP_CHECK_DEP_NOT_FILED,
  /* A todo whose `source` names an entry of this `PRM` that does not
   * exist. */
  SPEC_DEP_CHECK_DEP_ORPHAN_TODO,
  /* An entry's recorded status or flow status differs from its todo's, or a
   * generated todo's `source` names another entry and is not accepted as
   * shared. */
  SPEC_DEP_CHECK_DEP_STATE_MISMATCH,
  /* A generated todo's body (its interface extract) differs from the current
   * interface section; `side` says who changed it. */
  SPEC_DEP_CHECK_DEP_BODY_DRIFT,
  /* A member of a generated group that no entry lists. */
  SPEC_DEP_CHECK_DEP_ADDED_TODO,
  /* A taken item or feature needs a dependency change that is not ready by
   * the gate (or, without a gate, not planned available by the release). */
  SPEC_DEP_CHECK_DEP_NOT_AVAILABLE,
  /* An entry no change item, feature or stage needs. */
  SPEC_DEP_CHECK_DEP_UNNEEDED,
  /* An interface of the integration specification naming a provider, with no
   * dependency change for it and not offered as is. */
  SPEC_DEP_CHECK_DEP_MISSING,
  /* A generated todo resolving to a deleted record. */
  SPEC_DEP_CHECK_DEP_REF_DELETED,
  /* A change item whose `todo` does not resolve. */
  SPEC_DEP_CHECK_CI_NO_TODO,
  /* A todo whose `change_item` names an item this `PRM` lacks, or one
   * dropped or moved. */
  SPEC_DEP_CHECK_CI_TODO_NOT_IN_SET,
  /* An item taken or later whose todo is cancelled, or one delivered whose
   * todo is open. */
  SPEC_DEP_CHECK_CI_STATE_MISMATCH,
  /* Two todos naming one change item. */
  SPEC_DEP_CHECK_CI_TWO_TODOS,
  /* A todo file that does not parse. */
  SPEC_DEP_CHECK_TODO_FILE_UNREADABLE
} SpecDepCheckCode;
#define SPEC_DEP_CHECK_CODE_COUNT 14

/* The code's name (`depNotFiled`, …, `todoFileUnreadable`); static. */
const char *spec_dep_check_code_name(SpecDepCheckCode code);

/* The process entry of a todo as the check reads it: a state-only process (a
 * flow) with its owner quest (NULL: the todo's own) and status (NULL: none).
 * Strings owned by the todo. */
typedef struct {
  char *process, *owner, *status;
} SpecDepTodoProcess;

/* One todo as the double check reads it: a record of the quests' todo files
 * (live, archived or deleted), pointers already resolved. Every string is
 * owned (NULL for absent); free with spec_dep_todo_free. */
typedef struct {
  char *ref; /* `<quest>/<id>` */
  char *status, *source, *change_item, *body, *body_type;
  char *due;   /* the provider's expected availability, as written */
  char *file;  /* the file it was read from */
  int deleted; /* the record is in a `-deleted` sibling */
  SpecDepTodoProcess *processes;
  size_t processes_len;
  SomStrList members; /* a group's `comprised_of`, each `<quest>/<id>` */
  char *title, *description, *group_kind, *product;
  SomStrList blocked_by, dependencies;
  char *filed_by_todo; /* `filed_by.todo`, as written */
} SpecDepTodo;

/* An empty todo (every list empty, every string NULL). */
void spec_dep_todo_init(SpecDepTodo *t);
/* Reads the snapshot form the conformance cases use (`ref`, `status`,
 * `source`, `change_item`, `body`, `body_type`, `due`, `file`, `deleted`,
 * `processes` [{process, owner, status}], `members`, `title`,
 * `description`, `group_kind`, `product`, `blocked_by`, `dependencies`,
 * `filed_by` {todo}) into `*out` (initialised by the callee). */
void spec_dep_todo_from_json(const SomJson *json, SpecDepTodo *out);
void spec_dep_todo_free(SpecDepTodo *t);
/* The quest part of the todo's ref ("" without one). Owned. */
char *spec_dep_todo_quest(const SpecDepTodo *t);

/* One finding. Strings owned; `entry`, `item`, `todo` and `side` may be
 * NULL. `entry` is the dependency change (`DEP-<n>`) or interface it
 * concerns, `item` the change item (`CHI-ITEM-<n>`), `todo` the todo
 * (`<quest>/<id>`) or file; `side` (depBodyDrift) `ours`, `theirs`, `both`
 * or `unknown`. */
typedef struct {
  SpecDepCheckCode code;
  char *entry, *item, *todo, *side;
  char *detail;
} SpecDepCheckFinding;

/* `{code, entry?, item?, todo?, side?, detail}` (absent parts left out).
 * Owned. */
char *spec_dep_check_finding_to_json(const SpecDepCheckFinding *f);
/* `[<code>] <entry|item|todo> (<side>): <detail>`, as Dart's `toString`.
 * Owned. */
char *spec_dep_check_finding_to_string(const SpecDepCheckFinding *f);

/* The result: the findings in check order. */
typedef struct {
  SpecDepCheckFinding *findings;
  size_t len, cap;
} SpecDepCheckResult;

void spec_dep_check_result_free(SpecDepCheckResult *r);
/* `clean` or `findings`; static. */
const char *spec_dep_check_result_outcome(const SpecDepCheckResult *r);
/* `{outcome, findings}`. Owned. */
char *spec_dep_check_result_to_json(const SpecDepCheckResult *r);

/* The integration specification at a commit (`integrationAt`), for the side
 * of a drift. Borrowed. */
typedef struct {
  const char *commit;
  const SpecDocument *document;
} SpecDepIntegrationAt;

/* The options of spec_check_dependencies; every part borrowed, a zeroed
 * struct (or NULL) for none. */
typedef struct {
  /* The todo files that did not parse (todoFileUnreadable). */
  const char *const *unreadable;
  size_t unreadable_len;
  /* The product's other open `PRM`s (`otherReleases`, `--prm-set`): a
   * generated todo whose `source` names one of their entries is accepted
   * when that entry names the same interface and the body shows no drift. */
  const SpecRelease *const *other_releases;
  size_t other_releases_len;
  /* The entry ids absent at `--since` (`excusedEntries`), never
   * depNotFiled. */
  const char *const *excused_entries;
  size_t excused_entries_len;
  /* The gate the check runs before (`G3.2`, `GR`, …; NULL: none): decides
   * depNotAvailable by phase (spec_phase_after_gate). */
  const char *gate;
  /* The file name of the `PRM` (`prmFile`, `<product>.prm.tomspecs.yaml`;
   * NULL: any `*.prm.tomspecs.yaml`), which a generated todo's `source` ends
   * with before `#DEP-<n>`. */
  const char *prm_file;
  /* The integration specification at a commit, by commit
   * (`integrationAt`). */
  const SpecDepIntegrationAt *integration_at;
  size_t integration_at_len;
} SpecDepCheckOptions;

/* The media type of an interface extract (SOM §12.9). */
#define SPEC_DEP_FRAGMENT_MEDIA_TYPE                                           \
  "application/vnd.tom.tomspecs.fragment+yaml"

/* The flow statuses of a filed todo at which the interface is agreed: the
 * negotiation's `agreed`, a candidate's or pull request's `accepted`. */
extern const char *const SPEC_DEP_AGREED_FLOW_STATUSES[];
#define SPEC_DEP_AGREED_FLOW_STATUSES_COUNT 2

/* The todo statuses of an open todo. */
extern const char *const SPEC_OPEN_TODO_STATUSES[];
#define SPEC_OPEN_TODO_STATUSES_COUNT 7

/* The phase number a gate is followed by (Dart's `phaseAfterGate`): `G<n>.1`
 * stays in phase `n` (its `.2` part follows), `G<n>` and `G<n>.2` lead to
 * `n + 1`; the release gates `GS`, `GE`, `GR` lead past every phase (9). -1
 * for anything else. */
int spec_phase_after_gate(const char *gate);

/* The double check of `release` against `todos` (`todos_len` of them),
 * Dart's `checkDependencies`, into `*out` (initialised by the callee).
 * `options` may be NULL. The integration specification (`IIS`) and the
 * Blueprint are read from the release's set when it holds them; without the
 * `IIS` the drift and the missing-dependency checks do not run. */
void spec_check_dependencies(const SpecRelease *release,
                             const SpecDepTodo *todos, size_t todos_len,
                             const SpecDepCheckOptions *options,
                             SpecDepCheckResult *out);

#endif /* SPEC_DEP_CHECK_H */
