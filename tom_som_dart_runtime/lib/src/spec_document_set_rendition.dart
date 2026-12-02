// Renditions of a document set (SOM §11.11): every document rendered with the
// file names of the others and, where a link would point into another
// document, only when that document holds the target.

import 'spec_document.dart';
import 'spec_document_markdown.dart';
import 'spec_model.dart';

/// One document of a set to render: the file name of its rendition (no
/// path: the documents of a set lie in one folder), the document, and the
/// root it populates.
class SpecSetRenditionMember {
  /// The rendition's file name, e.g. `tom_uam.rsp.tomspecs.md`.
  final String file;

  /// The document.
  final SpecDocument document;

  /// The root the document populates.
  final SpecRoot root;

  /// All three are known where a set is read.
  const SpecSetRenditionMember(this.file, this.document, this.root);
}

/// Every `<a id="…"></a>` anchor of a rendition.
Set<String> specRenditionAnchors(String markdown) => {
  for (final m in _anchor.allMatches(markdown)) m.group(1)!,
};

final RegExp _anchor = RegExp(r'<a id="([^"]+)"></a>');

/// The renditions of [members], keyed by their file names.
///
/// Each document is rendered with the others' file names
/// ([SpecDocumentMarkdown.documentFiles]) and with every document's anchors
/// ([SpecDocumentMarkdown.linkTargets]), so a link into another document is
/// written only when the set holds that document and its rendition has the
/// anchor: a document alone links to nothing outside itself. Two passes: the
/// first collects the anchors each rendition writes, the second writes the
/// links against them. [render] (file names) limits the second pass, and the
/// answer, to those documents; the others are rendered once, for their
/// anchors. The other arguments are the renderer's.
Map<String, String> renderSpecDocumentSet(
  SpecModel model,
  List<SpecSetRenditionMember> members, {
  Set<String>? render,
  bool linkedMarkers = true,
  bool generatedParts = true,
  bool headingDivs = false,
}) {
  String key(SpecRoot r) => r.sectionId ?? r.type;
  final files = {for (final m in members) key(m.root): m.file};
  final targets = <String, Set<String>>{};
  for (final m in members) {
    final first = SpecDocumentMarkdown(
      model,
      m.document,
      documentFiles: files,
      linkedMarkers: linkedMarkers,
      generatedParts: generatedParts,
      headingDivs: headingDivs,
    ).exportRoot(m.root);
    targets[key(m.root)] = specRenditionAnchors(first);
  }
  return {
    for (final m in members)
      if (render == null || render.contains(m.file))
        m.file: SpecDocumentMarkdown(
          model,
          m.document,
          documentFiles: files,
          linkTargets: targets,
          linkedMarkers: linkedMarkers,
          generatedParts: generatedParts,
          headingDivs: headingDivs,
        ).exportRoot(m.root),
  };
}
