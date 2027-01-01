/* spec_release_checks — see include/spec_release.hpp: the checks of a
 * release's `PRM` together with its set (`tom_specs_model_rules.md` §2.7, the
 * seven checks; `tom_specs_release_cycles.md` §RCY-PRM-CHK). */
#include "spec_release.hpp"

#include <algorithm>
#include <regex>
#include <set>

#include "spec_change_items.hpp"
#include "spec_reflection.hpp"
#include "spec_section_id.hpp"

namespace som {

namespace {

const std::vector<std::string>& changedItemStatuses() {
  static const std::vector<std::string> v = {"specified", "realized",
                                             "delivered"};
  return v;
}
const std::vector<std::string>& leftItemStatuses() {
  static const std::vector<std::string> v = {"dropped", "moved"};
  return v;
}
const std::vector<std::string>& codeOnlyRootCauses() {
  static const std::vector<std::string> v = {"f1TestNotDerived",
                                             "f2TestWrong"};
  return v;
}
const std::vector<std::string> kFeatureRegistry = {"FPE"};
const std::vector<std::string> kRequirementRegistries = {"FRE", "TERQ",
                                                         "SECRQ", "ORRQ"};
const std::vector<std::string> kStageRegistry = {"STAGE"};
const std::vector<std::string> kSharedSectionRegistry = {"SHSEC"};

bool contains(const std::vector<std::string>& v, const SpecOptStr& s) {
  return s && std::find(v.begin(), v.end(), *s) != v.end();
}

bool isEmpty(const SpecOptStr& s) { return !s || s->empty(); }

std::string joinComma(const std::vector<std::string>& v) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ", ") + v[i];
  return out;
}

std::string trimSpaces(const std::string& s) {
  std::size_t a = 0, b = s.size();
  while (a < b && (s[a] == ' ' || s[a] == '\t' || s[a] == '\n' || s[a] == '\r'))
    a++;
  while (b > a &&
         (s[b - 1] == ' ' || s[b - 1] == '\t' || s[b - 1] == '\n' ||
          s[b - 1] == '\r'))
    b--;
  return s.substr(a, b - a);
}

/* The `YYYY-MM-DD` an ISO 8601 date or date-time starts with, or nullopt. */
SpecOptStr dateOf(const SpecOptStr& v) {
  static const std::regex iso("^[0-9]{4}-[0-9]{2}-[0-9]{2}");
  if (!v)
    return std::nullopt;
  std::smatch m;
  if (!std::regex_search(*v, m, iso))
    return std::nullopt;
  return m.str();
}

} // namespace

const char* specReleaseFindingCodeName(SpecReleaseFindingCode code) {
  switch (code) {
  case SpecReleaseFindingCode::PrmReference:
    return "prmReference";
  case SpecReleaseFindingCode::PrmCategory:
    return "prmCategory";
  case SpecReleaseFindingCode::PrmBlockedFeature:
    return "prmBlockedFeature";
  case SpecReleaseFindingCode::PrmUnnamedChange:
    return "prmUnnamedChange";
  case SpecReleaseFindingCode::PrmUnchangedItem:
    return "prmUnchangedItem";
  case SpecReleaseFindingCode::PrmDefectDetail:
    return "prmDefectDetail";
  case SpecReleaseFindingCode::PrmClarificationOrigin:
    return "prmClarificationOrigin";
  case SpecReleaseFindingCode::PrmDelivery:
    return "prmDelivery";
  case SpecReleaseFindingCode::PrmVersion:
    return "prmVersion";
  case SpecReleaseFindingCode::PrmBase:
    return "prmBase";
  case SpecReleaseFindingCode::PrmLineInWork:
    return "prmLineInWork";
  }
  return "";
}

std::string SpecReleaseFinding::toJson() const {
  auto js = [](const SpecOptStr& v) {
    return v ? jsonEncodeStr(*v) : std::string("null");
  };
  return std::string("{\"code\":\"") + specReleaseFindingCodeName(code) +
         "\",\"severity\":\"" + severity() +
         "\",\"document\":" + jsonEncodeStr(document) +
         ",\"path\":" + jsonEncodeStr(path) + ",\"field\":" + js(field) +
         ",\"concerns\":" + js(concerns) +
         ",\"message\":" + jsonEncodeStr(message) + "}";
}

const std::vector<std::string>& specReleaseKinds() {
  static const std::vector<std::string> v = {"initial", "emergency", "patch",
                                             "minor", "major"};
  return v;
}

const std::vector<std::string>& specChangeCategories() {
  static const std::vector<std::string> v = {
      "aRequest", "bInternal", "cFeature", "dFix", "eCoreIdea", "fDefect"};
  return v;
}

const std::vector<
    std::pair<std::string, std::vector<std::pair<std::string, std::string>>>>&
kReleaseCategoryTable() {
  static const std::vector<
      std::pair<std::string, std::vector<std::pair<std::string, std::string>>>>
      t = {{"initial", {}},
           {"emergency", {{"dFix", "urgent"}, {"fDefect", "urgent"}}},
           {"patch",
            {{"aRequest", "fixSized"}, {"dFix", "yes"}, {"fDefect", "yes"}}},
           {"minor",
            {{"aRequest", "yes"},
             {"bInternal", "yes"},
             {"cFeature", "notBlocked"},
             {"dFix", "yes"},
             {"fDefect", "yes"}}},
           {"major",
            {{"aRequest", "yes"},
             {"bInternal", "yes"},
             {"cFeature", "yes"},
             {"dFix", "yes"},
             {"eCoreIdea", "yes"},
             {"fDefect", "yes"}}}};
  return t;
}

SpecOptStr releaseCategoryCondition(const std::string& kind,
                                    const std::string& category) {
  for (const auto& row : kReleaseCategoryTable()) {
    if (row.first != kind)
      continue;
    for (const auto& c : row.second) {
      if (c.first == category)
        return c.second;
    }
    return std::nullopt;
  }
  return std::nullopt;
}

std::string releaseCategoryTableJson() {
  std::string out = "{";
  bool first = true;
  for (const auto& row : kReleaseCategoryTable()) {
    out += (first ? "" : ",") + jsonEncodeStr(row.first) + ":{";
    first = false;
    for (std::size_t i = 0; i < row.second.size(); i++)
      out += (i == 0 ? "" : ",") + jsonEncodeStr(row.second[i].first) + ":" +
             jsonEncodeStr(row.second[i].second);
    out += "}";
  }
  return out + "}";
}

namespace {

bool hasKind(const std::string& kind) {
  for (const auto& row : kReleaseCategoryTable()) {
    if (row.first == kind)
      return true;
  }
  return false;
}

} // namespace

std::map<std::string, std::vector<std::string>>
releaseRegistryIds(const SpecModel& model,
                   const std::vector<const SpecDocument*>& documents) {
  SpecReflection refl(model);
  std::map<std::string, std::vector<std::string>> ids;
  for (const SpecDocument* d : documents) {
    std::vector<std::string> lists = d->listPaths();
    std::sort(lists.begin(), lists.end());
    for (const std::string& listPath : lists) {
      std::optional<SpecResolution> listRes = refl.resolve(listPath);
      const std::string pattern = !listRes || listRes->field == nullptr
                                      ? std::string()
                                      : listRes->field->sectionIdPattern;
      const std::string stem =
          listRes && listRes->field != nullptr
              ? listRes->field->name
              : listPath.substr(listPath.rfind('/') == std::string::npos
                                    ? 0
                                    : listPath.rfind('/') + 1);
      const std::vector<std::string> items = d->listItems(listPath);
      for (std::size_t i = 0; i < items.size(); i++) {
        std::optional<SpecResolution> r = refl.resolve(items[i]);
        const std::string sectionId = !r || r->targetClass == nullptr
                                          ? std::string()
                                          : r->targetClass->sectionId;
        if (sectionId.empty())
          continue;
        const std::string id = effectiveListItemSectionId(
            d->itemSectionIdOpt(items[i]), pattern,
            static_cast<long long>(i) + 1, stem);
        std::vector<std::string>& v = ids[sectionId];
        if (std::find(v.begin(), v.end(), id) == v.end())
          v.push_back(id);
      }
    }
  }
  return ids;
}

std::vector<SpecReleaseFinding> releaseChecks(const SpecDocumentSet& set,
                                              bool atGate) {
  std::optional<SpecRelease> release = SpecRelease::read(set);
  if (!release)
    return {};
  return releaseFindings(*release, atGate);
}

std::vector<SpecReleaseFinding>
sortReleaseFindings(std::vector<SpecReleaseFinding> findings) {
  // Compared by UTF-16 code units in the reference; for the ASCII paths,
  // fields and ids the findings carry, byte order is the same.
  std::stable_sort(findings.begin(), findings.end(),
                   [](const SpecReleaseFinding& a, const SpecReleaseFinding& b) {
                     if (a.code != b.code)
                       return static_cast<int>(a.code) <
                              static_cast<int>(b.code);
                     if (a.path != b.path)
                       return a.path < b.path;
                     const std::string af = a.field.value_or(""),
                                       bf = b.field.value_or("");
                     if (af != bf)
                       return af < bf;
                     const std::string ac = a.concerns.value_or(""),
                                       bc = b.concerns.value_or("");
                     if (ac != bc)
                       return ac < bc;
                     return a.message < b.message;
                   });
  return findings;
}

std::string releaseLineOf(const SpecReleasePart& release) {
  if (!isEmpty(release.line))
    return *release.line;
  const std::string version = release.version.value_or("");
  const std::size_t dot = version.find('.');
  return dot != std::string::npos && dot > 0 ? version.substr(0, dot) + ".x"
                                             : "";
}

bool dependencyChangeAvailable(const SpecDependencyChange& d,
                               const SpecOptStr& plannedRelease) {
  if (!d.generated.empty()) {
    bool all = true;
    for (const SpecGeneratedTodo& g : d.generated) {
      if (g.status != std::optional<std::string>("completed")) {
        all = false;
        break;
      }
    }
    if (all)
      return true;
  }
  const SpecOptStr due = dateOf(d.plannedAvailability ? d.plannedAvailability : d.due);
  const SpecOptStr planned = dateOf(plannedRelease);
  return due && planned && *due <= *planned;
}

std::vector<SpecReleaseFinding>
releaseLineFindings(const std::vector<SpecRelease>& releases) {
  std::vector<SpecReleaseFinding> out;
  std::map<std::string, const SpecRelease*> seen;
  std::map<std::string, const SpecRelease*> inWork;
  auto finding = [](SpecReleaseFindingCode code, const std::string& document,
                    const std::string& path, const std::string& message,
                    const std::string& field, const std::string& concerns) {
    SpecReleaseFinding f;
    f.code = code;
    f.document = document;
    f.path = path;
    f.message = message;
    f.field = field;
    f.concerns = concerns;
    return f;
  };
  for (const SpecRelease& r : releases) {
    const SpecReleasePart& rel = r.release;
    const std::string product = rel.product.value_or("");
    if (!isEmpty(rel.version)) {
      const std::string version = *rel.version;
      const std::string key = product + "@" + version;
      auto it = seen.find(key);
      if (it != seen.end()) {
        out.push_back(finding(SpecReleaseFindingCode::PrmVersion, r.prmName,
                              rel.path,
                              "version " + version + " of " + product +
                                  " is the version of " + it->second->prmName +
                                  " too",
                              "version", it->second->prmName));
      } else {
        seen[key] = &r;
      }
    }
    if (!isEmpty(rel.base) && rel.kind != std::optional<std::string>("initial")) {
      const std::string base = *rel.base;
      const SpecRelease* found = nullptr;
      for (const SpecRelease& o : releases) {
        if (o.release.product == rel.product && o.release.version == rel.base) {
          found = &o;
          break;
        }
      }
      if (found == nullptr) {
        out.push_back(finding(SpecReleaseFindingCode::PrmBase, r.prmName,
                              rel.path,
                              "the base " + base + " is no release of " + product,
                              "base", base));
      } else if (found->release.status != std::optional<std::string>("released")) {
        out.push_back(finding(
            SpecReleaseFindingCode::PrmBase, r.prmName, rel.path,
            "the base " + base + " is " +
                (found->release.status ? *found->release.status
                                       : std::string("without a status")) +
                ", not released",
            "base", found->prmName));
      }
    }
    if (rel.status == std::optional<std::string>("inWork") &&
        rel.kind != std::optional<std::string>("emergency")) {
      const std::string line = releaseLineOf(rel);
      const std::string key = product + "@" + line;
      auto it = inWork.find(key);
      if (it != inWork.end()) {
        out.push_back(finding(
            SpecReleaseFindingCode::PrmLineInWork, r.prmName, rel.path,
            "line " + line + " of " + product + " has " + it->second->prmName +
                " in work already; one release that is not an emergency is in "
                "work per line",
            "status", it->second->prmName));
      } else {
        inWork[key] = &r;
      }
    }
  }
  return out;
}

namespace {

/* One run of the checks of a release. */
class Checks {
public:
  Checks(const SpecRelease& r, bool atGate) : r_(r), atGate_(atGate) {}

  std::vector<SpecReleaseFinding> out;

  void add(SpecReleaseFindingCode code, const std::string& path,
           const std::string& message, const SpecOptStr& field = std::nullopt,
           const SpecOptStr& concerns = std::nullopt, bool info = false) {
    SpecReleaseFinding f;
    f.code = code;
    f.document = r_.prmName;
    f.path = path;
    f.message = message;
    f.info = info;
    f.field = field;
    f.concerns = concerns;
    out.push_back(std::move(f));
  }

  std::vector<const SpecChangeItem*> taken() const {
    std::vector<const SpecChangeItem*> v;
    for (const SpecChangeItem& i : r_.changeItems) {
      if (!contains(leftItemStatuses(), i.status))
        v.push_back(&i);
    }
    return v;
  }

  std::set<std::string> itemIds() const {
    std::set<std::string> ids;
    for (const SpecChangeItem& i : r_.changeItems)
      ids.insert(i.id);
    return ids;
  }

  std::vector<std::pair<std::string, const SpecDocument*>>
  specDocuments() const {
    std::vector<std::pair<std::string, const SpecDocument*>> v;
    for (const std::string& n : r_.set->names()) {
      if (n != r_.prmName)
        v.emplace_back(n, r_.set->get(n));
    }
    return v;
  }

  const std::map<std::string, std::vector<std::string>>& declared() {
    if (!declared_) {
      std::vector<const SpecDocument*> docs;
      for (const auto& e : specDocuments())
        docs.push_back(e.second);
      declared_ = releaseRegistryIds(r_.set->model(), docs);
    }
    return *declared_;
  }

  /* --- 1. References --- */

  void registry(bool blueprintChecked, const std::string& path,
                const std::string& field, const std::vector<std::string>& ids,
                const std::vector<std::string>& registries,
                const std::string& what) {
    if (!blueprintChecked)
      return;
    for (const std::string& id : ids) {
      bool found = false;
      for (const std::string& g : registries) {
        auto it = declared().find(g);
        if (it != declared().end() &&
            std::find(it->second.begin(), it->second.end(), id) !=
                it->second.end()) {
          found = true;
          break;
        }
      }
      if (found)
        continue;
      add(SpecReleaseFindingCode::PrmReference, path,
          what + " " + id + " is declared by no entry of " +
              joinComma(registries) + " in the set",
          field, id, false);
    }
  }

  void item(const std::set<std::string>& ids, const std::string& path,
            const std::string& field, const SpecOptStr& id,
            const std::string& what) {
    if (isEmpty(id) || ids.count(*id) != 0)
      return;
    add(SpecReleaseFindingCode::PrmReference, path,
        what + " " + *id + " is no item of the change set", field, id, false);
  }

  void provider(const std::set<std::string>& providerIds,
                const std::string& path, const std::string& field,
                const SpecOptStr& id) {
    if (isEmpty(id) || providerIds.count(*id) != 0)
      return;
    add(SpecReleaseFindingCode::PrmReference, path,
        "provider " + *id + " is no provider of the release", field, id, false);
  }

  void version(const std::string& path, const std::string& field,
               const SpecOptStr& version, const std::string& what) {
    if (isEmpty(version) || isReleaseVersion(*version))
      return;
    add(SpecReleaseFindingCode::PrmReference, path,
        what + " \"" + *version + "\" is no release version (major.minor.patch)",
        field, version, false);
  }

  void neededByRelease(const std::string& at, const SpecDependencyChange& d,
                       const SpecOptStr& product) {
    const std::string field = "spec.neededBy.release";
    const SpecOptStr named = d.neededByProduct();
    if (named && product && *named != *product) {
      add(SpecReleaseFindingCode::PrmReference, at,
          "the release " + *d.neededByRelease +
              " that needs the dependency change is one of " + *named +
              ", not of " + *product,
          field, d.neededByRelease, false);
    }
    version(at, field, d.neededByVersion(), "the release that needs it");
  }

  void interfaceRef(const std::string& at, const SpecOptStr& path) {
    if (isEmpty(path))
      return;
    const SpecDocumentSet& set = *r_.set;
    const std::string root = path->substr(0, path->find('/'));
    bool known = false;
    for (const SpecRoot& x : set.model().roots) {
      if (root == x.sectionId) {
        known = true;
        break;
      }
    }
    const std::optional<std::string> name =
        known ? set.nameOf(root) : std::nullopt;
    if (known && !name) {
      add(SpecReleaseFindingCode::PrmReference, at,
          "the interface " + *path + " is in a " + root +
              " document the set does not hold; it is not checked",
          std::string("spec.interface"), path, true);
      return;
    }
    if (known && set.get(*name)->hasValuesUnder(*path))
      return;
    add(SpecReleaseFindingCode::PrmReference, at,
        known ? "the interface " + *path + " holds nothing in " + *name
              : "the interface " + *path +
                    " names no document root of the model",
        std::string("spec.interface"), path, false);
  }

  void references() {
    const SpecReleasePart& rel = r_.release;
    if (rel.kind == std::optional<std::string>("initial")) {
      if (!isEmpty(rel.base)) {
        add(SpecReleaseFindingCode::PrmReference, rel.path,
            "the initial development has no base release, but names " +
                *rel.base,
            std::string("base"), rel.base, false);
      }
    } else if (isEmpty(rel.base)) {
      add(SpecReleaseFindingCode::PrmReference, rel.path,
          "a release that is not the initial development names its base "
          "release",
          std::string("base"), std::nullopt, false);
    } else {
      version(rel.path, "base", rel.base, "the base release");
    }
    for (const SpecTakenInRelease& t : rel.takenIn)
      version(t.path + "/content", "version", t.version, "a release taken in");
    for (const SpecReplayedRelease& p : rel.replays)
      version(p.path + "/content", "version", p.version, "a replayed release");

    const bool blueprintChecked = r_.blueprintName.has_value();
    if (!blueprintChecked) {
      add(SpecReleaseFindingCode::PrmReference,
          r_.changeSetPath.substr(0, r_.changeSetPath.find('/')),
          "the set holds no Solution Blueprint: the references into it "
          "(features, requirements, stages, shared sections) are not checked",
          std::nullopt, std::nullopt, true);
    }

    const std::set<std::string> ids = itemIds();
    std::set<std::string> replayed;
    for (const SpecReplayedRelease& p : rel.replays) {
      if (p.version)
        replayed.insert(*p.version);
    }
    for (const SpecChangeItem& i : r_.changeItems) {
      registry(blueprintChecked, i.formPath(), "features", i.features,
               kFeatureRegistry, "feature");
      registry(blueprintChecked, i.formPath(), "requirements", i.requirements,
               kRequirementRegistries, "requirement");
      registry(blueprintChecked, i.formPath(), "stages", i.stages,
               kStageRegistry, "stage");
      if (!isEmpty(i.replaces)) {
        const std::string replaces = *i.replaces;
        std::optional<SpecChangeItemRef> ref = SpecChangeItemRef::parse(replaces);
        if (!ref || !ref->qualified()) {
          add(SpecReleaseFindingCode::PrmReference, i.formPath(),
              "replaces \"" + replaces +
                  "\" is no item of a replayed release, "
                  "<version>:CHI-ITEM-<n>",
              std::string("replaces"), replaces, false);
        } else if (replayed.count(*ref->version) == 0) {
          add(SpecReleaseFindingCode::PrmReference, i.formPath(),
              "replaces " + replaces + ", but " + *ref->version +
                  " is no release this release replays",
              std::string("replaces"), replaces, false);
        }
      }
      if (i.defect) {
        for (const SpecGapClosure& g : i.defect->sameGapElsewhere)
          item(ids, g.path + "/content", "closedBy", g.closedBy,
               "the closing item");
      }
    }

    std::set<std::string> providerIds;
    for (const SpecProvider& p : r_.providers)
      providerIds.insert(p.id);

    for (const SpecSyncPoint& s : r_.syncPoints) {
      provider(providerIds, s.path + "/content", "partnerProduct",
               s.partnerProduct);
      if (s.sharedSectionsPath)
        registry(blueprintChecked, *s.sharedSectionsPath, "refs",
                 s.sharedSections, kSharedSectionRegistry, "shared section");
    }

    for (const SpecDependencyChange& d : r_.dependencyChanges) {
      const std::string at = d.address();
      provider(providerIds, at, "spec.provider", d.provider);
      interfaceRef(at, d.interfacePath);
      const bool later = d.neededByOtherRelease(rel.version);
      if (d.neededByRelease)
        neededByRelease(at, d, rel.product);
      // A later release's change items are that release's, not this one's.
      if (!later) {
        for (const std::string& id : d.neededByChangeItems)
          item(ids, at, "spec.neededBy.changeItems", id, "the change item");
      }
      registry(blueprintChecked, at, "spec.neededBy.features",
               d.neededByFeatures, kFeatureRegistry, "feature");
      registry(blueprintChecked, at, "spec.neededBy.stages", d.neededByStages,
               kStageRegistry, "stage");
      // As Dart interpolates it: a missing product or version reads `null`.
      const std::string own = rel.product.value_or("null") + "@" +
                              rel.version.value_or("null") + "#";
      for (const std::string& q : d.changeItems) {
        if (q.compare(0, own.size(), own) != 0)
          continue;
        item(ids, at, "spec.changeItems", q.substr(own.size()),
             "the change item");
      }
    }

    const SpecDeliveryRecord& dlr = r_.deliveryRecord;
    registry(blueprintChecked, dlr.formPath(), "stagesDelivered",
             dlr.stagesDelivered, kStageRegistry, "stage");
    for (const SpecDeliveredItem& e : dlr.items)
      item(ids, e.path + "/content", "changeItem", e.changeItem,
           "the change item");
    for (const SpecSwitchedOffFeature& s : dlr.switchedOff)
      registry(blueprintChecked, s.path + "/content", "feature",
               isEmpty(s.feature) ? std::vector<std::string>()
                                  : std::vector<std::string>{*s.feature},
               kFeatureRegistry, "feature");
    for (const SpecFeatureStatus& f : dlr.featureStatus)
      registry(blueprintChecked, f.path + "/content", "feature",
               isEmpty(f.feature) ? std::vector<std::string>()
                                  : std::vector<std::string>{*f.feature},
               kFeatureRegistry, "feature");
  }

  /* --- 2. Categories --- */

  void categories() {
    const SpecOptStr kind = r_.release.kind;
    if (!kind || !hasKind(*kind)) {
      add(SpecReleaseFindingCode::PrmCategory, r_.release.path,
          !kind ? "the release has no kind, so no category can be checked"
                : "the kind \"" + *kind + "\" is no release kind (" +
                      joinComma(specReleaseKinds()) + ")",
          std::string("kind"), kind, false);
      return;
    }
    for (const SpecChangeItem* i : taken()) {
      const SpecOptStr category = i->category;
      if (!category || !contains(specChangeCategories(), category)) {
        add(SpecReleaseFindingCode::PrmCategory, i->formPath(),
            !category ? i->id + " has no category"
                      : i->id + " has the category \"" + *category +
                            "\", which is none of " +
                            joinComma(specChangeCategories()),
            std::string("category"), category, false);
        continue;
      }
      const SpecOptStr condition = releaseCategoryCondition(*kind, *category);
      if (!condition) {
        add(SpecReleaseFindingCode::PrmCategory, i->formPath(),
            *kind == "initial"
                ? "the initial development has no change set; " + i->id +
                      " (" + *category + ") is not taken"
                : std::string(*kind == "emergency" ? "an" : "a") + " " + *kind +
                      " release takes no " + *category + " item (" + i->id +
                      ")",
            std::string("category"), category, false);
      } else if (*condition == "urgent") {
        add(SpecReleaseFindingCode::PrmCategory, i->formPath(),
            "an emergency takes " + i->id + " (" + *category +
                ") only when it is urgent: confirmed by a person in the "
                "planning review",
            std::string("category"), category, true);
      } else if (*condition == "fixSized") {
        add(SpecReleaseFindingCode::PrmCategory, i->formPath(),
            "a patch takes " + i->id + " (" + *category +
                ") only when it is fix-sized: confirmed by a person in the "
                "planning review",
            std::string("category"), category, true);
      }
    }
  }

  /* --- 3. Blocked features --- */

  void blockedFeatures() {
    const SpecOptStr planned = r_.release.plannedRelease;
    for (const SpecChangeItem* i : taken()) {
      if (i->category != std::optional<std::string>("cFeature"))
        continue;
      for (const std::string& f : i->features) {
        for (const SpecDependencyChange& d : r_.dependencyChanges) {
          if (std::find(d.neededByFeatures.begin(), d.neededByFeatures.end(),
                        f) == d.neededByFeatures.end() ||
              dependencyChangeAvailable(d, planned))
            continue;
          add(SpecReleaseFindingCode::PrmBlockedFeature, i->formPath(),
              "feature " + f + " of " + i->id + " needs " + d.id +
                  ", which is still unavailable for this release",
              std::string("features"), d.address(), false);
        }
      }
    }
  }

  /* --- 4. Heading change ids --- */

  void changeIds() {
    const std::set<std::string> ids = itemIds();
    std::set<std::string> takenIn;
    for (const SpecTakenInRelease& t : r_.release.takenIn) {
      if (t.version)
        takenIn.insert(*t.version);
    }
    std::set<std::string> named;
    for (const std::string& name : r_.set->names()) {
      const SpecDocument* d = r_.set->get(name);
      for (const std::string& path : d->changesPaths()) {
        for (const std::string& text :
             d->changes(path).value_or(std::vector<std::string>())) {
          std::optional<SpecChangeItemRef> ref = SpecChangeItemRef::parse(text);
          if (!ref)
            continue; // changesMalformed, the instance tier's
          if (!ref->qualified()) {
            named.insert(ref->id);
            if (ids.count(ref->id) != 0)
              continue;
            add(SpecReleaseFindingCode::PrmUnnamedChange, r_.changeSetPath,
                "the heading change id " + ref->id +
                    " names no item of the change set",
                std::nullopt, path, false);
          } else if (takenIn.count(*ref->version) == 0) {
            add(SpecReleaseFindingCode::PrmUnnamedChange, r_.release.path,
                "the heading change id " + ref->toString() + " names release " +
                    *ref->version + ", which is not taken in",
                std::string("takenIn"), path, false);
          }
        }
      }
    }
    for (const SpecChangeItem& i : r_.changeItems) {
      if (!contains(changedItemStatuses(), i.status) || named.count(i.id) != 0)
        continue;
      if (i.category == std::optional<std::string>("fDefect") && i.defect &&
          contains(codeOnlyRootCauses(), i.defect->rootCause))
        continue;
      add(SpecReleaseFindingCode::PrmUnchangedItem, i.path,
          i.id + " is " + *i.status +
              " but no heading names it among its change ids");
    }
  }

  /* --- 5. Defect details --- */

  void missing(const SpecChangeItem& i, const std::string& at,
               const std::string& field, const std::string& what) {
    add(SpecReleaseFindingCode::PrmDefectDetail, at,
        i.id + " has no " + what + (atGate_ ? "" : " yet (a gate requires it)"),
        field, std::nullopt, !atGate_);
  }

  void defects() {
    for (const SpecChangeItem* ip : taken()) {
      const SpecChangeItem& i = *ip;
      if (i.category != std::optional<std::string>("fDefect"))
        continue;
      const SpecDefectDetail* d = i.defect ? &*i.defect : nullptr;
      const std::string at = d != nullptr ? d->path : i.path + "/defectDetail";
      if (d == nullptr || isEmpty(d->rootCause))
        missing(i, at, "rootCause", "root cause");
      if (d == nullptr || d->clarifications.empty())
        missing(i, at, "clarifications", "clarification");
      if (d == nullptr || d->regressionTests.empty())
        missing(i, at, "regressionTests", "regression test");
      bool red = false, green = false;
      if (d != nullptr) {
        for (const SpecEvidenceRun& e : d->evidence) {
          red = red || (e.side == std::optional<std::string>("base") &&
                        e.result == std::optional<std::string>("fail"));
          green = green || (e.side == std::optional<std::string>("release") &&
                            e.result == std::optional<std::string>("pass"));
        }
      }
      if (!red)
        missing(i, at, "evidence", "red run on the base (a base run that fails)");
      if (!green)
        missing(i, at, "evidence",
                "green run on the release (a release run that passes)");
      if (d == nullptr || isEmpty(d->escapeNote))
        missing(i, at, "escapeNote", "escape note");
    }

    const SpecOptStr version = r_.release.version;
    if (isEmpty(version))
      return;
    for (const auto& e : specDocuments()) {
      const SpecDocument* d = e.second;
      for (const std::string& path : d->formPaths()) {
        const std::string* raw = d->formFieldOpt(path, "origin");
        if (raw == nullptr)
          continue;
        const std::string origin = trimSpaces(*raw);
        if (origin.empty())
          continue;
        std::optional<SpecChangeItemRef> ref = SpecChangeItemRef::parse(origin);
        if (!ref || ref->version != version)
          continue;
        const SpecChangeItem* it = r_.item(ref->id);
        if (it != nullptr && it->category == std::optional<std::string>("fDefect"))
          continue;
        add(SpecReleaseFindingCode::PrmClarificationOrigin, r_.changeSetPath,
            it == nullptr ? "the clarification origin " + origin +
                                " names no item of the change set"
                          : "the clarification origin " + origin + " names " +
                                ref->id + ", which is no category F item",
            std::string("origin"), path, false);
      }
    }
  }

  /* --- 7. Delivery --- */

  void delivery() {
    const SpecDeliveryRecord& dlr = r_.deliveryRecord;
    for (const SpecDeliveredItem& e : dlr.items) {
      if (e.delivered != std::optional<bool>(true))
        continue;
      for (const auto& c : e.conditions()) {
        if (c.second == std::optional<bool>(true))
          continue;
        add(SpecReleaseFindingCode::PrmDelivery, e.path + "/content",
            (e.changeItem ? *e.changeItem : e.id) +
                " is recorded delivered, but " + c.first + " " +
                (c.second == std::optional<bool>(false) ? "is false"
                                                         : "is not recorded"),
            c.first, e.changeItem, false);
      }
    }
    for (const SpecChangeItem& i : r_.changeItems) {
      if (i.status != std::optional<std::string>("delivered"))
        continue;
      const SpecDeliveredItem* entry = nullptr;
      for (const SpecDeliveredItem& e : dlr.items) {
        if (e.changeItem == std::optional<std::string>(i.id)) {
          entry = &e;
          break;
        }
      }
      if (entry == nullptr) {
        add(SpecReleaseFindingCode::PrmDelivery, i.formPath(),
            i.id + " is delivered, but the delivery record holds no entry for "
                   "it",
            std::string("status"), std::nullopt, false);
      } else if (entry->delivered != std::optional<bool>(true)) {
        add(SpecReleaseFindingCode::PrmDelivery, i.formPath(),
            i.id + " is delivered, but its delivery record entry says it is "
                   "not",
            std::string("status"), entry->path, false);
      }
    }
    if (r_.release.status == std::optional<std::string>("released")) {
      if (!dlr.present)
        add(SpecReleaseFindingCode::PrmDelivery, dlr.path,
            "the release is released, but has no delivery record");
      if (isEmpty(dlr.changeReport))
        add(SpecReleaseFindingCode::PrmDelivery, dlr.formPath(),
            "the release is released, but its delivery record names no "
            "release change report",
            std::string("changeReport"), std::nullopt, false);
    }
  }

private:
  const SpecRelease& r_;
  bool atGate_;
  std::optional<std::map<std::string, std::vector<std::string>>> declared_;
};

} // namespace

std::vector<SpecReleaseFinding> releaseFindings(const SpecRelease& release,
                                                bool atGate) {
  Checks c(release, atGate);
  c.references();
  c.categories();
  c.blockedFeatures();
  c.changeIds();
  c.defects();
  c.delivery();
  return sortReleaseFindings(std::move(c.out));
}

} // namespace som
