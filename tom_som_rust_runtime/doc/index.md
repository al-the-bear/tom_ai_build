# tom_som_rust_runtime — documentation

The package documentation for `tom_som_rust_runtime`: how to use this package's code. It is
the **generic, reflective** access path — the document as a sparse path-keyed store.

The object model, the file formats, the schema generation and the validator
contract are the **subject-matter tier**, catalogued by
[`tom_specs_model/doc/index.md`](../../tom_specs_model/doc/index.md). Documents
here cite it rather than restating it
(`tom_specs_documentation_standard.md` §1.2).

## Guides

| Document | Covers |
| --- | --- |
| [generic_access.md](generic_access.md) | Driving a document by path, the model as data (the links between places, their checks and the document set included), the release tools (the semantic diff, the round end, the release folder, the impact set, replays, the check across products, release views and traces, the dependency double check, the dependency update), and when to prefer this over the typed facade |
| [review_annotations.md](review_annotations.md) | Listing and editing review annotations — comment blocks, question blocks and inline marks (SOM §11.9), the team-review notation and merging reviewed copies (§11.9.8, §11.9.9), three-way merges and take-ins |

## API reference

`build/api_doc/` holds the generated reference, rendered with `cargo doc`.
It is **not committed** — it is output, it is large, and it regenerates:

```bash
cd ../tom_specs_clitool
API_DOCS_TARGETS=rust_runtime buildkit :pipeline api-references
```

The reasoning, and the per-language generator notes, are in
[`som_toolchains.md`](../../tom_specs_model/doc/som_toolchains.md),
"Documentation generation".

## The other half of this language plane

Each SOM language is a **pair**. This package is the **generic, reflective** access path — the document as a sparse path-keyed store; its counterpart is
[`tom_som_rust_v0`](../../tom_som_rust_v0), documented in
[`tom_som_rust_v0/doc/tutorial.md`](../../tom_som_rust_v0/doc/tutorial.md). A consumer
normally installs the facade, which depends on the runtime.

## Beyond this package

| Where | What it decides |
| --- | --- |
| [`som_multiplatform_spec_model.md`](../../tom_specs_model/doc/som_multiplatform_spec_model.md) | The object model, the two access paths, the `*.tomspecs.md` and `*.tomspecs.yaml` formats, the validator, and the conformance corpus |
| [`som_toolchains.md`](../../tom_specs_model/doc/som_toolchains.md) | This language plane's build, test and documentation toolchains |
| [`tom_specs_model_meta_schema.md`](../../tom_specs_model/doc/tom_specs_model_meta_schema.md) | The on-disk schema of `meta/spec_model.meta.json` |
| [`tom_specs_model/doc/index.md`](../../tom_specs_model/doc/index.md) | The catalogue of the whole subject-matter tier, and the `§` citation convention |
