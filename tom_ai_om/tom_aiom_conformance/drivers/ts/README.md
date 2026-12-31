# tom_aiom_conformance_driver (TypeScript)

The TypeScript driver of the conformance suite: reads every case table in [`../../cases/`](../../cases/README.md), validates it against the format the [suite's README](../../README.md#the-case-table-format) defines, runs every case against the TypeScript side's concept implementations and reports one JSON line per case. Its tests also run the shared [self-test](../selftest/README.md), so it agrees with the Dart driver on the format and the error codes.

Hand-written; it reads the fixtures and expected files, which are never edited by hand to make a driver pass.

## Concepts

| Concept | Implementation |
| --- | --- |
| `fleet` | read with the generated `FleetFile` of `tom_aiom_ts`; only read and reject cases run |
| `quest_record`, `process`, `flow_facet`, `role_type`, `role`, `aspect_guideline` | read with the generated classes of `tom_aiom_ts` (`src/concepts/records.ts`); a record is edited in place, so one read and written without an edit is its text byte for byte (the round-trip cases); edits come with tom_aiom_ts_api's record writers |
| `quest_document_header`, `quest_short_description` | the Markdown header parsed (the DocSpec line and the first level-1 heading outside a fence with its anchor; a short description's title with the quest id, first paragraph, `**Repositories:**` and `**State:**` lines) and read with the generated `QuestDocumentHeader` / `QuestShortDescription` |
| `quest_config`, `quest_host_config`, `legacy_process_state`, `release_todo_run`, `partner_placements`, `queue_entry`, `queue_settings`, `queue_inbox`, `session`, `chat_variables`, `chat_variables_run`, `prompt_panel`, `chat_variables_panel`, `timed_requests`, `window_state` | the POM runtime state, read with the generated classes of `tom_aiom_ts` (`src/concepts/records.ts`; a JSON file read as YAML); an unchanged record is not rewritten, so a round trip is the file byte for byte |
| `qa_trail`, `attention_item`, `attention_answer`, `attention_seen`, `lease_table` | read with the generated classes of `tom_aiom_ts` (`src/concepts/records.ts`) |
| `tom_root`, `repos`, `ai_workspace`, `build_artefacts`, `buildkit`, `buildkit_master`, `buildkit_model`, `buildkit_projects`, `run_record`, `package_types`, `workspace_aspects`, `aspect_guideline_section` | the WSOM, the FOM's build artefacts, buildkit's configuration files and output documents and the aspect files, read with the generated classes of `tom_aiom_ts` (`src/concepts/records.ts`) |
| `host_trail`, `qa_journal`, `memory_curated`, `memory_candidates`, `review_record` | the Markdown journals (`src/concepts/journals.ts`): each file parsed by its entry grammar, strictly (a line the grammar does not allow is refused, `parse`), each entry read and checked with its generated class; an unchanged file is not rewritten |
| `todo` | `tom_aiom_ts_api` (`file:../../../tom_aiom_ts_api`): `parseTodoFile` reads, the text splice `TodoText` and `planTodoRelocation` write; every case runs, the edits byte for byte against the expected files from `tom_todo_model` |
| `todo_corpus_walk` | `tom_aiom_ts_api`'s `corpusFiles` (`src/concepts/corpusWalk.ts`): the fixture's tree is built in a temporary folder and walked; the file list must be the Dart side's |

An implementation that does not run an operation yet says so (`supports(op)`); its cases of that operation are reported skipped (`noImplementation`), never failed.

## Running

`npm install`, then `npm test` in this folder.
