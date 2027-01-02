/// `tomspecs :spec-candidates-sync` end to end over a fixture workspace on
/// the real model: a Blueprint with two stages (the first delivered by the
/// released 1.0.0), features in both (one blocked by the generated todo of
/// a dependency change of 1.1.0, in work, that names it) and a deferred
/// feature; the first plan, its schema, the
/// plan applied as the extension applies it and a second run planning
/// nothing; a changed and a removed feature, a taken candidate left alone;
/// and the refusals. Every rule of the sync, each with its case, is the
/// conformance tier `candidates_sync_cases.json` of both runtimes.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/bundled_schemas.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _corpusPrm =
    '../tom_som_conformance/corpus/release/release.prm.tomspecs.yaml';
const _bpRel = 'tom_uam/releases/1.1.0/documents/tom_uam.sbp.tomspecs.yaml';
const _depPrm = 'tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml';
const _stages =
    'SBP/deliveryTransitionAndRollout/systemStagePlan/STAGE-STAG-LST';
const _features =
    'SBP/deliveryTransitionAndRollout/systemStagePlan/featurePrioritization/'
    'featurePriorityRegister/FPE-ITEM-LST';
const _deferred =
    'SBP/introductionAndScope/systemDescription/systemPurpose/'
    'scopeBoundaries/DFSCP-DEFE-LST';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

/// The Blueprint: stage 1 (delivered by 1.0.0) with `Tenant export`, stage 2
/// with `Invoice export` and `Audit feed` (1.1.0's DEP-1 needs it), a deferred
/// `Mobile app`. [invoice] is the invoice export's description; [audit]
/// false leaves the audit feed out.
String _blueprint({
  String invoice = 'An accountant exports the invoices of a month.',
  bool audit = true,
}) {
  final d = SpecDocument()..setContent('SBP/content', 'Tom UAM.');
  for (final (n, name) in [(1, 'Foundation'), (2, 'Exports')]) {
    final s = d.addListItem(_stages, sectionId: 'STAGE-STAG-$n');
    d
      ..setHeadline(s, name)
      ..setFormField('$s/content', 'stageNumber', '$n');
  }
  void feature(int n, String name, String stage, String text) {
    final f = d.addListItem(_features, sectionId: 'FPE-ITEM-$n');
    d
      ..setHeadline(f, name)
      ..setFormField('$f/content', 'priorityRank', '$n')
      ..setFormField('$f/FEID', 'featureDescription', text)
      ..setFormField('$f/FESTAS', 'targetStage', stage);
  }

  feature(1, 'Tenant export', 'STAGE-STAG-1', 'A tenant export.');
  feature(2, 'Invoice export', 'STAGE-STAG-2', invoice);
  if (audit) {
    feature(3, 'Audit feed', 'STAGE-STAG-2', 'The audit feed.');
  }
  final x = d.addListItem(_deferred, sectionId: 'DFSCP-DEFE-1');
  d.setFormField('$x/content', 'itemDescription', 'Mobile app');
  return SpecDocumentYaml.encode(
    document: d,
    tree: _tree('D00SolutionBlueprint'),
  );
}

/// The released 1.0.0: it delivered stage 1.
String _prm100() {
  final tree = _tree('D14ProductReleaseManagement');
  final d = SpecDocumentYaml.decode(
    File(_corpusPrm).readAsStringSync(),
    tree,
  ).document;
  d
    ..setFormField('PRM/release/content', 'version', '1.0.0')
    ..setFormField('PRM/release/content', 'status', 'released')
    ..setFormField(
      'PRM/deliveryRecord/content',
      'stagesDelivered',
      'STAGE-STAG-1',
    );
  return SpecDocumentYaml.encode(document: d, tree: tree);
}

/// 1.1.0, in work: its dependency change DEP-1, which the audit feed
/// (`FPE-ITEM-3`) needs, filed as `tom_uam/uamdep110_audit`.
String _prm110() {
  final tree = _tree('D14ProductReleaseManagement');
  final d = SpecDocumentYaml.decode(
    File(_corpusPrm).readAsStringSync(),
    tree,
  ).document;
  d
    ..setFormField('PRM/release/content', 'version', '1.1.0')
    ..setFormField('PRM/release/content', 'status', 'inWork')
    ..removeValuesUnder('PRM/deliveryRecord')
    ..setEmbedded('PRM/dependencyChanges/content', [
      {
        'id': 'DEP-1',
        'title': 'Audit API in tom_core',
        'description': 'The audit stream the audit feed reads.',
        'status': 'in-progress',
        'item_types': ['dependency-change'],
        'spec': {
          'provider': 'PRV-PROV-1',
          'form': 'candidate',
          'interface': 'IIS/externalInterfaces/EIE-INTE-LST-4',
          'neededBy': {
            'features': ['FPE-ITEM-3'],
          },
          'generated': [
            {'todo': 'tom_uam/uamdep110_audit'},
          ],
        },
      },
    ], model: somSpecModel);
  return SpecDocumentYaml.encode(document: d, tree: tree);
}

String _todoFile(List<Map<String, Object?>> todos) {
  final b = StringBuffer('todos:\n');
  for (final t in todos) {
    var first = true;
    for (final MapEntry(:key, :value) in t.entries) {
      b.writeln('${first ? '  - ' : '    '}$key: ${jsonEncode(value)}');
      first = false;
    }
  }
  return b.toString();
}

/// The todo file the extension writes for [plan]: groups and candidates
/// with ids `c<n>`, each a member of its group.
String _applied(Map<String, Object?> plan) {
  final ids = <String, String>{};
  final todos = <String, Map<String, Object?>>{};
  // The first plan names every group by its key.
  String id(String key) => ids.putIfAbsent(key, () => 'c${ids.length + 1}');
  void member(String group, String m) {
    final g = todos[id(group)]!;
    g['comprised_of'] = [...(g['comprised_of'] as List? ?? const []), m];
  }

  for (final g in (plan['ensureGroups'] as List).cast<Map>()) {
    final i = id(g['key'] as String);
    todos[i] = {
      'id': i,
      'title': g['title'],
      'description': ?g['description'],
      'status': 'group',
      'source': ?g['source'],
      'product': g['product'],
      if (g['kind'] == 'candidates') 'group_kind': 'candidates',
    };
    if (g['group'] != null) member(g['group'] as String, i);
  }
  for (final c in (plan['create'] as List).cast<Map>()) {
    final i = id(c['key'] as String);
    todos[i] = {
      'id': i,
      'title': c['title'],
      'description': ?c['description'],
      'status': c['status'],
      'source': c['source'],
      'product': c['product'],
      'blocked_by': ?c['blocked_by'],
      'processes': c['processes'],
    };
    member(c['group'] as String, i);
  }
  return _todoFile(todos.values.toList());
}

void main() {
  late Directory root;
  late String quests;
  late String blueprint;
  late String prm;
  late String planOut;

  void write(String path, String text) => File(p.join(root.path, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    registerBundledSchemas();
    root = Directory.systemTemp.createTempSync('candidates_sync_cli_');
    quests = p.join(root.path, '_ai', 'quests');
    blueprint = p.join(root.path, _bpRel);
    prm = p.join(root.path, 'tom_uam/releases/1.0.0/tom_uam.prm.tomspecs.yaml');
    planOut = p.join(root.path, 'plan.json');
    write(_bpRel, _blueprint());
    write('tom_uam/releases/1.0.0/tom_uam.prm.tomspecs.yaml', _prm100());
    write(_depPrm, _prm110());
    write(
      '_ai/quests/tom_uam/todos.tom_uam.todo.yaml',
      _todoFile([
        {
          'id': 'uamdep110_audit',
          'title': 'Audit API in tom_core',
          'status': 'in-progress',
          'source': 'tomspecs:$_depPrm#DEP-1',
        },
      ]),
    );
  });

  tearDown(() => root.deleteSync(recursive: true));

  Future<(int, String, String)> run(List<String> extra) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runSpecCandidatesSync(
      [
        '--blueprint',
        blueprint,
        '--quests-root',
        quests,
        '--quest',
        'tom_uam',
        '--product',
        'tom_uam',
        '--prm',
        prm,
        '--prm',
        p.join(root.path, _depPrm),
        ...extra,
      ],
      out: out,
      err: err,
    );
    return (code, out.toString(), err.toString());
  }

  Future<Map<String, Object?>> plan([List<String> extra = const []]) async {
    final (code, out, err) = await run(['--json', ...extra]);
    expect(code, 0, reason: '$out$err');
    return ((jsonDecode(out) as Map)['plan'] as Map).cast<String, Object?>();
  }

  test('the first sync plans the groups and the open candidates', () async {
    final (code, out, err) = await run(['--plan-out', planOut]);
    expect(code, 0, reason: '$out$err');
    expect(out, contains('3 to create'));
    final pl =
        jsonDecode(File(planOut).readAsStringSync()) as Map<String, Object?>;
    expect(pl['format'], kCandidatesSyncPlanFormat);
    expect(pl['blueprint'], _bpRel);
    expect(pl['releases'], ['tom_uam@1.0.0']);
    expect(
      [for (final g in pl['ensureGroups'] as List) (g as Map)['key']],
      ['candidates', 'stage/STAGE-STAG-2', 'deferred'],
    );
    final created = {
      for (final c in (pl['create'] as List).cast<Map>()) c['item']: c,
    };
    expect(created.keys, ['FPE-ITEM-2', 'FPE-ITEM-3', 'DFSCP-DEFE-1']);
    expect(created['FPE-ITEM-2']!['title'], 'Invoice export');
    expect(created['FPE-ITEM-2']!['source'], 'tomspecs:$_bpRel#FPE-ITEM-2');
    expect(created['FPE-ITEM-3']!['status'], 'blocked');
    expect(created['FPE-ITEM-3']!['blocked_by'], ['uamdep110_audit']);
  });

  test(
    'applied, a second run on the same specification plans nothing',
    () async {
      write(
        '_ai/quests/tom_uam/candidates.tom_uam.todo.yaml',
        _applied(await plan()),
      );
      final (code, out, _) = await run([]);
      expect(code, 0);
      expect(out, contains('(level)'));
      final again = await plan();
      for (final list in [
        'ensureGroups',
        'create',
        'update',
        'move',
        'cancel',
      ]) {
        expect(again[list], isEmpty, reason: list);
      }
      expect(again['candidatesGroup'], 'tom_uam/c1');
    },
  );

  test(
    'a changed and a removed feature; a taken candidate is left alone',
    () async {
      write(
        '_ai/quests/tom_uam/candidates.tom_uam.todo.yaml',
        _applied(await plan()),
      );
      write(
        _bpRel,
        _blueprint(invoice: 'Invoices and credit notes.', audit: false),
      );
      final changed = await plan();
      expect(
        [for (final u in (changed['update'] as List).cast<Map>()) u['fields']],
        [
          {'description': 'Invoices and credit notes.'},
        ],
      );
      expect(
        [for (final x in (changed['cancel'] as List).cast<Map>()) x['item']],
        ['FPE-ITEM-3'],
      );

      // Planning takes the invoice export: its todo carries the change item.
      final file = File(
        p.join(quests, 'tom_uam', 'candidates.tom_uam.todo.yaml'),
      );
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst(
          '    source: "tomspecs:$_bpRel#FPE-ITEM-2"\n',
          '    source: "tomspecs:$_bpRel#FPE-ITEM-2"\n'
              '    change_item: "tom_uam@1.1.0#CHI-ITEM-1"\n',
        ),
      );
      final taken = await plan();
      expect(taken['update'], isEmpty);
      expect(
        [for (final x in (taken['cancel'] as List).cast<Map>()) x['item']],
        ['FPE-ITEM-3'],
      );
    },
  );

  test('a file that holds no Blueprint is refused', () async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runSpecCandidatesSync(
      [
        '--blueprint',
        prm,
        '--quests-root',
        quests,
        '--quest',
        'tom_uam',
        '--product',
        'tom_uam',
        '--json',
      ],
      out: out,
      err: err,
    );
    expect(code, 2);
    expect('$out$err', contains('notBlueprint'));
  });

  test('a missing option is a usage error', () async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runSpecCandidatesSync(
      ['--blueprint', blueprint, '--quests-root', quests, '--quest', 'tom_uam'],
      out: out,
      err: err,
    );
    expect(code, 2);
    expect('$err', contains('--product'));
  });
}
