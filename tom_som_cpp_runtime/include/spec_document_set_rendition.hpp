/* spec_document_set_rendition — renditions of a document set (SOM §11.11):
 * every document rendered with the file names of the others and, where a
 * link would point into another document, only when that document holds the
 * target.
 *
 * A port of `tom_som_dart_runtime/lib/src/spec_document_set_rendition.dart`
 * (and the C `spec_document_set_rendition.h`).
 */
#ifndef SPEC_DOCUMENT_SET_RENDITION_HPP
#define SPEC_DOCUMENT_SET_RENDITION_HPP

#include <map>
#include <optional>
#include <set>
#include <string>
#include <utility>
#include <vector>

#include "spec_document.hpp"
#include "spec_model.hpp"

namespace som {

/* One document of a set to render: the file name of its rendition (no path:
 * the documents of a set lie in one folder), the document, and the root it
 * populates. The document and the root are borrowed. */
struct SpecSetRenditionMember {
  /* The rendition's file name, e.g. `tom_uam.rsp.tomspecs.md`. */
  std::string file;
  /* The document. */
  const SpecDocument* document = nullptr;
  /* The root the document populates. */
  const SpecRoot* root = nullptr;

  SpecSetRenditionMember(std::string file, const SpecDocument& document,
                         const SpecRoot& root)
      : file(std::move(file)), document(&document), root(&root) {}
};

/* Every `<a id="…"></a>` anchor of a rendition. */
std::set<std::string> specRenditionAnchors(const std::string& markdown);

/* The renditions of `members`, keyed by their file names.
 *
 * Each document is rendered with the others' file names
 * (SpecMarkdownExportOptions::documentFiles) and with every document's
 * anchors (SpecMarkdownExportOptions::linkTargets), so a link into another
 * document is written only when the set holds that document and its
 * rendition has the anchor: a document alone links to nothing outside
 * itself. Two passes: the first collects the anchors each rendition writes,
 * the second writes the links against them. `render` (file names) limits the
 * second pass, and the answer, to those documents; the others are rendered
 * once, for their anchors. The other arguments are the renderer's. Throws as
 * markdownExportRoot does. */
std::map<std::string, std::string> renderSpecDocumentSet(
    const SpecModel& model, const std::vector<SpecSetRenditionMember>& members,
    const std::optional<std::set<std::string>>& render = std::nullopt,
    bool linkedMarkers = true, bool generatedParts = true,
    bool headingDivs = false);

}  // namespace som

#endif  // SPEC_DOCUMENT_SET_RENDITION_HPP
