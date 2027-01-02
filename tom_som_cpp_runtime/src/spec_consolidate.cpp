/* spec_consolidate — see include/spec_consolidate.hpp. */
#include "spec_consolidate.hpp"

#include <algorithm>
#include <deque>
#include <map>
#include <regex>
#include <tuple>

#include "spec_release_folder.hpp"

namespace som {

namespace {

std::string js(const SpecOptStr& v) { return v ? jsonEncodeStr(*v) : "null"; }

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

bool contains(const std::vector<std::string>& v, const std::string& s) {
  return std::find(v.begin(), v.end(), s) != v.end();
}

/* Adds `s` to the insertion-ordered set `v`. */
void addTo(std::vector<std::string>& v, const std::string& s) {
  if (!contains(v, s))
    v.push_back(s);
}

std::string join(const std::vector<std::string>& v, const std::string& sep) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : sep) + v[i];
  return out;
}

std::string versionOf(const std::string& key) {
  return key.substr(0, key.find(':'));
}

std::optional<long long> majorOf(const SpecOptStr& version) {
  static const std::regex re("^([0-9]+)\\.");
  std::smatch m;
  const std::string v = version.value_or("");
  if (!std::regex_search(v, m, re))
    return std::nullopt;
  try {
    return std::stoll(m[1].str());
  } catch (const std::exception&) {
    return std::nullopt;
  }
}

long long itemNumber(const std::string& key) {
  static const std::regex re("([0-9]+)$");
  std::smatch m;
  if (!std::regex_search(key, m, re))
    return 0;
  try {
    return std::stoll(m[1].str());
  } catch (const std::exception&) {
    return 0;
  }
}

struct Item {
  std::string key, release;
  SpecOptStr title, status, replaces;
  const SpecChangeItem* own = nullptr;
  std::vector<std::string> delivering, viaReplay, replayedBy;
};

const std::vector<std::string> kFeatureRegistry = {"FPE"};
const std::vector<std::string> kRequirementRegistries = {"FRE", "TERQ", "SECRQ",
                                                         "ORRQ"};
const std::vector<std::string> kStageRegistry = {"STAGE"};

} // namespace

const char*
specConsolidationFindingCodeName(SpecConsolidationFindingCode code) {
  switch (code) {
  case SpecConsolidationFindingCode::DeliveredWithoutRelease:
    return "deliveredWithoutRelease";
  case SpecConsolidationFindingCode::DeliveredTwice:
    return "deliveredTwice";
  case SpecConsolidationFindingCode::NotReleased:
    return "notReleased";
  case SpecConsolidationFindingCode::BaseMissing:
    return "baseMissing";
  }
  return "";
}

std::string SpecConsolidationFinding::toJson() const {
  return std::string("{\"code\":") +
         jsonEncodeStr(specConsolidationFindingCodeName(code)) +
         ",\"release\":" + jsonEncodeStr(release) +
         ",\"document\":" + jsonEncodeStr(document) +
         ",\"concerns\":" + js(concerns) +
         ",\"message\":" + jsonEncodeStr(message) + "}";
}

std::string SpecConsolidatedEntry::toJson() const {
  return "{\"id\":" + jsonEncodeStr(id) +
         ",\"deliveredBy\":" + js(deliveredBy) +
         ",\"deliveredIn\":" + jl(deliveredIn) +
         ",\"switchedOffIn\":" + jl(switchedOffIn) +
         ",\"planned\":" + (planned ? "true" : "false") + "}";
}

std::string SpecConsolidatedItem::toJson() const {
  return "{\"item\":" + jsonEncodeStr(item) +
         ",\"release\":" + jsonEncodeStr(release) + ",\"title\":" + js(title) +
         ",\"status\":" + js(status) + ",\"replaces\":" + js(replaces) +
         ",\"delivered\":" + (delivered ? "true" : "false") +
         ",\"deliveredIn\":" + jl(deliveredIn) + ",\"lines\":" + jl(lines) +
         ",\"replayedBy\":" + jl(replayedBy) + "}";
}

std::string SpecNotDeliveredItem::toJson() const {
  return "{\"item\":" + jsonEncodeStr(item) + ",\"title\":" + js(title) +
         ",\"status\":" + js(status) +
         ",\"recorded\":" + (recorded ? "true" : "false") + "}";
}

std::string SpecNotDeliveredFeature::toJson() const {
  return "{\"feature\":" + jsonEncodeStr(feature) +
         ",\"release\":" + js(release) + ",\"dependency\":" + js(dependency) +
         "}";
}

std::string SpecNotDelivered::toJson() const {
  return "{\"items\":" + jo(items) + ",\"switchedOff\":" + jo(switchedOff) +
         ",\"stages\":" + jl(stages) + "}";
}

std::string SpecOpenDependencyChange::toJson() const {
  return "{\"release\":" + js(release) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"title\":" + js(title) + ",\"status\":" + js(status) +
         ",\"provider\":" + js(provider) + "}";
}

std::string SpecConsolidation::toJson() const {
  return "{\"product\":" + js(product) + ",\"major\":" +
         (major ? std::to_string(*major) : std::string("null")) +
         ",\"releases\":" + jl(releases) + ",\"leftOut\":" + jl(leftOut) +
         ",\"features\":" + jo(features) +
         ",\"requirements\":" + jo(requirements) + ",\"stages\":" + jo(stages) +
         ",\"items\":" + jo(items) +
         ",\"notDelivered\":" + notDelivered.toJson() +
         ",\"openDependencyChanges\":" + jo(openDependencyChanges) +
         ",\"findings\":" + jo(findings) + "}";
}

const std::vector<std::string>& kTakenItemStatuses() {
  static const std::vector<std::string> v = {"taken", "specified", "realized",
                                             "delivered"};
  return v;
}

SpecOptStr releaseMinorLine(const SpecOptStr& version) {
  static const std::regex re("^([0-9]+)\\.([0-9]+)\\.");
  std::smatch m;
  const std::string v = version.value_or("");
  if (!std::regex_search(v, m, re))
    return std::nullopt;
  return m[1].str() + "." + m[2].str();
}

SpecConsolidation consolidate(const std::vector<SpecRelease>& releases) {
  using Code = SpecConsolidationFindingCode;
  std::vector<SpecConsolidationFinding> findings;
  auto finding = [&findings](Code code, const SpecRelease& r,
                             const std::string& message,
                             const SpecOptStr& concerns) {
    SpecConsolidationFinding f;
    f.code = code;
    f.release = r.label();
    f.document = r.prmName;
    f.message = message;
    f.concerns = concerns;
    findings.push_back(f);
  };
  std::vector<const SpecRelease*> released;
  SpecConsolidation out;
  for (const SpecRelease& r : releases) {
    if (r.release.status == SpecOptStr("released")) {
      released.push_back(&r);
      continue;
    }
    out.leftOut.push_back(r.prmName);
    finding(Code::NotReleased, r,
            r.label() + " is " + r.release.status.value_or("without a status") +
                ", not released: its content is left out",
            r.release.version);
    for (const SpecDeliveredItem& d : r.deliveryRecord.items) {
      if (d.delivered != std::optional<bool>(true))
        continue;
      const std::string what = d.changeItem.value_or(d.id);
      finding(Code::DeliveredWithoutRelease, r,
              "the delivery record of " + r.label() + " names " + what +
                  " delivered, but the release is not released",
              what);
    }
  }
  std::stable_sort(released.begin(), released.end(),
                   [](const SpecRelease* a, const SpecRelease* b) {
                     return compareReleaseVersions(*a->release.version,
                                                   *b->release.version) < 0;
                   });
  std::vector<std::string> versions;
  for (const SpecRelease* r : released)
    versions.push_back(*r->release.version);
  std::vector<SpecOptStr> allVersions;
  for (const SpecRelease& r : releases)
    allVersions.push_back(r.release.version);

  // baseMissing: every release after the major's first needs its base.
  for (std::size_t k = 1; k < released.size(); k++) {
    const SpecRelease& r = *released[k];
    const SpecOptStr& base = r.release.base;
    if (base && !base->empty() &&
        std::find(allVersions.begin(), allVersions.end(), base) !=
            allVersions.end())
      continue;
    finding(Code::BaseMissing, r,
            "the base " +
                (!base || base->empty() ? std::string("(none)") : *base) +
                " of " + r.label() + " is not among the releases given, and " +
                r.label() + " is not the major's first",
            base);
  }

  // The change items, at their original release.
  std::deque<Item> items;
  std::map<std::string, std::size_t> index;
  auto item = [&](const std::string& key) -> Item& {
    auto it = index.find(key);
    if (it != index.end())
      return items[it->second];
    index[key] = items.size();
    Item i;
    i.key = key;
    i.release = versionOf(key);
    items.push_back(i);
    return items.back();
  };
  auto find = [&](const std::string& key) -> Item* {
    auto it = index.find(key);
    return it == index.end() ? nullptr : &items[it->second];
  };
  for (const SpecRelease* r : released) {
    const std::string v = *r->release.version;
    for (const SpecChangeItem& i : r->changeItems) {
      Item& it = item(v + ":" + i.id);
      it.title = i.title;
      it.status = i.status;
      it.own = &i;
      std::optional<SpecChangeItemRef> rep =
          SpecChangeItemRef::parse(i.replaces.value_or(""));
      if (rep && rep->version) {
        const std::string key = it.key;
        it.replaces = rep->toString();
        addTo(item(rep->toString()).replayedBy, key);
      }
    }
  }
  // Deliveries: (item key, delivering version, via a replay).
  std::vector<std::tuple<std::string, std::string, bool>> deliveries;
  for (const SpecRelease* r : released) {
    const std::string v = *r->release.version;
    for (const SpecDeliveredItem& d : r->deliveryRecord.items) {
      if (d.delivered != std::optional<bool>(true))
        continue;
      std::optional<SpecChangeItemRef> ref =
          SpecChangeItemRef::parse(d.changeItem.value_or(""));
      if (!ref)
        continue;
      const std::string key =
          ref->version ? ref->toString() : v + ":" + ref->id;
      Item& it = item(key);
      if (ref->version && contains(it.delivering, *ref->version) &&
          releaseMinorLine(ref->version) != releaseMinorLine(v)) {
        // Taken in from another line: counted once, at its original
        // release. On the original's own line it is a second delivery.
        continue;
      }
      addTo(it.delivering, v);
      deliveries.emplace_back(key, v, it.replaces.has_value());
      // A replay delivers the item it replays too.
      if (it.replaces) {
        const std::string rk = *it.replaces;
        addTo(item(rk).delivering, v);
        addTo(item(rk).viaReplay, v);
      }
    }
  }
  auto releaseOf = [&](const std::string& version) -> const SpecRelease& {
    for (const SpecRelease* x : released) {
      if (x->release.version == SpecOptStr(version))
        return *x;
    }
    return *released.front();
  };
  // deliveredTwice for items: two releases of one line, a replay excepted.
  for (const Item& it : items) {
    std::vector<std::pair<std::string, std::vector<std::string>>> byLine;
    for (const std::string& v : it.delivering) {
      if (contains(it.viaReplay, v))
        continue;
      const std::string line = releaseMinorLine(v).value_or(v);
      bool found = false;
      for (auto& kv : byLine) {
        if (kv.first == line) {
          kv.second.push_back(v);
          found = true;
        }
      }
      if (!found)
        byLine.push_back({line, {v}});
    }
    for (const auto& kv : byLine) {
      if (kv.second.size() < 2)
        continue;
      finding(Code::DeliveredTwice, releaseOf(kv.second[1]),
              it.key + " is delivered by " + join(kv.second, " and ") +
                  ", two releases of line " + kv.first,
              it.key);
    }
  }

  // Features, requirements, stages.
  const SpecRelease* newest = released.empty() ? nullptr : released.back();
  std::map<std::string, std::vector<std::string>> declared;
  if (newest != nullptr && newest->blueprint() != nullptr)
    declared = releaseRegistryIds(newest->set->model(), {newest->blueprint()});
  auto declaredOf = [&declared](const std::vector<std::string>& registries) {
    std::vector<std::string> outIds;
    for (const std::string& g : registries) {
      auto it = declared.find(g);
      if (it != declared.end())
        outIds.insert(outIds.end(), it->second.begin(), it->second.end());
    }
    return outIds;
  };
  std::vector<std::string> featureIds = declaredOf(kFeatureRegistry);
  std::vector<std::string> requirementIds = declaredOf(kRequirementRegistries);
  std::vector<std::string> stageIds = declaredOf(kStageRegistry);
  auto named = [](std::vector<std::string>& into,
                  const std::vector<std::string>& ids) {
    for (const std::string& id : ids)
      addTo(into, id);
  };
  for (const SpecRelease* r : released) {
    for (const SpecChangeItem& i : r->changeItems) {
      named(featureIds, i.features);
      named(requirementIds, i.requirements);
      named(stageIds, i.stages);
    }
  }

  // Per release: what it delivered, and whether only through replays.
  std::vector<std::pair<std::string, std::vector<std::pair<std::string, bool>>>>
      featureBy;
  std::map<std::string, std::vector<std::string>> requirementBy, stageBy;
  std::map<
      std::string,
      std::vector<std::pair<const SpecRelease*, const SpecSwitchedOffFeature*>>>
      switchedOff;
  for (const SpecRelease* r : released) {
    const std::string v = *r->release.version;
    std::vector<std::string> off;
    for (const SpecSwitchedOffFeature& s : r->deliveryRecord.switchedOff) {
      if (s.feature) {
        off.push_back(*s.feature);
        switchedOff[*s.feature].push_back({r, &s});
      }
    }
    auto feature = [&](const std::string& f, bool replay) {
      if (contains(off, f))
        return;
      std::vector<std::pair<std::string, bool>>* by = nullptr;
      for (auto& kv : featureBy) {
        if (kv.first == f)
          by = &kv.second;
      }
      if (by == nullptr) {
        featureBy.push_back({f, {}});
        by = &featureBy.back().second;
      }
      for (auto& e : *by) {
        if (e.first == v) {
          e.second = e.second && replay;
          return;
        }
      }
      by->push_back({v, replay});
    };
    for (const auto& d : deliveries) {
      if (std::get<1>(d) != v)
        continue;
      const Item* it = find(std::get<0>(d));
      if (it == nullptr || it->own == nullptr)
        continue;
      for (const std::string& f : it->own->features)
        feature(f, std::get<2>(d));
      for (const std::string& q : it->own->requirements)
        addTo(requirementBy[q], v);
    }
    for (const SpecFeatureStatus& s : r->deliveryRecord.featureStatus) {
      if (s.feature && s.status == SpecOptStr("Delivered"))
        feature(*s.feature, false);
    }
    for (const std::string& s : r->deliveryRecord.stagesDelivered)
      addTo(stageBy[s], v);
  }
  // deliveredTwice for features.
  for (const auto& fb : featureBy) {
    std::vector<std::pair<std::string, std::vector<std::string>>> byLine;
    for (const std::string& v : versions) {
      const std::pair<std::string, bool>* e = nullptr;
      for (const auto& x : fb.second) {
        if (x.first == v)
          e = &x;
      }
      if (e == nullptr || e->second)
        continue; // not, or by replay only
      const std::string line = releaseMinorLine(v).value_or(v);
      bool found = false;
      for (auto& kv : byLine) {
        if (kv.first == line) {
          kv.second.push_back(v);
          found = true;
        }
      }
      if (!found)
        byLine.push_back({line, {v}});
    }
    for (const auto& kv : byLine) {
      if (kv.second.size() < 2)
        continue;
      finding(Code::DeliveredTwice, releaseOf(kv.second[1]),
              "feature " + fb.first + " is delivered by " +
                  join(kv.second, " and ") + ", two releases of line " +
                  kv.first,
              fb.first);
    }
  }

  auto ordered = [&versions](const std::vector<std::string>& vs) {
    std::vector<std::string> o;
    for (const std::string& v : versions) {
      if (contains(vs, v))
        o.push_back(v);
    }
    return o;
  };
  const std::vector<std::string> featureDecl = declaredOf(kFeatureRegistry);
  for (const std::string& f : featureIds) {
    std::vector<std::string> by;
    for (const auto& fb : featureBy) {
      if (fb.first == f) {
        for (const auto& e : fb.second)
          by.push_back(e.first);
      }
    }
    SpecConsolidatedEntry e;
    e.id = f;
    e.deliveredIn = ordered(by);
    if (!e.deliveredIn.empty())
      e.deliveredBy = e.deliveredIn.front();
    std::vector<std::string> offIn;
    bool planned = contains(featureDecl, f);
    for (const SpecRelease* r : released) {
      for (const SpecSwitchedOffFeature& s : r->deliveryRecord.switchedOff) {
        if (s.feature == SpecOptStr(f)) {
          offIn.push_back(*r->release.version);
          break;
        }
      }
      for (const SpecChangeItem& i : r->changeItems) {
        if (contains(i.features, f))
          planned = true;
      }
    }
    e.switchedOffIn = ordered(offIn);
    e.planned = planned;
    out.features.push_back(e);
  }
  for (const std::string& q : requirementIds) {
    SpecConsolidatedEntry e;
    e.id = q;
    auto it = requirementBy.find(q);
    e.deliveredIn = ordered(
        it == requirementBy.end() ? std::vector<std::string>() : it->second);
    if (!e.deliveredIn.empty())
      e.deliveredBy = e.deliveredIn.front();
    out.requirements.push_back(e);
  }
  for (const SpecRelease* r : released)
    named(stageIds, r->deliveryRecord.stagesDelivered);
  std::vector<std::string> stagePlanned = declaredOf(kStageRegistry);
  for (const SpecRelease* r : released) {
    for (const SpecChangeItem& i : r->changeItems)
      named(stagePlanned, i.stages);
  }
  for (const std::string& s : stageIds) {
    SpecConsolidatedEntry e;
    e.id = s;
    auto it = stageBy.find(s);
    e.deliveredIn =
        ordered(it == stageBy.end() ? std::vector<std::string>() : it->second);
    if (!e.deliveredIn.empty())
      e.deliveredBy = e.deliveredIn.front();
    e.planned = contains(stagePlanned, s);
    out.stages.push_back(e);
  }

  // The items, in release order then by their order in the change set.
  std::vector<std::string> keys;
  for (const Item& it : items)
    keys.push_back(it.key);
  std::stable_sort(
      keys.begin(), keys.end(), [](const std::string& a, const std::string& b) {
        const int c = compareReleaseVersions(versionOf(a), versionOf(b));
        if (c != 0)
          return c < 0;
        return itemNumber(a) < itemNumber(b);
      });
  for (const std::string& k : keys) {
    const Item& it = *find(k);
    std::vector<std::string> ins;
    for (const std::string& v : versions) {
      if (contains(it.delivering, v))
        ins.push_back(v);
    }
    for (const std::string& v : it.delivering) {
      if (!contains(versions, v))
        ins.push_back(v);
    }
    std::vector<std::string> lines;
    for (const std::string& v : ins) {
      const SpecOptStr l = releaseMinorLine(v);
      if (l)
        addTo(lines, *l);
    }
    SpecConsolidatedItem ci;
    ci.item = k;
    ci.release = it.release;
    ci.title = it.title;
    ci.status = it.status;
    ci.replaces = it.replaces;
    ci.delivered = !ins.empty();
    ci.deliveredIn = ins;
    ci.lines = lines;
    ci.replayedBy = it.replayedBy;
    std::stable_sort(ci.replayedBy.begin(), ci.replayedBy.end(),
                     [](const std::string& a, const std::string& b) {
                       return compareReleaseVersions(versionOf(a),
                                                     versionOf(b)) < 0;
                     });
    out.items.push_back(ci);
  }

  // What was planned and not delivered.
  for (const SpecRelease* r : released) {
    const std::string v = *r->release.version;
    for (const SpecChangeItem& i : r->changeItems) {
      if (!i.status || !contains(kTakenItemStatuses(), *i.status))
        continue;
      const std::string key = v + ":" + i.id;
      if (contains(find(key)->delivering, v))
        continue;
      bool recorded = false;
      for (const SpecDeliveredItem& d : r->deliveryRecord.items) {
        if (d.changeItem == SpecOptStr(i.id) || d.changeItem == SpecOptStr(key))
          recorded = true;
      }
      SpecNotDeliveredItem n;
      n.item = key;
      n.title = i.title;
      n.status = i.status;
      n.recorded = recorded;
      out.notDelivered.items.push_back(n);
    }
  }
  for (const SpecConsolidatedEntry& e : out.features) {
    if (e.deliveredBy)
      continue;
    auto it = switchedOff.find(e.id);
    if (it == switchedOff.end())
      continue;
    for (const auto& rs : it->second) {
      SpecNotDeliveredFeature n;
      n.feature = e.id;
      n.release = rs.first->release.version;
      n.dependency = rs.second->dependency;
      out.notDelivered.switchedOff.push_back(n);
    }
  }
  for (const SpecConsolidatedEntry& e : out.stages) {
    if (e.planned && !e.deliveredBy)
      out.notDelivered.stages.push_back(e.id);
  }

  if (newest != nullptr) {
    for (const SpecDependencyChange& d : newest->dependencyChanges) {
      if (d.status && contains(kFinishedDependencyChangeStatuses(), *d.status))
        continue;
      SpecOpenDependencyChange o;
      o.release = newest->release.version;
      o.id = d.id;
      o.title = d.title;
      o.status = d.status;
      o.provider = d.provider;
      out.openDependencyChanges.push_back(o);
    }
  }

  std::stable_sort(
      findings.begin(), findings.end(),
      [](const SpecConsolidationFinding& a, const SpecConsolidationFinding& b) {
        if (a.code != b.code)
          return static_cast<int>(a.code) < static_cast<int>(b.code);
        if (a.release != b.release)
          return a.release < b.release;
        return a.concerns.value_or("") < b.concerns.value_or("");
      });
  const SpecRelease* first =
      !released.empty() ? released.front()
                        : (releases.empty() ? nullptr : &releases.front());
  if (first != nullptr)
    out.product = first->release.product;
  out.major = majorOf(versions.empty() ? SpecOptStr() : versions.front());
  out.releases = versions;
  out.findings = findings;
  return out;
}

} // namespace som
