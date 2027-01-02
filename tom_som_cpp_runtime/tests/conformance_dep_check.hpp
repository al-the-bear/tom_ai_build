/* The dependency double-check tier of the conformance corpus
 * (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs
 * :spec-dep-check`), included by tests/conformance.cpp:
 * `dep_check_cases.json` (model `dep_check.meta.json`; documents the release
 * tier's Blueprint and `PRM` and `dep_check/dep_check.iis.tomspecs.yaml`),
 * replayed as the Dart reference (`dep_check_case_runner.dart`) replays it:
 * every case's outcome against its `expect` (compact JSON, key order
 * included), every finding code covered by a case, and the log —
 * `golden/dep_check/cpp.log` — against the committed file and byte for byte
 * against `golden/dep_check/dart.log`.
 *
 * A case: `name`; `documents` and `edits` (as the release tier applies them);
 * `todos` (the todo snapshot); `options` (`unreadable`, `excused`, `gate`,
 * `prmFile`, `otherReleases` [{documents, edits}], `integrationAt` {commit:
 * {documents, edits}}); `expect` `{findings}`.
 *
 * `UPDATE_DEP_CHECK=1` rewrites `cpp.log` from the outcomes. Uses rel::Ctx
 * (conformance_release.hpp). */

namespace depck {

const char* const kIis = "dep_check.iis.tomspecs.yaml";

inline som::SpecRelease read(rel::Ctx& ctx, const som::JsonRef& side) {
  std::optional<som::SpecRelease> r = som::SpecRelease::read(
      ctx.set(cj::strList(som::jsonGet(side, "documents")),
              som::jsonGet(side, "edits"), std::nullopt));
  if (!r)
    throw std::runtime_error("a set without a PRM");
  return std::move(*r);
}

inline std::string runCase(const som::JsonRef& c, rel::Ctx& ctx) {
  const som::SpecRelease release = read(ctx, c);
  som::JsonRef o = som::jsonGet(c, "options");
  som::SpecDepCheckOptions options;
  options.unreadable = cj::strList(som::jsonGet(o, "unreadable"));
  som::JsonRef others = som::jsonGet(o, "otherReleases");
  for (std::size_t i = 0; i < som::jsonArrayLen(others); i++)
    options.otherReleases.push_back(read(ctx, som::jsonArrayAt(others, i)));
  for (const std::string& e : cj::strList(som::jsonGet(o, "excused")))
    options.excusedEntries.insert(e);
  options.gate = cj::optStrAt(o, "gate");
  options.prmFile = cj::optStrAt(o, "prmFile");
  som::JsonRef at = som::jsonGet(o, "integrationAt");
  if (at != nullptr && at->type == som::JsonType::Object) {
    for (const auto& kv : at->object) {
      auto docs =
          ctx.documents(cj::strList(som::jsonGet(kv.second, "documents")),
                        som::jsonGet(kv.second, "edits"), std::nullopt);
      for (auto& d : docs) {
        if (d.first == kIis)
          options.integrationAt.emplace(kv.first, std::move(d.second));
      }
    }
  }
  std::vector<som::SpecDepTodo> todos;
  som::JsonRef ts = som::jsonGet(c, "todos");
  for (std::size_t i = 0; i < som::jsonArrayLen(ts); i++)
    todos.push_back(som::SpecDepTodo::fromJson(som::jsonArrayAt(ts, i)));
  const som::SpecDepCheckResult result =
      som::checkDependencies(release, todos, options);
  std::vector<std::string> findings;
  for (const som::SpecDepCheckFinding& f : result.findings)
    findings.push_back(f.toJson());
  return cj::obj({{"findings", cj::arr(findings)}});
}

/* `-` for an absent value, else its text. */
inline std::string dash(const som::JsonRef& v) {
  return cj::isNull(v) ? std::string("-") : cj::dart(v);
}

/* The log of every case, as `depCheckLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM dependency double check \xE2\x80\x94 "
    "corpus/dep_check_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    som::JsonRef findings = som::jsonGet(outcomes[i], "findings");
    for (std::size_t k = 0; k < som::jsonArrayLen(findings); k++) {
      som::JsonRef f = som::jsonArrayAt(findings, k);
      w("F\t" + cj::dart(som::jsonGet(f, "code")) + "\t" +
        dash(som::jsonGet(f, "entry")) + "\t" + dash(som::jsonGet(f, "item")) +
        "\t" + dash(som::jsonGet(f, "todo")) + "\t" +
        dash(som::jsonGet(f, "side")) + "\t" +
        cj::esc(cj::dart(som::jsonGet(f, "detail"))));
    }
    w("COUNT\t" + std::to_string(som::jsonArrayLen(findings)));
  }
  return b;
}

} // namespace depck

/* The dependency double-check tier: dep_check_cases.json. */
static void test_dep_check(Checker& c) {
  som::JsonPtr file = read_json("dep_check_cases.json");
  rel::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(file, "model"));
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  std::set<std::string> codes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "dep_check." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(depck::runCase(cc, ctx));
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
    som::JsonRef want = som::jsonGet(som::jsonGet(cc, "expect"), "findings");
    for (std::size_t k = 0; k < som::jsonArrayLen(want); k++)
      codes.insert(som::jsonStrOr(som::jsonArrayAt(want, k), "code"));
  }
  std::string missing, unknown;
  std::set<std::string> all;
  for (som::SpecDepCheckCode code : som::specDepCheckCodes()) {
    all.insert(som::specDepCheckCodeName(code));
    if (codes.count(som::specDepCheckCodeName(code)) == 0)
      missing += std::string(missing.empty() ? "" : ", ") +
                 som::specDepCheckCodeName(code);
  }
  for (const std::string& x : codes) {
    if (all.count(x) == 0)
      unknown += (unknown.empty() ? "" : ", ") + x;
  }
  c.check("dep_check.every finding code has a case",
          missing.empty() && unknown.empty(),
          "missing " + missing + "; unknown " + unknown);
  cj::checkLog(c, "dep_check", "dep_check", depck::log(cases, outcomes),
               "UPDATE_DEP_CHECK");
}
