# TomSpecs CLI Tool — The Gates

The checks over this package and its documentation guard properties that decay
silently: citations that stop resolving, a release set that acquires a
dependency, an API summary that quotes a signature the code no longer has, a
generated CodeSpecs trio that drifts from its contract. Most are rules of
`buildkit :check`; the CodeSpecs validator is a command of `bin/`. This guide
covers running each, reading its report, and what a failure actually means.
What each check *enforces* is decided
elsewhere — `index.md`'s citation convention, the release-set manifest,
[`codespecs_derivation_contract.md`](../../tom_core_codespecs/doc/codespecs_derivation_contract.md)
§6 — and is cited here, never restated.

## Table of Contents

- [Overview](#overview)
- [Quick Start](#quick-start)
- [Core Components](#core-components)
  - [The citation rules: buildkit rules](#the-citation-rules-buildkit-rules)
  - [The release set: buildkit rules](#the-release-set-buildkit-rules)
  - [The documentation build: a buildkit rule](#the-documentation-build-a-buildkit-rule)
  - [Formatting: a buildkit rule](#formatting-a-buildkit-rule)
  - [The CodeSpecs validator](#the-codespecs-validator)
- [Reading a citation failure](#reading-a-citation-failure)
- [The citation corpus is closed](#the-citation-corpus-is-closed)
- [Error Handling](#error-handling)
- [Best Practices](#best-practices)

## Overview

Each check answers one question, passes when the answer is yes, and names
every offender when it is not.

| Check | Asks | Runs as |
| --- | --- | --- |
| `docs.section-refs` (`index-md` convention) | Does every `§` citation of the doc set resolve to a real heading, and is every citing file in the corpus? | `buildkit :check` |
| `docs.todo-citations` | Does every cited quest-todo id name exactly one open todo? | `buildkit :check` |
| `docs.register-ids` | Does every cited `OE-` id have a register row? | `buildkit :check` |
| `:codespecs-validate` | Does a generated CodeSpecs trio satisfy the `codespecs_derivation_contract.md` §6 checks? | a command, per Phase-4 run — it needs a trio |

All of these check that a claim's *machinery* still holds — that a citation
resolves, that an edge stays inside the set. None checks that the claim is still
*true*. That is deliberate: the mechanical half is the half that decays in
silence.

## Quick Start

The three citation rules, from the container root (never cached, since what
they read is spread over the tree):

```bash
buildkit :check --rule docs.section-refs,docs.todo-citations,docs.register-ids
```

## Core Components

### The citation rules: buildkit rules

The TomSpecs documentation set's citations are held by three rules of
`buildkit :check`, each configured for the set in the workspace's
`buildkit_master.yaml` (paths relative to the workspace folder):

- **`docs.section-refs`**, with `convention: [default, index-md]` and `indexMd`
  for the scope `tom_ai/ai_build`, resolves every `§` against `index.md`'s
  convention — a bare `§N` means *this* document. Its finding
  `.no-such-section` is the defect; a citation whose document name cannot be
  determined mechanically (*dangling*) or names a document outside the set
  (*unverifiable*) is not judged, and an `exhibit` marker covers a citation a
  document has to *show* rather than make (a file documenting the convention
  must exhibit its syntax). An exhibit id that covers nothing is `.stale-exhibit`.
- **`docs.todo-citations`**, for the scope `tom_ai/ai_build`, resolves every
  cited quest-todo id against the `tom_specs` and `tom_core` quests: `.closed`,
  `.ambiguous` and `.unresolved` are all findings. `ambiguous` is the subtle
  one: ids are `<stem>_<datecode>-<slug>`, so a bare stem can name several
  todos, and that is a finding whatever their statuses — the fix is to write
  the date code. Words of the id shape that are no todo ids (`arm64`) are the
  setting `vocabulary`, one token each.
- **`docs.register-ids`**, for the scope `tom_ai/modules_forge` (the editor's
  repository), resolves every `OE-` id against the Open-Ends Register
  (`.undefined`). It runs **cited → defined only**: an id is allocated once and
  a retired row is what reserves its number, so an unused row is not an error.

### The release set: buildkit rules

The release-1 package set is held by three rules of `buildkit :check`, each
reading the committed manifest (`tool/release_set.yaml`) through its setting
`manifest`, given for the scope `tom_ai/ai_build` in the workspace's
`buildkit_master.yaml` (`buildkit :check --path tom_ai/ai_build --rule
release`, from the agent container's root):

- **`release.closure`**: the set is dependency-closed. Every edge must stay
  inside the set, cross at an approved published package, or land on
  third-party pub — and must **never** reach the excluded plane
  (`tom_spec_engine*`, `tom_specs_editor`, `tom_specs_reviewer`,
  `tom_brain_*`, `tom_assistant*`, `tom_d4rt_generator`), which is red even
  when allowlisted. D4rt is in scope: tomspecs runs a project's scripted
  checks in it, so `tom_aibuild_base` (the tool base with D4rt) and
  `tom_d4rt` are approved crossings beside `tom_analyzer_shared`,
  `tom_build_base`, `tom_dcli`, `tom_todo_model` and `tom_query`. Approving a
  crossing does not approve what sits behind it: the walk continues through
  the crossing's own manifest.
- **`release.drift`**: every member is at the tree of the commit its version
  was published from, or the manifest's `unpublished_drift:` says why not.
- **`release.archive-ignores`**: no member's pub archive drops a file git
  tracks because a `.gitignore` excludes it, asked of
  `dart pub publish --dry-run` itself.

What the manifest *holds* — the ten members, the crossings that let D4rt in,
the excluded plane kept out — is this package's
`test/release_set_manifest_test.dart`, in the default suite. The manifest's
format is tom_aibuild_base's `doc/check_runner.md`.

### API signatures: a buildkit rule

The signatures an API summary quotes are held to the code by the rule
`docs.api-signatures` of `buildkit :check`, over every package with
`doc/api/` summaries (`buildkit :check --path tom_ai/ai_build --rule
docs.api-signatures`). It resolves the package with the analyzer and compares
each quoted member with its element: existence, `const` / `factory` /
`static`, return type, and each parameter's kind, type and default. A finding
names the document, the line of the fence, the member and what differs:

```text
tom_specs_core/doc/api/api_summary_annotations.md:293  Field(): omits `countOf`
```

`omits` means the code has a parameter the quote lacks; `has no named parameter`
the reverse. `is not a type the package exports` means the documented type is
reachable from no public library — export it, or stop documenting it as API.
`does not parse as a signature` usually means the quote carries an initializer
list, a private constructor or a cut-off parameter list: a summary quotes the
signature, never the implementation.

### The documentation build: a buildkit rule

Whether `dart doc` builds each package without a word, and whether every link
in its doc-comment prose lands in a package the writer chose, is the rule
`dartdoc.build` of `buildkit :check`, enabled in each package's `buildkit.yaml`
(`buildkit :check --path tom_ai/ai_build --rule dartdoc.build`).

**Every warning counts.** The common one is `unresolved doc reference [x]`: a
bracketed name that renders as literal brackets, which no reader can tell from
intended text. Write the name in backticks when it is not a link, or name what
it should resolve to.

**A stray link** is the case `dart doc` does not warn about: it binds an
unresolvable name to whichever package answers. A doc-prose link may land in
the writing package, the SDK, a direct dependency, or a package one of those
re-exports; anything else is reported.

`tom_som_dart_v0` is among the packages, which governs the model's doc text as
well: the generator copies every model doc comment and `@ContentHelp` text into
the facade, where a bracketed name resolves against the facade's members, not
the model's. Write a name the facade does not declare in backticks, in the
model source; the fix regenerates every facade.

### Formatting: a buildkit rule

Whether every Dart file of a TomSpecs package is what `dart format` writes is
the rule `dart.format-package` of `buildkit :check`, enabled in each package's
`buildkit.yaml` with the D4rt bridges (`*.b.dart`) left out
(`buildkit :check --path tom_ai/ai_build --rule dart.format-package`). The
generated facades `tom_som_*_v0` are not switched on: they are generator output
end to end. `tom_som_dart_v0` is switched on for one directory outside it,
`../tom_som_conformance/tool`: the conformance scripts it runs as its programs,
in a folder that is no project.

**It reports and never repairs.** `dart format <path>` is the repair. The style
is the SDK's default, deliberately unpinned: Dart 3.7 replaced the short style
with the tall one and offers no way back.

**Generated Dart inside a switched-on package obliges its generator to format.**
`tom_specs_model/lib/src/generated/spec_ops.g.dart` is the one such file, and
`generateSpecOpsRegistry` formats what it writes with the linked `dart_style`
(`lib/src/dart_format.dart`), pinned to the SDK's own formatter
(`test/dart_style_pin_test.dart`): a generator whose output the formatter would
change leaves the tree clean until the next regeneration and red after it.

### The CodeSpecs validator

`:codespecs-validate` runs the forty-seven contract checks over a generated
trio. It takes `--shared`, `--client` and `--server`; **all three are required**,
and omitting one exits `2` with usage rather than crashing:

```text
Error: the CodeSpecs trio is the pass's subject; missing required option(s): --shared, --client, --server.
```

Exit codes: `0` clean, `1` on any violation, `2` on bad usage.

The trio is the pass's *subject*, not its only input. Some checks cannot be
answered from emitted code alone, and each takes its own corroborating input:

| Input | Unlocks |
| --- | --- |
| `--migrations` | Check 13 — migration convergence |
| `--cs-vocabulary` | Checks 40 and 41 — feature-hook completeness and reserved protocol paths, against `csFeatureHooks` / `csFeatureReservedPaths` |
| `--cs-vocabulary` + `--core-source` | Check 9 — the catalogue mirrors |
| `--regenerated-shared` / `-client` / `-server` | Check 31 — determinism across a second generation |
| `--extracts` | Checks 32–36 — the comment text and the routing self-sufficiency |

**Each is optional, and an absent one names on stdout the checks it left unrun**,
so a skipped check never reads as a passed one. Give `--extracts` the whole tree
or none: a partial one understates what the trio was supposed to carry, and
check 35 would pass a gap it could not see.

A `coverage_gaps.yaml` beside the extracts — the run's coverage-gap record,
`codespecs_derivation_contract.md` §2.11 in `tom_core_codespecs/doc/` — is read
with them. A token a `leaveAsIs` gap names for its area is not held by check
35; it is announced on stdout instead, as an excluded area is. With
**`--record-gaps`** the command also writes the mechanical half of the record:
one `needs: unknown`, `foundBy: mechanical` gap per token check 35 reports,
unless an `open` or `leaveAsIs` gap already names it. The checks run and exit
as without it.

Two machine-readable outputs exist for a tool that would otherwise scrape the
text. The exit codes are the same in every mode.

- **`--json`** writes the result as one versioned document (format
  `codespecs-validation`, version 1). It carries the inputs, the unrun checks,
  the areas a gate record excluded, the 47 checks, the tokens left as is by
  the coverage-gap record (`leftAsIsGaps`, only when there are any), the gaps
  `--record-gaps` recorded (`recordedGaps`, only with that flag), and per
  violation its check
  number and title, defining section, severity, file, line, token and area
  (where the check knows them) and message.
- **`--backlinks`** runs no check. It writes the trio's back-link index (format
  `codespecs-backlinks`): every declaration with its `@CodeSpec` id and source
  tokens, its `@DocSpec` tokens, its locus, file and line.

The reader parses source text and never resolves it, so the command compiles
into a standalone binary:

```bash
dart compile exe bin/tomspecs.dart -o tomspecs
```

Its CodeSpecs checks need no SDK and no package resolution at run time. The
test suite compiles `bin/tomspecs.dart` and runs `:codespecs-validate` with no
Dart on `PATH`.

A project's *specification document*, as opposed to its generated code, is
checked by `:spec-validate`: decode, the DocSpecs schema and the instance
tier, over one document or several fragments. See
[validating_a_document.md](validating_a_document.md).

## Reading a citation failure

A broken `§` citation is a `docs.section-refs.no-such-section` finding naming
the file, the line, the citation and the fix:

```text
error docs.section-refs.no-such-section …/tom_specs_model/doc/index.md:187: tom_ai/ai_build/tom_specs_model/doc/index.md:187: §99.4 — NO SUCH SECTION — bare, and index.md declares no §99.4. A bare citation means this document, so name the one it belongs to: `<file>.md §99.4`
```

The message states the rule it applied, which is usually the whole
diagnosis: **a bare `§N` resolves against the citing document's own headings**.
Nearly every failure is a cross-document citation that lost its document name,
and the fix is to write the name — `` `<file>.md` §99.4 `` — not to add a <!-- section-cite: exhibit 99.4 -->
heading.

Note where the qualifier has to sit. A document name governs a citation in five
ways, and the one that bites is a line break: in a blockquote the `>` marker
stops a leading name from reaching the next line's `§N`. Keep the file name on
the same line as the `§` it qualifies.

## The citation corpus is closed

Every rule's corpus is **enumerated in its settings**, not discovered by
sweeping the workspace:

| Rule | Corpus | Settings |
| --- | --- | --- |
| `docs.section-refs` (`index-md`) | The doc folder + every TomSpecs README + every package `doc/` folder + the comments of the citing source trees — each package's `lib/`, `bin/`, `test/` and `tool/` | `indexMd`: `index`, `readmes`, `docFolders`, `sources` |
| `docs.todo-citations` | The doc folder + the same READMEs + the same `doc/` folders | `docFolders`, `documents`, `markdownFolders` |
| `docs.register-ids` | The editor project + the doc folder + the quest bookkeeping | `roots` |

A source tree's comments are read **per kind**: Dart's `///` through a parse —
a line scan reads a test fixture's string literal as a doc comment — `#` in
the shell, Python and YAML that `tool/` is made of, and `//` in the C family
the eight non-Dart SOM planes are written in.

A closed corpus fixes today and not tomorrow, so `indexMd.closure` names the
TomSpecs packages, and **a citing README, `doc/` folder or source tree of one
of them that no list reaches is `.uncovered`**. A newly documented package is
held the day it cites: add it to the matching list. Within a listed folder,
files are discovered, so a new file under a listed root is checked the day it
is written.

## Error Handling

| Situation | Result |
| --- | --- |
| A `§` citation resolving to no heading | `docs.section-refs.no-such-section`, naming file, line and rule |
| A citing file of a TomSpecs package outside the corpus | `docs.section-refs.uncovered` |
| A cited todo id that is closed, missing, or ambiguous | `docs.todo-citations.closed` / `.unresolved` / `.ambiguous` |
| A cited `OE-` id with no register row | `docs.register-ids.undefined` |
| A register defining one id twice | `docs.register-ids.duplicate` — an id is allocated once |
| `:codespecs-validate` missing a trio option | Usage printed; exit `2` |
| `:codespecs-validate` with a corroborating input absent | The unrun checks named on stdout; the rest still run |
| A corpus folder that does not exist | `.bad-setting`, never a clean pass over nothing |

## Best Practices

- **Run `buildkit :check --rule docs.section-refs,docs.todo-citations,docs.register-ids`
  after any documentation pass.** It is cheaper than finding out later.
- **Read `no-such-section`, not dangling.** Only the first is a defect;
  dangling and unverifiable citations are classifications, not failures.
- **Write the date code in a todo citation.** A bare stem is `ambiguous`
  whenever a campaign renumbered per prompt, and that is a violation regardless
  of the statuses behind it.
- **Keep a file name on the same line as the `§` it qualifies.** Especially
  inside a blockquote, where the `>` marker breaks the qualifier's reach.
- **Give `:codespecs-validate` the whole extract tree or none.** A partial
  one makes check 35 pass a gap it cannot see.

---

Back to the [documentation index](index.md).
