/// Release views and traces: what a release's documents say for that
/// release, its notes, and the trace from a change item to its sections
/// (the heading change ids, `tom_specs_release_cycles.md` §RCY-MRK-HDG),
/// CodeSpecs areas, code and tests.
///
/// * [releaseViewFeatures] and [releaseView]: the documents filtered by the
///   features (`FPE`) the release delivers — the items of other features
///   marked as later (or deferred) or left out.
/// * [releaseNotes]: the change set, what was delivered, and the summary of
///   the base-to-release diff ([SpecDiff]).
/// * [specTrace]: from a change item (or a section) to the sections whose
///   heading change ids name it, the areas and IR documents they route to,
///   the code citing them and the tests mapped to them, with the trace strip
///   (`specified`, `codeSpecs`, `test`, `implemented`, `verified`).
///
/// All are pure: reading the folders, routing the sections, and writing the
/// files are the caller's (`tomspecs :spec-release-view`,
/// `:spec-release-notes`, `:spec-trace`).
library;

import '../spec_document.dart';
import 'spec_change_items.dart';
import 'spec_diff.dart';
import 'spec_impact_set.dart';
import 'spec_major_baseline.dart' show specItemIdOf, testMappingsOfBacklinks;
import 'spec_release.dart';

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

/// Whether [path] is [at] or below it; below a list are its items
/// (`<list>-<n>`) and what they hold.
bool _atOrBelow(String path, String at) {
  if (path == at || path.startsWith('$at/')) return true;
  if (!path.startsWith('$at-')) return false;
  return RegExp(r'^[0-9]+(/|$)').hasMatch(path.substring(at.length + 1));
}

/// The change item statuses whose features a release does not deliver.
const List<String> kReleaseViewExcludedStatuses = ['dropped', 'moved'];

List<String> _split(String? v) => [
  for (final s in (v ?? '').split(','))
    if (s.trim().isNotEmpty) s.trim(),
];

/// Every list item of [doc] with its id, in path order.
List<(String, String)> _items(SpecDocument doc) {
  final out = <(String, String)>[];
  for (final list in doc.listPaths.toList()..sort(_byOrder)) {
    for (final item in doc.listItems(list)) {
      out.add((item, specItemIdOf(doc, item)));
    }
  }
  out.sort((a, b) => _byOrder(a.$1, b.$1));
  return out;
}

/// Paths compared segment by segment, a list item's number numerically.
int _byOrder(String a, String b) {
  final x = a.split('/'), y = b.split('/');
  for (var i = 0; i < x.length && i < y.length; i++) {
    if (x[i] == y[i]) continue;
    final mx = RegExp(r'^(.*)-(\d+)$').firstMatch(x[i]);
    final my = RegExp(r'^(.*)-(\d+)$').firstMatch(y[i]);
    if (mx != null && my != null && mx.group(1) == my.group(1)) {
      return int.parse(mx.group(2)!).compareTo(int.parse(my.group(2)!));
    }
    return x[i].compareTo(y[i]);
  }
  return x.length.compareTo(y.length);
}

// ---------------------------------------------------------------------------
// The release view
// ---------------------------------------------------------------------------

/// What the view does with an item of a feature the release does not deliver.
enum SpecReleaseViewLater {
  /// Shown, its headline marked `(later)` or `(deferred)`.
  marked,

  /// Left out.
  omitted,
}

/// How an item stands in the release view.
enum SpecReleaseViewState {
  /// It belongs to a feature the release delivers.
  release,

  /// It belongs only to features of later stages.
  later,

  /// It belongs only to features whose prioritization status is `Deferred`.
  deferred,
}

/// One item the view judged: an item that belongs to features.
class SpecReleaseViewItem {
  /// The document's name, the item's path and id.
  final String document, path, id;

  /// The features it belongs to.
  final List<String> features;

  /// How it stands.
  final SpecReleaseViewState state;

  /// Creates an item.
  const SpecReleaseViewItem({
    required this.document,
    required this.path,
    required this.id,
    required this.features,
    required this.state,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    'id': id,
    'features': features,
    'state': state.name,
  };
}

/// What [releaseView] answers.
class SpecReleaseView {
  /// The features the release delivers, sorted.
  final List<String> features;

  /// The features deferred, sorted.
  final List<String> deferred;

  /// What is done with the others.
  final SpecReleaseViewLater later;

  /// The path the view is restricted to, when one.
  final String? path;

  /// Every item judged, by document then path.
  final List<SpecReleaseViewItem> items;

  /// The filtered documents, by name.
  final Map<String, SpecDocument> documents;

  /// Creates a view.
  const SpecReleaseView({
    required this.features,
    required this.deferred,
    required this.later,
    required this.path,
    required this.items,
    required this.documents,
  });

  /// The canonical JSON form (the documents' values are not part of it).
  Map<String, Object?> toJson() => {
    'features': features,
    'deferred': deferred,
    'later': later.name,
    'path': path,
    'items': [for (final i in items) i.toJson()],
  };
}

/// The features [release] delivers: those its change items link (an item
/// `dropped` or `moved` delivers none), and for an initial development also
/// the features the stages it targets include (a stage's `includedFeatures`
/// in the release's Blueprint copy, the stages named by its items).
List<String> releaseViewFeatures(SpecRelease release) {
  final out = <String>{};
  final stages = <String>{};
  for (final i in release.changeItems) {
    if (kReleaseViewExcludedStatuses.contains(i.status)) continue;
    out.addAll(i.features);
    stages.addAll(i.stages);
  }
  final blueprint = release.blueprint;
  if (release.release.kind == 'initial' && blueprint != null) {
    for (final (item, id) in _items(blueprint)) {
      if (!stages.contains(id)) continue;
      for (final form in blueprint.formPaths) {
        if (!_atOrBelow(form, item)) continue;
        out.addAll(_split(blueprint.formField(form, 'includedFeatures')));
      }
    }
  }
  return out.toList()..sort();
}

/// The features an item belongs to: its own id when it is an entry of the
/// feature register (`FPE-…-LST`), else the features its form names in
/// `featureId`.
List<String> _featuresOf(SpecDocument doc, String item, String id) {
  final list = item.split('/').last;
  if (list.startsWith('FPE-')) return [id];
  return _split(doc.formField('$item/content', 'featureId'));
}

/// The deferred features of [documents]: entries of the feature register
/// holding `prioritizationStatus: Deferred` at or below their path.
Set<String> _deferredFeatures(Map<String, SpecDocument> documents) {
  final out = <String>{};
  for (final doc in documents.values) {
    for (final (item, id) in _items(doc)) {
      if (!item.split('/').last.startsWith('FPE-')) continue;
      for (final form in doc.formPaths) {
        if (_atOrBelow(form, item) &&
            (doc.formField(form, 'prioritizationStatus') ?? '').trim() ==
                'Deferred') {
          out.add(id);
        }
      }
    }
  }
  return out;
}

/// [doc] cut to the values at or below [path] (and the lists on the way,
/// holding only the item on it).
SpecDocument _restrict(SpecDocument doc, String path) {
  final json = doc.toJson();
  bool keep(String k) => _atOrBelow(k, path);
  Map<String, Object?> filter(Object? m) => {
    for (final e in ((m as Map?) ?? const {}).entries)
      if (keep('${e.key}')) '${e.key}': e.value,
  };
  final out = <String, Object?>{};
  for (final e in json.entries) {
    if (e.key == 'lists') {
      final lists = <String, Object?>{};
      for (final l in ((e.value as Map?) ?? const {}).entries) {
        final key = '${l.key}';
        final spec = l.value as Map;
        if (keep(key)) {
          lists[key] = spec;
        } else if (path.startsWith('$key-')) {
          final items = [
            for (final i in (spec['items'] as List))
              if (_atOrBelow(path, '$i')) i,
          ];
          if (items.isEmpty) continue;
          lists[key] = {
            ...spec.cast<String, Object?>(),
            'items': items,
            if (spec['ids'] is Map)
              'ids': {
                for (final x in (spec['ids'] as Map).entries)
                  if (items.contains(x.key)) x.key: x.value,
              },
          };
        }
      }
      out['lists'] = lists;
    } else if (e.value is Map) {
      out[e.key] = filter(e.value);
    } else {
      out[e.key] = e.value;
    }
  }
  return SpecDocument()..loadJson(out);
}

/// The view of [documents] (by name) for a release delivering [features]:
/// every item that belongs to features (an entry of the feature register,
/// or an item naming one in `featureId`) is judged — `release` when one of
/// its features is delivered, else `deferred` when all of them are deferred
/// (`prioritizationStatus: Deferred`), else `later`. With
/// [SpecReleaseViewLater.marked] a later or deferred item keeps its place
/// and its headline gets ` (later)` / ` (deferred)`; with `omitted` it is
/// removed. [path] restricts the view to that subtree (a document whose
/// values hold none of it is left out). The documents given are not changed.
SpecReleaseView releaseView(
  Map<String, SpecDocument> documents, {
  required List<String> features,
  SpecReleaseViewLater later = SpecReleaseViewLater.marked,
  String? path,
}) {
  final delivered = features.toSet();
  final deferred = _deferredFeatures(documents);
  final items = <SpecReleaseViewItem>[];
  final out = <String, SpecDocument>{};
  for (final name in documents.keys.toList()..sort()) {
    var doc = SpecDocument()..loadJson(documents[name]!.toJson());
    if (path != null) {
      if (!doc.hasValuesUnder(path)) continue;
      doc = _restrict(doc, path);
    }
    final judged = <(String, SpecReleaseViewState)>[];
    for (final (item, id) in _items(doc)) {
      final fs = _featuresOf(doc, item, id);
      if (fs.isEmpty) continue;
      final state = fs.any(delivered.contains)
          ? SpecReleaseViewState.release
          : fs.every(deferred.contains)
          ? SpecReleaseViewState.deferred
          : SpecReleaseViewState.later;
      items.add(
        SpecReleaseViewItem(
          document: name,
          path: item,
          id: id,
          features: fs,
          state: state,
        ),
      );
      judged.add((item, state));
    }
    // Deepest first, so a removed outer item does not take an inner one's
    // path with it before it is judged.
    for (final (item, state) in judged.reversed) {
      if (state == SpecReleaseViewState.release) continue;
      if (later == SpecReleaseViewLater.omitted) {
        if (doc.listItems(_listOf(item)).contains(item)) {
          doc.removeListItem(item);
        }
      } else {
        final h = doc.headline(item);
        doc.setHeadline(
          item,
          '${h == null || h.isEmpty ? specItemIdOf(doc, item) : h} '
          '(${state.name})',
        );
      }
    }
    out[name] = doc;
  }
  return SpecReleaseView(
    features: delivered.toList()..sort(),
    deferred: deferred.toList()..sort(),
    later: later,
    path: path,
    items: items,
    documents: out,
  );
}

String _listOf(String item) => item.replaceFirst(RegExp(r'-\d+$'), '');

// ---------------------------------------------------------------------------
// The release notes
// ---------------------------------------------------------------------------

/// One change item of the notes.
class SpecReleaseNoteItem {
  /// Its id.
  final String id;

  /// Its title, category and status, as written.
  final String? title, category, status;

  /// Whether the delivery record says it was delivered: `true`, `false`, or
  /// `null` when the release is not released or the record names it not.
  final bool? delivered;

  /// Creates an item.
  const SpecReleaseNoteItem({
    required this.id,
    this.title,
    this.category,
    this.status,
    this.delivered,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'category': category,
    'status': status,
    'delivered': delivered,
  };
}

/// One document of the diff summary.
class SpecReleaseNoteDocument {
  /// The document and its root.
  final String document, root;

  /// The changes counted by kind (`added`, `removed`, `moved`, `changed`).
  final Map<String, int> counts;

  /// The sections changed, in the diff's order, each once.
  final List<String> sections;

  /// Creates a document's summary.
  const SpecReleaseNoteDocument({
    required this.document,
    required this.root,
    required this.counts,
    required this.sections,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'document': document,
    'root': root,
    'counts': counts,
    'sections': sections,
  };
}

/// What [releaseNotes] answers.
class SpecReleaseNotes {
  /// The release: product, version, kind, status, base.
  final String? product, version, kind, status, base;

  /// The change set.
  final List<SpecReleaseNoteItem> items;

  /// Whether the release is released, so the delivery record counts.
  final bool released;

  /// The diff summary per document; null for an initial development.
  final List<SpecReleaseNoteDocument>? diff;

  /// Creates notes.
  const SpecReleaseNotes({
    required this.product,
    required this.version,
    required this.kind,
    required this.status,
    required this.base,
    required this.items,
    required this.released,
    required this.diff,
  });

  /// The items delivered, and those not delivered (released only).
  List<SpecReleaseNoteItem> get delivered => [
    for (final i in items)
      if (i.delivered == true) i,
  ];

  /// The items not delivered (released only).
  List<SpecReleaseNoteItem> get notDelivered => [
    for (final i in items)
      if (released && i.delivered != true) i,
  ];

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'product': product,
    'version': version,
    'kind': kind,
    'status': status,
    'base': base,
    'released': released,
    'items': [for (final i in items) i.toJson()],
    'delivered': [for (final i in delivered) i.id],
    'notDelivered': [for (final i in notDelivered) i.id],
    'diff': diff == null ? null : [for (final d in diff!) d.toJson()],
  };
}

/// The notes of [release]: its change set (title, category, status); once
/// it is released, what its delivery record says was delivered and what not;
/// and, given [diff] (the base-to-release [SpecDiff]), per document the
/// changes counted by kind and the sections changed. An initial development
/// has no base: [diff] is null and the notes list the change set only.
SpecReleaseNotes releaseNotes(SpecRelease release, {SpecDiff? diff}) {
  final part = release.release;
  final released = part.status == 'released';
  final record = {
    for (final d in release.deliveryRecord.items)
      if (d.changeItem != null) d.changeItem!: d.delivered,
  };
  return SpecReleaseNotes(
    product: part.product,
    version: part.version,
    kind: part.kind,
    status: part.status,
    base: part.base,
    released: released,
    items: [
      for (final i in release.changeItems)
        SpecReleaseNoteItem(
          id: i.id,
          title: i.title,
          category: i.category,
          status: i.status,
          delivered: released ? (record[i.id] ?? false) : null,
        ),
    ],
    diff: diff == null || part.kind == 'initial'
        ? null
        : [
            for (final d in diff.documents)
              SpecReleaseNoteDocument(
                document: d.document,
                root: d.root,
                counts: {
                  for (final k in SpecDiffChangeKind.values)
                    k.name: d.changes.where((c) => c.kind == k).length,
                },
                sections: [
                  for (final s in {for (final c in d.changes) c.section}) s,
                ],
              ),
          ],
  );
}

// ---------------------------------------------------------------------------
// The trace
// ---------------------------------------------------------------------------

/// A state of the trace strip.
enum SpecTraceState {
  /// The column holds.
  yes,

  /// It does not.
  no,

  /// The release is not at the phase that produces it (before Phase 4 no
  /// extracts, before Phase 5 no tests, before Phase 6 no code).
  notApplicable,

  /// The input it is read from was not given.
  notAvailable,
}

/// One section's routing to a CodeSpecs area: its path, the area code and
/// the area's IR document.
class SpecTraceRoute {
  /// The path of the routed node, the area code, the IR document.
  final String path, area, irDocument;

  /// Creates a route.
  const SpecTraceRoute(this.path, this.area, this.irDocument);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'area': area,
    'irDocument': irDocument,
  };
}

/// One extract entry as the trace reads it: its area, path and section id.
class SpecTraceExtractEntry {
  /// The area code, the entry's path and its section id.
  final String area, path, sectionId;

  /// Creates an entry.
  const SpecTraceExtractEntry(this.area, this.path, this.sectionId);
}

/// One test of the release's last recorded run and its result.
class SpecTraceRun {
  /// The test and its result (`pass` or `fail`).
  final String test, result;

  /// Creates a run's result.
  const SpecTraceRun(this.test, this.result);
}

/// One section the trace reached.
class SpecTraceSection {
  /// The document, the section's path and section id.
  final String document, path, sectionId;

  /// Its headline, when stored.
  final String? headline;

  /// The change items its heading names.
  final List<String> changeItems;

  /// Creates a section.
  const SpecTraceSection({
    required this.document,
    required this.path,
    required this.sectionId,
    this.headline,
    required this.changeItems,
  });

  /// The canonical JSON form; `history` is the input of
  /// `:spec-section-history` (`--section`, `--document`).
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    'sectionId': sectionId,
    'headline': headline,
    'changeItems': changeItems,
    'history': {'section': path, 'document': document},
  };
}

/// What [specTrace] answers.
class SpecTrace {
  /// The change item traced, or the section.
  final String? item, section;

  /// The sections reached.
  final List<SpecTraceSection> sections;

  /// The items the sections name (from a section: its items).
  final List<String> items;

  /// The areas and IR documents (null: routing not given).
  final List<SpecTraceRoute>? areas;

  /// The extract entries' areas reached (null: extracts not given).
  final List<String>? extractAreas;

  /// The code citing the sections (null: back-links not given).
  final List<String>? code;

  /// The tests mapped to the sections (null: test map not given).
  final List<String>? tests;

  /// The trace strip.
  final Map<String, SpecTraceState> strip;

  /// Creates a trace.
  const SpecTrace({
    required this.item,
    required this.section,
    required this.sections,
    required this.items,
    required this.areas,
    required this.extractAreas,
    required this.code,
    required this.tests,
    required this.strip,
  });

  /// The canonical JSON form; a column whose input was not given is
  /// `notAvailable`.
  Map<String, Object?> toJson() => {
    'item': item,
    'section': section,
    'sections': [for (final s in sections) s.toJson()],
    'items': items,
    'areas': areas == null
        ? 'notAvailable'
        : [for (final a in areas!) a.toJson()],
    'extractAreas': extractAreas ?? 'notAvailable',
    'code': code ?? 'notAvailable',
    'tests': tests ?? 'notAvailable',
    'strip': {for (final e in strip.entries) e.key: e.value.name},
  };
}

/// The columns of the trace strip, in order.
const List<String> kTraceStripColumns = [
  'specified',
  'codeSpecs',
  'test',
  'implemented',
  'verified',
];

/// The trace of [item] (a change item, `CHI-ITEM-<n>` or a taken-in item's
/// qualified `<version>:CHI-ITEM-<n>`) or of [section] (a document path)
/// over [documents] (by name): the sections whose heading change ids name
/// the item (from a section: the section itself, its items being the change
/// ids of its heading and of the headings below it), and over them
///
/// * the areas [routes] routes them to (a route at or below a section),
/// * the areas of the [extracts] at or below them,
/// * the declarations of [backlinks] (`codespecs-backlinks`) citing them —
///   a token naming a section id at or below one, or an extract entry's,
/// * the [tests] mapped to them (by path or section id, as the impact set
///   reads the test map),
///
/// and the trace strip: `specified` (a section names it), `codeSpecs` (an
/// extract entry), `test` (a mapped test), `implemented` (code cites it),
/// `verified` (every mapped test passed in [runs], the release's last
/// recorded run; for a category F item of [changeItems] (the release's
/// change set), red-green evidence — a
/// `base` run failed and a `release` run passed). A column whose input is
/// null is `notAvailable`; [phase] (the release's phase) makes the columns
/// of later phases `notApplicable`: before 4 `codeSpecs`, before 5 `test`,
/// before 6 `implemented` and `verified`.
SpecTrace specTrace(
  Map<String, SpecDocument> documents, {
  String? item,
  String? section,
  List<SpecChangeItem> changeItems = const [],
  List<SpecTraceRoute>? routes,
  List<SpecTraceExtractEntry>? extracts,
  Map<String, Object?>? backlinks,
  List<SpecImpactTestMapping>? tests,
  List<SpecTraceRun>? runs,
  int? phase,
}) {
  if ((item == null) == (section == null)) {
    throw ArgumentError('give either item or section');
  }
  final sections = <SpecTraceSection>[];
  final items = <String>{};
  for (final name in documents.keys.toList()..sort()) {
    final doc = documents[name]!;
    final paths = doc.changesPaths.toList()..sort(_byOrder);
    if (item != null) {
      for (final p in paths) {
        final ids = doc.changes(p) ?? const [];
        if (!ids.contains(item)) continue;
        sections.add(_section(doc, name, p, ids));
        items.add(item);
      }
    } else if (doc.hasValuesUnder(section!) ||
        paths.any((p) => _atOrBelow(p, section))) {
      final own = doc.changes(section) ?? const [];
      sections.add(_section(doc, name, section, own));
      for (final p in paths) {
        if (_atOrBelow(p, section)) items.addAll(doc.changes(p) ?? const []);
      }
    }
  }
  final at = [for (final s in sections) s.path];
  bool reached(String p) => at.any((a) => _atOrBelow(p, a));

  // The ids at or below the sections: their own, their items', extracts'.
  final ids = <String>{for (final s in sections) s.sectionId};
  for (final s in sections) {
    for (final (path, id) in _items(documents[s.document]!)) {
      if (_atOrBelow(path, s.path)) ids.add(id);
    }
  }
  final entries = extracts == null
      ? null
      : [
          for (final e in extracts)
            if (reached(e.path)) e,
        ];
  if (entries != null) {
    for (final e in entries) {
      ids.add(e.sectionId);
    }
  }

  final areas = routes == null
      ? null
      : _unique([
          for (final r in routes)
            if (reached(r.path)) r,
        ]);
  final extractAreas = entries == null
      ? null
      : ({for (final e in entries) e.area}.toList()..sort());
  final code = backlinks == null
      ? null
      : [
          for (final m in testMappingsOfBacklinks(backlinks))
            if (m.sections.any(ids.contains)) m.test,
        ];
  final mapped = tests == null
      ? null
      : [
          for (final t in tests)
            if (t.sections.any((s) => ids.contains(s) || reached(s))) t.test,
        ];

  SpecTraceState yesNo(bool b) => b ? SpecTraceState.yes : SpecTraceState.no;
  SpecTraceState gated(int from, Object? input, bool Function() holds) {
    if (phase != null && phase < from) return SpecTraceState.notApplicable;
    if (input == null) return SpecTraceState.notAvailable;
    return yesNo(holds());
  }

  final own = item == null ? null : SpecChangeItemRef.parse(item);
  final changeItem = own == null || own.qualified
      ? null
      : changeItems.where((i) => i.id == own.id).firstOrNull;
  final defect = changeItem?.category == 'fDefect';
  final redGreen =
      defect &&
      (changeItem!.defect?.evidence ?? const []).any(
        (e) => e.side == 'base' && e.result == 'fail',
      ) &&
      (changeItem.defect?.evidence ?? const []).any(
        (e) => e.side == 'release' && e.result == 'pass',
      );
  SpecTraceState verified() {
    if (phase != null && phase < 6) return SpecTraceState.notApplicable;
    if (redGreen) return SpecTraceState.yes;
    if (runs == null || mapped == null) {
      return defect ? SpecTraceState.no : SpecTraceState.notAvailable;
    }
    if (mapped.isEmpty) return SpecTraceState.no;
    final result = {for (final r in runs) r.test: r.result};
    return yesNo(mapped.every((t) => result[t] == 'pass'));
  }

  return SpecTrace(
    item: item,
    section: section,
    sections: sections,
    items: items.toList()..sort(),
    areas: areas,
    extractAreas: extractAreas,
    code: code,
    tests: mapped,
    strip: {
      'specified': yesNo(sections.isNotEmpty),
      'codeSpecs': gated(4, entries, () => entries!.isNotEmpty),
      'test': gated(5, mapped, () => mapped!.isNotEmpty),
      'implemented': gated(6, code, () => code!.isNotEmpty),
      'verified': verified(),
    },
  );
}

SpecTraceSection _section(
  SpecDocument doc,
  String name,
  String path,
  List<String> ids,
) => SpecTraceSection(
  document: name,
  path: path,
  sectionId: RegExp(r'-\d+$').hasMatch(path)
      ? specItemIdOf(doc, path)
      : path.split('/').last,
  headline: doc.headline(path),
  changeItems: ids,
);

List<SpecTraceRoute> _unique(List<SpecTraceRoute> routes) {
  final seen = <String>{};
  return [
    for (final r in routes)
      if (seen.add('${r.area} ${r.irDocument}')) r,
  ]..sort((a, b) => a.area.compareTo(b.area));
}
