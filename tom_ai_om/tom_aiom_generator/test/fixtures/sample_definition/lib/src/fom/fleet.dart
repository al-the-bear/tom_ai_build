import 'package:tom_om_generator_base/annotations.dart';

import '../wsom/repository.dart';

/// How a host's shell is started.
enum ShellKind {
  /// Bash.
  bash,

  /// Git Bash on Windows.
  gitbash,
}

/// The fleet file: the machines of a root.
@StoredIn('.tom/fleet.yaml', base: PathBase.tomRoot)
@WriteDiscipline(WriteMode.documentEdit)
@SchemaIdentity('https://example.com/fleet.schema.json', version: '1')
@Targets([LanguageTarget.dart, LanguageTarget.typescript, LanguageTarget.schema])
@Open()
class FleetFile {
  /// The format version.
  @Field(required: true, minimum: 1, maximum: 9)
  int version = 1;

  /// The host that drives fleet runs.
  @Field(pattern: r'^[a-z][a-z0-9]*$')
  String? driver;

  /// Names never published.
  @Field(key: 'private_names', minItems: 1, itemMinLength: 1, itemMaxLength: 8)
  List<String>? privateNames;

  /// The machines.
  @Field(minItems: 1)
  List<FleetHost>? hosts;
}

/// One machine of the fleet.
class FleetHost {
  /// The host's id.
  @Field(required: true, pattern: r'^[a-z][a-z0-9]*$')
  String id = '';

  /// A short alias.
  @Field(minLength: 2, maxLength: 4)
  String? alias;

  /// Its shell.
  ShellKind? shell;

  /// Whether it builds the binaries.
  bool? build;

  /// The platform.
  @Field(values: ['darwin-arm64', 'linux-x64', 'win32-x64'])
  String? platform;

  /// The hosts it reaches, by id.
  @RefersTo(FleetHost)
  @Field(maxItems: 3)
  List<String>? peers;

  /// The repositories cloned on it.
  List<RepositoryRef>? repos;

  /// When it was last seen.
  DateTime? lastSeen;
}
