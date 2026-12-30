// The check results: `buildkit :check --json` prints the run's record, the one
// result format of the build tools (tom_build_base
// lib/src/v2/results/result_format.dart, `RunRecord.toJson`,
// `resultFormatVersion`); the same record is stored as
// `testlog/results/<run id>.json` (result_store.dart, git-ignored) by every
// command on the framework, so the concept is not check-specific. There is no
// hand-kept schema; the shape is derived from the code and checked against a
// real `buildkit :check --rule links.dead --json` run and the stored records
// of other commands. The doc comments are the code's dartdoc, shortened.
//
// An output document: the concept carries @SchemaIdentity and no @StoredIn (it is no file); tom_aiom_generator
// writes its schema.
// ignore_for_file: public_member_api_docs

import 'package:tom_om_generator_base/annotations.dart';

/// One run of a tool as the build tools record it (the one result format): what ran where and when, its items (a rule on a scope, a test, a suite, a build or regenerate step, a process) with their status and duration, and their findings. `buildkit :check --json` prints it; every command stores it in `testlog/results/`.
@SchemaIdentity('https://tom.ai/schemas/json/buildkit/run_record.schema.json', version: '1')
class BuildRunRecord {
  /// The format's version, raised only when a change is not backwards compatible.
  @Field(key: 'formatVersion', required: true, constValue: 1)
  int formatVersion = 1;

  /// What ran where and when.
  @Field(required: true)
  BuildRun run = BuildRun();

  /// The run's units of work.
  @Field(required: true)
  List<ResultItem> items = [];
}

/// What ran where and when, its timed parts.
class BuildRun {
  /// `<yyyymmdd-HHMMSS>-<host>-<4 random hex digits>`: unique, sorts by start.
  @Field(required: true, pattern: r'^\d{8}-\d{6}-[A-Za-z0-9_-]+-[0-9a-f]{4}$')
  String id = '';

  /// The tool (`buildkit`, a script's name).
  @Field(required: true, minLength: 1)
  String tool = '';

  /// What ran: the commands (`:compiler :versioner`), a pipeline's name, a script's step.
  @Field(required: true)
  String command = '';

  /// The arguments as given; left out when there are none.
  List<String>? arguments;

  @Field(key: 'toolVersion')
  String? toolVersion;

  @Field(key: 'dartSdk')
  String? dartSdk;

  /// The fleet host id, else the host name.
  String? host;

  String? os;

  /// The start, in UTC.
  @Field(required: true, type: 'date-time')
  String start = '';

  /// The end, in UTC.
  @Field(required: true, type: 'date-time')
  String end = '';

  /// The run's duration in milliseconds.
  @Field(key: 'durationMs', required: true, minimum: 0)
  int durationMs = 0;

  /// The folder the run worked from (absolute).
  String? root;

  /// The selection, as written (`-p tom_core*`, `--changed`).
  String? selection;

  /// The repositories' commits and whether their trees were dirty; left out when none were recorded.
  List<RunRepositoryState>? repositories;

  /// The verdict cache's hits and misses; left out when the run used no cache.
  RunCacheCounts? cache;

  @Field(key: 'exitCode', required: true)
  int exitCode = 0;

  /// The run's timed parts: startup, each command, each pipeline step; left out when none.
  List<RunTimedPart>? parts;

  /// The 1-minute load average at the start and the end, where it is cheap to read.
  RunLoad? load;
}

/// A repository's state when the run started.
class RunRepositoryState {
  @Field(required: true)
  String path = '';

  String? commit;

  bool? dirty;
}

/// The verdict cache's hits and misses.
class RunCacheCounts {
  @Field(required: true, minimum: 0)
  int hits = 0;

  @Field(required: true, minimum: 0)
  int misses = 0;
}

/// A timed part of a run: a startup phase, a command, a pipeline step.
class RunTimedPart {
  /// `startup`, `:compiler`, `pipeline build: buildkit :versioner`, ...
  @Field(required: true)
  String name = '';

  @Field(key: 'durationMs', required: true, minimum: 0)
  int durationMs = 0;

  /// False for a part that failed (a pipeline step); left out when it did not.
  @Field(constValue: false)
  bool? ok;
}

/// The 1-minute load average at the start and the end.
class RunLoad {
  @Field(minimum: 0)
  double? start;

  @Field(minimum: 0)
  double? end;
}

/// One unit of work of a run.
class ResultItem {
  /// What the item is.
  @Field(required: true, values: ['rule', 'test', 'suite', 'build-step', 'regenerate-step', 'process'])
  String kind = 'rule';

  /// The rule id, test id, step or command name.
  @Field(required: true)
  String id = '';

  /// The extent the item covers.
  @Field(required: true)
  ResultScope scope = ResultScope();

  /// How the item ended.
  @Field(required: true, values: ['pass', 'fail', 'skip', 'error', 'timed-out'])
  String status = 'pass';

  /// What the status means more closely, where it needs saying.
  @Field(key: 'subStatus', values: ['expected-failure', 'cannot-run'])
  String? subStatus;

  /// Why: the cannot-run reason, a failure's message.
  String? reason;

  @Field(key: 'durationMs', minimum: 0)
  int? durationMs;

  /// Whether the verdict came from the cache; left out when it did not.
  @Field(key: 'fromCache', constValue: true)
  bool? fromCache;

  /// The hash of the inputs it judged (the runner's cache key).
  @Field(key: 'inputsHash')
  String? inputsHash;

  /// How many findings it had (the findings themselves may be left out, e.g. a gate that only counts).
  @Field(key: 'findingCount', required: true, minimum: 0)
  int findingCount = 0;

  /// What it found wrong; left out when nothing.
  List<ResultFinding>? findings;

  /// What a test item records beyond its status.
  ResultTestDetails? test;

  /// The path of its full log.
  @Field(key: 'logPath')
  String? logPath;
}

/// The extent of an item: its kind and its path (relative to the run's root, with `/`; `''` for the workspace).
class ResultScope {
  @Field(required: true, values: ['workspace', 'repository', 'project', 'file'])
  String kind = 'workspace';

  @Field(required: true)
  String path = '';
}

/// One thing an item found wrong.
class ResultFinding {
  /// The rule that found it (absent for a finding that is no rule's, a run report's message).
  @Field(key: 'ruleId')
  String? ruleId;

  /// How much it matters.
  @Field(required: true, values: ['error', 'warning', 'note'])
  String severity = 'error';

  /// The message's code, stable across runs (`links.dead.missing-target`).
  @Field(required: true)
  String code = '';

  @Field(required: true)
  String message = '';

  /// Where it is: a file and, where known, a range in it.
  FindingLocation? location;

  /// What shows it: the offending text, the expected and the actual value.
  String? evidence;

  /// The exception that covered it: an excepted finding is reported, not failed.
  CoveringException? exception;

  /// The command that repeats (or fixes) it.
  String? repeat;
}

/// Where a finding is: a file and, where known, a range in it.
class FindingLocation {
  /// Relative to the run's root, with `/`.
  @Field(required: true)
  String file = '';

  @Field(minimum: 0)
  int? line;

  @Field(minimum: 0)
  int? column;

  @Field(key: 'endLine', minimum: 0)
  int? endLine;

  @Field(key: 'endColumn', minimum: 0)
  int? endColumn;
}

/// The exception (a `checks: exceptions:` entry) that covered a finding.
class CoveringException {
  /// The exception's id, where it has one.
  String? id;

  @Field(required: true)
  String reason = '';
}

/// What a test item records beyond its status.
class ResultTestDetails {
  /// The test file, relative to the project.
  @Field(required: true)
  String file = '';

  @Field(required: true)
  String name = '';

  /// Left out when the test is in no group.
  List<String>? groups;

  /// The result as testkit records it (`OK`, `X`).
  String? result;

  /// The expectation as testkit records it.
  String? expectation;

  /// The failure's first lines; left out when none.
  @Field(key: 'failureLines')
  List<String>? failureLines;
}
