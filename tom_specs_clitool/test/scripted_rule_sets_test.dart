/// The rule sets of scripted checks tomspecs bundles (tom_specs spchk17):
/// the bundled file is the `rule_sets/` folder's, and a project's
/// `checks/scripted_checks.yaml` extends sets, overrides and disables their
/// checks beside its own.
@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:tom_specs_clitool/src/scripted_rule_sets.dart';
import 'package:tom_specs_clitool/src/spec_check_runner.dart';

const _meridian =
    '../tom_som_dart_v0/documents/meridian_order_management.tomspecs.yaml';

const _screens = '''
import 'package:tom_specs/checks_api.dart';

void main(Map params) {
  for (final r in specSet.items('SCREN')) {
    specSet.report(r['doc'], r['path'], params['say']);
  }
}
''';

/// A spec root with `checks/scripted_checks.yaml` of [config] and the
/// project's own script `screens.d4rt`.
Directory _specRoot(String config) {
  final dir = Directory.systemTemp.createTempSync('rule_sets_');
  addTearDown(() => dir.deleteSync(recursive: true));
  Directory('${dir.path}/checks').createSync();
  File('${dir.path}/checks/scripted_checks.yaml').writeAsStringSync(config);
  File('${dir.path}/checks/screens.d4rt').writeAsStringSync(_screens);
  return dir;
}

Future<(int, String)> _run(List<String> args) async {
  final out = _Sink();
  final code = await runSpecCheck(args, out: out, err: out);
  return (code, out.text);
}

Matcher _refused(String message) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', contains(message)),
);

void main() {
  test('RS-1: the bundled file is the rule_sets/ folder\'s', () {
    const target = 'lib/src/bundled_rule_sets.g.dart';
    expect(
      File(target).readAsStringSync(),
      generateBundledRuleSets(Directory('rule_sets'), target: target),
      reason: 'run dart run tool/bundle_rule_sets.dart',
    );
  });

  test('RS-2: every bundled set reads, its checks\' ids unique across the '
      'sets', () {
    expect(
      bundledRuleSets.keys,
      containsAll([
        'registry-identifiers',
        'operation-conventions',
        'data-model-conventions',
        'interaction-conventions',
      ]),
    );
    final ids = [
      for (final s in bundledRuleSets.values)
        for (final c in s.checks) c.id,
    ];
    expect(ids.toSet(), hasLength(ids.length));
    for (final s in bundledRuleSets.values) {
      expect(s.description, isNotEmpty, reason: s.name);
    }
  });

  test('RS-3: a project extends a set, overrides a check\'s parameters, '
      'severity and documents, disables one, and adds its own', () {
    final checks = resolveScriptedChecks('''
extends: [tomspecs:interaction-conventions]
overrides:
  responsive-screen-rule:
    severity: finding
    documents: [sbp]
    params: {exemptPhrase: one centred column}
disabled: [use-case-actors]
checks:
  - id: own
    script: own.d4rt
''', '/root/checks');
    expect(
      [for (final c in checks) c.id],
      ['action-safeguard-wording', 'responsive-screen-rule', 'own'],
    );
    final rule = checks[1];
    expect(rule.ruleSet, 'tomspecs:interaction-conventions');
    expect(
      rule.scriptPath,
      'tomspecs:interaction-conventions/responsive_screen_rule.d4rt',
    );
    expect(rule.source, contains('responsive screen rule'));
    expect(rule.severity, 'finding');
    expect(rule.documents, {'sbp'});
    // The parameter given replaces the set's; the others stay.
    expect(rule.params['exemptPhrase'], 'one centred column');
    expect(rule.params['exemptRowPattern'], contains('Server page'));
    expect(checks.last.scriptPath, '/root/checks/own.d4rt');
    expect(checks.last.source, isNull);
  });

  test('RS-4: what a configuration gets wrong is refused, naming it', () {
    List<ResolvedScriptedCheck> r(String yaml) =>
        resolveScriptedChecks(yaml, '/root');
    expect(
      () => r('extends: [tomspecs:nope]'),
      _refused('unknown rule set `tomspecs:nope`'),
    );
    expect(
      () => r('extends: [registry-identifiers]'),
      _refused('unknown rule set'),
    );
    expect(
      () => r('extend: [tomspecs:data-model-conventions]'),
      _refused('unknown key `extend`'),
    );
    expect(
      () => r('overrides: {}'),
      _refused('give `checks`, `extends` or both'),
    );
    expect(
      () => r(
        'extends: [tomspecs:data-model-conventions]\noverrides: {x: {severity: finding}}',
      ),
      _refused('overrides the unknown check x'),
    );
    expect(
      () => r(
        'extends: [tomspecs:data-model-conventions]\noverrides: {entity-summary-table: {params: {rowPatern: x}}}',
      ),
      _refused('entity-summary-table has no parameter `rowPatern`'),
    );
    expect(
      () => r(
        'extends: [tomspecs:data-model-conventions]\noverrides: {entity-summary-table: {severity: fatal}}',
      ),
      _refused('unknown severity fatal'),
    );
    expect(
      () => r(
        'extends: [tomspecs:data-model-conventions]\noverrides: {entity-summary-table: {param: {}}}',
      ),
      _refused('unknown key `param`'),
    );
    expect(
      () => r('extends: [tomspecs:data-model-conventions]\ndisabled: [x]'),
      _refused('disables the unknown check x'),
    );
    expect(
      () => r(
        'extends: [tomspecs:data-model-conventions]\nchecks: [{id: entity-summary-table, script: a.d4rt}]',
      ),
      _refused(
        'is a check of tomspecs:data-model-conventions; change it under `overrides`',
      ),
    );
    expect(
      () => r(
        'extends: [tomspecs:data-model-conventions, tomspecs:data-model-conventions]',
      ),
      _refused('the check entity-summary-table twice'),
    );
    // A parameter the set leaves to the project.
    expect(
      () => r('extends: [tomspecs:registry-identifiers]'),
      _refused('rule-identifiers needs the parameter `messageKeyPattern`'),
    );
    // Disabled, its parameters are not needed.
    expect(
      r(
        'extends: [tomspecs:registry-identifiers]\ndisabled: [rule-identifiers, description-keys]',
      ).map((c) => c.id),
      ['key-working-assumptions', 'interface-core-dependency'],
    );
  });

  test('RS-5: :spec-check runs a bundled set\'s scripts and the project\'s '
      'own in one call, the disabled check left out', () async {
    final root = _specRoot('''
extends: [tomspecs:interaction-conventions]
overrides:
  responsive-screen-rule: {severity: finding}
disabled: [action-safeguard-wording]
checks:
  - id: screens
    script: screens.d4rt
    params: {say: a screen}
''');
    final (code, out) = await _run([
      '--spec-root',
      root.path,
      '--json',
      _meridian,
    ]);
    expect(code, 1, reason: out);
    final json = jsonDecode(out) as Map<String, Object?>;
    expect(json['checks'], [
      'responsive-screen-rule',
      'use-case-actors',
      'screens',
    ]);
    expect(json['errors'], isEmpty);
    final findings = (json['findings'] as List).cast<Map<String, Object?>>();
    // The Meridian sample has no responsive screen rules: both screens.
    expect(
      [
        for (final f in findings)
          if (f['check'] == 'responsive-screen-rule') f['severity'],
      ],
      ['finding', 'finding'],
    );
    expect(findings.where((f) => f['check'] == 'screens'), hasLength(2));
  });

  test(
    'RS-6: process_checks.md describes every bundled set and its checks',
    () {
      final doc = File('doc/process_checks.md').readAsStringSync();
      for (final s in bundledRuleSets.values) {
        expect(doc, contains('`$ruleSetScheme${s.name}`'), reason: s.name);
        for (final c in s.checks) {
          expect(doc, contains('`${c.id}`'), reason: '${s.name} ${c.id}');
          for (final k in c.params.keys) {
            expect(doc, contains('`$k`'), reason: '${c.id} $k');
          }
        }
      }
      for (final k in [...scriptedChecksKeys, ...scriptedCheckOverrideKeys]) {
        expect(doc, contains('`$k`'), reason: k);
      }
    },
  );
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
