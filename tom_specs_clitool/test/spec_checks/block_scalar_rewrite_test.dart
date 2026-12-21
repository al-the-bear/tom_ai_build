// The in-place rewrite of a value's block scalar (`rewriteValues`, shared by
// `:spec-import-answers`, `:spec-fill-frem` and `:spec-mark-secondary`): a
// literal block scalar of any header — `|`, `|-`, `|+`, with or without an
// indentation indicator, in either order — is rewritten, its header written
// in the encoder's form `|2-`; every other byte of the file stays.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_som_dart_runtime/spec_checks.dart';
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0_model.dart';
import 'package:tom_specs_clitool/src/spec_checks_cli.dart';

final _tree = buildSomMetaTree(somSpecModel, rootType: 'D00SolutionBlueprint');

/// A Blueprint whose root content is written under [header] with its body
/// indented [indent] spaces past the key; [trailing] blank lines follow it.
String _doc(String header, {int indent = 2, int trailing = 0}) {
  final pad = ' ' * (4 + indent);
  return [
    'version: 2',
    'document:',
    '  SBP D00SolutionBlueprint:',
    '    content: $header',
    '${pad}Old text, line one.',
    '',
    '${pad}Line two.',
    for (var i = 0; i < trailing; i++) '',
    '    DOCTL documentControl:',
    '      content: |2-',
    '        Kept as it is.',
    '',
  ].join('\n');
}

String _rewrite(String yaml, String value) {
  final loc = locateValues(yaml, _tree)['SBP/content']!;
  return rewriteValues(yaml, [ValueEdit(loc, value)]);
}

void main() {
  const newValue = 'New text.\n\nA second paragraph.';

  for (final (name, header, indent, trailing) in [
    ('the encoder\'s |2-', '|2-', 2, 0),
    ('|- (strip, no indicator)', '|-', 2, 0),
    ('|- with a deeper body', '|-', 4, 0),
    ('| (clip)', '|', 2, 0),
    ('|+ (keep) with a trailing blank line', '|+', 2, 1),
    ('|-2 (chomping first)', '|-2', 2, 0),
    ('|2 (clip, indicator)', '|2', 2, 0),
    ('|4- (a wider indicator)', '|4-', 4, 0),
  ]) {
    test('BSR-1 $name is rewritten, its header written |2-', () {
      final yaml = _doc(header, indent: indent, trailing: trailing);
      final out = _rewrite(yaml, newValue);
      expect(out, contains('    content: |2-\n      New text.\n'));
      final doc = SpecDocumentYaml.decode(out, _tree).document;
      expect(doc.content('SBP/content'), newValue);
      expect(doc.content('SBP/documentControl/content'), 'Kept as it is.');
      // Every line outside the rewritten scalar stays as it was.
      expect(out.split('\n').take(3), yaml.split('\n').take(3));
      expect(
        out.substring(out.indexOf('    DOCTL')),
        yaml.substring(yaml.indexOf('    DOCTL')),
      );
    });
  }

  test('BSR-2 a plain scalar is no block scalar: refused, nothing written', () {
    const yaml =
        'version: 2\ndocument:\n  SBP D00SolutionBlueprint:\n'
        '    content: Old text.\n';
    expect(
      () => _rewrite(yaml, 'New.'),
      throwsA(
        isA<YamlRewriteException>().having(
          (e) => e.message,
          'message',
          contains('is not a `key: |` block scalar header'),
        ),
      ),
    );
  });

  test('BSR-3 :spec-import-answers imports an edit of a |- value', () {
    final dir = Directory.systemTemp.createTempSync('bsr');
    addTearDown(() => dir.deleteSync(recursive: true));
    final yaml = '${dir.path}/demo.sbp.tomspecs.yaml';
    final md = '${dir.path}/demo.sbp.tomspecs.md';
    File(yaml).writeAsStringSync(
      [
        'version: 2',
        'document:',
        '  SBP D00SolutionBlueprint:',
        '    content: |-',
        '      The tenant administrator manages the users.',
        '',
      ].join('\n'),
    );
    final out = StringBuffer(), err = StringBuffer();
    final sink = _Sink(out), errSink = _Sink(err);
    runSpecChecks(['validate', yaml, md], out: sink, err: errSink);
    final rendition = File(md).readAsStringSync();
    expect(rendition, contains('manages the users'));
    File(md).writeAsStringSync(
      rendition.replaceFirst('manages the users', 'manages the accounts'),
    );
    runSpecChecks(
      ['import-answers', '--allow-other-edits', yaml, md],
      out: sink,
      err: errSink,
    );
    expect('$err', isNot(contains('cannot rewrite')));
    final doc = SpecDocumentYaml.decode(
      File(yaml).readAsStringSync(),
      _tree,
    ).document;
    expect(
      doc.content('SBP/content'),
      'The tenant administrator manages the accounts.',
    );
    expect(File(yaml).readAsStringSync(), contains('    content: |2-\n'));
  });

  test('BSR-4 :spec-mark-secondary marks a provenance note in a |- value', () {
    final yaml = [
      'version: 2',
      'document:',
      '  SBP D00SolutionBlueprint:',
      '    content: |-',
      '      The record.',
      '',
      '      _Extrapolated — see iterations/x_notes.md._',
      '',
    ].join('\n');
    final r = markSecondaryInPlace(
      yaml,
      _tree,
      kinds: const {SecondaryKind.provenance},
    );
    expect(r.verified, isTrue, reason: r.failures.join('; '));
    expect(r.text, contains('    content: |2-\n'));
    expect(r.text, contains('(<~ iterations/x_notes.md)'));
  });
}

/// An IOSink collecting what is written into [buffer].
class _Sink implements IOSink {
  _Sink(this.buffer);
  final StringBuffer buffer;
  @override
  Encoding encoding = utf8;
  @override
  void write(Object? object) => buffer.write(object);
  @override
  void writeln([Object? object = '']) => buffer.writeln(object);
  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) =>
      buffer.writeAll(objects, separator);
  @override
  void writeCharCode(int charCode) => buffer.writeCharCode(charCode);
  @override
  void add(List<int> data) => buffer.write(utf8.decode(data));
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
