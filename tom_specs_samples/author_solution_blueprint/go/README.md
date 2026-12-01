# Sample — author a Solution Blueprint (Go)

**Teaches:** the same as [the Dart sample](../README.md) — authoring a TomSpecs
specification end to end through the typed facade: write, serialise both
renditions, round-trip, validate, and read a real diagnostic.
**Phase:** 2 (Solution Blueprint) of `tom_specs_project_flow.md`.
**Language:** Go, on `tom_som_go_v0` and `tom_som_go_runtime`.

A port of `../bin/author_solution_blueprint.dart`, step for step.

## Prerequisites

* Go 1.21 or later (`go version`).
* A checkout of `tom_ai/ai_build`. The Go modules, `tom_som_go_runtime` and
  `tom_som_go_v0`, are **not updated on the module proxy** (the non-Dart
  runtimes are not published; the proxy holds v1.0.0, which predates this
  model), so `go.mod` points both module paths at the checkout with `replace`
  directives (`../../../tom_som_go_runtime`, `../../../tom_som_go_v0`).
  `go run` builds them from there and downloads nothing; neither module has
  dependencies of its own.

## Run it

```bash
go run .
```

## What you should see

What the Dart sample prints, but for two lines; the text is in this port's own
[`expected_output.txt`](expected_output.txt). The Dart sample is built against
the published `tom_som_dart_runtime` and `tom_som_dart_v0` at model 1.12; this
port runs the workspace's `tom_som_go_runtime` and `tom_som_go_v0` at model 1.13:

* `object model version : 1.13` (the Dart sample: 1.12);
* `blueprint.tomspecs.md : 26 lines` (22): the Markdown rendition carries a
  `linked` marker (`[Also in … held there]{.linked}`, SOM §11.11) under each
  of the two operational metrics, which model 1.13 holds in the CLA document.

The YAML rendition in `build/` is the Dart sample's but for the model version
stamp.

The Go facade ships the model as a file, not as an accessor: the port reads
`tom_som_go_v0/meta/spec_model.meta.json` from the checkout, found relative to
`main.go`, so it runs from any working directory.
