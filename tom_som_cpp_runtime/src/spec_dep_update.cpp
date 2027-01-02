/* spec_dep_update — see include/spec_dep_update.hpp. A port of the Dart
 * reference `release/spec_dep_update.dart`. */
#include "spec_dep_update.hpp"

#include <algorithm>
#include <cctype>
#include <memory>
#include <regex>
#include <utility>

#include "spec_document_set.hpp"
#include "spec_json_schema.hpp"

namespace som {

namespace {

bool startsWith(const std::string& s, const std::string& prefix) {
  return s.compare(0, prefix.size(), prefix) == 0;
}

bool contains(const std::vector<std::string>& v, const std::string& s) {
  return std::find(v.begin(), v.end(), s) != v.end();
}

const std::vector<std::string>& leftItemStatuses() {
  static const std::vector<std::string> v = {"dropped", "moved"};
  return v;
}

/* ---- JSON values built in order ----------------------------------------- */

JsonPtr jnull() { return std::make_shared<Json>(JsonType::Null); }

JsonPtr jstr(const std::string& s) {
  JsonPtr v = std::make_shared<Json>(JsonType::Str);
  v->str = s;
  return v;
}

JsonPtr jopt(const SpecOptStr& s) { return s ? jstr(*s) : jnull(); }

JsonPtr jbool(bool b) {
  JsonPtr v = std::make_shared<Json>(JsonType::Bool);
  v->boolean = b;
  return v;
}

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

bool isNull(const JsonRef& v) {
  return v == nullptr || v->type == JsonType::Null;
}

/* Sets `key` in `o` (replacing a value in place, else appending). */
void put(const JsonPtr& o, const std::string& key, JsonPtr value) {
  for (auto& kv : o->object) {
    if (kv.first == key) {
      kv.second = std::move(value);
      return;
    }
  }
  o->object.emplace_back(key, std::move(value));
}

JsonPtr member(const JsonPtr& o, const std::string& key) {
  if (o == nullptr || o->type != JsonType::Object)
    return nullptr;
  for (const auto& kv : o->object) {
    if (kv.first == key)
      return kv.second;
  }
  return nullptr;
}

void erase(const JsonPtr& o, const std::string& key) {
  auto& m = o->object;
  m.erase(std::remove_if(m.begin(), m.end(),
                         [&](const std::pair<std::string, JsonPtr>& kv) {
                           return kv.first == key;
                         }),
          m.end());
}

SpecOptStr strMember(const JsonPtr& o, const std::string& key) {
  const std::string* s = jsonAsStr(member(o, key));
  return s ? SpecOptStr(*s) : std::nullopt;
}

JsonPtr copyOf(const JsonRef& v) {
  if (v == nullptr)
    return jnull();
  JsonPtr out = std::make_shared<Json>(v->type);
  out->boolean = v->boolean;
  out->integer = v->integer;
  out->real = v->real;
  out->str = v->str;
  for (const JsonPtr& x : v->array)
    out->array.push_back(copyOf(x));
  for (const auto& kv : v->object)
    out->object.emplace_back(kv.first, copyOf(kv.second));
  return out;
}

/* JSON equality: arrays in order, objects key order aside. */
bool same(const JsonRef& a, const JsonRef& b) {
  if (isNull(a) || isNull(b))
    return isNull(a) && isNull(b);
  if (a->type != b->type)
    return false;
  switch (a->type) {
  case JsonType::Bool:
    return a->boolean == b->boolean;
  case JsonType::Int:
    return a->integer == b->integer;
  case JsonType::Float:
    return a->real == b->real;
  case JsonType::Str:
    return a->str == b->str;
  case JsonType::Array:
    if (a->array.size() != b->array.size())
      return false;
    for (std::size_t i = 0; i < a->array.size(); i++) {
      if (!same(a->array[i], b->array[i]))
        return false;
    }
    return true;
  case JsonType::Object:
    if (a->object.size() != b->object.size())
      return false;
    for (const auto& kv : a->object) {
      bool found = false;
      for (const auto& kw : b->object) {
        if (kw.first == kv.first) {
          found = true;
          if (!same(kv.second, kw.second))
            return false;
          break;
        }
      }
      if (!found)
        return false;
    }
    return true;
  default:
    return true;
  }
}

/* The phase number in `phase4`, `beforePhase4`; `beforeRelease` is 9. */
std::optional<int> phaseNumberOf(const SpecOptStr& v) {
  if (!v)
    return std::nullopt;
  if (*v == "beforeRelease")
    return 9;
  for (char c : *v) {
    if (c >= '1' && c <= '9')
      return c - '0';
  }
  return std::nullopt;
}

bool isDate(const std::string& s) {
  if (s.size() != 10 || s[4] != '-' || s[7] != '-')
    return false;
  for (std::size_t i = 0; i < s.size(); i++) {
    if (i == 4 || i == 7)
      continue;
    if (s[i] < '0' || s[i] > '9')
      return false;
  }
  return true;
}

std::string trim(const std::string& s) {
  std::size_t a = 0, b = s.size();
  while (a < b && std::isspace(static_cast<unsigned char>(s[a])))
    a++;
  while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1])))
    b--;
  return s.substr(a, b - a);
}

JsonPtr onEventJson() {
  std::vector<JsonPtr> out;
  for (const auto& e : kDepUpdateOnEvent()) {
    JsonPtr o = jobj();
    put(o, "when", jstr(e.first));
    put(o, "action", jstr(e.second));
    out.push_back(o);
  }
  return jarr(std::move(out));
}

JsonPtr trackingProcess(const std::string& owner,
                        const SpecOptStr& status = std::nullopt) {
  JsonPtr o = jobj();
  put(o, "process", jstr(kDepTrackingFlow));
  put(o, "owner", jstr(owner));
  if (status)
    put(o, "status", jstr(*status));
  return o;
}

void refuseUnreadable(const SpecRelease& r) {
  if (r.dependencyChangesError) {
    throw SpecDepUpdateRefusal(
        *r.dependencyChangesError,
        "the dependency changes (" + r.dependencyChangesPath +
            ") do not read as YAML; nothing is written until a person "
            "repairs the block");
  }
  // A block that reads, but as no list, holds no entry the update could
  // rewrite without losing what a person wrote there.
  const std::string& path = r.dependencyChangesPath;
  const std::string text = r.prm().content(path);
  if (trim(text).empty())
    return;
  JsonRef value;
  try {
    value = r.prm().embedded(path);
  } catch (const SpecEmbeddedException&) {
    value = nullptr;
  }
  if (value != nullptr && value->type == JsonType::Array)
    return;
  throw SpecDepUpdateRefusal("embeddedSchema",
                             "the dependency changes (" + path +
                                 ") are no list of entries; nothing is written "
                                 "until a person repairs the block");
}

/* The optional arguments of Update::todo. */
struct TodoParts {
  std::vector<JsonPtr> flows;
  bool body = false;
  bool userAction = false;
  SpecOptStr due;
  JsonPtr remind;
  JsonPtr reminders;
  SpecOptStr group;
  SpecOptStr category;
  bool optional = false;
  bool primary = false;
};

class Update {
public:
  Update(const SpecRelease& r, const SpecDepUpdateOptions& o,
         std::map<std::string, std::vector<JsonPtr>> applied)
      : r_(r), o_(o), applied_(std::move(applied)) {
    for (const SpecDepTodo& t : o.todos) {
      auto had = byRef_.find(t.ref);
      if (had == byRef_.end()) {
        order_.push_back(t.ref);
        byRef_.emplace(t.ref, t);
      } else if (had->second.deleted && !t.deleted) {
        had->second = t;
      }
    }
    stem_ = depUpdateIdStem(r);
  }

  std::vector<JsonPtr> create, update, place, messages, writes;

  /* ---- back-sync -------------------------------------------------------- */

  std::vector<JsonPtr> backSync() {
    placeMembers();
    std::vector<JsonPtr> out;
    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      JsonPtr entry = copyOf(d.entry);
      if (entry->type != JsonType::Object)
        entry = jobj();
      JsonPtr spec = member(entry, "spec");
      if (spec == nullptr || spec->type != JsonType::Object)
        spec = jobj();
      put(entry, "spec", spec);

      const std::set<std::string>& gone = placeOut_[d.id];
      std::vector<JsonPtr> items;
      for (const SpecGeneratedTodo& g : d.generated) {
        if (gone.count(g.todo.value_or("")) != 0)
          continue;
        items.push_back(item(g));
      }
      auto hasTodo = [&items](const SpecOptStr& todo) {
        for (const JsonPtr& i : items) {
          if (strMember(i, "todo") == todo)
            return true;
        }
        return false;
      };
      auto a = applied_.find(d.id);
      if (a != applied_.end()) {
        for (const JsonPtr& x : a->second) {
          if (hasTodo(strMember(x, "todo")))
            continue;
          items.push_back(copyOf(x));
        }
      }
      for (const std::string& ref : placeIn_[d.id]) {
        if (hasTodo(ref))
          continue;
        JsonPtr o = jobj();
        put(o, "todo", jstr(ref));
        items.push_back(o);
      }
      for (const JsonPtr& i : items) {
        const SpecDepTodo* t = todoOf(i);
        if (!live(t))
          continue;
        if (t->status)
          put(i, "status", jstr(*t->status));
        const SpecOptStr flow = strMember(i, "flow");
        const SpecDepTodoProcess* p = flow ? process(*t, *flow) : nullptr;
        if (p != nullptr && p->status)
          put(i, "flowStatus", jstr(*p->status));
      }
      // The schema's key order: todo, flow, flowStatus, status.
      for (JsonPtr& i : items) {
        JsonPtr o = jobj();
        for (const char* k : {"todo", "flow", "flowStatus", "status"}) {
          JsonPtr v = member(i, k);
          if (!isNull(v))
            put(o, k, v);
        }
        i = o;
      }
      generated_.emplace_back(d.id, items);

      const SpecProvider* provider = providerOf(d);
      const std::vector<JsonPtr> work = workItems(d, items);
      const SpecOptStr due = plannedAvailability(work);
      SpecOptStr providerRelease, providerStatus;
      const SpecDepTodo* candidateTodo =
          d.form != SpecOptStr("candidate") || work.empty() ? nullptr
                                                            : todoOf(work[0]);
      if (live(candidateTodo)) {
        const SpecOptStr& ci = candidateTodo->changeItem;
        const std::size_t hash = ci ? ci->find('#') : std::string::npos;
        if (ci && hash != std::string::npos && hash > 0) {
          providerRelease = ci->substr(0, hash);
          // A release whose PRM was not read keeps the status recorded.
          auto known = o_.providerReleases.find(*providerRelease);
          if (known != o_.providerReleases.end())
            providerStatus = known->second;
          else if (providerRelease == d.providerRelease)
            providerStatus = d.providerReleaseStatus;
        }
      }
      const std::string st = state(d, items, work, providerStatus);
      states_[d.id] = st;

      set(d, spec, "generated", items.empty() ? nullptr : jarr(items));
      set(d, spec, "state", jstr(st));
      const SpecOptStr planned = due ? due : d.plannedAvailability;
      set(d, spec, "plannedAvailability", planned ? jstr(*planned) : JsonPtr());
      // A deleted candidate keeps what was recorded.
      if (live(candidateTodo)) {
        set(d, spec, "providerRelease",
            providerRelease ? jstr(*providerRelease) : JsonPtr());
        set(d, spec, "providerReleaseStatus",
            providerStatus ? jstr(*providerStatus) : JsonPtr());
      }
      out.push_back(entry);

      trackingUpdates(d, items, st, provider);
    }
    groupTracking();
    return out;
  }

  /* ---- filing ----------------------------------------------------------- */

  void fileTodos() {
    std::map<std::string, std::string> groups;
    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      if (d.status == SpecOptStr("cancelled") || d.form != SpecOptStr("change"))
        continue;
      for (const JsonPtr& i : generatedOf(d.id)) {
        if (strMember(i, "status") == SpecOptStr("group") && live(todoOf(i)) &&
            groups.count(d.provider.value_or("")) == 0)
          groups[d.provider.value_or("")] = *strMember(i, "todo");
      }
    }
    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      if (d.status == SpecOptStr("cancelled"))
        continue;
      if (!generatedOf(d.id).empty())
        continue;
      const SpecProvider* provider = providerOf(d);
      const std::string form = d.form.value_or("");
      if (form == "candidate")
        candidate(d, provider);
      else if (form == "change")
        change(d, provider, groups);
      else if (form == "fork")
        fork(d);
      else if (form == "negotiation")
        negotiation(d, provider);
      else if (form == "product")
        product(d, provider);
    }
  }

  /* ---- the check, the proposals, the derived ---------------------------- */

  SpecDepUpdateResult finish(const std::vector<JsonPtr>& entries) {
    std::vector<SpecDepTodo> todos;
    for (const std::string& ref : order_)
      todos.push_back(byRef_.at(ref));
    SpecDepCheckOptions options;
    options.unreadable = o_.unreadable;
    options.otherReleases = o_.otherReleases;
    options.excusedEntries = o_.excusedEntries;
    options.gate = o_.gate;
    options.prmFile = prmFile();
    options.integrationAt = o_.integrationAt;
    const JsonPtr list = jarr(entries);
    SpecDepCheckResult check;
    if (writes.empty()) {
      check = checkDependencies(r_, todos, options);
    } else {
      const SpecRelease after = reread(list);
      check = checkDependencies(after, todos, options);
    }
    SpecDepUpdateResult result;
    SpecDepUpdatePlan& plan = result.plan;
    plan.release = r_.label();
    plan.prm = o_.prmSource;
    plan.ownerQuest = o_.ownerQuest;
    plan.idStem = stem_;
    plan.create = create;
    plan.update = update;
    plan.place = place;
    plan.proposals = proposals(check);
    plan.messages = messages;
    plan.derived = derived();
    plan.prmWrites = writes;
    plan.check = check;
    result.entries = list;
    result.path = r_.dependencyChangesPath;
    return result;
  }

private:
  const SpecRelease& r_;
  const SpecDepUpdateOptions& o_;
  std::map<std::string, std::vector<JsonPtr>> applied_;
  std::vector<std::string> order_;
  std::map<std::string, SpecDepTodo> byRef_;
  std::string stem_;
  std::map<std::string, std::string> states_;
  std::vector<std::pair<std::string, std::vector<JsonPtr>>> generated_;
  /* The todos an entry gains or gives up because each is attributed to its
   * own entry. */
  std::map<std::string, std::vector<std::string>> placeIn_;
  std::map<std::string, std::set<std::string>> placeOut_;
  /* The live groups the entries list, each with the first entry listing it,
   * in the order first listed. */
  std::vector<std::pair<std::string, std::string>> groupsListed_;

  std::string prmFile() const {
    const std::size_t slash = o_.prmSource.rfind('/');
    return slash == std::string::npos ? o_.prmSource
                                      : o_.prmSource.substr(slash + 1);
  }

  std::string ownerFile() const {
    return "todos." + o_.ownerQuest + ".todo.yaml";
  }

  std::string sourceOf(const SpecDependencyChange& d) const {
    return "tomspecs:" + o_.prmSource + "#" + d.id;
  }

  const SpecProvider* providerOf(const SpecDependencyChange& d) const {
    for (const SpecProvider& p : r_.providers) {
      if (d.provider && p.id == *d.provider)
        return &p;
    }
    return nullptr;
  }

  static bool live(const SpecDepTodo* t) { return t != nullptr && !t->deleted; }

  const SpecDepTodo* find(const std::string& ref) const {
    auto it = byRef_.find(ref);
    return it == byRef_.end() ? nullptr : &it->second;
  }

  const SpecDepTodo* todoOf(const JsonPtr& i) const {
    const SpecOptStr ref = strMember(i, "todo");
    return ref ? find(*ref) : nullptr;
  }

  const std::vector<JsonPtr>& generatedOf(const std::string& id) const {
    static const std::vector<JsonPtr> none;
    for (const auto& kv : generated_) {
      if (kv.first == id)
        return kv.second;
    }
    return none;
  }

  bool listsGroup(const std::string& ref) const {
    for (const auto& kv : groupsListed_) {
      if (kv.first == ref)
        return true;
    }
    return false;
  }

  /* ---- placing added members ------------------------------------------- */

  static std::string refIn(const std::string& quest, const std::string& id) {
    return id.find('/') != std::string::npos ? id : quest + "/" + id;
  }

  static bool isGroup(const SpecDepTodo* t, const SpecOptStr& itemStatus) {
    const SpecOptStr s = t != nullptr && t->status ? t->status : itemStatus;
    return s == SpecOptStr("group");
  }

  SpecOptStr entryOfOwnSource(const SpecOptStr& source) const {
    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      if (source == SpecOptStr(sourceOf(d)))
        return d.id;
    }
    return std::nullopt;
  }

  /* The entry todo `t` serves: its source, the todo whose work filed it, the
   * one entry its links name. */
  SpecOptStr
  attribute(const SpecDepTodo& t,
            const std::map<std::string, std::string>& anchors) const {
    if (t.source && startsWith(*t.source, "tomspecs:"))
      return entryOfOwnSource(t.source);
    if (t.filedByTodo) {
      auto by = anchors.find(refIn(t.quest(), *t.filedByTodo));
      if (by != anchors.end())
        return by->second;
    }
    std::set<std::string> linked;
    std::vector<std::string> links = t.blockedBy;
    links.insert(links.end(), t.dependencies.begin(), t.dependencies.end());
    for (const std::string& l : links) {
      auto e = anchors.find(refIn(t.quest(), l));
      if (e != anchors.end())
        linked.insert(e->second);
    }
    return linked.size() == 1 ? SpecOptStr(*linked.begin()) : std::nullopt;
  }

  /* Attributes every todo the entries hold or their groups comprise to its
   * own entry. */
  void placeMembers() {
    std::map<std::string, std::string> anchors, listedIn;
    std::vector<std::string> candidates;
    auto candidate = [&candidates](const std::string& ref) {
      if (!contains(candidates, ref))
        candidates.push_back(ref);
    };
    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      for (const SpecGeneratedTodo& g : d.generated) {
        if (!g.todo)
          continue;
        const std::string& ref = *g.todo;
        listedIn.emplace(ref, d.id);
        const SpecDepTodo* t = find(ref);
        if (!live(t))
          continue;
        if (isGroup(t, g.status)) {
          if (!listsGroup(ref))
            groupsListed_.emplace_back(ref, d.id);
          for (const std::string& m : t->members)
            candidate(refIn(t->quest(), m));
        } else if (t->source == SpecOptStr(sourceOf(d))) {
          anchors[ref] = d.id;
        } else {
          candidate(ref);
        }
      }
    }
    std::map<std::string, std::string> attributed;
    for (bool changed = true; changed;) {
      changed = false;
      for (const std::string& ref : candidates) {
        if (attributed.count(ref) != 0 || anchors.count(ref) != 0)
          continue;
        const SpecDepTodo* t = find(ref);
        if (!live(t) || isGroup(t, std::nullopt))
          continue;
        std::map<std::string, std::string> known = anchors;
        for (const auto& kv : attributed)
          known[kv.first] = kv.second;
        const SpecOptStr entry = attribute(*t, known);
        if (!entry)
          continue;
        attributed[ref] = *entry;
        changed = true;
      }
    }
    for (const std::string& ref : candidates) {
      auto entry = attributed.find(ref);
      if (entry == attributed.end())
        continue;
      auto listed = listedIn.find(ref);
      if (listed != listedIn.end() && listed->second == entry->second)
        continue;
      if (listed != listedIn.end())
        placeOut_[listed->second].insert(ref);
      placeIn_[entry->second].push_back(ref);
    }
  }

  /* The tracking flow of every group the entries list, from the entries its
   * members serve. */
  void groupTracking() {
    for (const auto& gl : groupsListed_) {
      const std::string& ref = gl.first;
      const SpecDepTodo& g = byRef_.at(ref);
      std::set<std::string> members;
      for (const std::string& m : g.members)
        members.insert(refIn(g.quest(), m));
      std::vector<std::string> entries;
      for (const auto& kv : generated_) {
        for (const JsonPtr& i : kv.second) {
          const SpecOptStr todo = strMember(i, "todo");
          if (todo != SpecOptStr(ref) && todo && members.count(*todo) != 0) {
            entries.push_back(kv.first);
            break;
          }
        }
      }
      if (entries.empty())
        entries.push_back(gl.second);
      std::vector<std::string> statuses;
      for (const std::string& e : entries) {
        auto st = states_.find(e);
        if (st == states_.end())
          continue;
        auto s = kDepTrackingStatusOfState().find(st->second);
        if (s != kDepTrackingStatusOfState().end())
          statuses.push_back(s->second);
      }
      const SpecOptStr status = depGroupTrackingStatus(statuses);
      if (!status)
        continue;
      const SpecDepTodoProcess* tracking =
          process(g, std::string(kDepTrackingFlow) + "@" + o_.ownerQuest);
      if (tracking != nullptr && tracking->status == status)
        continue;
      JsonPtr fields = jobj();
      put(fields, "processes", jarr({trackingProcess(o_.ownerQuest, status)}));
      JsonPtr u = jobj();
      put(u, "entry", jstr(gl.second));
      put(u, "todo", jstr(ref));
      put(u, "quest", jstr(g.quest()));
      put(u, "file", jstr("todos." + g.quest() + ".todo.yaml"));
      put(u, "fields", fields);
      update.push_back(u);
    }
  }

  /* The live group the entries list that comprises `todo`, or nullopt. */
  SpecOptStr groupOf(const SpecOptStr& todo) const {
    for (const auto& gl : groupsListed_) {
      const SpecDepTodo& g = byRef_.at(gl.first);
      for (const std::string& m : g.members) {
        if (SpecOptStr(refIn(g.quest(), m)) == todo)
          return gl.first;
      }
    }
    return std::nullopt;
  }

  static JsonPtr item(const SpecGeneratedTodo& g) {
    JsonPtr o = jobj();
    if (g.todo)
      put(o, "todo", jstr(*g.todo));
    if (g.flow)
      put(o, "flow", jstr(*g.flow));
    if (g.flowStatus)
      put(o, "flowStatus", jstr(*g.flowStatus));
    if (g.status)
      put(o, "status", jstr(*g.status));
    return o;
  }

  static const SpecDepTodoProcess* process(const SpecDepTodo& t,
                                           const std::string& flow) {
    const std::size_t at = flow.find('@');
    const std::string name =
        at == std::string::npos ? flow : flow.substr(0, at);
    const SpecOptStr owner = at == std::string::npos
                                 ? std::nullopt
                                 : SpecOptStr(flow.substr(at + 1));
    const SpecDepTodoProcess* found = nullptr;
    for (const SpecDepTodoProcess& p : t.processes) {
      if (p.process == name &&
          (!owner || p.owner.value_or(t.quest()) == *owner))
        found = &p;
    }
    return found;
  }

  static std::vector<JsonPtr> workItems(const SpecDependencyChange& d,
                                        const std::vector<JsonPtr>& items) {
    std::vector<JsonPtr> work;
    for (const JsonPtr& i : items) {
      if (strMember(i, "status") != SpecOptStr("group"))
        work.push_back(i);
    }
    if (d.form == SpecOptStr("change") || work.empty())
      return work;
    return {work[0]};
  }

  SpecOptStr plannedAvailability(const std::vector<JsonPtr>& work) const {
    SpecOptStr latest;
    for (const JsonPtr& i : work) {
      const SpecDepTodo* t = todoOf(i);
      const SpecOptStr due = live(t) ? t->due : std::nullopt;
      if (!due || !isDate(*due))
        continue;
      if (!latest || *due > *latest)
        latest = due;
    }
    return latest;
  }

  std::string state(const SpecDependencyChange& d,
                    const std::vector<JsonPtr>& items,
                    const std::vector<JsonPtr>& work,
                    const SpecOptStr& providerStatus) const {
    if (d.status == SpecOptStr("cancelled"))
      return "withdrawn";
    if (items.empty())
      return "to-file";
    std::vector<const SpecDepTodo*> todos;
    for (const JsonPtr& i : work) {
      const SpecDepTodo* t = todoOf(i);
      if (live(t))
        todos.push_back(t);
    }
    if (todos.empty())
      return d.state.value_or("filed");
    std::vector<std::string> flows;
    for (const JsonPtr& i : work) {
      const SpecOptStr f = strMember(i, "flowStatus");
      if (f)
        flows.push_back(*f);
    }
    auto anyTodo = [&todos](std::initializer_list<const char*> statuses) {
      for (const SpecDepTodo* t : todos) {
        for (const char* s : statuses) {
          if (t->status == SpecOptStr(s))
            return true;
        }
      }
      return false;
    };
    bool refusedFlow = false;
    for (const std::string& f : flows)
      refusedFlow = refusedFlow || contains(kDepRefusedFlowStatuses(), f);
    if (anyTodo({"failed", "cancelled"}) || refusedFlow)
      return "refused";
    const bool candidate = d.form == SpecOptStr("candidate");
    bool allCompleted = true;
    for (const SpecDepTodo* t : todos)
      allCompleted = allCompleted && t->status == SpecOptStr("completed");
    if (candidate ? providerStatus == SpecOptStr("released") : allCompleted)
      return "available";
    // Only a change or our fork's change is worked in the todo itself.
    const bool worked =
        d.form == SpecOptStr("change") || d.form == SpecOptStr("fork");
    if (candidate ? providerStatus == SpecOptStr("inWork")
                  : worked && anyTodo({"in-progress", "completed"}))
      return "in-work";
    if (candidate ? providerStatus.has_value() : contains(flows, "agreed"))
      return "agreed";
    if (contains(flows, "accepted"))
      return "accepted";
    return "filed";
  }

  void set(const SpecDependencyChange& d, const JsonPtr& spec,
           const std::string& key, const JsonPtr& value) {
    JsonPtr old = member(spec, key);
    if (old == nullptr)
      old = jnull();
    if (same(old, value))
      return;
    if (isNull(value))
      erase(spec, key);
    else
      put(spec, key, value);
    JsonPtr w = jobj();
    put(w, "entry", jstr(d.id));
    put(w, "field", jstr("spec." + key));
    put(w, "old", old);
    put(w, "new", isNull(value) ? jnull() : value);
    writes.push_back(w);
  }

  void trackingUpdates(const SpecDependencyChange& d,
                       const std::vector<JsonPtr>& items, const std::string& st,
                       const SpecProvider* provider) {
    bool told = false;
    for (const JsonPtr& i : items) {
      const SpecOptStr ref = strMember(i, "todo");
      const SpecDepTodo* t = ref ? find(*ref) : nullptr;
      if (!live(t) || isGroup(t, std::nullopt))
        continue;
      JsonPtr fields = jobj();
      const SpecDepTodoProcess* tracking =
          process(*t, std::string(kDepTrackingFlow) + "@" + o_.ownerQuest);
      auto status = kDepTrackingStatusOfState().find(st);
      if (status != kDepTrackingStatusOfState().end() &&
          (tracking == nullptr ||
           tracking->status != SpecOptStr(status->second)))
        put(fields, "processes",
            jarr({trackingProcess(o_.ownerQuest, status->second)}));
      const std::string source = sourceOf(d);
      if (t->source != SpecOptStr(source) &&
          (movedHere(t->source) ||
           (!t->source && contains(placeIn_[d.id], *ref))))
        put(fields, "source", jstr(source));
      if (fields->object.empty())
        continue;
      JsonPtr u = jobj();
      put(u, "entry", jstr(d.id));
      put(u, "todo", jstr(*ref));
      put(u, "quest", jstr(t->quest()));
      put(u, "file", jstr("todos." + t->quest() + ".todo.yaml"));
      put(u, "fields", fields);
      update.push_back(u);
      if (st == "withdrawn" && !told && provider != nullptr &&
          provider->quest) {
        told = true;
        JsonPtr m = jobj();
        put(m, "entry", jstr(d.id));
        put(m, "to", jstr("questMaster"));
        put(m, "quest", jstr(*provider->quest));
        put(m, "text",
            jstr(r_.label() + " withdrew its dependency change " + d.id + " (" +
                 titleOrInterface(d) +
                 "); the todos filed for it are no longer needed by " +
                 r_.label() + "."));
        messages.push_back(m);
      }
    }
  }

  static std::string titleOrInterface(const SpecDependencyChange& d) {
    if (d.title)
      return *d.title;
    return d.interfacePath.value_or("null");
  }

  bool movedHere(const SpecOptStr& source) const {
    if (!source || !startsWith(*source, "tomspecs:"))
      return false;
    const std::size_t hash = source->rfind('#');
    if (hash == std::string::npos)
      return false;
    const std::string file =
        source->substr(std::string("tomspecs:").size(),
                       hash - std::string("tomspecs:").size());
    auto split = [](const std::string& s) {
      std::vector<std::string> parts;
      const std::string sep = "/releases/";
      std::size_t from = 0;
      for (;;) {
        const std::size_t at = s.find(sep, from);
        parts.push_back(s.substr(
            from, at == std::string::npos ? std::string::npos : at - from));
        if (at == std::string::npos)
          return parts;
        from = at + sep.size();
      }
    };
    const std::vector<std::string> here = split(o_.prmSource);
    const std::vector<std::string> there = split(file);
    return here.size() == 2 && there.size() == 2 && here[0] == there[0] &&
           file != o_.prmSource;
  }

  /* ---- filing ----------------------------------------------------------- */

  static std::string name(const SpecProvider* p) {
    if (p != nullptr && p->name)
      return *p->name;
    if (p != nullptr)
      return p->id;
    return "the provider";
  }

  static std::string titleOf(const SpecDependencyChange& d) {
    return d.title.value_or(d.id);
  }

  /* The date `phase` of this release's phase plan: nullopt for an entry a
   * later release needs, whose phases are that release's. */
  SpecOptStr dueOf(const SpecDependencyChange& d,
                   const SpecOptStr& phase) const {
    if (d.neededByOtherRelease(r_.release.version))
      return std::nullopt;
    const std::optional<int> n = phaseNumberOf(phase);
    if (!n)
      return std::nullopt;
    auto it = o_.phaseDates.find("phase" + std::to_string(*n));
    return it == o_.phaseDates.end() ? std::nullopt : SpecOptStr(it->second);
  }

  JsonPtr todo(const SpecDependencyChange& d, const std::string& role,
               const std::string& title, const TodoParts& p) const {
    SpecOptStr b;
    if (p.body) {
      auto it = o_.interfaceBodies.find(d.id);
      if (it != o_.interfaceBodies.end())
        b = it->second;
    }
    JsonPtr out = jobj();
    put(out, "key", jstr(d.id + "/" + role));
    put(out, "entry", jstr(d.id));
    put(out, "role", jstr(role));
    put(out, "quest", jstr(o_.ownerQuest));
    put(out, "file", jstr(ownerFile()));
    put(out, "stem", jstr(stem_));
    put(out, "title", jstr(title));
    const std::string* description = jsonAsStr(jsonGet(d.entry, "description"));
    if (description != nullptr)
      put(out, "description", jstr(*description));
    if (b) {
      put(out, "body", jstr(*b));
      put(out, "body_type", jstr(kDepFragmentMediaType));
    }
    put(out, "source", jstr(sourceOf(d)));
    if (p.category)
      put(out, "category", jstr(*p.category));
    if (p.userAction)
      put(out, "user_action", jbool(true));
    if (p.due)
      put(out, "due", jstr(*p.due));
    if (!isNull(p.remind))
      put(out, "remind", p.remind);
    if (!isNull(p.reminders))
      put(out, "reminders", p.reminders);
    if (p.group)
      put(out, "group", jstr(*p.group));
    if (p.optional)
      put(out, "optional", jbool(true));
    if (p.primary)
      put(out, "primary", jbool(true));
    std::vector<JsonPtr> processes = {trackingProcess(o_.ownerQuest)};
    processes.insert(processes.end(), p.flows.begin(), p.flows.end());
    put(out, "processes", jarr(processes));
    put(out, "on_event", onEventJson());
    return out;
  }

  static JsonPtr flow(const std::string& process, const SpecOptStr& owner) {
    JsonPtr o = jobj();
    put(o, "process", jstr(process));
    if (owner)
      put(o, "owner", jstr(*owner));
    return o;
  }

  static JsonPtr rule(const std::string& r) {
    JsonPtr o = jobj();
    put(o, "rule", jstr(r));
    return o;
  }

  static SpecOptStr questOf(const SpecProvider* p) {
    return p != nullptr ? p->quest : std::nullopt;
  }

  JsonPtr placement(const SpecDependencyChange& d, const std::string& kind,
                    const std::string& target, const SpecProvider* p,
                    const std::string& detail) const {
    const SpecOptStr quest = questOf(p);
    JsonPtr o = jobj();
    put(o, "entry", jstr(d.id));
    put(o, "kind", jstr(kind));
    put(o, "target", jstr(target));
    put(o, "quest", jopt(quest));
    put(o, "file", quest ? jstr("todos." + *quest + ".todo.yaml") : jnull());
    put(o, "provider", jopt(d.provider));
    put(o, "detail", jstr(detail));
    return o;
  }

  void candidate(const SpecDependencyChange& d, const SpecProvider* p) {
    const SpecOptStr quest = questOf(p);
    TodoParts parts;
    parts.body = true;
    parts.category = "A";
    parts.due = dueOf(d, d.byContract);
    parts.primary = true;
    parts.flows = {
        flow(p != nullptr && p->flow ? *p->flow : "candidate", quest)};
    JsonPtr t = todo(d, "candidate", titleOf(d), parts);
    create.push_back(t);
    place.push_back(placement(
        d, "candidatesGroup", d.id + "/candidate", p,
        "a reference todo to the candidate in the candidates group of " +
            name(p) + ", through its candidates write path"));
  }

  void change(const SpecDependencyChange& d, const SpecProvider* p,
              std::map<std::string, std::string>& groups) {
    const std::string key = d.provider.value_or("");
    std::string group;
    auto known = groups.find(key);
    if (known != groups.end()) {
      group = known->second;
    } else {
      group = "group/" + key;
      groups[key] = group;
      std::vector<std::pair<const SpecSyncPoint*, std::size_t>> points;
      std::size_t index = 0;
      for (const SpecSyncPoint& s : r_.syncPoints) {
        if (s.partnerProduct == d.provider)
          points.emplace_back(&s, index++);
      }
      std::stable_sort(
          points.begin(), points.end(), [](const auto& a, const auto& b) {
            const int pa = phaseNumberOf(a.first->position).value_or(9);
            const int pb = phaseNumberOf(b.first->position).value_or(9);
            return pa != pb ? pa < pb : a.second < b.second;
          });
      std::vector<JsonPtr> phases;
      for (const auto& pt : points) {
        JsonPtr ph = jobj();
        put(ph, "moment", jstr(pt.first->id));
        put(ph, "position", jopt(pt.first->position));
        put(ph, "members", jarr());
        phases.push_back(ph);
      }
      JsonPtr g = jobj();
      put(g, "key", jstr(group));
      put(g, "entry", jstr(d.id));
      put(g, "role", jstr("group"));
      put(g, "quest", jstr(o_.ownerQuest));
      put(g, "file", jstr(ownerFile()));
      put(g, "stem", jstr(stem_));
      put(g, "title",
          jstr("Dependency changes of " + r_.label() + " at " + name(p)));
      put(g, "status", jstr("group"));
      put(g, "source", jstr(sourceOf(d)));
      put(g, "members", jarr());
      put(g, "phases", jarr(phases));
      put(g, "processes", jarr({trackingProcess(o_.ownerQuest)}));
      put(g, "on_event", onEventJson());
      create.push_back(g);
      place.push_back(placement(
          d, "questMaster", group, p,
          "a reference todo to the group in the quest of " + name(p) +
              ", delivered as a request to its quest master, who places "
              "it in its own lane"));
    }
    TodoParts parts;
    parts.body = true;
    parts.group = group;
    parts.due = dueOf(d, d.byImplementation);
    parts.primary = true;
    if (p != nullptr && p->flow)
      parts.flows = {flow(*p->flow, p->quest)};
    JsonPtr m = todo(d, "change", titleOf(d), parts);
    create.push_back(m);
    const std::string memberKey = d.id + "/change";
    for (const JsonPtr& c : create) {
      if (strMember(c, "key") != SpecOptStr(group))
        continue;
      member(c, "members")->array.push_back(jstr(memberKey));
      JsonPtr phases = member(c, "phases");
      if (phases->array.empty())
        continue;
      const int contract = phaseNumberOf(d.byContract).value_or(4);
      JsonPtr at = phases->array.back();
      for (const JsonPtr& ph : phases->array) {
        if (phaseNumberOf(strMember(ph, "position")).value_or(9) >= contract) {
          at = ph;
          break;
        }
      }
      member(at, "members")->array.push_back(jstr(memberKey));
    }
  }

  void fork(const SpecDependencyChange& d) {
    const std::string title = titleOf(d);
    const SpecOptStr due = dueOf(d, d.byImplementation);
    TodoParts change;
    change.body = true;
    change.primary = true;
    change.due = due;
    create.push_back(todo(d, "change", title, change));
    TodoParts pr;
    pr.userAction = true;
    pr.flows = {flow("pull-request", o_.ownerQuest)};
    create.push_back(
        todo(d, "pullRequest", "File the pull request upstream: " + title, pr));
    TodoParts recheck;
    recheck.due = due;
    if (due) {
      JsonPtr r = jobj();
      put(r, "before", jstr("P7D"));
      put(r, "time", jstr("09:00"));
      recheck.reminders = jarr({r});
    } else {
      recheck.remind = rule("weekly");
    }
    create.push_back(
        todo(d, "recheck", "Re-check what upstream did: " + title, recheck));
  }

  void negotiation(const SpecDependencyChange& d, const SpecProvider* p) {
    TodoParts parts;
    parts.body = true;
    parts.userAction = true;
    parts.primary = true;
    parts.due = dueOf(d, d.byContract);
    parts.flows = {flow("negotiation", o_.ownerQuest)};
    create.push_back(todo(d, "negotiation",
                          "Negotiate with " + name(p) + ": " + titleOf(d),
                          parts));
  }

  void product(const SpecDependencyChange& d, const SpecProvider* p) {
    TodoParts watch;
    watch.primary = true;
    watch.remind = rule("monthly");
    create.push_back(
        todo(d, "watch", "Watch the releases of " + name(p) + ": " + titleOf(d),
             watch));
    TodoParts request;
    request.body = true;
    request.userAction = true;
    request.optional = true;
    create.push_back(
        todo(d, "request", "Ask " + name(p) + ": " + titleOf(d), request));
  }

  /* ---- the check, the proposals, the derived ---------------------------- */

  SpecRelease reread(const JsonPtr& entries) const {
    std::vector<SpecNamedDocument> docs;
    for (const std::string& n : r_.set->names()) {
      SpecDocument doc = *r_.set->get(n);
      if (n == r_.prmName)
        doc.setEmbedded(r_.dependencyChangesPath, entries, r_.set->model());
      docs.emplace_back(n, std::move(doc));
    }
    std::optional<SpecRelease> after =
        SpecRelease::read(SpecDocumentSet(r_.set->model(), std::move(docs)));
    if (!after)
      throw std::logic_error("the release's set lost its PRM");
    return std::move(*after);
  }

  std::vector<JsonPtr> proposals(const SpecDepCheckResult& check) const {
    std::vector<JsonPtr> out;
    for (const SpecDepCheckFinding& f : check.findings) {
      const SpecDepTodo* t = f.todo ? find(*f.todo) : nullptr;
      if (f.code == SpecDepCheckCode::DepBodyDrift) {
        SpecOptStr ours;
        if (f.entry) {
          auto it = o_.interfaceBodies.find(*f.entry);
          if (it != o_.interfaceBodies.end())
            ours = it->second;
        }
        bool negotiation = false;
        if (t != nullptr) {
          for (const SpecDepTodoProcess& p : t->processes) {
            if (p.process == "negotiation" &&
                contains(kDepNegotiationOutcomes(), p.status.value_or("")))
              negotiation = true;
          }
        }
        const SpecDepProposalKind kind =
            f.side == SpecOptStr("ours") ? SpecDepProposalKind::BodyRefresh
            : negotiation ? SpecDepProposalKind::NegotiationOutcome
                          : SpecDepProposalKind::InterfaceChanged;
        JsonPtr o = jobj();
        put(o, "kind", jstr(specDepProposalKindName(kind)));
        put(o, "entry", jopt(f.entry));
        put(o, "todo", jopt(f.todo));
        put(o, "concerns", jstr("text"));
        put(o, "side", jopt(f.side));
        put(o, "ours", jopt(ours));
        put(o, "theirs", t == nullptr ? jnull() : jopt(t->body));
        put(o, "options",
            kind == SpecDepProposalKind::BodyRefresh
                ? jstrs({"send", "keep"})
                : jstrs({"adopt", "keep"}));
        put(o, "detail", jstr(f.detail));
        out.push_back(o);
      } else if (f.code == SpecDepCheckCode::DepAddedTodo) {
        JsonPtr o = jobj();
        put(o, "kind",
            jstr(specDepProposalKindName(SpecDepProposalKind::MemberAdded)));
        put(o, "entry", jopt(f.entry));
        put(o, "todo", jopt(f.todo));
        put(o, "group", jopt(groupOf(f.todo)));
        put(o, "concerns", jstr("todo"));
        put(o, "ours", jnull());
        put(o, "theirs", jopt(f.todo));
        put(o, "options", jstrs({"newEntry", "addToEntry", "ignore"}));
        put(o, "detail", jstr(f.detail));
        out.push_back(o);
      } else if (f.code == SpecDepCheckCode::DepRefDeleted) {
        JsonPtr o = jobj();
        put(o, "kind",
            jstr(specDepProposalKindName(SpecDepProposalKind::TodoDeleted)));
        put(o, "entry", jopt(f.entry));
        put(o, "todo", jopt(f.todo));
        put(o, "concerns", jstr("todo"));
        put(o, "ours", jopt(f.todo));
        put(o, "theirs", jnull());
        put(o, "options", jstrs({"refile", "markRefused"}));
        put(o, "detail", jstr(f.detail));
        out.push_back(o);
      }
    }
    return out;
  }

  bool agreed(const std::string& entry) const {
    auto it = states_.find(entry);
    return it != states_.end() && contains(kDepAgreedStates(), it->second);
  }

  JsonPtr derived() const {
    std::vector<const SpecDependencyChange*> active;
    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      auto it = states_.find(d.id);
      if (it == states_.end() || it->second != "withdrawn")
        active.push_back(&d);
    }
    std::map<std::string, std::vector<std::string>> itemFeatures;
    for (const SpecChangeItem& i : r_.changeItems) {
      if (!contains(leftItemStatuses(), i.status.value_or("")))
        itemFeatures[i.id] = i.features;
    }
    std::map<std::string, std::vector<std::string>> needs;
    auto need = [&needs](const std::string& feature, const std::string& e) {
      std::vector<std::string>& l = needs[feature];
      if (!contains(l, e))
        l.push_back(e);
    };
    for (const SpecDependencyChange* d : active) {
      for (const std::string& f : d->neededByFeatures)
        need(f, d->id);
      for (const std::string& c : d->neededByChangeItems) {
        const std::size_t hash = c.rfind('#');
        const std::string local =
            hash == std::string::npos ? c : c.substr(hash + 1);
        auto it = itemFeatures.find(local);
        if (it == itemFeatures.end())
          continue;
        for (const std::string& f : it->second)
          need(f, d->id);
      }
    }
    for (const auto& kv : itemFeatures) {
      for (const std::string& f : kv.second)
        needs[f];
    }
    std::vector<JsonPtr> features;
    std::set<std::string> takeable;
    for (const auto& kv : needs) {
      bool all = true;
      std::vector<std::string> waiting;
      for (const std::string& e : kv.second) {
        if (!agreed(e)) {
          all = false;
          waiting.push_back(e);
        }
      }
      if (all)
        takeable.insert(kv.first);
      JsonPtr o = jobj();
      put(o, "feature", jstr(kv.first));
      put(o, "takeable", jbool(all));
      put(o, "entries", jstrs(kv.second));
      put(o, "waitingFor", jstrs(waiting));
      features.push_back(o);
    }

    std::map<std::string, std::vector<std::string>> stageFeatures, stageEntries;
    auto add = [](std::map<std::string, std::vector<std::string>>& m,
                  const std::string& stage, const std::string& v) {
      std::vector<std::string>& l = m[stage];
      if (!contains(l, v))
        l.push_back(v);
    };
    for (const SpecChangeItem& i : r_.changeItems) {
      if (contains(leftItemStatuses(), i.status.value_or("")))
        continue;
      for (const std::string& s : i.stages) {
        stageFeatures[s];
        for (const std::string& f : i.features)
          add(stageFeatures, s, f);
      }
    }
    const SpecDocument* bp = r_.blueprint();
    if (bp != nullptr) {
      static const std::regex stagePattern("/STAGE-STAG-LST-([0-9]+)(/|$)");
      for (const std::string& form : bp->formPaths()) {
        std::smatch m;
        if (!std::regex_search(form, m, stagePattern))
          continue;
        const std::size_t end =
            static_cast<std::size_t>(m.position(0) + m.length(0));
        const std::string item =
            form.substr(0, end - (m[2].length() == 0 ? 0 : 1));
        const std::string* sid = bp->itemSectionIdOpt(item);
        const std::string id =
            sid != nullptr ? *sid : "STAGE-STAG-" + m[1].str();
        const std::string* included =
            bp->formFieldOpt(form, "includedFeatures");
        if (included == nullptr)
          continue;
        for (const std::string& f : splitReleaseList(*included))
          add(stageFeatures, id, f);
      }
    }
    for (const SpecDependencyChange* d : active) {
      for (const std::string& s : d->neededByStages) {
        add(stageEntries, s, d->id);
        stageFeatures[s];
      }
    }
    std::vector<JsonPtr> stages;
    for (auto& kv : stageFeatures) {
      std::vector<std::string> fs = kv.second;
      std::sort(fs.begin(), fs.end());
      std::vector<std::string> waiting;
      for (const std::string& f : fs) {
        if (takeable.count(f) == 0 && needs.count(f) != 0)
          waiting.push_back(f);
      }
      std::vector<std::string> entries;
      auto es = stageEntries.find(kv.first);
      if (es != stageEntries.end()) {
        for (const std::string& e : es->second) {
          if (!agreed(e))
            entries.push_back(e);
        }
      }
      const bool ready = waiting.empty() && entries.empty();
      waiting.insert(waiting.end(), entries.begin(), entries.end());
      JsonPtr o = jobj();
      put(o, "stage", jstr(kv.first));
      put(o, "ready", jbool(ready));
      put(o, "features", jstrs(fs));
      put(o, "waitingFor", jstrs(waiting));
      stages.push_back(o);
    }
    JsonPtr out = jobj();
    put(out, "features", jarr(features));
    put(out, "stages", jarr(stages));
    return out;
  }
};

} // namespace

/* ---- the planning writes ------------------------------------------------- */

const std::vector<std::string>& depPlanningPlaces() {
  static const std::vector<std::string> places = {
      "/spec/generated", "/spec/state", "/spec/plannedAvailability",
      "/spec/providerRelease", "/spec/providerReleaseStatus"};
  return places;
}

std::set<int>
specPlanningWrites(const std::optional<SpecEmbeddedContent>& def,
                   const std::vector<SpecEmbeddedChange>& changes) {
  if (!def || def->mediaType != kDepChangesMediaType)
    return {};
  auto atPlace = [](const std::string& pointer) {
    for (const std::string& p : depPlanningPlaces()) {
      if (pointer == p || startsWith(pointer, p + "/"))
        return true;
    }
    return false;
  };
  std::map<std::string, std::vector<int>> byEntry;
  std::set<std::string> mixed;
  for (std::size_t i = 0; i < changes.size(); i++) {
    if (!changes[i].key)
      continue;
    const std::string& key = *changes[i].key;
    byEntry[key].push_back(static_cast<int>(i));
    if (!atPlace(changes[i].pointer))
      mixed.insert(key);
  }
  std::set<int> out;
  for (const auto& kv : byEntry) {
    if (mixed.count(kv.first) != 0)
      continue;
    out.insert(kv.second.begin(), kv.second.end());
  }
  return out;
}

/* ---- constants ----------------------------------------------------------- */

const std::vector<std::pair<std::string, std::string>>& kDepUpdateOnEvent() {
  static const std::vector<std::pair<std::string, std::string>> v = {
      {"status", "dependency_update"},
      {"flow", "dependency_update"},
      {"member_added", "dependency_update"}};
  return v;
}

const std::vector<std::string>& kDepEntryStates() {
  static const std::vector<std::string> v = {"to-file", "filed",    "accepted",
                                             "agreed",  "in-work",  "available",
                                             "refused", "withdrawn"};
  return v;
}

const std::vector<std::string>& kDepAgreedStates() {
  static const std::vector<std::string> v = {"agreed", "in-work", "available"};
  return v;
}

const std::map<std::string, std::string>& kDepTrackingStatusOfState() {
  static const std::map<std::string, std::string> v = {
      {"filed", "filed"},         {"accepted", "accepted"},
      {"agreed", "accepted"},     {"in-work", "in-work"},
      {"available", "delivered"}, {"refused", "refused"},
      {"withdrawn", "withdrawn"}};
  return v;
}

const std::vector<std::string>& kDepRefusedFlowStatuses() {
  static const std::vector<std::string> v = {"refused", "rejected"};
  return v;
}

const std::vector<std::string>& kDepNegotiationOutcomes() {
  static const std::vector<std::string> v = {"agreed", "modified"};
  return v;
}

SpecOptStr depGroupTrackingStatus(const std::vector<std::string>& statuses) {
  if (statuses.empty())
    return std::nullopt;
  std::vector<std::string> open;
  for (const std::string& s : statuses) {
    if (s != "withdrawn")
      open.push_back(s);
  }
  if (open.empty())
    return std::string("withdrawn");
  auto every = [&open](std::initializer_list<const char*> of) {
    for (const std::string& s : open) {
      bool in = false;
      for (const char* x : of)
        in = in || s == x;
      if (!in)
        return false;
    }
    return true;
  };
  if (every({"refused"}))
    return std::string("refused");
  if (every({"delivered", "refused"}))
    return std::string("delivered");
  if (contains(open, "in-work") || contains(open, "delivered"))
    return std::string("in-work");
  if (contains(open, "accepted"))
    return std::string("accepted");
  return std::string("filed");
}

const char* specDepProposalKindName(SpecDepProposalKind kind) {
  switch (kind) {
  case SpecDepProposalKind::InterfaceChanged:
    return "interfaceChanged";
  case SpecDepProposalKind::NegotiationOutcome:
    return "negotiationOutcome";
  case SpecDepProposalKind::BodyRefresh:
    return "bodyRefresh";
  case SpecDepProposalKind::MemberAdded:
    return "memberAdded";
  case SpecDepProposalKind::TodoDeleted:
    return "todoDeleted";
  }
  return "";
}

const std::vector<SpecDepProposalKind>& specDepProposalKinds() {
  static const std::vector<SpecDepProposalKind> v = {
      SpecDepProposalKind::InterfaceChanged,
      SpecDepProposalKind::NegotiationOutcome, SpecDepProposalKind::BodyRefresh,
      SpecDepProposalKind::MemberAdded, SpecDepProposalKind::TodoDeleted};
  return v;
}

/* ---- the plan and the result --------------------------------------------- */

JsonPtr SpecDepUpdatePlan::toJsonValue() const {
  std::string err;
  JsonPtr checkJson = jsonParse(check.toJson(), &err);
  JsonPtr o = jobj();
  put(o, "format", jstr(kDepUpdatePlanFormat));
  put(o, "formatVersion", jstr(kDepUpdatePlanVersion));
  put(o, "release", jstr(release));
  put(o, "prm", jstr(prm));
  put(o, "ownerQuest", jstr(ownerQuest));
  put(o, "idStem", jstr(idStem));
  put(o, "create", jarr(create));
  put(o, "update", jarr(update));
  put(o, "place", jarr(place));
  put(o, "proposals", jarr(proposals));
  put(o, "messages", jarr(messages));
  put(o, "derived", derived != nullptr ? derived : jobj());
  put(o, "prmWrites", jarr(prmWrites));
  put(o, "check", checkJson != nullptr ? checkJson : jnull());
  return o;
}

std::string SpecDepUpdatePlan::toJson() const {
  return specJsonEncode(*toJsonValue());
}

void SpecDepUpdateResult::writeTo(SpecDocument& prm, const SpecModel& model,
                                  const SpecSchemaResolver* schemas) const {
  if (!changesPrm())
    return;
  prm.setEmbedded(path, entries, model, schemas);
}

std::string depUpdateIdStem(const SpecRelease& release) {
  std::string product = release.release.product.value_or("product");
  if (startsWith(product, "tom_"))
    product = product.substr(4);
  std::string stem;
  for (char c : product) {
    if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))
      stem += c;
  }
  stem += "dep";
  for (char c : release.release.version.value_or("")) {
    if (c >= '0' && c <= '9')
      stem += c;
  }
  return stem;
}

SpecDepUpdateResult planDependencyUpdate(const SpecRelease& release,
                                         const SpecDepUpdateOptions& options) {
  refuseUnreadable(release);
  Update u(release, options, {});
  const std::vector<JsonPtr> entries = u.backSync();
  u.fileTodos();
  return u.finish(entries);
}

SpecDepUpdateResult applyDependencyUpdate(const SpecRelease& release,
                                          const JsonRef& applied,
                                          const SpecDepUpdateOptions& options) {
  refuseUnreadable(release);
  const std::string* format = jsonAsStr(jsonGet(applied, "format"));
  if (format == nullptr || *format != kDepUpdateAppliedFormat) {
    throw SpecDepUpdateRefusal("appliedInvalid",
                               std::string("the applied record is no ") +
                                   kDepUpdateAppliedFormat + " record");
  }
  std::set<std::string> ids;
  for (const SpecDependencyChange& d : release.dependencyChanges)
    ids.insert(d.id);
  std::map<std::string, std::vector<JsonPtr>> byEntry;
  const JsonRef created = jsonGet(applied, "created");
  const std::size_t n = created != nullptr && created->type == JsonType::Array
                            ? created->array.size()
                            : 0;
  for (std::size_t i = 0; i < n; i++) {
    const JsonRef m = created->array[i];
    const std::string* entry = jsonAsStr(jsonGet(m, "entry"));
    const std::string* todo = jsonAsStr(jsonGet(m, "todo"));
    if (m == nullptr || m->type != JsonType::Object || entry == nullptr ||
        todo == nullptr)
      throw SpecDepUpdateRefusal(
          "appliedInvalid", "every created todo names its entry and its todo");
    if (ids.count(*entry) == 0)
      throw SpecDepUpdateRefusal("appliedInvalid",
                                 "the applied record names " + *entry +
                                     ", which the PRM does not have");
    JsonPtr item = jobj();
    put(item, "todo", jstr(*todo));
    for (const char* k : {"flow", "flowStatus", "status"}) {
      const JsonRef v = jsonGet(m, k);
      if (!isNull(v))
        put(item, k, copyOf(v));
    }
    byEntry[*entry].push_back(item);
  }
  Update u(release, options, std::move(byEntry));
  const std::vector<JsonPtr> entries = u.backSync();
  u.fileTodos();
  return u.finish(entries);
}

} // namespace som
