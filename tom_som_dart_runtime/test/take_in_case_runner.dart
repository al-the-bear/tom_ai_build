// The take-in tier of the conformance corpus (`tom_specs_release_cycles.md`
// §RCY-PAR-TAK): `takeIn` — `tom_som_conformance/corpus/take_in_cases.json`
// over the change-marks tier's model and documents: the Solution Blueprint
// `change_marks/change_marks.sbp.tomspecs.yaml` and the release document
// `release/release.prm.tomspecs.yaml` (1.1.0, a minor in work on 1.0.0);
// golden log `tom_som_conformance/golden/take_in/dart.log`. The Dart
// reference writes the case file and the log (`UPDATE_CORPUS=1` or
// `UPDATE_TAKE_IN=1`); the TypeScript runtime replays the same file and
// writes `golden/take_in/typescript.log`, which must equal it.
//
// A case: `name`; `release`, `from`, `base` (each `{sbp, prm}`, documents
// as the round-end tier builds them: `{file, edits}`); `others` (release
// documents); `impact` (an impact set's data, or null); `phase` (or null);
// and `expect`: `refused` ({code, message}) or null; `result`
// (SpecTakeInResult.toJson) or null; `documents` ({name: YAML} of the
// changed documents) and `prm` (YAML) or null.
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'change_mark_case_runner.dart';
import 'release_case_runner.dart' show releasePrmFile;
import 'round_end_case_runner.dart' show loadCaseDocument;

/// The description of `take_in_cases.json`.
const takeInCasesDescription =
    'A take-in (tom_specs_release_cycles.md §RCY-PAR-TAK): takeIn merges a '
    'released release of another line into a release in work three-way, '
    'against their common base, writing every taken-in change as release '
    'change marks naming the qualified items of its section in the released '
    'folder (an item already qualified by a third release kept), adding them '
    'to the heading change ids, leaving a value both changed differently as '
    'an X-<n> block beside the release\'s value, recording {version, date} '
    'in the PRM\'s takenIn, running the document-set checks and setting the '
    'taken-in paths against the impact set. Refusals: noBase, pastPhase3, '
    'notReleased, wrongDirection, baseMismatch, prmInvalid; a version taken '
    'in already answers alreadyTakenIn. Replayed by the Dart and TypeScript '
    'runtimes; their logs are golden/take_in/<language>.log.';

const _sbp = changeMarksSbpFile;
const _prm = releasePrmFile;
const _rel = 'PRM/release/content';
const _fre1 = 'SBP/requirements/FRE-REQU-LST-1';
const _fre2 = 'SBP/requirements/FRE-REQU-LST-2';
const _terq1 = 'SBP/requirements/TERQ-REQU-LST-1';
const _at = '2027-03-01T10:00+01:00';

Map<String, Object?> _ff(String path, String field, String value) => {
  'op': 'formField',
  'path': path,
  'field': field,
  'value': value,
};

Map<String, Object?> _changes(String path, List<String> ids) => {
  'op': 'changes',
  'path': path,
  'value': ids,
};

Map<String, Object?> _doc(
  String file, [
  List<Map<String, Object?>> e = const [],
]) => {'file': file, 'edits': e};

/// The PRM of a release: the corpus's with its release part set.
Map<String, Object?> _prmOf(
  String version,
  String kind,
  String status,
  String base, {
  List<Map<String, Object?>> more = const [],
}) => _doc(_prm, [
  _ff(_rel, 'version', version),
  _ff(_rel, 'kind', kind),
  _ff(_rel, 'status', status),
  _ff(_rel, 'base', base),
  ...more,
]);

/// The base 1.0.0, released.
final Map<String, Object?> _base = {
  'sbp': _doc(_sbp),
  'prm': _prmOf('1.0.0', 'minor', 'released', ''),
};

/// The release in work, 1.1.0: its own marked change on FRE-REQU-1.
Map<String, Object?> _release({
  List<Map<String, Object?>> sbp = const [],
  List<Map<String, Object?>> prm = const [],
}) => {
  'sbp': _doc(_sbp, [
    {
      'op': 'markFormField',
      'path': '$_fre1/content',
      'field': 'description',
      'value': 'A tenant administrator exports the whole tenant.',
      'items': ['CHI-ITEM-3'],
    },
    ...sbp,
  ]),
  'prm': _doc(_prm, prm),
};

/// The released patch 1.0.2: FRE-REQU-2 and TERQ-REQU-1 changed, a feature
/// added, a stage removed, each section naming its items.
Map<String, Object?> _from({
  List<Map<String, Object?>> sbp = const [],
  List<Map<String, Object?>> prm = const [],
}) => {
  'sbp': _doc(_sbp, [
    _ff('$_fre2/content', 'statement', 'Delegation expiry at midnight'),
    _changes(_fre2, ['CHI-ITEM-6']),
    _ff('$_terq1/content', 'statement', 'Signed and dated archives'),
    {'op': 'addItem', 'path': 'SBP/FPE-ITEM-LST', 'sectionId': 'FPE-ITEM-3'},
    _ff('SBP/FPE-ITEM-LST-3/content', 'name', 'Audit export'),
    _changes('SBP/FPE-ITEM-LST-3', ['CHI-ITEM-7']),
    {'op': 'removeItem', 'path': 'SBP/STAGE-STAG-LST-1'},
    _changes('SBP/STAGE-STAG-LST', ['CHI-ITEM-8']),
    ...sbp,
  ]),
  'prm': _prmOf('1.0.2', 'patch', 'released', '1.0.0', more: prm),
};

/// Every case's inputs, in order.
List<Map<String, Object?>> takeInCaseInputs() {
  Map<String, Object?> c(
    String name, {
    Map<String, Object?>? release,
    Map<String, Object?>? from,
    Map<String, Object?>? base,
    List<Map<String, Object?>> others = const [],
    Map<String, Object?>? impact,
    int? phase,
  }) => {
    'name': name,
    'release': release ?? _release(),
    'from': from ?? _from(),
    'base': base ?? _base,
    'others': others,
    'impact': impact,
    'phase': phase,
  };
  return [
    c(
      'taken in as marks naming the qualified items; the release\'s own '
      'mark kept; no impact set yet',
    ),
    c(
      'the overlap with the impact set: written and relied on',
      impact: {
        'written': [
          {'path': _fre2},
        ],
        'reliedOn': [
          {'path': 'SBP/STAGE-STAG-LST'},
          {'path': 'SBP/EXTINT-ITEM-LST'},
        ],
      },
    ),
    c(
      'a value both changed differently: a block beside the release\'s value',
      from: _from(
        sbp: [
          _ff('$_fre1/content', 'description', 'An admin exports the tenant.'),
          _changes(_fre1, ['CHI-ITEM-1', 'CHI-ITEM-9']),
        ],
      ),
    ),
    c(
      'a release that took in a third: its items keep their release',
      from: _from(
        sbp: [
          _changes(_terq1, ['CHI-ITEM-5', '1.0.1:CHI-ITEM-4']),
        ],
      ),
    ),
    c(
      'alreadyTakenIn: answered as nothing new',
      from: _prmOnly(_from(), '1.0.1'),
    ),
    c(
      'noBase: the initial development',
      release: _release(prm: [_ff(_rel, 'kind', 'initial')]),
    ),
    c('pastPhase3: replayed instead', phase: 4),
    c(
      'notReleased: the release taken in is still in work',
      from: _from(prm: [_ff(_rel, 'status', 'inWork')]),
    ),
    c(
      'wrongDirection: a minor does not flow into a minor',
      from: _from(prm: [_ff(_rel, 'kind', 'minor')]),
    ),
    c(
      'wrongDirection: a later release does not flow back',
      from: _from(prm: [_ff(_rel, 'version', '1.2.1')]),
    ),
    c(
      'baseMismatch: the base is in neither chain',
      base: {
        'sbp': _doc(_sbp),
        'prm': _prmOf('0.9.0', 'minor', 'released', ''),
      },
    ),
    c(
      'the base reached through the chain of the other releases',
      from: _from(prm: [_ff(_rel, 'base', '1.0.1')]),
      others: [_prmOf('1.0.1', 'patch', 'released', '1.0.0')],
    ),
    c(
      'prmInvalid: the release document holds no release',
      release: {
        'sbp': _doc(_sbp),
        'prm': {'file': null, 'edits': <Object?>[]},
      },
    ),
  ];
}

Map<String, Object?> _prmOnly(Map<String, Object?> side, String version) => {
  ...side,
  'prm': _prmOf(version, 'patch', 'released', '1.0.0'),
};

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runTakeInCase(
  Map<String, dynamic> c,
  ChangeMarksContext ctx,
) {
  SpecTakeInSide side(Map s) => SpecTakeInSide({
    'a.sbp.tomspecs.yaml': loadCaseDocument(ctx, s['sbp'] as Map),
  }, loadCaseDocument(ctx, s['prm'] as Map));
  String yaml(SpecDocument d) {
    final root = ctx.model.roots.firstWhere(
      (r) => d.hasValuesUnder(r.sectionId ?? r.type),
    );
    return SpecDocumentYaml.encode(document: d, tree: ctx.tree(root.type));
  }

  try {
    final r = takeIn(
      ctx.model,
      release: side(c['release'] as Map),
      from: side(c['from'] as Map),
      base: side(c['base'] as Map),
      others: [
        for (final o in (c['others'] as List).cast<Map>())
          loadCaseDocument(ctx, o),
      ],
      impact: (c['impact'] as Map?)?.cast<String, Object?>(),
      phase: c['phase'] as int?,
      date: '2027-03-01',
      author: 'alice',
      at: _at,
      schemas: ctx.schemas,
    );
    return {
      'refused': null,
      'result': r.toJson(),
      'documents': {for (final n in r.changed) n: yaml(r.documents[n]!)},
      'prm': r.prm == null ? null : yaml(r.prm!),
    };
  } on SpecTakeInRefusal catch (e) {
    return {
      'refused': e.toJson(),
      'result': null,
      'documents': null,
      'prm': null,
    };
  }
}

/// The log format version.
const takeInLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

/// The golden log of [cases].
String takeInLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln('# TomSpecs SOM take-in — corpus/take_in_cases.json.')
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$takeInLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['name']}');
    if (e['refused'] case final Map r) {
      b.writeln('REFUSED\t${r['code']}\t${_esc('${r['message']}')}');
      continue;
    }
    b.writeln('RESULT\t${_esc(jsonEncode(e['result']))}');
    for (final MapEntry(:key, :value) in (e['documents'] as Map).entries) {
      b.writeln('DOCUMENT\t$key\t${_esc('$value')}');
    }
    b.writeln('PRM\t${_esc('${e['prm'] ?? '-'}')}');
  }
  return b.toString();
}

/// The file `take_in_cases.json`.
Map<String, Object?> buildTakeInCases(ChangeMarksContext ctx) => {
  'description': takeInCasesDescription,
  'model': 'change_marks.meta.json',
  'schemas': changeSchemasDir,
  'cases': [
    for (final c in takeInCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runTakeInCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
