# Scripted checks — the prototype

A project's own checks as D4rt scripts over the SOM, configured in
`<spec-root>/checks/scripted_checks.yaml` and run in one warm interpreter in
one process (tom_specs spchk11). The design, the measurements and the
decisions are in the tom_specs quest's `d4rt_scripted_checks.md`. The product
runner is `tomspecs :spec-check`; the checks, the five this prototype was
measured with among them, are tomspecs' bundled rule sets
(`tom_specs_clitool/rule_sets/`), and Tom UAM's
`tom_specs/checks/scripted_checks.yaml` extends them with its parameters.

- The script API (`specSet`) and its D4rt bridge are `tom_som_dart_scripting`'s
  (`ChecksApi`, `registerChecksApi`).
- `run_prototype.dart` — loads the documents once, builds the native
  indexes, runs every configured script on one interpreter, times each.
- `run_raw_som.dart` — one script against the raw SOM through the generated
  bridges, for the comparison.
- `samples/tom_uam/rule_identifiers_raw.d4rt` — the rule check written against
  the raw SOM, for `run_raw_som.dart` (its parameters are what Tom UAM's
  configuration gives `rule-identifiers` under `overrides`).

Run it compiled, as tomspecs ships:

```bash
dart compile exe tool/scripted_checks/run_prototype.dart -o <ztmp>/proto
<ztmp>/proto --config <spec-root>/checks/scripted_checks.yaml \
  --rounds 2 <spec-root>/documents/tom_uam.sbp.tomspecs.yaml \
  <spec-root>/documents/tom_uam.ifm.tomspecs.yaml
```
