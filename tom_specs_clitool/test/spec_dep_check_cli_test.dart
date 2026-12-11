/// `tomspecs :spec-dep-check` end to end over a fixture workspace: the owner
/// quest `tom_uam` and two provider quests, `tom_core` (a candidate) and
/// `tom_billing` (a deleted change todo and a todo file that does not parse),
/// read from disk through `tom_todo_model`; the release document in a git
/// repository for `--since`; `--gate`, `--prm-set`, `--json` and the exit
/// codes. The finding codes themselves, each with a failing and a passing
/// case, are the conformance tier `dep_check_cases.json` of both runtimes.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/dep_check_todos.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _corpusPrm =
    '../tom_som_conformance/corpus/release/release.prm.tomspecs.yaml';

/// The DEP-1 entry, its candidate in `tom_core` reached through a pointer of
/// the same id in the owner quest; DEP-2, when [withDep2], filed as a change todo in
/// `tom_billing` that was deleted.
List<Map<String, Object?>> _deps({bool withDep2 = false}) => [
  {
    'id': 'DEP-1',
    'title': 'Tenant export API in tom_core',
    'description': 'The export endpoint the tenant export calls.',
    'status': 'in-progress',
    'due': '2027-03-15',
    'item_types': ['dependency-change'],
    'spec': {
      'provider': 'PRV-PROV-1',
      'form': 'candidate',
      'interface': 'IIS/externalInterfaces/EIE-INTE-LST-1',
      'neededBy': {
        'changeItems': ['CHI-ITEM-1'],
        'byContract': 'phase4',
      },
      'generated': [
        {
          'todo': 'tom_uam/cand_algs-tenant-export',
          'flow': 'candidate@tom_core',
          'flowStatus': 'accepted',
          'status': 'in-progress',
        },
      ],
    },
  },
  if (withDep2)
    {
      'id': 'DEP-2',
      'title': 'Invoice export in billing',
      'description': 'The invoice export the billing report reads.',
      'status': 'in-progress',
      'item_types': ['dependency-change'],
      'spec': {
        'provider': 'PRV-PROV-1',
        'form': 'change',
        'interface': 'IIS/externalInterfaces/EIE-INTE-LST-2',
        'neededBy': {
          'changeItems': ['CHI-ITEM-3'],
        },
      },
    },
];

/// The corpus `PRM` read with the model, each item still in the set naming
/// its todo, with the dependency changes [deps]; [version] its version.
String _prm(List<Map<String, Object?>> deps, {String version = '1.1.0'}) {
  final tree = buildSomMetaTree(
    somSpecModel,
    rootType: 'D14ProductReleaseManagement',
  );
  final d = SpecDocumentYaml.decode(
    File(_corpusPrm).readAsStringSync(),
    tree,
  ).document;
  d.setFormField('PRM/release/content', 'version', version);
  for (final n in [1, 2, 3, 5, 6]) {
    d.setFormField('PRM/CHI-ITEM-LST-$n/content', 'todo', 'tom_uam/ci$n');
  }
  d.setEmbedded('PRM/dependencyChanges/content', deps, model: somSpecModel);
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

void main() {
  late Directory root;
  late String prm;
  late String quests;

  void write(String path, String text) => File(p.join(root.path, path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  void git(List<String> args) {
    final r = Process.runSync('git', args, workingDirectory: root.path);
    if (r.exitCode != 0) throw StateError('git $args: ${r.stderr}');
  }

  Future<(int, String, String)> run(List<String> args) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runSpecDepCheck(args, out: out, err: err);
    return (code, out.toString(), err.toString());
  }

  Future<Map<String, dynamic>> json(List<String> args) async {
    final (_, out, _) = await run([...args, '--json']);
    return jsonDecode(out) as Map<String, dynamic>;
  }

  List<String> codes(Map<String, dynamic> j) => [
    for (final f in (j['findings'] as List).cast<Map>()) '${f['code']}',
  ];

  setUp(() {
    root = Directory.systemTemp.createTempSync('dep_check_cli_');
    prm = p.join(root.path, 'tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml');
    quests = p.join(root.path, '_ai/quests');
    write('tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml', _prm(_deps()));
    write(
      '_ai/quests/tom_uam/todos.tom_uam.todo.yaml',
      _todoFile([
        for (final (n, status) in [
          (1, 'in-progress'),
          (2, 'in-progress'),
          (3, 'not-started'),
          (5, 'completed'),
          (6, 'not-started'),
        ])
          {
            'id': 'ci$n',
            'title': 'Change item $n',
            'status': status,
            'change_item': 'tom_uam@1.1.0#CHI-ITEM-$n',
          },
        {
          'id': 'cand_algs-tenant-export',
          'ref': 'tom_core/cand_algs-tenant-export',
        },
      ]),
    );
    write(
      '_ai/quests/tom_core/todos.tom_core.todo.yaml',
      _todoFile([
        {
          'id': 'cand_algs-tenant-export',
          'title': 'Tenant export API',
          'status': 'in-progress',
          'source':
              'tomspecs:tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml#DEP-1',
          'processes': [
            {'process': 'candidate', 'status': 'accepted'},
          ],
        },
      ]),
    );
    git(['init', '-q']);
    git(['-c', 'user.email=t@t', '-c', 'user.name=t', 'add', '.']);
    git([
      '-c',
      'user.email=t@t',
      '-c',
      'user.name=t',
      'commit',
      '-q',
      '-m',
      'base',
    ]);
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('a clean release exits 0; a pointer carries its record', () async {
    final (code, out, _) = await run(['--prm', prm, '--quests-root', quests]);
    expect(out, contains('0 finding(s)'));
    expect(code, 0);
    final todos = readDepCheckTodos(DepCheckTodoSource(quests)).todos;
    final ptr = todos.firstWhere(
      (t) => t.ref == 'tom_uam/cand_algs-tenant-export',
    );
    expect(ptr.status, 'in-progress');
    expect(ptr.processes.single.status, 'accepted');
    expect(ptr.processes.single.owner, 'tom_core');
  });

  test('findings exit 1; --json answers {outcome, findings}', () async {
    write(
      '_ai/quests/tom_uam/todos.tom_uam.todo.yaml',
      _todoFile([
        {'id': 'ci1', 'title': 'x', 'status': 'in-progress'},
        {
          'id': 'cand_algs-tenant-export',
          'ref': 'tom_core/cand_algs-tenant-export',
        },
      ]),
    );
    final (code, _, _) = await run(['--prm', prm, '--quests-root', quests]);
    expect(code, 1);
    final j = await json(['--prm', prm, '--quests-root', quests]);
    expect(j['outcome'], 'findings');
    expect(codes(j), everyElement('ciNoTodo'));
  });

  test('a deleted generated todo and an unreadable file are findings, '
      'never a crash', () async {
    write(
      'tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml',
      _prm([
        ..._deps(),
        {
          ..._deps(withDep2: true).last,
          'spec': {
            ...(_deps(withDep2: true).last['spec'] as Map),
            'generated': [
              {'todo': 'tom_billing/inv', 'status': 'not-started'},
            ],
          },
        },
      ]),
    );
    write(
      '_ai/quests/tom_billing/todos-deleted.tom_billing.todo.yaml',
      _todoFile([
        {'id': 'inv', 'title': 'Invoice export', 'status': 'not-started'},
      ]),
    );
    write(
      '_ai/quests/tom_billing/todos.tom_billing.todo.yaml',
      'todos:\n  - id: [broken\n',
    );
    final j = await json(['--prm', prm, '--quests-root', quests]);
    expect(
      codes(j),
      containsAll(['todoFileUnreadable', 'depRefDeleted', 'depNotFiled']),
    );
    final unreadable = (j['findings'] as List).cast<Map>().firstWhere(
      (f) => f['code'] == 'todoFileUnreadable',
    );
    expect(unreadable['todo'], 'tom_billing/todos.tom_billing.todo.yaml');
  });

  test('--since excuses an entry the step is writing', () async {
    write(
      'tom_uam/releases/1.1.0/tom_uam.prm.tomspecs.yaml',
      _prm(_deps(withDep2: true)),
    );
    final without = await json(['--prm', prm, '--quests-root', quests]);
    expect(codes(without), contains('depNotFiled'));
    final since = await json([
      '--prm',
      prm,
      '--quests-root',
      quests,
      '--since',
      'HEAD',
    ]);
    expect(codes(since), isNot(contains('depNotFiled')));
  });

  test('--gate decides readiness: agreed at G3.2, available at G6.2', () async {
    final g3 = await json([
      '--prm',
      prm,
      '--quests-root',
      quests,
      '--gate',
      'G3.2',
    ]);
    expect(codes(g3), isNot(contains('depNotAvailable')));
    final g6 = await json([
      '--prm',
      prm,
      '--quests-root',
      quests,
      '--gate',
      'G6.2',
    ]);
    expect(codes(g6), contains('depNotAvailable'));
  });

  test('--prm-set accepts a todo two releases of the product share', () async {
    write(
      '_ai/quests/tom_core/todos.tom_core.todo.yaml',
      _todoFile([
        {
          'id': 'cand_algs-tenant-export',
          'title': 'Tenant export API',
          'status': 'in-progress',
          'source':
              'tomspecs:tom_uam/releases/1.2.0/tom_uam.prm.tomspecs.yaml#DEP-1',
          'processes': [
            {'process': 'candidate', 'status': 'accepted'},
          ],
        },
      ]),
    );
    final alone = await json(['--prm', prm, '--quests-root', quests]);
    expect(codes(alone), contains('depStateMismatch'));
    write(
      'tom_uam/releases/1.2.0/tom_uam.prm.tomspecs.yaml',
      _prm(_deps(), version: '1.2.0'),
    );
    final shared = await json([
      '--prm',
      prm,
      '--quests-root',
      quests,
      '--prm-set',
      p.join(root.path, 'tom_uam/releases/1.2.0/tom_uam.prm.tomspecs.yaml'),
    ]);
    expect(codes(shared), isNot(contains('depStateMismatch')));
  });

  test('a missing --prm is a usage error, exit 2', () async {
    final (code, _, err) = await run(['--quests-root', quests]);
    expect(code, 2);
    expect(err, contains('--prm is required'));
  });
}
