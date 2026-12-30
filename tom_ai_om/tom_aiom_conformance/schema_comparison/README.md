# tom_aiom_schema_comparison

The schema comparison test of the Tom AI Object Models: every generated schema (`tom_ai_om/schemas/`) against the hand-kept schema it replaces at the merge, read from the Tom root's `.tom/json-schema/` and `_ai/schemas/` (not branched, so the comparison follows `main`). The pairs are listed in [`schema_comparison.yaml`](schema_comparison.yaml); a generated schema is ready to replace its hand-kept one when its pair passes:

1. **The same verdict on the snapshot:** every file of the pair's fixture folders (`../fixtures/<model>/<concept>/`, the scrubbed real files and the hand-written edge cases) is validated by both schemas with the workspace's validator (`package:tom_aibuild_base/json_schema.dart`, Draft 7 and 2020-12); a file one accepts and the other rejects fails, named with the rejecting side's first error.
2. **The same verdict on the guard's examples:** the pair's `guardFiles` (relative to the Tom root), likewise.
3. **The structural report:** both schemas normalised (references resolved, `definitions` and `$defs` alike, null admitted as nullability, an `enum`'s type taken from its values) and compared property by property: types, nullability, value keywords (`pattern`, `enum`, `minimum`, `minLength`, `minItems`, …), `required`, `additionalProperties`, `items`. Every difference needs an allow-list entry (`allowed:` with `path`, `keyword` and a `reason`); an entry that matches no difference any more fails too. Descriptions, titles, ids and defaults are not compared.

A difference is resolved in the definition, never by editing a hand-kept schema; one that changes no verdict may be recorded in the allow-list with its reason instead.

## Running

`dart pub get`, then `testkit :test` (or `dart test`) in this folder. The test prints each pair's report: the files checked and every structural difference, allowed or not.
