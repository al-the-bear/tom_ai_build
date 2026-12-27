# Scripted checks — the prototype

A project's own checks as D4rt scripts over the SOM, configured in
`<spec-root>/checks/scripted_checks.yaml` and run in one warm interpreter in
one process (tom_specs spchk11). The design, the measurements and the
decisions are in the tom_specs quest's `d4rt_scripted_checks.md`; the product
runner is spchk14's.

- The script API (`specSet`) and its D4rt bridge are `tom_som_dart_scripting`'s
  (`ChecksApi`, `registerChecksApi`).
- `run_prototype.dart` — loads the documents once, builds the native
  indexes, runs every configured script on one interpreter, times each.
- `run_raw_som.dart` — one script against the raw SOM through the generated
  bridges, for the comparison.
- `samples/tom_uam/` — five of Tom UAM's checks and their configuration.

Run it compiled, as tomspecs ships:

```bash
dart compile exe tool/scripted_checks/run_prototype.dart -o <ztmp>/proto
<ztmp>/proto --config tool/scripted_checks/samples/tom_uam/scripted_checks.yaml \
  --rounds 2 <spec-root>/documents/tom_uam.sbp.tomspecs.yaml \
  <spec-root>/documents/tom_uam.ifm.tomspecs.yaml
```
