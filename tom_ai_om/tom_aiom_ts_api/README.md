# tom_aiom_ts_api

The TypeScript API of the Tom AI Object Models: the hand-written readers and writers of the workspace's files, on the generated model `tom_aiom_ts` (`file:../tom_aiom_ts`). The extension and later the Tom AI Runtime use it; it tells its user whether it can work with a workspace (the major version it finds against the one it supports), and never migrates a format (the migrator does).

This package is hand-written; the model it builds on is generated and never edited by hand (`tom_aiom_ts`, written by `aiomgen`).

Version `0.1.0`, private: vendored into the extension (`vendor/tom_aiom/`), never published to an npm registry. No reader exists yet.

## Checks

`npm install`, then `npm test` (builds `tom_aiom_ts` first, compiles with `tsc`, runs `dist/tests/*.test.js` with `node --test`).
