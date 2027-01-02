/* spec_candidates_sync — see include/spec_candidates_sync.hpp. A port of the
 * Dart reference `release/spec_candidates_sync.dart`. */
#include "spec_candidates_sync.hpp"

#include <algorithm>
#include <cctype>
#include <map>
#include <memory>
#include <regex>
#include <set>
#include <utility>

#include "spec_json_schema.hpp"
#include "spec_reflection.hpp"
#include "spec_section_id.hpp"

namespace som {

namespace {

/* The section ids of the Blueprint classes the sync reads. */
const char* const kFeature = "FPE";
const char* const kStage = "STAGE";
const char* const kDeferred = "DFSCP";

bool startsWith(const std::string& s, const std::string& prefix) {
  return s.compare(0, prefix.size(), prefix) == 0;
}

bool contains(const std::vector<std::string>& v, const std::string& s) {
  return std::find(v.begin(), v.end(), s) != v.end();
}

bool isClosed(const SpecOptStr& status) {
  return status && contains(kCandidateClosedStatuses(), *status);
}

bool is(const SpecOptStr& v, const char* s) { return v && *v == s; }

std::string trim(const std::string& s) {
  std::size_t a = 0, b = s.size();
  while (a < b && std::isspace(static_cast<unsigned char>(s[a])))
    a++;
  while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1])))
    b--;
  return s.substr(a, b - a);
}

std::string lower(const std::string& s) {
  std::string out = s;
  for (char& c : out)
    c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  return out;
}

/* ---- JSON values built in order ----------------------------------------- */

JsonPtr jnull() { return std::make_shared<Json>(JsonType::Null); }

JsonPtr jstr(const std::string& s) {
  JsonPtr v = std::make_shared<Json>(JsonType::Str);
  v->str = s;
  return v;
}

JsonPtr jopt(const SpecOptStr& s) { return s ? jstr(*s) : jnull(); }

JsonPtr jarr(std::vector<JsonPtr> items = {}) {
  JsonPtr v = std::make_shared<Json>(JsonType::Array);
  v->array = std::move(items);
  return v;
}

JsonPtr jstrs(const std::vector<std::string>& items) {
  std::vector<JsonPtr> out;
  for (const std::string& s : items)
    out.push_back(jstr(s));
  return jarr(std::move(out));
}

JsonPtr jobj() { return std::make_shared<Json>(JsonType::Object); }

void put(const JsonPtr& o, const std::string& key, JsonPtr value) {
  o->object.emplace_back(key, std::move(value));
}

const std::string* strAt(const JsonPtr& o, const std::string& key) {
  for (const auto& kv : o->object) {
    if (kv.first == key)
      return jsonAsStr(kv.second);
  }
  return nullptr;
}

/* Two flat JSON objects alike: the same keys with the same string (or null)
 * values. */
bool sameMap(const JsonPtr& a, const JsonPtr& b) {
  if (a->object.size() != b->object.size())
    return false;
  for (const auto& kv : a->object) {
    bool found = false;
    for (const auto& kw : b->object) {
      if (kw.first != kv.first)
        continue;
      found = true;
      const std::string* x = jsonAsStr(kv.second);
      const std::string* y = jsonAsStr(kw.second);
      if ((x == nullptr) != (y == nullptr) || (x != nullptr && *x != *y))
        return false;
    }
    if (!found)
      return false;
  }
  return true;
}

/* One item of the Blueprint's feature register, stage plan or deferred
 * list. */
struct Item {
  std::string kind, id, path, listId;
};

/* A dependency change that needs a candidate: the entry as the findings
 * name it (`<product>@<version>#DEP-<n>`) and the todos filed for it. */
struct Need {
  std::string label;
  std::vector<std::string> todos;
};

/* One candidate the specification asks for. */
struct Wanted {
  std::string kind, id, title;
  SpecOptStr description;
  /* The key of its group (`stage/<id>` or `deferred`). */
  std::string group;
  /* The dependency changes that need it, in the order found. */
  std::vector<Need> dependencies;
};

/* `a` then `b`, each label once, in the order found. */
std::vector<Need> mergedNeeds(const std::vector<Need>& a,
                              const std::vector<Need>& b) {
  std::vector<Need> out;
  for (const std::vector<Need>* v : {&a, &b}) {
    for (const Need& n : *v) {
      if (std::none_of(out.begin(), out.end(),
                       [&n](const Need& o) { return o.label == n.label; }))
        out.push_back(n);
    }
  }
  return out;
}

/* The needs of `id` in `m`, or none. */
const std::vector<Need>&
needsOf(const std::map<std::string, std::vector<Need>>& m,
        const std::string& id) {
  static const std::vector<Need> none;
  auto it = m.find(id);
  return it == m.end() ? none : it->second;
}

/* The live todo of an id the sync manages, or null; `taken` when one is
 * taken (or done), so nothing is planned for it. */
struct Found {
  const SpecDepTodo* live = nullptr;
  bool taken = false;
};

class Sync {
public:
  Sync(const SpecDocument& doc, const SpecModel& model,
       const SpecCandidatesSyncOptions& o)
      : doc_(doc), model_(model), quest_(o.quest), product_(o.product),
        bp_(o.blueprintSource), releases_(o.releases), todos_(o.todos),
        file_(candidatesFileOf(o.quest)),
        stem_(candidatesSyncIdStem(o.product)) {}

  SpecCandidatesSyncPlan run();

private:
  const SpecDocument& doc_;
  const SpecModel& model_;
  const std::string quest_, product_, bp_;
  const std::vector<SpecRelease>& releases_;
  const std::vector<SpecDepTodo>& todos_;
  const std::string file_, stem_;

  std::map<std::string, const SpecDepTodo*> byRef_;
  std::map<std::string, std::string> parentOf_;
  /* The todos the sync owns, by the Blueprint id their source names, in
   * insertion order. */
  std::vector<std::pair<std::string, std::vector<const SpecDepTodo*>>> owned_;

  std::vector<JsonPtr> ensureGroups_, create_, update_, move_, cancel_,
      findings_;

  std::string source(const std::string& id) const {
    return "tomspecs:" + bp_ + "#" + id;
  }

  SpecOptStr parentOf(const std::string& ref) const {
    auto it = parentOf_.find(ref);
    return it == parentOf_.end() ? SpecOptStr() : SpecOptStr(it->second);
  }

  const std::vector<const SpecDepTodo*>* ownedOf(const std::string& id) const {
    for (const auto& kv : owned_) {
      if (kv.first == id)
        return &kv.second;
    }
    return nullptr;
  }

  std::vector<Item> items() const;
  SpecOptStr field(const std::string& item, const std::string& name) const;
  SpecOptStr deferredDescription(const std::string& path,
                                 const SpecOptStr& text) const;
  std::vector<std::string> blockers(const Wanted& w);
  Found find(const std::string& id);
  bool isTaken(const SpecDepTodo& t) const;
  std::string local(const std::string& ref) const;
  void update(const SpecDepTodo& t,
              const std::vector<std::pair<std::string, JsonPtr>>& wanted,
              const std::string& id);
  void move(const SpecDepTodo& t, const std::string& to, const std::string& id);
  void finding(const std::string& code, const std::string& detail,
               const SpecOptStr& item, const SpecOptStr& todo = std::nullopt);
};

/* A member `m` of the group `g` as `<quest>/<id>`: a todo file names a member
 * of the group's own quest by its id alone. */
std::string memberRef(const SpecDepTodo& g, const std::string& m) {
  return m.find('/') != std::string::npos ? m : g.quest() + "/" + m;
}

/* The id `source` names after `#`, for a Blueprint source; nullopt for any
 * other (a dependency change `DEP-<n>`, no `tomspecs:` source). */
SpecOptStr fragmentOf(const SpecOptStr& source) {
  static const std::regex depEntry("^DEP-[1-9][0-9]*$");
  if (!source || !startsWith(*source, "tomspecs:"))
    return std::nullopt;
  const std::size_t hash = source->rfind('#');
  if (hash == std::string::npos)
    return std::nullopt;
  const std::string id = source->substr(hash + 1);
  if (id.empty() || std::regex_match(id, depEntry))
    return std::nullopt;
  return id;
}

std::vector<Item> Sync::items() const {
  SpecReflection refl(model_);
  std::vector<Item> out;
  std::vector<std::string> lists = doc_.listPaths();
  std::sort(lists.begin(), lists.end());
  const std::string rootPrefix =
      std::string(SpecRelease::kBlueprintRootSectionId) + "/";
  for (const std::string& listPath : lists) {
    // The Blueprint's own lists; a file holding another root too (a detail
    // document's copy) never doubles a feature.
    if (!startsWith(listPath, rootPrefix))
      continue;
    std::optional<SpecResolution> listRes = refl.resolve(listPath);
    const SpecField* f = listRes ? listRes->field : nullptr;
    const std::vector<std::string> listItems = doc_.listItems(listPath);
    const std::string listId = listPath.substr(listPath.rfind('/') + 1);
    for (std::size_t i = 0; i < listItems.size(); i++) {
      std::optional<SpecResolution> r = refl.resolve(listItems[i]);
      const std::string kind = !r || r->targetClass == nullptr
                                   ? std::string()
                                   : r->targetClass->sectionId;
      if (kind != kFeature && kind != kStage && kind != kDeferred)
        continue;
      const std::string id = effectiveListItemSectionId(
          doc_.itemSectionIdOpt(listItems[i]),
          f != nullptr ? f->sectionIdPattern : std::string(),
          static_cast<long long>(i) + 1, f != nullptr ? f->name : listId);
      out.push_back({kind, id, listItems[i], listId});
    }
  }
  return out;
}

/* The first non-empty value of the form field `name` in a form of the item
 * at `item` (not in a nested list item). */
SpecOptStr Sync::field(const std::string& item, const std::string& name) const {
  static const std::regex listItemSegment("-LST-[0-9]+$");
  std::vector<std::string> forms;
  for (const std::string& f : doc_.formPaths()) {
    if (!startsWith(f, item + "/"))
      continue;
    const std::string rest = f.substr(item.size() + 1);
    bool nested = false;
    std::size_t at = 0;
    while (at <= rest.size()) {
      std::size_t slash = rest.find('/', at);
      if (slash == std::string::npos)
        slash = rest.size();
      if (std::regex_search(rest.substr(at, slash - at), listItemSegment)) {
        nested = true;
        break;
      }
      at = slash + 1;
    }
    if (!nested)
      forms.push_back(f);
  }
  std::sort(forms.begin(), forms.end());
  for (const std::string& f : forms) {
    const std::string* v = doc_.formFieldOpt(f, name);
    if (v == nullptr)
      continue;
    const std::string t = trim(*v);
    if (!t.empty())
      return t;
  }
  return std::nullopt;
}

SpecOptStr Sync::deferredDescription(const std::string& path,
                                     const SpecOptStr& text) const {
  std::vector<std::string> lines;
  if (text)
    lines.push_back(*text);
  if (SpecOptStr v = field(path, "targetPhase"))
    lines.push_back("Target phase: " + *v);
  if (SpecOptStr v = field(path, "deferralReason"))
    lines.push_back("Deferral reason: " + *v);
  if (lines.empty())
    return std::nullopt;
  std::string out;
  for (std::size_t i = 0; i < lines.size(); i++)
    out += (i == 0 ? "" : "\n\n") + lines[i];
  return out;
}

/* The open generated todos of the dependency changes that need `w`, as
 * `blocked_by` names them; an entry no todo was filed for yet is a finding.
 * A generated todo the snapshot does not hold blocks nothing (the dependency
 * check reports it). */
std::vector<std::string> Sync::blockers(const Wanted& w) {
  std::set<std::string> out;
  for (const Need& dep : w.dependencies) {
    if (dep.todos.empty()) {
      finding("unfiledDependency",
              "the dependency change " + dep.label +
                  " has no generated todo yet",
              w.id);
      continue;
    }
    for (const std::string& ref : dep.todos) {
      auto it = byRef_.find(ref);
      if (it == byRef_.end() || it->second->deleted)
        continue;
      const SpecDepTodo* t = it->second;
      if (isClosed(t->status))
        continue;
      out.insert(local(t->ref));
    }
  }
  return {out.begin(), out.end()};
}

Found Sync::find(const std::string& id) {
  Found r;
  const SpecDepTodo* live = nullptr;
  if (const auto* list = ownedOf(id)) {
    for (const SpecDepTodo* t : *list) {
      if (is(t->status, "cancelled"))
        continue;
      if (isTaken(*t) || is(t->status, "completed")) {
        r.taken = true;
        continue;
      }
      if (live == nullptr) {
        live = t;
      } else {
        finding("duplicateCandidate",
                t->ref + " is a second candidate of " + id + " beside " +
                    live->ref + "; only " + live->ref + " is kept level",
                id, t->ref);
      }
    }
  }
  r.live = r.taken ? nullptr : live;
  return r;
}

/* Whether `t` is taken: it, or a group holding it, carries a change item. */
bool Sync::isTaken(const SpecDepTodo& t) const {
  std::set<std::string> seen;
  const SpecDepTodo* at = &t;
  while (at != nullptr && seen.insert(at->ref).second) {
    if (at->changeItem)
      return true;
    auto parent = parentOf_.find(at->ref);
    if (parent == parentOf_.end()) {
      at = nullptr;
    } else {
      auto it = byRef_.find(parent->second);
      at = it == byRef_.end() ? nullptr : it->second;
    }
  }
  return false;
}

/* `ref` as `blocked_by` names it: plain in the product's quest. */
std::string Sync::local(const std::string& ref) const {
  return startsWith(ref, quest_ + "/") ? ref.substr(quest_.size() + 1) : ref;
}

void Sync::update(const SpecDepTodo& t,
                  const std::vector<std::pair<std::string, JsonPtr>>& wanted,
                  const std::string& id) {
  JsonPtr changed = jobj();
  for (const auto& kv : wanted) {
    SpecOptStr had;
    if (kv.first == "title")
      had = t.title;
    else if (kv.first == "description")
      had = t.description;
    else if (kv.first == "source")
      had = t.source;
    const std::string* value = jsonAsStr(kv.second);
    const bool equal = (value == nullptr) ? !had : (had && *had == *value);
    if (kv.first == "blocked_by" || kv.first == "status" || !equal)
      put(changed, kv.first, kv.second);
  }
  if (changed->object.empty())
    return;
  JsonPtr o = jobj();
  put(o, "todo", jstr(t.ref));
  put(o, "quest", jstr(quest_));
  put(o, "file", jstr(t.file.value_or(file_)));
  put(o, "source", jstr(source(id)));
  put(o, "item", jstr(id));
  put(o, "fields", changed);
  update_.push_back(o);
}

void Sync::move(const SpecDepTodo& t, const std::string& to,
                const std::string& id) {
  JsonPtr o = jobj();
  put(o, "todo", jstr(t.ref));
  put(o, "quest", jstr(quest_));
  put(o, "file", jstr(t.file.value_or(file_)));
  put(o, "source", jstr(source(id)));
  put(o, "item", jstr(id));
  put(o, "from", jopt(parentOf(t.ref)));
  put(o, "to", jstr(to));
  move_.push_back(o);
}

void Sync::finding(const std::string& code, const std::string& detail,
                   const SpecOptStr& item, const SpecOptStr& todo) {
  JsonPtr f = jobj();
  put(f, "code", jstr(code));
  if (item)
    put(f, "item", jstr(*item));
  if (todo)
    put(f, "todo", jstr(*todo));
  put(f, "detail", jstr(detail));
  for (const JsonPtr& x : findings_) {
    if (sameMap(x, f))
      return;
  }
  findings_.push_back(f);
}

SpecCandidatesSyncPlan Sync::run() {
  for (const SpecDepTodo& t : todos_)
    byRef_[t.ref] = &t;
  for (const SpecDepTodo& t : todos_) {
    if (t.deleted)
      continue;
    for (const std::string& m : t.members)
      parentOf_.emplace(memberRef(t, m), t.ref);
  }

  // --- The Blueprint.
  const std::vector<Item> all = items();
  std::vector<const Item*> stages, features, deferred;
  std::set<std::string> stageIds, featureIds;
  for (const Item& i : all) {
    if (i.kind == kStage) {
      stages.push_back(&i);
      stageIds.insert(i.id);
    } else if (i.kind == kFeature) {
      features.push_back(&i);
      featureIds.insert(i.id);
    } else {
      deferred.push_back(&i);
    }
  }

  // --- What the released releases delivered.
  std::vector<std::string> used;
  std::map<std::string, std::string> deliveredStages, deliveredFeatures;
  for (const SpecRelease& r : releases_) {
    if (!is(r.release.status, "released") ||
        !is(r.release.product, product_.c_str()))
      continue;
    const std::string label = r.label();
    used.push_back(label);
    for (const std::string& s : r.deliveryRecord.stagesDelivered)
      deliveredStages.emplace(s, label);
    for (const SpecFeatureStatus& f : r.deliveryRecord.featureStatus) {
      if (f.feature && f.status && lower(*f.status) == "delivered")
        deliveredFeatures.emplace(*f.feature, label);
    }
    std::set<std::string> deliveredItems;
    for (const SpecDeliveredItem& i : r.deliveryRecord.items) {
      if (i.delivered == true && i.changeItem)
        deliveredItems.insert(*i.changeItem);
    }
    for (const SpecChangeItem& i : r.changeItems) {
      if (!is(i.status, "delivered") && deliveredItems.count(i.id) == 0)
        continue;
      for (const std::string& f : i.features)
        deliveredFeatures.emplace(f, label);
    }
  }
  // What a release in work has in its scope: every feature its delivery
  // record lists with another status than `Not in this release`.
  std::map<std::string, std::string> inWorkFeatures;
  for (const SpecRelease& r : releases_) {
    if (!is(r.release.status, "inWork") ||
        !is(r.release.product, product_.c_str()))
      continue;
    for (const SpecFeatureStatus& f : r.deliveryRecord.featureStatus) {
      std::string status;
      for (char c : lower(f.status.value_or(""))) {
        if (c >= 'a' && c <= 'z')
          status += c;
      }
      if (f.feature && !status.empty() && status != "notinthisrelease")
        inWorkFeatures.emplace(*f.feature, r.label());
    }
  }

  // --- The dependency changes of the product's releases, by what they name
  // in `neededBy`.
  std::map<std::string, std::vector<Need>> needsFeature, needsStage,
      needsDeferred;
  for (const SpecRelease& r : releases_) {
    if (is(r.release.status, "withdrawn") ||
        !is(r.release.product, product_.c_str()))
      continue;
    for (const SpecDependencyChange& d : r.dependencyChanges) {
      Need n{r.label() + "#" + d.id, {}};
      for (const SpecGeneratedTodo& g : d.generated) {
        if (g.todo)
          n.todos.push_back(*g.todo);
      }
      for (const std::string& f : d.neededByFeatures)
        needsFeature[f].push_back(n);
      for (const std::string& st : d.neededByStages)
        needsStage[st].push_back(n);
      for (const std::string& x : d.neededByDeferred)
        needsDeferred[x].push_back(n);
    }
  }

  // --- The candidates the specification asks for, and why the others are
  // not.
  std::vector<Wanted> wanted;
  std::map<std::string, std::string> notWanted, stageTitles, includedIn;
  for (const Item* s : stages) {
    const std::string* h = doc_.headlineOpt(s->path);
    stageTitles[s->id] = h ? *h : field(s->path, "name").value_or(s->id);
    for (const std::string& f :
         splitReleaseList(field(s->path, "includedFeatures")))
      includedIn.emplace(f, s->id);
  }
  for (const Item* f : features) {
    SpecOptStr target = field(f->path, "targetStage");
    if (!target) {
      auto it = includedIn.find(f->id);
      if (it != includedIn.end())
        target = it->second;
    }
    if (!target) {
      notWanted[f->id] = "it is no longer in the stage plan";
      continue;
    }
    auto sd = deliveredStages.find(*target);
    auto fd = deliveredFeatures.find(f->id);
    if (fd != deliveredFeatures.end() || sd != deliveredStages.end()) {
      notWanted[f->id] =
          "it was delivered by " +
          (fd != deliveredFeatures.end() ? fd->second : sd->second);
      continue;
    }
    auto iw = inWorkFeatures.find(f->id);
    if (iw != inWorkFeatures.end()) {
      notWanted[f->id] = "it is in the scope of " + iw->second + ", in work";
      continue;
    }
    if (stageIds.count(*target) == 0)
      finding("unknownStage",
              "the target stage " + *target +
                  " names no stage of the stage plan",
              f->id);
    const std::string* h = doc_.headlineOpt(f->path);
    wanted.push_back({"feature", f->id,
                      h ? *h : field(f->path, "name").value_or(f->id),
                      field(f->path, "featureDescription"), "stage/" + *target,
                      mergedNeeds(needsOf(needsFeature, f->id),
                                  needsOf(needsStage, *target))});
  }
  for (const Item* d : deferred) {
    auto dd = deliveredFeatures.find(d->id);
    if (dd != deliveredFeatures.end()) {
      notWanted[d->id] = "it was delivered by " + dd->second;
      continue;
    }
    const SpecOptStr text = field(d->path, "itemDescription");
    const SpecOptStr linked = field(d->path, "feature");
    if (linked && featureIds.count(*linked) == 0) {
      finding("unknownFeature",
              "the deferred item names " + *linked +
                  ", no feature of the register",
              d->id);
    } else if (linked) {
      auto wi = std::find_if(wanted.begin(), wanted.end(),
                             [&](const Wanted& w) { return w.id == *linked; });
      if (wi != wanted.end()) {
        // One candidate: the feature's, carrying the deferred item.
        const SpecOptStr deferredText = deferredDescription(d->path, text);
        std::vector<std::string> parts;
        if (wi->description)
          parts.push_back(*wi->description);
        if (deferredText)
          parts.push_back("Deferred item " + d->id + ": " + *deferredText);
        std::string description;
        for (std::size_t i = 0; i < parts.size(); i++)
          description += (i == 0 ? "" : "\n\n") + parts[i];
        wi->description = description;
        wi->dependencies =
            mergedNeeds(wi->dependencies, needsOf(needsDeferred, d->id));
        notWanted[d->id] =
            "it is the feature " + *linked + ", whose candidate it is";
        continue;
      }
      auto nw = notWanted.find(*linked);
      if (nw != notWanted.end() && !startsWith(nw->second, "it is no longer")) {
        notWanted[d->id] = "it is the feature " + *linked + ": " + nw->second;
        continue;
      }
    }
    const std::string* h = doc_.headlineOpt(d->path);
    std::string title;
    if (h) {
      title = *h;
    } else if (text) {
      title = trim(text->substr(0, text->find('\n')));
    } else {
      title = d->id;
    }
    wanted.push_back({"deferred", d->id, title,
                      deferredDescription(d->path, text), "deferred",
                      needsOf(needsDeferred, d->id)});
  }
  const SpecOptStr deferredListId =
      deferred.empty() ? SpecOptStr() : SpecOptStr(deferred.front()->listId);

  // --- The todos the sync owns: this product's, filed from a Blueprint.
  for (const SpecDepTodo& t : todos_) {
    if (t.deleted || t.quest() != quest_ || !is(t.product, product_.c_str()))
      continue;
    const SpecOptStr id = fragmentOf(t.source);
    if (!id)
      continue;
    auto it = std::find_if(owned_.begin(), owned_.end(),
                           [&](const auto& kv) { return kv.first == *id; });
    if (it == owned_.end()) {
      owned_.emplace_back(*id, std::vector<const SpecDepTodo*>{});
      it = owned_.end() - 1;
    }
    it->second.push_back(&t);
  }
  for (auto& kv : owned_) {
    std::stable_sort(kv.second.begin(), kv.second.end(),
                     [](const SpecDepTodo* a, const SpecDepTodo* b) {
                       return a->ref < b->ref;
                     });
  }

  SpecOptStr candidatesGroup;
  {
    std::vector<const SpecDepTodo*> sorted;
    for (const SpecDepTodo& t : todos_)
      sorted.push_back(&t);
    std::stable_sort(sorted.begin(), sorted.end(),
                     [](const SpecDepTodo* a, const SpecDepTodo* b) {
                       return a->ref < b->ref;
                     });
    for (const SpecDepTodo* t : sorted) {
      if (t->deleted || !is(t->groupKind, "candidates") ||
          !is(t->product, product_.c_str()))
        continue;
      if (isClosed(t->status))
        continue;
      candidatesGroup = t->ref;
      break;
    }
  }

  // --- The groups: the candidates group, a group per stage that holds a
  // candidate, the deferred group.
  std::map<std::string, std::string> groupRefs;
  std::vector<std::string> groupsNeeded;
  std::vector<std::pair<const Wanted*, const SpecDepTodo*>> managed;
  for (const Wanted& w : wanted) {
    const Found f = find(w.id);
    if (f.taken)
      continue;
    managed.emplace_back(&w, f.live);
    if (!contains(groupsNeeded, w.group))
      groupsNeeded.push_back(w.group);
  }
  const std::string candidatesKey = candidatesGroup.value_or("candidates");
  if (!candidatesGroup && !managed.empty()) {
    JsonPtr g = jobj();
    put(g, "key", jstr("candidates"));
    put(g, "kind", jstr("candidates"));
    put(g, "quest", jstr(quest_));
    put(g, "file", jstr(file_));
    put(g, "stem", jstr(stem_));
    put(g, "title", jstr("Candidates of " + product_));
    put(g, "product", jstr(product_));
    ensureGroups_.push_back(g);
  }
  std::vector<std::string> orderedGroups;
  for (const Item* s : stages) {
    if (contains(groupsNeeded, "stage/" + s->id))
      orderedGroups.push_back("stage/" + s->id);
  }
  for (const std::string& g : groupsNeeded) {
    if (startsWith(g, "stage/") && stageIds.count(g.substr(6)) == 0)
      orderedGroups.push_back(g);
  }
  if (contains(groupsNeeded, "deferred"))
    orderedGroups.push_back("deferred");
  for (const std::string& key : orderedGroups) {
    const bool isDeferred = key == "deferred";
    const std::string id = isDeferred ? *deferredListId : key.substr(6);
    auto st = stageTitles.find(id);
    const std::string title =
        isDeferred ? "Deferred features"
                   : "Stage " + (st != stageTitles.end() ? st->second : id);
    const std::string description =
        isDeferred ? "The deferred features of the Solution Blueprint."
                   : "The open features of stage " + id +
                         " of the Solution Blueprint.";
    const Found found = find(id);
    if (found.live != nullptr) {
      groupRefs[key] = found.live->ref;
      update(*found.live,
             {{"title", jstr(title)},
              {"description", jstr(description)},
              {"source", jstr(source(id))}},
             id);
      if (parentOf(found.live->ref) != candidatesGroup)
        move(*found.live, candidatesKey, id);
      continue;
    }
    groupRefs[key] = key;
    JsonPtr g = jobj();
    put(g, "key", jstr(key));
    put(g, "kind", jstr(isDeferred ? "deferred" : "stage"));
    put(g, "quest", jstr(quest_));
    put(g, "file", jstr(file_));
    put(g, "stem", jstr(stem_));
    put(g, "title", jstr(title));
    put(g, "description", jstr(description));
    put(g, "source", jstr(source(id)));
    put(g, "product", jstr(product_));
    put(g, "group", jstr(candidatesKey));
    ensureGroups_.push_back(g);
  }

  // --- The candidates.
  for (const auto& [w, live] : managed) {
    const std::vector<std::string> blocks = blockers(*w);
    const std::string group = groupRefs[w->group];
    if (live == nullptr) {
      JsonPtr c = jobj();
      put(c, "key", jstr(w->kind + "/" + w->id));
      put(c, "kind", jstr(w->kind));
      put(c, "item", jstr(w->id));
      put(c, "quest", jstr(quest_));
      put(c, "file", jstr(file_));
      put(c, "stem", jstr(stem_));
      put(c, "title", jstr(w->title));
      if (w->description)
        put(c, "description", jstr(*w->description));
      put(c, "source", jstr(source(w->id)));
      put(c, "product", jstr(product_));
      put(c, "category", jstr(kCandidateCategoryFeature));
      put(c, "group", jstr(group));
      put(c, "status", jstr(blocks.empty() ? "not-started" : "blocked"));
      if (!blocks.empty())
        put(c, "blocked_by", jstrs(blocks));
      JsonPtr p = jobj();
      put(p, "process", jstr(kCandidateFlow));
      put(p, "owner", jstr(product_));
      put(p, "status", jstr(kCandidateFlowAccepted));
      put(c, "processes", jarr({p}));
      create_.push_back(c);
      continue;
    }
    std::vector<std::pair<std::string, JsonPtr>> fields = {
        {"title", jstr(w->title)},
        {"description", jopt(w->description)},
        {"source", jstr(source(w->id))}};
    std::vector<std::string> had;
    for (const std::string& b : live->blockedBy)
      had.push_back(local(b));
    std::sort(had.begin(), had.end());
    if (had != blocks)
      fields.emplace_back("blocked_by", jstrs(blocks));
    if (!blocks.empty() && is(live->status, "not-started"))
      fields.emplace_back("status", jstr("blocked"));
    else if (blocks.empty() && is(live->status, "blocked"))
      fields.emplace_back("status", jstr("not-started"));
    update(*live, fields, w->id);
    if (parentOf(live->ref) != SpecOptStr(group))
      move(*live, group, w->id);
  }

  // --- What the specification no longer asks for.
  std::set<std::string> wantedIds;
  for (const auto& kv : managed)
    wantedIds.insert(kv.first->id);
  for (const std::string& g : orderedGroups)
    wantedIds.insert(g == "deferred" ? *deferredListId : g.substr(6));
  std::set<std::string> cancelled;
  std::vector<const SpecDepTodo*> leftOver;
  for (const auto& [id, list] : owned_) {
    if (wantedIds.count(id) != 0)
      continue;
    for (const SpecDepTodo* t : list) {
      if (isTaken(*t) || isClosed(t->status))
        continue;
      if (is(t->status, "group")) {
        leftOver.push_back(t);
        continue;
      }
      cancelled.insert(t->ref);
      auto nw = notWanted.find(id);
      JsonPtr x = jobj();
      put(x, "todo", jstr(t->ref));
      put(x, "quest", jstr(quest_));
      put(x, "file", jstr(t->file.value_or(file_)));
      put(x, "source", jopt(t->source));
      put(x, "kind", jstr("candidate"));
      put(x, "item", jstr(id));
      put(x, "note",
          jstr(nw != notWanted.end()
                   ? "Cancelled by the candidates sync: " + nw->second + "."
                   : std::string("Cancelled by the candidates sync: it was "
                                 "removed from the specification.")));
      cancel_.push_back(x);
    }
  }
  // A group no longer asked for is cancelled once nothing open is left in it.
  for (const SpecDepTodo* g : leftOver) {
    bool open = false;
    for (const std::string& member : g->members) {
      const std::string m = memberRef(*g, member);
      if (cancelled.count(m) != 0)
        continue;
      bool moved = false;
      for (const JsonPtr& x : move_) {
        const std::string* todo = strAt(x, "todo");
        if (todo != nullptr && *todo == m)
          moved = true;
      }
      if (moved)
        continue;
      auto it = byRef_.find(m);
      if (it != byRef_.end() && !it->second->deleted &&
          !isClosed(it->second->status)) {
        open = true;
        break;
      }
    }
    if (open)
      continue;
    const std::string id = *fragmentOf(g->source);
    JsonPtr x = jobj();
    put(x, "todo", jstr(g->ref));
    put(x, "quest", jstr(quest_));
    put(x, "file", jstr(g->file.value_or(file_)));
    put(x, "source", jopt(g->source));
    put(x, "kind", jstr("group"));
    put(x, "item", jstr(id));
    put(x, "note",
        jstr("Cancelled by the candidates sync: no open feature of " + id +
             " is left."));
    cancel_.push_back(x);
  }

  auto byTodo = [](const JsonPtr& a, const JsonPtr& b) {
    const std::string* x = strAt(a, "todo");
    const std::string* y = strAt(b, "todo");
    return (x ? *x : std::string("null")) < (y ? *y : std::string("null"));
  };
  std::stable_sort(update_.begin(), update_.end(), byTodo);
  std::stable_sort(move_.begin(), move_.end(), byTodo);
  std::stable_sort(cancel_.begin(), cancel_.end(), byTodo);

  SpecCandidatesSyncPlan plan;
  plan.quest = quest_;
  plan.product = product_;
  plan.blueprint = bp_;
  plan.idStem = stem_;
  plan.candidatesGroup = candidatesGroup;
  plan.releases = used;
  plan.ensureGroups = ensureGroups_;
  plan.create = create_;
  plan.update = update_;
  plan.move = move_;
  plan.cancel = cancel_;
  plan.findings = findings_;
  return plan;
}

} // namespace

const std::vector<std::string>& kCandidateClosedStatuses() {
  static const std::vector<std::string> v = {"cancelled", "completed"};
  return v;
}

JsonPtr SpecCandidatesSyncPlan::toJsonValue() const {
  JsonPtr o = jobj();
  put(o, "format", jstr(kCandidatesSyncPlanFormat));
  put(o, "formatVersion", jstr(kCandidatesSyncPlanVersion));
  put(o, "quest", jstr(quest));
  put(o, "product", jstr(product));
  put(o, "blueprint", jstr(blueprint));
  put(o, "idStem", jstr(idStem));
  put(o, "candidatesGroup", jopt(candidatesGroup));
  put(o, "releases", jstrs(releases));
  put(o, "ensureGroups", jarr(ensureGroups));
  put(o, "create", jarr(create));
  put(o, "update", jarr(update));
  put(o, "move", jarr(move));
  put(o, "cancel", jarr(cancel));
  put(o, "findings", jarr(findings));
  return o;
}

std::string SpecCandidatesSyncPlan::toJson() const {
  return specJsonEncode(*toJsonValue());
}

std::string candidatesSyncIdStem(const std::string& product) {
  std::string p = product;
  if (startsWith(p, "tom_"))
    p = p.substr(4);
  std::string stem;
  for (char c : p) {
    if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))
      stem += c;
  }
  return stem + "cand";
}

std::string candidatesFileOf(const std::string& quest) {
  return "candidates." + quest + ".todo.yaml";
}

SpecCandidatesSyncPlan
planCandidatesSync(const SpecDocument& blueprint, const SpecModel& model,
                   const SpecCandidatesSyncOptions& options) {
  return Sync(blueprint, model, options).run();
}

} // namespace som
