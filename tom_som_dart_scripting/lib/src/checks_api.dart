/// The check API: what a D4rt check script reaches as the `specSet` global,
/// and its hand-written D4rt bridge.
///
/// The API does the heavy lifting natively — the item index per class, the
/// values with inline marks accepted and sorted by path, the registries as
/// sets, pattern matching with compiled patterns cached — so a script stays a
/// short loop over native collections. Measured on Tom UAM's Blueprint and
/// Information Model, a check written on it runs in tens of milliseconds where
/// the same check written on the generated SOM bridges took seconds
/// (README.md § Why a narrow API).
library;

import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

/// The library URI a check script imports to reach `specSet`.
const checksApiLibrary = 'package:tom_specs/checks_api.dart';

/// One finding a check reports.
class ScriptedFinding {
  /// A finding of [check] with [severity] at [path] of [document].
  ScriptedFinding(
    this.check,
    this.severity,
    this.document,
    this.path,
    this.message,
  );

  /// The check's id.
  final String check;

  /// The check's severity (`finding` or `warning`).
  final String severity;

  /// The document's name in the set.
  final String document;

  /// The document path the finding names.
  final String path;

  /// What the check reports.
  final String message;

  @override
  String toString() => '$severity $check $document $path: $message';
}

/// The document set a check reads, indexed once.
class ChecksApi {
  /// Indexes [documents] (name → document) with [model].
  ChecksApi(this.model, this.documents) : _refl = SpecReflection(model);

  /// The model the documents are read with.
  final SpecModel model;

  /// The document set: name → document.
  final Map<String, SpecDocument> documents;
  final SpecReflection _refl;

  /// The findings reported so far.
  final findings = <ScriptedFinding>[];

  /// The check now running, its severity and the documents it reads (empty:
  /// every one), set by the runner.
  String currentCheck = '';

  /// The running check's severity.
  String currentSeverity = 'warning';

  /// The documents the running check reads; empty: every one.
  Set<String> currentDocuments = const {};

  Map<String, List<Map<String, String>>>? _items;
  final _values = <String, List<(String, String)>>{};
  final _names = <String, Set<String>>{};

  /// Builds the item and value indexes of every document now (else the first
  /// check that needs one builds it).
  void buildIndexes() {
    _items ??= _indexItems();
    for (final d in documents.keys) {
      _values.putIfAbsent(d, () => _indexValues(documents[d]!));
    }
  }

  /// The documents' names.
  List<String> documentNames() => documents.keys.toList();

  /// The list items of class [sectionId] across the set, in document order:
  /// `{doc, path, id, headline}`.
  List<Map<String, String>> items(String sectionId) {
    _items ??= _indexItems();
    final all = _items![sectionId] ?? const <Map<String, String>>[];
    if (currentDocuments.isEmpty) return all;
    return [
      for (final it in all)
        if (currentDocuments.contains(it['doc'])) it,
    ];
  }

  Map<String, List<Map<String, String>>> _indexItems() {
    final out = <String, List<Map<String, String>>>{};
    for (final e in documents.entries) {
      final doc = e.value;
      for (final listPath in doc.listPaths.toList()..sort()) {
        final res = _refl.resolve(listPath);
        final list = doc.listItems(listPath);
        for (var i = 0; i < list.length; i++) {
          final sid = _refl.resolve(list[i])?.targetClass?.sectionId;
          if (sid == null) continue;
          out.putIfAbsent(sid, () => []).add({
            'doc': e.key,
            'path': list[i],
            'id': effectiveListItemSectionId(
              storedId: doc.itemSectionId(list[i]),
              pattern: res?.field?.sectionIdPattern,
              position: i + 1,
              fallbackStem: res?.field?.name ?? listPath.split('/').last,
            ),
            'headline': _accept(doc.headline(list[i])),
          });
        }
      }
    }
    return out;
  }

  static String _accept(String? v) =>
      v == null ? '' : applyInlineMarksText(v, accept: true).trim();

  /// Form [field] of form [form] below [path] of [doc], marks accepted;
  /// `''` when unset. [form] `''` reads the item's own prose (its content).
  String field(String doc, String path, String form, String field) {
    final d = documents[doc]!;
    if (form.isEmpty) {
      return _accept(d.content(path) ?? d.content('$path/content'));
    }
    return _accept(d.formField('$path/$form', field));
  }

  /// Every value at or below [path] of [doc], marks accepted, joined by
  /// newlines. The values are indexed once per document, sorted by path, so
  /// a subtree is a binary search and a contiguous run.
  String text(String doc, String path) {
    final values = _values.putIfAbsent(
      doc,
      () => _indexValues(documents[doc]!),
    );
    final b = StringBuffer();
    final prefix = '$path/';
    var lo = 0, hi = values.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (values[mid].$1.compareTo(path) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    // Every path of the subtree lies in [path, path + '0'): '/' sorts just
    // below '0'; a sibling `path-x` may lie in between and is skipped.
    final end = '${path}0';
    for (var i = lo; i < values.length; i++) {
      final (p, t) = values[i];
      if (p.compareTo(end) >= 0) break;
      if (p == path || p.startsWith(prefix)) b.writeln(t);
    }
    return b.toString();
  }

  List<(String, String)> _indexValues(SpecDocument d) {
    final out = <(String, String)>[];
    for (final p in d.contentPaths) {
      final t = _accept(d.content(p));
      if (t.isNotEmpty) out.add((p, t));
    }
    for (final p in d.formPaths) {
      for (final f in d.formFieldNames(p)) {
        final t = _accept(d.formField(p, f));
        if (t.isNotEmpty) out.add((p, t));
      }
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return out;
  }

  /// The values of form [field] of [form] across the items of class
  /// [sectionId] (`'id'` the items' section ids, `'headline'` their
  /// headlines), as a set.
  Set<String> names(String sectionId, String form, String field) => _names
      .putIfAbsent('${currentDocuments.join(',')}|$sectionId|$form|$field', () {
        final out = <String>{};
        for (final it in items(sectionId)) {
          final v = switch (field) {
            'id' => it['id']!,
            'headline' => it['headline']!,
            _ => this.field(it['doc']!, it['path']!, form, field),
          };
          if (v.isNotEmpty) out.add(v);
        }
        return out;
      });

  /// The matches of [pattern] in [text]: group [group] of each, in order.
  List<String> find(String text, String pattern, [int group = 0]) => [
    for (final m in _regex(pattern).allMatches(text)) m.group(group) ?? '',
  ];

  final _regexes = <String, RegExp>{};
  RegExp _regex(String pattern) =>
      _regexes.putIfAbsent(pattern, () => RegExp(pattern, multiLine: true));

  /// Reports a finding of the running check at [path] of [doc].
  void report(String doc, String path, String message) => findings.add(
    ScriptedFinding(currentCheck, currentSeverity, doc, path, message),
  );
}

/// The [BridgedClass] exposing [ChecksApi] to a D4rt script.
BridgedClass checksApiBridgedClass() => BridgedClass(
  nativeType: ChecksApi,
  name: 'ChecksApi',
  isAssignable: (v) => v is ChecksApi,
  methods: {
    'documentNames': (v, t, p, n, _) => (t as ChecksApi).documentNames(),
    'items': (v, t, p, n, _) => (t as ChecksApi).items(p[0] as String),
    'field': (v, t, p, n, _) => (t as ChecksApi).field(
      p[0] as String,
      p[1] as String,
      p[2] as String,
      p[3] as String,
    ),
    'text': (v, t, p, n, _) =>
        (t as ChecksApi).text(p[0] as String, p[1] as String),
    'names': (v, t, p, n, _) =>
        (t as ChecksApi).names(p[0] as String, p[1] as String, p[2] as String),
    'find': (v, t, p, n, _) => (t as ChecksApi).find(
      p[0] as String,
      p[1] as String,
      p.length > 2 ? p[2] as int : 0,
    ),
    'report': (v, t, p, n, _) {
      (t as ChecksApi).report(p[0] as String, p[1] as String, p[2] as String);
      return null;
    },
  },
);

/// Registers the check API on [interpreter]: the [ChecksApi] bridged class
/// and [api] as the `specSet` global, both under [checksApiLibrary]. A script
/// that imports `package:tom_specs/checks_api.dart` then reaches `specSet`.
/// Register once and run every check on the same interpreter: the
/// interpreter stays warm between scripts.
void registerChecksApi(D4rt interpreter, ChecksApi api) {
  interpreter
    ..registerBridgedClass(checksApiBridgedClass(), checksApiLibrary)
    ..registerGlobalVariable('specSet', api, checksApiLibrary);
}
