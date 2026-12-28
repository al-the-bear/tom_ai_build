# TomSpecs Engine API Reference: Scope Module

The scopes this package adds to the scripting plane: the `memory` base scope
and the SOM bridged library the `spec` scope registers. The scope model
itself — the `SpecController` port, the `spec` and `files` scopes and the
registry — is `tom_spec_engine_scripting`'s; see its
[scope summary](../../../tom_spec_engine_scripting/doc/api/api_summary_scope.md).

For task-oriented guidance see [scripting.md](../scripting.md). For what each
scope *is*, see
[`llm_and_d4rt_tools.md`](../../../tom_specs_model/doc/llm_and_d4rt_tools.md)
§4 and §9.

## Table of Contents

- [Overview](#overview)
- [Classes](#classes)
  - [MemoryApi](#memoryapi)
  - [SomV0Bridge](#somv0bridge)
  - [TomSomBridge](#tomsombridge)
- [Global Functions and Constants](#global-functions-and-constants)

## Overview

The module declares **1 class** across 3 source file(s); the scope's SOM
library registers the **2 generated bridge classes** below.

| Source file | Holds |
| --- | --- |
| `memory_scope.dart` | The `memory` base scope — *(no public types)* |
| `memory_api.dart` | The memory global — `MemoryApi` |
| `som_library.dart` | The SOM bridged library — *(no public types)* |
| `bridges/som_v0_bridges.b.dart` | The generated D4rt bridges of the typed `tom_som_dart_v0` facade — `SomV0Bridge` |
| `dartscript.b.dart` | The generated bridge registration of the package — `TomSomBridge` |

## Classes

### MemoryApi

The script-facing recall facade: every call delegates to the bound [SpecRecall].

#### Constructors

```dart
const MemoryApi(this.recall);
```

#### Properties

| Property | Type | Description |
| --- | --- | --- |
| `recall` | `SpecRecall` | The fused two-tier recall every query routes through. |

#### Methods

| Method | Return Type | Description |
| --- | --- | --- |
| `recallHits(String query, {int k = 10, Map<Object?, Object?>? options})` | `Future<List<Map<String, Object?>>>` | Recalls up to [k] sections relevant to [query] as JSON-friendly hit maps (`path`, `score`, `modes`, `kind`, `headline`); [options] tunes the fused recall (see `specRecallQueryFromArgs`), and `options['k']` overrides [k]. A script calls it as `memory.recall(...)`. |
| `recallPaths(String query, {int k = 10, Map<Object?, Object?>? options})` | `Future<List<String>>` | Recalls up to [k] sections relevant to [query] and returns their section-id paths, best first; [options] as for `recallHits`. |

### SomV0Bridge

The generated D4rt bridge class of the typed `tom_som_dart_v0` facade (generated
by `tom_d4rt_generator`; never edited by hand). Its static members describe and
register every bridged class, enum and global of the facade.

#### Static Methods

| Method | Return Type | Description |
| --- | --- | --- |
| `bridgeClasses()` | `List<BridgedClass>` | Every bridge class definition, built eagerly (diagnostics; registration is lazy). |
| `bridgeClassThunks()` | `Map<String, BridgedClass Function()>` | Deferred factory thunks keyed by class name, each building one class's `BridgedClass` on demand. |
| `bridgeClassTypes()` | `Map<String, Type>` | The native types keyed by class name, parallel to `bridgeClassThunks`. |
| `classSourceUris()` | `Map<String, String>` | Each class's canonical source URI, for de-duplication across barrels. |
| `classSupertypes()` | `Map<String, List<String>>` | Each class's transitive native supertype names, so interpreted subclasses pass subtype checks against bridged ancestors. |
| `classAliases()` | `Map<String, String>` | Type alias names mapped to their target class names. |
| `functionTypedefs()` | `List<String>` | The function typedef names declared in the bridged libraries. |
| `functionTypedefArity()` | `Map<String, ({int required, int max})>` | The positional arity of each function typedef. |
| `bridgedEnums()` | `List<BridgedEnumDefinition>` | Every bridged enum definition. |
| `enumSourceUris()` | `Map<String, String>` | Each enum's canonical source URI. |
| `bridgedExtensions()` | `List<BridgedExtensionDefinition>` | Every bridged extension definition. |
| `extensionSourceUris()` | `Map<String, String>` | Each extension's canonical source URI. |
| `bridgeReExports()` | `List<({String source, String target, Set<String>? show, Set<String>? hide})>` | The library re-exports of the bridged source libraries, one tuple per `export` directive. |
| `registerBridges(D4rt interpreter, String importPath, {bool onlyOwnPackage = false})` | `void` | Registers the bridges on [interpreter] under [importPath]; with [onlyOwnPackage] only the declarations of [importPath]'s own package. |
| `registerGlobalVariables(D4rt interpreter, String importPath, {bool Function(String? sourceUri)? include})` | `void` | Registers the global variables, throwing one exception that lists every failed registration. |
| `globalFunctions()` | `Map<String, NativeFunctionImpl>` | The global functions' native implementations by name. |
| `globalFunctionSourceUris()` | `Map<String, String>` | Each global function's canonical source URI. |
| `globalFunctionSignatures()` | `Map<String, String>` | Each global function's display signature. |
| `sourceLibraries()` | `List<String>` | The canonical source library URIs of everything bridged. |
| `getImportBlock()` | `String` | The import statement D4rt scripts need for the bridged classes. |
| `subPackageBarrels()` | `List<String>` | The sub-package barrel URIs reached through re-exports, registered separately. |

#### Static Properties

| Property | Type | Description |
| --- | --- | --- |
| `enumNames` | `List<String> get` | The bridged enum names. |

### TomSomBridge

The generated, combined bridge registration of the package — what
`somBridgedLibrary` registers beside the runtime's `TomSomRuntimeBridge`.

#### Static Methods

| Method | Return Type | Description |
| --- | --- | --- |
| `register([D4rt? interpreter])` | `void` | Registers the `SomV0Bridge` bridges under `package:tom_som_dart_v0/tom_som_dart_v0.dart` and its sub-package barrels, then the generic constructor factories and relaxers. |
| `getImportBlock()` | `String` | The import block of every bridged module. |

## Global Functions and Constants

### Constants

| Constant | Type | Source file | Description |
| --- | --- | --- | --- |
| `memoryScopeName` | `String` | `memory_scope.dart` | The conventional name of the `memory` base scope, `'memory'`. |
| `memoryApiLibrary` | `String` | `memory_api.dart` | The library URI a script imports for the `memory` global and the `MemoryApi` type, `'package:tom_spec_engine/memory.dart'`. |
| `memoryApiGlobalName` | `String` | `memory_api.dart` | The name of the injected recall global, `'memory'`. |
| `memoryApiLibraryName` | `String` | `memory_api.dart` | The de-duplication name of the `memory_api` bridged-library block, `'memory_api'`. |
| `somLibraryName` | `String` | `som_library.dart` | The canonical name of the `tom_som` bridged-library block, `'tom_som'`. |

### Functions

| Function | Return Type | Source file | Description |
| --- | --- | --- | --- |
| `memoryScope(SpecRecall recall, {String name = memoryScopeName})` | `ScriptScope` | `memory_scope.dart` | Builds the read-only `memory` scope: one `memory_api` block that registers the `MemoryApi` bridged class and injects a [recall]-bound instance as the `memory` global; it grants no `tom_d4rt` permission. |
| `specRecallQueryFromArgs(String text, Map<Object?, Object?>? options, {int k = 10})` | `SpecRecallQuery` | `memory_api.dart` | Builds a fused-recall query from [text], the cap [k] and the [options] knobs (`k`, `perModeK`, `rrfK`, `weights`, `diversify`, `mmrLambda`, `graphWalk`, `graphWalkDepth`, and the facets `kinds`, `className`, `sectionIdExact`, `sectionIdPrefix`, `mapsTo`, `detailedIn`, `state`); an unknown mode, kind or state throws `ArgumentError`. |
| `memoryApiBridgedClass()` | `BridgedClass` | `memory_api.dart` | The bridged class exposing `MemoryApi`'s read-only methods to a script as `recall` and `recallPaths`, each taking an optional `options` map; it declares no constructors. |
| `somBridgedLibrary()` | `BridgedLibrary` | `som_library.dart` | The reusable `tom_som` bridged-library block: registers `TomSomRuntimeBridge` (the runtime's bridges) and `TomSomBridge` (the typed v0 facade's). |

### Package Metadata

| Constant | Type | Source file | Description |
| --- | --- | --- | --- |
| `tomSpecEngineName` | `String` | `engine_meta.dart` | The human-readable engine name, `'tom_spec_engine'`, used in logs and tool banners. |
| `tomSpecEngineVersion` | `String` | `engine_meta.dart` | The semantic version of the package surface, kept in step with `pubspec.yaml`'s `version:`. |
