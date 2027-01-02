/* spec_change_set — the change set of a release written: change items added,
 * taken, removed, dropped and moved in its `PRM`
 * (`tom_specs_release_cycles.md` §RCY-MOD, the planning of a release).
 *
 * applyChangeSetOps is the `PRM` half of a change item: the extension's
 * planning tool writes the todo half (`change_item` on the todo). It is
 * planning state, not a specification change: no change marks and no heading
 * change ids are written.
 *
 * A port of the Dart reference `release/spec_change_set.dart`. */
#ifndef SPEC_CHANGE_SET_HPP
#define SPEC_CHANGE_SET_HPP

#include <exception>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include "som_json.hpp"
#include "spec_document.hpp"
#include "spec_release.hpp"

namespace som {

class SpecModel;

/* Why an operation of applyChangeSetOps is refused. */
enum class SpecChangeSetRefusalCode {
  /* The operation does not read: an unknown `op`, a missing or malformed
   * field, a `drop` or `move` without a reason. */
  InvalidOp,
  /* The release is `released` or `withdrawn`. */
  ReleaseClosed,
  /* The release is the initial development, which has no change set. */
  InitialDevelopment,
  /* The release's kind does not take the category. */
  KindRefusesCategory,
  /* A category C item links a feature a dependency change of the `PRM`
   * needs while that change is still unavailable for the release. */
  FeatureBlocked,
  /* The todo is named by an item of the change set already. */
  TodoInSet,
  /* The item's status does not allow the operation. */
  WrongStatus,
  /* No item of the change set has the id. */
  UnknownItem,
  /* A link is no feature, requirement or stage; with the Blueprint, one no
   * entry declares. */
  UnknownLink
};

/* The code's name (`invalidOp`, …). */
const char* specChangeSetRefusalCodeName(SpecChangeSetRefusalCode code);

/* A whole call refused: the document holds no release (`prmInvalid`). */
class SpecChangeSetError : public std::exception {
public:
  explicit SpecChangeSetError(std::string message);
  /* Why. */
  std::string message;
  /* `{code: prmInvalid, message}`. */
  std::string toJson() const;
  const char* what() const noexcept override { return what_.c_str(); }

private:
  std::string what_;
};

/* The categories as the operations write them, A to F, and the model's names
 * they stand for. */
const std::vector<std::pair<std::string, std::string>>&
kChangeCategoryLetters();
/* The sources a change item comes from (`ChangeSource`). */
const std::vector<std::string>& kChangeSources();
/* The link prefixes and the form field each goes to. */
const std::vector<std::pair<std::string, std::string>>& kChangeLinkFields();
/* The statuses an item may be `remove`d in. */
const std::vector<std::string>& kRemovableItemStatuses();

/* One operation on a change set (`{op: add, todo: …}`): `op` is `add`,
 * `take`, `remove`, `drop` or `move`; the other fields are those the
 * operation reads. */
struct SpecChangeSetOp {
  std::string op;
  SpecOptStr item, todo, category, title, source;
  std::vector<std::string> links;
  SpecOptStr status, reason, to;

  /* `json` read as an operation; values taken as written. */
  static SpecChangeSetOp fromJson(const JsonRef& json);
  /* The canonical JSON form. */
  std::string toJson() const;
};

/* What one operation did, or why it was refused. */
struct SpecChangeSetOpResult {
  int index = 0;
  std::string op;
  SpecOptStr item;
  /* The item's status after the operation (`removed` for a `remove`);
   * nullopt when it was refused. */
  SpecOptStr status;
  /* What the planning review confirms: `fixSized`, `urgent`. */
  std::vector<std::string> confirm;
  std::optional<SpecChangeSetRefusalCode> refused;
  SpecOptStr message;

  /* `{index, op, item, status, confirm, refused: {code, message} | null}`. */
  std::string toJson() const;
};

/* What applyChangeSetOps answers. */
struct SpecChangeSetResult {
  std::vector<SpecChangeSetOpResult> ops;
  /* The new `PRM` when every operation was applied; nullopt when one was
   * refused (nothing is written then). */
  std::optional<SpecDocument> prm;
  /* `run` with a Blueprint, else `notRun`. */
  std::string featureCheck;

  bool applied() const { return prm.has_value(); }
  /* `{applied, featureCheck, ops}`. */
  std::string toJson() const;
};

/* Applies `ops` to the change set of the release document `prm`, in order
 * and all or nothing: every operation is checked against the change set as
 * the operations before it left it; when one is refused, the others are
 * still checked and no document is answered. `prm` itself is never changed.
 * With `blueprint`, links are resolved against its registries and a C item's
 * features against the `PRM`'s dependency changes (`featureBlocked`). Throws
 * SpecChangeSetError when `prm` holds no release. */
SpecChangeSetResult applyChangeSetOps(const SpecModel& model,
                                      const SpecDocument& prm,
                                      const std::vector<SpecChangeSetOp>& ops,
                                      const SpecDocument* blueprint = nullptr);

} // namespace som

#endif // SPEC_CHANGE_SET_HPP
