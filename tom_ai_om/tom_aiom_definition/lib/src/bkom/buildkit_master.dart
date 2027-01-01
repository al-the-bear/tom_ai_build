// Draft (agkit7) of the BKOM definition: `buildkit_master.yaml`.
// The doc comments carry the hand-kept schema's descriptions word for word (they become the generated schema's
// descriptions); members the hand-kept schema leaves undocumented stay undocumented here. The definition's own
// documentation lints are off in this file.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment
//
// Not expressed by the vocabulary (hand-kept JSON path | keyword | note):
//   #/properties/issuekit/properties/issue_tracking/properties/migrated | type | no type in the hand-kept schema (string keywords only); written as String, so type string is added
// The `<MODE>-defines` keys are `@PatternKeys` (values the `BuildkitDefines` map root, a `$ref` in the hand-kept schema).
//
// The classes shared with buildkit.yaml are in buildkit_file.dart (this draft: ai_runtime_261231_04a_agkit7_BuildkitFile.dart).

import 'package:tom_om_generator_base/annotations.dart';

import 'buildkit_file.dart';

/// The workspace file of the build tools (tom_build_base and the tools on it): its presence marks the workspace root; buildkit reads its navigation defaults, pipelines, macros and defines, nested-tool wiring, environment checks and the workspace defaults of versioner and runner; issuekit reads its `issuekit:` section. Every key here has a reader in tom_build_base, tom_build_kit or tom_issue_kit; keys marked 'not read' are accepted as documentation only.
@StoredIn('{workspace}/buildkit_master.yaml', base: PathBase.tomRoot)
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/yaml/buildkit/buildkit_master.schema.json', version: '1')
class BuildkitMasterFile {
  BuildkitChecks? checks;

  /// Repository-scoped settings: each entry names a repository by its path (relative to this file's folder) and holds its `checks:`, which apply between the workspace's and a project's.
  List<BuildkitMasterScopesItem>? scopes;

  /// What a release of the repository publishes, by name: `buildkit :release --kind <kind> [<name>]` runs the entries of that kind (`--dry-run`: every check, nothing published). Paths are relative to the repository's folder.
  @Field(keyPattern: r'^[a-z][a-z0-9_-]*$')
  Map<String, BuildkitMasterReleaseEntry>? release;

  /// buildkit's own section: defines persisted by `buildkit :define` (defines, <MODE>-defines) and, when the file has no top-level `pipelines`, the pipelines.
  BuildkitMasterBuildkit? buildkit;

  /// Runtime macros persisted by `buildkit :macro` (name -> expansion).
  Map<String, String>? macros;

  /// Pipeline name -> pipeline; `buildkit <name>` runs one.
  Map<String, BuildkitPipeline>? pipelines;

  /// Natures the workspace declares, detected in every project folder below it (tom_build_base declared natures); they replace a tool's of the same name.
  @Field(keyPattern: r'^[a-z][a-z0-9-]*$')
  Map<String, BuildkitMasterNatureDeclaration>? natures;

  /// The SDKs every build host builds with, exactly: buildkit's binaries builds (:skill-build-all-binaries, :skill-build-binaries, :skill-build-core-binaries) refuse to run on a host whose `dart` or `flutter` differs from it, in either direction, so generated files written on one host equal those written on another and nothing is rewritten by a different SDK. Unset, nothing is checked.
  @Field(key: 'build-baseline')
  BuildkitMasterBuildBaseline? buildBaseline;

  /// Checked before every run of the tool (not for help, version, --nested, the setup pipeline, or a run of commands that need no environment such as :projects; not with TOM_BOOTSTRAP_ALLOW_MISSING_SETUP set): an error stops the run and the output says how to fix it; warnings show with -v and in `doctor`. Version tests run in `doctor` only.
  @Field(key: 'required-environment')
  BuildkitMasterRequiredEnvironment? requiredEnvironment;

  /// Tools buildkit runs as its own :commands with the same traversal (nested tool wiring).
  @Field(key: 'nested_tools')
  Map<String, BuildkitMasterNestedToolsEntry>? nestedTools;

  /// Traversal defaults of the build commands; command-line options win, and the lists add to the command line's.
  BuildkitMasterNavigation? navigation;

  /// Workspace defaults of `buildkit :versioner`; a project's own `versioner:` section wins, and only a project with one gets a version file.
  BuildkitMasterVersioner? versioner;

  /// Workspace defaults of `buildkit :runner` when neither the command line nor the project sets a builder filter.
  @Field(key: 'build_runner')
  BuildkitMasterBuildRunner? buildRunner;

  /// issuekit's settings (tom_issue_kit IssuekitConfig).
  BuildkitMasterIssuekit? issuekit;

  /// `buildkit :doccheck`: the documents every package carries (packages opt out in their buildkit.yaml).
  BuildkitMasterDoccheck? doccheck;

  /// The release binaries (beside the `release: true` executables of the projects' buildkit.yaml; the set is the sum, an entry in both is fine): any project's executable, what no project compiles (bundled applications and libraries, binaries another tool builds), the short names and per-platform limits. buildkit :skill-build-binaries --list prints the set and where each entry is declared.
  List<BuildkitMasterBinariesItem>? binaries;

  /// testkit's workspace settings.
  BuildkitMasterTestkit? testkit;
}

class BuildkitMasterScopesItem {
  /// The repository's path, e.g. `tom_ai/core`.
  @Field(required: true, minLength: 1)
  String scope = '';

  BuildkitChecks? checks;

  /// The repository's release entries (`buildkit :release`); paths relative to the repository.
  @Field(keyPattern: r'^[a-z][a-z0-9_-]*$')
  Map<String, BuildkitMasterReleaseEntry>? release;
}

class BuildkitMasterReleaseEntry {
  /// snapshot: a repository's committed tree (or a workspace) as one commit in a public repository; apt: Debian packages into an APT repository (reprepro); vsix: assets of a GitHub release; website: build, test and push the built tree.
  @Field(required: true, values: ['snapshot', 'apt', 'vsix', 'website'])
  String kind = '';

  String? description;

  String? source;

  String? workspace;

  String? url;

  String? clone;

  @Field(defaultValue: 'main')
  String? branch;

  String? allow;

  @Field(itemMinLength: 1)
  List<String>? suites;

  @Field(itemMinLength: 1)
  List<String>? architectures;

  String? origin;

  String? key;

  /// apt: the base name of the exported public key files (`<key-name>.gpg`, `.asc`); default the origin.
  @Field(key: 'key-name')
  String? keyName;

  String? gnupg;

  @Field(itemMinLength: 1)
  List<String>? debs;

  /// Files copied into the package: `from` relative to the project, `to` relative to the package root (`{platform}`, `{arch}` allowed).
  @Field(key: 'extra-files')
  List<BuildkitFileCopy>? extraFiles;

  @Field(pattern: r'^[^/\s]+/[^/\s]+$')
  String? repository;

  String? tag;

  String? title;

  @Field(itemMinLength: 1)
  List<String>? files;

  @Field(key: 'version-tag')
  String? versionTag;

  @Field(key: 'version-file')
  String? versionFile;

  @Field(itemMinLength: 1)
  List<String>? build;

  @Field(itemMinLength: 1)
  List<String>? test;

  String? dir;

  @Field(itemMinLength: 1)
  List<String>? keep;
}

/// buildkit's own section: defines persisted by `buildkit :define` (defines, <MODE>-defines) and, when the file has no top-level `pipelines`, the pipelines.
class BuildkitMasterBuildkit {
  /// Pipeline name -> pipeline; `buildkit <name>` runs one.
  Map<String, BuildkitPipeline>? pipelines;

  /// name -> value; a value may refer to another define as @[name].
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? defines;

  /// The defines of a mode, `<MODE>-defines` (as `defines` holds them), used with `-m <MODE>`.
  @PatternKeys(r'^.+-defines$')
  Map<String, BuildkitDefines?>? modeDefines;
}

class BuildkitMasterNatureDeclaration {
  /// What the nature means, one line.
  String? description;

  /// The nature holds when any entry holds; an entry holds when all its tests hold.
  @Field(key: 'when', required: true, minItems: 1)
  List<BuildkitMasterNatureCondition> whenValue = [];
}

@MinProperties(1)
class BuildkitMasterNatureCondition {
  /// A key or key path (a.b) of the folder's buildkit.yaml.
  String? buildkit;

  /// A file or glob in the folder; wildcards in the last segment only.
  String? file;

  /// A regular expression (multi-line) the file of file: or in: matches.
  String? pattern;

  /// A key path present in the in: file (YAML, JSON, TOML).
  String? key;

  /// The file key: (and pattern:) is read in.
  @Field(key: 'in')
  String? inValue;

  /// A dependency the project declares in a manifest of its languages.
  String? dependency;
}

/// The SDKs every build host builds with, exactly: buildkit's binaries builds (:skill-build-all-binaries, :skill-build-binaries, :skill-build-core-binaries) refuse to run on a host whose `dart` or `flutter` differs from it, in either direction, so generated files written on one host equal those written on another and nothing is rewritten by a different SDK. Unset, nothing is checked.
class BuildkitMasterBuildBaseline {
  /// The Dart SDK version, e.g. 3.14.3 (`dart --version`).
  @Field(pattern: r'^\d+\.\d+\.\d+$')
  String? dart;

  /// The Flutter framework version, e.g. 3.50.3 (`flutter --version --machine`: frameworkVersion).
  @Field(pattern: r'^\d+\.\d+\.\d+$')
  String? flutter;
}

/// Checked before every run of the tool (not for help, version, --nested, the setup pipeline, or a run of commands that need no environment such as :projects; not with TOM_BOOTSTRAP_ALLOW_MISSING_SETUP set): an error stops the run and the output says how to fix it; warnings show with -v and in `doctor`. Version tests run in `doctor` only.
class BuildkitMasterRequiredEnvironment {
  BuildkitMasterRequiredEnvironmentSetup? setup;

  @Field(key: 'env-variables')
  List<BuildkitMasterRequiredEnvironmentEnvVariablesItem>? envVariables;

  List<BuildkitMasterRequiredEnvironmentFoldersItem>? folders;

  List<BuildkitMasterRequiredEnvironmentBinariesItem>? binaries;

  /// Read only when the file has no top-level `pipelines`.
  Map<String, BuildkitPipeline>? pipelines;

  /// Where the binaries checked under `binaries` are looked for first, the folder and its <os>-<arch> folder; $VAR and $[VAR] are expanded.
  String? binaryPath;
}

class BuildkitMasterRequiredEnvironmentSetup {
  /// Printed when a check fails with an error.
  String? instructions;

  /// The pipeline that sets up what is missing: named in the how-to-fix output, and not held back by the checks itself.
  @Field(key: 'setup-pipeline')
  String? setupPipeline;
}

class BuildkitMasterRequiredEnvironmentEnvVariablesItem {
  /// The environment variable that must be set.
  @Field(required: true)
  String name = '';

  /// Message when it is missing (an error; wins over warning).
  String? error;

  /// Message when it is missing (a warning).
  String? warning;
}

class BuildkitMasterRequiredEnvironmentFoldersItem {
  String? name;

  /// $VAR and $[VAR] are expanded.
  @Field(required: true)
  String path = '';

  String? error;

  String? warning;
}

class BuildkitMasterRequiredEnvironmentBinariesItem {
  /// Not read by the tools (documentation only).
  String? name;

  /// Looked up in binaryPath, binaryPath/<os>-<arch>, then on PATH.
  @Field(required: true)
  String binary = '';

  /// Shell command; the first N.N[.N] in its output is the version.
  @Field(key: 'version-test')
  String? versionTest;

  /// Only the caret form ^X.Y[.Z] is enforced.
  @Field(key: 'version-constraint')
  String? versionConstraint;

  /// %{version-constraint} is substituted.
  @Field(key: 'version-error')
  String? versionError;

  /// When the binary is missing; %{version-constraint} is substituted.
  String? error;

  /// When the binary is missing; %{version-constraint} is substituted.
  String? warning;
}

class BuildkitMasterNestedToolsEntry {
  /// Default: the entry's key.
  String? binary;

  @Field(defaultValue: 'standalone', values: ['standalone', 'multi_command'])
  String? mode;

  /// multi_command only: host command name -> the tool's command.
  Map<String, String>? commands;

  /// The natures the tool recognises, detected in every project folder of the workspace (tom_build_base declared natures).
  @Field(keyPattern: r'^[a-z][a-z0-9-]*$')
  Map<String, BuildkitMasterNatureDeclaration>? natures;
}

/// Traversal defaults of the build commands; command-line options win, and the lists add to the command line's.
class BuildkitMasterNavigation {
  @Field(defaultValue: '.')
  String? scan;

  @Field(defaultValue: false)
  bool? recursive;

  List<String>? exclude;

  @Field(key: 'exclude-projects')
  List<String>? excludeProjectsKebab;

  List<String>? excludeProjects;

  @Field(key: 'recursion-exclude')
  List<String>? recursionExcludeKebab;

  List<String>? recursionExclude;
}

class BuildkitMasterVersioner {
  /// Gives <Prefix>VersionInfo; default Tom.
  @Field(key: 'variable-prefix')
  String? variablePrefixKebab;

  String? variablePrefix;

  @Field(defaultValue: 'lib/src/version.versioner.dart')
  String? output;

  /// Overrides the pubspec version.
  String? version;

  @Field(defaultValue: true)
  bool? includeGitCommit;
}

class BuildkitMasterBuildRunner {
  @Field(key: 'include-builders')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? includeBuildersKebab;

  @Field(key: 'include_builders')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? includeBuildersSnake;

  @Field(key: 'exclude-builders')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? excludeBuildersKebab;

  @Field(key: 'exclude_builders')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? excludeBuildersSnake;
}

/// issuekit's settings (tom_issue_kit IssuekitConfig).
class BuildkitMasterIssuekit {
  @Field(key: 'issue_tracking')
  BuildkitMasterIssuekitIssueTracking? issueTracking;

  @Field(key: 'github_auth')
  BuildkitMasterIssuekitGithubAuth? githubAuth;

  /// A local clone of the tests repository, absolute or relative to the workspace root: `issuekit :aggregate` writes the consolidated baseline (baselines/consolidated_<MMDD_HHMM>.csv) and the regression report (reports/regression_report.md) into it, without committing them.
  @Field(key: 'tests_clone', minLength: 1)
  String? testsClone;
}

class BuildkitMasterIssuekitIssueTracking {
  /// owner/repo of the issues.
  @Field(key: 'issues_repo', required: true, pattern: r'^[^/\s]+/[^/\s]+$')
  String issuesRepo = '';

  /// owner/repo of the test entries.
  @Field(key: 'tests_repo', required: true, pattern: r'^[^/\s]+/[^/\s]+$')
  String testsRepo = '';

  @Field(key: 'default_severity', defaultValue: 'normal')
  String? defaultSeverity;

  @Field(key: 'default_reporter')
  String? defaultReporter;

  /// The date `issuekit :migrate-issues` moved the workspace's old GitHub-numbered issues into the quests (YYYY-MM-DD). Written by issuekit; while it is missing, the first command that works on issues runs the migration.
  @Field(pattern: r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$')
  String? migrated;
}

class BuildkitMasterIssuekitGithubAuth {
  String? token;

  @Field(key: 'env_variable', defaultValue: 'GITHUB_TOKEN')
  String? envVariable;

  @Field(key: 'token_file')
  String? tokenFile;
}

/// `buildkit :doccheck`: the documents every package carries (packages opt out in their buildkit.yaml).
class BuildkitMasterDoccheck {
  /// The checks that apply; default all.
  @Field(values: ['readme', 'attribution', 'readme-sections', 'changelog', 'example', 'doc', 'guidelines-index'], unique: true)
  List<String>? checks;

  /// The README headings every package must have, each matched on its opening words (case-insensitive); default Features, Installation, Quick start, Documentation.
  @Field(key: 'readme-sections', itemMinLength: 1)
  List<String>? readmeSections;
}

class BuildkitMasterBinariesItem {
  /// The file or folder name in tom_binaries/tom/<platform>/ (an executable without .exe), or under `path`.
  @Field(required: true, minLength: 1)
  String name = '';

  /// The project whose :compiler writes it: its folder name or its path from the workspace root.
  String? project;

  /// What builds it when no project's :compiler does (another tool, a script); :skill-build-binaries names it and leaves the files alone.
  @Field(key: 'built-by')
  String? builtBy;

  /// true: put there by hand and never built (an application, a third-party library); kept as it is.
  bool? bundled;

  /// The folder in tom_binaries that holds it, when not tom/<platform> (e.g. pdfium); %{platform} is the platform.
  String? path;

  /// More files of it in the same folder (a library the executable loads).
  List<String>? files;

  /// Short names: on macOS and Linux a symlink to it; on Windows a Git Bash script and a .cmd that call it (and a hard link, with windows-hard-link).
  @OneOf([Shape.string(minLength: 1), BuildkitMasterBinariesItemShortItem])
  List<Object>? short;

  /// On Windows also `<short>.exe`, a hard link to the executable.
  @Field(key: 'windows-hard-link')
  bool? windowsHardLink;

  /// The platforms it exists on (darwin-arm64, linux-x64, win32-x64, ...); default every one.
  List<String>? platforms;

  String? notes;
}

class BuildkitMasterBinariesItemShortItem {
  @Field(required: true, minLength: 1)
  String name = '';

  /// What it points to, relative to the folder (default: the entry itself).
  String? target;
}

/// testkit's workspace settings.
class BuildkitMasterTestkit {
  /// Test-runner templates every project of the workspace sees: detected by their applies:, or picked with testkit: runner: in a project's buildkit.yaml.
  Map<String, BuildkitRunnerTemplate>? runners;
}
