/* spec_release_folder — see include/spec_release_folder.hpp. */
#include "spec_release_folder.hpp"

#include <algorithm>
#include <memory>

#include "spec_change_items.hpp"
#include "spec_document_set.hpp"
#include "spec_embedded.hpp"
#include "spec_json_schema.hpp"
#include "spec_meta.hpp"
#include "spec_meta_bridge.hpp"
#include "spec_model.hpp"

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

std::string joinComma(const std::vector<std::string>& v) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ", ") + v[i];
  return out;
}

bool numeric(const std::string& s) {
  if (s.empty())
    return false;
  for (char c : s) {
    if (c < '0' || c > '9')
      return false;
  }
  return true;
}

std::vector<std::string> splitOn(const std::string& s, char sep) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    std::size_t at = s.find(sep, from);
    if (at == std::string::npos) {
      out.push_back(s.substr(from));
      return out;
    }
    out.push_back(s.substr(from, at - from));
    from = at + 1;
  }
}

/* The core numbers (always three, missing ones "") and the pre-release. */
std::pair<std::vector<std::string>, SpecOptStr>
splitVersion(const std::string& version) {
  std::string v = version;
  const std::size_t plus = v.find('+');
  if (plus != std::string::npos)
    v = v.substr(0, plus);
  const std::size_t dash = v.find('-');
  SpecOptStr pre;
  if (dash != std::string::npos)
    pre = v.substr(dash + 1);
  std::vector<std::string> core =
      splitOn(dash != std::string::npos ? v.substr(0, dash) : v, '.');
  while (core.size() < 3)
    core.emplace_back();
  return {core, pre};
}

int compareNumbers(const std::string& a, const std::string& b) {
  if (a.size() != b.size())
    return a.size() < b.size() ? -1 : 1;
  const int c = a.compare(b);
  return c < 0 ? -1 : (c > 0 ? 1 : 0);
}

/* The article before `word`: `an` before a vowel, else `a`. */
std::string article(const std::string& word) {
  const char c = word.empty() ? 'x' : word[0];
  return std::string("aeiou").find(c) != std::string::npos ? "an" : "a";
}

std::string lineOf(const std::string& version) {
  return version.substr(0, version.find('.')) + ".x";
}

/* A mutable deep copy of `v`. */
JsonPtr jsonCopy(const JsonRef& v) {
  std::string err;
  JsonPtr p = jsonParse(specJsonEncode(*v), &err);
  return p;
}

/* `d`'s entry as the release `version` carries it over: an entry this
 * release needs (`spec.neededBy.release` naming `version`) becomes its own,
 * the key dropped; any other unchanged. */
JsonPtr ownedBy(const SpecDependencyChange& d, const std::string& version) {
  JsonPtr entry = jsonCopy(d.entry);
  const SpecOptStr needed = d.neededByVersion();
  if (!needed || *needed != version)
    return entry;
  for (auto& kv : entry->object) {
    if (kv.first != "spec" || kv.second->type != JsonType::Object)
      continue;
    for (auto& nb : kv.second->object) {
      if (nb.first != "neededBy" || nb.second->type != JsonType::Object)
        continue;
      auto& o = nb.second->object;
      o.erase(std::remove_if(o.begin(), o.end(),
                             [](const std::pair<std::string, JsonPtr>& e) {
                               return e.first == "release";
                             }),
              o.end());
    }
  }
  return entry;
}

/* Writes a new `PRM` along the model's member names. */
class PrmBuilder {
public:
  PrmBuilder(const SpecModel& model, const SpecSchemaResolver* schemas)
      : model_(model), schemas_(schemas) {
    std::string rootType;
    for (const SpecRoot& r : model.roots) {
      if (r.sectionId == SpecRelease::kPrmRootSectionId) {
        rootType = r.type;
        break;
      }
    }
    std::string err;
    tree_ = somBuildMetaTree(model, rootType, &err);
    if (!tree_)
      throw std::runtime_error("the release document's tree: " + err);
    doc.setEmbeddedBinding(std::make_shared<SpecEmbeddedBinding>(model));
  }

  SpecDocument doc;

  std::string root() const { return tree_->root()->segment(); }

  std::string member(const std::string& name) const {
    const SomMetaNode* node = tree_->root()->childByMember(name);
    return node == nullptr ? root() + "/" + name
                           : root() + "/" + node->segment();
  }

  /* The release part's form path. */
  std::string releaseForm() const {
    const SomMetaNode* rel = tree_->root()->childByMember("release");
    const SomMetaNode* form =
        rel == nullptr ? nullptr : rel->childByMember("content");
    return member("release") + "/" +
           (form == nullptr ? std::string("content") : form->segment());
  }

  void release(const std::vector<std::pair<std::string, SpecOptStr>>& fields) {
    const std::string form = releaseForm();
    for (const auto& kv : fields) {
      if (kv.second && !kv.second->empty())
        doc.setFormField(form, kv.first, *kv.second);
    }
  }

  /* Appends a copy of the list item `itemPath` of `from` to the list member
   * `name` of the root, with the section id `id`: every value under the item
   * but its heading change ids. */
  void copyItem(const SpecDocument& from, const std::string& itemPath,
                const std::string& name, const std::string& id) {
    const std::string newPath = doc.addListItemWithSectionId(member(name), id);
    const DocumentJson src = from.toJson();
    DocumentJson dst = doc.toJson();
    auto under = [&itemPath](const std::string& k) {
      return k == itemPath || k.rfind(itemPath + "/", 0) == 0 ||
             k.rfind(itemPath + "-", 0) == 0;
    };
    auto re = [&](const std::string& k) {
      return newPath + k.substr(itemPath.size());
    };
    auto copy = [&](const std::map<std::string, std::string>& s,
                    std::map<std::string, std::string>& d) {
      for (const auto& kv : s) {
        if (under(kv.first))
          d[re(kv.first)] = kv.second;
      }
    };
    copy(src.content, dst.content);
    for (const auto& kv : src.forms) {
      if (under(kv.first))
        dst.forms[re(kv.first)] = kv.second;
    }
    copy(src.headlines, dst.headlines);
    copy(src.codeSpecs, dst.codeSpecs);
    copy(src.units, dst.units);
    for (const auto& kv : src.lists) {
      if (!under(kv.first))
        continue;
      DocListEntry e;
      e.seq = kv.second.seq;
      for (const std::string& i : kv.second.items)
        e.items.push_back(re(i));
      for (const auto& p : kv.second.ids)
        e.ids[re(p.first)] = p.second;
      dst.lists[re(kv.first)] = e;
    }
    doc.loadJson(dst);
  }

  /* The first entry of the revision history, when the model's release
   * document has one. */
  void revision(const std::string& version, const std::string& date,
                const std::string& author, const std::string& summary) {
    if (tree_->root()->childByMember("revisionHistory") == nullptr)
      return;
    const std::string item =
        doc.addListItemWithSectionId(member("revisionHistory"), "RVENT-REVS-1");
    doc.setHeadline(item, version);
    const std::string form = item + "/content";
    doc.setFormField(form, "version", version);
    doc.setFormField(form, "date", date);
    doc.setFormField(form, "author", author);
    doc.setFormField(form, "summary", summary);
  }

  void dependencyChanges(const std::vector<JsonPtr>& entries) {
    const SomMetaNode* node = tree_->root()->childByMember("dependencyChanges");
    const SomMetaNode* content =
        node == nullptr ? nullptr : node->childByMember("content");
    auto list = std::make_shared<Json>(JsonType::Array);
    list->array = entries;
    doc.setEmbedded(
        member("dependencyChanges") + "/" +
            (content == nullptr ? std::string("content") : content->segment()),
        list, model_, schemas_);
  }

private:
  const SpecModel& model_;
  const SpecSchemaResolver* schemas_;
  std::unique_ptr<SomMetaTree> tree_;
};

} // namespace

const char*
specReleaseFolderRefusalCodeName(SpecReleaseFolderRefusalCode code) {
  switch (code) {
  case SpecReleaseFolderRefusalCode::KindInvalid:
    return "kindInvalid";
  case SpecReleaseFolderRefusalCode::ProductMissing:
    return "productMissing";
  case SpecReleaseFolderRefusalCode::VersionInvalid:
    return "versionInvalid";
  case SpecReleaseFolderRefusalCode::InitialWithBase:
    return "initialWithBase";
  case SpecReleaseFolderRefusalCode::BaseMissing:
    return "baseMissing";
  case SpecReleaseFolderRefusalCode::BasePrmInvalid:
    return "basePrmInvalid";
  case SpecReleaseFolderRefusalCode::ProductMismatch:
    return "productMismatch";
  case SpecReleaseFolderRefusalCode::BaseNotReleased:
    return "baseNotReleased";
  case SpecReleaseFolderRefusalCode::BaseVersionInvalid:
    return "baseVersionInvalid";
  case SpecReleaseFolderRefusalCode::VersionNotAbove:
    return "versionNotAbove";
  case SpecReleaseFolderRefusalCode::VersionBump:
    return "versionBump";
  case SpecReleaseFolderRefusalCode::VersionUsed:
    return "versionUsed";
  case SpecReleaseFolderRefusalCode::LineInWork:
    return "lineInWork";
  case SpecReleaseFolderRefusalCode::BaseDocuments:
    return "baseDocuments";
  case SpecReleaseFolderRefusalCode::BaseDependencyChanges:
    return "baseDependencyChanges";
  }
  return "";
}

SpecReleaseFolderRefusal::SpecReleaseFolderRefusal(
    SpecReleaseFolderRefusalCode code, std::string message, SpecOptStr concerns,
    SpecOptStr set)
    : code(code), concerns(std::move(concerns)), set(std::move(set)),
      message(std::move(message)) {
  what_ = std::string("SpecReleaseFolderRefusal(") +
          specReleaseFolderRefusalCodeName(code) + "): " + this->message;
}

std::string SpecReleaseFolderRefusal::toJson() const {
  return std::string("{\"code\":") +
         jsonEncodeStr(specReleaseFolderRefusalCodeName(code)) +
         ",\"concerns\":" + js(concerns) +
         ",\"set\":" + (set ? *set : std::string("null")) +
         ",\"message\":" + jsonEncodeStr(message) + "}";
}

SpecOptStr SpecReleaseFolder::releaseField(const std::string& key) const {
  for (const auto& kv : release) {
    if (kv.first == key)
      return kv.second;
  }
  return std::nullopt;
}

std::string SpecReleaseFolder::toJson() const {
  std::string rel = "{";
  for (std::size_t i = 0; i < release.size(); i++)
    rel += (i == 0 ? "" : ",") + jsonEncodeStr(release[i].first) + ":" +
           js(release[i].second);
  rel += "}";
  std::vector<std::string> names;
  for (const auto& kv : documents)
    names.push_back(kv.first);
  std::string str = "{";
  for (std::size_t i = 0; i < stripped.size(); i++)
    str += (i == 0 ? "" : ",") + jsonEncodeStr(stripped[i].first) + ":" +
           jl(stripped[i].second);
  str += "}";
  return "{\"prm\":" + jsonEncodeStr(prmName) + ",\"release\":" + rel +
         ",\"documents\":" + jl(names) + ",\"stripped\":" + str +
         ",\"carried\":{\"dependencyChanges\":" + jl(carriedDependencyChanges) +
         ",\"synchronizationPoints\":" + jl(carriedSyncPoints) +
         ",\"providers\":" + jl(carriedProviders) +
         "},\"left\":{\"dependencyChanges\":" + jl(leftDependencyChanges) +
         ",\"synchronizationPoints\":" + jl(leftSyncPoints) + "}}";
}

const std::vector<std::string>& kFinishedDependencyChangeStatuses() {
  static const std::vector<std::string> v = {"completed", "cancelled"};
  return v;
}

const std::vector<std::string>& kOpenSyncPointStates() {
  static const std::vector<std::string> v = {"open", "differences"};
  return v;
}

const char* const kReleaseFolderAuthor = "tomspecs :spec-release-create";
const char* const kNewReleaseStatus = "planned";

SpecReleaseFolder createReleaseFolder(
    const SpecModel& model, const std::string& product,
    const std::string& version, const std::string& kind, const SpecOptStr& line,
    const SpecReleaseFolderBase* base, const std::vector<SpecRelease>& releases,
    const SpecOptStr& prmName, const SpecSchemaResolver* schemas,
    const SpecOptStr& date, const SpecOptStr& author) {
  using Code = SpecReleaseFolderRefusalCode;
  auto refuse = [](Code code, const std::string& message,
                   SpecOptStr concerns = {}, SpecOptStr set = {}) {
    throw SpecReleaseFolderRefusal(code, message, std::move(concerns),
                                   std::move(set));
  };

  if (!contains(specReleaseKinds(), kind))
    refuse(Code::KindInvalid,
           "the kind " + kind + " is none of " + joinComma(specReleaseKinds()),
           kind);
  if (product.empty())
    refuse(Code::ProductMissing, "the release names no product");
  if (!isReleaseVersion(version))
    refuse(Code::VersionInvalid,
           "the version " + version + " is not semantic (major.minor.patch)",
           version);
  if (kind == "initial" && base != nullptr)
    refuse(Code::InitialWithBase,
           "the initial development is created without a base", base->prmName);
  if (kind != "initial" && base == nullptr)
    refuse(Code::BaseMissing, article(kind) + " " + kind +
                                  " release is created from its base release");

  std::optional<SpecRelease> baseRelease;
  if (base != nullptr) {
    try {
      std::vector<SpecNamedDocument> one;
      one.emplace_back(base->prmName, base->prm);
      baseRelease = SpecRelease::read(SpecDocumentSet(model, std::move(one)));
    } catch (const SpecDocumentSetError&) {
      baseRelease.reset();
    }
    if (!baseRelease)
      refuse(Code::BasePrmInvalid,
             base->prmName + " is no release document (PRM)", base->prmName);
    const SpecReleasePart& rel = baseRelease->release;
    if (rel.product != product)
      refuse(Code::ProductMismatch,
             "the base " + baseRelease->label() + " is a release of " +
                 rel.product.value_or("no product") + ", not of " + product,
             base->prmName);
    if (rel.status != std::optional<std::string>("released"))
      refuse(Code::BaseNotReleased,
             "the base " + baseRelease->label() + " is " +
                 rel.status.value_or("without a status") + ", not released" +
                 (rel.status == std::optional<std::string>("withdrawn")
                      ? "; a withdrawn release is never a base"
                      : ""),
             base->prmName);
    const std::string baseVersion = rel.version.value_or("");
    if (!isReleaseVersion(baseVersion))
      refuse(Code::BaseVersionInvalid,
             "the base's version " +
                 (baseVersion.empty() ? std::string("(none)") : baseVersion) +
                 " is not semantic",
             base->prmName);
    if (compareReleaseVersions(version, baseVersion) <= 0)
      refuse(Code::VersionNotAbove,
             "the version " + version + " is not above the base " + baseVersion,
             baseVersion);
    const SpecOptStr bump = releaseVersionBump(baseVersion, version);
    const std::string wanted =
        kind == "major" ? "major" : (kind == "minor" ? "minor" : "patch");
    if (bump != std::optional<std::string>(wanted))
      refuse(Code::VersionBump,
             "from " + baseVersion + ", " + version + " is " +
                 (bump ? "a " + *bump + " step"
                       : std::string("no major, minor or patch step")) +
                 "; " + article(kind) + " " + kind + " release is a " + wanted +
                 " step" +
                 (kind == "emergency" ? " of the production release" : ""),
             baseVersion);
  }

  SpecReleaseFolder folder;
  folder.prmName = prmName ? *prmName : product + ".prm.tomspecs.yaml";
  folder.release = {
      {"product", product},
      {"version", version},
      {"kind", kind},
      {"line", line ? *line : lineOf(version)},
      {"status", std::string(kNewReleaseStatus)},
      {"base", baseRelease ? baseRelease->release.version : SpecOptStr()}};
  PrmBuilder builder(model, schemas);
  builder.release(folder.release);

  // The line checks: the new release taken as in work, after the others.
  std::vector<SpecRelease> mine;
  for (const SpecRelease& r : releases) {
    if (r.release.product == product)
      mine.push_back(r);
  }
  if (!mine.empty()) {
    const std::string probeName = std::string(1, '\0') + "new";
    SpecDocument probe;
    probe.loadJson(builder.doc.toJson());
    probe.setFormField(builder.releaseForm(), "status", "inWork");
    std::vector<SpecNamedDocument> one;
    one.emplace_back(probeName, std::move(probe));
    std::optional<SpecRelease> probeRelease =
        SpecRelease::read(SpecDocumentSet(model, std::move(one)));
    mine.push_back(std::move(*probeRelease));
    std::vector<SpecReleaseFinding> findings;
    for (const SpecReleaseFinding& f : releaseLineFindings(mine)) {
      if (f.document == probeName)
        findings.push_back(f);
    }
    for (const SpecReleaseFinding& f : findings) {
      if (f.code == SpecReleaseFindingCode::PrmVersion)
        refuse(Code::VersionUsed,
               "the version " + version + " of " + product +
                   " is the version of " + f.concerns.value_or("null") +
                   " already",
               f.concerns);
    }
    for (const SpecReleaseFinding& f : findings) {
      if (f.code == SpecReleaseFindingCode::PrmLineInWork)
        refuse(Code::LineInWork,
               "line " + folder.releaseField("line").value_or("null") + " of " +
                   product + " has " + f.concerns.value_or("null") +
                   " in work already; one release that is not an emergency "
                   "is in work per line",
               f.concerns);
    }
  }

  if (base != nullptr) {
    if (!base->documents.empty()) {
      try {
        SpecDocumentSet::fromFragments(model, base->documents);
      } catch (const SpecDocumentSetError& e) {
        refuse(Code::BaseDocuments,
               "the base's documents do not form a document set: " + e.message,
               std::nullopt, e.toJson());
      }
    }
    for (const auto& kv : base->documents) {
      SpecDocument copy = kv.second;
      std::vector<std::string> paths = copy.changesPaths();
      std::sort(paths.begin(), paths.end());
      for (const std::string& p : paths)
        copy.setChanges(p, {});
      if (!paths.empty())
        folder.stripped.emplace_back(kv.first, paths);
      folder.documents.emplace_back(kv.first, std::move(copy));
    }
  }

  if (baseRelease) {
    if (baseRelease->dependencyChangesError)
      refuse(Code::BaseDependencyChanges,
             "the base's dependency changes do not read (" +
                 *baseRelease->dependencyChangesError + ")",
             baseRelease->dependencyChangesPath);
    for (const SpecProvider& p : baseRelease->providers) {
      builder.copyItem(base->prm, p.path, "providers", p.id);
      folder.carriedProviders.push_back(p.id);
    }
    for (const SpecSyncPoint& s : baseRelease->syncPoints) {
      if (s.state && contains(kOpenSyncPointStates(), *s.state)) {
        builder.copyItem(base->prm, s.path, "synchronizationPoints", s.id);
        folder.carriedSyncPoints.push_back(s.id);
      } else {
        folder.leftSyncPoints.push_back(s.id);
      }
    }
    std::vector<JsonPtr> entries;
    for (const SpecDependencyChange& d : baseRelease->dependencyChanges) {
      if (d.status &&
          contains(kFinishedDependencyChangeStatuses(), *d.status)) {
        folder.leftDependencyChanges.push_back(d.id);
      } else {
        entries.push_back(ownedBy(d, version));
        folder.carriedDependencyChanges.push_back(d.id);
      }
    }
    if (!entries.empty())
      builder.dependencyChanges(entries);
  }

  if (date && !date->empty()) {
    const SpecOptStr from = folder.releaseField("base");
    builder.revision(
        version, *date,
        author && !author->empty() ? *author : kReleaseFolderAuthor,
        "The release document of " + product + "@" + version + " (" + kind +
            ") created" + (from ? " from its base " + *from : std::string()) +
            ".");
  }

  folder.prm = std::move(builder.doc);
  return folder;
}

int compareReleaseVersions(const std::string& a, const std::string& b) {
  const auto sa = splitVersion(a);
  const auto sb = splitVersion(b);
  for (int i = 0; i < 3; i++) {
    const int c = compareNumbers(sa.first[i], sb.first[i]);
    if (c != 0)
      return c;
  }
  const SpecOptStr& pa = sa.second;
  const SpecOptStr& pb = sb.second;
  if (!pa && !pb)
    return 0;
  if (!pa)
    return 1;
  if (!pb)
    return -1;
  const std::vector<std::string> xa = splitOn(*pa, '.');
  const std::vector<std::string> xb = splitOn(*pb, '.');
  for (std::size_t i = 0; i < xa.size() && i < xb.size(); i++) {
    const bool na = numeric(xa[i]), nb = numeric(xb[i]);
    int c;
    if (na && nb)
      c = compareNumbers(xa[i], xb[i]);
    else if (na)
      c = -1;
    else if (nb)
      c = 1;
    else
      c = xa[i].compare(xb[i]);
    if (c != 0)
      return c < 0 ? -1 : 1;
  }
  return xa.size() < xb.size() ? -1 : (xa.size() > xb.size() ? 1 : 0);
}

SpecOptStr releaseVersionBump(const std::string& base,
                              const std::string& version) {
  const std::vector<std::string> b = splitVersion(base).first;
  const std::vector<std::string> v = splitVersion(version).first;
  const int major = compareNumbers(v[0], b[0]);
  const int minor = compareNumbers(v[1], b[1]);
  const int patch = compareNumbers(v[2], b[2]);
  if (major > 0)
    return v[1] == "0" && v[2] == "0" ? SpecOptStr("major") : std::nullopt;
  if (major < 0)
    return std::nullopt;
  if (minor > 0)
    return v[2] == "0" ? SpecOptStr("minor") : std::nullopt;
  if (minor < 0)
    return std::nullopt;
  return patch > 0 ? SpecOptStr("patch") : std::nullopt;
}

} // namespace som
