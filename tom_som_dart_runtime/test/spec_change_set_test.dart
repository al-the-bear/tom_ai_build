// The change set of a release written: `applyChangeSetOps` over the release
// tier's documents (`test/fixtures/release/`, copies of the conformance
// corpus's: a minor release in work whose items stand in every status); the
// conformance tier `change_set_cases.json` replays the same function case by
// case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

import 'release_case_runner.dart';

const _fixtures = 'test/fixtures';
const _prm = 'release.prm.tomspecs.yaml';
const _rel = 'PRM/release/content';

final ReleaseCaseContext _ctx = ReleaseCaseContext(
  _fixtures,
  SpecModel.fromJson(
    jsonDecode(File('$_fixtures/release/release.meta.json').readAsStringSync())
        as Map<String, dynamic>,
  ),
);

Map<String, SpecDocument> _docs([
  List<Map<String, Object?>> edits = const [],
]) => _ctx.documents([releasePrmFile, releaseSbpFile], edits);

Map<String, Object?> _kind(String kind) => {
  'op': 'formField',
  'document': _prm,
  'path': _rel,
  'field': 'kind',
  'value': kind,
};

SpecChangeSetResult _apply(
  List<Map<String, Object?>> ops, {
  List<Map<String, Object?>> edits = const [],
  bool blueprint = true,
}) {
  final docs = _docs(edits);
  return applyChangeSetOps(_ctx.model, docs[_prm]!, [
    for (final o in ops) SpecChangeSetOp.fromJson(o),
  ], blueprint: blueprint ? docs['release.sbp.tomspecs.yaml'] : null);
}

SpecChangeItem _item(SpecDocument prm, String id) => SpecRelease.read(
  SpecDocumentSet(_ctx.model, {_prm: prm}),
)!.changeItems.firstWhere((i) => i.id == id);

void main() {
  test('add writes every field; the item reads back as written', () {
    final r = _apply([
      {
        'op': 'add',
        'todo': 'tom_uam/exp2_x-export-audit',
        'category': 'C',
        'title': 'Export audit',
        'source': 'stage',
        'links': ['FPE-ITEM-2', 'FRE-REQU-1', 'STAGE-STAG-2', 'SECRQ-REQU-1'],
        'status': 'taken',
      },
    ]);
    expect(r.applied, isTrue);
    expect(r.featureCheck, 'run');
    final i = _item(r.prm!, 'CHI-ITEM-7');
    expect(i.title, 'Export audit');
    expect(i.category, 'cFeature');
    expect(i.todo, 'tom_uam/exp2_x-export-audit');
    expect(i.source, 'stage');
    expect(i.features, ['FPE-ITEM-2']);
    expect(i.requirements, ['FRE-REQU-1', 'SECRQ-REQU-1']);
    expect(i.stages, ['STAGE-STAG-2']);
    expect(i.status, 'taken');
    // Planning state: no heading change ids are written.
    expect(r.prm!.changesPaths, _docs()[_prm]!.changesPaths);
  });

  test('the category table, every kind and category through add', () {
    for (final kind in kReleaseKinds) {
      for (final MapEntry(key: letter, value: category)
          in kChangeCategoryLetters.entries) {
        final r = _apply(
          [
            {
              'op': 'add',
              'todo': 'q/$kind-$letter',
              'category': letter,
              'title': 'T',
            },
          ],
          edits: [_kind(kind)],
        );
        final o = r.ops.single;
        if (kind == 'initial') {
          expect(o.refused, SpecChangeSetRefusalCode.initialDevelopment);
        } else if (releaseCategoryCondition(kind, category) == null) {
          expect(
            o.refused,
            SpecChangeSetRefusalCode.kindRefusesCategory,
            reason: '$kind $letter',
          );
        } else {
          expect(o.refused, isNull, reason: '$kind $letter');
          expect(o.confirm, [
            if (kind == 'patch' && letter == 'A') 'fixSized',
            if (kind == 'emergency') 'urgent',
          ], reason: '$kind $letter');
        }
      }
    }
  });

  test('take, remove, drop and move; a removed id is given again', () {
    final r = _apply([
      {'op': 'take', 'item': 'CHI-ITEM-6'},
      {'op': 'remove', 'item': 'CHI-ITEM-6'},
      {'op': 'remove', 'item': 'CHI-ITEM-3'},
      {'op': 'drop', 'item': 'CHI-ITEM-1', 'reason': 'Out of scope.'},
      {'op': 'move', 'item': 'CHI-ITEM-5', 'to': '1.2.0', 'reason': 'Later.'},
      {'op': 'add', 'todo': 'q/again', 'category': 'D', 'title': 'Again'},
    ]);
    expect(r.applied, isTrue, reason: '${r.toJson()}');
    expect(
      [for (final o in r.ops) o.status],
      ['taken', 'removed', 'removed', 'dropped', 'moved', 'proposed'],
    );
    final prm = r.prm!;
    expect(_item(prm, 'CHI-ITEM-1').statusReason, 'Out of scope.');
    expect(_item(prm, 'CHI-ITEM-5').statusReason, 'to 1.2.0: Later.');
    expect(r.ops.last.item, 'CHI-ITEM-6');
    expect(
      SpecRelease.read(
        SpecDocumentSet(_ctx.model, {_prm: prm}),
      )!.changeItems.map((i) => i.id),
      ['CHI-ITEM-1', 'CHI-ITEM-2', 'CHI-ITEM-4', 'CHI-ITEM-5', 'CHI-ITEM-6'],
    );
  });

  test('all or nothing: a refused operation leaves the input as it was and '
      'answers no document; every operation is still answered', () {
    final docs = _docs();
    final before = jsonEncode(docs[_prm]!.toJson());
    final r = applyChangeSetOps(_ctx.model, docs[_prm]!, [
      SpecChangeSetOp.fromJson({
        'op': 'add',
        'todo': 'q/a',
        'category': 'D',
        'title': 'A',
      }),
      SpecChangeSetOp.fromJson({'op': 'take', 'item': 'CHI-ITEM-99'}),
      SpecChangeSetOp.fromJson({'op': 'take', 'item': 'CHI-ITEM-6'}),
    ]);
    expect(r.applied, isFalse);
    expect(r.prm, isNull);
    expect(
      [for (final o in r.ops) o.refused?.name],
      [null, 'unknownItem', null],
    );
    expect(jsonEncode(docs[_prm]!.toJson()), before);
  });

  test(
    'featureBlocked needs the Blueprint; without it the check is not run',
    () {
      final dep = SpecRelease.read(
        SpecDocumentSet(_ctx.model, {_prm: _docs()[_prm]!}),
      )!.dependencyChanges.single.entry;
      final blocked = jsonDecode(jsonEncode(dep)) as Map<String, Object?>;
      blocked['due'] = '2027-06-01';
      ((blocked['spec'] as Map)['generated'] as List)
              .cast<Map>()
              .single['status'] =
          'in-progress';
      final edits = [
        {
          'op': 'embedded',
          'document': _prm,
          'path': 'PRM/dependencyChanges/content',
          'value': [blocked],
        },
      ];
      final add = {
        'op': 'add',
        'todo': 'q/feat',
        'category': 'C',
        'title': 'Feature',
        'links': ['FPE-ITEM-1'],
      };
      expect(
        _apply([add], edits: edits).ops.single.refused,
        SpecChangeSetRefusalCode.featureBlocked,
      );
      final without = _apply([add], edits: edits, blueprint: false);
      expect(without.applied, isTrue);
      expect(without.featureCheck, 'notRun');
    },
  );

  test('a document without a release is refused whole', () {
    expect(
      () => applyChangeSetOps(_ctx.model, SpecDocument(), const []),
      throwsA(isA<SpecChangeSetError>()),
    );
  });
}
