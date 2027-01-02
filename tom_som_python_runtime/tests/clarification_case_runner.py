#!/usr/bin/env python3
"""The clarification-merge tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-DEF-MRG): ``clarification_worklist``,
``check_clarifications`` and ``test_mappings_of_backlinks`` over the
documents of ``clarification_cases.json``. The case file is built by the Dart
reference (``tom_som_dart_runtime/test/clarification_case_runner.dart``) and
replayed here as it replays it: every case's outcome against its ``expect``
(compact JSON, key order included), every finding code and outcome covered,
and the log against ``golden/clarification/python.log`` and byte for byte
against ``dart.log``. ``UPDATE_CLARIFICATION=1`` (or ``UPDATE_CORPUS=1``)
rewrites ``python.log``.

Run alone with ``python3 tests/clarification_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_clarification_tier`).
"""

from __future__ import annotations

import json
import os
import sys
from typing import Any, Optional

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)  # tom_som_python_runtime
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)
if _PKG_ROOT not in sys.path:
    sys.path.insert(0, _PKG_ROOT)

from embedded_case_runner import Check, run_standalone  # noqa: E402
from impact_set_case_runner import replay_cases, write_and_check_log  # noqa: E402
from release_case_runner import ReleaseCaseContext  # noqa: E402

from tom_som_runtime import SpecDocument, SpecModel  # noqa: E402
from tom_som_runtime.release.spec_impact_set import SpecImpactTestMapping  # noqa: E402
from tom_som_runtime.release.spec_major_baseline import (  # noqa: E402
    SpecClarificationFindingCode,
    SpecClarificationOutcome,
    check_clarifications,
    clarification_worklist,
    test_mappings_of_backlinks,
)

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "clarification")

#: The log format version.
_LOG_FORMAT = 1


def _nstr(m: Any, key: str) -> Optional[str]:
    v = m.get(key) if isinstance(m, dict) else None
    return None if v is None else str(v)


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def _mappings(v: Any) -> list:
    return [
        SpecImpactTestMapping(t["test"], [str(x) for x in _list(t.get("sections"))]) for t in _list(v)
    ]


def _documents(ctx: ReleaseCaseContext, files: list, edits: list) -> dict[str, SpecDocument]:
    docs = {f.split("/")[-1]: ctx.load(f) for f in files}
    for e in edits:
        d = docs[e["document"]]
        p = e["path"]
        op = e["op"]
        if op == "formField":
            d.set_form_field(p, e["field"], e["value"])
        elif op == "clear":
            d.remove_values_under(p)
        elif op == "addItem":
            d.add_list_item(p, e["sectionId"])
        elif op == "removeItem":
            d.remove_list_item(p)
        else:
            raise ValueError(f"unknown edit {op}")
    return docs


def run_clarification_case(c: dict, ctx: ReleaseCaseContext, files: list) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    backlinks = c.get("backlinks")
    tests = (
        test_mappings_of_backlinks(backlinks)
        if isinstance(backlinks, dict)
        else _mappings(c.get("tests"))
    )
    edits = _list(c.get("edits"))
    out: dict[str, Any] = {}
    if isinstance(backlinks, dict):
        out["tests"] = [{"test": t.test, "sections": t.sections} for t in tests]
    kind = c["kind"]
    if kind == "worklist":
        out["worklist"] = clarification_worklist(
            _documents(ctx, files, edits), tests=tests, change_item=_nstr(c, "changeItem")
        ).to_json()
    elif kind == "check":
        wb = c.get("worklistBacklinks")
        worklist = json.loads(
            json.dumps(
                clarification_worklist(
                    _documents(ctx, files, []),
                    tests=(
                        test_mappings_of_backlinks(wb)
                        if isinstance(wb, dict)
                        else _mappings(c.get("worklistTests"))
                    ),
                ).to_json()
            )
        )
        for d in _list(c.get("decisions")):
            for it in worklist.get("items") or []:
                for x in it.get("clarifications") or []:
                    if x.get("sectionId") == d["sectionId"]:
                        x["decision"] = d.get("decision")
                        x["reason"] = d.get("reason")
        out["check"] = check_clarifications(
            _documents(ctx, files, edits), worklist, tests=tests
        ).to_json()
    else:
        raise ValueError(f"unknown kind {kind}")
    return out


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def _s(v: Any) -> str:
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


def _opt(v: Any) -> str:
    return "-" if v is None else _esc(_s(v))


def _joined(v: Any) -> str:
    lst = [_s(x) for x in _list(v)]
    return "-" if not lst else _esc(",".join(lst))


def _fields(v: Any) -> str:
    if not isinstance(v, dict) or not v:
        return "-"
    return _esc("; ".join(f"{_s(k)}={_s(x)}" for k, x in v.items()))


def clarification_log(cases: list, expects: list) -> str:
    """The log of every case, as ``clarificationLog`` of the Dart runner
    writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM clarification merge — corpus/clarification_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['kind']}\t{_esc(c['name'])}")
        for t in _list(e.get("tests")):
            w(f"TEST\t{_esc(_s(t.get('test')))}\t{_joined(t.get('sections'))}")
        wl = e.get("worklist")
        if isinstance(wl, dict):
            items = _list(wl.get("items"))
            count = sum(len(_list(it.get("clarifications"))) for it in items)
            w(f"WORKLIST\t{_opt(wl.get('changeItem'))}\t{len(items)}\t{count}")
            for it in items:
                w(
                    f"ITEM\t{_s(it.get('document'))}\t{_s(it.get('sectionId'))}\t{_s(it.get('path'))}\t"
                    f"{_opt(it.get('headline'))}\t{_fields(it.get('mainText'))}"
                )
                for x in _list(it.get("clarifications")):
                    w(
                        f"CLARIFICATION\t{_s(x.get('sectionId'))}\t{_s(x.get('kind'))}\t"
                        f"{_esc(_s(x.get('origin')))}\t{_joined(x.get('tests'))}\t{_fields(x.get('fields'))}"
                    )
                for g in _list(it.get("overlaps")):
                    w(f"OVERLAP\t{_joined(g)}")
        k = e.get("check")
        if isinstance(k, dict):
            for o in _list(k.get("clarifications")):
                w(f"OUTCOME\t{_s(o.get('document'))}\t{_s(o.get('sectionId'))}\t{_s(o.get('outcome'))}")
            for f in _list(k.get("findings")):
                w(
                    f"FINDING\t{_s(f.get('code'))}\t{_s(f.get('document'))}\t{_s(f.get('sectionId'))}\t"
                    f"{_opt(f.get('test'))}\t{_esc(_s(f.get('message')))}"
                )
    return "".join(b)


def run_clarification_tier(check: Check) -> None:
    """Replays ``clarification_cases.json``: each case against its
    ``expect``, every finding code and outcome covered, and the log against
    ``python.log`` (rewritten with ``UPDATE_CLARIFICATION=1`` or
    ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "clarification_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(meta))
    files = [str(x) for x in _list(data.get("documents"))]
    cases = data["cases"]
    expects = replay_cases(
        check, "clarification", cases, lambda c: run_clarification_case(c, ctx, files)
    )

    codes: set[str] = set()
    outcomes: set[str] = set()
    for c in cases:
        k = c["expect"].get("check") or {}
        for f in _list(k.get("findings")):
            codes.add(str(f.get("code")))
        for o in _list(k.get("clarifications")):
            outcomes.add(str(o.get("outcome")))
    for what, all_, seen in (
        ("finding code", SpecClarificationFindingCode.VALUES, codes),
        ("outcome", SpecClarificationOutcome.VALUES, outcomes),
    ):
        missing = [x for x in all_ if x not in seen]
        extra = [x for x in seen if x not in all_]
        check(
            f"clarification.every {what} has a case",
            not missing and not extra,
            f"missing {', '.join(missing)}; unknown {', '.join(extra)}",
        )
    write_and_check_log(
        check,
        "clarification",
        _GOLDEN,
        clarification_log(cases, expects),
        ("UPDATE_CLARIFICATION", "UPDATE_CORPUS"),
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_clarification_tier, "clarification"))
