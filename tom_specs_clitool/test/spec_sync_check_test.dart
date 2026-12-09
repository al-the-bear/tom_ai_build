/// `tomspecs :spec-sync-check`, `:spec-sync-agree` and the rename guard of
/// `:spec-rename-id` (`lib/src/spec_release_cli.dart`,
/// `lib/src/spec_sync_cli.dart`): two small products, tom_uam (the
/// consumer, release 1.1.0 in work) and tom_core (the provider, release
/// 2.3.0), sharing one external interface entry of their Blueprints. The
/// release documents are the conformance corpus's release tier's.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart'
    show specDocumentRevision;
import 'package:tom_specs_clitool/src/spec_release_cli.dart';
import 'package:tom_specs_clitool/src/spec_sync_cli.dart';
import 'package:yaml/yaml.dart';

const _sbpRoot = 'D00SolutionBlueprint';
const _prmRoot = 'D14ProductReleaseManagement';
const _rel = 'PRM/release/content';
const _bounds = 'SBP/introductionAndScope/systemBoundaries';
const _eie = '$_bounds/externalInterfaces/EIE-INTE-LST';
const _eie1 = '$_eie-1';
const _reg = '$_bounds/SHSEC-SHAR-LST';
const _point = 'PRM/SYNPOI-SYNC-LST-1/content';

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

/// A Blueprint holding the shared interface entry and the register entry.
SpecDocument _blueprint({
  required String partner,
  required String role,
  String local = _eie1,
  String partnerSection = _eie1,
  String system = 'Tom Core tenant API',
}) {
  final d = SpecDocument()..addListItem(_eie, sectionId: 'EIE-INTE-1');
  d
    ..setFormField('$_eie1/EIE-IDEN', 'externalSystem', system)
    ..setFormField('$_eie1/technicalSpec/content', 'protocol', 'https')
    ..addListItem(_reg, sectionId: 'SHSEC-SHAR-1');
  for (final (f, v) in [
    ('localSection', local),
    ('partnerProduct', partner),
    ('partnerSection', partnerSection),
    ('relation', 'equal'),
    ('role', role),
  ]) {
    d.setFormField('$_reg-1/content', f, v);
  }
  return d..setHeadline('$_reg-1', 'Tenant API');
}

void main() {
  late Directory tmp;
  late String uam, core, uamSbp, coreSbp, uamPrm;

  Future<(int, String, String)> check(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecSyncCheck(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  Future<(int, String, String)> agree(List<String> args) async {
    final o = StringBuffer(), e = StringBuffer();
    final code = await runSpecSyncAgree(args, out: o, err: e);
    return (code, '$o', '$e');
  }

  void folder(
    String dir,
    String product,
    String version,
    String status,
    SpecDocument sbp,
  ) {
    final prm = _read('$_corpus/release/release.prm.tomspecs.yaml', _prmRoot)
      ..setFormField(_rel, 'product', product)
      ..setFormField(_rel, 'version', version)
      ..setFormField(_rel, 'status', status);
    Directory(p.join(dir, 'documents')).createSync(recursive: true);
    File(
      p.join(dir, '$product.prm.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(prm, _prmRoot));
    File(
      p.join(dir, 'documents', '$product.sbp.tomspecs.yaml'),
    ).writeAsStringSync(_yaml(sbp, _sbpRoot));
  }

  void editSbp(String file, void Function(SpecDocument) edit) {
    final d = _read(file, _sbpRoot);
    edit(d);
    File(file).writeAsStringSync(_yaml(d, _sbpRoot));
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('spec_sync_check_');
    uam = p.join(tmp.path, 'tom_uam', '1.1.0');
    core = p.join(tmp.path, 'tom_core', '2.3.0');
    folder(
      uam,
      'tom_uam',
      '1.1.0',
      'inWork',
      _blueprint(partner: 'tom_core', role: 'consumer'),
    );
    folder(
      core,
      'tom_core',
      '2.3.0',
      'released',
      _blueprint(partner: 'tom_uam', role: 'provider'),
    );
    uamSbp = p.join(uam, 'documents', 'tom_uam.sbp.tomspecs.yaml');
    coreSbp = p.join(core, 'documents', 'tom_core.sbp.tomspecs.yaml');
    uamPrm = p.join(uam, 'tom_uam.prm.tomspecs.yaml');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  String agreedDir() => p.join(uam, 'sync', 'tom_core');
  List<String> base([List<String> more = const []]) => [
    '--release',
    uam,
    '--partner',
    core,
    ...more,
  ];
  Map<String, dynamic> section(String json) =>
      ((jsonDecode(json) as Map)['sections'] as List).first
          as Map<String, dynamic>;

  test('equal without an agreed version; --result and --out written', () async {
    final result = p.join(tmp.path, 'result.json');
    final report = p.join(tmp.path, 'report.md');
    final (code, text, err) = await check(
      base(['--json', '--result', result, '--out', report]),
    );
    expect(code, 0, reason: err);
    expect(section(text)['verdict'], 'equal');
    final saved = jsonDecode(File(result).readAsStringSync()) as Map;
    expect(saved['checkedAt'], isA<String>());
    expect(saved['clean'], isTrue);
    expect(File(report).readAsStringSync(), contains('Every section agrees'));
  });

  test('the agreed version written, then each verdict against it, and the '
      'plan of each difference', () async {
    var (code, text, err) = await agree(
      base(['--point', 'SYNPOI-SYNC-1', '--date', '2027-03-10', '--json']),
    );
    expect(code, 0, reason: err);
    final agreed = p.join(agreedDir(), 'SHSEC-SHAR-1.agreed.tomspecs.yaml');
    expect((jsonDecode(text) as Map)['extracts'], [agreed]);
    final extract = File(agreed).readAsStringSync();
    final header = (loadYaml(extract) as Map)['fragment'] as Map;
    expect(header['mediaType'], kFragmentMediaType);
    expect(header['path'], _eie1);
    expect(header['source'], uamSbp);
    // The point agreed, the register's agreed version.
    final prm = _read(uamPrm, _prmRoot);
    expect(prm.formField(_point, 'state'), 'agreed');
    expect(prm.formField(_point, 'agreedDate'), '2027-03-10');
    expect(
      _read(uamSbp, _sbpRoot).formField('$_reg-1/content', 'agreedVersion'),
      '1.1.0',
    );
    expect(File(p.join(uam, 'tom_uam.prm.tomspecs.md')).existsSync(), isTrue);

    final agreedArgs = ['--agreed', agreedDir(), '--json'];
    (code, text, _) = await check(base(agreedArgs));
    expect(section(text)['verdict'], 'equal');

    // changedHere: ours changed, its heading naming our change item.
    editSbp(uamSbp, (d) {
      d
        ..setFormField('$_eie1/technicalSpec/content', 'protocol', 'grpc')
        ..setChanges(_eie1, ['CHI-ITEM-3']);
    });
    final plan = p.join(tmp.path, 'plan.json');
    (code, text, _) = await check(base([...agreedArgs, '--plan-out', plan]));
    expect(code, 1);
    final here = section(text);
    expect(here['verdict'], 'changedHere');
    expect(here['entries'], [
      {'path': 'technicalSpec/content#protocol', 'old': 'https', 'new': 'grpc'},
    ]);
    var entries = (jsonDecode(File(plan).readAsStringSync()) as Map)['create'];
    expect(entries, hasLength(1));
    final entry = (entries as List).single as Map;
    expect(entry['product'], 'tom_core');
    expect(entry['quest'], 'tom_core');
    expect(entry['kind'], 'candidate');
    expect(entry['category'], 'aRequest');
    expect(entry['spec'], 'tomspecs:tom_uam#SHSEC-SHAR-1');
    expect((entry['source'] as Map)['changeItems'], ['1.1.0:CHI-ITEM-3']);
    expect(entry['body'], contains('mediaType: $kFragmentMediaType'));
    expect(entry['body'], contains('grpc'));

    // changedThere: ours back, the partner's changed.
    editSbp(uamSbp, (d) {
      d.setFormField('$_eie1/technicalSpec/content', 'protocol', 'https');
    });
    editSbp(coreSbp, (d) {
      d.setFormField('$_eie1/technicalSpec/content', 'protocol', 'amqp');
    });
    (code, text, _) = await check(base([...agreedArgs, '--plan-out', plan]));
    expect(section(text)['verdict'], 'changedThere');
    entries = (jsonDecode(File(plan).readAsStringSync()) as Map)['create'];
    expect([for (final e in entries as List) e['product']], ['tom_uam']);

    // conflict: both changed differently; one in each product, each naming
    // the other's change; one filed already is not repeated.
    editSbp(uamSbp, (d) {
      d.setFormField('$_eie1/technicalSpec/content', 'protocol', 'grpc');
    });
    (code, text, _) = await check(base([...agreedArgs, '--plan-out', plan]));
    expect(section(text)['verdict'], 'conflict');
    var planJson = jsonDecode(File(plan).readAsStringSync()) as Map;
    expect(
      [for (final e in planJson['create'] as List) e['product']],
      ['tom_core', 'tom_uam'],
    );
    expect(
      [for (final e in planJson['create'] as List) e['otherChange']['product']],
      ['tom_core', 'tom_uam'],
    );
    final filed = p.join(tmp.path, 'filed.json');
    File(filed).writeAsStringSync(
      jsonEncode([
        {
          'spec': 'tomspecs:tom_uam#SHSEC-SHAR-1',
          'section': 'SHSEC-SHAR-1',
          'product': 'tom_core',
        },
      ]),
    );
    (code, text, _) = await check(
      base([...agreedArgs, '--plan-out', plan, '--filed', filed]),
    );
    planJson = jsonDecode(File(plan).readAsStringSync()) as Map;
    expect(
      [for (final e in planJson['create'] as List) e['product']],
      ['tom_uam'],
    );
    expect(
      [for (final e in planJson['alreadyFiled'] as List) e['product']],
      ['tom_core'],
    );
  });

  test('oneSided and partnerUnavailable through the command', () async {
    editSbp(coreSbp, (d) {
      d.setFormField('$_reg-1/content', 'partnerProduct', 'tom_sqm');
    });
    var (code, text, _) = await check(base(['--json']));
    expect(code, 1);
    expect(section(text)['verdict'], 'oneSided');
    (code, text, _) = await check([
      '--release',
      uam,
      '--partner',
      p.join(tmp.path, 'missing'),
      '--partner-product',
      'tom_core',
      '--json',
    ]);
    expect(code, 1);
    expect(section(text)['verdict'], 'partnerUnavailable');
    expect((jsonDecode(text) as Map)['partnerError'], contains('missing'));
  });

  test('agreeing with differences: refused without a decision; ours, '
      'theirs and a merged text decide it', () async {
    editSbp(uamSbp, (d) {
      d.setFormField('$_eie1/technicalSpec/content', 'protocol', 'grpc');
    });
    final args = base(['--point', 'SYNPOI-SYNC-1', '--date', '2027-03-11']);
    final before = File(uamPrm).readAsStringSync();
    var (code, text, err) = await agree([...args, '--json']);
    expect(code, 2);
    expect(
      ((jsonDecode(text) as Map)['refused'] as Map)['code'],
      'differences',
    );
    expect(File(uamPrm).readAsStringSync(), before);
    expect(Directory(agreedDir()).existsSync(), isFalse);

    final decision = p.join(tmp.path, 'decision.yaml');
    for (final (choice, protocol, oursMust, theirsMust) in [
      ('ours', 'grpc', false, true),
      ('theirs', 'https', true, false),
    ]) {
      File(decision).writeAsStringSync(
        'sections:\n  SHSEC-SHAR-1: $choice\nby: product owner\n',
      );
      (code, text, err) = await agree([
        ...args,
        '--decision',
        decision,
        '--json',
      ]);
      expect(code, 0, reason: err);
      final j = jsonDecode(text) as Map;
      expect(j['state'], 'decided');
      expect(
        [for (final a in j['aim'] as List) a['mustChange']],
        [oursMust, theirsMust],
      );
      final agreed = File(
        p.join(agreedDir(), 'SHSEC-SHAR-1.agreed.tomspecs.yaml'),
      ).readAsStringSync();
      expect(agreed, contains(protocol));
      final prm = _read(uamPrm, _prmRoot);
      expect(prm.formField(_point, 'state'), 'decided');
      expect(
        prm.formField(_point, 'decision'),
        'SHSEC-SHAR-1: $choice (product owner).',
      );
    }

    // A merged text: an extract file the person wrote.
    final merged = p.join(tmp.path, 'merged.agreed.tomspecs.yaml');
    File(merged).writeAsStringSync(
      File(
        p.join(agreedDir(), 'SHSEC-SHAR-1.agreed.tomspecs.yaml'),
      ).readAsStringSync().replaceAll('https', 'https+grpc'),
    );
    File(
      decision,
    ).writeAsStringSync('sections:\n  SHSEC-SHAR-1:\n    merged: $merged\n');
    (code, text, err) = await agree([
      ...args,
      '--decision',
      decision,
      '--json',
    ]);
    expect(code, 0, reason: err);
    expect(
      [
        for (final a in (jsonDecode(text) as Map)['aim'] as List)
          a['mustChange'],
      ],
      [true, true],
    );
    expect(
      File(
        p.join(agreedDir(), 'SHSEC-SHAR-1.agreed.tomspecs.yaml'),
      ).readAsStringSync(),
      contains('https+grpc'),
    );
  });

  test('agree refusals: a released folder, a moved PRM, an unknown point, an '
      'invalid decision', () async {
    Future<String> refused(List<String> a) async {
      final (code, text, _) = await agree([...a, '--json']);
      expect(code, 2);
      return ((jsonDecode(text) as Map)['refused'] as Map)['code'] as String;
    }

    final args = base(['--point', 'SYNPOI-SYNC-1']);
    expect(await refused(base(['--point', 'SYNPOI-SYNC-9'])), 'unknownPoint');
    expect(
      await refused([...args, '--expected-revision', 'deadbeef']),
      'revisionConflict',
    );
    final decision = p.join(tmp.path, 'decision.yaml');
    File(decision).writeAsStringSync('sections:\n  SHSEC-SHAR-1: both\n');
    expect(await refused([...args, '--decision', decision]), 'decisionInvalid');

    final released = File(uamPrm).readAsStringSync().replaceFirst(
      RegExp(r'status: \|2-\n\s+inWork'),
      'status: |2-\n          released',
    );
    File(uamPrm).writeAsStringSync(released);
    expect(_read(uamPrm, _prmRoot).formField(_rel, 'status'), 'released');
    expect(await refused(args), 'released');
    final (code, _, err) = await agree([
      ...args,
      '--force-released',
      '--expected-revision',
      specDocumentRevision(File(uamPrm).readAsStringSync()),
      '--dry-run',
    ]);
    expect(code, 0, reason: err);
    expect(Directory(agreedDir()).existsSync(), isFalse);
  });

  test('the rename guard: refused in a shared section; with --shared-ok our '
      'register follows, the partner gets a candidate, the check says '
      'oneSided', () async {
    // The register names the section by its id.
    editSbp(uamSbp, (d) {
      d.setFormField(
        '$_reg-1/content',
        'localSection',
        '$_bounds/externalInterfaces/EIE-INTE-1',
      );
    });
    editSbp(coreSbp, (d) {
      d.setFormField(
        '$_reg-1/content',
        'partnerSection',
        '$_bounds/externalInterfaces/EIE-INTE-1',
      );
    });
    var (code, text, _) = await check(base(['--json']));
    expect(section(text)['verdict'], 'equal');

    Future<(int, String, String)> rename(List<String> a) async {
      final o = StringBuffer(), e = StringBuffer();
      final c = await runSpecRenameId(a, out: o, err: e);
      return (c, '$o', '$e');
    }

    final args = [
      uamSbp,
      '--from',
      'EIE-INTE-1',
      '--to',
      'EIE-INTE-TENANT',
      '--product',
      'tom_uam',
      '--json',
    ];
    (code, text, _) = await rename(args);
    expect(code, 2);
    expect(((jsonDecode(text) as Map)['refused'] as Map)['code'], 'shared');
    (code, text, _) = await rename([...args, '--shared-ok']);
    expect(code, 0);
    final j = jsonDecode(text) as Map;
    expect(
      (j['register'] as List).single['new'],
      '$_bounds/externalInterfaces/EIE-INTE-TENANT',
    );
    final entry = ((j['plan'] as Map)['create'] as List).single as Map;
    expect(entry['product'], 'tom_core');
    expect(entry['rename'], {'from': 'EIE-INTE-1', 'to': 'EIE-INTE-TENANT'});
    expect(
      _read(uamSbp, _sbpRoot).formField('$_reg-1/content', 'localSection'),
      '$_bounds/externalInterfaces/EIE-INTE-TENANT',
    );
    (code, text, _) = await check(base(['--json']));
    expect(code, 1);
    expect(section(text)['verdict'], 'oneSided');
  });
}
