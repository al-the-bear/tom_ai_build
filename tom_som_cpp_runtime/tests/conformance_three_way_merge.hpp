/* The three-way merge tier of the conformance corpus
 * (`tom_specs_release_cycles.md` §RCY-PAR-TAK), included by
 * tests/conformance.cpp after conformance_change_marks.hpp:
 * `three_way_merge_cases.json` — mergeThreeWay and splitIntoFragments over
 * the change-marks tier's model and document — replayed as the Dart reference
 * (`three_way_merge_case_runner.dart`) replays it: every case's outcome
 * against its `expect` (compact JSON, key order included), and the log —
 * `golden/three_way_merge/cpp.log` — against the committed file and byte for
 * byte against `golden/three_way_merge/dart.log`.
 *
 * `UPDATE_THREE_WAY_MERGE=1` rewrites `cpp.log` from the outcomes. */

namespace twm {

/* The change time the case documents' marked edits record. */
const char* const kAt = "2027-03-01T10:00+01:00";

/* The document `d` (`{file, edits}`) of a case, read and edited as the Dart
 * runners' `loadCaseDocument` does; a missing file is an empty document. */
inline som::SpecDocument loadCaseDocument(cm::Ctx& ctx, const som::JsonRef& d) {
  const std::optional<std::string> file = cj::optStrAt(d, "file");
  som::SpecDocument doc = file ? ctx.load(*file, nullptr) : som::SpecDocument();
  auto writer = [&](const som::JsonRef& e) {
    som::SpecChangeContext c;
    const som::JsonRef items = som::jsonGet(e, "items");
    c.changeItems = cj::isNull(items) ? std::vector<std::string>{"CHI-ITEM-3"}
                                      : cj::strList(items);
    c.author = "alice";
    c.at = kAt;
    return som::SpecChangeWriter(doc, c, ctx.model.get(), &ctx.schemas);
  };
  const som::JsonRef edits = som::jsonGet(d, "edits");
  for (std::size_t i = 0; i < som::jsonArrayLen(edits); i++) {
    const som::JsonRef e = som::jsonArrayAt(edits, i);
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
      doc.moveListItem(*ctx.model, p,
                       *som::jsonAsI64(som::jsonGet(e, "toIndex")));
    } else if (op == "itemId") {
      doc.setItemSectionId(p, *sectionId);
    } else if (op == "clear") {
      doc.removeValuesUnder(p);
    } else if (op == "markContent") {
      writer(e).setContent(p, v);
    } else if (op == "markFormField") {
      writer(e).setFormField(p, som::jsonStrOr(e, "field"), v);
    } else if (op == "markHeadline") {
      writer(e).setHeadline(p, v);
    } else {
      throw std::runtime_error("unknown edit " + op);
    }
  }
  return doc;
}

/* The YAML of `doc` under the tree of the first root it holds values of. */
inline std::string yamlOf(cm::Ctx& ctx, const som::SpecDocument& doc) {
  const som::SpecRoot* root = nullptr;
  for (const som::SpecRoot& r : ctx.model->roots) {
    if (doc.hasValuesUnder(r.sectionId.empty() ? r.type : r.sectionId)) {
      root = &r;
      break;
    }
  }
  if (root == nullptr)
    throw std::runtime_error("no root holds a value");
  std::string err;
  std::optional<std::string> y =
      som::encodeYaml(doc, ctx.tree(root->type), "", &err);
  if (!y)
    throw std::runtime_error("encode: " + err);
  return *y;
}

/* The outcome of case `c` of `three_way_merge_cases.json`. */
inline std::string runCase(const som::JsonRef& c, cm::Ctx& ctx) {
  const som::SpecDocument base = loadCaseDocument(ctx, som::jsonGet(c, "base"));
  const som::SpecDocument theirs =
      loadCaseDocument(ctx, som::jsonGet(c, "theirs"));
  som::SpecThreeWayOptions options;
  options.model = ctx.model.get();
  options.path = cj::optStrAt(c, "path");
  auto result = [](const som::SpecThreeWayResult& r) {
    std::string report = r.report.toJson();
    return "{\"clean\":" + cj::boolean(r.clean()) + "," + report.substr(1);
  };
  cj::Obj out;
  if (som::jsonStrOr(c, "kind") == "split") {
    som::SpecAssemblyFragments fragments;
    const som::JsonRef fs = som::jsonGet(c, "ours");
    for (std::size_t i = 0; i < som::jsonArrayLen(fs); i++) {
      const som::JsonRef f = som::jsonArrayAt(fs, i);
      fragments.emplace_back(som::jsonStrOr(f, "name"),
                             loadCaseDocument(ctx, f));
    }
    const som::SpecDocument ours =
        *som::SpecDocument::assemble(fragments).document;
    const som::SpecThreeWayResult r =
        som::mergeThreeWay(base, ours, theirs, options);
    cj::Obj back;
    for (const auto& [name, doc] :
         som::splitIntoFragments(*ctx.model, r.merged, fragments))
      back.emplace_back(name, cj::str(yamlOf(ctx, doc)));
    out.emplace_back("result", result(r));
    out.emplace_back("fragments", cj::obj(back));
    return cj::obj(out);
  }
  const som::SpecDocument ours = loadCaseDocument(ctx, som::jsonGet(c, "ours"));
  const som::SpecThreeWayResult r =
      som::mergeThreeWay(base, ours, theirs, options);
  out.emplace_back("result", result(r));
  out.emplace_back("yaml", cj::str(yamlOf(ctx, r.merged)));
  return cj::obj(out);
}

/* The log of every case, as `threeWayMergeLog` of the Dart runner writes
 * it. */
inline std::string log(const som::JsonRef& cases,
                       const std::vector<som::JsonRef>& outcomes) {
  std::string b;
  auto w = [&b](const std::string& line) { b += line + "\n"; };
  w("# TomSpecs SOM three-way merge \xE2\x80\x94 "
    "corpus/three_way_merge_cases.json.");
  w("# Dart and TypeScript must emit byte-identical output.");
  w("FORMAT\t1");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    const som::JsonRef c = som::jsonArrayAt(cases, i);
    const som::JsonRef& e = outcomes[i];
    w("CASE\t" + std::to_string(i) + "\t" + som::jsonStrOr(c, "name"));
    w("RESULT\t" + cj::esc(cj::text(som::jsonGet(e, "result"))));
    const som::JsonRef f = som::jsonGet(e, "fragments");
    if (f != nullptr && f->type == som::JsonType::Object) {
      for (const auto& kv : f->object)
        w("FRAGMENT\t" + kv.first + "\t" + cj::esc(cj::dart(kv.second)));
    } else {
      w("YAML\t" + cj::esc(som::jsonStrOr(e, "yaml")));
    }
  }
  return b;
}

/* Runs the case file `file` with `run`, checks every outcome against its
 * `expect` and the log against the golden logs of `golden`. */
using RunFn = std::string (*)(const som::JsonRef&, cm::Ctx&);
using LogFn = std::string (*)(const som::JsonRef&,
                              const std::vector<som::JsonRef>&);

inline void runFile(Checker& c, const std::string& file,
                    const std::string& golden, const std::string& prefix,
                    RunFn run, LogFn logOf, const char* update) {
  som::JsonPtr data = read_json(file);
  cm::Ctx ctx;
  ctx.model = cj::loadModel(som::jsonStrOr(data, "model"));
  const std::string corpus = emb::normalize(emb::absolute(g_corpus_dir));
  ctx.schemas = som::SpecSchemaResolver({corpus + "/change_schemas"}, corpus);
  som::JsonRef cases = som::jsonGet(data, "cases");
  std::vector<som::JsonRef> outcomes;
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef cc = som::jsonArrayAt(cases, i);
    const std::string name = prefix + "." + som::jsonStrOr(cc, "name");
    som::JsonRef outcome;
    try {
      outcome = cj::parse(run(cc, ctx));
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
  cj::checkLog(c, prefix, golden, logOf(cases, outcomes), update);
}

} // namespace twm

/* The three-way merge tier: three_way_merge_cases.json. */
static void test_three_way_merge(Checker& c) {
  twm::runFile(c, "three_way_merge_cases.json", "three_way_merge",
               "threeWayMerge", twm::runCase, twm::log,
               "UPDATE_THREE_WAY_MERGE");
}
