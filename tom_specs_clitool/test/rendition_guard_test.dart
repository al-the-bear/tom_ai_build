/// The rendition guard (rendition_guard.dart): a rendition holding review
/// annotations its YAML lacks is not overwritten without `--force`, by
/// `tomspecs :spec-render` and by the writers that render (here
/// `:spec-normalize`, a batch pass), on a copy of the shared Meridian
/// sample with one question added.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/rendition_guard.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart';
import 'package:tom_specs_clitool/src/spec_sync_cli.dart';

const _meridian =
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml';
const _question =
    '> **❓ BQ-900 — Scope:** one installation per customer?\n'
    '>\n'
    '> **Answer:**';

/// The Meridian Blueprint with [_question] (and [extra]) after its first
/// non-empty content value, encoded as YAML.
String _yamlWithQuestion({String extra = ''}) {
  final tree = buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint');
  final contents = SpecDocumentYaml.decode(
    File(_meridian).readAsStringSync(),
    tree,
  );
  final doc = contents.document;
  final path = doc.contentPaths.firstWhere(
    (p) => (doc.content(p) ?? '').trim().isNotEmpty,
  );
  doc.setContent(path, '${doc.content(path)!.trim()}\n\n$_question$extra');
  return SpecDocumentYaml.encode(
    document: doc,
    tree: tree,
    modelVersion: contents.modelVersion,
  );
}

void main() {
  late Directory tmp;
  late String yaml;
  late String md;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('rendition_guard');
    yaml = '${tmp.path}/demo.tomspecs.yaml';
    md = '${tmp.path}/demo.tomspecs.md';
    File(yaml).writeAsStringSync(_yamlWithQuestion());
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  (int, String) render(List<String> extra) {
    final out = _Sink(), err = _Sink();
    renditionGuardForce = false;
    final code = runSpecChecks(
      ['validate', yaml, md, ...extra],
      out: out,
      err: err,
    );
    return (code, '${out.text}${err.text}');
  }

  test('RG-1: a fresh rendition holds nothing its YAML lacks', () {
    expect(render([]).$1, 0);
    final record = SpecDocumentYaml.decode(
      File(yaml).readAsStringSync(),
      buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint'),
    ).document;
    expect(renditionReviewLosses(File(md).readAsStringSync(), record), isEmpty);
    // Rendering again over it is allowed.
    expect(render([]).$1, 0);
  });

  test('RG-2: an answer in the rendition only refuses :spec-render', () {
    expect(render([]).$1, 0);
    final answered = File(md)
        .readAsStringSync()
        .replaceFirst('> **Answer:**', '> **Answer:** (a) yes, one each');
    File(md).writeAsStringSync(answered);
    final (code, text) = render([]);
    expect(code, 2, reason: text);
    expect(text, contains('renditionHoldsReview'));
    expect(text, contains('answer BQ-900'));
    expect(text, contains(':spec-import-answers'));
    expect(File(md).readAsStringSync(), answered);
  });

  test('RG-3: a new comment in the rendition refuses :spec-render', () {
    expect(render([]).$1, 0);
    final commented = File(md).readAsStringSync().replaceFirst(
      '> **Answer:**',
      '> **Answer:**\n\n> ⬆️ **C-900** (alice): Check the totals.',
    );
    File(md).writeAsStringSync(commented);
    final (code, text) = render([]);
    expect(code, 2, reason: text);
    expect(text, contains('comment C-900'));
    expect(File(md).readAsStringSync(), commented);
  });

  test('RG-4: --force overwrites the rendition on purpose', () {
    expect(render([]).$1, 0);
    File(md).writeAsStringSync(
      File(md)
          .readAsStringSync()
          .replaceFirst('> **Answer:**', '> **Answer:** (a) yes'),
    );
    final (code, text) = render(['--force']);
    expect(code, 0, reason: text);
    expect(File(md).readAsStringSync(), isNot(contains('(a) yes')));
  });

  test('RG-5: a batch pass reports the refused document and writes the '
      'others', () async {
    // Both documents carry a review flag the normalizer rewrites.
    const flag = '\n\nThe totals ___check here___ are open.';
    File(yaml).writeAsStringSync(_yamlWithQuestion(extra: flag));
    expect(render(['--force']).$1, 0);
    File(md).writeAsStringSync(
      File(md)
          .readAsStringSync()
          .replaceFirst('> **Answer:**', '> **Answer:** (b) no'),
    );
    final other = Directory('${tmp.path}/other')..createSync();
    final otherYaml = '${other.path}/demo.tomspecs.yaml';
    File(otherYaml).writeAsStringSync(_yamlWithQuestion(extra: flag));
    final before = File(otherYaml).readAsStringSync();

    final out = StringBuffer(), err = StringBuffer();
    final code = await runSpecNormalize(
      [yaml, otherYaml, '--json'],
      out: out,
      err: err,
    );
    expect(code, 2, reason: '$out$err');
    final docs = (jsonDecode(out.toString()) as Map)['documents'] as List;
    final refused = docs.firstWhere((d) => d['file'] == yaml) as Map;
    expect(refused['written'], false);
    expect((refused['refused'] as Map)['code'], 'renditionHoldsReview');
    final written = docs.firstWhere((d) => d['file'] == otherYaml) as Map;
    expect(written['written'], true);
    expect(File(otherYaml).readAsStringSync(), isNot(before));
    expect(File(md).readAsStringSync(), contains('(b) no'));
  });
}

/// An [IOSink] collecting what is written.
class _Sink implements IOSink {
  final _b = StringBuffer();
  String get text => _b.toString();
  @override
  Encoding encoding = utf8;
  @override
  void write(Object? object) => _b.write(object);
  @override
  void writeln([Object? object = '']) => _b.writeln(object);
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      _b.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => _b.writeCharCode(charCode);
  @override
  void add(List<int> data) => _b.write(utf8.decode(data));
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) async {}
  @override
  Future<void> close() async {}
  @override
  Future<void> get done async {}
  @override
  Future<void> flush() async {}
}
