/// What the commands of one `tomspecs` call load, shared between them: the
/// documents decoded (by their text), the root each document's text names,
/// the meta trees and the DocSpecs schemas.
///
/// The cache lives for one call: `runTomspecs` runs its commands inside
/// [SpecLoadCache.run], and the loaders here use the call's cache when there
/// is one ([SpecLoadCache.current]); outside a call they load as before. A
/// document is found by its tree and its exact text, which every command
/// reads again: a file an earlier command wrote has another text and is
/// decoded again — a write invalidates by itself, and nothing a call keeps
/// outlives it.
/// Every hit hands out its own copy of the document (from a snapshot,
/// [SpecDocument.captureState]), so a command that changes a document in
/// memory changes nothing the next command reads.
library;

import 'dart:async';
import 'dart:collection';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_schemas.dart';
import 'package:yaml/yaml.dart';

/// How often the call's loaders loaded and how often the cache served.
class SpecLoadStats {
  /// Documents decoded.
  int decodes = 0;

  /// Documents served from the cache (a copy each).
  int decodeHits = 0;

  /// Roots read from a document's text.
  int rootReads = 0;

  /// Roots served from the cache.
  int rootHits = 0;

  /// Meta trees built.
  int trees = 0;

  /// DocSpecs schemas parsed.
  int schemas = 0;

  @override
  String toString() =>
      'decoded $decodes (served $decodeHits), roots read $rootReads '
      '(served $rootHits), trees $trees, schemas $schemas';
}

class _Decoded {
  _Decoded(this.text, this.state, this.review, this.modelVersion);
  final String text;
  final SpecDocumentState state;
  final Map<dynamic, dynamic>? review;
  final String? modelVersion;
}

/// The per-call cache of what `tomspecs` commands load.
class SpecLoadCache {
  static const _zoneKey = #tomspecsSpecLoadCache;

  /// The cache of the running call, or null outside one.
  static SpecLoadCache? get current => Zone.current[_zoneKey] as SpecLoadCache?;

  /// Runs [body] with [cache] (a new one by default) as the call's cache.
  static Future<T> run<T>(Future<T> Function() body, [SpecLoadCache? cache]) =>
      runZoned(body, zoneValues: {_zoneKey: cache ?? SpecLoadCache()});

  /// What was loaded and served so far.
  final SpecLoadStats stats = SpecLoadStats();

  final Map<String, SomMetaTree> _trees = {};
  final Map<String, DocSpecsSchema> _schemas = {};
  // A document's text → the root type it names.
  final Map<String, String> _roots = {};
  // Per tree, per text length, the decoded documents of that length.
  final Map<SomMetaTree, Map<int, List<_Decoded>>> _decoded =
      LinkedHashMap.identity();

  /// The meta tree of [rootType].
  SomMetaTree tree(String rootType) => _trees.putIfAbsent(rootType, () {
    stats.trees++;
    return buildSomMetaTree(somSpecModel, rootType: rootType);
  });

  /// The DocSpecs schema [id].
  DocSpecsSchema schema(String id) => _schemas.putIfAbsent(id, () {
    stats.schemas++;
    return somDocSpecsSchema(id);
  });

  /// The root type the YAML [text] names, read by [read] once per text.
  String rootType(String text, String Function() read) {
    final known = _roots[text];
    if (known != null) {
      stats.rootHits++;
      return known;
    }
    stats.rootReads++;
    final type = read();
    _roots[text] = type;
    return type;
  }

  /// [text] decoded against [tree]: decoded once, a copy on every later
  /// call. A failure is not kept: it throws again.
  SpecYamlContents decode(String text, SomMetaTree tree) {
    final byLength = _decoded.putIfAbsent(tree, () => {});
    final same = byLength[text.length];
    if (same != null) {
      for (final d in same) {
        if (d.text == text) {
          stats.decodeHits++;
          return SpecYamlContents(
            document: SpecDocument()
              ..modelVersion = d.modelVersion
              ..restoreState(d.state),
            review: d.review,
            modelVersion: d.modelVersion,
          );
        }
      }
    }
    stats.decodes++;
    final contents = SpecDocumentYaml.decodeParsed(
      parseSpecYamlText(text),
      tree,
    );
    (byLength[text.length] ??= []).add(
      _Decoded(
        text,
        contents.document.captureState(),
        contents.review,
        contents.modelVersion,
      ),
    );
    return contents;
  }
}

/// The meta tree of [rootType], from the call's cache when there is one.
SomMetaTree specMetaTree(String rootType) =>
    SpecLoadCache.current?.tree(rootType) ??
    buildSomMetaTree(somSpecModel, rootType: rootType);

/// The meta tree of [rootType] in [model]: the call's for the SOM's model.
SomMetaTree specMetaTreeOf(SpecModel model, String rootType) =>
    identical(model, somSpecModel)
    ? specMetaTree(rootType)
    : buildSomMetaTree(model, rootType: rootType);

/// The DocSpecs schema [id], from the call's cache when there is one.
DocSpecsSchema specDocSpecsSchema(String id) =>
    SpecLoadCache.current?.schema(id) ?? somDocSpecsSchema(id);

/// [text] decoded against [tree] ([SpecDocumentYaml.decode]), from the
/// call's cache when there is one.
SpecYamlContents decodeSpecYaml(String text, SomMetaTree tree) =>
    SpecLoadCache.current?.decode(text, tree) ??
    SpecDocumentYaml.decodeParsed(parseSpecYamlText(text), tree);

/// The text [parseSpecYamlText] parsed last, with its YAML node.
(String, Object?)? _lastParse;

/// [text] parsed as YAML (null for a blank text), as
/// [SpecDocumentYaml.decode] parses it. The last text's node is kept, so a
/// document whose root was told from its parse decodes without parsing again;
/// a YAML node is never changed, so the two share it. A failure is not kept.
Object? parseSpecYamlText(String text) {
  final last = _lastParse;
  if (last != null && last.$1 == text) return last.$2;
  final node = text.trim().isEmpty ? null : loadYaml(text);
  _lastParse = (text, node);
  return node;
}

/// [text] as a document of [tree] ([SpecDocument.fromYaml]: bound to its
/// embedded schemas), from the call's cache when there is one.
SpecDocument specDocumentFromYaml(String text, SomMetaTree tree) {
  final doc = decodeSpecYaml(text, tree).document;
  if (SpecEmbeddedBinding.treeHasEmbedded(tree)) {
    doc.embeddedBinding = SpecEmbeddedBinding.ofTree(tree);
  }
  return doc;
}
