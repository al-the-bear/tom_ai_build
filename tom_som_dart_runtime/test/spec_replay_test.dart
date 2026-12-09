// A replay (`replay`, `oweReplay`, `owedReplayStates`;
// `tom_specs_release_cycles.md` §RCY-PAR-REP) over the release fixtures in
// `test/fixtures/release/` (copies of the conformance corpus's): the minor
// 1.1.0 of tom_uam, released, receives the emergency 1.0.3 as the patch
// 1.1.1. The conformance tier `replay_cases.json` replays the same functions
// case by case.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';

const _dir = 'test/fixtures/release';
const _sbpName = 'release.sbp.tomspecs.yaml';
const _prmName = 'release.prm.tomspecs.yaml';
const _rel = 'PRM/release/content';
const _items = 'PRM/CHI-ITEM-LST';

final SpecModel _model = SpecModel.fromJson(
  jsonDecode(File('$_dir/release.meta.json').readAsStringSync())
      as Map<String, dynamic>,
);

SpecDocument _load(String name, String rootType) => SpecDocument.fromYaml(
  File('$_dir/$name').readAsStringSync(),
  buildSomMetaTree(_model, rootType: rootType),
);

/// The fixture's PRM (the minor 1.1.0, in work), then [edit]ed.
SpecDocument _prm([void Function(SpecDocument)? edit]) {
  final d = _load(_prmName, 'D14ProductReleaseManagement');
  edit?.call(d);
  return d;
}

/// The emergency 1.0.3, released: the fixture's items, the feature and the
/// internal item turned into a fix and a request (a patch takes neither).
SpecDocument _emergency([void Function(SpecDocument)? edit]) => _prm((d) {
  d
    ..setFormField(_rel, 'version', '1.0.3')
    ..setFormField(_rel, 'kind', 'emergency')
    ..setFormField(_rel, 'status', 'released')
    ..setFormField('$_items-1/content', 'category', 'dFix')
    ..setFormField('$_items-5/content', 'category', 'aRequest');
  edit?.call(d);
});

/// The minor 1.1.0, released, with its Blueprint.
SpecReleaseFolderBase _onto([void Function(SpecDocument)? edit]) =>
    SpecReleaseFolderBase(
      documents: {_sbpName: _load(_sbpName, 'D00SolutionBlueprint')},
      prmName: _prmName,
      prm: _prm((d) {
        d.setFormField(_rel, 'status', 'released');
        edit?.call(d);
      }),
    );

SpecReplayResult _replay({
  SpecDocument? items,
  SpecReleaseFolderBase? onto,
  String version = '1.1.1',
  List<String>? select,
  List<SpecRelease> releases = const [],
}) => replay(
  _model,
  items: items ?? _emergency(),
  onto: onto ?? _onto(),
  version: version,
  select: select,
  releases: releases,
);

SpecRelease _read(SpecDocument prm, [String name = _prmName]) =>
    SpecRelease.read(SpecDocumentSet(_model, {name: prm}))!;

SpecReplayRefusalCode? _code(Object Function() f) {
  try {
    f();
  } on SpecReplayRefusal catch (e) {
    return e.code;
  }
  return null;
}

void main() {
  test('an emergency replayed onto a released minor: a patch on it, one '
      'proposed item per item it did not drop or move, the version in '
      'replays', () {
    final r = _replay();
    final release = _read(r.folder.prm);
    expect(release.release.kind, 'patch');
    expect(release.release.version, '1.1.1');
    expect(release.release.base, '1.1.0');
    expect(release.release.line, '1.x');
    expect([for (final p in release.release.replays) p.version], ['1.0.3']);
    // CHI-ITEM-4 is moved: not replayed.
    expect(
      [for (final i in release.changeItems) i.replaces],
      [
        '1.0.3:CHI-ITEM-1',
        '1.0.3:CHI-ITEM-2',
        '1.0.3:CHI-ITEM-3',
        '1.0.3:CHI-ITEM-5',
        '1.0.3:CHI-ITEM-6',
      ],
    );
    final first = release.changeItems.first;
    expect(first.id, 'CHI-ITEM-1');
    expect(first.title, 'Tenant export');
    expect(first.category, 'dFix');
    expect(first.features, ['FPE-ITEM-1']);
    expect(first.requirements, ['FRE-REQU-1', 'SECRQ-REQU-1']);
    expect(first.stages, ['STAGE-STAG-2']);
    expect({for (final i in release.changeItems) i.status}, {'proposed'});
    expect({for (final i in release.changeItems) i.todo}, {null});
    // The Blueprint is copied with its heading change ids stripped.
    expect(r.folder.documents.keys, [_sbpName]);
    expect(r.folder.documents[_sbpName]!.changesPaths, isEmpty);
  });

  test('select: only the items named, once each, in the order named', () {
    final r = _replay(select: ['CHI-ITEM-3', 'CHI-ITEM-2', 'CHI-ITEM-3']);
    expect(
      [for (final i in r.items) i.replaces],
      ['1.0.3:CHI-ITEM-3', '1.0.3:CHI-ITEM-2'],
    );
    expect([for (final i in r.items) i.item], ['CHI-ITEM-1', 'CHI-ITEM-2']);
  });

  test('owed in a release in work, settled by a release that replays it', () {
    final owed = oweReplay(
      _model,
      release: _prm(),
      items: _emergency(),
      date: '2027-03-10',
    );
    expect(owed.alreadyOwed, isFalse);
    final debtor = _read(owed.prm);
    expect(
      [for (final o in debtor.release.owedReplays) '${o.version} ${o.date}'],
      ['1.0.3 2027-03-10'],
    );
    // Recording it again writes nothing new.
    final again = oweReplay(_model, release: owed.prm, items: _emergency());
    expect(again.alreadyOwed, isTrue);
    expect(again.entry, owed.entry);

    final open = owedReplayStates(debtor, [debtor]);
    expect([for (final s in open) s.settled], [false]);
    // The replay at the release settles it.
    final patch = _replay().folder.prm;
    final settled = owedReplayStates(debtor, [
      debtor,
      _read(patch, '1.1.1/$_prmName'),
    ]);
    expect(
      [for (final s in settled) s.settledBy],
      [
        ['1.1.1/$_prmName'],
      ],
    );
    // A release of another product does not settle it.
    final other = _read(
      _replay().folder.prm..setFormField(_rel, 'product', 'tom_sqm'),
      'other',
    );
    expect(owedReplayStates(debtor, [other]).single.settled, isFalse);
  });

  test('refusals: nothing is set up', () {
    expect(
      _code(
        () => _replay(
          items: _emergency((d) => d.setFormField(_rel, 'status', 'inWork')),
        ),
      ),
      SpecReplayRefusalCode.notReleased,
    );
    expect(
      _code(
        () => _replay(
          onto: _onto((d) => d.setFormField(_rel, 'status', 'inWork')),
        ),
      ),
      SpecReplayRefusalCode.notReleased,
    );
    expect(
      _code(
        () => _replay(
          items: _emergency((d) => d.setFormField(_rel, 'product', 'tom_sqm')),
        ),
      ),
      SpecReplayRefusalCode.productMismatch,
    );
    expect(
      _code(
        () => _replay(
          items: _emergency(
            (d) => d
              ..setFormField(_rel, 'version', '1.0.1')
              ..setFormField(_rel, 'kind', 'patch'),
          ),
        ),
      ),
      SpecReplayRefusalCode.alreadyTakenIn,
    );
    expect(
      _code(
        () => _replay(
          items: _emergency((d) => d.setFormField(_rel, 'version', '1.1.4')),
        ),
      ),
      SpecReplayRefusalCode.wrongDirection,
    );
    expect(
      _code(() => _replay(select: ['CHI-ITEM-9'])),
      SpecReplayRefusalCode.unknownItem,
    );
    expect(
      _code(() => _replay(select: ['CHI-ITEM-4'])),
      SpecReplayRefusalCode.unknownItem,
    );
    expect(
      _code(() => _replay(select: [])),
      SpecReplayRefusalCode.nothingToReplay,
    );
    expect(
      _code(
        () => _replay(
          items: _emergency(
            (d) => d.setFormField('$_items-1/content', 'category', 'cFeature'),
          ),
        ),
      ),
      SpecReplayRefusalCode.kindRefusesCategory,
    );
    expect(
      _code(() => _replay(items: SpecDocument())),
      SpecReplayRefusalCode.prmInvalid,
    );
    expect(
      _code(
        () => oweReplay(
          _model,
          release: _prm((d) => d.setFormField(_rel, 'status', 'released')),
          items: _emergency(),
        ),
      ),
      SpecReplayRefusalCode.notInWork,
    );
  });

  test('the release folder\'s refusals pass through', () {
    SpecReleaseFolderRefusalCode? folder(Object Function() f) {
      try {
        f();
      } on SpecReleaseFolderRefusal catch (e) {
        return e.code;
      }
      return null;
    }

    final used = _read(
      _prm(
        (d) => d
          ..setFormField(_rel, 'version', '1.1.1')
          ..setFormField(_rel, 'kind', 'patch'),
      ),
      '1.1.1/$_prmName',
    );
    expect(
      folder(() => _replay(releases: [used])),
      SpecReleaseFolderRefusalCode.versionUsed,
    );
    expect(
      folder(() => _replay(version: '1.2.0')),
      SpecReleaseFolderRefusalCode.versionBump,
    );
  });
}
