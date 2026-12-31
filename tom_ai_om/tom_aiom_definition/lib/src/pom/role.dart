// The doc comments carry the hand-kept schemas' descriptions word for word (they become the generated schemas'
// descriptions), angle brackets of placeholders such as `<quest>` included; members the hand-kept schemas leave
// undocumented stay undocumented here. The definition's own documentation lints are off in this file.
// ignore_for_file: public_member_api_docs, unintended_html_in_doc_comment

import 'package:tom_om_generator_base/annotations.dart';

/// The tools a prompt run as a role of this type gets.
class RoleTypeTools {
  /// profileDefault: the profile's own tool selection, unchanged. selected: exactly the tools listed in `enabled` (they replace the profile's selection), plus the extension's always-on tools.
  @Field(required: true, values: ['profileDefault', 'selected'])
  String mode = '';

  /// With mode selected: the tool names (tomAi_*). The always-on tools need not be listed.
  @Field(pattern: r'^[A-Za-z0-9_]+$', unique: true)
  List<String>? enabled;
}

/// The configuration of a kind of role. A role names its type in its role-config.yaml; a prompt run as that role gets the type's tools. Edited in the Role Type Editor (@T: Open Role Type Editor).
@StoredIn('role-types/{roleType}/role-type.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/roles/role-type.schema.json', version: '1')
class RoleType {
  /// A display name; default the folder's name.
  String? name;

  /// What kind of role this is.
  String? description;

  /// The tools a prompt run as a role of this type gets.
  @Field(required: true)
  late RoleTypeTools tools;

  /// The guideline choices of the type's roles (a role's own win): an aspect (a folder of _ai/aspect_guidelines/) mapped to a choice's short name, or to `remove` (nothing is sent for that aspect). An aspect without an entry inherits from the levels above (Don't add). Absent: no choices. Several choices are a list: it replaces the levels below's choices, or adds to them when every entry starts with `+` (`[+react]`); a single choice stays a string.
  @Field(keyPattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$')
  @OneOf([
    Shape.string(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$'),
    Shape.listOf(Shape.string(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$'), unique: true),
  ])
  Map<String, Object>? guidelines;
}

/// A role's configuration beside its role.md. Edited in the Role Editor (@T: Open Role Editor).
@StoredIn('roles/{role}/role-config.yaml')
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://tom.ai/schemas/roles/role-config.schema.json', version: '1')
class RoleConfig {
  /// The role type (a folder of _ai/role-types/) whose configuration the role takes, e.g. its tools. Absent: the profile's defaults.
  @Field(pattern: r'^[A-Za-z0-9][A-Za-z0-9_-]*$')
  String? roleType;

  /// The role's guideline choices, over its role type's: an aspect (a folder of _ai/aspect_guidelines/) mapped to a choice's short name, or to `remove` (nothing is sent for that aspect). An aspect without an entry inherits from the levels above (Don't add). Absent: no choices. Several choices are a list: it replaces the levels below's choices, or adds to them when every entry starts with `+` (`[+react]`); a single choice stays a string.
  @Field(keyPattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$')
  @OneOf([
    Shape.string(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$'),
    Shape.listOf(Shape.string(pattern: r'^[^/\s](?:[^/\n\r]*[^/\s])?$'), unique: true),
  ])
  Map<String, Object>? guidelines;
}
