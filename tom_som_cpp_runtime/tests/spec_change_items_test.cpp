/* Dependency-free unit tests for the change items of a release
 * (spec_change_items.hpp, SpecChangeItemRef), the heading change ids store of
 * SpecDocument (SOM §11.2 `changes`), the small helpers of spec_release.hpp,
 * the change-item token helpers of spec_review_annotations.hpp and the
 * canonical writing of embedded values. The corpus cases are the conformance
 * runner's (tests/conformance_release.hpp, conformance_change_marks.hpp,
 * conformance_embedded.hpp); this is a plain main() that exits 0 on success
 * and 1 on failure — the port of the Java runtime's SpecChangeItemsTest. */
#include <cstdio>
#include <optional>
#include <string>
#include <vector>

#include "som_json.hpp"
#include "spec_change_items.hpp"
#include "spec_change_marks.hpp"
#include "spec_document.hpp"
#include "spec_embedded.hpp"
#include "spec_release.hpp"
#include "spec_review_annotations.hpp"

namespace {

int passed = 0;
std::vector<std::string> failed;

template <class T> std::string show(const T& v) { return std::to_string(v); }
std::string show(const std::string& v) { return "\"" + v + "\""; }
std::string show(bool v) { return v ? "true" : "false"; }
std::string show(const std::optional<std::string>& v) {
  return v ? show(*v) : "null";
}
std::string show(const std::vector<std::string>& v) {
  std::string out = "[";
  for (std::size_t i = 0; i < v.size(); i++)
    out += (i == 0 ? "" : ", ") + v[i];
  return out + "]";
}

template <class T, class U>
void eq(const std::string& name, const T& got, const U& want) {
  if (got == want) {
    passed++;
  } else {
    failed.push_back(name + ": " + show(got) + " != " + show(want));
  }
}

} // namespace

int main() {
  using V = std::vector<std::string>;
  using O = std::optional<std::string>;

  // The patterns.
  eq("version.plain", som::isReleaseVersion("1.4.1"), true);
  eq("version.pre", som::isReleaseVersion("2.0.0-rc.1"), true);
  eq("version.leadingZero", som::isReleaseVersion("01.0.0"), false);
  eq("item.plain", som::isChangeItem("CHI-ITEM-3"), true);
  eq("item.zero", som::isChangeItem("CHI-ITEM-0"), false);

  std::optional<som::SpecChangeItemRef> q =
      som::SpecChangeItemRef::parse("1.4.1:CHI-ITEM-2");
  eq("ref.version", q->version, O("1.4.1"));
  eq("ref.id", q->id, std::string("CHI-ITEM-2"));
  eq("ref.qualified", q->qualified(), true);
  eq("ref.toString", q->toString(), std::string("1.4.1:CHI-ITEM-2"));
  eq("ref.plain", som::SpecChangeItemRef::parse("CHI-ITEM-7")->qualified(),
     false);
  eq("ref.invalid", som::SpecChangeItemRef::parse("CI-3").has_value(), false);

  // changesProblem names the first problem.
  eq("problem.none", som::changesProblem(V{"CHI-ITEM-1", "1.0.0:CHI-ITEM-1"}),
     O());
  eq("problem.empty", som::changesProblem(V{"CHI-ITEM-1", ""}),
     O("item 2 is empty"));
  eq("problem.space", som::changesProblem(V{" CHI-ITEM-1"}),
     O("item 1 (\" CHI-ITEM-1\") holds a space"));
  eq("problem.form", som::changesProblem(V{"CI-3"}),
     O("item 1 (\"CI-3\") is neither CHI-ITEM-<n> nor "
       "<version>:CHI-ITEM-<n>"));
  eq("problem.twice", som::changesProblem(V{"CHI-ITEM-2", "CHI-ITEM-2"}),
     O("item 2 (\"CHI-ITEM-2\") is named twice"));

  // The store: set, read, clear, purge, JSON round trip.
  som::SpecDocument doc;
  doc.setChanges("SBP/REQS", V{"CHI-ITEM-1", "1.4.1:CHI-ITEM-2"});
  eq("store.read", doc.changes("SBP/REQS").value_or(V{}),
     V{"CHI-ITEM-1", "1.4.1:CHI-ITEM-2"});
  eq("store.unset", doc.changes("SBP").has_value(), false);
  eq("store.hasValuesUnder", doc.hasValuesUnder("SBP"), true);
  eq("store.notEmpty", doc.isEmpty(), false);
  eq("store.json", som::documentJsonToCanonicalJson(doc.toJson()),
     std::string(
         R"({"changes":{"SBP/REQS":["CHI-ITEM-1","1.4.1:CHI-ITEM-2"]}})"));
  som::SpecDocument copy;
  copy.loadJson(doc.toJson());
  eq("store.loadJson", copy.changes("SBP/REQS").value_or(V{}),
     doc.changes("SBP/REQS").value_or(V{}));
  doc.removeValuesUnder("SBP");
  eq("store.purged", doc.changesPaths().empty(), true);
  copy.setChanges("SBP/REQS", V{});
  eq("store.cleared", copy.isEmpty(), true);

  // The release helpers.
  eq("split", som::splitReleaseList(O(" FPE-1, ,FPE-2 ")), V{"FPE-1", "FPE-2"});
  eq("split.null", som::splitReleaseList(O()), V{});
  eq("condition.patchA", som::releaseCategoryCondition("patch", "aRequest"),
     O("fixSized"));
  eq("condition.none", som::releaseCategoryCondition("initial", "dFix"), O());
  eq("section.body", som::specChangeSectionOf("SBP/SCOPE/content"),
     std::string("SBP/SCOPE"));
  eq("section.own", som::specChangeSectionOf("SBP/SCOPE"),
     std::string("SBP/SCOPE"));

  // The change-item token.
  eq("token.format", som::formatChangeToken(V{"CHI-ITEM-1", "CHI-ITEM-3"}),
     std::string("{#CHI-ITEM-1,CHI-ITEM-3}"));
  eq("token.empty", som::changeTokenProblem(""), O("it is empty"));
  eq("token.space", som::changeTokenProblem("CHI-ITEM-1, CHI-ITEM-2"),
     O("it holds a space"));
  eq("token.emptyItem", som::changeTokenProblem("CHI-ITEM-1,"),
     O("item 2 is empty"));
  eq("marks.release", som::hasReleaseChangeMarks("A {++b++}{#CHI-ITEM-1} c"),
     true);
  eq("marks.review", som::hasReleaseChangeMarks("A {++b++} c"), false);
  eq("marks.accept", som::acceptReleaseChangesText("A {++b++}{#CHI-ITEM-1} c"),
     std::string("A b c"));
  eq("marks.reject", som::rejectReleaseChangesText("A {++b++}{#CHI-ITEM-1} c"),
     std::string("A c"));

  // The canonical writing of an embedded value.
  std::string err;
  som::JsonPtr value =
      som::jsonParse(R"({"b":[1,"x: y"],"a":{},"c":"two\nlines"})", &err);
  eq("write.canonical", som::writeEmbeddedYaml(value),
     std::string("b:\n  - 1\n  - \"x: y\"\na: {}\nc: |-\n  two\n  lines"));
  eq("write.fence", som::embeddedYamlFence("a: 1"),
     std::string("```yaml\na: 1\n```"));
  eq("write.rendition", som::isEmbeddedRenditionText("```yaml\na: 1\n```"),
     true);

  if (!failed.empty()) {
    std::printf("FAIL: %zu/%d checks failed\n", failed.size(),
                passed + static_cast<int>(failed.size()));
    for (const std::string& f : failed)
      std::printf("  - %s\n", f.c_str());
    return 1;
  }
  std::printf("spec_change_items_test: all %d checks passed\n", passed);
  return 0;
}
