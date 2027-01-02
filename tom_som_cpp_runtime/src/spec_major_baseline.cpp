/* spec_major_baseline — see include/spec_major_baseline.hpp: the history
 * reset at a major and the clarification merge. */
#include "spec_major_baseline.hpp"

#include <algorithm>
#include <set>

#include "spec_derive_fields.hpp"
#include "spec_document_markdown.hpp"
#include "spec_json_schema.hpp"
#include "spec_list_order_internal.hpp"
#include "spec_model_links.hpp"
#include "spec_place.hpp"
#include "spec_reflection.hpp"
#include "spec_section_id.hpp"

namespace som {

namespace {

using Obj = std::vector<std::pair<std::string, std::string>>;

std::string q(const std::string& s) { return jsonEncodeStr(s); }

std::string qo(const std::optional<std::string>& s) {
  return s ? jsonEncodeStr(*s) : "null";
}

std::string arr(const std::vector<std::string>& items) {
  std::string out = "[";
  for (std::size_t i = 0; i < items.size(); i++)
    out += (i == 0 ? "" : ",") + items[i];
  return out + "]";
}

std::string strs(const std::vector<std::string>& items) {
  std::vector<std::string> v;
  for (const std::string& s : items)
    v.push_back(q(s));
  return arr(v);
}

std::string obj(const Obj& kv) {
  std::string out = "{";
  for (std::size_t i = 0; i < kv.size(); i++)
    out += (i == 0 ? "" : ",") + q(kv[i].first) + ":" + kv[i].second;
  return out + "}";
}

std::string stringMap(const SpecStringMap& m) {
  Obj o;
  for (const auto& kv : m)
    o.emplace_back(kv.first, q(kv.second));
  return obj(o);
}

std::string trim(const std::string& s) {
  auto space = [](char c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' ||
           c == '\v';
  };
  std::size_t a = 0, b = s.size();
  while (a < b && space(s[a]))
    a++;
  while (b > a && space(s[b - 1]))
    b--;
  return s.substr(a, b - a);
}

bool startsWith(const std::string& s, const std::string& p) {
  return s.size() >= p.size() && s.compare(0, p.size(), p) == 0;
}

bool endsWith(const std::string& s, const std::string& p) {
  return s.size() >= p.size() &&
         s.compare(s.size() - p.size(), p.size(), p) == 0;
}

bool allDigits(const std::string& s) {
  if (s.empty())
    return false;
  for (char c : s) {
    if (c < '0' || c > '9')
      return false;
  }
  return true;
}

std::vector<std::string> split(const std::string& s, char sep) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    const std::size_t at = s.find(sep, from);
    out.push_back(s.substr(from, at == std::string::npos ? std::string::npos
                                                         : at - from));
    if (at == std::string::npos)
      return out;
    from = at + 1;
  }
}

std::string joinPath(const std::vector<std::string>& segs, std::size_t n) {
  std::string out;
  for (std::size_t i = 0; i < n; i++)
    out += (i == 0 ? "" : "/") + segs[i];
  return out;
}

/* `^(.*)-(\d+)$`: the stem and the number, when `s` ends in `-<digits>`. */
std::optional<std::pair<std::string, std::string>>
numbered(const std::string& s) {
  const std::size_t at = s.rfind('-');
  if (at == std::string::npos || !allDigits(s.substr(at + 1)))
    return std::nullopt;
  return std::make_pair(s.substr(0, at), s.substr(at + 1));
}

/* Digit strings compared as numbers. */
int compareNumbers(const std::string& a, const std::string& b) {
  std::size_t i = 0, j = 0;
  while (i + 1 < a.size() && a[i] == '0')
    i++;
  while (j + 1 < b.size() && b[j] == '0')
    j++;
  const std::string x = a.substr(i), y = b.substr(j);
  if (x.size() != y.size())
    return x.size() < y.size() ? -1 : 1;
  return x.compare(y) < 0 ? -1 : (x == y ? 0 : 1);
}

/* Paths compared segment by segment, a list item's number numerically, so
 * `X-LST-10` follows `X-LST-9`. */
int byDocumentOrder(const std::string& a, const std::string& b) {
  const std::vector<std::string> x = split(a, '/'), y = split(b, '/');
  for (std::size_t i = 0; i < x.size() && i < y.size(); i++) {
    if (x[i] == y[i])
      continue;
    const auto mx = numbered(x[i]);
    const auto my = numbered(y[i]);
    if (mx && my && mx->first == my->first)
      return compareNumbers(mx->second, my->second);
    return x[i].compare(y[i]) < 0 ? -1 : 1;
  }
  return x.size() == y.size() ? 0 : (x.size() < y.size() ? -1 : 1);
}

void sortByDocumentOrder(std::vector<std::string>& v) {
  std::stable_sort(v.begin(), v.end(),
                   [](const std::string& a, const std::string& b) {
                     return byDocumentOrder(a, b) < 0;
                   });
}

/* A value as Dart's string interpolation writes it, `orElse` for null. */
std::string dartText(const JsonRef& v, const std::string& orElse = "") {
  if (v == nullptr || v->type == JsonType::Null)
    return orElse;
  if (v->type == JsonType::Str)
    return v->str;
  return specLinkJsonText(v);
}

std::optional<std::string> nonEmpty(const std::string* v) {
  if (v == nullptr || v->empty())
    return std::nullopt;
  return *v;
}

const SpecRoot* rootOf(const SpecModel& model, const SpecDocument& doc) {
  try {
    return &documentRootToExport(model, doc);
  } catch (const std::exception&) {
    return nullptr;
  }
}

/* The path of the document header (`DOCHD`) of `root`, unset without. */
std::optional<std::string> headerPath(const SpecModel& model,
                                      const SpecRoot& root) {
  SpecReflection refl(model);
  for (const SpecSectionPosition& p : specSectionPositions(refl, root.type)) {
    if (p.isMember || p.path.find("-*") != std::string::npos)
      continue;
    const SpecClass* c = refl.classNamed(p.className);
    if (c != nullptr && c->sectionId == "DOCHD")
      return p.path;
  }
  return std::nullopt;
}

SpecDocument copyOf(const SpecDocument& doc) {
  SpecDocument copy;
  copy.loadJson(doc.toJson());
  return copy;
}

} // namespace

std::string baselineEntryId(long long major) {
  return kBaselineEntryStem + std::to_string(major);
}

const char*
specMajorBaselineRefusalCodeName(SpecMajorBaselineRefusalCode code) {
  switch (code) {
  case SpecMajorBaselineRefusalCode::ReleaseReleased:
    return "releaseReleased";
  case SpecMajorBaselineRefusalCode::NotMajor:
    return "notMajor";
  case SpecMajorBaselineRefusalCode::PreviousNotReleased:
    return "previousNotReleased";
  case SpecMajorBaselineRefusalCode::PreviousNoTag:
    return "previousNoTag";
  case SpecMajorBaselineRefusalCode::UnreachableRevision:
    return "unreachableRevision";
  }
  return "";
}

const char* specBaselineStatusName(SpecBaselineStatus status) {
  switch (status) {
  case SpecBaselineStatus::Written:
    return "written";
  case SpecBaselineStatus::Unchanged:
    return "unchanged";
  case SpecBaselineStatus::NoRevisionHistory:
    return "noRevisionHistory";
  }
  return "";
}

std::string SpecDroppedRevision::toJson() const {
  return obj({{"document", q(document)},
              {"path", q(path)},
              {"id", q(id)},
              {"version", qo(version)},
              {"date", qo(date)},
              {"changeId", qo(changeId)},
              {"reachable", reachable ? "true" : "false"}});
}

std::string SpecMajorBaselineRefusal::toJson() const {
  std::vector<std::string> es;
  for (const SpecDroppedRevision& e : entries)
    es.push_back(e.toJson());
  return obj({{"code", q(specMajorBaselineRefusalCodeName(code))},
              {"concerns", qo(concerns)},
              {"message", q(message)},
              {"entries", arr(es)}});
}

std::string SpecBaselineDocument::toJson() const {
  std::vector<std::string> ds;
  for (const SpecDroppedRevision& d : dropped)
    ds.push_back(d.toJson());
  return obj({{"name", q(name)},
              {"status", q(specBaselineStatusName(status))},
              {"list", qo(list)},
              {"entry", qo(entry)},
              {"author", qo(author)},
              {"dropped", arr(ds)}});
}

std::size_t SpecMajorBaseline::droppedCount() const {
  std::size_t n = 0;
  for (const SpecBaselineDocument& d : documents)
    n += d.dropped.size();
  return n;
}

std::string SpecMajorBaseline::toJson() const {
  std::vector<std::string> ds;
  for (const SpecBaselineDocument& d : documents)
    ds.push_back(d.toJson());
  return obj({{"major", std::to_string(major)},
              {"release", q(release)},
              {"previous", q(previous)},
              {"tag", q(tag)},
              {"deliveryRecord", q(deliveryRecord)},
              {"entry", obj({{"id", q(entryId)},
                             {"version", q(version)},
                             {"date", q(date)},
                             {"summary", q(summary)},
                             {"changeId", q(changeId)}})},
              {"documents", arr(ds)}});
}

std::optional<long long>
releaseMajorOf(const std::optional<std::string>& version) {
  const std::string v = version.value_or("");
  std::size_t i = 0;
  while (i < v.size() && (v[i] == ' ' || v[i] == '\t' || v[i] == '\n' ||
                          v[i] == '\r' || v[i] == '\f' || v[i] == '\v'))
    i++;
  std::size_t j = i;
  while (j < v.size() && v[j] >= '0' && v[j] <= '9')
    j++;
  if (j == i)
    return std::nullopt;
  return std::stoll(v.substr(i, j - i));
}

std::optional<std::string> revisionListPath(const SpecModel& model,
                                            const SpecDocument& doc) {
  const SpecRoot* root = rootOf(model, doc);
  if (root == nullptr)
    return std::nullopt;
  SpecReflection refl(model);
  for (const SpecSectionPosition& p : specSectionPositions(refl, root->type)) {
    if (!p.isMember || p.member == nullptr || p.member->kind != "list")
      continue;
    if (p.path.find("-*") != std::string::npos)
      continue;
    const SpecClass* c = refl.classNamed(p.member->elementType);
    if (c == nullptr || c->sectionId != "RVENT")
      continue;
    return p.path;
  }
  return std::nullopt;
}

std::string specItemIdOf(const SpecDocument& doc, const std::string& itemPath) {
  if (const std::string* stored = doc.itemSectionIdOpt(itemPath))
    return *stored;
  const std::string last = split(itemPath, '/').back();
  const auto m = numbered(last);
  if (!m)
    return last;
  const std::string& list = m->first;
  const std::string pattern =
      endsWith(list, "-LST") ? list.substr(0, list.size() - 3) + "xxx" : "";
  return effectiveListItemSectionId(nullptr, pattern, std::stoll(m->second),
                                    list);
}

SpecMajorBaseline
majorBaseline(const SpecModel& model,
              const std::map<std::string, SpecDocument>& documents,
              const SpecReleasePart& release, const SpecReleasePart& previous,
              const std::function<bool(const std::string&)>& reachable,
              const std::string& deliveryRecord, const std::string& date,
              const std::optional<std::string>& author) {
  using Code = SpecMajorBaselineRefusalCode;
  const std::string version = release.version.value_or("");
  if (release.status == std::optional<std::string>("released"))
    throw SpecMajorBaselineRefusal(Code::ReleaseReleased,
                                   "the release " + version +
                                       " is released; its history is final",
                                   version);
  const std::optional<long long> major = releaseMajorOf(version);
  if (release.kind != std::optional<std::string>("major") || !major)
    throw SpecMajorBaselineRefusal(Code::NotMajor,
                                   "the release " + version + " is of kind " +
                                       release.kind.value_or("(none)") +
                                       ", not major: only a major starts clean",
                                   version);
  const std::string prev = previous.version.value_or("");
  if (previous.status != std::optional<std::string>("released"))
    throw SpecMajorBaselineRefusal(
        Code::PreviousNotReleased,
        "the previous release " + prev + " is " +
            previous.status.value_or("without a status") + ", not released",
        prev);
  const std::string tag = trim(previous.tag.value_or(""));
  if (tag.empty())
    throw SpecMajorBaselineRefusal(
        Code::PreviousNoTag,
        "the previous release " + prev +
            " has no tag: the dropped entries are confirmed at it",
        prev);

  const std::string entryId = baselineEntryId(*major);
  const std::optional<long long> previousMajor = releaseMajorOf(prev);
  const std::string pm =
      previousMajor ? std::to_string(*previousMajor) : std::string("?");
  const std::string summary =
      "Baseline of major " + std::to_string(*major) + ": it starts from " +
      prev + " (tag " + tag + "). The delivery record of major " + pm + ": " +
      deliveryRecord + ". The revision entries of major " + pm +
      " are kept in git at " + tag + ".";

  // What each document holds, and what would be dropped.
  struct Plan {
    std::optional<std::string> list;
    std::vector<SpecDroppedRevision> dropped;
    bool done = false;
  };
  std::map<std::string, Plan> plans;
  std::vector<SpecDroppedRevision> unreachable;
  std::map<std::string, bool> reached;
  for (const auto& kv : documents) {
    const std::string& name = kv.first;
    const SpecDocument& doc = kv.second;
    const std::optional<std::string> list = revisionListPath(model, doc);
    if (!list) {
      plans[name] = Plan{};
      continue;
    }
    const std::vector<std::string> items = doc.listItems(*list);
    bool done = false;
    for (const std::string& i : items) {
      if (specItemIdOf(doc, i) == entryId)
        done = true;
    }
    if (done) {
      plans[name] = Plan{list, {}, true};
      continue;
    }
    std::vector<SpecDroppedRevision> dropped;
    for (const std::string& item : items) {
      auto field = [&](const std::string& f) {
        return nonEmpty(doc.formFieldOpt(item + "/content", f));
      };
      std::optional<std::string> change = field("changeId");
      if (change)
        change = trim(*change);
      bool ok = false;
      if (change && !change->empty()) {
        auto it = reached.find(*change);
        if (it == reached.end())
          it = reached.emplace(*change, reachable(*change)).first;
        ok = it->second;
      }
      SpecDroppedRevision d;
      d.document = name;
      d.path = item;
      d.id = specItemIdOf(doc, item);
      d.version = field("version");
      d.date = field("date");
      d.changeId = change;
      d.reachable = ok;
      dropped.push_back(d);
      if (!ok)
        unreachable.push_back(d);
    }
    plans[name] = Plan{list, dropped, false};
  }
  if (!unreachable.empty()) {
    std::string listed;
    for (std::size_t i = 0; i < unreachable.size(); i++) {
      const SpecDroppedRevision& u = unreachable[i];
      listed += (i == 0 ? "" : ", ") + u.document + " " + u.id + " (" +
                u.changeId.value_or("no revision") + ")";
    }
    throw SpecMajorBaselineRefusal(
        Code::UnreachableRevision,
        std::to_string(unreachable.size()) + " revision entr" +
            (unreachable.size() == 1 ? "y is" : "ies are") +
            " not reachable at " + tag + ": " + listed,
        tag, unreachable);
  }

  // The write, on copies.
  SpecMajorBaseline out;
  for (const auto& kv : documents) {
    const std::string& name = kv.first;
    const SpecDocument& doc = kv.second;
    const Plan& plan = plans[name];
    SpecBaselineDocument result;
    result.name = name;
    if (!plan.list) {
      result.status = SpecBaselineStatus::NoRevisionHistory;
      out.documents.push_back(result);
      continue;
    }
    const std::string& list = *plan.list;
    result.list = list;
    if (plan.done) {
      for (const std::string& i : doc.listItems(list)) {
        if (specItemIdOf(doc, i) == entryId) {
          result.entry = i;
          break;
        }
      }
      result.status = SpecBaselineStatus::Unchanged;
      if (const std::string* a =
              doc.formFieldOpt(*result.entry + "/content", "author"))
        result.author = *a;
      out.documents.push_back(result);
      continue;
    }
    SpecDocument copy = copyOf(doc);
    std::optional<std::string> newest;
    if (!plan.dropped.empty()) {
      if (const std::string* a = copy.formFieldOpt(
              plan.dropped.back().path + "/content", "author"))
        newest = *a;
    }
    const std::string by = !trim(author.value_or("")).empty() ? trim(*author)
                           : !trim(newest.value_or("")).empty()
                               ? trim(*newest)
                               : std::string("release_master");
    for (const SpecDroppedRevision& d : plan.dropped)
      copy.removeListItem(d.path);
    std::string entry = copy.addListItemWithSectionId(list, entryId);
    const std::pair<const char*, std::string> values[] = {{"version", version},
                                                          {"date", date},
                                                          {"author", by},
                                                          {"summary", summary},
                                                          {"changeId", tag}};
    for (const auto& fv : values)
      copy.setFormField(entry + "/content", fv.first, fv.second);
    entry = specRenamedPath(specRenumberLists(model, copy), entry);
    const SpecRoot* root = rootOf(model, copy);
    const std::optional<std::string> header =
        root == nullptr ? std::nullopt : headerPath(model, *root);
    if (header) {
      SpecDeriveOptions options;
      options.marked = false;
      options.scope = std::vector<std::string>{*header};
      deriveFields(model, copy, options);
    }
    out.written.emplace(name, std::move(copy));
    result.status = SpecBaselineStatus::Written;
    result.entry = entry;
    result.author = by;
    result.dropped = plan.dropped;
    out.documents.push_back(result);
  }
  out.major = *major;
  out.release = version;
  out.previous = prev;
  out.tag = tag;
  out.deliveryRecord = deliveryRecord;
  out.entryId = entryId;
  out.version = version;
  out.date = date;
  out.summary = summary;
  out.changeId = tag;
  return out;
}

/* ---- the clarification merge -------------------------------------------- */

namespace {

bool maps(const SpecImpactTestMapping& t, const std::string& path,
          const std::string& sectionId) {
  for (const std::string& s : t.sections) {
    if (s == sectionId || s == path || startsWith(s, path + "/"))
      return true;
  }
  return false;
}

/* `-LST-\d+$`. */
bool isListItemSegment(const std::string& s) {
  const auto m = numbered(s);
  return m && endsWith(m->first, "-LST");
}

/* The item a clarification at `itemPath` belongs to: the nearest list item
 * above its list, else the root. */
std::string ownerOf(const std::string& itemPath) {
  const std::vector<std::string> segments = split(itemPath, '/');
  for (std::size_t i = segments.size() >= 2 ? segments.size() - 2 : 0; i > 0;
       i--) {
    if (isListItemSegment(segments[i]))
      return joinPath(segments, i + 1);
  }
  return segments.front();
}

SpecStringMap formOf(const SpecDocument& doc, const std::string& formPath) {
  std::vector<std::string> names = doc.formFieldNames(formPath);
  std::sort(names.begin(), names.end());
  SpecStringMap out;
  for (const std::string& f : names) {
    const std::string v = doc.formField(formPath, f);
    if (!v.empty())
      out.emplace_back(f, v);
  }
  return out;
}

SpecStringMap mainTextOf(const SpecDocument& doc, const std::string& item) {
  SpecStringMap form = formOf(doc, item + "/content");
  if (!form.empty())
    return form;
  const std::string text = doc.content(item + "/content");
  if (text.empty())
    return {};
  return {{"content", text}};
}

std::string kindOf(const std::string& clarificationPath) {
  std::string list = split(clarificationPath, '/').back();
  if (isListItemSegment(list))
    list = numbered(list)->first.substr(0, numbered(list)->first.size() - 4);
  const std::string stem = split(list, '-').front();
  if (stem == "FACRIT" || stem == "ACCRI")
    return "criterion";
  if (stem == "FAEXM" || stem == "RULEX")
    return "example";
  return stem;
}

const std::string* lookup(const SpecStringMap& m, const std::string& key) {
  for (const auto& kv : m) {
    if (kv.first == key)
      return &kv.second;
  }
  return nullptr;
}

/* Every clarification of `doc`, by the item it belongs to: a list item whose
 * form holds a non-empty `origin`. */
std::map<std::string, std::vector<SpecClarification>>
clarificationsOf(const SpecDocument& doc,
                 const std::vector<SpecImpactTestMapping>& tests) {
  std::map<std::string, std::vector<SpecClarification>> out;
  std::vector<std::string> forms = doc.formPaths();
  sortByDocumentOrder(forms);
  for (const std::string& form : forms) {
    if (!endsWith(form, "/content"))
      continue;
    const std::string origin = trim(doc.formField(form, "origin"));
    if (origin.empty())
      continue;
    const std::string item = form.substr(0, form.size() - 8);
    if (!numbered(item))
      continue;
    SpecClarification c;
    c.path = item;
    c.sectionId = specItemIdOf(doc, item);
    c.kind = kindOf(item);
    c.origin = origin;
    c.fields = formOf(doc, form);
    for (const SpecImpactTestMapping& t : tests) {
      if (maps(t, item, c.sectionId))
        c.tests.push_back(t.test);
    }
    out[ownerOf(item)].push_back(c);
  }
  return out;
}

/* Every list item of `doc` by its section id (the first, in path order). */
std::map<std::string, std::string> itemsById(const SpecDocument& doc) {
  std::map<std::string, std::string> out;
  std::vector<std::string> lists = doc.listPaths();
  sortByDocumentOrder(lists);
  for (const std::string& list : lists) {
    for (const std::string& item : doc.listItems(list))
      out.emplace(specItemIdOf(doc, item), item);
  }
  return out;
}

} // namespace

std::string SpecClarification::toJson() const {
  return obj({{"sectionId", q(sectionId)},
              {"path", q(path)},
              {"kind", q(kind)},
              {"origin", q(origin)},
              {"fields", stringMap(fields)},
              {"tests", strs(tests)},
              {"decision", q("fold")},
              {"reason", q("")}});
}

std::string SpecClarificationItem::toJson() const {
  std::vector<std::string> cs, os;
  for (const SpecClarification& c : clarifications)
    cs.push_back(c.toJson());
  for (const std::vector<std::string>& g : overlaps)
    os.push_back(strs(g));
  return obj({{"document", q(document)},
              {"path", q(path)},
              {"sectionId", q(sectionId)},
              {"headline", qo(headline)},
              {"mainText", stringMap(mainText)},
              {"clarifications", arr(cs)},
              {"overlaps", arr(os)}});
}

std::size_t SpecClarificationWorklist::clarificationCount() const {
  std::size_t n = 0;
  for (const SpecClarificationItem& i : items)
    n += i.clarifications.size();
  return n;
}

std::string SpecClarificationWorklist::toJson() const {
  std::vector<std::string> is;
  for (const SpecClarificationItem& i : items)
    is.push_back(i.toJson());
  return obj(
      {{"format", q(kClarificationWorklistFormat)},
       {"formatVersion", std::to_string(kClarificationWorklistFormatVersion)},
       {"changeItem", qo(changeItem)},
       {"items", arr(is)}});
}

std::vector<SpecImpactTestMapping>
testMappingsOfBacklinks(const JsonRef& backlinks) {
  std::vector<SpecImpactTestMapping> out;
  JsonRef ds = jsonGet(backlinks, "declarations");
  for (std::size_t i = 0; i < jsonArrayLen(ds); i++) {
    JsonRef d = jsonArrayAt(ds, i);
    if (d == nullptr || d->type != JsonType::Object)
      continue;
    std::vector<std::string> sections;
    JsonRef docSpec = jsonGet(d, "docSpec");
    for (std::size_t k = 0; k < jsonArrayLen(docSpec); k++) {
      JsonRef r = jsonArrayAt(docSpec, k);
      if (r != nullptr && r->type == JsonType::Object) {
        if (const std::string* t = jsonAsStr(jsonGet(r, "token")))
          sections.push_back(*t);
      }
    }
    JsonRef tokens = jsonGet(d, "tokens");
    for (std::size_t k = 0; k < jsonArrayLen(tokens); k++) {
      const std::string* t = jsonAsStr(jsonArrayAt(tokens, k));
      if (t != nullptr &&
          std::find(sections.begin(), sections.end(), *t) == sections.end())
        sections.push_back(*t);
    }
    if (sections.empty())
      continue;
    out.push_back({dartText(jsonGet(d, "package")) + "/" +
                       dartText(jsonGet(d, "file")) + "#" +
                       dartText(jsonGet(d, "name")),
                   sections});
  }
  return out;
}

SpecClarificationWorklist
clarificationWorklist(const std::map<std::string, SpecDocument>& documents,
                      const std::vector<SpecImpactTestMapping>& tests,
                      const std::optional<std::string>& changeItem) {
  SpecClarificationWorklist out;
  out.changeItem = changeItem;
  for (const auto& kv : documents) {
    const std::string& name = kv.first;
    const SpecDocument& doc = kv.second;
    std::map<std::string, std::vector<SpecClarification>> byItem =
        clarificationsOf(doc, tests);
    std::vector<std::string> owners;
    for (const auto& e : byItem)
      owners.push_back(e.first);
    sortByDocumentOrder(owners);
    for (const std::string& owner : owners) {
      const std::vector<SpecClarification>& cs = byItem[owner];
      std::vector<std::pair<std::string, std::vector<std::string>>> byWhen;
      for (const SpecClarification& c : cs) {
        const std::string* w = lookup(c.fields, "when");
        const std::string when = trim(w ? *w : "");
        if (when.empty())
          continue;
        bool found = false;
        for (auto& g : byWhen) {
          if (g.first == when) {
            g.second.push_back(c.sectionId);
            found = true;
          }
        }
        if (!found)
          byWhen.push_back({when, {c.sectionId}});
      }
      const bool isRoot = owner.find('/') == std::string::npos;
      SpecClarificationItem item;
      item.document = name;
      item.path = owner;
      item.sectionId = isRoot ? owner : specItemIdOf(doc, owner);
      if (const std::string* h = doc.headlineOpt(owner))
        item.headline = *h;
      if (!isRoot)
        item.mainText = mainTextOf(doc, owner);
      item.clarifications = cs;
      for (const auto& g : byWhen) {
        if (g.second.size() > 1)
          item.overlaps.push_back(g.second);
      }
      out.items.push_back(item);
    }
  }
  return out;
}

const char*
specClarificationFindingCodeName(SpecClarificationFindingCode code) {
  switch (code) {
  case SpecClarificationFindingCode::ClarificationTestUnmapped:
    return "clarificationTestUnmapped";
  case SpecClarificationFindingCode::ClarificationNotFolded:
    return "clarificationNotFolded";
  }
  return "";
}

const char* specClarificationOutcomeName(SpecClarificationOutcome outcome) {
  switch (outcome) {
  case SpecClarificationOutcome::Folded:
    return "folded";
  case SpecClarificationOutcome::Combined:
    return "combined";
  case SpecClarificationOutcome::Kept:
    return "kept";
  case SpecClarificationOutcome::NotFolded:
    return "notFolded";
  }
  return "";
}

std::string SpecClarificationFinding::toJson() const {
  return obj({{"code", q(specClarificationFindingCodeName(code))},
              {"document", q(document)},
              {"sectionId", q(sectionId)},
              {"test", qo(test)},
              {"message", q(message)}});
}

std::string SpecClarificationCheck::toJson() const {
  std::vector<std::string> cs, fs;
  for (const auto& o : outcomes)
    cs.push_back(
        obj({{"document", q(std::get<0>(o))},
             {"sectionId", q(std::get<1>(o))},
             {"outcome", q(specClarificationOutcomeName(std::get<2>(o)))}}));
  for (const SpecClarificationFinding& f : findings)
    fs.push_back(f.toJson());
  return obj({{"clarifications", arr(cs)}, {"findings", arr(fs)}});
}

SpecClarificationCheck
checkClarifications(const std::map<std::string, SpecDocument>& documents,
                    const JsonRef& worklist,
                    const std::vector<SpecImpactTestMapping>& tests) {
  using Outcome = SpecClarificationOutcome;
  SpecClarificationCheck out;
  std::map<std::string, std::map<std::string, std::string>> index;
  for (const auto& kv : documents)
    index[kv.first] = itemsById(kv.second);
  std::set<std::string> allIds;
  std::vector<std::string> allPaths;
  for (const auto& m : index) {
    for (const auto& kv : m.second) {
      allIds.insert(kv.first);
      allPaths.push_back(kv.second);
    }
  }
  auto resolves = [&](const std::string& s) {
    if (allIds.count(s) != 0)
      return true;
    for (const std::string& p : allPaths) {
      if (p == s || startsWith(s, p + "/"))
        return true;
    }
    for (const auto& kv : documents) {
      if (kv.second.hasValuesUnder(s))
        return true;
    }
    return false;
  };

  JsonRef items = jsonGet(worklist, "items");
  for (std::size_t n = 0; n < jsonArrayLen(items); n++) {
    JsonRef it = jsonArrayAt(items, n);
    if (it == nullptr || it->type != JsonType::Object)
      continue;
    const std::string name = dartText(jsonGet(it, "document"));
    auto di = documents.find(name);
    const SpecDocument* doc = di == documents.end() ? nullptr : &di->second;
    static const std::map<std::string, std::string> kNone;
    auto ii = index.find(name);
    const std::map<std::string, std::string>& ids =
        ii == index.end() ? kNone : ii->second;
    auto idPath = [&ids](const std::string& id) -> const std::string* {
      auto f = ids.find(id);
      return f == ids.end() ? nullptr : &f->second;
    };
    const std::string itemId = dartText(jsonGet(it, "sectionId"));
    const std::optional<std::string> itemPath =
        itemId.find('-') != std::string::npos
            ? (idPath(itemId) ? std::optional<std::string>(*idPath(itemId))
                              : std::nullopt)
            : std::optional<std::string>(itemId);
    SpecStringMap before;
    JsonRef mt = jsonGet(it, "mainText");
    if (mt != nullptr && mt->type == JsonType::Object) {
      for (const auto& kv : mt->object)
        before.emplace_back(kv.first, dartText(kv.second, "null"));
    }
    std::optional<SpecStringMap> after;
    if (doc != nullptr && itemPath)
      after = itemPath->find('/') != std::string::npos
                  ? mainTextOf(*doc, *itemPath)
                  : SpecStringMap{};
    bool rewritten = false;
    if (after) {
      rewritten = after->size() != before.size();
      for (const auto& kv : *after) {
        const std::string* b = lookup(before, kv.first);
        if (b == nullptr || *b != kv.second)
          rewritten = true;
      }
    }
    std::vector<std::vector<std::string>> groups;
    JsonRef ov = jsonGet(it, "overlaps");
    for (std::size_t k = 0; k < jsonArrayLen(ov); k++) {
      JsonRef g = jsonArrayAt(ov, k);
      if (g == nullptr || g->type != JsonType::Array)
        continue;
      std::vector<std::string> group;
      for (const JsonPtr& x : g->array)
        group.push_back(dartText(x, "null"));
      groups.push_back(group);
    }
    auto present = [&](const std::string& id) {
      const std::string* p = idPath(id);
      return doc != nullptr && p != nullptr &&
             !trim(doc->formField(*p + "/content", "origin")).empty();
    };

    JsonRef cs = jsonGet(it, "clarifications");
    for (std::size_t k = 0; k < jsonArrayLen(cs); k++) {
      JsonRef c = jsonArrayAt(cs, k);
      if (c == nullptr || c->type != JsonType::Object)
        continue;
      const std::string id = dartText(jsonGet(c, "sectionId"));
      const std::string origin = trim(dartText(jsonGet(c, "origin")));
      const std::string decision =
          trim(dartText(jsonGet(c, "decision"), "fold"));
      const std::string reason = trim(dartText(jsonGet(c, "reason")));

      // The tests mapped to it.
      JsonRef ts = jsonGet(c, "tests");
      for (std::size_t t = 0; t < jsonArrayLen(ts); t++) {
        const std::string test = dartText(jsonArrayAt(ts, t), "null");
        const SpecImpactTestMapping* mapping = nullptr;
        for (const SpecImpactTestMapping& m : tests) {
          if (m.test == test) {
            mapping = &m;
            break;
          }
        }
        bool ok = false;
        if (mapping != nullptr) {
          for (const std::string& s : mapping->sections) {
            if (resolves(s))
              ok = true;
          }
        }
        if (!ok) {
          std::string joined;
          if (mapping != nullptr) {
            for (std::size_t s = 0; s < mapping->sections.size(); s++)
              joined += (s == 0 ? "" : ", ") + mapping->sections[s];
          }
          out.findings.push_back(
              {SpecClarificationFindingCode::ClarificationTestUnmapped, name,
               id,
               mapping == nullptr
                   ? "the test " + test + " of " + id +
                         " is mapped to nothing any more"
                   : "the test " + test + " of " + id + " is mapped to " +
                         joined + ", none of which the documents hold",
               test});
        }
      }

      // Its outcome.
      Outcome outcome;
      std::optional<std::string> why;
      if (decision == "kept") {
        if (reason.empty()) {
          outcome = Outcome::NotFolded;
          why = id + " is listed as kept without a reason";
        } else {
          outcome = Outcome::Kept;
        }
      } else if (doc != nullptr && idPath(id) != nullptr) {
        const std::string now =
            trim(doc->formField(*idPath(id) + "/content", "origin"));
        if (now != origin) {
          outcome = Outcome::NotFolded;
          why = id + " lost its origin " + origin + " (now " +
                (now.empty() ? std::string("none") : now) + ")";
        } else if (!rewritten) {
          outcome = Outcome::NotFolded;
          why = "the main text of " + itemId + " is not rewritten around " +
                id + "; fold it, or list it as kept with a reason";
        } else {
          outcome = Outcome::Folded;
        }
      } else {
        bool combined = false;
        for (const std::vector<std::string>& g : groups) {
          if (std::find(g.begin(), g.end(), id) == g.end())
            continue;
          for (const std::string& x : g) {
            if (present(x))
              combined = true;
          }
        }
        if (combined) {
          outcome = Outcome::Combined;
        } else {
          outcome = Outcome::NotFolded;
          why = id +
                " is gone, and no overlapping clarification it was combined "
                "into is kept";
        }
      }
      out.outcomes.emplace_back(name, id, outcome);
      if (why)
        out.findings.push_back(
            {SpecClarificationFindingCode::ClarificationNotFolded, name, id,
             *why, std::nullopt});
    }
  }
  return out;
}

} // namespace som
