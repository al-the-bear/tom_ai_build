/// `tomspecs :spec-impact-set` (`lib/src/spec_release_cli.dart`): a release's
/// impact set (RC-T4) from the impact walk of its documents
/// (`:spec-impact-walk --documents`) and the change analyst's verdicts per
/// subtree. The release folder holds the Tom UAM requirements cut of the
/// conformance corpus as its Blueprint and the release document of the
/// corpus's release tier.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/commands/spec_impact_walk.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';
import 'package:tom_specs_model/codespecs_areas.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _prmRoot = 'D14ProductReleaseManagement';
const _fre =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

String _yaml(SpecDocument doc, String root) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree(root),
  modelVersion: somSpecModel.modelVersionString,
);

void main() {
  late Directory tmp;
  late String release, documents, walkFile, prmFile, outFile;
  late List<Map<String, dynamic>> roots;
  late SpecDocument sbp;

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecImpactSet(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  /// A verdicts file: every root unaffected, then [more].
  String verdicts(String more, {List<String>? skipRoots}) => [
    'changeItems: [CHI-ITEM-1, CHI-ITEM-2]',
    'verdicts:',
    for (final r in roots)
      if (!(skipRoots ?? const []).contains(r['sectionId'])) ...[
        '  - path: ${r['sectionId']}',
        '    verdict: unaffected',
      ],
    more,
  ].join('\n');

  String writeVerdicts(String text) {
    final f = p.join(release, 'impact', 'verdicts.yaml');
    File(f)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
    return f;
  }

  // FRE-REQU-1 written, FRE-REQU-2 relied on (both delivered by a process,
  // no CodeSpecs area), and the first section that feeds code written by
  // CHI-ITEM-2.
  late String coded;
  String scoped() =>
      '''
  - path: $_fre-1
    verdict: affected
    changeItems: [CHI-ITEM-1]
    reason: Tenant creation gains a second approver.
  - path: $_fre-2
    verdict: needed
    changeItems: [CHI-ITEM-1, CHI-ITEM-2]
  - path: $coded
    verdict: affected
    changeItems: [CHI-ITEM-2]
''';

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('spec_impact_set_');
    release = p.join(tmp.path, 'releases', '1.1.0');
    documents = p.join(release, 'documents');
    Directory(documents).createSync(recursive: true);
    final cut = jsonDecode(
      File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    sbp = SpecDocument()..loadJson(cut['blueprint'] as Map);
    File(p.join(documents, 'tom_uam.sbp.tomspecs.yaml'))
        .writeAsStringSync(_yaml(sbp, _sbpRoot));
    final prm = SpecDocumentYaml.decode(
      File('$_corpus/release/release.prm.tomspecs.yaml').readAsStringSync(),
      _tree(_prmRoot),
    ).document..setFormField('PRM/impactSet/content', 'path', '');
    prmFile = p.join(release, 'tom_uam.prm.tomspecs.yaml');
    File(prmFile).writeAsStringSync(_yaml(prm, _prmRoot));
    walkFile = p.join(release, 'impact', 'walk.json');
    final code = await runSpecImpactWalk([
      '--documents',
      documents,
      '--json',
      '--out',
      walkFile,
    ]);
    expect(code, 0);
    roots =
        ((jsonDecode(File(walkFile).readAsStringSync()) as Map)['walk'] as List)
            .cast<Map<String, dynamic>>();
    outFile = p.join(release, 'impact', 'impact_set.yaml');
    coded =
        (roots.firstWhere((r) => r['sectionId'] == 'SBP')['rows'] as List)
                .cast<Map<String, dynamic>>()
                .firstWhere(
                  (r) => r['routing'] == 'feedsCode' && r['kind'] != 'root',
                )['path']
            as String;
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  test(
    'the set from the walk and the verdicts; the PRM reference written',
    () async {
      final evaluation = p.join(release, 'impact', 'evaluation.md');
      final (code, text, err) = await run([
        '--walk',
        walkFile,
        '--verdicts',
        writeVerdicts(verdicts(scoped())),
        '--documents',
        documents,
        '--out',
        outFile,
        '--prm',
        prmFile,
        '--evaluation',
        evaluation,
        '--json',
      ]);
      expect(code, 0, reason: '$text$err');
      final json = jsonDecode(text) as Map<String, dynamic>;
      expect(json['written'], [outFile, evaluation, prmFile, isNotEmpty]);
      final set =
          parseEmbeddedYaml(File(outFile).readAsStringSync()).value as Map;
      expect(set['product'], 'tom_uam');
      expect(set['version'], '1.1.0');
      final written = [for (final r in set['written'] as List) r['path']];
      expect(written, contains('$_fre-1'));
      expect(written, contains(coded));
      final relied = [for (final r in set['reliedOn'] as List) r['path']];
      expect(relied.first, '$_fre-2');
      expect((set['written'] as List).first['changeItems'], ['CHI-ITEM-1']);
      expect((set['reliedOn'] as List).first['changeItems'], [
        'CHI-ITEM-1',
        'CHI-ITEM-2',
      ]);
      // The areas from the walk's routing: only the coded section's.
      expect(set['areas'], isNotEmpty);
      for (final a in set['areas'] as List) {
        expect(a['changeItems'], ['CHI-ITEM-2']);
        expect(a['ir'], startsWith('irspecs/${a['area']}_'));
      }
      expect(set['tests'], isEmpty);
      expect(set['code'], isEmpty);
      expect(set['notes'], hasLength(3));
      // The PRM names the set, relative to its folder; plain, no mark.
      final prm = SpecDocumentYaml.decode(
        File(prmFile).readAsStringSync(),
        _tree(_prmRoot),
      ).document;
      expect(
        prm.formField('PRM/impactSet/content', 'path'),
        'impact/impact_set.yaml',
      );
      expect(File(prmFile.replaceFirst('.yaml', '.md')).existsSync(), isTrue);
      expect(
        File(evaluation).readAsStringSync(),
        contains('Tenant creation gains a second approver.'),
      );
      // The size measure: one subtree per affected verdict.
      final measure = set['measure'] as Map;
      expect(measure['subtrees'], (measure['subtreePaths'] as List).length);
      expect(measure['subtrees'], greaterThan(0));
      expect(measure['sections'], written.length);
      expect(measure['newDocuments'], isEmpty);

      // The one evaluation file: the analyst's evaluation below the
      // generated part is kept when the set is written again.
      File(evaluation).writeAsStringSync(
        '${File(evaluation).readAsStringSync()}\n## Path\n\nShort: '
        '${measure['subtrees']} subtrees.\n',
      );
      final (again, _, err2) = await run([
        '--walk',
        walkFile,
        '--verdicts',
        writeVerdicts(verdicts(scoped())),
        '--documents',
        documents,
        '--out',
        outFile,
        '--evaluation',
        evaluation,
      ]);
      expect(again, 0, reason: err2);
      final text2 = File(evaluation).readAsStringSync();
      expect(text2, startsWith(kImpactEvaluationBegin));
      expect(kImpactEvaluationBegin.allMatches(text2), hasLength(1));
      expect(text2, contains('## Size Measure'));
      expect(
        text2,
        endsWith(
          '## Path\n\nShort: ${measure['subtrees']} '
          'subtrees.\n',
        ),
      );
    },
  );

  group('impactEvaluationFile', () {
    test('a new file is the generated part alone', () {
      expect(
        impactEvaluationFile('# Impact Evaluation\n\nx\n', null),
        '$kImpactEvaluationBegin\n# Impact Evaluation\n\nx\n'
        '$kImpactEvaluationEnd\n',
      );
    });
    test('the generated part replaced, the rest kept', () {
      final old =
          'Intro\n$kImpactEvaluationBegin\nold\n$kImpactEvaluationEnd\n'
          '\n## Path\n\nShort.\n';
      expect(
        impactEvaluationFile('new\n', old),
        'Intro\n$kImpactEvaluationBegin\nnew\n$kImpactEvaluationEnd\n'
        '\n## Path\n\nShort.\n',
      );
    });
    test('an older generated evaluation is replaced; an analyst file without '
        'the markers is kept below', () {
      expect(
        impactEvaluationFile(
          'new\n',
          '# Impact Evaluation\n\nGenerated from `impact/verdicts.yaml`; ...\n',
        ),
        '$kImpactEvaluationBegin\nnew\n$kImpactEvaluationEnd\n',
      );
      expect(
        impactEvaluationFile('new\n', '# Evaluation\n\nMine.\n'),
        '$kImpactEvaluationBegin\nnew\n$kImpactEvaluationEnd\n\n'
        '# Evaluation\n\nMine.\n',
      );
    });
  });

  test('with extracts, back-links and a test mapping', () async {
    final extracts = Directory(p.join(release, 'extracts'))..createSync();
    for (final x in CodeSpecsExtractor(
      model: somSpecModel,
      document: sbp,
      catalog: somCodeSpecsAreas,
    ).extractAll()) {
      File(p.join(extracts.path, '${x.fileStem}.yaml'))
          .writeAsStringSync(x.toYaml());
    }
    final id = sbp.itemSectionId('$_fre-1')!;
    final backlinks = p.join(release, 'backlinks.json');
    File(backlinks).writeAsStringSync(
      jsonEncode({
        'format': 'codespecs-backlinks',
        'formatVersion': 1,
        'declarations': [
          {
            'locus': 'shared',
            'package': 'uam_codespec_shared',
            'name': 'TenantCreation',
            'file': 'lib/src/tenant_creation.dart',
            'line': 7,
            'tokens': [id],
          },
        ],
      }),
    );
    final tests = p.join(release, 'tests_map.yaml');
    File(tests).writeAsStringSync(
      'tests:\n  - test: test/tenant_test.dart\n    sections: [$id]\n',
    );
    final (code, text, err) = await run([
      '--walk',
      walkFile,
      '--verdicts',
      writeVerdicts(verdicts(scoped())),
      '--documents',
      documents,
      '--out',
      outFile,
      '--extracts',
      extracts.path,
      '--backlinks',
      backlinks,
      '--tests-map',
      tests,
      '--json',
    ]);
    expect(code, 0, reason: '$text$err');
    final set = (jsonDecode(text) as Map)['set'] as Map;
    expect(set['notes'], isEmpty);
    expect(
      [for (final t in set['tests'] as List) t['test']],
      ['test/tenant_test.dart'],
    );
    expect(
      [for (final c in set['code'] as List) c['name']],
      ['TenantCreation'],
    );
    expect(((set['byChangeItem'] as Map)['CHI-ITEM-1'] as Map)['code'], [
      'lib/src/tenant_creation.dart:7',
    ]);
    expect(
      ((set['byChangeItem'] as Map)['CHI-ITEM-2'] as Map)['code'],
      isEmpty,
    );
  });

  test(
    'a missing verdict and an unknown path: findings, nothing written',
    () async {
      final out = p.join(release, 'impact', 'not_written.yaml');
      final (code, text, _) = await run([
        '--walk',
        walkFile,
        '--verdicts',
        writeVerdicts(
          verdicts(
            '''
  - path: $_fre-1/nowhere
    verdict: affected
''',
            skipRoots: ['RSP'],
          ),
        ),
        '--documents',
        documents,
        '--out',
        out,
        '--json',
      ]);
      expect(code, 1);
      final findings = [
        for (final f in (jsonDecode(text) as Map)['findings'] as List)
          '${f['code']} ${f['path']}',
      ];
      expect(findings, ['unknownPath $_fre-1/nowhere', 'missingVerdict RSP']);
      expect(File(out).existsSync(), isFalse);
    },
  );

  test(
    '--dry-run writes nothing; a walk of other documents is refused',
    () async {
      final out = p.join(release, 'impact', 'dry.yaml');
      final (code, text, _) = await run([
        '--walk',
        walkFile,
        '--verdicts',
        writeVerdicts(verdicts(scoped())),
        '--documents',
        documents,
        '--out',
        out,
        '--dry-run',
      ]);
      expect(code, 0);
      expect(text, contains('dry run, nothing written'));
      expect(File(out).existsSync(), isFalse);

      final empty = Directory(p.join(tmp.path, 'empty_documents'))
        ..createSync();
      final (code2, text2, _) = await run([
        '--walk',
        walkFile,
        '--verdicts',
        writeVerdicts(verdicts(scoped())),
        '--documents',
        empty.path,
        '--out',
        out,
        '--json',
      ]);
      expect(code2, 2);
      expect(
        ((jsonDecode(text2) as Map)['refused'] as Map)['code'],
        'walkMismatch',
      );
      expect((await run(['--walk', walkFile])).$1, 2);
    },
  );
}
