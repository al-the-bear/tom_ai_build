# tom_aiom_ts

The generated TypeScript model of the Tom AI Object Models: per model (BKOM, WSOM, FOM, POM, `src/<model>.ts`) the typed classes, their validation (`validate()`), their JSON form (`fromJson` / `toJson`, the same error codes and JSON Pointers as the Dart model) and their metadata (storage and locations, write discipline, relations, derived fields, media types); alternatives as tagged unions with a reader of the same name, maps as records, conditional rules, constants and bounds (`minimum` / `maximum`, `minLength` / `maxLength`, `minItems` / `maxItems`) checked by `validate()`, the todo record included; `src/aiom_support.ts` holds the shared types and readers. No file I/O: the readers and writers are in `tom_aiom_ts_api`. `tsc` writes the type declarations to `dist/src/*.d.ts`.

The generator also writes `tests/generated/`: per class the JSON round trip and the validation. `tests/index.test.ts` is hand-written. The formatter is pinned here (`prettier` in `devDependencies`, an exact version); the generator runs it.

**Generated, never edited by hand.** `aiomgen generate` writes this package as a whole from `tom_aiom_definition`; `aiomgen generate --check` fails when it is stale or edited.

Version `0.1.0`, private: it reaches the extension by vendoring, never through an npm registry. No concept is generated yet.

## Checks

`npm install`, then `npm test` (compiles with `tsc`, runs `dist/tests/*.test.js` with `node --test`).
