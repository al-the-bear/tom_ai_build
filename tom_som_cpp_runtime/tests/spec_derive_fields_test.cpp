/* deriveFields (`spec_derive_fields.hpp`, `tom_specs_model_rules.md` §9.7):
 * the derived places of one document, written plain or as marks.
 *
 * The shared corpus (`derive_cases.json`) pins the canonical JSON of each run;
 * this test holds the C++ surface it does not: the typed changes
 * (SpecDeriveChange with its step, kind, field and values), the dry run
 * answering a copy and leaving the given document alone, the unresolved
 * entries as SpecValidationError with their code, and the canonical JSON of a
 * change without a field. Mirrors the Rust `tests/spec_derive_fields.rs` and
 * the C `tests/spec_derive_fields_test.c`.
 */
#include <set>

#include "set_test_support.hpp"

using namespace settest;

namespace {

som::SpecDocument deriveDoc(const som::JsonRef& t, const std::string& prefix) {
  return stateDocument(som::jsonGet(caseNamed(t, "cases", prefix), "state"));
}

void testPlainSteps() {
  const som::JsonPtr t = table("derive_cases.json");
  const auto model = tableModel(t);
  som::SpecDocument doc = deriveDoc(t, "step 1: a missing symmetric row");
  const som::SpecDeriveResult r = som::deriveFields(*model, doc);
  check("plain.inPlace", !r.document.has_value());
  check("plain.changes", !r.changes.empty());
  if (r.changes.empty())
    return;
  const som::SpecDeriveChange& first = r.changes[0];
  check("plain.first", first.step == 1 &&
                           first.kind == som::SpecDeriveChangeKind::RowAdded &&
                           first.field.empty());
  std::set<long long> steps;
  for (const auto& c : r.changes)
    steps.insert(c.step);
  check("plain.steps", steps == std::set<long long>{1, 2});
  const som::SpecDeriveChange& last = r.changes.back();
  check("plain.last",
        last.kind == som::SpecDeriveChangeKind::Value &&
            last.field == "conflictsWith" && last.oldValue.empty() &&
            last.newValue == "REQ-EXPORT",
        last.toJson());
  check("plain.unresolved", r.unresolved.empty());
  check("plain.clean", som::validateLinks(*model, doc).empty());
  check("plain.idempotent", som::deriveFields(*model, doc).changes.empty());
}

void testDryRun() {
  const som::JsonPtr t = table("derive_cases.json");
  const auto model = tableModel(t);
  som::SpecDocument doc = deriveDoc(t, "a dry run writes nothing");
  const std::string before = stores(doc);
  som::SpecDeriveOptions options;
  options.dryRun = true;
  const som::SpecDeriveResult r = som::deriveFields(*model, doc, options);
  check("dryRun.copy", r.document.has_value());
  check("dryRun.givenUnchanged", stores(doc) == before);
  check("dryRun.changes", !r.changes.empty());
  if (r.document) {
    check("dryRun.copyWritten", stores(*r.document) != before);
    check("dryRun.written", stores(r.written(doc)) == stores(*r.document));
  }
}

void testMarked() {
  const som::JsonPtr t = table("derive_cases.json");
  const auto model = tableModel(t);
  som::SpecDocument doc = deriveDoc(t, "under review: every derived value");
  const std::string at = "2026-11-24T10:00+01:00";
  som::SpecDeriveOptions options;
  options.marked = true;
  options.author = "agent_spec_author";
  options.at = at;
  const som::SpecDeriveResult r = som::deriveFields(*model, doc, options);
  std::size_t values = 0;
  for (const auto& c : r.changes) {
    if (c.kind != som::SpecDeriveChangeKind::Value)
      continue;
    values++;
    check("marked.value[" + c.path + "]",
          c.newValue.find('{') != std::string::npos &&
              c.newValue.find("@agent_spec_author " + at) != std::string::npos,
          c.newValue);
  }
  check("marked.values", values > 0);
  check("marked.idempotent",
        som::deriveFields(*model, doc, options).changes.empty());
}

void testUnresolved() {
  const som::JsonPtr t = table("derive_cases.json");
  const auto model = tableModel(t);
  som::SpecDocument missDoc = deriveDoc(t, "a lookup without its row");
  const som::SpecDeriveResult miss = som::deriveFields(*model, missDoc);
  bool lookupMiss = false;
  for (const auto& e : miss.unresolved) {
    if (e.code == som::kSpecValidationCodeDerivedLookupMiss)
      lookupMiss = true;
  }
  check("unresolved.derivedLookupMiss", lookupMiss);
  som::SpecDocument fencedDoc =
      deriveDoc(t, "under review: a change inside fenced code");
  som::SpecDeriveOptions options;
  options.marked = true;
  options.at = "2026-11-24T10:00+01:00";
  const som::SpecDeriveResult fenced =
      som::deriveFields(*model, fencedDoc, options);
  check("unresolved.unmarkable",
        fenced.unresolved.size() == 1 &&
            fenced.unresolved[0].code == som::kSpecValidationCodeUnmarkable);
  std::string err;
  const som::JsonPtr json = som::jsonParse(fenced.toJson(fencedDoc), &err);
  check("unresolved.json",
        som::jsonStrOr(som::jsonArrayAt(som::jsonGet(json, "unresolved"), 0),
                       "code") == "unmarkable");
}

void testChangeJson() {
  som::SpecDeriveChange row;
  row.step = 1;
  row.kind = som::SpecDeriveChangeKind::RowRemoved;
  row.path = "A/b-1";
  check(
      "json.row",
      jsonTextEq(
          row.toJson(),
          R"({"step":1,"kind":"rowRemoved","path":"A/b-1","old":"","new":""})"),
      row.toJson());
  som::SpecDeriveChange value;
  value.step = 3;
  value.kind = som::SpecDeriveChangeKind::Value;
  value.path = "A/c";
  value.field = "n";
  value.oldValue = "1";
  value.newValue = "2";
  check(
      "json.value",
      jsonTextEq(
          value.toJson(),
          R"({"step":3,"kind":"value","path":"A/c","field":"n","old":"1","new":"2"})"),
      value.toJson());
  check("json.kindNames",
        std::string(som::specDeriveChangeKindName(
            som::SpecDeriveChangeKind::RowAdded)) == "rowAdded");
}

} // namespace

int main() {
  testPlainSteps();
  testDryRun();
  testMarked();
  testUnresolved();
  testChangeJson();
  return reportDone("spec_derive_fields_test");
}
