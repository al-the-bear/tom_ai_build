/* The impact-set tier of the conformance corpus (RC-T4,
 * `tom_specs_release_cycles.md` §RCY-PTH-P0), included by
 * tests/conformance.cpp: `impact_set_cases.json`, replayed as the Dart
 * reference (`impact_set_case_runner.dart`) replays it — every case over the
 * walk of the shared Demo document (`model.meta.json`, `state.json` as
 * `Demo`), the area catalogue and (with `extracts: true`) the extracts of
 * `codespecs_extract_cases.json`; each outcome against its `expect` (compact
 * JSON, key order included), and the log — `golden/impact_set/cpp.log` —
 * against the committed file and byte for byte against `dart.log`.
 *
 * `UPDATE_IMPACT_SET=1` rewrites `cpp.log` from the outcomes. */

namespace impact_set {

struct Ctx {
  std::vector<som::SpecImpactRootWalk> walk;
  som::CodeSpecsAreaCatalog catalog;
  std::vector<som::CodeSpecsExtract> extracts;
};

inline std::string runCase(const som::JsonRef& c, const Ctx& ctx) {
  cj::Obj out;
  try {
    const som::SpecImpactVerdicts verdicts =
        som::SpecImpactVerdicts::read(som::jsonStrOr(c, "verdicts"));
    som::SpecImpactSetInputs inputs;
    if (const std::string* t = cj::strAt(c, "tests"))
      inputs.tests = som::readImpactTestsMap(*t);
    if (som::jsonBoolOr(c, "extracts"))
      inputs.extracts = ctx.extracts;
    if (!cj::isNull(som::jsonGet(c, "backlinks")))
      inputs.backlinks = som::jsonGet(c, "backlinks");
    inputs.product = cj::optStrAt(c, "product");
    inputs.version = cj::optStrAt(c, "version");
    const som::SpecImpactSet set =
        som::impactSet(ctx.walk, verdicts, ctx.catalog, inputs);
    out.emplace_back("refused", "null");
    out.emplace_back("result", set.toJson());
    out.emplace_back("evaluation",
                     cj::str(som::impactEvaluationMarkdown(
                         verdicts, set, inputs.product, inputs.version)));
  } catch (const som::SpecImpactSetRefusal& e) {
    out.emplace_back("refused", e.toJson());
    out.emplace_back("result", "null");
    out.emplace_back("evaluation", "null");
  }
  return cj::obj(out);
}

/* The log of every case, as `impactSetLog` of the Dart runner writes it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM impact set \xE2\x80\x94 corpus/impact_set_cases.json.");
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
    som::JsonRef findings = som::jsonGet(result, "findings");
    for (std::size_t k = 0; k < som::jsonArrayLen(findings); k++)
      w("FINDING\t" + cj::esc(cj::text(som::jsonArrayAt(findings, k))));
    som::JsonRef set = som::jsonGet(result, "set");
    w("SET\t" + (cj::isNull(set) ? std::string("-")
                                 : cj::esc(som::writeEmbeddedYaml(set))));
    w("EVALUATION\t" + cj::esc(som::jsonStrOr(e, "evaluation")));
  }
  return b;
}

} // namespace impact_set

/* The impact-set tier: impact_set_cases.json. */
static void test_impact_set(Checker& c) {
  som::JsonPtr file = read_json("impact_set_cases.json");
  impact_set::Ctx ctx;
  std::unique_ptr<som::SpecModel> model =
      som::SpecModel::fromJson(read_json(som::jsonStrOr(file, "model")));
  if (model == nullptr) {
    c.check("impactSet.model", false, "model does not load");
    return;
  }
  std::map<std::string, som::SpecDocument> documents;
  documents["Demo"] = doc_from_state(
      som::documentJsonFromJson(read_json(som::jsonStrOr(file, "state"))));
  ctx.walk = som::specImpactWalk(*model, documents);
  som::JsonPtr codespecs = read_json(som::jsonStrOr(file, "codespecs"));
  ctx.catalog =
      som::CodeSpecsAreaCatalog::fromJson(som::jsonGet(codespecs, "catalog"));
  som::JsonRef xs = som::jsonGet(codespecs, "extracts");
  for (std::size_t i = 0; i < som::jsonArrayLen(xs); i++)
    ctx.extracts.push_back(som::CodeSpecsExtract::fromYaml(
        som::jsonStrOr(som::jsonArrayAt(xs, i), "yaml")));
  som::JsonRef cases = som::jsonGet(file, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = "impactSet." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(impact_set::runCase(cc, ctx));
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
  cj::checkLog(c, "impactSet", "impact_set", impact_set::log(cases, outcomes),
               "UPDATE_IMPACT_SET");
}
