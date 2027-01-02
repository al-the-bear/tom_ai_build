// The clarification-merge tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-DEF-MRG): `clarificationWorklist`,
// `testMappingsOfBacklinks` and `checkClarifications` —
// `tom_som_conformance/corpus/clarification_cases.json` over the history-reset
// tier's model and documents (`major_baseline.meta.json`,
// `major_baseline/major_baseline.sbp.tomspecs.yaml`,
// `major_baseline/major_baseline.prm.tomspecs.yaml`); golden log
// `tom_som_conformance/golden/clarification/dart.log`. The Dart reference
// writes the case file and the log (`UPDATE_CORPUS=1` or
// `UPDATE_CLARIFICATION=1`); the TypeScript runtime replays the same file and
// writes `golden/clarification/typescript.log`, which must equal it.
//
// A case: `name`; `kind` (`worklist` or `check`); `tests`, the test mapping
// (`{test, sections}` each), or `backlinks`, a back-link index read by
// `testMappingsOfBacklinks` instead; for a worklist `changeItem` and `edits`
// to the documents before it is written; for a check `worklistTests` (or
// `worklistBacklinks`, a back-link index), the mapping the worklist was
// written with (from the documents as they are),
// `decisions`, what the author wrote into it (`{sectionId, decision,
// reason}`), and `edits`, the merge made in the documents (ops formField,
// addItem, removeItem, clear). `expect`: `tests` (the mapping a back-link
// index gave) and `worklist` (SpecClarificationWorklist.toJson) or `check`
// (SpecClarificationCheck.toJson).
library;

import 'dart:convert';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'major_baseline_case_runner.dart';

/// The description of `clarification_cases.json`.
const clarificationCasesDescription =
    'The clarification merge at a major (tom_specs_release_cycles.md '
    '§RCY-DEF-MRG): clarificationWorklist lists, per item that holds '
    'clarifications (a criterion or example with an origin), its main text, '
    'each clarification with the tests mapped to it, and the clarifications '
    'that overlap (same item, same when); testMappingsOfBacklinks reads a '
    'back-link index as the test mapping; checkClarifications checks the '
    'documents after the merge against the worklist as the author edited it: '
    'each clarification folded, combined, kept (with a reason) or notFolded, '
    'findings clarificationNotFolded and clarificationTestUnmapped. Model and '
    'documents: the history reset\'s (major_baseline.meta.json, '
    'major_baseline/); document files are relative to this folder. Replayed '
    'by the Dart and TypeScript runtimes; their logs are '
    'golden/clarification/<language>.log.';

const _sbp = 'major_baseline.sbp.tomspecs.yaml';

const _rule = '$sbpRules-1';
const _crit = '$_rule/examplesAndCriteria/FACRIT-CRIT-LST';
const _exam = '$_rule/examplesAndCriteria/FAEXM-EXAM-LST';

// ---------------------------------------------------------------------------
// The case inputs
// ---------------------------------------------------------------------------

Map<String, Object?> _t(String test, List<String> sections) => {
  'test': test,
  'sections': sections,
};

/// The test mapping of the Blueprint as it is.
final List<Map<String, Object?>> _tests = [
  _t('test/limit_test.dart', ['FACRIT-CRIT-2']),
  _t('test/limit_warning_test.dart', ['FACRIT-CRIT-3']),
  _t('test/limit_cents_test.dart', ['$_exam-1']),
];

/// The main text rewritten around the clarifications.
final Map<String, Object?> _rewrite = {
  'op': 'formField',
  'document': _sbp,
  'path': '$_rule/content',
  'field': 'statement',
  'value':
      'An order above the limit is refused; an order of exactly the limit '
      'is accepted without a warning; the limit is compared to the cent.',
};

/// FACRIT-CRIT-3 combined into FACRIT-CRIT-2: its entry removed.
final Map<String, Object?> _combine = {
  'op': 'removeItem',
  'document': _sbp,
  'path': '$_crit-3',
};

final Map<String, Object?> _keepExample = {
  'sectionId': 'FAEXM-EXAM-1',
  'decision': 'kept',
  'reason': 'the example is the boundary the main text names',
};

/// The back-link index of the merged code: FACRIT-CRIT-2 cited by two
/// declarations, the example by one, and a declaration citing nothing.
final Map<String, Object?> _backlinks = {
  'declarations': [
    {
      'package': 'shop_shared',
      'file': 'lib/limit.dart',
      'name': 'OrderLimit',
      'docSpec': [
        {'token': 'FACRIT-CRIT-2', 'description': 'the limit'},
      ],
      'tokens': ['FACRIT-CRIT-2', 'BRULE-RULE-LIMIT'],
    },
    {
      'package': 'shop_shared',
      'file': 'lib/limit.dart',
      'name': 'OrderLimitWarning',
      'tokens': ['FACRIT-CRIT-3'],
    },
    {
      'package': 'shop_shared',
      'file': 'lib/limit.dart',
      'name': 'OrderLimitCents',
      'docSpec': [
        {'token': 'FAEXM-EXAM-1'},
      ],
    },
    {'package': 'x', 'file': 'y', 'name': 'Z', 'tokens': <String>[]},
  ],
};

/// The back-link index after the merge: FACRIT-CRIT-3 combined into
/// FACRIT-CRIT-2, the warning's declaration still citing the gone one.
final Map<String, Object?> _mergedBacklinks = {
  'declarations': [
    for (final d in (_backlinks['declarations'] as List).cast<Map>())
      if (d['name'] != 'Z') d,
  ],
};

/// Every case's inputs, in order.
List<Map<String, Object?>> clarificationCaseInputs() {
  Map<String, Object?> worklist(
    String name, {
    List<Map<String, Object?>>? tests,
    Map<String, Object?>? backlinks,
    String? changeItem,
    List<Map<String, Object?>> edits = const [],
  }) => {
    'name': name,
    'kind': 'worklist',
    if (backlinks != null) 'backlinks': backlinks else 'tests': tests ?? [],
    'changeItem': changeItem,
    'edits': edits,
  };
  Map<String, Object?> check(
    String name, {
    List<Map<String, Object?>>? tests,
    Map<String, Object?>? backlinks,
    Map<String, Object?>? worklistBacklinks,
    List<Map<String, Object?>> decisions = const [],
    List<Map<String, Object?>> edits = const [],
  }) => {
    'name': name,
    'kind': 'check',
    if (backlinks != null) 'backlinks': backlinks else 'tests': tests ?? [],
    if (worklistBacklinks != null)
      'worklistBacklinks': worklistBacklinks
    else
      'worklistTests': _tests,
    'decisions': decisions,
    'edits': edits,
  };
  return [
    worklist(
      'worklist: the items, the clarifications with their tests, the overlaps',
      tests: _tests,
      changeItem: 'CHI-ITEM-4',
    ),
    worklist('worklist: no test mapping, no change item'),
    worklist(
      'worklist: the back-link index as the test mapping',
      backlinks: _backlinks,
    ),
    worklist(
      'worklist: a second item, a test mapped by a path below the clarification',
      tests: [
        ..._tests,
        _t('test/currency_test.dart', [
          '$sbpRules-2/examplesAndCriteria/FAEXM-EXAM-LST-1/content',
        ]),
      ],
      edits: [
        {
          'op': 'addItem',
          'document': _sbp,
          'path': '$sbpRules-2/examplesAndCriteria/FAEXM-EXAM-LST',
          'sectionId': 'FAEXM-EXAM-USD',
        },
        {
          'op': 'formField',
          'document': _sbp,
          'path': '$sbpRules-2/examplesAndCriteria/FAEXM-EXAM-LST-1/content',
          'field': 'expectedOutcome',
          'value': 'refused',
        },
        {
          'op': 'formField',
          'document': _sbp,
          'path': '$sbpRules-2/examplesAndCriteria/FAEXM-EXAM-LST-1/content',
          'field': 'origin',
          'value': '1.2.0:CHI-ITEM-3',
        },
      ],
    ),
    worklist(
      'worklist: a document without clarifications',
      tests: _tests,
      edits: [
        {'op': 'clear', 'document': _sbp, 'path': sbpRules},
      ],
    ),
    check(
      'check: nothing merged, every clarification not folded',
      tests: _tests,
    ),
    check(
      'check: the merge, main text rewritten, two combined, one kept',
      tests: [
        _tests[0],
        _t('test/limit_warning_test.dart', ['FACRIT-CRIT-2']),
        _tests[2],
      ],
      decisions: [_keepExample],
      edits: [_rewrite, _combine],
    ),
    check(
      'check: a test left unmapped, an origin lost, kept without a reason',
      tests: [
        _tests[0],
        _t('test/limit_warning_test.dart', ['FACRIT-CRIT-9']),
      ],
      decisions: [
        {'sectionId': 'FAEXM-EXAM-1', 'decision': 'kept', 'reason': ''},
      ],
      edits: [
        {..._rewrite, 'value': 'Rewritten.'},
        {
          'op': 'formField',
          'document': _sbp,
          'path': '$_crit-2/content',
          'field': 'origin',
          'value': '',
        },
      ],
    ),
    check(
      'check: both overlapping clarifications gone, none kept',
      tests: [
        _t('test/limit_test.dart', ['BRULE-RULE-LIMIT']),
        _t('test/limit_warning_test.dart', ['BRULE-RULE-LIMIT']),
        _tests[2],
      ],
      edits: [
        _rewrite,
        _combine,
        {'op': 'removeItem', 'document': _sbp, 'path': '$_crit-2'},
      ],
    ),
    check(
      'check: the back-link indexes before and after, one citation left stale',
      worklistBacklinks: _backlinks,
      backlinks: _mergedBacklinks,
      decisions: [_keepExample],
      edits: [_rewrite, _combine],
    ),
  ];
}

// ---------------------------------------------------------------------------
// Replaying a case
// ---------------------------------------------------------------------------

List<SpecImpactTestMapping> _mappings(Object? list) => [
  for (final t in (list as List? ?? const []).cast<Map>())
    SpecImpactTestMapping(
      t['test'] as String,
      (t['sections'] as List).cast<String>(),
    ),
];

Map<String, SpecDocument> _documents(
  MajorBaselineCaseContext ctx,
  List<Map> edits,
) {
  final docs = {
    _sbp: ctx.load(majorBaselineSbpFile, 'D00SolutionBlueprint'),
    'major_baseline.prm.tomspecs.yaml': ctx.load(
      majorBaselinePrmFile,
      'D14ProductReleaseManagement',
    ),
  };
  for (final e in edits) {
    final d = docs[e['document']]!;
    final path = e['path'] as String;
    switch (e['op']) {
      case 'formField':
        d.setFormField(path, e['field'] as String, e['value'] as String);
      case 'clear':
        d.removeValuesUnder(path);
      case 'addItem':
        d.addListItem(path, sectionId: e['sectionId'] as String);
      case 'removeItem':
        d.removeListItem(path);
      default:
        throw ArgumentError('unknown edit ${e['op']}');
    }
  }
  return docs;
}

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runClarificationCase(
  Map<String, dynamic> c,
  MajorBaselineCaseContext ctx,
) {
  final backlinks = c['backlinks'];
  final tests = backlinks is Map
      ? testMappingsOfBacklinks(backlinks.cast<String, Object?>())
      : _mappings(c['tests']);
  final edits = (c['edits'] as List).cast<Map>();
  final out = <String, Object?>{
    if (backlinks is Map)
      'tests': [
        for (final t in tests) {'test': t.test, 'sections': t.sections},
      ],
  };
  switch (c['kind']) {
    case 'worklist':
      out['worklist'] = clarificationWorklist(
        _documents(ctx, edits),
        tests: tests,
        changeItem: c['changeItem'] as String?,
      ).toJson();
    case 'check':
      final worklist =
          jsonDecode(
                jsonEncode(
                  clarificationWorklist(
                    _documents(ctx, const []),
                    tests: switch (c['worklistBacklinks']) {
                      final Map b => testMappingsOfBacklinks(
                        b.cast<String, Object?>(),
                      ),
                      _ => _mappings(c['worklistTests']),
                    },
                  ).toJson(),
                ),
              )
              as Map<String, Object?>;
      for (final d in (c['decisions'] as List).cast<Map>()) {
        for (final it in (worklist['items'] as List).cast<Map>()) {
          for (final x in (it['clarifications'] as List).cast<Map>()) {
            if (x['sectionId'] == d['sectionId']) {
              x
                ..['decision'] = d['decision']
                ..['reason'] = d['reason'];
            }
          }
        }
      }
      out['check'] = checkClarifications(
        _documents(ctx, edits),
        worklist,
        tests: tests,
      ).toJson();
    default:
      throw ArgumentError('unknown kind ${c['kind']}');
  }
  return out;
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const clarificationLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

String _opt(Object? v) => v == null ? '-' : _esc('$v');

String _joined(Object? list) {
  final l = (list as List? ?? const []).map((x) => '$x').toList();
  return l.isEmpty ? '-' : _esc(l.join(','));
}

String _fields(Object? map) {
  final m = (map as Map? ?? const {}).cast<String, Object?>();
  if (m.isEmpty) return '-';
  return _esc([for (final e in m.entries) '${e.key}=${e.value}'].join('; '));
}

/// The log of every case: a header, then per case a `CASE` line (index,
/// kind, name), a `TEST` line per mapping a back-link index gave (test,
/// sections), then for a worklist a `WORKLIST` line (change item, items,
/// clarifications), per item an `ITEM` line (document, section id, path,
/// headline, main text), a `CLARIFICATION` line per clarification (section
/// id, kind, origin, tests, fields) and an `OVERLAP` line per group; for a
/// check an `OUTCOME` line per clarification (document, section id,
/// outcome) and a `FINDING` line per finding (code, document, section id,
/// test, message). Fields are separated by a tab; text is escaped (`\\`,
/// `\n`, `\r`, `\t`); a missing value is `-`; lists are joined by `,`, maps
/// written `key=value` joined by `; `.
String clarificationLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM clarification merge — corpus/clarification_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$clarificationLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['kind']}\t${_esc('${c['name']}')}');
    for (final t in (e['tests'] as List? ?? const []).cast<Map>()) {
      b.writeln('TEST\t${_esc('${t['test']}')}\t${_joined(t['sections'])}');
    }
    if (e['worklist'] case final Map w) {
      final items = (w['items'] as List).cast<Map>();
      final count = items.fold<int>(
        0,
        (n, it) => n + (it['clarifications'] as List).length,
      );
      b.writeln('WORKLIST\t${_opt(w['changeItem'])}\t${items.length}\t$count');
      for (final it in items) {
        b.writeln(
          'ITEM\t${it['document']}\t${it['sectionId']}\t${it['path']}\t'
          '${_opt(it['headline'])}\t${_fields(it['mainText'])}',
        );
        for (final x in (it['clarifications'] as List).cast<Map>()) {
          b.writeln(
            'CLARIFICATION\t${x['sectionId']}\t${x['kind']}\t'
            '${_esc('${x['origin']}')}\t${_joined(x['tests'])}\t'
            '${_fields(x['fields'])}',
          );
        }
        for (final g in (it['overlaps'] as List).cast<List>()) {
          b.writeln('OVERLAP\t${_joined(g)}');
        }
      }
    }
    if (e['check'] case final Map k) {
      for (final o in (k['clarifications'] as List).cast<Map>()) {
        b.writeln(
          'OUTCOME\t${o['document']}\t${o['sectionId']}\t${o['outcome']}',
        );
      }
      for (final f in (k['findings'] as List).cast<Map>()) {
        b.writeln(
          'FINDING\t${f['code']}\t${f['document']}\t${f['sectionId']}\t'
          '${_opt(f['test'])}\t${_esc('${f['message']}')}',
        );
      }
    }
  }
  return b.toString();
}

/// The file `clarification_cases.json`.
Map<String, Object?> buildClarificationCases(MajorBaselineCaseContext ctx) => {
  'description': clarificationCasesDescription,
  'model': 'major_baseline.meta.json',
  'documents': [majorBaselineSbpFile, majorBaselinePrmFile],
  'cases': [
    for (final c in clarificationCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runClarificationCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
