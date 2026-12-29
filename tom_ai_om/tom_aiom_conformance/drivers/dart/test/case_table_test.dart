// The case-table format: the shared validation findings of the self-test's
// invalid tables, JSON Pointers and the concept of a table's file name.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_aiom_conformance_driver/tom_aiom_conformance_driver.dart';

final _selftest = p.normalize(p.join(Directory.current.path, '..', 'selftest'));

void main() {
  group('case tables', () {
    test('AIOMC-CT-1: the self-test\'s invalid tables give exactly the shared findings, in order', () {
      final expected =
          jsonDecode(File(p.join(_selftest, 'invalid_expected.json')).readAsStringSync()) as Map<String, Object?>;
      final tables = readCaseTables(
        Directory(p.join(_selftest, 'invalid')),
        fixturesRoot: p.join(_selftest, 'fixtures'),
        expectedRoot: p.join(_selftest, 'expected'),
      );
      expect(tables.map((t) => t.file).toList(), expected.keys.toList()..sort());
      for (final t in tables) {
        expect(t.isValid, isFalse, reason: t.file);
        expect([for (final e in t.errors) e.toJson()], expected[t.file], reason: t.file);
      }
    });

    test('AIOMC-CT-2: the self-test\'s sample table is valid, with every case parsed', () {
      final tables = readCaseTables(
        Directory(p.join(_selftest, 'cases')),
        fixturesRoot: p.join(_selftest, 'fixtures'),
        expectedRoot: p.join(_selftest, 'expected'),
      );
      expect(tables, hasLength(1));
      final t = tables.single;
      expect(t.errors, isEmpty);
      expect((t.model, t.concept), ('pom', 'sample'));
      expect(t.cases.map((c) => c.op), ['read', 'roundTrip', 'roundTrip', 'edit', 'reject']);
      final edit = t.cases[3].edits.single;
      expect((edit.op, edit.path, edit.value), ('set', '/status', 'done'));
      expect((t.cases[4].error!.code, t.cases[4].error!.path), ('enumValue', '/status'));
    });

    test('AIOMC-CT-3: JSON Pointers', () {
      for (final ok in ['', '/', '/a', '/a/0/b', '/a~0b', '/a~1b']) {
        expect(isJsonPointer(ok), isTrue, reason: ok);
      }
      for (final bad in ['a', 'a/b', '/a~2', '/a~']) {
        expect(isJsonPointer(bad), isFalse, reason: bad);
      }
    });

    test('AIOMC-CT-4: the concept of a table file', () {
      expect(conceptOfTableFile('todo_cases.json'), 'todo');
      expect(conceptOfTableFile('fleet_file_cases.json'), 'fleet_file');
      expect(conceptOfTableFile('todo.json'), isNull);
    });

    test('AIOMC-CT-5: a missing cases folder gives no tables', () {
      expect(readCaseTables(Directory(p.join(_selftest, 'no_such_folder'))), isEmpty);
    });
  });
}
