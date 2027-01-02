/* The release-report tier of the conformance corpus (BP-9,
 * `tom_specs_release_cycles.md` §RCY-MRK-REP), included by
 * tests/conformance.cpp after conformance_round_end.hpp:
 * `release_report_cases.json` — releaseReport: the round reports in the order
 * given, the base-to-release report, the completeness check and the index —
 * replayed as the Dart reference (`release_report_case_runner.dart`) replays
 * it. The round reports are those of `section_history_cases.json` (by index);
 * documents are built as the round-end tier builds them. Every case's outcome
 * is compared with its `expect` (compact JSON, key order included), and the
 * log of the outcomes — `golden/release_report/cpp.log` — against the
 * committed file and byte for byte against `golden/release_report/dart.log`.
 *
 * `UPDATE_RELEASE_REPORT=1` rewrites `cpp.log` from the outcomes. */

namespace rr {

inline std::string refused(const std::string& code,
                           const std::string& message) {
  return cj::obj({{"refused", cj::obj({{"code", cj::str(code)},
                                       {"message", cj::str(message)}})},
                  {"result", "null"},
                  {"files", "null"},
                  {"baseToRelease", "null"},
                  {"index", "null"}});
}

inline std::string runCase(const som::JsonRef& c, cm::Ctx& ctx,
                           const som::JsonRef& reports) {
  try {
    std::vector<std::pair<std::string, std::string>> rounds;
    som::JsonRef idx = som::jsonGet(c, "rounds");
    for (std::size_t k = 0; k < som::jsonArrayLen(idx); k++) {
      som::JsonRef r = som::jsonArrayAt(
          reports,
          static_cast<std::size_t>(*som::jsonAsI64(som::jsonArrayAt(idx, k))));
      rounds.emplace_back(som::jsonStrOr(r, "name"), som::jsonStrOr(r, "text"));
    }
    std::optional<rnd::Docs> base;
    if (!cj::isNull(som::jsonGet(c, "base")))
      base = rnd::docsOf(ctx, som::jsonGet(c, "base"));
    rnd::Docs release = rnd::docsOf(ctx, som::jsonGet(c, "release"));
    const std::vector<som::SpecReleaseArtefactPart> artefacts = {
        {"extracts", false, "no --extracts given"},
        {"ir", true, "1 file(s), +3 -1 lines"}};
    som::SpecReleaseReport r = som::releaseReport(
        *ctx.model, rounds, base, release, "tom_uam", "1.1.0",
        cj::optStrAt(c, "kind"), cj::optStrAt(c, "baseVersion"), artefacts,
        &ctx.schemas, cj::strList(som::jsonGet(c, "notCovered")));
    std::vector<std::string> files;
    for (const auto& f : r.rounds)
      files.push_back(f.first);
    return cj::obj({{"refused", "null"},
                    {"result", r.toJson()},
                    {"files", cj::strs(files)},
                    {"baseToRelease", cj::str(r.baseToRelease.report)},
                    {"index", cj::str(r.index)}});
  } catch (const som::SpecSectionHistoryRefusal& e) {
    return refused(som::specSectionHistoryRefusalCodeName(e.code), e.what());
  } catch (const som::SpecRoundEndRefusal& e) {
    return refused(som::specRoundEndRefusalCodeName(e.code), e.what());
  }
}

/* The log of every case, as `releaseReportLog` of the Dart runner writes
 * it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM release report \xE2\x80\x94 "
    "corpus/release_report_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    if (e == nullptr || e->object.empty())
      continue;
    som::JsonRef r = som::jsonGet(e, "refused");
    if (!cj::isNull(r)) {
      w("REFUSED\t" + cj::dart(som::jsonGet(r, "code")) + "\t" +
        cj::esc(cj::dart(som::jsonGet(r, "message"))));
      continue;
    }
    std::string files;
    const std::vector<std::string> fs = cj::strList(som::jsonGet(e, "files"));
    for (std::size_t k = 0; k < fs.size(); k++)
      files += (k == 0 ? "" : ",") + fs[k];
    w("RESULT\t" + cj::esc(cj::text(som::jsonGet(e, "result"))));
    w("FILES\t" + files);
    w("BASE-TO-RELEASE\t" + cj::esc(som::jsonStrOr(e, "baseToRelease")));
    w("INDEX\t" + cj::esc(som::jsonStrOr(e, "index")));
  }
  return b;
}

} // namespace rr

/* The release-report tier: release_report_cases.json. */
static void test_release_report(Checker& c) {
  som::JsonPtr file = read_json("release_report_cases.json");
  som::JsonPtr reportsFile = read_json(som::jsonStrOr(file, "reports"));
  som::JsonRef reports = som::jsonGet(reportsFile, "reports");
  cm::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  const std::string corpus = emb::normalize(emb::absolute(g_corpus_dir));
  ctx.schemas = som::SpecSchemaResolver({corpus + "/change_schemas"}, corpus);
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "releaseReport." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(rr::runCase(cc, ctx, reports));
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
  cj::checkLog(c, "releaseReport", "release_report", rr::log(cases, outcomes),
               "UPDATE_RELEASE_REPORT");
}
