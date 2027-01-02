/* spec_three_way_merge — the three-way merge of two versions of a
 * specification document against their common base, an idiomatic-C++ port of
 * the Dart `spec_three_way_merge.dart`. See the header for the contract. */
#include "spec_three_way_merge.hpp"

#include <algorithm>
#include <cmath>
#include <map>
#include <set>

#include "som_json.hpp"
#include "som_util.hpp"
#include "spec_embedded.hpp"
#include "spec_paths.hpp"
#include "spec_reflection.hpp"
#include "spec_review_annotations.hpp"
#include "spec_review_merge_internal.hpp"

namespace som {

using namespace review_merge_detail;

namespace {

std::string optJson(const std::optional<std::string>& v) {
  return v ? jsonEncodeStr(*v) : "null";
}

template <class T> std::string arrJson(const std::vector<T>& v) {
  std::string out = "[";
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ",") + v[i].toJson();
  return out + "]";
}

} // namespace

std::string SpecThreeWayConflict::toJson() const {
  return "{\"id\":" + jsonEncodeStr(id) + ",\"topic\":" + jsonEncodeStr(topic) +
         ",\"path\":" + jsonEncodeStr(path) + ",\"field\":" + optJson(field) +
         ",\"paragraph\":" +
         (paragraph ? std::to_string(*paragraph) : std::string("null")) +
         ",\"base\":" + jsonEncodeStr(base) +
         ",\"ours\":" + jsonEncodeStr(ours) +
         ",\"theirs\":" + jsonEncodeStr(theirs) + "}";
}

std::string SpecThreeWayChange::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"field\":" + optJson(field) +
         ",\"from\":" + jsonEncodeStr(from) +
         ",\"kind\":" + jsonEncodeStr(kind) + "}";
}

std::string SpecThreeWayRename::toJson() const {
  return "{\"from\":" + jsonEncodeStr(from) + ",\"to\":" + jsonEncodeStr(to) +
         ",\"path\":" + jsonEncodeStr(path) + "}";
}

std::string SpecThreeWayReport::toJson() const {
  std::string out =
      "{\"merged\":" + arrJson(merged) +
      ",\"conflicts\":" + arrJson(conflicts) + ",\"added\":" + arrJson(added) +
      ",\"removed\":" + arrJson(removed) + ",\"moved\":" + arrJson(moved);
  if (!renamed.empty())
    out += ",\"renamed\":" + arrJson(renamed);
  return out + "}";
}

namespace {

using OptStr = std::optional<std::string>;

/* A copy of `doc` as its JSON form holds it (no binding, no stamp). */
SpecDocument copyDocument(const SpecDocument& doc) {
  SpecDocument d;
  d.loadJson(doc.toJson());
  return d;
}

std::size_t countOf(const std::string& s, char c) {
  return static_cast<std::size_t>(std::count(s.begin(), s.end(), c));
}

bool underAny(const std::string& path, const std::set<std::string>& items) {
  for (const std::string& a : items) {
    if (under(path, a))
      return true;
  }
  return false;
}

/* The section id of a canonical item path (`<list>#<id>`). */
std::string idOfCanonical(const std::string& item) {
  return item.substr(item.rfind('#') + 1);
}

/* The canonical list of a canonical item path. */
std::string listOfCanonical(const std::string& item) {
  return item.substr(0, item.rfind('#'));
}

/* Every path a document holds a value or a list at. */
std::vector<std::string> allPaths(const SpecDocument& d) {
  std::vector<std::string> out = d.contentPaths();
  auto add = [&out](const std::vector<std::string>& v) {
    out.insert(out.end(), v.begin(), v.end());
  };
  add(d.formPaths());
  add(d.headlinePaths());
  add(d.codeSpecPaths());
  add(d.unitsPaths());
  add(d.changesPaths());
  for (const std::string& l : d.listPaths()) {
    out.push_back(l);
    add(d.listItems(l));
  }
  return out;
}

/* One document of a three-way merge, with its paths canonical and an item's
 * identity: its section id when the document holds it once, so an item moved
 * to another list is still the same item. */
struct Side {
  const SpecDocument* doc;
  CanonicalPaths canon;
  /* Section id → canonical item path, for ids the document holds once. */
  std::map<std::string, std::string> byId;

  Side(const SpecDocument& d, const SpecReflection& refl)
      : doc(&d), canon(d, refl) {
    std::map<std::string, int> seen;
    for (const std::string& l : d.listPaths()) {
      for (const std::string& item : d.listItems(l)) {
        const std::string& id = canon.idOf(item);
        seen[id]++;
        byId[id] = canon.of(item);
      }
    }
    for (const auto& [id, n] : seen) {
      if (n > 1)
        byId.erase(id);
    }
  }

  OptStr idPath(const std::string& id) const {
    const auto it = byId.find(id);
    return it == byId.end() ? OptStr() : OptStr(it->second);
  }

  /* The canonical item paths of the list at canonical `list`, in order;
   * nullopt when the document lacks the list's parent. */
  std::optional<std::vector<std::string>> items(const std::string& list) const {
    const OptStr p = canon.pathOf(list);
    if (!p)
      return std::nullopt;
    std::vector<std::string> out;
    for (const std::string& i : doc->listItems(*p))
      out.push_back(canon.of(i));
    return out;
  }
};

/* A compact JSON encoding of `v` (nullptr and a JSON null alike `null`), for
 * comparing data. */
void encodeInto(const JsonRef& v, std::string& out) {
  if (v == nullptr || v->type == JsonType::Null) {
    out += "null";
    return;
  }
  switch (v->type) {
  case JsonType::Bool:
    out += v->boolean ? "true" : "false";
    return;
  case JsonType::Int:
    out += std::to_string(v->integer);
    return;
  case JsonType::Float: {
    char buf[64];
    std::snprintf(buf, sizeof buf, "%.17g", v->real);
    out += buf;
    return;
  }
  case JsonType::Str:
    out += jsonEncodeStr(v->str);
    return;
  case JsonType::Array:
    out += "[";
    for (std::size_t i = 0; i < v->array.size(); i++) {
      if (i > 0)
        out += ",";
      encodeInto(v->array[i], out);
    }
    out += "]";
    return;
  case JsonType::Object:
    out += "{";
    for (std::size_t i = 0; i < v->object.size(); i++) {
      if (i > 0)
        out += ",";
      out += jsonEncodeStr(v->object[i].first) + ":";
      encodeInto(v->object[i].second, out);
    }
    out += "}";
    return;
  default:
    out += "null";
  }
}

std::string enc(const JsonRef& v) {
  std::string out;
  encodeInto(v, out);
  return out;
}

bool isNullJson(const JsonRef& v) {
  return v == nullptr || v->type == JsonType::Null;
}

JsonRef memberOf(const JsonRef& m, const std::string& key, bool* found) {
  if (m != nullptr && m->type == JsonType::Object) {
    for (const auto& kv : m->object) {
      if (kv.first == key) {
        if (found != nullptr)
          *found = true;
        return kv.second;
      }
    }
  }
  if (found != nullptr)
    *found = false;
  return nullptr;
}

JsonRef preferred(const std::string& prefer, const JsonRef& base,
                  const JsonRef& ours, const JsonRef& theirs) {
  if (prefer == "ours")
    return ours;
  if (prefer == "theirs")
    return theirs;
  return base;
}

/* `ours` and `theirs` (JSON data) merged against `base`: a keyed list's
 * entries by `itemKey`, a mapping's entries by key, any other value whole. A
 * place both changed differently takes `prefer`'s value (`base`, `ours` or
 * `theirs`) and is added to `places` as its pointer. */
JsonRef mergeData(const JsonRef& base, const JsonRef& ours,
                  const JsonRef& theirs, const std::string& itemKey,
                  const std::string& at, std::vector<std::string>& places,
                  const std::string& prefer) {
  const std::string jo = enc(ours), jt = enc(theirs), jb = enc(base);
  if (jo == jt || jt == jb)
    return ours;
  if (jo == jb)
    return theirs;
  auto isMap = [](const JsonRef& v) {
    return v != nullptr && v->type == JsonType::Object;
  };
  auto isList = [](const JsonRef& v) {
    return v != nullptr && v->type == JsonType::Array;
  };
  if (isMap(ours) && isMap(theirs) && (isNullJson(base) || isMap(base))) {
    JsonPtr out = std::make_shared<Json>(JsonType::Object);
    std::vector<std::string> keys;
    for (const auto& kv : ours->object)
      keys.push_back(kv.first);
    for (const auto& kv : theirs->object) {
      if (!contains(keys, kv.first))
        keys.push_back(kv.first);
    }
    for (const std::string& k : keys) {
      bool inO = false, inT = false, inB = false;
      const JsonRef o = memberOf(ours, k, &inO);
      const JsonRef t = memberOf(theirs, k, &inT);
      const JsonRef b = memberOf(base, k, &inB);
      const JsonRef v = mergeData(b, inO ? o : nullptr, inT ? t : nullptr, "",
                                  at + "/" + k, places, prefer);
      const bool removed = (!inO && inB && enc(t) == enc(b)) ||
                           (!inT && inB && enc(o) == enc(b));
      if (!removed && !isNullJson(v))
        out->object.emplace_back(k, std::const_pointer_cast<Json>(v));
    }
    return out;
  }
  if (!itemKey.empty() && isList(ours) && isList(theirs) &&
      (isNullJson(base) || isList(base))) {
    auto keyOf = [&itemKey](const JsonRef& e) -> OptStr {
      bool found = false;
      const JsonRef v = memberOf(e, itemKey, &found);
      if (e == nullptr || e->type != JsonType::Object || !found)
        return std::nullopt;
      return embeddedKeyString(v);
    };
    using Keyed = std::vector<std::pair<std::string, JsonRef>>;
    auto byKey = [&keyOf](const JsonRef& l) {
      Keyed out;
      if (l == nullptr || l->type != JsonType::Array)
        return out;
      for (const JsonPtr& e : l->array) {
        const OptStr k = keyOf(e);
        if (!k)
          continue;
        auto it = std::find_if(out.begin(), out.end(),
                               [&k](const auto& p) { return p.first == *k; });
        if (it == out.end())
          out.emplace_back(*k, e);
        else
          it->second = e;
      }
      return out;
    };
    auto unkeyed = [&keyOf](const JsonRef& l) {
      for (const JsonPtr& e : l->array) {
        if (!keyOf(e))
          return true;
      }
      return false;
    };
    if (unkeyed(ours) || unkeyed(theirs) || (isList(base) && unkeyed(base))) {
      places.push_back(at);
      return preferred(prefer, base, ours, theirs);
    }
    const Keyed b = byKey(base), o = byKey(ours), t = byKey(theirs);
    auto find = [](const Keyed& m, const std::string& k, bool* in) -> JsonRef {
      for (const auto& p : m) {
        if (p.first == k) {
          *in = true;
          return p.second;
        }
      }
      *in = false;
      return nullptr;
    };
    std::vector<std::string> order;
    for (const auto& p : o)
      order.push_back(p.first);
    for (const auto& p : t) {
      bool in = false;
      find(o, p.first, &in);
      if (!in)
        order.push_back(p.first);
    }
    JsonPtr out = std::make_shared<Json>(JsonType::Array);
    for (const std::string& k : order) {
      bool inO = false, inT = false, inB = false;
      const JsonRef ov = find(o, k, &inO);
      const JsonRef tv = find(t, k, &inT);
      const JsonRef bv = find(b, k, &inB);
      if (inB && !inO && enc(tv) == enc(bv))
        continue;
      if (inB && !inT && enc(ov) == enc(bv))
        continue;
      if (inB && (!inO || !inT)) {
        // Removed on one side, changed on the other.
        places.push_back(at + "/" + k);
        const JsonRef v = preferred(prefer, bv, ov, tv);
        if (!isNullJson(v))
          out->array.push_back(std::const_pointer_cast<Json>(v));
        continue;
      }
      const JsonRef v = mergeData(bv, ov, tv, "", at + "/" + k, places, prefer);
      out->array.push_back(v == nullptr ? std::make_shared<Json>(JsonType::Null)
                                        : std::const_pointer_cast<Json>(v));
    }
    return out;
  }
  places.push_back(at);
  return preferred(prefer, base, ours, theirs);
}

/* The highest `X-<n>` of the conflict blocks `doc` holds already. */
long long highestConflictId(const SpecDocument& doc) {
  long long n = 0;
  for (const std::string& p : doc.contentPaths()) {
    const std::string v = doc.content(p);
    for (std::size_t at = v.find("**X-"); at != std::string::npos;
         at = v.find("**X-", at + 1)) {
      std::size_t i = at + 4, j = i;
      while (j < v.size() && v[j] >= '0' && v[j] <= '9')
        j++;
      if (j == i)
        continue;
      const long long k = std::stoll(v.substr(i, j - i));
      if (k > n)
        n = k;
    }
  }
  return n;
}

bool isIdChar(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
         (c >= '0' && c <= '9') || c == '_' || c == '-';
}

/* The stem of an id: its trailing digits cut. */
std::string stemOf(const std::string& id) {
  std::size_t e = id.size();
  while (e > 0 && id[e - 1] >= '0' && id[e - 1] <= '9')
    e--;
  return id.substr(0, e);
}

class ThreeWay {
public:
  ThreeWay(const SpecDocument& base, const SpecDocument& ours,
           const SpecDocument& theirs, const SpecThreeWayOptions& o)
      : o_(o), model_(*o.model), refl_(*o.model), merged_(copyDocument(ours)),
        b_(base, refl_), us_(ours, refl_), th_(theirs, refl_) {
    nextConflict_ = highestConflictId(merged_);
    if (o.path)
      scope_ = identity(us_, *o.path);
  }

  SpecThreeWayResult run() {
    structure();
    values();
    applyRenames();
    for (const auto& [path, blocks] : appends_) {
      const std::string value = merged_.content(path);
      std::vector<std::string> parts;
      if (!value.empty())
        parts.push_back(value);
      parts.insert(parts.end(), blocks.begin(), blocks.end());
      merged_.setContent(path, joinOn(parts, "\n\n"));
    }
    return SpecThreeWayResult{std::move(merged_), std::move(report_)};
  }

private:
  const SpecThreeWayOptions& o_;
  const SpecModel& model_;
  SpecReflection refl_;
  SpecDocument merged_;
  Side b_, us_, th_;
  SpecThreeWayReport report_;
  long long nextConflict_ = 0;
  OptStr scope_;
  /* Blocks to append to a content value, by its path, in order. */
  std::map<std::string, std::vector<std::string>> appends_;
  /* Items both sides added under one id with different content. */
  std::set<std::string> colliding_;
  /* Their ids given a new one, old → new, and the merged paths of the items
   * taken from them. */
  std::map<std::string, std::string> renames_;
  std::vector<std::string> renameValues_; // in insertion order
  std::vector<std::string> fromTheirs_;
  /* Base items one side removed while the other changed or moved them. */
  std::set<std::string> keptRemovedByUs_, keptRemovedByThem_;

  /* The canonical form of `path` in `side`: an item the base holds once is
   * named by the base's canonical path wherever the side holds it. */
  std::string identity(const Side& side, const std::string& path) const {
    const std::string c = side.canon.of(path);
    std::vector<std::pair<std::size_t, std::size_t>> hashes; // # at, end
    for (std::size_t at = c.find('#'); at != std::string::npos;
         at = c.find('#', at + 1)) {
      std::size_t end = c.find('/', at);
      if (end == std::string::npos)
        end = c.size();
      if (end == at + 1)
        continue;
      hashes.emplace_back(at, end);
      at = end - 1;
    }
    for (std::size_t k = hashes.size(); k-- > 0;) {
      const std::string id =
          c.substr(hashes[k].first + 1, hashes[k].second - hashes[k].first - 1);
      const OptStr there = b_.idPath(id);
      const OptStr own = side.idPath(id);
      if (!there || !own)
        continue;
      const std::size_t end = hashes[k].second;
      if (c.substr(0, end) != *own)
        continue;
      return *there + c.substr(end);
    }
    return c;
  }

  bool inScope(const std::string& node) const {
    return !scope_ || under(node, *scope_) || under(*scope_, node);
  }

  /* The merged document's path for an identity, or nullopt when the merged
   * document lacks one of its items. */
  OptStr mergedPath(const std::string& node) const {
    const Side mergedSide(merged_, refl_);
    const std::vector<std::string> segs = splitOn(node, "/");
    for (std::size_t k = segs.size(); k > 0; k--) {
      const std::string& seg = segs[k - 1];
      const std::size_t hash = seg.rfind('#');
      if (hash == std::string::npos || hash + 1 == seg.size())
        continue;
      const std::string id = seg.substr(hash + 1);
      const std::string prefix = joinOn(segs, "/", 0, k);
      const OptStr here = mergedSide.idPath(id);
      const OptStr item = mergedSide.canon.pathOf(here ? *here : prefix);
      if (!item)
        continue;
      const std::string rest = joinOn(segs, "/", k);
      // An item below the one found that the merged document lacks: none.
      if (rest.find('#') != std::string::npos)
        return std::nullopt;
      return rest.empty() ? *item : *item + "/" + rest;
    }
    if (node.find('#') != std::string::npos)
      return std::nullopt;
    return node;
  }

  std::string conflict(const std::string& topic, const std::string& text,
                       const std::string& base, const std::string& ours,
                       const std::string& theirs, const std::string& path,
                       const OptStr& field = std::nullopt,
                       std::optional<std::size_t> paragraph = std::nullopt) {
    const std::string id = "X-" + std::to_string(++nextConflict_);
    report_.conflicts.push_back(
        {id, topic, path, field, paragraph, base, ours, theirs});
    return joinOn(formatConflictBlock(id, topic, text, base,
                                      {{"a", {o_.oursLabel}, ours},
                                       {"b", {o_.theirsLabel}, theirs}}),
                  "\n");
  }

  void append(const std::string& home, const std::string& block) {
    appends_[home].push_back(block);
  }

  std::string rootContent() const {
    const std::string root = *rootOf(merged_, model_);
    const SpecRoot* r = refl_.rootForSegment(root);
    const SpecClass* cls = refl_.classNamed(r == nullptr ? "" : r->type);
    const SpecField* content =
        classField(cls, "content", kSpecFieldKindContent);
    return root + "/" +
           (content == nullptr ? std::string("content")
                               : SpecReflection::fieldSegment(*content));
  }

  /* Where a block about the node at merged `path` goes. */
  std::string homeOf(const std::string& path, bool own = true) const {
    const OptStr h = blockHome(merged_, refl_, path, own);
    return h ? *h : rootContent();
  }

  /* Where a block about the value at merged `path` goes when the value cannot
   * hold it: the content of the nearest ancestor of the value's section. */
  std::string outsideOf(const std::string& path) const {
    const OptStr h = blockHome(merged_, refl_, specParentPath(path), false);
    return h ? *h : rootContent();
  }

  // ---- structure: items added, removed and moved -------------------------

  /* Where `side` holds base item `item` (a base canonical path): its
   * canonical item path there, or nullopt when it removed it. */
  OptStr whereIn(const Side& side, const std::string& item) const {
    const std::string id = idOfCanonical(item);
    const OptStr inBase = b_.idPath(id);
    if (inBase && *inBase == item)
      return side.idPath(id);
    return side.canon.pathOf(item) ? OptStr(item) : std::nullopt;
  }

  /* The identity of the list `side` holds its item `at` (canonical) in. */
  std::string listIdentity(const Side& side, const std::string& at) const {
    return identity(side, side.canon.pathOf(listOfCanonical(at)).value());
  }

  void structure() {
    std::vector<std::string> baseItems;
    for (const std::string& l : b_.doc->listPaths()) {
      for (const std::string& i : b_.doc->listItems(l))
        baseItems.push_back(b_.canon.of(i));
    }
    std::stable_sort(baseItems.begin(), baseItems.end(),
                     [](const std::string& x, const std::string& y) {
                       return countOf(x, '#') < countOf(y, '#');
                     });
    std::set<std::string> gone;
    for (const std::string& item : baseItems) {
      if (underAny(item, gone))
        continue;
      const std::string baseList = listOfCanonical(item);
      const OptStr inOurs = whereIn(us_, item);
      const OptStr inTheirs = inScope(item) ? whereIn(th_, item) : inOurs;
      const Side& theirSide = inScope(item) ? th_ : us_;
      const std::string basePath = b_.canon.pathOf(item).value();
      const std::string baseSig = itemSignature(*b_.doc, basePath);
      auto changed = [&baseSig](const Side& s, const OptStr& at) {
        return at &&
               itemSignature(*s.doc, s.canon.pathOf(*at).value()) != baseSig;
      };
      const OptStr listO =
          inOurs ? OptStr(listIdentity(us_, *inOurs)) : std::nullopt;
      const OptStr listT =
          inTheirs ? OptStr(listIdentity(theirSide, *inTheirs)) : std::nullopt;
      if (!inOurs && !inTheirs) {
        report_.removed.push_back({basePath, std::nullopt, "both", "removed"});
        gone.insert(item);
      } else if (!inTheirs) {
        const std::string at = mergedPath(item).value();
        if (changed(us_, inOurs) || listO != baseList) {
          keptRemovedByThem_.insert(item);
          append(homeOf(at), conflict("Item removed", at, "kept",
                                      listO != baseList ? "moved" : "changed",
                                      "removed", at));
        } else {
          merged_.removeListItem(at);
          report_.removed.push_back(
              {basePath, std::nullopt, "theirs", "removed"});
          gone.insert(item);
        }
      } else if (!inOurs) {
        if (changed(th_, inTheirs) || listT != baseList) {
          const OptStr added = insertFromTheirs(*inTheirs, *th_.doc);
          if (added) {
            keptRemovedByUs_.insert(item);
            append(homeOf(*added),
                   conflict("Item removed", *added, "kept", "removed",
                            listT != baseList ? "moved" : "changed", *added));
          }
        } else {
          report_.removed.push_back(
              {basePath, std::nullopt, "ours", "removed"});
          gone.insert(item);
        }
      } else if (listO != listT) {
        // Moved to another list on one side, or to different ones.
        if (listO == baseList) {
          moveToList(item, *inTheirs);
        } else if (listT != baseList) {
          const std::string at = mergedPath(item).value();
          append(homeOf(at),
                 conflict("Item moved", at, "in " + baseList,
                          "moved to " + *listO, "moved to " + *listT, at));
        } else {
          report_.moved.push_back(
              {mergedPath(item).value(), std::nullopt, "ours", "moved"});
        }
      } else if (listO != baseList) {
        report_.moved.push_back(
            {mergedPath(item).value(), std::nullopt, "both", "moved"});
      }
    }

    // Items added; order within each base list.
    std::vector<std::string> lists;
    for (const std::string& l : th_.doc->listPaths()) {
      const std::string c = th_.canon.of(l);
      if (!contains(lists, c))
        lists.push_back(c);
    }
    std::stable_sort(lists.begin(), lists.end(),
                     [](const std::string& x, const std::string& y) {
                       return countOf(x, '#') < countOf(y, '#');
                     });
    for (const std::string& list : lists)
      addedItems(list);
    for (const std::string& l : b_.doc->listPaths())
      order(b_.canon.of(l));
    std::set<std::string> theirIds;
    for (const std::string& l : th_.doc->listPaths()) {
      for (const std::string& i : th_.doc->listItems(l))
        theirIds.insert(identity(th_, i));
    }
    for (const std::string& l : us_.doc->listPaths()) {
      for (const std::string& i : us_.doc->listItems(l)) {
        const std::string& id = us_.canon.idOf(i);
        if (b_.idPath(id) || b_.canon.pathOf(us_.canon.of(i)))
          continue;
        std::set<std::string> addedCanon;
        for (const SpecThreeWayChange& a : report_.added)
          addedCanon.insert(us_.canon.of(a.path));
        if (underAny(us_.canon.of(i), addedCanon))
          continue;
        const OptStr at = mergedPath(identity(us_, i));
        if (!at)
          continue;
        report_.added.push_back(
            {*at, std::nullopt,
             theirIds.count(identity(us_, i)) != 0 ? "both" : "ours", "added"});
      }
    }
  }

  /* Adds item `item` of `src` (canonical in theirs) to its merged list, after
   * the item that precedes it in theirs, with everything under it as `src`
   * holds it at `srcPath` (default: `item` in theirs); answers its merged
   * path, or nullopt when the merged document lacks the list's parent. */
  OptStr insertFromTheirs(const std::string& item, const SpecDocument& src,
                          const OptStr& srcPath = std::nullopt,
                          const OptStr& sectionId = std::nullopt) {
    const std::string list = listOfCanonical(item);
    const OptStr listPath =
        mergedPath(identity(th_, th_.canon.pathOf(list).value()));
    if (!listPath)
      return std::nullopt;
    const std::vector<std::string> theirsItems = th_.items(list).value();
    const long long k = indexOf(theirsItems, item);
    const std::vector<std::string> ids = merged_.listItems(*listPath);
    OptStr anchor;
    for (long long p = k - 1; p >= 0; p--) {
      const OptStr at = mergedPath(identity(
          th_,
          th_.canon.pathOf(theirsItems[static_cast<std::size_t>(p)]).value()));
      if (at && contains(ids, *at)) {
        anchor = at;
        break;
      }
    }
    const std::size_t at =
        !anchor ? 0 : static_cast<std::size_t>(indexOf(ids, *anchor) + 1);
    std::string path = merged_.addListItemWithSectionId(
        *listPath, sectionId ? *sectionId : idOfCanonical(item));
    if (at < ids.size())
      path =
          merged_.moveListItem(model_, path, static_cast<long long>(at)).path;
    copyItem(src, srcPath ? *srcPath : th_.canon.pathOf(item).value(), merged_,
             path, nullptr, refl_);
    fromTheirs_.push_back(path);
    return path;
  }

  /* Moves the merged item of base item `item` to the list they moved it to,
   * as ours holds it: their value changes come with the values. */
  void moveToList(const std::string& item, const std::string& theirsItem) {
    const std::string from = mergedPath(item).value();
    const SpecDocument snapshot = copyDocument(merged_);
    merged_.removeListItem(from);
    const OptStr to = insertFromTheirs(theirsItem, snapshot, from);
    if (!to) {
      merged_.loadJson(snapshot.toJson());
      return;
    }
    report_.moved.push_back({*to, std::nullopt, "theirs", "moved"});
  }

  /* A new id for their item that collided with ours on `id`: the same stem,
   * numbered above every id of that stem in the merged document, in theirs
   * and in the base. */
  std::string freshId(const std::string& id) const {
    const std::string stem = stemOf(id);
    long long top = 0;
    auto consider = [&top, &stem](const std::string& x) {
      if (x.size() <= stem.size() || x.compare(0, stem.size(), stem) != 0)
        return;
      const std::string digits = x.substr(stem.size());
      if (!std::all_of(digits.begin(), digits.end(),
                       [](char c) { return c >= '0' && c <= '9'; }))
        return;
      top = std::max(top, std::stoll(digits));
    };
    for (const SpecDocument* d : {&merged_, th_.doc, b_.doc}) {
      const Side side(*d, refl_);
      for (const std::string& l : d->listPaths()) {
        for (const std::string& i : d->listItems(l))
          consider(side.canon.idOf(i));
      }
    }
    for (const std::string& used : renameValues_)
      consider(used);
    return stem + std::to_string(top + 1);
  }

  /* Takes the items they added to `list` (canonical). */
  void addedItems(const std::string& list) {
    if (!inScope(list))
      return;
    const auto theirs = th_.items(list);
    if (!theirs)
      return;
    const auto ours = us_.items(list);
    for (const std::string& item : *theirs) {
      const std::string id = idOfCanonical(item);
      if (b_.idPath(id) || b_.canon.pathOf(item))
        continue;
      const std::string theirSig =
          itemSignature(*th_.doc, th_.canon.pathOf(item).value());
      if (ours && contains(*ours, item)) {
        // Both added an item under this id: alike, it is one item and its
        // values merge; different, the ids collided and theirs is added
        // beside ours under a new id.
        if (itemSignature(*us_.doc, us_.canon.pathOf(item).value()) == theirSig)
          continue;
        const std::string fresh = freshId(id);
        const OptStr at = insertFromTheirs(item, *th_.doc, std::nullopt, fresh);
        if (at) {
          colliding_.insert(item);
          renames_[id] = fresh;
          renameValues_.push_back(fresh);
          report_.added.push_back({*at, std::nullopt, "theirs", "added"});
          report_.renamed.push_back({id, fresh, *at});
        }
        continue;
      }
      // Ours added the same item to another list: it is there already.
      const OptStr elsewhere = us_.idPath(id);
      if (elsewhere &&
          itemSignature(*us_.doc, us_.canon.pathOf(*elsewhere).value()) ==
              theirSig)
        continue;
      const OptStr at = insertFromTheirs(item, *th_.doc);
      if (at)
        report_.added.push_back({*at, std::nullopt, "theirs", "added"});
    }
  }

  /* Applies their moves within the base list `list` (canonical). */
  void order(const std::string& list) {
    if (!inScope(list))
      return;
    const OptStr listPath = mergedPath(list);
    const auto baseIds = b_.items(list);
    if (!listPath || !baseIds)
      return;
    auto kept = [&](const Side& s) {
      std::vector<std::string> out;
      for (const std::string& i :
           s.items(list).value_or(std::vector<std::string>())) {
        if (contains(*baseIds, i))
          out.push_back(i);
      }
      return out;
    };
    const std::vector<std::string> ok = kept(us_), tk = kept(th_);
    std::vector<std::string> keptBase, ok2, tk2;
    for (const std::string& i : *baseIds) {
      if (contains(ok, i) && contains(tk, i))
        keptBase.push_back(i);
    }
    for (const std::string& i : ok) {
      if (contains(keptBase, i))
        ok2.push_back(i);
    }
    for (const std::string& i : tk) {
      if (contains(keptBase, i))
        tk2.push_back(i);
    }
    const std::set<std::string> movedO = moved(keptBase, ok2);
    const std::set<std::string> movedT = moved(keptBase, tk2);
    for (const std::string& id : ok2) {
      if (movedO.count(id) != 0 && movedT.count(id) == 0)
        report_.moved.push_back(
            {mergedPath(id).value(), std::nullopt, "ours", "moved"});
    }
    for (const std::string& id : tk2) {
      if (movedT.count(id) == 0)
        continue;
      const std::string at = mergedPath(id).value();
      if (movedO.count(id) != 0) {
        auto before = [&id](const std::vector<std::string>& l) -> OptStr {
          const long long k = indexOf(l, id);
          return k == 0 ? OptStr() : OptStr(l[static_cast<std::size_t>(k - 1)]);
        };
        if (before(ok2) == before(tk2)) {
          report_.moved.push_back({at, std::nullopt, "both", "moved"});
          continue;
        }
        append(homeOf(at),
               conflict(
                   "Item moved", at,
                   "position " + std::to_string(indexOf(keptBase, id) + 1),
                   "moved to position " + std::to_string(indexOf(ok2, id) + 1),
                   "moved to position " + std::to_string(indexOf(tk2, id) + 1),
                   at));
        continue;
      }
      // Theirs alone moved it: after its predecessor in theirs.
      const long long k = indexOf(tk2, id);
      const std::vector<std::string> items = merged_.listItems(*listPath);
      long long to = 0;
      for (long long p = k - 1; p >= 0; p--) {
        const OptStr pp = mergedPath(tk2[static_cast<std::size_t>(p)]);
        if (pp && *pp != at && contains(items, *pp)) {
          std::vector<std::string> without = items;
          without.erase(std::find(without.begin(), without.end(), at));
          to = indexOf(without, *pp) + 1;
          break;
        }
      }
      merged_.moveListItem(model_, at, to);
      report_.moved.push_back(
          {mergedPath(id).value(), std::nullopt, "theirs", "moved"});
    }
  }

  // ---- values -------------------------------------------------------------

  std::map<std::string, std::string> read(const Side& s) const {
    const SpecDocument& d = *s.doc;
    std::map<std::string, std::string> out;
    auto key = [&](const char* kind, const std::string& path,
                   const std::string& field = "") {
      return std::string(kind) + '\0' + identity(s, path) + '\0' + field;
    };
    for (const std::string& p : d.contentPaths())
      out[key("c", p)] = d.content(p);
    for (const std::string& p : d.formPaths()) {
      for (const std::string& f : d.formFieldNames(p))
        out[key("f", p, f)] = d.formField(p, f);
    }
    for (const std::string& p : d.headlinePaths())
      out[key("h", p)] = d.headline(p);
    for (const std::string& p : d.codeSpecPaths())
      out[key("s", p)] = d.codeSpec(p);
    for (const std::string& p : d.unitsPaths())
      out[key("u", p)] = d.units(p);
    for (const std::string& p : d.changesPaths())
      out[key("x", p)] =
          joinOn(d.changes(p).value_or(std::vector<std::string>()), ",");
    return out;
  }

  static OptStr lookup(const std::map<std::string, std::string>& m,
                       const std::string& k) {
    const auto it = m.find(k);
    return it == m.end() ? OptStr() : OptStr(it->second);
  }

  static std::string kindOf(const OptStr& from, const OptStr& to) {
    return !from ? "added" : !to ? "removed" : "changed";
  }

  void values() {
    const auto bv = read(b_), ov = read(us_), tv = read(th_);
    std::set<std::string> keys;
    for (const auto* m : {&bv, &ov, &tv}) {
      for (const auto& kv : *m)
        keys.insert(kv.first);
    }
    for (const std::string& k : keys) {
      const std::size_t z1 = k.find('\0');
      const std::size_t z2 = k.find('\0', z1 + 1);
      const std::string kind = k.substr(0, z1);
      const std::string node = k.substr(z1 + 1, z2 - z1 - 1);
      const std::string fieldText = k.substr(z2 + 1);
      const OptStr field = fieldText.empty() ? OptStr() : OptStr(fieldText);
      const OptStr rawBase = lookup(bv, k);
      OptStr rawOurs = lookup(ov, k);
      OptStr rawTheirs = inScope(node) ? lookup(tv, k) : rawOurs;
      // An item one side removed and the other kept changed stands as the
      // keeping side holds it; its values are not merged again.
      if (underAny(node, keptRemovedByThem_))
        rawTheirs = rawOurs;
      if (underAny(node, keptRemovedByUs_))
        rawOurs = rawTheirs;
      // Their item under a colliding id was added under a new one.
      if (underAny(node, colliding_))
        rawTheirs = rawOurs;
      if (kind == "x" && !o_.mergeChangeIds)
        continue;
      // Compared as the view reads them, written as each side holds them.
      auto seen = [&](const OptStr& v) -> OptStr {
        if (!v || kind == "x" || !o_.view)
          return v;
        return o_.view(*v);
      };
      const OptStr base = seen(rawBase), ours = seen(rawOurs),
                   theirs = seen(rawTheirs);
      const OptStr label = kind == "h"   ? OptStr("headline")
                           : kind == "s" ? OptStr("codeSpec")
                           : kind == "u" ? OptStr("units")
                           : kind == "x" ? OptStr("changes")
                                         : field;
      const OptStr path = mergedPath(node);
      if (!path)
        continue;
      if (ours == theirs) {
        if (ours != base) {
          const char* from =
              underAny(node, keptRemovedByThem_) || underAny(node, colliding_)
                  ? "ours"
              : underAny(node, keptRemovedByUs_) ? "theirs"
                                                 : "both";
          report_.merged.push_back({*path, label, from, kindOf(base, ours)});
        }
        continue;
      }
      if (theirs == base) {
        report_.merged.push_back({*path, label, "ours", kindOf(base, ours)});
        continue;
      }
      if (kind == "x") {
        mergeChanges(*path, base, ours, theirs);
        continue;
      }
      // A derived value both sides changed is no conflict: ours stands.
      if (kind == "f" && ours != base && isDerived(*path, *field)) {
        report_.merged.push_back({*path, label, "ours", kindOf(base, ours)});
        continue;
      }
      if (ours == base) {
        put(kind, *path, field, rawTheirs);
        report_.merged.push_back(
            {*path, label, "theirs", kindOf(base, theirs)});
        continue;
      }
      // Both changed, differently: the base (or ours) stays, and a block.
      put(kind, *path, field, o_.conflictKeepsOurs ? rawOurs : rawBase);
      const std::string b = base.value_or(""), u = ours.value_or(""),
                        t = theirs.value_or("");
      if (kind == "c") {
        mergeContent(*path, rawBase.value_or(""), rawOurs.value_or(""),
                     rawTheirs.value_or(""));
      } else if (kind == "f") {
        append(*path,
               conflict(isText(refl_, *path, field) ? "Conflicting changes"
                                                    : "Value changed",
                        *path + " " + *field, b, u, t, *path, field));
      } else if (kind == "h") {
        append(homeOf(*path), conflict("Headline changed", *path, b, u, t,
                                       *path, std::string("headline")));
      } else {
        append(homeOf(*path), conflict("Value changed", *path + " " + *label, b,
                                       u, t, *path, label));
      }
    }
  }

  /* Whether `field` of the form at `path` is derived (`Field.derivedFrom`). */
  bool isDerived(const std::string& path, const std::string& field) const {
    const auto res = refl_.resolve(path);
    if (!res || res->field == nullptr)
      return false;
    for (const FormFieldSpec& f : res->field->formFields) {
      if (f.name == field)
        return f.derivedFrom.has_value();
    }
    return false;
  }

  /* Carries the renames into the values of the items taken from them. */
  void applyRenames() {
    if (renames_.empty())
      return;
    std::vector<std::string> ids;
    for (const auto& kv : renames_)
      ids.push_back(kv.first);
    std::stable_sort(ids.begin(), ids.end(),
                     [](const std::string& a, const std::string& b) {
                       return a.size() > b.size();
                     });
    auto rename = [&](const std::string& v) {
      std::string out;
      std::size_t i = 0;
      while (i < v.size()) {
        bool done = false;
        if (i == 0 || !isIdChar(v[i - 1])) {
          for (const std::string& id : ids) {
            if (v.compare(i, id.size(), id) != 0)
              continue;
            const std::size_t e = i + id.size();
            if (e < v.size() && isIdChar(v[e]))
              continue;
            out += renames_.at(id);
            i = e;
            done = true;
            break;
          }
        }
        if (!done)
          out += v[i++];
      }
      return out;
    };
    auto taken = [&](const std::string& p) {
      for (const std::string& t : fromTheirs_) {
        if (p == t || under(p, t))
          return true;
      }
      return false;
    };
    for (const std::string& p : merged_.contentPaths()) {
      if (!taken(p))
        continue;
      const std::string v = merged_.content(p);
      const std::string r = rename(v);
      if (r != v)
        merged_.setContent(p, r);
    }
    for (const std::string& p : merged_.formPaths()) {
      if (!taken(p))
        continue;
      for (const std::string& f : merged_.formFieldNames(p)) {
        const std::string v = merged_.formField(p, f);
        const std::string r = rename(v);
        if (r != v)
          merged_.setFormField(p, f, r);
      }
    }
  }

  void put(const std::string& kind, const std::string& path,
           const OptStr& field, const OptStr& value) {
    const std::string v = value.value_or("");
    if (kind == "c")
      merged_.setContent(path, v);
    else if (kind == "f")
      merged_.setFormField(path, *field, v);
    else if (kind == "h")
      merged_.setHeadline(path, v);
    else if (kind == "s")
      merged_.setCodeSpec(path, v);
    else if (kind == "u")
      merged_.setUnits(path, v);
  }

  /* Heading change ids, merged as sets. */
  void mergeChanges(const std::string& path, const OptStr& base,
                    const OptStr& ours, const OptStr& theirs) {
    auto split = [](const OptStr& v) {
      return !v || v->empty() ? std::vector<std::string>() : splitOn(*v, ",");
    };
    const auto b0 = split(base), o0 = split(ours), t0 = split(theirs);
    std::vector<std::string> out;
    for (const std::string& x : o0) {
      if (!contains(b0, x) || contains(t0, x))
        out.push_back(x);
    }
    for (const std::string& x : t0) {
      if (!contains(b0, x) && !contains(o0, x))
        out.push_back(x);
    }
    merged_.setChanges(path, out);
    report_.merged.push_back({path, std::string("changes"), "both", "changed"});
  }

  /* A content value both sides changed: an embedded value as data, a typed
   * leaf as a value, a text paragraph by paragraph. */
  void mergeContent(const std::string& path, const std::string& base,
                    const std::string& ours, const std::string& theirs) {
    const auto def = specEmbeddedContentAt(model_, path);
    if (def && mergeEmbedded(path, *def, base, ours, theirs))
      return;
    if (!isText(refl_, path, std::nullopt)) {
      append(outsideOf(path),
             conflict("Value changed", path, base, ours, theirs, path));
      return;
    }
    auto seen = [&](const std::string& v) { return o_.view ? o_.view(v) : v; };
    auto units = [](const std::string& v) {
      std::vector<std::string> out;
      for (const review_internal::ReviewPiece& p :
           review_internal::reviewPieces(v))
        out.push_back(p.text);
      return out;
    };
    const auto bu = units(seen(base)), ou = units(seen(ours)),
               tu = units(seen(theirs));
    const auto rb = units(base), ro = units(ours), rt = units(theirs);
    const bool aligned = rb.size() == bu.size() && ro.size() == ou.size() &&
                         rt.size() == tu.size();
    if (!aligned || bu.size() != ou.size() || bu.size() != tu.size()) {
      const std::string kept = o_.conflictKeepsOurs ? ours : base;
      std::vector<std::string> parts;
      if (!kept.empty())
        parts.push_back(kept);
      parts.push_back(
          conflict("Conflicting changes", path, base, ours, theirs, path));
      merged_.setContent(path, joinOn(parts, "\n\n"));
      return;
    }
    std::vector<std::string> out;
    for (std::size_t u = 0; u < bu.size(); u++) {
      if (ou[u] == tu[u] || tu[u] == bu[u]) {
        out.push_back(ro[u]);
      } else if (ou[u] == bu[u]) {
        out.push_back(rt[u]);
      } else {
        out.push_back(o_.conflictKeepsOurs ? ro[u] : rb[u]);
        out.push_back(conflict("Conflicting changes",
                               path + ", paragraph " + std::to_string(u), rb[u],
                               ro[u], rt[u], path, std::nullopt, u));
      }
    }
    merged_.setContent(path, joinOn(out, "\n\n"));
    report_.merged.push_back({path, std::nullopt, "both", "changed"});
  }

  /* An embedded value both sides changed, merged as data; false when one of
   * the three does not read as YAML. */
  bool mergeEmbedded(const std::string& path, const SpecEmbeddedContent& def,
                     const std::string& base, const std::string& ours,
                     const std::string& theirs) {
    bool unread = false;
    auto data = [&](const std::string& raw) -> JsonRef {
      const std::string v = o_.view ? o_.view(raw) : raw;
      if (v.empty())
        return nullptr;
      if (isEmbeddedRenditionText(v)) {
        unread = true;
        return nullptr;
      }
      const SpecEmbeddedParse p = parseEmbeddedYaml(v);
      if (!p.ok()) {
        unread = true;
        return nullptr;
      }
      return p.value;
    };
    const JsonRef bd = data(base), od = data(ours), td = data(theirs);
    if (unread)
      return false;
    std::vector<std::string> places;
    const JsonRef withBase =
        mergeData(bd, od, td, def.itemKey, "", places, "base");
    auto text = [&](const JsonRef& v) -> std::string {
      if (isNullJson(v))
        return "";
      std::string yaml = writeEmbeddedYaml(v);
      while (!yaml.empty() && (yaml.back() == ' ' || yaml.back() == '\n' ||
                               yaml.back() == '\t' || yaml.back() == '\r'))
        yaml.pop_back();
      const OptStr c = embeddedCanonicalText(model_, path, yaml);
      return c ? *c : yaml;
    };
    if (places.empty()) {
      merged_.setContent(path, text(withBase));
      report_.merged.push_back({path, std::nullopt, "both", "changed"});
      return true;
    }
    std::vector<std::string> none;
    const JsonRef withOurs =
        mergeData(bd, od, td, def.itemKey, "", none, "ours");
    const JsonRef withTheirs =
        mergeData(bd, od, td, def.itemKey, "", none, "theirs");
    // The YAML holds no block: the value keeps the base's places (or ours),
    // and the block, at the nearest ancestor's content, names the value.
    merged_.setContent(path, o_.conflictKeepsOurs ? ours : text(withBase));
    append(outsideOf(path),
           conflict("Conflicting changes", path, text(withBase), text(withOurs),
                    text(withTheirs), path));
    return true;
  }
};

} // namespace

namespace review_merge_detail {

std::map<std::string, std::string> uniqueItemIds(const SpecDocument& doc,
                                                 const SpecReflection& refl) {
  return Side(doc, refl).byId;
}

} // namespace review_merge_detail

SpecThreeWayResult mergeThreeWay(const SpecDocument& base,
                                 const SpecDocument& ours,
                                 const SpecDocument& theirs,
                                 const SpecThreeWayOptions& options) {
  return ThreeWay(base, ours, theirs, options).run();
}

std::vector<std::pair<std::string, SpecDocument>> splitIntoFragments(
    const SpecModel& model, const SpecDocument& merged,
    const std::vector<std::pair<std::string, SpecDocument>>& fragments) {
  const SpecReflection refl(model);
  std::map<std::string, std::string> owner;
  for (const auto& [name, doc] : fragments) {
    const CanonicalPaths canon(doc, refl);
    for (const std::string& p : allPaths(doc))
      owner.emplace(canon.of(p), name);
  }
  const CanonicalPaths canon(merged, refl);
  auto ownerOf = [&](const std::string& path) {
    const std::vector<std::string> segs = splitOn(canon.of(path), "/");
    for (std::size_t k = segs.size(); k > 0; k--) {
      const auto o = owner.find(joinOn(segs, "/", 0, k));
      if (o != owner.end())
        return o->second;
    }
    return fragments.front().first;
  };
  const DocumentJson json = merged.toJson();
  std::map<std::string, DocumentJson> out;
  for (const auto& [p, v] : json.content)
    out[ownerOf(p)].content[p] = v;
  for (const auto& [p, v] : json.forms)
    out[ownerOf(p)].forms[p] = v;
  for (const auto& [p, v] : json.lists)
    out[ownerOf(p)].lists[p] = v;
  for (const auto& [p, v] : json.headlines)
    out[ownerOf(p)].headlines[p] = v;
  for (const auto& [p, v] : json.codeSpecs)
    out[ownerOf(p)].codeSpecs[p] = v;
  for (const auto& [p, v] : json.units)
    out[ownerOf(p)].units[p] = v;
  for (const auto& [p, v] : json.changes)
    out[ownerOf(p)].changes[p] = v;
  std::vector<std::pair<std::string, SpecDocument>> result;
  for (const auto& [name, doc] : fragments) {
    (void)doc;
    SpecDocument d;
    d.loadJson(out[name]);
    result.emplace_back(name, std::move(d));
  }
  return result;
}

} // namespace som
