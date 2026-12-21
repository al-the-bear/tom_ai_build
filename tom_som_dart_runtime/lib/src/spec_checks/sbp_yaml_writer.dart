// Rewrites individual block scalars of a YAML text in place.
//
// Only the rewritten scalars change: their body lines, and their header,
// which is written in the encoder's form `|2-`. The key, the indentation and
// every other byte of the file stay as they are. A value is rewritten when it
// is a literal block scalar of any header (`|`, `|-`, `|+`, with or without
// an indentation indicator) whose body reads back as the stored value; any
// other layout (a plain or quoted scalar, a folded `>` block, a body that does
// not hold the value) is not touched: the rewrite fails instead of guessing.
import 'sbp_yaml_locator.dart';

/// A located value and the text it is to hold.
class ValueEdit {
  /// Replaces the value at [location] with [newValue].
  const ValueEdit(this.location, this.newValue);

  /// Where the value sits.
  final ValueLocation location;

  /// The value to write.
  final String newValue;
}

/// Thrown when a value cannot be rewritten in place.
class YamlRewriteException implements Exception {
  /// Reports why the value at [path] cannot be rewritten.
  YamlRewriteException(this.path, this.message);

  /// The document path of the value.
  final String path;

  /// What is wrong.
  final String message;

  @override
  String toString() => 'cannot rewrite `$path` in place: $message';
}

/// [yamlText] with every edit's block scalar replaced: its header written
/// `|2-`, its body the new value's.
///
/// Throws [YamlRewriteException] when a value is not a literal block scalar
/// whose body holds the stored value.
String rewriteValues(String yamlText, List<ValueEdit> edits) {
  final lines = yamlText.split('\n');
  final ordered = [...edits]
    ..sort((a, b) => b.location.keyLine.compareTo(a.location.keyLine));
  for (final edit in ordered) {
    if (!replaceBlockScalar(lines, edit.location, edit.newValue)) {
      throw YamlRewriteException(
        edit.location.path,
        'line ${edit.location.keyLine + 1} is not a `key: |` block scalar '
        'header',
      );
    }
  }
  return lines.join('\n');
}

/// A literal block scalar header at the end of a key line: `|`, then an
/// indentation indicator and a chomping indicator in either order, then
/// nothing but white space.
final RegExp _blockHeader = RegExp(r': \|([1-9][-+]?|[-+][1-9]?|)\s*$');

/// Replaces the block scalar of [loc] in [lines] with one holding
/// [newValue]: the header written `|2-`, the body in the encoder's shape.
/// Answers false, changing nothing, when the key line ends in no literal
/// block scalar header; throws [YamlRewriteException] when the body does not
/// read back as the stored value.
bool replaceBlockScalar(
  List<String> lines,
  ValueLocation loc,
  String newValue,
) {
  final header = lines[loc.keyLine];
  final m = _blockHeader.firstMatch(header);
  if (m == null || header.substring(0, loc.keyColumn).trim().isNotEmpty) {
    return false;
  }
  final indicator = RegExp(r'[1-9]').firstMatch(m.group(1)!)?.group(0);
  // The body: every following line that is blank or indented deeper than
  // the key, up to its last non-blank one; blank lines after it stay where
  // they are (they belong to no value the rewrite changes).
  var last = loc.keyLine;
  for (var i = loc.keyLine + 1; i < lines.length; i++) {
    final line = lines[i];
    if (line.trim().isEmpty) continue;
    if (line.length - line.trimLeft().length <= loc.keyColumn) break;
    last = i;
  }
  final body = lines.sublist(loc.keyLine + 1, last + 1);
  final firstText = body.firstWhere(
    (l) => l.trim().isNotEmpty,
    orElse: () => '',
  );
  final indent = indicator != null
      ? loc.keyColumn + int.parse(indicator)
      : firstText.length - firstText.trimLeft().length;
  final read = <String>[];
  for (final l in body) {
    if (l.trim().isEmpty) {
      read.add('');
    } else if (l.length - l.trimLeft().length >= indent) {
      read.add(l.substring(indent));
    } else {
      throw YamlRewriteException(
        loc.path,
        'a line of the block scalar under line ${loc.keyLine + 1} is '
        'indented less than its body',
      );
    }
  }
  String trimmed(String v) => v.replaceFirst(RegExp(r'\n+$'), '');
  if (trimmed(read.join('\n')) != trimmed(loc.value)) {
    throw YamlRewriteException(
      loc.path,
      'the block scalar under line ${loc.keyLine + 1} does not read back as '
      'the stored value',
    );
  }
  lines.replaceRange(loc.keyLine, last + 1, [
    '${header.substring(0, m.start)}: |2-',
    ...blockBody(newValue, loc.keyColumn),
  ]);
  return true;
}

/// The body lines of a `|2-` block scalar holding [value] under a key at
/// [keyColumn].
List<String> blockBody(String value, int keyColumn) {
  if (value.isEmpty) return const [];
  final indent = ' ' * (keyColumn + 2);
  return [
    for (final line in value.split('\n')) line.isEmpty ? '' : '$indent$line',
  ];
}
