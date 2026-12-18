/// One section's history through a release, read from the release's round
/// change reports (`tom_specs_release_cycles.md` §RCY-MRK-RND; the report
/// format, `tom_specs_change_report.md`).
///
/// [SpecChangeReport.read] reads a round report: its embedded section
/// (checked against `change-report/1.1`) and its changed sections as they
/// stood and stand. [sectionHistory] takes the reports of one release, in
/// round order, follows one section through them — by its path, and once
/// known by its section-id chain, which a move keeps and whose renames the
/// reports record — and writes the history document: the section as it
/// stood at the release's base with every change of the release marked,
/// then the section round by round. Finding the reports, ordering them by
/// their end commits and writing the file are the caller's
/// (`tomspecs :spec-section-history`).
library;

import '../spec_embedded.dart';
import '../spec_json_schema.dart';
import '../spec_markdown_table.dart';
import '../spec_review_annotations.dart';
import 'spec_round_end.dart';

/// Why reports are not read, or no history is written from them.
enum SpecSectionHistoryRefusalCode {
  /// A report does not read: no `CHANGES` section, YAML that does not
  /// parse, or a value that fails `change-report.schema.json`.
  reportInvalid,

  /// A report given is not a round report (`kind: base-to-release`).
  notRound,

  /// The reports are of more than one release: a history covers one.
  mixedReleases,
}

/// Reports [SpecChangeReport.read] or [sectionHistory] does not take.
class SpecSectionHistoryRefusal implements Exception {
  /// Why.
  final SpecSectionHistoryRefusalCode code;

  /// The report it concerns (its name), when one.
  final String? concerns;

  /// What is wrong, in words.
  final String message;

  /// Creates a refusal.
  const SpecSectionHistoryRefusal(this.code, this.message, {this.concerns});

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'concerns': concerns,
    'message': message,
  };

  @override
  String toString() => 'SpecSectionHistoryRefusal(${code.name}): $message';
}

/// One changed section of a change report (`CS-<n>`).
class SpecChangeReportSection {
  /// Its number in the report.
  final int number;

  /// The document.
  final String document;

  /// The section's path (the earlier one for a removed item).
  final String path;

  /// Its section-id chain.
  final String chain;

  /// Its part of the rendition at the round start, every marker as
  /// written; null when it did not exist then.
  final String? start;

  /// The same as it stood at the round's end; null when it was removed.
  final String? now;

  /// Creates a section.
  const SpecChangeReportSection({
    required this.number,
    required this.document,
    required this.path,
    required this.chain,
    required this.start,
    required this.now,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'number': number,
    'document': document,
    'path': path,
    'chain': chain,
    'start': start,
    'now': now,
  };
}

/// A change report as [SpecChangeReport.read] reads it.
class SpecChangeReport {
  /// What the report is called (its file), for messages and the history's
  /// header.
  final String name;

  /// The embedded section's value (`change-report.schema.json`).
  final Map<String, Object?> data;

  /// The changed sections, in the report's order.
  final List<SpecChangeReportSection> sections;

  /// Creates a report.
  const SpecChangeReport(this.name, this.data, this.sections);

  /// `round` or `base-to-release`.
  String get kind => data['kind'] as String;

  /// The product of the release.
  String get product => data['product'] as String;

  /// The release's version.
  String get version => data['version'] as String;

  /// The round (`round-2`); null for a report that is no round report.
  String? get round => data['round'] as String?;

  /// The review's step folder, or null.
  String? get step => data['step'] as String?;

  /// The commit the round started at.
  String? get fromCommit => data['fromCommit'] as String?;

  /// The commit the round ended at.
  String? get toCommit => data['toCommit'] as String?;

  /// Every change entry (`$defs/change`), in the report's order.
  List<Map<String, Object?>> get changes => [
    for (final c in data['changes'] as List) (c as Map).cast<String, Object?>(),
  ];

  /// The dependency update's planning writes (`$defs/planningWrite`,
  /// `change-report.schema.json` 1.1), in the report's order; empty for a
  /// report that lists none (every 1.0 report).
  List<Map<String, Object?>> get planningWrites => [
    for (final w in (data['planningWrites'] as List?) ?? const [])
      (w as Map).cast<String, Object?>(),
  ];

  static final RegExp _changesHeading = RegExp(r'^## <!--\[CHANGES\]-->');
  static final RegExp _sectionHeading = RegExp(
    r'^### <!--\[CS-([0-9]+)\]--> (.*)$',
  );
  static final RegExp _partHeading = RegExp(
    r'^#### <!--\[(START|NOW)-[0-9]+\]-->',
  );
  static final RegExp _fence = RegExp(r'^(`{3,})([A-Za-z]*)$');

  /// Reads the change report [markdown] (`change-report/1.0` or `1.2`), called
  /// [name]. Its embedded section is checked against
  /// `change-report.schema.json`, found by [schemas] (default: the bundled
  /// copies). Throws a [SpecSectionHistoryRefusal] (`reportInvalid`).
  static SpecChangeReport read(
    String markdown,
    String name, {
    SpecSchemaResolver? schemas,
  }) {
    SpecSectionHistoryRefusal invalid(String why) => SpecSectionHistoryRefusal(
      SpecSectionHistoryRefusalCode.reportInvalid,
      '$name: $why',
      concerns: name,
    );
    final lines = markdown.split('\n');

    // One pass over the lines, the report's own fenced blocks taken whole
    // (a part's fence is longer than any fence inside it, so a part's
    // headings and fences are never read as the report's).
    String? yaml;
    var inChanges = false;
    final sections = <SpecChangeReportSection>[];
    RegExpMatch? cs;
    String? document, path, start, now, part;
    void finish() {
      if (cs == null) return;
      if (document == null || path == null) {
        throw invalid('CS-${cs!.group(1)} names no Document or Path');
      }
      final title = cs!.group(2)!;
      final prefix = '$document: ';
      sections.add(
        SpecChangeReportSection(
          number: int.parse(cs!.group(1)!),
          document: document!,
          path: path!,
          chain: title.startsWith(prefix)
              ? title.substring(prefix.length)
              : title,
          start: start,
          now: now,
        ),
      );
      cs = null;
      document = path = start = now = part = null;
    }

    for (var k = 0; k < lines.length; k++) {
      final line = lines[k];
      final open = _fence.firstMatch(line);
      if (open != null) {
        final close = lines.indexOf(open.group(1)!, k + 1);
        if (close < 0) {
          throw invalid('the fenced block at line ${k + 1} is not closed');
        }
        final text = lines.sublist(k + 1, close).join('\n');
        if (cs != null && part == 'START') {
          start = text;
        } else if (cs != null && part == 'NOW') {
          now = text;
        } else if (inChanges) {
          yaml ??= text;
        }
        part = null;
        k = close;
        continue;
      }
      if (_changesHeading.hasMatch(line)) {
        finish();
        inChanges = true;
        continue;
      }
      final h = _sectionHeading.firstMatch(line);
      if (h != null) {
        finish();
        cs = h;
        continue;
      }
      final p = _partHeading.firstMatch(line);
      if (p != null) {
        part = p.group(1);
        continue;
      }
      if (line.startsWith('#')) {
        finish();
        inChanges = false;
        continue;
      }
      if (cs == null) continue;
      if (line.startsWith('Document: ')) {
        document = line.substring('Document: '.length);
      } else if (line.startsWith('Path: ')) {
        path = line.substring('Path: '.length);
      }
    }
    finish();

    // The embedded section, checked against its schema.
    if (yaml == null) throw invalid('it has no CHANGES section with a block');
    final parsed = parseEmbeddedYaml(yaml);
    if (parsed.errors.isNotEmpty || parsed.value is! Map) {
      throw invalid('its CHANGES block does not read as a YAML map');
    }
    final value = (parsed.value as Map).cast<String, Object?>();
    final resolver = schemas ?? SpecSchemaResolver();
    final schema = resolver.resolve(kChangeReportSchemaId);
    if (schema == null) {
      throw invalid('the schema $kChangeReportSchemaId is not found');
    }
    final result = SpecJsonSchemaChecker(
      resolver,
    ).check(value, schema, kChangeReportSchemaId);
    if (result.errors.isNotEmpty) {
      final e = result.errors.first;
      throw invalid(
        'its CHANGES block fails change-report/1.1 at '
        '${e.path.isEmpty ? '/' : e.path}: ${e.message}',
      );
    }
    return SpecChangeReport(name, value, sections);
  }
}

/// One round of a section's history.
class SpecSectionRound {
  /// The report it comes from.
  final SpecChangeReport report;

  /// The section as the report holds it.
  final SpecChangeReportSection section;

  /// The report's changes of the section, in the report's order.
  final List<Map<String, Object?>> changes;

  /// Creates a round.
  const SpecSectionRound(this.report, this.section, this.changes);

  /// The change items of its changes, in order, each once.
  List<String> get changeItems {
    final items = <String>[];
    for (final c in changes) {
      for (final i in (c['changeItems'] as List).cast<String>()) {
        if (!items.contains(i)) items.add(i);
      }
    }
    return items;
  }

  /// How many of its changes were made without a mark.
  int get unattributed =>
      changes.where((c) => c['unattributed'] == true).length;

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'report': report.name,
    'round': report.round,
    'step': report.step,
    'fromCommit': report.fromCommit,
    'toCommit': report.toCommit,
    'path': section.path,
    'chain': section.chain,
    'changeItems': changeItems,
    'unattributed': unattributed,
    'added': section.start == null,
    'removed': section.now == null,
  };
}

/// What [sectionHistory] answers.
class SpecSectionHistory {
  /// The section's path as asked.
  final String section;

  /// The document, when the rounds name one; null without history.
  final String? document;

  /// The section's section-id chain (its latest); null without history.
  final String? chain;

  /// The reports read, in order.
  final List<SpecChangeReport> reports;

  /// The rounds that changed the section, in order; empty: no history.
  final List<SpecSectionRound> rounds;

  /// The history document; null without history.
  final String? markdown;

  /// Creates a history.
  const SpecSectionHistory({
    required this.section,
    required this.document,
    required this.chain,
    required this.reports,
    required this.rounds,
    required this.markdown,
  });

  /// Whether any report holds the section.
  bool get hasHistory => rounds.isNotEmpty;

  /// The newest end commit of the reports read.
  String? get newestCommit => reports.isEmpty ? null : reports.last.toCommit;

  /// The canonical JSON form (without the document's text).
  Map<String, Object?> toJson() => {
    'section': section,
    'document': document,
    'chain': chain,
    'reports': [for (final r in reports) r.name],
    'newestCommit': newestCommit,
    'rounds': [for (final r in rounds) r.toJson()],
    'noHistory': !hasHistory,
  };
}

/// The history of the section [section] (a document path, the root's
/// section id first) through the round reports [reports] of one release, in
/// round order:
///
/// 1. every report must be a round report (`notRound`) of the same product
///    and version (`mixedReleases`);
/// 2. the section is followed from the newest report back: a changed
///    section of a report is the section's when its path is [section] — or,
///    once its section-id chain is known ([chain] when given, else that of
///    the newest section found by path), when its chain is one the section
///    has held: a move keeps the chain, a rename of its section id is
///    recorded as an `itemId` change and adds the old chain; [document]
///    narrows it to one document;
/// 3. the history document ([SpecSectionHistory.markdown]): a header (the
///    release, the section's path and chain, the reports read, the newest
///    end commit); the section as it stood at the release's base — the
///    original of the earliest round holding it — with every change of the
///    release marked, each mark naming the change items of the round marks
///    it overlaps, the conflict blocks as the rounds recorded them and a
///    removal; then each round's section as its report holds it, with the
///    round, the step, the change items, the two commits and its changes,
///    unattributed ones flagged.
///
/// No report holding the section: no rounds, no document. Throws a
/// [SpecSectionHistoryRefusal].
SpecSectionHistory sectionHistory(
  List<SpecChangeReport> reports, {
  required String section,
  String? chain,
  String? document,
}) {
  for (final r in reports) {
    if (r.kind != 'round') {
      throw SpecSectionHistoryRefusal(
        SpecSectionHistoryRefusalCode.notRound,
        '${r.name} is a ${r.kind} report, not a round report',
        concerns: r.name,
      );
    }
  }
  for (final r in reports.skip(1)) {
    final first = reports.first;
    if (r.product != first.product || r.version != first.version) {
      throw SpecSectionHistoryRefusal(
        SpecSectionHistoryRefusalCode.mixedReleases,
        '${r.name} is of ${r.product} ${r.version}, ${first.name} of '
        '${first.product} ${first.version}: a history covers one release',
        concerns: r.name,
      );
    }
  }

  final chains = <String>{if (chain != null) chain};
  final found = <SpecSectionRound>[];
  for (final r in reports.reversed) {
    final changes = r.changes;
    for (final s in r.sections) {
      if (document != null && s.document != document) continue;
      final hit = chains.isEmpty ? s.path == section : chains.contains(s.chain);
      if (!hit) continue;
      chains.add(s.chain);
      final own = [
        for (final c in changes)
          if (c['document'] == s.document && c['section'] == s.path) c,
      ];
      for (final c in own) {
        if (c['what'] != 'itemId') continue;
        final segments = s.chain.split(' > ');
        if (segments.last == c['new'] && c['old'] is String) {
          segments[segments.length - 1] = c['old'] as String;
          chains.add(segments.join(' > '));
        }
      }
      found.insert(0, SpecSectionRound(r, s, own));
      break;
    }
  }
  if (found.isEmpty) {
    return SpecSectionHistory(
      section: section,
      document: document,
      chain: chain,
      reports: reports,
      rounds: const [],
      markdown: null,
    );
  }
  final last = found.last.section;
  return SpecSectionHistory(
    section: section,
    document: last.document,
    chain: last.chain,
    reports: reports,
    rounds: found,
    markdown: _history(section, last, reports, found, {
      for (final c in chains) c.split(' > ').last,
    }),
  );
}

// ---------------------------------------------------------------------------
// The document
// ---------------------------------------------------------------------------

String _history(
  String section,
  SpecChangeReportSection last,
  List<SpecChangeReport> reports,
  List<SpecSectionRound> rounds,
  Set<String> ids,
) {
  final first = reports.first;
  final b = StringBuffer()
    ..writeln('# <!--[SECTION-HISTORY]--> Section History: ${last.chain}')
    ..writeln()
    ..writeln('Product: ${first.product}')
    ..writeln('Version: ${first.version}')
    ..writeln('Document: ${last.document}')
    ..writeln('Section: $section')
    ..writeln('Chain: ${last.chain}')
    ..writeln(
      'Reports: ${[for (final r in reports) '${r.round} (${r.name})'].join(', ')}',
    )
    ..writeln('NewestCommit: ${reports.last.toCommit}')
    ..writeln('Rounds: ${[for (final r in rounds) r.report.round].join(', ')}');

  // Through the release.
  final base = rounds.first.section.start;
  final lastRound = rounds.last;
  final removed = lastRound.section.now == null;
  final newest = lastRound.section.now ?? lastRound.section.start ?? '';
  final marks = [
    for (final r in rounds) ...releaseChangeMarksOf(r.section.now ?? ''),
  ];
  b
    ..writeln()
    ..writeln('## <!--[THROUGH-RELEASE]--> Through the Release')
    ..writeln()
    ..writeln(
      base == null
          ? 'The section did not exist at the release\'s base: it was added in '
                '${rounds.first.report.round}. Every change of the release is '
                'marked, each naming the change items of the round marks it '
                'overlaps.'
          : 'The section as it stood at the release\'s base (the start of '
                '${rounds.first.report.round}), every change of the release '
                'marked, each naming the change items of the round marks it '
                'overlaps.',
    )
    ..writeln()
    ..writeln(
      _markedDiff(
        _clean(base ?? '', ids),
        _clean(newest, ids),
        marks,
      ).trimRight(),
    );
  if (removed) {
    final items = lastRound.changeItems;
    b
      ..writeln()
      ..writeln(
        'Removed in ${lastRound.report.round}'
        '${items.isEmpty ? '' : ' (${items.join(', ')})'}'
        '${lastRound.unattributed > 0 ? ', unattributed' : ''}.',
      );
  }
  final conflicts = <String>[];
  for (final r in rounds) {
    for (final c in conflictBlocksOf(r.section.now ?? '')) {
      if (conflicts.contains(c)) continue;
      conflicts.add(c);
      b
        ..writeln()
        ..writeln('Conflict recorded in ${r.report.round}:')
        ..writeln()
        ..writeln(c);
    }
  }

  // Round by round.
  b
    ..writeln()
    ..writeln('## <!--[ROUNDS]--> Round by Round');
  for (var k = 0; k < rounds.length; k++) {
    final r = rounds[k];
    final s = r.section;
    final items = r.changeItems;
    b
      ..writeln()
      ..writeln('### <!--[ROUND-${k + 1}]--> ${r.report.round}')
      ..writeln()
      ..writeln('Report: ${r.report.name}');
    if (r.report.step != null) b.writeln('Step: ${r.report.step}');
    b
      ..writeln('FromCommit: ${r.report.fromCommit}')
      ..writeln('ToCommit: ${r.report.toCommit}')
      ..writeln('Path: ${s.path}')
      ..writeln('ChangeItems: ${items.isEmpty ? '-' : items.join(', ')}')
      ..writeln('Unattributed: ${r.unattributed}')
      ..writeln('Changes: ${r.changes.map(_describe).join('; ')}')
      ..writeln();
    if (s.start == null) b.writeln('Added in this round.\n');
    if (s.now case final now?) {
      b.writeln(_display(now).trimRight());
    } else {
      b
        ..writeln('Removed in this round; it stood:')
        ..writeln()
        ..writeln(_display(s.start ?? '').trimRight());
    }
  }
  return b.toString();
}

/// How a change entry reads in a round's `Changes:` field.
String _describe(Map<String, Object?> c) {
  final what = switch (c['what']) {
    'formField' => 'form field ${c['field']}',
    'item' => 'item ${c['sectionId'] ?? c['path']}',
    'itemId' => 'section id',
    final String w => w,
    _ => '',
  };
  final items = (c['changeItems'] as List).cast<String>();
  return '${c['kind']} $what'
      '${items.isEmpty ? '' : ' (${items.join(', ')})'}'
      '${c['unattributed'] == true ? ', unattributed' : ''}';
}

final RegExp _hashHeading = RegExp(r'^#+ (.*)$');
final RegExp _divHeading = RegExp(
  r'^<div class="heading[0-9]+"[^>]*>(.*)</div>$',
);
final RegExp _keyValue = RegExp(r'<!--\[[^\]]*\][^>]*-->\s*');
final RegExp _anchor = RegExp(r'<a id="[^"]*"></a>\s?');

/// A section's part as the history shows it: its heading line a bold
/// `Heading:` line without its key-value region, every anchor removed — a
/// part is shown inside the history, whose own headings frame it.
String _display(String part) {
  final lines = part.split('\n');
  for (var k = 0; k < lines.length; k++) {
    var line = lines[k];
    if (k == 0) {
      final h = _hashHeading.firstMatch(line) ?? _divHeading.firstMatch(line);
      if (h != null) {
        line = '**Heading:** ${h.group(1)!.replaceAll(_keyValue, '')}';
      }
    }
    lines[k] = line.replaceAll(_anchor, '');
  }
  return lines.join('\n');
}

/// [part] as the release has it, shown: its release change marks accepted,
/// its review marks rejected, its blocks removed — and, when [part] is its
/// list's part holding the section as a row of the list's table (an item
/// without a heading of its own: [ids] are the section ids it has held), cut
/// to that row, shown as its own section would show it, so that it compares
/// with a later part where the item has its own heading.
String _clean(String part, Set<String> ids) {
  final own = _headingId.firstMatch(part.split('\n').first)?.group(1);
  final shown = _display(removeAnnotationBlocksText(releaseCleanText(part)));
  if (own == null || ids.contains(own)) return shown;
  return _rowView(shown, ids) ?? shown;
}

final RegExp _headingId = RegExp(r'<!--\[([^\]]+)\]');
final RegExp _cellSplit = RegExp(r'(?<!\\)\|');

List<String> _cells(String row) {
  final cells = row.trim().split(_cellSplit);
  return [for (final c in cells.sublist(1, cells.length - 1)) c.trim()];
}

/// The row of [shown] (a list's part as [_display] shows it) whose first
/// cell is one of [ids], as its item's own part: a heading naming the id and
/// a table of the row's other columns by their column labels; null when no
/// table row names one of [ids].
String? _rowView(String shown, Set<String> ids) {
  final lines = shown.split('\n');
  for (var k = 0; k < lines.length; k++) {
    final line = lines[k];
    if (!line.startsWith('|')) continue;
    final cells = _cells(line);
    if (cells.isEmpty || !ids.contains(cells.first)) continue;
    var h = k;
    while (h > 0 && lines[h - 1].startsWith('|')) {
      h--;
    }
    if (h >= k - 1) return null;
    final labels = _cells(lines[h]);
    final b = StringBuffer()
      ..writeln('**Heading:** ${cells.first}')
      ..writeln()
      ..writeln('| TomSpecField | Value |')
      ..write('| --- | --- |');
    for (var c = 1; c < cells.length && c < labels.length; c++) {
      b.write('\n${specMarkdownTableRow([labels[c], cells[c]])}');
    }
    return '$b';
  }
  return null;
}

// ---------------------------------------------------------------------------
// The marked difference
// ---------------------------------------------------------------------------

/// The operations of a longest common subsequence of [a] and [b]: `=` kept,
/// `-` only in [a], `+` only in [b]; on a tie the one in [a] first.
List<(String, String)> _lcs(List<String> a, List<String> b) {
  final n = a.length, m = b.length;
  final dp = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      dp[i][j] = a[i] == b[j]
          ? dp[i + 1][j + 1] + 1
          : (dp[i + 1][j] >= dp[i][j + 1] ? dp[i + 1][j] : dp[i][j + 1]);
    }
  }
  final ops = <(String, String)>[];
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (a[i] == b[j]) {
      ops.add(('=', a[i]));
      i++;
      j++;
    } else if (dp[i + 1][j] >= dp[i][j + 1]) {
      ops.add(('-', a[i++]));
    } else {
      ops.add(('+', b[j++]));
    }
  }
  while (i < n) {
    ops.add(('-', a[i++]));
  }
  while (j < m) {
    ops.add(('+', b[j++]));
  }
  return ops;
}

/// [ops] with every run of one kind (only `+` or only `-`) that ends with
/// the whitespace kept right before it moved one token left, as long as it
/// does: the whitespace stays outside the mark (`export{++ with audit++} |`,
/// not `export {++with audit ++}|`).
List<(String, String)> _slide(List<(String, String)> ops) {
  final o = [...ops];
  for (var k = 1; k < o.length; k++) {
    if (o[k].$1 == '=' || o[k - 1].$1 != '=') continue;
    var e = k;
    while (e + 1 < o.length && o[e + 1].$1 == o[k].$1) {
      e++;
    }
    while (k >= 1 &&
        o[k - 1].$1 == '=' &&
        o[k - 1].$2.trim().isEmpty &&
        o[e].$2 == o[k - 1].$2) {
      // [= t][x … t] becomes [x' t … ][= t], the run read from t.
      final kind = o[k].$1, t = o[k - 1].$2;
      final run = [for (var i = k; i < e; i++) o[i].$2];
      o.replaceRange(k - 1, e + 1, [
        (kind, t),
        for (final r in run) (kind, r),
        ('=', t),
      ]);
      k--;
      e--;
    }
    k = e;
  }
  return o;
}

final RegExp _token = RegExp(r'\s+|[A-Za-z0-9_]+|[^\sA-Za-z0-9_]');

List<String> _tokens(String s) => [for (final m in _token.allMatches(s)) m[0]!];

/// [newer] as [older] with every difference marked: lines compared first,
/// a changed line paired with the line it replaces and compared word by
/// word, a line only one side holds marked whole (an empty line is kept or
/// dropped unmarked).
String _markedDiff(
  String older,
  String newer,
  List<SpecReleaseChangeMark> marks,
) {
  final out = <String>[];
  final ops = _lcs(older.split('\n'), newer.split('\n'));
  var k = 0;
  while (k < ops.length) {
    if (ops[k].$1 == '=') {
      out.add(ops[k].$2);
      k++;
      continue;
    }
    final gone = <String>[], come = <String>[];
    while (k < ops.length && ops[k].$1 != '=') {
      (ops[k].$1 == '-' ? gone : come).add(ops[k].$2);
      k++;
    }
    final paired = gone.length < come.length ? gone.length : come.length;
    for (var p = 0; p < paired; p++) {
      out.add(_markedLine(gone[p], come[p], marks));
    }
    for (final g in gone.skip(paired)) {
      if (g.trim().isNotEmpty) out.add(_mark(g, '', marks));
    }
    for (final c in come.skip(paired)) {
      out.add(c.trim().isEmpty ? c : _mark('', c, marks));
    }
  }
  return out.join('\n');
}

/// [newer] against [older], one line, word by word; changes separated only
/// by whitespace are one mark.
String _markedLine(
  String older,
  String newer,
  List<SpecReleaseChangeMark> marks,
) {
  final ops = _slide(_lcs(_tokens(older), _tokens(newer)));
  final b = StringBuffer();
  var k = 0;
  while (k < ops.length) {
    if (ops[k].$1 == '=') {
      b.write(ops[k].$2);
      k++;
      continue;
    }
    final gone = StringBuffer(), come = StringBuffer();
    while (k < ops.length) {
      final (op, t) = ops[k];
      if (op == '=') {
        // Kept whitespace between two changes joins them.
        var e = k;
        while (e < ops.length && ops[e].$1 == '=' && ops[e].$2.trim().isEmpty) {
          e++;
        }
        if (e == k || e == ops.length || ops[e].$1 == '=') break;
        for (var w = k; w < e; w++) {
          gone.write(ops[w].$2);
          come.write(ops[w].$2);
        }
        k = e;
        continue;
      }
      (op == '-' ? gone : come).write(t);
      k++;
    }
    b.write(_mark('$gone', '$come', marks));
  }
  return '$b';
}

/// The mark replacing [gone] by [come], with the change items of the round
/// marks it overlaps: a round mark whose removed text and [gone], or whose
/// added text and [come], hold one another word for word — every word (a
/// token that is no whitespace) of the one is a word of the other, neither
/// without words.
String _mark(String gone, String come, List<SpecReleaseChangeMark> marks) {
  Set<String> words(String s) => {
    for (final t in _tokens(s))
      if (t.trim().isNotEmpty) t,
  };
  bool overlap(String a, String b) {
    final x = words(a), y = words(b);
    return x.isNotEmpty &&
        y.isNotEmpty &&
        (x.every(y.contains) || y.every(x.contains));
  }

  final items = <String>[];
  for (final m in marks) {
    if (overlap(m.removed, gone) || overlap(m.added, come)) {
      for (final i in m.changeItems) {
        if (!items.contains(i)) items.add(i);
      }
    }
  }
  final mark = gone.isEmpty
      ? '{++$come++}'
      : come.isEmpty
      ? '{--$gone--}'
      : '{~~$gone~>$come~~}';
  return items.isEmpty ? mark : '$mark${formatChangeToken(items)}';
}
