# TomSpecs Editor — Specification

**Quest:** tom_specs
**Status:** Complete design specification — the single source for the TomSpecs Editor. Model-driven document editing over the path-keyed document of `tom_som_dart_runtime`, Claude Code integration through the Anthropic Agent SDK over the VS Code bridge, projection-root semantics with a pure-projection invariant, and a buildkit-driven cross-platform build.
**Scope:** A full, Tom Forge–based specification editor with Claude Code integration through the Anthropic Agent SDK, whose document editor is a package of its own (`tom_specs_document_editor`, §4.5, §23) that Webwork uses too.

> This document specifies the **TomSpecs Editor**, the specification-authoring app at `tom_ai/modules_forge/tom_specs_editor`. It is a separate application from `tom_ai/ai_build/tom_specs_reviewer`, the object-model structure reviewer, which has its own specification (`tom_specs_reviewer_specification.md`). The editor carries its own **rendering** of the structure tree and review feature, styled to the Forge shell, over the model *readers* and *display semantics* it shares with the reviewer (requirement *Q1*, §4.4).
>
> The **document editor** itself is not part of the application: it is the package `tom_specs_document_editor` (DE1), with no Forge shell in it, which this application hosts in its DocSpecs, CodeSpecs and Implementation applications and Webwork hosts in its Documents and Review areas (as Webwork's own specification of those areas states). It is the **full TomSpecs editor**: the review notation (DE3), searches (DE6), collapsing (DE7), reading views (DE8) and links (DE9) are the package's, specified in §23, so both hosts get the same editor.

---

## 1. Goals & Intent

Build a desktop editor for authoring, reviewing, and AI-assisting the production of TomSpecs documents. The editor is driven by the **object model** (`tom_specs_model`), not free-form markdown. A Claude Code agent navigates and edits the specification through a focused tool surface, never needing to read the whole document; every agent change is logged and reviewable.

Objectives (with the originating requirement letters):

1. Tom Forge **shell** with **three apps** — *DocSpecs Specification*, *CodeSpecs Specification*, *Implementation* (only the first functional in phase 1) (*p*).
2. **Claude Code** via the Anthropic Agent SDK over the VS Code bridge; SDK owns history/memory (*a, d, h*).
3. **Chat / prompt-queue / prompt-trail** mirroring the VS Code extension's **Anthropic** panel only (*e.4, f, g*).
4. **Custom editors** for queue, queue templates, profiles, prompt templates, chat variables, timed requests — each with an **"open raw file"** button (*a, i, s*).
5. **Comprehensive settings** exposing the Agent SDK `Options` surface (*b-of-v1*, now §7).
6. **Navigation + mutation tools** giving the model three views (max model structure, actual instance structure, actual content) and the ability to edit freely (*c*).
7. **Full undo/redo** wired into the Forge undo protocol (*b*).
8. **Agent change log** with a three-way review per change (*Q5*).
9. **Generic markdown display widget** in every field label/content (*j*); inline **Flutter-layout fields** via `tom_d4rt_flutter` (*k*); embedded **Dart editor** via `tom_dart_editor` (*l*).
10. **Compact tree**: all sections shown, empty ones collapsed to clickable chips; list add/remove buttons (*d*).
11. **`*.tomspecs.yaml`** save (object model + review, two-pass) and **Markdown import/export** with a parse-rejection protocol and per-/multi-/global-document options (*n, o, Q9, Q10*).
12. **DocSpecs schema generator** from the object model (*Q8*).
13. **Cross-platform build script** (Linux/Windows/macOS) that builds the app from scratch (*Q6*).
14. **The document editor as a package of its own**, `tom_specs_document_editor`, free of the Forge shell and running on desktop, web, iOS and Android, shared by this application and Webwork; the **full TomSpecs editor** in it: every review feature on the YAML form, text search and search by section type and model class, collapsing, reading views that look like the MD Browser, and links with back and forward (DE1–DE10, §4.5, §23).

**No JavaScript placeholders** in this editor (*c*). Non-goals phase 1: own history/memory (SDK-owned, *h*); CodeSpecs/Implementation content; `tom_flutter_ui` migration (phase 2, *l*).

---

## 2. Decision Register

This register is **normative, not a record of past deliberation**. Its ids are
cited inline throughout the body — `(N12)`, `(Q9)`, `(IO2)` and some fifty
others — so it is the referent table those citations resolve against: remove it
and the body stops being readable. Each row states, in the present tense, what
the design *is* and the constraint it answers to. A history-phrasing sweep
(`index.md`, *Documents state the current design only*) must not flag it.

| # | Decision |
| --- | --- |
| Q1 | The editor is its own project, `tom_ai/modules_forge/tom_specs_editor`, separate from `tom_specs_reviewer`. The tree renderer + review feature are **rendered separately** in each app and styled to their host; the model readers and the *display semantics* of the annotations are shared through `tom_som_dart_runtime`, and a shared fixture guards the two renderings against drift (§4.4). |
| Q2 | Shared agent code → **`tom_core_agentic`** (`tom_ai/core_extension/tom_core_agentic`, exists, v1.5.0). |
| Q3 | Placeholder engine ported/reimplemented in Dart — reuse `tom_core_agentic`'s `PlaceholderResolver`; **no JS** (`${{…}}` expression evaluator left unwired). |
| Q4 | Assume a running VS Code CLI server. Port configurable; **scan 19900–19909 on startup**, show each live server's workspace, let user pick. Tests assume `19900`. |
| Q5 | Agent may change the document freely; every change is logged; each is reviewable in a **three-way view** (last-saved section content · this edit · current content). |
| Q6 | Bundle a generated `spec_model.json`; provide a **build script** that performs every step to build the app from scratch on Linux/Windows/macOS. |
| Q7 | Store the document **in the object model**, serialize on save. Undo = keep initial load + one snapshot per change, **max ~50**, discard oldest. |
| Q8 | Add a **DocSpecs schema generator** (none exists yet); bundle generated schemas in-app and write to the workspace schema location. |
| Q9 | A spec is **one document** with multiple entry points (document roots). **Solution Blueprint** is the top nav option; the other roots follow a separator, alphabetical. Import/export dialog offers **single / multiple / global** document selection. |
| Q10 | YAML reflects object model **plus** review info, restoring full UI state; serialize in **two passes** (document, then review) as two top-level entries; deserialize symmetrically. |
| a | Custom editors with raw-file open button (modelled on the VS Code editors). |
| b | Full undo/redo via Forge protocol. |
| c | No JavaScript placeholders. |
| d | Compact, variable-height tree; empty sections/fields as clickable chips; list add/remove buttons. |

### Connection, undo, layout & build decisions

| # | Decision |
| --- | --- |
| C1 | Workspace-identify handshake is available in the VS Code API — the scanner uses it to label each live port. |
| C2 | On a lost/changed server: show an informational popup and **retry 3× (after 10 s, 30 s, 60 s)**, keeping any running prompt/queue alive. If still gone or now a *different* workspace, show a modal telling the user what to do and **confirm** before failing — never auto-interrupt a running prompt; only fail if the user chooses to. |
| A1 | The agent `cwd` is the **specification's own folder** (which may hold subfolder assets like images shown in the document). |
| A2 | **Per-specification SDK session id**, refreshed automatically on "message id mismatch / invalid session" errors. |
| T1 | Everything is text *eventually*; diffs use the section's **YAML fragment** with **block (multi-line) scalars**, so line breaks survive 1:1. |
| T2 | Undo works **per agent turn and per individual change**. |
| M1 | Picking a pane in the 3-way merge **creates a new undo entry**; for now the user can only **pick one of the three panes** (no field-level merge). |
| M2 | The **change log resets on save**; ordinary undo still works after save. |
| U1 | Snapshots **share unchanged leaf objects** (structural sharing) → cheap full snapshots; a snapshot is taken **whenever an input field changes and there were changes**. |
| U2 | Agent changes are undoable via the **change log**; the user may edit the document freely at any time (accepting possible LLM confusion). |
| P1 | The **quest = workspace name**; placeholders resolve from that workspace's `_ai/` folder. SDK-owned concepts (e.g. memory) are simply unused. |
| P2 | A **single capability level** for now. |
| E1 | Editor files all live under the **Forge process's workspace folder** (which contains the specification): the spec YAML plus configuration / UI-state files. |
| E2 | The document editor has **no raw-file view** (it edits the object model); only the **configuration files** can be opened as raw files. |
| D2 | Chip click = **inline expand**. |
| D3 | The **section-ID path root→leaf is globally unique**; list items carry `-1`, `-2` index suffixes, so the full path stays unique. |
| D4 | **Empty = "no value"**. |
| D5 | **Review-state badges sit next to section headlines**; **empty-node chips render below**, under the section content (or under the last existing subsection). |
| V1 | All roots share a **single object tree**. |
| V2 | Add **one new top-level root class that points to all 14 document roots**, so the entire spec is a single object model/tree with one true root (resolves the root-local-data concern: everything hangs off the one tree). |
| IO1 | Import is always a **full overwrite** (of the whole document or the sub-document's covered part); approve-style merge is a possible *later* feature. |
| IO2 | Round-trip formatting preserved by using **multi-line YAML scalars for ALL keys** (eases diff/merge of small text changes too). |
| S1 | **One global schema plus one per projection root** (13 derived today). |
| S2 | Schema **version counts up (1, 2, …) when the object model changes**; aim to keep it backwards compatible. |
| B1 | Dart-editor **summaries are pre-generated and embedded** in the app. |
| B2 | Stamp a **model version**; introduce a **`buildkit.yaml` versioner** in the model project, bumped on official builds. |
| D1 | Reusable agent/chat views go in a new **`tom_forge_agentic`** project so all agent-inclusive tools share them. |

### Reconnect, serialization, projection-root & provider decisions

| # | Decision |
| --- | --- |
| N1 | On transport failure there is no way to hold the socket open; instead, **after reconnect re-send the interrupted prompt with an editable prefix** ("this was interrupted due to a technical error"). The prefix text is an editable template. |
| N2 | **No bridge/API key is involved.** The **VS Code workspace and the document workspace may and will differ** — that's expected. There is **no third root**; just those two. |
| N3 | A result is treated as a **session error** (→ refresh the session id) when its error text **contains `session`, `message`, or `msg`** (case-insensitive). Matched against `error_during_execution`/`is_error` results and thrown bridge errors (§7.2). |
| N4 | The YAML save is **human-readable**; the document can be read directly in YAML form because every key is a block scalar. |
| N5 | **Modify `tom_specs_model`** as needed to give the editor simple immutable/copy-on-write handling for snapshotting — implement whatever shape is cleanest for the editor. |
| N6 | **After a document save**, only entries in the **editor undo queue** can be undone (these can include edits that were earlier in the now-cleared change log); the change log itself is empty. |
| N7 | The generic provider abstraction is `tom_llm`'s (`LlmProvider`, `LlmRequest`, the `LlmEvent` union), re-exported by **`tom_core_agentic`**, whose `agent_sdk.dart` holds the one Agent SDK provider (`AgentSdkSessionProvider`, with `AgentSdkResumeStrategy`/`AgentSdkResumeStore` for continuing a conversation); `tom_core_agentic` depends on `tom_vscode_scripting_api`. The HTTP/stub providers (`OllamaLlmProvider`, `OpenAiPassthroughProvider`, `StubLlmProvider`) stay in `tom_brain_substrate` and consume the abstraction from `tom_core_agentic`. **`tom_forge_agentic` holds UI only** (§4.3). |
| N8 | Use the **`buildkit` tool's `:versioner`** command, configured via a **`buildkit.yaml`** in the model project; buildkit drives **all** build steps (§17). |
| N9 | The new top-level class is the **canonical tree root**, **not a document node of its own** (no `@SectionId`, not an extra document sibling). Serialization must emit the document **once** — the projection roots must **not** produce duplicate copies of the shared SBP content (§14, §15.1). |
| N10 | The **interrupted-prompt re-send prefix** is a **field on the Anthropic profile**, edited in the profile editor. When copying profiles from the VS Code extension, set it to a **reasonable default** ("This was interrupted due to a technical error."). |
| N11 | Serialization via **`toYaml` methods on the model**. The **global root's `toYaml` writes only the Solution Blueprint content** (the native `*.tomspecs.yaml`). Each other root also has a `toYaml`, used **only when writing that root's individual file**. **Before** writing an individual root, the global root runs a **connect pass** binding the projection root's (possibly-null) references to the live SBP sections — connecting *before write* (not after read) avoids keeping copies in sync and always binds to whatever is currently in SBP. |
| N12 | The connection is the existing **`@MapsTo` / `@DetailedIn`** links. A **null section is null in the SBP target too** (one shared tree — no divergence). This is only ever a question at the root level; the underlying **invariant** is that **a projection root contains no content that is not also in the Solution Blueprint** — this **must be validated** (added to the `tom_specs_model_rules.md` §10.2 validator). |
| N13 | `tom_core_agentic` (with the provider abstraction + `tom_vscode_scripting_api` dep) is published and consumed by `tom_brain_*`. The abstraction has **exactly one home** — no copy lives under `tom_brain_*`; the HTTP providers re-export it from `tom_core_agentic`, so no `tom_assistant` consumer pins a `tom_brain` provider class. |

### Document editor package, review, search & reading decisions

| # | Decision |
| --- | --- |
| DE1 | The document editor is the package **`tom_specs_document_editor`**, in the `tom_forge` repository (`tom_ai/modules_forge/tom_specs_document_editor`), BSD-3. It depends on `tom_som_dart_runtime`, `tom_spec_engine_scripting` (the scripting plane without the memory plane, so its resolution holds no `tom_core_agentic`, `tom_brain_*` or `tom_agentic_ui`), `tom_md_browser_editor`, `tom_dart_editor` with `tom_dart_analysis`, `tom_editors_shared`, `tom_forge_core` through its `tom_forge_undo.dart` door only, `tom_file_system`, `tom_core_kernel_base` and Flutter, and draws its own widgets on the host's Material theme. It does **not** depend on the typed facade `tom_som_dart_v0`, `tom_forge_shared_ui`, `tom_forge_ui`, `tom_forge_shell`, `tom_forge_agentic`, the terminal or Forge's editors. It builds for desktop, web, iOS and Android (§4.5). |
| DE2 | Two hosts use the same package: **`tom_specs_editor`**'s DocSpecs, CodeSpecs and Implementation applications, and **Webwork**'s Documents and Review areas, as Webwork's own specification of those areas states. The package names neither host; what a host adds — its shell, panels, agent, undo bridge and saving — is the host's (§4.5). |
| DE3 | **Every review feature is read and written through `tom_som_dart_runtime` on the YAML form**: questions with options, answers and proposed answers, comments, inline marks with attribution, tracked changes and their decisions through `SpecReviewAnnotations`, team rounds and consolidation through `mergeReviews`. The package parses no review notation of its own, so it and every other runtime user agree on what a document holds (§23.2). |
| DE4 | **Track changes is on while reviewing and off for authoring**, with a per-document switch, as Webwork's specification decides for the MD Browser component; a tracked edit is written with `SpecReviewAnnotations.setMarked` under the reviewer's member id (§23.2). |
| DE5 | A **team round** runs on the review folder the runtime defines (SOM §11.9.9 *The review folder*): the package shows a returned copy and the merged document, and decides conflicts and marks through the runtime; creating a round and moving copies are the host's (§23.3). |
| DE6 | **Search** is the runtime's `SpecQueryEngine`: text (substring or pattern, case-insensitive on request) over values and headlines, by **section type** (section id, exact or prefix), by **model class**, and by kind and empty state, combinable. Results are a list the editor steps through; each hit opens and reveals its section (§23.4). |
| DE7 | **Collapsing** is per section, per level (*collapse to level n*) and whole (all, none). The collapsed state is UI state, kept with the document's other review/UI state (Q10) and restored on open (§23.4). |
| DE8 | **Reading views** look like the MD Browser: the document rendered as its rendition, the review notation rendered natively by `tom_md_browser_editor`, with options to hide empty sections, the review annotations, and the secondary kinds of `tomspecs :spec-readable` (provenance, trace, editorial, aside) through the runtime's `SpecStripOptions`. A reading view changes what is shown, never the document (§23.5). |
| DE9 | **Links:** a link to a place inside the specification (a section id, a document path, an anchor of the rendition) opens in the same editor, with **back and forward** as in the MD Browser; a link to an external Markdown document opens in the **MD Browser component** (`tom_md_browser_editor`); any other link goes to the host to open (§23.6). |
| DE10 | The package offers the **navigation contract of Webwork's Review area** — *reveal* an item, report the *reading position*, report *changed* — so a host computes its outline and review-item list from the document through the runtime, never from the editor's widgets (§23.7). |

---

## 3. Source Material (verified facts the design builds on)

### 3.1 Tom Forge shell (`tom_ai/modules_forge/tom_forge_ui`, `tom_forge_core`, `tom_forge_app`)

- Facade `ForgeShellApi`; default impl `DefaultShellApi.withDefaultsAndFileSystem(...)` (`tom_forge_ui/lib/src/defaults/default_shell_api.dart`).
- `ForgeModule` (`…/shell/forge_module.dart`) contributes `editors` (`ForgeEditor`), `views` (`ForgeView`), `actions`, `shortcuts`, `applications`, `configPanels`. Lifecycle `activate(shell)`/`deactivate()`. Registration explicit & total via `DefaultModuleRegistry.register` — the hook for our custom module set (*m*).
- Multi-app: `ForgeApplication(title, icon, layout: ApplicationLayout(...), workspaceFolder?)`; launcher swaps active app. Layout regions: `leftPanel/rightPanel/bottomPanel/middlePanels` (up to 4 middle splits); `ForgePanelLocation{left,right,bottom,middle}`; runtime control `shell.layout.openPanel/closePanel/togglePanel/openFile/openEditor/splitMiddlePanel`.
- `ForgeEditor` is URI-routable (`canHandle(uri)`/`canHandleContent`), `getContent()`, `saveState()/restoreState()`, `isDirty`/`markClean`. `ForgeConfigPanel` lives in the Settings dialog only.

### 3.2 Forge undo/redo protocol (requirement *b*)

- `ForgeTextContext` (`tom_forge_ui/lib/src/components/forge_component.dart`): `bool isDirty`, `bool canUndo`, `bool canRedo`, `Stream<ForgeTextContext> onContextChanged`.
- `ShellEditorIntegration` (`…/integrations/shell_editor_integration.dart`): editor calls `registerAction(StandardEditingActions.undoActionId, handler, isEnabled: …)` and `…redoActionId`; the shell routes global **Cmd/Ctrl+Z / Cmd/Ctrl+Shift+Z** to the focused editor's handlers.
- Shell-level history `DefaultUndoManager` (`tom_forge_core/lib/src/defaults/default_undo_manager.dart`): `push(UndoEntry(undo, redo, label))`, `beginUndoGroup/endUndoGroup` → `CompositeUndoEntry`. It holds shell actions only; no editor pushes into it, and `Edit > Undo/Redo` run the active editor's `forge.edit.undo/redo`.
- Editors implement **local** history (e.g. `tom_md_editor`'s `UndoHistory<MdEditOperation>`, maxDepth 100) and expose it through the contract. Dirty = current-content ≠ last-saved-content (computed).
- **Our binding:** snapshot-based local stack (Q7), exposed via `ShellEditorIntegration.registerAction`. Agent edits use `beginUndoGroup`/`endUndoGroup` so one agent *turn* is one undo step (see §10).

### 3.3 Claude Code via the bridge (`tom_vscode_scripting_api`, `tom_vscode_bridge`, extension `agent-sdk-bridge.ts`)

- JSON-RPC 2.0 over TCP loopback, 4-byte BE length framing; CLI integration server ports **19900–19909** (one per VS Code window). Dart client `VSCodeBridgeClient.connect(host, port)`.
- `AgentSdkClient.query({required String prompt, Options? options}) → Stream<SdkMessage>`; bridge `agentSdk.queryVce` relays `agentSdk.chunk`; typed messages `SdkAssistantMessage/UserMessage/ResultMessage/SystemMessage/PartialAssistantMessage`.
- API key owned by the extension. Session/history owned by the SDK (`resume/sessionId/resumeSessionAt/forkSession/persistSession/continueSession`).
- Custom tools: `SdkMcpTool(name, description, inputSchema, handler)` in `McpSdkServerConfig` under `Options.mcpServers`; calls arrive via reverse RPC (`agentSdk.toolCall` → `AgentSdkToolRegistry`). Built-in CC tools via `ToolsClaudeCodePreset` + `allowedTools/disallowedTools`.
- Full `Options` surface for the settings screen — see §7.1.

### 3.4 Anthropic chat panel to mirror (`tom_ai/vscode/tom_vscode_extension`)

- Send: `AnthropicHandler.sendMessage()`; we use the **Agent SDK** leaf only. Queue: `PromptQueueManager` with `QueuedPrompt/QueuedPrePrompt/QueuedFollowUpPrompt` (statuses `pending/sending/sent/error`, repeat counts, pre-prompts, follow-ups); YAML `_ai/queue/*.entry.queue.yaml` + queue-settings. Trail: pairs (`requestId`, ts, sequence) under `_ai/trail/anthropic/{quest}/` + summary `.prompts.md`/`.answers.md`. Repeated prompts: `ReminderTemplate` + `TimedRequest`. Templates: `anthropic.userMessageTemplates`; queue templates per transport. Profiles: full field set at `anthropic.profiles`. Chat variables: built-ins + `custom.*`, per-window YAML. Placeholders: `${name}`, `${{js}}`, `{{name}}` alias; file-injection tokens + namespaces; capability levels.

### 3.5 VS Code custom editors to replicate (requirement *a*)

Seven webview editors, all reloading from disk and all exposing an **"open raw file"** affordance via `openPanelFile(type)` / `showFile` / `showTemplateFile` (`tom_vscode_extension/src/utils/panelYamlStore.ts`, handlers under `src/handlers/*Editor-handler.ts`):

| Editor | Backs onto | Notable controls | Raw-file button |
| --- | --- | --- | --- |
| Prompt Queue (`tomAi.editor.promptQueue`) | `_ai/queue/*.entry.queue.yaml` (one per entry) | list+detail; prompt, pre/follow-ups, reminder, transport; add/remove/move | `showFile`/`showEntryFile` |
| Queue Templates (`…queueTemplates`) | `<name>.template.queue.yaml` | shared entry editor; add/copy/rename/delete/save/queue | `showTemplateFile` |
| Reusable Prompts (`…reusablePrompts`) | scoped `*.prompt.md` | scope/subscope/file picker; md edit+preview | open `.prompt.md` |
| Global Templates (`…globalTemplates`) | `sendToChatConfig.json` | category dropdown; per-category fields; add/copy/rename/delete/save; placeholder help | *(none — config JSON)* |
| Chat Variables (`…chatVariables`) | `_ai/local/{ws}.chatvars.yaml` | key/value table + change log; project picker | `showFile` |
| Timed Requests (`…timedRequests`) | `{ws}.timed.yaml` | schedule (interval/scheduled), enabled, reminder | `showFile` |
| Context & Settings (`…contextSettings`) | composite | accordion: variables + quest/role + reminders | indirect |

### 3.6 Shared agent layer — `tom_core_agentic` (requirement *Q2*)

- `tom_ai/core_extension/tom_core_agentic/`, pkg `tom_core_agentic` **v1.8.0**, "Generic building blocks for agentic systems". It **already depends on `tom_vscode_scripting_api` (`>=1.1.0`)** for the bridge provider implementation, alongside `tom_basics`, `yaml`, `yaml_edit`, `crypto`, `path`.
- **The generic provider/model API is `tom_llm`'s, re-exported here.** The **`LlmProvider`** contract (`String get id`; `Stream<LlmEvent> run(LlmRequest)`, with `complete` derived from it) comes from `tom_llm`; `tom_core_agentic`'s `agent_sdk.dart` holds the Agent SDK provider **`AgentSdkSessionProvider`** (over the VS Code CLI server or a standalone Node server, on `tom_vscode_scripting_api`'s Agent SDK client), with **`AgentSdkResumeStrategy`** + **`AgentSdkResumeStore`** for continuing a conversation across requests. `promptSha256` is defined here (`lib/src/prompt_sha256.dart`).
- The HTTP/stub providers — `OllamaLlmProvider`, `OpenAiPassthroughProvider`, `StubLlmProvider` — remain in **`tom_brain_substrate`** (they extend a local `HttpLlmProviderBase`); `tom_brain_run` builds its Agent SDK provider from `tom_core_agentic`'s `AgentSdkSessionProvider`, so there is one source of truth (§4.3).
- Also reusable: **`PlaceholderResolver`** (forms `${name}`, `${name?}`, `${{ expr }}`, `${env:NAME}`; recursive; strict/lenient; async/sync; pluggable `PlaceholderExpressions`), `PlaceholderStack`, `PlaceholderError`; `YamlConfigReader`; `TtlCache`, `TokenBucket`, `Deadline`, `AsyncShutdownCoordinator`; `mcp_auth/BearerAuthContract`; `ToolCallTextParser`; `DedupById`, `TextPreview`. Cooperative cancellation (`TomCancellationToken`) and the AST-preserving config writer (`TomYamlConfigWriter`) are `tom_basics`' (`package:tom_basics/utilities.dart`).
- `tom_forge_agentic` adds only the Flutter **UI** on top of these models/providers; the raw Agent-SDK transport stays in `tom_vscode_scripting_api`.

### 3.7 Spec object model & document format (`tom_ai/ai_build`)

- `tom_specs_core` annotations; `tom_specs_model` 14 roots — the `D00SolutionBlueprint` master, the 12 Phase 3 documents (`D01`…`D12`), and `D13CodeSpecsProjection`, the Phase 4 code-generation projection. **Crucial semantics:** the 12 Phase 3 roots are `@Document(basedOn:[SolutionBlueprint])` and aggregate **the same** SBP classes via typed fields with `@MapsTo`/`@DetailedIn`; `D13` is a projection by the same rule but reaches its subtrees directly, driven by `@CodeSpecKind` rather than `@DetailedIn` (its `@CodeSpecsProjection()` marker exempts it from the `tom_specs_model_rules.md` §10.2 detail-count check only). So a spec's single source of truth is the **SolutionBlueprint instance**; the other roots are **projections** over it (this underpins Q9 — see §14).
- `spec_model.json` (`ModelJsonExporter`, `tomspecs :model-json`): `{generatedAt, classCount, rootCount, roots[], classes{}}`; `SpecClass{name,sectionId,doc,help,mapsTo,detailedIn,fields[]}`; `SpecField.kind ∈ {list,form,section,content,enum,complex,scalar}` with kind metadata.
- DocSpecs (`tom_doc_specs`): `<!-- docspec: id/version -->`; schema YAML `{id}-{version}.docspecs-schema.yaml` (`section-types`{prefix,counts,pattern-check,format,text-required,allowed-tags,validation-prompt,required-fields}, `form-types`); runtime `DocSpecsFactory`→`SpecDoc` (`getSection/getSpecSectionType/getSectionsByTag/isValid`), `SpecSection{type,tags,format,fields,text,sections}`. Content joins to model by **section ID**.
- `tom_specs_reviewer`: `SpecModel.fromJson` over the asset; `spec_tree.dart`; `ReviewStore` (per-path YAML).

### 3.8 Generated Dart SOM API (`tom_som_dart_v0` over `tom_som_dart_runtime`)

The SOM language API generator emits a **typed Dart facade** over the object model, and the editor consumes it as the strongly-typed access layer for spec documents.

- **`tom_som_dart_runtime`** (pkg `tom_som_dart_runtime`, hand-written, versioned independently) is the **generic, unversioned runtime**: `SomNode` / `SomList` / `SomScalar` (`src/som_facade.dart`) plus the version-compatibility surface — `checkSomModelVersion`, `somEditabilityFor`, `SomEditability`, `SomVersionException`. All generated facades depend on it, and it is **shared across model majors** (not duplicated per version).
- **`tom_som_dart_v0`** (pkg `tom_som_dart_v0`, `publish_to: none`, generated `lib/tom_som_dart_v0.dart`) is the **typed facade for model major 0**: **3989** classes, each `extends SomNode`, mirroring the 14 roots (`D00SolutionBlueprint` … `D13CodeSpecsProjection`). That is **not** one class per model class: it is one per model class the documents reach (the 1254 in the meta, less the container root `DocSpecsProject`, which is a tree root rather than a document) **plus one per form section** — 2736 of those, since a form's fields are addressed through a class of their own. Typed access reads/writes through the runtime, so it stays a thin, validated projection of the underlying document tree rather than a second copy of state. See `tom_som_dart_v0/example/a_typed_access.dart` (`D00SolutionBlueprint(doc)` over a live document).
- **Model version stamp:** the generated facade carries `modelVersion` (currently `'1.0'`); `checkSomModelVersion` / `SomEditability` decide whether a document loaded at a given stamp is fully editable, read-only, or rejected. The editor bundles the stamp with `spec_model.json` (§17 B2) so a built app reports exactly which model it was generated against.
- **Parallel major versions (`_v0`, `_v1`, …).** Each incompatible model major ships as a **separately-named package** — `tom_som_dart_v0`, and later `tom_som_dart_v1`, `tom_som_dart_v2`. Because the package *names* differ, their class symbols never collide, so **multiple majors can be depended on and used side-by-side in the same app with no conflict**. This is deliberate: it lets the editor open, compare, and migrate documents authored against different model majors simultaneously — a capability the project will need as the model evolves. The single shared `tom_som_dart_runtime` underpins all of them. **Today only `_v0` exists**; the parallel-version story is a designed-in property, not yet exercised.

---

## 4. Architecture

### 4.1 Project placement & shared code (Q1, Q2)

- **App:** `tom_ai/modules_forge/tom_specs_editor` (new Flutter Forge app).
- **Document editor:** the package `tom_ai/modules_forge/tom_specs_document_editor` (DE1), hosted by this app and by Webwork (§4.5).
- **Generic model/provider API + placeholder engine + agent models:** `tom_core_agentic` (extended — see §4.3).
- **Agent-SDK transport:** `tom_vscode_scripting_api` (existing `AgentSdkClient`/`VSCodeBridgeClient`/`VSCodeBridgeAgentSdkTransport`).
- **Reusable agent/chat *UI* → new `tom_ai/modules_forge/tom_forge_agentic`** (D1, N7). This project holds **UI only** — chat composer, prompt queue, prompt trail, agent settings, navigation/mutation tool surface, change-log + three-way review — so every agent/chat-enabled Forge tool renders an identical experience. **All non-UI logic (provider API, models, placeholder engine) lives in `tom_core_agentic`.** `tom_specs_editor` depends on both; the spec-specific document/structure modules stay in `tom_specs_editor`.

### 4.3 Generic provider/model API (N7)

The Agent SDK is wired behind a **generic provider abstraction**, not consumed directly by the UI — so the same chat/queue/trail UI can run on any agent backend (Agent-SDK-via-bridge being one implementation).

- **The abstraction is `tom_llm`'s, re-exported by `tom_core_agentic`** (v2.0.0). `tom_llm` owns the **`LlmProvider`** contract (`String get id`; `Stream<LlmEvent> run(LlmRequest)`, `complete` derived from it) with its request and event models; `tom_core_agentic`'s `agent_sdk.dart` owns the Agent SDK provider **`AgentSdkSessionProvider`** (on `tom_vscode_scripting_api`'s Agent SDK client) and the resume types **`AgentSdkResumeStrategy`** + **`AgentSdkResumeStore`**. `promptSha256` is defined here.
- **The HTTP/stub providers stay in `tom_brain_substrate`.** `OllamaLlmProvider`, `OpenAiPassthroughProvider`, and `StubLlmProvider` extend a local `HttpLlmProviderBase` and remain in `tom_brain_substrate`; `tom_brain_run` builds its Agent SDK provider from `tom_core_agentic`, so there is a single source of truth for the abstraction and the provider.
- **Layering:**
  - `tom_core_agentic` — provider/model API + the Agent-SDK/bridge provider impl, placeholder engine, prompt-queue/trail/profile models (no Flutter).
  - `tom_forge_agentic` — Flutter UI over those models/providers (no transport specifics).
  - `tom_specs_editor` — spec-specific modules + the bundled model/schema assets.
  - `tom_brain_substrate`/`tom_brain_run` — consume `tom_core_agentic` for the abstraction; add only the HTTP provider impls.

### 4.2 Module set (custom, not Forge defaults)

| Module | Type | Responsibility |
| --- | --- | --- |
| `SpecsShellModule` | bootstrap | Registers the 3 `ForgeApplication`s; app switching; common layout skeleton. |
| `SpecDocumentModule` | editor | Hosts the `tom_specs_document_editor` package (§4.5) as a `ForgeEditor` (Col 1): opens `*.tomspecs.yaml`; bridges the package's undo to the Forge protocol (§10), its edit actions and the authorization grade; feeds the agent change log. The compact tree, md/d4rt/dart fields, review, search and reading views are the package's. |
| `SpecStructureModule` | editor/view | Structure browser + structural review, rendered for the Forge shell over the shared readers and display semantics (Q1, §4.4). |
| `AgentChatModule` | views+service | **From `tom_forge_agentic`.** Chat composer (bottom), queue (Col 2), trail (Col 3); Agent-SDK client; mirrors Anthropic panel. |
| `AgentToolsModule` | service | **From `tom_forge_agentic`** (host registers spec-specific tools). Navigation + mutation `SdkMcpTool`s; feeds the change log + three-way review. |
| `SpecsConfigModule` | editors+configPanels | Custom editors (queue, templates, profiles, variables, timed, agent settings) with raw-file buttons; basic prefs as `ForgeConfigPanel`. Agent-generic editors reuse `tom_forge_agentic` widgets. |
| `MarkdownFieldModule` | widget lib | Generic markdown display widget (reuses `MdPreviewPanel`) + field renderers. |
| `RawFileModule` | editor | Plain YAML/Markdown text `ForgeEditor` opened by the "open raw file" buttons. |

### 4.4 Structure tree — shared with the reviewer, rendered separately (Q1)

`SpecStructureModule` and `tom_specs_reviewer` draw the same class graph, one in
the dark Forge shell and one on a light standalone canvas. The boundary between
them is drawn at **meaning versus paint**:

| Layer | Home | Shared? |
| --- | --- | --- |
| Readers — `SpecModel`, `SpecRoot`, `SpecClass`, `SpecField`, `FormFieldSpec`, `SpecFieldKind` | `tom_som_dart_runtime` (re-exported by `src/structure/spec_model.dart`) | yes |
| Display semantics — `SpecChip`, `SpecChipRole`, `SpecRowExtras`, the chip descriptor functions, `kRenderedAnnotations`, the structural-path segments | `tom_som_dart_runtime/src/spec_annotation_display.dart` | yes |
| Rendering — `src/structure/spec_tree.dart`, the palette, the per-row affordances | this project | no |

**The two surfaces may not disagree about what a marker *means*; they may
disagree about what it *looks like*.** Whether `cs?` is suppressed on a
follow-up-tagged node, whether a closed choice reports coverage, whether a
`@SectionIdPattern` is a fallback for a section id — these are statements about
the model, and one app answering them differently would make the same tree say
two different things. Colour is the opposite: a value that reads as "attention"
on a light canvas is illegible on the Forge shell's dark one. So chips name a
`SpecChipRole` and each app maps roles to its own palette.

The renderings stay **separate** rather than merging into a shared Flutter
widget package. `tom_som_dart_runtime` is pure Dart and cannot host widgets, so
convergence would need a new package — and what it would hold is two trees whose
hosts (a four-region Forge layout versus a standalone `MaterialApp`) and per-row
affordances (authoring actions versus the reviewer's `ReviewControls`) differ at
every row. That widget would be a parameter list of differences rather than
shared behaviour. What is genuinely common is the semantics, and that is what is
extracted.

**The divergence guard.** Separate renderings would otherwise drift silently, so
`tom_som_dart_runtime/spec_display_fixture.dart` carries a class graph
exercising **every** annotation in `kRenderedAnnotations`, plus
`expectedShowcaseChipLabels`, which computes the labels the shared descriptors
produce for it. Both apps render that fixture in
`test/structure_annotation_rendering_test.dart` and assert every label reaches
the screen. A new annotation therefore passes three gates — `kRenderedAnnotations`,
the fixture, then **both** trees — and a rendering added to one tree alone fails
the other app's test rather than accumulating unnoticed.

### 4.5 The document editor package (DE1, DE2)

The model-driven document editor is not part of the Forge application. It is
the package **`tom_specs_document_editor`**, which this application and Webwork
both host, so the TomSpecs editor a business reviewer meets in Webwork on a
phone is the one a specification author uses in Forge on the desktop.

| | |
| --- | --- |
| Name and place | `tom_specs_document_editor`, `tom_ai/modules_forge/tom_specs_document_editor` (the `tom_forge` repository), BSD-3 |
| Depends on | `tom_som_dart_runtime` (the document store, the model classes, validation, the review notation, search, merge, stripping), `tom_spec_engine_scripting` (the scripting plane alone; never `tom_spec_engine`, whose memory plane resolves `tom_core_agentic`), `tom_md_browser_editor` (rendered Markdown and the review notation, §23.5) with `tom_core_kernel_base` (the text scope it is constructed under), `tom_dart_editor` and `tom_dart_analysis` (code-typed fields, §13), `tom_editors_shared` (the typing pause and the undo-ownership marker, §10), `tom_forge_core` through its platform-neutral `tom_forge_undo.dart` door only (the undo stack, §10), `tom_file_system` (reading and writing a document and its review state), the bundled `spec_model.json`, Flutter |
| Does not depend on | `tom_som_dart_v0` (edits go through the path-keyed runtime document), `tom_forge_shared_ui` (the package draws on the host's Material theme), `tom_forge_ui`, `tom_forge_shell`, `tom_forge_agentic`, `tom_core_agentic`, the terminal, Forge's editors, a webview |
| Runs on | desktop, web, iOS, Android |
| Hosts | `tom_specs_editor` (DocSpecs, CodeSpecs, Implementation); Webwork's Documents and Review areas |

**Markdown through the MD Browser component.** The package renders labels,
values and reading views through `tom_md_browser_editor` (§13, §23.5), not
through `tom_md_editor`: `tom_md_editor` depends on `tom_forge_core` and so
would bring Forge's shell into the package, and the MD Browser component
renders the review notation natively, which the reading views need.
`tom_md_editor` itself is unchanged and stays with the Forge application's
own file editors, as Webwork's specification decides.

**What the package holds.** The document controller (`SpecDocumentController`,
with the storage-path fold of §14 and the undo stack of §10), the compact tree
and its field editors (§13), the root navigator (§14), the YAML codec and the
Markdown import/export (§15), and the full editor of §23: review, search,
collapsing, reading views, links and the navigation contract. Its texts come
from Tom Core's text resources and its interactive elements are declared for
authorization, as every component's are; while a host sets it read-only, the
document takes no edit and only its marks stay decidable, as Webwork's specification of read-only documents decides.

**What stays in the Forge application.** The shell module and the three
`ForgeApplication`s with their layout (§5); the agent: chat, queue, trail,
tools, change log and three-way review (§7–§11, from `tom_forge_agentic`); the
connection to the VS Code server (§6); the custom configuration editors and the
raw-file editor (§12); the structure browser (§4.4); the DocSpecs schema
generator (§16) and the build (§17). `SpecDocumentModule` wraps the package's
editor in a `ForgeEditor` and is the only place that knows both: it bridges the
package's undo stack to the shell's undo protocol (§10), its actions to the
editor-action protocol, the user's authorization grade to the package's
read-only switch, and the agent's §8 tools to the package's controller.

**What Webwork adds.** Its own shell and right panel, its saving through the
file session, and the Review areas' outline and item list computed through the
runtime (DE10). Webwork has no agent in the document editor in wave 1b1.

**The boundary is the package's API, not a fork.** Nothing of the document
editor is copied into a host. A feature either belongs to the package — then
both hosts have it — or to one host's shell around it.

---

## 5. Layout (requirement *e*)

DocSpecs app `ApplicationLayout`:

- **Left panel** — compact **icon rail** opening custom editors into the middle area; optional second tab = document/section explorer with the **root navigator** (§14).
- **Middle panels** (3 splits): **(1) Document** `SpecDocumentEditor` (the `tom_specs_document_editor` package's editor in a `ForgeEditor`, §4.5); **(2) Prompt/Todo Queue** `PromptQueueView`; **(3) Prompt Trail** `PromptTrailView`.
- **Bottom panel** — **Chat composer** `ChatComposerView` (profile picker, placeholder-aware input, send/queue, streaming output).
- **Right panel** (optional) — context tools: validation, outline, **agent change log** (§9), navigation-tool call log.

CodeSpecs/Implementation apps reuse the skeleton with an empty document editor.

---

## 6. Connection & Bridge (requirement *Q4*)

- On startup, `AgentChatModule` **scans ports 19900–19909** on the configured host (default `127.0.0.1`). For each responsive CLI server it issues the **workspace-identify** handshake (available in the VS Code API — C1) to learn the **workspace folder** it serves, and presents a picker: *port · workspace · status*. The user selects one; the choice persists per spec.
- Tests assume a single server on **19900**.
- Settings allow pinning host+port (skip scan) and a manual reconnect.

### 6.1 Reconnect protocol (C2)

When the bound server stops responding, the transport itself is gone — there is **no way to hold the live socket / in-flight exchange open** (N1). We therefore preserve the *user's intent*, not the connection, and re-issue on reconnect.

1. Show a **non-blocking informational popup** ("lost connection to VS Code server, retrying…").
2. **Retry 3 times** with back-off: after **10 s**, **30 s**, **60 s**.
3. **Same workspace comes back** → reconnect silently, dismiss the popup. The prompt that was interrupted is **re-sent automatically**, prefixed with the active **profile's `interruptRetryPrefix` field** (N10) — default *"This was interrupted due to a technical error."*, edited in the profile editor (§12). The SDK **session is resumed** (or refreshed per §7.2 if the session is no longer valid).
4. **Still gone after the 3 retries** → show a **modal** telling the user what to do; the user's prompt is preserved (re-sendable). Fail (abort) **only if the user explicitly chooses to**.
5. **A server returns on the port but serves a *different* workspace** → show a **confirmation notification**; only bind to it (and then re-send per step 3) if the user confirms.

---

## 7. Agent Integration & Settings (requirements *b-of-v1*, *d*, *h*)

### 7.1 Exposable Agent SDK `Options` (settings surface)

| Group | Fields |
| --- | --- |
| Model/prompt | `model`, `fallbackModel`, `systemPrompt` (text/list/preset) |
| Tools/MCP | `tools` (list or CC preset), `allowedTools`, `disallowedTools`, `mcpServers` |
| Permissions | `permissionMode`, `planModeInstructions`, `allowDangerouslySkipPermissions`, `permissionPromptToolName` |
| Cost/turns | `maxTurns`, `maxBudgetUsd`, `taskBudget.total` |
| Reasoning | `thinking` (adaptive/enabled{budgetTokens}/disabled), `effort` (low/medium/high/xhigh/max) |
| Workspace | `cwd`, `additionalDirectories`, `settingSources`, `settings`, `managedSettings` |
| Session | `resume`, `sessionId`, `resumeSessionAt`, `forkSession`, `persistSession`, `continueSession` |
| Streaming/output | `includePartialMessages`, `outputFormat.schema` |
| Extensibility | `skills`, `agents`, `plugins`, `betas`, `env`, `extraArgs`, `debug`, `debugFile` |
| Connection (ours) | bridge host, bridge port (scan/pin) |

Bridge-managed (not shown): `abortController`, `executable*`, `pathToClaudeCodeExecutable`, callback-bearing `canUseTool/hooks/onElicitation/onStderr`.

### 7.2 Send pipeline

`Options` are assembled from the active **profile** (§11.4) + global **agent settings** + the **navigation/mutation MCP tools** (§8) as one `McpSdkServerConfig` + the **built-in CC preset** with allow/deny lists (*d*). `query(prompt, options)` streams to the chat composer; pairs append to the trail (§11.3); mutations append to the change log (§9).

- **Two distinct workspace roots, no key (A1, N2):** there are exactly **two** relevant roots and they **may and will differ** — (1) the **document/spec folder** (the agent `cwd`; placeholder resolution; holds subfolder assets like images) and (2) the **picked VS Code window's workspace** (supplies only the bridge *transport*). **No bridge/API key is involved** at this layer, and there is **no third root**.
- **Session (A2, N3):** a **per-specification SDK session id** is held in a sidecar (kept out of `document:`). It is **auto-refreshed** on session errors. Since the SDK has **no dedicated "invalid session" subtype** (`SdkResultMessage.subtype ∈ {success, error_max_turns, error_during_execution}` + `is_error`), the rule is simple: any error result (or thrown bridge error) whose **error text contains `session`, `message`, or `msg`** (case-insensitive) is treated as a **session error** → drop the stored session id and start a fresh session on the next `query`.

### 7.3 Per-application AgentContext (D4rt scripting, tools, guidelines)

Each Forge **application** (DocSpecs / CodeSpecs / Implementation) owns an **AgentContext = `{llm_guidelines_specification.md`, tool set, D4rt scope profile`}`**. **Selecting the application** swaps all three: which `llm_guidelines_specification.md` briefs the agent (role + scripting guide, [`llm_and_d4rt_tools.md`](llm_and_d4rt_tools.md) §11), which §8 tools are registered, and which D4rt scripting **scopes** (`spec`/`files`/`memory`) are available. The DocSpecs app enables all three scopes; the other apps define their own profiles later. The scripting **engine plane** (D4rt host + scope registry + file facade + search index + RAG memory) is detailed in the linked spec; see §21 for the placement/unblock note.

---

## 8. Navigation & Mutation Tools (requirement *c*)

Registered by `AgentToolsModule` as in-process `SdkMcpTool`s; compact JSON results.

**Layer A — Maximum structure (object model)** from `SpecModel`:
`model_list_documents()`, `model_get_section(id|class)`, `model_children(id)`, `model_search(query)` — schema only.

**Layer B — Actual instance structure** from the live document:
`doc_outline(rootId?, depth?)`, `doc_section_meta(id)` — ids/types/cardinality/counts, no body.

**Layer C — Actual content** from the live document:
`doc_get_content(id)`, `doc_get_form_field(id, field)`.

**Mutation** (agent edits freely, *Q5*): `doc_set_content(id, value)`, `doc_set_form_field(id, field, value)`, `doc_add_list_item(listId)`, `doc_remove_list_item(id)`, `doc_set_review(path, …)`.

All mutations go through the **same document controller** the UI uses, are **undoable** (§10), and emit a **change-log entry** (§9). Keys are the **globally-unique section-ID path** (D3): Layer-A by class/section-id; B/C by section-id path; list items disambiguated by **`-1`, `-2` index suffixes** on the path.

- **Diff representation (T1):** every section is text *eventually*; the change log and three-way review use the section's **YAML fragment** as the diff unit, written with **block (multi-line) scalars** so line breaks match the document exactly. This applies uniformly to `content`, `form`, `list`, and `complex` — each mutation captures the before/after YAML fragment of the affected node.
- **Granularity (T2):** undo is possible **per individual change** (one mutation tool call = one change entry = one undoable snapshot) **and per agent turn** (a turn is an undo group wrapping its changes — §10). The user can step back either way.

**Extended tool surface (D4rt scripting, search, memory, files).** [`llm_and_d4rt_tools.md`](llm_and_d4rt_tools.md) adds the in-process `tom_spec_engine` scripting plane, all routed through the **same controller** (so the change log stays the single source — §9). The surface is organised into three D4rt **scopes** binding **five globals**, each reached through its own import, selected by the active application's **AgentContext** (§7.3):

- **`spec` scope** — the only scope binding more than one global, all three over the same live `SpecDocumentController`:
  - `package:tom_spec_engine/spec_api.dart` → `spec`, the **eight-method `SpecApi`** (`content`/`setContent`/`formField`/`setFormField`/`listItems`/`addListItem`/`removeListItem`/`addChild`), so scripted edits are **identical to tool edits** (one change log, undoable). `addChild` is **meta-model-validated** and throws on an illegal child.
  - `package:tom_spec_engine/spec_model_api.dart` → `model`, the read-only `SpecModelApi` reflection surface (`reflect`/`resolves`/`kindOf`/`classOf`/`sectionId`/`mapsTo`/`detailedIn`/`headline`/`allowedChildren`/`annotations`), reading the same meta-model as `doc_reflect`.
  - `package:tom_spec_engine/spec_search_api.dart` → `search`, the read-only `SpecSearchApi` (`grep`/`query`) returning an edit-stable `SpecSearchCursor` (`next`/`take`/`toList`/`count`), over the same query engine as `doc_search`.
- **`files` scope** (`package:tom_spec_engine/spec_files.dart`) — one global `files`, the `SpecFileFacade`: read anywhere, write only under the `agent/scratchpad` whitelist (out-of-whitelist writes throw).
- **`memory` scope** (`package:tom_spec_engine/memory.dart`) — one global `memory`: `recall(query, {k})` / `recallPaths(query, {k})`, read-only RAG recall over the embedding-free structural/lexical index (tier-1) fused with `vec0` vectors as they warm (§9).

**`model` and `search` are host-provided.** `specScope()` takes lazy model/query-engine providers and omits the global whose provider returns `null`, so a `script_validate` issued before the document's model has loaded sees only `spec`; `script_run` awaits the load, so a **run** always sees all three. `SpecScriptRunner` supplies both providers.

**Both surfaces carry search and reflection.** In-script they are `search` / `model`; as MCP tools they are `doc_search` / `doc_search_iterate` / `doc_reflect` / `doc_add_node` over the live document, and `model_search` / `model_get_section` / `model_children` over the Layer-A object model. The in-script and tool forms read the same engine and the same meta-model, so they agree by construction — the choice is one answer versus a loop. `script_author` / `script_validate` / `script_run` / `script_list` / `script_get` and `mem_recall` / `mem_refresh` ship alongside them; scripts run through the editor's in-process `SpecScriptRunner` (`AgentToolsModule.scriptRunner`). The one shipped-but-unbound piece is the typed `tom_som_dart_v0` facade — available as the reusable `somBridgedLibrary()` block, not registered by `specScope()` (see `llm_guidelines_specification.md` §10).

---

## 9. Agent Change Log & Three-Way Review (requirement *Q5*)

- Every mutation tool call appends a `ChangeEntry { id, sectionId, kind, beforeThisEdit, afterThisEdit, baseAtLastSave, timestamp, turnId, toolCallId }`.
- The right-panel **Change Log** lists entries (newest first), grouped by agent turn, with section id + summary.
- Opening an entry shows a **three-pane review**: **(1)** section content at **last save** (`baseAtLastSave`), **(2)** **this edit** (before→after for the specific change), **(3)** **current** content (may include later edits). This is an inspection/merge view, not a blocking gate — the agent edits land immediately.
- **Pick-a-pane resolution (M1):** the review is a **choice of one pane**, not a field-level merge — the user picks pane 1, 2, or 3 as the section's new value. Applying a pick **creates a new undo entry** (it is an ordinary edit, fully undoable).
- `baseAtLastSave` is captured at load and refreshed on every save.
- **Log lifecycle (M2, N6):** the **change log resets on save** — once the document is saved the accumulated agent changes are cleared (the saved state becomes the new base). After a save the **only** way to undo is the **editor undo queue** (the snapshot stack, §10) — which may still contain edits that *were* described by the now-cleared change log. The log therefore does **not** persist across saves and is not part of the serialized `review:` pass.

---

## 10. Undo / Redo (requirements *b*, *Q7*)

- **Model (U1, N5):** snapshot-based with **structural sharing** — each snapshot shares all **unchanged leaf objects** with its predecessor, so a snapshot is a cheap full picture that is trivial to restore. To make this clean, **`tom_specs_model` is modified** to give the editor simple **immutable / copy-on-write** handling (whatever shape is cleanest for the editor; the model project owns the change). A snapshot is taken **whenever an input field changes *and* there were actual changes** (no-op edits don't snapshot). Keep the **initial loaded** document plus snapshots, capped at **~50** (configurable); discard the oldest beyond the cap (initial load is always retained as the floor).
- **Forge wiring:** the document editor registers `undo`/`redo` handlers via `ShellEditorIntegration.registerAction(StandardEditingActions.undo/redoActionId, …)` and exposes `canUndo/canRedo/isDirty` through `ForgeTextContext`; calls `notifyTextEdit(label)` per user edit. **Agent turns** are wrapped in `beginUndoGroup/endUndoGroup` so a multi-edit turn is a single undo step (while individual changes remain inspectable via the change log — §9).
- **Agent edits & free user editing (U2):** agent changes are undoable **via the change log** (§9); ordinary user edits are undoable via the snapshot stack. The **user may edit the document in any way at any time** — including during an in-flight agent turn — accepting that concurrent human edits can confuse the LLM's view of the document.
- **Embedded code fields:** a Dart code field (§13 l) keeps no history of its own. Its editor runs in the Dart editor's external history mode over the document's history: typing is written to the document at once and becomes **one snapshot per gesture** — ended by the typing pause, a caret move, the end of a word, a blur, typing in another field, any other edit, undo, redo or save. The field's undo and redo are the document's, so a field edit and a headline edit undo in the order they were made.
- **Dirty:** computed as current ≠ last-saved; undoing back to the saved snapshot clears dirty.

---

## 11. Chat, Queue, Trail & Placeholders (requirements *f*, *g*, *c*)

Faithful re-implementation of the **Anthropic** panel models (§3.4), Agent-SDK transport only.

### 11.1 Chat composer (bottom)

Profile picker, placeholder-aware multiline input, "Send now"/"Add to queue", streaming output with tool-call/result blocks.

### 11.2 Prompt/todo queue (Col 2)

`QueuedPrompt`/`QueuedPrePrompt`/`QueuedFollowUpPrompt`, statuses, repeats, pre-prompts, follow-ups; YAML persistence; send-next/reorder/retry; timed/repeated prompts (`TimedRequest`+`ReminderTemplate`).

### 11.3 Prompt trail (Col 3)

Request/answer **pairs** from SDK exchanges; summary markdown + raw per-round files mirroring `_ai/trail/anthropic/{quest}/`; click → full body.

### 11.4 Profiles / templates / queue templates / chat variables

All four data models first-class (§3.4), persisted as YAML in the spec workspace. The **profile** model gains one editor-specific field beyond the VS Code set: **`interruptRetryPrefix`** (N10) — the prefix prepended to an auto-resent interrupted prompt (§6.1); seeded to a reasonable default when profiles are copied from the VS Code extension.

### 11.5 Placeholder engine (port, no JS — *c*, *Q3*)

- Reuse `tom_core_agentic`'s `PlaceholderResolver` for `${name}`, `${name?}`, `${env:NAME}` and the `{{name}}` alias. **`${{ expr }}` is disabled** — no `PlaceholderExpressions` evaluator is wired (resolver runs in sync/lenient mode); encountering `${{…}}` yields a clear "expressions unsupported" error rather than executing JS.
- **Resolution context (P1):** the **quest = workspace name**; placeholders resolve against **that workspace's `_ai/` folder** (the workspace containing the document). This covers most existing placeholders — file-injection (`${guidelines-*}`, `${role-*}`, `${quest-*}`, `${file-*}`) and `date/time/quest/role/chat/file`. SDK-owned concepts that the Agent SDK manages itself — notably **`${memory}`** — are simply **not used** here. Editor/git/vscode namespaces remain out of scope unless reachable via the bridge.
- **File-injection folder resolution** (mirrors `tom_vscode_extension`'s `variableResolver.ts` `resolveFileInjectionKey`), with the editor's `_ai/`-relative base:

| Prefix | Resolves to | Fallback |
| --- | --- | --- |
| `${guidelines-<name>}` | `<workspace>/_agent_guidelines/<name>.md` | `<workspace>/_guidelines/<name>.md` |
| `${role-<name>}` | `<workspace>/_ai/roles/<name>.md` | `<workspace>/_ai/roles/<name>/role.md` |
| `${quest-<type>}` | first `<workspace>/_ai/quests/<quest>/<type>.<quest>.*` | — |
| `${file-<relpath>}` | `<relpath>` relative to the **`_ai/` folder** | — |

  `<name>` for guidelines may already carry `.md` (no double extension); `${guidelines-index}` is the folder's `index.md`. The workspace root is **derived** as `aiFolder.parent` (the load-bearing invariant is `aiFolder == <workspace>/_ai`), not a separate field. `${file-*}` deliberately keeps its `_ai/`-relative base (unlike the VS Code `${file-PATH}`, which is workspace-root-relative). The single token regex matches `(?:file|guidelines|role|quest)-`; the trailing-dashless scalars `${role}`/`${quest}` are **not** matched by it.

- **Scalar built-ins `${chat}` / `${file}` — lenient providers.** `${chat}` (current transcript) and `${file}` (active document as markdown) are bound through **optional late-bound `String Function()` providers**, read at compose time so they reflect live state, not a stale snapshot. `${chat}` renders the `PromptTrailController` pairs chronologically (`User:` / `Assistant:` blocks; a still-streaming pair contributes only its request line); `${file}` exports the active root via `SpecDocumentController.exportMarkdown`. When unbound (or before the model loads, or on the default root with no section id), both resolve to **empty** rather than failing — matching the lenient contract used for missing `${file-<relpath>}` injections.
- **Capability levels (P2):** a **single capability level** for now (no full/path/reminder tiers).

---

## 12. Custom Editors (requirements *a*, *i*, *s*)

- **Basic prefs → Forge config section** (`ForgeConfigPanel`): theme, font, default app, default profile.
- **Everything else → custom `ForgeEditor`s** opened from the compact left rail, each modelled on its VS Code counterpart (§3.5) and each with an **"Open raw file"** button that opens the backing YAML/markdown in the `RawFileModule` text editor (replicating `openPanelFile`/`showFile`):
  - **Prompt Queue editor** — list+detail; add/remove/move; raw `*.entry.queue.yaml`.
  - **Queue Templates editor** — add/copy/rename/delete/save/queue; raw `*.template.queue.yaml`.
  - **Profiles editor** — full Anthropic profile fields + the editor-specific **`interruptRetryPrefix`** (N10); default toggle.
  - **Prompt Templates editor** (user-message + reusable prompts) — live placeholder preview; raw `*.prompt.md`.
  - **Chat Variables editor** — built-ins (read-only) + custom CRUD + change log; raw `*.chatvars.yaml`.
  - **Timed Requests editor** — schedule/enabled/reminder; raw `*.timed.yaml`.
  - **Agent Settings editor** — the §7.1 `Options` surface + bridge host/port.
- Each renders help text via the markdown widget (§13) and validates on edit.
- **File location (E1):** all these backing files live under the **Forge process's workspace folder** (the folder that also holds the specification) — the spec `*.tomspecs.yaml` plus the configuration / UI-state files. There is no separate app-config dir for them.
- **Raw-file scope (E2):** the **document editor itself has no raw-file view** — it edits the object model, period. Only the **configuration files** (queue, templates, profiles, variables, timed, agent settings) expose an "Open raw file" button; that button opens the backing YAML/markdown in the `RawFileModule` text editor.

---

## 13. Document Model, Rendering & Compact Tree (requirements *j*, *k*, *l*, *m*, *d*)

The document editor walks the `SpecClass` graph for the active root and renders each `SpecField` by `kind`. Everything in this section is the `tom_specs_document_editor` package's (§4.5), so both hosts render a document the same way.

- **Two access layers.** *Structure* comes from the bundled `spec_model.json` (§3.7): the renderer walks the generic `SpecClass`/`SpecField` graph so it can display every kind uniformly without compile-time knowledge of any class. *Programmatic access* to the live document — mutation tools (§8), the connect pass (§15.1), validation — goes through the **path-keyed `SpecDocument` of `tom_som_dart_runtime`**: the document controller edits it by path and runs the runtime's `validateDocument` after every edit, and the tools and scripts reach it through `tom_spec_engine_scripting`'s `SpecController`. The two layers agree because both are generated from `tom_specs_model`; the generic graph drives rendering, the runtime's model classes check the edits. The typed facade `tom_som_dart_v0` (§3.8) is not used by the editor.
- **Generic markdown widget (j):** `SpecMarkdown` renders **every** label, help text and read view. Plain prose (headings, bullets, bold, italic and code spans) is drawn by its own lightweight renderer; a source with a fenced code block, a table, math or an image goes to `tom_md_browser_editor`'s renderer (`MdBrowserView`), so its Markdown looks as it does in the MD Browser (§23.5). A source holding the reading notation is read by `SpecNotationView` (below).
- **Inline Flutter-layout fields (k):** layout-typed `content` renders live in its field (`_LayoutField`): `SpecLayoutPreview` interprets the source's `Widget build(BuildContext context)` with `FlutterD4rt().build<Widget>(source, context)` (`tom_d4rt_flutter`, whose Material and Cupertino bridges are `material_ui` / `cupertino_ui`) and shows the widget in a bounded box under a `material_ui` `Material` host, with the source read-only below it. One implementation serves every platform, the web included. The interpreter is granted **no permission**, as the editor's other D4rt use: a layout that imports `dart:io` or `dart:isolate`, or touches files, the network or processes, is refused and the refusal is shown. A layout that does not parse, has no `build`, throws or returns no widget shows why in place of the render; the render runs again only when the source changes.
- **In-document Dart editor (l):** code-typed fields embed `SummaryBackedDartCodeEditor` with **pre-generated, embedded summaries covering `tom_d4rt_flutter`** (B1); phase-2 → `tom_flutter_ui` summaries.
- **Renderer-only md (m):** `tom_md_browser_editor` supplies the renderer; the document is model-driven, screen scaffolding is Flutter (+ d4rt-flutter for dynamic layout).
- **Value editors keep the value as typed.** A text field shows the stored text — notation and review marks included, as plain characters — and the controller's `typeContent` / `typeFormField` store exactly what is typed; how a value is written into a rendition (a form-table row or a `Field:` paragraph) is the renderer's rule on export. Every value editor is **multi-line**, so a line break typed or already stored is kept (a one-line field filters line breaks out of its input on the first keystroke): prose `content` opens three lines high and scrolls past eight; a `scalar` starts one line high and grows with its value.
- **The reading notation is read outside editing.** A text value holding the reading notation (DocSpecs *Reading Notation*: fenced divs `::: {.kind}`, bracketed spans `[text]{.kind}`, citation shapes `(-> ids)`, `(<- source)`, `(<~ source)`) is shown as a **read view** while it is not being edited: the field has no focus, no search hit is highlighted in it, and no tap asked for its source. The read view (`SpecNotationView`) takes every element's extent, kind and nesting from the runtime's scanner (`scanNotation`) and shows it in the mode the reader chose for its kind:
  - a div `collapsed` is one line `▸ <kind> — <first line>` that opens on a tap; `shown` its content without the fences; `compact` its content in a smaller type;
  - a span or citation `marker` is a superscript `†` with the kind and text on hover, opened in place on a tap; `dimmed` its text muted; `shown` its text without the markers; `compact` its text smaller;
  - an unknown kind is shown with its markers hidden; an unclosed div is closed at the end of the value; a text segment needing the rich renderer is shown with its marked text as prose.

  A tap on the read view anywhere but a toggle or marker — or the focus reaching it — focuses the field and shows the **source**, which is what is edited and stored. A value without notation keeps its plain field, and a value edited under track changes (§23.1) keeps its tracked field.
- **Reading modes are the reader's.** The modes are the runtime's `NotationReadingModes` with the MD Browser's kind and mode names: `provenance`, `trace`, `editorial` and `aside` blocks collapsed or shown and spans marker, dimmed or shown; `linked` and `derived` shown (blocks also collapsed, spans also dimmed); `refs` and `records` compact; `rejected` blocks collapsed or shown and spans marker or shown — the first of each list is the default. The document controller holds them (`readingModes`) with a **show all marked text** switch in the document toolbar (every kind in its fullest mode); `tom_specs_editor` keeps them in its editor preferences (`.tom/editor_preferences.yaml`, `readingModes`), never in the document or its `review:` pass.
- **Notation findings on the diagnostics badge.** In strict mode the reading notation's findings of a value — an unclosed div, a stray closing fence, an unclosed span, a mark crossing a span, an unknown kind — show on its field's diagnostics badge beside the validator's findings, and the toolbar's count includes them (`notationFindings`).
- **The Markdown editor reads the notation too.** `tom_md_editor`'s `MdPreviewPanel` takes block syntaxes from its plugins as well as inline ones; `tom_md_docspecs`' `MdNotationPlugin` gives it the notation as a `package:markdown` block syntax (divs) and inline syntaxes (spans, citations) over the same scan and modes.
- **A form is one grid.** A `form` is edited as one grid (`_formField`): the label in a fixed-width left column (160 logical pixels), the value in the right one, one row per declared form field in model order. Each value cell starts one line high and grows with its value, so a hard-wrapped or multi-paragraph value is edited in its cell.

### 13.1 Compact, variable-height tree (requirement *d*)

- **Show everything, compactly.** **Empty = "no value" (D4)** — applied per kind: `content`/`scalar` = no value set; `enum` = no value selected (a default/first enum value still counts as *empty* until the user explicitly sets it); `form` = all fields empty; `list` = zero items; `complex`/`section` = empty iff all descendants empty.
- **Empty nodes render as a chip/tag**, not a full row (variable node height). **Clicking a chip inline-expands (D2)** the node in place — the editor for that node materialises within the tree, so authoring starts on demand without a separate pane.
- **Non-empty nodes** render expanded with their content/preview.
- **All-empty subtrees** collapse to a **single chip** at the subtree root (one click to begin), rather than a chip per empty leaf.
- **Lists** always show **add/remove** buttons; populated items render in full, plus an "add item" affordance. List item identity uses **`-1`, `-2` index suffixes** on the section-ID path (D3), keeping every node path globally unique.
- **Badge & chip placement (D5):** **review-state badges sit next to the section headline**; **empty-node chips render below** the node's content — under the section content, or under the **last existing subsection** when the section already has subsections.
- Mixed sections show filled fields expanded and empty fields as inline chips (placed per D5).

---

## 14. Single Document, Multiple Roots (requirement *Q9*)

- A spec is **one document** rooted in **one new top-level class** (`DocSpecsProject`, in `tom_specs_model`) that **references all 14 document roots** (V2). This gives the editor a single object model/tree with one true root; the SolutionBlueprint instance remains the source of truth for shared content, and the other roots hang off the same tree under that single root.
- **The container is the canonical tree root, not a document node (N9):** it carries **no `@SectionId`**, is **not** rendered as an extra sibling document, and never appears in the navigator as content. It exists purely to give load/save/undo/snapshot a single object to operate on, **owns the `toYaml` global save** (SBP-only, §15.1), and runs the **connect pass** that binds projection roots to live SBP sections before any individual-root write (N11). Tooling (`ModelJsonExporter`, validator, outliner) must treat it as the canonical root, not as another document (Q-N11).
- **Root navigator** (left panel / top nav), in **two bands**:
  1. **Authored documents** — **Solution Blueprint** first, then a **separator**, then the Phase-3 projection roots **alphabetically by title**.
  2. **Generation inputs** — below a second separator and the heading `Generation inputs`, the generation-input roots, also alphabetically.

  Selecting a root re-renders the document editor as that projection over shared data.
- **Generation input vs authored document.** A **generation input** is an `@Document` root whose reader is a downstream generator rather than a spec author. `D13CodeSpecsProjection` is the only one today: it is `@CodeSpecKind`-driven rather than `@DetailedIn`-driven, flat, grouped by `@Comment('locus: …')`, and carries no document identity anybody would sit down and write. Listing it as a peer of RSP and IFM would state that the spec has fourteen documents to author, when it has thirteen plus one projection the Phase-4 generator consumes.
  - **The classification is derived, never authored twice.** A root is a generation input iff its class carries the `@CodeSpecsProjection()` marker — the same marker that exempts it from the `tom_specs_model_rules.md` §10.2 detail-count check. The export already carries it losslessly in `classes[<type>].annotations`, so the editor reads it through `SpecModel.isGenerationInput` (in `tom_som_dart_runtime`, shared with the reviewer) instead of matching on a root type name. Adding a second generation projection therefore needs no editor change.
  - **The split is presentational, not a permission.** Banded roots stay **selectable and editable**. An edit made through any projection folds onto the same Solution Blueprint storage path (see the storage-path key bullet below), so the identical edit is one click away under the blueprint — a read-only flag here would forbid nothing and merely hide that the projection is a live view. What the band removes is the *category error*, not the capability.
  - **Never the default landing root.** `defaultNavigatorRoot` resolves to the Solution Blueprint, else the first **authored** root, and only falls back to a generation input when the model has nothing else — opening the editor on the CodeSpecs projection would present a generator's input as the thing the user came to write.
  - **The reviewer is deliberately unchanged.** `tom_specs_reviewer` reviews the *object model*, where a generation projection is a legitimate model root to inspect like any other; the band is an authoring-surface concern only.
- Editing through any projection edits the shared underlying sections; the compact tree, change log, and review state are consistent across projections (keyed by **storage path** — see the storage-path key bullet below).
- **Projection→SBP binding (N12):** a projection root locates its target through the existing **`@MapsTo` / `@DetailedIn`** annotations — these links *are* the connection; there is no separate copy. Because every projection field resolves to a SBP section on the **one shared tree**, a **null section is null in the SBP target too** — there is no divergence to reconcile, and the question only ever arises at the root level.
- **Pure-projection invariant (N12) — must be validated.** A projection root **must contain no content that is not also present in the Solution Blueprint**. This is what makes the single-tree model sound (and what guarantees the global `toYaml` emits each section exactly once, §15.1). It is added as a **`tom_specs_model_rules.md` §10.2 validator invariant**: for every Phase 3 root, every reachable content-bearing node must trace back, via `@MapsTo`/`@DetailedIn`, to a SBP section — any projection-local content with no SBP counterpart is a validation error.
- **Canonical-path identity primitive.** Because an aggregated annotated class has a **globally-unique `@SectionId`**, the same underlying section is named identically no matter which root reaches it. `SpecDocumentController.canonicalPathFor(path)` walks a structural path and anchors on the **deepest** node whose resolved class carries **both** a section id **and** a projection annotation (`@MapsTo` *or* `@DetailedIn`), rewriting the path to `<anchor-section-id>/<segments-below>`. So a section reached via a projection route and via the SBP route collapse to the same canonical path (segments below the anchor are preserved verbatim, keeping list-item/nested-field positions). `SpecDocumentController.isProjectionRoot(rootSeg)` is `false` for the SBP master and unknown roots, `true` for the thirteen projection roots (the twelve Phase-3 documents and `D13CodeSpecsProjection`). **Conflation guard:** a class with a section id but **no** projection annotation (e.g. each document's own `DocumentHeader` or `ReviewTeam`) is *not* a projection node — every document genuinely owns its instance — so it keeps its route-local prefix and is never merged. **The anchor scan stops at the first list item:** below an item, identity is positional (*which* item), so anchoring there would collapse every item of a list onto one name; the item's suffix is instead carried verbatim under the anchor that owns the list.
- **Storage-path key — one section, one store entry.** `canonicalPathFor` is the **identity** primitive ("are these two routes the same section?"); the **storage key** is `SpecDocumentController.storagePathFor(path)`, which resolves the *same* anchor but re-roots it on where that anchored section sits in the **Solution Blueprint master** tree. So `RSP/functionalRequirements` and `SBP/systemOverview/requirements/functionalRequirements` both store as the latter: an edit made through any projection mutates the byte-identical value, and the change log, review decisions and undo snapshots fold with it. The master-path form is what makes this safe — the store's emptiness and purge logic (`hasValuesUnder` / `removeValuesUnder`, §13.1 D4) is a **prefix scan**, so its key space must be a tree: a subtree of paths must map to a subtree of keys. Anchor-id-rooted canonical paths are not (everything above the anchor is replaced); master structural paths are the fixed point — the rewrite is the identity on the master route, every projection route folds *into* the master tree rather than out of it, and prefix scans keep working unchanged. It is also the key space the `*.tomspecs.yaml` codec, the validator, the markdown codec and `SpecNodeCreator` already walk, so they see projection edits for free. The mapping is **derived, not hand-authored**: the anchor class is literally the same class object on both routes, so its globally-unique `@SectionId` is the meeting point and a walk of the SBP tree supplies the field path.
- **Where the key is applied.** `SpecDocument` takes an injectable host-supplied **path normalizer** (`installPathNormalizer`) rather than knowing about projections itself — it is a generic pure-Dart store shared by the nine generated language facades, and unset means identity. `ReviewStore` takes the same mapper via `installKeyMapper`. Both are installed by `SpecDocumentController.ensureLoaded` and both **re-key whatever they already hold** at that moment, which is simultaneously the migration for review passes recorded before the fold: the mapping is derived from the model and so cannot exist at construction, and `storagePathFor` is the identity until the model resolves. A normalizer must be idempotent and prefix-preserving; where two old keys collapse onto one, the first in sorted-key order wins (they name the same section, so the loser is a duplicate, not a decision).
- **One store, many views (V1):** the projection model — one SolutionBlueprint store, 12 read/write views — is the semantics for **both authoring and agent mutation**. All roots share a single object tree.
- **Single true root (V2):** the 14 roots are **not** 14 disconnected entry points. `tom_specs_model` carries a **top-level container class** whose fields are the 14 document roots, and the editor loads/serializes/snapshots **that one object**, so:
  - the whole spec is genuinely one tree (no special-casing of "which root am I in" for save/undo/snapshot);
  - any **root-local** data a Phase 3 root might carry (beyond pure SBP projections) has a guaranteed home on the single tree;
  - the **root navigator** simply selects which child of the top container to render (in the two bands above).

---

## 15. Document Format: YAML Save & Markdown I/O (requirements *n*, *o*, *Q9*, *Q10*)

### 15.1 Native `*.tomspecs.yaml` (two-pass — *Q10*)

- **Two top-level entries:** `document:` (the object-model instance, serialized; sorted by full section ID for stable diffs/merges) and `review:` (review/UI state keyed by structural path). Load deserializes both passes, restoring full UI state.
- **Serialization mechanism (N9, N11) — `toYaml` on the model.** Each root class has a `toYaml` method:
  - The **global root's `toYaml` writes only the Solution Blueprint content** — that *is* the native `*.tomspecs.yaml` `document:` pass. Because the 12 Phase 3 roots are **projections** of the same SBP content, this guarantees each section is emitted **exactly once** (no duplicate subtrees).
  - The **projection roots' `toYaml`** methods exist but are used **only when writing that root's own individual file** (§15.2 per-root markdown/sub-document export), never in the global save.
  - **Connect before write, not after read (N11, N12):** a projection root default-constructs its own children, and a referenced SBP section may be **null** — in which case it is null in the projection too (one shared tree, no divergence). Rather than wiring them at load time (which would force keeping copies in sync), the global root runs a **connect pass immediately before** serializing an individual projection root — binding that root's references to **whatever SBP sections currently exist**. So an individual-root write always reflects the live SBP state, and the in-memory projections stay reference-only between writes. Because of the **pure-projection invariant (§14, N12)** — no projection-root content exists outside the SBP — this connect pass never has to invent or drop content; it only re-points references.
  - **How a binding is derived.** The spec-ops codegen (`SpecOpsGenerator`) emits one `connect` per projection root, resolving each child to an SBP field path **by type, then by member name**. Type carries most of it: a section class is declared once and appears in exactly one place under the master, so a projection child of type `T` binds to the single SBP field of type `T`. The member name settles the two cases where type is not unique — the shared `tom_specs_core` **content-leaf section types** (`DiagramSection` and its siblings are not per-section classes), and a **flattened** root that also reaches a class nested under one of its own siblings. Deriving from the declared structure rather than from the `@MapsTo` / `@DetailedIn` seed/promotion pair means the bindings cannot fall out of step with the roots by hand; the traceability annotations continue to state *which* document a section flows to, which is a different question. Three children are deliberately left unbound, because each of the fourteen entry points is a document in its own right: the **`DocumentHeader`** (its own id, version and author), its own **`reviewTeam`** and its own **`revisionHistory`**. Bound by type, a document's review team would resolve onto the SBP's default team and its revisions onto the SBP's.
- Load deserializes the `document:` pass into the SBP store under the global root; projections are (re)connected lazily/at write time as above.
- **All keys use multi-line (block) YAML scalars (IO2)** — every value, including short text, is written as a block scalar so formatting/line breaks round-trip exactly and small per-key changes diff/merge cleanly. A side benefit (N4): the saved `*.tomspecs.yaml` is **directly human-readable** — the whole document can be read in YAML form without the editor.
- Empty sections omitted from `document:`; populated review entries kept under `review:`. The `review:` pass is written by the runtime's canonical writer (`SpecDocumentYaml.encode(review:)`, SOM §12.1): the editor only maps its review entries to plain maps, so entries are sorted by path and their fields by name, and decode followed by encode is byte-identical.
- **Not serialized:** the **agent change log** does *not* persist — it **resets on save (M2)**, so it is not part of the `review:` pass. The SDK **session id** lives in a **sidecar** (A2), not in `document:`, keeping the document YAML diff-clean.

### 15.2 Markdown import/export dialog (*Q9*, *o*)

- A dialog offers **scope**: **single** document (one root projection), **multiple** (subset of roots), or **global** (the Solution Blueprint master). Each selected root exports a schema-conformant `*.md` with its `<!-- docspec: -->` header. Before exporting a projection root, the global root runs the **connect pass** (§15.1, N11) so the root's `toYaml`/markdown reflects the **current** SBP content.
- **Import is a full overwrite (IO1).** Parsing `*.md` via `DocSpecsFactory`→`SpecDoc` maps `SpecSection`→`SpecClass` by section id and **replaces** the covered content wholesale — the **whole document** for a global import, or exactly the **sub-document's covered part** for a single/multiple-root import. The overwrite itself is the runtime's `SpecDocument.applyMarkdownResult` (SOM §11.7), called with rejections allowed so they are reported rather than refusing the import; the editor wraps it in one undo entry. There is **no conflict resolution** in phase 1; an approve-style merge view (human sees and accepts each change) is a **possible later feature**, not now. On unclean parse, a **parse-rejection protocol** lists each rejected/unmapped block, the reason (unknown id, schema violation, type mismatch), and source location.
- **Export name.** One root's export suggests the name of its rendition, `<root section id>.tomspecs.md` (`SBP.tomspecs.md`); a bundle of several roots is no single document's rendition and keeps `spec_export.md`.
- **A stripped rendition is not overwritten blindly (DI-11).** Text whose readable header (SOM §11.1, `<!-- readable: drop=…; of=<file>@<revision>; commit=<sha> -->`) has a `drop` list was made without those kinds of the reading notation; imported as a full overwrite it would delete every one of them from the covered sections. Import then offers three ways instead of importing:
  - **Cancel** imports nothing; the dialog names the merge back on the command line, `tomspecs :spec-render --merge-onto <document.tomspecs.yaml> <rendition.readable.md>`.
  - **Merge it back** merges the rendition onto the open document with the runtime's `SpecStripMerge.merge` (`mergeStrippedValue` per value, SOM §11.10): every piece the strip removed goes back, the reader's edits are taken, and the result replaces the document as one undo entry. The open document's revision is the sha256 of its `*.docspecs.yaml` text (`documentRevision`); when it is not the header's, the document moved since the export and the merge is three ways from the document as it was then, which the host reads at the header's commit (`readableBase`; `tom_specs_editor`'s file editor runs `git show` in the file's folder). The merge is all or nothing: a conflict (a value changed on both sides, an edit across a marker, …) or a refusal (a structural edit, a moved document without a base) changes nothing, and each is listed with its excerpts as the runtime reports it.
  - **Import it as it is** is the full overwrite, after the dialog has said which kinds it deletes.
- **The rejection report is the runtime's.** Each rejection is listed with its reason and location as `SpecDocumentMarkdown.parse` gives it — the form-table and records reasons included (a row naming no field of the form, a field given twice, a marker without its table, an unknown records column).
- **Round-trip fidelity (IO2):** maintained by the same all-block-scalar discipline — embedded d4rt-flutter and Dart field bodies survive export→import because their text is preserved verbatim.

---

## 16. DocSpecs Schema Generator (requirement *Q8*)

- New generator (in `tom_specs_clitool`, beside `ModelJsonExporter`) producing a `*.docspecs-schema.yaml` per document root from the object-model annotations: `@SectionId`/`@SectionIdPattern`→`section-types`+prefixes; cardinality (`@Min`/`@Max` on lists)→`min-count`/`max-count` on the parent's `subsection-types`; `@ContentType`→`format`; `@Form`/`Field`→`form-types`; field validators→`pattern-check`/`required-fields`/`text-required`.
- **Patterned list-element ids → `pattern-check-id`.** A `@SectionIdPattern` list-element section-type emits a **prefix-based** `pattern-check-id` — `^<escaped-prefix>-\d+$` (e.g. `^d00_itm-\d+$`), matching the slugified DocSpecs-legal id form of a numbered list item (`d00_itm-001`), **not** the raw TomSpecs pattern (`D00-ITM`). Single (non-patterned) fields carry no `pattern-check-id`. Per-`@Form` `required` fields already flow through to `required-fields` enforcement.
- **Cardinality is a per-element content constraint, not a required-section contract.** It rides on the **parent** section-type's `subsection-types` map — `min-count` from the child's `@Min`, `max-count` `1` for a singleton child and `infinite` (or the `@Max` bound) for a list element — so the bound is scoped to the parent→child linkage rather than counted across the whole document. Because projection roots are **views, not authoring contracts (N12)**, every generated document slot is `optional: true` — no document-level required-section slot is emitted; the only required cardinality that ships is the per-element `@Min`. `pattern-check-text` is deliberately never emitted: the model constrains sections structurally and *guides* prose rather than constraining it, so it carries no text-body regex annotation for the generator to map from (`tom_specs_model_rules.md` §9.4).
- Output **bundled in-app** (for import validation) and written to the **workspace schema location** (`.tom/docspecs-schema/`).
- Runs as a step in the build script (§17).
- **Schema set (S1):** **one global schema** (Solution Blueprint) **plus one per projection root** (the 12 Phase 3 documents and `D13CodeSpecsProjection`) — 14 schemas total, one per `@Document` root. `generateAll` derives the set from the model, so a new root yields a new schema with no generator change.
- **Versioning (S2):** schema version **counts up — 1, 2, …** — whenever the **object model changes**; we keep changes **backwards compatible** wherever possible. The version is tied to the model version stamp (B2): the `buildkit.yaml` versioner in the model project drives both the bundled `spec_model.json` stamp and the schema version.

---

## 17. Build & Packaging (requirement *Q6*)

The build is driven by the **`buildkit`** tool (N8), which can run **all** build steps; cross-platform (Linux/Windows/macOS). `buildkit` itself is `tom_build_base`-based, satisfying the workspace policy.

- **Model version stamp (B2, N8):** `tom_specs_model` gains a **`buildkit.yaml`** with a **`versioner:`** block, e.g.:

  ```yaml
  versioner:
    variable-prefix: tomSpecsModel   # → TomSpecsModelVersionInfo
    includeGitCommit: true
  ```

  `buildkit :versioner` generates `lib/src/version.versioner.dart` (`TomSpecsModelVersionInfo.version/buildNumber/gitCommit/buildTime`); the **build number auto-increments** (counted on from the stamp's own `buildNumber`) and **`version`** is bumped on **official builds**. This single stamp is the source for both the bundled `spec_model.json` version and the schema version (S2).
- **Build steps (each a buildkit command / script step):**
  1. `buildkit :versioner` in `tom_specs_model` → version stamp.
  2. Generate `spec_model.json` (`tomspecs :model-json --target editor`), tagged with the stamp. The stamp is not passed in — it follows from the named target, so this build cannot write the editor's asset at the reviewer's pinned version or vice versa (`tom_specs_model_meta_schema.md`, "Refreshing the committed assets").
  3. Generate DocSpecs schemas (§16), versioned from the stamp.
  4. **Embed pre-generated** `tom_dart_editor` analyzer **summaries** covering `tom_d4rt_flutter` (+ phase-2 `tom_flutter_ui`). Per **B1** the summaries are **pre-generated and committed/embedded as assets** — the build does *not* run the analyzer per-OS, so no per-platform analyzer toolchain is required at build time.
  5. Bundle assets (model json, schemas, embedded summaries).
  6. `flutter build {linux|windows|macos}`.
- **Model-drift control (B2):** the bundled `spec_model.json` carries the version stamp, so a built app reports exactly which model version it was generated against; rebuilds after a model change bump the stamp.

---

## 18. Phasing

1. **1a — Shell skeleton:** custom module set, 3 apps, 4-region layout, structure-editor view copied & restyled (Q1).
2. **1b — Connection & agent:** port scan/identify picker, Agent-SDK send + streaming, settings surface (§7), navigation+mutation tools (§8), change log + 3-way review (§9), undo/redo (§10).
3. **1c — Chat suite:** composer, queue, trail, profiles, templates, chat variables, placeholder engine, custom editors w/ raw-file buttons (§11–12).
4. **1d — Document editor:** model-driven rendering, compact tree, md/d4rt-flutter/dart fields, two-pass YAML save, md import/export + rejection protocol, schema generator, build script (§13–17).
5. **Phase 2:** `tom_flutter_ui` components; populate CodeSpecs & Implementation apps.
6. **The document editor package (Webwork wave 1b1):** the document editor taken out of the Forge application into `tom_specs_document_editor` (§4.5), then completed as the full TomSpecs editor (§23).

---

## 19. Open Questions

**No open design questions remain** — every decision is recorded in §2 and folded into the body. The items below are **confirmed implementation tasks** (no decision pending) to carry out during build:

- **T1 — Canonical-container tree root.** Make `ModelJsonExporter`, the `tom_specs_model_rules.md` §10.2 validator, and the outliner recognise the unannotated **canonical container** as the tree root (not an extra document): exempt it from `@SectionId` coverage/uniqueness, and have the exporter follow it as root. (`tom_specs_clitool` / `tom_specs_model`.)
- **T2 — Pure-projection validator invariant.** Add a `tom_specs_model_rules.md` §10.2 invariant that every Phase 3 projection root contains **no content absent from the Solution Blueprint**: every reachable content-bearing node must trace back via `@MapsTo`/`@DetailedIn` to a SBP section. The connect pass (§15.1) relies on this, so it only re-points references — never invents or drops content. The link mechanism is the existing `@MapsTo`/`@DetailedIn` annotations; a null target section is simply null in SBP too (one shared tree). (`tom_specs_clitool` validator.)
- **T3 — Provider layer location.** The provider abstraction (`tom_llm`'s `LlmProvider`, re-exported, and `agent_sdk.dart`'s `AgentSdkSessionProvider` with `AgentSdkResumeStrategy`/`AgentSdkResumeStore`) lives in `tom_core_agentic` (published, with the `tom_vscode_scripting_api` dependency); `tom_brain_*` consumes it, and the HTTP/stub providers remain in `tom_brain_substrate`. No `tom_assistant` consumer pins old `tom_brain` provider classes. The editor depends on `tom_core_agentic` for this layer.

### 19.1 Reviewer vs editor — scope boundary and runtime consumption

> **Naming note.** `tom_specs_reviewer` is the **structure reviewer** over the
> exported class graph: it browses the model as a tree and records structural
> review observations, and is explicitly **not** a specification editor. The
> canonical Flutter editor this specification describes is
> **`tom_ai/modules_forge/tom_specs_editor`** (the live document controller +
> `AgentToolsModule` + §8 tools), and `tom_spec_engine` links into *that*
> project. The paragraph below describes the reviewer's own runtime
> consumption, not the editor's; what the two apps share, and where the
> boundary between them runs, is §4.4.

`tom_specs_reviewer` consumes the **generic** meta-model access classes
(`SpecModel` / `SpecRoot` / `SpecClass` / `SpecField` / `FormFieldSpec` /
`SpecFieldKind`) from the official `tom_som_dart_runtime` package — see
`som_multiplatform_spec_model.md` §7 *The fixed (non-generated) runtime* — rather
than an in-tree copy, plus `tom_specs_core` for the canonical `CodeSpecPart`
vocabulary it proposes mappings from. `som_multiplatform_spec_model.md` §10
*Relationship to the editor* is the authority for this arrangement.

**The generic path is the reviewer's permanent shape, not a stage on the way to
the typed one.** The typed `_v0` object model (`D00SolutionBlueprint` over a
`SpecDocument`) exists to make document *edits* correctness-checked by the
generated model, and the reviewer has no document to edit: its whole input is
the exported **class graph**, and the only thing it writes is its review file.
Adopting the typed facade there would not route existing writes through a safer
door — there are none — it would mean giving the reviewer a document plane it
deliberately does not have, which is the editor this specification describes.
So `tom_specs_reviewer` carries no `tom_som_dart_v0` dependency by design, and
the boundary in §4.4 is where document editing stops.

---

## 20. Implementation Plan

<!-- The plan's steps are numbered on through its stages and cited by their number (step 11, step 20) from the code, so a list does not restart at 1 under each stage heading. -->
<!-- markdownlint-disable MD029 -->

Ordered, numbered steps to build the TomSpecs Editor from scratch. The order follows the dependency graph — each step's foundations are laid by earlier steps. Steps map onto the §18 phases (noted as `[1a]…[2]`). `dart analyze` clean + `testkit :test` green is an implicit gate for every code step. Tests are written **before** the implementation they cover (red→green→refactor).

Every step states a **`Done:`** condition. That condition is the step's
**acceptance criterion** — what has to be true for the step to count as
finished — **not** an assertion that it already is. Which steps are finished is
progress state, and progress state lives in the quest's progress log outside
this package, never here; so no step in this
plan is marked complete, and a history-phrasing sweep must not read `Done:` as
one.

### Stage A — Shared foundations (`tom_core_agentic`, model, tooling)

1. **Provider layer in `tom_core_agentic` (T3, N7).** `tom_core_agentic` (v2.0.0) re-exports `tom_llm`'s `LlmProvider` contract, owns `AgentSdkSessionProvider` and `AgentSdkResumeStrategy`/`AgentSdkResumeStore`, and depends on `tom_vscode_scripting_api (>=1.1.0)`. The HTTP/stub providers (`OllamaLlmProvider`, `OpenAiPassthroughProvider`, `StubLlmProvider`) stay in `tom_brain_substrate` and consume the abstraction. **Done:** the editor build resolves the provider API from `tom_core_agentic` with no duplicate copies.
2. **Add the agent data models to `tom_core_agentic`.** Anthropic profile/options model (incl. the editor-specific `interruptRetryPrefix`, N10), prompt-queue model (`QueuedPrompt`/`QueuedPrePrompt`/`QueuedFollowUpPrompt`), chat-message/trail model, `ReminderTemplate`/`TimedRequest`, and editor-facing placeholder bindings over the existing `PlaceholderResolver` (no JS — `${{…}}` left unwired, §11.5). **Done:** models round-trip through YAML in unit tests.
3. **`tom_brain_*` consumes `tom_core_agentic` (T3).** `tom_brain_substrate`/`tom_brain_run` depend on the published `tom_core_agentic` and re-export the abstraction; no provider copy lives under `tom_brain_*`, and no `tom_assistant` consumer pins a `tom_brain` provider class. **Done:** `tom_brain_*` builds + tests green against `tom_core_agentic`; no duplicated provider code remains.
4. **Add the canonical container root to `tom_specs_model` (V2, N9).** New top-level class referencing all 14 document roots; **no `@SectionId`**, not a document node. **Done:** class compiles; the existing model test suite still passes.
5. **Give the model immutable / copy-on-write handling for snapshotting (N5, U1).** Reshape `tom_specs_model` nodes so the editor can take cheap structurally-shared snapshots. **Done:** a snapshot/restore unit test demonstrates unchanged leaves are shared by identity.
6. **Add `toYaml` + the connect pass to the model (N11, N12).** Global root `toYaml` writes **only** Solution Blueprint content (each section once); projection roots' `toYaml` used only for their individual-file write, preceded by the connect pass that re-points the root's references onto the live SBP sections (§15.1). **Done:** unit tests prove (a) global save emits no duplicate subtrees, (b) an individual projection write reflects current SBP content, (c) a null SBP section stays null in the projection.
7. **Tooling: canonical-container root + pure-projection invariant (T1, T2).** Teach `ModelJsonExporter`, the outliner, and the `tom_specs_model_rules.md` §10.2 validator to treat the container as the tree root (exempt from `@SectionId` coverage/uniqueness) and add the invariant that **no projection-root content lacks a SBP counterpart**. **Done:** validator flags a synthetic violation; `tomspecs :model-json` emits the container as root; existing outliner/validator tests pass.

### Stage B — Editor shell skeleton `[1a]`

8. **Scaffold `tom_ai/modules_forge/tom_forge_agentic` (UI only, D1/N7) and `tom_ai/modules_forge/tom_specs_editor`.** Two new Flutter projects; `tom_specs_editor` depends on `tom_forge_agentic` + `tom_core_agentic` + the bundled model/schema assets. **Done:** both projects build empty; `tom_specs_editor` launches a blank Forge shell.
9. **Custom module set + 3 applications (§4.2, §5).** `SpecsShellModule` registering the *DocSpecs / CodeSpecs / Implementation* `ForgeApplication`s with the 4-region `ApplicationLayout`; only DocSpecs functional. **Done:** app launcher switches between the three; DocSpecs shows the 4 regions.
10. **Port the structure browser + structural review (Q1).** Fork the reviewer's `spec_tree.dart` + `ReviewStore` into `SpecStructureModule`, restyle to match. **Done:** the structure view renders the bundled `spec_model.json` and persists review state, restyled.

### Stage C — Connection & agent `[1b]`

11. **Port-scan connection & picker (§6, Q4, C1).** `AgentChatModule` scans 19900–19909, runs the workspace-identify handshake, shows the *port · workspace · status* picker; choice persists per spec. **Done:** picker lists a live server (test assumes 19900) and binds it.
12. **Agent send + streaming over the provider (§7).** Assemble `Options` from profile + global settings + MCP tools; `query` streams to a minimal output view; per-spec session id in a sidecar with the §7.2 refresh rule (error text contains `session`/`message`/`msg`). **Done:** a prompt round-trips through the bridge and streams back; a forced session error refreshes the id.
13. **Reconnect protocol (§6.1, C2, N1, N10).** Informational popup → 3 retries (10 s/30 s/60 s) → silent reconnect + auto-resend with the profile `interruptRetryPrefix`; modal/confirm paths for still-gone / different-workspace. **Done:** simulated drop re-sends the prefixed prompt on reconnect.
14. **Navigation + mutation tools (§8).** `SdkMcpTool`s for Layers A/B/C + mutations, all routed through the shared document controller. **Done:** each tool returns compact JSON; a mutation tool edits the live model.
15. **Change log + three-way review (§9) and undo/redo (§10).** `ChangeEntry` log (resets on save), three-pane pick-a-pane review, snapshot stack (~50) wired via `ShellEditorIntegration.registerAction` + `notifyTextEdit`, agent turns as `beginUndoGroup`/`endUndoGroup`. **Done:** an agent turn is one undo step; individual changes are inspectable; pick-a-pane creates a new undo entry.

### Stage D — Chat suite `[1c]`

16. **Chat composer, queue, trail (§11.1–11.3).** `tom_forge_agentic` widgets: composer (bottom), `PromptQueueView` (Col 2), `PromptTrailView` (Col 3), YAML persistence in the spec workspace. **Done:** queue send-next/reorder/retry works; trail shows request/answer pairs.
17. **Profiles / templates / queue templates / chat variables + placeholder engine (§11.4–11.5).** Wire the §11.5 placeholder resolution (quest = workspace name, `_ai/` folder; `${{…}}` disabled). **Done:** placeholders resolve in a composed prompt; `${{…}}` yields the clear unsupported-error.
18. **Custom editors with raw-file buttons (§12).** Queue, queue-templates, profiles, prompt-templates, chat-variables, timed-requests, agent-settings editors via `SpecsConfigModule` + `RawFileModule`; basic prefs as `ForgeConfigPanel`. **Done:** each editor opens, validates, and its "Open raw file" button opens the backing YAML/markdown.

### Stage E — Document editor & packaging `[1d]`

19. **Model-driven document rendering + compact tree (§13).** Walk the `SpecClass` graph per active root; render each `SpecField` by kind; `SpecMarkdown` labels; inline d4rt-flutter layout fields; embedded `SummaryBackedDartCodeEditor`; compact variable-height tree with chips and list add/remove. **Done:** the bundled model renders; empty nodes collapse to clickable chips; lists add/remove.
20. **Root navigator over the single tree (§14).** Two bands — authored documents (Solution Blueprint first, separator, then the rest alphabetically), then the `Generation inputs` band; editing any projection, banded or not, edits the shared sections. **Done:** switching roots re-renders the same underlying data consistently.
21. **Two-pass `*.tomspecs.yaml` save/load (§15.1).** `document:` (via the global `toYaml`) + `review:` passes; block scalars for all keys; change log not serialized; session id in sidecar. **Done:** save→load round-trips full UI state; the YAML is human-readable; no duplicate subtrees.
22. **Markdown import/export + rejection protocol (§15.2).** Single/multiple/global dialog; connect pass before per-root export; full-overwrite import via `DocSpecsFactory`→`SpecDoc`; parse-rejection report. **Done:** a round-trip export→import preserves embedded d4rt/Dart bodies; bad input is reported, not silently dropped.
23. **DocSpecs schema generator (§16, Q8, S1/S2).** Generate one `*.docspecs-schema.yaml` per `@Document` root (1 global + 13 derived) from the model annotations; bundle in-app + write to `.tom/docspecs-schema/`; version counts up from the model stamp. **Done:** generated schemas validate a known-good export.
24. **Build & packaging via buildkit (§17, N8, B1/B2).** `buildkit.yaml` versioner in `tom_specs_model`; build steps: versioner → `spec_model.json` → schemas → embed pre-generated summaries → bundle assets → `flutter build {linux|windows|macos}`. **Done:** a from-scratch build produces a runnable app on each OS, stamped with the model version.

### Stage F — Phase 2 `[2]`

25. **`tom_flutter_ui` components + CodeSpecs / Implementation apps.** Swap phase-2 summaries to `tom_flutter_ui`; populate the two currently-empty applications. **Done:** CodeSpecs and Implementation apps render real content.

### Stage G — The document editor package `[6]`

26. **The document editor taken out (DE1, DE2, §4.5).** Create `tom_specs_document_editor` with the document controller, the compact tree and field editors, the root navigator, the YAML codec and the Markdown import/export; `SpecDocumentModule` hosts it in a `ForgeEditor` with the undo, action and authorization bridges. **Done:** the package depends on none of `tom_forge_ui`, `tom_forge_shell`, `tom_forge_agentic` and the terminal; it builds for desktop, web, iOS and Android; `tom_specs_editor`'s three applications pass their goldens and flow tests unchanged.
27. **The full TomSpecs editor (DE3–DE10, §23).** Review notation, track changes, team rounds, the searches, collapsing, reading views, links and the navigation contract, in the package. **Done:** every feature of §23 is tested in the package on a `*.tomspecs.yaml` fixture, and the review operations agree with the runtime's conformance cases for review annotations in the YAML form.

---

## 21. D4rt Scripting & In-Editor Agent Tooling

Full design and settled decisions in [`llm_and_d4rt_tools.md`](llm_and_d4rt_tools.md) (§14). Summary of how it lands in this editor:

- **Scopes (§8):** the in-process `tom_spec_engine` exposes three D4rt **scopes**, each one global under one import — `spec` (eight-method `SpecApi` bound to the live controller), `files` (read-anywhere / write-`agent/scratchpad` facade), and `memory` (read-only `recall`/`recallPaths`). All mutating paths route through the **one document controller** → the single change log (§9). Author-time **search**/**reflection** stay in the `model_search`/`model_get_section`/`model_children` MCP tools; in-script `doc_search`/`doc_reflect`/`doc_add_node` and `script_*` MCP tools are deferred.
- **Scripting API:** scripts use the `spec` scope's `SpecApi`; node creation (`spec.addChild`) is **constrained by the object model** (validates + throws), so scripted edits are identical to tool/UI edits. (The fuller `tom_som` generic+reflection+typed `tom_som_dart_v0` surface is bridged in the engine plane but **not** bound into the script scope today — deferred.)
- **AgentContext (§7.3):** the `spec`/`files`/`memory` scopes coexist; the active application selects the scope profile + tool set + `llm_guidelines_specification.md`. Per-application/phase isolation rides Tom Brain's **profiles + named sessions + named memory**.
- **Memory / RAG:** the spec is indexed **per section** in two tiers — a fast structural/lexical index rebuilt **after every prompt with no LLM calls** (the always-current path) and an incremental `vec0` vector index for semantic recall. Tom Brain is now **embeddable** (bundles `vec0`), so memory runs **in-process** in the engine plane — no server-only packaging, no separate `vec0` provisioning. The editor links the engine via a **memory-free** `scripting.dart` façade today; wiring the embeddable memory into the editor is the remaining integration.
- **Agent system:** the conversational agent **stays the Agent SDK** (§7); from `tom_brain` the design adopts the D4rt **procedure-host/scope** pattern and the embeddable `tom_brain_memory` (free-time/dream procedures **off**).
- **Engine placement:** `tom_d4rt` and `tom_dart_editor` are both on `analyzer ^10`, so the pure-Dart `tom_spec_engine` links **in-process**; D4rt and the §8 tools call `SpecDocumentController` directly — no companion process, no reverse-RPC hop. That placement is also what makes live d4rt-flutter rendering (§13) possible.

---

## 22. Open-Ends Register (`OE-` ids)

Like §2, this register is **referential and normative, not a record of past
deliberation**. `OE-` ids are cited from shipped source — comments in `lib/` and
`test/`, and notes in `pubspec.yaml` and `buildkit.yaml` — as durable handles on
the seams, drop-in points and decisions the code cannot restate at every
occurrence. "Fill the marked call site; that is `OE-3a`" is only useful if
`OE-3a` can be looked up, and this table is where it is looked up. A citation
that resolves to nothing promises a register that does not exist, so
buildkit's rule `docs.register-ids` fails on one rather than letting
it pass unseen.

**An id is allocated once and is never reused, renumbered or deleted.** It
outlives its work: most of the ids the editor cites name seams that have long
since shipped, and the comment at each seam is still why the id exists. A
finished row therefore stays — removing it would re-break every citation that
named it and would free the number for a second meaning.

**Parse rule.** An id is *defined* by appearing as the first inline-code span of
a table row in this section, and nowhere else. The checker has one place to read,
and no row can be defined by accident somewhere else in the document.

### `OE-` and `CS-` — two families, two jobs

The quest's deferred-work register tracks the editor's open work as `CS-` ids, and several
items carry one of each. The two families are deliberately not merged, because
they answer different questions and decay in opposite directions:

| | `OE-` | `CS-` |
| --- | --- | --- |
| Names | a place in the code | an item of open work |
| Lives in | this register | the quest's deferred-work register, outside this package |
| Cited from | source, `pubspec.yaml`, `buildkit.yaml` | quest bookkeeping only |
| When the work lands | the row stays; its state becomes *shipped* | the entry is deleted |

Collapsing them either way loses something real. Retiring `OE-` would strand
every citation whose work has shipped — the majority — because a `CS-` entry is
deleted on completion and there would be nothing left to resolve against.
Retiring `CS-` would push an open-work backlog into a design document and make
shipped code the place open work is tracked.

So the register **names** the `CS-` counterpart where one exists and stops there.
It does not restate what that entry says, and the deferred-work register does not
restate what an id names: the register owns *what an id refers to*, the deferred
file owns *what is still open about it*. One authority per fact.

### The register

**States.** *shipped* — the seam exists and the id survives as a code handle.
*open* — work outstanding; the named `CS-` entry owns it. *closed* — no work
follows, for the reason given. *superseded* — the premise no longer holds.

| Id | What it names | State |
| --- | --- | --- |
| `OE-1` | The B1 embedded analyzer-summary pipeline (§17): the bundler, the declared summary scopes, and `SimpleSummaryBackedDartCodeEditor` over the loaded bundles. | shipped |
| `OE-1a` | A committed home for the heavy `.sum` bundles, named as the `tom_binaries` L2 layer. | open — CS-15 |
| `OE-1b` | Bundle coverage beyond the editor's own dependency closure. The `d4rt-flutter` scope in `buildkit.yaml` covers the d4rt-flutter runtime and `tom_flutter_ui`. | shipped |
| `OE-1c` | Per-OS evidence that the bundles embed on Windows and macOS. | open — CS-22 |
| `OE-2` | The reflection-free snapshot/serialize substrate: the `Type → SpecClassOps` registry, the `SpecNode`/`SpecProjection` fast path, and the generated `spec_ops.g.dart` that registers every model class without editing a model file. | shipped |
| `OE-2a` | The per-root `connect` bindings that re-point a projection onto the live Solution Blueprint. `spec_ops.g.dart` carries one for every projection root. | shipped |
| `OE-2b` | Multi-scalar YAML packing. A node still serializes through a single `yamlScalar`, so a class whose content is more than one scalar cannot round-trip it. | open |
| `OE-2c` | The document controller backing onto the snapshot engine, so undo is true copy-on-write leaf sharing rather than a deep map copy. | open — CS-10 |
| `OE-3` | §13 renderer fidelity: `SpecMarkdown` routes rich content to `tom_md_editor`'s preview panel and keeps the lightweight inline renderer for short prose; layout-typed content routes to its own field. | shipped |
| `OE-3a` | The live `tom_d4rt_flutter` render of a Flutter-layout field (§13 k): `SpecLayoutPreview` (`tom_specs_document_editor`) interprets the source with `FlutterD4rt` under a `material_ui` `Material` host, with no permission granted, on every platform including the web; a failing or refused layout shows why. | shipped |
| `OE-4` | Extracting the HTTP LLM providers out of `tom_brain_substrate` into `tom_core_agentic`. | closed — every consumer is brain-domain, so the extraction would abstract for a single caller |
| `OE-5` | Model-wide `SpecNode` / copy-on-write / `toYaml` adoption. | closed — subsumed by `OE-2` |
| `OE-6` | The bridge relaying the full Agent SDK server→client push set to the owning CLI client, not just `log`. | shipped |
| `OE-7` | The Stop affordance: a cooperative cancel token in the send engine that eagerly interrupts the query, so a user stop is neither a completion nor a failure. | shipped |
| `OE-8` | The two *paused* reconnect phases (§6.1) presented as blocking modal dialogs, with the informational probing phase left inline. | shipped |
| `OE-9` | The prompt queue and prompt trail as their own middle-panel columns (§5 Col 2 / Col 3) rather than stacked inside the chat view. | shipped |
| `OE-10` | An agent turn bracketed as one undo group, keyed by the trail pair id so the change log and the trail share an identifier. | shipped |
| `OE-11` | The shell's global undo/redo driven by the document's own stack through the editor-action protocol (§10), with no parallel entries pushed onto the shell's manager. | shipped |
| `OE-12` | The `chat` and `file` host-context placeholder built-ins (§11.5), lenient-empty when the host supplies no provider. | shipped |
| `OE-13` | The namespaced `guidelines` / `role` / `quest` placeholder prefixes, resolved against the VS Code extension's folder conventions. | shipped |
| `OE-14` | The live placeholder preview and the profile picker, shared by the chat composer and the config editors. | shipped — CS-18 follows: routing the *selected* profile into the send config |
| `OE-15` | A contextual help caption under every config-editor field, rendered by the generic scaffold rather than woven per factory. | shipped |
| `OE-16` | The dedicated config rail — a left-panel launcher listing every config editor. | shipped |
| `OE-17` | Empty-field chips rendered in document order: each contiguous run collapses at its own position instead of in one trailing row. | shipped |
| `OE-18` | §14 cross-projection identity: the canonical path anchor, and the storage path that folds every projection route onto the Solution Blueprint master so an edit through a projection is the same value as an edit through the blueprint. Installed as the document's path normalizer and the review store's key mapper. | shipped |
| `OE-19` | Markdown export/import through a testable file-IO seam, so a document can be written to and read from a chosen `*.md` path. | shipped — CS-13 follows: the §15.2 DocSpecs substrate coupling |
| `OE-20` | List cardinality annotations mapped to the DocSpecs `min`/`max-count-in-document` constraints. | shipped |
| `OE-21` | Patterned section ids mapped to a DocSpecs `pattern-check-id` regex, so a malformed list-element id fails validation. | shipped |
| `OE-22` | From-scratch `flutter build windows` and `flutter build macos` evidence on the fleet hosts. Verification only — the orchestrator is cross-platform by construction. | open — CS-22 |
| `OE-23` | The B1 summary bundles embedded by the build orchestrator. | closed — subsumed by `OE-1` |
| `OE-24` | Standalone CodeSpecs and Implementation *document models*. | superseded — CodeSpecs is code only, and the DocSpecs↔CodeSpecs relationship is carried by the annotation link instead (`codespecs_mapping.md` §9) |
| `OE-24a` | Merging those document models into the editor's `spec_model.json` and routing the phase-2 apps onto them. | superseded with `OE-24`; CS-14 owns what the phase-2 surfaces actually need |
| `OE-25` | `tom_flutter_ui` covered by the summary bundle without the editor taking a Dart dependency on it. | shipped |
| `OE-26` | The phase-2 applications carrying the same 4-region layout as DocSpecs, with each surface stating what it is and when it activates. Hosting the *live* DocSpecs surfaces there was rejected: the agent would edit the DocSpecs document from the wrong app. | shipped — CS-16 follows: live per-phase surfaces, once each app owns a document controller |
| `OE-27` | Test isolation for the config editors under concurrent runs. | closed — stale premise; the file was isolated from the start and shares no path with any other suite |
| `OE-28` | The host seam of the `tom_specs_document_editor` package (§4.5): the package's editor wrapped in a `ForgeEditor` by `SpecDocumentModule`, with the undo, editor-action and authorization bridges, and the same editor hosted by Webwork. | open — built by the tom_forge quest |
| `OE-29` | The review notation in the package (§23.2, §23.3): questions, answers, proposed answers, comments, marks, tracked changes and team-round decisions through `SpecReviewAnnotations` and `mergeReviews`. | open — built by the tom_forge quest |
| `OE-30` | Search, collapsing and the reading views in the package (§23.4, §23.5): `SpecQueryEngine` behind the search, the collapsed set kept as UI state, the reading-view options over `SpecStripOptions`. | open — built by the tom_forge quest |
| `OE-31` | Links with back and forward, and external Markdown links handed to `tom_md_browser_editor` (§23.6); the navigation contract a host builds its outline and item list on (§23.7). | open — built by the tom_forge quest |

---

## 23. The Full TomSpecs Editor: Review, Search & Reading (DE3–DE10)

Everything in this section belongs to the `tom_specs_document_editor` package
(§4.5), so the DocSpecs application and Webwork's Documents and Review areas
offer it alike. It works **directly on the YAML form** of a document
(`*.tomspecs.yaml`, `*.docspecs.yaml`): there is no rendition file on disk, and
the review annotations inside a document's values are read and written through
`tom_som_dart_runtime` (SOM §11.9).

### 23.1 Two modes over one document

The editor has an **authoring** mode, the compact tree of §13 with every value
editable, and a **review** mode, in which the document is read in a reading view
(§23.5) and answered, commented and marked in place. Both work on the same
controller and the same undo stack; switching never reloads. Track changes
follows the mode (DE4): on in review, off in authoring, with a per-document
switch that overrides it.

### 23.2 The review notation (DE3, DE4)

Every review element of SOM §11.9 is shown where it stands in its value and is
written through `SpecReviewAnnotations`:

- **Questions** (`❓ <id> — <topic>`): the options as choices, the
  recommended one marked; the **answer** written into the question's answer
  field (choosing an option writes its letter first); the members' individual
  answers of a merged team round shown above the team answer.
- **Proposed answers**: shown under their question with their source, and
  **accepted** (written as the answer) or **discarded**.
- **Comments** (`⬆️ C-<n> (author, time)`): added after a chosen paragraph,
  edited and **resolved**; a new comment gets the next free id.
- **Inline marks** (insertions, deletions, substitutions, highlights and
  comments, with their attribution tokens): **accepted** or **rejected** one
  by one or all under a section, and commented, through the runtime's mark
  decisions.
- **Tracked changes**: an edit typed in review mode is written with
  `setMarked` as a marked change against the value there before, attributed to
  the reviewer's member id. An edit inside another author's mark becomes a
  mark of its own beside it, never part of the other author's.
- **Release change marks** in a release in work are shown with their change
  items and are not decidable here: they end with the round (`tomspecs
  :spec-round-end`).

A **review-state badge** next to a section's headline counts its open
questions, comments and marks (D5), and *next* / *previous* step through them.
A read-only document keeps its marks decidable and takes nothing typed, so
nothing is tracked.

### 23.3 Team rounds and consolidation (DE5)

A team round is a `round-<n>/` folder of a review folder (SOM §11.9.9 *The
review folder*: `outbound/base/`, `returned/<member>/`, `consolidated/`). The
editor opens a member's copy like any
document, and opens the merged document with its **conflict blocks** and the
marks' **authors and votes**; it decides a conflict (an alternative, the base,
or rewritten text) and the marks through the runtime, and applies the
decisions at the end of a round with the runtime's
`SpecReviewAnnotations.removeAllAnnotations`. The merge itself is the runtime's `mergeReviews`. Creating a round,
handing copies to members and taking them back are the host's: Forge's process
steps and Webwork's Team Review area both write the same
review folder.

### 23.4 Search and collapsing (DE6, DE7)

**Search** composes the runtime's `SpecQuery` dimensions over the live
document through `SpecQueryEngine`:

| Search | What it matches |
| --- | --- |
| Text | a substring or a text pattern in values and headlines, case-sensitive or not |
| Section type | a section id, exact (`FPE`, a list item's own `FPE-ITEM-3`) or as a prefix (`FRE-REQU-`) |
| Model class | the class a node is (`FeaturePriorityEntry`) |
| Kind and state | content, form, list item and the other node kinds; empty or filled |

The dimensions combine (AND). The hits form a list the editor steps through;
each hit expands what hides it, scrolls to its section and highlights the
match. A search over a projection root searches the shared Solution Blueprint
content once (§14), not once per route.

**Collapsing** works per section (its chevron), per level (*collapse to level
n*: every section deeper than *n* shows its headline only) and on the whole
document (*collapse all*, *expand all*). A collapsed section shows its headline,
its review-state badge and how many filled children it hides. The collapsed set
is UI state, saved with the document's other review/UI state (Q10) and restored
when the document is opened again; it never changes the document.

### 23.5 Reading views (DE8)

A **reading view** shows the document as its rendition reads, so it looks
closely like the same document in the MD Browser: headings with their
numbering, form tables, lists, Markdown values rendered through
`tom_md_browser_editor` with mermaid and math, and the review notation rendered
natively (question blocks with their answer fields, comment paragraphs, marks
with their authors). Answering, commenting and deciding marks work in the
reading view; authoring values works in the authoring mode.

The **options** of a reading view choose what is shown, never what is stored:

- **Empty sections** hidden or shown as their chips.
- **Review annotations** shown, or the document read as if every mark were
  accepted and every comment and question removed.
- **Secondary prose** — the kinds `tomspecs :spec-readable` strips
  (provenance, trace, editorial, aside) — shown, unmarked or hidden, through
  the runtime's `SpecStripOptions`.
- **Width** (a reading column or the panel's width) and the **font size**.

The options are remembered per document and per host.

### 23.6 Links and navigation (DE9)

- **A link inside the specification** — a section id, a document path, or an
  anchor of the rendition — opens in the same editor: the target's root is
  selected, its section expanded and revealed. Each jump is an entry of the
  editor's **history**, and **back** and **forward** move through it as in the
  MD Browser (buttons and the platform's back gesture or keys).
- **A link to an external Markdown document** (a relative or absolute path to a
  `*.md` file outside the specification) opens in the **MD Browser
  component**, `tom_md_browser_editor`, in the host's window or panel for it.
- **Any other link** (a web address, a file of another kind) is handed to the
  host, which opens it as it opens links.

### 23.7 What a host gets (DE10)

The package exposes, on its API and naming no host:

- **reveal** an item (a section, a question, a comment, a mark, a conflict
  block, addressed by its path and the runtime's position in the value);
- the **reading position** (the section in view), reported as it changes;
- **changed**, reported after every edit and decision.

A host's outline and review-item list are computed from the document through
the runtime, so they agree with what the editor shows without reading its
widgets, as Webwork's navigation contract requires. Quick actions from a host's item list — accept or
reject a mark, resolve a comment, accept or discard a proposed answer — go
through the same runtime decisions as in the editor, and the editor reports
*changed* after them like after any edit.
