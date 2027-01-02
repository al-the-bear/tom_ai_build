/* The change-set tier of the conformance corpus (`tom_specs_release_cycles.md`
 * §RCY-MOD, the planning of a release), included by tests/conformance.cpp
 * after conformance_release.hpp: `change_set_cases.json` — applyChangeSetOps
 * over the release tier's documents — replayed as the Dart reference
 * (`change_set_case_runner.dart`) replays it: every case's outcome against its
 * `expect` (compact JSON, key order included), and the log —
 * `golden/change_set/cpp.log` — against the committed file and byte for byte
 * against `golden/change_set/dart.log`.
 *
 * `UPDATE_CHANGE_SET=1` rewrites `cpp.log` from the outcomes. */

namespace cset {

inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  std::vector<std::pair<std::string, som::SpecDocument>> docs =
      ctx.documents({"release/release.prm.tomspecs.yaml",
                     "release/release.sbp.tomspecs.yaml"},
                    som::jsonGet(c, "edits"), std::nullopt);
  const som::SpecDocument* prm = nullptr;
  const som::SpecDocument* sbp = nullptr;
  for (const auto& kv : docs) {
    if (kv.first == "release.prm.tomspecs.yaml")
      prm = &kv.second;
    if (kv.first == "release.sbp.tomspecs.yaml")
      sbp = &kv.second;
  }
  const std::string before = som::documentJsonToCanonicalJson(prm->toJson());
  std::vector<som::SpecChangeSetOp> ops;
  som::JsonRef os = som::jsonGet(c, "ops");
  for (std::size_t i = 0; i < som::jsonArrayLen(os); i++)
    ops.push_back(som::SpecChangeSetOp::fromJson(som::jsonArrayAt(os, i)));
  try {
    som::SpecChangeSetResult r = som::applyChangeSetOps(
        *ctx.model, *prm, ops, som::jsonBoolOr(c, "blueprint") ? sbp : nullptr);
    if (som::documentJsonToCanonicalJson(prm->toJson()) != before)
      throw std::runtime_error("applyChangeSetOps changed its input");
    std::string changeSet = "null";
    if (r.prm) {
      std::vector<som::SpecNamedDocument> one;
      one.emplace_back("release.prm.tomspecs.yaml", *r.prm);
      std::optional<som::SpecRelease> release =
          som::SpecRelease::read(som::SpecDocumentSet(*ctx.model, one));
      std::vector<std::string> items;
      for (const som::SpecChangeItem& i : release->changeItems) {
        som::JsonPtr j = som::jsonParse(i.toJson(), nullptr);
        auto& o = j->object;
        o.erase(
            std::remove_if(o.begin(), o.end(),
                           [](const std::pair<std::string, som::JsonPtr>& e) {
                             return e.first == "defect" || e.first == "path";
                           }),
            o.end());
        items.push_back(cj::text(j));
      }
      changeSet = cj::arr(items);
    }
    return cj::obj({{"refused", "null"},
                    {"result", r.toJson()},
                    {"changeSet", changeSet}});
  } catch (const som::SpecChangeSetError& e) {
    return cj::obj(
        {{"refused", e.toJson()}, {"result", "null"}, {"changeSet", "null"}});
  }
}

/* The log of every case, as `changeSetLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM change set \xE2\x80\x94 corpus/change_set_cases.json.");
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
    w("RESULT\t" + cj::dart(som::jsonGet(result, "applied")) + "\t" +
      cj::dart(som::jsonGet(result, "featureCheck")));
    som::JsonRef ops = som::jsonGet(result, "ops");
    for (std::size_t k = 0; k < som::jsonArrayLen(ops); k++)
      w("OP\t" + cj::esc(cj::text(som::jsonArrayAt(ops, k))));
    som::JsonRef cs = som::jsonGet(e, "changeSet");
    w("CHANGESET\t" +
      (cj::isNull(cs) ? std::string("-") : cj::esc(cj::text(cs))));
  }
  return b;
}

} // namespace cset

/* The change-set tier: change_set_cases.json. */
static void test_change_set(Checker& c) {
  som::JsonPtr file = read_json("change_set_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "change_set." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(cset::runCase(cc, ctx));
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
  cj::checkLog(c, "change_set", "change_set", cset::log(cases, outcomes),
               "UPDATE_CHANGE_SET");
}
