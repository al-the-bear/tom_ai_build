// The output document of `buildkit :projects --json` and
// `buildkit :projects --all --json`: no file, the JSON the command prints
// (decision DP-part-dart-models-1). There is no hand-kept schema; the shape is
// derived from the code — tom_build_kit `ProjectsExecutor`
// (lib/src/v2/executors/projects_executor.dart, `projectsJsonFormatVersion`)
// and tom_build_base `ListedProject.toJson`
// (lib/src/v2/traversal/project_listing.dart) — and checked against a real
// run of both forms. The doc comments are the code's dartdoc, shortened.
//
// Not covered here: the other two documents of the command, `--check-ids
// --json` (`check: "ids"`, `findings` of tom_aibuild_base `identityFindings`)
// and `--natures --json` (`natures: [{name, count, custom, declaredBy?}]`);
// each would be a concept of its own.
//
// An output document: the concept carries @SchemaIdentity and no @StoredIn (it is no file); tom_aiom_generator
// writes its schema.
// ignore_for_file: public_member_api_docs

import 'package:tom_om_generator_base/annotations.dart';

/// The languages of a primary nature (tom_build_base `primaryProjectNature`,
/// `LanguageProjectFolder.language`).
const _languages = ['dart', 'typescript', 'javascript', 'python', 'java', 'go', 'rust', 'scala', 'c', 'cpp'];

/// The workspace's projects as buildkit's own commands see them, as `buildkit :projects --json` prints them: the traversal of every project command (the `buildkit_master.yaml` navigation defaults and the `-p`, `-r`, `--exclude-projects`, `--group` selection), or with `--all` every project of the tree (the projects of the workspace model, past the `navigation:` excludes). The VS Code extension reads it (`tomAi_listProjects`, `tomAi_getWorkspaceInfo`).
@SchemaIdentity('https://tom.ai/schemas/json/buildkit/buildkit_projects.schema.json', version: '1')
class BuildkitProjects {
  /// The version of this form; raised only when a change is not backwards compatible (a field removed or its meaning changed).
  @Field(key: 'formatVersion', required: true, constValue: 1)
  int formatVersion = 1;

  /// The tool that wrote it.
  @Field(required: true, constValue: 'buildkit')
  String tool = 'buildkit';

  /// The execution root the projects were listed from (absolute).
  @Field(required: true)
  String root = '';

  /// Whether `--all` listed every project of the tree (true) or the traversal of the project commands (false).
  @Field(required: true)
  bool all = false;

  /// The number of projects listed.
  @Field(required: true, minimum: 0)
  int count = 0;

  /// The projects, in the traversal's order (build order by default).
  @Field(required: true)
  List<ListedProjectEntry> projects = [];
}

/// One project of the listing (tom_build_base `ListedProject`).
class ListedProjectEntry {
  /// `project_id` from the project's `buildkit.yaml`, else its name.
  @Field(required: true, minLength: 1)
  String id = '';

  /// Whether the id is the `project_id` of `buildkit.yaml` (false: the name stands in for it).
  @Field(key: 'idFromBuildkit', required: true)
  bool idFromBuildkit = false;

  /// `name` from `buildkit.yaml`, else the name its project file states (pubspec, package.json, ...), else the folder name.
  @Field(required: true, minLength: 1)
  String name = '';

  /// Path relative to the execution root, with `/` separators (`.` for the root itself).
  @Field(required: true, minLength: 1)
  String path = '';

  /// Absolute path.
  @Field(key: 'absolutePath', required: true, minLength: 1)
  String absolutePath = '';

  /// The language of the primary nature.
  @Field(required: true, values: _languages)
  String language = 'dart';

  /// Name of the primary nature, e.g. `flutter`, `dart_package`, `python`.
  @Field(
    required: true,
    values: [
      'flutter',
      'dart_console',
      'dart_package',
      'dart',
      'typescript',
      'javascript',
      'python',
      'java',
      'go',
      'rust',
      'scala',
      'c',
      'cpp',
    ],
  )
  String type = 'dart';

  /// Names of every nature of the folder (declared natures by their declared names), in detection order, then the custom natures of `buildkit.yaml`; each name once.
  @Field(required: true)
  List<String> natures = [];

  /// The custom natures `buildkit.yaml` declares (`natures:`), as written.
  @Field(key: 'customNatures', required: true)
  List<String> customNatures = [];

  /// The version the project file states, if it does.
  String? version;

  /// `description` from `buildkit.yaml`, if it has one.
  String? description;
}
