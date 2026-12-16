/* The places and filters of the link vocabulary (`spec_place.hpp`,
 * `tom_specs_model_rules.md` §9.7) and the typed link readers of the model
 * they are read from (`spec_model_links.hpp`): the grammar, resolution under
 * an anchor over the corpus's `links.meta.json`, the filter's `|`
 * alternatives, the `@SameAs` holders and the readers' defaults for a key a
 * meta does not carry.
 *
 * The shared corpus (`link_reader_cases.json`) pins the canonical JSON of
 * these; this test holds the C++ surface around it — the errors, the
 * defaults, the section positions. Mirrors the Rust `tests/spec_place.rs` and
 * the C `tests/spec_place_test.c`.
 */
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <memory>
#include <optional>
#include <sstream>
#include <string>
#include <vector>

#include "som_json.hpp"
#include "spec_model.hpp"
#include "spec_model_links.hpp"
#include "spec_place.hpp"
#include "spec_reflection.hpp"

namespace {

int g_checks = 0;
int g_failures = 0;

void check(const std::string& name, bool cond, const std::string& detail = "") {
  ++g_checks;
  if (cond)
    return;
  ++g_failures;
  if (!detail.empty()) {
    std::fprintf(stderr, "FAIL %s: %s\n", name.c_str(), detail.c_str());
  } else {
    std::fprintf(stderr, "FAIL %s\n", name.c_str());
  }
}

std::string readFile(const std::string& path) {
  std::ifstream f(path, std::ios::binary);
  if (!f) {
    std::fprintf(stderr, "fatal: cannot read %s\n", path.c_str());
    std::exit(2);
  }
  std::ostringstream ss;
  ss << f.rdbuf();
  return ss.str();
}

std::unique_ptr<som::SpecModel> linksModel() {
  std::string err;
  auto m = som::SpecModel::fromJsonStr(
      readFile("../tom_som_conformance/corpus/links.meta.json"), &err);
  if (m == nullptr) {
    std::fprintf(stderr, "fatal: links.meta.json: %s\n", err.c_str());
    std::exit(2);
  }
  return m;
}

som::JsonRef args(const std::string& text) {
  std::string err;
  som::JsonPtr v = som::jsonParse(text, &err);
  if (v == nullptr) {
    std::fprintf(stderr, "fatal: %s: %s\n", text.c_str(), err.c_str());
    std::exit(2);
  }
  return v;
}

void testPlaceGrammar() {
  const som::SpecPlace p =
      som::SpecPlace::parse("./FRE/REQDEP/RQDEP.description");
  check("place.scoped", p.scoped);
  check("place.prefix", p.prefix == std::vector<std::string>{"FRE", "REQDEP"});
  check("place.sectionId", p.sectionId == "RQDEP");
  check("place.slot", p.slot == "description");
  check("place.text", p.text == "./FRE/REQDEP/RQDEP.description");
  check("place.headline",
        som::SpecPlace::parse("FRE.@headline").slot == "@headline");
  check("place.json",
        som::SpecPlace::parse("FRE-REQU-LST").toJson() ==
            "{\"scoped\":false,\"prefix\":[],\"sectionId\":\"FRE-REQU-LST\"}",
        som::SpecPlace::parse("FRE-REQU-LST").toJson());
  for (const char* bad :
       {"", "./", "-X", "FRE.", "FRE.a-b", "FRE/.x", "FRE..x"}) {
    check(std::string("place.bad[") + bad + "]",
          !som::SpecPlace::tryParse(bad));
  }
  try {
    som::SpecPlace::parse("a b");
    check("place.malformed", false, "parsed");
  } catch (const som::SpecPlaceError& e) {
    check("place.malformed", e.problem() == som::kSpecPlaceProblemMalformed,
          e.what());
  }
}

void testFilterGrammar() {
  const som::SpecPlaceFilter f =
      som::SpecPlaceFilter::parse("./FRE.priority=must|should");
  check("filter.scoped", f.scoped);
  check("filter.field", f.field == "priority");
  check("filter.values",
        f.values == std::vector<std::string>{"must", "should"});
  check("filter.matchSecond", f.matches({"could", " should "}),
        "the second alternative, trimmed, matches");
  check("filter.noMatch", !f.matches({"could"}));
  check("filter.noValues", !f.matches({}));
  const som::SpecPlaceFilter every = som::SpecPlaceFilter::parse("FRE");
  check("filter.every", every.matches({}),
        "a filter without a field matches every entry");
  check("filter.place", every.place().text == "FRE");
  check("filter.scopedPlace", f.place().text == "./FRE");
  check("filter.json",
        f.toJson() ==
            "{\"scoped\":true,\"sectionId\":\"FRE\",\"field\":\"priority\","
            "\"values\":[\"must\",\"should\"]}",
        f.toJson());
  for (const char* bad : {"FRE.priority", "FRE.priority=", "FRE.priority=a||b",
                          "FRE.9x=a", ".x=a"}) {
    check(std::string("filter.bad[") + bad + "]",
          !som::SpecPlaceFilter::tryParse(bad));
  }
}

void testResolution() {
  auto model = linksModel();
  const som::SpecReflection refl(*model);
  const std::string item = "BLU/requirements/REQ-ITEM-LST-1";
  const som::SpecPlaceResolution r =
      som::SpecPlace::parse("REQD.description").resolve(refl, item);
  check("resolve.kind", r.kind == som::kSpecPlaceKindFormField, r.kind);
  check("resolve.field", r.field() == "description");
  check("resolve.formField", r.formField.has_value());
  struct Bad {
    const char* place;
    const char* anchor;
    const char* problem;
  };
  for (const Bad& b :
       {Bad{"REQD", "BLU/nowhere", som::kSpecPlaceProblemAnchorUnresolved},
        Bad{"./REQD", "BLU", som::kSpecPlaceProblemNotScoped},
        Bad{"NOPE", "BLU", som::kSpecPlaceProblemUnresolved},
        Bad{"REQD.@nope", item.c_str(), som::kSpecPlaceProblemReservedSlot},
        Bad{"REQD.nope", item.c_str(), som::kSpecPlaceProblemNoSuchField}}) {
    som::SpecPlaceError err("", "", "");
    const auto got =
        som::SpecPlace::parse(b.place).tryResolve(refl, b.anchor, &err);
    check(std::string("resolve.problem[") + b.place + "]",
          !got && err.problem() == b.problem && err.isPlaceProblem(),
          err.what());
  }
  // The filter reports with its own text.
  try {
    som::SpecPlaceFilter::parse("NOPE.x=1").resolve(refl, "BLU");
    check("filter.unresolved", false, "resolved");
  } catch (const som::SpecPlaceError& e) {
    check("filter.unresolved.text", e.text() == "NOPE.x=1", e.text());
    check("filter.unresolved.what",
          std::string(e.what()).find("NOPE.x=1") != std::string::npos,
          e.what());
  }
}

void testPositionsAndSameAs() {
  auto model = linksModel();
  const som::SpecReflection refl(*model);
  const auto positions = som::specSectionPositions(refl, "Blueprint");
  check("positions.any", !positions.empty());
  if (!positions.empty()) {
    check("positions.root", positions[0].path == "BLU", positions[0].path);
    check("positions.rootNoMember",
          !positions[0].isMember && positions[0].member == nullptr);
  }
  bool item = false;
  for (const auto& p : positions) {
    if (p.path.find("-*") != std::string::npos)
      item = true;
  }
  check("positions.item", item, "a list-item position");
  check("positions.none", som::specSectionPositions(refl, "Nope").empty());
  const auto bindings = som::specSameAsBindings(refl, "Blueprint");
  check("sameAs.one", bindings.size() == 1);
  check("sameAs.holder", !bindings.empty() && !bindings[0].holderPath.empty());
  check("sameAs.none", som::specSameAsBindings(refl, "Nope").empty());
}

void testReaderDefaults() {
  // An absent key takes the annotation's default; an enum constant loses its
  // type prefix.
  const som::SpecDerivation d = som::SpecDerivation::fromArguments(
      args(R"({"source":"X","kind":"DerivationKind.rows"})"));
  check("defaults.kind", d.kind == "rows");
  check("defaults.derivation",
        d.toJson() == R"({"kind":"rows","source":"X","take":[],"map":{}})",
        d.toJson());
  check("defaults.copy",
        som::SpecDerivation::fromArguments(nullptr).kind == "copy");
  const som::SpecSummaryOf s =
      som::SpecSummaryOf::fromArguments(args(R"({"detail":"D-LST"})"));
  check("defaults.summary",
        s.toJson() == R"({"detail":"D-LST","relation":"subset","repeats":{}})",
        s.toJson());
  som::SpecInverseOf inv;
  inv.fields = {"@self"};
  check("defaults.symmetric", inv.symmetric());
  inv.fields = {"@self", "X.y"};
  check("defaults.notSymmetric", !inv.symmetric());
  const som::SpecExtractsLinks e = som::SpecExtractsLinks::fromArguments(
      args(R"({"ref":"L.ref","from":["A.b",null]})"));
  check("defaults.extracts",
        e.toJson() ==
            R"({"from":["A.b"],"ref":"L.ref","set":{},"mode":"generate"})",
        e.toJson());
  const som::SpecSync sync = som::SpecSync::fromArguments(
      args(R"({"document":"D","relations":[{"place":"P"},"junk"]})"));
  check("defaults.relations", sync.relations.size() == 1);
  check("defaults.relation",
        !sync.relations.empty() && sync.relations[0].toJson() ==
                                       R"({"place":"P","relation":"equal"})");
  check("defaults.sameAs", som::SpecSameAs{}.toJson() == "{}",
        som::SpecSameAs{}.toJson());
  const som::SpecSameAs held =
      som::SpecSameAs::fromArguments(args(R"({"holder":"A/B","note":"n"})"));
  check("defaults.sameAsHolder",
        held.toJson() == R"({"holder":"A/B","note":"n"})", held.toJson());
  // A non-string scalar argument reads as its JSON text.
  const som::SpecDerivation t = som::SpecDerivation::fromArguments(
      args(R"({"source":3,"take":[true,1.0,2.5],"map":{"a":null}})"));
  check("defaults.scalars",
        t.source == "3" &&
            t.take == std::vector<std::string>{"true", "1", "2.5"} &&
            t.map == som::SpecStringPairs{{"a", "null"}},
        t.toJson());
}

/* A string -> string argument keeps the order the meta writes it in. */
void testMetaOrder() {
  std::string err;
  auto model = som::SpecModel::fromJsonStr(
      R"({"roots":[],"classes":{"C":{"name":"C","fields":[],"annotations":[
          {"name":"SummaryOf","arguments":{"detail":"D-LST","repeats":{"Z.a":"1","A.b":"2","M.c":"3","Z.a":"4"}}}]}}})",
      &err);
  check("order.model", model != nullptr, err);
  if (model == nullptr)
    return;
  const auto s = model->classNamed("C")->summaryOf();
  check("order.summary", s.has_value());
  if (!s)
    return;
  const som::SpecStringPairs want{{"Z.a", "4"}, {"A.b", "2"}, {"M.c", "3"}};
  check("order.repeats", s->repeats == want, s->toJson());
  check("order.value", *som::specStringPairValue(s->repeats, "Z.a") == "4");
  check("order.absent",
        som::specStringPairValue(s->repeats, "nope") == nullptr);
}

void testModelAccessors() {
  auto model = linksModel();
  const som::SpecClass* req = model->classNamed("Requirement");
  check("accessors.class", req != nullptr);
  if (req == nullptr)
    return;
  const som::SpecField* links = req->fieldNamed("links");
  check("accessors.annotationsNamed",
        links != nullptr &&
            links->annotationsNamed("ExtractsLinks").size() == 2);
  const som::SpecClass* blueprint = model->classNamed("Blueprint");
  check("accessors.noSync", blueprint != nullptr && !blueprint->syncedWith());
  check("accessors.noProjection",
        blueprint != nullptr && !blueprint->isCodeSpecsProjection());
  const som::SpecClass* reqs = model->classNamed("Requirements");
  check("accessors.sync", reqs != nullptr && reqs->syncedWith().has_value());
}

} // namespace

int main() {
  testPlaceGrammar();
  testFilterGrammar();
  testResolution();
  testPositionsAndSameAs();
  testReaderDefaults();
  testMetaOrder();
  testModelAccessors();
  if (g_failures == 0) {
    std::printf("spec_place_test: all %d checks passed\n", g_checks);
    return 0;
  }
  std::printf("spec_place_test: %d/%d checks failed\n", g_failures, g_checks);
  return 1;
}
