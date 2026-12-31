# TomSpecs CLI Tool — The Gates

The checks in `bin/` guard properties that decay silently: citations that stop
resolving, a release set that acquires a dependency, an API summary that quotes
a signature the code no longer has, a generated CodeSpecs trio that drifts from
its contract. This guide covers running each, reading its
report, and what a failure actually means. What each gate *enforces* is decided
elsewhere — `index.md`'s citation convention, the release-set manifest,
[`codespecs_derivation_contract.md`](../../tom_core_codespecs/doc/codespecs_derivation_contract.md)
§6 — and is cited here, never restated.

## Table of Contents

- [Overview](#overview)
- [Quick Start](#quick-start)
- [Core Components](#core-components)
  - [The three citation gates](#the-three-citation-gates)
  - [The release set: buildkit rules](#the-release-set-buildkit-rules)
  - [The documentation build: a buildkit rule](#the-documentation-build-a-buildkit-rule)
  - [Formatting: a buildkit rule](#formatting-a-buildkit-rule)
  - [The CodeSpecs validator](#the-codespecs-validator)
- [Reading a citation failure](#reading-a-citation-failure)
- [Scan sets are closed](#scan-sets-are-closed)
- [Error Handling](#error-handling)
- [Best Practices](#best-practices)

## Overview

Each gate answers one question, exits `0` when the answer is yes, and names
every offender when it is not.

| Gate | Asks | Runs in the default `dart test`? |
| --- | --- | --- |
| `:gate-section-citations` | Does every `§` citation resolve to a real heading? | yes |
| `:gate-todo-citations` | Does every cited quest-todo id name exactly one open todo? | yes |
| `:gate-oe-citations` | Does every cited `OE-` id have a register row? | yes |
| `:codespecs-validate` | Does a generated CodeSpecs trio satisfy the `codespecs_derivation_contract.md` §6 checks? | no — needs a trio |

The ones that run in the suite are those with a fixed subject. The CodeSpecs
validator needs a generated trio to point at, so it is invoked per Phase-4 run.

All of these check that a claim's *machinery* still holds — that a citation
resolves, that an edge stays inside the set. None checks that the claim is still
*true*. That is deliberate: the mechanical half is the half that decays in
silence.

## Quick Start

```bash
cd tom_ai/ai_build/tom_specs_clitool

dart run bin/tomspecs.dart :gate-section-citations
dart run bin/tomspecs.dart :gate-todo-citations
dart run bin/tomspecs.dart :gate-oe-citations
```

Or all three as rules of `buildkit :check` (from the container root; never
cached, since what they read is spread over the tree):

```bash
buildkit :check --rule tomspecs
```

## Core Components

### The three citation gates

Each reports counts, then a verdict.

**`:gate-section-citations`** resolves every `§` against `index.md`'s
convention — a bare `§N` means *this* document:

```text
Scanned 320 file(s) against 15 document(s) in tom_ai/ai_build/tom_specs_model/doc; 3744 citation(s).
  self          1952
  cross-document 1766
  unverifiable  11
  dangling      15
  no such section 0
  exhibit       15
OK — every § citation resolves to a heading, and every exhibit marker covers one that cannot.
```

Read `no such section` first — it is the failure count. `dangling` and
`unverifiable` are *not* defects: a dangling citation is one whose document name
cannot be determined mechanically, and an `exhibit` marker covers a citation a
document has to *show* rather than make (a file documenting the convention must
exhibit its syntax).

**`:gate-todo-citations`** resolves every cited quest-todo id:

```text
Scanned 24 document(s) from tom_ai/ai_build/tom_specs_model/doc and the cited READMEs against 2514 todo stem(s) from 6 file(s).
  open       0
  closed     0
  ambiguous  0
  unresolved 0
OK — every cited todo id resolves to one open todo.
```

All four counters are failure counters here. `ambiguous` is the subtle one: ids
are `<stem>_<datecode>-<slug>`, so a bare stem can name several todos, and that
is a violation whatever their statuses — the fix is to write the date code.

**`:gate-oe-citations`** resolves every `OE-` id against the register:

```text
Scanned 96 file(s) against 35 registered id(s) from tom_ai/ai_build/tom_specs_model/doc/tom_specs_editor_specification.md.
  citations  89 (23 distinct id(s))
  undefined  0
OK — every cited OE id resolves to a register row.
```

This one runs **cited → defined only**. An id is allocated once and a retired row
is what reserves its number, so an unused row is not an error.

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

A broken `§` citation reports the file, the line, the citation and the fix:

```text
1 citation(s) resolve to no heading:
  tom_ai/ai_build/tom_specs_model/doc/index.md:187: §99.4 — DANGLING — bare, and index.md declares no §99.4. A bare citation means this document, so name the one it belongs to: `<file>.md §99.4`
```

Exit `1`. The message states the rule it applied, which is usually the whole
diagnosis: **a bare `§N` resolves against the citing document's own headings**.
Nearly every failure is a cross-document citation that lost its document name,
and the fix is to write the name — `` `<file>.md` §99.4 `` — not to add a <!-- section-cite: exhibit 99.4 -->
heading.

Note where the qualifier has to sit. A document name governs a citation in five
ways, and the one that bites is a line break: in a blockquote the `>` marker
stops a leading name from reaching the next line's `§N`. Keep the file name on
the same line as the `§` it qualifies.

## Scan sets are closed

Every gate's default corpus is **enumerated in source**, not discovered by
sweeping the workspace:

| Gate | Default corpus | Where |
| --- | --- | --- |
| Section citations | The doc folder + every TomSpecs README + every package `doc/` folder + the comments of the citing source trees — each package's `lib/`, `bin/`, `test/` and `tool/` | `defaultCitedReadmes`, `defaultCitedDocFolders`, `defaultCitedSourceRoots` |
| Todo citations | The doc folder + the same READMEs + the same `doc/` folders | `defaultCitedReadmes`, `defaultCitedDocFolders` |
| OE citations | The editor project + the doc folder + the quest bookkeeping | `defaultCitingRoots` |

A source tree's comments are read **per kind**: Dart's `///` through a parse —
a line scan reads a test fixture's string literal as a doc comment, which is
what kept `test/` out of the sets — `#` in the shell, Python and YAML that
`tool/` is made of, and `//` in the C family the eight non-Dart SOM planes are
written in. A citation in a form no lift reads is outside every gate; the four
roots in that position are named beside `defaultCitedSourceRoots`.

The consequence to know: **a newly documented package that cites `§` sections is
not held by any gate until it is added to those lists.** Until then, run it
through explicitly:

```bash
dart run bin/tomspecs.dart :gate-section-citations --extra ../tom_specs_core/doc/annotations.md
```

`--extra` resolves against the **current working directory**, not the container
root, so paths are relative to `tom_specs_clitool`. A container-relative path
silently scans nothing — compare the `Scanned N file(s)` line against a baseline
run to be sure the extras landed.

Within an enumerated *root*, files are discovered, so a new file under a listed
source root is gated the day it is written.

## Error Handling

| Situation | Result |
| --- | --- |
| A `§` citation resolving to no heading | `no such section` non-zero; exit `1` naming file, line and rule |
| A cited todo id that is closed, missing, or ambiguous | The matching counter non-zero; exit `1` |
| A cited `OE-` id with no register row | `undefined` non-zero; exit `1` |
| A register defining one id twice | Exit `1` — an id is allocated once |
| `:codespecs-validate` missing a trio option | Usage printed; exit `2` |
| `:codespecs-validate` with a corroborating input absent | The unrun checks named on stdout; the rest still run |
| An `--extra` path that resolves to nothing | **Silently scans nothing** — check the file count |

The last row is the one operational trap in this set, and the reason the file
count is printed at all.

## Best Practices

- **Run `buildkit :check --rule tomspecs` after any documentation pass.** It
  runs all three citation gates, which is cheaper than finding out from a failed
  suite.
- **Read `no such section`, not `dangling`.** Only the first is a defect;
  `dangling` and `unverifiable` are classifications, not failures.
- **Write the date code in a todo citation.** A bare stem is `ambiguous`
  whenever a campaign renumbered per prompt, and that is a violation regardless
  of the statuses behind it.
- **Keep a file name on the same line as the `§` it qualifies.** Especially
  inside a blockquote, where the `>` marker breaks the qualifier's reach.
- **Give `:codespecs-validate` the whole extract tree or none.** A partial
  one makes check 35 pass a gap it cannot see.
- **Compare `Scanned N file(s)` when using `--extra`.** A path that resolves to
  nothing reports success just as loudly as one that passed.

---

Back to the [documentation index](index.md).
