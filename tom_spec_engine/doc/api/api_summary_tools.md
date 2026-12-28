# TomSpecs Engine API Reference: Tools Module

The tool family this package adds to the scripting plane — `mem_*` — and its
typed result values. Every result carries `toJson()`, so one class serves an
in-process caller and an MCP transport alike. The `script_*`, `doc_*` and
`file_*` tools are `tom_spec_engine_scripting`'s; see its
[tools summary](../../../tom_spec_engine_scripting/doc/api/api_summary_tools.md).

For task-oriented guidance see [tools.md](../tools.md). For what the tools are
*for*, see
[`llm_and_d4rt_tools.md`](../../../tom_specs_model/doc/llm_and_d4rt_tools.md) §8.

## Table of Contents

- [Overview](#overview)
- [Class Hierarchy](#class-hierarchy)
- [Classes](#classes)
  - [MemRecallHit](#memrecallhit)
  - [MemRecallResult](#memrecallresult)
  - [MemRefreshResult](#memrefreshresult)
  - [MemoryTools](#memorytools)
- [Enums](#enums)
  - [MemRecallMode](#memrecallmode)

## Overview

The module declares **4 classes** and **1 enum** across 1 source file(s).

| Source file | Holds |
| --- | --- |
| `memory_tools.dart` | `mem_*` — recall and refresh — `MemRecallHit`, `MemRecallResult`, `MemRefreshResult`, `MemoryTools`, `MemRecallMode` |

## Class Hierarchy

```text
Object
├── MemRecallHit
├── MemRecallResult
├── MemRefreshResult
└── MemoryTools
```

## Classes

### MemRecallHit

One `mem_recall` hit projected to JSON.

#### Constructors

```dart
const MemRecallHit({
  required this.path,
  required this.score,
  required this.modes,
  this.kind,
  this.headline,
});
```

#### Properties

| Property | Type | Description |
| --- | --- | --- |
| `path` | `String` | The recalled section's path. |
| `score` | `double` | The fused Reciprocal-Rank-Fusion score (higher = more relevant). |
| `modes` | `List<String>` | The retrieval modes that surfaced this section. |
| `kind` | `String?` | The node kind (`null` when known only from the vector tier). |
| `headline` | `String?` | The doc-comment / label headline (`null` when unknown). |

#### Methods

| Method | Return Type | Description |
| --- | --- | --- |
| `toJson()` | `Map<String, Object?>` | A compact JSON view for the MCP tool result. |

### MemRecallResult

The `mem_recall` result: the ranked hits and whether the recall degraded to tier 1 (the vector tier was cold).

#### Constructors

```dart
const MemRecallResult({required this.hits, required this.degraded});
```

#### Properties

| Property | Type | Description |
| --- | --- | --- |
| `hits` | `List<MemRecallHit>` | The ranked hits, best first. |
| `degraded` | `bool` | Whether the recall ran in degraded (tier-1-only) mode. |

#### Methods

| Method | Return Type | Description |
| --- | --- | --- |
| `toJson()` | `Map<String, Object?>` | A compact JSON view for the MCP tool result. |

### MemRefreshResult

The `mem_refresh` result: what the manual re-index did.

#### Constructors

```dart
const MemRefreshResult({
  required this.refreshed,
  this.embedded = 0,
  this.unchanged = 0,
  this.edges = 0,
  this.removed = 0,
});
```

#### Properties

| Property | Type | Description |
| --- | --- | --- |
| `refreshed` | `bool` | Whether a refresh actually ran (a callback was bound). |
| `embedded` | `int` | Sections re-embedded (content actually changed). |
| `unchanged` | `int` | Sections skipped because their content hash was unchanged. |
| `edges` | `int` | Edges (re-)linked for the touched sections. |
| `removed` | `int` | Sections forgotten (removed from memory). |

#### Methods

| Method | Return Type | Description |
| --- | --- | --- |
| `toJson()` | `Map<String, Object?>` | A compact JSON view for the MCP tool result. |

### MemoryTools

Recalls from, and refreshes, a document's memory under the `llm_and_d4rt_tools.md` §8.2 `mem_*` tools.

#### Constructors

```dart
MemoryTools({required this.recall, this.onRefresh});
```

#### Properties

| Property | Type | Description |
| --- | --- | --- |
| `recall` | `SpecRecall` | The fused two-tier recall (`llm_and_d4rt_tools.md` §9). |
| `onRefresh` | `MemRefreshFn?` | The manual re-index callback, or `null` when none is bound. |

#### Methods

| Method | Return Type | Description |
| --- | --- | --- |
| `recallQuery(String query, {MemRecallMode mode = MemRecallMode.fused, int k = 10})` | `Future<MemRecallResult>` | `mem_recall` — recalls the sections most relevant to [query]; for a [mode] other than `fused` the fused hits are filtered to those that mode surfaced, from an enlarged internal candidate set so the result still reaches [k] where possible. |
| `refresh()` | `Future<MemRefreshResult>` | `mem_refresh` — runs the bound re-index callback, or reports `refreshed: false` when none is bound. |

## Enums

### MemRecallMode

Which retrieval mode `mem_recall` restricts its hits to.

| Value | Meaning |
| --- | --- |
| `fused` | The full fused recall (lexical + symbolic + vector + GraphWalk). |
| `lexical` | Only hits the tier-1 BM25 lexical mode surfaced. |
| `symbolic` | Only hits the tier-1 structural facet ("symbolic") mode surfaced. |
| `vector` | Only hits the tier-2 vector mode surfaced. |
