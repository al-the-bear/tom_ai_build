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
| `tom_aiom_ts_api/todos` (writing) | The text splice `TodoText` (decision DP-part-ts-api-3, the logic of `tom_todo_model`'s `todo_file.dart` and `yaml_lines.dart`): `withItem` rewrites only the changed keys (an inline comment kept), `withFileKey`, `withInserted`, `withoutTodo`, `withMoved`, `blockWith`; `yamlScalar`, `yamlEntry`, `yamlListItem` write the values as the workspace's tools do. The writes on files: `createTodo` (the id checked against the schema's pattern and every id of the quest, live, archived and deleted, and the committed ids the host passes), `updateTodo` (each field replaced as a whole, `null` removes; refused with `expected` when the todo changed since it was read), `archiveTodo` / `deleteTodo` (moves to the stamped `-archived` / `-deleted` sibling, an archived decision journalled in `decisions.<quest>.md`; `planTodoRelocation` gives the texts). Each write is atomic (a temporary file renamed over the file, a link written at its real path), read back to check it holds the change, and reported to the host's listener with the todo before and after and the files it changed (DP-part-ts-api-2) |
| `tom_aiom_ts_api/todos` (moves, renames, groups) | `moveTodo` (between files of a quest, the todo's text kept), `transferTodos` (to another quest's own file or a `workspace.todo.yaml`; group members along, `[moved from quest: <q>]` in the notes, links relinked: a moved todo names one that stayed `<from>/<id>`, a todo that stayed names a moved one `<to>/<id>`, other quests' `<from>/<id>` and reference entries follow), `renameTodo` (`[renamed from <old>]`, every `blocked_by` / `dependencies` / `comprised_of`, `on_done.todos`, `filed_by.todo` and reference entry follows; a committed old id keeps a cancelled stub in the `-deleted` sibling), `renameTodoPrefix` (the live group renamed through `renameTodo`, archived ones kept, the documents still naming the old prefix listed), `addGroupMember` / `removeGroupMember`, `addDecision` / `answerDecision`, `stampReminder`, and `filedBy` on `createTodo` as the host passes it |
| `tom_aiom_ts_api/todos` (`blocking`) | After every write `syncBlockingAfterWrite` recomputes the `blocking` of the todos the write can have changed, across every quest's live files, with a stat cache (`BlockingCache`); a new `blocking` goes right after `blocked_by`. The sync's files are in the write's result, which goes to the host's listener |

A reader never throws on a malformed file: it returns the file with its problems (`path`, 1-based `line`, `code`, JSON Pointer `pointer`, `severity`). As in `tom_todo_model`, a todo the model cannot read (a missing id, a value of the wrong type, a status or priority it does not know) is an error and comes without a record; a value that breaks only a rule of the definition (an id pattern) is a warning beside the read record; keys the definition does not know are kept in the entry's `extra`; a `null` is no value.

## Checks

`npm install`, then `npm test` (builds `tom_aiom_ts` first, compiles with `tsc`, runs `dist/tests/*.test.js` with `node --test`).
