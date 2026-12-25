// The release-report tier of the conformance corpus (BP-9,
// `tom_specs_release_cycles.md` §RCY-MRK-REP): `releaseReport` — the round
// reports in the order given, the base-to-release report
// (`baseToReleaseReport`), the completeness check (`escapedChange`) and the
// index — `tom_som_conformance/corpus/release_report_cases.json`, replayed by
// the Dart and TypeScript runtimes; golden log
// `tom_som_conformance/golden/release_report/dart.log`.
//
// The round reports are those of `section_history_cases.json` (`reports`,
// by index): three rounds of the change-marks document. The base is that
// document (`change_marks/change_marks.sbp.tomspecs.yaml`); the release is it
// as the third round left it, `release_report/release.sbp.tomspecs.yaml`,
// which the builder writes. Documents are built as the round-end tier builds
// them (`loadCaseDocument`: `{name, file, edits}`).
//
// A case: `name`, `rounds` (indexes), `base` (documents, or null for an
// initial development), `release` (documents), `kind`, `baseVersion`, and
// `expect`: `refused` (`{code, message}`) or null; `result`
// (SpecReleaseReport.toJson) or null; `files` (the round files' names) or
// null; `baseToRelease` (its report text) or null; `index` or null. The
// Dart reference writes the case file, the release document and the log
// (`UPDATE_CORPUS=1` or `UPDATE_RELEASE_REPORT=1`).
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'change_mark_case_runner.dart';
import 'release_case_runner.dart'
    show releaseBaseDependencyChanges, releasePrmFile;
import 'round_end_case_runner.dart' show loadCaseDocument;

/// The description of `release_report_cases.json`.
const releaseReportCasesDescription =
    'A release\'s change report (BP-9, tom_specs_release_cycles.md '
    '§RCY-MRK-REP): releaseReport — the round reports in the order given '
    '(named rounds/<nn>_<round>.change-report.md), the base-to-release '
    'report (baseToReleaseReport, change-report/1.0, kind base-to-release), '
    'the completeness check (every change from the base covered by a round '
    'report of the same document, path and field; else escapedChange; an '
    'initial development not checked) and the index (change-report/1.1, '
    'kind release). The round reports are section_history_cases.json\'s '
    '(by index); the base is change_marks/change_marks.sbp.tomspecs.yaml, '
    'the release release_report/release.sbp.tomspecs.yaml (the third '
    'round\'s end). Replayed by the Dart and TypeScript runtimes; their logs '
    'are golden/release_report/<language>.log.';

/// The release document, as the third round of the section-history tier
/// left it.
const releaseReportReleaseFile = 'release_report/release.sbp.tomspecs.yaml';

const _a = 'a.sbp.tomspecs.yaml';

Map<String, Object?> _doc(
  String file, [
  List<Map<String, Object?>> edits = const [],
  String name = _a,
]) => {'name': name, 'file': file, 'edits': edits};

/// The release tier's dependency changes with the planning state the
/// dependency update writes into DEP-1 (its todo's status, its state and
/// planned availability) and nothing else changed.
List<Object?> _planned() {
  final deps = jsonDecode(jsonEncode(releaseBaseDependencyChanges)) as List;
  final spec = (deps.first as Map)['spec'] as Map;
  ((spec['generated'] as List).first as Map)['status'] = 'in-progress';
  spec['state'] = 'in-work';
  spec['plannedAvailability'] = '2027-03-20';
  return deps;
}

/// Every case's inputs, in order.
List<Map<String, Object?>> releaseReportCaseInputs() {
  Map<String, Object?> c(
    String name, {
    List<int> rounds = const [0, 1, 2],
    List<Map<String, Object?>>? base,
    List<Map<String, Object?>>? release,
    String kind = 'minor',
    String? baseVersion = '1.0.0',
    bool initial = false,
    List<String>? notCovered,
  }) => {
    'name': name,
    'notCovered': ?notCovered,
    'rounds': rounds,
    'base': initial ? null : (base ?? [_doc(changeMarksSbpFile)]),
    'release': release ?? [_doc(releaseReportReleaseFile)],
    'kind': kind,
    'baseVersion': baseVersion,
  };
  return [
    c('every change covered by a round report'),
    c(
      'a change after the last round escapes',
      release: [
        _doc(releaseReportReleaseFile, [
          {
            'op': 'formField',
            'path': 'SBP/requirements/TERQ-REQU-LST-1/content',
            'field': 'statement',
            'value': 'Signed archives, changed after the last round',
          },
        ]),
      ],
    ),
    c(
      'the dependency update\'s planning writes are listed, never escaped',
      base: [
        _doc(changeMarksSbpFile),
        _doc(releasePrmFile, const [], 'r.prm.tomspecs.yaml'),
      ],
      release: [
        _doc(releaseReportReleaseFile),
        _doc(releasePrmFile, [
          {
            'op': 'embedded',
            'path': 'PRM/dependencyChanges/content',
            'value': _planned(),
          },
        ], 'r.prm.tomspecs.yaml'),
      ],
    ),
    c('the rounds numbered in the order given', rounds: [2, 0, 1]),
    c(
      'documents without their YAML of record are named as not covered',
      notCovered: [
        'release/documents/r.ifm.tomspecs.md',
        'release/documents/r.rsp.tomspecs.md',
      ],
    ),
    c('no round report: every change escapes', rounds: []),
    c(
      'an initial development: nothing to compare with, not checked',
      rounds: [],
      kind: 'initial',
      baseVersion: null,
      initial: true,
    ),
    c('a report of another kind is refused', rounds: [3]),
    c('a report that does not read is refused', rounds: [5]),
    c(
      'base documents that overlap are refused',
      base: [
        _doc(changeMarksSbpFile),
        _doc(changeMarksSbpFile, const [], 'b.sbp.tomspecs.yaml'),
      ],
    ),
    c(
      'release documents that overlap are refused',
      release: [
        _doc(releaseReportReleaseFile),
        _doc(releaseReportReleaseFile, const [], 'b.sbp.tomspecs.yaml'),
      ],
    ),
  ];
}

/// The outcome of case [c] over the round [reports]
/// (`section_history_cases.json`'s), as its `expect`.
Map<String, Object?> runReleaseReportCase(
  Map<String, dynamic> c,
  ChangeMarksContext ctx,
  List<Map<String, dynamic>> reports,
) {
  Map<String, SpecDocument> docs(Object? list) => {
    for (final d in (list as List).cast<Map>())
      d['name'] as String: loadCaseDocument(ctx, d),
  };
  try {
    final r = releaseReport(
      ctx.model,
      rounds: [
        for (final i in (c['rounds'] as List).cast<int>())
          (reports[i]['name'] as String, reports[i]['text'] as String),
      ],
      base: c['base'] == null ? null : docs(c['base']),
      release: docs(c['release']),
      product: 'tom_uam',
      version: '1.1.0',
      kind: c['kind'] as String?,
      baseVersion: c['baseVersion'] as String?,
      artefacts: const [
        SpecReleaseArtefactPart('extracts', false, 'no --extracts given'),
        SpecReleaseArtefactPart('ir', true, '1 file(s), +3 -1 lines'),
      ],
      schemas: ctx.schemas,
      notCovered: [...((c['notCovered'] as List?) ?? const []).cast<String>()],
    );
    return {
      'refused': null,
      'result': r.toJson(),
      'files': [for (final (f, _) in r.rounds) f],
      'baseToRelease': r.baseToRelease.report,
      'index': r.index,
    };
  } on SpecSectionHistoryRefusal catch (e) {
    return _refused(e.code.name, e.message);
  } on SpecRoundEndRefusal catch (e) {
    return _refused(e.code.name, e.message);
  }
}

Map<String, Object?> _refused(String code, String message) => {
  'refused': {'code': code, 'message': message},
  'result': null,
  'files': null,
  'baseToRelease': null,
  'index': null,
};

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const releaseReportLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

/// The golden log of [cases].
String releaseReportLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM release report — corpus/release_report_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$releaseReportLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['name']}');
    if (e['refused'] case final Map r) {
      b.writeln('REFUSED\t${r['code']}\t${_esc('${r['message']}')}');
      continue;
    }
    b
      ..writeln('RESULT\t${_esc(jsonEncode(e['result']))}')
      ..writeln('FILES\t${(e['files'] as List).join(',')}')
      ..writeln('BASE-TO-RELEASE\t${_esc(e['baseToRelease'] as String)}')
      ..writeln('INDEX\t${_esc(e['index'] as String)}');
  }
  return b.toString();
}

/// The file `release_report_cases.json`.
Map<String, Object?> buildReleaseReportCases(
  ChangeMarksContext ctx,
  List<Map<String, dynamic>> reports,
) => {
  'description': releaseReportCasesDescription,
  'model': 'change_marks.meta.json',
  'schemas': changeSchemasDir,
  'reports': 'section_history_cases.json',
  'cases': [
    for (final c in releaseReportCaseInputs())
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runReleaseReportCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
              reports,
            ),
          ),
        ),
      },
  ],
};
