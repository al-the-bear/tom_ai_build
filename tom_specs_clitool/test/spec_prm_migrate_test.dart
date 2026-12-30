// `tomspecs :spec-prm-migrate`: the Blueprint's deprecated release fields
// moved into a release document (PRM). The fixture Blueprint fills every moved
// field (the stage overview's baseline, two features' delivery status, a
// change history), a stage's featureScope and both free-text dependencies;
// the fixture Delivery Roadmap holds the same baseline.
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart'
    show specDocumentRevision;
import 'package:tom_specs_clitool/src/spec_prm_migrate.dart';
import 'package:tom_specs_clitool/src/spec_sync_cli.dart';

const _fixtures = 'test/fixtures/prm_migrate';
const _sgovbs =
    'SBP/deliveryTransitionAndRollout/systemStagePlan/stageOverview/SGOVBS';
const _features =
    'SBP/deliveryTransitionAndRollout/systemStagePlan/featurePrioritization/'
    'featurePriorityRegister';

SpecDocument _read(String path, String rootType) => SpecDocumentYaml.decode(
  File(path).readAsStringSync(),
  buildSomMetaTree(somSpecModel, rootType: rootType),
).document;

void main() {
  late Directory dir;
  late String sbp, drm, prm;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('spec_prm_migrate_');
    sbp = '${dir.path}/shop.sbp.tomspecs.yaml';
    drm = '${dir.path}/shop.drm.tomspecs.yaml';
    prm = '${dir.path}/shop-1.0.prm.tomspecs.yaml';
    File('$_fixtures/shop.sbp.tomspecs.yaml').copySync(sbp);
    File('$_fixtures/shop.drm.tomspecs.yaml').copySync(drm);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecPrmMigrate(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  List<String> args([List<String> more = const []]) => [
    '--blueprint',
    sbp,
    '--detail',
    drm,
    '--prm',
    prm,
    ...more,
  ];

  Map<String, String> snapshot() => {
    for (final f
        in dir.listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      f.path: f.readAsStringSync(),
  };

  test('migrates every moved field into a new PRM', () async {
    final (code, out, err) = await run(args(['--json']));
    expect(code, 0, reason: '$out$err');
    final report = jsonDecode(out) as Map<String, dynamic>;

    // The PRM is created, with its rendition, and holds the values.
    expect(File(prm).existsSync(), isTrue);
    expect(File(prm.replaceFirst('.yaml', '.md')).existsSync(), isTrue);
    final p = _read(prm, 'D14ProductReleaseManagement');
    expect(p.formField(kPrmReleaseForm, 'plannedStart'), '2026-04-01');
    expect(p.formField(kPrmReleaseForm, 'plannedRelease'), '2027-09-30');
    expect(p.formField(kPrmReleaseForm, 'nextReview'), '2026-07-15');
    final revisions = p.listItems(kPrmRevisionList);
    expect(revisions, hasLength(1), reason: 'the SBP and DRM baselines agree');
    final rev = '${revisions.single}/content';
    expect(p.formField(rev, 'version'), 'v2.1');
    expect(p.formField(rev, 'date'), '2026-03-15');
    expect(p.formField(rev, 'author'), 'Steering board');
    expect(p.formField(rev, 'summary'), contains('2026-06-01'));
    expect(p.formField(rev, 'summary'), contains('3'));
    final status = {
      for (final i in p.listItems(kPrmFeatureStatusList))
        p.formField('$i/content', 'feature'): p.formField(
          '$i/content',
          'status',
        ),
    };
    expect(status, {
      'FPE-ITEM-CHECKOUT': 'InDevelopment',
      'FPE-ITEM-SEARCH': 'Planned',
    });

    // The values are gone from the Blueprint and the Delivery Roadmap.
    final b = _read(sbp, 'D00SolutionBlueprint');
    final d = _read(drm, 'D11DeliveryRoadmap');
    expect(deprecatedFieldFindings(somSpecModel, b), isEmpty);
    expect(deprecatedFieldFindings(somSpecModel, d), isEmpty);
    expect(
      b.formField('$_features/FPE-ITEM-LST-1/FS', 'prioritizationStatus'),
      'Approved',
      reason: 'a live field of the same form stays',
    );

    // The texts a person moves stay and are listed.
    expect(
      b.content(
        'SBP/deliveryTransitionAndRollout/systemStagePlan/STAGE-STAG-LST-1/'
        'featureScope',
      ),
      contains('Release 1.0'),
    );
    expect(report['featureScopes'], hasLength(1));
    expect(
      (report['featureScopes'] as List).single['text'],
      contains('Release 1.0 delivers card payment only'),
    );
    final deps = [
      for (final t in report['freeTextDependencies'] as List) t['text'],
    ];
    expect(deps, ['Payment provider API v3', "The CRM vendor's points API"]);
    expect(
      (report['dropped'] as List).single['value'],
      '2026-05-02 moved to stage 1',
    );
    expect(report['conflicts'], isEmpty);
    expect(report['releaseFieldsEmpty'], kPrmReleaseRequired);
    expect(report['written'], [prm, sbp, drm]);
  });

  /// Writes the fixture Blueprint again with [values] set on its baseline,
  /// and runs the migration without the Delivery Roadmap.
  Future<(int, Map<String, dynamic>)> runWithBaseline(
    Map<String, String> values,
  ) async {
    final tree = buildSomMetaTree(
      somSpecModel,
      rootType: 'D00SolutionBlueprint',
    );
    final b = _read(sbp, 'D00SolutionBlueprint');
    for (final MapEntry(:key, :value) in values.entries) {
      b.setFormField(_sgovbs, key, value);
    }
    File(sbp)
        .writeAsStringSync(SpecDocumentYaml.encode(document: b, tree: tree));
    final (code, out, err) = await run([
      '--blueprint',
      sbp,
      '--prm',
      prm,
      '--json',
    ]);
    expect(code, 0, reason: '$out$err');
    return (code, jsonDecode(out) as Map<String, dynamic>);
  }

  test('a baseline without an approval date takes the last plan revision '
      "date as its revision entry's date", () async {
    final (_, report) = await runWithBaseline({'baselineApprovalDate': ''});
    final p = _read(prm, 'D14ProductReleaseManagement');
    final rev = '${p.listItems(kPrmRevisionList).single}/content';
    expect(p.formField(rev, 'date'), '2026-06-01');
    expect(report['revisionsLeft'], isEmpty);
    expect(
      [
        for (final e in validateDocument(somSpecModel, p))
          if (e.path.startsWith(kPrmRevisionList)) e,
      ],
      isEmpty,
      reason: 'the revision history validates',
    );
  });

  test(
    'a baseline whose revision entry would lack a required field stays '
    'in the Blueprint and is listed; the revision history validates',
    () async {
      final (_, report) = await runWithBaseline({'baselineApprovedBy': ''});
      final p = _read(prm, 'D14ProductReleaseManagement');
      expect(p.listItems(kPrmRevisionList), isEmpty);
      expect(
        [
          for (final e in validateDocument(somSpecModel, p))
            if (e.path.startsWith(kPrmRevisionList)) e,
        ],
        isEmpty,
        reason: 'the revision history validates',
      );
      expect(
        [for (final m in report['revisionsLeft'] as List) m['field']],
        [
          'baselineVersion',
          'baselineApprovalDate',
          'lastPlanRevisionDate',
          'revisionCount',
        ],
      );
      final b = _read(sbp, 'D00SolutionBlueprint');
      expect(b.formField(_sgovbs, 'baselineVersion'), 'v2.1');
      expect(b.formField(_sgovbs, 'revisionCount'), '3');
      // The dates the release part takes still move.
      expect(b.formField(_sgovbs, 'plannedStartDate') ?? '', isEmpty);
    },
  );

  test('a second run changes nothing', () async {
    expect((await run(args())).$1, 0);
    final before = snapshot();
    final (code, out, _) = await run(args(['--json']));
    expect(code, 0);
    expect(snapshot(), before);
    final report = jsonDecode(out) as Map<String, dynamic>;
    expect(report['moved'], isEmpty);
    expect(report['written'], isEmpty);
    expect(report['featureScopes'], hasLength(1), reason: 'still listed');
  });

  test('--dry-run reports and writes nothing', () async {
    final before = snapshot();
    final (code, out, _) = await run(args(['--dry-run']));
    expect(code, 0);
    expect(out, contains('MOVED'));
    expect(out, contains('dry run, nothing written'));
    expect(snapshot(), before);
    expect(File(prm).existsSync(), isFalse);
  });

  test('a moved revision is refused and nothing is written', () async {
    final read = specDocumentRevision(File(sbp).readAsStringSync());
    File(sbp).writeAsStringSync('${File(sbp).readAsStringSync()}\n');
    final before = snapshot();
    final (code, out, err) = await run(
      args(['--expected-revision', read, '--json']),
    );
    expect(code, 2);
    expect(err, contains('moved since'));
    expect(
      (jsonDecode(out) as Map)['refused'],
      containsPair('code', 'revisionConflict'),
    );
    expect(snapshot(), before);

    // The revision as it is now is accepted.
    final now = specDocumentRevision(File(sbp).readAsStringSync());
    expect((await run(args(['--expected-revision', now]))).$1, 0);
  });

  test('a value the PRM holds differently is a conflict; both kept', () async {
    final p = SpecDocument()
      ..setFormField(kPrmReleaseForm, 'plannedStart', '2026-05-01');
    File(prm).writeAsStringSync(
      SpecDocumentYaml.encode(
        document: p,
        tree: buildSomMetaTree(
          somSpecModel,
          rootType: 'D14ProductReleaseManagement',
        ),
        modelVersion: somSpecModel.modelVersionString,
      ),
    );
    final (code, out, _) = await run(args());
    expect(code, 1);
    expect(out, contains('CONFLICT'));
    expect(
      _read(
        prm,
        'D14ProductReleaseManagement',
      ).formField(kPrmReleaseForm, 'plannedStart'),
      '2026-05-01',
    );
    expect(
      _read(sbp, 'D00SolutionBlueprint').formField(_sgovbs, 'plannedStartDate'),
      '2026-04-01',
    );
  });

  test('the Blueprint must be one, and every path a YAML document', () async {
    expect((await run(['--prm', prm])).$1, 2);
    final (code, _, err) = await run(['--blueprint', drm, '--prm', prm]);
    expect(code, 2);
    expect(err, contains('no Solution Blueprint'));
    expect(
      (await run(['--blueprint', sbp, '--prm', '${dir.path}/x.md'])).$1,
      2,
    );
  });
}
