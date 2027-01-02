/* spec_take_in — a take-in, an idiomatic-C++ port of the Dart
 * `spec_take_in.dart`. See the header for the contract. */
#include "spec_take_in.hpp"

#include <algorithm>
#include <map>
#include <set>

#include "spec_change_marks.hpp"
#include "spec_document_set.hpp"
#include "spec_paths.hpp"
#include "spec_reflection.hpp"
#include "spec_release_folder.hpp"
#include "spec_review_annotations.hpp"
#include "spec_review_merge_internal.hpp"

namespace som {

using namespace review_merge_detail;

const char* specTakeInRefusalCodeName(SpecTakeInRefusalCode code) {
  switch (code) {
  case SpecTakeInRefusalCode::NoBase:
    return "noBase";
  case SpecTakeInRefusalCode::PastPhase3:
    return "pastPhase3";
  case SpecTakeInRefusalCode::NotReleased:
    return "notReleased";
  case SpecTakeInRefusalCode::WrongDirection:
    return "wrongDirection";
  case SpecTakeInRefusalCode::BaseMismatch:
    return "baseMismatch";
  case SpecTakeInRefusalCode::PrmInvalid:
    return "prmInvalid";
  }
  return "prmInvalid";
}

SpecTakeInRefusal::SpecTakeInRefusal(SpecTakeInRefusalCode c, std::string m)
    : code(c), message(std::move(m)),
      what_(std::string(specTakeInRefusalCodeName(c)) + ": " + message) {}

std::string SpecTakeInRefusal::toJson() const {
  return "{\"code\":" + jsonEncodeStr(specTakeInRefusalCodeName(code)) +
         ",\"message\":" + jsonEncodeStr(message) + "}";
}

namespace {

std::string optJson(const std::optional<std::string>& v) {
  return v ? jsonEncodeStr(*v) : "null";
}

std::string strsJson(const std::vector<std::string>& v) {
  std::string out = "[";
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ",") + jsonEncodeStr(v[i]);
  return out + "]";
}

/* A value as Dart's string interpolation writes a nullable one. */
std::string dstr(const SpecOptStr& v) { return v ? *v : "null"; }

bool allDigits(const std::string& s) {
  return !s.empty() && std::all_of(s.begin(), s.end(),
                                   [](char c) { return c >= '0' && c <= '9'; });
}

/* The list path of the item at `item` (`<list>-<n>`). */
std::string listOfItem(const std::string& item) {
  const std::size_t dash = item.rfind('-');
  if (dash == std::string::npos || !allDigits(item.substr(dash + 1)))
    return item;
  return item.substr(0, dash);
}

bool endsWithItemNumber(const std::string& s) { return listOfItem(s) != s; }

/* Whether `a` and `b` meet: one is the other, or lies under it — a list's
 * items (`<list>-<n>`) under the list. */
bool meets(const std::string& a, const std::string& b) {
  auto underOf = [](const std::string& x, const std::string& y) {
    if (x == y || x.compare(0, y.size() + 1, y + "/") == 0)
      return true;
    if (x.size() <= y.size() + 1 || x.compare(0, y.size(), y) != 0 ||
        x[y.size()] != '-')
      return false;
    std::size_t i = y.size() + 1, j = i;
    while (j < x.size() && x[j] >= '0' && x[j] <= '9')
      j++;
    return j > i && (j == x.size() || x[j] == '/');
  };
  return underOf(a, b) || underOf(b, a);
}

/* `(major, minor)` of a release version, or nullopt. */
std::optional<std::pair<long long, long long>> majorMinor(const SpecOptStr& v) {
  if (!v)
    return std::nullopt;
  const std::size_t d1 = v->find('.');
  if (d1 == std::string::npos)
    return std::nullopt;
  const std::size_t d2 = v->find('.', d1 + 1);
  if (d2 == std::string::npos)
    return std::nullopt;
  const std::string a = v->substr(0, d1), b = v->substr(d1 + 1, d2 - d1 - 1);
  if (!allDigits(a) || !allDigits(b))
    return std::nullopt;
  return std::make_pair(std::stoll(a), std::stoll(b));
}

/* The release a `PRM` records, or a SpecTakeInRefusal naming `what`. */
SpecReleasePart releaseOfPrm(const SpecModel& model, const SpecDocument& prm,
                             const std::string& what) {
  std::optional<SpecRelease> r;
  try {
    r = specReleaseOfPrm(model, prm);
  } catch (const SpecDocumentSetError&) {
    r.reset();
  }
  if (!r)
    throw SpecTakeInRefusal(SpecTakeInRefusalCode::PrmInvalid,
                            what + " holds no release (PRM)");
  return r->release;
}

/* The path of the `PRM`'s release part list `member`. */
std::string releaseList(const SpecModel& model, const std::string& member) {
  const SpecReflection refl(model);
  const SpecRoot* root = nullptr;
  for (const SpecRoot& r : model.roots) {
    if (r.sectionId == SpecRelease::kPrmRootSectionId) {
      root = &r;
      break;
    }
  }
  if (root == nullptr)
    throw std::invalid_argument("the model has no release document (PRM)");
  const SpecClass* cls = refl.classNamed(root->type);
  const SpecField* release = cls ? cls->fieldNamed("release") : nullptr;
  const SpecClass* relClass = refl.classNamed(release ? release->type : "");
  const SpecField* list = relClass ? relClass->fieldNamed(member) : nullptr;
  return SpecReflection::rootSegment(*root) + "/" +
         (release ? SpecReflection::fieldSegment(*release) : "release") + "/" +
         (list ? SpecReflection::fieldSegment(*list) : member);
}

/* The form segment of an entry of the release part's list `member`. */
std::string releaseEntryForm(const SpecModel& model,
                             const std::string& member) {
  const SpecReflection refl(model);
  const SpecRoot* root = nullptr;
  for (const SpecRoot& r : model.roots) {
    if (r.sectionId == SpecRelease::kPrmRootSectionId) {
      root = &r;
      break;
    }
  }
  const SpecClass* cls = refl.classNamed(root ? root->type : "");
  const SpecField* release = cls ? cls->fieldNamed("release") : nullptr;
  const SpecClass* relClass = refl.classNamed(release ? release->type : "");
  const SpecField* list = relClass ? relClass->fieldNamed(member) : nullptr;
  const SpecClass* entry = refl.classNamed(list ? list->elementType : "");
  const SpecField* form = classField(entry, "content", kSpecFieldKindForm);
  return form == nullptr ? "content" : SpecReflection::fieldSegment(*form);
}

} // namespace

namespace review_merge_detail {

std::string addReleaseEntry(
    const SpecModel& model, SpecDocument& prm, const std::string& member,
    const std::string& headline,
    const std::vector<std::pair<std::string, std::optional<std::string>>>&
        values) {
  const std::string listPath = releaseList(model, member);
  const auto res = SpecReflection(model).resolve(listPath);
  const std::string pattern =
      res && res->field != nullptr ? res->field->sectionIdPattern : "";
  std::string stem;
  if (pattern.empty()) {
    stem = splitOn(listPath, "/").back();
    if (stem.size() >= 4 && stem.compare(stem.size() - 4, 4, "-LST") == 0)
      stem = stem.substr(0, stem.size() - 4);
  } else {
    std::size_t e = pattern.size();
    while (e > 0 && pattern[e - 1] == 'x')
      e--;
    if (e < pattern.size() && e > 0 && pattern[e - 1] == '-')
      e--;
    stem = e < pattern.size() ? pattern.substr(0, e) : pattern;
  }
  long long next = 1;
  const std::vector<std::string> items = prm.listItems(listPath);
  for (const std::string& item : items) {
    const std::string* id = prm.itemSectionIdOpt(item);
    if (id == nullptr || id->size() <= stem.size() + 1 ||
        id->compare(0, stem.size() + 1, stem + "-") != 0)
      continue;
    const std::string n = id->substr(stem.size() + 1);
    if (allDigits(n) && std::stoll(n) >= next)
      next = std::stoll(n) + 1;
  }
  const long long count = static_cast<long long>(items.size()) + 1;
  if (count > next)
    next = count;
  const std::string item =
      prm.addListItemWithSectionId(listPath, stem + "-" + std::to_string(next));
  prm.setHeadline(item, headline);
  const std::string form = item + "/" + releaseEntryForm(model, member);
  for (const auto& [key, value] : values) {
    if (value)
      prm.setFormField(form, key, *value);
  }
  return item;
}

} // namespace review_merge_detail

std::string SpecTakeInMark::toJson() const {
  return "{\"document\":" + jsonEncodeStr(document) +
         ",\"path\":" + jsonEncodeStr(path) + ",\"field\":" + optJson(field) +
         ",\"kind\":" + jsonEncodeStr(kind) + ",\"items\":" + strsJson(items) +
         "}";
}

std::string SpecTakeInOverlap::toJson() const {
  return "{\"path\":" + jsonEncodeStr(path) +
         ",\"root\":" + jsonEncodeStr(root) +
         ",\"overlap\":" + jsonEncodeStr(overlap) +
         ",\"section\":" + jsonEncodeStr(section) + "}";
}

std::size_t SpecTakeInResult::conflictCount() const {
  std::size_t n = 0;
  for (const auto& m : merges)
    n += m.second.conflicts.size();
  return n;
}

const SpecDocument* SpecTakeInResult::document(const std::string& name) const {
  for (const auto& d : documents) {
    if (d.first == name)
      return &d.second;
  }
  return nullptr;
}

std::string SpecTakeInResult::toJson() const {
  std::string merged = "{";
  for (std::size_t i = 0; i < merges.size(); i++)
    merged += (i == 0 ? "" : ",") + jsonEncodeStr(merges[i].first) + ":" +
              merges[i].second.toJson();
  merged += "}";
  std::string marksJson = "[";
  for (std::size_t i = 0; i < marks.size(); i++)
    marksJson += (i == 0 ? "" : ",") + marks[i].toJson();
  marksJson += "]";
  std::string paths = "[";
  for (std::size_t i = 0; i < changedPaths.size(); i++)
    paths += std::string(i == 0 ? "" : ",") +
             "{\"document\":" + jsonEncodeStr(changedPaths[i].first) +
             ",\"path\":" + jsonEncodeStr(changedPaths[i].second) + "}";
  paths += "]";
  std::string over = "[";
  for (std::size_t i = 0; i < overlaps.size(); i++)
    over += (i == 0 ? "" : ",") + overlaps[i].toJson();
  over += "]";
  return "{\"version\":" + jsonEncodeStr(version) +
         ",\"alreadyTakenIn\":" + (alreadyTakenIn ? "true" : "false") +
         ",\"changed\":" + strsJson(changed) + ",\"merges\":" + merged +
         ",\"marks\":" + marksJson +
         ",\"conflicts\":" + std::to_string(conflictCount()) +
         ",\"checks\":" + (checks ? *checks : std::string("null")) +
         ",\"overlap\":{\"impactChecked\":" +
         (impactChecked ? "true" : "false") + ",\"changedPaths\":" + paths +
         ",\"overlaps\":" + over + "}}";
}

bool takeInFlowsForward(const SpecReleasePart& from,
                        const SpecReleasePart& into) {
  const auto f = majorMinor(from.version), i = majorMinor(into.version);
  if (!f || !i)
    return false;
  if (compareReleaseVersions(*from.version, *into.version) >= 0)
    return false;
  const std::string kind = into.kind.value_or("");
  const std::string fk = from.kind.value_or("");
  if (kind == "minor")
    return f->first == i->first && (fk == "patch" || fk == "emergency");
  if (kind == "patch")
    return *f == *i && fk == "emergency";
  if (kind == "major")
    return f->first < i->first;
  return false;
}

SpecTakeInResult takeIn(const SpecModel& model, const SpecTakeInSide& release,
                        const SpecTakeInSide& from, const SpecTakeInSide& base,
                        const SpecTakeInOptions& options) {
  const SpecReleasePart rel = releaseOfPrm(model, release.prm, "the release");
  const SpecReleasePart frm =
      releaseOfPrm(model, from.prm, "the release taken in");
  const SpecReleasePart bas = releaseOfPrm(model, base.prm, "the base");
  const std::string version = frm.version.value_or("");

  if (rel.kind == std::string("initial"))
    throw SpecTakeInRefusal(
        SpecTakeInRefusalCode::NoBase,
        "the initial development has no base release to take in against");
  if (options.phase && *options.phase > 3)
    throw SpecTakeInRefusal(SpecTakeInRefusalCode::PastPhase3,
                            "the release is in Phase " +
                                std::to_string(*options.phase) +
                                ", past Phase 3: replay " + version +
                                " with tomspecs :spec-replay instead");
  if (frm.status != std::string("released"))
    throw SpecTakeInRefusal(SpecTakeInRefusalCode::NotReleased,
                            version + " is " +
                                frm.status.value_or("without a status") +
                                ", not released");
  if (!takeInFlowsForward(frm, rel))
    throw SpecTakeInRefusal(
        SpecTakeInRefusalCode::WrongDirection,
        "results flow forward only: " + dstr(frm.kind) + " " + version +
            " does not flow into the " + dstr(rel.kind) + " " +
            dstr(rel.version) +
            " (a patch or emergency into the minor of its major, the "
            "production line into the major)");
  std::map<std::string, SpecReleasePart> byVersion;
  std::vector<SpecReleasePart> parts;
  for (const SpecDocument& d : options.others)
    parts.push_back(releaseOfPrm(model, d, "a release"));
  parts.push_back(bas);
  parts.push_back(frm);
  parts.push_back(rel);
  for (const SpecReleasePart& p : parts) {
    if (p.version)
      byVersion[*p.version] = p;
  }
  auto inChain = [&](const SpecReleasePart& p) {
    std::set<std::string> seen;
    SpecOptStr b = p.base;
    while (b && !b->empty() && seen.insert(*b).second) {
      if (b == bas.version)
        return true;
      const auto it = byVersion.find(*b);
      b = it == byVersion.end() ? SpecOptStr() : it->second.base;
    }
    return false;
  };
  if (!inChain(rel) || !inChain(frm))
    throw SpecTakeInRefusal(
        SpecTakeInRefusalCode::BaseMismatch,
        "the base " + dstr(bas.version) + " is not in the base chain of " +
            (!inChain(rel) ? "the release " + dstr(rel.version) : version));
  for (const SpecTakenInRelease& t : rel.takenIn) {
    if (t.version == version) {
      SpecTakeInResult r;
      r.version = version;
      r.alreadyTakenIn = true;
      return r;
    }
  }

  const SpecReflection refl(model);
  auto rootOfDoc = [&](const SpecDocument& d) {
    for (const SpecRoot& r : model.roots) {
      if (d.hasValuesUnder(SpecReflection::rootSegment(r)))
        return r.type;
    }
    return model.roots.front().type;
  };
  using ByRoot =
      std::map<std::string, std::pair<std::string, const SpecDocument*>>;
  auto byRoot =
      [&](const std::vector<std::pair<std::string, SpecDocument>>& m) {
        ByRoot out;
        for (const auto& [name, doc] : m)
          out[rootOfDoc(doc)] = {name, &doc};
        return out;
      };
  const ByRoot rb = byRoot(release.documents), fb = byRoot(from.documents),
               bb = byRoot(base.documents);
  auto qualify = [&version](const std::string& item) {
    return item.find(':') != std::string::npos ? item : version + ":" + item;
  };

  SpecTakeInResult result;
  result.version = version;
  result.documents = release.documents;
  std::vector<SpecTakeInMark>& marks = result.marks;
  auto& paths = result.changedPaths;
  std::set<std::string> roots;
  for (const auto& kv : rb)
    roots.insert(kv.first);
  for (const auto& kv : fb)
    roots.insert(kv.first);
  const SpecDocument empty;
  for (const std::string& root : roots) {
    const auto inRelease = rb.find(root), inFrom = fb.find(root),
               inBase = bb.find(root);
    const std::string name =
        inRelease != rb.end() ? inRelease->second.first : inFrom->second.first;
    const SpecDocument& ours =
        inRelease != rb.end() ? *inRelease->second.second : empty;
    const SpecDocument& theirs =
        inFrom != fb.end() ? *inFrom->second.second : empty;
    SpecThreeWayOptions o;
    o.model = &model;
    o.oursLabel = "release";
    o.theirsLabel = "take_in";
    o.view = [](const std::string& t) { return releaseCleanText(t); };
    o.conflictKeepsOurs = true;
    o.mergeChangeIds = false;
    SpecThreeWayResult r = mergeThreeWay(
        inBase != bb.end() ? *inBase->second.second : empty, ours, theirs, o);
    SpecDocument& merged = r.merged;
    const CanonicalPaths theirCanon(theirs, refl);
    const std::map<std::string, std::string> theirIds =
        uniqueItemIds(theirs, refl);
    const CanonicalPaths oursCanon(ours, refl);
    const std::map<std::string, std::string> oursIds =
        uniqueItemIds(ours, refl);
    auto mergedCanon = std::make_unique<CanonicalPaths>(merged, refl);

    /* The path in a document of the node at merged `path`. */
    auto pathIn =
        [&](const std::string& path, const CanonicalPaths& canon,
            const std::map<std::string, std::string>& ids) -> SpecOptStr {
      const std::string c = mergedCanon->of(path);
      const SpecOptStr direct = canon.pathOf(c);
      if (direct)
        return direct;
      const std::size_t hash = c.find('#');
      if (hash == std::string::npos)
        return std::nullopt;
      std::size_t end = hash + 1;
      while (end < c.size() && c[end] != '/' && c[end] != '#')
        end++;
      if (end == hash + 1 || (end < c.size() && c[end] == '#'))
        return std::nullopt;
      const auto at = ids.find(c.substr(hash + 1, end - hash - 1));
      if (at == ids.end())
        return std::nullopt;
      const SpecOptStr item = canon.pathOf(at->second);
      if (!item)
        return std::nullopt;
      return *item + c.substr(end);
    };

    /* The qualified items of the section at their `section` path, or its
     * nearest ancestor naming any. */
    auto itemsAt = [&](const SpecOptStr& section) {
      std::vector<std::string> out;
      if (!section)
        return out;
      std::string s = *section;
      while (!s.empty()) {
        const auto ids = theirs.changes(s);
        if (ids && !ids->empty()) {
          for (const std::string& x : *ids)
            out.push_back(qualify(x));
          return out;
        }
        // An item's parent is its list (`<list>-<n>`), a list's or a
        // section's the section above.
        const std::string parent =
            endsWithItemNumber(s) ? listOfItem(s) : specParentPath(s);
        if (parent == s)
          break;
        s = parent;
      }
      return out;
    };

    auto writer = [&](const std::vector<std::string>& items)
        -> std::optional<SpecChangeWriter> {
      if (items.empty())
        return std::nullopt;
      SpecChangeContext c;
      c.changeItems = items;
      c.author = options.author;
      c.at = options.at;
      return SpecChangeWriter(merged, c, &model, options.schemas);
    };

    // Items added from theirs: their heading change ids qualified.
    for (const SpecThreeWayChange& a : r.report.added) {
      if (a.from != "theirs")
        continue;
      for (const std::string& p : merged.changesPaths()) {
        if (under(p, a.path)) {
          std::vector<std::string> q;
          for (const std::string& x :
               merged.changes(p).value_or(std::vector<std::string>()))
            q.push_back(qualify(x));
          merged.setChanges(p, q);
        }
      }
      const std::vector<std::string> items =
          itemsAt(pathIn(a.path, theirCanon, theirIds));
      if (auto w = writer(items))
        w->recordChange(a.path);
      marks.push_back({name, a.path, std::nullopt, "added", items});
      paths.emplace_back(name, a.path);
    }
    // Items removed or moved by theirs: recorded on the list or the item.
    for (const SpecThreeWayChange& x : r.report.removed) {
      if (x.from != "theirs")
        continue;
      const std::string list = listOfItem(x.path);
      const std::vector<std::string> items =
          itemsAt(pathIn(list, theirCanon, theirIds).value_or(list));
      const std::string at =
          pathIn(list, *mergedCanon, uniqueItemIds(merged, refl))
              .value_or(list);
      if (auto w = writer(items))
        w->recordChange(at);
      marks.push_back({name, x.path, std::nullopt, "removed", items});
      paths.emplace_back(name, x.path);
    }
    for (const SpecThreeWayChange& x : r.report.moved) {
      if (x.from != "theirs")
        continue;
      const std::vector<std::string> items =
          itemsAt(pathIn(x.path, theirCanon, theirIds));
      if (auto w = writer(items))
        w->recordChange(x.path);
      marks.push_back({name, x.path, std::nullopt, "moved", items});
      paths.emplace_back(name, x.path);
    }
    mergedCanon = std::make_unique<CanonicalPaths>(merged, refl);
    // Values taken from theirs: written as marks against the release's.
    std::vector<std::string> added;
    for (const SpecThreeWayChange& a : r.report.added) {
      if (a.from == "theirs")
        added.push_back(a.path);
    }
    for (const SpecThreeWayChange& v : r.report.merged) {
      if (v.from != "theirs")
        continue;
      bool inAdded = false;
      for (const std::string& a : added)
        inAdded = inAdded || under(v.path, a);
      if (inAdded)
        continue;
      const SpecOptStr field = v.field == std::string("headline")
                                   ? SpecOptStr(kSpecHeadlineField)
                                   : v.field;
      const std::string section = SpecChangeWriter::sectionOf(v.path, field);
      const std::vector<std::string> items =
          itemsAt(pathIn(section, theirCanon, theirIds));
      marks.push_back({name, v.path, v.field, v.kind, items});
      paths.emplace_back(name, v.path);
      std::optional<SpecChangeWriter> w = writer(items);
      if (!w)
        continue;
      if (field == std::string("codeSpec") || field == std::string("units") ||
          field == std::string("changes")) {
        w->recordChange(section);
        continue;
      }
      const bool textual = field == std::string(kSpecHeadlineField) ||
                           isText(refl, v.path, field);
      if (!textual) {
        w->recordChange(section);
        continue;
      }
      auto read = [&](const SpecDocument& d, const SpecOptStr& p) {
        if (!p)
          return std::string();
        if (field == std::string(kSpecHeadlineField))
          return d.headline(*p);
        if (!field)
          return d.content(*p);
        return d.formField(*p, *field);
      };
      const std::string taken = read(merged, v.path);
      const std::string earlier =
          read(ours, pathIn(v.path, oursCanon, oursIds));
      // Back to the release's value, then their value written over it.
      if (field == std::string(kSpecHeadlineField))
        merged.setHeadline(v.path, earlier);
      else if (!field)
        merged.setContent(v.path, earlier);
      else
        merged.setFormField(v.path, *field, earlier);
      w->setValue(v.path, field, taken);
    }
    result.merges.emplace_back(name, r.report);
    if (documentJsonToCanonicalJson(merged.toJson()) !=
        documentJsonToCanonicalJson(ours.toJson())) {
      bool replaced = false;
      for (auto& d : result.documents) {
        if (d.first == name) {
          d.second = merged;
          replaced = true;
        }
      }
      if (!replaced)
        result.documents.emplace_back(name, merged);
      result.changed.push_back(name);
    }
  }

  // The take-in recorded in the PRM.
  SpecDocument prm;
  prm.loadJson(release.prm.toJson());
  std::string kindName = frm.kind.value_or("release");
  if (!kindName.empty())
    kindName[0] = static_cast<char>(std::toupper(kindName[0]));
  std::vector<std::string> itemsOf;
  for (const SpecTakeInMark& m : marks) {
    for (const std::string& i : m.items) {
      if (!contains(itemsOf, i))
        itemsOf.push_back(i);
    }
  }
  addReleaseEntry(
      model, prm, "takenIn", kindName + " " + version + " taken in",
      {{"version", version},
       {"date", options.date},
       {"changeItems",
        itemsOf.empty() ? SpecOptStr() : SpecOptStr(joinOn(itemsOf, ", "))},
       {"how", std::string("tomspecs :spec-take-in")}});

  // The document-set checks over the merged set.
  try {
    std::vector<SpecNamedDocument> set = result.documents;
    set.emplace_back("prm.tomspecs.yaml", prm);
    result.checks = syncReport(SpecDocumentSet(model, set)).toJson();
  } catch (const SpecDocumentSetError& e) {
    throw SpecTakeInRefusal(SpecTakeInRefusalCode::PrmInvalid,
                            std::string("the merged documents do not form a "
                                        "set: ") +
                                e.what());
  }
  result.prm = std::move(prm);

  // The overlap with the impact set.
  const JsonRef& impact = options.impact;
  if (impact != nullptr && impact->type == JsonType::Object) {
    for (const char* key : {"written", "reliedOn"}) {
      const JsonRef rows = jsonGet(impact, key);
      for (std::size_t i = 0; i < jsonArrayLen(rows); i++) {
        const JsonRef row = jsonArrayAt(rows, i);
        const std::string* section = jsonAsStr(jsonGet(row, "path"));
        if (section == nullptr)
          continue;
        for (const auto& [doc, p] : paths) {
          (void)doc;
          if (meets(p, *section))
            result.overlaps.push_back(
                {p, splitOn(p, "/").front(), key, *section});
        }
      }
    }
  }
  result.impactChecked = impact != nullptr && impact->type != JsonType::Null;
  return result;
}

} // namespace som
