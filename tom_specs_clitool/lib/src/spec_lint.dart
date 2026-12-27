/// The lint of a document's values (`tomspecs :spec-lint`; SOM §11.1, §11.3).
///
/// A rendition turns off only MD024 (repeated headlines); every other rule of
/// the workspace's shared `.markdownlint-cli2.yaml` holds for the values it
/// writes. [specLintValues] collects the Markdown values of a document in
/// their canonical form, [specLintConfig] derives the configuration a single
/// value is checked with (the shared rules, MD024 left out, and MD041 left
/// out because a value is no document and starts with no heading), and
/// [parseMarkdownlintOutput] maps markdownlint-cli2's findings back to the
/// value's document path. The command writes each value to a file of its own
/// and runs markdownlint-cli2 over them; this library holds no process.
library;

import 'dart:convert';
import 'dart:io';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:yaml/yaml.dart';

/// The shared configuration's file name, looked up from a document upwards.
const String kSharedLintConfigName = '.markdownlint-cli2.yaml';

/// One Markdown value of a document.
class SpecLintValue {
  /// Creates a value.
  const SpecLintValue({required this.path, this.field, required this.text});

  /// The value's document path.
  final String path;

  /// Its form field, or null for content.
  final String? field;

  /// The value in its canonical form.
  final String text;

  /// The place as a reader names it: `path` or `path / field`.
  String get place => field == null ? path : '$path / $field';
}

/// One lint finding in a value.
class SpecLintFinding {
  /// Creates a finding.
  const SpecLintFinding({
    required this.path,
    this.field,
    required this.line,
    this.column,
    required this.rule,
    required this.description,
  });

  /// The value's document path.
  final String path;

  /// Its form field, or null for content.
  final String? field;

  /// The 1-based line in the value.
  final int line;

  /// The 1-based column, when markdownlint names one.
  final int? column;

  /// The rule, e.g. `MD036/no-emphasis-as-heading`.
  final String rule;

  /// What markdownlint says, its detail in brackets included.
  final String description;

  /// The place as a reader names it: `path` or `path / field`.
  String get place => field == null ? path : '$path / $field';

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'field': field,
    'line': line,
    'column': column,
    'rule': rule,
    'description': description,
  };

  @override
  String toString() =>
      '$place line $line${column == null ? '' : ':$column'}: '
      '$rule $description';
}

/// Every Markdown value of [doc] (SOM §11.3, `specValueIsMarkdown`) in its
/// canonical form, and every URL field's value as the rendition writes it
/// (`specUrlAutolink`), content first, then form fields, each in path order;
/// blank values are left out.
List<SpecLintValue> specLintValues(SpecModel model, SpecDocument doc) {
  final reflection = SpecReflection(model);
  final out = <SpecLintValue>[];
  for (final path in [...doc.contentPaths]..sort()) {
    if (!specValueIsMarkdown(reflection, path)) continue;
    final text = specNormalizeValueMarkdown(doc.content(path) ?? '');
    if (text.trim().isNotEmpty) out.add(SpecLintValue(path: path, text: text));
  }
  for (final path in [...doc.formPaths]..sort()) {
    for (final field in [...doc.formFieldNames(path)]..sort()) {
      if (specValueIsUrl(reflection, path, field)) {
        // A URL field as the rendition writes it: one URL as its autolink.
        final text = specUrlAutolink(
          specNormalizeUrlValue(doc.formField(path, field) ?? ''),
        );
        if (text.trim().isEmpty) continue;
        out.add(SpecLintValue(path: path, field: field, text: text));
        continue;
      }
      if (!specValueIsMarkdown(reflection, path, field)) continue;
      final text = specNormalizeValueMarkdown(doc.formField(path, field) ?? '');
      if (text.trim().isEmpty) continue;
      out.add(SpecLintValue(path: path, field: field, text: text));
    }
  }
  return out;
}

/// The nearest [kSharedLintConfigName] in [startDir] or a folder above it, or
/// null when there is none.
File? findSharedLintConfig(String startDir) {
  var dir = Directory(startDir).absolute;
  while (true) {
    final f = File('${dir.path}/$kSharedLintConfigName');
    if (f.existsSync()) return f;
    final parent = dir.parent;
    if (parent.path == dir.path) return null;
    dir = parent;
  }
}

/// The markdownlint-cli2 configuration a value is checked with: the `config`
/// rules of the shared [sharedConfigYaml], with MD024 (repeated headlines,
/// the one rule a rendition turns off) and MD041 (a first-line heading; a
/// value is no document) set false. Answers the JSON text of a
/// `.markdownlint-cli2.jsonc`.
String specLintConfig(String sharedConfigYaml) {
  final shared = loadYaml(sharedConfigYaml);
  final rules = shared is YamlMap && shared['config'] is YamlMap
      ? _plain(shared['config']) as Map<String, Object?>
      : <String, Object?>{'default': true};
  rules['MD024'] = false;
  rules['MD041'] = false;
  return const JsonEncoder.withIndent('  ').convert({'config': rules});
}

Object? _plain(Object? v) => switch (v) {
  YamlMap m => {for (final e in m.entries) '${e.key}': _plain(e.value)},
  YamlList l => [for (final x in l) _plain(x)],
  _ => v,
};

/// What a form field's value follows on its first line when it is checked:
/// a rendition writes it after its label (`Field: value`, SOM §11.4) or in a
/// table cell, never at the start of a line, so a value such as `#0F9ED5`
/// is no heading there.
const String kSpecLintFieldLabel = 'Value: ';

/// The text [value] is checked as: content as it is, a form field after
/// [kSpecLintFieldLabel]; ending in one newline.
String specLintFileText(SpecLintValue value) {
  final text = value.field == null
      ? value.text
      : '$kSpecLintFieldLabel${value.text}';
  return text.endsWith('\n') ? text : '$text\n';
}

/// The file name value number [index] (0-based) is written to.
String specLintFileName(int index) =>
    'v${(index + 1).toString().padLeft(6, '0')}.md';

final RegExp _finding = RegExp(
  r'^(?:\S*/)?(v\d{6}\.md):(\d+)(?::(\d+))? (?:error |warning )?'
  r'(MD\d+/\S+) (.*)$',
);

/// The findings of markdownlint-cli2's [output] over the value files of
/// [values] (named by [specLintFileName], written by [specLintFileText]), in
/// file and line order, a form field's first-line column counted in its value;
/// a line that is no finding is skipped.
List<SpecLintFinding> parseMarkdownlintOutput(
  String output,
  List<SpecLintValue> values,
) {
  final found = <(int, SpecLintFinding)>[];
  for (final line in const LineSplitter().convert(output)) {
    final m = _finding.firstMatch(line.trim());
    if (m == null) continue;
    final index = int.parse(m.group(1)!.substring(1, 7)) - 1;
    if (index < 0 || index >= values.length) continue;
    final v = values[index];
    final at = int.parse(m.group(2)!);
    var column = m.group(3) == null ? null : int.parse(m.group(3)!);
    if (column != null && v.field != null && at == 1) {
      column = column > kSpecLintFieldLabel.length
          ? column - kSpecLintFieldLabel.length
          : 1;
    }
    found.add((
      index,
      SpecLintFinding(
        path: v.path,
        field: v.field,
        line: at,
        column: column,
        rule: m.group(4)!,
        description: m.group(5)!,
      ),
    ));
  }
  found.sort((a, b) {
    final c = a.$1.compareTo(b.$1);
    return c != 0 ? c : a.$2.line.compareTo(b.$2.line);
  });
  return [for (final f in found) f.$2];
}

/// One placeholder left in a value: a marker of [SpecPlaceholderMarkers].
class SpecPlaceholder {
  /// Creates a placeholder.
  const SpecPlaceholder({
    required this.path,
    this.field,
    required this.line,
    required this.marker,
  });

  /// The value's document path.
  final String path;

  /// Its form field, or null for content.
  final String? field;

  /// The 1-based line in the value.
  final int line;

  /// The marker as written in the value.
  final String marker;

  /// The place as a reader names it: `path` or `path / field`.
  String get place => field == null ? path : '$path / $field';

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'field': field,
    'line': line,
    'marker': marker,
  };

  @override
  String toString() => '$place line $line: $marker';
}

/// The markers a placeholder is found by: the shared ones and a project's
/// additions (`<spec-root>/checks/placeholders.yaml`).
class SpecPlaceholderMarkers {
  /// The [words] (case-sensitive, whole words), [phrases] (case-insensitive,
  /// whole words) and [wholeValues] (a value that is nothing else, trimmed,
  /// case-insensitive).
  SpecPlaceholderMarkers({
    List<String> words = const [],
    List<String> phrases = const [],
    List<String> wholeValues = const [],
    this.exceptions = const [],
  }) : words = {...sharedWords, ...words}.toList(),
       phrases = {...sharedPhrases, ...phrases}.toList(),
       wholeValues = {...sharedWholeValues, ...wholeValues}.toList();

  /// The shared case-sensitive words.
  static const sharedWords = ['TBD', 'TODO', 'FIXME', 'TBC', 'XXX'];

  /// The shared case-insensitive phrases.
  static const sharedPhrases = [
    'to be defined',
    'to be determined',
    'lorem ipsum',
    'placeholder',
  ];

  /// The shared whole values.
  static const sharedWholeValues = ['n/a', '…', '-', '?'];

  /// The case-sensitive words.
  final List<String> words;

  /// The case-insensitive phrases.
  final List<String> phrases;

  /// The whole values.
  final List<String> wholeValues;

  /// The reviewed places: a marker there is the wording the place means
  /// (`'placeholder'` in "Tom Deploy is a placeholder"), not a gap.
  final List<SpecPlaceholderException> exceptions;

  /// The exception [placeholder] matches, or null.
  SpecPlaceholderException? exceptionFor(SpecPlaceholder placeholder) {
    for (final e in exceptions) {
      if (e.place == placeholder.place &&
          e.marker.toLowerCase() == placeholder.marker.toLowerCase()) {
        return e;
      }
    }
    return null;
  }

  /// Reads a project's [yaml]: `words`, `phrases`, `wholeValues` (lists of
  /// strings), each added to the shared ones, and `exceptions`, the reviewed
  /// places (`{place, marker, reason}`, `place` the value's path, ` / ` and
  /// its field for a form field). Anything else throws a [FormatException].
  factory SpecPlaceholderMarkers.parse(String yaml) {
    final doc = loadYaml(yaml);
    if (doc == null) return SpecPlaceholderMarkers();
    if (doc is! Map) {
      throw const FormatException('placeholders.yaml: a map expected');
    }
    List<String> list(String key) {
      final v = doc[key];
      if (v == null) return const [];
      if (v is! List) {
        throw FormatException('placeholders.yaml: `$key` is no list');
      }
      return [for (final x in v) '$x'];
    }

    for (final k in doc.keys) {
      if (!const [
        'words',
        'phrases',
        'wholeValues',
        'exceptions',
      ].contains('$k')) {
        throw FormatException(
          'placeholders.yaml: unknown key `$k` '
          '(words, phrases, wholeValues, exceptions)',
        );
      }
    }
    final ex = doc['exceptions'];
    if (ex != null && ex is! List) {
      throw const FormatException('placeholders.yaml: `exceptions` is no list');
    }
    final exceptions = <SpecPlaceholderException>[];
    for (final e in (ex as List?) ?? const []) {
      String get(String k) => e is Map ? '${e[k] ?? ''}'.trim() : '';
      if (get('place').isEmpty ||
          get('marker').isEmpty ||
          get('reason').isEmpty) {
        throw const FormatException(
          'placeholders.yaml: an exception needs a place, a marker and a reason',
        );
      }
      exceptions.add(
        SpecPlaceholderException(get('place'), get('marker'), get('reason')),
      );
    }
    return SpecPlaceholderMarkers(
      words: list('words'),
      phrases: list('phrases'),
      wholeValues: list('wholeValues'),
      exceptions: exceptions,
    );
  }

  late final RegExp _words = RegExp(
    '(?<![A-Za-z0-9_])(?:${words.map(RegExp.escape).join('|')})'
    '(?![A-Za-z0-9_])',
  );

  late final RegExp _phrases = RegExp(
    '(?<![A-Za-z0-9_])(?:${phrases.map(RegExp.escape).join('|')})'
    '(?![A-Za-z0-9_])',
    caseSensitive: false,
  );

  /// The markers in [text], each with its 1-based line; fenced code and code
  /// spans are not read.
  List<(int, String)> find(String text) {
    final whole = text.trim().toLowerCase();
    if (wholeValues.any((w) => w.toLowerCase() == whole)) {
      return [(1, text.trim())];
    }
    final out = <(int, String)>[];
    String? fence;
    final lines = const LineSplitter().convert(text);
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final open = RegExp(r'^\s*(`{3,}|~{3,})').firstMatch(line);
      if (fence != null) {
        if (open != null &&
            open.group(1)![0] == fence[0] &&
            open.group(1)!.length >= fence.length) {
          fence = null;
        }
        continue;
      }
      if (open != null) {
        fence = open.group(1);
        continue;
      }
      final plain = line.replaceAll(RegExp(r'(`+)[^`]*?\1'), ' ');
      for (final re in [_words, _phrases]) {
        for (final m in re.allMatches(plain)) {
          out.add((i + 1, m.group(0)!));
        }
      }
    }
    return out;
  }
}

/// A reviewed placeholder: the [marker] at [place] is meant, for [reason].
class SpecPlaceholderException {
  /// Creates an exception.
  const SpecPlaceholderException(this.place, this.marker, this.reason);

  /// The value's place: its path, ` / ` and its field for a form field.
  final String place;

  /// The marker as found (compared ignoring case).
  final String marker;

  /// Why the marker is meant there.
  final String reason;
}

/// Every non-blank value of [doc] — content and form fields, in path order,
/// with inline marks accepted — scanned for the placeholders [markers] finds;
/// a placeholder an exception names is left out.
List<SpecPlaceholder> specPlaceholders(
  SpecDocument doc,
  SpecPlaceholderMarkers markers,
) {
  final out = <SpecPlaceholder>[];
  void scan(String path, String? field, String? raw) {
    if (raw == null) return;
    final text = applyInlineMarksText(raw, accept: true);
    if (text.trim().isEmpty) return;
    for (final (line, marker) in markers.find(text)) {
      final p = SpecPlaceholder(
        path: path,
        field: field,
        line: line,
        marker: marker,
      );
      if (markers.exceptionFor(p) == null) out.add(p);
    }
  }

  for (final path in [...doc.contentPaths]..sort()) {
    scan(path, null, doc.content(path));
  }
  for (final path in [...doc.formPaths]..sort()) {
    for (final field in [...doc.formFieldNames(path)]..sort()) {
      scan(path, field, doc.formField(path, field));
    }
  }
  return out;
}
