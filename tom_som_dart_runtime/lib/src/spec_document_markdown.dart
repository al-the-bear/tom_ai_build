/// DocSpecs-conform Markdown codec for a TomSpecs document (SOM §11).
///
/// The generated/authored `*.md` **is a genuine DocSpecs document**: line 1 is
/// the `<!-- docspec: <schema-id>/<version> -->` declaration, every populated
/// section is one markdown heading whose machine-readable identity is the
/// DocSpecs headline comment `<!--[SECTION-ID]-->` and whose text is the
/// section's **stored headline** when one exists, else the human-readable
/// Title-Case member name (md is a full-fidelity format — stored
/// headlines round-trip). Content values are **normal markdown
/// text** under their heading (no fences, no anchors); `@Form` sections use the
/// DocSpecs plain-text `FieldName: value` format; a list emits its `-LST`
/// **container heading** (the id the generated schema keys its container type by),
/// with the numbered items one level deeper, each carrying the item's
/// **stored section id** when one exists (a date-lettered generated id or
/// an override), else the anonymous positional id — the
/// `@SectionIdPattern` resolved with the 1-based position (`GOAL-ITEM-xxx` →
/// `GOAL-ITEM-1`), else `<member>-<pos>` for a pattern-less list. The container
/// carries no content of its own. On parse, anonymous positional ids recover
/// list membership and order from position; stored ids are kept as stored ids
/// (`som_multiplatform_spec_model.md` §11.5).
/// Id-less members are **transparent** (mirroring
/// the schema generator , SOM §13): a transparent value member's text or form block
/// is the owner's body region, emitted without a heading and bound at its own
/// path; a transparent section/complex member never heads — its id-bearing
/// descendants hoist to the owner's child level (paths keep the transparent
/// segments). Section/complex headings without a field-level `@SectionId`
/// carry the target class's `@SectionId`.
///
/// Escaping (SOM §11.3): a content line starting with `#` at column 0 is
/// emitted as `\#` (and a leading `\#`… run gains one more backslash), except
/// inside fenced code blocks, which shield their lines verbatim. Blank lines
/// inside a value are kept as written; parse trims each value of
/// leading/trailing blank lines only.
///
/// The codec is value-free of any UI: it reads from / resolves against a
/// [SpecModel] (through the [buildSomMetaTree] metadata tree) and a
/// [SpecDocument]. [parse] does **not** mutate the document — it returns staged
/// values keyed exactly like [SpecDocument.toJson] plus a rejection report; [SpecDocument.applyMarkdownResult]
/// applies them. Anything that cannot be mapped — an unknown section id,
/// a child heading under a value leaf, orphaned text — is collected into
/// [SpecMarkdownResult.rejections] rather than dropped (SOM §11.7).
library;

import 'spec_document.dart';
import 'spec_embedded.dart';
import 'spec_document_set.dart'
    show SpecDocumentSet, SpecDocumentSetError, SpecSyncPair;
import 'spec_links_validator.dart'
    show specExpandPattern, specResolveLinkPlace, specResolvePlaceAt;
import 'spec_markdown_table.dart';
import 'spec_meta.dart';
import 'spec_meta_bridge.dart';
import 'spec_model.dart';
import 'spec_notation.dart';
import 'spec_paths.dart';
import 'spec_place.dart';
import 'spec_reflection.dart';
import 'spec_section_id.dart';
import 'spec_value_markdown.dart';

part 'spec_document_markdown_generated.dart';
part 'spec_document_markdown_linked.dart';

/// Why an imported Markdown block was rejected (SOM §11.7 rejection protocol).
enum SpecMarkdownRejectReason {
  /// The heading's section id does not resolve against the schema tree at its
  /// nesting position.
  unknownSection,

  /// A structurally impossible combination — e.g. a child heading nested under
  /// a value-leaf (content/scalar/enum) section.
  kindMismatch,

  /// Body text with no owning value slot — text before the document root
  /// heading.
  orphanContent,

  /// A value-leaf section heading with an empty body.
  missingValue,

  /// A heading line without a parseable `<!--[id]-->` headline comment.
  malformedHeading,

  /// A form-table row, a section-table row or a records column names no field
  /// the form declares.
  unknownField,

  /// A block that breaks the layout grammar: a table without its delimiter
  /// row or with a row of another cell count, a field given twice, a `refs` /
  /// `records` div beside other text or item headings or not holding what it
  /// should, an unclosed `refs` / `records` fence. The message says which.
  malformedBlock,
}

/// One rejected block in a Markdown import (SOM §11.7). Reported, never silently
/// dropped: each carries the source [line], the offending [anchor] (section
/// path or id), the [reason], and a human-readable [message].
class SpecMarkdownRejection {
  /// Reports one rejected block. [anchor] is optional because the earliest
  /// failure — text sitting before any root heading — has nothing to point
  /// at; every other rejection site fills it with the offending section id or
  /// the resolved document path.
  SpecMarkdownRejection({
    required this.line,
    required this.reason,
    required this.message,
    this.anchor,
  });

  /// 1-based source line of the offending heading (or of the orphaned text),
  /// counted over the imported text split on `\n`. This is the coordinate an
  /// editor jumps to, so it is the heading's own line even when the fault is
  /// only detected when the section closes (a value leaf with no body).
  final int line;

  /// The rejection class, for callers that group, count or filter the report
  /// rather than printing it; the human sentence is [message]. Switch on this,
  /// never on the message text.
  final SpecMarkdownRejectReason reason;

  /// One display-ready sentence naming what was wrong, sometimes carrying
  /// context the reason cannot (the list of known root ids, the parent path a
  /// section failed to resolve under). Not a stable identifier — the wording
  /// is free to change.
  final String message;

  /// What the rejection points at: the section id for an unresolvable or
  /// kind-mismatched heading, the resolved document path for a value section
  /// left empty, the raw heading text when no `<!--[ID]-->` comment could be
  /// read at all. Null only for orphan content, which has neither id nor path.
  final String? anchor;

  @override
  String toString() =>
      'line $line: ${reason.name}${anchor != null ? ' ($anchor)' : ''} — '
      '$message';
}

/// The outcome of parsing a Markdown document (SOM §11.7): the staged values
/// plus every rejected block. The values are keyed exactly like
/// [SpecDocument.toJson] so a caller can merge them into a live document as a
/// full overwrite of the covered scope.
class SpecMarkdownResult {
  /// Assembles the parse report. The five required maps/sets are always
  /// determined by a parse (empty when nothing matched), whereas [headlines],
  /// [codeSpecs] and [units] default to empty because they are *staged only on
  /// deviation* — a heading whose text equals the effective default title and
  /// a heading with no `codeSpec` / `units` key contribute nothing, which is
  /// what keeps an untouched document byte-stable across an import/export
  /// round trip.
  SpecMarkdownResult({
    required this.content,
    required this.forms,
    required this.lists,
    required this.rejections,
    required this.rootPrefixes,
    this.headlines = const {},
    this.codeSpecs = const {},
    this.units = const {},
    this.changes = const {},
    this.keptContent = const {},
    this.readableHeader,
  });

  /// The readable header line of a stripped rendition (SOM §11.1, `<!--
  /// readable: … -->`), as written, when the text carried one before its root
  /// heading; null otherwise. The parser skips the line and stages nothing
  /// from it; [SpecReadableHeader.parse] reads its switches and source.
  final String? readableHeader;

  /// Content/scalar/enum leaf values (and section body text): path → value.
  final Map<String, String> content;

  /// The rejected blocks kept for review (SOM §11.7, DocSpecs RN-11): for
  /// every path whose text a rejected block stood in, the value with each such
  /// block written as a `rejected` div at its place. An import that accepts
  /// rejections ([SpecDocument.applyMarkdownResult] with `allowRejections`)
  /// writes these over [content], so nothing written is lost; one that refuses
  /// them never reads it. An empty value removes the path's text: a list
  /// container's lines that went into a block its parent holds. Empty for a
  /// clean parse.
  final Map<String, String> keptContent;

  /// Form values: form path → (field name → value).
  final Map<String, Map<String, String>> forms;

  /// List membership: list path → `{seq, items, ids?}` (the
  /// [SpecDocument.toJson] shape), recovered from the item headings.
  final Map<String, Map<String, Object?>> lists;

  /// Stored headlines: path → heading text, staged only when the
  /// parsed heading text differs from the effective default title (keeping
  /// untouched documents byte-stable).
  final Map<String, String> headlines;

  /// Stored codeSpec mappings (codespecs_mapping.md §9.2): path → the
  /// comma-joined list of CodeSpecs code locations parsed from the
  /// `codeSpec="…"` key in the heading comment. Staged whenever present
  /// (codeSpec has no effective default).
  final Map<String, String> codeSpecs;

  /// Stored generation units (SOM §11.2): path → the comma-joined list of
  /// generation-unit ids parsed from the `units="…"` key in the heading
  /// comment. Staged whenever present (absent means the default).
  final Map<String, String> units;

  /// Stored heading change ids (SOM §11.2): path → the comma-joined list of
  /// change items parsed from the `changes="…"` key in the heading comment,
  /// as written. Staged whenever present.
  final Map<String, String> changes;

  /// Every rejected block, in source order.
  final List<SpecMarkdownRejection> rejections;

  /// The root segment(s) the import covers (the first segment of each accepted
  /// path) — the scope a full-overwrite apply purges before writing.
  final Set<String> rootPrefixes;

  /// Whether the parse was clean (no rejections).
  bool get isClean => rejections.isEmpty;

  /// The number of leaf values successfully parsed (content + form fields).
  int get appliedCount =>
      content.length + forms.values.fold<int>(0, (a, m) => a + m.length);
}

/// A Markdown document loaded by [SpecDocument.fromMarkdown]: the document
/// built from every accepted block, and the parse report it came from.
class SpecMarkdownImport {
  /// Both are set by the import that produced them.
  SpecMarkdownImport({required this.document, required this.result});

  /// The document holding every value the parse accepted.
  final SpecDocument document;

  /// The parse report, rejections included.
  final SpecMarkdownResult result;

  /// The blocks the parse rejected, in source order; they are not in
  /// [document].
  List<SpecMarkdownRejection> get rejections => result.rejections;
}

/// Codec binding a [SpecModel] and a concrete [SpecDocument] to the DocSpecs
/// Markdown import/export format (SOM §11).
class SpecDocumentMarkdown {
  /// Binds the codec to the schema it resolves headings against and to the
  /// concrete instance it reads values from. Both are mandatory: emit needs
  /// the model for section ids and member kinds and the document for values,
  /// and parse needs the model to decide whether a heading is legal at its
  /// nesting position. Neither is copied — the codec holds live references, so
  /// later mutations are visible; only the per-root metadata trees are cached.
  ///
  /// The emitter writes the reading-view layout (SOM §11.4, §11.5): form
  /// tables between `Field:` paragraphs, reference lines, record tables,
  /// section tables and an HTML anchor in every heading. [parse] reads it and
  /// the older layout of `Field:` lines alike.
  ///
  /// [fileStem] and [documentFiles] name the files cross-document reference
  /// links point at: a root's rendition is
  /// `<fileStem>.<root id in lower case>.tomspecs.md` unless [documentFiles]
  /// maps the root (by section id or type) to another file name. A link
  /// names the file alone, no path: the documents of a set lie in one folder.
  ///
  /// [linkTargets], when given, holds the anchors of every document of the
  /// set, keyed by its root's section id (or type): a link into another
  /// document is then written only when that document is in the set and has
  /// the anchor; otherwise its text stays, plain. Without it every link the
  /// model implies is written. [renderSpecDocumentSet] fills both.
  ///
  /// [headingDivs] writes every section deeper than level 6 as a styled-div
  /// heading (`<div class="heading<N>" style="…">…</div>`, SOM §11.2), the
  /// form a stripped rendition for stakeholders uses; [parse] reads both
  /// forms whatever this flag says. [readableHeader], when given, is written
  /// as the line after the `docspec` declaration (SOM §11.1): the readable
  /// header of a stripped rendition, which [parse] skips.
  SpecDocumentMarkdown(
    this.model,
    this.document, {
    this.fileStem,
    this.documentFiles = const {},
    this.headingDivs = false,
    this.readableHeader,
    this.linkedMarkers = true,
    this.generatedParts = true,
    this.linkTargets,
  });

  /// The anchors of each document of the set, keyed by its root's section id
  /// (or type); null writes every link the model implies (see the
  /// constructor).
  final Map<String, Set<String>>? linkTargets;

  /// Whether a link into [root] at [anchor] is written: always without
  /// [linkTargets], else only when the set holds [root] and its rendition the
  /// anchor.
  bool _hasTarget(SpecRoot root, String anchor) {
    final targets = linkTargets;
    if (targets == null) return true;
    final anchors = targets[root.sectionId ?? root.type] ?? targets[root.type];
    return anchors != null && anchors.contains(anchor);
  }

  /// Whether [root] is a document of the set ([linkTargets]) whose rendition
  /// lacks [anchor]: the element is not there, so a note saying it is would
  /// be false. Without [linkTargets], or with [root] not in the set, nothing
  /// is known and this is false.
  bool _lacksTarget(SpecRoot root, String anchor) {
    final targets = linkTargets;
    if (targets == null) return false;
    final anchors = targets[root.sectionId ?? root.type] ?? targets[root.type];
    return anchors != null && !anchors.contains(anchor);
  }

  /// Whether the generated parts (SOM §11.12) are written at their sections;
  /// a stripped rendition dropping `derived` turns it off. The parser removes
  /// them either way.
  final bool generatedParts;

  /// Whether the `linked` marker is written after a markable heading (SOM
  /// §11.11); a stripped rendition dropping `linked` turns it off. The parser
  /// removes the marker either way.
  final bool linkedMarkers;

  /// Whether sections deeper than level 6 are written as styled-div headings
  /// (SOM §11.2).
  final bool headingDivs;

  /// The readable header line written after the `docspec` declaration, or
  /// null for none (SOM §11.1).
  final String? readableHeader;

  /// The stem of the document set's file names (`tom_uam` of
  /// `tom_uam.rsp.tomspecs.md`); null writes `<root id>.tomspecs.md`.
  final String? fileStem;

  /// File names for roots that do not follow the
  /// `<fileStem>.<root id>.tomspecs.md` convention, keyed by the root's section
  /// id or type.
  final Map<String, String> documentFiles;

  /// The root the current export renders (the target of same-document links).
  SpecRoot? _currentRoot;

  /// The navigation of the root the current export renders (SOM §11.11).
  _Navigation? _nav;

  /// The generated parts of the root the current export renders (SOM §11.12).
  _Generated? _gen;

  /// Whether a generated part stands at or beneath [path] of the current
  /// export, which writes its heading even without a value.
  bool _forced(String path) => _gen?.forces(path) ?? false;

  /// The Blueprint's root and the model's anchor pairs, from the model alone;
  /// none when the model's synced positions cannot be paired.
  late final (String?, List<SpecSyncPair>) _syncPairs = () {
    try {
      final set = SpecDocumentSet(model, const {});
      return (set.blueprintRoot, set.pairs);
    } on SpecDocumentSetError {
      return (null, const <SpecSyncPair>[]);
    }
  }();

  /// The schema side of the codec: supplies the root types, section ids and
  /// member kinds every heading is checked against. A heading id unknown to
  /// this model is rejected (SOM §11.7), never guessed at, so importing a
  /// document written against a newer model reports rather than silently drops.
  final SpecModel model;

  /// The instance side: the source of values on emit. Parse never writes to
  /// it — the staged [SpecMarkdownResult] is handed back for the caller to
  /// apply — so a failed import cannot leave the document half-updated.
  final SpecDocument document;

  /// Metadata trees per root type, built lazily (the generated facades will
  /// hand these in directly; until then the bridge derives them).
  final Map<String, SomMetaTree> _trees = {};

  SomMetaTree _treeFor(String rootType) => _trees.putIfAbsent(
    rootType,
    () => buildSomMetaTree(model, rootType: rootType),
  );

  // --- Naming helpers (SOM §11.2 / §11.5) ----------------------------------

  /// `introductionAndScope` / `DemoItem` → `Introduction And Scope` /
  /// `Demo Item`: a camel/Pascal-case identifier expanded into Title Case.
  static String titleCase(String name) {
    final words = <String>[];
    final b = StringBuffer();
    for (var i = 0; i < name.length; i++) {
      final c = name[i];
      final isUpper = c.toUpperCase() == c && c.toLowerCase() != c;
      if (isUpper && b.isNotEmpty) {
        words.add(b.toString());
        b.clear();
      }
      b.write(c);
    }
    if (b.isNotEmpty) words.add(b.toString());
    return [
      for (final w in words)
        w.isEmpty ? w : w[0].toUpperCase() + w.substring(1),
    ].join(' ');
  }

  /// `Demo Document` → `demo-document`: the DocSpecs schema id of a
  /// `@Document` name (SOM §11.1). Every run of characters other than letters
  /// and digits becomes one dash, and dashes at either end go, the generator's
  /// rule for the shipped schema folders:
  /// `Architecture & Technology Specification` →
  /// `architecture-technology-specification`.
  static String kebabCase(String title) => title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');

  /// The item heading title stem: Title-Case element class name with a
  /// trailing `Entry` dropped (SOM §11.5, normative).
  static String itemTitleStem(String elementClassName) {
    var stem = elementClassName;
    if (stem.length > 5 && stem.endsWith('Entry')) {
      stem = stem.substring(0, stem.length - 5);
    }
    return titleCase(stem);
  }

  /// The `FieldName` label written for a form field: the model field name with
  /// the first letter upper-cased (SOM §11.4).
  static String formLabel(String fieldName) => fieldName.isEmpty
      ? fieldName
      : fieldName[0].toUpperCase() + fieldName.substring(1);

  // --- Export (SOM §11.1–§11.8) --------------------------------------------

  /// The section id written into (and matched from) a heading for [node]
  /// (SOM §11.2/§11.8): the field-level `@SectionId` when present; for
  /// section/complex nodes whose field carries none, the target **class**'s
  /// `@SectionId` (the id the generated schema types are keyed by); else the path
  /// segment (the member name).
  ///
  /// The class id comes from [SomMetaNode.classSectionId], exactly as the YAML
  /// codec's key does, and never from `model.classNamed(node.className)`: a
  /// wrapper section (`TextSection`, `FlowDiagramSection`, …) has no exported
  /// class, so its node carries the **owner's** class name, and that lookup
  /// returned the owner's id — a heading the schema rejects as the owner nested
  /// in itself.
  String _headingIdOf(SomMetaNode node) =>
      node.sectionId ??
      ((node.kind == SomMetaKind.section || node.kind == SomMetaKind.complex)
          ? node.classSectionId
          : null) ??
      node.segment;

  // --- Transparency (SOM §11.2, mirroring the schema generator , SOM §13) ----------
  //
  // The `docspecs-schema` generator (SOM §13) is normative: only **section-bearing**
  // nodes (those with a real `@SectionId`, field- or class-level) become
  // section types; id-less members are *transparent* — they are not sections
  // of their own. The markdown format mirrors that exactly:
  //
  //   * a transparent value member (content/scalar/enum/form without an id)
  //     is emitted headinglessly into its owner's *body region* (text, or a
  //     `FieldName: value` form block);
  //   * a transparent section/complex member gets no heading; its id-bearing
  //     descendants surface as the owner's direct child headings (the schema's
  //     "nearest section-bearing descendant" hoisting), with document paths
  //     still running through the transparent segments;
  //   * lists are never transparent — the `-LST` container heads (SOM §11.2) and
  //     the items head one level below it (positional id / `<member>-<pos>`).
  //
  // Principled canonicalisation losses (documented, accepted): multiple
  // transparent content members of one owner merge into the first on parse,
  // and a form-field label colliding across an owner's transparent forms binds
  // to the nearest form in slot order.

  /// A section/complex member with no field- or class-level `@SectionId`:
  /// heading-less, its children hoist to the owner.
  /// A wrapper section such as `TextSection` is one of these: it has neither
  /// id, so its own text is a body slot of the owner (SOM §11.6).
  bool _isTransparentSection(SomMetaNode n) =>
      (n.kind == SomMetaKind.section || n.kind == SomMetaKind.complex) &&
      n.sectionId == null &&
      n.classSectionId == null;

  /// Whether [n] is a `@SameAs` copy: its member carries the annotation.
  bool _isCopyNode(SomMetaNode n) {
    final member = n.memberName;
    final parent = n.parent;
    if (member == null || parent == null) return false;
    return model.classNamed(parent.className)?.fieldNamed(member)?.sameAs !=
        null;
  }

  /// A value member (content/scalar/enum/form) with no `@SectionId`: emitted
  /// into the owner's body region instead of under an own heading.
  bool _isTransparentValue(SomMetaNode n) =>
      n.sectionId == null &&
      (n.kind == SomMetaKind.content ||
          n.kind == SomMetaKind.scalar ||
          n.kind == SomMetaKind.enumValue ||
          n.kind == SomMetaKind.form);

  /// The ordered *body slots* of [node]: every transparent value member and
  /// every transparent section (whose own path may carry body text), collected
  /// depth-first through transparent sections. These are the value positions
  /// that share the owner's heading body.
  List<(SomMetaNode, String)> _bodySlots(SomMetaNode node) {
    final out = <(SomMetaNode, String)>[];
    void collect(SomMetaNode n, String prefix) {
      for (final c in n.children) {
        if (c.recursive) continue;
        final rel = prefix.isEmpty ? c.segment : '$prefix/${c.segment}';
        if (_isTransparentValue(c)) {
          out.add((c, rel));
        } else if (_isTransparentSection(c)) {
          out.add((c, rel));
          collect(c, rel);
        }
      }
    }

    collect(node, '');
    return out;
  }

  /// The ordered *effective children* of [node]: every section-bearing child
  /// and every list, hoisted through transparent sections — exactly the
  /// headings (and item-heading owners) the generated schema knows at this position.
  /// Each entry carries the relative path from [node] (which runs through the
  /// transparent segments).
  List<(SomMetaNode, String)> _effectiveChildren(SomMetaNode node) {
    final out = <(SomMetaNode, String)>[];
    void collect(SomMetaNode n, String prefix) {
      for (final c in n.children) {
        if (c.recursive) continue;
        final rel = prefix.isEmpty ? c.segment : '$prefix/${c.segment}';
        if (_isTransparentValue(c)) continue; // body region
        if (_isTransparentSection(c)) {
          collect(c, rel);
        } else {
          out.add((c, rel));
        }
      }
    }

    collect(node, '');
    return out;
  }

  /// Renders the populated subtree of [root] as a DocSpecs-conform Markdown
  /// document. Throws [ArgumentError] on the two conditions this format cannot
  /// represent without losing the round-trip: a content value containing an
  /// unterminated fenced code block (which would shield the remainder of the
  /// document from heading detection), and a form holding a field the model
  /// does not declare (SOM §9, "Form-field order").
  String exportRoot(SpecRoot root) => exportRootWithMap(root).markdown;

  /// [exportRoot], plus the document path behind every heading it wrote —
  /// the one place that knows which node a heading came from.
  ///
  /// A caller holding a rendition line (a DocSpecs schema finding, an editor
  /// cursor) resolves it through [SpecMarkdownRendition.pathAtLine] instead
  /// of re-deriving the renderer's layout. Section ids repeat across a
  /// document, so the id alone does not say which node a line belongs to.
  SpecMarkdownRendition exportRootWithMap(SpecRoot root) {
    _headingPaths.clear();
    final markdown = _exportRoot(root);
    final headingPaths = <int, String>{};
    final fence = MarkdownFenceTracker();
    final lines = markdown.split('\n');
    var next = 0;
    for (var i = 0; i < lines.length && next < _headingPaths.length; i++) {
      final line = lines[i];
      if (!fence.inFence && _emittedHeading.hasMatch(line)) {
        headingPaths[i + 1] = _headingPaths[next++];
      }
      fence.feed(line);
    }
    return SpecMarkdownRendition(markdown, headingPaths);
  }

  /// A heading line as [_writeHeading] writes it. Body text never matches:
  /// heading-like body lines are escaped (SOM §11.3) and fenced ones skipped.
  static final RegExp _emittedHeading = RegExp(
    r'^(?:#+ <!--\[|<div class="heading[0-9]+"[^>]*><!--\[)',
  );

  /// The paths of the headings written by the current export, in order.
  final List<String> _headingPaths = [];

  String _exportRoot(SpecRoot root) {
    _currentRoot = root;
    _nav = _Navigation(this, root);
    _gen = generatedParts ? _Generated(_nav!) : null;
    _sortedKeys.clear();
    final tree = _treeFor(root.type);
    final node = tree.root;
    final b = StringBuffer();
    b.writeln(
      '<!-- docspec: ${kebabCase(root.title)}/'
      '${model.modelVersionString} -->',
    );
    if (readableHeader != null) b.writeln(readableHeader);
    b.writeln(lintScopeComment);
    final rootSeg = node.segment;
    _writeHeading(
      b,
      1,
      rootSeg,
      document.headline(rootSeg) ?? node.headline ?? root.title,
      path: rootSeg,
      codeSpec: document.codeSpec(rootSeg),
      units: document.units(rootSeg),
    );
    _writeSectionBody(b, node, rootSeg);
    _writeChildren(b, node, rootSeg, 2);
    _nav = null;
    _gen = null;
    // References first: the linked pass reads the paragraphs they stand in.
    final resolved = _resolveLinkedPlaceholders(
      _resolveReferenceLinks(_resolveDerivedPlaceholders(b.toString())),
    );
    // A stored reference `[ID]` is written as a link to its heading (SOM
    // §11.3, *Markdown inside a value*); the parser reads it back as `[ID]`.
    final anchors = {
      for (final m in _renditionAnchor.allMatches(resolved)) m.group(1)!,
    };
    final markdown = anchors.isEmpty
        ? resolved
        : specLinkValueReferences(resolved, _AnchorIndex(anchors).resolve);
    // One newline ends the file: the last section's blank line would make
    // two (MD012).
    return '${markdown.trimRight()}\n';
  }

  /// Writes the body region of a section heading: the section path's own
  /// content value plus every transparent body slot (id-less content text and
  /// form blocks, hoisted through transparent sections) in model order.
  ///
  /// A slot whose text the parser would otherwise bind elsewhere is preceded
  /// by a slot marker (SOM §11.6): text after anything already written, a form
  /// preamble that is not the region's default target, and a form whose labels
  /// another form of the region shares. A body the parser reads correctly
  /// without markers gets none, so such documents carry no marker lines.
  void _writeSectionBody(StringBuffer b, SomMetaNode node, String path) {
    final slots = _bodySlots(node);
    final formSlots = [
      for (final s in slots)
        if (s.$1.kind == SomMetaKind.form) s,
    ];
    final hasForms = formSlots.isNotEmpty;
    final defaultRel = _defaultBodyRel(slots);
    var written = false;

    void marker(String rel) => b
      ..writeln('<!-- slot: $rel -->')
      ..writeln();

    void text(String rel, String? value, String valuePath) {
      if (value == null) return;
      final prepared = _prepareValue(value, valuePath);
      if (prepared.isEmpty) return;
      if (written || rel != defaultRel) marker(rel);
      final lines = prepared.split('\n');
      for (final line in lines) {
        b.writeln(hasForms && _labelShaped.hasMatch(line) ? ' $line' : line);
      }
      b.writeln();
      written = true;
    }

    if (slots.isEmpty) {
      _writeBody(b, document.content(path), path);
      return;
    }
    text('.', document.content(path), path);
    for (final (slot, rel) in slots) {
      final slotPath = '$path/$rel';
      if (slot.kind != SomMetaKind.form) {
        text(rel, document.content(slotPath), slotPath);
        continue;
      }
      if (!_formHasValues(slot, slotPath)) continue;
      final preamble = document.content(slotPath);
      final hasPreamble =
          preamble != null && _prepareValue(preamble, slotPath).isNotEmpty;
      final labels = {
        for (final f in slot.form?.fields ?? const <SomFormFieldMeta>[])
          f.name.toLowerCase(),
      };
      final collides = formSlots.any(
        (o) =>
            o.$2 != rel &&
            (o.$1.form?.fields ?? const <SomFormFieldMeta>[]).any(
              (f) => labels.contains(f.name.toLowerCase()),
            ),
      );
      final needsMarker = hasPreamble
          ? (written || rel != defaultRel)
          : (collides && (written || formSlots.first.$2 != rel));
      if (needsMarker) marker(rel);
      _writeForm(b, slot, slotPath);
      written = true;
    }
  }

  /// The body slot unmarked body text binds to on import (SOM §11.6): the
  /// first non-form slot; with none, the form on the `content` member, else
  /// the first form; with no slot at all the owner itself (`.`).
  String _defaultBodyRel(List<(SomMetaNode, String)> slots) {
    for (final (slot, rel) in slots) {
      if (slot.kind != SomMetaKind.form) return rel;
    }
    for (final (_, rel) in slots) {
      if (rel == 'content') return rel;
    }
    return slots.isEmpty ? '.' : slots.first.$2;
  }

  void _writeChildren(
    StringBuffer b,
    SomMetaNode node,
    String basePath,
    int depth,
  ) {
    for (final (child, rel) in _effectiveChildren(node)) {
      final path = '$basePath/$rel';
      if (!document.hasValuesUnder(path) && !_forced(path)) continue;
      switch (child.kind) {
        case SomMetaKind.content:
        case SomMetaKind.scalar:
        case SomMetaKind.enumValue:
          final value = document.content(path);
          if (value == null && !_forced(path)) break;
          _writeHeading(
            b,
            depth,
            _headingIdOf(child),
            document.headline(path) ?? _titleOf(child),
            path: path,
            codeSpec: document.codeSpec(path),
            units: document.units(path),
          );
          _writeBody(b, value, path);
        case SomMetaKind.form:
          if (!_formHasValues(child, path)) break;
          _writeHeading(
            b,
            depth,
            _headingIdOf(child),
            document.headline(path) ?? _titleOf(child),
            path: path,
            codeSpec: document.codeSpec(path),
            units: document.units(path),
          );
          _writeForm(b, child, path);
        case SomMetaKind.section:
        case SomMetaKind.complex:
          _writeHeading(
            b,
            depth,
            _headingIdOf(child),
            document.headline(path) ?? _titleOf(child),
            path: path,
            codeSpec: document.codeSpec(path),
            units: document.units(path),
            sectionTable: _writeSectionTable(StringBuffer(), child, path),
          );
          _writeSectionBody(b, child, path);
          if (!_writeSectionTable(b, child, path)) {
            _writeChildren(b, child, path, depth + 1);
          }
        case SomMetaKind.list:
          _writeList(b, child, path, depth);
      }
    }
  }

  /// Emits list [node] as its `-LST` container heading (SOM §11.2/§11.5) at
  /// [depth], wrapping the numbered item headings one level deeper. The
  /// container is a real section — the id the generated schema keys its container
  /// type by — but carries **no content of its own** (schema content
  /// min/max-text-length 0). Item identity is the stored id when one exists,
  /// else positional.
  void _writeList(
    StringBuffer b,
    SomMetaNode node,
    String listPath,
    int depth,
  ) {
    final items = document.listItems(listPath);
    if (items.isEmpty && !_forced(listPath)) return;
    // The container heading: its id is the list's `-LST` `@SectionId` (else the
    // member segment for a pattern-less list); its title is the stored
    // headline, else the member name.
    _writeHeading(
      b,
      depth,
      _headingIdOf(node),
      document.headline(listPath) ?? _titleOf(node),
      path: listPath,
      codeSpec: document.codeSpec(listPath),
      units: document.units(listPath),
    );
    // Item heading stem. Complex lists derive it from the element class name
    // (SOM §11.5, `Entry` dropped). A scalar list (`List<String>`, shape 6) has
    // no element class — its element `typeName` is literally `String`, which
    // would render "String 1", "String 2". Derive the stem from the list FIELD
    // instead (its member name, Title-Cased like the container heading) so a
    // populated scalar list gets meaningful per-item headings.
    final stem = itemStemOf(node);
    final pattern = node.sectionIdPattern ?? node.elementNode?.sectionIdPattern;
    if (_writeReferenceLine(b, node, items, pattern) ||
        _writeRecordTable(b, node, items, pattern)) {
      return;
    }
    for (var i = 0; i < items.length; i++) {
      final itemPath = items[i];
      final pos = i + 1;
      // The heading id is the item's STORED section
      // id when one exists (a generated id or an override);
      // only anonymous items fall back to the positional id — the
      // `@SectionIdPattern` resolved with the 1-based position
      // (`GOAL-ITEM-xxx` → `GOAL-ITEM-1`), else `<member>-<pos>` for a
      // pattern-less list. On parse, numbered-pattern ids recover membership
      // and order from position; other pattern-shaped ids parse back as stored
      // ids. Items sit one level below the container.
      final id = effectiveListItemSectionId(
        storedId: document.itemSectionId(itemPath),
        pattern: pattern,
        position: pos,
        fallbackStem: node.memberName ?? node.segment,
      );
      final element = node.elementNode;
      _writeHeading(
        b,
        depth + 1,
        id,
        document.headline(itemPath) ?? '$stem $pos',
        path: itemPath,
        codeSpec: document.codeSpec(itemPath),
        units: document.units(itemPath),
        sectionTable:
            element != null &&
            !element.recursive &&
            _writeSectionTable(StringBuffer(), element, itemPath),
      );
      if (element == null) {
        // Scalar list: the item's value is its body.
        _writeBody(b, document.content(itemPath) ?? '', itemPath);
      } else {
        _writeSectionBody(b, element, itemPath);
        if (!element.recursive && !_writeSectionTable(b, element, itemPath)) {
          _writeChildren(b, element, itemPath, depth + 2);
        }
      }
    }
  }

  /// The stored field names at form [path] that [node] does not declare,
  /// sorted (SOM §9, "Form-field order").
  ///
  /// The emit walk is meta-driven — it iterates the model's declared fields —
  /// so a stored field the model does not know is invisible to it and cannot be
  /// dropped *loudly*. Seeing it at all needs this deliberate reverse check:
  /// store keys minus meta keys, which is the check the yaml codec already has
  /// (SOM §12.8).
  List<String> _undeclaredFormFields(SomMetaNode node, String path) {
    final declared = {
      for (final f in node.form?.fields ?? const <SomFormFieldMeta>[]) f.name,
    };
    return document
        .formFieldNames(path)
        .where((n) => !declared.contains(n))
        .toList()
      ..sort();
  }

  /// Throws when the form at [path] holds a field the model does not declare
  /// (SOM §9, "Form-field order" — md refuses, matching yaml).
  ///
  /// Emitting it is impossible: the DocSpecs markdown grammar has no spelling
  /// for a field outside the model, and omitting it would lose a stored value
  /// in a file that looks complete. On import a partial document is normal and
  /// the codec reports-and-skips (SOM §11.7); on export the document is complete
  /// and a lossy rendering is a trap, so the codec refuses instead.
  void _checkFormDeclared(SomMetaNode node, String path) {
    final undeclared = _undeclaredFormFields(node, path);
    if (undeclared.isEmpty) return;
    throw ArgumentError(
      'form at "$path" holds a field "${undeclared.first}" '
      'unknown to the model; it cannot be represented in the DocSpecs '
      'markdown format',
    );
  }

  /// Whether the `@Form` node at [path] has anything to emit: its preamble
  /// content (SOM §11.4 rule 7 — the DocSpecs `${text[]}` region), or any
  /// populated field.
  ///
  /// An undeclared stored field counts too — not because it can be emitted, but
  /// so the section is still *visited* and [_writeForm] refuses. Without it a
  /// form holding nothing but undeclared fields would vanish unseen, which is
  /// the silent drop this check exists to prevent.
  bool _formHasValues(SomMetaNode node, String path) {
    if (document.hasContent(path)) return true;
    for (final f in node.form?.fields ?? const <SomFormFieldMeta>[]) {
      if (document.formField(path, f.name) != null) return true;
    }
    return _undeclaredFormFields(node, path).isNotEmpty;
  }

  /// Writes a `@Form` section body as [_writeFormTables] lays it out (SOM
  /// §11.4). Throws [ArgumentError] when the form holds a field the model does
  /// not declare.
  void _writeForm(StringBuffer b, SomMetaNode node, String path) {
    _checkFormDeclared(node, path);
    _writeFormTables(b, node, path);
  }

  // --- Reading view: reference lines, record tables, section tables --------

  /// Every stored key at or below [prefix] in [keys].
  /// The keys of [sorted] at or below [prefix]: a binary search to the first
  /// key not before it, then the run sharing it as a prefix, so a large
  /// document is not scanned once per list item.
  static Iterable<String> _under(List<String> sorted, String prefix) sync* {
    var lo = 0, hi = sorted.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (sorted[mid].compareTo(prefix) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    for (var i = lo; i < sorted.length && sorted[i].startsWith(prefix); i++) {
      final k = sorted[i];
      if (k.length == prefix.length || k.codeUnitAt(prefix.length) == 0x2F) {
        yield k;
      }
    }
  }

  /// The document's keys of one kind, sorted once per export for [_under].
  final Map<String, List<String>> _sortedKeys = {};

  List<String> _sorted(String kind, Iterable<String> keys) =>
      _sortedKeys[kind] ??= keys.toList()..sort();

  bool _hasKeys(String path) =>
      (document.codeSpec(path)?.isNotEmpty ?? false) ||
      (document.units(path)?.isNotEmpty ?? false) ||
      document.changes(path) != null;

  /// The id of item [pos] (1-based) of [node] at [itemPath], as its heading
  /// carries it.
  String _itemId(SomMetaNode node, String itemPath, int pos, String? pattern) =>
      effectiveListItemSectionId(
        storedId: document.itemSectionId(itemPath),
        pattern: pattern,
        position: pos,
        fallbackStem: node.memberName ?? node.segment,
      );

  /// The item class's own form (its class-level `@Form`, a transparent body
  /// slot), or null when the class carries none or more than one.
  (SomMetaNode, String)? _itemForm(SomMetaNode element) {
    final forms = [
      for (final s in _bodySlots(element))
        if (s.$1.kind == SomMetaKind.form) s,
    ];
    return forms.length == 1 ? forms.single : null;
  }

  /// Whether the item at [itemPath] holds values only in its form at
  /// [formPath], all of them table cells: no preamble, no other content,
  /// form or list, no `codeSpec` / `units`, no headline other than the item's
  /// own when [allowHeadline].
  bool _isFormOnlyItem(
    SomMetaNode form,
    String itemPath,
    String formPath, {
    required bool allowHeadline,
  }) {
    if (_under(_sorted('content', document.contentPaths), itemPath).isNotEmpty)
      return false;
    if (_under(_sorted('lists', document.listPaths), itemPath).isNotEmpty)
      return false;
    if (_under(_sorted('units', document.unitsPaths), itemPath).isNotEmpty)
      return false;
    if (_under(
      _sorted('changes', document.changesPaths),
      itemPath,
    ).isNotEmpty) {
      return false;
    }
    if (_under(
      _sorted('forms', document.formPaths),
      itemPath,
    ).any((k) => k != formPath)) {
      return false;
    }
    for (final h in _under(
      _sorted('headlines', document.headlinePaths),
      itemPath,
    )) {
      if (!allowHeadline || h != itemPath) return false;
    }
    if (_hasKeys(itemPath) || _hasKeys(formPath)) return false;
    if (_undeclaredFormFields(form, formPath).isNotEmpty) return false;
    var any = false;
    for (final f in form.form?.fields ?? const <SomFormFieldMeta>[]) {
      final value = document.formField(formPath, f.name);
      if (value == null) continue;
      if (!_isCellValue(f, value)) return false;
      any = true;
    }
    return any;
  }

  /// A list whose every item holds only one reference id becomes one `refs`
  /// div of links in list order (BP-11). All or nothing; returns whether it
  /// was written.
  bool _writeReferenceLine(
    StringBuffer b,
    SomMetaNode node,
    List<String> items,
    String? pattern,
  ) {
    final element = node.elementNode;
    if (element == null || element.recursive) return false;
    (SomMetaNode, String)? ref;
    for (final (child, rel) in _effectiveChildren(element)) {
      final fields = child.form?.fields ?? const <SomFormFieldMeta>[];
      if (child.kind == SomMetaKind.form &&
          fields.length == 1 &&
          fields.single.refersTo.isNotEmpty &&
          child.extra.any((e) => e.annotation == 'Reference')) {
        ref = (child, rel);
        break;
      }
    }
    if (ref == null) return false;
    final field = ref.$1.form!.fields.single;
    final links = <String>[];
    for (var i = 0; i < items.length; i++) {
      final itemPath = items[i];
      final refPath = '$itemPath/${ref.$2}';
      final stored = document.itemSectionId(itemPath);
      final positional = effectiveListItemSectionId(
        storedId: null,
        pattern: pattern,
        position: i + 1,
        fallbackStem: node.memberName ?? node.segment,
      );
      if (stored != null && stored != positional) return false;
      if (_under(
            _sorted('content', document.contentPaths),
            itemPath,
          ).isNotEmpty ||
          _under(_sorted('lists', document.listPaths), itemPath).isNotEmpty ||
          _under(_sorted('units', document.unitsPaths), itemPath).isNotEmpty ||
          _under(
            _sorted('changes', document.changesPaths),
            itemPath,
          ).isNotEmpty ||
          _under(
            _sorted('headlines', document.headlinePaths),
            itemPath,
          ).isNotEmpty ||
          _under(
            _sorted('forms', document.formPaths),
            itemPath,
          ).any((k) => k != refPath) ||
          _hasKeys(itemPath) ||
          _hasKeys(refPath)) {
        return false;
      }
      final names = document.formFieldNames(refPath).toList();
      if (names.length != 1 || names.single != field.name) return false;
      final id = document.formField(refPath, field.name)!.trim();
      if (!_idShape.hasMatch(id)) return false;
      links.add(_link(field, id) ?? id);
    }
    b
      ..writeln('::: {.refs}')
      ..writeln(links.join(', '))
      ..writeln(':::')
      ..writeln();
    return true;
  }

  /// A list whose every item is one form of table cells becomes a `records`
  /// div with one table: `Id` (with its anchor), `Title` when any item has a
  /// stored headline, one column per declared field any item populates
  /// (BP-11). All or nothing; returns whether it was written.
  bool _writeRecordTable(
    StringBuffer b,
    SomMetaNode node,
    List<String> items,
    String? pattern,
  ) {
    final element = node.elementNode;
    if (element == null || element.recursive) return false;
    final formSlot = _itemForm(element);
    if (formSlot == null) return false;
    final (form, rel) = formSlot;
    for (final itemPath in items) {
      if (!_isFormOnlyItem(
        form,
        itemPath,
        '$itemPath/$rel',
        allowHeadline: true,
      )) {
        return false;
      }
    }
    final declared = form.form?.fields ?? const <SomFormFieldMeta>[];
    final columns = [
      for (final f in declared)
        if (items.any((i) => document.formField('$i/$rel', f.name) != null)) f,
    ];
    final withTitle = items.any((i) => document.headline(i) != null);
    final header = [
      'Id',
      if (withTitle) 'Title',
      for (final f in columns) formLabel(f.name),
    ];
    // The div's fences stand apart from the table: a table touching other
    // lines is not one to a Markdown linter (MD058), and the closing fence
    // would read as a row of it.
    b
      ..writeln('::: {.records}')
      ..writeln()
      ..writeln(specMarkdownTableRow(header))
      ..writeln(specMarkdownTableRow(List.filled(header.length, '---')));
    for (var i = 0; i < items.length; i++) {
      final itemPath = items[i];
      final id = _itemId(node, itemPath, i + 1, pattern);
      // A summary naming its detail element by its own id links it from
      // the Id cell (SOM §11.5, §11.11).
      final listPath = itemPath.substring(0, itemPath.lastIndexOf('-'));
      final cells = [
        _nav?.summaryIdCell(itemPath, listPath, id) ??
            '<a id="${_nav?.anchorOf(itemPath) ?? id}"></a>$id',
        if (withTitle)
          (document.headline(itemPath) ?? '')
              .replaceAll('\n', '<br>')
              .replaceAll('|', r'\|'),
        for (final f in columns)
          switch (document.formField('$itemPath/$rel', f.name)) {
            null => '',
            final v => _linkedCellText(f, v),
          },
      ];
      b.writeln(specMarkdownTableRow(cells));
    }
    b
      ..writeln()
      ..writeln(':::')
      ..writeln();
    return true;
  }

  /// A section whose populated children are all single forms of table cells
  /// with default headlines (or lists of such single-form items) becomes one
  /// `| Section | TomSpecField | Value |` table after its own body; the children's
  /// headings are not written (DP-part-renditions-4). All or nothing; returns
  /// whether it was written.
  bool _writeSectionTable(StringBuffer b, SomMetaNode node, String path) {
    final rows = <String>[];
    var children = 0;
    void addRows(String sectionCell, SomMetaNode form, String formPath) {
      var first = true;
      for (final f in form.form?.fields ?? const <SomFormFieldMeta>[]) {
        final value = document.formField(formPath, f.name);
        if (value == null) continue;
        rows.add(
          specMarkdownTableRow([
            first ? sectionCell : '',
            formLabel(f.name),
            _linkedCellText(f, value),
          ]),
        );
        first = false;
      }
    }

    for (final (child, rel) in _effectiveChildren(node)) {
      final childPath = '$path/$rel';
      if (!document.hasValuesUnder(childPath)) continue;
      children++;
      final childId = _headingIdOf(child);
      switch (child.kind) {
        case SomMetaKind.form:
          if (!_isFormOnlyItem(
            child,
            childPath,
            childPath,
            allowHeadline: false,
          )) {
            return false;
          }
          addRows(
            '<a id="${_nav?.anchorOf(childPath) ?? childId}"></a>$childId',
            child,
            childPath,
          );
        case SomMetaKind.list:
          final element = child.elementNode;
          if (element == null || element.recursive) return false;
          if (document.headline(childPath) != null || _hasKeys(childPath)) {
            return false;
          }
          final formSlot = _itemForm(element);
          if (formSlot == null) return false;
          final (form, rel2) = formSlot;
          final items = document.listItems(childPath);
          final pattern = child.sectionIdPattern ?? element.sectionIdPattern;
          for (var i = 0; i < items.length; i++) {
            final itemPath = items[i];
            if (!_isFormOnlyItem(
              form,
              itemPath,
              '$itemPath/$rel2',
              allowHeadline: false,
            )) {
              return false;
            }
            final itemId = _itemId(child, itemPath, i + 1, pattern);
            addRows(
              '<a id="${_nav?.anchorOf(itemPath) ?? itemId}"></a>'
                  '$childId / $itemId',
              form,
              '$itemPath/$rel2',
            );
          }
        default:
          return false;
      }
    }
    if (children == 0 || rows.isEmpty) return false;
    b
      ..writeln('| Section | TomSpecField | Value |')
      ..writeln('| --- | --- | --- |');
    for (final row in rows) {
      b.writeln(row);
    }
    b.writeln();
    return true;
  }

  /// A section id as a reference holds it: upper-case segments joined by `-`.
  static final RegExp _idShape = RegExp(r'^[A-Z][A-Z0-9]*(-[A-Z0-9]+)*$');

  /// [value] as a table cell, every reference id of a `refersTo` field
  /// written as a link to its section (reading view, DI-14).
  String _linkedCellText(SomFormFieldMeta f, String value) {
    if (f.refersTo.isEmpty || f.code) return _cellText(f, value);
    value = wrappedParagraphJoined(value) ?? value;
    final ids = value.split(',').map((v) => v.trim()).toList();
    if (ids.isEmpty || !ids.every(_idShape.hasMatch)) {
      return _cellText(f, value);
    }
    final links = [for (final id in ids) _link(f, id)];
    if (links.contains(null)) return _cellText(f, value);
    return links.join(', ');
  }

  /// `[ID](<file>#<anchor>)` for a reference id of form field [f],
  /// `[ID](#<anchor>)` when the target lives in the document being rendered;
  /// null when no target of [f] names a section id (`<SECTIONID>.@sectionId`),
  /// which has no anchor. The anchor is the id, or the qualified anchor of
  /// the one heading whose anchor ends in it (an item below a list item, SOM
  /// §11.2); a link with no such heading is written as the id alone.
  String? _link(SomFormFieldMeta f, String id) {
    final classIds = [
      for (final t in f.refersTo)
        if (t.endsWith('.@sectionId')) t.substring(0, t.length - 11),
    ];
    if (classIds.isEmpty) return null;
    final current = _currentRoot;
    for (final classId in classIds) {
      final className = _classBySectionId(classId);
      if (className != null &&
          current != null &&
          _reachedBy(current).contains(className)) {
        return _referencePlaceholder(id);
      }
    }
    final target = _rootFor(_classBySectionId(classIds.first));
    if (target == null) return _referencePlaceholder(id);
    final anchor = _targetAnchor(target, id);
    if (anchor == null) return id;
    return '[$id](${_fileOfRoot(target)}#$anchor)';
  }

  /// The anchor of the heading [id] names in [root]'s rendition: [id] itself,
  /// else the one qualified anchor ending in `/<id>` (SOM §11.2); null when
  /// [linkTargets] list neither, or more than one ends in it. Without
  /// [linkTargets] the id is taken as it is.
  String? _targetAnchor(SpecRoot root, String id) {
    final targets = linkTargets;
    if (targets == null) return id;
    final anchors = targets[root.sectionId ?? root.type] ?? targets[root.type];
    return anchors == null ? null : _resolveAnchor(anchors, id);
  }

  String? _classBySectionId(String sectionId) {
    for (final c in model.classes.values) {
      if (c.sectionId == sectionId) return c.name;
    }
    return null;
  }

  final Map<String, Set<String>> _reach = {};

  /// The class names the meta tree of [root] reaches.
  Set<String> _reachedBy(SpecRoot root) => _reach.putIfAbsent(root.type, () {
    final names = <String>{};
    void walk(SomMetaNode n) {
      names.add(n.className);
      if (n.recursive) return;
      for (final c in n.children) {
        walk(c);
      }
      final e = n.elementNode;
      if (e != null) walk(e);
    }

    walk(_treeFor(root.type).root);
    return names;
  });

  /// The root a reference to [className] points into:
  /// the root other than the current one that reaches the class, the most
  /// specific (fewest classes) first, so a detailed document wins over a
  /// projection such as the Solution Blueprint. The CodeSpecs projection is
  /// no document anyone renders, so it is never a target.
  SpecRoot? _rootFor(String? className) {
    if (className == null) return null;
    final candidates = [
      for (final r in model.roots)
        if (r.type != _currentRoot?.type &&
            !(model.classNamed(r.type)?.isCodeSpecsProjection ?? false) &&
            _reachedBy(r).contains(className))
          r,
    ]..sort((a, b) => _reachedBy(a).length.compareTo(_reachedBy(b).length));
    if (candidates.isEmpty) return null;
    return candidates.first;
  }

  /// The rendition file of [root]: `<fileStem>.<root id>.tomspecs.md`, or
  /// the name [documentFiles] gives it.
  String _fileOfRoot(SpecRoot root) {
    final id = root.sectionId ?? root.type;
    final mapped = documentFiles[id] ?? documentFiles[root.type];
    if (mapped != null) return mapped;
    final stem = fileStem;
    final name = '${id.toLowerCase()}.tomspecs.md';
    return stem == null || stem.isEmpty ? name : '$stem.$name';
  }

  /// The form layout (SOM §11.4): the preamble, then the declared fields in
  /// model order — each run of consecutive cell values one `| TomSpecField | Value |`
  /// table, each paragraph value a `Field:` group at its place (table – text –
  /// table). Groups are one blank line apart. A value line that would read as
  /// a table header is escaped by [_prepareValue].
  void _writeFormTables(StringBuffer b, SomMetaNode node, String path) {
    final declared = node.form?.fields ?? const <SomFormFieldMeta>[];
    final groups = <List<String>>[];
    List<String>? table;
    for (final f in declared) {
      final value = document.formField(path, f.name);
      if (value == null) continue;
      final label = formLabel(f.name);
      if (_isCellValue(f, value)) {
        if (table == null) {
          table = ['| TomSpecField | Value |', '| --- | --- |'];
          groups.add(table);
        }
        table.add('| $label | ${_linkedCellText(f, value)} |');
        continue;
      }
      table = null;
      final lines = f.code && _isInlineCode(value)
          ? [_encodeCodeSpan(value)]
          : _prepareValue(
              f.url ? specUrlAutolink(value) : value,
              path,
            ).split('\n');
      groups.add([
        '$label: ${lines.first}',
        for (final line in lines.skip(1))
          _labelShaped.hasMatch(line) ? ' $line' : line,
      ]);
    }

    final preamble = document.content(path);
    if (preamble != null) {
      final prepared = _prepareValue(preamble, path);
      if (prepared.isNotEmpty) {
        for (final line in prepared.split('\n')) {
          b.writeln(_labelShaped.hasMatch(line) ? ' $line' : line);
        }
        if (groups.isNotEmpty) b.writeln();
      }
    }
    for (var i = 0; i < groups.length; i++) {
      if (i > 0) b.writeln();
      for (final line in groups[i]) {
        b.writeln(line);
      }
    }
    b.writeln();
  }

  /// Whether [value] of form field [f] is written as a table row (reading
  /// view, part *What the model says about reading*): not when the model flags
  /// the field `multiParagraph`, nor when the value holds a line break other
  /// than the soft breaks of one wrapped paragraph ([wrappedParagraphJoined];
  /// a `code` value keeps every line break), is a block of Markdown, holds a
  /// backslash directly before `|`, or holds `<!--`. There is no length limit.
  static bool _isCellValue(SomFormFieldMeta f, String value) {
    if (f.multiParagraph) return false;
    if (value.contains('\\|') || value.contains('<!--')) return false;
    if (value.contains('\n') &&
        (f.code || wrappedParagraphJoined(value) == null)) {
      return false;
    }
    return !_blockStart.hasMatch(value);
  }

  /// [value] on one line when it is one paragraph wrapped over several lines
  /// — no blank line, and no line that Markdown reads as a block or a block's
  /// start (a list item, a quote, a fence, a fenced div, a table row, a
  /// heading, a setext underline or a thematic break), that ends in a hard
  /// break (a trailing backslash or spaces) or that starts with a space: its
  /// soft line breaks, which Markdown reads as spaces, become spaces (SOM
  /// §11.4). Null for any other value, a one-line value among them.
  static String? wrappedParagraphJoined(String value) {
    if (!value.contains('\n')) return null;
    final lines = value.split('\n');
    for (final l in lines) {
      if (l.isEmpty ||
          l != l.trim() ||
          l.endsWith(r'\') ||
          _blockStart.hasMatch(l) ||
          _wrappedLineBlock.hasMatch(l)) {
        return null;
      }
    }
    return lines.join(' ');
  }

  /// A line that is a block of its own, or would make the line above one,
  /// beyond [_blockStart]: a table row, an ATX heading, a setext underline
  /// or a thematic break, an HTML block.
  static final RegExp _wrappedLineBlock = RegExp(
    r'^(?:\||#{1,6}(?:\s|$)|=+$|(?:[-*_]\s*){3,}$|<)',
  );

  /// A one-line value that Markdown reads as a block: a list item, a block
  /// quote (review comment and question blocks among them), a fence or a
  /// fenced div. A table needs two lines, so it is caught by the line break.
  static final RegExp _blockStart = RegExp(
    r'^\s*([-*+]\s|\d+[.)]\s|>|```|~~~|:::)',
  );

  /// The table cell for [value]: a `code: true` value as its inline code
  /// span, a `url: true` value that is one URL as its autolink, every `|`
  /// written `\|`.
  static String _cellText(SomFormFieldMeta f, String value) {
    value = wrappedParagraphJoined(value) ?? value;
    final text = f.code && _isInlineCode(value)
        ? _encodeCodeSpan(value)
        : f.url
        ? specUrlAutolink(value)
        : value;
    return text.replaceAll('|', r'\|');
  }

  /// A line that reads as the header of a form table or a section table
  /// (SOM §11.4, §11.5): `| TomSpecField | Value |` or
  /// `| Section | TomSpecField | Value |` at column 0, any case, with
  /// `DocSpecsField` as the field column's other name (the DocSpecs
  /// specification's *Form Tables*; the writer writes `TomSpecField`); group 1
  /// is `Section` for a section table. The header alone makes a table layout, so
  /// a value line of this shape is escaped with one leading space on emit
  /// ([_tableHeaderShaped]) and loses it on parse.
  static final RegExp layoutTableHeader = RegExp(
    r'^\|\s*(?:(Section)\s*\|\s*)?(?:TomSpecField|DocSpecsField)\s*\|\s*Value\s*\|?\s*$',
    caseSensitive: false,
  );

  /// A value line that would read as a [layoutTableHeader], with any run of
  /// escape spaces already in front of it (each emit pass adds one more).
  static final RegExp _tableHeaderShaped = RegExp(
    r'^ *\|\s*(?:Section\s*\|\s*)?(?:TomSpecField|DocSpecsField)\s*\|\s*Value\s*\|?\s*$',
    caseSensitive: false,
  );

  /// `## <!--[ID]--> Title` at [depth]. SOM §11.2 is normative — heading level
  /// = 1 + section depth, **uncapped**: deep models (the Solution Blueprint
  /// nests past markdown's native 6 levels) keep their structure; the parse
  /// grammar accepts `#{7,}` accordingly. Capping would silently flatten
  /// distinct nesting positions into siblings and break schema validation.
  ///
  /// When [codeSpec] is non-empty it is emitted as a `codeSpec="…"` key inside
  /// the same headline comment (codespecs_mapping.md §9.2): `## <!--[ID]
  /// codeSpec="A,B"--> Title`. When [units] is non-empty it follows as a
  /// second key, `units="…"`, after `codeSpec` (SOM §11.2).
  void _writeHeading(
    StringBuffer b,
    int depth,
    String id,
    String title, {
    required String path,
    String? codeSpec,
    String? units,
    bool sectionTable = false,
  }) {
    _headingPaths.add(path);
    // SOM §11.2: below a list item or a `@SameAs` copy the anchor is
    // qualified; SOM §11.11: the `linked` marker follows the heading.
    final nav = _nav;
    final anchor = nav?.anchorOf(path) ?? id;
    // SOM §11.12: a generated table opens its section, after the marker.
    void derived() {
      final gen = _gen;
      if (gen == null || !gen.isPlace(path)) return;
      final block = gen.blocks[path];
      if (block != null) {
        for (final line in block) {
          b.writeln(line);
        }
      } else {
        b.writeln(_kDerivedPlaceholder);
      }
      b.writeln();
    }

    void marker() {
      if (nav == null || !linkedMarkers) return;
      final entries = nav.entries(path, sectionTable: sectionTable);
      if (entries.isNotEmpty) {
        b
          ..writeln('[${entries.join('; ')}]{.linked}')
          ..writeln();
      } else if (nav.markable(path)) {
        b
          ..writeln(_kLinkedPlaceholder)
          ..writeln();
      }
    }

    final code = StringBuffer();
    if (codeSpec != null && codeSpec.isNotEmpty) {
      code.write(' codeSpec="$codeSpec"');
    }
    if (units != null && units.isNotEmpty) code.write(' units="$units"');
    // SOM §11.2: the heading change ids follow codeSpec and units.
    final changeIds = document.changes(path);
    if (changeIds != null) code.write(' changes="${changeIds.join(',')}"');
    // A heading is one line: a stored headline's line breaks travel as `<br>`.
    // Reading view (DI-3): the section id as an HTML anchor after the id
    // comment and its keys, so `#<ID>` links jump in every viewer.
    if (headingDivs && depth > 6) {
      // A styled-div heading (SOM §11.2, DocSpecs *Styled-div headings*): one
      // line, the title HTML-escaped, the indent growing with the depth.
      final escaped = title
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;')
          .replaceAll('\n', '<br>');
      b.writeln(
        '<div class="heading$depth" style="$headingDivStyleStart'
        '${headingDivIndent(depth)}em;font-weight:bold">'
        '<!--[$id]$code--> <a id="$anchor"></a> $escaped</div>',
      );
      b.writeln();
      marker();
      derived();
      return;
    }
    b.writeln(
      '${'#' * depth} <!--[$id]$code--> <a id="$anchor"></a> '
      '${title.replaceAll('\n', '<br>')}',
    );
    b.writeln();
    marker();
    derived();
  }

  /// The fixed start of a styled-div heading's style, up to its indent.
  static const String headingDivStyleStart = 'margin:1em 0 0.5em;padding-left:';

  /// A styled-div heading's indent at [depth]: `(depth − 6) × 0.75`, written
  /// without a trailing `.0` (`0.75`, `1.5`, `3`).
  static String headingDivIndent(int depth) {
    final quarter = (depth - 6) * 3; // in quarters of an em
    final whole = quarter ~/ 4;
    return switch (quarter % 4) {
      0 => '$whole',
      1 => '$whole.25',
      2 => '$whole.5',
      _ => '$whole.75',
    };
  }

  /// A styled-div heading line (DocSpecs *Styled-div headings*): group 1 the
  /// level, group 2 the inner text. A level below 7 is content.
  static final RegExp headingDivLine = RegExp(
    r'^<div class="heading([0-9]+)"[^>]*>(.*)</div>$',
  );

  /// [line] read as a styled-div heading: its level (7 or more) and its inner
  /// text with `&lt;`, `&gt;` and `&amp;` decoded, or null for any other line.
  static (int, String)? headingDiv(String line) {
    final m = headingDivLine.firstMatch(line);
    if (m == null) return null;
    final level = int.parse(m.group(1)!);
    if (level < 7) return null;
    return (
      level,
      m
          .group(2)!
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&amp;', '&'),
    );
  }

  /// Writes [value] as a section body followed by a blank line; no-op for
  /// null/blank values.
  void _writeBody(StringBuffer b, String? value, String path) {
    if (value == null) return;
    final prepared = _prepareValue(value, path);
    if (prepared.isEmpty) return;
    b.writeln(prepared);
    b.writeln();
  }

  /// Emit-side value normalisation (SOM §11.3):
  /// trim leading/trailing blank lines, escape heading-like lines and lines
  /// shaped like a layout table header (SOM §11.4) outside fences. Throws
  /// [ArgumentError] for an unterminated fence.
  String _prepareValue(String value, String path) {
    // An embedded member's YAML is the one fenced `yaml` block of its section
    // (SOM §11.3 rule 7), passed through verbatim.
    if (_isEmbedded(path)) value = embeddedYamlFence(value);
    final collapsed = value
        .replaceAll(RegExp(r'^\n+'), '')
        .replaceAll(RegExp(r'\n+$'), '');
    final fence = MarkdownFenceTracker();
    final out = <String>[];
    for (final line in collapsed.split('\n')) {
      if (fence.inFence) {
        out.add(line); // SOM §11.3: fences shield their lines.
      } else if (_escapable.hasMatch(line) || _escapableDiv(line)) {
        out.add('\\$line');
      } else if (_tableHeaderShaped.hasMatch(line)) {
        out.add(' $line'); // DI-2: a value line is never a layout table.
      } else {
        out.add(line);
      }
      fence.feed(line);
    }
    if (fence.inFence) {
      throw ArgumentError(
        'content at "$path" contains an unterminated '
        'fenced code block; it cannot be represented in the DocSpecs '
        'markdown format',
      );
    }
    return out.join('\n');
  }

  /// The effective DEFAULT title of [node]: the `@Headline` default
  /// when authored, else the name derivation. The stored headline (checked by
  /// callers first) always wins over this.
  static String _titleOf(SomMetaNode node) =>
      node.headline ?? titleCase(node.memberName ?? node.className);

  /// The effective default item-title stem of list [node]: the element
  /// class's `@Headline` default when authored, else the SOM §11.5 derivation
  /// (element class name with `Entry` dropped; member name for scalar lists).
  static String itemStemOf(SomMetaNode node) {
    final element = node.elementNode;
    return element != null
        ? (element.headline ?? itemTitleStem(element.className))
        : titleCase(node.memberName ?? node.segment);
  }

  // A line the emitter must escape: an optional run of backslashes followed by
  // `#` at column 0 (the escape itself must survive the round-trip).
  static final RegExp _escapable = RegExp(r'^\\*#');

  /// Whether [line] would read as a styled-div heading, after any run of
  /// backslashes (SOM §11.3): written `\<div …` as a `#` line is `\#`.
  static bool _escapableDiv(String line) {
    var k = 0;
    while (k < line.length && line.codeUnitAt(k) == 0x5C) {
      k++;
    }
    return headingDiv(line.substring(k).trimRight()) != null;
  }

  /// The line that marks where a stripped rendition's appendix begins
  /// (SOM §11.1): after a readable header, the parsers stop reading at it.
  static const String appendixMarker = '<!-- readable-appendix -->';

  /// Matches the readable header line of a stripped rendition (SOM §11.1).
  static final RegExp readableComment = RegExp(r'^<!--\s*readable:.*-->$');

  /// The lint scope a rendition declares after its header (SOM §11.1): MD024
  /// turned off for the file, since items of different sections may share a
  /// headline; every other rule holds, the values being canonical Markdown (SOM
  /// §11.3).
  static const String lintScopeComment = '<!-- markdownlint-disable MD024 -->';

  /// Matches a markdownlint configuration comment before the root heading
  /// (the lint scope, or one a reader added); the parsers skip it.
  static final RegExp lintComment = RegExp(r'^<!--\s*markdownlint-.*-->$');

  /// Whether a code field's [value] is written as an inline code span: it is
  /// non-empty and on one line. A multi-line value keeps the prose rendering —
  /// a code span cannot cross a line break without markdown joining the lines.
  static bool _isInlineCode(String value) =>
      value.isNotEmpty && !value.contains('\n');

  /// [value] as a CommonMark inline code span: delimited by one backtick more
  /// than the longest backtick run inside it, and padded with one space on
  /// each side when it begins or ends with a backtick or a space — the padding
  /// CommonMark strips again, so the span's content is exactly [value].
  static String _encodeCodeSpan(String value) {
    var longest = 0;
    for (final m in RegExp('`+').allMatches(value)) {
      if (m.group(0)!.length > longest) longest = m.group(0)!.length;
    }
    final fence = '`' * (longest + 1);
    final pad = RegExp(r'^[` ]|[` ]$').hasMatch(value) ? ' ' : '';
    return '$fence$pad$value$pad$fence';
  }

  // A line that would parse as a form-field label: `Word:` at column 0
  // (optionally already space-prefixed — each emit pass adds one more space).
  static final RegExp _labelShaped = RegExp(r'^ *[A-Za-z][A-Za-z0-9_]*:');

  // --- Import (SOM §11.7) ---------------------------------------------------

  /// Parses [text] into staged values + a rejection report, **without**
  /// mutating the document. [SpecDocument.applyMarkdownResult] applies the result as a full overwrite.
  SpecMarkdownResult parse(String text) {
    final p = _Parser(this);
    p.run(text.split('\n'));
    // An embedded member stores the inner text of its one fenced `yaml`
    // block; text that is not one such block is kept as written (SOM §11.3
    // rule 7), for the validators to report.
    for (final path in p.content.keys.toList()) {
      if (_isEmbedded(path)) {
        p.content[path] = embeddedTextOfRendition(p.content[path]!);
      } else if (specValueIsMarkdown(_reflection, path)) {
        // Every Markdown value is staged in its canonical form, a resolved
        // reference `[ID](#…/ID)` read back as `[ID]` (SOM §11.3, *Markdown
        // inside a value*).
        p.content[path] = specNormalizeValueMarkdown(p.content[path]!);
      }
    }
    for (final MapEntry(key: path, value: fields) in p.forms.entries) {
      for (final field in fields.keys.toList()) {
        if (specValueIsMarkdown(_reflection, path, field)) {
          fields[field] = specNormalizeValueMarkdown(fields[field]!);
        }
      }
    }
    return SpecMarkdownResult(
      content: p.content,
      forms: p.forms,
      lists: p.listsJson(),
      rejections: p.rejections,
      rootPrefixes: p.rootPrefixes,
      headlines: p.headlines,
      codeSpecs: p.codeSpecs,
      units: p.units,
      changes: p.changes,
      keptContent: p.keptContent,
      readableHeader: p.readableHeader,
    );
  }

  // Shared with _Parser.
  /// ATX heading matcher. Group 1 is the leading run of `#`, whose length is
  /// the nesting level that closes open frames and opens a new one; group 2 is
  /// the remainder, which must then yield an id via [headlineComment] or the
  /// heading is rejected as malformed. Public because the DocSpecs validator's
  /// generic parser has to split headings exactly as this codec does — two
  /// heading regexes that disagree would disagree about what a section *is*.
  static final RegExp headingLine = RegExp(r'^(#+)\s+(.*)$');

  /// Whether the value at [path] is an embedded member (SOM §11.3 rule 7).
  bool _isEmbedded(String path) => _embedded.putIfAbsent(
    path,
    () => specEmbeddedContentAt(model, path) != null,
  );

  final Map<String, bool> _embedded = {};

  /// The model's reflection, for [specValueIsMarkdown].
  late final SpecReflection _reflection = SpecReflection(model);

  /// The heading HTML comment: `<!--[ID]--> Title` with an optional key=value
  /// region between the id bracket and the closing `-->` (codespecs_mapping.md
  /// §9.2 `codeSpec`). Group 1 = the section id, group 2 = the raw key=value
  /// region (possibly empty), group 3 = the heading title. The middle group is
  /// `[^>]*` — safe because the region's only values are quoted code locations
  /// / identifiers, never a raw `>`.
  static final RegExp headlineComment = RegExp(
    r'^<!--\[([^\]]+)\]([^>]*)-->\s*(.*)$',
  );

  /// Extracts the `codeSpec="…"` value from a heading-comment key=value region
  /// (codespecs_mapping.md §9.2), mirroring the tom_doc_scanner key=value
  /// grammar. Returns the empty string when the region carries no `codeSpec`
  /// key.
  static String codeSpecOf(String region) {
    final m = _codeSpecPattern.firstMatch(region);
    if (m == null) return '';
    return (m.group(1) ?? m.group(2) ?? m.group(3) ?? '').trim();
  }

  static final RegExp _codeSpecPattern = RegExp(
    r'''codeSpec=(?:"([^"]*)"|'([^']*)'|([^,\s>]+))''',
  );

  /// Extracts the `units="…"` value from a heading-comment key=value region
  /// (SOM §11.2): the same quoting rules as [codeSpecOf] — double-quoted,
  /// single-quoted or bare. The key must start the region or follow
  /// whitespace, so a `units=` inside a quoted codeSpec value is not read as
  /// the key. Returns the empty string when the region carries no `units` key.
  static String unitsOf(String region) {
    final m = _unitsPattern.firstMatch(region);
    if (m == null) return '';
    return (m.group(1) ?? m.group(2) ?? m.group(3) ?? '').trim();
  }

  static final RegExp _unitsPattern = RegExp(
    r'''(?:^|\s)units=(?:"([^"]*)"|'([^']*)'|([^,\s>]+))''',
  );

  /// Extracts the `changes="…"` value — the heading change ids of a release
  /// (SOM §11.2) — from a heading-comment key=value region, with the quoting
  /// rules of [unitsOf]. Returns the empty string when the region carries no
  /// `changes` key. The value is returned as written; whether it is a list of
  /// change items is the validator's (`changesMalformed`).
  static String changesOf(String region) {
    final m = _changesPattern.firstMatch(region);
    if (m == null) return '';
    return (m.group(1) ?? m.group(2) ?? m.group(3) ?? '').trim();
  }

  static final RegExp _changesPattern = RegExp(
    r'''(?:^|\s)changes=(?:"([^"]*)"|'([^']*)'|([^,\s>]+))''',
  );

  /// Matches the SOM §11.1 declaration line `<!-- docspec: <id>/<version> -->`.
  /// The parser skips it while no root heading is open, so to this codec it is
  /// informational only: the declared schema id and version are not checked
  /// here (the DocSpecs validator owns that), and a document without the line
  /// still parses.
  static final RegExp docspecComment = RegExp(r'^<!--\s*docspec:.*-->\s*$');
}

/// Fence state machine (CommonMark-ish): a line whose first non-space run (up
/// to 3 spaces indent) is 3+ backticks or tildes opens a fence; a matching
/// same-character run at least as long closes it.
///
/// Public so other markdown-processing modules (the DocSpecs validator's
/// generic parser) share exactly the same fence semantics as this codec.
class MarkdownFenceTracker {
  String? _char;
  int _len = 0;

  /// Whether the lines fed so far have left an opened fence unclosed. Heading
  /// detection is suppressed while this is true, so a `#` line inside a fenced
  /// example is never mistaken for a section (SOM §11.3). Callers read this
  /// *before* passing the line to [feed], which means a fence's own opening and
  /// closing markers are themselves handled as ordinary content lines.
  bool get inFence => _char != null;

  static final RegExp _open = RegExp(r'^ {0,3}(`{3,}|~{3,})');

  /// Advances the state machine by one **raw** source line — pass it
  /// un-trimmed, because the up-to-3-space indent allowance is part of the
  /// match. Lines that are not fence markers are ignored. A closing run must
  /// use the same character as the opener, be at least as long, and be the
  /// entire trimmed line, so an info string or a longer run of the other fence
  /// character cannot close the block.
  void feed(String line) {
    final m = _open.firstMatch(line);
    if (m == null) return;
    final run = m.group(1)!;
    if (_char == null) {
      _char = run[0];
      _len = run.length;
    } else if (run[0] == _char &&
        run.length >= _len &&
        line.trim() == run[0] * line.trim().length) {
      _char = null;
      _len = 0;
    }
  }
}

/// One open section during the parse: its heading level, resolved node (null
/// for an unresolvable/ignored section), path, and accumulated body lines.
class _Frame {
  _Frame({
    required this.level,
    required this.node,
    required this.path,
    required this.line,
    this.ignored = false,
  });

  final int level;
  final SomMetaNode? node;
  final String path;
  final int line;
  final bool ignored;
  final List<String> body = [];

  /// The scope this heading's descendants' anchors are qualified with, and
  /// the id of the nearest heading at or above it that is no list container
  /// (SOM §11.2, [_qualifyAnchor]).
  List<String>? anchorScope;
  String? anchorSection;

  /// Whether its body opened with a generated block (SOM §11.12): the
  /// heading stands for the block, so an empty value is no rejection.
  bool generated = false;

  /// Rejected blocks to keep in this frame's text (RN-11): the body index
  /// they stand before, the block, and the end of the body lines it replaces
  /// (the index itself when it replaces none).
  final List<(int, _KeptBlock, int)> kept = [];

  /// For an ignored frame: the blocks of its ignored children, kept after its
  /// own block wherever that lands.
  final List<_KeptBlock> deferred = [];
}

/// A rejected block an import that accepts rejections keeps for review
/// (SOM §11.7, DocSpecs RN-11): the source lines it held and what its
/// `rejected` div records for a resolution.
class _KeptBlock {
  _KeptBlock(this.rejection, this.lines, {this.field, this.section, this.kept});

  final SpecMarkdownRejection rejection;

  /// The source lines of the block, as written.
  List<String> lines;

  /// The field given twice, or the declared field a near-miss label names.
  final String? field;

  /// The child section a near-miss section-table cell names.
  final String? section;

  /// For a field given twice: the path of the form holding the kept value.
  final String? kept;

  static final RegExp _divOpen = RegExp(
    r'^ {0,3}:{3,}[ \t]*(?:\{.*\}|[A-Za-z][A-Za-z0-9_-]*)[ \t]*$',
  );
  static final RegExp _divClose = RegExp(r'^ {0,3}:{3,}[ \t]*$');
  static final RegExp _colons = RegExp(r'^ {0,3}(:{3,})');

  /// The block as a `rejected` div: `reason`, `line`, then `field` /
  /// `section` / `kept` where they apply, then `label` (the report's message,
  /// its double quotes written as single ones). A fence the block does not
  /// close, or closes without opening, would pair with the div's own fences,
  /// so it is written escaped (`\:::`, RN-9); the div's fences are longer than
  /// any fence inside it, for the eye (RN-7).
  List<String> div() {
    final inner = List<String>.of(lines);
    while (inner.isNotEmpty && inner.first.trim().isEmpty) {
      inner.removeAt(0);
    }
    while (inner.isNotEmpty && inner.last.trim().isEmpty) {
      inner.removeLast();
    }
    final fence = MarkdownFenceTracker();
    final open = <int>[];
    final unpaired = <int>{};
    for (var k = 0; k < inner.length; k++) {
      final line = inner[k];
      if (!fence.inFence) {
        if (_divClose.hasMatch(line)) {
          if (open.isEmpty) {
            unpaired.add(k);
          } else {
            open.removeLast();
          }
        } else if (_divOpen.hasMatch(line)) {
          open.add(k);
        }
      }
      fence.feed(line);
    }
    unpaired.addAll(open);
    var longest = 0;
    for (var k = 0; k < inner.length; k++) {
      if (unpaired.contains(k)) {
        inner[k] = inner[k].replaceFirstMapped(
          RegExp(r'^( {0,3}):'),
          (m) => '${m.group(1)}\\:',
        );
        continue;
      }
      final run = _colons.firstMatch(inner[k])?.group(1)?.length ?? 0;
      if (run > longest) longest = run;
    }
    final colons = ':' * (longest >= 3 ? longest + 1 : 3);
    String q(String s) => s.replaceAll('"', "'");
    final attributes = [
      'reason="${rejection.reason.name}"',
      'line="${rejection.line}"',
      if (field != null) 'field="${q(field!)}"',
      if (section != null) 'section="${q(section!)}"',
      if (kept != null) 'kept="${q(kept!)}"',
      'label="${q(rejection.message)}"',
    ].join(' ');
    return ['$colons {.rejected $attributes}', ...inner, colons];
  }
}

/// Where the rejected blocks of one frame's body go (RN-11): each content
/// line list of the frame and the divs written into it, by position.
class _Keeper {
  _Keeper(_Frame frame)
    : _marks = [for (var s = 0; s < frame.kept.length; s++) (frame.kept[s], s)]
        ..sort(
          (a, b) => a.$1.$1 != b.$1.$1
              ? a.$1.$1.compareTo(b.$1.$1)
              : a.$2.compareTo(b.$2),
        );

  final List<((int, _KeptBlock, int), int)> _marks;
  var _next = 0;
  final _inserts = Map<List<String>, List<(int, List<String>)>>.identity();

  /// Writes [b] into [into] at its current end.
  void keep(List<String> into, _KeptBlock b) =>
      _inserts.putIfAbsent(into, () => []).add((into.length, b.div()));

  /// Writes the frame's blocks standing before body index [upTo] (all of
  /// them for a large [upTo]) into [into].
  void drain(int upTo, List<String> into) {
    while (_next < _marks.length && _marks[_next].$1.$1 <= upTo) {
      keep(into, _marks[_next].$1.$2);
      _next++;
    }
  }

  /// The value of [parts] with the kept divs written in, joined as the parts
  /// are; null when no part holds one.
  String? keptValue(List<List<String>> parts) {
    if (!parts.any(_inserts.containsKey)) return null;
    return [
      for (final p in parts)
        _Parser._restoreValue(
          _inserts[p] == null ? p : _Parser._merge(p, _inserts[p]!),
        ),
    ].where((v) => v.isNotEmpty).join('\n\n');
  }
}

/// Per-list bookkeeping while parsing: ordered item paths, stored ids, and the
/// highest item number handed out (drives both fresh numbers for stored-id
/// items and the resulting `seq`).
class _ListState {
  final List<String> items = [];
  final Map<String, String> ids = {};
  int maxN = 0;
}

class _Parser {
  _Parser(this.codec);

  final SpecDocumentMarkdown codec;

  final content = <String, String>{};
  final forms = <String, Map<String, String>>{};
  final lists = <String, _ListState>{};
  final headlines = <String, String>{};
  final codeSpecs = <String, String>{};
  final units = <String, String>{};
  final changes = <String, String>{};
  final rejections = <SpecMarkdownRejection>[];
  final rootPrefixes = <String>{};
  final keptContent = <String, String>{};

  /// The readable header line read before the root heading, or null.
  String? readableHeader;

  /// The source lines, for the text of a rejected block.
  List<String> _lines = const [];

  /// Blocks reported by [_reject] and not yet placed.
  final List<_KeptBlock> _pending = [];

  /// Text before the root heading, kept at the start of the root's text.
  final List<_KeptBlock> _orphans = [];

  /// Reports [r] and holds its block for an import that keeps rejected
  /// blocks (RN-11): [lines] are the source lines it held, its own line by
  /// default.
  _KeptBlock _reject(
    SpecMarkdownRejection r, {
    List<String>? lines,
    String? field,
    String? section,
    String? kept,
  }) {
    rejections.add(r);
    final b = _KeptBlock(
      r,
      lines ?? [_lines[r.line - 1]],
      field: field,
      section: section,
      kept: kept,
    );
    _pending.add(b);
    return b;
  }

  /// The held blocks in source order, the hold emptied.
  List<_KeptBlock> _takePending() {
    final out = [for (var s = 0; s < _pending.length; s++) (_pending[s], s)]
      ..sort(
        (a, b) => a.$1.rejection.line != b.$1.rejection.line
            ? a.$1.rejection.line.compareTo(b.$1.rejection.line)
            : a.$2.compareTo(b.$2),
      );
    _pending.clear();
    return [for (final (b, _) in out) b];
  }

  /// Places the held blocks before [frame]'s body index [at]; with
  /// [replaceEnd] they take the place of the body lines up to it.
  void _markPending(_Frame frame, int at, {int? replaceEnd}) {
    for (final b in _takePending()) {
      frame.kept.add((at, b, replaceEnd ?? at));
    }
  }

  /// The declared name one edit (or only case and separators) away from
  /// [label], when exactly one is: what a *Rename to* choice offers (RN-11).
  static String? _nearMiss(String label, Iterable<String> names) {
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
    final hits = <String>{
      for (final n in names)
        if (n != label &&
            (norm(n) == norm(label) ||
                _oneEdit(n.toLowerCase(), label.toLowerCase())))
          n,
    };
    return hits.length == 1 ? hits.single : null;
  }

  /// Whether [a] becomes [b] by at most one insertion, deletion or
  /// substitution.
  static bool _oneEdit(String a, String b) {
    if ((a.length - b.length).abs() > 1) return false;
    var i = 0;
    var j = 0;
    var edits = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        i++;
        j++;
        continue;
      }
      if (++edits > 1) return false;
      if (a.length > b.length) {
        i++;
      } else if (b.length > a.length) {
        j++;
      } else {
        i++;
        j++;
      }
    }
    return edits + (a.length - i) + (b.length - j) <= 1;
  }

  /// [part] with the divs of [ins] (position → div lines) written in at
  /// their positions, a blank line between a div and the text around it; the
  /// lines at [replaced] positions are left out (a div took their place).
  static List<String> _merge(
    List<String> part,
    List<(int, List<String>)> ins, [
    Set<int> replaced = const {},
  ]) {
    final out = <String>[];
    var blankDue = false;
    for (var k = 0; k <= part.length; k++) {
      for (final (at, div) in ins) {
        if (at != k) continue;
        if (out.isNotEmpty && out.last.trim().isNotEmpty) out.add('');
        out.addAll(div);
        blankDue = true;
      }
      if (k == part.length || replaced.contains(k)) continue;
      final line = part[k];
      if (blankDue && line.trim().isNotEmpty) out.add('');
      blankDue = false;
      out.add(line);
    }
    return out;
  }

  /// Whether a frame of [node] passes its rejected blocks to its parent: a
  /// list container, which holds no text, and a scalar or enum value, whose
  /// text is a typed value (RN-11).
  static bool _keptInParent(SomMetaNode? node) =>
      node != null &&
      (node.kind == SomMetaKind.list ||
          node.kind == SomMetaKind.scalar ||
          node.kind == SomMetaKind.enumValue);

  /// An ignored frame's heading and body, with its ignored children's
  /// blocks after it, go to the text of the nearest section above it that
  /// was read, after that section's own text (RN-11); with none above (an
  /// unknown root) nothing holds them and only the report remains.
  void _keepIgnored(_Frame frame) {
    final own = rejections.where((r) => r.line == frame.line).lastOrNull;
    final blocks = [
      if (own != null) _KeptBlock(own, [_lines[frame.line - 1], ...frame.body]),
      ...frame.deferred,
    ];
    if (_stack.isEmpty || blocks.isEmpty) return;
    final parent = _stack.last;
    if (parent.ignored) {
      parent.deferred.addAll(blocks);
      return;
    }
    for (final b in blocks) {
      parent.kept.add((parent.body.length, b, parent.body.length));
    }
  }

  final List<_Frame> _stack = [];
  final _fence = MarkdownFenceTracker();

  void run(List<String> lines) {
    _lines = lines;
    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i];
      final lineNo = i + 1;
      final trimmed = raw.trimRight();

      if (!_fence.inFence) {
        if (_stack.isEmpty &&
            SpecDocumentMarkdown.docspecComment.hasMatch(trimmed)) {
          continue; // SOM §11.1 header — informational.
        }
        if (_stack.isEmpty &&
            readableHeader == null &&
            SpecDocumentMarkdown.readableComment.hasMatch(trimmed)) {
          readableHeader = trimmed; // SOM §11.1 readable header — skipped.
          continue;
        }
        if (_stack.isEmpty &&
            SpecDocumentMarkdown.lintComment.hasMatch(trimmed)) {
          continue; // SOM §11.1 lint scope — skipped.
        }
        if (readableHeader != null &&
            trimmed == SpecDocumentMarkdown.appendixMarker) {
          break; // A stripped rendition's appendix is not the document.
        }
        final h = SpecDocumentMarkdown.headingLine.firstMatch(trimmed);
        if (h != null) {
          _closeTo(h.group(1)!.length);
          _openHeading(h.group(1)!.length, h.group(2)!, lineNo);
          continue;
        }
        final div = SpecDocumentMarkdown.headingDiv(trimmed);
        if (div != null) {
          _closeTo(div.$1);
          _openHeading(div.$1, div.$2, lineNo);
          continue;
        }
      }
      if (_stack.isNotEmpty) {
        _stack.last.body.add(raw);
      } else if (trimmed.isNotEmpty) {
        final r = SpecMarkdownRejection(
          line: lineNo,
          reason: SpecMarkdownRejectReason.orphanContent,
          message: 'text before the document root heading',
        );
        rejections.add(r);
        _orphans.add(_KeptBlock(r, [raw]));
      }
      _fence.feed(raw);
    }
    _closeTo(1);
    if (_stack.isNotEmpty) _finalize(_stack.removeLast());
  }

  /// Pops (and finalizes) every frame at [level] or deeper.
  void _closeTo(int level) {
    while (_stack.isNotEmpty && _stack.last.level >= level) {
      _finalize(_stack.removeLast());
    }
  }

  void _openHeading(int level, String rest, int lineNo) {
    final m = SpecDocumentMarkdown.headlineComment.firstMatch(rest.trim());
    if (m == null) {
      rejections.add(
        SpecMarkdownRejection(
          line: lineNo,
          reason: SpecMarkdownRejectReason.malformedHeading,
          anchor: rest.trim(),
          message: 'heading carries no <!--[SECTION-ID]--> headline comment',
        ),
      );
      _stack.add(
        _Frame(level: level, node: null, path: '', line: lineNo, ignored: true),
      );
      return;
    }
    final id = m.group(1)!;
    final codeSpec = SpecDocumentMarkdown.codeSpecOf(m.group(2)!);
    final unitIds = SpecDocumentMarkdown.unitsOf(m.group(2)!);
    final changeIds = SpecDocumentMarkdown.changesOf(m.group(2)!);
    // Reading view (DI-3): an anchor equal to the section id after the id
    // comment, or to its qualified form (SOM §11.2), is the renderer's, not
    // part of the title.
    final rawTitle = m.group(3)!.trim();
    String titleWith(String anchor) => rawTitle
        .replaceFirst(
          RegExp(
            '^<a id="(?:${RegExp.escape(id)}|${RegExp.escape(anchor)})"></a>'
            '\\s*',
          ),
          '',
        )
        .replaceAll('<br>', '\n');
    final title = titleWith(id);

    if (_stack.isEmpty) {
      _openRoot(level, id, title, codeSpec, unitIds, lineNo, changeIds);
      return;
    }

    final parent = _stack.last;
    if (parent.ignored) {
      rejections.add(
        SpecMarkdownRejection(
          line: lineNo,
          reason: SpecMarkdownRejectReason.unknownSection,
          anchor: id,
          message: 'section nested under an unresolvable parent',
        ),
      );
      _stack.add(
        _Frame(level: level, node: null, path: '', line: lineNo, ignored: true),
      );
      return;
    }
    final pNode = parent.node;
    if (pNode == null || _isValueLeaf(pNode.kind)) {
      rejections.add(
        SpecMarkdownRejection(
          line: lineNo,
          reason: SpecMarkdownRejectReason.kindMismatch,
          anchor: id,
          message: 'child heading under a value-leaf or form section',
        ),
      );
      _stack.add(
        _Frame(level: level, node: null, path: '', line: lineNo, ignored: true),
      );
      return;
    }

    // 1. Under a `-LST` container frame (SOM §11.2), every child heading is one
    //    of that list's items — resolved positionally, not by the schema tree.
    if (pNode.kind == SomMetaKind.list) {
      final (anchor, scope) = _qualifyAnchor(
        parent.anchorScope,
        parent.anchorSection,
        id,
        item: true,
      );
      _openItemHeading(
        level,
        parent,
        pNode,
        id,
        titleWith(anchor),
        codeSpec,
        unitIds,
        lineNo,
        changeIds: changeIds,
      );
      _stack.last
        ..anchorScope = scope
        ..anchorSection = id;
      return;
    }

    // 2. A regular (non-list) or list-**container** *effective* child —
    //    section-bearing children hoisted through transparent sections — whose
    //    heading id matches. A list heads its `-LST` container here; its items
    //    are resolved above once the container frame is open. Transparent value
    //    members never head, so they never match; the bound path runs through
    //    the transparent segments.
    final effective = codec._effectiveChildren(pNode);
    for (final (c, rel) in effective) {
      if (codec._headingIdOf(c) == id) {
        final path = '${parent.path}/$rel';
        final container = c.kind == SomMetaKind.list;
        final (anchor, scope) = _qualifyAnchor(
          parent.anchorScope,
          parent.anchorSection,
          id,
          container: container,
          copy: !container && codec._isCopyNode(c),
        );
        final title = titleWith(anchor);
        // Stage the heading text as a stored headline only when it
        // differs from the effective default title (byte-stability).
        if (title.isNotEmpty && title != SpecDocumentMarkdown._titleOf(c)) {
          headlines[path] = title;
        }
        // codespecs_mapping.md §9.2: stage the codeSpec mapping whenever
        // present (no default).
        if (codeSpec.isNotEmpty) codeSpecs[path] = codeSpec;
        // SOM §11.2: `units` is staged exactly like codeSpec.
        if (unitIds.isNotEmpty) units[path] = unitIds;
        // SOM §11.2: `changes` is staged exactly like units.
        if (changeIds.isNotEmpty) changes[path] = changeIds;
        _stack.add(
          _Frame(level: level, node: c, path: path, line: lineNo)
            ..anchorScope = scope
            ..anchorSection = container ? parent.anchorSection : id,
        );
        return;
      }
    }

    rejections.add(
      SpecMarkdownRejection(
        line: lineNo,
        reason: SpecMarkdownRejectReason.unknownSection,
        anchor: id,
        message:
            'section id does not resolve against the schema tree at this '
            'position (under "${parent.path}")',
      ),
    );
    _stack.add(
      _Frame(level: level, node: null, path: '', line: lineNo, ignored: true),
    );
  }

  /// Opens a list-item frame under a `-LST` container frame (SOM §11.2). The
  /// heading [id] is matched positionally against the container's list:
  /// the `<member>-<n>` fallback id (positional, nothing stored), the
  /// `@SectionIdPattern` resolved with a number (`GOAL-ITEM-3`, parses back as
  /// item `<n>` carrying that id), a pattern-shaped stored id, or — for any
  /// other id — an anonymous next item carrying the stored id.
  void _openItemHeading(
    int level,
    _Frame container,
    SomMetaNode listNode,
    String id,
    String title,
    String codeSpec,
    String unitIds,
    int lineNo, {
    String changeIds = '',
  }) {
    final (n, storedId) = _itemIdentity(listNode, id);
    _openItem(
      level,
      container.path,
      listNode,
      n,
      storedId,
      title,
      codeSpec,
      unitIds,
      lineNo,
      changeIds: changeIds,
    );
  }

  /// How an item [id] of [listNode] is read, as a heading's, a records row's
  /// or a section-table row's: the item number it names (or null for the next
  /// free one) and the id it stores (or null). The `<member>-<n>` fallback id
  /// is positional and stores nothing; any other id — the
  /// `@SectionIdPattern` resolved with a number included — is stored, on the
  /// next item (stored ids round-trip through md as well as yaml; the
  /// path is only the item's position, SOM §11.6).
  (int?, String?) _itemIdentity(SomMetaNode listNode, String id) {
    final anon = RegExp(
      '^${RegExp.escape(listNode.memberName ?? listNode.segment)}'
      '-([0-9]+)\$',
    ).firstMatch(id);
    if (anon != null) return (int.parse(anon.group(1)!), null);
    return (null, id);
  }

  void _openRoot(
    int level,
    String id,
    String title,
    String codeSpec,
    String unitIds,
    int lineNo,
    String changeIds,
  ) {
    for (final root in codec.model.roots) {
      final seg = root.sectionId ?? root.type;
      if (seg == id) {
        final tree = codec._treeFor(root.type);
        rootPrefixes.add(seg);
        // Stage a renamed root heading as a stored headline —
        // "renamed" relative to the effective default (the `@Headline`
        // default, else the `@Document` title).
        if (title.isNotEmpty && title != (tree.root.headline ?? root.title)) {
          headlines[seg] = title;
        }
        // codespecs_mapping.md §9.2: stage the root codeSpec mapping whenever
        // present.
        if (codeSpec.isNotEmpty) codeSpecs[seg] = codeSpec;
        // SOM §11.2: `units` is staged exactly like codeSpec.
        if (unitIds.isNotEmpty) units[seg] = unitIds;
        // SOM §11.2: `changes` is staged exactly like units.
        if (changeIds.isNotEmpty) changes[seg] = changeIds;
        final frame = _Frame(
          level: level,
          node: tree.root,
          path: seg,
          line: lineNo,
        )..anchorSection = seg;
        // Text before the root heading is kept at the start of its text.
        for (final b in _orphans) {
          frame.kept.add((0, b, 0));
        }
        _orphans.clear();
        _stack.add(frame);
        return;
      }
    }
    rejections.add(
      SpecMarkdownRejection(
        line: lineNo,
        reason: SpecMarkdownRejectReason.unknownSection,
        anchor: id,
        message:
            'no document root with this section id '
            '(known: ${codec.model.roots.map((r) => r.sectionId ?? r.type).join(', ')})',
      ),
    );
    _stack.add(
      _Frame(level: level, node: null, path: '', line: lineNo, ignored: true),
    );
  }

  /// Opens a list-item frame. [n] is the anonymous heading number (also the
  /// path number); a stored-id item gets the next free number instead, the
  /// number its id may hold included. The
  /// heading [title] is staged as a stored headline when it differs from the
  /// default item title `<stem> <number>`.
  String _openItem(
    int level,
    String listPath,
    SomMetaNode listNode,
    int? n,
    String? storedId,
    String title,
    String codeSpec,
    String unitIds,
    int lineNo, {
    bool push = true,
    String changeIds = '',
  }) {
    final state = lists.putIfAbsent(listPath, _ListState.new);
    // An item carrying a stored id is the next item, whatever number its id
    // holds ([_itemIdentity]): the path is its position, as the writer's
    // default title (`<stem> <position>`) and the YAML reader take it.
    final number = n ?? state.maxN + 1;
    if (number > state.maxN) state.maxN = number;
    final itemPath = '$listPath-$number';
    state.items.add(itemPath);
    if (storedId != null) state.ids[itemPath] = storedId;
    final element = listNode.elementNode;
    final stem = SpecDocumentMarkdown.itemStemOf(listNode);
    if (title.isNotEmpty && title != '$stem $number') {
      headlines[itemPath] = title;
    }
    // codespecs_mapping.md §9.2: stage the item codeSpec mapping whenever
    // present.
    if (codeSpec.isNotEmpty) codeSpecs[itemPath] = codeSpec;
    // SOM §11.2: `units` is staged exactly like codeSpec.
    if (unitIds.isNotEmpty) units[itemPath] = unitIds;
    // SOM §11.2: `changes` is staged exactly like units.
    if (changeIds.isNotEmpty) changes[itemPath] = changeIds;
    if (push) {
      _stack.add(
        _Frame(level: level, node: element, path: itemPath, line: lineNo),
      );
    }
    return itemPath;
  }

  /// The navigation of each root parsed, for its markable places.
  final Map<String, _Navigation> _navs = {};

  /// Removes the `linked` marker (SOM §11.11): the first paragraph of the
  /// body of a markable heading when it is one `linked` span. Its lines are
  /// blanked, not removed, so the body indices kept blocks refer to hold.
  void _stripLinkedMarker(_Frame frame) {
    final seg = frame.path.split('/').first;
    final root = codec.model.roots
        .where((r) => (r.sectionId ?? r.type) == seg)
        .firstOrNull;
    if (root == null) return;
    final nav = _navs.putIfAbsent(root.type, () => _Navigation(codec, root));
    if (!nav.markable(frame.path)) return;
    final body = frame.body;
    var k = 0;
    while (k < body.length && body[k].trim().isEmpty) {
      k++;
    }
    var end = k;
    while (end < body.length && body[end].trim().isNotEmpty) {
      end++;
    }
    if (end == k || !_isLinkedParagraph(body.sublist(k, end).join('\n'))) {
      return;
    }
    for (var i = k; i < end; i++) {
      body[i] = '';
    }
  }

  /// Removes a generated part (SOM §11.12): the first block of a generated
  /// place's body, after its marker, when it is a `derived` block. Its lines
  /// are blanked, as the marker's are.
  void _stripGenerated(_Frame frame) {
    final seg = frame.path.split('/').first;
    final root = codec.model.roots
        .where((r) => (r.sectionId ?? r.type) == seg)
        .firstOrNull;
    if (root == null) return;
    final nav = _navs.putIfAbsent(root.type, () => _Navigation(codec, root));
    if (!_Generated(nav).isPlace(frame.path)) return;
    final body = frame.body;
    var k = 0;
    while (k < body.length && body[k].trim().isEmpty) {
      k++;
    }
    if (k >= body.length || !_opensDerived(body[k])) return;
    final fence = RegExp(r'^ {0,3}(:{3,})').firstMatch(body[k])!.group(1)!;
    var end = k + 1;
    while (end < body.length &&
        !RegExp('^ {0,3}:{${fence.length},}[ \t]*\$').hasMatch(body[end])) {
      end++;
    }
    if (end >= body.length) return; // unclosed: the value's, reported there
    for (var i = k; i <= end; i++) {
      body[i] = '';
    }
    frame.generated = true;
  }

  static bool _isValueLeaf(SomMetaKind kind) =>
      kind == SomMetaKind.content ||
      kind == SomMetaKind.scalar ||
      kind == SomMetaKind.enumValue;

  // --- Body finalisation ----------------------------------------------------

  void _finalize(_Frame frame) {
    if (frame.ignored) {
      _keepIgnored(frame);
      return;
    }
    final node = frame.node;
    // A scalar list item's frame has no node; it is markable all the same.
    _stripLinkedMarker(frame);
    _stripGenerated(frame);
    if (node != null && node.kind == SomMetaKind.form) {
      _finalizeForm(frame, node, frame.path);
      return;
    }
    if (node != null && node.kind == SomMetaKind.list) {
      _finalizeListBody(frame, node);
    } else if (node != null &&
        (node.kind == SomMetaKind.section ||
            node.kind == SomMetaKind.complex)) {
      _extractSectionTables(frame, node);
    }
    final slots = node == null
        ? const <(SomMetaNode, String)>[]
        : codec._bodySlots(node);
    if (slots.isEmpty) {
      final value = _restoreValue(frame.body);
      if (frame.kept.isNotEmpty) {
        final replaced = {
          for (final (at, _, end) in frame.kept)
            for (var k = at; k < end; k++) k,
        };
        final parent = _stack.lastOrNull;
        if (_keptInParent(node) && parent != null) {
          // A list container (no text of its own, SOM §11.5) or a typed value
          // has no place for a block: its parent takes them, after its own
          // text (RN-11); the lines they replace leave this frame's text.
          final own = _restoreValue(_merge(frame.body, const [], replaced));
          if (own != value) keptContent[frame.path] = own;
          for (final (_, b, _) in frame.kept) {
            parent.kept.add((parent.body.length, b, parent.body.length));
          }
        } else {
          final kept = _restoreValue(
            _merge(frame.body, [
              for (final (at, b, _) in frame.kept) (at, b.div()),
            ], replaced),
          );
          if (kept.isNotEmpty) keptContent[frame.path] = kept;
        }
      }
      if (value.isNotEmpty) {
        content[frame.path] = value;
      } else if (node != null && _isValueLeaf(node.kind) && !frame.generated) {
        rejections.add(
          SpecMarkdownRejection(
            line: frame.line,
            reason: SpecMarkdownRejectReason.missingValue,
            anchor: frame.path,
            message: 'no value text under this section heading',
          ),
        );
      }
      return;
    }
    _finalizeBodySlots(frame, slots);
  }

  // --- Layout tables (SOM §11.4, §11.5) -------------------------------------

  /// The 1-based source line of [frame]'s body line [i].
  static int _bodyLine(_Frame frame, int i) => frame.line + 1 + i;

  /// A line that starts a table row: `|` after up to three spaces.
  static final RegExp _tableLine = RegExp(r'^ {0,3}\|');

  /// The cells of a table row: split on every `|` not preceded by a
  /// backslash, the outer pipes dropped, each cell trimmed; `\|` stays in the
  /// cell (unescaped by [_cellValue]).
  static List<String> _rowCells(String line) {
    var t = line.trim();
    if (t.startsWith('|')) t = t.substring(1);
    if (t.endsWith('|') && !t.endsWith(r'\|')) {
      t = t.substring(0, t.length - 1);
    }
    final cells = <String>[];
    final b = StringBuffer();
    for (var i = 0; i < t.length; i++) {
      final c = t[i];
      if (c == r'\' && i + 1 < t.length && t[i + 1] == '|') {
        b.write(r'\|');
        i++;
      } else if (c == '|') {
        cells.add(b.toString().trim());
        b.clear();
      } else {
        b.write(c);
      }
    }
    cells.add(b.toString().trim());
    return cells;
  }

  static final RegExp _delimiterCell = RegExp(r'^:?-+:?$');

  /// Reads the table whose header is [lines] line [start]: the header cells,
  /// the body rows with their line indexes, and the index after the table. A
  /// missing or mismatched delimiter row is a `malformedBlock` at the header
  /// and the table yields no rows; a row of another cell count is a
  /// `malformedBlock` at that row and is left out.
  ({List<String> header, List<(int, List<String>)> rows, int end})? _readTable(
    List<String> lines,
    int start,
    int Function(int) lineOf,
    String anchor,
  ) {
    var end = start + 1;
    while (end < lines.length && _tableLine.hasMatch(lines[end])) {
      end++;
    }
    final header = _rowCells(lines[start]);
    final delimiter = start + 1 < end ? _rowCells(lines[start + 1]) : null;
    if (delimiter == null ||
        delimiter.length != header.length ||
        !delimiter.every(_delimiterCell.hasMatch)) {
      _reject(
        SpecMarkdownRejection(
          line: lineOf(start),
          reason: SpecMarkdownRejectReason.malformedBlock,
          anchor: anchor,
          message:
              delimiter == null || !delimiter.every(_delimiterCell.hasMatch)
              ? 'table without its delimiter row'
              : 'table whose delimiter row does not match its header',
        ),
        lines: lines.sublist(start, end),
      );
      return (header: header, rows: const [], end: end);
    }
    final rows = <(int, List<String>)>[];
    for (var i = start + 2; i < end; i++) {
      final cells = _rowCells(lines[i]);
      if (cells.length != header.length) {
        _reject(
          SpecMarkdownRejection(
            line: lineOf(i),
            reason: SpecMarkdownRejectReason.malformedBlock,
            anchor: anchor,
            message:
                'table row with ${cells.length} cells, the header has '
                '${header.length}',
          ),
          lines: [lines[i]],
        );
        continue;
      }
      rows.add((i, cells));
    }
    return (header: header, rows: rows, end: end);
  }

  static final RegExp _linkCell = RegExp(
    r'^\[[^\]]+\]\([^)]*\)(, \[[^\]]+\]\([^)]*\))*$',
  );
  static final RegExp _linkText = RegExp(r'\[([^\]]+)\]\([^)]*\)');

  /// A cell's value for field [f]: `\|` unescaped, a reference field's links
  /// read as their link texts, a `code` field's code span decoded, a `url`
  /// field's autolink read as the bare URL (SOM §11.4).
  static String _cellValue(String cell, SomFormFieldMeta f) {
    final text = cell.replaceAll(r'\|', '|');
    if (f.refersTo.isNotEmpty && !f.code && _linkCell.hasMatch(text)) {
      return [
        for (final m in _linkText.allMatches(text)) m.group(1)!,
      ].join(', ');
    }
    if (f.code) return _decodeCodeSpan(text);
    return f.url ? specNormalizeUrlValue(text) : text;
  }

  /// A cell's id with the renderer's anchor (`<a id="X"></a>X`) removed and
  /// a link the cell is read as its text (`[X](<file>#X)`, SOM §11.5).
  static String _cellId(String cell) {
    final id = cell.replaceFirst(RegExp(r'^<a id="[^"]*"></a>\s*'), '');
    return _wholeLink.firstMatch(id)?.group(1) ?? id;
  }

  static final RegExp _wholeLink = RegExp(r'^\[([^\]]+)\]\([^)\s]*\)$');

  /// The fields given so far per form path, for the given-twice rule.
  final Map<String, Set<String>> _given = {};

  /// Whether [field] of the form at [formPath] was given before; reports the
  /// repeat (`malformedBlock`, the first occurrence kept) when it was, and
  /// records it otherwise. The repeat's held block names the field and the
  /// form holding the kept value (RN-11).
  bool _givenTwice(String formPath, String field, int line) {
    final given = _given.putIfAbsent(formPath, () => {});
    if (given.add(field)) return false;
    _reject(
      SpecMarkdownRejection(
        line: line,
        reason: SpecMarkdownRejectReason.malformedBlock,
        anchor: formPath,
        message: 'field "$field" given twice',
      ),
      field: field,
      kept: formPath,
    );
    return true;
  }

  /// Stages one row of a form table (or a section table) for the form at
  /// [formPath] declaring [fields]: an unknown label is `unknownField`, a
  /// field given before is `malformedBlock`, an empty value stages nothing.
  void _stageRow(
    String formPath,
    List<SomFormFieldMeta> fields,
    String label,
    String cell,
    int line,
  ) {
    final lower = label.toLowerCase();
    final f = fields.where((x) => x.name.toLowerCase() == lower).firstOrNull;
    if (f == null) {
      _reject(
        SpecMarkdownRejection(
          line: line,
          reason: SpecMarkdownRejectReason.unknownField,
          anchor: formPath,
          message: 'row "$label" names no field of this form',
        ),
        field: _nearMiss(label, [for (final x in fields) x.name]),
      );
      return;
    }
    final value = _cellValue(cell, f);
    if (value.isEmpty) return;
    if (_givenTwice(formPath, f.name, line)) return;
    forms.putIfAbsent(formPath, () => {})[f.name] = value;
  }

  /// Reads and removes every section table of [frame]'s body (SOM §11.5):
  /// each row's `Section` cell names a child form section, or a list item as
  /// `<LIST> / <ITEM>`, an empty cell the row above's; its `TomSpecField` and
  /// `Value` cells are staged as that child's form fields. The table's lines
  /// are blanked so the rest of the body binds to its own sections.
  void _extractSectionTables(_Frame frame, SomMetaNode node) {
    final body = frame.body;
    final fence = MarkdownFenceTracker();
    for (var i = 0; i < body.length; i++) {
      final line = body[i];
      final h = fence.inFence
          ? null
          : SpecDocumentMarkdown.layoutTableHeader.firstMatch(line);
      if (h == null || h.group(1) == null) {
        fence.feed(line);
        continue;
      }
      final table = _readTable(
        body,
        i,
        (k) => _bodyLine(frame, k),
        frame.path,
      )!;
      String? formPath;
      List<SomFormFieldMeta>? fields;
      var skip = false;
      // The rejected section's block: its row and the rows continuing it.
      _KeptBlock? skipped;
      for (final (k, cells) in table.rows) {
        final section = _cellId(cells[0]);
        if (section.isEmpty && skip) {
          skipped?.lines.add(body[k]); // the rejected section's rows
          continue;
        }
        if (section.isNotEmpty) {
          final target = _sectionTableTarget(frame, node, section);
          skip = target == null;
          if (target == null) {
            skipped = _reject(
              SpecMarkdownRejection(
                line: _bodyLine(frame, k),
                reason: SpecMarkdownRejectReason.unknownSection,
                anchor: section,
                message:
                    'section-table row names no child section of '
                    '"${frame.path}"',
              ),
              lines: [body[k]],
              section: _nearSection(node, section),
            );
            continue;
          }
          (formPath, fields) = target;
        } else if (formPath == null) {
          _reject(
            SpecMarkdownRejection(
              line: _bodyLine(frame, k),
              reason: SpecMarkdownRejectReason.unknownSection,
              anchor: frame.path,
              message: 'section-table row names no section',
            ),
            lines: [body[k]],
          );
          continue;
        }
        if (skip) continue;
        _stageRow(formPath, fields!, cells[1], cells[2], _bodyLine(frame, k));
      }
      for (var k = i; k < table.end; k++) {
        body[k] = '';
      }
      // What the table rejected is kept where the table stood.
      _markPending(frame, i);
      i = table.end - 1;
    }
  }

  /// The child a section-table `Section` cell naming none is a near miss of
  /// (RN-11): a child form section's id, or `<LIST> / <ITEM>` with a near
  /// list id.
  String? _nearSection(SomMetaNode node, String section) {
    final parts = section.split(RegExp(r'\s*/\s*'));
    final children = codec._effectiveChildren(node);
    if (parts.length == 1) {
      return _nearMiss(section, [
        for (final (c, _) in children)
          if (c.kind == SomMetaKind.form) codec._headingIdOf(c),
      ]);
    }
    if (parts.length != 2) return null;
    final list = _nearMiss(parts[0], [
      for (final (c, _) in children)
        if (c.kind == SomMetaKind.list) codec._headingIdOf(c),
    ]);
    return list == null ? null : '$list / ${parts[1]}';
  }

  /// The form a section-table `Section` cell names under [node]: a child form
  /// section by its heading id, or `<LIST> / <ITEM>` — an item of a child
  /// list, read as its heading id would be, and its one body-region form.
  (String, List<SomFormFieldMeta>)? _sectionTableTarget(
    _Frame frame,
    SomMetaNode node,
    String section,
  ) {
    final parts = section.split(RegExp(r'\s*/\s*'));
    for (final (child, rel) in codec._effectiveChildren(node)) {
      final childId = codec._headingIdOf(child);
      if (parts.length == 1 &&
          child.kind == SomMetaKind.form &&
          childId == section) {
        return (
          '${frame.path}/$rel',
          child.form?.fields ?? const <SomFormFieldMeta>[],
        );
      }
      if (parts.length == 2 &&
          child.kind == SomMetaKind.list &&
          childId == parts[0]) {
        final element = child.elementNode;
        final form = element == null ? null : codec._itemForm(element);
        if (form == null) return null;
        final (n, storedId) = _itemIdentity(child, parts[1]);
        final listPath = '${frame.path}/$rel';
        final state = lists[listPath];
        // A row continuing an item already opened by an earlier row of the
        // same table names the same item.
        final existing = state?.items.where(
          (p) => (state.ids[p] ?? p.substring(listPath.length + 1)) == parts[1],
        );
        final itemPath = existing != null && existing.isNotEmpty
            ? existing.first
            : _openItem(
                0,
                listPath,
                child,
                n,
                storedId,
                '',
                '',
                '',
                frame.line,
                push: false,
              );
        return (
          '$itemPath/${form.$2}',
          form.$1.form?.fields ?? const <SomFormFieldMeta>[],
        );
      }
    }
    return null;
  }

  // --- List bodies: `refs` and `records` (SOM §11.5) -------------------------

  static final RegExp _listDivOpen = RegExp(
    r'^:{3,}\s*(?:\{\.(refs|records)\}|(refs|records))\s*$',
  );
  static final RegExp _divClose = RegExp(r'^:{3,}\s*$');

  /// A list container's body: one `refs` div (a reference line) or one
  /// `records` div (a record table) stands for its items when the container
  /// has no item headings; the div's lines are then removed from the body.
  void _finalizeListBody(_Frame frame, SomMetaNode listNode) {
    final body = frame.body;
    final fence = MarkdownFenceTracker();
    for (var i = 0; i < body.length; i++) {
      final line = body[i];
      final open = fence.inFence ? null : _listDivOpen.firstMatch(line);
      if (open == null) {
        fence.feed(line);
        continue;
      }
      final kind = open.group(1) ?? open.group(2)!;
      var close = -1;
      for (var k = i + 1; k < body.length; k++) {
        if (_divClose.hasMatch(body[k])) {
          close = k;
          break;
        }
      }
      void reject(
        SpecMarkdownRejectReason reason,
        String message,
        List<String> lines,
      ) => _reject(
        SpecMarkdownRejection(
          line: _bodyLine(frame, i),
          reason: reason,
          anchor: frame.path,
          message: message,
        ),
        lines: lines,
      );
      if (close < 0) {
        // The fence's lines read as text; kept, they are the rejected div
        // (the container's parent holds it, see _finalize).
        reject(
          SpecMarkdownRejectReason.malformedBlock,
          'unclosed $kind fence',
          body.sublist(i),
        );
        _markPending(frame, i, replaceEnd: body.length);
        return;
      }
      final divLines = body.sublist(i, close + 1);
      final besideText = [
        for (var k = 0; k < body.length; k++)
          if ((k < i || k > close) && body[k].trim().isNotEmpty) k,
      ].isNotEmpty;
      final hasItems = lists[frame.path]?.items.isNotEmpty ?? false;
      if (besideText || hasItems) {
        reject(
          SpecMarkdownRejectReason.malformedBlock,
          'a $kind div beside ${hasItems ? 'item headings' : 'other text'} '
          'in a list container',
          divLines,
        );
        for (var k = i; k <= close; k++) {
          body[k] = '';
        }
        _markPending(frame, close + 1);
        return;
      }
      final inner = body.sublist(i + 1, close);
      if (kind == 'refs') {
        _stageReferenceLine(frame, listNode, inner, i, divLines);
      } else {
        _stageRecordTable(frame, listNode, inner, i, divLines);
      }
      for (var k = i; k <= close; k++) {
        body[k] = '';
      }
      // What the div rejected is kept after it.
      _markPending(frame, close + 1);
      return;
    }
  }

  /// The reference field of [element]'s items: its own one-field reference
  /// form when the element class is a `@Reference` section, else its one
  /// reference member; with the rel of the form below the item.
  (String, SomFormFieldMeta)? _referenceField(SomMetaNode element) {
    bool isRef(SomMetaNode n) =>
        n.kind == SomMetaKind.form &&
        (n.form?.fields.length ?? 0) == 1 &&
        n.form!.fields.single.refersTo.isNotEmpty &&
        n.extra.any((e) => e.annotation == 'Reference');
    for (final (slot, rel) in codec._bodySlots(element)) {
      if (isRef(slot)) return (rel, slot.form!.fields.single);
    }
    for (final (child, rel) in codec._effectiveChildren(element)) {
      if (isRef(child)) return (rel, child.form!.fields.single);
    }
    return null;
  }

  /// A `refs` div: its text split on commas and whitespace into ids, an id
  /// written as a link counting as its link text; item <n> carries the
  /// positional id and its id as the reference field's value.
  void _stageReferenceLine(
    _Frame frame,
    SomMetaNode listNode,
    List<String> inner,
    int at,
    List<String> divLines,
  ) {
    final element = listNode.elementNode;
    final ref = element == null ? null : _referenceField(element);
    if (ref == null) {
      _reject(
        SpecMarkdownRejection(
          line: _bodyLine(frame, at),
          reason: SpecMarkdownRejectReason.malformedBlock,
          anchor: frame.path,
          message: 'a refs div in a list whose items are not references',
        ),
        lines: divLines,
      );
      return;
    }
    final ids = [
      for (final token in inner.join(' ').split(RegExp(r'[,\s]+')))
        if (token.isNotEmpty) _linkText.firstMatch(token)?.group(1) ?? token,
    ];
    if (ids.isEmpty) {
      _reject(
        SpecMarkdownRejection(
          line: _bodyLine(frame, at),
          reason: SpecMarkdownRejectReason.missingValue,
          anchor: frame.path,
          message: 'an empty refs div',
        ),
        lines: divLines,
      );
      return;
    }
    final pattern =
        listNode.sectionIdPattern ?? listNode.elementNode?.sectionIdPattern;
    for (var n = 1; n <= ids.length; n++) {
      final positional = effectiveListItemSectionId(
        storedId: null,
        pattern: pattern,
        position: n,
        fallbackStem: listNode.memberName ?? listNode.segment,
      );
      final (number, storedId) = _itemIdentity(listNode, positional);
      final itemPath = _openItem(
        0,
        frame.path,
        listNode,
        number,
        storedId,
        '',
        '',
        '',
        frame.line,
        push: false,
      );
      final formPath = ref.$1 == '.' ? itemPath : '$itemPath/${ref.$1}';
      forms.putIfAbsent(formPath, () => {})[ref.$2.name] = ids[n - 1];
    }
  }

  /// A `records` div: one table, `Id` first, `Title` optionally second, then
  /// labels of the item's form; each row one item in row order.
  void _stageRecordTable(
    _Frame frame,
    SomMetaNode listNode,
    List<String> inner,
    int at,
    List<String> divLines,
  ) {
    int lineOf(int k) => _bodyLine(frame, at + 1 + k);
    void reject(String message) => _reject(
      SpecMarkdownRejection(
        line: _bodyLine(frame, at),
        reason: SpecMarkdownRejectReason.malformedBlock,
        anchor: frame.path,
        message: message,
      ),
      lines: divLines,
    );
    final start = inner.indexWhere((l) => l.trim().isNotEmpty);
    if (start < 0 || !_tableLine.hasMatch(inner[start])) {
      reject('a records div holding no table');
      return;
    }
    final header = _rowCells(inner[start]);
    if (header.first != 'Id') {
      reject('a records table whose first column is not Id');
      return;
    }
    final element = listNode.elementNode;
    final form = element == null ? null : codec._itemForm(element);
    if (form == null) {
      reject('a records div in a list whose items have no single form');
      return;
    }
    final fields = form.$1.form?.fields ?? const <SomFormFieldMeta>[];
    final withTitle = header.length > 1 && header[1] == 'Title';
    final columns = <SomFormFieldMeta>[];
    for (final label in header.skip(withTitle ? 2 : 1)) {
      final lower = label.toLowerCase();
      final f = fields.where((x) => x.name.toLowerCase() == lower).firstOrNull;
      if (f == null) {
        // The table is skipped whole, so the whole div is kept.
        _reject(
          SpecMarkdownRejection(
            line: lineOf(start),
            reason: SpecMarkdownRejectReason.unknownField,
            anchor: frame.path,
            message: 'records column "$label" names no field of the items',
          ),
          lines: divLines,
          field: _nearMiss(label, [for (final x in fields) x.name]),
        );
        return;
      }
      columns.add(f);
    }
    final table = _readTable(inner, start, lineOf, frame.path)!;
    final stem = SpecDocumentMarkdown.itemStemOf(listNode);
    for (final (k, cells) in table.rows) {
      final id = _cellId(cells[0]);
      final (n, storedId) = _itemIdentity(listNode, id);
      final itemPath = _openItem(
        0,
        frame.path,
        listNode,
        n,
        storedId,
        '',
        '',
        '',
        lineOf(k),
        push: false,
      );
      if (withTitle) {
        final title = cells[1].replaceAll(r'\|', '|').replaceAll('<br>', '\n');
        final number = itemPath.substring(frame.path.length + 1);
        if (title.isNotEmpty && title != '$stem $number') {
          headlines[itemPath] = title;
        }
      }
      final formPath = '$itemPath/${form.$2}';
      for (var c = 0; c < columns.length; c++) {
        final value = _cellValue(cells[(withTitle ? 2 : 1) + c], columns[c]);
        if (value.isEmpty) continue;
        forms.putIfAbsent(formPath, () => {})[columns[c].name] = value;
      }
    }
  }

  /// Binds a heading's body region against the owner's transparent body slots
  /// (SOM §11.6): `FieldName:` lines and form-table rows matching a
  /// transparent form's fields route to that form (nearest form in slot order,
  /// wrapping); a slot marker (`<!-- slot: <rel> -->`, SOM §11.6) sends the
  /// text after it to the named slot — a content slot, a form's preamble, or
  /// the owner itself (`.`) — and ends any open field. Unmarked text binds to
  /// the first content slot; with no content slot it is a form's **preamble**
  /// (SOM §11.4 rule 7) — the class-level `@Form` on the `content` member, else
  /// the first form — which is where the YAML codec keeps it; only an owner
  /// with no slot at all takes it on its own path.
  void _finalizeBodySlots(_Frame frame, List<(SomMetaNode, String)> slots) {
    final formSlots = [
      for (final s in slots)
        if (s.$1.kind == SomMetaKind.form) s,
    ];
    final defaultRel = codec._defaultBodyRel(slots);
    String pathOf(String rel) => rel == '.' ? frame.path : '${frame.path}/$rel';

    (int, SomFormFieldMeta)? findField(String label) {
      final lower = label.toLowerCase();
      for (var k = 0; k < formSlots.length; k++) {
        final idx = (_currentFormIdx + k) % formSlots.length;
        for (final f
            in formSlots[idx].$1.form?.fields ?? const <SomFormFieldMeta>[]) {
          if (f.name.toLowerCase() == lower) return (idx, f);
        }
      }
      return null;
    }

    final fence = MarkdownFenceTracker();
    String? currentField;
    String? currentFormPath;
    var currentCode = false;
    var discard = false;
    var currentLines = <String>[];
    // Unlabelled text per target path, in the order the targets were opened;
    // a target opened twice gets its parts joined by a blank line.
    final textParts = <String, List<List<String>>>{};
    var contentTarget = pathOf(defaultRel);
    var contentLines = <String>[];
    textParts.putIfAbsent(contentTarget, () => []).add(contentLines);
    // Rejected blocks go to the unlabelled text at their place (RN-11); a
    // field given twice is kept whole, its label line and continuation.
    final keeper = _Keeper(frame);
    _KeptBlock? discarded;
    var discardStart = 0;
    var at = 0;

    void flush() {
      final field = currentField;
      final formPath = currentFormPath;
      if (field != null && formPath != null && !discard) {
        final restored = _restoreValue(currentLines);
        final value = currentCode ? _decodeCodeSpan(restored) : restored;
        if (value.isNotEmpty) {
          forms.putIfAbsent(formPath, () => {})[field] = value;
        }
      }
      final d = discarded;
      if (discard && d != null) {
        d.lines = frame.body.sublist(discardStart, at);
        keeper.keep(contentLines, d);
        discarded = null;
      }
      currentLines = <String>[];
      discard = false;
    }

    _currentFormIdx = 0;
    for (var i = 0; i < frame.body.length; i++) {
      final line = frame.body[i];
      at = i;
      keeper.drain(i, contentLines);
      if (!fence.inFence) {
        final marker = _slotMarker.firstMatch(line);
        if (marker != null) {
          final rel = marker.group(1)!;
          final slot = rel == '.'
              ? null
              : slots.where((s) => s.$2 == rel).firstOrNull;
          if (rel == '.' || slot != null) {
            flush();
            currentField = null;
            currentFormPath = null;
            if (slot != null && slot.$1.kind == SomMetaKind.form) {
              _currentFormIdx = formSlots.indexOf(slot);
            }
            contentTarget = pathOf(rel);
            contentLines = <String>[];
            textParts.putIfAbsent(contentTarget, () => []).add(contentLines);
            continue;
          }
        }
        final header = SpecDocumentMarkdown.layoutTableHeader.firstMatch(line);
        if (header != null && header.group(1) == null && formSlots.isNotEmpty) {
          // A form table ends the open field (SOM §11.4); its rows bind like
          // `Field:` labels, each to the nearest form declaring it.
          flush();
          currentField = null;
          currentFormPath = null;
          final table = _readTable(
            frame.body,
            i,
            (k) => _bodyLine(frame, k),
            frame.path,
          )!;
          for (final (k, cells) in table.rows) {
            final hit = findField(cells[0]);
            if (hit == null) {
              _reject(
                SpecMarkdownRejection(
                  line: _bodyLine(frame, k),
                  reason: SpecMarkdownRejectReason.unknownField,
                  anchor: frame.path,
                  message: 'row "${cells[0]}" names no field of this form',
                ),
                lines: [frame.body[k]],
                field: _nearMiss(cells[0], [
                  for (final (slot, _) in formSlots)
                    for (final f
                        in slot.form?.fields ?? const <SomFormFieldMeta>[])
                      f.name,
                ]),
              );
              continue;
            }
            _currentFormIdx = hit.$1;
            _stageRow(
              '${frame.path}/${formSlots[hit.$1].$2}',
              [hit.$2],
              cells[0],
              cells[1],
              _bodyLine(frame, k),
            );
          }
          // What the table rejected is kept where the table stood.
          for (final b in _takePending()) {
            keeper.keep(contentLines, b);
          }
          i = table.end - 1;
          continue;
        }
        final m = RegExp(r'^([A-Za-z][A-Za-z0-9_]*): ?(.*)$').firstMatch(line);
        if (m != null) {
          final hit = findField(m.group(1)!);
          if (hit != null) {
            flush();
            _currentFormIdx = hit.$1;
            currentField = hit.$2.name;
            currentCode = hit.$2.code;
            currentFormPath = '${frame.path}/${formSlots[hit.$1].$2}';
            discard = _givenTwice(
              currentFormPath,
              currentField,
              _bodyLine(frame, i),
            );
            if (discard) {
              discarded = _pending.removeLast();
              discardStart = i;
            }
            currentLines = [m.group(2)!];
            fence.feed(line);
            continue;
          }
        }
      }
      final target = currentField == null ? contentLines : currentLines;
      // In a region with forms every label-shaped text line carries the one
      // escape space the emitter adds (SOM §11.4 rule 3); strip it.
      target.add(
        !fence.inFence &&
                formSlots.isNotEmpty &&
                RegExp(r'^ +[A-Za-z][A-Za-z0-9_]*:').hasMatch(line)
            ? line.substring(1)
            : line,
      );
      fence.feed(line);
    }
    at = frame.body.length;
    flush();
    keeper.drain(at, contentLines);
    for (final e in textParts.entries) {
      final value = [
        for (final part in e.value) _restoreValue(part),
      ].where((v) => v.isNotEmpty).join('\n\n');
      if (value.isNotEmpty) content[e.key] = value;
      final kept = keeper.keptValue(e.value);
      if (kept != null && kept.isNotEmpty) keptContent[e.key] = kept;
    }
  }

  /// A slot marker line (SOM §11.6): `<!-- slot: <rel> -->`, `<rel>` a body
  /// slot's path relative to its owner, or `.` for the owner itself.
  static final RegExp _slotMarker = RegExp(r'^<!-- slot: (\S+) -->$');

  /// Rolling pointer into a body region's transparent form slots — labels bind
  /// to the nearest form at or after the last hit (wrapping), so repeated field
  /// names across an owner's transparent forms follow emit order.
  int _currentFormIdx = 0;

  /// Parses an id-bearing `@Form` section's body: `FieldName:` paragraphs and
  /// form-table rows bind to the named fields wherever they stand (SOM §11.4);
  /// the text that belongs to no field — before the first field, or after a
  /// table — is the form's preamble, its own `content` (rule 7).
  void _finalizeForm(_Frame frame, SomMetaNode node, String path) {
    final declared = node.form?.fields ?? const <SomFormFieldMeta>[];
    final fieldsByLower = {for (final f in declared) f.name.toLowerCase(): f};
    final fence = MarkdownFenceTracker();
    SomFormFieldMeta? currentField;
    var discard = false;
    var currentLines = <String>[];
    // The preamble's parts: the text before the first field, and text a table
    // interrupts; joined by one blank line.
    final preambleParts = <List<String>>[<String>[]];
    // Rejected blocks go to the preamble at their place (RN-11).
    final keeper = _Keeper(frame);
    _KeptBlock? discarded;
    var discardStart = 0;
    var at = 0;

    void flush() {
      final f = currentField;
      if (f != null && !discard) {
        final restored = _restoreValue(currentLines);
        final value = f.code
            ? _decodeCodeSpan(restored)
            : f.url
            ? specNormalizeUrlValue(restored)
            : restored;
        if (value.isNotEmpty) {
          forms.putIfAbsent(path, () => {})[f.name] = value;
        }
      }
      final d = discarded;
      if (discard && d != null) {
        d.lines = frame.body.sublist(discardStart, at);
        keeper.keep(preambleParts.last, d);
        discarded = null;
      }
      currentLines = <String>[];
      discard = false;
    }

    for (var i = 0; i < frame.body.length; i++) {
      final line = frame.body[i];
      at = i;
      keeper.drain(i, preambleParts.last);
      if (!fence.inFence) {
        final header = SpecDocumentMarkdown.layoutTableHeader.firstMatch(line);
        if (header != null && header.group(1) == null) {
          flush();
          currentField = null;
          preambleParts.add(<String>[]);
          final table = _readTable(
            frame.body,
            i,
            (k) => _bodyLine(frame, k),
            path,
          )!;
          for (final (k, cells) in table.rows) {
            _stageRow(path, declared, cells[0], cells[1], _bodyLine(frame, k));
          }
          for (final b in _takePending()) {
            keeper.keep(preambleParts.last, b);
          }
          i = table.end - 1;
          continue;
        }
        final m = RegExp(r'^([A-Za-z][A-Za-z0-9_]*): ?(.*)$').firstMatch(line);
        final field = m != null
            ? fieldsByLower[m.group(1)!.toLowerCase()]
            : null;
        if (field != null) {
          flush();
          currentField = field;
          discard = _givenTwice(path, field.name, _bodyLine(frame, i));
          if (discard) {
            discarded = _pending.removeLast();
            discardStart = i;
          }
          currentLines = [m!.group(2)!];
          fence.feed(line);
          continue;
        }
      }
      // Continuation: strip the one escape space of a label-shaped line.
      (currentField == null ? preambleParts.last : currentLines).add(
        !fence.inFence && RegExp(r'^ +[A-Za-z][A-Za-z0-9_]*:').hasMatch(line)
            ? line.substring(1)
            : line,
      );
      fence.feed(line);
    }
    at = frame.body.length;
    flush();
    keeper.drain(at, preambleParts.last);
    final value = [
      for (final part in preambleParts) _restoreValue(part),
    ].where((v) => v.isNotEmpty).join('\n\n');
    if (value.isNotEmpty) content[path] = value;
    final kept = keeper.keptValue(preambleParts);
    if (kept != null && kept.isNotEmpty) keptContent[path] = kept;
  }

  /// The inverse of the emitter's code span (SOM §11.4 rule 8):
  /// a single-line [value] delimited by equal backtick runs loses them, and
  /// one padding space on each side when both are present. Anything else — a
  /// value written by hand without a span — is kept as written.
  static String _decodeCodeSpan(String value) {
    if (value.contains('\n')) return value;
    final m = RegExp(r'^(`+)([\s\S]*[^`])(`+)$').firstMatch(value);
    if (m == null || m.group(1)!.length != m.group(3)!.length) return value;
    final inner = m.group(2)!;
    if (inner.length >= 2 &&
        inner.startsWith(' ') &&
        inner.endsWith(' ') &&
        inner.trim().isNotEmpty) {
      return inner.substring(1, inner.length - 1);
    }
    return inner;
  }

  /// Parse-side value restoration (SOM §11.3): trim leading/trailing blank
  /// lines, unescape `\#`-escaped heading lines and strip the one escape space
  /// of a line shaped like a layout table header (SOM §11.4), outside fences.
  static String _restoreValue(List<String> body) {
    final fence = MarkdownFenceTracker();
    final out = <String>[];
    for (final line in body) {
      if (!fence.inFence &&
          (RegExp(r'^\\+#').hasMatch(line) ||
              (line.startsWith(r'\') &&
                  SpecDocumentMarkdown._escapableDiv(line)))) {
        out.add(line.substring(1));
      } else if (!fence.inFence && _escapedTableHeader.hasMatch(line)) {
        out.add(line.substring(1)); // DI-2: the emitter's one escape space.
      } else {
        out.add(line);
      }
      fence.feed(line);
    }
    return out
        .join('\n')
        .replaceAll(RegExp(r'^([ \t]*\n)+'), '')
        .replaceAll(RegExp(r'(\n[ \t]*)+$'), '');
  }

  /// A value line shaped like a layout table header, written with the escape
  /// space(s) the emitter adds.
  static final RegExp _escapedTableHeader = RegExp(
    r'^ +\|\s*(?:Section\s*\|\s*)?(?:TomSpecField|DocSpecsField)\s*\|\s*Value\s*\|?\s*$',
    caseSensitive: false,
  );

  Map<String, Map<String, Object?>> listsJson() => {
    for (final e in lists.entries)
      e.key: {
        'seq': e.value.maxN,
        'items': List<String>.of(e.value.items),
        if (e.value.ids.isNotEmpty) 'ids': Map.of(e.value.ids),
      },
  };
}

/// A Markdown rendition of a document and the document path behind each of
/// its headings ([SpecDocumentMarkdown.exportRootWithMap]).
class SpecMarkdownRendition {
  /// The rendition and its heading map — 1-based line → document path.
  const SpecMarkdownRendition(this.markdown, this.headingPaths);

  /// The rendered Markdown, identical to [SpecDocumentMarkdown.exportRoot].
  final String markdown;

  /// Every heading line (1-based) and the document path it renders.
  final Map<int, String> headingPaths;

  /// The document path of the section [line] belongs to: the path of the
  /// heading on that line, else of the nearest heading above it. `null` for a
  /// line before the first heading.
  String? pathAtLine(int line) {
    for (var l = line; l >= 1; l--) {
      final p = headingPaths[l];
      if (p != null) return p;
    }
    return null;
  }
}
