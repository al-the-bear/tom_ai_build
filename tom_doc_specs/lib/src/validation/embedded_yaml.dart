import 'package:schema_engine/schema_engine.dart' as se;
import 'package:yaml/yaml.dart';

import '../models/schema/embedded_content_def.dart';
import '../models/spec_section.dart';
import '../schema/json_schema_registry.dart';
import 'validation_error.dart';

/// The finding codes of embedded YAML sections (DocSpecs specification,
/// *Embedded YAML*, Findings).
abstract final class EmbeddedYamlCodes {
  /// No fenced `yaml` block, more than one, or text beside the block.
  static const missing = 'embeddedMissing';

  /// The YAML does not parse, or a map key is not a string.
  static const parse = 'embeddedParse';

  /// One per schema error; also a top level that does not fit `shape`.
  static const schema = 'embeddedSchema';

  /// A list entry without its item key, or a key value that repeats.
  static const duplicateKey = 'embeddedDuplicateKey';

  /// The schema is neither a readable path nor a known `$id` (or a `$ref` in
  /// it names one that is neither).
  static const schemaNotFound = 'embeddedSchemaNotFound';

  /// The block holds YAML comments, which a canonical write drops (a warning).
  static const comments = 'embeddedComments';
}

/// The value of an embedded YAML block in the JSON data model, with the
/// document line of every node.
class EmbeddedYamlValue {
  /// The value: maps with string keys, lists, strings, numbers, booleans and
  /// null.
  final Object? value;

  /// The document line (1-based) of each node, by its JSON Pointer
  /// (`''` the root, `/0/provider`).
  final Map<String, int> lines;

  /// Creates a value.
  const EmbeddedYamlValue(this.value, this.lines);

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

/// Checks the embedded YAML sections of one document (DocSpecs
/// specification, *Embedded YAML*): the one fenced `yaml` block, its parse,
/// the schema, the shape and the item key, and its comments.
///
/// One checker serves one document: it keeps the schemas it compiled.
class EmbeddedYamlChecker {
  /// Where the schemas are found.
  final JsonSchemaRegistry registry;

  final Map<String, _Compiled> _compiled = {};

  /// Creates a checker that finds its schemas through [registry].
  EmbeddedYamlChecker(this.registry);

  /// The findings of [section], a section of a type whose `content:` block
  /// is [content]. Each is a [ValidationError] of category
  /// [ValidationErrorCategory.embedded] with its code.
  List<ValidationError> check(SpecSection section, EmbeddedContentDef content) {
    final findings = <ValidationError>[];
    ValidationError finding(
      String code,
      String message,
      int? line, {
      ValidationSeverity severity = ValidationSeverity.error,
    }) => ValidationError(
      message: message,
      lineNumber: line ?? section.lineNumber,
      sectionId: section.id,
      category: ValidationErrorCategory.embedded,
      code: code,
      severity: severity,
    );

    final block = findBlock(section);
    if (block.problem != null) {
      return [finding(EmbeddedYamlCodes.missing, block.problem!, null)];
    }
    int? docLine(int yamlLine) =>
        block.firstLine == null ? null : block.firstLine! + yamlLine;

    // Parse, keeping spans.
    final YamlNode node;
    try {
      node = loadYamlNode(block.content);
    } on YamlException catch (e) {
      final line = e.span == null ? null : docLine(e.span!.start.line);
      return [
        finding(
          EmbeddedYamlCodes.parse,
          'the YAML does not parse: ${e.message}',
          line,
        ),
      ];
    }

    // Convert to the JSON data model.
    final scalarSpans = <(int, int)>[];
    final parseFindings = <ValidationError>[];
    final lines = <String, int>{};
    Object? convert(YamlNode node, String pointer) {
      final line = docLine(node.span.start.line);
      if (line != null) lines[pointer] = line;
      if (node is YamlMap) {
        final result = <String, Object?>{};
        for (final entry in node.nodes.entries) {
          final keyNode = entry.key as YamlNode;
          if (keyNode is YamlScalar) {
            scalarSpans.add((
              keyNode.span.start.offset,
              keyNode.span.end.offset,
            ));
          }
          final key = keyNode is YamlScalar ? keyNode.value : null;
          if (key is! String) {
            parseFindings.add(
              finding(
                EmbeddedYamlCodes.parse,
                'map key ${keyNode.span.text.trim()} is not a string',
                docLine(keyNode.span.start.line),
              ),
            );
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
    if (parseFindings.isNotEmpty) return parseFindings;
    final embedded = EmbeddedYamlValue(value, lines);

    // Comments: a `#` that starts a comment lies outside every scalar.
    final commentLine = _firstCommentLine(block.content, scalarSpans);
    if (commentLine != null) {
      findings.add(
        finding(
          EmbeddedYamlCodes.comments,
          'the YAML block holds comments, which a canonical write drops; '
          'a remark belongs in a notes field',
          docLine(commentLine),
          severity: ValidationSeverity.warning,
        ),
      );
    }

    // Shape.
    final shapeFits = switch (content.shape) {
      EmbeddedShape.list => value is List,
      EmbeddedShape.map => value is Map,
      EmbeddedShape.value => true,
    };
    if (!shapeFits) {
      findings.add(
        finding(
          EmbeddedYamlCodes.schema,
          '\$: the value must be a ${content.shape.name} '
          '(shape: ${content.shape.name}), not ${_jsonType(value)}',
          embedded.lineOf(''),
        ),
      );
    }

    // Item key.
    final itemKey = content.itemKey;
    if (itemKey != null && value is List) {
      final seen = <String, int?>{};
      for (var i = 0; i < value.length; i++) {
        final entry = value[i];
        final entryLine = embedded.lineOf('/$i');
        if (entry is! Map || !entry.containsKey(itemKey)) {
          findings.add(
            finding(
              EmbeddedYamlCodes.duplicateKey,
              '\$[$i]: the entry has no $itemKey',
              entryLine,
            ),
          );
          continue;
        }
        final keyValue = '${entry[itemKey]}';
        if (seen.containsKey(keyValue)) {
          final first = seen[keyValue];
          findings.add(
            finding(
              EmbeddedYamlCodes.duplicateKey,
              '${EmbeddedContentDef.entryAddress(section.id, keyValue)}: '
              '$itemKey $keyValue repeats (lines ${first ?? '?'} and '
              '${entryLine ?? '?'})',
              entryLine,
            ),
          );
        } else {
          seen[keyValue] = entryLine;
        }
      }
    }

    // Schema.
    final compiled = _compile(content.schema);
    if (compiled.notFound != null) {
      findings.add(
        finding(EmbeddedYamlCodes.schemaNotFound, compiled.notFound!, null),
      );
    } else if (compiled.invalid != null) {
      findings.add(finding(EmbeddedYamlCodes.schema, compiled.invalid!, null));
    } else {
      for (final error in compiled.schema!.errors(value)) {
        findings.add(
          finding(
            EmbeddedYamlCodes.schema,
            '${jsonPath(error.instancePath, value)}: ${error.message}',
            embedded.lineOf(error.instancePath),
          ),
        );
      }
    }
    return findings;
  }

  _Compiled _compile(String schemaValue) => _compiled.putIfAbsent(
    schemaValue,
    () {
      final resolved = registry.resolve(schemaValue);
      if (resolved == null) {
        return _Compiled.notFound(
          'the schema $schemaValue is neither a readable path nor a known \$id',
        );
      }
      try {
        final resources = registry.resourcesFor(resolved.schema, resolved.uri);
        final compiled = se.JsonSchema.fromJson(resolved.schema).compile(
          options: se.SchemaOptions(resources: resources),
          baseUri: resolved.uri,
        );
        return _Compiled(compiled);
      } on se.ReferenceException catch (e) {
        return _Compiled.notFound(
          'the schema $schemaValue refers to ${e.reference}, which is neither '
          'a readable path nor a known \$id',
        );
      } on se.SchemaException catch (e) {
        return _Compiled.invalid(
          'the schema $schemaValue is not a valid JSON Schema '
          '(at ${e.schemaPath.isEmpty ? '/' : e.schemaPath}): ${e.message}',
        );
      }
    },
  );

  /// The one fenced `yaml` block of [section]'s text, or why there is none.
  static EmbeddedYamlBlock findBlock(SpecSection section) {
    const missing = EmbeddedYamlBlock._problem;
    final text = section.text;
    if (text.trim().isEmpty) {
      return missing('the section holds no fenced yaml block');
    }
    final lines = text.split('\n');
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
        return missing(
          'the fenced block opened on line ${_line(section, i)} '
          'is never closed',
        );
      }
      blocks.add((i, end, language));
      i = end + 1;
    }
    final yamlBlocks = blocks.where((b) => b.$3 == 'yaml').toList();
    if (yamlBlocks.isEmpty) {
      return missing('the section holds no fenced yaml block');
    }
    if (yamlBlocks.length > 1) {
      return missing(
        'the section holds ${yamlBlocks.length} fenced yaml '
        'blocks; it must hold exactly one',
      );
    }
    if (blocks.length > 1 || outside) {
      return missing(
        'the section holds text beside its fenced yaml block; '
        'it must hold the block alone',
      );
    }
    final (start, end, _) = yamlBlocks.single;
    final first = section.textLineNumber;
    return EmbeddedYamlBlock._(
      lines.sublist(start + 1, end).join('\n'),
      first == null ? null : first + start + 1,
    );
  }

  static int? _line(SpecSection section, int textLine) =>
      section.textLineNumber == null
      ? null
      : section.textLineNumber! + textLine;

  /// The 0-based line of the first comment in [content]: a `#` at the start
  /// of a line or after whitespace that lies inside no scalar.
  static int? _firstCommentLine(String content, List<(int, int)> scalarSpans) {
    var offset = 0;
    final lines = content.split('\n');
    for (var line = 0; line < lines.length; line++) {
      final text = lines[line];
      for (var c = 0; c < text.length; c++) {
        if (text[c] != '#') continue;
        if (c > 0 && text[c - 1] != ' ' && text[c - 1] != '\t') continue;
        final at = offset + c;
        final inScalar = scalarSpans.any((s) => at >= s.$1 && at < s.$2);
        if (!inScalar) return line;
      }
      offset += text.length + 1;
    }
    return null;
  }

  /// The JSON path of the JSON Pointer [pointer] into [value]: `$`,
  /// `$[0].provider`, `$['a key']`.
  static String jsonPath(String pointer, Object? value) {
    if (pointer.isEmpty) return r'$';
    final buffer = StringBuffer(r'$');
    Object? current = value;
    for (final raw in pointer.substring(1).split('/')) {
      final segment = raw.replaceAll('~1', '/').replaceAll('~0', '~');
      if (current is List) {
        buffer.write('[$segment]');
        final index = int.tryParse(segment);
        current = index != null && index < current.length
            ? current[index]
            : null;
      } else {
        if (RegExp(r'^[A-Za-z_][A-Za-z0-9_\-]*$').hasMatch(segment)) {
          buffer.write('.$segment');
        } else {
          buffer.write("['${segment.replaceAll("'", r"\'")}']");
        }
        current = current is Map ? current[segment] : null;
      }
    }
    return buffer.toString();
  }

  static String _escapePointer(String key) =>
      key.replaceAll('~', '~0').replaceAll('/', '~1');

  static String _jsonType(Object? value) => switch (value) {
    null => 'null',
    List() => 'a list',
    Map() => 'a map',
    String() => 'a string',
    bool() => 'a boolean',
    num() => 'a number',
    _ => 'a value',
  };
}

/// The fenced `yaml` block of an embedded YAML section: its content and the
/// document line of its first content line; or why the section has none.
class EmbeddedYamlBlock {
  /// The YAML between the fences.
  final String content;

  /// The document line (1-based) of [content]'s first line; `null` when the
  /// section was not read from a file.
  final int? firstLine;

  /// Why there is no single block; `null` when there is one.
  final String? problem;

  const EmbeddedYamlBlock._(this.content, this.firstLine) : problem = null;

  const EmbeddedYamlBlock._problem(String this.problem)
    : content = '',
      firstLine = null;
}

class _Compiled {
  final se.CompiledSchema? schema;
  final String? notFound;
  final String? invalid;

  _Compiled(this.schema) : notFound = null, invalid = null;

  _Compiled.notFound(String this.notFound) : schema = null, invalid = null;

  _Compiled.invalid(String this.invalid) : schema = null, notFound = null;
}
