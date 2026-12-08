/// Embedded sections (SOM §11.3 rule 7, SOM §12.3 rule 8): a member annotated
/// `@ContentType('Embedded', …)` holds a YAML value checked against a JSON
/// Schema — the release document's dependency changes (`DEPCH`, a list of
/// todos keyed by `id`) are one.
///
/// - **Stored as text.** A [SpecDocument] keeps the value as its YAML text in
///   the content store, so `content(path)` answers the text and every
///   text-level tool (review marks, diffs) keeps working;
///   [SpecDocumentEmbedded.embedded] answers the parsed value.
/// - **Written canonically.** [SpecDocumentEmbedded.setEmbedded] writes a
///   value as canonical YAML ([writeEmbeddedYaml]): the keys of a mapping in
///   the order its schema declares them, two-space indent, block style only,
///   strings quoted only where YAML needs it — so rewriting an unchanged value
///   changes no byte. It refuses a value its schema does not accept and a
///   stored block it cannot read.
/// - **Checked** as DocSpecs checks it ([checkEmbeddedYaml]), under the same
///   finding names: `embeddedMissing`, `embeddedParse`, `embeddedSchema`,
///   `embeddedDuplicateKey`, `embeddedSchemaNotFound`, the runtime's own
///   `embeddedSchemaUnsupported`, and the warning `embeddedComments`.
///
/// The value is read as DocSpecs reads it: YAML 1.2 with the core schema,
/// aliases expanded, a date kept as the string written, a map key that is not
/// a string a parse finding. Review marks inside a string are part of the
/// string and are checked as written.
library;

import 'package:yaml/yaml.dart';

import 'spec_document.dart';
import 'spec_document_yaml.dart';
import 'spec_json_schema.dart';
import 'spec_meta.dart';
import 'spec_model.dart';
import 'spec_reflection.dart';
import 'spec_review_annotations.dart' show reviewMarks;
import 'spec_validator.dart';

/// What the YAML of an embedded member must be: the `@ContentType('Embedded',
/// …)` arguments of a model member, or the `content:` block of a DocSpecs
/// section type with `format: yaml`.
class SpecEmbeddedContent {
  /// The shapes a value's top level may take.
  static const shapes = ['list', 'map', 'value'];

  /// The keys a DocSpecs `content:` block may hold.
  static const docSpecsKeys = {'media-type', 'schema', 'shape', 'item-key'};

  /// The content's media type, e.g.
  /// `application/vnd.tom.tomspecs.dependency-changes+yaml`.
  final String? mediaType;

  /// The JSON Schema the value satisfies: a `$id` or a path relative to the
  /// DocSpecs schema file; `null` when the member names none.
  final String? schema;

  /// The top level: `list`, `map` or `value` (any value, the default).
  final String shape;

  /// With [shape] `list`: the key whose value identifies an entry.
  final String? itemKey;

  /// Creates a content definition.
  const SpecEmbeddedContent({
    this.mediaType,
    this.schema,
    this.shape = 'value',
    this.itemKey,
  });

  /// The definition of a model member annotated `@ContentType('Embedded',
  /// …)`; `null` for any other member.
  static SpecEmbeddedContent? ofField(SpecField? field) {
    if (field == null) return null;
    final annotation = field.annotation('ContentType');
    final type = field.contentType ?? annotation?.argument('type');
    if (type != 'Embedded') return null;
    String? arg(String name) {
      final v = annotation?.argument(name);
      return v is String && v.isNotEmpty ? v : null;
    }

    return SpecEmbeddedContent(
      mediaType: arg('mediaType'),
      schema: arg('schema'),
      shape: arg('shape') ?? 'value',
      itemKey: arg('itemKey'),
    );
  }

  /// The definition carried by a metadata node's content type; `null` unless
  /// it is embedded.
  static SpecEmbeddedContent? ofMeta(SomContentTypeMeta? meta) {
    if (meta == null || !meta.isEmbedded) return null;
    return SpecEmbeddedContent(
      mediaType: meta.mediaType,
      schema: meta.schema,
      shape: meta.shape ?? 'value',
      itemKey: meta.itemKey,
    );
  }

  /// Reads the DocSpecs `content:` block of section type [typeName] (DocSpecs
  /// specification, *The `content:` block*).
  ///
  /// Throws a [FormatException] naming the type for an unknown key, a missing
  /// `media-type` or `schema`, a `shape` other than `list`, `map` or `value`,
  /// and an `item-key` without `shape: list`.
  factory SpecEmbeddedContent.fromDocSpecs(String typeName, Map yaml) {
    Never fail(String message) =>
        throw FormatException("Section type '$typeName': content: $message");

    final unknown = [
      for (final k in yaml.keys)
        if (!docSpecsKeys.contains('$k')) '$k',
    ];
    if (unknown.isNotEmpty) {
      fail(
        "unknown key${unknown.length == 1 ? '' : 's'} "
        "${unknown.map((k) => "'$k'").join(', ')} "
        "(known: ${docSpecsKeys.join(', ')})",
      );
    }
    String required(String key) {
      final value = yaml[key];
      if (value is! String || value.trim().isEmpty) {
        fail("'$key' is required and must be a string");
      }
      return value.trim();
    }

    final mediaType = required('media-type');
    final schema = required('schema');
    final shapeValue = yaml['shape'];
    var shape = 'value';
    if (shapeValue != null) {
      if (shapeValue is! String || !shapes.contains(shapeValue)) {
        fail("shape '$shapeValue' is not one of list, map, value");
      }
      shape = shapeValue;
    }
    final itemKeyValue = yaml['item-key'];
    String? itemKey;
    if (itemKeyValue != null) {
      if (itemKeyValue is! String || itemKeyValue.trim().isEmpty) {
        fail("'item-key' must be a string");
      }
      if (shape != 'list')
        fail("'item-key' is allowed only with 'shape: list'");
      itemKey = itemKeyValue.trim();
    }
    return SpecEmbeddedContent(
      mediaType: mediaType,
      schema: schema,
      shape: shape,
      itemKey: itemKey,
    );
  }

  /// The address of the list entry whose [itemKey] value is [keyValue] in
  /// the section [sectionId]: `<SECTION-ID>#<key value>` (`DEPCH#DEP-3`).
  static String entryAddress(String sectionId, Object? keyValue) =>
      '$sectionId#$keyValue';
}

/// The definition of the embedded member at [path] of a document of [model];
/// `null` when [path] is no embedded content leaf.
SpecEmbeddedContent? specEmbeddedContentAt(SpecModel model, String path) {
  final res = SpecReflection(model).resolve(path);
  if (res == null || res.kind != SpecNodeKind.content) return null;
  return SpecEmbeddedContent.ofField(res.field);
}

// ---------------------------------------------------------------------------
// The fenced block of a rendition
// ---------------------------------------------------------------------------

/// The fenced `yaml` block of an embedded section's text: its content and the
/// line of its first content line; or why the text holds no single block.
class SpecEmbeddedBlock {
  /// The YAML between the fences.
  final String content;

  /// The line (1-based, in the numbering the caller gave) of [content]'s first
  /// line.
  final int contentLine;

  /// Why there is no single block; `null` when there is one.
  final String? problem;

  const SpecEmbeddedBlock._(this.content, this.contentLine) : problem = null;

  const SpecEmbeddedBlock._problem(String this.problem)
    : content = '',
      contentLine = 0;
}

/// The one fenced `yaml` block of an embedded section's text [lines] (the
/// DocSpecs specification, *Embedded YAML*: exactly one block whose language
/// is `yaml`, nothing beside it but blank lines), or why there is none.
/// [firstLine] is the line number of `lines[0]`.
SpecEmbeddedBlock findEmbeddedYamlBlock(
  List<String> lines, {
  int firstLine = 1,
}) {
  final opening = RegExp(r'^ {0,3}(`{3,}|~{3,})\s*([^\s`]*)');
  final blocks = <(int, int, String)>[];
  var i = 0;
  var outside = false;
  while (i < lines.length) {
    final match = opening.firstMatch(lines[i]);
    if (match == null) {
      if (lines[i].trim().isNotEmpty) outside = true;
      i++;
      continue;
    }
    final fence = match.group(1)!;
    final language = match.group(2)!.toLowerCase();
    final closing = RegExp(
      '^ {0,3}${RegExp.escape(fence[0])}{${fence.length},}\\s*\$',
    );
    var end = i + 1;
    while (end < lines.length && !closing.hasMatch(lines[end])) {
      end++;
    }
    if (end >= lines.length) {
      return SpecEmbeddedBlock._problem(
        'the fenced block opened on line ${firstLine + i} is never closed',
      );
    }
    blocks.add((i, end, language));
    i = end + 1;
  }
  final yamlBlocks = blocks.where((b) => b.$3 == 'yaml').toList();
  if (yamlBlocks.isEmpty) {
    return const SpecEmbeddedBlock._problem(
      'the section holds no fenced yaml block',
    );
  }
  if (yamlBlocks.length > 1) {
    return SpecEmbeddedBlock._problem(
      'the section holds ${yamlBlocks.length} fenced yaml blocks; it must '
      'hold exactly one',
    );
  }
  if (blocks.length > 1 || outside) {
    return const SpecEmbeddedBlock._problem(
      'the section holds text beside its fenced yaml block; it must hold the '
      'block alone',
    );
  }
  final (start, end, _) = yamlBlocks.single;
  return SpecEmbeddedBlock._(
    lines.sublist(start + 1, end).join('\n'),
    firstLine + start + 1,
  );
}

/// Whether a stored embedded value is rendition text rather than YAML: it
/// holds a line opening a fence at column 0 (```` ``` ```` or `~~~`), which
/// no YAML text of a value holds. Such text comes from a Markdown section
/// whose content was not one fenced `yaml` block; it is kept as written.
bool isEmbeddedRenditionText(String text) => _fenceAtColumn0.hasMatch(text);

final RegExp _fenceAtColumn0 = RegExp(r'^(```|~~~)', multiLine: true);

/// The fenced block the Markdown rendition writes for the stored YAML
/// [text]: a `yaml` fence of backticks one longer than the longest run of
/// backticks starting any line of [text] (at least three), so no line of the
/// value can close it. Rendition text ([isEmbeddedRenditionText]) is written
/// as it is.
String embeddedYamlFence(String text) {
  if (isEmbeddedRenditionText(text)) return text;
  var longest = 0;
  for (final line in text.split('\n')) {
    final m = _leadingTicks.firstMatch(line.trimLeft());
    if (m != null && m[0]!.length > longest) longest = m[0]!.length;
  }
  final fence = '`' * (longest + 1 < 3 ? 3 : longest + 1);
  return '${fence}yaml\n$text\n$fence';
}

final RegExp _leadingTicks = RegExp(r'^`+');

/// The stored text of a Markdown section's body [value] for an embedded
/// member: the inner text of its one fenced `yaml` block, else [value] as
/// written (reported by the validators as `embeddedMissing`).
String embeddedTextOfRendition(String value) {
  final block = findEmbeddedYamlBlock(value.split('\n'));
  return block.problem == null ? block.content : value;
}

// ---------------------------------------------------------------------------
// Parsing
// ---------------------------------------------------------------------------

/// An embedded YAML text read into the JSON data model.
class SpecEmbeddedParse {
  /// The value: maps with string keys (`Map<String, Object?>`), lists,
  /// strings, numbers, booleans and null. `null` too when [errors] is not
  /// empty.
  final Object? value;

  /// The line (1-based, in the text) of each node, by its JSON Pointer
  /// (`''` the root, `/0/provider`).
  final Map<String, int> lines;

  /// Why the text does not read: (message, 1-based line or `null`), in
  /// order. A message from the YAML parser itself is the parser's own and
  /// differs between runtimes; the line is the contract.
  final List<(String, int?)> errors;

  /// The line (1-based) of the first YAML comment, or `null`.
  final int? commentLine;

  const SpecEmbeddedParse._(
    this.value,
    this.lines,
    this.errors,
    this.commentLine,
  );

  /// Whether the text reads.
  bool get ok => errors.isEmpty;

  /// The line of the node at [pointer], else of its nearest ancestor that has
  /// one.
  int? lineOf(String pointer) {
    var current = pointer;
    while (true) {
      final line = lines[current];
      if (line != null) return line;
      if (current.isEmpty) return null;
      current = current.substring(0, current.lastIndexOf('/'));
    }
  }
}

/// Reads the YAML [text] of an embedded value (YAML 1.2 core schema, aliases
/// expanded, dates kept as the string written). A map key that is not a
/// string is an error at its line.
SpecEmbeddedParse parseEmbeddedYaml(String text) {
  final YamlNode node;
  try {
    node = loadYamlNode(text);
  } on YamlException catch (e) {
    return SpecEmbeddedParse._(null, const {}, [
      (
        'the YAML does not parse: ${e.message}',
        e.span == null ? null : e.span!.start.line + 1,
      ),
    ], null);
  } on Object catch (e) {
    return SpecEmbeddedParse._(null, const {}, [
      ('the YAML does not parse: $e', null),
    ], null);
  }
  final scalarSpans = <(int, int)>[];
  final errors = <(String, int?)>[];
  final lines = <String, int>{};
  Object? convert(YamlNode node, String pointer) {
    lines[pointer] = node.span.start.line + 1;
    if (node is YamlMap) {
      final result = <String, Object?>{};
      for (final entry in node.nodes.entries) {
        final keyNode = entry.key as YamlNode;
        if (keyNode is YamlScalar) {
          scalarSpans.add((keyNode.span.start.offset, keyNode.span.end.offset));
        }
        final key = keyNode is YamlScalar ? keyNode.value : null;
        if (key is! String) {
          errors.add((
            'map key ${keyNode.span.text.trim()} is not a string',
            keyNode.span.start.line + 1,
          ));
          continue;
        }
        result[key] = convert(entry.value, '$pointer/${_escapePointer(key)}');
      }
      return result;
    }
    if (node is YamlList) {
      return [
        for (var i = 0; i < node.nodes.length; i++)
          convert(node.nodes[i], '$pointer/$i'),
      ];
    }
    final scalar = node as YamlScalar;
    scalarSpans.add((scalar.span.start.offset, scalar.span.end.offset));
    final value = scalar.value;
    if (value == null || value is String || value is bool || value is num) {
      return value;
    }
    return '$value';
  }

  final value = convert(node, '');
  if (errors.isNotEmpty) {
    return SpecEmbeddedParse._(null, lines, errors, null);
  }
  return SpecEmbeddedParse._(
    value,
    lines,
    const [],
    _firstCommentLine(text, scalarSpans),
  );
}

/// The 1-based line of the first comment in [content]: a `#` at the start of
/// a line or after a space or tab that lies inside no scalar.
int? _firstCommentLine(String content, List<(int, int)> scalarSpans) {
  var offset = 0;
  final lines = content.split('\n');
  for (var line = 0; line < lines.length; line++) {
    final text = lines[line];
    for (var c = 0; c < text.length; c++) {
      if (text[c] != '#') continue;
      if (c > 0 && text[c - 1] != ' ' && text[c - 1] != '\t') continue;
      final at = offset + c;
      if (!scalarSpans.any((s) => at >= s.$1 && at < s.$2)) return line + 1;
    }
    offset += text.length + 1;
  }
  return null;
}

String _escapePointer(String key) =>
    key.replaceAll('~', '~0').replaceAll('/', '~1');

/// [value] in the JSON data model, checked: `null`, a `bool`, a `String`, a
/// finite `num`, a `List` of such values, or a `Map` with `String` keys (a
/// new `Map<String, Object?>` in the given key order). Throws an
/// [ArgumentError] for anything else.
Object? toEmbeddedJson(Object? value) {
  if (value == null || value is bool || value is String) return value;
  if (value is num) {
    if (value is double && !value.isFinite) {
      throw ArgumentError.value(value, 'value', 'not a finite number');
    }
    return value;
  }
  if (value is List) return [for (final v in value) toEmbeddedJson(v)];
  if (value is Map) {
    final out = <String, Object?>{};
    for (final e in value.entries) {
      final k = e.key;
      if (k is! String) {
        throw ArgumentError.value(k, 'value', 'a map key is not a string');
      }
      out[k] = toEmbeddedJson(e.value);
    }
    return out;
  }
  throw ArgumentError.value(
    value,
    'value',
    'not a JSON value (list, map, string, number, boolean or null)',
  );
}

// ---------------------------------------------------------------------------
// Canonical writing
// ---------------------------------------------------------------------------

/// The view of [content]'s schema the canonical writing orders keys by;
/// `null` when the content names no schema or it is not found (keys then keep
/// their given order).
SpecSchemaView? embeddedSchemaView(
  SpecEmbeddedContent? content,
  SpecSchemaResolver resolver,
) {
  final name = content?.schema;
  if (name == null) return null;
  final found = resolver.resolve(name);
  return found == null ? null : SpecSchemaView.of(resolver, found, name);
}

/// [value] (the JSON data model) as canonical YAML text, without a final line
/// break (SOM §11.3 rule 7):
///
/// - the keys of a mapping in the order [schema] declares its `properties`
///   ([SpecSchemaView.propertyOrder]; a `$ref`'d schema's first), then the
///   keys it does not name in their given order;
/// - block style, two-space indent: a nested mapping or list under its key
///   indented by two, a list item `- ` with the rest of its lines indented
///   by two (`- id: DEP-1` / `  title: …`, `- - a`); an empty list `[]`, an
///   empty mapping `{}` — the only flow style written;
/// - `null`, `true` / `false`, an integer in decimal, a float as the review
///   pass prints it ([SpecDocumentYaml.reviewScalar]);
/// - a string plain when [isPlainYamlScalar] allows it and the YAML 1.2 core
///   schema reads it as a string; a string with line breaks as a `|-` block
///   when [isEmbeddedBlockString] allows it (verified by reading it back);
///   every other string double-quoted ([embeddedDoubleQuoted]). A mapping key
///   is written the same way, never as a block.
String writeEmbeddedYaml(Object? value, {SpecSchemaView? schema}) {
  final lines = embeddedYamlLines(value, schema);
  if (value is List || value is Map) return lines.join('\n');
  return [lines.first, ...lines.skip(1).map(_indent)].join('\n');
}

/// The canonical lines of [value] as a mapping value or list item lays them
/// out: the first line follows `key: ` or `- `; every further line is
/// indented by two by the caller (a block scalar's text lines come
/// unindented). A non-empty list or mapping starts on its own line under its
/// key.
List<String> embeddedYamlLines(Object? value, [SpecSchemaView? schema]) {
  if (value is List) {
    if (value.isEmpty) return const ['[]'];
    final items = schema?.items;
    final out = <String>[];
    for (final item in value) {
      final lines = embeddedYamlLines(item, items);
      out.add('- ${lines.first}');
      out.addAll(lines.skip(1).map(_indent));
    }
    return out;
  }
  if (value is Map) {
    if (value.isEmpty) return const ['{}'];
    final order = schema?.propertyOrder ?? const <String>[];
    final keys = <String>[
      for (final k in order)
        if (value.containsKey(k)) k,
      for (final k in value.keys)
        if (!order.contains('$k')) '$k',
    ];
    final out = <String>[];
    for (final key in keys) {
      final child = value[key];
      final lines = embeddedYamlLines(child, schema?.child(key));
      final rendered = _keyText(key);
      if ((child is List && child.isNotEmpty) ||
          (child is Map && child.isNotEmpty)) {
        out.add('$rendered:');
        out.addAll(lines.map(_indent));
      } else {
        out.add('$rendered: ${lines.first}');
        out.addAll(lines.skip(1).map(_indent));
      }
    }
    return out;
  }
  return _scalarLines(value);
}

String _indent(String line) => line.isEmpty ? '' : '  $line';

String _keyText(String key) =>
    _isPlainString(key) ? key : embeddedDoubleQuoted(key);

List<String> _scalarLines(Object? value) {
  if (value == null) return const ['null'];
  if (value is bool || value is num) {
    return [SpecDocumentYaml.reviewScalar(value)];
  }
  if (value is String) {
    if (_isPlainString(value)) return [value];
    if (isEmbeddedBlockString(value)) {
      final lines = value.split('\n');
      if (_blockReadsBack(lines, value)) return ['|-', ...lines];
    }
    return [embeddedDoubleQuoted(value)];
  }
  throw ArgumentError.value(value, 'value', 'not a JSON value');
}

/// Whether [s] is written plain: [isPlainYamlScalar] allows it and the YAML
/// 1.2 core schema reads it as a string (not `true`, `42`, `null`, …).
bool _isPlainString(String s) =>
    isPlainYamlScalar(s) &&
    !_coreNull.hasMatch(s) &&
    !_coreBool.hasMatch(s) &&
    !_coreInt.hasMatch(s) &&
    !_coreFloat.hasMatch(s);

final RegExp _coreNull = RegExp(r'^(~|null|Null|NULL)$');
final RegExp _coreBool = RegExp(r'^(true|True|TRUE|false|False|FALSE)$');
final RegExp _coreInt = RegExp(r'^([-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$');
final RegExp _coreFloat = RegExp(
  r'^([-+]?(\.[0-9]+|[0-9]+(\.[0-9]*)?)([eE][-+]?[0-9]+)?|[-+]?\.(inf|Inf|INF)|\.(nan|NaN|NAN))$',
);

/// Whether the string [s] may be written as a `|-` block: it holds a line
/// break and does not end with one; it holds no control character but the
/// line break and tab (none below U+0020 otherwise, none from U+007F to
/// U+009F, no U+FEFF, U+2028, U+2029); its first non-empty line does not
/// start with a space; and no line is made of spaces and tabs alone.
bool isEmbeddedBlockString(String s) {
  if (!s.contains('\n') || s.endsWith('\n')) return false;
  for (final c in s.runes) {
    if (c == 0x0a || c == 0x09) continue;
    if (c < 0x20 ||
        (c >= 0x7f && c <= 0x9f) ||
        c == 0xfeff ||
        c == 0x2028 ||
        c == 0x2029) {
      return false;
    }
  }
  final lines = s.split('\n');
  for (final line in lines) {
    if (line.isNotEmpty && line.trim().isEmpty) return false;
  }
  final first = lines.firstWhere((l) => l.isNotEmpty, orElse: () => '');
  return !first.startsWith(' ');
}

bool _blockReadsBack(List<String> lines, String value) {
  try {
    final text = '_v: |-\n${lines.map(_indent).join('\n')}\n';
    final parsed = loadYaml(text);
    return parsed is Map && parsed['_v'] == value;
  } on Object {
    return false;
  }
}

/// [s] as a double-quoted YAML scalar: `"` and `\` escaped with a backslash;
/// line feed, tab, carriage return, backspace and form feed as `\n`, `\t`,
/// `\r`, `\b`, `\f`; every other character below U+0020, from U+007F to
/// U+009F, U+FEFF, U+2028, U+2029 and an unpaired surrogate as `\u` and four
/// lower-case hex digits; everything else as it is.
String embeddedDoubleQuoted(String s) {
  final b = StringBuffer('"');
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    if (c >= 0xd800 && c <= 0xdbff) {
      if (i + 1 < s.length) {
        final next = s.codeUnitAt(i + 1);
        if (next >= 0xdc00 && next <= 0xdfff) {
          b
            ..writeCharCode(c)
            ..writeCharCode(next);
          i++;
          continue;
        }
      }
      b.write(_hex(c));
      continue;
    }
    if (c >= 0xdc00 && c <= 0xdfff) {
      b.write(_hex(c));
      continue;
    }
    switch (c) {
      case 0x22:
        b.write(r'\"');
      case 0x5c:
        b.write(r'\\');
      case 0x0a:
        b.write(r'\n');
      case 0x09:
        b.write(r'\t');
      case 0x0d:
        b.write(r'\r');
      case 0x08:
        b.write(r'\b');
      case 0x0c:
        b.write(r'\f');
      default:
        if (c < 0x20 ||
            (c >= 0x7f && c <= 0x9f) ||
            c == 0xfeff ||
            c == 0x2028 ||
            c == 0x2029) {
          b.write(_hex(c));
        } else {
          b.writeCharCode(c);
        }
    }
  }
  b.write('"');
  return b.toString();
}

String _hex(int c) => '\\u${c.toRadixString(16).padLeft(4, '0')}';

// ---------------------------------------------------------------------------
// Checking
// ---------------------------------------------------------------------------

/// One finding of an embedded value: its [code], its [message] and the
/// [line] it concerns (in the numbering the check was given), when known.
class SpecEmbeddedFinding {
  /// The finding's code: one of the `embedded…` [SpecValidationCode]s.
  final SpecValidationCode code;

  /// What is wrong. For `embeddedParse` from the YAML parser the text after
  /// `the YAML does not parse: ` is the parser's own.
  final String message;

  /// The line it concerns, or `null` (the section as a whole).
  final int? line;

  /// Creates a finding.
  const SpecEmbeddedFinding(this.code, this.message, [this.line]);

  /// Whether it is a warning: only `embeddedComments` is.
  bool get isWarning => code == SpecValidationCode.embeddedComments;

  @override
  String toString() =>
      '[${code.name}]${line == null ? '' : ' line $line'}: $message';
}

/// The findings of an embedded YAML [text] (the content of its fenced block,
/// whose first line is line [firstLine]) of a member defined by [content] in
/// the section [sectionId] — the DocSpecs checks, in this order: the parse
/// (`embeddedParse`, and nothing else then), the comments
/// (`embeddedComments`), then [checkEmbeddedValue].
List<SpecEmbeddedFinding> checkEmbeddedYaml(
  String text,
  SpecEmbeddedContent content, {
  required SpecSchemaResolver resolver,
  required String sectionId,
  int firstLine = 1,
}) {
  int? doc(int? yamlLine) => yamlLine == null ? null : firstLine + yamlLine - 1;
  final parsed = parseEmbeddedYaml(text);
  if (!parsed.ok) {
    return [
      for (final (message, line) in parsed.errors)
        SpecEmbeddedFinding(
          SpecValidationCode.embeddedParse,
          message,
          doc(line),
        ),
    ];
  }
  return [
    if (parsed.commentLine != null)
      SpecEmbeddedFinding(
        SpecValidationCode.embeddedComments,
        'the YAML block holds comments, which a canonical write drops; a '
        'remark belongs in a notes field',
        doc(parsed.commentLine),
      ),
    ...checkEmbeddedValue(
      parsed.value,
      content,
      resolver: resolver,
      sectionId: sectionId,
      lineOf: (pointer) => doc(parsed.lineOf(pointer)),
    ),
  ];
}

/// The findings of a parsed embedded [value], in this order: the shape (an
/// `embeddedSchema` at `$`), the item key (`embeddedDuplicateKey`: an entry
/// without the key, a key value that repeats — reported at the repeat), then
/// the schema — `embeddedSchemaNotFound` when it or a schema it `$ref`s is
/// not found, else each unsupported keyword met
/// (`embeddedSchemaUnsupported`) and each error (`embeddedSchema`,
/// `<JSON path>: <message>`). [lineOf] maps a JSON Pointer to its line.
List<SpecEmbeddedFinding> checkEmbeddedValue(
  Object? value,
  SpecEmbeddedContent content, {
  required SpecSchemaResolver resolver,
  required String sectionId,
  int? Function(String pointer)? lineOf,
}) {
  int? line(String pointer) => lineOf?.call(pointer);
  final findings = <SpecEmbeddedFinding>[];

  final fits = switch (content.shape) {
    'list' => value is List,
    'map' => value is Map,
    _ => true,
  };
  if (!fits) {
    findings.add(
      SpecEmbeddedFinding(
        SpecValidationCode.embeddedSchema,
        '\$: the value must be a ${content.shape} (shape: ${content.shape}), '
        'not ${_jsonTypeArticle(value)}',
        line(''),
      ),
    );
  }

  final itemKey = content.itemKey;
  if (itemKey != null && value is List) {
    final seen = <String, int?>{};
    for (var i = 0; i < value.length; i++) {
      final entry = value[i];
      final entryLine = line('/$i');
      if (entry is! Map || !entry.containsKey(itemKey)) {
        findings.add(
          SpecEmbeddedFinding(
            SpecValidationCode.embeddedDuplicateKey,
            '\$[$i]: the entry has no $itemKey',
            entryLine,
          ),
        );
        continue;
      }
      final keyValue = _keyString(entry[itemKey]);
      if (seen.containsKey(keyValue)) {
        findings.add(
          SpecEmbeddedFinding(
            SpecValidationCode.embeddedDuplicateKey,
            '${SpecEmbeddedContent.entryAddress(sectionId, keyValue)}: '
            '$itemKey $keyValue repeats${_lines(seen[keyValue], entryLine)}',
            entryLine,
          ),
        );
      } else {
        seen[keyValue] = entryLine;
      }
    }
  }

  final name = content.schema;
  if (name == null) {
    findings.add(
      const SpecEmbeddedFinding(
        SpecValidationCode.embeddedSchemaNotFound,
        'the member names no schema',
      ),
    );
    return findings;
  }
  final root = resolver.resolve(name);
  if (root == null) {
    findings.add(
      SpecEmbeddedFinding(
        SpecValidationCode.embeddedSchemaNotFound,
        'the schema $name is neither a readable path nor a known \$id',
      ),
    );
    return findings;
  }
  final checker = SpecJsonSchemaChecker(resolver);
  final missing = checker.missingReference(root, name);
  if (missing != null) {
    findings.add(
      SpecEmbeddedFinding(SpecValidationCode.embeddedSchemaNotFound, missing),
    );
    return findings;
  }
  final result = checker.check(value, root, name);
  for (final u in result.unsupported) {
    findings.add(
      SpecEmbeddedFinding(
        SpecValidationCode.embeddedSchemaUnsupported,
        u.message,
      ),
    );
  }
  for (final e in result.errors) {
    findings.add(
      SpecEmbeddedFinding(
        SpecValidationCode.embeddedSchema,
        '${e.path}: ${e.message}',
        line(e.pointer),
      ),
    );
  }
  return findings;
}

/// ` (lines A and B)` naming the lines of a repeated key, `?` for one not
/// known; empty when neither is (a value written by [SpecDocumentEmbedded.setEmbedded]).
String _lines(int? first, int? second) => first == null && second == null
    ? ''
    : ' (lines ${first ?? '?'} and ${second ?? '?'})';

/// An item key value as the address and the messages write it: a string as
/// it is, any other value as canonical YAML.
String _keyString(Object? v) =>
    v is String ? v : SpecDocumentYaml.reviewScalar(v ?? 'null');

String _jsonTypeArticle(Object? value) => switch (value) {
  null => 'null',
  List() => 'a list',
  Map() => 'a map',
  String() => 'a string',
  bool() => 'a boolean',
  num() => 'a number',
  _ => 'a value',
};

/// The findings of a stored embedded value [text] of the member [content] in
/// section [sectionId] (the instance tier, SOM §9 phase 11): `embeddedMissing`
/// for an empty value, and for rendition text ([isEmbeddedRenditionText])
/// whose content is not one fenced `yaml` block (else its block is checked,
/// lines counted in [text]); otherwise [checkEmbeddedYaml], lines counted in
/// the YAML text.
List<SpecEmbeddedFinding> checkEmbeddedStored(
  String text,
  SpecEmbeddedContent content, {
  required SpecSchemaResolver resolver,
  required String sectionId,
}) {
  if (text.trim().isEmpty) {
    return const [
      SpecEmbeddedFinding(
        SpecValidationCode.embeddedMissing,
        'the member holds no value',
      ),
    ];
  }
  if (isEmbeddedRenditionText(text)) {
    final block = findEmbeddedYamlBlock(text.split('\n'));
    if (block.problem != null) {
      return [
        SpecEmbeddedFinding(SpecValidationCode.embeddedMissing, block.problem!),
      ];
    }
    return checkEmbeddedYaml(
      block.content,
      content,
      resolver: resolver,
      sectionId: sectionId,
      firstLine: block.contentLine,
    );
  }
  return checkEmbeddedYaml(
    text,
    content,
    resolver: resolver,
    sectionId: sectionId,
  );
}

// ---------------------------------------------------------------------------
// The API on SpecDocument
// ---------------------------------------------------------------------------

/// An embedded value that was not read or not written; nothing was changed.
class SpecEmbeddedException implements Exception {
  /// Why: `embeddedParse` (the stored text does not read), `embeddedSchema`,
  /// `embeddedDuplicateKey` or `embeddedSchemaNotFound` (the value was not
  /// written).
  final SpecValidationCode code;

  /// The document path.
  final String path;

  /// What is wrong.
  final String message;

  /// The findings behind it, in order.
  final List<SpecEmbeddedFinding> findings;

  /// Creates the exception.
  const SpecEmbeddedException(
    this.code,
    this.path,
    this.message, [
    this.findings = const [],
  ]);

  @override
  String toString() => 'SpecEmbeddedException(${code.name}) $path: $message';
}

/// The section id an embedded value at [path] reports its entries under
/// (`DEPCH` in `DEPCH#DEP-3`): the stored id of the item it belongs to, else
/// the owner's section id, else the owner's path segment.
String specEmbeddedSectionId(SpecModel model, SpecDocument doc, String path) {
  final slash = path.lastIndexOf('/');
  if (slash <= 0) return path;
  final owner = path.substring(0, slash);
  final stored = doc.itemSectionId(owner);
  if (stored != null) return stored;
  final res = SpecReflection(model).resolve(owner);
  return res?.field?.sectionId ??
      res?.targetClass?.sectionId ??
      (res != null && res.field == null ? res.root.sectionId : null) ??
      owner.substring(owner.lastIndexOf('/') + 1);
}

/// Embedded values of a [SpecDocument] (SOM §11.3 rule 7).
extension SpecDocumentEmbedded on SpecDocument {
  /// The parsed value at [path] (lists, `Map<String, Object?>`s, strings,
  /// numbers, booleans, null); `null` when the path holds nothing. Throws a
  /// [SpecEmbeddedException] — `embeddedParse`, or `embeddedMissing` for
  /// rendition text — when the stored text does not read.
  Object? embedded(String path) {
    final text = content(path);
    if (text == null || text.isEmpty) return null;
    if (isEmbeddedRenditionText(text)) {
      throw SpecEmbeddedException(
        SpecValidationCode.embeddedMissing,
        path,
        'the stored text is not YAML but a section body that is not one '
        'fenced yaml block',
      );
    }
    final parsed = parseEmbeddedYaml(text);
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
    return parsed.value;
  }

  /// Writes [value] (the JSON data model, [toEmbeddedJson]) at the embedded
  /// member [path] of a document of [model] as canonical YAML
  /// ([writeEmbeddedYaml], keys in its schema's order). Every runtime writer
  /// of an embedded value goes through here.
  ///
  /// Refused with a [SpecEmbeddedException], nothing written:
  /// `embeddedParse` when the text stored there does not read (it is never
  /// rewritten unread); `embeddedSchema`, `embeddedDuplicateKey` or
  /// `embeddedSchemaNotFound` when [value] does not pass [checkEmbeddedValue]
  /// (an unsupported keyword alone does not refuse it). Throws an
  /// [ArgumentError] when [path] is no embedded member or [value] is no JSON
  /// value. [schemas] finds the schema (default: the bundled copies).
  void setEmbedded(
    String path,
    Object? value, {
    required SpecModel model,
    SpecSchemaResolver? schemas,
  }) {
    final def = specEmbeddedContentAt(model, path);
    if (def == null) {
      throw ArgumentError.value(path, 'path', 'is no embedded member');
    }
    final existing = content(path);
    if (existing != null && existing.isNotEmpty) {
      final parsed = isEmbeddedRenditionText(existing)
          ? null
          : parseEmbeddedYaml(existing);
      if (parsed == null || !parsed.ok) {
        throw SpecEmbeddedException(
          SpecValidationCode.embeddedParse,
          path,
          'the stored block does not parse; it is not overwritten',
          [
            for (final (m, l) in parsed?.errors ?? const <(String, int?)>[])
              SpecEmbeddedFinding(SpecValidationCode.embeddedParse, m, l),
          ],
        );
      }
    }
    final json = toEmbeddedJson(value);
    final resolver = schemas ?? SpecSchemaResolver();
    final refusing = [
      for (final f in checkEmbeddedValue(
        json,
        def,
        resolver: resolver,
        sectionId: specEmbeddedSectionId(model, this, path),
      ))
        if (f.code != SpecValidationCode.embeddedSchemaUnsupported) f,
    ];
    if (refusing.isNotEmpty) {
      throw SpecEmbeddedException(
        refusing.first.code,
        path,
        refusing.first.message,
        refusing,
      );
    }
    setContent(
      path,
      writeEmbeddedYaml(json, schema: embeddedSchemaView(def, resolver)),
    );
  }

  /// The entry of the list at the embedded member [path] whose item key
  /// value is [key] (the `DEPCH#DEP-3` address); `null` when none has it.
  /// Throws an [ArgumentError] when the member has no item key, and what
  /// [embedded] throws.
  Map<String, Object?>? embeddedEntry(
    String path,
    String key, {
    required SpecModel model,
  }) {
    final itemKey = specEmbeddedContentAt(model, path)?.itemKey;
    if (itemKey == null) {
      throw ArgumentError.value(path, 'path', 'is no embedded list with a key');
    }
    final value = embedded(path);
    if (value is! List) return null;
    for (final entry in value) {
      if (entry is Map<String, Object?> &&
          entry.containsKey(itemKey) &&
          _keyString(entry[itemKey]) == key) {
        return entry;
      }
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// Every writer through the canonical writing
// ---------------------------------------------------------------------------

/// The embedded members of a document's model, bound to the document
/// ([SpecDocument.embeddedBinding]) so that every write of one goes through
/// the canonical writing: `doc.embeddedBinding = SpecEmbeddedBinding(model)`.
class SpecEmbeddedBinding {
  /// The model the document is of; `null` for a binding made from a
  /// metadata tree ([SpecEmbeddedBinding.ofTree]).
  final SpecModel? model;

  /// The metadata tree of the document's root, for a binding made from one.
  final SomMetaTree? tree;

  /// Where the schemas are found.
  final SpecSchemaResolver schemas;

  final Map<String, SpecEmbeddedContent?> _defs = {};

  /// Binds [model]'s embedded members; [schemas] defaults to the bundled
  /// copies.
  SpecEmbeddedBinding(SpecModel this.model, {SpecSchemaResolver? schemas})
    : tree = null,
      schemas = schemas ?? SpecSchemaResolver();

  /// Binds the embedded members of the root [tree] describes — what a typed
  /// facade holds. [SpecDocument.fromYaml] binds a document this way when
  /// its tree has an embedded member.
  SpecEmbeddedBinding.ofTree(
    SomMetaTree this.tree, {
    SpecSchemaResolver? schemas,
  }) : model = null,
       schemas = schemas ?? SpecSchemaResolver();

  /// Whether [tree] holds an embedded member anywhere.
  static bool treeHasEmbedded(SomMetaTree tree) {
    bool walk(SomMetaNode n) {
      if (n.contentType?.isEmbedded ?? false) return true;
      for (final c in n.children) {
        if (!c.recursive && walk(c)) return true;
      }
      final e = n.elementNode;
      return e != null && walk(e);
    }

    return walk(tree.root);
  }

  /// The definition of the embedded member at [path]; `null` for any other
  /// path.
  SpecEmbeddedContent? contentAt(String path) => _defs.putIfAbsent(path, () {
    final m = model;
    if (m != null) return specEmbeddedContentAt(m, path);
    final node = tree!.byPath(path);
    if (node == null || node.kind != SomMetaKind.content) return null;
    return SpecEmbeddedContent.ofMeta(node.contentType);
  });

  /// The section id the entries of the member at [path] are addressed under
  /// ([specEmbeddedSectionId]).
  String sectionIdAt(SpecDocument doc, String path) {
    final m = model;
    if (m != null) return specEmbeddedSectionId(m, doc, path);
    final slash = path.lastIndexOf('/');
    if (slash <= 0) return path;
    final owner = path.substring(0, slash);
    final node = tree!.byPath(owner);
    return doc.itemSectionId(owner) ??
        node?.sectionId ??
        node?.classSectionId ??
        owner.substring(owner.lastIndexOf('/') + 1);
  }

  /// The canonical text of [text] written at the embedded member [path] of
  /// [doc], checked as [SpecDocumentEmbedded.setEmbedded] checks a value.
  /// Throws a [SpecEmbeddedException]: `embeddedParse` when [text] is not
  /// YAML (rendition text, a parse error) or a review mark in it stands
  /// outside a text value (the canonical writing would not keep it as
  /// written, [embeddedCanonicalText]); `embeddedSchema`,
  /// `embeddedDuplicateKey` or `embeddedSchemaNotFound` when the value does
  /// not pass.
  String canonical(SpecDocument doc, String path, String text) {
    final def = contentAt(path);
    if (def == null) return text;
    final parsed = _readOrThrow(path, text);
    final refusing = [
      for (final f in checkEmbeddedValue(
        parsed.value,
        def,
        resolver: schemas,
        sectionId: sectionIdAt(doc, path),
        lineOf: parsed.lineOf,
      ))
        if (f.code != SpecValidationCode.embeddedSchemaUnsupported) f,
    ];
    if (refusing.isNotEmpty) {
      throw SpecEmbeddedException(
        refusing.first.code,
        path,
        refusing.first.message,
        refusing,
      );
    }
    final out = writeEmbeddedYaml(
      parsed.value,
      schema: embeddedSchemaView(def, schemas),
    );
    if (!_sameMarks(text, out)) {
      throw SpecEmbeddedException(
        SpecValidationCode.embeddedParse,
        path,
        'a review mark stands outside a text value of the YAML; the value '
        'cannot be written canonically',
      );
    }
    return out;
  }
}

SpecEmbeddedParse _readOrThrow(String path, String text) {
  if (isEmbeddedRenditionText(text)) {
    throw SpecEmbeddedException(
      SpecValidationCode.embeddedParse,
      path,
      'the value is a section body, not YAML',
    );
  }
  final parsed = parseEmbeddedYaml(text);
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
  return parsed;
}

/// Whether [a] and [b] hold the same review marks, markup for markup.
bool _sameMarks(String a, String b) {
  if (!a.contains('{') && !b.contains('{')) return true;
  final ma = [for (final m in reviewMarks(a)) m.markup];
  final mb = [for (final m in reviewMarks(b)) m.markup];
  if (ma.length != mb.length) return false;
  for (var i = 0; i < ma.length; i++) {
    if (ma[i] != mb[i]) return false;
  }
  return true;
}

/// The canonical text of [text] at [path] of a document of [model], for the
/// writers that carry a value over as it is (a rename of an id, a merge of
/// review copies, a strip of the notation): the canonical writing
/// ([writeEmbeddedYaml], keys in the schema's order) when [path] is an
/// embedded member, [text] reads as YAML and every review mark in it stays
/// as written; `null` otherwise — the text is then kept as written and the
/// validators report it. The schema is not checked here.
String? embeddedCanonicalText(
  SpecModel model,
  String path,
  String text, {
  SpecSchemaResolver? schemas,
}) {
  final def = specEmbeddedContentAt(model, path);
  if (def == null || text.isEmpty || isEmbeddedRenditionText(text)) {
    return null;
  }
  final parsed = parseEmbeddedYaml(text);
  if (!parsed.ok) return null;
  final out = writeEmbeddedYaml(
    parsed.value,
    schema: embeddedSchemaView(def, schemas ?? SpecSchemaResolver()),
  );
  return _sameMarks(text, out) ? out : null;
}
