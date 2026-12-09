/// The change set of a release written: change items added, taken, removed,
/// dropped and moved in its `PRM` (`tom_specs_release_cycles.md` §RCY-MOD,
/// the planning of a release).
///
/// [applyChangeSetOps] is the `PRM` half of a change item: the extension's
/// planning tool writes the todo half (`change_item` on the todo). It is
/// planning state, not a specification change: no change marks and no
/// heading change ids are written.
library;

import '../spec_document.dart';
import '../spec_document_set.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_section_id.dart';
import 'spec_change_items.dart';
import 'spec_release.dart';
import 'spec_release_checks.dart';

/// Why an operation of [applyChangeSetOps] is refused.
enum SpecChangeSetRefusalCode {
  /// The operation does not read: an unknown `op`, a missing or malformed
  /// field (a todo that is not `<quest>/<id>`, a category that is not A to
  /// F, a source or status out of its domain, a version that is none, a
  /// `drop` or `move` without a reason).
  invalidOp,

  /// The release is `released` or `withdrawn`.
  releaseClosed,

  /// The release is the initial development, which has no change set.
  initialDevelopment,

  /// The release's kind does not take the category
  /// ([kReleaseCategoryTable]).
  kindRefusesCategory,

  /// A category C item links a feature a dependency change of the `PRM`
  /// needs while that change is still unavailable for the release.
  featureBlocked,

  /// The todo is named by an item of the change set already.
  todoInSet,

  /// The item's status does not allow the operation: `remove` from
  /// `specified` on, `drop` or `move` before `specified` (or of an item
  /// dropped or moved already), `take` of an item that is not `proposed`.
  wrongStatus,

  /// No item of the change set has the id.
  unknownItem,

  /// A link is no feature (`FPE-`), requirement (`FRE-`, `TERQ-`, `SECRQ-`,
  /// `ORRQ-`) or stage (`STAGE-`); with the Blueprint, one no entry
  /// declares.
  unknownLink,
}

/// A whole call refused: the document holds no release (`prmInvalid`).
class SpecChangeSetError implements Exception {
  /// Why.
  final String message;

  /// Creates an error.
  const SpecChangeSetError(this.message);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {'code': 'prmInvalid', 'message': message};

  @override
  String toString() => 'prmInvalid: $message';
}

/// The categories as the operations write them, A to F, and the model's
/// names they stand for.
const Map<String, String> kChangeCategoryLetters = {
  'A': 'aRequest',
  'B': 'bInternal',
  'C': 'cFeature',
  'D': 'dFix',
  'E': 'eCoreIdea',
  'F': 'fDefect',
};

/// The sources a change item comes from (`ChangeSource`).
const List<String> kChangeSources = [
  'request',
  'issue',
  'feature',
  'stage',
  'team',
];

/// The link prefixes and the form field each goes to: features,
/// requirements, stages.
const Map<String, String> kChangeLinkFields = {
  'FPE-': 'features',
  'FRE-': 'requirements',
  'TERQ-': 'requirements',
  'SECRQ-': 'requirements',
  'ORRQ-': 'requirements',
  'STAGE-': 'stages',
};

/// The statuses an item may be `remove`d in.
const List<String> kRemovableItemStatuses = ['proposed', 'taken'];

/// One operation on a change set, as read from its JSON or YAML form
/// (`{op: add, todo: …}`). [op] is `add`, `take`, `remove`, `drop` or
/// `move`; the other fields are those the operation reads.
class SpecChangeSetOp {
  /// The operation.
  final String op;

  /// `take`, `remove`, `drop`, `move`: the item, `CHI-ITEM-<n>`.
  final String? item;

  /// `add`: the todo the item is planned as, `<quest>/<id>`.
  final String? todo;

  /// `add`: the category, `A` to `F` (or the model's name, `aRequest`).
  final String? category;

  /// `add`: the item's title (its headline).
  final String? title;

  /// `add`: where the item came from ([kChangeSources]).
  final String? source;

  /// `add`: the features, requirements and stages it concerns, by section
  /// id.
  final List<String> links;

  /// `add`: `proposed` (the default) or `taken`.
  final String? status;

  /// `drop`, `move`: why.
  final String? reason;

  /// `move`: the release it moves to.
  final String? to;

  /// Every part.
  const SpecChangeSetOp({
    required this.op,
    this.item,
    this.todo,
    this.category,
    this.title,
    this.source,
    this.links = const [],
    this.status,
    this.reason,
    this.to,
  });

  /// [json] read as an operation. Values are taken as written; what does
  /// not fit is refused when the operation is applied (`invalidOp`).
  factory SpecChangeSetOp.fromJson(Map json) {
    String? s(String k) => json[k] == null ? null : '${json[k]}';
    final links = json['links'];
    return SpecChangeSetOp(
      op: s('op') ?? '',
      item: s('item'),
      todo: s('todo'),
      category: s('category'),
      title: s('title'),
      source: s('source'),
      links: links is List
          ? [for (final l in links) '$l']
          : splitReleaseList(links?.toString()),
      status: s('status'),
      reason: s('reason'),
      to: s('to'),
    );
  }

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'op': op,
    if (item != null) 'item': item,
    if (todo != null) 'todo': todo,
    if (category != null) 'category': category,
    if (title != null) 'title': title,
    if (source != null) 'source': source,
    if (links.isNotEmpty) 'links': links,
    if (status != null) 'status': status,
    if (reason != null) 'reason': reason,
    if (to != null) 'to': to,
  };
}

/// What one operation did, or why it was refused.
class SpecChangeSetOpResult {
  /// The operation's position in the list, from 0.
  final int index;

  /// The operation.
  final String op;

  /// The item it wrote or concerned, `CHI-ITEM-<n>`, when there is one.
  final String? item;

  /// The item's status after the operation (`removed` for a `remove`);
  /// `null` when it was refused.
  final String? status;

  /// What the planning review confirms: `fixSized` (an A item of a patch),
  /// `urgent` (an item of an emergency).
  final List<String> confirm;

  /// Why it was refused, or `null`.
  final SpecChangeSetRefusalCode? refused;

  /// The refusal in words, or `null`.
  final String? message;

  /// Every part.
  const SpecChangeSetOpResult({
    required this.index,
    required this.op,
    this.item,
    this.status,
    this.confirm = const [],
    this.refused,
    this.message,
  });

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'index': index,
    'op': op,
    'item': item,
    'status': status,
    'confirm': confirm,
    'refused': refused == null
        ? null
        : {'code': refused!.name, 'message': message},
  };
}

/// What [applyChangeSetOps] answers.
class SpecChangeSetResult {
  /// Every operation's result, in order.
  final List<SpecChangeSetOpResult> ops;

  /// The new `PRM` when every operation was applied; `null` when one was
  /// refused (nothing is written then).
  final SpecDocument? prm;

  /// Whether the feature check ran: `run` with a Blueprint, else `notRun`
  /// (`featureBlocked` and the Blueprint half of `unknownLink` need it).
  final String featureCheck;

  /// Creates a result.
  const SpecChangeSetResult({
    required this.ops,
    required this.prm,
    required this.featureCheck,
  });

  /// Whether every operation was applied.
  bool get applied => prm != null;

  /// The refused operations.
  Iterable<SpecChangeSetOpResult> get refusals =>
      ops.where((o) => o.refused != null);

  /// The canonical JSON form.
  Map<String, Object?> toJson() => {
    'applied': applied,
    'featureCheck': featureCheck,
    'ops': [for (final o in ops) o.toJson()],
  };
}

class _Refuse implements Exception {
  const _Refuse(this.code, this.message, [this.item]);
  final SpecChangeSetRefusalCode code;
  final String message;
  final String? item;
}

/// Applies [ops] to the change set of the release document [prm], in order
/// and all or nothing: every operation is checked against the change set as
/// the operations before it left it; when one is refused, the others are
/// still checked (so the answer names every refusal) and no document is
/// answered. [prm] itself is never changed.
///
/// - `add` writes a new item with the next number after the highest id of
///   the change set (`CHI-ITEM-<n>`): its title as the headline, its
///   category, todo, source, links (sorted into `features`, `requirements`
///   and `stages` by prefix) and status (`proposed` unless `taken`);
/// - `take` sets a `proposed` item `taken`;
/// - `remove` deletes a `proposed` or `taken` item: it was never specified,
///   so its id was never in a change mark and may be given again;
/// - `drop` and `move` set an item from `specified` on `dropped` or `moved`
///   with its reason (`statusReason`; a move writes `to <version>: <reason>`)
///   and keep it: its id is never given again.
///
/// Every operation is refused on a closed release (`releaseClosed`) and on
/// the initial development (`initialDevelopment`). The answer flags every A
/// item of a patch (`fixSized`) and every item of an emergency (`urgent`)
/// for the planning review. With [blueprint], links are resolved against its
/// registries and a C item's features against the `PRM`'s dependency
/// changes (`featureBlocked`); without it, only the links' prefixes are
/// checked and [SpecChangeSetResult.featureCheck] is `notRun`.
///
/// Throws a [SpecChangeSetError] when [prm] holds no release.
SpecChangeSetResult applyChangeSetOps(
  SpecModel model,
  SpecDocument prm,
  List<SpecChangeSetOp> ops, {
  SpecDocument? blueprint,
}) {
  final work = SpecDocument()..loadJson(prm.toJson());

  SpecRelease read() {
    final SpecRelease? r;
    try {
      r = SpecRelease.read(
        SpecDocumentSet(model, {
          'prm.tomspecs.yaml': work,
          'sbp.tomspecs.yaml': ?blueprint,
        }),
      );
    } on SpecDocumentSetError catch (e) {
      throw SpecChangeSetError('the documents do not form a set: $e');
    }
    if (r == null) {
      throw const SpecChangeSetError(
        'the release document holds no release (PRM)',
      );
    }
    return r;
  }

  // The ids the Blueprint declares, by the section id of their class.
  final declared = <String, Set<String>>{};
  if (blueprint != null) {
    final refl = SpecReflection(model);
    for (final listPath in blueprint.listPaths.toList()..sort()) {
      final res = refl.resolve(listPath);
      final pattern = res?.field?.sectionIdPattern;
      final stem = res?.field?.name ?? listPath.split('/').last;
      final items = blueprint.listItems(listPath);
      for (var i = 0; i < items.length; i++) {
        final sectionId = refl.resolve(items[i])?.targetClass?.sectionId;
        if (sectionId == null || sectionId.isEmpty) continue;
        declared
            .putIfAbsent(sectionId, () => <String>{})
            .add(
              effectiveListItemSectionId(
                storedId: blueprint.itemSectionId(items[i]),
                pattern: pattern,
                position: i + 1,
                fallbackStem: stem,
              ),
            );
      }
    }
  }
  const registries = {
    'features': kFeatureRegistry,
    'requirements': kRequirementRegistries,
    'stages': kStageRegistry,
  };

  // A document without a release is refused whole, operations or not.
  read();
  final results = <SpecChangeSetOpResult>[];
  var refused = false;
  for (var index = 0; index < ops.length; index++) {
    final o = ops[index];
    try {
      final release = read();
      final rel = release.release;
      if (rel.status == 'released' || rel.status == 'withdrawn') {
        throw _Refuse(
          SpecChangeSetRefusalCode.releaseClosed,
          'the release ${rel.version ?? ''} is ${rel.status}: its change set '
          'is closed',
        );
      }
      if (rel.kind == 'initial') {
        throw const _Refuse(
          SpecChangeSetRefusalCode.initialDevelopment,
          'the initial development has no change set',
        );
      }
      SpecChangeItem item() {
        final id = o.item;
        if (id == null || id.isEmpty) {
          throw _Refuse(
            SpecChangeSetRefusalCode.invalidOp,
            '${o.op} names no item',
          );
        }
        for (final i in release.changeItems) {
          if (i.id == id) return i;
        }
        throw _Refuse(
          SpecChangeSetRefusalCode.unknownItem,
          'no item of the change set is $id',
          id,
        );
      }

      switch (o.op) {
        case 'add':
          results.add(
            _add(
              o,
              index,
              release,
              work,
              declared,
              registries,
              checkFeatures: blueprint != null,
            ),
          );
        case 'take':
          final i = item();
          if (i.status != 'proposed') {
            throw _Refuse(
              SpecChangeSetRefusalCode.wrongStatus,
              '${i.id} is ${i.status ?? 'without a status'}; only a '
              'proposed item is taken',
              i.id,
            );
          }
          work.setFormField(i.formPath, 'status', 'taken');
          results.add(
            SpecChangeSetOpResult(
              index: index,
              op: o.op,
              item: i.id,
              status: 'taken',
              confirm: _confirm(rel.kind, i.category),
            ),
          );
        case 'remove':
          final i = item();
          if (!kRemovableItemStatuses.contains(i.status)) {
            throw _Refuse(
              SpecChangeSetRefusalCode.wrongStatus,
              '${i.id} is ${i.status ?? 'without a status'}; only a proposed '
              'or taken item is removed (drop or move it instead)',
              i.id,
            );
          }
          work.removeListItem(i.path);
          results.add(
            SpecChangeSetOpResult(
              index: index,
              op: o.op,
              item: i.id,
              status: 'removed',
            ),
          );
        case 'drop' || 'move':
          final i = item();
          final reason = o.reason?.trim() ?? '';
          if (reason.isEmpty) {
            throw _Refuse(
              SpecChangeSetRefusalCode.invalidOp,
              '${o.op} of ${i.id} gives no reason',
              i.id,
            );
          }
          final to = o.to?.trim() ?? '';
          if (o.op == 'move' && !kReleaseVersionPattern.hasMatch(to)) {
            throw _Refuse(
              SpecChangeSetRefusalCode.invalidOp,
              'move of ${i.id} names no release version to move to '
              '(${to.isEmpty ? 'none' : '"$to"'})',
              i.id,
            );
          }
          if (!kChangedItemStatuses.contains(i.status)) {
            throw _Refuse(
              SpecChangeSetRefusalCode.wrongStatus,
              '${i.id} is ${i.status ?? 'without a status'}; only an item '
              'from specified on is ${o.op == 'drop' ? 'dropped' : 'moved'}'
              '${kRemovableItemStatuses.contains(i.status) ? ' (remove it '
                        'instead)' : ''}',
              i.id,
            );
          }
          final status = o.op == 'drop' ? 'dropped' : 'moved';
          work
            ..setFormField(i.formPath, 'status', status)
            ..setFormField(
              i.formPath,
              'statusReason',
              o.op == 'move' ? 'to $to: $reason' : reason,
            );
          results.add(
            SpecChangeSetOpResult(
              index: index,
              op: o.op,
              item: i.id,
              status: status,
            ),
          );
        default:
          throw _Refuse(
            SpecChangeSetRefusalCode.invalidOp,
            '"${o.op}" is no operation (add, take, remove, drop, move)',
            o.item,
          );
      }
    } on _Refuse catch (r) {
      refused = true;
      results.add(
        SpecChangeSetOpResult(
          index: index,
          op: o.op,
          item: r.item ?? o.item,
          refused: r.code,
          message: r.message,
        ),
      );
    }
  }
  return SpecChangeSetResult(
    ops: List.unmodifiable(results),
    prm: refused ? null : work,
    featureCheck: blueprint == null ? 'notRun' : 'run',
  );
}

/// What the planning review confirms for an item of [category] in a release
/// of [kind].
List<String> _confirm(String? kind, String? category) => [
  if (kind == 'patch' && category == 'aRequest') 'fixSized',
  if (kind == 'emergency') 'urgent',
];

final RegExp _todoRef = RegExp(r'^[^/\s]+/[^/\s]+$');

SpecChangeSetOpResult _add(
  SpecChangeSetOp o,
  int index,
  SpecRelease release,
  SpecDocument work,
  Map<String, Set<String>> declared,
  Map<String, List<String>> registries, {
  required bool checkFeatures,
}) {
  final todo = o.todo?.trim() ?? '';
  if (!_todoRef.hasMatch(todo)) {
    throw _Refuse(
      SpecChangeSetRefusalCode.invalidOp,
      'add names no todo as <quest>/<id> (${todo.isEmpty ? 'none' : '"$todo"'})',
    );
  }
  final title = o.title?.trim() ?? '';
  if (title.isEmpty || title.contains('\n')) {
    throw _Refuse(
      SpecChangeSetRefusalCode.invalidOp,
      'add of $todo gives no title on one line',
    );
  }
  final written = o.category?.trim() ?? '';
  final category =
      kChangeCategoryLetters[written] ??
      (kChangeCategories.contains(written) ? written : null);
  if (category == null) {
    throw _Refuse(
      SpecChangeSetRefusalCode.invalidOp,
      'add of $todo gives no category A to F '
      '(${written.isEmpty ? 'none' : '"$written"'})',
    );
  }
  final source = o.source?.trim();
  if (source != null && !kChangeSources.contains(source)) {
    throw _Refuse(
      SpecChangeSetRefusalCode.invalidOp,
      'the source "$source" is none of ${kChangeSources.join(', ')}',
    );
  }
  final status = o.status?.trim() ?? 'proposed';
  if (status != 'proposed' && status != 'taken') {
    throw _Refuse(
      SpecChangeSetRefusalCode.invalidOp,
      'an item is added proposed or taken, not "$status"',
    );
  }

  final kind = release.release.kind ?? '';
  if (releaseCategoryCondition(kind, category) == null) {
    throw _Refuse(
      SpecChangeSetRefusalCode.kindRefusesCategory,
      '${kind == 'emergency' ? 'an' : 'a'} $kind release takes no '
      '$category item',
    );
  }
  for (final i in release.changeItems) {
    if (i.todo == todo) {
      throw _Refuse(
        SpecChangeSetRefusalCode.todoInSet,
        'the todo $todo is ${i.id} of the change set already',
        i.id,
      );
    }
  }

  final byField = <String, List<String>>{
    'features': [],
    'requirements': [],
    'stages': [],
  };
  for (final raw in o.links) {
    final link = raw.trim();
    final field = kChangeLinkFields.entries
        .where((e) => link.startsWith(e.key))
        .map((e) => e.value)
        .firstOrNull;
    if (field == null) {
      throw _Refuse(
        SpecChangeSetRefusalCode.unknownLink,
        'the link "$link" is no feature (FPE-), requirement (FRE-, TERQ-, '
        'SECRQ-, ORRQ-) or stage (STAGE-)',
      );
    }
    if (checkFeatures &&
        !registries[field]!.any((g) => declared[g]?.contains(link) ?? false)) {
      throw _Refuse(
        SpecChangeSetRefusalCode.unknownLink,
        'the link $link is declared by no entry of '
        '${registries[field]!.join(', ')} in the Blueprint',
      );
    }
    if (!byField[field]!.contains(link)) byField[field]!.add(link);
  }
  if (checkFeatures && category == 'cFeature') {
    final planned = release.release.plannedRelease;
    for (final f in byField['features']!) {
      for (final d in release.dependencyChanges) {
        if (!d.neededByFeatures.contains(f)) continue;
        if (dependencyChangeAvailable(d, planned)) continue;
        throw _Refuse(
          SpecChangeSetRefusalCode.featureBlocked,
          'feature $f needs ${d.id}, which is still unavailable for this '
          'release',
        );
      }
    }
  }

  var highest = 0;
  for (final i in release.changeItems) {
    final m = RegExp(r'^CHI-ITEM-([1-9][0-9]*)$').firstMatch(i.id);
    if (m != null) {
      final n = int.parse(m.group(1)!);
      if (n > highest) highest = n;
    }
  }
  final id = 'CHI-ITEM-${highest + 1}';
  final path = work.addListItem(release.changeSetPath, sectionId: id);
  final form = '$path/content';
  work
    ..setHeadline(path, title)
    ..setFormField(form, 'category', category)
    ..setFormField(form, 'todo', todo);
  if (source != null) work.setFormField(form, 'source', source);
  for (final MapEntry(:key, :value) in byField.entries) {
    if (value.isNotEmpty) work.setFormField(form, key, value.join(', '));
  }
  work.setFormField(form, 'status', status);
  return SpecChangeSetOpResult(
    index: index,
    op: o.op,
    item: id,
    status: status,
    confirm: _confirm(kind, category),
  );
}
