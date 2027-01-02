# tom_ai_migrator

The migrator of a workspace's `_ai` and workspace files, `tommigrator`, built on `tom_build_base`. It reads the workspace's format stamp, finds the format major its files are in, and rewrites them in the latest major of the Tom AI Object Models (`tom_ai_om`). It is released as a binary to `tom_binaries`, never to pub.dev.

Today format 16 is the only major, so the migrator has no steps and migrates nothing: a workspace in format 16 is up to date.

## Commands

| Command | Does | Exit |
| --- | --- | --- |
| `tommigrator check` | reports the format major the files are in, the latest, and what reaching it takes | 0 in the latest major; 1 otherwise (a migration pending, or one the migrator cannot do) |
| `tommigrator migrate` | applies the steps in order and stamps each major reached | 0 up to date or migrated; 1 when it cannot (nothing written) |
| `tommigrator migrate --dry-run` | lists the files each step would change, writes nothing | as `migrate` |

`--root` names the workspace's Tom root, the folder holding `_ai/` (default: the nearest at or above the current folder); `--ai` names the `_ai` folder itself. A missing workspace and unknown options exit 2.

| The workspace is in | The migrator says |
| --- | --- |
| the latest major | nothing to migrate |
| an older major from 16 on | the steps that bring it to the latest (`migrate` applies them) |
| a major older than 16, no `_ai/format-version.yaml`, or one without a version | bring it to 16 with the extension's migrations first (*@T: Migrate _ai Formats*, or `npm run migrate:ai-formats -- --apply` in a checkout of `tom_vscode_extension`) |
| a major newer than the migrator knows | install a newer `tommigrator` |

## The format stamp

`_ai/format-version.yaml` holds the format major every file the object models describe is in — the `_ai` files and the workspace files alike (`.tom/`, `buildkit.yaml`, `repos.yaml`) — and the date it was reached. The Tom AI extension writes it when its migrations bring the files to a version (`aiFormatVersion.ts`); the migrator reads it the same way and writes it byte for byte as the extension does, after each step, so a failing step leaves the files stamped with the last major reached.

## The format major scheme

- **The definition carries the format major.** Each model's root in `tom_aiom_definition` names it, `@ObjectModel('pom', formatMajor: 16)`; every model has the same one. Format 16 is the first generated major; the generated models export it (`pomFormatMajor`, `AIOM_FORMAT_MAJOR`).
- **Within a major only additions.** A new class, a new optional field, a new enum value, a loosened bound; a field no longer used stays declared, so older files still read. `aiomgen` compares each model's shape with the committed `schemas/format/<model>.shape.json` and refuses a breaking change without the next major (the table in [`tom_aiom_generator/README.md`](../tom_aiom_generator/README.md)).
- **A released major is frozen.** When the next major is started, the released major's generated Dart model is kept as `tom_aiom_dart_v<major>` and never generated again. Only the migrator depends on frozen models; every other consumer (the extension, the Tom AI Runtime, the tools) uses the latest model and only tells whether it can work with the workspace, pointing to `tommigrator migrate` when it cannot.
- **Only the migrator migrates.** A step reads the files with the frozen model of its major and writes them with the next major's model.

## The procedure for a new major

For the step from major `N` to `N + 1` (the first one: 16 to 17):

1. **Freeze major `N`** before the breaking change: copy `tom_aiom_dart/` as it is committed to `tom_ai_om/frozen/tom_aiom_dart_v<N>/`, name the package `tom_aiom_dart_v<N>` in its `pubspec.yaml` and README, and tag the commit. The frozen package is never generated again and is changed only to keep it compiling.
2. **Make the change and raise the major.** Change `tom_aiom_definition`, raise `formatMajor` to `N + 1` on all four model roots, and run `aiomgen generate`. The run writes the new shapes and names the frozen package the released major needs (`note` lines).
3. **Write the step.** A class `MigrationStep` from `N` in `lib/src/steps/`, reading with `package:tom_aiom_dart_v<N>` and writing with `package:tom_aiom_dart`. It answers the files it would change (`plan`) and rewrites them (`apply`), keeping the text as the writers keep it (document edit where the model says so). Add it to `migrationSteps` and the frozen package to the dependencies (`path: ../frozen/tom_aiom_dart_v<N>`).
4. **Test it on fixture workspaces:** a workspace in `N` with every file kind the step changes and the expected files in `N + 1`; a dry run changes nothing; the stamp names `N + 1` after the run.
5. **Let the consumers say so.** The extension's and the runtime's format check compare the workspace's stamp with the generated major and point to `tommigrator migrate` for a workspace in an older major from 16 on.
6. **Release the migrator** with the consumers that need `N + 1`: bump its version and release the binary to `tom_binaries` with the other Tom binaries.
7. **Migrate the workspaces:** `tommigrator check`, `tommigrator migrate --dry-run`, `tommigrator migrate`, then commit the changed files by path in each repository (`_ai` included).

## Checks

`dart analyze` and `testkit :test` in this folder. The tests run on the fixture workspaces in `test/fixtures/` (`ws_16`, `ws_15`, `ws_17`, `ws_missing`, `ws_unreadable`) and drive the steps' mechanics with a test step, since the migrator has none of its own yet.
