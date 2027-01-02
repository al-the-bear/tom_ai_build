/* The section-history tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-MRK-RND; the report format,
 * `tom_specs_change_report.md`), included by tests/conformance.cpp:
 * `section_history_cases.json` — the text readers releaseChangeMarksOf and
 * conflictBlocksOf, SpecChangeReport::read and sectionHistory — replayed as
 * the Dart reference (`section_history_case_runner.dart`) replays it: every
 * case's outcome against its `expect` (compact JSON, key order included), and
 * the log of the outcomes — `golden/section_history/cpp.log` — against the
 * committed file and byte for byte against `golden/section_history/dart.log`.
 *
 * `UPDATE_SECTION_HISTORY=1` rewrites `cpp.log` from the outcomes. */

namespace sh {

inline som::SpecChangeReport report(const som::JsonRef& reports, long long i) {
  som::JsonRef r = som::jsonArrayAt(reports, static_cast<std::size_t>(i));
  return som::SpecChangeReport::read(som::jsonStrOr(r, "text"),
                                     som::jsonStrOr(r, "name"));
}

inline std::string runCase(const som::JsonRef& c, const som::JsonRef& reports) {
  const std::string kind = som::jsonStrOr(c, "kind");
  if (kind == "marks") {
    std::vector<std::string> rows;
    for (const std::string& t : cj::strList(som::jsonGet(c, "texts"))) {
      std::vector<std::string> marks;
      for (const som::SpecReleaseChangeMark& m : som::releaseChangeMarksOf(t))
        marks.push_back(m.toJson());
      rows.push_back(cj::arr(
          {cj::str(t), cj::arr(marks), cj::strs(som::conflictBlocksOf(t))}));
    }
    return cj::obj({{"rows", cj::arr(rows)}});
  }
  if (kind == "read") {
    try {
      som::SpecChangeReport r =
          report(reports, *som::jsonAsI64(som::jsonGet(c, "report")));
      std::vector<std::string> sections;
      for (const som::SpecChangeReportSection& s : r.sections)
        sections.push_back(s.toJson());
      return cj::obj({{"refused", "null"},
                      {"report", cj::obj({{"name", cj::str(r.name)},
                                          {"data", cj::text(r.data)},
                                          {"sections", cj::arr(sections)}})}});
    } catch (const som::SpecSectionHistoryRefusal& e) {
      return cj::obj({{"refused", e.toJson()}, {"report", "null"}});
    }
  }
  if (kind == "history") {
    try {
      std::vector<som::SpecChangeReport> rs;
      som::JsonRef idx = som::jsonGet(c, "reports");
      for (std::size_t k = 0; k < som::jsonArrayLen(idx); k++)
        rs.push_back(
            report(reports, *som::jsonAsI64(som::jsonArrayAt(idx, k))));
      som::SpecSectionHistory h = som::sectionHistory(
          rs, som::jsonStrOr(c, "section"), cj::optStrAt(c, "chain"),
          cj::optStrAt(c, "document"));
      return cj::obj(
          {{"refused", "null"},
           {"result", h.toJson()},
           {"markdown", h.markdown ? cj::str(*h.markdown) : "null"}});
    } catch (const som::SpecSectionHistoryRefusal& e) {
      return cj::obj(
          {{"refused", e.toJson()}, {"result", "null"}, {"markdown", "null"}});
    }
  }
  throw std::runtime_error("unknown case kind " + kind);
}

/* The log of every case, as `sectionHistoryLog` of the Dart runner writes
 * it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM section history \xE2\x80\x94 "
    "corpus/section_history_cases.json.");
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
    if (kind == "marks") {
      som::JsonRef rows = som::jsonGet(e, "rows");
      for (std::size_t k = 0; k < som::jsonArrayLen(rows); k++) {
        som::JsonRef r = som::jsonArrayAt(rows, k);
        w("ROW\t" + cj::esc(cj::dart(som::jsonArrayAt(r, 0))) + "\t" +
          cj::esc(cj::text(som::jsonArrayAt(r, 1))) + "\t" +
          cj::esc(cj::text(som::jsonArrayAt(r, 2))));
      }
    } else if (kind == "read") {
      w("REFUSED\t" + cj::esc(cj::text(som::jsonGet(e, "refused"))));
      som::JsonRef r = som::jsonGet(e, "report");
      if (!cj::isNull(r)) {
        w("DATA\t" + cj::esc(cj::text(som::jsonGet(r, "data"))));
        w("SECTIONS\t" + cj::esc(cj::text(som::jsonGet(r, "sections"))));
      }
    } else if (kind == "history") {
      w("REFUSED\t" + cj::esc(cj::text(som::jsonGet(e, "refused"))));
      w("RESULT\t" + cj::esc(cj::text(som::jsonGet(e, "result"))));
      som::JsonRef md = som::jsonGet(e, "markdown");
      w("MARKDOWN\t" +
        (cj::isNull(md) ? std::string("-") : cj::esc(cj::dart(md))));
    }
  }
  return b;
}

} // namespace sh

/* The section-history tier: section_history_cases.json. */
static void test_section_history(Checker& c) {
  som::JsonPtr file = read_json("section_history_cases.json");
  som::JsonRef reports = som::jsonGet(file, "reports");
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "sectionHistory." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(sh::runCase(cc, reports));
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
  cj::checkLog(c, "sectionHistory", "section_history", sh::log(cases, outcomes),
               "UPDATE_SECTION_HISTORY");
}
