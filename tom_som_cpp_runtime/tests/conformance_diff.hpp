/* The semantic-diff tier of the conformance corpus (RC-T1,
 * `tom_specs_release_cycles.md`), included by tests/conformance.cpp after
 * conformance_change_marks.hpp: `diff_cases.json`, its model
 * `change_marks.meta.json` and the schemas `change_schemas/`, replayed as the
 * Dart reference (`diff_case_runner.dart`) replays them — specDiff and
 * specDiffMarkdown; every case's outcome against its `expect` (compact JSON,
 * key order included), and the log of the outcomes — `golden/diff/cpp.log` —
 * against the committed file and byte for byte against `golden/diff/dart.log`.
 *
 * `dfc::loadCaseDocument` builds a case document as the Dart round-end
 * runner's `loadCaseDocument` does (`{name, file, edits}`, `file` null for an
 * empty start; plain and marked edits); the other release tiers reuse it.
 *
 * `UPDATE_DIFF=1` rewrites `cpp.log` from the outcomes. */

namespace dfc {

/* The change time of the case documents' marked edits. */
const char* const kAt = "2027-03-01T10:00+01:00";

/* The document `d` (`{name, file, edits}`) of a case: the corpus file `file`
 * (an empty document for null) with `edits` applied, the marked ones
 * (`mark...`) through a SpecChangeWriter naming the edit's `items` (default
 * `CHI-ITEM-3`), author `alice`, at kAt. */
inline som::SpecDocument loadCaseDocument(cm::Ctx& ctx, const som::JsonRef& d) {
  const std::string* file = cj::strAt(d, "file");
  som::SpecDocument doc =
      file == nullptr ? som::SpecDocument() : ctx.load(*file, nullptr);
  auto writer = [&](const som::JsonRef& e) {
    som::SpecChangeContext c;
    som::JsonRef items = som::jsonGet(e, "items");
    c.changeItems = cj::isNull(items) ? std::vector<std::string>{"CHI-ITEM-3"}
                                      : cj::strList(items);
    c.author = "alice";
    c.at = kAt;
    return som::SpecChangeWriter(doc, c, ctx.model.get(), &ctx.schemas);
  };
  som::JsonRef edits = som::jsonGet(d, "edits");
  for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
    som::JsonRef e = som::jsonArrayAt(edits, i);
    const std::string p = som::jsonStrOr(e, "path");
    const std::string op = som::jsonStrOr(e, "op");
    const std::string v = som::jsonStrOr(e, "value");
    const std::optional<std::string> sectionId = cj::optStrAt(e, "sectionId");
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
      if (sectionId)
        doc.addListItemWithSectionId(p, *sectionId);
      else
        doc.addListItem(p);
    } else if (op == "removeItem") {
      doc.removeListItem(p);
    } else if (op == "moveItem") {
      doc.moveListItem(*ctx.model, p, cm::intOf(som::jsonGet(e, "toIndex")));
    } else if (op == "itemId") {
      doc.setItemSectionId(p, som::jsonStrOr(e, "sectionId"));
    } else if (op == "clear") {
      doc.removeValuesUnder(p);
    } else if (op == "markContent") {
      writer(e).setContent(p, v);
    } else if (op == "markFormField") {
      writer(e).setFormField(p, som::jsonStrOr(e, "field"), v);
    } else if (op == "markHeadline") {
      writer(e).setHeadline(p, v);
    } else if (op == "markAddItem") {
      writer(e).addListItem(p, sectionId);
    } else if (op == "markRemoveItem") {
      writer(e).removeListItem(p);
    } else if (op == "markMoveItem") {
      writer(e).moveListItem(*ctx.model, p,
                             cm::intOf(som::jsonGet(e, "toIndex")));
    } else if (op == "markItemId") {
      writer(e).setItemSectionId(p, som::jsonStrOr(e, "sectionId"));
    } else if (op == "markEmbedded") {
      writer(e).setEmbedded(p, som::jsonGet(e, "value"));
    } else {
      throw std::runtime_error("unknown edit " + op);
    }
  }
  return doc;
}

/* The named documents of the list `list` of case documents. */
inline std::vector<som::SpecNamedDocument> documents(cm::Ctx& ctx,
                                                     const som::JsonRef& list) {
  std::vector<som::SpecNamedDocument> docs;
  for (std::size_t i = 0; i < som::jsonArrayLen(list); i++) {
    som::JsonRef d = som::jsonArrayAt(list, i);
    docs.emplace_back(som::jsonStrOr(d, "name"), loadCaseDocument(ctx, d));
  }
  return docs;
}

inline std::string runCase(const som::JsonRef& c, cm::Ctx& ctx) {
  try {
    const som::SpecDiff diff =
        som::specDiff(*ctx.model, documents(ctx, som::jsonGet(c, "from")),
                      documents(ctx, som::jsonGet(c, "to")), "from", "to",
                      *som::specDiffMarksByName(som::jsonStrOr(c, "marks")),
                      cj::optStrAt(c, "path"), &ctx.schemas);
    return cj::obj({{"refused", "null"},
                    {"result", diff.toJson()},
                    {"markdown", cj::str(som::specDiffMarkdown(diff))}});
  } catch (const som::SpecDiffRefusal& e) {
    return cj::obj(
        {{"refused", e.toJson()}, {"result", "null"}, {"markdown", "null"}});
  }
}

/* The log of every case, as `diffLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM semantic diff \xE2\x80\x94 corpus/diff_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    som::JsonRef r = som::jsonGet(e, "refused");
    if (!cj::isNull(r)) {
      w("REFUSED\t" + cj::dart(som::jsonGet(r, "code")) + "\t" +
        cj::esc(cj::dart(som::jsonGet(r, "message"))));
      continue;
    }
    som::JsonRef result = som::jsonGet(e, "result");
    som::JsonRef docs = som::jsonGet(result, "documents");
    for (std::size_t k = 0; k < som::jsonArrayLen(docs); k++) {
      som::JsonRef d = som::jsonArrayAt(docs, k);
      w("DOCUMENT\t" + cj::dart(som::jsonGet(d, "document")) + "\t" +
        cj::dart(som::jsonGet(d, "root")));
      som::JsonRef changes = som::jsonGet(d, "changes");
      for (std::size_t j = 0; j < som::jsonArrayLen(changes); j++)
        w("CHANGE\t" + cj::esc(cj::text(som::jsonArrayAt(changes, j))));
    }
    w("COUNTS\t" + cj::text(som::jsonGet(result, "counts")));
    w("MARKDOWN\t" + cj::esc(som::jsonStrOr(e, "markdown")));
  }
  return b;
}

} // namespace dfc

/* The semantic-diff tier: diff_cases.json. */
static void test_diff(Checker& c) {
  som::JsonPtr data = read_json("diff_cases.json");
  cm::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(data, "model"));
  const std::string corpus = emb::normalize(emb::absolute(g_corpus_dir));
  ctx.schemas = som::SpecSchemaResolver(
      {corpus + "/" + som::jsonStrOr(data, "schemas")}, corpus);
  som::JsonRef cases = som::jsonGet(data, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "diff." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(dfc::runCase(cc, ctx));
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
  cj::checkLog(c, "diff", "diff", dfc::log(cases, outcomes), "UPDATE_DIFF");
}
