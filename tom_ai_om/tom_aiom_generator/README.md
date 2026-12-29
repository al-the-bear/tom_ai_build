# tom_aiom_generator

The generator of the Tom AI Object Models, `aiomgen`, built on `tom_build_base`: it reads `tom_aiom_definition` and writes the generated Dart model (`tom_aiom_dart`), the generated TypeScript model (`tom_aiom_ts`) and the JSON schemas (`schemas/`).

| Command | Does |
| --- | --- |
| `aiomgen generate` | writes every output from the definition, each rewritten as a whole |
| `aiomgen generate --check` | writes nothing; fails when a committed output differs from a fresh run (stale, or edited by hand) |

The outputs are deterministic (no timestamps, host names or absolute paths; a defined order; a content hash of the definition in each output) and committed. **Generated outputs are never edited by hand:** a change goes into the definition or this generator, and `aiomgen generate` writes the outputs again.

No concept is defined yet, so both commands report that there is nothing to do and succeed.

## Running

`dart run bin/aiomgen.dart generate [--check]` in this folder.

## Checks

`dart analyze` and `testkit :test` in this folder.
