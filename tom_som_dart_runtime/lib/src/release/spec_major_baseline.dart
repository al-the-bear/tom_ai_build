/// The history reset at a major (`tom_specs_release_cycles.md` §RCY-MAJ) and
/// the clarification merge that follows it (`tom_specs_release_cycles.md`
/// §RCY-DEF-MRG).
///
/// * [majorBaseline] writes the **baseline entry** into each document's
///   revision history (`RVENT`) — the release the major starts from, its tag,
///   the previous major's delivery record — and **drops the previous major's
///   revision entries**, each only after its revision (`changeId`, a commit)
///   is confirmed reachable at the previous major's tag. It never writes
///   change marks: the reset is not a change of the release.
/// * [clarificationWorklist] lists, per item that holds clarifications (a
///   criterion or example with an `origin`), the item's main text, each
///   clarification with its mapped tests, and the clarifications that
///   overlap; [checkClarifications] checks the documents after the merge
///   against it.
///
/// All three are pure: the git check is the caller's ([majorBaseline]'s
/// `reachable`), and so are reading and writing the files
/// (`tomspecs :spec-major-baseline`).
library;

import '../spec_links_validator.dart';
import '../spec_document.dart';
import '../spec_list_order.dart';
import '../spec_model.dart';
import '../spec_place.dart';
import '../spec_reflection.dart';
import '../spec_section_id.dart';
import 'spec_impact_set.dart';
import 'spec_release.dart';

/// The stem of a baseline entry's section id: `RVENT-REVS-BASELINE-<major>`.
const String kBaselineEntryStem = 'RVENT-REVS-BASELINE-';

/// The section id of the baseline entry of [major].
String baselineEntryId(int major) => '$kBaselineEntryStem$major';

/// Why [majorBaseline] refuses.
enum SpecMajorBaselineRefusalCode {
  /// The new major's release is released already: its history is final.
  releaseReleased,

  /// The new release is not of kind `major`.
  notMajor,

  /// The previous major's last release is not released.
  previousNotReleased,

  /// The previous major's last release has no tag.
  previousNoTag,

  /// A revision entry to be dropped is not reachable at the previous major's
  /// tag (or names no revision): the whole write is refused.
  unreachableRevision,
}

/// A refused baseline: nothing is written.
class SpecMajorBaselineRefusal implements Exception {
  /// Why.
  final SpecMajorBaselineRefusalCode code;

  /// In words.
  final String message;

  /// What it concerns, when one thing: a version.
  final String? concerns;

  /// With [SpecMajorBaselineRefusalCode.unreachableRevision]: every entry
  /// that is not reachable.
  final List<SpecDroppedRevision> entries;

  /// Creates a refusal.
  const SpecMajorBaselineRefusal(
    this.code,
    this.message, {
    this.concerns,
    this.entries = const [],
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'concerns': concerns,
    'message': message,
    'entries': [for (final e in entries) e.toJson()],
  };

  @override
  String toString() => '${code.name}: $message';
}

/// A revision entry the baseline drops.
class SpecDroppedRevision {
  /// The document's name (its file name).
  final String document;

  /// The entry's path and section id.
  final String path, id;

  /// Its values, as written.
  final String? version, date, changeId;

  /// Whether its revision is reachable at the previous major's tag.
  final bool reachable;

  /// Creates an entry.
  const SpecDroppedRevision({
    required this.document,
    required this.path,
    required this.id,
    this.version,
    this.date,
    this.changeId,
    required this.reachable,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    'id': id,
    'version': version,
    'date': date,
    'changeId': changeId,
    'reachable': reachable,
  };
}

/// What [majorBaseline] does to one document.
enum SpecBaselineStatus {
  /// The baseline entry written, the previous entries dropped.
  written,

  /// The document has the baseline entry of this major already.
  unchanged,

  /// The document's root has no revision history.
  noRevisionHistory,
}

/// The baseline of one document.
class SpecBaselineDocument {
  /// The document's name.
  final String name;

  /// What was done.
  final SpecBaselineStatus status;

  /// The revision list's path, null without one.
  final String? list;

  /// The baseline entry's path after the write (or as found), null without.
  final String? entry;

  /// The entry's author.
  final String? author;

  /// The entries dropped.
  final List<SpecDroppedRevision> dropped;

  /// Creates a document's result.
  const SpecBaselineDocument({
    required this.name,
    required this.status,
    this.list,
    this.entry,
    this.author,
    this.dropped = const [],
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'name': name,
    'status': status.name,
    'list': list,
    'entry': entry,
    'author': author,
    'dropped': [for (final d in dropped) d.toJson()],
  };
}

/// What [majorBaseline] answers.
class SpecMajorBaseline {
  /// The new major.
  final int major;

  /// The new release's version, and the previous major's last release's.
  final String release, previous;

  /// The previous major's tag.
  final String tag;

  /// The reference to the previous major's delivery record.
  final String deliveryRecord;

  /// The baseline entry's section id, version, date, summary and change.
  final String entryId, version, date, summary, changeId;

  /// Per document, in name order.
  final List<SpecBaselineDocument> documents;

  /// The documents written, by name (only those with status `written`).
  final Map<String, SpecDocument> written;

  /// Creates a result.
  const SpecMajorBaseline({
    required this.major,
    required this.release,
    required this.previous,
    required this.tag,
    required this.deliveryRecord,
    required this.entryId,
    required this.version,
    required this.date,
    required this.summary,
    required this.changeId,
    required this.documents,
    required this.written,
  });

  /// The entries dropped, over every document.
  int get droppedCount => documents.fold(0, (n, d) => n + d.dropped.length);

  /// The canonical JSON form (the documents' values are not part of it).
  Map<String, Object?> toJson() => {
    'major': major,
    'release': release,
    'previous': previous,
    'tag': tag,
    'deliveryRecord': deliveryRecord,
    'entry': {
      'id': entryId,
      'version': version,
      'date': date,
      'summary': summary,
      'changeId': changeId,
    },
    'documents': [for (final d in documents) d.toJson()],
  };
}

/// The major of [version] (its first number), null when it has none.
int? releaseMajorOf(String? version) {
  final m = RegExp(r'^\s*(\d+)').firstMatch(version ?? '');
  return m == null ? null : int.parse(m.group(1)!);
}

/// The path of the revision list (`RVENT` entries) of [doc]'s root, null
/// when the root has none.
String? revisionListPath(SpecModel model, SpecDocument doc) {
  final root = _rootOf(model, doc);
  if (root == null) return null;
  final refl = SpecReflection(model);
  for (final p in specSectionPositions(refl, root.type)) {
    if (!p.isMember || p.member?.kind != SpecFieldKind.list) continue;
    if (p.path.contains('-*')) continue;
    if (refl.classNamed(p.member!.elementType)?.sectionId != 'RVENT') {
      continue;
    }
    return p.path;
  }
  return null;
}

/// The path of the document header (`DOCHD`) of [doc]'s root, null without.
String? _headerPath(SpecModel model, SpecRoot root) {
  final refl = SpecReflection(model);
  for (final p in specSectionPositions(refl, root.type)) {
    if (p.isMember || p.path.contains('-*')) continue;
    if (refl.classNamed(p.className)?.sectionId == 'DOCHD') return p.path;
  }
  return null;
}

SpecRoot? _rootOf(SpecModel model, SpecDocument doc) {
  try {
    return doc.rootToExport(model);
  } on StateError {
    return null;
  }
}

/// The id a list item is identified by: its stored id, else the positional
/// id its list's pattern gives (`<stem>-LST-<n>` → `<stem>-<n>`).
String specItemIdOf(SpecDocument doc, String itemPath) {
  final stored = doc.itemSectionId(itemPath);
  if (stored != null) return stored;
  final last = itemPath.split('/').last;
  final m = RegExp(r'^(.*)-(\d+)$').firstMatch(last);
  if (m == null) return last;
  final list = m.group(1)!;
  return effectiveListItemSectionId(
    storedId: null,
    pattern: list.endsWith('-LST')
        ? '${list.substring(0, list.length - 3)}xxx'
        : null,
    position: int.parse(m.group(2)!),
    fallbackStem: list,
  );
}

/// The baseline the major [release] starts with
/// (`tom_specs_release_cycles.md` §RCY-MAJ) over [documents]
/// (by name, the release document included), [previous] being the last
/// release of the previous major:
///
/// 1. refused (nothing written) when [release] is released or not of kind
///    `major`, or [previous] is not released or has no tag;
/// 2. each document whose revision list holds the baseline entry of this
///    major already is left as it is (`unchanged`); one whose root has no
///    revision list is `noRevisionHistory`;
/// 3. every other document's revision entries are dropped — each only when
///    its `changeId` names a revision [reachable] confirms at the tag; one
///    that does not (or names none) refuses the whole baseline
///    (`unreachableRevision`, every such entry listed);
/// 4. the baseline entry is written as the list's only entry: section id
///    `RVENT-REVS-BASELINE-<major>`, version [release]'s, [date], the
///    author ([author], else the newest dropped entry's), a summary naming
///    the release the major starts from, its tag and [deliveryRecord], and
///    the tag as its change; the lists are numbered positionally and the
///    header's derived values follow the new entry. No change mark is
///    written.
SpecMajorBaseline majorBaseline(
  SpecModel model, {
  required Map<String, SpecDocument> documents,
  required SpecReleasePart release,
  required SpecReleasePart previous,
  required bool Function(String revision) reachable,
  required String deliveryRecord,
  required String date,
  String? author,
}) {
  final version = release.version ?? '';
  if (release.status == 'released') {
    throw SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.releaseReleased,
      'the release $version is released; its history is final',
      concerns: version,
    );
  }
  final major = releaseMajorOf(version);
  if (release.kind != 'major' || major == null) {
    throw SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.notMajor,
      'the release $version is of kind ${release.kind ?? '(none)'}, not '
      'major: only a major starts clean',
      concerns: version,
    );
  }
  final prev = previous.version ?? '';
  if (previous.status != 'released') {
    throw SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.previousNotReleased,
      'the previous release $prev is ${previous.status ?? 'without a status'}'
      ', not released',
      concerns: prev,
    );
  }
  final tag = (previous.tag ?? '').trim();
  if (tag.isEmpty) {
    throw SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.previousNoTag,
      'the previous release $prev has no tag: the dropped entries are '
      'confirmed at it',
      concerns: prev,
    );
  }

  final entryId = baselineEntryId(major);
  final previousMajor = releaseMajorOf(prev);
  final summary =
      'Baseline of major $major: it starts from $prev (tag $tag). The '
      'delivery record of major ${previousMajor ?? '?'}: $deliveryRecord. The '
      'revision entries of major ${previousMajor ?? '?'} are kept in git at '
      '$tag.';

  // What each document holds, and what would be dropped.
  final plans = <String, (String?, List<SpecDroppedRevision>, bool)>{};
  final names = documents.keys.toList()..sort();
  final unreachable = <SpecDroppedRevision>[];
  final reached = <String, bool>{};
  for (final name in names) {
    final doc = documents[name]!;
    final list = revisionListPath(model, doc);
    if (list == null) {
      plans[name] = (null, const [], false);
      continue;
    }
    final items = doc.listItems(list);
    if (items.any((i) => specItemIdOf(doc, i) == entryId)) {
      plans[name] = (list, const [], true);
      continue;
    }
    final dropped = <SpecDroppedRevision>[];
    for (final item in items) {
      String? field(String f) {
        final v = doc.formField('$item/content', f);
        return v == null || v.isEmpty ? null : v;
      }

      final change = field('changeId')?.trim();
      final ok =
          change != null &&
          change.isNotEmpty &&
          reached.putIfAbsent(change, () => reachable(change));
      final d = SpecDroppedRevision(
        document: name,
        path: item,
        id: specItemIdOf(doc, item),
        version: field('version'),
        date: field('date'),
        changeId: change,
        reachable: ok,
      );
      dropped.add(d);
      if (!ok) unreachable.add(d);
    }
    plans[name] = (list, dropped, false);
  }
  if (unreachable.isNotEmpty) {
    throw SpecMajorBaselineRefusal(
      SpecMajorBaselineRefusalCode.unreachableRevision,
      '${unreachable.length} revision entr'
      '${unreachable.length == 1 ? 'y is' : 'ies are'} not reachable at '
      '$tag: ${[for (final u in unreachable) '${u.document} ${u.id} '
            '(${u.changeId ?? 'no revision'})'].join(', ')}',
      concerns: tag,
      entries: unreachable,
    );
  }

  // The write, on copies.
  final results = <SpecBaselineDocument>[];
  final written = <String, SpecDocument>{};
  for (final name in names) {
    final (list, dropped, done) = plans[name]!;
    final doc = documents[name]!;
    if (list == null) {
      results.add(
        SpecBaselineDocument(
          name: name,
          status: SpecBaselineStatus.noRevisionHistory,
        ),
      );
      continue;
    }
    if (done) {
      final entry = doc
          .listItems(list)
          .firstWhere((i) => specItemIdOf(doc, i) == entryId);
      results.add(
        SpecBaselineDocument(
          name: name,
          status: SpecBaselineStatus.unchanged,
          list: list,
          entry: entry,
          author: doc.formField('$entry/content', 'author'),
        ),
      );
      continue;
    }
    final copy = SpecDocument()..loadJson(doc.toJson());
    final newest = dropped.isEmpty
        ? null
        : copy.formField('${dropped.last.path}/content', 'author');
    final by = (author ?? '').trim().isNotEmpty
        ? author!.trim()
        : (newest ?? '').trim().isNotEmpty
        ? newest!.trim()
        : 'release_master';
    for (final d in dropped) {
      copy.removeListItem(d.path);
    }
    var entry = copy.addListItem(list, sectionId: entryId);
    for (final (f, v) in [
      ('version', version),
      ('date', date),
      ('author', by),
      ('summary', summary),
      ('changeId', tag),
    ]) {
      copy.setFormField('$entry/content', f, v);
    }
    entry = specRenamedPath(specRenumberLists(model, copy), entry);
    final root = _rootOf(model, copy);
    final header = root == null ? null : _headerPath(model, root);
    if (header != null) {
      deriveFields(model, copy, marked: false, scope: [header]);
    }
    written[name] = copy;
    results.add(
      SpecBaselineDocument(
        name: name,
        status: SpecBaselineStatus.written,
        list: list,
        entry: entry,
        author: by,
        dropped: dropped,
      ),
    );
  }
  return SpecMajorBaseline(
    major: major,
    release: version,
    previous: prev,
    tag: tag,
    deliveryRecord: deliveryRecord,
    entryId: entryId,
    version: version,
    date: date,
    summary: summary,
    changeId: tag,
    documents: results,
    written: written,
  );
}

// ---------------------------------------------------------------------------
// The clarification merge
// ---------------------------------------------------------------------------

/// The `format` of a clarification worklist's data.
const String kClarificationWorklistFormat = 'clarification-worklist';

/// Its `formatVersion`.
const int kClarificationWorklistFormatVersion = 1;

/// One clarification: a criterion or example with an `origin`.
class SpecClarification {
  /// Its path and section id.
  final String path, sectionId;

  /// What it is: `criterion`, `example`, else its list's stem.
  final String kind;

  /// Its origin, `<version>:CHI-ITEM-<n>`.
  final String origin;

  /// Its form's values, by field (origin included).
  final Map<String, String> fields;

  /// The tests mapped to it.
  final List<String> tests;

  /// Creates a clarification.
  const SpecClarification({
    required this.path,
    required this.sectionId,
    required this.kind,
    required this.origin,
    required this.fields,
    required this.tests,
  });

  /// The canonical JSON form, as the worklist holds it.
  Map<String, Object?> toJson() => {
    'sectionId': sectionId,
    'path': path,
    'kind': kind,
    'origin': origin,
    'fields': fields,
    'tests': tests,
    'decision': 'fold',
    'reason': '',
  };
}

/// An item that holds clarifications.
class SpecClarificationItem {
  /// The document's name.
  final String document;

  /// The item's path and section id (the root's segment for a facet
  /// directly under the root).
  final String path, sectionId;

  /// Its headline, when it has one.
  final String? headline;

  /// Its main text: its own form's values, or `content` for a text.
  final Map<String, String> mainText;

  /// Its clarifications, in document order.
  final List<SpecClarification> clarifications;

  /// The clarifications that overlap (same item, same `when`), by section
  /// id; each group has two or more.
  final List<List<String>> overlaps;

  /// Creates an item.
  const SpecClarificationItem({
    required this.document,
    required this.path,
    required this.sectionId,
    this.headline,
    required this.mainText,
    required this.clarifications,
    required this.overlaps,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'document': document,
    'path': path,
    'sectionId': sectionId,
    'headline': headline,
    'mainText': mainText,
    'clarifications': [for (final c in clarifications) c.toJson()],
    'overlaps': overlaps,
  };
}

/// The worklist of the clarification merge.
class SpecClarificationWorklist {
  /// The change item of the major the merge is written under, when named.
  final String? changeItem;

  /// The items, by document then document order.
  final List<SpecClarificationItem> items;

  /// Creates a worklist.
  const SpecClarificationWorklist(this.items, {this.changeItem});

  /// The clarifications over every item.
  int get clarificationCount =>
      items.fold(0, (n, i) => n + i.clarifications.length);

  /// The canonical JSON form: the worklist's data.
  Map<String, Object?> toJson() => {
    'format': kClarificationWorklistFormat,
    'formatVersion': kClarificationWorklistFormatVersion,
    'changeItem': changeItem,
    'items': [for (final i in items) i.toJson()],
  };
}

/// The test mapping a back-link index (`codespecs-backlinks`) gives: one
/// mapping per declaration citing section ids, named
/// `<package>/<file>#<name>`, its sections its `@DocSpec` tokens and the
/// tokens it cites.
List<SpecImpactTestMapping> testMappingsOfBacklinks(
  Map<String, Object?> backlinks,
) {
  final out = <SpecImpactTestMapping>[];
  for (final d in (backlinks['declarations'] as List? ?? const [])) {
    if (d is! Map) continue;
    final sections = <String>[];
    for (final r in (d['docSpec'] as List? ?? const [])) {
      if (r is Map && r['token'] is String) sections.add(r['token'] as String);
    }
    for (final t in (d['tokens'] as List? ?? const [])) {
      if (t is String && !sections.contains(t)) sections.add(t);
    }
    if (sections.isEmpty) continue;
    out.add(
      SpecImpactTestMapping(
        '${d['package'] ?? ''}/${d['file'] ?? ''}#${d['name'] ?? ''}',
        sections,
      ),
    );
  }
  return out;
}

bool _maps(SpecImpactTestMapping t, String path, String sectionId) => t.sections
    .any((s) => s == sectionId || s == path || s.startsWith('$path/'));

/// The item a clarification at [itemPath] belongs to: the nearest list item
/// above its list, else the root.
String _ownerOf(String itemPath) {
  final segments = itemPath.split('/');
  for (var i = segments.length - 2; i > 0; i--) {
    if (RegExp(r'-LST-\d+$').hasMatch(segments[i])) {
      return segments.sublist(0, i + 1).join('/');
    }
  }
  return segments.first;
}

Map<String, String> _formOf(SpecDocument doc, String formPath) => {
  for (final f in doc.formFieldNames(formPath).toList()..sort())
    if ((doc.formField(formPath, f) ?? '').isNotEmpty)
      f: doc.formField(formPath, f)!,
};

Map<String, String> _mainTextOf(SpecDocument doc, String item) {
  final form = _formOf(doc, '$item/content');
  if (form.isNotEmpty) return form;
  final text = doc.content('$item/content') ?? '';
  return text.isEmpty ? const {} : {'content': text};
}

String _kindOf(String clarificationPath) {
  final list = clarificationPath
      .split('/')
      .last
      .replaceFirst(RegExp(r'-LST-\d+$'), '');
  final stem = list.split('-').first;
  return switch (stem) {
    'FACRIT' || 'ACCRI' => 'criterion',
    'FAEXM' || 'RULEX' => 'example',
    _ => stem,
  };
}

/// Every clarification of [doc], by the item it belongs to, in document
/// order: a list item whose form holds a non-empty `origin`.
Map<String, List<SpecClarification>> _clarificationsOf(
  SpecDocument doc,
  List<SpecImpactTestMapping> tests,
) {
  final out = <String, List<SpecClarification>>{};
  final forms = doc.formPaths.toList()..sort(_byDocumentOrder);
  for (final form in forms) {
    if (!form.endsWith('/content')) continue;
    final origin = (doc.formField(form, 'origin') ?? '').trim();
    if (origin.isEmpty) continue;
    final item = form.substring(0, form.length - '/content'.length);
    if (!RegExp(r'-\d+$').hasMatch(item)) continue;
    final id = specItemIdOf(doc, item);
    out
        .putIfAbsent(_ownerOf(item), () => [])
        .add(
          SpecClarification(
            path: item,
            sectionId: id,
            kind: _kindOf(item),
            origin: origin,
            fields: _formOf(doc, form),
            tests: [
              for (final t in tests)
                if (_maps(t, item, id)) t.test,
            ],
          ),
        );
  }
  return out;
}

/// Paths compared segment by segment, a list item's number numerically, so
/// `X-LST-10` follows `X-LST-9`.
int _byDocumentOrder(String a, String b) {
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

/// The worklist of the clarification merge over [documents] (by name):
/// per item that holds clarifications, its path, section id, headline and
/// main text, each clarification with its section id, kind, `origin`,
/// values and the tests [tests] maps to it (by its section id or its path),
/// and the clarifications that overlap: same item, same non-empty `when`.
/// [changeItem] names the change item of the major the merge is written
/// under (`tom_specs_release_cycles.md` §RCY-DEF-MRG).
SpecClarificationWorklist clarificationWorklist(
  Map<String, SpecDocument> documents, {
  List<SpecImpactTestMapping> tests = const [],
  String? changeItem,
}) {
  final items = <SpecClarificationItem>[];
  for (final name in documents.keys.toList()..sort()) {
    final doc = documents[name]!;
    final byItem = _clarificationsOf(doc, tests);
    for (final owner in byItem.keys.toList()..sort(_byDocumentOrder)) {
      final cs = byItem[owner]!;
      final byWhen = <String, List<String>>{};
      for (final c in cs) {
        final when = (c.fields['when'] ?? '').trim();
        if (when.isEmpty) continue;
        byWhen.putIfAbsent(when, () => []).add(c.sectionId);
      }
      final isRoot = !owner.contains('/');
      items.add(
        SpecClarificationItem(
          document: name,
          path: owner,
          sectionId: isRoot ? owner : specItemIdOf(doc, owner),
          headline: doc.headline(owner),
          mainText: isRoot ? const {} : _mainTextOf(doc, owner),
          clarifications: cs,
          overlaps: [
            for (final g in byWhen.values)
              if (g.length > 1) g,
          ],
        ),
      );
    }
  }
  return SpecClarificationWorklist(items, changeItem: changeItem);
}

/// What [checkClarifications] finds.
enum SpecClarificationFindingCode {
  /// A test the worklist maps to a clarification is mapped to no existing
  /// section id any more.
  clarificationTestUnmapped,

  /// A clarification is neither folded (its entry kept with its origin, the
  /// main text of its item rewritten), combined into an overlapping one, nor
  /// listed as kept with a reason.
  clarificationNotFolded,
}

/// One finding of [checkClarifications].
class SpecClarificationFinding {
  /// What.
  final SpecClarificationFindingCode code;

  /// The document and the clarification's section id.
  final String document, sectionId;

  /// The test, for `clarificationTestUnmapped`.
  final String? test;

  /// In words.
  final String message;

  /// Creates a finding.
  const SpecClarificationFinding(
    this.code,
    this.document,
    this.sectionId,
    this.message, {
    this.test,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'code': code.name,
    'document': document,
    'sectionId': sectionId,
    'test': test,
    'message': message,
  };
}

/// How one clarification of the worklist stands after the merge.
enum SpecClarificationOutcome {
  /// Its entry kept (section id and origin), its item's main text rewritten.
  folded,

  /// Its entry gone into an overlapping clarification that is kept.
  combined,

  /// Listed as kept, with a reason.
  kept,

  /// None of these: a finding.
  notFolded,
}

/// What [checkClarifications] answers.
class SpecClarificationCheck {
  /// Per clarification of the worklist (document, section id, outcome).
  final List<(String, String, SpecClarificationOutcome)> outcomes;

  /// The findings; the merge passes without any.
  final List<SpecClarificationFinding> findings;

  /// Creates a check.
  const SpecClarificationCheck(this.outcomes, this.findings);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'clarifications': [
      for (final (d, id, o) in outcomes)
        {'document': d, 'sectionId': id, 'outcome': o.name},
    ],
    'findings': [for (final f in findings) f.toJson()],
  };
}

/// Every list item of [doc] by its section id (the first, in path order).
Map<String, String> _itemsById(SpecDocument doc) {
  final out = <String, String>{};
  for (final list in doc.listPaths.toList()..sort(_byDocumentOrder)) {
    for (final item in doc.listItems(list)) {
      out.putIfAbsent(specItemIdOf(doc, item), () => item);
    }
  }
  return out;
}

/// The documents after the clarification merge against [worklist] (the
/// worklist's data, as [SpecClarificationWorklist.toJson] wrote it and the
/// author edited it), with [tests] the test mapping as it is now:
///
/// * every test the worklist maps to a clarification must still be mapped
///   to a section id (or path) the documents hold
///   (`clarificationTestUnmapped`);
/// * every clarification must be **folded** — its entry still there with
///   its origin, and its item's main text rewritten — **combined** — its
///   entry gone, an overlapping clarification of its group kept — or
///   **kept**, its `decision` `kept` with a `reason`
///   (`clarificationNotFolded` otherwise).
SpecClarificationCheck checkClarifications(
  Map<String, SpecDocument> documents,
  Map<String, Object?> worklist, {
  List<SpecImpactTestMapping> tests = const [],
}) {
  final outcomes = <(String, String, SpecClarificationOutcome)>[];
  final findings = <SpecClarificationFinding>[];
  final index = {
    for (final MapEntry(:key, :value) in documents.entries)
      key: _itemsById(value),
  };
  final allIds = {for (final m in index.values) ...m.keys};
  final allPaths = {for (final m in index.values) ...m.values};
  bool resolves(String s) =>
      allIds.contains(s) ||
      allPaths.any((p) => p == s || s.startsWith('$p/')) ||
      documents.values.any((d) => d.hasValuesUnder(s));

  for (final it in (worklist['items'] as List? ?? const [])) {
    if (it is! Map) continue;
    final name = '${it['document'] ?? ''}';
    final doc = documents[name];
    final ids = index[name] ?? const {};
    final itemId = '${it['sectionId'] ?? ''}';
    final itemPath = itemId.contains('-') ? ids[itemId] : itemId;
    final before = <String, String>{
      for (final e in ((it['mainText'] as Map?) ?? const {}).entries)
        '${e.key}': '${e.value}',
    };
    final after = doc == null || itemPath == null
        ? null
        : itemPath.contains('/')
        ? _mainTextOf(doc, itemPath)
        : const <String, String>{};
    final rewritten =
        after != null &&
        (after.length != before.length ||
            after.entries.any((e) => before[e.key] != e.value));
    final groups = [
      for (final g in (it['overlaps'] as List? ?? const []))
        if (g is List) [for (final x in g) '$x'],
    ];
    bool present(String id) {
      final p = ids[id];
      return doc != null &&
          p != null &&
          (doc.formField('$p/content', 'origin') ?? '').trim().isNotEmpty;
    }

    for (final c in (it['clarifications'] as List? ?? const [])) {
      if (c is! Map) continue;
      final id = '${c['sectionId'] ?? ''}';
      final origin = '${c['origin'] ?? ''}'.trim();
      final decision = '${c['decision'] ?? 'fold'}'.trim();
      final reason = '${c['reason'] ?? ''}'.trim();

      // The tests mapped to it.
      for (final t in (c['tests'] as List? ?? const [])) {
        final mapping = tests.where((m) => m.test == '$t').firstOrNull;
        if (mapping == null || !mapping.sections.any(resolves)) {
          findings.add(
            SpecClarificationFinding(
              SpecClarificationFindingCode.clarificationTestUnmapped,
              name,
              id,
              mapping == null
                  ? 'the test $t of $id is mapped to nothing any more'
                  : 'the test $t of $id is mapped to '
                        '${mapping.sections.join(', ')}, none of which the '
                        'documents hold',
              test: '$t',
            ),
          );
        }
      }

      // Its outcome.
      SpecClarificationOutcome outcome;
      String? why;
      if (decision == 'kept') {
        if (reason.isEmpty) {
          outcome = SpecClarificationOutcome.notFolded;
          why = '$id is listed as kept without a reason';
        } else {
          outcome = SpecClarificationOutcome.kept;
        }
      } else if (doc != null && ids[id] != null) {
        final now = (doc.formField('${ids[id]}/content', 'origin') ?? '')
            .trim();
        if (now != origin) {
          outcome = SpecClarificationOutcome.notFolded;
          why =
              '$id lost its origin $origin (now ${now.isEmpty ? 'none' : now})';
        } else if (!rewritten) {
          outcome = SpecClarificationOutcome.notFolded;
          why =
              'the main text of $itemId is not rewritten around $id; fold it, '
              'or list it as kept with a reason';
        } else {
          outcome = SpecClarificationOutcome.folded;
        }
      } else if (groups.any((g) => g.contains(id) && g.any(present))) {
        outcome = SpecClarificationOutcome.combined;
      } else {
        outcome = SpecClarificationOutcome.notFolded;
        why =
            '$id is gone, and no overlapping clarification it was combined '
            'into is kept';
      }
      outcomes.add((name, id, outcome));
      if (why != null) {
        findings.add(
          SpecClarificationFinding(
            SpecClarificationFindingCode.clarificationNotFolded,
            name,
            id,
            why,
          ),
        );
      }
    }
  }
  return SpecClarificationCheck(outcomes, findings);
}
