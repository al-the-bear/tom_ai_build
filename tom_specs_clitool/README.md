# tom_specs_clitool — the TomSpecs generator and gate suite

> **Cross-references.**
> [`tom_specs_model/doc/som_multiplatform_spec_model.md`](../tom_specs_model/doc/som_multiplatform_spec_model.md)
> is the authority for the Spec Object Model this package generates — naming,
> versioning and the committed artefacts (SOM §4), what the generator produces
> (SOM §5), the two access paths (SOM §6) and the generated surfaces themselves
> (SOM §8).
> [`tom_specs_model/doc/som_generator_config.md`](../tom_specs_model/doc/som_generator_config.md)
> owns the `tom-spec-object-model` config grammar in full;
> [`tom_specs_model/doc/som_toolchains.md`](../tom_specs_model/doc/som_toolchains.md)
> owns the per-language build and verify toolchains;
> [`tom_specs_model/doc/tom_specs_model_rules.md`](../tom_specs_model/doc/tom_specs_model_rules.md)
> owns the model-authoring rules and the structural invariants the static
> validator here enforces; and
> [`tom_specs_model/doc/index.md`](../tom_specs_model/doc/index.md) owns the `§`
> citation convention the gates in this package resolve. This README is the
> catalogue of *what the package ships and how to run it*; those documents own
> *what it must produce* and *why*.

CLI tools for TomSpecs model analysis, validation, and SOM code generation.

## Where this fits

**TomSpecs** is a method for building software from structured specification
documents: a project is written up as a set of typed documents — the
Specification Object Model, or SOM — and the code skeleton is generated from
them. Those documents have to be readable and editable from whatever language a
consuming system happens to be written in, which means the model cannot live
only as Dart classes. `tom_specs_clitool` is the **generation host** that closes
that gap: from the single source of truth — the annotated Dart model in
[`tom_specs_model`](../tom_specs_model) — it emits, **per language**, a lossless
meta-data file, DocSpecs and YAML schemas, and a typed document-editing facade
layered over a hand-written generic runtime.

It exists as its own package because the model must not depend on the machinery
that reads it. `tom_specs_model` is annotated data with no analyzer dependency
and no tools; everything that *inspects* it — the analyzer-backed reader, the
nine emitter triples, the static validator, the outliner, the JSON exporter and
the four correspondence gates — lives here. So this package sits directly above
the model and below everything else in the TomSpecs tree: the nine
`tom_som_<lang>_runtime` / `tom_som_<lang>_v0` pairs are its output, and the
editor, the reviewer and `tom_spec_engine` all consume that output rather than
the model itself.

## Overview

The generated component is split into a **fixed, hand-written runtime** and a
**generated, typed facade** — one project each, per language:

| Layer | Project | Authored | Role |
| --- | --- | --- | --- |
| **Generic runtime** | `tom_som_<lang>_runtime` | by hand | Memory representation (`SpecDocument`), the meta-model "reflection" classes (`SpecModel` & friends), validation, and YAML/Markdown load-save. No version suffix. |
| **Typed facade** | `tom_som_<lang>_v0` | generated | Typed, code-completed document-editing API (`D00SolutionBlueprint` etc.) **over** the runtime's memory representation. Carries the version suffix (`_v0`, `_v1`, …). |

Both expose the **same document** through two parallel access paths (SOM §6): the
**type-safe** path (the generated classes) and the **generic / meta-model** path
(the runtime + the meta-data file). The typed path is optional ergonomics; the
generic path alone can read, write, validate, load, and save any document.

**All nine languages are shipped.** Every target — Dart, Python, Java,
JavaScript, TypeScript, Go, Rust, C, and C++ — has a hand-written generic
runtime and a generated typed facade. `tomspecs :som-generate` has a typed emitter, a
generic generator and a meta emitter for each; none is skipped. Dart and Python
are the reference ports; the other seven were ported from them.

The second half of the package is **correspondence**. A generated tree goes
stale the moment the model moves, and a documentation claim goes stale the moment
what it describes moves — silently, in both cases. So every claim this package
and its documents make is held by something that fails: a model fingerprint for
the nine packages, an invariant-id cross-check for the validator, an
`ArgParser` cross-check for the entrypoint table below, and three citation gates
for the ids the TomSpecs documents cite inline.

## Installation

Published to pub.dev. Install the `tomspecs` command globally:

```bash
dart pub global activate tom_specs_clitool
tomspecs :spec-validate my_project.sbp.tomspecs.yaml
```

`dart pub global activate` puts `tomspecs` into the pub cache's `bin` folder
(`~/.pub-cache/bin`, on Windows `%LOCALAPPDATA%\Pub\Cache\bin`); that folder
must be on the `PATH` — `dart pub global activate` says so when it is not.
Every tool is a command of the one binary, `tomspecs :<command>` (see
[Usage](#usage)); `tomspecs --help` lists them. Without the `PATH` entry,
`dart pub global run tom_specs_clitool:tomspecs :<command>` runs the same.

As a dependency of a project that runs it from its own scripts, it is a dev
dependency:

```yaml
dev_dependencies:
  tom_specs_clitool: ^0.20.5
```

Most of the generator's commands are run from a checkout of this workspace
rather than from an install, because they read and write sibling directories:

```bash
cd tom_ai/ai_build/tom_specs_clitool
dart pub get
dart run bin/tomspecs.dart :<command>
```

## Features

### Generation

| Capability | Entry point | Produces |
| --- | --- | --- |
| Nine-language SOM emission | `tomspecs :som-generate` | `tom_som_<slug>_v0` per configured language: typed facade, `meta/spec_model.meta.json`, `schemas/`, language-native manifest |
| Serialization-order stamping | `tomspecs :model-stamp-order` | `@SerializationOrder(n)` renumbered across the model, 0-based per class in source-declaration order |
| Spec-ops registry | `tomspecs :model-spec-ops` | `tom_specs_model/lib/src/generated/spec_ops.g.dart` — every class's child slots, shallow clone, yaml scalar, and each projection root's `connect:` binding |
| DocSpecs + YAML schemas | `tomspecs :schema-docspecs`, `tomspecs :schema-docspecs-yaml` | The schema folders, standalone, for a single model package |
| Registry test suites | `tomspecs :app-registry-tests` | An application's `registry_operations_test.dart`, `registry_screens_test.dart` and `registry_harness.g.dart`, derived from its specification's registries (Phase 5) |
| CodeSpecs area catalogue | `tomspecs :codespecs-areas` | `codespecs_areas.json` — the 27-area catalogue the nine runtimes' extract surface reads |

### Model inspection and export

| Capability | Entry point | Produces |
| --- | --- | --- |
| Class-tree outlines | `tomspecs :model-outline` | A compact outline of the model from any of the 15 document roots, or from the container root |
| Class-graph export | `tomspecs :model-json` | `spec_model.json` — the resolved graph the editor and reviewer apps browse |
| Static validation | `SpecModelValidator` (`lib/src/validator.dart`) | Field-type rules, `@ContentType` compatibility, cycle detection, the `content: String?` override, and all twenty-seven `tom_specs_model_rules.md` §10.2 structural invariants, the link-vocabulary ones in `lib/src/link_invariants.dart` |

### Gates

Each fails a build step rather than reporting a warning.

| Gate | Holds | Runs from |
| --- | --- | --- |
| Model freshness | The nine generated packages against a fingerprint of the model **source** | `test/model_freshness_test.dart`, default suite |
| Invariant correspondence | `tom_specs_model_rules.md` §10.2's invariant list against the validator's implementation, in both directions | `test/invariant_correspondence_test.dart` |
| Command options | This README's `tomspecs` command table against each command's declared options, in both directions | `test/entrypoint_options_test.dart` |
| Todo citations | Every cited quest-todo id resolves to exactly one open todo | `tomspecs :gate-todo-citations`, `test/todo_citations_test.dart` |
| Section citations | Every `§` citation resolves to a real heading under `index.md`'s convention | `tomspecs :gate-section-citations`, `test/section_citations_test.dart` |
| `OE-` citations | Every cited open-ends id has a register row | `tomspecs :gate-oe-citations`, `test/oe_citations_test.dart` |
| Frozen locks | No package in `tom_ai/ai_build` — samples and nested fixtures included — resolves a `tom_*` version behind one already in the pub cache, and no sample declares a chain floor below it. The repo's own copy of the d4rt model guard, run here because this is the suite the repo runs routinely and `test/` is not shipped | `test/scc45_resolution_guard_test.dart` |
| Nine-plane parity | Every capability the contract names is carried by all nine language runtimes | `tomspecs :som-parity`, `test/som_parity_test.dart` |
| Release closure | The release-1 package set is dependency-closed | `tomspecs :gate-release-closure`, `test/release_closure_test.dart` |
| Release drift | Every release member is at its published tree, or says why not | `tomspecs :gate-release-drift`, `test/release_drift_test.dart` |
| Archive ignores | No release member's pub archive drops a file git tracks because a `.gitignore` excludes it — asked of `dart pub publish --dry-run` itself, since git and pub read ignore negations differently | `test/pub_archive_ignores_test.dart` |
| Published tests | Every release member's own tests pass on the local tree before a publish (`--preflight`), and from its pub.dev archive after one | `tool/verify_published_tests.sh` (a **release step**, not a standing gate) |
| Doc coverage | Every measured package is at or above its ratchet floor, and enables `public_member_api_docs` | `tomspecs :gate-doc-coverage`, `test/doc_coverage_test.dart` |
| Formatting | Every governed package is what `dart format` would write | `tomspecs :gate-format`, `test/format_test.dart` |
| API signatures | Every signature a governed package's API summary (`doc/api/api_summary_*.md`) quotes agrees with the code | `tomspecs :gate-api-signatures`, `test/api_signatures_test.dart` |
| Documentation build | Every governed package's `dart doc` build prints nothing, and no doc-comment link lands in a package the writer did not choose | `tomspecs :gate-dartdoc`, `test/dartdoc_build_test.dart` |
| Shipped script paths | Every path literal in a shipped `example/`/`bin/`/`tool/`/`test/` script resolves inside its own package | `tomspecs :gate-shipped-paths`, `test/shipped_script_paths_test.dart` |
| Spec-tree duplication | The doc lines stated in **both** spec-tree surfaces, against a committed baseline that may shrink and never grow | `tomspecs :gate-spec-tree-duplication`, `test/spec_tree_duplication_test.dart` |
| CodeSpecs derivation | A generated CodeSpecs trio against the `codespecs_derivation_contract.md` §6 checks | `tomspecs :codespecs-validate` |
| Spec document | One project's `*.tomspecs.yaml` or rendered `*.tomspecs.md` on three tiers: decode, DocSpecs schema, instance | `tomspecs :spec-validate` |
| Process checks | A project's gate checks beyond the three tiers, with its data under `<spec-root>/checks/` | `tomspecs :spec-*` |
| Step-folder answers | A review round's answers, comments, open questions, comment threads and inline marks as `answers.md` | `tomspecs :spec-answers` |
| Document set | A project's documents read side by side: the places they share agree, and the operations that keep them so | `tomspecs :spec-sync-report`, `:spec-backfill`, `:spec-prefill`, `:spec-derive-fields`, `:spec-rename-id`, `:spec-prm-migrate`, `:spec-normalize`, `:spec-lint` |
| Specification status | Where each document of a spec root stands in the document quality sequence (draft, review, verification, acceptance) and which gate of each phase passed, derived each time from the documents, the step folders and the gate reports | `tomspecs :spec-status` |
| Release folders | A release folder created from its base release's folder: the documents copied with their heading change ids stripped, a new release document with the base's open state; the end of a review round: the round change report, then the release change marks removed; a section's history through the release from its round reports; the semantic diff of two specification versions; the impact set of a release; the change report of a release; the change set of a release written; the three-way merge of two specification versions, and the git merge driver over it; the take-in of another line's release; its replay as a new patch release, and the replay a release in work owes; the cross-product check over the sections two products share, and the agreed versions written when a synchronization point passes; what the released releases of a major delivered; the history reset at a major, with the clarification merge's worklist and check; the defect tools (the derivation check, the red-green run, the suite check); the regression against the base release's frozen baseline, and the run frozen as the release's; a spec root in today's layout moved, once, into `releases/<version>/`; a release's view filtered by the features it delivers, its notes, and the trace from a change item to its sections, areas, code and tests | `tomspecs :spec-release-create`, `:spec-round-end`, `:spec-section-history`, `:spec-diff`, `:spec-impact-set`, `:spec-release-report`, `:spec-change-set`, `:spec-merge`, `:spec-take-in`, `:spec-replay`, `:spec-sync-check`, `:spec-sync-agree`, `:spec-consolidate`, `:spec-derivation-check`, `:spec-red-green`, `:spec-suite-check`, `:spec-regression`, `:spec-root-migrate`, `:spec-merge-driver`, `:spec-release-view`, `:spec-release-notes`, `:spec-trace`, `:spec-major-baseline` |
| Markdown links | The links of Markdown files listed, the dead ones marked; links moved with the documents they point at | `tomspecs :md-links`, `:md-relink` |

## Quick start

From the `tom_specs_clitool` package root:

```bash
# Regenerate all nine language packages from the annotated Dart model.
dart run bin/tomspecs.dart :som-generate
# → ../tom_som_{dart,python,java,javascript,typescript,go,rust,c,cpp}_v0
#   each with lib/ (or src/), meta/spec_model.meta.json, schemas/, manifest

# Re-render the committed outlines, then run the three citation gates.
./tool/regenerate_outlines.sh
# → 16 outlines under ../tom_specs_model/generated-doc/outlines/
# → exits non-zero if any cited todo id, § section or OE- id has gone stale
```

Both are idempotent: a second run with an unchanged model rewrites the same
bytes. Commit the diff.

## Usage

### Configuration (`tom_som.yaml`)

The generator reads one top-level `tom-spec-object-model` block. The default
config lives at [`tom_som.yaml`](tom_som.yaml) beside this README. Full grammar:
[`../tom_specs_model/doc/som_generator_config.md`](../tom_specs_model/doc/som_generator_config.md); parser:
[`lib/src/spec_object_model_config.dart`](lib/src/spec_object_model_config.dart).

```yaml
tom-spec-object-model:
  version-label: v0            # optional, default "v0" — suffix on tom_som_<slug>_<label>
  output-base: ..              # optional, default "." — base for default output roots,
                               #   resolved RELATIVE TO THE CONFIG FILE'S DIRECTORY.
  document-roots:              # optional — absent/empty ⇒ generate ALL 15 document roots
    - D00SolutionBlueprint
    - D01CurrentLandscapeAssessment
  languages:                   # required, non-empty
    - dart                     # short form ⇒ default output root
    - python
    - language: java           # map form ⇒ explicit output override
      output: custom/java/tom_som_java
    - c++                      # alias-aware; resolves to slug "cpp"
```

| Key | Type | Default | Meaning |
| --- | --- | --- | --- |
| `version-label` | String | `v0` | Version suffix on generated project names (`_v0`, `_v1`, …). |
| `output-base` | String | `.` | Base dir for **default** per-language output roots, resolved relative to the config file. The shipped `..` places generated projects as siblings of `tom_specs_clitool` under `tom_ai/ai_build/`. |
| `document-roots` | List\<String\> | *all 15 roots* | Document root type names to generate; empty/absent means every root. |
| `languages` | List | *(required)* | Generation targets, in order. Each entry is a token string or a `{language, output}` map. |

**Language tokens** are case-insensitive and alias-aware (`js`→`javascript`,
`ts`→`typescript`, `golang`→`go`, `rs`→`rust`, `c++`/`cxx`→`cpp`, `py`→`python`).
Each resolves to a package-safe **slug** used in the project name
`tom_som_<slug>_<version-label>`. The parser rejects an empty/unknown/duplicate
language, a wrong-typed value, a non-string `document-roots` entry, or a
document lacking the `tom-spec-object-model` block.

### Running the generator

```bash
# Generate every configured language target from the default config:
dart run bin/tomspecs.dart :som-generate

# Use a specific config and override key paths:
dart run bin/tomspecs.dart :som-generate \
  --config tom_som.yaml \
  --model   ../tom_specs_model \
  --runtime ../tom_som_dart_runtime \
  --py-runtime ../tom_som_python_runtime
```

| Option | Default | Purpose |
| --- | --- | --- |
| `-c, --config` | `<clitool>/tom_som.yaml` | The `tom-spec-object-model` config YAML. |
| `--model` | `<ai_build>/tom_specs_model` | The source model package to read. |
| `--runtime` | `<ai_build>/tom_som_dart_runtime` | Dart runtime package the generated pubspec depends on. |
| `--py-runtime` | `<ai_build>/tom_som_python_runtime` | Python runtime the generated manifest depends on. |
| `--java-runtime` | `<ai_build>/tom_som_java_runtime` | Java runtime the generated manifest depends on. |
| `--js-runtime` | `<ai_build>/tom_som_javascript_runtime` | JavaScript runtime the generated manifest depends on. |
| `--ts-runtime` | `<ai_build>/tom_som_typescript_runtime` | TypeScript runtime the generated `file:` dep points at. |
| `--go-runtime` | `<ai_build>/tom_som_go_runtime` | Go runtime the generated `go.mod replace` targets. |
| `--rust-runtime` | `<ai_build>/tom_som_rust_runtime` | Rust runtime the generated `Cargo.toml` path dep targets. |
| `--c-runtime` | `<ai_build>/tom_som_c_runtime` | C runtime the generated `Makefile` `RUNTIME_DIR` targets. |
| `--cpp-runtime` | `<ai_build>/tom_som_cpp_runtime` | C++ runtime the generated `Makefile` `RUNTIME_DIR` targets. |
| `--model-version` | major component of the model version | Override the integer model-version stamp. |
| `-h, --help` | — | Usage. |

Only the runtime options for languages actually listed in the config's
`languages` block matter; the rest keep their defaults and are unused.

**Version stamp.** The integer model-version and the human label are read from
the model's `lib/src/version.versioner.dart` (`version`, `buildNumber`,
`gitCommit`, `buildTime`). The `buildTime` is reused as the meta-data's
`generatedAt`, so re-running the generator without rebuilding the model produces
a **byte-identical** tree (idempotent; SOM §4.3). The committed artefacts are the
authoritative output — consumers never run the generator (SOM §4.3).

> The generator only **writes** the module/`lib`, `meta/`, `schemas/`, and the
> manifest; it **never deletes** files. Hand-authored `test/`, `example/`, and
> `examples/` directories survive regeneration.

**Freshness gate.** Regenerate after **every** change to `tom_specs_model` — the
meta is lossless, so even a reworded doc comment or an added annotation argument
changes all nine packages. This is enforced, not remembered: a canonical run
writes `tool/model_surface.stamp.json` with a fingerprint of the model it read,
and `test/model_freshness_test.dart` fails in the **default** suite when the
model has moved since. See
[`doc/generating.md`](doc/generating.md#the-freshness-stamp)
for what the fingerprint covers and what it deliberately ignores. Commit the
stamp together with the regenerated artefacts.

The same run also regenerates `tom_specs_model`'s own
`lib/src/generated/spec_ops.g.dart`, the `SpecClassOps` registry — it is
generated from the same model by the same reader, so it goes stale at the same
moment, and one stamp certifies both.

**Member serialization order.** `tomspecs :model-stamp-order --package
../tom_specs_model` rewrites the model source to pin each member's on-disk
emission order (0-based, per class, source-declaration order). The ordinal flows
through `ModelReader` → `ModelJsonExporter` into the meta-data, so every language
serialises members in the authored order. Re-run it after any model edit that
adds, removes, or reorders fields; it is idempotent (old annotations are stripped
and renumbered).

### The `tomspecs` binary

`bin/tomspecs.dart` is the package's only entrypoint: every tool is a command of
this one binary, on `tom_build_base`'s command framework, named by subject.
The scripted checks (`:spec-check`) run on `tom_aibuild_base`'s D4rt engine,
the tool base buildkit runs its scripts on, with the check API and the SOM
runtime's bridges of `tom_som_dart_scripting` added to it:

```text
dart run tom_specs_clitool:tomspecs --help
dart run tom_specs_clitool:tomspecs :<command> --help
dart run tom_specs_clitool:tomspecs --version
dart run tom_specs_clitool:tomspecs :gate-format :gate-section-citations
```

- **Several commands per call.** Commands run in order, and the first that
  fails ends the run with its own exit code: 0 clean, 1 findings, 2 bad usage,
  3 a refused spec check. Several commands in one call is the efficient way to
  run them: the commands share what they load (see below).
- **Options.** A command accepts only the options it declares (an undeclared
  option is bad usage, exit 2), and gets the declared defaults of the options
  it was not given.
- **Version.** `tomspecs --version` prints the package version and the build
  from the versioner stamp (`lib/src/version.versioner.dart`, `buildkit
  :versioner`).
- **In process.** Every command runs its function in the binary's own
  process; no command starts another of this package's tools, and formatting
  goes through the linked `dart_style` (`lib/src/dart_format.dart`).

#### What the commands of one call share

A call of several commands (`tomspecs :spec-validate … :spec-usage …
:spec-check …`) decodes each document once: the documents (found by their
exact text, so a file an earlier command of the call wrote is read again), the
root each names, the meta trees and the DocSpecs schemas are kept for the call
(`lib/src/spec_load_cache.dart`), and every command gets its own copy of a
document, so one that changes a document in memory changes nothing the next
reads. The scripted checks' D4rt interpreter is the process's one, so it
starts once per call. The output is what the commands print run one by one
(`test/spec_load_cache_test.dart`). A call of one command keeps no cache.

Measured on Tom UAM's 13 documents (29 MB of YAML, the Blueprint 21 MB),
tomspecs compiled ahead of time, on mbp under load, two alternating runs each:
loading the whole set (root detection, decode, schemas) costs about 3 s per
command.

| Run | Without the shared load (run 1 / run 2) | With it (run 1 / run 2) |
| --- | --- | --- |
| `:spec-text-references`, 13 documents, alone | 11.7 s / 10.2 s | 8.3 s / 8.9 s |
| `:spec-usage`, alone | 14.6 s / 8.4 s | 10.3 s / 9.4 s |
| `:spec-inventory`, alone | 29.2 s / 21.0 s | 19.6 s / 17.7 s |
| `:spec-check`, Blueprint and Information Model, alone | 3.4 s / 2.6 s | 3.1 s / 2.8 s |
| **The four in one call** | **46.2 s / 37.7 s** | **27.8 s / 24.8 s** |

Alone, a command runs as it did (the differences are the machine's load); in
one call, the commands after the first take their documents from the call,
and `:spec-check`'s own load drops from 2–4 s to 0.15 s.

The **Options** column is each command's whole option surface bar `--help`, and
`test/entrypoint_options_test.dart` holds it against the command's declared
options in both directions — an option added without a mention here fails, and
an option named here that no longer exists fails. It is enumerated rather than
summarised because the rows that drifted did so by summarising: one described
nine inputs as "two", and a reader who trusted it ran the checks over four
inputs fewer than they take.

| Command | What it does | Options |
| --- | --- | --- |
| `:spec-validate` | Validate a specification document on its three tiers | `--root` `--assembled-out` `--markdown-out` `--json` |
| `:spec-impact-walk` | Walk every root and section of a specification for a change's impact | `--spec-root` `--documents` `--file` `--root` `--tests` `--code` `--out` `--json` |
| `:spec-render` | Validate a document and write its Markdown rendition | — |
| `:spec-readable` | Write a readable rendition, or merge an edited one back | `--drop` `--unmark` `--appendix` `--appendix-references` `--heading-divs` `--merge-onto` `--base` `--write` |
| `:spec-import-answers` | Import the answers typed into a rendition into the document's YAML, or the edits of one section of it | `--dry-run` `--allow-other-edits` `--section` `--prm` `--change-items` `--allow-released` |
| `:spec-accept-marks` | Accept every inline change mark of a document in place | `--under` `--write` |
| `:spec-mark-secondary` | Write the secondary prose of a document in the reading notation | `--under` `--kinds` `--reflow` `--all` `--write` |
| `:spec-required-fields` | Check required form fields and typed values | — |
| `:spec-question-register` | Check a question index against the document's question blocks | `--write` `--spec-root` |
| `:spec-feature-register` | Check that every functional requirement is linked by one feature | — |
| `:spec-blueprint-coverage` | Check the Blueprint's upper-level lists against the lower levels: every requirement in one in-scope item, the access handlers declared and used, operations and screen actions naming each other | — |
| `:spec-idea-coverage` | Check the requirements' coverage of the Project Idea | `--exclusions` `--all` `--spec-root` |
| `:spec-authorization` | Check that operations, role matrix, screens and use cases agree, and the role lists, entitlements and process roles | `--spec-root` |
| `:spec-coverage` | Report how much of the model a document fills | `--tsv` `--spec-root` |
| `:spec-text-references` | Check the identifiers the documents' texts name, and REST shapes | `--json` `--spec-root` |
| `:spec-operations` | Check that the operation registry agrees with itself | `--json` |
| `:spec-data-model` | Check that the data model agrees with itself | `--json` |
| `:spec-message-keys` | Check that the message-key registry is complete | `--json` |
| `:spec-usage` | List the registry entries nothing reaches, as warnings | `--json` |
| `:spec-inventory` | Write the inventory a consistency round works from | `--out`, `--json` |
| `:spec-check` | Run the project's scripted checks (D4rt) in one process | `--spec-root`, `--config`, `--rounds`, `--strict`, `--json` |
| `:spec-fill-frem` | Fill each functional requirement's FREM from the document's git history | `--dry-run` `--rendition` |
| `:spec-sync-report` | Validate a set of documents against each other, a release document `PRM` with its Blueprint included; writes nothing | `--pairs` `--at-gate` `--json` |
| `:spec-backfill` | Carry the Phase 3 documents' values into the Blueprint | `--path` `--stage-folder` `--prm` `--change-items` `--allow-released` `--pairs` `--dry-run` `--json` |
| `:spec-prefill` | Start a Phase 3 document from the Blueprint | `--root` `--target` `--stage-folder` `--prm` `--change-items` `--allow-released` `--pairs` `--dry-run` `--json` |
| `:spec-normalize` | Write every value of the documents in its canonical form (one-time pass) | `--worklist` `--stage-folder` `--dry-run` `--json` |
| `:spec-lint` | Check a document's values against the shared Markdown lint rules, and warn about placeholders left in them | `--config` `--markdownlint` `--spec-root` `--strict` `--json` |
| `:spec-derive-fields` | Derive the derived places of one document | `--unmarked` `--author` `--at` `--stage-folder` `--prm` `--change-items` `--allow-released` `--dry-run` `--json` |
| `:spec-rename-id` | Rename a section id in every document of a set | `--from` `--to` `--shared-ok` `--product` `--prm` `--change-items` `--allow-released` `--dry-run` `--json` |
| `:spec-prm-migrate` | Move the Blueprint's deprecated release fields into a release document | `--blueprint` `--detail` `--prm` `--expected-revision` `--stage-folder` `--dry-run` `--json` |
| `:spec-status` | Write the specification status matrix (quality/status.md) | `--output` `--summary` `--dry-run` |
| `:spec-release-create` | Create a release folder from its base release's folder | `--to` `--version` `--kind` `--line` `--product` `--from` `--releases` `--stage-folder` `--date` `--author` `--dry-run` `--json` |
| `:spec-round-end` | End a review round: the round change report, then the release's change marks removed | `--release` `--from-commit` `--out` `--round` `--step` `--prm` `--report-only` `--stage-folder` `--expected-revision` `--dry-run` `--json` |
| `:spec-section-history` | Write one section's history through a release from its round reports | `--release` `--section` `--out` `--reports` `--document` `--if-stale` `--json` |
| `:spec-diff` | Compare two specification versions: every change added, removed, moved or changed | `--from` `--to` `--from-ref` `--to-ref` `--repo` `--from-empty` `--path` `--marks` `--json` `--out` |
| `:spec-impact-set` | Write a release's impact set from the impact walk and the verdicts | `--walk` `--verdicts` `--documents` `--out` `--extracts` `--backlinks` `--tests-map` `--prm` `--evaluation` `--stage-folder` `--dry-run` `--json` |
| `:spec-release-report` | Write a release's change report: its rounds, base to release, the completeness check and the generated artefacts | `--release` `--base` `--from-empty` `--out` `--reports` `--prm` `--base-ref` `--release-ref` `--extracts` `--ir` `--code` `--tests` `--max-diff-lines` `--overwrite` `--stage-folder` `--dry-run` `--json` |
| `:spec-change-set` | Write a release's change set: change items added, taken, removed, dropped and moved in its PRM | `--prm` `--blueprint` `--ops` `--add` `--category` `--title` `--source` `--link` `--status` `--take` `--remove` `--drop` `--move` `--to` `--reason` `--stage-folder` `--expected-revision` `--dry-run` `--json` |
| `:spec-merge` | Merge two versions of a specification against their common base | `--base` `--ours` `--theirs` `--base-ref` `--ours-ref` `--theirs-ref` `--repo` `--out` `--path` `--report` `--stage-folder` `--expected-revision` `--dry-run` `--json` |
| `:spec-take-in` | Take another line's released release into a release in work | `--release` `--from` `--base` `--impact` `--phase` `--releases` `--report` `--date` `--author` `--stage-folder` `--expected-revision` `--dry-run` `--json` |
| `:spec-replay` | Set up another line's released release as a new patch release | `--items` `--onto` `--to` `--version` `--line` `--select` `--releases` `--owe` `--release` `--date` `--stage-folder` `--dry-run` `--json` |
| `:spec-sync-check` | Check the shared sections against a partner product | `--release` `--files` `--product` `--partner` `--partner-product` `--agreed` `--point` `--out` `--result` `--plan-out` `--filed` `--quest` `--partner-quest` `--json` |
| `:spec-consolidate` | Consolidate what a major's released releases delivered | `--releases` `--tag` `--repo` `--major` `--out` `--json` |
| `:spec-dep-check` | Check a release's dependency changes and change items against the todos | `--prm` `--quests-root` `--blueprint` `--integration` `--prm-set` `--since` `--gate` `--json` |
| `:spec-dep-update` | Run a release's dependency update: file, back-sync, check, write, propose | `--prm` `--quests-root` `--owner-quest` `--blueprint` `--integration` `--prm-set` `--provider-prm` `--root` `--prm-source` `--phase-date` `--gate` `--plan-out` `--applied` `--stage-folder` `--expected-revision` `--dry-run` `--json` |
| `:spec-candidates-sync` | Plan the sync of a product's candidates group with the open scope | `--blueprint` `--quests-root` `--quest` `--product` `--prm` `--root` `--blueprint-source` `--plan-out` `--json` |
| `:spec-derivation-check` | Check the derivation of tests from criteria, examples and clarifications | `--release` `--files` `--backlinks` `--tests-map` `--out` `--result` `--json` |
| `:spec-red-green` | Run a defect item's regression tests on the base and on the release | `--release` `--item` `--repo` `--base-ref` `--release-ref` `--worktrees` `--package` `--repeat` `--runner` `--test-command` `--tests` `--backlinks` `--tests-map` `--expected-revision` `--stage-folder` `--dry-run` `--json` |
| `:spec-suite-check` | Check that the tests mapped to clarifications are in the suite and pass | `--release` `--files` `--backlinks` `--tests-map` `--suite` `--result` `--json` |
| `:spec-regression` | Compare today's test run with the base release's frozen baseline | `--baseline` `--run` `--inverted` `--release` `--final` `--freeze` `--out` `--result` `--json` |
| `:spec-root-migrate` | Move a spec root in today's layout into its first release folder | `--spec-root` `--version` `--product` `--refs` `--providers` `--commit` `--dry-run` `--json` `--progress` |
| `:spec-merge-driver` | The git merge driver of *.tomspecs.yaml, its registration and renditions | `--install` `--install-hook` `--check` `--uninstall` `--render-merged` `--repo` `--from` `--json` |
| `:spec-release-view` | Render a release's documents filtered by the features it delivers | `--release` `--later` `--path` `--out` `--json` |
| `:spec-release-notes` | Write the notes of a release: change set, delivery, diff summary | `--release` `--base` `--out` `--json` |
| `:spec-trace` | Trace a change item to its sections, areas, code and tests | `--release` `--item` `--section` `--extracts` `--backlinks` `--tests-map` `--evidence` `--phase` `--out` `--json` |
| `:spec-major-baseline` | Reset the history at a major; the clarification merge worklist and check | `--release` `--previous` `--repo` `--consolidation` `--date` `--author` `--expected-revision` `--stage-folder` `--clarifications` `--check-clarifications` `--backlinks` `--tests-map` `--change-item` `--dry-run` `--json` |
| `:spec-sync-agree` | Record a passed synchronization point and its agreed versions | `--release` `--partner` `--partner-product` `--point` `--decision` `--date` `--expected-revision` `--stage-folder` `--force-released` `--dry-run` `--json` |
| `:md-links` | List the links of Markdown files, the ones that do not resolve marked | `--dead` `--json` |
| `:md-relink` | Rewrite links to a moved document by a mapping | `--map` `--dry-run` |
| `:spec-answers` | Extract a review round's answers, comments, comment threads and marks (answers.md) | `--output` `--path` `--title` `--open` `--threads` `--marks` `--counts` |
| `:codespecs-validate` | Run the derivation-contract checks over a CodeSpecs trio or its IR | `--shared` `--client` `--server` `--ir` `--regenerated-ir` `--migrations` `--extracts` `--cs-vocabulary` `--core-source` `--regenerated-shared` `--regenerated-client` `--regenerated-server` `--json` `--record-gaps` `--backlinks` |
| `:codespecs-areas` | Regenerate the CodeSpecs area catalogue | `--mapping` `--prompt` `--output` `--check` |
| `:ir-from-codespecs` | Write the IR of a CodeSpecs trio | `--shared` `--client` `--server` `--out` `--areas` |
| `:ir-map` | Write code from the IR through a mapper | `--out` `--ir` `--mapper` `--spec` `--unit` |
| `:ir-emit` | Write what a standard can express of the IR | `--out` `--ir` `--spec` `--unit` `--standard` `--areas` |
| `:ir-export` | Write the IR as JSON | `--out` `--ir` `--format` |
| `:som-generate` | Generate the nine SOM language packages from the model | `--config` `--model` `--runtime` `--py-runtime` `--java-runtime` `--js-runtime` `--ts-runtime` `--go-runtime` `--rust-runtime` `--c-runtime` `--cpp-runtime` `--model-version` |
| `:som-parity` | Report capabilities some language plane does not carry | `--manifest` `--container-root` `--verbose` |
| `:model-outline` | Write the class-tree outline of a model root | `--package` `--root-type` `--output` `--max-line-length` `--show-schema-annotations` `--stop-at-detailed-in` |
| `:model-json` | Export the model class graph as JSON | `--target` `--package` `--output` `--model-version` `--model-label` |
| `:model-spec-ops` | Generate the spec_ops.g.dart registry | `--package` `--output` |
| `:model-stamp-order` | Stamp @SerializationOrder on every model member | `--package` `--dry-run` |
| `:schema-docspecs` | Generate the DocSpecs schemas of the model roots | `--package` `--out-dir` `--version` `--label` |
| `:schema-docspecs-yaml` | Generate the JSON Schema of the on-disk DocSpecs YAML | `--out-dir` |
| `:app-registry-tests` | Derive the registry part of an application's test suite | `--out` `--harness-import` `--check` |
| `:editor-summaries` | Generate the analyzer summaries for one consumer | `--package` `--out-dir` `--sdk-only` |
| `:editor-build` | Build and package the TomSpecs editor | `--os` `--model` `--editor` `--summaries` `--generate-summaries` `--buildkit` `--no-flutter-build` |
| `:gate-format` | Report every governed Dart file dart format would rewrite | `--manifest` `--container-root` |
| `:gate-api-signatures` | Report API-summary signatures that disagree with the code | `--manifest` `--container-root` `--package` |
| `:gate-dartdoc` | Build the governed packages' API docs and report their warnings | `--manifest` `--container-root` `--package` |
| `:gate-doc-coverage` | Check public-API dartdoc coverage against the manifest | `--manifest` `--root` `--report` `--raise` |
| `:gate-oe-citations` | Check that every cited OE- id is defined | `--register` `--root` `--verbose` |
| `:gate-section-citations` | Resolve every § citation of the TomSpecs documents | `--doc` `--extra` `--default-readmes` `--doc-folder` `--default-doc-folders` `--source` `--default-sources` `--verbose` |
| `:gate-todo-citations` | Check that every cited quest-todo id still resolves | `--doc` `--extra` `--default-readmes` `--doc-folder` `--default-doc-folders` `--quest` `--vocabulary` `--verbose` |
| `:gate-release-closure` | Check that the release set is dependency-closed | `--manifest` `--container-root` `--verbose` |
| `:gate-release-drift` | Report release packages changed since their version was set | `--manifest` `--container-root` `--verbose` |
| `:gate-extension-bundles` | Report the extension's bundled copies of ai_build behind its HEAD | `--ai-build` `--extension` `--json` `--verbose` |
| `:gate-shipped-paths` | Report shipped-script path literals that resolve nowhere | `--package` `--container-root` `--verbose` |
| `:gate-spec-tree-duplication` | Report doc lines newly stated in both spec-tree surfaces | `--record` `--baseline` `--container-root` |

### What each command does

The commands in more detail, for those whose purpose is more than the one line
of the table above.

| Command | Purpose |
| --- | --- |
| `:som-generate` | Generate the per-language `tom_som_<slug>_<label>` projects ("Running the generator" above). |
| `:model-json` | Export the resolved meta-data class graph alone. Refresh either **committed** asset with `--target editor` / `--target reviewer` — the target owns both the path and the version stamp, which the two assets pin differently (`tom_specs_model/doc/tom_specs_model_meta_schema.md`, "Refreshing the committed assets"). `--package` + `--output` is for ad-hoc exports elsewhere, and `--model-version` / `--model-label` override the stamp it writes. |
| `:model-outline` | Render a class-tree outline of the model from any document root. `--root-type` picks the root; the two `--show-schema-annotations` / `--stop-at-detailed-in` flags set how much of each class is rendered, and `--max-line-length` wraps it. |
| `:gate-todo-citations` | Check that every quest-todo id cited inline in `tom_specs_model/doc` and in the cited project READMEs still names **exactly one open** todo. Exits `1` on a citation of closed or non-existent work, and on a bare stem that several todos answer to. `--no-default-readmes` scans the doc folder alone; `--doc` retargets it, `--extra` adds a file, `--doc-folder` adds a package `doc/` tree (`--no-default-doc-folders` drops the default ones), `--quest` names the todo corpora to resolve against and `--vocabulary` the token allowlist; `--verbose` lists every resolution. Run by `tool/regenerate_outlines.sh` and by `test/todo_citations_test.dart` (see below). |
| `:gate-section-citations` | Resolve every `§` citation in `tom_specs_model/doc` against `index.md`'s citation convention — a bare `§N` means *this* document. Exits `1` on a citation that resolves to no heading. The gate is **closed**: its default corpus is the doc folder, every TomSpecs README (`defaultCitedReadmes`), every package `doc/` folder (`defaultCitedDocFolders`) and the comments of every citing source tree (`defaultCitedSourceRoots` — each package's `lib/`, `bin/`, `test/` and `tool/`). The last two enumerate *roots* and discover the files beneath them, so a guide or a source file added tomorrow is gated the day it is written. Comments are read per kind: Dart's `///` through a **parse** (a line scan reads a test fixture's string literal as a doc comment), `#` in shell/Python/YAML, `//` in the C family the eight non-Dart SOM planes are written in. `--extra <file>` adds one more file to that corpus, `--doc-folder <dir>` adds a package `doc/` tree, `--doc` retargets the doc folder and `--source` the source roots, and `--no-default-readmes` / `--no-default-doc-folders` / `--no-default-sources` drop any default set; `--verbose` lists every resolution. |
| `:gate-oe-citations` | Resolve every `OE-` id cited in the editor project, the doc folder and the quest's bookkeeping against the Open-Ends Register (`tom_specs_editor_specification.md` §22). Exits `1` on a citation with no register row, and on a register that defines one id twice. `--root` / `--register` retarget it; `--verbose` lists every resolution. |
| `:gate-format` | Report every governed Dart file `dart format` would rewrite, against the committed manifest (`tool/format_set.yaml`). Formats with the linked `dart_style` (`lib/src/dart_format.dart`), never `dart format` as a process, each file in its package's language version as `dart format` takes it; the formatter is pinned to the SDK's own (`test/dart_style_pin_test.dart`), so the gate and the command developers run agree. **Reports, never repairs** — `dart format <path>` is the repair, and a gate that rewrote files would edit a branch at a moment nobody chose. Enumerates the files itself so `*.b.dart` can be excluded: `tom_spec_engine`'s generated D4rt bridge is 973,181 lines and costs five minutes against four seconds for everything else. `test/format_test.dart` runs it in the default `dart test`. Exits `1` unformatted, `2` could not run (a file that does not parse). |
| `:gate-shipped-paths` | Check that every relative path literal in a **shipped** script of the ten publishable Dart packages resolves onto something that exists inside that package. The defect it exists for: `tom_som_dart_v0` published six examples of which **three could not run**, each reading a document from the unpublished `tom_som_conformance`; four `tool/` scripts and one shipped `test/` file had the same fault, and it was found twice by accident before it was found on purpose. **Both resolution bases are tried** — `File('x')` resolves against the cwd (the package root under `dart run`/`dart test`) and `Platform.script.resolve('x')` against the script's own directory, and which applies is not visible from the literal — so a literal is accepted when *either* lands inside the package. Scope is `example/`, `examples/`, `bin/`, `tool/` and `test/`, minus anything a `.pubignore` takes out of the archive: `pub publish` ships `test/`, so a package whose tests are workspace-bound takes `test/` out with a `.pubignore` entry, and a single workspace-bound test is taken out by a `.pubignore` entry naming its file. Comments and `import`/`export` directives are skipped, and so is a line ending in the comment `// shipped-path: not a path` — a `../` string that names a document place, not a file (a `countOf` target `../<SECTIONID>`). `--package` repeats to retarget, `--container-root` relocates, `--verbose` lists every scan. Exits `1` naming each file, line and literal. `test/shipped_script_paths_test.dart` runs it in the default `dart test`. |
| `:gate-spec-tree-duplication` | Report every doc-comment line over 45 characters stated in **both** `tom_specs_reviewer/lib` and `tom_ai/modules_forge/tom_specs_editor/lib`, against the committed baseline (`tool/spec_tree_shared_docs.txt`). The two apps render the same class graph through parallel widget trees, and **the hazard is asymmetric**: the reviewer is documentation-gated at 100% with `public_member_api_docs` enabled and the editor is out of documentation scope (`tom_specs_documentation_standard.md` §6), so a forked explanation is maintained on one side only and drifts on the other with nothing saying so. **A ratchet, not a "must be empty" check**: some duplication is the intended end state — when a rule moves to `tom_som_dart_runtime` and both trees *cite* it, the citation reads the same in both — so demanding zero would push a writer to paraphrase one of the two apart, which is the drift being prevented. The set may shrink and never grow; `--record` re-records it, and a shrink is reported with the lines to re-record. `test/spec_tree_duplication_test.dart` runs it in the default `dart test`. Exits `1` on a new shared line, `2` if either tree is missing. |
| `:gate-doc-coverage` | Check **public-API dartdoc coverage** against the committed manifest (`tool/doc_coverage_manifest.yaml`), which transcribes the `tom_specs_documentation_standard.md` §5 bars — 95% for the libraries, tools and SOM runtimes, 90% for `tom_specs_reviewer`. Parses every `lib/**.dart` with the analyzer (not a regex: the campaign's own scanner needed twelve corrections before it agreed with the lint) and counts each public declaration and public member, excluding what `public_member_api_docs` excludes — synthetic members, `@override` members, and the setter half of a getter/setter pair. **Ratchet only**: a floor may rise and never fall, and `--raise` refuses to lower one, reporting a held floor as a regression rather than as approval. Also fails a package that does not enable the lint, and any entry for an exempt (generated `tom_som_*_v0`) or excluded (`tom_specs_editor`) package. `test/doc_coverage_test.dart` runs it in the default `dart test`. |
| `:gate-api-signatures` | Hold every signature a governed package's **API summary** quotes to the code (`tool/api_signature_set.yaml`). Resolves every public library under the package's `lib/` (generated `*.b.dart` bridges aside) with the analyzer and compares each quoted member with its element: that it exists, `const` / `factory` / `static`, its return type, each parameter's kind, type and default. Types are compared structurally, so a typedef, a raw generic or a function type with parameter names is the type it expands to. A fence that does not parse as declarations is a fault unless it parses as statements, which makes it a usage sample. A package joins the set only once it reads zero; `--package` surveys one first. `test/api_signatures_test.dart` runs it in the default `dart test`. Exits `1` on a disagreement, `2` when nothing was compared. |
| `:gate-dartdoc` | Build each governed package's API documentation (`tool/dartdoc_build_set.yaml`) and fail on **any** `dart doc` warning, and on any link in doc-comment prose into a package that is neither the writer, the SDK, a direct dependency nor re-exported by one — `dart doc` binds an unresolvable name to whatever package answers, without a warning. Builds four packages side by side, reads the rendered pages, deletes them. A package joins the set only once it is silent; `--package` surveys one first. `test/dartdoc_build_test.dart` runs it in the default `dart test`. Exits `1` on a warning, error or stray link, `2` when a build failed without a verdict or rendered no doc prose. |
| `:som-parity` | Report a capability the shared **contract** names that some language plane does not carry — the question the conformance corpus cannot ask, since it proves the nine ports agree about what they SHARE and is blind to what only one of them has. The vocabulary is the lowerCamelCase tokens of the conformance corpus filtered to what the **reference plane** (Dart) implements: taking it from Dart's sources alone reported 185 one-plane tokens, almost all local names, and a check whose first run reports 185 things is one nobody runs twice. Matching is by **containment over normalised identifiers**, which folds `enumValueUnknown` / `ENUM_VALUE_UNKNOWN` / `EnumValueUnknown` together and folds C's prefixed spelling (`som_doc_add_list_item` contains `addlistitem`) — without it, 26 of the first run's 31 findings were C being C. Acknowledged asymmetries live in `tool/som_parity_exceptions.yaml`, and an entry covers only the planes it measured, so the same gap spreading to one more plane goes red. An entry that outlived its gap is reported too. Exits `1` on either. `test/som_parity_test.dart` runs the same walk in the default `dart test`. |
| `:gate-release-closure` | Check that the release-1 package set (`tool/release_set.yaml`) is **dependency-closed**: no member reaches, directly or transitively, a workspace package outside the set other than an approved published crossing — and never an excluded package (`tom_spec_engine*`, editor, reviewer, `tom_brain_*`, `tom_assistant*`, `tom_d4rt_generator`), which is red even if allowlisted. D4rt itself crosses: `tom_aibuild_base` and `tom_d4rt` are approved crossings, for the scripted checks. Walks `dependencies` transitively (continuing *through* approved crossings), classifies members' `dev_dependencies` and every `dependency_overrides` entry, verifies `path:` deps land on the manifest's directory for the name, and existence-checks the non-Dart source-only members. Exits `1` naming each offending edge. `test/release_closure_test.dart` runs the same walk in the default `dart test` run, so a dependency added later goes red rather than passing unseen. |
| `:gate-release-drift` | Report which release-set members have moved since the commit that **introduced their current `version:` line**, and fail on any that are not acknowledged. The anchor is the version bump rather than a release tag, because these packages publish one at a time; the earliest commit that set the string wins, so a version reverted and re-applied still anchors to the first time. Each package's history is read in the repository that actually holds it — `tom_core_codespecs` is in a different one, and a single container-root `git` would report no history for it and call that clean. Drift is failed only when `unpublished_drift:` does not name the package: a gate that failed on any drift would be red from the first edit after every publish. A version no commit ever set is a violation, not a pass. When `published_from:` records the commit the current version was actually published from (a change landed between the bump and the publish), that commit is the anchor instead; a record for an older version, or a commit outside `HEAD`'s history, is ignored. |
| `:gate-extension-bundles` | Report which of the VS Code extension's bundled copies of ai_build are behind ai_build's committed **HEAD**, and the command that repacks each — run by hand after an ai_build change, in place of finding out from the extension's failing tests. Three copies, each against its own record: the **SOM TypeScript packages** (`vendor/tom_som/*.tgz`; `versions.json` records the versions, the `modelHash` and `aiBuild.head` / `dirty`, the commit `npm run som:pack` packed) are stale when a file of either package outside its tests changed since that commit, when the pack held uncommitted changes, or when HEAD's versions or `modelHash` differ — a record without the commit is *unmeasured*; the **CodeSpecs resources** (`resources/codespecs/*`) are compared byte for byte with their five source files at HEAD; the **`tomspecs` binary** (`bin/<platform>/tomspecs`; its stamp `tomspecs.build.json` records `clitool.head` / `dirty`) is stale when one of the files it is built from — the clitool's `lib/**.dart`, `bin/tomspecs.dart`, `pubspec.yaml`, `pubspec_overrides.yaml`, and `lib/**.dart` / `pubspec.yaml` of every sibling the overrides name — changed since. HEAD is the reference because a repack takes the committed state (`--from-head`), so another session's uncommitted edit is never reported as a due repack. The repack commands, run in the extension folder: `npm run som:pack -- --from-head` (the packages and the resources), `node scripts/build-som-packages.cjs --catalog-only --from-head` (the resources alone), `npm run codespecs:build -- --from-head` (the binary, compiled from an export of HEAD and stamped with that commit, `dirty: false`). `--ai-build` / `--extension` relocate, `--json` prints the report (format `extension-bundles`), `--verbose` lists every changed file. Exits `0` when every copy is fresh, `1` when one is stale, unmeasured or missing, `2` on a usage error. `test/extension_bundles_test.dart`. |
| `:model-stamp-order` | Re-stamp `@SerializationOrder(n)` on every model member in source declaration order (SOM §5.2). Run this on `tom_specs_model` after editing the model (`--package`), before regenerating; `--dry-run` reports what it would rewrite. |
| `:spec-validate` | Validate one TomSpecs document — a `*.tomspecs.yaml` or a SOM-rendered `*.tomspecs.md` — on three tiers that all run every time: decode against the model, the DocSpecs schema of its root over the markdown rendition (completeness), and `validateDocument` (values, the link checks of the document included). The root is detected from the document, or named with `--root`; any of the fourteen roots. Several documents are fragments of one document: each is decoded, they are assembled — a place two fragments both write is refused as an `overlap` — and references are judged on the assembly; `--assembled-out` writes it. `--markdown-out` also writes the rendition the schema tier judges (the table layout: form tables, list and section tables, heading anchors); `--json` writes the report in the shape `:codespecs-validate --json` uses (format `spec-validation`). Beside the tiers it reports **warnings**, the filled form fields the model declares deprecated (`WARNING [deprecatedField]`) and the form preambles holding prose, which is read with the form's fields (`WARNING [preambleProse]`; both in the JSON's `warnings`); a warning never changes the exit code. Exits `0` clean, `1` with findings, `2` on bad usage. See [doc/validating_a_document.md](doc/validating_a_document.md). |
| `:spec-impact-walk` | The impact walk of the `tom_specs` change mode (Phase 0, step `impact`): every section of every document root of the model for a specification — filled or not, the roots the project never created included — with its section-id chain, model class, whether it holds values, and its CodeSpecs routing; an empty list of sections shows what a new item holds at `<list>/*`. The documents are the `*.tomspecs.yaml` files directly in the spec root's `documents/` folder — or, in the older layout, directly in its `phase*` folders (the step folders below hold round copies) —, the folder `--documents` names (a release folder's `documents/`, read as given), or the `--file`s given; `--spec-root` is needed only without `--documents` and `--file`, the level then read from `--documents`' parent. Beside the table, the project's level: the documents present, the Project Idea, the CodeSpecs extracts and gate record, the IR, the gate checklists and reports, the `--tests` and `--code` folders given, and the phases reached and left out. Writes Markdown (one table per root, then § Level; `--root` narrows the tables) or `--json`, to stdout or `--out`. Exits `0`, `2` on bad usage. The walk is the runtime's `spec_impact_walk`. |
| `:spec-render` … `:spec-fill-frem` | The TomSpecs process checks on any project's document, one command each: `:spec-render` (and write the rendition), `:spec-import-answers` (the answers typed into the rendition, into the YAML, in place), `:spec-accept-marks` (every change mark accepted in place, for a document too large for a re-encode), `:spec-required-fields`, `:spec-question-register`, `:spec-feature-register`, `:spec-blueprint-coverage`, `:spec-idea-coverage`, `:spec-authorization` (also the role lists, entitlements and process roles), `:spec-coverage`, `:spec-fill-frem` (each functional requirement's `FREM` from the document's git history) `:spec-text-references` (the identifiers the texts name and REST shapes, as warnings) `:spec-operations` (the operation registry agrees with itself) `:spec-data-model` (the data model agrees with itself), `:spec-message-keys` (the message-key registry is complete), `:spec-usage` (the registry entries nothing reaches, as warnings), `:spec-inventory` (the inventory a consistency round works from) and `:spec-check` (the project's scripted checks: D4rt scripts configured in `checks/scripted_checks.yaml`, its own and those of the rule sets tomspecs bundles — `rule_sets/`, bundled into the binary with `dart run tool/bundle_rule_sets.dart` — run in one process on tom_aibuild_base's warm D4rt engine). The project's data is read from `<spec-root>/checks/`. Exits `0` clean, `1` with findings, `2` on bad usage. See [doc/process_checks.md](doc/process_checks.md). |
| `:spec-sync-report` … `:spec-rename-id` | The document set of a project (`tom_specs_model_rules.md` §9.7), one command each over the documents given (`*.tomspecs.yaml` or rendered `*.tomspecs.md`; files of one root are fragments and are assembled): `:spec-sync-report` (the set's validation and each document's own findings; a set holding a release document `PRM` is also checked with its Blueprint — the references, the categories its release kind takes, the features blocked by unavailable dependency changes, the heading change ids, the defect details and the delivery conditions (`tom_specs_model_rules.md` §2.7) — those findings listed as `RELEASE FINDING` / `RELEASE INFO` lines, under `releaseFindings` in `--json` and counted in its `countsByCode`; `--at-gate` makes a missing part of a defect detail a finding instead of an info entry; writes nothing), `:spec-backfill` (each Phase 3 document's values into the Blueprint, as plain values, with a revision entry; a set holding marks is refused), `:spec-prefill` (a Phase 3 document of `--root` started from the Blueprint, created as `--target` when the set has none; a pair holding a value is skipped), `:spec-derive-fields` (one document's derived places, as review marks or plain with `--unmarked`) and `:spec-rename-id` (an id renamed in every document; refused when `--to` exists, and refused `shared` when the id is in a section the shared sections register declares shared — the partner compares by section id — unless `--shared-ok`, which also updates our register entry's `localSection` where it names the id and answers, under `plan` in `--json`, a candidate for the partner naming the old and new id; until the partner follows, `:spec-sync-check` reports `oneSided`). **In a release** (SOM §11.9.3 *Release change marks*): `--prm <file>` names the release document of the release the documents belong to; when it records the release `inWork` and its kind is not `initial` (and it has a change set), the writing commands — `:spec-backfill`, `:spec-prefill`, `:spec-derive-fields`, `:spec-rename-id` and `:spec-import-answers` — write every change as a release change mark naming `--change-items` (`CHI-ITEM-<n>` or `<version>:CHI-ITEM-<n>`, comma-separated; required then, refused `noActiveChangeItems` without), and the sections they change accumulate the items in their heading change ids (`changes`); a set's release change marks do not refuse `:spec-backfill`. A released or withdrawn release refuses every write (`releasedFolder`) unless `--allow-released`; an initial release, a planned one and one without a change set write plain, as without `--prm`. A refusal prints `{"refused": {code, path, field, message}}` with `--json` and exits `2`. See [doc/process_checks.md](doc/process_checks.md) § Writing in a release. **A write never shows an intermediate state:** the new document is staged first — its YAML through a temporary file and a rename, its rendition rendered beside it — beside the document (removed once written; no step folder gets a copy) or, with `--stage-folder`, in that folder, where the copy is kept with its rendition relinked to the documents of record — and only then copied over the document of record and its rendition (`<stem>.tomspecs.md`). **A write changes only the places it derives or carries:** the new YAML keeps the file's own text everywhere else — its key order, scalar styles (`ref: X` stays a flow scalar), comments, empty list headers and model-version stamp — and is checked to decode to the same document as the fresh encoding, which is written instead when it does not (`lib/src/yaml_layout_merge.dart`, the twin of the VS Code extension's `yamlLayoutMerge.ts`). A document assembled from fragments, or read from Markdown, is not written. `--json` prints the operation result's `toJson()` — each finding with its `message`, the sentence an agent acts on — and a refusal as `{"refused": …}`. Exits `0` clean or nothing to write, `1` with findings (or findings left for the agent), `2` on bad usage or a refused set. |
| `:spec-prm-migrate` | The release fields of the Blueprint moved into a release document (`tom_specs_model_rules.md` §2.7): `--blueprint <file> [--detail <file>…] --prm <file>`, every document a `*.tomspecs.yaml`. The deprecated fields of the Blueprint and of each detail document (the Delivery Roadmap) go into the `PRM`, which is created with its release part when missing: the stage overview's baseline into a revision entry and the release's planned start, planned release and next review, each feature's delivery status into the delivery record's `featureStatus`; a feature's change history is cleared and listed. Every non-empty stage `featureScope` and every free-text dependency stays and is listed for a person (`SCOPE`, `DEPENDS`), as are the release part's required fields still empty (`RELEASE`). A value the `PRM` holds differently is a `CONFLICT`: both keep their value. The `PRM` is written first, then the documents the values left, each staged like the other document-set writers (`--stage-folder`) with its rendition; a second run changes nothing. `--expected-revision` is the Blueprint's revision as last read (sha256 of its bytes, hex); a Blueprint that moved since is refused (`revisionConflict`) and nothing is written. `--dry-run` reports and writes nothing; `--json` prints the report (`moved`, `dropped`, `conflicts`, `featureScopes`, `freeTextDependencies`, `releaseFieldsEmpty`, `written`). See [doc/process_checks.md](doc/process_checks.md), *Moving the release fields into the PRM*. Exits `0` done, `1` with conflicts, `2` on bad usage or a refusal. |
| `:spec-status` | Write the specification status matrix of a spec root, `<spec-root>/quality/status.md` (`--output` elsewhere): per phase, every document's place in the document quality sequence of `tom_specs_project_flow.md` PF-ITR-DSQ — **draft** (decodes, DocSpecs schema clean), **review** (no open question, comment, mark or open conflict, and a step folder of its phase went through it: one holding its `revision.md`, or in the older layout a copy of the document — its last review round), **verification** (instance tier clean, and the document-set validation names it in no finding), **acceptance** (the latest report of its phase gate, G2 or G3.1, passed after the document's last commit) — with its counts, its last review round and the gate report, and per phase the documents accepted and the latest report of each gate. Nothing is stored: every state is derived each run from the documents (`documents/`, or the older phase folders), the step folders and `quality/evidence/gates/*.gate.yaml`. `--summary` prints only the one line per phase a commit message can carry, writing nothing; `--dry-run` prints the matrix. Exit `0`, `2` on bad usage |
| `:spec-release-create` | A release folder created from its base release's folder (`tom_specs_release_cycles.md` §RCY-FLD-CRE): `--to <folder> --version <version> --kind <kind> [--from <folder>]`, every path an argument. The base's `documents/` are read (every `*.tomspecs.yaml`; the files of one root are fragments, written back to the same files), stripped of every heading change id and written with the current model's stamp, each rendition regenerated; the base's `checks/` and `sync/`, the other files of `documents/`, the test mapping `quality/tests_map.yaml` and the back-link index `impact/backlinks.json` are copied as they are; step folders are left to the process. A major release and the initial development get an empty idea folder `ideas/` (its `README.md`); the base's `ideas/` is never copied. A new release document `<product>.prm.tomspecs.yaml` (with its rendition) gets its release part — product (`--product`, default the base's), version, kind, line (`--line`, default `<major>.x`), status `planned`, base (the base's version) — an empty change set, and the open state of the base: its providers, its dependency changes not completed nor cancelled and its synchronization points not yet reached (`open`, `differences`), copied with their ids, and its first revision entry (`RVENT-REVS-1`: the version, `--date` default today, `--author` default `tomspecs :spec-release-create`, a summary). The initial development (`--kind initial`, no `--from`) gets an empty `documents/`. Refused (exit 2, `{"refused": …}` with `--json`, nothing written): an existing `--to` (`targetExists`), a base that is not released (`baseNotReleased`; a withdrawn release is never a base), a version that is not semantic (`versionInvalid`), not above the base's (`versionNotAbove`) or whose step does not fit the kind (`versionBump`: a major raises the major, a minor the minor, a patch and an emergency the patch), `--kind initial` with `--from` (`initialWithBase`) or another kind without it (`baseMissing`), a base document of a newer model (`notEditable`); with `--releases <dir>` (the folders of the product's releases), a version already used (`versionUsed`) and a second release that is not an emergency in work on the line (`lineInWork`). The folder is staged complete (`--stage-folder`, else a scratch folder beside `--to` that is removed) and renamed into place; the base folder is never written. `--dry-run` reports and writes nothing; `--json` prints the result (`release`, `stripped`, `carried`, `left`, `written`, `copied`). See [doc/release_tools.md](doc/release_tools.md). Exits `0` created, `2` on bad usage or a refusal. |
| `:spec-round-end` | The end of a review round of a release in work (`tom_specs_release_cycles.md` §RCY-MRK-RND): `--release <folder> --from-commit <commit> --out <step folder>`. The release folder's `documents/` are read as they are now and as they were at `--from-commit` (`git ls-tree` and `git show`, never a checkout; fragments assembled), compared value by value (content values, form fields, headlines, `codeSpec`, `units`, list items by section id, embedded values by item key) and written into the round change report `<out>/<round>.change-report.md` (`round-<n>` from `--round`, default the step folder's name; DocSpecs `change-report/1.0` with its embedded YAML section, both schemas bundled; the format is `tom_specs_model/doc/tom_specs_change_report.md`): the release, the round, the step (`--step`), the start and end (`HEAD`) commits, each changed section as it stood and stands with all its markers, and every change as data with its change items. A change made without a mark is listed as unattributed (`UNMARKED`); the round goes on. The dependency update's planning writes (a dependency change entry changed only in `spec.generated`, `spec.state`, `spec.plannedAvailability`, `spec.providerRelease` or `spec.providerReleaseStatus`) are never unattributed: they are listed in the report's section `PLANNING` and data `planningWrites`, and such a report declares `change-report/1.2` (its data JSON Schema `change-report/1.1`). Then every release change mark is removed (its change kept; review marks and heading change ids stay) and the documents and their renditions are written back, staged (`--stage-folder`) and refused when a document moved since read (`--expected-revision <file>=<revision>`, repeatable). `--prm` names the release document (default the folder's one `*.prm.tomspecs.yaml`); `--report-only` removes no mark; `--dry-run` writes nothing; `--json` prints the result. The initial development writes its round reports too, attributing no change (`tom_specs_release_cycles.md` §RCY-MRK-BND). Refused (exit 2, `{"refused": …}` with `--json`, nothing written): a release not in work (`notInWork`), a report of the round in `--out` already (`reportExists`), a missing commit or folder at the commit (`commitMissing`, `pathMissing`), a document that moved (`revisionConflict`). See [doc/release_tools.md](doc/release_tools.md). Exits `0` done, `2` on bad usage or a refusal. |
| `:spec-section-history` | One section's history through a release (`tom_specs_release_cycles.md` §RCY-MRK-RND): `--release <folder> --section <path> --out <file>`. Reads the release's round change reports (every `*.change-report.md` below `--release` of `kind: round`, or `--reports <file>`, repeatable), each checked against `change-report/1.0`, ordered by their end commits (`git merge-base --is-ancestor`, ties by path). The section is a document path; with `--release` its section-id chain is read from the release's `documents/` as they are now, so a moved section is followed, and renames recorded in the reports too; `--document` keeps one document's sections. It writes one Markdown document: a header (the release, the section's path and chain, the reports read, the newest end commit), the section as it stood at the release's base with every change of the release marked (each mark naming the change items of the round marks it overlaps), the take-ins' conflict blocks and a removal, then each round's section as its report holds it with its change items, commits and changes, the unattributed flagged. `--if-stale` writes only when `--out` is missing or older than the newest report (else `fresh`); a section no report holds answers `noHistory` and writes nothing; `--json` prints the result. Refused (exit 2): a report that does not read (`reportInvalid`), a given report of another kind (`notRound`), reports of two releases (`mixedReleases`). See [doc/release_tools.md](doc/release_tools.md#a-sections-history). Exits `0` written, fresh or no history, `2` on bad usage or a refusal. |
| `:spec-diff` | The semantic diff of two specification versions (RC-T1): `(--from <file\|folder> \| --from-ref <ref>:<path> \| --from-empty) (--to <file\|folder> \| --to-ref <ref>:<path>)`. A side is document files (`*.tomspecs.yaml` or SOM-rendered `*.tomspecs.md`) or a folder (its `*.tomspecs.yaml`; fragments of one root assembled), a git version (`git ls-tree` and `git show`, never a checkout; the path relative to `--repo <dir>`, default the current directory; a ref not available is refused naming it), or nothing (`--from-empty`). Both sides are read with the installed model (older stamps read; newer refused). Per document path every change is `added`, `removed`, `moved` (list items matched by section id, also into another list by a stored id; moved and changed is both) or `changed` (old and new value, the word diff of a changed text), form fields by name, embedded values by entry (`#<key><pointer>`), with the section's heading change ids beside it. `--marks accept` (default) / `reject` / `keep` reads inline marks first; `--path` keeps a subtree. `--json` prints `{from, to, documents, counts}`, `--out <file.md>` writes a Markdown report, otherwise a summary. See [doc/release_tools.md](doc/release_tools.md#the-semantic-diff). Exits `0` equal, `1` different, `2` on bad usage or a refusal. |
| `:spec-impact-set` | The impact set of a release's change set (RC-T4): `--walk <file>` (the impact walk's `--json` output over the release's documents) `--verdicts <file>` (the change analyst's `impact/verdicts.yaml`: verdicts `affected`, `needed`, `unaffected` per subtree, a deeper path overriding, for the change items named) `--documents <folder>` (the release's `documents/`, which the walk must be of) `--out <file>`. Writes the set as YAML: per change item and in total the sections **written** (`affected`) and **relied on** (`needed`), each row with its change items (`unaffected` rows left out), the CodeSpecs areas and IR documents they route to (the walk's routing, and `--extracts <folder>` where the release has reached Phase 4), the tests mapped to them (`--tests-map <file>`) and the code citing them (`--backlinks <file>`, `:codespecs-validate --backlinks`); an input not given is noted and its part left empty. A section without a verdict (`missingVerdict`), a verdict on a path the walk does not hold (`unknownPath`), an invalid verdict, an unknown change item or a duplicate is a finding: nothing is written, exit `1`. `--prm <file>` sets the release document's impact set reference to the file (a plain write, no change mark); `--evaluation <file.md>` writes the generated part of `impact/evaluation.md` (the verdicts, per change item, the size measure), keeping the rest of the file; `--dry-run`, `--stage-folder`, `--json`. See [doc/release_tools.md](doc/release_tools.md#the-impact-set). Exits `0` written, `1` findings, `2` on bad usage or a refusal. |
| `:spec-release-report` | The change report of a release (BP-9, `tom_specs_release_cycles.md` §RCY-MRK-REP): `--release <folder> (--base <folder> \| --from-empty) --out <folder>`. Part one, the specification: the release's round reports (every `*.change-report.md` below `--release` of `kind: round`, none below `--out`; or `--reports <file>`, repeatable), ordered by their end commits as `:spec-section-history` orders them and copied as `<out>/rounds/<nn>_<round>.change-report.md`; the base-to-release report `<out>/base-to-release.change-report.md` (`change-report/1.0`, `kind: base-to-release`) from the base's `documents/` to the release's, each changed section as it stood and stands with its heading change ids; and the completeness check — every change from the base covered by a change of a round report of the same document, path and field, else `escapedChange` (listed in the index and `--json`, exit `1`, the report still written). An initial development (`--from-empty`) compares against nothing and is not checked. Part two, `<out>/generated-artefacts.md`, from `--base-ref <ref>` (the base release's tag; required for part two unless `--from-empty`, which compares from git's empty tree) to `--release-ref` (default `HEAD`): the release's CodeSpecs extracts (`--extracts <folder>`) against the same folder at the base ref, area by area and entry by entry, and the `git diff` of `--ir <folder>`, `--code <folder>` and `--tests <folder>` (repeatable), a summary per folder and one fenced diff per file with its size, cut after `--max-diff-lines` (default 400) with a note naming the full `git diff`; a part not given is listed as not given. The index `<out>/index.md` (`change-report/1.1`, `Kind: release`): the release, its base, the files in order, the completeness result and part two's coverage. `--prm <file>` sets the release document's delivery record (`changeReport`) to the index, a plain write. The folder is staged complete (`--stage-folder`, else beside `--out`, removed) and moved into place; an existing non-empty `--out` is refused unless `--overwrite` (`outNotEmpty`); a base whose release document is not released is refused (`baseNotReleased`). `--dry-run` writes nothing; `--json` prints the result. See [doc/release_tools.md](doc/release_tools.md#the-change-report-of-a-release). A rendition in the base's or the release's `documents/` without its YAML of record is named as not covered (`notCovered`: the index's summary, `--json`, stdout). Exits `0` written, `1` with escaped changes or a document not covered, `2` on bad usage or a refusal. |
| `:spec-change-set` | The change set of a release written (`tom_specs_release_cycles.md` §RCY-MOD): the `PRM` half of a change item, which the extension's planning tool keeps level with the todo half (`change_item` on the todo, never written here). `--prm <file>` and either `--ops <file>` — a YAML or JSON list applied in order, all or nothing — or one shorthand: `add` (`--add <quest>/<id> --category <A–F> --title <t>`, `--source`, `--link <section id>` repeatable, `--status proposed\|taken`) writes a new item `CHI-ITEM-<n>` after the highest id, its links sorted into features (`FPE-`), requirements (`FRE-`, `TERQ-`, `SECRQ-`, `ORRQ-`) and stages (`STAGE-`); `--take` sets a proposed item taken; `--remove` deletes a proposed or taken item (its id may be given again); `--drop … --reason` and `--move … --to <version> --reason` set an item from `specified` on dropped or moved with its reason and keep it. Each operation is refused with a code, and nothing is written when one is: `releaseClosed`, `initialDevelopment`, `kindRefusesCategory`, `featureBlocked` (a C item on a feature an unavailable dependency change needs; with `--blueprint`, else `featureCheck: notRun`), `todoInSet`, `wrongStatus`, `unknownItem`, `unknownLink`, `invalidOp`. Every A item of a patch is flagged `fixSized` and every item of an emergency `urgent` for the planning review. The write is staged (`--stage-folder`, kept; else beside the document, removed) and refused when the document moved since `--expected-revision`; it writes no change marks. `--dry-run` writes nothing; `--json` answers every operation with its item, status, flags or refusal, and the old and new revision. See [doc/release_tools.md](doc/release_tools.md#the-change-set). Exits `0` applied, `1` an operation refused, `2` on bad usage or a refusal. |
| `:spec-merge` | The three-way merge of two versions of a specification against their common base (`tom_specs_release_cycles.md` §RCY-PAR-TAK, a take-in): `--base <set> --ours <set> --theirs <set>`. A set is `*.tomspecs.yaml` files or a folder (repeatable; files of one root are fragments, assembled first), or a git version `--<side>-ref <ref>:<path>` read through `git ls-tree` and `git show`, never a checkout (the path relative to `--repo <dir>`, default the current directory) (a missing ref is refused naming it). Renditions are never read or merged as text. Per document and per section, not as one text: list items matched by section id — added on one side taken, removed on one side and unchanged on the other removed, moved (within a list, or to another parent keeping their id) applied; values merged — a paragraph, a form field by name, a typed value, a headline, embedded values as data by item key, heading change ids as sets, marks taken as written. What both sides changed differently stays as the base has it, followed by an `X-<n>` conflict block (`Conflicting changes`, `Value changed`, `Item removed`, `Item moved`, `Headline changed`), decided with `tomAi_specDecideConflicts` and applied as a review round's are. The result is written over `--ours` (fragments back to their files, the stamp kept, the renditions of the changed documents regenerated) through the staged write (`--stage-folder`), refused when a document moved since `--expected-revision <file>=<rev>`; or into `--out <folder>`. `--path` takes their changes at or below a document path only. `--report <file.md>` and `--json` list per document the merged values, the conflicts with base, ours and theirs, and the items added, removed and moved; `--dry-run` writes nothing. See [doc/release_tools.md](doc/release_tools.md#the-three-way-merge). Exits `0` clean, `1` with conflicts, `2` on bad usage or a refusal. |
| `:spec-take-in` | A take-in (`tom_specs_release_cycles.md` §RCY-PAR-TAK): `--release <folder> --from <folder> --base <folder>` — the release in work, another line's released release, their common base, each a release folder (its `*.prm.tomspecs.yaml` and `documents/`; fragments assembled). The documents are merged three-way as `:spec-merge` merges them, compared with the release's own change marks accepted and keeping them; every change taken in is written as release change marks naming the qualified items of its section's heading change ids in the released folder (`{#1.4.1:CHI-ITEM-2}`; an item it took in from a third release keeps its own qualifier), and those items join the section's heading change ids. A value both changed differently keeps the release's, beside an `X-<n>` block. The `PRM`'s `takenIn` gets `{version, date}` (`--date`, default today); the document-set checks run over the merged set; the taken-in paths are set against `--impact <impact_set.yaml>` (sections written or relied on, with their root) — without it the report says so. `--report <file.md>` writes the overlap report, `--json` answers the merge, the marks, the conflicts, the checks and the overlap. Refused, nothing written: `noBase`, `pastPhase3` (`--phase` above 3: replay with `:spec-replay`), `notReleased`, `wrongDirection` (results flow forward only), `baseMismatch` (the base in both base chains, walked through `--releases <dir>`), `prmInvalid`, `revisionConflict`; a version taken in already answers nothing new (exit `0`). The write is the staged write over the changed documents (back to their fragments) and the `PRM`, renditions regenerated. See [doc/release_tools.md](doc/release_tools.md#the-take-in). Exits `0` taken in clean or nothing new, `1` with conflicts, `2` on bad usage or a refusal. |
| `:spec-replay` | A replay (`tom_specs_release_cycles.md` §RCY-PAR-REP): `--items <folder> --onto <folder> --to <folder> --version <version>` — another line's released release set up as a new patch release on a released release, once the release that receives it is past Phase 3. The new folder is created from `--onto` as `:spec-release-create` creates one (kind `patch`, base the version of `--onto`, its line unless `--line`; `--releases <dir>` refuses a version used already); its change set holds one item per item of `--items` it did not drop or move, or per `--select` item (`CHI-ITEM-<n>`, repeatable or comma-separated), with title, category and links copied, `replaces: <items version>:CHI-ITEM-<n>`, status `proposed` and no todo; its `replays` gets the version of `--items`. `--owe --release <folder in work> --items <folder>` records instead that the release in work owes that replay: an entry of its `owedReplays` (`--date`, default today; a version owed already answers `alreadyOwed`), settled once a release document of the product names the version in its `replays`; nothing is written into a released folder. Refused, nothing written: `notReleased`, `productMismatch`, `alreadyTakenIn`, `wrongDirection`, `unknownItem`, `nothingToReplay`, `kindRefusesCategory` (a replayed item a patch does not take, named), `notInWork` (`--owe`), `prmInvalid`, `targetExists` and the release folder's refusals. The writes are staged (`--stage-folder`); `--dry-run` writes nothing, `--json` answers the result. See [doc/release_tools.md](doc/release_tools.md#the-replay). Exits `0` set up, recorded or owed already, `2` on bad usage or a refusal. |
| `:spec-sync-check` | The cross-product check over shared sections (`tom_specs_release_cycles.md` §RCY-SYN-CHK, `tom_specs_model_rules.md` §9.7.1): `--release <folder>` (or `--files <file>…`, our document set; `--product` names it when no release document does), `--partner <folder>` (the partner's release folder), `--partner-product <id>` (default the partner's release document's), `--agreed <folder>` (the agreed versions, `<section id>.agreed.tomspecs.yaml`; default none, so the copies are compared directly), `--point <id>` (only the sections of one synchronization point). Each shared section our register declares with the partner is paired with the partner's declaration (the paths crossed — a path may name a list item by position or by section id — one provider and one consumer) and gets one verdict: `equal` (under `subset`: our copy contained in the partner's), `changedHere`, `changedThere`, `conflict` (without an agreed version: the copies differ), `oneSided` (declared on one side only, not paired, or a path holding nothing; the partner's unpaired entries are listed too), `notComparable` (a place one model version has only; never a difference) or `partnerUnavailable` (the partner folder absent or unreadable), with the differences (place, old, new) and the heading change ids of both copies. Values are compared by stored section id, derived places left out, texts as the release has them. It only reads, except what it is told to write: `--result <file>` (the result with its time, JSON), `--out <file.md>` (a report for a person), `--plan-out <file>` (the candidates the differences file: for `changedHere` one in the partner's candidates group, for `changedThere` one in ours, for `conflict` one in each naming the other's change — each `{quest, product, kind: candidate, category: aRequest, title, body: the interface extract, spec: tomspecs:<product>#<section>, section, source, otherChange}`; `--filed <file>` lists entries filed already, reported under `alreadyFiled` and not repeated; `--quest`, `--partner-quest` name the quests). See [doc/process_checks.md](doc/process_checks.md#shared-sections-between-products). Exits `0` every section `equal` or `notComparable`, `1` differences, `2` on bad usage or a refusal. |
| `:spec-sync-agree` | The agreed-version writer (`tom_specs_release_cycles.md` §RCY-SYN-AGR, §RCY-SYN-PTS): `--release <folder> --partner <folder> --point <id>`. When every shared section of the point is `equal` (or `notComparable`), it writes each agreed version to `<release>/sync/<partner>/<section id>.agreed.tomspecs.yaml` — an extract (`application/vnd.tom.tomspecs.fragment+yaml`, SOM §12.9): its `fragment:` header (source file, section path, model stamp, the commit read with `git rev-parse`, the referenced entries) and the section with the entries it references, one level — sets the point `agreed` with `--date` (default today) in the `PRM`, and the register entries' `agreedVersion` to our release's version (the extract's path follows from it). With `--decision <file>` (YAML: `sections: {<id>: ours \| theirs \| {merged: <extract file>}}`, `by:`, `note:`) the sections that differ get the chosen text as their agreed version, the point is `decided` with the decision written, and `aim` in the result lists, for both products, the version each must now aim at (`mustChange` for the side whose copy differs from it). Refused, nothing written: `differences` (a section differs and no decision settles it), `notAgreeable` (a section `oneSided` or not ours), `partnerUnavailable`, `released` (unless `--force-released`), `unknownPoint`, `noSections`, `decisionInvalid`, `revisionConflict` (`--expected-revision`, or the `PRM` moved while it ran). The `PRM` and the Blueprint are written through the staged write (`--stage-folder`); `--dry-run` writes nothing. Exits `0` written or a dry run, `2` on bad usage or a refusal. |
| `:spec-consolidate` | The consolidation of a major (`tom_specs_release_cycles.md` §RCY-PRM-DLV, §RCY-MAJ): what its released releases delivered, read from each release document's delivery record — the one place delivery is recorded. `--releases <folder>…` (release folders: a `*.prm.tomspecs.yaml` and `documents/` with the release's Blueprint copy), or `--tag <tag>:<folder>…` (a folder read at a git tag with `git show`, never a checkout; the folder relative to `--repo <dir>`, default the current directory's repository; a missing ref is refused `refMissing`, naming it). `--major <n>` refuses a folder of another major (`otherMajor`); folders of several products are refused (`productMismatch`). It answers per feature, requirement and stage the release that delivered it first and every one that did (a feature by a delivered change item linking it or its delivery status `Delivered`, unless switched off there; a stage by `stagesDelivered`); per change item its release, status, the releases and lines (`<major>.<minor>`) it was delivered on (a replay adds its own; a taken-in item, `1.4.1:CHI-ITEM-2`, counts once at its original release); what was planned and not delivered (items `taken` or later not recorded delivered, features switched off and delivered by none, stages planned and delivered by none); the dependency changes open in the newest released `PRM`; and the findings `deliveredWithoutRelease`, `deliveredTwice` (one feature or item delivered by two releases of one line, a replay excepted), `notReleased` (its content left out) and `baseMissing`. `--out <file.md>` writes the report (DocSpecs `consolidation/1.0`: summary, delivered, not delivered, findings, and the embedded YAML section `RESULT` holding the result) and the result beside it as `<file>.yaml` (a `.md` extension replaced); `--json` prints it. It only reads; the release folders' layout is the caller's. See [doc/process_checks.md](doc/process_checks.md#consolidating-a-major). Exits `0` without findings, `1` with findings, `2` on bad usage or a refusal. |
| `:spec-dep-check` | The dependency double check (`tom_specs_release_cycles.md`, the dependency changes): `--prm <file> --quests-root <dir>` (the release document and `_ai/quests`), with `--blueprint`, `--integration` (the `IIS`), `--prm-set <file>…` (the product's other open `PRM`s), `--since <commit>` and `--gate <id>`. Read-only: every dependency change of the `PRM` and every change item against the todo files, read with `tom_todo_model` (pointers resolved, archived and deleted siblings read). Exits `0` clean, `1` with findings, `2` on a usage error; `--json` answers `{outcome, findings}`. The codes: [`doc/process_checks.md`, Checking dependencies against the todos](doc/process_checks.md#checking-dependencies-against-the-todos). |
| `:spec-dep-update` | The dependency update (`tom_specs_release_cycles.md` §RCY-DEP-UPD): `--prm <file> --quests-root <dir> --owner-quest <quest>` with `--plan-out <file>` or `--applied <file>`. It plans what is to be filed per provider kind (a candidate with its reference in the provider's candidates group; a group of change todos with its reference for the partner's quest master; a fork's change, pull-request and re-check todos; a negotiation todo; a watch todo and an optional request), every todo in the owner's quest with `source: tomspecs:<prm>#DEP-<n>`, the tracking flow and `on_event`, its body the interface extract of `--integration`; back-syncs the filed todos (status, flow status, `due`, a candidate's provider release and its status from the provider's `PRM`, `--provider-prm` or `<root>/<specRoot>/releases/<version>/`); runs the double check; writes the entries' planning state (`spec.generated`, `spec.state`, `spec.plannedAvailability`, `spec.providerRelease`, `spec.providerReleaseStatus`) through the staged write, without change marks; derives the takeable features and ready stages; and proposes, never applies, a changed interface, a negotiation's outcome, a refreshed body, an added member and a deleted todo. The plan is JSON `dependency-update-plan/1.0` (`create`, `update`, `place`, `proposals`, `messages`, `derived`, `prmWrites`, `check`), checked against `schemas/dependency-update-plan/1.0/dependency-update-plan.schema.json`, which `tomspecs` bundles; `--applied` reads the extension's record of what it created (`$defs/applied`) into `spec.generated` and runs again. Refused, nothing written: `embeddedParse`, `embeddedSchema`, `revisionConflict`, `appliedInvalid`. Exits `0` clean, `1` with findings, `2` on bad usage or a refusal. See [`doc/release_tools.md`, The dependency update](doc/release_tools.md#the-dependency-update). |
| `:spec-candidates-sync` | The specification's open scope in the candidates group (`tom_specs_release_cycles.md` §RCY-CAN-PRO): `--blueprint <file> --quests-root <dir> --quest <quest> --product <product>` with `--prm <file>…` (the product's released release documents). It plans what keeps the product's candidates group level with the Blueprint: a candidate (category C, the candidate process at `accepted`, `source: tomspecs:<blueprint>#<feature id>`) per deferred feature and per feature of the stage plan no released `PRM` delivered, in one group per stage and one for the deferred features; a changed feature's title and description carried over, a moved feature moved to its stage's group, a removed or delivered feature's candidate cancelled with a note; `blocked_by` from the open generated todos of the feature's dependency changes. A candidate with a `change_item` (or in a group with one) is left alone. The plan is JSON `candidates-sync-plan/1.0` (`ensureGroups`, `create`, `update`, `move`, `cancel`, `findings`), checked against the bundled `schemas/candidates-sync-plan/1.0/candidates-sync-plan.schema.json`; the extension applies it (`tomAi_syncSpecTodos`), the command writes nothing but `--plan-out`. Exits `0` without findings, `1` with findings, `2` on bad usage or a refusal (`notBlueprint`, `prmInvalid`, `planInvalid`). See [`doc/release_tools.md`, The candidates sync](doc/release_tools.md#the-candidates-sync). |
| `:spec-derivation-check` | The derivation check (`tom_specs_project_flow.md` Phase 5.1, gate G5.1, every release's Phase 5, S2 and gate GS, an emergency's E3): `--release <folder>` (its `documents/` and `PRM`) or `--files <file>…`, and `--backlinks <file>` (the index `:codespecs-validate --backlinks` writes: a test is mapped to a criterion or example by its `@DocSpec` tokens; `--tests-map` adds the Phase 5 test map). The criteria and examples are the examples-and-criteria facet (`FACRIT`, `FAEXM`) and the places that count as it (acceptance criteria `ACE`, requirement test cases `RQTSC`, rule examples `RULEXM`, interface test scenarios `INTESC`); one with an `origin` is a **clarification**. Findings: `criterionWithoutTest`, `testWithoutSection` (a test of the test mapping with no section), `mappedIdMissing` (a back-link naming an item id no document holds), `clarificationWithoutRegressionTest` (a category F item of the `PRM` whose clarifications — origin `<version>:<item>`, or the ids its defect detail lists — have no mapped test), `itemKindWithoutFacet` (a test derived from an item of a list whose kind carries no criterion place). It reports each F4 item (root cause `f4TestTypeMissing`) with the places of its escape note covered by a change item and not, so the gate can offer its answers; it decides nothing. `--out <file.md>` a report, `--result <file>` the JSON. Exits `0` clean, `1` findings, `2` on bad usage or a refusal. |
| `:spec-red-green` | The red-green run of a defect item (`tom_specs_release_cycles.md` §RCY-DEF-RED): `--release <folder> --item CHI-ITEM-<n> --repo <dir> --base-ref <tag>` runs the item's regression tests (`--tests <id>…`, else its defect detail's `regressionTests`, else the tests `--backlinks` / `--tests-map` map to its clarifications — a back-link's test is its file) on the base and on the release, `--repeat` times each (default 3). The base is a `git worktree` added beside the clone (`--worktrees`, default the folder holding the clone) and removed afterwards; the release is the clone at `--release-ref` (default `HEAD`; another ref is a worktree too); the clone's own working tree is never checked out to another ref. The tests run in `--package` (default the root) with testkit (`testkit :test --no-update --test-args="{tests}"`) or `--runner command --test-command '<cmd with {tests} and {dir}>'`. Verdicts: `red-green` (fails on the base, passes on the release; exit `0`), `notReproduced` (the base passes: root cause F2 on the clarification), `redByCompileFailure` (the test does not compile on the base, the error in the test itself: `needsReviewerConfirmation`), `stillRed` (fails on the release), `unstable` (results differ between runs, or the base does not compile outside its tests: no evidence); every other verdict exits `1`. The evidence (per side the ref, commit, date, command and each run's result) is written to `<release>/evidence/<item>/red_green.yaml` with a Markdown rendering, and — unless unstable — the item's defect detail in the `PRM` names it (its `evidence` entries for that record replaced; refused when the `PRM` moved since read, `--expected-revision`). An emergency names its tests with `--tests` before the clarification exists. `--dry-run` shows the commands. Exits `2` on bad usage or a refusal. |
| `:spec-suite-check` | The suite check of a later release's regression run (R1, gate GR): `--release <folder>` or `--files`, `--backlinks <file>` and `--suite <testkit baseline>…` (a `baseline_*.csv`, a `dart test --reporter json` run, or a project folder: its newest `testlog/baseline_*.csv`, else `doc/`); an empty back-link index (an empty file or `{}`) is no index. Every test mapped to a clarification is still in the suite (found by its name, a back-link by its declaration name, against the baseline's id, description, groups and description, or `<ID>: <description>` — testkit moves a leading id into its `ID` column —; in a JSON run against its full name or its name below its group) and passed in its latest run. Findings: `clarificationTestMissing` (a mapped test not in the suite, or a test mapped to a clarification that is gone without a change item saying so), `clarificationWithoutTest`, `clarificationTestFailing` (failed or did not run). A clarification a change item of the release removed takes its tests with it when the item's defect detail lists its id. Also the F4 report. `--result <file>` the JSON. Exits `0` clean, `1` findings, `2` on bad usage or a refusal. |
| `:spec-regression` | The regression of R1 and gates GS, GE and GR: `--run <suite>…` (testkit baselines, `dart test --reporter json` runs or project folders) against `--baseline <frozen baseline>` (the base release's folder, its `quality/baseline/`; left out for an initial development, when every test must pass). A regression is a test that passed in the baseline and fails, did not run or is gone; planned inversions (`quality/inverted.yaml` of `--release`, or `--inverted`), tests marked expected to fail, new, fixed and still-failing tests are categories of their own. Findings: `regression`, `inversionMissing`, `inversionFailing`, `inversionWithoutChangeItem`, `expectedToFailPasses`, `expectedToFailLeft` (with `--final`), `newTestFailing`. `--freeze <release folder>` writes the run as the release's frozen baseline into `quality/baseline/` when there is no finding. Exits `0` clean, `1` findings, `2` on bad usage. |
| `:spec-root-migrate` | The move of a spec root in today's layout (`documents/`, the phase folders with their step folders, `gates/`, `quality/`, `checks/`, `README.md`) into the release layout, once (`tom_specs_tooling.md` §4.5): `--spec-root <folder> --version <version> --product <id>` moves `documents/`, every phase folder, `gates/`, `quality/` and `checks/` with `git mv` into `releases/<version>/` (history follows; `checks/` moves with the documents: a release folder holds its own copy of the product's check data); the release folder gets an empty `ideas/` for the specification's idea documents, moved there by hand once; `README.md` stays and gets a layout table naming `releases/` and the idea folder between the markers `<!-- spec-root-migrate:layout -->` and `<!-- /spec-root-migrate:layout -->`. It writes the release document `releases/<version>/<product>.prm.tomspecs.yaml` with its rendition: kind and path `initial`, status `inWork`, no base, no change set, the providers of `--providers` (a YAML list of `{id, name, kind, quest, repository, specRoot}`; an id becomes `PRV-PROV-<ID>`), and the values the Blueprint still fills in the fields moved into the release document (the moved Blueprint itself is not changed: `:spec-prm-migrate` clears them in a change of its own). It rewrites the references to every moved path in the spec root's own files that stay and in every file under each `--refs` folder: Markdown links (`%20` and a trailing `/` kept) and plain mentions `<…/><spec root's name>/<moved folder>` (whole path segments; a relative one resolved, another a suffix of the spec root's path); `revision.md` files are left alone, and so are the files git ignores (in a repository it reads only what `git ls-files --cached --others --exclude-standard` lists, a nested repository by its own listing; a folder in no repository is read whole). Before and after it runs `:spec-validate` on every document and `:spec-sync-report` over `documents/`; after, it checks that `git diff --cached -M100%` shows every moved file as a pure rename with its blob unchanged and no unstaged change, that the findings are the same (paths normalised), and that no reference to an old path is left. It lists the links of moved Markdown files that leave the moved folders (`outwardLinks`); they no longer resolve after the move, so once the checks pass a second step writes them relative to the moved file, to the same target (`relinked`). The first step is staged and the second left in the working tree, to be committed in that order; `--commit` makes the two commits itself (`commits`), by path in each repository: the first holds the moves as pure renames, the release document and the rewritten references, the second the relinked files. A failed after-check writes no second step and commits nothing. Refused (exit `2`): no `documents/`, `releases/` there already, a version other than `<major>.0.0`, a spec root in no git repository or a repository whose working tree is not clean. A failed after-check exits `1` with the moves staged. `--dry-run` runs the before-checks and lists everything, moving and committing nothing; `--json` lists the moves, the files, the number of documents (`documentCount`), the rewritten references per file, the release document, the outward links and their relinked targets, the commits, the findings before and after, and the failures. `--progress` writes one line per step to stderr while it runs, `PROGRESS {"stage", "done", "total", "message"}`, through the stages `before`, `prm`, `references`, `move`, `write`, `after`, `check`, `commit`, `relink` and `done` (a long loop every hundredth step and its last); the Tom AI extension shows them in its progress notification. |
| `:spec-merge-driver` | The git merge driver of `*.tomspecs.yaml` (`tom_specs_tooling.md` §4.4): `tomspecs :spec-merge-driver <base> <ours> <theirs> <path>`, the files git passes (`%O %A %B %P`), merges the three versions with the three-way merge of `:spec-merge` (by section and list-item id, form field and value, embedded YAML by key; each side read with its own model stamp, written with the newer) and writes the result into `<ours>`. Exit `0` clean; `1` when a value was changed differently on both sides — the value keeps its base and a conflict block `X-<n>` carries both, decided later as a review round's are. Change marks and their change-item tokens stay as each side wrote them; heading change ids are merged as sets. A side that does not parse (leftover conflict markers, no root, a stamp too new) is merged as text by `git merge-file`, markers and all, exit `1`, the reason on stderr. **Registration**, a manual step per clone: `--install --repo <dir>` adds `*.tomspecs.yaml merge=tomspecs` and `*.tomspecs.md merge=ours` to `.gitattributes` (commit it) and writes `merge.tomspecs.name`, `merge.tomspecs.driver = tomspecs :spec-merge-driver %O %A %B %P` and the `merge.ours` driver (`true`, unless one is set) into the local git config, idempotently; `--check --repo <dir>` reports what is missing (attributes, local config, `tomspecs` on `PATH`) and whether the hook is installed, exit `1` when something is; `--uninstall --repo <dir>` removes the local config and the hook. **Renditions are never merged** (`merge=ours`): `--install-hook --repo <dir>` writes the opt-in local `post-merge` hook that regenerates the renditions of the merged documents (a foreign hook is refused, never overwritten), and `--render-merged --repo <dir> [--from <rev>]` does the same by hand (default `ORIG_HEAD`..`HEAD`). Nothing is installed globally, nothing is scheduled. |
| `:spec-release-view` | A release's view: `--release <folder>` (its `PRM` and `documents/`) rendered for the MD Browser, filtered by the features (`FPE`) the release delivers — the features its change items link (an item `dropped` or `moved` delivers none), and for an initial development also those the stages its items name include (`includedFeatures`). Every item that belongs to features — an entry of the feature register, or an item naming one in `featureId` — is judged: `release` when one of its features is delivered, else `deferred` when all of them have the prioritization status `Deferred`, else `later`. `--later marked` (the default) keeps a later or deferred item with `(later)` or `(deferred)` after its headline; `--later omitted` leaves it out. `--path <doc path>` restricts the view to that subtree (a list path takes its items). The rendition is each document stripped of its review annotations and rendered, one after the other; `--out <file.md>` writes it, never over a document of record or its rendition (refused); without `--out` it is printed. `--json` prints the features, the deferred features and every item judged with its state. It only reads. See [doc/process_checks.md](doc/process_checks.md#release-views-notes-and-traces). Exits `0`, `2` on bad usage or a refusal. |
| `:spec-release-notes` | A release's notes (DocSpecs `release-notes/1.0`, validated before it is written): `--release <folder> --base <folder>`. The summary (product, version, kind, status, base); the change set with each item's title, category and status; what was delivered and what not, from the delivery record once the release is released; and the base-to-release diff summary — per document the changes counted as `:spec-diff` counts them (added, removed, moved, changed) and the sections changed. An initial development has no base: no `--base` (given, it is refused), and the notes list the change set only; any other release needs `--base`. `--out <file.md>` writes the notes, without it they are printed; `--json` prints them as data. It only reads. Exits `0`, `2` on bad usage or a refusal. |
| `:spec-trace` | The trace of a change item: `--release <folder> --item <id>` (`CHI-ITEM-<n>`, or a taken-in item's `<version>:CHI-ITEM-<n>`, traced alike) answers the sections whose heading change ids name it, each with the input of `:spec-section-history` (`history`: section and document); the CodeSpecs areas and IR documents they route to (the model's routing, `irspecs/<CE-CODE>_<canonical id>.ir.yaml`); the extract entries at or below them (`--extracts <dir>`); the code citing them (`--backlinks <file>`, the index `:codespecs-validate --backlinks` writes: a declaration whose tokens name a section id at or below a section, or an extract entry's); and the tests mapped to them (`--tests-map <file>`, the Phase 5 test map). `--section <path>` traces a section back to its items (the change ids of its heading and of the headings below it). The trace strip the RELEASE EXPLORER shows: `specified` (a section names it), `codeSpecs` (an extract entry), `test` (a mapped test), `implemented` (code cites it), `verified` (every mapped test passed in the release's last recorded run, `--evidence <dir>` with `*.testrun.yaml` / `.json` files — `date` and `results: [{test, result}]`, the newest counts —, or red-green evidence for a category F item: a `base` run failed and a `release` run passed); each `yes` or `no`, `notAvailable` when its input was not given (never guessed), and `notApplicable` by `--phase <n>` (before 4 `codeSpecs`, before 5 `test`, before 6 `implemented` and `verified`). `--out <file.md>` writes the trace as Markdown; `--json` prints it. It only reads. Exits `0`, `2` on bad usage or a refusal. |
| `:spec-major-baseline` | The history reset at a major (`tom_specs_release_cycles.md` §RCY-MAJ) and the clarification merge (`tom_specs_release_cycles.md` §RCY-DEF-MRG). `--release <folder> --previous <folder> --repo <dir>`: the new major's release folder (created from its base by `:spec-release-create`, which carried the open state over; its `PRM` of kind `major`, not released) and the previous major's last release (released, with its tag). Into the revision history (`RVENT`) of every document of the folder, the release document included, it writes the **baseline entry** `RVENT-REVS-BASELINE-<major>`: the new version, `--date` (default today), the author (`--author`, default the document's newest entry's), a summary naming the release the major starts from, its tag and the previous major's delivery record (`--consolidation <file>`, the report `:spec-consolidate` wrote; without it the previous `PRM`'s `DLR`), and the tag as its change. It **drops the previous major's revision entries**, each only after its revision (`changeId`, a commit) is confirmed reachable from the tag (`git merge-base --is-ancestor` in `--repo`); an entry that is not, or names no revision, refuses the whole write and is listed (`unreachableRevision`). It never writes change marks (the reset is not a change of the release); the header's derived values follow the new entry, and the renditions are regenerated. A document with the baseline entry of this major already is left as it is, so a second run writes nothing. Refused: a released `--release` (`releaseReleased`), one not of kind `major` (`notMajor`), a `--previous` not released (`previousNotReleased`) or without a tag (`previousNoTag`), a tag git does not hold (`tagMissing`), a document moved since read (`revisionConflict`, `--expected-revision <file>=<rev>`). The write is staged (`--stage-folder`), `--dry-run` writes nothing. `--clarifications <file.md>` writes instead the worklist of the clarification merge (DocSpecs `clarification-worklist/1.0`): per item that holds clarifications (a criterion or example with an `origin`) its path and main text, each clarification with its section id, `origin`, values and mapped tests (`--backlinks <file>`, the index `:codespecs-validate --backlinks` writes, and `--tests-map <file>`, the Phase 5 test mapping), and the clarifications that overlap (same item, same `when`); `--change-item` names the major's change item the merge is written under. The merge itself is the spec author's work with the specification edit tools: a change item of the major, written with change marks in its first update round; each clarification entry stays with its section id, `origin` and tests, the main text is rewritten around it, overlapping clarifications are combined. `--check-clarifications <worklist.md>` checks the result: every test the worklist maps to a clarification still mapped to a section id the documents hold (`clarificationTestUnmapped`), and every clarification folded (entry and origin kept, its item's main text rewritten), combined into an overlapping one, or set `decision: kept` with a `reason` in the worklist (`clarificationNotFolded`). See [doc/process_checks.md](doc/process_checks.md#the-history-reset-at-a-major). Exits `0` written, unchanged or clean, `1` a check with findings, `2` on bad usage or a refusal. |
| `:spec-normalize` | The one-time pass to canonical value Markdown (SOM §11.3, *Markdown inside a value*) over the documents given (`*.tomspecs.yaml`): the provenance notes in the reading notation (as `:spec-mark-secondary --kinds provenance`), the review flag `___check here___ <why>` as the comment mark `{>> check here: <why> <<}`, and every Markdown value in its canonical form, written through the staged write with the rendition — plain, never as change marks, in a release in work too. Reports per case the values changed (`CHANGE`) and lists what it leaves (`WORK`: bold lines heading no paragraph, code spans with spaces inside, HTML-shaped tags, underscore runs), as a Markdown file with `--worklist`. A second run changes nothing. See [doc/process_checks.md](doc/process_checks.md#normalizing-a-documents-values). Exits `0` with nothing left, `1` with a worklist (or a dry run's changes), `2` on bad usage. |
| `:spec-lint` | A document's Markdown values (SOM §11.3), each in its canonical form, checked against the shared `.markdownlint-cli2.yaml` rules with MD024 left out, as in a rendition (SOM §11.1), and MD041 (a value is no document); a form field is checked after its label, as the rendition writes it. Each value is written to a file of its own in a scratch folder and markdownlint-cli2 runs once over them (`--markdownlint`, default `npx --yes markdownlint-cli2`; `--config` the shared configuration, default the nearest above the first document). Each finding is named by its document path and its line in the value (`FINDING`; `--json`). Placeholders left in values (`TBD`, `TODO`, `FIXME`, `TBC`, `XXX`, "to be defined", "to be determined", "lorem ipsum", "placeholder", a whole value of `n/a`, `…`, `-`, `?`, and the project's `checks/placeholders.yaml`, which also lists the reviewed places) are warnings (`PLACEHOLDER`), counted in the exit code only with `--strict`. For gates and the quality manager. See [doc/process_checks.md](doc/process_checks.md#linting-a-documents-values). Exits `0` with no finding, `1` with one (or a placeholder with `--strict`), `2` on bad usage, a document that does not decode or a markdownlint-cli2 that does not run. |
| `:md-links` … `:md-relink` | The links between Markdown files (`tom_specs_model_rules.md` §9.7). A document set's renditions link each other by file name alone, because its documents lie in one folder (`<spec-root>/documents/`), and every command that writes a rendition renders it with the `*.tomspecs.yaml` beside it, linking only sections the other documents hold. `:md-links <file\|folder>...` lists every inline link to a local file with its line, `--dead` only those whose file or anchor is missing (exit `1` when there are), `--json` as JSON. `:md-relink --map <mapping>... <file\|folder>...` moves links: `<name>=<location>` every link to a file of that name, `<old-location>/<name>=<location>` only those that resolve to that file — both locations are paths from the working directory, not from the file being relinked; each link is rewritten relative to its file, its anchor kept; `--dry-run` writes nothing. A copy kept away from its set (a step folder's copy of a round) or a document moved is followed this way; the document-set writers (`:spec-derive-fields`, `:spec-backfill`, `:spec-prefill`, `:spec-rename-id`) render the rendition of record with the record's set and write their `--stage-folder` copy relinked this way already. |
| `:spec-answers` | Extract a review round's answers into a step folder's `answers.md` (SOM §11.9.7). It reads the answered questions and the comments of one or more documents, each a `*.tomspecs.yaml` or a rendered `*.tomspecs.md`. Files of one root are fragments and are assembled; different roots are grouped in the order given. Each entry has its section-id chain and its line in the Markdown rendition. The inline comment threads are listed, each as one entry with its passage and each comment's author and time, unless `--no-threads` is given. `--open` and `--marks` also list the open questions and the inline marks, `--path` limits the extraction to a subtree, `--counts` prints the counts, and `-o` writes the file. It never writes to a document. Exits `0`, `1` on an unreadable document or a malformed annotation, `2` on bad usage. |
| `:app-registry-tests` | Generate the registry part of an application's test suite from its specification (`tom_specs_project_flow.md` Phase 5): from the operation registry (`SVOPE` with `AZREQ` and `SVOCT`), the role catalogue (`AZRO` with its entitlements), the error codes (`ERCEN`) and the screens (`SCREN`) it writes `registry_operations_test.dart` (a permitted and a refused case per role, a case per custom handler, per error code, per stated idempotency, audit event and rate-limit class), `registry_screens_test.dart` (each screen rendered as each role, refused actions hidden) and `registry_harness.g.dart`, the interface the application implements in its own `registry_harness.dart` with `createRegistryTestHarness()`. The output is formatted and committed. Generation cross-checks the registries (undeclared error code, unknown role, a screen calling an unknown operation, a person-called operation no screen calls); `--check` writes nothing and reports a suite the registries no longer give. Exits `0` clean, `1` with findings, `2` on bad usage. |
| `:codespecs-validate` | Run the `codespecs_derivation_contract.md` §6 checks over a generated CodeSpecs project trio. Takes `--shared` / `--client` / `--server`; exits `0` clean, `1` on any violation, `2` on bad usage. Instead of the trio it takes its IR, `--ir <dir>` (a folder of `*.ir.yaml` documents, `irspecs_ir.md` in `tom_core_codespecs/doc/`), so the checks run before any code exists; the report is the trio's, and with `--ir` the determinism check compares two IR runs (`--regenerated-ir`). The trio is the pass's *subject*, not its only input: some checks cannot be answered from emitted code alone, and each takes its own **corroborating** input — `--migrations` (13), `--cs-vocabulary` (40, 41: the `csFeatureHooks` / `csFeatureReservedPaths` catalogue a `@CsFeatureHook` and a binding's route are held against) and with `--core-source` (9), the three paths `--regenerated-shared` / `--regenerated-client` / `--regenerated-server` (31), and `--extracts` (32–36), the run's `generated-doc/codespecs_extracts` tree. The extracts answer two different questions: the specification *text* the comment checks (32, 33, 34) hold the emitted doc comments against, and the *routing* the self-sufficiency checks (35, 36) compare against the trio's back-links, per §9.6 of `codespecs_mapping.md`. Give the whole extract tree or none — a partial one understates what the trio was supposed to carry, and check 35 would pass a gap it could not see. A `coverage_gaps.yaml` beside the extracts (`codespecs_derivation_contract.md` §2.11) is read with them: check 35 does not hold the trio to a token a `leaveAsIs` gap names, and `--record-gaps` appends one gap per token check 35 reports. Each corroborating input is optional, and an absent one names on stdout the checks it left unrun, so a skipped check never reads as a passed one. `--json` writes the same result as one versioned JSON document (format `codespecs-validation`): the inputs, the unrun checks, the excluded areas, and per violation its check number and title, defining section, severity, file, line, the token and area where the check knows them, and the message. `--backlinks` writes the trio's back-link index instead (format `codespecs-backlinks`): every declaration with its `@CodeSpec` id and source tokens, its `@DocSpec` tokens, locus, file and line — the input for tracing generated code to spec values. The reader parses source text only, so the compiled `tomspecs` (`dart compile exe bin/tomspecs.dart`) runs these checks with no SDK or package resolution at run time. |
| `:ir-from-codespecs` `:ir-map` `:ir-emit` `:ir-export` | IR Specs (`irspecs_ir.md` in `tom_core_codespecs/doc/`), four commands. `:ir-from-codespecs` brings a CodeSpecs trio written before the IR (the IR is otherwise authored in Phase 4) into its intermediate representation: it reads `--shared` / `--client` / `--server`, assigns each file to its area from the area catalogue `--areas` (`codespecs_areas.json`), and writes one `<CE-CODE>_<canonical id>.ir.yaml` per area (`CE-DB_data_access.ir.yaml`; the reader also takes the older `<CE-CODE>.ir.yaml`), plus `package.ir.yaml` for the barrel libraries, into `--out` (a spec root's `irspecs/` folder); each file is reported new, changed or unchanged, and an IR file the trio no longer produces is deleted. The documents validate against `tool/irspecs_ir.schema.json`. `:ir-map --mapper dart-tom --ir <dir> --out <dir>` writes the trio an IR folder describes, one folder per package, through the Dart + Tom mapper and formats them with the linked `dart_style` — for an IR read from a trio, byte for byte that trio. It is the default mapping of a specification without generation units. It needs no Dart SDK: `dart_style` is pinned to the SDK formatter's version, and `test/dart_style_pin_test.dart` fails when the SDK moves past the pin. With `--spec <document> --unit <unit id>` it writes one generation unit of the specification's register instead, into `<out>/<unit id>`: the IR files of the unit's locus, in the areas the unit maps to `--mapper`, that are not reserved for other units (`irspecs_ir.md` §8.1). `--mapper ts-shared`, `ts-react-client`, `ts-react-native-client` and `ts-hono-server` write the TypeScript workspace instead — one package each, React with plain `fetch` on the web client, Expo with React Navigation on the mobile client, Hono and Drizzle ORM on the server, type-checking with `tsc` and executing nothing; each package joins the workspace already in `--out`, so a web and a mobile client unit share one (`irspecs_ir.md` §11, §11.2). `--mapper go-server` writes the server as a Go module — net/http with the chi router, sqlc for typed SQL over the CE-DB tables, the shared locus as its `shared` package — that builds, vets and executes nothing (`irspecs_ir.md` §12). `--mapper java-spring-server` writes it as a Gradle project — Java 21, Spring Boot 3 with Spring Web, Spring Data JPA entities, Flyway and Bean Validation, the HTTP interfaces generated by openapi-generator from the IR's OpenAPI document at build time — that `./gradlew compileJava` compiles (`irspecs_ir.md` §13). `--mapper csharp-aspnet-server` writes it as a .NET 8 solution — ASP.NET Core minimal APIs, EF Core entities with their first migration, FluentValidation from `@CsValidation` — that `dotnet build` builds (`irspecs_ir.md` §14). `:ir-emit --standard <openapi\|jsonschema\|icu\|asyncapi> --ir <dir> --out <dir>` writes what a standard can express of the IR in that standard — `openapi.json` (OpenAPI 3.1), `schema.json` (JSON Schema 2020-12), `messages.json` (ICU MessageFormat), `asyncapi.json` (AsyncAPI 3.0) — and lists every fact it could not (`irspecs_ir.md` §10); the official meta-schemas its tests validate against are vendored under `tool/standards/`. `:ir-emit --standard markdown --ir <dir> --areas <codespecs_areas.json> [--spec <document>] [--out <dir>]` writes the IR's Markdown rendering instead: one DocSpecs document (`irspecs-md/1.0`, schema in `tool/docspecs-schema/`) per IR document and `index.md`; `--spec` adds the register's units and links each back-link whose token a heading of the specification's rendition carries into that rendition (a field token such as `content` stays plain), and `--out` then defaults to `<spec-root>/generated-doc/irspecs_md/` (`irspecs_ir.md` §10.3). With `--spec <document> --unit <id>` instead of `--standard` it writes every standard the unit's emitters name in the generation-unit register. `:ir-export --format json --ir <dir> --out <dir>` writes each IR document as JSON, `CE-DB_data_access.ir.json` for `CE-DB_data_access.ir.yaml`: the same records, losslessly, valid against `tool/irspecs_ir.schema.json`, for a tool that reads JSON rather than YAML; the YAML stays the committed form, and an `*.ir.json` the folder no longer produces is deleted (`irspecs_ir.md` §15). Exits `0` written, `1` when the mapper refuses a construct it has no rule for, `2` on bad usage. |
| `:codespecs-areas` | Transcribe `codespecs_mapping.md` §4.1 + §4.4.3 + §4.4.6 (`--mapping`), plus the Stage-A gate tables of `codespecs_prompt.md` §4.4.2 and §4.5 (`--prompt`), into `tom_specs_model/generated-doc/codespecs/codespecs_areas.json` (`--output`) — the 27-area catalogue (26 active parts + CE-EN, the `domainEnum` member kind's extract home) the nine-runtime `spec_codespecs_extract` surface reads as its input. `--check` verifies the committed file without writing, and `test/areas_catalog_test.dart` runs the same comparison. |
| `:schema-docspecs` | Emit the DocSpecs schema for one model package (`--package`, required) into `--out-dir`, stamped with `--version` / `--label`. |
| `:schema-docspecs-yaml` | Emit the YAML schemas into `--out-dir`. Split from `:schema-docspecs` above: the two emit different artefacts from different inputs, and one row for both could not say which option belonged to which. |
| `:model-spec-ops` | Regenerate `tom_specs_model/lib/src/generated/spec_ops.g.dart` — the `SpecClassOps` registry giving every model class its child slots, shallow clone and yaml scalar, plus each projection root's `connect:` binding. The **ad-hoc** entry point: `:som-generate` produces the registry as part of the canonical regeneration, so reach for this only to write it elsewhere (`--output`) or to refresh it alone against a given model (`--package`) without a nine-language run. |
| `:editor-summaries` | Build an analyzer `sdk_summary.sum` (and, with `--package`, a one-off grouped `packages.sum`) for a single consumer. This is **not** the producer of `tom_specs_editor`'s scoped summary asset set — that set has one generator, `tom_ai/modules_forge/tom_dart_editor_bundler`, which also emits the `summary_scopes.g.dart` helper naming its asset keys. Here it serves `--sdk-only`, writing into `--out-dir` (see `split_sdk_summary.dart` below). |
| `:editor-build` | Build orchestration for the editor app. Its `--generate-summaries` step *invokes* the bundler against `tom_specs_editor/buildkit.yaml` rather than generating the asset set itself, so the assets and the paths the app asks for cannot disagree. `--os` picks the target platform, `--buildkit` the config, `--model` / `--editor` / `--summaries` the paths it reads, and `--no-flutter-build` stops before the Flutter step. |

And in `tool/` — thirteen entries: five scripts, one library file two of them
share, and seven data files a gate reads. A script here is a maintained entry
point, not a scratch file: one-shot census and codemod tooling is deleted once
its campaign closes, because a script that reads a shape the model no longer has
is worse than absent — it still looks runnable.

| Entry | Purpose | Re-run when |
| --- | --- | --- |
| `regenerate_outlines.sh` | The drift-proof batch entry point: renders all 16 committed outlines (`DocSpecsProject` + D00–D13, plus the compact `SolutionBlueprint`) into `tom_specs_model/generated-doc/outlines/`, then runs **all three** citation gates — `:gate-todo-citations`, `:gate-section-citations` and `:gate-oe-citations` — as blocking steps under `set -e`. | Any model-shape change, and any documentation pass. Commit the diff. |
| `verify_published_tests.sh` | Download each release member's **actual archive from pub.dev**, `dart pub get` it in a directory with no workspace siblings, and run its shipped tests. A release step rather than a standing gate: the archive's tests are only meaningful against the archive's dependencies, and a local tree run against published siblings reports the stale-publish drift as a test failure. It therefore **refuses to start** while `:gate-release-drift` is red (`--allow-drift` overrides). Downloads rather than reconstructs the archive from `git ls-files` minus `.pubignore`, because a reconstruction re-implements pub's packaging rules and would hide the untracked-fixture case that motivated this. `--strict` makes a skip a failure. **`--preflight`** asks the same question one step earlier: it runs each member's own `dart test` on the local tree, with no drift precondition, so a stale shipped test fails before the upload rather than after it. | `--preflight` before every `dart pub publish`; the archive run after a lockstep publish. |
| `regenerate_api_references.sh` | The API-reference driver over all eighteen SOM packages, running the eight per-language generators into `<package>/build/api_doc/`. Its shape is `tom_som_conformance/tool/run_all_suites.sh`'s: per-target selection, and a skip with the reason stated when a toolchain is absent, with `--strict` turning a skip into a failure. The rendered output is gitignored (`som_toolchains.md`, "Documentation generation"). | The documented sources change and a reference is wanted locally. |
| `provision_doc_generators.sh` | Report which of the eight documentation generators a host carries, and install the only two that are ever a documentation-only install — `pdoc` and `doxygen`. Reports by default and installs on `--install`; `--dry-run` prints the commands, `--markdown` emits the `som_toolchains.md` host table. For `pdoc` it reports the **interpreter behind the tool** and checks it for PyYAML and Python >= 3.13, because pdoc imports the module rather than parsing it, and below 3.13 it re-parses the whole module per class — so the version alone cannot tell a working install from one that dies at import or one that never finishes on a facade. | A host is brought up for documentation generation. |
| `lib/doc_toolchain_path.sh` | Not an entry point: the toolchain `PATH` rules the two scripts above share, so the provisioner cannot certify a host the driver then skips. Resolves what a non-interactive shell hides — `~/.cargo/bin` and the Go tarball, Dart when it is the SDK bundled with a Flutter checkout, and `javadoc` **from JDK 21 by preference** (Homebrew's `openjdk@21` is keg-only, so a platform `/usr/bin/javadoc` shim for another major wins by default). | A toolchain installs somewhere the rules do not look. |
| `split_sdk_summary.dart` | Turns `assets/sdk_summary.sum` into the committed `lib/src/sdk_summary/` chunk set that `analyzer_bootstrap.dart` loads — the only producer of it. Pairs with `tomspecs :editor-summaries --sdk-only`, which builds the `.sum`. | The Dart SDK version or the analyzer major moves (`tom_specs_model/doc/som_toolchains.md`, "Regenerating after an SDK change"). |
| `format_set.yaml` | Data, not a script: the committed record of which trees `dart format` governs, plus the source directories checked in each and the `*.b.dart` suffix it does not govern. Its header carries the two decisions behind it — the style is the SDK default and deliberately unpinned (Dart 3.7 removed the short style and offers no way back), and generated Dart inside the gate obliges its generator to emit formatted output, which is why `generateSpecOpsRegistry` formats what it writes (the linked `dart_style`). | A package joins or leaves the quest. |
| `doc_coverage_manifest.yaml` | Data, not a script: the committed record of the agreed documentation bar — a `floor:` and the `tom_specs_documentation_standard.md` §5 `target:` per measured package, plus the exempt and excluded lists. Read by `:gate-doc-coverage` and `test/doc_coverage_test.dart`. Its header states the ratchet rule and what the measurement cannot see (`tom_specs_documentation_standard.md` §5 discounts a comment that restates its identifier; no mechanical check can). | A sweep raises coverage — via `--raise`, never by hand. |
| `api_signature_set.yaml` | Data, not a script: the packages whose API summaries `:gate-api-signatures` holds to the code, and why the others are not there. | A package's summaries read zero — survey with `--package` first. |
| `dartdoc_build_set.yaml` | Data, not a script: the packages whose `dart doc` build must be silent, the generated `tom_som_dart_v0` among them. | A package builds silent — survey with `--package` first. |
| `release_set.yaml` | Data, not a script: the committed manifest of the release-1 package set — the ten-package Dart chain, the source-only non-Dart runtime directories, the approved published crossings each with its required reason, the `unpublished_drift:` acknowledgements, and the `published_from:` record of which commit each member was published from. `.pubignore`d, because it describes this workspace's releases rather than anything a consumer runs. Read by `:gate-release-closure`, `:gate-release-drift` and both their tests. | The release scope changes, a crossing is approved, or a member is knowingly left behind its published version. |
| `spec_tree_shared_docs.txt` | Data, not a script: the committed baseline of doc lines stated in both spec-tree surfaces. Its header states the ratchet rule and what to do when the set grows. Read by `:gate-spec-tree-duplication` and `test/spec_tree_duplication_test.dart`. | A shared explanation is removed — via `--record`, in the same commit. |
| `model_surface.stamp.json` | Data, not a script: the model fingerprint a canonical `:som-generate` run writes, against which `test/model_freshness_test.dart` checks in the default suite. | Written by the generator; commit it with the regenerated packages. |
| `som_parity_exceptions.yaml` | Data, not a script: the committed record of accepted nine-plane asymmetries and known unported capabilities, read by `:som-parity` and `test/som_parity_test.dart`. Its header states the difference between the two kinds, which is the whole point of the file: an ACCEPTED asymmetry is the planes legitimately differing (each language spells a date in its own type system), a KNOWN GAP is a capability that really has not been ported and is written down only so it stops masking the next one. | A gap is closed, or a new asymmetry is measured and accepted. |
| `todo_citation_vocabulary.txt` | Data, not a script: the token allowlist that keeps ordinary technical terms from colliding with the discovered todo-id shapes. A **token** list, never a path list. | A false positive appears — add the one token. |

### What is generated (per language)

Each target lands at `<output-base>/tom_som_<slug>_<version-label>`. For Dart:

```text
tom_som_dart_v0/
├── pubspec.yaml              # depends on tom_som_dart_runtime
├── lib/tom_som_dart_v0.dart  # the typed facade
├── meta/spec_model.meta.json # lossless meta-data: every class, member, annotation
├── schemas/                  # 14 DocSpecs schema folders (one per document root)
│   ├── solution-blueprint/ … └── transition-rollout-plan/
├── example/                  # hand-authored samples (a/b/c) — survives regen
└── test/                     # hand-authored generated-tree suite — survives regen
```

Every other language mirrors this shape — the same `meta/`, `schemas/`,
hand-authored samples, and tests — differing only in the facade file and the
language-native manifest that declares the runtime dependency:

| Language | Facade | Manifest | Runtime dependency mechanism |
| --- | --- | --- | --- |
| Dart | `lib/tom_som_dart_v0.dart` | `pubspec.yaml` | path/hosted dep on `tom_som_dart_runtime` |
| Python | `tom_som_python_v0.py` | `pyproject.toml` | dep on `tom_som_python_runtime` |
| Java | `src/…` | `pom.xml` | dep on `tom_som_java_runtime` |
| JavaScript | `index.js` (module) | `package.json` | dep on `tom_som_javascript_runtime` |
| TypeScript | `index.ts` (module) | `package.json` + `tsconfig.json` | `file:` dep on `tom_som_typescript_runtime` |
| Go | package source | `go.mod` | `replace` → `tom_som_go_runtime` |
| Rust | `src/lib.rs` | `Cargo.toml` | path dep on `tom_som_rust_runtime` |
| C | header + source | `Makefile` | `RUNTIME_DIR` → `tom_som_c_runtime` |
| C++ | header + source | `Makefile` | `RUNTIME_DIR` → `tom_som_cpp_runtime` |

- **Meta-data file** (`meta/spec_model.meta.json`) — the resolved model graph
  the generic runtime loads. Lossless per SOM §5.3: it carries `modelVersion`
  (integer major), `modelVersionLabel` (build stamp), `containerRoot`, and for
  every reachable class its name, doc-comment, identity annotations, and for
  every field its type, nullability, list/enum-ness, render classification, and
  **all** annotation arguments.
- **Typed facade** — typed document-editing classes (see *Consuming the
  generated code* below): the `D00SolutionBlueprint` root plus every reachable
  section, form, list and enum class.
- **Schemas** — the DocSpecs schema and the `*.tomspecs.yaml` YAML schema, per
  document root.

**Three class counts, and they measure different things.** The meta-data
reports `classCount: 1254` — the model classes, including the `DocSpecsProject`
container root. A generation run covers **1253** of them: the container root is
reachable from no `@Document`, so no run can ever emit it. That figure is what
each `Som*GenerationResult.emittedClassCount` reports and what
`tomspecs :som-generate` prints per language, and under a `document-roots:` filter it
drops further. The Dart facade then declares **3989** classes — the 1253 it can
instantiate **plus one small accessor class per form**, named
`<Owner><Form>Form`, giving the form's fields typed getters. That is 2736
accessor classes, and 1253 + 2736 = 3989.

So: quote the meta's `classCount` for the model's size, `emittedClassCount` for
what a run covered, and the facade count for the generated Dart surface. The
generated READMEs quote the first and say "model classes" for it.

### Consuming the generated code

The same document is reachable three ways. (Dart shown; Python is the literal
mirror — `field.element_type`, `kind.value`, `SpecModel.from_json`, etc.)

#### Typed path — `tom_som_<lang>_v0`

The typed classes are an **editing facade** over the runtime's `SpecDocument`.
They are instantiated **with the memory root** and perform a version check at
construction time (SOM §4.2). Loading/saving is always done through the document,
never through the facade.

```dart
import 'package:tom_som_dart_runtime/tom_som_dart_runtime.dart';
import 'package:tom_som_dart_v0/tom_som_dart_v0.dart';

final doc = SpecDocument();
final sbp = D00SolutionBlueprint(doc);       // instantiation-time SOM §4.2 check
sbp.content = 'The system vision …';          // typed setter → writes the store
final csa = sbp.currentLandscape;            // nested section navigation
final metrics = csa.operationalMetrics;      // typed SomList: add()/length/[i]/items
metrics.add().content = 'Order turnaround: 4.2 days.';
sbp.objectModelVersion;                      // '0.0' — which _vN surface this is
```

Every typed root exposes `static const String modelVersion` and an
`objectModelVersion` getter returning its own `major.minor` (`'0.0'` for the
`_v0` pre-release surface). The instantiation check compares this against the
document's recorded stamp and throws `SomVersionException` (Dart) /
`SomVersionError` (Python) when an older facade is asked to edit a newer
document.

#### Generic path — `tom_som_<lang>_runtime`

No typed classes required — address sections by string path:

```dart
final doc = SpecDocument();
doc.setContent('SBP/content', 'The system vision …');
// List paths use the field's section-id (the meta-data names it):
final item = doc.addListItem('SBP/currentLandscape/CUOPME-OPER-LST');
doc.setContent('$item/content', 'Order turnaround: 4.2 days.');
doc.content('SBP/content');                  // read back
final yaml = SpecDocumentYaml.encode(document: doc, modelVersion: '0.0');
final json = doc.toJson();
```

Load/save: `SpecDocumentYaml.decode` / `.encode` for `*.tomspecs.yaml`, and
`SpecDocumentMarkdown` for the Markdown route (also the self-contained scanner —
no external DocScanner binding required).

#### Reflection path — meta-model introspection

Load the package's own `meta/spec_model.meta.json` and traverse the schema
value-free:

```dart
final meta = File('meta/spec_model.meta.json').readAsStringSync();
final model = SpecModel.fromJson(json.decode(meta));
final reflection = SpecReflection(model);
for (final root in model.roots) { /* 15 roots: type, title, sectionId, doc */ }
reflection.fieldsOf('D00SolutionBlueprint'); // each SpecField: kind, type, …
reflection.resolve('SBP/currentLandscape');  // path → model node
```

This is what lets a consumer modify a document **generically and correctly** —
discover sections, field types, validation, form decomposition, and mapping
targets — without compiling against the typed classes.

### Versioning rules (SOM §4.2)

- The generated typed projects carry a **version-label suffix**
  (`tom_som_<slug>_v0`). Projects are generated **per major version** of the
  model; multiple majors (`_v1`, `_v2`, …) can coexist in one codebase.
- The **generic runtime carries no suffix** — one runtime per language, shared
  across majors.
- A document records the **model version it was authored with**; the facade's
  instantiation check enforces:
  - a newer facade **may edit older documents of the same major**, upgrading the
    stamp on edit;
  - an older facade **rejects editing newer documents** of the same major;
  - **different majors are never editable across each other** — cross-major is
    read/convert only.
- **`_vN` trigger.** While a major is pre-release the suffix stays `v0` and the
  typed surface may change freely between regenerations. Backward-compatibility
  observation — and the move to `_v1` — begins when a `release.md` is added to
  the model major.

### Release procedure

Publishing a release member is a fixed sequence, because each step answers a
question the next one depends on:

1. **What moved.** `dart run bin/tomspecs.dart :gate-release-drift` names every member
   whose tree differs from what pub.dev carries; each is acknowledged in
   `tool/release_set.yaml`'s `unpublished_drift:` until it is published.
2. **Bump.** Raise the version and add the CHANGELOG entry of every member that
   moved, and of every member that depends on one in lockstep. When the model
   chain moves, regenerate after the bump (`buildkit :versioner` run inside
   `tom_specs_model`, then `tomspecs :som-generate`), so the generated packages
   carry the new version.
3. **Preflight.** `tool/verify_published_tests.sh --preflight` runs every
   member's own `dart test` on the local tree, with the conformance driver
   (`tom_som_conformance/tool/run_all_suites.sh`) and this package's `dart
   test` beside it. A member whose own suite fails is not published: its tests
   ship in the archive, and nothing else runs them before a consumer does.
4. **Publish.** From the container root,
   `_bin/publishing/publish_staged.sh <member-dir>...`, the members in
   dependency order: it publishes each from a staged copy of its committed
   state, after pub's dry run and the check of the published packages that
   depend on it. A dry-run warning stops it, except one the member carries on
   purpose and `_bin/publishing/accepted_warnings.yaml` lists with its reason —
   for this package the exact `dart_style` pin.
5. **Record.** Remove the published members from `unpublished_drift:`, and
   record a `published_from:` commit when the publish was made from a later
   commit than the bump, so the drift gate is green again.
6. **Publish the schemas.** Every JSON schema of the release set that changed
   is published into `tom_binaries` (`schemas/README.md` there holds the rules):
   `dependency-change`, owned by `tom_specs_model`, and `change-report`, owned
   by this package. The schema's `$id` is the raw URL of its new version (a new
   minor for an additive change, a new major for a breaking one); then, in a
   clone of `tom_binaries`, `python3 schemas/publish_schema.py --id <id>
   --version <major>.<minor> --source <the schema file>`, pushed with
   `tom_push_binaries`. The bundled copies in the binary and the runtimes stay:
   `dart run tool/bundle_schemas.dart ../tom_specs_model/schemas schemas`
   bundles both owners' schemas (and this package's DocSpecs schemas beside
   them, `schemas/<id>/<version>/<id>.<version>.docspecs-schema.yaml`) into
   the binary, and `tom_som_conformance/tool/bundle_embedded_schemas.dart`
   bundles the published copies into the runtimes.
7. **Verify.** Once pub.dev serves the new versions,
   `tool/verify_published_tests.sh --strict` runs each archive's shipped tests
   against hosted dependencies.
8. **Rebuild the extension's bundles.** `dart run bin/tomspecs.dart
   :gate-extension-bundles` names the VS Code extension's copies of ai_build
   that are behind HEAD and the command that repacks each, run in the
   extension's folder: `npm run som:pack -- --from-head` for the SOM packages
   and `npm run codespecs:build -- --from-head` for the `tomspecs` binary.
   Both take ai_build's committed HEAD, never its working tree, so another
   session's uncommitted edit in ai_build cannot reach a released bundle.

### Samples

Each language's runnable samples live in the generated `v0` package (they
survive regeneration) and are tabled in that package's own example README:

| Language | Location | Run |
| --- | --- | --- |
| Dart | [`tom_som_dart_v0/example/`](../tom_som_dart_v0/example/) | `dart run example/<file>.dart` |
| Python | [`tom_som_python_v0/examples/`](../tom_som_python_v0/examples/) | `python3 examples/<file>.py` |
| Java | [`tom_som_java_v0/`](../tom_som_java_v0) | see the package's example README |
| JavaScript | [`tom_som_javascript_v0/`](../tom_som_javascript_v0) | `node examples/<file>.js` |
| TypeScript | [`tom_som_typescript_v0/`](../tom_som_typescript_v0) | `tsc && node examples/<file>.js` |
| Go | [`tom_som_go_v0/`](../tom_som_go_v0) | `go run ./examples/<file>` |
| Rust | [`tom_som_rust_v0/`](../tom_som_rust_v0) | `cargo run --example <file>` |
| C | [`tom_som_c_v0/`](../tom_som_c_v0) | `make && ./examples/<file>` |
| C++ | [`tom_som_cpp_v0/`](../tom_som_cpp_v0) | `make && ./examples/<file>` |

Each provides the same triplet — `a_typed_access`, `b_generic_document`,
`c_reflection_metadata` (the three access paths above) — building the same
document shape so the three paths visibly converge across every language.

### The three citation gates

The TomSpecs documents cite each other, the quest's todos and the editor's
open-ends register by inline id. Every such citation decays **silently**: what
it points at is renamed, archived or deleted, and the sentence goes on reading
as if it were still true. Three commands close that, and each is also a test, so
the corpus is held at zero violations in the default `dart test` run.

**Todo citations.** A quest-todo id is cited to say who owns an open question.
`tomspecs :gate-todo-citations` resolves every backticked id-shaped token in
`tom_specs_model/doc` — **plus every TomSpecs README and every package `doc/`
folder** (`defaultCitedReadmes` + `defaultCitedDocFolders`, the same closed sets
the section gate holds) — against
the active, archived and deleted todo files of the quests those documents cite
(`defaultCitedQuests` — `tom_specs` and `tom_core`).

Four things about it are deliberate:

- **Id shapes are discovered, not enumerated.** The stems come from the todo
  files themselves, so a citation of *another* quest's corpus resolves rather
  than going invisible — and a series nobody remembered to add to a list is
  still checked. The price of a shape rule is that ordinary technical terms
  collide with it; `tool/todo_citation_vocabulary.txt` is that price, paid one
  token at a time. It is a **token** list, never a path list.
- **Two exemptions, both inline**, so an exemption travels with the line rather
  than blanket-exempting a file. `<!-- todo-cite: provenance -->` allows a
  closed citation *only when the same line also cites an open todo* — the
  legitimate case is a provenance note ("`<landed prerequisite>` landed —
  restated by `<open todo>`"), where the raiser is history and what it raised is
  open. The example is written schematically on purpose: an earlier version
  named a real pair, and each todo that closed had to re-point it at the next
  one, which then closed in its turn. A
  `<!-- todo-cite: history -->` standing alone on its own line exempts the whole
  document, for a changelog.
- **A citation must name exactly one todo.** Ids are `<stem>_<datecode>-<slug>`
  and several campaigns renumber their follow-ups from 1 per prompt, using the
  date code to tell them apart — so a stem can carry many todos, and a bare-stem
  citation names all of them. That is the `ambiguous` verdict, a violation
  whatever the statuses behind it: answering with the first open record would
  make a stem whose *older* todo closed and whose *newer* one is open read as
  healthy forever, while a reader following it lands on either. The report names
  every id the stem matched, because the fix is always to write more of the id —
  and a citation carrying the date code resolves **exactly**, against ids equal
  to it or extending it at a `-` or `_` boundary, so a truncated date code reads
  as the typo it is. Neither exemption applies: both excuse a citation of
  *finished* work, and ambiguity is not a question about status.
- **It checks citations, not claims.** That a cited id still *exists and is
  open* is mechanical; that what the document says *about* it is still true is a
  semantic judgement and stays with a human reading pass.

The check runs from two places, because a citation goes stale from two sides: a
documentation pass trips it through `tool/regenerate_outlines.sh`, and a todo
archive trips it through `test/todo_citations_test.dart`, which runs in the
default `dart test`.

**Section citations.** The same documents cite each other's *sections*
far more often than they cite todos, and `tomspecs :gate-section-citations` resolves
those. `index.md` owns the convention; this is its decision procedure. A bare
`§N` means **this** document — that carve-out is what makes the rule decidable at
all, since intra-document self-reference is how the documents overwhelmingly
cite. A document name overrides it in exactly five ways: standing in front of the
citation (across a soft line wrap, and as the tail of a markdown link), standing
behind it (`§N of <file>.md`), inherited within a run (`§N / §M / §K`),
document-map **table-row scope**, and its transpose **table-column scope** — a
column headed `` `<file>.md` § `` governs the numbers beneath it. Every
illustration here is written with metavariables: a real section number in an
unqualified example would be read by the checker as a citation of a section of
*this* README, which has none.

Three things about it are deliberate:

- **Resolution is exact.** `§N.M.K` resolves only against a heading `N.M.K`,
  never through its parent. The relaxation was tried and hides real defects: it
  excuses a hundred citations belonging to another document, and nothing a parser
  can see separates those from the genuine case of a citation naming a numbered
  *rule* inside a section. So such a citation says so in words — "rule 6 of
  §N.M" — and a citation written as a section number has to be one.
- **What counts as a citation is decided by the id's shape**, a dotted number or
  an upper-case symbolic id (`PF-FLW-OVE`), not by an exception list. `§oneof`,
  `§item` and the convention's own metavariable `§N` fall out for free, and a
  document that coins a new section-type name is covered on the day it is
  written.
- **The three narrow clauses are narrow on purpose.** The run joiner admits only
  separators and joining words, so a name mentioned two clauses back cannot vouch
  for an unrelated citation; table-row scope fires only when the row's first cell
  holds a document reference *and nothing else*, because a table that cites
  another document in column one and its own sections in column two is not a
  document map; and a table-*column* header must carry a trailing `§`, which is
  what makes it say the column holds sections rather than merely mention a file.

Five verdicts come out — `self`, `crossDocument`, `dangling`, `wrongSection`,
`unverifiable` — of which only `dangling` and `wrongSection` fail the run. A
citation naming a document outside the scanned corpus is `unverifiable`, not a
defect: the checker cannot see the file, which is not the same as the citation
being wrong.

**One exemption, and it is narrow by construction.** A file that *documents* this
convention has to exhibit its syntax, and an exhibit is a metavariable rather
than a reference — nothing a parser can see tells the two apart, because they are
deliberately identical. Where a metavariable will not serve, because the point
being made is about particular numbers, the line carries
`<!-- section-cite: exhibit … -->`, listing the ids it exhibits **without** the
`§` sign. The marker is **line-scoped and id-scoped**: it excuses exactly those
ids on exactly that line, and there is deliberately no document-level blanket,
since the file the mechanism exists for also carries real citations two lines
away. Markers inside fences are inert, and an id no citation on the line uses is
reported as a *stale exemption* and fails the run — an exemption that excuses
nothing is the register decaying in the other direction.

`test/section_citations_test.dart` fixes the rule against hand-written fixtures
**and closes the gate**: its last tests hold the live corpus at *zero* violations
and *zero* stale exemptions. The corpus is the doc folder, every TomSpecs
README (`defaultCitedReadmes`), every package `doc/` folder
(`defaultCitedDocFolders`) and the citing source trees' `///` comments
(`defaultCitedSourceRoots`) — which is also what
`tomspecs :gate-section-citations` scans by default, so the command and the gate
cover the same files and neither list can drift from the other. Anti-vacuity is
asserted **per root** rather than in aggregate, so a root that resolved to an
empty directory cannot hide behind the five that did not. Pass
`--no-default-readmes` / `--no-default-sources` to narrow the scan.

A Dart source is held to the same convention with **one difference that decides
its whole house style**: a source file declares no sections, so it is scanned
with an empty set of its own headings and the bare-`§N` carve-out has nothing to
resolve against. Every citation in source must therefore name its document.

**`OE-` citations.** The third gate differs from the other two in where the
*citing* side lives: `OE-` ids are cited from **shipped source** — comments in
`tom_specs_editor`'s `lib/` and `test/`, notes in its `pubspec.yaml` and
`buildkit.yaml` — as durable handles on seams and drop-in points, and they
resolve against the Open-Ends Register in `tom_specs_editor_specification.md`
§22. That register was once a pair of quest documents, and consolidating the
editor specification deleted them without folding them in; 71 citations across
16 ids went on resolving to nothing until someone tried one, and three
deferred-work notes paid for it by restating in prose what an id
meant. `tomspecs :gate-oe-citations` makes the next such deletion fail a build step.

Two things about it are deliberate:

- **A row *defines* its id by carrying it in the row's first inline-code span**,
  and nowhere else. One place to read, and no id can be defined by accident in
  running prose. In the register's own document that first token is therefore
  suppressed as a citation — but every other mention in the file, including the
  `OE-` a row's own prose cross-references, is checked normally.
- **It runs in one direction only: cited → defined.** An id is allocated once
  and never reused, so the register deliberately keeps rows nothing cites any
  more — a retired row is what reserves its number. Checking the reverse
  direction would turn that invariant into a failure.

`test/oe_citations_test.dart` fixes the parse and match rules against fixtures
**and closes the gate**: its last test holds the live corpus at zero violations
over the same roots the command scans by default (`defaultCitingRoots`).

## Architecture

```text
tom_specs_clitool
├── bin/                      tomspecs.dart, the one entrypoint — see "The tomspecs binary" above
├── lib/src/commands/         the commands' run functions and option parsers
├── tool/                     batch scripts, their shared lib, the data files gates read
└── lib/src/
    ├── model_reader.dart     analyzer-backed read of tom_specs_model → ModelClass graph
    ├── validator.dart        the STATIC tier: the model's own annotations
    ├── meta_tree.dart        the resolved graph → the language-neutral meta tree
    ├── som_<lang>_generator  ┐ nine emitter triples, one per language:
    ├── som_<lang>_emitter    ├─ generator = project + manifest + packaging
    ├── som_<lang>_meta_emit… ┘ emitter = typed facade · meta emitter = meta/
    ├── packaging.dart        the generated README / doc / manifest boilerplate
    ├── docspecs_*_generator  DocSpecs and YAML schema emission
    ├── spec_ops_generator    the SpecClassOps registry for tom_specs_model
    ├── serialization_order   the @SerializationOrder re-stamper
    ├── outline_writer.dart   the class-tree outline renderer
    ├── model_json_exporter   the class graph the editor and reviewer browse
    ├── model_freshness.dart  the model-source fingerprint behind the stamp
    ├── {todo,section,oe}_citations.dart · release_closure.dart · pub_archive_ignores.dart · entrypoint_options.dart
    └── codespecs/            the CodeSpecs derivation-contract checks

   tom_specs_model ──ModelReader──▶ ModelClass graph ──▶ meta tree
                                          │                 │
                              validator ◀─┘                 ├──▶ 9 × typed emitter
                              outliner  ◀─┘                 └──▶ 9 × meta emitter
```

| Type | Responsibility |
| --- | --- |
| `ModelReader` | The one analyzer-backed read of `tom_specs_model`. Everything downstream works on its `ModelClass` graph, so no other component parses Dart. |
| `SpecModelValidator` | The **static** tier — whether the *model's own annotations* are well-formed. Runs at generation time only; the *instance* tier (a concrete document's values) is each runtime's `validateDocument`. |
| `MetaTree` | The language-neutral resolved graph. Every one of the nine languages derives from this, which is why one freshness stamp covers all nine. |
| `Som<Lang>Generator` / `Emitter` / `MetaEmitter` | The nine emitter triples: project + manifest, typed facade, and `meta/spec_model.meta.json` respectively. |
| `writeFacadePackaging` (`packaging.dart`) | The generated `README.md` / `readme_howtointegrate.md` / manifest boilerplate each `tom_som_*_v0` ships. `renderFacadeReadme` emits the whole `tom_specs_documentation_standard.md` §2 template, drawing on three inputs it keeps strictly apart (`tom_specs_documentation_standard.md` §4.2): the shared body for what is the same in all nine, a required `PackagingDescriptor` field for each per-language nuance — never a branch on the language — and the emitted `meta/spec_model.meta.json` for what the *model* decides, so the document-roots table cannot drift from the package it describes. Hand-written `doc/` folders survive it. |
| `SpecOpsGenerator` | `spec_ops.g.dart` — every class's snapshot/serialization contract, keyed by section id rather than Dart field name, plus each projection root's `connect:` binding. |
| `ModelJsonExporter` | The `spec_model.json` class graph the editor and reviewer apps browse. |
| `ModelSurfaceFingerprint` (`model_freshness.dart`) | Fingerprints the model **source**, never the generated output — fingerprinting the output would let a stale package match a stamp taken over its own stale self. |
| `TodoCitations` / `SectionCitations` / `OeCitations` | The three inline-citation resolvers, each with a closed default corpus so the command and the test cover the same files. |
| `ReleaseClosure` | The dependency-closure walk over `tool/release_set.yaml`. |
| `DocCoverage` | The public-API dartdoc coverage walk over `tool/doc_coverage_manifest.yaml`. |

## Ecosystem

```text
                       tom_specs_core        (the annotations the model is written in)
                             │
                             ▼
                       tom_specs_model       (the annotated Dart model — data only)
                             │  read once by ModelReader
                             ▼
                    ▶ tom_specs_clitool ◀    (this package: read · validate · emit)
                             │ emits
      ┌──────────────────────┼──────────────────────┐
      ▼                      ▼                      ▼
 tom_som_dart_v0    tom_som_python_v0   …  tom_som_cpp_v0     (9 typed facades)
      │                      │                      │
      ▼                      ▼                      ▼
 tom_som_dart_runtime  tom_som_python_runtime  … (9 hand-written runtimes)
      │
      ├──▶ tom_spec_engine ──▶ tom_ai/modules_forge/tom_specs_editor
      └──▶ tom_specs_reviewer
```

## Further documentation

**TomSpecs subject matter** — the authorities this package implements:

| Document | Authority for |
| --- | --- |
| [index.md](../tom_specs_model/doc/index.md) | The catalogue of the whole TomSpecs document set, and the `§` citation convention the gates here resolve |
| [som_multiplatform_spec_model.md](../tom_specs_model/doc/som_multiplatform_spec_model.md) | The nine-language generation, the metadata tree, the generated/runtime/meta classes, serialization, schema generation, the embedded validator and language packaging |
| [som_generator_config.md](../tom_specs_model/doc/som_generator_config.md) | The `tom-spec-object-model` config block — languages, output roots, version label, document roots |
| [som_toolchains.md](../tom_specs_model/doc/som_toolchains.md) | The per-language build and verify toolchains, and running the Dart host with no installed SDK |
| [tom_specs_model_meta_schema.md](../tom_specs_model/doc/tom_specs_model_meta_schema.md) | The on-disk schema of the emitted `spec_model.meta.json`, its two version stamps, and the committed-asset refresh procedure |
| [tom_specs_model_rules.md](../tom_specs_model/doc/tom_specs_model_rules.md) | The model-authoring rules, the twenty-seven structural invariants the validator enforces, and the outliner |
| [codespecs_derivation_contract.md](../tom_core_codespecs/doc/codespecs_derivation_contract.md) | What `tomspecs :codespecs-validate` checks, and why each corroborating input is needed |
| [codespecs_mapping.md](../tom_core_codespecs/doc/codespecs_mapping.md) | The parts catalogue `tomspecs :codespecs-areas` transcribes |

**This package** — its own guides:

| Guide | Covers |
| --- | --- |
| [doc/index.md](doc/index.md) | The catalogue of this package's documentation |
| [doc/generating.md](doc/generating.md) | The canonical regeneration, stamping, the ad-hoc entry points and the freshness stamp |
| [doc/inspecting_the_model.md](doc/inspecting_the_model.md) | The outliner, the JSON exporter, and reading an outline's notation |
| [doc/release_tools.md](doc/release_tools.md) | The release commands on a product's release folders: creating a release folder from its base, ending a review round |
| [doc/gates.md](doc/gates.md) | Running each gate, reading a citation failure, and why the scan sets are closed |
| [doc/api/api_summary_index.md](doc/api/api_summary_index.md) | The per-module API summaries |

**Siblings** — packages you will reach for next:

| Package | What it is |
| --- | --- |
| [tom_specs_model](../tom_specs_model) | The annotated Dart model this package reads — and the home of all TomSpecs subject-matter documentation |
| [tom_specs_core](../tom_specs_core) | The annotation library the model is written against |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The hand-written generic Dart runtime the emitted facade layers over |
| [tom_som_dart_v0](../tom_som_dart_v0) | The generated typed Dart facade — the reference output of this generator |
| [tom_som_conformance](../tom_som_conformance) | The cross-language harness that holds all nine ports to the same behaviour |
| [tom_spec_engine](../tom_spec_engine) | The scripting and agent plane built on the generated Dart pair |

## Status

Version **0.11.0**, published to pub.dev.

**1364 tests**, all passing except the release-drift test in the window
between a model edit and its publish. The skips are toolchain-gated — a suite that
needs a language runtime this host does not have reports as skipped with the
reason stated rather than as a red suite. Run them with `dart test` or
`testkit :test`.
