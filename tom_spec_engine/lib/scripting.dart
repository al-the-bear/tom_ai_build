/// The **memory-free door** of the engine: the scripting plane alone, which
/// is the package `tom_spec_engine_scripting`.
///
/// This library re-exports that package unchanged, so an import of
/// `package:tom_spec_engine/scripting.dart` keeps compiling. A host that
/// needs only the scripting plane — the scopes, the scope registry, the spec
/// API, search, and the `doc_*` / `file_*` / `script_*` tools — depends on
/// `tom_spec_engine_scripting` directly instead: a dependency on this package
/// resolves the memory plane's packages (`tom_brain_memory` and through it
/// `tom_core_agentic`) whether or not they are imported. The full surface,
/// memory plane and agent substrate included, is `tom_spec_engine.dart`.
library;

export 'package:tom_spec_engine_scripting/tom_spec_engine_scripting.dart';
