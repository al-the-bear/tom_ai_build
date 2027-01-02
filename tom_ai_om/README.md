# Tom AI Object Models (`tom_ai_om`)

The object models of the Tom workspace's files, described once and generated into every language that reads or writes them:

- **BKOM**: buildkit's project and workspace configuration (`buildkit.yaml`, `buildkit_master.yaml`).
- **WSOM**: the Tom root, workspace folders, repositories, projects and AI workspaces (`.tom/tom_root.yaml`, `repos.yaml`, `_ai/workspaces/`).
- **FOM**: the fleet: machines and build artefacts (`.tom/fleet.yaml`, `.tom/build_artefacts.yaml`).
- **POM**: everything in `_ai`: quest records, todos and their file kinds, processes, roles, aspect guidelines, the runtime state, the journals and the lease table.

The models are described as annotated Dart classes and written out by a generator: typed classes with their validation and JSON form in Dart and TypeScript, and the JSON schemas of the files. The todo record is the one exception in Dart: it is described here, so its TypeScript classes and its schema are generated, but the Dart side keeps `tom_todo_model` and no Dart todo classes are generated.

## Layout

| Folder | What it is | Written by |
| --- | --- | --- |
| [`tom_aiom_definition/`](tom_aiom_definition/README.md) | The model definition: annotated Dart classes, one library per model (`bkom.dart`, `wsom.dart`, `fom.dart`, `pom.dart`). Read by the generator, never imported at run time. | hand |
| [`tom_aiom_generator/`](tom_aiom_generator/README.md) | The generator (`aiomgen`): writes every output below from the definition; `--check` fails when a committed output is stale. | hand |
| [`tom_aiom_dart/`](tom_aiom_dart/README.md) | The generated Dart model: classes, validation, JSON form, file locations, relation and write-discipline metadata. No file I/O, no todo classes. | generator |
| [`tom_aiom_ts/`](tom_aiom_ts/README.md) | The generated TypeScript model, the todo record included. No file I/O. | generator |
| [`tom_aiom_ts_api/`](tom_aiom_ts_api/README.md) | The TypeScript API on `tom_aiom_ts`: the hand-written readers and writers the extension and the Tom AI Runtime use. | hand |
| [`schemas/`](schemas/README.md) | The generated JSON schemas of the files, each with the `$id` and version of the hand-kept schema it replaces at the merge. | generator |
| [`tom_ai_migrator/`](tom_ai_migrator/README.md) | The migrator (`tommigrator`): finds the format major of a workspace's `_ai` and workspace files and rewrites them in the latest; the only package that depends on a released major's frozen model. Released to `tom_binaries`. | hand |
| [`tom_aiom_conformance/`](tom_aiom_conformance/README.md) | The conformance suite: fixtures, expected results, case tables, one driver per language, and the schema comparison test (generated against hand-kept schemas). | hand (fixtures by a scrub script) |

## Rules

- **Generated outputs are never edited by hand.** `tom_aiom_dart/`, `tom_aiom_ts/` and `schemas/` are rewritten as a whole on every generator run; a change goes into `tom_aiom_definition/` (or the generator) and the outputs are generated again. They are committed, so path dependencies and vendoring work without running the generator first.
- **Versions:** the packages start at `0.1.0` and are not published while the branch `ai_build_api_migration` runs; the TypeScript packages are private and reach the extension by vendoring, never through an npm registry.
- **Format majors:** every model carries the format major of the files it describes (16 is the first generated major). Within a major only additions are allowed, and `aiomgen` refuses a breaking change without the next major. A released major's generated packages are frozen as `<package>_v<major>` (the Dart model of major 16 as `tom_aiom_dart_v16`) and only `tom_ai_migrator` depends on them; every other consumer uses the latest model and only asks whether it can work with the workspace. The procedure for a new major: [`tom_ai_migrator/README.md`](tom_ai_migrator/README.md).
- **Path dependencies** into another `@api_migration` worktree are recorded in the worktree's [`MIGRATION_PATH_DEPS.md`](../MIGRATION_PATH_DEPS.md).

## Checks

| Package | Checks |
| --- | --- |
| Dart packages | `dart analyze`, `testkit :test` in the package |
| TypeScript packages | `npm install`, then `npm test` (compiles with `tsc`, runs the tests with `node --test`) |
