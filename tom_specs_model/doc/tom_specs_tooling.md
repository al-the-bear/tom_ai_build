# TomSpecs Tooling

**Authority for:** the tools TomSpecs is worked with, today and as planned, and
their architecture:

- which component carries which part of the process;
- how the components reach the TomSpecs code stack and each other;
- which tool serves each phase and activity;
- the files they share;
- the move from the VS Code extension to Webforge, Webwork and the shared AI
  runtime.

What the process *is* — phases, gates, iteration rules, roles — is
`tom_specs_project_flow.md`. The model and its runtimes are
`tom_specs_model_rules.md` and `som_multiplatform_spec_model.md` (cited `SOM §N`
below). The spec-authoring app's own design is
`tom_specs_editor_specification.md`. This document does not restate them; it
places them.

## Contents

1. [Purpose and audience](#1-purpose-and-audience)
2. [The tool landscape at a glance](#2-the-tool-landscape-at-a-glance)
3. [Today's setup: the VS Code extension carries the process](#3-todays-setup-the-vs-code-extension-carries-the-process)
4. [The TomSpecs code stack under every tool](#4-the-tomspecs-code-stack-under-every-tool)
5. [The processes the tools run](#5-the-processes-the-tools-run)
6. [The target setup](#6-the-target-setup)
7. [Per phase and activity: which tool, today and planned](#7-per-phase-and-activity-which-tool-today-and-planned)
8. [Data and files every tool shares](#8-data-and-files-every-tool-shares)
9. [The move from the VS Code extension](#9-the-move-from-the-vs-code-extension)
10. [What stays in VS Code](#10-what-stays-in-vs-code)
11. [Open questions](#11-open-questions)

## 1. Purpose and audience

A TomSpecs project is worked through with tools, not on paper. The
specification is a typed object model; review happens inside the documents;
a process engine moves the project through its steps and gates; agents do most
of the writing. This document says which tool does what, how the tools fit
together, and where the tooling is going.

It is written for:

- **the product owner**, who decides where the tooling goes;
- **the agents** working a TomSpecs project, who need to know which tool
  serves a step;
- **the developers** of the tools in the quests that build them: vscode_extension
  (the VS Code extension), ai_runtime (the shared AI runtime), tom_forge (Tom
  Forge, Webforge's shell and quest applications, `tom_specs_editor`), webwork
  (Webwork) and tom_specs (the code stack and the processes).

Two words used throughout:

- **Today** means built and in use.
- **Planned** means decided or designed, not yet built. A planned item names
  the quest that owns it.

## 2. The tool landscape at a glance

```mermaid
flowchart TB
  subgraph Today["Today"]
    VSC["VS Code extension<br/>MD Browser · PROCESS view · queue and runs<br/>agents · tomAi_* tools · MCP server"]
    BIN["Bundled binary<br/>tomspecs"]
    TSRT["SOM TypeScript runtime<br/>(vendored)"]
    ED["tom_specs_editor<br/>(model-driven authoring)"]
    MDE["tom_md_editor<br/>(review engine)"]
  end
  subgraph Planned["Planned"]
    RT["Shared AI runtime<br/>process engine · queue · sessions · tools · MCP"]
    WF["Webforge<br/>development shell · quest applications · Webwork"]
    WW["Webwork<br/>Review area · review consolidation"]
    RC["Runtime remote control"]
  end
  STACK["TomSpecs code stack<br/>model · nine SOM runtimes · tomspecs CLI · CodeSpecs · IR Specs"]
  FILES[("Project files<br/>TomSpecs documents · review folders · gates<br/>_ai: todos · process state · trails")]

  VSC --> TSRT --> STACK
  VSC --> BIN --> STACK
  ED --> STACK
  MDE --> STACK
  ED -. agent via VS Code bridge .-> VSC
  VSC <--> FILES
  RT -. replaces the engine in .-> VSC
  WF --> RT
  WW --> RT
  RC --> RT
  WF --> ED
  RT --> STACK
  RT <--> FILES
```

| Component | Where | Role | State | Owner |
| --- | --- | --- | --- | --- |
| VS Code extension | `tom_ai/vscode/tom_vscode_extension` | The tool the process is worked in: MD Browser, process engine, queue, lanes, sessions, agents, products and releases, more than 300 `tomAi_*` tools, MCP server | today | vscode_extension |
| MD Browser | in the extension | Renders documents; answers, comments, marks, Grill me / Explain; Finish review round and gate buttons | today | vscode_extension |
| Bundled binary | the extension's `bin/<platform>/` | `tomspecs`, compiled from `tom_specs_clitool`: every CLI tool as a command | today | tom_specs, vscode_extension |
| TomSpecs code stack | `tom_ai/ai_build/` | The model, the nine SOM runtimes, the CLI tools, CodeSpecs, IR Specs, the conformance corpus (§4) | today | tom_specs |
| `tom_specs_editor` | `tom_ai/modules_forge/tom_specs_editor` | Model-driven authoring of a TomSpecs document; in Webforge an "Open With" choice for `*.tomspecs.yaml` | today (authoring) | tom_forge |
| `tom_specs_document_editor` | `tom_ai/modules_forge/tom_specs_document_editor` | `tom_specs_editor`'s document editor as a package of its own, without the Forge shell: the full TomSpecs editor, with the SOM §11.9 review notation, searches, collapsing and reading views, hosted by `tom_specs_editor` and Webwork on every platform | planned (wave 1b1) | tom_forge |
| `tom_md_browser_editor` | `tom_ai/modules_forge/tom_md_browser_editor` | The MD Browser as a Dart component (webwork D39's route 2): Markdown with the review notation, decided through the SOM runtime | planned (wave 1b1) | tom_forge |
| `tom_md_editor` | `tom_ai/modules_forge/tom_md_editor` | Markdown editor with a review engine: marks accepted and rejected, comment blocks, through the SOM runtime | today | tom_forge |
| Shared AI runtime | planned in `tom_ai/vscode/` | The extension's engine as a runtime of its own; every host attaches to it | planned | ai_runtime |
| Webforge | `app_webwork/tom_webwork_webforge` | Tom Forge's development shell, one quest application per quest, and Webwork | frame today; quest applications planned | tom_forge, webwork |
| Webwork | `app_webwork/` | Documents application; the Review and Team Review areas where TomSpecs documents are reviewed and consolidated, also by reviewers without git access | application today; Review areas planned (wave 1b1) | webwork |
| Runtime remote control | not placed | One view of every runtime on every host, with control | idea | ai_runtime |

## 3. Today's setup: the VS Code extension carries the process

Every TomSpecs project is worked in the VS Code extension today. Tom UAM, the
first project, went through Phases 1 and 2 and is in Phase 3 with it. The
process runs up to Phase 4 with full tool support, and its release tools serve
Phase 0, every review round, the take-in and replay, the dependency update, the
test derivation check and the release phase R (§3.4, §7); Phases 6 and 7 have
their steps defined (§5) but no TomSpecs-specific tools.

### 3.1 The MD Browser

The MD Browser renders a Markdown document — a TomSpecs rendition, a step's
working file, a gate report — and lets the user work in it:

- answer question blocks in place, with option buttons, the recommended option
  prefilled, and navigation through the unanswered ones;
- write and edit comment blocks;
- accept or reject inline marks, with change times and a "changed since"
  filter;
- consolidate a merged team review: authors, votes, conflict blocks, the team
  answer;
- ask an agent to *Grill me* on a question or *Explain in detail*; a proposed
  answer comes back for Accept, Edit or Discard (plain Markdown).

The notation is SOM §11.9. An agent can open a document with buttons
(`tomAi_askInMdBrowser`). **Finish review round** confirms a review step, moves
the process and queues the next step's prompt. The gate-decision buttons take a
gate's decision in one click.

### 3.2 The process engine and the PROCESS view

The engine reads a process definition from `_ai/processes/<id>/`. Every
process runs on a todo: its position, its whole process stack, its variables
and the lane its queue items go to are the todo's process entry, an item of its
`processes` list (`tom_specs_release_cycles.md` §RCY-EXT-PRC). It supports:

- phases, steps and sub-steps; repeatable levels;
- gates with `onFail`, and post-gate todos;
- user-action steps, decision steps, and conditions (`when:`, judged by an
  agent where needed);
- subprocesses and branches on a stack, with inputs and outputs, and follow-up
  processes;
- state-only processes: a flow facet whose status and history live in the
  todo's process entry, moved with `tomAi_setFlowStatus`;
- process items, which run a whole process on its todo step after step.

The PROCESS view shows one todo's process, the focus process, and moves it:
**Proceed** queues the step's prompt and moves on once that prompt and what it
queued are done; **Decide…** takes the decision after a gate, a phase end or a
repeatable level (`tom_specs_release_cycles.md` §RCY-EXT-PRV). *Start
process…* in the todo panel, or `tomAi_startProcess`, puts a process on a todo.
The process editor and the branching editor edit definitions.

### 3.3 Runs, queue, sessions and agents

- **Runs are lanes** of the queue: each with its settings, sessions
  (`<session>@<run>`), chat variables and default role, and no position of its
  own; one lane carries several todos' processes. Every quest has the standard
  lanes `default`, `planning`, `quest-keeper` and `quest-master`, and every
  release in work its release lane `rel-<product>-<x>_<y>_<z>`
  (`tom_specs_release_cycles.md` §RCY-EXT-LAN).
- **The queue** sends each lane's prompts in order, the lanes in parallel:
  walks over a todo group (`<prefix>*`), todo, group and process items,
  pre-prompts and follow-ups, done notifications to any quest, lane or session,
  waits for the user and for background work. A `decision-needed` todo holds
  the walk.
- **Sessions** keep a conversation: continued, per prompt or per queue
  iteration, each with its profile and its own trails and memory.
- **Agent transports:** the Claude Agent SDK, the direct Anthropic API,
  Copilot, local models and VS Code's language models. Agents reach the tools
  through the extension's MCP server.

### 3.4 The spec, CodeSpecs and check tools

About 45 `tomAi_spec*` tools read and write TomSpecs documents through the
vendored SOM TypeScript runtime: outline, sections, search, edits (also as
marked changes, and as an atomic batch), validation, rendering and conversion,
the review annotations, `answers.md` files, and team review rounds (create,
status, merge, decide conflicts). Further tool sets:

- **process checks** over the bundled `tomspecs` (`:spec-*`): required fields,
  question and feature registers, Project Idea coverage, the authorization
  cross-check, model coverage, answer import
  (`tom_specs_clitool/doc/process_checks.md`);
- **the status matrix** (`tomspecs :spec-status`): every document of a spec
  root in the document quality sequence, with its open annotations, last
  review round and gate, written to `<spec-root>/quality/status.md` and shown
  in the MD Browser; `--summary` gives the lines a commit message carries;
- **CodeSpecs (Phase 4):** areas, routing, extracts, the Stage A gate,
  verdicts, the todo tree, the step context, validation (bundled
  `tomspecs :codespecs-validate`), tracing, mapping the IR to code
  (`tomspecs :ir-map`),
  status and runbooks;
- **plain Markdown:** DocSpecs sections and question blocks in any `.md`, used
  for the process' own working documents;
- **the release tools:** the release commands of the bundled `tomspecs`, run
  by the extension's release tools on a release named `<product>@<version>`,
  never by a path (the table below).

The release commands take every document, folder and git reference as an
argument and assume no layout; the extension's tools follow the
`<product folder>/releases/<version>/` convention and pass the paths
(`tom_specs_release_cycles.md` §RCY-FLD-ARG). Each command's options, reads,
writes and refusals are in the clitool's documents: `doc/release_tools.md`
(release folders, round end, section history, diff, impact set, release
report, change set, merge, take-in, replay, dependency update, candidates
sync), `doc/process_checks.md`, and the README's command table "The `tomspecs`
binary"; each tool's arguments and refusals are the extension's
`doc/llm_tools.md` (sections 4.23c to 4.23e, and the long forms in its
section 10), its views and
pages `doc/releases_and_collaboration.md` and `doc/quick_reference.md`.

| `tomspecs` command | What it does | Extension tool |
| --- | --- | --- |
| `:spec-release-create` | A release folder created from its base release's folder: documents copied with heading change ids stripped, a new `PRM` with the base's open state | `tomAi_createReleaseFolder`; `tomAi_startRelease` runs it as the release start's first step (then the release todo, lane and lease) |
| `:spec-round-end` | A review round ended: the round change report, then the release change marks removed | `tomAi_specRoundEnd` |
| `:spec-section-history` | One section's history through a release, from its round reports | `tomAi_sectionHistory`; the MD Browser's section-history badge |
| `:spec-diff` | The semantic diff of two versions of a specification | `tomAi_specDiff` |
| `:spec-impact-walk`, `:spec-impact-set` | The impact walk of the documents; the impact set from the walk and the verdicts, with the generated part of its evaluation | `tomAi_specImpactWalk`; `tomAi_releaseImpact` |
| `:spec-release-report` | The release change report: the round reports, the base-to-release report, the completeness check, the generated artefacts | `tomAi_releaseReport` |
| `:spec-change-set` | The change set written into the `PRM` | `tomAi_planChangeSet` |
| `:spec-merge` | The three-way merge of two versions of a specification against their common base | none of its own: the take-in and the merge driver merge with it |
| `:spec-take-in` | Another line's released release taken into a release in work, up to the end of its Phase 3 | `tomAi_takeIn` |
| `:spec-replay` | Another line's released release replayed as a new patch release, or recorded as owed | `tomAi_replay` |
| `:spec-dep-check` | The dependency double check: the `PRM`'s dependency changes and change items against the todo files | `tomAi_checkDependencies` |
| `:spec-dep-update` | The dependency update: file, back-sync, check, the planning state into the `PRM` | `tomAi_syncDependencies`, `tomAi_fileDependencyChanges`, `tomAi_addDependencyChange` |
| `:spec-candidates-sync` | The candidates group kept level with the specification's open scope | `tomAi_syncSpecTodos` |
| `:spec-sync-check`, `:spec-sync-agree` | The shared sections checked against each partner; the agreed versions written | `tomAi_checkSyncPoints` |
| `:spec-consolidate` | The consolidation of a major: what its released releases delivered | `tomAi_consolidate` |
| `:spec-major-baseline` | The history reset at a major and the clarification merge | `tomAi_majorBaseline` |
| `:spec-release-view` | What the documents say for a release, filtered by the features it delivers | `tomAi_releaseView` |
| `:spec-release-notes` | A release's notes | `tomAi_releaseNotes` |
| `:spec-trace` | A change item traced to its sections, areas, code and tests, or a section back to its items | `tomAi_specTrace` |
| `:spec-derivation-check`, `:spec-suite-check`, `:spec-regression` | The defect checks: tests derived from criteria, examples and clarifications; the tests mapped to clarifications in the suite; the regression against the base release's frozen baseline | `tomAi_defectCheck` |
| `:spec-red-green` | A defect item's regression tests run on the base and on the release | `tomAi_defectRedGreen` |
| `:spec-merge-driver` | The git merge driver of `*.tomspecs.yaml`, its registration and the merged renditions (§4.4) | none: registered by hand per clone |
| `:spec-root-migrate` | A spec root in the layout before releases moved into its first release folder (§4.5) | `tomAi_migrateSpecRoot` |

Around the commands, the extension's release tools plan and run the release
itself: the release todo (`tomAi_createReleaseTodo`, `tomAi_updateReleaseTodo`,
`tomAi_queueReleaseTodo`, `tomAi_releaseTodoAction`, `tomAi_getReleaseState`),
the release lease (`tomAi_claimReleaseLease`), the candidates
(`tomAi_planReleaseCandidates`, `tomAi_proposeChangeItem`,
`tomAi_decideCandidate`), the release branches (`tomAi_createBranch`,
`tomAi_mergeBranch`) and the issues of a release (`tomAi_issueClosingSteps`);
the families are listed in `tom_specs_release_cycles.md` §RCY-EXT-PAG.

`doc/tomspecs_agent_workflow.md` in the extension is the recipe an agent
follows.

### 3.5 Asking, notifications and overviews

- `tomAi_askUser` asks numbered questions with choice buttons; a choice can
  start a subprocess or move the process. Asking tools wait without a deadline.
- One open question per run, shown in a "Waiting for you" panel; Telegram
  carries questions and answers per quest.
- The RUNS view shows every run of every window on the machine; a notification
  log keeps events across windows.
- A step that waits for the user — a review round's *Finish review round*, a
  gate's decision — first notifies (`tomAi_notifyUser`: a VS Code toast, and
  Telegram when it is set up), naming the step and the run.

### 3.6 A review round as it runs today

```mermaid
sequenceDiagram
  actor U as User
  participant PV as PROCESS view
  participant Q as Queue
  participant A as Agent
  participant T as tomAi_spec* tools
  participant MB as MD Browser
  U->>PV: Proceed
  PV->>Q: step prompt + process-move marker
  Q->>A: prompt (session of the run)
  A->>T: write the document, add questions
  A->>T: write the step folder (answers.md, review document)
  A->>MB: askInMdBrowser (Finish review round)
  MB->>U: document with questions, comments, marks
  U->>MB: answers, comments, accepts or rejects marks
  U->>MB: Finish review round
  MB->>PV: step confirmed, process moves on
  PV->>Q: next step's prompt
```

### 3.7 What today's setup does not cover

- **Phases 6 and 7, and the hand-over.** Their steps exist; no TomSpecs tool
  serves implementation or acceptance against the QAP, and the deployment
  after the release phase belongs to the product's deployment process
  (`tom_specs_release_cycles.md` §RCY-PTH-REL). The test derivation and the
  release phase have their checks (§7).
- **Reviewers without VS Code.** A team review hands out copies as files in
  its review folder (`reviews/<review>/`: `round-<n>/outbound/base/` out,
  `returned/<member>/` back, SOM §11.9.9 *The review folder*); the user
  carries them out and back. Webwork's Review areas are planned for them
  (§6.3).
- **Status across a specification.** The status board of
  `tom_specs_project_flow.md` §PF-ITR-DSQ is `tomspecs :spec-status`
  (`<spec-root>/quality/status.md`, derived each run, never stored); the
  quality dashboard of `tom_specs_project_flow.md` §PF-GAT-EVD is not built.
- **Supervision across machines.** The RUNS view covers one machine.
- **Live verification.** The extension's TomSpecs features have unit tests;
  their live checks by the user are open in the vscode_extension quest.

## 4. The TomSpecs code stack under every tool

Every tool reaches the same stack, in `tom_ai/ai_build/`. The model is the
single source; the nine runtimes are generated from it and kept in agreement by
the conformance corpus, so any host that reaches any runtime gets the same
answers.

### 4.1 The packages and what each gives the tools

| Package | What it gives the tools | Reached by |
| --- | --- | --- |
| `tom_specs_core` | The annotations the model is written in | the generators |
| `tom_specs_model` | The typed model of every TomSpecs document; its version is the model version | the generators only; front ends use the generated runtimes |
| `tom_som_dart_runtime` + `tom_som_dart_v0` | Documents, validation, the review API, answers, the review merge, the CodeSpecs extract and gate, generation units (SOM §9, SOM §11.9) | in-process Dart: the CLI tools, `tom_specs_editor`, `tom_md_editor`, `tom_spec_engine` |
| `tom_som_typescript_runtime` + `_v0` (and six further language pairs) | The same API in TypeScript, Python, JavaScript, Java, Go, Rust, C and C++ (SOM §17) | the VS Code extension vendors the TypeScript pair |
| `tom_som_conformance` | The corpus and golden logs that hold the nine runtimes to one behaviour | `testkit :test` (the SOM packages' suites, the golden and conformance families), `buildkit :check --rule som` |
| `tom_specs_clitool` | The generators, the validators (`:spec-validate`), the process checks (`:spec-*`), answers extraction, CodeSpecs validation, IR Specs, the documentation gates | the bundled `tomspecs` in the extension; `tomspecs` after `dart pub global activate tom_specs_clitool` |
| IR Specs (in the clitool) | Phase 4's product: the IR, its mappers (`dart-tom`, TypeScript web and mobile clients and Hono server, Go, Java + Spring Boot, C# + ASP.NET Core) and standard emitters (OpenAPI, JSON Schema, ICU, AsyncAPI, Markdown) | `tomspecs :ir-*`; `tomAi_specCodeSpecsMap` |
| `tom_code_specs`, `tom_core_codespecs` | The `Cs*` annotation family; the CodeSpecs authorities (mapping, derivation contract, IR format) | generated code; `tomspecs :codespecs-validate`; the extension's CodeSpecs resources |
| `tom_spec_engine_scripting` | The scripting plane alone: scopes, search, the `doc_*` / `file_*` / `script_*` tools (`llm_and_d4rt_tools.md`) | `tom_specs_document_editor`, `tom_specs_editor` |
| `tom_spec_engine` | The memory plane and the agent substrate over the scripting plane (`llm_and_d4rt_tools.md`) | `tom_specs_editor` |
| `tom_specs_reviewer` | Structural review of the model itself — a methodology tool, not a project tool (`tom_specs_reviewer_specification.md`) | developers of the model |
| `tom_doc_specs`, `tom_doc_scanner` | DocSpecs schema validation of Markdown renditions | the schema tier of validation |

### 4.2 The single `tomspecs` binary

All CLI tools are commands of one binary, `tomspecs`, on `tom_build_base`
(`tom_specs_clitool/bin/tomspecs.dart`, the package's only entrypoint):
`:spec-validate`, `:codespecs-validate`, `:ir-map`, `:gate-format`,
`:som-generate`, …; several commands in one call stop at the first failure.
Every command runs in the binary's own process — no command starts another of
the package's tools — and all formatting goes through the linked `dart_style`.
The processes, the scripts, the documents and the VS Code extension call these
commands, and the extension bundles `tomspecs` as its one TomSpecs binary.
The command table with every command's options is the clitool README's
"The `tomspecs` binary".

### 4.3 Renditions and linked sections

Two parts of the stack shape what every front end shows:

- **The reading view**: the `*.tomspecs.yaml` / `*.tomspecs.md` names, a
  reading notation owned by DocSpecs, form tables in the standard rendition,
  and readable renditions with their merge back (`tomspecs :spec-readable`,
  `tom_specs_clitool`'s `doc/process_checks.md`), rendered in the MD Browser
  and read in the document editor (`tom_specs_editor_specification.md` §13).
- **Linked sections**: the link annotations of the model
  (`tom_specs_model_rules.md` §9.7), the validation of a project's document set
  and the operations that keep the places it shares level — the sync report,
  backfill, prefill and derived fields (`tomspecs :spec-sync-report`,
  `:spec-backfill`, `:spec-prefill`, `:spec-derive-fields`, each with its
  extension tool).

### 4.4 Merging specifications in git

When git merges two branches of an application repository, a line merge of a
`*.tomspecs.yaml` can produce a file that no longer reads, or one that reads
but holds a mix nobody wrote. The merge driver `tomspecs :spec-merge-driver`
merges the three versions git passes it as documents, with the runtime's
three-way merge of `:spec-merge`: by section and list-item id, form field and
content value, embedded YAML by key. Each side is read with its own model
stamp, and the result is written with the newer one, so a field only one model
version has comes from the side that has it. A fragment file is merged as a
document of its own.

- **Clean:** the merged YAML is written into ours and git continues.
- **A value changed differently on both sides:** the value keeps its base and
  a conflict block `X-<n>` beside it carries both sides; git reports the file
  as conflicting, and the block is decided later, as a review round's blocks
  are (`tomAi_specDecideConflicts`).
- **Change marks** and their change-item tokens are kept as each side wrote
  them; **heading change ids** are merged as sets.
- **A side that does not parse** (for example a file with leftover conflict
  markers) is merged as text by `git merge-file`, markers and all, and the
  reason is printed.

**Renditions are never merged:** `*.tomspecs.md merge=ours` keeps ours, and
the renditions of the merged documents are regenerated from the merged YAML,
by the opt-in local `post-merge` hook or by hand with
`tomspecs :spec-merge-driver --render-merged --repo <dir>`. Then they are
committed.

**Registration** is a manual step per clone, like the `_ai` merge drivers;
nothing is installed globally and nothing is scheduled.

| Command | What it does |
| --- | --- |
| `tomspecs :spec-merge-driver --install --repo <dir>` | Adds `*.tomspecs.yaml merge=tomspecs` and `*.tomspecs.md merge=ours` to the repository's `.gitattributes` (committed by you), and writes `merge.tomspecs.name` / `merge.tomspecs.driver = tomspecs :spec-merge-driver %O %A %B %P` and the `merge.ours` driver (`true`, unless one is set already) into the clone's local git config. Idempotent. |
| `tomspecs :spec-merge-driver --install-hook --repo <dir>` | Writes the local `post-merge` hook that runs `--render-merged`; a hook that is not this one is left as it is. A local hook runs on the developer's machine only. |
| `tomspecs :spec-merge-driver --check --repo <dir>` | Reports what is missing: the attributes, the local config, `tomspecs` on `PATH`; and whether the hook is installed. |
| `tomspecs :spec-merge-driver --uninstall --repo <dir>` | Removes the local config and the hook; `.gitattributes` stays as committed. |
| `tomspecs :spec-merge-driver --render-merged --repo <dir> [--from <rev>]` | Regenerates the renditions of the `*.tomspecs.yaml` the merge changed (`--from` `ORIG_HEAD` to `HEAD`). |

### 4.5 Moving a spec root into the release layout

A product specified before release cycles keeps its spec root in one layout:
`documents/`, the phase folders with their step folders, `gates/`,
`quality/`, `checks/` and `README.md`. With releases every release has a
folder of its own, `releases/<version>/`, holding these folders and its
release document (`tom_specs_release_cycles.md`); the files of §8 lie in that
folder from then on, and the README stays at the spec root. The move is made
once, by a tool rather than by hand: `tomspecs :spec-root-migrate --spec-root
<folder> --version 1.0.0 --product <id> [--refs <folder>…] [--providers
<file>] [--commit]` (the version is the initial development's, `<major>.0.0`; the
command assumes none).

- The folders move with `git mv`, so their history follows, and stay byte for
  byte; the release document of the initial development is written beside
  them, with the providers the extension computes from the open dependency
  todos, and with the release values the Blueprint still holds.
- The references to the moved paths are rewritten in the spec root's README
  and in the folders given as `--refs` (a quest folder, a guideline folder):
  Markdown links and plain path mentions. A step folder's `revision.md`
  records a commit and is left alone.
- The command checks that the documents give the same findings before and
  after, that every moved file is a pure rename, and that no reference to an
  old path is left.
- The links of moved Markdown files that leave the moved folders no longer
  resolve once the files move. Once the checks pass, a second step writes
  them relative to the moved file, to the same target, in a change of its
  own, so the migration's history stays pure renames.
- The release folder gets its idea folder `ideas/` (`tom_specs_release_cycles.md`,
  the release folder), named in the README's layout table. The command does
  not look for idea documents: a spec root in today's layout keeps them in
  different places or none, so they are moved into `ideas/` by hand, once,
  after the migration.
- It makes two commits: the migration, then the relinked links. With
  `--commit` the command makes them, by path in each repository it changed;
  without it the first step is staged and the second left in the working
  tree, for whoever runs it to commit in that order. A repository whose
  working tree is not clean is refused, so the first commit holds the
  migration alone.

## 5. The processes the tools run

The processes in `_ai/processes/` a host runs for TomSpecs work. Every
process runs on a todo, in a lane (§3.2, §3.3).

| Process | What it is for | Shape |
| --- | --- | --- |
| `tom_specs` | One process for every run of an application's life: the initial development and every release (patch, minor, major, emergency). It runs on the release's release todo (`group_kind: release`), in the release lane `rel-<product>-<x>_<y>_<z>`; its run parameters (`release-kind`, `release-version`, `release-line`, `release-path`, `release-folder`, `active-change-items`, …) are the todo's process entry | Phase 0 (release start, planning and impact) on every run; then one of four paths — the initial development (Phases 1–8), the full path (the Phases 1–7 the change set touches), the short path (Phase S), the emergency path (Phase E) — and the release phase R, which every path shares; gates G0–G8, GS, GE and GR with their checklists (`tom_specs_gate_checklists.md`); the Phase 2 and 3 step plan with step folders. The paths: `tom_specs_release_cycles.md` §RCY-PTH; where the process state lives: `tom_specs_release_cycles.md` §RCY-EXT |
| `tom_specs_take_in` | Another line's released release taken into a release in work (`tomAi_takeIn`), a subprocess started from a step of Phases 0–3 of `tom_specs` | One step (merge, conflicts, `takenIn`, `repeatFrom`) and its review; the step that started it goes on or moves back to `repeatFrom` |
| `team_document_review` | A review round by a team, started as a subprocess from a review step | Distribute (prepare, collect, check) and consolidate (merge, review, iterate, hand back) |
| `release-master` | The release master of a release's lane: the release's message, event and check items, one prompt each, between the release's process steps | One step in five points: read, classify, read the release state, answer or act or escalate, record |
| `negotiation`, `pull-request`, `candidate`, `tracking` | State-only processes on todos (a flow facet `<id>.flow.yaml`, no prompts): a dependency change negotiated with a provider, contributed as a pull request, a candidate proposed or accepted, the requester's view of a request (`tom_specs_release_cycles.md` §RCY-DEP-PRC) | Statuses, transitions and an end mapping onto the todo's core status; moved with `tomAi_setFlowStatus`, read with `tomAi_getTodoProcesses` |
| `idea_to_todos` | From an idea to filed todos in the quests it affects | Idea, blueprint, deepening, todos; four gates |
| `process_design` | Designing or revising a process, this one included | Intent, design, generation; three gates |

Every step prompt plans rather than does: it prepares its files, creates the
step's todos, and queues one walk per todo group plus a closing item.

**What a host must provide to run them:**

1. **A process engine** with processes on todos, the position stack,
   conditions, decision steps, gates with `onFail`, post-gate todos,
   subprocesses with inputs and outputs, and state-only processes.
2. **A queue** of lanes with todo walks, process items, named sessions, and a
   pause on `decision-needed` todos.
3. **User-action steps:** "your turn" and confirm-done.
4. **The template engine:** file includes, chat variables, run parameters, and
   the Assist prompts (Finish review round, gate decision, Grill me, Explain).
5. **Chat variables per lane**, with `process-subject`.
6. **Asking:** questions with choices; documents with Finish review round, gate
   and decision buttons.
7. **The MD Browser:** answering, commenting, marks, Grill me / Explain,
   document links per step.
8. **The annotation, spec, team-review, CodeSpecs and release tools** (§3.4),
   with the bundled `tomspecs`.
9. **Todo tools:** id generation, cross-quest todos, reference todos,
   `blocked_by`, products, and the release todo with its release phase todos.
10. **Process authoring:** validation, writing a definition, the process
    editor.
11. **Shell and git** for release branches, clones, commits, the release tag
    and pull requests (closing items).

Today only the VS Code extension provides all eleven.

## 6. The target setup

The VS Code extension is to be replaced, for the most part, by **Webforge** and
**Webwork**, both attached to a **shared AI runtime** that carries the engine.

### 6.1 The shared AI runtime

The extension's engine becomes a runtime of its own (TypeScript), shared by
VS Code, Webforge and Webwork:

- **One runtime per quest.** In VS Code it runs in the extension host; in
  Webforge one process per open quest application, plus one without a quest for
  Webwork's own AI.
- **What moves into it:** the `_ai` stores (todos, process state, sessions,
  trails, queue entries), the process engine with gates, decisions and
  subprocesses, the queue, timers, prompt assembly, the agent transports, every
  tool not bound to an editor — the spec, CodeSpecs and team-review tools
  included — and the MCP server. The SOM packages, the CodeSpecs resources and
  the binaries ship with it.
- **What stays in a host:** the views and webviews — the MD Browser, the
  PROCESS view, the editors — and the answers to the runtime's questions.
- **The wire:** length-prefixed JSON-RPC over loopback TCP. Commands
  (`process.*` for Proceed, Decide and gates; `review.*` for rounds;
  `queue.*`, `session.*`, `todo.*`, `tools.call`, …), one event stream, and
  reverse requests by which the runtime asks its host (ask, pick, ask in a
  document, decide).
- **Two MCP servers:** the runtime's, for collaboration, which reads and writes
  only `_ai`; and the host's, for files, editors and the MD Browser. Tool names
  stay as they are.
- **Coordination between runtimes** goes through the agent-coordination service
  (presence, leases, messages, published endpoints), which today runs in local
  mode.

The runtime is designed and not yet built. Its specification is to be written
with the `tom_specs` process itself, after the extension is feature complete.

### 6.2 Webforge

Webforge is Tom Forge with Webwork added, a desktop application:

- **the development shell** — the Tom Forge application: explorer, search,
  editors, terminal;
- **one quest application per open quest**, laid out like a VS Code window,
  with the views the extension has (PROCESS view, chat, queue, todos, the MD
  Browser counterpart with review and team review, ask panels), each over the
  runtime;
- **Webwork** as a full-screen application;
- **the runtime remote control** (§6.5).

Today the quest applications are frames without views; every view is planned
over the runtime and waits for it.

### 6.3 Webwork's Review: a review host

Webwork is where TomSpecs documents are reviewed and consolidated by people who
do not work in VS Code — business reviewers among them, who have no git access
to the repositories the documents live in. Webwork's own specification of its
review areas specifies two areas, **Review** (the
reviewer's: the reviews waiting for me, their documents, the outline and the
review items) and **Team Review** (the coordinator's: review sets, rounds,
members and their copies, the merged document).

**Wave 1b1** — what Webwork covers as a review host:

- **Review sets:** a set names the documents reviewed together — files,
  Webwork documents and sections, TomSpecs documents in YAML or Markdown — with
  the members and the coordinator.
- **Rounds** on a reviews folder in the documents' own storage (a local folder
  or a GitHub repository), one layout shared by the SOM runtime's round
  operations, the VS Code extension's round tools and Webwork, so a round
  started in one continues in the other. The earlier round-folder layout of
  SOM §11.9.8 is read and converted on first use.
- **Consolidation** per SOM §11.9.8 through `tom_som_dart_runtime`: the
  returned copies merged with the marks' authors and votes, the members'
  individual answers and conflict blocks; conflicts decided in the editor; the
  result applied to the documents.
- **The MD Browser** for Markdown documents, on two routes that look the same:
  the extension's page in a webview, and the Dart component
  `tom_md_browser_editor`, the target on every platform.
- **TomSpecs documents in YAML** reviewed directly, not through their
  rendition, in the **full TomSpecs editor** — `tom_specs_document_editor`,
  `tom_specs_editor`'s document editor taken out of the Forge shell, with the
  review notation, searches, collapsing and reading views
  (`tom_specs_editor_specification.md` §4.5, §23).
- **Copies exchanged as files:** the coordinator exports each member's copy
  and imports the returned file into the round; a member with access to the
  storage writes the copy there directly.

**Wave 1b2** adds **copies through messaging** (Webwork's messaging server,
D40: sent to the members and returned with *Send back*, automatically
tracked) and *Send by email*, and **the assists** — Grill me, Explain in
detail, proposed answers — through Webwork's AI on the shared runtime.

**What stays open.** Webwork cannot run the TomSpecs process itself:
standalone Webwork has no quest integration, so it moves no process step,
passes no gate and confirms no *Finish review round* for a run. A team review
started from a `tom_specs` review step (the subprocess
`team_document_review`) therefore stays the run's: Webwork carries out the
steps that hand copies out, take them back and merge them, over the same round
folder, and the run checks, consolidates with the user and hands back. In
Webforge, a quest process's review documents reach the Review list through
*Review this*, but the answer still goes back through the quest application.
Gate decisions by a reviewer remain open (§11).

### 6.4 `tom_specs_editor`'s place

`tom_specs_editor` is the **model-driven authoring editor**: it knows every
field, its type, its content help and the section it expands, and lets an agent
edit the model with undo and a change log
(`tom_specs_editor_specification.md`). In Webforge it is offered through
"Open With" for TomSpecs documents. Today it does not carry the SOM §11.9
review notation, and it runs no process.

Its document editor is planned as the package `tom_specs_document_editor`
(`tom_specs_editor_specification.md` §4.5), outside the Forge shell and on
every platform, grown into the **full TomSpecs editor** with every review
feature, searches by text, section type and model class, collapsing, reading
views and links (`tom_specs_editor_specification.md` §23). `tom_specs_editor`
and Webwork's Review areas then host the same editor: authoring in Forge, review in either. Its agent is
planned to move from the VS Code bridge onto the runtime.

### 6.5 The runtime remote control

The remote control is one view of every runtime on every host: questions,
decision-needed todos, queue state, runs, errors — with control: queue walks,
start and pause runs, Proceed, Decide and gates, answer questions, review
documents in an MD Browser editor with the result going back to the process
that sent it. It is planned as part of Webforge first, then as mobile and
desktop apps, reaching runtimes through the coordination service. It is an idea
today.

### 6.6 The target architecture

```mermaid
flowchart LR
  subgraph Hosts["Hosts (UI)"]
    VSC2["VS Code extension<br/>views, MD Browser"]
    QA["Webforge quest application<br/>views, MD Browser counterpart"]
    WWR["Webwork Review area<br/>shared MD Browser component"]
    RC2["Runtime remote control"]
  end
  subgraph Runtime["Shared AI runtime (one per quest)"]
    PE["Process engine"]
    QU["Queue · sessions · transports"]
    TL["Tools · spec and CodeSpecs services"]
    MCP["Runtime MCP server"]
  end
  TAC["Coordination service"]
  STK["TomSpecs code stack<br/>SOM runtimes · tomspecs"]
  F[("_ai and project files")]

  VSC2 <-->|in-process| Runtime
  QA <-->|JSON-RPC| Runtime
  WWR -->|documents, rounds| F
  RC2 -->|endpoints| TAC
  TAC <--> Runtime
  TL --> STK
  Runtime <--> F
```

### 6.7 The process engine across runtimes

```mermaid
sequenceDiagram
  actor U as User
  participant H as Host (VS Code or Webforge)
  participant R as Runtime of the quest
  participant A as Agent
  U->>H: Proceed
  H->>R: process.proceed
  R->>A: step prompt (queue lane of the run)
  A->>R: tools (spec, todos, files)
  R->>H: askInDocument (Finish review round)
  H->>U: document with questions
  U->>H: answers, Finish review round
  H->>R: reply
  R-->>H: event: process moved
```

## 7. Per phase and activity: which tool, today and planned

### 7.1 Per phase

The phases and paths are those of `tom_specs_release_cycles.md` §RCY-PTH. In a
release in work every spec write tool writes release change marks naming the
active change items, and every review round ends with `tomAi_specRoundEnd`;
the rows below do not repeat it.

| Phase | Today | Planned |
| --- | --- | --- |
| 0 Release start, planning and impact | VS Code extension: the release start (`tomAi_startRelease`); a major's baseline and stage plan (`tomAi_majorBaseline`, `tomAi_consolidate`); planning (`tomAi_planReleaseCandidates`, `tomAi_planChangeSet`, `tomAi_syncDependencies`, `tomAi_checkDependencies`); intent rounds as question rounds; the impact walk and impact set (`tomAi_specImpactWalk`, `tomAi_releaseImpact`); the CodeSpecs query and trace tools | Runtime and quest application |
| 1 Project Idea | VS Code extension: question rounds, MD Browser | Runtime, quest application |
| 2 Solution Blueprint | VS Code extension: spec tools, MD Browser review, team review, process checks, set validation (`tomAi_specSyncReport`), gates | Runtime, quest application; reviewers in Webwork's Review area; the reading view |
| 3 Detailed Specifications | as Phase 2, over twelve documents; prefill, backfill and derived fields (`tomAi_specPrefill`, `tomAi_specBackfill`, `tomAi_specDeriveFields`); a take-in from another line (`tomAi_takeIn`, Phases 0–3) | as Phase 2 |
| 4 CodeSpecs | VS Code extension: the CodeSpecs tools over the bundled `tomspecs`; the trace of a change item (`tomAi_specTrace`) | Runtime with `tomspecs`; extract and IR comparison for changes |
| 5 Test Derivation | `testkit` from the agent, with its expected-to-fail convention for the tests a change makes false (`(FAIL <change-id>)`, `testkit :expected-fail`, the archive `test/archived/<change-id>/`); the derivation check (`tomAi_defectCheck` `derivation`) | Runtime |
| 6 Implementation | agent work; a defect item's red-green evidence (`tomAi_defectRedGreen`) | open |
| 7 Application Candidate | steps defined; the gate checks every defect item's evidence; no TomSpecs tool of its own | open |
| 8 Release Candidate | steps defined; no TomSpecs tool | open |
| S Short path | as Phases 1–3 for the sections the impact set names, then the delta, tests and implementation as Phases 4–6; the derivation check and the regression at S2 and gate GS (`tomAi_defectCheck`) | as those phases |
| E Emergency path | as Phase S for the emergency's items, the derivation check at E3, the regression at gate GE (`tomAi_defectCheck`); the release as Phase R | as those phases |
| R Release | the regression and suite check (`tomAi_defectCheck` `regression`, `suite`; the frozen baseline with `freeze`); the release change report (`tomAi_releaseReport`); the release notes and view (`tomAi_releaseNotes`, `tomAi_releaseView`); the dependency update; the tag and merge (`tomAi_mergeBranch`); the issue closing steps (`tomAi_issueClosingSteps`) | Runtime |

### 7.2 Per activity

| Activity | Today | Planned |
| --- | --- | --- |
| Authoring | Agent through the `tomAi_spec*` tools; the user in the rendition or YAML; `tom_specs_editor` for model-driven editing | `tom_specs_editor` in Webforge; the tools in the runtime |
| Question rounds | `tomAi_askUser`; question blocks answered in the MD Browser | Asks as runtime requests answered by any host; Webwork for reviewers |
| Review | MD Browser; team review rounds with files carried by hand | MD Browser counterpart in Webforge; Webwork's Review area and review consolidation; the shared component |
| Gates | Gate prompts and checklists; gate buttons or Decide… | The same through the runtime in any host; gates taking in answers and recommending; the gate layout |
| Process engine and lanes | VS Code extension | Runtime |
| Queue and agents | VS Code extension | Runtime |
| CodeSpecs and IR | Extension tools over the bundled `tomspecs` | Runtime over `tomspecs` |
| Release planning | RELEASE PLANNING page, CANDIDATES and INCOMING REQUESTS views; `tomAi_planReleaseCandidates`, `tomAi_planChangeSet`, `tomAi_proposeChangeItem`, `tomAi_decideCandidate`, `tomAi_syncSpecTodos` | Runtime |
| Impact | `tomAi_specImpactWalk`, `tomAi_releaseImpact` (`tomspecs :spec-impact-walk`, `:spec-impact-set`) | Runtime |
| Round end | `tomAi_specRoundEnd` (`tomspecs :spec-round-end`); a section's history from the round reports (`tomAi_sectionHistory`, the MD Browser's badge) | Runtime |
| Take-in | the `tom_specs_take_in` subprocess with `tomAi_takeIn` (`tomspecs :spec-take-in`), its conflicts decided with `tomAi_specDecideConflicts` | Runtime |
| Replay | `tomAi_replay` (`tomspecs :spec-replay`) | Runtime |
| Dependency update | `tomAi_syncDependencies`, `tomAi_fileDependencyChanges`, `tomAi_addDependencyChange`, `tomAi_checkDependencies` (`tomspecs :spec-dep-update`, `:spec-dep-check`); shared sections with `tomAi_checkSyncPoints`; the DEPENDENCIES view | Runtime |
| Release report | `tomAi_releaseReport` (`tomspecs :spec-release-report`), `tomAi_releaseNotes`, `tomAi_specDiff` | Runtime |
| Status and supervision | PROCESS and RUNS views (one machine); the status matrix per specification (`tomspecs :spec-status`); RELEASES, RELEASE EXPLORER and the WORKSPACE RELEASE MAP (`tomAi_getReleaseState`, `tomAi_getReleaseMap`) | The runtime remote control; the quality dashboard (§11) |

## 8. Data and files every tool shares

Whatever the host, the tools share files, not memory. The rule that keeps two
writers apart: one implementation writes `_ai` (today the extension, later the
runtime), and documents are written through the SOM runtimes with a revision
check, refused when the file changed since it was read.

A product's specification lives in its **release folders**,
`<product folder>/releases/<version>/`, one per release; a release folder is
what the tools call a spec root (`tom_specs_release_cycles.md` §RCY-FLD-LAY),
written `<release>` below. The product folder holds the product's `README.md`
with its table of releases. A spec root in the layout before releases holds the
same folders directly until it is moved (§4.5). A released folder is the record
of its release and is never written again (`tom_specs_release_cycles.md`
§RCY-FLD-REC).

| Data | Where | Written by | Read by |
| --- | --- | --- | --- |
| Release folder | `<product folder>/releases/<version>/`, created from its base release's folder (the initial development's without a base) | `tomspecs :spec-release-create` (`tomAi_createReleaseFolder`, `tomAi_startRelease`) | every release tool |
| Release document `PRM` | `<release>/<product>.prm.tomspecs.yaml` and its `.md` rendition: the release part, the change set, the providers and dependency changes, the synchronization points, the take-ins, the delivery record | the release start, `:spec-change-set`, `:spec-dep-update`, the spec tools (change items, intent), `:spec-round-end` | every release tool, the release views |
| TomSpecs documents and renditions | `<release>/documents/<project>.<abbr>.tomspecs.yaml` and `.tomspecs.md`, the release's own copy of the specification | spec tools (release change marks in a release in work), `tom_specs_editor`, the user | every tool |
| Idea documents | `<release>/ideas/` (the initial development and a major only) | the process | Phase 1 |
| Review annotations | inside the documents (SOM §11.9) | spec tools, MD Browser, `tom_md_editor` | every review surface |
| Step folders | `<release>/phase<N>_…/<NN_step>/` with `revision.md` (the commit the documents stood at when the step began), `answers.md`, review documents, `consistency.md` — never a copy of the documents | the agent | the user (MD Browser) |
| Round change reports | `<review step folder>/<NN>_Review round <n>/<round>.change-report.md`, one per review round (`<round>` the `--round` given, else the folder's name) | `:spec-round-end` (`tomAi_specRoundEnd`) | `:spec-section-history`, `:spec-release-report`, `:spec-diff` (a round's end commit), the gates |
| Release change report | `<release>/change_report/`: `index.md`, `rounds/<nn>_<round>.change-report.md`, `base-to-release.change-report.md`, `generated-artefacts.md` | `:spec-release-report` (`tomAi_releaseReport`) | the release review, gate GR |
| Impact set | `<release>/impact/`: `walk.json` (the impact walk), `verdicts.yaml` (the change analyst's verdicts), `impact_set.yaml`, `evaluation.md` (its generated part, then the analyst's evaluation), `backlinks.json` (carried from the base), `take_in_<version>.md` (a take-in's overlap report) | `:spec-impact-walk`, the agent, `:spec-impact-set` (`tomAi_releaseImpact`), `:spec-take-in` | every later step, the take-in, the trace |
| Section-history cache | `<release>/.section-history/`, git-ignored, regenerated when a round report is newer | `:spec-section-history` (`tomAi_sectionHistory`) | the MD Browser's section-history badge |
| Test mapping, frozen baseline | `<release>/quality/tests_map.yaml`, `<release>/quality/baseline/`, `<release>/quality/inverted.yaml` | Phases 5 and 6; `:spec-regression --freeze` | the impact set, the trace, the defect checks |
| Check results | `<release>/results/<check>.json` (`dep-check.json`, `sync-check.<partner>.json`, `trace.<item>.json`, …) | the release-wide tools | the DEPENDENCIES view, the RELEASE EXPLORER |
| Agreed versions of shared sections | `<release>/sync/<partner>/<section id>.agreed.tomspecs.yaml` | `:spec-sync-agree` (`tomAi_checkSyncPoints`) | `:spec-sync-check` |
| Consolidation of a major | `<product folder>/consolidation/major-<n>.md` | `:spec-consolidate` (`tomAi_consolidate`) | `:spec-major-baseline`, a major's stage plan |
| Team review rounds | review folder `reviews/<review>/` with `review.yaml` and per round `round-<n>/` (`outbound/base/`, optional `outbound/<member>/`, `returned/<member>/`, `consolidated/` with `merge-report.json`); the state is read from the folder (SOM §11.9.9 *The review folder*); a round folder of the layout before is converted on first use | team-review tools; the members; Webwork's Team Review (planned) | team-review tools, MD Browser; Webwork's Review areas (planned) |
| Gate checklists, reports, evidence | `<release>/gates/`, `<release>/quality/evidence/gates/` (`tom_specs_gate_checklists.md`) | gate prompts | the user, the next gate, `tomspecs :spec-status` |
| Status matrix | `<release>/quality/status.md`, derived from the documents, step folders and gate reports | `tomspecs :spec-status` | the user (MD Browser), commit messages (`--summary`) |
| Process checks data | `<release>/checks/` (`tom_specs_clitool/doc/process_checks.md`) | the project | `tomspecs :spec-*` |
| CodeSpecs extracts, gate record, IR | `<release>/generated-doc/codespecs_extracts/`, `<release>/irspecs/` | CodeSpecs tools | the authoring steps, the mappers |
| Products | `products` of `_ai/quests/<quest>/quest.yaml` (id, name, description, product folder, projects) | PRODUCT MANAGEMENT, the product tools | every release tool |
| Process definitions | `_ai/processes/<id>/` (`<id>.process.yaml`; a flow facet `<id>.flow.yaml`) | process editor, `process_design` | the engine |
| Process state | the todo's `processes` entry: position, stack, variables and lane of a process with prompts; status and history of a state-only process (`tom_specs_release_cycles.md` §RCY-EXT-PRC) | the engine, `tomAi_setProcessState`, `tomAi_setFlowStatus` | every host |
| Todos | `_ai/quests/<quest>/todos.<quest>.todo.yaml` and the quest's other todo files; the release todo and its release phase todos among them | agents, the todo panels | the queue, every host |
| Queue, sessions, trails, memory | `_ai/…` | the engine | hosts |

**The data flow of a team review round:**

```mermaid
flowchart LR
  S["Review step<br/>(tom_specs)"] -->|subprocess| P["team_document_review<br/>prepare"]
  P -->|review.yaml + outbound/base| R[("review folder<br/>reviews/&lt;review&gt;/round-&lt;n&gt;")]
  R -->|outbound copy| M1["Member A<br/>(MD Browser or Webwork)"]
  R -->|outbound copy| M2["Member B"]
  M1 -->|returned/&lt;member&gt;| R
  M2 -->|returned/&lt;member&gt;| R
  R -->|merge into consolidated/: votes, conflicts, answers| C["consolidate<br/>(MD Browser or Webwork Team Review)"]
  C -->|decided document + answers| S
```

## 9. The move from the VS Code extension

The order is set by the product owner:

1. **Finish the extension** to feature completeness, while the `tom_specs`
   process gains its revisions.
2. **The workspace layout** adaptions, which the runtime's design assumes.
3. **Specify the runtime with the `tom_specs` process**, then build it: the
   package, the stores, the engines and transports, the tools and the MCP
   server, the server and its protocol, packaging, two hosts on one quest.
4. **Webforge's quest applications** over the runtime: the client, supervision,
   the host interface, then the views — PROCESS view, chat, queue, MD Browser
   counterpart, team review, the asking surfaces.
5. **Webwork's Review area** with the shared MD Browser component and review
   consolidation.
6. **The runtime remote control.**

Alongside, on the TomSpecs side: the `tomspecs` binary (§4.2), which the
runtime then ships; the reading view and the linked sections (§4.3), which
every surface then renders.

Until the runtime exists, every TomSpecs project runs in the VS Code
extension, and `tom_specs_editor`'s agent reaches Claude Code through a VS Code
window.

## 10. What stays in VS Code

After the move, VS Code remains one host among others: it runs the same
runtime in its extension host, keeps its own views (the MD Browser, the PROCESS
view, the sessions view, the editors) and the editor-bound tools (files, LSP,
diagnostics), served by the extension's own MCP server. Developers keep
working there; the process no longer depends on it.

## 11. Open questions

- **A review round's process connection outside the quest applications.**
  Webwork's Review areas (§6.3) carry rounds, copies and consolidation on
  desktop, web and phone, but they run no process: the steps, gates and
  *Finish review round* of a `tom_specs` run stay with the run's host.
- **One review component or several.** Webwork's D39 settles Webwork's side:
  the extension's page on a webview first, the Dart component
  `tom_md_browser_editor` as the target, shared with Forge's quest
  applications and the remote control, and the full TomSpecs editor for
  TomSpecs YAML. Whether the extension's own MD Browser later moves onto the
  Dart component is not decided.
- **Gate decisions by a reviewer who is not the user.** Nothing models who may
  decide a gate, or how a decision reaches a run from outside the host.
- **A quality dashboard.** The document status board is
  `tomspecs :spec-status`; the quality dashboard and weekly report of
  `tom_specs_project_flow.md` §PF-GAT-EVD are not built.
- **Phases 6 to 8.** Which tools serve implementation, acceptance and the
  release candidate beyond the defect checks (§7.1).
- **Host transports and tools in the runtime.** Whether VS Code's language
  models and Copilot stay host transports, and whether runtime agents see
  editor tools, is open in the ai_runtime quest.
- **Replacing or sitting beside VS Code.** The Webforge plans treat VS Code as
  an equal host; how far the extension's views are retired is not yet planned.

The features proposed to close these gaps — one review component for every
host, review copies that travel without the user, the runtime remote control,
and more — are collected, with their evidence, owners, sizes and
recommendations, in the tom_specs quest's register of tooling suggestions
(outside this package), which also
states what became of the suggestions already carried out (the status matrix,
gate buttons on every gate, notifications when a step waits, step folders
without copies, write tools keeping a document's model version, the
extension-bundle drift report).
