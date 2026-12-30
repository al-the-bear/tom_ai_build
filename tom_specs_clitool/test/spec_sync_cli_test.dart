import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_sync_cli.dart';

/// The cut of Tom UAM's requirements the conformance corpus holds: its
/// Blueprint and its Requirements Specification, as documents. The texts that
/// name sections the cut leaves out (a requirement's sources, its test cases
/// and screens, its references to entities, screens, documents, use cases and processes) are
/// emptied in both documents alike, so the set agrees and names nothing
/// outside itself (`danglingProseReference`, `crossProseReferenceDangling`,
/// `crossReferenceDangling`).
Map<String, SpecDocument> _cut() {
  final cut = jsonDecode(
    File(
      '${Directory.current.path}/../tom_som_conformance/corpus/'
      'uam_requirements_cut.json',
    ).readAsStringSync(),
  ) as Map<String, dynamic>;
  final docs = {
    'SBP': SpecDocument()..loadJson(cut['blueprint'] as Map),
    'RSP': SpecDocument()..loadJson(cut['rsp'] as Map),
  };
  for (final d in docs.values) {
    for (final path in d.contentPaths.toList()) {
      if (path.endsWith('/testCases/content') ||
          path.endsWith('/uiSpecification/content')) {
        d.setContent(path, '');
      }
    }
    for (final path in d.formPaths.toList()) {
      if (path.endsWith('/FRES')) d.setFormField(path, 'source', '');
      // The references into registries the cut leaves out (entities,
      // screens, documents): `crossReferenceDangling`.
      if (path.endsWith('/RETRAR')) {
        for (final f in const [
          'relatedDataEntities',
          'relatedScreens',
          'relatedDocuments',
        ]) {
          d.setFormField(path, f, '');
        }
      }
      if (path.endsWith('/DAENRE-RELA-REF')) d.setFormField(path, 'ref', '');
      if (path.endsWith('/RT-TRAC')) {
        d.setFormField(path, 'relatedUseCases', '');
        d.setFormField(path, 'relatedProcesses', '');
      }
    }
  }
  return docs;
}

String _yaml(SpecDocument doc, String rootType) => SpecDocumentYaml.encode(
  document: doc,
  tree: buildSomMetaTree(somSpecModel, rootType: rootType),
  modelVersion: somSpecModel.modelVersionString,
);

SpecDocument _read(String path, String rootType) => SpecDocumentYaml.decode(
  File(path).readAsStringSync(),
  buildSomMetaTree(somSpecModel, rootType: rootType),
).document;

/// The changed lines of [after] against [before], as hunks: each hunk the
/// lines removed and added between two runs of equal lines. A greedy line
/// diff: an unequal line of [before] that [after] holds again within a short
/// window starts the next equal run, else it was removed.
List<List<String>> _hunks(List<String> before, List<String> after) {
  const window = 400;
  final hunks = <List<String>>[];
  var hunk = <String>[];
  var i = 0, j = 0;
  void close() {
    if (hunk.isNotEmpty) hunks.add(hunk);
    hunk = <String>[];
  }

  while (i < before.length || j < after.length) {
    if (i < before.length && j < after.length && before[i] == after[j]) {
      close();
      i++;
      j++;
      continue;
    }
    final at = i < before.length ? after.indexOf(before[i], j) : -1;
    if (at >= 0 && at - j <= window) {
      hunk.addAll(after.sublist(j, at));
      j = at;
    } else if (i < before.length) {
      hunk.add(before[i++]);
    } else {
      hunk.add(after[j++]);
    }
  }
  close();
  return hunks;
}

const _status = 'RSP/functionalRequirements/FRE-REQU-LST-1/content';
const _bpStatus =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST-1/content';

void main() {
  late Directory dir;
  late String sbp, rsp;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('spec_sync_');
    final cut = _cut();
    // The cut's own derived places written, as documents of record hold
    // them: a pending deriveFields is a finding of the set (sauvoc7).
    for (final d in cut.values) {
      deriveFields(somSpecModel, d, marked: false);
    }
    sbp = '${dir.path}/tom_uam.sbp.tomspecs.yaml';
    rsp = '${dir.path}/tom_uam.rsp.tomspecs.yaml';
    File(sbp).writeAsStringSync(_yaml(cut['SBP']!, 'D00SolutionBlueprint'));
    File(rsp)
        .writeAsStringSync(_yaml(cut['RSP']!, 'D04RequirementsSpecification'));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  /// The RSP's first requirement set to [status] (the Blueprint's is
  /// `approved`).
  void driftStatus(String status) {
    final doc = _read(rsp, 'D04RequirementsSpecification')
      ..setFormField(_status, 'status', status);
    File(rsp).writeAsStringSync(_yaml(doc, 'D04RequirementsSpecification'));
  }

  Future<(int, String, String)> run(
    Future<int> Function(List<String>, {StringSink? out, StringSink? err}) f,
    List<String> args,
  ) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await f(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  group(':spec-sync-report', () {
    test('a set that agrees exits 0 and writes nothing', () async {
      final before = File(sbp).readAsStringSync();
      final (code, out, _) = await run(runSpecSyncReport, [sbp, rsp]);
      expect(code, 0, reason: out);
      expect(out, contains('clean'));
      expect(File(sbp).readAsStringSync(), before);
      expect(dir.listSync().length, 2);
    });

    test('a finding exits 1; --json prints the report', () async {
      driftStatus('proposed');
      final (code, out, _) = await run(runSpecSyncReport, [sbp, rsp, '--json']);
      expect(code, 1);
      final json = jsonDecode(out) as Map<String, dynamic>;
      expect(json['clean'], isFalse);
      expect([
        for (final f in json['findings'] as List) f['code'],
      ], contains('sharedValueDiffers'));
      // Every finding, and every document finding, carries its message.
      final drift = (json['findings'] as List).firstWhere(
        (f) => f['code'] == 'sharedValueDiffers',
      );
      expect(drift['message'], contains('status'));
      for (final f in json['findings'] as List) {
        expect(f['message'], isA<String>());
        expect(f['message'], isNotEmpty);
      }
      for (final e in json['documentFindings'] as List) {
        for (final f in (e as List)[1] as List) {
          expect(f['message'], isNotEmpty);
        }
      }
    });

    test('--pairs scopes the report', () async {
      driftStatus('proposed');
      final (code, _, _) = await run(runSpecSyncReport, [
        sbp,
        rsp,
        '--pairs',
        'TR1',
      ]);
      expect(code, 0);
    });

    test('a refused set exits 2', () async {
      final copy = '${dir.path}/other.rsp.tomspecs.yaml';
      File(rsp).copySync(copy);
      final (code, out, err) = await run(runSpecSyncReport, [
        sbp,
        rsp,
        copy,
        '--json',
      ]);
      expect(code, 2);
      expect(err, contains('refused'));
      expect((jsonDecode(out) as Map)['refused'], isNotNull);
    });

    test('--help shows the usage and exits 0', () async {
      final (code, out, _) = await run(runSpecSyncReport, ['--help']);
      expect(code, 0);
      expect(out, contains('Usage: tomspecs :spec-sync-report'));
      expect(out, contains('--pairs'));
      expect(out, contains('--at-gate'));
    });

    group('a set holding a release document', () {
      late String prm;
      setUp(() {
        // The release document sample (a minor release in work) beside the
        // cut of the Blueprint: its references into the cut do not all
        // resolve, so the release checks report them.
        prm = '${dir.path}/tom_uam.prm.tomspecs.yaml';
        File(
          '${Directory.current.path}/../tom_som_conformance/samples/'
          'tom_uam_release.prm.tomspecs.yaml',
        ).copySync(prm);
      });

      test('lists the release findings with the set\'s and exits 1', () async {
        final (code, out, _) = await run(runSpecSyncReport, [sbp, rsp, prm]);
        expect(code, 1, reason: out);
        expect(out, contains('RELEASE FINDING  prmReference PRM/'));
        expect(out, contains('not clean'));
      });

      test('--json: releaseFindings, their codes in countsByCode', () async {
        final (code, out, _) = await run(runSpecSyncReport, [
          sbp,
          rsp,
          prm,
          '--json',
        ]);
        expect(code, 1);
        final json = jsonDecode(out) as Map<String, dynamic>;
        final findings = (json['releaseFindings'] as List)
            .cast<Map<String, dynamic>>();
        expect(findings, isNotEmpty);
        for (final f in findings) {
          expect(f['document'], 'tom_uam.prm.tomspecs.yaml');
          expect(f['message'], isNotEmpty);
        }
        final counts = {
          for (final e in (json['countsByCode'] as List).cast<List>())
            e[0] as String: e[1] as int,
        };
        expect(
          counts['prmReference'],
          findings.where((f) => f['code'] == 'prmReference').length,
        );
        expect(json['clean'], isFalse);
      });

      test('--at-gate makes a missing defect detail a finding', () async {
        final doc = _read(prm, 'D14ProductReleaseManagement')
          ..setFormField(
            'PRM/CHI-ITEM-LST-2/defectDetail/content',
            'escapeNote',
            '',
          );
        File(prm).writeAsStringSync(_yaml(doc, 'D14ProductReleaseManagement'));
        List<Map<String, dynamic>> defects(String out) => [
          for (final f
              in ((jsonDecode(out) as Map)['releaseFindings'] as List)
                  .cast<Map<String, dynamic>>())
            if (f['code'] == 'prmDefectDetail') f,
        ];
        final (_, before, _) = await run(runSpecSyncReport, [
          sbp,
          prm,
          '--json',
        ]);
        expect(defects(before).single['severity'], 'info');
        final (_, at, _) = await run(runSpecSyncReport, [
          sbp,
          prm,
          '--json',
          '--at-gate',
        ]);
        expect(defects(at).single['severity'], 'finding');
      });

      test('a set without one reports no release findings', () async {
        final (_, out, _) = await run(runSpecSyncReport, [sbp, rsp, '--json']);
        expect((jsonDecode(out) as Map)['releaseFindings'], isEmpty);
      });
    });
  });

  group(':spec-backfill', () {
    test('writes the Blueprint and its rendition; a second run writes '
        'nothing', () async {
      driftStatus('proposed');
      final (code, out, _) = await run(runSpecBackfill, [sbp, rsp]);
      expect(code, 0, reason: out);
      expect(out, contains('wrote $sbp'));
      expect(
        _read(sbp, 'D00SolutionBlueprint').formField(_bpStatus, 'status'),
        'proposed',
      );
      final md = File(sbp.replaceFirst(RegExp(r'\.yaml$'), '.md'));
      expect(md.existsSync(), isTrue);
      expect(md.readAsStringSync(), startsWith('<!-- docspec:'));
      final after = File(sbp).readAsStringSync();
      final (code2, out2, _) = await run(runSpecBackfill, [sbp, rsp]);
      expect(code2, 0);
      expect(out2, contains('nothing to write'));
      expect(File(sbp).readAsStringSync(), after);
      expect(dir.listSync().where((e) => e.path.contains('.stage')), isEmpty);
    });

    test('--dry-run writes nothing; --json prints the result', () async {
      driftStatus('proposed');
      final before = File(sbp).readAsStringSync();
      final (code, out, _) = await run(runSpecBackfill, [
        sbp,
        rsp,
        '--dry-run',
        '--json',
      ]);
      expect(code, 0);
      expect((jsonDecode(out) as Map)['changes'], isNotEmpty);
      expect(File(sbp).readAsStringSync(), before);
    });

    test('a staged write leaves the document of record untouched until the '
        'stage is complete', () async {
      driftStatus('proposed');
      final stage = '${dir.path}/03_Step';
      final before = File(sbp).readAsStringSync();
      String? stagedText, recordAtStage;
      final o = StringBuffer();
      final code = await runSpecBackfill(
        [sbp, rsp, '--stage-folder', stage],
        out: o,
        onStaged: (staged, record) {
          stagedText = File(staged).readAsStringSync();
          recordAtStage = File(record).readAsStringSync();
          // The stage is complete: the YAML and its rendition, no temp file.
          expect(File('$stage/tom_uam.sbp.tomspecs.md').existsSync(), isTrue);
          expect(
            Directory(stage).listSync().where((e) => e.path.endsWith('.tmp')),
            isEmpty,
          );
        },
      );
      expect(code, 0, reason: '$o');
      expect(recordAtStage, before);
      expect(stagedText, isNot(before));
      expect(File(sbp).readAsStringSync(), stagedText);
      // The step folder's copy is the rendition of record, its links to the
      // RSP, which the step folder does not hold, relinked to the record's
      // folder (uamsau11).
      final recordMd = File('${dir.path}/tom_uam.sbp.tomspecs.md')
          .readAsStringSync();
      expect(recordMd, contains('](tom_uam.rsp.tomspecs.md#'));
      expect(
        File('$stage/tom_uam.sbp.tomspecs.md').readAsStringSync(),
        recordMd.replaceAll(
          '](tom_uam.rsp.tomspecs.md#',
          '](../tom_uam.rsp.tomspecs.md#',
        ),
      );
      // The stage carries the backfill's revision entry.
      expect(stagedText, contains('RVENT'));
    });

    test('a set holding a mark is refused with 2', () async {
      final doc = _read(rsp, 'D04RequirementsSpecification')
        ..setFormField(_status, 'status', '{~~approved~>proposed~~}');
      File(rsp).writeAsStringSync(_yaml(doc, 'D04RequirementsSpecification'));
      final before = File(sbp).readAsStringSync();
      final (code, out, _) = await run(runSpecBackfill, [sbp, rsp, '--json']);
      expect(code, 2);
      expect(
        ((jsonDecode(out) as Map)['refused'] as Map)['code'],
        'setHasMarks',
      );
      expect(File(sbp).readAsStringSync(), before);
    });
  });

  group(':spec-prefill', () {
    test('creates the Phase 3 document from the Blueprint; a second run '
        'writes nothing', () async {
      final target = '${dir.path}/new.rsp.tomspecs.yaml';
      File(rsp).deleteSync();
      final (code, out, _) = await run(runSpecPrefill, [
        sbp,
        '--root',
        'RSP',
        '--target',
        target,
      ]);
      expect(code, anyOf(0, 1), reason: out);
      expect(out, contains('FILLED   FR'));
      final doc = _read(target, 'D04RequirementsSpecification');
      expect(doc.formField(_status, 'status'), 'approved');
      expect(File('${dir.path}/new.rsp.tomspecs.md').existsSync(), isTrue);
      final after = File(target).readAsStringSync();
      final (_, out2, _) = await run(runSpecPrefill, [
        sbp,
        '--root',
        'RSP',
        '--target',
        target,
      ]);
      expect(out2, contains('nothing to write'));
      expect(File(target).readAsStringSync(), after);
    });

    test('without --root, and a target of another root, exit 2', () async {
      expect((await run(runSpecPrefill, [sbp])).$1, 2);
      final (code, _, err) = await run(runSpecPrefill, [
        sbp,
        '--root',
        'ISC',
        '--target',
        rsp,
      ]);
      expect(code, 2);
      expect(err, contains('refused'));
    });
  });

  group(':spec-derive-fields', () {
    test('--dry-run lists the changes and writes nothing; a write takes '
        'them', () async {
      final doc = _read(rsp, 'D04RequirementsSpecification');
      final derived = deriveFields(
        somSpecModel,
        doc,
        dryRun: true,
      ).changes.isNotEmpty;
      final before = File(rsp).readAsStringSync();
      final (code, out, _) = await run(runSpecDeriveFields, [
        rsp,
        '--dry-run',
        '--json',
      ]);
      expect(code, anyOf(0, 1));
      expect(((jsonDecode(out) as Map)['changes'] as List).isNotEmpty, derived);
      expect(File(rsp).readAsStringSync(), before);
      final (_, out2, _) = await run(runSpecDeriveFields, [rsp, '--unmarked']);
      if (derived) {
        expect(out2, contains('wrote $rsp'));
        final (_, out3, _) = await run(runSpecDeriveFields, [
          rsp,
          '--unmarked',
        ]);
        expect(out3, contains('nothing to write'));
      } else {
        expect(out2, contains('nothing to write'));
      }
    });

    test('more than one document is a usage error', () async {
      expect((await run(runSpecDeriveFields, [sbp, rsp])).$1, 2);
    });

    test('a marked write keeps the file\'s own layout: only the derived '
        'places change', () async {
      // The cut as taken from Tom UAM, its `conflictsWith` not derived yet:
      // the places this derivation writes.
      File(rsp).writeAsStringSync(
        _yaml(_cut()['RSP']!, 'D04RequirementsSpecification'),
      );
      // The file as another writer laid it out: references as flow scalars,
      // a form's fields out of the model's order.
      final flowRef = RegExp(
        r'^( +ref: )\|2-\n +([A-Z0-9-]+)$',
        multiLine: true,
      );
      var text = File(rsp)
          .readAsStringSync()
          .replaceAllMapped(flowRef, (m) => '${m[1]}${m[2]}');
      const fields =
          '            requirementType: |2-\n'
          '              Workflow\n'
          '            category: |2-\n'
          '              Platform and tenancy\n';
      expect(text, contains(fields));
      text = text.replaceFirst(
        fields,
        '            category: |2-\n'
        '              Platform and tenancy\n'
        '            requirementType: |2-\n'
        '              Workflow\n',
      );
      // Stamped with an older model version, which a derivation keeps.
      final stamp = 'modelVersion: "${somSpecModel.modelVersionString}"';
      expect(text, contains(stamp));
      text = text.replaceFirst(stamp, 'modelVersion: "1.8"');
      File(rsp).writeAsStringSync(text);
      final flowRefs = RegExp(r'^ +ref: [A-Z]', multiLine: true);
      final before = text.split('\n');
      expect(flowRefs.allMatches(text), isNotEmpty);

      final (code, out, _) = await run(runSpecDeriveFields, [
        rsp,
        '--author',
        'agent_test',
      ]);
      expect(code, anyOf(0, 1));
      expect(out, contains('wrote $rsp'));
      final after = File(rsp).readAsStringSync().split('\n');

      // The lines a derivation changed, as hunks: every hunk holds a mark,
      // so no line outside a derived place moved or was rewritten.
      final hunks = _hunks(before, after);
      expect(hunks, isNotEmpty);
      for (final hunk in hunks) {
        expect(
          hunk.any(
            (l) => l.contains('{++') || l.contains('{--') || l.contains('{~~'),
          ),
          isTrue,
          reason: 'a change outside a derived place:\n${hunk.join('\n')}',
        );
      }
      // And the derivation did not rewrite the document as a whole.
      expect(hunks.expand((h) => h).length, lessThan(before.length ~/ 10));
      // The model version stamp is the file's own.
      expect(after, contains('modelVersion: "1.8"'));
    });

    test('a document stamped newer than this model is refused, not '
        'restamped (SOM §4.2, somWriteStamp)', () async {
      File(rsp).writeAsStringSync(
        _yaml(_cut()['RSP']!, 'D04RequirementsSpecification'),
      );
      final [major, minor] = somSpecModel.modelVersionString
          .split('.')
          .map(int.parse)
          .toList();
      final newer = '$major.${minor + 1}';
      final text = File(rsp).readAsStringSync().replaceFirst(
        'modelVersion: "${somSpecModel.modelVersionString}"',
        'modelVersion: "$newer"',
      );
      File(rsp).writeAsStringSync(text);

      final (code, out, err) = await run(runSpecDeriveFields, [
        rsp,
        '--author',
        'agent_test',
        '--json',
      ]);
      expect(code, 2, reason: '$out\n$err');
      final refused = (jsonDecode(out) as Map)['refused'] as Map;
      expect(refused['code'], 'notEditable');
      expect(refused['stamp'], newer);
      expect(File(rsp).readAsStringSync(), text);
    });
  });

  group('in a release (--prm, --change-items, --allow-released)', () {
    late String prm;
    const at = '2026-12-05T10:00+01:00';

    /// The corpus's release document, [edit]ed, written beside the set.
    void writePrm([String Function(String)? edit]) {
      final text = File(
        '${Directory.current.path}/../tom_som_conformance/corpus/release/'
        'release.prm.tomspecs.yaml',
      ).readAsStringSync();
      File(prm).writeAsStringSync(edit == null ? text : edit(text));
    }

    setUp(() {
      prm = '${dir.path}/release.prm.tomspecs.yaml';
      writePrm();
      // The RSP as taken from Tom UAM, its derived places not written yet.
      File(rsp).writeAsStringSync(
        _yaml(_cut()['RSP']!, 'D04RequirementsSpecification'),
      );
    });

    List<String> release([String items = 'CHI-ITEM-1']) => [
      '--prm',
      prm,
      '--change-items',
      items,
    ];

    test(':spec-derive-fields writes release change marks naming the '
        'items, never review marks; a second run writes nothing', () async {
      final (code, out, err) = await run(runSpecDeriveFields, [
        rsp,
        ...release(),
        '--author',
        'agent_test',
        '--at',
        at,
      ]);
      expect(code, anyOf(0, 1), reason: err);
      expect(out, contains('wrote $rsp'));
      final doc = _read(rsp, 'D04RequirementsSpecification');
      final marks = SpecReviewAnnotations(doc).listMarks();
      expect(marks, isNotEmpty);
      for (final m in marks) {
        expect(m.releaseChange, isTrue, reason: m.markup);
        expect(m.changeItems, ['CHI-ITEM-1']);
        expect(m.authors, ['agent_test']);
      }
      expect(
        {for (final m in marks) specChangeSectionOf(m.path)}
            .every((s) => doc.changes(s)?.contains('CHI-ITEM-1') ?? false),
        isTrue,
      );
      final (_, again, _) = await run(runSpecDeriveFields, [
        rsp,
        ...release(),
        '--at',
        at,
      ]);
      expect(again, contains('nothing to write'));
    });

    test(':spec-rename-id marks the values naming the id; the renamed '
        'element gets the items', () async {
      final (code, _, err) = await run(runSpecRenameId, [
        sbp,
        rsp,
        '--from',
        'FRE-REQU-TENANT-FEATURES',
        '--to',
        'FRE-REQU-TENANT-FEATURE-SET',
        ...release('CHI-ITEM-2,1.0.1:CHI-ITEM-4'),
      ]);
      expect(code, 0, reason: err);
      final doc = _read(sbp, 'D00SolutionBlueprint');
      final fr =
          'SBP/introductionAndScope/requirements/functionalRequirements/'
          'FRE-REQU-LST';
      final item = doc
          .listItems(fr)
          .firstWhere(
            (i) => doc.itemSectionId(i) == 'FRE-REQU-TENANT-FEATURE-SET',
          );
      expect(doc.changes(item), ['CHI-ITEM-2', '1.0.1:CHI-ITEM-4']);
      for (final m in SpecReviewAnnotations(doc).listMarks()) {
        expect(m.changeItems, ['CHI-ITEM-2', '1.0.1:CHI-ITEM-4']);
      }
    });

    test(':spec-backfill writes the Phase 3 value as a release change '
        'mark; the set\'s release change marks do not refuse it', () async {
      // The RSP as the set holds it, derived; its status drifted.
      File(rsp).writeAsStringSync(
        _yaml(
          deriveFields(somSpecModel, _cut()['RSP']!, marked: false).document,
          'D04RequirementsSpecification',
        ),
      );
      driftStatus('proposed');
      final (code, out, err) = await run(runSpecBackfill, [
        sbp,
        rsp,
        ...release(),
      ]);
      expect(code, anyOf(0, 1), reason: '$out\n$err');
      expect(out, contains('wrote $sbp'));
      final status = _read(
        sbp,
        'D00SolutionBlueprint',
      ).formField(_bpStatus, 'status');
      expect(
        status,
        matches(
          RegExp(r'^\{~~ approved ~> proposed ~~\}\{@[^}]+\}\{#CHI-ITEM-1\}$'),
        ),
      );
      // A second run reads the release's text: nothing left to carry.
      final (code2, out2, err2) = await run(runSpecBackfill, [
        sbp,
        rsp,
        ...release(),
      ]);
      expect(code2, anyOf(0, 1), reason: err2);
      expect(out2, contains('nothing to write'));
    });

    test(
      'a released release is refused; --allow-released writes plain',
      () async {
        writePrm((t) => t.replaceFirst('inWork', 'released'));
        final before = File(rsp).readAsStringSync();
        final (code, out, _) = await run(runSpecDeriveFields, [
          rsp,
          ...release(),
          '--json',
        ]);
        expect(code, 2);
        expect(
          ((jsonDecode(out) as Map)['refused'] as Map)['code'],
          'releasedFolder',
        );
        expect(File(rsp).readAsStringSync(), before);
        final (code2, _, err2) = await run(runSpecDeriveFields, [
          rsp,
          ...release(),
          '--allow-released',
          '--unmarked',
        ]);
        expect(code2, anyOf(0, 1), reason: err2);
        expect(File(rsp).readAsStringSync(), isNot(contains('{#')));
      },
    );

    test('a marking release without --change-items is refused; '
        '--change-items without --prm is a usage error', () async {
      final (code, out, _) = await run(runSpecDeriveFields, [
        rsp,
        '--prm',
        prm,
        '--json',
      ]);
      expect(code, 2);
      expect(
        ((jsonDecode(out) as Map)['refused'] as Map)['code'],
        'noActiveChangeItems',
      );
      final (bad, _, _) = await run(runSpecDeriveFields, [
        rsp,
        ...release('CI-3'),
        '--json',
      ]);
      expect(bad, 2);
      final (usage, _, err) = await run(runSpecDeriveFields, [
        rsp,
        '--change-items',
        'CHI-ITEM-1',
      ]);
      expect(usage, 2);
      expect(err, contains('--change-items needs --prm'));
    });

    test('the initial development writes plain, as without --prm', () async {
      writePrm(
        (t) => t.replaceFirstMapped(
          RegExp(r'(kind: \|2-\n\s+)minor'),
          (m) => '${m[1]}initial',
        ),
      );
      final (code, _, err) = await run(runSpecDeriveFields, [
        rsp,
        ...release(),
        '--unmarked',
      ]);
      expect(code, anyOf(0, 1), reason: err);
      final text = File(rsp).readAsStringSync();
      expect(text, isNot(contains('{#')));
      expect(text, isNot(contains('changes:')));
    });
  });

  group(':spec-rename-id', () {
    test('renames an id in every document; --dry-run writes nothing', () async {
      final args = [
        sbp,
        rsp,
        '--from',
        'FRE-REQU-TENANT-FEATURES',
        '--to',
        'FRE-REQU-TENANT-FEATURE-SET',
      ];
      final before = File(rsp).readAsStringSync();
      final (dry, _, _) = await run(runSpecRenameId, [...args, '--dry-run']);
      expect(dry, 0);
      expect(File(rsp).readAsStringSync(), before);
      final (code, out, _) = await run(runSpecRenameId, [...args, '--json']);
      expect(code, 0);
      final docs = {
        for (final c in (jsonDecode(out) as Map)['changes'] as List)
          c['document'],
      };
      expect(docs, {'tom_uam.sbp.tomspecs.yaml', 'tom_uam.rsp.tomspecs.yaml'});
      for (final f in [sbp, rsp]) {
        expect(
          File(f).readAsStringSync(),
          contains('FRE-REQU-TENANT-FEATURE-SET'),
        );
        expect(
          File(f).readAsStringSync(),
          isNot(contains('FRE-REQU-TENANT-FEATURES\n')),
        );
      }
    });

    test('a rename onto an id that exists is refused with 2', () async {
      final before = File(rsp).readAsStringSync();
      final (code, out, _) = await run(runSpecRenameId, [
        sbp,
        rsp,
        '--from',
        'FRE-REQU-TENANT-FEATURES',
        '--to',
        'FRE-REQU-TENANT-LIFECYCLE',
        '--json',
      ]);
      expect(code, 2);
      expect(((jsonDecode(out) as Map)['refused'] as Map)['code'], 'exists');
      expect(File(rsp).readAsStringSync(), before);
    });

    test('without --from or --to, exit 2', () async {
      expect((await run(runSpecRenameId, [sbp, '--from', 'X'])).$1, 2);
    });
  });
}
