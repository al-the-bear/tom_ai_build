# tom_spec_engine_scripting — the TomSpecs scripting plane

> **Cross-references.**
> [`tom_specs_model/doc/llm_and_d4rt_tools.md`](../tom_specs_model/doc/llm_and_d4rt_tools.md)
> is the authority for everything this package implements — the scope model
> (`llm_and_d4rt_tools.md` §4), the document API (`llm_and_d4rt_tools.md` §5),
> search (`llm_and_d4rt_tools.md` §6), the file facade
> (`llm_and_d4rt_tools.md` §7) and the tool surface (`llm_and_d4rt_tools.md` §8).
> This README is the catalogue of *what the package ships and how to link it*;
> that document owns *what the surface must be* and *why*.

TomSpecs scripting plane — the D4rt scopes over the live specification
document, the scope registry, search and the doc, file and script tools,
without the memory plane.

## Where this fits

`tom_spec_engine_scripting` is the part of the TomSpecs engine that runs a
sandboxed [D4rt](../../d4rt/tom_d4rt) script against the specification
document being edited, and the `doc_*`, `file_*` and `script_*` tools an agent
calls. It is a package of its own so that a host needing only that — the
TomSpecs document editor
([`tom_specs_document_editor`](../../modules_forge/tom_specs_document_editor)),
which runs on desktop, web, iOS and Android — resolves no Tom Brain package
and nothing that reaches `tom_core_agentic`. The RAG memory plane, the
`memory` scope, the `mem_*` tools and the agent substrate are
[`tom_spec_engine`](../tom_spec_engine), which depends on this package and
re-exports it; the TomSpecs editor
([`tom_specs_editor`](../../modules_forge/tom_specs_editor)) links both.

## Overview

A script never gets ambient authority: everything it can reach is a *scope* —
a named, immutable set of bridged D4rt libraries, injected globals and
permission grants — and a run is built from the scopes it is given by a
`ScopeRegistry`. This package carries two of the three base scopes:

- **`spec`** binds the live document through the `SpecController` port the
  host supplies, so a script edit shares the change log and the undo stack
  with an edit made in the editor. It carries the model and search facades.
- **`files`** bridges the audited `SpecFileFacade`: read anywhere, write only
  under `agent/scratchpad`. Raw `dcli` and `dart:io` are not bridged.

The third, **`memory`**, is `tom_spec_engine`'s. Above the scopes sit the
tools: `ScriptTools` (author, validate, run and keep a script), `DocTools`
(search, reflect, add a node) and `FileTools` (read, find, write). Each returns
a typed value with a compact `toJson`.

The D4rt library URIs a script imports keep the engine's names
(`package:tom_spec_engine/spec_api.dart`, `…/spec_model_api.dart`,
`…/spec_search_api.dart`, `…/spec_files.dart`): they name the libraries a
scope binds inside the interpreter, not this package's files, so scripts and
guidelines written against the engine run unchanged.

## Installation

`tom_spec_engine_scripting` is `publish_to: none` — it is consumed by path
from within this workspace:

```yaml
dependencies:
  tom_spec_engine_scripting:
    path: ../../ai_build/tom_spec_engine_scripting
```

## Quick start

A host supplies the `SpecController` over its document, registers the scopes
and runs a D4rt script through `ScriptTools`:

```dart
import 'package:tom_spec_engine_scripting/tom_spec_engine_scripting.dart';

Future<void> main() async {
  final registry = ScopeRegistry()..register(specScope(controller));
  final tools = ScriptTools(registry: registry, store: FileScriptStore(root));

  final run = await tools.run(
    scopes: const ['spec'],
    source: '''
      import 'package:tom_spec_engine/spec_api.dart';
      String main() => spec.content('D00.OV') ?? '(empty)';
    ''',
  );

  print(run.ok);      // true
  print(run.result);  // the section's content, read from the live document
}
```

The script's `import` is what surfaces the scope's globals: a script that does
not import `package:tom_spec_engine/spec_api.dart` fails with
`Undefined variable: spec` rather than reading a null.

## Usage

### Registering the `files` scope

```dart
final registry = ScopeRegistry()
  ..register(specScope(controller))
  ..register(filesScope(SpecFileFacade(workspaceRoot: projectRoot)));
```

With `'files'` among a run's scopes, a script reads anywhere and writes only
under `agent/scratchpad`. A `ScriptScope` is immutable once registered:
changing what a script may reach means registering a different scope.

[`tom_spec_engine`'s scripting.md](../tom_spec_engine/doc/scripting.md) walks
through a run step by step, and
[its tools.md](../tom_spec_engine/doc/tools.md) through the tool families.

## Architecture

```text
host (editor, test, CLI)
  │ supplies SpecController, SpecFileFacade
  ▼
ScopeRegistry ── spec scope ─── SpecApi / SpecModelApi / SpecSearchApi
  │          └── files scope ── SpecFileFacade
  ▼
RunEnvironment ──► D4rt interpreter
  ▲
ScriptTools · DocTools · FileTools  (typed results, toJson)
```

| Type | Responsibility |
| --- | --- |
| `SpecController` | The port onto the live document a host implements |
| `ScriptScope` / `ScopeRegistry` / `RunEnvironment` | The scope model and the environment a run is built from |
| `SpecApi` / `SpecModelApi` / `SpecSearchApi` | The `spec` scope's globals: edit, reflect, search |
| `SpecFileFacade` | The audited file surface the `files` scope bridges |
| `ScriptTools` / `FileScriptStore` | `script_*`: author, validate, run, keep |
| `DocTools` | `doc_*`: search, reflect, add a node |
| `FileTools` | `file_*`: read, find, write |

## Ecosystem

```text
tom_d4rt   tom_som_dart_runtime
     └──────┬──────┘
 tom_spec_engine_scripting ◄── tom_specs_document_editor
            ▲
     tom_spec_engine (memory plane, agent substrate)
            ▲
     tom_specs_editor
```

## Further documentation

**TomSpecs subject matter** — the authorities this package implements:

| Document | Authority for |
| --- | --- |
| [llm_and_d4rt_tools.md](../tom_specs_model/doc/llm_and_d4rt_tools.md) | What the scopes, the document API, search, the file facade and the tools must be |
| [llm_guidelines_specification.md](../tom_specs_model/doc/llm_guidelines_specification.md) | What an agent is told about writing a script, including the library each scope binds |
| [tom_specs_editor_specification.md](../tom_specs_model/doc/tom_specs_editor_specification.md) | The editors that link this package |
| [index.md](../tom_specs_model/doc/index.md) | The catalogue of the whole subject-matter tier |

**This package** — its own documentation:

| Guide | Covers |
| --- | --- |
| [doc/index.md](doc/index.md) | The catalogue of this package's documentation |
| [doc/api/api_summary_index.md](doc/api/api_summary_index.md) | The API summaries |

**Siblings** — packages you will reach for next:

| Package | What it is |
| --- | --- |
| [tom_spec_engine](../tom_spec_engine) | The memory plane and the agent substrate over this package, and the task guides of both |
| [tom_som_dart_runtime](../tom_som_dart_runtime) | The specification document this package scripts |

## Status

Version 0.1.0; 71 tests.
