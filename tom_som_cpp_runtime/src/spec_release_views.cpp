/* spec_release_views — see include/spec_release_views.hpp: release views,
 * release notes and traces. */
#include "spec_release_views.hpp"

#include <algorithm>
#include <set>
#include <stdexcept>

#include "spec_major_baseline.hpp"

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

template <class T> std::string jo(const std::vector<T>& v) {
  std::string out = "[";
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ",") + v[i].toJson();
  return out + "]";
}

bool startsWith(const std::string& s, const std::string& p) {
  return s.size() >= p.size() && s.compare(0, p.size(), p) == 0;
}

bool allDigits(const std::string& s, std::size_t from, std::size_t to) {
  if (to <= from)
    return false;
  for (std::size_t i = from; i < to; i++) {
    if (s[i] < '0' || s[i] > '9')
      return false;
  }
  return true;
}

/* Whether `path` is `at` or below it; below a list are its items
 * (`<list>-<n>`) and what they hold. */
bool atOrBelow(const std::string& path, const std::string& at) {
  if (path == at || startsWith(path, at + "/"))
    return true;
  if (!startsWith(path, at + "-"))
    return false;
  const std::size_t from = at.size() + 1;
  std::size_t d = from;
  while (d < path.size() && path[d] >= '0' && path[d] <= '9')
    d++;
  return d > from && (d == path.size() || path[d] == '/');
}

std::string trim(const std::string& s) {
  auto sp = [](char c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
           c == '\v';
  };
  std::size_t a = 0, b = s.size();
  while (a < b && sp(s[a]))
    a++;
  while (b > a && sp(s[b - 1]))
    b--;
  return s.substr(a, b - a);
}

std::vector<std::string> split(const std::string& v) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    std::size_t comma = v.find(',', from);
    const std::string t = trim(v.substr(
        from, comma == std::string::npos ? std::string::npos : comma - from));
    if (!t.empty())
      out.push_back(t);
    if (comma == std::string::npos)
      break;
    from = comma + 1;
  }
  return out;
}

std::vector<std::string> segmentsOf(const std::string& p) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    std::size_t slash = p.find('/', from);
    out.push_back(p.substr(from, slash == std::string::npos ? std::string::npos
                                                            : slash - from));
    if (slash == std::string::npos)
      return out;
    from = slash + 1;
  }
}

std::string lastSegment(const std::string& p) {
  std::size_t slash = p.rfind('/');
  return slash == std::string::npos ? p : p.substr(slash + 1);
}

/* `^(.*)-(\d+)$`: the base and the number, when the segment ends so. */
bool itemSegment(const std::string& s, std::string* base, long long* n) {
  std::size_t dash = s.rfind('-');
  if (dash == std::string::npos || !allDigits(s, dash + 1, s.size()))
    return false;
  *base = s.substr(0, dash);
  *n = std::stoll(s.substr(dash + 1));
  return true;
}

/* Paths compared segment by segment, a list item's number numerically. */
int byOrder(const std::string& a, const std::string& b) {
  const std::vector<std::string> x = segmentsOf(a), y = segmentsOf(b);
  for (std::size_t i = 0; i < x.size() && i < y.size(); i++) {
    if (x[i] == y[i])
      continue;
    std::string bx, by;
    long long nx = 0, ny = 0;
    if (itemSegment(x[i], &bx, &nx) && itemSegment(y[i], &by, &ny) && bx == by)
      return nx < ny ? -1 : (nx > ny ? 1 : 0);
    return x[i] < y[i] ? -1 : 1;
  }
  return x.size() < y.size() ? -1 : (x.size() > y.size() ? 1 : 0);
}

bool byOrderLess(const std::string& a, const std::string& b) {
  return byOrder(a, b) < 0;
}

/* Every list item of `doc` with its id, in path order. */
std::vector<std::pair<std::string, std::string>>
itemsOf(const SpecDocument& doc) {
  std::vector<std::pair<std::string, std::string>> out;
  std::vector<std::string> lists = doc.listPaths();
  std::sort(lists.begin(), lists.end(), byOrderLess);
  for (const std::string& list : lists) {
    for (const std::string& item : doc.listItems(list))
      out.emplace_back(item, specItemIdOf(doc, item));
  }
  std::stable_sort(out.begin(), out.end(),
                   [](const std::pair<std::string, std::string>& a,
                      const std::pair<std::string, std::string>& b) {
                     return byOrder(a.first, b.first) < 0;
                   });
  return out;
}

/* The features an item belongs to. */
std::vector<std::string> featuresOf(const SpecDocument& doc,
                                    const std::string& item,
                                    const std::string& id) {
  if (startsWith(lastSegment(item), "FPE-"))
    return {id};
  return split(doc.formField(item + "/content", "featureId"));
}

/* The deferred features of `documents`. */
std::set<std::string>
deferredFeatures(const std::map<std::string, SpecDocument>& documents) {
  std::set<std::string> out;
  for (const auto& kv : documents) {
    const SpecDocument& doc = kv.second;
    for (const auto& it : itemsOf(doc)) {
      if (!startsWith(lastSegment(it.first), "FPE-"))
        continue;
      for (const std::string& form : doc.formPaths()) {
        if (atOrBelow(form, it.first) &&
            trim(doc.formField(form, "prioritizationStatus")) == "Deferred")
          out.insert(it.second);
      }
    }
  }
  return out;
}

template <class V>
std::map<std::string, V> filterKeys(const std::map<std::string, V>& m,
                                    const std::string& path) {
  std::map<std::string, V> out;
  for (const auto& kv : m) {
    if (atOrBelow(kv.first, path))
      out.emplace(kv.first, kv.second);
  }
  return out;
}

/* `doc` cut to the values at or below `path` (and the lists on the way,
 * holding only the item on it). */
SpecDocument restrictTo(const SpecDocument& doc, const std::string& path) {
  DocumentJson json = doc.toJson();
  DocumentJson out;
  out.content = filterKeys(json.content, path);
  out.forms = filterKeys(json.forms, path);
  out.headlines = filterKeys(json.headlines, path);
  out.codeSpecs = filterKeys(json.codeSpecs, path);
  out.units = filterKeys(json.units, path);
  out.changes = filterKeys(json.changes, path);
  for (const auto& kv : json.lists) {
    const std::string& key = kv.first;
    if (atOrBelow(key, path)) {
      out.lists.emplace(key, kv.second);
    } else if (startsWith(path, key + "-")) {
      DocListEntry e = kv.second;
      e.items.clear();
      for (const std::string& i : kv.second.items) {
        if (atOrBelow(path, i))
          e.items.push_back(i);
      }
      if (e.items.empty())
        continue;
      e.ids.clear();
      for (const auto& x : kv.second.ids) {
        if (std::find(e.items.begin(), e.items.end(), x.first) != e.items.end())
          e.ids.emplace(x.first, x.second);
      }
      out.lists.emplace(key, std::move(e));
    }
  }
  SpecDocument d;
  d.loadJson(out);
  return d;
}

std::string listOf(const std::string& item) {
  std::string base;
  long long n = 0;
  return itemSegment(item, &base, &n) ? base : item;
}

} // namespace

const std::vector<std::string>& releaseViewExcludedStatuses() {
  static const std::vector<std::string> v = {"dropped", "moved"};
  return v;
}

/* ---- names --------------------------------------------------------------- */

const char* specReleaseViewLaterName(SpecReleaseViewLater later) {
  return later == SpecReleaseViewLater::Omitted ? "omitted" : "marked";
}

std::optional<SpecReleaseViewLater>
specReleaseViewLaterByName(const std::string& name) {
  if (name == "marked")
    return SpecReleaseViewLater::Marked;
  if (name == "omitted")
    return SpecReleaseViewLater::Omitted;
  return std::nullopt;
}

const char* specReleaseViewStateName(SpecReleaseViewState state) {
  switch (state) {
  case SpecReleaseViewState::Release:
    return "release";
  case SpecReleaseViewState::Later:
    return "later";
  case SpecReleaseViewState::Deferred:
    return "deferred";
  }
  return "release";
}

const char* specTraceStateName(SpecTraceState state) {
  switch (state) {
  case SpecTraceState::Yes:
    return "yes";
  case SpecTraceState::No:
    return "no";
  case SpecTraceState::NotApplicable:
    return "notApplicable";
  case SpecTraceState::NotAvailable:
    return "notAvailable";
  }
  return "no";
}

const std::vector<std::string>& traceStripColumns() {
  static const std::vector<std::string> v = {"specified", "codeSpecs", "test",
                                             "implemented", "verified"};
  return v;
}

/* ---- JSON forms ---------------------------------------------------------- */

std::string SpecReleaseViewItem::toJson() const {
  return "{\"document\":" + jsonEncodeStr(document) +
         ",\"path\":" + jsonEncodeStr(path) + ",\"id\":" + jsonEncodeStr(id) +
         ",\"features\":" + jl(features) +
         ",\"state\":" + jsonEncodeStr(specReleaseViewStateName(state)) + "}";
}

std::string SpecReleaseView::toJson() const {
  return "{\"features\":" + jl(features) + ",\"deferred\":" + jl(deferred) +
         ",\"later\":" + jsonEncodeStr(specReleaseViewLaterName(later)) +
         ",\"path\":" + js(path) + ",\"items\":" + jo(items) + "}";
}

std::string SpecReleaseNoteItem::toJson() const {
  return "{\"id\":" + jsonEncodeStr(id) + ",\"title\":" + js(title) +
         ",\"category\":" + js(category) + ",\"status\":" + js(status) +
         ",\"delivered\":" +
         (delivered ? (*delivered ? "true" : "false") : "null") + "}";
}

std::string SpecReleaseNoteDocument::toJson() const {
  std::string cs = "{";
  for (std::size_t i = 0; i < counts.size(); i++)
    cs += (i == 0 ? "" : ",") + jsonEncodeStr(counts[i].first) + ":" +
          std::to_string(counts[i].second);
  cs += "}";
  return "{\"document\":" + jsonEncodeStr(document) +
         ",\"root\":" + jsonEncodeStr(root) + ",\"counts\":" + cs +
         ",\"sections\":" + jl(sections) + "}";
}

std::vector<SpecReleaseNoteItem> SpecReleaseNotes::delivered() const {
  std::vector<SpecReleaseNoteItem> out;
  for (const SpecReleaseNoteItem& i : items) {
    if (i.delivered && *i.delivered)
      out.push_back(i);
  }
  return out;
}

std::vector<SpecReleaseNoteItem> SpecReleaseNotes::notDelivered() const {
  std::vector<SpecReleaseNoteItem> out;
  for (const SpecReleaseNoteItem& i : items) {
    if (released && !(i.delivered && *i.delivered))
      out.push_back(i);
  }
  return out;
}

std::string SpecReleaseNotes::toJson() const {
  std::vector<std::string> d, nd;
  for (const SpecReleaseNoteItem& i : delivered())
    d.push_back(i.id);
  for (const SpecReleaseNoteItem& i : notDelivered())
    nd.push_back(i.id);
  return "{\"product\":" + js(product) + ",\"version\":" + js(version) +
         ",\"kind\":" + js(kind) + ",\"status\":" + js(status) +
         ",\"base\":" + js(base) +
         ",\"released\":" + (released ? "true" : "false") +
         ",\"items\":" + jo(items) + ",\"delivered\":" + jl(d) +
         ",\"notDelivered\":" + jl(nd) +
         ",\"diff\":" + (diff ? jo(*diff) : std::string("null")) + "}";
}

std::string SpecTraceRoute::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) +
         ",\"area\":" + jsonEncodeStr(area) +
         ",\"irDocument\":" + jsonEncodeStr(irDocument) + "}";
}

std::string SpecTraceSection::toJson() const {
  return "{\"document\":" + jsonEncodeStr(document) +
         ",\"path\":" + jsonEncodeStr(path) +
         ",\"sectionId\":" + jsonEncodeStr(sectionId) +
         ",\"headline\":" + js(headline) +
         ",\"changeItems\":" + jl(changeItems) +
         ",\"history\":{\"section\":" + jsonEncodeStr(path) +
         ",\"document\":" + jsonEncodeStr(document) + "}}";
}

std::string SpecTrace::toJson() const {
  const std::string na = "\"notAvailable\"";
  std::string st = "{";
  for (std::size_t i = 0; i < strip.size(); i++)
    st += (i == 0 ? "" : ",") + jsonEncodeStr(strip[i].first) + ":" +
          jsonEncodeStr(specTraceStateName(strip[i].second));
  st += "}";
  return "{\"item\":" + js(item) + ",\"section\":" + js(section) +
         ",\"sections\":" + jo(sections) + ",\"items\":" + jl(items) +
         ",\"areas\":" + (areas ? jo(*areas) : na) +
         ",\"extractAreas\":" + (extractAreas ? jl(*extractAreas) : na) +
         ",\"code\":" + (code ? jl(*code) : na) +
         ",\"tests\":" + (tests ? jl(*tests) : na) + ",\"strip\":" + st + "}";
}

/* ---- the release view ---------------------------------------------------- */

std::vector<std::string> releaseViewFeatures(const SpecRelease& release) {
  std::set<std::string> out, stages;
  const std::vector<std::string>& excluded = releaseViewExcludedStatuses();
  for (const SpecChangeItem& i : release.changeItems) {
    if (i.status && std::find(excluded.begin(), excluded.end(), *i.status) !=
                        excluded.end())
      continue;
    out.insert(i.features.begin(), i.features.end());
    stages.insert(i.stages.begin(), i.stages.end());
  }
  const SpecDocument* blueprint = release.blueprint();
  if (release.release.kind && *release.release.kind == "initial" &&
      blueprint != nullptr) {
    for (const auto& it : itemsOf(*blueprint)) {
      if (!stages.count(it.second))
        continue;
      for (const std::string& form : blueprint->formPaths()) {
        if (!atOrBelow(form, it.first))
          continue;
        for (const std::string& f :
             split(blueprint->formField(form, "includedFeatures")))
          out.insert(f);
      }
    }
  }
  return std::vector<std::string>(out.begin(), out.end());
}

SpecReleaseView
releaseView(const std::map<std::string, SpecDocument>& documents,
            const std::vector<std::string>& features,
            SpecReleaseViewLater later,
            const std::optional<std::string>& path) {
  const std::set<std::string> delivered(features.begin(), features.end());
  const std::set<std::string> deferred = deferredFeatures(documents);
  SpecReleaseView view;
  view.features.assign(delivered.begin(), delivered.end());
  view.deferred.assign(deferred.begin(), deferred.end());
  view.later = later;
  view.path = path;
  for (const auto& kv : documents) {
    const std::string& name = kv.first;
    SpecDocument doc;
    doc.loadJson(kv.second.toJson());
    if (path) {
      if (!doc.hasValuesUnder(*path))
        continue;
      doc = restrictTo(doc, *path);
    }
    std::vector<std::pair<std::string, SpecReleaseViewState>> judged;
    for (const auto& it : itemsOf(doc)) {
      const std::vector<std::string> fs = featuresOf(doc, it.first, it.second);
      if (fs.empty())
        continue;
      bool anyDelivered = false, allDeferred = true;
      for (const std::string& f : fs) {
        if (delivered.count(f))
          anyDelivered = true;
        if (!deferred.count(f))
          allDeferred = false;
      }
      const SpecReleaseViewState state =
          anyDelivered  ? SpecReleaseViewState::Release
          : allDeferred ? SpecReleaseViewState::Deferred
                        : SpecReleaseViewState::Later;
      view.items.push_back(
          SpecReleaseViewItem{name, it.first, it.second, fs, state});
      judged.emplace_back(it.first, state);
    }
    // Deepest first, so a removed outer item does not take an inner one's
    // path with it before it is judged.
    for (auto it = judged.rbegin(); it != judged.rend(); ++it) {
      const std::string& item = it->first;
      if (it->second == SpecReleaseViewState::Release)
        continue;
      if (later == SpecReleaseViewLater::Omitted) {
        const std::vector<std::string> items = doc.listItems(listOf(item));
        if (std::find(items.begin(), items.end(), item) != items.end())
          doc.removeListItem(item);
      } else {
        const std::string h = doc.headline(item);
        doc.setHeadline(item, (h.empty() ? specItemIdOf(doc, item) : h) + " (" +
                                  specReleaseViewStateName(it->second) + ")");
      }
    }
    view.documents.emplace(name, std::move(doc));
  }
  return view;
}

/* ---- the release notes --------------------------------------------------- */

SpecReleaseNotes releaseNotes(const SpecRelease& release,
                              const SpecDiff* diff) {
  const SpecReleasePart& part = release.release;
  SpecReleaseNotes notes;
  notes.product = part.product;
  notes.version = part.version;
  notes.kind = part.kind;
  notes.status = part.status;
  notes.base = part.base;
  notes.released = part.status && *part.status == "released";
  std::map<std::string, std::optional<bool>> record;
  for (const SpecDeliveredItem& d : release.deliveryRecord.items) {
    if (d.changeItem)
      record[*d.changeItem] = d.delivered;
  }
  for (const SpecChangeItem& i : release.changeItems) {
    SpecReleaseNoteItem n;
    n.id = i.id;
    n.title = i.title;
    n.category = i.category;
    n.status = i.status;
    if (notes.released) {
      auto at = record.find(i.id);
      n.delivered = at != record.end() && at->second ? *at->second : false;
    }
    notes.items.push_back(std::move(n));
  }
  if (diff != nullptr && !(part.kind && *part.kind == "initial")) {
    std::vector<SpecReleaseNoteDocument> docs;
    const SpecDiffChangeKind kinds[] = {
        SpecDiffChangeKind::Added, SpecDiffChangeKind::Removed,
        SpecDiffChangeKind::Moved, SpecDiffChangeKind::Changed};
    for (const SpecDiffDocument& d : diff->documents) {
      SpecReleaseNoteDocument nd;
      nd.document = d.document;
      nd.root = d.root;
      for (SpecDiffChangeKind k : kinds) {
        int n = 0;
        for (const SpecDiffChange& c : d.changes) {
          if (c.kind == k)
            n++;
        }
        nd.counts.emplace_back(specDiffChangeKindName(k), n);
      }
      for (const SpecDiffChange& c : d.changes) {
        if (std::find(nd.sections.begin(), nd.sections.end(), c.section) ==
            nd.sections.end())
          nd.sections.push_back(c.section);
      }
      docs.push_back(std::move(nd));
    }
    notes.diff = std::move(docs);
  }
  return notes;
}

/* ---- the trace ----------------------------------------------------------- */

namespace {

SpecTraceSection traceSection(const SpecDocument& doc, const std::string& name,
                              const std::string& path,
                              const std::vector<std::string>& ids) {
  SpecTraceSection s;
  s.document = name;
  s.path = path;
  std::string base;
  long long n = 0;
  s.sectionId = itemSegment(lastSegment(path), &base, &n)
                    ? specItemIdOf(doc, path)
                    : lastSegment(path);
  const std::string* h = doc.headlineOpt(path);
  if (h != nullptr)
    s.headline = *h;
  s.changeItems = ids;
  return s;
}

} // namespace

SpecTrace specTrace(const std::map<std::string, SpecDocument>& documents,
                    const std::optional<std::string>& item,
                    const std::optional<std::string>& section,
                    const SpecTraceInputs& inputs) {
  if (item.has_value() == section.has_value())
    throw std::invalid_argument("give either item or section");
  SpecTrace trace;
  trace.item = item;
  trace.section = section;
  std::set<std::string> items;
  for (const auto& kv : documents) {
    const std::string& name = kv.first;
    const SpecDocument& doc = kv.second;
    std::vector<std::string> paths = doc.changesPaths();
    std::sort(paths.begin(), paths.end(), byOrderLess);
    if (item) {
      for (const std::string& p : paths) {
        const std::vector<std::string> ids =
            doc.changes(p).value_or(std::vector<std::string>());
        if (std::find(ids.begin(), ids.end(), *item) == ids.end())
          continue;
        trace.sections.push_back(traceSection(doc, name, p, ids));
        items.insert(*item);
      }
    } else {
      bool holds = doc.hasValuesUnder(*section);
      for (const std::string& p : paths) {
        if (atOrBelow(p, *section))
          holds = true;
      }
      if (!holds)
        continue;
      trace.sections.push_back(traceSection(
          doc, name, *section,
          doc.changes(*section).value_or(std::vector<std::string>())));
      for (const std::string& p : paths) {
        if (!atOrBelow(p, *section))
          continue;
        for (const std::string& c :
             doc.changes(p).value_or(std::vector<std::string>()))
          items.insert(c);
      }
    }
  }
  auto reached = [&](const std::string& p) {
    for (const SpecTraceSection& s : trace.sections) {
      if (atOrBelow(p, s.path))
        return true;
    }
    return false;
  };

  // The ids at or below the sections: their own, their items', extracts'.
  std::set<std::string> ids;
  for (const SpecTraceSection& s : trace.sections)
    ids.insert(s.sectionId);
  for (const SpecTraceSection& s : trace.sections) {
    for (const auto& it : itemsOf(documents.at(s.document))) {
      if (atOrBelow(it.first, s.path))
        ids.insert(it.second);
    }
  }
  std::optional<std::vector<SpecTraceExtractEntry>> entries;
  if (inputs.extracts) {
    entries.emplace();
    for (const SpecTraceExtractEntry& e : *inputs.extracts) {
      if (reached(e.path))
        entries->push_back(e);
    }
    for (const SpecTraceExtractEntry& e : *entries)
      ids.insert(e.sectionId);
  }

  if (inputs.routes) {
    std::set<std::string> seen;
    std::vector<SpecTraceRoute> areas;
    for (const SpecTraceRoute& r : *inputs.routes) {
      if (reached(r.path) && seen.insert(r.area + " " + r.irDocument).second)
        areas.push_back(r);
    }
    std::stable_sort(areas.begin(), areas.end(),
                     [](const SpecTraceRoute& a, const SpecTraceRoute& b) {
                       return a.area < b.area;
                     });
    trace.areas = std::move(areas);
  }
  if (entries) {
    std::set<std::string> a;
    for (const SpecTraceExtractEntry& e : *entries)
      a.insert(e.area);
    trace.extractAreas = std::vector<std::string>(a.begin(), a.end());
  }
  if (inputs.backlinks != nullptr && inputs.backlinks->type != JsonType::Null) {
    std::vector<std::string> code;
    for (const SpecImpactTestMapping& m :
         testMappingsOfBacklinks(inputs.backlinks)) {
      for (const std::string& s : m.sections) {
        if (ids.count(s)) {
          code.push_back(m.test);
          break;
        }
      }
    }
    trace.code = std::move(code);
  }
  if (inputs.tests) {
    std::vector<std::string> mapped;
    for (const SpecImpactTestMapping& t : *inputs.tests) {
      for (const std::string& s : t.sections) {
        if (ids.count(s) || reached(s)) {
          mapped.push_back(t.test);
          break;
        }
      }
    }
    trace.tests = std::move(mapped);
  }
  trace.items.assign(items.begin(), items.end());

  const std::optional<int>& phase = inputs.phase;
  auto yesNo = [](bool b) {
    return b ? SpecTraceState::Yes : SpecTraceState::No;
  };
  auto gated = [&](int from, bool given, bool holds) {
    if (phase && *phase < from)
      return SpecTraceState::NotApplicable;
    if (!given)
      return SpecTraceState::NotAvailable;
    return yesNo(holds);
  };

  std::optional<SpecChangeItemRef> own;
  if (item)
    own = SpecChangeItemRef::parse(*item);
  const SpecChangeItem* changeItem = nullptr;
  if (own && !own->qualified()) {
    for (const SpecChangeItem& i : inputs.changeItems) {
      if (i.id == own->id) {
        changeItem = &i;
        break;
      }
    }
  }
  const bool defect = changeItem != nullptr && changeItem->category &&
                      *changeItem->category == "fDefect";
  bool redGreen = false;
  if (defect && changeItem->defect) {
    bool baseFail = false, releasePass = false;
    for (const SpecEvidenceRun& e : changeItem->defect->evidence) {
      if (e.side && *e.side == "base" && e.result && *e.result == "fail")
        baseFail = true;
      if (e.side && *e.side == "release" && e.result && *e.result == "pass")
        releasePass = true;
    }
    redGreen = baseFail && releasePass;
  }
  auto verified = [&]() {
    if (phase && *phase < 6)
      return SpecTraceState::NotApplicable;
    if (redGreen)
      return SpecTraceState::Yes;
    if (!inputs.runs || !trace.tests)
      return defect ? SpecTraceState::No : SpecTraceState::NotAvailable;
    if (trace.tests->empty())
      return SpecTraceState::No;
    std::map<std::string, std::string> result;
    for (const SpecTraceRun& r : *inputs.runs)
      result[r.test] = r.result;
    for (const std::string& t : *trace.tests) {
      auto at = result.find(t);
      if (at == result.end() || at->second != "pass")
        return SpecTraceState::No;
    }
    return SpecTraceState::Yes;
  };

  trace.strip = {
      {"specified", yesNo(!trace.sections.empty())},
      {"codeSpecs",
       gated(4, entries.has_value(), entries && !entries->empty())},
      {"test",
       gated(5, trace.tests.has_value(), trace.tests && !trace.tests->empty())},
      {"implemented",
       gated(6, trace.code.has_value(), trace.code && !trace.code->empty())},
      {"verified", verified()},
  };
  return trace;
}

} // namespace som
