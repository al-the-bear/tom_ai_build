/* The rendition's generated parts (`spec_document_markdown_generated.cpp`,
 * SOM §11.12) through the codec's surface, over the real model: the
 * requirement views written in `derived` blocks at the start of their
 * sections, the headings they force, the option that turns them off, the
 * parser removing a block (and only a closed `derived` block at its place),
 * and the missing value an empty generated place is without its block; then
 * the module's own helpers. Mirrors the C runtime's
 * `tests/spec_document_markdown_generated_test.c` (the Rust runtime's
 * `tests/spec_document_markdown_generated.rs`). */
#include "set_test_support.hpp"

#include "../src/spec_document_markdown_internal.hpp"

using namespace settest;

namespace {

const std::string kTraceOpen = "::: {.derived label=\"Generated from each "
                               "requirement's traceability; edit "
                               "it there\"}";

std::string renderRsp(const RenditionFixture& f, bool generated) {
  som::SpecMarkdownExportOptions o = linksOptions();
  o.generatedParts = generated;
  return renderRoot(*f.model, f.doc, rootWithId(*f.model, "RSP"), o);
}

std::vector<std::string> linesOf(const std::string& md) {
  std::vector<std::string> out;
  std::size_t from = 0;
  for (;;) {
    const std::size_t nl = md.find('\n', from);
    out.push_back(md.substr(from, nl == std::string::npos ? std::string::npos
                                                          : nl - from));
    if (nl == std::string::npos)
      return out;
    from = nl + 1;
  }
}

void generatedTablesOnTheRequirementsSpecification(const RenditionFixture& f) {
  const std::string md = renderRsp(f, true);
  check("the golden rendition", md == f.golden());
  check(
      "the traceability matrix",
      md.find(
          kTraceOpen +
          "\n\n| Requirement | Use cases | Screens | Data entities | Tests |\n"
          "| --- | --- | --- | --- | --- |\n") != std::string::npos);
  check("the coverage",
        md.find("| Requirement | Covered | By |") != std::string::npos);
  check("the relationships",
        md.find("| Requirement | Dependency | Related requirement |") !=
            std::string::npos);
  check("no placeholder is left", md.find('\x1f') == std::string::npos);
  // The block opens its section, after the heading (and its marker).
  const std::vector<std::string> lines = linesOf(md);
  bool seen = false;
  for (std::size_t i = 2; i < lines.size(); i++) {
    if (lines[i] == kTraceOpen) {
      seen = true;
      check("the block follows its heading",
            lines[i - 2].find("<!--[RSP-TRAC]-->") != std::string::npos,
            lines[i - 2]);
    }
  }
  check("the block is written", seen);
  check("with generated parts: round trip", roundTrips(md, *f.model, f.doc));
}

void generatedPartsOff(const RenditionFixture& f) {
  const std::string plain = renderRsp(f, false);
  check("parts off: no block", plain.find("{.derived") == std::string::npos);
  check("parts off: no forced heading",
        plain.find("<!--[RSP-TRAC]-->") == std::string::npos);
  check("parts off: round trip", roundTrips(plain, *f.model, f.doc));
}

void anEditedBlockIsDiscarded(const RenditionFixture& f) {
  const std::string edited =
      replaceFirst(renderRsp(f, true), "| Requirement | Covered | By |",
                   "| Requirement | Covered |");
  check("edited block: round trip", roundTrips(edited, *f.model, f.doc));
}

void aRemovedBlockIsAMissingValue(const RenditionFixture& f) {
  const std::vector<std::string> lines = linesOf(renderRsp(f, true));
  std::size_t i = 0;
  while (i < lines.size() && lines[i] != kTraceOpen)
    i++;
  std::size_t j = i;
  while (j < lines.size() && lines[j] != ":::")
    j++;
  std::string given;
  bool first = true;
  for (std::size_t k = 0; k < lines.size(); k++) {
    if (k >= i && k < j + 2)
      continue;
    if (!first)
      given += '\n';
    given += lines[k];
    first = false;
  }
  const som::SpecMarkdownImport imp =
      som::SpecDocument::fromMarkdown(given, *f.model);
  const auto& r = imp.result.rejections;
  check("a removed block is a missing value",
        r.size() == 1 && r[0].reason == som::kSpecMarkdownRejectMissingValue &&
            r[0].anchor == "RSP/RSP-TRAC");
}

void onlyAClosedDerivedBlockIsRemoved(const RenditionFixture& f) {
  const std::string md = renderRsp(f, true);
  // Indented by four spaces the fence opens no block: the lines are the
  // value's, and the traceability matrix holds them.
  const som::SpecMarkdownImport indented = som::SpecDocument::fromMarkdown(
      replaceFirst(md, kTraceOpen, "    " + kTraceOpen), *f.model);
  const std::string* v = indented.document.contentOpt("RSP/RSP-TRAC");
  check("indented lines are the value",
        v != nullptr && v->find("Generated from") != std::string::npos);
  // A block of another kind is the value's too.
  const som::SpecMarkdownImport other = som::SpecDocument::fromMarkdown(
      replaceFirst(md, kTraceOpen, "::: {.derivedX}"), *f.model);
  v = other.document.contentOpt("RSP/RSP-TRAC");
  check("a block of another kind is the value",
        v != nullptr && v->find("{.derivedX}") != std::string::npos);
}

void theStripKindsTurnThePartsOff(const RenditionFixture& f) {
  const som::SpecStripOptions o =
      som::SpecStripOptions::fromNames({"derived"}, {}, {});
  som::SpecDocumentStripOptions extra;
  extra.model = f.model.get();
  extra.rootType = "D04RequirementsSpecification";
  const som::SpecStripResult r = som::SpecDocumentStrip::strip(f.doc, o, extra);
  check("drop derived: no generated block",
        r.readable.has_value() &&
            r.readable->find("{.derived") == std::string::npos);
}

/* ---- the module's helpers ------------------------------------------------ */

void derivedFencesOpenAndClose() {
  using som::mdi::closesDerived;
  using som::mdi::opensDerived;
  check("opens", opensDerived("::: {.derived}"));
  check("opens indented, longer, with a label",
        opensDerived("   :::: {.derived label=\"x\"}"));
  check("four spaces open nothing", !opensDerived("    ::: {.derived}"));
  check("another kind", !opensDerived("::: {.derivedX}"));
  check("two colons", !opensDerived(":: {.derived}"));
  check("closes", closesDerived(":::: {.derived}", "::::"));
  check("closes longer", closesDerived("::: {.derived}", ":::::  "));
  check("shorter does not close", !closesDerived(":::: {.derived}", ":::"));
  check("text does not close", !closesDerived("::: {.derived}", "::: x"));
}

void derivedPlaceholdersResolveToTheEmptyBlockOrGo() {
  using som::mdi::kDerivedPlaceholder;
  using som::mdi::resolveDerivedPlaceholders;
  const std::string kept =
      resolveDerivedPlaceholders(std::string("# H\n\n") + kDerivedPlaceholder +
                                 "\n\n::: {.derived}\nx\n:::\n");
  check("the placeholder before a derived block",
        kept == "# H\n\n::: {.derived}\n:::\n\n::: {.derived}\nx\n:::\n", kept);
  const std::string gone = resolveDerivedPlaceholders(
      std::string("# H\n\n") + kDerivedPlaceholder + "\n\nText.\n");
  check("the placeholder before text goes", gone == "# H\n\nText.\n", gone);
}

} // namespace

int main() {
  derivedFencesOpenAndClose();
  derivedPlaceholdersResolveToTheEmptyBlockOrGo();
  const RenditionFixture f = renditionFixture("generatedTrace");
  generatedTablesOnTheRequirementsSpecification(f);
  generatedPartsOff(f);
  anEditedBlockIsDiscarded(f);
  aRemovedBlockIsAMissingValue(f);
  onlyAClosedDerivedBlockIsRemoved(f);
  theStripKindsTurnThePartsOff(f);
  return reportDone("spec_document_markdown_generated_test");
}
