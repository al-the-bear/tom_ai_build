/* The release-views tier of the conformance corpus, included by
 * tests/conformance.cpp: `releaseView` (the view filter over feature
 * membership) and `specTrace` (from a change item or a section to its
 * sections, areas, code and tests, with the trace strip) —
 * `release_views_cases.json` over its own model and document
 * (`release_views.meta.json`,
 * `release_views/release_views.sbp.tomspecs.yaml`), replayed as the Dart
 * reference (`release_views_case_runner.dart`) replays it: every case's
 * outcome against its `expect` (compact JSON, key order included), and the
 * log — `golden/release_views/cpp.log` — against the committed file and
 * byte for byte against `golden/release_views/dart.log`.
 *
 * `UPDATE_RELEASE_VIEWS=1` rewrites `cpp.log` from the outcomes. */

namespace relviews {

/* The items `doc` keeps, in path order, with their headlines. */
inline std::string kept(const som::SpecDocument& doc) {
  std::vector<std::string> out;
  std::vector<std::string> lists = doc.listPaths();
  std::sort(lists.begin(), lists.end());
  for (const std::string& list : lists) {
    for (const std::string& item : doc.listItems(list))
      out.push_back(cj::obj({{"path", cj::str(item)},
                             {"id", cj::str(som::specItemIdOf(doc, item))},
                             {"headline", cj::optStr(doc.headlineOpt(item))}}));
  }
  return cj::arr(out);
}

inline std::string runCase(const som::JsonRef& c, const som::SpecModel& model,
                           const som::SomMetaTree& tree) {
  const std::string text =
      read_corpus("release_views/release_views.sbp.tomspecs.yaml");
  std::string err;
  std::optional<som::SpecDocument> d =
      som::SpecDocument::fromYaml(text, tree, &err);
  if (!d)
    throw std::runtime_error("release_views document: " + err);
  (void)model;
  std::map<std::string, som::SpecDocument> docs;
  docs.emplace("release_views.sbp.tomspecs.yaml", std::move(*d));
  if (som::jsonStrOr(c, "kind") == "view") {
    const std::string* path = cj::strAt(c, "path");
    std::optional<som::SpecReleaseViewLater> later =
        som::specReleaseViewLaterByName(som::jsonStrOr(c, "later"));
    if (!later)
      throw std::runtime_error("unknown later " + som::jsonStrOr(c, "later"));
    som::SpecReleaseView v = som::releaseView(
        docs, cj::strList(som::jsonGet(c, "features")), *later,
        path ? std::optional<std::string>(*path) : std::nullopt);
    cj::Obj ds;
    for (const auto& kv : v.documents)
      ds.emplace_back(kv.first, kept(kv.second));
    std::string json = v.toJson();
    json.pop_back();
    return json + ",\"documents\":" + cj::obj(ds) + "}";
  }
  som::SpecTraceInputs in;
  auto list = [&](const std::string& key) -> som::JsonRef {
    som::JsonRef v = som::jsonGet(c, key);
    return cj::isNull(v) ? nullptr : v;
  };
  if (som::JsonRef rs = list("routes")) {
    in.routes.emplace();
    for (std::size_t i = 0; i < som::jsonArrayLen(rs); i++) {
      som::JsonRef r = som::jsonArrayAt(rs, i);
      in.routes->push_back(som::SpecTraceRoute{
          som::jsonStrOr(r, "path"), som::jsonStrOr(r, "area"),
          som::jsonStrOr(r, "irDocument")});
    }
  }
  if (som::JsonRef es = list("extracts")) {
    in.extracts.emplace();
    for (std::size_t i = 0; i < som::jsonArrayLen(es); i++) {
      som::JsonRef e = som::jsonArrayAt(es, i);
      in.extracts->push_back(som::SpecTraceExtractEntry{
          som::jsonStrOr(e, "area"), som::jsonStrOr(e, "path"),
          som::jsonStrOr(e, "sectionId")});
    }
  }
  in.backlinks = list("backlinks");
  if (som::JsonRef ts = list("tests")) {
    in.tests.emplace();
    for (std::size_t i = 0; i < som::jsonArrayLen(ts); i++) {
      som::JsonRef t = som::jsonArrayAt(ts, i);
      som::SpecImpactTestMapping m;
      m.test = som::jsonStrOr(t, "test");
      m.sections = cj::strList(som::jsonGet(t, "sections"));
      in.tests->push_back(std::move(m));
    }
  }
  if (som::JsonRef rs = list("runs")) {
    in.runs.emplace();
    for (std::size_t i = 0; i < som::jsonArrayLen(rs); i++) {
      som::JsonRef r = som::jsonArrayAt(rs, i);
      in.runs->push_back(som::SpecTraceRun{som::jsonStrOr(r, "test"),
                                           som::jsonStrOr(r, "result")});
    }
  }
  som::JsonRef phase = som::jsonGet(c, "phase");
  if (!cj::isNull(phase))
    in.phase = (int)phase->integer;
  som::JsonRef items = som::jsonGet(c, "changeItems");
  for (std::size_t i = 0; i < som::jsonArrayLen(items); i++) {
    som::JsonRef x = som::jsonArrayAt(items, i);
    som::SpecChangeItem item;
    item.id = som::jsonStrOr(x, "id");
    item.category = cj::optStrAt(x, "category");
    som::SpecDefectDetail defect;
    som::JsonRef ev = som::jsonGet(x, "evidence");
    for (std::size_t k = 0; k < som::jsonArrayLen(ev); k++) {
      som::JsonRef e = som::jsonArrayAt(ev, k);
      som::SpecEvidenceRun run;
      run.side = cj::optStrAt(e, "side");
      run.result = cj::optStrAt(e, "result");
      defect.evidence.push_back(std::move(run));
    }
    item.defect = std::move(defect);
    in.changeItems.push_back(std::move(item));
  }
  return som::specTrace(docs, cj::optStrAt(c, "item"),
                        cj::optStrAt(c, "section"), in)
      .toJson();
}

/* A list joined with `,`, `-` when empty; any other value as Dart prints it.
 */
inline std::string ids(const som::JsonRef& v) {
  if (v == nullptr || v->type != som::JsonType::Array)
    return cj::dart(v);
  if (som::jsonArrayLen(v) == 0)
    return "-";
  std::string out;
  for (std::size_t i = 0; i < som::jsonArrayLen(v); i++)
    out += (i == 0 ? "" : ",") + cj::dart(som::jsonArrayAt(v, i));
  return out;
}

/* The log of every case, as `releaseViewsLog` of the Dart runner writes it.
 */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM release views and traces \xE2\x80\x94 "
    "corpus/release_views_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    auto g = [&e](const std::string& k) { return som::jsonGet(e, k); };
    const std::string kind = som::jsonStrOr(c, "kind");
    w("CASE\t" + std::to_string(i) + "\t" + kind + "\t" +
      som::jsonStrOr(c, "name"));
    if (kind == "view") {
      w("FEATURES\t" + ids(g("features")));
      w("DEFERRED\t" + ids(g("deferred")));
      som::JsonRef items = g("items");
      for (std::size_t k = 0; k < som::jsonArrayLen(items); k++) {
        som::JsonRef x = som::jsonArrayAt(items, k);
        w("ITEM\t" + cj::dart(som::jsonGet(x, "document")) + "\t" +
          cj::dart(som::jsonGet(x, "id")) + "\t" +
          cj::dart(som::jsonGet(x, "state")) + "\t" +
          ids(som::jsonGet(x, "features")));
      }
      som::JsonRef docs = g("documents");
      if (docs != nullptr) {
        for (const auto& kv : docs->object) {
          for (std::size_t k = 0; k < som::jsonArrayLen(kv.second); k++) {
            som::JsonRef x = som::jsonArrayAt(kv.second, k);
            w("KEPT\t" + kv.first + "\t" + cj::dart(som::jsonGet(x, "id")) +
              "\t" + cj::opt(som::jsonGet(x, "headline")));
          }
        }
      }
      continue;
    }
    som::JsonRef sections = g("sections");
    for (std::size_t k = 0; k < som::jsonArrayLen(sections); k++) {
      som::JsonRef s = som::jsonArrayAt(sections, k);
      w("SECTION\t" + cj::dart(som::jsonGet(s, "document")) + "\t" +
        cj::dart(som::jsonGet(s, "path")) + "\t" +
        cj::dart(som::jsonGet(s, "sectionId")) + "\t" +
        ids(som::jsonGet(s, "changeItems")));
    }
    w("ITEMS\t" + ids(g("items")));
    som::JsonRef areas = g("areas");
    std::string a;
    if (areas != nullptr && areas->type == som::JsonType::Array) {
      if (som::jsonArrayLen(areas) == 0)
        a = "-";
      for (std::size_t k = 0; k < som::jsonArrayLen(areas); k++) {
        som::JsonRef x = som::jsonArrayAt(areas, k);
        a += (k == 0 ? "" : ",") + cj::dart(som::jsonGet(x, "area")) + ":" +
             cj::dart(som::jsonGet(x, "irDocument"));
      }
    } else {
      a = cj::dart(areas);
    }
    w("AREAS\t" + a);
    w("EXTRACTS\t" + ids(g("extractAreas")));
    w("CODE\t" + ids(g("code")));
    w("TESTS\t" + ids(g("tests")));
    som::JsonRef strip = g("strip");
    std::string st;
    const std::vector<std::string>& cols = som::traceStripColumns();
    for (std::size_t k = 0; k < cols.size(); k++)
      st += (k == 0 ? "" : ",") + cols[k] + "=" +
            cj::dart(som::jsonGet(strip, cols[k]));
    w("STRIP\t" + st);
  }
  return b;
}

} // namespace relviews

/* The release-views tier: release_views_cases.json. */
static void test_release_views(Checker& c) {
  som::JsonPtr file = read_json("release_views_cases.json");
  std::unique_ptr<som::SpecModel> model =
      cj::loadModel(som::jsonStrOr(file, "model"));
  std::string err;
  std::unique_ptr<som::SomMetaTree> tree =
      som::somBuildMetaTree(*model, "D00SolutionBlueprint", &err);
  if (!tree) {
    c.check("release_views: meta tree", false, err);
    return;
  }
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "release_views." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(relviews::runCase(cc, *model, *tree));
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
  cj::checkLog(c, "release_views", "release_views",
               relviews::log(cases, outcomes), "UPDATE_RELEASE_VIEWS");
}
