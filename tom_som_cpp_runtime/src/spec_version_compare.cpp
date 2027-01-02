/* spec_version_compare — see include/spec_version_compare.hpp. */
#include "spec_version_compare.hpp"

#include <algorithm>
#include <functional>
#include <memory>
#include <regex>
#include <set>

#include "spec_change_marks.hpp"
#include "spec_embedded.hpp"
#include "spec_meta.hpp"
#include "spec_meta_bridge.hpp"
#include "spec_reflection.hpp"
#include "spec_review_annotations.hpp"
#include "spec_section_id.hpp"
#include "spec_value_markdown.hpp"

namespace som {

namespace {

std::string jOpt(const std::optional<std::string>& v) {
  return v ? jsonEncodeStr(*v) : std::string("null");
}

std::string jVal(const JsonRef& v) {
  return v == nullptr ? std::string("null") : specJsonEncode(*v);
}

bool isNullJson(const JsonRef& v) {
  return v == nullptr || v->type == JsonType::Null;
}

bool isUnder(const std::string& path, const std::string& prefix) {
  return path == prefix ||
         path.compare(0, prefix.size() + 1, prefix + "/") == 0;
}

bool hasMarkChars(const std::string& v) {
  return v.find('{') != std::string::npos || v.find('>') != std::string::npos;
}

std::size_t slashes(const std::string& s) {
  return static_cast<std::size_t>(std::count(s.begin(), s.end(), '/'));
}

bool byDepth(const std::string& a, const std::string& b) {
  const std::size_t da = slashes(a), db = slashes(b);
  if (da != db)
    return da < db;
  return a < b;
}

/* `path` carried through `renamed` by its longest renamed prefix. */
std::string renamedPath(const std::map<std::string, std::string>& renamed,
                        const std::string& path) {
  if (renamed.empty())
    return path;
  const std::string* best = nullptr;
  for (const auto& kv : renamed) {
    if (isUnder(path, kv.first) &&
        (best == nullptr || kv.first.size() > best->size()))
      best = &kv.first;
  }
  if (best == nullptr)
    return path;
  return renamed.at(*best) + path.substr(best->size());
}

std::string escapePointer(const std::string& key) {
  std::string out;
  for (char c : key) {
    if (c == '~')
      out += "~0";
    else if (c == '/')
      out += "~1";
    else
      out += c;
  }
  return out;
}

/* The text of an item-key value: a string as it is, any other scalar as Dart's
 * `toString` writes it. */
std::string keyText(const JsonRef& v) {
  if (isNullJson(v))
    return "null";
  switch (v->type) {
  case JsonType::Str:
    return v->str;
  case JsonType::Bool:
    return v->boolean ? "true" : "false";
  case JsonType::Int:
  case JsonType::Float:
    return specDartNumber(*v);
  default:
    return specJsonEncode(*v);
  }
}

bool isMap(const JsonRef& v) {
  return v != nullptr && v->type == JsonType::Object;
}
bool isList(const JsonRef& v) {
  return v != nullptr && v->type == JsonType::Array;
}

JsonRef mapGet(const JsonRef& m, const std::string& k) {
  for (const auto& kv : m->object) {
    if (kv.first == k)
      return kv.second;
  }
  return nullptr;
}

bool mapHas(const JsonRef& m, const std::string& k) {
  for (const auto& kv : m->object) {
    if (kv.first == k)
      return true;
  }
  return false;
}

SpecEmbeddedChange embeddedChange(SpecVersionChangeKind kind,
                                  std::optional<std::string> key,
                                  std::string pointer, JsonRef oldValue,
                                  JsonRef newValue) {
  SpecEmbeddedChange c;
  c.kind = kind;
  c.key = std::move(key);
  c.pointer = std::move(pointer);
  c.oldValue = std::move(oldValue);
  c.newValue = std::move(newValue);
  return c;
}

void diffPlace(const JsonRef& from, const JsonRef& to,
               const std::string& pointer,
               const std::optional<std::string>& key,
               std::vector<SpecEmbeddedChange>& out) {
  if (isMap(from) && isMap(to)) {
    for (const auto& kv : to->object) {
      const std::string p = pointer + "/" + escapePointer(kv.first);
      if (!mapHas(from, kv.first)) {
        out.push_back(embeddedChange(SpecVersionChangeKind::Added, key, p,
                                     nullptr, kv.second));
      } else {
        diffPlace(mapGet(from, kv.first), kv.second, p, key, out);
      }
    }
    for (const auto& kv : from->object) {
      if (mapHas(to, kv.first))
        continue;
      out.push_back(embeddedChange(SpecVersionChangeKind::Removed, key,
                                   pointer + "/" + escapePointer(kv.first),
                                   kv.second, nullptr));
    }
    return;
  }
  if (!embeddedValuesEqual(from, to))
    out.push_back(
        embeddedChange(SpecVersionChangeKind::Changed, key, pointer, from, to));
}

/* The embedded text `text` read, or false when it is rendition text or does
 * not read. */
bool readEmbedded(const std::string& text, JsonRef* out) {
  if (isEmbeddedRenditionText(text))
    return false;
  SpecEmbeddedParse parsed = parseEmbeddedYaml(text);
  if (!parsed.ok())
    return false;
  *out = parsed.value;
  return true;
}

/* The section ids of list items: stored, else the positional id the list's
 * `@SectionIdPattern` gives (as the rendition writes it). */
class ItemIds {
public:
  explicit ItemIds(const SpecModel* model) : model_(model) {
    if (model != nullptr)
      refl_ = std::make_unique<SpecReflection>(*model);
  }

  std::optional<std::string> of(const SpecDocument& doc,
                                const std::string& list,
                                const std::string& item, long long position) {
    const std::string* stored = doc.itemSectionIdOpt(item);
    if (stored != nullptr && !stored->empty())
      return *stored;
    const SomMetaNode* n = node(list);
    if (n == nullptr)
      return std::nullopt;
    std::string pattern = n->sectionIdPattern;
    if (pattern.empty() && n->elementNode)
      pattern = n->elementNode->sectionIdPattern;
    const std::string stem =
        n->memberName.empty() ? n->segment() : n->memberName;
    return effectiveListItemSectionId(nullptr, pattern, position, stem);
  }

private:
  const SomMetaNode* node(const std::string& list) {
    auto it = nodes_.find(list);
    if (it != nodes_.end())
      return it->second;
    const SomMetaNode* found = nullptr;
    if (model_ != nullptr) {
      const std::string first = list.substr(0, list.find('/'));
      const SpecRoot* root = refl_->rootForSegment(first);
      if (root != nullptr) {
        auto& tree = trees_[root->type];
        if (!tree) {
          std::string err;
          tree = somBuildMetaTree(*model_, root->type, &err);
        }
        if (tree)
          found = tree->byPath(list);
      }
    }
    nodes_[list] = found;
    return found;
  }

  const SpecModel* model_;
  std::unique_ptr<SpecReflection> refl_;
  std::map<std::string, std::unique_ptr<SomMetaTree>> trees_;
  std::map<std::string, const SomMetaNode*> nodes_;
};

long long indexOf(const std::vector<std::string>& v, const std::string& s) {
  auto it = std::find(v.begin(), v.end(), s);
  return it == v.end() ? -1 : static_cast<long long>(it - v.begin());
}

std::string joinComma(const std::vector<std::string>& v) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ",") + v[i];
  return out;
}

} // namespace

const char* specCompareViewName(SpecCompareView view) {
  return view == SpecCompareView::Raw ? "raw" : "release";
}

std::optional<SpecCompareView> specCompareViewByName(const std::string& name) {
  if (name == "release")
    return SpecCompareView::Release;
  if (name == "raw")
    return SpecCompareView::Raw;
  return std::nullopt;
}

const char* specVersionChangeKindName(SpecVersionChangeKind kind) {
  switch (kind) {
  case SpecVersionChangeKind::Added:
    return "added";
  case SpecVersionChangeKind::Removed:
    return "removed";
  case SpecVersionChangeKind::Changed:
    return "changed";
  }
  return "changed";
}

const char* specVersionValueKindName(SpecVersionValueKind kind) {
  switch (kind) {
  case SpecVersionValueKind::Content:
    return "content";
  case SpecVersionValueKind::FormField:
    return "formField";
  case SpecVersionValueKind::Headline:
    return "headline";
  case SpecVersionValueKind::CodeSpec:
    return "codeSpec";
  case SpecVersionValueKind::Units:
    return "units";
  case SpecVersionValueKind::Item:
    return "item";
  case SpecVersionValueKind::ItemId:
    return "itemId";
  case SpecVersionValueKind::Order:
    return "order";
  }
  return "content";
}

std::string SpecEmbeddedChange::toJson() const {
  return std::string("{\"kind\":\"") + specVersionChangeKindName(kind) +
         "\",\"key\":" + jOpt(key) + ",\"pointer\":" + jsonEncodeStr(pointer) +
         ",\"old\":" + jVal(oldValue) + ",\"new\":" + jVal(newValue) + "}";
}

std::string SpecVersionChange::toJson() const {
  std::string emb = "null";
  if (embedded) {
    emb = "[";
    for (std::size_t i = 0; i < embedded->size(); i++)
      emb += (i == 0 ? "" : ",") + (*embedded)[i].toJson();
    emb += "]";
  }
  return std::string("{\"kind\":\"") + specVersionChangeKindName(kind) +
         "\",\"what\":\"" + specVersionValueKindName(what) +
         "\",\"path\":" + jsonEncodeStr(path) +
         ",\"fromPath\":" + jOpt(fromPath) + ",\"field\":" + jOpt(field) +
         ",\"section\":" + jsonEncodeStr(section) +
         ",\"sectionId\":" + jOpt(sectionId) + ",\"old\":" + jOpt(oldValue) +
         ",\"new\":" + jOpt(newValue) + ",\"embedded\":" + emb + "}";
}

std::string SpecVersionComparison::toJson() const {
  std::string out = "{\"changes\":[";
  for (std::size_t i = 0; i < changes.size(); i++)
    out += (i == 0 ? "" : ",") + changes[i].toJson();
  out += "],\"renamed\":{";
  bool first = true;
  for (const auto& kv : renamed) {
    out += (first ? "" : ",") + jsonEncodeStr(kv.first) + ":" +
           jsonEncodeStr(kv.second);
    first = false;
  }
  return out + "}}";
}

std::string specCompareViewText(const std::string& value,
                                SpecCompareView view) {
  if (view == SpecCompareView::Raw)
    return value;
  return hasMarkChars(value)
             ? releaseCleanText(removeAnnotationBlocksText(value))
             : value;
}

std::string specRoundOriginalText(const std::string& value) {
  return hasMarkChars(value)
             ? applyInlineMarksText(removeAnnotationBlocksText(value), false)
             : value;
}

SpecVersionComparison compareSpecVersions(const SpecDocument& from,
                                          const SpecDocument& to,
                                          const SpecModel* model,
                                          SpecCompareView view,
                                          const SpecSchemaResolver* schemas) {
  (void)schemas;
  ItemIds ids(model);

  // later path → earlier path, and back, for the matched items whose path
  // differs; applied by the longest prefix.
  std::map<std::string, std::string> inverse, forward;
  auto oldOf = [&](const std::string& p) { return renamedPath(inverse, p); };
  auto newOf = [&](const std::string& p) { return renamedPath(forward, p); };

  std::set<std::string> kept; // earlier item paths matched
  std::vector<std::string> added;
  std::vector<SpecVersionChange> changes;
  auto underAdded = [&](const std::string& p) {
    for (const std::string& a : added) {
      if (isUnder(p, a))
        return true;
    }
    return false;
  };

  // --- the items -------------------------------------------------------
  std::vector<std::string> lists = to.listPaths();
  std::sort(lists.begin(), lists.end(), byDepth);
  for (const std::string& list : lists) {
    if (underAdded(list))
      continue;
    const std::string oldList = oldOf(list);
    const std::vector<std::string> oldItems = from.listItems(oldList);
    const std::vector<std::string> newItems = to.listItems(list);
    std::map<std::string, std::string> byId;
    for (std::size_t i = 0; i < oldItems.size(); i++) {
      std::optional<std::string> id =
          ids.of(from, oldList, oldItems[i], static_cast<long long>(i) + 1);
      if (id)
        byId.emplace(*id, oldItems[i]);
    }
    std::map<std::string, std::string> match;
    std::set<std::string> claimed;
    for (std::size_t i = 0; i < newItems.size(); i++) {
      std::optional<std::string> id =
          ids.of(to, list, newItems[i], static_cast<long long>(i) + 1);
      if (!id)
        continue;
      auto o = byId.find(*id);
      if (o != byId.end() && claimed.insert(o->second).second)
        match[newItems[i]] = o->second;
    }
    for (const std::string& item : newItems) {
      if (match.count(item))
        continue;
      const std::string o = oldOf(item);
      if (indexOf(oldItems, o) >= 0 && claimed.insert(o).second)
        match[item] = o;
    }
    std::vector<std::string> common;
    for (std::size_t i = 0; i < newItems.size(); i++) {
      const std::string& item = newItems[i];
      auto mo = match.find(item);
      if (mo == match.end()) {
        added.push_back(item);
        SpecVersionChange c;
        c.kind = SpecVersionChangeKind::Added;
        c.what = SpecVersionValueKind::Item;
        c.path = item;
        c.section = item;
        c.sectionId = ids.of(to, list, item, static_cast<long long>(i) + 1);
        changes.push_back(std::move(c));
        continue;
      }
      const std::string o = mo->second;
      kept.insert(o);
      common.push_back(item);
      if (o != item) {
        inverse[item] = o;
        forward[o] = item;
      }
      std::optional<std::string> oldId =
          ids.of(from, oldList, o, indexOf(oldItems, o) + 1);
      std::optional<std::string> newId =
          ids.of(to, list, item, static_cast<long long>(i) + 1);
      if (oldId != newId) {
        SpecVersionChange c;
        c.kind = SpecVersionChangeKind::Changed;
        c.what = SpecVersionValueKind::ItemId;
        c.path = item;
        c.fromPath = o;
        c.section = item;
        c.sectionId = newId;
        c.oldValue = oldId;
        c.newValue = newId;
        changes.push_back(std::move(c));
      }
    }
    // The order of the items both versions hold.
    std::vector<std::string> oldOrder, newOrder;
    for (const std::string& o : oldItems) {
      if (claimed.count(o))
        oldOrder.push_back(o);
    }
    for (const std::string& n : common)
      newOrder.push_back(match[n]);
    if (oldOrder != newOrder) {
      std::vector<std::string> oldIds, newIds;
      for (const std::string& o : oldOrder)
        oldIds.push_back(
            ids.of(from, oldList, o, indexOf(oldItems, o) + 1).value_or(o));
      for (const std::string& n : common)
        newIds.push_back(
            ids.of(to, list, n, indexOf(newItems, n) + 1).value_or(n));
      SpecVersionChange c;
      c.kind = SpecVersionChangeKind::Changed;
      c.what = SpecVersionValueKind::Order;
      c.path = list;
      c.fromPath = oldList;
      c.section = list;
      c.oldValue = joinComma(oldIds);
      c.newValue = joinComma(newIds);
      changes.push_back(std::move(c));
    }
  }

  // Whether every item an earlier path lies under is kept.
  std::set<std::string> oldItemsAll;
  for (const std::string& l : from.listPaths()) {
    for (const std::string& i : from.listItems(l))
      oldItemsAll.insert(i);
  }
  auto liveOld = [&](const std::string& old) {
    std::string prefix;
    std::size_t start = 0;
    while (true) {
      const std::size_t slash = old.find('/', start);
      const std::string seg =
          old.substr(start, slash == std::string::npos ? std::string::npos
                                                       : slash - start);
      prefix = prefix.empty() ? seg : prefix + "/" + seg;
      if (oldItemsAll.count(prefix) && !kept.count(prefix))
        return false;
      if (slash == std::string::npos)
        break;
      start = slash + 1;
    }
    return true;
  };

  // The removed items: the outermost of each removed subtree.
  std::vector<std::string> removedItems;
  std::vector<std::string> fromLists = from.listPaths();
  std::sort(fromLists.begin(), fromLists.end(), byDepth);
  for (const std::string& list : fromLists) {
    if (!liveOld(list))
      continue;
    const std::vector<std::string> items = from.listItems(list);
    for (std::size_t i = 0; i < items.size(); i++) {
      const std::string& item = items[i];
      if (kept.count(item))
        continue;
      bool under = false;
      for (const std::string& r : removedItems) {
        if (isUnder(item, r)) {
          under = true;
          break;
        }
      }
      if (under)
        continue;
      removedItems.push_back(item);
      SpecVersionChange c;
      c.kind = SpecVersionChangeKind::Removed;
      c.what = SpecVersionValueKind::Item;
      c.path = item;
      c.fromPath = item;
      c.section = item;
      c.sectionId = ids.of(from, list, item, static_cast<long long>(i) + 1);
      changes.push_back(std::move(c));
    }
  }

  // --- the values --------------------------------------------------------
  std::unique_ptr<SpecReflection> reflection;
  if (model != nullptr)
    reflection = std::make_unique<SpecReflection>(*model);
  auto markdown = [&](const std::string& p,
                      const std::optional<std::string>& field) {
    return reflection != nullptr && specValueIsMarkdown(*reflection, p, field);
  };
  std::map<std::string, std::optional<SpecEmbeddedContent>> embeddedDefs;
  auto embeddedAt =
      [&](const std::string& p) -> const std::optional<SpecEmbeddedContent>& {
    auto it = embeddedDefs.find(p);
    if (it == embeddedDefs.end()) {
      it = embeddedDefs
               .emplace(p, model == nullptr ? std::nullopt
                                            : specEmbeddedContentAt(*model, p))
               .first;
    }
    return it->second;
  };

  auto value = [&](SpecVersionValueKind what, const std::string& p,
                   const std::optional<std::string>& field,
                   const std::string& na, // later ("" when none)
                   const std::string& nb, // earlier
                   const std::string& old) {
    const bool textual = what == SpecVersionValueKind::Content ||
                         what == SpecVersionValueKind::FormField ||
                         what == SpecVersionValueKind::Headline;
    const std::string va = textual ? specCompareViewText(na, view) : na;
    const std::string vb = textual ? specCompareViewText(nb, view) : nb;
    std::optional<std::vector<SpecEmbeddedChange>> embedded;
    if (what == SpecVersionValueKind::Content && !va.empty() && !vb.empty()) {
      const std::optional<SpecEmbeddedContent>& def = embeddedAt(p);
      if (def) {
        JsonRef pa, pb;
        if (readEmbedded(va, &pa) && readEmbedded(vb, &pb)) {
          std::optional<std::string> key;
          if (!def->itemKey.empty())
            key = def->itemKey;
          embedded = diffEmbeddedValues(pb, pa, key);
          if (embedded->empty())
            return;
        }
      }
    }
    if (!embedded && va == vb)
      return;
    // A Markdown value that differs only in form is no change (SOM §11.3).
    if (!embedded && what != SpecVersionValueKind::Headline && textual &&
        markdown(p, field) &&
        specNormalizeValueMarkdown(va) == specNormalizeValueMarkdown(vb))
      return;
    const SpecVersionChangeKind kind = nb.empty() ? SpecVersionChangeKind::Added
                                       : na.empty()
                                           ? SpecVersionChangeKind::Removed
                                           : SpecVersionChangeKind::Changed;
    const bool removed = kind == SpecVersionChangeKind::Removed;
    const std::string at = removed ? old : p;
    SpecVersionChange c;
    c.kind = kind;
    c.what = what;
    c.path = at;
    if (kind != SpecVersionChangeKind::Added)
      c.fromPath = old;
    c.field = field;
    c.section = (what == SpecVersionValueKind::Content ||
                 what == SpecVersionValueKind::FormField)
                    ? specChangeSectionOf(at)
                    : at;
    if (!nb.empty())
      c.oldValue = nb;
    if (!na.empty())
      c.newValue = na;
    c.embedded = std::move(embedded);
    changes.push_back(std::move(c));
  };

  using Reader =
      std::function<std::string(const SpecDocument&, const std::string&)>;
  auto store = [&](SpecVersionValueKind what, std::vector<std::string> newPaths,
                   std::vector<std::string> oldPaths,
                   const std::optional<std::string>& field,
                   const Reader& read) {
    std::set<std::string> seen;
    std::sort(newPaths.begin(), newPaths.end());
    for (const std::string& p : newPaths) {
      if (underAdded(p))
        continue;
      const std::string o = oldOf(p);
      seen.insert(o);
      value(what, p, field, read(to, p), read(from, o), o);
    }
    std::sort(oldPaths.begin(), oldPaths.end());
    for (const std::string& o : oldPaths) {
      if (seen.count(o) || !liveOld(o))
        continue;
      const std::string p = newOf(o);
      if (!read(to, p).empty())
        continue;
      value(what, p, field, "", read(from, o), o);
    }
  };

  store(SpecVersionValueKind::Content, to.contentPaths(), from.contentPaths(),
        std::nullopt, [](const SpecDocument& d, const std::string& p) {
          return d.content(p);
        });
  // Form fields: every field of every form path either version holds.
  std::set<std::string> formPaths;
  for (const std::string& p : to.formPaths())
    formPaths.insert(p);
  for (const std::string& o : from.formPaths()) {
    if (liveOld(o))
      formPaths.insert(newOf(o));
  }
  std::vector<std::pair<std::string, std::string>> formFields;
  for (const std::string& p : formPaths) {
    if (underAdded(p))
      continue;
    std::set<std::string> names;
    for (const std::string& f : to.formFieldNames(p))
      names.insert(f);
    for (const std::string& f : from.formFieldNames(oldOf(p)))
      names.insert(f);
    for (const std::string& f : names)
      formFields.emplace_back(p, f);
  }
  std::sort(formFields.begin(), formFields.end());
  for (const auto& pf : formFields) {
    const std::string o = oldOf(pf.first);
    value(SpecVersionValueKind::FormField, pf.first, pf.second,
          to.formField(pf.first, pf.second), from.formField(o, pf.second), o);
  }
  store(SpecVersionValueKind::Headline, to.headlinePaths(),
        from.headlinePaths(), std::string(kSpecHeadlineField),
        [](const SpecDocument& d, const std::string& p) {
          return d.headline(p);
        });
  store(SpecVersionValueKind::CodeSpec, to.codeSpecPaths(),
        from.codeSpecPaths(), std::string("@codeSpec"),
        [](const SpecDocument& d, const std::string& p) {
          return d.codeSpec(p);
        });
  store(SpecVersionValueKind::Units, to.unitsPaths(), from.unitsPaths(),
        std::string("@units"),
        [](const SpecDocument& d, const std::string& p) { return d.units(p); });

  std::stable_sort(changes.begin(), changes.end(),
                   [](const SpecVersionChange& x, const SpecVersionChange& y) {
                     if (x.path != y.path)
                       return x.path < y.path;
                     if (x.what != y.what)
                       return static_cast<int>(x.what) <
                              static_cast<int>(y.what);
                     return x.field.value_or("") < y.field.value_or("");
                   });
  SpecVersionComparison out;
  out.changes = std::move(changes);
  out.renamed = std::move(forward);
  return out;
}

std::vector<SpecEmbeddedChange>
diffEmbeddedValues(const JsonRef& from, const JsonRef& to,
                   const std::optional<std::string>& itemKey) {
  std::vector<SpecEmbeddedChange> out;
  if (itemKey && isList(from) && isList(to)) {
    auto keyOf = [&](const JsonRef& e) -> std::optional<std::string> {
      if (isMap(e) && mapHas(e, *itemKey))
        return keyText(mapGet(e, *itemKey));
      return std::nullopt;
    };
    std::map<std::string, std::size_t> oldByKey;
    std::vector<std::size_t> oldKeyless;
    for (std::size_t i = 0; i < from->array.size(); i++) {
      std::optional<std::string> k = keyOf(from->array[i]);
      if (!k || oldByKey.count(*k))
        oldKeyless.push_back(i);
      else
        oldByKey[*k] = i;
    }
    std::set<std::size_t> matched;
    std::size_t keyless = 0;
    std::set<std::string> newSeen;
    for (const JsonPtr& e : to->array) {
      std::optional<std::string> k = keyOf(e);
      std::optional<std::size_t> o;
      if (k && newSeen.insert(*k).second) {
        auto it = oldByKey.find(*k);
        if (it != oldByKey.end())
          o = it->second;
      } else {
        k.reset();
        if (keyless < oldKeyless.size())
          o = oldKeyless[keyless];
        keyless++;
      }
      if (!o) {
        out.push_back(
            embeddedChange(SpecVersionChangeKind::Added, k, "", nullptr, e));
        continue;
      }
      matched.insert(*o);
      diffPlace(from->array[*o], e, "", k, out);
    }
    for (std::size_t i = 0; i < from->array.size(); i++) {
      if (matched.count(i))
        continue;
      out.push_back(embeddedChange(SpecVersionChangeKind::Removed,
                                   keyOf(from->array[i]), "", from->array[i],
                                   nullptr));
    }
    return out;
  }
  diffPlace(from, to, "", std::nullopt, out);
  return out;
}

bool embeddedValuesEqual(const JsonRef& a, const JsonRef& b) {
  if (isNullJson(a) || isNullJson(b))
    return isNullJson(a) && isNullJson(b);
  const bool an = a->type == JsonType::Int || a->type == JsonType::Float;
  const bool bn = b->type == JsonType::Int || b->type == JsonType::Float;
  if (an && bn) {
    if (a->type == JsonType::Int && b->type == JsonType::Int)
      return a->integer == b->integer;
    const double x =
        a->type == JsonType::Int ? static_cast<double>(a->integer) : a->real;
    const double y =
        b->type == JsonType::Int ? static_cast<double>(b->integer) : b->real;
    return x == y;
  }
  if (isList(a) && isList(b)) {
    if (a->array.size() != b->array.size())
      return false;
    for (std::size_t i = 0; i < a->array.size(); i++) {
      if (!embeddedValuesEqual(a->array[i], b->array[i]))
        return false;
    }
    return true;
  }
  if (isMap(a) && isMap(b)) {
    if (a->object.size() != b->object.size())
      return false;
    for (const auto& kv : a->object) {
      if (!mapHas(b, kv.first) ||
          !embeddedValuesEqual(kv.second, mapGet(b, kv.first)))
        return false;
    }
    return true;
  }
  if (a->type != b->type)
    return false;
  switch (a->type) {
  case JsonType::Str:
    return a->str == b->str;
  case JsonType::Bool:
    return a->boolean == b->boolean;
  default:
    return false;
  }
}

std::optional<std::string> specListItemSectionId(const SpecModel& model,
                                                 const SpecDocument& doc,
                                                 const std::string& itemPath) {
  static const std::regex itemRe("^(.*)-([0-9]+)$");
  std::smatch m;
  if (!std::regex_match(itemPath, m, itemRe))
    return std::nullopt;
  ItemIds ids(&model);
  return ids.of(doc, m[1].str(), itemPath, std::stoll(m[2].str()));
}

std::optional<std::string> specListOfItem(const std::string& itemPath) {
  static const std::regex itemRe("^(.*)-([0-9]+)$");
  std::smatch m;
  if (!std::regex_match(itemPath, m, itemRe))
    return std::nullopt;
  return m[1].str();
}

} // namespace som
