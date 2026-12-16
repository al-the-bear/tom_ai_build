/// The TomSpecs **scripting plane** (`llm_and_d4rt_tools.md` §3 / §5 / §8.1):
/// the D4rt scopes over the live specification document, the scope registry,
/// search over the document, and the `doc_*` / `file_*` / `script_*` tools.
///
/// A host links this package to give an agent — or a person typing a script —
/// a sandboxed D4rt surface over the document it edits. It depends on
/// `tom_d4rt` and `tom_som_dart_runtime` only: no Tom Brain package, nothing
/// that reaches `tom_core_agentic`, no sqlite3 FFI. So a Flutter host on any
/// platform, the browser included, resolves and compiles the scripting plane
/// alone.
///
/// The RAG memory plane (`llm_and_d4rt_tools.md` §9), the `memory` scope, the
/// `mem_*` tools and the agent substrate (`llm_and_d4rt_tools.md` §10 / §11)
/// are `tom_spec_engine`, which depends on this package and re-exports it.
///
/// The exports:
///   * the scope model — [ScriptScope], [ScopeGlobal], [BridgedLibrary],
///     [ScopeError] and the [ScopeRegistry] a run is built from;
///   * the `spec` scope — the [SpecController] port a host supplies, the
///     [SpecApi] a script edits through, the model and search facades;
///   * the `files` scope over the audited [SpecFileFacade];
///   * the memory-free tools — [DocTools], [FileTools], [ScriptTools] and
///     the [FileScriptStore] a script is kept in.
///
/// The D4rt library URIs a script imports keep the engine's names
/// (`package:tom_spec_engine/spec_api.dart`, …): they name the libraries a
/// scope binds inside the interpreter, not this package's files.
/// @docImport 'src/scope/scope.dart';
/// @docImport 'src/scope/scope_registry.dart';
/// @docImport 'src/scope/spec_api.dart';
/// @docImport 'src/scope/spec_controller.dart';
/// @docImport 'src/scope/spec_file_facade.dart';
/// @docImport 'src/tools/doc_tools.dart';
/// @docImport 'src/tools/file_tools.dart';
/// @docImport 'src/tools/script_store.dart';
/// @docImport 'src/tools/script_tools.dart';
library;

export 'src/scope/files_scope.dart';
export 'src/scope/scope.dart';
export 'src/scope/scope_registry.dart';
export 'src/scope/spec_api.dart';
export 'src/scope/spec_controller.dart';
export 'src/scope/spec_file_facade.dart';
export 'src/scope/spec_model_api.dart';
export 'src/scope/spec_scope.dart';
export 'src/scope/spec_search_api.dart';
export 'src/tools/doc_tools.dart';
export 'src/tools/file_tools.dart';
export 'src/tools/script_store.dart';
export 'src/tools/script_tools.dart';
