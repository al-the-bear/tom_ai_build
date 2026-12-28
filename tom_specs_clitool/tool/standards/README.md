# The standards' meta-schemas

The official meta-schemas the output of `tomspecs :ir-emit` is validated against
(`tom_core_codespecs/doc/irspecs_ir.md` §10), vendored so the test runs
offline and against a fixed version. They are copied **unchanged** from their
publishers; a new version is a new folder, never an edit.

| Folder | Standard | Version | Source | Retrieved |
| --- | --- | --- | --- | --- |
| `openapi-3.1/` | OpenAPI | 3.1 (schema 2022-10-07) | `https://spec.openapis.org/oas/3.1/schema/2022-10-07` (`schema-2022-10-07.json`), `…/oas/3.1/schema-base/2022-10-07` (`schema-base-2022-10-07.json`), `…/oas/3.1/dialect/base` (`dialect-base-2022-10-07.json`), `…/oas/3.1/meta/base` (`meta-base-2022-10-07.json`) | 2026-11-13 |
| `jsonschema-2020-12/` | JSON Schema | 2020-12 | `https://json-schema.org/draft/2020-12/schema` (`schema.json`) and its vocabularies `https://json-schema.org/draft/2020-12/meta/<name>` (`meta/<name>.json`: core, applicator, unevaluated, validation, meta-data, format-annotation, content) | 2026-11-13 |
| `asyncapi-3.0.0/` | AsyncAPI | 3.0.0 | `https://raw.githubusercontent.com/asyncapi/spec-json-schemas/master/schemas/3.0.0.json` (`asyncapi-3.0.0.json`, the bundled schema with every binding inlined) | 2026-11-13 |

Each file is identified by its own `$id`; `test/irspecs_emit_test.dart`
registers every file here under it (`JsonSchemaRegistry.addDirectory`), so no
reference leaves this folder.

**ICU MessageFormat has no meta-schema.** Its catalogue is checked by the
syntax parser in `lib/src/irspecs/emitters/icu_emitter.dart`
(`icuSyntaxErrors`, the ICU User Guide's MessageFormat syntax).

## How the documents are validated

`test/irspecs_emit_test.dart` validates each emitted document with the JSON
Schema validator of tom_aibuild_base (`package:tom_aibuild_base/json_schema.dart`,
`JsonSchemaValidator`), which reports python-jsonschema's errors at the same
paths in the same words: OpenAPI against `schema-base` — which checks the
document and, through the OAS dialect, every Schema Object in it — in 2020-12,
JSON Schema against the 2020-12 meta-schema, AsyncAPI against the 3.0.0 schema
in the draft-07 dialect it declares. It runs offline, without Python.
