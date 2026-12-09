// Release views and notes over the release fixtures in
// `test/fixtures/release/` (copies of the conformance corpus's): the
// features a release delivers (`releaseViewFeatures`) and its notes
// (`releaseNotes`). The conformance tier `release_views_cases.json` replays
// the view filter and the trace case by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/release';
const _rel = 'PRM/release/content';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/release.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

SpecDocument _load(String name, String root) => SpecDocument.fromYaml(
  File('$_dir/$name').readAsStringSync(),
  buildSomMetaTree(_model, rootType: root),
);

SpecRelease _release([void Function(SpecDocument)? edit]) {
  final prm = _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement');
  edit?.call(prm);
  return SpecRelease.read(
    SpecDocumentSet(_model, {
      'prm': prm,
      'sbp': _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint'),
    }),
  )!;
}

void main() {
  test('the features a release delivers: a moved item delivers none', () {
    expect(releaseViewFeatures(_release()), ['FPE-ITEM-1']);
    final moved = _release(
      (d) => d.setFormField('PRM/CHI-ITEM-LST-1/content', 'status', 'moved'),
    );
    expect(releaseViewFeatures(moved), isEmpty);
  });

  test('the notes of a release in work: the change set, no delivery', () {
    final n = releaseNotes(_release());
    expect(n.version, '1.1.0');
    expect(n.released, isFalse);
    expect(
      [for (final i in n.items) '${i.id} ${i.category} ${i.status}'],
      [
        'CHI-ITEM-1 cFeature specified',
        'CHI-ITEM-2 fDefect realized',
        'CHI-ITEM-3 dFix taken',
        'CHI-ITEM-4 aRequest moved',
        'CHI-ITEM-5 bInternal delivered',
        'CHI-ITEM-6 dFix proposed',
      ],
    );
    expect(n.items.first.title, 'Tenant export');
    expect(n.delivered, isEmpty);
    expect(n.notDelivered, isEmpty);
    expect(n.diff, isNull);
  });

  test('the notes of a released release: delivered and not, the diff '
      'summary', () {
    final before = _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint');
    final after = _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint')
      ..setContent('SBP/content', 'Changed.');
    final diff = specDiff(
      _model,
      from: {'sbp': before},
      to: {'sbp': after},
      fromLabel: '1.0.0',
      toLabel: '1.1.0',
    );
    final n = releaseNotes(
      _release((d) => d.setFormField(_rel, 'status', 'released')),
      diff: diff,
    );
    expect(n.released, isTrue);
    expect([for (final i in n.delivered) i.id], ['CHI-ITEM-5']);
    expect(n.notDelivered, hasLength(5));
    expect(n.diff!.single.counts['changed'], 1);
    expect(n.diff!.single.sections, hasLength(1));
  });

  test('an initial development lists the change set only', () {
    final n = releaseNotes(
      _release((d) => d.setFormField(_rel, 'kind', 'initial')),
      diff: specDiff(
        _model,
        from: const {},
        to: {'sbp': _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint')},
        fromLabel: '',
        toLabel: '1.0.0',
      ),
    );
    expect(n.diff, isNull);
    expect(n.items, hasLength(6));
  });
}
