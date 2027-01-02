#!/usr/bin/env python3
"""The candidates-sync tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-CAN-PRO; ``tomspecs
:spec-candidates-sync``): :func:`plan_candidates_sync`. The case file
``tom_som_conformance/corpus/candidates_sync_cases.json`` (model
``candidates_sync.meta.json``; documents under ``candidates_sync/``: the
Blueprint, the released ``PRM`` 1.0.0 and the ``PRM`` 1.1.0 still in work) is
built by the Dart reference
(``tom_som_dart_runtime/test/candidates_sync_case_runner.dart``) and replayed
here as it replays it.

A case: ``name``; ``documents`` and ``edits`` (the Blueprint); ``releases``
[{documents, edits}]; ``todos``; ``options`` (``quest``, ``product``,
``blueprintSource``); ``expect`` ``{plan}``.

Every case's outcome is compared with its ``expect`` (compact JSON, key order
included); the log is compared with the committed
``golden/candidates_sync/python.log`` and byte for byte with ``dart.log``.
``UPDATE_CANDIDATES_SYNC=1`` (or ``UPDATE_CORPUS=1``) rewrites
``python.log``.

Run alone with ``python3 tests/candidates_sync_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_candidates_sync_tier`).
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

from embedded_case_runner import Check, check_log, first_diff, run_standalone  # noqa: E402
from release_case_runner import ReleaseCaseContext  # noqa: E402

from tom_som_runtime import SpecDepTodo, SpecModel, SpecRelease, plan_candidates_sync  # noqa: E402
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "candidates_sync")

_SBP = "candidates_sync.sbp.tomspecs.yaml"


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def _strs(v: Any) -> list[str]:
    return [str(x) for x in _list(v)]


def _dict(v: Any) -> dict:
    return v if isinstance(v, dict) else {}


def run_candidates_sync_case(c: dict, ctx: ReleaseCaseContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    docs = ctx.documents(_strs(c.get("documents")), _list(c.get("edits")))
    releases = []
    for r in _list(c.get("releases")):
        release = SpecRelease.read(ctx.set(_strs(_dict(r).get("documents")), _list(_dict(r).get("edits"))))
        if release is None:
            raise ValueError("a release without a PRM")
        releases.append(release)
    o = _dict(c.get("options"))
    plan = plan_candidates_sync(
        docs[_SBP],
        ctx.model,
        quest=str(o.get("quest")),
        product=str(o.get("product")),
        blueprint_source=str(o.get("blueprintSource")),
        releases=releases,
        todos=[SpecDepTodo.from_json(t) for t in _list(c.get("todos"))],
    )
    return {"plan": plan.to_json()}


def candidates_sync_log(cases: list, expects: list) -> str:
    """The log of every case, as ``candidatesSyncLog`` of the Dart runner
    writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM candidates sync — corpus/candidates_sync_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w("FORMAT\t1")
    for i, c in enumerate(cases):
        w(f"CASE\t{i}\t{c['name']}")
        plan = _dict(_dict(expects[i]).get("plan"))
        group = plan.get("candidatesGroup")
        w(f"R\t{','.join(_strs(plan.get('releases')))}\t{'-' if group is None else str(group)}")
        for tag, key in (
            ("G", "ensureGroups"),
            ("C", "create"),
            ("U", "update"),
            ("MV", "move"),
            ("X", "cancel"),
            ("F", "findings"),
        ):
            for x in _list(plan.get(key)):
                w(f"{tag}\t{json_text(x)}")
    return "".join(b)


def run_candidates_sync_tier(check: Check) -> None:
    """Replays ``candidates_sync_cases.json``: every case to its ``expect``,
    and the log against ``python.log`` (rewritten with
    ``UPDATE_CANDIDATES_SYNC=1`` or ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "candidates_sync_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(json.load(fh)))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"candidates_sync.{c['name']}"
        try:
            got = json_text(run_candidates_sync_case(c, ctx))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, first_diff(got.replace(',"', ',\n"'), want.replace(',"', ',\n"')))
        expects.append(json.loads(got))

    log = candidates_sync_log(cases, expects)
    if os.environ.get("UPDATE_CORPUS") == "1":
        os.makedirs(_GOLDEN, exist_ok=True)
        with open(os.path.join(_GOLDEN, "python.log"), "w", encoding="utf-8", newline="") as fh:
            fh.write(log)
    check_log(check, "candidates_sync", _GOLDEN, log, "UPDATE_CANDIDATES_SYNC")


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_candidates_sync_tier, "candidates sync"))
