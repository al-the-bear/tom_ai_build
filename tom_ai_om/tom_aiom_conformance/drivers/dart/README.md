# tom_aiom_conformance_driver (Dart)

The Dart driver of the conformance suite: reads every case table in [`../../cases/`](../../cases/README.md), validates it against the format the [suite's README](../../README.md#the-case-table-format) defines, runs every case against the Dart side's concept implementations and reports one JSON line per case. Its tests also run the shared [self-test](../selftest/README.md), so it agrees with the TypeScript driver on the format and the error codes.

Hand-written; it reads the fixtures and expected files, which are never edited by hand to make a driver pass.

## Concepts

| Concept | Implementation |
| --- | --- |
| `fleet` | read with the generated `FleetFile` of `tom_aiom_dart`; its writer comes with tom_aibuild_base's FOM, so only read and reject cases run |
| `quest_record`, `process`, `flow_facet`, `role_type`, `role`, `aspect_guideline` | read with the generated classes of `tom_aiom_dart` (`lib/src/concepts/records.dart`); a record is edited in place, so one read and written without an edit is its text byte for byte (the round-trip cases); edits come with tom_aibuild_base's record writers |
| `quest_document_header`, `quest_short_description` | the Markdown header parsed (the DocSpec line and the first level-1 heading outside a fence with its anchor; a short description's title with the quest id, first paragraph, `**Repositories:**` and `**State:**` lines) and read with the generated `QuestDocumentHeader` / `QuestShortDescription` |
| `quest_config`, `quest_host_config`, `legacy_process_state`, `release_todo_run`, `partner_placements`, `queue_entry`, `queue_settings`, `queue_inbox`, `session`, `chat_variables`, `chat_variables_run`, `prompt_panel`, `chat_variables_panel`, `timed_requests`, `window_state` | the POM runtime state, read with the generated classes of `tom_aiom_dart` (`lib/src/concepts/records.dart`; a JSON file read as YAML); an unchanged record is not rewritten, so a round trip is the file byte for byte |
| `qa_trail`, `attention_item`, `attention_answer`, `attention_seen`, `lease_table` | read with the generated classes of `tom_aiom_dart` (`lib/src/concepts/records.dart`) |
| `tom_root`, `repos`, `ai_workspace`, `build_artefacts`, `buildkit`, `buildkit_master`, `buildkit_model`, `buildkit_projects`, `run_record`, `package_types`, `workspace_aspects`, `aspect_guideline_section` | the WSOM, the FOM's build artefacts, buildkit's configuration files and output documents and the aspect files, read with the generated classes of `tom_aiom_dart` (`lib/src/concepts/records.dart`) |
| `host_trail`, `qa_journal`, `memory_curated`, `memory_candidates`, `review_record` | the Markdown journals (`lib/src/concepts/journals.dart`): each file parsed by its entry grammar, strictly (a line the grammar does not allow is refused, `parse`), each entry read and checked with its generated class; an unchanged file is not rewritten |
| `todo` | the published `tom_todo_model` (`lib/src/concepts/todo.dart`), the reference of the todo cases: `TomTodoFile` reads and writes (every edit a splice into the file's text), `tomPlanTodoRelocation` archives and deletes; a reject's code comes from the refused field's rule in the generated todo schema, at the list element or map entry that makes the model refuse when its rule says why (`anyPresent`, `alternative`) |
| `todo` through the Dart POM | tom_aibuild_base's `pom.dart` (`lib/src/concepts/pom_todo.dart`, `pomTodoConceptFor`): the POM's tolerant read, its edits and its relocation plan; the same cases must give the same results as through the reference (AIOMC-POM-1). tom_aibuild_base is a path dependency on the tom_basics branch until the merge |
| `todo_corpus_walk` | the Dart POM's corpus walk (`lib/src/concepts/corpus_walk.dart`, `Pom.corpusFiles`, tom_aibuild_base's one definition of the walk): the fixture's tree, a JSON object of root-relative paths and texts, is built in a temporary folder and walked; the file list must be the TypeScript side's |

## Writing the expected files

`dart run bin/write_expected.dart [--concept <name>]` writes the expected files of the cases from the implementations above: a `read` case's JSON form (keys sorted, two-space indent), an `edit` case's written file, a `roundTrip` case's file when it names one. For the todo concept this is today's behaviour from `tom_todo_model` (DP-part-generated-models-3). Run it when a case is added or the snapshot is refreshed, and review the diff of `expected/` like code: a difference from what a todo file should read is decided, not accepted.

## Running

`dart pub get`, then `testkit :test` (or `dart test`) in this folder.
