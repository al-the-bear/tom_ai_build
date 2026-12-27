/// The per-call cache of what `tomspecs` commands load (spchk15): several
/// commands in one call decode each document once and share the D4rt
/// engine, and print what they print run alone.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_aibuild_base/d4rt.dart';
import 'package:tom_specs_clitool/src/spec_load_cache.dart';

import '../bin/tomspecs.dart';

const _meridian =
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml';

const _screens = '''
import 'package:tom_specs/checks_api.dart';

void main(Map params) {
  for (final r in specSet.items('SCREN')) {
    specSet.report(r['doc'], r['path'], 'a screen');
  }
}
''';

/// A spec root whose `checks/` configures one warning check.
Directory _specRoot() {
  final dir = Directory.systemTemp.createTempSync('spec_load_cache_');
  addTearDown(() => dir.deleteSync(recursive: true));
  Directory('${dir.path}/checks').createSync();
  File(
    '${dir.path}/checks/scripted_checks.yaml',
  ).writeAsStringSync('checks:\n  - id: screens\n    script: screens.d4rt\n');
  File('${dir.path}/checks/screens.d4rt').writeAsStringSync(_screens);
  return dir;
}

/// Runs `tomspecs` with [args], stdout and stderr captured together.
Future<(int, String)> _run(List<String> args, [SpecLoadCache? cache]) async {
  final sink = _Capture();
  final code = await IOOverrides.runZoned(
    () =>
        runTomspecs(args, out: sink.buffer, err: sink.buffer, loadCache: cache),
    stdout: () => sink,
    stderr: () => sink,
  );
  return (code, sink.buffer.toString());
}

void main() {
  test('SLC-1: a call of several commands prints what each prints alone, '
      'and decodes the document once', () async {
    final root = _specRoot();
    final inventory = '${root.path}/inventory.md';
    final commands = [
      [':spec-validate', _meridian],
      [':spec-text-references', _meridian],
      [':spec-usage', _meridian],
      [':spec-inventory', _meridian, '--out', inventory],
      [':spec-check', '--spec-root', root.path, _meridian],
    ];
    final alone = StringBuffer();
    for (final c in commands) {
      final (code, out) = await _run(c);
      expect(code, 0, reason: '${c.first}:\n$out');
      alone.write(out);
    }
    final cache = SpecLoadCache();
    final (code, together) = await _run([
      for (final c in commands) ...c,
    ], cache);
    expect(code, 0);
    expect(together, alone.toString());
    expect(cache.stats.decodes, 1);
    expect(cache.stats.decodeHits, commands.length - 1);
    expect(cache.stats.rootReads, 1);
    expect(cache.stats.trees, 1);
    expect(cache.stats.schemas, 1);
  });

  test(
    'SLC-2: two scripted-check commands in one call run on the one '
    'interpreter, the script parsed once and the document decoded once',
    () async {
      final root = _specRoot();
      // The spec root is found from the document: no option to give twice.
      final doc = '${root.path}/documents/m.tomspecs.yaml';
      File(doc)
        ..parent.createSync()
        ..writeAsStringSync(File(_meridian).readAsStringSync());
      final engine = ScriptEngine.instance;
      final parsed = engine.parsed;
      final warm = engine.warmCalls;
      final cache = SpecLoadCache();
      final (code, out) = await _run([
        ':spec-check',
        doc,
        ':spec-check',
        doc,
      ], cache);
      expect(code, 0, reason: out);
      expect(
        out.split('\n').where((l) => l.startsWith('check     1 check(s)')),
        hasLength(2),
      );
      expect(engine.interpreters, 1);
      expect(engine.parsed - parsed, lessThanOrEqualTo(1));
      expect(engine.warmCalls - warm, greaterThanOrEqualTo(1));
      expect(cache.stats.decodes, 1);
      expect(cache.stats.decodeHits, 1);
    },
  );

  test('SLC-3: each hit is its own copy, and another text decodes again', () {
    final text = File(_meridian).readAsStringSync();
    final cache = SpecLoadCache();
    final tree = cache.tree('D00SolutionBlueprint');
    final first = cache.decode(text, tree).document;
    final path = first.contentPaths.first;
    final value = first.content(path);
    first.setContent(path, 'changed in memory');
    final second = cache.decode(text, tree).document;
    expect(second.content(path), value);
    expect(identical(first, second), isFalse);
    expect(cache.stats.decodes, 1);
    expect(cache.stats.decodeHits, 1);
    // A file an earlier command wrote has another text: decoded again.
    final written = text.replaceFirst(
      'modelVersion:',
      '# written\nmodelVersion:',
    );
    cache.decode(written, tree);
    expect(cache.stats.decodes, 2);
  });

  test('SLC-4: outside a call nothing is cached', () async {
    expect(SpecLoadCache.current, isNull);
    final seen = await SpecLoadCache.run(() async => SpecLoadCache.current);
    expect(seen, isNotNull);
    expect(SpecLoadCache.current, isNull);
  });
}

/// stdout and stderr captured into one buffer.
class _Capture implements Stdout {
  final buffer = StringBuffer();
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
  Future<void> flush() async {}
  @override
  bool get hasTerminal => false;
  @override
  bool get supportsAnsiEscapes => false;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
