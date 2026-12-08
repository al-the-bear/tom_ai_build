/// Annotates the `content` field to declare the format of the content text.
///
/// **Must** be applied to a `String? content` field — never on a class.
///
/// When [type] is `'Form'` (the default), the class's other scalar fields
/// represent form fields within the content. When [type] is any other value
/// (e.g., `'DDL'`, `'SQL'`, `'Dart'`, `'ER-Diagram'`, `'Mermaid'`), the class
/// must not have other scalar fields — the content occupies the full text.
///
/// [description] explains what should be described in the content field.
/// For *Section classes, use: 'The description for the content is provided
/// by the doc-comment on the field declaration of this type'.
///
/// **Embedded content.** With [type] `'Embedded'` the content is a YAML value
/// checked against a JSON Schema (DocSpecs specification, *Embedded YAML*;
/// SOM §11.3): [mediaType] and [schema] are then required, [shape] says the
/// value's top-level shape and [itemKey] the key naming a list entry:
///
/// ```dart
/// @ContentType(
///   'Embedded',
///   'The dependency changes of this release.',
///   mediaType: 'application/vnd.tom.tomspecs.dependency-changes+yaml',
///   schema: 'https://raw.githubusercontent.com/al-the-bear/tom_binaries/'
///       'main/schemas/dependency-change/1.0/dependency-change.schema.json',
///   shape: 'list',
///   itemKey: 'id',
/// )
/// ```
///
/// The four named arguments are allowed only with `'Embedded'`; the model's
/// static validator refuses them anywhere else.
class ContentType {
  /// The content type of embedded YAML (SOM §11.3).
  static const embedded = 'Embedded';

  /// The shapes an embedded value may declare in [shape].
  static const embeddedShapes = {'list', 'map', 'value'};

  /// The content format — `'Form'` by default, otherwise a format name such as
  /// `'DDL'`, `'SQL'`, `'Dart'`, `'ER-Diagram'`, `'Mermaid'` or `'Embedded'`.
  ///
  /// Any value other than `'Form'` claims the whole section body for the
  /// content, so the declaring class must then carry no other scalar fields.
  final String type;

  /// What an author is expected to write into the `content` field.
  ///
  /// This describes the *content*, not the section. On the `*Section` leaf
  /// classes it defers to the doc comment on the member that declares the
  /// section, because only the member knows what that particular section is
  /// for — the leaf class is reused across many of them.
  final String description;

  /// With `'Embedded'`: the media type of the YAML value, e.g.
  /// `application/vnd.tom.tomspecs.dependency-changes+yaml`. Required there.
  final String? mediaType;

  /// With `'Embedded'`: the JSON Schema the value must satisfy, by its `$id`
  /// (the published raw URL) or a path relative to the DocSpecs schema file.
  /// Required there.
  final String? schema;

  /// With `'Embedded'`: the value's top-level shape, `list`, `map` or `value`
  /// (`value` when not given).
  final String? shape;

  /// With `'Embedded'` and [shape] `list`: the key whose value identifies an
  /// entry, so one entry is addressed `<SECTION-ID>#<key value>`.
  final String? itemKey;

  /// Declares the annotated `content` field as holding [type]-formatted text.
  const ContentType(
    this.type,
    this.description, {
    this.mediaType,
    this.schema,
    this.shape,
    this.itemKey,
  });
}
