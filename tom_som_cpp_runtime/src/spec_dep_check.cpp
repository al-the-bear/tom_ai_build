/* spec_dep_check — see include/spec_dep_check.hpp. */
#include "spec_dep_check.hpp"

#include <algorithm>
#include <cctype>
#include <memory>
#include <regex>
#include <utility>

#include "spec_consolidate.hpp"
#include "spec_diff.hpp"
#include "spec_document_yaml.hpp"
#include "spec_meta_bridge.hpp"
#include "spec_sync_check.hpp"

namespace som {

namespace {

bool contains(const std::vector<std::string>& v, const SpecOptStr& s) {
  return s && std::find(v.begin(), v.end(), *s) != v.end();
}

bool contains(const std::vector<std::string>& v, const std::string& s) {
  return std::find(v.begin(), v.end(), s) != v.end();
}

bool startsWith(const std::string& s, const std::string& prefix) {
  return s.compare(0, prefix.size(), prefix) == 0;
}

bool endsWith(const std::string& s, const std::string& suffix) {
  return s.size() >= suffix.size() &&
         s.compare(s.size() - suffix.size(), suffix.size(), suffix) == 0;
}

std::string trim(const std::string& s) {
  std::size_t a = 0, b = s.size();
  while (a < b && std::isspace(static_cast<unsigned char>(s[a])))
    a++;
  while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1])))
    b--;
  return s.substr(a, b - a);
}

std::string join(const std::vector<std::string>& v, const std::string& sep) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : sep) + v[i];
  return out;
}

/* A value as Dart's string interpolation writes it. */
std::string orNull(const SpecOptStr& s) { return s ? *s : "null"; }

/* The part after the last `#`, or the whole reference. */
std::string localOf(const std::string& ref) {
  const std::size_t hash = ref.rfind('#');
  return hash == std::string::npos ? ref : ref.substr(hash + 1);
}

const std::vector<std::string>& leftItemStatuses() {
  static const std::vector<std::string> v = {"dropped", "moved"};
  return v;
}

/* A JSON value as Dart's string interpolation writes it. */
std::string textOf(const JsonRef& v) {
  if (v == nullptr)
    return "null";
  switch (v->type) {
  case JsonType::Str:
    return v->str;
  case JsonType::Bool:
    return v->boolean ? "true" : "false";
  case JsonType::Null:
    return "null";
  default:
    if (auto n = jsonAsI64(v))
      return std::to_string(*n);
    return "";
  }
}

SpecOptStr strOf(const JsonRef& json, const std::string& key) {
  const std::string* s = jsonAsStr(jsonGet(json, key));
  return s ? SpecOptStr(*s) : std::nullopt;
}

std::vector<std::string> strsOf(const JsonRef& json, const std::string& key) {
  std::vector<std::string> out;
  const JsonRef list = jsonGet(json, key);
  for (std::size_t i = 0; i < jsonArrayLen(list); i++)
    out.push_back(textOf(jsonArrayAt(list, i)));
  return out;
}

/* The first digit 1 to 8 of `phase` (`phase4` → 4), else `fallback`. */
int phaseNumber(const SpecOptStr& phase, int fallback) {
  if (phase) {
    for (char c : *phase) {
      if (c >= '1' && c <= '8')
        return c - '0';
    }
  }
  return fallback;
}

/* The `fragment:` header of an interface extract, key by key. */
std::map<std::string, std::string> fragmentHeader(const std::string& text) {
  const std::size_t at = text.find("\nfragment:");
  const std::size_t start =
      startsWith(text, "fragment:") || at == std::string::npos ? 0 : at + 1;
  std::vector<std::string> lines;
  std::size_t from = start;
  bool first = true;
  for (;;) {
    const std::size_t nl = text.find('\n', from);
    const std::string line = text.substr(
        from, nl == std::string::npos ? std::string::npos : nl - from);
    if (!first) {
      if (!startsWith(line, "  "))
        break;
      lines.push_back(trim(line));
    }
    first = false;
    if (nl == std::string::npos)
      break;
    from = nl + 1;
  }
  std::map<std::string, std::string> out;
  for (const std::string& l : lines) {
    const std::size_t c = l.find(':');
    if (c == std::string::npos)
      continue;
    std::string v = trim(l.substr(c + 1));
    if (v == "null")
      continue;
    if (v.size() >= 2 && v.front() == '"' && v.back() == '"')
      v = v.substr(1, v.size() - 2);
    out[l.substr(0, c)] = v;
  }
  return out;
}

/* The drift of a body: its side and detail. */
struct Drift {
  std::string side, detail;
};

class DepCheck {
public:
  DepCheck(const SpecRelease& r, const std::vector<SpecDepTodo>& todos,
           const SpecDepCheckOptions& o)
      : r_(r), o_(o) {
    for (const SpecDepTodo& t : todos) {
      // A live record wins over an archived or deleted one of the same id.
      auto had = index_.find(t.ref);
      if (had == index_.end()) {
        index_[t.ref] = order_.size();
        order_.push_back(t);
      } else if (order_[had->second].deleted && !t.deleted) {
        order_[had->second] = t;
      }
    }
    const SpecOptStr iisName = r_.set->nameOf("IIS");
    if (iisName)
      iis_ = r_.set->get(*iisName);
    if (iis_ != nullptr) {
      for (const std::string& type : r_.set->roots()) {
        if (r_.set->nameOf(type) == iisName) {
          std::string err;
          tree_ = somBuildMetaTree(model(), type, &err);
          break;
        }
      }
    }
  }

  SpecDepCheckResult run() {
    for (const std::string& f : o_.unreadable) {
      add(SpecDepCheckCode::TodoFileUnreadable,
          "the todo file " + f + " does not parse; its todos are not checked",
          std::nullopt, std::nullopt, f);
    }
    entries();
    orphans();
    addedMembers();
    missing();
    changeItems();
    SpecDepCheckResult result;
    result.findings = std::move(out_);
    return result;
  }

private:
  const SpecRelease& r_;
  const SpecDepCheckOptions& o_;
  std::vector<SpecDepTodo> order_;
  std::map<std::string, std::size_t> index_;
  const SpecDocument* iis_ = nullptr;
  std::unique_ptr<SomMetaTree> tree_;
  std::vector<SpecDepCheckFinding> out_;

  const SpecModel& model() const { return r_.set->model(); }

  const SpecDepTodo* byRef(const SpecOptStr& ref) const {
    if (!ref)
      return nullptr;
    auto it = index_.find(*ref);
    return it == index_.end() ? nullptr : &order_[it->second];
  }

  static bool live(const SpecDepTodo* t) { return t != nullptr && !t->deleted; }

  void add(SpecDepCheckCode code, const std::string& detail,
           const SpecOptStr& entry = std::nullopt,
           const SpecOptStr& item = std::nullopt,
           const SpecOptStr& todo = std::nullopt,
           const SpecOptStr& side = std::nullopt) {
    SpecDepCheckFinding f;
    f.code = code;
    f.detail = detail;
    f.entry = entry;
    f.item = item;
    f.todo = todo;
    f.side = side;
    out_.push_back(std::move(f));
  }

  // --- Dependency changes -------------------------------------------------

  /* The entry a `source` names when it names the `PRM` of `rel`: `DEP-<n>`,
   * else nullopt (another document, or no `tomspecs:` anchor). */
  SpecOptStr entryOfSource(const SpecOptStr& source,
                           const SpecRelease* of = nullptr) const {
    const SpecRelease& rel = of ? *of : r_;
    if (!source || !startsWith(*source, "tomspecs:"))
      return std::nullopt;
    const std::size_t hash = source->rfind('#');
    if (hash == std::string::npos)
      return std::nullopt;
    const std::size_t prefix = std::string("tomspecs:").size();
    if (hash < prefix)
      return std::nullopt;
    const std::string file = source->substr(prefix, hash - prefix);
    const std::string version = rel.release.version.value_or("");
    const SpecOptStr name = &rel == &r_ ? o_.prmFile : std::nullopt;
    const bool inRelease =
        file.find("/releases/" + version + "/") != std::string::npos ||
        startsWith(file, "releases/" + version + "/");
    const std::size_t slash = file.rfind('/');
    const bool named =
        !name ? endsWith(file, ".prm.tomspecs.yaml")
              : (slash == std::string::npos ? file : file.substr(slash + 1)) ==
                    *name;
    return inRelease && named ? SpecOptStr(source->substr(hash + 1))
                              : std::nullopt;
  }

  void entries() {
    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      if (d.status == SpecOptStr("cancelled"))
        continue;
      std::vector<const SpecGeneratedTodo*> resolving;
      for (const SpecGeneratedTodo& g : d.generated) {
        if (live(byRef(g.todo)))
          resolving.push_back(&g);
      }
      for (const SpecGeneratedTodo& g : d.generated) {
        const SpecDepTodo* t = byRef(g.todo);
        if (t != nullptr && t->deleted) {
          add(SpecDepCheckCode::DepRefDeleted,
              "the generated todo " + *g.todo + " resolves to a deleted record",
              d.id, std::nullopt, g.todo);
        }
      }
      if (resolving.empty() && o_.excusedEntries.count(d.id) == 0) {
        std::vector<std::string> refs;
        for (const SpecGeneratedTodo& g : d.generated)
          refs.push_back(orNull(g.todo));
        add(SpecDepCheckCode::DepNotFiled,
            d.generated.empty()
                ? std::string("no todo was filed for the dependency change")
                : "none of its generated todos (" + join(refs, ", ") +
                      ") resolves to a live record",
            d.id);
      }
      for (const SpecGeneratedTodo* g : resolving) {
        const SpecDepTodo& t = *byRef(g->todo);
        state(d, *g, t);
        drift(d, t);
      }
      // An entry a later release needs is filed now and checked like the
      // others, but neither needed by nor counted for this release's gate.
      if (d.neededByOtherRelease(r_.release.version))
        continue;
      needed(d);
      available(d);
    }
  }

  void state(const SpecDependencyChange& d, const SpecGeneratedTodo& g,
             const SpecDepTodo& t) {
    const SpecOptStr own = entryOfSource(t.source);
    if (own != SpecOptStr(d.id) && !sharedAccepted(d, t)) {
      add(SpecDepCheckCode::DepStateMismatch,
          !t.source
              ? std::string("the todo carries no source back to the entry")
              : "the todo's source " + *t.source +
                    " names another entry, and no release of the "
                    "product has that entry for the same interface",
          d.id, std::nullopt, t.ref);
    }
    if (g.status && g.status != t.status) {
      add(SpecDepCheckCode::DepStateMismatch,
          "the entry records the status " + *g.status + ", the todo is " +
              t.status.value_or("(none)"),
          d.id, std::nullopt, t.ref);
    }
    if (g.flow) {
      const std::size_t at = g.flow->find('@');
      const std::string process =
          at == std::string::npos ? *g.flow : g.flow->substr(0, at);
      const SpecOptStr owner = at == std::string::npos
                                   ? std::nullopt
                                   : SpecOptStr(g.flow->substr(at + 1));
      const SpecDepTodoProcess* entry = nullptr;
      for (const SpecDepTodoProcess& p : t.processes) {
        const std::string pOwner = p.owner ? *p.owner : t.quest();
        if (p.process == process && (!owner || pOwner == *owner))
          entry = &p;
      }
      if (entry == nullptr) {
        add(SpecDepCheckCode::DepStateMismatch,
            "the entry records the flow " + *g.flow +
                ", the todo does not run it",
            d.id, std::nullopt, t.ref);
      } else if (g.flowStatus && g.flowStatus != entry->status) {
        add(SpecDepCheckCode::DepStateMismatch,
            "the entry records the flow status " + *g.flowStatus +
                ", the todo's " + *g.flow + " is " +
                entry->status.value_or("(none)"),
            d.id, std::nullopt, t.ref);
      }
    }
  }

  bool sharedAccepted(const SpecDependencyChange& d, const SpecDepTodo& t) {
    for (const SpecRelease& o : o_.otherReleases) {
      const SpecOptStr id = entryOfSource(t.source, &o);
      if (!id)
        continue;
      for (const SpecDependencyChange& od : o.dependencyChanges) {
        if (od.id == *id && od.interfacePath == d.interfacePath)
          return !driftOf(d, t);
      }
    }
    return false;
  }

  /* Whether the section at `path` differs between `a` and `b`: the semantic
   * diff (specDiff, inline marks read accepted) restricted to `path`. Two
   * documents that do not form a set differ. */
  bool differs(const SpecDocument& a, const SpecDocument& b,
               const std::string& path) const {
    try {
      return !specDiff(model(), {{"integration", a}}, {{"integration", b}},
                       "from", "to", SpecDiffMarks::Accept, path)
                  .isEmpty();
    } catch (const SpecDiffRefusal&) {
      return true;
    }
  }

  /* nullopt when the body agrees with the section, else its side and detail;
   * also nullopt when there is nothing to compare. */
  std::optional<Drift> driftOf(const SpecDependencyChange& d,
                               const SpecDepTodo& t) const {
    if (iis_ == nullptr || !t.body ||
        t.bodyType != SpecOptStr(kDepFragmentMediaType) || !tree_) {
      return std::nullopt;
    }
    // The interface's own fragment: the first document of the body; the
    // fragments of other documents after it hold referenced entries only.
    const std::string own = extractBodyDocuments(*t.body).front();
    SpecYamlContents contents;
    std::string err;
    if (!decodeYaml(own, *tree_, &contents, &err)) {
      return Drift{"unknown",
                   "the body is no interface extract that reads: " + err};
    }
    SpecDocument& body = contents.document;
    const std::map<std::string, std::string> header = fragmentHeader(own);
    auto hp = header.find("path");
    const std::string path =
        hp != header.end() ? hp->second : orNull(d.interfacePath);
    // A body taken before extracts kept the items ahead of a kept one holds
    // the interface's item at an earlier position: placed back by its id.
    alignExtract(model(), body, *iis_, path);
    if (!differs(body, *iis_, path))
      return std::nullopt;
    auto hc = header.find("commit");
    const SpecOptStr commit =
        hc == header.end() ? std::nullopt : SpecOptStr(hc->second);
    const SpecDocument* at = nullptr;
    if (commit) {
      auto it = o_.integrationAt.find(*commit);
      if (it != o_.integrationAt.end())
        at = &it->second;
    }
    const std::string interfacePath = orNull(d.interfacePath);
    if (at == nullptr) {
      return Drift{"unknown", "the body differs from " + interfacePath +
                                  "; the section at the extract's commit " +
                                  commit.value_or("(none)") +
                                  " was not given, so the side is unknown"};
    }
    const bool ours = differs(*at, *iis_, path);
    const bool theirs = differs(*at, body, path);
    const std::string side =
        ours && theirs ? "both" : (ours ? "ours" : "theirs");
    if (side == "ours") {
      return Drift{side, interfacePath +
                             " changed since the extract was taken; the body "
                             "is to be refreshed (sent to the provider as a "
                             "proposal)"};
    }
    if (side == "theirs") {
      return Drift{side, "the provider edited the body: a proposal for our "
                         "interface"};
    }
    return Drift{side, "both " + interfacePath +
                           " and the body changed since the extract was "
                           "taken"};
  }

  void drift(const SpecDependencyChange& d, const SpecDepTodo& t) {
    const std::optional<Drift> x = driftOf(d, t);
    if (!x)
      return;
    add(SpecDepCheckCode::DepBodyDrift, x->detail, d.id, std::nullopt, t.ref,
        x->side);
  }

  void needed(const SpecDependencyChange& d) {
    auto itemNeeds = [this](const std::string& ref) {
      const SpecChangeItem* i = r_.item(localOf(ref));
      return i != nullptr && !contains(leftItemStatuses(), i->status);
    };
    std::vector<std::string> features;
    for (const SpecChangeItem& i : r_.changeItems) {
      if (contains(leftItemStatuses(), i.status))
        continue;
      for (const std::string& f : i.features)
        features.push_back(f);
    }
    const SpecDocument* bp = r_.blueprint();
    std::optional<std::map<std::string, std::vector<std::string>>> bpIds;
    if (bp != nullptr)
      bpIds = releaseRegistryIds(model(), {bp});
    auto idsOf = [&bpIds](const std::string& key) {
      static const std::vector<std::string> none;
      auto it = bpIds->find(key);
      return it == bpIds->end() ? none : it->second;
    };
    auto featureNeeds = [&](const std::string& f) {
      return contains(features, f) || (bpIds && contains(idsOf("FPE"), f));
    };
    auto stageNeeds = [&](const std::string& s) {
      return !bpIds || contains(idsOf("STAGE"), s);
    };
    auto deferredNeeds = [&](const std::string& x) {
      return !bpIds || contains(idsOf("DFSCP"), x);
    };
    const bool isNeeded = std::any_of(d.neededByChangeItems.begin(),
                                      d.neededByChangeItems.end(), itemNeeds) ||
                          std::any_of(d.neededByFeatures.begin(),
                                      d.neededByFeatures.end(), featureNeeds) ||
                          std::any_of(d.neededByStages.begin(),
                                      d.neededByStages.end(), stageNeeds) ||
                          std::any_of(d.neededByDeferred.begin(),
                                      d.neededByDeferred.end(), deferredNeeds);
    if (!isNeeded) {
      add(SpecDepCheckCode::DepUnneeded,
          "no change item, feature, stage or deferred item needs the "
          "dependency change any more",
          d.id);
    }
  }

  /* Whether `d` is available: every todo it filed is completed
   * (dependencyChangeAvailable without a date). */
  static bool isAvailable(const SpecDependencyChange& d) {
    return dependencyChangeAvailable(d, std::nullopt);
  }

  /* Whether the interface of `d` is agreed: available, or a filed todo's flow
   * (as the todo holds it) at `agreed` or `accepted`. */
  bool isAgreed(const SpecDependencyChange& d) const {
    if (isAvailable(d))
      return true;
    for (const SpecGeneratedTodo& g : d.generated) {
      const SpecDepTodo* t = byRef(g.todo);
      if (!live(t))
        continue;
      for (const SpecDepTodoProcess& p : t->processes) {
        if (contains(kDepAgreedFlowStatuses(), p.status))
          return true;
      }
    }
    return false;
  }

  static std::string needs(const std::vector<std::string>& takers) {
    return join(takers, ", ") + (takers.size() == 1 ? " needs" : " need");
  }

  void available(const SpecDependencyChange& d) {
    std::vector<std::string> takers;
    for (const SpecChangeItem& i : r_.changeItems) {
      if (!contains(kTakenItemStatuses(), i.status))
        continue;
      bool takes = false;
      for (const std::string& c : d.neededByChangeItems) {
        if (localOf(c) == i.id)
          takes = true;
      }
      for (const std::string& f : i.features) {
        if (contains(d.neededByFeatures, f))
          takes = true;
      }
      if (takes)
        takers.push_back(i.id);
    }
    if (takers.empty())
      return;
    if (!o_.gate) {
      if (dependencyChangeAvailable(d, r_.release.plannedRelease))
        return;
      add(SpecDepCheckCode::DepNotAvailable,
          needs(takers) +
              " it; it is neither available nor planned available by the "
              "release (" +
              r_.release.plannedRelease.value_or("no planned release date") +
              ")",
          d.id);
      return;
    }
    const std::string& g = *o_.gate;
    const std::optional<int> next = phaseAfterGate(g);
    if (!next)
      return;
    const int byContract = phaseNumber(d.byContract, 4);
    const int byImplementation = phaseNumber(d.byImplementation, 7);
    if (byImplementation <= *next && !isAvailable(d)) {
      add(SpecDepCheckCode::DepNotAvailable,
          needs(takers) + " it available before phase " +
              std::to_string(byImplementation) + "; at " + g +
              " not every todo it filed is completed",
          d.id);
    } else if (byContract <= *next && !isAgreed(d)) {
      add(SpecDepCheckCode::DepNotAvailable,
          needs(takers) + " it agreed before phase " +
              std::to_string(byContract) + "; at " + g +
              " no todo it filed is agreed or accepted",
          d.id);
    }
  }

  void orphans() {
    std::vector<std::string> ids;
    for (const SpecDependencyChange& d : r_.dependencyChanges)
      ids.push_back(d.id);
    for (const SpecDepTodo& t : order_) {
      if (t.deleted)
        continue;
      const SpecOptStr id = entryOfSource(t.source);
      if (id && !contains(ids, *id)) {
        add(SpecDepCheckCode::DepOrphanTodo,
            "its source " + *t.source + " names " + *id +
                ", which the PRM does not have",
            id, std::nullopt, t.ref);
      }
    }
  }

  void addedMembers() {
    std::vector<std::string> listed;
    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      for (const SpecGeneratedTodo& g : d.generated) {
        if (g.todo)
          listed.push_back(*g.todo);
      }
    }
    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      for (const SpecGeneratedTodo& g : d.generated) {
        const SpecDepTodo* group = byRef(g.todo);
        if (group == nullptr || group->deleted)
          continue;
        for (const std::string& m : group->members) {
          const std::string ref =
              m.find('/') != std::string::npos ? m : group->quest() + "/" + m;
          if (contains(listed, ref))
            continue;
          add(SpecDepCheckCode::DepAddedTodo,
              "a member of the generated group " + group->ref +
                  " that no entry lists",
              d.id, std::nullopt, ref);
        }
      }
    }
  }

  void missing() {
    if (iis_ == nullptr)
      return;
    const SpecDocument& doc = *iis_;
    std::vector<std::string> providers;
    for (const SpecProvider& p : r_.providers)
      providers.push_back(p.id);
    const std::string list = "IIS/externalInterfaces/EIE-INTE-LST";
    for (const std::string& item : doc.listItems(list)) {
      const std::string form = item + "/EIE-IDEN";
      const std::string provider = trim(doc.formField(form, "provider"));
      if (provider.empty())
        continue;
      if (doc.formField(form, "providerOffersAsIs") == "true")
        continue;
      bool covered = false;
      for (const SpecDependencyChange& d : r_.dependencyChanges) {
        if (d.status != SpecOptStr("cancelled") && d.interfacePath &&
            (*d.interfacePath == item ||
             startsWith(*d.interfacePath, item + "/")))
          covered = true;
      }
      if (covered)
        continue;
      add(SpecDepCheckCode::DepMissing,
          contains(providers, provider)
              ? "the interface uses " + provider +
                    " and has no dependency change; file one, or record that "
                    "the provider offers it as is"
              : "the interface names the provider " + provider +
                    ", which the PRM's providers do not have",
          item);
    }
  }

  // --- Change items -------------------------------------------------------

  void changeItems() {
    const std::string label = r_.label();
    std::vector<std::pair<std::string, std::vector<const SpecDepTodo*>>> naming;
    for (const SpecDepTodo& t : order_) {
      if (t.deleted || !t.changeItem)
        continue;
      const std::string& ci = *t.changeItem;
      const std::size_t hash = ci.find('#');
      if (hash == std::string::npos || ci.substr(0, hash) != label)
        continue;
      const std::string id = ci.substr(hash + 1);
      const SpecChangeItem* i = r_.item(id);
      if (i == nullptr || contains(leftItemStatuses(), i->status)) {
        add(SpecDepCheckCode::CiTodoNotInSet,
            i == nullptr ? "its change_item names " + id +
                               ", which the change set does not have"
                         : "its change_item names " + id + ", which is " +
                               orNull(i->status),
            std::nullopt, id, t.ref);
        continue;
      }
      auto it = std::find_if(naming.begin(), naming.end(),
                             [&id](const auto& e) { return e.first == id; });
      if (it == naming.end())
        naming.push_back({id, {&t}});
      else
        it->second.push_back(&t);
    }
    for (const auto& e : naming) {
      if (e.second.size() < 2)
        continue;
      std::vector<std::string> refs;
      for (const SpecDepTodo* t : e.second)
        refs.push_back(t->ref);
      add(SpecDepCheckCode::CiTwoTodos, "named by " + join(refs, ", "),
          std::nullopt, e.first);
    }
    for (const SpecChangeItem& i : r_.changeItems) {
      if (contains(leftItemStatuses(), i.status))
        continue;
      const std::string ref = i.todo ? trim(*i.todo) : "";
      const SpecDepTodo* t = byRef(ref);
      if (ref.empty() || !live(t)) {
        add(SpecDepCheckCode::CiNoTodo,
            ref.empty()
                ? std::string("the item names no todo")
                : "its todo " + ref + " does not resolve to a live record",
            std::nullopt, i.id, ref.empty() ? std::nullopt : SpecOptStr(ref));
        continue;
      }
      if (contains(kTakenItemStatuses(), i.status) &&
          t->status == SpecOptStr("cancelled")) {
        add(SpecDepCheckCode::CiStateMismatch,
            "the item is " + *i.status + ", its todo is cancelled",
            std::nullopt, i.id, ref);
      } else if (i.status == SpecOptStr("delivered") &&
                 contains(kOpenTodoStatuses(), t->status)) {
        add(SpecDepCheckCode::CiStateMismatch,
            "the item is delivered, its todo is " + orNull(t->status),
            std::nullopt, i.id, ref);
      }
    }
  }
};

} // namespace

const char* specDepCheckCodeName(SpecDepCheckCode code) {
  switch (code) {
  case SpecDepCheckCode::DepNotFiled:
    return "depNotFiled";
  case SpecDepCheckCode::DepOrphanTodo:
    return "depOrphanTodo";
  case SpecDepCheckCode::DepStateMismatch:
    return "depStateMismatch";
  case SpecDepCheckCode::DepBodyDrift:
    return "depBodyDrift";
  case SpecDepCheckCode::DepAddedTodo:
    return "depAddedTodo";
  case SpecDepCheckCode::DepNotAvailable:
    return "depNotAvailable";
  case SpecDepCheckCode::DepUnneeded:
    return "depUnneeded";
  case SpecDepCheckCode::DepMissing:
    return "depMissing";
  case SpecDepCheckCode::DepRefDeleted:
    return "depRefDeleted";
  case SpecDepCheckCode::CiNoTodo:
    return "ciNoTodo";
  case SpecDepCheckCode::CiTodoNotInSet:
    return "ciTodoNotInSet";
  case SpecDepCheckCode::CiStateMismatch:
    return "ciStateMismatch";
  case SpecDepCheckCode::CiTwoTodos:
    return "ciTwoTodos";
  case SpecDepCheckCode::TodoFileUnreadable:
    return "todoFileUnreadable";
  }
  return "";
}

const std::vector<SpecDepCheckCode>& specDepCheckCodes() {
  static const std::vector<SpecDepCheckCode> v = {
      SpecDepCheckCode::DepNotFiled,      SpecDepCheckCode::DepOrphanTodo,
      SpecDepCheckCode::DepStateMismatch, SpecDepCheckCode::DepBodyDrift,
      SpecDepCheckCode::DepAddedTodo,     SpecDepCheckCode::DepNotAvailable,
      SpecDepCheckCode::DepUnneeded,      SpecDepCheckCode::DepMissing,
      SpecDepCheckCode::DepRefDeleted,    SpecDepCheckCode::CiNoTodo,
      SpecDepCheckCode::CiTodoNotInSet,   SpecDepCheckCode::CiStateMismatch,
      SpecDepCheckCode::CiTwoTodos,       SpecDepCheckCode::TodoFileUnreadable};
  return v;
}

SpecDepTodoProcess SpecDepTodoProcess::fromJson(const JsonRef& json) {
  SpecDepTodoProcess p;
  p.process = textOf(jsonGet(json, "process"));
  p.owner = strOf(json, "owner");
  p.status = strOf(json, "status");
  return p;
}

std::string SpecDepTodo::quest() const {
  const std::size_t slash = ref.find('/');
  return slash == std::string::npos ? "" : ref.substr(0, slash);
}

SpecDepTodo SpecDepTodo::fromJson(const JsonRef& json) {
  SpecDepTodo t;
  t.ref = textOf(jsonGet(json, "ref"));
  t.status = strOf(json, "status");
  t.source = strOf(json, "source");
  t.changeItem = strOf(json, "change_item");
  t.body = strOf(json, "body");
  t.bodyType = strOf(json, "body_type");
  t.due = strOf(json, "due");
  t.file = strOf(json, "file");
  t.deleted = jsonAsBool(jsonGet(json, "deleted")).value_or(false);
  const JsonRef processes = jsonGet(json, "processes");
  for (std::size_t i = 0; i < jsonArrayLen(processes); i++)
    t.processes.push_back(
        SpecDepTodoProcess::fromJson(jsonArrayAt(processes, i)));
  t.members = strsOf(json, "members");
  t.title = strOf(json, "title");
  t.description = strOf(json, "description");
  t.groupKind = strOf(json, "group_kind");
  t.product = strOf(json, "product");
  t.blockedBy = strsOf(json, "blocked_by");
  t.dependencies = strsOf(json, "dependencies");
  const JsonRef filedBy = jsonGet(json, "filed_by");
  if (filedBy != nullptr && filedBy->type == JsonType::Object) {
    const JsonRef todo = jsonGet(filedBy, "todo");
    if (todo != nullptr && todo->type != JsonType::Null)
      t.filedByTodo = textOf(todo);
  }
  return t;
}

std::string SpecDepCheckFinding::toJson() const {
  std::string out =
      std::string("{\"code\":") + jsonEncodeStr(specDepCheckCodeName(code));
  if (entry)
    out += ",\"entry\":" + jsonEncodeStr(*entry);
  if (item)
    out += ",\"item\":" + jsonEncodeStr(*item);
  if (todo)
    out += ",\"todo\":" + jsonEncodeStr(*todo);
  if (side)
    out += ",\"side\":" + jsonEncodeStr(*side);
  return out + ",\"detail\":" + jsonEncodeStr(detail) + "}";
}

std::string SpecDepCheckFinding::toString() const {
  const std::string concerns =
      entry ? *entry : (item ? *item : (todo ? *todo : ""));
  return std::string("[") + specDepCheckCodeName(code) + "] " + concerns +
         (side ? " (" + *side + ")" : "") + ": " + detail;
}

std::string SpecDepCheckResult::toJson() const {
  std::string out =
      "{\"outcome\":" + jsonEncodeStr(outcome()) + ",\"findings\":[";
  for (std::size_t i = 0; i < findings.size(); i++)
    out += (i == 0 ? "" : ",") + findings[i].toJson();
  return out + "]}";
}

const std::vector<std::string>& kDepAgreedFlowStatuses() {
  static const std::vector<std::string> v = {"agreed", "accepted"};
  return v;
}

const std::vector<std::string>& kOpenTodoStatuses() {
  static const std::vector<std::string> v = {
      "not-started", "in-progress",        "blocked", "decision-needed",
      "failed",      "waiting-for-repeat", "group"};
  return v;
}

std::optional<int> phaseAfterGate(const std::string& gate) {
  std::string g = trim(gate);
  for (char& c : g)
    c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
  if (g == "GS" || g == "GE" || g == "GR")
    return 9;
  static const std::regex re("^G([0-8])(?:\\.([12]))?$");
  std::smatch m;
  if (!std::regex_match(g, m, re))
    return std::nullopt;
  const int n = m[1].str()[0] - '0';
  return m[2].matched && m[2].str() == "1" ? n : n + 1;
}

SpecDepCheckResult checkDependencies(const SpecRelease& release,
                                     const std::vector<SpecDepTodo>& todos,
                                     const SpecDepCheckOptions& options) {
  return DepCheck(release, todos, options).run();
}

} // namespace som
