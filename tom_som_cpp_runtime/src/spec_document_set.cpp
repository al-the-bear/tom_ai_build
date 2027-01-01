/* spec_document_set — the set, its pairs, the report and the global rename.
 * The comparison itself is in spec_document_set_check.cpp. */
#include "spec_document_set.hpp"
#include "spec_embedded.hpp"

#include <algorithm>
#include <fstream>
#include <sstream>
#include <unordered_map>
#include <unordered_set>

#include "som_json.hpp"
#include "spec_document_assembly.hpp"
#include "spec_document_markdown.hpp"
#include "spec_document_set_internal.hpp"
#include "spec_meta.hpp"
#include "spec_meta_bridge.hpp"
#include "spec_place.hpp"
#include "spec_reflection.hpp"
#include "spec_review_annotations.hpp"
#include "spec_section_id.hpp"

namespace som {

/* ---- small string helpers ------------------------------------------------ */

namespace setdetail {

bool startsWith(const std::string& s, const std::string& prefix) {
  return s.size() >= prefix.size() && s.compare(0, prefix.size(), prefix) == 0;
}

bool underPath(const std::string& path, const std::string& prefix) {
  return path == prefix ||
         (path.size() > prefix.size() && startsWith(path, prefix) &&
          path[prefix.size()] == '/');
}

std::vector<std::string> splitOn(const std::string& s, char sep) {
  std::vector<std::string> out;
  std::size_t start = 0;
  while (true) {
    const std::size_t at = s.find(sep, start);
    if (at == std::string::npos) {
      out.push_back(s.substr(start));
      return out;
    }
    out.push_back(s.substr(start, at - start));
    start = at + 1;
  }
}

std::string join(const std::vector<std::string>& v, const std::string& sep) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++) {
    if (i > 0)
      out += sep;
    out += v[i];
  }
  return out;
}

std::string trimmed(const std::string& s) {
  auto space = [](char c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\v' ||
           c == '\f';
  };
  std::size_t b = 0, e = s.size();
  while (b < e && space(s[b]))
    b++;
  while (e > b && space(s[e - 1]))
    e--;
  return s.substr(b, e - b);
}

std::string listOfItem(const std::string& item) {
  const std::size_t dash = item.rfind('-');
  return dash == std::string::npos ? item : item.substr(0, dash);
}

bool contains(const std::vector<std::string>& v, const std::string& s) {
  return std::find(v.begin(), v.end(), s) != v.end();
}

} // namespace setdetail

using namespace setdetail;

namespace {

std::string jstr(const std::string& s) { return jsonEncodeStr(s); }

std::string jstrs(const std::vector<std::string>& items) {
  std::string b = "[";
  for (std::size_t i = 0; i < items.size(); i++) {
    if (i > 0)
      b += ",";
    b += jstr(items[i]);
  }
  return b + "]";
}

} // namespace

/* ---- the vocabulary ------------------------------------------------------ */

const std::vector<SpecSyncCode>& specSyncCodes() {
  static const std::vector<SpecSyncCode> all = {
      SpecSyncCode::SharedValueDiffers,
      SpecSyncCode::SharedValueMissing,
      SpecSyncCode::SharedValueOnlyInBlueprint,
      SpecSyncCode::SharedElementMissing,
      SpecSyncCode::SharedElementOnlyInBlueprint,
      SpecSyncCode::SharedElementMayBeAdded,
      SpecSyncCode::SharedLinkRowDiffers,
      SpecSyncCode::SharedLinkRowMissing,
      SpecSyncCode::SharedLinkRowOnlyInBlueprint,
      SpecSyncCode::SharedLinkRowConverse,
      SpecSyncCode::CrossSummaryMismatch,
      SpecSyncCode::CrossInverseMissing,
      SpecSyncCode::PendingReview,
      SpecSyncCode::Unmarkable,
      SpecSyncCode::DerivedChangePending,
      SpecSyncCode::SharedValueDiffersInWhitespace,
      SpecSyncCode::SharedValueDiffersInNotation,
      SpecSyncCode::SharedValueBlueprintSaysMore,
      SpecSyncCode::CrossProseReferenceDangling,
      SpecSyncCode::CrossReferenceDangling,
  };
  return all;
}

const char* specSyncCodeName(SpecSyncCode code) {
  switch (code) {
  case SpecSyncCode::SharedValueDiffers:
    return "sharedValueDiffers";
  case SpecSyncCode::SharedValueMissing:
    return "sharedValueMissing";
  case SpecSyncCode::SharedValueOnlyInBlueprint:
    return "sharedValueOnlyInBlueprint";
  case SpecSyncCode::SharedElementMissing:
    return "sharedElementMissing";
  case SpecSyncCode::SharedElementOnlyInBlueprint:
    return "sharedElementOnlyInBlueprint";
  case SpecSyncCode::SharedElementMayBeAdded:
    return "sharedElementMayBeAdded";
  case SpecSyncCode::SharedLinkRowDiffers:
    return "sharedLinkRowDiffers";
  case SpecSyncCode::SharedLinkRowMissing:
    return "sharedLinkRowMissing";
  case SpecSyncCode::SharedLinkRowOnlyInBlueprint:
    return "sharedLinkRowOnlyInBlueprint";
  case SpecSyncCode::SharedLinkRowConverse:
    return "sharedLinkRowConverse";
  case SpecSyncCode::CrossSummaryMismatch:
    return "crossSummaryMismatch";
  case SpecSyncCode::CrossInverseMissing:
    return "crossInverseMissing";
  case SpecSyncCode::PendingReview:
    return "pendingReview";
  case SpecSyncCode::Unmarkable:
    return "unmarkable";
  case SpecSyncCode::DerivedChangePending:
    return "derivedChangePending";
  case SpecSyncCode::SharedValueDiffersInWhitespace:
    return "sharedValueDiffersInWhitespace";
  case SpecSyncCode::SharedValueDiffersInNotation:
    return "sharedValueDiffersInNotation";
  case SpecSyncCode::SharedValueBlueprintSaysMore:
    return "sharedValueBlueprintSaysMore";
  case SpecSyncCode::CrossProseReferenceDangling:
    return "crossProseReferenceDangling";
  case SpecSyncCode::CrossReferenceDangling:
    return "crossReferenceDangling";
  }
  return "";
}

std::optional<SpecSyncCode> specSyncCodeFromName(const std::string& name) {
  for (SpecSyncCode c : specSyncCodes()) {
    if (name == specSyncCodeName(c))
      return c;
  }
  return std::nullopt;
}

const std::vector<SpecSyncResolution>& specSyncResolutions() {
  static const std::vector<SpecSyncResolution> all = {
      SpecSyncResolution::Backfill, SpecSyncResolution::DeriveFields,
      SpecSyncResolution::Agent, SpecSyncResolution::Info};
  return all;
}

const char* specSyncResolutionName(SpecSyncResolution r) {
  switch (r) {
  case SpecSyncResolution::Backfill:
    return "backfill";
  case SpecSyncResolution::DeriveFields:
    return "deriveFields";
  case SpecSyncResolution::Agent:
    return "agent";
  case SpecSyncResolution::Info:
    return "info";
  }
  return "";
}

const char* specSyncHolderName(SpecSyncHolder h) {
  return h == SpecSyncHolder::Blueprint ? "blueprint" : "detail";
}

const char* specDocumentSetRefusalName(SpecDocumentSetRefusal r) {
  switch (r) {
  case SpecDocumentSetRefusal::SameRoot:
    return "sameRoot";
  case SpecDocumentSetRefusal::NoRoot:
    return "noRoot";
  case SpecDocumentSetRefusal::TwoRoots:
    return "twoRoots";
  case SpecDocumentSetRefusal::Projection:
    return "projection";
  case SpecDocumentSetRefusal::Overlap:
    return "overlap";
  case SpecDocumentSetRefusal::Unpairable:
    return "unpairable";
  }
  return "";
}

SpecDocumentSetError::SpecDocumentSetError(SpecDocumentSetRefusal refusal_,
                                           std::vector<std::string> documents_,
                                           std::string message_,
                                           std::string className_)
    : refusal(refusal_), documents(std::move(documents_)),
      message(std::move(message_)), className(std::move(className_)) {
  what_ = std::string("SpecDocumentSetError(") +
          specDocumentSetRefusalName(refusal) + "): " + message;
}

std::string SpecDocumentSetError::toJson() const {
  std::string b = "{\"refusal\":" + jstr(specDocumentSetRefusalName(refusal)) +
                  ",\"documents\":" + jstrs(documents);
  if (!className.empty())
    b += ",\"className\":" + jstr(className);
  return b + "}";
}

SpecDocumentSetLoadError::SpecDocumentSetLoadError(Kind kind_,
                                                   std::string file_,
                                                   std::string message_)
    : kind(kind_), file(std::move(file_)), message(std::move(message_)) {
  what_ = (kind == Kind::Read ? "cannot read " : "cannot decode ") + file +
          ": " + message;
}

SpecDocumentSetLoadError::SpecDocumentSetLoadError(SpecDocumentSetError set_)
    : kind(Kind::Set), message(set_.message), set(std::move(set_)) {
  what_ = set->what();
}

std::string SpecSyncPair::toJson() const {
  return "{\"pair\":" + jstr(sectionId) + ",\"className\":" + jstr(className) +
         ",\"blueprint\":" + jstr(blueprintAnchor) +
         ",\"detail\":" + jstr(detailAnchor) +
         ",\"detailRoot\":" + jstr(detailRoot) + "}";
}

bool SpecSyncPair::operator==(const SpecSyncPair& o) const {
  return className == o.className && sectionId == o.sectionId &&
         blueprintAnchor == o.blueprintAnchor &&
         detailAnchor == o.detailAnchor && detailRoot == o.detailRoot;
}

/* ---- the anchor pairs ---------------------------------------------------- */

namespace {

/* The roots `doc` holds a value under, in model order. */
std::vector<std::string> populatedRoots(const SpecReflection& refl,
                                        const SpecDocument& doc) {
  std::unordered_set<std::string> segs;
  for (const std::vector<std::string>& paths :
       {doc.contentPaths(), doc.formPaths(), doc.listPaths(),
        doc.headlinePaths()}) {
    for (const std::string& p : paths) {
      const std::size_t slash = p.find('/');
      segs.insert(slash == std::string::npos ? p : p.substr(0, slash));
    }
  }
  std::vector<std::string> out;
  for (const SpecRoot& r : refl.roots()) {
    if (segs.count(SpecReflection::rootSegment(r)) != 0)
      out.push_back(r.type);
  }
  return out;
}

std::string computeBlueprintRoot(const SpecReflection& refl) {
  std::vector<std::string> targets;
  for (const SpecRoot& r : refl.roots()) {
    const SpecClass* cls = refl.classNamed(r.type);
    if (cls == nullptr)
      continue;
    const SpecAnnotation* d = specAnnotationNamed(cls->annotations, "Document");
    if (d == nullptr)
      continue;
    const JsonRef based = d->argument("basedOn");
    if (based == nullptr || based->type != JsonType::Array)
      continue;
    for (const JsonPtr& e : based->array) {
      const std::string t = specLinkJsonText(e);
      if (!contains(targets, t))
        targets.push_back(t);
    }
  }
  return targets.size() == 1 ? targets[0] : std::string();
}

/* The class positions of `root` that can be paired: member positions and
 * `@SameAs` copies (kept equal to their holder, never paired) left out. */
std::vector<SpecSectionPosition> pairablePositions(const SpecReflection& refl,
                                                   const std::string& root) {
  const std::vector<SpecSectionPosition> every =
      specSectionPositions(refl, root);
  std::vector<std::string> copies;
  for (const SpecSectionPosition& p : every) {
    if (!p.isMember && p.member != nullptr && p.member->sameAs()) {
      copies.push_back(p.path);
    }
  }
  std::vector<SpecSectionPosition> out;
  for (const SpecSectionPosition& p : every) {
    if (p.isMember)
      continue;
    bool inCopy = false;
    for (const std::string& c : copies) {
      if (underPath(p.path, c))
        inCopy = true;
    }
    if (!inCopy)
      out.push_back(p);
  }
  return out;
}

std::vector<SpecSyncPair> computePairs(const SpecReflection& refl,
                                       const std::string& bp) {
  std::vector<SpecSyncPair> out;
  if (bp.empty())
    return out;
  std::unordered_map<std::string, std::vector<SpecSectionPosition>> positions;
  positions[bp] = pairablePositions(refl, bp);

  std::unordered_map<std::string, std::string> candidates; // class -> target
  std::vector<std::string> candidateOrder;
  for (const SpecSectionPosition& p : positions[bp]) {
    const SpecClass* cls = refl.classNamed(p.className);
    if (cls == nullptr)
      continue;
    const std::optional<SpecSync> sync = cls->syncedWith();
    const std::string target = sync ? sync->document : cls->detailedIn;
    if (target.empty() || target == bp || refl.classNamed(target) == nullptr) {
      continue;
    }
    if (candidates.count(p.className) == 0) {
      candidates[p.className] = target;
      candidateOrder.push_back(p.className);
    }
  }
  for (const auto& kv : candidates) {
    if (positions.count(kv.second) == 0) {
      positions[kv.second] = pairablePositions(refl, kv.second);
    }
  }

  auto unpairable = [](const std::string& className) {
    return SpecDocumentSetError(SpecDocumentSetRefusal::Unpairable, {},
                                "the positions of " + className +
                                    " in the Blueprint and its document cannot "
                                    "be paired (SHARED-ANCHOR)",
                                className);
  };

  // Paired by the path below the nearest enclosing anchor.
  auto key = [&](const SpecSectionPosition& p, const std::string& root) {
    const SpecSectionPosition* outer = nullptr;
    for (const SpecSectionPosition& q : positions[root]) {
      if (q.path == p.path || !startsWith(p.path, q.path + "/"))
        continue;
      if (candidates.count(q.className) == 0)
        continue;
      if (outer == nullptr || q.path.size() > outer->path.size())
        outer = &q;
    }
    std::vector<std::string> ids;
    std::string outerName;
    if (outer != nullptr) {
      ids.assign(p.sectionIds.begin() +
                     static_cast<std::ptrdiff_t>(std::min(
                         outer->sectionIds.size(), p.sectionIds.size())),
                 p.sectionIds.end());
      outerName = outer->className;
    } else {
      ids = p.sectionIds;
    }
    return outerName + "/" + join(ids, "/");
  };

  for (const std::string& className : candidateOrder) {
    const std::string target = candidates[className];
    std::vector<const SpecSectionPosition*> mine, theirs;
    for (const SpecSectionPosition& p : positions[bp]) {
      if (p.className == className)
        mine.push_back(&p);
    }
    for (const SpecSectionPosition& p : positions[target]) {
      if (p.className == className)
        theirs.push_back(&p);
    }
    if (theirs.empty())
      continue;
    std::vector<
        std::pair<const SpecSectionPosition*, const SpecSectionPosition*>>
        matched;
    if (mine.size() == 1 && theirs.size() == 1) {
      matched.emplace_back(mine[0], theirs[0]);
    } else {
      std::unordered_map<std::string, const SpecSectionPosition*> byKey;
      for (const SpecSectionPosition* p : theirs) {
        const std::string k = key(*p, target);
        if (byKey.count(k) != 0)
          throw unpairable(className);
        byKey[k] = p;
      }
      for (const SpecSectionPosition* p : mine) {
        const std::string k = key(*p, bp);
        auto it = byKey.find(k);
        if (it == byKey.end())
          throw unpairable(className);
        matched.emplace_back(p, it->second);
        byKey.erase(it);
      }
      if (!byKey.empty())
        throw unpairable(className);
    }
    const SpecClass* cls = refl.classNamed(className);
    const std::string sectionId =
        cls != nullptr && !cls->sectionId.empty() ? cls->sectionId : className;
    const std::optional<SpecSync> sync =
        cls != nullptr ? cls->syncedWith() : std::nullopt;
    for (const auto& m : matched) {
      SpecSyncPair pair;
      pair.className = className;
      pair.sectionId = sectionId;
      pair.blueprintAnchor = m.first->path;
      pair.detailAnchor = m.second->path;
      pair.detailRoot = target;
      pair.sync = sync;
      out.push_back(std::move(pair));
    }
  }
  return out;
}

} // namespace

/* ---- the set ------------------------------------------------------------- */

SpecDocumentSet::SpecDocumentSet(const SpecModel& model,
                                 std::vector<SpecNamedDocument> documents)
    : model_(&model) {
  const SpecReflection refl(model);
  blueprintRoot_ = computeBlueprintRoot(refl);
  pairs_ = computePairs(refl, blueprintRoot_);
  for (SpecNamedDocument& d : documents)
    put(d.first, std::move(d.second));
}

SpecDocumentSet
SpecDocumentSet::fromFragments(const SpecModel& model,
                               std::vector<SpecNamedDocument> fragments) {
  const SpecReflection refl(model);
  std::unordered_map<std::string, SpecAssemblyFragments> byRoot;
  std::vector<std::string> rootOrder;
  for (SpecNamedDocument& f : fragments) {
    const std::vector<std::string> roots = populatedRoots(refl, f.second);
    if (roots.size() != 1) {
      const bool none = roots.empty();
      throw SpecDocumentSetError(
          none ? SpecDocumentSetRefusal::NoRoot
               : SpecDocumentSetRefusal::TwoRoots,
          {f.first},
          f.first + " populates " +
              (none ? std::string("no root") : join(roots, " and ")));
    }
    if (byRoot.count(roots[0]) == 0)
      rootOrder.push_back(roots[0]);
    byRoot[roots[0]].emplace_back(f.first, std::move(f.second));
  }
  std::vector<SpecNamedDocument> documents;
  for (const std::string& root : rootOrder) {
    SpecAssemblyFragments& group = byRoot[root];
    if (group.size() == 1) {
      documents.push_back(std::move(group[0]));
      continue;
    }
    std::vector<std::string> names;
    for (const auto& g : group)
      names.push_back(g.first);
    SpecDocumentAssembly assembly = assembleSpecDocuments(group);
    if (!assembly.document || !assembly.overlaps.empty()) {
      throw SpecDocumentSetError(SpecDocumentSetRefusal::Overlap, names,
                                 "the fragments " + join(names, ", ") +
                                     " overlap");
    }
    documents.emplace_back(names[0], std::move(*assembly.document));
  }
  return SpecDocumentSet(model, std::move(documents));
}

SpecDocumentSet SpecDocumentSet::load(const SpecModel& model,
                                      const std::vector<std::string>& files) {
  std::map<std::string, std::unique_ptr<SomMetaTree>> trees;
  std::vector<SpecNamedDocument> fragments;
  for (const std::string& file : files) {
    std::ifstream in(file, std::ios::binary);
    if (!in) {
      throw SpecDocumentSetLoadError(SpecDocumentSetLoadError::Kind::Read, file,
                                     "cannot open the file");
    }
    std::ostringstream ss;
    ss << in.rdbuf();
    const std::string text = ss.str();
    std::string normalized = file;
    std::replace(normalized.begin(), normalized.end(), '\\', '/');
    const std::size_t slash = normalized.rfind('/');
    const std::string name =
        slash == std::string::npos ? normalized : normalized.substr(slash + 1);
    const bool markdown =
        file.size() >= 3 && file.compare(file.size() - 3, 3, ".md") == 0;
    if (markdown) {
      fragments.emplace_back(name,
                             SpecDocument::fromMarkdown(text, model).document);
      continue;
    }
    // The root key `<SECTIONID> <Type>:` names the tree to decode with.
    const SpecRoot* root = nullptr;
    for (const SpecRoot& r : model.roots) {
      const std::string key = r.sectionId + " " + r.type + ":";
      for (const std::string& line : splitOn(text, '\n')) {
        std::size_t b = 0;
        while (b < line.size() &&
               (line[b] == ' ' || line[b] == '\t' || line[b] == '\r')) {
          b++;
        }
        if (line.compare(b, key.size(), key) == 0) {
          root = &r;
          break;
        }
      }
      if (root != nullptr)
        break;
    }
    if (root == nullptr) {
      throw SpecDocumentSetLoadError(
          SpecDocumentSetError(SpecDocumentSetRefusal::NoRoot, {name},
                               name + " names no root of the model"));
    }
    if (trees.count(root->type) == 0) {
      std::string err;
      std::unique_ptr<SomMetaTree> tree =
          somBuildMetaTree(model, root->type, &err);
      if (tree == nullptr) {
        throw SpecDocumentSetLoadError(SpecDocumentSetLoadError::Kind::Decode,
                                       file, err);
      }
      trees[root->type] = std::move(tree);
    }
    std::string err;
    std::optional<SpecDocument> doc =
        SpecDocument::fromYaml(text, *trees[root->type], &err);
    if (!doc) {
      throw SpecDocumentSetLoadError(SpecDocumentSetLoadError::Kind::Decode,
                                     file, err);
    }
    fragments.emplace_back(name, std::move(*doc));
  }
  try {
    return fromFragments(model, std::move(fragments));
  } catch (const SpecDocumentSetError& e) {
    throw SpecDocumentSetLoadError(e);
  }
}

const SpecDocument* SpecDocumentSet::blueprint() const {
  if (blueprintRoot_.empty())
    return nullptr;
  return document(blueprintRoot_);
}

const SpecDocument*
SpecDocumentSet::document(const std::string& rootType) const {
  const std::optional<std::string> n = nameOf(rootType);
  return n ? get(*n) : nullptr;
}

std::optional<std::string>
SpecDocumentSet::typeOf(const std::string& rootType) const {
  if (rootType.empty())
    return std::nullopt;
  for (const SpecRoot& r : model_->roots) {
    if (r.type == rootType || r.sectionId == rootType)
      return r.type;
  }
  return std::nullopt;
}

std::optional<std::string>
SpecDocumentSet::nameOf(const std::string& rootType) const {
  const std::optional<std::string> t = typeOf(rootType);
  if (!t)
    return std::nullopt;
  for (const std::string& n : order_) {
    auto it = rootOf_.find(n);
    if (it != rootOf_.end() && it->second == *t)
      return n;
  }
  return std::nullopt;
}

bool SpecDocumentSet::hasRoot(const std::string& type) const {
  for (const auto& kv : rootOf_) {
    if (kv.second == type)
      return true;
  }
  return false;
}

std::vector<std::string> SpecDocumentSet::roots() const {
  std::vector<std::string> out;
  for (const SpecRoot& r : model_->roots) {
    if (hasRoot(r.type))
      out.push_back(r.type);
  }
  return out;
}

std::vector<std::string> SpecDocumentSet::names() const {
  std::vector<std::string> out;
  for (const std::string& r : roots()) {
    if (const std::optional<std::string> n = nameOf(r))
      out.push_back(*n);
  }
  return out;
}

std::vector<std::string> SpecDocumentSet::missingRoots() const {
  std::vector<std::string> out;
  for (const SpecRoot& r : model_->roots) {
    bool named = false;
    for (const SpecSyncPair& p : pairs_) {
      if (p.detailRoot == r.type)
        named = true;
    }
    if (named && !hasRoot(r.type))
      out.push_back(r.type);
  }
  return out;
}

void SpecDocumentSet::put(const std::string& name, SpecDocument document) {
  const SpecReflection refl(*model_);
  const std::vector<std::string> roots = populatedRoots(refl, document);
  if (roots.empty()) {
    throw SpecDocumentSetError(SpecDocumentSetRefusal::NoRoot, {name},
                               name + " populates no root");
  }
  if (roots.size() > 1) {
    throw SpecDocumentSetError(SpecDocumentSetRefusal::TwoRoots, {name},
                               name + " populates " + join(roots, " and "));
  }
  const std::string& root = roots[0];
  const SpecClass* cls = refl.classNamed(root);
  if (cls != nullptr && cls->isCodeSpecsProjection()) {
    throw SpecDocumentSetError(
        SpecDocumentSetRefusal::Projection, {name},
        name + " is the CodeSpecs projection, which is no specification");
  }
  for (const std::string& other : order_) {
    auto it = rootOf_.find(other);
    if (it != rootOf_.end() && it->second == root && other != name) {
      throw SpecDocumentSetError(
          SpecDocumentSetRefusal::SameRoot, {other, name},
          other + " and " + name + " both populate " + root);
    }
  }
  if (documents_.count(name) == 0)
    order_.push_back(name);
  documents_[name] = std::move(document);
  rootOf_[name] = root;
}

void SpecDocumentSet::replace(const std::string& name, SpecDocument document) {
  auto it = documents_.find(name);
  if (it != documents_.end())
    it->second = std::move(document);
}

const SpecDocument* SpecDocumentSet::get(const std::string& name) const {
  auto it = documents_.find(name);
  return it == documents_.end() ? nullptr : &it->second;
}

SpecDocument* SpecDocumentSet::getMut(const std::string& name) {
  auto it = documents_.find(name);
  return it == documents_.end() ? nullptr : &it->second;
}

std::string SpecDocumentSet::rootOf(const std::string& name) const {
  auto it = rootOf_.find(name);
  return it == rootOf_.end() ? std::string() : it->second;
}

/* ---- findings and the report --------------------------------------------- */

std::string SpecSyncPlace::toJson() const {
  std::string b = "{\"root\":" + jstr(root) + ",\"path\":" + jstr(path) +
                  ",\"document\":" + (document ? jstr(*document) : "null");
  if (!field.empty())
    b += ",\"field\":" + jstr(field);
  if (value)
    b += ",\"value\":" + jstr(*value);
  b += std::string(",\"pendingMarks\":") + (pendingMarks ? "true" : "false");
  return b + "}";
}

bool SpecSyncPlace::operator==(const SpecSyncPlace& o) const {
  return document == o.document && root == o.root && path == o.path &&
         field == o.field && value == o.value && pendingMarks == o.pendingMarks;
}

std::string SpecSyncFinding::toJson() const {
  return std::string("{\"code\":") + jstr(specSyncCodeName(code)) +
         ",\"pair\":" + jstr(pair) + ",\"blueprint\":" + blueprint.toJson() +
         ",\"detail\":" + detail.toJson() +
         ",\"holder\":" + jstr(specSyncHolderName(holder)) +
         ",\"resolution\":" + jstr(specSyncResolutionName(resolution)) +
         ",\"message\":" + jstr(message) +
         ",\"info\":" + (isInfo() ? "true" : "false") + "}";
}

std::vector<std::pair<SpecSyncCode, std::size_t>>
SpecSyncReport::countsByCode() const {
  std::vector<std::pair<SpecSyncCode, std::size_t>> out;
  for (SpecSyncCode c : specSyncCodes()) {
    std::size_t n = 0;
    for (const SpecSyncFinding& f : findings) {
      if (f.code == c)
        n++;
    }
    if (n > 0)
      out.emplace_back(c, n);
  }
  return out;
}

std::vector<std::pair<SpecSyncResolution, std::size_t>>
SpecSyncReport::countsByResolution() const {
  std::vector<std::pair<SpecSyncResolution, std::size_t>> out;
  for (SpecSyncResolution r : specSyncResolutions()) {
    std::size_t n = 0;
    for (const SpecSyncFinding& f : findings) {
      if (f.resolution == r)
        n++;
    }
    if (n > 0)
      out.emplace_back(r, n);
  }
  return out;
}

bool SpecSyncReport::clean() const {
  for (const SpecSyncFinding& f : findings) {
    if (!f.isInfo())
      return false;
  }
  return true;
}

std::string SpecSyncReport::countsByCodeJson() const {
  std::string b = "[";
  bool first = true;
  for (const auto& c : countsByCode()) {
    if (!first)
      b += ",";
    first = false;
    b += "[" + jstr(specSyncCodeName(c.first)) + "," +
         std::to_string(c.second) + "]";
  }
  return b + "]";
}

std::string SpecSyncReport::countsByResolutionJson() const {
  std::string b = "[";
  bool first = true;
  for (const auto& r : countsByResolution()) {
    if (!first)
      b += ",";
    first = false;
    b += "[" + jstr(specSyncResolutionName(r.first)) + "," +
         std::to_string(r.second) + "]";
  }
  return b + "]";
}

std::string SpecSyncReport::toJson() const {
  std::string b = "{\"findings\":[";
  for (std::size_t i = 0; i < findings.size(); i++) {
    if (i > 0)
      b += ",";
    b += findings[i].toJson();
  }
  b += "],\"documentFindings\":[";
  for (std::size_t i = 0; i < documentFindings.size(); i++) {
    if (i > 0)
      b += ",";
    b += "[" + jstr(documentFindings[i].name) + "," +
         specValidationErrorsJson(documentFindings[i].errors) + "]";
  }
  b += "],\"notStarted\":" + jstrs(notStarted) +
       ",\"notStartedPairs\":" + jstrs(notStartedPairs) +
       ",\"countsByCode\":" + countsByCodeJson() +
       ",\"countsByResolution\":" + countsByResolutionJson() +
       ",\"clean\":" + (clean() ? "true" : "false") + "}";
  return b;
}

std::optional<std::set<std::string>>
specSetPairScope(const std::optional<std::vector<std::string>>& pairs) {
  if (!pairs)
    return std::nullopt;
  return std::set<std::string>(pairs->begin(), pairs->end());
}

SpecSyncReport
syncReport(const SpecDocumentSet& set,
           const std::optional<std::vector<std::string>>& pairs) {
  const std::optional<std::set<std::string>> scope = specSetPairScope(pairs);
  SpecSetCheck c(set);
  std::size_t index = 0;
  for (const SpecSyncPair& p : set.pairs()) {
    if (!scope || scope->count(p.sectionId) != 0)
      c.comparePair(p, index);
    index++;
  }
  c.compareLinkRows(scope ? &*scope : nullptr, index++);
  c.crossChecks(scope ? &*scope : nullptr, index);
  if (!scope) {
    c.pendingScan(index + 1);
    c.derivedScan(index + 2);
  }
  c.sortOut();
  SpecSyncReport r;
  for (const std::string& name : set.names()) {
    const SpecDocument& doc = *set.get(name);
    SpecDocumentFindings f;
    f.name = name;
    f.errors = validateDocument(set.model(), doc);
    r.documentFindings.push_back(std::move(f));
  }
  for (SpecSetFound& o : c.out)
    r.findings.push_back(std::move(o.finding));
  r.notStarted = set.missingRoots();
  r.notStartedPairs = std::move(c.notStartedPairs);
  return r;
}

/* ---- the comparison helpers ---------------------------------------------- */

namespace {

/* `^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?$`, any case. */
bool setIsFloatText(const std::string& t) {
  std::size_t i = 0;
  const std::size_t n = t.size();
  auto digit = [](char c) { return c >= '0' && c <= '9'; };
  if (i < n && (t[i] == '+' || t[i] == '-'))
    i++;
  const std::size_t intStart = i;
  while (i < n && digit(t[i]))
    i++;
  if (i > intStart) {
    if (i < n && t[i] == '.') {
      i++;
      while (i < n && digit(t[i]))
        i++;
    }
  } else {
    if (i >= n || t[i] != '.')
      return false;
    i++;
    const std::size_t fracStart = i;
    while (i < n && digit(t[i]))
      i++;
    if (i == fracStart)
      return false;
  }
  if (i < n && (t[i] == 'e' || t[i] == 'E')) {
    i++;
    if (i < n && (t[i] == '+' || t[i] == '-'))
      i++;
    const std::size_t expStart = i;
    while (i < n && digit(t[i]))
      i++;
    if (i == expStart)
      return false;
  }
  return i == n;
}

/* Dart's `num.tryParse`: decimal, hex, `Infinity` and `NaN`. */
std::optional<double> setNumTryParse(const std::string& text) {
  const std::string t = trimmed(text);
  if (setIsFloatText(t)) {
    const std::string normalized = !t.empty() && t.back() == '.' ? t + "0" : t;
    return std::strtod(normalized.c_str(), nullptr);
  }
  bool neg = false;
  std::string body = t;
  if (!t.empty() && (t[0] == '-' || t[0] == '+')) {
    neg = t[0] == '-';
    body = t.substr(1);
  }
  if (body.size() > 2 && body[0] == '0' && (body[1] == 'x' || body[1] == 'X')) {
    bool hex = true;
    for (std::size_t i = 2; i < body.size(); i++) {
      const char c = body[i];
      if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') ||
            (c >= 'A' && c <= 'F'))) {
        hex = false;
      }
    }
    if (hex) {
      if (body.size() - 2 > 16)
        return std::nullopt;
      const double n =
          static_cast<double>(std::strtoull(body.c_str() + 2, nullptr, 16));
      return neg ? -n : n;
    }
  }
  if (body == "NaN")
    return std::numeric_limits<double>::quiet_NaN();
  if (body == "Infinity") {
    return neg ? -std::numeric_limits<double>::infinity()
               : std::numeric_limits<double>::infinity();
  }
  return std::nullopt;
}

std::string lower(const std::string& s) {
  std::string out = s;
  for (char& c : out) {
    if (c >= 'A' && c <= 'Z')
      c = static_cast<char>(c - 'A' + 'a');
  }
  return out;
}

} // namespace

std::string specSetReviewed(const std::string& raw) {
  return trimmed(applyInlineMarksText(raw, false));
}

bool specSetIsPending(const std::string& raw) {
  return applyInlineMarksText(raw, true) != applyInlineMarksText(raw, false);
}

bool specSetSameTyped(const std::string& a, const std::string& b,
                      const FormFieldSpec* spec) {
  const std::string type = spec != nullptr ? spec->type : std::string();
  if (type == "int" || type == "double" || type == "num") {
    const std::optional<double> x = setNumTryParse(a);
    const std::optional<double> y = setNumTryParse(b);
    if (x && y)
      return *x == *y;
  } else if (type == "bool") {
    return lower(a) == lower(b);
  }
  return a == b;
}

std::string specSetStripKind(const std::string& key) {
  std::string k = key.size() > 2 && key[1] == ':' ? key.substr(2) : key;
  const std::size_t h = k.find('#');
  return h == std::string::npos ? k : k.substr(0, h);
}

std::string specSetEffectiveItemId(const SpecReflection& refl,
                                   const SpecDocument& doc,
                                   const std::string& itemPath) {
  if (const std::string* stored = doc.itemSectionIdOpt(itemPath))
    return *stored;
  const std::string lst = listOfItem(itemPath);
  std::string pattern;
  const std::size_t slash = lst.rfind('/');
  std::string stem = slash == std::string::npos ? lst : lst.substr(slash + 1);
  const std::optional<SpecResolution> r = refl.resolve(lst);
  if (r && r->field != nullptr) {
    pattern = r->field->sectionIdPattern;
    stem = r->field->name;
  }
  long long position = 0;
  const std::vector<std::string> items = doc.listItems(lst);
  for (std::size_t i = 0; i < items.size(); i++) {
    if (items[i] == itemPath) {
      position = static_cast<long long>(i) + 1;
      break;
    }
  }
  return effectiveListItemSectionId(nullptr, pattern, position, stem);
}

std::string specSetGetValue(const SpecDocument& doc, const std::string& path,
                            const std::string& field) {
  if (field == kSpecHeadlineField)
    return doc.headline(path);
  if (field.empty())
    return doc.content(path);
  return doc.formField(path, field);
}

void specSetSetValue(SpecDocument& doc, const std::string& path,
                     const std::string& field, const std::string& value) {
  if (field == kSpecHeadlineField) {
    doc.setHeadline(path, value);
  } else if (field.empty()) {
    doc.setContent(path, value);
  } else {
    doc.setFormField(path, field, value);
  }
}

std::string specSetAddItem(SpecDocument& doc, const std::string& lst,
                           const std::optional<std::string>& id) {
  if (!id)
    return doc.addListItem(lst);
  return doc.addListItemWithSectionId(lst, *id);
}

/* ---- the global rename --------------------------------------------------- */

SpecRenameError::SpecRenameError(std::vector<std::string> documents_,
                                 std::string message_)
    : documents(std::move(documents_)), message(std::move(message_)) {
  what_ = "SpecRenameError: " + message;
}

std::string SpecRenameChange::toJson() const {
  std::string b = "{\"document\":" + jstr(document) +
                  ",\"path\":" + jstr(path);
  if (!field.empty())
    b += ",\"field\":" + jstr(field);
  return b + ",\"kind\":" + jstr(kind) + ",\"old\":" + jstr(oldValue) +
         ",\"new\":" + jstr(newValue) + "}";
}

namespace {

std::vector<std::string> allItems(const SpecDocument& doc) {
  std::vector<std::string> out;
  for (const std::string& lst : doc.listPaths()) {
    for (const std::string& item : doc.listItems(lst))
      out.push_back(item);
  }
  return out;
}

/* Whether `c` belongs to an id (letters, digits, hyphens). */
bool idByte(char c) {
  return c == '-' || (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') ||
         (c >= 'A' && c <= 'Z');
}

/* Every whole-token occurrence of `from` in `v` replaced with `to` (no letter,
 * digit or hyphen on either side); unset when there is none. */
std::optional<std::string> replaceToken(const std::string& v,
                                        const std::string& from,
                                        const std::string& to) {
  if (from.empty())
    return std::nullopt;
  std::string out;
  out.reserve(v.size());
  bool found = false;
  std::size_t i = 0;
  while (i < v.size()) {
    if (v.compare(i, from.size(), from) == 0 && (i == 0 || !idByte(v[i - 1])) &&
        (i + from.size() >= v.size() || !idByte(v[i + from.size()]))) {
      out += to;
      i += from.size();
      found = true;
      continue;
    }
    out.push_back(v[i]);
    i++;
  }
  if (!found)
    return std::nullopt;
  return out;
}

} // namespace

std::vector<SpecRenameChange>
renameId(SpecDocumentSet& set, const std::string& from, const std::string& to) {
  const SpecReflection refl(set.model());
  const std::vector<std::string> names = set.names();
  // The effective ids, read before anything changes.
  std::map<std::pair<std::string, std::string>, std::string> ids;
  std::vector<std::string> holders;
  for (const std::string& name : names) {
    const SpecDocument& doc = *set.get(name);
    bool holds = false;
    for (const std::string& item : allItems(doc)) {
      const std::string id = specSetEffectiveItemId(refl, doc, item);
      holds = holds || id == to;
      ids[{name, item}] = id;
    }
    if (holds)
      holders.push_back(name);
  }
  if (!holders.empty()) {
    throw SpecRenameError(holders,
                          to + " is already an id in " + join(holders, ", "));
  }
  std::vector<SpecRenameChange> changes;
  for (const std::string& name : names) {
    SpecDocument* doc = set.getMut(name);
    if (doc == nullptr)
      continue;
    for (const std::string& item : allItems(*doc)) {
      auto it = ids.find({name, item});
      if (it == ids.end() || it->second != from)
        continue;
      try {
        doc->setItemSectionId(item, to);
      } catch (const SomSectionIdError&) {
        return changes;
      }
      changes.push_back({name, item, "sectionId", from, to, ""});
    }
    for (const std::string& p : doc->contentPaths()) {
      const std::string v = doc->content(p);
      if (const std::optional<std::string> replaced =
              replaceToken(v, from, to)) {
        // An embedded member's YAML is kept canonical (SOM §11.3 rule 7).
        const std::optional<std::string> canonical =
            embeddedCanonicalText(set.model(), p, *replaced);
        const std::string n = canonical ? *canonical : *replaced;
        doc->setContent(p, n);
        changes.push_back({name, p, "value", v, n, ""});
      }
    }
    for (const std::string& p : doc->formPaths()) {
      for (const std::string& f : doc->formFieldNames(p)) {
        const std::string v = doc->formField(p, f);
        if (const std::optional<std::string> n = replaceToken(v, from, to)) {
          doc->setFormField(p, f, *n);
          changes.push_back({name, p, "value", v, *n, f});
        }
      }
    }
  }
  return changes;
}

/* ---- small shared writers ------------------------------------------------ */

std::string
specValidationErrorsJson(const std::vector<SpecValidationError>& errors) {
  std::string b = "[";
  for (std::size_t i = 0; i < errors.size(); i++) {
    if (i > 0)
      b += ",";
    b += "{\"path\":" + jstr(errors[i].path) +
         ",\"code\":" + jstr(errors[i].code) +
         ",\"message\":" + jstr(errors[i].message) + "}";
  }
  return b + "]";
}

std::string specDocumentStoresJson(const SpecDocument& doc) {
  return documentJsonToCanonicalJson(doc.toJson());
}

} // namespace som
