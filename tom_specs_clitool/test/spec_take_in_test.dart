/// `tomspecs :spec-take-in` (`lib/src/spec_release_cli.dart`): another
/// line's released release merged into a release in work as marked changes.
/// The fixture product has the base 1.0.0, the released patch 1.0.2 and the
/// minor 1.1.0 in work, each a folder with its release document and
/// `documents/`; the documents are the Tom UAM requirements cut of the
/// conformance corpus, the release documents the corpus's release tier's.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/bundled_schemas.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart'
    show specDocumentRevision;
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _prmRoot = 'D14ProductReleaseManagement';
const _rel = 'PRM/release/content';
const _fre =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST';
const _at = '2027-03-01T10:00+01:00';

final String _corpus =
    '${Directory.current.path}/../tom_som_conformance/corpus';

SomMetaTree _tree(String root) =>
    buildSomMetaTree(somSpecModel, rootType: root);

String _yaml(SpecDocument doc, String root) => SpecDocumentYaml.encode(
  document: doc,
  tree: _tree(root),
  modelVersion: somSpecModel.modelVersionString,
);

SpecDocument _read(String path, String root) => SpecDocumentYaml.decode(
  File(path).readAsStringSync(),
  _tree(root),
).document;

void main() {
  late Directory tmp;
  late String releases, base, patch, minor, sbpFile, prmFile;
  late SpecDocument cut;

  Future<(int, String, String)> run(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecTakeIn(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  void folder(
    String dir,
    String version,
    String kind,
    String status,
    String baseVersion,
    SpecDocument sbp,
  ) {
    final prm = _read('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot)
      ..setFormField(_rel, 'version', version)
      ..setFormField(_rel, 'kind', kind)
      ..setFormField(_rel, 'status', status)
      ..setFormField(_rel, 'base', baseVersion);
    Directory(p.join(dir, 'documents')).createSync(recursive: true);
    File(
      p.join(dir, 'tom_uam.prm.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(prm, _prmRoot));
    File(
      p.join(dir, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(sbp, _sbpRoot));
  }

  SpecDocument copy() => SpecDocument()..loadJson(cut.toJson());

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_take_in_');
    releases = p.join(tmp.path, 'releases');
    base = p.join(releases, '1.0.0');
    patch = p.join(releases, '1.0.2');
    minor = p.join(releases, '1.1.0');
    final json =
        jsonDecode(
              File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    cut = SpecDocument()..loadJson(json['blueprint'] as Map);
    folder(base, '1.0.0', 'minor', 'released', '', copy());
    // The patch changes FRE-REQU-2's description, its section naming its
    // item.
    folder(
      patch,
      '1.0.2',
      'patch',
      'released',
      '1.0.0',
      copy()
        ..setFormField('$_fre-2/FRED', 'description', 'Patched.')
        ..setChanges('$_fre-2/FRED', ['CHI-ITEM-6']),
    );
    // The minor in work changes FRE-REQU-1's description, marked.
    final mine = copy();
    SpecChangeWriter(
      mine,
      SpecChangeContext(['CHI-ITEM-3'], author: 'alice', at: _at),
      model: somSpecModel,
      schemas: tomSpecsSchemaResolver(),
    ).setFormField('$_fre-1/FRED', 'description', 'Ours, in work.');
    folder(minor, '1.1.0', 'minor', 'inWork', '1.0.0', mine);
    sbpFile = p.join(minor, 'documents', 'tom_uam.sbp.tomspecs.yaml');
    prmFile = p.join(minor, 'tom_uam.prm.tomspecs.yaml');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<String> args([List<String> more = const []]) => [
    '--release',
    minor,
    '--from',
    patch,
    '--base',
    base,
    '--date',
    '2027-03-01',
    ...more,
  ];

  test(
    'taken in: marked with the qualified items, the heading change ids, '
    'takenIn, the rendition, the report; a second run is nothing new',
    () async {
      final report = p.join(minor, 'take_in', '1.0.2.md');
      final (code, text, err) = await run(
        args([
          '--report',
          report,
          '--expected-revision',
          '$sbpFile=${specDocumentRevision(File(sbpFile).readAsStringSync())}',
          '--json',
        ]),
      );
      expect(code, 0, reason: '$text$err');
      final json = jsonDecode(text) as Map<String, dynamic>;
      expect(
        [for (final m in json['marks'] as List) '${m['field']} ${m['items']}'],
        ['description [1.0.2:CHI-ITEM-6]'],
      );
      final sbp = _read(sbpFile, _sbpRoot);
      expect(
        sbp.formField('$_fre-2/FRED', 'description'),
        contains('{#1.0.2:CHI-ITEM-6}'),
      );
      expect(sbp.changes('$_fre-2/FRED'), ['1.0.2:CHI-ITEM-6']);
      expect(
        sbp.formField('$_fre-1/FRED', 'description'),
        contains('{#CHI-ITEM-3}'),
      );
      final prm = specReleaseOfPrm(somSpecModel, _read(prmFile, _prmRoot))!;
      expect(
        [for (final t in prm.release.takenIn) t.version],
        ['1.0.1', '1.0.2'],
      );
      expect(
        File(sbpFile.replaceFirst('.yaml', '.md')).readAsStringSync(),
        contains('1.0.2:CHI-ITEM-6'),
      );
      expect(File(report).readAsStringSync(), contains('No impact set'));
      expect((json['overlap'] as Map)['impactChecked'], isFalse);
      expect(json['checks'], isA<Map>());

      final (again, text2, _) = await run(args(['--json']));
      expect(again, 0);
      expect((jsonDecode(text2) as Map)['alreadyTakenIn'], isTrue);
    },
  );

  test('the overlap with the impact set; --dry-run writes nothing', () async {
    final impact = p.join(minor, 'impact', 'impact_set.yaml');
    File(impact)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(
        'format: impact-set\nwritten:\n  - path: $_fre-2\nreliedOn: []\n',
      );
    final before = File(sbpFile).readAsStringSync();
    final (code, text, err) = await run(
      args(['--impact', impact, '--dry-run', '--json']),
    );
    expect(code, 0, reason: '$text$err');
    final overlap = (jsonDecode(text) as Map)['overlap'] as Map;
    expect(overlap['impactChecked'], isTrue);
    expect(
      [
        for (final o in overlap['overlaps'] as List)
          '${o['overlap']} ${o['root']}',
      ],
      ['written SBP'],
    );
    expect(File(sbpFile).readAsStringSync(), before);
  });

  test('a value both changed differently: exit 1, a block beside the '
      'release\'s value', () async {
    final sbp = _read(
      p.join(patch, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
      _sbpRoot,
    )..setFormField('$_fre-1/FRED', 'description', 'Theirs.');
    File(
      p.join(patch, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(sbp, _sbpRoot));
    final (code, _, err) = await run(args());
    expect(code, 1, reason: err);
    final doc = _read(sbpFile, _sbpRoot);
    expect(doc.formField('$_fre-1/FRED', 'description'), contains('Ours'));
    expect(doc.content('$_fre-1/FRED'), contains('X-1 — Conflicting changes'));
  });

  test('the refusals, each writing nothing', () async {
    final before = File(sbpFile).readAsStringSync();
    Future<String> refused(List<String> a) async {
      final (code, text, err) = await run([...a, '--json']);
      expect(code, 2, reason: err);
      return ((jsonDecode(text) as Map)['refused'] as Map)['code'] as String;
    }

    expect(await refused(args(['--phase', '4'])), 'pastPhase3');
    void setPrm(String dir, String field, String value) {
      final f = p.join(dir, 'tom_uam.prm.tomspecs.yaml');
      final prm = _read(f, _prmRoot)..setFormField(_rel, field, value);
      File(f).writeAsStringSync(_yaml(prm, _prmRoot));
    }

    setPrm(patch, 'status', 'inWork');
    expect(await refused(args()), 'notReleased');
    setPrm(patch, 'status', 'released');
    setPrm(patch, 'kind', 'minor');
    expect(await refused(args()), 'wrongDirection');
    setPrm(patch, 'kind', 'patch');
    setPrm(base, 'version', '0.9.0');
    expect(await refused(args()), 'baseMismatch');
    setPrm(base, 'version', '1.0.0');
    setPrm(minor, 'kind', 'initial');
    expect(await refused(args()), 'noBase');
    setPrm(minor, 'kind', 'minor');
    expect(
      await refused(args(['--expected-revision', '$sbpFile=stale'])),
      'revisionConflict',
    );
    expect(File(sbpFile).readAsStringSync(), before);
  });

  test('the base reached through --releases', () async {
    final mid = p.join(releases, '1.0.1');
    folder(mid, '1.0.1', 'patch', 'released', '1.0.0', copy());
    final f = p.join(patch, 'tom_uam.prm.tomspecs.yaml');
    File(f).writeAsStringSync(
      _yaml(_read(f, _prmRoot)..setFormField(_rel, 'base', '1.0.1'), _prmRoot),
    );
    final (c1, t1, _) = await run(args(['--json']));
    expect(c1, 2);
    expect(((jsonDecode(t1) as Map)['refused'] as Map)['code'], 'baseMismatch');
    final (c2, t2, e2) = await run(args(['--releases', releases]));
    expect(c2, 0, reason: '$t2$e2');
  });

  group('the trial release 07_rcy1: 1.0.1 taken into 1.1.0', () {
    // The documents and release documents of release_trial as they stood
    // before the take-in: the base 1.0.0, the emergency 1.0.1 (released), the
    // minor 1.1.0 in work. Both lines numbered their new list items per list
    // (`-LX1`, `-LX2`, ...), so their new items share ids.
    late Directory trial;
    late String rel;
    setUp(() {
      trial = Directory.systemTemp.createTempSync('spec_take_in_trial_');
      rel = p.join(trial.path, 'releases');
      final from = Directory(p.join('test', 'fixtures', 'take_in_trial'));
      for (final f in from.listSync(recursive: true).whereType<File>()) {
        final to = File(
          p.join(trial.path, p.relative(f.path, from: from.path)),
        );
        to.parent.createSync(recursive: true);
        f.copySync(to.path);
      }
    });
    tearDown(() => trial.deleteSync(recursive: true));

    test('writes without a crash, its conflicts only the real ones, their '
        'items under colliding ids beside ours', () async {
      final (code, out, err) = await run([
        '--release',
        p.join(rel, '1.1.0'),
        '--from',
        p.join(rel, '1.0.1'),
        '--base',
        p.join(rel, '1.0.0'),
        '--releases',
        rel,
        '--phase',
        '3',
        '--date',
        '2026-12-23',
        '--json',
      ]);
      expect(code, anyOf(0, 1), reason: '$out$err');
      final json = jsonDecode(out) as Map<String, dynamic>;
      expect(json['written'], isNotEmpty);
      final merges = (json['merges'] as Map).cast<String, dynamic>();
      final conflicts = [
        for (final m in merges.values)
          for (final c in ((m as Map)['report'] ?? m)['conflicts'] as List)
            '${(c as Map)['path']} ${c['field']}',
      ]..sort();
      // Both lines rewrote FR-001's statement and one business rule: those
      // are real; no pair of unrelated items, no revision entry, no header.
      expect(conflicts, [
        'IFM/BIRU-BUSI-LST-1/BIRU-IDEN description',
        'SBP/requirements/content null',
      ]);
      final renamed = [
        for (final m in merges.values)
          for (final r
              in (((m as Map)['report'] ?? m)['renamed'] ?? const []) as List)
            '${(r as Map)['from']} -> ${r['to']}',
      ];
      expect(renamed, contains('RVENT-REVS-LX1 -> RVENT-REVS-LX2'));
      expect(renamed, contains('ACE-CRIT-LX1 -> ACE-CRIT-LX3'));

      // The documents written read back and validate.
      final rsp = File(
        p.join(rel, '1.1.0', 'documents', 'release_trial.rsp.tomspecs.yaml'),
      ).readAsStringSync();
      final doc = SpecDocumentYaml.decode(
        rsp,
        _tree('D04RequirementsSpecification'),
      ).document;
      expect(
        validateDocument(somSpecModel, doc).where((e) => !e.isWarning),
        isEmpty,
      );
      // Their tests name their criterion by its new id.
      expect(
        rsp,
        contains(
          'Room ids are compared as the criterion '
          '[ACE-CRIT-LX3] states.',
        ),
      );
    });
  });
}
