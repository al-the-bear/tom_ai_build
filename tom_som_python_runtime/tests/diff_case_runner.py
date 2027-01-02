#!/usr/bin/env python3
"""The semantic-diff tier of the conformance corpus (RC-T1,
``tom_specs_release_cycles.md``): :func:`spec_diff` — two document sets
compared document by document, every change ``added``, ``removed``,
``moved`` or ``changed`` with its old and new value, its text diff and its
section's heading change ids, embedded values by entry, the marks modes, a
subtree — and :func:`spec_diff_markdown`, the report. The case file
``tom_som_conformance/corpus/diff_cases.json`` is built by the Dart reference
(``tom_som_dart_runtime/test/diff_case_runner.dart``) and replayed here as it
replays it.

The documents are the change-marks tier's (``change_marks.meta.json``,
``change_marks/change_marks.sbp.tomspecs.yaml``, ``change_schemas/``), built
as the round-end tier builds them (:func:`load_case_document`).

Every case's outcome is compared with its ``expect`` (compact JSON, key order
included); every change kind, marks mode and refusal code must have a case;
and the log is compared with the committed ``golden/diff/python.log`` and
byte for byte with ``dart.log``. ``UPDATE_DIFF=1`` (or ``UPDATE_CORPUS=1``)
rewrites ``python.log`` from the outcomes.

Run alone with ``python3 tests/diff_case_runner.py``; the conformance runner
runs it as one of its tiers (:func:`run_diff_tier`).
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
from embedded_case_runner import Check, check_log, run_standalone  # noqa: E402
from round_end_case_runner import load_case_document  # noqa: E402

from tom_som_runtime import SpecModel  # noqa: E402
from tom_som_runtime.release.spec_diff import (  # noqa: E402
    SpecDiffChangeKind,
    SpecDiffMarks,
    SpecDiffRefusal,
    SpecDiffRefusalCode,
    spec_diff,
    spec_diff_markdown,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "diff")

#: The log format version.
_LOG_FORMAT = 1


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def run_diff_case(c: dict, ctx: ChangeMarksContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""

    def docs(lst: Any) -> dict:
        return {d["name"]: load_case_document(ctx, d) for d in _list(lst)}

    try:
        diff = spec_diff(
            ctx.model,
            from_=docs(c.get("from")),
            to=docs(c.get("to")),
            marks=c["marks"],
            path=c.get("path") if isinstance(c.get("path"), str) else None,
            schemas=ctx.schemas,
        )
        return {"refused": None, "result": diff.to_json(), "markdown": spec_diff_markdown(diff)}
    except SpecDiffRefusal as e:
        return {"refused": e.to_json(), "result": None, "markdown": None}


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def diff_log(cases: list, expects: list) -> str:
    """The log of every case, as ``diffLog`` of the Dart runner writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM semantic diff — corpus/diff_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['name']}")
        r = e.get("refused")
        if isinstance(r, dict):
            w(f"REFUSED\t{r.get('code')}\t{_esc(str(r.get('message')))}")
            continue
        result = e.get("result") or {}
        for d in _list(result.get("documents")):
            w(f"DOCUMENT\t{d.get('document')}\t{d.get('root')}")
            for ch in _list(d.get("changes")):
                w(f"CHANGE\t{_esc(json_text(ch))}")
        w(f"COUNTS\t{json_text(result.get('counts'))}")
        w(f"MARKDOWN\t{_esc(e.get('markdown'))}")
    return "".join(b)


def run_diff_tier(check: Check) -> None:
    """Replays ``diff_cases.json``: each case against its ``expect``, the
    coverage of the change kinds, marks modes and refusal codes, and the log
    against ``python.log`` (rewritten with ``UPDATE_DIFF=1`` or
    ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "diff_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ChangeMarksContext(_CORPUS, SpecModel.from_json(meta))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"diff.{c['name']}"
        try:
            got = json_text(run_diff_case(c, ctx))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, f"got {got} want {want}")
        expects.append(json.loads(got))

    kinds: set[str] = set()
    codes: set[str] = set()
    marks: set[str] = set()
    for c in cases:
        marks.add(c["marks"])
        e = c["expect"]
        r = e.get("refused")
        if isinstance(r, dict):
            codes.add(r["code"])
        for d in _list((e.get("result") or {}).get("documents")):
            for ch in _list(d.get("changes")):
                kinds.add(ch["kind"])
    check("diff.coverage.changeKinds", kinds == set(SpecDiffChangeKind.VALUES), ",".join(kinds))
    check("diff.coverage.refusalCodes", codes == set(SpecDiffRefusalCode.VALUES), ",".join(codes))
    check("diff.coverage.marks", marks == set(SpecDiffMarks.VALUES), ",".join(marks))

    log = diff_log(cases, expects)
    if os.environ.get("UPDATE_CORPUS") == "1":
        with open(os.path.join(_GOLDEN, "python.log"), "w", encoding="utf-8", newline="") as fh:
            fh.write(log)
    check_log(check, "diff", _GOLDEN, log, "UPDATE_DIFF")


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_diff_tier, "diff"))
