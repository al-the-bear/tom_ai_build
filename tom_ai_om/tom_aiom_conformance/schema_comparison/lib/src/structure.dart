/// The structure of a JSON schema as the comparison reads it: references
/// resolved, nullability separated from the types, and the keywords that
/// decide a verdict — so a Draft 7 schema with `definitions` and a 2020-12
/// schema with `$defs` compare by what they accept, not by how they are
/// written. Descriptions, titles, ids and defaults are not compared.
library;

/// The keywords compared by value.
const List<String> valueKeywords = [
  'pattern',
  'enum',
  'const',
  'format',
  'minimum',
  'maximum',
  'exclusiveMinimum',
  'exclusiveMaximum',
  'multipleOf',
  'minLength',
  'maxLength',
  'minItems',
  'maxItems',
  'uniqueItems',
  'minProperties',
  'maxProperties',
];

/// One node of a normalised schema.
class SchemaNode {
  /// The JSON types it admits, `null` left out (empty: any).
  final Set<String> types = {};

  /// Whether it admits null.
  bool nullable = false;

  /// The properties of an object.
  final Map<String, SchemaNode> properties = {};

  /// The required properties.
  final Set<String> required = {};

  /// `additionalProperties`: `true` (absent), `false`, or a schema.
  Object additional = true;

  /// The schema of an array's items.
  SchemaNode? items;

  /// The value keywords ([valueKeywords]) it carries, an enum's values
  /// sorted (null left out of them: it is [nullable]).
  final Map<String, Object?> keywords = {};

  /// The branches of `anyOf` (with several non-null branches), `oneOf` and
  /// `allOf`, each normalised, in their order.
  final Map<String, List<SchemaNode>> branches = {};

  /// The subschemas of `if`, `then`, `else`, `not`, `contains` and
  /// `propertyNames`, each normalised.
  final Map<String, SchemaNode> subschemas = {};

  /// A boolean schema (`true` admits everything, `false` nothing); null for
  /// an object schema.
  bool? constant;

  /// Keywords the normaliser does not read (`patternProperties`,
  /// `dependentRequired`, a reference cycle): compared as written.
  final Map<String, Object?> opaque = {};
}

/// The keywords whose branches are compared one by one.
const List<String> branchKeywords = ['anyOf', 'oneOf', 'allOf'];

/// The keywords holding one subschema.
const List<String> subschemaKeywords = ['if', 'then', 'else', 'not', 'contains', 'propertyNames'];

/// One difference between the hand-kept and the generated structure.
class StructureDifference {
  /// Creates a difference.
  const StructureDifference(this.path, this.keyword, this.handKept, this.generated);

  /// The schema path, e.g. `/properties/hosts/items/properties/id`.
  final String path;

  /// What differs: a keyword, `type`, `nullable`, `property`, `required`,
  /// `additionalProperties` or `items`.
  final String keyword;

  /// The hand-kept schema's side (null when it has none).
  final Object? handKept;

  /// The generated schema's side (null when it has none).
  final Object? generated;

  @override
  String toString() => '$path $keyword: hand-kept $handKept, generated $generated';
}

/// [schema] (a whole schema document) normalised from its root.
SchemaNode normalizeSchema(Map<String, Object?> schema) => _Normalizer(schema).node(schema, const []);

class _Normalizer {
  _Normalizer(this.root);

  final Map<String, Object?> root;

  SchemaNode node(Object? schema, List<String> refs) {
    final out = SchemaNode();
    if (schema is bool) return out..constant = schema;
    if (schema is! Map) return out;
    final s = schema.cast<String, Object?>();
    final ref = s[r'$ref'];
    if (ref is String) {
      if (refs.contains(ref)) return out..opaque[r'$ref'] = ref;
      return node(_resolve(ref), [...refs, ref]);
    }
    final type = s['type'];
    if (type is String) _addType(out, type);
    if (type is List) type.whereType<String>().forEach((t) => _addType(out, t));
    final anyOf = s['anyOf'];
    if (anyOf is List) {
      final nonNull = anyOf.where((b) => !(b is Map && b['type'] == 'null' && b.length == 1)).toList();
      if (nonNull.length < anyOf.length) out.nullable = true;
      if (nonNull.length == 1) {
        _merge(out, node(nonNull.single, refs));
      } else {
        out.branches['anyOf'] = [for (final b in nonNull) node(b, refs)];
      }
    }
    for (final k in ['oneOf', 'allOf']) {
      if (s[k] case final List<Object?> list) out.branches[k] = [for (final b in list) node(b, refs)];
    }
    for (final k in subschemaKeywords) {
      if (s.containsKey(k)) out.subschemas[k] = node(s[k], refs);
    }
    for (final k in ['patternProperties', 'dependentRequired']) {
      if (s.containsKey(k)) out.opaque[k] = s[k];
    }
    for (final k in valueKeywords) {
      if (!s.containsKey(k)) continue;
      if (k == 'enum' && s[k] is List) {
        final values = (s[k] as List).toList();
        if (values.contains(null)) out.nullable = true;
        out.keywords[k] = values.where((v) => v != null).map((v) => '$v').toList()..sort();
        if (type == null) {
          values.where((v) => v != null).forEach((v) => out.types.add(_jsonType(v)));
        }
      } else {
        out.keywords[k] = s[k];
      }
    }
    final props = s['properties'];
    if (props is Map) {
      for (final e in props.entries) {
        out.properties['${e.key}'] = node(e.value, refs);
      }
    }
    final required = s['required'];
    if (required is List) out.required.addAll(required.map((e) => '$e'));
    final additional = s['additionalProperties'];
    if (additional is bool) out.additional = additional;
    // An empty schema admits every value, as `true` does.
    if (additional is Map) out.additional = additional.isEmpty ? true : node(additional, refs);
    final items = s['items'];
    if (items is Map) out.items = node(items, refs);
    return out;
  }

  void _addType(SchemaNode n, String t) => t == 'null' ? n.nullable = true : n.types.add(t);

  void _merge(SchemaNode into, SchemaNode from) {
    into.types.addAll(from.types);
    into.nullable = into.nullable || from.nullable;
    into.properties.addAll(from.properties);
    into.required.addAll(from.required);
    if (from.additional != true) into.additional = from.additional;
    into.items ??= from.items;
    into.keywords.addAll(from.keywords);
    into.branches.addAll(from.branches);
    into.subschemas.addAll(from.subschemas);
    into.constant ??= from.constant;
    into.opaque.addAll(from.opaque);
  }

  Object? _resolve(String ref) {
    if (!ref.startsWith('#')) return null;
    Object? at = root;
    for (final raw in ref.substring(1).split('/').where((s) => s.isNotEmpty)) {
      final key = raw.replaceAll('~1', '/').replaceAll('~0', '~');
      at = at is Map ? at[key] : null;
    }
    return at;
  }

  static String _jsonType(Object v) => switch (v) {
    String() => 'string',
    int() => 'integer',
    num() => 'number',
    bool() => 'boolean',
    List() => 'array',
    _ => 'object',
  };
}

/// The differences between [handKept] and [generated], from [path] down.
List<StructureDifference> compareStructure(SchemaNode handKept, SchemaNode generated, [String path = '']) {
  final out = <StructureDifference>[];
  if (handKept.constant != null || generated.constant != null) {
    if (handKept.constant != generated.constant) {
      String side(SchemaNode n) => n.constant == null ? 'object schema' : '${n.constant}';
      out.add(StructureDifference(path, 'schema', side(handKept), side(generated)));
    }
    return out;
  }
  String sorted(Set<String> s) => (s.toList()..sort()).join(',');
  // `integer` is a kind of `number`: a schema admitting both is a `number`.
  Set<String> norm(Set<String> s) => s.contains('number') ? (s.toSet()..remove('integer')) : s;
  final ta = norm(handKept.types), tb = norm(generated.types);
  if (sorted(ta) != sorted(tb)) out.add(StructureDifference(path, 'type', sorted(ta), sorted(tb)));
  if (handKept.nullable != generated.nullable) {
    out.add(StructureDifference(path, 'nullable', handKept.nullable, generated.nullable));
  }
  for (final k in {...handKept.keywords.keys, ...generated.keywords.keys}.toList()..sort()) {
    final a = handKept.keywords[k], b = generated.keywords[k];
    if ('$a' != '$b') out.add(StructureDifference(path, k, a, b));
  }
  for (final k in {...handKept.opaque.keys, ...generated.opaque.keys}.toList()..sort()) {
    final a = handKept.opaque[k], b = generated.opaque[k];
    if ('$a' != '$b') out.add(StructureDifference(path, k, a, b));
  }
  for (final k in branchKeywords) {
    final a = handKept.branches[k], b = generated.branches[k];
    if (a == null && b == null) continue;
    if (a == null || b == null || a.length != b.length) {
      out.add(StructureDifference(path, k, a?.length, b?.length));
      continue;
    }
    for (var i = 0; i < a.length; i++) {
      out.addAll(compareStructure(a[i], b[i], '$path/$k/$i'));
    }
  }
  for (final k in subschemaKeywords) {
    final a = handKept.subschemas[k], b = generated.subschemas[k];
    if (a == null && b == null) continue;
    if (a == null || b == null) {
      out.add(StructureDifference(path, k, a != null, b != null));
    } else {
      out.addAll(compareStructure(a, b, '$path/$k'));
    }
  }
  if (sorted(handKept.required) != sorted(generated.required)) {
    out.add(StructureDifference(path, 'required', sorted(handKept.required), sorted(generated.required)));
  }
  final aa = handKept.additional, ab = generated.additional;
  if (aa is bool || ab is bool) {
    if (aa != ab) {
      out.add(
        StructureDifference(path, 'additionalProperties', aa is bool ? aa : 'schema', ab is bool ? ab : 'schema'),
      );
    }
  } else {
    out.addAll(compareStructure(aa as SchemaNode, ab as SchemaNode, '$path/additionalProperties'));
  }
  for (final k in {...handKept.properties.keys, ...generated.properties.keys}.toList()..sort()) {
    final a = handKept.properties[k], b = generated.properties[k];
    if (a == null || b == null) {
      out.add(StructureDifference('$path/properties/$k', 'property', a != null, b != null));
    } else {
      out.addAll(compareStructure(a, b, '$path/properties/$k'));
    }
  }
  final ia = handKept.items, ib = generated.items;
  if (ia == null || ib == null) {
    if ((ia == null) != (ib == null)) out.add(StructureDifference(path, 'items', ia != null, ib != null));
  } else {
    out.addAll(compareStructure(ia, ib, '$path/items'));
  }
  return out;
}
