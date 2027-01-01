# TomSpecs Documentation

This is the **single folder for all TomSpecs subject-matter documentation** —
the specification object model (SOM), the multi-language access API, the file
formats, the CodeSpecs mapping, the creation process and the applications built
on them. A subject belongs here when it would still be the same subject if any
one package were deleted, which is why the documentation of tools that live in
other projects (`tom_specs_clitool`, `tom_spec_engine`, `tom_som_conformance`,
…) is here too.

TomSpecs documentation is **two tiers, and this folder is one of them.** The
other is the package tier — each package's `README.md` and its `doc/` folder,
covering how to use *that package's code*: its API, its usage guides, its
samples. [tom_specs_documentation_standard.md](tom_specs_documentation_standard.md)
is the authority for that tier, and it owns the membership test that assigns a
fact to one tier or the other. The two never restate each other: a package
document cites a document in this folder, it does not paraphrase one.

**Nineteen documents plus this index.** Sixteen are in this folder; the two
CodeSpecs documents and the IR Specs document ship with `tom_core_codespecs`,
the package they specify, and are linked there. Each holds exactly one authority and is listed exactly
once below — if two documents could answer the same question, one
of them is wrong. Read the *Authority for* column, not the title: the title says
what a document is about, the authority says what it decides.

Quest bookkeeping — progress logs, todo yamls, session trails — lives in the
quest's own folder outside this package and is deliberately **not** part of this folder. So does
campaign history: these documents state the current design only.

That applies to a document's own header as much as to its prose. A document here
opens with `**Quest:** tom_specs` and a `**Status:**` line saying what it is —
normative, implemented, planned — plus whatever `**Scope:**` / `**Audience:**` /
`**Project:**` lines its subject needs. It carries **no version field and no
revision history**, not even when it is formally sectioned with its own section
ids: git is the revision authority for a file under version control, and a
version number no reader can act on is worse than none. What a document *used to
say* is recoverable from history; what it says now is the only thing it should
be asked to carry.

**Not everything that mentions the past is history.** A formally structured
specification carries constructs that *look* like a record but are load-bearing
now, and the test is one question: **would deleting it change what the document
says about the present, or only what it says about the past?**

- A **decision register** whose ids the body cites inline —
  `tom_specs_editor_specification.md` §2, cited some fifty times as `(N12)`,
  `(Q9)`, `(IO2)` — is the referent table those citations resolve against.
  Deleting it makes the body unreadable, so it stays. It earns that by stating
  each decision in the present tense: *what the design is*, not *what was
  agreed when*.
- An **open-ends register** whose ids are cited from *shipped source*
  (`tom_specs_editor_specification.md` §22, cited as `OE-3a` and some seventy
  others from the editor's `lib/`, `test/`, `pubspec.yaml` and `buildkit.yaml`)
  is the same construct one level out: a row survives its work because the
  comment at the seam still names it. It states what an id *refers to* in the
  present tense and leaves what is still *open* about it to the quest's
  register of deferred work, outside this package.
- A **`Done:` condition** on a plan step (`tom_specs_editor_specification.md`
  §20) is an **acceptance criterion**, not a claim that the step is finished.
  Which steps *are* finished is progress state and lives in the quest's
  progress log, outside this package. A plan step that marks itself
  complete has crossed the line and gets stripped.
- A **hazard list** of API names that are easy to get wrong
  (`codespecs_mapping.md` §4.1.2) states current facts about the framework, and
  is kept. A table of a name's *earlier spellings* states nothing current and is
  not — that is precisely what git is for.

So: keep the construct, phrase it in the present tense, and say in the document
why it is not history. An unexplained exception gets re-flagged by the next
sweep and re-argued from scratch.

## How to cite these documents

Code comments and documents cite a section of
[som_multiplatform_spec_model.md](som_multiplatform_spec_model.md) as **`SOM §N`**
— for example `SOM §11.4`, `SOM §8`. The short form exists because these
citations appear inside fixed-width comment banners in generated source across
nine languages, where a longer form would not fit. Spell the file name out in
full at least once per file where it reads naturally, then use the short form.

Every other document is cited by **file name plus section** —
`codespecs_mapping.md §9.2`, `tom_specs_model_rules.md §6.1`.

**A citation in source code always names its document**, whatever comment
marker it is written under. A source file is not a document, so "this document"
names nothing there — the bare form has no meaning to resolve against, and the
gate reports it. This holds for `//` and `/* … */` exactly as for `///`: the
rule is about *citing*, not about which marker a comment happens to carry, and
an earlier `///`-only reading was retired when the corpus was measured against
it — 492 `§`-carrying `//` lines, 362 of them already naming their document.

**A bare `§N` means *this* document.** Only a reference that leaves its own
document has to name one; within a document, `§N` is the section of the file you
are reading. That is how these documents have always been written — the
overwhelming majority of citations in the set are intra-document — and it is
what makes the convention decidable: resolve the number against the current
file's headings first, and reach for another document only when a document name
governs the citation.

A document name governs a citation in exactly five ways:

1. **In front of it** — `` `codespecs_mapping.md` §9.2 ``, or `SOM §11.4`. The
   name may sit on the previous line across a soft wrap, and it may be the tail
   of a markdown link — `[llm_and_d4rt_tools.md](llm_and_d4rt_tools.md) §6`.
2. **Behind it** — `§N of [\`llm_and_d4rt_tools.md\`](llm_and_d4rt_tools.md)`.
3. **By inheritance within a run** — in `` `codespecs_mapping.md` §4.1 / §4.2 /
   §4.3 ``, `(§N, §M)` or `§N–§M`, the name in front of the first citation
   governs the rest. Only separators and joining words (`and`, `or`, `to`,
   `through`) may stand between them; a sentence break ends the run.
4. **By table-row scope** — in a document-map table whose first cell holds a
   document reference *and nothing else*, that document governs every citation
   in the row. A first cell that already mixes prose with a citation does not
   scope the row.
5. **By table-column scope** — the transpose of rule 4. In a table that indexes
   a companion document section by section, the column may be headed with the
   document and a bare `§` — `` | Area | Role | `llm_and_d4rt_tools.md` § | `` —
   and every cell beneath that header carries only the number. The same "and
   nothing else" guard applies, plus one addition: the trailing `§` is what
   makes the header *say* the column holds sections rather than merely mention a
   file, so a header without it scopes nothing. The scope covers its own column
   only, and ends with the table.

Resolution is **exact**: `§N.M.K` resolves only against a heading `N.M.K`, never
against its parent `N.M` and never against a child of it. A number that names a
numbered *rule* inside a section rather than a heading is not a citation —
write "rule 6 of §N.M".

buildkit's rule `docs.section-refs`, with its `index-md` convention configured
for this documentation set, implements exactly this procedure, so any `§N` in
the doc folder can be resolved without a human reading it. That is also why the illustrations above are written with metavariables
wherever they show an *unqualified* citation: a real number there would be read
by the checker as a citation of a section of `index.md`, which has none.

Cite by **subject, not by number**. Section numbers move when a document is
restructured, so a number carried mechanically from one document to another
points at whatever heading now happens to hold that position. Confirm the target
section says what the citation claims before writing it.

**The rule is about resolution, not about `§`.** A citation of any kind that
cannot be looked up promises a referent that does not exist. The corpus carries
one other cited id family — `OE-<n>`, the open-ends ids the editor cites from its
own source — and it resolves the same way, against the register in
`tom_specs_editor_specification.md` §22, under the same kind of check
(buildkit's rule `docs.register-ids`).

---

## The object model and how it is generated

The chain runs: Dart classes in `tom_specs_model` → the SOM generator → nine
generated language runtimes and two file formats.

| Document | Authority for |
| --- | --- |
| [tom_specs_model_rules.md](tom_specs_model_rules.md) | **Authoring a class in `tom_specs_model`.** Object-model layout and member shapes, field classification (§6.1), form decomposition (§6.2), section identity, headlines, the annotation vocabulary, traceability and the structural invariants the validator enforces (§10.2) — and the outliner that renders the result (§11). |
| [som_multiplatform_spec_model.md](som_multiplatform_spec_model.md) | **What the authored model becomes.** The nine-language generation and the `v0` facade / runtime split, the metadata tree, normative md (§11: both form layouts, the reading view's tables, reference lines and record tables, rejected blocks kept, stripped renditions and their merge back) and yaml (§12) serialization of every construct, schema generation (§13), the embedded validator, the scripting surface (§15) and per-language packaging (§17). |
| [tom_specs_model_meta_schema.md](tom_specs_model_meta_schema.md) | **The on-disk shape of `spec_model.meta.json`** — the lossless resolved class graph the reflection path loads, its two independent version stamps, and the contract `validateSpecModelMeta` enforces. |
| [som_generator_config.md](som_generator_config.md) | **The `tom-spec-object-model` config block** — which languages are generated, where each `tom_som_<slug>_<label>` project lands, the version label, and which document roots are generated. |
| [som_toolchains.md](som_toolchains.md) | **What it takes to build and run the generated artefacts** — the per-language toolchains and versions per fleet host, and the host requirement of the tools that *produce* them: running the analyzer with no installed Dart SDK. |

## CodeSpecs

| Document | Authority for |
| --- | --- |
| [codespecs_mapping.md](../../tom_core_codespecs/doc/codespecs_mapping.md) | **Everything CodeSpecs *except* what code comes out.** The four pillars and the `tom_core`-family basis (§1.1), the neutral vocabulary (§1.2), the parts catalogue and the three generated projects (§4), the per-part gap analysis and spec-authorable attribute surfaces (§5), the server contract (§7), the SOM→CodeSpecs derivation *map* — the four walk questions, the document map, the CodeSpecs/follow-up split, and (§8.5) the per-part walk index naming where each part's walk enters and where it is stated (§8) — the bidirectional DocSpecs↔CodeSpecs link (§9), the config/settings scope split and the `code_spec` architecture principles (§11–§12). |
| [codespecs_derivation_contract.md](../../tom_core_codespecs/doc/codespecs_derivation_contract.md) | **What code comes out.** The per-`Cs*`-annotation derivation contract: for every active marker, which SOM class and fields feed it, the exact Dart emitted and its `tom_core`-family superclass, how each annotation argument is derived, the deterministic naming rules (N1–N10), the universal comment-derivation rule (§2.8), the locus project, the typed cross-references and the `@CodeSpec`/`@DocSpec` back-links — plus the constructor shape of every marker and the validator checks that enforce them. |
| [irspecs_ir.md](../../tom_core_codespecs/doc/irspecs_ir.md) | **What the IR holds.** IR Specs' intermediate representation (format `irspecs-ir`): a specification's CodeSpecs as language-neutral data and Phase 4's product, written by the authoring agent, one `<CE-CODE>_<canonical id>.ir.yaml` per area; the rules that assign a file to its area, the record of every declaration, marker value, back-link, doc comment, body and statement, the one CsModel field left out and why, and what the IR adds to the reading. Code is mapped from it, the Dart trio by the default mapper `dart-tom`, and a trio written before the IR is brought over by `tomspecs :ir-from-codespecs`; constrained by `tool/irspecs_ir.schema.json`. |
| [codespecs_prompt.md](codespecs_prompt.md) | **How a Phase-4 run starts, and when it refuses to.** The starting prompt, and the quality gate that is its first act: the mechanical tier (§4 — schema completeness *and* the instance-tier validator, routing totality, required-argument sources, carrier presence), the pre-gate extraction run and its walk root (§5), the per-area verdict with its fixed question, three outcomes and gap-naming output shape (§6), and the L0/L1/L2 instantiation that leaves the queue paused by construction (§7). |

## The creation process

| Document | Authority for |
| --- | --- |
| [tom_specs_project_flow.md](tom_specs_project_flow.md) | **How a system is created with TomSpecs.** The eight phases from project idea to production with their inputs and outputs, the quality-gate framework, the iteration and phase-re-entry rules, the role and decision-authority model, the issue workflow and upgrade cycles. The tooling that carries it is `tom_specs_tooling.md`. |
| [tom_specs_release_cycles.md](tom_specs_release_cycles.md) | **How a specified application lives in releases.** The release model: the release kinds and the change-item categories each accepts, the paths a release takes through `tom_specs` (Phase 0, the full, short and emergency paths, the release phase), release folders and the release document `PRM`, candidates and change sets, change marks and change reports, defects closed through the specification, releases in parallel with take-in and replay, the changes needed from other products with their timing and the dependency gate, synchronized sections between products, ownership and issues, what runs without a person, and where each part lives in the extension that carries the process: products, process state in todos, lanes, the release todo, the PROCESS view and the release views and pages, and the agents' release tools. The phases and gates themselves stay in `tom_specs_project_flow.md`. |
| [tom_specs_change_report.md](tom_specs_change_report.md) | **The format of a change report.** The round report a review round ends with and the release's base-to-release report: the file and its schemas (DocSpecs `change-report/1.0` and the JSON Schema of its embedded section), the changed sections as they stood and stand, the data of every change, and how the changes are found value by value and attributed to their change items. When a report is written stays in `tom_specs_release_cycles.md`. |
| [tom_specs_gate_checklists.md](tom_specs_gate_checklists.md) | **How a gate is executed against a checklist.** Where the generic gate checklists live ([`gate_checklists/`](gate_checklists/), one `G<N>.checklist.yaml` per gate) and how they are versioned, the checklist item format, the project checklist a project derives from one, and the format and location of the gate report. The gate criteria themselves stay in `tom_specs_project_flow.md`. |
| [tom_specs_tooling.md](tom_specs_tooling.md) | **The tools TomSpecs is worked with, today and as planned, and their architecture.** Today's setup (the VS Code extension: MD Browser, process engine, queue and runs, agents, the spec and CodeSpecs tools, the bundled binaries), the code stack every tool reaches, the four processes and what a host must provide to run them, the target setup (the shared AI runtime, Webforge with its quest applications, Webwork's Review area, `tom_specs_editor`'s place, the runtime remote control), which tool serves each phase and activity, the shared files, the move from the extension and the open questions. |

## The applications and their agent

| Document | Authority for |
| --- | --- |
| [tom_specs_editor_specification.md](tom_specs_editor_specification.md) | **The spec-authoring app** (`tom_ai/modules_forge/tom_specs_editor`) — the three Forge applications, the four-region layout, the document/structure/agent/config modules, the two access layers, canonical paths, schema generation and the undo model; the document editor as the package `tom_specs_document_editor` that Webwork hosts too, and the full TomSpecs editor in it (review notation on the YAML form, team rounds, searches, collapsing, reading views, links). Carries the two referent registers the editor's code and body cite — decisions (§2) and open ends (§22). |
| [tom_specs_reviewer_specification.md](tom_specs_reviewer_specification.md) | **The object-model review app** (`tom_ai/ai_build/tom_specs_reviewer`) — browsing the exported class graph and recording structural observations keyed by structural path. Explicitly not an editor; the two apps share the readers *and* the annotation display semantics, and diverge only in the paint. |
| [llm_and_d4rt_tools.md](llm_and_d4rt_tools.md) | **The `tom_spec_engine` scripting plane** — the D4rt host and its `spec` / `files` / `memory` scopes, the controller-bound editing facade, grep-like search, the audited file facade, the tool surface and the two-tier memory. |
| [llm_guidelines_specification.md](llm_guidelines_specification.md) | **The agent's context prompt** — what the in-editor agent is, and how it authors D4rt scripts that process a TomSpecs document. Its worked examples are executed verbatim by `tom_spec_engine`'s test suite. |

## The packages' own documentation

| Document | Authority for |
| --- | --- |
| [tom_specs_documentation_standard.md](tom_specs_documentation_standard.md) | **What documentation a TomSpecs package carries and when it is finished.** The two-tier split and the membership test that assigns a fact to a tier, the README template — cross-references blockquote, "Where this fits", the cross-link block — the `doc/` folder standard and its reachability and resolution rules, the nine language planes and hand-written files inside a generated package, the generated API reference and its per-package-kind coverage bars, the treatment of the two Flutter applications, the samples folder, and the acceptance checklist a documentation task is measured against. |

The documents *produced* under that standard are the packages' own
`README.md` files and `doc/` folders. They are not listed here — this catalogue
indexes the subject-matter tier, and a package's documentation is reachable from
its package, which is where its reader already is.

## Authorities outside this folder

Two subjects this folder uses but does not own:

| Where | Authority for |
| --- | --- |
| [`tom_doc_specs`](../../tom_doc_specs/README.md) and its schemas | The DocSpecs format itself — schemas, section types, validation. |
| Per-package `README.md` files and `doc/` folders | Per-package usage — how to use *that package's code*. Their shape is decided by [tom_specs_documentation_standard.md](tom_specs_documentation_standard.md); their content is decided by each package. **Every one is linked below**, so a reader reaches any package's documentation from here in one hop. |
| [`package/index.md`](package/index.md) | **This package's own package-tier documentation** — authoring a model class in Dart, the container root and its fourteen entry points, and the snapshot/serialization engine. It lives in a subfolder of this one because `tom_specs_model` is the only package whose `doc/` hosts both tiers ([tom_specs_documentation_standard.md](tom_specs_documentation_standard.md) §3.1); its API summaries are in [`api/`](api/api_summary_index.md). |

### The package tier, package by package

`tom_specs_documentation_standard.md` owns the *shape* of these; the table is
here so this index is a complete map of TomSpecs documentation rather than of
half of it. A reader who lands on this page looking for "how do I use X" is one
click away from it.

| Package | Its `doc/` | Covers |
| --- | --- | --- |
| [`tom_specs_core`](../../tom_specs_core/README.md) | [`doc/`](../../tom_specs_core/doc/index.md) | The annotation vocabulary and the section base types |
| [`tom_specs_model`](../../tom_specs_model/README.md) | [`doc/package/`](package/index.md) | Authoring a model class, the container root and its fourteen entry points, snapshot and serialization |
| [`tom_code_specs`](../../tom_code_specs/README.md) | [`doc/`](../../tom_code_specs/doc/index.md) | The `Cs*` marker family, the typed cross-part references, the closed catalogues |
| [`tom_core_codespecs`](../../tom_core_codespecs/README.md) | [`doc/`](../../tom_core_codespecs/doc/index.md) | The concrete `tom_core`-family gap classes a CodeSpec is built on |
| [`tom_specs_clitool`](../../tom_specs_clitool/README.md) | [`doc/`](../../tom_specs_clitool/doc/index.md) | Generating, inspecting the model, running the gates, and the process checks: renditions, readable renditions and their merge back, secondary prose marked |
| [`tom_spec_engine_scripting`](../../tom_spec_engine_scripting/README.md) | [`doc/`](../../tom_spec_engine_scripting/doc/index.md) | The scripting plane alone: the scopes, the registry, search and the `doc_*` / `file_*` / `script_*` tools, without the memory plane |
| [`tom_spec_engine`](../../tom_spec_engine/README.md) | [`doc/`](../../tom_spec_engine/doc/index.md) | The D4rt scripting plane: scopes, search, memory, the tool surface |
| [`tom_som_conformance`](../../tom_som_conformance/README.md) | [`doc/`](../../tom_som_conformance/doc/index.md) | Running the cross-language harness and reading a failure |
| [`tom_specs_reviewer`](../../tom_specs_reviewer/README.md) | [`doc/review_workflow.md`](../../tom_specs_reviewer/doc/review_workflow.md) | Reviewing the object model — the workflow, one file |
| [`tom_specs_editor`](../../../modules_forge/tom_specs_editor/README.md) | *(none — by design)* | Out of scope for the package tier; [tom_specs_editor_specification.md](tom_specs_editor_specification.md) is the documentation a reader needs ([tom_specs_documentation_standard.md](tom_specs_documentation_standard.md) §6) |
| [`tom_doc_scanner`](../../tom_doc_scanner/README.md) | *(README only)* | The markdown parser TomSpecs builds on |
| [`tom_doc_specs`](../../tom_doc_specs/README.md) | *(README only)* | Schema validation over the document trees |
| [`tom_md_export`](../../tom_md_export/README.md) | *(README only)* | Exporting a readable rendition, or any Markdown carrying the reading notation, to PDF through Typst and to HTML through the MD Browser renderer |
| [`tom_som_dart_runtime`](../../tom_som_dart_runtime/README.md) | [`doc/generic_access.md`](../../tom_som_dart_runtime/doc/index.md) · [`doc/review_annotations.md`](../../tom_som_dart_runtime/doc/review_annotations.md) | The generic, reflective access path in dart, and the review annotations (SOM §11.9) |
| [`tom_som_dart_v0`](../../tom_som_dart_v0/README.md) | [`doc/tutorial.md`](../../tom_som_dart_v0/doc/index.md) | The typed access path in dart, end to end |
| [`tom_som_python_runtime`](../../tom_som_python_runtime/README.md) | [`doc/generic_access.md`](../../tom_som_python_runtime/doc/index.md) · [`doc/review_annotations.md`](../../tom_som_python_runtime/doc/review_annotations.md) | The generic, reflective access path in python, and the review annotations (SOM §11.9) |
| [`tom_som_python_v0`](../../tom_som_python_v0/README.md) | [`doc/tutorial.md`](../../tom_som_python_v0/doc/index.md) | The typed access path in python, end to end |
| [`tom_som_javascript_runtime`](../../tom_som_javascript_runtime/README.md) | [`doc/generic_access.md`](../../tom_som_javascript_runtime/doc/index.md) · [`doc/review_annotations.md`](../../tom_som_javascript_runtime/doc/review_annotations.md) | The generic, reflective access path in javascript, and the review annotations (SOM §11.9) |
| [`tom_som_javascript_v0`](../../tom_som_javascript_v0/README.md) | [`doc/tutorial.md`](../../tom_som_javascript_v0/doc/index.md) | The typed access path in javascript, end to end |
| [`tom_som_typescript_runtime`](../../tom_som_typescript_runtime/README.md) | [`doc/generic_access.md`](../../tom_som_typescript_runtime/doc/index.md) · [`doc/review_annotations.md`](../../tom_som_typescript_runtime/doc/review_annotations.md) | The generic, reflective access path in typescript, and the review annotations (SOM §11.9) |
| [`tom_som_typescript_v0`](../../tom_som_typescript_v0/README.md) | [`doc/tutorial.md`](../../tom_som_typescript_v0/doc/index.md) | The typed access path in typescript, end to end |
| [`tom_som_go_runtime`](../../tom_som_go_runtime/README.md) | [`doc/generic_access.md`](../../tom_som_go_runtime/doc/index.md) · [`doc/review_annotations.md`](../../tom_som_go_runtime/doc/review_annotations.md) | The generic, reflective access path in go, and the review annotations (SOM §11.9) |
| [`tom_som_go_v0`](../../tom_som_go_v0/README.md) | [`doc/tutorial.md`](../../tom_som_go_v0/doc/index.md) | The typed access path in go, end to end |
| [`tom_som_rust_runtime`](../../tom_som_rust_runtime/README.md) | [`doc/generic_access.md`](../../tom_som_rust_runtime/doc/index.md) · [`doc/review_annotations.md`](../../tom_som_rust_runtime/doc/review_annotations.md) | The generic, reflective access path in rust, and the review annotations (SOM §11.9) |
| [`tom_som_rust_v0`](../../tom_som_rust_v0/README.md) | [`doc/tutorial.md`](../../tom_som_rust_v0/doc/index.md) | The typed access path in rust, end to end |
| [`tom_som_java_runtime`](../../tom_som_java_runtime/README.md) | [`doc/generic_access.md`](../../tom_som_java_runtime/doc/index.md) · [`doc/review_annotations.md`](../../tom_som_java_runtime/doc/review_annotations.md) | The generic, reflective access path in java, and the review annotations (SOM §11.9) |
| [`tom_som_java_v0`](../../tom_som_java_v0/README.md) | [`doc/tutorial.md`](../../tom_som_java_v0/doc/index.md) | The typed access path in java, end to end |
| [`tom_som_c_runtime`](../../tom_som_c_runtime/README.md) | [`doc/generic_access.md`](../../tom_som_c_runtime/doc/index.md) · [`doc/review_annotations.md`](../../tom_som_c_runtime/doc/review_annotations.md) | The generic, reflective access path in c, and the review annotations (SOM §11.9) |
| [`tom_som_c_v0`](../../tom_som_c_v0/README.md) | [`doc/tutorial.md`](../../tom_som_c_v0/doc/index.md) | The typed access path in c, end to end |
| [`tom_som_cpp_runtime`](../../tom_som_cpp_runtime/README.md) | [`doc/generic_access.md`](../../tom_som_cpp_runtime/doc/index.md) · [`doc/review_annotations.md`](../../tom_som_cpp_runtime/doc/review_annotations.md) | The generic, reflective access path in cpp, and the review annotations (SOM §11.9) |
| [`tom_som_cpp_v0`](../../tom_som_cpp_v0/README.md) | [`doc/tutorial.md`](../../tom_som_cpp_v0/doc/index.md) | The typed access path in cpp, end to end |

## Samples

Runnable **sample projects** live in
[`tom_ai/ai_build/tom_specs_samples/`](../../tom_specs_samples/README.md), one
directory per sample, indexed by that folder's own README. A sample
demonstrates *TomSpecs* — a task carried end to end across several packages —
whereas a package's `example/` demonstrates *that package*; both exist and
neither indexes the other.

`tom_specs_documentation_standard.md` §7 is the authority for the folder, and
`tom_specs_documentation_standard.md` §7.1 for the per-sample convention: task-shaped directory names, published
dependencies only, an `expected_output.txt` per sample so the set is a gate
rather than a demo, a records test beside it where the output *records*
what a workspace tool produced, a self-authored minimal specification (the
shared documents are not published, so a sample cannot reach them), and the
reasoning for keeping samples out of the release set.
`testkit :test -r` in `tom_specs_samples` runs them (each sample's `examples:`
section, its tests and its memcheck profile).

## Generated documentation

Generated documents live **outside this folder**, under
`tom_specs_model/generated-doc/<type>/`, so a stray generator run can never
leave a stale copy sitting among the hand-written docs.

| Folder | Contents | Regenerate with |
| --- | --- | --- |
| [../generated-doc/outlines/](../generated-doc/outlines/index.md) | One outline per document root (D00–D14) plus the whole-model `DocSpecsProject` outline and a compact `SolutionBlueprint` outline, rendered from the live Dart model | `buildkit :regenerate --only docs` in `tom_specs_clitool` |
| `../generated-doc/codespecs/` | `codespecs_areas.json` — the 27-area CodeSpecs catalogue (26 active parts + the CE-EN `domainEnum` extract home) transcribed from `codespecs_mapping.md` §4.1 + §4.4.3 + §4.4.6, plus the Stage-A gate tables of `codespecs_prompt.md` §4.4.2/§4.5; the input all nine runtimes' `spec_codespecs_extract` and `CodeSpecsGate` read | `tomspecs :codespecs-areas` |

Never edit anything under `generated-doc/` by hand — re-run the generator and
commit the diff.
