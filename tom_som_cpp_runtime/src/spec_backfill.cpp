/* spec_backfill — backfill (see the header). */
#include "spec_backfill.hpp"

#include <algorithm>
#include <cerrno>
#include <cstdlib>
#include <ctime>
#include <map>
#include <unordered_map>
#include <unordered_set>

#include "som_json.hpp"
#include "spec_change_marks.hpp"
#include "spec_derive_fields.hpp"
#include "spec_document_set_internal.hpp"
#include "spec_links_validator.hpp"
#include "spec_list_order_internal.hpp"
#include "spec_place.hpp"
#include "spec_reflection.hpp"
#include "spec_review_annotations.hpp"

namespace som {

using namespace setdetail;

const char* specBackfillErrorCodeName(SpecBackfillErrorCode code) {
  return code == SpecBackfillErrorCode::NoBlueprint ? "noBlueprint"
                                                    : "setHasMarks";
}

const char* specBackfillChangeKindName(SpecBackfillChangeKind kind) {
  switch (kind) {
  case SpecBackfillChangeKind::Value:
    return "value";
  case SpecBackfillChangeKind::ElementAdded:
    return "elementAdded";
  case SpecBackfillChangeKind::ElementRemoved:
    return "elementRemoved";
  case SpecBackfillChangeKind::Revision:
    return "revision";
  case SpecBackfillChangeKind::Derived:
    return "derived";
  }
  return "";
}

SpecBackfillError::SpecBackfillError(SpecBackfillErrorCode code_,
                                     std::vector<SpecSyncPlace> places_,
                                     std::string message_)
    : code(code_), places(std::move(places_)), message(std::move(message_)) {
  what_ = std::string("SpecBackfillError(") + specBackfillErrorCodeName(code) +
          "): " + message;
}

std::string SpecBackfillError::toJson() const {
  std::string b = std::string("{\"code\":") +
                  jsonEncodeStr(specBackfillErrorCodeName(code)) +
                  ",\"places\":[";
  for (std::size_t i = 0; i < places.size(); i++) {
    if (i > 0)
      b += ",";
    b += places[i].toJson();
  }
  return b + "]}";
}

std::string SpecBackfillChange::toJson() const {
  std::string b = "{\"pair\":" + jsonEncodeStr(pair) + ",\"kind\":" +
                  jsonEncodeStr(specBackfillChangeKindName(kind)) +
                  ",\"path\":" + jsonEncodeStr(path) +
                  ",\"old\":" + jsonEncodeStr(oldValue) +
                  ",\"new\":" + jsonEncodeStr(newValue);
  if (!field.empty())
    b += ",\"field\":" + jsonEncodeStr(field);
  return b + "}";
}

std::string SpecBackfillLeft::reasonName() const {
  switch (reason) {
  case SpecBackfillLeftReason::HeldHere:
    return "heldHere";
  case SpecBackfillLeftReason::MayBeAdded:
    return "mayBeAdded";
  case SpecBackfillLeftReason::Resolution:
    break;
  }
  return specSyncResolutionName(finding.resolution);
}

std::string SpecBackfillLeft::toJson() const {
  return "{\"finding\":" + finding.toJson() +
         ",\"reason\":" + jsonEncodeStr(reasonName()) + "}";
}

std::string SpecBackfillResult::toJson() const {
  std::string b = "{\"changes\":[";
  for (std::size_t i = 0; i < changes.size(); i++) {
    if (i > 0)
      b += ",";
    b += changes[i].toJson();
  }
  b += "],\"left\":[";
  for (std::size_t i = 0; i < left.size(); i++) {
    if (i > 0)
      b += ",";
    b += left[i].toJson();
  }
  b += "],\"blueprint\":" + specDocumentStoresJson(blueprint) + "}";
  return b;
}

std::string specBackfillBump(const std::string& v) {
  auto digit = [](char c) { return c >= '0' && c <= '9'; };
  std::size_t end = v.size();
  while (end > 0 && !digit(v[end - 1]))
    end--;
  if (end == 0)
    return v.empty() ? "1" : v + ".1";
  std::size_t start = end;
  while (start > 0 && digit(v[start - 1]))
    start--;
  const std::string digits = v.substr(start, end - start);
  if (digits.size() > 20)
    return v + ".1";
  errno = 0;
  char* stop = nullptr;
  const unsigned long long n = std::strtoull(digits.c_str(), &stop, 10);
  if (errno != 0)
    return v + ".1";
  return v.substr(0, start) + std::to_string(n + 1) + v.substr(end);
}

namespace {

/* Today's date (UTC) as `YYYY-MM-DD`. */
std::string today() {
  const std::time_t now = std::time(nullptr);
  std::tm tm{};
  gmtime_r(&now, &tm);
  char buf[16];
  std::strftime(buf, sizeof buf, "%Y-%m-%d", &tm);
  return buf;
}

std::string backfillRel(const std::string& key) {
  const std::string body = key.substr(2);
  const std::size_t h = body.find('#');
  return h == std::string::npos ? body : body.substr(0, h);
}

/* The id between the last `[` and the closing `]` of `key`. */
std::string bracketId(const std::string& key) {
  const std::size_t b = key.rfind('[');
  const std::size_t from = b == std::string::npos ? 0 : b + 1;
  return key.size() > from ? key.substr(from, key.size() - 1 - from)
                           : std::string();
}

/* The ids to add to one reference field. */
struct BackfillIds {
  std::string pair;
  std::vector<std::string> add;
};

/* The mapping whose `from` is `path` (when `inclusive`) or holds it, the
 * longest; null when none. */
const std::pair<std::string, std::string>*
bestMapping(const std::vector<std::pair<std::string, std::string>>& mapped,
            const std::string& path, bool inclusive) {
  const std::pair<std::string, std::string>* best = nullptr;
  for (const auto& m : mapped) {
    const bool hit = (inclusive && path == m.first) ||
                     (path.size() > m.first.size() &&
                      startsWith(path, m.first) && path[m.first.size()] == '/');
    if (hit && (best == nullptr || m.first.size() >= best->first.size()))
      best = &m;
  }
  return best;
}

class Backfiller {
public:
  Backfiller(const SpecDocumentSet& set, SpecDocument& doc, std::string name)
      : set_(set), refl_(set.model()), doc_(doc), name_(std::move(name)) {}

  std::vector<SpecBackfillChange> changes;

  /* The link rows: a converse the Phase 3 row says at least as much as goes,
   * a row held only at the other end comes in with every value the Phase 3
   * row holds, and a row held at both ends takes the Phase 3 type and text. A
   * row at neither end, or one saying more here, is the agent's and never
   * reaches this. */
  void applyLinkRows(const std::vector<const SpecSetFound*>& found) {
    for (const SpecSetFound* o : found) {
      const SpecSyncFinding& f = o->finding;
      if (f.code != SpecSyncCode::SharedLinkRowConverse &&
          f.code != SpecSyncCode::SharedLinkRowOnlyInBlueprint) {
        continue;
      }
      if (!doc_.removeListItem(f.blueprint.path))
        continue;
      pairs_.insert(f.pair);
      SpecBackfillChange ch;
      ch.pair = f.pair;
      ch.kind = SpecBackfillChangeKind::ElementRemoved;
      ch.path = f.blueprint.path;
      ch.oldValue = f.blueprint.valueOr();
      changes.push_back(std::move(ch));
    }
    for (const SpecSetFound* o : found) {
      const SpecSyncFinding& f = o->finding;
      if (f.code != SpecSyncCode::SharedLinkRowDiffers)
        continue;
      write(f.pair, f.blueprint.path, f.blueprint.field, f.detail.valueOr());
    }
    for (const SpecSetFound* o : found) {
      const SpecSyncFinding& f = o->finding;
      if (f.code != SpecSyncCode::SharedLinkRowMissing)
        continue;
      const SpecDocument* source =
          f.detail.document ? set_.get(*f.detail.document) : nullptr;
      if (source == nullptr)
        continue;
      const std::string row = f.detail.path;
      const std::string item = doc_.addListItem(f.blueprint.path);
      pairs_.insert(f.pair);
      SpecBackfillChange ch;
      ch.pair = f.pair;
      ch.kind = SpecBackfillChangeKind::ElementAdded;
      ch.path = item;
      ch.newValue = f.detail.valueOr();
      changes.push_back(std::move(ch));
      auto under = [&](const std::string& p) {
        return p == row || startsWith(p, row + "/");
      };
      for (const std::string& p : source->formPaths()) {
        if (!under(p))
          continue;
        for (const std::string& field : source->formFieldNames(p)) {
          const std::string v = source->formField(p, field);
          if (!v.empty())
            doc_.setFormField(item + p.substr(row.size()), field, v);
        }
      }
      for (const std::string& p : source->contentPaths()) {
        if (!under(p))
          continue;
        const std::string v = source->content(p);
        if (!v.empty())
          doc_.setContent(item + p.substr(row.size()), v);
      }
      for (const std::string& p : source->headlinePaths()) {
        if (!under(p))
          continue;
        const std::string v = source->headline(p);
        if (!v.empty())
          doc_.setHeadline(item + p.substr(row.size()), v);
      }
    }
  }

  void apply(const std::vector<const SpecSetFound*>& found) {
    applyLinkRows(found);

    // Content only the Blueprint holds is the agent's (resolution agent):
    // nothing tells whether the Phase 3 document removed it or the Blueprint
    // gained it later, so no run removes or clears it.

    // 1. Values, and the ids of reference fields.
    std::unordered_map<std::string, BackfillIds> ids;
    std::vector<std::string> idKeys;
    for (const SpecSetFound* o : found) {
      const SpecSyncFinding& f = o->finding;
      if (startsWith(o->key, "i:"))
        continue;
      const std::string field = f.blueprint.field;
      switch (f.code) {
      case SpecSyncCode::SharedValueDiffers:
      case SpecSyncCode::SharedValueDiffersInWhitespace:
      case SpecSyncCode::SharedValueDiffersInNotation:
      case SpecSyncCode::SharedValueMissing: {
        const SpecSetValue* v = o->d != nullptr ? o->d->value(o->key) : nullptr;
        write(f.pair, f.blueprint.path, field, v != nullptr ? v->value : "");
        break;
      }
      case SpecSyncCode::SharedElementMissing: {
        const std::string key = f.blueprint.path + "#" + field;
        if (ids.count(key) == 0) {
          idKeys.push_back(key);
          ids[key].pair = f.pair;
        }
        BackfillIds& e = ids[key];
        const std::string x = f.detail.valueOr();
        if (!contains(e.add, x))
          e.add.push_back(x);
        break;
      }
      default:
        break;
      }
    }
    for (const std::string& key : idKeys) {
      const BackfillIds& e = ids[key];
      const std::size_t hash = key.rfind('#');
      const std::string p = key.substr(0, hash);
      const std::string field = key.substr(hash + 1);
      std::vector<std::string> now;
      for (const std::string& s :
           splitOn(specSetGetValue(doc_, p, field), ',')) {
        const std::string t = trimmed(s);
        if (!t.empty())
          now.push_back(t);
      }
      for (const std::string& x : e.add) {
        if (!contains(now, x))
          now.push_back(x);
      }
      write(e.pair, p, field, join(now, ", "));
    }

    // 2. Elements only in the Phase 3 document come in, each with every value
    // the pair shares beneath it, then take their place.
    struct Addition {
      std::string list;
      std::string id;
      std::vector<std::string> order;
    };
    std::vector<Addition> additions;
    for (const SpecSetFound* o : found) {
      if (o->finding.code != SpecSyncCode::SharedElementMissing ||
          !startsWith(o->key, "i:") || o->d == nullptr) {
        continue;
      }
      const SpecSetSide& d = *o->d;
      const std::string rel = o->key.substr(2);
      const std::string id = bracketId(rel);
      const std::string lst = o->finding.blueprint.path;
      const std::string* di = d.item(rel);
      const std::string detailItem = di != nullptr ? *di : std::string();
      const std::string item = specSetAddItem(doc_, lst, id);
      pairs_.insert(o->finding.pair);
      SpecBackfillChange ch;
      ch.pair = o->finding.pair;
      ch.kind = SpecBackfillChangeKind::ElementAdded;
      ch.path = item;
      ch.newValue = id;
      changes.push_back(std::move(ch));
      // Nested elements first (shortest key first), then the values.
      std::vector<std::pair<std::string, std::string>> mapped = {
          {detailItem, item}};
      const std::string relPrefix = rel + "/";
      std::vector<std::string> nested;
      for (const std::string& k : d.itemKeys) {
        if (startsWith(k, relPrefix))
          nested.push_back(k);
      }
      std::stable_sort(nested.begin(), nested.end(),
                       [](const std::string& a, const std::string& b) {
                         return a.size() < b.size();
                       });
      for (const std::string& k : nested) {
        const std::string dPath = *d.item(k);
        const auto* parent = bestMapping(mapped, dPath, false);
        if (parent == nullptr)
          continue;
        const std::string parentFrom = parent->first;
        const std::string parentTo = parent->second;
        const std::string seg = dPath.substr(parentFrom.size() + 1);
        const std::string newItem = specSetAddItem(
            doc_, parentTo + "/" + listOfItem(seg), bracketId(k));
        mapped.emplace_back(dPath, newItem);
      }
      for (const auto& kv : d.values) {
        const std::string r = backfillRel(kv.first);
        if (r != rel && !startsWith(r, relPrefix))
          continue;
        const SpecSetValue& v = kv.second;
        const auto* m = bestMapping(mapped, v.path, true);
        if (m == nullptr || v.value.empty())
          continue;
        specSetSetValue(doc_, m->second + v.path.substr(m->first.size()),
                        v.field, v.value);
      }
      // The detail list's order, by id.
      std::vector<std::string> order;
      if (o->finding.detail.document) {
        if (const SpecDocument* detailDoc =
                set_.get(*o->finding.detail.document)) {
          for (const std::string& it :
               detailDoc->listItems(listOfItem(detailItem))) {
            order.push_back(specSetEffectiveItemId(refl_, *detailDoc, it));
          }
        }
      }
      additions.push_back({lst, id, std::move(order)});
    }
    // Each list takes its new elements in one reorder: an element goes after
    // its nearest preceding neighbour (in the Phase 3 order) the Blueprint
    // holds, or first.
    std::unordered_map<std::string, std::vector<const Addition*>> byList;
    std::vector<std::string> listOrder;
    for (const Addition& a : additions) {
      if (byList.count(a.list) == 0)
        listOrder.push_back(a.list);
      byList[a.list].push_back(&a);
    }
    std::map<std::string, std::vector<std::string>> orders;
    for (const std::string& lst : listOrder) {
      const std::vector<const Addition*>& entries = byList[lst];
      std::unordered_set<std::string> newIds;
      for (const Addition* a : entries)
        newIds.insert(a->id);
      const std::vector<std::string> items = doc_.listItems(lst);
      std::vector<std::string> orderNow;
      for (const std::string& i : items) {
        if (newIds.count(idOf(i)) == 0)
          orderNow.push_back(i);
      }
      for (const Addition* a : entries) {
        std::string item;
        for (const std::string& i : items) {
          if (idOf(i) == a->id) {
            item = i;
            break;
          }
        }
        std::size_t beforeLen = 0;
        auto pos = std::find(a->order.begin(), a->order.end(), a->id);
        if (pos != a->order.end()) {
          beforeLen = static_cast<std::size_t>(pos - a->order.begin());
        } else if (!a->order.empty()) {
          beforeLen = a->order.size() - 1;
        }
        std::size_t at = 0;
        for (std::size_t bi = beforeLen; bi > 0; bi--) {
          const std::string& b = a->order[bi - 1];
          bool found = false;
          for (std::size_t k = 0; k < orderNow.size(); k++) {
            if (idOf(orderNow[k]) == b) {
              at = k + 1;
              found = true;
              break;
            }
          }
          if (found)
            break;
        }
        orderNow.insert(orderNow.begin() + static_cast<std::ptrdiff_t>(at),
                        item);
      }
      orders[lst] = std::move(orderNow);
    }
    // The lists numbered positionally; each change is reported at the place
    // it took.
    renameChanges(specRenumberLists(set_.model(), doc_, orders));
  }

  /* `changes` carried through `renamed` (old item path -> new). */
  void renameChanges(const std::map<std::string, std::string>& renamed) {
    if (renamed.empty())
      return;
    for (SpecBackfillChange& c : changes)
      c.path = specRenamedPath(renamed, c.path);
  }

  /* One entry in the Blueprint's revision history naming the pairs: the
   * history entry of the run, its summary naming the backfill. Its author is
   * `author` when the caller names one (non-empty), else the newest entry's:
   * the document's author stays the document's (the header's is derived from
   * the history). */
  void revisionEntry(const std::string& author, const std::string& date) {
    std::string lst;
    for (const SpecSectionPosition& p :
         specSectionPositions(refl_, set_.blueprintRoot())) {
      if (!p.isMember || p.member == nullptr ||
          p.member->kind != kSpecFieldKindList) {
        continue;
      }
      if (p.path.find("-*") != std::string::npos)
        continue;
      const SpecClass* el = refl_.classNamed(p.member->elementType);
      if (el == nullptr || el->sectionId != "RVENT")
        continue;
      lst = p.path;
      break;
    }
    if (lst.empty())
      return;
    const std::vector<std::string> items = doc_.listItems(lst);
    const std::string last =
        items.empty() ? std::string()
                      : doc_.formField(items.back() + "/content", "version");
    const std::string version = specBackfillBump(last);
    const std::string lastAuthor =
        items.empty()
            ? std::string()
            : trimmed(doc_.formField(items.back() + "/content", "author"));
    const std::string item = doc_.addListItem(lst);
    std::vector<std::string> names;
    for (const SpecSyncPair& p : set_.pairs()) {
      if (pairs_.count(p.sectionId) != 0 && !contains(names, p.sectionId)) {
        names.push_back(p.sectionId);
      }
    }
    std::vector<std::string> others;
    for (const std::string& n : set_.names()) {
      if (n != name_)
        others.push_back(n);
    }
    const std::string summary =
        "Backfilled from " + join(others, ", ") + ": " + join(names, ", ");
    const std::string form = item + "/content";
    doc_.setFormField(form, "version", version);
    doc_.setFormField(form, "date", date);
    doc_.setFormField(form, "author", author.empty() ? lastAuthor : author);
    doc_.setFormField(form, "summary", summary);
    SpecBackfillChange ch;
    ch.kind = SpecBackfillChangeKind::Revision;
    ch.path = item;
    ch.newValue = version;
    changes.push_back(std::move(ch));
  }

private:
  void write(const std::string& pair, const std::string& path,
             const std::string& field, const std::string& value) {
    const std::string old = specSetGetValue(doc_, path, field);
    if (trimmed(old) == trimmed(value))
      return;
    specSetSetValue(doc_, path, field, value);
    pairs_.insert(pair);
    SpecBackfillChange ch;
    ch.pair = pair;
    ch.kind = SpecBackfillChangeKind::Value;
    ch.path = path;
    ch.field = field;
    ch.oldValue = old;
    ch.newValue = value;
    changes.push_back(std::move(ch));
  }

  std::string idOf(const std::string& item) const {
    return specItemId(refl_, doc_, item);
  }

  const SpecDocumentSet& set_;
  SpecReflection refl_;
  SpecDocument& doc_;
  std::string name_;
  std::unordered_set<std::string> pairs_;
};

/* The Blueprint paths a run over `pairs` and `path` may write: the selected
 * pairs' Blueprint anchors, cut to `path`; unset: everywhere. */
std::optional<std::vector<std::string>>
backfillScope(const SpecDocumentSet& set, const std::set<std::string>* pairs,
              const std::string& path) {
  if (pairs == nullptr) {
    if (path.empty())
      return std::nullopt;
    return std::vector<std::string>{path};
  }
  std::vector<std::string> out;
  for (const SpecSyncPair& p : set.pairs()) {
    if (pairs->count(p.sectionId) == 0)
      continue;
    if (path.empty() || underPath(p.blueprintAnchor, path)) {
      out.push_back(p.blueprintAnchor);
    } else if (underPath(path, p.blueprintAnchor)) {
      out.push_back(path);
    }
  }
  return out;
}

} // namespace

/* `set` with each Phase 3 document replaced by a derived copy (deriveFields,
 * plain) whose `inverseOf` ends are also completed across the set: an end
 * whose other end is held in another Phase 3 document gets the id that end
 * names, as the Blueprint, holding both ends in one document, derives it.
 * Every document is a copy (the Blueprint unchanged); the documents of `set`
 * are not changed. Derived on `day`, the run's date: a row a derivation adds
 * carries a generated id with its date code. */
static SpecDocumentSet derivedPhase3(const SpecDocumentSet& set,
                                     const std::string& bpName,
                                     const std::string& day) {
  std::vector<SpecNamedDocument> copies;
  for (const std::string& n : set.names()) {
    SpecDocument copy;
    copy.loadJson(set.get(n)->toJson());
    copies.emplace_back(n, std::move(copy));
  }
  SpecDocumentSet derived(set.model(), std::move(copies));
  const std::vector<std::string> names = derived.names();
  auto derive = [&]() {
    SpecDeriveOptions plain;
    plain.at = day;
    for (const std::string& n : names) {
      if (n != bpName)
        deriveFields(set.model(), *derived.getMut(n), plain);
    }
  };
  derive();
  const SpecReflection refl(set.model());
  // Each round adds the ids an end names back; a round that adds nothing ends
  // it. An added id can make a derivation inside its document, so each round
  // derives again. The rounds are bounded by the ids the set names.
  while (true) {
    SpecSetCheck check(derived);
    check.crossChecks(nullptr, 0);
    bool added = false;
    for (const SpecSetFound& o : check.out) {
      const SpecSyncFinding& f = o.finding;
      if (f.code != SpecSyncCode::CrossInverseMissing)
        continue;
      const SpecSyncPlace& d = f.detail;
      if (!d.document || *d.document == bpName || d.field.empty() || !d.value) {
        continue;
      }
      SpecDocument* doc = derived.getMut(*d.document);
      if (doc == nullptr)
        continue;
      // Written where the end resolves to its form field, as inside one
      // document; an end whose entry holds no such place is the agent's.
      const FormFieldSpec* spec = nullptr;
      const std::optional<SpecResolution> r = refl.resolve(d.path);
      if (r && r->field != nullptr) {
        for (const FormFieldSpec& x : r->field->formFields) {
          if (x.name == d.field) {
            spec = &x;
            break;
          }
        }
      }
      if (spec == nullptr)
        continue;
      std::vector<std::string> ids =
          specLinkIds(doc->formField(d.path, d.field));
      if (std::find(ids.begin(), ids.end(), *d.value) != ids.end())
        continue;
      // A single-reference end already naming another id is not written: a
      // second id would break it.
      if (!ids.empty() && !spec->multiple)
        continue;
      ids.push_back(*d.value);
      std::string joined;
      for (std::size_t i = 0; i < ids.size(); i++) {
        if (i > 0)
          joined += ", ";
        joined += ids[i];
      }
      doc->setFormField(d.path, d.field, joined);
      added = true;
    }
    if (!added)
      return derived;
    derive();
  }
}

SpecBackfillResult backfill(SpecDocumentSet& set,
                            const SpecBackfillOptions& options) {
  if (options.changes != nullptr) {
    const std::optional<std::string> bp = set.nameOf(set.blueprintRoot());
    SpecReleaseViews views = specReleaseViews(set);
    SpecBackfillOptions plain = options;
    plain.changes = nullptr;
    plain.dryRun = false;
    SpecBackfillResult r = backfill(views.views, plain);
    SpecDocument copy;
    SpecDocument* target = nullptr;
    if (options.dryRun || bp == std::nullopt) {
      if (bp)
        copy.loadJson(set.get(*bp)->toJson());
      target = &copy;
    } else {
      target = set.getMut(*bp);
    }
    if (!r.changes.empty() && bp) {
      const SpecDocument* before = nullptr;
      for (const auto& b : views.befores) {
        if (b.first == *bp)
          before = &b.second;
      }
      std::vector<std::pair<std::string, std::string>> renamed(
          r.renamed.begin(), r.renamed.end());
      SpecChangeWriter(*target, *options.changes, &set.model(), nullptr)
          .adopt(r.blueprint, *before, renamed);
    }
    SpecBackfillResult out;
    out.blueprint.loadJson(target->toJson());
    out.changes = std::move(r.changes);
    out.left = std::move(r.left);
    out.renamed = std::move(r.renamed);
    return out;
  }
  const std::optional<std::set<std::string>> scope =
      specSetPairScope(options.pairs);
  const std::optional<std::string> bpName = set.nameOf(set.blueprintRoot());
  if (!bpName) {
    throw SpecBackfillError(SpecBackfillErrorCode::NoBlueprint, {},
                            "the set holds no Blueprint");
  }
  const SpecReflection refl(set.model());

  // No review in progress.
  std::vector<SpecSyncPlace> marked;
  for (const std::string& name : set.names()) {
    const SpecDocument* doc = set.get(name);
    if (doc == nullptr)
      continue;
    const std::string rootType = set.rootOf(name);
    std::string root;
    for (const SpecRoot& r : refl.roots()) {
      if (r.type == rootType)
        root = SpecReflection::rootSegment(r);
    }
    std::unordered_set<std::string> seen;
    // list() reads only; the annotations API takes a writable document.
    const SpecReviewAnnotations api(const_cast<SpecDocument&>(*doc));
    for (const SpecReviewAnnotation& a : api.list()) {
      const std::string field = a.field ? *a.field : std::string();
      if (!seen.insert(a.path + "#" + field).second)
        continue;
      SpecSyncPlace p;
      p.document = name;
      p.root = root;
      p.path = a.path;
      p.field = field;
      marked.push_back(std::move(p));
    }
  }
  if (!marked.empty()) {
    const std::string n = std::to_string(marked.size());
    throw SpecBackfillError(
        SpecBackfillErrorCode::SetHasMarks, std::move(marked),
        "the set holds " + n +
            " value(s) with inline marks or annotation blocks; backfill "
            "carries the "
            "end state of an accepted review, so decide them first");
  }

  SpecDocument target;
  target.loadJson(set.get(*bpName)->toJson());
  SpecBackfillResult result;
  {
    // The Blueprint is compared with the Phase 3 documents as derived: the
    // Blueprint's own derivation, run after the write, would otherwise put
    // back what the comparison removed, and every run would undo the one
    // before.
    // The run's date: the revision entry's day, and the date every
    // derivation of the run writes into the ids it generates.
    const std::string day = options.date.empty() ? today() : options.date;
    const SpecDocumentSet derived = derivedPhase3(set, *bpName, day);
    SpecSetCheck c(derived);
    std::size_t index = 0;
    for (const SpecSyncPair& p : derived.pairs()) {
      if (!scope || scope->count(p.sectionId) != 0)
        c.comparePair(p, index);
      index++;
    }
    c.compareLinkRows(scope ? &*scope : nullptr, index++);
    // The links across two documents are the agent's; they are listed as
    // left, read in the documents as they are.
    {
      SpecSetCheck cross(set);
      cross.crossChecks(scope ? &*scope : nullptr, index);
      for (SpecSetFound& o : cross.out)
        c.out.push_back(std::move(o));
    }
    c.sortOutByCode();

    auto inScope = [&](const SpecSyncFinding& f) {
      return options.path.empty() || underPath(f.blueprint.path, options.path);
    };

    // The Blueprint before the run: an id a derived list loses because the
    // run removed its row follows the rows; any other stays and is reported.
    SpecDocument baseline;
    baseline.loadJson(target.toJson());
    Backfiller w(derived, target, *bpName);
    std::vector<const SpecSetFound*> apply;
    for (const SpecSetFound& o : c.out) {
      const SpecSyncFinding& f = o.finding;
      if (!inScope(f))
        continue;
      if (f.resolution == SpecSyncResolution::Backfill) {
        apply.push_back(&o);
        continue;
      }
      SpecBackfillLeft l;
      l.finding = f;
      if (f.holder == SpecSyncHolder::Blueprint) {
        l.reason = SpecBackfillLeftReason::HeldHere;
      } else if (f.code == SpecSyncCode::SharedElementMayBeAdded) {
        l.reason = SpecBackfillLeftReason::MayBeAdded;
      } else {
        l.reason = SpecBackfillLeftReason::Resolution;
      }
      result.left.push_back(std::move(l));
    }
    w.apply(apply);
    if (!w.changes.empty()) {
      w.revisionEntry(options.author, day);
      // The rows were just levelled from the document that holds them: no
      // row is proposed for a derived reference list, and only the ids whose
      // rows the run removed leave it. The derivation stays inside the pairs
      // / path.
      SpecDeriveOptions plain;
      plain.proposeUnbackedRows = false;
      plain.at = day;
      plain.baseline = &baseline;
      plain.scope = backfillScope(set, scope ? &*scope : nullptr, options.path);
      const SpecDeriveResult derived = deriveFields(set.model(), target, plain);
      // deriveFields ends with the lists numbered positionally: the changes
      // made before it name the paths the document holds now.
      w.renameChanges(derived.renamed);
      result.renamed = derived.renamed;
      for (const SpecDeriveChange& d : derived.changes) {
        SpecBackfillChange ch;
        ch.kind = SpecBackfillChangeKind::Derived;
        ch.path = d.path;
        ch.field = d.field;
        ch.oldValue = d.oldValue;
        ch.newValue = d.newValue;
        w.changes.push_back(std::move(ch));
      }
    }
    result.changes = std::move(w.changes);
  }
  if (!options.dryRun)
    set.replace(*bpName, target);
  result.blueprint = std::move(target);
  return result;
}

} // namespace som
