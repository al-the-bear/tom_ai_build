/// The one-time normalization pass over a document (`tomspecs
/// :spec-normalize`; SOM §11.3, *Markdown inside a value*).
///
/// [normalizeSpecDocument] writes every Markdown value of a document in its
/// canonical form, after replacing the review flag `___check here___ <why>`
/// with the comment mark `{>> check here: <why> <<}`. It reports per case
/// what it changed and lists, as a worklist for an agent, what the
/// normalizer leaves: a bold line that heads no paragraph, a code span with
/// spaces inside, an HTML-shaped tag the normalizer kept, a run of
/// underscores. The provenance notes are written in the reading notation
/// before it, by `:spec-mark-secondary --kinds provenance`'s
/// [markSecondaryInPlace] over the YAML text (the command does both).
library;

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The cases the pass reports, in report order.
const List<String> kSpecNormalizeCases = [
  'provenance',
  'checkHere',
  'table',
  'emphasis',
  'reference',
  'leadIn',
  'placeholder',
  'url',
  'spacing',
  'urlField',
];

/// The kinds of worklist item, in report order, with what each asks for.
const Map<String, String> kSpecNormalizeWorkKinds = {
  'boldLine':
      'a bold line that heads no paragraph: make it a lead-in or a '
      "list item's label, or drop the emphasis",
  'codeSpanSpaces':
      'a code span with spaces inside: trim the spaces, or '
      'write the text without a code span',
  'html':
      'an HTML-shaped tag the normalizer kept (after a letter or digit): '
      'put it in a code span or rewrite it',
  'underscoreRun': 'a run of underscores the normalizer kept: rewrite it',
  'schematicUrl':
      'a schematic URL (an ellipsis or a {placeholder} in it), which the '
      'normalizer does not autolink: write it as a code span',
};

/// One value the pass changed.
class SpecNormalizeChange {
  /// Creates a change.
  const SpecNormalizeChange({
    required this.path,
    this.field,
    required this.cases,
    required this.before,
    required this.after,
  });

  /// The value's path.
  final String path;

  /// Its form field, or null for content.
  final String? field;

  /// The cases that changed it, in [kSpecNormalizeCases] order.
  final List<String> cases;

  /// The value before and after.
  final String before, after;

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'field': field,
    'cases': cases,
    'before': before,
    'after': after,
  };
}

/// One thing the pass leaves for an agent.
class SpecNormalizeWork {
  /// Creates an item.
  const SpecNormalizeWork({
    required this.kind,
    required this.path,
    this.field,
    required this.line,
    required this.text,
  });

  /// What it is: a key of [kSpecNormalizeWorkKinds].
  final String kind;

  /// The value's path.
  final String path;

  /// Its form field, or null for content.
  final String? field;

  /// The 1-based line in the value.
  final int line;

  /// The line, as written.
  final String text;

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'kind': kind,
    'path': path,
    'field': field,
    'line': line,
    'text': text,
  };
}

/// What [normalizeSpecDocument] did.
class SpecNormalizeResult {
  /// Creates a result.
  const SpecNormalizeResult({
    required this.document,
    required this.changes,
    required this.worklist,
  });

  /// The document with every Markdown value in its canonical form (a copy;
  /// the input is not changed).
  final SpecDocument document;

  /// The values changed, in path order.
  final List<SpecNormalizeChange> changes;

  /// What the normalizer leaves, in path order.
  final List<SpecNormalizeWork> worklist;

  /// How many values each case changed.
  Map<String, int> get counts => {
    for (final c in kSpecNormalizeCases)
      c: changes.where((x) => x.cases.contains(c)).length,
  };

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'counts': counts,
    'changes': [for (final c in changes) c.toJson()],
    'worklist': [for (final w in worklist) w.toJson()],
  };
}

/// The review flag `___check here___` and the reason after it on its line.
final RegExp _checkHere = RegExp(r'___check here___[:\s]*([^\n]*)');

/// [value] with every review flag `___check here___ <why>` written as the
/// comment mark `{>> check here: <why> <<}` (proposal MDC-2 (a)); fenced
/// code is left as written.
String specCheckHereMarks(String value) {
  if (!value.contains('___check here___')) return value;
  final lines = value.split('\n');
  String? fence;
  for (var i = 0; i < lines.length; i++) {
    final f = _fence.firstMatch(lines[i]);
    if (fence != null) {
      if (f != null && f.group(1)![0] == fence[0]) fence = null;
      continue;
    }
    if (f != null) {
      fence = f.group(1);
      continue;
    }
    lines[i] = lines[i].replaceAllMapped(_checkHere, (m) {
      final why = m.group(1)!.trimRight();
      return why.isEmpty ? '{>> check here <<}' : '{>> check here: $why <<}';
    });
  }
  return lines.join('\n');
}

final RegExp _fence = RegExp(r'^ {0,3}(`{3,}|~{3,})');

/// Every Markdown value of [doc] (SOM §11.3: content that is no embedded
/// member, a `String` form field that is no code, enum or reference field)
/// with its review flags written as comment marks and in its canonical form,
/// with what changed and what is left.
SpecNormalizeResult normalizeSpecDocument(SpecModel model, SpecDocument doc) {
  final out = SpecDocument()..loadJson(doc.toJson());
  final reflection = SpecReflection(model);
  final changes = <SpecNormalizeChange>[];
  final work = <SpecNormalizeWork>[];

  String visit(String path, String? field, String before) {
    final flagged = specCheckHereMarks(before);
    final after = specNormalizeValueMarkdown(flagged);
    if (after != before) {
      changes.add(
        SpecNormalizeChange(
          path: path,
          field: field,
          cases: [
            if (flagged != before) 'checkHere',
            ..._casesOf(flagged, after),
          ],
          before: before,
          after: after,
        ),
      );
    }
    work.addAll(_workIn(path, field, after));
    return after;
  }

  for (final path in [...out.contentPaths]..sort()) {
    if (!specValueIsMarkdown(reflection, path)) continue;
    final before = out.content(path) ?? '';
    final after = visit(path, null, before);
    if (after != before) out.setContent(path, after);
  }
  for (final path in [...out.formPaths]..sort()) {
    for (final field in [...out.formFieldNames(path)]..sort()) {
      final before = out.formField(path, field) ?? '';
      if (specValueIsUrl(reflection, path, field)) {
        // A url field (`Field.url`) is no Markdown: an old autolink is
        // unwrapped to the bare URL it holds, and nothing else changes.
        final after = specNormalizeUrlValue(before);
        if (after != before) {
          changes.add(
            SpecNormalizeChange(
              path: path,
              field: field,
              cases: const ['urlField'],
              before: before,
              after: after,
            ),
          );
          out.setFormField(path, field, after);
        }
        continue;
      }
      if (!specValueIsMarkdown(reflection, path, field)) continue;
      final after = visit(path, field, before);
      if (after != before) out.setFormField(path, field, after);
    }
  }
  return SpecNormalizeResult(document: out, changes: changes, worklist: work);
}

int _count(String s, Pattern p) => p.allMatches(s).length;

final RegExp _boldOnlyLine = RegExp(
  r'^\*\*[^*\n]+\*\*[.:!?]?$',
  multiLine: true,
);

/// The normalizer's cases that turned [before] into [after], in
/// [kSpecNormalizeCases] order; `spacing` when the change is none of the
/// others (blank lines, list nesting).
List<String> _casesOf(String before, String after) {
  if (before == after) return const [];
  final b = before.split('\n'), a = after.split('\n').toSet();
  final cases = [
    if (b.any((l) => l.trimLeft().startsWith('|') && !a.contains(l))) 'table',
    if (_count(before, '_') > _count(after, '_')) 'emphasis',
    if (_count(before, '](#') > _count(after, '](#')) 'reference',
    if (_count(before, _boldOnlyLine) > _count(after, _boldOnlyLine)) 'leadIn',
    if (_count(after, '{') - _count(before, '{') >
        _count(after, '{>>') - _count(before, '{>>'))
      'placeholder',
    if (_count(after, RegExp(r'<(?:https?|ftp)://')) >
        _count(before, RegExp(r'<(?:https?|ftp)://')))
      'url',
  ];
  return cases.isEmpty ? const ['spacing'] : cases;
}

final RegExp _schematicBareUrl = RegExp(r'(?:https?|ftp)://[^\s<>]*[…{}]');
final RegExp _autolinkSpan = RegExp(r'<(?:https?|ftp)://[^\s<>]*>');
final RegExp _codeSpan = RegExp(r'(`+)([^`]|[^`][\s\S]*?[^`])\1(?!`)');
final RegExp _htmlTag = RegExp(r'</?([A-Za-z][A-Za-z0-9-]*)(?:\s[^<>]*)?/?>');
const Set<String> _allowedHtml = {'a', 'br', 'details', 'summary'};

/// What the normalizer leaves in the canonical [value]: per line outside
/// fenced code and blockquotes (the review blocks).
List<SpecNormalizeWork> _workIn(String path, String? field, String value) {
  final lines = value.split('\n');
  final out = <SpecNormalizeWork>[];
  String? fence;
  void add(String kind, int i) => out.add(
    SpecNormalizeWork(
      kind: kind,
      path: path,
      field: field,
      line: i + 1,
      text: lines[i],
    ),
  );
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final f = _fence.firstMatch(line);
    if (fence != null) {
      if (f != null && f.group(1)![0] == fence[0]) fence = null;
      continue;
    }
    if (f != null) {
      fence = f.group(1);
      continue;
    }
    if (line.trimLeft().startsWith('>')) continue;
    final alone =
        (i == 0 || lines[i - 1].trim().isEmpty) &&
        (i == lines.length - 1 || lines[i + 1].trim().isEmpty);
    if (alone && RegExp(r'^\*\*[^*\n]+\*\*[.:!?]?$').hasMatch(line)) {
      add('boldLine', i);
    }
    for (final m in _codeSpan.allMatches(line)) {
      final inner = m.group(2)!;
      if (inner.trim().isEmpty) continue;
      final padded =
          inner.startsWith(' ') &&
          inner.endsWith(' ') &&
          !inner.startsWith('  ') &&
          !inner.endsWith('  ') &&
          inner.contains('`');
      if ((inner.startsWith(' ') || inner.endsWith(' ')) && !padded) {
        add('codeSpanSpaces', i);
        break;
      }
    }
    final prose = line.replaceAll(_codeSpan, '');
    if (_htmlTag
        .allMatches(prose)
        .any(
          (m) =>
              !_allowedHtml.contains(m.group(1)!.toLowerCase()) &&
              !prose.startsWith('<!--', m.start),
        )) {
      add('html', i);
    }
    if (prose.contains('___')) add('underscoreRun', i);
    if (_schematicBareUrl.hasMatch(prose.replaceAll(_autolinkSpan, ''))) {
      add('schematicUrl', i);
    }
  }
  return out;
}

/// The worklist of a run as Markdown (`--worklist <file.md>`): per document
/// (in the order given) its items by kind, each with its place and line.
String renderSpecNormalizeWorklist(
  Map<String, List<SpecNormalizeWork>> byFile,
) {
  final total = byFile.values.fold<int>(0, (a, w) => a + w.length);
  final b = StringBuffer()
    ..writeln('# Normalization worklist')
    ..writeln()
    ..writeln(
      '$total item${total == 1 ? '' : 's'} the normalizer leaves, for an '
      'agent to rewrite by hand (`tomspecs :spec-normalize`; SOM §11.3, '
      '*Markdown inside a value*).',
    );
  for (final MapEntry(key: file, value: items) in byFile.entries) {
    b
      ..writeln()
      ..writeln('## $file')
      ..writeln();
    if (items.isEmpty) {
      b.writeln('Nothing left.');
      continue;
    }
    var first = true;
    for (final MapEntry(key: kind, value: what)
        in kSpecNormalizeWorkKinds.entries) {
      final of = [
        for (final w in items)
          if (w.kind == kind) w,
      ];
      if (of.isEmpty) continue;
      if (!first) b.writeln();
      first = false;
      b
        ..writeln('### $kind')
        ..writeln()
        ..writeln('${what[0].toUpperCase()}${what.substring(1)}.')
        ..writeln();
      for (final w in of) {
        final at = w.field == null
            ? '`${w.path}`'
            : '`${w.path}` / `${w.field}`';
        b.writeln('- $at, line ${w.line}: ${_quoted(w.text.trim())}');
      }
    }
  }
  return b.toString();
}

/// [text] as an inline code span that holds it (a longer fence when it holds
/// backticks), padded when it begins or ends with one.
String _quoted(String text) {
  var longest = 0;
  for (final m in RegExp('`+').allMatches(text)) {
    if (m.group(0)!.length > longest) longest = m.group(0)!.length;
  }
  final fence = '`' * (longest + 1);
  final pad = text.startsWith('`') || text.endsWith('`') ? ' ' : '';
  return '$fence$pad$text$pad$fence';
}
