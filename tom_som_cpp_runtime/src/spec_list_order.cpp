/* spec_list_order — the positional numbering of a document's lists (see
 * spec_list_order_internal.hpp). */
#include "spec_list_order_internal.hpp"

#include <algorithm>
#include <utility>

#include "spec_document_set_internal.hpp"

namespace som {

namespace {

using RenameMap = std::map<std::string, std::string>;

std::string renameKey(const std::string& key, const RenameMap& map) {
  if (map.empty())
    return key;
  auto hit = map.find(key);
  if (hit != map.end())
    return hit->second;
  // The item a key lies beneath is one of its prefixes ending at a '/'.
  for (std::size_t at = key.find('/'); at != std::string::npos && at > 0;
       at = key.find('/', at + 1)) {
    auto to = map.find(key.substr(0, at));
    if (to != map.end())
      return to->second + key.substr(at);
  }
  return key;
}

template <typename V>
std::map<std::string, V> renameStore(const std::map<std::string, V>& store,
                                     const RenameMap& map) {
  std::map<std::string, V> out;
  for (const auto& kv : store)
    out[renameKey(kv.first, map)] = kv.second;
  return out;
}

std::size_t depthOf(const std::string& path) {
  return static_cast<std::size_t>(std::count(path.begin(), path.end(), '/')) +
         1;
}

} // namespace

std::string specItemId(const SpecReflection& refl, const SpecDocument& doc,
                       const std::string& item) {
  return specSetEffectiveItemId(refl, doc, item);
}

std::string specRenamedPath(const std::map<std::string, std::string>& renamed,
                            const std::string& path) {
  const std::string* best = nullptr;
  const std::string* to = nullptr;
  for (const auto& kv : renamed) {
    const std::string& old = kv.first;
    const bool hit = path == old || (path.size() > old.size() &&
                                     path.compare(0, old.size(), old) == 0 &&
                                     path[old.size()] == '/');
    if (hit && (best == nullptr || old.size() > best->size())) {
      best = &old;
      to = &kv.second;
    }
  }
  return best == nullptr ? path : *to + path.substr(best->size());
}

std::map<std::string, std::string> specRenumberLists(
    const SpecModel& model, SpecDocument& doc,
    const std::map<std::string, std::vector<std::string>>& orders) {
  const DocumentJson json = doc.toJson();
  if (json.lists.empty())
    return {};

  // Lists already positional, in their order, with an exact counter: nothing.
  auto positional = [&](const std::string& list, const DocListEntry& spec) {
    const std::vector<std::string>& items = spec.items;
    auto o = orders.find(list);
    if (o != orders.end()) {
      for (std::size_t i = 0; i < o->second.size(); i++) {
        if (i >= items.size() || o->second[i] != items[i])
          return false;
      }
    }
    for (std::size_t i = 0; i < items.size(); i++) {
      if (items[i] != list + "-" + std::to_string(i + 1))
        return false;
    }
    return spec.seq == static_cast<long long>(items.size());
  };

  std::vector<std::string> keys;
  for (const auto& kv : json.lists) {
    if (!positional(kv.first, kv.second))
      keys.push_back(kv.first);
  }
  if (keys.empty())
    return {};

  // The ids an anonymous item must keep when its position changes, read
  // before anything moves.
  const SpecReflection refl(model);
  std::map<std::string, std::string> pins;
  for (const auto& kv : orders) {
    const std::vector<std::string> items = doc.listItems(kv.first);
    const std::vector<std::string>& order = kv.second;
    for (std::size_t i = 0; i < order.size(); i++) {
      const std::string& item = order[i];
      if (doc.itemSectionIdOpt(item) != nullptr)
        continue;
      auto pos = std::find(items.begin(), items.end(), item);
      if (pos == items.end() ||
          static_cast<std::size_t>(pos - items.begin()) != i) {
        pins[item] = specItemId(refl, doc, item);
      }
    }
  }

  // Inner lists first (deepest path first; the key breaks ties, so the pass
  // is the same in every runtime).
  std::sort(keys.begin(), keys.end(),
            [](const std::string& a, const std::string& b) {
              const std::size_t da = depthOf(a);
              const std::size_t db = depthOf(b);
              return da != db ? da > db : a < b;
            });
  std::vector<RenameMap> steps;
  DocumentJson current = json;
  for (const std::string& list : keys) {
    const DocListEntry& spec = current.lists.at(list);
    auto o = orders.find(list);
    const std::vector<std::string> order =
        o != orders.end() ? o->second : spec.items;
    RenameMap map;
    for (std::size_t i = 0; i < order.size(); i++) {
      const std::string to = list + "-" + std::to_string(i + 1);
      if (order[i] != to)
        map[order[i]] = to;
    }
    std::map<std::string, std::string> storedIds = spec.ids;
    for (const std::string& item : order) {
      auto pin = pins.find(item);
      if (pin != pins.end() && storedIds.count(item) == 0)
        storedIds[item] = pin->second;
    }
    DocumentJson next;
    if (map.empty()) {
      next.content = current.content;
      next.forms = current.forms;
      next.headlines = current.headlines;
      next.codeSpecs = current.codeSpecs;
      next.units = current.units;
      next.changes = current.changes;
    } else {
      next.content = renameStore(current.content, map);
      next.forms = renameStore(current.forms, map);
      next.headlines = renameStore(current.headlines, map);
      next.codeSpecs = renameStore(current.codeSpecs, map);
      next.units = renameStore(current.units, map);
      next.changes = renameStore(current.changes, map);
    }
    for (const auto& kv : current.lists) {
      DocListEntry other = kv.second;
      if (kv.first == list) {
        other.seq = static_cast<long long>(order.size());
        other.items.clear();
        for (const std::string& i : order)
          other.items.push_back(renameKey(i, map));
        if (!storedIds.empty()) {
          other.ids.clear();
          for (const std::string& i : order) {
            auto id = storedIds.find(i);
            if (id != storedIds.end())
              other.ids[renameKey(i, map)] = id->second;
          }
        }
      } else if (!map.empty()) {
        for (std::string& i : other.items)
          i = renameKey(i, map);
        other.ids = renameStore(other.ids, map);
      }
      next.lists[map.empty() ? kv.first : renameKey(kv.first, map)] =
          std::move(other);
    }
    current = std::move(next);
    if (!map.empty())
      steps.push_back(std::move(map));
  }
  doc.loadJson(current);

  // Every item path that moved, composed over the steps.
  std::map<std::string, std::string> renamed;
  for (const auto& kv : json.lists) {
    for (const std::string& item : kv.second.items) {
      std::string now = item;
      for (const RenameMap& step : steps)
        now = renameKey(now, step);
      if (now != item)
        renamed[item] = now;
    }
  }
  return renamed;
}

} // namespace som
