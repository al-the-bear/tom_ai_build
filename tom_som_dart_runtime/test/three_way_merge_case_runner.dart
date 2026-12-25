// The three-way merge tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `mergeThreeWay` and
// `splitIntoFragments` — `tom_som_conformance/corpus/three_way_merge_cases.json`
// over the change-marks tier's model (`change_marks.meta.json`) and document
// (`change_marks/change_marks.sbp.tomspecs.yaml`); golden log
// `tom_som_conformance/golden/three_way_merge/dart.log`. The Dart reference
// writes the case file and the log (`UPDATE_CORPUS=1` or
// `UPDATE_THREE_WAY_MERGE=1`); the TypeScript runtime replays the same file
// and writes `golden/three_way_merge/typescript.log`, which must equal it.
//
// A case: `name`, `kind` (`merge` or `split`), `base`, `ours`, `theirs`
// (documents as the round-end tier builds them: `{file, edits}`; with
// `split`, `ours` is a list of `{name, file, edits}` fragments, assembled
// first), `path` (or null), and `expect`: `result` (SpecThreeWayReport.toJson
// with `clean`), `yaml` (the merged document's YAML) — with `split`,
// `fragments` ({name: YAML}) instead.
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'change_mark_case_runner.dart';
import 'round_end_case_runner.dart' show loadCaseDocument;

/// The description of `three_way_merge_cases.json`.
const threeWayMergeCasesDescription =
    'The three-way merge of two versions of a specification against their '
    'common base (tom_specs_release_cycles.md §RCY-PAR-TAK): mergeThreeWay — '
    'items added, removed and moved (within a list and to another parent, '
    'by section id), values merged per section (paragraphs, form fields by '
    'name, typed values, headlines), embedded values as data by item key, '
    'heading change ids as sets, marks kept; conflicts written as X-<n> '
    'blocks — and splitIntoFragments. Over change_marks.meta.json and '
    'change_marks/change_marks.sbp.tomspecs.yaml; replayed by the Dart and '
    'TypeScript runtimes; their logs are golden/three_way_merge/<language>.log.';

const _sbp = changeMarksSbpFile;
const _fre1 = 'SBP/requirements/FRE-REQU-LST-1';
const _fre2 = 'SBP/requirements/FRE-REQU-LST-2';
const _scope = 'SBP/SCOPE';
const _tasks = 'SBP/tasks/content';

Map<String, Object?> _d([List<Map<String, Object?>> edits = const []]) => {
  'file': _sbp,
  'edits': edits,
};

Map<String, Object?> _ff(String path, String field, String value) => {
  'op': 'formField',
  'path': path,
  'field': field,
  'value': value,
};

Map<String, Object?> _content(String path, String value) => {
  'op': 'content',
  'path': path,
  'value': value,
};

const _scopeText =
    'The release covers the export.\n\n'
    'Sessions expire after 30 minutes of inactivity.';

List<Map<String, Object?>> _tasksValue(List<Map<String, Object?>> tasks) =>
    tasks;

const _t1 = {
  'id': 'T-1',
  'title': 'Export audit',
  'description': 'Write the export to the audit log.',
  'status': 'open',
  'due': '2027-03-01',
  'details': {'rationale': 'Auditors ask for it.', 'owner': 'platform'},
};
const _t2 = {
  'id': 'T-2',
  'title': 'Expiry job',
  'description': 'Run the expiry job every hour.',
  'status': 'open',
  'due': '2027-03-15',
};

Map<String, Object?> _embedded(List<Map<String, Object?>> tasks) => {
  'op': 'embedded',
  'path': _tasks,
  'value': _tasksValue(tasks),
};

Map<String, Object?> _with(Map<String, Object?> m, Map<String, Object?> more) =>
    {...m, ...more};

/// A third feature, so moves have room.
const _addFpe3 = [
  {'op': 'addItem', 'path': 'SBP/FPE-ITEM-LST', 'sectionId': 'FPE-ITEM-3'},
  {
    'op': 'formField',
    'path': 'SBP/FPE-ITEM-LST-3/content',
    'field': 'name',
    'value': 'Report export',
  },
];

/// Every case's inputs, in order.
List<Map<String, Object?>> threeWayMergeCaseInputs() {
  Map<String, Object?> c(
    String name, {
    List<Map<String, Object?>> base = const [],
    List<Map<String, Object?>> ours = const [],
    List<Map<String, Object?>> theirs = const [],
    String? path,
  }) => {
    'name': name,
    'kind': 'merge',
    'base': _d(base),
    'ours': _d([...base, ...ours]),
    'theirs': _d([...base, ...theirs]),
    'path': path,
  };
  final moveCrit = [
    {'op': 'removeItem', 'path': '$_fre2/FACRIT-CRIT-LST-1'},
    {
      'op': 'addItem',
      'path': '$_fre1/FACRIT-CRIT-LST',
      'sectionId': 'FACRIT-CRIT-1',
    },
    for (final (f, v) in [
      ('given', 'a delegation valid until 2027-03-01 in a tenant in UTC+2'),
      ('when', 'the clock reaches 2027-03-01T00:00+02:00'),
      ('then', 'the delegate loses access'),
      ('origin', '1.1.0:CHI-ITEM-2'),
    ])
      _ff('$_fre1/FACRIT-CRIT-LST-1/content', f, v),
    {
      'op': 'changes',
      'path': '$_fre1/FACRIT-CRIT-LST-1',
      'value': ['CHI-ITEM-2'],
    },
  ];
  return [
    c(
      'clean: a paragraph on our side, a form field on theirs',
      ours: [
        _content(
          _scope,
          'The release covers the export of tenants.\n\n'
          'Sessions expire after 30 minutes of inactivity.',
        ),
      ],
      theirs: [_ff('$_fre1/content', 'description', 'An admin exports it.')],
    ),
    c(
      'the same change on both sides is taken once',
      ours: [_ff('$_fre1/content', 'statement', 'Tenant export v2')],
      theirs: [_ff('$_fre1/content', 'statement', 'Tenant export v2')],
    ),
    c(
      'a paragraph changed differently: the base paragraph and a block',
      ours: [
        _content(
          _scope,
          'The release covers the export.\n\nSessions expire after 15 minutes.',
        ),
      ],
      theirs: [
        _content(
          _scope,
          'The release covers the export.\n\nSessions expire after 60 minutes.',
        ),
      ],
    ),
    c(
      'paragraph counts differ: the whole value is one unit',
      ours: [_content(_scope, '$_scopeText\n\nA third paragraph.')],
      theirs: [
        _content(
          _scope,
          'The release covers everything.\n\n'
          'Sessions expire after 30 minutes of inactivity.',
        ),
      ],
    ),
    c(
      'a form field changed differently: a block at the form',
      ours: [_ff('$_fre1/content', 'description', 'Ours.')],
      theirs: [_ff('$_fre1/content', 'description', 'Theirs.')],
    ),
    c(
      'a typed field changed differently: Value changed',
      ours: [_ff('$_fre1/content', 'effort', '5')],
      theirs: [_ff('$_fre1/content', 'effort', '13')],
    ),
    c(
      'a headline changed differently: Headline changed',
      ours: [
        {'op': 'headline', 'path': _fre1, 'value': 'Tenant export (ours)'},
      ],
      theirs: [
        {'op': 'headline', 'path': _fre1, 'value': 'Tenant export (theirs)'},
      ],
    ),
    c(
      'an item added on their side is taken after its predecessor',
      theirs: _addFpe3,
    ),
    c(
      'an item added alike on both sides is taken once',
      ours: _addFpe3,
      theirs: _addFpe3,
    ),
    c(
      'an item added on both sides under one id with different content: two '
      'items — theirs taken beside ours under a new id, no conflict',
      ours: _addFpe3,
      theirs: [
        _addFpe3.first,
        _ff('SBP/FPE-ITEM-LST-3/content', 'name', 'Audit export'),
      ],
    ),
    c(
      'removed on their side, unchanged on ours: removed',
      theirs: [
        {'op': 'removeItem', 'path': 'SBP/STAGE-STAG-LST-1'},
      ],
    ),
    c(
      'removed on our side, unchanged on theirs: removed',
      ours: [
        {'op': 'removeItem', 'path': 'SBP/STAGE-STAG-LST-1'},
      ],
    ),
    c(
      'removed on their side, changed on ours: kept with Item removed',
      ours: [_ff('SBP/STAGE-STAG-LST-1/content', 'name', 'Stage one')],
      theirs: [
        {'op': 'removeItem', 'path': 'SBP/STAGE-STAG-LST-1'},
      ],
    ),
    c(
      'removed on our side, changed on theirs: their item back with Item '
      'removed',
      ours: [
        {'op': 'removeItem', 'path': 'SBP/STAGE-STAG-LST-1'},
      ],
      theirs: [_ff('SBP/STAGE-STAG-LST-1/content', 'name', 'Stage one')],
    ),
    c(
      'moved on their side within its list: moved',
      base: _addFpe3,
      theirs: [
        {'op': 'moveItem', 'path': 'SBP/FPE-ITEM-LST-3', 'toIndex': 0},
      ],
    ),
    c(
      'moved differently on both sides: where ours put it, with Item moved',
      base: _addFpe3,
      ours: [
        {'op': 'moveItem', 'path': 'SBP/FPE-ITEM-LST-1', 'toIndex': 2},
      ],
      theirs: [
        {'op': 'moveItem', 'path': 'SBP/FPE-ITEM-LST-1', 'toIndex': 1},
      ],
    ),
    c(
      'moved to another parent on their side and changed on ours: both '
      'applied',
      ours: [_ff('$_fre2/FACRIT-CRIT-LST-1/content', 'then', 'access ends')],
      theirs: moveCrit,
    ),
    c(
      'embedded entries merged by item key: changed, added, removed',
      ours: [
        _embedded([
          _t1,
          _with(_t2, {'due': '2027-04-01'}),
        ]),
      ],
      theirs: [
        _embedded([
          _with(_t1, {'status': 'done'}),
          _t2,
          {
            'id': 'T-3',
            'title': 'Archive job',
            'description': 'Archive weekly.',
            'status': 'open',
            'due': '2027-05-01',
          },
        ]),
      ],
    ),
    c(
      'embedded: an entry removed on one side and unchanged on the other',
      ours: [
        _embedded([_t1]),
      ],
    ),
    c(
      'embedded: a field changed differently, one block offering the three '
      'values',
      ours: [
        _embedded([
          _with(_t1, {'title': 'Export audit (ours)'}),
          _t2,
        ]),
      ],
      theirs: [
        _embedded([
          _with(_t1, {'title': 'Export audit (theirs)'}),
          _t2,
        ]),
      ],
    ),
    c(
      'heading change ids merged as sets; marks taken as written',
      ours: [
        {
          'op': 'changes',
          'path': _fre1,
          'value': ['CHI-ITEM-1', 'CHI-ITEM-3'],
        },
      ],
      theirs: [
        {'op': 'changes', 'path': _fre1, 'value': <String>[]},
        _content(
          _scope,
          'The release covers {++the tenant++}{@alice} export.\n\n'
          'Sessions expire after 30 minutes of inactivity.',
        ),
      ],
    ),
    c(
      'a value one side lacks (another model version) is removed, never a '
      'conflict',
      ours: [_ff('$_fre1/content', 'statement', 'Tenant export v2')],
      theirs: [_ff('$_fre1/content', 'priority', '')],
    ),
    c(
      '--path: only their changes at or below it are taken',
      theirs: [
        _ff('$_fre1/content', 'description', 'Theirs.'),
        _content(_scope, 'Theirs.\n\nSessions expire.'),
      ],
      path: 'SBP/requirements',
    ),
    {
      'name': 'fragments: assembled first, written back to their fragments',
      'kind': 'split',
      'base': _d(),
      'ours': [
        {
          'name': 'a.sbp.tomspecs.yaml',
          'file': _sbp,
          'edits': [
            {'op': 'clear', 'path': 'SBP/requirements'},
          ],
        },
        {
          'name': 'b.sbp.tomspecs.yaml',
          'file': _sbp,
          'edits': [
            for (final p in [
              'SBP/content',
              _scope,
              'SBP/FPE-ITEM-LST',
              'SBP/STAGE-STAG-LST',
              'SBP/SHSEC-SHAR-LST',
              'SBP/EXTINT-ITEM-LST',
              'SBP/tasks',
            ])
              {'op': 'clear', 'path': p},
            _ff('$_fre1/content', 'statement', 'Tenant export (ours)'),
          ],
        },
      ],
      'theirs': _d([
        _ff('$_fre2/content', 'statement', 'Delegation expiry (theirs)'),
        ..._addFpe3,
      ]),
      'path': null,
    },
    c(
      'their item added under an item, its id that of another item of ours '
      'in another list: taken, never dropped or written under an unplaced '
      'path',
      ours: [
        {
          'op': 'addItem',
          'path': '$_fre2/FACRIT-CRIT-LST',
          'sectionId': 'FACRIT-CRIT-5',
        },
        _ff('$_fre2/FACRIT-CRIT-LST-2/content', 'given', 'a delegation'),
      ],
      theirs: [
        {
          'op': 'addItem',
          'path': '$_fre1/FACRIT-CRIT-LST',
          'sectionId': 'FACRIT-CRIT-5',
        },
        _ff('$_fre1/FACRIT-CRIT-LST-1/content', 'given', 'a tenant export'),
      ],
    ),
  ];
}

String _yaml(ChangeMarksContext ctx, SpecDocument doc) =>
    SpecDocumentYaml.encode(
      document: doc,
      tree: ctx.tree('D00SolutionBlueprint'),
    );

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runThreeWayMergeCase(
  Map<String, dynamic> c,
  ChangeMarksContext ctx,
) {
  final base = loadCaseDocument(ctx, c['base'] as Map);
  final theirs = loadCaseDocument(ctx, c['theirs'] as Map);
  final options = SpecThreeWayOptions(
    model: ctx.model,
    path: c['path'] as String?,
  );
  Map<String, Object?> result(SpecThreeWayResult r) => {
    'clean': r.clean,
    ...r.report.toJson(),
  };
  if (c['kind'] == 'split') {
    final fragments = {
      for (final f in (c['ours'] as List).cast<Map>())
        f['name'] as String: loadCaseDocument(ctx, f),
    };
    final ours = SpecDocument.assemble(fragments).document!;
    final r = mergeThreeWay(base, ours, theirs, options);
    final back = splitIntoFragments(ctx.model, r.merged, fragments);
    return {
      'result': result(r),
      'fragments': {
        for (final MapEntry(:key, :value) in back.entries)
          key: _yaml(ctx, value),
      },
    };
  }
  final ours = loadCaseDocument(ctx, c['ours'] as Map);
  final r = mergeThreeWay(base, ours, theirs, options);
  return {'result': result(r), 'yaml': _yaml(ctx, r.merged)};
}

/// The log format version.
const threeWayMergeLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

/// The golden log of [cases].
String threeWayMergeLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM three-way merge — corpus/three_way_merge_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$threeWayMergeLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b
      ..writeln('CASE\t$i\t${c['name']}')
      ..writeln('RESULT\t${_esc(jsonEncode(e['result']))}');
    if (e['fragments'] case final Map f) {
      for (final MapEntry(:key, :value) in f.entries) {
        b.writeln('FRAGMENT\t$key\t${_esc('$value')}');
      }
    } else {
      b.writeln('YAML\t${_esc(e['yaml'] as String)}');
    }
  }
  return b.toString();
}

/// The file `three_way_merge_cases.json`.
Map<String, Object?> buildThreeWayMergeCases(ChangeMarksContext ctx) => {
  'description': threeWayMergeCasesDescription,
  'model': 'change_marks.meta.json',
  'schemas': changeSchemasDir,
  'cases': [
    for (final c in threeWayMergeCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runThreeWayMergeCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
