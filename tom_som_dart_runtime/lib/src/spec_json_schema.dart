/// The JSON Schemas of embedded sections (SOM §11.3 rule 7): where a schema
/// is found ([SpecSchemaResolver]), a checker of the keywords the bundled
/// schemas use ([SpecJsonSchemaChecker]), and the key order a schema declares
/// ([SpecSchemaView]), which the canonical writing follows.
///
/// No dependency: the checker is hand-written, and the TypeScript runtime
/// ports it line for line, so the conformance cases decide both.
///
/// **Versions.** A schema's version is part of its `$id`
/// (`…/schemas/<id>/<version>/<id>.schema.json`), so an older or newer
/// version of a schema is simply another `$id`: it is resolved like any
/// other, and found when an override folder or the bundled copies hold it.
library;

import 'dart:convert';
import 'dart:io';

import 'spec_bundled_schemas.g.dart';

/// A JSON Schema [SpecSchemaResolver] found.
class SpecResolvedSchema {
  /// The decoded schema: a JSON object (`Map<String, Object?>`) or a boolean
  /// schema.
  final Object? schema;

  /// The URI the schema is known by: its `$id` (without a fragment), else the
  /// `file:` URI of the file it was read from. A `$ref` in it resolves
  /// against this URI.
  final String uri;

  /// Where it was found: `override` (an override folder), `bundled` (the
  /// copies bundled with the runtime) or `path` (a file named by path).
  final String source;

  /// The file it was read from; `null` for a bundled copy.
  final String? file;

  /// Creates a resolved schema.
  const SpecResolvedSchema({
    required this.schema,
    required this.uri,
    required this.source,
    this.file,
  });
}

/// Finds the JSON Schemas of embedded sections. It never reads from the
/// network.
///
/// A `schema` value is resolved as follows:
///
/// 1. **A `$id`** (a value with a URI scheme of two or more letters,
///    [isSchemaId]) is looked up, the first match winning:
///    1. in each of [overrideDirs], in order, the published layout
///       `<dir>/<id>/<version>/<id>.schema.json` — the `$id`'s last three
///       path segments name the file ([overrideRelativePath]), and the file
///       matches only when its own `$id` is the one asked for;
///    2. in the bundled copies ([specBundledJsonSchemas]), by `$id`.
///
///    A `file:` URI is read from its file.
/// 2. **A path** is read relative to [baseDir] (the DocSpecs schema file's
///    folder; the current folder when none is given).
///
/// A `$ref` to another schema resolves through the same lookup.
class SpecSchemaResolver {
  /// The folders searched for a `$id` before the bundled copies, in order.
  final List<String> overrideDirs;

  /// The folder a relative schema path is read from (the DocSpecs schema
  /// file's folder); `null` reads it from the current folder.
  final String? baseDir;

  /// The bundled copies, `$id` → JSON text.
  final Map<String, String> bundled;

  final Map<String, SpecResolvedSchema?> _cache = {};

  /// Creates a resolver. [bundled] defaults to [specBundledJsonSchemas]; pass
  /// an empty map to resolve from the override folders and paths alone.
  SpecSchemaResolver({
    this.overrideDirs = const [],
    this.baseDir,
    Map<String, String>? bundled,
  }) : bundled = bundled ?? specBundledJsonSchemas;

  /// The `$id`s of the bundled copies.
  static Iterable<String> get bundledIds => specBundledJsonSchemas.keys;

  /// Whether a `schema` value is a `$id`: a URI with a scheme of two or more
  /// letters (so a Windows drive letter `C:` stays a path).
  static bool isSchemaId(String value) => _scheme.hasMatch(value);

  static final RegExp _scheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]+:');

  /// The path below an override folder of the schema [id]: its last three
  /// path segments, `<id>/<version>/<id>.schema.json`. `null` when the `$id`
  /// does not end that way.
  static String? overrideRelativePath(String id) {
    final uri = Uri.tryParse(withoutFragment(id));
    if (uri == null) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 3) return null;
    final last = segments.sublist(segments.length - 3);
    if (last[2] != '${last[0]}.schema.json') return null;
    return last.join('/');
  }

  /// [uri] without its fragment.
  static String withoutFragment(String uri) {
    final hash = uri.indexOf('#');
    return hash < 0 ? uri : uri.substring(0, hash);
  }

  /// Resolves a `schema` value: a `$id` by [lookupId], a path by reading the
  /// file. `null` when it is neither a readable path nor a known `$id`.
  SpecResolvedSchema? resolve(String schemaValue) {
    final value = schemaValue.trim();
    if (isSchemaId(value)) {
      final uri = Uri.tryParse(value);
      if (uri != null && uri.scheme == 'file') {
        return readFile(uri.toFilePath(), source: 'path');
      }
      return lookupId(value);
    }
    final base = baseDir ?? Directory.current.path;
    return readFile(
      value.startsWith('/') ? value : '$base/$value',
      source: 'path',
    );
  }

  /// The schema whose `$id` is [id] (a fragment is ignored), from the
  /// override folders or the bundled copies; `null` when none holds it.
  SpecResolvedSchema? lookupId(String id) {
    final key = withoutFragment(id);
    if (_cache.containsKey('id:$key')) return _cache['id:$key'];
    return _cache['id:$key'] = _lookupIdUncached(key);
  }

  SpecResolvedSchema? _lookupIdUncached(String id) {
    final relative = overrideRelativePath(id);
    if (relative != null) {
      for (final dir in overrideDirs) {
        final found = readFile('$dir/$relative', source: 'override');
        final schema = found?.schema;
        if (schema is Map && schema[r'$id'] is String) {
          if (withoutFragment(schema[r'$id'] as String) == id) return found;
        }
      }
    }
    final text = bundled[id];
    if (text == null) return null;
    final decoded = _decode(text);
    if (decoded == null) return null;
    return SpecResolvedSchema(schema: decoded, uri: id, source: 'bundled');
  }

  /// The schema in the file [path], known by its `$id` when it has one, else
  /// by the file's URI; `null` when the file is missing or no JSON object or
  /// boolean.
  SpecResolvedSchema? readFile(String path, {String source = 'path'}) {
    final file = File(path);
    final absolute = file.absolute.path;
    final key = 'file:$source:$absolute';
    if (_cache.containsKey(key)) return _cache[key];
    SpecResolvedSchema? result;
    try {
      if (file.existsSync()) {
        final decoded = _decode(file.readAsStringSync());
        if (decoded != null) {
          final id = decoded is Map ? decoded[r'$id'] : null;
          result = SpecResolvedSchema(
            schema: decoded,
            uri: id is String
                ? withoutFragment(id)
                : Uri.file(absolute).toString(),
            source: source,
            file: absolute,
          );
        }
      }
    } on FileSystemException {
      result = null;
    }
    return _cache[key] = result;
  }

  static Object? _decode(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map || decoded is bool) return decoded;
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// One schema error: the instance's JSON Pointer ([pointer], `''` the root,
/// `/0/provider`), its JSON path ([path], `$`, `$[0].provider`) and the
/// message.
class SpecJsonSchemaError {
  /// The JSON Pointer of the instance node the error is about.
  final String pointer;

  /// The DocSpecs JSON path of the same node ([specJsonPath]).
  final String path;

  /// What is wrong, in the checker's words.
  final String message;

  /// Creates an error.
  const SpecJsonSchemaError(this.pointer, this.path, this.message);

  @override
  String toString() => '$path: $message';
}

/// A schema keyword the checker met but does not support. Reported, never
/// silently ignored (`embeddedSchemaUnsupported`).
class SpecJsonSchemaUnsupported {
  /// The keyword (`patternProperties`), or `format: <name>`, or `items` for
  /// the array form of `items`, or `pattern` for a pattern the regular
  /// expression engine cannot read.
  final String keyword;

  /// Where it stands: the schema it was reached by (the value named, else
  /// its `$id`), `#`, and the JSON Pointer into that schema.
  final String location;

  /// Creates an unsupported-keyword record.
  const SpecJsonSchemaUnsupported(this.keyword, this.location);

  /// The finding's message.
  String get message =>
      'the schema keyword "$keyword" is not supported (at $location)';
}

/// The result of [SpecJsonSchemaChecker.check].
class SpecJsonSchemaResult {
  /// The schema errors, in the checker's order (see [SpecJsonSchemaChecker]).
  final List<SpecJsonSchemaError> errors;

  /// The unsupported keywords met, in the order met, each once.
  final List<SpecJsonSchemaUnsupported> unsupported;

  /// Creates a result.
  const SpecJsonSchemaResult(this.errors, this.unsupported);

  /// Whether the value passed (unsupported keywords aside).
  bool get passed => errors.isEmpty;
}

/// One schema as the checker walks it: the resource it belongs to and the
/// node at a JSON Pointer of that resource.
class _Loc {
  final _Resource res;
  final Object? node;
  final String pointer;

  const _Loc(this.res, this.node, this.pointer);

  _Loc at(String key, Object? node) =>
      _Loc(res, node, '$pointer/${_escapePointer(key)}');
}

/// One schema document: its root, the URI its `$ref`s resolve against, the
/// name it is shown by in a finding, and whether it is draft-07 (where
/// `$ref` stands alone).
class _Resource {
  final Object? root;
  final String uri;
  final String display;
  final bool draft07;

  _Resource(this.root, this.uri, this.display)
    : draft07 = root is Map && '${root[r'$schema']}'.contains('draft-07');
}

/// Checks a JSON value against a JSON Schema, supporting exactly the keywords
/// the bundled schemas use:
///
/// - applicators and references: `$ref` (within a schema, `#/…` JSON
///   Pointers, and to another schema by `$id` or path, with a fragment),
///   `allOf`, `anyOf`, `oneOf`, `if` / `then` / `else`, `properties`,
///   `additionalProperties` (boolean or schema), `propertyNames`, `items` (a
///   schema), `contains`;
/// - assertions: `type` (a name or a list; `integer` is a number without a
///   fraction), `enum`, `const`, `minLength` (Unicode code points),
///   `pattern` (ECMAScript, read as a Unicode regular expression, searched
///   anywhere in the string), `format` (`date`: `YYYY-MM-DD`, a real calendar
///   date; `uri`: a scheme, `:`, and no whitespace), `minimum`, `maximum`,
///   `minItems`, `uniqueItems`, `minProperties`, `required`;
/// - annotations, ignored by design: `$schema`, `$id`, `title`,
///   `description`, `$defs`, `default`, `examples`, `$comment`.
///
/// Every other keyword is reported as unsupported
/// ([SpecJsonSchemaResult.unsupported]) where the check meets it, and so is
/// another `format` and the array form of `items`. A schema whose `$schema`
/// names draft-07 reads a `$ref` as replacing its siblings; every other
/// schema applies them beside it (2020-12). A `$id` below a schema's root is
/// an annotation, not a new base URI.
///
/// **The order of the errors** is part of the cross-runtime contract. At one
/// schema: `$ref`; `type`; `enum`; `const`; for a string `minLength`,
/// `pattern`, `format`; for a number `minimum`, `maximum`; for an array
/// `minItems`, `uniqueItems`, `items` (item by item), `contains`; for an
/// object `required` (in the schema's order), `minProperties`, then each of
/// the value's keys in the value's order — its `properties` schema, else
/// `additionalProperties` — then `propertyNames` key by key; then `allOf`
/// member by member, `anyOf`, `oneOf`, `if` / `then` / `else`. `anyOf` and
/// `oneOf` report one error of their own, never their branches' errors.
class SpecJsonSchemaChecker {
  /// Where `$ref`s to other schemas are found.
  final SpecSchemaResolver resolver;

  final Map<String, _Resource?> _resources = {};
  final List<SpecJsonSchemaUnsupported> _unsupported = [];
  final Set<String> _unsupportedSeen = {};

  /// Creates a checker that follows `$ref`s through [resolver].
  SpecJsonSchemaChecker(this.resolver);

  /// The keywords the checker evaluates.
  static const supportedKeywords = {
    r'$ref',
    'type',
    'enum',
    'const',
    'minLength',
    'pattern',
    'format',
    'minimum',
    'maximum',
    'minItems',
    'uniqueItems',
    'items',
    'contains',
    'required',
    'minProperties',
    'properties',
    'additionalProperties',
    'propertyNames',
    'allOf',
    'anyOf',
    'oneOf',
    'if',
    'then',
    'else',
  };

  /// The annotation keywords, ignored by design.
  static const annotationKeywords = {
    r'$schema',
    r'$id',
    'title',
    'description',
    r'$defs',
    'default',
    'examples',
    r'$comment',
    // The media type of a string's content: `text/markdown` marks a prose
    // field, which takes release change marks (SOM §11.9.3; TD-20).
    'contentMediaType',
  };

  /// The formats `format` checks.
  static const supportedFormats = {'date', 'uri'};

  /// The first `$ref` reachable from [root] (transitively, through the other
  /// schemas it names) that resolves to no schema, as a message naming it;
  /// `null` when every one resolves. [name] is the `schema` value [root] was
  /// found by.
  String? missingReference(SpecResolvedSchema root, String name) {
    final start = _resource(root, name);
    final pending = <_Resource>[start];
    final seen = <String>{start.uri};
    while (pending.isNotEmpty) {
      final res = pending.removeAt(0);
      for (final ref in _references(res.root)) {
        final target = _resolveRef(res, ref);
        if (target == null) {
          return 'the schema $name refers to $ref, which is neither a '
              'readable path nor a known \$id';
        }
        if (seen.add(target.res.uri)) pending.add(target.res);
      }
    }
    return null;
  }

  /// Checks [instance] against [root] (found by the `schema` value [name]).
  SpecJsonSchemaResult check(
    Object? instance,
    SpecResolvedSchema root,
    String name,
  ) {
    _unsupported.clear();
    _unsupportedSeen.clear();
    final res = _resource(root, name);
    final errors = <SpecJsonSchemaError>[];
    _validate(_Loc(res, res.root, ''), instance, '', instance, errors);
    return SpecJsonSchemaResult(errors, List.of(_unsupported));
  }

  _Resource _resource(SpecResolvedSchema schema, String name) =>
      _resources.putIfAbsent(
        'root:${schema.uri}',
        () => _Resource(schema.schema, schema.uri, name),
      )!;

  /// The `$ref` strings of [node] (every object at any depth; `enum` and
  /// `const` hold data and are skipped), in document order.
  static List<String> _references(Object? node) {
    final out = <String>[];
    void walk(Object? n) {
      if (n is Map) {
        final ref = n[r'$ref'];
        if (ref is String) out.add(ref);
        for (final e in n.entries) {
          if (e.key == 'enum' || e.key == 'const') continue;
          walk(e.value);
        }
      } else if (n is List) {
        n.forEach(walk);
      }
    }

    walk(node);
    return out;
  }

  /// The schema a `$ref` [ref] in [from] names, or `null` when its document
  /// or its fragment resolves to nothing (or the fragment is an anchor).
  _Loc? _resolveRef(_Resource from, String ref) {
    final hash = ref.indexOf('#');
    final docPart = hash < 0 ? ref : ref.substring(0, hash);
    final fragment = hash < 0 ? '' : ref.substring(hash + 1);
    _Resource? res;
    if (docPart.isEmpty) {
      res = from;
    } else {
      final base = Uri.tryParse(from.uri);
      final target = Uri.tryParse(docPart);
      if (target == null) return null;
      final absolute = SpecSchemaResolver.withoutFragment(
        (base == null ? target : base.resolveUri(target)).toString(),
      );
      res = _resources.putIfAbsent(absolute, () {
        final uri = Uri.parse(absolute);
        final found = uri.scheme == 'file'
            ? resolver.readFile(uri.toFilePath())
            : resolver.lookupId(absolute);
        return found == null
            ? null
            : _Resource(found.schema, found.uri, absolute);
      });
      if (res == null) return null;
    }
    if (fragment.isEmpty) return _Loc(res, res.root, '');
    if (!fragment.startsWith('/')) return null;
    Object? node = res.root;
    var pointer = '';
    for (final raw in fragment.substring(1).split('/')) {
      final key = Uri.decodeComponent(
        raw.replaceAll('~1', '/').replaceAll('~0', '~'),
      );
      pointer = '$pointer/${_escapePointer(key)}';
      if (node is Map && node.containsKey(key)) {
        node = node[key];
      } else if (node is List && int.tryParse(key) != null) {
        final i = int.parse(key);
        if (i < 0 || i >= node.length) return null;
        node = node[i];
      } else {
        return null;
      }
    }
    return _Loc(res, node, pointer);
  }

  void _unsupportedAt(_Loc loc, String keyword) {
    final location = '${loc.res.display}#${loc.pointer}';
    if (_unsupportedSeen.add('$location $keyword')) {
      _unsupported.add(SpecJsonSchemaUnsupported(keyword, location));
    }
  }

  /// Whether [instance] passes [loc] (errors discarded).
  bool _passes(_Loc loc, Object? instance, String pointer, Object? root) {
    final errors = <SpecJsonSchemaError>[];
    _validate(loc, instance, pointer, root, errors);
    return errors.isEmpty;
  }

  void _validate(
    _Loc loc,
    Object? instance,
    String pointer,
    Object? root,
    List<SpecJsonSchemaError> errors,
  ) {
    final schema = loc.node;
    void error(String message, [String? at]) {
      final p = at ?? pointer;
      errors.add(SpecJsonSchemaError(p, specJsonPath(p, root), message));
    }

    if (schema is bool) {
      if (!schema) error('No value is allowed by this false schema.');
      return;
    }
    if (schema is! Map) return;

    final ref = schema[r'$ref'];
    final refOnly = ref is String && loc.res.draft07;
    if (!refOnly) {
      for (final key in schema.keys) {
        final k = '$key';
        if (!supportedKeywords.contains(k) && !annotationKeywords.contains(k)) {
          _unsupportedAt(loc, k);
        }
      }
    }
    if (ref is String) {
      final target = _resolveRef(loc.res, ref);
      if (target != null) _validate(target, instance, pointer, root, errors);
      if (refOnly) return;
    }

    // type
    final type = schema['type'];
    if (type != null) {
      final types = type is List ? type.map((t) => '$t').toList() : ['$type'];
      if (!types.any((t) => _isType(instance, t))) {
        error(
          'Expected ${types.join(' or ')}; received ${_typeName(instance)}.',
        );
      }
    }
    // enum, const
    final enumValues = schema['enum'];
    if (enumValues is List && !enumValues.any((e) => _equal(e, instance))) {
      error('Value must be one of ${_json(enumValues)}.');
    }
    if (schema.containsKey('const') && !_equal(schema['const'], instance)) {
      error('Value must equal ${_json(schema['const'])}.');
    }
    // strings
    if (instance is String) {
      final minLength = schema['minLength'];
      if (minLength is num) {
        final length = instance.runes.length;
        if (length < minLength) {
          error(
            'Text must contain at least ${_number(minLength)} '
            '${minLength == 1 ? 'Unicode character' : 'Unicode characters'}; '
            'received $length.',
          );
        }
      }
      final pattern = schema['pattern'];
      if (pattern is String) {
        RegExp? re;
        try {
          re = RegExp(pattern, unicode: true);
        } on FormatException {
          _unsupportedAt(loc.at('pattern', pattern), 'pattern');
        }
        if (re != null && !re.hasMatch(instance)) {
          error('Text must match the pattern ${_json(pattern)}.');
        }
      }
      final format = schema['format'];
      if (format is String) {
        if (!supportedFormats.contains(format)) {
          _unsupportedAt(loc, 'format: $format');
        } else if (!_formatHolds(format, instance)) {
          error('Text must be a valid ${_json(format)} value.');
        }
      }
    } else if (schema['format'] is String &&
        !supportedFormats.contains(schema['format'])) {
      _unsupportedAt(loc, 'format: ${schema['format']}');
    }
    // numbers
    if (instance is num) {
      final minimum = schema['minimum'];
      if (minimum is num && instance < minimum) {
        error(
          'Number must be at least ${_number(minimum)}; '
          'received ${_number(instance)}.',
        );
      }
      final maximum = schema['maximum'];
      if (maximum is num && instance > maximum) {
        error(
          'Number must be at most ${_number(maximum)}; '
          'received ${_number(instance)}.',
        );
      }
    }
    // arrays
    if (instance is List) {
      final minItems = schema['minItems'];
      if (minItems is num && instance.length < minItems) {
        error(
          'Array must contain at least ${_number(minItems)} '
          '${minItems == 1 ? 'item' : 'items'}; received ${instance.length}.',
        );
      }
      if (schema['uniqueItems'] == true) {
        outer:
        for (var i = 0; i < instance.length; i++) {
          for (var j = i + 1; j < instance.length; j++) {
            if (_equal(instance[i], instance[j])) {
              error(
                'Array items must be unique; indexes $i and $j contain '
                'equal values.',
              );
              break outer;
            }
          }
        }
      }
      final items = schema['items'];
      if (items is List) {
        _unsupportedAt(loc, 'items');
      } else if (items is Map || items is bool) {
        for (var i = 0; i < instance.length; i++) {
          _validate(
            loc.at('items', items),
            instance[i],
            '$pointer/$i',
            root,
            errors,
          );
        }
      }
      final contains = schema['contains'];
      if (contains is Map || contains is bool) {
        final at = loc.at('contains', contains);
        var matches = 0;
        for (var i = 0; i < instance.length; i++) {
          if (_passes(at, instance[i], '$pointer/$i', root)) matches++;
        }
        if (matches == 0) {
          error(
            'Array must contain at least 1 item matching the "contains" '
            'schema; 0 matched.',
          );
        }
      }
    }
    // objects
    if (instance is Map) {
      final required = schema['required'];
      if (required is List) {
        for (final name in required) {
          if (!instance.containsKey(name)) {
            error('Property ${_json(name)} is required.');
          }
        }
      }
      final minProperties = schema['minProperties'];
      if (minProperties is num && instance.length < minProperties) {
        error(
          'Object must contain at least ${_number(minProperties)} '
          '${minProperties == 1 ? 'property' : 'properties'}; '
          'received ${instance.length}.',
        );
      }
      final properties = schema['properties'];
      final additional = schema['additionalProperties'];
      for (final entry in instance.entries) {
        final key = '${entry.key}';
        final childPointer = '$pointer/${_escapePointer(key)}';
        if (properties is Map && properties.containsKey(key)) {
          _validate(
            loc.at('properties', properties).at(key, properties[key]),
            entry.value,
            childPointer,
            root,
            errors,
          );
        } else if (additional == false) {
          error('Additional property ${_json(key)} is not allowed.');
        } else if (additional is Map) {
          _validate(
            loc.at('additionalProperties', additional),
            entry.value,
            childPointer,
            root,
            errors,
          );
        }
      }
      final propertyNames = schema['propertyNames'];
      if (propertyNames is Map || propertyNames is bool) {
        for (final key in instance.keys) {
          final nameErrors = <SpecJsonSchemaError>[];
          _validate(
            loc.at('propertyNames', propertyNames),
            '$key',
            pointer,
            root,
            nameErrors,
          );
          for (final e in nameErrors) {
            error('Property name ${_json('$key')}: ${e.message}');
          }
        }
      }
    }
    // combinators
    final allOf = schema['allOf'];
    if (allOf is List) {
      final at = loc.at('allOf', allOf);
      for (var i = 0; i < allOf.length; i++) {
        _validate(at.at('$i', allOf[i]), instance, pointer, root, errors);
      }
    }
    final anyOf = schema['anyOf'];
    if (anyOf is List) {
      final at = loc.at('anyOf', anyOf);
      var any = false;
      for (var i = 0; i < anyOf.length; i++) {
        if (_passes(at.at('$i', anyOf[i]), instance, pointer, root)) {
          any = true;
        }
      }
      if (!any) {
        error(
          'Value must match at least one of ${anyOf.length} schemas; '
          'none matched.',
        );
      }
    }
    final oneOf = schema['oneOf'];
    if (oneOf is List) {
      final at = loc.at('oneOf', oneOf);
      var matches = 0;
      for (var i = 0; i < oneOf.length; i++) {
        if (_passes(at.at('$i', oneOf[i]), instance, pointer, root)) {
          matches++;
        }
      }
      if (matches != 1) {
        error(
          'Value must match exactly one of ${oneOf.length} schemas; '
          '${matches == 0 ? 'none matched' : 'more than one matched'}.',
        );
      }
    }
    final ifSchema = schema['if'];
    if (ifSchema is Map || ifSchema is bool) {
      final branch = _passes(loc.at('if', ifSchema), instance, pointer, root)
          ? 'then'
          : 'else';
      final next = schema[branch];
      if (next is Map || next is bool) {
        _validate(loc.at(branch, next), instance, pointer, root, errors);
      }
    }
  }

  static bool _isType(Object? v, String type) => switch (type) {
    'null' => v == null,
    'boolean' => v is bool,
    'string' => v is String,
    'array' => v is List,
    'object' => v is Map,
    'number' => v is num,
    'integer' => _isInteger(v),
    _ => false,
  };

  static bool _isInteger(Object? v) =>
      v is int || (v is double && v.isFinite && v == v.truncateToDouble());

  /// The JSON type name of [v] (`integer` for a number without a fraction).
  static String _typeName(Object? v) => switch (v) {
    null => 'null',
    bool() => 'boolean',
    String() => 'string',
    List() => 'array',
    Map() => 'object',
    num() => _isInteger(v) ? 'integer' : 'number',
    _ => 'value',
  };

  static bool _formatHolds(String format, String value) {
    switch (format) {
      case 'date':
        final m = _date.firstMatch(value);
        if (m == null) return false;
        final year = int.parse(m[1]!);
        final month = int.parse(m[2]!);
        final day = int.parse(m[3]!);
        if (month < 1 || month > 12 || day < 1) return false;
        const days = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
        final leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
        final max = month == 2 && leap ? 29 : days[month - 1];
        return day <= max;
      case 'uri':
        return _uri.hasMatch(value);
      default:
        return true;
    }
  }

  static final RegExp _date = RegExp(r'^([0-9]{4})-([0-9]{2})-([0-9]{2})$');
  static final RegExp _uri = RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]*:[^\s]*$');

  /// JSON equality: numbers by value, lists by item, objects by key set.
  static bool _equal(Object? a, Object? b) {
    if (a is num && b is num) return a == b;
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_equal(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final k in a.keys) {
        if (!b.containsKey(k) || !_equal(a[k], b[k])) return false;
      }
      return true;
    }
    return a == b;
  }

  static String _json(Object? v) => jsonEncode(v);

  /// A number as the messages print it: an integral value as a whole number.
  static String _number(num n) =>
      _isInteger(n) && n.abs() < 1e15 ? '${n.toInt()}' : '$n';
}

/// The `contentMediaType` of a prose string (TD-20): a string field whose
/// schema declares it takes release change marks inside an embedded value
/// (SOM §11.9.3).
const String kSpecProseMediaType = 'text/markdown';

/// The view of a schema the canonical writing reads (SOM §11.3 rule 7): the
/// order a schema declares its `properties` in, and the schema of a key or a
/// list item. A view holds every schema that applies at a place — the one
/// there, the targets of its `$ref`s and the members of its `allOf` — so the
/// properties a `$ref`'d schema declares come first, then those of the
/// `allOf` members, then the schema's own.
class SpecSchemaView {
  final SpecJsonSchemaChecker _checker;
  final List<_Loc> _locs;

  SpecSchemaView._(this._checker, this._locs);

  /// The view of the whole of [root] (found by the `schema` value [name]).
  factory SpecSchemaView.of(
    SpecSchemaResolver resolver,
    SpecResolvedSchema root,
    String name,
  ) {
    final checker = SpecJsonSchemaChecker(resolver);
    final res = checker._resource(root, name);
    return SpecSchemaView._(checker, [_Loc(res, res.root, '')]);
  }

  /// Every schema applying at this view: each location, then its `$ref`
  /// target (unfolded the same way), then its `allOf` members.
  List<_Loc> _expanded() {
    final out = <_Loc>[];
    final seen = <String>{};
    void add(_Loc loc, int depth) {
      if (depth > 32) return;
      final node = loc.node;
      if (node is! Map) return;
      if (!seen.add('${loc.res.uri}#${loc.pointer}')) return;
      final ref = node[r'$ref'];
      if (ref is String) {
        final target = _checker._resolveRef(loc.res, ref);
        if (target != null) add(target, depth + 1);
        if (loc.res.draft07) return;
      }
      final allOf = node['allOf'];
      if (allOf is List) {
        for (var i = 0; i < allOf.length; i++) {
          add(loc.at('allOf', allOf).at('$i', allOf[i]), depth + 1);
        }
      }
      out.add(loc);
    }

    for (final loc in _locs) {
      add(loc, 0);
    }
    return out;
  }

  /// The property names the schemas declare, in declaration order: a
  /// `$ref`'d schema's first, then the `allOf` members', then the schema's
  /// own; each once.
  List<String> get propertyOrder {
    final out = <String>[];
    final seen = <String>{};
    for (final loc in _expanded()) {
      final properties = (loc.node as Map)['properties'];
      if (properties is! Map) continue;
      for (final key in properties.keys) {
        if (seen.add('$key')) out.add('$key');
      }
    }
    return out;
  }

  /// The view of the value under [key]; `null` when no schema declares it.
  SpecSchemaView? child(String key) {
    final locs = <_Loc>[];
    for (final loc in _expanded()) {
      final properties = (loc.node as Map)['properties'];
      if (properties is Map && properties.containsKey(key)) {
        locs.add(loc.at('properties', properties).at(key, properties[key]));
      }
    }
    return locs.isEmpty ? null : SpecSchemaView._(_checker, locs);
  }

  /// The `contentMediaType` the schemas declare here (the first one, in the
  /// order of [propertyOrder]); `null` when none does. A string whose schema
  /// declares `text/markdown` is prose: it takes release change marks (SOM
  /// §11.9.3, *Embedded values*; [kSpecProseMediaType]).
  String? get contentMediaType {
    for (final loc in _expanded()) {
      final v = (loc.node as Map)['contentMediaType'];
      if (v is String) return v;
    }
    return null;
  }

  /// Whether the schemas declare this place prose ([contentMediaType]
  /// `text/markdown`).
  bool get isProse => contentMediaType == kSpecProseMediaType;

  /// The view of a list item; `null` when no schema declares `items`.
  SpecSchemaView? get items {
    final locs = <_Loc>[];
    for (final loc in _expanded()) {
      final items = (loc.node as Map)['items'];
      if (items is Map) locs.add(loc.at('items', items));
    }
    return locs.isEmpty ? null : SpecSchemaView._(_checker, locs);
  }
}

/// The DocSpecs JSON path of the JSON Pointer [pointer] into [value]: `$`,
/// `$[0].provider`, `$['a key']` — a list index in brackets, a key matching
/// `[A-Za-z_][A-Za-z0-9_-]*` after a dot, any other key quoted with `'`
/// (a `'` in it escaped as `\'`).
String specJsonPath(String pointer, Object? value) {
  if (pointer.isEmpty) return r'$';
  final buffer = StringBuffer(r'$');
  Object? current = value;
  for (final raw in pointer.substring(1).split('/')) {
    final segment = raw.replaceAll('~1', '/').replaceAll('~0', '~');
    if (current is List) {
      buffer.write('[$segment]');
      final index = int.tryParse(segment);
      current = index != null && index >= 0 && index < current.length
          ? current[index]
          : null;
    } else {
      if (_plainSegment.hasMatch(segment)) {
        buffer.write('.$segment');
      } else {
        buffer.write("['${segment.replaceAll("'", r"\'")}']");
      }
      current = current is Map ? current[segment] : null;
    }
  }
  return buffer.toString();
}

final RegExp _plainSegment = RegExp(r'^[A-Za-z_][A-Za-z0-9_\-]*$');

String _escapePointer(String key) =>
    key.replaceAll('~', '~0').replaceAll('/', '~1');
