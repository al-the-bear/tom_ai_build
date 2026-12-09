/// The semantic diff of two specification versions (RC-T1,
/// `tom_specs_release_cycles.md`): two document sets compared document by
/// document and section by section, built on [compareSpecVersions].
///
/// [specDiff] is pure: it takes both sides as documents (each a map of file
/// name to document; the files of one root are fragments of one document)
/// and answers every change by document path — `added`, `removed`, `moved`
/// (list items matched by section id; an item moved to another list keeping
/// its stored section id), `changed` — with the old and new value, a word
/// diff for text, embedded values by entry and the heading change ids of the
/// changed section beside it. [specDiffMarkdown] writes the report. Reading
/// files, folders and git versions is the caller's (`tomspecs :spec-diff`).
library;

import '../spec_document.dart';
import '../spec_document_set.dart';
import '../spec_embedded.dart';
import '../spec_json_schema.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart';
import 'spec_change_marks.dart';
import 'spec_version_compare.dart';

/// How the inline marks of both sides are read before they are compared.
enum SpecDiffMarks {
  /// Every mark accepted and every comment, question and conflict block
  /// removed: the clean new state of each side.
  accept,

  /// Every mark rejected and every block removed: the state before the
  /// marked changes.
  reject,

  /// As written: marks and blocks are part of the text.
  keep,
}

/// What happened at a place.
enum SpecDiffChangeKind {
  /// Only the later side holds it.
  added,

  /// Only the earlier side holds it.
  removed,

  /// A list item standing at another path (matched by its section id).
  moved,

  /// Both hold it, different.
  changed,
}

/// Why two sides are not compared.
enum SpecDiffRefusalCode {
  /// The earlier side's documents do not form a document set.
  fromDocuments,

  /// The later side's documents do not form a document set.
  toDocuments,
}

/// Two sides [specDiff] does not compare.
class SpecDiffRefusal implements Exception {
  /// Why.
  final SpecDiffRefusalCode code;

  /// The refusal of the document set.
  final Map<String, Object?>? set;

  /// What is wrong, in words.
  final String message;

  /// Creates a refusal.
  const SpecDiffRefusal(this.code, this.message, {this.set});

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'set': set,
    'message': message,
  };

  @override
  String toString() => 'SpecDiffRefusal(${code.name}): $message';
}

/// One change of the diff.
class SpecDiffChange {
  /// The place: a value's path, an item's path (its later one for a move).
  final String path;

  /// What happened.
  final SpecDiffChangeKind kind;

  /// A form field's name; `@headline`, `@codeSpec`, `@units`, `@sectionId`
  /// (an item's section id); for an embedded value `#<key><pointer>` (the
  /// entry by its item key and the place inside it, `#DEP-2/status`), or
  /// the pointer alone for a value that is no keyed list; null otherwise.
  final String? field;

  /// For a move: the earlier path and the later one.
  final String? from, to;

  /// The value before (null when added): a text as read, or for an
  /// embedded value any JSON value.
  final Object? oldValue;

  /// The value after (null when removed).
  final Object? newValue;

  /// For a changed text: the later text with its differences marked as
  /// review marks render them ([markChangeText]).
  final String? textDiff;

  /// The heading change ids of the section the change belongs to, in the
  /// later side (the earlier one for a removal); null when it holds none.
  final List<String>? changeIds;

  /// The section the change belongs to (its group in the report).
  final String section;

  /// Creates a change.
  const SpecDiffChange({
    required this.path,
    required this.kind,
    required this.section,
    this.field,
    this.from,
    this.to,
    this.oldValue,
    this.newValue,
    this.textDiff,
    this.changeIds,
  });

  /// The canonical JSON form: `path` and `kind`, then each other key that
  /// has a value.
  Map<String, Object?> toJson() => {
    'path': path,
    'kind': kind.name,
    if (field != null) 'field': field,
    if (from != null) 'from': from,
    if (to != null) 'to': to,
    if (oldValue != null) 'old': oldValue,
    if (newValue != null) 'new': newValue,
    if (textDiff != null) 'textDiff': textDiff,
    if (changeIds != null) 'changeIds': changeIds,
  };
}

/// One document of the diff.
class SpecDiffDocument {
  /// Its name: the first fragment's file name (the later side's).
  final String document;

  /// Its root's section id (`SBP`).
  final String root;

  /// Its changes, by path.
  final List<SpecDiffChange> changes;

  /// Creates a document.
  const SpecDiffDocument(this.document, this.root, this.changes);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'document': document,
    'root': root,
    'changes': [for (final c in changes) c.toJson()],
  };
}

/// What [specDiff] answers.
class SpecDiff {
  /// The two sides, as named.
  final String from, to;

  /// Every document either side holds, the later side's first.
  final List<SpecDiffDocument> documents;

  /// Creates a diff.
  const SpecDiff(this.from, this.to, this.documents);

  /// How many changes of each kind, and in all.
  Map<String, int> get counts {
    final c = {for (final k in SpecDiffChangeKind.values) k.name: 0};
    var total = 0;
    for (final d in documents) {
      for (final ch in d.changes) {
        c[ch.kind.name] = c[ch.kind.name]! + 1;
        total++;
      }
    }
    return {...c, 'total': total};
  }

  /// Whether the two sides are equal.
  bool get isEmpty => documents.every((d) => d.changes.isEmpty);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'from': from,
    'to': to,
    'documents': [for (final d in documents) d.toJson()],
    'counts': counts,
  };
}

/// The semantic diff of [from] and [to] (each a map of file name to
/// document; the files of one root are fragments of one document, assembled
/// first — refused `fromDocuments` / `toDocuments`), named [fromLabel] and
/// [toLabel]:
///
/// - documents are matched by their root; a document of one side only is
///   compared with nothing;
/// - each side's inline marks are read as [marks] says first;
/// - each pair is compared value by value ([compareSpecVersions]): content
///   values, form fields by name, headlines, `codeSpec`, `units` (changed
///   ones with the word diff [SpecDiffChange.textDiff] where they are text),
///   embedded values as data by entry, list items by section id — an item of
///   one side only `added` / `removed`, its values not listed again; an item
///   standing at another path `moved` (and its changed values listed under
///   its later path: moved and changed is both); an item of one side only
///   whose stored section id the other side holds in another list `moved`
///   there, its values compared by their place inside it; a renamed item's
///   section id `changed` (`@sectionId`); the order of a list is its items'
///   moves;
/// - [path] keeps the changes at or below a document path (a move by either
///   of its paths);
/// - beside each change the heading change ids of its section
///   ([SpecDiffChange.changeIds]); they are never a change themselves.
///
/// [model] reads both sides (a field of one side only is added or removed);
/// [schemas] finds the embedded members' schemas. Throws a
/// [SpecDiffRefusal].
SpecDiff specDiff(
  SpecModel model, {
  required Map<String, SpecDocument> from,
  required Map<String, SpecDocument> to,
  String fromLabel = 'from',
  String toLabel = 'to',
  SpecDiffMarks marks = SpecDiffMarks.accept,
  String? path,
  SpecSchemaResolver? schemas,
}) {
  SpecDocumentSet assemble(
    Map<String, SpecDocument> docs,
    SpecDiffRefusalCode code,
  ) {
    try {
      return SpecDocumentSet.fromFragments(model, docs);
    } on SpecDocumentSetError catch (e) {
      throw SpecDiffRefusal(
        code,
        'the ${code == SpecDiffRefusalCode.fromDocuments ? fromLabel : toLabel} '
        'documents do not form a set: ${e.message}',
        set: e.toJson(),
      );
    }
  }

  final fromSet = assemble(from, SpecDiffRefusalCode.fromDocuments);
  final toSet = assemble(to, SpecDiffRefusalCode.toDocuments);
  final refl = SpecReflection(model);
  final pairs = <(String, String, SpecDocument, SpecDocument)>[];
  for (final name in toSet.names) {
    final root = toSet.rootOf(name)!;
    final old = fromSet.nameOf(root);
    pairs.add((
      name,
      root,
      old == null ? SpecDocument() : fromSet[old]!,
      toSet[name]!,
    ));
  }
  for (final name in fromSet.names) {
    final root = fromSet.rootOf(name)!;
    if (toSet.nameOf(root) != null) continue;
    pairs.add((name, root, fromSet[name]!, SpecDocument()));
  }

  final documents = <SpecDiffDocument>[];
  for (final (name, rootType, before, after) in pairs) {
    final a = _resolved(before, marks), b = _resolved(after, marks);
    final changes = _diffDocument(model, a, b, schemas);
    final kept = path == null
        ? changes
        : [
            for (final c in changes)
              if (_under(c.path, path) ||
                  (c.from != null && _under(c.from!, path)))
                c,
          ];
    documents.add(
      SpecDiffDocument(
        name,
        refl.rootSegment(model.rootByType(rootType)),
        kept,
      ),
    );
  }
  return SpecDiff(fromLabel, toLabel, documents);
}

bool _under(String p, String prefix) => p == prefix || p.startsWith('$prefix/');

/// A copy of [doc] with every text read as [marks] says.
SpecDocument _resolved(SpecDocument doc, SpecDiffMarks marks) {
  if (marks == SpecDiffMarks.keep) return doc;
  final accept = marks == SpecDiffMarks.accept;
  String read(String v) => v.contains('{') || v.contains('>')
      ? applyInlineMarksText(removeAnnotationBlocksText(v), accept: accept)
      : v;
  final copy = SpecDocument()..loadJson(doc.toJson());
  for (final p in [...copy.contentPaths]) {
    copy.setContent(p, read(copy.content(p)!));
  }
  for (final p in [...copy.formPaths]) {
    for (final f in [...copy.formFieldNames(p)]) {
      copy.setFormField(p, f, read(copy.formField(p, f)!));
    }
  }
  for (final p in [...copy.headlinePaths]) {
    copy.setHeadline(p, read(copy.headline(p)!));
  }
  return copy;
}

/// The changes of [b] against [a], one document's two versions.
List<SpecDiffChange> _diffDocument(
  SpecModel model,
  SpecDocument a,
  SpecDocument b,
  SpecSchemaResolver? schemas,
) {
  final cmp = compareSpecVersions(
    a,
    b,
    model: model,
    view: SpecCompareView.raw,
    schemas: schemas,
  );
  List<String>? ids(SpecDocument d, String section) {
    final v = d.changes(section);
    return v == null || v.isEmpty ? null : v;
  }

  final out = <SpecDiffChange>[];
  void value(SpecVersionChange c, {String? at, String? section}) {
    final p = at ?? c.path;
    final s = section ?? c.section;
    final removed = c.kind == SpecVersionChangeKind.removed;
    final changeIds = ids(removed ? a : b, s);
    final kind = SpecDiffChangeKind.values.byName(c.kind.name);
    if (c.embedded case final entries? when entries.isNotEmpty) {
      for (final e in entries) {
        out.add(
          SpecDiffChange(
            path: p,
            kind: SpecDiffChangeKind.values.byName(e.kind.name),
            section: s,
            field: e.key == null ? e.pointer : '#${e.key}${e.pointer}',
            oldValue: e.oldValue,
            newValue: e.newValue,
            changeIds: changeIds,
          ),
        );
      }
      return;
    }
    final text =
        c.what == SpecVersionValueKind.content ||
        c.what == SpecVersionValueKind.formField ||
        c.what == SpecVersionValueKind.headline;
    out.add(
      SpecDiffChange(
        path: p,
        kind: kind,
        section: s,
        field: c.field,
        oldValue: c.oldValue,
        newValue: c.newValue,
        textDiff:
            text &&
                c.kind == SpecVersionChangeKind.changed &&
                c.oldValue != null &&
                c.newValue != null
            ? markChangeText(c.oldValue!, c.newValue!).text
            : null,
        changeIds: changeIds,
      ),
    );
  }

  // Items of one side only whose stored section id the other side holds
  // elsewhere: moved to another list.
  final added = <String, SpecVersionChange>{};
  final removed = <String, SpecVersionChange>{};
  final addedTwice = <String>{}, removedTwice = <String>{};
  for (final c in cmp.changes) {
    if (c.what != SpecVersionValueKind.item) continue;
    final id = c.kind == SpecVersionChangeKind.added
        ? b.itemSectionId(c.path)
        : a.itemSectionId(c.path);
    if (id == null) continue;
    final (map, twice) = c.kind == SpecVersionChangeKind.added
        ? (added, addedTwice)
        : (removed, removedTwice);
    if (map.containsKey(id)) twice.add(id);
    map[id] = c;
  }
  final crossMoved = {
    for (final id in added.keys)
      if (removed.containsKey(id) &&
          !addedTwice.contains(id) &&
          !removedTwice.contains(id))
        id,
  };

  for (final c in cmp.changes) {
    switch (c.what) {
      case SpecVersionValueKind.order:
        continue;
      case SpecVersionValueKind.item:
        final id = c.kind == SpecVersionChangeKind.added
            ? b.itemSectionId(c.path)
            : a.itemSectionId(c.path);
        if (id != null && crossMoved.contains(id)) {
          if (c.kind == SpecVersionChangeKind.removed) continue;
          final old = removed[id]!.path;
          out.add(
            SpecDiffChange(
              path: c.path,
              kind: SpecDiffChangeKind.moved,
              section: c.path,
              from: old,
              to: c.path,
              changeIds: ids(b, c.path),
            ),
          );
          _subtree(a, old, b, c.path, (vc, at, section) {
            value(vc, at: at, section: section);
          });
          continue;
        }
        out.add(
          SpecDiffChange(
            path: c.path,
            kind: SpecDiffChangeKind.values.byName(c.kind.name),
            section: c.section,
            changeIds: ids(
              c.kind == SpecVersionChangeKind.removed ? a : b,
              c.section,
            ),
          ),
        );
      case SpecVersionValueKind.itemId:
        out.add(
          SpecDiffChange(
            path: c.path,
            kind: SpecDiffChangeKind.changed,
            section: c.section,
            field: '@sectionId',
            oldValue: c.oldValue,
            newValue: c.newValue,
            changeIds: ids(b, c.section),
          ),
        );
      default:
        value(c);
    }
  }

  // Items standing at another path in the same list; an item moved only
  // because the item holding it moved is not listed again.
  final renamed = cmp.renamed;
  for (final MapEntry(key: o, value: n) in renamed.entries) {
    if (o == n) continue;
    String? parent;
    for (final k in renamed.keys) {
      if (k != o &&
          o.startsWith('$k/') &&
          (parent == null || k.length > parent.length)) {
        parent = k;
      }
    }
    if (parent != null &&
        '${renamed[parent]}${o.substring(parent.length)}' == n) {
      continue;
    }
    out.add(
      SpecDiffChange(
        path: n,
        kind: SpecDiffChangeKind.moved,
        section: n,
        from: o,
        to: n,
        changeIds: ids(b, n),
      ),
    );
  }

  // By path; on the same path in the order they were found.
  final indexed = [for (var i = 0; i < out.length; i++) (i, out[i])]
    ..sort((x, y) {
      final c = x.$2.path.compareTo(y.$2.path);
      return c != 0 ? c : x.$1.compareTo(y.$1);
    });
  return [for (final (_, c) in indexed) c];
}

/// The values under [oldItem] of [a] compared with those under [newItem] of
/// [b] by their place inside the item, each change given to [emit] at its
/// later path (the earlier one for a removal) with its section.
void _subtree(
  SpecDocument a,
  String oldItem,
  SpecDocument b,
  String newItem,
  void Function(SpecVersionChange c, String at, String section) emit,
) {
  Map<String, (SpecVersionValueKind, String, String?, String)> values(
    SpecDocument d,
    String item,
  ) {
    final m = <String, (SpecVersionValueKind, String, String?, String)>{};
    String rel(String p) => p.substring(item.length);
    for (final p in d.contentPaths) {
      if (!_under(p, item)) continue;
      final v = d.content(p);
      if (v == null || v.isEmpty) continue;
      m['c${rel(p)}'] = (SpecVersionValueKind.content, p, null, v);
    }
    for (final p in d.formPaths) {
      if (!_under(p, item)) continue;
      for (final f in d.formFieldNames(p)) {
        final v = d.formField(p, f);
        if (v == null || v.isEmpty) continue;
        m['f${rel(p)}\u0000$f'] = (SpecVersionValueKind.formField, p, f, v);
      }
    }
    for (final p in d.headlinePaths) {
      if (!_under(p, item)) continue;
      final v = d.headline(p);
      if (v == null || v.isEmpty) continue;
      m['h${rel(p)}'] = (SpecVersionValueKind.headline, p, '@headline', v);
    }
    for (final p in d.codeSpecPaths) {
      if (!_under(p, item)) continue;
      final v = d.codeSpec(p);
      if (v == null || v.isEmpty) continue;
      m['s${rel(p)}'] = (SpecVersionValueKind.codeSpec, p, '@codeSpec', v);
    }
    for (final p in d.unitsPaths) {
      if (!_under(p, item)) continue;
      final v = d.units(p);
      if (v == null || v.isEmpty) continue;
      m['u${rel(p)}'] = (SpecVersionValueKind.units, p, '@units', v);
    }
    return m;
  }

  final before = values(a, oldItem), after = values(b, newItem);
  final keys = <String>{...before.keys, ...after.keys}.toList()..sort();
  for (final k in keys) {
    final x = before[k], y = after[k];
    if (x != null && y != null && x.$4 == y.$4) continue;
    final kind = x == null
        ? SpecVersionChangeKind.added
        : y == null
        ? SpecVersionChangeKind.removed
        : SpecVersionChangeKind.changed;
    final at = (y ?? x)!.$2;
    final section = specChangeSectionOf(at);
    emit(
      SpecVersionChange(
        kind: kind,
        what: (y ?? x)!.$1,
        path: at,
        fromPath: x?.$2,
        field: (y ?? x)!.$3,
        section: section,
        oldValue: x?.$4,
        newValue: y?.$4,
      ),
      at,
      switch ((y ?? x)!.$1) {
        SpecVersionValueKind.headline ||
        SpecVersionValueKind.codeSpec ||
        SpecVersionValueKind.units => at,
        _ => section,
      },
    );
  }
}

// ---------------------------------------------------------------------------
// The report
// ---------------------------------------------------------------------------

/// [diff] as a Markdown report: a header with the two sides and the counts,
/// then per document and per section its changes, each with its old and new
/// value and its text diff.
String specDiffMarkdown(SpecDiff diff) {
  final counts = diff.counts;
  final b = StringBuffer()
    ..writeln('# Specification Diff')
    ..writeln()
    ..writeln('From: ${diff.from}')
    ..writeln('To: ${diff.to}')
    ..writeln(
      'Summary: ${counts['total']} change(s): ${counts['added']} added, '
      '${counts['removed']} removed, ${counts['moved']} moved, '
      '${counts['changed']} changed',
    );
  for (final d in diff.documents) {
    b
      ..writeln()
      ..writeln('## ${d.document} (${d.root})')
      ..writeln();
    if (d.changes.isEmpty) {
      b.writeln('No change.');
      continue;
    }
    final sections = <String, List<SpecDiffChange>>{};
    for (final c in d.changes) {
      (sections[c.section] ??= []).add(c);
    }
    var first = true;
    for (final MapEntry(key: section, value: changes) in sections.entries) {
      if (!first) b.writeln();
      first = false;
      b.writeln('### `$section`');
      final ids = changes.first.changeIds;
      if (ids != null) {
        b
          ..writeln()
          ..writeln('Change ids: ${ids.join(', ')}');
      }
      for (final c in changes) {
        b
          ..writeln()
          ..writeln('- ${_describe(c)}');
        if (c.oldValue != null) b.writeln(_value('Old', c.oldValue));
        if (c.newValue != null) b.writeln(_value('New', c.newValue));
        if (c.textDiff != null) b.writeln(_value('Diff', c.textDiff));
      }
    }
  }
  return b.toString();
}

String _describe(SpecDiffChange c) {
  final where = c.field == null ? '`${c.path}`' : '`${c.path}` `${c.field}`';
  return switch (c.kind) {
    SpecDiffChangeKind.moved => '**moved** `${c.from}` → `${c.to}`',
    _ => '**${c.kind.name}** $where',
  };
}

/// A value under a change: one line inline, several lines fenced.
String _value(String label, Object? value) {
  final text = value is String ? value : writeEmbeddedYaml(value).trimRight();
  if (!text.contains('\n')) return '  - $label: $text';
  var longest = 0;
  for (final line in text.split('\n')) {
    final m = RegExp(r'^`+').firstMatch(line.trimLeft());
    if (m != null && m[0]!.length > longest) longest = m[0]!.length;
  }
  final fence = '`' * (longest + 1 < 3 ? 3 : longest + 1);
  final body = [for (final l in text.split('\n')) l.isEmpty ? '' : '    $l'];
  return '  - $label:\n\n    ${fence}text\n${body.join('\n')}\n    $fence';
}
