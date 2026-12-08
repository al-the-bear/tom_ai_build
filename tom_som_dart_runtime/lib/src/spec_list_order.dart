/// The positional numbering of a document's lists, shared by the operations
/// that remove, add or reorder list items (`deriveFields`, `backfill`).
///
/// A document of record is stored positionally: in its YAML a list item is
/// keyed by its section id, and reading it back numbers the items
/// `<list>-1 … <list>-n` in their order (SOM §12). In memory an item keeps
/// the path it was created at, so after items are removed or added the
/// document holds gaps (`…-LST-7` after `-4`), fresh paths (`…-LST-12`) and a
/// sequence counter above the item count, and its YAML no longer reads back
/// as itself. An operation whose result is written ends with
/// [specRenumberLists], so the result is the document the file holds.
///
/// Not exported: the operations use it and report its renames.
library;

import 'spec_document.dart';
import 'spec_model.dart';
import 'spec_reflection.dart';
import 'spec_section_id.dart';

/// The section id of the list item at [item]: its stored id, else the id its
/// position gives it under its list's `@SectionIdPattern`.
String specItemId(SpecReflection refl, SpecDocument doc, String item) {
  final stored = doc.itemSectionId(item);
  if (stored != null) return stored;
  final list = item.substring(0, item.lastIndexOf('-'));
  final field = refl.resolve(list)?.field;
  return effectiveListItemSectionId(
    storedId: null,
    pattern: field?.sectionIdPattern,
    position: doc.listItems(list).indexOf(item) + 1,
    fallbackStem: field?.name ?? list.split('/').last,
  );
}

/// [path] after [renamed] (old item path → new item path): the longest old
/// item path it equals or lies beneath is replaced.
String specRenamedPath(Map<String, String> renamed, String path) {
  String? best;
  for (final old in renamed.keys) {
    if (path == old || path.startsWith('$old/')) {
      if (best == null || old.length > best.length) best = old;
    }
  }
  return best == null ? path : '${renamed[best]}${path.substring(best.length)}';
}

/// Numbers every list of [doc] positionally — `<list>-1 … <list>-n`, its
/// sequence counter `n` — in one pass over the document's stores, every value
/// beneath an item travelling with it. A list named in [orders] (by its path
/// as [doc] holds it now) takes the order given, which must name each of its
/// items once; an anonymous item whose position changes keeps the id its old
/// position gave it, stored (as `SpecDocument.moveListItem` does). Inner
/// lists go first, so an outer rename carries their new paths.
///
/// Answers every item path that changed, old → new, composed over the
/// nesting; [specRenamedPath] carries any path through it. Empty when [doc]
/// was positional already, and then [doc] is left as it is.
Map<String, String> specRenumberLists(
  SpecModel model,
  SpecDocument doc, {
  Map<String, List<String>> orders = const {},
}) {
  final json = doc.toJson();
  final lists = json['lists'] as Map?;
  if (lists == null || lists.isEmpty) return const {};

  // Lists already positional, in their order, with an exact counter: nothing.
  bool positional(String list, Map spec) {
    final items = (spec['items'] as List).cast<String>();
    final order = orders[list];
    if (order != null) {
      for (var i = 0; i < order.length; i++) {
        if (order[i] != items[i]) return false;
      }
    }
    for (var i = 0; i < items.length; i++) {
      if (items[i] != '$list-${i + 1}') return false;
    }
    return spec['seq'] == items.length;
  }

  final keys = [
    for (final e in lists.entries)
      if (!positional('${e.key}', e.value as Map)) '${e.key}',
  ];
  if (keys.isEmpty) return const {};

  // The ids an anonymous item must keep when its position changes, read
  // before anything moves.
  final refl = SpecReflection(model);
  final pins = <String, String>{};
  for (final MapEntry(key: list, value: order) in orders.entries) {
    final items = doc.listItems(list);
    for (var i = 0; i < order.length; i++) {
      final item = order[i];
      if (doc.itemSectionId(item) != null) continue;
      if (items.indexOf(item) != i) pins[item] = specItemId(refl, doc, item);
    }
  }

  String rename(String key, Map<String, String> map) {
    if (map.isEmpty) return key;
    final hit = map[key];
    if (hit != null) return hit;
    final slash = key.indexOf('/');
    if (slash < 0) return key;
    // The item a key lies beneath is one of its prefixes ending at a '/'.
    for (var at = key.indexOf('/'); at > 0; at = key.indexOf('/', at + 1)) {
      final to = map[key.substring(0, at)];
      if (to != null) return '$to${key.substring(at)}';
    }
    return key;
  }

  // Inner lists first (deepest path first; the key breaks ties, so the pass
  // is the same in every runtime).
  keys.sort((a, b) {
    final d = b.split('/').length.compareTo(a.split('/').length);
    return d != 0 ? d : a.compareTo(b);
  });
  final steps = <Map<String, String>>[];
  var current = json;
  for (final list in keys) {
    final spec = (current['lists'] as Map)[list] as Map;
    final items = (spec['items'] as List).cast<String>();
    final order = orders[list] ?? items;
    final map = <String, String>{};
    for (var i = 0; i < order.length; i++) {
      final to = '$list-${i + 1}';
      if (order[i] != to) map[order[i]] = to;
    }
    final storedIds = <String, Object?>{
      ...?(spec['ids'] as Map?)?.cast<String, Object?>(),
    };
    for (final item in order) {
      final pin = pins[item];
      if (pin != null && storedIds[item] == null) storedIds[item] = pin;
    }
    final next = <String, Object?>{...current};
    for (final store in [
      'content',
      'forms',
      'headlines',
      'codeSpecs',
      'units',
      'changes',
    ]) {
      final m = current[store] as Map?;
      if (m == null || map.isEmpty) continue;
      next[store] = {
        for (final e in m.entries) rename('${e.key}', map): e.value,
      };
    }
    final newLists = <String, Object?>{};
    for (final e in (current['lists'] as Map).entries) {
      final key = '${e.key}';
      final other = Map<String, Object?>.from(e.value as Map);
      if (key == list) {
        other['seq'] = order.length;
        other['items'] = [for (final i in order) rename(i, map)];
        if (storedIds.isNotEmpty) {
          other['ids'] = {
            for (final i in order)
              if (storedIds[i] != null) rename(i, map): storedIds[i],
          };
        }
      } else if (map.isNotEmpty) {
        other['items'] = [
          for (final i in other['items'] as List) rename('$i', map),
        ];
        if (other['ids'] is Map) {
          other['ids'] = {
            for (final x in (other['ids'] as Map).entries)
              rename('${x.key}', map): x.value,
          };
        }
      }
      newLists[map.isEmpty ? key : rename(key, map)] = other;
    }
    next['lists'] = newLists;
    current = next;
    if (map.isNotEmpty) steps.add(map);
  }
  doc.loadJson(current);

  // Every item path that moved, composed over the steps.
  final renamed = <String, String>{};
  for (final e in lists.entries) {
    for (final item in ((e.value as Map)['items'] as List).cast<String>()) {
      var now = item;
      for (final step in steps) {
        now = rename(now, step);
      }
      if (now != item) renamed[item] = now;
    }
  }
  return renamed;
}
