# tom_aiom_scrub (`aiomscrub`)

The fixture snapshot of the conformance suite: copies the real files [`fixture_selection.yaml`](fixture_selection.yaml) chooses — todo files of every kind (the largest live one included), quest records, configuration layers, queue entries, session files, Q&A trail files, process definitions and flow facets, roles and role types, aspect guidelines, the queue settings and inbox items, the panels' files in `local/`, `repos.yaml`, `.tom/fleet.yaml`, `buildkit.yaml` — into [`../fixtures/<model>/<concept>/`](../fixtures/README.md), with everything identifying replaced, and writes the manifest `../fixtures/snapshot.json` (target, source, format).

| Command (in this folder) | Does |
| --- | --- |
| `dart run bin/aiomscrub.dart snapshot` | writes the snapshot; prints each file written and every problem |
| `dart run bin/aiomscrub.dart snapshot --check` | writes nothing; fails when a fixture differs from a fresh run |

Options: `--root` (the Tom root; default the folder above holding `.tom/tom_root.yaml`), `--selection`, `--out`.

## What is replaced

- **Identities**, read at run time and never written into the selection: the hosts of `.tom/fleet.yaml` with their host-name patterns, private names, SSH users and addresses, this machine's host name, the user, the git identity, the owners of the workspace's own repositories, the Tom root, the machines' roots and the home folder. `AIOMSCRUB_EXTRA` adds names (comma-separated). They become `host<n>`, `user<n>`, `owner<n>`, `/TOM_ROOT`, `/HOME`, `user@example.com` and `192.0.2.<n>`, everywhere.
- **Free text**: the values of the selection's `freeTextKeys`, and every value below a key of its `freeTextMappings` (a mapping of free text such as a prompt panel's `slots`, keyed by number) and every comment (the `yaml-language-server` line excepted) become text of the same shape: each letter a letter of the same case, each digit a digit; length, line breaks, punctuation, Markdown and quoting kept. The replacement is seeded by the text, so the same input gives the same output.
- **Kept**: ids, statuses, dates, enum values and every other value, the YAML structure byte for byte (comments, key order, block scalars, indentation, line endings), and a plain value that reads as no string (a number, a boolean).

A YAML file is scrubbed line by line and then parsed against the original: the same keys in the same order, lists of the same length, every scalar of the same kind; a file that fails is not written. A JSON file is parsed and written again with its own indentation.

Source paths may hold `{host}`, this machine's host name, which the machine-local files of `_ai` carry in their names.

## When it runs

At every per-phase merge from `main`, by the agent doing the merge, followed by a review of the diff: `test/snapshot_test.dart` (AIOMSCRUB-SN-4) fails when a fixture holds a name of five letters or more from this machine's identities, or the Tom root. This package is hand-written; the fixtures it writes are never edited by hand.

## Checks

`dart analyze` and `testkit :test` in this folder.
