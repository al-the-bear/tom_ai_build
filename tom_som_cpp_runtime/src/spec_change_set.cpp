/* spec_change_set — see include/spec_change_set.hpp. */
#include "spec_change_set.hpp"

#include <algorithm>
#include <map>
#include <regex>

#include "spec_change_items.hpp"
#include "spec_document_set.hpp"
#include "spec_json_schema.hpp"

namespace som {

namespace {

std::string js(const SpecOptStr& v) { return v ? jsonEncodeStr(*v) : "null"; }

std::string jl(const std::vector<std::string>& v) {
  std::string out = "[";
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ",") + jsonEncodeStr(v[i]);
  return out + "]";
}

bool contains(const std::vector<std::string>& v, const std::string& s) {
  return std::find(v.begin(), v.end(), s) != v.end();
}

bool contains(const std::vector<std::string>& v, const SpecOptStr& s) {
  return s && contains(v, *s);
}

std::string trim(const std::string& s) {
  const char* ws = " \t\n\r\f\v";
  const std::size_t a = s.find_first_not_of(ws);
  if (a == std::string::npos)
    return "";
  return s.substr(a, s.find_last_not_of(ws) - a + 1);
}

std::string join(const std::vector<std::string>& v, const std::string& sep) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : sep) + v[i];
  return out;
}

/* A JSON value as Dart's string interpolation prints it. */
std::string dartText(const JsonRef& v) {
  if (v->type == JsonType::Str)
    return v->str;
  if (v->type == JsonType::Bool)
    return v->boolean ? "true" : "false";
  return specJsonEncode(*v);
}

struct Refuse {
  SpecChangeSetRefusalCode code;
  std::string message;
  SpecOptStr item;
};

const std::vector<std::string> kChangedItemStatuses = {"specified", "realized",
                                                       "delivered"};
const std::vector<std::string> kFeatureRegistry = {"FPE"};
const std::vector<std::string> kRequirementRegistries = {"FRE", "TERQ", "SECRQ",
                                                         "ORRQ"};
const std::vector<std::string> kStageRegistry = {"STAGE"};

/* What the planning review confirms for an item of `category` in a release
 * of `kind`. */
std::vector<std::string> confirmOf(const SpecOptStr& kind,
                                   const SpecOptStr& category) {
  std::vector<std::string> out;
  if (kind == SpecOptStr("patch") && category == SpecOptStr("aRequest"))
    out.push_back("fixSized");
  if (kind == SpecOptStr("emergency"))
    out.push_back("urgent");
  return out;
}

SpecChangeSetOpResult
add(const SpecChangeSetOp& o, int index, const SpecRelease& release,
    SpecDocument& work,
    const std::map<std::string, std::vector<std::string>>& declared,
    bool checkFeatures) {
  using Code = SpecChangeSetRefusalCode;
  static const std::regex todoRef("^[^/\\s]+/[^/\\s]+$");
  const std::string todo = trim(o.todo.value_or(""));
  if (!std::regex_match(todo, todoRef))
    throw Refuse{Code::InvalidOp,
                 "add names no todo as <quest>/<id> (" +
                     (todo.empty() ? std::string("none") : "\"" + todo + "\"") +
                     ")",
                 {}};
  const std::string title = trim(o.title.value_or(""));
  if (title.empty() || title.find('\n') != std::string::npos)
    throw Refuse{
        Code::InvalidOp, "add of " + todo + " gives no title on one line", {}};
  const std::string written = trim(o.category.value_or(""));
  SpecOptStr category;
  for (const auto& kv : kChangeCategoryLetters()) {
    if (kv.first == written)
      category = kv.second;
  }
  if (!category && contains(specChangeCategories(), written))
    category = written;
  if (!category)
    throw Refuse{
        Code::InvalidOp,
        "add of " + todo + " gives no category A to F (" +
            (written.empty() ? std::string("none") : "\"" + written + "\"") +
            ")",
        {}};
  SpecOptStr source;
  if (o.source)
    source = trim(*o.source);
  if (source && !contains(kChangeSources(), *source))
    throw Refuse{Code::InvalidOp,
                 "the source \"" + *source + "\" is none of " +
                     join(kChangeSources(), ", "),
                 {}};
  const std::string status = o.status ? trim(*o.status) : "proposed";
  if (status != "proposed" && status != "taken")
    throw Refuse{Code::InvalidOp,
                 "an item is added proposed or taken, not \"" + status + "\"",
                 {}};

  const std::string kind = release.release.kind.value_or("");
  if (!releaseCategoryCondition(kind, *category))
    throw Refuse{Code::KindRefusesCategory,
                 std::string(kind == "emergency" ? "an" : "a") + " " + kind +
                     " release takes no " + *category + " item",
                 {}};
  for (const SpecChangeItem& i : release.changeItems) {
    if (i.todo == SpecOptStr(todo))
      throw Refuse{Code::TodoInSet,
                   "the todo " + todo + " is " + i.id +
                       " of the change set already",
                   i.id};
  }

  std::vector<std::pair<std::string, std::vector<std::string>>> byField = {
      {"features", {}}, {"requirements", {}}, {"stages", {}}};
  auto fieldList =
      [&byField](const std::string& f) -> std::vector<std::string>& {
    for (auto& kv : byField) {
      if (kv.first == f)
        return kv.second;
    }
    return byField.front().second;
  };
  auto registries =
      [](const std::string& f) -> const std::vector<std::string>& {
    if (f == "features")
      return kFeatureRegistry;
    if (f == "requirements")
      return kRequirementRegistries;
    return kStageRegistry;
  };
  for (const std::string& raw : o.links) {
    const std::string link = trim(raw);
    SpecOptStr field;
    for (const auto& kv : kChangeLinkFields()) {
      if (link.rfind(kv.first, 0) == 0) {
        field = kv.second;
        break;
      }
    }
    if (!field)
      throw Refuse{Code::UnknownLink,
                   "the link \"" + link +
                       "\" is no feature (FPE-), requirement (FRE-, TERQ-, "
                       "SECRQ-, ORRQ-) or stage (STAGE-)",
                   {}};
    if (checkFeatures) {
      bool found = false;
      for (const std::string& g : registries(*field)) {
        auto it = declared.find(g);
        if (it != declared.end() && contains(it->second, link))
          found = true;
      }
      if (!found)
        throw Refuse{Code::UnknownLink,
                     "the link " + link + " is declared by no entry of " +
                         join(registries(*field), ", ") + " in the Blueprint",
                     {}};
    }
    std::vector<std::string>& l = fieldList(*field);
    if (!contains(l, link))
      l.push_back(link);
  }
  if (checkFeatures && *category == "cFeature") {
    const SpecOptStr& planned = release.release.plannedRelease;
    for (const std::string& f : fieldList("features")) {
      for (const SpecDependencyChange& d : release.dependencyChanges) {
        if (!contains(d.neededByFeatures, f))
          continue;
        if (dependencyChangeAvailable(d, planned))
          continue;
        throw Refuse{Code::FeatureBlocked,
                     "feature " + f + " needs " + d.id +
                         ", which is still unavailable for this release",
                     {}};
      }
    }
  }

  long long highest = 0;
  static const std::regex itemId("^CHI-ITEM-([1-9][0-9]*)$");
  for (const SpecChangeItem& i : release.changeItems) {
    std::smatch m;
    if (std::regex_match(i.id, m, itemId)) {
      const long long n = std::stoll(m[1].str());
      if (n > highest)
        highest = n;
    }
  }
  const std::string id = "CHI-ITEM-" + std::to_string(highest + 1);
  const std::string path =
      work.addListItemWithSectionId(release.changeSetPath, id);
  const std::string form = path + "/content";
  work.setHeadline(path, title);
  work.setFormField(form, "category", *category);
  work.setFormField(form, "todo", todo);
  if (source)
    work.setFormField(form, "source", *source);
  for (const auto& kv : byField) {
    if (!kv.second.empty())
      work.setFormField(form, kv.first, join(kv.second, ", "));
  }
  work.setFormField(form, "status", status);
  SpecChangeSetOpResult r;
  r.index = index;
  r.op = o.op;
  r.item = id;
  r.status = status;
  r.confirm = confirmOf(kind, category);
  return r;
}

} // namespace

const char* specChangeSetRefusalCodeName(SpecChangeSetRefusalCode code) {
  switch (code) {
  case SpecChangeSetRefusalCode::InvalidOp:
    return "invalidOp";
  case SpecChangeSetRefusalCode::ReleaseClosed:
    return "releaseClosed";
  case SpecChangeSetRefusalCode::InitialDevelopment:
    return "initialDevelopment";
  case SpecChangeSetRefusalCode::KindRefusesCategory:
    return "kindRefusesCategory";
  case SpecChangeSetRefusalCode::FeatureBlocked:
    return "featureBlocked";
  case SpecChangeSetRefusalCode::TodoInSet:
    return "todoInSet";
  case SpecChangeSetRefusalCode::WrongStatus:
    return "wrongStatus";
  case SpecChangeSetRefusalCode::UnknownItem:
    return "unknownItem";
  case SpecChangeSetRefusalCode::UnknownLink:
    return "unknownLink";
  }
  return "";
}

SpecChangeSetError::SpecChangeSetError(std::string message)
    : message(std::move(message)) {
  what_ = "prmInvalid: " + this->message;
}

std::string SpecChangeSetError::toJson() const {
  return "{\"code\":\"prmInvalid\",\"message\":" + jsonEncodeStr(message) + "}";
}

const std::vector<std::pair<std::string, std::string>>&
kChangeCategoryLetters() {
  static const std::vector<std::pair<std::string, std::string>> v = {
      {"A", "aRequest"}, {"B", "bInternal"}, {"C", "cFeature"},
      {"D", "dFix"},     {"E", "eCoreIdea"}, {"F", "fDefect"}};
  return v;
}

const std::vector<std::string>& kChangeSources() {
  static const std::vector<std::string> v = {"request", "issue", "feature",
                                             "stage", "team"};
  return v;
}

const std::vector<std::pair<std::string, std::string>>& kChangeLinkFields() {
  static const std::vector<std::pair<std::string, std::string>> v = {
      {"FPE-", "features"},      {"FRE-", "requirements"},
      {"TERQ-", "requirements"}, {"SECRQ-", "requirements"},
      {"ORRQ-", "requirements"}, {"STAGE-", "stages"}};
  return v;
}

const std::vector<std::string>& kRemovableItemStatuses() {
  static const std::vector<std::string> v = {"proposed", "taken"};
  return v;
}

SpecChangeSetOp SpecChangeSetOp::fromJson(const JsonRef& json) {
  auto s = [&json](const std::string& k) -> SpecOptStr {
    JsonRef v = jsonGet(json, k);
    if (v == nullptr || v->type == JsonType::Null)
      return std::nullopt;
    return dartText(v);
  };
  SpecChangeSetOp o;
  o.op = s("op").value_or("");
  o.item = s("item");
  o.todo = s("todo");
  o.category = s("category");
  o.title = s("title");
  o.source = s("source");
  JsonRef links = jsonGet(json, "links");
  if (links != nullptr && links->type == JsonType::Array) {
    for (const JsonPtr& l : links->array)
      o.links.push_back(l->type == JsonType::Null ? "null" : dartText(l));
  } else {
    o.links = splitReleaseList(s("links"));
  }
  o.status = s("status");
  o.reason = s("reason");
  o.to = s("to");
  return o;
}

std::string SpecChangeSetOp::toJson() const {
  std::string out = "{\"op\":" + jsonEncodeStr(op);
  auto put = [&out](const char* k, const SpecOptStr& v) {
    if (v)
      out += std::string(",\"") + k + "\":" + jsonEncodeStr(*v);
  };
  put("item", item);
  put("todo", todo);
  put("category", category);
  put("title", title);
  put("source", source);
  if (!links.empty())
    out += ",\"links\":" + jl(links);
  put("status", status);
  put("reason", reason);
  put("to", to);
  return out + "}";
}

std::string SpecChangeSetOpResult::toJson() const {
  return "{\"index\":" + std::to_string(index) +
         ",\"op\":" + jsonEncodeStr(op) + ",\"item\":" + js(item) +
         ",\"status\":" + js(status) + ",\"confirm\":" + jl(confirm) +
         ",\"refused\":" +
         (refused ? std::string("{\"code\":") +
                        jsonEncodeStr(specChangeSetRefusalCodeName(*refused)) +
                        ",\"message\":" + js(message) + "}"
                  : std::string("null")) +
         "}";
}

std::string SpecChangeSetResult::toJson() const {
  std::string o = "[";
  for (std::size_t i = 0; i < ops.size(); i++)
    o += (i == 0 ? "" : ",") + ops[i].toJson();
  o += "]";
  return std::string("{\"applied\":") + (applied() ? "true" : "false") +
         ",\"featureCheck\":" + jsonEncodeStr(featureCheck) + ",\"ops\":" + o +
         "}";
}

SpecChangeSetResult applyChangeSetOps(const SpecModel& model,
                                      const SpecDocument& prm,
                                      const std::vector<SpecChangeSetOp>& ops,
                                      const SpecDocument* blueprint) {
  using Code = SpecChangeSetRefusalCode;
  SpecDocument work = prm;

  auto read = [&]() -> SpecRelease {
    std::optional<SpecRelease> r;
    try {
      std::vector<SpecNamedDocument> docs;
      docs.emplace_back("prm.tomspecs.yaml", work);
      if (blueprint != nullptr)
        docs.emplace_back("sbp.tomspecs.yaml", *blueprint);
      r = SpecRelease::read(SpecDocumentSet(model, std::move(docs)));
    } catch (const SpecDocumentSetError& e) {
      throw SpecChangeSetError(
          std::string("the documents do not form a set: ") + e.what());
    }
    if (!r)
      throw SpecChangeSetError("the release document holds no release (PRM)");
    return std::move(*r);
  };

  std::map<std::string, std::vector<std::string>> declared;
  if (blueprint != nullptr)
    declared = releaseRegistryIds(model, {blueprint});

  // A document without a release is refused whole, operations or not.
  read();
  SpecChangeSetResult result;
  bool refused = false;
  for (std::size_t n = 0; n < ops.size(); n++) {
    const SpecChangeSetOp& o = ops[n];
    const int index = static_cast<int>(n);
    try {
      const SpecRelease release = read();
      const SpecReleasePart& rel = release.release;
      if (rel.status == SpecOptStr("released") ||
          rel.status == SpecOptStr("withdrawn"))
        throw Refuse{Code::ReleaseClosed,
                     "the release " + rel.version.value_or("") + " is " +
                         *rel.status + ": its change set is closed",
                     {}};
      if (rel.kind == SpecOptStr("initial"))
        throw Refuse{Code::InitialDevelopment,
                     "the initial development has no change set",
                     {}};
      auto item = [&]() -> const SpecChangeItem& {
        if (!o.item || o.item->empty())
          throw Refuse{Code::InvalidOp, o.op + " names no item", {}};
        for (const SpecChangeItem& i : release.changeItems) {
          if (i.id == *o.item)
            return i;
        }
        throw Refuse{Code::UnknownItem,
                     "no item of the change set is " + *o.item, *o.item};
      };
      const std::string noStatus = "without a status";
      if (o.op == "add") {
        result.ops.push_back(
            add(o, index, release, work, declared, blueprint != nullptr));
      } else if (o.op == "take") {
        const SpecChangeItem& i = item();
        if (i.status != SpecOptStr("proposed"))
          throw Refuse{Code::WrongStatus,
                       i.id + " is " + i.status.value_or(noStatus) +
                           "; only a proposed item is taken",
                       i.id};
        work.setFormField(i.formPath(), "status", "taken");
        SpecChangeSetOpResult r;
        r.index = index;
        r.op = o.op;
        r.item = i.id;
        r.status = "taken";
        r.confirm = confirmOf(rel.kind, i.category);
        result.ops.push_back(r);
      } else if (o.op == "remove") {
        const SpecChangeItem& i = item();
        if (!contains(kRemovableItemStatuses(), i.status))
          throw Refuse{Code::WrongStatus,
                       i.id + " is " + i.status.value_or(noStatus) +
                           "; only a proposed or taken item is removed (drop "
                           "or move it instead)",
                       i.id};
        work.removeListItem(i.path);
        SpecChangeSetOpResult r;
        r.index = index;
        r.op = o.op;
        r.item = i.id;
        r.status = "removed";
        result.ops.push_back(r);
      } else if (o.op == "drop" || o.op == "move") {
        const SpecChangeItem& i = item();
        const std::string reason = trim(o.reason.value_or(""));
        if (reason.empty())
          throw Refuse{Code::InvalidOp,
                       o.op + " of " + i.id + " gives no reason", i.id};
        const std::string to = trim(o.to.value_or(""));
        if (o.op == "move" && !isReleaseVersion(to))
          throw Refuse{
              Code::InvalidOp,
              "move of " + i.id + " names no release version to move to (" +
                  (to.empty() ? std::string("none") : "\"" + to + "\"") + ")",
              i.id};
        if (!contains(kChangedItemStatuses, i.status))
          throw Refuse{Code::WrongStatus,
                       i.id + " is " + i.status.value_or(noStatus) +
                           "; only an item from specified on is " +
                           (o.op == "drop" ? "dropped" : "moved") +
                           (contains(kRemovableItemStatuses(), i.status)
                                ? " (remove it instead)"
                                : ""),
                       i.id};
        const std::string status = o.op == "drop" ? "dropped" : "moved";
        work.setFormField(i.formPath(), "status", status);
        work.setFormField(i.formPath(), "statusReason",
                          o.op == "move" ? "to " + to + ": " + reason : reason);
        SpecChangeSetOpResult r;
        r.index = index;
        r.op = o.op;
        r.item = i.id;
        r.status = status;
        result.ops.push_back(r);
      } else {
        throw Refuse{Code::InvalidOp,
                     "\"" + o.op +
                         "\" is no operation (add, take, remove, drop, move)",
                     o.item};
      }
    } catch (const Refuse& r) {
      refused = true;
      SpecChangeSetOpResult x;
      x.index = index;
      x.op = o.op;
      x.item = r.item ? r.item : o.item;
      x.refused = r.code;
      x.message = r.message;
      result.ops.push_back(x);
    }
  }
  if (!refused)
    result.prm = std::move(work);
  result.featureCheck = blueprint == nullptr ? "notRun" : "run";
  return result;
}

} // namespace som
