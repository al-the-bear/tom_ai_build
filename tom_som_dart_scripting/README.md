# tom_som_dart_scripting — D4rt scripting over the TomSpecs SOM

D4rt scripting over the TomSpecs SOM — the narrow check API a scripted check
runs on and the generated D4rt bridges of the SOM runtime.

## Where this fits

A project's own checks — the conventions one specification keeps, beyond what
`tomspecs`' built-in checks hold — run as [D4rt](../../d4rt/tom_d4rt) scripts
over the SOM (`tom_som_dart_runtime`). This package is what those scripts run
on, and it is a release package: `tomspecs` reaches it without the TomSpecs
engine (`tom_spec_engine`), whose memory plane and agent substrate stay out of
the release (`tom_specs_clitool/tool/release_set.yaml`). The engine depends on
it too and adds the typed `tom_som_dart_v0` facade's bridges.

## Installation

```bash
dart pub add tom_som_dart_scripting
```

## Usage

Index a document set once, register the check API once on one interpreter,
and run every check on it:

```dart
import 'package:tom_d4rt/tom_d4rt.dart';
import 'package:tom_som_dart_scripting/tom_som_dart_scripting.dart';

final api = ChecksApi(model, {'sbp': blueprint})..buildIndexes();
final interpreter = D4rt();
registerChecksApi(interpreter, api);

api.currentCheck = 'operation-verbs';
interpreter.execute(source: checkScript, positionalArgs: [params]);
for (final f in api.findings) {
  print(f); // warning operation-verbs sbp <path>: <message>
}
```

A check script imports `package:tom_specs/checks_api.dart` and reaches the
`specSet` global; `main(Map params)` receives the check's parameters:

```dart
import 'package:tom_specs/checks_api.dart';

void main(Map params) {
  for (final o in specSet.items('SVOPE')) {
    final name = specSet.field(o['doc'], o['path'], 'content', 'operationName');
    if (!name.startsWith(params['prefix'])) {
      specSet.report(o['doc'], o['path'], '$name lacks ${params['prefix']}');
    }
  }
}
```

[example/tom_som_dart_scripting_example.dart](example/tom_som_dart_scripting_example.dart)
runs a whole check; [doc/check_api.md](doc/check_api.md) describes every call.

## The check API

| Call | Answers |
| --- | --- |
| `items(classId)` | The list items of a class across the set: `{doc, path, id, headline}` |
| `field(doc, path, form, field)` | A form field below an item, marks accepted (`form` `''`: the item's prose) |
| `text(doc, path)` | Every value of a subtree, marks accepted, joined |
| `names(classId, form, field)` | A registry as a set (`id`, `headline` too) |
| `find(text, pattern, [group])` | The matches of a pattern |
| `report(doc, path, message)` | A finding of the running check |
| `documentNames()` | The documents of the set |

## Why a narrow API

The API does the heavy work natively: the item index per class, the values
sorted by path (a subtree is a binary search), the registries as sets,
compiled patterns cached. A script is a short loop over native collections.
On Tom UAM's Blueprint and Information Model (29 MB of YAML), five ported
checks took 8–39 ms each once the set was loaded (1.4 s) and indexed (0.6 s);
the same rule check written against the generated SOM bridges, walking the
document in the interpreter, took 2.8 s. The design, the measurements and the
decisions are in the tom_specs quest's `d4rt_scripted_checks.md`.

## The bridges

`TomSomRuntimeBridge.register(interpreter)` registers the generated D4rt
bridges of `package:tom_som_dart_runtime/tom_som_dart_runtime.dart`: the
escape hatch for a script that needs what the check API does not offer.

**Only the runtime is bridged.** The check API and the meta tree are what a
check needs; the typed `tom_som_dart_v0` facade's bridges (450,000 lines) stay
`tom_spec_engine`'s, generated there. Measured on mbp (Apple Silicon,
`dart compile exe`, three compiles each):

| Program | Compile time | Binary | Start, peak memory |
| --- | --- | --- | --- |
| The check API alone (`tool/measure/api_only.dart`) | 5–7 s | 5.8 MB | 0.20 s, 11 MB |
| With the runtime bridges (`tool/measure/runtime_bridges.dart`) | 15–22 s | 14.1 MB | 0.30 s, 21 MB |
| With the runtime and v0 bridges (`tom_spec_engine/tool/measure_full_bridges.dart`) | 131–157 s | 106.3 MB | 0.93 s, 153 MB |

The runtime bridges add 8 MB and about ten seconds of compile time; the v0
facade would add another 92 MB and two minutes, for nothing a check uses.

### Regenerating them

The bridges are generated from `buildkit.yaml`'s `d4rtgen:` block by
`tom_d4rt_generator`, which no release package may depend on; the generator
runs from the development-time package beside the code, which is not
published:

```bash
cd tool/bridge_generator && dart run bin/regenerate_bridges.dart
```

Regenerate whenever `tom_som_dart_runtime`'s public surface changes. Two
guards say when:

- `test/som_bridge_freshness_test.dart` fingerprints the runtime's public
  surface syntactically (`tool/som_surface.dart`) and fails when it no longer
  matches the stamp the last regeneration wrote (`tool/som_surface.stamp.json`),
  naming how many declarations moved.
- `tool/bridge_generator/test/bridges_fresh_test.dart` regenerates into a
  scratch tree and fails when the committed bridges differ — the generator is
  the input the fingerprint cannot see.

A regeneration that produced nothing is refused before it stamps
(`tool/bridge_verification.dart`): only files this run wrote count.

## Architecture

```text
tom_d4rt   tom_som_dart_runtime
     └──────┬──────┘
 tom_som_dart_scripting  ── ChecksApi / registerChecksApi (hand-written bridge)
            │            └─ TomSomRuntimeBridge (generated)
     ┌──────┴───────┐
 tomspecs        tom_spec_engine (+ the v0 facade's bridges)
```

## Further documentation

| Document | What it covers |
| --- | --- |
| [doc/check_api.md](doc/check_api.md) | Every call of the check API, the runner's part, writing a check |
| [`tom_specs_model/doc/llm_and_d4rt_tools.md`](../tom_specs_model/doc/llm_and_d4rt_tools.md) | The D4rt scripting plane of the engine |
| [CHANGELOG.md](CHANGELOG.md) | Changes per version |
