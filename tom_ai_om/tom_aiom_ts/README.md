# tom_aiom_ts

The generated TypeScript model of the Tom AI Object Models: per model (BKOM, WSOM, FOM, POM) the typed classes, their validation, their JSON form and their metadata, the todo record included. No file I/O: the readers and writers are in `tom_aiom_ts_api`.

**Generated, never edited by hand.** `aiomgen generate` writes this package as a whole from `tom_aiom_definition`; `aiomgen generate --check` fails when it is stale or edited.

Version `0.1.0`, private: it reaches the extension by vendoring, never through an npm registry. No concept is generated yet.

## Checks

`npm install`, then `npm test` (compiles with `tsc`, runs `dist/tests/*.test.js` with `node --test`).
