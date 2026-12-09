// The three-way merge of two versions of a specification (`mergeThreeWay`,
// `splitIntoFragments`) over the change-marks document of
// `test/fixtures/change_marks/` (copies of the conformance corpus's): its
// conflict blocks decided and applied as a review round applies them, the
// ids numbered after ours, the inputs left as they were, the options. The
// conformance tier `three_way_merge_cases.json` replays every structural and
// value case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/change_marks';
const _fre1 = 'SBP/requirements/FRE-REQU-LST-1';
const _scope = 'SBP/SCOPE';
const _tasks = 'SBP/tasks/content';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/change_marks.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

final Map<String, Object?> _json = SpecDocument.fromYaml(
  File('$_dir/change_marks.sbp.tomspecs.yaml').readAsStringSync(),
  buildSomMetaTree(_model, rootType: 'D00SolutionBlueprint'),
).toJson();

/// The fixture document, plain: without the embedded binding, whose schema
/// the fixtures do not carry.
SpecDocument _doc() =>
    SpecDocument()..loadJson(jsonDecode(jsonEncode(_json)) as Map);

SpecThreeWayResult _merge(
  void Function(SpecDocument) ours,
  void Function(SpecDocument) theirs, {
  String? path,
}) {
  final o = _doc(), t = _doc();
  ours(o);
  theirs(t);
  return mergeThreeWay(
    _doc(),
    o,
    t,
    SpecThreeWayOptions(model: _model, path: path),
  );
}

/// [doc] with every conflict decided [letter], then applied.
SpecDocument _decide(SpecDocument doc, String letter) {
  for (final p in doc.contentPaths.toList()) {
    doc.setContent(
      p,
      doc
          .content(p)!
          .replaceAll('> **Decision:**', '> **Decision:** ($letter)'),
    );
  }
  SpecReviewAnnotations(doc).removeAllAnnotations();
  return doc;
}

String _tasksText(String t1Title) =>
    '- id: T-1\n  title: $t1Title\n  description: Write the export to the '
    'audit log.\n  status: open\n  due: 2027-03-01\n  details:\n    '
    'rationale: Auditors ask for it.\n    owner: platform\n- id: T-2\n  '
    'title: Expiry job\n  description: Run the expiry job every hour.\n  '
    'status: open\n  due: 2027-03-15';

void main() {
  test(
    'every kind of conflict applies its decision as a review round does',
    () {
      final r = _merge(
        (d) => d
          ..setContent(
            _scope,
            'The release covers the export.\n\nSessions expire after 15 '
            'minutes.',
          )
          ..setFormField('$_fre1/content', 'description', 'Ours.')
          ..setFormField('$_fre1/content', 'effort', '5')
          ..setContent(_tasks, _tasksText('Export audit (ours)')),
        (d) => d
          ..setContent(
            _scope,
            'The release covers the export.\n\nSessions expire after 60 '
            'minutes.',
          )
          ..setFormField('$_fre1/content', 'description', 'Theirs.')
          ..setFormField('$_fre1/content', 'effort', '13')
          ..setContent(_tasks, _tasksText('Export audit (theirs)')),
      );
      expect(
        [for (final c in r.report.conflicts) '${c.topic} ${c.field ?? ''}'],
        unorderedEquals([
          'Conflicting changes description',
          'Value changed effort',
          'Conflicting changes ',
          'Conflicting changes ',
        ]),
      );
      // Before a decision the base values stand.
      expect(r.merged.formField('$_fre1/content', 'effort'), '8');
      final theirs = _decide(r.merged, 'b');
      expect(theirs.formField('$_fre1/content', 'description'), 'Theirs.');
      expect(theirs.formField('$_fre1/content', 'effort'), '13');
      expect(
        theirs.content(_scope),
        'The release covers the export.\n\nSessions expire after 60 minutes.',
      );
      expect(theirs.content(_tasks), contains('Export audit (theirs)'));
      expect(theirs.content('SBP/content'), isNot(contains('X-')));
    },
  );

  test('a codeSpec changed differently applies to the heading', () {
    final r = _merge(
      (d) => d.setCodeSpec(_fre1, 'CsOurs'),
      (d) => d.setCodeSpec(_fre1, 'CsTheirs'),
    );
    expect(r.report.conflicts.single.field, 'codeSpec');
    expect(r.merged.codeSpec(_fre1), isNull);
    final decided = _decide(r.merged, 'b');
    expect(decided.codeSpec(_fre1), 'CsTheirs');
  });

  test('conflict ids follow the highest X-<n> ours holds; the inputs stay '
      'as they were; labels name the sides', () {
    final o = _doc()
      ..setContent(
        'SBP/content',
        'The blueprint.\n\n> ⚖️ **X-7 — Conflicting changes:** SBP/content\n'
            '> - (base) a\n> - (a) **alice:** b\n>\n> **Decision:**',
      )
      ..setFormField('$_fre1/content', 'statement', 'Ours');
    final t = _doc()..setFormField('$_fre1/content', 'statement', 'Theirs');
    final before = jsonEncode(o.toJson());
    final r = mergeThreeWay(
      _doc(),
      o,
      t,
      SpecThreeWayOptions(
        model: _model,
        oursLabel: 'line_1_x',
        theirsLabel: 'line_2_x',
      ),
    );
    expect(r.report.conflicts.single.id, 'X-8');
    expect(
      r.merged.content('$_fre1/content'),
      contains('(a) **line_1_x:** Ours'),
    );
    expect(jsonEncode(o.toJson()), before);
    expect(r.clean, isFalse);
  });

  test('a clean merge reports what it took from each side', () {
    final r = _merge(
      (d) => d.setFormField('$_fre1/content', 'statement', 'Ours'),
      (d) => d
        ..setFormField('$_fre1/content', 'description', 'Theirs')
        ..removeListItem('SBP/STAGE-STAG-LST-1'),
    );
    expect(r.clean, isTrue);
    expect(
      [for (final m in r.report.merged) '${m.field} ${m.from}'],
      ['description theirs', 'statement ours'],
    );
    expect(r.report.removed.single.path, 'SBP/STAGE-STAG-LST-1');
    expect(r.merged.listItems('SBP/STAGE-STAG-LST'), hasLength(1));
  });

  test('--path takes their changes at or below it only', () {
    final r = _merge(
      (_) {},
      (d) => d
        ..setFormField('$_fre1/content', 'description', 'Theirs')
        ..setContent(_scope, 'Theirs.'),
      path: 'SBP/requirements',
    );
    expect(r.merged.formField('$_fre1/content', 'description'), 'Theirs');
    expect(r.merged.content(_scope), _doc().content(_scope));
  });

  test('fragments: written back to the fragment holding each value', () {
    final a = _doc()..removeValuesUnder('SBP/requirements');
    final b = _doc();
    for (final p in b.contentPaths.toList()) {
      if (!p.startsWith('SBP/requirements')) b.setContent(p, '');
    }
    for (final l in [
      'SBP/FPE-ITEM-LST',
      'SBP/STAGE-STAG-LST',
      'SBP/SHSEC-SHAR-LST',
      'SBP/EXTINT-ITEM-LST',
    ]) {
      b.removeValuesUnder(l);
    }
    final fragments = {'a': a, 'b': b};
    final ours = SpecDocument.assemble(fragments).document!;
    final t = _doc()..setFormField('$_fre1/content', 'statement', 'Theirs');
    final r = mergeThreeWay(
      _doc(),
      ours,
      t,
      SpecThreeWayOptions(model: _model),
    );
    final back = splitIntoFragments(_model, r.merged, fragments);
    expect(back['b']!.formField('$_fre1/content', 'statement'), 'Theirs');
    expect(back['a']!.formField('$_fre1/content', 'statement'), isNull);
    expect(back['a']!.content(_scope), _doc().content(_scope));
    expect(
      jsonEncode(SpecDocument.assemble(back).document!.toJson()),
      jsonEncode(r.merged.toJson()),
    );
  });
}
