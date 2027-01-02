/// The specification's open scope in the candidates group
/// (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
/// :spec-candidates-sync`): the plan that keeps a product's candidates group
/// level with the Solution Blueprint's deferred features and the features of
/// its stage plan that are not delivered yet.
///
/// The sync computes; it writes nothing. The plan
/// ([SpecCandidatesSyncPlan], format `candidates-sync-plan/1.0`) is applied
/// by the extension through its todo writers (`tomAi_syncSpecTodos`). Like
/// the dependency update it reads no file: the todos are a [SpecDepTodo]
/// snapshot and the released `PRM`s are given as [SpecRelease]s, so it runs
/// alike in every runtime.
///
/// - **What becomes a candidate:** every deferred feature (`DFSCP`), and
///   every feature of the stage plan (`FPE` with a target stage) whose target
///   stage no released `PRM` delivered, that no released `PRM` delivered and
///   that no release in work has in its scope: its delivery record lists the
///   feature with another status than `Not in this release`.
/// - **A deferred feature that is a feature of the register** (its `feature`
///   names it) is no candidate of its own while the feature is one: the
///   feature's candidate carries the deferred item's text; delivered or in a
///   release in work, it follows the feature. Linked to a feature outside
///   the stage plan, it stays a candidate.
/// - **Groups:** one group per stage holding its features, one group for all
///   deferred features, both inside the product's candidates group.
/// - **One way for the content:** a changed feature updates its candidate's
///   title and description. From the todo only what planning wrote counts: a
///   candidate with `change_item`, or inside a group with one, is taken and
///   never touched.
/// - **Removed or delivered:** the candidate is cancelled with a note, never
///   deleted.
/// - **Blocked:** the dependency changes of the product's releases (the
///   `PRM`s' `DEPCH` entries, a withdrawn release's left out) that name a
///   feature in `neededBy.features`, its target stage in `neededBy.stages`
///   or a deferred item in `neededBy.deferred` block its candidate: the
///   entry's generated todos (`generated`) that are still open go into
///   `blocked_by`; an entry that names it but has no generated todo yet is
///   the finding `unfiledDependency`.
library;

import '../spec_document.dart';
import '../spec_model.dart';
import '../spec_reflection.dart';
import '../spec_section_id.dart';
import 'spec_dep_check.dart';
import 'spec_release.dart';

/// The plan's format id.
const String kCandidatesSyncPlanFormat = 'candidates-sync-plan';

/// The plan's format version.
const String kCandidatesSyncPlanVersion = '1.0';

/// The `$id` of the plan's JSON Schema (bundled with `tomspecs`).
const String kCandidatesSyncPlanSchemaId =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/'
    'candidates-sync-plan/1.0/candidates-sync-plan.schema.json';

/// The candidate flow every synced candidate runs, `candidate@<product>`.
const String kCandidateFlow = 'candidate';

/// The candidate flow's status a synced candidate is written at.
const String kCandidateFlowAccepted = 'accepted';

/// The category of a synced candidate: a planned or deferred feature.
const String kCandidateCategoryFeature = 'C';

/// The todo statuses at which a candidate is no longer the sync's to manage.
const List<String> kCandidateClosedStatuses = ['cancelled', 'completed'];

/// The section ids of the Blueprint classes the sync reads.
const String _feature = 'FPE', _stage = 'STAGE', _deferred = 'DFSCP';

final RegExp _listItemSegment = RegExp(r'-LST-[0-9]+$');
final RegExp _depEntry = RegExp(r'^DEP-[1-9][0-9]*$');

/// The plan: the groups to make sure of, the candidates to create, update,
/// move and cancel, and what the sync could not resolve. Every list holds
/// JSON maps in the shape of the schema `candidates-sync-plan/1.0`.
class SpecCandidatesSyncPlan {
  /// The product's quest, the product, the Blueprint as a `source` names it,
  /// the id stem of new todos and the candidates group (`<quest>/<id>`, or
  /// `null` while it does not exist).
  final String quest, product, blueprint, idStem;

  /// The candidates group, `null` while it does not exist.
  final String? candidatesGroup;

  /// The released releases whose delivery was read (`<product>@<version>`).
  final List<String> releases;

  /// Groups to create, candidates to create, fields to set, candidates to
  /// move to another group, todos to cancel, and findings.
  final List<Map<String, Object?>> ensureGroups,
      create,
      update,
      move,
      cancel,
      findings;

  /// Every part.
  const SpecCandidatesSyncPlan({
    required this.quest,
    required this.product,
    required this.blueprint,
    required this.idStem,
    required this.candidatesGroup,
    required this.releases,
    required this.ensureGroups,
    required this.create,
    required this.update,
    required this.move,
    required this.cancel,
    required this.findings,
  });

  /// Whether the plan changes nothing: the candidates group is level.
  bool get isEmpty =>
      ensureGroups.isEmpty &&
      create.isEmpty &&
      update.isEmpty &&
      move.isEmpty &&
      cancel.isEmpty;

  /// The plan file's JSON (`candidates-sync-plan/1.0`).
  Map<String, Object?> toJson() => {
    'format': kCandidatesSyncPlanFormat,
    'formatVersion': kCandidatesSyncPlanVersion,
    'quest': quest,
    'product': product,
    'blueprint': blueprint,
    'idStem': idStem,
    'candidatesGroup': candidatesGroup,
    'releases': releases,
    'ensureGroups': ensureGroups,
    'create': create,
    'update': update,
    'move': move,
    'cancel': cancel,
    'findings': findings,
  };
}

/// The id stem of the candidates the sync files for [product]: the product
/// without a leading `tom_` and without other characters than letters and
/// digits, then `cand` (`tom_uam` → `uamcand`).
String candidatesSyncIdStem(String product) {
  var p = product;
  if (p.startsWith('tom_')) p = p.substring(4);
  return '${p.replaceAll(RegExp('[^a-z0-9]'), '')}cand';
}

/// The file synced candidates and their groups are created in:
/// `candidates.<quest>.todo.yaml`.
String candidatesFileOf(String quest) => 'candidates.$quest.todo.yaml';

/// Plans the sync of [product]'s candidates group with [blueprint] (the
/// release's working copy of the Solution Blueprint, read with [model]).
///
/// - [quest]: the product's quest; every candidate is created there.
/// - [blueprintSource]: the Blueprint as a candidate's `source` names it
///   (`tomspecs:<blueprintSource>#<feature id>`).
/// - [releases]: the product's releases: those with status `released`
///   count for the stages and features they delivered, those in work for
///   their scope, and every one not withdrawn for its dependency changes.
/// - [todos]: the snapshot of the quests' todos.
SpecCandidatesSyncPlan planCandidatesSync(
  SpecDocument blueprint,
  SpecModel model, {
  required String quest,
  required String product,
  required String blueprintSource,
  List<SpecRelease> releases = const [],
  List<SpecDepTodo> todos = const [],
}) => _Sync(
  blueprint,
  model,
  quest,
  product,
  blueprintSource,
  releases,
  todos,
).run();

/// One item of the Blueprint's feature register, stage plan or deferred
/// list.
class _Item {
  _Item(this.kind, this.id, this.path, this.listId);
  final String kind, id, path, listId;
}

/// One candidate the specification asks for.
class _Wanted {
  _Wanted({
    required this.kind,
    required this.id,
    required this.title,
    required this.description,
    required this.group,
    required this.dependencies,
  });
  final String kind, id, title;
  final String? description;

  /// The key of its group (`stage/<id>` or `deferred`).
  final String group;

  /// The dependency changes that need it, in the order found.
  final List<_Need> dependencies;
}

/// A dependency change that needs a candidate: the entry as the findings
/// name it (`<product>@<version>#DEP-<n>`) and the todos filed for it.
class _Need {
  _Need(this.label, this.todos);
  final String label;
  final List<String> todos;
}

class _Sync {
  _Sync(
    this.doc,
    this.model,
    this.quest,
    this.product,
    this.bp,
    this.releases,
    this.todos,
  );

  final SpecDocument doc;
  final SpecModel model;
  final String quest, product, bp;
  final List<SpecRelease> releases;
  final List<SpecDepTodo> todos;

  late final String file = candidatesFileOf(quest);
  late final String stem = candidatesSyncIdStem(product);
  final Map<String, SpecDepTodo> byRef = {};
  final Map<String, String> parentOf = {};

  final ensureGroups = <Map<String, Object?>>[];
  final create = <Map<String, Object?>>[];
  final update = <Map<String, Object?>>[];
  final move = <Map<String, Object?>>[];
  final cancel = <Map<String, Object?>>[];
  final findings = <Map<String, Object?>>[];

  String source(String id) => 'tomspecs:$bp#$id';

  SpecCandidatesSyncPlan run() {
    for (final t in todos) {
      byRef[t.ref] = t;
    }
    for (final t in todos) {
      if (t.deleted) continue;
      for (final m in t.members) {
        parentOf.putIfAbsent(_memberRef(t, m), () => t.ref);
      }
    }

    // --- The Blueprint.
    final items = _items();
    final stages = [
      for (final i in items)
        if (i.kind == _stage) i,
    ];
    final stageIds = {for (final s in stages) s.id};
    final features = [
      for (final i in items)
        if (i.kind == _feature) i,
    ];
    final deferred = [
      for (final i in items)
        if (i.kind == _deferred) i,
    ];

    // --- What the released releases delivered.
    final used = <String>[];
    final deliveredStages = <String, String>{};
    final deliveredFeatures = <String, String>{};
    for (final r in releases) {
      if (r.release.status != 'released' || r.release.product != product) {
        continue;
      }
      final label = r.label;
      used.add(label);
      for (final s in r.deliveryRecord.stagesDelivered) {
        deliveredStages.putIfAbsent(s, () => label);
      }
      for (final f in r.deliveryRecord.featureStatus) {
        if (f.feature != null && f.status?.toLowerCase() == 'delivered') {
          deliveredFeatures.putIfAbsent(f.feature!, () => label);
        }
      }
      final deliveredItems = {
        for (final i in r.deliveryRecord.items)
          if (i.delivered == true && i.changeItem != null) i.changeItem!,
      };
      for (final i in r.changeItems) {
        if (i.status != 'delivered' && !deliveredItems.contains(i.id)) {
          continue;
        }
        for (final f in i.features) {
          deliveredFeatures.putIfAbsent(f, () => label);
        }
      }
    }
    // What a release in work has in its scope: every feature its delivery
    // record lists with another status than `Not in this release`.
    final inWorkFeatures = <String, String>{};
    for (final r in releases) {
      if (r.release.status != 'inWork' || r.release.product != product) {
        continue;
      }
      for (final f in r.deliveryRecord.featureStatus) {
        final status = (f.status ?? '').toLowerCase().replaceAll(
          RegExp('[^a-z]'),
          '',
        );
        if (f.feature != null &&
            status.isNotEmpty &&
            status != 'notinthisrelease') {
          inWorkFeatures.putIfAbsent(f.feature!, () => r.label);
        }
      }
    }

    // --- The dependency changes of the product's releases, by what they
    // name in `neededBy`.
    final needsFeature = <String, List<_Need>>{};
    final needsStage = <String, List<_Need>>{};
    final needsDeferred = <String, List<_Need>>{};
    void needs(Map<String, List<_Need>> m, String id, _Need n) =>
        m.putIfAbsent(id, () => []).add(n);
    for (final r in releases) {
      if (r.release.status == 'withdrawn' || r.release.product != product) {
        continue;
      }
      for (final d in r.dependencyChanges) {
        final n = _Need('${r.label}#${d.id}', [
          for (final g in d.generated)
            if (g.todo != null) g.todo!,
        ]);
        for (final f in d.neededByFeatures) {
          needs(needsFeature, f, n);
        }
        for (final st in d.neededByStages) {
          needs(needsStage, st, n);
        }
        for (final x in d.neededByDeferred) {
          needs(needsDeferred, x, n);
        }
      }
    }
    List<_Need> merged(Iterable<_Need> a, Iterable<_Need> b) {
      final out = <_Need>[];
      for (final n in [...a, ...b]) {
        if (!out.any((o) => o.label == n.label)) out.add(n);
      }
      return out;
    }

    // --- The candidates the specification asks for, and why the others
    // are not.
    final wanted = <_Wanted>[];
    final notWanted = <String, String>{};
    final stageTitles = <String, String>{};
    final includedIn = <String, String>{};
    for (final s in stages) {
      stageTitles[s.id] =
          doc.headline(s.path) ?? _field(s.path, 'name') ?? s.id;
      for (final f in _list(_field(s.path, 'includedFeatures'))) {
        includedIn.putIfAbsent(f, () => s.id);
      }
    }
    for (final f in features) {
      final target = _field(f.path, 'targetStage') ?? includedIn[f.id];
      if (target == null) {
        notWanted[f.id] = 'it is no longer in the stage plan';
        continue;
      }
      final stageDelivered = deliveredStages[target];
      final featureDelivered = deliveredFeatures[f.id];
      if (featureDelivered != null || stageDelivered != null) {
        notWanted[f.id] =
            'it was delivered by ${featureDelivered ?? stageDelivered}';
        continue;
      }
      if (inWorkFeatures[f.id] case final inWork?) {
        notWanted[f.id] = 'it is in the scope of $inWork, in work';
        continue;
      }
      if (!stageIds.contains(target)) {
        _finding(
          'unknownStage',
          'the target stage $target names no stage of the stage plan',
          item: f.id,
        );
      }
      wanted.add(
        _Wanted(
          kind: 'feature',
          id: f.id,
          title: doc.headline(f.path) ?? _field(f.path, 'name') ?? f.id,
          description: _field(f.path, 'featureDescription'),
          group: 'stage/$target',
          dependencies: merged(
            needsFeature[f.id] ?? const [],
            needsStage[target] ?? const [],
          ),
        ),
      );
    }
    final featureIds = {for (final f in features) f.id};
    for (final d in deferred) {
      final delivered = deliveredFeatures[d.id];
      if (delivered != null) {
        notWanted[d.id] = 'it was delivered by $delivered';
        continue;
      }
      final text = _field(d.path, 'itemDescription');
      final linked = _field(d.path, 'feature');
      if (linked != null && !featureIds.contains(linked)) {
        _finding(
          'unknownFeature',
          'the deferred item names $linked, no feature of the register',
          item: d.id,
        );
      } else if (linked != null) {
        final i = wanted.indexWhere((w) => w.id == linked);
        if (i >= 0) {
          // One candidate: the feature's, carrying the deferred item.
          final w = wanted[i];
          final deferredText = _deferredDescription(d.path, text);
          wanted[i] = _Wanted(
            kind: w.kind,
            id: w.id,
            title: w.title,
            description: [
              ?w.description,
              if (deferredText != null) 'Deferred item ${d.id}: $deferredText',
            ].join('\n\n'),
            group: w.group,
            dependencies: merged(
              w.dependencies,
              needsDeferred[d.id] ?? const [],
            ),
          );
          notWanted[d.id] = 'it is the feature $linked, whose candidate it is';
          continue;
        }
        if (notWanted[linked] case final why?
            when !why.startsWith('it is no longer')) {
          notWanted[d.id] = 'it is the feature $linked: $why';
          continue;
        }
      }
      wanted.add(
        _Wanted(
          kind: 'deferred',
          id: d.id,
          title:
              doc.headline(d.path) ??
              (text == null ? null : text.split('\n').first.trim()) ??
              d.id,
          description: _deferredDescription(d.path, text),
          group: 'deferred',
          dependencies: needsDeferred[d.id] ?? const [],
        ),
      );
    }
    final deferredListId = deferred.isEmpty ? null : deferred.first.listId;

    // --- The todos the sync owns: this product's, filed from a Blueprint.
    final owned = <String, List<SpecDepTodo>>{};
    for (final t in todos) {
      if (t.deleted || t.quest != quest || t.product != product) continue;
      final id = _fragmentOf(t.source);
      if (id == null) continue;
      owned.putIfAbsent(id, () => []).add(t);
    }
    for (final l in owned.values) {
      l.sort((a, b) => a.ref.compareTo(b.ref));
    }

    String? candidatesGroup;
    for (final t in [...todos]..sort((a, b) => a.ref.compareTo(b.ref))) {
      if (t.deleted || t.groupKind != 'candidates' || t.product != product) {
        continue;
      }
      if (kCandidateClosedStatuses.contains(t.status)) continue;
      candidatesGroup = t.ref;
      break;
    }

    // The live todo of [id] the sync manages, or `null`; `taken` when one
    // is taken (or done), so nothing is planned for it.
    ({SpecDepTodo? live, bool taken}) find(String id) {
      SpecDepTodo? live;
      var taken = false;
      for (final t in owned[id] ?? const <SpecDepTodo>[]) {
        if (t.status == 'cancelled') continue;
        if (_isTaken(t) || t.status == 'completed') {
          taken = true;
          continue;
        }
        if (live == null) {
          live = t;
        } else {
          _finding(
            'duplicateCandidate',
            '${t.ref} is a second candidate of $id beside ${live.ref}; '
                'only ${live.ref} is kept level',
            item: id,
            todo: t.ref,
          );
        }
      }
      return (live: taken ? null : live, taken: taken);
    }

    // --- The groups: the candidates group, a group per stage that holds a
    // candidate, the deferred group.
    final groupRefs = <String, String>{};
    final groupsNeeded = <String>[];
    final managed = <_Wanted, SpecDepTodo?>{};
    for (final w in wanted) {
      final f = find(w.id);
      if (f.taken) continue;
      managed[w] = f.live;
      if (!groupsNeeded.contains(w.group)) groupsNeeded.add(w.group);
    }
    final candidatesKey = candidatesGroup ?? 'candidates';
    if (candidatesGroup == null && managed.isNotEmpty) {
      ensureGroups.add({
        'key': 'candidates',
        'kind': 'candidates',
        'quest': quest,
        'file': file,
        'stem': stem,
        'title': 'Candidates of $product',
        'product': product,
      });
    }
    final orderedGroups = [
      for (final s in stages)
        if (groupsNeeded.contains('stage/${s.id}')) 'stage/${s.id}',
      for (final g in groupsNeeded)
        if (g.startsWith('stage/') && !stageIds.contains(g.substring(6))) g,
      if (groupsNeeded.contains('deferred')) 'deferred',
    ];
    for (final key in orderedGroups) {
      final isDeferred = key == 'deferred';
      final id = isDeferred ? deferredListId! : key.substring(6);
      final title = isDeferred
          ? 'Deferred features'
          : 'Stage ${stageTitles[id] ?? id}';
      final description = isDeferred
          ? 'The deferred features of the Solution Blueprint.'
          : 'The open features of stage $id of the Solution Blueprint.';
      final found = find(id);
      final live = found.live;
      if (live != null) {
        groupRefs[key] = live.ref;
        _update(live, {
          'title': title,
          'description': description,
          'source': source(id),
        }, id);
        if (parentOf[live.ref] != candidatesGroup) {
          _move(live, candidatesKey, id);
        }
        continue;
      }
      groupRefs[key] = key;
      ensureGroups.add({
        'key': key,
        'kind': isDeferred ? 'deferred' : 'stage',
        'quest': quest,
        'file': file,
        'stem': stem,
        'title': title,
        'description': description,
        'source': source(id),
        'product': product,
        'group': candidatesKey,
      });
    }

    // --- The candidates.
    for (final MapEntry(key: w, value: live) in managed.entries) {
      final blockers = _blockers(w);
      final group = groupRefs[w.group]!;
      if (live == null) {
        create.add({
          'key': '${w.kind}/${w.id}',
          'kind': w.kind,
          'item': w.id,
          'quest': quest,
          'file': file,
          'stem': stem,
          'title': w.title,
          'description': ?w.description,
          'source': source(w.id),
          'product': product,
          'category': kCandidateCategoryFeature,
          'group': group,
          'status': blockers.isEmpty ? 'not-started' : 'blocked',
          if (blockers.isNotEmpty) 'blocked_by': blockers,
          'processes': [
            {
              'process': kCandidateFlow,
              'owner': product,
              'status': kCandidateFlowAccepted,
            },
          ],
        });
        continue;
      }
      final fields = <String, Object?>{
        'title': w.title,
        'description': w.description,
        'source': source(w.id),
      };
      final had = [for (final b in live.blockedBy) _local(b)]..sort();
      if (!_sameList(had, blockers)) fields['blocked_by'] = blockers;
      if (blockers.isNotEmpty && live.status == 'not-started') {
        fields['status'] = 'blocked';
      } else if (blockers.isEmpty && live.status == 'blocked') {
        fields['status'] = 'not-started';
      }
      _update(live, fields, w.id);
      if (parentOf[live.ref] != group) _move(live, group, w.id);
    }

    // --- What the specification no longer asks for.
    final wantedIds = {
      for (final w in managed.keys) w.id,
      for (final g in orderedGroups)
        g == 'deferred' ? deferredListId! : g.substring(6),
    };
    final cancelled = <String>{};
    final leftOver = <SpecDepTodo>[];
    for (final MapEntry(key: id, value: list) in owned.entries) {
      if (wantedIds.contains(id)) continue;
      for (final t in list) {
        if (_isTaken(t) || kCandidateClosedStatuses.contains(t.status)) {
          continue;
        }
        if (t.status == 'group') {
          leftOver.add(t);
          continue;
        }
        cancelled.add(t.ref);
        cancel.add({
          'todo': t.ref,
          'quest': quest,
          'file': t.file ?? file,
          'source': t.source,
          'kind': 'candidate',
          'item': id,
          'note': notWanted[id] != null
              ? 'Cancelled by the candidates sync: ${notWanted[id]}.'
              : 'Cancelled by the candidates sync: it was removed from the '
                    'specification.',
        });
      }
    }
    // A group no longer asked for is cancelled once nothing open is left in
    // it.
    for (final g in leftOver) {
      final open = g.members.map((m) => _memberRef(g, m)).any((m) {
        if (cancelled.contains(m)) return false;
        if (move.any((x) => x['todo'] == m)) return false;
        final t = byRef[m];
        return t != null &&
            !t.deleted &&
            !kCandidateClosedStatuses.contains(t.status);
      });
      if (open) continue;
      final id = _fragmentOf(g.source)!;
      cancel.add({
        'todo': g.ref,
        'quest': quest,
        'file': g.file ?? file,
        'source': g.source,
        'kind': 'group',
        'item': id,
        'note':
            'Cancelled by the candidates sync: no open feature of $id is '
            'left.',
      });
    }

    int byTodo(Map<String, Object?> a, Map<String, Object?> b) =>
        '${a['todo']}'.compareTo('${b['todo']}');
    update.sort(byTodo);
    move.sort(byTodo);
    cancel.sort(byTodo);
    return SpecCandidatesSyncPlan(
      quest: quest,
      product: product,
      blueprint: bp,
      idStem: stem,
      candidatesGroup: candidatesGroup,
      releases: used,
      ensureGroups: ensureGroups,
      create: create,
      update: update,
      move: move,
      cancel: cancel,
      findings: findings,
    );
  }

  /// The feature register, stage plan and deferred list of the Blueprint
  /// root, in document order.
  List<_Item> _items() {
    final refl = SpecReflection(model);
    final out = <_Item>[];
    for (final listPath in doc.listPaths.toList()..sort()) {
      // The Blueprint's own lists; a file holding another root too (a
      // detail document's copy) never doubles a feature.
      if (!listPath.startsWith('$kBlueprintRootSectionId/')) continue;
      final field = refl.resolve(listPath)?.field;
      final items = doc.listItems(listPath);
      final listId = listPath.split('/').last;
      for (var i = 0; i < items.length; i++) {
        final kind = refl.resolve(items[i])?.targetClass?.sectionId;
        if (kind != _feature && kind != _stage && kind != _deferred) continue;
        final id = effectiveListItemSectionId(
          storedId: doc.itemSectionId(items[i]),
          pattern: field?.sectionIdPattern,
          position: i + 1,
          fallbackStem: field?.name ?? listId,
        );
        out.add(_Item(kind!, id, items[i], listId));
      }
    }
    return out;
  }

  /// The first non-empty value of the form field [name] in a form of the
  /// item at [item] (not in a nested list item).
  String? _field(String item, String name) {
    final forms = [
      for (final f in doc.formPaths)
        if (f.startsWith('$item/') &&
            !f
                .substring(item.length + 1)
                .split('/')
                .any(_listItemSegment.hasMatch))
          f,
    ]..sort();
    for (final f in forms) {
      final v = doc.formField(f, name)?.trim();
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }

  String? _deferredDescription(String path, String? text) {
    final lines = [
      ?text,
      if (_field(path, 'targetPhase') case final v?) 'Target phase: $v',
      if (_field(path, 'deferralReason') case final v?) 'Deferral reason: $v',
    ];
    return lines.isEmpty ? null : lines.join('\n\n');
  }

  /// The open generated todos of the dependency changes that need [w], as
  /// `blocked_by` names them; an entry no todo was filed for yet is a
  /// finding. A generated todo the snapshot does not hold blocks nothing
  /// (the dependency check reports it).
  List<String> _blockers(_Wanted w) {
    final out = <String>{};
    for (final dep in w.dependencies) {
      if (dep.todos.isEmpty) {
        _finding(
          'unfiledDependency',
          'the dependency change ${dep.label} has no generated todo yet',
          item: w.id,
        );
        continue;
      }
      for (final ref in dep.todos) {
        final t = byRef[ref];
        if (t == null || t.deleted) continue;
        if (kCandidateClosedStatuses.contains(t.status)) continue;
        out.add(_local(t.ref));
      }
    }
    return out.toList()..sort();
  }

  /// A member [m] of the group [g] as `<quest>/<id>`: a todo file names a
  /// member of the group's own quest by its id alone.
  String _memberRef(SpecDepTodo g, String m) =>
      m.contains('/') ? m : '${g.quest}/$m';

  /// [ref] as `blocked_by` names it: plain in the product's quest.
  String _local(String ref) =>
      ref.startsWith('$quest/') ? ref.substring(quest.length + 1) : ref;

  /// Whether [t] is taken: it, or a group holding it, carries a change
  /// item.
  bool _isTaken(SpecDepTodo t) {
    final seen = <String>{};
    SpecDepTodo? at = t;
    while (at != null && seen.add(at.ref)) {
      if (at.changeItem != null) return true;
      final parent = parentOf[at.ref];
      at = parent == null ? null : byRef[parent];
    }
    return false;
  }

  /// The id `source` names after `#`, for a Blueprint source; `null` for
  /// any other (a dependency change `DEP-<n>`, no `tomspecs:` source).
  String? _fragmentOf(String? source) {
    if (source == null || !source.startsWith('tomspecs:')) return null;
    final hash = source.lastIndexOf('#');
    if (hash < 0) return null;
    final id = source.substring(hash + 1);
    return id.isEmpty || _depEntry.hasMatch(id) ? null : id;
  }

  void _update(SpecDepTodo t, Map<String, Object?> wantedFields, String id) {
    final changed = <String, Object?>{};
    for (final MapEntry(:key, :value) in wantedFields.entries) {
      final had = switch (key) {
        'title' => t.title,
        'description' => t.description,
        'source' => t.source,
        'status' => t.status,
        _ => null,
      };
      if (key == 'blocked_by' || key == 'status' || had != value) {
        changed[key] = value;
      }
    }
    if (changed.isEmpty) return;
    update.add({
      'todo': t.ref,
      'quest': quest,
      'file': t.file ?? file,
      'source': source(id),
      'item': id,
      'fields': changed,
    });
  }

  void _move(SpecDepTodo t, String to, String id) {
    move.add({
      'todo': t.ref,
      'quest': quest,
      'file': t.file ?? file,
      'source': source(id),
      'item': id,
      'from': parentOf[t.ref],
      'to': to,
    });
  }

  void _finding(String code, String detail, {String? item, String? todo}) {
    final f = {'code': code, 'item': ?item, 'todo': ?todo, 'detail': detail};
    if (findings.any((x) => _sameMap(x, f))) return;
    findings.add(f);
  }
}

List<String> _list(String? value) => splitReleaseList(value);

bool _sameList(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameMap(Map<String, Object?> a, Map<String, Object?> b) =>
    a.length == b.length && a.keys.every((k) => a[k] == b[k]);
