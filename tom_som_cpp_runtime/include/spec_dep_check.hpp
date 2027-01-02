/* spec_dep_check — the dependency double check (`tom_specs_release_cycles.md`,
 * the dependency changes; `tomspecs :spec-dep-check`): the two records of
 * every dependency change and every change item — the release document `PRM`
 * and the todo files — compared, read-only.
 *
 * The `PRM` side is a SpecRelease; the todo side is a neutral snapshot,
 * SpecDepTodo, which the caller reads from the todo files, so the check
 * itself reads no file and runs alike in every runtime.
 *
 * A port of the Dart reference `release/spec_dep_check.dart`; the JSON forms
 * are the corpus's, key order included. */
#ifndef SPEC_DEP_CHECK_HPP
#define SPEC_DEP_CHECK_HPP

#include <map>
#include <optional>
#include <set>
#include <string>
#include <vector>

#include "som_json.hpp"
#include "spec_document.hpp"
#include "spec_release.hpp"

namespace som {

/* The code of a double-check finding, in the model's order. */
enum class SpecDepCheckCode {
  /* A dependency change with no generated todo that resolves to a live record
   * (an entry absent at `--since` is excused). */
  DepNotFiled,
  /* A todo whose `source` names an entry of this `PRM` that does not exist. */
  DepOrphanTodo,
  /* An entry's recorded status or flow status differs from its todo's, or a
   * generated todo's `source` names another entry and is not accepted as
   * shared. */
  DepStateMismatch,
  /* A generated todo's body (its interface extract) differs from the current
   * interface section; `side` says who changed it. */
  DepBodyDrift,
  /* A member of a generated group that no entry lists. */
  DepAddedTodo,
  /* A taken item or feature needs a dependency change that is not ready by
   * the gate (or, without a gate, not planned available by the release). */
  DepNotAvailable,
  /* An entry no change item, feature, stage or deferred item needs. */
  DepUnneeded,
  /* An interface of the integration specification naming a provider, with no
   * dependency change for it and not offered as is. */
  DepMissing,
  /* A generated todo resolving to a deleted record. */
  DepRefDeleted,
  /* A change item whose `todo` does not resolve. */
  CiNoTodo,
  /* A todo whose `change_item` names an item this `PRM` lacks, or one dropped
   * or moved. */
  CiTodoNotInSet,
  /* An item taken or later whose todo is cancelled, or one delivered whose
   * todo is open. */
  CiStateMismatch,
  /* Two todos naming one change item. */
  CiTwoTodos,
  /* A todo file that does not parse. */
  TodoFileUnreadable
};

/* The code's name (`depNotFiled`, …, `todoFileUnreadable`). */
const char* specDepCheckCodeName(SpecDepCheckCode code);
/* Every code, in the model's order. */
const std::vector<SpecDepCheckCode>& specDepCheckCodes();

/* The process entry of a todo as the check reads it: a state-only process (a
 * flow) with its status. */
struct SpecDepTodoProcess {
  /* The process id. */
  std::string process;
  /* The quest whose flow it is; nullopt for the todo's own quest. */
  SpecOptStr owner;
  /* Its status, as written. */
  SpecOptStr status;

  /* Reads one `processes` entry as the todo file holds it. */
  static SpecDepTodoProcess fromJson(const JsonRef& json);
};

/* One todo as the double check reads it: a record of the quests' todo files
 * (live, archived or deleted), pointers already resolved. */
struct SpecDepTodo {
  /* `<quest>/<id>`. */
  std::string ref;
  /* The fields the check reads, as written. */
  SpecOptStr status, source, changeItem, body, bodyType;
  /* Its `due` date, as written (the provider's expected availability). */
  SpecOptStr due;
  /* The file it was read from (for the reader). */
  SpecOptStr file;
  /* Whether the record is deleted (in a `-deleted` sibling). */
  bool deleted = false;
  /* Its `processes` entries. */
  std::vector<SpecDepTodoProcess> processes;
  /* A group's members (`comprised_of`), each `<quest>/<id>`. */
  std::vector<std::string> members;
  /* Its title and description, as written. */
  SpecOptStr title, description;
  /* Its group kind (`candidates` for a product's candidates group) and the
   * product it belongs to, as written. */
  SpecOptStr groupKind, product;
  /* The todos blocking it (`blocked_by`), as written. */
  std::vector<std::string> blockedBy;
  /* The todos it depends on inside its group (`dependencies`), as written. */
  std::vector<std::string> dependencies;
  /* The todo whose work filed it (`filed_by.todo`), as written. */
  SpecOptStr filedByTodo;

  /* The quest part of `ref` ("" without a `/`). */
  std::string quest() const;
  /* Reads the snapshot form the conformance cases use (`change_item`,
   * `body_type`, `group_kind`, `blocked_by`, `filed_by.todo`). */
  static SpecDepTodo fromJson(const JsonRef& json);
};

/* One finding of the double check. */
struct SpecDepCheckFinding {
  /* Which check found it. */
  SpecDepCheckCode code = SpecDepCheckCode::DepNotFiled;
  /* Prose for the reader. */
  std::string detail;
  /* The dependency change (`DEP-<n>`) or change item (`CHI-ITEM-<n>`) it
   * concerns, and the todo (`<quest>/<id>`) or file. */
  SpecOptStr entry, item, todo;
  /* For DepBodyDrift: `ours`, `theirs`, `both`, or `unknown` when the section
   * at the extract's commit was not given. */
  SpecOptStr side;

  /* `{code, entry?, item?, todo?, side?, detail}` (absent parts left out). */
  std::string toJson() const;
  /* `[<code>] <entry|item|todo> (<side>): <detail>`. */
  std::string toString() const;
};

/* The result: the findings in check order. */
struct SpecDepCheckResult {
  std::vector<SpecDepCheckFinding> findings;

  /* `clean` or `findings`. */
  std::string outcome() const {
    return findings.empty() ? "clean" : "findings";
  }
  /* `{outcome, findings}`. */
  std::string toJson() const;
};

/* The media type of an interface extract (SOM §12.9). */
constexpr const char* kDepFragmentMediaType =
    "application/vnd.tom.tomspecs.fragment+yaml";

/* The flow statuses of a filed todo at which the interface is agreed: the
 * negotiation's `agreed`, a candidate's or pull request's `accepted`. */
const std::vector<std::string>& kDepAgreedFlowStatuses();

/* The todo statuses of an open todo. */
const std::vector<std::string>& kOpenTodoStatuses();

/* The phase number a gate is followed by: `G<n>.1` stays in phase `n` (its
 * `.2` part follows), `G<n>` and `G<n>.2` lead to `n + 1`; the release gates
 * `GS`, `GE`, `GR` lead past every phase (9). nullopt for anything else. */
std::optional<int> phaseAfterGate(const std::string& gate);

/* The options of checkDependencies. */
struct SpecDepCheckOptions {
  /* The todo files that did not parse (TodoFileUnreadable). */
  std::vector<std::string> unreadable;
  /* The product's other open `PRM`s (`--prm-set`): a generated todo whose
   * `source` names one of their entries is accepted when that entry names the
   * same interface and the body shows no drift. */
  std::vector<SpecRelease> otherReleases;
  /* The entry ids absent at `--since`, never DepNotFiled. */
  std::set<std::string> excusedEntries;
  /* The gate the check runs before (`G3.2`, `GR`, …); decides
   * DepNotAvailable by phase (phaseAfterGate). */
  SpecOptStr gate;
  /* The file name of the `PRM` (`<product>.prm.tomspecs.yaml`), which a
   * generated todo's `source` ends with before `#DEP-<n>`. */
  SpecOptStr prmFile;
  /* The integration specification at a commit, by commit, for the side of a
   * drift. */
  std::map<std::string, SpecDocument> integrationAt;
};

/* Runs the double check of `release` against `todos`. The integration
 * specification (`IIS`) and the Blueprint are read from the release's set
 * when it holds them; without the `IIS` the drift and the missing-dependency
 * checks do not run. */
SpecDepCheckResult checkDependencies(const SpecRelease& release,
                                     const std::vector<SpecDepTodo>& todos,
                                     const SpecDepCheckOptions& options = {});

} // namespace som

#endif // SPEC_DEP_CHECK_HPP
