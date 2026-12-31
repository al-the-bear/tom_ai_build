// The doc comments carry the hand-kept schemas' descriptions word for word (they become the generated schemas'
// descriptions), angle brackets of placeholders such as `<quest>` included; members the hand-kept schemas leave
// undocumented stay undocumented here. The definition's own documentation lints are off in this file.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

/// A choice with its condition and / or its short description.
class AspectGuidelineChoice {
  @Field(required: true, pattern: r'^[^/\s+](?:[^/\n\r]*[^/\s])?$', notConst: 'remove')
  String name = '';

  /// A template expression (as in ${{ … }}) over the chat variables, the placeholders and the prompt facts prompt.transport, prompt.kind, prompt.todo, prompt.role, prompt.roleType, prompt.run, prompt.process, prompt.quest, prompt.workspace, prompt.night, prompt.stage (todo, group-member, group-start, group-end): the choice is sent only while it holds, whichever level chose it; nothing steps in for it otherwise.
  @Field(minLength: 1)
  String? when;

  /// A short description of the choice, shown in the pickers' hover help and in tomAi_getAspectGuidelines `settable`.
  @Field(minLength: 1)
  String? description;
}

/// One aspect of the aspect guidelines: `_ai/aspect_guidelines/<aspect>/aspect.yaml`, beside one `<choice>.md` per choice (the file name without `.md` is the choice's short name, its content the text sent). A prompt gets each aspect's effective choice: the lowest level choosing one wins (aspect default < quest default < window < run < role type < role < item < todo); `remove` on a level sends nothing for the aspect. Before format version 10 the file was `section.yaml` with `options:` (aspect-guideline-section.schema.json); the `_ai` format migration renames both.
@StoredIn('aspect_guidelines/{aspect}/aspect.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/aspect-guidelines/aspect-guideline.schema.json', version: '1')
class AspectGuideline {
  /// The aspect's name, e.g. `Answer mode`.
  @Field(required: true, minLength: 1)
  String name = '';

  /// A short label for the selection's hover help, e.g. `Answer`. Default: the name.
  @Field(minLength: 1)
  String? label;

  /// Where the chosen choice's text goes: one segment of the system prompt (`system`, the default), or before the prompt text (`user`). Copilot has no system prompt: there both go before the prompt text.
  @Field(values: ['system', 'user'], defaultValue: "system")
  String? placement;

  /// The choice taken when no level chooses one (one of the aspect's choice names). Absent: nothing is sent for the aspect unless a level chooses.
  @Field(key: 'default', pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$', notConst: 'remove')
  String? defaultValue;

  /// The choices' order, by short name, or as {name, when} with the choice's condition; each needs its `<name>.md` (own text or guideline file). Choice files not listed follow by name. `remove` is no choice name: it is the levels' Remove; a name does not start with `+` (it marks an added choice).
  @Field(unique: true)
  @OneOf([Shape.string(pattern: r'^[^/\s+](?:[^/\n\r]*[^/\s])?$', notConst: 'remove'), AspectGuidelineChoice])
  List<Object>? choices;

  /// Its place among the aspects in the prompt, lowest first. Absent: after the aspects that have one, each group by id.
  double? order;

  /// While this expression holds the aspect sends nothing, whatever a level chose (e.g. prompt.transport == "direct").
  @Field(key: 'remove_when', minLength: 1)
  String? removeWhen;

  /// A language aspect (`dart`, `js_ts`, `d4rt`): for a prompt whose todo names packages (`scope.projects`) it is sent only when one of the packages' types chooses it (`_ai/aspect_guidelines/package_types/package_types.yaml`, `aspects:`); its default and the quest's, window's or run's choice are ignored then. A prompt without packages resolves it as any other aspect.
  @Field(key: 'package_bound', defaultValue: false)
  bool? packageBound;

  /// An aspect the extension sets from the state of the run (`branches`, `agent_role`, `leases`): no level may choose it (the tools, the pickers and the process validator refuse it), its choices are fixed and only their texts are edited. Shown on the Aspect Guidelines editor's System aspects tab.
  @Field(key: 'extension_set', defaultValue: false)
  bool? extensionSet;
}
