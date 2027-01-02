/* spec_prefill — prefill (see the header). */
#include "spec_prefill.hpp"

#include <algorithm>
#include <unordered_set>
#include <utility>

#include "som_json.hpp"
#include "spec_change_marks.hpp"
#include "spec_document_set_internal.hpp"
#include "spec_reflection.hpp"

namespace som {

using namespace setdetail;

const char* specPrefillErrorCodeName(SpecPrefillErrorCode code) {
  return code == SpecPrefillErrorCode::UnknownRoot ? "unknownRoot"
                                                   : "noBlueprint";
}

SpecPrefillError::SpecPrefillError(SpecPrefillErrorCode code_,
                                   std::string message_)
    : code(code_), message(std::move(message_)) {
  what_ = std::string("SpecPrefillError(") + specPrefillErrorCodeName(code) +
          "): " + message;
}

std::string SpecPrefillResult::toJson() const {
  auto strs = [](const std::vector<std::string>& v) {
    std::string b = "[";
    for (std::size_t i = 0; i < v.size(); i++) {
      if (i > 0)
        b += ",";
      b += jsonEncodeStr(v[i]);
    }
    return b + "]";
  };
  std::string b = "{\"name\":" + jsonEncodeStr(name) +
                  ",\"created\":" + (created ? "true" : "false") +
                  ",\"filledPairs\":" + strs(filledPairs) +
                  ",\"skippedPairs\":" + strs(skippedPairs) +
                  ",\"derived\":{\"changes\":[";
  for (std::size_t i = 0; i < derived.changes.size(); i++) {
    if (i > 0)
      b += ",";
    b += derived.changes[i].toJson();
  }
  b += "],\"unresolved\":" + specValidationErrorsJson(derived.unresolved) +
       "},\"findings\":" + specValidationErrorsJson(findings) +
       ",\"document\":" + specDocumentStoresJson(document) + "}";
  return b;
}

namespace {

/* The concrete detail anchor of `pattern` in `doc` for a Blueprint anchor
 * whose list items carry `ids` (`a/b`, in order): each `<list>-*` taken as the
 * item of that id, created with it when missing. */
std::string anchorIn(SpecSetCheck& c, SpecDocument& doc,
                     const std::string& pattern, const std::string& ids,
                     std::vector<std::string>& created) {
  const std::vector<std::string> want =
      ids.empty() ? std::vector<std::string>() : splitOn(ids, '/');
  std::size_t k = 0;
  std::string cur;
  for (const std::string& seg : splitOn(pattern, '/')) {
    if (seg.size() < 2 || seg.compare(seg.size() - 2, 2, "-*") != 0) {
      cur = cur.empty() ? seg : cur + "/" + seg;
      continue;
    }
    const std::string lst = cur + "/" + seg.substr(0, seg.size() - 2);
    std::string id;
    if (k < want.size())
      id = want[k++];
    std::optional<std::string> hit;
    for (const std::string& i : doc.listItems(lst)) {
      if (c.itemId(doc, i) == id) {
        hit = i;
        break;
      }
    }
    if (hit) {
      cur = *hit;
    } else {
      cur = specSetAddItem(doc, lst, id);
      created.push_back(cur);
    }
  }
  return cur;
}

/* Copies the Blueprint values of `side` beneath `anchor` of `doc`: list items
 * first, in the Blueprint's order and with their section ids, then every
 * value. Whether anything was written. */
bool copyInto(SpecSetCheck& c, const SpecDocument& bp, const SpecSetSide& side,
              SpecDocument& doc, const std::string& anchor) {
  bool wrote = false;
  std::vector<std::pair<std::string, std::string>> mapped = {
      {side.anchor, anchor}};
  auto into = [&](const std::string& bpPath) -> std::optional<std::string> {
    const std::pair<std::string, std::string>* best = nullptr;
    for (const auto& m : mapped) {
      if (underPath(bpPath, m.first) &&
          (best == nullptr || m.first.size() >= best->first.size())) {
        best = &m;
      }
    }
    if (best == nullptr)
      return std::nullopt;
    return best->second + bpPath.substr(best->first.size());
  };

  // Items, outer lists first, each list in the Blueprint's order.
  std::vector<std::string> lists;
  std::unordered_set<std::string> itemPaths;
  for (const std::string& k : side.itemKeys) {
    const std::string& item = *side.item(k);
    itemPaths.insert(item);
    if (item != side.anchor) {
      const std::string lst = listOfItem(item);
      if (!contains(lists, lst))
        lists.push_back(lst);
    }
  }
  std::stable_sort(lists.begin(), lists.end(),
                   [](const std::string& a, const std::string& b) {
                     return a.size() < b.size();
                   });
  for (const std::string& lst : lists) {
    const std::optional<std::string> target = into(lst);
    if (!target)
      continue;
    for (const std::string& item : bp.listItems(lst)) {
      if (itemPaths.count(item) == 0)
        continue;
      const std::string id = c.itemId(bp, item);
      const std::string newItem = specSetAddItem(doc, *target, id);
      mapped.emplace_back(item, newItem);
      wrote = true;
    }
  }
  for (const auto& kv : side.values) {
    const SpecSetValue& v = kv.second;
    if (v.value.empty())
      continue;
    const std::optional<std::string> p = into(v.path);
    if (!p)
      continue;
    specSetSetValue(doc, *p, v.field, v.value);
    wrote = true;
  }
  return wrote;
}

} // namespace

SpecPrefillResult prefill(SpecDocumentSet& set, const std::string& rootType,
                          const SpecPrefillOptions& options) {
  if (options.changes != nullptr) {
    SpecReleaseViews views = specReleaseViews(set);
    SpecPrefillOptions plain = options;
    plain.changes = nullptr;
    SpecPrefillResult r = prefill(views.views, rootType, plain);
    SpecDocument* target = nullptr;
    if (r.created) {
      SpecDocument created;
      SpecChangeWriter(created, *options.changes, &set.model(), nullptr)
          .adopt(r.document, SpecDocument());
      set.put(r.name, std::move(created));
      target = set.getMut(r.name);
    } else {
      target = set.getMut(r.name);
      if (target == nullptr)
        return r;
      const SpecDocument* before = nullptr;
      for (const auto& b : views.befores) {
        if (b.first == r.name)
          before = &b.second;
      }
      std::vector<std::pair<std::string, std::string>> renamed(
          r.derived.renamed.begin(), r.derived.renamed.end());
      SpecChangeWriter(*target, *options.changes, &set.model(), nullptr)
          .adopt(r.document, before != nullptr ? *before : SpecDocument(),
                 renamed);
    }
    r.findings = validateDocument(set.model(), *target);
    r.document.loadJson(target->toJson());
    return r;
  }
  const std::optional<std::set<std::string>> scope =
      specSetPairScope(options.pairs);
  const std::string bpRoot = set.blueprintRoot();
  const std::optional<std::string> bpName = set.nameOf(bpRoot);
  if (!bpName || bpRoot.empty()) {
    throw SpecPrefillError(SpecPrefillErrorCode::NoBlueprint,
                           "the set holds no Blueprint");
  }
  const SpecRoot* root = nullptr;
  for (const SpecRoot& r : set.model().roots) {
    if (r.type == rootType || r.sectionId == rootType) {
      root = &r;
      break;
    }
  }
  if (root == nullptr || root->type == bpRoot) {
    throw SpecPrefillError(SpecPrefillErrorCode::UnknownRoot,
                           rootType + " names no Phase 3 root of the model");
  }
  const std::optional<std::string> existing = set.nameOf(root->type);
  const std::string docName =
      existing ? *existing : (options.name.empty() ? root->type : options.name);
  SpecDocument doc;
  if (existing) {
    if (const SpecDocument* d = set.get(*existing))
      doc = *d;
  }

  SpecPrefillResult result;
  {
    const SpecDocument& bp = *set.get(*bpName);
    SpecSetCheck c(set);
    for (const SpecSyncPair& pair : set.pairs()) {
      if (pair.detailRoot != root->type)
        continue;
      if (scope && scope->count(pair.sectionId) == 0)
        continue;
      // Nested pairs are filled on their own (when they are this root's).
      std::vector<std::string> nested;
      for (const SpecSyncPair& other : set.pairs()) {
        if (other != pair) {
          for (const std::string& p : c.expand(bp, other.blueprintAnchor)) {
            nested.push_back(p);
          }
        }
      }
      bool wrote = false;
      bool held = false;
      for (const std::string& ba : c.expand(bp, pair.blueprintAnchor)) {
        const std::string ids = c.anchorKey(bp, ba);
        std::vector<std::string> createdItems;
        const std::string da =
            anchorIn(c, doc, pair.detailAnchor, ids, createdItems);
        if (doc.hasValuesUnder(da) && createdItems.empty()) {
          held = true;
          continue;
        }
        const std::string prefix = ba + "/";
        std::vector<std::string> beneath;
        for (const std::string& p : nested) {
          if (startsWith(p, prefix))
            beneath.push_back(p);
        }
        const SpecSetSide side =
            c.collect(*bpName, bp, bpRoot, ba, pair, beneath, true);
        if (copyInto(c, bp, side, doc, da)) {
          wrote = true;
        } else {
          // Nothing to copy: the anchor items made for it go again.
          for (auto it = createdItems.rbegin(); it != createdItems.rend();
               ++it) {
            doc.removeListItem(*it);
          }
        }
      }
      if (wrote)
        result.filledPairs.push_back(pair.sectionId);
      if (held && !wrote)
        result.skippedPairs.push_back(pair.sectionId);
    }
  }

  result.created =
      !existing && doc.hasValuesUnder(SpecReflection::rootSegment(*root));
  if (result.created)
    set.put(docName, doc);
  SpecDeriveOptions plain;
  plain.at = options.date;
  result.derived = deriveFields(set.model(), doc, plain);
  if (existing || result.created)
    set.replace(docName, doc);
  result.findings = validateDocument(set.model(), doc);
  result.document = std::move(doc);
  result.name = docName;
  return result;
}

} // namespace som
