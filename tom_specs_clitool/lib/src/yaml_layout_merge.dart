/// Keep a YAML file's own layout where its values did not change.
///
/// The set writers (`:spec-derive-fields`, `:spec-backfill`, `:spec-prefill`,
/// `:spec-rename-id`) write a document by encoding it whole. The file on disk
/// may come from another writer (another runtime, a project's own tool, a hand
/// edit) whose key order and scalar styles differ — `ref: X` written plain or
/// as a `|2-` block, `category` before or after `requirementType` — so the
/// fresh encoding would rewrite the whole file for a few derived values, and a
/// reviewer could not tell the derived marks from the reformat.
/// [mergeYamlLayout] takes the fresh encoding and the original text and
/// answers the encoding with every unchanged part written as the original
/// wrote it:
///
///   * a mapping keeps the original's key order, unless the change reordered
///     it: given `encodedBefore` (the document before the change, by the same
///     encoder), a mapping whose keys the two encodings order differently — a
///     list item moved; list items are ordered — takes the encoding's order; a
///     key only the encoding has is placed after its predecessor in the
///     encoding's order (first when none); a key only the original has is
///     dropped (its value was removed), unless `encodedBefore` lacks it too —
///     then the encoder never writes it (an empty list header) and it stays;
///   * a value that reads the same in both keeps the original's text, style
///     and trailing blank lines; a changed one takes the encoding's text;
///   * comment lines stay with the entry they precede; the file's leading
///     comments stay with the first entry.
///
/// Only block mappings are walked. Anything else — a sequence, a flow
/// collection, a line that is not `key: …` — is one value, compared as a
/// whole. A block sequence written at its key's own indent is that key's value
/// like an indented one. The caller checks the result (it must decode to the
/// same document as the encoding); this module only rearranges lines and never
/// invents text.
///
/// The Dart twin of the VS Code extension's `src/utils/yamlLayoutMerge.ts`,
/// which its single-value edit tools save through; the two follow the same
/// rules, so a document keeps its layout whichever writer changes it.
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:yaml/yaml.dart';

class _Entry {
  _Entry(this.key, this.start, this.keyLine, this.end, this.indent);

  /// The key as read (quotes removed).
  final String key;

  /// First line of the entry, leading comment lines included.
  final int start;

  /// The `key:` line.
  final int keyLine;

  /// One past the last line, trailing blank lines included.
  int end;

  final int indent;

  /// The entries of the mapping this key holds; null for any other value.
  List<_Entry>? children;
}

/// A text as lines, with each line's indent (-1 for a blank line).
class _Text {
  _Text(String text) {
    final all = text.split('\n');
    finalNewline = all.isNotEmpty && all.last == '';
    if (finalNewline) all.removeLast();
    lines = all;
    ind = [
      for (final line in lines)
        () {
          var n = 0;
          while (n < line.length && line.codeUnitAt(n) == 32) {
            n++;
          }
          return n == line.length ? -1 : n;
        }(),
    ];
  }

  late final List<String> lines;
  late final List<int> ind;
  late final bool finalNewline;

  bool isComment(int k) => ind[k] >= 0 && lines[k].codeUnitAt(ind[k]) == 35;
}

/// A `key: rest` line at [indent]: the key as written and what follows the
/// colon; null for anything else.
({String raw, String rest})? _splitKeyLine(String line, int indent) {
  final s = line.substring(indent);
  if (s.isEmpty || s == '-' || s.startsWith('- ') || '?[{#|>'.contains(s[0])) {
    return null;
  }
  int colon;
  if (s[0] == '"' || s[0] == "'") {
    final q = s[0];
    var k = 1;
    while (k < s.length) {
      if (q == '"' && s[k] == r'\') {
        k += 2;
        continue;
      }
      if (s[k] == q) {
        if (q == "'" && k + 1 < s.length && s[k + 1] == "'") {
          k += 2;
          continue;
        }
        break;
      }
      k++;
    }
    if (k >= s.length) return null;
    colon = k + 1;
    while (colon < s.length && s[colon] == ' ') {
      colon++;
    }
    if (colon >= s.length || s[colon] != ':') return null;
  } else {
    colon = -1;
    for (var k = 0; k < s.length; k++) {
      if (s[k] == ':' && (k + 1 == s.length || s[k + 1] == ' ')) {
        colon = k;
        break;
      }
      if (s[k] == '#' && k > 0 && s[k - 1] == ' ') return null;
    }
    if (colon <= 0) return null;
  }
  if (colon + 1 < s.length && s[colon + 1] != ' ') return null;
  return (
    raw: s.substring(0, colon).trimRight(),
    rest: s.substring(colon + 1).trim(),
  );
}

String _keyOf(String raw) {
  if (raw.startsWith('"') || raw.startsWith("'")) {
    try {
      final parsed = loadYaml('$raw: 0');
      if (parsed is Map && parsed.isNotEmpty) return '${parsed.keys.first}';
    } catch (_) {
      // Not a key YAML reads: compare it as written.
    }
    return raw;
  }
  return raw.trimRight();
}

/// The entries of the block mapping on lines [from, to), all at one indent,
/// or null when the lines are not such a mapping.
List<_Entry>? _parseMapping(_Text t, int from, int to) {
  final lines = t.lines;
  final ind = t.ind;
  var first = from;
  while (first < to && (ind[first] < 0 || t.isComment(first))) {
    first++;
  }
  if (first >= to) return null;
  final indent = ind[first];
  final entries = <_Entry>[];
  var i = from;
  while (i < to) {
    // Leading blank and comment lines belong to the entry that follows.
    final start = i;
    while (i < to && (ind[i] < 0 || (t.isComment(i) && ind[i] <= indent))) {
      i++;
    }
    if (i >= to) {
      // Trailing trivia: the last entry's.
      if (entries.isEmpty) return null;
      entries.last.end = to;
      break;
    }
    if (ind[i] != indent) return null;
    final m = _splitKeyLine(lines[i], indent);
    if (m == null || m.raw.isEmpty) return null;
    final keyLine = i;
    i++;
    final valueless = m.rest.isEmpty || m.rest.startsWith('#');
    // The body: deeper lines and blank lines. A key without a value of its
    // own may hold a block sequence written at its own indent.
    bool sequenceItem(int k) =>
        ind[k] == indent &&
        (lines[k].substring(indent) == '-' ||
            lines[k].startsWith('- ', indent));
    while (i < to &&
        (ind[i] < 0 || ind[i] > indent || (valueless && sequenceItem(i)))) {
      i++;
    }
    var bodyEnd = i;
    while (bodyEnd > keyLine + 1 && ind[bodyEnd - 1] < 0) {
      bodyEnd--;
    }
    final e = _Entry(_keyOf(m.raw), start, keyLine, i, indent);
    if (valueless && bodyEnd > keyLine + 1) {
      e.children = _parseMapping(t, keyLine + 1, bodyEnd);
    }
    entries.add(e);
  }
  final keys = {for (final e in entries) e.key};
  return keys.length == entries.length ? entries : null;
}

/// [v] as plain data with every scalar as its text: a TomSpecs document
/// stores scalar values as strings, so `6` written plain and `6` written as a
/// `|2-` block are the same value.
Object? _asStored(Object? v) {
  if (v is List) return [for (final x in v) _asStored(x)];
  if (v is Map) {
    return {for (final e in v.entries) '${e.key}': _asStored(e.value)};
  }
  if (v == null) return null;
  return '$v';
}

/// An entry's value as the document stores it, as a comparable string; null
/// when it does not parse. A one-line `key: rest` that standard YAML rejects
/// reads as the text after the colon, as the SOM readers take it.
String? _valueOf(_Text t, _Entry e) {
  final lines = t.lines;
  final ind = t.ind;
  final text = [
    for (var k = e.keyLine; k < e.end; k++)
      ind[k] < 0 ? '' : lines[k].substring(e.indent),
  ].join('\n');
  try {
    final parsed = loadYaml(text);
    if (parsed is! Map) return null;
    return jsonEncode(_asStored(parsed.values.toList()));
  } catch (_) {
    var last = e.end;
    while (last > e.keyLine + 1 && ind[last - 1] < 0) {
      last--;
    }
    if (last != e.keyLine + 1) return null;
    final rest = _splitKeyLine(lines[e.keyLine], e.indent)?.rest ?? '';
    if (rest.isEmpty || '"\'|>[{&*!%#'.contains(rest[0])) return null;
    return jsonEncode([rest]);
  }
}

bool _sameLines(_Text a, _Entry ea, _Text b, _Entry eb) {
  if (ea.end - ea.keyLine != eb.end - eb.keyLine) return false;
  for (var k = 0; k < ea.end - ea.keyLine; k++) {
    if (a.lines[ea.keyLine + k] != b.lines[eb.keyLine + k]) return false;
  }
  return true;
}

/// Whether [n] orders the keys it shares with [b] differently.
bool _reordered(List<_Entry> b, List<_Entry> n) {
  final inN = {for (final e in n) e.key};
  final inB = {for (final e in b) e.key};
  final fromB = [
    for (final e in b)
      if (inN.contains(e.key)) e.key,
  ];
  final fromN = [
    for (final e in n)
      if (inB.contains(e.key)) e.key,
  ];
  for (var k = 0; k < fromB.length; k++) {
    if (fromB[k] != fromN[k]) return true;
  }
  return false;
}

class _Merger {
  _Merger(this.orig, this.enc);

  final _Text orig;
  final _Text enc;
  final out = <String>[];

  void _copy(_Text t, int from, int to) {
    for (var k = from; k < to; k++) {
      out.add(t.lines[k]);
    }
  }

  /// The encoding's entries [n] written with the original's [o] wherever
  /// they agree.
  void mapping(List<_Entry> o, List<_Entry> n, List<_Entry>? b) {
    final beforeByKey = {for (final e in b ?? const <_Entry>[]) e.key: e};
    if (b != null && _reordered(b, n)) {
      final origByKey = {for (final e in o) e.key: e};
      for (final ne in n) {
        final oe = origByKey[ne.key];
        if (oe != null) {
          _entry(oe, ne, beforeByKey[ne.key]);
        } else {
          _copy(enc, ne.start, ne.end);
        }
      }
      return;
    }
    final byKey = {for (final e in n) e.key: e};
    final origKeys = {for (final e in o) e.key};
    // Keys only the encoding has, grouped under the common key before them.
    final after = <String?, List<_Entry>>{};
    String? previous;
    for (final e in n) {
      if (origKeys.contains(e.key)) {
        previous = e.key;
        continue;
      }
      (after[previous] ??= []).add(e);
    }
    for (final e in after[null] ?? const <_Entry>[]) {
      _copy(enc, e.start, e.end);
    }
    for (final oe in o) {
      final ne = byKey[oe.key];
      if (ne == null) {
        // A key the encoder did not write before the change either (an empty
        // list header, say) holds nothing the change removed: it stays.
        if (b != null && !beforeByKey.containsKey(oe.key)) {
          _copy(orig, oe.start, oe.end);
        }
        continue;
      }
      _entry(oe, ne, beforeByKey[oe.key]);
      for (final e in after[oe.key] ?? const <_Entry>[]) {
        _copy(enc, e.start, e.end);
      }
    }
  }

  void _entry(_Entry o, _Entry n, _Entry? b) {
    final oc = o.children;
    final nc = n.children;
    if (oc != null && nc != null) {
      _copy(orig, o.start, o.keyLine + 1);
      mapping(oc, nc, b?.children);
      // Blank lines after the last child that the child ranges did not take.
      _copy(orig, oc.last.end, o.end);
      return;
    }
    if (_sameLines(orig, o, enc, n)) {
      _copy(orig, o.start, o.end);
      return;
    }
    final ov = _valueOf(orig, o);
    if (ov != null && ov == _valueOf(enc, n)) {
      _copy(orig, o.start, o.end);
      return;
    }
    // Changed: the encoding's value, under the original's leading comments.
    _copy(orig, o.start, o.keyLine);
    _copy(enc, n.keyLine, n.end);
  }
}

/// [encoded] with every part whose value did not change written as
/// [original] writes it; [encoded] itself when either is not a block mapping
/// at the top. [encodedBefore] is the document before the change, by the
/// encoder that wrote [encoded]: where the two order a mapping's keys
/// differently, the change reordered it and the merge follows [encoded].
String mergeYamlLayout(
  String original,
  String encoded, [
  String? encodedBefore,
]) {
  if (original == encoded) return encoded;
  final o = _Text(original);
  final n = _Text(encoded);
  final om = _parseMapping(o, 0, o.lines.length);
  final nm = _parseMapping(n, 0, n.lines.length);
  if (om == null || nm == null) return encoded;
  List<_Entry>? bm;
  if (encodedBefore != null) {
    final b = _Text(encodedBefore);
    bm = _parseMapping(b, 0, b.lines.length);
  }
  final merger = _Merger(o, n)..mapping(om, nm, bm);
  return merger.out.join('\n') + (n.finalNewline ? '\n' : '');
}

/// [encoded] (the document as the encoder writes it) with the file's own
/// text [original] wherever it holds the same values (mergeYamlLayout), so
/// a write changes only the places it derives or carries. [encoded] itself
/// for a new document, and whenever the merged text would not decode to the
/// document [encoded] holds — the same check the extension's store makes.
String keepYamlLayout(String? original, String encoded, SomMetaTree tree) {
  if (original == null || original == encoded) return encoded;
  String reencode(String text) {
    final back = SpecDocumentYaml.decode(text, tree);
    return SpecDocumentYaml.encode(
      document: back.document,
      tree: tree,
      modelVersion: back.modelVersion,
      review: back.review,
    );
  }

  String? before;
  try {
    // The document before the change, by this encoder: where its key order
    // and the encoding's differ, the change reordered (list items renumbered
    // or moved) and the merge follows the encoding there.
    before = reencode(original);
  } on Object {
    before = null;
  }
  final merged = mergeYamlLayout(original, encoded, before);
  if (merged == encoded) return encoded;
  try {
    return reencode(merged) == encoded ? merged : encoded;
  } on Object {
    return encoded;
  }
}
