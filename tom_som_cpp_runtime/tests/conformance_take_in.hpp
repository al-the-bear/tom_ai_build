/* The take-in tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-PAR-TAK), included by tests/conformance.cpp after
 * conformance_three_way_merge.hpp: `take_in_cases.json` — takeIn over the
 * change-marks tier's model and documents — replayed as the Dart reference
 * (`take_in_case_runner.dart`) replays it: every case's outcome against its
 * `expect`, and the log — `golden/take_in/cpp.log` — against the committed
 * file and byte for byte against `golden/take_in/dart.log`.
 *
 * `UPDATE_TAKE_IN=1` rewrites `cpp.log` from the outcomes. */

namespace tki {

/* The outcome of case `c` of `take_in_cases.json`. */
inline std::string runCase(const som::JsonRef& c, cm::Ctx& ctx) {
  auto side = [&](const som::JsonRef& s) {
    som::SpecTakeInSide out;
    out.documents.emplace_back(
        "a.sbp.tomspecs.yaml",
        twm::loadCaseDocument(ctx, som::jsonGet(s, "sbp")));
    out.prm = twm::loadCaseDocument(ctx, som::jsonGet(s, "prm"));
    return out;
  };
  som::SpecTakeInOptions o;
  const som::JsonRef others = som::jsonGet(c, "others");
  for (std::size_t i = 0; i < som::jsonArrayLen(others); i++)
    o.others.push_back(twm::loadCaseDocument(ctx, som::jsonArrayAt(others, i)));
  const som::JsonRef impact = som::jsonGet(c, "impact");
  o.impact = cj::isNull(impact) ? nullptr : impact;
  const som::JsonRef phase = som::jsonGet(c, "phase");
  if (!cj::isNull(phase))
    o.phase = static_cast<int>(*som::jsonAsI64(phase));
  o.date = "2027-03-01";
  o.author = "alice";
  o.at = twm::kAt;
  o.schemas = &ctx.schemas;
  cj::Obj out;
  try {
    const som::SpecTakeInResult r = som::takeIn(
        *ctx.model, side(som::jsonGet(c, "release")),
        side(som::jsonGet(c, "from")), side(som::jsonGet(c, "base")), o);
    cj::Obj docs;
    for (const std::string& n : r.changed)
      docs.emplace_back(n, cj::str(twm::yamlOf(ctx, *r.document(n))));
    out.emplace_back("refused", "null");
    out.emplace_back("result", r.toJson());
    out.emplace_back("documents", cj::obj(docs));
    out.emplace_back("prm", r.prm ? cj::str(twm::yamlOf(ctx, *r.prm)) : "null");
  } catch (const som::SpecTakeInRefusal& e) {
    out.emplace_back("refused", e.toJson());
    out.emplace_back("result", "null");
    out.emplace_back("documents", "null");
    out.emplace_back("prm", "null");
  }
  return cj::obj(out);
}

/* The log of every case, as `takeInLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM take-in \xE2\x80\x94 corpus/take_in_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    const som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    const som::JsonRef r = som::jsonGet(e, "refused");
    if (!cj::isNull(r)) {
      w("REFUSED\t" + cj::dart(som::jsonGet(r, "code")) + "\t" +
        cj::esc(cj::dart(som::jsonGet(r, "message"))));
      continue;
    }
    w("RESULT\t" + cj::esc(cj::text(som::jsonGet(e, "result"))));
    const som::JsonRef docs = som::jsonGet(e, "documents");
    if (docs != nullptr) {
      for (const auto& kv : docs->object)
        w("DOCUMENT\t" + kv.first + "\t" + cj::esc(cj::dart(kv.second)));
    }
    const som::JsonRef prm = som::jsonGet(e, "prm");
    w("PRM\t" + cj::esc(cj::isNull(prm) ? "-" : cj::dart(prm)));
  }
  return b;
}

} // namespace tki

/* The take-in tier: take_in_cases.json. */
static void test_take_in(Checker& c) {
  twm::runFile(c, "take_in_cases.json", "take_in", "takeIn", tki::runCase,
               tki::log, "UPDATE_TAKE_IN");
}
