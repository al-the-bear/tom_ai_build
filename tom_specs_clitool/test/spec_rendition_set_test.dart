/// A rendition written by a command links its document set: the documents
/// beside it, by their file names alone, and only to sections they hold
/// (spec_rendition_set.dart, sauvoc1a). tom_aibuild_base's link library
/// (behind `buildkit :md-links` and `:md-relink`) lists and moves them, as
/// the clitool's commands do for a step folder's copy.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_aibuild_base/tom_aibuild_base.dart'
    show MdRelinkMapping, readMdLinks, relinkMarkdown;
import 'package:tom_specs_clitool/tom_specs_clitool.dart';

final String _meridian = p.normalize(
  p.absolute(
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml',
  ),
);

final Directory _tmp = Directory(p.join('.dart_tool', 'test_tmp', 'sauvoc1a'));

SpecRoot _root(String id) =>
    somSpecModel.roots.firstWhere((r) => r.sectionId == id);

/// An RSP holding one of the Meridian Blueprint's requirements,
/// FRE-REQU-ORDER-CAPTURE, and none of the others.
String _rspYaml() {
  final d = SpecDocument();
  final item = d.addListItem(
    'RSP/functionalRequirements/FRE-REQU-LST',
    sectionId: 'FRE-REQU-ORDER-CAPTURE',
  );
  d.setHeadline(item, 'Order capture');
  final root = _root('RSP');
  return SpecDocumentYaml.encode(
    document: d,
    tree: buildSomMetaTree(somSpecModel, rootType: root.type),
    modelVersion: somSpecModel.modelVersionString,
  );
}

/// `folder/<name>` with [text], the folder made.
String _put(String folder, String name, String text) {
  final dir = Directory(p.join(_tmp.path, folder))..createSync(recursive: true);
  return (File(p.join(dir.path, name))..writeAsStringSync(text)).path;
}

/// Every `](file#anchor)` of [md].
List<(String, String)> _links(String md) => [
  for (final m in RegExp(r'\]\(([^)#\s]+)#([^)\s]+)\)').allMatches(md))
    (m.group(1)!, m.group(2)!),
];

Future<int> _validate(List<String> args) =>
    runValidateSpec(args, out: StringBuffer(), err: StringBuffer());

void main() {
  setUpAll(() {
    if (_tmp.existsSync()) _tmp.deleteSync(recursive: true);
  });
  tearDownAll(() {
    if (_tmp.existsSync()) _tmp.deleteSync(recursive: true);
  });

  test('SRS-1: a set with a stem in one folder: the rendition links the other '
      'document by its file name alone, and every link resolves', () async {
    final meridian = File(_meridian).readAsStringSync();
    final sbp = _put('set', 'acme.sbp.tomspecs.yaml', meridian);
    final rsp = _put('set', 'acme.rsp.tomspecs.yaml', _rspYaml());
    final sbpMd = p.join(p.dirname(sbp), 'acme.sbp.tomspecs.md');
    final rspMd = p.join(p.dirname(rsp), 'acme.rsp.tomspecs.md');
    expect(await _validate([sbp, '--markdown-out', sbpMd]), 0);
    expect(await _validate([rsp, '--markdown-out', rspMd]), anyOf(0, 1));
    final text = File(sbpMd).readAsStringSync();
    final links = _links(text);
    expect(links, isNotEmpty);
    expect(links.map((l) => l.$1).toSet(), {
      'acme.rsp.tomspecs.md',
    }, reason: 'the RSP by its file name, no path, no stem guessed');
    expect(text, contains('](acme.rsp.tomspecs.md#FRE-REQU-ORDER-CAPTURE)'));
    // Every link resolves: none is dead (what `buildkit :md-links --dead`
    // reports).
    expect([
      for (final l in readMdLinks(File(sbpMd)))
        if (l.isDead) '${l.line} ${l.target}#${l.anchor} ${l.dead}',
    ], isEmpty);
  });

  test('SRS-2: a counterpart missing: a requirement the RSP does not hold '
      'is held only here; the note names no copy in the RSP, linked or '
      'plain', () async {
    final text = File(p.join(_tmp.path, 'set', 'acme.sbp.tomspecs.md'))
        .readAsStringSync();
    final heading = text.indexOf('<a id="FRE-REQU-SYNC-PRICING"></a>');
    expect(heading, greaterThan(0));
    expect(
      text.substring(heading).split('\n').skip(2).first,
      startsWith('[Held only here, not in RSP'),
    );
    expect(text, isNot(contains('RSP FRE-REQU-SYNC-PRICING')));
    expect(text, isNot(contains('rsp.tomspecs.md#FRE-REQU-SYNC-PRICING')));
  });

  test('SRS-3: a document alone in its folder links to nothing outside '
      'itself', () async {
    final sbp = _put(
      'alone',
      'meridian.tomspecs.yaml',
      File(_meridian).readAsStringSync(),
    );
    final md = p.join(p.dirname(sbp), 'meridian.tomspecs.md');
    expect(await _validate([sbp, '--markdown-out', md]), 0);
    expect(_links(File(md).readAsStringSync()), isEmpty);
  });

  group('the link listing and relinking the clitool uses', () {
    late String record, copy;
    setUp(() {
      record = _put(
        'move/documents',
        'acme.rsp.tomspecs.md',
        '# <!--[RSP]--> <a id="RSP"></a> RSP\n',
      );
      _put(
        'move/documents',
        'acme.sbp.tomspecs.md',
        'See [RSP](acme.rsp.tomspecs.md#RSP).\n',
      );
      copy = _put(
        'move/phase/03_Round',
        'acme.sbp.tomspecs.md',
        'See [RSP](acme.rsp.tomspecs.md#RSP) and '
            '[old](../../documents/acme.rsp.tomspecs.md#RSP).\n',
      );
    });

    test('MDL-1: a copy away from its set has dead links, the set none', () {
      final links = readMdLinks(File(copy));
      expect([for (final l in links) l.dead], ['noFile', null]);
      expect(
        readMdLinks(File(p.join(p.dirname(record), 'acme.sbp.tomspecs.md')))
            .single
            .dead,
        isNull,
      );
    });

    /// Relinks [file] in place, as `buildkit :md-relink` does.
    int relink(String file, List<String> maps) {
      final (text, n) = relinkMarkdown(
        File(file),
        File(file).readAsStringSync(),
        [for (final m in maps) MdRelinkMapping.parse(m)],
      );
      File(file).writeAsStringSync(text);
      return n;
    }

    test('MDL-2: <name>=<location> moves every link to that name', () async {
      expect(relink(copy, ['acme.rsp.tomspecs.md=$record']), 1);
      expect(
        File(copy).readAsStringSync(),
        'See [RSP](../../documents/acme.rsp.tomspecs.md#RSP) and '
        '[old](../../documents/acme.rsp.tomspecs.md#RSP).\n',
      );
      expect(readMdLinks(File(copy)).every((l) => l.dead == null), isTrue);
    });

    test('MDL-3: <old-location>/<name>=<location> moves only the links that '
        'resolve to the old location', () async {
      final moved = _put(
        'move/archive',
        'acme.rsp.tomspecs.md',
        '# <!--[RSP]--> <a id="RSP"></a> RSP\n',
      );
      expect(relink(copy, ['$record=$moved']), 1);
      expect(
        File(copy).readAsStringSync(),
        'See [RSP](acme.rsp.tomspecs.md#RSP) and '
        '[old](../../archive/acme.rsp.tomspecs.md#RSP).\n',
      );
    });
  });
}
