/* spec_replay — a replay: another line's released release run again as a new
 * patch release, once the release that receives it is past Phase 3
 * (`tom_specs_release_cycles.md` §RCY-PAR-REP): replay, and the debt recorded
 * before it (oweReplay, owedReplayStates). An idiomatic-C++ port of the Dart
 * `spec_replay.dart`; it writes the release part's lists through the same
 * helpers as the take-in (spec_take_in). */
#ifndef SPEC_REPLAY_HPP
#define SPEC_REPLAY_HPP

#include <exception>
#include <optional>
#include <string>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"
#include "spec_release.hpp"
#include "spec_release_folder.hpp"

namespace som {

class SpecSchemaResolver;

/* Why replay or oweReplay refuses. */
enum class SpecReplayRefusalCode {
  /* A release document holds no release (`PRM`). */
  PrmInvalid,
  /* The release replayed, or the release the replay is set up on, is not
   * released. */
  NotReleased,
  /* The releases are releases of different products. */
  ProductMismatch,
  /* The release that receives the replay took the version in already. */
  AlreadyTakenIn,
  /* Results flow forward only (takeInFlowsForward). */
  WrongDirection,
  /* A selected item is no item of the replayed release, or one it dropped or
   * moved. */
  UnknownItem,
  /* The replayed release has no item left to replay. */
  NothingToReplay,
  /* A patch release takes no item of the category: it is planned by hand. */
  KindRefusesCategory,
  /* The release that owes the replay is no longer in work. */
  NotInWork
};

/* The code's name as the corpus writes it (`prmInvalid`, ...). */
const char* specReplayRefusalCodeName(SpecReplayRefusalCode code);

/* A refused replay: nothing is written. */
class SpecReplayRefusal : public std::exception {
public:
  SpecReplayRefusal(SpecReplayRefusalCode code, std::string message,
                    SpecOptStr concerns = {});
  SpecReplayRefusalCode code;
  /* What it concerns, when one thing: a version, a change item. */
  SpecOptStr concerns;
  std::string message;
  /* `{code, concerns, message}`. */
  std::string toJson() const;
  const char* what() const noexcept override { return what_.c_str(); }

private:
  std::string what_;
};

/* One item set up by a replay. */
struct SpecReplayedItem {
  std::string item;     // the new item's id in the replay's change set
  std::string replaces; // `<version>:CHI-ITEM-<n>`
  SpecOptStr title, category;
  std::string toJson() const;
};

/* What replay sets up: the new patch release folder, its `PRM` holding the
 * replayed items and the version in its `replays`. */
struct SpecReplayResult {
  SpecReleaseFolder folder;
  std::string replayed; // the version replayed
  std::vector<SpecReplayedItem> items;
  /* `{folder, replayed, items}` (without the documents). */
  std::string toJson() const;
};

/* What oweReplay records. */
struct SpecOweReplayResult {
  /* The release document with the owed replay recorded; unchanged when it
   * was owed already. */
  SpecDocument prm;
  std::string version;
  /* The entry's id (`OWEREP-OWED-<n>`): the new one, or the one recording the
   * debt already. */
  std::string entry;
  bool alreadyOwed = false;
  /* `{version, entry, alreadyOwed}`. */
  std::string toJson() const;
};

/* An owed replay and whether it is settled. */
struct SpecOwedReplayState {
  SpecOwedReplay owed;
  /* The release documents of the product whose `replays` name the version
   * (their names), in the order given; empty while it is open. */
  std::vector<std::string> settledBy;
  bool settled() const { return !settledBy.empty(); }
  /* `{owed, settled, settledBy}`. */
  std::string toJson() const;
};

/* The inputs of replay besides the two releases. */
struct SpecReplayOptions {
  std::string version; // the new patch release's version
  SpecOptStr line;     // default: the line of the release replayed onto
  /* Only these items of the replayed release; nullopt: every item it did not
   * drop or move. */
  std::optional<std::vector<std::string>> select;
  std::vector<SpecRelease> releases;
  SpecOptStr prmName;
  const SpecSchemaResolver* schemas = nullptr;
  SpecOptStr date, author;
};

/* Sets up a replay of the released release `items` (its release document) as
 * a new patch release on the released release `onto`
 * (`tom_specs_release_cycles.md` §RCY-PAR-REP): the release folder
 * createReleaseFolder creates from `onto` (kind `patch`), whose change set
 * gets one item per replayed item — title, category and links copied,
 * `replaces: <version>:<item>`, status `proposed` — and whose `PRM` gets the
 * version in its `replays`. Throws SpecReplayRefusal (prmInvalid,
 * notReleased, productMismatch, alreadyTakenIn, wrongDirection, unknownItem,
 * nothingToReplay, kindRefusesCategory) and the release folder's
 * SpecReleaseFolderRefusal. */
SpecReplayResult replay(const SpecModel& model, const SpecDocument& items,
                        const SpecReleaseFolderBase& onto,
                        const SpecReplayOptions& options);

/* Records in the release document `release` of a release in work that it
 * owes a replay of the released release `items`: an entry `{version, date}`
 * in its `owedReplays`. A version owed already answers alreadyOwed and
 * changes nothing. Throws SpecReplayRefusal (prmInvalid, notReleased,
 * notInWork, productMismatch, alreadyTakenIn, wrongDirection). */
SpecOweReplayResult oweReplay(const SpecModel& model,
                              const SpecDocument& release,
                              const SpecDocument& items,
                              const SpecOptStr& date = {});

/* The owed replays of `release`, each settled once a release document of its
 * product among `product` names the version in its `replays`. */
std::vector<SpecOwedReplayState>
owedReplayStates(const SpecRelease& release,
                 const std::vector<SpecRelease>& product);

} // namespace som

#endif // SPEC_REPLAY_HPP
