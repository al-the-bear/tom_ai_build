#!/usr/bin/env python3
"""The section-history tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-MRK-RND; the change report format,
``tom_specs_model/doc/tom_specs_change_report.md``): ``release_change_marks_of``
and ``conflict_blocks_of`` (the text readers), ``SpecChangeReport.read`` and
``section_history``. The case file
``tom_som_conformance/corpus/section_history_cases.json`` is built by the Dart
reference (``tom_som_dart_runtime/test/section_history_case_runner.dart``) and
replayed here as it replays it.

The case file holds the round reports once, as ``reports`` ([{name, text}]);
a case names them by index. Case kinds: ``marks`` (texts → rows of the text,
its release change marks and its conflict blocks), ``read`` (a report →
refused or its data and sections) and ``history`` (reports, section, chain,
document → refused or the history and its document).

Every case's outcome is compared with its ``expect`` (compact JSON, key order
included); every refusal code must have a case; and the log is compared with
the committed ``golden/section_history/python.log`` and byte for byte with
``dart.log``. ``UPDATE_SECTION_HISTORY=1`` (or ``UPDATE_CORPUS=1``) rewrites
``python.log`` from the outcomes.

Run alone with ``python3 tests/section_history_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_section_history_tier`).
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

from embedded_case_runner import Check, check_log, run_standalone  # noqa: E402

from tom_som_runtime.release.spec_section_history import (  # noqa: E402
    SpecChangeReport,
    SpecSectionHistoryRefusal,
    SpecSectionHistoryRefusalCode,
    section_history,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402
from tom_som_runtime.spec_review_annotations import (  # noqa: E402
    conflict_blocks_of,
    release_change_marks_of,
)

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "section_history")

#: The log format version.
_LOG_FORMAT = 1


def _opt_str(m: dict, key: str) -> Optional[str]:
    v = m.get(key)
    return v if isinstance(v, str) else None


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def run_section_history_case(c: dict, reports: list) -> dict:
    """The outcome of case *c* over the case file's *reports*, as its
    ``expect``."""

    def report(i: int) -> SpecChangeReport:
        return SpecChangeReport.read(reports[i]["text"], reports[i]["name"])

    kind = c["kind"]
    if kind == "marks":
        return {
            "rows": [
                [t, [m.to_json() for m in release_change_marks_of(t)], conflict_blocks_of(t)]
                for t in _list(c.get("texts"))
            ]
        }
    if kind == "read":
        try:
            r = report(c["report"])
        except SpecSectionHistoryRefusal as e:
            return {"refused": e.to_json(), "report": None}
        return {
            "refused": None,
            "report": {
                "name": r.name,
                "data": r.data,
                "sections": [s.to_json() for s in r.sections],
            },
        }
    if kind == "history":
        try:
            h = section_history(
                [report(i) for i in _list(c.get("reports"))],
                section=c["section"],
                chain=_opt_str(c, "chain"),
                document=_opt_str(c, "document"),
            )
        except SpecSectionHistoryRefusal as e:
            return {"refused": e.to_json(), "result": None, "markdown": None}
        return {"refused": None, "result": h.to_json(), "markdown": h.markdown}
    raise ValueError(f"unknown case kind {kind}")


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def section_history_log(cases: list, expects: list) -> str:
    """The log of every case, as ``sectionHistoryLog`` of the Dart runner
    writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM section history — corpus/section_history_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        kind = c["kind"]
        w(f"CASE\t{i}\t{kind}\t{c['name']}")
        if kind == "marks":
            for r in _list(e.get("rows")):
                w(f"ROW\t{_esc(r[0])}\t{_esc(json_text(r[1]))}\t{_esc(json_text(r[2]))}")
        elif kind == "read":
            w(f"REFUSED\t{_esc(json_text(e.get('refused')))}")
            r = e.get("report")
            if r is not None:
                w(f"DATA\t{_esc(json_text(r.get('data')))}")
                w(f"SECTIONS\t{_esc(json_text(r.get('sections')))}")
        elif kind == "history":
            w(f"REFUSED\t{_esc(json_text(e.get('refused')))}")
            w(f"RESULT\t{_esc(json_text(e.get('result')))}")
            md = e.get("markdown")
            w(f"MARKDOWN\t{'-' if md is None else _esc(md)}")
    return "".join(b)


def run_section_history_tier(check: Check) -> None:
    """Replays ``section_history_cases.json``: each case against its
    ``expect``, the coverage of the refusal codes, and the log against
    ``python.log`` (rewritten with ``UPDATE_SECTION_HISTORY=1`` or
    ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "section_history_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    reports = _list(data.get("reports"))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"sectionHistory.{c['name']}"
        try:
            got = json_text(run_section_history_case(c, reports))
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
        r = c["expect"].get("refused")
        if isinstance(r, dict):
            codes.add(r["code"])
    check(
        "sectionHistory.coverage.refusalCodes",
        codes == set(SpecSectionHistoryRefusalCode.VALUES),
        ",".join(codes),
    )

    env = "UPDATE_CORPUS" if os.environ.get("UPDATE_CORPUS") == "1" else "UPDATE_SECTION_HISTORY"
    check_log(check, "section_history", _GOLDEN, section_history_log(cases, expects), env)


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_section_history_tier, "section-history"))
