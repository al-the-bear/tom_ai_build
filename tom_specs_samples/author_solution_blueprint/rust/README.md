# Sample — author a Solution Blueprint (Rust)

**Teaches:** the same as [the Dart sample](../README.md) — authoring a TomSpecs
specification end to end through the typed facade: write, serialise both
renditions, round-trip, validate, and read a real diagnostic.
**Phase:** 2 (Solution Blueprint) of `tom_specs_project_flow.md`.
**Language:** Rust, on `tom_som_rust_v0` and `tom_som_rust_runtime`.

A port of `../bin/author_solution_blueprint.dart`, step for step.

## Prerequisites

* Rust 1.70 or later with Cargo (`cargo --version`).
* A checkout of `tom_ai/ai_build`. The Rust crates, `tom_som_rust_runtime` and
  `tom_som_rust_v0`, are **not on crates.io** (the non-Dart runtimes are not
  published; both crates keep `publish = false`), so `Cargo.toml` takes both as
  `path` dependencies on the checkout (`../../../tom_som_rust_runtime`,
  `../../../tom_som_rust_v0`). Neither has dependencies of its own, so nothing
  is downloaded.

## Run it

```bash
cargo run
```

The first build compiles the generated facade crate, about 22 MB of source:
roughly a minute and 4–5 GB of memory. Every Rust port of the samples shares one
target directory, `tom_specs_samples/target/rust` (set in `.cargo/config.toml`),
so that happens once, not once per port.

## What you should see

What the Dart sample prints, except two lines, so the port has its own
[`expected_output.txt`](expected_output.txt): the port runs the checkout's
runtime at model 1.13, where the Dart sample resolves the published
`tom_som_dart_runtime` ^1.12.2. The object model version reads 1.13, not 1.12,
and the Markdown rendition has 26 lines, not 22: the 1.13 emitter follows each
of the two operational metrics' headings with its `linked` marker (SOM §11.11)
and a blank line. The two renditions in `build/` differ from the Dart sample's
in the same places: the model version stamp and the two markers.

The facade crate ships the model as a file, not as an accessor: the port reads
`tom_som_rust_v0/meta/spec_model.meta.json` from the checkout, found from
`CARGO_MANIFEST_DIR`, so it runs from any working directory.
