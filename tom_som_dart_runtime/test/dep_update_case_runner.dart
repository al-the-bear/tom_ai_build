// The dependency-update tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-DEP-BAC, §RCY-DEP-UPD; `tomspecs
// :spec-dep-update`): `tom_som_conformance/corpus/dep_update_cases.json`, its
// model `dep_update.meta.json` (the dependency-check tier's model, a stage
// carrying the features it includes), its `PRM`
// `dep_update/dep_update.prm.tomspecs.yaml` (the release tier's, with a
// provider of every kind and synchronization points with the partner), the
// dependency-check tier's Blueprint and integration specification, and the
// golden log `tom_som_conformance/golden/dep_update/dart.log`.
//
// The Dart reference builds the files (`UPDATE_CORPUS=1` or
// `UPDATE_DEP_UPDATE=1`) and, on every run, replays the committed cases and
// compares each outcome with the case's `expect` and the log with the golden
// byte for byte. The TypeScript runtime replays the same file and writes
// `golden/dep_update/typescript.log`, which must equal the Dart log.
//
// A case: `name`; `documents` and `edits` (as the release tier applies
// them); `todos` (SpecDepTodo snapshots, `due` included); `options`:
// `ownerQuest`, `prmSource`, `interfaceBodies` {DEP-<n>: text},
// `providerReleases` {<product>@<version>: status}, `phaseDates`
// {phase<n>: date}, `integrationAt` {commit: {documents, edits}}, `gate`,
// `applied` (the extension's record; the case runs applyDependencyUpdate),
// `rawDepch` (the dependency changes stored as this text, unread);
// `expect`: `refused` {code} or `plan` (SpecDepUpdatePlan.toJson) and
// `depch` (the dependency changes' text after the write).
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'dep_check_case_runner.dart';
import 'release_case_runner.dart';

/// The model file of the tier.
const depUpdateMetaFile = 'dep_update.meta.json';

/// The `PRM` of the tier.
const depUpdatePrmFile = 'dep_update/dep_update.prm.tomspecs.yaml';

const _prm = 'dep_update.prm.tomspecs.yaml';
const _iis = 'dep_check.iis.tomspecs.yaml';
const _sbp = 'release.sbp.tomspecs.yaml';
const _item1 = 'IIS/externalInterfaces/EIE-INTE-LST-1';
const _prmSource = 'tom_uam/releases/1.1.0/$_prm';
const _source = 'tomspecs:$_prmSource#';
const _cand = 'tom_uam/uamdep110_alma-tenant-export';

/// The description of `dep_update_cases.json`.
const depUpdateCasesDescription =
    'The dependency update (tom_specs_release_cycles.md, the dependency '
    'changes; tomspecs :spec-dep-update): the plan of what is to be filed per '
    'provider kind, the back-sync of the filed todos into the entries, the '
    'derived states, takeable features and ready stages, the proposals, the '
    'applied record and the refusal of a block that does not read. Model: '
    'dep_update.meta.json; document files are relative to this folder. '
    'Replayed by the Dart and TypeScript runtimes; their logs are '
    'golden/dep_update/<language>.log.';

// ---------------------------------------------------------------------------
// The model and the PRM
// ---------------------------------------------------------------------------

/// `dep_update.meta.json`: the dependency-check model, a stage's form
/// carrying `includedFeatures`.
Map<String, Object?> depUpdateMeta() {
  final meta = depCheckMeta();
  final classes = Map<String, Object?>.of(
    meta['classes'] as Map<String, Object?>,
  );
  final stage = Map<String, Object?>.of(
    classes['StageEntry'] as Map<String, Object?>,
  );
  stage['fields'] = [
    {
      'name': 'content',
      'kind': 'form',
      'formFields': [
        {'name': 'name', 'label': 'name', 'type': 'String'},
        {
          'name': 'includedFeatures',
          'label': 'includedFeatures',
          'type': 'String',
          'refersTo': ['FPE.@sectionId'],
          'multiple': true,
        },
      ],
      'serializationOrder': 0,
    },
  ];
  classes['StageEntry'] = stage;
  return {...meta, 'modelVersionLabel': 'dep-update-1.0', 'classes': classes};
}

/// The release tier's `PRM` with a provider of every kind and two
/// synchronization points with the internal partner.
SpecDocument depUpdatePrm(SpecModel model) {
  final d = releasePrm(model);
  String item(String list, Map<String, String> fields, {String? headline}) {
    final stem = list.split('/').last.replaceFirst(RegExp(r'-LST$'), '');
    final p = d.addListItem(
      list,
      sectionId: '$stem-${d.listItemCount(list) + 1}',
    );
    fields.forEach((k, v) => d.setFormField('$p/content', k, v));
    if (headline != null) d.setHeadline(p, headline);
    return p;
  }

  item('PRM/PRV-PROV-LST', {
    'kind': 'internalOther',
    'quest': 'tom_forge',
  }, headline: 'Tom Forge');
  item('PRM/PRV-PROV-LST', {
    'kind': 'openSource',
    'repository': 'https://github.com/dart-lang/yaml',
    'forkOrOrganisation': 'al-the-bear/yaml',
  }, headline: 'yaml');
  item('PRM/PRV-PROV-LST', {
    'kind': 'externalInfluenceable',
    'forkOrOrganisation': 'Billing division',
  }, headline: 'Billing');
  item('PRM/PRV-PROV-LST', {'kind': 'externalProduct'}, headline: 'Postgres');
  item('PRM/SYNPOI-SYNC-LST', {
    'partnerProduct': 'PRV-PROV-2',
    'partnerRelease': '4.0.0',
    'position': 'beforeRelease',
    'state': 'open',
  });
  item('PRM/SYNPOI-SYNC-LST', {
    'partnerProduct': 'PRV-PROV-2',
    'partnerRelease': '4.0.0',
    'position': 'beforePhase4',
    'state': 'open',
  });
  return d;
}

SpecModel _model() => SpecModel.fromJson(
  jsonDecode(jsonEncode(depUpdateMeta())) as Map<String, dynamic>,
);

/// The corpus files the builder writes besides the cases.
Map<String, String> depUpdateCorpusFiles() {
  final model = _model();
  return {
    depUpdateMetaFile: releaseJsonFile(depUpdateMeta()),
    depUpdatePrmFile: SpecDocumentYaml.encode(
      document: depUpdatePrm(model),
      tree: buildSomMetaTree(model, rootType: 'D14ProductReleaseManagement'),
    ),
  };
}

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

const _docs = [releaseSbpFile, depUpdatePrmFile, depCheckIisFile];

Map<String, Object?> _form(String path, String field, String value) => {
  'op': 'formField',
  'document': _prm,
  'path': path,
  'field': field,
  'value': value,
};

Map<String, Object?> _depch(List<Map<String, Object?>> entries) => {
  'op': 'embedded',
  'document': _prm,
  'path': 'PRM/dependencyChanges/content',
  'value': entries,
};

/// A dependency change [id] of [form] at [provider].
Map<String, Object?> _dep(
  String id,
  String form,
  String provider, {
  String title = 'An interface we need',
  String status = 'in-progress',
  Map<String, Object?>? neededBy,
  List<Map<String, Object?>>? generated,
  Map<String, Object?> state = const {},
}) => {
  'id': id,
  'title': title,
  'description': 'What $id needs from its provider.',
  'status': status,
  'item_types': ['dependency-change'],
  'spec': {
    'provider': provider,
    'form': form,
    'interface': _item1,
    'neededBy':
        neededBy ??
        {
          'changeItems': ['CHI-ITEM-1'],
        },
    'generated': ?generated,
    ...state,
  },
};

/// DEP-1, the clean baseline: its candidate filed, accepted and taken into
/// the provider's release 2.3.0, which is in work.
Map<String, Object?> _dep1({
  String state = 'in-work',
  String? flowStatus = 'accepted',
  String status = 'in-progress',
  String? providerReleaseStatus = 'inWork',
}) => {
  'id': 'DEP-1',
  'title': 'Tenant export API in tom_core',
  'description': 'The export endpoint the tenant export calls.',
  'status': 'in-progress',
  'item_types': ['dependency-change'],
  'spec': {
    'provider': 'PRV-PROV-1',
    'form': 'candidate',
    'interface': _item1,
    'neededBy': {
      'changeItems': ['CHI-ITEM-1'],
      'features': ['FPE-ITEM-1'],
      'byContract': 'phase4',
    },
    'changeItems': ['tom_uam@1.1.0#CHI-ITEM-1'],
    'generated': [
      {
        'todo': _cand,
        'flow': 'candidate@tom_core',
        'flowStatus': ?flowStatus,
        'status': status,
      },
    ],
    'state': state,
    'plannedAvailability': '2027-03-20',
    'providerRelease': 'tom_core@2.3.0',
    'providerReleaseStatus': ?providerReleaseStatus,
  },
};

List<Map<String, Object?>> _edits(List<Map<String, Object?>> deps) => [
  for (final n in [1, 2, 3, 5, 6])
    _form('PRM/CHI-ITEM-LST-$n/content', 'todo', 'tom_uam/ci$n'),
  _depch(deps),
];

Map<String, Object?> _todo(
  String ref, {
  String status = 'not-started',
  String? source,
  String? changeItem,
  String? body,
  String? due,
  bool deleted = false,
  List<Map<String, Object?>> processes = const [],
  List<String> members = const [],
  String? filedBy,
  List<String> dependencies = const [],
  List<String> blockedBy = const [],
}) => {
  'ref': ref,
  'status': status,
  'source': ?source,
  'change_item': ?changeItem,
  if (body != null) ...{'body': body, 'body_type': kDepFragmentMediaType},
  'due': ?due,
  if (deleted) 'deleted': true,
  if (processes.isNotEmpty) 'processes': processes,
  if (members.isNotEmpty) 'members': members,
  if (filedBy != null) 'filed_by': {'quest': 'tom_forge', 'todo': filedBy},
  if (dependencies.isNotEmpty) 'dependencies': dependencies,
  if (blockedBy.isNotEmpty) 'blocked_by': blockedBy,
};

List<Map<String, Object?>> _flows(String state, [String? process, String? s]) =>
    [
      {'process': 'tracking', 'owner': 'tom_uam', 'status': state},
      if (process != null) {'process': process, 'status': s},
    ];

/// The candidate of DEP-1.
Map<String, Object?> _candidate({
  String status = 'in-progress',
  String flow = 'accepted',
  String tracking = 'in-work',
  String? body,
  String? changeItem = 'tom_core@2.3.0#CHI-ITEM-7',
  String source = '${_source}DEP-1',
  bool deleted = false,
}) => _todo(
  _cand,
  status: status,
  source: source,
  changeItem: changeItem,
  body: body,
  due: '2027-03-20',
  deleted: deleted,
  processes: [
    {'process': 'tracking', 'owner': 'tom_uam', 'status': tracking},
    {'process': 'candidate', 'owner': 'tom_core', 'status': flow},
  ],
);

List<Map<String, Object?>> _todos([
  List<Map<String, Object?>> more = const [],
  Map<String, Object?>? candidate,
]) => [
  candidate ?? _candidate(),
  for (final (n, status) in [
    (1, 'in-progress'),
    (2, 'in-progress'),
    (3, 'not-started'),
    (5, 'completed'),
    (6, 'not-started'),
  ])
    _todo(
      'tom_uam/ci$n',
      status: status,
      changeItem: 'tom_uam@1.1.0#CHI-ITEM-$n',
    ),
  ...more,
];

Map<String, Object?> _case(
  String name, {
  List<Map<String, Object?>>? deps,
  List<Map<String, Object?>> extraEdits = const [],
  List<Map<String, Object?>>? todos,
  Map<String, Object?> options = const {},
}) => {
  'name': name,
  'documents': _docs,
  'edits': [
    ..._edits(deps ?? [_dep1()]),
    ...extraEdits,
  ],
  'todos': todos ?? _todos(),
  'options': {
    'ownerQuest': 'tom_uam',
    'prmSource': _prmSource,
    'providerReleases': {'tom_core@2.3.0': 'inWork'},
    ...options,
  },
};

/// Every case of the tier, in order.
List<Map<String, Object?>> depUpdateCaseInputs() {
  final model = _model();
  final iis = depCheckIis();
  final edited = depCheckIis()
    ..setContent('$_item1/content', 'The tenant export endpoint, paged.');
  final asFiled = depCheckExtract(model, iis, _item1);
  final providerEdited = depCheckExtract(model, edited, _item1);
  final bodies = {
    for (final n in [1, 2, 3, 4, 5, 6]) 'DEP-$n': asFiled,
  };
  final at = {
    'c0ffee1': {'documents': _docs, 'edits': const <Object?>[]},
  };
  final editIis = {
    'op': 'content',
    'document': _iis,
    'path': '$_item1/content',
    'value': 'The tenant export endpoint, paged.',
  };
  Map<String, Object?> member(String ref, String status, {String? due}) =>
      _todo(
        ref,
        status: status,
        source: '${_source}DEP-2',
        due: due,
        processes: _flows(switch (status) {
          'completed' => 'delivered',
          'not-started' => 'filed',
          _ => 'in-work',
        }),
      );
  final changeFiled = [
    {'todo': 'tom_uam/uamdep110_grp', 'status': 'group'},
    {'todo': 'tom_uam/uamdep110_m1', 'status': 'not-started'},
  ];
  Map<String, Object?> group({List<String> members = const ['uamdep110_m1']}) =>
      _todo(
        'tom_uam/uamdep110_grp',
        status: 'group',
        source: '${_source}DEP-2',
        members: members,
        processes: _flows('filed'),
      );

  return [
    // --- The clean baseline: nothing to file, write or propose.
    _case('clean', options: {'interfaceBodies': bodies}),

    // --- Filing, per provider kind.
    _case(
      'file-candidate',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'candidate',
          'PRV-PROV-1',
          neededBy: {
            'changeItems': ['CHI-ITEM-1'],
            'byContract': 'phase4',
          },
        ),
      ],
      options: {
        'interfaceBodies': bodies,
        'phaseDates': {'phase4': '2027-03-01'},
      },
    ),
    // An entry a later release needs is filed now, but this release's phase
    // plan gives it no due date: its phases are that release's.
    _case(
      'file-candidate-for-a-later-release',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'candidate',
          'PRV-PROV-1',
          neededBy: {
            'features': ['FPE-ITEM-1'],
            'byContract': 'phase4',
            'release': '1.2.0',
          },
        ),
      ],
      options: {
        'interfaceBodies': bodies,
        'phaseDates': {'phase4': '2027-03-01'},
      },
    ),
    _case(
      'file-change',
      deps: [
        _dep1(),
        _dep('DEP-2', 'change', 'PRV-PROV-2'),
        _dep(
          'DEP-3',
          'change',
          'PRV-PROV-2',
          neededBy: {
            'changeItems': ['CHI-ITEM-1'],
            'byContract': 'phase7',
          },
        ),
      ],
      options: {'interfaceBodies': bodies},
    ),
    _case(
      'file-change-into-the-filed-group',
      deps: [
        _dep1(),
        _dep('DEP-2', 'change', 'PRV-PROV-2', generated: changeFiled),
        _dep('DEP-3', 'change', 'PRV-PROV-2'),
      ],
      todos: _todos([group(), member('tom_uam/uamdep110_m1', 'not-started')]),
      options: {'interfaceBodies': bodies},
    ),
    _case(
      'file-fork',
      deps: [_dep1(), _dep('DEP-2', 'fork', 'PRV-PROV-3')],
      options: {'interfaceBodies': bodies},
    ),
    _case(
      'file-fork-dated',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'fork',
          'PRV-PROV-3',
          neededBy: {
            'changeItems': ['CHI-ITEM-1'],
            'byImplementation': 'phase7',
          },
        ),
      ],
      options: {
        'interfaceBodies': bodies,
        'phaseDates': {'phase7': '2027-04-10'},
      },
    ),
    _case(
      'file-negotiation',
      deps: [_dep1(), _dep('DEP-2', 'negotiation', 'PRV-PROV-4')],
      options: {'interfaceBodies': bodies},
    ),
    _case(
      'file-product',
      deps: [_dep1(), _dep('DEP-2', 'product', 'PRV-PROV-5')],
      options: {'interfaceBodies': bodies},
    ),

    // --- The back-sync, row by row.
    _case(
      'backsync-status-and-flow-status',
      deps: [
        _dep1(state: 'filed', flowStatus: 'proposed', status: 'not-started'),
      ],
    ),
    _case(
      'backsync-due-is-planned-availability',
      todos: _todos(const [], {..._candidate(), 'due': '2027-03-28'}),
    ),
    for (final s in ['planned', 'inWork', 'released'])
      _case(
        'backsync-provider-release-$s',
        options: {
          'providerReleases': {'tom_core@2.3.0': s},
        },
      ),
    _case(
      'backsync-provider-release-not-read-keeps-the-status',
      options: {'providerReleases': const <String, String>{}},
    ),
    _case(
      'backsync-candidate-not-yet-taken',
      deps: [_dep1(state: 'accepted', providerReleaseStatus: null)],
      todos: _todos(
        const [],
        _candidate(changeItem: null, tracking: 'accepted'),
      ),
    ),
    _case(
      'backsync-candidate-refused',
      todos: _todos(const [], _candidate(flow: 'refused', status: 'failed')),
    ),
    _case(
      'backsync-todo-cancelled',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'negotiation',
          'PRV-PROV-4',
          generated: [
            {'todo': 'tom_uam/uamdep110_neg', 'flow': 'negotiation@tom_uam'},
          ],
        ),
      ],
      todos: _todos([
        _todo(
          'tom_uam/uamdep110_neg',
          status: 'cancelled',
          source: '${_source}DEP-2',
          processes: _flows('filed', 'negotiation', 'open'),
        ),
      ]),
    ),
    _case(
      'backsync-change-in-work-and-due',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'change',
          'PRV-PROV-2',
          generated: [
            ...changeFiled,
            {'todo': 'tom_uam/uamdep110_m2', 'status': 'not-started'},
          ],
        ),
      ],
      todos: _todos([
        group(members: ['uamdep110_m1', 'uamdep110_m2']),
        member('tom_uam/uamdep110_m1', 'in-progress', due: '2027-03-10'),
        member('tom_uam/uamdep110_m2', 'not-started', due: '2027-03-25'),
      ]),
    ),
    _case(
      'backsync-change-available',
      deps: [
        _dep1(),
        _dep('DEP-2', 'change', 'PRV-PROV-2', generated: changeFiled),
      ],
      todos: _todos([group(), member('tom_uam/uamdep110_m1', 'completed')]),
    ),
    _case(
      'backsync-negotiation-agreed',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'negotiation',
          'PRV-PROV-4',
          generated: [
            {'todo': 'tom_uam/uamdep110_neg', 'flow': 'negotiation@tom_uam'},
          ],
        ),
      ],
      todos: _todos([
        _todo(
          'tom_uam/uamdep110_neg',
          status: 'in-progress',
          source: '${_source}DEP-2',
          body: asFiled,
          processes: _flows('filed', 'negotiation', 'agreed'),
        ),
      ]),
      options: {'interfaceBodies': bodies, 'integrationAt': at},
    ),
    _case(
      'withdrawn',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'change',
          'PRV-PROV-2',
          status: 'cancelled',
          generated: changeFiled,
        ),
      ],
      todos: _todos([group(), member('tom_uam/uamdep110_m1', 'not-started')]),
    ),
    _case(
      'moved-entry-keeps-its-todos',
      todos: _todos(
        const [],
        _candidate(source: 'tomspecs:tom_uam/releases/1.0.0/$_prm#DEP-1'),
      ),
    ),

    // --- Derived: takeable features and ready stages.
    _case(
      'derived-takeable-and-ready',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'product',
          'PRV-PROV-5',
          neededBy: {
            'features': ['FPE-ITEM-2'],
            'stages': ['STAGE-STAG-1'],
          },
          generated: [
            {'todo': 'tom_uam/uamdep110_watch', 'status': 'not-started'},
          ],
        ),
      ],
      extraEdits: [
        {
          'op': 'formField',
          'document': _sbp,
          'path': 'SBP/STAGE-STAG-LST-1/content',
          'field': 'includedFeatures',
          'value': 'FPE-ITEM-2',
        },
      ],
      todos: _todos([
        _todo(
          'tom_uam/uamdep110_watch',
          source: '${_source}DEP-2',
          processes: _flows('filed'),
        ),
      ]),
    ),

    // --- Proposals.
    _case(
      'proposal-interface-changed',
      todos: _todos(const [], _candidate(body: providerEdited)),
      options: {'interfaceBodies': bodies, 'integrationAt': at},
    ),
    _case(
      'proposal-negotiation-outcome',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'negotiation',
          'PRV-PROV-4',
          generated: [
            {'todo': 'tom_uam/uamdep110_neg', 'flow': 'negotiation@tom_uam'},
          ],
        ),
      ],
      todos: _todos([
        _todo(
          'tom_uam/uamdep110_neg',
          status: 'decision-needed',
          source: '${_source}DEP-2',
          body: providerEdited,
          processes: _flows('filed', 'negotiation', 'modified'),
        ),
      ]),
      options: {'interfaceBodies': bodies, 'integrationAt': at},
    ),
    _case(
      'proposal-body-refresh',
      extraEdits: [editIis],
      todos: _todos(const [], _candidate(body: asFiled)),
      options: {
        'interfaceBodies': {'DEP-1': providerEdited},
        'integrationAt': at,
      },
    ),
    // A member the provider added that nothing attributes: one proposal.
    _case(
      'proposal-member-added',
      deps: [
        _dep1(),
        _dep('DEP-2', 'change', 'PRV-PROV-2', generated: changeFiled),
      ],
      todos: _todos([
        group(members: ['uamdep110_m1', 'tom_forge/their-extra']),
        member('tom_uam/uamdep110_m1', 'not-started'),
        _todo('tom_forge/their-extra'),
      ]),
    ),
    // Members the provider added to the group two entries share, each
    // placed under its own entry without a question: by its source, by the
    // todo whose work filed it, by the one entry its links name; one listed
    // under the wrong entry moves. The shared group's flow comes from every
    // entry its members serve (DEP-2 delivered, DEP-3 in work: in work).
    _case(
      'shared-group-members-placed',
      deps: [
        _dep1(),
        _dep(
          'DEP-2',
          'change',
          'PRV-PROV-2',
          generated: [
            ...changeFiled,
            {'todo': 'tom_forge/by-link', 'status': 'not-started'},
          ],
        ),
        _dep(
          'DEP-3',
          'change',
          'PRV-PROV-2',
          generated: [
            {'todo': 'tom_uam/uamdep110_m3', 'status': 'in-progress'},
          ],
        ),
      ],
      todos: _todos([
        group(
          members: [
            'uamdep110_m1',
            'uamdep110_m3',
            'tom_forge/by-source',
            'tom_forge/by-filer',
            'tom_forge/by-link',
            'tom_forge/by-chain',
          ],
        ),
        member('tom_uam/uamdep110_m1', 'completed'),
        _todo(
          'tom_uam/uamdep110_m3',
          status: 'in-progress',
          source: '${_source}DEP-3',
          processes: _flows('in-work'),
        ),
        _todo('tom_forge/by-source', source: '${_source}DEP-3'),
        _todo('tom_forge/by-filer', filedBy: 'tom_uam/uamdep110_m3'),
        _todo(
          'tom_forge/by-link',
          blockedBy: ['tom_uam/uamdep110_m3'],
          dependencies: ['by-nothing'],
        ),
        _todo('tom_forge/by-chain', dependencies: ['by-filer']),
      ]),
    ),
    // The group of one entry follows it; the entry's states map onto the
    // tracking flow's statuses (available is delivered).
    _case(
      'group-tracking-delivered',
      deps: [
        _dep1(),
        _dep('DEP-2', 'change', 'PRV-PROV-2', generated: changeFiled),
      ],
      todos: _todos([
        group(),
        _todo(
          'tom_uam/uamdep110_m1',
          status: 'completed',
          source: '${_source}DEP-2',
          processes: _flows('in-work'),
        ),
      ]),
    ),
    _case(
      'proposal-todo-deleted',
      todos: _todos(const [], _candidate(deleted: true)),
    ),

    // --- The applied record and the refusal.
    _case(
      'applied',
      deps: [_dep1(), _dep('DEP-2', 'negotiation', 'PRV-PROV-4')],
      todos: _todos([
        _todo(
          'tom_uam/uamdep110_alnb-negotiate',
          source: '${_source}DEP-2',
          processes: _flows('to-file', 'negotiation', 'open'),
        ),
      ]),
      options: {
        'interfaceBodies': bodies,
        'applied': {
          'format': kDepUpdateAppliedFormat,
          'created': [
            {
              'key': 'DEP-2/negotiation',
              'entry': 'DEP-2',
              'todo': 'tom_uam/uamdep110_alnb-negotiate',
              'flow': 'negotiation@tom_uam',
              'flowStatus': 'open',
              'status': 'not-started',
            },
          ],
        },
      },
    ),
    _case(
      'applied-invalid',
      options: {
        'applied': {
          'format': kDepUpdateAppliedFormat,
          'created': [
            {'entry': 'DEP-9', 'todo': 'tom_uam/x'},
          ],
        },
      },
    ),
    _case(
      'refused-not-a-list',
      options: {'rawDepch': 'The dependencies are written later.\n'},
    ),
    _case(
      'refused-embedded-parse',
      options: {'rawDepch': '- id: DEP-1\n  spec: [unclosed\n'},
    ),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runDepUpdateCase(
  Map<String, dynamic> c,
  ReleaseCaseContext ctx,
) {
  final docs = ctx.documents(
    (c['documents'] as List).cast<String>(),
    c['edits'] as List,
  );
  final o = (c['options'] as Map).cast<String, Object?>();
  // A block a person edited that no longer reads: stored as written, past
  // the checks setContent makes (the Markdown reader keeps such a block).
  final raw = o['rawDepch'];
  if (raw is String) {
    final json = docs[_prm]!.toJson();
    (json['content'] as Map)['PRM/dependencyChanges/content'] = raw;
    docs[_prm]!.loadJson(json);
  }
  final release = SpecRelease.read(SpecDocumentSet(ctx.model, docs))!;
  final at = <String, SpecDocument>{};
  for (final MapEntry(:key, :value)
      in ((o['integrationAt'] as Map?) ?? const {}).entries) {
    final side = value as Map;
    at['$key'] = ctx.documents(
      (side['documents'] as List).cast<String>(),
      side['edits'] as List,
    )[_iis]!;
  }
  Map<String, String> strings(String key) =>
      ((o[key] as Map?) ?? const {}).cast<String, String>();
  final todos = [
    for (final t in (c['todos'] as List).cast<Map>())
      SpecDepTodo.fromJson(t.cast<String, Object?>()),
  ];
  final SpecDepUpdateResult result;
  try {
    final applied = o['applied'] as Map?;
    result = applied == null
        ? planDependencyUpdate(
            release,
            todos: todos,
            ownerQuest: o['ownerQuest'] as String,
            prmSource: o['prmSource'] as String,
            interfaceBodies: strings('interfaceBodies'),
            providerReleases: strings('providerReleases'),
            phaseDates: strings('phaseDates'),
            gate: o['gate'] as String?,
            integrationAt: at,
          )
        : applyDependencyUpdate(
            release,
            applied.cast<String, Object?>(),
            todos: todos,
            ownerQuest: o['ownerQuest'] as String,
            prmSource: o['prmSource'] as String,
            interfaceBodies: strings('interfaceBodies'),
            providerReleases: strings('providerReleases'),
            phaseDates: strings('phaseDates'),
            gate: o['gate'] as String?,
            integrationAt: at,
          );
  } on SpecDepUpdateRefusal catch (e) {
    return {
      'refused': {'code': e.code},
    };
  }
  final prm = docs[_prm]!;
  result.writeTo(prm, ctx.model);
  return {
    'plan': result.plan.toJson(),
    'depch': prm.content(release.dependencyChangesPath),
  };
}

String _esc(String s) =>
    s.replaceAll('\\', r'\\').replaceAll('\n', r'\n').replaceAll('\t', r'\t');

/// A plan entry as the log writes it: a body by its length.
Object? _short(Object? v) => switch (v) {
  Map() => {
    for (final e in v.entries)
      '${e.key}': e.key == 'body' || e.key == 'ours' || e.key == 'theirs'
          ? (e.value is String
                ? '<${(e.value as String).length} chars>'
                : e.value)
          : _short(e.value),
  },
  List() => [for (final x in v) _short(x)],
  _ => v,
};

/// The log the runtimes compare: a header, the `FORMAT`, then per case its
/// `CASE` line and either `REFUSED` or one line per plan entry (`C`reate,
/// `U`pdate, `P`lace, `PR`oposal, `M`essage, `W`rite, `F`inding), the
/// `D`erived part and the dependency changes' text (`T`).
String depUpdateLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM dependency update — corpus/dep_update_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t1');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    b.writeln('CASE\t$i\t${c['name']}');
    final e = c['expect'] as Map;
    if (e['refused'] != null) {
      b.writeln('REFUSED\t${(e['refused'] as Map)['code']}');
      continue;
    }
    final plan = e['plan'] as Map;
    for (final (tag, key) in [
      ('C', 'create'),
      ('U', 'update'),
      ('P', 'place'),
      ('PR', 'proposals'),
      ('M', 'messages'),
      ('W', 'prmWrites'),
    ]) {
      for (final x in plan[key] as List) {
        b.writeln('$tag\t${jsonEncode(_short(x))}');
      }
    }
    for (final f in ((plan['check'] as Map)['findings'] as List).cast<Map>()) {
      b.writeln(
        'F\t${f['code']}\t${f['entry'] ?? '-'}\t${f['todo'] ?? '-'}\t'
        '${f['side'] ?? '-'}',
      );
    }
    b
      ..writeln('D\t${jsonEncode(plan['derived'])}')
      ..writeln('T\t${_esc('${e['depch'] ?? ''}')}');
  }
  return b.toString();
}

/// The file `dep_update_cases.json`.
Map<String, Object?> buildDepUpdateCases(ReleaseCaseContext ctx) => {
  'description': depUpdateCasesDescription,
  'model': depUpdateMetaFile,
  'cases': [
    for (final c in depUpdateCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runDepUpdateCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
