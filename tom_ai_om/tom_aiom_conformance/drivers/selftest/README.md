# Driver self-test

The drivers' own test data, run by every driver so they agree on the case-table format:

- `cases/sample_cases.json` with `fixtures/` and `expected/`: a toy concept `sample` (a JSON record whose `status` is `open` or `done`), one case per operation; each driver implements the toy reader in its tests and every case passes.
- `invalid/*_cases.json` with `invalid_expected.json`: invalid tables and the validation findings (`{case, code}`, in order) each driver must report for them.
