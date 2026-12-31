// The doc comments carry the hand-kept schema's descriptions word for word (they become the generated schema's
// descriptions), angle brackets of placeholders such as `<workspace>` included. The definition's own
// documentation lints are off in this file.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

/// _ai/workspaces/<workspace>.yaml: the settings of one workspace (the window's root folder) that share an _ai folder with others. Written by the AI Workspace Quests editor (tomAi.editor.aiWorkspaceQuests); read by the extension's quest lists (src/utils/aiWorkspace.ts).
@StoredIn('workspaces/{workspace}.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.al-the-bear.dev/schemas/workspaces/ai-workspace.schema.json', version: '1')
@Open()
class AiWorkspace {
  /// The workspace's quests (folders under _ai/quests/). A quest may be in several workspaces. A quest listed that does not exist is reported, not an error. Without this list, the workspace has the quests recorded for it, else every quest.
  @Field(itemMinLength: 1, unique: true)
  List<String>? quests;
}
