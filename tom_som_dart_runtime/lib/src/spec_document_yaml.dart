/// Generic YAML codec for the native `*.tomspecs.yaml` document format —
/// **hierarchical format v2** (SOM §12).
///
/// One nested YAML tree whose indentation mirrors the document structure: every
/// model node becomes a mapping key (`<section-id> <member-name>`, SOM §12.2).
/// The section id is the field-level `@SectionId` when present; for a
/// section/complex node whose field carries none, it is the target **class**'s
/// `@SectionId` (the id its generated schema type is keyed by — the same "field
/// id, else target-class id" fallback the markdown codec's headings use).
/// Sections nest their children, list items appear under their container keyed
/// by their stored section id (or an anonymous positional `<member>-<n>` key),
/// a node's own body text uses the literal key `content`, a node's **stored
/// headline** uses the literal key `headline`, a node's **stored
/// codeSpec** (the codespecs_mapping.md §9.2 DocSpecs→CodeSpecs forward
/// link, a comma-joined list of code locations) uses the literal key
/// `codeSpec`, a node's **stored units** (SOM §11.2, the comma-joined
/// generation-unit ids) uses the literal key `units` right after `codeSpec`,
/// a node's **heading change ids** (SOM §11.2) use the literal key `changes`,
/// a YAML list of change items, right after `units`, and form fields use their bare field names (no class fallback
/// for content/form/list/scalar/enum keys). A `@Form` node's mapping carries
/// its own preamble text — the free text before the first field (SOM §11.4
/// rule 7) — under the same literal `content` key, so a form section stores its
/// body exactly as every other section does. A scalar-valued node
/// (content/scalar/enum leaf or scalar list item) that carries a stored
/// headline, codeSpec, units and/or changes is emitted as a `{headline: …,
/// codeSpec: …, units: …, changes: […], content: …}` mapping instead of a
/// direct scalar. The former flat two-level
/// path-map format (`document: {content: {"A/b": …}}`) is **retired**; readers
/// reject `version: 1` files with a clear error (no compatibility path).
///
/// Text values are written as literal block scalars (`|2-`), with the SOM §12.4
/// escaping rules: the emitter is **self-verifying** (it re-parses each
/// scalar it produces and falls back to a double-quoted JSON-escaped flow
/// scalar when the parse differs). Text is written as stored: runs of empty
/// lines are kept, so a value round-trips exactly. Non-text values (`int`/`double`/`bool`, enum member names) are plain scalars
/// when they self-verify (SOM §12.5).
///
/// Both [SpecDocumentYaml.encode] and [SpecDocumentYaml.decode] walk the
/// [SomMetaTree] of the document root: the file carries **no paths** — the
/// runtime reconstructs them by matching keys against the metadata tree, and
/// a key that matches nothing at its position is a structured load error
/// ([SpecYamlFormatException]; no silent skips). Symmetrically, [encode]
/// throws when the document holds values the tree cannot place (nothing is
/// silently dropped).
///
/// The optional `review:` pass is carried by the runtime uninterpreted, read and written back ([decode] returns
/// it as a raw map for the editor to interpret).
library;

import 'dart:convert';

import 'package:yaml/yaml.dart';

import 'spec_document.dart';
import 'spec_embedded.dart';
import 'spec_json_schema.dart';
import 'spec_meta.dart';
import 'spec_model.dart';
import 'spec_paths.dart';
import 'spec_reflection.dart';

/// A structural error in a `*.tomspecs.yaml` file: wrong/unsupported format
/// version, a key that does not match the metadata tree at its position, a
/// malformed value shape, or (on encode) document values the tree cannot
/// place.
class SpecYamlFormatException implements Exception {
  /// What went wrong, naming the offending path/key where applicable.
  final String message;

  /// Message-only by design. A format fault aborts the whole decode or encode
  /// — the native format is all-or-nothing under the SOM §12.7 round-trip
  /// contract — so there is no partial result to hang a machine-readable code
  /// off and no degraded mode for a caller to branch into. The offending path
  /// or key is named inside [message].
  SpecYamlFormatException(this.message);

  @override
  String toString() => 'SpecYamlFormatException: $message';
}

/// The decoded passes of a `*.tomspecs.yaml` file: the `document:` pass as a
/// populated [SpecDocument], the `review:` pass as a raw map (the runtime carries it
/// uninterpreted and writes it back), and the optional authoring model-version stamp.
class SpecYamlContents {
  /// [review] is `null` when the file has no `review:` key and a map — possibly
  /// empty — when it has one, so passing it straight back to
  /// [SpecDocumentYaml.encode] reproduces the file either way (SOM §12.1).
  /// [modelVersion] is genuinely nullable — an unstamped or hand-written file
  /// has no authoring version, and substituting one would let an object model
  /// edit a document it has never checked itself against (SOM §4.2).
  SpecYamlContents({required this.document, this.review, this.modelVersion});

  /// The `document:` pass, loaded into a live document (its
  /// [SpecDocument.modelVersion] is already set from the file stamp).
  final SpecDocument document;

  /// The `review:` pass exactly as parsed: `null` when the file has no
  /// `review:` key, an empty map for an explicit `review: {}`. The runtime does
  /// not interpret it; the editor maps it onto its own review entries.
  final Map<dynamic, dynamic>? review;

  /// The authoring object-model version (`major.minor`) this document was last
  /// written against, or `null` for an unstamped/hand-written file. Distinct
  /// from [SpecDocumentYaml.formatVersion] (the on-disk format version).
  final String? modelVersion;
}

/// Codec for the `document:` pass of the native `*.tomspecs.yaml` format.
class SpecDocumentYaml {
  /// The on-disk format version (independent of the model-version stamp).
  /// Version 2 is the hierarchical tree format; version-1 flat files are
  /// rejected on read.
  static const int formatVersion = 2;

  // --- Encode -------------------------------------------------------------

  /// Serializes [document] to a header + `version:` (+ `modelVersion:`) +
  /// hierarchical `document:` pass, walking [tree] (the metadata tree of the
  /// document's root).
  ///
  /// Sibling order is the tree's child order (`@SerializationOrder`), list
  /// items follow their stored sequence; emission is sparse (only populated
  /// subtrees appear). Throws [SpecYamlFormatException] when the document
  /// holds values [tree] cannot place — nothing is silently dropped.
  ///
  /// [review] is written back as the `review:` pass when given — typically the
  /// raw map [decode] returned, so that a load followed by a save keeps a
  /// reviewed document's review state. The runtime does not interpret it
  /// ([writeReviewPass]); without it the file carries no `review:` pass.
  ///
  /// An embedded member (SOM §12.3 rule 8) is written as the YAML list or
  /// mapping itself, canonically ([embeddedYamlLines], keys in the order of
  /// the schema [schemas] finds — by default the bundled copies); stored
  /// text that does not parse as YAML cannot be written as structure and
  /// throws [SpecYamlFormatException].
  static String encode({
    required SpecDocument document,
    required SomMetaTree tree,
    String? modelVersion,
    Map<dynamic, dynamic>? review,
    SpecSchemaResolver? schemas,
  }) {
    final b = StringBuffer();
    writeHeader(b, modelVersion: modelVersion);
    _Encoder(
      document,
      tree,
      schemas ?? SpecSchemaResolver(),
    ).writeDocumentPass(b);
    if (review != null) writeReviewPass(b, review);
    return b.toString();
  }

  /// Writes [review] as the `review:` pass, passed through without
  /// interpretation: entries sorted by path (JSON-quoted keys), each entry's
  /// fields sorted by name. Sorting, rather than keeping the map's order, is
  /// what makes the output the same in every port — several ports decode YAML
  /// into maps that do not keep insertion order — and it keeps decode followed
  /// by encode byte-identical. Booleans, numbers
  /// and identifier-like strings are written plain; any other string as a
  /// self-verified block scalar ([writeScalar]); a nested map one level
  /// deeper; a list as a JSON flow sequence. An empty map writes
  /// `review: {}`.
  static void writeReviewPass(StringBuffer b, Map<dynamic, dynamic> review) {
    if (review.isEmpty) {
      b.writeln('review: {}');
      return;
    }
    b.writeln('review:');
    final keys = review.keys.map((k) => '$k').toList()..sort();
    for (final key in keys) {
      _writeReviewValue(b, 2, yamlKey(key), review[key]);
    }
  }

  static void _writeReviewValue(
    StringBuffer b,
    int indent,
    String renderedKey,
    Object? value,
  ) {
    final pad = ' ' * indent;
    if (value is Map) {
      if (value.isEmpty) {
        b.writeln('$pad$renderedKey: {}');
        return;
      }
      b.writeln('$pad$renderedKey:');
      final fields = value.keys.map((k) => '$k').toList()..sort();
      for (final field in fields) {
        _writeReviewValue(b, indent + 2, plainKey(field), value[field]);
      }
    } else if (value == null) {
      b.writeln('$pad$renderedKey: null');
    } else if (value is bool || value is num) {
      b.writeln('$pad$renderedKey: ${reviewScalar(value)}');
    } else if (value is List) {
      b.writeln('$pad$renderedKey: ${jsonEncode(value)}');
    } else if (_reviewTokenPattern.hasMatch('$value') &&
        !_yamlWords.contains('$value'.toLowerCase())) {
      b.writeln('$pad$renderedKey: $value');
    } else {
      _writeRendered(b, indent, renderedKey, _scalar('$value'));
    }
  }

  /// A decoded bool or number as the review-pass writer prints it (SOM §12.5,
  /// review scalars): the form that reads back as the same value.
  ///
  /// A float always carries a fraction or an exponent so it stays a float
  /// (`3.0`, `1e+300`, `1e-7`), and the non-finite values take their YAML
  /// spellings (`.inf`, `-.inf`, `.nan`), because `Infinity` would read back as
  /// a string.
  static String reviewScalar(Object value) {
    if (value is double) {
      if (value.isNaN) return '.nan';
      if (value.isInfinite) return value > 0 ? '.inf' : '-.inf';
    }
    return '$value';
  }

  static final RegExp _reviewTokenPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  /// Words a YAML parser (1.1 or 1.2) reads as something other than a string.
  static const _yamlWords = {
    'true', 'false', 'null', 'yes', 'no', 'on', 'off', 'y', 'n', //
  };

  /// The review paths in [review] that no longer resolve against [document]:
  /// paths the model cannot resolve, and paths running through a list item
  /// the document does not hold (an item that was removed). Sorted. Reports
  /// only — it never edits [review] — so a consumer that removed a list item
  /// can tell its user which review entries it left behind.
  static List<String> staleReviewPaths(
    SpecModel model,
    SpecDocument document,
    Map<dynamic, dynamic> review,
  ) {
    final refl = SpecReflection(model);
    bool isStale(String path) {
      final segments = path.split('/');
      for (var i = 1; i <= segments.length; i++) {
        final prefix = segments.take(i).join('/');
        final res = refl.resolve(prefix);
        if (res == null) return true;
        if (res.kind == SpecNodeKind.listItemComplex ||
            res.kind == SpecNodeKind.listItemScalar) {
          final dash = prefix.lastIndexOf('-');
          final listPath = prefix.substring(0, dash);
          if (!document.listItems(listPath).contains(prefix)) return true;
        }
      }
      return false;
    }

    return [
      for (final k in review.keys.map((k) => '$k'))
        if (isStale(k)) k,
    ]..sort();
  }

  /// [review] with every path [renamed] (old item path → new, as
  /// [SpecDocument.moveListItem] returns it) re-keyed — the entry for an item
  /// and every entry under it. Entries under no renamed path are kept as they
  /// are. A new map; [review] is not changed.
  static Map<String, dynamic> rekeyReview(
    Map<dynamic, dynamic> review,
    Map<String, String> renamed,
  ) {
    String remap(String key) {
      for (final MapEntry(key: old, value: now) in renamed.entries) {
        if (key == old) return now;
        if (key.startsWith('$old/') || key.startsWith('$old-')) {
          return '$now${key.substring(old.length)}';
        }
      }
      return key;
    }

    return {for (final e in review.entries) remap('${e.key}'): e.value};
  }

  /// Writes the file header comment + `version:` line, and the optional
  /// `modelVersion:` stamp when [modelVersion] is non-empty.
  static void writeHeader(StringBuffer b, {String? modelVersion}) {
    b
      ..writeln(
        '# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.',
      )
      ..writeln('version: $formatVersion');
    if (modelVersion != null && modelVersion.isNotEmpty) {
      b.writeln('modelVersion: ${jsonEncode(modelVersion)}');
    }
  }

  /// The mapping key a metadata node writes (SOM §12.2): its effective section
  /// id, one space, then the exact member name (class name on the document
  /// root); just the name when the node carries no id.
  ///
  /// The id is the field-level [SomMetaNode.sectionId] when present; for a
  /// section/complex node whose field carries none, the target **class**'s id
  /// ([SomMetaNode.classSectionId]) — the id its generated schema type is keyed by.
  /// This mirrors the markdown codec's heading rule exactly. Content, scalar,
  /// enum, form and list keys keep only their field-level id (no class
  /// fallback), and the path [SomMetaNode.segment] is unaffected in every case.
  static String nodeKey(SomMetaNode node) {
    final name = node.memberName ?? node.className;
    final id =
        node.sectionId ??
        ((node.kind == SomMetaKind.section || node.kind == SomMetaKind.complex)
            ? node.classSectionId
            : null);
    return id == null ? name : '$id $name';
  }

  // --- Shared scalar machinery (public for the review-pass writer) -----

  /// Writes `<indent><key>: <scalar>` where the scalar is a self-verified
  /// block scalar (or a JSON-quoted fallback). Block body lines, which the
  /// builder emits at a relative indent of 2, are re-indented past [keyIndent].
  static void writeScalar(
    StringBuffer b,
    int keyIndent,
    String key,
    String value,
  ) {
    _writeRendered(b, keyIndent, yamlKey(key), _scalar(value));
  }

  static void _writeRendered(
    StringBuffer b,
    int keyIndent,
    String renderedKey,
    String repr,
  ) {
    final pad = ' ' * keyIndent;
    final lines = repr.split('\n');
    b.writeln('$pad$renderedKey: ${lines.first}');
    for (final line in lines.skip(1)) {
      if (line.isEmpty) {
        b.writeln('');
      } else {
        b.writeln('$pad$line');
      }
    }
  }

  /// A safely-quoted mapping key. JSON strings are valid YAML flow scalars, so
  /// this both quotes and escapes any path/field name unambiguously.
  static String yamlKey(String key) => jsonEncode(key);

  /// A plain key when the key is YAML-safe by construction (section ids,
  /// member names, `<id> <name>` pairs), else a JSON-quoted one.
  static String plainKey(String key) =>
      _plainKeyPattern.hasMatch(key) ? key : yamlKey(key);

  static final RegExp _plainKeyPattern = RegExp(
    r'^[A-Za-z0-9_][A-Za-z0-9_. -]*[A-Za-z0-9_.\-]$|^[A-Za-z0-9_]$',
  );

  /// Collapses runs of two or more consecutive empty lines to a single empty
  /// line. A helper for callers that want that normalisation; the codec itself
  /// writes text as stored (SOM §12.4), so a value round-trips exactly.
  static String dedupEmptyLines(String value) =>
      value.replaceAll(_blankRuns, '\n\n');

  static final RegExp _blankRuns = RegExp(r'\n{3,}');

  /// The scalar representation of [value]: a literal block at relative indent 2
  /// when that round-trips, else a JSON-quoted scalar.
  static String _scalar(String value) {
    final block = _literalBlock(value);
    if (block != null && _roundTrips(block, value)) return block;
    return jsonEncode(value);
  }

  /// A plain one-line scalar for a non-text value (int/double/bool/enum member
  /// name, scalar list item; SOM §12.5) when [isPlainYamlScalar] allows it;
  /// `null` otherwise. Reference rule for SOM §12.5, mirrored by every port: the
  /// decision is the rule itself, never a re-parse with a port's own reader, so
  /// every runtime writes the same bytes and every plain scalar it writes is one
  /// a strict YAML 1.2 parser reads back as exactly [value].
  static String? _plainScalar(String value) =>
      isPlainYamlScalar(value) ? value : null;

  /// Builds a literal block scalar (`|2<chomp>`) with body at relative indent
  /// 2, or `null` when chomping can't reproduce the value's trailing newlines
  /// (two or more) — those fall back to JSON quoting.
  static String? _literalBlock(String value) {
    final trailing = _trailingNewlines(value);
    final String chomp;
    final String core;
    if (trailing == 0) {
      chomp = '-';
      core = value;
    } else if (trailing == 1) {
      chomp = '';
      core = value.substring(0, value.length - 1);
    } else {
      return null;
    }
    final sb = StringBuffer('|2$chomp');
    for (final line in core.split('\n')) {
      sb.write('\n');
      if (line.isNotEmpty) sb.write('  $line');
    }
    return sb.toString();
  }

  /// Whether re-parsing `_v: <block>` yields exactly [value] (the emitter's
  /// correctness guard).
  static bool _roundTrips(String block, String value) {
    try {
      final parsed = loadYaml('_v: $block\n');
      return parsed is Map && parsed['_v'] == value;
    } catch (_) {
      return false;
    }
  }

  static int _trailingNewlines(String value) {
    var n = 0;
    var i = value.length;
    while (i > 0 && value.codeUnitAt(i - 1) == 0x0a) {
      n++;
      i--;
    }
    return n;
  }

  // --- Decode -------------------------------------------------------------

  /// Parses a `*.tomspecs.yaml` file into its passes, matching every
  /// `document:` key against [tree].
  ///
  /// Throws [SpecYamlFormatException] for a missing/unsupported `version:`
  /// (version 1 is rejected explicitly — the flat format has no compatibility
  /// path), for any key the metadata tree cannot place, and for malformed
  /// value shapes. A missing/empty `document:` pass decodes as an empty
  /// document.
  ///
  /// The node of an embedded member (SOM §12.3 rule 8) is read as the value
  /// it holds and stored as its canonical YAML text ([writeEmbeddedYaml],
  /// keys in the order of the schema [schemas] finds — by default the
  /// bundled copies); a mapping key in it that is not a string throws.
  static SpecYamlContents decode(
    String yaml,
    SomMetaTree tree, {
    SpecSchemaResolver? schemas,
  }) => decodeParsed(
    yaml.trim().isEmpty ? null : loadYaml(yaml),
    tree,
    schemas: schemas,
  );

  /// [decode] of a text already parsed: [root] is what `loadYaml` read from
  /// it (null for a blank text). A caller that parsed the text for another
  /// reason — to tell its root — decodes it without parsing it again.
  static SpecYamlContents decodeParsed(
    Object? root,
    SomMetaTree tree, {
    SpecSchemaResolver? schemas,
  }) {
    if (root is! Map) {
      throw SpecYamlFormatException(
        'not a *.tomspecs.yaml mapping (expected version/document keys)',
      );
    }
    final version = root['version'];
    if ('$version' != '$formatVersion') {
      throw SpecYamlFormatException(
        version == null
            ? 'missing `version:` (expected version: $formatVersion)'
            : '$version' == '1'
            ? 'format version 1 (flat path-map) is no longer supported; '
                  're-save the document in the hierarchical v2 format'
            : 'unsupported format version `$version` '
                  '(expected $formatVersion)',
      );
    }

    final stampRaw = root['modelVersion'];
    final stamp = (stampRaw != null && '$stampRaw'.isNotEmpty)
        ? '$stampRaw'
        : null;
    final rev = root['review'];

    final document = SpecDocument()..modelVersion = stamp;
    final docPass = root['document'];
    if (docPass != null && docPass is! Map) {
      throw SpecYamlFormatException('`document:` must be a mapping');
    }
    if (docPass is Map && docPass.isNotEmpty) {
      final rootKey = nodeKey(tree.root);
      if (docPass.length != 1 || '${docPass.keys.first}' != rootKey) {
        throw SpecYamlFormatException(
          'expected the single document root key `$rootKey`, '
          'found: ${docPass.keys.map((k) => '`$k`').join(', ')}',
        );
      }
      final body = docPass.values.first;
      if (body != null) {
        if (body is! Map) {
          throw SpecYamlFormatException(
            'root `$rootKey` must hold a mapping, not a scalar',
          );
        }
        _Decoder(
          document,
          tree,
          schemas ?? SpecSchemaResolver(),
        ).loadMapping(tree.root, tree.root.segment, body);
      }
    }

    return SpecYamlContents(
      document: document,
      // An absent key stays null so encode writes no pass; a present one —
      // `review: {}`, or a bare `review:` — is a pass, and is written back.
      review: rev is Map
          ? rev
          : root.containsKey('review')
          ? const {}
          : null,
      modelVersion: stamp,
    );
  }
}

// --- Encoder ----------------------------------------------------------------

/// One encode run: walks the metadata tree, consuming values from snapshots of
/// the document's stores so anything left unconsumed at the end is a
/// structured error (nothing is silently dropped).
class _Encoder {
  final SpecDocument doc;
  final SomMetaTree tree;
  final Map<String, String> _content;
  final Map<String, Map<String, String>> _forms;
  final Set<String> _lists;
  final Map<String, String> _headlines;
  final Map<String, String> _codeSpecs;
  final Map<String, String> _units;
  final Map<String, List<String>> _changes;
  final SpecSchemaResolver _schemas;

  _Encoder(this.doc, this.tree, this._schemas)
    : _content = {for (final p in doc.contentPaths) p: doc.content(p)!},
      _forms = {
        for (final p in doc.formPaths)
          p: {for (final f in doc.formFieldNames(p)) f: doc.formField(p, f)!},
      },
      _lists = doc.listPaths.toSet(),
      _headlines = {for (final p in doc.headlinePaths) p: doc.headline(p)!},
      _codeSpecs = {for (final p in doc.codeSpecPaths) p: doc.codeSpec(p)!},
      _units = {for (final p in doc.unitsPaths) p: doc.units(p)!},
      _changes = {for (final p in doc.changesPaths) p: doc.changes(p)!};

  void writeDocumentPass(StringBuffer b) {
    final root = tree.root;
    final body = _mappingBody(root, root.segment, 4);
    _assertNothingLeft();
    if (body.isEmpty) {
      // The root key is the only record of which document root the file is,
      // so an empty document keeps it, with an empty body (SOM §12.3 rule 4).
      b
        ..writeln('document:')
        ..writeln(
          '  ${SpecDocumentYaml.plainKey(SpecDocumentYaml.nodeKey(root))}: {}',
        );
      return;
    }
    b
      ..writeln('document:')
      ..writeln(
        '  ${SpecDocumentYaml.plainKey(SpecDocumentYaml.nodeKey(root))}:',
      )
      ..write(body);
  }

  /// Renders the mapping body of [node] at [path] (root, a collapsed
  /// section/complex field, or a list item's element), one line per populated
  /// entry at [indent]. Empty when nothing under the node is populated.
  String _mappingBody(SomMetaNode node, String path, int indent) {
    final b = StringBuffer();

    // The node's own stored headline — the literal `headline` key.
    final ownHeadline = _headlines.remove(path);
    if (ownHeadline != null) {
      if (node.children.any((c) => SpecDocumentYaml.nodeKey(c) == 'headline')) {
        throw SpecYamlFormatException(
          'cannot emit the stored headline at `$path`: a child of '
          '${node.debugName} also serializes as key `headline`',
        );
      }
      _writeText(b, indent, 'headline', ownHeadline);
    }

    // The node's own codeSpec mapping — the literal `codeSpec` key
    // (codespecs_mapping.md §9.2).
    final ownCodeSpec = _codeSpecs.remove(path);
    if (ownCodeSpec != null) {
      if (node.children.any((c) => SpecDocumentYaml.nodeKey(c) == 'codeSpec')) {
        throw SpecYamlFormatException(
          'cannot emit the stored codeSpec at `$path`: a child of '
          '${node.debugName} also serializes as key `codeSpec`',
        );
      }
      _writeText(b, indent, 'codeSpec', ownCodeSpec);
    }

    // The node's own generation units — the literal `units` key, right after
    // `codeSpec` (SOM §12.3 rule 6).
    final ownUnits = _units.remove(path);
    if (ownUnits != null) {
      if (node.children.any((c) => SpecDocumentYaml.nodeKey(c) == 'units')) {
        throw SpecYamlFormatException(
          'cannot emit the stored units at `$path`: a child of '
          '${node.debugName} also serializes as key `units`',
        );
      }
      _writeText(b, indent, 'units', ownUnits);
    }

    // The node's own heading change ids — the literal `changes` key, a YAML
    // list right after `units` (SOM §12.3 rule 6).
    final ownChanges = _changes.remove(path);
    if (ownChanges != null) {
      if (node.children.any((c) => SpecDocumentYaml.nodeKey(c) == 'changes')) {
        throw SpecYamlFormatException(
          'cannot emit the stored changes at `$path`: a child of '
          '${node.debugName} also serializes as key `changes`',
        );
      }
      _writeChanges(b, indent, ownChanges);
    }

    // The node's own body text — the literal `content` key (SOM §12.2).
    final own = _content.remove(path);
    if (own != null) {
      if (node.children.any((c) => SpecDocumentYaml.nodeKey(c) == 'content')) {
        throw SpecYamlFormatException(
          'cannot emit body text at `$path`: a child of '
          '${node.debugName} also serializes as key `content`',
        );
      }
      _writeText(b, indent, 'content', own);
    }

    for (final child in node.children) {
      final childPath = specPathJoin(path, child.segment);
      final key = SpecDocumentYaml.nodeKey(child);
      switch (child.kind) {
        case SomMetaKind.content:
          final v = _content.remove(childPath);
          final h = _headlines.remove(childPath);
          final cs = _codeSpecs.remove(childPath);
          final u = _units.remove(childPath);
          final ch = _changes.remove(childPath);
          final embedded = SpecEmbeddedContent.ofMeta(child.contentType);
          if (embedded != null) {
            _writeEmbeddedNode(
              b,
              indent,
              key,
              h,
              cs,
              u,
              ch,
              v,
              embedded,
              childPath,
            );
          } else if (h != null || cs != null || u != null || ch != null) {
            _writeScalarWithMeta(b, indent, key, h, cs, u, ch, v, text: true);
          } else if (v != null) {
            _writeText(b, indent, key, v);
          }
        case SomMetaKind.scalar:
        case SomMetaKind.enumValue:
          final v = _content.remove(childPath);
          final h = _headlines.remove(childPath);
          final cs = _codeSpecs.remove(childPath);
          final u = _units.remove(childPath);
          final ch = _changes.remove(childPath);
          if (h != null || cs != null || u != null || ch != null) {
            _writeScalarWithMeta(b, indent, key, h, cs, u, ch, v, text: false);
          } else if (v != null) {
            _writeValue(b, indent, key, v);
          }
        case SomMetaKind.form:
          _writeForm(b, indent, key, child, childPath);
        case SomMetaKind.section:
        case SomMetaKind.complex:
          final sub = _mappingBody(child, childPath, indent + 2);
          if (sub.isNotEmpty) {
            b.writeln('${' ' * indent}${SpecDocumentYaml.plainKey(key)}:');
            b.write(sub);
          }
        case SomMetaKind.list:
          _writeList(b, indent, key, child, childPath);
      }
    }
    return b.toString();
  }

  /// Emits a scalar-valued node (content/scalar/enum leaf) that carries a
  /// stored headline, a codeSpec mapping and/or units as a `{headline?: …,
  /// codeSpec?: …, units?: …, content?: …}` mapping (
  /// codespecs_mapping.md §9.2 + SOM §12.3 rule 6). At least one of
  /// [headline]/[codeSpec]/[units] is non-null at every call site.
  void _writeScalarWithMeta(
    StringBuffer b,
    int indent,
    String key,
    String? headline,
    String? codeSpec,
    String? units,
    List<String>? changes,
    String? value, {
    required bool text,
  }) {
    b.writeln('${' ' * indent}${SpecDocumentYaml.plainKey(key)}:');
    if (headline != null) _writeText(b, indent + 2, 'headline', headline);
    if (codeSpec != null) _writeText(b, indent + 2, 'codeSpec', codeSpec);
    if (units != null) _writeText(b, indent + 2, 'units', units);
    if (changes != null) _writeChanges(b, indent + 2, changes);
    if (value != null) {
      if (text) {
        _writeText(b, indent + 2, 'content', value);
      } else {
        _writeValue(b, indent + 2, 'content', value);
      }
    }
  }

  /// Emits an embedded member (SOM §12.3 rule 8): its value as YAML
  /// structure under [key], or — with a stored headline, codeSpec and/or
  /// units — under the literal `content` key of the extended mapping.
  void _writeEmbeddedNode(
    StringBuffer b,
    int indent,
    String key,
    String? headline,
    String? codeSpec,
    String? units,
    List<String>? changes,
    String? value,
    SpecEmbeddedContent content,
    String path,
  ) {
    if (headline == null &&
        codeSpec == null &&
        units == null &&
        changes == null) {
      if (value != null) _writeEmbedded(b, indent, key, value, content, path);
      return;
    }
    b.writeln('${' ' * indent}${SpecDocumentYaml.plainKey(key)}:');
    if (headline != null) _writeText(b, indent + 2, 'headline', headline);
    if (codeSpec != null) _writeText(b, indent + 2, 'codeSpec', codeSpec);
    if (units != null) _writeText(b, indent + 2, 'units', units);
    if (changes != null) _writeChanges(b, indent + 2, changes);
    if (value != null) {
      _writeEmbedded(b, indent + 2, 'content', value, content, path);
    }
  }

  void _writeEmbedded(
    StringBuffer b,
    int indent,
    String key,
    String text,
    SpecEmbeddedContent content,
    String path,
  ) {
    final parsed = isEmbeddedRenditionText(text)
        ? null
        : parseEmbeddedYaml(text);
    if (parsed == null || !parsed.ok) {
      throw SpecYamlFormatException(
        'the embedded value at `$path` does not parse as YAML'
        '${parsed == null ? ' (it is a section body, not one fenced yaml block)' : ': ${parsed.errors.first.$1}'}'
        '; it cannot be written as YAML structure',
      );
    }
    final value = parsed.value;
    final lines = embeddedYamlLines(
      value,
      embeddedSchemaView(content, _schemas),
    );
    final pad = ' ' * indent;
    final rendered = SpecDocumentYaml.plainKey(key);
    String indented(String line) => line.isEmpty ? '' : '$pad  $line';
    if ((value is List && value.isNotEmpty) ||
        (value is Map && value.isNotEmpty)) {
      b.writeln('$pad$rendered:');
      for (final line in lines) {
        b.writeln(indented(line));
      }
    } else {
      b.writeln('$pad$rendered: ${lines.first}');
      for (final line in lines.skip(1)) {
        b.writeln(indented(line));
      }
    }
  }

  void _writeForm(
    StringBuffer b,
    int indent,
    String key,
    SomMetaNode node,
    String path,
  ) {
    final fields = _forms.remove(path) ?? const <String, String>{};
    final headline = _headlines.remove(path);
    final codeSpec = _codeSpecs.remove(path);
    final units = _units.remove(path);
    final changes = _changes.remove(path);
    // The form's preamble — the free text before its first field (SOM §11.4
    // rule 7, the DocSpecs `${text[]}` region) — rides in the same mapping
    // under the literal `content` key, exactly as a section's body does.
    final content = _content.remove(path);
    if (fields.isEmpty &&
        headline == null &&
        codeSpec == null &&
        units == null &&
        changes == null &&
        content == null) {
      return;
    }
    final meta = node.form ?? const SomFormMeta(fields: []);
    for (final name in fields.keys) {
      final field = meta.fieldNamed(name);
      if (field == null) {
        throw SpecYamlFormatException(
          'form `$path` holds a field `$name` unknown to the model',
        );
      }
    }
    if (headline != null && meta.fieldNamed('headline') != null) {
      throw SpecYamlFormatException(
        'cannot emit the stored headline at `$path`: the form declares a '
        'field literally named `headline`',
      );
    }
    if (codeSpec != null && meta.fieldNamed('codeSpec') != null) {
      throw SpecYamlFormatException(
        'cannot emit the stored codeSpec at `$path`: the form declares a '
        'field literally named `codeSpec`',
      );
    }
    if (units != null && meta.fieldNamed('units') != null) {
      throw SpecYamlFormatException(
        'cannot emit the stored units at `$path`: the form declares a '
        'field literally named `units`',
      );
    }
    if (changes != null && meta.fieldNamed('changes') != null) {
      throw SpecYamlFormatException(
        'cannot emit the stored changes at `$path`: the form declares a '
        'field literally named `changes`',
      );
    }
    if (content != null && meta.fieldNamed('content') != null) {
      throw SpecYamlFormatException(
        'cannot emit the preamble content at `$path`: the form declares a '
        'field literally named `content`',
      );
    }
    b.writeln('${' ' * indent}${SpecDocumentYaml.plainKey(key)}:');
    if (headline != null) _writeText(b, indent + 2, 'headline', headline);
    if (codeSpec != null) _writeText(b, indent + 2, 'codeSpec', codeSpec);
    if (units != null) _writeText(b, indent + 2, 'units', units);
    if (changes != null) _writeChanges(b, indent + 2, changes);
    if (content != null) _writeText(b, indent + 2, 'content', content);
    for (final f in meta.fields) {
      final v = fields[f.name];
      if (v == null) continue;
      if (_isNumericOrBool(f.typeName)) {
        _writeValue(b, indent + 2, f.name, v);
      } else {
        _writeText(b, indent + 2, f.name, v);
      }
    }
  }

  void _writeList(
    StringBuffer b,
    int indent,
    String key,
    SomMetaNode node,
    String path,
  ) {
    _lists.remove(path);
    final headline = _headlines.remove(path);
    final codeSpec = _codeSpecs.remove(path);
    final units = _units.remove(path);
    final changes = _changes.remove(path);
    final items = doc.listItems(path);
    if (items.isEmpty &&
        headline == null &&
        codeSpec == null &&
        units == null &&
        changes == null) {
      return;
    }
    b.writeln('${' ' * indent}${SpecDocumentYaml.plainKey(key)}:');
    if (headline != null) _writeText(b, indent + 2, 'headline', headline);
    if (codeSpec != null) _writeText(b, indent + 2, 'codeSpec', codeSpec);
    if (units != null) _writeText(b, indent + 2, 'units', units);
    if (changes != null) _writeChanges(b, indent + 2, changes);
    final used = <String>{'headline', 'codeSpec', 'units', 'changes'};
    var pos = 0;
    for (final itemPath in items) {
      pos++;
      final storedId = doc.itemSectionId(itemPath);
      var itemKey = storedId ?? '${node.memberName}-$pos';
      if (storedId != null) {
        if (!used.add(itemKey)) {
          throw SpecYamlFormatException(
            'duplicate list item key `$itemKey` at `$path`',
          );
        }
      } else {
        var bump = pos;
        while (!used.add(itemKey)) {
          bump++;
          itemKey = '${node.memberName}-$bump';
        }
      }
      final element = node.elementNode;
      if (element == null) {
        // Scalar list: the item is a direct value — unless it carries a stored
        // headline, codeSpec and/or units, in which case it becomes a
        // `{headline?: …, codeSpec?: …, units?: …, content: …}` mapping (
        // codespecs_mapping.md §9.2 + SOM §12.3 rule 6).
        final v = _content.remove(itemPath);
        final ih = _headlines.remove(itemPath);
        final ics = _codeSpecs.remove(itemPath);
        final iu = _units.remove(itemPath);
        final ich = _changes.remove(itemPath);
        if (ih != null || ics != null || iu != null || ich != null) {
          _writeScalarWithMeta(
            b,
            indent + 2,
            itemKey,
            ih,
            ics,
            iu,
            ich,
            v,
            text: false,
          );
        } else {
          _writeValue(b, indent + 2, itemKey, v ?? '');
        }
      } else {
        final sub = _mappingBody(element, itemPath, indent + 4);
        if (sub.isEmpty) {
          b.writeln(
            '${' ' * (indent + 2)}'
            '${SpecDocumentYaml.plainKey(itemKey)}: {}',
          );
        } else {
          b.writeln(
            '${' ' * (indent + 2)}${SpecDocumentYaml.plainKey(itemKey)}:',
          );
          b.write(sub);
        }
      }
    }
  }

  /// The heading change ids as the literal `changes` key: a block YAML list,
  /// one item per line, each a plain scalar when it self-verifies, else
  /// JSON-quoted (SOM §12.3 rule 6).
  void _writeChanges(StringBuffer b, int indent, List<String> items) {
    b.writeln('${' ' * indent}changes:');
    for (final item in items) {
      b.writeln(
        '${' ' * (indent + 2)}- '
        '${SpecDocumentYaml._plainScalar(item) ?? jsonEncode(item)}',
      );
    }
  }

  /// Text value as stored: a self-verified block scalar (or the JSON-quoted
  /// fallback).
  void _writeText(StringBuffer b, int indent, String key, String value) {
    SpecDocumentYaml._writeRendered(
      b,
      indent,
      SpecDocumentYaml.plainKey(key),
      SpecDocumentYaml._scalar(value),
    );
  }

  /// Non-text value (SOM §12.5): plain when it self-verifies, else the text path.
  void _writeValue(StringBuffer b, int indent, String key, String value) {
    final plain = SpecDocumentYaml._plainScalar(value);
    if (plain != null) {
      b.writeln('${' ' * indent}${SpecDocumentYaml.plainKey(key)}: $plain');
    } else {
      _writeText(b, indent, key, value);
    }
  }

  static bool _isNumericOrBool(String typeName) =>
      typeName == 'int' ||
      typeName == 'double' ||
      typeName == 'num' ||
      typeName == 'bool';

  void _assertNothingLeft() {
    final leftovers = <String>[
      ..._content.keys.map((p) => 'content at `$p`'),
      ..._forms.keys.map((p) => 'form values at `$p`'),
      ..._lists.map((p) => 'list items at `$p`'),
      ..._headlines.keys.map((p) => 'headline at `$p`'),
      ..._codeSpecs.keys.map((p) => 'codeSpec at `$p`'),
      ..._units.keys.map((p) => 'units at `$p`'),
      ..._changes.keys.map((p) => 'changes at `$p`'),
    ]..sort();
    if (leftovers.isNotEmpty) {
      throw SpecYamlFormatException(
        'document holds values the metadata tree cannot place: '
        '${leftovers.join('; ')}',
      );
    }
  }
}

// --- Decoder ----------------------------------------------------------------

/// One decode run: walks a parsed YAML mapping alongside the metadata tree and
/// populates [doc]. Any key that matches nothing at its position throws.
class _Decoder {
  final SpecDocument doc;
  final SomMetaTree tree;
  final SpecSchemaResolver _schemas;

  _Decoder(this.doc, this.tree, this._schemas);

  void loadMapping(SomMetaNode node, String path, Map body) {
    body.forEach((rawKey, value) {
      final key = '$rawKey';
      final child = _childByKey(node, key);
      if (child != null) {
        _loadChild(child, specPathJoin(path, child.segment), key, value);
        return;
      }
      if (key == 'content') {
        doc.setContent(path, _scalarOf(value, '$path/content'));
        return;
      }
      if (key == 'headline') {
        doc.setHeadline(path, _scalarOf(value, '$path (headline)'));
        return;
      }
      if (key == 'codeSpec') {
        doc.setCodeSpec(path, _scalarOf(value, '$path (codeSpec)'));
        return;
      }
      if (key == 'units') {
        doc.setUnits(path, _scalarOf(value, '$path (units)'));
        return;
      }
      if (key == 'changes') {
        doc.setChanges(path, _changesOf(value, path));
        return;
      }
      throw SpecYamlFormatException(
        'key `$key` under `$path` matches no member of ${node.debugName} '
        '(expected one of: ${_expectedKeys(node).join(', ')})',
      );
    });
  }

  SomMetaNode? _childByKey(SomMetaNode node, String key) {
    for (final c in node.children) {
      if (SpecDocumentYaml.nodeKey(c) == key) return c;
    }
    return null;
  }

  Iterable<String> _expectedKeys(SomMetaNode node) => [
    for (final c in node.children) '`${SpecDocumentYaml.nodeKey(c)}`',
    '`content`',
    '`headline`',
    '`codeSpec`',
    '`units`',
    '`changes`',
  ];

  void _loadChild(SomMetaNode child, String path, String key, Object? value) {
    switch (child.kind) {
      case SomMetaKind.content
          when SpecEmbeddedContent.ofMeta(child.contentType) != null:
        _loadEmbedded(child, path, key, value);
      case SomMetaKind.content:
      case SomMetaKind.scalar:
      case SomMetaKind.enumValue:
        if (value is Map) {
          // Headline-extended scalar node: `{headline: …, content: …}`.
          _loadScalarWithMeta(path, key, value);
        } else {
          doc.setContent(path, _scalarOf(value, path));
        }
      case SomMetaKind.form:
        if (value is! Map) {
          throw SpecYamlFormatException(
            'form `$key` at `$path` must hold a field mapping',
          );
        }
        final meta = child.form ?? const SomFormMeta(fields: []);
        value.forEach((f, v) {
          final name = '$f';
          final field = meta.fieldNamed(name);
          if (field == null) {
            if (name == 'headline') {
              doc.setHeadline(path, _scalarOf(v, '$path (headline)'));
              return;
            }
            if (name == 'codeSpec') {
              doc.setCodeSpec(path, _scalarOf(v, '$path (codeSpec)'));
              return;
            }
            if (name == 'units') {
              doc.setUnits(path, _scalarOf(v, '$path (units)'));
              return;
            }
            if (name == 'changes') {
              doc.setChanges(path, _changesOf(v, path));
              return;
            }
            if (name == 'content') {
              // The form's preamble (SOM §11.4 rule 7 / SOM §12.2).
              doc.setContent(path, _scalarOf(v, '$path/content'));
              return;
            }
            throw SpecYamlFormatException(
              'form `$path` has no field `$name` in the model',
            );
          }
          doc.setFormField(path, name, _scalarOf(v, '$path.$name'));
        });
      case SomMetaKind.section:
      case SomMetaKind.complex:
        if (value == null) return;
        if (value is! Map) {
          throw SpecYamlFormatException(
            'section `$key` at `$path` must hold a mapping, not a scalar',
          );
        }
        loadMapping(child, path, value);
      case SomMetaKind.list:
        if (value == null) return;
        if (value is! Map) {
          throw SpecYamlFormatException(
            'list `$key` at `$path` must hold an item mapping',
          );
        }
        _loadList(child, path, value);
    }
  }

  /// Loads an embedded member (SOM §12.3 rule 8): the node is the value. A
  /// mapping holding `content` and at least one of `headline`, `codeSpec`,
  /// `units`, and no other key, is the extended form of a member that
  /// carries them; its `content` is the value.
  void _loadEmbedded(SomMetaNode child, String path, String key, Object? node) {
    const reserved = {'headline', 'codeSpec', 'units', 'changes', 'content'};
    var value = node;
    if (node is Map &&
        node.containsKey('content') &&
        node.keys.every((k) => reserved.contains('$k')) &&
        node.keys.any((k) => k != 'content')) {
      node.forEach((k, v) {
        switch ('$k') {
          case 'headline':
            doc.setHeadline(path, _scalarOf(v, '$path (headline)'));
          case 'codeSpec':
            doc.setCodeSpec(path, _scalarOf(v, '$path (codeSpec)'));
          case 'units':
            doc.setUnits(path, _scalarOf(v, '$path (units)'));
          case 'changes':
            doc.setChanges(path, _changesOf(v, path));
        }
      });
      value = node['content'];
    }
    final Object? json;
    try {
      json = toEmbeddedJson(_plain(value));
    } on ArgumentError catch (e) {
      throw SpecYamlFormatException(
        'embedded value `$key` at `$path`: ${e.message}',
      );
    }
    final content = SpecEmbeddedContent.ofMeta(child.contentType);
    doc.setContent(
      path,
      writeEmbeddedYaml(json, schema: embeddedSchemaView(content, _schemas)),
    );
  }

  /// [v] with every YAML collection as a plain Dart list or map.
  static Object? _plain(Object? v) {
    if (v is List) return [for (final x in v) _plain(x)];
    if (v is Map) return {for (final e in v.entries) e.key: _plain(e.value)};
    return v;
  }

  void _loadList(SomMetaNode node, String path, Map items) {
    final anonymous = RegExp(
      '^${RegExp.escape(node.memberName ?? '')}-[0-9]+\$',
    );
    items.forEach((rawKey, value) {
      final key = '$rawKey';
      if (key == 'headline') {
        // The list container's own stored headline, not an item.
        doc.setHeadline(path, _scalarOf(value, '$path (headline)'));
        return;
      }
      if (key == 'codeSpec') {
        // The list container's own codeSpec mapping (codespecs_mapping.md
        // §9.2), not an item.
        doc.setCodeSpec(path, _scalarOf(value, '$path (codeSpec)'));
        return;
      }
      if (key == 'units') {
        // The list container's own generation units (SOM §11.2), not an item.
        doc.setUnits(path, _scalarOf(value, '$path (units)'));
        return;
      }
      if (key == 'changes') {
        // The list container's own heading change ids (SOM §11.2).
        doc.setChanges(path, _changesOf(value, path));
        return;
      }
      final itemPath = doc.addListItem(
        path,
        sectionId: anonymous.hasMatch(key) ? null : key,
      );
      final element = node.elementNode;
      if (element == null) {
        // Scalar list item: the value is the item itself — or a
        // `{headline: …, content: …}` mapping when it carries a stored
        // headline.
        if (value is Map) {
          _loadScalarWithMeta(itemPath, key, value);
          return;
        }
        if (value is List) {
          throw SpecYamlFormatException(
            'scalar list item `$key` at `$path` must hold a scalar',
          );
        }
        if (value != null) doc.setContent(itemPath, '$value');
        return;
      }
      if (value == null) return;
      if (value is! Map) {
        throw SpecYamlFormatException(
          'list item `$key` at `$path` must hold a mapping '
          '(use `{}` for an empty item)',
        );
      }
      loadMapping(element, itemPath, value);
    });
  }

  /// Loads a headline-/codeSpec-/units-extended scalar node (
  /// codespecs_mapping.md §9.2 + SOM §12.3 rule 6): a mapping holding only the
  /// literal keys `headline`, `codeSpec`, `units` and `content`.
  void _loadScalarWithMeta(String path, String key, Map value) {
    value.forEach((k, v) {
      final name = '$k';
      if (name == 'headline') {
        doc.setHeadline(path, _scalarOf(v, '$path (headline)'));
      } else if (name == 'codeSpec') {
        doc.setCodeSpec(path, _scalarOf(v, '$path (codeSpec)'));
      } else if (name == 'units') {
        doc.setUnits(path, _scalarOf(v, '$path (units)'));
      } else if (name == 'changes') {
        doc.setChanges(path, _changesOf(v, path));
      } else if (name == 'content') {
        doc.setContent(path, _scalarOf(v, '$path/content'));
      } else {
        throw SpecYamlFormatException(
          'scalar node `$key` at `$path` may only hold '
          '`headline`/`codeSpec`/`units`/`changes`/`content` keys when written '
          'as a mapping, '
          'found `$name`',
        );
      }
    });
  }

  /// The heading change ids of a `changes:` key (SOM §12.3 rule 6): a YAML
  /// list of scalars, each kept as written; a scalar is read as the text of a
  /// heading's `changes` value (the validator reports what is not a list of
  /// change items, `changesMalformed`). A mapping, or a list item that is
  /// not a scalar, does not read.
  List<String> _changesOf(Object? value, String path) {
    if (value == null) return const [];
    if (value is List) {
      return [for (final item in value) _scalarOf(item, '$path (changes)')];
    }
    final text = _scalarOf(value, '$path (changes)');
    return text.isEmpty ? const [] : text.split(',');
  }

  String _scalarOf(Object? value, String where) {
    if (value == null) return '';
    if (value is Map || value is List) {
      throw SpecYamlFormatException('expected a scalar value at `$where`');
    }
    return '$value';
  }
}

/// Whether [value] may be written as a plain one-line YAML scalar (SOM §12.5):
/// a strict YAML 1.2 parser reads `_v: <value>` (and `- <value>`) back as
/// exactly [value], and a YAML 1.1 parser does too. The rule, every part
/// needed by some reader:
///
/// - not empty, no line break, no control character (below U+0020, U+007F to
///   U+009F, U+FEFF, U+2028, U+2029), no space or tab at either end;
/// - not starting with an indicator — `?` `:` `,` `[` `]` `{` `}` `#` `&` `*`
///   `!` `|` `>` `'` `"` `%` `@` `` ` `` — nor with `-` followed by a space or
///   alone, nor with `---` or `...`;
/// - no `: `, no ` #`, not ending with `:`;
/// - not a YAML 1.1-only boolean word or sexagesimal number;
/// - a value the YAML 1.2 core schema reads as null, a bool or a number only
///   in a form every runtime prints back the same: `true`, `false`, a decimal
///   integer of up to 15 digits (not `-0`), or a decimal fraction with up to 15
///   significant digits, no trailing zero (but `x.0`), no exponent and not
///   below 0.000001 (`-0.0` excluded).
bool isPlainYamlScalar(String value) {
  if (value.isEmpty) return false;
  for (final c in value.runes) {
    if (c < 0x20 ||
        (c >= 0x7f && c <= 0x9f) ||
        c == 0xfeff ||
        c == 0x2028 ||
        c == 0x2029) {
      return false;
    }
  }
  final first = value[0];
  final last = value[value.length - 1];
  if (first == ' ' || last == ' ') return false;
  if (value.startsWith('---') || value.startsWith('...')) return false;
  if (first == '-') {
    if (value.length == 1 || value[1] == ' ') return false;
  } else if (_plainIndicators.contains(first)) {
    return false;
  }
  if (value.contains(': ') || value.contains(' #') || last == ':') {
    return false;
  }
  if (_yaml11Words.hasMatch(value) ||
      _yaml11SexagesimalIntRule.hasMatch(value) ||
      _yaml11SexagesimalFloatRule.hasMatch(value)) {
    return false;
  }
  if (_coreNull.hasMatch(value) ||
      _coreBool.hasMatch(value) ||
      _coreInt.hasMatch(value) ||
      _coreFloat.hasMatch(value)) {
    return _isCanonicalCoreScalar(value);
  }
  return true;
}

/// The indicators a plain scalar may not start with (`-` is handled apart).
const _plainIndicators = '?:,[]{}#&*!|>\'"%@`';

final RegExp _yaml11Words = RegExp(
  r'^(y|Y|yes|Yes|YES|n|N|no|No|NO|on|On|ON|off|Off|OFF)$',
);
final RegExp _yaml11SexagesimalIntRule = RegExp(
  r'^[-+]?[1-9][0-9_]*(:[0-5]?[0-9])+$',
);
final RegExp _yaml11SexagesimalFloatRule = RegExp(
  r'^[-+]?[0-9][0-9_]*(:[0-5]?[0-9])+\.[0-9_]*$',
);
final RegExp _coreNull = RegExp(r'^(~|null|Null|NULL)$');
final RegExp _coreBool = RegExp(r'^(true|True|TRUE|false|False|FALSE)$');
final RegExp _coreInt = RegExp(r'^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$');
final RegExp _coreFloat = RegExp(
  r'^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))$',
);
final RegExp _canonicalInt = RegExp(r'^-?(0|[1-9][0-9]{0,14})$');
final RegExp _canonicalFloat = RegExp(r'^-?(0|[1-9][0-9]*)\.([0-9]+)$');

/// Whether a value the YAML 1.2 core schema types (null, bool, number) is in a
/// form every runtime prints back identically (see [isPlainYamlScalar]).
bool _isCanonicalCoreScalar(String value) {
  if (value == 'true' || value == 'false') return true;
  if (value == '-0' || value == '-0.0') return false;
  if (_canonicalInt.hasMatch(value)) return true;
  final m = _canonicalFloat.firstMatch(value);
  if (m == null) return false;
  final whole = m[1]!;
  final fraction = m[2]!;
  if (fraction.length > 1 && fraction.endsWith('0')) return false;
  if (whole == '0') {
    if (fraction == '0') return true;
    final significant = fraction.replaceFirst(RegExp(r'^0+'), '');
    final leadingZeros = fraction.length - significant.length;
    return leadingZeros <= 5 && significant.length <= 15;
  }
  final digits = whole.length + (fraction == '0' ? 0 : fraction.length);
  return digits <= 15;
}
