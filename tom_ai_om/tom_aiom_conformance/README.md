# tom_aiom_conformance

The conformance suite of the Tom AI Object Models: the shared fixtures, their expected results, the case tables, and one driver per language that runs every case. The fixtures lead: their expected results are the specification, written first from today's behaviour (`tom_todo_model`, the extension). The Dart side and the TypeScript API each pass every case; a language that joins later passes the same cases.

## Layout

| Folder | Holds |
| --- | --- |
| `fixtures/<model>/<concept>/` | Input files: copies of real files, scrubbed (host names, user names and absolute paths as placeholders, free text replaced by text of the same shape, ids and YAML structure kept), and hand-written edge cases. Stored with their original line endings (`.gitattributes`: `fixtures/** -text`). Markdown style rules do not apply to them (`fixtures/.markdownlint-cli2.yaml`). |
| `expected/<model>/<concept>/<fixture>.json` | The canonical JSON a reader produces: the record in the definition's JSON form, keys sorted, every unknown field kept under its name. Also the expected files of round-trip and edit cases. |
| `cases/<concept>_cases.json` | The case table of one concept (format below). |
| `drivers/dart/` | The Dart driver: a test package that reads every case table and reports (`testkit :test`). |
| `drivers/ts/` | The TypeScript driver: an npm package whose `npm test` reads every case table and reports. |
| `schema_comparison/` | The [schema comparison test](schema_comparison/README.md): each generated schema against the hand-kept one it replaces, by their verdicts on the snapshot and the guards' examples and by their structure, with an allow-list of accepted differences. |
| `tool/` | The fixture snapshot ([`aiomscrub`](tool/README.md)): copies the files its selection names from the real `_ai` and the workspace into `fixtures/`, scrubbed, and writes the manifest `fixtures/snapshot.json`. |
| `drivers/selftest/` | The drivers' own test data: case tables, valid and invalid, with the validation errors each must produce, and a small fixture set. Both drivers run it, so they agree on the format. |

`<model>` is `bkom`, `wsom`, `fom` or `pom`; `<concept>` is the concept's name in the definition, in `snake_case`.

## The case-table format

A case table is a JSON file `cases/<concept>_cases.json`, one per concept:

```json
{
  "formatVersion": 1,
  "model": "pom",
  "concept": "todo",
  "cases": [
    { "id": "todo-read-1", "op": "read", "fixture": "pom/todo/plain.todo.yaml", "expected": "pom/todo/plain.todo.yaml.json" },
    { "id": "todo-round-trip-1", "op": "roundTrip", "fixture": "pom/todo/comments.todo.yaml" },
    { "id": "todo-edit-status", "op": "edit", "fixture": "pom/todo/plain.todo.yaml",
      "edits": [{ "op": "set", "path": "/todos/0/status", "value": "completed" }],
      "expected": "pom/todo/plain.status-completed.todo.yaml" },
    { "id": "todo-reject-bad-status", "op": "reject", "fixture": "pom/todo/bad-status.todo.yaml",
      "error": { "code": "enumValue", "path": "/todos/0/status" } }
  ]
}
```

### The table

| Field | Type | Meaning |
| --- | --- | --- |
| `formatVersion` | integer | `1`. A driver refuses a version it does not know. |
| `model` | string | `bkom`, `wsom`, `fom` or `pom`. |
| `concept` | string | The concept; the same as the `<concept>` of the file name. |
| `cases` | array | The cases, run in order; may be empty. |

### A case

Every case has `id` (unique in the table), `op`, `fixture` (a path relative to `fixtures/`, using `/`) and optionally `description`. The other fields depend on `op`:

| `op` | What the driver does | Fields | Passes when |
| --- | --- | --- | --- |
| `read` | reads the fixture with the concept's reader | `expected` (required): a JSON file relative to `expected/` | the reader's JSON form equals the expected JSON |
| `roundTrip` | reads the fixture and writes it back unchanged | `expected` (optional): a file relative to `expected/` | without `expected`, the written file is byte-identical to the fixture (concepts written by document edit); with it, the written file equals the expected canonical form (plain-rewrite concepts: queue entries, settings, chat variables) |
| `edit` | reads the fixture, applies `edits` in order, writes | `edits` (required, non-empty), `expected` (required): a file relative to `expected/` | the written file is byte-identical to the expected file: comments, key order and unknown fields kept |
| `reject` | reads the fixture, which is invalid | `error` (required): `{code, path}`; no `expected` | the reader refuses it with that error code at that field path, the same in every language |

An **edit** is `{op, path, value?}`: `op` is `set` (`value` required), `remove`, `append` (`value` required, `path` names a list), or an operation the concept defines (for todos: `addNote`, `addBlockedBy`, `moveProcess`, `archive`, `delete`); `path` is a JSON Pointer (RFC 6901) into the record's JSON form (`""` the whole record, otherwise starting with `/`). A **reject** error's `path` is a JSON Pointer in the same form.

The **todo edits** (`cases/todo_cases.json`): `set`, `remove` and `append` on a todo's key (`/todos/<i>/<key>`) or a file key (`/<key>`); `addNote` at `/todos/<i>` with `value` `{date, text}` (a paragraph `<date>: <text>` appended to the notes); `addBlockedBy` with `value` an id (appended to `blocked_by` unless it is there); `moveProcess` with `value` `{process, position}` (that process entry's position replaced); `archive` and `delete` with `value` `{date, fileName, write}`: the todo moves to the `-archived` / `-deleted` sibling of `fileName` (new, dated `date` in UTC), and the case compares the file `write` names: `source` (default, the file afterwards), `sibling` or `journal` (the quest's decisions journal an archived todo with decisions is recorded in). The todo cases read the snapshot of every todo file kind and the hand-written edge and reject files; the TypeScript driver runs every one of them through `tom_aiom_ts_api`, its writes byte for byte against the same expected files.

The **todos across quests** (`cases/todo_quest_tree_cases.json`, concept `todo_quest_tree`): a fixture describes a tree of todo files as JSON (`files`: each root-relative path with its text; `lookups`: the quests and ids to look up), built in a temporary folder. **read** answers each lookup's `found` (the entry the id addresses from the quest: its own id, or `<quest>/<id>` of another quest; `{quest, id, file, ref}`) and `record` (the record it stands for, reference entries followed across quests and through chains; `{quest, id, file}`), null when there is none; **edit** takes `update` with `value` `{quest, id, changes}` (the record the id stands for written, the `blocking` sync run, so a `blocked_by` naming a reference entry puts the `blocking` on its record) and compares the whole tree written as `{"files": {...}}`, sorted, two-space JSON. The TypeScript driver runs them through `tom_aiom_ts_api` (`findQuestTodo`, `resolveQuestTodo`, `updateQuestTodo`), the Dart driver through the Dart POM (`Pom.findTodo`, `Pom.resolveTodo`, `Pom.updateQuestTodo`).

The **record edits** (the POM records and process definitions written by document edit, and the running-state configuration written by document edit under its lock: `quest_config`, `quest_host_config`, `release_todo_run`, `partner_placements`, `quest_record`, `process`, `flow_facet`, `role_type`, `role`, `aspect_guideline`, `aspect_guideline_section`, `package_types`, `workspace_aspects`, `quest_document_header`, `quest_short_description`): `set`, `remove` and `append` at any path of the record's JSON form (`""` the whole record); the written file differs from the fixture only where the edit reaches. The TypeScript driver runs them through `tom_aiom_ts_api`'s `records`, `processes` and `config` modules, the Dart driver through the Dart POM (tom_aibuild_base's `pom.dart`: `readRecordText`, `editYamlDocument`, `editDocumentHeader`, `editShortDescription`), both against the same expected files (the lock protocol is tested by the modules' unit tests, not by the cases).

The **queue and machine-local edits**: `queue_entry`, `queue_settings`, `queue_inbox`, `session`, `chat_variables`, `chat_variables_run`, `prompt_panel`, `chat_variables_panel`, `timed_requests` and `window_state` take `set`, `remove` and `append`, and the file is rewritten whole as the `queue`, `sessions` and `chatVariables` modules write it (an entry with its schema line, YAML 120 wide; a session and the window state as two-space JSON; the keys in the order the caller has them); the lock, the revision stamp and the inbox's claim are tested by the module's unit tests. The **journal and store edits**: `host_trail`, `qa_journal` and `memory_candidates` take only `append` at `/entries` (a candidate merged in newest first); `memory_curated` takes `set` of a section's body (`/sections/<n>/body`, replaced where it stands); `review_record` takes `set`, `remove` and `append` and is rewritten whole; `host_trail` and `qa_journal` append (the entry's block added at the end of the file as the append-only writer adds it); `qa_trail` and the Needs-attention files (`attention_item`, `attention_answer`, `attention_seen`) take `set`, `remove` and `append`, and the file is rewritten whole as their writers rewrite it (a trail record in its key order with its schema line kept, a store file as two-space JSON). The TypeScript driver runs them through `tom_aiom_ts_api`'s `journals` and `attention` modules, the Dart driver through the Dart POM (`formatHostTrailEntry`, `formatQaJournalEntry`, `withMemorySection`, `withMemoryCandidates`, `renderReviewRecord`, `renderQaTrail`, `editJsonValue` with `mergeYamlDocument` or `renderRunningState`), both against the same expected files (one writer per host and the store folder are tested by the modules' unit tests).

### Validation

Before running, a driver validates every table. The error codes are the same in every driver (the self-test holds them to it):

| Code | When |
| --- | --- |
| `tableNotObject` | the file is no JSON object (or no JSON) |
| `formatVersion` | `formatVersion` is missing or not `1` |
| `modelUnknown` | `model` is not one of the four models |
| `conceptMismatch` | `concept` is missing or differs from the file name's `<concept>` |
| `casesMissing` | `cases` is missing or not a list |
| `caseNotObject` | a case is not an object |
| `caseIdMissing` | a case has no `id` string |
| `caseIdDuplicate` | two cases share an `id` |
| `opUnknown` | `op` is not `read`, `roundTrip`, `edit` or `reject` |
| `fixtureMissing` | `fixture` is missing or not a relative `/` path |
| `expectedMissing` | `read` or `edit` without `expected` |
| `expectedForbidden` | `reject` with `expected` |
| `editsMissing` | `edit` without a non-empty `edits` list |
| `editInvalid` | an edit without `op`, or `set` / `append` without `value` |
| `errorMissing` | `reject` without `error.code` |
| `pathInvalid` | an edit's or an error's `path` is no JSON Pointer |
| `fixtureNotFound` | the fixture file does not exist |
| `expectedNotFound` | the expected file does not exist |

### The report

Each driver runs every case of every valid table and reports one line per case: `{table, case, op, result, detail}`, `result` being `pass`, `fail` or `skipped`. A case is `skipped` (`detail`: `noImplementation`) while its concept has no reader in that language yet, or its implementation does not run that operation yet. A run fails when a table is invalid or a case fails; skipped cases do not fail it.

## Running

| Driver | Command (in the driver's folder) |
| --- | --- |
| Dart | `dart pub get`, then `testkit :test` |
| TypeScript | `npm install`, then `npm test` |

The fixtures are copied from the real `_ai` and scrubbed by [`aiomscrub`](tool/README.md), and refreshed at every per-phase merge from `main`; the expected files are then regenerated from the reference (for todos: `tom_todo_model`) and their diff reviewed like code.
