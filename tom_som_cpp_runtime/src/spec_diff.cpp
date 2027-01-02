/* spec_diff — see include/spec_diff.hpp. */
#include "spec_diff.hpp"

#include <algorithm>
#include <functional>
#include <memory>
#include <set>
#include <tuple>

#include "spec_change_marks.hpp"
#include "spec_embedded.hpp"
#include "spec_reflection.hpp"
#include "spec_review_annotations.hpp"
#include "spec_version_compare.hpp"

namespace som {

namespace {

bool under(const std::string& p, const std::string& prefix) {
  return p == prefix || p.compare(0, prefix.size() + 1, prefix + "/") == 0;
}

JsonRef jsonString(const std::string& s) {
  auto j = std::make_shared<Json>(JsonType::Str);
  j->str = s;
  return j;
}

JsonRef optString(const std::optional<std::string>& s) {
  return s ? jsonString(*s) : nullptr;
}

bool isNullJson(const JsonRef& v) {
  return v == nullptr || v->type == JsonType::Null;
}

SpecDiffChangeKind diffKindOf(SpecVersionChangeKind k) {
  switch (k) {
  case SpecVersionChangeKind::Added:
    return SpecDiffChangeKind::Added;
  case SpecVersionChangeKind::Removed:
    return SpecDiffChangeKind::Removed;
  case SpecVersionChangeKind::Changed:
    return SpecDiffChangeKind::Changed;
  }
  return SpecDiffChangeKind::Changed;
}

/* A copy of `doc` with every text read as `marks` says. */
SpecDocument resolved(const SpecDocument& doc, SpecDiffMarks marks) {
  SpecDocument copy;
  copy.loadJson(doc.toJson());
  if (marks == SpecDiffMarks::Keep)
    return copy;
  const bool accept = marks == SpecDiffMarks::Accept;
  auto read = [accept](const std::string& v) {
    return v.find('{') != std::string::npos || v.find('>') != std::string::npos
               ? applyInlineMarksText(removeAnnotationBlocksText(v), accept)
               : v;
  };
  for (const std::string& p : copy.contentPaths())
    copy.setContent(p, read(copy.content(p)));
  for (const std::string& p : copy.formPaths()) {
    for (const std::string& f : copy.formFieldNames(p))
      copy.setFormField(p, f, read(copy.formField(p, f)));
  }
  for (const std::string& p : copy.headlinePaths())
    copy.setHeadline(p, read(copy.headline(p)));
  return copy;
}

/* The heading change ids of `section` in `d`, nullopt when none. */
std::optional<std::vector<std::string>> idsOf(const SpecDocument& d,
                                              const std::string& section) {
  std::optional<std::vector<std::string>> v = d.changes(section);
  if (!v || v->empty())
    return std::nullopt;
  return v;
}

/* One value of an item's subtree: its kind, path, field and text. */
struct SubValue {
  SpecVersionValueKind what;
  std::string path;
  std::optional<std::string> field;
  std::string value;
};

/* The values under `oldItem` of `a` compared with those under `newItem` of
 * `b` by their place inside the item, each change given to `emit` at its
 * later path (the earlier one for a removal) with its section. */
void subtree(
    const SpecDocument& a, const std::string& oldItem, const SpecDocument& b,
    const std::string& newItem,
    const std::function<void(const SpecVersionChange&, const std::string&,
                             const std::string&)>& emit) {
  auto values = [](const SpecDocument& d, const std::string& item) {
    std::map<std::string, SubValue> m;
    auto rel = [&item](const std::string& p) { return p.substr(item.size()); };
    for (const std::string& p : d.contentPaths()) {
      if (!under(p, item))
        continue;
      const std::string v = d.content(p);
      if (v.empty())
        continue;
      m["c" + rel(p)] = {SpecVersionValueKind::Content, p, std::nullopt, v};
    }
    for (const std::string& p : d.formPaths()) {
      if (!under(p, item))
        continue;
      for (const std::string& f : d.formFieldNames(p)) {
        const std::string v = d.formField(p, f);
        if (v.empty())
          continue;
        m["f" + rel(p) + std::string(1, '\0') + f] = {
            SpecVersionValueKind::FormField, p, f, v};
      }
    }
    for (const std::string& p : d.headlinePaths()) {
      if (!under(p, item))
        continue;
      const std::string v = d.headline(p);
      if (v.empty())
        continue;
      m["h" + rel(p)] = {SpecVersionValueKind::Headline, p,
                         std::string("@headline"), v};
    }
    for (const std::string& p : d.codeSpecPaths()) {
      if (!under(p, item))
        continue;
      const std::string v = d.codeSpec(p);
      if (v.empty())
        continue;
      m["s" + rel(p)] = {SpecVersionValueKind::CodeSpec, p,
                         std::string("@codeSpec"), v};
    }
    for (const std::string& p : d.unitsPaths()) {
      if (!under(p, item))
        continue;
      const std::string v = d.units(p);
      if (v.empty())
        continue;
      m["u" + rel(p)] = {SpecVersionValueKind::Units, p, std::string("@units"),
                         v};
    }
    return m;
  };

  const std::map<std::string, SubValue> before = values(a, oldItem);
  const std::map<std::string, SubValue> after = values(b, newItem);
  std::set<std::string> keys;
  for (const auto& kv : before)
    keys.insert(kv.first);
  for (const auto& kv : after)
    keys.insert(kv.first);
  for (const std::string& k : keys) {
    auto xi = before.find(k);
    auto yi = after.find(k);
    const SubValue* x = xi == before.end() ? nullptr : &xi->second;
    const SubValue* y = yi == after.end() ? nullptr : &yi->second;
    if (x != nullptr && y != nullptr && x->value == y->value)
      continue;
    const SpecVersionChangeKind kind =
        x == nullptr   ? SpecVersionChangeKind::Added
        : y == nullptr ? SpecVersionChangeKind::Removed
                       : SpecVersionChangeKind::Changed;
    const SubValue& one = y != nullptr ? *y : *x;
    const std::string at = one.path;
    const std::string section = specChangeSectionOf(at);
    SpecVersionChange c;
    c.kind = kind;
    c.what = one.what;
    c.path = at;
    if (x != nullptr) {
      c.fromPath = x->path;
      c.oldValue = x->value;
    }
    c.field = one.field;
    c.section = section;
    if (y != nullptr)
      c.newValue = y->value;
    const bool own = one.what == SpecVersionValueKind::Headline ||
                     one.what == SpecVersionValueKind::CodeSpec ||
                     one.what == SpecVersionValueKind::Units;
    emit(c, at, own ? at : section);
  }
}

/* The changes of `b` against `a`, one document's two versions. */
std::vector<SpecDiffChange> diffDocument(const SpecModel& model,
                                         const SpecDocument& a,
                                         const SpecDocument& b,
                                         const SpecSchemaResolver* schemas) {
  const SpecVersionComparison cmp =
      compareSpecVersions(a, b, &model, SpecCompareView::Raw, schemas);

  std::vector<SpecDiffChange> out;
  auto value = [&](const SpecVersionChange& c,
                   const std::optional<std::string>& at,
                   const std::optional<std::string>& section) {
    const std::string p = at.value_or(c.path);
    const std::string s = section.value_or(c.section);
    const bool removed = c.kind == SpecVersionChangeKind::Removed;
    const std::optional<std::vector<std::string>> changeIds =
        idsOf(removed ? a : b, s);
    if (c.embedded && !c.embedded->empty()) {
      for (const SpecEmbeddedChange& e : *c.embedded) {
        SpecDiffChange d;
        d.path = p;
        d.kind = diffKindOf(e.kind);
        d.section = s;
        d.field = e.key ? "#" + *e.key + e.pointer : e.pointer;
        d.oldValue = e.oldValue;
        d.newValue = e.newValue;
        d.changeIds = changeIds;
        out.push_back(std::move(d));
      }
      return;
    }
    const bool text = c.what == SpecVersionValueKind::Content ||
                      c.what == SpecVersionValueKind::FormField ||
                      c.what == SpecVersionValueKind::Headline;
    SpecDiffChange d;
    d.path = p;
    d.kind = diffKindOf(c.kind);
    d.section = s;
    d.field = c.field;
    d.oldValue = optString(c.oldValue);
    d.newValue = optString(c.newValue);
    if (text && c.kind == SpecVersionChangeKind::Changed && c.oldValue &&
        c.newValue)
      d.textDiff = markChangeText(*c.oldValue, *c.newValue).text;
    d.changeIds = changeIds;
    out.push_back(std::move(d));
  };

  // Items of one side only whose stored section id the other side holds
  // elsewhere: moved to another list.
  std::map<std::string, const SpecVersionChange*> added, removed;
  std::set<std::string> addedTwice, removedTwice;
  auto storedId =
      [&](const SpecVersionChange& c) -> std::optional<std::string> {
    const std::string* id = c.kind == SpecVersionChangeKind::Added
                                ? b.itemSectionIdOpt(c.path)
                                : a.itemSectionIdOpt(c.path);
    if (id == nullptr || id->empty())
      return std::nullopt;
    return *id;
  };
  for (const SpecVersionChange& c : cmp.changes) {
    if (c.what != SpecVersionValueKind::Item)
      continue;
    std::optional<std::string> id = storedId(c);
    if (!id)
      continue;
    const bool isAdded = c.kind == SpecVersionChangeKind::Added;
    auto& map = isAdded ? added : removed;
    auto& twice = isAdded ? addedTwice : removedTwice;
    if (map.count(*id))
      twice.insert(*id);
    map[*id] = &c;
  }
  std::set<std::string> crossMoved;
  for (const auto& kv : added) {
    if (removed.count(kv.first) && !addedTwice.count(kv.first) &&
        !removedTwice.count(kv.first))
      crossMoved.insert(kv.first);
  }

  for (const SpecVersionChange& c : cmp.changes) {
    switch (c.what) {
    case SpecVersionValueKind::Order:
      continue;
    case SpecVersionValueKind::Item: {
      std::optional<std::string> id = storedId(c);
      if (id && crossMoved.count(*id)) {
        if (c.kind == SpecVersionChangeKind::Removed)
          continue;
        const std::string old = removed[*id]->path;
        SpecDiffChange d;
        d.path = c.path;
        d.kind = SpecDiffChangeKind::Moved;
        d.section = c.path;
        d.from = old;
        d.to = c.path;
        d.changeIds = idsOf(b, c.path);
        out.push_back(std::move(d));
        subtree(a, old, b, c.path,
                [&](const SpecVersionChange& vc, const std::string& at,
                    const std::string& section) { value(vc, at, section); });
        continue;
      }
      SpecDiffChange d;
      d.path = c.path;
      d.kind = diffKindOf(c.kind);
      d.section = c.section;
      d.changeIds =
          idsOf(c.kind == SpecVersionChangeKind::Removed ? a : b, c.section);
      out.push_back(std::move(d));
      continue;
    }
    case SpecVersionValueKind::ItemId: {
      SpecDiffChange d;
      d.path = c.path;
      d.kind = SpecDiffChangeKind::Changed;
      d.section = c.section;
      d.field = "@sectionId";
      d.oldValue = optString(c.oldValue);
      d.newValue = optString(c.newValue);
      d.changeIds = idsOf(b, c.section);
      out.push_back(std::move(d));
      continue;
    }
    default:
      value(c, std::nullopt, std::nullopt);
    }
  }

  // Items standing at another path in the same list; an item moved only
  // because the item holding it moved is not listed again.
  const std::map<std::string, std::string>& renamed = cmp.renamed;
  for (const auto& kv : renamed) {
    const std::string& o = kv.first;
    const std::string& n = kv.second;
    if (o == n)
      continue;
    const std::string* parent = nullptr;
    for (const auto& k : renamed) {
      if (k.first != o &&
          o.compare(0, k.first.size() + 1, k.first + "/") == 0 &&
          (parent == nullptr || k.first.size() > parent->size()))
        parent = &k.first;
    }
    if (parent != nullptr &&
        renamed.at(*parent) + o.substr(parent->size()) == n)
      continue;
    SpecDiffChange d;
    d.path = n;
    d.kind = SpecDiffChangeKind::Moved;
    d.section = n;
    d.from = o;
    d.to = n;
    d.changeIds = idsOf(b, n);
    out.push_back(std::move(d));
  }

  // By path; on the same path in the order they were found.
  std::stable_sort(out.begin(), out.end(),
                   [](const SpecDiffChange& x, const SpecDiffChange& y) {
                     return x.path < y.path;
                   });
  return out;
}

std::string describe(const SpecDiffChange& c) {
  const std::string where =
      c.field ? "`" + c.path + "` `" + *c.field + "`" : "`" + c.path + "`";
  if (c.kind == SpecDiffChangeKind::Moved)
    return "**moved** `" + c.from.value_or("null") + "` \xE2\x86\x92 `" +
           c.to.value_or("null") + "`";
  return std::string("**") + specDiffChangeKindName(c.kind) + "** " + where;
}

std::vector<std::string> splitLines(const std::string& text) {
  std::vector<std::string> out;
  std::size_t start = 0;
  while (true) {
    const std::size_t nl = text.find('\n', start);
    if (nl == std::string::npos) {
      out.push_back(text.substr(start));
      return out;
    }
    out.push_back(text.substr(start, nl - start));
    start = nl + 1;
  }
}

std::string trimRight(const std::string& s) {
  std::size_t end = s.size();
  while (end > 0 && (s[end - 1] == ' ' || s[end - 1] == '\t' ||
                     s[end - 1] == '\n' || s[end - 1] == '\r'))
    end--;
  return s.substr(0, end);
}

/* A value under a change: one line inline, several lines fenced. */
std::string valueLine(const std::string& label, const JsonRef& value) {
  const std::string text = value->type == JsonType::Str
                               ? value->str
                               : trimRight(writeEmbeddedYaml(value));
  if (text.find('\n') == std::string::npos)
    return "  - " + label + ": " + text;
  std::size_t longest = 0;
  const std::vector<std::string> lines = splitLines(text);
  for (const std::string& line : lines) {
    std::size_t i = 0;
    while (i < line.size() && (line[i] == ' ' || line[i] == '\t'))
      i++;
    std::size_t n = 0;
    while (i + n < line.size() && line[i + n] == '`')
      n++;
    if (n > longest)
      longest = n;
  }
  const std::string fence(longest + 1 < 3 ? 3 : longest + 1, '`');
  std::string body;
  for (std::size_t i = 0; i < lines.size(); i++)
    body += (i == 0 ? "" : "\n") + (lines[i].empty() ? "" : "    " + lines[i]);
  return "  - " + label + ":\n\n    " + fence + "text\n" + body + "\n    " +
         fence;
}

} // namespace

const char* specDiffMarksName(SpecDiffMarks marks) {
  switch (marks) {
  case SpecDiffMarks::Accept:
    return "accept";
  case SpecDiffMarks::Reject:
    return "reject";
  case SpecDiffMarks::Keep:
    return "keep";
  }
  return "accept";
}

std::optional<SpecDiffMarks> specDiffMarksByName(const std::string& name) {
  if (name == "accept")
    return SpecDiffMarks::Accept;
  if (name == "reject")
    return SpecDiffMarks::Reject;
  if (name == "keep")
    return SpecDiffMarks::Keep;
  return std::nullopt;
}

const char* specDiffChangeKindName(SpecDiffChangeKind kind) {
  switch (kind) {
  case SpecDiffChangeKind::Added:
    return "added";
  case SpecDiffChangeKind::Removed:
    return "removed";
  case SpecDiffChangeKind::Moved:
    return "moved";
  case SpecDiffChangeKind::Changed:
    return "changed";
  }
  return "changed";
}

const char* specDiffRefusalCodeName(SpecDiffRefusalCode code) {
  return code == SpecDiffRefusalCode::FromDocuments ? "fromDocuments"
                                                    : "toDocuments";
}

std::string SpecDiffRefusal::toJson() const {
  return std::string("{\"code\":\"") + specDiffRefusalCodeName(code) +
         "\",\"set\":" + set.value_or("null") +
         ",\"message\":" + jsonEncodeStr(message) + "}";
}

std::string SpecDiffChange::toJson() const {
  std::string out = "{\"path\":" + jsonEncodeStr(path) + ",\"kind\":\"" +
                    specDiffChangeKindName(kind) + "\"";
  if (field)
    out += ",\"field\":" + jsonEncodeStr(*field);
  if (from)
    out += ",\"from\":" + jsonEncodeStr(*from);
  if (to)
    out += ",\"to\":" + jsonEncodeStr(*to);
  if (!isNullJson(oldValue))
    out += ",\"old\":" + specJsonEncode(*oldValue);
  if (!isNullJson(newValue))
    out += ",\"new\":" + specJsonEncode(*newValue);
  if (textDiff)
    out += ",\"textDiff\":" + jsonEncodeStr(*textDiff);
  if (changeIds) {
    out += ",\"changeIds\":[";
    for (std::size_t i = 0; i < changeIds->size(); i++)
      out += (i == 0 ? "" : ",") + jsonEncodeStr((*changeIds)[i]);
    out += "]";
  }
  return out + "}";
}

std::string SpecDiffDocument::toJson() const {
  std::string out = "{\"document\":" + jsonEncodeStr(document) +
                    ",\"root\":" + jsonEncodeStr(root) + ",\"changes\":[";
  for (std::size_t i = 0; i < changes.size(); i++)
    out += (i == 0 ? "" : ",") + changes[i].toJson();
  return out + "]}";
}

std::vector<std::pair<std::string, int>> SpecDiff::counts() const {
  std::vector<std::pair<std::string, int>> c = {
      {"added", 0}, {"removed", 0}, {"moved", 0}, {"changed", 0}};
  int total = 0;
  for (const SpecDiffDocument& d : documents) {
    for (const SpecDiffChange& ch : d.changes) {
      c[static_cast<std::size_t>(ch.kind)].second++;
      total++;
    }
  }
  c.emplace_back("total", total);
  return c;
}

bool SpecDiff::isEmpty() const {
  for (const SpecDiffDocument& d : documents) {
    if (!d.changes.empty())
      return false;
  }
  return true;
}

std::string SpecDiff::toJson() const {
  std::string out = "{\"from\":" + jsonEncodeStr(from) +
                    ",\"to\":" + jsonEncodeStr(to) + ",\"documents\":[";
  for (std::size_t i = 0; i < documents.size(); i++)
    out += (i == 0 ? "" : ",") + documents[i].toJson();
  out += "],\"counts\":{";
  bool first = true;
  for (const auto& kv : counts()) {
    out += (first ? "" : ",") + jsonEncodeStr(kv.first) + ":" +
           std::to_string(kv.second);
    first = false;
  }
  return out + "}}";
}

SpecDiff specDiff(const SpecModel& model,
                  const std::vector<SpecNamedDocument>& from,
                  const std::vector<SpecNamedDocument>& to,
                  const std::string& fromLabel, const std::string& toLabel,
                  SpecDiffMarks marks, const std::optional<std::string>& path,
                  const SpecSchemaResolver* schemas) {
  auto assemble = [&](const std::vector<SpecNamedDocument>& docs,
                      SpecDiffRefusalCode code) {
    try {
      return SpecDocumentSet::fromFragments(model, docs);
    } catch (const SpecDocumentSetError& e) {
      throw SpecDiffRefusal(code,
                            "the " +
                                (code == SpecDiffRefusalCode::FromDocuments
                                     ? fromLabel
                                     : toLabel) +
                                " documents do not form a set: " + e.message,
                            e.toJson());
    }
  };

  const SpecDocumentSet fromSet =
      assemble(from, SpecDiffRefusalCode::FromDocuments);
  const SpecDocumentSet toSet = assemble(to, SpecDiffRefusalCode::ToDocuments);
  const SpecDocument empty;
  struct Pair {
    std::string name;
    std::string root;
    const SpecDocument* before;
    const SpecDocument* after;
  };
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

  SpecDiff result;
  result.from = fromLabel;
  result.to = toLabel;
  for (const Pair& p : pairs) {
    const SpecDocument a = resolved(*p.before, marks);
    const SpecDocument b = resolved(*p.after, marks);
    std::vector<SpecDiffChange> changes = diffDocument(model, a, b, schemas);
    SpecDiffDocument doc;
    doc.document = p.name;
    doc.root = SpecReflection::rootSegment(model.rootByType(p.root));
    if (!path) {
      doc.changes = std::move(changes);
    } else {
      for (SpecDiffChange& c : changes) {
        if (under(c.path, *path) || (c.from && under(*c.from, *path)))
          doc.changes.push_back(std::move(c));
      }
    }
    result.documents.push_back(std::move(doc));
  }
  return result;
}

std::string specDiffMarkdown(const SpecDiff& diff) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  std::map<std::string, int> counts;
  for (const auto& kv : diff.counts())
    counts[kv.first] = kv.second;
  w("# Specification Diff");
  w("");
  w("From: " + diff.from);
  w("To: " + diff.to);
  w("Summary: " + std::to_string(counts["total"]) +
    " change(s): " + std::to_string(counts["added"]) + " added, " +
    std::to_string(counts["removed"]) + " removed, " +
    std::to_string(counts["moved"]) + " moved, " +
    std::to_string(counts["changed"]) + " changed");
  for (const SpecDiffDocument& d : diff.documents) {
    w("");
    w("## " + d.document + " (" + d.root + ")");
    w("");
    if (d.changes.empty()) {
      w("No change.");
      continue;
    }
    // The sections in the order they first appear.
    std::vector<std::string> order;
    std::map<std::string, std::vector<const SpecDiffChange*>> sections;
    for (const SpecDiffChange& c : d.changes) {
      auto it = sections.find(c.section);
      if (it == sections.end()) {
        order.push_back(c.section);
        it = sections.emplace(c.section, std::vector<const SpecDiffChange*>())
                 .first;
      }
      it->second.push_back(&c);
    }
    bool first = true;
    for (const std::string& section : order) {
      const std::vector<const SpecDiffChange*>& changes = sections[section];
      if (!first)
        w("");
      first = false;
      w("### `" + section + "`");
      const std::optional<std::vector<std::string>>& ids =
          changes.front()->changeIds;
      if (ids) {
        std::string joined;
        for (std::size_t i = 0; i < ids->size(); i++)
          joined += (i == 0 ? "" : ", ") + (*ids)[i];
        w("");
        w("Change ids: " + joined);
      }
      for (const SpecDiffChange* c : changes) {
        w("");
        w("- " + describe(*c));
        if (!isNullJson(c->oldValue))
          w(valueLine("Old", c->oldValue));
        if (!isNullJson(c->newValue))
          w(valueLine("New", c->newValue));
        if (c->textDiff)
          w(valueLine("Diff", jsonString(*c->textDiff)));
      }
    }
  }
  return b;
}

} // namespace som
