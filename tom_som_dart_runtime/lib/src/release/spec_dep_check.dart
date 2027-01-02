/// The dependency double check (`tom_specs_release_cycles.md`, the
/// dependency changes; `tomspecs :spec-dep-check`): the two records of every
/// dependency change and every change item — the release document `PRM` and
/// the todo files — compared, read-only.
///
/// The `PRM` side is a [SpecRelease]; the todo side is a neutral snapshot,
/// [SpecDepTodo], which the caller reads from the todo files (the CLI through
/// `tom_todo_model`), so the check itself reads no file and runs alike in
/// every runtime.
library;

import '../spec_document.dart';
import '../spec_document_yaml.dart';
import '../spec_meta.dart';
import '../spec_meta_bridge.dart';
import '../spec_model.dart';
import 'spec_consolidate.dart' show kTakenItemStatuses;
import 'spec_release.dart';
import 'spec_release_checks.dart';
import 'spec_diff.dart';
import 'spec_sync_check.dart' show alignExtract, extractBodyDocuments;

/// The code of a double-check finding.
enum SpecDepCheckCode {
  /// A dependency change with no generated todo that resolves to a live
  /// record (an entry absent at `--since` is excused).
  depNotFiled,

  /// A todo whose `source` names an entry of this `PRM` that does not exist.
  depOrphanTodo,

  /// An entry's recorded status or flow status differs from its todo's, or a
  /// generated todo's `source` names another entry and is not accepted as
  /// shared.
  depStateMismatch,

  /// A generated todo's body (its interface extract) differs from the
  /// current interface section; `side` says who changed it.
  depBodyDrift,

  /// A member of a generated group that no entry lists.
  depAddedTodo,

  /// A taken item or feature needs a dependency change that is not ready by
  /// the gate (or, without a gate, not planned available by the release).
  depNotAvailable,

  /// An entry no change item, feature or stage needs.
  depUnneeded,

  /// An interface of the integration specification naming a provider, with
  /// no dependency change for it and not offered as is.
  depMissing,

  /// A generated todo resolving to a deleted record.
  depRefDeleted,

  /// A change item whose `todo` does not resolve.
  ciNoTodo,

  /// A todo whose `change_item` names an item this `PRM` lacks, or one
  /// dropped or moved.
  ciTodoNotInSet,

  /// An item taken or later whose todo is cancelled, or one delivered whose
  /// todo is open.
  ciStateMismatch,

  /// Two todos naming one change item.
  ciTwoTodos,

  /// A todo file that does not parse.
  todoFileUnreadable,
}

/// The process entry of a todo as the check reads it: a state-only process
/// (a flow) with its status.
class SpecDepTodoProcess {
  /// The process id, its owner quest (absent: the todo's own) and status.
  final String process;

  /// The quest whose flow it is; `null` for the todo's own quest.
  final String? owner;

  /// Its status, as written.
  final String? status;

  /// Every part.
  const SpecDepTodoProcess(this.process, {this.owner, this.status});

  /// Reads one `processes` entry as the todo file holds it.
  factory SpecDepTodoProcess.fromJson(Map<String, Object?> json) =>
      SpecDepTodoProcess(
        '${json['process']}',
        owner: json['owner'] as String?,
        status: json['status'] as String?,
      );
}

/// One todo as the double check reads it: a record of the quests' todo
/// files (live, archived or deleted), pointers already resolved.
class SpecDepTodo {
  /// `<quest>/<id>`.
  final String ref;

  /// The fields the check reads, as written.
  final String? status, source, changeItem, body, bodyType;

  /// Its `due` date, as written (the provider's expected availability).
  final String? due;

  /// The file it was read from (for the reader).
  final String? file;

  /// Whether the record is deleted (in a `-deleted` sibling).
  final bool deleted;

  /// Its `processes` entries.
  final List<SpecDepTodoProcess> processes;

  /// A group's members (`comprised_of`), each `<quest>/<id>`.
  final List<String> members;

  /// Its title and description, as written (the candidates sync compares
  /// them with the specification).
  final String? title, description;

  /// Its group kind (`candidates` for a product's candidates group) and the
  /// product it belongs to, as written.
  final String? groupKind, product;

  /// The todos blocking it (`blocked_by`), as written.
  final List<String> blockedBy;

  /// The todos it depends on inside its group (`dependencies`), as written.
  final List<String> dependencies;

  /// The todo whose work filed it (`filed_by.todo`), as written: `<quest>/<id>`
  /// or a bare id of its own quest.
  final String? filedByTodo;

  /// Every part.
  const SpecDepTodo({
    required this.ref,
    this.status,
    this.source,
    this.changeItem,
    this.body,
    this.bodyType,
    this.due,
    this.file,
    this.deleted = false,
    this.processes = const [],
    this.members = const [],
    this.title,
    this.description,
    this.groupKind,
    this.product,
    this.blockedBy = const [],
    this.dependencies = const [],
    this.filedByTodo,
  });

  /// The quest part of [ref].
  String get quest => ref.contains('/') ? ref.split('/').first : '';

  /// Reads the snapshot form the conformance cases use.
  factory SpecDepTodo.fromJson(Map<String, Object?> json) => SpecDepTodo(
    ref: '${json['ref']}',
    status: json['status'] as String?,
    source: json['source'] as String?,
    changeItem: json['change_item'] as String?,
    body: json['body'] as String?,
    bodyType: json['body_type'] as String?,
    due: json['due'] as String?,
    file: json['file'] as String?,
    deleted: json['deleted'] == true,
    processes: [
      for (final p in (json['processes'] as List?) ?? const [])
        SpecDepTodoProcess.fromJson((p as Map).cast<String, Object?>()),
    ],
    members: [for (final m in (json['members'] as List?) ?? const []) '$m'],
    title: json['title'] as String?,
    description: json['description'] as String?,
    groupKind: json['group_kind'] as String?,
    product: json['product'] as String?,
    blockedBy: [
      for (final b in (json['blocked_by'] as List?) ?? const []) '$b',
    ],
    dependencies: [
      for (final b in (json['dependencies'] as List?) ?? const []) '$b',
    ],
    filedByTodo: switch (json['filed_by']) {
      final Map m when m['todo'] != null => '${m['todo']}',
      _ => null,
    },
  );
}

/// One finding of the double check.
class SpecDepCheckFinding {
  /// Which check found it.
  final SpecDepCheckCode code;

  /// The dependency change (`DEP-<n>`) or change item (`CHI-ITEM-<n>`) it
  /// concerns, and the todo (`<quest>/<id>`) or file.
  final String? entry, item, todo;

  /// For [SpecDepCheckCode.depBodyDrift]: `ours`, `theirs`, `both`, or
  /// `unknown` when the section at the extract's commit was not given.
  final String? side;

  /// Prose for the reader.
  final String detail;

  /// Every part.
  const SpecDepCheckFinding(
    this.code,
    this.detail, {
    this.entry,
    this.item,
    this.todo,
    this.side,
  });

  /// The canonical JSON form (absent parts left out).
  Map<String, Object?> toJson() => {
    'code': code.name,
    if (entry != null) 'entry': entry,
    if (item != null) 'item': item,
    if (todo != null) 'todo': todo,
    if (side != null) 'side': side,
    'detail': detail,
  };

  @override
  String toString() =>
      '[${code.name}] ${entry ?? item ?? todo ?? ''}'
      '${side == null ? '' : ' ($side)'}: $detail';
}

/// The result: the findings in check order.
class SpecDepCheckResult {
  /// The findings.
  final List<SpecDepCheckFinding> findings;

  /// Every part.
  const SpecDepCheckResult(this.findings);

  /// `clean` or `findings`.
  String get outcome => findings.isEmpty ? 'clean' : 'findings';

  /// `{outcome, findings}`.
  Map<String, Object?> toJson() => {
    'outcome': outcome,
    'findings': [for (final f in findings) f.toJson()],
  };
}

/// The media type of an interface extract (SOM §12.9).
const kDepFragmentMediaType = 'application/vnd.tom.tomspecs.fragment+yaml';

/// The flow statuses of a filed todo at which the interface is agreed: the
/// negotiation's `agreed`, a candidate's or pull request's `accepted`.
const List<String> kDepAgreedFlowStatuses = ['agreed', 'accepted'];

/// The todo statuses of an open todo.
const List<String> kOpenTodoStatuses = [
  'not-started',
  'in-progress',
  'blocked',
  'decision-needed',
  'failed',
  'waiting-for-repeat',
  'group',
];

/// The phase number a gate is followed by: `G<n>.1` stays in phase `n`
/// (its `.2` part follows), `G<n>` and `G<n>.2` lead to `n + 1`; the release
/// gates `GS`, `GE`, `GR` lead past every phase (9). `null` for anything
/// else.
int? phaseAfterGate(String gate) {
  final g = gate.trim().toUpperCase();
  if (g == 'GS' || g == 'GE' || g == 'GR') return 9;
  final m = RegExp(r'^G([0-8])(?:\.([12]))?$').firstMatch(g);
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  return m.group(2) == '1' ? n : n + 1;
}

int _phaseNumber(String? phase, int fallback) {
  final m = phase == null ? null : RegExp(r'[1-8]').firstMatch(phase);
  return m == null ? fallback : int.parse(m.group(0)!);
}

/// Runs the double check of [release] against [todos].
///
/// - [unreadable]: the todo files that did not parse
///   ([SpecDepCheckCode.todoFileUnreadable]).
/// - [otherReleases]: the product's other open `PRM`s (`--prm-set`): a
///   generated todo whose `source` names one of their entries is accepted
///   when that entry names the same interface and the body shows no drift.
/// - [excusedEntries]: the entry ids absent at `--since`, never
///   [SpecDepCheckCode.depNotFiled].
/// - [gate]: the gate the check runs before (`G3.2`, `GR`, …); decides
///   [SpecDepCheckCode.depNotAvailable] by phase ([phaseAfterGate]).
/// - [prmFile]: the file name of the `PRM` (`<product>.prm.tomspecs.yaml`),
///   which a generated todo's `source` ends with before `#DEP-<n>`.
/// - [integrationAt]: the integration specification at a commit, by commit,
///   for the side of a drift.
///
/// The integration specification (`IIS`) and the Blueprint are read from the
/// release's set when it holds them; without the `IIS` the drift and the
/// missing-dependency checks do not run.
SpecDepCheckResult checkDependencies(
  SpecRelease release, {
  required List<SpecDepTodo> todos,
  List<String> unreadable = const [],
  List<SpecRelease> otherReleases = const [],
  Set<String> excusedEntries = const {},
  String? gate,
  String? prmFile,
  Map<String, SpecDocument> integrationAt = const {},
}) => _DepCheck(
  release,
  todos,
  otherReleases,
  excusedEntries,
  gate,
  prmFile,
  integrationAt,
).run(unreadable);

class _DepCheck {
  _DepCheck(
    this.r,
    List<SpecDepTodo> todos,
    this.others,
    this.excused,
    this.gate,
    this.prmFile,
    this.integrationAt,
  ) {
    for (final t in todos) {
      // A live record wins over an archived or deleted one of the same id.
      final had = byRef[t.ref];
      if (had == null || (had.deleted && !t.deleted)) byRef[t.ref] = t;
    }
    final model = r.set.model;
    final iisName = r.set.nameOf('IIS');
    iis = iisName == null ? null : r.set[iisName];
    if (iis != null) {
      final type = r.set.roots.firstWhere((t) => r.set.nameOf(t) == iisName);
      tree = buildSomMetaTree(model, rootType: type);
    }
  }

  final SpecRelease r;
  final List<SpecRelease> others;
  final Set<String> excused;
  final String? gate;
  final String? prmFile;
  final Map<String, SpecDocument> integrationAt;
  final byRef = <String, SpecDepTodo>{};
  SpecDocument? iis;
  SomMetaTree? tree;
  final out = <SpecDepCheckFinding>[];

  SpecModel get model => r.set.model;

  void add(
    SpecDepCheckCode code,
    String detail, {
    String? entry,
    String? item,
    String? todo,
    String? side,
  }) => out.add(
    SpecDepCheckFinding(
      code,
      detail,
      entry: entry,
      item: item,
      todo: todo,
      side: side,
    ),
  );

  bool live(SpecDepTodo? t) => t != null && !t.deleted;

  SpecDepCheckResult run(List<String> unreadable) {
    for (final f in unreadable) {
      add(
        SpecDepCheckCode.todoFileUnreadable,
        'the todo file $f does not parse; its todos are not checked',
        todo: f,
      );
    }
    _entries();
    _orphans();
    _addedMembers();
    _missing();
    _changeItems();
    return SpecDepCheckResult(out);
  }

  // --- Dependency changes -------------------------------------------------

  /// The entry a `source` names when it names this `PRM`: `DEP-<n>`, else
  /// `null` (another document, or no `tomspecs:` anchor).
  String? _entryOfSource(String? source, {SpecRelease? of}) {
    final rel = of ?? r;
    if (source == null || !source.startsWith('tomspecs:')) return null;
    final hash = source.lastIndexOf('#');
    if (hash < 0) return null;
    final file = source.substring('tomspecs:'.length, hash);
    final version = rel.release.version ?? '';
    final name = rel == r ? prmFile : null;
    final inRelease =
        file.contains('/releases/$version/') ||
        file.startsWith('releases/$version/');
    final named = name == null
        ? file.endsWith('.prm.tomspecs.yaml')
        : file.split('/').last == name;
    return inRelease && named ? source.substring(hash + 1) : null;
  }

  void _entries() {
    for (final d in r.dependencyChanges) {
      if (d.status == 'cancelled') continue;
      final resolving = [
        for (final g in d.generated)
          if (live(byRef[g.todo])) g,
      ];
      for (final g in d.generated) {
        final t = byRef[g.todo];
        if (t != null && t.deleted) {
          add(
            SpecDepCheckCode.depRefDeleted,
            'the generated todo ${g.todo} resolves to a deleted record',
            entry: d.id,
            todo: g.todo,
          );
        }
      }
      if (resolving.isEmpty && !excused.contains(d.id)) {
        add(
          SpecDepCheckCode.depNotFiled,
          d.generated.isEmpty
              ? 'no todo was filed for the dependency change'
              : 'none of its generated todos (${d.generated.map((g) => g.todo).join(', ')}) resolves to a live record',
          entry: d.id,
        );
      }
      for (final g in resolving) {
        final t = byRef[g.todo]!;
        _state(d, g, t);
        _drift(d, t);
      }
      // An entry a later release needs is filed now and checked like the
      // others, but neither needed by nor counted for this release's gate.
      if (d.neededByOtherRelease(r.release.version)) continue;
      _needed(d);
      _available(d);
    }
  }

  void _state(SpecDependencyChange d, SpecGeneratedTodo g, SpecDepTodo t) {
    final own = _entryOfSource(t.source);
    if (own != d.id) {
      if (!_sharedAccepted(d, t)) {
        add(
          SpecDepCheckCode.depStateMismatch,
          t.source == null
              ? 'the todo carries no source back to the entry'
              : 'the todo\'s source ${t.source} names another entry, and no '
                    'release of the product has that entry for the same '
                    'interface',
          entry: d.id,
          todo: t.ref,
        );
      }
    }
    if (g.status != null && g.status != t.status) {
      add(
        SpecDepCheckCode.depStateMismatch,
        'the entry records the status ${g.status}, the todo is ${t.status ?? '(none)'}',
        entry: d.id,
        todo: t.ref,
      );
    }
    if (g.flow != null) {
      final at = g.flow!.indexOf('@');
      final process = at < 0 ? g.flow! : g.flow!.substring(0, at);
      final owner = at < 0 ? null : g.flow!.substring(at + 1);
      SpecDepTodoProcess? entry;
      for (final p in t.processes) {
        final pOwner = p.owner ?? t.quest;
        if (p.process == process && (owner == null || pOwner == owner)) {
          entry = p;
        }
      }
      if (entry == null) {
        add(
          SpecDepCheckCode.depStateMismatch,
          'the entry records the flow ${g.flow}, the todo does not run it',
          entry: d.id,
          todo: t.ref,
        );
      } else if (g.flowStatus != null && g.flowStatus != entry.status) {
        add(
          SpecDepCheckCode.depStateMismatch,
          'the entry records the flow status ${g.flowStatus}, the todo\'s '
          '${g.flow} is ${entry.status ?? '(none)'}',
          entry: d.id,
          todo: t.ref,
        );
      }
    }
  }

  bool _sharedAccepted(SpecDependencyChange d, SpecDepTodo t) {
    for (final o in others) {
      final id = _entryOfSource(t.source, of: o);
      if (id == null) continue;
      for (final od in o.dependencyChanges) {
        if (od.id == id && od.interface == d.interface) {
          return _driftOf(d, t) == null;
        }
      }
    }
    return false;
  }

  /// Whether the section at [path] differs between [a] and [b]: the semantic
  /// diff ([specDiff], inline marks read accepted) restricted to [path]. Two
  /// documents that do not form a set differ.
  bool _differs(SpecDocument a, SpecDocument b, String path) {
    try {
      return !specDiff(
        model,
        from: {'integration': a},
        to: {'integration': b},
        path: path,
      ).isEmpty;
    } on SpecDiffRefusal {
      return true;
    }
  }

  /// `null` when the body agrees with the section, else `(side, detail)`;
  /// also `null` when there is nothing to compare.
  (String, String)? _driftOf(SpecDependencyChange d, SpecDepTodo t) {
    if (iis == null || t.body == null || t.bodyType != kDepFragmentMediaType) {
      return null;
    }
    final SpecDocument body;
    final Map<String, Object?> header;
    // The interface's own fragment: the first document of the body; the
    // fragments of other documents after it hold referenced entries only.
    final own = extractBodyDocuments(t.body!).first;
    try {
      body = SpecDocumentYaml.decode(own, tree!).document;
      header = _header(own);
    } on Object catch (e) {
      return ('unknown', 'the body is no interface extract that reads: $e');
    }
    final path = '${header['path'] ?? d.interface}';
    // A body taken before extracts kept the items ahead of a kept one holds
    // the interface's item at an earlier position: placed back by its id.
    alignExtract(model, body, iis!, path);
    if (!_differs(body, iis!, path)) return null;
    final commit = header['commit'];
    final at = commit == null ? null : integrationAt['$commit'];
    if (at == null) {
      return (
        'unknown',
        'the body differs from ${d.interface}; the section at the extract\'s '
            'commit ${commit ?? '(none)'} was not given, so the side is unknown',
      );
    }
    final ours = _differs(at, iis!, path);
    final theirs = _differs(at, body, path);
    final side = ours && theirs ? 'both' : (ours ? 'ours' : 'theirs');
    return (
      side,
      switch (side) {
        'ours' =>
          '${d.interface} changed since the extract was taken; the body is to '
              'be refreshed (sent to the provider as a proposal)',
        'theirs' =>
          'the provider edited the body: a proposal for our interface',
        _ =>
          'both ${d.interface} and the body changed since the extract was '
              'taken',
      },
    );
  }

  Map<String, Object?> _header(String text) {
    final at = text.indexOf('\nfragment:');
    final start = text.startsWith('fragment:') ? 0 : at + 1;
    if (at < 0 && start != 0) return const {};
    final lines = <String>[];
    for (final line in text.substring(start).split('\n').skip(1)) {
      if (!line.startsWith('  ')) break;
      lines.add(line.trim());
    }
    final out = <String, Object?>{};
    for (final l in lines) {
      final c = l.indexOf(':');
      if (c < 0) continue;
      var v = l.substring(c + 1).trim();
      if (v == 'null') continue;
      if (v.length >= 2 && v.startsWith('"') && v.endsWith('"')) {
        v = v.substring(1, v.length - 1);
      }
      out[l.substring(0, c)] = v;
    }
    return out;
  }

  void _drift(SpecDependencyChange d, SpecDepTodo t) {
    final drift = _driftOf(d, t);
    if (drift == null) return;
    add(
      SpecDepCheckCode.depBodyDrift,
      drift.$2,
      entry: d.id,
      todo: t.ref,
      side: drift.$1,
    );
  }

  void _needed(SpecDependencyChange d) {
    bool itemNeeds(String ref) {
      final local = ref.contains('#') ? ref.split('#').last : ref;
      final i = r.item(local);
      return i != null && !kLeftItemStatuses.contains(i.status);
    }

    final features = <String>{
      for (final i in r.changeItems)
        if (!kLeftItemStatuses.contains(i.status)) ...i.features,
    };
    final bp = r.blueprint;
    final bpIds = bp == null ? null : releaseRegistryIds(model, [bp]);
    bool featureNeeds(String f) =>
        features.contains(f) || (bpIds?['FPE']?.contains(f) ?? false);
    bool stageNeeds(String s) =>
        bpIds == null || (bpIds['STAGE']?.contains(s) ?? false);
    bool deferredNeeds(String x) =>
        bpIds == null || (bpIds['DFSCP']?.contains(x) ?? false);
    final needed =
        d.neededByChangeItems.any(itemNeeds) ||
        d.neededByFeatures.any(featureNeeds) ||
        d.neededByStages.any(stageNeeds) ||
        d.neededByDeferred.any(deferredNeeds);
    if (!needed) {
      add(
        SpecDepCheckCode.depUnneeded,
        'no change item, feature, stage or deferred item needs the dependency '
        'change any more',
        entry: d.id,
      );
    }
  }

  /// Whether [d] is available: every todo it filed is completed
  /// ([dependencyChangeAvailable] without a date).
  bool _isAvailable(SpecDependencyChange d) =>
      dependencyChangeAvailable(d, null);

  /// Whether the interface of [d] is agreed: available, or a filed todo's
  /// flow (as the todo holds it) at `agreed` or `accepted`.
  bool _isAgreed(SpecDependencyChange d) {
    if (_isAvailable(d)) return true;
    for (final g in d.generated) {
      final t = byRef[g.todo];
      if (!live(t)) continue;
      if (t!.processes.any((p) => kDepAgreedFlowStatuses.contains(p.status))) {
        return true;
      }
    }
    return false;
  }

  String _needs(List<String> takers) =>
      '${takers.join(', ')} ${takers.length == 1 ? 'needs' : 'need'}';

  void _available(SpecDependencyChange d) {
    final takers = [
      for (final i in r.changeItems)
        if (kTakenItemStatuses.contains(i.status) &&
            (d.neededByChangeItems.any(
                  (c) => (c.contains('#') ? c.split('#').last : c) == i.id,
                ) ||
                i.features.any(d.neededByFeatures.contains)))
          i.id,
    ];
    if (takers.isEmpty) return;
    final g = gate;
    if (g == null) {
      if (dependencyChangeAvailable(d, r.release.plannedRelease)) return;
      add(
        SpecDepCheckCode.depNotAvailable,
        '${_needs(takers)} it; it is neither available nor planned '
        'available by the release (${r.release.plannedRelease ?? 'no planned release date'})',
        entry: d.id,
      );
      return;
    }
    final next = phaseAfterGate(g);
    if (next == null) return;
    final byContract = _phaseNumber(d.byContract, 4);
    final byImplementation = _phaseNumber(d.byImplementation, 7);
    if (byImplementation <= next && !_isAvailable(d)) {
      add(
        SpecDepCheckCode.depNotAvailable,
        '${_needs(takers)} it available before phase $byImplementation; '
        'at $g not every todo it filed is completed',
        entry: d.id,
      );
    } else if (byContract <= next && !_isAgreed(d)) {
      add(
        SpecDepCheckCode.depNotAvailable,
        '${_needs(takers)} it agreed before phase $byContract; '
        'at $g no todo it filed is agreed or accepted',
        entry: d.id,
      );
    }
  }

  void _orphans() {
    final ids = {for (final d in r.dependencyChanges) d.id};
    for (final t in byRef.values) {
      if (t.deleted) continue;
      final id = _entryOfSource(t.source);
      if (id != null && !ids.contains(id)) {
        add(
          SpecDepCheckCode.depOrphanTodo,
          'its source ${t.source} names $id, which the PRM does not have',
          entry: id,
          todo: t.ref,
        );
      }
    }
  }

  void _addedMembers() {
    final listed = {
      for (final d in r.dependencyChanges)
        for (final g in d.generated)
          if (g.todo != null) g.todo!,
    };
    for (final d in r.dependencyChanges) {
      for (final g in d.generated) {
        final group = byRef[g.todo];
        if (group == null || group.deleted) continue;
        for (final m in group.members) {
          final ref = m.contains('/') ? m : '${group.quest}/$m';
          if (listed.contains(ref)) continue;
          add(
            SpecDepCheckCode.depAddedTodo,
            'a member of the generated group ${group.ref} that no entry lists',
            entry: d.id,
            todo: ref,
          );
        }
      }
    }
  }

  void _missing() {
    final doc = iis;
    if (doc == null) return;
    final providers = {for (final p in r.providers) p.id};
    const list = 'IIS/externalInterfaces/EIE-INTE-LST';
    for (final item in doc.listItems(list)) {
      final form = '$item/EIE-IDEN';
      final provider = (doc.formField(form, 'provider') ?? '').trim();
      if (provider.isEmpty) continue;
      if ((doc.formField(form, 'providerOffersAsIs') ?? '') == 'true') continue;
      final covered = r.dependencyChanges.any(
        (d) =>
            d.status != 'cancelled' &&
            d.interface != null &&
            (d.interface == item || d.interface!.startsWith('$item/')),
      );
      if (covered) continue;
      add(
        SpecDepCheckCode.depMissing,
        providers.contains(provider)
            ? 'the interface uses $provider and has no dependency change; '
                  'file one, or record that the provider offers it as is'
            : 'the interface names the provider $provider, which the PRM\'s '
                  'providers do not have',
        entry: item,
      );
    }
  }

  // --- Change items -------------------------------------------------------

  void _changeItems() {
    final label = r.label;
    final naming = <String, List<SpecDepTodo>>{};
    for (final t in byRef.values) {
      if (t.deleted || t.changeItem == null) continue;
      final ci = t.changeItem!;
      final hash = ci.indexOf('#');
      if (hash < 0 || ci.substring(0, hash) != label) continue;
      final id = ci.substring(hash + 1);
      final i = r.item(id);
      if (i == null || kLeftItemStatuses.contains(i.status)) {
        add(
          SpecDepCheckCode.ciTodoNotInSet,
          i == null
              ? 'its change_item names $id, which the change set does not have'
              : 'its change_item names $id, which is ${i.status}',
          item: id,
          todo: t.ref,
        );
        continue;
      }
      naming.putIfAbsent(id, () => []).add(t);
    }
    for (final e in naming.entries) {
      if (e.value.length < 2) continue;
      add(
        SpecDepCheckCode.ciTwoTodos,
        'named by ${e.value.map((t) => t.ref).join(', ')}',
        item: e.key,
      );
    }
    for (final i in r.changeItems) {
      if (kLeftItemStatuses.contains(i.status)) continue;
      final ref = i.todo?.trim() ?? '';
      final t = byRef[ref];
      if (ref.isEmpty || !live(t)) {
        add(
          SpecDepCheckCode.ciNoTodo,
          ref.isEmpty
              ? 'the item names no todo'
              : 'its todo $ref does not resolve to a live record',
          item: i.id,
          todo: ref.isEmpty ? null : ref,
        );
        continue;
      }
      if (kTakenItemStatuses.contains(i.status) && t!.status == 'cancelled') {
        add(
          SpecDepCheckCode.ciStateMismatch,
          'the item is ${i.status}, its todo is cancelled',
          item: i.id,
          todo: ref,
        );
      } else if (i.status == 'delivered' &&
          kOpenTodoStatuses.contains(t!.status)) {
        add(
          SpecDepCheckCode.ciStateMismatch,
          'the item is delivered, its todo is ${t.status}',
          item: i.id,
          todo: ref,
        );
      }
    }
  }
}
