# tom_aiom_dart

The generated Dart model of the Tom AI Object Models: one library per model (`bkom.dart`, `wsom.dart`, `fom.dart`, `pom.dart`) with the typed classes (alternatives as sealed class families, maps as `Map<String, T>`), their validation (conditional rules, constants and bounds included), `fromJson` / `toJson`, the file-location helpers (`storage`, `locations`, `locate`) and the relation, write-discipline and media-type metadata as constants. It has no file I/O (the readers and writers are hand-written in tom_aibuild_base) and no todo classes (the Dart side keeps `tom_todo_model`).

**Generated, never edited by hand.** `aiomgen generate` writes this package as a whole from `tom_aiom_definition`; `aiomgen generate --check` fails when it is stale or edited.

Version `0.1.0`, not published while the branch `ai_build_api_migration` runs; consumers (tom_aibuild_base, `tom_build_kit_base`) reach it through a path dependency recorded in [`MIGRATION_PATH_DEPS.md`](../../MIGRATION_PATH_DEPS.md). No concept is generated yet.

## Checks

`dart analyze` and `testkit :test` in this folder.
