# TomSpecs Engine API Reference: Index

The public API of `tom_spec_engine`, one summary per module. The scripting
plane — the `SpecController` port, the `spec` and `files` scopes, the
registry and the `script_*` / `doc_*` / `file_*` tools — is
`tom_spec_engine_scripting`'s, summarised in
[its own index](../../../tom_spec_engine_scripting/doc/api/api_summary_index.md);
both barrels here re-export it. Which barrel
exposes what is the first thing to settle — see
[scripting.md § Choosing which barrel](../scripting.md#choosing-which-barrel-to-import).

| Module | Summary | Covers | Behind |
| --- | --- | --- | --- |
| `scope` | [api_summary_scope.md](api_summary_scope.md) | The `memory` scope's `MemoryApi`, the SOM bridged library with the generated bridges `SomV0Bridge` and `TomSomBridge`, and the package metadata constants | full barrel only |
| `tools` | [api_summary_tools.md](api_summary_tools.md) | `MemoryTools` and its result values | full barrel only |
| `index` | [api_summary_index_module.md](api_summary_index_module.md) | `StructuralLexicalIndex`, `IndexQuery`, `IndexHit` | both barrels |
| `memory` | [api_summary_memory.md](api_summary_memory.md) | `SpecRecall`, `SpecMemory`, `SpecRagGraph`, the incremental indexer and the embedder | full barrel only |
| `agent` | [api_summary_agent.md](api_summary_agent.md) | The agent substrates, the per-application context and the procedure host | full barrel only |

For task-oriented guides rather than reference tables, see the
[documentation index](../index.md).
