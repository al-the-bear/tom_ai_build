# Sample — author a Solution Blueprint (Python)

**Teaches:** the same as [the Dart sample](../README.md) — authoring a TomSpecs
specification end to end through the typed facade: write, serialise both
renditions, round-trip, validate, and read a real diagnostic.
**Phase:** 2 (Solution Blueprint) of `tom_specs_project_flow.md`.
**Language:** Python, on `tom_som_python_v0` and `tom_som_python_runtime`.

A port of `../bin/author_solution_blueprint.dart`, step for step.

## Prerequisites

* Python 3.9 or later (`python3 --version`), and PyYAML for the runtime.
* A checkout of `tom_ai/ai_build`. The Python packages, `tom_som_python_runtime`
  and `tom_som_python_v0`, are **not on PyPI** (the non-Dart runtimes are not
  published to registries), so this sample runs on the checkout's sources.

Either install them into a virtual environment beside the sample:

```bash
python3 -m venv .venv
.venv/bin/python -m pip install --upgrade pip   # editable installs need pip >= 21.3
.venv/bin/pip install -e ../../../tom_som_python_runtime -e ../../../tom_som_python_v0
.venv/bin/python main.py
```

or put them on `PYTHONPATH` (what `tool/run_all_samples.sh` does):

```bash
PYTHONPATH=../../../tom_som_python_runtime:../../../tom_som_python_v0 python3 main.py
```

## What you should see

What the Dart sample prints, but for two lines; the text is in this port's own
[`expected_output.txt`](expected_output.txt). The Dart sample is built against
the published `tom_som_dart_runtime` and `tom_som_dart_v0` at model 1.12; this
port runs the workspace's `tom_som_python_runtime` and `tom_som_python_v0` at model 1.13:

* `object model version : 1.13` (the Dart sample: 1.12);
* `blueprint.tomspecs.md : 26 lines` (22): the Markdown rendition carries a
  `linked` marker (`[Also in … held there]{.linked}`, SOM §11.11) under each
  of the two operational metrics, which model 1.13 holds in the CLA document.

The YAML rendition in `build/` is the Dart sample's but for the model version
stamp.

The accessors keep the model's member names (`introductionAndScope`,
`operationalMetrics`); the runtime's own calls are Python's (`yaml_encode`,
`validate_document`, `load_file`).
