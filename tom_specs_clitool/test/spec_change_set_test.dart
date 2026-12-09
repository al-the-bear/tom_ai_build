/// `tomspecs :spec-change-set` (`lib/src/spec_release_cli.dart`): change
/// items written and removed in a release's `PRM`. The release document is
/// the conformance corpus's release tier's (a minor release in work whose
/// items stand in every status) with its Blueprint, written with the
/// installed model.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart'
    show specDocumentRevision;
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _prmRoot = 'D14ProductReleaseManagement';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

SpecDocument _decode(String path, String root) => SpecDocumentYaml.decode(
  File(path).readAsStringSync(),
  _tree(root),
).document;

String _yaml(SpecDocument doc, String root) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree(root),
  modelVersion: somSpecModel.modelVersionString,
);

void main() {
  late Directory tmp;
  late String prmFile, sbpFile;

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecChangeSet(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  SpecChangeItem item(String id) => SpecRelease.read(
    SpecDocumentSet(somSpecModel, {'prm': _decode(prmFile, _prmRoot)}),
  )!.changeItems.firstWhere((i) => i.id == id);

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_change_set_');
    prmFile = p.join(tmp.path, 'tom_uam.prm.tomspecs.yaml');
    sbpFile = p.join(tmp.path, 'tom_uam.sbp.tomspecs.yaml');
    File(prmFile).writeAsStringSync(
      _yaml(
        _decode('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot),
        _prmRoot,
      ),
    );
    // The Tom UAM requirements cut, with two features and two stages.
    final cut =
        jsonDecode(
              File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final sbp = SpecDocument()..loadJson(cut['blueprint'] as Map);
    const plan = 'SBP/deliveryTransitionAndRollout/systemStagePlan';
    for (final (list, ids) in [
      (
        '$plan/featurePrioritization/featurePriorityRegister/FPE-ITEM-LST',
        ['FPE-ITEM-1', 'FPE-ITEM-2'],
      ),
      ('$plan/STAGE-STAG-LST', ['STAGE-STAG-1', 'STAGE-STAG-2']),
    ]) {
      for (final id in ids) {
        sbp.setHeadline(sbp.addListItem(list, sectionId: id), id);
      }
    }
    File(sbpFile).writeAsStringSync(_yaml(sbp, _sbpRoot));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('--add with the Blueprint: written with its rendition, no change '
      'marks, every field read back, the new revision answered', () async {
    final before = File(prmFile).readAsStringSync();
    final (code, text, err) = await run([
      '--prm',
      prmFile,
      '--blueprint',
      sbpFile,
      '--add',
      'tom_uam/exp2_x-export-audit',
      '--category',
      'C',
      '--title',
      'Export audit',
      '--source',
      'stage',
      '--link',
      'FPE-ITEM-2',
      '--link',
      'FRE-REQU-TENANT-LIFECYCLE',
      '--link',
      'STAGE-STAG-2',
      '--expected-revision',
      specDocumentRevision(before),
      '--json',
    ]);
    expect(code, 0, reason: '$text$err');
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect(json['applied'], isTrue);
    expect(json['featureCheck'], 'run');
    expect((json['ops'] as List).single['item'], 'CHI-ITEM-7');
    expect(json['revision'], specDocumentRevision(before));
    expect(
      json['newRevision'],
      specDocumentRevision(File(prmFile).readAsStringSync()),
    );
    expect(json['written'], [prmFile, prmFile.replaceFirst('.yaml', '.md')]);
    expect(File(prmFile.replaceFirst('.yaml', '.md')).existsSync(), isTrue);
    final i = item('CHI-ITEM-7');
    expect(
      [
        i.title,
        i.category,
        i.todo,
        i.source,
        i.features,
        i.requirements,
        i.stages,
        i.status,
      ],
      [
        'Export audit',
        'cFeature',
        'tom_uam/exp2_x-export-audit',
        'stage',
        ['FPE-ITEM-2'],
        ['FRE-REQU-TENANT-LIFECYCLE'],
        ['STAGE-STAG-2'],
        'proposed',
      ],
    );
    expect(File(prmFile).readAsStringSync(), isNot(contains('changes=')));
    expect(_decode(prmFile, _prmRoot).changesPaths, isEmpty);
    // No scratch copy left beside the document.
    expect(
      tmp
          .listSync()
          .map((f) => p.basename(f.path))
          .where((n) => n.startsWith('.')),
      isEmpty,
    );
  });

  test('--ops: take, remove, drop and move in order; --stage-folder keeps '
      'its copy', () async {
    final ops = p.join(tmp.path, 'ops.yaml');
    File(ops).writeAsStringSync('''
- {op: take, item: CHI-ITEM-6}
- {op: remove, item: CHI-ITEM-3}
- {op: drop, item: CHI-ITEM-1, reason: Out of scope.}
- {op: move, item: CHI-ITEM-2, to: 1.2.0, reason: Its test waits.}
''');
    final stage = p.join(tmp.path, 'stage');
    final (code, text, err) = await run([
      '--prm',
      prmFile,
      '--ops',
      ops,
      '--stage-folder',
      stage,
      '--json',
    ]);
    expect(code, 0, reason: '$text$err');
    final json = jsonDecode(text) as Map<String, dynamic>;
    expect(
      [for (final o in json['ops'] as List) o['status']],
      ['taken', 'removed', 'dropped', 'moved'],
    );
    expect(json['featureCheck'], 'notRun');
    expect(item('CHI-ITEM-6').status, 'taken');
    expect(item('CHI-ITEM-2').statusReason, 'to 1.2.0: Its test waits.');
    expect(
      File(p.join(stage, p.basename(prmFile))).readAsStringSync(),
      File(prmFile).readAsStringSync(),
    );
  });

  test(
    'a JSON --ops file; a refused operation writes nothing, exit 1',
    () async {
      final ops = p.join(tmp.path, 'ops.json');
      File(ops).writeAsStringSync(
        jsonEncode([
          {'op': 'add', 'todo': 'q/a', 'category': 'D', 'title': 'A'},
          {'op': 'remove', 'item': 'CHI-ITEM-1'},
        ]),
      );
      final before = File(prmFile).readAsStringSync();
      final (code, text, _) = await run([
        '--prm',
        prmFile,
        '--ops',
        ops,
        '--json',
      ]);
      expect(code, 1);
      final json = jsonDecode(text) as Map<String, dynamic>;
      expect(json['applied'], isFalse);
      expect(
        ((json['ops'] as List)[1]['refused'] as Map)['code'],
        'wrongStatus',
      );
      expect(json['written'], isEmpty);
      expect(File(prmFile).readAsStringSync(), before);
    },
  );

  test(
    'the shorthands take, remove, drop and move; --dry-run writes nothing',
    () async {
      final before = File(prmFile).readAsStringSync();
      final (code, text, _) = await run([
        '--prm',
        prmFile,
        '--take',
        'CHI-ITEM-6',
        '--dry-run',
      ]);
      expect(code, 0);
      expect(text, contains('take CHI-ITEM-6: taken'));
      expect(text, contains('dry run, nothing written'));
      expect(File(prmFile).readAsStringSync(), before);
      expect((await run(['--prm', prmFile, '--remove', 'CHI-ITEM-6'])).$1, 0);
      expect(
        (await run([
          '--prm',
          prmFile,
          '--drop',
          'CHI-ITEM-1',
          '--reason',
          'No.',
        ])).$1,
        0,
      );
      expect(
        (await run([
          '--prm',
          prmFile,
          '--move',
          'CHI-ITEM-5',
          '--to',
          '1.3.0',
          '--reason',
          'Later.',
        ])).$1,
        0,
      );
      expect(item('CHI-ITEM-1').status, 'dropped');
      expect(item('CHI-ITEM-5').statusReason, 'to 1.3.0: Later.');
    },
  );

  test('refusals: a stale revision, a document without a release, ops that '
      'do not read, and the usage errors', () async {
    final (c1, t1, _) = await run([
      '--prm',
      prmFile,
      '--take',
      'CHI-ITEM-6',
      '--expected-revision',
      'stale',
      '--json',
    ]);
    expect(c1, 2);
    expect(
      ((jsonDecode(t1) as Map)['refused'] as Map)['code'],
      'revisionConflict',
    );
    final (c2, t2, _) = await run([
      '--prm',
      sbpFile,
      '--take',
      'CHI-ITEM-6',
      '--json',
    ]);
    expect(c2, 2);
    expect(((jsonDecode(t2) as Map)['refused'] as Map)['code'], 'prmInvalid');
    final bad = p.join(tmp.path, 'bad.yaml');
    File(bad).writeAsStringSync('op: add\n');
    final (c3, t3, _) = await run(['--prm', prmFile, '--ops', bad, '--json']);
    expect(c3, 2);
    expect(((jsonDecode(t3) as Map)['refused'] as Map)['code'], 'opsInvalid');
    expect((await run(['--prm', prmFile])).$1, 2);
    expect(
      (await run([
        '--prm',
        prmFile,
        '--take',
        'CHI-ITEM-6',
        '--remove',
        'CHI-ITEM-3',
      ])).$1,
      2,
    );
    expect((await run(['--take', 'CHI-ITEM-6'])).$1, 2);
  });
}
