# tom_aiom_conformance_driver (Dart)

The Dart driver of the conformance suite: reads every case table in [`../../cases/`](../../cases/README.md), validates it against the format the [suite's README](../../README.md#the-case-table-format) defines, runs every case against the Dart side's concept implementations and reports one JSON line per case. Its tests also run the shared [self-test](../selftest/README.md), so it agrees with the TypeScript driver on the format and the error codes.

Hand-written; it reads the fixtures and expected files, which are never edited by hand to make a driver pass.

## Concepts

| Concept | Implementation |
| --- | --- |
| `fleet` | read with the generated `FleetFile` of `tom_aiom_dart`; its writer comes with tom_aibuild_base's FOM, so only read and reject cases run |
| `todo` | the published `tom_todo_model` (`lib/src/concepts/todo.dart`), the reference of the todo cases: `TomTodoFile` reads and writes (every edit a splice into the file's text), `tomPlanTodoRelocation` archives and deletes; a reject's code comes from the refused field's rule in the generated todo schema |

## Writing the expected files

`dart run bin/write_expected.dart [--concept <name>]` writes the expected files of the cases from the implementations above: a `read` case's JSON form (keys sorted, two-space indent), an `edit` case's written file, a `roundTrip` case's file when it names one. For the todo concept this is today's behaviour from `tom_todo_model` (DP-part-generated-models-3). Run it when a case is added or the snapshot is refreshed, and review the diff of `expected/` like code: a difference from what a todo file should read is decided, not accepted.

## Running

`dart pub get`, then `testkit :test` (or `dart test`) in this folder.
