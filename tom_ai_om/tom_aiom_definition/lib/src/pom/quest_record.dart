// The doc comments carry the hand-kept schemas' descriptions word for word (they become the generated schemas'
// descriptions), angle brackets of placeholders such as `<quest>` included; members the hand-kept schemas leave
// undocumented stay undocumented here. The definition's own documentation lints are off in this file.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

/// multi: the multi-quest repository the quest is a branch of.
class QuestRecordRepo {
  /// Its name: the bare clone is _ai/.quest-repos/<name>.git.
  @Field(required: true, pattern: r'^[A-Za-z0-9_]+$')
  String name = '';

  @Field(required: true, minLength: 1)
  String url = '';
}

class QuestRecordProduct {
  /// Unique in the quest.
  @Field(required: true, pattern: r'^[a-z][a-z0-9_]*$')
  String id = '';

  /// The display name.
  @Field(required: true, minLength: 1)
  String name = '';

  /// One paragraph.
  String? description;

  /// The product folder, relative to the root as repositories writes them, inside one of the quest's repositories (the _ai checks). Any folder; below it releases/<version>/ per release and the product's README.md. None for a product without a specification.
  @Field(pattern: r'^[A-Za-z0-9_][A-Za-z0-9_./-]*$')
  String? folder;

  /// Buildkit project ids (as tomAi_listProjects answers them). A project may belong to several products.
  @Field(itemMinLength: 1, unique: true)
  List<String>? projects;
}

/// The GitHub repositories whose reports the quest takes in (issuekit :incoming, :accept; build_tom issues_in_quests.md § 7.1). By default the repositories (the origin of their repos.yaml entries) that hold the projects of the quest's products; add and exclude change that. A repository is taken in by one quest at most (issuekit :validate).
class QuestRecordIssueIntake {
  /// Repositories it takes in besides its products' repositories, <owner>/<repo>.
  @Field(pattern: r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$', unique: true)
  List<String>? add;

  /// Repositories it does not take in, <owner>/<repo>.
  @Field(pattern: r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$', unique: true)
  List<String>? exclude;
}

/// Two files take this schema. (1) _ai/quests/<id>/quest.yaml: a quest's own record - its type and the repositories it works on; the quest's id is its folder's name. A folder quest is its folder: the quests are derived from the folders under _ai/quests/, no list names them. (2) _ai/quest_repos/<id>.quest.yaml: the descriptor of a repo-based quest (repo, multi) - where it is cloned from (url and branch, or the multi-quest repository), written when the quest is created or added and tracked in _ai, so that the next reconcile brings it to every machine, which can then clone the quest. A checkout in _ai/quests/ without a descriptor is an untracked repo quest: the QUEST MANAGEMENT panel flags it and offers to create the descriptor. Root guideline: quests_and_processes.md.
@StoredIn('quests/{quest}/quest.yaml', name: 'own')
@StoredIn('quest_repos/{quest}.quest.yaml', name: 'descriptor')
@When.equals('type', 'repo', then: [Require.present('url')])
@When.equals('type', 'multi', then: [Require.present('repo')])
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.al-the-bear.dev/schemas/ai/quest.schema.json', version: '1')
class QuestRecord {
  /// folder: a folder tracked in _ai. repo: a clone of its own repository (url, branch). multi: a worktree of the bare clone _ai/.quest-repos/<repo name>.git, branch quest/<id>.
  @Field(required: true, values: ['folder', 'repo', 'multi'])
  String type = '';

  /// repo: the repository the quest folder is a clone of.
  @Field(minLength: 1)
  String? url;

  /// repo: the branch checked out.
  @Field(minLength: 1, defaultValue: "main")
  String? branch;

  /// multi: the multi-quest repository the quest is a branch of.
  QuestRecordRepo? repo;

  /// The repositories this quest works on: paths as the root's repos.yaml names them (an entry's `path`, '.' for the root itself), e.g. inhouse/second_wind/enterprise_flutter/tom_agent_container/tom_ai/vscode. Kept by whoever works on the quest; the _ai checks report a path repos.yaml does not have. Empty for a quest without code (an idea, a plan, an external project).
  @Field(pattern: r'^(\.|[A-Za-z0-9_][A-Za-z0-9_./-]*)$', itemMinLength: 1, unique: true)
  List<String>? repositories;

  /// The quest's short key for its issue ids, unique across the workspace's quests (the _ai checks). A new quest gets the initials of its id's _-separated parts in upper case (tom_core: TC), extended by the next character of the last part while the key is taken.
  @Field(pattern: r'^[A-Z][A-Z0-9]{1,5}$')
  String? key;

  /// The quest's products: what has a specification and releases (Tom UAM is the product tom_uam), addressed <product>@<quest> across quests and released as <product>@<version> inside the quest. A product is not a project: a project is a code package (buildkit's project ids). There is no default product: a quest without products is valid.
  List<QuestRecordProduct>? products;

  /// The GitHub repositories whose reports the quest takes in (issuekit :incoming, :accept; build_tom issues_in_quests.md § 7.1). By default the repositories (the origin of their repos.yaml entries) that hold the projects of the quest's products; add and exclude change that. A repository is taken in by one quest at most (issuekit :validate).
  @Field(key: 'issue_intake')
  QuestRecordIssueIntake? issueIntake;
}

/// The header of a quest document: its DocSpec line (`<!-- docspec: <id>/<version> -->` on the first line) and its
/// title (the first `#` heading, an anchor `<!--[id]-->` before it kept apart). Only the header is modelled; the body
/// is the document's own.
@StoredIn('quests/{quest}/{document}.md', format: FileFormat.markdownEntries)
@WriteDiscipline(WriteMode.documentEdit)
class QuestDocumentHeader {
  /// The DocSpecs schema id the document declares, e.g. `idea-blueprint`; absent for a document without a DocSpec line.
  @Field(key: 'docspec_id', pattern: r'^[a-z0-9][a-z0-9_.-]*$')
  String? docspecId;

  /// The schema version the DocSpec line names, e.g. `1.0`.
  @Field(key: 'docspec_version', pattern: r'^[0-9]+(\.[0-9]+)*$')
  String? docspecVersion;

  /// The document's title: its first `#` heading's text.
  @Field(required: true)
  String title = '';

  /// The heading's anchor (`<!--[id]-->` before the title), when it has one.
  @Field(key: 'title_id')
  String? titleId;
}

/// A quest's short description, `short_description.<quest>.md`: its title line `# <name> (`<quest id>`)`, the summary
/// paragraph, and the `**Repositories:**` and `**State:**` lines when it has them.
@StoredIn('quests/{quest}/short_description.{quest}.md', format: FileFormat.markdownEntries)
@WriteDiscipline(WriteMode.documentEdit)
class QuestShortDescription {
  /// The quest's display name.
  @Field(required: true)
  String name = '';

  /// The quest id the title names in backticks.
  @Field(pattern: r'^[a-z0-9][a-z0-9_]*$')
  String? quest;

  /// The first paragraph after the title.
  @Field(required: true, mediaType: 'text/markdown')
  String summary = '';

  /// The repositories the `**Repositories:**` line names, in its order.
  List<String>? repositories;

  /// The text of the `**State:**` line.
  @Field(mediaType: 'text/markdown')
  String? state;
}
