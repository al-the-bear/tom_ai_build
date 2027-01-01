#!/usr/bin/env python3
"""The three-way-merge tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-PAR-TAK): :func:`merge_three_way` and
:func:`split_into_fragments` over
``tom_som_conformance/corpus/three_way_merge_cases.json``, replayed as the
Dart reference (``tom_som_dart_runtime/test/three_way_merge_case_runner.dart``)
replays it: every case's outcome against its ``expect`` (compact JSON, key
order included), every merged document through YAML, and the log —
``golden/three_way_merge/python.log`` — against the committed file and byte
for byte against ``dart.log``.

``UPDATE_THREE_WAY_MERGE=1`` (or ``UPDATE_CORPUS=1``) rewrites
``python.log`` from the outcomes.

Run alone with ``python3 tests/three_way_merge_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_three_way_merge_tier`).
"""

from __future__ import annotations

import json
import os
import sys
from typing import Any

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)  # tom_som_python_runtime
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)
if _PKG_ROOT not in sys.path:
    sys.path.insert(0, _PKG_ROOT)

from change_mark_case_runner import ChangeMarksContext  # noqa: E402
from embedded_case_runner import Check, check_log, first_diff, run_standalone  # noqa: E402
from round_end_case_runner import load_case_document  # noqa: E402

from tom_som_runtime import SpecDocument, SpecModel, yaml_encode  # noqa: E402
from tom_som_runtime.release.spec_three_way_merge import (  # noqa: E402
    SpecThreeWayResult,
    merge_three_way,
    split_into_fragments,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "three_way_merge")

#: The log format version.
_LOG_FORMAT = 1


def update_env(name: str) -> str:
    """The update switch *name*, or ``UPDATE_CORPUS`` when that one is set."""
    return "UPDATE_CORPUS" if os.environ.get("UPDATE_CORPUS") == "1" else name


def _yaml(ctx: ChangeMarksContext, doc: SpecDocument) -> str:
    return yaml_encode(doc, ctx.tree("D00SolutionBlueprint"))


def run_three_way_merge_case(c: dict, ctx: ChangeMarksContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    base = load_case_document(ctx, c["base"])
    theirs = load_case_document(ctx, c["theirs"])
    p = c.get("path")
    path = p if isinstance(p, str) else None

    def result(r: SpecThreeWayResult) -> Any:
        return {"clean": r.clean, **r.report.to_json()}

    if c.get("kind") == "split":
        fragments = {f["name"]: load_case_document(ctx, f) for f in c.get("ours") or []}
        ours = SpecDocument.assemble(fragments).document
        r = merge_three_way(base, ours, theirs, model=ctx.model, path=path)
        back = split_into_fragments(ctx.model, r.merged, fragments)
        return {"result": result(r), "fragments": {k: _yaml(ctx, v) for k, v in back.items()}}
    ours = load_case_document(ctx, c["ours"])
    r = merge_three_way(base, ours, theirs, model=ctx.model, path=path)
    return {"result": result(r), "yaml": _yaml(ctx, r.merged)}


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def three_way_merge_log(cases: list, expects: list) -> str:
    """The log of every case, as ``threeWayMergeLog`` of the Dart runner
    writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM three-way merge — corpus/three_way_merge_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['name']}")
        w(f"RESULT\t{_esc(json_text(e.get('result')))}")
        f = e.get("fragments")
        if isinstance(f, dict):
            for k, v in f.items():
                w(f"FRAGMENT\t{k}\t{_esc(str(v))}")
        else:
            w(f"YAML\t{_esc(str(e.get('yaml')))}")
    return "".join(b)


def run_three_way_merge_tier(check: Check) -> None:
    """Replays ``three_way_merge_cases.json``: each case against its
    ``expect``, every merged document through YAML, the log against
    ``python.log`` (rewritten with ``UPDATE_THREE_WAY_MERGE=1`` or
    ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "three_way_merge_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ChangeMarksContext(_CORPUS, SpecModel.from_json(meta))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"threeWayMerge.{c['name']}"
        try:
            got = json_text(run_three_way_merge_case(c, ctx))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, f"got {got} want {want}")
        expects.append(json.loads(got))

    tree = ctx.tree("D00SolutionBlueprint")
    for c in cases:
        e = c["expect"]
        yamls: list[str] = []
        y = e.get("yaml")
        if isinstance(y, str):
            yamls.append(y)
        f = e.get("fragments")
        if isinstance(f, dict):
            yamls.extend(str(v) for v in f.values())
        for k, yaml in enumerate(yamls):
            name = f"threeWayMerge.{c['name']}.yaml{'.' + str(k) if len(yamls) > 1 else ''}"
            try:
                again = yaml_encode(SpecDocument.from_yaml(yaml, tree), tree)
                check(name, again == yaml, first_diff(again, yaml))
            except Exception as err:  # noqa: BLE001 - reported as a failure
                check(name, False, f"threw {err!r}")

    check_log(
        check,
        "threeWayMerge",
        _GOLDEN,
        three_way_merge_log(cases, expects),
        update_env("UPDATE_THREE_WAY_MERGE"),
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_three_way_merge_tier, "three-way merge"))
