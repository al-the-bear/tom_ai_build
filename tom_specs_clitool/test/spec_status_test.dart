// Tests of the specification status matrix (`tomspecs :spec-status`,
// lib/src/spec_status.dart, lib/src/spec_status_cli.dart): the stages derived
// from the facts, the gate reports, the step folders, and the command on a
// scratch spec root holding the shipped Meridian Blueprint.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_specs_clitool/src/spec_status.dart';
import 'package:tom_specs_clitool/src/spec_status_cli.dart';

const _meridian =
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml';

SpecDocumentStatus _doc({
  bool decoded = true,
  int schema = 0,
  int instance = 0,
  int set = 0,
  int questions = 0,
  int comments = 0,
  int marks = 0,
  int conflicts = 0,
  String? round = 'phase3/03_01_01_Questions Round',
  DateTime? lastChange,
  SpecGateResult? gate,
}) => SpecDocumentStatus(
  name: 'x.cla.tomspecs.yaml',
  file: 'documents/x.cla.tomspecs.yaml',
  rootId: 'CLA',
  phase: 3,
  decoded: decoded,
  schemaFindings: schema,
  instanceFindings: instance,
  setFindings: set,
  openQuestions: questions,
  comments: comments,
  marks: marks,
  openConflicts: conflicts,
  lastRound: round,
  lastChange: lastChange,
  gate: gate,
  gateName: 'G3.1',
);

SpecGateResult _gate(String result, DateTime at) => SpecGateResult(
  gate: 'G3.1',
  takenAt: at,
  result: result,
  itemsPassed: 3,
  items: 4,
  file: 'quality/evidence/gates/G3.1_x.gate.yaml',
);

void main() {
  group('SS-1 the stages', () {
    test('SS-1.1 a schema finding keeps a document in DRAFT', () {
      final d = _doc(schema: 2);
      expect(d.status, 'DRAFT');
      expect(d.note, '2 schema finding(s)');
      expect(
        [for (final s in SpecQualityStage.values) d.cell(s)],
        ['🔄', '—', '—', '—'],
      );
      expect(_doc(decoded: false).note, 'does not decode');
    });

    test('SS-1.2 open annotations, or no review round, keep it in REVIEW', () {
      expect(_doc(questions: 1, marks: 3).status, 'REVIEW');
      expect(
        _doc(questions: 1, marks: 3).note,
        '1 open question(s), 3 mark(s)',
      );
      expect(_doc(round: null).note, 'no review round');
      expect(
        [for (final s in SpecQualityStage.values) _doc(round: null).cell(s)],
        ['✅', '🔄', '—', '—'],
      );
    });

    test('SS-1.3 instance or set findings keep it in VERIFY', () {
      final d = _doc(instance: 1, set: 4);
      expect(d.status, 'VERIFY');
      expect(d.note, '1 instance finding(s), 4 set finding(s)');
    });

    test(
      'SS-1.4 acceptance needs a passed gate taken after the last change',
      () {
        final change = DateTime.utc(2026, 11, 10);
        expect(_doc().note, 'G3.1 not run');
        expect(
          _doc(gate: _gate('fail', DateTime.utc(2026, 11, 12))).note,
          'G3.1 fail',
        );
        final before = _doc(
          lastChange: change,
          gate: _gate('pass', DateTime.utc(2026, 11, 9)),
        );
        expect(before.status, 'ACCEPT');
        expect(before.note, 'G3.1 passed before the last change');
        final after = _doc(
          lastChange: change,
          gate: _gate('pass', DateTime.utc(2026, 11, 11)),
        );
        expect(after.status, 'ACCEPTED');
        expect(after.note, '');
        expect(
          [for (final s in SpecQualityStage.values) after.cell(s)],
          ['✅', '✅', '✅', '✅'],
        );
      },
    );

    test('SS-1.5 the stages are passed in sequence', () {
      // Verified but not reviewed: the board stops at the review.
      final d = _doc(marks: 1, gate: _gate('pass', DateTime.utc(2099)));
      expect(d.verifyPassed, isTrue);
      expect(d.acceptPassed, isTrue);
      expect(d.status, 'REVIEW');
    });
  });

  group('SS-2 what the spec root holds', () {
    late Directory root;
    setUp(() {
      final scratch = Directory('../../../ztmp')..createSync(recursive: true);
      root = scratch.createTempSync('tom_specs_clitool_spec_status_');
    });
    tearDown(() => root.deleteSync(recursive: true));

    void gateReport(String name, String gate, String takenAt, String result) {
      File(p.join(root.path, 'quality', 'evidence', 'gates', name))
        ..createSync(recursive: true)
        ..writeAsStringSync(
          'formatVersion: 1\ngate: $gate\ntakenAt: \'$takenAt\'\n'
          'result: $result\nitems:\n- id: A\n  status: pass\n'
          '- id: B\n  status: fail\n',
        );
    }

    test('SS-2.1 the latest report of each gate, its items counted', () {
      gateReport('G2_1.gate.yaml', 'G2', '2026-11-04T19:43:00+01:00', 'fail');
      gateReport('G2_2.gate.yaml', 'G2', '2026-11-07T19:48:00+01:00', 'pass');
      gateReport('G3.1_1.gate.yaml', 'G3.1', '2026-11-20T10:00:00Z', 'fail');
      final gates = readGateReports(root.path);
      expect(gates.keys, unorderedEquals(['G2', 'G3.1']));
      expect(gates['G2']!.result, 'pass');
      expect(
        gates['G2']!.file,
        p.join('quality', 'evidence', 'gates', 'G2_2.gate.yaml'),
      );
      expect(gates['G2']!.label, 'pass 2026-11-07 (1/2)');
    });

    test('SS-2.2 the step folders holding a copy of a document', () {
      for (final (folder, file) in [
        (
          'phase3_detailed_specifications/01_Initial Version',
          'x.cla.tomspecs.md',
        ),
        (
          'phase3_detailed_specifications/03_01_01_Questions Round',
          'x.cla.docspecs.yaml',
        ),
        ('phase3_detailed_specifications/02_Deepening', 'x.rsp.tomspecs.yaml'),
        ('documents', 'x.cla.tomspecs.yaml'),
      ]) {
        File(p.join(root.path, folder, file)).createSync(recursive: true);
      }
      expect(stepFoldersHolding(root.path, 'x.cla'), [
        'phase3_detailed_specifications/01_Initial Version',
        'phase3_detailed_specifications/03_01_01_Questions Round',
      ]);
    });

    test('SS-2.2a a step folder of the phase holding its revision.md', () {
      for (final folder in [
        'phase3_detailed_specifications/04_Implement Answers',
        'phase2_solution_blueprint/03_01_01_Questions Round',
      ]) {
        File(
          p.join(root.path, folder, 'revision.md'),
        ).createSync(recursive: true);
      }
      expect(stepFoldersHolding(root.path, 'x.cla', phase: 3), [
        'phase3_detailed_specifications/04_Implement Answers',
      ]);
      expect(stepFoldersHolding(root.path, 'x.cla'), isEmpty);
    });

    test(
      'SS-2.3 the command writes the matrix and prints its summary',
      () async {
        final docs = Directory(p.join(root.path, 'documents'))..createSync();
        File(
          _meridian,
        ).copySync(p.join(docs.path, 'meridian.sbp.tomspecs.yaml'));
        final step = Directory(
          p.join(root.path, 'phase2_solution_blueprint', '01_Initial Version'),
        )..createSync(recursive: true);
        File(
          _meridian,
        ).copySync(p.join(step.path, 'meridian.sbp.tomspecs.yaml'));
        gateReport('G2_1.gate.yaml', 'G2', '2099-01-01T00:00:00Z', 'pass');

        final report = buildSpecStatus(root.path);
        final d = report.documents.single;
        expect([d.rootId, d.phase, d.decoded], ['SBP', 2, isTrue]);
        expect(d.lastRound, 'phase2_solution_blueprint/01_Initial Version');
        expect(d.gate!.label, 'pass 2099-01-01 (1/2)');

        final out = StringBuffer();
        final err = StringBuffer();
        expect(await runSpecStatus([root.path], out: out, err: err), 0);
        final written = File(p.join(root.path, 'quality', 'status.md'));
        final markdown = written.readAsStringSync();
        expect(markdown, report.toMarkdown());
        expect(markdown, contains('## Phase 2'));
        expect(
          markdown,
          contains(
            '| Document | Status | Draft | Review | Verify | Accepted | Notes |',
          ),
        );
        expect(
          markdown,
          contains('[SBP](../documents/meridian.sbp.tomspecs.yaml)'),
        );
        expect(
          markdown,
          contains('(../phase2_solution_blueprint/01_Initial%20Version)'),
        );
        expect(
          out.toString(),
          startsWith('written   ${written.path}\nPhase 2: '),
        );

        final summary = StringBuffer();
        expect(await runSpecStatus([root.path, '--summary'], out: summary), 0);
        expect(summary.toString(), '${report.summaryLines().join('\n')}\n');
        expect(summary.toString(), contains('gates: G2 pass 2099-01-01 (1/2)'));
      },
    );

    test('SS-2.4 usage errors', () async {
      final err = StringBuffer();
      expect(await runSpecStatus([], err: err), 2);
      expect(err.toString(), contains('give one spec root'));
      final none = StringBuffer();
      expect(await runSpecStatus([root.path], err: none), 2);
      expect(none.toString(), contains('holds no *.tomspecs.yaml'));
    });
  });
}
