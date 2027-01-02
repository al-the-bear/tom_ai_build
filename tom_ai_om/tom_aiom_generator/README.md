# tom_aiom_generator

The generator of the Tom AI Object Models, `aiomgen`, built on `tom_build_base` (the command) and `tom_om_generator_base` (the reader, the vocabulary, the JSON Schema writer, the package-tree writer and Dart formatting). It reads `tom_aiom_definition` with the object models' rules — the vocabulary's `ObjectModelRules`, each class's model being the folder of its file (`lib/src/<bkom|wsom|fom|pom>/`) — and writes:

| Output | What |
| --- | --- |
| `tom_aiom_dart/lib/<model>.dart` | one library per model: the classes of the concepts that target Dart and of the records inside them, with `fromJson` / `toJson`, `validate()`, the file location (`storage`, `locations`, `locate`), the write discipline, the relations and the derived fields as constants; no file I/O. A concept whose targets leave Dart out gets no class: the todo record (decision BP-16) |
| `tom_aiom_dart/lib/src/aiom_support.dart`, `lib/tom_aiom_dart.dart` | the types and readers every model library shares, and the package's barrel |
| `tom_aiom_ts/src/<model>.ts` | the same per model for every concept targeting TypeScript, the todo record included: classes with `fromJson` / `toJson`, `validate()`, the storage and locations, write discipline, relations and derived fields as statics; enums as string unions with their values; no file I/O. `tsc` writes the declarations (`dist/src/*.d.ts`) |
| `tom_aiom_ts/src/aiom_support.ts`, `src/index.ts` | the shared types and readers (the same error codes and JSON Pointers as the Dart side) and the barrel |
| `tom_aiom_ts/tests/generated/<model>.test.ts` | per class the JSON round trip of a full and a minimal sample, unknown fields (kept or refused), each required field, a type mismatch, the value domains and patterns; run by `npm test` |
| `schemas/<model>/<concept>.schema.json` | the JSON schema of every concept that targets `schema` and has a YAML or JSON file, or is an output document (a concept with `@SchemaIdentity` and no `@StoredIn`: the JSON a command prints, such as `buildkit :model --json`), written with the base's `JsonSchemaWriter` |
| `schemas/aiom_generated.json` | the manifest: the definition hash and the schema files |
| `schemas/format/<model>.shape.json` | the model's shape under its format major: per class whether it is open, its rules and its fields by JSON key (type, required, nullable, values, bounds, rules), and its enums' values; what the check below compares |

| Command (in this folder) | Does |
| --- | --- |
| `dart run bin/aiomgen.dart generate` | writes every output; a file already holding its content is not touched, a file the last run wrote and this one does not is removed, every other file is left alone |
| `dart run bin/aiomgen.dart generate --check` | writes nothing; fails when a committed output differs from a fresh run (stale, edited by hand, missing, or no longer written) or when the definition breaks its format major |
| `dart run bin/aiomgen.dart generate --accept-compatible` | as `generate`, and accepts the changes the format major check flags but cannot judge — a changed pattern, constant or rule — as compatible (`note` lines) and writes the new shapes; for an equivalent or widened one only, never with `--check` |

`--root` names the `tom_ai_om` folder (default: the folder above the generator). The definition is read with the analyzer: run `dart pub get` in `tom_aiom_definition` first; the TypeScript output is formatted with `tom_aiom_ts`'s prettier: run `npm install` there first (without it the run writes nothing and says so).

**The vocabulary is typed alike in both languages.** Beside the plain fields the emitters type every construct of `tom_om_generator_base`'s vocabulary the same way in Dart and TypeScript:

| Construct | Dart | TypeScript |
| --- | --- | --- |
| alternatives (`@OneOf`, `@AnyOf`) and a field's conditional choice (`@When` with `thenIs` / `elseIs`) | a sealed class family `<Owner><Field>` with one final class per alternative (`value`, `alternative`); `<Family>.fromJson` tries the alternatives in order (the choice: by its condition) and throws `alternative` when none fits | a tagged union `{ alternative, value }` and an object of the same name with `fromJson`, `toJson`, `validate` |
| union types (`@UnionOf`) | `Object`, its JSON type checked on read (`typeMismatch`) | the union of the JSON types |
| maps (`Map<String, T>`) | `Map<String, T>`, the key pattern checked by `validate()` (`keyPattern`) | `Record<string, T>` |
| constants (`@Field(constValue:)`) | `validate()` reports `const` | the same |
| bounds (`@Field(minimum:, maximum:, minLength:, maxLength:, minItems:, maxItems:, itemMinLength:, itemMaxLength:)`) | `validate()` reports `minimum`, `maximum` (a number), `minLength`, `maxLength` (a string, in Unicode code points; a list's string elements at their pointers), `minItems`, `maxItems` (a list); the generated TypeScript tests assert each bound | the same |
| enums | the enum's doc comment on the enum (`The values of <Enum>.` only for an enum the definition leaves undocumented) | the same, on the string union |
| media types (`@Field(mediaType:)`) | `mediaTypes`, by key | the same, as a static |
| conditional rules (`@When` on a concept) | `validate()` reports `ruleRequired`, `ruleAbsent`, `rulePattern`, `ruleAlternative`, `ruleRefused`, the message naming the rule; a present test with `ofType:` holds only for a value of that JSON type | the same |
| several locations (`@StoredIn` repeated) | `locations` (name, path, base, format, tracked) beside `storage`, and `locate(name, values)` | the same, as statics |
| unique lists, integer enums, refused constants, element bounds (`@Field(unique:, values: [ints], notConst:, itemMinimum:, itemMaximum:)`), map value enums (`@Field(values:)` on a `Map<String, String>`), `@Field(minProperties:)` on a map | `validate()` reports `uniqueItems` (elements compared by their JSON form), `enumValue`, `notConst`, `minimum` / `maximum` at each element, `enumValue` at each map entry, `minProperties`; the generated TypeScript tests assert each | the same |
| a string alternative's values and refused constant, a list alternative's bounds and list keywords (`Shape.string(values:, notConst:)`, `Shape.listOf(minItems:, maxItems:, unique:, notContains:, whenContains:, maxItemsWhenContains:)`) | checked when the alternative is read (a value it never holds, the most elements when it holds a value): a value no alternative fits throws `alternative` | the same |
| lists of lists (`List<List<T>>`, `@Field(itemMinItems:, itemMaxItems:)`) | `List<List<T>>`, read and written element by element; `validate()` reports `minItems` / `maxItems` at each inner list and validates the records it holds | `T[][]` |
| key rules (`@AnyPresent`, `@OnePresent`, `@DependentRequired`, `@ListBound`, `@Refuses`, `@MinProperties`) | `validate()` reports `anyPresent`, `onePresent`, `dependentRequired` (at the missing key), `minItems` (at the list), `refused` (a refused key combination that holds: each of its `KeySet.none` / `any` / `all` sets), `minProperties` | the same |
| required and possibly null (`@Field(required: true, nullable: true)`) | a nullable field the constructor requires; the key must be present (`required` when it is missing), null is kept and written back | `T \| null` |
| maps with nullable values (`Map<String, T?>`) | `Map<String, T?>`, a null value kept | `Record<string, T \| null>` |
| pattern keys (`@PatternKeys`) | the map's entries are the object's own keys matching the pattern: read beside the fixed keys, left out of the unknown-key check and of an open class's extras, written in the field's place | the same |
| map roots (`@MapRoot`) | the file is the class's one map: `fromJson` reads the whole object, `toJson` writes it | the same |

The fixture definition's `Item` and `ItemList` carry the first constructs, the `FleetVocab` / `FleetSettings` of AIOMGEN-NEW-2 and the `FleetSets` of AIOMGEN-NEW-3 (key sets, list keywords, type tests, lists of lists) the last ones; the generated code is compiled and run in both languages, and the two probes print the same lines.

**Names the generator refuses or works around:** a field named like a member the generated class declares (`storage`, `locations`, ...) is a problem; a family type `<Owner><Field>` named like a class of the definition is a problem; a field named `path` (the name of `validate`'s parameter) is reached through `this` in the Dart class.

**Compatible within a format major.** Each model's root names its format major (`@ObjectModel('pom', formatMajor: 16)`; one major for every model, the definition's rule `formatMajorTwice`). Within a major a file written under an older definition must still read: only additions are allowed — a new class, a new optional field, a new enum value, a loosened bound, a dropped rule — and a field no longer used stays declared. Before it writes, the generator compares each model's shape with the committed `schemas/format/<model>.shape.json`; a breaking change under the same major is a problem and nothing is written (`--check` fails alike):

| Breaking within a major | |
| --- | --- |
| a class, a field or an enum value removed | a type changed |
| a field required now, or a new required field | null refused now, items unique now |
| an open class closed, `mapRoot` changed | values imposed or removed |
| a lower bound added or raised, an upper bound added or lowered | a pattern or constant added or changed |
| a rule annotation added or changed (`@When`, `@OneOf`, `@OnePresent`, ...; a changed rule counts as a new one) | a lowered major |

The check cannot tell an equivalent or widened pattern, constant or rule from a tightened one: such a change is flagged, and its author, having checked that every file the old shape read still reads, runs `generate --accept-compatible`; a removal, a type, a bound, a required field or a lowered major is never accepted that way. A raised major starts a new shape; the run says which frozen package the released major needs (`note` lines). The procedure for a new major is in [`tom_ai_migrator/README.md`](../tom_ai_migrator/README.md).

**Generated outputs are never edited by hand:** a change goes into the definition or this generator, and `aiomgen generate` writes the outputs again.

**Deterministic:** no timestamps, host names or absolute paths in any output; fields in declaration order, models and classes in a fixed order, schema keys as the base writes them; the Dart output formatted by the base's pinned formatter, the TypeScript output by `tom_aiom_ts`'s pinned prettier (`devDependencies`, an exact version) with every option given and no configuration read; every output stamped with the SHA-256 of the definition's sources (`// Definition hash:` in each Dart library and `aiomDefinitionHash`, `definitionHash` in the schemas manifest; the schemas themselves carry no stamp, so they stay comparable with the hand-kept schemas they replace). A test runs the generator twice into scratch folders and compares.

## Checks

`dart analyze` and `testkit :test` in this folder. The tests read the fixture definition in `test/fixtures/sample_definition` (its package config written by the tests), compile and run the Dart model generated from it, and run the command.
