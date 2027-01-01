/* The link checks of one document (`spec_links_validator.hpp`,
 * `tom_specs_model_rules.md` §9.7), the derived numbers of the instance tier
 * (specDerivedNumbers) and the typed reading of a value under review
 * (somTypedReading, the headline field of the review operations).
 *
 * The shared corpus (`link_validation_cases.json`) pins the findings as
 * `{path, code}`; this test holds what it does not: the fixes derive-fields
 * reads beside each finding, the finding order and messages, reading the
 * proposal (`readProposed`), the derived numbers, and a headline refusing a
 * comment block. Mirrors the Rust `tests/spec_links_validator.rs` and the C
 * `tests/spec_links_validator_test.c`.
 */
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <memory>
#include <optional>
#include <sstream>
#include <string>
#include <vector>

#include "som_json.hpp"
#include "spec_document.hpp"
#include "spec_links_validator.hpp"
#include "spec_model.hpp"
#include "spec_review_annotations.hpp"
#include "spec_typed_values.hpp"
#include "spec_validator.hpp"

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

std::string corpus(const std::string& name) {
  const std::string path = "../tom_som_conformance/corpus/" + name;
  std::ifstream f(path, std::ios::binary);
  if (!f) {
    std::fprintf(stderr, "fatal: cannot read %s\n", path.c_str());
    std::exit(2);
  }
  std::ostringstream ss;
  ss << f.rdbuf();
  return ss.str();
}

std::unique_ptr<som::SpecModel> g_model;

/* The state of the link-validation case whose name starts with `prefix`. */
som::SpecDocument linkCaseDoc(const std::string& prefix) {
  std::string err;
  som::JsonPtr table =
      som::jsonParse(corpus("link_validation_cases.json"), &err);
  som::JsonRef cases = som::jsonGet(table, "cases");
  for (std::size_t i = 0; i < som::jsonArrayLen(cases); i++) {
    som::JsonRef c = som::jsonArrayAt(cases, i);
    if (som::jsonStrOr(c, "name").rfind(prefix, 0) == 0) {
      som::SpecDocument doc;
      doc.loadJson(som::documentJsonFromJson(som::jsonGet(c, "state")));
      return doc;
    }
  }
  std::fprintf(stderr, "fatal: no link-validation case \"%s\"\n",
               prefix.c_str());
  std::exit(2);
}

std::vector<som::SpecLinkFix> linkFixes(const som::SpecDocument& doc,
                                        bool readProposed = false) {
  som::SpecLinkValidator v(*g_model, doc, readProposed);
  v.run();
  return v.fixes;
}

std::string fixesJson(const std::vector<som::SpecLinkFix>& fixes) {
  std::string out = "[";
  for (std::size_t i = 0; i < fixes.size(); i++) {
    if (i > 0)
      out += ",";
    out += fixes[i].toJson();
  }
  return out + "]";
}

void testFixes() {
  const std::string req1 = "BLU/requirements/REQ-ITEM-LST-1";

  // A derived value not written yet: no finding, but derive-fields writes it.
  const som::SpecDocument d = linkCaseDoc("a derived value not written yet");
  check("fixes.derived.clean", som::validateLinks(*g_model, d).empty());
  const auto derived = linkFixes(d);
  check("fixes.derived",
        fixesJson(derived) ==
            fixesJson({som::SpecLinkFix::set(
                2, req1 + "/REQAB", "",
                "Exports use the formats of REQ-IMPORT and never run with "
                "REQ-PURGE.")}),
        fixesJson(derived));

  // A one-way link not named back: the other end gets the id appended.
  const auto append = linkFixes(linkCaseDoc("a one-way link not named back"));
  check("fixes.append",
        fixesJson(append) ==
            fixesJson({som::SpecLinkFix::append(
                "BLU/acceptance/criteria/CRIT-ITEM-LST-1/content",
                "relatedRequirements", "REQ-EXPORT")}),
        fixesJson(append));

  // A symmetric row without its counterpart: a row is added there; its values
  // keep the order they are written in (valueKeys).
  const auto addRow =
      linkFixes(linkCaseDoc("a symmetric row without its counterpart"));
  check(
      "fixes.addRow",
      fixesJson(addRow) ==
          R"([{"step":1,"kind":"addRow","path":"BLU/requirements/REQ-ITEM-LST-3/LNK-ITEM-LST","values":{"LNK-REF#ref":"REQ-EXPORT","content#linkType":"conflict"}}])",
      fixesJson(addRow));
  check("fixes.addRow.order",
        addRow.size() == 1 &&
            addRow[0].orderedValueKeys() ==
                std::vector<std::string>{"LNK-REF#ref", "content#linkType"});

  // A generated row the text no longer names: removed.
  const auto removed =
      linkFixes(linkCaseDoc("a generated row the text no longer names"));
  check("fixes.removeRow",
        fixesJson(removed) == fixesJson({som::SpecLinkFix::removeRow(
                                  req1 + "/LNK-ITEM-LST-1", false)}),
        fixesJson(removed));

  // A copy edited apart from its holder: copied back whole.
  const auto copied =
      linkFixes(linkCaseDoc("a copy edited apart from its holder"));
  check("fixes.copy",
        copied.size() == 1 && copied[0].kind == som::kSpecLinkFixCopy &&
            copied[0].path == "BLU/criteriaSummary/criteria",
        fixesJson(copied));
}

void testFixOrderedKeys() {
  som::SpecLinkFix fix =
      som::SpecLinkFix::addRow(1, "X", {{"b", "2"}, {"a", "1"}});
  check("order.sorted",
        fix.orderedValueKeys() == std::vector<std::string>{"a", "b"},
        "sorted when the order was not recorded");
  som::SpecLinkFix list =
      som::SpecLinkFix::list("L", {{{"Z.y", "1"}, {"A.x", "2"}}});
  check("order.tuples",
        list.orderedTupleKeys() == std::vector<std::string>{"A.x", "Z.y"});
  list.tupleKeys = {"Z.y", "A.x"};
  check("order.tupleKeys",
        list.orderedTupleKeys() == std::vector<std::string>{"Z.y", "A.x"});
  check("order.contentField",
        som::SpecLinkFix::set(2, "P", "", "v").toJson() ==
            R"({"step":2,"kind":"set","path":"P","field":null,"value":"v"})",
        "content writes field null");
  som::SpecLinkFix put = som::SpecLinkFix::addRow(1, "X", {});
  put.putValue("z", "1");
  put.putValue("a", "2");
  put.putValue("z", "3");
  check("order.putValue",
        put.orderedValueKeys() == std::vector<std::string>{"z", "a"} &&
            put.values["z"] == "3");
}

void testFindings() {
  const auto errs = som::validateLinks(
      *g_model, linkCaseDoc("a copy differing from its source"));
  check("findings.one", errs.size() == 1);
  if (!errs.empty()) {
    check("findings.code",
          errs[0].code == som::kSpecValidationCodeDerivedValueMismatch);
    check("findings.message",
          errs[0].message.find("is derived (copy of") != std::string::npos,
          errs[0].message);
  }
  // Sorted by path, then by code in declaration order.
  const auto sorted = som::validateLinks(
      *g_model, linkCaseDoc("an id named in a generate-mode text"));
  bool ordered = true;
  for (std::size_t i = 1; i < sorted.size(); i++) {
    if (sorted[i - 1].path > sorted[i].path)
      ordered = false;
  }
  check("findings.sorted", ordered);
  // A value holding a pending change is read with the mark rejected and listed
  // once; reading the proposal lists nothing.
  const som::SpecDocument d = linkCaseDoc("a source holding a pending change");
  int pending = 0;
  for (const auto& e : som::validateLinks(*g_model, d)) {
    if (e.code == som::kSpecValidationCodeLinkValuePending)
      pending++;
  }
  check("findings.pending", pending == 1, std::to_string(pending));
  som::SpecLinkValidator v(*g_model, d, true);
  v.run();
  bool none = true;
  for (const auto& e : v.errors) {
    if (e.code == som::kSpecValidationCodeLinkValuePending)
      none = false;
  }
  check("findings.proposed", none);
}

void testExpandAndIds() {
  const som::SpecDocument d = linkCaseDoc("a clean Blueprint");
  check("expand.items",
        som::specExpandPattern(d, "BLU/requirements/REQ-ITEM-LST-*/REQD") ==
            std::vector<std::string>{"BLU/requirements/REQ-ITEM-LST-1/REQD",
                                     "BLU/requirements/REQ-ITEM-LST-2/REQD",
                                     "BLU/requirements/REQ-ITEM-LST-3/REQD"});
  check("expand.plain", som::specExpandPattern(d, "BLU/requirements") ==
                            std::vector<std::string>{"BLU/requirements"});
  check("ids",
        som::specLinkIds(" A, ,B ,") == std::vector<std::string>{"A", "B"});
  const int last = static_cast<int>(sizeof(som::kSpecValidationAllCodes) /
                                    sizeof(som::kSpecValidationAllCodes[0])) -
                   1;
  check("codeIndex.last",
        som::specValidationCodeIndex(som::kSpecValidationCodeUnmarkable) ==
                last - 12 &&
            som::specValidationCodeIndex(
                som::kSpecValidationCodeEmbeddedComments) == last - 5 &&
            som::specValidationCodeIndex(
                som::kSpecValidationCodeDanglingProseReference) == last - 4 &&
            som::specValidationCodeIndex(
                som::kSpecValidationCodeUseCaseStepNumbering) == last - 3 &&
            som::specValidationCodeIndex(
                som::kSpecValidationCodeResumeStepMissing) == last);
  check("codeIndex.none", som::specValidationCodeIndex("nope") == -1);
}

void testDerivedNumbers() {
  const std::string base = "BLU/requirements";
  som::SpecDocument d;
  for (const char* status : {"approved", "done", "draft"}) {
    const std::string item = d.addListItem(base + "/REQ-ITEM-LST");
    d.setFormField(item + "/content", "status", status);
  }
  d.setFormField(base + "/REQS-SUM", "total", "1");
  auto numbers = [&](bool readProposed) {
    std::map<std::string, std::string> out;
    for (const auto& n : som::specDerivedNumbers(*g_model, d, readProposed)) {
      out[n.path + "#" + n.field] = n.value;
    }
    return out;
  };
  auto got = numbers(false);
  check("derived.total", got[base + "/REQS-SUM#total"] == "3",
        got[base + "/REQS-SUM#total"]);
  check("derived.settled", got[base + "/REQS-SUM#settled"] == "2");
  // A count reading a pending mark: rejected by default, accepted with
  // readProposed.
  d.setFormField(base + "/REQ-ITEM-LST-3/content", "status",
                 "{~~draft~>done~~}");
  check("derived.rejected", numbers(false)[base + "/REQS-SUM#settled"] == "2");
  check("derived.proposed", numbers(true)[base + "/REQS-SUM#settled"] == "3");
}

void testTypedReading() {
  check("typed.plain", som::somTypedReading("30") == "30");
  check("typed.empty", som::somTypedReading("").empty());
  check("typed.old", som::somTypedReading("{~~ 30 ~> 15 ~~}") == "30");
  check("typed.insertion", som::somTypedReading("{++15++}").empty());
  check("typed.int", som::somParseInt("{~~30~>15~~}") == 30);
  check("typed.bool", som::somParseBool("{~~true~>false~~}") == true);
  check("typed.enum",
        som::somParseEnumName("{~~high~>low~~}", {"low", "high"}) ==
            std::string("high"));
  check("typed.readable", som::somTypedTextReadable("int", "{~~30~>lots~~}"),
        "a marked int is read by its old value");
  check("typed.field.enum", som::somIsTypedField("String", {"a"}));
  check("typed.field.int", som::somIsTypedField("int?", {}));
  check("typed.field.string", !som::somIsTypedField("String", {}));
}

void testHeadlineField() {
  som::SpecDocument d;
  d.setHeadline("BLU/requirements", "Requirements {++and links++}");
  {
    som::SpecReviewAnnotations api(
        d, std::nullopt, [] { return std::string("2026-11-07T14:05+01:00"); });
    const auto marks = api.listMarks(std::nullopt);
    check("headline.marks", marks.size() == 1);
    if (!marks.empty()) {
      check("headline.path", marks[0].path == "BLU/requirements");
      check("headline.field",
            marks[0].field == std::string(som::kSpecHeadlineField));
    }
    bool refused = false;
    try {
      api.insertComment("BLU/requirements",
                        std::string(som::kSpecHeadlineField), 0, "x",
                        std::nullopt, std::nullopt, std::nullopt);
    } catch (const som::SpecReviewAnnotationError&) {
      refused = true;
    }
    check("headline.noComment", refused);
    api.acceptAllMarks(std::nullopt);
  }
  check("headline.accepted",
        d.headline("BLU/requirements") == "Requirements and links",
        d.headline("BLU/requirements"));
  // A headline without a mark is no review value.
  som::SpecDocument plain;
  plain.setHeadline("BLU/requirements", "Requirements");
  som::SpecReviewAnnotations api(plain);
  check("headline.unmarked", api.listMarks(std::nullopt).empty());
}

} // namespace

int main() {
  std::string err;
  g_model = som::SpecModel::fromJsonStr(corpus("links.meta.json"), &err);
  if (g_model == nullptr) {
    std::fprintf(stderr, "fatal: links.meta.json: %s\n", err.c_str());
    return 2;
  }
  testFixes();
  testFixOrderedKeys();
  testFindings();
  testExpandAndIds();
  testDerivedNumbers();
  testTypedReading();
  testHeadlineField();
  if (g_failures == 0) {
    std::printf("spec_links_validator_test: all %d checks passed\n", g_checks);
    return 0;
  }
  std::printf("spec_links_validator_test: %d/%d checks failed\n", g_failures,
              g_checks);
  return 1;
}
