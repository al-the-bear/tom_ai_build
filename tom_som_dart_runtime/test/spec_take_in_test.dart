// A take-in (`takeIn`): a released patch merged into a minor in work as
// marked changes, over the fixtures of `test/fixtures/change_marks/` and
// `test/fixtures/release/` (copies of the conformance corpus's): the base
// 1.0.0, the patch 1.0.2, the minor 1.1.0 in work. The conformance tier
// `take_in_cases.json` replays the same function case by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _cm = 'test/fixtures/change_marks';
const _rel = 'PRM/release/content';
const _fre1 = 'SBP/requirements/FRE-REQU-LST-1';
const _fre2 = 'SBP/requirements/FRE-REQU-LST-2';
const _terq1 = 'SBP/requirements/TERQ-REQU-LST-1';
const _at = '2027-03-01T10:00+01:00';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_cm/change_marks.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

/// A fixture document, plain (no embedded binding: the fixtures carry no
/// schemas).
SpecDocument _load(String file, String root) => SpecDocument()
  ..loadJson(
    SpecDocument.fromYaml(
      File(file).readAsStringSync(),
      buildSomMetaTree(_model, rootType: root),
    ).toJson(),
  );

SpecDocument _sbp() =>
    _load('$_cm/change_marks.sbp.tomspecs.yaml', 'D00SolutionBlueprint');

SpecDocument _prm(String version, String kind, String status, String base) =>
    _load(
        'test/fixtures/release/release.prm.tomspecs.yaml',
        'D14ProductReleaseManagement',
      )
      ..setFormField(_rel, 'version', version)
      ..setFormField(_rel, 'kind', kind)
      ..setFormField(_rel, 'status', status)
      ..setFormField(_rel, 'base', base);

SpecChangeWriter _writer(SpecDocument d, String item) => SpecChangeWriter(
  d,
  SpecChangeContext([item], author: 'alice', at: _at),
  model: _model,
);

SpecTakeInSide _release() {
  final sbp = _sbp();
  _writer(sbp, 'CHI-ITEM-3').setFormField(
    '$_fre1/content',
    'description',
    'A tenant administrator exports the whole tenant.',
  );
  return SpecTakeInSide({
    'a.sbp.tomspecs.yaml': sbp,
  }, _prm('1.1.0', 'minor', 'inWork', '1.0.0'));
}

SpecTakeInSide _from([void Function(SpecDocument)? more]) {
  final sbp = _sbp()
    ..setFormField('$_fre2/content', 'statement', 'Delegation expiry at noon')
    ..setChanges(_fre2, ['CHI-ITEM-6'])
    ..setFormField('$_terq1/content', 'statement', 'Signed and dated archives');
  more?.call(sbp);
  return SpecTakeInSide({
    'a.sbp.tomspecs.yaml': sbp,
  }, _prm('1.0.2', 'patch', 'released', '1.0.0'));
}

SpecTakeInSide _base() => SpecTakeInSide({
  'a.sbp.tomspecs.yaml': _sbp(),
}, _prm('1.0.0', 'minor', 'released', ''));

SpecTakeInResult _take({
  SpecTakeInSide? release,
  SpecTakeInSide? from,
  SpecTakeInSide? base,
  Map<String, Object?>? impact,
  int? phase,
}) => takeIn(
  _model,
  release: release ?? _release(),
  from: from ?? _from(),
  base: base ?? _base(),
  date: '2027-03-01',
  author: 'alice',
  at: _at,
  impact: impact,
  phase: phase,
);

void main() {
  test('marks name the qualified items; a third release keeps its own; the '
      'release\'s own mark stays; takenIn and the release checks agree', () {
    final r = _take();
    final doc = r.documents['a.sbp.tomspecs.yaml']!;
    expect(
      doc.formField('$_fre2/content', 'statement'),
      contains('{#1.0.2:CHI-ITEM-6}'),
    );
    expect(doc.changes(_fre2), ['1.0.2:CHI-ITEM-6']);
    // TERQ-REQU-1 names CHI-ITEM-5 and 1.0.1:CHI-ITEM-4 in the patch.
    expect(
      doc.formField('$_terq1/content', 'statement'),
      contains('{#1.0.2:CHI-ITEM-5,1.0.1:CHI-ITEM-4}'),
    );
    expect(
      doc.formField('$_fre1/content', 'description'),
      contains('{#CHI-ITEM-3}'),
    );
    final prm = r.prm!;
    final release = specReleaseOfPrm(_model, prm)!.release;
    expect([for (final t in release.takenIn) t.version], ['1.0.1', '1.0.2']);
    // The qualified items are of a release taken in: no unnamed change.
    final findings = releaseChecks(
      SpecDocumentSet(_model, {'a.sbp.tomspecs.yaml': doc, 'prm': prm}),
    );
    expect(
      findings.where(
        (f) =>
            f.code == SpecReleaseFindingCode.prmUnnamedChange &&
            '${f.concerns}'.contains('1.0.2'),
      ),
      isEmpty,
    );
    expect(r.impactChecked, isFalse);
    expect(r.changedPaths, isNotEmpty);
    expect(r.checks, isNotNull);
  });

  test('a value both changed differently: the release\'s value and a block, '
      'decided as a review round decides it', () {
    final r = _take(
      from: _from(
        (d) => d
          ..setFormField('$_fre1/content', 'description', 'An admin exports.')
          ..setChanges(_fre1, ['CHI-ITEM-1', 'CHI-ITEM-9']),
      ),
    );
    expect(r.conflictCount, 1);
    final doc = r.documents['a.sbp.tomspecs.yaml']!;
    expect(
      doc.formField('$_fre1/content', 'description'),
      contains('{#CHI-ITEM-3}'),
    );
    for (final p in doc.contentPaths.toList()) {
      doc.setContent(
        p,
        doc.content(p)!.replaceAll('> **Decision:**', '> **Decision:** (b)'),
      );
    }
    SpecReviewAnnotations(doc).removeAllAnnotations();
    expect(doc.formField('$_fre1/content', 'description'), 'An admin exports.');
  });

  test('the overlap report against the impact set', () {
    final r = _take(
      impact: {
        'written': [
          {'path': _fre2},
        ],
        'reliedOn': [
          {'path': 'SBP/EXTINT-ITEM-LST'},
        ],
      },
    );
    expect(r.impactChecked, isTrue);
    expect(
      [for (final o in r.overlaps) '${o.overlap} ${o.root} ${o.section}'],
      ['written SBP $_fre2'],
    );
  });

  test('refusals; a version taken in already answers nothing new', () {
    SpecTakeInRefusalCode? code(SpecTakeInResult Function() f) {
      try {
        f();
      } on SpecTakeInRefusal catch (e) {
        return e.code;
      }
      return null;
    }

    final initial = _release();
    initial.prm.setFormField(_rel, 'kind', 'initial');
    expect(code(() => _take(release: initial)), SpecTakeInRefusalCode.noBase);
    expect(code(() => _take(phase: 4)), SpecTakeInRefusalCode.pastPhase3);
    expect(code(() => _take(phase: 3)), isNull);
    final inWork = _from();
    inWork.prm.setFormField(_rel, 'status', 'inWork');
    expect(code(() => _take(from: inWork)), SpecTakeInRefusalCode.notReleased);
    final minor = _from();
    minor.prm.setFormField(_rel, 'kind', 'minor');
    expect(
      code(() => _take(from: minor)),
      SpecTakeInRefusalCode.wrongDirection,
    );
    final other = _base();
    other.prm.setFormField(_rel, 'version', '0.9.0');
    expect(code(() => _take(base: other)), SpecTakeInRefusalCode.baseMismatch);
    expect(
      code(
        () => _take(
          release: SpecTakeInSide(_release().documents, SpecDocument()),
        ),
      ),
      SpecTakeInRefusalCode.prmInvalid,
    );
    final again = _from();
    again.prm.setFormField(_rel, 'version', '1.0.1');
    final r = _take(from: again);
    expect(r.alreadyTakenIn, isTrue);
    expect(r.changed, isEmpty);
  });

  test('results flow forward only', () {
    SpecReleasePart part(String v, String kind) =>
        specReleaseOfPrm(_model, _prm(v, kind, 'released', '1.0.0'))!.release;
    expect(
      takeInFlowsForward(part('1.0.2', 'patch'), part('1.1.0', 'minor')),
      isTrue,
    );
    expect(
      takeInFlowsForward(part('1.0.3', 'emergency'), part('1.1.0', 'minor')),
      isTrue,
    );
    expect(
      takeInFlowsForward(part('1.4.0', 'minor'), part('2.0.0', 'major')),
      isTrue,
    );
    expect(
      takeInFlowsForward(part('1.1.1', 'emergency'), part('1.1.2', 'patch')),
      isTrue,
    );
    expect(
      takeInFlowsForward(part('1.0.2', 'minor'), part('1.1.0', 'minor')),
      isFalse,
    );
    expect(
      takeInFlowsForward(part('2.0.1', 'patch'), part('1.1.0', 'minor')),
      isFalse,
    );
    expect(
      takeInFlowsForward(part('2.1.0', 'minor'), part('2.0.0', 'major')),
      isFalse,
    );
    expect(
      takeInFlowsForward(part('1.0.1', 'patch'), part('1.0.2', 'emergency')),
      isFalse,
    );
  });
}
