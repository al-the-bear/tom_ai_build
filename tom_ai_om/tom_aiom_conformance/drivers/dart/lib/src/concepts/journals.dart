/// The POM journals written as Markdown entries, on the Dart side: the host trail, the Q&A journal, a curated memory
/// file, a memory candidates file and a review record. Each file is parsed by its entry grammar (the definition's doc
/// comments, `tom_aiom_definition/lib/src/pom/journals.dart`) into the JSON form of its entries, and each entry is
/// read and checked with the generated class of `tom_aiom_dart`.
///
/// The reader is strict: a line the grammar does not allow is refused (`parse`), an entry the generated class refuses
/// with the class's code at `/entries/<n>/...` (`/...` for a review record, one entry per file). A file read and
/// written without an edit is its text (the round-trip cases).
library;

import 'dart:convert';

import 'package:tom_aiom_dart/tom_aiom_dart.dart';

import '../case_table.dart';
import '../runner.dart';

/// The lines of [text]: a leading BOM dropped, `\r\n` read as `\n`.
List<String> journalLines(String text) =>
    (text.startsWith('\u{FEFF}') ? text.substring(1) : text).replaceAll('\r\n', '\n').split('\n');

Never _parse(String path, String message) => throw ConformanceRejection('parse', path, message);

Map<String, Object?> _checked(
  Map<String, Object?> json,
  String at,
  Map<String, Object?> Function(Map<String, Object?>) read,
) {
  try {
    return read(json);
  } on AiomFormatException catch (e) {
    throw ConformanceRejection(e.code, '$at${e.path}', e.message);
  }
}

Map<String, Object?> _valid(Map<String, Object?> json, List<AiomIssue> issues, String at) {
  if (issues.isNotEmpty) throw ConformanceRejection(issues.first.code, '$at${issues.first.path}', issues.first.message);
  return json;
}

class _JournalDocument implements ConceptDocument {
  _JournalDocument(this.text, this.json);

  final String text;
  final Object? json;

  @override
  Object? toJson() => json;

  @override
  void applyEdit(CaseEdit edit) => throw UnsupportedError('the journals have no writer yet');

  @override
  String write() => text;
}

/// A Markdown journal concept: [parse] turns a file's text into its JSON form.
class JournalConcept implements ConceptImplementation, PartialConcept {
  /// Creates the concept.
  const JournalConcept(this.parse);

  /// Reads and round trips only: the journal writers come with tom_aibuild_base.
  @override
  bool supports(String op) => op != 'edit';

  /// The file's JSON form, or a [ConformanceRejection].
  final Object? Function(String text) parse;

  @override
  ConceptDocument read(String text) => _JournalDocument(text, parse(text));
}

// ── The host trail ──────────────────────────────────────────────────────────────────────────────────────────────

final _trailHead = RegExp(r'^<!--tom-trail-turn (\{.*\})-->$');
const _trailPrompt = '<!--tom-trail-prompt-->';
const _trailAnswer = '<!--tom-trail-answer-->';
const _trailEnd = '<!--tom-trail-end-->';
final _trailEscaped = RegExp(r'^(\\*)<!--tom-trail-');
const _trailKeys = ['id', 'time', 'host', 'session', 'profile', 'model'];

String _trailUnescape(String line) => _trailEscaped.hasMatch(line) && line.startsWith(r'\') ? line.substring(1) : line;

/// A host trail file (`trail.<host>.md`) as `{entries: [HostTrailEntry]}`.
Map<String, Object?> parseHostTrail(String text) {
  final lines = journalLines(text);
  final entries = <Object?>[];
  var i = 0;
  while (i < lines.length) {
    final m = _trailHead.firstMatch(lines[i]);
    if (m == null) {
      if (lines[i].trim().isNotEmpty) _parse('', 'line ${i + 1}: a line outside an entry block');
      i++;
      continue;
    }
    final at = '/entries/${entries.length}';
    Object? head;
    try {
      head = jsonDecode(m.group(1)!);
    } on FormatException {
      _parse(at, 'line ${i + 1}: the header JSON does not parse');
    }
    if (head is! Map) _parse(at, 'line ${i + 1}: the header is no JSON object');
    var j = i + 1;
    while (j < lines.length && lines[j] != _trailPrompt && !lines[j].startsWith('<!--tom-trail-turn ')) {
      j++;
    }
    if (j >= lines.length || lines[j] != _trailPrompt) _parse(at, 'line ${i + 1}: no prompt marker');
    j++;
    final prompt = <String>[];
    while (j < lines.length &&
        lines[j] != _trailAnswer &&
        lines[j] != _trailEnd &&
        !lines[j].startsWith('<!--tom-trail-turn ')) {
      prompt.add(_trailUnescape(lines[j++]));
    }
    if (j >= lines.length || lines[j] != _trailAnswer) _parse(at, 'line ${i + 1}: no answer marker');
    j++;
    final answer = <String>[];
    while (j < lines.length && lines[j] != _trailEnd && !lines[j].startsWith('<!--tom-trail-turn ')) {
      answer.add(_trailUnescape(lines[j++]));
    }
    if (j >= lines.length || lines[j] != _trailEnd) _parse(at, 'line ${i + 1}: no end marker');
    final json = <String, Object?>{
      for (final k in _trailKeys)
        if (head[k] is String) k: head[k],
      'prompt': prompt.join('\n'),
      'answer': answer.join('\n'),
    };
    entries.add(
      _checked(json, at, (j) {
        final e = HostTrailEntry.fromJson(j);
        return _valid(e.toJson(), e.validate(), at);
      }),
    );
    i = j + 1;
  }
  return {'entries': entries};
}

// ── The Q&A journal ─────────────────────────────────────────────────────────────────────────────────────────────

final _qaMeta = RegExp(r'^<!-- qa (\{.*\}) -->$');
final _qaSection = RegExp(r'^#### (.+)$');
final _qaQuestion = RegExp(r'^Question (\d+)$');
const _qaStrings = [
  'id',
  'kind',
  'time',
  'host',
  'session',
  'run',
  'queueItemId',
  'tool',
  'title',
  'questionId',
  'source',
  'answerId',
];
const _qaLists = ['choices', 'suggestedPrompts', 'suggestedTodos'];

String _qaUnquote(String line) => line == '>' ? '' : (line.startsWith('> ') ? line.substring(2) : line.substring(1));

/// A Q&A journal (`qa.<host>.<quest>.md`) as `{entries: [QaJournalEntry]}`; [host] (the file name's) fills an entry
/// without one.
Map<String, Object?> parseQaJournal(String text, {String host = ''}) {
  final blocks = <Map<String, Object?>>[];
  Map<String, Object?>? current;
  String? label;
  List<String>? content;

  void close() {
    final block = current;
    if (block != null && label != null && content != null) {
      final value = content!.join('\n');
      final q = _qaQuestion.firstMatch(label!);
      if (q != null) {
        final questions = (block['questions'] as List<Object?>?) ?? <Object?>[];
        final n = int.parse(q.group(1)!) - 1;
        while (questions.length <= n) {
          questions.add(null);
        }
        questions[n] = value;
        block['questions'] = questions;
      } else if (label == 'Answer') {
        block['answer'] = value;
      } else if (label == "User's question") {
        block['userQuestion'] = value;
      } else if (label == 'Details') {
        block['details'] = value;
      }
    }
    label = null;
    content = null;
  }

  final lines = journalLines(text);
  for (var n = 0; n < lines.length; n++) {
    final line = lines[n];
    final m = _qaMeta.firstMatch(line);
    if (m != null) {
      close();
      Object? meta;
      try {
        meta = jsonDecode(m.group(1)!);
      } on FormatException {
        _parse('/entries/${blocks.length}', 'line ${n + 1}: the metadata JSON does not parse');
      }
      if (meta is! Map) _parse('/entries/${blocks.length}', 'line ${n + 1}: the metadata is no JSON object');
      final block = <String, Object?>{
        for (final k in _qaStrings)
          if (meta[k] is String) k: meta[k],
        for (final k in _qaLists)
          if (meta[k] is List)
            k: [
              for (final x in meta[k] as List)
                if (x is String) x,
            ],
      };
      if ((block['host'] as String? ?? '').isEmpty) block['host'] = host;
      blocks.add(block);
      current = block;
      continue;
    }
    if (current == null) continue;
    final s = _qaSection.firstMatch(line);
    if (s != null) {
      close();
      label = s.group(1)!.trim();
      content = [];
      continue;
    }
    if (label == null) continue;
    if (line.startsWith('>')) {
      content!.add(_qaUnquote(line));
      continue;
    }
    if (line.trim().isEmpty && content!.isEmpty) continue;
    close();
  }
  close();
  final entries = <Object?>[];
  for (final (i, b) in blocks.indexed) {
    if (b['questions'] case final List<Object?> qs) b['questions'] = [for (final q in qs) q ?? ''];
    final at = '/entries/$i';
    entries.add(
      _checked(b, at, (j) {
        final e = QaJournalEntry.fromJson(j);
        return _valid(e.toJson(), e.validate(), at);
      }),
    );
  }
  return {'entries': entries};
}

// ── Memory ──────────────────────────────────────────────────────────────────────────────────────────────────────

const _iso = r'\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})';
final _memoryEntry = RegExp('^-\\s+($_iso)\\s+\\[([^\\]]*)\\]\\s+(.+)\$');
final _candidatePrefix = RegExp(r'^\{session=(\S*) file=([^}]+)\}\s+(.*)$');
final _fence = RegExp(r'^\s{0,3}(```+|~~~+)');

String _percentDecoded(String v) =>
    v.replaceAllMapped(RegExp(r'%([0-9A-Fa-f]{2})'), (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)));

/// A memory candidates file (`candidates.<host>.md`) as `{entries: [MemoryCandidate]}`; every non-blank line is an
/// entry line.
Map<String, Object?> parseMemoryCandidates(String text) {
  final entries = <Object?>[];
  final lines = journalLines(text);
  for (var n = 0; n < lines.length; n++) {
    final line = lines[n];
    if (line.trim().isEmpty) continue;
    final at = '/entries/${entries.length}';
    final m = _memoryEntry.firstMatch(line);
    if (m == null) _parse(at, 'line ${n + 1}: not `- <time> [<host>] <text>`');
    final json = <String, Object?>{'ts': m.group(1), 'host': m.group(2)};
    final p = _candidatePrefix.firstMatch(m.group(3)!.trim());
    if (p != null) {
      final session = _percentDecoded(p.group(1)!);
      if (session.isNotEmpty) json['session'] = session;
      json['targetFile'] = _percentDecoded(p.group(2)!).trim();
      json['text'] = p.group(3)!.trim();
    } else {
      json['text'] = m.group(3)!.trim();
    }
    entries.add(
      _checked(json, at, (j) {
        final e = MemoryCandidate.fromJson(j);
        return _valid(e.toJson(), e.validate(), at);
      }),
    );
  }
  return {'entries': entries};
}

/// A curated memory file as `{sections: [MemoryCuratedSection], factEntries: [MemoryFactEntry]}`: sections at `## `
/// lines outside fenced code, the stamped entry lines outside fences.
Map<String, Object?> parseMemoryCurated(String text) {
  final sections = <Object?>[];
  final facts = <Object?>[];
  String? heading;
  var body = <String>[];
  String? fence;
  final counts = <String, int>{};

  void flush() {
    if (heading == null && !body.any((l) => l.trim().isNotEmpty)) return;
    final json = <String, Object?>{};
    if (heading != null) {
      json['heading'] = heading;
      json['occurrence'] = counts[heading] ?? 0;
      counts[heading] = (counts[heading] ?? 0) + 1;
    }
    json['body'] = body.join('\n').replaceAll(RegExp(r'^\n+|\n+$'), '');
    final at = '/sections/${sections.length}';
    sections.add(
      _checked(json, at, (j) {
        final e = MemoryCuratedSection.fromJson(j);
        return _valid(e.toJson(), e.validate(), at);
      }),
    );
  }

  for (final line in journalLines(text)) {
    final f = _fence.firstMatch(line);
    if (fence != null) {
      if (f != null && f.group(1)![0] == fence[0] && f.group(1)!.length >= fence.length) fence = null;
      body.add(line);
      continue;
    }
    if (f != null) {
      fence = f.group(1);
      body.add(line);
      continue;
    }
    if (line.startsWith('## ')) {
      flush();
      heading = line.substring(3).trim();
      body = [];
      continue;
    }
    body.add(line);
    final m = _memoryEntry.firstMatch(line);
    if (m != null) {
      final at = '/factEntries/${facts.length}';
      facts.add(
        _checked({'ts': m.group(1), 'host': m.group(2), 'text': m.group(3)!.trim()}, at, (j) {
          final e = MemoryFactEntry.fromJson(j);
          return _valid(e.toJson(), e.validate(), at);
        }),
      );
    }
  }
  flush();
  return {'sections': sections, 'factEntries': facts};
}

// ── Review records ──────────────────────────────────────────────────────────────────────────────────────────────

const _checks = ['completeness', 'correctness', 'analysis', 'tests', 'documentation', 'scope', 'commits'];
final _reviewTitle = RegExp(r'^# Review round ([1-9]\d*) of (\S+)$');
final _reviewQuest = RegExp(r'^- \*\*Quest:\*\* (.+)$');
final _reviewVerdict = RegExp(r'^- \*\*Verdict:\*\* (.+)$');
final _reviewRecorded = RegExp(r'^- \*\*Recorded:\*\* (\S+?)(?: by (.+))?$');
final _reviewRange = RegExp(
  r'^- `([^`]+)` \((branch|main)(?: ([^)]+))?\): `([0-9a-f]*)\.\.([0-9a-f]*)`, (\d+) commits?(?:, (\d+) by others)?$',
);
final _reviewRow = RegExp(r'^\| ([1-7]) \| (\w+) \| (passed|failed|n/a|—) \| (.*) \|$');
final _reviewFinding = RegExp(r'^- \*\*(R[1-9]\d*-[1-9]\d*)\*\* \((blocking|advisory)((?:, [^,)]+)*)\): (.*)$');
final _reviewChange = RegExp(r'^  - Required change: (.*)$');
final _reviewEarlier = RegExp(r'^- \*\*(R[1-9]\d*-[1-9]\d*)\*\* (fixed|still open): (.*)$');

/// A review record (`review-<round>.md`) as a `ReviewRecord`.
Map<String, Object?> parseReviewRecord(String text) {
  final lines = journalLines(text);
  RegExpMatch need(int n, RegExp rx, String field) {
    final m = n < lines.length ? rx.firstMatch(lines[n]) : null;
    if (m == null) _parse('/$field', 'line ${n + 1}: not the $field line');
    return m;
  }

  final title = need(0, _reviewTitle, 'round');
  final quest = need(2, _reviewQuest, 'quest');
  final verdict = need(3, _reviewVerdict, 'verdict');
  final recorded = need(4, _reviewRecorded, 'at');
  final record = <String, Object?>{
    'unit': title.group(2),
    'quest': quest.group(1),
    'round': int.parse(title.group(1)!),
    'verdict': verdict.group(1),
    'at': recorded.group(1),
    if (recorded.group(2) != null) 'by': recorded.group(2),
  };
  final ranges = <Object?>[], checks = <Object?>[], findings = <Map<String, Object?>>[], earlier = <Object?>[];
  String? section;
  for (var n = 5; n < lines.length; n++) {
    final line = lines[n];
    if (line.startsWith('## ')) {
      section = line.substring(3);
      continue;
    }
    if (line.trim().isEmpty) continue;
    if (section == 'Ranges') {
      final m = _reviewRange.firstMatch(line);
      if (m != null) {
        ranges.add({
          'repository': m.group(1),
          'on': m.group(2),
          if (m.group(3) != null) 'branch': m.group(3),
          'from': m.group(4),
          'to': m.group(5),
          'commits': int.parse(m.group(6)!),
          if (m.group(7) != null) 'byOthers': int.parse(m.group(7)!),
        });
        continue;
      }
      if (line == '- (none recorded)') continue;
    } else if (section == 'Checks') {
      final m = _reviewRow.firstMatch(line);
      if (m != null && _checks.contains(m.group(2))) {
        final note = m.group(4)!.replaceAll(r'\|', '|').trim();
        checks.add({
          'check': m.group(2),
          if (m.group(3) != '—') 'result': m.group(3),
          if (note.isNotEmpty) 'note': note,
        });
        continue;
      }
      if (line == '| # | Check | Result | Note |' || line == '| --- | --- | --- | --- |') continue;
    } else if (section == 'Findings') {
      final m = _reviewFinding.firstMatch(line);
      if (m != null) {
        final parts = [
          for (final p in m.group(3)!.split(','))
            if (p.trim().isNotEmpty) p.trim(),
        ];
        final check = parts.isNotEmpty && _checks.contains(parts.last) ? parts.removeLast() : null;
        findings.add({
          'id': m.group(1),
          'severity': m.group(2),
          if (parts.isNotEmpty) 'repository': parts.join(', '),
          'check': ?check,
          'text': m.group(4),
        });
        continue;
      }
      final c = _reviewChange.firstMatch(line);
      if (c != null && findings.isNotEmpty) {
        findings.last['change'] = c.group(1);
        continue;
      }
      if (line == '- none') continue;
    } else if (section == 'Earlier findings') {
      final m = _reviewEarlier.firstMatch(line);
      if (m != null) {
        earlier.add({'id': m.group(1), 'status': m.group(2), 'text': m.group(3)});
        continue;
      }
    }
    _parse('', 'line ${n + 1}: a line the ${section ?? 'record'} section does not allow');
  }
  record['ranges'] = ranges;
  record['checks'] = checks;
  record['findings'] = findings;
  if (earlier.isNotEmpty) record['earlierFindings'] = earlier;
  return _checked(record, '', (j) {
    final e = ReviewRecord.fromJson(j);
    return _valid(e.toJson(), e.validate(), '');
  });
}

/// The Markdown journal concepts, by concept name.
final Map<String, ConceptImplementation> journalConcepts = {
  'host_trail': const JournalConcept(parseHostTrail),
  'qa_journal': const JournalConcept(parseQaJournal),
  'memory_curated': const JournalConcept(parseMemoryCurated),
  'memory_candidates': const JournalConcept(parseMemoryCandidates),
  'review_record': const JournalConcept(parseReviewRecord),
};
