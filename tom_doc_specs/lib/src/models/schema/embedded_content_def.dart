/// The top-level shape of an embedded YAML value (DocSpecs specification,
/// *The `content:` block*).
enum EmbeddedShape {
  /// A YAML sequence.
  list,

  /// A YAML mapping.
  map,

  /// Any JSON value (the default).
  value;

  /// The shape named [name] (`list`, `map`, `value`); `null` for any other.
  static EmbeddedShape? fromName(String name) {
    for (final shape in values) {
      if (shape.name == name) return shape;
    }
    return null;
  }
}

/// What the YAML of an embedded YAML section must be: the `content:` block of
/// a section type with `format: yaml` (DocSpecs specification, *The `content:`
/// block* and *Embedded YAML*).
///
/// ```yaml
/// dependency-changes:
///   prefix: DEPCH
///   format: yaml
///   content:
///     media-type: application/vnd.tom.tomspecs.dependency-changes+yaml
///     schema: https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/dependency-change/1.0/dependency-change.schema.json
///     shape: list
///     item-key: id
/// ```
class EmbeddedContentDef {
  /// The keys a `content:` block may hold.
  static const knownKeys = {'media-type', 'schema', 'shape', 'item-key'};

  /// The content's media type, e.g.
  /// `application/vnd.tom.tomspecs.dependency-changes+yaml`.
  final String mediaType;

  /// The JSON Schema the value must satisfy: a `$id` (a value with a URI
  /// scheme), or a path relative to the DocSpecs schema file.
  final String schema;

  /// The value's top-level shape; [EmbeddedShape.value] when the block names
  /// none.
  final EmbeddedShape shape;

  /// Whether the block named [shape] itself, so [toYaml] writes it back only
  /// then and a block without `shape:` round-trips unchanged.
  final bool shapeGiven;

  /// With [EmbeddedShape.list]: the key whose value identifies an entry.
  final String? itemKey;

  /// Creates a content definition.
  const EmbeddedContentDef({
    required this.mediaType,
    required this.schema,
    this.shape = EmbeddedShape.value,
    this.shapeGiven = false,
    this.itemKey,
  });

  /// Reads the `content:` block of section type [typeName].
  ///
  /// Throws a [FormatException] naming the type for an unknown key, a missing
  /// `media-type` or `schema`, a `shape` other than `list`, `map` or `value`,
  /// and an `item-key` without `shape: list`.
  factory EmbeddedContentDef.fromYaml(
    String typeName,
    Map<String, dynamic> yaml,
  ) {
    String fail(String message) =>
        throw FormatException("Section type '$typeName': content: $message");

    final unknown = yaml.keys.where((k) => !knownKeys.contains(k)).toList();
    if (unknown.isNotEmpty) {
      fail(
        "unknown key${unknown.length == 1 ? '' : 's'} "
        "${unknown.map((k) => "'$k'").join(', ')} "
        "(known: ${knownKeys.join(', ')})",
      );
    }
    String required(String key) {
      final value = yaml[key];
      if (value is! String || value.trim().isEmpty) {
        fail("'$key' is required and must be a string");
      }
      return (value as String).trim();
    }

    final mediaType = required('media-type');
    final schema = required('schema');

    final shapeValue = yaml['shape'];
    var shape = EmbeddedShape.value;
    if (shapeValue != null) {
      final parsed = shapeValue is String
          ? EmbeddedShape.fromName(shapeValue)
          : null;
      if (parsed == null) {
        fail("shape '$shapeValue' is not one of list, map, value");
      }
      shape = parsed!;
    }

    final itemKeyValue = yaml['item-key'];
    String? itemKey;
    if (itemKeyValue != null) {
      if (itemKeyValue is! String || itemKeyValue.trim().isEmpty) {
        fail("'item-key' must be a string");
      }
      if (shape != EmbeddedShape.list) {
        fail("'item-key' is allowed only with 'shape: list'");
      }
      itemKey = (itemKeyValue as String).trim();
    }

    return EmbeddedContentDef(
      mediaType: mediaType,
      schema: schema,
      shape: shape,
      shapeGiven: shapeValue != null,
      itemKey: itemKey,
    );
  }

  /// Whether [schema] is a `$id` (it has a URI scheme such as `https:`)
  /// rather than a path relative to the DocSpecs schema file.
  bool get schemaIsId => isSchemaId(schema);

  /// Whether a `schema` value [value] is a `$id`: a URI with a scheme of two
  /// or more letters (so a Windows drive letter `C:` stays a path).
  static bool isSchemaId(String value) =>
      RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]+:').hasMatch(value);

  /// The address of the list entry whose [itemKey] value is [keyValue] in the
  /// section [sectionId]: `<SECTION-ID>#<key value>` (`DEPCH#DEP-3`).
  static String entryAddress(String sectionId, Object? keyValue) =>
      '$sectionId#$keyValue';

  /// Converts to a YAML-compatible map, as the schema file writes it.
  Map<String, dynamic> toYaml() {
    return {
      'media-type': mediaType,
      'schema': schema,
      if (shapeGiven || shape != EmbeddedShape.value) 'shape': shape.name,
      if (itemKey != null) 'item-key': itemKey,
    };
  }
}
