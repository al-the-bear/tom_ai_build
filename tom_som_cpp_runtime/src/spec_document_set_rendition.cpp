/* spec_document_set_rendition — renditions of a document set (SOM §11.11).
 * A port of `tom_som_dart_runtime/lib/src/spec_document_set_rendition.dart`.
 */
#include "spec_document_set_rendition.hpp"

#include <utility>

#include "spec_document_markdown.hpp"

namespace som {

namespace {

std::string rootKey(const SpecRoot& r) {
  return !r.sectionId.empty() ? r.sectionId : r.type;
}

} // namespace

std::set<std::string> specRenditionAnchors(const std::string& markdown) {
  static const std::string kOpen = "<a id=\"";
  static const std::string kClose = "\"></a>";
  std::set<std::string> out;
  std::size_t p = 0;
  while ((p = markdown.find(kOpen, p)) != std::string::npos) {
    const std::size_t v = p + kOpen.size();
    const std::size_t q = markdown.find('"', v);
    if (q != std::string::npos && q > v &&
        markdown.compare(q, kClose.size(), kClose) == 0) {
      out.insert(markdown.substr(v, q - v));
    }
    p = v;
  }
  return out;
}

std::map<std::string, std::string> renderSpecDocumentSet(
    const SpecModel& model, const std::vector<SpecSetRenditionMember>& members,
    const std::optional<std::set<std::string>>& render, bool linkedMarkers,
    bool generatedParts, bool headingDivs) {
  SpecMarkdownExportOptions o;
  o.linkedMarkers = linkedMarkers;
  o.generatedParts = generatedParts;
  o.headingDivs = headingDivs;
  for (const auto& m : members)
    o.documentFiles[rootKey(*m.root)] = m.file;
  // The first pass: the anchors each rendition writes.
  std::map<std::string, std::set<std::string>> targets;
  for (const auto& m : members) {
    targets[rootKey(*m.root)] = specRenditionAnchors(
        markdownExportRootWithOptions(model, *m.document, *m.root, o).markdown);
  }
  // The second pass: the links written against them.
  o.linkTargets = std::move(targets);
  std::map<std::string, std::string> out;
  for (const auto& m : members) {
    if (render.has_value() && render->count(m.file) == 0)
      continue;
    out[m.file] =
        markdownExportRootWithOptions(model, *m.document, *m.root, o).markdown;
  }
  return out;
}

} // namespace som
