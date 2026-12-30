# Fixtures

The input files of the conformance cases, by model and concept (`<model>/<concept>/`): scrubbed copies of real files and hand-written edge cases. Scrubbed copies keep the name the snapshot gives them (`snapshot.json`); hand-written files start with `edge-` (a case the snapshot lacks: comments, block scalars, anchors, unknown keys, CRLF, ids with the date codes of the 27th to the 31st, an empty list, relocation) or `reject-` (an invalid file a reject case reads). See [the suite's README](../README.md).
