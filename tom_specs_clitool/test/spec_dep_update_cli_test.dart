/// `tomspecs :spec-dep-update` end to end over a fixture workspace: the
/// owner quest `tom_uam` with a provider of every kind, the integration
/// specification the bodies are extracted from, the provider `tom_core`'s
/// release document found through its product folder, the plan file and its
/// schema, the planning state written into the `PRM` without change marks,
/// `--applied`, `--dry-run`, `--expected-revision` and the refusals. Every
/// rule of the update, each with its case, is the conformance tier
/// `dep_update_cases.json` of both runtimes.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/bundled_schemas.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart'
    show specDocumentRevision;
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _corpusPrm =
    '../tom_som_conformance/corpus/release/release.prm.tomspecs.yaml';
const _prmRel = 'tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml';
const _source = 'tomspecs:$_prmRel#';
const _cand = 'uamdep110_alma-tenant-export';
const _iisItem = 'IIS/externalInterfaces/EIE-INTE-LST-1';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

/// An entry [id] of [form] at [provider], nothing filed.
Map<String, Object?> _dep(
  String id,
  String form,
  String provider, {
  String? byContract,
}) => {
  'id': id,
  'title': 'Interface $id',
  'description': 'What $id needs.',
  'status': 'in-progress',
  'item_types': ['dependency-change'],
  'spec': {
    'provider': provider,
    'form': form,
    'interface': _iisItem,
    'neededBy': {
      'changeItems': ['CHI-ITEM-1'],
      'byContract': ?byContract,
    },
  },
};

/// DEP-1: its candidate filed in the owner's quest and taken into
/// `tom_core@2.3.0`.
Map<String, Object?> _dep1() => {
  ..._dep('DEP-1', 'candidate', 'PRV-PROV-1'),
  'spec': {
    ...(_dep('DEP-1', 'candidate', 'PRV-PROV-1')['spec'] as Map),
    'generated': [
      {
        'todo': 'tom_uam/$_cand',
        'flow': 'candidate@tom_core',
        'flowStatus': 'accepted',
        'status': 'in-progress',
      },
    ],
  },
};

/// The corpus `PRM` with a provider of every kind (the first, `tom_core`,
/// with its product folder), two synchronization points with `tom_forge`,
/// every item still in the set naming its todo, and [deps].
String _prm(List<Map<String, Object?>> deps, {String version = '1.1.0'}) {
  final tree = _tree('D14ProductReleaseManagement');
  final d = SpecDocumentYaml.decode(
    File(_corpusPrm).readAsStringSync(),
    tree,
  ).document;
  d.setFormField('PRM/release/content', 'version', version);
  for (final n in [1, 2, 3, 5, 6]) {
    d.setFormField('PRM/CHI-ITEM-LST-$n/content', 'todo', 'tom_uam/ci$n');
  }
  d.setFormField('PRM/PRV-PROV-LST-1/content', 'specRoot', 'tom_core');
  void provider(String name, Map<String, String> fields) {
    const list = 'PRM/PRV-PROV-LST';
    final item = d.addListItem(
      list,
      sectionId: 'PRV-PROV-${d.listItemCount(list) + 1}',
    );
    fields.forEach((k, v) => d.setFormField('$item/content', k, v));
    d.setHeadline(item, name);
  }

  provider('Tom Forge', {'kind': 'internalOther', 'quest': 'tom_forge'});
  provider('yaml', {
    'kind': 'openSource',
    'forkOrOrganisation': 'al-the-bear/yaml',
  });
  provider('Billing', {
    'kind': 'externalInfluenceable',
    'forkOrOrganisation': 'Billing division',
  });
  provider('Postgres', {'kind': 'externalProduct'});
  for (final position in ['beforeRelease', 'beforePhase4']) {
    const list = 'PRM/SYNPOI-SYNC-LST';
    final item = d.addListItem(
      list,
      sectionId: 'SYNPOI-SYNC-${d.listItemCount(list) + 1}',
    );
    d
      ..setFormField('$item/content', 'partnerProduct', 'PRV-PROV-2')
      ..setFormField('$item/content', 'position', position)
      ..setFormField('$item/content', 'state', 'open');
  }
  d.setEmbedded('PRM/dependencyChanges/content', deps, model: somSpecModel);
  return SpecDocumentYaml.encode(document: d, tree: tree);
}

/// The provider's release document: `tom_core` 2.3.0 at [status].
String _providerPrm(String status) {
  final tree = _tree('D14ProductReleaseManagement');
  final d = SpecDocumentYaml.decode(
    File(_corpusPrm).readAsStringSync(),
    tree,
  ).document;
  d
    ..setFormField('PRM/release/content', 'product', 'tom_core')
    ..setFormField('PRM/release/content', 'version', '2.3.0')
    ..setFormField('PRM/release/content', 'status', status);
  return SpecDocumentYaml.encode(document: d, tree: tree);
}

/// The integration specification: the interface every entry names; with
/// [externalSystem] it names that system of the Blueprint's external system
/// context.
String _iis({String? externalSystem}) {
  final d = SpecDocument();
  const list = 'IIS/externalInterfaces/EIE-INTE-LST';
  final item = d.addListItem(list, sectionId: 'EIE-INTE-1');
  d
    ..setContent('$item/content', 'The tenant export endpoint.')
    ..setFormField('$item/EIE-IDEN', 'provider', 'PRV-PROV-1');
  if (externalSystem != null) {
    d.setFormField('$item/EIE-IDEN', 'externalSystem', externalSystem);
  }
  return SpecDocumentYaml.encode(
    document: d,
    tree: _tree('D07IntegrationInterfaceSpecification'),
  );
}

/// A Blueprint holding one system of its external system context,
/// `EXSYCO-SYST-1`.
String _blueprint() {
  final tree = _tree('D00SolutionBlueprint');
  final list = tree.byId('EXSYCO-SYST-LST')!.path!;
  final d = SpecDocument()..setContent('SBP/content', 'Tom UAM.');
  final item = d.addListItem(list, sectionId: 'EXSYCO-SYST-1');
  d.setHeadline(item, 'Tom Core platform');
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

/// The owner's todos: the candidate of DEP-1 and one todo per item.
List<Map<String, Object?>> _ownerTodos({bool candidate = true}) => [
  if (candidate)
    {
      'id': _cand,
      'title': 'Tenant export API in tom_core',
      'status': 'in-progress',
      'source': '${_source}DEP-1',
      'change_item': 'tom_core@2.3.0#CHI-ITEM-7',
      'due': '2027-03-20',
      'processes': [
        {'process': 'tracking', 'owner': 'tom_uam', 'status': 'in-work'},
        {'process': 'candidate', 'owner': 'tom_core', 'status': 'accepted'},
      ],
    },
  for (final (n, status) in [
    (1, 'in-progress'),
    (2, 'in-progress'),
    (3, 'not-started'),
    (5, 'completed'),
    (6, 'not-started'),
  ])
    {
      'id': 'ci$n',
      'title': 'Item $n',
      'status': status,
      'change_item': 'tom_uam@1.1.0#CHI-ITEM-$n',
    },
];

void main() {
  late Directory root;
  late String prm;
  late String quests;
  late String iis;
  late String planOut;

  void write(String path, String text) => File(p.join(root.path, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  Future<(int, String, String)> run(List<String> args) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runSpecDepUpdate(args, out: out, err: err);
    return (code, out.toString(), err.toString());
  }

  List<String> base({bool integration = true}) => [
    '--prm',
    prm,
    '--quests-root',
    quests,
    '--owner-quest',
    'tom_uam',
    if (integration) ...['--integration', iis],
  ];

  Map<String, dynamic> plan() =>
      jsonDecode(File(planOut).readAsStringSync()) as Map<String, dynamic>;

  setUp(() {
    root = Directory.systemTemp.createTempSync('dep_update_cli_');
    prm = p.join(root.path, _prmRel);
    quests = p.join(root.path, '_ai/quests');
    iis = p.join(root.path, 'tom_uam/releases/1.1.0/tom_uam.iis.tomspecs.yaml');
    planOut = p.join(root.path, 'plan.json');
    write(_prmRel, _prm([_dep1()]));
    write('tom_uam/releases/1.1.0/tom_uam.iis.tomspecs.yaml', _iis());
    write(
      'tom_core/releases/2.3.0/documents/tom_core.prm.tomspecs.yaml',
      _providerPrm('released'),
    );
    write(
      '_ai/quests/tom_uam/todos.tom_uam.todo.yaml',
      _todoFile(_ownerTodos()),
    );
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('files every provider kind, writes the planning state without marks, '
      'and the plan meets dependency-update-plan/1.0', () async {
    write(
      _prmRel,
      _prm([
        _dep1(),
        _dep('DEP-2', 'candidate', 'PRV-PROV-1', byContract: 'phase4'),
        _dep('DEP-3', 'change', 'PRV-PROV-2'),
        _dep('DEP-4', 'fork', 'PRV-PROV-3'),
        _dep('DEP-5', 'negotiation', 'PRV-PROV-4'),
        _dep('DEP-6', 'product', 'PRV-PROV-5'),
      ]),
    );
    final (code, out, err) = await run([
      ...base(),
      '--plan-out',
      planOut,
      '--phase-date',
      'phase4=2027-03-01',
    ]);
    expect(err, isEmpty);
    expect(code, 1, reason: out); // depNotFiled until the plan is applied
    final pl = plan();
    expect(pl['format'], kDepUpdatePlanFormat);
    expect(pl['idStem'], 'uamdep110');
    expect(pl['prm'], _prmRel);
    final creates = (pl['create'] as List).cast<Map>();
    expect(
      {for (final c in creates) c['role']},
      {
        'candidate',
        'group',
        'change',
        'pullRequest',
        'recheck',
        'negotiation',
        'watch',
        'request',
      },
    );
    for (final c in creates) {
      expect(c['quest'], 'tom_uam');
      expect(c['source'], startsWith('tomspecs:$_prmRel#DEP-'));
      expect((c['processes'] as List).first, {
        'process': 'tracking',
        'owner': 'tom_uam',
      });
      expect(c['on_event'], kDepUpdateOnEvent);
    }
    final candidate = creates.firstWhere((c) => c['key'] == 'DEP-2/candidate');
    expect(candidate['due'], '2027-03-01');
    expect(candidate['category'], 'A');
    expect(candidate['body_type'], kDepFragmentMediaType);
    expect(candidate['body'], contains('path: "$_iisItem"'));
    expect(candidate['body'], contains('The tenant export endpoint.'));
    expect(
      {for (final x in (pl['place'] as List).cast<Map>()) x['kind']},
      {'candidatesGroup', 'questMaster'},
    );

    // The planning state is in the PRM: DEP-1 available (its provider
    // release, found through the product folder, is released), the rest to
    // be filed; no change mark, the rendition written too.
    final text = File(prm).readAsStringSync();
    expect(text, isNot(contains('{++')));
    expect(text, isNot(contains('{~~')));
    final release = SpecRelease.read(
      SpecDocumentSet(somSpecModel, {
        'p.prm.tomspecs.yaml': SpecDocumentYaml.decode(
          text,
          _tree('D14ProductReleaseManagement'),
        ).document,
      }),
    )!;
    final states = {for (final d in release.dependencyChanges) d.id: d.state};
    expect(states, {
      'DEP-1': 'available',
      'DEP-2': 'to-file',
      'DEP-3': 'to-file',
      'DEP-4': 'to-file',
      'DEP-5': 'to-file',
      'DEP-6': 'to-file',
    });
    final dep1 = release.dependencyChanges.first;
    expect(dep1.providerRelease, 'tom_core@2.3.0');
    expect(dep1.providerReleaseStatus, 'released');
    expect(dep1.plannedAvailability, '2027-03-20');
    expect(
      File(prm.replaceFirst(RegExp(r'\.yaml$'), '.md')).existsSync(),
      isTrue,
    );

    // The plan file passes the bundled schema.
    final resolver = tomSpecsSchemaResolver();
    final result = SpecJsonSchemaChecker(resolver).check(
      pl,
      resolver.lookupId(kDepUpdatePlanSchemaId)!,
      kDepUpdatePlanSchemaId,
    );
    expect(result.errors, isEmpty);
  });

  group('the interface extract takes referenced entries from the other '
      'documents (SOM §12.9)', () {
    Future<String> body(List<String> extra) async {
      write(
        _prmRel,
        _prm([
          _dep1(),
          _dep('DEP-2', 'candidate', 'PRV-PROV-1', byContract: 'phase4'),
        ]),
      );
      write(
        'tom_uam/releases/1.1.0/tom_uam.iis.tomspecs.yaml',
        _iis(externalSystem: 'EXSYCO-SYST-1'),
      );
      final (code, out, err) = await run([
        ...base(),
        ...extra,
        '--plan-out',
        planOut,
      ]);
      expect(err, isEmpty, reason: out);
      expect(code, 1, reason: out);
      final creates = (plan()['create'] as List).cast<Map>();
      return creates.firstWhere((c) => c['key'] == 'DEP-2/candidate')['body']
          as String;
    }

    test('a document beside the integration specification gives its entry '
        'in a fragment of its own', () async {
      write('tom_uam/releases/1.1.0/tom_uam.sbp.tomspecs.yaml', _blueprint());
      final text = await body(const []);
      final parts = extractBodyDocuments(text);
      expect(parts, hasLength(2));
      expect(parts.first, contains('path: "$_iisItem"'));
      expect(parts.first, contains('external: []'));
      expect(parts.first, contains('documents: ["tom_uam.sbp.tomspecs.yaml"]'));
      expect(parts[1], contains('referencedBy: "$_iisItem"'));
      expect(parts[1], contains('SBP D00SolutionBlueprint:'));
      expect(parts[1], contains('Tom Core platform'));
      // Each part reads as the document of its own root.
      expect(
        SpecDocumentYaml.decode(
          parts[1],
          _tree('D00SolutionBlueprint'),
        ).document.headlinePaths,
        isNotEmpty,
      );
    });

    test('--document names a document kept elsewhere', () async {
      final elsewhere = p.join(
        root.path,
        'elsewhere/tom_uam.sbp.tomspecs.yaml',
      );
      write('elsewhere/tom_uam.sbp.tomspecs.yaml', _blueprint());
      final parts = extractBodyDocuments(await body(['--document', elsewhere]));
      expect(parts, hasLength(2));
      expect(parts[1], contains('source: ${jsonEncode(elsewhere)}'));
    });

    test('an id no document holds stays external, no fragment', () async {
      final parts = extractBodyDocuments(await body(const []));
      expect(parts, hasLength(1));
      expect(parts.first, contains('external: ["EXSYCO-SYST-1"]'));
    });
  });

  test('--provider-prm gives the provider release its status', () async {
    final other = p.join(root.path, 'elsewhere/tom_core.prm.tomspecs.yaml');
    write('elsewhere/tom_core.prm.tomspecs.yaml', _providerPrm('inWork'));
    Directory(p.join(root.path, 'tom_core')).deleteSync(recursive: true);
    final (code, out, _) = await run([
      ...base(),
      '--plan-out',
      planOut,
      '--provider-prm',
      other,
    ]);
    expect(code, 0, reason: out);
    final writes = (plan()['prmWrites'] as List).cast<Map>();
    expect(
      writes,
      anyElement(
        equals({
          'entry': 'DEP-1',
          'field': 'spec.providerReleaseStatus',
          'old': null,
          'new': 'inWork',
        }),
      ),
    );
    expect(
      writes,
      anyElement(
        equals({
          'entry': 'DEP-1',
          'field': 'spec.state',
          'old': null,
          'new': 'in-work',
        }),
      ),
    );
  });

  test(
    '--applied writes generated and the next plan files nothing for it',
    () async {
      write(
        _prmRel,
        _prm([_dep1(), _dep('DEP-5', 'negotiation', 'PRV-PROV-4')]),
      );
      expect((await run([...base(), '--plan-out', planOut])).$1, 1);
      expect(
        [for (final c in (plan()['create'] as List).cast<Map>()) c['key']],
        ['DEP-5/negotiation'],
      );
      // The extension created the negotiation todo.
      write(
        '_ai/quests/tom_uam/todos.tom_uam.todo.yaml',
        _todoFile([
          ..._ownerTodos(),
          {
            'id': 'uamdep110_alnb-negotiate',
            'title': 'Negotiate with Billing',
            'status': 'not-started',
            'source': '${_source}DEP-5',
            'processes': [
              {'process': 'tracking', 'owner': 'tom_uam', 'status': 'to-file'},
              {'process': 'negotiation', 'owner': 'tom_uam', 'status': 'open'},
            ],
          },
        ]),
      );
      final applied = p.join(root.path, 'applied.json');
      File(applied).writeAsStringSync(
        jsonEncode({
          'format': kDepUpdateAppliedFormat,
          'created': [
            {
              'key': 'DEP-5/negotiation',
              'entry': 'DEP-5',
              'todo': 'tom_uam/uamdep110_alnb-negotiate',
              'flow': 'negotiation@tom_uam',
            },
          ],
        }),
      );
      final (code, out, _) = await run([
        ...base(),
        '--applied',
        applied,
        '--json',
      ]);
      expect(code, 1, reason: out);
      final j = jsonDecode(out) as Map<String, dynamic>;
      final writes = ((j['plan'] as Map)['prmWrites'] as List).cast<Map>();
      expect(writes.firstWhere((w) => w['field'] == 'spec.generated')['new'], [
        {
          'todo': 'tom_uam/uamdep110_alnb-negotiate',
          'flow': 'negotiation@tom_uam',
          'flowStatus': 'open',
          'status': 'not-started',
        },
      ]);
      expect(
        ((j['plan'] as Map)['update'] as List).cast<Map>().singleWhere(
          (u) => u['entry'] == 'DEP-5',
        )['fields'],
        {
          'processes': [
            {'process': 'tracking', 'owner': 'tom_uam', 'status': 'filed'},
          ],
        },
      );
      // Re-running plans nothing for it; the check still says the
      // negotiation is not available by the release.
      final again = await run([...base(), '--plan-out', planOut]);
      expect(again.$1, 1, reason: again.$2);
      expect(
        [
          for (final f
              in ((plan()['check'] as Map)['findings'] as List).cast<Map>())
            '${f['code']} ${f['entry']}',
        ],
        ['depNotAvailable DEP-5'],
      );
      expect(plan()['create'], isEmpty);
      expect(plan()['prmWrites'], isEmpty);
    },
  );

  test('a deleted candidate is proposed, never refiled', () async {
    write(
      '_ai/quests/tom_uam/todos.tom_uam.todo.yaml',
      _todoFile(_ownerTodos(candidate: false)),
    );
    write(
      '_ai/quests/tom_uam/todos-deleted.tom_uam.todo.yaml',
      _todoFile([
        {
          'id': _cand,
          'title': 'Tenant export API in tom_core',
          'status': 'in-progress',
          'source': '${_source}DEP-1',
          'deleted': '2027-02-10',
        },
      ]),
    );
    final (code, out, _) = await run([...base(), '--plan-out', planOut]);
    expect(code, 1, reason: out);
    expect(plan()['create'], isEmpty);
    final proposal = (plan()['proposals'] as List).cast<Map>().single;
    expect(proposal['kind'], 'todoDeleted');
    expect(proposal['options'], ['refile', 'markRefused']);
  });

  test('--dry-run writes nothing; --json answers the plan', () async {
    write(_prmRel, _prm([_dep1(), _dep('DEP-4', 'fork', 'PRV-PROV-3')]));
    final before = File(prm).readAsStringSync();
    final (code, out, _) = await run([
      ...base(),
      '--plan-out',
      planOut,
      '--dry-run',
      '--json',
    ]);
    expect(code, 1);
    final j = jsonDecode(out) as Map<String, dynamic>;
    expect(j['dryRun'], isTrue);
    expect(j['written'], isEmpty);
    expect((j['plan'] as Map)['create'], hasLength(3));
    expect(File(prm).readAsStringSync(), before);
    expect(File(planOut).existsSync(), isFalse);
  });

  test('--expected-revision refuses a PRM that moved', () async {
    final (code, out, err) = await run([
      ...base(),
      '--plan-out',
      planOut,
      '--expected-revision',
      'not-the-revision',
      '--json',
    ]);
    expect(code, 2);
    expect(err, contains('refused'));
    expect(
      ((jsonDecode(out) as Map)['refused'] as Map)['code'],
      'revisionConflict',
    );
    final revision = specDocumentRevision(File(prm).readAsStringSync());
    final ok = await run([
      ...base(),
      '--plan-out',
      planOut,
      '--expected-revision',
      revision,
    ]);
    expect(ok.$1, 0, reason: ok.$2);
  });

  test('a YAML error inside the dependency changes is refused as '
      'embeddedParse, nothing written', () async {
    final text = File(prm).readAsStringSync();
    final start = text.indexOf('    DEPCH dependencyChanges:');
    final end = text.indexOf('    IMPSET impactSet:');
    final broken = text.replaceRange(
      start,
      end,
      '    DEPCH dependencyChanges:\n'
      '      content:\n'
      '        - id: DEP-1\n'
      '          spec: [unclosed\n',
    );
    File(prm).writeAsStringSync(broken);
    final (code, out, _) = await run([
      ...base(),
      '--plan-out',
      planOut,
      '--json',
    ]);
    expect(code, 2);
    expect(
      ((jsonDecode(out) as Map)['refused'] as Map)['code'],
      'embeddedParse',
    );
    expect(File(prm).readAsStringSync(), broken);
    expect(File(planOut).existsSync(), isFalse);
  });

  test('exactly one of --plan-out and --applied, else a usage error', () async {
    expect((await run(base())).$1, 2);
    expect(
      (await run([...base(), '--plan-out', planOut, '--applied', 'x'])).$1,
      2,
    );
  });
}
