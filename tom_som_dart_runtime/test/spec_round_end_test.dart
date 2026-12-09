// The end of a review round (`tom_specs_release_cycles.md` §RCY-MRK-RND):
// `compareSpecVersions` on every kind of change and `roundEnd` over the
// release fixtures in `test/fixtures/release/` (copies of the conformance
// corpus's, held equal by `tom_som_conformance/tool/check_corpus_copies.dart`);
// the conformance tier `round_end_cases.json` replays the same functions case
// by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/release';
const _rel = 'PRM/release/content';
const _fre = 'SBP/requirements/FRE-REQU-LST';
const _at = '2027-03-01T10:00+01:00';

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

SpecDocument _prm([Map<String, String> fields = const {}]) {
  final d = _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement');
  fields.forEach((k, v) => d.setFormField(_rel, k, v));
  return d;
}

SpecChangeWriter _writer(SpecDocument d, [String item = 'CHI-ITEM-3']) =>
    SpecChangeWriter(
      d,
      SpecChangeContext([item], author: 'alice', at: _at),
      model: _model,
    );

/// The changes of [to] against the fixture, as `kind what path field`.
List<String> _changes(SpecDocument to, {SpecCompareView? view}) => [
  for (final c in compareSpecVersions(
    _sbp(),
    to,
    model: _model,
    view: view ?? SpecCompareView.release,
  ).changes)
    '${c.kind.name} ${c.what.name} ${c.path}${c.field == null ? '' : ' ${c.field}'}',
];

void main() {
  group('compareSpecVersions', () {
    test('equal versions compare empty', () {
      expect(compareSpecVersions(_sbp(), _sbp(), model: _model).isEmpty, true);
    });

    test(
      'values: content, form fields by name, headlines, codeSpec, units',
      () {
        final d = _sbp()
          ..setContent('SBP/content', 'The Blueprint, cut further.')
          ..setFormField('$_fre-1/content', 'statement', 'Tenant export v2')
          ..setFormField('$_fre-1/content', 'description', '')
          ..setFormField('$_fre-1/content', 'owner', 'platform')
          ..setHeadline('$_fre-2', 'Delegation expiry')
          ..setCodeSpec('$_fre-1', 'CsTenant')
          ..setUnits('$_fre-1', 'server');
        expect(_changes(d), [
          'changed content SBP/content',
          'added codeSpec $_fre-1 @codeSpec',
          'added units $_fre-1 @units',
          'removed formField $_fre-1/content description',
          'added formField $_fre-1/content owner',
          'changed formField $_fre-1/content statement',
          'added headline $_fre-2 @headline',
        ]);
        final c = compareSpecVersions(
          _sbp(),
          d,
          model: _model,
        ).changes.firstWhere((c) => c.field == 'statement');
        expect(c.section, '$_fre-1');
        expect(c.oldValue, 'Tenant export');
        expect(c.newValue, 'Tenant export v2');
      },
    );

    test('items by section id: added, removed, renamed, reordered', () {
      final d = _sbp();
      d.addListItem('SBP/FPE-ITEM-LST', sectionId: 'FPE-ITEM-9');
      d.removeListItem('SBP/STAGE-STAG-LST-1');
      d.setItemSectionId('SBP/EXTINT-ITEM-LST-1', 'EXTINT-ITEM-5');
      d.moveListItem(_model, '$_fre-2', 0);
      expect(_changes(d), [
        'changed itemId SBP/EXTINT-ITEM-LST-1',
        'added item SBP/FPE-ITEM-LST-3',
        'removed item SBP/STAGE-STAG-LST-1',
        'changed order $_fre',
      ]);
      final cmp = compareSpecVersions(_sbp(), d, model: _model);
      final order = cmp.changes.firstWhere(
        (c) => c.what == SpecVersionValueKind.order,
      );
      expect(order.oldValue, 'FRE-REQU-1,FRE-REQU-2');
      expect(order.newValue, 'FRE-REQU-2,FRE-REQU-1');
      // The moved items' values are compared with their own.
      expect(cmp.renamed['$_fre-2'], '$_fre-1');
    });

    test('the release view: marks accepted, proposals and blocks are no '
        'change; the raw view sees them', () {
      final d = _sbp();
      _writer(d).setFormField('$_fre-1/content', 'statement', 'Tenant export!');
      d.setFormField(
        '$_fre-2/content',
        'description',
        'A delegation ends at the end of its validity window.{++ Soon.++}',
      );
      expect(_changes(d), ['changed formField $_fre-1/content statement']);
      expect(_changes(d, view: SpecCompareView.raw), [
        'changed formField $_fre-1/content statement',
        'changed formField $_fre-2/content description',
      ]);
    });

    test('embedded values by item key', () {
      final from = _prm(), to = _prm();
      const path = 'PRM/dependencyChanges/content';
      final deps = jsonDecode(jsonEncode(to.embedded(path))) as List;
      (deps.first as Map)['status'] = 'blocked';
      to.setEmbedded(path, deps, model: _model);
      final c = compareSpecVersions(from, to, model: _model).changes.single;
      expect(c.what, SpecVersionValueKind.content);
      expect(
        [for (final e in c.embedded!) e.toJson()],
        [
          {
            'kind': 'changed',
            'key': 'DEP-1',
            'pointer': '/status',
            'old': 'in-progress',
            'new': 'blocked',
          },
        ],
      );
    });
  });

  group('roundEnd', () {
    SpecRoundEnd end(SpecDocument to, {SpecDocument? prm, bool only = false}) =>
        roundEnd(
          _model,
          prm: prm ?? _prm(),
          from: {'a.sbp.tomspecs.yaml': _sbp()},
          to: {'a.sbp.tomspecs.yaml': to},
          round: 'round-1',
          step: '03_review',
          fromCommit: 'a1',
          toCommit: 'b2',
          reportOnly: only,
        );

    test('marked and unmarked changes; the marks removed, the ids and '
        'proposals kept', () {
      final d = _sbp();
      _writer(d).setFormField('$_fre-1/content', 'statement', 'Tenant export!');
      d.setFormField('$_fre-2/content', 'statement', 'By hand');
      d.setFormField(
        '$_fre-2/content',
        'description',
        'A delegation ends at the end of its validity window.{++ Soon.++}',
      );
      final r = end(d);
      expect([for (final c in r.changes) c.unattributed], [false, true]);
      expect(r.changes.first.changeItems, ['CHI-ITEM-3']);
      expect(r.unattributedCount, 1);
      expect(r.sections.map((s) => s.chain), [
        'SBP > REQS > FRE-REQU-LST > FRE-REQU-1',
        'SBP > REQS > FRE-REQU-LST > FRE-REQU-2',
      ]);
      expect(r.sections.first.now, contains('{#CHI-ITEM-3}'));
      expect(r.sections.first.now, contains('changes="CHI-ITEM-1,CHI-ITEM-3"'));
      expect(r.report, startsWith('<!-- docspec: change-report/1.0 -->\n'));
      expect(r.data['summary'], {
        'changes': 2,
        'sections': 2,
        'unattributed': 1,
      });

      final clean = r.cleaned['a.sbp.tomspecs.yaml']!;
      expect(clean.formField('$_fre-1/content', 'statement'), 'Tenant export!');
      expect(clean.changes('$_fre-1'), ['CHI-ITEM-1', 'CHI-ITEM-3']);
      expect(
        clean.formField('$_fre-2/content', 'description'),
        'A delegation ends at the end of its validity window.{++ Soon.++}',
      );
      expect(
        [for (final m in r.removed['a.sbp.tomspecs.yaml']!) m.toJson()],
        [
          {'path': '$_fre-1/content', 'field': 'statement'},
        ],
      );
    });

    test('reportOnly removes nothing', () {
      final d = _sbp();
      _writer(d).setFormField('$_fre-1/content', 'statement', 'Tenant export!');
      final r = end(d, only: true);
      expect(r.changes, hasLength(1));
      expect(r.cleaned, isEmpty);
    });

    test('refusals: no PRM, not in work', () {
      SpecRoundEndRefusalCode code(SpecDocument prm) {
        try {
          end(_sbp(), prm: prm);
        } on SpecRoundEndRefusal catch (e) {
          return e.code;
        }
        fail('not refused');
      }

      expect(code(_sbp()), SpecRoundEndRefusalCode.prmInvalid);
      expect(
        code(_prm({'status': 'released'})),
        SpecRoundEndRefusalCode.notInWork,
      );
    });

    test('the initial development records its changes, none unattributed', () {
      final d = _sbp()..setFormField('$_fre-2/content', 'statement', 'By hand');
      final r = end(d, prm: _prm({'kind': 'initial'}));
      expect(r.changes, hasLength(1));
      expect(r.changes.single.unattributed, isFalse);
      expect(r.unattributedCount, 0);
    });
  });
}
