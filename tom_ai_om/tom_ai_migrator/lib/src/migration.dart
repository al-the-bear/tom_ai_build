/// The migration of a workspace to the latest format major (decisions DP-part-definition-4, -5, -6): the workspace's
/// stamp names the major its `_ai` and workspace files are in; the migrator applies its steps, each from one major to
/// the next, until the files are in the latest major, and stamps each major reached.
///
/// Format 16 is the first major the generated models describe. A workspace older than that (or without a stamp) is
/// not the migrator's: the Tom AI extension's migrations bring it to 16 first. Today 16 is the only major, so there are
/// no steps yet ([migrationSteps] is empty) and a workspace in format 16 is up to date.
library;

import 'package:tom_aiom_dart/tom_aiom_dart.dart';

import 'format_stamp.dart';

/// The first format major the generated models describe; older workspaces go through the extension's migrations.
const int firstGeneratedMajor = 16;

/// The latest format major: the generated model's (every model of it has the same major, the definition's rule).
const int latestFormatMajor = pomFormatMajor;

/// How to run the extension's migrations, for a workspace older than [firstGeneratedMajor].
const String extensionMigrationCommand =
    '@T: Migrate _ai Formats in the Tom AI extension (or, in a checkout of tom_vscode_extension: '
    'npm run migrate:ai-formats -- --apply)';

/// The workspace a step works on.
class MigrationTarget {
  /// Creates a target.
  const MigrationTarget({required this.root, required this.aiDir});

  /// The workspace's Tom root (the folder holding `_ai/` and `.tom/`).
  final String root;

  /// The workspace's `_ai` folder.
  final String aiDir;
}

/// One step: rewrites every `_ai` and workspace file from format [from] into [from] + 1. A step reads the files with
/// the frozen model of [from] (`tom_aiom_dart_v<from>`) and writes them with the next major's model.
abstract class MigrationStep {
  /// A step from [from].
  const MigrationStep(this.from);

  /// The major the step starts from.
  final int from;

  /// The major the step reaches.
  int get to => from + 1;

  /// What the step changes, one line.
  String get description;

  /// The files the step would change, relative to the target's root; writes nothing.
  List<String> plan(MigrationTarget target);

  /// Rewrites the files; answers those changed, relative to the target's root.
  List<String> apply(MigrationTarget target);
}

/// The migrator's steps, in order. Empty while format 16 is the only major.
const List<MigrationStep> migrationSteps = [];

/// What the migrator can do with a workspace.
enum MigrationState {
  /// The files are in the latest major.
  upToDate,

  /// Steps bring the files to the latest major.
  migrate,

  /// No stamp, an unreadable one, or a major older than [firstGeneratedMajor]: the extension's migrations come first.
  needsExtension,

  /// A major newer than this migrator knows: a newer tommigrator is needed.
  newer,

  /// A major between [firstGeneratedMajor] and the latest without a step from it (a gap in the steps).
  noPath,
}

/// What [planMigration] found.
class MigrationPlan {
  /// Creates a plan.
  const MigrationPlan(this.state, this.read, this.latest, this.steps, this.message);

  /// The outcome.
  final MigrationState state;

  /// The stamp as read.
  final StampRead read;

  /// The latest major.
  final int latest;

  /// The steps to apply, in order (with [MigrationState.migrate]).
  final List<MigrationStep> steps;

  /// What it means for the user.
  final String message;

  /// The major the files are in; null without a readable stamp.
  int? get major => switch (read) {
    StampFound(:final stamp) => stamp.version,
    _ => null,
  };
}

/// The plan for the workspace whose stamp reads as [read]: [steps] (default [migrationSteps]) up to [latest] (default
/// [latestFormatMajor]).
MigrationPlan planMigration(StampRead read, {List<MigrationStep>? steps, int latest = latestFormatMajor}) {
  final all = steps ?? migrationSteps;
  MigrationPlan plan(MigrationState state, String message, [List<MigrationStep> chosen = const []]) =>
      MigrationPlan(state, read, latest, chosen, message);
  final bringTo16 =
      'bring it to $firstGeneratedMajor with the extension\'s migrations first: $extensionMigrationCommand';
  switch (read) {
    case StampMissing(:final file):
      return plan(MigrationState.needsExtension, 'no format stamp ($file): $bringTo16');
    case StampUnreadable(:final file, :final reason):
      return plan(MigrationState.needsExtension, 'the format stamp $file does not read ($reason): $bringTo16');
    case StampFound(:final stamp):
      final v = stamp.version;
      if (v < firstGeneratedMajor) {
        return plan(
          MigrationState.needsExtension,
          'the files are in format $v, older than $firstGeneratedMajor: $bringTo16',
        );
      }
      if (v > latest) {
        return plan(
          MigrationState.newer,
          'the files are in format $v; this tommigrator knows formats up to $latest: install a newer tommigrator',
        );
      }
      if (v == latest) {
        return plan(MigrationState.upToDate, 'the files are in format $v, the latest: nothing to migrate');
      }
      final chosen = <MigrationStep>[];
      for (var at = v; at < latest; at++) {
        final step = all.where((s) => s.from == at).firstOrNull;
        if (step == null) {
          return plan(
            MigrationState.noPath,
            'no migration step from format $at to ${at + 1}: this tommigrator is incomplete',
          );
        }
        chosen.add(step);
      }
      return plan(
        MigrationState.migrate,
        'the files are in format $v: ${chosen.length} step(s) bring them to $latest',
        chosen,
      );
  }
}

/// What [runMigration] did.
class MigrationReport {
  /// The plan it ran.
  MigrationReport(this.plan);

  /// The plan.
  final MigrationPlan plan;

  /// Per step applied (or, on a dry run, planned): `<from>→<to>` and the files it changed (would change).
  final List<({int from, int to, List<String> files})> steps = [];
}

/// Runs [plan] on [target]: each step applied in order, the stamp written with the major it reached and the date of
/// [now] (so a failing step leaves the files stamped with the last major reached). With [dryRun] nothing is written:
/// each step answers the files it would change. A plan that is not [MigrationState.migrate] changes nothing.
MigrationReport runMigration(MigrationPlan plan, MigrationTarget target, {bool dryRun = false, DateTime? now}) {
  final report = MigrationReport(plan);
  if (plan.state != MigrationState.migrate) return report;
  for (final step in plan.steps) {
    final files = dryRun ? step.plan(target) : step.apply(target);
    if (!dryRun) writeFormatStamp(target.aiDir, FormatStamp(step.to, localDate(now ?? DateTime.now())));
    report.steps.add((from: step.from, to: step.to, files: files));
  }
  return report;
}
