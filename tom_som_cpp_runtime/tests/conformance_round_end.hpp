/* The round-end tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-MRK-RND; the change report format, `tom_specs_change_report.md`),
 * included by tests/conformance.cpp after conformance_change_marks.hpp:
 * `round_end_cases.json` — compareSpecVersions, the views it reads values
 * through, diffEmbeddedValues and roundEnd — replayed as the Dart reference
 * (`round_end_case_runner.dart`) replays it: every case's outcome against its
 * `expect` (compact JSON, key order included), and the log of the outcomes —
 * `golden/round_end/cpp.log` — against the committed file and byte for byte
 * against `golden/round_end/dart.log`.
 *
 * `UPDATE_ROUND_END=1` rewrites `cpp.log` from the outcomes. */

namespace rnd {

const char* const kAt = "2027-03-01T10:00+01:00";

using Docs = std::vector<std::pair<std::string, som::SpecDocument>>;

/* The document `{name, file, edits}` of a case: the corpus file read from
 * YAML (unbound), its `edits` applied in order; a `mark…` edit goes through a
 * SpecChangeWriter with the context `{items (default [CHI-ITEM-3]), alice,
 * 2027-03-01T10:00+01:00}`. */
inline som::SpecDocument loadCaseDocument(cm::Ctx& ctx, const som::JsonRef& d) {
  const std::optional<std::string> file = cj::optStrAt(d, "file");
  som::SpecDocument doc = file ? ctx.load(*file, nullptr) : som::SpecDocument();
  som::JsonRef edits = som::jsonGet(d, "edits");
  auto writer = [&](const som::JsonRef& e) {
    som::SpecChangeContext c;
    som::JsonRef items = som::jsonGet(e, "items");
    c.changeItems = items == nullptr ? std::vector<std::string>{"CHI-ITEM-3"}
                                     : cj::strList(items);
    c.author = "alice";
    c.at = std::string(kAt);
    return som::SpecChangeWriter(doc, c, ctx.model.get(), &ctx.schemas);
  };
  for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
    som::JsonRef e = som::jsonArrayAt(edits, i);
    const std::string p = som::jsonStrOr(e, "path");
    const std::string op = som::jsonStrOr(e, "op");
    const std::string v = som::jsonStrOr(e, "value");
    const std::optional<std::string> sid = cj::optStrAt(e, "sectionId");
    if (op == "content") {
      doc.setContent(p, v);
    } else if (op == "formField") {
      doc.setFormField(p, som::jsonStrOr(e, "field"), v);
    } else if (op == "headline") {
      doc.setHeadline(p, v);
    } else if (op == "codeSpec") {
      doc.setCodeSpec(p, v);
    } else if (op == "units") {
      doc.setUnits(p, v);
    } else if (op == "changes") {
      doc.setChanges(p, cj::strList(som::jsonGet(e, "value")));
    } else if (op == "embedded") {
      doc.setEmbedded(p, som::jsonGet(e, "value"), *ctx.model, &ctx.schemas);
    } else if (op == "addItem") {
      if (sid)
        doc.addListItemWithSectionId(p, *sid);
      else
        doc.addListItem(p);
    } else if (op == "removeItem") {
      doc.removeListItem(p);
    } else if (op == "moveItem") {
      doc.moveListItem(*ctx.model, p,
                       *som::jsonAsI64(som::jsonGet(e, "toIndex")));
    } else if (op == "itemId") {
      doc.setItemSectionId(p, *sid);
    } else if (op == "clear") {
      doc.removeValuesUnder(p);
    } else if (op == "markContent") {
      writer(e).setContent(p, v);
    } else if (op == "markFormField") {
      writer(e).setFormField(p, som::jsonStrOr(e, "field"), v);
    } else if (op == "markHeadline") {
      writer(e).setHeadline(p, v);
    } else if (op == "markAddItem") {
      writer(e).addListItem(p, sid);
    } else if (op == "markRemoveItem") {
      writer(e).removeListItem(p);
    } else if (op == "markMoveItem") {
      writer(e).moveListItem(*ctx.model, p,
                             *som::jsonAsI64(som::jsonGet(e, "toIndex")));
    } else if (op == "markItemId") {
      writer(e).setItemSectionId(p, *sid);
    } else if (op == "markEmbedded") {
      writer(e).setEmbedded(p, som::jsonGet(e, "value"));
    } else {
      throw std::runtime_error("unknown edit " + op);
    }
  }
  return doc;
}

inline Docs docsOf(cm::Ctx& ctx, const som::JsonRef& list) {
  Docs out;
  for (std::size_t i = 0; i < som::jsonArrayLen(list); i++) {
    som::JsonRef d = som::jsonArrayAt(list, i);
    out.emplace_back(som::jsonStrOr(d, "name"), loadCaseDocument(ctx, d));
  }
  return out;
}

/* The YAML of `doc`, under the first root it holds values of. */
inline std::string yamlOf(cm::Ctx& ctx, const som::SpecDocument& doc) {
  for (const som::SpecRoot& r : ctx.model->roots) {
    if (doc.hasValuesUnder(r.sectionId.empty() ? r.type : r.sectionId)) {
      std::string err;
      std::optional<std::string> y =
          som::encodeYaml(doc, ctx.tree(r.type), "", &err);
      if (!y)
        throw std::runtime_error("encode: " + err);
      return *y;
    }
  }
  throw std::runtime_error("no root holds a value");
}

inline std::string
embeddedChangesJson(const std::vector<som::SpecEmbeddedChange>& changes) {
  std::vector<std::string> out;
  for (const som::SpecEmbeddedChange& e : changes)
    out.push_back(e.toJson());
  return cj::arr(out);
}

inline std::string runCase(const som::JsonRef& c, cm::Ctx& ctx) {
  const std::string kind = som::jsonStrOr(c, "kind");
  if (kind == "views") {
    std::vector<std::string> rows;
    for (const std::string& t : cj::strList(som::jsonGet(c, "texts")))
      rows.push_back(cj::arr(
          {cj::str(t),
           cj::str(som::specCompareViewText(t, som::SpecCompareView::Release)),
           cj::str(som::specRoundOriginalText(t))}));
    return cj::obj({{"rows", cj::arr(rows)}});
  }
  if (kind == "embeddedDiff") {
    return cj::obj(
        {{"changes", embeddedChangesJson(som::diffEmbeddedValues(
                         som::jsonGet(c, "from"), som::jsonGet(c, "to"),
                         cj::optStrAt(c, "itemKey")))}});
  }
  if (kind == "compare") {
    const bool model = som::jsonBoolOr(c, "model");
    som::SpecDocument from = loadCaseDocument(ctx, som::jsonGet(c, "from"));
    som::SpecDocument to = loadCaseDocument(ctx, som::jsonGet(c, "to"));
    return cj::obj({{"comparison",
                     som::compareSpecVersions(
                         from, to, model ? ctx.model.get() : nullptr,
                         *som::specCompareViewByName(som::jsonStrOr(c, "view")),
                         &ctx.schemas)
                         .toJson()}});
  }
  if (kind == "roundEnd") {
    try {
      som::SpecDocument prm = loadCaseDocument(ctx, som::jsonGet(c, "prm"));
      Docs from = docsOf(ctx, som::jsonGet(c, "from"));
      Docs to = docsOf(ctx, som::jsonGet(c, "to"));
      som::SpecRoundEnd r = som::roundEnd(
          *ctx.model, prm, from, to, som::jsonStrOr(c, "round"),
          cj::optStrAt(c, "step"), som::jsonStrOr(c, "fromCommit"),
          som::jsonStrOr(c, "toCommit"), som::jsonBoolOr(c, "reportOnly"),
          &ctx.schemas);
      cj::Obj docs;
      for (const auto& kv : r.cleaned)
        docs.emplace_back(kv.first, cj::str(yamlOf(ctx, kv.second)));
      return cj::obj({{"refused", "null"},
                      {"result", r.toJson()},
                      {"report", cj::str(r.report)},
                      {"documents", cj::obj(docs)}});
    } catch (const som::SpecRoundEndRefusal& e) {
      return cj::obj({{"refused", e.toJson()},
                      {"result", "null"},
                      {"report", "null"},
                      {"documents", "null"}});
    }
  }
  throw std::runtime_error("unknown case kind " + kind);
}

inline std::string json(const som::JsonRef& v) { return cj::esc(cj::text(v)); }

inline std::string list(const som::JsonRef& v) {
  if (cj::isNull(v) || som::jsonArrayLen(v) == 0)
    return "-";
  std::string s;
  for (std::size_t i = 0; i < som::jsonArrayLen(v); i++)
    s += (i == 0 ? "" : ",") + cj::dart(som::jsonArrayAt(v, i));
  return cj::esc(s);
}

inline void embedded(std::string& b, const som::JsonRef& l) {
  if (cj::isNull(l))
    return;
  for (std::size_t i = 0; i < som::jsonArrayLen(l); i++) {
    som::JsonRef e = som::jsonArrayAt(l, i);
    b += "EMBEDDED\t" + cj::dart(som::jsonGet(e, "kind")) + "\t" +
         cj::opt(som::jsonGet(e, "key")) + "\t" +
         cj::opt(som::jsonGet(e, "address")) + "\t" +
         cj::esc(som::jsonStrOr(e, "pointer")) + "\t" +
         json(som::jsonGet(e, "old")) + "\t" + json(som::jsonGet(e, "new")) +
         (som::jsonBoolOr(e, "planning") ? "\tplanning" : "") + "\n";
  }
}

/* The log of every case, as `roundEndLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM round end \xE2\x80\x94 corpus/round_end_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    const std::string kind = som::jsonStrOr(c, "kind");
    w("CASE\t" + std::to_string(i) + "\t" + kind + "\t" +
      som::jsonStrOr(c, "name"));
    if (e == nullptr || e->object.empty())
      continue;
    if (kind == "views") {
      som::JsonRef rows = som::jsonGet(e, "rows");
      for (std::size_t k = 0; k < som::jsonArrayLen(rows); k++) {
        som::JsonRef r = som::jsonArrayAt(rows, k);
        w("VIEW\t" + cj::esc(cj::dart(som::jsonArrayAt(r, 0))) + "\t" +
          cj::esc(cj::dart(som::jsonArrayAt(r, 1))) + "\t" +
          cj::esc(cj::dart(som::jsonArrayAt(r, 2))));
      }
      w("COUNT\t" + std::to_string(som::jsonArrayLen(rows)));
    } else if (kind == "embeddedDiff") {
      som::JsonRef l = som::jsonGet(e, "changes");
      embedded(b, l);
      w("COUNT\t" + std::to_string(som::jsonArrayLen(l)));
    } else if (kind == "compare") {
      som::JsonRef cmp = som::jsonGet(e, "comparison");
      som::JsonRef changes = som::jsonGet(cmp, "changes");
      for (std::size_t k = 0; k < som::jsonArrayLen(changes); k++) {
        som::JsonRef ch = som::jsonArrayAt(changes, k);
        w("CHANGE\t" + cj::dart(som::jsonGet(ch, "kind")) + "\t" +
          cj::dart(som::jsonGet(ch, "what")) + "\t" +
          cj::esc(som::jsonStrOr(ch, "path")) + "\t" +
          cj::opt(som::jsonGet(ch, "fromPath")) + "\t" +
          cj::opt(som::jsonGet(ch, "field")) + "\t" +
          cj::esc(som::jsonStrOr(ch, "section")) + "\t" +
          cj::opt(som::jsonGet(ch, "sectionId")) + "\t" +
          cj::opt(som::jsonGet(ch, "old")) + "\t" +
          cj::opt(som::jsonGet(ch, "new")));
        embedded(b, som::jsonGet(ch, "embedded"));
      }
      som::JsonRef renamed = som::jsonGet(cmp, "renamed");
      if (renamed != nullptr) {
        for (const auto& kv : renamed->object)
          w("RENAMED\t" + kv.first + "\t" + cj::dart(kv.second));
      }
      w("COUNT\t" + std::to_string(som::jsonArrayLen(changes)));
    } else if (kind == "roundEnd") {
      som::JsonRef r = som::jsonGet(e, "refused");
      if (!cj::isNull(r)) {
        w("REFUSED\t" + cj::dart(som::jsonGet(r, "code")) + "\t" +
          cj::opt(som::jsonGet(r, "concerns")) + "\t" +
          cj::opt(som::jsonGet(r, "message")));
        if (!cj::isNull(som::jsonGet(r, "set")))
          w("SET\t" + cj::text(som::jsonGet(r, "set")));
        continue;
      }
      w("REFUSED\t-");
      som::JsonRef res = som::jsonGet(e, "result");
      for (const auto& kv : som::jsonGet(res, "release")->object)
        w("RELEASE\t" + kv.first + "\t" + cj::opt(kv.second));
      w("ROUND\t" + cj::dart(som::jsonGet(res, "round")) + "\t" +
        cj::opt(som::jsonGet(res, "step")) + "\t" +
        cj::dart(som::jsonGet(res, "fromCommit")) + "\t" +
        cj::dart(som::jsonGet(res, "toCommit")));
      w("DOCUMENTS\t" + list(som::jsonGet(res, "documents")));
      som::JsonRef changes = som::jsonGet(res, "changes");
      for (std::size_t k = 0; k < som::jsonArrayLen(changes); k++) {
        som::JsonRef ch = som::jsonArrayAt(changes, k);
        w("ROUNDCHANGE\t" + cj::dart(som::jsonGet(ch, "document")) + "\t" +
          cj::dart(som::jsonGet(ch, "kind")) + "\t" +
          cj::dart(som::jsonGet(ch, "what")) + "\t" +
          cj::esc(som::jsonStrOr(ch, "path")) + "\t" +
          cj::opt(som::jsonGet(ch, "fromPath")) + "\t" +
          cj::opt(som::jsonGet(ch, "field")) + "\t" +
          cj::esc(som::jsonStrOr(ch, "section")) + "\t" +
          cj::esc(som::jsonStrOr(ch, "chain")) + "\t" +
          cj::opt(som::jsonGet(ch, "sectionId")) + "\t" +
          list(som::jsonGet(ch, "changeItems")) + "\t" +
          cj::dart(som::jsonGet(ch, "unattributed")) + "\t" +
          cj::opt(som::jsonGet(ch, "old")) + "\t" +
          cj::opt(som::jsonGet(ch, "new")));
        embedded(b, som::jsonGet(ch, "embedded"));
      }
      som::JsonRef sections = som::jsonGet(res, "sections");
      for (std::size_t k = 0; k < som::jsonArrayLen(sections); k++) {
        som::JsonRef s = som::jsonArrayAt(sections, k);
        const std::string n = cj::dart(som::jsonGet(s, "number"));
        w("SECTION\t" + n + "\t" + cj::dart(som::jsonGet(s, "document")) +
          "\t" + cj::esc(som::jsonStrOr(s, "path")) + "\t" +
          cj::esc(som::jsonStrOr(s, "chain")) + "\t" +
          list(som::jsonGet(s, "changes")));
        if (!cj::isNull(som::jsonGet(s, "start")))
          w("START\t" + n + "\t" + cj::esc(som::jsonStrOr(s, "start")));
        if (!cj::isNull(som::jsonGet(s, "now")))
          w("NOW\t" + n + "\t" + cj::esc(som::jsonStrOr(s, "now")));
      }
      som::JsonRef pw = som::jsonGet(res, "planningWrites");
      for (std::size_t k = 0; k < som::jsonArrayLen(pw); k++) {
        som::JsonRef x = som::jsonArrayAt(pw, k);
        w("PLANNING\t" + cj::dart(som::jsonGet(x, "document")) + "\t" +
          cj::esc(som::jsonStrOr(x, "path")) + "\t" +
          cj::opt(som::jsonGet(x, "address")) + "\t" +
          cj::esc(som::jsonStrOr(x, "pointer")) + "\t" +
          cj::dart(som::jsonGet(x, "kind")) + "\t" +
          json(som::jsonGet(x, "old")) + "\t" + json(som::jsonGet(x, "new")));
      }
      for (const auto& kv : som::jsonGet(res, "removed")->object) {
        for (std::size_t k = 0; k < som::jsonArrayLen(kv.second); k++) {
          som::JsonRef m = som::jsonArrayAt(kv.second, k);
          w("REMOVED\t" + kv.first + "\t" + cj::esc(som::jsonStrOr(m, "path")) +
            "\t" + cj::opt(som::jsonGet(m, "field")));
        }
      }
      for (const auto& kv : som::jsonGet(e, "documents")->object)
        w("DOCUMENT\t" + kv.first + "\t" + cj::esc(cj::dart(kv.second)));
      w("REPORT\t" + cj::esc(som::jsonStrOr(e, "report")));
      w("COUNT\t" + std::to_string(som::jsonArrayLen(changes)));
    }
  }
  return b;
}

} // namespace rnd

/* The round-end tier: round_end_cases.json. */
static void test_round_end(Checker& c) {
  som::JsonPtr file = read_json("round_end_cases.json");
  cm::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  const std::string corpus = emb::normalize(emb::absolute(g_corpus_dir));
  ctx.schemas = som::SpecSchemaResolver({corpus + "/change_schemas"}, corpus);
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "roundEnd." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(rnd::runCase(cc, ctx));
    } catch (const std::exception& e) {
      c.check(name, false, std::string("threw ") + e.what());
      outcome = cj::parse("{}");
    }
    outcomes.push_back(outcome);
    if (!outcome->object.empty()) {
      const std::string got = cj::text(outcome);
      const std::string want = cj::text(som::jsonGet(cc, "expect"));
      c.check(name, got == want, "got " + got + " want " + want);
    }
  }
  cj::checkLog(c, "roundEnd", "round_end", rnd::log(cases, outcomes),
               "UPDATE_ROUND_END");
}
