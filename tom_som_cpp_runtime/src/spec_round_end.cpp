/* spec_round_end — the end of a review round of a release and the
 * base-to-release report. A port of the Dart reference
 * `release/spec_round_end.dart` (and `specPlanningWrites` of
 * `release/spec_dep_update.dart`). */
#include "spec_round_end.hpp"

#include <algorithm>
#include <regex>

#include "spec_change_marks.hpp"
#include "spec_document_markdown.hpp"
#include "spec_document_set.hpp"
#include "spec_reflection.hpp"
#include "spec_review_annotations.hpp"
#include "spec_round_end_internal.hpp"

namespace som {

/* ---- planning writes ----------------------------------------------------- */

const std::vector<std::string>& depPlanningPlaces() {
  static const std::vector<std::string> places = {
      "/spec/generated", "/spec/state", "/spec/plannedAvailability",
      "/spec/providerRelease", "/spec/providerReleaseStatus"};
  return places;
}

std::set<int>
specPlanningWrites(const std::optional<SpecEmbeddedContent>& def,
                   const std::vector<SpecEmbeddedChange>& changes) {
  if (!def || def->mediaType != kDepChangesMediaType)
    return {};
  auto atPlace = [](const std::string& pointer) {
    for (const std::string& p : depPlanningPlaces()) {
      if (pointer == p || rj::startsWith(pointer, p + "/"))
        return true;
    }
    return false;
  };
  std::map<std::string, std::vector<int>> byEntry;
  std::set<std::string> mixed;
  for (std::size_t i = 0; i < changes.size(); i++) {
    if (!changes[i].key)
      continue;
    const std::string& key = *changes[i].key;
    byEntry[key].push_back(static_cast<int>(i));
    if (!atPlace(changes[i].pointer))
      mixed.insert(key);
  }
  std::set<int> out;
  for (const auto& kv : byEntry) {
    if (mixed.count(kv.first) != 0)
      continue;
    out.insert(kv.second.begin(), kv.second.end());
  }
  return out;
}

/* ---- refusals ----------------------------------------------------------- */

const char* specRoundEndRefusalCodeName(SpecRoundEndRefusalCode code) {
  switch (code) {
  case SpecRoundEndRefusalCode::PrmInvalid:
    return "prmInvalid";
  case SpecRoundEndRefusalCode::NotInWork:
    return "notInWork";
  case SpecRoundEndRefusalCode::FromDocuments:
    return "fromDocuments";
  case SpecRoundEndRefusalCode::ToDocuments:
    return "toDocuments";
  }
  return "";
}

std::string SpecRoundEndRefusal::toJson() const {
  return "{\"code\":" + jsonEncodeStr(specRoundEndRefusalCodeName(code)) +
         ",\"concerns\":" + (concerns ? jsonEncodeStr(*concerns) : "null") +
         ",\"set\":" + (setJson ? *setJson : "null") +
         ",\"message\":" + jsonEncodeStr(what()) + "}";
}

SpecRelease specRoundEndRelease(const SpecModel& model,
                                const SpecDocument& prm) {
  std::optional<SpecRelease> release;
  try {
    release = specReleaseOfPrm(model, prm);
  } catch (const SpecDocumentSetError&) {
    release = std::nullopt;
  }
  if (!release)
    throw SpecRoundEndRefusal(SpecRoundEndRefusalCode::PrmInvalid,
                              "the release document holds no release (PRM)");
  const SpecReleasePart& rel = release->release;
  if (rel.status != std::optional<std::string>("inWork")) {
    throw SpecRoundEndRefusal(
        SpecRoundEndRefusalCode::NotInWork,
        release->label() + " is " +
            (rel.status ? *rel.status : std::string("without a status")) +
            ", not in work: only a release in work ends review rounds",
        release->label());
  }
  return std::move(*release);
}

/* ---- the result --------------------------------------------------------- */

JsonPtr SpecRoundChange::toReportEntry() const {
  JsonPtr o = rj::obj();
  rj::put(o, "document", rj::str(document));
  rj::put(o, "path", rj::str(change.path));
  rj::put(o, "fromPath", rj::optStr(change.fromPath));
  rj::put(o, "section", rj::str(change.section));
  rj::put(o, "chain", rj::str(chain));
  rj::put(o, "kind", rj::str(specVersionChangeKindName(change.kind)));
  rj::put(o, "what", rj::str(specVersionValueKindName(change.what)));
  rj::put(o, "field", rj::optStr(change.field));
  rj::put(o, "sectionId", rj::optStr(change.sectionId));
  rj::put(o, "changeItems", rj::strs(changeItems));
  rj::put(o, "unattributed", rj::boolean(unattributed));
  rj::put(o, "old", rj::optStr(change.oldValue));
  rj::put(o, "new", rj::optStr(change.newValue));
  if (change.embedded) {
    JsonPtr list = rj::arr();
    const std::vector<SpecEmbeddedChange>& e = *change.embedded;
    for (std::size_t i = 0; i < e.size(); i++) {
      JsonPtr x = rj::obj();
      rj::put(x, "kind", rj::str(specVersionChangeKindName(e[i].kind)));
      rj::put(x, "key", rj::optStr(e[i].key));
      rj::put(x, "address",
              !e[i].key || !embeddedSection
                  ? rj::null()
                  : rj::str(SpecEmbeddedContent::entryAddress(*embeddedSection,
                                                              *e[i].key)));
      rj::put(x, "pointer", rj::str(e[i].pointer));
      rj::put(x, "old", e[i].oldValue);
      rj::put(x, "new", e[i].newValue);
      if (planning.count(static_cast<int>(i)) != 0)
        rj::put(x, "planning", rj::boolean(true));
      list->array.push_back(x);
    }
    rj::put(o, "embedded", list);
  }
  return o;
}

std::string SpecRoundChange::toJson() const {
  return rj::encode(toReportEntry());
}

static JsonPtr sectionJson(const SpecRoundSection& s) {
  JsonPtr o = rj::obj();
  rj::put(o, "number", rj::integer(s.number));
  rj::put(o, "document", rj::str(s.document));
  rj::put(o, "path", rj::str(s.path));
  rj::put(o, "chain", rj::str(s.chain));
  rj::put(o, "start", rj::optStr(s.start));
  rj::put(o, "now", rj::optStr(s.now));
  JsonPtr c = rj::arr();
  for (int i : s.changes)
    c->array.push_back(rj::integer(i));
  rj::put(o, "changes", c);
  return o;
}

std::string SpecRoundSection::toJson() const {
  return rj::encode(sectionJson(*this));
}

std::string SpecRemovedMarks::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) +
         ",\"field\":" + (field ? jsonEncodeStr(*field) : "null") + "}";
}

std::optional<std::string> SpecPlanningWrite::address() const {
  if (!section || !change.key)
    return std::nullopt;
  return SpecEmbeddedContent::entryAddress(*section, *change.key);
}

JsonPtr SpecPlanningWrite::toJsonValue() const {
  JsonPtr o = rj::obj();
  rj::put(o, "document", rj::str(document));
  rj::put(o, "path", rj::str(path));
  rj::put(o, "section", rj::optStr(section));
  rj::put(o, "key", rj::optStr(change.key));
  rj::put(o, "address", rj::optStr(address()));
  rj::put(o, "pointer", rj::str(change.pointer));
  rj::put(o, "kind", rj::str(specVersionChangeKindName(change.kind)));
  rj::put(o, "old", change.oldValue);
  rj::put(o, "new", change.newValue);
  return o;
}

std::string SpecPlanningWrite::toJson() const {
  return rj::encode(toJsonValue());
}

int SpecRoundEnd::unattributedCount() const {
  int n = 0;
  for (const SpecRoundChange& c : changes)
    n += c.unattributed ? 1 : 0;
  return n;
}

static JsonPtr releaseJson(
    const std::vector<std::pair<std::string, std::optional<std::string>>>&
        release) {
  JsonPtr o = rj::obj();
  for (const auto& kv : release)
    rj::put(o, kv.first, rj::optStr(kv.second));
  return o;
}

std::string SpecRoundEnd::toJson() const {
  JsonPtr o = rj::obj();
  rj::put(o, "release", releaseJson(release));
  rj::put(o, "round", rj::str(round));
  rj::put(o, "step", rj::optStr(step));
  rj::put(o, "fromCommit", rj::str(fromCommit));
  rj::put(o, "toCommit", rj::str(toCommit));
  rj::put(o, "documents", rj::strs(documents));
  JsonPtr cs = rj::arr();
  for (const SpecRoundChange& c : changes)
    cs->array.push_back(c.toReportEntry());
  rj::put(o, "changes", cs);
  JsonPtr ss = rj::arr();
  for (const SpecRoundSection& s : sections)
    ss->array.push_back(sectionJson(s));
  rj::put(o, "sections", ss);
  if (!planningWrites.empty()) {
    JsonPtr ws = rj::arr();
    for (const SpecPlanningWrite& w : planningWrites)
      ws->array.push_back(w.toJsonValue());
    rj::put(o, "planningWrites", ws);
  }
  rj::put(o, "unattributed", rj::integer(unattributedCount()));
  JsonPtr rm = rj::obj();
  for (const auto& kv : removed) {
    JsonPtr l = rj::arr();
    for (const SpecRemovedMarks& r : kv.second) {
      JsonPtr x = rj::obj();
      rj::put(x, "path", rj::str(r.path));
      rj::put(x, "field", rj::optStr(r.field));
      l->array.push_back(x);
    }
    rj::put(rm, kv.first, l);
  }
  rj::put(o, "removed", rm);
  return rj::encode(o);
}

/* ---- the chunks of a rendition ------------------------------------------ */

namespace {

const std::regex& headingIdRe() {
  static const std::regex re("<!--\\[([^\\]]+)\\]");
  return re;
}

std::optional<std::string> headingIdOf(const std::string& line) {
  std::smatch m;
  if (std::regex_search(line, m, headingIdRe()))
    return m[1].str();
  return std::nullopt;
}

/* A document's rendition cut into its sections' parts. */
class Chunks {
public:
  Chunks(std::optional<SpecMarkdownRendition> rendition,
         std::string rootSegment)
      : rendition_(std::move(rendition)), rootSegment_(std::move(rootSegment)) {
    if (rendition_) {
      lines_ = rj::split(rendition_->markdown, '\n');
      for (const auto& kv : rendition_->headingPaths)
        headingLines_.push_back(kv.first);
    }
  }

  /* The heading line of the heading whose path is the longest prefix of
   * `path` (the first on equal length); 0 when none. */
  int lineOf(const std::string& path) const {
    if (!rendition_)
      return 0;
    int best = 0;
    long long bestLen = -1;
    for (int l : headingLines_) {
      const std::string& hp = rendition_->headingPaths.at(l);
      if (covers(hp, path) && static_cast<long long>(hp.size()) > bestLen) {
        best = l;
        bestLen = static_cast<long long>(hp.size());
      }
    }
    return best;
  }

  static bool covers(const std::string& heading, const std::string& path) {
    if (path == heading || rj::startsWith(path, heading + "/"))
      return true;
    if (!rj::startsWith(path, heading + "-"))
      return false;
    std::size_t k = heading.size() + 1;
    const std::size_t start = k;
    while (k < path.size() && path[k] >= '0' && path[k] <= '9')
      k++;
    return k > start && (k == path.size() || path[k] == '/');
  }

  static int level(const std::string& line) {
    std::size_t n = 0;
    while (n < line.size() && line[n] == '#')
      n++;
    if (n > 0 && n < line.size() && line[n] == ' ')
      return static_cast<int>(n);
    static const std::string div = "<div class=\"heading";
    if (rj::startsWith(line, div)) {
      std::size_t k = div.size();
      const std::size_t s = k;
      while (k < line.size() && line[k] >= '0' && line[k] <= '9')
        k++;
      if (k > s && k < line.size() && line[k] == '"')
        return std::stoi(line.substr(s, k - s));
    }
    return 0;
  }

  std::string chain(const std::string& path,
                    const std::optional<std::string>& sectionId) const {
    const int line = lineOf(path);
    if (line == 0)
      return sectionId ? *sectionId : rootSegment_;
    std::vector<std::string> ids;
    int lv = level(lines_[line - 1]);
    ids.push_back(headingIdOf(lines_[line - 1]).value_or(""));
    for (int l = line - 1; l >= 1 && lv > 1; l--) {
      if (rendition_->headingPaths.count(l) == 0)
        continue;
      const int x = level(lines_[l - 1]);
      if (x > 0 && x < lv) {
        ids.insert(ids.begin(), headingIdOf(lines_[l - 1]).value_or(""));
        lv = x;
      }
    }
    const std::string& own = rendition_->headingPaths.at(line);
    if (own != path && sectionId)
      ids.push_back(*sectionId);
    return rj::join(ids, " > ");
  }

  std::optional<std::string> chunk(const std::string& path) const {
    const int line = lineOf(path);
    if (line == 0)
      return std::nullopt;
    int next = 0;
    for (int l : headingLines_) {
      if (l > line) {
        next = l;
        break;
      }
    }
    const std::size_t end =
        next == 0 ? lines_.size() : static_cast<std::size_t>(next - 1);
    std::vector<std::string> part(lines_.begin() + (line - 1),
                                  lines_.begin() + end);
    while (!part.empty() && rj::isBlank(part.back()))
      part.pop_back();
    return rj::join(part, "\n");
  }

private:
  std::optional<SpecMarkdownRendition> rendition_;
  std::string rootSegment_;
  std::vector<std::string> lines_;
  std::vector<int> headingLines_;
};

std::optional<SpecMarkdownRendition>
viewOf(const SpecModel& model, const SpecDocument& doc, const SpecRoot& root) {
  if (doc.isEmpty())
    return std::nullopt;
  return markdownExportRootWithMap(model, doc, root);
}

/* The longest earlier path of `renamed` `path` equals or lies beneath,
 * replaced by its later path. */
std::string renamedPath(const std::map<std::string, std::string>& renamed,
                        const std::string& path) {
  const std::string* best = nullptr;
  for (const auto& kv : renamed) {
    if ((path == kv.first || rj::startsWith(path, kv.first + "/")) &&
        (best == nullptr || kv.first.size() > best->size()))
      best = &kv.first;
  }
  return best == nullptr ? path : renamed.at(*best) + path.substr(best->size());
}

std::optional<std::string> fromSectionOf(const SpecVersionChange& c) {
  if (!c.fromPath)
    return std::nullopt;
  if (c.what == SpecVersionValueKind::Content ||
      c.what == SpecVersionValueKind::FormField)
    return specChangeSectionOf(*c.fromPath);
  return c.fromPath;
}

std::vector<SpecRemovedMarks> markedValues(const SpecDocument& doc) {
  std::vector<SpecRemovedMarks> out;
  std::vector<std::string> cps = doc.contentPaths();
  std::sort(cps.begin(), cps.end());
  for (const std::string& p : cps) {
    if (hasReleaseChangeMarks(doc.content(p)))
      out.push_back({p, std::nullopt});
  }
  std::vector<std::string> fps = doc.formPaths();
  std::sort(fps.begin(), fps.end());
  for (const std::string& p : fps) {
    std::vector<std::string> fs = doc.formFieldNames(p);
    std::sort(fs.begin(), fs.end());
    for (const std::string& f : fs) {
      if (hasReleaseChangeMarks(doc.formField(p, f)))
        out.push_back({p, f});
    }
  }
  std::vector<std::string> hps = doc.headlinePaths();
  std::sort(hps.begin(), hps.end());
  for (const std::string& p : hps) {
    if (hasReleaseChangeMarks(doc.headline(p)))
      out.push_back({p, std::string(kSpecHeadlineField)});
  }
  std::stable_sort(out.begin(), out.end(),
                   [](const SpecRemovedMarks& a, const SpecRemovedMarks& b) {
                     if (a.path != b.path)
                       return a.path < b.path;
                     return a.field.value_or("") < b.field.value_or("");
                   });
  return out;
}

std::vector<std::string> tokensOf(const std::optional<std::string>& text) {
  if (!text || text->find("{#") == std::string::npos)
    return {};
  std::vector<std::string> out;
  for (const review_internal::ReviewMark& m :
       review_internal::reviewMarks(*text)) {
    if (!m.releaseChange)
      continue;
    for (const std::string& i : m.changeItems) {
      if (std::find(out.begin(), out.end(), i) == out.end())
        out.push_back(i);
    }
  }
  return out;
}

bool isValue(const SpecVersionChange& c) {
  return c.what == SpecVersionValueKind::Content ||
         c.what == SpecVersionValueKind::FormField ||
         c.what == SpecVersionValueKind::Headline;
}

std::vector<std::string> merged(std::vector<std::string> a,
                                const std::vector<std::string>& b) {
  for (const std::string& x : b) {
    if (std::find(a.begin(), a.end(), x) == a.end())
      a.push_back(x);
  }
  return a;
}

std::pair<std::vector<std::string>, bool>
attributeByHeading(const SpecVersionChange& c, const SpecDocument& holder) {
  std::vector<std::string> items = tokensOf(c.newValue);
  items = merged(
      items, holder.changes(c.section).value_or(std::vector<std::string>()));
  return {items, items.empty()};
}

bool isProseAt(const SpecSchemaViewRef& view, const std::string& pointer,
               bool keyed) {
  SpecSchemaViewRef v = keyed ? (view ? view->items() : nullptr) : view;
  if (pointer.empty())
    return false;
  for (const std::string& raw : rj::split(pointer.substr(1), '/')) {
    std::string key;
    for (std::size_t i = 0; i < raw.size(); i++) {
      if (raw[i] == '~' && i + 1 < raw.size() && raw[i + 1] == '1') {
        key += '/';
        i++;
      } else {
        key += raw[i];
      }
    }
    std::string k2;
    for (std::size_t i = 0; i < key.size(); i++) {
      if (key[i] == '~' && i + 1 < key.size() && key[i + 1] == '0') {
        k2 += '~';
        i++;
      } else {
        k2 += key[i];
      }
    }
    v = v ? v->child(k2) : nullptr;
    if (!v)
      return false;
  }
  return v ? v->isProse() : false;
}

std::pair<std::vector<std::string>, bool>
attribute(const SpecModel& model, const SpecSchemaResolver& resolver,
          const SpecVersionChange& c, const SpecDocument& after,
          const std::map<std::string, std::string>& renamed) {
  auto ids = [&after](const std::string& path) {
    return after.changes(path).value_or(std::vector<std::string>());
  };
  switch (c.what) {
  case SpecVersionValueKind::Content:
  case SpecVersionValueKind::FormField:
  case SpecVersionValueKind::Headline: {
    const std::vector<std::string> tokens = tokensOf(c.newValue);
    std::optional<SpecEmbeddedContent> def;
    if (c.what == SpecVersionValueKind::Content)
      def = specEmbeddedContentAt(model, c.path);
    const std::string origNew = specRoundOriginalText(c.newValue.value_or(""));
    const std::string origOld = specRoundOriginalText(c.oldValue.value_or(""));
    if (def && !origNew.empty() && !origOld.empty()) {
      SpecEmbeddedParse pn = parseEmbeddedYaml(origNew);
      SpecEmbeddedParse po = parseEmbeddedYaml(origOld);
      if (pn.ok() && po.ok()) {
        const std::vector<SpecEmbeddedChange> all = diffEmbeddedValues(
            po.value, pn.value,
            def->itemKey.empty() ? std::nullopt
                                 : std::optional<std::string>(def->itemKey));
        const std::set<int> planning = specPlanningWrites(def, all);
        std::vector<const SpecEmbeddedChange*> rest;
        for (std::size_t i = 0; i < all.size(); i++) {
          if (planning.count(static_cast<int>(i)) == 0)
            rest.push_back(&all[i]);
        }
        const std::vector<std::string> heading = ids(c.section);
        std::vector<std::string> items = merged(tokens, heading);
        if (rest.empty())
          return {items, false};
        SpecSchemaViewRef view = embeddedSchemaView(def, resolver);
        bool unmarkedProse = false, recordedOnly = false;
        for (const SpecEmbeddedChange* r : rest) {
          if (r->kind == SpecVersionChangeKind::Changed && r->oldValue &&
              r->oldValue->type == JsonType::Str && r->newValue &&
              r->newValue->type == JsonType::Str &&
              isProseAt(view, r->pointer, !def->itemKey.empty())) {
            unmarkedProse = true;
          } else {
            recordedOnly = true;
          }
        }
        return {items, unmarkedProse || (recordedOnly && heading.empty())};
      }
    }
    return {tokens, origNew != origOld};
  }
  case SpecVersionValueKind::CodeSpec:
  case SpecVersionValueKind::Units:
  case SpecVersionValueKind::ItemId: {
    std::vector<std::string> items = ids(c.section);
    return {items, items.empty()};
  }
  case SpecVersionValueKind::Item: {
    if (c.kind == SpecVersionChangeKind::Added) {
      std::vector<std::string> items = ids(c.path);
      return {items, items.empty()};
    }
    std::optional<std::string> list = specListOfItem(c.path);
    std::vector<std::string> items =
        list ? ids(renamedPath(renamed, *list)) : std::vector<std::string>();
    return {items, items.empty()};
  }
  case SpecVersionValueKind::Order: {
    std::vector<std::string> items = ids(c.path);
    for (const std::string& i : after.listItems(c.path))
      items = merged(items, ids(i));
    return {items, items.empty()};
  }
  }
  return {{}, false};
}

struct Compared {
  std::vector<std::string> documents;
  std::vector<SpecRoundChange> changes;
  std::vector<SpecRoundSection> sections;
  std::vector<SpecPlanningWrite> planningWrites;
};

Compared compareSets(const SpecModel& model, const SpecSchemaResolver& resolver,
                     const SpecDocumentSet& fromSet,
                     const SpecDocumentSet& toSet, bool attributing,
                     bool byHeadingIds) {
  SpecReflection refl(model);
  struct Pair {
    std::string name, root;
    const SpecDocument* before;
    const SpecDocument* after;
  };
  static const SpecDocument empty;
  std::vector<Pair> pairs;
  for (const std::string& name : toSet.names()) {
    const std::string root = toSet.rootOf(name);
    std::optional<std::string> old = fromSet.nameOf(root);
    pairs.push_back(
        {name, root, old ? fromSet.get(*old) : &empty, toSet.get(name)});
  }
  for (const std::string& name : fromSet.names()) {
    const std::string root = fromSet.rootOf(name);
    if (toSet.nameOf(root))
      continue;
    pairs.push_back({name, root, fromSet.get(name), &empty});
  }

  Compared out;
  for (const Pair& pr : pairs) {
    const SpecDocument& before = *pr.before;
    const SpecDocument& after = *pr.after;
    SpecVersionComparison comparison = compareSpecVersions(
        before, after, &model, SpecCompareView::Release, &resolver);
    if (comparison.isEmpty())
      continue;
    const SpecRoot& root = model.rootByType(pr.root);
    Chunks fromChunks(viewOf(model, before, root),
                      SpecReflection::rootSegment(root));
    Chunks toChunks(viewOf(model, after, root),
                    SpecReflection::rootSegment(root));

    std::map<std::string, std::size_t> bySection;
    for (const SpecVersionChange& c : comparison.changes) {
      const bool removed = c.kind == SpecVersionChangeKind::Removed;
      std::set<int> planning;
      if (c.embedded)
        planning = specPlanningWrites(specEmbeddedContentAt(model, c.path),
                                      *c.embedded);
      if (!planning.empty()) {
        const std::string section =
            specEmbeddedSectionId(model, removed ? before : after, c.path);
        for (int i : planning) {
          SpecPlanningWrite w;
          w.document = pr.name;
          w.path = c.path;
          w.section = section;
          w.change = (*c.embedded)[static_cast<std::size_t>(i)];
          out.planningWrites.push_back(std::move(w));
        }
        if (planning.size() == c.embedded->size())
          continue;
      }
      std::pair<std::vector<std::string>, bool> attribution =
          byHeadingIds && isValue(c)
              ? attributeByHeading(c, removed ? before : after)
              : attribute(model, resolver, c, after, comparison.renamed);
      const Chunks& chunks = removed ? fromChunks : toChunks;
      const std::string chain = chunks.chain(c.section, c.sectionId);
      const int index = static_cast<int>(out.changes.size());
      SpecRoundChange rc;
      rc.document = pr.name;
      rc.change = c;
      rc.chain = chain;
      rc.changeItems = attribution.first;
      rc.unattributed = attributing && attribution.second;
      if (c.embedded)
        rc.embeddedSection =
            specEmbeddedSectionId(model, removed ? before : after, c.path);
      rc.planning = planning;
      out.changes.push_back(std::move(rc));
      const std::string& key = c.section;
      auto at = bySection.find(key);
      if (at != bySection.end()) {
        out.sections[at->second].changes.push_back(index);
        continue;
      }
      bySection[key] = out.sections.size();
      const std::optional<std::string> fromSection = fromSectionOf(c);
      const bool isItem = c.what == SpecVersionValueKind::Item;
      const std::string nowPath =
          removed ? renamedPath(comparison.renamed, key) : key;
      const bool existedBefore =
          !(isItem && c.kind == SpecVersionChangeKind::Added) && fromSection &&
          before.hasValuesUnder(*fromSection);
      const bool existsNow =
          !(isItem && removed) && after.hasValuesUnder(nowPath);
      SpecRoundSection s;
      s.number = static_cast<int>(out.sections.size()) + 1;
      s.document = pr.name;
      s.path = key;
      s.chain = chain;
      if (existedBefore)
        s.start = fromChunks.chunk(*fromSection);
      if (existsNow)
        s.now = toChunks.chunk(nowPath);
      s.changes = {index};
      out.sections.push_back(std::move(s));
    }
  }
  for (const Pair& p : pairs)
    out.documents.push_back(p.name);
  return out;
}

/* ---- the report ---------------------------------------------------------- */

std::string fenced(const std::string& language, const std::string& text) {
  std::size_t longest = 0;
  for (const std::string& line : rj::split(text, '\n')) {
    const std::string t = rj::trimLeft(line);
    std::size_t n = 0;
    while (n < t.size() && t[n] == '`')
      n++;
    if (n > longest)
      longest = n;
  }
  const std::string fence(longest + 1 < 3 ? 3 : longest + 1, '`');
  return fence + language + "\n" + text + "\n" + fence;
}

std::string describe(const SpecRoundChange& rc) {
  const SpecVersionChange& c = rc.change;
  std::string what;
  switch (c.what) {
  case SpecVersionValueKind::Content:
    what = "content";
    break;
  case SpecVersionValueKind::FormField:
    what = "form field " + c.field.value_or("null");
    break;
  case SpecVersionValueKind::Headline:
    what = "headline";
    break;
  case SpecVersionValueKind::CodeSpec:
    what = "codeSpec";
    break;
  case SpecVersionValueKind::Units:
    what = "units";
    break;
  case SpecVersionValueKind::Item:
    what = "item " + (c.sectionId ? *c.sectionId : c.path);
    break;
  case SpecVersionValueKind::ItemId:
    what = "section id";
    break;
  case SpecVersionValueKind::Order:
    what = "order";
    break;
  }
  const std::string items =
      rc.changeItems.empty() ? "" : " (" + rj::join(rc.changeItems, ", ") + ")";
  return std::string(specVersionChangeKindName(c.kind)) + " " + what + items +
         (rc.unattributed ? ", unattributed" : "");
}

struct ReportArgs {
  std::string kind = "round";
  std::optional<std::string> base, round, step, fromCommit, toCommit;
};

std::string
report(const std::vector<std::pair<std::string, std::optional<std::string>>>&
           release,
       const ReportArgs& a, const std::vector<std::string>& documents,
       const std::vector<SpecRoundChange>& changes,
       const std::vector<SpecRoundSection>& sections,
       const std::vector<SpecPlanningWrite>& planningWrites,
       const JsonRef& data) {
  auto rel = [&release](const std::string& k) {
    for (const auto& kv : release) {
      if (kv.first == k)
        return kv.second.value_or("");
    }
    return std::string();
  };
  int unattributed = 0;
  for (const SpecRoundChange& c : changes)
    unattributed += c.unattributed ? 1 : 0;
  const bool isRound = a.kind == "round";
  const bool planning = !planningWrites.empty();
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w(std::string("<!-- docspec: ") +
    (planning ? kChangeReportPlanningDocSpec : kChangeReportDocSpec) + " -->");
  w("# <!--[CHANGE-REPORT]--> Change Report " +
    (isRound ? a.round.value_or("null") : a.kind) + ": " + rel("product") +
    " " + rel("version"));
  w("");
  w("## <!--[REPORT]--> Report");
  w("");
  w("Kind: " + a.kind);
  w("Product: " + rel("product"));
  w("Version: " + rel("version"));
  if (!isRound)
    w("Base: " + a.base.value_or("-"));
  if (a.round)
    w("Round: " + *a.round);
  if (a.step)
    w("Step: " + *a.step);
  if (a.fromCommit)
    w("FromCommit: " + *a.fromCommit);
  if (a.toCommit)
    w("ToCommit: " + *a.toCommit);
  w("Documents: " + (documents.empty() ? "-" : rj::join(documents, ", ")));
  w("Summary: " + std::to_string(changes.size()) + " change(s) in " +
    std::to_string(sections.size()) + " section(s), " +
    std::to_string(unattributed) + " unattributed" +
    (planning
         ? ", " + std::to_string(planningWrites.size()) + " planning write(s)"
         : ""));
  w("");
  w("## <!--[SECTIONS]--> Changed Sections");
  w("");
  w(sections.empty() ? (isRound ? "The round changed no section."
                                : "The release changed no section of its base.")
    : isRound
        ? "Every section the round changed, as it stood at the round start "
          "and as it stands now, with all its markers."
        : "Every section the release changed, as it stood in the base and as "
          "it stands in the release, with its heading change ids.");
  for (const SpecRoundSection& s : sections) {
    std::vector<const SpecRoundChange*> own;
    for (int i : s.changes)
      own.push_back(&changes[static_cast<std::size_t>(i)]);
    std::vector<std::string> items;
    int unatt = 0;
    std::vector<std::string> described;
    for (const SpecRoundChange* c : own) {
      items = merged(items, c->changeItems);
      unatt += c->unattributed ? 1 : 0;
      described.push_back(describe(*c));
    }
    w("");
    w("### <!--[CS-" + std::to_string(s.number) + "]--> " + s.document + ": " +
      s.chain);
    w("");
    w("Document: " + s.document);
    w("Path: " + s.path);
    w("ChangeItems: " + (items.empty() ? "-" : rj::join(items, ", ")));
    w("Unattributed: " + std::to_string(unatt));
    w("Changes: " + rj::join(described, "; "));
    if (s.start) {
      w("");
      w("#### <!--[START-" + std::to_string(s.number) + "]--> " +
        (isRound ? "At the Round Start" : "In the Base"));
      w("");
      w(fenced("markdown", *s.start));
    }
    if (s.now) {
      w("");
      w("#### <!--[NOW-" + std::to_string(s.number) + "]--> " +
        (isRound ? "Now" : "In the Release"));
      w("");
      w(fenced("markdown", *s.now));
    }
  }
  if (planning) {
    w("");
    w("## <!--[PLANNING]--> Planning Writes");
    w("");
    w("The dependency update's planning writes, apart from the "
      "specification's changes: never change marks, never unattributed.");
    w("");
    for (const SpecPlanningWrite& pw : planningWrites) {
      const SpecEmbeddedChange& c = pw.change;
      const std::optional<std::string> addr = pw.address();
      w("- " + pw.document + ": " +
        (addr    ? *addr
         : c.key ? *c.key
                 : std::string("null")) +
        " `" + c.pointer + "` " + specVersionChangeKindName(c.kind) + ": " +
        rj::encode(c.oldValue) + " \xE2\x86\x92 " + rj::encode(c.newValue));
    }
  }
  w("");
  w("## <!--[CHANGES]--> Changes");
  w("");
  w(embeddedYamlFence(writeEmbeddedYaml(data)));
  return b;
}

JsonPtr summaryJson(const Compared& c) {
  JsonPtr s = rj::obj();
  int unatt = 0;
  for (const SpecRoundChange& x : c.changes)
    unatt += x.unattributed ? 1 : 0;
  rj::put(s, "changes", rj::integer(static_cast<long long>(c.changes.size())));
  rj::put(s, "sections",
          rj::integer(static_cast<long long>(c.sections.size())));
  rj::put(s, "unattributed", rj::integer(unatt));
  if (!c.planningWrites.empty())
    rj::put(s, "planningWrites",
            rj::integer(static_cast<long long>(c.planningWrites.size())));
  return s;
}

void putChanges(const JsonPtr& data, const Compared& c) {
  JsonPtr cs = rj::arr();
  for (const SpecRoundChange& x : c.changes)
    cs->array.push_back(x.toReportEntry());
  rj::put(data, "changes", cs);
  if (!c.planningWrites.empty()) {
    JsonPtr ws = rj::arr();
    for (const SpecPlanningWrite& w : c.planningWrites)
      ws->array.push_back(w.toJsonValue());
    rj::put(data, "planningWrites", ws);
  }
}

SpecDocumentSet
assemble(const SpecModel& model,
         const std::vector<std::pair<std::string, SpecDocument>>& docs,
         SpecRoundEndRefusalCode code, const std::string& when) {
  try {
    return SpecDocumentSet::fromFragments(model, docs);
  } catch (const SpecDocumentSetError& e) {
    throw SpecRoundEndRefusal(code,
                              "the documents " + when +
                                  " do not form a document set: " + e.message,
                              std::nullopt, e.toJson());
  }
}

} // namespace

/* ---- roundEnd ------------------------------------------------------------ */

SpecRoundEnd
roundEnd(const SpecModel& model, const SpecDocument& prm,
         const std::vector<std::pair<std::string, SpecDocument>>& from,
         const std::vector<std::pair<std::string, SpecDocument>>& to,
         const std::string& round, const std::optional<std::string>& step,
         const std::string& fromCommit, const std::string& toCommit,
         bool reportOnly, const SpecSchemaResolver* schemas) {
  const SpecRelease release = specRoundEndRelease(model, prm);
  const SpecDocumentSet fromSet =
      assemble(model, from, SpecRoundEndRefusalCode::FromDocuments,
               "at the round start");
  const SpecDocumentSet toSet =
      assemble(model, to, SpecRoundEndRefusalCode::ToDocuments, "now");
  const SpecSchemaResolver fallback;
  const SpecSchemaResolver& resolver = schemas ? *schemas : fallback;
  Compared compared = compareSets(
      model, resolver, fromSet, toSet,
      release.release.kind != std::optional<std::string>("initial"), false);

  SpecRoundEnd out;
  if (!reportOnly) {
    for (const auto& kv : to) {
      std::vector<SpecRemovedMarks> values = markedValues(kv.second);
      if (values.empty())
        continue;
      SpecDocument view = specReleaseView(kv.second, &model, &resolver);
      view.setEmbeddedBinding(kv.second.embeddedBinding());
      out.cleaned.emplace_back(kv.first, std::move(view));
      out.removed.emplace_back(kv.first, std::move(values));
    }
  }
  const SpecReleasePart& rel = release.release;
  out.release = {
      {"product", rel.product}, {"version", rel.version}, {"kind", rel.kind}};
  JsonPtr data = rj::obj();
  rj::put(data, "kind", rj::str("round"));
  rj::put(data, "product", rj::str(rel.product.value_or("")));
  rj::put(data, "version", rj::str(rel.version.value_or("")));
  rj::put(data, "round", rj::str(round));
  rj::put(data, "step", rj::optStr(step));
  rj::put(data, "fromCommit", rj::str(fromCommit));
  rj::put(data, "toCommit", rj::str(toCommit));
  rj::put(data, "documents", rj::strs(compared.documents));
  rj::put(data, "summary", summaryJson(compared));
  putChanges(data, compared);
  ReportArgs a;
  a.round = round;
  a.step = step;
  a.fromCommit = fromCommit;
  a.toCommit = toCommit;
  out.report = report(out.release, a, compared.documents, compared.changes,
                      compared.sections, compared.planningWrites, data);
  out.round = round;
  out.step = step;
  out.fromCommit = fromCommit;
  out.toCommit = toCommit;
  out.documents = std::move(compared.documents);
  out.changes = std::move(compared.changes);
  out.sections = std::move(compared.sections);
  out.planningWrites = std::move(compared.planningWrites);
  out.data = data;
  return out;
}

SpecRoundEnd baseToReleaseReport(
    const SpecModel& model,
    const std::vector<std::pair<std::string, SpecDocument>>& base,
    const std::vector<std::pair<std::string, SpecDocument>>& release,
    const std::string& product, const std::string& version,
    const std::optional<std::string>& kind,
    const std::optional<std::string>& baseVersion,
    const SpecSchemaResolver* schemas) {
  const SpecSchemaResolver fallback;
  const SpecSchemaResolver& resolver = schemas ? *schemas : fallback;
  const SpecDocumentSet baseSet = assemble(
      model, base, SpecRoundEndRefusalCode::FromDocuments, "of the base");
  const SpecDocumentSet releaseSet = assemble(
      model, release, SpecRoundEndRefusalCode::ToDocuments, "of the release");
  Compared compared =
      compareSets(model, resolver, baseSet, releaseSet,
                  kind != std::optional<std::string>("initial"), true);
  SpecRoundEnd out;
  out.release = {{"product", product}, {"version", version}, {"kind", kind}};
  JsonPtr data = rj::obj();
  rj::put(data, "kind", rj::str("base-to-release"));
  rj::put(data, "product", rj::str(product));
  rj::put(data, "version", rj::str(version));
  if (baseVersion)
    rj::put(data, "base", rj::str(*baseVersion));
  rj::put(data, "documents", rj::strs(compared.documents));
  rj::put(data, "summary", summaryJson(compared));
  putChanges(data, compared);
  ReportArgs a;
  a.kind = "base-to-release";
  a.base = baseVersion;
  out.report = report(out.release, a, compared.documents, compared.changes,
                      compared.sections, compared.planningWrites, data);
  out.round = "base-to-release";
  out.documents = std::move(compared.documents);
  out.changes = std::move(compared.changes);
  out.sections = std::move(compared.sections);
  out.planningWrites = std::move(compared.planningWrites);
  out.data = data;
  return out;
}

std::optional<std::string> specSectionChain(const SpecModel& model,
                                            const SpecDocument& document,
                                            const std::string& section) {
  SpecReflection refl(model);
  const SpecRoot* root = refl.rootForSegment(rj::split(section, '/').front());
  if (root == nullptr)
    return std::nullopt;
  Chunks chunks(viewOf(model, document, *root),
                SpecReflection::rootSegment(*root));
  return chunks.chain(section, specListItemSectionId(model, document, section));
}

} // namespace som
