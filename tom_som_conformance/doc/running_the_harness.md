# TomSpecs Conformance — Running the Harness

This folder is a corpus and a set of programs, not a library. This guide is the
operator's view: what to run, in what order, and — the part that matters when
something goes wrong — how to read a failure. What the corpus *proves*, and how
far the parity claim reaches, is
[`som_multiplatform_spec_model.md`](../../tom_specs_model/doc/som_multiplatform_spec_model.md)
§19; the per-language toolchains are
[`som_toolchains.md`](../../tom_specs_model/doc/som_toolchains.md). Both are
cited here, never restated.

## Table of Contents

- [Overview](#overview)
- [Quick Start](#quick-start)
- [Core Components](#core-components)
  - [The runs](#the-runs)
  - [The corpus](#the-corpus)
- [Reading a golden mismatch](#reading-a-golden-mismatch)
- [Reading a suite failure](#reading-a-suite-failure)
- [Skips are not passes](#skips-are-not-passes)
- [Proving a corpus table is load-bearing](#proving-a-corpus-table-is-load-bearing)
- [Error Handling](#error-handling)
- [Best Practices](#best-practices)

## Overview

Two different claims, proved by two different runs:

| Claim | Run | Shape of the proof |
| --- | --- | --- |
| All nine languages *read* the same specification identically | the `golden:` section of `tom_som_dart_v0` (`testkit :test --family golden`) | Nine logs, byte-identical to the Dart reference |
| Every hand-authored suite in all eighteen SOM packages passes | `testkit :test` over the eighteen packages | One test row per test, per package |

The distinction is worth holding on to. A green golden run says the nine *APIs
agree*; it says nothing about whether each port's own tests pass. A green suite
run says each port is internally correct; it says nothing about whether they
agree with each other. Both are needed, and neither substitutes. Beside them,
the sample and corpus gates are rules of `buildkit :check` (`som.*`).

## Quick Start

```bash
# 1. Every hand-authored suite of the eighteen packages (from tom_ai/ai_build).
testkit -p 'tom_som_*_runtime' -p 'tom_som_*_v0' :test --family none

# 2. The sample and corpus gates (from the container root).
buildkit :check --path tom_ai/ai_build --rule som

# 3. The nine-way byte-identity proof (in tom_som_dart_v0). Needs all nine
#    toolchains.
testkit :test --family golden
```

A clean golden run looks like this — nine rows, the Dart reference first:

```text
>>> tom_ai/ai_build/tom_som_dart_v0
  [golden] PASS dart
  [golden] PASS python
  [golden] PASS javascript
  [golden] PASS typescript
  [golden] PASS go
  [golden] PASS java
  [golden] PASS rust
  [golden] PASS c
  [golden] PASS cpp
  Tests: 9 (9 passed, 0 failed)
```

Exit `0`. A mismatch exits `1`.

## Core Components

### The runs

| Run | Runs | Exit |
| --- | --- | --- |
| `testkit :test` in each SOM package | Its `testkit:` section: the language's tests, its samples, and in the Rust, Go and C/C++ packages a `format` tester | Non-zero on any failure |
| `testkit :test --family golden` in `tom_som_dart_v0` | Every `tom_som_<lang>_v0` golden writer (each with its build steps), each log compared with the Dart reference | Non-zero on any mismatch |
| `testkit :test --family conformance` in `tom_som_dart_runtime` | The nine languages' conformance runners over the shared corpus | Non-zero on any failure |
| `testkit :parity` in `tom_som_dart_runtime` | A controlled mutation proving a corpus table is read | Non-zero if any runner stays green or is skipped |
| `buildkit :check --rule som` | The sample and corpus gates: `som.sample-coverage`, `som.corpus-copies`, `som.sample-decode`, `som.sample-validate`, `som.sample-schema.<sample>` | Non-zero on any finding |

`testkit -p <pattern>` selects packages by name, so a targeted run is cheap:

```bash
testkit -p tom_som_rust_v0 -p tom_som_c_runtime :test   # just these two
```

Each package's output and the family logs stay in its `testlog/` (the family
items' output in `testlog/families/`), so the summary stays readable and the
detail is one file away.

### The corpus

`corpus/` holds the language-agnostic expectation tables every port replays: the
document cases, the schema, the reflection, validation, query, cursor,
node-creation, editability, operations, pattern, projection, section-id,
serialization-order and CodeSpecs-extract tables, plus the expected
renderings (`expected.tables.md`, `expected.tomspecs.md`,
`expected.tomspecs.yaml`) and the shared `model.meta.json`. Every runtime
emits the table layout and is held to `expected.tables.md`, as are the
`expect` entries of `answer_cases.json` and `codespecs_gate_cases.json`, whose
cases render a document and report its lines. `expected.tomspecs.md` is the
older `Field:`-line layout, which every runtime still reads and none writes:
a parse-only fixture that lands the same document as the tables golden.
`UPDATE_CORPUS=1` writes every table and `expected.tables.md`, never
`expected.tomspecs.md`.

`samples/` holds the shared documents the golden writers read, and `golden/`
holds the nine per-language logs they write. **`golden/` is generated output** —
it is not committed, and regenerating it is how it comes back.

The rule `som.sample-coverage` (the program
`tool/check_sample_coverage.dart`) is the gate that keeps the samples honest:

```text
samples: exercise_full_model.tomspecs.yaml, meridian_order_management.tomspecs.yaml, uam_access_hub.tomspecs.yaml
list structures instantiated: 569/569 (0 remaining)
section ids instantiated:     3854/3854 (0 remaining)
OK — the manifest is exactly the remaining set.
```

Every list structure and every section id the model declares is instantiated by
at least one sample. A model that grows without the samples growing fails here,
which is what stops the golden proof from quietly narrowing.

## Reading a golden mismatch

This is the failure the harness exists to produce, so it is worth knowing what
it looks like. A Python writer that appends one line to its log gives:

```text
  [golden] PASS dart
  [golden] FAIL python — differs from ../tom_som_conformance/golden/dart.log: line 1833: expected (nothing), got "parity probe"
  [golden] PASS javascript
  [golden] PASS typescript
  [golden] PASS go
  [golden] PASS java
  [golden] PASS rust
  [golden] PASS c
  [golden] PASS cpp
  Tests: 9 (8 passed, 1 failed)
```

Exit `1`. Three things to read off it:

1. **Which language.** Only `python` differs; the other eight agree with the
   reference, so the defect is in the Python port, not in the sample or the
   model.
2. **The line number.** The log is one section per line, keyed by path, so the
   first differing line locates the section exactly — here a line the reference
   does not have at all, which points at structure rather than a value.
3. **The two renderings.** The reference's line first, the port's second.
   Comparing them character by character is the last step, and usually the
   shortest. The whole log of the failing writer is in `testlog/families/`.

The comparison reports the **first** differing line per language, deliberately:
one root cause typically shifts every subsequent line, and a thousand-line diff
hides the one that matters.

When several languages mismatch identically, suspect the *reference* or the
sample rather than the ports — nine independent implementations rarely make the
same mistake.

## Reading a suite failure

`testkit :test` reports one row per test and names the failed ones:

```text
>>> tom_ai/ai_build/tom_som_rust_v0
  Ok 24 Failed 1 Skipped 0
```

`testkit :status` and `testkit :diff` say *which* tests failed since the
baseline; the run's output is in the package's `testlog/`. Start there rather
than re-running the suite by hand — testkit captures the whole
ecosystem-specific output, which a manual re-run may not reproduce identically.

## Skips are not passes

A runner, writer or tester whose program is absent (its `needs:`) is **skipped
with the reason stated**, never counted as a pass; a host claiming full coverage
reads every row as passed.

One `PATH` quirk is worth knowing about: rustup wires `cargo` into the
*interactive* shell profile only, and the Go tarball likewise, so a run from a
non-interactive shell skips the Rust and Go rows on a host that can perfectly
well build them. Start testkit from a shell that has them. A skip that reflects
a `PATH` quirk is nearly as bad as no gate at all.

## Proving a corpus table is load-bearing

A green suite in nine languages proves nothing about a corpus table unless every
runner genuinely *reads* it: a runner that never reaches the table passes
exactly as loudly as one that replays it correctly. Check counts do not settle
it either — each runner's base count differs, so two matching numbers are a
coincidence.

`testkit :parity` settles it by experiment. It flips one expectation the
reference genuinely produces and requires the conformance runners the parity
table names for the file (every runner for a file the table does not name;
`--runner` names them instead) to **all** go red; a runner that stays green is
not reading the table.

```bash
# in tom_som_dart_runtime
testkit :parity --file editor_cases.json \
  --from '"expect": "2\.0"' --to '"expect": "2"'
```

Two properties make it a controlled experiment rather than a poke: `--from` must
match **exactly once** — a mutation that hits two places, or none, makes the
gate refuse to run — and the corpus is restored whatever happens, including on
failure.

## Error Handling

| Situation | Result |
| --- | --- |
| A golden log differs from the reference | `FAIL <lang>` with the first differing line, exit `1` |
| A golden writer fails or writes no log | `FAIL <lang>` for that language; the rest still compare |
| A runner's program is absent | `SKIP` with the reason |
| A test fails | its row fails, detail in the package's `testlog/`, non-zero exit |
| A sample no longer instantiates every structure | `som.sample-coverage` fails with the remainder named |
| `testkit :parity --from` matching zero or several places | The gate refuses to run — an uncontrolled mutation is not evidence |
| A runner skipped by `testkit :parity` | The gate fails: a skipped runner proves nothing |

Nothing here throws a stack trace at an operator: every run reports a diagnosis
and an exit code.

## Best Practices

- **Run the suites before the golden proof.** A port whose own tests fail will
  usually produce a mismatched log too, and the suite failure is the more
  specific diagnosis.
- **Suspect the reference when several ports agree with each other.** Nine
  implementations rarely share one mistake.
- **Read every row on a host that claims full coverage.** A skip is honest
  locally and misleading in a report that says "all green".
- **Never hand-edit a file under `golden/`.** It is generated; regenerate it.
- **Prove a new corpus table with `testkit :parity` before trusting it.** A
  table nothing reads is worse than no table, because it looks like coverage.

---

Back to the [documentation index](index.md).
