/* The candidates-sync tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
 * :spec-candidates-sync`), included by tests/conformance.cpp:
 * planCandidatesSync over `candidates_sync_cases.json` (model
 * `candidates_sync.meta.json`; documents under `candidates_sync/`: the
 * Blueprint, the released `PRM` 1.0.0 and the `PRM` 1.1.0 still in work),
 * replayed as the Dart reference (`candidates_sync_case_runner.dart`) replays
 * it: every case's outcome against its `expect` (compact JSON, key order
 * included), and the log — `golden/candidates_sync/cpp.log` — against the
 * committed file and byte for byte against `golden/candidates_sync/dart.log`.
 *
 * A case: `name`; `documents` and `edits` (the Blueprint); `releases`
 * [{documents, edits}]; `todos`; `options` (`quest`, `product`,
 * `blueprintSource`); `expect` `{plan}`.
 *
 * `UPDATE_CANDIDATES_SYNC=1` rewrites `cpp.log` from the outcomes. Uses
 * rel::Ctx (conformance_release.hpp). */

namespace candsync {

const char* const kSbp = "candidates_sync.sbp.tomspecs.yaml";

/* The outcome of case `c`, as its `expect`. */
inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  auto docs = ctx.documents(cj::strList(som::jsonGet(c, "documents")),
                            som::jsonGet(c, "edits"), std::nullopt);
  const som::SpecDocument* sbp = nullptr;
  for (const auto& d : docs) {
    if (d.first == kSbp)
      sbp = &d.second;
  }
  if (sbp == nullptr)
    throw std::runtime_error("a case without its Blueprint");
  som::SpecCandidatesSyncOptions options;
  som::JsonRef rs = som::jsonGet(c, "releases");
  for (std::size_t i = 0; i < som::jsonArrayLen(rs); i++) {
    som::JsonRef r = som::jsonArrayAt(rs, i);
    std::optional<som::SpecRelease> release = som::SpecRelease::read(
        ctx.set(cj::strList(som::jsonGet(r, "documents")),
                som::jsonGet(r, "edits"), std::nullopt));
    if (!release)
      throw std::runtime_error("a release without a PRM");
    options.releases.push_back(std::move(*release));
  }
  som::JsonRef ts = som::jsonGet(c, "todos");
  for (std::size_t i = 0; i < som::jsonArrayLen(ts); i++)
    options.todos.push_back(
        som::SpecDepTodo::fromJson(som::jsonArrayAt(ts, i)));
  som::JsonRef o = som::jsonGet(c, "options");
  options.quest = som::jsonStrOr(o, "quest");
  options.product = som::jsonStrOr(o, "product");
  options.blueprintSource = som::jsonStrOr(o, "blueprintSource");
  som::SpecCandidatesSyncPlan plan =
      som::planCandidatesSync(*sbp, *ctx.model, options);
  return cj::obj({{"plan", plan.toJson()}});
}

/* The log of every case, as `candidatesSyncLog` of the Dart runner writes
 * it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM candidates sync \xE2\x80\x94 "
    "corpus/candidates_sync_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    som::JsonRef plan = som::jsonGet(outcomes[i], "plan");
    std::string releases;
    for (const std::string& r : cj::strList(som::jsonGet(plan, "releases")))
      releases += (releases.empty() ? "" : ",") + r;
    som::JsonRef group = som::jsonGet(plan, "candidatesGroup");
    w("R\t" + releases + "\t" +
      (cj::isNull(group) ? std::string("-") : cj::dart(group)));
    const std::pair<const char*, const char*> parts[] = {
        {"G", "ensureGroups"}, {"C", "create"}, {"U", "update"},
        {"MV", "move"},        {"X", "cancel"}, {"F", "findings"}};
    for (const auto& p : parts) {
      som::JsonRef xs = som::jsonGet(plan, p.second);
      for (std::size_t k = 0; k < som::jsonArrayLen(xs); k++)
        w(std::string(p.first) + "\t" + cj::text(som::jsonArrayAt(xs, k)));
    }
  }
  return b;
}

} // namespace candsync

/* The candidates-sync tier: candidates_sync_cases.json. */
static void test_candidates_sync(Checker& c) {
  som::JsonPtr file = read_json("candidates_sync_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "candidates_sync." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(candsync::runCase(cc, ctx));
    } catch (const std::exception& e) {
      c.check(name, false, std::string("threw ") + e.what());
      outcomes.push_back(cj::parse("{}"));
      continue;
    }
    outcomes.push_back(outcome);
    const std::string got = cj::text(outcome);
    const std::string want = cj::text(som::jsonGet(cc, "expect"));
    c.check(name, got == want, "got " + got + " want " + want);
  }
  cj::checkLog(c, "candidates_sync", "candidates_sync",
               candsync::log(cases, outcomes), "UPDATE_CANDIDATES_SYNC");
}
