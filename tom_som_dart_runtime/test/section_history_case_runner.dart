// The section-history tier of the conformance corpus
// (`tom_specs_release_cycles.md` §RCY-MRK-RND; the change report format,
// `tom_specs_model/doc/tom_specs_change_report.md`): `releaseChangeMarksOf`
// and `conflictBlocksOf` (the text readers), `SpecChangeReport.read` and
// `sectionHistory` — `tom_som_conformance/corpus/section_history_cases.json`,
// replayed by the Dart and TypeScript runtimes; golden log
// `tom_som_conformance/golden/section_history/dart.log`.
//
// The case file holds the round reports once, as `reports` ([{name, text}]):
// the three rounds of `section_history_scenario.dart`, ended with `roundEnd`
// over the change-marks tier's document and model and the release tier's
// release document, and variants of them a case needs. The Dart reference
// writes the case file and the log (`UPDATE_CORPUS=1` or
// `UPDATE_SECTION_HISTORY=1`) and, on every run, replays the committed cases.
//
// Case kinds (each case: `name`, `kind`, the inputs below, `expect`):
//
// | kind | inputs | expect |
// | --- | --- | --- |
// | marks | texts [text] | rows [[text, marks (SpecReleaseChangeMark.toJson), conflict blocks]] |
// | read | report (index into `reports`) | refused (SpecSectionHistoryRefusal.toJson) or null; report {data, sections (SpecChangeReportSection.toJson)} or null |
// | history | reports [index], section, chain?, document? | refused or null; result (SpecSectionHistory.toJson) or null; markdown or null |
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'change_mark_case_runner.dart';
import 'release_case_runner.dart' show releasePrmFile;
import 'section_history_scenario.dart';

/// The description of `section_history_cases.json`.
const sectionHistoryCasesDescription =
    'A section\'s history from a release\'s round change reports '
    '(tom_specs_release_cycles.md §RCY-MRK-RND; '
    'tom_specs_model/doc/tom_specs_change_report.md): the text readers '
    'releaseChangeMarksOf and conflictBlocksOf, SpecChangeReport.read — the '
    'embedded section checked against change-report/1.0, the changed '
    'sections as they stood and stand — and sectionHistory — the section '
    'followed by path and section-id chain, the history document, the '
    'refusals. `reports` holds the round reports the cases name by index. '
    'Replayed by the Dart and TypeScript runtimes; their logs are '
    'golden/section_history/<language>.log.';

const _fre = 'SBP/requirements/FRE-REQU-LST';

/// The reports of the case file: the scenario's three rounds, then the
/// variants (`reports[3]` the first round as a base-to-release report,
/// `reports[4]` the last of another version, `reports[5]` without its
/// CHANGES block, `reports[6]` failing its schema).
List<Map<String, Object?>> sectionHistoryReportInputs(ChangeMarksContext ctx) {
  final rounds = sectionHistoryReports(
    model: ctx.model,
    sbp: ctx.load(changeMarksSbpFile),
    prm: ctx.load(releasePrmFile),
    schemas: ctx.schemas,
  );
  final first = rounds.first.$2, last = rounds.last.$2;
  return [
    for (final (n, t) in rounds) {'name': n, 'text': t},
    {
      'name': 'release/base-to-release.change-report.md',
      'text': first
          .replaceFirst('\nkind: round\n', '\nkind: base-to-release\n')
          .replaceFirst('\nround: round-1\n', '\nbase: 1.0.0\n'),
    },
    {
      'name': 'other/round-3.change-report.md',
      'text': last.replaceFirst('\nversion: 1.1.0\n', '\nversion: 1.2.0\n'),
    },
    {
      'name': 'broken/no-changes.change-report.md',
      'text': first.substring(0, first.indexOf('## <!--[CHANGES]')),
    },
    {
      'name': 'broken/schema.change-report.md',
      'text': first.replaceFirst('\nkind: round\n', '\nkind: weekly\n'),
    },
  ];
}

/// Every case's inputs, in order.
List<Map<String, Object?>> sectionHistoryCaseInputs() {
  Map<String, Object?> history(
    String name,
    String section, {
    List<int> reports = const [0, 1, 2],
    String? chain,
    String? document,
  }) => {
    'name': name,
    'kind': 'history',
    'reports': reports,
    'section': section,
    'chain': chain,
    'document': document,
  };
  Map<String, Object?> read(String name, int report) => {
    'name': name,
    'kind': 'read',
    'report': report,
  };
  return [
    {
      'name': 'text-readers',
      'kind': 'marks',
      'texts': [
        'Keep {++ this ++}{#CHI-ITEM-3} and {~~ a ~> b ~~}{@alice '
            '2027-03-01T10:00+01:00}{#CHI-ITEM-1,1.0.1:CHI-ITEM-4}.',
        '{--gone--}{#CHI-ITEM-2}, not {++ a proposal ++}.',
        'Text.\n\n$sectionHistoryConflict\n\nMore.',
        '`{++ in code ++}{#CHI-ITEM-3}` and none.',
      ],
    },
    read('read-round-1', 0),
    read('read-round-3', 2),
    read('read-base-to-release', 3),
    read('read-no-changes', 5),
    read('read-schema', 6),
    history('moved-two-of-three-rounds', '$_fre-2'),
    history(
      'chain-given',
      '$_fre-2',
      chain: 'SBP > REQS > FRE-REQU-LST > FRE-REQU-1',
    ),
    history(
      'another-chain-at-the-path',
      'SBP/STAGE-STAG-LST-1',
      chain: 'SBP > STAGE-STAG-LST > STAGE-STAG-2',
    ),
    history('renamed', 'SBP/EXTINT-ITEM-LST-1'),
    history('removed-later', 'SBP/STAGE-STAG-LST-1'),
    history('conflict-and-unattributed', 'SBP'),
    history('no-history', 'SBP/STAGE-STAG-LST-2'),
    history('other-document', '$_fre-2', document: 'b.rsp.tomspecs.yaml'),
    history('not-round', 'SBP', reports: [3]),
    history('mixed-releases', 'SBP', reports: [0, 4]),
  ];
}

/// The outcome of case [c] over the case file's [reports], as its `expect`.
Map<String, Object?> runSectionHistoryCase(
  Map<String, dynamic> c,
  List<Map<String, dynamic>> reports,
) {
  SpecChangeReport report(int i) => SpecChangeReport.read(
    reports[i]['text'] as String,
    reports[i]['name'] as String,
  );
  switch (c['kind']) {
    case 'marks':
      return {
        'rows': [
          for (final t in (c['texts'] as List).cast<String>())
            [
              t,
              [for (final m in releaseChangeMarksOf(t)) m.toJson()],
              conflictBlocksOf(t),
            ],
        ],
      };
    case 'read':
      try {
        final r = report(c['report'] as int);
        return {
          'refused': null,
          'report': {
            'name': r.name,
            'data': r.data,
            'sections': [for (final s in r.sections) s.toJson()],
          },
        };
      } on SpecSectionHistoryRefusal catch (e) {
        return {'refused': e.toJson(), 'report': null};
      }
    case 'history':
      try {
        final h = sectionHistory(
          [for (final i in (c['reports'] as List).cast<int>()) report(i)],
          section: c['section'] as String,
          chain: c['chain'] as String?,
          document: c['document'] as String?,
        );
        return {'refused': null, 'result': h.toJson(), 'markdown': h.markdown};
      } on SpecSectionHistoryRefusal catch (e) {
        return {'refused': e.toJson(), 'result': null, 'markdown': null};
      }
  }
  throw ArgumentError('unknown case kind ${c['kind']}');
}

// ---------------------------------------------------------------------------
// The golden log
// ---------------------------------------------------------------------------

/// The log format version.
const sectionHistoryLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

/// The golden log of [cases]: per case its header, then its outcome — the
/// refusal, the JSON of what it answers, the history document escaped.
String sectionHistoryLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln(
      '# TomSpecs SOM section history — corpus/section_history_cases.json.',
    )
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$sectionHistoryLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['kind']}\t${c['name']}');
    switch (c['kind']) {
      case 'marks':
        for (final r in (e['rows'] as List).cast<List>()) {
          b.writeln(
            'ROW\t${_esc(r[0] as String)}\t${_esc(jsonEncode(r[1]))}\t'
            '${_esc(jsonEncode(r[2]))}',
          );
        }
      case 'read':
        b.writeln('REFUSED\t${_esc(jsonEncode(e['refused']))}');
        final r = e['report'] as Map?;
        if (r != null) {
          b
            ..writeln('DATA\t${_esc(jsonEncode(r['data']))}')
            ..writeln('SECTIONS\t${_esc(jsonEncode(r['sections']))}');
        }
      case 'history':
        b
          ..writeln('REFUSED\t${_esc(jsonEncode(e['refused']))}')
          ..writeln('RESULT\t${_esc(jsonEncode(e['result']))}')
          ..writeln(
            'MARKDOWN\t${e['markdown'] == null ? '-' : _esc(e['markdown'] as String)}',
          );
    }
  }
  return b.toString();
}

/// The file `section_history_cases.json`: the reports, then the inputs of
/// every case with the outcome the reference replays them to, as `expect`.
Map<String, Object?> buildSectionHistoryCases(ChangeMarksContext ctx) {
  final reports =
      jsonDecode(jsonEncode(sectionHistoryReportInputs(ctx))) as List;
  final typed = reports.cast<Map<String, dynamic>>();
  return {
    'description': sectionHistoryCasesDescription,
    'reports': reports,
    'cases': [
      for (final c in sectionHistoryCaseInputs())
        {
          ...c,
          'expect': jsonDecode(
            jsonEncode(
              runSectionHistoryCase(
                jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
                typed,
              ),
            ),
          ),
        },
    ],
  };
}
