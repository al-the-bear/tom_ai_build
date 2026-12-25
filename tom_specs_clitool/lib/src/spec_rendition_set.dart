/// A document's rendition as its document set renders it.
///
/// The documents of a set lie in one folder — a project's
/// `<spec-root>/documents/` (`tom_specs_model_rules.md` §9.7) — so the set of
/// a document is every `*.tomspecs.yaml` beside it. Its rendition links the
/// others by their file names alone, and only to sections they hold
/// ([renderSpecDocumentSet]); a document alone in its folder links to nothing
/// outside itself.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The rendition file name of a document file: `x.tomspecs.yaml` →
/// `x.tomspecs.md` (a Markdown document keeps its name).
String renditionFileName(String documentPath) =>
    p.basename(documentPath).replaceFirst(RegExp(r'\.yaml$'), '.md');

/// The other documents of the set [documentPath] belongs to: the
/// `*.tomspecs.yaml` files beside it, by rendition file name, each with its
/// root. [known] (rendition file name → document) replaces what a file holds
/// (a document a command has changed but not written yet). A folder whose
/// files do not form one set (two documents of one root, a file that does not
/// decode) gives no others: the document is rendered alone.
List<SpecSetRenditionMember> siblingRenditionMembers(
  SpecModel model,
  String documentPath, {
  Map<String, SpecDocument> known = const {},
}) {
  final dir = File(documentPath).parent;
  if (!dir.existsSync()) return const [];
  final own = p.normalize(File(documentPath).absolute.path);
  final files =
      dir
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .where(
            (f) =>
                f.endsWith('.tomspecs.yaml') &&
                p.normalize(File(f).absolute.path) != own,
          )
          .toList()
        ..sort();
  if (files.isEmpty) return const [];
  final SpecDocumentSet set;
  try {
    set = SpecDocumentSet.load(model, files);
  } on Object {
    return const [];
  }
  return [
    for (final name in set.names)
      if (set.rootOf(name) case final type?)
        SpecSetRenditionMember(
          renditionFileName(name),
          known[renditionFileName(name)] ?? set[name]!,
          model.roots.firstWhere((r) => r.type == type),
        ),
  ];
}

/// The rendition of [document] (root [root]), the file at [documentPath], as
/// its set renders it (see the library comment). [set], when given, is the
/// set instead of the files beside [documentPath] (a command that was given
/// the set's documents, wherever their files lie). [stamp], when given, is
/// the model version the rendition's DocSpecs header declares: the stamp of
/// the YAML of record it is written beside, so a document and its rendition
/// carry one stamp ([withDocSpecStamp]). The other arguments are the
/// renderer's.
String renderInDocumentSet(
  SpecModel model,
  SpecDocument document,
  SpecRoot root,
  String documentPath, {
  Map<String, SpecDocument> known = const {},
  List<SpecSetRenditionMember>? set,
  bool linkedMarkers = true,
  bool generatedParts = true,
  bool headingDivs = false,
  String? stamp,
}) {
  final file = renditionFileName(documentPath);
  final others =
      set ?? siblingRenditionMembers(model, documentPath, known: known);
  final members = [
    SpecSetRenditionMember(file, document, root),
    for (final m in others)
      if (m.root.type != root.type) m,
  ];
  return withDocSpecStamp(
    renderSpecDocumentSet(
      model,
      members,
      render: {file},
      linkedMarkers: linkedMarkers,
      generatedParts: generatedParts,
      headingDivs: headingDivs,
    )[file]!,
    stamp,
  );
}

/// [markdown] with its DocSpecs header (`<!-- docspec: <schema>/<version> -->`,
/// the first line) declaring [stamp] as its version; unchanged when [stamp]
/// is null or the text has no such header.
///
/// The stamp policy of a rendition: it declares the stamp of its YAML of
/// record, the model version the document is written in, not the version of
/// the model that rendered it. A document kept at an older stamp keeps its
/// rendition at that stamp too, until the document is restamped.
String withDocSpecStamp(String markdown, String? stamp) {
  if (stamp == null || stamp.isEmpty) return markdown;
  return markdown.replaceFirstMapped(
    RegExp(r'^<!-- docspec: ([^/\s]+)/[0-9]+\.[0-9]+ -->'),
    (m) => '<!-- docspec: ${m[1]}/$stamp -->',
  );
}

/// What a readable rendition of the file at [documentPath] needs to link its
/// set: the set's file names by root and every document's anchors
/// ([SpecDocumentMarkdown.documentFiles], [SpecDocumentMarkdown.linkTargets]).
({Map<String, String> files, Map<String, Set<String>> targets})
documentSetLinkContext(
  SpecModel model,
  SpecDocument document,
  SpecRoot root,
  String documentPath,
) {
  String key(SpecRoot r) => r.sectionId ?? r.type;
  final members = [
    SpecSetRenditionMember(renditionFileName(documentPath), document, root),
    for (final m in siblingRenditionMembers(model, documentPath))
      if (m.root.type != root.type) m,
  ];
  final files = {for (final m in members) key(m.root): m.file};
  return (
    files: files,
    targets: {
      for (final m in members)
        key(m.root): specRenditionAnchors(
          SpecDocumentMarkdown(
            model,
            m.document,
            documentFiles: files,
          ).exportRoot(m.root),
        ),
    },
  );
}
