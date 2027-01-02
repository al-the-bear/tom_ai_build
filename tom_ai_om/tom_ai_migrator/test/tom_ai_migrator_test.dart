// The migrator on fixture workspaces (test/fixtures/ws_*): the stamp read and written as the extension does, the plan
// per workspace (format 16 up to date, older or unstamped to the extension's migrations, newer to a newer tommigrator),
// the steps applied with the stamp of each major reached, and the command's exit codes.
import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:tom_ai_migrator/tom_ai_migrator.dart';
import 'package:tom_aiom_dart/tom_aiom_dart.dart';
import 'package:tom_build_base/tom_build_base_v2.dart';

String fixture(String name) => p.join(Directory.current.path, 'test', 'fixtures', name);

/// A scratch copy of the fixture workspace [name].
String copyWorkspace(String name) {
  final to = Directory.systemTemp.createTempSync('tommigrator_').path;
  final from = Directory(fixture(name));
  for (final f in from.listSync(recursive: true).whereType<File>()) {
    final target = File(p.join(to, p.relative(f.path, from: from.path)));
    target.parent.createSync(recursive: true);
    f.copySync(target.path);
  }
  addTearDown(() => Directory(to).deleteSync(recursive: true));
  return to;
}

/// A step from [from] that appends a line to every `quest.yaml` under `_ai/quests/`.
class _AppendStep extends MigrationStep {
  const _AppendStep(super.from);

  @override
  String get description => 'quest.yaml gains format: ${from + 1}';

  List<File> _files(MigrationTarget t) =>
      Directory(p.join(t.aiDir, 'quests'))
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => p.basename(f.path) == 'quest.yaml')
          .toList();

  @override
  List<String> plan(MigrationTarget target) => [for (final f in _files(target)) p.relative(f.path, from: target.root)];

  @override
  List<String> apply(MigrationTarget target) {
    for (final f in _files(target)) {
      f.writeAsStringSync('${f.readAsStringSync()}format: $to\n');
    }
    return plan(target);
  }
}

Future<(ToolResult, List<String>)> run(
  List<String> args, {
  List<MigrationStep>? steps,
  int latest = latestFormatMajor,
  String? cwd,
}) async {
  final lines = <String>[];
  final result = await runZoned(
    () => ToolRunner(
      tool: tommigratorTool,
      executors: createTommigratorExecutors(steps: steps, latest: latest, cwd: cwd, now: () => DateTime(2027, 1, 2)),
      output: StringBuffer(),
      errorOutput: StringBuffer(),
    ).run(args),
    zoneSpecification: ZoneSpecification(print: (self, parent, zone, line) => lines.add(line)),
  );
  return (result, lines);
}

void main() {
  group('AIOMMIGR-STAMP: the format stamp', () {
    test('AIOMMIGR-STAMP-1: read as the extension reads it; written byte for byte as it writes it', () {
      final read = readFormatStamp(p.join(fixture('ws_16'), '_ai'));
      expect(read, isA<StampFound>().having((r) => r.stamp, 'stamp', const FormatStamp(16, '2026-12-22')));
      expect(
        formatStampText(const FormatStamp(16, '2026-12-22')),
        File(p.join(fixture('ws_16'), '_ai', formatStampFile)).readAsStringSync(),
      );
      expect(formatStampText(const FormatStamp(17, 'soon')), endsWith("version: 17\ndate: 'soon'\n"));
      expect(readFormatStamp(p.join(fixture('ws_missing'), '_ai')), isA<StampMissing>());
      expect(readFormatStamp(p.join(fixture('ws_unreadable'), '_ai')), isA<StampUnreadable>());
      expect(localDate(DateTime(2027, 1, 2)), '2027-01-02');
    });
  });

  group('AIOMMIGR-PLAN: what the migrator does with a workspace', () {
    test('AIOMMIGR-PLAN-1: format 16 is the first and, today, the latest major; the migrator has no steps yet', () {
      expect(firstGeneratedMajor, 16);
      expect(latestFormatMajor, 16);
      expect([bkomFormatMajor, wsomFormatMajor, fomFormatMajor, pomFormatMajor], everyElement(latestFormatMajor));
      expect(migrationSteps, isEmpty);
    });

    MigrationPlan planOf(String ws) => planMigration(readFormatStamp(p.join(fixture(ws), '_ai')));

    test('AIOMMIGR-PLAN-2: format 16 is up to date: nothing to migrate', () {
      final plan = planOf('ws_16');
      expect(plan.state, MigrationState.upToDate);
      expect(plan.message, 'the files are in format 16, the latest: nothing to migrate');
    });

    test('AIOMMIGR-PLAN-3: older than 16, no stamp or an unreadable one: bring it to 16 with the extension first', () {
      for (final ws in ['ws_15', 'ws_missing', 'ws_unreadable']) {
        final plan = planOf(ws);
        expect(plan.state, MigrationState.needsExtension, reason: ws);
        expect(
          plan.message,
          contains("bring it to 16 with the extension's migrations first: @T: Migrate _ai Formats"),
          reason: ws,
        );
      }
      expect(planOf('ws_15').message, startsWith('the files are in format 15, older than 16'));
      expect(planOf('ws_missing').message, startsWith('no format stamp'));
      expect(planOf('ws_unreadable').message, contains('does not read (no version'));
    });

    test('AIOMMIGR-PLAN-4: newer than the migrator knows: a newer tommigrator', () {
      final plan = planOf('ws_17');
      expect(plan.state, MigrationState.newer);
      expect(
        plan.message,
        'the files are in format 17; this tommigrator knows formats up to 16: install a newer tommigrator',
      );
    });

    test('AIOMMIGR-PLAN-5: with a later latest major, the steps in order; a gap is no path', () {
      final read = readFormatStamp(p.join(fixture('ws_16'), '_ai'));
      final plan = planMigration(read, steps: const [_AppendStep(17), _AppendStep(16)], latest: 18);
      expect(plan.state, MigrationState.migrate);
      expect([for (final s in plan.steps) '${s.from}→${s.to}'], ['16→17', '17→18']);
      final gap = planMigration(read, steps: const [_AppendStep(16)], latest: 18);
      expect(gap.state, MigrationState.noPath);
      expect(gap.message, 'no migration step from format 17 to 18: this tommigrator is incomplete');
    });
  });

  group('AIOMMIGR-RUN: the steps applied', () {
    test('AIOMMIGR-RUN-1: a dry run writes nothing; a run rewrites the files and stamps the major reached', () {
      final root = copyWorkspace('ws_16');
      final target = MigrationTarget(root: root, aiDir: p.join(root, '_ai'));
      final quest = File(p.join(root, '_ai', 'quests', 'demo', 'quest.yaml'));
      final stamp = File(p.join(root, '_ai', formatStampFile));
      final before = (quest.readAsStringSync(), stamp.readAsStringSync());
      final plan = planMigration(readFormatStamp(target.aiDir), steps: const [_AppendStep(16)], latest: 17);

      final dry = runMigration(plan, target, dryRun: true);
      expect(dry.steps.single.files, ['_ai/quests/demo/quest.yaml']);
      expect((quest.readAsStringSync(), stamp.readAsStringSync()), before);

      final done = runMigration(plan, target, now: DateTime(2027, 1, 2));
      expect(done.steps.single.from, 16);
      expect(quest.readAsStringSync(), 'id: demo\ntype: folder\nformat: 17\n');
      expect(stamp.readAsStringSync(), formatStampText(const FormatStamp(17, '2027-01-02')));
      expect(planMigration(readFormatStamp(target.aiDir), latest: 17).state, MigrationState.upToDate);
    });

    test('AIOMMIGR-RUN-2: a plan that is not a migration changes nothing', () {
      final root = copyWorkspace('ws_15');
      final target = MigrationTarget(root: root, aiDir: p.join(root, '_ai'));
      final report = runMigration(planMigration(readFormatStamp(target.aiDir)), target);
      expect(report.steps, isEmpty);
      expect(readFormatStamp(target.aiDir), isA<StampFound>().having((r) => r.stamp.version, 'version', 15));
    });
  });

  group('AIOMMIGR-CMD: tommigrator check and migrate', () {
    test(
      'AIOMMIGR-CMD-1: check: exit 0 in format 16, 1 otherwise; the workspace found from a folder inside it',
      () async {
        final (ok, lines) = await run(['check'], cwd: p.join(fixture('ws_16'), '_ai', 'quests'));
        expect(ok.success, isTrue);
        expect(lines, contains('format     16 (latest 16)'));
        for (final ws in ['ws_15', 'ws_missing', 'ws_unreadable', 'ws_17']) {
          final (r, _) = await run(['check', '--root', fixture(ws)]);
          expect((r.success, r.exitCode), (false, 1), reason: ws);
        }
        final (byAi, _) = await run(['check', '--ai', p.join(fixture('ws_16'), '_ai')]);
        expect(byAi.success, isTrue);
      },
    );

    test('AIOMMIGR-CMD-2: no workspace and unknown options are usage errors (exit 2)', () async {
      final empty = Directory.systemTemp.createTempSync('tommigrator_empty_');
      addTearDown(() => empty.deleteSync(recursive: true));
      expect((await run(['check'], cwd: empty.path)).$1.exitCode, 2);
      expect((await run(['check', '--root', empty.path])).$1.exitCode, 2);
      expect((await run(['migrate', '--nope'])).$1.exitCode, 2);
    });

    test(
      'AIOMMIGR-CMD-3: migrate: nothing to migrate in 16; refused, nothing written, for an older workspace',
      () async {
        final (ok, lines) = await run(['migrate', '--root', fixture('ws_16')]);
        expect(ok.success, isTrue);
        expect(lines.last, 'tommigrator: the files are in format 16, the latest: nothing to migrate');
        final root = copyWorkspace('ws_15');
        final stamp = File(p.join(root, '_ai', formatStampFile)).readAsStringSync();
        final (refused, _) = await run(['migrate', '--root', root]);
        expect((refused.success, refused.exitCode), (false, 1));
        expect(File(p.join(root, '_ai', formatStampFile)).readAsStringSync(), stamp);
      },
    );

    test('AIOMMIGR-CMD-4: with a step, check asks for migrate; --dry-run lists; migrate rewrites and stamps', () async {
      final root = copyWorkspace('ws_16');
      const steps = [_AppendStep(16)];
      final (pending, _) = await run(['check', '--root', root], steps: steps, latest: 17);
      expect((pending.success, pending.exitCode), (false, 1));
      final (dry, dryLines) = await run(['migrate', '--root', root, '--dry-run'], steps: steps, latest: 17);
      expect(dry.success, isTrue);
      expect(dryLines, containsAll(['step       16 → 17: 1 file(s) would change', '  _ai/quests/demo/quest.yaml']));
      expect(readFormatStamp(p.join(root, '_ai')), isA<StampFound>().having((r) => r.stamp.version, 'version', 16));
      final (done, lines) = await run(['migrate', '--root', root], steps: steps, latest: 17);
      expect(done.success, isTrue);
      expect(lines.last, 'tommigrator: the files are in format 17 now');
      expect(
        File(p.join(root, '_ai', formatStampFile)).readAsStringSync(),
        formatStampText(const FormatStamp(17, '2027-01-02')),
      );
    });
  });
}
