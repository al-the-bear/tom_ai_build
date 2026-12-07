import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/schema/embedded_content_def.dart';
import 'bundled_schemas.g.dart';
import 'schema_loader.dart' show SchemaResolver;

/// A JSON Schema the registry found: its decoded object, the URI it is known
/// by (its `$id`, else the file it was read from) and where it came from.
class ResolvedJsonSchema {
  /// The decoded schema object.
  final Map<String, dynamic> schema;

  /// The URI the schema is known by: its `$id`, else the `file:` URI of the
  /// file it was read from. `$ref`s in it resolve against this URI.
  final Uri uri;

  /// Where it was found: a file path, or `bundled` / `registered`.
  final String source;

  /// Creates a resolved schema.
  const ResolvedJsonSchema({
    required this.schema,
    required this.uri,
    required this.source,
  });
}

/// Finds the JSON Schemas of embedded YAML sections (DocSpecs specification,
/// *Embedded YAML*, schema lookup). It never reads from the network.
///
/// A `schema:` value is resolved as follows:
///
/// 1. **A path** (no URI scheme) is read relative to the DocSpecs schema file
///    ([schemaFilePath]; the current folder when there is none).
/// 2. **A `$id`** is looked up, the first match winning:
///    1. the **workspace override**, `.tom/schemas/<id>/<version>/<id>.schema.json`
///       in the document's folder and every folder above it up to the Tom
///       root, nearest first: the `$id`'s last three path segments name the
///       file, and the file matches only when its own `$id` is the one asked
///       for;
///    2. the schemas a consumer added with [register];
///    3. the bundled copies ([bundledJsonSchemas]).
///
/// A `$ref` from one schema to another resolves through the same lookup
/// ([resourcesFor]); a `file:` reference is read from its file.
class JsonSchemaRegistry {
  /// The document whose sections are validated; its folder starts the
  /// workspace override search. `null` (a document read from a string) skips
  /// the override.
  final String? documentPath;

  /// The DocSpecs schema file; relative `schema:` paths are read from its
  /// folder.
  final String? schemaFilePath;

  final Map<String, ResolvedJsonSchema?> _cache = {};

  static final Map<String, Map<String, dynamic>> _registered = {};
  static final Map<String, Map<String, dynamic>> _bundledDecoded = {};

  /// Creates a registry for one document and its DocSpecs schema.
  JsonSchemaRegistry({this.documentPath, this.schemaFilePath});

  /// Adds [schema] (a decoded object or its JSON text) to every registry, by
  /// its `$id`, before the bundled copies: how a consumer such as the
  /// `tomspecs` binary brings schemas of its own. A later registration of
  /// the same `$id` replaces the earlier one. Throws an [ArgumentError] for a
  /// schema without a string `$id`.
  static void register(Object schema) {
    final decoded = schema is String ? jsonDecode(schema) : schema;
    if (decoded is! Map || decoded[r'$id'] is! String) {
      throw ArgumentError.value(
        schema,
        'schema',
        r'a JSON Schema object with a string $id',
      );
    }
    final map = Map<String, dynamic>.from(decoded);
    _registered[_withoutFragment(map[r'$id'] as String)] = map;
  }

  /// Removes the schema [id] that [register] added; `true` when there was one.
  static bool unregister(String id) =>
      _registered.remove(_withoutFragment(id)) != null;

  /// The `$id`s [register] added.
  static Iterable<String> get registeredIds => _registered.keys;

  /// The `$id`s of the bundled copies.
  static Iterable<String> get bundledIds => bundledJsonSchemas.keys;

  /// Resolves a `schema:` value ([EmbeddedContentDef.schema]): a `$id` by
  /// [lookupId], a path by reading the file. `null` when it is neither a
  /// readable path nor a known `$id`.
  ResolvedJsonSchema? resolve(String schemaValue) {
    final value = schemaValue.trim();
    if (EmbeddedContentDef.isSchemaId(value)) {
      final uri = Uri.tryParse(value);
      if (uri != null && uri.scheme == 'file') {
        return _readFile(uri.toFilePath());
      }
      return lookupId(value);
    }
    final base = schemaFilePath == null
        ? Directory.current.path
        : p.dirname(schemaFilePath!);
    return _readFile(p.normalize(p.join(base, value)));
  }

  /// The schema whose `$id` is [id], from the workspace override, the
  /// registered schemas or the bundled copies; `null` when none holds it.
  ResolvedJsonSchema? lookupId(String id) {
    final key = _withoutFragment(id);
    if (_cache.containsKey(key)) return _cache[key];
    return _cache[key] = _lookupIdUncached(key);
  }

  ResolvedJsonSchema? _lookupIdUncached(String id) {
    final relative = overrideRelativePath(id);
    if (relative != null) {
      for (final folder in overrideFolders()) {
        final file = p.joinAll([folder, ...relative.split('/')]);
        final found = _readFile(file);
        if (found != null &&
            _withoutFragment('${found.schema[r'$id']}') == id) {
          return found;
        }
      }
    }
    final registered = _registered[id];
    if (registered != null) {
      return ResolvedJsonSchema(
        schema: registered,
        uri: Uri.parse(id),
        source: 'registered',
      );
    }
    final bundledText = bundledJsonSchemas[id];
    if (bundledText != null) {
      final schema = _bundledDecoded[id] ??= Map<String, dynamic>.from(
        jsonDecode(bundledText) as Map,
      );
      return ResolvedJsonSchema(
        schema: schema,
        uri: Uri.parse(id),
        source: 'bundled',
      );
    }
    return null;
  }

  /// The folders whose `.tom/schemas/` the workspace override searches,
  /// nearest first: the document's folder and every folder above it up to
  /// the Tom root (the file system root when there is no Tom root).
  List<String> overrideFolders() {
    final document = documentPath;
    if (document == null || document.isEmpty) return const [];
    final start = p.normalize(p.absolute(p.dirname(document)));
    final root = SchemaResolver.findTomRoot(start);
    final folders = <String>[];
    var current = start;
    while (true) {
      folders.add(p.join(current, '.tom', 'schemas'));
      if (root != null && p.equals(current, root)) break;
      final parent = p.dirname(current);
      if (parent == current) break;
      current = parent;
    }
    return folders;
  }

  /// The path below `.tom/schemas/` of the schema [id]: the `$id`'s last
  /// three path segments, `<id>/<version>/<id>.schema.json`. `null` when the
  /// `$id` does not end that way.
  static String? overrideRelativePath(String id) {
    final uri = Uri.tryParse(_withoutFragment(id));
    if (uri == null) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 3) return null;
    final last = segments.sublist(segments.length - 3);
    if (last[2] != '${last[0]}.schema.json') return null;
    return last.join('/');
  }

  /// Every schema [root] (known by [rootUri]) reaches through `$ref`, by
  /// URI, transitively; what a JSON Schema validator needs to resolve them
  /// offline. A reference the registry cannot find is left out, so the
  /// validator reports it.
  Map<Uri, Map<String, dynamic>> resourcesFor(
    Map<String, dynamic> root,
    Uri rootUri,
  ) {
    final resources = <Uri, Map<String, dynamic>>{};
    final pending = <(Map<String, dynamic>, Uri)>[(root, rootUri)];
    final seen = <String>{_withoutFragment('$rootUri')};
    while (pending.isNotEmpty) {
      final (schema, base) = pending.removeLast();
      for (final ref in _references(schema, base)) {
        final key = _withoutFragment('$ref');
        if (!seen.add(key) || _isMetaSchema(key)) continue;
        final found = ref.scheme == 'file'
            ? _readFile(Uri.parse(key).toFilePath())
            : lookupId(key);
        if (found == null) continue;
        resources[Uri.parse(key)] = found.schema;
        pending.add((found.schema, Uri.parse(key)));
      }
    }
    return resources;
  }

  /// The absolute targets of the `$ref`s in [schema], resolved against the
  /// nearest enclosing `$id` (starting with [base]); same-document
  /// references (`#/...`) are left out.
  static List<Uri> _references(Object? schema, Uri base) {
    final found = <Uri>[];
    void walk(Object? node, Uri currentBase) {
      if (node is Map) {
        var nodeBase = currentBase;
        final id = node[r'$id'];
        if (id is String) {
          final parsed = Uri.tryParse(id);
          if (parsed != null) nodeBase = currentBase.resolveUri(parsed);
        }
        final ref = node[r'$ref'];
        if (ref is String && !ref.startsWith('#')) {
          final parsed = Uri.tryParse(ref);
          if (parsed != null) found.add(nodeBase.resolveUri(parsed));
        }
        for (final entry in node.entries) {
          // `enum` and `const` hold data, not schemas.
          if (entry.key == 'enum' || entry.key == 'const') continue;
          walk(entry.value, nodeBase);
        }
      } else if (node is List) {
        for (final item in node) {
          walk(item, currentBase);
        }
      }
    }

    walk(schema, base);
    return found;
  }

  /// The JSON Schema meta-schemas, which a validator knows itself.
  static bool _isMetaSchema(String uri) =>
      uri.startsWith('http://json-schema.org/') ||
      uri.startsWith('https://json-schema.org/');

  ResolvedJsonSchema? _readFile(String filePath) {
    final normalized = p.normalize(p.absolute(filePath));
    final cacheKey = 'file:$normalized';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey];
    ResolvedJsonSchema? result;
    final file = File(normalized);
    if (file.existsSync()) {
      try {
        final decoded = jsonDecode(file.readAsStringSync());
        if (decoded is Map) {
          final schema = Map<String, dynamic>.from(decoded);
          final id = schema[r'$id'];
          result = ResolvedJsonSchema(
            schema: schema,
            uri: id is String
                ? Uri.parse(_withoutFragment(id))
                : Uri.file(normalized),
            source: normalized,
          );
        }
      } on FormatException {
        result = null;
      } on FileSystemException {
        result = null;
      }
    }
    return _cache[cacheKey] = result;
  }

  static String _withoutFragment(String uri) {
    final hash = uri.indexOf('#');
    return hash < 0 ? uri : uri.substring(0, hash);
  }
}
