# Regenerating what is generated out of `tom_specs_model`

The TomSpecs object model is authored once, in `tom_specs_model`, and shipped in
nine languages. Each `tom_som_<slug>_v0` package under `tom_ai/ai_build` is
**generator output that is committed**: the typed facade sources, the lossless
`meta/spec_model.meta.json`, the 15 DocSpecs schemas, and the packaging files.
Consumers never run the generator — the committed artefacts are the product.

They are produced by `tomspecs :som-generate` from the `tom-spec-object-model`
block in [`tom_som.yaml`](../tom_som.yaml). So is one further artefact that is
not a language package: the `spec_ops.g.dart` registry, which is committed
**inside `tom_specs_model` itself**. One command, one analyzer pass over one
input, one stamp.

## Generated trees (do not hand-edit)

| Path | Contents |
| --- | --- |
| `../tom_som_<slug>_v0/lib/` (or `src/`, `include/`, …) | The typed editing facade + its metadata module |
| `../tom_som_<slug>_v0/meta/spec_model.meta.json` | The lossless resolved class graph |
| `../tom_som_<slug>_v0/schemas/` | One DocSpecs schema folder per `@Document` root |
| `../tom_som_<slug>_v0/README.md`, `readme_howtointegrate.md`, manifest | Packaging, stamped with the model version |
| `../tom_specs_model/lib/src/generated/spec_ops.g.dart` | The `SpecClassOps` registry — per model class its child slots, shallow clone and yaml scalar, plus the `connect:` binding of each projection root |

Never edit them by hand. Change `tom_specs_model` and regenerate.

### Why the registry is here and not in a chain of its own

`spec_ops.g.dart` is generated from the same model by the same reader, so it goes
stale for the same reason and at the same moment as the nine packages. Splitting
it out is what let it fall behind: the editor's app build (`tomspecs :editor-build`)
regenerated it, and nothing else did, so anyone who changed the model and
followed this document faithfully left it untouched.

That is not hypothetical either. A campaign that gave 116 section classes the
`tom_specs_model_rules.md` §5.2 `content: String?` override regenerated all nine
languages and the D4rt bridges — and shipped all 116 with no
`..content = n.content` in their `cloneShallow`, so a copy-on-write edit dropped
the section's prose, and with no `yamlScalar` at all, so the prose did not
serialize. The compiler cannot notice: the registry is a table of closures, and
a missing entry is a missing *field*, not a missing symbol.

`tomspecs :editor-build` still regenerates it as its step 2 — an app build must not ship
an editor whose registry is older than the model it bundles, whatever ran before
it. Both go through `generateSpecOpsRegistry`, so there is one emitter and one
output path.

Hand-authored `test/`, `example/` and `examples/` directories are safe: the
generator only *writes* the module, `meta/`, `schemas/` and the manifest — it
never deletes.

## When to regenerate

**After every change to `tom_specs_model`.** Not only a structural one: the meta
is lossless, so all nine packages carry the model's *doc comments* and *every
annotation argument* — including an annotation's `note`. Rewording a doc comment
is a real change to all nine packages.

That is broader than it sounds, and broader than people remember, which is why
the rule is enforced rather than merely stated.

## How staleness is caught

`dart test` in this package fails when `tom_specs_model` has moved since the
committed artefacts were generated:

| Piece | Role |
| --- | --- |
| [`lib/src/model_freshness.dart`](../lib/src/model_freshness.dart) | Fingerprints the model source the generator reads |
| `tool/model_surface.stamp.json` | The fingerprint the committed artefacts were generated from — written by `tomspecs :som-generate`, committed alongside them |
| [`test/model_freshness_test.dart`](../test/model_freshness_test.dart) | Recomputes the fingerprint and fails when it no longer matches the stamp |

One stamp covers the registry as well as the nine packages, with no second
mechanism: the fingerprint is taken over the model source, which is the
registry's input too, and one command now produces both. The registry's own file
is **not** in the fingerprinted set — `tom_specs_model/lib/src/generated/` is one of
`ModelReader.excludedSrcDirs` — which is what makes it an output the stamp
certifies rather than an input that would certify itself.

A currency stamp cannot see whether the emitter, given a current model, actually
emitted what it should. [`test/spec_ops_content_coverage_test.dart`](../test/spec_ops_content_coverage_test.dart)
is the second net over the registry: every class the meta declares is
registered, and every class that declares `content` carries it in both
`cloneShallow` and `yamlScalar`. Both inputs are committed artefacts, so it runs
without the analyzer.

The failure names the delta (files, declarations) and tells you to regenerate.
The check is part of the **default** suite — it costs about a second, so it needs
no tag and cannot be skipped by habit.

A second test guards the guard: `somPackageCoverageMismatch` diffs the languages
configured in `tom_som.yaml` against the packages the stamp certifies and against
what is on disk, so adding a tenth language cannot leave the gate passing while
the thing it guards has grown.

### Why this is needed at all

The packages are generated **here** but their source is edited **elsewhere**, and
nothing in `tom_specs_model`'s own workflow prompts a regeneration. Two things
then go wrong, and neither is self-announcing — the committed packages are data,
so there is no compiler to notice:

- **The model gains something.** A new section, field, annotation or doc comment
  simply does not appear in any of the nine packages. Nothing goes red, ever.
- **The model changes something.** The nine packages go on describing the
  previous model, and every consumer reading the meta or validating against the
  schemas is working from it.

This is not hypothetical. The packages were stale from the commit that routed
CE-MG into Phase 3 until the next unrelated regeneration, which silently absorbed
the catch-up — and in doing so made *that* change's commit diff overstate what it
had actually changed. Both failure modes at once, plus a corrupted history.

### Why the model rather than the nine outputs

The meta tree is generated first and every language derives from it, so one
fingerprint over the model covers all nine — the nine committed metas do in fact
carry one identical substantive payload.

Fingerprinting the *outputs* would not work at all. `spec_model.meta.json` is
generated **from** the model, so a stale package would happily match a stamp
taken over its own stale self. Only the input can certify the output.

### Why a fingerprint rather than a regenerate-and-diff

Generation is idempotent, so a freshness check could regenerate into a temp
directory and diff. That was rejected: a full run costs about a minute, which
forces the check behind a tag, and a tagged check is exactly the one nobody runs.
Fingerprinting the *input* gets the same answer for the same reason — if the
input has not moved, the output cannot have.

Resolving the model (what `ModelReader` does) costs ~10 s and was rejected for
the same reason. The fingerprint parses **syntactically** instead, which brings
the whole model in under a second.

### The version in the fingerprint

Beside the model source, the fingerprint takes the **committed** model version,
the `version:` of `tom_specs_model/pubspec.yaml`: the metas carry it, so a
version bump without a regeneration is stale. It deliberately does **not** take
`lib/src/version.versioner.dart`. That stamp is generated per host by
`buildkit :versioner` and is not committed (its build number churns every run),
so a fingerprint over it could be reproduced only on the host that last built
the model: a fresh checkout has none, another host one left from another build.
The build number and commit the metas' `modelVersionLabel` carries are a record
of the build that generated them, not something a gate on another host can
check. Generation itself still reads the stamp, and refuses one whose version is
not the pubspec's.

### What the fingerprint deliberately ignores

Taken over each file's token stream, so these are free and will not raise a false
alarm: **formatting** (`dart format` never moves it), **function bodies** (the
reader reads declarations, types and annotations — a body reaches nothing), and
**ordinary `//` comments**.

**Doc comments are *not* ignored** — they are exported into every language's meta
as `docComment`. This is the one place the gate differs from the equivalent guard
over the D4rt bridges in `tom_spec_engine`, which skips comments entirely.

What it does *not* ignore is private declarations: renaming a private helper in
the model moves the fingerprint even though the emitted packages are unaffected.
Take the regeneration; if it produces no diff in the nine packages, commit the
refreshed stamp alone.

### The gap this does not close

The check runs in **this** package's suite, so a model edit committed without
anyone running these tests is still not caught at the moment it happens — the
guard turns a silent breakage into a loud one, it does not move detection earlier
in wall-clock time.

It also does not fingerprint the **emitters**. Changing `SomDartEmitter` and
friends makes the committed packages stale in a way the model fingerprint cannot
see. That case is self-announcing in practice: every emitter has a golden test in
`test/`, so an emitter change already arrives with a visible "output moved"
signal — but the regeneration still has to be run by hand.

## A model change bumps the model version

The freshness check above holds the *committed packages* to the model source. It
says nothing to a consumer that took a copy earlier — the VS Code extension packs
the TypeScript pair from this checkout, and a CLI may bundle a meta. Those
consumers compare versions, and `modelVersionLabel` and `generatedAt` both come
from `version.versioner.dart`, which a model edit does not move. So a model
change under an unchanged version is invisible to them.

Two things close it:

- **Every meta carries `modelHash`**, the sha256 of its content without the build
  keys (`tom_specs_model/doc/tom_specs_model_meta_schema.md`). A consumer compares
  its copy's hash with the source's; the extension's pack step records it in
  `vendor/tom_som/versions.json` and a guard test compares it with this checkout.
- **A model change comes with at least a patch bump** of `tom_specs_model`
  (`buildkit -p . :bumpversion` in `tom_specs_model`), whether or not it is
  published. A canonical `tomspecs :som-generate` run records the hash and version in
  `tool/model_surface.stamp.json` and prints a `WARNING` when the hash moved
  while the version did not. It warns rather than fails, because the bump is a
  release decision; the consumer-side check is what fails.

## How to regenerate

From the `tom_specs_clitool` package root:

```bash
dart run bin/tomspecs.dart :som-generate
```

It runs the `@SerializationOrder` restamp against `tom_specs_model` as its
mandatory first step, regenerates `spec_ops.g.dart`, emits every configured
language, and — on success only — rewrites `tool/model_surface.stamp.json` with
the model surface it generated from. **Commit the stamp together with the
regenerated artefacts**; it is what the freshness check compares against, and a
regeneration committed without it leaves the check failing.

The registry is emitted between the restamp and the languages, so the stamps it
reads are the ones every language is then emitted from — and the run's own
fingerprint, taken at the end, describes the model all of them came out of.

The stamp is written **only for a canonical run**. Passing `--config`, `--model`
or `--model-version` produces a tree a default re-run would not reproduce, so
those runs print a note and leave the stamp alone rather than certifying the
committed packages from a one-off.

Regenerating the Dart target also moves `tom_som_dart_v0`'s public surface, which
the D4rt bridges in `tom_spec_engine` are generated from. `tomspecs :som-generate`
prints that reminder; see
[`tom_spec_engine/_agent_guidelines/bridge_regeneration.md`](../../tom_spec_engine/_agent_guidelines/bridge_regeneration.md).

## Closing steps of a model or runtime change

A change to `tom_specs_model` or to `tom_som_dart_runtime` ends with these
steps, **whatever the todo's DONE WHEN names**. A todo's own checks cover the
packages it edited; these cover the packages that depend on them, which a green
DONE WHEN has more than once left red without anyone noticing:

1. **The packages edited:** `dart analyze` and `dart test` (or
   `testkit :test`) in each, `tom_specs_clitool` included.
2. **The D4rt bridges, when a public surface moved:** the runtime's bridges in
   `tom_som_dart_scripting`
   (`cd tool/bridge_generator && dart run bin/regenerate_bridges.dart`) after a
   change to the runtime's public API; the `tom_som_dart_v0` facade's bridges
   in `tom_spec_engine` (`buildkit -p tom_spec_engine :regenerate --only
   bridges`,
   [bridge_regeneration.md](../../tom_spec_engine/_agent_guidelines/bridge_regeneration.md))
   after a model change. Then `dart analyze` and `dart test` in
   `tom_som_dart_scripting` and in `tom_spec_engine`: their bridge freshness
   tests say whether a regeneration is owed, and `dart analyze` whether the
   regenerated bridges compile.
3. **The conformance suites and gates:** in `tom_ai/ai_build`, `testkit -p
   'tom_som_*_runtime' -p 'tom_som_*_v0' :test` (the nine runtimes and the nine
   facades, the formatter checks included); from the container root,
   `buildkit :check --path tom_ai/ai_build --rule som` (the sample and corpus
   gates); and the editor's suite, `testkit :test` in `tom_specs_editor` (in
   `tom_forge`), read after `buildkit :doctor` when it is red.
4. **The reviewer:** `flutter test` (or `testkit :test`) in
   `tom_specs_reviewer`, which compiles against the runtime and pins its
   snapshot's stamp in its README.
5. **The samples:** `testkit --scan . :test` in
   `tom_ai/ai_build/tom_specs_samples` (`:baseline` instead on a host where a
   sample has no baseline yet): each sample's own tests and its
   `examples:` section, whose language ports read the facades and runtimes
   from source. A model change moves the counts they print (classes, section
   types, positions, the runtimes' validation codes), so their
   `expected_output.txt` files are re-recorded in the same todo, each changed
   line read against the change. The Dart ports resolve the published
   `tom_som_dart_v0` and `tom_som_dart_runtime`, so theirs move with a
   release of those packages.

A failure in a package the change touched is fixed in the same todo; a
failure the change did not cause is filed where it belongs
([working_on_tomspecs.md](working_on_tomspecs.md), "A failing gate may not
be yours"). The todo's notes record the numbers of each step.
