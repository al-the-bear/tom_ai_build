// The semantic-diff tier of the conformance corpus (RC-T1,
// `tom_specs_release_cycles.md`): `specDiff` — two document sets compared
// document by document, every change `added`, `removed`, `moved` or
// `changed` with its old and new value, its text diff and its section's
// heading change ids, embedded values by entry, the marks modes, a subtree —
// and `specDiffMarkdown`, the report; `tom_som_conformance/corpus/
// diff_cases.json`, replayed by the Dart and TypeScript runtimes; golden log
// `tom_som_conformance/golden/diff/dart.log`.
//
// The documents are the change-marks tier's (`change_marks.meta.json`,
// `change_marks/change_marks.sbp.tomspecs.yaml`, `change_schemas/`), built
// as the round-end tier builds them (`loadCaseDocument`: `{name, file,
// edits}`, `file` null for an empty start). The Dart reference writes the
// case file and the log (`UPDATE_CORPUS=1` or `UPDATE_DIFF=1`) and, on every
// run, replays the committed cases.
//
// A case: `name`, `from` and `to` (lists of documents), `marks` (`accept`,
// `reject`, `keep`), `path` (or null), and `expect`: `refused`
// (SpecDiffRefusal.toJson) or null; `result` (SpecDiff.toJson) or null;
// `markdown` (specDiffMarkdown) or null. The sides are named `from` / `to`.
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'change_mark_case_runner.dart';
import 'round_end_case_runner.dart' show loadCaseDocument;

/// The description of `diff_cases.json`.
const diffCasesDescription =
    'The semantic diff of two specification versions (RC-T1, '
    'tom_specs_release_cycles.md): specDiff — two document sets compared '
    'document by document and section by section, every change added, '
    'removed, moved or changed with its old and new value, the word diff of '
    'a changed text and its section\'s heading change ids, embedded values '
    'by entry, the marks modes accept / reject / keep, a subtree — and '
    'specDiffMarkdown, the report. Model: change_marks.meta.json; schemas: '
    'change_schemas/; document files are relative to this folder (a file of '
    'null starts from an empty document). Replayed by the Dart and '
    'TypeScript runtimes; their logs are golden/diff/<language>.log.';

const _sbp = changeMarksSbpFile;
const _fre = 'SBP/requirements/FRE-REQU-LST';

Map<String, Object?> _doc(
  String name, [
  List<Map<String, Object?>> edits = const [],
  String? file = _sbp,
]) => {'name': name, 'file': file, 'edits': edits};

Map<String, Object?> _e(String op, String path, [Map<String, Object?>? more]) =>
    {'op': op, 'path': path, ...?more};

Map<String, Object?> _ff(String path, String field, String value) =>
    _e('formField', path, {'field': field, 'value': value});

const _a = 'a.sbp.tomspecs.yaml';

/// The task register as the corpus holds it, with [edit] applied.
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

/// Every case's inputs, in order.
List<Map<String, Object?>> diffCaseInputs() {
  Map<String, Object?> c(
    String name,
    List<Map<String, Object?>> from,
    List<Map<String, Object?>> to, {
    String marks = 'accept',
    String? path,
  }) => {'name': name, 'from': from, 'to': to, 'marks': marks, 'path': path};
  final marked = [
    _e('markFormField', '$_fre-1/content', {
      'field': 'statement',
      'value': 'Tenant export, signed',
    }),
    _ff(
      '$_fre-2/content',
      'description',
      'A delegation ends at the end of its validity window.{++ Soon.++}',
    ),
  ];
  // FRE-REQU-2's criterion, renamed so that its id is stored.
  final stored = [
    _e('itemId', '$_fre-2/FACRIT-CRIT-LST-1', {
      'sectionId': 'FACRIT-CRIT-AUDIT',
    }),
  ];
  return [
    c('equal', [_doc(_a)], [_doc(_a)]),
    c(
      'values',
      [_doc(_a)],
      [
        _doc(_a, [
          _e('content', 'SBP/content', {
            'value': 'The Tom UAM Solution Blueprint, cut further.',
          }),
          _ff('$_fre-1/content', 'statement', 'Tenant export v2'),
          _ff('$_fre-1/content', 'description', ''),
          _ff('$_fre-1/content', 'owner', 'platform'),
          _e('headline', '$_fre-2', {'value': 'Delegation expiry'}),
          _e('codeSpec', '$_fre-1', {'value': 'CsTenant'}),
          _e('units', '$_fre-1', {'value': 'server'}),
        ]),
      ],
    ),
    c(
      'items',
      [_doc(_a)],
      [
        _doc(_a, [
          _e('addItem', 'SBP/FPE-ITEM-LST', {'sectionId': 'FPE-ITEM-9'}),
          _ff('SBP/FPE-ITEM-LST-3/content', 'name', 'Audit export'),
          _e('removeItem', 'SBP/STAGE-STAG-LST-1'),
          _e('itemId', 'SBP/EXTINT-ITEM-LST-1', {'sectionId': 'EXTINT-ITEM-5'}),
        ]),
      ],
    ),
    c(
      'moved-and-changed',
      [_doc(_a)],
      [
        _doc(_a, [
          _e('moveItem', '$_fre-2', {'toIndex': 0}),
          _ff('$_fre-1/content', 'statement', 'Delegation expiry at midnight'),
        ]),
      ],
    ),
    c(
      'moved-to-another-list',
      [_doc(_a, stored)],
      [
        _doc(_a, [
          ...stored,
          _e('addItem', '$_fre-1/FACRIT-CRIT-LST', {
            'sectionId': 'FACRIT-CRIT-AUDIT',
          }),
          _ff(
            '$_fre-1/FACRIT-CRIT-LST-1/content',
            'given',
            'a delegation valid until 2027-03-01 in a tenant in UTC+2',
          ),
          _ff(
            '$_fre-1/FACRIT-CRIT-LST-1/content',
            'when',
            'the clock reaches 2027-03-01T00:00+02:00',
          ),
          _ff(
            '$_fre-1/FACRIT-CRIT-LST-1/content',
            'then',
            'the delegate loses access at once',
          ),
          _ff(
            '$_fre-1/FACRIT-CRIT-LST-1/content',
            'origin',
            '1.1.0:CHI-ITEM-2',
          ),
          _e('removeItem', '$_fre-2/FACRIT-CRIT-LST-1'),
        ]),
      ],
    ),
    c(
      'embedded-by-key',
      [_doc(_a)],
      [
        _doc(_a, [
          _e('embedded', 'SBP/tasks/content', {
            'value': _tasks((t) {
              t[1]['status'] = 'done';
              t.add({
                'id': 'T-3',
                'title': 'Audit report',
                'description': 'Report the audits monthly.',
                'status': 'open',
                'due': '2027-04-01',
              });
            }),
          }),
        ]),
      ],
    ),
    c('marks-accept', [_doc(_a)], [_doc(_a, marked)]),
    c('marks-reject', [_doc(_a)], [_doc(_a, marked)], marks: 'reject'),
    c('marks-keep', [_doc(_a)], [_doc(_a, marked)], marks: 'keep'),
    c(
      'path',
      [_doc(_a)],
      [
        _doc(_a, [
          _ff('$_fre-1/content', 'statement', 'Tenant export v2'),
          _ff('$_fre-2/content', 'statement', 'Delegation expiry v2'),
        ]),
      ],
      path: '$_fre-2',
    ),
    c('from-empty', [], [_doc(_a)]),
    c(
      'fragments',
      [_doc(_a)],
      [
        _doc(_a, [_e('clear', 'SBP/STAGE-STAG-LST')]),
        _doc('a.sbp.stages.tomspecs.yaml', [
          _e('addItem', 'SBP/STAGE-STAG-LST', {'sectionId': 'STAGE-STAG-1'}),
          _ff('SBP/STAGE-STAG-LST-1/content', 'name', 'Stage 1'),
          _e('addItem', 'SBP/STAGE-STAG-LST', {'sectionId': 'STAGE-STAG-2'}),
          _ff('SBP/STAGE-STAG-LST-2/content', 'name', 'Stage 2, piloted'),
        ], null),
      ],
    ),
    c('refused-from', [_doc(_a), _doc('b.sbp.tomspecs.yaml')], [_doc(_a)]),
    c('refused-to', [_doc(_a)], [_doc(_a), _doc('b.sbp.tomspecs.yaml')]),
  ];
}

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runDiffCase(
  Map<String, dynamic> c,
  ChangeMarksContext ctx,
) {
  Map<String, SpecDocument> docs(Object? list) => {
    for (final d in (list as List).cast<Map>())
      d['name'] as String: loadCaseDocument(ctx, d),
  };
  try {
    final diff = specDiff(
      ctx.model,
      from: docs(c['from']),
      to: docs(c['to']),
      marks: SpecDiffMarks.values.byName(c['marks'] as String),
      path: c['path'] as String?,
      schemas: ctx.schemas,
    );
    return {
      'refused': null,
      'result': diff.toJson(),
      'markdown': specDiffMarkdown(diff),
    };
  } on SpecDiffRefusal catch (e) {
    return {'refused': e.toJson(), 'result': null, 'markdown': null};
  }
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const diffLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

/// The golden log of [cases]: per case its header, then the refusal or the
/// changes one by one, the counts and the report.
String diffLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln('# TomSpecs SOM semantic diff — corpus/diff_cases.json.')
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$diffLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['name']}');
    if (e['refused'] case final Map r) {
      b.writeln('REFUSED\t${r['code']}\t${_esc('${r['message']}')}');
      continue;
    }
    final result = e['result'] as Map;
    for (final d in (result['documents'] as List).cast<Map>()) {
      b.writeln('DOCUMENT\t${d['document']}\t${d['root']}');
      for (final ch in (d['changes'] as List).cast<Map>()) {
        b.writeln('CHANGE\t${_esc(jsonEncode(ch))}');
      }
    }
    b
      ..writeln('COUNTS\t${jsonEncode(result['counts'])}')
      ..writeln('MARKDOWN\t${_esc(e['markdown'] as String)}');
  }
  return b.toString();
}

/// The file `diff_cases.json`: the inputs of every case with the outcome
/// the reference replays them to, as `expect`.
Map<String, Object?> buildDiffCases(ChangeMarksContext ctx) => {
  'description': diffCasesDescription,
  'model': 'change_marks.meta.json',
  'schemas': changeSchemasDir,
  'cases': [
    for (final c in diffCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runDiffCase(jsonDecode(jsonEncode(c)) as Map<String, dynamic>, ctx),
          ),
        ),
      },
  ],
};
