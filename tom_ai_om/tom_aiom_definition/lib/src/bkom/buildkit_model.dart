// The output document of `buildkit :model --json`: no file, the JSON the
// command prints (decision DP-part-dart-models-1). Mirrors the hand-kept
// schema `.tom/json-schema/buildkit/buildkit_model.schema.json` (itself
// written by `buildkit :config-schemas` from tom_aibuild_base
// `lib/src/config/schemas/model_schema.dart`).
//
// The doc comments carry the hand-kept schema's descriptions word for word;
// members it leaves undocumented stay undocumented here.
//
// Not expressible in the vocabulary (each listed with its JSON path in the
// agkit7 report):
// - the nullable-required members (`@Field(required: true, nullable: true)`) are
//   written in `required` with `[T, "null"]`; `optSetting` (oneOf null / setting)
//   stays a nullable `$ref` (anyOf `$ref` / null), see below.
// - `toolVersion`: optional but not nullable in the hand-kept schema; an
//   optional field always admits null here.
// - `formatVersion`: `enum: [1]` becomes `const: 1` (same set of values).
// - the root's `title` (`buildkit :model --json`) — the writer titles the
//   schema with the class name; draft-07 `definitions` with lower-case names
//   become 2020-12 `$defs` named by class; the inline objects (root, fork,
//   worktree, navigation, exception, parameter, product) become named
//   `$defs`; `optSetting` (oneOf null / setting) becomes a nullable `$ref`
//   (anyOf `$ref` / null).
//
// An output document: the concept carries @SchemaIdentity and no @StoredIn (it is no file); tom_aiom_generator
// writes its schema.
// ignore_for_file: public_member_api_docs

import 'package:tom_om_generator_base/annotations.dart';

import '../../json_value.dart';

/// Where a setting's effective value comes from (the levels of the build
/// files).
const _origins = ['modelDefault', 'workspace', 'repository', 'project'];

/// The workspace model of the Tom build tools as `buildkit :model --json` prints it (tom_aibuild_base `modelToJson`): the root, workspace folders, repositories, projects with their effective settings, every build file with its content, the rules, the quests and the problems. Paths are relative to the Tom root, with `/`. Edits go through `buildkit :config-set`, `:config-add` and `:config-remove`.
@SchemaIdentity('https://tom.ai/schemas/json/buildkit/buildkit_model.schema.json', version: '1')
class BuildkitModel {
  /// The version of this form; raised only for a change a reader of the older form cannot follow.
  @Field(key: 'formatVersion', required: true, constValue: 1)
  int formatVersion = 1;

  /// The version of the buildkit that wrote it.
  @Field(key: 'toolVersion')
  String? toolVersion;

  /// The fleet host the model was read on.
  @Field(required: true)
  String host = '';

  /// The Tom root.
  @Field(required: true)
  ModelTomRoot root = ModelTomRoot();

  /// The workspace folder the projects were listed in (empty: the root).
  @Field(key: 'projectScope', required: true)
  String projectScope = '';

  @Field(key: 'workspaceFolders', required: true)
  List<ModelWorkspaceFolder> workspaceFolders = [];

  @Field(required: true)
  List<ModelRepository> repositories = [];

  @Field(required: true)
  List<ModelProject> projects = [];

  /// Every buildkit_master.yaml and buildkit.yaml of the model, with its content.
  @Field(key: 'configFiles', required: true)
  List<ModelConfigFile> configFiles = [];

  /// The rules of `buildkit :check`, as declared.
  @Field(required: true)
  List<ModelRule> rules = [];

  @Field(required: true)
  List<ModelQuest> quests = [];

  /// What discovery found wrong in the layout.
  @Field(required: true)
  List<ModelProblem> problems = [];

  /// What the typed configuration found wrong.
  @Field(key: 'configProblems', required: true)
  List<ModelConfigProblem> configProblems = [];
}

/// The Tom root.
class ModelTomRoot {
  /// Absolute.
  @Field(required: true)
  String path = '';

  /// A standalone workspace (no `.tom/tom_root.yaml`).
  @Field(required: true)
  bool standalone = false;

  @Field(required: true, nullable: true, key: 'tomRootFile')
  String? tomRootFile;

  @Field(required: true, nullable: true, key: 'reposManifest')
  String? reposManifest;

  @Field(key: 'configFolder', required: true)
  String configFolder = '';

  @Field(key: 'aiFolder', required: true)
  String aiFolder = '';
}

/// A setting's effective value and where it comes from.
class ModelSetting {
  /// Present in every setting, possibly null (a `null` parameter value): optional here, since the vocabulary's
  /// required means present and not null.
  @Field(required: true, nullable: true)
  JsonValue? value;

  @Field(required: true, values: _origins)
  String origin = 'modelDefault';

  /// The file it is written in; null for a model default.
  @Field(required: true, nullable: true)
  String? file;
}

/// A workspace folder of the root.
class ModelWorkspaceFolder {
  @Field(required: true)
  String path = '';

  @Field(required: true)
  bool present = false;

  @Field(required: true, nullable: true)
  String? description;

  @Field(required: true, nullable: true, key: 'reposManifest')
  String? reposManifest;

  /// Its buildkit_master.yaml, when it has one.
  @Field(required: true, nullable: true)
  String? config;
}

/// A repository of the tree.
class ModelRepository {
  @Field(required: true)
  String path = '';

  @Field(key: 'class', required: true, values: ['entry', 'questClone', 'unmanaged', 'toolOwned', 'unknown', 'missing'])
  String repositoryClass = 'entry';

  @Field(required: true, nullable: true, values: ['code', 'fork', 'ai', 'binaries', 'upstream', 'workspace'])
  String? kind;

  @Field(key: 'isRoot', required: true)
  bool isRoot = false;

  @Field(required: true, nullable: true)
  String? url;

  @Field(required: true, nullable: true)
  String? branch;

  @Field(required: true, nullable: true)
  String? pin;

  @Field(required: true, nullable: true)
  String? parent;

  @Field(required: true, nullable: true, key: 'listedIn')
  String? listedIn;

  @Field(required: true, nullable: true)
  String? description;

  @Field(required: true)
  bool present = false;

  @Field(key: 'onDisk', required: true)
  bool onDisk = false;

  /// A fork's record in the fork registry (null for another kind): its upstream, licence, package (else the folder's name) and consumers, the pubspecs that take it (`<pubspec>@<ref>` a git pin, `<pubspec>` its package), relative to the folder of the repos.yaml listing it.
  @Field(required: true, nullable: true)
  ModelFork? fork;

  @Field(required: true)
  List<ModelWorktree> worktrees = [];
}

/// A fork's record in the fork registry (null for another kind): its upstream, licence, package (else the folder's name) and consumers, the pubspecs that take it (`<pubspec>@<ref>` a git pin, `<pubspec>` its package), relative to the folder of the repos.yaml listing it.
class ModelFork {
  @Field(required: true, nullable: true)
  String? upstream;

  @Field(required: true, nullable: true)
  String? license;

  @Field(key: 'package', required: true)
  String packageName = '';

  @Field(required: true)
  List<String> consumers = [];
}

/// A worktree of the repository.
class ModelWorktree {
  @Field(required: true)
  String path = '';

  @Field(required: true, values: ['release', 'run'])
  String kind = 'release';

  @Field(required: true, nullable: true)
  String? release;
}

/// A project the build tools see.
class ModelProject {
  @Field(required: true)
  String id = '';

  /// The id is the `project_id` of its buildkit.yaml.
  @Field(key: 'idFromBuildkit', required: true)
  bool idFromBuildkit = false;

  @Field(required: true)
  String name = '';

  @Field(required: true)
  String path = '';

  @Field(required: true)
  String language = '';

  @Field(key: 'primaryNature', required: true)
  String primaryNature = '';

  @Field(required: true)
  List<String> natures = [];

  @Field(key: 'customNatures', required: true)
  List<String> customNatures = [];

  @Field(required: true, nullable: true)
  String? version;

  @Field(required: true, nullable: true)
  String? description;

  @Field(required: true, nullable: true)
  String? repository;

  @Field(required: true, nullable: true, key: 'workspaceFolder')
  String? workspaceFolder;

  @Field(required: true)
  List<String> groups = [];

  @Field(required: true)
  List<String> manifests = [];

  /// Its buildkit.yaml, when it has one.
  @Field(required: true, nullable: true)
  String? config;

  /// The buildkit_master.yaml whose settings reach it.
  @Field(required: true, nullable: true, key: 'governedBy')
  String? governedBy;

  /// The effective traversal settings.
  @Field(required: true)
  ModelNavigation navigation = ModelNavigation();

  /// The effective settings of every rule here.
  @Field(required: true)
  List<ModelRuleSettings> checks = [];
}

/// The effective traversal settings.
class ModelNavigation {
  @Field(required: true)
  ModelSetting scan = ModelSetting();

  @Field(required: true)
  ModelSetting recursive = ModelSetting();

  @Field(required: true)
  ModelSetting exclude = ModelSetting();

  @Field(key: 'excludeProjects', required: true)
  ModelSetting excludeProjects = ModelSetting();

  @Field(key: 'recursionExclude', required: true)
  ModelSetting recursionExclude = ModelSetting();
}

/// A rule's effective settings in a project.
class ModelRuleSettings {
  @Field(required: true)
  String rule = '';

  // Hand-kept: required, `optSetting` (oneOf null / setting).
  @Field(required: true, nullable: true)
  ModelSetting? off;

  // Hand-kept: required, `optSetting` (oneOf null / setting).
  @Field(required: true, nullable: true)
  ModelSetting? severity;

  @Field(required: true)
  Map<String, ModelSetting> parameters = {};

  @Field(required: true)
  List<ModelRuleException> exceptions = [];
}

/// An exception that covers the project.
class ModelRuleException {
  @Field(required: true)
  String reason = '';

  @Field(required: true, nullable: true)
  String? path;

  @Field(required: true, nullable: true)
  String? match;

  @Field(required: true, nullable: true)
  int? count;

  @Field(required: true, nullable: true, pattern: r'^\d{4}-\d{2}-\d{2}$')
  String? until;

  @Field(required: true, nullable: true)
  String? todo;

  @Field(required: true, values: _origins)
  String origin = 'modelDefault';

  @Field(required: true)
  String file = '';
}

/// A build file.
class ModelConfigFile {
  @Field(required: true)
  String path = '';

  @Field(required: true, values: ['master', 'project'])
  String kind = 'master';

  /// The schema its `yaml-language-server` comment names.
  @Field(required: true, nullable: true)
  String? schema;

  /// Its top-level mapping as read.
  @Field(required: true)
  Map<String, JsonValue> content = {};
}

/// A rule of `buildkit :check`.
class ModelRule {
  @Field(required: true)
  String id = '';

  @Field(required: true)
  int version = 0;

  @Field(required: true)
  String title = '';

  @Field(required: true)
  String rationale = '';

  @Field(key: 'runClass', required: true, values: ['file', 'project', 'repository', 'workspace'])
  String runClass = 'project';

  @Field(required: true, values: ['error', 'warning', 'note'])
  String severity = 'error';

  @Field(key: 'severityLevels', required: true, values: _origins)
  List<String> severityLevels = [];

  @Field(key: 'defaultOn', required: true)
  bool defaultOn = false;

  @Field(required: true)
  List<ModelRuleParameter> parameters = [];
}

/// A parameter of the rule.
class ModelRuleParameter {
  @Field(required: true)
  String name = '';

  /// Present, possibly null: optional here (the vocabulary's required means present and not null).
  @Field(required: true, nullable: true, key: 'default')
  JsonValue? defaultValue;

  @Field(required: true)
  String description = '';

  @Field(required: true, values: _origins)
  List<String> levels = [];
}

/// A quest of the AI state.
class ModelQuest {
  @Field(required: true)
  String id = '';

  @Field(required: true)
  String type = '';

  @Field(required: true, nullable: true)
  String? key;

  @Field(required: true, nullable: true)
  String? folder;

  @Field(required: true, nullable: true)
  String? record;

  @Field(required: true)
  List<String> repositories = [];

  @Field(required: true)
  List<ModelQuestProduct> products = [];
}

/// A product of the quest.
class ModelQuestProduct {
  @Field(required: true)
  String id = '';

  @Field(required: true)
  String name = '';

  @Field(required: true, nullable: true)
  String? description;

  @Field(required: true, nullable: true)
  String? folder;

  @Field(required: true)
  List<String> projects = [];
}

/// A discovery problem.
class ModelProblem {
  @Field(required: true)
  String code = '';

  @Field(required: true)
  String path = '';

  @Field(required: true)
  String message = '';
}

/// A configuration problem.
class ModelConfigProblem {
  @Field(required: true)
  String file = '';

  @Field(required: true)
  String key = '';

  @Field(required: true)
  String message = '';
}
