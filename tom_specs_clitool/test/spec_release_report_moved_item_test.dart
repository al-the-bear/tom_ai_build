/// `tomspecs :spec-release-report`: the completeness check matches a change
/// by its section's section ids, so an item a later round moves within its
/// list is still covered by the round that changed it.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_release_cli.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _prmRoot = 'D14ProductReleaseManagement';
const _fre =
    'SBP/introductionAndScope/requirements/functionalRequirements/'
    'FRE-REQU-LST';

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

void _git(String dir, List<String> args) {
  final r = Process.runSync('git', args, workingDirectory: dir);
  if (r.exitCode != 0) throw StateError('git $args: ${r.stderr}');
}

String _head(String dir) =>
    (Process.runSync('git', ['rev-parse', 'HEAD'], workingDirectory: dir).stdout
            as String)
        .trim();

/// The path of the item of [doc]'s list [list] whose section id is [id].
String _itemOf(SpecDocument doc, String list, String id) =>
    doc.listItems(list).firstWhere((i) => doc.itemSectionId(i) == id);

void main() {
  late Directory tmp;
  late String repo, base, release, sbpFile;

  void write(String path, String text) => File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  Future<void> round(int n, void Function(SpecDocument sbp) edit) async {
    final start = _head(repo);
    final sbp = _read(sbpFile, _sbpRoot);
    edit(sbp);
    File(sbpFile).writeAsStringSync(_yaml(sbp, _sbpRoot));
    final o = StringBuffer(), e = StringBuffer();
    final c = await runSpecRoundEnd(
      [
        '--release',
        release,
        '--from-commit',
        start,
        '--out',
        p.join(release, 'phase3', '03_review_$n'),
        '--round',
        '$n',
      ],
      out: o,
      err: e,
    );
    expect(c, 0, reason: '$o$e');
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'round $n']);
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_release_report_moved_');
    repo = tmp.path;
    _git(repo, ['init', '-q']);
    _git(repo, ['config', 'user.email', 'test@example.com']);
    _git(repo, ['config', 'user.name', 'test']);
    _git(repo, ['config', 'commit.gpgsign', 'false']);

    final cut =
        jsonDecode(
              File('$_corpus/uam_requirements_cut.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final sbp = SpecDocument()..loadJson(cut['blueprint'] as Map);
    base = p.join(repo, 'releases', '1.0.0');
    write(
      p.join(base, 'documents', 'tom_uam.sbp.tomspecs.yaml'),
      _yaml(sbp, _sbpRoot),
    );
    final basePrm =
        _read('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot)
          ..setFormField('PRM/release/content', 'version', '1.0.0')
          ..setFormField('PRM/release/content', 'status', 'released')
          ..setFormField('PRM/release/content', 'base', '');
    write(p.join(base, 'tom_uam.prm.tomspecs.yaml'), _yaml(basePrm, _prmRoot));
    release = p.join(repo, 'releases', '1.1.0');
    sbpFile = p.join(release, 'documents', 'tom_uam.sbp.tomspecs.yaml');
    write(sbpFile, _yaml(sbp, _sbpRoot));
    write(
      p.join(release, 'tom_uam.prm.tomspecs.yaml'),
      _yaml(
        _read('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot),
        _prmRoot,
      ),
    );
    _git(repo, ['add', '-A']);
    _git(repo, ['commit', '-q', '-m', 'release 1.1.0 start']);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('an item a later round moves stays covered by the round that changed '
      'it', () async {
    // Round 1: a requirement added at the end of its list and described.
    await round(1, (sbp) {
      final item = sbp.addListItem(_fre, sectionId: 'FRE-REQU-LATE');
      sbp
        ..setHeadline(item, 'Late requirement')
        ..setFormField('$item/FRED', 'description', 'Added in round 1.');
    });
    // Round 2: another requirement added and moved to the top, which moves
    // the first one down a position.
    await round(2, (sbp) {
      final item = sbp.addListItem(_fre, sectionId: 'FRE-REQU-EARLY');
      sbp
        ..setHeadline(item, 'Early requirement')
        ..setFormField('$item/FRED', 'description', 'Added in round 2.');
      sbp.moveListItem(somSpecModel, _itemOf(sbp, _fre, 'FRE-REQU-EARLY'), 0);
    });
    final moved = _itemOf(_read(sbpFile, _sbpRoot), _fre, 'FRE-REQU-LATE');

    final o = StringBuffer(), e = StringBuffer();
    final c = await runSpecReleaseReport(
      [
        '--release',
        release,
        '--base',
        base,
        '--out',
        p.join(release, 'change_report'),
        '--dry-run',
        '--json',
      ],
      out: o,
      err: e,
    );
    final json = jsonDecode('$o') as Map<String, dynamic>;
    final escaped = [
      for (final x in (json['completeness'] as Map)['escaped'] as List)
        '${(x as Map)['path']} ${x['field']}',
    ];
    expect(
      escaped.where((x) => x.startsWith('$moved/')),
      isEmpty,
      reason: 'the moved item ($moved) was changed in round 1: $escaped',
    );
    expect(escaped, isEmpty, reason: '$e');
    expect(c, 0, reason: '$o$e');
  });
}
