// A release's change report (BP-9): `releaseReport` and
// `baseToReleaseReport` over the release of `section_history_scenario.dart`
// — the release fixtures in `test/fixtures/release/` as the base, three
// review rounds ended with `roundEnd`, the documents as the last round left
// them; the conformance tier `release_report_cases.json` replays the same
// functions case by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'section_history_scenario.dart';

const _dir = 'test/fixtures/release';
const _sbp = 'a.sbp.tomspecs.yaml';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/release.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

SpecDocument _load(String name, String rootType) => SpecDocument.fromYaml(
  File('$_dir/$name').readAsStringSync(),
  buildSomMetaTree(_model, rootType: rootType),
);

SpecDocument _base() =>
    _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');

final List<SpecDocument> _states = [];
final List<(String, String)> _rounds = sectionHistoryReports(
  model: _model,
  sbp: _base(),
  prm: _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement'),
  documents: _states,
);

SpecReleaseReport _report({
  List<(String, String)>? rounds,
  SpecDocument? release,
  bool initial = false,
}) => releaseReport(
  _model,
  rounds: rounds ?? _rounds,
  base: initial ? null : {_sbp: _base()},
  release: {_sbp: release ?? _states.last},
  product: 'tom_uam',
  version: '1.1.0',
  kind: initial ? 'initial' : 'minor',
  baseVersion: initial ? null : '1.0.0',
  artefacts: const [
    SpecReleaseArtefactPart('extracts', false, 'no --extracts given'),
    SpecReleaseArtefactPart('code', true, '2 file(s), +10 -2 lines'),
  ],
);

void main() {
  test('the rounds in order, the base-to-release report, every change '
      'covered', () {
    final r = _report();
    expect(
      [for (final (f, _) in r.rounds) f],
      [
        'rounds/01_round-1.change-report.md',
        'rounds/02_round-2.change-report.md',
        'rounds/03_round-3.change-report.md',
      ],
    );
    expect(r.rounds.first.$2, _rounds.first.$2, reason: 'copied as written');
    final b2r = r.baseToRelease;
    expect(b2r.data['kind'], 'base-to-release');
    expect(b2r.data['base'], '1.0.0');
    expect(b2r.report, contains('Kind: base-to-release\n'));
    expect(b2r.report, contains('Base: 1.0.0\n'));
    expect(b2r.report, contains('In the Base'));
    expect(b2r.changes, isNotEmpty);
    expect(r.checked, isTrue);
    expect(r.escaped, isEmpty);
    expect(r.index, contains('Every change from the base is covered'));
    expect(r.toJson()['diff'], containsPair('total', isPositive));
  });

  test('a change no round report holds escapes (a place no round touched; '
      'one a round touched counts as covered by path and field)', () {
    final release = SpecDocument()
      ..loadJson(_states.last.toJson())
      ..setFormField(
        'SBP/requirements/TERQ-REQU-LST-1/content',
        'statement',
        'Signed archives, changed after the last round',
      );
    final r = _report(release: release);
    expect(
      [for (final e in r.escaped) e.toJson()['path']],
      ['SBP/requirements/TERQ-REQU-LST-1/content'],
    );
    expect(r.escaped.single.toJson()['code'], 'escapedChange');
    expect(r.index, contains('1 of '));
    expect(r.index, contains('(escapedChange)'));
  });

  test('without round reports every change escapes', () {
    final r = _report(rounds: const []);
    expect(r.escaped, hasLength(r.baseToRelease.changes.length));
    expect(r.rounds, isEmpty);
  });

  test('an initial development: compared against nothing, not checked', () {
    final r = _report(initial: true, rounds: const []);
    expect(r.checked, isFalse);
    expect(r.escaped, isEmpty);
    expect(r.baseToRelease.data.containsKey('base'), isFalse);
    expect(r.baseToRelease.unattributedCount, 0);
    expect(r.index, contains('Not checked: an initial development'));
    expect(
      {for (final c in r.baseToRelease.changes) c.change.kind},
      {SpecVersionChangeKind.added},
    );
  });

  test('the index: the release, the files in order, part two covered', () {
    final index = _report().index;
    expect(index, startsWith('<!-- docspec: change-report/1.1 -->\n'));
    expect(index, contains('Kind: release\n'));
    expect(index, contains('Base: 1.0.0\n'));
    final files = RegExp(
      r'^- \[([^\]]+)\]',
      multiLine: true,
    ).allMatches(index).map((m) => m.group(1)).toList();
    expect(files, [
      'rounds/01_round-1.change-report.md',
      'rounds/02_round-2.change-report.md',
      'rounds/03_round-3.change-report.md',
      'base-to-release.change-report.md',
      'generated-artefacts.md',
    ]);
    expect(index, contains('- extracts: not given — no --extracts given\n'));
    expect(index, contains('- code: 2 file(s), +10 -2 lines\n'));
  });

  test('refusals: a report of another kind, one that does not read', () {
    final b2r = _report().baseToRelease.report;
    expect(
      () => _report(rounds: [('x.change-report.md', b2r)]),
      throwsA(
        isA<SpecSectionHistoryRefusal>().having(
          (e) => e.code,
          'code',
          SpecSectionHistoryRefusalCode.notRound,
        ),
      ),
    );
    expect(
      () => _report(rounds: [('y.change-report.md', '# nothing\n')]),
      throwsA(isA<SpecSectionHistoryRefusal>()),
    );
  });
}
