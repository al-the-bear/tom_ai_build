/// The generic, meta-model-driven modification API (YRD7).
///
/// [SpecEditor] lets a consumer walk any document's meta tree and
/// create/modify/delete sections, list items, headlines, ids, content and
/// **typed** form fields *without a generated facade*: every operation
/// resolves its path against the [SpecModel] first ([SpecReflection.resolve])
/// and converts values at the store boundary through the same
/// `spec_typed_values.dart` helpers the generated accessors call — so a typed
/// facade is provably a thin layer over exactly this API.
///
/// Typed contract:
///   * `int` / `double` / `num` / `bool` values are native on both sides;
///   * enum values travel as validated **constant-name strings** at this
///     generic layer (`'high'`), because the generic API has no generated enum
///     types — only the facade layer converts to native constants;
///   * a `String` passes through **verbatim** even into a typed field, so
///     writing `'12'` to an `int` leaf stores `'12'` and reads back `12`;
///   * `null` (or `''`) clears a value (D4);
///   * reads are forgiving (unparsable stored text reads as `null`), writes
///     are strict ([ArgumentError] for a wrong type or an out-of-domain enum
///     name).
///
/// This contract is **mirrored by all nine runtimes**, and the parity is
/// enforced rather than merely stated:
/// `tom_som_conformance/corpus/editor_cases.json` is a stateful op script
/// replayed by every language's conformance runner, so a port that diverges —
/// most easily on the integral double, which must format as `2.0` and never
/// `2` — fails its own suite.
///
/// In a release in work the editor writes through a [SpecChangeWriter]
/// ([changes]): every value as release change marks naming its change items,
/// every structural change recorded in the heading change ids (SOM §11.9.3,
/// *Release change marks*; SOM §11.2 `changes`).
library;

import 'release/spec_change_marks.dart';
import 'spec_document.dart';
import 'spec_embedded.dart';
import 'spec_json_schema.dart';
import 'spec_model.dart';
import 'spec_reflection.dart';
import 'spec_section_id.dart';
import 'spec_typed_values.dart';
import 'spec_value_markdown.dart';
import 'spec_validator.dart' show SpecValidationCode;

/// Generic, typed, meta-validated editing over a [SpecDocument].
class SpecEditor {
  /// The document being edited (the sparse value stores).
  final SpecDocument document;

  /// The value-free meta-model queries the editor validates against.
  final SpecReflection reflection;

  /// Takes an already-built [reflection], for the caller that holds one (a
  /// query engine, a validator) and would otherwise pay for a second model
  /// walk. When only a `SpecModel` is at hand use [SpecEditor.forModel]; the
  /// two differ in nothing else. Neither checks that [document] was built
  /// against the same model — a mismatch surfaces as [ArgumentError] on the
  /// first path that fails to resolve.
  SpecEditor(this.document, this.reflection, {this.schemas, this.changes});

  /// Convenience: builds the editor for [document] over [model].
  SpecEditor.forModel(
    this.document,
    SpecModel model, {
    this.schemas,
    this.changes,
  }) : reflection = SpecReflection(model);

  /// The write path of a release in work ([SpecChangeWriter], over
  /// [document]); null writes plain. With it, [setValue], [setFormValue] and
  /// [setHeadline] write release change marks, and [addListItem],
  /// [removeListItem], [moveListItem] and [clearSection] record their
  /// change in the heading change ids.
  final SpecChangeWriter? changes;

  /// Where the JSON Schemas of embedded members are found (SOM §11.3 rule
  /// 7); `null` for the copies bundled with the runtime.
  final SpecSchemaResolver? schemas;

  // --- resolution ----------------------------------------------------------

  /// Resolves [path] against the meta-model, throwing [ArgumentError] for a
  /// dangling path — the strict companion to [SpecReflection.resolve].
  SpecResolution resolve(String path) {
    final r = reflection.resolve(path);
    if (r == null) {
      throw ArgumentError.value(
        path,
        'path',
        'does not resolve against the model',
      );
    }
    return r;
  }

  // --- value leaves (content / scalar / enum / scalar list item) -----------

  /// The typed value at the value leaf [path], or `null` when unset.
  ///
  /// The static type follows the model: `int`/`double`/`num`/`bool` scalars
  /// return the parsed native value, enum leaves return the validated constant
  /// name, everything else the raw string. Throws [ArgumentError] when [path]
  /// is not a value leaf.
  Object? value(String path) {
    final r = _valueLeaf(path);
    final raw = document.content(path);
    if (raw == null || raw.isEmpty) return null;
    if (r.kind == SpecNodeKind.enumValue) {
      return somParseEnumName(raw, r.field?.enumValues ?? const []);
    }
    _requireReadable(r.field?.type, raw, path, path);
    switch (_scalarBase(r.field?.type)) {
      case 'int':
        return somParseInt(raw);
      case 'double':
        return somParseDouble(raw);
      case 'num':
        return somParseNum(raw);
      case 'bool':
        return somParseBool(raw);
      default:
        return raw;
    }
  }

  /// Sets the value leaf at [path] to [v], converting at the store boundary.
  ///
  /// `null` clears. For typed scalars [v] must be the native type (or a
  /// string, taken verbatim); for enum leaves [v] must be one of the field's
  /// constant names. Throws [ArgumentError] for a non-leaf path, a wrong
  /// value type, or an out-of-domain enum name.
  ///
  /// An embedded member (SOM §11.3 rule 7) is written through
  /// [SpecDocumentEmbedded.setEmbedded]: [v] is its value (the JSON data
  /// model), or a `String` holding its YAML text, which is read first (a
  /// text that does not parse throws [SpecEmbeddedException] with
  /// `embeddedParse`). Either way the value is checked against its schema
  /// ([schemas]) and written canonically.
  void setValue(String path, Object? v) {
    final r = _valueLeaf(path);
    if (r.kind == SpecNodeKind.content &&
        SpecEmbeddedContent.ofField(r.field) != null &&
        v != null &&
        v != '') {
      Object? value = v;
      if (v is String) {
        final parsed = parseEmbeddedYaml(v);
        if (!parsed.ok) {
          throw SpecEmbeddedException(
            SpecValidationCode.embeddedParse,
            path,
            parsed.errors.first.$1,
            [
              for (final (m, l) in parsed.errors)
                SpecEmbeddedFinding(SpecValidationCode.embeddedParse, m, l),
            ],
          );
        }
        value = parsed.value;
      }
      final writer = changes;
      if (writer != null) {
        writer.setEmbedded(path, value);
        return;
      }
      document.setEmbedded(
        path,
        value,
        model: reflection.model,
        schemas: schemas,
      );
      return;
    }
    final formatted = _format(v, r.kind, r.field, path);
    // A Markdown value is stored in its canonical form (SOM §11.3, *Markdown
    // inside a value*).
    final text = specValueIsMarkdown(reflection, path)
        ? specNormalizeValueMarkdown(formatted)
        : formatted;
    final writer = changes;
    if (writer != null) {
      writer.setContent(path, text);
    } else {
      document.setContent(path, text);
    }
  }

  SpecResolution _valueLeaf(String path) {
    final r = resolve(path);
    if (!r.isValueLeaf) {
      throw ArgumentError.value(
        path,
        'path',
        'is a ${r.kind.name} node, not a value leaf',
      );
    }
    return r;
  }

  // --- headlines (YRD3) ----------------------------------------------------

  /// The stored headline at [path], or `null` when the section renders its
  /// effective default title.
  String? headline(String path) {
    resolve(path);
    return document.headline(path);
  }

  /// Sets the stored headline at [path]; empty/`null` returns the section to
  /// its default title.
  void setHeadline(String path, String? value) {
    resolve(path);
    final writer = changes;
    if (writer != null) {
      writer.setHeadline(path, value ?? '');
    } else {
      document.setHeadline(path, value ?? '');
    }
  }

  // --- typed form fields ---------------------------------------------------

  /// The typed value of form [field] at the `@Form` section [path], or `null`
  /// when unset.
  ///
  /// Reads the form store and parses per the declared field type (enum fields
  /// return the validated constant name). Throws [ArgumentError] for a non-form
  /// path or an unknown field name, and [FormatException] when the stored text
  /// is not readable as the declared type (`lots` in an `int` field) — such a
  /// value is reported by `validateDocument` as `valueTypeMismatch`, and is
  /// never silently read as unset.
  Object? formValue(String path, String field) {
    final (_, ff) = _formField(path, field);
    final raw = document.formField(path, field);
    if (raw == null || raw.isEmpty) return null;
    if (ff.enumValues.isNotEmpty) return somParseEnumName(raw, ff.enumValues);
    _requireReadable(ff.type, raw, path, 'form field "$field"');
    switch (_scalarBase(ff.type)) {
      case 'int':
        return somParseInt(raw);
      case 'double':
        return somParseDouble(raw);
      case 'num':
        return somParseNum(raw);
      case 'bool':
        return somParseBool(raw);
      default:
        return raw;
    }
  }

  /// Sets form [field] at the `@Form` section [path] to the typed value [v]
  /// (`null` clears), converting through the shared boundary helpers.
  ///
  /// Throws [ArgumentError] for a wrong value type, an out-of-domain enum
  /// name, or a string the declared type cannot read (`'lots'` for an `int`),
  /// and for a non-empty value of a deprecated field
  /// ([FormFieldSpec.deprecated]): it is closed to new values, though it may
  /// still be cleared.
  void setFormValue(String path, String field, Object? v) {
    final (_, ff) = _formField(path, field);
    if (ff.deprecated != null && v != null && v != '') {
      throw ArgumentError.value(
        v,
        field,
        'form field "$field" of $path is deprecated: ${ff.deprecated}',
      );
    }
    String stored;
    if (ff.enumValues.isNotEmpty) {
      stored = somFormatEnumName(_stringOrNull(v, path, field), ff.enumValues);
    } else {
      stored = _format(
        v,
        SpecNodeKind.scalar,
        null,
        path,
        typeName: ff.type,
        where: field,
      );
    }
    if (specValueIsMarkdown(reflection, path, field)) {
      stored = specNormalizeValueMarkdown(stored);
    }
    final writer = changes;
    if (writer != null) {
      writer.setFormField(path, field, stored);
    } else {
      document.setFormField(path, field, stored);
    }
  }

  /// The form-field specs of the `@Form` section at [path], in declaration
  /// order — the meta a generic editor UI renders from.
  List<FormFieldSpec> formFields(String path) {
    final r = resolve(path);
    if (r.kind != SpecNodeKind.form) {
      throw ArgumentError.value(
        path,
        'path',
        'is a ${r.kind.name} node, not a @Form section',
      );
    }
    return r.field?.formFields ?? const [];
  }

  (SpecResolution, FormFieldSpec) _formField(String path, String field) {
    final r = resolve(path);
    if (r.kind != SpecNodeKind.form) {
      throw ArgumentError.value(
        path,
        'path',
        'is a ${r.kind.name} node, not a @Form section',
      );
    }
    for (final ff in r.field?.formFields ?? const <FormFieldSpec>[]) {
      if (ff.name == field) return (r, ff);
    }
    throw ArgumentError.value(field, 'field', 'not a form field of $path');
  }

  // --- structural operations -----------------------------------------------

  /// Appends a new item to the list at [listPath] and returns its stable
  /// item path.
  ///
  /// When the list field carries a `@SectionIdPattern` and no explicit
  /// [sectionId] is given, a fresh id is generated from the pattern
  /// ([generateListItemSectionId], dated [now] — defaulting to today). An
  /// explicit [sectionId] is uniqueness-checked against the list's other
  /// items. Throws [ArgumentError] when [listPath] is not a list.
  String addListItem(String listPath, {String? sectionId, DateTime? now}) {
    final r = resolve(listPath);
    if (r.kind != SpecNodeKind.list) {
      throw ArgumentError.value(
        listPath,
        'listPath',
        'is a ${r.kind.name} node, not a list',
      );
    }
    var id = sectionId;
    final pattern = r.field?.sectionIdPattern;
    if (id == null && pattern != null) {
      id = generateListItemSectionId(
        pattern,
        now ?? DateTime.now(),
        document.listItemSectionIds(listPath),
      );
    }
    return changes?.addListItem(listPath, sectionId: id) ??
        document.addListItem(listPath, sectionId: id);
  }

  /// Removes the list item at [itemPath] with every value beneath it.
  /// Returns `true` when an item was found and removed.
  bool removeListItem(String itemPath) =>
      changes?.removeListItem(itemPath) ?? document.removeListItem(itemPath);

  /// Moves the list item at [itemPath] to [toIndex] of its list, or of
  /// [toList] ([SpecDocument.moveListItem]).
  SpecListItemMove moveListItem(
    String itemPath,
    int toIndex, {
    String? toList,
  }) =>
      changes?.moveListItem(
        reflection.model,
        itemPath,
        toIndex,
        toList: toList,
      ) ??
      document.moveListItem(
        reflection.model,
        itemPath,
        toIndex,
        toList: toList,
      );

  /// Clears every value at [path] and beneath it — content, form entries,
  /// nested list items, stored headlines and ids — returning the subtree to
  /// the untouched "empty = no value" state (D4). The node itself remains
  /// addressable (structure lives in the model, not the document). In a
  /// release ([changes]) its values are marked deleted and its heading
  /// change ids stay ([SpecChangeWriter.clearSection]).
  void clearSection(String path) {
    resolve(path);
    final writer = changes;
    if (writer != null) {
      writer.clearSection(path);
    } else {
      document.removeValuesUnder(path);
    }
  }

  // --- conversion ----------------------------------------------------------

  static String? _scalarBase(String? typeName) {
    if (typeName == null) return null;
    return typeName.endsWith('?')
        ? typeName.substring(0, typeName.length - 1)
        : typeName;
  }

  /// Formats [v] for the store per the leaf's declared type; a string is
  /// stored verbatim (the plain-text serialization is authoritative) when the
  /// type can read it, and refused when it cannot.
  String _format(
    Object? v,
    SpecNodeKind kind,
    SpecField? field,
    String path, {
    String? typeName,
    String? where,
  }) {
    if (v == null) return '';
    if (kind == SpecNodeKind.enumValue) {
      return somFormatEnumName(
        _stringOrNull(v, path, where ?? path),
        field?.enumValues ?? const [],
      );
    }
    final base = _scalarBase(typeName ?? field?.type);
    switch (base) {
      case 'int':
        if (v is int) return somFormatInt(v);
        if (v is String) return _readableText(base!, v, where ?? path);
        break;
      case 'double':
        if (v is double) return somFormatDouble(v);
        if (v is int) return somFormatDouble(v.toDouble());
        if (v is String) return _readableText(base!, v, where ?? path);
        break;
      case 'num':
        if (v is num) return somFormatNum(v);
        if (v is String) return _readableText(base!, v, where ?? path);
        break;
      case 'bool':
        if (v is bool) return somFormatBool(v);
        if (v is String) return _readableText(base!, v, where ?? path);
        break;
      default:
        if (v is String) return v;
        break;
    }
    throw ArgumentError.value(
      v,
      where ?? path,
      'wrong value type for a ${base ?? 'String'} field',
    );
  }

  /// [text] for the store when a [base]-typed field can read it, else an
  /// [ArgumentError] naming [where].
  static String _readableText(String base, String text, String where) {
    if (somTypedTextReadable(base, text)) return text;
    throw ArgumentError.value(text, where, 'cannot be read as $base');
  }

  /// Throws [FormatException] when [raw] is text a [typeName] field cannot
  /// read — the typed read would otherwise answer null, indistinguishable
  /// from an unset field.
  static void _requireReadable(
    String? typeName,
    String raw,
    String path,
    String what,
  ) {
    if (somTypedTextReadable(typeName, raw)) return;
    throw FormatException(
      '$path: $what holds "$raw", which is not readable as '
      '${somScalarBase(typeName)}',
    );
  }

  String? _stringOrNull(Object? v, String path, String field) {
    if (v == null) return null;
    if (v is String) return v;
    throw ArgumentError.value(
      v,
      field,
      'expected a String for this field of $path',
    );
  }
}
