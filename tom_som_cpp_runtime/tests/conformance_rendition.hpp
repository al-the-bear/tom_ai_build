/* The rendition's navigation and generated parts in the conformance suite
 * (`link_rendition_cases.json`, SOM §11.2, §11.11, §11.12) and the
 * renditions of a document set (`set_rendition_cases.json`), included by
 * tests/conformance.cpp after conformance_document_set.hpp: each case's
 * document rendered with file stem `links`, the rendition (its markers
 * deleted or edited where the case says) handed to the parser, and the
 * rendition of what it staged; then the schema tier over the real model
 * (`uam_requirements_cut.json`). A port of the C runner's
 * conformance_rendition.h (the Rust runner's `conformance_rendition/mod.rs`,
 * the Go runner's `conformance_rendition_test.go`).
 *
 * Uses the helpers of conformance.cpp, conformance_links.hpp and
 * conformance_document_set.hpp (Checker, read_json, read_corpus, json_canon,
 * json_text, doc_from_state, ds_*). */

/* ---- rendering ------------------------------------------------------------
 */

/* `doc` rendered as its root's rendition: the first root of `model` it holds
 * a value under. Throws when no root holds one or the export does. */
static std::string rn_rendition_of(const som::SpecModel& model,
                                   const som::SpecDocument& doc,
                                   const std::string& fileStem, bool markers,
                                   bool generated) {
  const som::SpecRoot* root = nullptr;
  for (const som::SpecRoot& r : model.roots) {
    if (doc.hasValuesUnder(!r.sectionId.empty() ? r.sectionId : r.type)) {
      root = &r;
      break;
    }
  }
  if (root == nullptr)
    throw std::runtime_error("no root holds a value");
  som::SpecMarkdownExportOptions o;
  o.fileStem = fileStem;
  o.linkedMarkers = markers;
  o.generatedParts = generated;
  return som::markdownExportRootWithOptions(model, doc, *root, o).markdown;
}

/* `^\[.*\]\{\.linked\}$`: a marker line. */
static bool rn_is_marker_line(const std::string& line) {
  static const std::string kTail = "]{.linked}";
  return !line.empty() && line[0] == '[' && line.size() >= kTail.size() &&
         line.compare(line.size() - kTail.size(), kTail.size(), kTail) == 0;
}

static std::vector<std::string> rn_lines(const std::string& text) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    const std::size_t nl = text.find('\n', from);
    out.push_back(text.substr(from, nl == std::string::npos ? std::string::npos
                                                            : nl - from));
    if (nl == std::string::npos)
      return out;
    from = nl + 1;
  }
}

/* `markdown` with its `linked` marker paragraphs removed. */
static std::string rn_without_markers(const std::string& markdown) {
  const std::vector<std::string> lines = rn_lines(markdown);
  std::string out;
  bool first = true;
  for (std::size_t i = 0; i < lines.size(); i++) {
    if (rn_is_marker_line(lines[i])) {
      if (i + 1 < lines.size() && lines[i + 1].empty())
        i++;
      continue;
    }
    if (!first)
      out += '\n';
    out += lines[i];
    first = false;
  }
  return out;
}

static std::string rn_doc_canon(const som::SpecDocument& d) {
  return som::documentJsonToCanonicalJson(d.toJson());
}

/* One rendition case, as the Dart test's `renditionCase` computes it: the
 * result as JSON text. Throws on failure. */
static std::string rn_rendition_case(const som::SpecModel& model,
                                     const som::JsonRef& cc) {
  const som::SpecDocument doc =
      doc_from_state(som::documentJsonFromJson(som::jsonGet(cc, "state")));
  const som::JsonRef lm = som::jsonGet(cc, "linkedMarkers");
  const som::JsonRef gp = som::jsonGet(cc, "generatedParts");
  const bool markers =
      !(lm != nullptr && lm->type == som::JsonType::Bool && !lm->boolean);
  const bool generated =
      !(gp != nullptr && gp->type == som::JsonType::Bool && !gp->boolean);
  const std::string markdown =
      rn_rendition_of(model, doc, "links", markers, generated);
  std::string given = markdown;
  if (som::jsonBoolOr(cc, "dropMarkers"))
    given = rn_without_markers(given);
  const som::JsonRef edits = som::jsonGet(cc, "edits");
  for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
    const som::JsonRef pair = som::jsonArrayAt(edits, i);
    const std::string* from = som::jsonAsStr(som::jsonArrayAt(pair, 0));
    const std::string* to = som::jsonAsStr(som::jsonArrayAt(pair, 1));
    const std::size_t at =
        from != nullptr ? given.find(*from) : std::string::npos;
    if (from == nullptr || to == nullptr || at == std::string::npos) {
      throw std::runtime_error(
          som::jsonStrOr(cc, "name") + ": the rendition has no " +
          som::jsonEncodeStr(from != nullptr ? *from : ""));
    }
    given = given.substr(0, at) + *to + given.substr(at + from->size());
  }
  const som::SpecMarkdownImport imp =
      som::SpecDocument::fromMarkdown(given, model);
  std::string out = "{\"markdown\":" + som::jsonEncodeStr(markdown);
  if (given != markdown)
    out += ",\"given\":" + som::jsonEncodeStr(given);
  out += ",\"rejections\":[";
  for (std::size_t i = 0; i < imp.result.rejections.size(); i++) {
    if (i > 0)
      out += ",";
    out += som::jsonEncodeStr(imp.result.rejections[i].reason);
  }
  out += "],\"parseMatches\":";
  // The parser stages each Markdown value in its canonical form (SOM §11.7).
  out += rn_doc_canon(imp.document) ==
                 rn_doc_canon(som::specCanonicalValues(model, doc))
             ? "true"
             : "false";
  const std::string reemit =
      rn_rendition_of(model, imp.document, "links", markers, generated);
  out += ",\"reemitMatches\":";
  out += reemit == markdown ? "true" : "false";
  return out + "}";
}

/* ---- the intent matchers --------------------------------------------------
 */

/* `\[Also in \[[^\]]+\]\([^)]+\), held <where>`. */
static bool rn_has_also_in(const std::string& md, const std::string& held) {
  static const std::string kStart = "[Also in [";
  const std::string want = "), held " + held;
  for (std::size_t p = md.find(kStart); p != std::string::npos;
       p = md.find(kStart, p + 1)) {
    const std::size_t rest = p + kStart.size();
    const std::size_t j = md.find(']', rest);
    if (j == std::string::npos || j == rest || md.compare(j, 2, "](") != 0)
      continue;
    const std::size_t after = j + 2;
    const std::size_t k = md.find(')', after);
    if (k == std::string::npos || k == after)
      continue;
    if (md.compare(k, want.size(), want) == 0)
      return true;
  }
  return false;
}

static bool rn_is_word(char ch) {
  return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
         (ch >= '0' && ch <= '9') || ch == '_';
}

/* `\w+, \w+` at `s[at..]`. */
static bool rn_two_words(const std::string& s, std::size_t at) {
  std::size_t a = at;
  while (a < s.size() && rn_is_word(s[a]))
    a++;
  return a > at && a + 2 < s.size() && s[a] == ',' && s[a + 1] == ' ' &&
         rn_is_word(s[a + 2]);
}

/* `Derived from (\[[^\]]+\]\([^)]+\)(,)?)+: \w+, \w+`. */
static bool rn_has_derived_two_fields(const std::string& md) {
  static const std::string kStart = "Derived from ";
  for (std::size_t s = md.find(kStart); s != std::string::npos;
       s = md.find(kStart, s + 1)) {
    std::size_t p = s + kStart.size();
    while (p < md.size() && md[p] == '[') {
      const std::size_t j = md.find(']', p + 1);
      if (j == std::string::npos || j == p + 1 || md.compare(j, 2, "](") != 0)
        break;
      const std::size_t k = md.find(')', j + 2);
      if (k == std::string::npos || k == j + 2)
        break;
      p = k + 1;
      if (md.compare(p, 2, ": ") == 0 && rn_two_words(md, p + 2))
        return true;
      if (p < md.size() && md[p] == ',') {
        p++;
        if (md.compare(p, 2, ": ") == 0 && rn_two_words(md, p + 2))
          return true;
      }
    }
  }
  return false;
}

/* `(?m)^#+ <!--\[LNK-REF\]--> <a id="REQ-EXPORT/LNK-1/LNK-REF"></a> `. */
static bool rn_has_qualified_three(const std::string& md) {
  static const std::string kWant =
      " <!--[LNK-REF]--> <a id=\"REQ-EXPORT/LNK-1/LNK-REF\"></a> ";
  for (const std::string& l : rn_lines(md)) {
    std::size_t h = 0;
    while (h < l.size() && l[h] == '#')
      h++;
    if (h > 0 && l.compare(h, kWant.size(), kWant) == 0)
      return true;
  }
  return false;
}

/* `(?m)^## <!--\[REQCOV\]--> <a id="REQCOV"></a>
 * [^\n]*\n\n(\[[^\n]*\]\{\.linked\}\n\n)?::: \{\.derived `. */
static bool rn_has_generated_first(const std::string& md) {
  static const std::string kHead = "## <!--[REQCOV]--> <a id=\"REQCOV\"></a> ";
  static const std::string kDerived = "::: {.derived ";
  const std::vector<std::string> l = rn_lines(md);
  for (std::size_t i = 0; i < l.size(); i++) {
    if (l[i].compare(0, kHead.size(), kHead) != 0)
      continue;
    if (i + 1 >= l.size() || !l[i + 1].empty())
      continue;
    if (i + 2 < l.size() &&
        l[i + 2].compare(0, kDerived.size(), kDerived) == 0) {
      return true;
    }
    if (i + 4 < l.size() && rn_is_marker_line(l[i + 2]) && l[i + 3].empty() &&
        l[i + 4].compare(0, kDerived.size(), kDerived) == 0) {
      return true;
    }
  }
  return false;
}

/* Whether the rendition-case intent `token` holds in case `cc` (the Dart
 * test's `_renditionIntentHolds`); unset for an unknown token. */
static std::optional<bool> rn_intent_holds(const std::string& token,
                                           const som::JsonRef& cc) {
  const som::JsonRef e = som::jsonGet(cc, "expect");
  const std::string md = som::jsonStrOr(e, "markdown");
  const bool parsed = ds_is_true(som::jsonGet(e, "parseMatches"));
  const bool reemit = ds_is_true(som::jsonGet(e, "reemitMatches"));
  const std::string* givenPtr = som::jsonAsStr(som::jsonGet(e, "given"));
  const bool edited = givenPtr != nullptr;
  const std::string given = givenPtr != nullptr ? *givenPtr : std::string();
  auto has = [&md](const std::string& x) {
    return md.find(x) != std::string::npos;
  };
  if (token == "alsoInHeldThere")
    return rn_has_also_in(md, "there");
  if (token == "alsoInHeldHere")
    return rn_has_also_in(md, "here");
  if (token == "heldException")
    return has(" except REQ.owner");
  if (token == "summaryOf") {
    return has("held there except REQ.owner; Summary of "
               "[REQ-EXPORT](#REQ-EXPORT)]{.linked}");
  }
  if (token == "summarisedIn")
    return has("Summarised in [KEY-1](#KEY-1)");
  if (token == "derivedTwoFields")
    return rn_has_derived_two_fields(md);
  if (token == "extractedFrom") {
    return has("[Extracted from [REQD](#REQ-EXPORT/REQD)]{.linked}");
  }
  if (token == "copyOf")
    return has("[Copy of [CRIT](#CRIT), edit it there]{.linked}");
  if (token == "copiedTo")
    return has("Copied to [CRIT](#CSUM/CRIT)");
  if (token == "copyAnchors")
    return has("<a id=\"CSUM/CRIT/CRIT-SPEED\"></a>");
  if (token == "qualifiedThree")
    return rn_has_qualified_three(md);
  if (token == "markerRestored") {
    return edited && given.find("{.linked}") == std::string::npos && parsed &&
           reemit;
  }
  if (token == "handEditDiscarded") {
    return edited && given.find("Copy of [X]") != std::string::npos && parsed &&
           reemit;
  }
  if (token == "emptyMarker")
    return has("[]{.linked}\n\n[To be chosen") && parsed;
  if (token == "spanKept") {
    return json_text(som::jsonGet(cc, "state")).find("{.linked}") !=
               std::string::npos &&
           parsed;
  }
  if (token == "dangling") {
    return has("[Also in [BLU REQ-PRESETS](links.blu.tomspecs.md#REQ-PRESETS), "
               "held here");
  }
  if (token == "generatedTrace") {
    return has("::: {.derived label=\"Generated from each requirement's "
               "traceability; edit it there\"}\n\n"
               "| Requirement | Use cases | Screens | Data entities | Tests |");
  }
  if (token == "generatedCoverage") {
    const std::string pre =
        "| Requirement | Covered | By |\n| --- | --- | --- |\n"
        "| [FRE-REQU-TENANT-LIFECYCLE](#FRE-REQU-TENANT-LIFECYCLE) | ";
    return has(pre + "yes |") || has(pre + "no |");
  }
  if (token == "generatedRelationships") {
    return has("| Requirement | Dependency | Related requirement |");
  }
  if (token == "generatedFirst")
    return rn_has_generated_first(md);
  if (token == "generatedOverview") {
    return has("<!--[RO-TRAC]-->") &&
           has("| Requirement | Use cases | Screens |");
  }
  if (token == "generatedUseCases") {
    return has("| [INEN-INTE-UC-02](#INEN-INTE-UC-02) | | "
               "[FRE-REQU-TENANT-FEATURES](");
  }
  if (token == "generatedEditDiscarded") {
    return edited &&
           given.find("| Requirement | Covered |\n") != std::string::npos &&
           parsed && reemit;
  }
  if (token == "noGenerated")
    return !has("{.derived");
  if (token == "emptyGenerated") {
    return has("::: {.derived}\n:::\n\n::: {.derived}\nTraced by hand.\n:::");
  }
  if (token == "summaryRowLink") {
    return has("| <a id=\"TOP-BETA\"></a>[TOP-BETA](#TOP-BETA) |") &&
           has("| <a id=\"TOP-BETA\"></a>TOP-BETA |");
  }
  if (token == "noMarkers") {
    return !has("{.linked}") && has("<a id=\"REQ-EXPORT/REQD\"></a>");
  }
  if (token == "roundTrip")
    return !edited && parsed && reemit;
  if (token == "clean") {
    const som::JsonRef r = som::jsonGet(e, "rejections");
    return r != nullptr && r->type == som::JsonType::Array && r->array.empty();
  }
  return std::nullopt;
}

/* ---- the tables -----------------------------------------------------------
 */

/* The sorted keys of a JSON object, joined by ','. */
static std::string rn_sorted_keys(const som::JsonRef& v) {
  std::vector<std::string> keys;
  if (v != nullptr && v->type == som::JsonType::Object) {
    for (const auto& kv : v->object)
      keys.push_back(kv.first);
  }
  std::sort(keys.begin(), keys.end());
  std::string out;
  for (std::size_t i = 0; i < keys.size(); i++) {
    if (i > 0)
      out += ",";
    out += keys[i];
  }
  return out;
}

/* Replays `link_rendition_cases.json`: each case's rendition, what the parser
 * makes of it and the rendition of that, against the expectation, and its
 * intent. */
static void test_link_rendition(Checker& c) {
  const som::JsonPtr table = read_json("link_rendition_cases.json");
  const std::unique_ptr<som::SpecModel> fixture = ds_table_model(table);
  const som::JsonRef cases = som::jsonGet(table, "cases");
  static const char* const kKeys[] = {"markdown", "given", "rejections",
                                      "parseMatches", "reemitMatches"};
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    const som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = som::jsonStrOr(cc, "name");
    const std::unique_ptr<som::SpecModel> inlineModel =
        ds_model_from(som::jsonGet(cc, "inline"));
    const som::SpecModel& model = ds_model_of(*fixture, inlineModel.get(), cc);
    std::string gotText;
    bool threw = false;
    try {
      gotText = rn_rendition_case(model, cc);
    } catch (const std::exception& ex) {
      c.check("links.rendition[" + name + "]", false,
              std::string("threw ") + ex.what());
      threw = true;
    }
    if (!threw) {
      std::string err;
      const som::JsonPtr got = som::jsonParse(gotText, &err);
      const som::JsonRef expect = som::jsonGet(cc, "expect");
      for (const char* key : kKeys) {
        const som::JsonRef g = som::jsonGet(got, key);
        const som::JsonRef w = som::jsonGet(expect, key);
        const bool ok = (g == nullptr && w == nullptr) ||
                        (g != nullptr && w != nullptr && ds_json_eq(g, w));
        c.check("links.rendition[" + name + "]." + key, ok,
                ok ? std::string()
                   : "got " +
                         (g != nullptr ? json_text(g) : std::string("null")) +
                         " want " +
                         (w != nullptr ? json_text(w) : std::string("null")));
      }
      const std::string gk = rn_sorted_keys(got);
      const std::string ek = rn_sorted_keys(expect);
      c.check("links.rendition[" + name + "].keys", gk == ek, gk + " vs " + ek);
    }
    for (const std::string& token : ds_intent(cc)) {
      const std::optional<bool> holds = rn_intent_holds(token, cc);
      c.check("links.rendition.intent[" + name + ": " + token + "]",
              holds.value_or(false), ds_intent_detail(holds.has_value()));
    }
  }
}

/* ---- the set renditions (`set_rendition_cases.json`)
 * ----------------------------- */

/* A link of a set rendition: the rendition it is in, its target file and
 * anchor. */
struct SrLink {
  std::string from;
  std::string file;
  std::string anchor;
};

static bool sr_is_space(char ch) {
  return ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == '\f' ||
         ch == '\v';
}

/* Every `](file#anchor)` link target of `md` that names a file
 * (`\]\(([^)#\s]+)#([^)\s]+)\)`), appended to `out`. */
static void sr_foreign_links(const std::string& from, const std::string& md,
                             std::vector<SrLink>& out) {
  std::size_t p = 0;
  while ((p = md.find("](", p)) != std::string::npos) {
    const std::size_t f = p + 2;
    std::size_t q = f;
    while (q < md.size() && md[q] != ')' && md[q] != '#' && !sr_is_space(md[q]))
      q++;
    if (q == f || q >= md.size() || md[q] != '#') {
      p++;
      continue;
    }
    const std::size_t a = q + 1;
    std::size_t e = a;
    while (e < md.size() && md[e] != ')' && !sr_is_space(md[e]))
      e++;
    if (e == a || e >= md.size() || md[e] != ')') {
      p++;
      continue;
    }
    out.push_back({from, md.substr(f, q - f), md.substr(a, e - a)});
    p = e + 1;
  }
}

/* Whether the set-rendition intent `token` holds in `cc`; unset for an
 * unknown token: Dart's `_setRenditionIntentHolds`. */
static std::optional<bool> sr_intent_holds(const std::string& token,
                                           const som::JsonRef& cc) {
  const som::JsonRef r = som::jsonGet(som::jsonGet(cc, "expect"), "renditions");
  std::map<std::string, std::string> renditions;
  if (r != nullptr && r->type == som::JsonType::Object) {
    for (const auto& member : r->object) {
      if (const std::string* md = som::jsonAsStr(member.second)) {
        renditions[member.first] = *md;
      }
    }
  }
  std::vector<SrLink> links;
  for (const auto& e : renditions)
    sr_foreign_links(e.first, e.second, links);
  if (token == "namedFiles") {
    if (links.empty())
      return false;
    for (const SrLink& l : links) {
      if (renditions.count(l.file) == 0)
        return false;
    }
    return true;
  }
  if (token == "noDeadLinks") {
    for (const SrLink& l : links) {
      auto it = renditions.find(l.file);
      if (it == renditions.end() ||
          som::specRenditionAnchors(it->second).count(l.anchor) == 0) {
        return false;
      }
    }
    return true;
  }
  if (token == "crossLinks") {
    for (const SrLink& l : links) {
      if (l.from != l.file)
        return true;
    }
    return false;
  }
  if (token == "plainWhereMissing") {
    auto it = renditions.find("acme.blu.tomspecs.md");
    return it != renditions.end() &&
           it->second.find("DET REQ-PURGE") != std::string::npos &&
           it->second.find("[DET REQ-PURGE]") == std::string::npos;
  }
  if (token == "heldOnlyHere") {
    auto it = renditions.find("acme.blu.tomspecs.md");
    return it != renditions.end() &&
           it->second.find("[Held only here, not in DET") !=
               std::string::npos &&
           it->second.find("DET REQ-PURGE") == std::string::npos;
  }
  if (token == "noForeignLinks")
    return links.empty();
  return std::nullopt;
}

/* Replays `set_rendition_cases.json`: each case's members rendered as a set
 * (renderSpecDocumentSet), against the expected renditions, and its intent. */
static void test_set_rendition(Checker& c) {
  const som::JsonPtr table = read_json("set_rendition_cases.json");
  const std::unique_ptr<som::SpecModel> fixture = ds_table_model(table);
  const som::JsonRef cases = som::jsonGet(table, "cases");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    const som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = som::jsonStrOr(cc, "name");
    const std::string tag = "links.setRendition[" + name + "]";
    const std::unique_ptr<som::SpecModel> inlineModel =
        ds_model_from(som::jsonGet(cc, "inline"));
    const som::SpecModel& model = ds_model_of(*fixture, inlineModel.get(), cc);
    const som::JsonRef ms = som::jsonGet(cc, "members");
    std::vector<som::SpecDocument> docs;
    docs.reserve(som::jsonArrayLen(ms));
    std::vector<som::SpecSetRenditionMember> members;
    bool built = true;
    for (std::size_t k = 0; k < som::jsonArrayLen(ms); k++) {
      const som::JsonRef m = som::jsonArrayAt(ms, k);
      const std::string* file = som::jsonAsStr(som::jsonArrayAt(m, 0));
      const std::string* rootId = som::jsonAsStr(som::jsonArrayAt(m, 1));
      docs.push_back(
          doc_from_state(som::documentJsonFromJson(som::jsonArrayAt(m, 2))));
      const som::SpecRoot* root = nullptr;
      for (const som::SpecRoot& r : model.roots) {
        const std::string& key = !r.sectionId.empty() ? r.sectionId : r.type;
        if (rootId != nullptr && key == *rootId) {
          root = &r;
          break;
        }
      }
      if (root == nullptr || file == nullptr) {
        built = false;
        continue;
      }
      members.emplace_back(*file, docs.back(), *root);
    }
    if (!built) {
      c.check(tag, false, "a member names no root of the model");
    } else {
      try {
        const std::map<std::string, std::string> got =
            som::renderSpecDocumentSet(model, members);
        const som::JsonRef want =
            som::jsonGet(som::jsonGet(cc, "expect"), "renditions");
        const std::size_t wn =
            want != nullptr && want->type == som::JsonType::Object
                ? want->object.size()
                : 0;
        c.check(tag + ".files", got.size() == wn,
                std::to_string(got.size()) + " renditions, " +
                    std::to_string(wn) + " expected");
        for (std::size_t k = 0; k < wn; k++) {
          const std::string& file = want->object[k].first;
          const std::string* w = som::jsonAsStr(want->object[k].second);
          auto g = got.find(file);
          c.check(tag + "." + file,
                  g != got.end() && w != nullptr && g->second == *w,
                  g == got.end() ? "not rendered" : "rendition differs");
        }
      } catch (const std::exception& ex) {
        c.check(tag, false, std::string("threw ") + ex.what());
      }
    }
    for (const std::string& token : ds_intent(cc)) {
      const std::optional<bool> holds = sr_intent_holds(token, cc);
      c.check("links.setRendition.intent[" + name + ": " + token + "]",
              holds.value_or(false), ds_intent_detail(holds.has_value()));
    }
  }
}

/* The schema-tier findings of `doc`'s rendition, `rule section` each, sorted
 * and joined by '\n'; `*mdOut` takes the rendition when non-null. */
static std::string rn_findings(const som::SpecModel& model,
                               const som::SpecDocument& doc,
                               const som::DocSpecsSchema& schema,
                               bool navigation, std::string* mdOut) {
  const std::string md =
      rn_rendition_of(model, doc, "", navigation, navigation);
  const som::DocSpecsValidator val(schema, true);
  std::vector<som::DocSpecsViolation> found;
  val.validateMarkdown(md, found);
  std::vector<std::string> keys;
  for (const som::DocSpecsViolation& v : found)
    keys.push_back(v.rule + " " + v.sectionId);
  std::sort(keys.begin(), keys.end());
  std::string out;
  for (std::size_t i = 0; i < keys.size(); i++) {
    if (i > 0)
      out += "\n";
    out += keys[i];
  }
  if (mdOut != nullptr)
    *mdOut = md;
  return out;
}

/* The schema tier finds nothing in the markers and generated parts (the Dart
 * test's RNC5, real model): each document's findings with navigation equal
 * its findings without. */
static void test_rendition_schema_tier(Checker& c) {
  const som::JsonPtr table = read_json("uam_requirements_cut.json");
  const som::SpecDocument rsp =
      doc_from_state(som::documentJsonFromJson(som::jsonGet(table, "rsp")));
  const som::SpecDocument sbp = doc_from_state(
      som::documentJsonFromJson(som::jsonGet(table, "blueprint")));
  som::SpecDocument isc;
  const std::string item = isc.addListItemWithSectionId(
      "ISC/interactionCatalog/INEN-INTE-LST", "INEN-INTE-UC-01");
  isc.setFormField(item + "/INTR", "relatedRequirements",
                   "FRE-REQU-TENANT-LIFECYCLE");
  const som::SpecModel& model = ds_real_model();
  const som::SpecDocument* docs[3] = {&rsp, &sbp, &isc};
  static const char* const kIds[3] = {"requirements-specification",
                                      "solution-blueprint",
                                      "interaction-scenarios"};
  for (int d = 0; d < 3; d++) {
    const std::string tag =
        std::string("links.rendition.schemaTier[") + kIds[d] + "]";
    try {
      const std::string rel = std::string("../../tom_som_dart_v0/schemas/") +
                              kIds[d] + "/" + kIds[d] +
                              ".1.0.docspecs-schema.yaml";
      std::ifstream f(g_corpus_dir + "/" + rel, std::ios::binary);
      if (!f)
        throw std::runtime_error("cannot read the schema");
      std::ostringstream ss;
      ss << f.rdbuf();
      std::string serr;
      const std::optional<som::DocSpecsSchema> schema =
          som::docspecsSchemaFromYamlText(ss.str(), &serr);
      if (!schema.has_value())
        throw std::runtime_error(serr);
      std::string md;
      const std::string with = rn_findings(model, *docs[d], *schema, true, &md);
      const std::string without =
          rn_findings(model, *docs[d], *schema, false, nullptr);
      c.check(tag + ".derived", md.find("{.derived") != std::string::npos, "");
      c.check(tag, with == without,
              "got [" + with + "] want [" + without + "]");
    } catch (const std::exception& ex) {
      c.check(tag, false, std::string("threw ") + ex.what());
    }
  }
}
