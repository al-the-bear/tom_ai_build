#!/usr/bin/env python3
"""The change-set tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-MOD): ``apply_change_set_ops`` over the
release documents of ``change_set_cases.json`` — items added, taken, removed,
dropped and moved, every refusal. The case file is built by the Dart
reference (``tom_som_dart_runtime/test/change_set_case_runner.dart``) and
replayed here as it replays it: every case's outcome against its ``expect``
(compact JSON, key order included), every refusal code covered, every new
``PRM`` written and read back through YAML, and the log against
``golden/change_set/python.log`` and byte for byte against ``dart.log``.
``UPDATE_CHANGE_SET=1`` (or ``UPDATE_CORPUS=1``) rewrites ``python.log``.

Run alone with ``python3 tests/change_set_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_change_set_tier`).
"""

from __future__ import annotations

import json
import os
import sys
import traceback
from typing import Any

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)  # tom_som_python_runtime
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)
if _PKG_ROOT not in sys.path:
    sys.path.insert(0, _PKG_ROOT)

from embedded_case_runner import Check, first_diff, run_standalone  # noqa: E402
from impact_set_case_runner import replay_cases, write_and_check_log  # noqa: E402
from release_case_runner import ReleaseCaseContext  # noqa: E402

from tom_som_runtime import (  # noqa: E402
    SpecDocument,
    SpecDocumentSet,
    SpecModel,
    SpecRelease,
    yaml_encode,
)
from tom_som_runtime.release.spec_change_set import (  # noqa: E402
    SpecChangeSetError,
    SpecChangeSetOp,
    SpecChangeSetRefusalCode,
    apply_change_set_ops,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "change_set")

#: The log format version.
_LOG_FORMAT = 1

_PRM = "release.prm.tomspecs.yaml"
_SBP = "release.sbp.tomspecs.yaml"


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def _ops(c: dict) -> list:
    return [SpecChangeSetOp.from_json(o) for o in _list(c.get("ops"))]


def _change_set(ctx: ReleaseCaseContext, doc: SpecDocument, drop: list) -> list:
    """The change items of *doc* as the case's ``changeSet`` holds them."""
    r = SpecRelease.read(SpecDocumentSet(ctx.model, [(_PRM, doc)]))
    out = []
    for i in r.change_items:
        j = i.to_json()
        for k in drop:
            j.pop(k, None)
        out.append(j)
    return out


def run_change_set_case(c: dict, ctx: ReleaseCaseContext, files: list) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    docs = ctx.documents(files, _list(c.get("edits")))
    prm = docs[_PRM]
    before = json_text(prm.to_json())
    try:
        r = apply_change_set_ops(
            ctx.model, prm, _ops(c), blueprint=docs.get(_SBP) if c.get("blueprint") is True else None
        )
    except SpecChangeSetError as e:
        return {"refused": e.to_json(), "result": None, "changeSet": None}
    if json_text(prm.to_json()) != before:
        raise RuntimeError("apply_change_set_ops changed its input")
    out = r.prm
    return {
        "refused": None,
        "result": r.to_json(),
        "changeSet": None if out is None else _change_set(ctx, out, ["defect", "path"]),
    }


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def _b(v: Any) -> str:
    return ("true" if v else "false") if isinstance(v, bool) else str(v)


def change_set_log(cases: list, expects: list) -> str:
    """The log of every case, as ``changeSetLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM change set — corpus/change_set_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['name']}")
        r = e.get("refused")
        if isinstance(r, dict):
            w(f"REFUSED\t{r['code']}\t{_esc(str(r.get('message')))}")
            continue
        result = e.get("result") or {}
        w(f"RESULT\t{_b(result.get('applied'))}\t{_b(result.get('featureCheck'))}")
        for o in _list(result.get("ops")):
            w(f"OP\t{_esc(json_text(o))}")
        cs = e.get("changeSet")
        w(f"CHANGESET\t{'-' if cs is None else _esc(json_text(cs))}")
    return "".join(b)


def run_change_set_tier(check: Check) -> None:
    """Replays ``change_set_cases.json``: each case against its ``expect``,
    the coverage of the refusal codes, the YAML round trip of every new
    ``PRM``, and the log against ``python.log`` (rewritten with
    ``UPDATE_CHANGE_SET=1`` or ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "change_set_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(meta))
    files = [str(f) for f in _list(data.get("documents"))]
    cases = data["cases"]
    expects = replay_cases(check, "changeSet", cases, lambda c: run_change_set_case(c, ctx, files))

    codes: set[str] = set()
    for c in cases:
        for o in _list(((c["expect"] or {}).get("result") or {}).get("ops")):
            r = o.get("refused")
            if isinstance(r, dict):
                codes.add(r["code"])
    check(
        "changeSet.coverage.refusalCodes",
        codes == set(SpecChangeSetRefusalCode.VALUES),
        ",".join(sorted(codes)),
    )

    # Every new PRM writes and reads back through YAML.
    tree = ctx.tree("D14ProductReleaseManagement")
    for c in cases:
        name = f"changeSet.{c['name']}.yaml"
        try:
            docs = ctx.documents(files, _list(c.get("edits")))
            r = apply_change_set_ops(ctx.model, docs[_PRM], _ops(c), blueprint=docs.get(_SBP))
            out = r.prm
            if out is None:
                continue
            yaml = yaml_encode(out, tree)
            again = SpecDocument.from_yaml(yaml, tree)
            yaml2 = yaml_encode(again, tree)
            check(f"{name}.text", yaml2 == yaml, first_diff(yaml2, yaml))
            a = json_text(_change_set(ctx, again, ["path"]))
            b = json_text(_change_set(ctx, out, ["path"]))
            check(f"{name}.items", a == b, f"got {a} want {b}")
        except Exception as e:  # noqa: BLE001 - reported as a failure
            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")

    write_and_check_log(
        check,
        "changeSet",
        _GOLDEN,
        change_set_log(cases, expects),
        ("UPDATE_CHANGE_SET", "UPDATE_CORPUS"),
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_change_set_tier, "change-set"))
