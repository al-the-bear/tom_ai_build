// The candidates-sync tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-CAN-PRO; `tomspecs
// :spec-candidates-sync`): `tom_som_conformance/corpus/
// candidates_sync_cases.json`, its model `candidates_sync.meta.json` (the
// release tier's model with a feature register that carries the stage
// assignment and the dependency changes, stages naming their features, and
// a deferred list), its documents under `candidates_sync/` (the Blueprint,
// the released `PRM` 1.0.0 and the `PRM` 1.1.0 still in work), and the
// golden log `tom_som_conformance/golden/candidates_sync/dart.log`.
//
// The Dart reference builds the files (`UPDATE_CORPUS=1` or
// `UPDATE_CANDIDATES_SYNC=1`) and, on every run, replays the committed cases
// and compares each outcome with the case's `expect` and the log with the
// golden byte for byte. The TypeScript runtime replays the same file and
// writes `golden/candidates_sync/typescript.log`, which must equal the Dart
// log.
//
// A case: `name`; `documents` and `edits` (the Blueprint, as the release
// tier applies them); `releases` [{documents, edits}] (each a `PRM`);
// `todos` (SpecDepTodo snapshots with title, description, product,
// group_kind and blocked_by); `options`: `quest`, `product`,
// `blueprintSource`; `expect`: `plan` (SpecCandidatesSyncPlan.toJson).
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'release_case_runner.dart';

/// The model file of the tier.
const candidatesSyncMetaFile = 'candidates_sync.meta.json';

/// The Blueprint of the tier.
const candidatesSyncSbpFile =
    'candidates_sync/candidates_sync.sbp.tomspecs.yaml';

/// The released `PRM` 1.0.0 of the tier.
const candidatesSyncPrm100File =
    'candidates_sync/candidates_sync_100.prm.tomspecs.yaml';

/// The `PRM` 1.1.0 of the tier, still in work.
const candidatesSyncPrm110File =
    'candidates_sync/candidates_sync_110.prm.tomspecs.yaml';

/// The `PRM` 1.1.0 in work whose delivery record lists features in its
/// scope: Invoice export in development, Audit feed not in this release.
const candidatesSyncPrm110ScopeFile =
    'candidates_sync/candidates_sync_110_scope.prm.tomspecs.yaml';

const _sbp = 'candidates_sync.sbp.tomspecs.yaml';
const _prm100 = 'candidates_sync_100.prm.tomspecs.yaml';
const _quest = 'tom_uam';
const _product = 'tom_uam';
const _bpSource = 'tom_uam/releases/1.1.0/documents/tom_uam.sbp.tomspecs.yaml';
const _depPrm = 'tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml';
const _depTodo = 'tom_uam/uamdep110_alma-audit-feed';
const _stageDepTodo = 'tom_uam/uamdep110_alma-bulk-user-api';

/// The description of `candidates_sync_cases.json`.
const candidatesSyncCasesDescription =
    'The specification\'s open scope in the candidates group '
    '(tom_specs_release_cycles.md, candidates and change sets; tomspecs '
    ':spec-candidates-sync): the plan that keeps a product\'s candidates '
    'group level with the Solution Blueprint\'s deferred features and the '
    'features of its stage plan not delivered by a released PRM — groups, '
    'candidates, a changed, moved, removed and delivered feature, taken '
    'candidates left alone, blocked candidates. Model: '
    'candidates_sync.meta.json; document files are relative to this folder. '
    'Replayed by the Dart and TypeScript runtimes; their logs are '
    'golden/candidates_sync/<language>.log.';

// ---------------------------------------------------------------------------
// The model and the documents
// ---------------------------------------------------------------------------

Map<String, Object?> _ff(String name, {List<String>? refersTo}) => {
  'name': name,
  'label': name,
  'type': 'String',
  if (refersTo != null) 'refersTo': refersTo,
};

Map<String, Object?> _form(
  String member,
  List<Map<String, Object?>> fields, {
  String? sectionId,
}) => {
  'name': member,
  'kind': 'form',
  'sectionId': ?sectionId,
  'formFields': fields,
};

List<Map<String, Object?>> _ordered(List<Map<String, Object?>> fields) => [
  for (var i = 0; i < fields.length; i++)
    {...fields[i], 'serializationOrder': i},
];

/// `candidates_sync.meta.json`: the release tier's model; a feature carries
/// its description (`FEID`) and its stage assignment (`FESTAS`), a stage
/// names its features, and the Blueprint holds a deferred list (`DFSCP`).
/// What needs a dependency change is named by the release document's
/// entries (`neededBy`), not by the Blueprint.
Map<String, Object?> candidatesSyncMeta() {
  final meta = releaseMeta();
  final classes = Map<String, Object?>.of(
    meta['classes'] as Map<String, Object?>,
  );
  Map<String, Object?> cls(String name) =>
      Map<String, Object?>.of(classes[name] as Map<String, Object?>);

  final feature = cls('FeaturePriorityEntry');
  feature['fields'] = _ordered([
    _form('content', [_ff('name')]),
    _form('identity', [_ff('featureDescription')], sectionId: 'FEID'),
    _form('stageAssignment', [
      _ff('targetStage', refersTo: ['STAGE.@sectionId']),
    ], sectionId: 'FESTAS'),
  ]);
  classes['FeaturePriorityEntry'] = feature;

  final stage = cls('StageEntry');
  stage['fields'] = _ordered([
    _form('content', [
      _ff('name'),
      _ff('includedFeatures', refersTo: ['FPE.@sectionId']),
    ]),
  ]);
  classes['StageEntry'] = stage;

  final sbp = cls('D00SolutionBlueprint');
  final sbpFields = [
    for (final f in (sbp['fields'] as List).cast<Map<String, Object?>>())
      {...f}..remove('serializationOrder'),
    {
      'name': 'deferredItems',
      'kind': 'list',
      'sectionId': 'DFSCP-DEFE-LST',
      'sectionIdPattern': 'DFSCP-DEFE-xxx',
      'elementType': 'DeferredScopeItemEntry',
      'elementIsComplex': true,
    },
  ];
  sbp['fields'] = _ordered(sbpFields);
  classes['D00SolutionBlueprint'] = sbp;

  classes['DeferredScopeItemEntry'] = {
    'name': 'DeferredScopeItemEntry',
    'sectionId': 'DFSCP',
    'annotations': [
      {
        'name': 'SectionId',
        'arguments': {'id': 'DFSCP'},
      },
    ],
    'fields': _ordered([
      _form('content', [
        _ff('itemDescription'),
        _ff('feature', refersTo: ['FPE.@sectionId']),
        _ff('targetPhase'),
        _ff('deferralReason'),
      ]),
    ]),
  };
  return {
    ...meta,
    'modelVersionLabel': 'candidates-sync-1.0',
    'classCount': classes.length,
    'classes': classes,
  };
}

SpecModel _model() => SpecModel.fromJson(
  jsonDecode(jsonEncode(candidatesSyncMeta())) as Map<String, dynamic>,
);

String _item(
  SpecDocument d,
  String list,
  Map<String, Map<String, String>> forms,
) {
  final stem = list.split('/').last.replaceFirst(RegExp(r'-LST$'), '');
  final p = d.addListItem(
    list,
    sectionId: '$stem-${d.listItemCount(list) + 1}',
  );
  for (final MapEntry(key: form, value: fields) in forms.entries) {
    fields.forEach((k, v) => d.setFormField('$p/$form', k, v));
  }
  return p;
}

/// The Blueprint: three stages (the first delivered by 1.0.0), six features
/// (one delivered on its own, one blocked by a dependency change, one in no
/// stage) and two deferred features (one waiting for a dependency change
/// nothing was filed for).
SpecDocument candidatesSyncBlueprint() {
  final d = SpecDocument();
  d.setContent('SBP/content', 'The Tom UAM Solution Blueprint, cut down.');
  for (final (n, name, features) in [
    (1, 'Foundation', 'FPE-ITEM-1'),
    (2, 'Exports', 'FPE-ITEM-2, FPE-ITEM-3, FPE-ITEM-5'),
    (3, 'Imports', 'FPE-ITEM-4'),
  ]) {
    _item(d, 'SBP/STAGE-STAG-LST', {
      'content': {'name': name, 'includedFeatures': features},
    });
    assert(d.listItemCount('SBP/STAGE-STAG-LST') == n);
  }
  void feature(String name, String? stage, {String? description}) =>
      _item(d, 'SBP/FPE-ITEM-LST', {
        'content': {'name': name},
        if (description != null) 'FEID': {'featureDescription': description},
        if (stage != null) 'FESTAS': {'targetStage': stage},
      });
  feature(
    'Tenant export',
    'STAGE-STAG-1',
    description: 'A tenant administrator exports the tenant.',
  );
  feature(
    'Invoice export',
    'STAGE-STAG-2',
    description: 'An accountant exports the invoices of a month.',
  );
  feature(
    'Audit feed',
    'STAGE-STAG-2',
    description: 'The audit feed streams every change to the auditors.',
  );
  feature(
    'Bulk import',
    'STAGE-STAG-3',
    description: 'An administrator imports users from a CSV file.',
  );
  feature(
    'Reporting',
    'STAGE-STAG-2',
    description: 'Monthly usage reports per tenant.',
  );
  feature('Archive', null, description: 'Old tenants are archived.');
  _item(d, 'SBP/DFSCP-DEFE-LST', {
    'content': {
      'itemDescription': 'A mobile app for administrators',
      'targetPhase': '2.0',
      'deferralReason': 'The web client comes first.',
    },
  });
  _item(d, 'SBP/DFSCP-DEFE-LST', {
    'content': {'itemDescription': 'Offline mode'},
  });
  return d;
}

/// The dependency changes of the release in work: `DEP-1`, which the audit
/// feed (`FPE-ITEM-3`) needs, filed as [generated]; `DEP-2`, which the
/// deferred offline mode (`DFSCP-DEFE-2`) waits for, not filed yet; and, with
/// [stage], `DEP-3`, which the stage Imports (`STAGE-STAG-3`) needs, filed as
/// [_stageDepTodo].
List<Map<String, Object?>> _depch({
  List<String> generated = const [_depTodo],
  bool stage = false,
}) {
  Map<String, Object?> entry(
    String id,
    String title,
    Map<String, Object?> neededBy,
    List<String> todos,
  ) => {
    'id': id,
    'title': title,
    'description': 'The interface $title serves.',
    'status': todos.isEmpty ? 'not-started' : 'in-progress',
    'item_types': ['dependency-change'],
    'spec': {
      'provider': 'PRV-PROV-1',
      'form': 'candidate',
      'interface': 'IIS/externalInterfaces/EIE-INTE-LST-4',
      'neededBy': neededBy,
      if (todos.isNotEmpty)
        'generated': [
          for (final t in todos) {'todo': t},
        ],
    },
  };
  return [
    entry('DEP-1', 'Audit stream in tom_core_server', {
      'features': ['FPE-ITEM-3'],
    }, generated),
    entry('DEP-2', 'Offline sync in tom_core_server', {
      'deferred': ['DFSCP-DEFE-2'],
    }, const []),
    if (stage)
      entry(
        'DEP-3',
        'Bulk user API in tom_core_server',
        {
          'stages': ['STAGE-STAG-3'],
        },
        const [_stageDepTodo],
      ),
  ];
}

SpecDocument _prm(
  SpecModel model,
  String version,
  String status, {
  required bool delivered,
  bool scope = false,
}) {
  final d = SpecDocument();
  d.setContent('PRM/content', 'Tom UAM $version.');
  for (final MapEntry(:key, :value) in {
    'product': _product,
    'version': version,
    'kind': version == '1.0.0' ? 'initial' : 'minor',
    'line': '1.x',
    'path': version == '1.0.0' ? 'initial' : 'full',
    'status': status,
    if (version != '1.0.0') 'base': '1.0.0',
  }.entries) {
    d.setFormField('PRM/release/content', key, value);
  }
  final item = _item(d, 'PRM/CHI-ITEM-LST', {
    'content': {
      'category': 'cFeature',
      'source': 'stage',
      'features': delivered ? 'FPE-ITEM-1' : 'FPE-ITEM-4',
      'stages': delivered ? 'STAGE-STAG-1' : 'STAGE-STAG-3',
      'status': delivered ? 'delivered' : 'taken',
    },
  });
  d.setHeadline(item, delivered ? 'Tenant export' : 'Bulk import');
  if (delivered) {
    d.setFormField(
      'PRM/deliveryRecord/content',
      'stagesDelivered',
      'STAGE-STAG-1',
    );
    _item(d, 'PRM/deliveryRecord/FEDLST-FEAT-LST', {
      'content': {'feature': 'FPE-ITEM-5', 'status': 'Delivered'},
    });
  } else {
    // A release in work names a stage as delivered only by mistake; the
    // sync counts released releases alone.
    d.setFormField(
      'PRM/deliveryRecord/content',
      'stagesDelivered',
      'STAGE-STAG-3',
    );
    if (scope) {
      _item(d, 'PRM/deliveryRecord/FEDLST-FEAT-LST', {
        'content': {'feature': 'FPE-ITEM-2', 'status': 'InDevelopment'},
      });
      _item(d, 'PRM/deliveryRecord/FEDLST-FEAT-LST', {
        'content': {'feature': 'FPE-ITEM-3', 'status': 'Not in this release'},
      });
    }
    d.setEmbedded('PRM/dependencyChanges/content', _depch(), model: model);
  }
  return d;
}

/// The corpus files the builder writes besides the cases.
Map<String, String> candidatesSyncCorpusFiles() {
  final model = _model();
  String yaml(SpecDocument d, String rootType) => SpecDocumentYaml.encode(
    document: d,
    tree: buildSomMetaTree(model, rootType: rootType),
  );
  return {
    candidatesSyncMetaFile: releaseJsonFile(candidatesSyncMeta()),
    candidatesSyncSbpFile: yaml(
      candidatesSyncBlueprint(),
      'D00SolutionBlueprint',
    ),
    candidatesSyncPrm100File: yaml(
      _prm(model, '1.0.0', 'released', delivered: true),
      'D14ProductReleaseManagement',
    ),
    candidatesSyncPrm110File: yaml(
      _prm(model, '1.1.0', 'inWork', delivered: false),
      'D14ProductReleaseManagement',
    ),
    candidatesSyncPrm110ScopeFile: yaml(
      _prm(model, '1.1.0', 'inWork', delivered: false, scope: true),
      'D14ProductReleaseManagement',
    ),
  };
}

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

Map<String, Object?> _form2(
  String path,
  String field,
  String value, {
  String document = _sbp,
}) => {
  'op': 'formField',
  'document': document,
  'path': path,
  'field': field,
  'value': value,
};

const _scopeReleases = [
  {
    'documents': [candidatesSyncPrm100File],
    'edits': <Object?>[],
  },
  {
    'documents': [candidatesSyncPrm110ScopeFile],
    'edits': <Object?>[],
  },
];

const _releases = [
  {
    'documents': [candidatesSyncPrm100File],
    'edits': <Object?>[],
  },
  {
    'documents': [candidatesSyncPrm110File],
    'edits': <Object?>[],
  },
];

/// The releases with the release in work's dependency changes replaced.
List<Map<String, Object?>> _releasesWithDepch(List<Map<String, Object?>> v) => [
  _releases.first,
  {
    'documents': [candidatesSyncPrm110File],
    'edits': [
      {
        'op': 'embedded',
        'document': candidatesSyncPrm110File.split('/').last,
        'path': 'PRM/dependencyChanges/content',
        'value': v,
      },
    ],
  },
];

Map<String, Object?> _depTodoOf(String status) => {
  'ref': _depTodo,
  'status': status,
  'source': 'tomspecs:$_depPrm#DEP-1',
  'processes': [
    {'process': 'tracking', 'owner': _quest, 'status': 'filed'},
  ],
};

Map<String, Object?> _case(
  String name, {
  List<Map<String, Object?>> edits = const [],
  List<Map<String, Object?>> releases = _releases,
  required List<Map<String, Object?>> todos,
  String blueprintSource = _bpSource,
}) => {
  'name': name,
  'documents': [candidatesSyncSbpFile],
  'edits': edits,
  'releases': releases,
  'todos': todos,
  'options': {
    'quest': _quest,
    'product': _product,
    'blueprintSource': blueprintSource,
  },
};

/// The todo snapshot after [plan] was applied to [todos], as the extension
/// applies it: groups and candidates created under deterministic ids,
/// fields set, members moved, todos cancelled.
List<Map<String, Object?>> applyCandidatesSyncPlan(
  List<Map<String, Object?>> todos,
  Map<String, Object?> plan,
) {
  final out = {
    for (final t in todos) t['ref'] as String: Map<String, Object?>.of(t),
  };
  final quest = plan['quest'] as String;
  final stem = plan['idStem'] as String;
  final keys = <String, String>{};
  String refOf(String key) => keys.putIfAbsent(
    key,
    () =>
        '$quest/${stem}_${key.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-')}',
  );
  String resolve(String keyOrRef) =>
      keyOrRef.contains('/') && out.containsKey(keyOrRef)
      ? keyOrRef
      : refOf(keyOrRef);
  void addMember(String group, String member) {
    final g = out[group]!;
    g['members'] = [...((g['members'] as List?) ?? const []), member];
  }

  void removeMember(String group, String member) {
    final g = out[group];
    if (g == null) return;
    g['members'] = [
      for (final m in (g['members'] as List?) ?? const [])
        if (m != member) m,
    ];
  }

  for (final g in (plan['ensureGroups'] as List).cast<Map>()) {
    final ref = refOf(g['key'] as String);
    out[ref] = {
      'ref': ref,
      'status': 'group',
      'title': g['title'],
      'description': ?g['description'],
      'source': ?g['source'],
      'product': g['product'],
      if (g['kind'] == 'candidates') 'group_kind': 'candidates',
      'file': g['file'],
    };
    if (g['group'] != null) addMember(resolve(g['group'] as String), ref);
  }
  for (final c in (plan['create'] as List).cast<Map>()) {
    final ref = refOf(c['key'] as String);
    out[ref] = {
      'ref': ref,
      'status': c['status'],
      'title': c['title'],
      'description': ?c['description'],
      'source': c['source'],
      'product': c['product'],
      'blocked_by': ?c['blocked_by'],
      'processes': c['processes'],
      'file': c['file'],
    };
    addMember(resolve(c['group'] as String), ref);
  }
  for (final u in (plan['update'] as List).cast<Map>()) {
    final t = out[u['todo']]!;
    for (final MapEntry(:key, :value) in (u['fields'] as Map).entries) {
      if (value == null || (value is List && value.isEmpty)) {
        t.remove(key);
      } else {
        t['$key'] = value;
      }
    }
  }
  for (final m in (plan['move'] as List).cast<Map>()) {
    if (m['from'] != null) {
      removeMember(m['from'] as String, m['todo'] as String);
    }
    addMember(resolve(m['to'] as String), m['todo'] as String);
  }
  for (final x in (plan['cancel'] as List).cast<Map>()) {
    out[x['todo']]!['status'] = 'cancelled';
  }
  return out.values.toList();
}

/// Every case of the tier, in order.
List<Map<String, Object?>> candidatesSyncCaseInputs() {
  final model = _model();
  final releases = [
    SpecRelease.read(
      SpecDocumentSet.fromFragments(model, {
        _prm100: _prm(model, '1.0.0', 'released', delivered: true),
      }),
    )!,
    SpecRelease.read(
      SpecDocumentSet.fromFragments(model, {
        'candidates_sync_110.prm.tomspecs.yaml': _prm(
          model,
          '1.1.0',
          'inWork',
          delivered: false,
        ),
      }),
    )!,
  ];
  final open = [_depTodoOf('in-progress')];
  final first = planCandidatesSync(
    candidatesSyncBlueprint(),
    model,
    quest: _quest,
    product: _product,
    blueprintSource: _bpSource,
    releases: releases,
    todos: [for (final t in open) SpecDepTodo.fromJson(t)],
  ).toJson();
  // The candidates group as the extension leaves it after the first sync.
  final level = applyCandidatesSyncPlan(open, first);
  List<Map<String, Object?>> levelWith(
    Map<String, Map<String, Object?>> changes, {
    Map<String, List<String>> members = const {},
  }) => [
    for (final t in level)
      {
        ...t,
        ...?changes[t['ref']],
        if (members[t['ref']] case final m?) 'members': m,
      },
  ];
  const f2 = 'tom_uam/uamcand_feature-fpe-item-2';
  const f3 = 'tom_uam/uamcand_feature-fpe-item-3';
  const s2 = 'tom_uam/uamcand_stage-stage-stag-2';
  final s2Members = [
    for (final m
        in (level.firstWhere((t) => t['ref'] == s2)['members'] as List)
            .cast<String>())
      if (m != f2) m,
  ];

  return [
    // --- The first sync: the candidates group, a group per open stage and
    // the deferred group, every open feature as a candidate.
    _case('first-sync', todos: open),

    // --- Nothing changed: nothing planned.
    _case('level', todos: level),

    // --- The same, the members named as a todo file names them: by their
    // id alone within the group's quest.
    _case(
      'level-plain-members',
      todos: [
        for (final t in level)
          {
            ...t,
            if (t['members'] case final List m)
              'members': [for (final r in m.cast<String>()) r.split('/').last],
          },
      ],
    ),

    // --- A changed feature: its title and description follow.
    _case(
      'changed-feature',
      todos: level,
      edits: [
        _form2(
          'SBP/FPE-ITEM-LST-2/content',
          'name',
          'Invoice and credit export',
        ),
        _form2(
          'SBP/FPE-ITEM-LST-2/FEID',
          'featureDescription',
          'An accountant exports the invoices and credit notes of a month.',
        ),
      ],
    ),

    // --- A moved feature: stage 3 to stage 2; stage 3's group is left
    // empty and cancelled.
    _case(
      'moved-feature',
      todos: level,
      edits: [
        _form2('SBP/FPE-ITEM-LST-4/FESTAS', 'targetStage', 'STAGE-STAG-2'),
        _form2('SBP/STAGE-STAG-LST-3/content', 'includedFeatures', ''),
      ],
    ),

    // --- A removed feature: its candidate is cancelled with a note.
    _case(
      'removed-feature',
      todos: level,
      edits: [
        {'op': 'removeItem', 'document': _sbp, 'path': 'SBP/FPE-ITEM-LST-2'},
      ],
    ),

    // --- A delivered stage: its feature's candidate and its group are
    // cancelled.
    _case(
      'delivered-feature',
      todos: level,
      releases: [
        {
          'documents': [candidatesSyncPrm100File],
          'edits': [
            _form2(
              'PRM/deliveryRecord/content',
              'stagesDelivered',
              'STAGE-STAG-1, STAGE-STAG-3',
              document: _prm100,
            ),
          ],
        },
      ],
    ),

    // --- A taken candidate (planning wrote its change item and took it out
    // of its group): left alone, even once its feature is removed.
    _case(
      'taken-candidate',
      todos: levelWith(
        {
          f2: {'change_item': 'tom_uam@1.1.0#CHI-ITEM-1'},
        },
        members: {s2: s2Members},
      ),
      edits: [
        {'op': 'removeItem', 'document': _sbp, 'path': 'SBP/FPE-ITEM-LST-2'},
      ],
    ),

    // --- A taken stage group: its members are left alone.
    _case(
      'taken-stage-group',
      todos: levelWith({
        s2: {'change_item': 'tom_uam@1.1.0#CHI-ITEM-2'},
      }),
      edits: [
        _form2(
          'SBP/FPE-ITEM-LST-3/FEID',
          'featureDescription',
          'The audit feed streams every change, signed.',
        ),
      ],
    ),

    // --- The blocking todo is completed: the candidate is no longer
    // blocked.
    _case(
      'unblocked',
      todos: [
        for (final t in level)
          t['ref'] == _depTodo ? _depTodoOf('completed') : t,
      ],
    ),

    // --- A blocking todo of another quest joins: the candidate names it.
    _case(
      'blocked-again',
      releases: _releasesWithDepch(
        _depch(generated: [_depTodo, 'tom_core/coredep_alma-audit-api']),
      ),
      todos: [
        ...levelWith({
          f3: {'status': 'not-started'},
        }),
        {
          'ref': 'tom_core/coredep_alma-audit-api',
          'status': 'not-started',
          'source': 'tomspecs:$_depPrm#DEP-1',
        },
      ],
    ),

    // --- An entry names a stage: every feature of the stage is blocked by
    // its open todo.
    _case(
      'stage-blocked',
      releases: _releasesWithDepch(_depch(stage: true)),
      todos: [
        ...level,
        {
          'ref': _stageDepTodo,
          'status': 'in-progress',
          'source': 'tomspecs:$_depPrm#DEP-3',
        },
      ],
    ),

    // --- A withdrawn release's entries block nothing.
    _case(
      'withdrawn-release',
      releases: [
        _releases.first,
        {
          'documents': [candidatesSyncPrm110File],
          'edits': [
            _form2(
              'PRM/release/content',
              'status',
              'withdrawn',
              document: candidatesSyncPrm110File.split('/').last,
            ),
          ],
        },
      ],
      todos: level,
    ),

    // --- A release in work has features in its scope (its delivery record
    // lists them, other than 'Not in this release'): they are no candidates
    // at the first sync, and a candidate of one is cancelled once it is.
    _case('in-work-scope-first-sync', todos: open, releases: _scopeReleases),
    _case('in-work-scope', todos: level, releases: _scopeReleases),

    // --- A deferred item that is a feature of the register: one candidate,
    // the feature's, carrying the deferred item; the deferred candidate is
    // cancelled.
    _case(
      'deferred-linked-feature',
      todos: level,
      edits: [_form2('SBP/DFSCP-DEFE-LST-1/content', 'feature', 'FPE-ITEM-3')],
    ),
    _case(
      'deferred-linked-first-sync',
      todos: open,
      edits: [_form2('SBP/DFSCP-DEFE-LST-1/content', 'feature', 'FPE-ITEM-3')],
    ),

    // --- Linked to a feature a released release delivered: it follows the
    // feature.
    _case(
      'deferred-linked-delivered',
      todos: level,
      edits: [_form2('SBP/DFSCP-DEFE-LST-1/content', 'feature', 'FPE-ITEM-5')],
    ),

    // --- Linked to a feature in the scope of the release in work: it
    // follows the feature.
    _case(
      'deferred-linked-in-work',
      todos: level,
      releases: _scopeReleases,
      edits: [_form2('SBP/DFSCP-DEFE-LST-1/content', 'feature', 'FPE-ITEM-2')],
    ),

    // --- Linked to a feature outside the stage plan: it stays a candidate.
    _case(
      'deferred-linked-unstaged',
      todos: level,
      edits: [_form2('SBP/DFSCP-DEFE-LST-1/content', 'feature', 'FPE-ITEM-6')],
    ),

    // --- Linked to no feature of the register: a finding, the candidate
    // stays.
    _case(
      'deferred-linked-unknown',
      todos: level,
      edits: [_form2('SBP/DFSCP-DEFE-LST-1/content', 'feature', 'FPE-ITEM-99')],
    ),

    // --- The Blueprint of the next release folder: every source follows.
    _case(
      'next-release-folder',
      todos: level,
      blueprintSource:
          'tom_uam/releases/1.2.0/documents/tom_uam.sbp.tomspecs.yaml',
    ),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runCandidatesSyncCase(
  Map<String, dynamic> c,
  ReleaseCaseContext ctx,
) {
  final docs = ctx.documents(
    (c['documents'] as List).cast<String>(),
    c['edits'] as List,
  );
  final releases = [
    for (final r in (c['releases'] as List).cast<Map>())
      SpecRelease.read(
        ctx.set((r['documents'] as List).cast<String>(), r['edits'] as List),
      )!,
  ];
  final o = (c['options'] as Map).cast<String, Object?>();
  final plan = planCandidatesSync(
    docs[_sbp]!,
    ctx.model,
    quest: o['quest'] as String,
    product: o['product'] as String,
    blueprintSource: o['blueprintSource'] as String,
    releases: releases,
    todos: [
      for (final t in (c['todos'] as List).cast<Map>())
        SpecDepTodo.fromJson(t.cast<String, Object?>()),
    ],
  );
  return {'plan': plan.toJson()};
}

/// The log the runtimes compare: a header, the `FORMAT`, then per case its
/// `CASE` line, the releases read (`R`), and one line per plan entry
/// (`G`roup to ensure, `C`reate, `U`pdate, `MV` move, `X` cancel, `F`inding).
String candidatesSyncLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM candidates sync — corpus/candidates_sync_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t1');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    b.writeln('CASE\t$i\t${c['name']}');
    final plan = (c['expect'] as Map)['plan'] as Map;
    b.writeln(
      'R\t${(plan['releases'] as List).join(',')}\t'
      '${plan['candidatesGroup'] ?? '-'}',
    );
    for (final (tag, key) in [
      ('G', 'ensureGroups'),
      ('C', 'create'),
      ('U', 'update'),
      ('MV', 'move'),
      ('X', 'cancel'),
      ('F', 'findings'),
    ]) {
      for (final x in plan[key] as List) {
        b.writeln('$tag\t${jsonEncode(x)}');
      }
    }
  }
  return b.toString();
}

/// The file `candidates_sync_cases.json`.
Map<String, Object?> buildCandidatesSyncCases(ReleaseCaseContext ctx) => {
  'description': candidatesSyncCasesDescription,
  'model': candidatesSyncMetaFile,
  'cases': [
    for (final c in candidatesSyncCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runCandidatesSyncCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
