/// Scrubbing a YAML file line by line, so its bytes stay what they were
/// except the identifying content: comments, key order, quoting, block
/// scalars, indentation and line endings are kept. The values of the
/// free-text keys (and comments) become text of the same shape; every other
/// line has its identities replaced. [checkYamlStructure] proves the result
/// parses to the same tree.
library;

import 'package:yaml/yaml.dart';

import 'identities.dart';
import 'shape.dart';

enum _Style { plain, single, double, block, list, verbatim }

class _Region {
  _Region(this.keyColumn, this.style);
  final int keyColumn;
  final _Style style;

  /// For a list: the indent of its items (the first `- ` line's); deeper
  /// lines are an item's continuation or block content.
  int? itemIndent;
}

final _keyLine = RegExp(r'''^(\s*)((?:- )*)("[^"]*"|'[^']*'|[^\s"'#:{}\[\],&*!|>][^:#]*?)(:)( +|$)(.*)$''');
final _blankLine = RegExp(r'^\s*$');

int _indent(String line) => line.length - line.trimLeft().length;

/// Scrubs the YAML [text]: values of [freeTextKeys] and comments get the
/// same shape (a `yaml-language-server` comment is kept), every other line
/// has [identities] replaced. A key of [freeTextMappings] holds a mapping of
/// free text (a prompt panel's `slots`, keyed by number): every value below
/// it gets the same shape.
String scrubYaml(
  String text,
  Set<String> freeTextKeys,
  Identities identities, {
  Set<String> freeTextMappings = const {},
}) {
  final lines = text.split('\n');
  final out = <String>[];
  _Region? region;
  // The column of a free-text key whose value is a mapping: every value below it is free text.
  int? freeMapping;
  for (var i = 0; i < lines.length; i++) {
    final cr = lines[i].endsWith('\r');
    final line = cr ? lines[i].substring(0, lines[i].length - 1) : lines[i];
    String result;
    if (region != null && _inRegion(line, region)) {
      result = _blankLine.hasMatch(line) ? line : _scrubRegionLine(line, region, identities);
    } else {
      region = null;
      if (freeMapping != null && !_blankLine.hasMatch(line) && _indent(line) <= freeMapping) freeMapping = null;
      final (r, next, mapping) = _scrubLine(
        line,
        lines,
        i,
        freeTextKeys,
        identities,
        allFree: freeMapping != null,
        freeTextMappings: freeTextMappings,
      );
      result = r;
      region = next;
      if (mapping != null && freeMapping == null) freeMapping = mapping;
    }
    out.add(cr ? '$result\r' : result);
  }
  return out.join('\n');
}

bool _inRegion(String line, _Region region) {
  if (_blankLine.hasMatch(line)) return true;
  final indent = _indent(line);
  if (indent > region.keyColumn) return true;
  return region.style == _Style.list &&
      indent == region.keyColumn &&
      line.trimLeft().startsWith('- ') &&
      (region.itemIndent ?? indent) == indent;
}

String _scrubRegionLine(String line, _Region region, Identities identities) {
  final indent = line.substring(0, _indent(line));
  final content = line.substring(indent.length);
  switch (region.style) {
    case _Style.verbatim:
      return identities.apply(line);
    case _Style.list:
      region.itemIndent ??= content.startsWith('- ') ? indent.length : null;
      if (indent.length != region.itemIndent || !content.startsWith('- ')) return indent + shapeText(content);
      return '$indent- ${_scrubValue(content.substring(2), identities)}';
    case _Style.double:
      return indent + shapeText(content, doubleQuoted: true);
    case _Style.plain:
    case _Style.single:
    case _Style.block:
      return indent + shapeText(content);
  }
}

/// One line outside a region: the line, the region it opens, and the column of a free-text key whose value is a
/// mapping (every value below it is free text). With [allFree] the line lies in such a mapping.
(String, _Region?, int?) _scrubLine(
  String line,
  List<String> lines,
  int index,
  Set<String> freeTextKeys,
  Identities identities, {
  bool allFree = false,
  Set<String> freeTextMappings = const {},
}) {
  final trimmed = line.trimLeft();
  if (trimmed.startsWith('#')) {
    if (trimmed.contains('yaml-language-server')) return (identities.apply(line), null, null);
    final hash = line.indexOf('#');
    return (line.substring(0, hash + 1) + shapeText(line.substring(hash + 1)), null, null);
  }
  final m = _keyLine.firstMatch(line);
  if (m == null) {
    if (allFree && trimmed.startsWith('- ')) {
      final indent = line.substring(0, line.length - trimmed.length);
      return ('$indent- ${_scrubValue(trimmed.substring(2), identities)}', null, null);
    }
    return (_scrubOrdinary(line, freeTextKeys, identities), null, null);
  }
  final keyColumn = m[1]!.length + m[2]!.length;
  final rawKey = m[3]!;
  final key = rawKey.length > 1 && (rawKey.startsWith('"') || rawKey.startsWith("'"))
      ? rawKey.substring(1, rawKey.length - 1)
      : rawKey;
  final rest = m[6]!;
  final prefix = line.substring(0, line.length - rest.length);
  if (rest.isEmpty && !allFree && freeTextMappings.contains(key) && _mappingFollows(lines, index, keyColumn)) {
    return (line, null, keyColumn);
  }
  if (!allFree && !freeTextKeys.contains(key)) {
    final block = rest.startsWith('|') || rest.startsWith('>');
    return (_scrubOrdinary(line, freeTextKeys, identities), block ? _Region(keyColumn, _Style.verbatim) : null, null);
  }
  if (rest.isEmpty) {
    return (line, _scalarListFollows(lines, index, keyColumn) ? _Region(keyColumn, _Style.list) : null, null);
  }
  if (rest.startsWith('|') || rest.startsWith('>')) return (line, _Region(keyColumn, _Style.block), null);
  final style = rest.startsWith('"')
      ? _Style.double
      : rest.startsWith("'")
      ? _Style.single
      : _Style.plain;
  return (prefix + _scrubValue(rest, identities), _Region(keyColumn, style), null);
}

/// A line that holds no free text of its own: its identities replaced, an
/// inline comment given the same shape, and in a flow mapping
/// (`- {path: x, description: "..."}`) the quoted values of free-text keys
/// given the same shape.
String _scrubOrdinary(String line, Set<String> freeTextKeys, Identities identities) {
  final hash = _inlineCommentStart(line);
  final code = hash < 0 ? line : line.substring(0, hash);
  final comment = hash < 0 ? '' : line.substring(hash);
  var out = code;
  if (out.contains('{')) {
    out = out.replaceAllMapped(
      _flowPair,
      (m) => freeTextKeys.contains(m[1])
          ? '${m[1]}${m[2]}${shapeText(m[3]!, doubleQuoted: m[3]!.startsWith('"'))}'
          : m[0]!,
    );
  }
  out = identities.apply(out);
  return comment.isEmpty || comment.contains('yaml-language-server')
      ? out + identities.apply(comment)
      : out + shapeText(comment);
}

final _flowPair = RegExp(r'''([A-Za-z_][\w-]*)(:\s*)("(?:[^"\\]|\\.)*"|'(?:[^']|'')*')''');

/// The index of the `#` that starts an inline comment (after a space,
/// outside quotes), or -1.
int _inlineCommentStart(String line) {
  String? quote;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (quote != null) {
      if (c == r'\' && quote == '"') {
        i++;
      } else if (c == quote) {
        quote = null;
      }
    } else if (c == '"' || c == "'") {
      final prev = i == 0 ? ' ' : line[i - 1];
      if (' :[{,-'.contains(prev)) quote = c;
    } else if (c == '#' && i > 0 && (line[i - 1] == ' ' || line[i - 1] == '\t')) {
      return i;
    }
  }
  return -1;
}

/// Whether the lines after [index] are a mapping under the key at [keyColumn] (its first entry a key, not a list item).
bool _mappingFollows(List<String> lines, int index, int keyColumn) {
  for (var j = index + 1; j < lines.length; j++) {
    final line = lines[j].replaceAll('\r', '');
    if (_blankLine.hasMatch(line) || line.trimLeft().startsWith('#')) continue;
    return _indent(line) > keyColumn && !line.trimLeft().startsWith('- ') && _keyLine.hasMatch(line);
  }
  return false;
}

/// Whether the lines after [index] are a list of scalars under the key at
/// [keyColumn] (a list of mappings is walked line by line instead).
bool _scalarListFollows(List<String> lines, int index, int keyColumn) {
  for (var j = index + 1; j < lines.length; j++) {
    final line = lines[j].replaceAll('\r', '');
    if (_blankLine.hasMatch(line) || line.trimLeft().startsWith('#')) continue;
    final indent = _indent(line);
    final content = line.trimLeft();
    if (indent < keyColumn || !content.startsWith('- ')) return false;
    if (_keyLine.hasMatch(content.substring(2)) || content.startsWith('- - ')) return false;
    return true;
  }
  return false;
}

/// One value on a key's line: a quoted scalar keeps its quotes (and its
/// escapes), a flow collection has only its quoted strings scrubbed, a plain
/// scalar that reads as no string (a number, a date, a boolean) is kept with
/// its identities replaced. Every other value is scrubbed; the structure
/// check catches a scrubbed value that reads differently.
String _scrubValue(String value, Identities identities) {
  if (value.startsWith('"')) return shapeText(value, doubleQuoted: true);
  if (value.startsWith("'")) return shapeText(value);
  if (value.startsWith('[') || value.startsWith('{')) return _scrubFlowStrings(value);
  final scrubbed = shapeText(value);
  return _readsAsNonString(value) ? identities.apply(value) : scrubbed;
}

bool _readsAsNonString(String value) {
  try {
    return loadYaml(value) is! String;
  } on Exception {
    return false;
  }
}

String _scrubFlowStrings(String flow) {
  final out = StringBuffer();
  var i = 0;
  while (i < flow.length) {
    final c = flow[i];
    if (c == '"' || c == "'") {
      var j = i + 1;
      while (j < flow.length && flow[j] != c) {
        j += (c == '"' && flow[j] == r'\') ? 2 : 1;
      }
      final end = j < flow.length ? j + 1 : flow.length;
      out.write(shapeText(flow.substring(i, end), doubleQuoted: c == '"'));
      i = end;
    } else {
      out.write(c);
      i++;
    }
  }
  return out.toString();
}

/// The differences between the trees [original] and [scrubbed] parse to:
/// the same mapping keys in the same order (the original's with
/// [identities] replaced), lists of the same length, and every scalar of
/// the same kind (a string stays a string, a number a number, ...). Empty
/// when the structure is kept; a parse error of either is a difference.
List<String> checkYamlStructure(String original, String scrubbed, Identities identities) {
  final Object? a;
  final Object? b;
  try {
    a = loadYaml(original);
  } on Exception catch (e) {
    return ['the original does not parse: $e'];
  }
  try {
    b = loadYaml(scrubbed);
  } on Exception catch (e) {
    return ['the scrubbed file does not parse: $e'];
  }
  final problems = <String>[];
  _compare(a, b, '', identities, problems);
  return problems;
}

void _compare(Object? a, Object? b, String path, Identities identities, List<String> problems) {
  if (problems.length >= 20) return;
  if (a is Map) {
    if (b is! Map) return problems.add('$path: a mapping became ${b.runtimeType}');
    final ka = [for (final k in a.keys) k is String ? identities.apply(k) : k];
    final kb = b.keys.toList();
    if (ka.length != kb.length || [for (var i = 0; i < ka.length; i++) ka[i] == kb[i]].contains(false)) {
      return problems.add('$path: the keys differ');
    }
    final va = a.values.toList();
    final vb = b.values.toList();
    for (var i = 0; i < va.length; i++) {
      _compare(va[i], vb[i], '$path/${kb[i]}', identities, problems);
    }
  } else if (a is List) {
    if (b is! List || a.length != b.length) return problems.add('$path: a list of ${a.length} became ${b.runtimeType}');
    for (var i = 0; i < a.length; i++) {
      _compare(a[i], b[i], '$path/$i', identities, problems);
    }
  } else if (a is String) {
    if (b is! String) problems.add('$path: a string became ${b.runtimeType}');
  } else if (a.runtimeType != b.runtimeType) {
    problems.add('$path: ${a.runtimeType} became ${b.runtimeType}');
  }
}
