/* The consolidation tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ), included by
 * tests/conformance.cpp after conformance_release_folder.hpp:
 * `consolidate_cases.json` — consolidate over releases each read from the
 * corpus `PRM` (edited as the release-folder tier edits it) with the corpus
 * Blueprint — replayed as the Dart reference (`consolidate_case_runner.dart`)
 * replays it: every case's outcome against its `expect` (compact JSON, key
 * order included), and the log — `golden/consolidate/cpp.log` — against the
 * committed file and byte for byte against `golden/consolidate/dart.log`.
 *
 * `UPDATE_CONSOLIDATE=1` rewrites `cpp.log` from the outcomes. */

namespace cons {

inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  std::vector<som::SpecRelease> releases;
  som::JsonRef rs = som::jsonGet(c, "releases");
  for (std::size_t i = 0; i < som::jsonArrayLen(rs); i++) {
    som::JsonRef r = som::jsonArrayAt(rs, i);
    std::vector<som::SpecNamedDocument> docs;
    docs.emplace_back(som::jsonStrOr(r, "name"),
                      rfold::loadFile(ctx, "release/release.prm.tomspecs.yaml",
                                      som::jsonGet(r, "edits")));
    docs.emplace_back("release.sbp.tomspecs.yaml",
                      ctx.load("release/release.sbp.tomspecs.yaml"));
    std::optional<som::SpecRelease> release =
        som::SpecRelease::read(som::SpecDocumentSet(*ctx.model, docs));
    if (!release)
      throw std::runtime_error("a release without a PRM");
    releases.push_back(std::move(*release));
  }
  return som::consolidate(releases).toJson();
}

/* The log of every case, as `consolidateLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  auto ids = [](const som::JsonRef& v) {
    std::vector<std::string> l = cj::strList(v);
    if (l.empty())
      return std::string("-");
    std::string out;
    for (std::size_t i = 0; i < l.size(); i++)
      out += (i == 0 ? "" : ",") + l[i];
    return out;
  };
  auto each = [](const som::JsonRef& list, const auto& f) {
    for (std::size_t k = 0; k < som::jsonArrayLen(list); k++)
      f(som::jsonArrayAt(list, k));
  };
  w("# TomSpecs SOM consolidation \xE2\x80\x94 "
    "corpus/consolidate_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    auto g = [&e](const std::string& k) { return som::jsonGet(e, k); };
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    w("MAJOR\t" + cj::opt(g("product")) + "\t" + cj::opt(g("major")));
    w("RELEASES\t" + ids(g("releases")));
    w("LEFTOUT\t" + ids(g("leftOut")));
    const std::vector<std::pair<std::string, std::string>> tags = {
        {"FEATURE", "features"},
        {"REQUIREMENT", "requirements"},
        {"STAGE", "stages"}};
    for (const auto& tk : tags) {
      each(g(tk.second), [&](const som::JsonRef& x) {
        w(tk.first + "\t" + cj::dart(som::jsonGet(x, "id")) + "\t" +
          cj::opt(som::jsonGet(x, "deliveredBy")) + "\t" +
          ids(som::jsonGet(x, "deliveredIn")) + "\t" +
          ids(som::jsonGet(x, "switchedOffIn")) + "\t" +
          cj::dart(som::jsonGet(x, "planned")));
      });
    }
    each(g("items"), [&](const som::JsonRef& x) {
      w("ITEM\t" + cj::dart(som::jsonGet(x, "item")) + "\t" +
        cj::opt(som::jsonGet(x, "status")) + "\t" +
        cj::opt(som::jsonGet(x, "replaces")) + "\t" +
        ids(som::jsonGet(x, "deliveredIn")) + "\t" +
        ids(som::jsonGet(x, "lines")) + "\t" +
        ids(som::jsonGet(x, "replayedBy")));
    });
    som::JsonRef nd = g("notDelivered");
    each(som::jsonGet(nd, "items"), [&](const som::JsonRef& x) {
      w("NOTITEM\t" + cj::dart(som::jsonGet(x, "item")) + "\t" +
        cj::opt(som::jsonGet(x, "status")) + "\t" +
        cj::dart(som::jsonGet(x, "recorded")));
    });
    each(som::jsonGet(nd, "switchedOff"), [&](const som::JsonRef& x) {
      w("NOTFEATURE\t" + cj::dart(som::jsonGet(x, "feature")) + "\t" +
        cj::dart(som::jsonGet(x, "release")) + "\t" +
        cj::opt(som::jsonGet(x, "dependency")));
    });
    each(som::jsonGet(nd, "stages"),
         [&](const som::JsonRef& x) { w("NOTSTAGE\t" + cj::dart(x)); });
    each(g("openDependencyChanges"), [&](const som::JsonRef& x) {
      w("OPEN\t" + cj::dart(som::jsonGet(x, "release")) + "\t" +
        cj::dart(som::jsonGet(x, "id")) + "\t" +
        cj::opt(som::jsonGet(x, "status")) + "\t" +
        cj::opt(som::jsonGet(x, "title")));
    });
    each(g("findings"), [&](const som::JsonRef& f) {
      w("FINDING\t" + cj::dart(som::jsonGet(f, "code")) + "\t" +
        cj::dart(som::jsonGet(f, "release")) + "\t" +
        cj::opt(som::jsonGet(f, "concerns")) + "\t" +
        cj::esc(cj::dart(som::jsonGet(f, "message"))));
    });
  }
  return b;
}

} // namespace cons

/* The consolidation tier: consolidate_cases.json. */
static void test_consolidate(Checker& c) {
  som::JsonPtr file = read_json("consolidate_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "consolidate." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(cons::runCase(cc, ctx));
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
  cj::checkLog(c, "consolidate", "consolidate", cons::log(cases, outcomes),
               "UPDATE_CONSOLIDATE");
}
