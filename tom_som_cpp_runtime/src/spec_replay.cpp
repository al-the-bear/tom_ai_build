/* spec_replay — a replay and the replays owed, an idiomatic-C++ port of the
 * Dart `spec_replay.dart`. See the header for the contract. */
#include "spec_replay.hpp"

#include <algorithm>
#include <cctype>

#include "som_json.hpp"
#include "spec_change_marks.hpp"
#include "spec_document_set.hpp"
#include "spec_review_merge_internal.hpp"
#include "spec_take_in.hpp"

namespace som {

using namespace review_merge_detail;

const char* specReplayRefusalCodeName(SpecReplayRefusalCode code) {
  switch (code) {
  case SpecReplayRefusalCode::PrmInvalid:
    return "prmInvalid";
  case SpecReplayRefusalCode::NotReleased:
    return "notReleased";
  case SpecReplayRefusalCode::ProductMismatch:
    return "productMismatch";
  case SpecReplayRefusalCode::AlreadyTakenIn:
    return "alreadyTakenIn";
  case SpecReplayRefusalCode::WrongDirection:
    return "wrongDirection";
  case SpecReplayRefusalCode::UnknownItem:
    return "unknownItem";
  case SpecReplayRefusalCode::NothingToReplay:
    return "nothingToReplay";
  case SpecReplayRefusalCode::KindRefusesCategory:
    return "kindRefusesCategory";
  case SpecReplayRefusalCode::NotInWork:
    return "notInWork";
  }
  return "prmInvalid";
}

SpecReplayRefusal::SpecReplayRefusal(SpecReplayRefusalCode c, std::string m,
                                     SpecOptStr con)
    : code(c), concerns(std::move(con)), message(std::move(m)),
      what_(std::string(specReplayRefusalCodeName(c)) + ": " + message) {}

namespace {

std::string optJson(const SpecOptStr& v) {
  return v ? jsonEncodeStr(*v) : "null";
}

/* The statuses of an item the release no longer delivers. */
const std::vector<std::string>& leftItemStatuses() {
  static const std::vector<std::string> v = {"dropped", "moved"};
  return v;
}

std::string capitalised(const SpecOptStr& kind) {
  std::string k = !kind || kind->empty() ? std::string("release") : *kind;
  k[0] = static_cast<char>(std::toupper(static_cast<unsigned char>(k[0])));
  return k;
}

std::string lower(std::string s) {
  for (char& c : s)
    c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  return s;
}

/* The release of `prm`, refused as prmInvalid when it holds none or no
 * version. */
SpecRelease releaseOf(const SpecModel& model, const SpecDocument& prm,
                      const std::string& what) {
  std::optional<SpecRelease> r;
  try {
    r = specReleaseOfPrm(model, prm);
  } catch (const SpecDocumentSetError&) {
    r.reset();
  }
  if (!r || r->release.version.value_or("").empty())
    throw SpecReplayRefusal(SpecReplayRefusalCode::PrmInvalid,
                            what + " has no release document (PRM) with a "
                                   "version");
  return std::move(*r);
}

/* The checks of a release `from` received by `into` by replay: `from`
 * released, one product, not taken in, flowing forward. */
void checkReceives(const SpecRelease& from, const SpecRelease& into,
                   const std::string& what) {
  const std::string version = *from.release.version;
  if (from.release.status != std::string("released"))
    throw SpecReplayRefusal(
        SpecReplayRefusalCode::NotReleased,
        "the replayed release " + from.label() + " is " +
            from.release.status.value_or("without a status") + ", not released",
        version);
  if (from.release.product != into.release.product)
    throw SpecReplayRefusal(SpecReplayRefusalCode::ProductMismatch,
                            from.label() + " and " + into.label() +
                                " are releases of different products",
                            from.release.product);
  for (const SpecTakenInRelease& t : into.release.takenIn) {
    if (t.version == version)
      throw SpecReplayRefusal(SpecReplayRefusalCode::AlreadyTakenIn,
                              into.label() + " took " + version + " in already",
                              version);
  }
  if (!takeInFlowsForward(from.release, into.release))
    throw SpecReplayRefusal(
        SpecReplayRefusalCode::WrongDirection,
        "results flow forward only: " +
            from.release.kind.value_or("a release") + " " + version +
            " does not flow into " + into.release.kind.value_or("release") +
            " " + into.release.version.value_or("null") + " (" + what + ")",
        version);
}

} // namespace

std::string SpecReplayRefusal::toJson() const {
  return "{\"code\":" + jsonEncodeStr(specReplayRefusalCodeName(code)) +
         ",\"concerns\":" + optJson(concerns) +
         ",\"message\":" + jsonEncodeStr(message) + "}";
}

std::string SpecReplayedItem::toJson() const {
  return "{\"item\":" + jsonEncodeStr(item) +
         ",\"replaces\":" + jsonEncodeStr(replaces) +
         ",\"title\":" + optJson(title) + ",\"category\":" + optJson(category) +
         "}";
}

std::string SpecReplayResult::toJson() const {
  std::string out = "{\"folder\":" + folder.toJson() +
                    ",\"replayed\":" + jsonEncodeStr(replayed) + ",\"items\":[";
  for (std::size_t i = 0; i < items.size(); i++)
    out += (i == 0 ? "" : ",") + items[i].toJson();
  return out + "]}";
}

std::string SpecOweReplayResult::toJson() const {
  return "{\"version\":" + jsonEncodeStr(version) +
         ",\"entry\":" + jsonEncodeStr(entry) +
         ",\"alreadyOwed\":" + (alreadyOwed ? "true" : "false") + "}";
}

std::string SpecOwedReplayState::toJson() const {
  std::string by = "[";
  for (std::size_t i = 0; i < settledBy.size(); i++)
    by += (i == 0 ? "" : ",") + jsonEncodeStr(settledBy[i]);
  return "{\"owed\":" + owed.toJson() +
         ",\"settled\":" + (settled() ? "true" : "false") +
         ",\"settledBy\":" + by + "]}";
}

SpecReplayResult replay(const SpecModel& model, const SpecDocument& items,
                        const SpecReleaseFolderBase& onto,
                        const SpecReplayOptions& options) {
  const SpecRelease from = releaseOf(model, items, "the replayed release");
  const SpecRelease into =
      releaseOf(model, onto.prm, "the release replayed onto");
  checkReceives(from, into, "replayed onto");
  if (into.release.status != std::string("released"))
    throw SpecReplayRefusal(
        SpecReplayRefusalCode::NotReleased,
        "the release replayed onto " + into.label() + " is " +
            into.release.status.value_or("without a status") +
            ", not released; a replay is set up on a released release",
        into.release.version);

  const std::string fromVersion = *from.release.version;
  std::vector<const SpecChangeItem*> replayable;
  for (const SpecChangeItem& i : from.changeItems) {
    const auto& left = leftItemStatuses();
    if (!i.status ||
        std::find(left.begin(), left.end(), *i.status) == left.end())
      replayable.push_back(&i);
  }
  std::vector<const SpecChangeItem*> chosen;
  if (!options.select) {
    chosen = replayable;
  } else {
    for (const std::string& id : *options.select) {
      const SpecChangeItem* item = nullptr;
      for (const SpecChangeItem* i : replayable) {
        if (i->id == id) {
          item = i;
          break;
        }
      }
      if (item == nullptr) {
        const bool known =
            std::any_of(from.changeItems.begin(), from.changeItems.end(),
                        [&id](const SpecChangeItem& i) { return i.id == id; });
        throw SpecReplayRefusal(SpecReplayRefusalCode::UnknownItem,
                                id + " is no item " + from.label() +
                                    " delivered" +
                                    (known ? " (dropped or moved)" : ""),
                                id);
      }
      if (std::find(chosen.begin(), chosen.end(), item) == chosen.end())
        chosen.push_back(item);
    }
  }
  if (chosen.empty())
    throw SpecReplayRefusal(SpecReplayRefusalCode::NothingToReplay,
                            from.label() + " has no item to replay",
                            fromVersion);
  for (const SpecChangeItem* i : chosen) {
    if (!releaseCategoryCondition("patch", i->category.value_or("")))
      throw SpecReplayRefusal(
          SpecReplayRefusalCode::KindRefusesCategory,
          "a patch release takes no " + i->category.value_or("uncategorised") +
              " item: " + fromVersion + ":" + i->id + " is planned by hand",
          fromVersion + ":" + i->id);
  }

  SpecReleaseFolder folder = createReleaseFolder(
      model, *into.release.product, options.version, "patch",
      options.line ? options.line : into.release.line, &onto, options.releases,
      options.prmName, options.schemas, options.date, options.author);

  SpecDocument& prm = folder.prm;
  const SpecRelease fresh = releaseOf(model, prm, "the new release");
  std::vector<SpecReplayedItem> setUp;
  long long n = 0;
  for (const SpecChangeItem& i : fresh.changeItems) {
    const std::string stem = "CHI-ITEM-";
    if (i.id.compare(0, stem.size(), stem) != 0)
      continue;
    const std::string digits = i.id.substr(stem.size());
    if (digits.empty() || digits[0] == '0' ||
        !std::all_of(digits.begin(), digits.end(),
                     [](char c) { return c >= '0' && c <= '9'; }))
      continue;
    n = std::max(n, std::stoll(digits));
  }
  for (const SpecChangeItem* i : chosen) {
    const std::string id = "CHI-ITEM-" + std::to_string(++n);
    const std::string path =
        prm.addListItemWithSectionId(fresh.changeSetPath, id);
    const std::string form = path + "/content";
    if (i->title)
      prm.setHeadline(path, *i->title);
    for (const char* field :
         {"category", "features", "requirements", "stages"}) {
      const std::string* value = items.formFieldOpt(i->formPath(), field);
      if (value != nullptr && !value->empty())
        prm.setFormField(form, field, *value);
    }
    const std::string replaces = fromVersion + ":" + i->id;
    prm.setFormField(form, "status", "proposed");
    prm.setFormField(form, "replaces", replaces);
    setUp.push_back({id, replaces, i->title, i->category});
  }
  addReleaseEntry(model, prm, "replays",
                  capitalised(from.release.kind) + " " + fromVersion +
                      " replayed",
                  {{"version", fromVersion}});
  return SpecReplayResult{std::move(folder), fromVersion, std::move(setUp)};
}

SpecOweReplayResult oweReplay(const SpecModel& model,
                              const SpecDocument& release,
                              const SpecDocument& items,
                              const SpecOptStr& date) {
  const SpecRelease from = releaseOf(model, items, "the replayed release");
  const SpecRelease into = releaseOf(model, release, "the release in work");
  const SpecOptStr status = into.release.status;
  if (status == std::string("released") || status == std::string("withdrawn"))
    throw SpecReplayRefusal(SpecReplayRefusalCode::NotInWork,
                            into.label() + " is " + *status +
                                "; nothing is written into a released folder",
                            into.release.version);
  checkReceives(from, into, "owing the replay");
  const std::string version = *from.release.version;
  for (const SpecOwedReplay& o : into.release.owedReplays) {
    if (o.version == version)
      return SpecOweReplayResult{release, version, o.id, true};
  }
  SpecDocument prm;
  prm.loadJson(release.toJson());
  prm.setEmbeddedBinding(release.embeddedBinding());
  const std::string path =
      addReleaseEntry(model, prm, "owedReplays",
                      "Replay of " + lower(capitalised(from.release.kind)) +
                          " " + version + " owed",
                      {{"version", version}, {"date", date}});
  const std::string* id = prm.itemSectionIdOpt(path);
  return SpecOweReplayResult{std::move(prm), version,
                             id ? *id : splitOn(path, "/").back(), false};
}

std::vector<SpecOwedReplayState>
owedReplayStates(const SpecRelease& release,
                 const std::vector<SpecRelease>& product) {
  std::vector<SpecOwedReplayState> out;
  for (const SpecOwedReplay& o : release.release.owedReplays) {
    SpecOwedReplayState s{o, {}};
    for (const SpecRelease& r : product) {
      if (r.release.product != release.release.product)
        continue;
      for (const SpecReplayedRelease& p : r.release.replays) {
        if (p.version == o.version) {
          s.settledBy.push_back(r.prmName);
          break;
        }
      }
    }
    out.push_back(std::move(s));
  }
  return out;
}

} // namespace som
