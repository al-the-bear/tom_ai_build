/// The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-UPD;
/// `tomspecs :spec-dep-update`): what is to be filed for the release
/// document `PRM`'s dependency changes, the back-sync of the todos already
/// filed, the double check, the planning state written into the entries, and
/// the proposals for a person.
///
/// The update computes; it writes nothing but the `PRM`'s dependency changes,
/// and those only through [SpecDepUpdateResult.writeTo]. The todo side is a
/// plan ([SpecDepUpdatePlan], format `dependency-update-plan/1.0`) the
/// extension applies through its todo writers, and its record of what it
/// created comes back through [applyDependencyUpdate].
///
/// Like [checkDependencies] it reads no file: the todos are a
/// [SpecDepTodo] snapshot, the interface extracts and the provider releases'
/// statuses are given by the caller, so it runs alike in every runtime.
library;

import '../spec_document.dart';
import '../spec_document_set.dart';
import '../spec_embedded.dart';
import '../spec_json_schema.dart';
import '../spec_model.dart';
import 'spec_dep_check.dart';
import 'spec_release.dart';
import 'spec_release_checks.dart';
import 'spec_version_compare.dart' show SpecEmbeddedChange, diffEmbeddedValues;

/// The plan's format id and version.
const String kDepUpdatePlanFormat = 'dependency-update-plan';

/// The plan's format version.
const String kDepUpdatePlanVersion = '1.0';

/// The `$id` of the plan's JSON Schema (bundled with `tomspecs`).
const String kDepUpdatePlanSchemaId =
    'https://raw.githubusercontent.com/al-the-bear/tom_binaries/main/schemas/'
    'dependency-update-plan/1.0/dependency-update-plan.schema.json';

/// The format id of the extension's record of what it created.
const String kDepUpdateAppliedFormat = 'dependency-update-applied';

/// The owner's tracking flow, `tracking@<owner quest>`, on every filed todo.
const String kDepTrackingFlow = 'tracking';

/// The events every filed todo raises the dependency update on.
const List<Map<String, Object?>> kDepUpdateOnEvent = [
  {'when': 'status', 'action': 'dependency_update'},
  {'when': 'flow', 'action': 'dependency_update'},
  {'when': 'member_added', 'action': 'dependency_update'},
];

/// The media type of the release document's dependency changes (`DEPCH`).
const String kDepChangesMediaType =
    'application/vnd.tom.tomspecs.dependency-changes+yaml';

/// The places of a dependency change entry the dependency update writes on
/// its own (planning state, dependency change 1.2), as JSON Pointers into the
/// entry. A change confined to them is a planning write, never a change of
/// the specification ([specPlanningWrites]).
const List<String> kDepPlanningPlaces = [
  '/spec/generated',
  '/spec/state',
  '/spec/plannedAvailability',
  '/spec/providerRelease',
  '/spec/providerReleaseStatus',
];

/// The planning writes among [changes], the changes of an embedded value of
/// the content [def] ([diffEmbeddedValues]): by index, the changes of every
/// entry of the dependency changes (media type [kDepChangesMediaType]) whose
/// changes are all at or below a [kDepPlanningPlaces] place — the entry's
/// other fields unchanged. An entry added or removed whole, or one with any
/// other change, contributes none. Empty for any other value.
Set<int> specPlanningWrites(
  SpecEmbeddedContent? def,
  List<SpecEmbeddedChange> changes,
) {
  if (def == null || def.mediaType != kDepChangesMediaType) return const {};
  bool atPlace(String pointer) =>
      kDepPlanningPlaces.any((p) => pointer == p || pointer.startsWith('$p/'));
  final byEntry = <String, List<int>>{};
  final mixed = <String>{};
  for (var i = 0; i < changes.length; i++) {
    final key = changes[i].key;
    if (key == null) continue;
    byEntry.putIfAbsent(key, () => []).add(i);
    if (!atPlace(changes[i].pointer)) mixed.add(key);
  }
  return {
    for (final MapEntry(:key, :value) in byEntry.entries)
      if (!mixed.contains(key)) ...value,
  };
}

/// The entry states (`spec.state`, dependency change 1.2), in the order the
/// update derives them.
const List<String> kDepEntryStates = [
  'to-file',
  'filed',
  'accepted',
  'agreed',
  'in-work',
  'available',
  'refused',
  'withdrawn',
];

/// The entry states at which the interface is agreed: a feature needing only
/// such entries is takeable.
const List<String> kDepAgreedStates = ['agreed', 'in-work', 'available'];

/// The tracking flow's status for an entry state (`tracking.flow.yaml`:
/// filed, accepted, in-work, delivered, refused, withdrawn). `to-file` has
/// none: nothing is filed to track.
const Map<String, String> kDepTrackingStatusOfState = {
  'filed': 'filed',
  'accepted': 'accepted',
  'agreed': 'accepted',
  'in-work': 'in-work',
  'available': 'delivered',
  'refused': 'refused',
  'withdrawn': 'withdrawn',
};

/// The tracking flow of a group shared by several entries, from the tracking
/// statuses of the entries its members serve: `withdrawn` when every entry
/// is, `refused` when every one left is refused, `delivered` when every one
/// left has ended, `in-work` while one is in work or delivered, `accepted`
/// when one is accepted, else `filed`; `null` for none (left alone).
String? depGroupTrackingStatus(Iterable<String> statuses) {
  final all = statuses.toList();
  if (all.isEmpty) return null;
  final open = [
    for (final s in all)
      if (s != 'withdrawn') s,
  ];
  if (open.isEmpty) return 'withdrawn';
  if (open.every((s) => s == 'refused')) return 'refused';
  if (open.every((s) => s == 'delivered' || s == 'refused')) {
    return 'delivered';
  }
  if (open.any((s) => s == 'in-work' || s == 'delivered')) return 'in-work';
  if (open.contains('accepted')) return 'accepted';
  return 'filed';
}

/// The flow statuses that refuse a filed todo.
const List<String> kDepRefusedFlowStatuses = ['refused', 'rejected'];

/// The negotiation's end statuses whose interface is a proposal.
const List<String> kDepNegotiationOutcomes = ['agreed', 'modified'];

/// The proposal kinds.
enum SpecDepProposalKind {
  /// The provider edited the body (`depBodyDrift` theirs, both or unknown):
  /// its interface is proposed for our integration specification.
  interfaceChanged,

  /// A negotiation ended `agreed` or `modified` with an interface that
  /// differs from ours: the agreed interface is proposed as ours.
  negotiationOutcome,

  /// Our interface section changed since the body was filed (`depBodyDrift`
  /// ours): the refreshed body is proposed to the provider.
  bodyRefresh,

  /// The provider added a member to a filed group (`depAddedTodo`).
  memberAdded,

  /// A filed todo was deleted (`depRefDeleted`): refile it, or mark the
  /// entry refused.
  todoDeleted,
}

/// The update refused, nothing written: the `PRM`'s dependency changes do
/// not read (`embeddedParse`, `embeddedMissing`) or are no list
/// (`embeddedSchema`), or the applied record does not fit the plan
/// (`appliedInvalid`).
class SpecDepUpdateRefusal implements Exception {
  /// The refusal's code.
  final String code;

  /// Prose for the reader.
  final String message;

  /// Every part.
  const SpecDepUpdateRefusal(this.code, this.message);

  @override
  String toString() => 'SpecDepUpdateRefusal($code): $message';
}

/// The plan: what the extension applies on the todo side, what the update
/// derived, and what it wrote into the `PRM`. Every list holds JSON maps in
/// the shape of the schema `dependency-update-plan/1.0`.
class SpecDepUpdatePlan {
  /// The release (`<product>@<version>`), the `PRM` as a `source` names it,
  /// the owner's quest and the id stem of the todos it files.
  final String release, prm, ownerQuest, idStem;

  /// Todos to create, fields to set on existing todos, reference todos to
  /// place in other quests, proposals for a person, and messages to other
  /// quests' quest masters.
  final List<Map<String, Object?>> create, update, place, proposals, messages;

  /// The takeable features and ready stages, never written.
  final Map<String, Object?> derived;

  /// What this run wrote into the `PRM` (`entry`, `field`, `old`, `new`).
  final List<Map<String, Object?>> prmWrites;

  /// The double check after the writes.
  final SpecDepCheckResult check;

  /// Every part.
  const SpecDepUpdatePlan({
    required this.release,
    required this.prm,
    required this.ownerQuest,
    required this.idStem,
    required this.create,
    required this.update,
    required this.place,
    required this.proposals,
    required this.messages,
    required this.derived,
    required this.prmWrites,
    required this.check,
  });

  /// The plan file's JSON (`dependency-update-plan/1.0`).
  Map<String, Object?> toJson() => {
    'format': kDepUpdatePlanFormat,
    'formatVersion': kDepUpdatePlanVersion,
    'release': release,
    'prm': prm,
    'ownerQuest': ownerQuest,
    'idStem': idStem,
    'create': create,
    'update': update,
    'place': place,
    'proposals': proposals,
    'messages': messages,
    'derived': derived,
    'prmWrites': prmWrites,
    'check': check.toJson(),
  };
}

/// What [planDependencyUpdate] and [applyDependencyUpdate] answer: the plan
/// and the dependency changes as they are to be written.
class SpecDepUpdateResult {
  /// The plan.
  final SpecDepUpdatePlan plan;

  /// The `DEPCH` value to write: every entry, the planning state brought in.
  final List<Map<String, Object?>> entries;

  /// The path of the dependency changes' embedded member.
  final String path;

  /// Every part.
  const SpecDepUpdateResult(this.plan, this.entries, this.path);

  /// Whether the run changes the `PRM`.
  bool get changesPrm => plan.prmWrites.isNotEmpty;

  /// Writes [entries] into [prm] (the release's `PRM`) with `setEmbedded`:
  /// canonical YAML, no change marks. Nothing is written when nothing
  /// changed.
  void writeTo(
    SpecDocument prm,
    SpecModel model, {
    SpecSchemaResolver? schemas,
  }) {
    if (!changesPrm) return;
    prm.setEmbedded(path, entries, model: model, schemas: schemas);
  }
}

/// The id stem of the todos the update files for [release]: the product
/// without a leading `tom_` and without underscores, `dep`, and the
/// version's digits (`tom_uam@1.1.0` → `uamdep110`).
String depUpdateIdStem(SpecRelease release) {
  var product = release.release.product ?? 'product';
  if (product.startsWith('tom_')) product = product.substring(4);
  product = product.replaceAll(RegExp('[^a-z0-9]'), '');
  final digits = (release.release.version ?? '').replaceAll(
    RegExp('[^0-9]'),
    '',
  );
  return '${product}dep$digits';
}

/// Plans the dependency update of [release] against [todos]
/// (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD).
///
/// - [ownerQuest]: the owning product's quest; every todo is created there.
/// - [prmSource]: the `PRM` as a `source` names it
///   (`<product-folder>/releases/<version>/<file>`); its last segment is the
///   check's `prmFile`.
/// - [interfaceBodies]: the current interface extract of each entry
///   (`DEP-<n>` → fragment text, [kDepFragmentMediaType]), the body of what
///   is filed and the `ours` side of a proposal.
/// - [providerReleases]: the status (`ReleaseStatus`) of a TomSpecs
///   provider's release in its `PRM`, by `<product>@<version>`.
/// - [phaseDates]: the date of our phases (`phase4` → `YYYY-MM-DD`) a
///   filed todo's `due` is taken from (`byContract`, `byImplementation`);
///   a phase without a date files no `due`.
/// - The check's options as [checkDependencies] takes them.
///
/// Throws a [SpecDepUpdateRefusal] when the dependency changes do not read.
SpecDepUpdateResult planDependencyUpdate(
  SpecRelease release, {
  required List<SpecDepTodo> todos,
  required String ownerQuest,
  required String prmSource,
  Map<String, String> interfaceBodies = const {},
  Map<String, String> providerReleases = const {},
  Map<String, String> phaseDates = const {},
  List<String> unreadable = const [],
  List<SpecRelease> otherReleases = const [],
  Set<String> excusedEntries = const {},
  String? gate,
  Map<String, SpecDocument> integrationAt = const {},
}) {
  _refuseUnreadable(release);
  final u = _Update(
    release,
    todos,
    ownerQuest,
    prmSource,
    interfaceBodies,
    providerReleases,
    phaseDates,
  );
  final entries = u.backSync();
  u.fileTodos();
  return u.finish(
    entries,
    _CheckOptions(
      unreadable,
      otherReleases,
      excusedEntries,
      gate,
      integrationAt,
    ),
  );
}

/// Writes the extension's record of what it created ([applied], format
/// `dependency-update-applied`: `created`, each `{key, entry, todo, flow?,
/// flowStatus?, status?}`) into the entries' `generated`, then back-syncs
/// and re-checks as [planDependencyUpdate] does; the plan's `create` and
/// `place` are then empty for what was applied.
///
/// Throws a [SpecDepUpdateRefusal]: `appliedInvalid` for a record of another
/// format or naming an entry the `PRM` lacks, and what
/// [planDependencyUpdate] throws.
SpecDepUpdateResult applyDependencyUpdate(
  SpecRelease release,
  Map<String, Object?> applied, {
  required List<SpecDepTodo> todos,
  required String ownerQuest,
  required String prmSource,
  Map<String, String> interfaceBodies = const {},
  Map<String, String> providerReleases = const {},
  Map<String, String> phaseDates = const {},
  List<String> unreadable = const [],
  List<SpecRelease> otherReleases = const [],
  Set<String> excusedEntries = const {},
  String? gate,
  Map<String, SpecDocument> integrationAt = const {},
}) {
  _refuseUnreadable(release);
  if (applied['format'] != kDepUpdateAppliedFormat) {
    throw SpecDepUpdateRefusal(
      'appliedInvalid',
      'the applied record is no $kDepUpdateAppliedFormat record',
    );
  }
  final ids = {for (final d in release.dependencyChanges) d.id};
  final byEntry = <String, List<Map<String, Object?>>>{};
  for (final c in (applied['created'] as List?) ?? const []) {
    if (c is! Map || c['entry'] is! String || c['todo'] is! String) {
      throw const SpecDepUpdateRefusal(
        'appliedInvalid',
        'every created todo names its entry and its todo',
      );
    }
    final entry = c['entry'] as String;
    if (!ids.contains(entry)) {
      throw SpecDepUpdateRefusal(
        'appliedInvalid',
        'the applied record names $entry, which the PRM does not have',
      );
    }
    byEntry.putIfAbsent(entry, () => []).add({
      'todo': c['todo'],
      if (c['flow'] != null) 'flow': c['flow'],
      if (c['flowStatus'] != null) 'flowStatus': c['flowStatus'],
      if (c['status'] != null) 'status': c['status'],
    });
  }
  final u = _Update(
    release,
    todos,
    ownerQuest,
    prmSource,
    interfaceBodies,
    providerReleases,
    phaseDates,
    applied: byEntry,
  );
  final entries = u.backSync();
  u.fileTodos();
  return u.finish(
    entries,
    _CheckOptions(
      unreadable,
      otherReleases,
      excusedEntries,
      gate,
      integrationAt,
    ),
  );
}

void _refuseUnreadable(SpecRelease release) {
  final error = release.dependencyChangesError;
  if (error != null) {
    throw SpecDepUpdateRefusal(
      error,
      'the dependency changes (${release.dependencyChangesPath}) do not read '
      'as YAML; nothing is written until a person repairs the block',
    );
  }
  // A block that reads, but as no list, holds no entry the update could
  // rewrite without losing what a person wrote there.
  final path = release.dependencyChangesPath;
  final text = release.prm.content(path);
  if (text == null || text.trim().isEmpty) return;
  if (release.prm.embedded(path) is List) return;
  throw SpecDepUpdateRefusal(
    'embeddedSchema',
    'the dependency changes ($path) are no list of entries; nothing is '
        'written until a person repairs the block',
  );
}

class _CheckOptions {
  const _CheckOptions(
    this.unreadable,
    this.otherReleases,
    this.excused,
    this.gate,
    this.integrationAt,
  );
  final List<String> unreadable;
  final List<SpecRelease> otherReleases;
  final Set<String> excused;
  final String? gate;
  final Map<String, SpecDocument> integrationAt;
}

/// The phase number in `phase4`, `beforePhase4`; `beforeRelease` is 9.
int? _phaseNumber(String? v) {
  if (v == null) return null;
  if (v == 'beforeRelease') return 9;
  final m = RegExp('[1-9]').firstMatch(v);
  return m == null ? null : int.parse(m.group(0)!);
}

final RegExp _date = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$');

class _Update {
  _Update(
    this.r,
    List<SpecDepTodo> todos,
    this.ownerQuest,
    this.prmSource,
    this.bodies,
    this.providerReleases,
    this.phaseDates, {
    this.applied = const {},
  }) {
    for (final t in todos) {
      final had = byRef[t.ref];
      if (had == null || (had.deleted && !t.deleted)) byRef[t.ref] = t;
    }
    stem = depUpdateIdStem(r);
  }

  final SpecRelease r;
  final String ownerQuest, prmSource;
  final Map<String, String> bodies, providerReleases, phaseDates;
  final Map<String, List<Map<String, Object?>>> applied;
  final byRef = <String, SpecDepTodo>{};
  late final String stem;

  final create = <Map<String, Object?>>[];
  final update = <Map<String, Object?>>[];
  final place = <Map<String, Object?>>[];
  final messages = <Map<String, Object?>>[];
  final writes = <Map<String, Object?>>[];

  /// The state each entry was derived to, by id.
  final states = <String, String>{};

  /// The generated items each entry holds after the back-sync, by id.
  final generated = <String, List<Map<String, Object?>>>{};

  /// The todos an entry gains ([placeIn]) or gives up ([placeOut]) because
  /// each is attributed to its own entry ([_place]).
  final placeIn = <String, List<String>>{};
  final placeOut = <String, Set<String>>{};

  /// The live groups the entries list, each with the first entry listing it.
  final groupsListed = <String, String>{};

  String get prmFile => prmSource.split('/').last;
  String get ownerFile => 'todos.$ownerQuest.todo.yaml';
  String sourceOf(SpecDependencyChange d) => 'tomspecs:$prmSource#${d.id}';

  SpecProvider? providerOf(SpecDependencyChange d) {
    for (final p in r.providers) {
      if (p.id == d.provider) return p;
    }
    return null;
  }

  bool live(SpecDepTodo? t) => t != null && !t.deleted;

  // --- Back-sync ---------------------------------------------------------

  /// The entries with the planning state brought in, in their order.
  List<Map<String, Object?>> backSync() {
    _place();
    final out = <Map<String, Object?>>[];
    for (final d in r.dependencyChanges) {
      final entry = _copy(d.entry);
      final spec = entry['spec'] is Map
          ? _copy(entry['spec'] as Map)
          : <String, Object?>{};
      entry['spec'] = spec;

      final gone = placeOut[d.id] ?? const <String>{};
      final items = <Map<String, Object?>>[
        for (final g in d.generated)
          if (!gone.contains(g.todo)) _item(g),
      ];
      for (final a in applied[d.id] ?? const <Map<String, Object?>>[]) {
        if (items.any((i) => i['todo'] == a['todo'])) continue;
        items.add(_copy(a));
      }
      for (final ref in placeIn[d.id] ?? const <String>[]) {
        if (items.any((i) => i['todo'] == ref)) continue;
        items.add({'todo': ref});
      }
      // Each item as its todo holds it now; a deleted todo keeps its item.
      for (final i in items) {
        final t = byRef['${i['todo']}'];
        if (!live(t)) continue;
        if (t!.status != null) i['status'] = t.status;
        final flow = i['flow'] as String?;
        final p = flow == null ? null : _process(t, flow);
        if (p?.status != null) i['flowStatus'] = p!.status;
      }
      // The schema's key order: todo, flow, flowStatus, status.
      for (var n = 0; n < items.length; n++) {
        final i = items[n];
        items[n] = {
          for (final k in const ['todo', 'flow', 'flowStatus', 'status'])
            if (i[k] != null) k: i[k],
        };
      }
      generated[d.id] = items;

      final provider = providerOf(d);
      final work = _workItems(d, items);
      final due = _plannedAvailability(work);
      String? providerRelease, providerStatus;
      final candidateTodo = d.form != 'candidate' || work.isEmpty
          ? null
          : byRef['${work.first['todo']}'];
      if (live(candidateTodo)) {
        final ci = candidateTodo!.changeItem;
        final hash = ci?.indexOf('#') ?? -1;
        if (ci != null && hash > 0) {
          providerRelease = ci.substring(0, hash);
          // A release whose PRM was not read keeps the status recorded.
          providerStatus =
              providerReleases[providerRelease] ??
              (providerRelease == d.providerRelease
                  ? d.providerReleaseStatus
                  : null);
        }
      }
      final state = _state(d, items, work, providerStatus);
      states[d.id] = state;

      _set(d, spec, 'generated', items.isEmpty ? null : items);
      _set(d, spec, 'state', state);
      _set(d, spec, 'plannedAvailability', due ?? d.plannedAvailability);
      // A deleted candidate keeps what was recorded.
      if (live(candidateTodo)) {
        _set(d, spec, 'providerRelease', providerRelease);
        _set(d, spec, 'providerReleaseStatus', providerStatus);
      }
      out.add(entry);

      _trackingUpdates(d, items, state, provider);
    }
    _groupTracking();
    return out;
  }

  // --- Placing added members ----------------------------------------------

  String _refIn(String quest, String id) =>
      id.contains('/') ? id : '$quest/$id';

  bool _isGroup(SpecDepTodo? t, String? itemStatus) =>
      (t?.status ?? itemStatus) == 'group';

  /// The entry whose todo `source` is: an entry of this `PRM`, else `null`.
  String? _entryOfOwnSource(String? source) {
    for (final d in r.dependencyChanges) {
      if (source == sourceOf(d)) return d.id;
    }
    return null;
  }

  /// The entry todo [t] serves, in this order: its `source` (a `tomspecs:`
  /// source names its entry or, naming another document, leaves it alone);
  /// the todo whose work filed it (`filed_by.todo`) when that is an entry's
  /// todo ([anchors]); the one entry its `blocked_by` / `dependencies` name
  /// a todo of. `null`: it cannot be attributed.
  String? _attribute(SpecDepTodo t, Map<String, String> anchors) {
    final source = t.source;
    if (source != null && source.startsWith('tomspecs:')) {
      return _entryOfOwnSource(source);
    }
    final by = t.filedByTodo == null
        ? null
        : anchors[_refIn(t.quest, t.filedByTodo!)];
    if (by != null) return by;
    final linked = {
      for (final l in [...t.blockedBy, ...t.dependencies])
        ?anchors[_refIn(t.quest, l)],
    };
    return linked.length == 1 ? linked.single : null;
  }

  /// Attributes every todo the entries hold or their groups comprise to its
  /// own entry ([_attribute]): one listed under another entry moves there,
  /// a group member no entry lists joins its entry's `generated`. A group
  /// is never attributed: a group shared by the entries of one provider is
  /// no entry's todo. What cannot be attributed stays where it is (an
  /// unlisted member is a `memberAdded` proposal).
  void _place() {
    // The filed todos: the entry their source names is theirs.
    final anchors = <String, String>{};
    final listedIn = <String, String>{};
    final candidates = <String>[];
    void candidate(String ref) {
      if (!candidates.contains(ref)) candidates.add(ref);
    }

    for (final d in r.dependencyChanges) {
      for (final g in d.generated) {
        final ref = g.todo;
        if (ref == null) continue;
        listedIn.putIfAbsent(ref, () => d.id);
        final t = byRef[ref];
        if (!live(t)) continue;
        if (_isGroup(t, g.status)) {
          groupsListed.putIfAbsent(ref, () => d.id);
          for (final m in t!.members) {
            candidate(_refIn(t.quest, m));
          }
        } else if (t!.source == sourceOf(d)) {
          anchors[ref] = d.id;
        } else {
          candidate(ref);
        }
      }
    }
    // Attributed todos anchor the ones filed by or linked to them.
    final attributed = <String, String>{};
    for (var changed = true; changed;) {
      changed = false;
      for (final ref in candidates) {
        if (attributed.containsKey(ref) || anchors.containsKey(ref)) continue;
        final t = byRef[ref];
        if (!live(t) || _isGroup(t, null)) continue;
        final entry = _attribute(t!, {...anchors, ...attributed});
        if (entry == null) continue;
        attributed[ref] = entry;
        changed = true;
      }
    }
    for (final ref in candidates) {
      final entry = attributed[ref];
      final listed = listedIn[ref];
      if (entry == null || listed == entry) continue;
      if (listed != null) placeOut.putIfAbsent(listed, () => {}).add(ref);
      placeIn.putIfAbsent(entry, () => []).add(ref);
    }
  }

  /// The tracking flow of every group the entries list, derived from the
  /// entries its members serve ([depGroupTrackingStatus]); a group whose
  /// members serve no entry takes the entry listing it.
  void _groupTracking() {
    for (final MapEntry(key: ref, value: listing) in groupsListed.entries) {
      final g = byRef[ref]!;
      final members = {for (final m in g.members) _refIn(g.quest, m)};
      final entries = [
        for (final MapEntry(key: id, value: items) in generated.entries)
          if (items.any(
            (i) => i['todo'] != ref && members.contains('${i['todo']}'),
          ))
            id,
      ];
      final statuses = [
        for (final e in entries.isEmpty ? [listing] : entries)
          ?kDepTrackingStatusOfState[states[e]],
      ];
      final status = depGroupTrackingStatus(statuses);
      if (status == null) continue;
      if (_process(g, '$kDepTrackingFlow@$ownerQuest')?.status == status) {
        continue;
      }
      update.add({
        'entry': listing,
        'todo': ref,
        'quest': g.quest,
        'file': 'todos.${g.quest}.todo.yaml',
        'fields': {
          'processes': [
            {
              'process': kDepTrackingFlow,
              'owner': ownerQuest,
              'status': status,
            },
          ],
        },
      });
    }
  }

  Map<String, Object?> _item(SpecGeneratedTodo g) => {
    if (g.todo != null) 'todo': g.todo,
    if (g.flow != null) 'flow': g.flow,
    if (g.flowStatus != null) 'flowStatus': g.flowStatus,
    if (g.status != null) 'status': g.status,
  };

  SpecDepTodoProcess? _process(SpecDepTodo t, String flow) {
    final at = flow.indexOf('@');
    final process = at < 0 ? flow : flow.substring(0, at);
    final owner = at < 0 ? null : flow.substring(at + 1);
    SpecDepTodoProcess? found;
    for (final p in t.processes) {
      if (p.process == process &&
          (owner == null || (p.owner ?? t.quest) == owner)) {
        found = p;
      }
    }
    return found;
  }

  /// The items whose todos do the work: every item but a group's for a
  /// change entry, else the first that is no group (the update writes the
  /// primary todo first).
  List<Map<String, Object?>> _workItems(
    SpecDependencyChange d,
    List<Map<String, Object?>> items,
  ) {
    final work = [
      for (final i in items)
        if (i['status'] != 'group') i,
    ];
    if (d.form == 'change' || work.isEmpty) return work;
    return [work.first];
  }

  /// The latest `due` of the live work todos, or `null`.
  String? _plannedAvailability(List<Map<String, Object?>> work) {
    String? latest;
    for (final i in work) {
      final t = byRef['${i['todo']}'];
      final due = live(t) ? t!.due : null;
      if (due == null || !_date.hasMatch(due)) continue;
      if (latest == null || due.compareTo(latest) > 0) latest = due;
    }
    return latest;
  }

  /// The entry's state (`tom_specs_release_cycles.md` §RCY-DEP-BAC), the
  /// first rule that holds:
  ///
  /// 1. `withdrawn`: the owner cancelled the entry;
  /// 2. `to-file`: nothing is filed;
  /// 3. the recorded state (else `filed`): no work todo is live (deleted:
  ///    a proposal asks whether to refile or to mark it refused);
  /// 4. `refused`: a work todo failed or is cancelled, or its flow is
  ///    `refused` / `rejected`;
  /// 5. `available`: a candidate's provider release is `released`; for the
  ///    other forms every work todo is completed;
  /// 6. `in-work`: a candidate's provider release is `inWork`; for a
  ///    change or a fork a work todo is in progress or completed;
  /// 7. `agreed`: a candidate taken into a provider release; for the other
  ///    forms a flow at `agreed`;
  /// 8. `accepted`: a work todo's flow at `accepted`;
  /// 9. `filed`.
  String _state(
    SpecDependencyChange d,
    List<Map<String, Object?>> items,
    List<Map<String, Object?>> work,
    String? providerStatus,
  ) {
    if (d.status == 'cancelled') return 'withdrawn';
    if (items.isEmpty) return 'to-file';
    final todos = [
      for (final i in work)
        if (live(byRef['${i['todo']}'])) byRef['${i['todo']}']!,
    ];
    if (todos.isEmpty) return d.state ?? 'filed';
    final flows = [
      for (final i in work)
        if (i['flowStatus'] != null) '${i['flowStatus']}',
    ];
    if (todos.any((t) => t.status == 'failed' || t.status == 'cancelled') ||
        flows.any(kDepRefusedFlowStatuses.contains)) {
      return 'refused';
    }
    final candidate = d.form == 'candidate';
    if (candidate
        ? providerStatus == 'released'
        : todos.every((t) => t.status == 'completed')) {
      return 'available';
    }
    // Only a change or our fork's change is worked in the todo itself; a
    // negotiation or a watch in progress is no work on the interface.
    final worked = d.form == 'change' || d.form == 'fork';
    if (candidate
        ? providerStatus == 'inWork'
        : worked &&
              todos.any(
                (t) => t.status == 'in-progress' || t.status == 'completed',
              )) {
      return 'in-work';
    }
    if (candidate ? providerStatus != null : flows.contains('agreed')) {
      return 'agreed';
    }
    if (flows.contains('accepted')) return 'accepted';
    return 'filed';
  }

  /// Sets [key] of [spec] to [value] (`null` removes it) and records the
  /// write when the value changed.
  void _set(
    SpecDependencyChange d,
    Map<String, Object?> spec,
    String key,
    Object? value,
  ) {
    final old = spec[key];
    if (_same(old, value)) return;
    if (value == null) {
      spec.remove(key);
    } else {
      spec[key] = value;
    }
    writes.add({'entry': d.id, 'field': 'spec.$key', 'old': old, 'new': value});
  }

  /// The owner's tracking flow follows the entry's state
  /// ([kDepTrackingStatusOfState]) on every live todo it filed but a group
  /// ([_groupTracking] derives a group's); a todo whose `source` names an
  /// earlier `PRM` (the entry moved here), or none when [_place] placed it
  /// here, is pointed at this one. Nothing
  /// else of a filed todo is set: its title, description and body are the
  /// provider's to edit.
  void _trackingUpdates(
    SpecDependencyChange d,
    List<Map<String, Object?>> items,
    String state,
    SpecProvider? provider,
  ) {
    var told = false;
    for (final i in items) {
      final ref = '${i['todo']}';
      final t = byRef[ref];
      if (!live(t) || _isGroup(t, null)) continue;
      final fields = <String, Object?>{};
      final tracking = _process(t!, '$kDepTrackingFlow@$ownerQuest');
      final status = kDepTrackingStatusOfState[state];
      if (status != null && tracking?.status != status) {
        fields['processes'] = [
          {'process': kDepTrackingFlow, 'owner': ownerQuest, 'status': status},
        ];
      }
      final source = sourceOf(d);
      if (t.source != source &&
          (_movedHere(t.source, d) ||
              (t.source == null &&
                  (placeIn[d.id] ?? const []).contains(ref)))) {
        fields['source'] = source;
      }
      if (fields.isEmpty) continue;
      update.add({
        'entry': d.id,
        'todo': ref,
        'quest': t.quest,
        'file': 'todos.${t.quest}.todo.yaml',
        'fields': fields,
      });
      if (state == 'withdrawn' && !told && provider?.quest != null) {
        told = true;
        messages.add({
          'entry': d.id,
          'to': 'questMaster',
          'quest': provider!.quest,
          'text':
              '${r.label} withdrew its dependency change ${d.id} '
              '(${d.title ?? d.interface}); the todos filed for it '
              'are no longer needed by ${r.label}.',
        });
      }
    }
  }

  /// Whether [source] names entry [d]'s id in another release's `PRM` of
  /// the same product folder: the entry moved to this `PRM`.
  bool _movedHere(String? source, SpecDependencyChange d) {
    if (source == null || !source.startsWith('tomspecs:')) return false;
    final hash = source.lastIndexOf('#');
    if (hash < 0) return false;
    final file = source.substring('tomspecs:'.length, hash);
    final here = prmSource.split('/releases/');
    final there = file.split('/releases/');
    return here.length == 2 &&
        there.length == 2 &&
        here.first == there.first &&
        file != prmSource;
  }

  // --- Filing ------------------------------------------------------------

  /// The plan's `create` and `place` for every entry nothing was filed for.
  void fileTodos() {
    final groups = <String, String>{}; // provider → group key or ref
    for (final d in r.dependencyChanges) {
      if (d.status != 'cancelled' &&
          d.form == 'change' &&
          (generated[d.id] ?? const []).isNotEmpty) {
        for (final i in generated[d.id]!) {
          final t = byRef['${i['todo']}'];
          if (i['status'] == 'group' && live(t)) {
            groups.putIfAbsent(d.provider ?? '', () => '${i['todo']}');
          }
        }
      }
    }
    for (final d in r.dependencyChanges) {
      if (d.status == 'cancelled') continue;
      if ((generated[d.id] ?? const []).isNotEmpty) continue;
      final provider = providerOf(d);
      switch (d.form) {
        case 'candidate':
          _candidate(d, provider);
        case 'change':
          _change(d, provider, groups);
        case 'fork':
          _fork(d, provider);
        case 'negotiation':
          _negotiation(d, provider);
        case 'product':
          _product(d, provider);
      }
    }
  }

  String _name(SpecProvider? p) => p?.name ?? p?.id ?? 'the provider';

  /// The date [phase] of this release's phase plan: null for an entry a
  /// later release needs, whose phases are that release's.
  String? _dueOf(SpecDependencyChange d, String? phase) {
    if (d.neededByOtherRelease(r.release.version)) return null;
    final n = _phaseNumber(phase);
    return n == null ? null : phaseDates['phase$n'];
  }

  Map<String, Object?> _todo(
    SpecDependencyChange d,
    String role,
    String title, {
    List<Map<String, Object?>> flows = const [],
    bool body = false,
    bool userAction = false,
    String? due,
    Map<String, Object?>? remind,
    List<Map<String, Object?>>? reminders,
    String? group,
    String? category,
    bool optional = false,
    bool primary = false,
  }) {
    final b = body ? bodies[d.id] : null;
    return {
      'key': '${d.id}/$role',
      'entry': d.id,
      'role': role,
      'quest': ownerQuest,
      'file': ownerFile,
      'stem': stem,
      'title': title,
      if (d.entry['description'] is String)
        'description': d.entry['description'],
      if (b != null) ...{'body': b, 'body_type': kDepFragmentMediaType},
      'source': sourceOf(d),
      if (category != null) 'category': category,
      if (userAction) 'user_action': true,
      if (due != null) 'due': due,
      if (remind != null) 'remind': remind,
      if (reminders != null) 'reminders': reminders,
      if (group != null) 'group': group,
      if (optional) 'optional': true,
      if (primary) 'primary': true,
      'processes': [
        {'process': kDepTrackingFlow, 'owner': ownerQuest},
        ...flows,
      ],
      'on_event': kDepUpdateOnEvent,
    };
  }

  void _candidate(SpecDependencyChange d, SpecProvider? p) {
    final quest = p?.quest;
    final flow = p?.flow ?? 'candidate';
    final todo = _todo(
      d,
      'candidate',
      d.title ?? d.id,
      body: true,
      category: 'A',
      due: _dueOf(d, d.byContract),
      primary: true,
      flows: [
        {'process': flow, 'owner': ?quest},
      ],
    );
    create.add(todo);
    place.add({
      'entry': d.id,
      'kind': 'candidatesGroup',
      'target': todo['key'],
      'quest': quest,
      'file': quest == null ? null : 'todos.$quest.todo.yaml',
      'provider': d.provider,
      'detail':
          'a reference todo to the candidate in the candidates group of '
          '${_name(p)}, through its candidates write path',
    });
  }

  void _change(
    SpecDependencyChange d,
    SpecProvider? p,
    Map<String, String> groups,
  ) {
    final key = d.provider ?? '';
    var group = groups[key];
    if (group == null) {
      group = 'group/$key';
      groups[key] = group;
      // By position, then in written order (a stable sort).
      final written = [
        for (final s in r.syncPoints)
          if (s.partnerProduct == d.provider) s,
      ];
      final order = [for (var n = 0; n < written.length; n++) n]
        ..sort((a, b) {
          final by = (_phaseNumber(written[a].position) ?? 9).compareTo(
            _phaseNumber(written[b].position) ?? 9,
          );
          return by != 0 ? by : a.compareTo(b);
        });
      final points = [for (final n in order) written[n]];
      create.add({
        'key': group,
        'entry': d.id,
        'role': 'group',
        'quest': ownerQuest,
        'file': ownerFile,
        'stem': stem,
        'title': 'Dependency changes of ${r.label} at ${_name(p)}',
        'status': 'group',
        'source': sourceOf(d),
        'members': <String>[],
        'phases': [
          for (final s in points)
            {'moment': s.id, 'position': s.position, 'members': <String>[]},
        ],
        'processes': [
          {'process': kDepTrackingFlow, 'owner': ownerQuest},
        ],
        'on_event': kDepUpdateOnEvent,
      });
      place.add({
        'entry': d.id,
        'kind': 'questMaster',
        'target': group,
        'quest': p?.quest,
        'file': p?.quest == null ? null : 'todos.${p!.quest}.todo.yaml',
        'provider': d.provider,
        'detail':
            'a reference todo to the group in the quest of ${_name(p)}, '
            'delivered as a request to its quest master, who places it in '
            'its own lane',
      });
    }
    final member = _todo(
      d,
      'change',
      d.title ?? d.id,
      body: true,
      group: group,
      due: _dueOf(d, d.byImplementation),
      primary: true,
      flows: [
        if (p?.flow != null) {'process': p!.flow, 'owner': ?p.quest},
      ],
    );
    create.add(member);
    for (final c in create) {
      if (c['key'] != group) continue;
      (c['members'] as List<String>).add('${member['key']}');
      final phases = (c['phases'] as List).cast<Map<String, Object?>>();
      if (phases.isEmpty) continue;
      final contract = _phaseNumber(d.byContract) ?? 4;
      final at = phases.firstWhere(
        (ph) => (_phaseNumber(ph['position'] as String?) ?? 9) >= contract,
        orElse: () => phases.last,
      );
      (at['members'] as List<String>).add('${member['key']}');
    }
  }

  void _fork(SpecDependencyChange d, SpecProvider? p) {
    final title = d.title ?? d.id;
    final due = _dueOf(d, d.byImplementation);
    create
      ..add(_todo(d, 'change', title, body: true, primary: true, due: due))
      ..add(
        _todo(
          d,
          'pullRequest',
          'File the pull request upstream: $title',
          userAction: true,
          flows: [
            {'process': 'pull-request', 'owner': ownerQuest},
          ],
        ),
      )
      ..add(
        _todo(
          d,
          'recheck',
          'Re-check what upstream did: $title',
          due: due,
          reminders: due == null
              ? null
              : [
                  {'before': 'P7D', 'time': '09:00'},
                ],
          remind: due == null ? {'rule': 'weekly'} : null,
        ),
      );
  }

  void _negotiation(SpecDependencyChange d, SpecProvider? p) {
    create.add(
      _todo(
        d,
        'negotiation',
        'Negotiate with ${_name(p)}: ${d.title ?? d.id}',
        body: true,
        userAction: true,
        primary: true,
        due: _dueOf(d, d.byContract),
        flows: [
          {'process': 'negotiation', 'owner': ownerQuest},
        ],
      ),
    );
  }

  void _product(SpecDependencyChange d, SpecProvider? p) {
    create
      ..add(
        _todo(
          d,
          'watch',
          'Watch the releases of ${_name(p)}: ${d.title ?? d.id}',
          primary: true,
          remind: {'rule': 'monthly'},
        ),
      )
      ..add(
        _todo(
          d,
          'request',
          'Ask ${_name(p)}: ${d.title ?? d.id}',
          body: true,
          userAction: true,
          optional: true,
        ),
      );
  }

  // --- The check, the proposals, the derived ------------------------------

  SpecDepUpdateResult finish(
    List<Map<String, Object?>> entries,
    _CheckOptions o,
  ) {
    final after = writes.isEmpty ? r : _reread(entries);
    final check = checkDependencies(
      after,
      todos: [...byRef.values],
      unreadable: o.unreadable,
      otherReleases: o.otherReleases,
      excusedEntries: o.excused,
      gate: o.gate,
      prmFile: prmFile,
      integrationAt: o.integrationAt,
    );
    final plan = SpecDepUpdatePlan(
      release: r.label,
      prm: prmSource,
      ownerQuest: ownerQuest,
      idStem: stem,
      create: create,
      update: update,
      place: place,
      proposals: _proposals(check),
      messages: messages,
      derived: _derived(),
      prmWrites: writes,
      check: check,
    );
    return SpecDepUpdateResult(plan, entries, r.dependencyChangesPath);
  }

  /// The release with [entries] written into a copy of its `PRM`.
  SpecRelease _reread(List<Map<String, Object?>> entries) {
    final prm = SpecDocument()..loadJson(r.prm.toJson());
    prm.setEmbedded(r.dependencyChangesPath, entries, model: r.set.model);
    return SpecRelease.read(
      SpecDocumentSet(r.set.model, {
        for (final n in r.set.names) n: n == r.prmName ? prm : r.set[n]!,
      }),
    )!;
  }

  /// The live group the entries list that comprises [todo], or `null`.
  String? _groupOf(String? todo) {
    for (final ref in groupsListed.keys) {
      final g = byRef[ref]!;
      if (g.members.any((m) => _refIn(g.quest, m) == todo)) return ref;
    }
    return null;
  }

  List<Map<String, Object?>> _proposals(SpecDepCheckResult check) {
    final out = <Map<String, Object?>>[];
    for (final f in check.findings) {
      final t = f.todo == null ? null : byRef[f.todo];
      switch (f.code) {
        case SpecDepCheckCode.depBodyDrift:
          final ours = bodies[f.entry];
          final negotiation = t?.processes.any(
            (p) =>
                p.process == 'negotiation' &&
                kDepNegotiationOutcomes.contains(p.status),
          );
          final kind = f.side == 'ours'
              ? SpecDepProposalKind.bodyRefresh
              : (negotiation ?? false)
              ? SpecDepProposalKind.negotiationOutcome
              : SpecDepProposalKind.interfaceChanged;
          out.add({
            'kind': kind.name,
            'entry': f.entry,
            'todo': f.todo,
            'concerns': 'text',
            'side': f.side,
            'ours': ours,
            'theirs': t?.body,
            'options': kind == SpecDepProposalKind.bodyRefresh
                ? ['send', 'keep']
                : ['adopt', 'keep'],
            'detail': f.detail,
          });
        case SpecDepCheckCode.depAddedTodo:
          out.add({
            'kind': SpecDepProposalKind.memberAdded.name,
            'entry': f.entry,
            'todo': f.todo,
            'group': _groupOf(f.todo),
            'concerns': 'todo',
            'ours': null,
            'theirs': f.todo,
            'options': ['newEntry', 'addToEntry', 'ignore'],
            'detail': f.detail,
          });
        case SpecDepCheckCode.depRefDeleted:
          out.add({
            'kind': SpecDepProposalKind.todoDeleted.name,
            'entry': f.entry,
            'todo': f.todo,
            'concerns': 'todo',
            'ours': f.todo,
            'theirs': null,
            'options': ['refile', 'markRefused'],
            'detail': f.detail,
          });
        default:
          break;
      }
    }
    return out;
  }

  /// The features the entries are needed by, each takeable when every entry
  /// it needs is agreed (`agreed`, `in-work`, `available`); the stages, each
  /// ready when every feature of it is takeable and every entry it needs
  /// directly is agreed. Withdrawn entries need nothing.
  Map<String, Object?> _derived() {
    final active = [
      for (final d in r.dependencyChanges)
        if (states[d.id] != 'withdrawn') d,
    ];
    final itemFeatures = <String, List<String>>{
      for (final i in r.changeItems)
        if (!kLeftItemStatuses.contains(i.status)) i.id: i.features,
    };
    final needs = <String, List<String>>{};
    void need(String feature, String entry) {
      final l = needs.putIfAbsent(feature, () => []);
      if (!l.contains(entry)) l.add(entry);
    }

    for (final d in active) {
      for (final f in d.neededByFeatures) {
        need(f, d.id);
      }
      for (final c in d.neededByChangeItems) {
        final local = c.contains('#') ? c.split('#').last : c;
        for (final f in itemFeatures[local] ?? const <String>[]) {
          need(f, d.id);
        }
      }
    }
    for (final fs in itemFeatures.values) {
      for (final f in fs) {
        needs.putIfAbsent(f, () => []);
      }
    }
    bool agreed(String entry) => kDepAgreedStates.contains(states[entry]);
    final features = [
      for (final f in needs.keys.toList()..sort())
        {
          'feature': f,
          'takeable': needs[f]!.every(agreed),
          'entries': needs[f],
          'waitingFor': [
            for (final e in needs[f]!)
              if (!agreed(e)) e,
          ],
        },
    ];
    final takeable = {
      for (final f in features)
        if (f['takeable'] == true) f['feature'] as String,
    };

    final stageFeatures = <String, List<String>>{};
    final stageEntries = <String, List<String>>{};
    void add(Map<String, List<String>> m, String stage, String v) {
      final l = m.putIfAbsent(stage, () => []);
      if (!l.contains(v)) l.add(v);
    }

    for (final i in r.changeItems) {
      if (kLeftItemStatuses.contains(i.status)) continue;
      for (final s in i.stages) {
        stageFeatures.putIfAbsent(s, () => []);
        for (final f in i.features) {
          add(stageFeatures, s, f);
        }
      }
    }
    final bp = r.blueprint;
    if (bp != null) {
      for (final form in bp.formPaths) {
        final m = RegExp(r'/STAGE-STAG-LST-([0-9]+)(/|$)').firstMatch(form);
        if (m == null) continue;
        final item = form.substring(0, m.end - (m.group(2)!.isEmpty ? 0 : 1));
        final id = bp.itemSectionId(item) ?? 'STAGE-STAG-${m.group(1)}';
        final included = bp.formField(form, 'includedFeatures');
        if (included == null) continue;
        for (final f in splitReleaseList(included)) {
          add(stageFeatures, id, f);
        }
      }
    }
    for (final d in active) {
      for (final s in d.neededByStages) {
        add(stageEntries, s, d.id);
        stageFeatures.putIfAbsent(s, () => []);
      }
    }
    final stages = [
      for (final s in stageFeatures.keys.toList()..sort())
        () {
          final fs = stageFeatures[s]!..sort();
          final es = stageEntries[s] ?? const <String>[];
          final waiting = [
            for (final f in fs)
              if (!takeable.contains(f) && needs.containsKey(f)) f,
          ];
          final entries = [
            for (final e in es)
              if (!agreed(e)) e,
          ];
          return <String, Object?>{
            'stage': s,
            'ready': waiting.isEmpty && entries.isEmpty,
            'features': fs,
            'waitingFor': [...waiting, ...entries],
          };
        }(),
    ];
    return {'features': features, 'stages': stages};
  }
}

Map<String, Object?> _copy(Map m) => {
  for (final e in m.entries) '${e.key}': _copyValue(e.value),
};

Object? _copyValue(Object? v) => switch (v) {
  Map() => _copy(v),
  List() => [for (final x in v) _copyValue(x)],
  _ => v,
};

bool _same(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !_same(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
