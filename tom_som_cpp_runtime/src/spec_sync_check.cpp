/* spec_sync_check — see include/spec_sync_check.hpp: the cross-product check
 * over shared sections. */
#include "spec_sync_check.hpp"

#include <algorithm>
#include <set>

#include "spec_paths.hpp"
#include "spec_reflection.hpp"
#include "spec_section_id.hpp"
#include "spec_version_compare.hpp"

namespace som {

namespace {

std::string js(const std::optional<std::string>& v) {
  return v ? jsonEncodeStr(*v) : "null";
}

std::string jl(const std::vector<std::string>& v) {
  std::string out = "[";
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ",") + jsonEncodeStr(v[i]);
  return out + "]";
}

bool isSpace(char c) {
  return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
         c == '\v';
}

std::string trim(const std::string& s) {
  std::size_t a = 0, b = s.size();
  while (a < b && isSpace(s[a]))
    a++;
  while (b > a && isSpace(s[b - 1]))
    b--;
  return s.substr(a, b - a);
}

bool startsWith(const std::string& s, const std::string& p) {
  return s.size() >= p.size() && s.compare(0, p.size(), p) == 0;
}

/* Whether `p` is an item of the list `path`, or below one: `<path>-<n>` then
 * the end or `/`. */
bool itemOf(const std::string& p, const std::string& path) {
  if (!startsWith(p, path + "-"))
    return false;
  std::size_t i = path.size() + 1;
  std::size_t d = i;
  while (d < p.size() && p[d] >= '0' && p[d] <= '9')
    d++;
  if (d == i)
    return false;
  return d == p.size() || p[d] == '/';
}

bool under(const std::string& p, const std::string& path) {
  return p == path || startsWith(p, path + "/") || itemOf(p, path);
}

std::string patternOf(const SpecReflection& refl, const std::string& list) {
  std::optional<SpecResolution> r = refl.resolve(list);
  return r && r->field != nullptr ? r->field->sectionIdPattern : std::string();
}

std::optional<std::string> otherRole(const std::optional<std::string>& role) {
  if (role && *role == "provider")
    return std::string("consumer");
  if (role && *role == "consumer")
    return std::string("provider");
  return std::nullopt;
}

std::string orNoPath(const std::optional<std::string>& v) {
  return v ? *v : std::string("(no path)");
}

/* The differences of `to` from `from`, sorted by place. Under `subset` only
 * the places `from` holds count. */
std::vector<SpecSyncDiffEntry>
diffValues(const std::map<std::string, std::string>& from,
           const std::map<std::string, std::string>& to, bool subset = false) {
  std::set<std::string> keys;
  for (const auto& kv : from)
    keys.insert(kv.first);
  if (!subset) {
    for (const auto& kv : to)
      keys.insert(kv.first);
  }
  std::vector<SpecSyncDiffEntry> out;
  for (const std::string& k : keys) {
    auto x = from.find(k);
    auto y = to.find(k);
    std::optional<std::string> xv, yv;
    if (x != from.end())
      xv = x->second;
    if (y != to.end())
      yv = y->second;
    if (xv != yv)
      out.push_back(SpecSyncDiffEntry{k, xv, yv});
  }
  return out;
}

/* Whether `a` and `b` name one place of `set`. */
bool samePlace(const SpecDocumentSet& set, const std::optional<std::string>& a,
               const std::optional<std::string>& b) {
  if (!a || !b)
    return false;
  if (*a == *b)
    return true;
  std::optional<SpecResolvedSection> x = resolveSharedSection(set, a);
  std::optional<SpecResolvedSection> y = resolveSharedSection(set, b);
  return x && y && x->document == y->document && x->path == y->path;
}

/* The heading change ids at and below `path`, sorted, each once. */
std::vector<std::string> changeItemsOf(const SpecDocument& doc,
                                       const std::string& path) {
  std::set<std::string> out;
  for (const std::string& p : doc.changesPaths()) {
    if (p == path || startsWith(p, path + "/") || itemOf(p, path)) {
      for (const std::string& s :
           doc.changes(p).value_or(std::vector<std::string>())) {
        if (!s.empty())
          out.insert(s);
      }
    }
  }
  return std::vector<std::string>(out.begin(), out.end());
}

/* The document path of `key` under `section`. */
std::string placePath(const std::string& section, const std::string& key) {
  std::string k = key;
  std::size_t hash = k.find('#');
  if (hash != std::string::npos)
    k = k.substr(0, hash);
  const std::string hl = "@headline";
  if (k.size() >= hl.size() &&
      k.compare(k.size() - hl.size(), hl.size(), hl) == 0)
    k = k.substr(0, k.size() - hl.size());
  if (!k.empty() && k.back() == '/')
    k.pop_back();
  std::vector<std::string> raw;
  std::size_t from = 0;
  for (;;) {
    std::size_t slash = k.find('/', from);
    std::string s = k.substr(
        from, slash == std::string::npos ? std::string::npos : slash - from);
    if (!s.empty())
      raw.push_back(s);
    if (slash == std::string::npos)
      break;
    from = slash + 1;
  }
  std::vector<std::string> segs;
  for (const std::string& s : raw) {
    // `[...]` at the end read as `-1`.
    if (!s.empty() && s.back() == ']') {
      std::size_t open = s.rfind('[');
      if (open != std::string::npos && s.find(']', open) == s.size() - 1) {
        segs.push_back(s.substr(0, open) + "-1");
        continue;
      }
    }
    segs.push_back(s);
  }
  std::vector<std::string> own = specPathSegments(section);
  std::vector<std::string> parts;
  if (!raw.empty() && startsWith(raw.front(), own.back() + "[")) {
    parts.assign(own.begin(), own.end() - 1);
  } else {
    parts.push_back(section);
  }
  parts.insert(parts.end(), segs.begin(), segs.end());
  std::string out;
  for (std::size_t i = 0; i < parts.size(); i++)
    out += (i == 0 ? "" : "/") + parts[i];
  return out;
}

/* Whether the relative place `key` of a section at `section` exists in
 * `model`. */
bool placeExists(const SpecModel& model, const std::string& section,
                 const std::string& key) {
  SpecReflection refl(model);
  std::optional<SpecResolution> res = refl.resolve(placePath(section, key));
  if (!res)
    return false;
  std::size_t hash = key.find('#');
  if (hash == std::string::npos)
    return true;
  const std::string name = key.substr(hash + 1);
  if (res->field == nullptr)
    return false;
  for (const FormFieldSpec& f : res->field->formFields) {
    if (f.name == name)
      return true;
  }
  return false;
}

/* The key of `p` relative to `section`. */
std::string relativeKey(const SpecDocument& doc, const SpecModel& model,
                        const std::string& section, const std::string& p) {
  std::vector<std::string> full = specPathSegments(p);
  std::vector<std::string> own = specPathSegments(section);
  std::size_t anchor = own.size();
  if (full.size() >= anchor && anchor > 0 && full[anchor - 1] != own.back())
    anchor--;
  std::vector<std::string> out;
  std::string prefix;
  for (std::size_t i = 0; i < anchor && i < full.size(); i++)
    prefix += (i == 0 ? "" : "/") + full[i];
  for (std::size_t i = anchor; i < full.size(); i++) {
    const std::string& seg = full[i];
    std::string base;
    long long seq = 0;
    const bool split = specSplitListItemSegment(seg, &base, &seq);
    const std::string itemPath = prefix + "/" + seg;
    if (split) {
      const std::string listPath = prefix + "/" + base;
      std::vector<std::string> items = doc.listItems(listPath);
      auto at = std::find(items.begin(), items.end(), itemPath);
      if (at != items.end()) {
        const std::string id = effectiveListItemSectionId(
            doc.itemSectionIdOpt(itemPath),
            patternOf(SpecReflection(model), listPath),
            (long long)(at - items.begin()) + 1, base);
        out.push_back(base + "[" + id + "]");
        prefix = itemPath;
        continue;
      }
    }
    out.push_back(seg);
    prefix = itemPath;
  }
  std::string r;
  for (std::size_t i = 0; i < out.size(); i++)
    r += (i == 0 ? "" : "/") + out[i];
  return r;
}

/* The path of the list item of `doc` whose effective section id is `id`. */
std::optional<std::string> itemWithId(const SpecDocument& doc,
                                      const SpecModel& model,
                                      const std::string& id) {
  SpecReflection refl(model);
  for (const std::string& l : doc.listPaths()) {
    std::vector<std::string> items = doc.listItems(l);
    std::optional<std::string> pattern;
    for (std::size_t i = 0; i < items.size(); i++) {
      const std::string* stored = doc.itemSectionIdOpt(items[i]);
      if (stored != nullptr && *stored == id)
        return items[i];
      if (stored != nullptr)
        continue;
      if (!pattern)
        pattern = patternOf(refl, l);
      const std::vector<std::string> segs = specPathSegments(l);
      if (effectiveListItemSectionId(nullptr, *pattern, (long long)i + 1,
                                     segs.back()) == id)
        return items[i];
    }
  }
  return std::nullopt;
}

} // namespace

/* ---- verdicts ------------------------------------------------------------ */

const std::vector<SpecSyncVerdict>& specSyncVerdicts() {
  static const std::vector<SpecSyncVerdict> v = {
      SpecSyncVerdict::Equal,
      SpecSyncVerdict::ChangedHere,
      SpecSyncVerdict::ChangedThere,
      SpecSyncVerdict::Conflict,
      SpecSyncVerdict::OneSided,
      SpecSyncVerdict::NotComparable,
      SpecSyncVerdict::PartnerUnavailable};
  return v;
}

const char* specSyncVerdictName(SpecSyncVerdict v) {
  switch (v) {
  case SpecSyncVerdict::Equal:
    return "equal";
  case SpecSyncVerdict::ChangedHere:
    return "changedHere";
  case SpecSyncVerdict::ChangedThere:
    return "changedThere";
  case SpecSyncVerdict::Conflict:
    return "conflict";
  case SpecSyncVerdict::OneSided:
    return "oneSided";
  case SpecSyncVerdict::NotComparable:
    return "notComparable";
  case SpecSyncVerdict::PartnerUnavailable:
    return "partnerUnavailable";
  }
  return "equal";
}

const std::vector<SpecSyncVerdict>& syncCleanVerdicts() {
  static const std::vector<SpecSyncVerdict> v = {
      SpecSyncVerdict::Equal, SpecSyncVerdict::NotComparable};
  return v;
}

/* ---- JSON forms ---------------------------------------------------------- */

std::string SpecSharedSection::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"name\":" + js(name) + ",\"localSection\":" + js(localSection) +
         ",\"partnerProduct\":" + js(partnerProduct) +
         ",\"partnerSection\":" + js(partnerSection) +
         ",\"relation\":" + jsonEncodeStr(relation) + ",\"role\":" + js(role) +
         ",\"agreedVersion\":" + js(agreedVersion) + "}";
}

std::string SpecSyncDiffEntry::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) + ",\"old\":" + js(old) +
         ",\"new\":" + js(newValue) + "}";
}

std::string SpecSyncSectionResult::toJson() const {
  std::string es = "[";
  for (std::size_t i = 0; i < entries.size(); i++)
    es += (i == 0 ? "" : ",") + entries[i].toJson();
  es += "]";
  return "{\"section\":" + jsonEncodeStr(section) +
         ",\"side\":" + jsonEncodeStr(side) + ",\"ourPath\":" + js(ourPath) +
         ",\"partnerPath\":" + js(partnerPath) +
         ",\"relation\":" + jsonEncodeStr(relation) + ",\"role\":" + js(role) +
         ",\"verdict\":" + jsonEncodeStr(specSyncVerdictName(verdict)) +
         ",\"reason\":" + js(reason) +
         ",\"agreed\":" + (agreed ? "true" : "false") + ",\"entries\":" + es +
         ",\"notComparable\":" + jl(notComparable) +
         ",\"ourChangeItems\":" + jl(ourChangeItems) +
         ",\"partnerChangeItems\":" + jl(partnerChangeItems) + "}";
}

bool SpecSyncResult::clean() const {
  const std::vector<SpecSyncVerdict>& ok = syncCleanVerdicts();
  for (const SpecSyncSectionResult& s : sections) {
    if (std::find(ok.begin(), ok.end(), s.verdict) == ok.end())
      return false;
  }
  return true;
}

std::vector<std::pair<std::string, int>> SpecSyncResult::counts() const {
  std::vector<std::pair<std::string, int>> out;
  for (SpecSyncVerdict v : specSyncVerdicts()) {
    int n = 0;
    for (const SpecSyncSectionResult& s : sections) {
      if (s.verdict == v)
        n++;
    }
    out.emplace_back(specSyncVerdictName(v), n);
  }
  return out;
}

std::string SpecSyncResult::toJson() const {
  std::string cs = "{";
  std::vector<std::pair<std::string, int>> c = counts();
  for (std::size_t i = 0; i < c.size(); i++)
    cs += (i == 0 ? "" : ",") + jsonEncodeStr(c[i].first) + ":" +
          std::to_string(c[i].second);
  cs += "}";
  std::string ss = "[";
  for (std::size_t i = 0; i < sections.size(); i++)
    ss += (i == 0 ? "" : ",") + sections[i].toJson();
  ss += "]";
  return "{\"product\":" + jsonEncodeStr(product) +
         ",\"partnerProduct\":" + jsonEncodeStr(partnerProduct) +
         ",\"partnerAvailable\":" + (partnerAvailable ? "true" : "false") +
         ",\"clean\":" + (clean() ? "true" : "false") + ",\"counts\":" + cs +
         ",\"sections\":" + ss + "}";
}

/* ---- the register -------------------------------------------------------- */

std::vector<SpecSharedSection> sharedSectionsOf(const SpecDocumentSet& set) {
  std::vector<SpecSharedSection> out;
  std::set<std::string> seen;
  std::optional<std::string> blueprint = set.nameOf(kSyncBlueprintSectionId);
  std::vector<std::string> names;
  if (blueprint)
    names.push_back(*blueprint);
  for (const std::string& n : set.names()) {
    if (!blueprint || n != *blueprint)
      names.push_back(n);
  }
  for (const std::string& name : names) {
    const SpecDocument* doc = set.get(name);
    if (doc == nullptr)
      continue;
    std::vector<std::string> lists;
    for (const std::string& l : doc->listPaths()) {
      if (specPathSegments(l).back() == kSharedSectionsListId)
        lists.push_back(l);
    }
    std::sort(lists.begin(), lists.end());
    for (const std::string& list : lists) {
      std::vector<std::string> items = doc->listItems(list);
      for (std::size_t i = 0; i < items.size(); i++) {
        const std::string& item = items[i];
        const std::string id = effectiveListItemSectionId(
            doc->itemSectionIdOpt(item), "SHSEC-SHAR-xxx", (long long)i + 1,
            "sharedSections");
        if (!seen.insert(id).second)
          continue;
        auto f = [&](const std::string& field) -> std::optional<std::string> {
          const std::string v = trim(doc->formField(item + "/content", field));
          return v.empty() ? std::nullopt : std::optional<std::string>(v);
        };
        SpecSharedSection s;
        s.path = item;
        s.id = id;
        const std::string* h = doc->headlineOpt(item);
        if (h != nullptr)
          s.name = *h;
        s.localSection = f("localSection");
        s.partnerProduct = f("partnerProduct");
        s.partnerSection = f("partnerSection");
        s.role = f("role");
        s.relation = f("relation").value_or("equal");
        s.agreedVersion = f("agreedVersion");
        out.push_back(std::move(s));
      }
    }
  }
  return out;
}

/* ---- resolving ----------------------------------------------------------- */

std::optional<SpecResolvedSection>
resolveSharedSection(const SpecDocumentSet& set,
                     const std::optional<std::string>& path) {
  if (!path || path->empty())
    return std::nullopt;
  SpecReflection refl(set.model());
  const std::vector<std::string> segs = specPathSegments(*path);
  for (const std::string& n : set.names()) {
    const SpecDocument* doc = set.get(n);
    if (doc == nullptr)
      continue;
    std::string cur = segs.front();
    if (!doc->hasValuesUnder(cur))
      continue;
    bool ok = true;
    for (std::size_t s = 1; s < segs.size(); s++) {
      const std::string& seg = segs[s];
      const std::string cand = cur + "/" + seg;
      if (refl.resolve(cand) && doc->hasValuesUnder(cand)) {
        cur = cand;
        continue;
      }
      std::optional<std::string> found;
      for (const std::string& l : doc->listPaths()) {
        if (!startsWith(l, cur + "/") ||
            l.substr(cur.size() + 1).find('/') != std::string::npos)
          continue;
        std::vector<std::string> items = doc->listItems(l);
        const std::string pattern = patternOf(refl, l);
        const std::string stem = specPathSegments(l).back();
        for (std::size_t i = 0; i < items.size() && !found; i++) {
          const std::string id = effectiveListItemSectionId(
              doc->itemSectionIdOpt(items[i]), pattern, (long long)i + 1, stem);
          if (id == seg)
            found = items[i];
        }
        if (found)
          break;
      }
      if (!found) {
        ok = false;
        break;
      }
      cur = *found;
    }
    if (ok && doc->hasValuesUnder(cur))
      return SpecResolvedSection{n, cur};
  }
  return std::nullopt;
}

/* ---- the values ---------------------------------------------------------- */

std::map<std::string, std::string>
sharedSectionValues(const SpecModel& model, const SpecDocument& doc,
                    const std::string& path) {
  SpecReflection refl(model);
  std::map<std::string, std::string> out;
  auto text = [](const std::string& v) {
    return trim(specCompareViewText(v, SpecCompareView::Release));
  };
  std::map<std::string, std::string> keyCache;
  auto key = [&](const std::string& p) -> std::string {
    auto at = keyCache.find(p);
    if (at != keyCache.end())
      return at->second;
    const std::string k = relativeKey(doc, model, path, p);
    keyCache.emplace(p, k);
    return k;
  };
  auto derived = [](const SpecField* f) {
    return f != nullptr &&
           (f->derivedFrom().has_value() || f->summaryOf().has_value());
  };

  for (const std::string& p : doc.contentPaths()) {
    if (!under(p, path))
      continue;
    std::optional<SpecResolution> r = refl.resolve(p);
    if (r && derived(r->field))
      continue;
    const std::string v = text(doc.content(p));
    if (!v.empty())
      out[key(p)] = v;
  }
  for (const std::string& p : doc.formPaths()) {
    if (!under(p, path))
      continue;
    std::optional<SpecResolution> r = refl.resolve(p);
    const SpecField* f = r ? r->field : nullptr;
    if (derived(f))
      continue;
    for (const std::string& name : doc.formFieldNames(p)) {
      const FormFieldSpec* spec = nullptr;
      if (f != nullptr) {
        for (const FormFieldSpec& x : f->formFields) {
          if (x.name == name) {
            spec = &x;
            break;
          }
        }
      }
      if (spec != nullptr &&
          (spec->derivedFrom || spec->inverseOf || spec->summaryOf))
        continue;
      const std::string v = text(doc.formField(p, name));
      if (!v.empty())
        out[key(p) + "#" + name] = v;
    }
  }
  for (const std::string& p : doc.headlinePaths()) {
    if (!under(p, path))
      continue;
    const std::string v = trim(doc.headline(p));
    if (v.empty())
      continue;
    const std::string k = key(p);
    out[k.empty() ? std::string("@headline") : k + "@headline"] = v;
  }
  return out;
}

/* ---- the check ----------------------------------------------------------- */

namespace {

SpecSyncSectionResult checkOne(const SpecSyncSide& ours,
                               const SpecSyncSide& partner,
                               const SpecSharedSection& e,
                               const SpecSharedSection* match,
                               const SpecSyncAgreed* agreed) {
  SpecSyncSectionResult r;
  r.section = e.id;
  r.side = "ours";
  r.ourPath = e.localSection;
  r.partnerPath = e.partnerSection;
  r.relation = e.relation;
  r.role = e.role;
  r.agreed = agreed != nullptr;

  if (match == nullptr) {
    r.verdict = SpecSyncVerdict::OneSided;
    r.reason = partner.product + " declares no share of " +
               orNoPath(e.partnerSection) + " with " + ours.product;
    return r;
  }
  std::set<std::string> roles;
  roles.insert(e.role.value_or("\x01null"));
  roles.insert(match->role.value_or("\x01null"));
  if (roles.size() != 2 || !roles.count("provider") ||
      !roles.count("consumer")) {
    r.verdict = SpecSyncVerdict::OneSided;
    r.reason = "the two declarations do not pair a provider with a consumer "
               "(" +
               e.role.value_or("-") + ", " + match->role.value_or("-") +
               "): each consumer is checked against the provider only";
    return r;
  }
  std::optional<SpecResolvedSection> ourAt =
      resolveSharedSection(*ours.set, e.localSection);
  std::optional<SpecResolvedSection> theirAt =
      resolveSharedSection(*partner.set, e.partnerSection);
  if (!ourAt) {
    r.verdict = SpecSyncVerdict::OneSided;
    r.reason = orNoPath(e.localSection) + " holds nothing in " + ours.product;
    return r;
  }
  if (!theirAt) {
    r.verdict = SpecSyncVerdict::OneSided;
    r.reason =
        orNoPath(e.partnerSection) + " holds nothing in " + partner.product;
    return r;
  }
  const SpecDocument& ourDoc = *ours.set->get(ourAt->document);
  const SpecDocument& theirDoc = *partner.set->get(theirAt->document);
  std::map<std::string, std::string> o =
      sharedSectionValues(ours.model(), ourDoc, ourAt->path);
  std::map<std::string, std::string> t =
      sharedSectionValues(partner.model(), theirDoc, theirAt->path);
  r.ourChangeItems = changeItemsOf(ourDoc, ourAt->path);
  r.partnerChangeItems = changeItemsOf(theirDoc, theirAt->path);
  const bool subset = e.relation == "subset";

  std::set<std::string> notComparable;
  auto comparableOnly = [&](std::map<std::string, std::string>& side,
                            const SpecModel& other,
                            const std::string& otherSection) {
    for (auto it = side.begin(); it != side.end();) {
      if (!placeExists(other, otherSection, it->first)) {
        notComparable.insert(it->first);
        it = side.erase(it);
      } else {
        ++it;
      }
    }
  };
  comparableOnly(o, partner.model(), theirAt->path);
  comparableOnly(t, ours.model(), ourAt->path);
  std::optional<std::map<std::string, std::string>> a;
  if (agreed != nullptr) {
    a = sharedSectionValues(agreed->model ? *agreed->model : ours.model(),
                            agreed->document, agreed->path);
    for (auto it = a->begin(); it != a->end();) {
      if (!placeExists(ours.model(), ourAt->path, it->first) ||
          !placeExists(partner.model(), theirAt->path, it->first)) {
        notComparable.insert(it->first);
        it = a->erase(it);
      } else {
        ++it;
      }
    }
  }
  std::vector<std::string> nc(notComparable.begin(), notComparable.end());
  const SpecSyncVerdict same =
      nc.empty() ? SpecSyncVerdict::Equal : SpecSyncVerdict::NotComparable;

  if (!a) {
    r.entries = diffValues(o, t, subset);
    r.verdict = r.entries.empty() ? same : SpecSyncVerdict::Conflict;
  } else {
    std::vector<SpecSyncDiffEntry> here = diffValues(*a, o);
    std::vector<SpecSyncDiffEntry> there = diffValues(*a, t, subset);
    if (here.empty() && there.empty()) {
      r.verdict = same;
    } else if (there.empty()) {
      r.entries = here;
      r.verdict = SpecSyncVerdict::ChangedHere;
    } else if (here.empty()) {
      r.entries = there;
      r.verdict = SpecSyncVerdict::ChangedThere;
    } else {
      r.entries = diffValues(o, t, subset);
      r.verdict = r.entries.empty() ? same : SpecSyncVerdict::Conflict;
    }
  }
  if (r.verdict == SpecSyncVerdict::NotComparable) {
    std::string joined;
    for (std::size_t i = 0; i < nc.size(); i++)
      joined += (i == 0 ? "" : ", ") + nc[i];
    r.reason = "places one model version has only: " + joined;
  }
  r.notComparable = nc;
  return r;
}

} // namespace

SpecSyncResult syncCheck(const SpecSyncSide& ours, const SpecSyncSide* partner,
                         const std::string& partnerProduct,
                         const std::map<std::string, SpecSyncAgreed>& agreed,
                         const std::optional<std::vector<std::string>>& only) {
  std::vector<SpecSharedSection> mine;
  for (SpecSharedSection& e : sharedSectionsOf(*ours.set)) {
    if (e.partnerProduct && *e.partnerProduct == partnerProduct &&
        (!only || std::find(only->begin(), only->end(), e.id) != only->end()))
      mine.push_back(std::move(e));
  }
  SpecSyncResult result;
  result.product = ours.product;
  result.partnerProduct = partnerProduct;
  if (partner == nullptr) {
    for (const SpecSharedSection& e : mine) {
      SpecSyncSectionResult r;
      r.section = e.id;
      r.side = "ours";
      r.ourPath = e.localSection;
      r.partnerPath = e.partnerSection;
      r.relation = e.relation;
      r.role = e.role;
      r.verdict = SpecSyncVerdict::PartnerUnavailable;
      r.reason = "the documents of " + partnerProduct +
                 " were not given or are not readable";
      r.agreed = agreed.count(e.id) > 0;
      result.sections.push_back(std::move(r));
    }
    result.partnerAvailable = false;
    return result;
  }

  std::vector<SpecSharedSection> theirs;
  for (SpecSharedSection& e : sharedSectionsOf(*partner->set)) {
    if (e.partnerProduct && *e.partnerProduct == ours.product)
      theirs.push_back(std::move(e));
  }
  std::set<std::string> paired;
  for (const SpecSharedSection& e : mine) {
    const SpecSharedSection* match = nullptr;
    for (const SpecSharedSection& t : theirs) {
      if (!paired.count(t.id) &&
          samePlace(*partner->set, t.localSection, e.partnerSection) &&
          samePlace(*ours.set, t.partnerSection, e.localSection)) {
        match = &t;
        break;
      }
    }
    if (match != nullptr)
      paired.insert(match->id);
    auto ag = agreed.find(e.id);
    result.sections.push_back(checkOne(
        ours, *partner, e, match, ag == agreed.end() ? nullptr : &ag->second));
  }
  if (!only) {
    for (const SpecSharedSection& t : theirs) {
      if (paired.count(t.id))
        continue;
      SpecSyncSectionResult r;
      r.section = t.id;
      r.side = "partner";
      r.ourPath = t.partnerSection;
      r.partnerPath = t.localSection;
      r.relation = t.relation;
      r.role = otherRole(t.role);
      r.verdict = SpecSyncVerdict::OneSided;
      r.reason = partnerProduct + " declares " + t.id + "; " + ours.product +
                 " declares no share of " + orNoPath(t.partnerSection) +
                 " with it";
      result.sections.push_back(std::move(r));
    }
  }
  result.partnerAvailable = true;
  return result;
}

/* ---- the extract --------------------------------------------------------- */

namespace {

/* A copy of `doc` holding only the subtrees at `roots` and the list structure
 * that holds them. */
SpecDocument keepOnly(const SpecDocument& doc,
                      const std::vector<std::string>& roots) {
  SpecDocument out;
  out.modelVersion = doc.modelVersion;
  out.loadJson(doc.toJson());
  auto keep = [&](const std::string& p) {
    for (const std::string& r : roots) {
      if (p == r || startsWith(p, r + "/") || itemOf(p, r) ||
          startsWith(r, p + "/") || itemOf(r, p))
        return true;
    }
    return false;
  };

  // Keep the subtrees and the list structure that holds them; drop
  // everything else.
  for (const std::string& p : out.contentPaths()) {
    if (!keep(p))
      out.setContent(p, "");
  }
  for (const std::string& p : out.formPaths()) {
    if (keep(p))
      continue;
    for (const std::string& n : out.formFieldNames(p))
      out.setFormField(p, n, "");
  }
  for (const std::string& p : out.headlinePaths()) {
    if (!keep(p))
      out.setHeadline(p, "");
  }
  for (const std::string& p : out.codeSpecPaths()) {
    if (!keep(p))
      out.setCodeSpec(p, "");
  }
  for (const std::string& p : out.unitsPaths()) {
    if (!keep(p))
      out.setUnits(p, "");
  }
  for (const std::string& p : out.changesPaths()) {
    if (!keep(p))
      out.setChanges(p, {});
  }
  for (const std::string& l : out.listPaths()) {
    std::vector<std::string> items = out.listItems(l);
    for (auto it = items.rbegin(); it != items.rend(); ++it) {
      if (keep(*it) || out.hasValuesUnder(*it))
        break;
      out.removeListItem(*it);
    }
  }
  return out;
}

} // namespace

SpecSectionExtract sectionExtract(const SpecModel& model,
                                  const SpecDocument& doc,
                                  const std::string& path,
                                  const SpecDocumentSet* set) {
  SpecReflection refl(model);

  // The ids the section's reference fields name.
  std::vector<std::string> ids;
  for (const std::string& p : doc.formPaths()) {
    if (!under(p, path))
      continue;
    std::optional<SpecResolution> r = refl.resolve(p);
    if (!r || r->field == nullptr)
      continue;
    for (const FormFieldSpec& spec : r->field->formFields) {
      if (spec.refersTo.empty())
        continue;
      const std::string v = doc.formField(p, spec.name);
      std::size_t from = 0;
      for (;;) {
        std::size_t comma = v.find(',', from);
        const std::string t =
            trim(v.substr(from, comma == std::string::npos ? std::string::npos
                                                           : comma - from));
        if (!t.empty() && std::find(ids.begin(), ids.end(), t) == ids.end())
          ids.push_back(t);
        if (comma == std::string::npos)
          break;
        from = comma + 1;
      }
    }
  }
  std::vector<std::string> referenced, missing;
  for (const std::string& id : ids) {
    std::optional<std::string> at = itemWithId(doc, model, id);
    if (!at)
      missing.push_back(id);
    else if (!under(*at, path))
      referenced.push_back(*at);
  }

  // The ids the section's own document does not hold, from the other
  // documents of the set: in the set's order, the Blueprint last, the
  // section's own document passed over.
  std::vector<std::string> others;
  if (set != nullptr) {
    std::optional<std::string> blueprint;
    if (!set->blueprintRoot().empty())
      blueprint = set->nameOf(set->blueprintRoot());
    for (const std::string& n : set->names()) {
      if ((!blueprint || n != *blueprint) && set->get(n) != &doc)
        others.push_back(n);
    }
    if (blueprint && set->get(*blueprint) != &doc)
      others.push_back(*blueprint);
  }
  std::map<std::string, std::vector<std::string>> found;
  std::vector<std::string> external;
  for (const std::string& id : missing) {
    bool held = false;
    for (const std::string& n : others) {
      std::optional<std::string> at = itemWithId(*set->get(n), model, id);
      if (!at)
        continue;
      found[n].push_back(*at);
      held = true;
      break;
    }
    if (!held)
      external.push_back(id);
  }
  std::vector<SpecExtractFragment> fragments;
  if (set != nullptr) {
    for (const std::string& n : set->names()) {
      auto f = found.find(n);
      if (f == found.end())
        continue;
      std::vector<std::string> roots;
      for (const std::string& r : f->second) {
        if (std::find(roots.begin(), roots.end(), r) == roots.end())
          roots.push_back(r);
      }
      fragments.push_back(SpecExtractFragment{
          n, set->rootOf(n), keepOnly(*set->get(n), roots), f->second});
    }
  }

  std::vector<std::string> roots = {path};
  for (const std::string& r : referenced) {
    if (std::find(roots.begin(), roots.end(), r) == roots.end())
      roots.push_back(r);
  }
  return SpecSectionExtract{keepOnly(doc, roots), path, referenced, external,
                            std::move(fragments)};
}

std::vector<std::string> extractBodyDocuments(const std::string& text) {
  // Split at each line that is `---` alone, the line break after it taken
  // with it.
  std::vector<std::string> parts;
  std::size_t start = 0;
  for (std::size_t i = 0; i <= text.size();) {
    const bool lineStart = i == 0 || text[i - 1] == '\n';
    if (lineStart && text.compare(i, 3, "---") == 0 &&
        (i + 3 == text.size() || text[i + 3] == '\n')) {
      parts.push_back(text.substr(start, i - start));
      i += 3;
      if (i < text.size())
        i++;
      start = i;
      continue;
    }
    const std::size_t nl = text.find('\n', i);
    if (nl == std::string::npos)
      break;
    i = nl + 1;
  }
  parts.push_back(text.substr(start));
  std::vector<std::string> out = {parts.front()};
  for (std::size_t k = 1; k < parts.size(); k++) {
    if (!trim(parts[k]).empty())
      out.push_back(parts[k]);
  }
  return out;
}

SpecDocument& alignExtract(const SpecModel& model, SpecDocument& fragment,
                           const SpecDocument& reference,
                           const std::string& path) {
  std::string prefix;
  for (const std::string& seg : specPathSegments(path)) {
    const std::string target = prefix.empty() ? seg : prefix + "/" + seg;
    std::string base;
    long long seq = 0;
    if (specSplitListItemSegment(seg, &base, &seq) && !prefix.empty()) {
      const std::string listPath = prefix + "/" + base;
      const std::string* id = reference.itemSectionIdOpt(target);
      std::vector<std::string> items = fragment.listItems(listPath);
      const bool holds =
          std::find(items.begin(), items.end(), target) != items.end() &&
          id != nullptr && fragment.itemSectionId(target) == *id;
      if (id != nullptr && !holds) {
        std::vector<std::string> at;
        for (const std::string& i : items) {
          const std::string* s = fragment.itemSectionIdOpt(i);
          if (s != nullptr && *s == *id)
            at.push_back(i);
        }
        if (at.size() == 1) {
          const long long index =
              std::find(items.begin(), items.end(), at.front()) - items.begin();
          if (index < seq - 1) {
            const std::string item = at.front();
            while ((long long)fragment.listItems(listPath).size() < seq)
              fragment.addListItem(listPath);
            fragment.moveListItem(model, item, seq - 1);
          }
        }
      }
    }
    prefix = target;
  }
  return fragment;
}

} // namespace som
