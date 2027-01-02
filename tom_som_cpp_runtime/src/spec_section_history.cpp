/* spec_section_history — one section's history through a release, read from
 * its round change reports. A port of the Dart reference
 * `release/spec_section_history.dart`. */
#include "spec_section_history.hpp"

#include <algorithm>
#include <regex>
#include <set>

#include "spec_embedded.hpp"
#include "spec_markdown_table.hpp"
#include "spec_review_annotations.hpp"
#include "spec_round_end.hpp"
#include "spec_round_end_internal.hpp"

namespace som {

const char*
specSectionHistoryRefusalCodeName(SpecSectionHistoryRefusalCode code) {
  switch (code) {
  case SpecSectionHistoryRefusalCode::ReportInvalid:
    return "reportInvalid";
  case SpecSectionHistoryRefusalCode::NotRound:
    return "notRound";
  case SpecSectionHistoryRefusalCode::MixedReleases:
    return "mixedReleases";
  }
  return "";
}

std::string SpecSectionHistoryRefusal::toJson() const {
  return "{\"code\":" + jsonEncodeStr(specSectionHistoryRefusalCodeName(code)) +
         ",\"concerns\":" + (concerns ? jsonEncodeStr(*concerns) : "null") +
         ",\"message\":" + jsonEncodeStr(what()) + "}";
}

static JsonPtr reportSectionJson(const SpecChangeReportSection& s) {
  JsonPtr o = rj::obj();
  rj::put(o, "number", rj::integer(s.number));
  rj::put(o, "document", rj::str(s.document));
  rj::put(o, "path", rj::str(s.path));
  rj::put(o, "chain", rj::str(s.chain));
  rj::put(o, "start", rj::optStr(s.start));
  rj::put(o, "now", rj::optStr(s.now));
  return o;
}

std::string SpecChangeReportSection::toJson() const {
  return rj::encode(reportSectionJson(*this));
}

/* ---- SpecChangeReport ---------------------------------------------------- */

std::string SpecChangeReport::kind() const {
  return rj::optStrAt(data, "kind").value_or("");
}
std::string SpecChangeReport::product() const {
  return rj::optStrAt(data, "product").value_or("");
}
std::string SpecChangeReport::version() const {
  return rj::optStrAt(data, "version").value_or("");
}
std::optional<std::string> SpecChangeReport::round() const {
  return rj::optStrAt(data, "round");
}
std::optional<std::string> SpecChangeReport::step() const {
  return rj::optStrAt(data, "step");
}
std::optional<std::string> SpecChangeReport::fromCommit() const {
  return rj::optStrAt(data, "fromCommit");
}
std::optional<std::string> SpecChangeReport::toCommit() const {
  return rj::optStrAt(data, "toCommit");
}

static std::vector<JsonRef> listAt(const JsonRef& data,
                                   const std::string& key) {
  std::vector<JsonRef> out;
  JsonRef l = jsonGet(data, key);
  for (std::size_t i = 0; i < jsonArrayLen(l); i++)
    out.push_back(jsonArrayAt(l, i));
  return out;
}

std::vector<JsonRef> SpecChangeReport::changes() const {
  return listAt(data, "changes");
}

std::vector<JsonRef> SpecChangeReport::planningWrites() const {
  return listAt(data, "planningWrites");
}

SpecChangeReport SpecChangeReport::read(const std::string& markdown,
                                        const std::string& name,
                                        const SpecSchemaResolver* schemas) {
  auto invalid = [&name](const std::string& why) {
    return SpecSectionHistoryRefusal(
        SpecSectionHistoryRefusalCode::ReportInvalid, name + ": " + why, name);
  };
  static const std::regex fenceRe("^(`{3,})([A-Za-z]*)$");
  static const std::regex sectionRe("^### <!--\\[CS-([0-9]+)\\]--> (.*)$");
  static const std::regex partRe("^#### <!--\\[(START|NOW)-[0-9]+\\]-->");
  const std::vector<std::string> lines = rj::split(markdown, '\n');

  std::optional<std::string> yaml;
  bool inChanges = false;
  std::vector<SpecChangeReportSection> sections;
  bool cs = false;
  std::string csNumber, csTitle;
  std::optional<std::string> document, path, start, now, part;
  auto finish = [&]() {
    if (!cs)
      return;
    if (!document || !path)
      throw invalid("CS-" + csNumber + " names no Document or Path");
    const std::string prefix = *document + ": ";
    SpecChangeReportSection s;
    s.number = std::stoi(csNumber);
    s.document = *document;
    s.path = *path;
    s.chain = rj::startsWith(csTitle, prefix) ? csTitle.substr(prefix.size())
                                              : csTitle;
    s.start = start;
    s.now = now;
    sections.push_back(std::move(s));
    cs = false;
    document = path = start = now = part = std::nullopt;
  };

  for (std::size_t k = 0; k < lines.size(); k++) {
    const std::string& line = lines[k];
    std::smatch m;
    if (std::regex_match(line, m, fenceRe)) {
      const std::string fence = m[1].str();
      std::size_t close = k + 1;
      while (close < lines.size() && lines[close] != fence)
        close++;
      if (close >= lines.size())
        throw invalid("the fenced block at line " + std::to_string(k + 1) +
                      " is not closed");
      std::vector<std::string> inner(lines.begin() + k + 1,
                                     lines.begin() + close);
      const std::string text = rj::join(inner, "\n");
      if (cs && part == std::optional<std::string>("START")) {
        start = text;
      } else if (cs && part == std::optional<std::string>("NOW")) {
        now = text;
      } else if (inChanges) {
        if (!yaml)
          yaml = text;
      }
      part = std::nullopt;
      k = close;
      continue;
    }
    if (rj::startsWith(line, "## <!--[CHANGES]-->")) {
      finish();
      inChanges = true;
      continue;
    }
    if (std::regex_match(line, m, sectionRe)) {
      finish();
      cs = true;
      csNumber = m[1].str();
      csTitle = m[2].str();
      continue;
    }
    if (std::regex_search(line, m, partRe,
                          std::regex_constants::match_continuous)) {
      part = m[1].str();
      continue;
    }
    if (rj::startsWith(line, "#")) {
      finish();
      inChanges = false;
      continue;
    }
    if (!cs)
      continue;
    if (rj::startsWith(line, "Document: "))
      document = line.substr(10);
    else if (rj::startsWith(line, "Path: "))
      path = line.substr(6);
  }
  finish();

  if (!yaml)
    throw invalid("it has no CHANGES section with a block");
  SpecEmbeddedParse parsed = parseEmbeddedYaml(*yaml);
  if (!parsed.errors.empty() || parsed.value == nullptr ||
      parsed.value->type != JsonType::Object)
    throw invalid("its CHANGES block does not read as a YAML map");
  const SpecSchemaResolver fallback;
  const SpecSchemaResolver& resolver = schemas ? *schemas : fallback;
  SpecResolvedSchemaRef schema = resolver.resolve(kChangeReportSchemaId);
  if (!schema)
    throw invalid(std::string("the schema ") + kChangeReportSchemaId +
                  " is not found");
  SpecJsonSchemaChecker checker(resolver);
  SpecJsonSchemaResult result =
      checker.check(parsed.value, *schema, kChangeReportSchemaId);
  if (!result.errors.empty()) {
    const SpecJsonSchemaError& e = result.errors.front();
    throw invalid("its CHANGES block fails change-report/1.1 at " +
                  (e.path.empty() ? std::string("/") : e.path) + ": " +
                  e.message);
  }
  return SpecChangeReport(name, parsed.value, std::move(sections));
}

/* ---- rounds and histories ------------------------------------------------ */

std::vector<std::string> SpecSectionRound::changeItems() const {
  std::vector<std::string> items;
  for (const JsonRef& c : changes) {
    JsonRef l = jsonGet(c, "changeItems");
    for (std::size_t i = 0; i < jsonArrayLen(l); i++) {
      const std::string* s = jsonAsStr(jsonArrayAt(l, i));
      if (s && std::find(items.begin(), items.end(), *s) == items.end())
        items.push_back(*s);
    }
  }
  return items;
}

int SpecSectionRound::unattributed() const {
  int n = 0;
  for (const JsonRef& c : changes) {
    if (jsonAsBool(jsonGet(c, "unattributed")).value_or(false))
      n++;
  }
  return n;
}

static JsonPtr roundJson(const SpecSectionRound& r) {
  JsonPtr o = rj::obj();
  rj::put(o, "report", rj::str(r.report.name));
  rj::put(o, "round", rj::optStr(r.report.round()));
  rj::put(o, "step", rj::optStr(r.report.step()));
  rj::put(o, "fromCommit", rj::optStr(r.report.fromCommit()));
  rj::put(o, "toCommit", rj::optStr(r.report.toCommit()));
  rj::put(o, "path", rj::str(r.section.path));
  rj::put(o, "chain", rj::str(r.section.chain));
  rj::put(o, "changeItems", rj::strs(r.changeItems()));
  rj::put(o, "unattributed", rj::integer(r.unattributed()));
  rj::put(o, "added", rj::boolean(!r.section.start));
  rj::put(o, "removed", rj::boolean(!r.section.now));
  return o;
}

std::string SpecSectionRound::toJson() const {
  return rj::encode(roundJson(*this));
}

std::optional<std::string> SpecSectionHistory::newestCommit() const {
  if (reports.empty())
    return std::nullopt;
  return reports.back().toCommit();
}

std::string SpecSectionHistory::toJson() const {
  JsonPtr o = rj::obj();
  rj::put(o, "section", rj::str(section));
  rj::put(o, "document", rj::optStr(document));
  rj::put(o, "chain", rj::optStr(chain));
  JsonPtr rs = rj::arr();
  for (const SpecChangeReport& r : reports)
    rs->array.push_back(rj::str(r.name));
  rj::put(o, "reports", rs);
  rj::put(o, "newestCommit", rj::optStr(newestCommit()));
  JsonPtr rounds_ = rj::arr();
  for (const SpecSectionRound& r : rounds)
    rounds_->array.push_back(roundJson(r));
  rj::put(o, "rounds", rounds_);
  rj::put(o, "noHistory", rj::boolean(!hasHistory()));
  return rj::encode(o);
}

namespace {

std::string optText(const std::optional<std::string>& s) {
  return s ? *s : "null";
}

/* How a change entry reads in a round's `Changes:` field. */
std::string describe(const JsonRef& c) {
  const JsonRef whatV = jsonGet(c, "what");
  const std::string* w = jsonAsStr(whatV);
  std::string what;
  if (w && *w == "formField")
    what = "form field " + rj::interp(jsonGet(c, "field"));
  else if (w && *w == "item") {
    JsonRef id = jsonGet(c, "sectionId");
    what = "item " + rj::interp(rj::isNull(id) ? jsonGet(c, "path") : id);
  } else if (w && *w == "itemId")
    what = "section id";
  else if (w)
    what = *w;
  std::vector<std::string> items;
  JsonRef l = jsonGet(c, "changeItems");
  for (std::size_t i = 0; i < jsonArrayLen(l); i++)
    items.push_back(rj::interp(jsonArrayAt(l, i)));
  return rj::interp(jsonGet(c, "kind")) + " " + what +
         (items.empty() ? "" : " (" + rj::join(items, ", ") + ")") +
         (jsonAsBool(jsonGet(c, "unattributed")).value_or(false)
              ? ", unattributed"
              : "");
}

std::string regexReplaceAll(const std::string& s, const std::regex& re,
                            const std::string& with) {
  return std::regex_replace(s, re, with);
}

/* A section's part as the history shows it. */
std::string display(const std::string& part) {
  static const std::regex hashHeading("^#+ (.*)$");
  static const std::regex divHeading(
      "^<div class=\"heading[0-9]+\"[^>]*>(.*)</div>$");
  static const std::regex keyValue("<!--\\[[^\\]]*\\][^>]*-->\\s*");
  static const std::regex anchor("<a id=\"[^\"]*\"></a>\\s?");
  std::vector<std::string> lines = rj::split(part, '\n');
  for (std::size_t k = 0; k < lines.size(); k++) {
    std::string line = lines[k];
    if (k == 0) {
      std::smatch h;
      if (std::regex_match(line, h, hashHeading) ||
          std::regex_match(line, h, divHeading))
        line = "**Heading:** " + regexReplaceAll(h[1].str(), keyValue, "");
    }
    lines[k] = regexReplaceAll(line, anchor, "");
  }
  return rj::join(lines, "\n");
}

std::optional<std::string> headingIdOf(const std::string& line) {
  static const std::regex re("<!--\\[([^\\]]+)\\]");
  std::smatch m;
  if (std::regex_search(line, m, re))
    return m[1].str();
  return std::nullopt;
}

std::vector<std::string> cells(const std::string& row) {
  const std::string t = rj::trim(row);
  std::vector<std::string> parts;
  std::string cur;
  for (std::size_t i = 0; i < t.size(); i++) {
    if (t[i] == '|' && (i == 0 || t[i - 1] != '\\')) {
      parts.push_back(cur);
      cur.clear();
    } else {
      cur += t[i];
    }
  }
  parts.push_back(cur);
  std::vector<std::string> out;
  for (std::size_t i = 1; i + 1 < parts.size(); i++)
    out.push_back(rj::trim(parts[i]));
  return out;
}

std::optional<std::string> rowView(const std::string& shown,
                                   const std::set<std::string>& ids) {
  const std::vector<std::string> lines = rj::split(shown, '\n');
  for (std::size_t k = 0; k < lines.size(); k++) {
    const std::string& line = lines[k];
    if (!rj::startsWith(line, "|"))
      continue;
    const std::vector<std::string> cs = cells(line);
    if (cs.empty() || ids.count(cs.front()) == 0)
      continue;
    std::size_t h = k;
    while (h > 0 && rj::startsWith(lines[h - 1], "|"))
      h--;
    if (h + 1 >= k)
      return std::nullopt;
    const std::vector<std::string> labels = cells(lines[h]);
    std::string b = "**Heading:** " + cs.front() +
                    "\n\n| TomSpecField | Value |\n| --- | --- |";
    for (std::size_t c = 1; c < cs.size() && c < labels.size(); c++)
      b += "\n" + specMarkdownTableRow({labels[c], cs[c]});
    return b;
  }
  return std::nullopt;
}

std::string clean(const std::string& part, const std::set<std::string>& ids) {
  const std::optional<std::string> own =
      headingIdOf(rj::split(part, '\n').front());
  const std::string shown =
      display(removeAnnotationBlocksText(releaseCleanText(part)));
  if (!own || ids.count(*own) != 0)
    return shown;
  std::optional<std::string> row = rowView(shown, ids);
  return row ? *row : shown;
}

/* ---- the marked difference ---------------------------------------------- */

using Op = std::pair<char, std::string>;

std::vector<Op> lcs(const std::vector<std::string>& a,
                    const std::vector<std::string>& b) {
  const std::size_t n = a.size(), m = b.size();
  std::vector<std::vector<int>> dp(n + 1, std::vector<int>(m + 1, 0));
  for (std::size_t i = n; i-- > 0;) {
    for (std::size_t j = m; j-- > 0;) {
      dp[i][j] = a[i] == b[j] ? dp[i + 1][j + 1] + 1
                              : std::max(dp[i + 1][j], dp[i][j + 1]);
    }
  }
  std::vector<Op> ops;
  std::size_t i = 0, j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      ops.emplace_back('=', a[i]);
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      ops.emplace_back('-', a[i++]);
    } else {
      ops.emplace_back('+', b[j++]);
    }
  }
  while (i < n)
    ops.emplace_back('-', a[i++]);
  while (j < m)
    ops.emplace_back('+', b[j++]);
  return ops;
}

std::vector<Op> slide(const std::vector<Op>& ops) {
  std::vector<Op> o = ops;
  for (long long k = 1; k < static_cast<long long>(o.size()); k++) {
    if (o[k].first == '=' || o[k - 1].first != '=')
      continue;
    long long e = k;
    while (e + 1 < static_cast<long long>(o.size()) &&
           o[e + 1].first == o[k].first)
      e++;
    while (k >= 1 && o[k - 1].first == '=' && rj::isBlank(o[k - 1].second) &&
           o[e].second == o[k - 1].second) {
      const char kind = o[k].first;
      const std::string t = o[k - 1].second;
      std::vector<std::string> run;
      for (long long i = k; i < e; i++)
        run.push_back(o[i].second);
      std::vector<Op> repl;
      repl.emplace_back(kind, t);
      for (const std::string& r : run)
        repl.emplace_back(kind, r);
      repl.emplace_back('=', t);
      for (std::size_t i = 0; i < repl.size(); i++)
        o[static_cast<std::size_t>(k - 1) + i] = repl[i];
      k--;
      e--;
    }
    k = e;
  }
  return o;
}

bool isRegexSpace(unsigned cp) { return cp != 0x85 && rj::isDartSpace(cp); }

bool isWordChar(unsigned cp) {
  return (cp >= 'A' && cp <= 'Z') || (cp >= 'a' && cp <= 'z') ||
         (cp >= '0' && cp <= '9') || cp == '_';
}

/* `\s+|[A-Za-z0-9_]+|[^\sA-Za-z0-9_]`. */
std::vector<std::string> tokens(const std::string& s) {
  std::vector<std::string> out;
  std::size_t i = 0;
  while (i < s.size()) {
    auto cp = rj::codePointAt(s, i);
    const std::size_t from = i;
    if (isRegexSpace(cp.first)) {
      while (i < s.size()) {
        auto c = rj::codePointAt(s, i);
        if (!isRegexSpace(c.first))
          break;
        i += c.second;
      }
    } else if (isWordChar(cp.first)) {
      while (i < s.size()) {
        auto c = rj::codePointAt(s, i);
        if (!isWordChar(c.first))
          break;
        i += c.second;
      }
    } else {
      i += cp.second;
    }
    out.push_back(s.substr(from, i - from));
  }
  return out;
}

std::string mark(const std::string& gone, const std::string& come,
                 const std::vector<SpecReleaseChangeMark>& marks) {
  auto words = [](const std::string& s) {
    std::set<std::string> w;
    for (const std::string& t : tokens(s)) {
      if (!rj::isBlank(t))
        w.insert(t);
    }
    return w;
  };
  auto overlap = [&words](const std::string& a, const std::string& b) {
    const std::set<std::string> x = words(a), y = words(b);
    if (x.empty() || y.empty())
      return false;
    return std::includes(y.begin(), y.end(), x.begin(), x.end()) ||
           std::includes(x.begin(), x.end(), y.begin(), y.end());
  };
  std::vector<std::string> items;
  for (const SpecReleaseChangeMark& m : marks) {
    if (overlap(m.removed, gone) || overlap(m.added, come)) {
      for (const std::string& i : m.changeItems) {
        if (std::find(items.begin(), items.end(), i) == items.end())
          items.push_back(i);
      }
    }
  }
  const std::string mk = gone.empty()   ? "{++" + come + "++}"
                         : come.empty() ? "{--" + gone + "--}"
                                        : "{~~" + gone + "~>" + come + "~~}";
  return items.empty() ? mk : mk + formatChangeToken(items);
}

std::string markedLine(const std::string& older, const std::string& newer,
                       const std::vector<SpecReleaseChangeMark>& marks) {
  const std::vector<Op> ops = slide(lcs(tokens(older), tokens(newer)));
  std::string b;
  std::size_t k = 0;
  while (k < ops.size()) {
    if (ops[k].first == '=') {
      b += ops[k].second;
      k++;
      continue;
    }
    std::string gone, come;
    while (k < ops.size()) {
      const char op = ops[k].first;
      if (op == '=') {
        std::size_t e = k;
        while (e < ops.size() && ops[e].first == '=' &&
               rj::isBlank(ops[e].second))
          e++;
        if (e == k || e == ops.size() || ops[e].first == '=')
          break;
        for (std::size_t w = k; w < e; w++) {
          gone += ops[w].second;
          come += ops[w].second;
        }
        k = e;
        continue;
      }
      (op == '-' ? gone : come) += ops[k].second;
      k++;
    }
    b += mark(gone, come, marks);
  }
  return b;
}

std::string markedDiff(const std::string& older, const std::string& newer,
                       const std::vector<SpecReleaseChangeMark>& marks) {
  std::vector<std::string> out;
  const std::vector<Op> ops =
      lcs(rj::split(older, '\n'), rj::split(newer, '\n'));
  std::size_t k = 0;
  while (k < ops.size()) {
    if (ops[k].first == '=') {
      out.push_back(ops[k].second);
      k++;
      continue;
    }
    std::vector<std::string> gone, come;
    while (k < ops.size() && ops[k].first != '=') {
      (ops[k].first == '-' ? gone : come).push_back(ops[k].second);
      k++;
    }
    const std::size_t paired = std::min(gone.size(), come.size());
    for (std::size_t p = 0; p < paired; p++)
      out.push_back(markedLine(gone[p], come[p], marks));
    for (std::size_t g = paired; g < gone.size(); g++) {
      if (!rj::isBlank(gone[g]))
        out.push_back(mark(gone[g], "", marks));
    }
    for (std::size_t c = paired; c < come.size(); c++)
      out.push_back(rj::isBlank(come[c]) ? come[c] : mark("", come[c], marks));
  }
  return rj::join(out, "\n");
}

std::string history(const std::string& section,
                    const SpecChangeReportSection& last,
                    const std::vector<SpecChangeReport>& reports,
                    const std::vector<SpecSectionRound>& rounds,
                    const std::set<std::string>& ids) {
  const SpecChangeReport& first = reports.front();
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# <!--[SECTION-HISTORY]--> Section History: " + last.chain);
  w("");
  w("Product: " + first.product());
  w("Version: " + first.version());
  w("Document: " + last.document);
  w("Section: " + section);
  w("Chain: " + last.chain);
  std::vector<std::string> rs;
  for (const SpecChangeReport& r : reports)
    rs.push_back(optText(r.round()) + " (" + r.name + ")");
  w("Reports: " + rj::join(rs, ", "));
  w("NewestCommit: " + optText(reports.back().toCommit()));
  std::vector<std::string> names;
  for (const SpecSectionRound& r : rounds)
    names.push_back(optText(r.report.round()));
  w("Rounds: " + rj::join(names, ", "));

  const std::optional<std::string>& base = rounds.front().section.start;
  const SpecSectionRound& lastRound = rounds.back();
  const bool removed = !lastRound.section.now;
  const std::string newest =
      lastRound.section.now ? *lastRound.section.now
                            : lastRound.section.start.value_or(std::string());
  std::vector<SpecReleaseChangeMark> marks;
  for (const SpecSectionRound& r : rounds) {
    for (SpecReleaseChangeMark& m :
         releaseChangeMarksOf(r.section.now.value_or("")))
      marks.push_back(std::move(m));
  }
  const std::string firstRound = optText(rounds.front().report.round());
  w("");
  w("## <!--[THROUGH-RELEASE]--> Through the Release");
  w("");
  w(!base
        ? "The section did not exist at the release's base: it was added in " +
              firstRound +
              ". Every change of the release is marked, each naming the "
              "change items of the round marks it overlaps."
        : "The section as it stood at the release's base (the start of " +
              firstRound +
              "), every change of the release marked, each naming the "
              "change items of the round marks it overlaps.");
  w("");
  w(rj::trimRight(
      markedDiff(clean(base.value_or(""), ids), clean(newest, ids), marks)));
  if (removed) {
    const std::vector<std::string> items = lastRound.changeItems();
    w("");
    w("Removed in " + optText(lastRound.report.round()) +
      (items.empty() ? "" : " (" + rj::join(items, ", ") + ")") +
      (lastRound.unattributed() > 0 ? ", unattributed" : "") + ".");
  }
  std::vector<std::string> conflicts;
  for (const SpecSectionRound& r : rounds) {
    for (const std::string& c : conflictBlocksOf(r.section.now.value_or(""))) {
      if (std::find(conflicts.begin(), conflicts.end(), c) != conflicts.end())
        continue;
      conflicts.push_back(c);
      w("");
      w("Conflict recorded in " + optText(r.report.round()) + ":");
      w("");
      w(c);
    }
  }

  w("");
  w("## <!--[ROUNDS]--> Round by Round");
  for (std::size_t k = 0; k < rounds.size(); k++) {
    const SpecSectionRound& r = rounds[k];
    const SpecChangeReportSection& s = r.section;
    const std::vector<std::string> items = r.changeItems();
    w("");
    w("### <!--[ROUND-" + std::to_string(k + 1) + "]--> " +
      optText(r.report.round()));
    w("");
    w("Report: " + r.report.name);
    if (r.report.step())
      w("Step: " + *r.report.step());
    w("FromCommit: " + optText(r.report.fromCommit()));
    w("ToCommit: " + optText(r.report.toCommit()));
    w("Path: " + s.path);
    w("ChangeItems: " + (items.empty() ? "-" : rj::join(items, ", ")));
    w("Unattributed: " + std::to_string(r.unattributed()));
    std::vector<std::string> described;
    for (const JsonRef& c : r.changes)
      described.push_back(describe(c));
    w("Changes: " + rj::join(described, "; "));
    w("");
    if (!s.start)
      w("Added in this round.\n");
    if (s.now) {
      w(rj::trimRight(display(*s.now)));
    } else {
      w("Removed in this round; it stood:");
      w("");
      w(rj::trimRight(display(s.start.value_or(""))));
    }
  }
  return b;
}

} // namespace

SpecSectionHistory sectionHistory(const std::vector<SpecChangeReport>& reports,
                                  const std::string& section,
                                  const std::optional<std::string>& chain,
                                  const std::optional<std::string>& document) {
  for (const SpecChangeReport& r : reports) {
    if (r.kind() != "round")
      throw SpecSectionHistoryRefusal(
          SpecSectionHistoryRefusalCode::NotRound,
          r.name + " is a " + r.kind() + " report, not a round report", r.name);
  }
  for (std::size_t i = 1; i < reports.size(); i++) {
    const SpecChangeReport& r = reports[i];
    const SpecChangeReport& first = reports.front();
    if (r.product() != first.product() || r.version() != first.version())
      throw SpecSectionHistoryRefusal(
          SpecSectionHistoryRefusalCode::MixedReleases,
          r.name + " is of " + r.product() + " " + r.version() + ", " +
              first.name + " of " + first.product() + " " + first.version() +
              ": a history covers one release",
          r.name);
  }

  std::vector<std::string> chains;
  auto addChain = [&chains](const std::string& c) {
    if (std::find(chains.begin(), chains.end(), c) == chains.end())
      chains.push_back(c);
  };
  if (chain)
    addChain(*chain);
  std::vector<SpecSectionRound> found;
  for (std::size_t ri = reports.size(); ri-- > 0;) {
    const SpecChangeReport& r = reports[ri];
    const std::vector<JsonRef> changes = r.changes();
    for (const SpecChangeReportSection& s : r.sections) {
      if (document && s.document != *document)
        continue;
      const bool hit = chains.empty() ? s.path == section
                                      : std::find(chains.begin(), chains.end(),
                                                  s.chain) != chains.end();
      if (!hit)
        continue;
      addChain(s.chain);
      std::vector<JsonRef> own;
      for (const JsonRef& c : changes) {
        const std::string* d = jsonAsStr(jsonGet(c, "document"));
        const std::string* sec = jsonAsStr(jsonGet(c, "section"));
        if (d && *d == s.document && sec && *sec == s.path)
          own.push_back(c);
      }
      for (const JsonRef& c : own) {
        const std::string* what = jsonAsStr(jsonGet(c, "what"));
        if (!what || *what != "itemId")
          continue;
        std::vector<std::string> segments;
        for (std::size_t from = 0;;) {
          const std::size_t at = s.chain.find(" > ", from);
          if (at == std::string::npos) {
            segments.push_back(s.chain.substr(from));
            break;
          }
          segments.push_back(s.chain.substr(from, at - from));
          from = at + 3;
        }
        const std::string* nw = jsonAsStr(jsonGet(c, "new"));
        const std::string* old = jsonAsStr(jsonGet(c, "old"));
        if (nw && segments.back() == *nw && old) {
          segments.back() = *old;
          addChain(rj::join(segments, " > "));
        }
      }
      found.insert(found.begin(), SpecSectionRound{r, s, own});
      break;
    }
  }
  SpecSectionHistory out;
  out.section = section;
  out.reports = reports;
  if (found.empty()) {
    out.document = document;
    out.chain = chain;
    return out;
  }
  const SpecChangeReportSection last = found.back().section;
  std::set<std::string> ids;
  for (const std::string& c : chains) {
    const std::size_t at = c.rfind(" > ");
    ids.insert(at == std::string::npos ? c : c.substr(at + 3));
  }
  out.document = last.document;
  out.chain = last.chain;
  out.markdown = history(section, last, reports, found, ids);
  out.rounds = std::move(found);
  return out;
}

} // namespace som
