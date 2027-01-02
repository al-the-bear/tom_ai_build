/* The section extract across the documents of a set (`spec_sync_check.hpp`,
 * SOM §12.9): sectionExtract with a SpecDocumentSet and extractBodyDocuments.
 *
 * The shared corpus (`section_extract_cases.json`) pins the extract of the
 * integration specification against the Blueprint; this test holds what it
 * does not: an id held by a Phase 3 document and by the Blueprint is taken
 * from the Phase 3 document (the Blueprint looked in last), fragments follow
 * the set's order, an id is external only when no document holds it, and the
 * splitting of a multi-document body. Reads the corpus from
 * `../tom_som_conformance/corpus/` (run from the package root). */
#include "set_test_support.hpp"

using namespace settest;

namespace {

const char* const kSbp = "release/release.sbp.tomspecs.yaml";
const char* const kPrm = "release/release.prm.tomspecs.yaml";
const char* const kIis = "section_extract/section_extract.iis.tomspecs.yaml";
const char* const kItem = "IIS/externalInterfaces/EIE-INTE-LST-1";

som::SpecDocument load(const som::SpecModel& model, const std::string& file,
                       const std::string& rootType) {
  std::string err;
  std::unique_ptr<som::SomMetaTree> tree =
      som::somBuildMetaTree(model, rootType, &err);
  if (!tree) {
    std::fprintf(stderr, "fatal: meta tree %s: %s\n", rootType.c_str(),
                 err.c_str());
    std::exit(2);
  }
  std::optional<som::SpecDocument> d = som::SpecDocument::fromYaml(
      readFile("../tom_som_conformance/corpus/" + file), *tree, &err);
  if (!d) {
    std::fprintf(stderr, "fatal: %s: %s\n", file.c_str(), err.c_str());
    std::exit(2);
  }
  return std::move(*d);
}

std::string name(const char* file) {
  const std::string f = file;
  return f.substr(f.rfind('/') + 1);
}

bool endsWith(const std::string& s, const std::string& e) {
  return s.size() >= e.size() &&
         s.compare(s.size() - e.size(), e.size(), e) == 0;
}

void testSetLookup() {
  const auto model =
      som::SpecModel::fromJson(table("section_extract.meta.json"));
  som::SpecDocument sbp = load(*model, kSbp, "D00SolutionBlueprint");
  som::SpecDocument prm = load(*model, kPrm, "D14ProductReleaseManagement");
  som::SpecDocument iis =
      load(*model, kIis, "D07IntegrationInterfaceSpecification");
  // The PRM's provider holds the id of the Blueprint's feature too; the
  // interface also names a functional requirement only the Blueprint holds.
  prm.setItemSectionId("PRM/PRV-PROV-LST-1", "FPE-ITEM-1");
  iis.setFormField(std::string(kItem) + "/EIE-USES", "errors",
                   "FRE-REQU-1, ERR-EXPORT-LIMIT");
  som::SpecDocumentSet set(
      *model, {{name(kSbp), sbp}, {name(kPrm), prm}, {name(kIis), iis}});
  const som::SpecDocument* doc = set.get(name(kIis));

  const som::SpecSectionExtract x =
      som::sectionExtract(*model, *doc, kItem, &set);
  check("set.referenced",
        x.referenced ==
            std::vector<std::string>{"IIS/externalInterfaces/EIE-INTE-LST-2"},
        joined(x.referenced));
  check("set.external only what no document holds",
        x.external == std::vector<std::string>{"ERR-EXPORT-LIMIT"},
        joined(x.external));
  check("set.two fragments", x.fragments.size() == 2);
  if (x.fragments.size() == 2) {
    const som::SpecExtractFragment& a = x.fragments[0];
    const som::SpecExtractFragment& b = x.fragments[1];
    check("set.fragments in the set's order",
          a.name == name(kSbp) && b.name == name(kPrm), a.name + ", " + b.name);
    check("set.the Blueprint's fragment",
          a.rootType == "D00SolutionBlueprint" && a.referenced.size() == 1 &&
              endsWith(a.referenced[0], "FRE-REQU-LST-1"),
          joined(a.referenced));
    check("set.the Blueprint looked in last: the PRM gives FPE-ITEM-1",
          b.rootType == "D14ProductReleaseManagement" &&
              b.referenced == std::vector<std::string>{"PRM/PRV-PROV-LST-1"},
          joined(b.referenced));
    check("set.the fragment keeps only its entries",
          b.document.headline("PRM/CHI-ITEM-LST-1").empty() &&
              b.document.hasValuesUnder("PRM/PRV-PROV-LST-1"));
  }

  const som::SpecSectionExtract alone =
      som::sectionExtract(*model, *doc, kItem);
  check("alone.no fragment", alone.fragments.empty());
  check("alone.external",
        alone.external == std::vector<std::string>{"FPE-ITEM-1", "FRE-REQU-1",
                                                   "ERR-EXPORT-LIMIT"},
        joined(alone.external));
}

void testBodyDocuments() {
  using V = std::vector<std::string>;
  check("body.one document",
        som::extractBodyDocuments("a: 1\n") == V{"a: 1\n"});
  check("body.empty", som::extractBodyDocuments("") == V{""});
  const V two = som::extractBodyDocuments("a: 1\n---\nb: 2\n");
  check("body.two documents", two == V{"a: 1\n", "b: 2\n"}, joined(two));
  const V blank = som::extractBodyDocuments("a: 1\n---\n  \n---\n");
  check("body.blank later parts dropped", blank == V{"a: 1\n"}, joined(blank));
  const V lead = som::extractBodyDocuments("---\nb: 2\n");
  check("body.the first part always", lead == V{"", "b: 2\n"}, joined(lead));
  const V inLine = som::extractBodyDocuments("a: ---\n----\n --- \nb\n");
  check("body.only a line that is --- alone",
        inLine == V{"a: ---\n----\n --- \nb\n"}, joined(inLine));
  const V last = som::extractBodyDocuments("a: 1\n---");
  check("body.a separator at the end", last == V{"a: 1\n"}, joined(last));
}

} // namespace

int main() {
  testSetLookup();
  testBodyDocuments();
  return reportDone("spec_section_extract_test");
}
