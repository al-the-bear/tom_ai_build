/// `tomspecs :spec-check` (spchk14): a project's scripted checks run in one
/// process on tom_aibuild_base's warm engine, on the shared Meridian sample
/// with a checks folder written per case.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_specs_clitool/src/spec_check_runner.dart';

const _meridian =
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml';

const _operations = '''
import 'package:tom_specs/checks_api.dart';

void main(Map params) {
  for (final r in specSet.items('SVOPE')) {
    final name = specSet.field(r['doc'], r['path'], 'content', 'operationName');
    if (name.startsWith(params['prefix'])) {
      specSet.report(r['doc'], r['path'], 'operation `\$name`');
    }
  }
}
''';

const _screens = '''
import 'package:tom_specs/checks_api.dart';

void main(Map params) {
  for (final r in specSet.items('SCREN')) {
    specSet.report(r['doc'], r['path'], 'a screen');
  }
}
''';

/// A spec root with `checks/scripted_checks.yaml` of [config] and the
/// scripts [scripts] (file name → source).
Directory _specRoot(String config, Map<String, String> scripts) {
  final dir = Directory.systemTemp.createTempSync('spec_check_');
  addTearDown(() => dir.deleteSync(recursive: true));
  Directory('${dir.path}/checks/scripts').createSync(recursive: true);
  File('${dir.path}/checks/$scriptedChecksFile').writeAsStringSync(config);
  scripts.forEach(
    (name, source) =>
        File('${dir.path}/checks/scripts/$name').writeAsStringSync(source),
  );
  return dir;
}

const _config = '''
checks:
  - id: fetch-operations
    script: scripts/operations.d4rt
    severity: finding
    documents: [sbp]
    params:
      prefix: fetch
  - id: screens
    script: scripts/screens.d4rt
''';

Future<(int, String, String)> _run(List<String> args) async {
  final out = _Sink();
  final err = _Sink();
  final code = await runSpecCheck(args, out: out, err: err);
  return (code, out.text, err.text);
}

void main() {
  test('SCK-1: every configured script runs; findings set the exit code, '
      'warnings do not', () async {
    final root = _specRoot(_config, {
      'operations.d4rt': _operations,
      'screens.d4rt': _screens,
    });
    final (code, out, _) = await _run(['--spec-root', root.path, _meridian]);
    expect(code, 1);
    final lines = out.trim().split('\n');
    expect(
      lines.where((l) => l.startsWith('FINDING   fetch-operations sbp ')),
      hasLength(1),
    );
    expect(lines, contains(contains('operation `fetchOrderWorkList`')));
    expect(
      lines.where((l) => l.startsWith('WARNING   screens sbp ')),
      hasLength(2),
    );
    expect(
      lines.last,
      startsWith(
        'check     2 check(s) on 1 document(s): 1 finding(s), 2 warning(s);',
      ),
    );
  });

  test('SCK-2: warnings alone are clean; --strict makes them fail', () async {
    final root = _specRoot(
      'checks:\n  - id: screens\n    script: scripts/screens.d4rt\n',
      {'screens.d4rt': _screens},
    );
    expect((await _run(['--spec-root', root.path, _meridian])).$1, 0);
    expect(
      (await _run(['--spec-root', root.path, '--strict', _meridian])).$1,
      1,
    );
  });

  test('SCK-3: --json reports the findings and the timings of every round, '
      'the scripts parsed once and run warm after', () async {
    final root = _specRoot(_config, {
      'operations.d4rt': _operations,
      'screens.d4rt': _screens,
    });
    final (code, out, _) = await _run([
      '--spec-root',
      root.path,
      '--rounds',
      '2',
      '--json',
      _meridian,
    ]);
    expect(code, 1);
    final json = jsonDecode(out) as Map<String, Object?>;
    expect(json['format'], 'spec-check');
    expect(json['checks'], ['fetch-operations', 'screens']);
    expect(json['findingCount'], 1);
    expect(json['warningCount'], 2);
    // The findings are the first round's, not collected again.
    expect(json['findings'], hasLength(3));
    final timings = json['timings'] as Map<String, Object?>;
    final runs = timings['runs'] as List;
    expect(
      [for (final r in runs) '${r['round']} ${r['check']}'],
      ['1 fetch-operations', '1 screens', '2 fetch-operations', '2 screens'],
    );
    expect(timings['warmCalls'], greaterThanOrEqualTo(2));
  });

  test('SCK-4: a project without scripted checks is clean', () async {
    final dir = Directory.systemTemp.createTempSync('spec_check_none_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final (code, out, _) = await _run(['--spec-root', dir.path, _meridian]);
    expect(code, 0);
    expect(out, startsWith('check     no scripted checks'));
  });

  test('SCK-5: a script that fails, is missing or imports what it may not '
      'is an error of its check; the others still run', () async {
    final root = _specRoot(
      'checks:\n'
      '  - id: broken\n    script: scripts/broken.d4rt\n'
      '  - id: missing\n    script: scripts/missing.d4rt\n'
      '  - id: io\n    script: scripts/io.d4rt\n'
      '  - id: screens\n    script: scripts/screens.d4rt\n',
      {
        'broken.d4rt':
            "import 'package:tom_specs/checks_api.dart';\n"
            "void main(Map params) { specSet.noSuchCall(); }\n",
        'io.d4rt':
            "import 'package:http/http.dart';\nvoid main(Map params) {}\n",
        'screens.d4rt': _screens,
      },
    );
    final (code, out, _) = await _run(['--spec-root', root.path, _meridian]);
    expect(code, 1);
    expect(out, contains('ERROR     broken: '));
    expect(out, contains('ERROR     missing: no script at '));
    expect(out, contains('ERROR     io: '));
    expect(out, contains('3 failed'));
    expect(
      out.split('\n').where((l) => l.startsWith('WARNING   screens ')),
      hasLength(2),
    );
  });

  test('SCK-6: a bad configuration or option is a usage error', () async {
    final unknown = _specRoot(
      'checks:\n  - id: x\n    script: x.d4rt\n    severity: fatal\n',
      {},
    );
    final (code, _, err) = await _run(['--spec-root', unknown.path, _meridian]);
    expect(code, 2);
    expect(err, contains('unknown severity fatal'));
    final twice = _specRoot(
      'checks:\n  - id: x\n    script: x.d4rt\n  - id: x\n    script: y\n',
      {},
    );
    expect((await _run(['--spec-root', twice.path, _meridian])).$1, 2);
    expect((await _run(['--rounds', '0', _meridian])).$1, 2);
    expect((await _run(['--config', 'nope.yaml', _meridian])).$1, 2);
    expect((await _run([])).$1, 2);
  });

  test('SCK-7: the configuration reads params as plain values', () {
    final checks = ScriptedCheck.parse(
      'checks:\n  - id: a\n    script: s/a.d4rt\n    documents: [sbp, ifm]\n'
          '    params:\n      words: [x, y]\n      nested: {k: 1}\n',
      '/root/checks',
    );
    expect(checks.single.scriptPath, '/root/checks/s/a.d4rt');
    expect(checks.single.severity, 'warning');
    expect(checks.single.documents, {'sbp', 'ifm'});
    expect(checks.single.params, {
      'words': ['x', 'y'],
      'nested': {'k': 1},
    });
    expect(checks.single.params['words'], isA<List<Object?>>());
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
