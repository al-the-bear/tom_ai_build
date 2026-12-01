# Sample — author a Solution Blueprint (JavaScript)

**Teaches:** the same as [the Dart sample](../README.md) — authoring a TomSpecs
specification end to end through the typed facade: write, serialise both
renditions, round-trip, validate, and read a real diagnostic.
**Phase:** 2 (Solution Blueprint) of `tom_specs_project_flow.md`.
**Language:** JavaScript (Node), on `tom_som_javascript_v0` and `tom_som_javascript_runtime`.

A port of `../bin/author_solution_blueprint.dart`, step for step.

## Prerequisites

* Node 18 or later and npm (`node --version`).
* A checkout of `tom_ai/ai_build`. The JavaScript packages,
  `tom_som_javascript_runtime` and `tom_som_javascript_v0`, are **not on npm**
  (the non-Dart runtimes are not published to registries), so `package.json`
  takes both as `file:` dependencies on the checkout. `npm install` links them
  into `node_modules/` and fetches nothing; the runtime has no dependencies of
  its own.

## Run it

```bash
npm install
node index.js
```

## What you should see

What the Dart sample prints, but for two lines; the text is in this port's own
[`expected_output.txt`](expected_output.txt). The Dart sample is built against
the published `tom_som_dart_runtime` and `tom_som_dart_v0` at model 1.12; this
port runs the workspace's `tom_som_javascript_runtime` and `tom_som_javascript_v0` at model 1.13:

* `object model version : 1.13` (the Dart sample: 1.12);
* `blueprint.tomspecs.md : 26 lines` (22): the Markdown rendition carries a
  `linked` marker (`[Also in … held there]{.linked}`, SOM §11.11) under each
  of the two customer operations, which model 1.13 holds in the CLA document.

The YAML rendition in `build/` is the Dart sample's but for the model version
stamp.

The model comes from the facade's `tom_som_javascript_v0/meta` export (the
shipped `spec_model.meta.json`), read with `SpecModel.fromJson`.
