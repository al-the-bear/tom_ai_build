// The doc comments carry the hand-kept schema's descriptions word for word (they become the generated schema's
// descriptions); a field whose hand-kept property is a `$ref` carries the referenced definition's description.
// Members the hand-kept schema leaves undocumented stay undocumented here. The definition's own documentation
// lints are off in this file.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

/// The repository manifest of a Tom root or of a workspace: every repository of the tree, where it lives, which branch it follows or which SHA it is pinned to, and the symlinks between them. The root's file has `root:`; a workspace (an entry of kind workspace) has its own repos.yaml with `workspace:` instead, its paths relative to its own folder, and may list workspaces in turn. The readers compose one view from the root's file and the files of the workspaces cloned on the machine; a workspace that is not cloned contributes only its own entry. Path uniqueness across the files and 'no entry inside a repository that is no entry' cannot be expressed here; tom_repos --check tests them. A key the schema does not name is allowed (a newer format's, or your own): the readers pass it over and name it as a note.
@StoredIn('repos.yaml', base: PathBase.tomRoot, name: 'root')
@StoredIn('{workspace}/repos.yaml', base: PathBase.tomRoot, name: 'workspace')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/yaml/repos/repos.schema.json', version: '2')
@Open()
// The hand-kept schema's top-level `oneOf` (the root's file: `root` and no `workspace`; a workspace's file:
// `workspace`, no `root`, version at least 2), written as the equivalent rule.
@When.present(
  'root',
  then: [Require.absent('workspace')],
  otherwise: [
    Require.present('workspace'),
    Require.oneOf('version', [Shape.integer(minimum: 2)]),
  ],
)
class ReposFile {
  /// Format version of this file: 2 (workspaces) or 1 (the root's file before the split, read until it is rewritten); a workspace file is version 2. A newer one is read as far as the reader knows it (a note, not an error).
  @Field(required: true, minimum: 1)
  int version = 2;

  /// The root repository itself; it is no entry of repos.
  ReposRoot? root;

  /// In a workspace's own repos.yaml instead of `root:`: the workspace itself, whose entry (kind workspace, with url and branch) is in the parent file. Its `repos`, `links` and `unmanaged` paths are relative to the workspace's folder.
  ReposWorkspace? workspace;

  /// One entry per repository below the root. An entry's parent is computed: the nearest entry whose path is a prefix of its own, else the root.
  @Field(required: true)
  List<ReposEntry> repos = [];

  /// Relative symlinks the clone and migration scripts create (native symlinks on Windows).
  List<ReposLink>? links;

  /// Clones that a tool makes and owns inside the tree (a test workspace, a packaging clone). They are no entries: the fleet skills neither clone nor migrate them, and tom_repos --check does not report them, or anything below them, as unknown repositories. Their parents ignore them by hand.
  List<ReposUnmanaged>? unmanaged;
}

// The value of `root` (its description is on the field).
@Open()
class ReposRoot {
  /// The origin remote, spelled out (git@github.com:… or https://…).
  @Field(required: true, pattern: r'^(git@[^:]+:.+|https://.+)$')
  String url = '';

  @Field(required: true, minLength: 1, pattern: r'^[^\s~^:?*\[\\]+$')
  String branch = '';

  /// What the repository holds and what it is for, in one or two plain sentences on one line (from its README). A workspace overview is generated from these; tom_repos --check reports an entry or root without one.
  @Field(minLength: 1, pattern: r'^[^\n]+$')
  String? description;
}

// The value of `workspace` (its description is on the field).
@Open()
class ReposWorkspace {
  /// What the repository holds and what it is for, in one or two plain sentences on one line (from its README). A workspace overview is generated from these; tom_repos --check reports an entry or root without one.
  @Field(required: true, minLength: 1, pattern: r'^[^\n]+$')
  String description = '';
}

// One repository of the tree: the hand-kept schema's `#/definitions/repo` (undocumented there).
@Open()
// The hand-kept `allOf[0]`: an upstream is pinned (pin, no branch); every other kind follows its branch and has
// neither pin nor describe.
@When.equals(
  'kind',
  'upstream',
  then: [Require.present('pin'), Require.absent('branch')],
  otherwise: [Require.present('branch'), Require.absent('pin'), Require.absent('describe')],
)
// The hand-kept `allOf[1]`: a workspace is covered where it is cloned (presence decides): it has no hosts list.
@When.equals('kind', 'workspace', then: [Require.absent('hosts')])
class ReposEntry {
  /// Relative to the root, with / on every platform: no leading /, no .. segment, no backslash, no trailing /.
  @Field(required: true, minLength: 1, pattern: r'^(?!/)(?!.*\\)(?!(.*/)?\.\.(/|$))(?!.*/$).+$')
  String path = '';

  /// The origin remote, spelled out (git@github.com:… or https://…).
  @Field(required: true, pattern: r'^(git@[^:]+:.+|https://.+)$')
  String url = '';

  /// code: one of ours, following its branch. fork: a fork of a third-party project, following its tom/... branch. ai: AI state the AI snapshot skills commit with every change, merge with the AI merge drivers and push: the entry whose folder is named _ai is tom_agent_state (links, todo sweep, repo-based quests); any other is a plain AI-state clone such as tom_brain_state. binaries: tom_binaries, latest wins. upstream: a third-party project pinned to a SHA, read-only. workspace: a workspace folder holding its own repos.yaml (its repositories, paths relative to it); it follows its branch as code does and is covered only on the machines where it is cloned.
  @Field(required: true, values: ['code', 'fork', 'ai', 'binaries', 'upstream', 'workspace'])
  String kind = 'code';

  @Field(minLength: 1, pattern: r'^[^\s~^:?*\[\\]+$')
  String? branch;

  /// A full 40-character commit SHA.
  @Field(pattern: r'^[0-9a-f]{40}$')
  String? pin;

  /// git describe of the pin, or a note on where the pinned state comes from.
  String? describe;

  /// Host ids of the root's .tom/fleet.yaml (its hosts' id) that clone the entry; tom_repos --check refuses an id the fleet file does not name. Absent: every host. []: on demand only.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_.-]*$', unique: true)
  List<String>? hosts;

  String? notes;

  /// What the repository holds and what it is for, in one or two plain sentences on one line (from its README). A workspace overview is generated from these; tom_repos --check reports an entry or root without one.
  @Field(minLength: 1, pattern: r'^[^\n]+$')
  String? description;

  /// A fork's upstream: the project it forks (its repository URL).
  @Field(pattern: r'^(git@[^:]+:.+|https?://.+)$')
  String? upstream;

  /// A fork's licence, as an SPDX identifier where there is one.
  @Field(minLength: 1)
  String? license;

  /// The Dart package a fork publishes, when that is not its folder's name: what its plain consumers depend on.
  @Field(pattern: r'^[a-z][a-z0-9_]*$')
  String? package;

  /// A fork's consumers (the fork registry, read by buildkit's forks.pins): each pubspec that takes it, relative to the file's folder; `<pubspec>@<ref>` a git dependency on the fork at that ref, `<pubspec>` a dependency on its package by version or by path.
  @Field(pattern: r'^[^@\s]*pubspec\.yaml(@[^\s]+)?$', unique: true)
  List<String>? consumers;
}

// An element of `links` (undocumented in the hand-kept schema).
@Open()
class ReposLink {
  /// Relative to the root, with / on every platform: no leading /, no .. segment, no backslash, no trailing /.
  @Field(required: true, minLength: 1, pattern: r'^(?!/)(?!.*\\)(?!(.*/)?\.\.(/|$))(?!.*/$).+$')
  String path = '';

  /// The link's target, relative to the link's own folder, with / on every platform.
  @Field(required: true, minLength: 1, pattern: r'^[^/\\][^\\]*$')
  String target = '';

  String? notes;
}

// An element of `unmanaged` (undocumented in the hand-kept schema).
@Open()
class ReposUnmanaged {
  /// Relative to the root, with / on every platform: no leading /, no .. segment, no backslash, no trailing /.
  @Field(required: true, minLength: 1, pattern: r'^(?!/)(?!.*\\)(?!(.*/)?\.\.(/|$))(?!.*/$).+$')
  String path = '';

  /// Which tool makes it and why.
  @Field(required: true, minLength: 1)
  String notes = '';
}
