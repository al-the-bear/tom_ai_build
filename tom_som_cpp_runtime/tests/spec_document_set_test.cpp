/* The document set (`spec_document_set.hpp`, `tom_specs_model_rules.md`
 * §9.7): SpecDocumentSet, syncReport and renameId.
 *
 * The shared corpus (`document_set_cases.json`) pins the canonical JSON of the
 * construction, the report and the rename; this test holds the C++ surface it
 * does not: the accessors of the set (by type name and by section id, get,
 * put replacing a document), the typed report (countsByCode,
 * countsByResolution, isInfo), the refusals as exceptions with their fields, a
 * refused rename changing nothing, the comparison helpers (typed sameness,
 * ids, value keys) and loading YAML and Markdown files. Mirrors the Rust
 * `tests/spec_document_set.rs` and the C `tests/spec_document_set_test.c`.
 */
#include <filesystem>

#include "set_test_support.hpp"

using namespace settest;

namespace {

void testAccessors() {
  const som::JsonPtr t = table("document_set_cases.json");
  const auto model = tableModel(t);
  std::vector<som::SpecNamedDocument> docs =
      documents(caseNamed(t, "construction", "the base set"));
  std::vector<som::SpecDocument> given;
  for (const auto& d : docs)
    given.push_back(d.second);
  som::SpecDocumentSet s(*model, docs);
  check("accessors.blueprintRoot", s.blueprintRoot() == "Blueprint",
        s.blueprintRoot());
  auto same = [](const som::SpecDocument* a, const som::SpecDocument& b) {
    return a != nullptr && stores(*a) == stores(b);
  };
  check("accessors.blueprint", same(s.blueprint(), given[0]));
  check("accessors.document(type)", same(s.document("Detail"), given[1]));
  check("accessors.document(sectionId)", same(s.document("DET"), given[1]));
  check("accessors.nameOf",
        s.nameOf("SCR") == std::optional<std::string>("screens"));
  check("accessors.nameOf(unknown)", !s.nameOf("Nope"));
  check("accessors.get", same(s.get("detail"), given[1]));
  check("accessors.get(unknown)", s.get("nope") == nullptr);
  check("accessors.rootOf", s.rootOf("screens") == "Screens");
  std::vector<std::string> ids;
  for (const som::SpecSyncPair& p : s.pairs())
    ids.push_back(p.sectionId);
  check("accessors.pairs",
        ids == std::vector<std::string>{"REQS", "ACC", "CRIT"}, joined(ids));
  check("accessors.anchors",
        s.pairs()[0].blueprintAnchor == "BLU/requirements" &&
            s.pairs()[0].detailAnchor == "DET/requirements");
  check("accessors.sync", s.pairs()[0].sync.has_value());
  // put replaces the document of the same name.
  som::SpecDocument other = given[1];
  other.setContent("DET/requirements/REQ-ITEM-LST-1/REQAB", "Changed.");
  s.put("detail", other);
  check("accessors.put", same(s.get("detail"), other));
  check("accessors.names",
        s.names() == std::vector<std::string>{"blueprint", "detail", "screens"},
        joined(s.names()));
  // An empty set knows its pairs and every Phase 3 root as missing.
  const som::SpecDocumentSet empty(*model);
  check("accessors.empty.names", empty.names().empty());
  check("accessors.empty.missingRoots",
        empty.missingRoots() == std::vector<std::string>{"Detail", "Screens"},
        joined(empty.missingRoots()));
  check("accessors.empty.pairs", empty.pairs().size() == 3);
}

void testRefusals() {
  const som::JsonPtr t = table("document_set_cases.json");
  const auto model = tableModel(t);
  const som::JsonRef sameRoot =
      caseNamed(t, "construction", "two documents of one root");
  const auto e =
      expectThrow<som::SpecDocumentSetError>("refusals.sameRoot", [&] {
        som::SpecDocumentSet s(*model, documents(sameRoot));
      });
  if (e) {
    check("refusals.sameRoot.refusal",
          e->refusal == som::SpecDocumentSetRefusal::SameRoot);
    check("refusals.sameRoot.json",
          jsonEq(e->toJson(),
                 som::jsonGet(som::jsonGet(sameRoot, "expect"), "refused")),
          e->toJson());
    check("refusals.sameRoot.what",
          std::string(e->what()).rfind("SpecDocumentSetError(sameRoot): ", 0) ==
              0,
          e->what());
  }

  const som::JsonRef unp =
      caseNamed(t, "construction", "a synced class whose positions");
  const auto meta = som::SpecModel::fromJson(som::jsonGet(unp, "meta"));
  const auto u =
      expectThrow<som::SpecDocumentSetError>("refusals.unpairable", [&] {
        som::SpecDocumentSet s(*meta, documents(unp));
      });
  if (u) {
    check("refusals.unpairable.refusal",
          u->refusal == som::SpecDocumentSetRefusal::Unpairable);
    check("refusals.unpairable.className", !u->className.empty());
  }

  // put refuses an empty document.
  som::SpecDocumentSet s(*model);
  const auto n = expectThrow<som::SpecDocumentSetError>(
      "refusals.noRoot", [&] { s.put("x", som::SpecDocument()); });
  if (n)
    check("refusals.noRoot.refusal",
          n->refusal == som::SpecDocumentSetRefusal::NoRoot);
}

void testSyncReportTyped() {
  const som::JsonPtr t = table("document_set_cases.json");
  const auto model = tableModel(t);
  const som::JsonRef c = caseNamed(t, "reports", "an enum value differs");
  const som::SpecSyncReport r = som::syncReport(caseSet(*model, c));
  check("report.notClean", !r.clean());
  const auto byCode = r.countsByCode();
  check("report.countsByCode",
        byCode.size() == 1 &&
            byCode[0].first == som::SpecSyncCode::SharedValueDiffers &&
            byCode[0].second == 1);
  const auto byResolution = r.countsByResolution();
  check("report.countsByResolution",
        byResolution.size() == 1 &&
            byResolution[0].first == som::SpecSyncResolution::Backfill &&
            byResolution[0].second == 1);
  const som::SpecSyncFinding& f = r.findings[0];
  check("report.finding.pair", f.pair == "REQS", f.pair);
  check("report.finding.holder", f.holder == som::SpecSyncHolder::Detail);
  check("report.finding.isInfo", !f.isInfo());
  check("report.finding.values",
        f.blueprint.value == std::optional<std::string>("approved") &&
            f.detail.value == std::optional<std::string>("done"));
  check("report.finding.field", f.blueprint.field == "status");
  std::vector<std::string> names;
  for (const auto& d : r.documentFindings)
    names.push_back(d.name);
  check("report.documentFindings",
        names == std::vector<std::string>{"blueprint", "detail", "screens"},
        joined(names));
  check("report.json", jsonEq(r.toJson(), som::jsonGet(c, "expect")));
  // Scoped to another pair, the finding is left out.
  const som::SpecSyncReport scoped =
      som::syncReport(caseSet(*model, c), std::vector<std::string>{"ACC"});
  check("report.scoped", scoped.findings.empty());
  const som::SpecSyncReport pending = som::syncReport(caseSet(
      *model, caseNamed(t, "reports", "a value holding a pending change")));
  check("report.pending.clean", pending.clean());
  bool allInfo = !pending.findings.empty();
  for (const auto& p : pending.findings)
    allInfo = allInfo && p.isInfo();
  check("report.pending.info", allInfo);
}

void testRename() {
  const som::JsonPtr t = table("document_set_cases.json");
  const auto model = tableModel(t);
  const som::JsonRef ok = caseNamed(t, "renames", "an id renamed");
  som::SpecDocumentSet s = caseSet(*model, ok);
  const std::string from = som::jsonStrOr(ok, "from");
  const std::string to = som::jsonStrOr(ok, "to");
  const std::vector<som::SpecRenameChange> changes = som::renameId(s, from, to);
  check("rename.first", !changes.empty() && changes[0].kind == "sectionId" &&
                            changes[0].oldValue == from &&
                            changes[0].newValue == to);
  check("rename.again", som::renameId(s, from, "REQ-OTHER").empty());

  const som::JsonRef refused = caseNamed(t, "renames", "a rename onto an id");
  som::SpecDocumentSet r = caseSet(*model, refused);
  std::vector<std::string> before;
  for (const std::string& n : r.names())
    before.push_back(stores(*r.get(n)));
  const auto e = expectThrow<som::SpecRenameError>("rename.refused", [&] {
    som::renameId(r, som::jsonStrOr(refused, "from"),
                  som::jsonStrOr(refused, "to"));
  });
  if (e) {
    std::vector<std::string> want;
    const som::JsonRef w =
        som::jsonGet(som::jsonGet(refused, "expect"), "refused");
    for (std::size_t i = 0; i < som::jsonArrayLen(w); i++) {
      if (const std::string* x = som::jsonAsStr(som::jsonArrayAt(w, i)))
        want.push_back(*x);
    }
    check("rename.refused.documents", e->documents == want,
          joined(e->documents));
    check("rename.refused.what",
          std::string(e->what()).rfind("SpecRenameError: ", 0) == 0, e->what());
  }
  std::vector<std::string> after;
  for (const std::string& n : r.names())
    after.push_back(stores(*r.get(n)));
  check("rename.refused.unchanged", after == before);
}

void testHelpers() {
  som::FormFieldSpec dbl;
  dbl.name = "n";
  dbl.type = "double";
  som::FormFieldSpec boolean;
  boolean.name = "n";
  boolean.type = "bool";
  check("helpers.sameTyped(2, 2.0)", som::specSetSameTyped("2", "2.0", &dbl));
  check("helpers.sameTyped(hex)", som::specSetSameTyped("0x10", "16", &dbl));
  check("helpers.sameTyped(NaN)", !som::specSetSameTyped("NaN", "NaN", &dbl));
  check("helpers.sameTyped(text)", !som::specSetSameTyped("2", "2.0", nullptr));
  check("helpers.sameTyped(bool)",
        som::specSetSameTyped("True", "true", &boolean));
  check("helpers.linkIds", som::specLinkIds(" A, ,B ,C") ==
                               std::vector<std::string>{"A", "B", "C"});
  check("helpers.stripKind(f)",
        som::specSetStripKind("f:LIST[X]/content#status") == "LIST[X]/content");
  check("helpers.stripKind(i)",
        som::specSetStripKind("i:LIST[X]") == "LIST[X]");
  check("helpers.reviewed", som::specSetReviewed(" a {++b ++}") == "a",
        som::specSetReviewed(" a {++b ++}"));
  check("helpers.pending", som::specSetIsPending("a {++b++}"));
  check("helpers.notPending", !som::specSetIsPending("a b"));
  check("helpers.codeOrder",
        som::specSyncCodes().front() == som::SpecSyncCode::SharedValueDiffers &&
            som::specSyncCodes().back() ==
                som::SpecSyncCode::SharedValueBlueprintSaysMore &&
            som::specSyncCodes().size() == som::kSpecSyncCodeCount);
  check("helpers.fromName(unknown)", !som::specSyncCodeFromName("nope"));
  check("helpers.fromName", som::specSyncCodeFromName("pendingReview") ==
                                som::SpecSyncCode::PendingReview);
}

void testLoad() {
  const som::JsonPtr t = table("document_set_cases.json");
  const auto model = tableModel(t);
  const std::vector<som::SpecNamedDocument> docs =
      documents(caseNamed(t, "construction", "the base set"));
  const std::filesystem::path dir = "build/spec_document_set_load";
  std::filesystem::create_directories(dir);
  std::vector<std::string> files;
  for (std::size_t i = 0; i < docs.size(); i++) {
    const som::SpecDocumentSet one(*model, {docs[i]});
    const std::string root = one.roots()[0];
    std::filesystem::path file;
    std::string text;
    // The first document as SOM Markdown, the others as YAML.
    if (i == 0) {
      file = dir / (docs[i].first + ".tomspecs.md");
      text = docs[i].second.toMarkdown(*model, root);
    } else {
      std::string err;
      const auto tree = som::somBuildMetaTree(*model, root, &err);
      file = dir / (docs[i].first + ".tomspecs.yaml");
      text = som::encodeYaml(docs[i].second, *tree, "", &err).value_or("");
    }
    std::ofstream(file, std::ios::binary) << text;
    files.push_back(file.string());
  }
  const som::SpecDocumentSet s = som::SpecDocumentSet::load(*model, files);
  const std::vector<std::string> names = s.names();
  check("load.names",
        names == std::vector<std::string>{"blueprint.tomspecs.md",
                                          "detail.tomspecs.yaml",
                                          "screens.tomspecs.yaml"},
        joined(names));
  for (std::size_t i = 1; i < docs.size() && i < names.size(); i++) {
    const som::SpecDocument* d = s.get(names[i]);
    check("load.yaml[" + names[i] + "]",
          d != nullptr && stores(*d) == stores(docs[i].second));
  }
  check("load.markdown", s.blueprint() != nullptr && !s.blueprint()->isEmpty());
  const auto e =
      expectThrow<som::SpecDocumentSetLoadError>("load.missing", [&] {
        som::SpecDocumentSet::load(*model, {(dir / "nope.yaml").string()});
      });
  if (e)
    check("load.missing.kind",
          e->kind == som::SpecDocumentSetLoadError::Kind::Read);
  std::filesystem::remove_all(dir);
}

} // namespace

int main() {
  testAccessors();
  testRefusals();
  testSyncReportTyped();
  testRename();
  testHelpers();
  testLoad();
  return reportDone("spec_document_set_test");
}
