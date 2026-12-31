// The doc comments carry the hand-kept schemas' descriptions word for word (they become the generated schemas'
// descriptions), angle brackets of placeholders such as `<type>` included; members the hand-kept schemas leave
// undocumented stay undocumented here. The definition's own documentation lints are off in this file.
// Three concepts beside `aspect.dart`'s AspectGuideline: the package types, the workspace level's settings and the
// aspect definition before format version 10.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

/// The package types of `_ai/aspect_guidelines/package_types/package_types.yaml`: per type (a language such as `dart`, a standard nature buildkit detects such as `flutter` or `dart_console`, or a custom nature a package declares under `natures:` in its `buildkit.yaml`) its language, its label and the aspect choices it makes for a todo that names a package of the type (the package-types level). The type's own guideline text is `<type>.md` beside this file.
@StoredIn('aspect_guidelines/package_types/package_types.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/aspect-guidelines/package-types.schema.json', version: '1')
@MapRoot()
class PackageTypesFile {
  /// Type name → its settings (or null: the type with no settings of its own).
  @Field(keyPattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$')
  Map<String, PackageType?> types = {};
}

// The value of one type (undocumented in the hand-kept schema).
class PackageType {
  /// The language the type belongs to (the Package guidelines tab groups by it), e.g. `dart`.
  @Field(minLength: 1)
  String? language;

  /// The type's label, the heading of its text in the prompt. Default: the type.
  @Field(minLength: 1)
  String? label;

  /// Aspect → a choice, a list of choices (all with `+` to add) or `remove`, in the level format. Several types of one todo give their union.
  @AnyOf([Shape.string(minLength: 1), Shape.listOf(Shape.string(minLength: 1), minItems: 1)])
  Map<String, Object>? aspects;
}

/// The settings of the aspect guidelines' workspace level beside workspace_aspects.md, in the Tom root or a workspace folder. The workspace level sits between each aspect's default and the quest default; a nearer workspace folder's entry overrides the root's per aspect. The choices themselves are the `@<path>` lines of workspace_aspects.md.
@StoredIn('workspace_aspects.yaml', base: PathBase.tomRoot, name: 'root')
@StoredIn('{workspaceFolder}/workspace_aspects.yaml', base: PathBase.tomRoot, name: 'workspaceFolder')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/aspect-guidelines/workspace-aspects.schema.json', version: '1')
class WorkspaceAspects {
  /// The aspects (folders of _ai/aspect_guidelines/) this workspace sends nothing for: Remove on the workspace level. It wins over a choice of the same aspect in workspace_aspects.md beside it.
  @Field(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$', unique: true)
  List<String>? remove;

  /// The aspects whose choices in workspace_aspects.md beside it are added to those of the levels below (the aspect's default, a farther workspace folder's), instead of replacing them.
  @Field(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$', unique: true)
  List<String>? add;
}

/// One section of the aspect guidelines: `_ai/aspect_guidelines/<section>/section.yaml`, beside one `<option>.md` per option (the file name without `.md` is the option's short name, its content the text sent). A prompt gets each section's effective option: the lowest level choosing one wins (section default < quest default < window < run < role type < role < item < todo); `remove` on a level sends nothing for the section. This is the format before version 10, kept for the migration: the file is now `aspect.yaml` with `choices:` (aspect-guideline.schema.json).
@StoredIn('aspect_guidelines/{aspect}/section.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/aspect-guidelines/aspect-guideline-section.schema.json', version: '1')
class AspectGuidelineSection {
  /// The section's name, e.g. `Answer mode`.
  @Field(required: true, minLength: 1)
  String name = '';

  /// A short label for the selection's hover help, e.g. `Answer`. Default: the name.
  @Field(minLength: 1)
  String? label;

  /// Where the chosen option's text goes: one segment of the system prompt (`system`, the default), or before the prompt text (`user`). Copilot has no system prompt: there both go before the prompt text.
  @Field(values: ['system', 'user'], defaultValue: 'system')
  String? placement;

  /// The option chosen when no level chooses one (one of the section's option names). Absent: nothing is sent for the section unless a level chooses.
  @Field(key: 'default', pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$', notConst: 'remove')
  String? defaultValue;

  /// The options' order, by short name; each needs its `<name>.md`. Option files not listed follow by name. `remove` is no option name: it is the levels' Remove.
  @Field(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$', unique: true, notConst: 'remove')
  List<String>? options;
}
