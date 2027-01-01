// Draft (agkit7) of the BKOM definition: `buildkit.yaml` (and the classes `buildkit_master.yaml` shares with it).
// The doc comments carry the hand-kept schema's descriptions word for word (they become the generated schema's
// descriptions); members the hand-kept schema leaves undocumented stay undocumented here. The definition's own
// documentation lints are off in this file.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment
//
// Not expressed by the vocabulary (hand-kept JSON path | keyword | note):
//   #/definitions/actionStep/oneOf/2 | enum | boolean enum [false] written as Shape.constant (const, not enum)
//   #/properties/cleanup/oneOf/1/items | oneOf | alternatives inside a list alternative: one list alternative per element alternative, under @AnyOf (a list mixing them is refused)
//   #/properties/doccheck/properties/exclude | propertyNames.enum | written as keyPattern ^(readme|attribution|readme-sections|changelog|example|doc|guidelines-index)$
//   #/properties/testkit | not | {"anyOf": [{"allOf": [{"not": {"required": ["runner"]}}, {"not": {"required": ["command"]}}, {"not": {"required": ["each"]}}, {"anyOf": [{"required": ["report"]
//   #/properties/testkit/properties/testers/items | not | {"anyOf": [{"allOf": [{"not": {"required": ["each"]}}, {"anyOf": [{"required": ["build"]}, {"required": ["env"]}]}]}, {"allOf": [{"required": ["each"]}, {"anyOf
//   #/definitions/analyzerConfig/properties/followReExports/oneOf/1 | oneOf | nested alternatives flattened into the outer list (same values accepted)
//   #/definitions/analyzerConfig/properties/follow_re_exports/oneOf/1 | oneOf | nested alternatives flattened into the outer list (same values accepted)
// The `<MODE>-defines` keys are `@PatternKeys` (values the `BuildkitDefines` map root, a `$ref` in the hand-kept schema);
// the testkit section's and a tester's refused key combinations (`not`) wait for 04b_agkit8.
//
// Shared with buildkit_master.yaml (identical definitions in both hand-kept schemas, kept here once):
//   BuildkitCheckException, BuildkitChecks, BuildkitFileCopy, BuildkitPipelineStep, BuildkitPipeline, BuildkitRunnerApplies, BuildkitRunnerFilter, BuildkitRunnerNature, BuildkitRunnerTemplate, BuildkitScriptRule, BuildkitCheckSeverity, BuildkitToolRule

import 'package:tom_om_generator_base/annotations.dart';

/// A project's build file: its identity at the top level and one section per tool or buildkit command that has settings for it. Every key here has a reader in tom_build_base, tom_build_kit, tom_test_kit, tom_package_scanner, the generators (d4rtgen, astgen, reflection generator, reflector / analyzer) or the dart editor bundler. A bare section (`versioner:`) switches a tool on with its defaults. Pipelines are not read from a project file: they belong in buildkit_master.yaml.
@StoredIn('{project}/buildkit.yaml', base: PathBase.tomRoot)
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/yaml/buildkit/buildkit.schema.json', version: '1')
class BuildkitFile {
  BuildkitChecks? checks;

  /// The project's short id: 2 to 8 upper-case letters and digits, starting with a letter, unique in the workspace folder (the rules project.id and project.id-unique of buildkit :check); listings, `--project <id>`, test ids.
  @Field(key: 'project_id', pattern: r'^[A-Z][A-Z0-9]{1,7}$')
  String? projectId;

  /// The project's listed name where the one its project file states is not unique or says nothing; also matched by `--project`.
  String? name;

  /// Custom natures beyond the detected ones (tom-framework, tom-flutter, tom-server, tom-forge, ...): listed after them, selected by --nature=<name>, checked by the rule project.id (no nature buildkit detects itself).
  @OneOf([Shape.listOf(Shape.string(pattern: r'^[a-z][a-z0-9-]*$')), Shape.string(pattern: r'^[a-z][a-z0-9-]*$')])
  Object? natures;

  String? description;

  /// SPDX id (tom_package_scanner).
  String? license;

  /// false keeps every tool's walk out of the project's subfolders, also with -r (FolderScanner).
  @Field(defaultValue: true)
  bool? recursive;

  /// `buildkit :build` for this project, replacing its language's default.
  @OneOf([Shape.string(), Shape.listOf(Shape.string()), Shape.constant(false)])
  Object? build;

  /// `testkit :test` for this project: the test command testkit runs for a non-Dart project without a `testkit:` section.
  @OneOf([Shape.string(), Shape.listOf(Shape.string()), Shape.constant(false)])
  Object? test;

  /// `buildkit :clean` for this project.
  @OneOf([Shape.string(), Shape.listOf(Shape.string()), Shape.constant(false)])
  Object? clean;

  /// name -> value for `-m <MODE>` runs and placeholders; a value may refer to another define as @[name].
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? defines;

  /// The project's own Dart programs: `buildkit :tool <name> [args]` runs one, compiled AOT on first use into buildkit's cache (`.dart_tool/buildkit/tools/` of the workspace folder) and compiled again when its sources or its lock change; testkit's custom testers (`testkit: testers:`) name one with `tool:`. No entry in buildkit_master.yaml and no PATH entry.
  @Field(keyPattern: r'^[a-z][a-z0-9_-]*$')
  Map<String, BuildkitToolsEntry>? tools;

  /// The project's own pipelines, with the steps and options of the workspace's: `buildkit :pipeline <name>` or `buildkit <name>` in the project runs one in the project folder; inside the project its pipeline wins over the workspace's of the same name. A step may be a D4rt script (`d4rt <script>`) or a chained tool (`buildkit :<tool>`).
  Map<String, BuildkitPipeline>? pipelines;

  /// Named builds of the project: `buildkit :build --profile <name>` runs the steps in order in the project folder (a web compile probe, a packaging script, a platform build) with the environment, then checks that each output exists.
  @Field(key: 'build-profiles', keyPattern: r'^[a-z][a-z0-9_-]*$')
  Map<String, BuildkitBuildProfilesEntry>? buildProfiles;

  /// The project's application: `buildkit :build --profile application` builds it for the host's platform, `--profile <platform>` for that platform (a Dart entry with `dart compile`, a Flutter app with `flutter build <platform>`), into `<output>/<platform>/` with the bundled files beside it.
  BuildkitApplication? application;

  /// Named runs of the project's program: `buildkit :run --profile <name>` runs it (a Flutter app with `flutter run`, a Dart program with `dart run`, or the command) with the device, configuration, arguments and environment; `--device` and `--config` override the profile's.
  @Field(keyPattern: r'^[a-z][a-z0-9_-]*$')
  Map<String, BuildkitRunEntry>? run;

  /// The project's benchmarks: programs whose output carries `[PERF] op=<name> ms=<n> [key=value ...]` lines. `buildkit :bench` runs them and shows the measurements, `--collect` keeps each run as `testlog/bench/<name>_<YYYYMMDD-HHMM>[-<label>].csv`, `--compare` compares two runs op by op.
  @Field(keyPattern: r'^[a-z][a-z0-9_-]*$')
  Map<String, BuildkitBenchEntry>? bench;

  /// How the project is packaged: `buildkit :package` builds each kind declared (`--only` one), `--platform` narrows it to one target, `--install` installs a VSIX, `--reinstall-for-testing` writes the reinstall marker first, `--sign` signs (MSIX, macOS: with notarisation).
  BuildkitPackage? package;

  /// The native binaries `buildkit :bundle-native` places in the project's macOS application bundle (an Xcode Run Script phase calls it with the build settings CONFIGURATION, TARGET_BUILD_DIR and WRAPPER_NAME): each copied from the binaries layer (TOM_BINARIES_ROOT, else the parent of TOM_BINARY_PATH, else `root`, else the workspace's repository of kind binaries) into the bundle; one with `sign` is copied to a new file, signed ad hoc and renamed into place. Release and Profile builds bundle; Debug only with `debug: true`; TOM_BUNDLE_NATIVE_BINARIES=YES or NO overrides.
  @Field(key: 'bundle-native')
  BuildkitBundleNative? bundleNative;

  /// A shared corpus replayed by one runner per language: `testkit :test` records `conformance > <language>` per runner; `testkit :parity` flips one expectation of a corpus file and requires every runner the parity table names to fail.
  BuildkitConformance? conformance;

  /// A golden writer per language: `testkit :test` runs each and records `golden > <language>` — the log byte-identical to the `reference` writer's, else to its committed version.
  BuildkitGolden? golden;

  /// Programs whose output must equal an expected output: `testkit :test` runs each and records `example > <name>`.
  BuildkitExamples? examples;

  /// The project's generated artefacts other than its D4rt bridges and reflection files: `buildkit :regenerate` runs each entry's generator when the hashes of its inputs, its outputs or the generator changed since its last run (`.dart_tool/buildkit/regenerate.json`), and `--check` says whether the outputs are current, writing none of them.
  @Field(keyPattern: r'^[a-z][a-z0-9_-]*$')
  Map<String, BuildkitRegenerateEntry>? regenerate;

  /// Named test runs with what they need around them: `testkit :test --profile <name>` starts the services, runs the tests with the profile's environment, tags, time zones and PATH, records every test, and removes the services. A host without Docker, a missing token or a false `when:` skips the profile with the reason, counted apart from pass and fail.
  @Field(key: 'test-profiles', keyPattern: r'^[a-z][a-z0-9_-]*$')
  Map<String, BuildkitTestProfilesEntry>? testProfiles;

  /// Merged under each tool section loaded through TomBuildConfig.
  BuildkitNavigation? navigation;

  /// buildkit's own section of the project: its defines.
  BuildkitDefinesOnly? buildkit;

  /// Release marker read by tom_package_scanner (a release.md file has the same effect).
  BuildkitRelease? release;

  /// `buildkit :versioner` writes a version file only for a project with this section; buildkit_master.yaml supplies defaults.
  BuildkitVersioner? versioner;

  /// `buildkit :compiler`; merged over the compiler section of the workspace root's buildkit.yaml.
  BuildkitCompiler? compiler;

  /// `buildkit :cleanup`: a list of entries, or a map; merged over the workspace's.
  @AnyOf([Shape.listOf(Shape.string()), Shape.listOf(BuildkitCleanupGlobs), BuildkitCleanupSection])
  Object? cleanup;

  /// `buildkit :runner` builder filters (command line, then project, then buildkit_master.yaml).
  @Field(key: 'build_runner')
  BuildkitBuildRunner? buildRunner;

  /// `buildkit :unreferenced`: public API nobody in the consumer repositories uses.
  BuildkitUnreferenced? unreferenced;

  /// `buildkit :boundaries`: the project's contexts and what each may depend on.
  BuildkitBoundaries? boundaries;

  /// `buildkit :tom-resources` (and `:build`, which runs it first): the application's resource files assembled from the packages it mounts, each under its scope: the text files, one per language, from `lib/resources/<package>_<language>.json` (workspace guideline `_agent_guidelines/i18n.md`, section 8), and the authorization file from `lib/resources/<package>_auth.json` and the application's policy (`_agent_guidelines/ui_authorization.md`, section 6).
  @Field(key: 'tom-resources')
  BuildkitTomResources? tomResources;

  /// `buildkit :tom-resource-export` and `:tom-resource-import`: the languages a package's texts are translated into through XLIFF 2.0 files for translation tools (the buildkit user guide, Tom-resource-export and Tom-resource-import Commands).
  @Field(key: 'tom-resource-translation')
  BuildkitTomResourceTranslation? tomResourceTranslation;

  /// `buildkit :doccheck`: this package's exceptions to the documents the guidelines ask for; every opt-out carries its reason.
  BuildkitDoccheck? doccheck;

  /// `buildkit :publish`: what this package's release accepts.
  BuildkitPublish? publish;

  /// testkit's runner for the project: wins over the `test:` step and the language default, Dart included. `runner:` picks a template (built-in, the workspace's or this file's `runners:`) and the other keys change it; without `runner:`, `command:` is the runner. A section holding only defines, or only `runners:`, names no runner.
  BuildkitTestkit? testkit;

  BuildkitD4rtgen? d4rtgen;

  BuildkitAstgen? astgen;

  /// The reflection generator (tool `reflectiongenerator`).
  @Field(key: 'tom_reflection_generator')
  BuildkitTomReflectionGenerator? tomReflectionGenerator;

  /// The reflector (tool `reflector`).
  @Field(key: 'tom_reflector')
  BuildkitAnalyzerConfig? tomReflector;

  /// The analyzer (tools `tom_analyzer`, `reflection_analyzer`).
  @Field(key: 'tom_analyzer')
  BuildkitAnalyzerConfig? tomAnalyzer;

  /// tom_dart_editor_bundler: analyzer summaries for the Dart editor. Unknown keys are refused by the bundler; the section's defines are not handed to it.
  @Field(key: 'dart-editor-bundler')
  BuildkitDartEditorBundler? dartEditorBundler;

  /// The defines of a mode, `<MODE>-defines` (as `defines` holds them), used with `-m <MODE>`.
  @PatternKeys(r'^.+-defines$')
  Map<String, BuildkitDefines?>? modeDefines;
}

/// The checks of `buildkit :check` for this file's level (the workspace, a repository scope, the project): parameters, severities, rules switched off and exceptions, each off entry and exception with its reason. Paths in `buildkit.yaml` are relative to the project, in `buildkit_master.yaml` to the workspace (in a scope, to the repository).
class BuildkitChecks {
  /// Parameters per rule: `<rule id>: {<parameter>: <value>}`, within what the rule allows at this level.
  @Field(keyPattern: r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*)+$')
  @UnionOf([JsonType.object])
  Map<String, Object>? settings;

  /// A rule's severity: `<rule id>: error|warning|note`.
  @Field(keyPattern: r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*)+$')
  Map<String, BuildkitCheckSeverity>? severity;

  /// Rules switched off at this level: `<rule id>: <reason>`. An entry without a reason is refused.
  @Field(keyPattern: r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*)+$')
  @OneOf([Shape.string(minLength: 1)])
  Map<String, Object>? off;

  /// Findings exempted, each with its reason: an exception that matches nothing, or is past its `until` date or its todo, is a finding itself.
  List<BuildkitCheckException>? exceptions;

  /// Conditions per rule: `<rule id>: <D4rt expression>`, an eval callback with `project`, `env`, `tool(name)` and `exists(path)` in scope, e.g. `project.hasNature('flutter') && tool('docker')`. Where it is false the rule is skipped; the deepest level's wins.
  @Field(key: 'when', keyPattern: r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*)+$')
  @OneOf([Shape.string(minLength: 1)])
  Map<String, Object>? whenValue;

  /// Rules of this level written as D4rt scripts: `<rule id>: {script, title, ...}`. The script (relative to this file's folder, in a scope to the repository) defines `void check(CheckContext c)` and imports only `package:tom_aibuild_base/scripting.dart`, DCli, path and `dart:` libraries. In `buildkit.yaml` it is a rule of the project, in a scope of its repository, at the top of `buildkit_master.yaml` of the workspace.
  @Field(keyPattern: r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*)+$')
  Map<String, BuildkitScriptRule>? scripts;

  /// Rules of this level that run a program of a project's `tools:` section: `<rule id>: {tool, args, title, ...}`. The rule passes when the program exits 0; any other exit is a finding with its last lines. In `buildkit.yaml` the tool is the project's own and the rule a project rule; in a scope (a repository rule) or at the top of `buildkit_master.yaml` (a workspace rule) `project` names the project declaring it.
  @Field(keyPattern: r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*)+$')
  Map<String, BuildkitToolRule>? tools;
}

class BuildkitCheckException {
  /// The rule whose findings are exempted.
  @Field(required: true, pattern: r'^[a-z][a-z0-9-]*(\.[a-z0-9][a-z0-9-]*)+$')
  String rule = '';

  /// A glob of the paths whose findings are exempted.
  @Field(minLength: 1)
  String? path;

  /// The finding's subject (a name, an id) exempted.
  @Field(minLength: 1)
  String? match;

  /// The exact number of findings exempted in the path.
  @Field(minimum: 0)
  int? count;

  /// Why the findings are exempted.
  @Field(required: true, minLength: 1)
  String reason = '';

  /// The date the exception ends (`YYYY-MM-DD`).
  @Field(pattern: r'^\d{4}-\d{2}-\d{2}$')
  String? until;

  /// The todo that ends the exception when it is completed (`<quest>/<id>`).
  @Field(pattern: r'^[A-Za-z0-9_-]+/[^/\s]+$')
  String? todo;
}

class BuildkitScriptRule {
  /// The script, e.g. `tool/checks/tooling_table.dart`.
  @Field(required: true, pattern: r'\.dart$')
  String script = '';

  /// What it checks.
  @Field(required: true)
  String title = '';

  /// Why: the guideline or document it holds to.
  String? rationale;

  /// Raised when what it checks changes (the cache key).
  @Field(defaultValue: 1, minimum: 1)
  int? version;

  /// The files it reads, globs relative to its scope; the cache key covers them and the script.
  @Field(itemMinLength: 1)
  List<String>? inputs;

  /// False when it reads the network or the clock: never cached.
  @Field(defaultValue: true)
  bool? deterministic;

  @Field(values: ['error', 'warning', 'note'])
  String? severity;

  /// An eval callback: the rule runs only where it is true (see `when`).
  @Field(minLength: 1)
  String? applies;

  /// The rule's parameters with their defaults.
  @UnionOf([JsonType.object])
  Object? parameters;
}

class BuildkitToolRule {
  /// The program: a name of the project's `tools:` section.
  @Field(required: true, pattern: r'^[a-z][a-z0-9_-]*$')
  String tool = '';

  /// The project declaring the tool: its id or its path relative to the scope. Not in `buildkit.yaml` (there: the project itself).
  @Field(minLength: 1)
  String? project;

  /// The arguments that make the program check, e.g. `--check`.
  List<String>? args;

  /// What it checks.
  @Field(required: true)
  String title = '';

  /// Why: the guideline or document it holds to.
  String? rationale;

  /// Raised when what it checks changes (the cache key).
  @Field(defaultValue: 1, minimum: 1)
  int? version;

  /// The files it reads, globs relative to its scope; the cache key covers them and the program's sources.
  @Field(itemMinLength: 1)
  List<String>? inputs;

  /// False when it reads the network, the clock or the pub cache: never cached.
  @Field(defaultValue: true)
  bool? deterministic;

  @Field(values: ['error', 'warning', 'note'])
  String? severity;

  /// An eval callback: the rule runs only where it is true (see `when`).
  @Field(minLength: 1)
  String? applies;
}

class BuildkitToolsEntry {
  /// The entry point, relative to the project (`tool/gen_tables.dart`).
  @Field(required: true, pattern: r'\.dart$')
  String entry = '';

  String? description;

  /// The files it reads: globs relative to the project.
  @Field(itemMinLength: 1)
  List<String>? inputs;

  /// The files it writes: globs relative to the project.
  @Field(itemMinLength: 1)
  List<String>? outputs;

  /// The arguments that make it check, writing nothing, whether its outputs are current (exit 0 when they are): `buildkit :tool <name> --fresh`.
  List<String>? freshness;
}

class BuildkitPipeline {
  /// false: only runnable through another pipeline's runBefore / runAfter.
  @Field(defaultValue: true)
  bool? executable;

  /// Not read by the tools (documentation only).
  String? description;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? runBefore;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? runAfter;

  /// Lowest-priority option values for the pipeline's commands.
  @Field(key: 'global-options')
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? globalOptions;

  /// The arguments %{args} names when no words follow -- on the command line: a list, or one string of words.
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? defaultArgs;

  List<BuildkitPipelineStep>? precore;

  List<BuildkitPipelineStep>? core;

  List<BuildkitPipelineStep>? postcore;
}

class BuildkitPipelineStep {
  @Field(required: true, pattern: r'^\s*(buildkit|shell|shell-scan|stdin|print|d4rt)(\s|$)')
  List<String> commands = [];
}

class BuildkitBuildProfilesEntry {
  String? description;

  /// Shell commands, run in order in the project folder; the first failure stops the profile.
  @Field(required: true, minItems: 1, itemMinLength: 1)
  List<String> steps = [];

  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? env;

  /// What it produces: globs relative to the project, each of which must match a file after the steps.
  @Field(itemMinLength: 1)
  List<String>? outputs;
}

/// The project's application: `buildkit :build --profile application` builds it for the host's platform, `--profile <platform>` for that platform (a Dart entry with `dart compile`, a Flutter app with `flutter build <platform>`), into `<output>/<platform>/` with the bundled files beside it.
class BuildkitApplication {
  /// The application's name, and its executable's.
  @Field(required: true, minLength: 1)
  String name = '';

  /// The Dart entry point (`bin/main.dart`); none for a Flutter app.
  @Field(pattern: r'\.dart$')
  String? entry;

  /// The platforms it is built for; default the host's.
  @Field(values: ['macos', 'linux', 'windows', 'web', 'android', 'ios'])
  List<String>? platforms;

  /// Files copied beside the executable: globs relative to the project.
  @Field(itemMinLength: 1)
  List<String>? bundle;

  /// The output folder, relative to the project.
  @Field(defaultValue: 'build/application')
  String? output;
}

class BuildkitRunEntry {
  String? description;

  /// The entry point (`bin/server.dart`, `lib/main.dart`); default the package's.
  String? target;

  /// The program and its arguments instead of `target` (no shell).
  @Field(minItems: 1)
  List<String>? command;

  /// The Flutter device (`-d`).
  String? device;

  @Field(values: ['debug', 'profile', 'release'])
  String? configuration;

  List<String>? args;

  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? env;

  /// Shell commands run first, in order, in the folder the program runs in; the run stops at the first that fails.
  @Field(itemMinLength: 1)
  List<String>? before;

  /// The folder the program runs in, relative to the project (an app nested in it); default the project folder.
  @Field(minLength: 1)
  String? dir;
}

class BuildkitBenchEntry {
  String? description;

  /// The program and its arguments (no shell), run in the project folder.
  @Field(required: true, minItems: 1)
  List<String> command = [];

  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? env;
}

/// How the project is packaged: `buildkit :package` builds each kind declared (`--only` one), `--platform` narrows it to one target, `--install` installs a VSIX, `--reinstall-for-testing` writes the reinstall marker first, `--sign` signs (MSIX, macOS: with notarisation).
class BuildkitPackage {
  /// A VS Code extension, one VSIX per target platform (`vsce package --target`).
  BuildkitPackageVsix? vsix;

  /// A Debian package per architecture, built with `dpkg-deb` (in `container` when it is not on the PATH).
  BuildkitPackageDeb? deb;

  /// A Windows MSIX package (`makeappx pack`), signed with `signtool` and `--sign`.
  BuildkitPackageMsix? msix;

  /// A macOS app zipped for download; with `--sign` signed (hardened runtime), notarised and stapled first.
  BuildkitPackageMacos? macos;
}

/// A VS Code extension, one VSIX per target platform (`vsce package --target`).
class BuildkitPackageVsix {
  @Field(itemMinLength: 1)
  List<String>? platforms;

  /// Shell commands run first in the project folder (`npm run compile`).
  @Field(itemMinLength: 1)
  List<String>? prepare;

  /// Files copied into the package: `from` relative to the project, `to` relative to the package root (`{platform}`, `{arch}` allowed).
  List<BuildkitFileCopy>? binaries;

  /// The VSIX, relative to the project (`{name}`, `{version}`, `{platform}`).
  @Field(defaultValue: 'build/vsix/{name}-{platform}.vsix')
  String? output;

  /// The file `--reinstall-for-testing` writes the time into (`~/.vscode-tom-test-reinstall`).
  @Field(key: 'reinstall-marker')
  String? reinstallMarker;
}

class BuildkitFileCopy {
  @Field(required: true, minLength: 1)
  String from = '';

  @Field(required: true, minLength: 1)
  String to = '';
}

/// A Debian package per architecture, built with `dpkg-deb` (in `container` when it is not on the PATH).
class BuildkitPackageDeb {
  @Field(required: true, minLength: 1)
  String name = '';

  String? version;

  @Field(required: true, minLength: 1)
  String maintainer = '';

  @Field(required: true, minLength: 1)
  String description = '';

  @Field(itemMinLength: 1)
  List<String>? architectures;

  @Field(itemMinLength: 1)
  List<String>? depends;

  String? section;

  String? priority;

  /// Files copied into the package: `from` relative to the project, `to` relative to the package root (`{platform}`, `{arch}` allowed).
  List<BuildkitFileCopy>? files;

  @Field(defaultValue: 'build/deb')
  String? output;

  /// A Docker image dpkg-deb runs in (`ubuntu:24.04`).
  String? container;
}

/// A Windows MSIX package (`makeappx pack`), signed with `signtool` and `--sign`.
class BuildkitPackageMsix {
  @Field(required: true, minLength: 1)
  String identity = '';

  @Field(required: true, minLength: 1)
  String publisher = '';

  @Field(key: 'display-name', required: true, minLength: 1)
  String displayName = '';

  @Field(required: true, minLength: 1)
  String executable = '';

  String? version;

  String? architecture;

  /// Files copied into the package: `from` relative to the project, `to` relative to the package root (`{platform}`, `{arch}` allowed).
  List<BuildkitFileCopy>? files;

  @Field(defaultValue: 'build/msix')
  String? output;

  /// The `.pfx` signing certificate; its password from `TOM_MSIX_CERT_PASSWORD`.
  String? certificate;
}

/// A macOS app zipped for download; with `--sign` signed (hardened runtime), notarised and stapled first.
class BuildkitPackageMacos {
  @Field(required: true, minLength: 1)
  String app = '';

  String? identity;

  String? entitlements;

  /// The `xcrun notarytool` keychain profile.
  @Field(key: 'notarize-profile')
  String? notarizeProfile;

  String? output;
}

/// The native binaries `buildkit :bundle-native` places in the project's macOS application bundle (an Xcode Run Script phase calls it with the build settings CONFIGURATION, TARGET_BUILD_DIR and WRAPPER_NAME): each copied from the binaries layer (TOM_BINARIES_ROOT, else the parent of TOM_BINARY_PATH, else `root`, else the workspace's repository of kind binaries) into the bundle; one with `sign` is copied to a new file, signed ad hoc and renamed into place. Release and Profile builds bundle; Debug only with `debug: true`; TOM_BUNDLE_NATIVE_BINARIES=YES or NO overrides.
class BuildkitBundleNative {
  /// The binaries layer, relative to the project, when the environment names none; default the workspace's repository of kind binaries.
  @Field(minLength: 1)
  String? root;

  /// Debug builds bundle too.
  @Field(defaultValue: false)
  bool? debug;

  /// The files, in the order they are placed.
  @Field(required: true, minItems: 1)
  List<BuildkitBundleNativeFilesItem> files = [];
}

class BuildkitBundleNativeFilesItem {
  /// The source, relative to the binaries layer; `{platform}` is the host's binaries platform (darwin-arm64). A trailing `/` copies a folder's contents.
  @Field(required: true, minLength: 1)
  String from = '';

  /// The destination folder, relative to the application bundle (`Contents/MacOS`).
  @Field(required: true)
  String to = '';

  /// Sign it ad hoc with this identifier (`codesign --force --sign - --identifier <sign>`).
  @Field(pattern: r'^[A-Za-z0-9._-]+$')
  String? sign;

  /// A missing source is skipped, not a failure.
  @Field(defaultValue: false)
  bool? optional;

  /// The destination folder is emptied before this entry is copied.
  @Field(defaultValue: false)
  bool? fresh;
}

/// A shared corpus replayed by one runner per language: `testkit :test` records `conformance > <language>` per runner; `testkit :parity` flips one expectation of a corpus file and requires every runner the parity table names to fail.
class BuildkitConformance {
  /// The corpus folder, relative to the project; `{corpus}` in a runner's command is its absolute path.
  @Field(required: true, minLength: 1)
  String corpus = '';

  /// The runner of each language.
  @Field(required: true)
  @OneOf([Shape.string(minLength: 1), BuildkitConformanceRunnersSpec])
  Map<String, Object> runners = {};

  /// Corpus file (relative to the corpus) to the runners that replay it; a file not named is replayed by every runner.
  @OneOf([Shape.listOf(Shape.string(minLength: 1))])
  Map<String, Object>? parity;
}

class BuildkitConformanceRunnersSpec {
  /// The shell command, run in `dir`.
  @Field(required: true, minLength: 1)
  String command = '';

  /// Its folder, relative to the project (default the project).
  String? dir;

  /// Commands run first, in `dir`; a failing one fails the item.
  List<String>? build;

  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? env;

  /// Programs that must be on the PATH; without one the item is skipped with the reason.
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? needs;
}

/// A golden writer per language: `testkit :test` runs each and records `golden > <language>` — the log byte-identical to the `reference` writer's, else to its committed version.
class BuildkitGolden {
  /// The writer whose log every other log must equal.
  String? reference;

  @Field(required: true)
  @OneOf([Shape.string(minLength: 1), BuildkitGoldenWritersSpec])
  Map<String, Object> writers = {};
}

class BuildkitGoldenWritersSpec {
  /// The shell command, run in `dir`.
  @Field(required: true, minLength: 1)
  String command = '';

  /// Its folder, relative to the project (default the project).
  String? dir;

  /// Commands run first, in `dir`; a failing one fails the item.
  List<String>? build;

  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? env;

  /// Programs that must be on the PATH; without one the item is skipped with the reason.
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? needs;

  /// The log it writes, relative to the project.
  @Field(required: true, minLength: 1)
  String output = '';
}

/// Programs whose output must equal an expected output: `testkit :test` runs each and records `example > <name>`.
class BuildkitExamples {
  /// The expected output of every example that names none, relative to the project.
  String? expect;

  /// Name to regular expression: a `{{name}}` in a line of the expected output matches what it describes (a version, a timestamp).
  Map<String, String>? placeholders;

  @Field(required: true)
  @OneOf([Shape.string(minLength: 1), BuildkitExamplesRunSpec])
  Map<String, Object> run = {};
}

class BuildkitExamplesRunSpec {
  /// The shell command, run in `dir`.
  @Field(required: true, minLength: 1)
  String command = '';

  /// Its folder, relative to the project (default the project).
  String? dir;

  /// Commands run first, in `dir`; a failing one fails the item.
  List<String>? build;

  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? env;

  /// Programs that must be on the PATH; without one the item is skipped with the reason.
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? needs;

  String? expect;

  int? exit;
}

class BuildkitRegenerateEntry {
  /// What the entry generates.
  @Field(required: true, values: ['fixtures', 'schemas', 'openapi', 'migrations', 'assets', 'sources', 'docs'])
  String kind = '';

  String? description;

  /// The files it reads: globs relative to the project; `../<project>/...` reads another project of the same repository.
  @Field(required: true, minItems: 1, itemMinLength: 1)
  List<String> inputs = [];

  /// The files it writes: globs relative to the project; `../<project>/...` writes into another project of the same repository.
  @Field(required: true, minItems: 1, itemMinLength: 1)
  List<String> outputs = [];

  /// The generator as a command (the program and its arguments, no shell), run in the project folder; or `tool`.
  @Field(minItems: 1)
  List<String>? command;

  /// The generator as a program of the project's `tools:` section, run compiled as `buildkit :tool` runs it; or `command`.
  @Field(pattern: r'^[a-z][a-z0-9_-]*$')
  String? tool;

  /// The arguments of `tool`.
  List<String>? args;

  /// A command that checks, writing nothing, whether the outputs are current (exit 0 when they are); without it a tool's `freshness:` arguments, else `--check` regenerates in place, compares and puts the outputs back.
  List<String>? check;
}

class BuildkitTestProfilesEntry {
  String? description;

  /// Services started before the tests and removed after them (also on a stop); a container left by a crashed run is removed by the next run of the same profile.
  @OneOf([BuildkitDockerService, BuildkitComposeService])
  List<Object>? services;

  /// The tests' environment, added to the process's.
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? env;

  /// Test tags the run selects (`dart test --tags`).
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? tags;

  /// Test tags the run leaves out (`dart test --exclude-tags`).
  @Field(key: 'exclude-tags')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? excludeTags;

  /// The test files the run is given (globs, relative to the project) instead of every test of the project; not with a family (memcheck, companion-app, platform).
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? files;

  /// How many test files run at once (`dart test --concurrency`); default the runner's.
  @Field(minimum: 1)
  int? concurrency;

  /// Time zones (IANA names): the suite runs once per zone with `TZ` set; each test is recorded per zone (`<zone> > <test>`).
  @Field(itemMinLength: 1)
  List<String>? zones;

  /// The PATH the tests see: `prepend:` folders before it; `exclude:` executable names (globs, `git*`) made unreachable — the tests get a PATH of one folder linking every other executable.
  BuildkitTestProfilesEntryPath? path;

  /// Environment variables holding tokens the tests need; without one the profile is skipped, never failed.
  @Field(key: 'needs-token')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? needsToken;

  /// `fail`: a run in which every test skipped fails (the services never answered).
  @Field(key: 'all-skipped', values: ['fail', 'pass'])
  String? allSkipped;

  /// A D4rt eval callback: the profile runs only when it answers true, else it is skipped (`project`, `env`, `tool(name)`, `exists(path)`, `succeeds(command, args)` in scope).
  @Field(key: 'when')
  String? whenValue;

  /// Native programs checked instead of the project's tests: per target `memcheck > <target> > sanitizers` (the sanitizer build runs clean and prints what the plain build prints) and `memcheck > <target> > leaks`.
  Map<String, BuildkitTestProfilesEntryMemcheckEntry>? memcheck;

  /// An app the tests drive: built, started (when `start` is set), the `drive` files run one by one under an idle watchdog, each test recorded; stages run before or after them, each skippable by a D4rt eval callback.
  @Field(key: 'companion-app')
  BuildkitTestProfilesEntryCompanionApp? companionApp;

  /// The tests on another platform from this machine: `command` in a Linux container, or under Wine for `windows` (an amd64 container), recorded as `platform > <profile>`.
  BuildkitTestProfilesEntryPlatform? platform;
}

/// A container started from a Docker image.
class BuildkitDockerService {
  @Field(required: true, minLength: 1)
  String image = '';

  /// A short name for messages; default the image name.
  String? name;

  /// The container's command arguments.
  List<String>? args;

  /// Container port to host port, published on 127.0.0.1.
  Map<String, int>? ports;

  /// The container's environment.
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? env;

  BuildkitServiceReady? ready;
}

/// When a service is ready: `http:` a URL answering 2xx, `eval:` a D4rt eval callback answering true (both polled), within `timeout:` (`60s`, `2m` or seconds; default 60 s).
class BuildkitServiceReady {
  @Field(minLength: 1)
  String? http;

  @Field(minLength: 1)
  String? eval;

  @Field(pattern: r'^\s*\d+\s*(ms|s|m|h)?\s*$')
  @UnionOf([JsonType.string, JsonType.integer])
  Object? timeout;
}

/// The services of a Docker Compose file of the project, started with `docker compose up --wait` (their health checks are the readiness).
class BuildkitComposeService {
  /// The Compose file, relative to the project.
  @Field(required: true, minLength: 1)
  String compose = '';

  /// The file's services to start; default all of them.
  List<String>? services;

  BuildkitServiceReady? ready;
}

/// The PATH the tests see: `prepend:` folders before it; `exclude:` executable names (globs, `git*`) made unreachable — the tests get a PATH of one folder linking every other executable.
class BuildkitTestProfilesEntryPath {
  List<String>? prepend;

  List<String>? exclude;
}

class BuildkitTestProfilesEntryMemcheckEntry {
  String? dir;

  /// Commands that build the program and its sanitizer build.
  List<String>? build;

  /// The plain build, relative to `dir`.
  @Field(required: true, minLength: 1)
  String program = '';

  List<String>? args;

  /// The AddressSanitizer / UBSan build, relative to `dir`; without it only the leak check runs.
  String? sanitized;

  /// `auto`: `leaks --atExit` on macOS, else valgrind, else LeakSanitizer on Linux.
  @Field(values: ['auto', 'leaks', 'valgrind', 'lsan', 'none'])
  String? leaks;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? needs;
}

/// An app the tests drive: built, started (when `start` is set), the `drive` files run one by one under an idle watchdog, each test recorded; stages run before or after them, each skippable by a D4rt eval callback.
class BuildkitTestProfilesEntryCompanionApp {
  /// The app folder, relative to the project (`{app}`).
  @Field(required: true, minLength: 1)
  String app = '';

  /// Commands run in the app folder first.
  List<String>? build;

  /// The command that starts the app (in its folder), stopped after the run.
  String? start;

  /// A regular expression the started app's output matches once it is ready.
  String? ready;

  /// A duration: `500ms`, `60s`, `5m`, `1h`, or seconds.
  @Field(key: 'ready-timeout')
  @UnionOf([JsonType.string, JsonType.integer])
  Object? readyTimeout;

  /// The test files (globs, relative to the project) driven one by one.
  @Field(required: true)
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object drive = '';

  /// How a file is driven; `{file}` is the file, `{base}` its name without `.dart`, `{out}` the log folder, `{id}` the run id. It reports in the package:test JSON protocol. Default `flutter test {file} --reporter json`.
  @Field(key: 'drive-command')
  String? driveCommand;

  /// A duration: `500ms`, `60s`, `5m`, `1h`, or seconds.
  @Field(key: 'idle-timeout')
  @UnionOf([JsonType.string, JsonType.integer])
  Object? idleTimeout;

  /// A duration: `500ms`, `60s`, `5m`, `1h`, or seconds.
  @UnionOf([JsonType.string, JsonType.integer])
  Object? timeout;

  /// The run's id (`{id}`), with `{date}` its start minute (`yyyymmdd-HHMM`); default `{date}`. `testkit :test --run-id` gives a run another, so two runs can share one.
  @Field(key: 'run-id', minLength: 1)
  String? runId;

  /// The file the drive command writes its package:test JSON report to (`--file-reporter json:<file>`), relative to the project, with `{out}`, `{base}`, `{file}`, `{id}`; its results are read from there and the command's output stays the file's log. Default: the command reports on stdout.
  @Field(key: 'drive-report', minLength: 1)
  String? driveReport;

  /// The folder of the run's logs, relative to the project, with `{profile}` and `{id}` (it must contain `{id}`); default `testlog/families/companion_{profile}_{id}`.
  @Field(minLength: 1)
  String? logs;

  /// Commands run before or after the driven files (`{app}`, `{out}`, `{id}`), each recorded as `stage > <name>`.
  Map<String, BuildkitTestProfilesEntryCompanionAppStagesEntry>? stages;
}

class BuildkitTestProfilesEntryCompanionAppStagesEntry {
  @Field(required: true, minLength: 1)
  String command = '';

  @Field(values: ['before', 'after'])
  String? at;

  /// A D4rt eval callback: the stage is skipped when it answers true (the process's one interpreter).
  String? skip;
}

/// The tests on another platform from this machine: `command` in a Linux container, or under Wine for `windows` (an amd64 container), recorded as `platform > <profile>`.
class BuildkitTestProfilesEntryPlatform {
  @Field(required: true, values: ['linux', 'windows'])
  String os = '';

  String? image;

  /// A folder with a Dockerfile, relative to the project, built first.
  String? dockerfile;

  /// Build arguments; `{dart-version}` is this host's Dart version.
  @Field(key: 'build-args')
  Map<String, String>? buildArgs;

  /// Project folder to container path, mounted read-only.
  Map<String, String>? mounts;

  /// Commands run on this machine first, in the project; `{out}` is the run's folder, mounted at `/check`.
  List<String>? prepare;

  /// Write the project's `path:` dependency closure (folders relative to the workspace, mounted at `/src`) to `/check/closure.txt`.
  bool? closure;

  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? env;

  /// The command run in the container.
  @Field(required: true, minLength: 1)
  String command = '';
}

class BuildkitNavigation {
  String? project;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? projects;

  String? config;

  String? scan;

  bool? recursive;

  bool? verbose;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? exclude;

  @Field(key: 'exclude-projects')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? excludeProjectsKebab;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? excludeProjects;

  @Field(key: 'recursion-exclude')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? recursionExcludeKebab;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? recursionExclude;
}

/// name -> value for `-m <MODE>` runs and placeholders; a value may refer to another define as @[name]. The value of a `<MODE>-defines` key.
@MapRoot()
class BuildkitDefines {
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object> values = {};
}

class BuildkitDefinesOnly {
  /// name -> value for `-m <MODE>` runs and placeholders; a value may refer to another define as @[name].
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? defines;

  /// The defines of a mode, `<MODE>-defines` (as `defines` holds them), used with `-m <MODE>`.
  @PatternKeys(r'^.+-defines$')
  Map<String, BuildkitDefines?>? modeDefines;
}

/// Release marker read by tom_package_scanner (a release.md file has the same effect).
class BuildkitRelease {
  /// `released` marks the package released.
  String? state;
}

/// `buildkit :versioner` writes a version file only for a project with this section; buildkit_master.yaml supplies defaults.
class BuildkitVersioner {
  /// Gives <Prefix>VersionInfo.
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

/// `buildkit :compiler`; merged over the compiler section of the workspace root's buildkit.yaml.
class BuildkitCompiler {
  /// true: a buildkit-driven :compiler run skips this project (buildkit itself is built by the bootstrap script).
  @Field(key: 'skip-compile-with-buildkit')
  bool? skipCompileWithBuildkit;

  /// The executables this project compiles, by the name they are written as (without .exe). `release: true` puts one in the release set, which :skill-build-binaries builds into tom_binaries/tom/<platform>/. The set is the sum of these flags and the `binaries:` list of buildkit_master.yaml (buildkit :skill-build-binaries --list).
  Map<String, BuildkitCompilerExecutablesEntry>? executables;

  List<BuildkitCommandSection>? precompile;

  List<BuildkitCompileSection>? compiles;

  List<BuildkitCommandSection>? postcompile;
}

class BuildkitCompilerExecutablesEntry {
  /// true: a release binary, tracked in tom_binaries/tom/<platform>/.
  bool? release;
}

/// Exactly one of pipeline, commandline, command.
@OnePresent(['pipeline', 'commandline', 'command'])
class BuildkitCommandSection {
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? pipeline;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? commandline;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? command;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? platforms;
}

/// Exactly one of pipeline, commandline, command; `files` unless pipeline is used. Placeholders: %{file}, %{file.path|name|basename|extension|dir}, %{target-os|target-arch|dart-target-os|dart-target-arch|target-platform|target-platform-vs|current-os|current-arch|current-platform|current-platform-vs}.
@OnePresent(['pipeline', 'commandline', 'command'])
@When.present('commandline', then: [Require.present('files')])
@When.present('command', then: [Require.present('files')])
class BuildkitCompileSection {
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? pipeline;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? commandline;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? command;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? files;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? targets;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? platforms;
}

@AnyPresent(['globs', 'glob'])
class BuildkitCleanupGlobs {
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? globs;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? glob;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? excludes;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? exclude;
}

class BuildkitCleanupSection {
  @OneOf([Shape.string(), BuildkitCleanupGlobs])
  List<Object>? cleanup;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? excludes;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? exclude;

  @Field(key: 'protected-folders')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? protectedFoldersKebab;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? protectedFolders;
}

/// `buildkit :runner` builder filters (command line, then project, then buildkit_master.yaml).
class BuildkitBuildRunner {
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

/// `buildkit :unreferenced`: public API nobody in the consumer repositories uses.
class BuildkitUnreferenced {
  @Field(key: 'package-prefix', required: true, minLength: 1)
  String packagePrefix = '';

  @Field(defaultValue: '.')
  String? root;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? exclude;

  @Field(key: 'consumer-repositories')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? consumerRepositories;

  List<BuildkitUnreferencedAllowItem>? allow;
}

class BuildkitUnreferencedAllowItem {
  @Field(required: true)
  String package = '';

  @Field(required: true)
  String symbol = '';

  @Field(required: true, minLength: 1)
  String reason = '';
}

/// `buildkit :boundaries`: the project's contexts and what each may depend on.
class BuildkitBoundaries {
  @Field(required: true, minItems: 1)
  List<BuildkitBoundariesContextsItem> contexts = [];

  bool? tests;
}

class BuildkitBoundariesContextsItem {
  @Field(required: true)
  String name = '';

  @Field(required: true)
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object libraries = '';

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? public;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? dependsOn;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? tests;
}

/// `buildkit :tom-resources` (and `:build`, which runs it first): the application's resource files assembled from the packages it mounts, each under its scope: the text files, one per language, from `lib/resources/<package>_<language>.json` (workspace guideline `_agent_guidelines/i18n.md`, section 8), and the authorization file from `lib/resources/<package>_auth.json` and the application's policy (`_agent_guidelines/ui_authorization.md`, section 6).
class BuildkitTomResources {
  /// The languages, the reference language first (default [en]).
  @Field(minItems: 1, pattern: r'^[a-z]{2,3}(_[A-Za-z0-9]+)?$')
  List<String>? languages;

  /// Where each language's JSON file is written, relative to the project; {app} is the pubspec name, {language} the code. Default assets/resources/{app}_{language}.json.
  @Field(minLength: 1)
  String? output;

  /// Where every language's map is written as a Dart const map (textResources), for a program that cannot read a file at start; {app} as in output.
  @Field(minLength: 1)
  String? dart;

  /// The overrides file per language ({language}), with the output's shape, laid over the result last; its top-level form and file sections (Tom Core's global captions) are added, every other text must replace one that exists.
  @Field(minLength: 1)
  String? overrides;

  /// Where the authorization file is written, relative to the project; {app} is the pubspec name. Default assets/resources/{app}_auth.json. Written when a mounted package has lib/resources/<package>_auth.json or the application has a policy.
  @Field(key: 'auth-output', minLength: 1)
  String? authOutput;

  /// The application's policy (YAML: global.paths, roles.<role> with fallback, paths and tags), relative to the project; optional. Default auth_policy.yaml. Checked with Tom Core's parser against the assembled catalogue.
  @Field(key: 'auth-policy', minLength: 1)
  String? authPolicy;

  /// Text functions the application registers itself (TomTextFunctions.register), besides Tom Core's. The resource check refuses a text calling a function that is in neither.
  @Field(pattern: r'^[A-Za-z_][A-Za-z0-9_]*$')
  List<String>? functions;

  /// Whether the application installs a TomTextScriptEvaluator, so a text may hold !{ } scripts. Default false: the resource check refuses such a text.
  @Field(key: 'script-evaluator')
  bool? scriptEvaluator;

  /// The packages and the scopes they are mounted under, in order; the application's own texts are a mount like any other.
  @Field(required: true, minItems: 1)
  List<BuildkitTomResourcesMountsItem> mounts = [];
}

class BuildkitTomResourcesMountsItem {
  /// The scope path (a.b nests one level deeper).
  @Field(required: true, pattern: r'^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$')
  String scope = '';

  /// A dependency of the application with lib/resources/<package>_<language>.json (and, optionally, lib/resources/<package>_auth.json).
  @Field(required: true, minLength: 1)
  String package = '';
}

/// `buildkit :tom-resource-export` and `:tom-resource-import`: the languages a package's texts are translated into through XLIFF 2.0 files for translation tools (the buildkit user guide, Tom-resource-export and Tom-resource-import Commands).
class BuildkitTomResourceTranslation {
  /// The language the texts are written in (default: the first of tom-resources: languages, else en).
  @Field(pattern: r'^[a-z]{2,3}(_[A-Za-z0-9]+)?$')
  String? reference;

  /// The target languages (default: the other languages of tom-resources:, else the language files lib/resources/<package>_<language>.json the package has).
  @Field(pattern: r'^[a-z]{2,3}(_[A-Za-z0-9]+)?$')
  List<String>? languages;

  /// The exchange folder the XLIFF files <package>_<language>.xlf are written to and read from, relative to the package (default build/translations).
  @Field(minLength: 1)
  String? dir;
}

/// `buildkit :doccheck`: this package's exceptions to the documents the guidelines ask for; every opt-out carries its reason.
class BuildkitDoccheck {
  /// Leave the whole package out of the check, for this reason (a fixture, a tool-only package).
  @Field(minLength: 1)
  String? skip;

  /// Single checks left out, each with its reason.
  @Field(keyPattern: r'^(readme|attribution|readme\-sections|changelog|example|doc|guidelines\-index)$')
  @OneOf([Shape.string(minLength: 1)])
  Map<String, Object>? exclude;

  /// The README headings this package must have, replacing the workspace's list.
  @Field(key: 'readme-sections', itemMinLength: 1)
  List<String>? readmeSections;
}

/// `buildkit :publish`: what this package's release accepts.
class BuildkitPublish {
  /// The warnings of `pub publish --dry-run` the package carries on purpose: a dry run with no error and no warning but these publishes; every other warning stops it. An entry that matches no warning any more is reported as stale.
  @Field(key: 'accepted-warnings')
  List<BuildkitPublishAcceptedWarningsItem>? acceptedWarnings;
}

class BuildkitPublishAcceptedWarningsItem {
  /// A substring of the warning as pub prints it.
  @Field(required: true, minLength: 1)
  String contains = '';

  /// Why the package keeps the warning.
  @Field(required: true, minLength: 1)
  String reason = '';
}

// Without a runner, a command or `each`, the runner settings have nothing to apply to; with `each`, the single-runner
// keys are refused (each entry names its own).
/// testkit's runner for the project: wins over the `test:` step and the language default, Dart included. `runner:` picks a template (built-in, the workspace's or this file's `runners:`) and the other keys change it; without `runner:`, `command:` is the runner. A section holding only defines, or only `runners:`, names no runner.
@Refuses([
  KeySet.none(['runner', 'command', 'each']),
  KeySet.any(['report', 'reportPath', 'filter', 'binaries', 'build', 'env']),
])
@Refuses([
  KeySet.all(['each']),
  KeySet.any(['runner', 'command', 'report', 'reportPath', 'filter', 'binaries']),
])
class BuildkitTestkit {
  /// A template by name.
  @Field(minLength: 1)
  String? runner;

  /// Test-runner templates by name.
  Map<String, BuildkitRunnerTemplate>? runners;

  /// Custom testers: external test programs run after the project's runner, their results recorded in the same run as its tests. Each names a program of `tools:` (`tool:`, compiled AOT by buildkit's cache) or a shell `command:`, and the format of its report (default `testkit`: one JSON object per line in the file `$TESTKIT_REPORT` names).
  List<BuildkitTestkitTestersItem>? testers;

  /// {report} is replaced with the report path.
  @Field(minLength: 1)
  String? command;

  @Field(
    defaultValue: 'testkit',
    values: [
      'testkit',
      'junit',
      'go-json',
      'libtest',
      'libtest-json',
      'jest-json',
      'mocha-json',
      'testng',
      'cppunit',
      'check',
      'unity',
      'tap',
    ],
  )
  String? report;

  /// Path or glob of the report the command writes.
  @Field(key: 'report-path')
  String? reportPath;

  BuildkitRunnerFilter? filter;

  /// Test programs (globs): the command runs once for each executable they match, {binary} its path, {binary-name} its name, {report} a report file of its own.
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1))])
  Object? binaries;

  /// A command run once before the tests, which builds them; a failing build stops the run.
  @Field(minLength: 1)
  String? build;

  /// Environment variables for the command; {report}, {report-dir}, {binary} and {binary-name} are replaced in the values.
  Map<String, String>? env;

  /// The per-file runner, in place of `runner:` and `command:`: after `build:`, each entry runs its `command:` once for every file its `files:` globs match (sorted, relative to the project), or once without `files:`, and records one test per run, passed when it exits 0. `env:` applies to every run.
  @Field(minItems: 1)
  List<BuildkitEachEntry>? each;

  /// The coverage gate of a Dart or Flutter package (`testkit :coverage`): the threshold it is held to and the files left out of its figure.
  BuildkitTestkitCoverage? coverage;

  /// name -> value for `-m <MODE>` runs and placeholders; a value may refer to another define as @[name].
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? defines;

  /// The defines of a mode, `<MODE>-defines` (as `defines` holds them), used with `-m <MODE>`.
  @PatternKeys(r'^.+-defines$')
  Map<String, BuildkitDefines?>? modeDefines;
}

/// A test-runner template. A template named like a built-in (jest, node-test, pytest, maven, gradle, sbt, gotestsum, go-test, cargo-nextest, cargo-test, ctest, gtest, ...) or a workspace template changes it, taking the fields it leaves out from it.
class BuildkitRunnerTemplate {
  /// {report} is replaced with the report path.
  @Field(minLength: 1)
  String? command;

  @Field(
    defaultValue: 'testkit',
    values: [
      'testkit',
      'junit',
      'go-json',
      'libtest',
      'libtest-json',
      'jest-json',
      'mocha-json',
      'testng',
      'cppunit',
      'check',
      'unity',
      'tap',
    ],
  )
  String? report;

  /// Path or glob of the report the command writes.
  @Field(key: 'report-path')
  String? reportPath;

  /// Test programs (globs): the command runs once for each executable they match, {binary} its path, {binary-name} its name, {report} a report file of its own.
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1))])
  Object? binaries;

  /// A command run once before the tests, which builds them; a failing build stops the run.
  @Field(minLength: 1)
  String? build;

  /// Environment variables for the command; {report}, {report-dir}, {binary} and {binary-name} are replaced in the values.
  Map<String, String>? env;

  BuildkitRunnerFilter? filter;

  BuildkitRunnerApplies? applies;
}

/// How the runner selects tests by name for --failed / --mismatched: arguments appended to its command.
@AnyPresent(['args', 'each'])
class BuildkitRunnerFilter {
  /// {names} in an argument: the selected names joined with join; an argument that is exactly {name}: one argument per name.
  @Field(minItems: 1)
  List<String>? args;

  /// What joins the names in {names}.
  @Field(defaultValue: '|')
  String? join;

  /// Escape each name as a regular expression.
  @Field(defaultValue: true)
  bool? regex;

  /// Cut each name at the first occurrence of this text (/ for a Go subtest, [ for a parametrized pytest test).
  String? cut;

  /// Keep what follows the last occurrence of this text in each name (' > ' for vitest's 'math > adds').
  String? tail;

  /// Arguments repeated once per name after args, {name} replaced: [--match, '{name}'].
  @Field(minItems: 1)
  List<String>? each;

  /// Hand each name with its group before it, joined by this text ('.': tests.test_calc.TestCalc.test_adds).
  String? qualify;
}

/// When the template is detected for a project: every condition given holds.
@MinProperties(1)
class BuildkitRunnerApplies {
  /// One of the project's natures.
  @AnyOf([BuildkitRunnerNature, Shape.listOf(BuildkitRunnerNature, minItems: 1)])
  Object? nature;

  /// One of these files (globs, relative to the project) exists.
  List<String>? files;

  /// Each file exists and matches its regular expression; a glob as the file: one of its matches.
  Map<String, String>? contains;

  /// One of these condition sets holds, besides the other conditions.
  @Field(minItems: 1)
  List<BuildkitRunnerApplies>? any;

  /// Each package.json script exists and matches its regular expression.
  Map<String, String>? scripts;

  /// package.json names one of these in dependencies or devDependencies.
  @AnyOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? dependency;
}

// `build` and `env` belong to `each`; with `each`, the single-tester keys are refused.
@OnePresent(['tool', 'command', 'each'])
@Refuses([
  KeySet.none(['each']),
  KeySet.any(['build', 'env']),
])
@Refuses([
  KeySet.all(['each']),
  KeySet.any(['report', 'reportPath', 'args']),
])
class BuildkitTestkitTestersItem {
  /// The tester's name; a test it reports twice under one name is told apart by it.
  @Field(required: true, minLength: 1)
  String name = '';

  /// A program of this project's `tools:`.
  @Field(pattern: r'^[a-z][a-z0-9_-]*$')
  String? tool;

  /// A shell command, run in the project folder; {report} is replaced with the report path.
  @Field(minLength: 1)
  String? command;

  /// With `tool:`, its arguments; {report} is replaced with the report path.
  List<String>? args;

  @Field(
    defaultValue: 'testkit',
    values: [
      'testkit',
      'junit',
      'go-json',
      'libtest',
      'libtest-json',
      'jest-json',
      'mocha-json',
      'testng',
      'cppunit',
      'check',
      'unity',
      'tap',
    ],
  )
  String? report;

  /// Path or glob of the report it writes.
  @Field(key: 'report-path')
  String? reportPath;

  /// Instead of `tool:` or `command:`: programs run one by one after `build:`, each run one test.
  @Field(minItems: 1)
  List<BuildkitEachEntry>? each;

  /// With `each:`, a command run first; a failing build stops the run.
  @Field(minLength: 1)
  String? build;

  /// With `each:`, environment variables for every run.
  Map<String, String>? env;
}

@AnyPresent(['files', 'name'])
class BuildkitEachEntry {
  /// Globs, relative to the project, of the files the command runs for; a glob that matches no file fails the run.
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? files;

  /// The shell command, run in the project folder.
  @Field(required: true, minLength: 1)
  String command = '';

  /// The test's name; default {file}. Needed without `files:`.
  @Field(minLength: 1)
  String? name;
}

/// The coverage gate of a Dart or Flutter package (`testkit :coverage`): the threshold it is held to and the files left out of its figure.
class BuildkitTestkitCoverage {
  /// The line coverage, in percent, the package must reach; below it `:coverage` exits 1.
  @Field(defaultValue: 80, minimum: 0, maximum: 100)
  double? threshold;

  /// Globs, relative to the package, of further files left out (added to the generated-file defaults).
  @Field(itemMinLength: 1)
  List<String>? exclude;

  /// Leave out the generated files (*.g.dart, *.reflection.dart, *.reflection_segment.dart, *.b.dart, *.versioner.dart); false: only `exclude:` applies.
  @Field(defaultValue: true)
  bool? defaultExcludes;
}

/// d4rtgen (tom_d4rt_generator BridgeConfig).
class BuildkitD4rtgen {
  String? name;

  List<BuildkitD4rtgenModulesItem>? modules;

  String? helpersImport;

  String? d4rtImport;

  @Field(defaultValue: true)
  bool? generateBarrel;

  String? barrelPath;

  @Field(defaultValue: true)
  bool? generateDartscript;

  String? dartscriptPath;

  String? registrationClass;

  String? libraryPath;

  @Field(defaultValue: false)
  bool? generateTestRunner;

  String? testRunnerPath;

  List<BuildkitD4rtgenImportedBridgesItem>? importedBridges;

  List<String>? recursiveBoundTypes;

  @Field(defaultValue: false)
  bool? generateProxies;

  String? proxiesOutputPath;

  @OneOf([Shape.string(), BuildkitD4rtgenProxyClassesItem])
  List<Object>? proxyClasses;

  String? relaxerOutputPath;

  List<String>? priorRelaxerModules;

  @Field(defaultValue: true)
  bool? generateAllRelaxers;

  @OneOf([Shape.string(), BuildkitD4rtgenRelaxerClassesItem])
  List<Object>? relaxerClasses;

  List<String>? additionalRelaxerTypes;

  @OneOf([Shape.string(), BuildkitD4rtgenRecreatorClassesItem])
  List<Object>? recreatorClasses;

  List<BuildkitD4rtgenGenericInterceptorsItem>? genericInterceptors;

  List<BuildkitD4rtgenGenericConstructorsItem>? genericConstructors;

  @Field(defaultValue: false)
  bool? yieldVoidCallbacks;

  /// Every generated callback wrapper is handed out through D4.stableCallback, so one script function gets one native wrapper per native function type and a bridged remove*(callback) finds the function add*(callback) registered (GEN-136). Needs an interpreter with D4.stableCallback (tom_d4rt 1.298.0, tom_d4rt_ast 0.279.0).
  @Field(defaultValue: false)
  bool? stableCallbackWrappers;

  /// Generated adapters that take named arguments refuse the ones their declaration does not have (D4.rejectUnknownNamedArgs, tom_d4rt 1.284.0 / tom_d4rt_ast 0.265.0). A module's own strictNamedArgs overrides it.
  @Field(defaultValue: false)
  bool? strictNamedArgs;

  @Field(defaultValue: true)
  bool? receiverProxies;

  List<String>? receiverProxyExclude;

  /// Leave out what was deprecated before this SDK version (major.minor.patch, e.g. 3.9.0), read from each @Deprecated message: class members, constructors, optional named parameters, top-level declarations (tom_d4rt_generator 1.82.0).
  @Field(pattern: r'^\d+\.\d+\.\d+(-[0-9A-Za-z.]+)?$')
  String? omitDeprecatedBefore;

  Map<String, String>? typeMappings;

  List<String>? additionalImports;

  /// name -> value for `-m <MODE>` runs and placeholders; a value may refer to another define as @[name].
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? defines;

  /// The defines of a mode, `<MODE>-defines` (as `defines` holds them), used with `-m <MODE>`.
  @PatternKeys(r'^.+-defines$')
  Map<String, BuildkitDefines?>? modeDefines;
}

class BuildkitD4rtgenModulesItem {
  @Field(required: true)
  String name = '';

  @Field(required: true)
  String outputPath = '';

  String? barrelImport;

  List<String>? barrelFiles;

  List<String>? excludePatterns;

  List<String>? excludeClasses;

  List<String>? excludeEnums;

  List<String>? excludeFunctions;

  List<String>? excludeConstructors;

  List<String>? excludeVariables;

  List<String>? excludeSourcePatterns;

  @Field(defaultValue: true)
  bool? followAllReExports;

  List<String>? skipReExports;

  List<String>? followReExports;

  List<String>? importShowClause;

  List<String>? importHideClause;

  @Field(defaultValue: false)
  bool? generateDeprecatedElements;

  List<String>? deprecatedAllowlist;

  /// This module's strictNamedArgs setting; overrides the d4rtgen-level one.
  bool? strictNamedArgs;
}

class BuildkitD4rtgenImportedBridgesItem {
  @Field(key: 'import', required: true)
  String importValue = '';

  @Field(key: 'class', required: true)
  String classValue = '';
}

class BuildkitD4rtgenProxyClassesItem {
  @Field(required: true)
  String className = '';

  String? proxyName;

  List<String>? mixinVariants;

  List<BuildkitD4rtgenProxyClassesItemTypeArgVariantsItem>? typeArgVariants;

  Map<String, String>? superArgDefaults;

  @OneOf([Shape.listOf(Shape.string())])
  List<Object>? instantiations;

  String? libraryPath;
}

class BuildkitD4rtgenProxyClassesItemTypeArgVariantsItem {
  @Field(required: true)
  String typeArg = '';

  @Field(required: true)
  String defaultExpr = '';
}

class BuildkitD4rtgenRelaxerClassesItem {
  @Field(required: true)
  String className = '';
}

class BuildkitD4rtgenRecreatorClassesItem {
  @Field(required: true)
  String className = '';

  List<String>? innerTypes;
}

class BuildkitD4rtgenGenericInterceptorsItem {
  @Field(required: true)
  String className = '';

  @Field(required: true)
  String methodName = '';

  @Field(defaultValue: false)
  bool? isStatic;

  List<String>? typeArgVariants;

  @Field(defaultValue: 0)
  int? contextArgIndex;

  @Field(defaultValue: 'BuildContext')
  String? contextArgType;

  String? fallbackExpr;
}

class BuildkitD4rtgenGenericConstructorsItem {
  @Field(required: true)
  String className = '';

  @Field(defaultValue: 'nullableValue', values: ['namedPassthrough', 'nullableValue'])
  String? kind;

  List<String>? typeArgVariants;

  List<BuildkitD4rtgenGenericConstructorsItemNamedArgsItem>? namedArgs;

  @Field(defaultValue: false)
  bool? includeDynamicArm;
}

class BuildkitD4rtgenGenericConstructorsItemNamedArgsItem {
  @Field(required: true)
  String name = '';

  @Field(key: 'type', required: true)
  String typeValue = '';
}

/// astgen (tom_ast_generator).
class BuildkitAstgen {
  List<BuildkitAstgenConvertItem>? convert;

  String? project;

  bool? verbose;

  /// name -> value for `-m <MODE>` runs and placeholders; a value may refer to another define as @[name].
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? defines;

  /// The defines of a mode, `<MODE>-defines` (as `defines` holds them), used with `-m <MODE>`.
  @PatternKeys(r'^.+-defines$')
  Map<String, BuildkitDefines?>? modeDefines;
}

class BuildkitAstgenConvertItem {
  /// Glob.
  @Field(required: true)
  String entrypoints = '';

  @Field(required: true)
  String output = '';

  @Field(defaultValue: '.')
  String? root;

  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? exclude;

  @Field(key: 'preserve_structure', defaultValue: false)
  bool? preserveStructure;

  @Field(key: 'include_sourcemap', defaultValue: false)
  bool? includeSourcemap;

  @Field(key: 'include_imports', defaultValue: false)
  bool? includeImports;

  @Field(key: 'import_depth', defaultValue: 1)
  int? importDepth;

  @Field(key: 'include_relative_imports', defaultValue: true)
  bool? includeRelativeImports;
}

/// The reflection generator (tool `reflectiongenerator`).
class BuildkitTomReflectionGenerator {
  @Field(key: 'generate_for')
  @OneOf([Shape.string(), Shape.listOf(Shape.string())])
  Object? generateFor;

  @Field(defaultValue: 'tom_reflection')
  String? package;

  @Field(key: 'extension', defaultValue: '.reflection.dart')
  String? extensionValue;

  @Field(key: 'use_all_capabilities')
  bool? useAllCapabilities;

  /// Also generate the package's reflection segment (lib/src/<package>.reflection_segment.dart with its manifest): the reflection data of its own classes, which every seed reaching the package links against.
  @Field(key: 'reflection_segment')
  bool? reflectionSegment;
}

/// tom_reflector_model TomAnalyzerConfig.
class BuildkitAnalyzerConfig {
  List<String>? barrels;

  /// json gives JSON, anything else YAML (analyzer only).
  @Field(key: 'output_format', defaultValue: 'yaml')
  String? outputFormat;

  @Field(key: 'output_file')
  String? outputFile;

  @Field(key: 'reflection_output_file')
  String? reflectionOutputFileSnake;

  String? reflectionOutputFile;

  @Field(key: 'workspace_root')
  String? workspaceRoot;

  @OneOf([Shape.boolean(), Shape.string(), Shape.listOf(Shape.string())])
  Object? followReExports;

  @Field(key: 'follow_re_exports')
  @OneOf([Shape.boolean(), Shape.string(), Shape.listOf(Shape.string())])
  Object? followReExportsSnake;

  List<String>? skipReExports;

  @Field(key: 'skip_re_exports')
  List<String>? skipReExportsSnake;

  @Field(key: 'include_deprecated_members', defaultValue: false)
  bool? includeDeprecatedMembersSnake;

  @Field(defaultValue: false)
  bool? includeDeprecatedMembers;

  /// name -> value for `-m <MODE>` runs and placeholders; a value may refer to another define as @[name].
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? defines;

  /// The defines of a mode, `<MODE>-defines` (as `defines` holds them), used with `-m <MODE>`.
  @PatternKeys(r'^.+-defines$')
  Map<String, BuildkitDefines?>? modeDefines;
}

/// tom_dart_editor_bundler: analyzer summaries for the Dart editor. Unknown keys are refused by the bundler; the section's defines are not handed to it.
class BuildkitDartEditorBundler {
  /// name -> value for `-m <MODE>` runs and placeholders; a value may refer to another define as @[name].
  @UnionOf([JsonType.string, JsonType.number, JsonType.boolean])
  Map<String, Object>? defines;

  @Field(key: 'out-dir', defaultValue: 'assets/summaries')
  String? outDir;

  @Field(key: 'generated-helper', defaultValue: 'lib/generated/summary_scopes.g.dart')
  String? generatedHelper;

  @Field(key: 'sdk-summary', defaultValue: 'sdk_summary.sum')
  String? sdkSummary;

  @Field(required: true, minItems: 1)
  List<BuildkitDartEditorBundlerBundlesItem> bundles = [];

  /// The defines of a mode, `<MODE>-defines` (as `defines` holds them), used with `-m <MODE>`.
  @PatternKeys(r'^.+-defines$')
  Map<String, BuildkitDefines?>? modeDefines;
}

class BuildkitDartEditorBundlerBundlesItem {
  @Field(required: true)
  String name = '';

  List<String>? packages;

  @Field(key: 'sdk-only', defaultValue: false)
  bool? sdkOnly;

  @Field(key: 'implicit-imports')
  List<String>? implicitImports;

  @Field(key: 'allowed-package-prefixes')
  List<String>? allowedPackagePrefixes;

  @Field(key: 'include-all-package-completions', defaultValue: false)
  bool? includeAllPackageCompletions;
}

/// How serious a check's finding is: an error fails the run, a warning and a note do not.
enum BuildkitCheckSeverity { error, warning, note }

/// The language natures a test runner applies to (a project's nature in the workspace model).
enum BuildkitRunnerNature { typescript, javascript, python, java, scala, go, rust, cpp, c }
