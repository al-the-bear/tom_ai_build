/* spec_impact_set — see include/spec_impact_set.hpp: the impact set of a
 * release's change set. */
#include "spec_impact_set.hpp"

#include <algorithm>
#include <map>
#include <set>
#include <utility>

#include "spec_embedded.hpp"
#include "spec_json_schema.hpp"
#include "spec_markdown_table.hpp"
#include "spec_model_links.hpp"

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
  std::vector<std::string> q2;
  q2.reserve(items.size());
  for (const std::string& s : items)
    q2.push_back(q(s));
  return arr(q2);
}

std::string obj(const Obj& kv) {
  std::string out = "{";
  for (std::size_t i = 0; i < kv.size(); i++)
    out += (i == 0 ? "" : ",") + q(kv[i].first) + ":" + kv[i].second;
  return out + "}";
}

std::string join(const std::vector<std::string>& v, const std::string& sep) {
  std::string out;
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : sep) + v[i];
  return out;
}

bool isNullish(const JsonRef& v) {
  return v == nullptr || v->type == JsonType::Null;
}

/* A value as Dart's string interpolation writes it. */
std::string dartText(const JsonRef& v) {
  if (const std::string* s = jsonAsStr(v))
    return *s;
  return specLinkJsonText(v);
}

/* A value as compact JSON, `null` for none. */
std::string raw(const JsonRef& v) {
  return v == nullptr ? "null" : specJsonEncode(*v);
}

bool contains(const std::vector<std::string>& v, const std::string& s) {
  return std::find(v.begin(), v.end(), s) != v.end();
}

/* The strings of the list `v` (none when null); nullopt when `v` is no list
 * of strings. */
std::optional<std::vector<std::string>> stringList(const JsonRef& v) {
  std::vector<std::string> out;
  if (isNullish(v))
    return out;
  if (v->type != JsonType::Array)
    return std::nullopt;
  for (const JsonPtr& e : v->array) {
    if (e == nullptr || e->type != JsonType::Str)
      return std::nullopt;
    out.push_back(e->str);
  }
  return out;
}

[[noreturn]] void refuse(SpecImpactSetRefusalCode code, const std::string& what,
                         const std::string& why) {
  throw SpecImpactSetRefusal(code, "the " + what + " do not read: " + why);
}

/* The parsed value of `text`, refused with `code` when it does not parse. */
JsonRef parsed(const std::string& text, SpecImpactSetRefusalCode code,
               const std::string& what) {
  SpecEmbeddedParse p = parseEmbeddedYaml(text);
  if (!p.errors.empty()) {
    // The parser's message is its own and differs between runtimes; the
    // line is the contract.
    const std::optional<int>& line = p.errors.front().second;
    refuse(code, what,
           std::string("the YAML does not parse") +
               (line ? " at line " + std::to_string(*line) : ""));
  }
  return p.value;
}

/* Whether the path `section` holds `path`: the path itself, a path below it,
 * or (a list) one of its items and below. */
bool covers(const std::string& section, const std::string& path) {
  if (path == section || path.rfind(section + "/", 0) == 0)
    return true;
  if (path.rfind(section + "-", 0) != 0)
    return false;
  std::size_t k = section.size() + 1;
  const std::size_t start = k;
  while (k < path.size() && path[k] >= '0' && path[k] <= '9')
    k++;
  return k > start && (k == path.size() || path[k] == '/');
}

struct Row {
  const SpecImpactRow* row;
  std::string root;
  std::map<std::string, SpecImpactVerdictKind> verdicts;

  std::string ownId() const {
    const std::string& c = row->chain;
    const std::size_t at = c.rfind(" > ");
    return at == std::string::npos ? c : c.substr(at + 3);
  }
  bool identified() const {
    return row->kind == kSpecImpactRowKindItem ||
           row->kind == kSpecImpactRowKindRoot;
  }
  std::vector<std::string>
  itemsWith(SpecImpactVerdictKind kind,
            const std::vector<std::string>& order) const {
    std::vector<std::string> out;
    for (const std::string& i : order) {
      auto it = verdicts.find(i);
      if (it != verdicts.end() && it->second == kind)
        out.push_back(i);
    }
    return out;
  }
};

struct Valid {
  const SpecImpactVerdict* verdict;
  SpecImpactVerdictKind kind;
  std::vector<std::string> items;
};

std::optional<SpecImpactVerdictKind> verdictKindOf(const std::string& name) {
  for (SpecImpactVerdictKind k :
       {SpecImpactVerdictKind::Affected, SpecImpactVerdictKind::Needed,
        SpecImpactVerdictKind::Unaffected}) {
    if (name == specImpactVerdictKindName(k))
      return k;
  }
  return std::nullopt;
}

/* A keyed list in insertion order: a key set again keeps its place. */
template <typename V> struct Ordered {
  std::vector<std::pair<std::string, V>> entries;
  V& put(const std::string& key, V value) {
    for (auto& e : entries) {
      if (e.first == key) {
        e.second = std::move(value);
        return e.second;
      }
    }
    entries.emplace_back(key, std::move(value));
    return entries.back().second;
  }
  V* get(const std::string& key) {
    for (auto& e : entries) {
      if (e.first == key)
        return &e.second;
    }
    return nullptr;
  }
};

std::vector<std::string> jsonStrs(const JsonRef& v) {
  std::vector<std::string> out;
  for (std::size_t i = 0; i < jsonArrayLen(v); i++)
    out.push_back(dartText(jsonArrayAt(v, i)));
  return out;
}

} // namespace

const char* specImpactVerdictKindName(SpecImpactVerdictKind kind) {
  switch (kind) {
  case SpecImpactVerdictKind::Affected:
    return "affected";
  case SpecImpactVerdictKind::Needed:
    return "needed";
  case SpecImpactVerdictKind::Unaffected:
    return "unaffected";
  }
  return "";
}

const char* specImpactSetRefusalCodeName(SpecImpactSetRefusalCode code) {
  switch (code) {
  case SpecImpactSetRefusalCode::VerdictsInvalid:
    return "verdictsInvalid";
  case SpecImpactSetRefusalCode::TestsMapInvalid:
    return "testsMapInvalid";
  }
  return "";
}

const char* specImpactFindingCodeName(SpecImpactFindingCode code) {
  switch (code) {
  case SpecImpactFindingCode::MissingVerdict:
    return "missingVerdict";
  case SpecImpactFindingCode::UnknownPath:
    return "unknownPath";
  case SpecImpactFindingCode::InvalidVerdict:
    return "invalidVerdict";
  case SpecImpactFindingCode::UnknownChangeItem:
    return "unknownChangeItem";
  case SpecImpactFindingCode::DuplicateVerdict:
    return "duplicateVerdict";
  case SpecImpactFindingCode::NoChangeItems:
    return "noChangeItems";
  }
  return "";
}

std::string SpecImpactSetRefusal::toJson() const {
  return obj({{"code", q(specImpactSetRefusalCodeName(code))},
              {"message", q(message)}});
}

std::string SpecImpactVerdict::toJson() const {
  Obj o{{"path", q(path)}, {"verdict", q(verdict)}};
  if (changeItems)
    o.emplace_back("changeItems", strs(*changeItems));
  if (reason)
    o.emplace_back("reason", q(*reason));
  return obj(o);
}

SpecImpactVerdicts SpecImpactVerdicts::read(const std::string& text) {
  const auto code = SpecImpactSetRefusalCode::VerdictsInvalid;
  const std::string what = "verdicts";
  JsonRef value = parsed(text, code, what);
  if (value == nullptr || value->type != JsonType::Object)
    refuse(code, what, "the file is no map");
  std::optional<std::vector<std::string>> items =
      stringList(jsonGet(value, "changeItems"));
  if (!items)
    refuse(code, what, "changeItems is no list of strings");
  JsonRef list = jsonGet(value, "verdicts");
  if (list == nullptr || list->type != JsonType::Array)
    refuse(code, what, "verdicts is no list");
  SpecImpactVerdicts out;
  out.changeItems = *items;
  for (std::size_t i = 0; i < list->array.size(); i++) {
    JsonRef e = list->array[i];
    const std::string n = std::to_string(i + 1);
    if (e == nullptr || e->type != JsonType::Object ||
        jsonAsStr(jsonGet(e, "path")) == nullptr ||
        jsonAsStr(jsonGet(e, "verdict")) == nullptr)
      refuse(code, what, "verdict " + n + " has no path or no verdict");
    JsonRef reason = jsonGet(e, "reason");
    if (!isNullish(reason) && reason->type != JsonType::Str)
      refuse(code, what, "verdict " + n + ": reason is no text");
    SpecImpactVerdict v;
    v.path = *jsonAsStr(jsonGet(e, "path"));
    v.verdict = *jsonAsStr(jsonGet(e, "verdict"));
    JsonRef its = jsonGet(e, "changeItems");
    if (!isNullish(its)) {
      std::optional<std::vector<std::string>> l = stringList(its);
      if (!l)
        refuse(code, what,
               "verdict " + n + ": changeItems is no list of strings");
      v.changeItems = *l;
    }
    if (!isNullish(reason))
      v.reason = reason->str;
    out.verdicts.push_back(std::move(v));
  }
  return out;
}

std::string SpecImpactVerdicts::toJson() const {
  std::vector<std::string> vs;
  for (const SpecImpactVerdict& v : verdicts)
    vs.push_back(v.toJson());
  return obj({{"changeItems", strs(changeItems)}, {"verdicts", arr(vs)}});
}

std::vector<SpecImpactTestMapping> readImpactTestsMap(const std::string& text) {
  const auto code = SpecImpactSetRefusalCode::TestsMapInvalid;
  const std::string what = "test mapping";
  JsonRef value = parsed(text, code, what);
  auto invalid = [&](const std::string& why) {
    throw SpecImpactSetRefusal(code, "the test mapping does not read: " + why);
  };
  if (value == nullptr || value->type != JsonType::Object ||
      jsonGet(value, "tests") == nullptr ||
      jsonGet(value, "tests")->type != JsonType::Array)
    invalid("it has no tests list");
  std::vector<SpecImpactTestMapping> out;
  for (const JsonPtr& e : jsonGet(value, "tests")->array) {
    JsonRef s = e == nullptr ? nullptr : jsonGet(e, "sections");
    std::optional<std::vector<std::string>> sections;
    if (s != nullptr && s->type == JsonType::Array)
      sections = stringList(s);
    if (e == nullptr || e->type != JsonType::Object ||
        jsonAsStr(jsonGet(e, "test")) == nullptr || !sections)
      invalid("a test has no name or no list of sections");
    out.push_back({*jsonAsStr(jsonGet(e, "test")), *sections});
  }
  return out;
}

std::string SpecImpactFinding::toJson() const {
  return obj({{"code", q(specImpactFindingCodeName(code))},
              {"path", qo(path)},
              {"changeItems", strs(changeItems)},
              {"message", q(message)}});
}

std::string SpecImpactSet::toJson() const {
  std::vector<std::string> fs;
  for (const SpecImpactFinding& f : findings)
    fs.push_back(f.toJson());
  return obj({{"findings", arr(fs)},
              {"set", data == nullptr ? "null" : specJsonEncode(*data)}});
}

std::string codeSpecsIrDocument(const CodeSpecsArea& area) {
  const std::string& id = area.canonicalId;
  auto lowerOrDigit = [](char c) {
    return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9');
  };
  std::string snake;
  for (std::size_t i = 0; i < id.size();) {
    if (i + 1 < id.size() && lowerOrDigit(id[i]) && id[i + 1] >= 'A' &&
        id[i + 1] <= 'Z') {
      snake += id[i];
      snake += '_';
      snake += id[i + 1];
      i += 2;
    } else {
      snake += id[i];
      i++;
    }
  }
  for (char& c : snake) {
    if (c >= 'A' && c <= 'Z')
      c = static_cast<char>(c - 'A' + 'a');
  }
  return area.code + "_" + snake + ".ir.yaml";
}

SpecImpactSet impactSet(const std::vector<SpecImpactRootWalk>& walk,
                        const SpecImpactVerdicts& verdicts,
                        const CodeSpecsAreaCatalog& catalog,
                        const SpecImpactSetInputs& inputs) {
  std::vector<SpecImpactFinding> findings;
  std::vector<Row> rows;
  for (const SpecImpactRootWalk& w : walk) {
    for (const SpecImpactRow& r : w.rows)
      rows.push_back({&r, w.sectionId, {}});
  }
  std::set<std::string> paths;
  for (const Row& r : rows)
    paths.insert(r.row->path);

  // 1. The verdicts.
  std::vector<std::string> items = verdicts.changeItems;
  if (items.empty()) {
    for (const SpecImpactVerdict& v : verdicts.verdicts) {
      if (!v.changeItems)
        continue;
      for (const std::string& i : *v.changeItems) {
        if (!contains(items, i))
          items.push_back(i);
      }
    }
  }
  if (items.empty())
    findings.push_back({SpecImpactFindingCode::NoChangeItems,
                        std::nullopt,
                        {},
                        "the verdicts judge no change item"});
  std::vector<Valid> valid;
  std::map<std::string, std::set<std::string>> seen;
  for (const SpecImpactVerdict& v : verdicts.verdicts) {
    const std::optional<SpecImpactVerdictKind> kind = verdictKindOf(v.verdict);
    const std::vector<std::string> its = v.changeItems ? *v.changeItems : items;
    bool ok = true;
    if (paths.count(v.path) == 0) {
      findings.push_back({SpecImpactFindingCode::UnknownPath, v.path, its,
                          "the walk holds no section " + v.path});
      ok = false;
    }
    if (!kind) {
      findings.push_back(
          {SpecImpactFindingCode::InvalidVerdict, v.path, its,
           "\"" + v.verdict + "\" is none of affected, needed, unaffected"});
      ok = false;
    }
    std::vector<std::string> unknown;
    for (const std::string& i : its) {
      if (!contains(items, i))
        unknown.push_back(i);
    }
    if (!unknown.empty()) {
      findings.push_back(
          {SpecImpactFindingCode::UnknownChangeItem, v.path, unknown,
           "the verdict on " + v.path + " names " + join(unknown, ", ") +
               ", which the file does not judge"});
      ok = false;
    }
    std::set<std::string>& before = seen[v.path];
    std::vector<std::string> twice;
    for (const std::string& i : its) {
      if (before.count(i) != 0)
        twice.push_back(i);
    }
    before.insert(its.begin(), its.end());
    if (!twice.empty()) {
      findings.push_back(
          {SpecImpactFindingCode::DuplicateVerdict, v.path, twice,
           v.path + " has two verdicts for " + join(twice, ", ")});
      ok = false;
    }
    if (ok)
      valid.push_back({&v, *kind, its});
  }

  std::vector<std::string> missing;
  for (Row& r : rows) {
    std::vector<std::string> lacking;
    for (const std::string& i : items) {
      const Valid* best = nullptr;
      for (const Valid& e : valid) {
        if (!contains(e.items, i) || !covers(e.verdict->path, r.row->path))
          continue;
        if (best == nullptr ||
            e.verdict->path.size() > best->verdict->path.size())
          best = &e;
      }
      if (best == nullptr)
        lacking.push_back(i);
      else
        r.verdicts[i] = best->kind;
    }
    if (lacking.empty())
      continue;
    bool under = false;
    for (const std::string& m : missing) {
      if (covers(m, r.row->path))
        under = true;
    }
    if (under)
      continue;
    missing.push_back(r.row->path);
    findings.push_back(
        {SpecImpactFindingCode::MissingVerdict, r.row->path, lacking,
         r.row->path + " and the sections below it have no verdict for " +
             join(lacking, ", ")});
  }
  if (!findings.empty())
    return {findings, nullptr};

  // 2. Written and relied on.
  const auto A = SpecImpactVerdictKind::Affected;
  const auto N = SpecImpactVerdictKind::Needed;
  std::vector<int> written, relied;
  for (std::size_t k = 0; k < rows.size(); k++) {
    const bool w = !rows[k].itemsWith(A, items).empty();
    if (w)
      written.push_back(static_cast<int>(k));
    else if (!rows[k].itemsWith(N, items).empty())
      relied.push_back(static_cast<int>(k));
  }
  // The scoped rows by path, written first (a later row of a path replaces
  // an earlier one in its place).
  Ordered<int> scoped;
  for (int k : written)
    scoped.put(rows[k].row->path, k);
  for (int k : relied)
    scoped.put(rows[k].row->path, k);
  auto isScoped = [&](const std::string& path) {
    return scoped.get(path) != nullptr;
  };
  auto rowItems = [&](const Row& r) {
    std::vector<std::string> w = r.itemsWith(A, items);
    return w.empty() ? r.itemsWith(N, items) : w;
  };
  auto rowJson = [&](const Row& r) {
    return obj({{"path", q(r.row->path)},
                {"root", q(r.root)},
                {"chain", q(r.row->chain)},
                {"kind", q(r.row->kind)},
                {"routing", q(r.row->routing)},
                {"routingValues", strs(r.row->routingValues)},
                {"changeItems", strs(rowItems(r))}});
  };

  std::map<std::string, int> byPath;
  for (std::size_t k = 0; k < rows.size(); k++)
    byPath[rows[k].row->path] = static_cast<int>(k);
  auto sectionOf = [&](const std::string& path) -> int {
    std::string p = path;
    while (true) {
      auto it = byPath.find(p);
      if (it != byPath.end())
        return it->second;
      const std::size_t slash = p.rfind('/');
      if (slash == std::string::npos || slash == 0)
        return -1;
      p = p.substr(0, slash);
    }
  };

  // 3. Areas.
  std::map<std::string, std::vector<int>> areaRows;
  auto areaHit = [&](const std::string& code, int r) {
    std::vector<int>& list = areaRows[code];
    if (std::find(list.begin(), list.end(), r) == list.end())
      list.push_back(r);
  };
  for (const auto& e : scoped.entries) {
    const Row& r = rows[e.second];
    if (r.row->routing != "feedsCode")
      continue;
    for (const std::string& part : r.row->routingValues) {
      for (const CodeSpecsArea& a : catalog.areas) {
        if (a.part == part)
          areaHit(a.code, e.second);
      }
    }
  }
  std::vector<std::pair<const CodeSpecsExtractEntry*, int>> entryRows;
  if (inputs.extracts) {
    for (const CodeSpecsExtract& x : *inputs.extracts) {
      for (const CodeSpecsExtractEntry& e : x.entries) {
        const int r = sectionOf(e.path);
        if (r < 0)
          continue;
        entryRows.emplace_back(&e, r);
        if (isScoped(rows[r].row->path))
          areaHit(x.area.code, r);
      }
    }
  }

  auto pathsOf = [&](const std::vector<int>& hit,
                     const std::vector<int>& among) {
    std::vector<std::string> out;
    for (int r : among) {
      if (std::find(hit.begin(), hit.end(), r) != hit.end())
        out.push_back(rows[r].row->path);
    }
    return out;
  };
  auto itemsOf = [&](const std::vector<int>& hit) {
    std::vector<std::string> out;
    for (const std::string& i : items) {
      for (int r : hit) {
        if (contains(rowItems(rows[r]), i)) {
          out.push_back(i);
          break;
        }
      }
    }
    return out;
  };

  std::vector<std::string> areas;
  for (const CodeSpecsArea& a : catalog.areas) {
    auto it = areaRows.find(a.code);
    if (it == areaRows.end())
      continue;
    areas.push_back(obj({{"area", q(a.code)},
                         {"part", q(a.part)},
                         {"ir", q("irspecs/" + codeSpecsIrDocument(a))},
                         {"written", strs(pathsOf(it->second, written))},
                         {"reliedOn", strs(pathsOf(it->second, relied))},
                         {"changeItems", strs(itemsOf(it->second))}}));
  }

  // 4. Tests.
  std::vector<std::string> testList;
  Ordered<std::vector<int>> testRows;
  if (inputs.tests) {
    for (const SpecImpactTestMapping& t : *inputs.tests) {
      std::vector<int> hit;
      for (const auto& e : scoped.entries) {
        const Row& r = rows[e.second];
        for (const std::string& s : t.sections) {
          if (covers(s, r.row->path) || (r.identified() && r.ownId() == s)) {
            hit.push_back(e.second);
            break;
          }
        }
      }
      if (hit.empty())
        continue;
      testRows.put(t.test, hit);
      testList.push_back(obj({{"test", q(t.test)},
                              {"written", strs(pathsOf(hit, written))},
                              {"reliedOn", strs(pathsOf(hit, relied))},
                              {"changeItems", strs(itemsOf(hit))}}));
    }
  }

  // 5. Code.
  std::vector<std::string> codeList;
  Ordered<std::vector<int>> codeRows;
  JsonRef declarations = jsonGet(inputs.backlinks, "declarations");
  for (std::size_t n = 0; n < jsonArrayLen(declarations); n++) {
    JsonRef d = jsonArrayAt(declarations, n);
    const std::vector<std::string> tokens = jsonStrs(jsonGet(d, "tokens"));
    std::vector<int> hit;
    auto has = [&hit](int r) {
      return std::find(hit.begin(), hit.end(), r) != hit.end();
    };
    for (const auto& er : entryRows) {
      const int r = er.second;
      if (!isScoped(rows[r].row->path) || has(r))
        continue;
      if (contains(tokens, er.first->sectionId) ||
          (er.first->instanceId && contains(tokens, *er.first->instanceId)))
        hit.push_back(r);
    }
    for (const auto& e : scoped.entries) {
      const Row& r = rows[e.second];
      if (r.identified() && contains(tokens, r.ownId()) && !has(e.second))
        hit.push_back(e.second);
    }
    if (hit.empty())
      continue;
    const std::string place =
        dartText(jsonGet(d, "file")) + ":" + dartText(jsonGet(d, "line"));
    codeRows.put(place, hit);
    codeList.push_back(obj({{"locus", raw(jsonGet(d, "locus"))},
                            {"package", raw(jsonGet(d, "package"))},
                            {"name", raw(jsonGet(d, "name"))},
                            {"file", raw(jsonGet(d, "file"))},
                            {"line", raw(jsonGet(d, "line"))},
                            {"written", strs(pathsOf(hit, written))},
                            {"reliedOn", strs(pathsOf(hit, relied))},
                            {"changeItems", strs(itemsOf(hit))}}));
  }

  // 6. Per change item.
  Obj byItem;
  for (const std::string& i : items) {
    auto has = [&i](const Row& r, SpecImpactVerdictKind k) {
      auto it = r.verdicts.find(i);
      return it != r.verdicts.end() && it->second == k;
    };
    auto touches = [&](const std::vector<int>& hit) {
      for (int r : hit) {
        if (has(rows[r], A) || has(rows[r], N))
          return true;
      }
      return false;
    };
    std::vector<std::string> w, n, ar, ts, cs;
    for (const Row& r : rows) {
      if (has(r, A))
        w.push_back(r.row->path);
    }
    for (const Row& r : rows) {
      if (has(r, N))
        n.push_back(r.row->path);
    }
    for (const CodeSpecsArea& a : catalog.areas) {
      auto it = areaRows.find(a.code);
      if (it != areaRows.end() && touches(it->second))
        ar.push_back(a.code);
    }
    for (const auto& e : testRows.entries) {
      if (touches(e.second))
        ts.push_back(e.first);
    }
    for (const auto& e : codeRows.entries) {
      if (touches(e.second))
        cs.push_back(e.first);
    }
    byItem.emplace_back(i, obj({{"written", strs(w)},
                                {"reliedOn", strs(n)},
                                {"areas", strs(ar)},
                                {"tests", strs(ts)},
                                {"code", strs(cs)}}));
  }

  // 7. The size measure.
  std::vector<std::string> subtrees;
  for (const Valid& v : valid) {
    if (v.kind == A && !contains(subtrees, v.verdict->path))
      subtrees.push_back(v.verdict->path);
  }
  std::set<std::string> absent;
  for (const SpecImpactRootWalk& w : walk) {
    if (!w.present)
      absent.insert(w.sectionId);
  }
  std::vector<std::string> documents;
  for (int k : written) {
    if (!contains(documents, rows[k].root))
      documents.push_back(rows[k].root);
  }
  std::vector<std::string> newDocuments;
  for (const std::string& d : documents) {
    if (absent.count(d) != 0)
      newDocuments.push_back(d);
  }
  std::vector<std::string> notes;
  if (!inputs.extracts)
    notes.push_back(
        "no CodeSpecs extracts: the areas come from the walk's routing only");
  if (!inputs.tests)
    notes.push_back("no test mapping: the tests are left empty");
  if (isNullish(inputs.backlinks))
    notes.push_back("no back-link index: the code is left empty");

  std::vector<std::string> writtenJson, reliedJson;
  for (int k : written)
    writtenJson.push_back(rowJson(rows[k]));
  for (int k : relied)
    reliedJson.push_back(rowJson(rows[k]));
  const std::string text =
      obj({{"format", q(kImpactSetFormat)},
           {"formatVersion", std::to_string(kImpactSetFormatVersion)},
           {"product", qo(inputs.product)},
           {"version", qo(inputs.version)},
           {"changeItems", strs(items)},
           {"written", arr(writtenJson)},
           {"reliedOn", arr(reliedJson)},
           {"areas", arr(areas)},
           {"tests", arr(testList)},
           {"code", arr(codeList)},
           {"byChangeItem", obj(byItem)},
           {"measure", obj({{"subtrees", std::to_string(subtrees.size())},
                            {"subtreePaths", strs(subtrees)},
                            {"sections", std::to_string(written.size())},
                            {"documents", strs(documents)},
                            {"newDocuments", strs(newDocuments)}})},
           {"notes", strs(notes)}});
  std::string err;
  JsonPtr data = jsonParse(text, &err);
  if (data == nullptr)
    throw std::logic_error("impactSet: " + err + ": " + text);
  return {{}, data};
}

std::string
impactEvaluationMarkdown(const SpecImpactVerdicts& verdicts,
                         const SpecImpactSet& set,
                         const std::optional<std::string>& product,
                         const std::optional<std::string>& version) {
  auto cell = [](const std::string& s) {
    std::string out;
    for (char c : s) {
      if (c == '|')
        out += "\\|";
      else if (c == '\n')
        out += ' ';
      else
        out += c;
    }
    return out;
  };
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# Impact Evaluation");
  w("");
  w("Generated from `impact/verdicts.yaml`; edit the verdicts, not this "
    "part. The evaluation of record follows it.");
  w("");
  if (product || version) {
    std::string line =
        "Release: " + product.value_or("") + " " + version.value_or("");
    while (!line.empty() && (line.back() == ' ' || line.back() == '\t' ||
                             line.back() == '\n' || line.back() == '\r'))
      line.pop_back();
    w(line);
  }
  const JsonRef& data = set.data;
  const std::vector<std::string> items =
      isNullish(data) ? verdicts.changeItems
                      : jsonStrs(jsonGet(data, "changeItems"));
  w("Change items: " + (items.empty() ? std::string("-") : join(items, ", ")));
  w("");
  w("## Verdicts");
  w("");
  w("| Path | Verdict | Change items | Reason |");
  w("| --- | --- | --- | --- |");
  for (const SpecImpactVerdict& v : verdicts.verdicts) {
    w(specMarkdownTableRow({"`" + cell(v.path) + "`", cell(v.verdict),
                            join(v.changeItems ? *v.changeItems : items, ", "),
                            cell(v.reason.value_or(""))}));
  }
  if (isNullish(data)) {
    w("");
    w("## Findings");
    w("");
    w("The impact set is not written until these are resolved.");
    w("");
    for (const SpecImpactFinding& f : set.findings)
      w(std::string("- `") + specImpactFindingCodeName(f.code) +
        "`: " + f.message);
    return b;
  }
  JsonRef byItem = jsonGet(data, "byChangeItem");
  w("");
  w("## Per Change Item");
  for (const std::string& i : items) {
    JsonRef e = jsonGet(byItem, i);
    auto n = [&e](const std::string& k) {
      return std::to_string(jsonArrayLen(jsonGet(e, k)));
    };
    auto list = [&e](const std::string& k) {
      std::vector<std::string> l = jsonStrs(jsonGet(e, k));
      return l.empty() ? std::string("-") : join(l, ", ");
    };
    w("");
    w("### " + i);
    w("");
    w("- Written: " + n("written") + " section(s)");
    w("- Relied on: " + n("reliedOn") + " section(s)");
    w("- CodeSpecs areas: " + list("areas"));
    w("- Tests: " + list("tests"));
    w("- Code: " + list("code"));
  }
  JsonRef measure = jsonGet(data, "measure");
  auto names = [&measure](const std::string& k) {
    std::vector<std::string> l = jsonStrs(jsonGet(measure, k));
    return l.empty() ? std::string("none") : join(l, ", ");
  };
  w("");
  w("## Size Measure");
  w("");
  w("- Subtrees written: " + dartText(jsonGet(measure, "subtrees")) +
    " (the `affected` verdicts)");
  w("- Sections written: " + dartText(jsonGet(measure, "sections")));
  w("- Documents written: " + names("documents"));
  w("- New documents: " + names("newDocuments"));
  const std::vector<std::string> notes = jsonStrs(jsonGet(data, "notes"));
  if (!notes.empty()) {
    w("");
    w("## Notes");
    w("");
    for (const std::string& note : notes)
      w("- " + note);
  }
  return b;
}

} // namespace som
