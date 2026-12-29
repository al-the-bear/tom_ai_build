# tom_aiom_conformance_driver (TypeScript)

The TypeScript driver of the conformance suite: reads every case table in [`../../cases/`](../../cases/README.md), validates it against the format the [suite's README](../../README.md#the-case-table-format) defines, runs every case against the TypeScript side's concept implementations and reports one JSON line per case. Its tests also run the shared [self-test](../selftest/README.md), so it agrees with the Dart driver on the format and the error codes.

Hand-written; it reads the fixtures and expected files, which are never edited by hand to make a driver pass.

## Running

`npm install`, then `npm test` in this folder.
