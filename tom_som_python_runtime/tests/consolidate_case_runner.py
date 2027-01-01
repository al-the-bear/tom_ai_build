#!/usr/bin/env python3
"""The consolidation tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-PRM-DLV, §RCY-MAJ): :func:`consolidate`
over ``tom_som_conformance/corpus/consolidate_cases.json``, replayed as the
Dart reference (``tom_som_dart_runtime/test/consolidate_case_runner.dart``)
replays it: each case's releases — the release tier's ``PRM`` edited, read
with the release tier's Blueprint — consolidated and compared with its
``expect``, every finding code covered, and the log —
``golden/consolidate/python.log`` — against the committed file and byte for
byte against ``dart.log``.

``UPDATE_CONSOLIDATE=1`` (or ``UPDATE_CORPUS=1``) rewrites ``python.log``.

Run alone with ``python3 tests/consolidate_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_consolidate_tier`).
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

from tom_som_runtime import SpecDocument, SpecDocumentSet, SpecModel, SpecRelease  # noqa: E402
from tom_som_runtime.release.spec_consolidate import (  # noqa: E402
    SpecConsolidationFindingCode,
    consolidate,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "consolidate")

_SBP_FILE = "release/release.sbp.tomspecs.yaml"
_PRM_FILE = "release/release.prm.tomspecs.yaml"

#: The log format version.
_LOG_FORMAT = 1


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def _load(ctx: ReleaseCaseContext, file: str, edits: Any) -> SpecDocument:
    doc = ctx.load(file)
    for e in _list(edits):
        p = e.get("path")
        op = e["op"]
        if op == "formField":
            doc.set_form_field(p, e["field"], e["value"])
        elif op == "clear":
            doc.remove_values_under(p)
        elif op == "addItem":
            doc.add_list_item(p, e["sectionId"])
        else:
            raise ValueError(f"unknown edit {op}")
    return doc


def run_consolidate_case(c: dict, ctx: ReleaseCaseContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    releases = []
    for r in _list(c.get("releases")):
        read = SpecRelease.read(
            SpecDocumentSet(
                ctx.model,
                [
                    (r["name"], _load(ctx, _PRM_FILE, r.get("edits"))),
                    ("release.sbp.tomspecs.yaml", ctx.load(_SBP_FILE)),
                ],
            )
        )
        if read is None:
            raise ValueError("a release without a PRM")
        releases.append(read)
    return consolidate(releases).to_json()


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def _js(v: Any) -> str:
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


def _opt(v: Any) -> str:
    return "-" if v is None else _esc(_js(v))


def _ids(v: Any) -> str:
    lst = _list(v)
    return "-" if not lst else ",".join(_js(x) for x in lst)


def consolidate_log(cases: list, expects: list) -> str:
    """The log of every case, as ``consolidateLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM consolidation — corpus/consolidate_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['name']}")
        w(f"MAJOR\t{_opt(e.get('product'))}\t{_opt(e.get('major'))}")
        w(f"RELEASES\t{_ids(e.get('releases'))}")
        w(f"LEFTOUT\t{_ids(e.get('leftOut'))}")
        for tag, key in (("FEATURE", "features"), ("REQUIREMENT", "requirements"), ("STAGE", "stages")):
            for x in _list(e.get(key)):
                w(
                    f"{tag}\t{_js(x.get('id'))}\t{_opt(x.get('deliveredBy'))}\t"
                    f"{_ids(x.get('deliveredIn'))}\t{_ids(x.get('switchedOffIn'))}\t"
                    f"{_js(x.get('planned'))}"
                )
        for x in _list(e.get("items")):
            w(
                f"ITEM\t{_js(x.get('item'))}\t{_opt(x.get('status'))}\t{_opt(x.get('replaces'))}\t"
                f"{_ids(x.get('deliveredIn'))}\t{_ids(x.get('lines'))}\t"
                f"{_ids(x.get('replayedBy'))}"
            )
        nd = e.get("notDelivered") or {}
        for x in _list(nd.get("items")):
            w(f"NOTITEM\t{_js(x.get('item'))}\t{_opt(x.get('status'))}\t{_js(x.get('recorded'))}")
        for x in _list(nd.get("switchedOff")):
            w(f"NOTFEATURE\t{_js(x.get('feature'))}\t{_js(x.get('release'))}\t{_opt(x.get('dependency'))}")
        for s in _list(nd.get("stages")):
            w(f"NOTSTAGE\t{_js(s)}")
        for x in _list(e.get("openDependencyChanges")):
            w(
                f"OPEN\t{_js(x.get('release'))}\t{_js(x.get('id'))}\t{_opt(x.get('status'))}\t"
                f"{_opt(x.get('title'))}"
            )
        for f in _list(e.get("findings")):
            w(
                f"FINDING\t{_js(f.get('code'))}\t{_js(f.get('release'))}\t{_opt(f.get('concerns'))}\t"
                f"{_esc(_js(f.get('message')))}"
            )
    return "".join(b)


def run_consolidate_tier(check: Check) -> None:
    """Replays ``consolidate_cases.json``: each case against its ``expect``,
    every finding code covered, and the log against ``python.log``
    (rewritten with ``UPDATE_CONSOLIDATE=1`` or ``UPDATE_CORPUS=1``) and
    ``dart.log``."""
    with open(os.path.join(_CORPUS, "consolidate_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(meta))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"consolidate.{c['name']}"
        try:
            got = json_text(run_consolidate_case(c, ctx))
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
        for f in _list((c.get("expect") or {}).get("findings")):
            codes.add(str(f.get("code")))
    all_ = list(SpecConsolidationFindingCode.VALUES)
    missing = [x for x in all_ if x not in codes]
    extra = [x for x in codes if x not in all_]
    check(
        "consolidate.every finding code has a case",
        not missing and not extra,
        f"missing {', '.join(missing)}; unknown {', '.join(extra)}",
    )

    env = "UPDATE_CORPUS" if os.environ.get("UPDATE_CORPUS") == "1" else "UPDATE_CONSOLIDATE"
    check_log(check, "consolidate", _GOLDEN, consolidate_log(cases, expects), env)


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_consolidate_tier, "consolidate"))
