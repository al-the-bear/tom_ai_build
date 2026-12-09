// The semantic diff of two specification versions (RC-T1): `specDiff` and
// `specDiffMarkdown` over the release fixtures in `test/fixtures/release/`
// (copies of the conformance corpus's); the conformance tier
// `diff_cases.json` replays the same functions case by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/release';
const _fre = 'SBP/requirements/FRE-REQU-LST';
const _sbpName = 'a.sbp.tomspecs.yaml';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/release.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

SpecDocument _load(String name, String rootType) => SpecDocument.fromYaml(
  File('$_dir/$name').readAsStringSync(),
  buildSomMetaTree(_model, rootType: rootType),
);

SpecDocument _sbp() =>
    _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');

SpecDocument _prm() =>
    _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement');

SpecDocument _copy(SpecDocument d) => SpecDocument()..loadJson(d.toJson());

/// The changes of [to] against [from] (each one Blueprint), as JSON.
List<Map<String, Object?>> _changes(
  SpecDocument from,
  SpecDocument to, {
  SpecDiffMarks marks = SpecDiffMarks.accept,
  String? path,
}) => [
  for (final c in specDiff(
    _model,
    from: {_sbpName: from},
    to: {_sbpName: to},
    marks: marks,
    path: path,
  ).documents.single.changes)
    c.toJson(),
];

void main() {
  test('equal sides: no change, an empty diff', () {
    final d = specDiff(
      _model,
      from: {_sbpName: _sbp()},
      to: {_sbpName: _sbp()},
    );
    expect(d.isEmpty, isTrue);
    expect(d.counts, {
      'added': 0,
      'removed': 0,
      'moved': 0,
      'changed': 0,
      'total': 0,
    });
  });

  test('values: content, form fields by name, headlines, codeSpec, units; '
      'a changed text with its word diff, the change ids beside it', () {
    final to = _sbp()
      ..setContent('SBP/content', 'The Tom UAM Solution Blueprint, cut more.')
      ..setFormField('$_fre-1/content', 'statement', 'Tenant export v2')
      ..setFormField('$_fre-1/content', 'description', '')
      ..setFormField('$_fre-1/content', 'owner', 'platform')
      ..setHeadline('$_fre-2', 'Delegation expiry')
      ..setCodeSpec('$_fre-1', 'CsTenant')
      ..setUnits('$_fre-1', 'server');
    final changes = _changes(_sbp(), to);
    expect(
      [for (final c in changes) '${c['kind']} ${c['path']} ${c['field']}'],
      [
        'changed SBP/content null',
        'added $_fre-1 @codeSpec',
        'added $_fre-1 @units',
        'removed $_fre-1/content description',
        'added $_fre-1/content owner',
        'changed $_fre-1/content statement',
        'added $_fre-2 @headline',
      ],
    );
    final statement = changes.firstWhere((c) => c['field'] == 'statement');
    expect(statement, {
      'path': '$_fre-1/content',
      'kind': 'changed',
      'field': 'statement',
      'old': 'Tenant export',
      'new': 'Tenant export v2',
      'textDiff': 'Tenant export {++ v2 ++}',
      'changeIds': ['CHI-ITEM-1'],
    });
  });

  test('items: added, removed, a renamed section id; the values of an item '
      'added are not listed again', () {
    final to = _sbp();
    final added = to.addListItem('SBP/FPE-ITEM-LST', sectionId: 'FPE-ITEM-9');
    to
      ..setFormField('$added/content', 'name', 'Audit export')
      ..removeListItem('SBP/STAGE-STAG-LST-1')
      ..setItemSectionId('SBP/EXTINT-ITEM-LST-1', 'EXTINT-ITEM-5');
    expect(_changes(_sbp(), to), [
      {
        'path': 'SBP/EXTINT-ITEM-LST-1',
        'kind': 'changed',
        'field': '@sectionId',
        'old': 'EXTINT-ITEM-1',
        'new': 'EXTINT-ITEM-5',
      },
      {'path': added, 'kind': 'added'},
      {'path': 'SBP/STAGE-STAG-LST-1', 'kind': 'removed'},
    ]);
  });

  test('a moved and changed list item is both; the order is its moves', () {
    final to = _sbp()..moveListItem(_model, '$_fre-2', 0);
    to.setFormField('$_fre-1/content', 'statement', 'Delegation expiry v2');
    final changes = _changes(_sbp(), to);
    expect(
      [for (final c in changes) '${c['kind']} ${c['path']}'],
      ['moved $_fre-1', 'changed $_fre-1/content', 'moved $_fre-2'],
    );
    expect(changes.first['from'], '$_fre-2');
    expect(changes.first['to'], '$_fre-1');
  });

  test('an item moved to another list keeping its stored section id', () {
    const crit = 'FACRIT-CRIT-LST';
    final from = _sbp()
      ..setItemSectionId('$_fre-2/$crit-1', 'FACRIT-CRIT-AUDIT');
    final to = _copy(from);
    final moved = to.addListItem(
      '$_fre-1/$crit',
      sectionId: 'FACRIT-CRIT-AUDIT',
    );
    for (final f in ['given', 'when', 'then', 'origin']) {
      final v = from.formField('$_fre-2/$crit-1/content', f)!;
      to.setFormField('$moved/content', f, f == 'then' ? '$v at once' : v);
    }
    to.removeListItem('$_fre-2/$crit-1');
    expect(_changes(from, to), [
      {'path': moved, 'kind': 'moved', 'from': '$_fre-2/$crit-1', 'to': moved},
      {
        'path': '$moved/content',
        'kind': 'changed',
        'field': 'then',
        'old': 'the delegate loses access',
        'new': 'the delegate loses access at once',
        'textDiff': 'the delegate loses access {++ at once ++}',
      },
    ]);
  });

  test('an embedded entry changed by key', () {
    const path = 'PRM/dependencyChanges/content';
    final to = _prm();
    final deps = jsonDecode(jsonEncode(to.embedded(path))) as List;
    (deps.first as Map)['status'] = 'blocked';
    to.setEmbedded(path, deps, model: _model);
    final d = specDiff(
      _model,
      from: {'a.prm.tomspecs.yaml': _prm()},
      to: {'a.prm.tomspecs.yaml': to},
    );
    expect(d.documents.single.root, 'PRM');
    expect(
      [for (final c in d.documents.single.changes) c.toJson()],
      [
        {
          'path': path,
          'kind': 'changed',
          'field': '#DEP-1/status',
          'old': 'in-progress',
          'new': 'blocked',
        },
      ],
    );
  });

  test('the marks modes: accept (the clean new state), reject, keep', () {
    final to = _sbp();
    SpecChangeWriter(
      to,
      const SpecChangeContext(
        ['CHI-ITEM-3'],
        author: 'alice',
        at: '2027-03-01T10:00+01:00',
      ),
      model: _model,
    ).setFormField('$_fre-1/content', 'statement', 'Tenant export, signed');
    final accepted = _changes(_sbp(), to).single;
    expect(accepted['new'], 'Tenant export, signed');
    expect(accepted['changeIds'], ['CHI-ITEM-1', 'CHI-ITEM-3']);
    expect(_changes(_sbp(), to, marks: SpecDiffMarks.reject), isEmpty);
    final kept = _changes(_sbp(), to, marks: SpecDiffMarks.keep).single;
    expect(kept['new'], contains('{#CHI-ITEM-3}'));
  });

  test('--path keeps a subtree', () {
    final to = _sbp()
      ..setFormField('$_fre-1/content', 'statement', 'Tenant export v2')
      ..setFormField('$_fre-2/content', 'statement', 'Delegation expiry v2');
    expect(
      [for (final c in _changes(_sbp(), to, path: '$_fre-2')) c['path']],
      ['$_fre-2/content'],
    );
  });

  test('an empty side: every item and value added; a document of one side '
      'only is compared with nothing', () {
    final d = specDiff(_model, from: const {}, to: {_sbpName: _sbp()});
    final kinds = {for (final c in d.documents.single.changes) c.kind};
    expect(kinds, {SpecDiffChangeKind.added});
    final gone = specDiff(
      _model,
      from: {_sbpName: _sbp(), 'a.prm.tomspecs.yaml': _prm()},
      to: {_sbpName: _sbp()},
    );
    expect(
      [for (final x in gone.documents) x.document],
      [_sbpName, 'a.prm.tomspecs.yaml'],
    );
    expect(
      {for (final c in gone.documents.last.changes) c.kind},
      {SpecDiffChangeKind.removed},
    );
  });

  test('a field one side holds only is added or removed, never a conflict', () {
    final from = _sbp()..setFormField('$_fre-1/content', 'legacy', 'old');
    final to = _sbp()..setFormField('$_fre-1/content', 'successor', 'new');
    expect(
      [for (final c in _changes(from, to)) '${c['kind']} ${c['field']}'],
      ['removed legacy', 'added successor'],
    );
  });

  test('fragments are assembled first; overlapping fragments are refused', () {
    final whole = _sbp();
    final rest = _sbp()..removeValuesUnder('SBP/STAGE-STAG-LST');
    final stages = SpecDocument();
    for (final n in [1, 2]) {
      final item = stages.addListItem(
        'SBP/STAGE-STAG-LST',
        sectionId: 'STAGE-STAG-$n',
      );
      stages.setFormField(
        '$item/content',
        'name',
        n == 1 ? 'Stage 1' : 'Stage 2, piloted',
      );
    }
    final d = specDiff(
      _model,
      from: {_sbpName: whole},
      to: {_sbpName: rest, 'a.sbp.stages.tomspecs.yaml': stages},
    );
    expect(
      [for (final c in d.documents.single.changes) c.toJson()],
      [
        {
          'path': 'SBP/STAGE-STAG-LST-2/content',
          'kind': 'changed',
          'field': 'name',
          'old': 'Stage 2',
          'new': 'Stage 2, piloted',
          'textDiff': 'Stage {~~ 2 ~> 2, piloted ~~}',
        },
      ],
    );
    expect(
      () => specDiff(
        _model,
        from: {_sbpName: _sbp(), 'b.sbp.tomspecs.yaml': _sbp()},
        to: {_sbpName: _sbp()},
      ),
      throwsA(
        isA<SpecDiffRefusal>().having(
          (r) => r.code,
          'code',
          SpecDiffRefusalCode.fromDocuments,
        ),
      ),
    );
  });

  test('the report: per document and section, old, new and the diff', () {
    final to = _sbp()
      ..setFormField('$_fre-1/content', 'statement', 'Tenant export v2');
    final md = specDiffMarkdown(
      specDiff(
        _model,
        from: {_sbpName: _sbp()},
        to: {_sbpName: to},
        fromLabel: '1.0.0',
        toLabel: '1.1.0',
      ),
    );
    expect(
      md,
      '# Specification Diff\n'
      '\n'
      'From: 1.0.0\n'
      'To: 1.1.0\n'
      'Summary: 1 change(s): 0 added, 0 removed, 0 moved, 1 changed\n'
      '\n'
      '## $_sbpName (SBP)\n'
      '\n'
      '### `$_fre-1`\n'
      '\n'
      'Change ids: CHI-ITEM-1\n'
      '\n'
      '- **changed** `$_fre-1/content` `statement`\n'
      '  - Old: Tenant export\n'
      '  - New: Tenant export v2\n'
      '  - Diff: Tenant export {++ v2 ++}\n',
    );
  });
}
