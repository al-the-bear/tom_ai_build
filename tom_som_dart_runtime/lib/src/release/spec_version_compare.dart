/// Two versions of one TomSpecs document compared value by value
/// (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format,
/// `tom_specs_change_report.md`).
///
/// [compareSpecVersions] works per document and per section, never on the
/// whole document's text: content values, form fields by name, headlines,
/// `codeSpec` and `units`, list items matched by their section id, and
/// embedded values (SOM §11.3 rule 7) by their entries' item key. Every
/// change is `added`, `removed` or `changed`. The round end
/// (`spec_round_end.dart`) and the semantic diff build on its result.
library;

import '../spec_document.dart';
import '../spec_embedded.dart';
import '../spec_json_schema.dart';
import '../spec_meta.dart';
import '../spec_meta_bridge.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart';
import '../spec_section_id.dart';
import '../spec_value_markdown.dart';
import 'spec_change_marks.dart';

/// How [compareSpecVersions] reads a value before it compares it.
enum SpecCompareView {
  /// As the release has it: every release change mark accepted, every
  /// review mark rejected, the comment, question and conflict blocks
  /// removed (SOM §11.9.3, §11.9.5) — an annotation is review state, not a
  /// change of the specification.
  release,

  /// As written: marks and annotation blocks are part of the text.
  raw,
}

/// What happened to a value, an item or a list.
enum SpecVersionChangeKind {
  /// It is in the later version only.
  added,

  /// It is in the earlier version only.
  removed,

  /// It is in both, different.
  changed,
}

/// What a [SpecVersionChange] is about.
enum SpecVersionValueKind {
  /// A content or scalar leaf (`…/content`, a named content member, a scalar
  /// list item); an embedded value too.
  content,

  /// A form field, by its name ([SpecVersionChange.field]).
  formField,

  /// A stored headline.
  headline,

  /// A section's `codeSpec` routing marker.
  codeSpec,

  /// A section's generation units.
  units,

  /// A list item, added or removed with everything under it.
  item,

  /// A list item kept whose section id changed (a rename).
  itemId,

  /// A list whose items kept in both versions stand in another order.
  order,
}

/// One change of an embedded value (SOM §11.3 rule 7), by the item key of
/// its entry: a whole entry added or removed, or one place in an entry (or
/// in a value that is no keyed list) changed, added or removed.
class SpecEmbeddedChange {
  /// What happened.
  final SpecVersionChangeKind kind;

  /// The entry's item-key value (`DEP-2`), or null when the value is no
  /// list keyed by an item key.
  final String? key;

  /// The JSON Pointer of the place inside the entry (or the value): `''`
  /// for the whole entry, `/spec/form`.
  final String pointer;

  /// The value before (the JSON data model), or null when added.
  final Object? oldValue;

  /// The value after, or null when removed.
  final Object? newValue;

  /// Creates a change.
  const SpecEmbeddedChange({
    required this.kind,
    required this.key,
    required this.pointer,
    this.oldValue,
    this.newValue,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'key': key,
    'pointer': pointer,
    'old': oldValue,
    'new': newValue,
  };
}

/// One change between two versions of a document.
class SpecVersionChange {
  /// What happened.
  final SpecVersionChangeKind kind;

  /// What it is about.
  final SpecVersionValueKind what;

  /// The value's path in the later version (an item's path; a list's path
  /// for [SpecVersionValueKind.order]); in the earlier version for a
  /// removal.
  final String path;

  /// The same place's path in the earlier version, null when added. It
  /// differs from [path] when an item was renumbered or moved.
  final String? fromPath;

  /// A form field's name; `@headline`, `@codeSpec`, `@units` for those
  /// values; null otherwise.
  final String? field;

  /// The section the change belongs to — the section whose heading change
  /// ids record it (SOM §11.2): a body's parent ([specChangeSectionOf]), a
  /// headline's, `codeSpec`'s and `units`' own section, an item's own path,
  /// a list's path for an order. In the later version; in the earlier one
  /// for a removal.
  final String section;

  /// For [SpecVersionValueKind.item] and [SpecVersionValueKind.itemId]: the
  /// item's section id (stored, else positional), in the later version (the
  /// earlier one for a removal).
  final String? sectionId;

  /// The text before as written (null when added); for
  /// [SpecVersionValueKind.itemId] the old section id, for
  /// [SpecVersionValueKind.order] the old order of the items' section ids,
  /// comma-joined; null for an item.
  final String? oldValue;

  /// The text after as written (null when removed); as [oldValue].
  final String? newValue;

  /// For an embedded value: its changes by entry, in order; null for any
  /// other value and when either side does not read.
  final List<SpecEmbeddedChange>? embedded;

  /// Creates a change.
  const SpecVersionChange({
    required this.kind,
    required this.what,
    required this.path,
    required this.section,
    this.fromPath,
    this.field,
    this.sectionId,
    this.oldValue,
    this.newValue,
    this.embedded,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'what': what.name,
    'path': path,
    'fromPath': fromPath,
    'field': field,
    'section': section,
    'sectionId': sectionId,
    'old': oldValue,
    'new': newValue,
    'embedded': embedded?.map((e) => e.toJson()).toList(),
  };
}

/// What [compareSpecVersions] answers.
class SpecVersionComparison {
  /// Every change, ordered by [SpecVersionChange.path], then the kind of
  /// value ([SpecVersionValueKind] order), then the field.
  final List<SpecVersionChange> changes;

  /// The items matched in both versions whose path differs: earlier path →
  /// later path.
  final Map<String, String> renamed;

  /// Creates a comparison.
  const SpecVersionComparison(this.changes, this.renamed);

  /// Whether the two versions are equal (as the view reads them).
  bool get isEmpty => changes.isEmpty;

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'changes': [for (final c in changes) c.toJson()],
    'renamed': renamed,
  };
}

/// [value] read as [view] reads it ([SpecCompareView]).
String specCompareViewText(String value, SpecCompareView view) =>
    switch (view) {
      SpecCompareView.raw => value,
      SpecCompareView.release =>
        value.contains('{') || value.contains('>')
            ? releaseCleanText(removeAnnotationBlocksText(value))
            : value,
    };

/// [value] as the round began: every inline mark rejected — the release's
/// change marks and the reviewers' proposals alike — and every comment,
/// question and conflict block removed. Two values equal here differ only in
/// marks and annotations; one that differs here was changed without a mark.
String specRoundOriginalText(String value) =>
    value.contains('{') || value.contains('>')
    ? applyInlineMarksText(removeAnnotationBlocksText(value), accept: false)
    : value;

/// The item path of a list item: `<list>-<n>`.
final RegExp _itemPath = RegExp(r'^(.*)-([0-9]+)$');

bool _isUnder(String path, String prefix) =>
    path == prefix || path.startsWith('$prefix/');

/// [from] and [to], two versions of one document, compared value by value
/// (`tom_specs_release_cycles.md` §RCY-MRK-RND):
///
/// - **List items** are matched by their section id (stored, else the
///   positional id their list's `@SectionIdPattern` gives them — the id the
///   rendition and the YAML show), then an unmatched item by its path. An
///   item of one version only is one change of kind
///   [SpecVersionValueKind.item]; the values under it are not listed
///   again. A matched item whose id differs is [SpecVersionValueKind.itemId];
///   a list whose matched items stand in another order is
///   [SpecVersionValueKind.order].
/// - **Values** of the items both hold, and of every other section, are
///   compared one by one: content values, form fields by name, headlines,
///   `codeSpec`, `units`. An empty value is no value. Heading change ids are
///   the record of a change, never a change.
/// - **Embedded values** ([model] given): both sides read as YAML and
///   compared as data; a changed one carries its changes by entry
///   ([SpecVersionChange.embedded]), entries matched by the member's item
///   key.
///
/// [view] reads each text before it is compared (default
/// [SpecCompareView.release]); the change keeps both texts as written.
/// Without [model] items match by stored id and path only, and embedded
/// values compare as text. [schemas] is not needed to compare; it is taken
/// for the embedded definitions' schemas when given.
SpecVersionComparison compareSpecVersions(
  SpecDocument from,
  SpecDocument to, {
  SpecModel? model,
  SpecCompareView view = SpecCompareView.release,
  SpecSchemaResolver? schemas,
}) {
  final ids = _ItemIds(model);

  // --- the items -------------------------------------------------------
  // later path → earlier path, and back, for the matched items whose path
  // differs; applied by the longest prefix ([_renamedPath]).
  final inverse = <String, String>{};
  final forward = <String, String>{};
  String oldOf(String p) => _renamedPath(inverse, p);
  String newOf(String p) => _renamedPath(forward, p);

  final kept = <String>{}; // earlier item paths matched
  final added = <String>[]; // later item paths
  final changes = <SpecVersionChange>[];
  bool underAdded(String p) => added.any((a) => _isUnder(p, a));

  final lists = [...to.listPaths]..sort(_byDepth);
  for (final list in lists) {
    if (underAdded(list)) continue;
    final oldList = oldOf(list);
    final oldItems = from.listItems(oldList);
    final newItems = to.listItems(list);
    final byId = <String, String>{};
    for (var i = 0; i < oldItems.length; i++) {
      final id = ids.of(from, oldList, oldItems[i], i + 1);
      if (id != null) byId.putIfAbsent(id, () => oldItems[i]);
    }
    final match = <String, String>{};
    final claimed = <String>{};
    for (var i = 0; i < newItems.length; i++) {
      final id = ids.of(to, list, newItems[i], i + 1);
      final o = id == null ? null : byId[id];
      if (o != null && claimed.add(o)) match[newItems[i]] = o;
    }
    for (final item in newItems) {
      if (match.containsKey(item)) continue;
      final o = oldOf(item);
      if (oldItems.contains(o) && claimed.add(o)) match[item] = o;
    }
    final common = <String>[];
    for (var i = 0; i < newItems.length; i++) {
      final item = newItems[i];
      final o = match[item];
      if (o == null) {
        added.add(item);
        changes.add(
          SpecVersionChange(
            kind: SpecVersionChangeKind.added,
            what: SpecVersionValueKind.item,
            path: item,
            section: item,
            sectionId: ids.of(to, list, item, i + 1),
          ),
        );
        continue;
      }
      kept.add(o);
      common.add(item);
      if (o != item) {
        inverse[item] = o;
        forward[o] = item;
      }
      final oldId = ids.of(from, oldList, o, oldItems.indexOf(o) + 1);
      final newId = ids.of(to, list, item, i + 1);
      if (oldId != newId) {
        changes.add(
          SpecVersionChange(
            kind: SpecVersionChangeKind.changed,
            what: SpecVersionValueKind.itemId,
            path: item,
            fromPath: o,
            section: item,
            sectionId: newId,
            oldValue: oldId,
            newValue: newId,
          ),
        );
      }
    }
    // The order of the items both versions hold.
    final oldOrder = [
      for (final o in oldItems)
        if (claimed.contains(o)) o,
    ];
    final newOrder = [for (final n in common) match[n]!];
    if (oldOrder.join('\u0000') != newOrder.join('\u0000')) {
      changes.add(
        SpecVersionChange(
          kind: SpecVersionChangeKind.changed,
          what: SpecVersionValueKind.order,
          path: list,
          fromPath: oldList,
          section: list,
          oldValue: [
            for (final o in oldOrder)
              ids.of(from, oldList, o, oldItems.indexOf(o) + 1) ?? o,
          ].join(','),
          newValue: [
            for (final n in common)
              ids.of(to, list, n, newItems.indexOf(n) + 1) ?? n,
          ].join(','),
        ),
      );
    }
  }

  // Whether every item an earlier path lies under is kept.
  final oldItemsAll = <String>{
    for (final l in from.listPaths) ...from.listItems(l),
  };
  bool liveOld(String old) {
    final segments = old.split('/');
    var prefix = '';
    for (final s in segments) {
      prefix = prefix.isEmpty ? s : '$prefix/$s';
      if (oldItemsAll.contains(prefix) && !kept.contains(prefix)) {
        return false;
      }
    }
    return true;
  }

  // The removed items: the outermost of each removed subtree.
  final removedItems = <String>[];
  for (final list in [...from.listPaths]..sort(_byDepth)) {
    if (!liveOld(list)) continue;
    final items = from.listItems(list);
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (kept.contains(item)) continue;
      if (removedItems.any((r) => _isUnder(item, r))) continue;
      removedItems.add(item);
      changes.add(
        SpecVersionChange(
          kind: SpecVersionChangeKind.removed,
          what: SpecVersionValueKind.item,
          path: item,
          fromPath: item,
          section: item,
          sectionId: ids.of(from, list, item, i + 1),
        ),
      );
    }
  }

  // --- the values --------------------------------------------------------
  final reflection = model == null ? null : SpecReflection(model);
  bool markdown(String p, String? field) =>
      reflection != null && specValueIsMarkdown(reflection, p, field);
  final embeddedDefs = <String, SpecEmbeddedContent?>{};
  SpecEmbeddedContent? embeddedAt(String p) => model == null
      ? null
      : embeddedDefs.putIfAbsent(p, () => specEmbeddedContentAt(model, p));

  void value(
    SpecVersionValueKind what,
    String p,
    String? field,
    String? a, // later
    String? b, // earlier
    String old,
  ) {
    final na = a ?? '', nb = b ?? '';
    final textual =
        what == SpecVersionValueKind.content ||
        what == SpecVersionValueKind.formField ||
        what == SpecVersionValueKind.headline;
    final va = textual ? specCompareViewText(na, view) : na;
    final vb = textual ? specCompareViewText(nb, view) : nb;
    final def = what == SpecVersionValueKind.content ? embeddedAt(p) : null;
    List<SpecEmbeddedChange>? embedded;
    if (def != null && va.isNotEmpty && vb.isNotEmpty) {
      final pa = _readEmbedded(va), pb = _readEmbedded(vb);
      if (pa != null && pb != null) {
        embedded = diffEmbeddedValues(pb.$1, pa.$1, itemKey: def.itemKey);
        if (embedded.isEmpty) return;
      }
    }
    if (embedded == null && va == vb) return;
    // A Markdown value that differs only in form is no change (SOM §11.3,
    // *Markdown inside a value*): a normalization is never an edit.
    if (embedded == null &&
        what != SpecVersionValueKind.headline &&
        textual &&
        markdown(p, field) &&
        specNormalizeValueMarkdown(va) == specNormalizeValueMarkdown(vb)) {
      return;
    }
    final kind = nb.isEmpty
        ? SpecVersionChangeKind.added
        : na.isEmpty
        ? SpecVersionChangeKind.removed
        : SpecVersionChangeKind.changed;
    final removed = kind == SpecVersionChangeKind.removed;
    final at = removed ? old : p;
    changes.add(
      SpecVersionChange(
        kind: kind,
        what: what,
        path: at,
        fromPath: kind == SpecVersionChangeKind.added ? null : old,
        field: field,
        section: switch (what) {
          SpecVersionValueKind.content ||
          SpecVersionValueKind.formField => specChangeSectionOf(at),
          _ => at,
        },
        oldValue: nb.isEmpty ? null : nb,
        newValue: na.isEmpty ? null : na,
        embedded: embedded,
      ),
    );
  }

  void store(
    SpecVersionValueKind what,
    Iterable<String> newPaths,
    Iterable<String> oldPaths,
    String? field,
    String? Function(SpecDocument d, String p) read,
  ) {
    final seen = <String>{};
    for (final p in [...newPaths]..sort()) {
      if (underAdded(p)) continue;
      final o = oldOf(p);
      seen.add(o);
      value(what, p, field, read(to, p), read(from, o), o);
    }
    for (final o in [...oldPaths]..sort()) {
      if (seen.contains(o) || !liveOld(o)) continue;
      final p = newOf(o);
      if ((read(to, p) ?? '').isNotEmpty) continue;
      value(what, p, field, null, read(from, o), o);
    }
  }

  store(
    SpecVersionValueKind.content,
    to.contentPaths,
    from.contentPaths,
    null,
    (d, p) => d.content(p),
  );
  // Form fields: every field of every form path either version holds.
  final formPaths = <String>{...to.formPaths};
  for (final o in from.formPaths) {
    if (liveOld(o)) formPaths.add(newOf(o));
  }
  final formFields = <(String, String)>[];
  for (final p in formPaths) {
    if (underAdded(p)) continue;
    final names = <String>{
      ...to.formFieldNames(p),
      ...from.formFieldNames(oldOf(p)),
    };
    for (final f in names) {
      formFields.add((p, f));
    }
  }
  formFields.sort((x, y) {
    final c = x.$1.compareTo(y.$1);
    return c != 0 ? c : x.$2.compareTo(y.$2);
  });
  for (final (p, f) in formFields) {
    final o = oldOf(p);
    final a = to.formField(p, f);
    final b = from.formField(o, f);
    value(SpecVersionValueKind.formField, p, f, a, b, o);
  }
  store(
    SpecVersionValueKind.headline,
    to.headlinePaths,
    from.headlinePaths,
    kSpecHeadlineField,
    (d, p) => d.headline(p),
  );
  store(
    SpecVersionValueKind.codeSpec,
    to.codeSpecPaths,
    from.codeSpecPaths,
    '@codeSpec',
    (d, p) => d.codeSpec(p),
  );
  store(
    SpecVersionValueKind.units,
    to.unitsPaths,
    from.unitsPaths,
    '@units',
    (d, p) => d.units(p),
  );

  changes.sort((x, y) {
    var c = x.path.compareTo(y.path);
    if (c != 0) return c;
    c = x.what.index.compareTo(y.what.index);
    if (c != 0) return c;
    return (x.field ?? '').compareTo(y.field ?? '');
  });
  return SpecVersionComparison(
    List.unmodifiable(changes),
    Map.unmodifiable({
      for (final k in forward.keys.toList()..sort()) k: forward[k]!,
    }),
  );
}

/// Two embedded values (the JSON data model) compared as data: with
/// [itemKey], two lists whose entries are matched by that key — an entry of
/// one version only is added or removed whole, a matched entry compared
/// place by place — else the two values compared place by place from the
/// top. A place is a mapping's key (keys of the later version first, in its
/// order, then those of the earlier only); a list that is no keyed list is
/// compared whole, as a scalar is. Entries come in the later version's
/// order, then the removed ones in the earlier version's; an entry without
/// the key (or repeating one) is matched by its position among those.
List<SpecEmbeddedChange> diffEmbeddedValues(
  Object? from,
  Object? to, {
  String? itemKey,
}) {
  final out = <SpecEmbeddedChange>[];
  if (itemKey != null && from is List && to is List) {
    String? keyOf(Object? e) =>
        e is Map && e.containsKey(itemKey) ? _keyText(e[itemKey]) : null;
    final oldByKey = <String, int>{};
    final oldKeyless = <int>[];
    for (var i = 0; i < from.length; i++) {
      final k = keyOf(from[i]);
      if (k == null || oldByKey.containsKey(k)) {
        oldKeyless.add(i);
      } else {
        oldByKey[k] = i;
      }
    }
    final matched = <int>{};
    var keyless = 0;
    final newSeen = <String>{};
    for (final e in to) {
      var k = keyOf(e);
      int? o;
      if (k != null && newSeen.add(k)) {
        o = oldByKey[k];
      } else {
        k = null;
        o = keyless < oldKeyless.length ? oldKeyless[keyless] : null;
        keyless++;
      }
      if (o == null) {
        out.add(
          SpecEmbeddedChange(
            kind: SpecVersionChangeKind.added,
            key: k,
            pointer: '',
            newValue: e,
          ),
        );
        continue;
      }
      matched.add(o);
      _diffPlace(from[o], e, '', k, out);
    }
    for (var i = 0; i < from.length; i++) {
      if (matched.contains(i)) continue;
      out.add(
        SpecEmbeddedChange(
          kind: SpecVersionChangeKind.removed,
          key: keyOf(from[i]),
          pointer: '',
          oldValue: from[i],
        ),
      );
    }
    return out;
  }
  _diffPlace(from, to, '', null, out);
  return out;
}

void _diffPlace(
  Object? from,
  Object? to,
  String pointer,
  String? key,
  List<SpecEmbeddedChange> out,
) {
  if (from is Map && to is Map) {
    for (final k in to.keys) {
      final p = '$pointer/${_escapePointer('$k')}';
      if (!from.containsKey(k)) {
        out.add(
          SpecEmbeddedChange(
            kind: SpecVersionChangeKind.added,
            key: key,
            pointer: p,
            newValue: to[k],
          ),
        );
      } else {
        _diffPlace(from[k], to[k], p, key, out);
      }
    }
    for (final k in from.keys) {
      if (to.containsKey(k)) continue;
      out.add(
        SpecEmbeddedChange(
          kind: SpecVersionChangeKind.removed,
          key: key,
          pointer: '$pointer/${_escapePointer('$k')}',
          oldValue: from[k],
        ),
      );
    }
    return;
  }
  if (!embeddedValuesEqual(from, to)) {
    out.add(
      SpecEmbeddedChange(
        kind: SpecVersionChangeKind.changed,
        key: key,
        pointer: pointer,
        oldValue: from,
        newValue: to,
      ),
    );
  }
}

/// JSON equality of two embedded values: numbers by value, lists item by
/// item, mappings by key set and value (key order ignored).
bool embeddedValuesEqual(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!embeddedValuesEqual(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !embeddedValuesEqual(a[k], b[k])) return false;
    }
    return true;
  }
  return a == b;
}

/// The text of an item-key value: a string as it is, any other scalar as
/// JSON writes it.
String _keyText(Object? v) => v is String ? v : '$v';

String _escapePointer(String key) =>
    key.replaceAll('~', '~0').replaceAll('/', '~1');

/// The embedded text [text] read, or null when it is rendition text or does
/// not read.
(Object?,)? _readEmbedded(String text) {
  if (isEmbeddedRenditionText(text)) return null;
  final parsed = parseEmbeddedYaml(text);
  return parsed.ok ? (parsed.value,) : null;
}

/// [path] carried through [renamed] by its longest renamed prefix.
String _renamedPath(Map<String, String> renamed, String path) {
  if (renamed.isEmpty) return path;
  String? best;
  for (final old in renamed.keys) {
    if (_isUnder(path, old) && (best == null || old.length > best.length)) {
      best = old;
    }
  }
  return best == null ? path : '${renamed[best]}${path.substring(best.length)}';
}

int _byDepth(String a, String b) {
  final d = '/'.allMatches(a).length - '/'.allMatches(b).length;
  return d != 0 ? d : a.compareTo(b);
}

/// The section ids of list items: stored, else the positional id the list's
/// `@SectionIdPattern` gives (as the rendition writes it), else the path.
/// The section id of the list item [itemPath] of [doc] (a document of
/// [model]): its stored id, else the one its list's pattern gives its
/// position; null when the path names no list item of the model.
String? specListItemSectionId(
  SpecModel model,
  SpecDocument doc,
  String itemPath,
) {
  final m = RegExp(r'^(.*)-([0-9]+)$').firstMatch(itemPath);
  if (m == null) return null;
  return _ItemIds(model).of(doc, m.group(1)!, itemPath, int.parse(m.group(2)!));
}

class _ItemIds {
  _ItemIds(this.model) : refl = model == null ? null : SpecReflection(model);

  final SpecModel? model;
  final SpecReflection? refl;
  final Map<String, SomMetaTree> _trees = {};
  final Map<String, SomMetaNode?> _nodes = {};

  String? of(SpecDocument doc, String list, String item, int position) {
    final stored = doc.itemSectionId(item);
    if (stored != null) return stored;
    final node = _node(list);
    if (node == null) return null;
    return effectiveListItemSectionId(
      storedId: null,
      pattern: node.sectionIdPattern ?? node.elementNode?.sectionIdPattern,
      position: position,
      fallbackStem: node.memberName ?? node.segment,
    );
  }

  SomMetaNode? _node(String list) => _nodes.putIfAbsent(list, () {
    final m = model;
    if (m == null) return null;
    final root = refl!.rootForSegment(list.split('/').first);
    if (root == null) return null;
    final tree = _trees.putIfAbsent(
      root.type,
      () => buildSomMetaTree(m, rootType: root.type),
    );
    // The list path with its items' sequence numbers kept: byPath reads a
    // `-<n>` segment as an item of its list.
    return tree.byPath(list);
  });
}

/// The list an item path `<list>-<n>` belongs to, or null.
String? specListOfItem(String itemPath) =>
    _itemPath.firstMatch(itemPath)?.group(1);
