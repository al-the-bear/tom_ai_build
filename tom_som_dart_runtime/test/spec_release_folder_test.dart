// A release folder created from its base (`tom_specs_release_cycles.md`
// §RCY-FLD-CRE): `createReleaseFolder` over the release fixtures in
// `test/fixtures/release/` (copies of the conformance corpus's, held equal by
// `tom_som_conformance/tool/check_corpus_copies.dart`); the conformance tier
// `release_folder_cases.json` replays the same function case by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/release';
const _sbpName = 'release.sbp.tomspecs.yaml';
const _prmName = 'release.prm.tomspecs.yaml';
const _rel = 'PRM/release/content';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/release.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

SpecDocument _load(String name, String rootType) => SpecDocument.fromYaml(
  File('$_dir/$name').readAsStringSync(),
  buildSomMetaTree(_model, rootType: rootType),
);

SpecDocument _sbp() => _load(_sbpName, 'D00SolutionBlueprint');

/// The fixture's PRM (the minor 1.1.0), released, then [edit]ed.
SpecDocument _prm([void Function(SpecDocument)? edit]) {
  final d = _load(_prmName, 'D14ProductReleaseManagement')
    ..setFormField(_rel, 'status', 'released');
  edit?.call(d);
  return d;
}

SpecReleaseFolderBase _base({
  SpecDocument? prm,
  Map<String, SpecDocument>? documents,
}) => SpecReleaseFolderBase(
  documents: documents ?? {_sbpName: _sbp()},
  prmName: _prmName,
  prm: prm ?? _prm(),
);

SpecReleaseFolder _create(
  String version,
  String kind, {
  SpecReleaseFolderBase? base,
  List<SpecRelease> releases = const [],
  String? line,
}) => createReleaseFolder(
  _model,
  product: 'tom_uam',
  version: version,
  kind: kind,
  line: line,
  base: base,
  releases: releases,
);

SpecReleaseFolderRefusalCode _refusal(void Function() f) {
  try {
    f();
  } on SpecReleaseFolderRefusal catch (e) {
    return e.code;
  }
  fail('not refused');
}

SpecRelease _release(String version, Map<String, String> fields) {
  final d = _prm((d) {
    d.setFormField(_rel, 'version', version);
    fields.forEach((k, v) => d.setFormField(_rel, k, v));
  });
  return SpecRelease.read(SpecDocumentSet(_model, {'$version/$_prmName': d}))!;
}

void main() {
  group('createReleaseFolder', () {
    test('a minor from a released base: the documents stripped, the base '
        'left as it was', () {
      final base = _base();
      final before = jsonEncode(base.documents[_sbpName]!.toJson());
      final prmBefore = jsonEncode(base.prm.toJson());
      final folder = _create('1.2.0', 'minor', base: base);
      final copy = folder.documents[_sbpName]!;
      expect(copy.changesPaths, isEmpty);
      expect(folder.stripped[_sbpName], [
        'SBP/requirements/FRE-REQU-LST-1',
        'SBP/requirements/FRE-REQU-LST-2/FACRIT-CRIT-LST-1',
        'SBP/requirements/TERQ-REQU-LST-1',
      ]);
      // Everything but the heading change ids is the base's.
      final stripped = base.documents[_sbpName]!.toJson()..remove('changes');
      expect(jsonEncode(copy.toJson()), jsonEncode(stripped));
      expect(jsonEncode(base.documents[_sbpName]!.toJson()), before);
      expect(jsonEncode(base.prm.toJson()), prmBefore);
    });

    test('the new PRM: the release part, no change set, the open state', () {
      final folder = _create('1.2.0', 'minor', base: _base());
      expect(folder.prmName, 'tom_uam.prm.tomspecs.yaml');
      final release = SpecRelease.read(
        SpecDocumentSet(_model, {folder.prmName: folder.prm}),
      )!;
      expect(release.release.product, 'tom_uam');
      expect(release.release.version, '1.2.0');
      expect(release.release.kind, 'minor');
      expect(release.release.line, '1.x');
      expect(release.release.status, 'planned');
      expect(release.release.base, '1.1.0');
      expect(release.release.tag, isNull);
      expect(release.changeItems, isEmpty);
      expect(release.deliveryRecord.present, isFalse);
      expect([for (final p in release.providers) p.id], ['PRV-PROV-1']);
      expect([for (final s in release.syncPoints) s.id], ['SYNPOI-SYNC-1']);
      expect(release.syncPoints.single.sharedSections, ['SHSEC-SHAR-1']);
      expect([for (final d in release.dependencyChanges) d.id], ['DEP-1']);
      expect(folder.prm.changesPaths, isEmpty);
    });

    test('finished dependency changes and reached sync points stay behind', () {
      final prm = _prm((d) {
        d.setFormField('PRM/SYNPOI-SYNC-LST-1/content', 'state', 'decided');
        final dep = (d.embedded('PRM/dependencyChanges/content') as List)
            .cast<Map<String, Object?>>()
            .single;
        d.setEmbedded('PRM/dependencyChanges/content', [
          {...dep, 'status': 'completed'},
        ], model: _model);
      });
      final folder = _create('1.1.1', 'patch', base: _base(prm: prm));
      expect(folder.carriedDependencyChanges, isEmpty);
      expect(folder.leftDependencyChanges, ['DEP-1']);
      expect(folder.carriedSyncPoints, isEmpty);
      expect(folder.leftSyncPoints, ['SYNPOI-SYNC-1']);
      expect(
        folder.prm.content('PRM/dependencyChanges/content'),
        anyOf(isNull, isEmpty),
      );
    });

    test('the initial development: no documents, no base', () {
      final folder = _create('1.0.0', 'initial');
      expect(folder.documents, isEmpty);
      expect(folder.release['base'], isNull);
      expect(folder.prm.formField(_rel, 'base'), isNull);
      expect(folder.prm.formField(_rel, 'status'), 'planned');
    });

    test('fragments are stripped one by one, under their own names', () {
      final registers = _sbp()..removeValuesUnder('SBP/requirements');
      final requirements = _sbp();
      for (final p in [
        'SBP/content',
        'SBP/FPE-ITEM-LST',
        'SBP/STAGE-STAG-LST',
        'SBP/SHSEC-SHAR-LST',
        'SBP/EXTINT-ITEM-LST',
      ]) {
        requirements.removeValuesUnder(p);
      }
      final folder = _create(
        '1.2.0',
        'minor',
        base: _base(
          documents: {
            'a.sbp.tomspecs.yaml': registers,
            'b.sbp.tomspecs.yaml': requirements,
          },
        ),
      );
      expect(folder.documents.keys, [
        'a.sbp.tomspecs.yaml',
        'b.sbp.tomspecs.yaml',
      ]);
      expect(folder.stripped.keys, ['b.sbp.tomspecs.yaml']);
      for (final d in folder.documents.values) {
        expect(d.changesPaths, isEmpty);
      }
    });

    test('an emergency beside a minor in work; a second minor refused', () {
      final releases = [
        _release('1.0.0', {
          'status': 'released',
          'kind': 'initial',
          'base': '',
        }),
        _release('1.1.0', {'status': 'inWork'}),
      ];
      final base = _base(
        prm: _prm((d) {
          d.setFormField(_rel, 'version', '1.0.0');
          d.setFormField(_rel, 'kind', 'initial');
          d.setFormField(_rel, 'base', '');
        }),
      );
      expect(
        _create(
          '1.0.1',
          'emergency',
          base: base,
          releases: releases,
        ).release['kind'],
        'emergency',
      );
      expect(
        _refusal(
          () => _create('1.2.0', 'minor', base: base, releases: releases),
        ),
        SpecReleaseFolderRefusalCode.lineInWork,
      );
      expect(
        _refusal(
          () => _create('1.1.0', 'minor', base: base, releases: releases),
        ),
        SpecReleaseFolderRefusalCode.versionUsed,
      );
    });

    test('the refusals of the request and the base', () {
      expect(
        _refusal(() => _create('1.2.0', 'hotfix', base: _base())),
        SpecReleaseFolderRefusalCode.kindInvalid,
      );
      expect(
        _refusal(() => _create('v1.2.0', 'minor', base: _base())),
        SpecReleaseFolderRefusalCode.versionInvalid,
      );
      expect(
        _refusal(() => _create('1.0.0', 'initial', base: _base())),
        SpecReleaseFolderRefusalCode.initialWithBase,
      );
      expect(
        _refusal(() => _create('1.2.0', 'minor')),
        SpecReleaseFolderRefusalCode.baseMissing,
      );
      expect(
        _refusal(
          () => _create(
            '1.2.0',
            'minor',
            base: _base(
              prm: _prm((d) => d.setFormField(_rel, 'status', 'withdrawn')),
            ),
          ),
        ),
        SpecReleaseFolderRefusalCode.baseNotReleased,
      );
      expect(
        _refusal(() => _create('1.1.0', 'patch', base: _base())),
        SpecReleaseFolderRefusalCode.versionNotAbove,
      );
      expect(
        _refusal(() => _create('1.2.0', 'emergency', base: _base())),
        SpecReleaseFolderRefusalCode.versionBump,
      );
    });
  });

  group('the version rules', () {
    test('compareReleaseVersions follows semver precedence', () {
      expect(compareReleaseVersions('1.0.10', '1.0.9'), greaterThan(0));
      expect(compareReleaseVersions('1.2.0-rc.1', '1.2.0'), lessThan(0));
      expect(
        compareReleaseVersions('1.2.0-rc.10', '1.2.0-rc.2'),
        greaterThan(0),
      );
      expect(compareReleaseVersions('1.2.0+a', '1.2.0+b'), 0);
    });

    test('releaseVersionBump names the part that rises', () {
      expect(releaseVersionBump('1.4.2', '2.0.0'), 'major');
      expect(releaseVersionBump('1.4.2', '1.5.0'), 'minor');
      expect(releaseVersionBump('1.4.2', '1.4.7'), 'patch');
      expect(releaseVersionBump('1.4.2', '1.5.1'), isNull);
      expect(releaseVersionBump('1.4.2', '1.4.2'), isNull);
    });
  });
}
