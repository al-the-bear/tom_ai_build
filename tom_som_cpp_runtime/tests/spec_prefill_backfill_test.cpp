/* prefill and backfill (`spec_prefill.hpp`, `spec_backfill.hpp`): the
 * Blueprint into a new Phase 3 document (BP-8), and the accepted Phase 3 end
 * state back into the Blueprint (DP-part-operations-2).
 *
 * The shared corpus (`prefill_cases.json`, `backfill_cases.json`) pins the
 * canonical JSON of each run; this test holds the C++ surface it does not: the
 * created document joining the set under its default name, the typed results
 * (filledPairs, skippedPairs, derived, findings; changes, left), the refusals
 * as exceptions with their codes and places, the revision entry's version bump
 * and default author, and the dry run leaving the set's Blueprint alone.
 * Mirrors the Rust `tests/spec_prefill_backfill.rs` and the C
 * `tests/spec_prefill_backfill_test.c`.
 */
#include "set_test_support.hpp"

using namespace settest;

namespace {

void testPrefill() {
  const som::JsonPtr t = table("prefill_cases.json");
  const auto model = tableModel(t);
  som::SpecDocumentSet s =
      caseSet(*model, caseNamed(t, "cases", "a new Screens document"));
  check("prefill.missingRoots",
        s.missingRoots() == std::vector<std::string>{"Screens"});
  const som::SpecPrefillResult r = som::prefill(s, "SCR");
  check("prefill.name", r.name == "Screens", r.name);
  check("prefill.created", r.created);
  check("prefill.inSet", s.get("Screens") != nullptr &&
                             stores(*s.get("Screens")) == stores(r.document));
  check("prefill.filled", r.filledPairs == std::vector<std::string>{"ACC"},
        joined(r.filledPairs));
  check("prefill.skipped", r.skippedPairs.empty());
  check("prefill.noneMissing", s.missingRoots().empty());
  const som::SpecPrefillResult again = som::prefill(s, "Screens");
  check("prefill.again.created", !again.created);
  check("prefill.again.filled", again.filledPairs.empty());
  check("prefill.again.skipped",
        again.skippedPairs == std::vector<std::string>{"ACC"});
  check("prefill.again.derived", again.derived.changes.empty());

  som::SpecDocumentSet named =
      caseSet(*model, caseNamed(t, "cases", "a new Detail document"));
  som::SpecPrefillOptions options;
  options.name = "detail.tomspecs.yaml";
  const som::SpecPrefillResult n = som::prefill(named, "Detail", options);
  check("prefill.named.names",
        named.names() == std::vector<std::string>{"blueprint",
                                                  "detail.tomspecs.yaml",
                                                  "screens"},
        joined(named.names()));
  check("prefill.named.derived", !n.derived.changes.empty());
  for (const auto& c : som::syncReport(named).countsByCode()) {
    const std::string code = som::specSyncCodeName(c.first);
    check("prefill.named.agrees[" + code + "]", code.rfind("shared", 0) != 0);
  }

  som::SpecDocumentSet noBp =
      caseSet(*model, caseNamed(t, "cases", "a set without the Blueprint"));
  const auto e1 = expectThrow<som::SpecPrefillError>(
      "prefill.noBlueprint", [&] { som::prefill(noBp, "DET"); });
  if (e1)
    check("prefill.noBlueprint.code",
          e1->code == som::SpecPrefillErrorCode::NoBlueprint);
  som::SpecDocumentSet own =
      caseSet(*model, caseNamed(t, "cases", "the Blueprint's own root"));
  const auto e2 = expectThrow<som::SpecPrefillError>(
      "prefill.ownRoot", [&] { som::prefill(own, "BLU"); });
  if (e2) {
    check("prefill.ownRoot.code",
          e2->code == som::SpecPrefillErrorCode::UnknownRoot);
    check("prefill.ownRoot.what",
          std::string(e2->what()).rfind("SpecPrefillError(unknownRoot): ", 0) ==
              0,
          e2->what());
  }
  const auto e3 = expectThrow<som::SpecPrefillError>(
      "prefill.unknownRoot", [&] { som::prefill(own, "Nope"); });
  if (e3)
    check("prefill.unknownRoot.code",
          e3->code == som::SpecPrefillErrorCode::UnknownRoot);
}

void testBackfill() {
  const auto model = tableModel(table("prefill_cases.json"));
  const som::JsonPtr t = table("backfill_cases.json");

  som::SpecDocumentSet s =
      caseSet(*model, caseNamed(t, "cases", "a differing enum value"));
  som::SpecBackfillOptions options;
  options.author = "agent_spec_author";
  options.date = "2026-11-24";
  const som::SpecBackfillResult r = som::backfill(s, options);
  check("backfill.inSet", s.blueprint() != nullptr &&
                              stores(*s.blueprint()) == stores(r.blueprint));
  // The value, its revision entry, and the header's newest version (a lookup
  // with `newest`) following that entry.
  check("backfill.kinds",
        r.changes.size() == 3 &&
            r.changes[0].kind == som::SpecBackfillChangeKind::Value &&
            r.changes[1].kind == som::SpecBackfillChangeKind::Revision &&
            r.changes[2].kind == som::SpecBackfillChangeKind::Derived);
  if (r.changes.size() == 3) {
    check("backfill.value",
          r.changes[0].pair == "REQS" && r.changes[0].oldValue == "approved" &&
              r.changes[0].newValue == "done",
          r.changes[0].toJson());
    const std::string rev = r.changes[1].path + "/content";
    check("backfill.version", r.changes[1].newValue == "1.1",
          r.changes[1].newValue);
    const som::SpecDocument& bp = *s.blueprint();
    check("backfill.author",
          bp.formField(rev, "author") == "agent_spec_author");
    check("backfill.summary",
          bp.formField(rev, "summary") ==
              "Backfilled from detail, screens: REQS",
          bp.formField(rev, "summary"));
  }
  check("backfill.cleanAfter", som::syncReport(s).clean());
  check("backfill.again", som::backfill(s).changes.empty());

  // The default author is the newest entry's before the run (the document's
  // author stays the document's); the default date is today's.
  som::SpecDocumentSet d = caseSet(
      *model, caseNamed(t, "cases", "a value the Blueprint leaves empty"));
  const som::SpecBackfillResult dr = som::backfill(d);
  std::string rev;
  for (const auto& c : dr.changes) {
    if (c.kind == som::SpecBackfillChangeKind::Revision)
      rev = c.path + "/content";
  }
  check("backfill.defaults.revision", !rev.empty());
  const std::string date = d.blueprint()->formField(rev, "date");
  {
    // The entry before the new one: `<list>-<n-1>`.
    const std::string item =
        rev.substr(0, rev.size() - std::string("/content").size());
    const std::size_t dash = item.rfind('-');
    const std::string prev =
        item.substr(0, dash) + "-" +
        std::to_string(std::stol(item.substr(dash + 1)) - 1) + "/content";
    const std::string before = d.blueprint()->formField(prev, "author");
    check("backfill.defaults.author",
          !before.empty() && d.blueprint()->formField(rev, "author") == before);
  }
  check("backfill.defaults.date",
        date.size() == 10 && date[4] == '-' && date[7] == '-', date);

  som::SpecDocumentSet dry =
      caseSet(*model, caseNamed(t, "cases", "a dry run writes a copy"));
  const std::string before = stores(*dry.blueprint());
  som::SpecBackfillOptions dryOptions;
  dryOptions.dryRun = true;
  const som::SpecBackfillResult dryR = som::backfill(dry, dryOptions);
  check("backfill.dryRun.unchanged", stores(*dry.blueprint()) == before);
  check("backfill.dryRun.copy", stores(dryR.blueprint) != before);
  check("backfill.dryRun.changes", !dryR.changes.empty());

  som::SpecDocumentSet heldSet =
      caseSet(*model, caseNamed(t, "cases", "a heldHere value"));
  const som::SpecBackfillResult held = som::backfill(heldSet);
  check("backfill.held.changes", held.changes.empty());
  check("backfill.held.left",
        held.left.size() == 1 &&
            held.left[0].reason == som::SpecBackfillLeftReason::HeldHere &&
            held.left[0].reasonName() == "heldHere" &&
            held.left[0].finding.code == som::SpecSyncCode::SharedValueDiffers);

  som::SpecDocumentSet marked =
      caseSet(*model, caseNamed(t, "cases", "a set holding an inline mark"));
  const auto e = expectThrow<som::SpecBackfillError>(
      "backfill.setHasMarks", [&] { som::backfill(marked); });
  if (e) {
    check("backfill.setHasMarks.code",
          e->code == som::SpecBackfillErrorCode::SetHasMarks);
    check("backfill.setHasMarks.places",
          !e->places.empty() && e->places[0].document.has_value());
    check("backfill.setHasMarks.what",
          std::string(e->what()).rfind("SpecBackfillError(setHasMarks): ", 0) ==
              0,
          e->what());
  }
  som::SpecDocumentSet empty(*model);
  const auto nb = expectThrow<som::SpecBackfillError>(
      "backfill.noBlueprint", [&] { som::backfill(empty); });
  if (nb)
    check("backfill.noBlueprint.code",
          nb->code == som::SpecBackfillErrorCode::NoBlueprint);
}

void testBumpAndJson() {
  check("bump.empty", som::specBackfillBump("") == "1");
  check("bump.minor", som::specBackfillBump("1.2") == "1.3");
  check("bump.inner", som::specBackfillBump("v1.9-rc") == "v1.10-rc",
        som::specBackfillBump("v1.9-rc"));
  check("bump.noNumber", som::specBackfillBump("draft") == "draft.1");
  som::SpecBackfillChange change;
  change.kind = som::SpecBackfillChangeKind::Revision;
  change.path = "B/R-1";
  change.newValue = "2";
  check(
      "json.change",
      jsonTextEq(
          change.toJson(),
          R"({"pair":"","kind":"revision","path":"B/R-1","old":"","new":"2"})"),
      change.toJson());
}

} // namespace

int main() {
  testPrefill();
  testBackfill();
  testBumpAndJson();
  return reportDone("spec_prefill_backfill_test");
}
