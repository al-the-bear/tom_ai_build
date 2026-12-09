// The change-set tier of the conformance corpus (`tom_specs_release_cycles.md`
// §RCY-MOD, the planning of a release): `applyChangeSetOps` over the release
// tier's documents — `tom_som_conformance/corpus/change_set_cases.json`, its
// model `release.meta.json`, the documents `release/release.prm.tomspecs.yaml`
// (a minor release in work whose items stand in every status) and
// `release/release.sbp.tomspecs.yaml`; golden log
// `tom_som_conformance/golden/change_set/dart.log`. The Dart reference writes
// the case file and the log (`UPDATE_CORPUS=1` or `UPDATE_CHANGE_SET=1`); the
// TypeScript runtime replays the same file and writes
// `golden/change_set/typescript.log`, which must equal the Dart log.
//
// A case: `name`, `edits` (the release tier's edits, applied to the PRM before
// the operations: formField, embedded, removeItem), `blueprint` (bool: the
// Blueprint given), `ops` (SpecChangeSetOp.toJson each), and `expect`:
// `refused` ({code, message}: the whole call refused) or null; `result`
// (SpecChangeSetResult.toJson) or null; `changeSet` (every item of the new
// PRM, SpecChangeItem.toJson without `defect` and `path`) or null.
library;

import 'dart:convert';

import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'release_case_runner.dart';

/// The description of `change_set_cases.json`.
const changeSetCasesDescription =
    'The change set of a release written (tom_specs_release_cycles.md '
    '§RCY-MOD): applyChangeSetOps — add (the next number after the highest '
    'id, links sorted into features, requirements and stages), take, remove '
    '(proposed or taken; its id may be given again), drop and move (from '
    'specified on, the reason kept), all or nothing, every operation answered '
    'with its item, status, confirm flags (fixSized, urgent) or refusal '
    '(invalidOp, releaseClosed, initialDevelopment, kindRefusesCategory, '
    'featureBlocked, todoInSet, wrongStatus, unknownItem, unknownLink). The '
    'documents are the release tier\'s; replayed by the Dart and TypeScript '
    'runtimes; their logs are golden/change_set/<language>.log.';

const _prm = 'release.prm.tomspecs.yaml';
const _rel = 'PRM/release/content';
const _depch = 'PRM/dependencyChanges/content';

Map<String, Object?> _ff(String path, String field, String value) => {
  'op': 'formField',
  'document': _prm,
  'path': path,
  'field': field,
  'value': value,
};

Map<String, Object?> _kind(String kind) => _ff(_rel, 'kind', kind);

Map<String, Object?> _add(
  String todo,
  String category, {
  String title = 'A new item',
  String? source,
  List<String> links = const [],
  String? status,
}) => {
  'op': 'add',
  'todo': todo,
  'category': category,
  'title': title,
  'source': ?source,
  if (links.isNotEmpty) 'links': links,
  'status': ?status,
};

Map<String, Object?> _on(
  String op,
  String item, {
  String? reason,
  String? to,
}) => {'op': op, 'item': item, 'reason': ?reason, 'to': ?to};

/// Every case's inputs, in order. [ctx] reads the release document, whose
/// dependency change the blocked-feature case edits.
List<Map<String, Object?>> changeSetCaseInputs(ReleaseCaseContext ctx) {
  Map<String, Object?> c(
    String name,
    List<Map<String, Object?>> ops, {
    List<Map<String, Object?>> edits = const [],
    bool blueprint = true,
  }) => {'name': name, 'edits': edits, 'blueprint': blueprint, 'ops': ops};

  // DEP-1, still unavailable: its todo in progress, due after the planned
  // release.
  final dep = SpecRelease.read(
    SpecDocumentSet(ctx.model, {_prm: ctx.load(releasePrmFile)}),
  )!.dependencyChanges.single.entry;
  final blocked = jsonDecode(jsonEncode(dep)) as Map<String, Object?>;
  blocked['due'] = '2027-06-01';
  ((blocked['spec'] as Map)['generated'] as List).cast<Map>().single['status'] =
      'in-progress';
  final blockEdit = {
    'op': 'embedded',
    'document': _prm,
    'path': _depch,
    'value': [blocked],
  };

  return [
    c('add: proposed by default, links sorted, the next id', [
      _add(
        'tom_uam/exp2_x-export-audit',
        'C',
        title: 'Export audit',
        source: 'stage',
        links: ['FPE-ITEM-2', 'FRE-REQU-1', 'STAGE-STAG-2', 'TERQ-REQU-1'],
      ),
    ]),
    c('add taken without the Blueprint: the feature check not run', [
      _add(
        'tom_uam/fix9_x-typo',
        'D',
        title: 'A typo in the export',
        status: 'taken',
        links: ['FPE-ITEM-9'],
      ),
    ], blueprint: false),
    c('take a proposed item', [_on('take', 'CHI-ITEM-6')]),
    c('remove a taken and a proposed item; the freed id is given again', [
      _on('remove', 'CHI-ITEM-3'),
      _on('remove', 'CHI-ITEM-6'),
      _add('tom_uam/new1_x-again', 'B', source: 'team'),
    ]),
    c('drop a specified item, move a realized one: kept with the reason', [
      _on('drop', 'CHI-ITEM-1', reason: 'The export is out of scope.'),
      _on('move', 'CHI-ITEM-2', reason: 'Its test waits.', to: '1.2.0'),
    ]),
    c(
      'a patch takes an A item, flagged fixSized',
      [_add('tom_uam/req1_x-group-sync', 'A', source: 'request')],
      edits: [_kind('patch')],
    ),
    c(
      'an emergency takes a D and an F item, flagged urgent',
      [
        _add('tom_uam/fix1_x-lockout', 'D'),
        _add('tom_uam/def1_x-crash', 'F', source: 'issue'),
        _on('take', 'CHI-ITEM-6'),
      ],
      edits: [_kind('emergency')],
    ),
    c(
      'kindRefusesCategory: a patch takes no B item',
      [_add('tom_uam/int1_x-refactor', 'B')],
      edits: [_kind('patch')],
    ),
    c(
      'kindRefusesCategory: an emergency takes no A item',
      [_add('tom_uam/req2_x-request', 'A')],
      edits: [_kind('emergency')],
    ),
    c('kindRefusesCategory: a minor takes no E item', [
      _add('tom_uam/core1_x-idea', 'E'),
    ]),
    c(
      'a major takes an E item',
      [_add('tom_uam/core1_x-idea', 'eCoreIdea', title: 'The core idea')],
      edits: [_kind('major')],
    ),
    c(
      'releaseClosed: a released release',
      [_on('take', 'CHI-ITEM-6')],
      edits: [_ff(_rel, 'status', 'released')],
    ),
    c(
      'releaseClosed: a withdrawn release',
      [_add('tom_uam/x1_x-late', 'D')],
      edits: [_ff(_rel, 'status', 'withdrawn')],
    ),
    c(
      'initialDevelopment: the initial development has no change set',
      [_add('tom_uam/x2_x-first', 'D')],
      edits: [_kind('initial')],
    ),
    c(
      'featureBlocked: a C item on a feature a dependency change still '
      'blocks',
      [
        _add('tom_uam/feat1_x-export', 'C', links: ['FPE-ITEM-1']),
      ],
      edits: [blockEdit],
    ),
    c(
      'the same without the Blueprint: not checked, applied',
      [
        _add('tom_uam/feat1_x-export', 'C', links: ['FPE-ITEM-1']),
      ],
      edits: [blockEdit],
      blueprint: false,
    ),
    c(
      'todoInSet: a todo an item names already, and one named twice',
      [
        _add('tom_uam/rev1_x-deadlines', 'D'),
        _add('tom_uam/new2_x-twice', 'D'),
        _add('tom_uam/new2_x-twice', 'F'),
      ],
      edits: [
        _ff('PRM/CHI-ITEM-LST-3/content', 'todo', 'tom_uam/rev1_x-deadlines'),
      ],
    ),
    c('wrongStatus: each operation on an item in the wrong status', [
      _on('remove', 'CHI-ITEM-1'),
      _on('drop', 'CHI-ITEM-6', reason: 'Not needed.'),
      _on('move', 'CHI-ITEM-4', reason: 'Again.', to: '1.3.0'),
      _on('take', 'CHI-ITEM-3'),
    ]),
    c('unknownItem', [_on('take', 'CHI-ITEM-99')]),
    c('unknownLink: no known prefix, and a feature the Blueprint lacks', [
      _add('tom_uam/l1_x-a', 'D', links: ['XYZ-1']),
      _add('tom_uam/l2_x-b', 'D', links: ['FPE-ITEM-9']),
    ]),
    c('invalidOp: each malformed operation', [
      {'op': 'rename', 'item': 'CHI-ITEM-1'},
      {'op': 'add', 'category': 'D', 'title': 'No todo'},
      _add('tom_uam/c1_x-g', 'G'),
      _add('tom_uam/s1_x-s', 'D', source: 'email'),
      _add('tom_uam/s2_x-s', 'D', status: 'specified'),
      _on('drop', 'CHI-ITEM-1'),
      _on('move', 'CHI-ITEM-2', reason: 'Later.'),
    ]),
    c('all or nothing: one refused operation writes nothing', [
      _add('tom_uam/ok1_x-fine', 'D'),
      _on('take', 'CHI-ITEM-99'),
    ]),
  ];
}

/// The outcome of case [c], as its `expect`.
Map<String, Object?> runChangeSetCase(
  Map<String, dynamic> c,
  ReleaseCaseContext ctx,
) {
  final docs = ctx.documents([
    releasePrmFile,
    releaseSbpFile,
  ], c['edits'] as List);
  final prm = docs[_prm]!;
  final before = jsonEncode(prm.toJson());
  try {
    final r = applyChangeSetOps(
      ctx.model,
      prm,
      [
        for (final o in (c['ops'] as List).cast<Map>())
          SpecChangeSetOp.fromJson(o),
      ],
      blueprint: c['blueprint'] == true
          ? docs['release.sbp.tomspecs.yaml']
          : null,
    );
    if (jsonEncode(prm.toJson()) != before) {
      throw StateError('applyChangeSetOps changed its input');
    }
    final out = r.prm;
    return {
      'refused': null,
      'result': r.toJson(),
      'changeSet': out == null
          ? null
          : [
              for (final i in SpecRelease.read(
                SpecDocumentSet(ctx.model, {_prm: out}),
              )!.changeItems)
                {...i.toJson()}
                  ..remove('defect')
                  ..remove('path'),
            ],
    };
  } on SpecChangeSetError catch (e) {
    return {'refused': e.toJson(), 'result': null, 'changeSet': null};
  }
}

/// The log format version.
const changeSetLogFormat = 1;

String _esc(String s) => s
    .replaceAll(r'\', r'\\')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r')
    .replaceAll('\t', r'\t');

/// The golden log of [cases].
String changeSetLog(List<Map<String, dynamic>> cases) {
  final b = StringBuffer()
    ..writeln('# TomSpecs SOM change set — corpus/change_set_cases.json.')
    ..writeln('# Dart and TypeScript must emit byte-identical output.')
    ..writeln('FORMAT\t$changeSetLogFormat');
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final e = (c['expect'] as Map).cast<String, Object?>();
    b.writeln('CASE\t$i\t${c['name']}');
    if (e['refused'] case final Map r) {
      b.writeln('REFUSED\t${r['code']}\t${_esc('${r['message']}')}');
      continue;
    }
    final result = (e['result'] as Map).cast<String, Object?>();
    b.writeln('RESULT\t${result['applied']}\t${result['featureCheck']}');
    for (final o in (result['ops'] as List).cast<Map>()) {
      b.writeln('OP\t${_esc(jsonEncode(o))}');
    }
    b.writeln(
      'CHANGESET\t${e['changeSet'] == null ? '-' : _esc(jsonEncode(e['changeSet']))}',
    );
  }
  return b.toString();
}

/// The file `change_set_cases.json`.
Map<String, Object?> buildChangeSetCases(ReleaseCaseContext ctx) => {
  'description': changeSetCasesDescription,
  'model': 'release.meta.json',
  'documents': [releasePrmFile, releaseSbpFile],
  'cases': [
    for (final c in changeSetCaseInputs(ctx))
      {
        ...c,
        'expect': jsonDecode(
          jsonEncode(
            runChangeSetCase(
              jsonDecode(jsonEncode(c)) as Map<String, dynamic>,
              ctx,
            ),
          ),
        ),
      },
  ],
};
