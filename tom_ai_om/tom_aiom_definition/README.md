# tom_aiom_definition

The model definition of the Tom AI Object Models: annotated Dart classes in the vocabulary of `tom_om_generator_base` (a dev dependency, decision DP-part-definition-1), one folder per model under `lib/src/` with the model's root class (`@ObjectModel`, format major 16) and its concepts, and one library per model exporting it — `bkom.dart` (buildkit's configuration), `wsom.dart` (the Tom root, workspace folders, repositories, AI workspaces), `fom.dart` (the fleet), `pom.dart` (everything in `_ai`) — describing each concept's file, fields, openness, relations, write discipline, language targets and schema identity. A class's doc comment becomes the generated schema's `description` and the generated classes' doc comments.

- **Read by the generator, never imported at run time.** No package depends on it except as a dev dependency (a test holds every `pubspec.yaml` of `tom_ai_om` to it); code depends on the generated `tom_aiom_dart` or `tom_aiom_ts`.
- **This is where a model changes.** The outputs (`tom_aiom_dart`, `tom_aiom_ts`, `schemas/`) are generated from it and never edited by hand: change the definition and run `aiomgen generate`.
- **The todo record** is described here for TypeScript and the schema only; no Dart todo classes are generated (the Dart side keeps `tom_todo_model`).

Defined so far: the FOM's fleet file (`lib/src/fom/fleet.dart`, the pilot) and the POM's todo record with its file (`lib/src/pom/todo.dart`): every field of the hand-kept `_ai/schemas/yaml/todo.schema.json`, its rules (the id form by item type, `ref` refused on a record), the pointer entries beside the records, and the nine todo file kinds as named locations sharing the record — `own`, `topic`, `archived`, `deleted`, `suggested`, `session` (machine-local), `candidates`, `issueItems` and `workspace` (`workspace.todo.yaml` at a workspace folder's root). What the vocabulary cannot state yet is allowed in the schema comparison with its reason. `lib/json_value.dart` holds `JsonValue`, the type of a field that takes any JSON value (opaque to the generator).

## Checks

`dart analyze` and `testkit :test` in this folder.
