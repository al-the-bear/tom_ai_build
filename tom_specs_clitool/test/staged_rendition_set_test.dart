/// A staged write renders the rendition of record within the record's set —
/// the documents beside the record — never within the step folder's, and
/// writes the step folder's copy relinked to the record's folder, so it has
/// no dead link (uamsau11).
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_aibuild_base/tom_aibuild_base.dart' show readMdLinks;
import 'package:tom_specs_clitool/src/spec_checks_cli.dart';
import 'package:tom_specs_clitool/src/spec_sync_cli.dart';

final String _meridian = p.normalize(
  p.absolute(
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml',
  ),
);

final Directory _tmp = Directory(p.join('.dart_tool', 'test_tmp', 'uamsau11'));

/// An RSP holding one of the Meridian Blueprint's requirements, so the
/// Blueprint's rendition links into it.
String _rspYaml() {
  final d = SpecDocument();
  final item = d.addListItem(
    'RSP/functionalRequirements/FRE-REQU-LST',
    sectionId: 'FRE-REQU-ORDER-CAPTURE',
  );
  d.setHeadline(item, 'Order capture');
  final root = somSpecModel.roots.firstWhere((r) => r.sectionId == 'RSP');
  return SpecDocumentYaml.encode(
    document: d,
    tree: buildSomMetaTree(somSpecModel, rootType: root.type),
    modelVersion: somSpecModel.modelVersionString,
  );
}

void main() {
  setUpAll(() {
    if (_tmp.existsSync()) _tmp.deleteSync(recursive: true);
  });
  tearDownAll(() {
    if (_tmp.existsSync() && Platform.environment['KEEP'] == null) {
      _tmp.deleteSync(recursive: true);
    }
  });

  test('STG-1: a staged derive leaves the rendition of record as '
      ':spec-render writes it within the set, and the step folder copy with '
      'no dead link', () async {
    final docs = Directory(p.join(_tmp.path, 'documents'))
      ..createSync(recursive: true);
    final step = Directory(p.join(_tmp.path, 'phase', '03_Round'))
      ..createSync(recursive: true);
    final sbp = p.join(docs.path, 'acme.sbp.tomspecs.yaml');
    // The Meridian Blueprint with a wrong stated count, which the derive
    // corrects: a staged write with one change.
    final tree = buildSomMetaTree(
      somSpecModel,
      rootType: 'D00SolutionBlueprint',
    );
    final doc = SpecDocument.fromFile(_meridian, tree)
      ..setFormField(tree.byId('SYSCL')!.path!, 'userCategoryCount', '9999');
    File(sbp).writeAsStringSync(
      SpecDocumentYaml.encode(
        document: doc,
        tree: tree,
        modelVersion: somSpecModel.modelVersionString,
      ),
    );
    File(p.join(docs.path, 'acme.rsp.tomspecs.yaml'))
        .writeAsStringSync(_rspYaml());
    // The RSP's rendition lies beside it, as in a set of record.
    final rsp = p.join(docs.path, 'acme.rsp.tomspecs.yaml');
    final ro = StringBuffer();
    runSpecChecks(
      ['validate', rsp, p.join(docs.path, 'acme.rsp.tomspecs.md')],
      out: _Sink(ro),
      err: _Sink(ro),
    );
    expect(
      File(p.join(docs.path, 'acme.rsp.tomspecs.md')).existsSync(),
      isTrue,
      reason: '$ro',
    );

    // Only the Blueprint is given; the RSP is its set because it lies beside
    // the record.
    final out = StringBuffer();
    final code = await runSpecDeriveFields(
      [sbp, '--unmarked', '--stage-folder', step.path],
      out: out,
      err: StringBuffer(),
    );
    expect(code, 0, reason: '$out');
    final recordMd = File(p.join(docs.path, 'acme.sbp.tomspecs.md'));
    final stagedMd = File(p.join(step.path, 'acme.sbp.tomspecs.md'));
    expect(recordMd.existsSync() && stagedMd.existsSync(), isTrue);

    // The rendition of record is what :spec-render writes within its set.
    final fresh = p.join(_tmp.path, 'fresh.tomspecs.md');
    final o = StringBuffer();
    expect(
      runSpecChecks(['validate', sbp, fresh], out: _Sink(o), err: _Sink(o)),
      anyOf(0, 1),
      reason: '$o',
    );
    final record = recordMd.readAsStringSync();
    expect(record, File(fresh).readAsStringSync());
    expect(record, contains('](acme.rsp.tomspecs.md#FRE-REQU-ORDER-CAPTURE)'));

    // The step folder's copy links the RSP where it lies, and every link of
    // it resolves.
    final staged = stagedMd.readAsStringSync();
    expect(
      staged,
      contains(
        '](../../documents/acme.rsp.tomspecs.md#FRE-REQU-ORDER-CAPTURE)',
      ),
    );
    final dead = [
      for (final l in readMdLinks(stagedMd))
        if (l.dead != null) '${l.target}#${l.anchor}: ${l.dead}',
    ];
    expect(dead, isEmpty);
  });
}

/// An [IOSink] over a [StringBuffer].
class _Sink implements IOSink {
  _Sink(this.buffer);
  final StringBuffer buffer;
  @override
  void write(Object? object) => buffer.write(object);
  @override
  void writeln([Object? object = '']) => buffer.writeln(object);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
