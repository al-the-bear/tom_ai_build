/// D4rt scripting over the TomSpecs SOM.
///
/// Two surfaces, one for each way a script reads a specification:
///
/// - **The check API** ([ChecksApi], reached by a script as the `specSet`
///   global under [checksApiLibrary]): the narrow, fast surface a project's
///   scripted check runs on — the items of a class across the document set,
///   their form fields and texts with inline marks accepted, the registries as
///   sets, pattern matching and the finding a check reports. The heavy work is
///   native; a script is a short loop.
/// - **The SOM runtime bridges** ([TomSomRuntimeBridge]): the generated D4rt
///   bridges of `package:tom_som_dart_runtime`, the escape hatch for a script
///   that needs what the check API does not offer.
///
/// [registerChecksApi] registers the check API on an interpreter. The bridges
/// are generated from `buildkit.yaml`; README.md § The bridges says how and
/// when to regenerate them.
library;

export 'som_dartscript.b.dart' show TomSomRuntimeBridge;
export 'src/checks_api.dart';
