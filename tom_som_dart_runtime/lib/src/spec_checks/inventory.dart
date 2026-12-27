/// The inventory a consistency round works from (`tomspecs :spec-inventory`,
/// `process_checks.md`): per element kind, every entry of the document set,
/// where it is defined, and how often each top-level section and each
/// document names it outside the entry itself — a checklist, not a check; an
/// entry nothing names is marked as a lead.
///
/// An entry is named by its section id or by its name (the kind's name field,
/// else its headline without a leading number): a name of one token
/// (`listUsers`, `tenant-top-admin`, `UserAccount`) as a whole token, a name
/// of several words as a phrase, ignoring case. Texts are every form field
/// value and content, read with every inline mark accepted.
library;

import '../spec_document.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart' show applyInlineMarksText;
import 'check_items.dart';

/// One element kind of the inventory.
class InventoryKind {
  /// The kind [title] over the classes [classes], each with its name field
  /// (`<form>.<field>`; null: the headline).
  const InventoryKind(this.key, this.title, this.classes);

  /// Its key, e.g. `entities`.
  final String key;

  /// Its title in the inventory.
  final String title;

  /// Class section id → its name field `<form>.<field>`, or null for the
  /// headline.
  final Map<String, String?> classes;
}

/// The element kinds, in inventory order.
const inventoryKinds = [
  InventoryKind('entities', 'Entities', {'DAENT': 'DAENT-IDEN.entityName'}),
  InventoryKind('roles', 'Roles and rights', {
    'AZRO': 'content.roleName',
    'AZGR': null,
    'ENT': 'content.entitlementName',
  }),
  InventoryKind('actors', 'Actors', {'ACEN': null, 'EAE': null}),
  InventoryKind('screens', 'Screens', {'SCREN': null}),
  InventoryKind('screenActions', 'Screen actions', {
    'SCRAC': 'content.actionId',
  }),
  InventoryKind('operations', 'Operations', {'SVOPE': 'content.operationName'}),
  InventoryKind('interfaces', 'Interfaces and external systems', {
    'EIE': null,
    'DIE': null,
    'EXSYCO': null,
  }),
  InventoryKind('services', 'Services', {'EXSDE': null}),
  InventoryKind('functions', 'Functions', {'FUNCT': null}),
  InventoryKind('processes', 'Processes', {'BPREN': null}),
];

/// One entry of the inventory.
class InventoryEntry {
  /// The entry [id] named [name], defined at [path] of [document].
  InventoryEntry({
    required this.document,
    required this.path,
    required this.id,
    required this.name,
    required this.sectionId,
  });

  /// The document defining it.
  final String document;

  /// Its document path.
  final String path;

  /// Its effective section id.
  final String id;

  /// Its name; `''` when none.
  final String name;

  /// Its class's section id.
  final String sectionId;

  /// How often each top-level section names it outside the entry, keyed
  /// `<document root> <section>` (`SBP INDM`); sections that name it only.
  final Map<String, int> bySection = {};

  /// How often each document of the set names it outside the entry, every
  /// document listed (zero included), keyed by its root section id.
  final Map<String, int> byDocument = {};

  /// The number of places naming it outside the entry.
  int get total => byDocument.values.fold(0, (a, b) => a + b);

  /// Whether nothing names it: a lead.
  bool get isLead => total == 0;

  /// The entry as JSON.
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    'id': id,
    if (name.isNotEmpty) 'name': name,
    'bySection': bySection,
    'byDocument': byDocument,
    'lead': isLead,
  };
}

/// The inventory of a document set.
class Inventory {
  /// The inventory of [entries] per kind key, over [documents] (name → root
  /// section id).
  const Inventory(this.entries, this.documents);

  /// Kind key → its entries, in document order.
  final Map<String, List<InventoryEntry>> entries;

  /// Document name → its root section id, in set order.
  final Map<String, String> documents;

  /// The leads, every kind.
  int get leads =>
      entries.values.expand((l) => l).where((e) => e.isLead).length;

  /// The inventory as Markdown: per kind a table of its entries.
  String toMarkdown({String title = 'Inventory'}) {
    final b = StringBuffer()
      ..writeln('# $title')
      ..writeln()
      ..writeln(
        'Every entry of the document set per element kind, where it is '
        'defined, and how often each top-level section and each document '
        'names it outside the entry itself — by its section id or its name. '
        'An entry nothing names is marked **lead**. Written by `tomspecs '
        ':spec-inventory`; write it again after a change that adds entries.',
      )
      ..writeln()
      ..writeln('| Document | Root |')
      ..writeln('| --- | --- |');
    documents.forEach((d, r) => b.writeln('| `$d` | `$r` |'));
    b
      ..writeln()
      ..writeln('| Kind | Entries | Leads |')
      ..writeln('| --- | --- | --- |');
    for (final k in inventoryKinds) {
      final list = entries[k.key] ?? const <InventoryEntry>[];
      b.writeln(
        '| ${k.title} | ${list.length} | '
        '${list.where((e) => e.isLead).length} |',
      );
    }
    for (final k in inventoryKinds) {
      final list = entries[k.key] ?? const <InventoryEntry>[];
      b
        ..writeln()
        ..writeln('## ${k.title}')
        ..writeln()
        ..writeln(
          'Classes ${[for (final c in k.classes.keys) '`$c`'].join(', ')}; '
          '${list.length} entries.',
        );
      if (list.isEmpty) continue;
      b
        ..writeln()
        ..writeln(
          '| Id | Name | Defined in | Named by section | Named by document '
          '| Lead |',
        )
        ..writeln('| --- | --- | --- | --- | --- | --- |');
      for (final e in list) {
        final sections =
            (e.bySection.entries.toList()
                  ..sort((x, y) => y.value.compareTo(x.value)))
                .map((s) => '${s.key} ${s.value}')
                .join(', ');
        final docs = [
          for (final d in e.byDocument.entries)
            d.value == 0 ? '${d.key} **0**' : '${d.key} ${d.value}',
        ].join(', ');
        b.writeln(
          '| `${e.id}` | ${_cell(e.name)} | `${e.document}` '
          '`${e.path}` | $sections | $docs | ${e.isLead ? '**lead**' : ''} |',
        );
      }
    }
    return b.toString();
  }

  static String _cell(String s) =>
      s.replaceAll('|', r'\|').replaceAll('\n', ' ');
}

class _Value {
  _Value(this.doc, this.path, this.section, this.text)
    : lower = text.toLowerCase();
  final String doc;
  final String path;
  final String section;
  final String text;
  final String lower;

  bool inside(String doc, String itemPath) =>
      this.doc == doc && (path == itemPath || path.startsWith('$itemPath/'));
}

final _token = RegExp(r'[A-Za-z0-9_]+(?:[-.][A-Za-z0-9_]+)*');

/// A whole word of lowered text, as a phrase's lookarounds bound it.
final _word = RegExp('[a-z0-9]+');

/// Builds the inventory of [documents] (name → document, in set order).
Inventory buildInventory(SpecModel model, Map<String, SpecDocument> documents) {
  final refl = SpecReflection(model);
  final roots = <String, String>{};
  final entries = <String, List<InventoryEntry>>{};
  final values = <_Value>[];

  for (final name in documents.keys) {
    final doc = documents[name]!;
    final paths = [...doc.contentPaths, ...doc.formPaths];
    final root = paths.isEmpty ? name : paths.first.split('/').first;
    // Two documents of one root (fragments) are told apart by name.
    roots[name] = roots.containsValue(root) ? name : root;
    final sectionIds = <String, String>{};
    String section(String path) {
      final parts = path.split('/');
      if (parts.length < 2) return parts.first;
      final top = '${parts[0]}/${parts[1]}';
      return sectionIds.putIfAbsent(
        top,
        () => refl.resolve(top)?.targetClass?.sectionId ?? parts[1],
      );
    }

    String accepted(String? v) =>
        v == null ? '' : applyInlineMarksText(v, accept: true).trim();
    for (final p in doc.contentPaths) {
      final t = accepted(doc.content(p));
      if (t.isNotEmpty) values.add(_Value(name, p, section(p), t));
    }
    for (final p in doc.formPaths) {
      for (final f in doc.formFieldNames(p)) {
        final t = accepted(doc.formField(p, f));
        if (t.isNotEmpty) values.add(_Value(name, p, section(p), t));
      }
    }

    final items = checkItems(refl, doc);
    for (final k in inventoryKinds) {
      final list = entries.putIfAbsent(k.key, () => []);
      k.classes.forEach((sid, nameField) {
        for (final it in items[sid] ?? const <CheckItem>[]) {
          var n = '';
          if (nameField != null) {
            final dot = nameField.indexOf('.');
            n = accepted(
              doc.formField(
                '${it.path}/${nameField.substring(0, dot)}',
                nameField.substring(dot + 1),
              ),
            );
          }
          if (n.isEmpty) {
            n = it.headline.replaceFirst(
              RegExp(r'^[A-Z]+-\d+\s*[—:.-]?\s*'),
              '',
            );
          }
          list.add(
            InventoryEntry(
              document: name,
              path: it.path,
              id: it.id,
              name: n,
              sectionId: sid,
            ),
          );
        }
      });
    }
  }

  // The tokens and phrases the entries are named by.
  final all = entries.values.expand((l) => l).toList();
  final wanted = <String>{};
  final phrases = <String>{};
  for (final e in all) {
    wanted.add(e.id);
    if (e.name.isEmpty || e.name == e.id) continue;
    if (RegExp(r'\s').hasMatch(e.name)) {
      phrases.add(e.name.toLowerCase());
    } else {
      wanted.add(e.name);
    }
  }
  // Token → (value index, occurrences).
  final tokenHits = <String, List<(int, int)>>{};
  for (var i = 0; i < values.length; i++) {
    final counts = <String, int>{};
    for (final m in _token.allMatches(values[i].text)) {
      final t = m.group(0)!;
      if (wanted.contains(t)) counts[t] = (counts[t] ?? 0) + 1;
    }
    counts.forEach((t, n) => tokenHits.putIfAbsent(t, () => []).add((i, n)));
  }
  // Word → the values whose lowered text holds it as a whole `[a-z0-9]` run,
  // in value order. A phrase matches only where each of its own runs is such
  // a word (its lookarounds and inner separators bound them), so the values
  // of its rarest run are every value it can match.
  final wordValues = <String, List<int>>{};
  if (phrases.isNotEmpty) {
    for (var i = 0; i < values.length; i++) {
      for (final w in {
        for (final m in _word.allMatches(values[i].lower)) m.group(0)!,
      }) {
        (wordValues[w] ??= []).add(i);
      }
    }
  }
  final phraseHits = <String, List<(int, int)>>{};
  for (final ph in phrases) {
    final re = RegExp('(?<![a-z0-9])${RegExp.escape(ph)}(?![a-z0-9])');
    final hits = <(int, int)>[];
    List<int>? rarest;
    for (final m in _word.allMatches(ph)) {
      final at = wordValues[m.group(0)!] ?? const <int>[];
      if (rarest == null || at.length < rarest.length) rarest = at;
    }
    // A phrase without a word of its own is looked for everywhere.
    final candidates = rarest ?? [for (var i = 0; i < values.length; i++) i];
    for (final i in candidates) {
      if (!values[i].lower.contains(ph)) continue;
      final n = re.allMatches(values[i].lower).length;
      if (n > 0) hits.add((i, n));
    }
    phraseHits[ph] = hits;
  }

  for (final e in all) {
    for (final r in roots.values) {
      e.byDocument[r] = 0;
    }
    final hits = <int, int>{};
    void take(List<(int, int)>? list) {
      for (final (i, n) in list ?? const <(int, int)>[]) {
        if (values[i].inside(e.document, e.path)) continue;
        // A place naming it by id and by name counts once per value.
        hits[i] = (hits[i] ?? 0) > n ? hits[i]! : n;
      }
    }

    take(tokenHits[e.id]);
    if (e.name.isNotEmpty && e.name != e.id) {
      take(
        RegExp(r'\s').hasMatch(e.name)
            ? phraseHits[e.name.toLowerCase()]
            : tokenHits[e.name],
      );
    }
    hits.forEach((i, n) {
      final v = values[i];
      final root = roots[v.doc]!;
      e.byDocument[root] = e.byDocument[root]! + n;
      final key = '$root ${v.section}';
      e.bySection[key] = (e.bySection[key] ?? 0) + n;
    });
  }
  return Inventory(entries, roots);
}
