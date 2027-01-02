// The format major (DP-part-definition-4): within a major only additions; a breaking change without the next major is
// a problem and nothing is written; a raised major starts a new shape and names the frozen package it needs.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aiom_generator/tom_aiom_generator.dart';

import 'support/fixtures.dart';

Map<String, Object?> _shape({
  int major = 16,
  Map<String, Object?> fields = const {},
  bool open = false,
  List<String> rules = const [],
  Map<String, Object?> more = const {},
  Map<String, Object?> enums = const {},
}) => {
  'model': 'fom',
  'formatMajor': major,
  'classes': {
    'Host': {'open': open, 'mapRoot': false, 'rules': rules, 'fields': fields},
    ...more,
  },
  'enums': enums,
};

Map<String, Object?> _field({
  String type = 'String',
  bool required = false,
  bool nullable = false,
  List<String>? values,
  Map<String, Object?> extra = const {},
}) => {
  'type': type,
  'required': required,
  'nullable': nullable,
  'unique': false,
  'values': ?values,
  'rules': const <String>[],
  ...extra,
};

List<String> _changes(Map<String, Object?> before, Map<String, Object?> after) => [
  for (final c in breakingChanges(before, after)) '$c',
];

void main() {
  group('AIOMGEN-FMT-1: breaking changes within a major', () {
    final base = _shape(
      open: true,
      rules: ['@OnePresent({"keys":["a","b"]})'],
      fields: {
        'id': _field(required: true),
        'alias': _field(extra: {'minLength': 2, 'maxLength': 4}),
        'platform': _field(values: ['darwin', 'linux']),
        'note': _field(nullable: true),
      },
      enums: {
        'ShellKind': ['bash', 'gitbash'],
      },
    );

    test('additions are allowed: a class, an optional field, an enum value, a loosened bound, a dropped rule', () {
      final after = _shape(
        open: true,
        fields: {
          'id': _field(required: true),
          'alias': _field(extra: {'minLength': 1}),
          'platform': _field(values: ['darwin', 'linux', 'win32']),
          'note': _field(nullable: true),
          'since': _field(),
        },
        more: {
          'Extra': {'open': false, 'mapRoot': false, 'rules': <String>[], 'fields': <String, Object?>{}},
        },
        enums: {
          'ShellKind': ['bash', 'gitbash', 'zsh'],
        },
      );
      expect(_changes(base, after), isEmpty);
    });

    test('a removed field, class or enum value, a changed type and tightened fields break', () {
      final after = _shape(
        fields: {
          'id': _field(type: 'int', required: true),
          'alias': _field(required: true, extra: {'minLength': 3, 'maxLength': 3}),
          'platform': _field(values: ['darwin']),
          'rank': _field(required: true),
        },
        rules: ['@OnePresent({"keys":["a","c"]})'],
        enums: {
          'ShellKind': ['bash'],
        },
      );
      expect(_changes(base, after), [
        'fom Host: the class is closed now (was @Open)',
        'fom Host: a rule was added or changed: `@OnePresent({"keys":["a","c"]})`',
        'fom Host.id: the type changed from String to int',
        'fom Host.alias: the field is required now',
        'fom Host.alias: minLength raised: 3',
        'fom Host.alias: maxLength lowered: 3',
        'fom Host.platform: values removed: linux',
        'fom Host.note: the field was removed (keep it declared: an unused field stays readable)',
        'fom Host.rank: a new field is required (an older file does not have it)',
        'fom ShellKind: enum values removed: gitbash',
      ]);
      expect(_changes(base, {...base, 'classes': <String, Object?>{}}), ['fom Host: the class was removed']);
    });

    test('a raised major starts a new shape; a lowered one is itself a breaking change', () {
      expect(_changes(base, _shape(major: 17)), isEmpty);
      expect(_changes(base, _shape(major: 15)), ['fom: the format major went from 16 to 15; a major is never lowered']);
    });

    test('the shape is canonical JSON: keys sorted, the format major and every model', () async {
      final om = scratchOm('sample_definition');
      addTearDown(() => Directory(om.omRoot).deleteSync(recursive: true));
      final definition = await AiomDefinition.read(om.definition);
      final shapes = emitFormatShapes(definition);
      expect(shapes.keys, [
        'format/bkom.shape.json',
        'format/wsom.shape.json',
        'format/fom.shape.json',
        'format/pom.shape.json',
      ]);
      final fom = shapes['format/fom.shape.json']!;
      expect(fom, contains('"formatMajor": 16'));
      expect(fom, contains('"private_names": {'));
      expect(fom.indexOf('"FleetFile"'), lessThan(fom.indexOf('"FleetHost"')));
    });
  });

  group('AIOMGEN-FMT-2: the generator refuses a breaking change without the next major', () {
    late ({String omRoot, String definition}) om;
    setUp(() => om = scratchOm('sample_definition'));
    tearDown(() => Directory(om.omRoot).deleteSync(recursive: true));

    File fleet() => File(p.join(om.definition, 'lib', 'src', 'fom', 'fleet.dart'));
    File shape() => File(p.join(om.omRoot, 'schemas', 'format', 'fom.shape.json'));

    test('a removed field is a problem: nothing written, --check fails too; the next major writes', () async {
      final first = await generate(omRoot: om.omRoot, definitionPath: om.definition);
      expect(first.problems, isEmpty);
      expect(first.written, contains('schemas/format/fom.shape.json'));
      final committed = shape().readAsStringSync();

      fleet().writeAsStringSync(
        fleet().readAsStringSync().replaceFirst(
          '  /// A short alias.\n  @Field(minLength: 2, maxLength: 4)\n  String? alias;\n',
          '',
        ),
      );
      final refused = await generate(omRoot: om.omRoot, definitionPath: om.definition);
      expect(refused.written, isEmpty);
      expect(refused.problems, [
        'format major 16: fom FleetHost.alias: the field was removed (keep it declared: an unused field stays readable) '
            "— a breaking change needs the next major (@ObjectModel('fom', formatMajor: 17); the README's procedure)",
      ]);
      expect(shape().readAsStringSync(), committed);
      expect((await generate(omRoot: om.omRoot, definitionPath: om.definition, check: true)).problems, hasLength(1));

      for (final model in ['bkom', 'wsom', 'fom', 'pom']) {
        final root = File(p.join(om.definition, 'lib', 'src', model, '$model.dart'));
        root.writeAsStringSync(root.readAsStringSync().replaceFirst('formatMajor: 16', 'formatMajor: 17'));
      }
      final bumped = await generate(omRoot: om.omRoot, definitionPath: om.definition);
      expect(bumped.problems, isEmpty);
      expect(bumped.notes, [
        'format major 16 → 17 (bkom, wsom, fom, pom): freeze the released major as tom_aiom_dart_v16 and give the '
            'migrator its steps (tom_ai_migrator/README.md)',
      ]);
      expect(shape().readAsStringSync(), contains('"formatMajor": 17'));
    });

    test('an added optional field passes and is recorded in the shape, so removing it later breaks', () async {
      await generate(omRoot: om.omRoot, definitionPath: om.definition);
      fleet().writeAsStringSync(
        fleet().readAsStringSync().replaceFirst(
          '  /// When it was last seen.',
          '  /// Its owner.\n  String? owner;\n\n  /// When it was last seen.',
        ),
      );
      final added = await generate(omRoot: om.omRoot, definitionPath: om.definition);
      expect(added.problems, isEmpty);
      expect(shape().readAsStringSync(), contains('"owner": {'));
      fleet().writeAsStringSync(fleet().readAsStringSync().replaceFirst('  /// Its owner.\n  String? owner;\n\n', ''));
      expect(
        (await generate(omRoot: om.omRoot, definitionPath: om.definition)).problems.single,
        contains('FleetHost.owner'),
      );
    });

    test('--accept-compatible: a changed pattern is written as accepted; a removal never is; not with check', () async {
      await generate(omRoot: om.omRoot, definitionPath: om.definition);
      fleet().writeAsStringSync(
        fleet().readAsStringSync().replaceFirst(
          r"@Field(pattern: r'^[a-z][a-z0-9]*$')",
          r"@Field(pattern: r'^[a-z][a-z0-9_]*$')",
        ),
      );
      final flagged = await generate(omRoot: om.omRoot, definitionPath: om.definition);
      expect(flagged.written, isEmpty);
      expect(flagged.problems.single, contains(r'FleetFile.driver: pattern changed: `^[a-z][a-z0-9_]*$`'));
      expect(flagged.problems.single, endsWith(', or --accept-compatible when it reads every file the old shape read'));
      final accepted = await generate(omRoot: om.omRoot, definitionPath: om.definition, acceptCompatible: true);
      expect(accepted.problems, isEmpty);
      expect(accepted.notes, [
        r'format major 16: accepted as compatible: fom FleetFile.driver: pattern changed: `^[a-z][a-z0-9_]*$`',
      ]);
      expect((await generate(omRoot: om.omRoot, definitionPath: om.definition, check: true)).ok, isTrue);

      fleet().writeAsStringSync(
        fleet().readAsStringSync().replaceFirst(
          '  /// A short alias.\n  @Field(minLength: 2, maxLength: 4)\n  String? alias;\n',
          '',
        ),
      );
      final removal = await generate(omRoot: om.omRoot, definitionPath: om.definition, acceptCompatible: true);
      expect(removal.problems.single, contains('FleetHost.alias: the field was removed'));
      expect(removal.problems.single, isNot(contains('--accept-compatible')));
      expect(
        () => generate(omRoot: om.omRoot, definitionPath: om.definition, check: true, acceptCompatible: true),
        throwsArgumentError,
      );
    });
  });
}
