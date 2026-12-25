// The three-way merge of two versions of a specification document against
// their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK, a take-in and a
// merge of lines): [mergeThreeWay].
//
// A part of the team review merge's library, so it works on that engine's
// pieces — paths canonical by section id ([_CanonicalPaths]), the homes of
// blocks ([_blockHome]), text and typed values ([_isText]), items copied
// whole ([_copyItem]) and compared whole ([_itemSignature]), moves found by
// the longest common subsequence ([_moved]) and the conflict block of SOM
// §11.9.8 — where the review merge writes each copy's change as an
// attributed mark, the three-way merge takes a change as written: it merges
// specifications, not reviews.
part of '../spec_review_merge.dart';

/// The options of [mergeThreeWay].
class SpecThreeWayOptions {
  /// The model both sides are read with.
  final SpecModel model;

  /// The name the conflict blocks give our side (a member id: lowercase
  /// letters, digits and `_`).
  final String oursLabel;

  /// The name the conflict blocks give their side.
  final String theirsLabel;

  /// Only their changes at or below this document path (of ours) are taken;
  /// everywhere else ours stands. Null: the whole document.
  final String? path;

  /// How a text is read when the three are compared (a release's change
  /// marks accepted, for a take-in); the values are written as each side
  /// holds them. Null: as written.
  final String Function(String text)? view;

  /// What a value both sides changed differently keeps beside its block:
  /// the base's (false, the default) or ours (true: a take-in keeps the
  /// release's own change, marks and all).
  final bool conflictKeepsOurs;

  /// Whether heading change ids are merged as sets (the default); false
  /// keeps ours (a take-in writes its own, qualified).
  final bool mergeChangeIds;

  /// Creates the options.
  const SpecThreeWayOptions({
    required this.model,
    this.oursLabel = 'ours',
    this.theirsLabel = 'theirs',
    this.path,
    this.view,
    this.conflictKeepsOurs = false,
    this.mergeChangeIds = true,
  });
}

/// One conflict of a three-way merge, written as the conflict block [id].
class SpecThreeWayConflict {
  /// The block's id, `X-<n>`.
  final String id;

  /// The block's topic: `Conflicting changes`, `Value changed`,
  /// `Item removed`, `Item moved` or `Headline changed`.
  final String topic;

  /// The value's path (a structural conflict: the item's).
  final String path;

  /// The form field, `codeSpec` or `units`, or null.
  final String? field;

  /// The unit's index among the value's paragraphs; null for a whole value.
  final int? paragraph;

  /// The base's text, ours and theirs, as the block names them.
  final String base, ours, theirs;

  /// Creates an entry.
  const SpecThreeWayConflict({
    required this.id,
    required this.topic,
    required this.path,
    this.field,
    this.paragraph,
    required this.base,
    required this.ours,
    required this.theirs,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'id': id,
    'topic': topic,
    'path': path,
    'field': field,
    'paragraph': paragraph,
    'base': base,
    'ours': ours,
    'theirs': theirs,
  };
}

/// A value or item a three-way merge took: from which side (`ours`,
/// `theirs`, or `both` alike) and how (`added`, `removed`, `changed`,
/// `moved`).
class SpecThreeWayChange {
  /// Its path in the merged document (a removed item: in the base).
  final String path;

  /// The form field, `headline`, `codeSpec`, `units` or `changes`, or null
  /// for a content value or an item.
  final String? field;

  /// `ours`, `theirs` or `both`.
  final String from;

  /// `added`, `removed`, `changed` or `moved`.
  final String kind;

  /// Creates an entry.
  const SpecThreeWayChange(this.path, this.field, this.from, this.kind);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'path': path,
    'field': field,
    'from': from,
    'kind': kind,
  };
}

/// What [mergeThreeWay] did.
class SpecThreeWayReport {
  /// The values changed on one side, or alike on both, and taken.
  final merged = <SpecThreeWayChange>[];

  /// The conflicts, in the order their blocks were written.
  final conflicts = <SpecThreeWayConflict>[];

  /// The items added (and taken).
  final added = <SpecThreeWayChange>[];

  /// The items removed (and taken).
  final removed = <SpecThreeWayChange>[];

  /// The items moved (and taken).
  final moved = <SpecThreeWayChange>[];

  /// Their items taken under a new id: both sides added an item to one list
  /// under the same id, with different content (ids numbered per list on two
  /// lines collide), so theirs is added beside ours, not merged into it.
  final renamed = <SpecThreeWayRename>[];

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'merged': [for (final x in merged) x.toJson()],
    'conflicts': [for (final x in conflicts) x.toJson()],
    'added': [for (final x in added) x.toJson()],
    'removed': [for (final x in removed) x.toJson()],
    'moved': [for (final x in moved) x.toJson()],
    if (renamed.isNotEmpty) 'renamed': [for (final x in renamed) x.toJson()],
  };
}

/// Their item taken under a new id ([SpecThreeWayReport.renamed]).
class SpecThreeWayRename {
  /// The id both sides gave their (different) items.
  final String from;

  /// The id their item has in the merged document.
  final String to;

  /// Its path in the merged document.
  final String path;

  /// Creates a rename.
  const SpecThreeWayRename(this.from, this.to, this.path);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {'from': from, 'to': to, 'path': path};
}

/// What [mergeThreeWay] answers.
class SpecThreeWayResult {
  /// The merged document: ours with their changes taken and the conflicts
  /// written as blocks.
  final SpecDocument merged;

  /// What the merge did.
  final SpecThreeWayReport report;

  /// Creates a result.
  const SpecThreeWayResult(this.merged, this.report);

  /// Whether the merge left no conflict.
  bool get clean => report.conflicts.isEmpty;
}

/// Merges two versions of one document, [ours] and [theirs], against their
/// common [base] (`tom_specs_release_cycles.md` §RCY-PAR-TAK), per section and
/// per value — never as one text. None of the three is written; the result
/// is ours with their changes taken:
///
/// - **Structure.** List items are matched by section id. An item added on
///   one side is taken; added on both with different content, its values
///   are merged against nothing (each difference a conflict). An item
///   removed on one side and unchanged on the other is removed; removed on
///   one side and changed on the other is kept, with an `Item removed`
///   block naming both. An item moved on one side — within its list, or to
///   another list, keeping its id — is moved; moved differently on both, it
///   stays where ours put it, with an `Item moved` block; moved and changed,
///   both are applied.
/// - **Values.** A value changed on one side is taken from it; changed
///   alike on both, taken once; changed differently, the base value stays,
///   followed by a conflict block: a content value paragraph by paragraph
///   (whole when the paragraph counts differ), a form field (by name) or a
///   typed value at its home with `Value changed`, a headline with
///   `Headline changed`. A value one side holds only because its model
///   version differs is added or removed like any other: both are read with
///   the current runtime.
/// - **Embedded values** (SOM §11.3) are merged as data: a keyed list's
///   entries by the section type's item key, a mapping's entries by key;
///   a place changed differently on both sides keeps the base's, and one
///   block at the nearest ancestor's content, naming the value, offers the
///   three whole values (the YAML itself holds no block).
/// - **Marks** stay as each side wrote them; heading change ids are merged
///   as sets.
///
/// Conflict blocks are numbered after the highest `X-<n>` of ours and are
/// decided and applied as a review round's are.
SpecThreeWayResult mergeThreeWay(
  SpecDocument base,
  SpecDocument ours,
  SpecDocument theirs,
  SpecThreeWayOptions options,
) => _ThreeWay(base, ours, theirs, options).run();

/// [merged] (a document assembled from [fragments], each holding part of
/// it) cut back into its fragments: every value goes to the fragment that
/// holds it, or its nearest ancestor, in [fragments] — by section id, so an
/// item a merge added or moved goes with its list — and to the first
/// fragment when none does. [model] resolves the paths.
Map<String, SpecDocument> splitIntoFragments(
  SpecModel model,
  SpecDocument merged,
  Map<String, SpecDocument> fragments,
) {
  final refl = SpecReflection(model);
  final names = fragments.keys.toList();
  final owner = <String, String>{};
  for (final MapEntry(key: name, value: doc) in fragments.entries) {
    final canon = _CanonicalPaths(doc, refl);
    for (final p in _allPaths(doc)) {
      owner.putIfAbsent(canon.of(p), () => name);
    }
  }
  final canon = _CanonicalPaths(merged, refl);
  String ownerOf(String path) {
    final segs = canon.of(path).split('/');
    for (var k = segs.length; k > 0; k--) {
      final o = owner[segs.sublist(0, k).join('/')];
      if (o != null) return o;
    }
    return names.first;
  }

  final json = merged.toJson();
  final out = {
    for (final n in names) n: <String, Object?>{'version': json['version']},
  };
  Map<String, Object?> store(String name, String key) =>
      (out[name]![key] ??= <String, Object?>{}) as Map<String, Object?>;
  for (final MapEntry(key: key, value: entries) in json.entries) {
    if (entries is! Map) continue;
    for (final MapEntry(key: path, value: value) in entries.entries) {
      final p = '$path';
      if (key == 'forms' && value is Map) {
        for (final MapEntry(key: f, value: v) in value.entries) {
          final fragment = owner['${canon.of(p)}\u0000$f'] ?? ownerOf(p);
          ((store(fragment, key)[p] ??= <String, Object?>{}) as Map)[f] = v;
        }
      } else {
        store(ownerOf(p), key)[p] = value;
      }
    }
  }
  return {for (final n in names) n: SpecDocument()..loadJson(out[n]!)};
}

/// Every path a document holds a value or a list at.
Iterable<String> _allPaths(SpecDocument d) => {
  ...d.contentPaths,
  ...d.formPaths,
  ...d.headlinePaths,
  ...d.codeSpecPaths,
  ...d.unitsPaths,
  ...d.changesPaths,
  for (final l in d.listPaths) ...[l, ...d.listItems(l)],
};

/// One document of a three-way merge, with its paths canonical and an item's
/// identity: its section id when the base holds it once, so an item moved
/// to another list is still the same item.
class _Side {
  final SpecDocument doc;
  final _CanonicalPaths canon;

  /// Section id → canonical item path, for ids the document holds once.
  final Map<String, String> byId = {};

  _Side(this.doc, SpecReflection refl) : canon = _CanonicalPaths(doc, refl) {
    final seen = <String, int>{};
    for (final l in doc.listPaths) {
      for (final item in doc.listItems(l)) {
        final id = canon.idOf(item);
        seen[id] = (seen[id] ?? 0) + 1;
        byId[id] = canon.of(item);
      }
    }
    byId.removeWhere((id, _) => seen[id]! > 1);
  }

  /// The canonical item paths of the list at canonical [list], in order;
  /// null when the document lacks the list's parent.
  List<String>? items(String list) {
    final p = canon.pathOf(list);
    if (p == null) return null;
    return [for (final i in doc.listItems(p)) canon.of(i)];
  }
}

/// The section id of a canonical item path (`<list>#<id>`).
String _idOfCanonical(String item) => item.substring(item.lastIndexOf('#') + 1);

/// The canonical list of a canonical item path.
String _listOfCanonical(String item) =>
    item.substring(0, item.lastIndexOf('#'));

class _ThreeWay {
  _ThreeWay(SpecDocument base, SpecDocument ours, SpecDocument theirs, this.o)
    : refl = SpecReflection(o.model),
      merged = _copyDocument(ours) {
    b = _Side(base, refl);
    us = _Side(ours, refl);
    th = _Side(theirs, refl);
  }

  final SpecThreeWayOptions o;
  final SpecReflection refl;
  final SpecDocument merged;
  late final _Side b, us, th;
  final report = SpecThreeWayReport();
  late int _nextConflict = _highestConflictId(merged);

  /// Blocks to append to a content value, by its path, in order.
  final appends = <String, List<String>>{};

  /// Items both sides added under one id with different content (canonical):
  /// theirs is added under a new id, so its values do not merge into ours.
  final colliding = <String>{};

  /// Their ids given a new one, old → new, and the merged paths of the items
  /// taken from them, whose references to those ids follow.
  final renames = <String, String>{};
  final fromTheirs = <String>[];

  /// The canonical form of [path] in [side]: an item the base holds once is
  /// named by the base's canonical path wherever the side holds it.
  String identity(_Side side, String path) {
    final c = side.canon.of(path);
    final hashes = RegExp('#([^/]+)').allMatches(c).toList();
    for (final m in hashes.reversed) {
      final id = m.group(1)!;
      final there = b.byId[id];
      final own = side.byId[id];
      if (there == null || own == null) continue;
      final end = m.end;
      if (c.substring(0, end) != own) continue;
      return '$there${c.substring(end)}';
    }
    return c;
  }

  /// Whether their change at canonical [node] is taken (`path` option).
  late final String? _scope = o.path == null ? null : identity(us, o.path!);
  bool inScope(String node) {
    final s = _scope;
    return s == null || _under(node, s) || _under(s, node);
  }

  /// The merged document's path for an identity, or null when the merged
  /// document lacks one of its items.
  String? mergedPath(String node) {
    final mergedSide = _Side(merged, refl);
    final segs = node.split('/');
    for (var k = segs.length; k > 0; k--) {
      final m = RegExp(r'#([^/#]+)$').firstMatch(segs[k - 1]);
      if (m == null) continue;
      final prefix = segs.sublist(0, k).join('/');
      final here = mergedSide.byId[m.group(1)!];
      final item = mergedSide.canon.pathOf(here ?? prefix);
      if (item == null) continue;
      final rest = segs.sublist(k).join('/');
      // An item below the one found that the merged document lacks: none.
      if (rest.contains('#')) return null;
      return rest.isEmpty ? item : '$item/$rest';
    }
    return node.contains('#') ? null : node;
  }

  String conflict({
    required String topic,
    required String text,
    required String base,
    required String ours,
    required String theirs,
    required String path,
    String? field,
    int? paragraph,
  }) {
    final id = 'X-${++_nextConflict}';
    report.conflicts.add(
      SpecThreeWayConflict(
        id: id,
        topic: topic,
        path: path,
        field: field,
        paragraph: paragraph,
        base: base,
        ours: ours,
        theirs: theirs,
      ),
    );
    return formatConflictBlock(
      id: id,
      topic: topic,
      text: text,
      base: base,
      alternatives: [
        SpecConflictAlternative('a', [o.oursLabel], ours),
        SpecConflictAlternative('b', [o.theirsLabel], theirs),
      ],
    ).join('\n');
  }

  void append(String home, String block) =>
      appends.putIfAbsent(home, () => []).add(block);

  /// Where a block about the node at merged [path] goes.
  String homeOf(String path, {bool own = true}) =>
      _blockHome(merged, refl, path, own) ?? _rootContent();

  /// Where a block about the value at merged [path] goes when the value
  /// cannot hold it (a typed leaf, an embedded value): the content of the
  /// nearest ancestor of the value's own section.
  String outsideOf(String path) =>
      _blockHome(merged, refl, specParentPath(path), false) ?? _rootContent();

  String _rootContent() {
    final root = _rootOf(merged, refl)!;
    final cls = refl.classNamed(refl.rootForSegment(root)?.type);
    final content = _classField(cls, 'content', SpecFieldKind.content);
    return '$root/${content == null ? 'content' : refl.fieldSegment(content)}';
  }

  SpecThreeWayResult run() {
    structure();
    values();
    applyRenames();
    for (final MapEntry(key: path, value: blocks) in appends.entries) {
      final value = merged.content(path) ?? '';
      merged.setContent(
        path,
        [if (value.isNotEmpty) value, ...blocks].join('\n\n'),
      );
    }
    return SpecThreeWayResult(merged, report);
  }

  // -------------------------------------------------------------------------
  // Structure: items added, removed and moved.
  // -------------------------------------------------------------------------

  /// The identity of item [item] (canonical in [side]) — the base's
  /// canonical path when the base holds its id once.
  String itemIdentity(_Side side, String item) =>
      identity(side, side.canon.pathOf(item)!);

  /// Base items (identities) one side removed while the other changed or
  /// moved them: kept, with an `Item removed` block; their values are not
  /// merged again.
  final keptRemovedByUs = <String>{}, keptRemovedByThem = <String>{};

  /// Where [side] holds base item [item] (a base canonical path): its
  /// canonical item path there, or null when it removed it.
  String? whereIn(_Side side, String item) {
    final id = _idOfCanonical(item);
    if (b.byId[id] == item) return side.byId[id];
    return side.canon.pathOf(item) == null ? null : item;
  }

  /// The identity of the list [side] holds its item [at] (canonical) in.
  String listIdentity(_Side side, String at) =>
      identity(side, side.canon.pathOf(_listOfCanonical(at))!);

  void structure() {
    final baseItems = <String>[
      for (final l in b.doc.listPaths)
        for (final i in b.doc.listItems(l)) b.canon.of(i),
    ]..sort((x, y) => x.split('#').length.compareTo(y.split('#').length));
    final gone = <String>{};
    for (final item in baseItems) {
      if (_underAny(item, gone)) continue;
      final baseList = _listOfCanonical(item);
      final inOurs = whereIn(us, item);
      final inTheirs = inScope(item) ? whereIn(th, item) : inOurs;
      final theirSide = inScope(item) ? th : us;
      final baseSig = _itemSignature(b.doc, b.canon.pathOf(item)!);
      bool changed(_Side s, String? at) =>
          at != null && _itemSignature(s.doc, s.canon.pathOf(at)!) != baseSig;
      final listO = inOurs == null ? null : listIdentity(us, inOurs);
      final listT = inTheirs == null ? null : listIdentity(theirSide, inTheirs);
      final basePath = b.canon.pathOf(item)!;
      if (inOurs == null && inTheirs == null) {
        report.removed.add(
          SpecThreeWayChange(basePath, null, 'both', 'removed'),
        );
        gone.add(item);
      } else if (inTheirs == null) {
        final at = mergedPath(item)!;
        if (changed(us, inOurs) || listO != baseList) {
          keptRemovedByThem.add(item);
          append(
            homeOf(at),
            conflict(
              topic: 'Item removed',
              text: at,
              base: 'kept',
              ours: listO != baseList ? 'moved' : 'changed',
              theirs: 'removed',
              path: at,
            ),
          );
        } else {
          merged.removeListItem(at);
          report.removed.add(
            SpecThreeWayChange(basePath, null, 'theirs', 'removed'),
          );
          gone.add(item);
        }
      } else if (inOurs == null) {
        if (changed(th, inTheirs) || listT != baseList) {
          final added = insertFromTheirs(inTheirs, th.doc);
          if (added != null) {
            keptRemovedByUs.add(item);
            append(
              homeOf(added),
              conflict(
                topic: 'Item removed',
                text: added,
                base: 'kept',
                ours: 'removed',
                theirs: listT != baseList ? 'moved' : 'changed',
                path: added,
              ),
            );
          }
        } else {
          report.removed.add(
            SpecThreeWayChange(basePath, null, 'ours', 'removed'),
          );
          gone.add(item);
        }
      } else if (listO != listT) {
        // Moved to another list on one side, or to different ones.
        if (listO == baseList) {
          moveToList(item, inTheirs);
        } else if (listT != baseList) {
          final at = mergedPath(item)!;
          append(
            homeOf(at),
            conflict(
              topic: 'Item moved',
              text: at,
              base: 'in $baseList',
              ours: 'moved to $listO',
              theirs: 'moved to $listT',
              path: at,
            ),
          );
        } else {
          report.moved.add(
            SpecThreeWayChange(mergedPath(item)!, null, 'ours', 'moved'),
          );
        }
      } else if (listO != baseList) {
        report.moved.add(
          SpecThreeWayChange(mergedPath(item)!, null, 'both', 'moved'),
        );
      }
    }

    // Items added; order within each base list.
    final lists = {for (final l in th.doc.listPaths) th.canon.of(l)}.toList()
      ..sort((x, y) => x.split('#').length.compareTo(y.split('#').length));
    for (final list in lists) {
      addedItems(list);
    }
    for (final l in b.doc.listPaths) {
      order(b.canon.of(l));
    }
    final theirIds = {
      for (final l in th.doc.listPaths)
        for (final i in th.doc.listItems(l)) identity(th, i),
    };
    for (final l in us.doc.listPaths) {
      for (final i in us.doc.listItems(l)) {
        final id = us.canon.idOf(i);
        if (b.byId.containsKey(id) || b.canon.pathOf(us.canon.of(i)) != null) {
          continue;
        }
        if (_underAny(us.canon.of(i), {
          for (final a in report.added) us.canon.of(a.path),
        })) {
          continue;
        }
        final at = mergedPath(identity(us, i));
        if (at == null) continue;
        report.added.add(
          SpecThreeWayChange(
            at,
            null,
            theirIds.contains(identity(us, i)) ? 'both' : 'ours',
            'added',
          ),
        );
      }
    }
  }

  /// Adds item [item] of [src] (canonical in theirs) to its merged list,
  /// after the item that precedes it in theirs, with everything under it
  /// as [src] holds it at [srcPath] (default: [item] in theirs); answers
  /// its merged path, or null when the merged document lacks the list's
  /// parent.
  String? insertFromTheirs(
    String item,
    SpecDocument src, [
    String? srcPath,
    String? sectionId,
  ]) {
    final list = _listOfCanonical(item);
    final listPath = mergedPath(identity(th, th.canon.pathOf(list)!));
    if (listPath == null) return null;
    final theirsItems = th.items(list)!;
    final k = theirsItems.indexOf(item);
    final ids = merged.listItems(listPath);
    String? anchor;
    for (final p in theirsItems.sublist(0, k).reversed) {
      final at = mergedPath(identity(th, th.canon.pathOf(p)!));
      if (at != null && ids.contains(at)) {
        anchor = at;
        break;
      }
    }
    final at = anchor == null ? 0 : ids.indexOf(anchor) + 1;
    var path = merged.addListItem(
      listPath,
      sectionId: sectionId ?? _idOfCanonical(item),
    );
    if (at < ids.length) path = merged.moveListItem(o.model, path, at).path;
    _copyItem(src, srcPath ?? th.canon.pathOf(item)!, merged, path, null, refl);
    fromTheirs.add(path);
    return path;
  }

  /// Moves the merged item of base item [item] to the list they moved it
  /// to, as ours holds it: their value changes come with the values.
  void moveToList(String item, String theirsItem) {
    final from = mergedPath(item)!;
    final snapshot = _copyDocument(merged);
    merged.removeListItem(from);
    final to = insertFromTheirs(theirsItem, snapshot, from);
    if (to == null) {
      merged.loadJson(snapshot.toJson());
      return;
    }
    report.moved.add(SpecThreeWayChange(to, null, 'theirs', 'moved'));
  }

  /// Takes the items they added to [list] (canonical).
  void addedItems(String list) {
    if (!inScope(list)) return;
    final theirs = th.items(list);
    if (theirs == null) return;
    final ours = us.items(list);
    for (final item in theirs) {
      final id = _idOfCanonical(item);
      if (b.byId.containsKey(id) || b.canon.pathOf(item) != null) continue;
      final theirSig = _itemSignature(th.doc, th.canon.pathOf(item)!);
      if (ours != null && ours.contains(item)) {
        // Both added an item under this id: alike, it is one item and its
        // values merge; different, the ids collided (numbered per list on
        // two lines) and theirs is added beside ours under a new id.
        if (_itemSignature(us.doc, us.canon.pathOf(item)!) == theirSig) {
          continue;
        }
        final fresh = _freshId(id);
        final at = insertFromTheirs(item, th.doc, null, fresh);
        if (at != null) {
          colliding.add(item);
          renames[id] = fresh;
          report.added.add(SpecThreeWayChange(at, null, 'theirs', 'added'));
          report.renamed.add(SpecThreeWayRename(id, fresh, at));
        }
        continue;
      }
      // Ours added the same item to another list: it is there already. An
      // item of ours elsewhere that only shares the id is another item: a new
      // item cannot have moved.
      final elsewhere = us.byId[id];
      if (elsewhere != null &&
          _itemSignature(us.doc, us.canon.pathOf(elsewhere)!) == theirSig) {
        continue;
      }
      final at = insertFromTheirs(item, th.doc);
      if (at != null) {
        report.added.add(SpecThreeWayChange(at, null, 'theirs', 'added'));
      }
    }
  }

  /// Applies their moves within the base list [list] (canonical).
  void order(String list) {
    if (!inScope(list)) return;
    final listPath = mergedPath(list);
    final baseIds = b.items(list);
    if (listPath == null || baseIds == null) return;
    List<String> kept(_Side s) => [
      for (final i in s.items(list) ?? const <String>[])
        if (baseIds.contains(i)) i,
    ];
    final ok = kept(us), tk = kept(th);
    final keptBase = [
      for (final i in baseIds)
        if (ok.contains(i) && tk.contains(i)) i,
    ];
    final ok2 = [
      for (final i in ok)
        if (keptBase.contains(i)) i,
    ];
    final tk2 = [
      for (final i in tk)
        if (keptBase.contains(i)) i,
    ];
    final movedO = _moved(keptBase, ok2);
    final movedT = _moved(keptBase, tk2);
    for (final id in movedO) {
      if (!movedT.contains(id)) {
        report.moved.add(
          SpecThreeWayChange(mergedPath(id)!, null, 'ours', 'moved'),
        );
      }
    }
    for (final id in tk2) {
      if (!movedT.contains(id)) continue;
      final at = mergedPath(id)!;
      if (movedO.contains(id)) {
        final before = (List<String> l) {
          final k = l.indexOf(id);
          return k == 0 ? null : l[k - 1];
        };
        if (before(ok2) == before(tk2)) {
          report.moved.add(SpecThreeWayChange(at, null, 'both', 'moved'));
          continue;
        }
        append(
          homeOf(at),
          conflict(
            topic: 'Item moved',
            text: at,
            base: 'position ${keptBase.indexOf(id) + 1}',
            ours: 'moved to position ${ok2.indexOf(id) + 1}',
            theirs: 'moved to position ${tk2.indexOf(id) + 1}',
            path: at,
          ),
        );
        continue;
      }
      // Theirs alone moved it: after its predecessor in theirs.
      final k = tk2.indexOf(id);
      final items = merged.listItems(listPath);
      var to = 0;
      for (final p in tk2.sublist(0, k).reversed) {
        final pp = mergedPath(p);
        if (pp != null && pp != at && items.contains(pp)) {
          final without = [...items]..remove(at);
          to = without.indexOf(pp) + 1;
          break;
        }
      }
      merged.moveListItem(o.model, at, to);
      report.moved.add(
        SpecThreeWayChange(mergedPath(id)!, null, 'theirs', 'moved'),
      );
    }
  }

  // -------------------------------------------------------------------------
  // Values.
  // -------------------------------------------------------------------------

  void values() {
    // identity → (kind, field) → value, per side.
    Map<String, String> read(_Side s) {
      final d = s.doc;
      final out = <String, String>{};
      String key(String kind, String path, [String? field]) =>
          '$kind\u0000${identity(s, path)}\u0000${field ?? ''}';
      for (final p in d.contentPaths) {
        out[key('c', p)] = d.content(p)!;
      }
      for (final p in d.formPaths) {
        for (final f in d.formFieldNames(p)) {
          out[key('f', p, f)] = d.formField(p, f)!;
        }
      }
      for (final p in d.headlinePaths) {
        out[key('h', p)] = d.headline(p)!;
      }
      for (final p in d.codeSpecPaths) {
        out[key('s', p)] = d.codeSpec(p)!;
      }
      for (final p in d.unitsPaths) {
        out[key('u', p)] = d.units(p)!;
      }
      for (final p in d.changesPaths) {
        out[key('x', p)] = d.changes(p)!.join(',');
      }
      return out;
    }

    final bv = read(b), ov = read(us), tv = read(th);
    final keys = {...bv.keys, ...ov.keys, ...tv.keys}.toList()..sort();
    String kindOf(String? from, String? to) => from == null
        ? 'added'
        : to == null
        ? 'removed'
        : 'changed';
    for (final k in keys) {
      final parts = k.split('\u0000');
      final kind = parts[0], node = parts[1];
      final field = parts[2].isEmpty ? null : parts[2];
      final rawBase = bv[k];
      var rawOurs = ov[k];
      var rawTheirs = inScope(node) ? tv[k] : rawOurs;
      // An item one side removed and the other kept changed stands as the
      // keeping side holds it; its values are not merged again.
      if (_underAny(node, keptRemovedByThem)) rawTheirs = rawOurs;
      if (_underAny(node, keptRemovedByUs)) rawOurs = rawTheirs;
      // Their item under a colliding id was added under a new one.
      if (_underAny(node, colliding)) rawTheirs = rawOurs;
      if (kind == 'x' && !o.mergeChangeIds) continue;
      // Compared as the view reads them, written as each side holds them.
      String? seen(String? v) =>
          v == null || kind == 'x' || o.view == null ? v : o.view!(v);
      final base = seen(rawBase),
          ours = seen(rawOurs),
          theirs = seen(rawTheirs);
      final label = switch (kind) {
        'h' => 'headline',
        's' => 'codeSpec',
        'u' => 'units',
        'x' => 'changes',
        _ => field,
      };
      final path = mergedPath(node);
      if (path == null) continue;
      if (ours == theirs) {
        if (ours != base) {
          final from =
              _underAny(node, keptRemovedByThem) || _underAny(node, colliding)
              ? 'ours'
              : _underAny(node, keptRemovedByUs)
              ? 'theirs'
              : 'both';
          report.merged.add(
            SpecThreeWayChange(path, label, from, kindOf(base, ours)),
          );
        }
        continue;
      }
      if (theirs == base) {
        report.merged.add(
          SpecThreeWayChange(path, label, 'ours', kindOf(base, ours)),
        );
        continue;
      }
      if (kind == 'x') {
        mergeChanges(path, base, ours, theirs);
        continue;
      }
      // A derived value both sides changed (the header from the newest
      // revision entry) is no conflict: ours stands, and `deriveFields`
      // recomputes it from the merged sources.
      if (kind == 'f' && ours != base && _isDerived(path, field!)) {
        report.merged.add(
          SpecThreeWayChange(path, label, 'ours', kindOf(base, ours)),
        );
        continue;
      }
      if (ours == base) {
        put(kind, path, field, rawTheirs);
        report.merged.add(
          SpecThreeWayChange(path, label, 'theirs', kindOf(base, theirs)),
        );
        continue;
      }
      // Both changed, differently: the base (or ours) stays, and a block.
      put(kind, path, field, o.conflictKeepsOurs ? rawOurs : rawBase);
      switch (kind) {
        case 'c':
          mergeContent(path, rawBase ?? '', rawOurs ?? '', rawTheirs ?? '');
        case 'f':
          append(
            path,
            conflict(
              topic: _isText(refl, path, field)
                  ? 'Conflicting changes'
                  : 'Value changed',
              text: '$path $field',
              base: base ?? '',
              ours: ours ?? '',
              theirs: theirs ?? '',
              path: path,
              field: field,
            ),
          );
        case 'h':
          append(
            homeOf(path),
            conflict(
              topic: 'Headline changed',
              text: path,
              base: base ?? '',
              ours: ours ?? '',
              theirs: theirs ?? '',
              path: path,
              field: 'headline',
            ),
          );
        default:
          append(
            homeOf(path),
            conflict(
              topic: 'Value changed',
              text: '$path $label',
              base: base ?? '',
              ours: ours ?? '',
              theirs: theirs ?? '',
              path: path,
              field: label,
            ),
          );
      }
    }
  }

  /// Whether [field] of the form at [path] is derived (`Field.derivedFrom`).
  bool _isDerived(String path, String field) {
    final spec = refl.resolve(path)?.field?.formFields;
    if (spec == null) return false;
    for (final f in spec) {
      if (f.name == field) return f.derivedFrom != null;
    }
    return false;
  }

  /// A new id for their item that collided with ours on [id]: the same stem,
  /// numbered above every id of that stem in the merged document and in
  /// theirs (`RQTSC-TEST-LX5` → `RQTSC-TEST-LX7`).
  String _freshId(String id) {
    final stem = RegExp(r'^(.*?)(\d*)$').firstMatch(id)!.group(1)!;
    var top = 0;
    final pattern = RegExp('^${RegExp.escape(stem)}(\\d+)\$');
    for (final d in [merged, th.doc, b.doc]) {
      final side = _Side(d, refl);
      for (final l in d.listPaths) {
        for (final i in d.listItems(l)) {
          final m = pattern.firstMatch(side.canon.idOf(i));
          if (m != null) top = math.max(top, int.parse(m.group(1)!));
        }
      }
    }
    for (final used in renames.values) {
      final m = pattern.firstMatch(used);
      if (m != null) top = math.max(top, int.parse(m.group(1)!));
    }
    return '$stem${top + 1}';
  }

  /// Carries [renames] into the values of the items taken from them: an id
  /// they gave a new one is named by its new id where their items name it.
  void applyRenames() {
    if (renames.isEmpty) return;
    final ids = renames.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final token = RegExp(
      '(?<![A-Za-z0-9_-])(${ids.map(RegExp.escape).join('|')})'
      '(?![A-Za-z0-9_-])',
    );
    String rename(String v) =>
        v.replaceAllMapped(token, (m) => renames[m.group(1)]!);
    bool taken(String p) => fromTheirs.any((t) => p == t || _under(p, t));
    for (final p in [...merged.contentPaths]) {
      if (!taken(p)) continue;
      final v = merged.content(p)!;
      final r = rename(v);
      if (r != v) merged.setContent(p, r);
    }
    for (final p in [...merged.formPaths]) {
      if (!taken(p)) continue;
      for (final f in [...merged.formFieldNames(p)]) {
        final v = merged.formField(p, f)!;
        final r = rename(v);
        if (r != v) merged.setFormField(p, f, r);
      }
    }
  }

  void put(String kind, String path, String? field, String? value) {
    final v = value ?? '';
    switch (kind) {
      case 'c':
        merged.setContent(path, v);
      case 'f':
        merged.setFormField(path, field!, v);
      case 'h':
        merged.setHeadline(path, v);
      case 's':
        merged.setCodeSpec(path, v);
      case 'u':
        merged.setUnits(path, v);
    }
  }

  /// Heading change ids, merged as sets: an id one side removed is removed,
  /// an id one side added is added.
  void mergeChanges(String path, String? base, String? ours, String? theirs) {
    List<String> split(String? v) =>
        v == null || v.isEmpty ? const [] : v.split(',');
    final b0 = split(base), o0 = split(ours), t0 = split(theirs);
    final out = [
      for (final x in o0)
        if (!b0.contains(x) || t0.contains(x)) x,
      for (final x in t0)
        if (!b0.contains(x) && !o0.contains(x)) x,
    ];
    merged.setChanges(path, out);
    report.merged.add(SpecThreeWayChange(path, 'changes', 'both', 'changed'));
  }

  /// A content value both sides changed: an embedded value as data, a typed
  /// leaf as a value, a text paragraph by paragraph.
  void mergeContent(String path, String base, String ours, String theirs) {
    final def = specEmbeddedContentAt(o.model, path);
    if (def != null && mergeEmbedded(path, def, base, ours, theirs)) return;
    if (!_isText(refl, path, null)) {
      append(
        outsideOf(path),
        conflict(
          topic: 'Value changed',
          text: path,
          base: base,
          ours: ours,
          theirs: theirs,
          path: path,
        ),
      );
      return;
    }
    String seen(String v) => o.view == null ? v : o.view!(v);
    List<String> units(String v) => [for (final p in reviewPieces(v)) p.text];
    final bu = units(seen(base)),
        ou = units(seen(ours)),
        tu = units(seen(theirs));
    final rb = units(base), ro = units(ours), rt = units(theirs);
    final aligned =
        rb.length == bu.length &&
        ro.length == ou.length &&
        rt.length == tu.length;
    if (!aligned || bu.length != ou.length || bu.length != tu.length) {
      final kept = o.conflictKeepsOurs ? ours : base;
      merged.setContent(
        path,
        [
          if (kept.isNotEmpty) kept,
          conflict(
            topic: 'Conflicting changes',
            text: path,
            base: base,
            ours: ours,
            theirs: theirs,
            path: path,
          ),
        ].join('\n\n'),
      );
      return;
    }
    final out = <String>[];
    for (var u = 0; u < bu.length; u++) {
      if (ou[u] == tu[u] || tu[u] == bu[u]) {
        out.add(ro[u]);
      } else if (ou[u] == bu[u]) {
        out.add(rt[u]);
      } else {
        out
          ..add(o.conflictKeepsOurs ? ro[u] : rb[u])
          ..add(
            conflict(
              topic: 'Conflicting changes',
              text: '$path, paragraph $u',
              base: rb[u],
              ours: ro[u],
              theirs: rt[u],
              path: path,
              paragraph: u,
            ),
          );
      }
    }
    merged.setContent(path, out.join('\n\n'));
    report.merged.add(SpecThreeWayChange(path, null, 'both', 'changed'));
  }

  /// An embedded value both sides changed, merged as data; false when one
  /// of the three does not read as YAML.
  bool mergeEmbedded(
    String path,
    SpecEmbeddedContent def,
    String base,
    String ours,
    String theirs,
  ) {
    Object? data(String raw) {
      final v = o.view == null ? raw : o.view!(raw);
      if (v.isEmpty) return null;
      if (isEmbeddedRenditionText(v)) return _unread;
      final p = parseEmbeddedYaml(v);
      return p.ok ? p.value : _unread;
    }

    final bd = data(base), od = data(ours), td = data(theirs);
    if (identical(bd, _unread) ||
        identical(od, _unread) ||
        identical(td, _unread)) {
      return false;
    }
    final places = <String>[];
    final withBase = _mergeData(bd, od, td, def.itemKey, '', places, 'base');
    String text(Object? v) {
      if (v == null) return '';
      final yaml = writeEmbeddedYaml(v).trimRight();
      return embeddedCanonicalText(o.model, path, yaml) ?? yaml;
    }

    if (places.isEmpty) {
      merged.setContent(path, text(withBase));
      report.merged.add(SpecThreeWayChange(path, null, 'both', 'changed'));
      return true;
    }
    final withOurs = _mergeData(bd, od, td, def.itemKey, '', [], 'ours');
    final withTheirs = _mergeData(bd, od, td, def.itemKey, '', [], 'theirs');
    // The YAML holds no block: the value keeps the base's places (or ours),
    // and the block, at the nearest ancestor's content, names the value, so
    // its decision writes the chosen whole value back.
    merged.setContent(path, o.conflictKeepsOurs ? ours : text(withBase));
    append(
      outsideOf(path),
      conflict(
        topic: 'Conflicting changes',
        text: path,
        base: text(withBase),
        ours: text(withOurs),
        theirs: text(withTheirs),
        path: path,
      ),
    );
    return true;
  }
}

/// A value that does not read.
const Object _unread = Object();

/// [ours] and [theirs] (JSON data) merged against [base]: a keyed list's
/// entries by [itemKey], a mapping's entries by key, any other value whole.
/// A place both changed differently takes [prefer]'s value (`base`, `ours`
/// or `theirs`) and is added to [places] as its pointer.
Object? _mergeData(
  Object? base,
  Object? ours,
  Object? theirs,
  String? itemKey,
  String at,
  List<String> places,
  String prefer,
) {
  String j(Object? v) => jsonEncode(v);
  if (j(ours) == j(theirs) || j(theirs) == j(base)) return ours;
  if (j(ours) == j(base)) return theirs;
  if (ours is Map && theirs is Map && (base == null || base is Map)) {
    final b = (base as Map?) ?? const {};
    final out = <String, Object?>{};
    final keys = <Object?>{...ours.keys, ...theirs.keys};
    for (final k in keys) {
      final inO = ours.containsKey(k), inT = theirs.containsKey(k);
      final v = _mergeData(
        b[k],
        inO ? ours[k] : null,
        inT ? theirs[k] : null,
        null,
        '$at/$k',
        places,
        prefer,
      );
      final removed =
          (!inO && b.containsKey(k) && j(theirs[k]) == j(b[k])) ||
          (!inT && b.containsKey(k) && j(ours[k]) == j(b[k]));
      if (!removed && v != null) out['$k'] = v;
    }
    return out;
  }
  if (itemKey != null &&
      ours is List &&
      theirs is List &&
      (base == null || base is List)) {
    String? keyOf(Object? e) =>
        e is Map && e.containsKey(itemKey) ? '${e[itemKey]}' : null;
    Map<String, Object?> byKey(List l) => {
      for (final e in l)
        if (keyOf(e) != null) keyOf(e)!: e,
    };
    if (<List>[
      ours,
      theirs,
      if (base is List) base,
    ].any((l) => l.any((e) => keyOf(e) == null))) {
      places.add(at);
      return switch (prefer) {
        'ours' => ours,
        'theirs' => theirs,
        _ => base,
      };
    }
    final b = byKey((base as List?) ?? const []);
    final o = byKey(ours), t = byKey(theirs);
    final out = <Object?>[];
    final order = [
      ...o.keys,
      for (final k in t.keys)
        if (!o.containsKey(k)) k,
    ];
    for (final k in order) {
      final inO = o.containsKey(k),
          inT = t.containsKey(k),
          inB = b.containsKey(k);
      if (inB && !inO && j(t[k]) == j(b[k])) continue;
      if (inB && !inT && j(o[k]) == j(b[k])) continue;
      if (inB && (!inO || !inT)) {
        // Removed on one side, changed on the other.
        places.add('$at/$k');
        final v = switch (prefer) {
          'ours' => o[k],
          'theirs' => t[k],
          _ => b[k],
        };
        if (v != null) out.add(v);
        continue;
      }
      out.add(_mergeData(b[k], o[k], t[k], null, '$at/$k', places, prefer));
    }
    return out;
  }
  places.add(at);
  return switch (prefer) {
    'ours' => ours,
    'theirs' => theirs,
    _ => base,
  };
}

/// The highest `X-<n>` of the conflict blocks [doc] holds already.
int _highestConflictId(SpecDocument doc) {
  var n = 0;
  final ids = RegExp(r'\*\*X-([0-9]+)');
  for (final v in [for (final p in doc.contentPaths) doc.content(p)!]) {
    for (final m in ids.allMatches(v)) {
      final k = int.parse(m.group(1)!);
      if (k > n) n = k;
    }
  }
  return n;
}
