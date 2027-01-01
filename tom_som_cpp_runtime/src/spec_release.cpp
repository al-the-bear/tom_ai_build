/* spec_release — see include/spec_release.hpp: the release document reader. */
#include "spec_release.hpp"

#include <cmath>

#include "spec_change_items.hpp"
#include "spec_document_yaml.hpp"
#include "spec_embedded.hpp"
#include "spec_meta.hpp"
#include "spec_meta_bridge.hpp"
#include "spec_section_id.hpp"

namespace som {

namespace {

std::string js(const SpecOptStr& v) { return v ? jsonEncodeStr(*v) : "null"; }

std::string jb(const std::optional<bool>& v) {
  return v ? (*v ? "true" : "false") : "null";
}

std::string jl(const std::vector<std::string>& v) {
  std::string out = "[";
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ",") + jsonEncodeStr(v[i]);
  return out + "]";
}

template <class T> std::string jo(const std::vector<T>& v) {
  std::string out = "[";
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ",") + v[i].toJson();
  return out + "]";
}

std::string trimSpaces(const std::string& s) {
  std::size_t a = 0, b = s.size();
  while (a < b && (s[a] == ' ' || s[a] == '\t' || s[a] == '\n' ||
                   s[a] == '\r' || s[a] == '\f' || s[a] == '\v'))
    a++;
  while (b > a && (s[b - 1] == ' ' || s[b - 1] == '\t' || s[b - 1] == '\n' ||
                   s[b - 1] == '\r' || s[b - 1] == '\f' || s[b - 1] == '\v'))
    b--;
  return s.substr(a, b - a);
}

} // namespace

/* ---- JSON forms ----------------------------------------------------------- */

std::string SpecTakenInRelease::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"version\":" + js(version) + ",\"date\":" + js(date) + "}";
}

std::string SpecReplayedRelease::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"version\":" + js(version) + "}";
}

std::string SpecOwedReplay::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"version\":" + js(version) + ",\"date\":" + js(date) + "}";
}

std::string SpecReleasePart::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"product\":" + js(product) +
         ",\"version\":" + js(version) + ",\"kind\":" + js(kind) +
         ",\"line\":" + js(line) + ",\"releasePath\":" + js(releasePath) +
         ",\"status\":" + js(status) + ",\"base\":" + js(base) +
         ",\"plannedStart\":" + js(plannedStart) +
         ",\"actualStart\":" + js(actualStart) +
         ",\"plannedRelease\":" + js(plannedRelease) +
         ",\"actualRelease\":" + js(actualRelease) + ",\"tag\":" + js(tag) +
         ",\"nextReview\":" + js(nextReview) + ",\"takenIn\":" + jo(takenIn) +
         ",\"replays\":" + jo(replays) + ",\"owedReplays\":" + jo(owedReplays) +
         "}";
}

std::string SpecEvidenceRun::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"side\":" + js(side) + ",\"commit\":" + js(commit) +
         ",\"date\":" + js(date) + ",\"result\":" + js(result) +
         ",\"record\":" + js(record) + "}";
}

std::string SpecGapClosure::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"place\":" + js(place) + ",\"closedBy\":" + js(closedBy) + "}";
}

std::string SpecDefectDetail::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"rootCause\":" +
         js(rootCause) + ",\"clarifications\":" + jl(clarifications) +
         ",\"regressionTests\":" + jl(regressionTests) +
         ",\"escapeNote\":" + js(escapeNote) + ",\"evidence\":" + jo(evidence) +
         ",\"sameGapElsewhere\":" + jo(sameGapElsewhere) + "}";
}

std::string SpecChangeItem::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"title\":" + js(title) + ",\"category\":" + js(category) +
         ",\"todo\":" + js(todo) + ",\"source\":" + js(source) +
         ",\"features\":" + jl(features) +
         ",\"requirements\":" + jl(requirements) + ",\"stages\":" + jl(stages) +
         ",\"status\":" + js(status) + ",\"statusReason\":" + js(statusReason) +
         ",\"replaces\":" + js(replaces) +
         ",\"intendedEffect\":" + js(intendedEffect) +
         ",\"exclusions\":" + js(exclusions) +
         ",\"userVisibleOutcome\":" + js(userVisibleOutcome) +
         ",\"defect\":" + (defect ? defect->toJson() : std::string("null")) +
         "}";
}

std::string SpecProvider::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"name\":" + js(name) + ",\"kind\":" + js(kind) +
         ",\"quest\":" + js(quest) + ",\"repository\":" + js(repository) +
         ",\"forkOrOrganisation\":" + js(forkOrOrganisation) +
         ",\"specRoot\":" + js(specRoot) + ",\"flow\":" + js(flow) + "}";
}

std::string SpecGeneratedTodo::toJson() const {
  return "{\"todo\":" + js(todo) + ",\"flow\":" + js(flow) +
         ",\"flowStatus\":" + js(flowStatus) + ",\"status\":" + js(status) +
         "}";
}

SpecOptStr SpecDependencyChange::neededByProduct() const {
  if (!neededByRelease)
    return std::nullopt;
  const std::size_t at = neededByRelease->find('@');
  if (at == std::string::npos)
    return std::nullopt;
  return neededByRelease->substr(0, at);
}

SpecOptStr SpecDependencyChange::neededByVersion() const {
  if (!neededByRelease)
    return std::nullopt;
  const std::size_t at = neededByRelease->find('@');
  return at == std::string::npos ? *neededByRelease
                                 : neededByRelease->substr(at + 1);
}

bool SpecDependencyChange::neededByOtherRelease(const SpecOptStr& version) const {
  const SpecOptStr v = neededByVersion();
  return v && !v->empty() && (!version || *v != *version);
}

std::string SpecDependencyChange::toJson() const {
  return "{\"id\":" + jsonEncodeStr(id) + ",\"title\":" + js(title) +
         ",\"status\":" + js(status) + ",\"due\":" + js(due) +
         ",\"provider\":" + js(provider) + ",\"form\":" + js(form) +
         ",\"interface\":" + js(interfacePath) +
         ",\"neededBy\":{\"changeItems\":" + jl(neededByChangeItems) +
         ",\"features\":" + jl(neededByFeatures) +
         ",\"stages\":" + jl(neededByStages) +
         ",\"byContract\":" + js(byContract) +
         ",\"byImplementation\":" + js(byImplementation) +
         ",\"release\":" + js(neededByRelease) + "},\"state\":" + js(state) +
         ",\"plannedAvailability\":" + js(plannedAvailability) +
         ",\"providerRelease\":" + js(providerRelease) +
         ",\"providerReleaseStatus\":" + js(providerReleaseStatus) +
         ",\"changeItems\":" + jl(changeItems) +
         ",\"generated\":" + jo(generated) + "}";
}

std::string SpecSyncPoint::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"partnerProduct\":" + js(partnerProduct) +
         ",\"partnerRelease\":" + js(partnerRelease) +
         ",\"position\":" + js(position) + ",\"state\":" + js(state) +
         ",\"agreedDate\":" + js(agreedDate) + ",\"decision\":" + js(decision) +
         ",\"sharedSections\":" + jl(sharedSections) + "}";
}

std::vector<std::pair<std::string, std::optional<bool>>>
SpecDeliveredItem::conditions() const {
  return {{"released", released},
          {"acceptancePassed", acceptancePassed},
          {"dependenciesInProduction", dependenciesInProduction},
          {"enabledForUsers", enabledForUsers},
          {"documentationUpdated", documentationUpdated}};
}

std::string SpecDeliveredItem::toJson() const {
  std::string out = "{\"path\":" + jsonEncodeStr(path) +
                    ",\"id\":" + jsonEncodeStr(id) +
                    ",\"changeItem\":" + js(changeItem) +
                    ",\"delivered\":" + jb(delivered);
  for (const auto& c : conditions())
    out += ",\"" + c.first + "\":" + jb(c.second);
  return out + "}";
}

std::string SpecSwitchedOffFeature::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"feature\":" + js(feature) + ",\"dependency\":" + js(dependency) +
         "}";
}

std::string SpecFeatureStatus::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"feature\":" + js(feature) + ",\"status\":" + js(status) + "}";
}

std::string SpecDeliveryRecord::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) +
         ",\"present\":" + (present ? "true" : "false") +
         ",\"stagesDelivered\":" + jl(stagesDelivered) +
         ",\"changeReport\":" + js(changeReport) + ",\"items\":" + jo(items) +
         ",\"switchedOff\":" + jo(switchedOff) +
         ",\"featureStatus\":" + jo(featureStatus) + "}";
}

std::optional<SpecChangeItemRef>
SpecChangeItemRef::parse(const std::string& text) {
  std::optional<SpecChangeItemName> n = parseChangeItem(text);
  if (!n)
    return std::nullopt;
  SpecChangeItemRef r;
  if (!n->version.empty())
    r.version = n->version;
  r.id = n->id;
  return r;
}

std::vector<std::string> splitReleaseList(const SpecOptStr& value) {
  std::vector<std::string> out;
  const std::string v = value.value_or("");
  std::size_t from = 0;
  for (;;) {
    std::size_t comma = v.find(',', from);
    const std::string t = trimSpaces(
        v.substr(from, comma == std::string::npos ? std::string::npos
                                                  : comma - from));
    if (!t.empty())
      out.push_back(t);
    if (comma == std::string::npos)
      return out;
    from = comma + 1;
  }
}

/* ---- the release ---------------------------------------------------------- */

const SpecDocument* SpecRelease::blueprint() const {
  return blueprintName ? set->get(*blueprintName) : nullptr;
}

const SpecChangeItem* SpecRelease::item(const std::string& id) const {
  for (const SpecChangeItem& i : changeItems) {
    if (i.id == id)
      return &i;
  }
  return nullptr;
}

std::string SpecRelease::label() const {
  return release.product.value_or("?") + "@" + release.version.value_or("?");
}

std::string SpecRelease::toJson() const {
  return "{\"prm\":" + jsonEncodeStr(prmName) +
         ",\"blueprint\":" + js(blueprintName) +
         ",\"release\":" + release.toJson() +
         ",\"changeSet\":" + jsonEncodeStr(changeSetPath) +
         ",\"changeItems\":" + jo(changeItems) +
         ",\"providers\":" + jo(providers) +
         ",\"dependencyChanges\":" + jo(dependencyChanges) +
         ",\"dependencyChangesError\":" + js(dependencyChangesError) +
         ",\"syncPoints\":" + jo(syncPoints) + ",\"impactSet\":" + js(impactSet) +
         ",\"deliveryRecord\":" + deliveryRecord.toJson() + "}";
}

namespace {

std::string join(const std::string& path, const SomMetaNode* node) {
  return node == nullptr ? path : path + "/" + node->segment();
}

std::optional<bool> boolOf(const SpecOptStr& v) {
  if (v && *v == "true")
    return true;
  if (v && *v == "false")
    return false;
  return std::nullopt;
}

/* A scalar of the parsed YAML as text: a string as it is, a whole number
 * without a fraction, `true` / `false` (Dart's `_scalarText`). */
SpecOptStr str(const JsonRef& v) {
  if (v == nullptr || v->type == JsonType::Null ||
      v->type == JsonType::Array || v->type == JsonType::Object)
    return std::nullopt;
  switch (v->type) {
  case JsonType::Str:
    return v->str;
  case JsonType::Bool:
    return std::string(v->boolean ? "true" : "false");
  case JsonType::Int:
    return std::to_string(v->integer);
  case JsonType::Float: {
    const double x = v->real;
    if (std::isnan(x))
      return std::string("NaN");
    if (std::isinf(x))
      return std::string(x > 0 ? "Infinity" : "-Infinity");
    if (x == std::rint(x) && std::fabs(x) < 1e18) {
      return std::to_string(static_cast<long long>(x));
    }
    return specYamlFormatYamlFloat(x);
  }
  default:
    return std::nullopt;
  }
}

JsonRef get(const JsonRef& m, const std::string& key) {
  if (m == nullptr || m->type != JsonType::Object)
    return nullptr;
  for (const auto& kv : m->object) {
    if (kv.first == key)
      return kv.second;
  }
  return nullptr;
}

std::vector<std::string> strs(const JsonRef& v) {
  std::vector<std::string> out;
  if (v != nullptr && v->type == JsonType::Array) {
    for (const auto& x : v->array) {
      if (SpecOptStr s = str(x))
        out.push_back(*s);
    }
  }
  return out;
}

SpecDependencyChange dependencyChange(const std::string& path,
                                      const JsonRef& entry) {
  JsonRef spec = get(entry, "spec");
  JsonRef neededBy = get(spec, "neededBy");
  SpecDependencyChange d;
  d.path = path;
  d.id = str(get(entry, "id")).value_or("");
  d.title = str(get(entry, "title"));
  d.status = str(get(entry, "status"));
  d.due = str(get(entry, "due"));
  d.provider = str(get(spec, "provider"));
  d.form = str(get(spec, "form"));
  d.interfacePath = str(get(spec, "interface"));
  d.neededByChangeItems = strs(get(neededBy, "changeItems"));
  d.neededByFeatures = strs(get(neededBy, "features"));
  d.neededByStages = strs(get(neededBy, "stages"));
  d.byContract = str(get(neededBy, "byContract"));
  d.byImplementation = str(get(neededBy, "byImplementation"));
  d.neededByRelease = str(get(neededBy, "release"));
  d.state = str(get(spec, "state"));
  d.plannedAvailability = str(get(spec, "plannedAvailability"));
  d.providerRelease = str(get(spec, "providerRelease"));
  d.providerReleaseStatus = str(get(spec, "providerReleaseStatus"));
  d.changeItems = strs(get(spec, "changeItems"));
  JsonRef generated = get(spec, "generated");
  if (generated != nullptr && generated->type == JsonType::Array) {
    for (const auto& g : generated->array) {
      if (g == nullptr || g->type != JsonType::Object)
        continue;
      d.generated.push_back({str(get(g, "todo")), str(get(g, "flow")),
                             str(get(g, "flowStatus")),
                             str(get(g, "status"))});
    }
  }
  d.entry = entry;
  return d;
}

/* An item of a list: its path, its effective section id, its form's values. */
struct Item {
  std::string path;
  std::string id;
  std::map<std::string, std::string> form;

  SpecOptStr f(const std::string& key) const {
    auto it = form.find(key);
    if (it == form.end())
      return std::nullopt;
    return it->second;
  }
};

class Reader {
public:
  Reader(const SpecDocument& doc, const SomMetaTree& tree)
      : doc_(doc), tree_(tree) {}

  /* The values of the class-level form of the section `node` at `path`. */
  std::map<std::string, std::string> form(const std::string& path,
                                          const SomMetaNode* node) const {
    const SomMetaNode* f =
        node == nullptr ? nullptr : node->childByMember("content");
    const std::string formPath =
        path + "/" + (f == nullptr ? std::string("content") : f->segment());
    std::map<std::string, std::string> out;
    for (const std::string& name : doc_.formFieldNames(formPath))
      out[name] = doc_.formField(formPath, name);
    return out;
  }

  /* The items of the list member `member` of `owner` at `ownerPath`. */
  std::vector<Item> items(const std::string& ownerPath,
                          const SomMetaNode* owner,
                          const std::string& member) const {
    std::vector<Item> out;
    const SomMetaNode* list =
        owner == nullptr ? nullptr : owner->childByMember(member);
    if (list == nullptr)
      return out;
    const std::string listPath = join(ownerPath, list);
    std::string pattern = list->sectionIdPattern;
    if (pattern.empty() && list->elementNode != nullptr)
      pattern = list->elementNode->sectionIdPattern;
    const std::string stem =
        !list->memberName.empty() ? list->memberName : list->segment();
    const std::vector<std::string> listItems = doc_.listItems(listPath);
    for (std::size_t i = 0; i < listItems.size(); i++) {
      const std::string& item = listItems[i];
      out.push_back({item,
                     effectiveListItemSectionId(doc_.itemSectionIdOpt(item),
                                                pattern,
                                                static_cast<long long>(i) + 1,
                                                stem),
                     form(item, list->elementNode.get())});
    }
    return out;
  }

  SpecOptStr opt(const std::string* v) const {
    if (v == nullptr)
      return std::nullopt;
    return *v;
  }

  void read(SpecRelease& out) const {
    const SomMetaNode* root = tree_.root();
    const std::string rootPath = root->segment();

    const SomMetaNode* rel = root->childByMember("release");
    const std::string relPath = join(rootPath, rel);
    Item relForm{relPath, "", form(relPath, rel)};
    SpecReleasePart& part = out.release;
    part.path = relPath + "/content";
    part.product = relForm.f("product");
    part.version = relForm.f("version");
    part.kind = relForm.f("kind");
    part.line = relForm.f("line");
    part.releasePath = relForm.f("path");
    part.status = relForm.f("status");
    part.base = relForm.f("base");
    part.plannedStart = relForm.f("plannedStart");
    part.actualStart = relForm.f("actualStart");
    part.plannedRelease = relForm.f("plannedRelease");
    part.actualRelease = relForm.f("actualRelease");
    part.tag = relForm.f("tag");
    part.nextReview = relForm.f("nextReview");
    for (const Item& i : items(relPath, rel, "takenIn"))
      part.takenIn.push_back({i.path, i.id, i.f("version"), i.f("date")});
    for (const Item& i : items(relPath, rel, "replays"))
      part.replays.push_back({i.path, i.id, i.f("version")});
    for (const Item& i : items(relPath, rel, "owedReplays"))
      part.owedReplays.push_back({i.path, i.id, i.f("version"), i.f("date")});

    const SomMetaNode* changeSet = root->childByMember("changeSet");
    for (const Item& v : items(rootPath, root, "changeSet")) {
      const SomMetaNode* element =
          changeSet == nullptr ? nullptr : changeSet->elementNode.get();
      const SomMetaNode* defectNode =
          element == nullptr ? nullptr : element->childByMember("defectDetail");
      const std::string defectPath = join(v.path, defectNode);
      SpecChangeItem ci;
      if (defectNode != nullptr && doc_.hasValuesUnder(defectPath)) {
        Item df{defectPath, "", form(defectPath, defectNode)};
        SpecDefectDetail d;
        d.path = defectPath;
        d.rootCause = df.f("rootCause");
        d.escapeNote = df.f("escapeNote");
        d.clarifications = splitReleaseList(df.f("clarifications"));
        d.regressionTests = splitReleaseList(df.f("regressionTests"));
        for (const Item& e : items(defectPath, defectNode, "evidence"))
          d.evidence.push_back({e.path, e.id, e.f("side"), e.f("commit"),
                                e.f("date"), e.f("result"), e.f("path")});
        for (const Item& g : items(defectPath, defectNode, "sameGapElsewhere"))
          d.sameGapElsewhere.push_back(
              {g.path, g.id, g.f("place"), g.f("closedBy")});
        ci.defect = std::move(d);
      }
      ci.path = v.path;
      ci.id = v.id;
      ci.title = opt(doc_.headlineOpt(v.path));
      ci.category = v.f("category");
      ci.todo = v.f("todo");
      ci.source = v.f("source");
      ci.status = v.f("status");
      ci.statusReason = v.f("statusReason");
      ci.replaces = v.f("replaces");
      ci.features = splitReleaseList(v.f("features"));
      ci.requirements = splitReleaseList(v.f("requirements"));
      ci.stages = splitReleaseList(v.f("stages"));
      ci.intendedEffect = v.f("intendedEffect");
      ci.exclusions = v.f("exclusions");
      ci.userVisibleOutcome = v.f("userVisibleOutcome");
      out.changeItems.push_back(std::move(ci));
    }
    out.changeSetPath = join(rootPath, changeSet);

    for (const Item& v : items(rootPath, root, "providers")) {
      out.providers.push_back({v.path, v.id, opt(doc_.headlineOpt(v.path)),
                               v.f("kind"), v.f("quest"), v.f("repository"),
                               v.f("forkOrOrganisation"), v.f("specRoot"),
                               v.f("flow")});
    }

    const SomMetaNode* syncNode = root->childByMember("synchronizationPoints");
    for (const Item& v : items(rootPath, root, "synchronizationPoints")) {
      const SomMetaNode* shared =
          syncNode == nullptr || syncNode->elementNode == nullptr
              ? nullptr
              : syncNode->elementNode->childByMember("sharedSections");
      SpecSyncPoint s;
      s.path = v.path;
      s.id = v.id;
      s.partnerProduct = v.f("partnerProduct");
      s.partnerRelease = v.f("partnerRelease");
      s.position = v.f("position");
      s.state = v.f("state");
      s.agreedDate = v.f("agreedDate");
      s.decision = v.f("decision");
      if (shared != nullptr) {
        s.sharedSectionsPath = join(v.path, shared);
        s.sharedSections = splitReleaseList(
            opt(doc_.formFieldOpt(*s.sharedSectionsPath, "refs")));
      }
      out.syncPoints.push_back(std::move(s));
    }

    const SomMetaNode* depNode = root->childByMember("dependencyChanges");
    out.dependencyChangesPath = join(rootPath, depNode) + "/content";
    try {
      JsonRef value = specEmbedded(doc_, out.dependencyChangesPath);
      if (value != nullptr && value->type == JsonType::Array) {
        for (const auto& e : value->array) {
          if (e != nullptr && e->type == JsonType::Object)
            out.dependencyChanges.push_back(
                dependencyChange(out.dependencyChangesPath, e));
        }
      }
    } catch (const SpecEmbeddedException& e) {
      out.dependencyChangesError = e.code;
    }

    const SomMetaNode* impactNode = root->childByMember("impactSet");
    out.impactSetPath = join(rootPath, impactNode) + "/content";
    out.impactSet = opt(doc_.formFieldOpt(out.impactSetPath, "path"));

    const SomMetaNode* dlrNode = root->childByMember("deliveryRecord");
    const std::string dlrPath = join(rootPath, dlrNode);
    Item dlrForm{dlrPath, "", form(dlrPath, dlrNode)};
    SpecDeliveryRecord& dlr = out.deliveryRecord;
    dlr.path = dlrPath;
    dlr.present = doc_.hasValuesUnder(dlrPath);
    dlr.stagesDelivered = splitReleaseList(dlrForm.f("stagesDelivered"));
    dlr.changeReport = dlrForm.f("changeReport");
    for (const Item& v : items(dlrPath, dlrNode, "items")) {
      dlr.items.push_back({v.path, v.id, v.f("changeItem"),
                           boolOf(v.f("delivered")), boolOf(v.f("released")),
                           boolOf(v.f("acceptancePassed")),
                           boolOf(v.f("dependenciesInProduction")),
                           boolOf(v.f("enabledForUsers")),
                           boolOf(v.f("documentationUpdated"))});
    }
    for (const Item& v : items(dlrPath, dlrNode, "switchedOff"))
      dlr.switchedOff.push_back(
          {v.path, v.id, v.f("feature"), v.f("dependency")});
    for (const Item& v : items(dlrPath, dlrNode, "featureStatus"))
      dlr.featureStatus.push_back({v.path, v.id, v.f("feature"), v.f("status")});
  }

private:
  const SpecDocument& doc_;
  const SomMetaTree& tree_;
};

} // namespace

std::optional<SpecRelease> SpecRelease::read(const SpecDocumentSet& set) {
  std::optional<std::string> prmName = set.nameOf(kPrmRootSectionId);
  if (!prmName)
    return std::nullopt;
  SpecRelease out;
  out.set = std::make_shared<const SpecDocumentSet>(set);
  out.prmName = *prmName;
  out.blueprintName = set.nameOf(kBlueprintRootSectionId);
  const std::string rootType = set.rootOf(*prmName);
  std::unique_ptr<SomMetaTree> tree = somBuildMetaTree(set.model(), rootType, nullptr);
  Reader(*out.set->get(*prmName), *tree).read(out);
  return out;
}

} // namespace som
