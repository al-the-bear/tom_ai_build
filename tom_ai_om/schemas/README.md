# Generated JSON schemas

The JSON schemas of the files the object models cover, written by `aiomgen generate` from `tom_aiom_definition` and laid out like the hand-kept schemas they replace (`ai/…`, `yaml/…`, `buildkit/…`), each with that schema's `$id` and version so `yaml-language-server` comments and editors keep working after the switch.

**Generated, never edited by hand.** Until the merge into `main` they replace nothing: the hand-kept schemas in `_ai/schemas/` and `.tom/json-schema/` stay authoritative, and the schema comparison test holds the generated ones to the same verdicts on the real files.

| Path | What |
| --- | --- |
| `<model>/<concept>.schema.json` | the schema of each concept with a YAML or JSON file (or an output document) |
| `aiom_generated.json` | the manifest: the definition hash and the schema files |
| `format/<model>.shape.json` | the model's shape under its format major, which `aiomgen` compares before it writes: a breaking change without the next major writes nothing ([`tom_aiom_generator/README.md`](../tom_aiom_generator/README.md)) |
