// The round-end tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format,
// `tom_specs_model/doc/tom_specs_change_report.md`): `compareSpecVersions`
// (two versions of a document, value by value), the views it reads values
// through, `diffEmbeddedValues`, and `roundEnd` — the changes with their
// change items and attribution, the changed sections as they stood and
// stand, the change report, the documents with their release change marks
// removed, and the refusals — `tom_som_conformance/corpus/round_end_cases.json`,
// replayed by the Dart and TypeScript runtimes; golden log
// `tom_som_conformance/golden/round_end/dart.log`.
//
// The cases use the change-marks tier's model, document and schemas
// (`change_marks.meta.json`, `change_marks/change_marks.sbp.tomspecs.yaml`,
// `change_schemas/`, written by `change_mark_case_runner.dart`) and the
// release tier's release document (`release/release.prm.tomspecs.yaml`). The
// Dart reference writes the case file and the log (`UPDATE_CORPUS=1` or
// `UPDATE_ROUND_END=1`) and, on every run, replays the committed cases.
//
// A document of a case is `{name, file, edits}`: the corpus file read from
// YAML (unbound: `embeddedBinding` null), named `name`, its `edits` applied in
// order. A plain edit writes the document directly; a `mark…` edit goes
// through a `SpecChangeWriter` with the context `{items (default
// [CHI-ITEM-3]), author alice, at 2027-03-01T10:00+01:00}`, the model and the
// corpus schemas:
//
// | op | fields | does |
// | --- | --- | --- |
// | content / formField / headline | path, field, value | set the value ("" clears) |
// | codeSpec / units | path, value | set the marker ("" clears) |
// | changes | path, value (list) | setChanges |
// | embedded | path, value | setEmbedded (the model, the corpus schemas) |
// | addItem | path, sectionId? | addListItem (the list at path) |
// | removeItem | path | removeListItem |
// | moveItem | path, toIndex | moveListItem (the model) |
// | itemId | path, sectionId | setItemSectionId |
// | clear | path | removeValuesUnder |
// | markContent / markFormField / markHeadline | path, field, value, items? | the writer's setContent / setFormField / setHeadline |
// | markAddItem | path, sectionId?, items? | the writer's addListItem |
// | markRemoveItem | path, items? | the writer's removeListItem |
// | markMoveItem | path, toIndex, items? | the writer's moveListItem |
// | markItemId | path, sectionId, items? | the writer's setItemSectionId |
// | markEmbedded | path, value, items? | the writer's setEmbedded |
//
// Case kinds (each case: `name`, `kind`, the inputs below, `expect`):
//
// | kind | inputs | expect |
// | --- | --- | --- |
// | views | texts [text] | rows [[text, release view, round original]] |
// | embeddedDiff | from, to (JSON values), itemKey? | changes (SpecEmbeddedChange.toJson) |
// | compare | from, to (documents), view (`release` / `raw`), model (default true) | comparison (SpecVersionComparison.toJson) |
// | roundEnd | prm (document), from, to ([document]), round, step?, fromCommit, toCommit, reportOnly | refused (SpecRoundEndRefusal.toJson) or null; result (SpecRoundEnd.toJson) or null; report (text); documents {name: YAML of the cleaned document} |
//
// The YAML is `SpecDocumentYaml.encode` with the root's tree and no model
// version stamp.
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'change_mark_case_runner.dart';
import 'release_case_runner.dart'
    show releaseBaseDependencyChanges, releasePrmFile;

/// The description of `round_end_cases.json`.
const roundEndCasesDescription =
    'The end of a review round (tom_specs_release_cycles.md §RCY-MRK-RND; '
    'tom_specs_model/doc/tom_specs_change_report.md): compareSpecVersions — '
    'two versions of a document compared value by value, list items matched '
    'by section id, embedded values by item key — the views a value is read '
    'through, diffEmbeddedValues, and roundEnd — the changes with their '
    'change items and attribution, the changed sections as they stood and '
    'stand, the change report and the documents with their release change '
    'marks removed, and the refusals. Model: change_marks.meta.json; '
    'schemas: change_schemas/; document files are relative to this folder. '
    'Replayed by the Dart and TypeScript runtimes; their logs are '
    'golden/round_end/<language>.log.';

const _sbp = changeMarksSbpFile;
const _fre = 'SBP/requirements/FRE-REQU-LST';
const _at = '2027-03-01T10:00+01:00';

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

Map<String, Object?> _doc(
  String name, [
  List<Map<String, Object?>> edits = const [],
  String file = _sbp,
]) => {'name': name, 'file': file, 'edits': edits};

Map<String, Object?> _e(String op, String path, [Map<String, Object?>? more]) =>
    {'op': op, 'path': path, ...?more};

Map<String, Object?> _ff(String path, String field, String value) =>
    _e('formField', path, {'field': field, 'value': value});

Map<String, Object?> _mff(
  String path,
  String field,
  String value, [
  List<String>? items,
]) => _e('markFormField', path, {
  'field': field,
  'value': value,
  if (items != null) 'items': items,
});

Map<String, Object?> _rel(String field, String value) =>
    _ff('PRM/release/content', field, value);

/// The task register as the corpus holds it, with [edit] applied to a copy.
List<Map<String, Object?>> _tasks(
  void Function(List<Map<String, Object?>> t) edit,
) {
  final tasks = <Map<String, Object?>>[
    {
      'id': 'T-1',
      'title': 'Export audit',
      'description': 'Write the export to the audit log.',
      'status': 'open',
      'due': '2027-03-01',
      'details': {'rationale': 'Auditors ask for it.', 'owner': 'platform'},
    },
    {
      'id': 'T-2',
      'title': 'Expiry job',
      'description': 'Run the expiry job every hour.',
      'status': 'open',
      'due': '2027-03-15',
    },
  ];
  edit(tasks);
  return tasks;
}

/// The release document's dependency changes: the release tier's DEP-1,
/// [dep1] applied to a copy, and, with [dep2], a second entry DEP-2 (the
/// same, keyed `DEP-2`) with [dep2] applied.
List<Map<String, Object?>> _depch({
  void Function(Map<String, Object?> spec)? dep1,
  void Function(Map<String, Object?> spec)? dep2,
  bool withDep2 = false,
}) {
  Map<String, Object?> entry(
    String id,
    void Function(Map<String, Object?>)? f,
  ) {
    final e =
        jsonDecode(jsonEncode(releaseBaseDependencyChanges.first))
            as Map<String, Object?>;
    e['id'] = id;
    f?.call(e['spec'] as Map<String, Object?>);
    return e;
  }

  return [
    entry('DEP-1', dep1),
    if (withDep2 || dep2 != null) entry('DEP-2', dep2),
  ];
}

/// The planning state the dependency update writes into DEP-1: its filed
/// todo's status, the entry's state and its planned availability.
void _planned(Map<String, Object?> spec) {
  ((spec['generated'] as List).first as Map)['status'] = 'in-progress';
  spec['state'] = 'in-work';
  spec['plannedAvailability'] = '2027-03-20';
}

Map<String, Object?> _prmDoc(List<Map<String, Object?>> deps) =>
    _doc('release.prm.tomspecs.yaml', [
      _e('embedded', 'PRM/dependencyChanges/content', {'value': deps}),
    ], releasePrmFile);

/// Every case's inputs, in order.
List<Map<String, Object?>> roundEndCaseInputs() {
  Map<String, Object?> compare(
    String name,
    List<Map<String, Object?>> from,
    List<Map<String, Object?>> to, {
    String view = 'release',
    bool model = true,
  }) => {
    'name': name,
    'kind': 'compare',
    'from': _doc('a.sbp.tomspecs.yaml', from),
    'to': _doc('a.sbp.tomspecs.yaml', to),
    'view': view,
    'model': model,
  };
  Map<String, Object?> round(
    String name, {
    List<Map<String, Object?>> prm = const [],
    List<Map<String, Object?>>? from,
    required List<Map<String, Object?>> to,
    String? step = '03_review',
    bool reportOnly = false,
  }) => {
    'name': name,
    'kind': 'roundEnd',
    'prm': _doc('release.prm.tomspecs.yaml', prm, releasePrmFile),
    'from': from ?? [_doc('a.sbp.tomspecs.yaml')],
    'to': to,
    'round': 'round-2',
    'step': step,
    'fromCommit': '1111111111111111111111111111111111111111',
    'toCommit': '2222222222222222222222222222222222222222',
    'reportOnly': reportOnly,
  };

  return [
    {
      'name': 'views',
      'kind': 'views',
      'texts': [
        'Plain text.',
        'The limit is {~~30~>15~~}{@alice $_at}{#CHI-ITEM-3} days.',
        'Export{++ and log++}{#CHI-ITEM-3} and {++sign++} it.',
        'A {--needless --}{#CHI-ITEM-3}word and a {==highlight==}{>>why?<<}.',
        'Text.\n\n> **❓ RQ-1 — scope:** Is it in?\n> **Answer:** yes\n\nMore.',
        '`{++code++}{#CHI-ITEM-3}` stays.',
      ],
    },
    {
      'name': 'embedded-keyed',
      'kind': 'embeddedDiff',
      'itemKey': 'id',
      'from': [
        {
          'id': 'A',
          'n': 1,
          'm': {'x': 'a', 'y': 'b'},
        },
        {'id': 'B', 'n': 2},
        {'id': 'C', 'n': 3},
      ],
      'to': [
        {'id': 'C', 'n': 3},
        {
          'id': 'A',
          'n': 1,
          'm': {'x': 'z', 'w': 'new'},
          'l': [1, 2],
        },
        {'id': 'D', 'n': 4},
      ],
    },
    {
      'name': 'embedded-keyless-entries',
      'kind': 'embeddedDiff',
      'itemKey': 'id',
      'from': [
        {'n': 1},
        {'id': 'A'},
        {'id': 'A', 'twice': true},
      ],
      'to': [
        {'n': 2},
        {'id': 'A'},
      ],
    },
    {
      'name': 'embedded-unkeyed',
      'kind': 'embeddedDiff',
      'from': {
        'a': [1, 2],
        'b': {'c': 'd'},
        'e': null,
      },
      'to': {
        'a': [1, 2, 3],
        'b': {'c': 'd'},
        'f': false,
      },
    },

    // --- the comparison ------------------------------------------------
    compare('no-change', [], []),
    compare('values', [], [
      _ff('$_fre-1/content', 'statement', 'Tenant export, signed'),
      _ff('$_fre-1/content', 'priority', ''),
      _ff('$_fre-1/content', 'owner', 'platform'),
      _e('content', 'SBP/SCOPE', {'value': 'The release covers it all.'}),
      _e('content', 'SBP/content', {'value': ''}),
      _e('headline', '$_fre-2', {'value': 'Delegation expiry'}),
      _e('codeSpec', '$_fre-1', {'value': 'CsTenant.export'}),
      _e('units', '$_fre-1', {'value': 'server'}),
    ]),
    compare('items', [], [
      _e('addItem', 'SBP/FPE-ITEM-LST', {'sectionId': 'FPE-ITEM-7'}),
      _ff('SBP/FPE-ITEM-LST-3/content', 'name', 'Audit export'),
      _e('removeItem', 'SBP/STAGE-STAG-LST-1'),
      _e('itemId', 'SBP/EXTINT-ITEM-LST-1', {'sectionId': 'EXTINT-ITEM-9'}),
      _e('moveItem', '$_fre-2', {'toIndex': 0}),
      _ff('$_fre-1/content', 'statement', 'Tenant export, moved'),
    ]),
    compare('items-removed-and-added-with-values', [], [
      _e('removeItem', '$_fre-2'),
      _e('addItem', 'SBP/requirements/ORRQ-REQU-LST'),
      _ff('SBP/requirements/ORRQ-REQU-LST-2/content', 'statement', 'Retain'),
      _e('addItem', '$_fre-1/FACRIT-CRIT-LST'),
      _ff('$_fre-1/FACRIT-CRIT-LST-1/content', 'given', 'a tenant'),
    ]),
    compare(
      'marks-and-annotations',
      [_mff('$_fre-2/content', 'statement', 'Delegation expiry at midnight')],
      [
        _mff('$_fre-2/content', 'statement', 'Delegation expiry at midnight'),
        _ff(
          '$_fre-1/content',
          'description',
          'A tenant administrator exports the tenant.{++ Signed.++}',
        ),
        _e('content', 'SBP/SCOPE', {
          'value':
              'The release covers the export.\n\n> ⬆️ **C-1** (bob, $_at): '
              'and the import?\n\nSessions expire after 30 minutes of '
              'inactivity.',
        }),
        _mff('$_fre-1/content', 'statement', 'Tenant export with audit'),
      ],
    ),
    compare(
      'marks-and-annotations-raw',
      [_mff('$_fre-2/content', 'statement', 'Delegation expiry at midnight')],
      [
        _mff('$_fre-2/content', 'statement', 'Delegation expiry at midnight'),
        _ff(
          '$_fre-1/content',
          'description',
          'A tenant administrator exports the tenant.{++ Signed.++}',
        ),
      ],
      view: 'raw',
    ),
    compare('embedded', [], [
      _e('markEmbedded', 'SBP/tasks/content', {
        'value': _tasks((t) {
          t[0]['description'] = 'Write the export to the audit log, signed.';
          (t[0]['details'] as Map)['owner'] = 'security';
          t.removeAt(1);
          t.add({
            'id': 'T-3',
            'title': 'Import',
            'description': 'Read an export back.',
            'status': 'open',
          });
        }),
      }),
    ]),
    compare('embedded-without-model', [], [
      _e('embedded', 'SBP/tasks/content', {
        'value': _tasks((t) => t[1]['status'] = 'done'),
      }),
    ], model: false),
    compare('items-without-model', [], [
      _e('removeItem', 'SBP/STAGE-STAG-LST-1'),
      _e('addItem', 'SBP/STAGE-STAG-LST'),
    ], model: false),

    // --- the round end -------------------------------------------------
    round(
      'round-with-marked-and-unmarked-changes',
      to: [
        _doc('a.sbp.tomspecs.yaml', [
          _mff('$_fre-1/content', 'statement', 'Tenant export with audit'),
          _ff('$_fre-2/content', 'statement', 'Delegation expiry by hand'),
          _ff(
            '$_fre-1/content',
            'description',
            'A tenant administrator exports the tenant.{++ Signed.++}',
          ),
          _e('markHeadline', '$_fre-1', {'value': 'Tenant export, audited'}),
          _e('markAddItem', 'SBP/FPE-ITEM-LST', {'sectionId': 'FPE-ITEM-3'}),
          _ff('SBP/FPE-ITEM-LST-3/content', 'name', 'Audit export'),
          _e('markRemoveItem', 'SBP/STAGE-STAG-LST-1', {
            'items': ['CHI-ITEM-1'],
          }),
          _e('addItem', 'SBP/requirements/ORRQ-REQU-LST'),
          _e('codeSpec', '$_fre-2', {'value': 'CsDelegation'}),
          _e('markItemId', 'SBP/EXTINT-ITEM-LST-1', {
            'sectionId': 'EXTINT-ITEM-9',
          }),
          _e('markMoveItem', 'SBP/FPE-ITEM-LST-2', {'toIndex': 0}),
        ]),
      ],
    ),
    round(
      'embedded-marked-and-by-hand',
      to: [
        _doc('a.sbp.tomspecs.yaml', [
          _e('markEmbedded', 'SBP/tasks/content', {
            'value': _tasks((t) {
              t[0]['description'] =
                  'Write the export to the audit log, signed.';
              t[1]['status'] = 'done';
            }),
          }),
        ]),
      ],
    ),
    round(
      'embedded-prose-by-hand',
      to: [
        _doc('a.sbp.tomspecs.yaml', [
          _e('embedded', 'SBP/tasks/content', {
            'value': _tasks(
              (t) => t[1]['description'] = 'Run the expiry job daily.',
            ),
          }),
          _e('changes', 'SBP/tasks', {
            'value': ['CHI-ITEM-1'],
          }),
        ]),
      ],
    ),
    round(
      'report-only',
      reportOnly: true,
      step: null,
      to: [
        _doc('a.sbp.tomspecs.yaml', [
          _mff('$_fre-1/content', 'statement', 'Tenant export with audit'),
        ]),
      ],
    ),
    round(
      'leftover-marks-of-an-earlier-round',
      from: [
        _doc('a.sbp.tomspecs.yaml', [
          _mff('$_fre-1/content', 'statement', 'Tenant export with audit'),
        ]),
      ],
      to: [
        _doc('a.sbp.tomspecs.yaml', [
          _mff('$_fre-1/content', 'statement', 'Tenant export with audit'),
          _mff(
            '$_fre-1/content',
            'description',
            'A tenant administrator exports the whole tenant.',
          ),
        ]),
      ],
    ),
    round(
      'fragments',
      from: [
        _doc('a.sbp.tomspecs.yaml', [_e('clear', 'SBP/requirements')]),
        _doc('a.sbp.requirements.tomspecs.yaml', [
          for (final p in [
            'SBP/content',
            'SBP/SCOPE',
            'SBP/tasks',
            'SBP/FPE-ITEM-LST',
            'SBP/STAGE-STAG-LST',
            'SBP/SHSEC-SHAR-LST',
            'SBP/EXTINT-ITEM-LST',
          ])
            _e('clear', p),
        ]),
      ],
      to: [
        _doc('a.sbp.tomspecs.yaml', [_e('clear', 'SBP/requirements')]),
        _doc('a.sbp.requirements.tomspecs.yaml', [
          for (final p in [
            'SBP/content',
            'SBP/SCOPE',
            'SBP/tasks',
            'SBP/FPE-ITEM-LST',
            'SBP/STAGE-STAG-LST',
            'SBP/SHSEC-SHAR-LST',
            'SBP/EXTINT-ITEM-LST',
          ])
            _e('clear', p),
          _mff('$_fre-2/content', 'statement', 'Delegation expiry at midnight'),
        ]),
      ],
    ),
    round('no-change', to: [_doc('a.sbp.tomspecs.yaml')]),
    round(
      'initial-development-records-without-attributing',
      prm: [_rel('kind', 'initial'), _rel('base', '')],
      to: [
        _doc('a.sbp.tomspecs.yaml', [
          _ff('$_fre-2/content', 'statement', 'Delegation expiry by hand'),
          _e('addItem', 'SBP/requirements/ORRQ-REQU-LST'),
        ]),
      ],
    ),
    round(
      'a-document-added-and-one-removed',
      from: [
        _doc('a.sbp.tomspecs.yaml'),
        _doc('a.prm.tomspecs.yaml', const [], releasePrmFile),
      ],
      to: [
        _doc('b.sbp.tomspecs.yaml', [
          _mff('$_fre-1/content', 'statement', 'Tenant export with audit'),
        ]),
      ],
    ),

    // --- the dependency update's planning writes ----------------------
    round(
      'planning-writes-only',
      from: [_doc('a.sbp.tomspecs.yaml'), _prmDoc(_depch())],
      to: [
        _doc('a.sbp.tomspecs.yaml'),
        _prmDoc(_depch(dep1: _planned)),
      ],
    ),
    round(
      'planning-write-beside-an-unmarked-change',
      from: [_doc('a.sbp.tomspecs.yaml'), _prmDoc(_depch())],
      to: [
        _doc('a.sbp.tomspecs.yaml', [
          _ff('$_fre-2/content', 'statement', 'Delegation expiry by hand'),
        ]),
        _prmDoc(_depch(dep1: _planned)),
      ],
    ),
    round(
      'planning-places-of-an-entry-whose-interface-changed',
      from: [_doc('a.sbp.tomspecs.yaml'), _prmDoc(_depch())],
      to: [
        _doc('a.sbp.tomspecs.yaml'),
        _prmDoc(
          _depch(
            dep1: (spec) {
              _planned(spec);
              spec['interface'] = 'SBP/EXTINT-ITEM-LST-2';
            },
          ),
        ),
      ],
    ),
    round(
      'planning-writes-beside-another-entrys-change',
      from: [_doc('a.sbp.tomspecs.yaml'), _prmDoc(_depch(withDep2: true))],
      to: [
        _doc('a.sbp.tomspecs.yaml'),
        _prmDoc(
          _depch(
            dep1: _planned,
            dep2: (spec) => spec['interface'] = 'SBP/EXTINT-ITEM-LST-2',
          ),
        ),
      ],
    ),

    // --- refusals ------------------------------------------------------
    round(
      'refused-prm-invalid',
      prm: [_e('clear', 'PRM')],
      to: [_doc('a.sbp.tomspecs.yaml')],
    ),
    round(
      'refused-not-in-work',
      prm: [_rel('status', 'planned')],
      to: [_doc('a.sbp.tomspecs.yaml')],
    ),
    round(
      'refused-from-documents-overlap',
      from: [_doc('a.sbp.tomspecs.yaml'), _doc('b.sbp.tomspecs.yaml')],
      to: [_doc('a.sbp.tomspecs.yaml')],
    ),
    round(
      'refused-to-documents-overlap',
      to: [_doc('a.sbp.tomspecs.yaml'), _doc('b.sbp.tomspecs.yaml')],
    ),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

/// The document [d] (`{name, file, edits}`) of a case, read and edited; a
/// `file` of null starts from an empty document. Shared with
/// `diff_case_runner.dart`.
SpecDocument loadCaseDocument(ChangeMarksContext ctx, Map d) {
  final file = d['file'] as String?;
  final doc = file == null ? SpecDocument() : ctx.load(file);
  SpecChangeWriter writer(Map e) => SpecChangeWriter(
    doc,
    SpecChangeContext(
      ((e['items'] as List?) ?? const ['CHI-ITEM-3']).cast<String>(),
      author: 'alice',
      at: _at,
    ),
    model: ctx.model,
    schemas: ctx.schemas,
  );
  for (final e in (d['edits'] as List).cast<Map>()) {
    final path = e['path'] as String;
    final value = e['value'];
    switch (e['op']) {
      case 'content':
        doc.setContent(path, value as String);
      case 'formField':
        doc.setFormField(path, e['field'] as String, value as String);
      case 'headline':
        doc.setHeadline(path, value as String);
      case 'codeSpec':
        doc.setCodeSpec(path, value as String);
      case 'units':
        doc.setUnits(path, value as String);
      case 'changes':
        doc.setChanges(path, (value as List).cast<String>());
      case 'embedded':
        doc.setEmbedded(path, value, model: ctx.model, schemas: ctx.schemas);
      case 'addItem':
        doc.addListItem(path, sectionId: e['sectionId'] as String?);
      case 'removeItem':
        doc.removeListItem(path);
      case 'moveItem':
        doc.moveListItem(ctx.model, path, e['toIndex'] as int);
      case 'itemId':
        doc.setItemSectionId(path, e['sectionId'] as String);
      case 'clear':
        doc.removeValuesUnder(path);
      case 'markContent':
        writer(e).setContent(path, value as String);
      case 'markFormField':
        writer(e).setFormField(path, e['field'] as String, value as String);
      case 'markHeadline':
        writer(e).setHeadline(path, value as String);
      case 'markAddItem':
        writer(e).addListItem(path, sectionId: e['sectionId'] as String?);
      case 'markRemoveItem':
        writer(e).removeListItem(path);
      case 'markMoveItem':
        writer(e).moveListItem(ctx.model, path, e['toIndex'] as int);
      case 'markItemId':
        writer(e).setItemSectionId(path, e['sectionId'] as String);
      case 'markEmbedded':
        writer(e).setEmbedded(path, value);
      default:
        throw ArgumentError('unknown edit ${e['op']}');
    }
  }
  return doc;
}

String _rootType(ChangeMarksContext ctx, SpecDocument doc) => ctx.model.roots
    .firstWhere((r) => doc.hasValuesUnder(r.sectionId ?? r.type))
    .type;

String _yaml(ChangeMarksContext ctx, SpecDocument doc) =>
    SpecDocumentYaml.encode(document: doc, tree: ctx.tree(_rootType(ctx, doc)));

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runRoundEndCase(
  Map<String, dynamic> c,
  ChangeMarksContext ctx,
) {
  switch (c['kind']) {
    case 'views':
      return {
        'rows': [
          for (final t in (c['texts'] as List).cast<String>())
            [
              t,
              specCompareViewText(t, SpecCompareView.release),
              specRoundOriginalText(t),
            ],
        ],
      };
    case 'embeddedDiff':
      return {
        'changes': [
          for (final e in diffEmbeddedValues(
            c['from'],
            c['to'],
            itemKey: c['itemKey'] as String?,
          ))
            e.toJson(),
        ],
      };
    case 'compare':
      final model = c['model'] == true;
      return {
        'comparison': compareSpecVersions(
          loadCaseDocument(ctx, c['from'] as Map),
          loadCaseDocument(ctx, c['to'] as Map),
          model: model ? ctx.model : null,
          view: SpecCompareView.values.byName(c['view'] as String),
          schemas: ctx.schemas,
        ).toJson(),
      };
    case 'roundEnd':
      Map<String, SpecDocument> docs(Object? list) => {
        for (final d in (list as List).cast<Map>())
          d['name'] as String: loadCaseDocument(ctx, d),
      };
      try {
        final result = roundEnd(
          ctx.model,
          prm: loadCaseDocument(ctx, c['prm'] as Map),
          from: docs(c['from']),
          to: docs(c['to']),
          round: c['round'] as String,
          step: c['step'] as String?,
          fromCommit: c['fromCommit'] as String,
          toCommit: c['toCommit'] as String,
          reportOnly: c['reportOnly'] == true,
          schemas: ctx.schemas,
        );
        return {
          'refused': null,
          'result': result.toJson(),
          'report': result.report,
          'documents': {
            for (final MapEntry(:key, :value) in result.cleaned.entries)
              key: _yaml(ctx, value),
          },
        };
      } on SpecRoundEndRefusal catch (e) {
        return {
          'refused': e.toJson(),
          'result': null,
          'report': null,
          'documents': null,
        };
      }
  }
  throw ArgumentError('unknown case kind ${c['kind']}');
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const roundEndLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

String _json(Object? v) => _esc(jsonEncode(v));

String _list(Object? v) =>
    v == null || (v as List).isEmpty ? '-' : _esc(v.join(','));

void _embedded(StringBuffer b, Object? list) {
  if (list == null) return;
  for (final e in (list as List).cast<Map>()) {
    b.writeln(
      'EMBEDDED\t${e['kind']}\t${_opt(e['key'])}\t${_opt(e['address'])}\t'
      '${_esc(e['pointer'] as String)}\t${_json(e['old'])}\t'
      '${_json(e['new'])}${e['planning'] == true ? '\tplanning' : ''}',
    );
  }
}

/// The log of every case: a header, then per case a `CASE` line and the
/// lines of its outcome; every line ends with a line feed. Fields are
/// separated by a tab; text is escaped (`\\`, `\n`, `\r`, `\t`); a missing
/// value is `-`; a list is joined with `,`; a JSON value is compact JSON,
/// keys in their order. No line holds a number other than a case index, a
/// count, a section's number or the numbers of the embedded values.
///
/// - `VIEW text release original` per row of a `views` case;
/// - `EMBEDDED kind key address pointer old new` per embedded change (of an
///   `embeddedDiff` case, and under the change it belongs to), `planning`
///   after it for a planning write;
/// - `CHANGE kind what path fromPath field section sectionId old new` per
///   change of a `compare` case, then `RENAMED from to` per renamed item;
/// - `REFUSED code concerns message` (or `REFUSED -`), `SET json` for a
///   refusal naming a set; then `RELEASE field value`, `ROUND round step
///   fromCommit toCommit`, `DOCUMENTS names`, `ROUNDCHANGE document kind what
///   path fromPath field section chain sectionId items unattributed old new`
///   per change (its `EMBEDDED` lines after it), `SECTION number document
///   path chain changes`, `START number text` and `NOW number text`,
///   `PLANNING document path address pointer kind old new` per planning
///   write, `REMOVED file path field` per value whose marks were removed,
///   `DOCUMENT name yaml` per cleaned document, `REPORT text`.
String roundEndLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln('# TomSpecs SOM round end — corpus/round_end_cases.json.')
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$roundEndLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['kind']}\t${c['name']}');
    switch (c['kind']) {
      case 'views':
        final rows = (e['rows'] as List).cast<List>();
        for (final r in rows) {
          b.writeln(
            'VIEW\t${_esc(r[0] as String)}\t${_esc(r[1] as String)}\t'
            '${_esc(r[2] as String)}',
          );
        }
        b.writeln('COUNT\t${rows.length}');
      case 'embeddedDiff':
        final list = e['changes'] as List;
        _embedded(b, list);
        b.writeln('COUNT\t${list.length}');
      case 'compare':
        final cmp = (e['comparison'] as Map).cast<String, Object?>();
        final changes = (cmp['changes'] as List).cast<Map>();
        for (final ch in changes) {
          b.writeln(
            'CHANGE\t${ch['kind']}\t${ch['what']}\t${_esc(ch['path'] as String)}'
            '\t${_opt(ch['fromPath'])}\t${_opt(ch['field'])}\t'
            '${_esc(ch['section'] as String)}\t${_opt(ch['sectionId'])}\t'
            '${_opt(ch['old'])}\t${_opt(ch['new'])}',
          );
          _embedded(b, ch['embedded']);
        }
        for (final MapEntry(:key, :value) in (cmp['renamed'] as Map).entries) {
          b.writeln('RENAMED\t$key\t$value');
        }
        b.writeln('COUNT\t${changes.length}');
      case 'roundEnd':
        final r = e['refused'] as Map?;
        if (r != null) {
          b.writeln(
            'REFUSED\t${r['code']}\t${_opt(r['concerns'])}\t'
            '${_opt(r['message'])}',
          );
          if (r['set'] != null) b.writeln('SET\t${jsonEncode(r['set'])}');
          continue;
        }
        b.writeln('REFUSED\t-');
        final res = (e['result'] as Map).cast<String, Object?>();
        for (final MapEntry(:key, :value) in (res['release'] as Map).entries) {
          b.writeln('RELEASE\t$key\t${_opt(value)}');
        }
        b
          ..writeln(
            'ROUND\t${res['round']}\t${_opt(res['step'])}\t'
            '${res['fromCommit']}\t${res['toCommit']}',
          )
          ..writeln('DOCUMENTS\t${_list(res['documents'])}');
        final changes = (res['changes'] as List).cast<Map>();
        for (final ch in changes) {
          b.writeln(
            'ROUNDCHANGE\t${ch['document']}\t${ch['kind']}\t${ch['what']}\t'
            '${_esc(ch['path'] as String)}\t${_opt(ch['fromPath'])}\t'
            '${_opt(ch['field'])}\t${_esc(ch['section'] as String)}\t'
            '${_esc(ch['chain'] as String)}\t${_opt(ch['sectionId'])}\t'
            '${_list(ch['changeItems'])}\t${ch['unattributed']}\t'
            '${_opt(ch['old'])}\t${_opt(ch['new'])}',
          );
          _embedded(b, ch['embedded']);
        }
        final sections = (res['sections'] as List).cast<Map>();
        for (final s in sections) {
          b.writeln(
            'SECTION\t${s['number']}\t${s['document']}\t'
            '${_esc(s['path'] as String)}\t${_esc(s['chain'] as String)}\t'
            '${_list(s['changes'])}',
          );
          if (s['start'] != null) {
            b.writeln('START\t${s['number']}\t${_esc(s['start'] as String)}');
          }
          if (s['now'] != null) {
            b.writeln('NOW\t${s['number']}\t${_esc(s['now'] as String)}');
          }
        }
        for (final w
            in ((res['planningWrites'] as List?) ?? const []).cast<Map>()) {
          b.writeln(
            'PLANNING\t${w['document']}\t${_esc(w['path'] as String)}\t'
            '${_opt(w['address'])}\t${_esc(w['pointer'] as String)}\t'
            '${w['kind']}\t${_json(w['old'])}\t${_json(w['new'])}',
          );
        }
        for (final MapEntry(:key, :value) in (res['removed'] as Map).entries) {
          for (final m in (value as List).cast<Map>()) {
            b.writeln(
              'REMOVED\t$key\t${_esc(m['path'] as String)}\t'
              '${_opt(m['field'])}',
            );
          }
        }
        final docs = (e['documents'] as Map).cast<String, Object?>();
        for (final MapEntry(:key, :value) in docs.entries) {
          b.writeln('DOCUMENT\t$key\t${_esc(value as String)}');
        }
        b
          ..writeln('REPORT\t${_esc(e['report'] as String)}')
          ..writeln('COUNT\t${changes.length}');
    }
  }
  return b.toString();
}

/// The file `round_end_cases.json`: the inputs of every case with the
/// outcome the reference replays them to, as `expect`.
Map<String, Object?> buildRoundEndCases(ChangeMarksContext ctx) => {
  'description': roundEndCasesDescription,
  'model': 'change_marks.meta.json',
  'schemas': changeSchemasDir,
  'cases': [
    for (final c in roundEndCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runRoundEndCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
