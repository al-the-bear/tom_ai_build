#!/usr/bin/env python3
"""The dependency double-check tier of the conformance corpus
(``tom_specs_release_cycles.md``, the dependency changes; ``tomspecs
:spec-dep-check``): :func:`check_dependencies`. The case file
``tom_som_conformance/corpus/dep_check_cases.json`` (model
``dep_check.meta.json``; documents the release tier's Blueprint and ``PRM``
and ``dep_check/dep_check.iis.tomspecs.yaml``) is built by the Dart reference
(``tom_som_dart_runtime/test/dep_check_case_runner.dart``) and replayed here
as it replays it.

A case: ``name``; ``documents`` and ``edits`` (as the release tier applies
them); ``todos`` (the todo snapshot); ``options`` (``unreadable``,
``excused``, ``gate``, ``prmFile``, ``otherReleases`` [{documents, edits}],
``integrationAt`` {commit: {documents, edits}}); ``expect`` ``{findings}``.

Every case's outcome is compared with its ``expect`` (compact JSON, key order
included); every finding code has a case; the log is compared with the
committed ``golden/dep_check/python.log`` and byte for byte with
``dart.log``. ``UPDATE_DEP_CHECK=1`` (or ``UPDATE_CORPUS=1``) rewrites
``python.log`` from the outcomes.

Run alone with ``python3 tests/dep_check_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_dep_check_tier`).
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

from embedded_case_runner import Check, check_log, run_standalone  # noqa: E402
from release_case_runner import ReleaseCaseContext  # noqa: E402

from tom_som_runtime import SpecModel  # noqa: E402
from tom_som_runtime.release.spec_dep_check import (  # noqa: E402
    SpecDepCheckCode,
    SpecDepTodo,
    check_dependencies,
)
from tom_som_runtime.release.spec_release import SpecRelease  # noqa: E402
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "dep_check")

_IIS = "dep_check.iis.tomspecs.yaml"


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def _strs(v: Any) -> list[str]:
    return [str(x) for x in _list(v)]


def _dict(v: Any) -> dict:
    return v if isinstance(v, dict) else {}


def run_dep_check_case(c: dict, ctx: ReleaseCaseContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""

    def read(side: dict) -> SpecRelease:
        r = SpecRelease.read(ctx.set(_strs(side.get("documents")), _list(side.get("edits"))))
        if r is None:
            raise ValueError("a set without a PRM")
        return r

    release = read(c)
    o = _dict(c.get("options"))
    at = {}
    for commit, side in _dict(o.get("integrationAt")).items():
        docs = ctx.documents(_strs(side.get("documents")), _list(side.get("edits")))
        at[str(commit)] = docs[_IIS]
    gate = o.get("gate")
    prm_file = o.get("prmFile")
    result = check_dependencies(
        release,
        todos=[SpecDepTodo.from_json(t) for t in _list(c.get("todos"))],
        unreadable=_strs(o.get("unreadable")),
        other_releases=[read(s) for s in _list(o.get("otherReleases"))],
        excused_entries=_strs(o.get("excused")),
        gate=gate if isinstance(gate, str) else None,
        prm_file=prm_file if isinstance(prm_file, str) else None,
        integration_at=at,
    )
    return {"findings": [f.to_json() for f in result.findings]}


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t")


def _dash(v: Any) -> str:
    return "-" if v is None else str(v)


def dep_check_log(cases: list, expects: list) -> str:
    """The log of every case, as ``depCheckLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM dependency double check — corpus/dep_check_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w("FORMAT\t1")
    for i, c in enumerate(cases):
        w(f"CASE\t{i}\t{c['name']}")
        findings = _list(_dict(expects[i]).get("findings"))
        for f in findings:
            w(
                f"F\t{f.get('code')}\t{_dash(f.get('entry'))}\t{_dash(f.get('item'))}\t"
                f"{_dash(f.get('todo'))}\t{_dash(f.get('side'))}\t{_esc(str(f.get('detail')))}"
            )
        w(f"COUNT\t{len(findings)}")
    return "".join(b)


def run_dep_check_tier(check: Check) -> None:
    """Replays ``dep_check_cases.json``: each case against its ``expect``,
    every finding code covered, and the log against ``python.log`` (rewritten
    with ``UPDATE_DEP_CHECK=1`` or ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "dep_check_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(json.load(fh)))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"dep_check.{c['name']}"
        try:
            got = json_text(run_dep_check_case(c, ctx))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, f"got {got} want {want}")
        expects.append(json.loads(got))

    codes: set[str] = set()
    for c in cases:
        for f in _list(_dict(c.get("expect")).get("findings")):
            codes.add(str(f.get("code")))
    missing = [x for x in SpecDepCheckCode.VALUES if x not in codes]
    unknown = [x for x in codes if x not in SpecDepCheckCode.VALUES]
    check(
        "dep_check.every finding code has a case",
        not missing and not unknown,
        f"missing {', '.join(missing)}; unknown {', '.join(unknown)}",
    )

    log = dep_check_log(cases, expects)
    if os.environ.get("UPDATE_CORPUS") == "1":
        os.makedirs(_GOLDEN, exist_ok=True)
        with open(os.path.join(_GOLDEN, "python.log"), "w", encoding="utf-8", newline="") as fh:
            fh.write(log)
    check_log(check, "dep_check", _GOLDEN, log, "UPDATE_DEP_CHECK")


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_dep_check_tier, "dependency double check"))
