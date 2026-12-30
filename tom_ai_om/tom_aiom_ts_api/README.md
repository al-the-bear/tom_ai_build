# tom_aiom_ts_api

The TypeScript API of the Tom AI Object Models: the hand-written readers and writers of the workspace's files, on the generated model `tom_aiom_ts` (`file:../tom_aiom_ts`). The extension and later the Tom AI Runtime use it; it tells its user whether it can work with a workspace (the major version it finds against the one it supports), and never migrates a format (the migrator does).

This package is hand-written; the model it builds on is generated and never edited by hand (`tom_aiom_ts`, written by `aiomgen`).

Version `0.1.0`, private: vendored into the extension (`vendor/tom_aiom/`), never published to an npm registry. Synchronous (decision DP-part-ts-api-1).

## Modules

Each is exported from the package root and from its own entry point.

| Entry point | Holds |
| --- | --- |
| `tom_aiom_ts_api/context` | `PomContext`: the Tom root, the `_ai` folder (resolved through links once), the host name and the attention folder, all passed in by the host (`createPomContext`); the API reads no environment variable, setting or global. `checkFormat`: the format major of `_ai/format-version.yaml` against the one supported (`SUPPORTED_FORMAT_MAJOR`, `canWorkWith`), with the reason when it cannot work |
| `tom_aiom_ts_api/todos` | Reading todos: `parseTodoFile` (a file's text), `readTodoFile`, `readQuestTodos` (a quest's live files; `siblings` and `kinds` widen or narrow it), `readAllTodos`, `readArchivedTodos`, `readDeletedTodos`, `readSuggestedTodos`, `readCandidates`, `readIssueItems`, `readSessionTodos` (this host's sessions), `readWorkspaceTodos`; `todoFileNameOf` (kind, sibling, quest, product of a file name); `TodoCorpus` with `find(quest, id)`, `lookup('<quest>/<id>')` and `resolve` (a reference entry to its record, through chains) |

A reader never throws on a malformed file: it returns the file with its problems (`path`, 1-based `line`, `code`, JSON Pointer `pointer`, `severity`). As in `tom_todo_model`, a todo the model cannot read (a missing id, a value of the wrong type, a status or priority it does not know) is an error and comes without a record; a value that breaks only a rule of the definition (an id pattern) is a warning beside the read record; keys the definition does not know are kept in the entry's `extra`; a `null` is no value.

## Checks

`npm install`, then `npm test` (builds `tom_aiom_ts` first, compiles with `tsc`, runs `dist/tests/*.test.js` with `node --test`).
