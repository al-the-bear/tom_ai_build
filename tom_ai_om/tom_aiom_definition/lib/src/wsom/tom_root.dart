// The Tom root has no hand-kept schema: the doc comments come from the convention (`_agent_guidelines/
// workspace_layout.md` § 2, § 3) and the readers (tom_aibuild_base `tomRootDefaults`, the extension's
// `readLayoutDefaults` in src/utils/workspaceLayout.ts, the skills' `tom_root` in .claude/skills/_lib/core_lib.sh).
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

/// The marker of a Tom root: the nearest folder at or above a workspace folder whose `.tom/` holds `tom_root.yaml` is the root; without one the workspace folder is standalone and its own root. Its content is optional: a missing key takes the default. It holds no list of workspace folders. `<workspace>/.tom/tom_workspace.yaml` changes the default places for one workspace folder, with the same `defaults:` keys, relative to the workspace folder.
@StoredIn('.tom/tom_root.yaml', base: PathBase.tomRoot, name: 'root')
@StoredIn('{workspaceFolder}/.tom/tom_workspace.yaml', base: PathBase.tomRoot, name: 'workspace')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/yaml/workspace/tom_root.schema.json', version: '1')
class TomRootFile {
  /// Format version of this file: 1 today.
  @Field(minimum: 1, defaultValue: 1)
  int? version;

  /// The default places, relative to the folder that holds `.tom/` (an absolute path is taken as it is).
  TomRootDefaults? defaults;
}

/// The default places of a level; a missing or blank key takes the built-in default.
class TomRootDefaults {
  /// The AI state folder. Default `_ai`.
  @Field(pattern: r'\S', defaultValue: '_ai')
  String? ai;

  /// The guidelines folder. Default `_agent_guidelines`.
  @Field(pattern: r'\S', defaultValue: '_agent_guidelines')
  String? guidelines;

  /// The configuration folder. Default `.tom`.
  @Field(pattern: r'\S', defaultValue: '.tom')
  String? config;
}
