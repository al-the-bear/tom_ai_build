/* The rendition's navigation (`spec_document_markdown_linked.cpp`) through
 * the codec's surface: qualified anchors (SOM §11.2), the `linked` marker and
 * its entries in their order (SOM §11.11), the placeholder resolution, the
 * option that turns the marker off, the strip kinds that do, the file stem
 * and document files of cross-document links, and the parser removing the
 * marker; then the module's own helpers.
 *
 * The shared corpus (`link_rendition_cases.json`) pins whole renditions;
 * these tests hold the module's behaviour over the corpus's
 * `links.meta.json`. Mirrors the C runtime's
 * `tests/spec_document_markdown_linked_test.c` (the Rust runtime's
 * `tests/spec_document_markdown_linked.rs`). */
#include "set_test_support.hpp"

#include "../src/spec_document_markdown_internal.hpp"

using namespace settest;

namespace {

/* The marker paragraph written right after the heading carrying `anchor`, ""
 * when none follows it. */
std::string markerAfter(const std::string& md, const std::string& anchor) {
  const std::string needle = "<a id=\"" + anchor + "\"></a>";
  std::size_t p = 0;
  while (p < md.size()) {
    const std::size_t nl = md.find('\n', p);
    const std::string line =
        md.substr(p, nl == std::string::npos ? std::string::npos : nl - p);
    const bool heading = !line.empty() && line[0] == '#' &&
                         line.find(needle) != std::string::npos;
    if (heading && nl != std::string::npos && nl + 1 < md.size() &&
        md[nl + 1] == '\n') {
      const std::size_t m = nl + 2;
      const std::size_t mend = md.find('\n', m);
      const std::string marker = md.substr(
          m, mend == std::string::npos ? std::string::npos : mend - m);
      static const std::string kTail = "{.linked}";
      if (marker.size() >= kTail.size() &&
          marker.compare(marker.size() - kTail.size(), kTail.size(), kTail) ==
              0) {
        return marker;
      }
      return "";
    }
    if (nl == std::string::npos)
      break;
    p = nl + 1;
  }
  return "";
}

void checkMarker(const std::string& md, const std::string& anchor,
                 const std::string& want) {
  const std::string got = markerAfter(md, anchor);
  check("marker after " + anchor, got == want, got);
}

void markerEntriesOnTheBlueprint() {
  const RenditionFixture f = renditionFixture("copyOf");
  const std::string md =
      renderRoot(*f.model, f.doc, rootWithId(*f.model, "BLU"));
  check("blueprint: the golden rendition", md == f.golden());
  checkMarker(md, "CSUM/CRIT",
              "[Copy of [CRIT](#CRIT), edit it there]{.linked}");
  checkMarker(md, "REQ-EXPORT/LNK-ITEM-LST",
              "[Extracted from [REQD](#REQ-EXPORT/REQD)]{.linked}");
  // An item's entries in the order of SOM §11.11: Also in, Summarised in,
  // Derived from.
  const std::string item = markerAfter(md, "REQ-EXPORT");
  const std::size_t also =
      item.find("Also in [DET REQ-EXPORT](links.det.tomspecs.md#REQ-EXPORT), "
                "held there except "
                "REQ.owner");
  const std::size_t summarised = item.find("; Summarised in [KEY-1](#KEY-1)");
  const std::size_t derived = item.find("; Derived from ");
  check("item marker order",
        also == 1 && summarised != std::string::npos && summarised > also &&
            derived != std::string::npos && derived > summarised,
        item);
  check("the root carries no marker",
        md[0] != '[' && markerAfter(md, "BLU").empty());
  check("anchor below an item",
        md.find("<a id=\"REQ-EXPORT/REQD\"></a>") != std::string::npos);
  check("anchor in a copy",
        md.find("<a id=\"CSUM/CRIT\"></a>") != std::string::npos);
  check("with markers: round trip", roundTrips(md, *f.model, f.doc));
}

void markersOff() {
  const RenditionFixture f = renditionFixture("copyOf");
  const som::SpecRoot& blu = rootWithId(*f.model, "BLU");
  som::SpecMarkdownExportOptions o = linksOptions();
  o.linkedMarkers = false;
  const std::string without = renderRoot(*f.model, f.doc, blu, o);
  check("markers off: no marker",
        without.find("{.linked}") == std::string::npos);
  check("markers off: the anchors stay",
        without.find("<a id=\"CSUM/CRIT\"></a>") != std::string::npos);
  check("markers off: round trip", roundTrips(without, *f.model, f.doc));
  // A marker deleted by hand is restored on the next export.
  const std::string md = renderRoot(*f.model, f.doc, blu);
  const som::SpecMarkdownImport imp =
      som::SpecDocument::fromMarkdown(without, *f.model);
  check("markers off: restored on the next export",
        renderRoot(*f.model, imp.document, blu) == md);
}

void aHandEditedMarkerIsDiscarded() {
  const RenditionFixture f = renditionFixture("copyOf");
  const std::string md =
      renderRoot(*f.model, f.doc, rootWithId(*f.model, "BLU"));
  const std::string edited =
      replaceFirst(md, "[Copy of [CRIT](#CRIT), edit it there]{.linked}",
                   "[Copy of [X](#X), edit it there]{.linked}");
  check("edited marker: round trip", roundTrips(edited, *f.model, f.doc));
}

void textAfterTheMarkerIsAValue() {
  // A paragraph that is more than one `linked` span is the value's, not the
  // marker: it stays content (and the copy's form has no content, so it is
  // rejected rather than silently dropped).
  const RenditionFixture f = renditionFixture("copyOf");
  const std::string md =
      renderRoot(*f.model, f.doc, rootWithId(*f.model, "BLU"));
  const std::string edited =
      replaceFirst(md, "[Copy of [CRIT](#CRIT), edit it there]{.linked}",
                   "[Copy of [CRIT](#CRIT), edit it there]{.linked} and more");
  const som::SpecMarkdownImport imp =
      som::SpecDocument::fromMarkdown(edited, *f.model);
  check("text beside the marker is not dropped",
        stores(imp.document) != stores(f.doc) ||
            !imp.result.rejections.empty());
}

void theEmptyMarkerBeforeALinkedValue() {
  const RenditionFixture f = renditionFixture("emptyMarker");
  const std::string md =
      renderRoot(*f.model, f.doc, populatedRoot(*f.model, f.doc));
  check("the empty marker before the linked value",
        md.find("[]{.linked}\n\n[To be chosen") != std::string::npos, md);
  check("no placeholder is left", md.find('\x1f') == std::string::npos);
  check("empty marker: round trip", roundTrips(md, *f.model, f.doc));
}

void aSummaryRowLinksItsDetailElement() {
  const RenditionFixture f = renditionFixture("summaryRowLink");
  const std::string md =
      renderRoot(*f.model, f.doc, populatedRoot(*f.model, f.doc));
  check("summary rows: the golden rendition", md == f.golden());
  check("the summary row's Id cell is a link",
        md.find("| <a id=\"TOP-BETA\"></a>[TOP-BETA](#TOP-BETA) |") !=
            std::string::npos);
  check("summary rows: round trip", roundTrips(md, *f.model, f.doc));
}

void theFileStemAndDocumentFiles() {
  const RenditionFixture f = renditionFixture("dangling");
  const som::SpecRoot& root = populatedRoot(*f.model, f.doc);
  const std::string stem = renderRoot(*f.model, f.doc, root);
  check("the file stem names the file",
        stem.find("](links.blu.tomspecs.md#REQ-PRESETS)") != std::string::npos);
  const std::string bare =
      renderRoot(*f.model, f.doc, root, som::SpecMarkdownExportOptions());
  check("without a stem",
        bare.find("](blu.tomspecs.md#REQ-PRESETS)") != std::string::npos);
  som::SpecMarkdownExportOptions o = linksOptions();
  o.documentFiles["BLU"] = "blueprint.md";
  const std::string mapped = renderRoot(*f.model, f.doc, root, o);
  check("the document files win",
        mapped.find("](blueprint.md#REQ-PRESETS)") != std::string::npos);
  check("mapped files: round trip", roundTrips(mapped, *f.model, f.doc));
}

som::SpecStripResult stripWith(const RenditionFixture& f,
                               const std::vector<std::string>& drop,
                               const std::vector<std::string>& unmark) {
  const som::SpecStripOptions o =
      som::SpecStripOptions::fromNames(drop, unmark, {});
  som::SpecDocumentStripOptions extra;
  extra.model = f.model.get();
  extra.rootType = "Blueprint";
  extra.fileStem = "links";
  return som::SpecDocumentStrip::strip(f.doc, o, extra);
}

void theStripKindsTurnTheMarkerOff() {
  const RenditionFixture f = renditionFixture("copyOf");
  for (int k = 0; k < 2; k++) {
    const std::string label = k == 0 ? "drop linked" : "unmark linked";
    const som::SpecStripResult r =
        k == 0 ? stripWith(f, {"linked"}, {}) : stripWith(f, {}, {"linked"});
    check(label + ": a readable rendition", r.readable.has_value());
    check(label + ": no marker",
          r.readable.has_value() &&
              r.readable->find("{.linked}") == std::string::npos);
  }
  const som::SpecStripResult r = stripWith(f, {"provenance"}, {});
  check("dropping another kind keeps the marker",
        r.readable.has_value() &&
            r.readable->find("{.linked}") != std::string::npos);
  check("the cross-document link names the stem",
        r.readable.has_value() &&
            r.readable->find("](links.det.tomspecs.md#REQ-EXPORT)") !=
                std::string::npos);
  // The merge back strips with the same stem: the unedited rendition merges
  // without a conflict or a refusal.
  if (r.readable.has_value()) {
    som::SpecStripMergeOptions mo;
    mo.model = f.model.get();
    mo.rootType = "Blueprint";
    mo.fileStem = "links";
    const som::SpecStripMergeResult m =
        som::SpecStripMerge::merge(f.doc, *r.readable, mo);
    check("merge back with the stem", m.ok(),
          m.report().empty() ? std::string() : m.report().front());
  }
}

/* ---- the module's helpers ------------------------------------------------ */

void aLinkedParagraphIsOneLinkedSpan() {
  using som::mdi::isLinkedParagraph;
  check("linked paragraph",
        isLinkedParagraph("[Also in [X](#X), held here]{.linked}"));
  check("the empty marker", isLinkedParagraph("[]{.linked}"));
  check("another kind", !isLinkedParagraph("[a]{.aside}"));
  check("text before the span", !isLinkedParagraph("text [a]{.linked}"));
  check("two spans", !isLinkedParagraph("[a]{.linked} [b]{.linked}"));
}

void placeholdersResolveToTheEmptyMarkerOrGo() {
  using som::mdi::kLinkedPlaceholder;
  using som::mdi::resolveLinkedPlaceholders;
  const std::string kept = resolveLinkedPlaceholders(
      std::string("# H\n\n") + kLinkedPlaceholder + "\n\n[x]{.linked}\n");
  check("the placeholder before a linked value",
        kept == "# H\n\n[]{.linked}\n\n[x]{.linked}\n", kept);
  const std::string gone = resolveLinkedPlaceholders(
      std::string("# H\n\n") + kLinkedPlaceholder + "\n\nText.\n");
  check("the placeholder before text goes", gone == "# H\n\nText.\n", gone);
  const std::string none = resolveLinkedPlaceholders("# H\n");
  check("a rendition without placeholders", none == "# H\n", none);
}

} // namespace

int main() {
  markerEntriesOnTheBlueprint();
  markersOff();
  aHandEditedMarkerIsDiscarded();
  textAfterTheMarkerIsAValue();
  theEmptyMarkerBeforeALinkedValue();
  aSummaryRowLinksItsDetailElement();
  theFileStemAndDocumentFiles();
  theStripKindsTurnTheMarkerOff();
  aLinkedParagraphIsOneLinkedSpan();
  placeholdersResolveToTheEmptyMarkerOrGo();
  return reportDone("spec_document_markdown_linked_test");
}
