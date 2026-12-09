// The consolidation of a major (`consolidate`, `tom_specs_release_cycles.md`
// §RCY-PRM-DLV) over the release fixtures in `test/fixtures/release/`
// (copies of the conformance corpus's): the corpus release document as the
// minor 1.1.0, released, beside the initial development. The conformance
// tier `consolidate_cases.json` replays the function case by case.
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

SpecRelease _release(void Function(SpecDocument) edit) {
  final prm = _load('release.prm.tomspecs.yaml', 'D14ProductReleaseManagement');
  edit(prm);
  return SpecRelease.read(
    SpecDocumentSet(_model, {
      'prm': prm,
      'sbp': _load('release.sbp.tomspecs.yaml', 'D00SolutionBlueprint'),
    }),
  )!;
}

void main() {
  final minor = _release((d) => d.setFormField(_rel, 'status', 'released'));
  final initial = _release(
    (d) => d
      ..setFormField(_rel, 'version', '1.0.0')
      ..setFormField(_rel, 'kind', 'initial')
      ..setFormField(_rel, 'status', 'released')
      ..setFormField(_rel, 'base', '')
      ..removeValuesUnder('PRM/CHI-ITEM-LST')
      ..removeValuesUnder('PRM/deliveryRecord'),
  );

  test('the delivered item, the switched-off feature, what is open', () {
    final c = consolidate([minor, initial]);
    expect(c.releases, ['1.0.0', '1.1.0']);
    expect(c.major, 1);
    expect(c.findings, isEmpty);
    // CHI-ITEM-5 is delivered; its feature-less internal change delivers no
    // feature.
    final i5 = c.items.firstWhere((i) => i.item == '1.1.0:CHI-ITEM-5');
    expect(i5.delivered, isTrue);
    expect(i5.lines, ['1.1']);
    // CHI-ITEM-6 replays an item of 1.0.2, a release not given.
    final i6 = c.items.firstWhere((i) => i.item == '1.1.0:CHI-ITEM-6');
    expect(i6.replaces, '1.0.2:CHI-ITEM-1');
    expect(c.items.firstWhere((i) => i.item == '1.0.2:CHI-ITEM-1').replayedBy, [
      '1.1.0:CHI-ITEM-6',
    ]);
    // FPE-ITEM-2 is switched off and delivered by no release.
    expect(
      [for (final s in c.notDelivered.switchedOff) s['feature']],
      ['FPE-ITEM-2'],
    );
    expect(c.features.firstWhere((f) => f.id == 'FPE-ITEM-2').switchedOffIn, [
      '1.1.0',
    ]);
    // Items taken or later not delivered.
    expect(
      [for (final n in c.notDelivered.items) n['item']],
      ['1.1.0:CHI-ITEM-1', '1.1.0:CHI-ITEM-2', '1.1.0:CHI-ITEM-3'],
    );
    expect([for (final d in c.openDependencyChanges) d['id']], ['DEP-1']);
  });

  test('a release in work is left out and reported', () {
    final inWork = _release((d) => d.setFormField(_rel, 'version', '1.2.0'));
    final c = consolidate([initial, minor, inWork]);
    expect(c.leftOut, ['prm']);
    expect(
      [for (final f in c.findings) f.code],
      [
        SpecConsolidationFindingCode.deliveredWithoutRelease,
        SpecConsolidationFindingCode.notReleased,
      ],
    );
  });

  test('releaseMinorLine', () {
    expect(releaseMinorLine('1.4.2'), '1.4');
    expect(releaseMinorLine(null), isNull);
  });
}
