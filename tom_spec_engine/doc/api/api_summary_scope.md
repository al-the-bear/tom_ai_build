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

## Overview

The module declares **1 class** across 3 source file(s).

| Source file | Holds |
| --- | --- |
| `memory_scope.dart` | The `memory` base scope — *(no public types)* |
| `memory_api.dart` | The memory global — `MemoryApi` |
| `som_library.dart` | The SOM bridged library — *(no public types)* |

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
