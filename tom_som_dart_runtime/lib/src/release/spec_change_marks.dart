/// The write path of a release in work (SOM §11.9.3, *Release change marks*;
/// SOM §11.2, the heading change ids `changes`): once a release is in work,
/// every change a writer makes to its documents is a release change mark
/// naming its change items, and the section a changed value belongs to
/// accumulates the items in its heading change ids.
///
/// [SpecChangeWriter] is the one API every writer goes through: the editor
/// (`SpecEditor` with `changes`), the review operations' marked writes
/// ([SpecReviewAnnotations] with `changeWriter`), and the document-set
/// operations (`backfill`, `prefill`, `deriveFields`, `renameId`), the
/// answer import and the strip merge, which run plain on the release's view
/// of a document ([SpecChangeWriter.releaseView]) and hand the result to
/// [SpecChangeWriter.adopt]. [specChangeMode] says, from the release
/// document `PRM`, whether a write is marked at all.
library;

import '../spec_document.dart';
import '../spec_document_set.dart';
import '../spec_embedded.dart';
import '../spec_json_schema.dart';
import '../spec_list_order.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_review_annotations.dart';
import '../spec_value_markdown.dart';
import 'spec_change_items.dart';
import 'spec_release.dart';

/// Why a write of a release is refused.
enum SpecChangeRefusalCode {
  /// The release is `released` or `withdrawn`: its folder is closed to
  /// writes unless the caller passes `allowReleased`.
  releasedFolder,

  /// The release is in work and marks its changes, but the write names no
  /// change item: an unattributed change is never written.
  noActiveChangeItems,

  /// A change item of the write is neither `CHI-ITEM-<n>` nor
  /// `<version>:CHI-ITEM-<n>`, or is named twice.
  changeItemInvalid,

  /// The write would change a passage a reviewer's proposal (a review mark
  /// without a token) holds, so the proposal could not stay a mark of its
  /// own (SOM §11.9.3).
  reviewMarkInTheWay,
}

/// A write of a release refused; nothing was written.
class SpecChangeRefusal implements Exception {
  /// Why.
  final SpecChangeRefusalCode code;

  /// The value's path, when one value is concerned.
  final String? path;

  /// The value's form field (`@headline` for a headline), or null.
  final String? field;

  /// What happened, in words.
  final String message;

  /// Creates a refusal.
  const SpecChangeRefusal(this.code, this.message, {this.path, this.field});

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'path': path,
    'field': field,
    'message': message,
  };

  @override
  String toString() => 'SpecChangeRefusal(${code.name}): $message';
}

/// Whether the writes of a release are marked ([specChangeMode]).
enum SpecChangeMode {
  /// Values are written as given: no release, a release not in work, the
  /// initial development, a release without a change set, or a released one
  /// written with `allowReleased`.
  plain,

  /// Values are written as release change marks naming the context's change
  /// items, and the sections changed accumulate them in their heading change
  /// ids.
  marked,
}

/// Whether the writes in the release [release] are marked (SOM §11.9.3,
/// *Where release change marks are written*):
///
/// - no release ([release] null) → [SpecChangeMode.plain];
/// - status `released` or `withdrawn` → refused
///   ([SpecChangeRefusalCode.releasedFolder]) unless [allowReleased], then
///   plain;
/// - status `inWork`, kind not `initial`, and a change set with an item →
///   [SpecChangeMode.marked];
/// - anything else (planned, the initial development, no change set) →
///   plain.
SpecChangeMode specChangeMode(
  SpecRelease? release, {
  bool allowReleased = false,
}) {
  if (release == null) return SpecChangeMode.plain;
  final status = release.release.status;
  if (status == 'released' || status == 'withdrawn') {
    if (allowReleased) return SpecChangeMode.plain;
    throw SpecChangeRefusal(
      SpecChangeRefusalCode.releasedFolder,
      'the release ${release.label} is $status: its documents are not '
      'written (pass allowReleased to write them anyway)',
    );
  }
  if (status == 'inWork' &&
      release.release.kind != 'initial' &&
      release.changeItems.isNotEmpty) {
    return SpecChangeMode.marked;
  }
  return SpecChangeMode.plain;
}

/// The release the release document [prm] of [model] records, read on its
/// own ([SpecRelease.read] of a set holding only it); null when [prm] is no
/// `PRM`.
SpecRelease? specReleaseOfPrm(SpecModel model, SpecDocument prm) =>
    SpecRelease.read(SpecDocumentSet(model, {'prm.tomspecs.yaml': prm}));

/// What a release write is attributed to: the active change items, and the
/// author and time of its attribution tokens.
class SpecChangeContext {
  /// The change items a write serves, `CHI-ITEM-<n>` or
  /// `<version>:CHI-ITEM-<n>`, in order.
  final List<String> changeItems;

  /// The review member the marks are attributed to (`{@author …}`), or null.
  final String? author;

  /// The change time the marks record (`2026-12-05T10:00+01:00`), or null
  /// for the time the writer is made.
  final String? at;

  /// Creates a context.
  const SpecChangeContext(this.changeItems, {this.author, this.at});

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'changeItems': changeItems,
    'author': author,
    'at': at,
  };
}

/// The section the value at [valuePath] belongs to (SOM §11.2: the heading
/// whose change ids its changes add to): a body (`…/content`, text or form)
/// belongs to its parent; any other value — a named content or scalar
/// member, a scalar list item, a headline's section — is a section of its
/// own.
String specChangeSectionOf(String valuePath) {
  final slash = valuePath.lastIndexOf('/');
  if (slash > 0 && valuePath.substring(slash + 1) == 'content') {
    return valuePath.substring(0, slash);
  }
  return valuePath;
}

final RegExp _itemPath = RegExp(r'^(.*)-([0-9]+)$');

/// The list an item path `<list>-<n>` belongs to, or null.
String? _listOf(String itemPath) => _itemPath.firstMatch(itemPath)?.group(1);

bool _isUnder(String path, String prefix) =>
    path == prefix || path.startsWith('$prefix/');

/// The one write path of a release in work: every value it writes is marked
/// against the value's round original with the context's change items
/// ([changeMarkText]), and every section it changes accumulates the items in
/// its heading change ids, the section a value belongs to and no parent
/// ([specChangeSectionOf]).
///
/// Structural writes: a new list item gets the items in its own heading's
/// change ids and its values are written plain; a removed list item puts
/// them on the heading of its list (the section holding the items); a moved
/// item keeps its ids and gets the items; a renamed item keeps its ids and
/// gets the items (the rename is a change of its item).
class SpecChangeWriter {
  /// The document written.
  final SpecDocument document;

  /// The change items, author and time the writes are attributed to.
  final SpecChangeContext context;

  /// The model, for the embedded members (SOM §11.3 rule 7); without it an
  /// embedded member is written as text.
  final SpecModel? model;

  /// Where the embedded members' schemas are found (default: the bundled
  /// copies).
  final SpecSchemaResolver? schemas;

  /// The change time every mark of this writer records.
  final String changedAt;

  final Set<String> _added = {};

  /// A writer for [document] attributing its writes to [context]. Refused
  /// ([SpecChangeRefusal]) when the context names no change item
  /// (`noActiveChangeItems`) or an item that is not one or twice
  /// (`changeItemInvalid`); an author that is not a member id is an
  /// [ArgumentError], a time that is not a change time a
  /// [SpecReviewAnnotationError].
  SpecChangeWriter(
    this.document,
    this.context, {
    this.model,
    this.schemas,
    String Function()? clock,
  }) : changedAt = context.at != null
           ? normalizeReviewTime(context.at!)
           : (clock?.call() ?? systemReviewTime()) {
    if (context.changeItems.isEmpty) {
      throw const SpecChangeRefusal(
        SpecChangeRefusalCode.noActiveChangeItems,
        'the release marks its changes, and the write names no change item',
      );
    }
    final problem = changesProblem(context.changeItems);
    if (problem != null) {
      throw SpecChangeRefusal(
        SpecChangeRefusalCode.changeItemInvalid,
        'the change items of the write are not a list of change items: '
        '$problem',
      );
    }
    final author = context.author;
    if (author != null && !isReviewMemberId(author)) {
      throw ArgumentError.value(author, 'author', 'is not a member id');
    }
  }

  /// The writer for [document] in [release]: null when its writes are plain
  /// ([specChangeMode]), else a writer for [context]. Refused like
  /// [specChangeMode] (`releasedFolder`), and with `noActiveChangeItems`
  /// when the release marks its writes and [context] is null.
  static SpecChangeWriter? forRelease(
    SpecDocument document,
    SpecRelease? release,
    SpecChangeContext? context, {
    bool allowReleased = false,
    SpecModel? model,
    SpecSchemaResolver? schemas,
  }) {
    if (specChangeMode(release, allowReleased: allowReleased) ==
        SpecChangeMode.plain) {
      return null;
    }
    if (context == null) {
      throw SpecChangeRefusal(
        SpecChangeRefusalCode.noActiveChangeItems,
        'the release ${release!.label} is in work and marks its changes; '
        'name the change items the write serves',
      );
    }
    return SpecChangeWriter(document, context, model: model, schemas: schemas);
  }

  // --- the heading change ids --------------------------------------------

  /// Adds the context's change items to the heading change ids of the
  /// section [sectionPath] (SOM §11.2): first-written order, no item twice.
  void recordChange(String sectionPath) {
    final ids = [...?document.changes(sectionPath)];
    var grew = false;
    for (final item in context.changeItems) {
      if (!ids.contains(item)) {
        ids.add(item);
        grew = true;
      }
    }
    if (grew) document.setChanges(sectionPath, ids);
  }

  bool _isNew(String path) => _added.any((a) => _isUnder(path, a));

  bool _isEmbedded(String path, String? field) =>
      field == null &&
      model != null &&
      specEmbeddedContentAt(model!, path) != null;

  // --- values -------------------------------------------------------------

  String _get(String path, String? field) =>
      (field == kSpecHeadlineField
          ? document.headline(path)
          : field == null
          ? document.content(path)
          : document.formField(path, field)) ??
      '';

  void _set(String path, String? field, String value) {
    if (field == kSpecHeadlineField) {
      document.setHeadline(path, value);
    } else if (field == null) {
      document.setContent(path, value);
    } else {
      document.setFormField(path, field, value);
    }
  }

  /// The section a value at [path] / [field] belongs to: a headline's is its
  /// own section.
  static String sectionOf(String path, String? field) =>
      field == kSpecHeadlineField ? path : specChangeSectionOf(path);

  /// The model's reflection, for [specValueIsMarkdown]; null without a model.
  late final SpecReflection? _reflection = model == null
      ? null
      : SpecReflection(model!);

  /// Whether the value at [path] / [field] is Markdown whose canonical form
  /// is compared (SOM §11.3, *Markdown inside a value*); never without a
  /// model.
  bool _isMarkdown(String path, String? field) {
    final r = _reflection;
    return r != null && specValueIsMarkdown(r, path, field);
  }

  SpecChangeMarkedText _mark(
    String path,
    String? field,
    String current,
    String text,
  ) {
    final r = changeMarkText(
      current,
      text,
      changeItems: context.changeItems,
      author: context.author,
      changedAt: changedAt,
      canonical: _isMarkdown(path, field),
    );
    if (r.refused) {
      throw SpecChangeRefusal(
        SpecChangeRefusalCode.reviewMarkInTheWay,
        'the change at $path${field == null ? '' : ' / $field'} touches the '
        'proposal ${r.refusedMark}; decide it first, or change the text '
        'beside it',
        path: path,
        field: field,
      );
    }
    return r;
  }

  /// Writes [text] at [path] / [field] (null: content; [kSpecHeadlineField]:
  /// the headline) as release change marks against the value's round
  /// original, and adds the items to its section's heading change ids when
  /// it changed. A value under a list item this writer added is written
  /// plain. An embedded member (with [model]) is read as YAML and written
  /// through [setEmbedded].
  SpecChangeMarkedText setValue(String path, String? field, String text) {
    final current = _get(path, field);
    if (_isNew(path)) {
      _set(path, field, text);
      return SpecChangeMarkedText(
        _get(path, field),
        exact: true,
        changed: current != text,
      );
    }
    if (_isEmbedded(path, field) && text.isNotEmpty) {
      final parsed = parseEmbeddedYaml(text);
      if (parsed.ok) {
        setEmbedded(path, parsed.value);
        final now = _get(path, field);
        return SpecChangeMarkedText(now, exact: true, changed: now != current);
      }
    }
    final r = _mark(path, field, current, text);
    if (r.changed) {
      _set(path, field, r.text);
      recordChange(sectionOf(path, field));
    }
    return r;
  }

  /// [setValue] for the content at [path].
  SpecChangeMarkedText setContent(String path, String text) =>
      setValue(path, null, text);

  /// [setValue] for the form field [field] of the form at [path].
  SpecChangeMarkedText setFormField(String path, String field, String text) =>
      setValue(path, field, text);

  /// [setValue] for the headline of the section at [path].
  SpecChangeMarkedText setHeadline(String path, String text) =>
      setValue(path, kSpecHeadlineField, text);

  /// Marks the value at [path] / [field], already written, as a change
  /// against [earlier] (its round original): the value is read clean
  /// (release change marks accepted, proposals rejected) and marked against
  /// [earlier] like [setValue].
  SpecChangeMarkedText markAgainst(String path, String? field, String earlier) {
    final current = _get(path, field);
    final clean = releaseCleanText(current);
    final r = _mark(path, field, earlier, clean);
    // No change: the value is its clean text — the earlier text itself, or,
    // for a Markdown value that only differs from it in form, the text as
    // written.
    final text = r.changed ? r.text : clean;
    if (text != current) {
      _set(path, field, text);
      recordChange(sectionOf(path, field));
    }
    return SpecChangeMarkedText(text, exact: r.exact, changed: text != current);
  }

  // --- embedded members ---------------------------------------------------

  /// Writes [value] (the JSON data model) at the embedded member [path]
  /// (SOM §11.3 rule 7) as [SpecDocumentEmbedded.setEmbedded] does, with the
  /// changes to its prose strings — a string whose schema declares
  /// `contentMediaType: text/markdown` ([kSpecProseMediaType], TD-20) —
  /// written as release change marks inside the string; every other changed
  /// key is written as given and recorded only through the heading change
  /// ids of the embedded member's section. Entries of the list are matched by
  /// the member's item key (else by position), keys by name; a new entry is
  /// written plain. Needs [model].
  void setEmbedded(String path, Object? value) {
    final m = model;
    if (m == null) {
      throw StateError('the change writer needs the model for $path');
    }
    final def = specEmbeddedContentAt(m, path);
    final current = document.content(path) ?? '';
    final json = toEmbeddedJson(value);
    if (_isNew(path) || def == null) {
      document.setEmbedded(path, json, model: m, schemas: schemas);
      return;
    }
    Object? old;
    if (current.isNotEmpty && !isEmbeddedRenditionText(current)) {
      final parsed = parseEmbeddedYaml(current);
      if (parsed.ok) old = parsed.value;
    }
    final view = embeddedSchemaView(def, schemas ?? SpecSchemaResolver());
    final merged = old == null
        ? json
        : _mergeEmbedded(path, old, json, view, itemKey: def.itemKey);
    document.setEmbedded(path, merged, model: m, schemas: schemas);
    if ((document.content(path) ?? '') != current) {
      recordChange(specChangeSectionOf(path));
    }
  }

  Object? _mergeEmbedded(
    String path,
    Object? old,
    Object? neu,
    SpecSchemaView? view, {
    String? itemKey,
  }) {
    if (neu is String) {
      if (view != null && view.isProse && (old is String || old == null)) {
        return _mark(path, null, (old as String?) ?? '', neu).text;
      }
      return neu;
    }
    if (neu is Map) {
      if (old is! Map) return neu;
      return {
        for (final MapEntry(:key, :value) in neu.entries)
          '$key': _mergeEmbedded(path, old['$key'], value, view?.child('$key')),
      };
    }
    if (neu is List) {
      if (old is! List) return neu;
      final items = view?.items;
      return [
        for (var i = 0; i < neu.length; i++)
          () {
            final item = neu[i];
            Object? match;
            if (itemKey != null && item is Map && item.containsKey(itemKey)) {
              for (final o in old) {
                if (o is Map && '${o[itemKey]}' == '${item[itemKey]}') {
                  match = o;
                  break;
                }
              }
            } else if (itemKey == null && i < old.length) {
              match = old[i];
            }
            return match == null
                ? item
                : _mergeEmbedded(path, match, item, items);
          }(),
      ];
    }
    return neu;
  }

  // --- structure ----------------------------------------------------------

  /// Adds an item to the list at [listPath] ([SpecDocument.addListItem]):
  /// the item gets the change items in its own heading's change ids, and the
  /// values written under it afterwards are plain.
  String addListItem(String listPath, {String? sectionId}) {
    final item = document.addListItem(listPath, sectionId: sectionId);
    _added.add(item);
    recordChange(item);
    return item;
  }

  /// Removes the list item at [itemPath] ([SpecDocument.removeListItem]):
  /// its list's heading gets the change items, unless the list itself lies
  /// under an item this writer added.
  bool removeListItem(String itemPath) {
    final list = _listOf(itemPath);
    final ok = document.removeListItem(itemPath);
    if (!ok) return false;
    _added.removeWhere((a) => _isUnder(a, itemPath));
    if (list != null && !_isNew(list)) recordChange(list);
    return true;
  }

  /// Moves the list item at [itemPath] ([SpecDocument.moveListItem]): it
  /// keeps its heading change ids and gets the change items.
  SpecListItemMove moveListItem(
    SpecModel model,
    String itemPath,
    int toIndex, {
    String? toList,
  }) {
    final move = document.moveListItem(
      model,
      itemPath,
      toIndex,
      toList: toList,
    );
    final added = [..._added];
    _added
      ..clear()
      ..addAll([for (final a in added) specRenamedPath(move.renamed, a)]);
    if (!_isNew(move.path)) recordChange(move.path);
    return move;
  }

  /// Renames the list item at [itemPath] to [sectionId]
  /// ([SpecDocument.setItemSectionId]): it keeps its heading change ids and
  /// gets the change items.
  void setItemSectionId(String itemPath, String sectionId) {
    final before = document.itemSectionId(itemPath);
    document.setItemSectionId(itemPath, sectionId);
    if (before != sectionId && !_isNew(itemPath)) recordChange(itemPath);
  }

  /// Clears the section at [path]: every list item beneath it removed
  /// ([removeListItem]), every value beneath it written empty as a deletion
  /// ([setValue]), its `codeSpec` and `units` cleared with the change items
  /// on their sections. The heading change ids stay (SOM §11.2: they stay
  /// for the whole release). All or nothing: refused
  /// ([SpecChangeRefusal]), nothing is cleared.
  void clearSection(String path) {
    final before = document.captureState();
    final added = {..._added};
    try {
      _clearSection(path);
    } on SpecChangeRefusal {
      // All or nothing: the document as it was.
      document.restoreState(before);
      _added
        ..clear()
        ..addAll(added);
      rethrow;
    }
  }

  void _clearSection(String path) {
    final lists = [
      for (final l in document.listPaths)
        if (_isUnder(l, path)) l,
    ]..sort((a, b) => a.length.compareTo(b.length));
    for (final list in lists) {
      for (final item in document.listItems(list)) {
        removeListItem(item);
      }
    }
    for (final p in [...document.contentPaths]..sort()) {
      if (_isUnder(p, path)) setValue(p, null, '');
    }
    for (final p in [...document.formPaths]..sort()) {
      if (!_isUnder(p, path)) continue;
      for (final f in [...document.formFieldNames(p)]..sort()) {
        setValue(p, f, '');
      }
    }
    for (final p in [...document.headlinePaths]..sort()) {
      if (_isUnder(p, path)) setValue(p, kSpecHeadlineField, '');
    }
    for (final p in [...document.codeSpecPaths]..sort()) {
      if (!_isUnder(p, path)) continue;
      document.setCodeSpec(p, '');
      if (!_isNew(p)) recordChange(p);
    }
    for (final p in [...document.unitsPaths]..sort()) {
      if (!_isUnder(p, path)) continue;
      document.setUnits(p, '');
      if (!_isNew(p)) recordChange(p);
    }
  }

  // --- whole documents ----------------------------------------------------

  /// A copy of [document] as the release has it so far: every release
  /// change mark accepted, in content, form fields and headlines; the review
  /// marks left as written. An embedded member of [model] is written
  /// canonically again ([embeddedCanonicalText]). What an operation that
  /// does not know release change marks runs on before its result is
  /// [adopt]ed.
  static SpecDocument releaseView(
    SpecDocument document, {
    SpecModel? model,
    SpecSchemaResolver? schemas,
  }) {
    final view = SpecDocument()..loadJson(document.toJson());
    for (final p in [...view.contentPaths]) {
      final v = view.content(p)!;
      if (!hasReleaseChangeMarks(v)) continue;
      var t = acceptReleaseChangesText(v);
      if (model != null) {
        t = embeddedCanonicalText(model, p, t, schemas: schemas) ?? t;
      }
      view.setContent(p, t);
    }
    for (final p in [...view.formPaths]) {
      for (final f in [...view.formFieldNames(p)]) {
        final v = view.formField(p, f)!;
        if (hasReleaseChangeMarks(v)) {
          view.setFormField(p, f, acceptReleaseChangesText(v));
        }
      }
    }
    for (final p in [...view.headlinePaths]) {
      final v = view.headline(p)!;
      if (hasReleaseChangeMarks(v)) {
        view.setHeadline(p, acceptReleaseChangesText(v));
      }
    }
    return view;
  }

  /// Writes [after] — what an operation made of [view], this document's
  /// [releaseView] as it was before the operation — into [document] as
  /// release change marks. [renamed] maps the item paths the operation
  /// renumbered, old → new (as `deriveFields` answers them).
  ///
  /// The document takes [after]'s structure. A value [after] holds as
  /// [view] did keeps the document's text, marks included; a changed one is
  /// marked against the document's ([setValue]); a value cleared under a
  /// surviving section is marked deleted. An item [after] adds gets the
  /// items in its own heading change ids and its values plain; an item it
  /// removes puts them on its list's heading; an item whose stored section
  /// id changed, and a section whose `codeSpec` or `units` changed, get them
  /// too. A [view] holding nothing (a new document) is written plain, its
  /// roots getting the items. All or nothing: a value that cannot be written
  /// ([SpecChangeRefusal], `reviewMarkInTheWay`) leaves the document as it
  /// was.
  void adopt(
    SpecDocument after, {
    required SpecDocument view,
    Map<String, String> renamed = const {},
  }) {
    final original = SpecDocument()..loadJson(document.toJson());
    // new path → old path, and back: [renamed], then the items matched by
    // their stored section ids, outer lists first, so an inner list's old
    // path follows its item's.
    final inverse = {for (final e in renamed.entries) e.value: e.key};
    final forward = {...renamed};
    String oldOf(String p) => specRenamedPath(inverse, p);
    String newOf(String p) => specRenamedPath(forward, p);
    final fresh = view.isEmpty;

    // The items after keeps (by their old paths) and the ones it adds: an
    // item with a stored id is the old item of that id in its list; any
    // other is the old item at its path, unless that one went to another.
    final kept = <String>{};
    final added = <String>[];
    final renamedIds = <String>[];
    final lists = [...after.listPaths]
      ..sort((a, b) {
        final d = '/'.allMatches(a).length - '/'.allMatches(b).length;
        return d != 0 ? d : a.compareTo(b);
      });
    for (final list in lists) {
      final oldItems = view.listItems(oldOf(list));
      final byId = <String, String>{
        for (final o in oldItems)
          if (view.itemSectionId(o) case final id?) id: o,
      };
      final items = after.listItems(list);
      final match = <String, String>{};
      final claimed = <String>{};
      for (final item in items) {
        final id = after.itemSectionId(item);
        final o = id == null ? null : byId[id];
        if (o != null && claimed.add(o)) match[item] = o;
      }
      for (final item in items) {
        if (match.containsKey(item)) continue;
        final o = oldOf(item);
        if (oldItems.contains(o) && claimed.add(o)) match[item] = o;
      }
      for (final item in items) {
        final o = match[item];
        if (o == null) {
          added.add(item);
          continue;
        }
        kept.add(o);
        if (o != oldOf(item)) {
          inverse[item] = o;
          forward[o] = item;
        }
        if (after.itemSectionId(item) != view.itemSectionId(o)) {
          renamedIds.add(item);
        }
      }
    }
    bool isNewHere(String p) => fresh || added.any((a) => _isUnder(p, a));
    // Whether every item an old path lies under survives.
    bool liveOld(String old) {
      final segments = old.split('/');
      var prefix = '';
      for (final s in segments) {
        prefix = prefix.isEmpty ? s : '$prefix/$s';
        final list = _listOf(prefix);
        if (list != null &&
            view.listItems(list).contains(prefix) &&
            !kept.contains(prefix)) {
          return false;
        }
      }
      return true;
    }

    final binding = document.embeddedBinding;
    document.embeddedBinding = null;
    document.loadJson(after.toJson());
    final changedSections = <String>[];
    try {
      void value(String p, String? field, String a, String v, String o) {
        if (isNewHere(p)) return;
        if (a == v) {
          _set(p, field, o);
          return;
        }
        if (field == null && _isEmbedded(p, field) && a.isNotEmpty) {
          final oldParsed = o.isEmpty ? null : parseEmbeddedYaml(o);
          final newParsed = parseEmbeddedYaml(a);
          final def = specEmbeddedContentAt(model!, p)!;
          if (newParsed.ok && (oldParsed == null || oldParsed.ok)) {
            final merged = oldParsed == null
                ? newParsed.value
                : _mergeEmbedded(
                    p,
                    oldParsed.value,
                    newParsed.value,
                    embeddedSchemaView(def, schemas ?? SpecSchemaResolver()),
                    itemKey: def.itemKey,
                  );
            _set(
              p,
              null,
              writeEmbeddedYaml(
                merged,
                schema: embeddedSchemaView(
                  def,
                  schemas ?? SpecSchemaResolver(),
                ),
              ),
            );
            changedSections.add(specChangeSectionOf(p));
            return;
          }
        }
        final r = _mark(p, field, o, a);
        _set(p, field, r.text);
        if (r.changed) changedSections.add(sectionOf(p, field));
      }

      // Content, forms and headlines after holds.
      for (final p in [...after.contentPaths]..sort()) {
        final old = oldOf(p);
        value(
          p,
          null,
          after.content(p) ?? '',
          view.content(old) ?? '',
          original.content(old) ?? '',
        );
      }
      for (final p in [...after.formPaths]..sort()) {
        final old = oldOf(p);
        for (final f in [...after.formFieldNames(p)]..sort()) {
          value(
            p,
            f,
            after.formField(p, f) ?? '',
            view.formField(old, f) ?? '',
            original.formField(old, f) ?? '',
          );
        }
      }
      for (final p in [...after.headlinePaths]..sort()) {
        final old = oldOf(p);
        value(
          p,
          kSpecHeadlineField,
          after.headline(p) ?? '',
          view.headline(old) ?? '',
          original.headline(old) ?? '',
        );
      }
      // Values after cleared under a section it keeps.
      for (final old in [...view.contentPaths]..sort()) {
        final p = newOf(old);
        if (!liveOld(old) || after.content(p) != null) continue;
        value(p, null, '', view.content(old) ?? '', original.content(old)!);
      }
      for (final old in [...view.formPaths]..sort()) {
        final p = newOf(old);
        if (!liveOld(old)) continue;
        for (final f in [...view.formFieldNames(old)]..sort()) {
          if (after.formField(p, f) != null) continue;
          value(
            p,
            f,
            '',
            view.formField(old, f) ?? '',
            original.formField(old, f) ?? '',
          );
        }
      }
      for (final old in [...view.headlinePaths]..sort()) {
        final p = newOf(old);
        if (!liveOld(old) || after.headline(p) != null) continue;
        value(
          p,
          kSpecHeadlineField,
          '',
          view.headline(old) ?? '',
          original.headline(old)!,
        );
      }
    } on SpecChangeRefusal {
      // All or nothing: the document as it was.
      document.loadJson(original.toJson());
      rethrow;
    } finally {
      document.embeddedBinding = binding;
    }

    // The heading change ids.
    if (fresh) {
      final roots = <String>{
        for (final p in [
          ...after.contentPaths,
          ...after.formPaths,
          ...after.listPaths,
          ...after.headlinePaths,
        ])
          p.split('/').first,
      };
      for (final r in roots.toList()..sort()) {
        recordChange(r);
      }
      return;
    }
    for (final s in changedSections) {
      recordChange(s);
    }
    for (final item in added) {
      final list = _listOf(item);
      if (list != null && isNewHere(list)) continue;
      recordChange(item);
    }
    for (final list in [...view.listPaths]..sort()) {
      if (!liveOld(list)) continue;
      final removed = view.listItems(list).any((i) => !kept.contains(i));
      if (removed) recordChange(newOf(list));
    }
    for (final item in renamedIds) {
      recordChange(item);
    }
    for (final p in {
      ...after.codeSpecPaths,
      ...after.unitsPaths,
      for (final old in view.codeSpecPaths)
        if (liveOld(old)) newOf(old),
      for (final old in view.unitsPaths)
        if (liveOld(old)) newOf(old),
    }.toList()..sort()) {
      if (isNewHere(p)) continue;
      final old = oldOf(p);
      if (after.codeSpec(p) != view.codeSpec(old) ||
          after.units(p) != view.units(old)) {
        recordChange(p);
      }
    }
  }
}
