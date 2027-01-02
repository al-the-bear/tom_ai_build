// The dependency double-check tier of the conformance corpus
// (`tom_specs_release_cycles.md`, the dependency changes; `tomspecs
// :spec-dep-check`): `tom_som_conformance/corpus/dep_check_cases.json`, its
// model `dep_check.meta.json` (the release tier's model with an integration
// specification `IIS` cut down to its external interfaces), its document
// `dep_check/dep_check.iis.tomspecs.yaml` beside the release tier's Blueprint
// and `PRM`, and the golden log `tom_som_conformance/golden/dep_check/
// dart.log`.
//
// The Dart reference builds the files (`UPDATE_CORPUS=1` or
// `UPDATE_DEP_CHECK=1`) and, on every run, replays the committed cases and
// compares each outcome with the case's `expect` and the log with the golden
// byte for byte. The TypeScript runtime replays the same file and writes
// `golden/dep_check/typescript.log`, which must equal the Dart log.
//
// A case: `name`; `documents` (corpus files) and `edits` (as the release tier
// applies them); `todos` (SpecDepTodo snapshots: ref, status, source,
// change_item, body, body_type, deleted, processes [{process, owner,
// status}], members); `options`: `unreadable`, `excused`, `gate`, `prmFile`,
// `otherReleases` [{documents, edits}], `integrationAt` {commit: {documents,
// edits}} (the integration specification at a commit); `expect`: `findings`
// (SpecDepCheckFinding.toJson, in check order).
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'release_case_runner.dart';

/// The model file of the tier.
const depCheckMetaFile = 'dep_check.meta.json';

/// The integration specification of the tier.
const depCheckIisFile = 'dep_check/dep_check.iis.tomspecs.yaml';

const _prm = 'release.prm.tomspecs.yaml';
const _iis = 'dep_check.iis.tomspecs.yaml';
const _iisItem = 'IIS/externalInterfaces/EIE-INTE-LST-1';

/// A fragment of another document of the set, as the interface extract
/// carries it after the interface's own (SOM §12.9): the Blueprint's feature
/// the interface uses.
const _otherFragment =
    '# TomSpecs document (*.tomspecs.yaml). Hierarchical format v2.\n'
    'version: 2\n'
    'fragment:\n'
    '  mediaType: application/vnd.tom.tomspecs.fragment+yaml\n'
    '  source: "release/release.sbp.tomspecs.yaml"\n'
    '  referencedBy: "IIS/externalInterfaces/EIE-INTE-LST-1"\n'
    '  commit: "c0ffee1"\n'
    '  referenced: ["SBP/FPE-ITEM-LST-1"]\n'
    'document:\n'
    '  SBP D00SolutionBlueprint:\n'
    '    FPE-ITEM-LST features:\n'
    '      FPE-ITEM-1:\n'
    '        content:\n'
    '          name: |2-\n'
    '            Tenant export\n';
const _source = 'tomspecs:tom_uam/releases/1.1.0/release.prm.tomspecs.yaml#';

/// The description of `dep_check_cases.json`.
const depCheckCasesDescription =
    'The dependency double check (tom_specs_release_cycles.md, the '
    'dependency changes; tomspecs :spec-dep-check): a release document PRM '
    '(its dependency changes and change set) against a snapshot of the todo '
    'files, with the integration specification for the body drift and the '
    'missing dependency changes. Model: dep_check.meta.json; document files '
    'are relative to this folder. Replayed by the Dart and TypeScript '
    'runtimes; their logs are golden/dep_check/<language>.log.';

// ---------------------------------------------------------------------------
// The model
// ---------------------------------------------------------------------------

Map<String, Object?> _cls(
  String name,
  String sectionId,
  List<Map<String, Object?>> fields, {
  String? document,
}) => {
  'name': name,
  'sectionId': sectionId,
  'annotations': [
    if (document != null)
      {
        'name': 'Document',
        'arguments': {'title': document},
      },
    {
      'name': 'SectionId',
      'arguments': {'id': sectionId},
    },
  ],
  'fields': [
    for (var i = 0; i < fields.length; i++)
      {...fields[i], 'serializationOrder': i},
  ],
};

const _text = {'name': 'content', 'kind': 'content', 'contentType': 'text'};

/// `dep_check.meta.json`: the release tier's model with the integration
/// specification `IIS` cut down to its external interfaces, each with the
/// identification form `EIE-IDEN` (external system, provider, offered as
/// is).
Map<String, Object?> depCheckMeta() {
  final meta = releaseMeta();
  final classes = Map<String, Object?>.of(
    meta['classes'] as Map<String, Object?>,
  );
  for (final c in [
    _cls('D07IntegrationInterfaceSpecification', 'IIS', [
      _text,
      {
        'name': 'externalInterfaces',
        'kind': 'complex',
        'type': 'IisExternalInterfaces',
      },
    ], document: 'Integration & Interface Specification'),
    _cls('IisExternalInterfaces', 'EXIN', [
      _text,
      {
        'name': 'interfaces',
        'kind': 'list',
        'sectionId': 'EIE-INTE-LST',
        'sectionIdPattern': 'EIE-INTE-xxx',
        'elementType': 'IisExternalInterfaceEntry',
        'elementIsComplex': true,
      },
    ]),
    _cls('IisExternalInterfaceEntry', 'EIE', [
      _text,
      {
        'name': 'identificationContent',
        'kind': 'form',
        'sectionId': 'EIE-IDEN',
        'formFields': [
          {
            'name': 'externalSystem',
            'label': 'externalSystem',
            'type': 'String',
          },
          {'name': 'provider', 'label': 'provider', 'type': 'String'},
          {
            'name': 'providerOffersAsIs',
            'label': 'providerOffersAsIs',
            'type': 'bool',
          },
        ],
      },
    ]),
  ]) {
    classes[c['name'] as String] = c;
  }
  return {
    ...meta,
    'modelVersionLabel': 'dep-check-1.0',
    'classCount': classes.length,
    'rootCount': 3,
    'roots': [
      ...(meta['roots'] as List),
      {
        'type': 'D07IntegrationInterfaceSpecification',
        'title': 'Integration & Interface Specification',
        'sectionId': 'IIS',
        'description':
            'The dependency-check fixture: the external interfaces, each '
            'naming its provider.',
      },
    ],
    'classes': classes,
  };
}

/// The integration specification: two interfaces of the provider
/// `PRV-PROV-1`, the second offered as is, and a third of no provider.
SpecDocument depCheckIis() {
  final d = SpecDocument();
  d.setContent('IIS/content', 'Tom UAM 1.1.0: the external interfaces.');
  d.setContent('IIS/externalInterfaces/content', 'The interfaces to Tom Core.');
  void entry(String text, Map<String, String> form) {
    const list = 'IIS/externalInterfaces/EIE-INTE-LST';
    final item = d.addListItem(
      list,
      sectionId: 'EIE-INTE-${d.listItemCount(list) + 1}',
    );
    d.setContent('$item/content', text);
    for (final MapEntry(:key, :value) in form.entries) {
      d.setFormField('$item/EIE-IDEN', key, value);
    }
  }

  entry('The tenant export endpoint the export calls.', {
    'externalSystem': 'Tom Core export API',
    'provider': 'PRV-PROV-1',
  });
  entry('The tenant directory read at sign-in.', {
    'externalSystem': 'Tom Core directory',
    'provider': 'PRV-PROV-1',
    'providerOffersAsIs': 'true',
  });
  entry('The audit feed, served by our own platform.', {
    'externalSystem': 'Audit feed',
  });
  return d;
}

/// The corpus files the builder writes besides the cases.
Map<String, String> depCheckCorpusFiles() {
  final meta = depCheckMeta();
  final model = SpecModel.fromJson(
    jsonDecode(jsonEncode(meta)) as Map<String, dynamic>,
  );
  return {
    depCheckMetaFile: releaseJsonFile(meta),
    depCheckIisFile: SpecDocumentYaml.encode(
      document: depCheckIis(),
      tree: buildSomMetaTree(
        model,
        rootType: 'D07IntegrationInterfaceSpecification',
      ),
    ),
  };
}

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

const _docs = [releaseSbpFile, releasePrmFile, depCheckIisFile];

Map<String, Object?> _form(String path, String field, String value) => {
  'op': 'formField',
  'document': _prm,
  'path': path,
  'field': field,
  'value': value,
};

/// The dependency changes of the clean base: DEP-1 on the first interface,
/// its candidate filed and completed.
Map<String, Object?> _dep({
  String id = 'DEP-1',
  String interface = _iisItem,
  Map<String, Object?>? neededBy,
  List<Map<String, Object?>>? generated,
  String status = 'in-progress',
  String due = '2027-03-15',
}) => {
  'id': id,
  'title': 'Tenant export API in tom_core',
  'description': 'The export endpoint the tenant export calls.',
  'status': status,
  'due': due,
  'item_types': ['dependency-change'],
  'spec': {
    'provider': 'PRV-PROV-1',
    'form': 'candidate',
    'interface': interface,
    'neededBy':
        neededBy ??
        {
          'changeItems': ['CHI-ITEM-1'],
          'features': ['FPE-ITEM-1'],
          'byContract': 'phase4',
        },
    'changeItems': ['tom_uam@1.1.0#CHI-ITEM-1'],
    'generated':
        generated ??
        [
          {
            'todo': 'tom_core/cand_algs-tenant-export',
            'flow': 'candidate@tom_core',
            'status': 'completed',
          },
        ],
  },
};

Map<String, Object?> _depch(List<Map<String, Object?>> entries) => {
  'op': 'embedded',
  'document': _prm,
  'path': 'PRM/dependencyChanges/content',
  'value': entries,
};

/// The base edits: every item that is still in the set names its todo.
List<Map<String, Object?>> _baseEdits([List<Map<String, Object?>>? deps]) => [
  for (final n in [1, 2, 3, 5, 6])
    _form('PRM/CHI-ITEM-LST-$n/content', 'todo', 'tom_uam/ci$n'),
  _depch(deps ?? [_dep()]),
];

Map<String, Object?> _todo(
  String ref, {
  String status = 'not-started',
  String? source,
  String? changeItem,
  String? body,
  bool deleted = false,
  List<Map<String, Object?>> processes = const [],
  List<String> members = const [],
}) => {
  'ref': ref,
  'status': status,
  if (source != null) 'source': source,
  if (changeItem != null) 'change_item': changeItem,
  if (body != null) ...{'body': body, 'body_type': kDepFragmentMediaType},
  if (deleted) 'deleted': true,
  if (processes.isNotEmpty) 'processes': processes,
  if (members.isNotEmpty) 'members': members,
};

/// The candidate todo of DEP-1, with its flow at [flow].
Map<String, Object?> _candidate({
  String status = 'completed',
  String flow = 'accepted',
  String source = '${_source}DEP-1',
  String? body,
  bool deleted = false,
}) => _todo(
  'tom_core/cand_algs-tenant-export',
  status: status,
  source: source,
  body: body,
  deleted: deleted,
  processes: [
    {'process': 'candidate', 'status': flow},
  ],
);

/// The todos of the clean base: the candidate and one todo per item still in
/// the set, each in a state that agrees with its item.
List<Map<String, Object?>> _baseTodos({Map<String, Object?>? candidate}) => [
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
];

Map<String, Object?> _case(
  String name, {
  List<Map<String, Object?>>? edits,
  List<Map<String, Object?>>? todos,
  Map<String, Object?> options = const {},
}) => {
  'name': name,
  'documents': _docs,
  'edits': edits ?? _baseEdits(),
  'todos': todos ?? _baseTodos(),
  'options': {'prmFile': _prm, ...options},
};

/// The interface extract of [path] of [iis] as a todo body (SOM §12.9).
String depCheckExtract(
  SpecModel model,
  SpecDocument iis,
  String path, {
  String commit = 'c0ffee1',
}) {
  final x = sectionExtract(model, iis, path);
  final yaml = SpecDocumentYaml.encode(
    document: x.document,
    tree: buildSomMetaTree(
      model,
      rootType: 'D07IntegrationInterfaceSpecification',
    ),
  );
  final header =
      'fragment:\n'
      '  mediaType: $kDepFragmentMediaType\n'
      '  source: "dep_check/dep_check.iis.tomspecs.yaml"\n'
      '  path: "$path"\n'
      '  commit: "$commit"\n';
  final at = yaml.indexOf('\ndocument:');
  return at < 0
      ? '$yaml$header'
      : '${yaml.substring(0, at + 1)}$header${yaml.substring(at + 1)}';
}

/// Every case of the tier, in order.
List<Map<String, Object?>> depCheckCaseInputs() {
  final model = SpecModel.fromJson(
    jsonDecode(jsonEncode(depCheckMeta())) as Map<String, dynamic>,
  );
  final iis = depCheckIis();
  final edited = depCheckIis()
    ..setContent('$_iisItem/content', 'The tenant export endpoint, paged.');
  final asFiled = depCheckExtract(model, iis, _iisItem);
  final providerEdited = depCheckExtract(model, edited, _iisItem);
  final editIis = {
    'op': 'content',
    'document': _iis,
    'path': '$_iisItem/content',
    'value': 'The tenant export endpoint, paged.',
  };
  final otherRelease = {
    'documents': [releaseSbpFile, releasePrmFile],
    'edits': [
      _form('PRM/release/content', 'version', '1.2.0'),
      _depch([_dep(id: 'DEP-2')]),
    ],
  };
  final sharedSource =
      'tomspecs:tom_uam/releases/1.2.0/release.prm.tomspecs.yaml#DEP-2';

  return [
    _case('clean'),
    _case('depNotFiled', edits: _baseEdits([_dep(generated: [])])),
    _case(
      'depNotFiled-excused-since',
      edits: _baseEdits([_dep(generated: [])]),
      options: {
        'excused': ['DEP-1'],
      },
    ),
    _case(
      'depOrphanTodo',
      todos: [
        ..._baseTodos(),
        _todo('tom_core/stray', source: '${_source}DEP-9'),
      ],
    ),
    _case(
      'depOrphanTodo-other-release-not-an-orphan',
      todos: [
        ..._baseTodos(),
        _todo(
          'tom_core/stray',
          source:
              'tomspecs:tom_uam/releases/1.0.0/release.prm.tomspecs.yaml#DEP-9',
        ),
      ],
    ),
    _case(
      'depStateMismatch-status',
      todos: _baseTodos(candidate: _candidate(status: 'in-progress')),
    ),
    _case(
      'depStateMismatch-flow-status',
      edits: _baseEdits([
        _dep(
          generated: [
            {
              'todo': 'tom_core/cand_algs-tenant-export',
              'flow': 'candidate@tom_core',
              'flowStatus': 'proposed',
              'status': 'completed',
            },
          ],
        ),
      ]),
    ),
    _case(
      'depStateMismatch-flow-not-run',
      edits: _baseEdits([
        _dep(
          generated: [
            {
              'todo': 'tom_core/cand_algs-tenant-export',
              'flow': 'negotiation@tom_uam',
              'status': 'completed',
            },
          ],
        ),
      ]),
    ),
    _case(
      'depStateMismatch-source-names-another-release',
      todos: _baseTodos(candidate: _candidate(source: sharedSource)),
    ),
    _case(
      'shared-todo-accepted-across-releases',
      todos: _baseTodos(candidate: _candidate(source: sharedSource)),
      options: {
        'otherReleases': [otherRelease],
      },
    ),
    _case(
      'shared-todo-refused-for-another-interface',
      todos: _baseTodos(candidate: _candidate(source: sharedSource)),
      options: {
        'otherReleases': [
          {
            'documents': [releaseSbpFile, releasePrmFile],
            'edits': [
              _form('PRM/release/content', 'version', '1.2.0'),
              _depch([
                _dep(
                  id: 'DEP-2',
                  interface: 'IIS/externalInterfaces/EIE-INTE-LST-2',
                ),
              ]),
            ],
          },
        ],
      },
    ),
    _case(
      'depBodyDrift-none',
      todos: _baseTodos(candidate: _candidate(body: asFiled)),
      options: {
        'integrationAt': {
          'c0ffee1': {'documents': _docs, 'edits': const []},
        },
      },
    ),
    // A body with a fragment of another document after the interface's own
    // (SOM §12.9, tom_specs rcyfin2): only the first document is compared.
    _case(
      'depBodyDrift-none-with-a-fragment-of-another-document',
      todos: _baseTodos(
        candidate: _candidate(body: '$asFiled---\n$_otherFragment'),
      ),
      options: {
        'integrationAt': {
          'c0ffee1': {'documents': _docs, 'edits': const []},
        },
      },
    ),
    _case(
      'depBodyDrift-theirs',
      todos: _baseTodos(candidate: _candidate(body: providerEdited)),
      options: {
        'integrationAt': {
          'c0ffee1': {'documents': _docs, 'edits': const []},
        },
      },
    ),
    _case(
      'depBodyDrift-ours',
      edits: [..._baseEdits(), editIis],
      todos: _baseTodos(candidate: _candidate(body: asFiled)),
      options: {
        'integrationAt': {
          'c0ffee1': {'documents': _docs, 'edits': const []},
        },
      },
    ),
    _case(
      'depBodyDrift-marks-read-accepted',
      edits: [
        ..._baseEdits(),
        {
          'op': 'content',
          'document': _iis,
          'path': '$_iisItem/content',
          'value': 'The tenant export endpoint{++, paged++}.',
        },
      ],
      todos: _baseTodos(candidate: _candidate(body: providerEdited)),
    ),
    _case(
      'depBodyDrift-unknown-without-the-commit',
      edits: [..._baseEdits(), editIis],
      todos: _baseTodos(candidate: _candidate(body: asFiled)),
    ),
    _case(
      'depAddedTodo',
      edits: _baseEdits([
        _dep(
          generated: [
            {'todo': 'tom_core/grp', 'status': 'group'},
            {'todo': 'tom_core/m1', 'status': 'completed'},
          ],
        ),
      ]),
      todos: [
        ..._baseTodos(),
        _todo(
          'tom_core/grp',
          status: 'group',
          source: '${_source}DEP-1',
          members: ['m1', 'tom_core/m2'],
        ),
        _todo('tom_core/m1', status: 'completed', source: '${_source}DEP-1'),
        _todo('tom_core/m2', source: '${_source}DEP-1'),
      ],
    ),
    _case(
      'depAddedTodo-every-member-listed',
      edits: _baseEdits([
        _dep(
          generated: [
            {'todo': 'tom_core/grp', 'status': 'group'},
            {'todo': 'tom_core/m1', 'status': 'completed'},
          ],
        ),
      ]),
      todos: [
        ..._baseTodos(),
        _todo(
          'tom_core/grp',
          status: 'group',
          source: '${_source}DEP-1',
          members: ['m1'],
        ),
        _todo('tom_core/m1', status: 'completed', source: '${_source}DEP-1'),
      ],
    ),
    _case(
      'depNotAvailable-without-gate',
      edits: _baseEdits([
        _dep(
          due: '2027-06-01',
          generated: [
            {
              'todo': 'tom_core/cand_algs-tenant-export',
              'flow': 'candidate@tom_core',
              'status': 'in-progress',
            },
          ],
        ),
      ]),
      todos: _baseTodos(
        candidate: _candidate(status: 'in-progress', flow: 'proposed'),
      ),
    ),
    _case(
      'depNotAvailable-planned-by-the-release',
      edits: _baseEdits([
        _dep(
          due: '2027-04-01',
          generated: [
            {
              'todo': 'tom_core/cand_algs-tenant-export',
              'flow': 'candidate@tom_core',
              'status': 'in-progress',
            },
          ],
        ),
      ]),
      todos: _baseTodos(
        candidate: _candidate(status: 'in-progress', flow: 'proposed'),
      ),
    ),
    for (final (gate, flow) in [
      ('G3.2', 'proposed'),
      ('G3.2', 'accepted'),
      ('G6.2', 'accepted'),
      ('G3.1', 'proposed'),
    ])
      _case(
        'depNotAvailable-gate-$gate-$flow',
        edits: _baseEdits([
          _dep(
            generated: [
              {
                'todo': 'tom_core/cand_algs-tenant-export',
                'flow': 'candidate@tom_core',
                'status': 'in-progress',
              },
            ],
          ),
        ]),
        todos: _baseTodos(
          candidate: _candidate(status: 'in-progress', flow: flow),
        ),
        options: {'gate': gate},
      ),
    // An entry a later release needs (`neededBy.release`) is filed and
    // checked, but neither counted at this release's gate nor unneeded here.
    for (final release in ['1.2.0', 'tom_uam@1.2.0', '1.1.0'])
      _case(
        'neededBy-release-$release-at-gate-G3.2',
        edits: _baseEdits([
          _dep(
            neededBy: {
              'changeItems': ['CHI-ITEM-1'],
              'features': ['FPE-ITEM-1'],
              'byContract': 'phase4',
              'release': release,
            },
            generated: [
              {
                'todo': 'tom_core/cand_algs-tenant-export',
                'flow': 'candidate@tom_core',
                'status': 'in-progress',
              },
            ],
          ),
        ]),
        todos: _baseTodos(
          candidate: _candidate(status: 'in-progress', flow: 'proposed'),
        ),
        options: {'gate': 'G3.2'},
      ),
    _case(
      'neededBy-release-later-not-unneeded',
      edits: _baseEdits([
        _dep(
          neededBy: {
            'changeItems': ['CHI-ITEM-4'],
            'release': '1.2.0',
          },
        ),
      ]),
    ),
    _case(
      'depUnneeded',
      edits: _baseEdits([
        _dep(
          neededBy: {
            'changeItems': ['CHI-ITEM-4'],
          },
        ),
      ]),
    ),
    _case(
      'depUnneeded-a-stage-needs-it',
      edits: _baseEdits([
        _dep(
          neededBy: {
            'changeItems': ['CHI-ITEM-4'],
            'stages': ['STAGE-STAG-2'],
          },
        ),
      ]),
    ),
    _case(
      'depMissing',
      edits: [
        ..._baseEdits(),
        {
          'op': 'formField',
          'document': _iis,
          'path': 'IIS/externalInterfaces/EIE-INTE-LST-2/EIE-IDEN',
          'field': 'providerOffersAsIs',
          'value': '',
        },
        {
          'op': 'formField',
          'document': _iis,
          'path': 'IIS/externalInterfaces/EIE-INTE-LST-3/EIE-IDEN',
          'field': 'provider',
          'value': 'PRV-PROV-7',
        },
      ],
    ),
    _case(
      'depRefDeleted',
      todos: _baseTodos(candidate: _candidate(deleted: true)),
    ),
    _case(
      'ciNoTodo',
      edits: [
        ..._baseEdits(),
        _form('PRM/CHI-ITEM-LST-3/content', 'todo', ''),
        _form('PRM/CHI-ITEM-LST-6/content', 'todo', 'tom_uam/gone'),
      ],
    ),
    _case(
      'ciTodoNotInSet',
      todos: [
        ..._baseTodos(),
        _todo('tom_uam/ci9', changeItem: 'tom_uam@1.1.0#CHI-ITEM-9'),
        _todo('tom_uam/ci4', changeItem: 'tom_uam@1.1.0#CHI-ITEM-4'),
        _todo('tom_uam/other', changeItem: 'tom_uam@1.0.0#CHI-ITEM-9'),
      ],
    ),
    _case(
      'ciStateMismatch',
      todos: [
        _candidate(),
        for (final (n, status) in [
          (1, 'in-progress'),
          (2, 'in-progress'),
          (3, 'cancelled'),
          (5, 'in-progress'),
          (6, 'cancelled'),
        ])
          _todo(
            'tom_uam/ci$n',
            status: status,
            changeItem: 'tom_uam@1.1.0#CHI-ITEM-$n',
          ),
      ],
    ),
    _case(
      'ciTwoTodos',
      todos: [
        ..._baseTodos(),
        _todo('tom_uam/ci1b', changeItem: 'tom_uam@1.1.0#CHI-ITEM-1'),
      ],
    ),
    _case(
      'todoFileUnreadable',
      options: {
        'unreadable': ['tom_core/todos.tom_core.todo.yaml'],
      },
    ),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runDepCheckCase(
  Map<String, dynamic> c,
  ReleaseCaseContext ctx,
) {
  SpecRelease read(Map side) => SpecRelease.read(
    ctx.set((side['documents'] as List).cast<String>(), side['edits'] as List),
  )!;
  final release = read(c);
  final o = (c['options'] as Map).cast<String, Object?>();
  final at = <String, SpecDocument>{};
  for (final MapEntry(:key, :value)
      in ((o['integrationAt'] as Map?) ?? const {}).entries) {
    final side = value as Map;
    final docs = ctx.documents(
      (side['documents'] as List).cast<String>(),
      side['edits'] as List,
    );
    at['$key'] = docs[_iis]!;
  }
  final result = checkDependencies(
    release,
    todos: [
      for (final t in (c['todos'] as List).cast<Map>())
        SpecDepTodo.fromJson(t.cast<String, Object?>()),
    ],
    unreadable: ((o['unreadable'] as List?) ?? const []).cast<String>(),
    otherReleases: [
      for (final s in ((o['otherReleases'] as List?) ?? const []).cast<Map>())
        read(s),
    ],
    excusedEntries: {...((o['excused'] as List?) ?? const []).cast<String>()},
    gate: o['gate'] as String?,
    prmFile: o['prmFile'] as String?,
    integrationAt: at,
  );
  return {
    'findings': [for (final f in result.findings) f.toJson()],
  };
}

String _esc(String s) =>
    s.replaceAll('\\', r'\\').replaceAll('\n', r'\n').replaceAll('\t', r'\t');

/// The log the runtimes compare: a header, the `FORMAT`, then one `CASE`
/// line per case, one `F` line per finding and the `COUNT`.
String depCheckLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM dependency double check — corpus/dep_check_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t1');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    b.writeln('CASE\t$i\t${c['name']}');
    final findings = ((c['expect'] as Map)['findings'] as List).cast<Map>();
    for (final f in findings) {
      b.writeln(
        'F\t${f['code']}\t${f['entry'] ?? '-'}\t${f['item'] ?? '-'}\t'
        '${f['todo'] ?? '-'}\t${f['side'] ?? '-'}\t${_esc('${f['detail']}')}',
      );
    }
    b.writeln('COUNT\t${findings.length}');
  }
  return b.toString();
}

/// The file `dep_check_cases.json`.
Map<String, Object?> buildDepCheckCases(ReleaseCaseContext ctx) => {
  'description': depCheckCasesDescription,
  'model': depCheckMetaFile,
  'cases': [
    for (final c in depCheckCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runDepCheckCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
