# Regenerating the SOM D4rt bridges

The engine exposes the SOM (Specs Outline Model) API to D4rt scripts through
generated bridge files (`*.b.dart`). These are produced by the
`tom_d4rt_generator` from the `d4rtgen:` block in [`buildkit.yaml`](../buildkit.yaml).

The typed `tom_som_dart_v0` facade's bridges are generated **here**, in the
engine plane — *not* in the lean pure-data SOM packages. The runtime's bridges
(`tom_som_dart_runtime`) are generated in the release package
[`tom_som_dart_scripting`](../../tom_som_dart_scripting), which the engine
depends on: a release consumer (tomspecs' scripted checks) reaches them without
the engine. `somBridgedLibrary()` registers both (`TomSomRuntimeBridge`, then
`TomSomBridge`). That package carries its own guards for its bridges; its
README § The bridges says how to regenerate them.

## Generated files (do not hand-edit)

| File | Source module |
| --- | --- |
| `lib/d4rt_bridges.b.dart` | barrel of the modules generated here |
| `lib/dartscript.b.dart` | dartscript registration entry point (`TomSomBridge`) |
| `lib/src/bridges/som_v0_bridges.b.dart` | `tom_som_dart_v0` public surface |
| `lib/src/bridges/relaxers.b.dart` | generated relaxer support |

All `*.b.dart` files are generated artifacts. Never edit them by hand; change
the source SOM packages (or `buildkit.yaml`) and regenerate.

## When to regenerate

Regenerate whenever the **public surface** of `tom_som_dart_v0` changes — the
generated typed editing facade exported from
`package:tom_som_dart_v0/tom_som_dart_v0.dart` (a change of
`tom_som_dart_runtime`'s surface regenerates tom_som_dart_scripting's bridges
instead) — and whenever the generator itself has moved.

Adding, removing, or changing the signature of any class, method, or field that
is reachable from that barrel means the bridges are stale until regenerated.

## How staleness is caught

The rule above is enforced, not merely stated. Two checks regenerate the
bridges without writing the package and compare them with the committed files,
ignoring the `// Generated:` line, so they catch every kind of staleness — a
moved SOM surface and a moved generator alike:

| Check | Where it runs |
| --- | --- |
| [`test/bridges_fresh_test.dart`](../test/bridges_fresh_test.dart) | The **default** `dart test` of this package, untagged: it regenerates into a scratch tree under `.dart_tool/` with `checkBridgeFreshness` (the generator this package takes as a dev-dependency) and fails listing the files that differ, and the committed generated files no run writes any more |
| The rule `generated.fresh` of `buildkit :check` (run class `project`) | Every `buildkit :check` over the package: `d4rtgen --dry-run` with the `d4rtgen` binary of `tom_binaries`, compared by content; its verdict is cached by the inputs |

The regenerate-and-diff of the test costs about twenty seconds with a warm
analyzer summary cache and about a minute cold. That is affordable in the
default suite, which runs test files concurrently, and it stays there untagged:
a tagged check is the one nobody runs.

### Why this is needed at all

The bridges are generated **here** but their sources are edited **elsewhere**,
and nothing in the SOM packages' own workflow prompts a regen. Two things then
go wrong, and only one of them is self-announcing:

- **Breaking staleness** — SOM removes or renames a member the bridge still
  references. The bridge stops compiling, so `dart analyze` catches it. Loud,
  but only for whoever next runs the engine's gates, which may be days later.
- **Silent staleness** — SOM *adds* a class or member. The bridge simply does
  not expose it. Nothing goes red, ever; the D4rt scripting surface is just
  quietly incomplete.

The regenerate-and-diff catches both, and it catches the first one *earlier* —
as a list of files that differ, rather than as a wall of undefined-getter
errors.

### The gap this does not close

Both checks run when this package is checked. An edit made in a SOM package and
committed without anyone running the engine's tests or `buildkit :check` is
still not caught at the moment it happens — the guard turns a silent breakage
into a loud one, it does not move detection earlier in wall-clock time.
`tomspecs :som-generate` therefore prints the command below after it
regenerates the Dart facade, so a surface edit prompts the regen at the point
of editing.

## How to regenerate

From the container root (or `buildkit :regenerate --only bridges` in this
folder):

```bash
buildkit -p tom_spec_engine :regenerate --only bridges
```

`:regenerate` runs the `d4rtgen` binary over this package's `d4rtgen:` block
when its inputs, its outputs or the generator's version changed since its last
successful run (`--force` runs it whatever the hashes say; `--check` writes
nothing and says whether the bridges are current). It names each file the
generator changed (`generated-changed`); a generator that fails has every file
it changed put back, and the command exits 1.

### A generation that writes nothing

A generator can resolve cleanly, emit nothing and report no error — measured
against the real generator with a barrel that parses but exports nothing
bridgeable:

```text
totalClasses=0  outputFiles=2  errors=0  isSuccess=true
probe_bridges.b.dart exists=false
```

In a checkout the previous run's bridges are on disk, so such a run leaves
files that exist, are non-empty and are wrong. `test/bridges_fresh_test.dart`
asserts that its regeneration compared something (`the generator produced
nothing, so nothing was compared`) and that its orphan scan ran, so a
generation that produced nothing fails the suite rather than reading as
current.

### If the run fails with an undefined name in `tom_d4rt_generator`

A generation can fail like this, with the error pointing at a *dependency's*
source rather than at anything you changed:

```text
../../d4rt/tom_d4rt_generator/lib/src/build_config_loader.dart:29:50:
  Error: Undefined name 'TomBuildConfig'.
```

This is **not** an API break in `tom_build_base` — the symbols are there in the
cache. It is local pub-cache/resolution damage, seen repeatedly on mbp. The
remedy is `dart pub get` in `tom_spec_engine` (`buildkit :doctor` names a
damaged cache), after which the rerun succeeds. Worth recognising in seconds
rather than investigating: it reads exactly like a real upstream break and has
cost a detour into version archaeology before.

The equivalent CLI form of the generator is:

```bash
d4rtgen --scan=<path-to>/tom_spec_engine --not-recursive
```

Note the `--scan`. `--project` takes project **names/ids**, not paths, so
passing a path to `--project` selects nothing. That fails the run — the
generator exits non-zero naming the selector and the root it searched — rather
than leaving the bridges untouched behind a successful-looking exit 0.

After regenerating, run the quality gates:

```bash
dart analyze
dart test          # or: testkit :test
```

Regeneration is **content-deterministic**: running it on an unchanged source
surface produces identical bridge *content*. The only thing that varies between
runs is the `// Generated: <timestamp>` header line each `*.b.dart` file carries,
so a no-op regen shows up in `git diff` as a one-line header change per file it
rewrote. Review the diff before committing — if the only change is the
timestamp header, the bridges were already up to date and the regen can be
discarded (`git checkout -- lib`).

## The two generators: the binary and the dev-dependency

`:regenerate` and `generated.fresh` run the `d4rtgen` binary of `tom_binaries`;
`test/bridges_fresh_test.dart` runs `tom_d4rt_generator` as a **path**
dev-dependency (`path: ../../d4rt/tom_d4rt_generator` in
[`pubspec.yaml`](../pubspec.yaml)). The two are the same generator when the
binary was built from the current source; a binary behind the source makes the
test and the rule disagree. After a generator change, rebuild the binary
(`buildkit :compile` in `tom_d4rt_generator`) before regenerating.

The dev-dependency is a path on purpose. The bridges are generated *against the
current source* of the unpublished path siblings `tom_som_dart_v0` /
`tom_som_dart_runtime`. When a generator bug only shows up against that live SOM
source — e.g. the `$`-prefixed `$sectionId` accessor `D00SolutionBlueprint`
inherits from `SomNode`, whose name must be escaped in the emitted bridge maps —
the fix has to be iterated **and checked** locally. With a hosted dev-dep that
meant `publish → bump → dart pub upgrade` for every iteration, and `pub upgrade`
rewrites `pubspec.lock` **without** refreshing `.dart_tool/package_config.json`,
so the test kept running the *previous* generator. A path dep removes the
version indirection. This is safe and consistent with the engine's shape — it is
a **build-only DEV** dependency (it never reaches the engine's runtime API), and
the engine is itself `publish_to: none`, already depending on its SOM siblings
by path. (The workspace "no path deps" rule targets *runtime* missing-API errors
on *published* artifacts; neither applies to a build-tool dev-dep here.)

This is orthogonal to the analyzer **summary cache** (`tom_analyzer_shared`),
which already never caches path dependencies: it only stores summaries for
`hosted`/`sdk` sources (see `PackageDependency.isCacheable`), so the SOM packages
are always analyzed fresh from source.

## Why buildkit rather than build_runner

`tom_d4rt_generator` is a standalone generator driven by `buildkit.yaml`, not a
`build_runner` builder, so there is no `build.yaml` wiring. The regen is a
deliberate, infrequent step gated on SOM API changes; `buildkit :regenerate`
runs it like every other generated artefact of the workspace and avoids pulling
`build_runner` into an otherwise lean engine package.
