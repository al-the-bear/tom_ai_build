// A section's history from a release's round reports
// (`tom_specs_release_cycles.md` §RCY-MRK-RND): `SpecChangeReport.read` and
// `sectionHistory` over the three rounds of `section_history_scenario.dart`,
// built with `roundEnd` from the release fixtures in `test/fixtures/release/`
// (copies of the conformance corpus's); the conformance tier
// `section_history_cases.json` replays the same functions case by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'section_history_scenario.dart';

const _dir = 'test/fixtures/release';
const _fre = 'SBP/requirements/FRE-REQU-LST';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/release.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

SpecDocument _load(String name, String rootType) => SpecDocument.fromYaml(
  File('$_dir/$name').readAsStringSync(),
  buildSomMetaTree(_model, rootType: rootType),
);

final List<SpecDocument> _rounds = [];
final List<(String, String)> _texts = sectionHistoryReports(
  model: _model,
  sbp: _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint'),
  prm: _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement'),
  documents: _rounds,
);

List<SpecChangeReport> _reports() => [
  for (final (n, t) in _texts) SpecChangeReport.read(t, n),
];

Matcher _refused(SpecSectionHistoryRefusalCode code) => throwsA(
  isA<SpecSectionHistoryRefusal>().having((r) => r.code, 'code', code),
);

void main() {
  group('the text readers', () {
    test('releaseChangeMarksOf reads the release change marks only', () {
      final marks = releaseChangeMarksOf(
        'Keep {++ this ++}{#CHI-ITEM-3} and {~~ a ~> b ~~}{@alice '
        '2027-03-01T10:00+01:00}{#CHI-ITEM-1,1.0.1:CHI-ITEM-4}, '
        '{--gone--}{#CHI-ITEM-2}, not {++ a proposal ++}.',
      );
      expect(
        [for (final m in marks) m.toJson()],
        [
          {
            'kind': 'insertion',
            'removed': '',
            'added': 'this',
            'changeItems': ['CHI-ITEM-3'],
          },
          {
            'kind': 'substitution',
            'removed': 'a',
            'added': 'b',
            'changeItems': ['CHI-ITEM-1', '1.0.1:CHI-ITEM-4'],
          },
          {
            'kind': 'deletion',
            'removed': 'gone',
            'added': '',
            'changeItems': ['CHI-ITEM-2'],
          },
        ],
      );
      expect(releaseChangeMarksOf('No {++ token ++} here.'), isEmpty);
    });

    test('conflictBlocksOf reads every conflict block as written', () {
      expect(conflictBlocksOf('Text.\n\n$sectionHistoryConflict\n\nMore.'), [
        sectionHistoryConflict,
      ]);
      expect(conflictBlocksOf('No block.'), isEmpty);
    });
  });

  group('specSectionChain', () {
    test('names a section as a round report does, by its own ids', () {
      _texts; // the rounds run
      final now = _rounds.last;
      expect(
        specSectionChain(_model, now, '$_fre-2'),
        'SBP > REQS > FRE-REQU-LST > FRE-REQU-1',
      );
      expect(
        specSectionChain(_model, now, 'SBP/EXTINT-ITEM-LST-1'),
        'SBP > EXTINT-ITEM-LST > EXTINT-ITEM-9',
      );
      // A removal renumbers no item: STAGE-STAG-2 keeps its path.
      expect(
        specSectionChain(_model, now, 'SBP/STAGE-STAG-LST-2'),
        'SBP > STAGE-STAG-LST > STAGE-STAG-2',
      );
      expect(specSectionChain(_model, now, 'XYZ/a'), isNull);
      expect(specListItemSectionId(_model, now, '$_fre-1'), 'FRE-REQU-2');
      expect(specListItemSectionId(_model, now, 'SBP'), isNull);
    });
  });

  group('SpecChangeReport.read', () {
    test('reads the embedded section and every changed section', () {
      final r = _reports().first;
      expect(r.kind, 'round');
      expect(r.product, 'tom_uam');
      expect(r.version, '1.1.0');
      expect(r.round, 'round-1');
      expect(r.step, '03_review/1');
      expect(r.fromCommit, '11111111a');
      expect(r.toCommit, '22222222a');
      final fre = r.sections.firstWhere((s) => s.path == '$_fre-1');
      expect(fre.chain, 'SBP > REQS > FRE-REQU-LST > FRE-REQU-1');
      expect(fre.document, 'a.sbp.tomspecs.yaml');
      expect(fre.start, contains('| Statement | Tenant export |'));
      expect(fre.now, contains('{++ with audit ++}'));
      expect(r.changes, hasLength((r.data['summary'] as Map)['changes']));
    });

    test('a report without its CHANGES block, or failing its schema, is '
        'refused', () {
      final text = _texts.first.$2;
      expect(
        () => SpecChangeReport.read(
          text.substring(0, text.indexOf('## <!--[CHANGES]')),
          'x.md',
        ),
        _refused(SpecSectionHistoryRefusalCode.reportInvalid),
      );
      expect(
        () => SpecChangeReport.read(
          text.replaceFirst('\nkind: round\n', '\nkind: weekly\n'),
          'x.md',
        ),
        _refused(SpecSectionHistoryRefusalCode.reportInvalid),
      );
      final unclosed = text.substring(0, text.lastIndexOf('```'));
      expect(
        () => SpecChangeReport.read(unclosed, 'x.md'),
        _refused(SpecSectionHistoryRefusalCode.reportInvalid),
      );
    });
  });

  group('sectionHistory', () {
    test('a section changed in two of three rounds, moved in between', () {
      final h = sectionHistory(_reports(), section: '$_fre-2');
      expect(h.chain, 'SBP > REQS > FRE-REQU-LST > FRE-REQU-1');
      expect(
        [for (final r in h.rounds) r.report.round],
        ['round-1', 'round-3'],
      );
      expect(
        [for (final r in h.rounds) r.section.path],
        ['$_fre-1', '$_fre-2'],
      );
      expect(h.newestCommit, '44444444a');
      final md = h.markdown!;
      expect(md, contains('Section: $_fre-2\n'));
      expect(md, contains('NewestCommit: 44444444a\n'));
      expect(md, contains('Rounds: round-1, round-3\n'));
      // The release's changes from the base, each naming the items of the
      // round marks it overlaps; the hand edit names none.
      expect(
        md,
        contains(
          '| Statement | Tenant export{++ with signed audit++}'
          '{#CHI-ITEM-3,CHI-ITEM-5} |',
        ),
      );
      expect(md, contains('exports the{++ whole++} tenant.'));
      // Round by round, the unattributed change flagged.
      expect(
        md,
        contains(
          'Changes: changed form field description, unattributed; '
          'changed form field statement (CHI-ITEM-3)',
        ),
      );
      expect(md, contains('Unattributed: 1\n'));
      expect(md, contains('Tenant export with {++ signed ++}'));
    });

    test('the chain given finds the same rounds; another section\'s chain '
        'at the same path finds none', () {
      final h = sectionHistory(
        _reports(),
        section: '$_fre-2',
        chain: 'SBP > REQS > FRE-REQU-LST > FRE-REQU-1',
      );
      expect(h.rounds, hasLength(2));
      final other = sectionHistory(
        _reports(),
        section: 'SBP/STAGE-STAG-LST-1',
        chain: 'SBP > STAGE-STAG-LST > STAGE-STAG-2',
      );
      expect(other.hasHistory, isFalse);
      expect(other.markdown, isNull);
    });

    test('a renamed item is followed through its section ids', () {
      final h = sectionHistory(_reports(), section: 'SBP/EXTINT-ITEM-LST-1');
      expect(
        [for (final r in h.rounds) r.section.chain],
        [
          'SBP > EXTINT-ITEM-LST > EXTINT-ITEM-1',
          'SBP > EXTINT-ITEM-LST > EXTINT-ITEM-9',
        ],
      );
      expect(h.markdown, contains('Changes: changed section id'));
      expect(
        h.markdown,
        contains('| Name | Tenant export API{++ v2++}{#CHI-ITEM-3} |'),
      );
    });

    test('an item removed in a later round shows its last state and the '
        'removal', () {
      final h = sectionHistory(_reports(), section: 'SBP/STAGE-STAG-LST-1');
      expect(h.rounds.last.toJson()['removed'], isTrue);
      final md = h.markdown!;
      expect(md, contains('| Name | Stage 1{++: pilot++}{#CHI-ITEM-1} |'));
      expect(md, contains('Removed in round-3 (CHI-ITEM-1).\n'));
      expect(md, contains('Removed in this round; it stood:'));
    });

    test('a take-in\'s conflict block as the round recorded it', () {
      final md = sectionHistory(_reports(), section: 'SBP').markdown!;
      expect(md, contains('cut down{++ for the export of tenants++}'));
      expect(
        md,
        contains('Conflict recorded in round-3:\n\n$sectionHistoryConflict\n'),
      );
    });

    test('a section no report holds has no history', () {
      final h = sectionHistory(_reports(), section: 'SBP/STAGE-STAG-LST-2');
      expect(h.hasHistory, isFalse);
      expect(h.toJson()['noHistory'], isTrue);
      expect(
        sectionHistory(
          _reports(),
          section: '$_fre-2',
          document: 'b.rsp.tomspecs.yaml',
        ).hasHistory,
        isFalse,
      );
    });

    test('refusals: a report that is no round report, two releases', () {
      final reports = _reports();
      final notRound = SpecChangeReport(reports.first.name, {
        ...reports.first.data,
        'kind': 'base-to-release',
      }, reports.first.sections);
      expect(
        () => sectionHistory([notRound], section: 'SBP'),
        _refused(SpecSectionHistoryRefusalCode.notRound),
      );
      final other = SpecChangeReport(reports.last.name, {
        ...reports.last.data,
        'version': '1.2.0',
      }, reports.last.sections);
      expect(
        () => sectionHistory([reports.first, other], section: 'SBP'),
        _refused(SpecSectionHistoryRefusalCode.mixedReleases),
      );
    });
  });
}
