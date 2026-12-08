/// On-disk schema for the lossless spec-model meta-data file (the
/// `spec_model.json` successor) and a validator that rejects malformed files.
///
/// The meta-data file is the resolved class graph emitted by
/// `ModelJsonExporter`; the generic runtime's meta-model loader reads it to
/// describe and traverse any document by path. Two independent version stamps
/// live in the file and must not be conflated:
///
/// * **[specModelMetaSchemaVersion]** — the *file format's* own version
///   (`metaSchemaVersion`). It changes only when the on-disk shape changes, and
///   lets a reader refuse a file produced by a newer, unknown format.
/// * **`modelVersion` / `modelVersionLabel`** — *which model version* the
///   meta-data was generated against (the `tom_specs_model` version stamp).
///   It changes every time the object model changes, independent of the format.
library;

import 'model_content_hash.dart';

/// The on-disk meta-data schema version this build understands. Bump only when
/// the file's structure changes in a way older readers cannot parse.
const int specModelMetaSchemaVersion = 1;

/// Top-level keys every meta-data file must carry. `modelVersionLabel` and
/// `containerRoot` are intentionally absent: the label is optional and the
/// container root is legitimately `null` for a container-less model.
const Set<String> requiredSpecModelMetaKeys = {
  'metaSchemaVersion',
  'modelVersion',
  'generatedAt',
  'classCount',
  'rootCount',
  'roots',
  'classes',
};

/// Validates a decoded meta-data map against schema version
/// [specModelMetaSchemaVersion]. Returns a list of human-readable error
/// strings; an empty list means the meta-data conforms and is safe to load.
///
/// The checks, in order: the root is a JSON object; every key in
/// [requiredSpecModelMetaKeys] is present; the required values carry the
/// expected JSON types; and the file's `metaSchemaVersion` is not newer than
/// this build supports (a newer format is unreadable, so it is rejected).
List<String> validateSpecModelMeta(Object? meta) {
  final errors = <String>[];

  if (meta is! Map) {
    return ['meta-data root must be a JSON object, got ${meta.runtimeType}'];
  }

  for (final key in requiredSpecModelMetaKeys) {
    if (!meta.containsKey(key)) {
      errors.add('missing required key "$key"');
    }
  }

  _expectType<int>(meta, 'metaSchemaVersion', errors);
  _expectType<int>(meta, 'modelVersion', errors);
  _expectType<int>(meta, 'classCount', errors);
  _expectType<int>(meta, 'rootCount', errors);
  _expectType<String>(meta, 'generatedAt', errors);
  _expectType<List>(meta, 'roots', errors);
  _expectType<Map>(meta, 'classes', errors);

  // `modelHash` is optional (a file written before it existed has none), but
  // when present it must be the content's own hash: a hand-edited or partially
  // regenerated meta whose hash no longer matches would tell a consumer it is
  // current when it is not.
  _expectType<String>(meta, 'modelHash', errors);
  final hash = meta['modelHash'];
  if (hash is String && hash != specModelContentHash(meta)) {
    errors.add(
      'key "modelHash" does not match the content (a hand edit, or a meta '
      'changed after it was generated) — regenerate it',
    );
  }

  final classes = meta['classes'];
  if (classes is Map) {
    for (final MapEntry(key: className, value: cls) in classes.entries) {
      final fields = cls is Map ? cls['fields'] : null;
      if (fields is! List) continue;
      for (final field in fields.whereType<Map>()) {
        errors.addAll(
          _embeddedFieldErrors('$className.${field['name']}', field),
        );
      }
    }
  }

  final schemaVersion = meta['metaSchemaVersion'];
  if (schemaVersion is int && schemaVersion > specModelMetaSchemaVersion) {
    errors.add(
      'metaSchemaVersion $schemaVersion is newer than the supported '
      'version $specModelMetaSchemaVersion — this build cannot read it',
    );
  }

  return errors;
}

/// Adds a type error when [key] is present but not a [T]. A missing key is
/// already reported by the required-key pass, so it is skipped here.
void _expectType<T>(Map meta, String key, List<String> errors) {
  if (!meta.containsKey(key)) return;
  final value = meta[key];
  if (value is! T) {
    errors.add('key "$key" must be a $T, got ${value.runtimeType}');
  }
}

/// The errors of a field entry's `embedded` block (SOM §11.3): present exactly
/// when the field's `contentType` is `Embedded`, with string `mediaType` and
/// `schema`, a `shape` of `list`, `map` or `value`, and an `itemKey` only with
/// `shape: list`.
List<String> _embeddedFieldErrors(String where, Map field) {
  final embedded = field['embedded'];
  if (field['contentType'] != 'Embedded') {
    return [
      if (embedded != null)
        'field $where: "embedded" is allowed only with contentType "Embedded"',
    ];
  }
  if (embedded is! Map) {
    return ['field $where: contentType "Embedded" needs an "embedded" object'];
  }
  final shape = embedded['shape'];
  return [
    for (final key in const ['mediaType', 'schema'])
      if (embedded[key] is! String || (embedded[key] as String).isEmpty)
        'field $where: embedded "$key" must be a non-empty string',
    if (shape != null && !const {'list', 'map', 'value'}.contains(shape))
      'field $where: embedded "shape" must be list, map or value, got $shape',
    if (embedded['itemKey'] != null && shape != 'list')
      'field $where: embedded "itemKey" is allowed only with shape "list"',
    for (final key in embedded.keys)
      if (!const {'mediaType', 'schema', 'shape', 'itemKey'}.contains(key))
        'field $where: unknown embedded key "$key"',
  ];
}
