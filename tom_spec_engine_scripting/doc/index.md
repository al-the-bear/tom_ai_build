# tom_spec_engine_scripting — documentation

The package documentation for `tom_spec_engine_scripting`: how to use this
package's code. The scripting plane's *design* — what each scope is and what
the tools are for — is the **subject-matter tier**, owned by
[`llm_and_d4rt_tools.md`](../../tom_specs_model/doc/llm_and_d4rt_tools.md) and
catalogued by
[`tom_specs_model/doc/index.md`](../../tom_specs_model/doc/index.md). Documents
here cite it rather than restating it
(`tom_specs_documentation_standard.md` §1.2).

## API reference

| Document | Covers |
| --- | --- |
| [api/api_summary_index.md](api/api_summary_index.md) | The index of the per-module API summaries |
| [api/api_summary_scope.md](api/api_summary_scope.md) | The port, the `spec` and `files` scopes, the registry, the file facade |
| [api/api_summary_tools.md](api/api_summary_tools.md) | The `script_*`, `doc_*` and `file_*` tools and their result values |

## Guides

The task guides of the scripting plane — running a script, the import a
script needs, the tool families — are kept with the engine that also adds the
memory plane, because they walk through both:
[`tom_spec_engine/doc/scripting.md`](../../tom_spec_engine/doc/scripting.md)
and [`tom_spec_engine/doc/tools.md`](../../tom_spec_engine/doc/tools.md).
