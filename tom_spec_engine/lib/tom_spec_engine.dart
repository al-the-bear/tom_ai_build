/// TomSpecs scripting/engine plane.
///
/// The pure-Dart host behind the TomSpecs editor's D4rt scripting and LLM
/// tooling, specified by
/// `tom_ai/ai_build/tom_specs_model/doc/llm_and_d4rt_tools.md`. The package
/// owns:
///
///   * the `memory` base scope and the generated SOM bridges the `spec` scope
///     registers (`somBridgedLibrary`);
///   * the structural/lexical **search index** + cursor iteration;
///   * the `mem_*` tools;
///   * the **RAG memory**, the **agent substrate** and the per-application
///     **agent context**, all built on the embeddable Tom Brain (profiles /
///     named sessions / named memory).
///
/// The scripting plane — the scope model and registry, the `spec` and
/// `files` scopes, and the `script_*` / `doc_*` / `file_*` tools — is the
/// package `tom_spec_engine_scripting`, which this barrel re-exports. A host
/// that needs only the scripting plane depends on that package and resolves
/// no Tom Brain package.
///
/// It is factored as its own pure-Dart project so it stays reusable headless
/// (CLI, tests), and is linked **in-process** by the Flutter editor.
///
/// This barrel is the **full** surface, memory plane included. The exports:
///   * the scripting plane, `tom_spec_engine_scripting`: the scope model
///     (`ScriptScope` / `ScopeRegistry` / `RunEnvironment` / `ScopeProfile`),
///     the `spec` scope over the `SpecController` port with `SpecApi`, the
///     `files` scope over `SpecFileFacade`, and `ScriptTools` / `DocTools` /
///     `FileTools` (`llm_and_d4rt_tools.md` §4, §5, §7, §8);
///   * package metadata (`engine_meta.dart`);
///   * the **Tom Brain memory façade** (`memory/`) — `SpecMemory` /
///     `MemoryScope` over the embeddable, profile-isolated, in-process memory
///     plane (`llm_and_d4rt_tools.md` §9);
///   * the reusable `tom_som` bridged-library block
///     (`scope/som_library.dart`, `llm_and_d4rt_tools.md` §4);
///   * the **tier-1 structural/lexical index** (`index/`) —
///     `StructuralLexicalIndex`, an inverted BM25 text index + structural
///     facets built directly from the object model (`SpecNodeProjection`s),
///     with zero model calls and incremental per-section refresh, backing the
///     `llm_and_d4rt_tools.md` §6 search facility (`llm_and_d4rt_tools.md`
///     §9.2);
///   * the **section-level RAG store** (`memory/`) — the pure `SpecRagGraph`
///     builder (section nodes + tree/`@MapsTo`/`@DetailedIn` edges from a
///     document's projections, zero I/O / zero model calls) plus
///     `SpecDocumentMemory.indexDocument` / `recallSections` / `edgesFrom`,
///     which persist that graph as `Concept` nodes + `part_of` / `mentions`
///     edges into the document's profile-isolated Tom Brain named memory and
///     recall it back, all in-process (`llm_and_d4rt_tools.md` §9.1);
///   * the **fused two-tier recall** (`memory/`) — `SpecRecall.recall`, which
///     combines the tier-1 lexical (BM25) + symbolic (facet) modes with the
///     tier-2 vector mode and an optional GraphWalk via weighted Reciprocal
///     Rank Fusion + MMR, degrading gracefully to tier 1 while tier 2 warms;
///     plus `SpecDocumentMemory.indexChangedSections`, the incremental
///     embed-changed-only refresh (content-addressed nodes, forget-on-update /
///     forget-on-remove) that feeds it (`llm_and_d4rt_tools.md` §9.2 / §9.3);
///   * the **`memory` base scope** (`scope/`) — `MemoryApi` (the read-only
///     recall facade over `SpecRecall`) + its D4rt bridge, and the
///     `memoryScope()` factory that injects a single recall-bound `memory`
///     global and grants no permission, so a sandboxed script can recall but
///     has no mutation path at all (`llm_and_d4rt_tools.md` §4 / §9);
///   * the **memory tools** (`tools/`) — `MemoryTools`, the engine logic
///     behind the `mem_*` MCP tools of `llm_and_d4rt_tools.md` §8.2:
///     `mem_recall` over the fused `SpecRecall` with an optional per-mode
///     filter, `mem_refresh` over an injected re-index callback. Every
///     result is a typed value with a compact `toJson`;
///   * the **agent substrate** (`agent/`) — the `llm_and_d4rt_tools.md` §10
///     pluggable [AgentSubstrate] (`AgentTask` / `AgentRunResult`) and its
///     **mode (a)** implementation `DirectAgentSubstrate`: a headless procedure
///     host that drives the **complex agent procedure**
///     (`AgentProcedure.searchRecallEditVerify`, a D4rt script over the
///     `llm_and_d4rt_tools.md` §8 tools) through a search → recall → edit →
///     verify loop. The procedure reaches the toolsets through one bridged
///     `agent` global (`AgentToolsApi`, the `agent` scope), so every edit lands
///     in the one change log and every step returns compact JSON
///     (`llm_and_d4rt_tools.md` §10);
///   * **mode (b)** (`agent/`) — `BrainAgentSubstrate`, the
///     **Agent-SDK-through-`tom_brain`** substrate: it drives the *same*
///     procedure through the *same* host (`runAgentProcedure`, now shared with
///     mode (a)) but wraps each run in a Tom Brain **session envelope**
///     (`BrainSessionEnvelope`) — a profile (application) + named session
///     (phase/task) + named memory (document) addressed by a `MemoryScope`,
///     recording the run into that named memory. `buildAgentSubstrate` +
///     `AgentSubstrateMode` are the selector the application uses to pick a mode
///     behind the one `AgentSubstrate` interface — **mode (b) is the default**
///     (`defaultAgentSubstrateMode`); mode (a) is opt-in for the
///     lightest single-application use; the headless
///     `RecordingBrainEnvelope` keeps the "same loop test" host-independent
///     while the live `tom_brain_memory`-backed envelope is wired in the editor
///     (`llm_and_d4rt_tools.md` §10).
///   * the **per-application AgentContext** (`agent/`) — the
///     `llm_and_d4rt_tools.md` §11 [AgentContext] (`{guidelines doc, tool set,
///     scope profile}`) realised as a Tom Brain profile (`application` →
///     profile, `guidelinesName` → prompt, `toolset` → [AgentToolGroup]s,
///     `scopeProfile` → enabled base scopes) with a named session per
///     phase/task and a named memory per document via
///     [AgentContext.memoryScope]. The **toolset ⊆ scopes** invariant is
///     enforced at construction; [AgentContext.brainSubstrate] bridges to mode
///     (b); [docSpecsAgentContext] is the reference application (all four tool
///     groups + the three base scopes); and [AgentContextRegistry] is the
///     application switch — one `context(name)` call swaps guidelines + tools +
///     scopes + memory together (`llm_and_d4rt_tools.md` §11).
/// @docImport 'src/agent/agent_context.dart';
/// @docImport 'src/agent/agent_substrate.dart';
library;

export 'package:tom_spec_engine_scripting/tom_spec_engine_scripting.dart';
export 'src/agent/agent_context.dart';
export 'src/agent/agent_procedure.dart';
export 'src/agent/agent_procedure_host.dart';
export 'src/agent/agent_scope.dart';
export 'src/agent/agent_substrate.dart';
export 'src/agent/agent_substrate_factory.dart';
export 'src/agent/agent_tools_api.dart';
export 'src/agent/brain_agent_substrate.dart';
export 'src/agent/brain_session_envelope.dart';
export 'src/agent/conversational_substrate.dart';
export 'src/agent/direct_agent_substrate.dart';
export 'src/agent/spec_brain_envelope.dart';
export 'src/engine_meta.dart';
export 'src/memory/incremental_indexer.dart';
export 'src/memory/provider_embedder.dart';
export 'src/memory/spec_memory.dart';
export 'src/memory/spec_rag_graph.dart';
export 'src/memory/spec_recall.dart';
export 'src/index/structural_lexical_index.dart';
export 'src/scope/memory_api.dart';
export 'src/scope/memory_scope.dart';
export 'src/scope/som_library.dart';
export 'src/tools/memory_tools.dart';
