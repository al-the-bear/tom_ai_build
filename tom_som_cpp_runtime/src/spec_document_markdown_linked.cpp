/* spec_document_markdown_linked — navigation between linked places of a
 * rendition (SOM §11.2 qualified anchors, SOM §11.11 the `linked` marker), a
 * port of the C runtime's `spec_document_markdown_linked.c` (the Rust
 * runtime's `spec_document_markdown_linked.rs`, itself a port of the Go,
 * Python, JavaScript, TypeScript and Dart runtimes'
 * `spec_document_markdown_linked`).
 *
 * Both are written from the model and the document's own values, and nothing
 * of either is stored: the parser removes the anchors and the marker.
 * Internal to the Markdown codec (spec_document_markdown_internal.hpp). */
#include <algorithm>
#include <string>
#include <utility>
#include <vector>

#include "spec_document_markdown_internal.hpp"
#include "spec_links_validator.hpp"
#include "spec_notation.hpp"
#include "spec_paths.hpp"
#include "spec_section_id.hpp"
#include "spec_text_pattern.hpp"

namespace som {
namespace mdi {
namespace {

/* `path` cut before its first `<list>-*` segment: that list's path. */
std::string cutPattern(const std::string& path) {
  const std::size_t i = path.find("-*");
  return i == std::string::npos ? path : path.substr(0, i);
}

/* An item pattern's list pattern (`a/L-*` -> `a/L`). */
std::string listPatternOf(const std::string& itemPattern) {
  const std::size_t n = itemPattern.size();
  if (n >= 2 && itemPattern.compare(n - 2, 2, "-*") == 0) {
    return itemPattern.substr(0, n - 2);
  }
  return itemPattern;
}

void addUnique(std::vector<std::string>& out, const std::string& v) {
  if (std::find(out.begin(), out.end(), v) == out.end())
    out.push_back(v);
}

/* The `@SectionIdPattern` of a list's items: the list's, else its element's. */
std::string itemPatternOf(const SomMetaNode& listNode) {
  if (!listNode.sectionIdPattern.empty())
    return listNode.sectionIdPattern;
  return listNode.elementNode != nullptr
             ? listNode.elementNode->sectionIdPattern
             : std::string();
}

/* The stem of a pattern-less list's item ids: its member name, else its
 * segment. */
std::string memberStemOf(const SomMetaNode& listNode) {
  return !listNode.memberName.empty() ? listNode.memberName
                                      : listNode.segment();
}

/* The part of `path` before its last `/` (the whole path without one). */
std::string ownerOf(const std::string& path) {
  const std::size_t i = path.rfind('/');
  return i == std::string::npos ? path : path.substr(0, i);
}

/* The section id of a root, else its type: its path segment and its name. */
const std::string& rootName(const SpecRoot& root) {
  return root.sectionId.empty() ? root.type : root.sectionId;
}

bool startsWith(const std::string& s, const std::string& prefix) {
  return s.compare(0, prefix.size(), prefix) == 0;
}

std::vector<std::string> splitOn(const std::string& s, char sep) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    const std::size_t at = s.find(sep, from);
    out.push_back(s.substr(from, at == std::string::npos ? std::string::npos
                                                         : at - from));
    if (at == std::string::npos)
      return out;
    from = at + 1;
  }
}

std::string joinWith(const std::vector<std::string>& parts, const char* sep) {
  std::string out;
  for (std::size_t i = 0; i < parts.size(); i++) {
    if (i > 0)
      out += sep;
    out += parts[i];
  }
  return out;
}

bool isBlank(const std::string& s) {
  for (char ch : s) {
    if (ch != ' ' && ch != '\t' && ch != '\r' && ch != '\n' && ch != '\f' &&
        ch != '\v') {
      return false;
    }
  }
  return true;
}

std::string trimmed(const std::string& s) {
  std::size_t a = 0, b = s.size();
  auto ws = [](char ch) {
    return ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' || ch == '\f' ||
           ch == '\v';
  };
  while (a < b && ws(s[a]))
    a++;
  while (b > a && ws(s[b - 1]))
    b--;
  return s.substr(a, b - a);
}

} // namespace

MdNav::MdNav(const SpecModel& model, const SpecRoot& root,
             const SomMetaTree& tree)
    : model_(&model), root_(&root), tree_(&tree) {}

/* ---- anchors ------------------------------------------------------------- */

/* The heading id of the item at `itemPath` of `listNode` in `d` (null: no
 * document), as the emitter writes it. */
std::string MdNav::itemId(const SpecDocument* d, const SomMetaNode& listNode,
                          const std::string& itemPath) const {
  const std::size_t slash = itemPath.rfind('/');
  const std::size_t from = slash == std::string::npos ? 0 : slash + 1;
  const std::string seg = itemPath.substr(from);
  std::string base;
  long long seq = 0;
  if (!specSplitListItemSegment(seg, &base, &seq)) {
    base = seg;
    seq = 0;
  }
  const std::string listPath = itemPath.substr(0, from) + base;
  long long pos = 0;
  const std::string* stored = nullptr;
  if (d != nullptr) {
    if (const std::vector<std::string>* items = d->listItemsPtr(listPath)) {
      for (std::size_t i = 0; i < items->size(); i++) {
        if ((*items)[i] == itemPath) {
          pos = (long long)i + 1;
          break;
        }
      }
    }
    stored = d->itemSectionIdOpt(itemPath);
  }
  if (pos == 0)
    pos = seq > 0 ? seq : 0;
  return effectiveListItemSectionId(stored, itemPatternOf(listNode), pos,
                                    memberStemOf(listNode));
}

std::shared_ptr<const MdWalk> MdNav::walk(MdCodec& c, const std::string& path,
                                          const SomMetaTree* other,
                                          const std::vector<std::string>& ids) {
  const bool cacheable = other == nullptr && ids.empty();
  if (cacheable) {
    auto hit = walks_.find(path);
    if (hit != walks_.end())
      return hit->second;
  }
  const SpecDocument* d = other == nullptr ? &c.doc() : nullptr;
  const SomMetaTree& t = other != nullptr ? *other : *tree_;
  std::size_t next = 0;
  const std::vector<std::string> segs = splitOn(path, '/');
  const SomMetaNode* node = t.root();
  std::string cur = segs[0];
  std::string pattern = segs[0];
  auto w = std::make_shared<MdWalk>();
  w->anchor = node->segment();
  w->headingId = node->segment();
  w->headingPath = cur;
  std::optional<std::vector<std::string>> scope;
  std::optional<std::string> section = node->segment();
  const SomMetaNode* reached = node;
  for (std::size_t i = 1; i < segs.size(); i++) {
    const std::string& seg = segs[i];
    if (const SomMetaNode* child = node->childBySegment(seg)) {
      cur += "/" + seg;
      pattern += "/" + seg;
      node = child;
      reached = child;
      if (mdIsTransparentSection(c, *child) || mdIsTransparentValue(*child)) {
        continue;
      }
      const std::string id = mdHeadingIdOf(c, *child);
      const bool container = std::string(child->kind) == kSomMetaKindList;
      const AnchorKind kind = container                 ? AnchorKind::kContainer
                              : mdIsCopyNode(c, *child) ? AnchorKind::kCopy
                                                        : AnchorKind::kPlain;
      auto q = mdQualifyAnchor(scope, section, id, kind);
      w->anchor = q.first;
      scope = q.second;
      w->headingId = id;
      w->headingPath = cur;
      if (!container)
        section = id;
      continue;
    }
    const bool star =
        seg.size() >= 2 && seg.compare(seg.size() - 2, 2, "-*") == 0;
    std::string base;
    long long seq = 0;
    bool hasBase = false;
    if (star) {
      base = seg.substr(0, seg.size() - 2);
      hasBase = true;
    } else {
      hasBase = specSplitListItemSegment(seg, &base, &seq);
    }
    const SomMetaNode* listNode =
        hasBase ? node->childBySegment(base) : nullptr;
    if (listNode == nullptr ||
        std::string(listNode->kind) != kSomMetaKindList) {
      reached = nullptr;
      break;
    }
    const std::string itemPath = cur + "/" + seg;
    std::string id;
    if (star) {
      if (next < ids.size())
        id = ids[next++];
    } else {
      id = itemId(d, *listNode, itemPath);
    }
    w->itemIds.push_back(id);
    auto q = mdQualifyAnchor(scope, section, id, AnchorKind::kItem);
    w->anchor = q.first;
    scope = q.second;
    w->headingId = id;
    section = id;
    cur = itemPath;
    w->headingPath = itemPath;
    pattern += "/" + base + "-*";
    const SomMetaNode* element = listNode->elementNode.get();
    node = element != nullptr ? element : listNode;
    reached = node;
    if (element == nullptr && i + 1 < segs.size()) {
      reached = nullptr;
      break;
    }
  }
  w->pattern = pattern;
  w->node = reached;
  if (cacheable)
    walks_[path] = w;
  return w;
}

std::string MdNav::anchorOf(MdCodec& c, const std::string& path) {
  return walk(c, path)->anchor;
}

/* ---- the model's links, per root ----------------------------------------- */

const SpecRoot* MdNav::rootOfType(const std::string& type) const {
  for (const SpecRoot& r : model_->roots) {
    if (r.type == type)
      return &r;
  }
  return nullptr;
}

/* Every `@SyncedWith` pair this root is a side of. */
const std::vector<MdNav::Side>& MdNav::allSides(MdCodec& c) {
  if (sides_.has_value())
    return *sides_;
  std::vector<Side> out;
  const auto& sync = c.syncPairs();
  const std::string& bp = sync.first;
  if (!bp.empty()) {
    for (const SpecSyncPair& p : sync.second) {
      if (!p.sync.has_value())
        continue;
      if (root_->type == bp) {
        const SpecRoot* other = rootOfType(p.detailRoot);
        if (other == nullptr)
          continue;
        out.push_back(
            Side{p.blueprintAnchor, other, p.detailAnchor, false, *p.sync});
      } else if (root_->type == p.detailRoot) {
        const SpecRoot* other = rootOfType(bp);
        if (other == nullptr)
          continue;
        out.push_back(
            Side{p.detailAnchor, other, p.blueprintAnchor, true, *p.sync});
      }
    }
  }
  sides_ = std::move(out);
  return *sides_;
}

/* The `@SameAs` copies of this root with their holders. */
const std::vector<SpecSameAsBinding>& MdNav::sameAsBindings() {
  if (!sameAs_.has_value())
    sameAs_ = specSameAsBindings(refl(), root_->type);
  return *sameAs_;
}

bool MdNav::underCopy(const std::string& pattern) {
  for (const SpecSameAsBinding& b : sameAsBindings()) {
    if (pattern == b.copyPath || (startsWith(pattern, b.copyPath) &&
                                  pattern.size() > b.copyPath.size() &&
                                  pattern[b.copyPath.size()] == '/')) {
      return true;
    }
  }
  return false;
}

/* The side whose shared list `listPattern` is: the innermost pair anchor
 * holding it, when the list lies directly beneath it (not below an item of
 * it), outside a copy and outside the pair's `detailOnly` places. */
const MdNav::Side* MdNav::sharedListSide(MdCodec& c,
                                         const std::string& listPattern,
                                         const std::string& concreteList) {
  if (underCopy(listPattern))
    return nullptr;
  const Side* best = nullptr;
  for (const Side& s : allSides(c)) {
    if (!startsWith(listPattern, s.mine + "/"))
      continue;
    if (best == nullptr || s.mine.size() > best->mine.size())
      best = &s;
  }
  if (best == nullptr)
    return nullptr;
  const std::string rel = listPattern.substr(best->mine.size() + 1);
  if (rel.find("-*") != std::string::npos)
    return nullptr;
  // The anchor's concrete path: the list's as long as the anchor is.
  const std::size_t depth = splitOn(best->mine, '/').size();
  const std::vector<std::string> parts = splitOn(concreteList, '/');
  const std::string anchor = joinWith(
      std::vector<std::string>(
          parts.begin(), parts.begin() + (long)std::min(depth, parts.size())),
      "/");
  const SpecReflection r = refl();
  for (const std::string& place : best->sync.detailOnly) {
    const std::optional<SpecPlaceResolution> res =
        specResolvePlaceAt(r, place, anchor);
    if (!res.has_value())
      continue;
    const std::string p = walk(c, res->path)->pattern;
    if (listPattern == p || startsWith(listPattern, p + "/"))
      return nullptr;
  }
  return best;
}

/* The `@SummaryOf` of the list member at `listPath`. */
std::optional<SpecSummaryOf>
MdNav::summaryOfList(const std::string& listPath) const {
  const std::optional<SpecResolution> r = refl().resolve(listPath);
  if (!r.has_value() || r->field == nullptr)
    return std::nullopt;
  return r->field->summaryOf();
}

/* Whether a summary names its detail elements in this document. */
bool MdNav::sameDocument(const SpecSummaryOf& s) const {
  return !s.document.has_value() || s.document->empty() ||
         *s.document == root_->type;
}

/* Detail-list pattern -> the summary lists (patterns) of this document naming
 * its elements, and the patterns in insertion order. */
void MdNav::loadDetailLists(MdCodec& c) {
  if (detailLoaded_)
    return;
  detailLoaded_ = true;
  const SpecReflection r = refl();
  const std::string seg = rootSeg();
  for (const SomMetaNode* node : tree_->allNodes()) {
    const std::string np = node->hasPath ? node->path : std::string();
    if (std::string(node->kind) != kSomMetaKindList || np.empty())
      continue;
    const std::optional<SpecSummaryOf> s = summaryOfList(np);
    if (!s.has_value() || !sameDocument(*s))
      continue;
    const std::optional<SpecPlaceResolution> res =
        specResolveLinkPlace(r, nullptr, s->detail, seg, ownerOf(np));
    if (!res.has_value())
      continue;
    const std::string key = walk(c, cutPattern(res->path))->pattern;
    if (detailLists_.find(key) == detailLists_.end())
      detailKeys_.push_back(key);
    detailLists_[key].push_back(np);
  }
}

/* ---- markable places (structural: the parser and the emitter agree) ------ */

bool MdNav::markable(MdCodec& c, const std::string& path) {
  auto hit = markables_.find(path);
  if (hit != markables_.end())
    return hit->second;
  const bool v = computeMarkable(c, path);
  markables_[path] = v;
  return v;
}

bool MdNav::computeMarkable(MdCodec& c, const std::string& path) {
  const std::shared_ptr<const MdWalk> w = walk(c, path);
  if (w->node == nullptr || w->headingPath != path)
    return false;
  const SomMetaNode& node = *w->node;
  const std::string& pattern = w->pattern;
  for (const Side& s : allSides(c)) {
    if (s.mine == pattern)
      return true;
  }
  if (const std::optional<std::string> listPath = itemListPath(path)) {
    const std::string listPattern = listPatternOf(pattern);
    if (sharedListSide(c, listPattern, *listPath) != nullptr)
      return true;
    if (summaryOfList(*listPath).has_value())
      return true;
    loadDetailLists(c);
    if (detailLists_.count(listPattern) != 0)
      return true;
  }
  if (!derivedSources(c, path, node, true, false).empty())
    return true;
  if (std::string(node.kind) == kSomMetaKindList &&
      !extractFrom(c, path).empty()) {
    return true;
  }
  for (const SpecSameAsBinding& b : sameAsBindings()) {
    if (b.copyPath == pattern || b.holderPath == pattern)
      return true;
  }
  return false;
}

std::optional<std::string> MdNav::itemListPath(const std::string& path) const {
  const std::size_t slash = path.rfind('/');
  if (slash == std::string::npos)
    return std::nullopt;
  const std::string seg = path.substr(slash + 1);
  std::string base;
  long long seq = 0;
  if (!specSplitListItemSegment(seg, &base, &seq))
    return std::nullopt;
  const std::string parent = path.substr(0, slash);
  if (const SomMetaNode* node = tree_->byPath(parent)) {
    if (node->childBySegment(seg) != nullptr)
      return std::nullopt;
  }
  const std::string listPath = parent + "/" + base;
  const SomMetaNode* listNode = tree_->byPath(listPath);
  if (listNode == nullptr || std::string(listNode->kind) != kSomMetaKindList) {
    return std::nullopt;
  }
  return listPath;
}

/* ---- the marker ---------------------------------------------------------- */

/* A link to `anchor` in `other` (null: this document), its text `id`
 * prefixed by the other root's id; the text alone when the set's link
 * targets say `other` has no such anchor, or this document's rendition has
 * none (a heading not written). */
std::string MdNav::link(MdCodec& c, const std::string& id,
                        const std::string& anchor,
                        const SpecRoot* other) const {
  if (other == nullptr)
    return referencePlaceholder(id, anchor);
  const std::string text = rootName(*other) + " " + id;
  if (!mdHasTarget(c, *other, anchor))
    return text;
  return "[" + text + "](" + mdFileOfRoot(c, *other) + "#" + anchor + ")";
}

std::vector<std::string> MdNav::entries(MdCodec& c, const std::string& path,
                                        bool sectionTable) {
  std::vector<std::string> out;
  if (!markable(c, path))
    return out;
  const std::shared_ptr<const MdWalk> w = walk(c, path);
  if (w->node == nullptr)
    return out;
  const SomMetaNode& node = *w->node;
  const std::string& pattern = w->pattern;

  // Also in (@SyncedWith).
  auto note = [](const Side& s) {
    const std::string held = s.holder ? "held here" : "held there";
    if (s.sync.heldHere.empty())
      return held;
    return held + " except " + joinWith(s.sync.heldHere, ", ");
  };
  // A counterpart the set's other document lacks: held only here.
  auto alsoIn = [&](const Side& s, const std::string& anchor) {
    if (mdLacksTarget(c, *s.other, anchor))
      return "Held only here, not in " + rootName(*s.other);
    return "Also in " + link(c, w->headingId, anchor, s.other) + ", " + note(s);
  };
  for (const Side& s : allSides(c)) {
    if (s.mine != pattern)
      continue;
    std::string err;
    const SomMetaTree* otherTree = c.treeFor(s.other->type, &err);
    if (otherTree == nullptr)
      continue;
    const std::shared_ptr<const MdWalk> there =
        walk(c, s.theirs, otherTree, w->itemIds);
    out.push_back(alsoIn(s, there->anchor));
  }
  if (const std::optional<std::string> listPath = itemListPath(path)) {
    const std::string listPattern = listPatternOf(pattern);
    if (const Side* side = sharedListSide(c, listPattern, *listPath)) {
      std::string err;
      if (const SomMetaTree* otherTree = c.treeFor(side->other->type, &err)) {
        const std::string rel = listPattern.substr(side->mine.size());
        const std::shared_ptr<const MdWalk> there =
            walk(c, side->theirs + rel + "-*", otherTree, w->itemIds);
        out.push_back(alsoIn(*side, there->anchor));
      }
    }

    // Summary of (@SummaryOf on the list).
    if (const std::optional<SpecSummaryOf> summary = summaryOfList(*listPath)) {
      std::vector<std::string> links;
      for (const SummaryTarget& t :
           summaryTargets(c, path, *listPath, w->headingId, *summary)) {
        links.push_back(link(c, t.id, t.anchor, t.other));
      }
      if (!links.empty())
        out.push_back("Summary of " + joinWith(links, ", "));
    }

    // Summarised in: the summary elements of this document naming it.
    const auto& named = summaryLinks(c);
    auto it = named.find(*listPath + "#" + w->headingId);
    if (it != named.end())
      out.push_back("Summarised in " + joinWith(it->second, ", "));
  }

  // Derived from.
  const std::vector<DerivedSource> derived =
      derivedSources(c, path, node, false, sectionTable);
  if (!derived.empty()) {
    std::vector<std::string> dlinks;
    std::vector<std::string> fields;
    for (const DerivedSource& d : derived) {
      if (!d.link.empty())
        addUnique(dlinks, d.link);
      if (!d.field.empty())
        addUnique(fields, d.field);
    }
    if (!dlinks.empty()) {
      std::string entry = "Derived from " + joinWith(dlinks, ", ");
      if (!fields.empty())
        entry += ": " + joinWith(fields, ", ");
      out.push_back(entry);
    }
  }

  // Extracted from (@ExtractsLinks, generate).
  if (std::string(node.kind) == kSomMetaKindList) {
    const std::vector<std::string> from = extractFrom(c, path);
    if (!from.empty())
      out.push_back("Extracted from " + joinWith(from, ", "));
  }

  // Copy of / Copied to (@SameAs).
  for (const SpecSameAsBinding& b : sameAsBindings()) {
    if (b.copyPath != pattern || b.holderPath.empty())
      continue;
    const std::shared_ptr<const MdWalk> h =
        walk(c, b.holderPath, nullptr, w->itemIds);
    out.push_back("Copy of " + link(c, h->headingId, h->anchor, nullptr) +
                  ", edit it there");
  }
  std::vector<std::string> copies;
  for (const SpecSameAsBinding& b : sameAsBindings()) {
    if (b.holderPath != pattern)
      continue;
    const std::shared_ptr<const MdWalk> cw =
        walk(c, b.copyPath, nullptr, w->itemIds);
    copies.push_back(link(c, cw->headingId, cw->anchor, nullptr));
  }
  if (!copies.empty())
    out.push_back("Copied to " + joinWith(copies, ", "));
  return out;
}

/* `<detail list path>#<element id>` -> the links to the summary elements of
 * this document naming that element, in document order. */
const std::map<std::string, std::vector<std::string>>&
MdNav::summaryLinks(MdCodec& c) {
  if (summaryMap_.has_value())
    return *summaryMap_;
  std::map<std::string, std::vector<std::string>> out;
  loadDetailLists(c);
  std::vector<std::string> summaries;
  for (const std::string& k : detailKeys_) {
    for (const std::string& l : detailLists_[k])
      addUnique(summaries, l);
  }
  const SpecDocument& doc = c.doc();
  const SpecReflection r = refl();
  const std::string seg = rootSeg();
  for (const std::string& summaryList : summaries) {
    for (const std::string& concrete : specExpandPattern(doc, summaryList)) {
      const std::optional<SpecSummaryOf> s = summaryOfList(concrete);
      if (!s.has_value())
        continue;
      const std::optional<SpecPlaceResolution> res =
          specResolveLinkPlace(r, &doc, s->detail, seg, ownerOf(concrete));
      if (!res.has_value())
        continue;
      const std::string detail = cutPattern(res->path);
      for (const std::string& e : doc.listItems(concrete)) {
        const std::shared_ptr<const MdWalk> ew = walk(c, e);
        for (const std::string& id : summaryIds(c, e, *s, ew->headingId)) {
          addUnique(out[detail + "#" + id],
                    link(c, ew->headingId, ew->anchor, nullptr));
        }
      }
    }
  }
  summaryMap_ = std::move(out);
  return *summaryMap_;
}

/* The ids summary element `element` names: its `match` field's ids, else its
 * own `ownId`. */
std::vector<std::string> MdNav::summaryIds(MdCodec& c,
                                           const std::string& element,
                                           const SpecSummaryOf& s,
                                           const std::string& ownId) {
  if (!s.match.has_value() || s.match->empty())
    return {ownId};
  const std::optional<SpecPlaceResolution> r =
      specResolvePlaceAt(refl(), *s.match, element);
  if (!r.has_value() || r->field().empty())
    return {};
  const std::string* raw = c.doc().formFieldOpt(r->path, r->field());
  if (raw == nullptr)
    return {};
  std::vector<std::string> out;
  for (const std::string& part : splitOn(*raw, ',')) {
    const std::string id = trimmed(part);
    if (!id.empty())
      out.push_back(id);
  }
  return out;
}

/* The detail elements summary element `element` of `listPath` names. */
std::vector<MdNav::SummaryTarget>
MdNav::summaryTargets(MdCodec& c, const std::string& element,
                      const std::string& listPath, const std::string& ownId,
                      const SpecSummaryOf& s) {
  std::vector<SummaryTarget> out;
  const std::vector<std::string> ids = summaryIds(c, element, s, ownId);
  if (ids.empty())
    return out;
  const std::string owner = ownerOf(listPath);
  const SpecReflection r = refl();
  if (sameDocument(s)) {
    const std::optional<SpecPlaceResolution> res =
        specResolveLinkPlace(r, &c.doc(), s.detail, rootSeg(), owner);
    if (!res.has_value())
      return out;
    const std::string list = cutPattern(res->path) + "-*";
    for (const std::string& id : ids) {
      out.push_back(
          SummaryTarget{id, walk(c, list, nullptr, {id})->anchor, nullptr});
    }
    return out;
  }
  const SpecRoot* other = rootOfType(*s.document);
  if (other == nullptr)
    return out;
  const std::string otherSeg = SpecReflection::rootSegment(*other);
  const std::optional<SpecPlaceResolution> res =
      specResolveLinkPlace(r, nullptr, s.detail, otherSeg, otherSeg);
  std::string err;
  const SomMetaTree* otherTree = c.treeFor(other->type, &err);
  for (const std::string& id : ids) {
    std::string anchor = id;
    if (res.has_value() && otherTree != nullptr &&
        res->path.find("-*") == std::string::npos) {
      // The other tree is walked as a pattern: its document is not here, so
      // the id is what the item ids are taken from.
      anchor = walk(c, res->path + "-*", otherTree, {id})->anchor;
    }
    out.push_back(SummaryTarget{id, anchor, other});
  }
  return out;
}

std::optional<std::string> MdNav::summaryIdCell(MdCodec& c,
                                                const std::string& item,
                                                const std::string& listPath,
                                                const std::string& id) {
  const std::optional<SpecSummaryOf> s = summaryOfList(listPath);
  if (!s.has_value() || (s->match.has_value() && !s->match->empty())) {
    return std::nullopt;
  }
  // Without `match` a summary element names exactly one detail element.
  const std::vector<SummaryTarget> targets =
      summaryTargets(c, item, listPath, id, *s);
  if (targets.empty())
    return std::nullopt;
  const SummaryTarget& t = targets.front();
  if (t.other != nullptr && !mdHasTarget(c, *t.other, t.anchor)) {
    return "<a id=\"" + anchorOf(c, item) + "\"></a>" + id;
  }
  const std::string href = t.other == nullptr
                               ? "#" + t.anchor
                               : mdFileOfRoot(c, *t.other) + "#" + t.anchor;
  return "<a id=\"" + anchorOf(c, item) + "\"></a>[" + id + "](" + href + ")";
}

/* A link to the heading `target` (a pattern cut at its first list item). */
std::string MdNav::linkTo(MdCodec& c, const std::string& target) {
  const std::shared_ptr<const MdWalk> t = walk(c, cutPattern(target));
  return link(c, t->headingId, t->anchor, nullptr);
}

/* The link to the source `place` of a link annotated at `owner`; "" when
 * probing or when it does not resolve. */
std::string MdNav::sourceLink(MdCodec& c, const std::string& place,
                              const std::string& owner, bool probe) {
  if (probe)
    return "";
  const std::optional<SpecPlaceResolution> r =
      specResolveLinkPlace(refl(), &c.doc(), place, rootSeg(), owner);
  return r.has_value() ? linkTo(c, r->path) : std::string();
}

/* The derived form fields of the form at `formPath`, named with `prefix`. */
void MdNav::derivedForm(MdCodec& c, const std::string& formPath,
                        const std::string& prefix, bool probe,
                        std::vector<DerivedSource>& out) {
  const std::string owner = ownerOf(formPath);
  const std::optional<SpecResolution> res = refl().resolve(formPath);
  if (!res.has_value() || res->field == nullptr)
    return;
  for (const FormFieldSpec& ff : res->field->formFields) {
    const std::string name = prefix.empty() ? ff.name : prefix + "." + ff.name;
    if (ff.derivedFrom.has_value()) {
      out.push_back(DerivedSource{
          sourceLink(c, ff.derivedFrom->source, owner, probe), name});
    }
    for (const std::string& t : ff.countOf) {
      const std::optional<SpecPlaceFilter> f =
          SpecPlaceFilter::tryParseCount(t);
      if (!f.has_value())
        continue;
      // `../X` is `./X` read from the parent of the form's section.
      const std::optional<std::string> within = f->within(owner);
      const std::string place = within ? "./" + f->sectionId : f->sectionId;
      out.push_back(DerivedSource{
          sourceLink(c, place, within.value_or(owner), probe), name});
    }
    for (const std::string& operand : ff.productOf) {
      std::string l;
      if (!probe) {
        const std::size_t dot = operand.find('.');
        l = dot == std::string::npos
                ? linkTo(c, formPath)
                : linkTo(c, owner + "/" + operand.substr(0, dot));
      }
      out.push_back(DerivedSource{l, name});
    }
    if (ff.rankOf.has_value() && !ff.rankOf->empty()) {
      std::string l;
      if (!probe) {
        const std::optional<std::string> listPath = itemListPath(owner);
        l = listPath.has_value() ? linkTo(c, *listPath) : linkTo(c, formPath);
      }
      out.push_back(DerivedSource{l, name});
    }
  }
}

/* A member carrying `@DerivedFrom`: `name` for one written in its owner's body
 * (no heading of its own), "" for the heading itself. */
void MdNav::derivedMember(MdCodec& c, const std::string& memberPath,
                          const std::string& name, bool probe,
                          std::vector<DerivedSource>& out) {
  const std::optional<SpecResolution> res = refl().resolve(memberPath);
  if (!res.has_value() || res->field == nullptr)
    return;
  const std::optional<SpecDerivation> d = res->field->derivedFrom();
  if (!d.has_value())
    return;
  out.push_back(DerivedSource{
      sourceLink(c, d->source, ownerOf(memberPath), probe), name});
}

/* The derived values at the heading `path`: a link to a source ("" none) and
 * the derived field's name ("" a derived section) per source. `probe`:
 * answer whether there is any, structurally (no links built). */
std::vector<MdNav::DerivedSource>
MdNav::derivedSources(MdCodec& c, const std::string& path,
                      const SomMetaNode& node, bool probe, bool sectionTable) {
  std::vector<DerivedSource> out;
  const bool isItem = itemListPath(path).has_value();
  const std::string kind = node.kind;
  if (kind == kSomMetaKindForm)
    derivedForm(c, path, "", probe, out);
  if (!isItem && path.find('/') != std::string::npos) {
    derivedMember(c, path, "", probe, out);
  }
  if (kind == kSomMetaKindSection || kind == kSomMetaKindComplex || isItem) {
    for (const NodeRel& slot : mdBodySlots(c, node)) {
      const std::string slotPath = path + "/" + slot.rel;
      if (std::string(slot.node->kind) == kSomMetaKindForm) {
        derivedForm(c, slotPath, "", probe, out);
      } else {
        const std::string name = slot.node->memberName.empty()
                                     ? slot.node->segment()
                                     : slot.node->memberName;
        derivedMember(c, slotPath, name, probe, out);
      }
    }
    if (sectionTable || probe) {
      for (const NodeRel& child : mdEffectiveChildren(c, node)) {
        if (std::string(child.node->kind) != kSomMetaKindForm)
          continue;
        const std::string childPath = path + "/" + child.rel;
        if (probe || c.doc().hasValuesUnder(childPath)) {
          derivedForm(c, childPath, mdHeadingIdOf(c, *child.node), probe, out);
        }
      }
    }
  }
  return out;
}

/* The `Extracted from` links of the link-row list at `path`: the text places
 * of its `@ExtractsLinks` in `generate` mode. */
std::vector<std::string> MdNav::extractFrom(MdCodec& c,
                                            const std::string& path) {
  std::vector<std::string> out;
  const SpecReflection r = refl();
  const std::optional<SpecResolution> res = r.resolve(path);
  if (!res.has_value() || res->field == nullptr)
    return out;
  const std::string owner = ownerOf(path);
  const std::string seg = rootSeg();
  for (const SpecExtractsLinks& e : res->field->extractsLinks()) {
    if (e.mode != "generate")
      continue;
    for (const std::string& place : e.from) {
      const std::optional<SpecPlaceResolution> p =
          specResolveLinkPlace(r, &c.doc(), place, seg, owner);
      if (!p.has_value())
        continue;
      addUnique(out, linkTo(c, p->path));
    }
  }
  return out;
}

/* ---- the marker text ------------------------------------------------------
 */

bool isLinkedParagraph(const std::string& paragraph) {
  const std::string text = trimmed(paragraph);
  static const std::string kTail = "{.linked}";
  if (text.empty() || text[0] != '[' || text.size() < kTail.size() ||
      text.compare(text.size() - kTail.size(), kTail.size(), kTail) != 0) {
    return false;
  }
  const NotationScan scan = scanNotation(text, false);
  if (scan.elements.size() != 1)
    return false;
  const NotationElement& e = scan.elements[0];
  return e.type == "span" && e.kind.has_value() && *e.kind == "linked" &&
         e.start == 0 && e.end == (long long)somUtf16Units(text).size();
}

std::string resolveLinkedPlaceholders(const std::string& markdown) {
  if (markdown.find(kLinkedPlaceholder) == std::string::npos)
    return markdown;
  const std::vector<std::string> lines = splitOn(markdown, '\n');
  std::vector<std::string> out;
  out.reserve(lines.size());
  std::size_t i = 0;
  while (i < lines.size()) {
    if (lines[i] != kLinkedPlaceholder) {
      out.push_back(lines[i]);
      i++;
      continue;
    }
    // The placeholder, its blank line, then the paragraph that follows.
    std::size_t k = i + 1;
    while (k < lines.size() && isBlank(lines[k]))
      k++;
    std::size_t j = k;
    while (j < lines.size() && !isBlank(lines[j]))
      j++;
    if (j > k && isLinkedParagraph(
                     joinWith(std::vector<std::string>(lines.begin() + (long)k,
                                                       lines.begin() + (long)j),
                              "\n"))) {
      out.push_back("[]{.linked}");
      i++;
    } else {
      i += 2; // the blank line after the placeholder goes with it
    }
  }
  return joinWith(out, "\n");
}

std::string referencePlaceholder(const std::string& id,
                                 const std::string& anchor) {
  return std::string(kRefOpen) + anchor + kRefSep + id + kRefEnd;
}

std::string referencePlaceholder(const std::string& id) {
  return referencePlaceholder(id, id);
}

std::optional<std::string> resolveAnchor(const std::set<std::string>& anchors,
                                         const std::string& id) {
  if (anchors.count(id) != 0)
    return id;
  const std::string suffix = "/" + id;
  std::optional<std::string> found;
  for (const std::string& a : anchors) {
    if (a.size() < suffix.size() ||
        a.compare(a.size() - suffix.size(), suffix.size(), suffix) != 0)
      continue;
    if (found.has_value())
      return std::nullopt;
    found = a;
  }
  return found;
}

std::set<std::string> renditionAnchors(const std::string& markdown) {
  std::set<std::string> anchors;
  static const std::string kAnchorOpen = "<a id=\"";
  static const std::string kAnchorClose = "\"></a>";
  for (std::size_t p = markdown.find(kAnchorOpen); p != std::string::npos;
       p = markdown.find(kAnchorOpen, p + 1)) {
    const std::size_t v = p + kAnchorOpen.size();
    const std::size_t q = markdown.find('"', v);
    if (q != std::string::npos && q > v &&
        markdown.compare(q, kAnchorClose.size(), kAnchorClose) == 0) {
      anchors.insert(markdown.substr(v, q - v));
    }
  }
  return anchors;
}

std::string resolveReferenceLinks(const std::string& markdown) {
  const std::string open = kRefOpen;
  const char sep = kRefSep[0];
  const char end = kRefEnd[0];
  if (markdown.find(open) == std::string::npos)
    return markdown;
  // Every anchor `<a id="..."></a>` of the rendition.
  const std::set<std::string> anchors = renditionAnchors(markdown);
  std::string out;
  std::size_t p = 0;
  for (std::size_t hit = markdown.find(open); hit != std::string::npos;
       hit = markdown.find(open, p)) {
    out.append(markdown, p, hit - p);
    // `<open><anchor><sep><id><end>`, the anchor holding neither the
    // separator nor the end, the id not empty.
    const std::size_t a = hit + open.size();
    std::size_t s = a;
    while (s < markdown.size() && markdown[s] != sep && markdown[s] != end)
      s++;
    std::size_t e = std::string::npos;
    if (s < markdown.size() && markdown[s] == sep) {
      e = markdown.find(end, s + 1);
      if (e == s + 1)
        e = std::string::npos;
    }
    if (e == std::string::npos) {
      out += markdown[hit];
      p = hit + 1;
      continue;
    }
    const std::string wanted = markdown.substr(a, s - a);
    const std::string id = markdown.substr(s + 1, e - s - 1);
    const std::optional<std::string> anchor =
        anchors.count(wanted) != 0 ? std::optional<std::string>(wanted)
                                   : resolveAnchor(anchors, id);
    out += anchor.has_value() ? "[" + id + "](#" + *anchor + ")" : id;
    p = e + 1;
  }
  out.append(markdown, p, std::string::npos);
  return out;
}

} // namespace mdi
} // namespace som
