#!/usr/bin/env python3
"""The defect-criteria tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-DEF-CLA): ``spec_criteria`` over the
Blueprint of ``defect_criteria_cases.json``, each case's edits applied first.
The case file is built by the Dart reference
(``tom_som_dart_runtime/test/defect_criteria_case_runner.dart``) and replayed
here as it replays it: every case's outcome against its ``expect``, every
criterion list kind covered, and the log against
``golden/defect_criteria/python.log`` and byte for byte against ``dart.log``.
``UPDATE_DEFECT_CRITERIA=1`` (or ``UPDATE_CORPUS=1``) rewrites
``python.log``.

Run alone with ``python3 tests/defect_criteria_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_defect_criteria_tier`).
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

from embedded_case_runner import Check, run_standalone  # noqa: E402
from impact_set_case_runner import replay_cases, write_and_check_log  # noqa: E402

from tom_som_runtime import SpecDocument, SpecModel, build_som_meta_tree  # noqa: E402
from tom_som_runtime.release.spec_defect_tools import (  # noqa: E402
    K_CRITERION_LISTS,
    spec_criteria,
)

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "defect_criteria")


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def run_defect_criteria_case(c: dict, model: SpecModel, file: str) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    with open(os.path.join(_CORPUS, file), encoding="utf-8") as fh:
        d = SpecDocument.from_yaml(fh.read(), build_som_meta_tree(model, "D00SolutionBlueprint"))
    for e in _list(c.get("edits")):
        p = e["path"]
        op = e["op"]
        if op == "formField":
            d.set_form_field(p, e["field"], e["value"])
        elif op == "clear":
            d.remove_values_under(p)
        else:
            raise ValueError(f"unknown edit {op}")
    criteria = spec_criteria({"defect_criteria.sbp.tomspecs.yaml": d})
    return {
        "criteria": [x.to_json() for x in criteria],
        "clarifications": [x.section_id for x in criteria if x.is_clarification],
    }


def _opt(v: Any) -> str:
    return "-" if v is None else str(v)


def defect_criteria_log(cases: list, expects: list) -> str:
    """The log of every case, as ``defectCriteriaLog`` of the Dart runner
    writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM defect tools, the document side — corpus/defect_criteria_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w("FORMAT\t1")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['name']}")
        for x in _list(e.get("criteria")):
            w(
                f"CRITERION\t{x['document']}\t{x['sectionId']}\t{x['kind']}\t"
                f"{x['itemId']}\t{_opt(x.get('origin'))}"
            )
        cl = _list(e.get("clarifications"))
        w(f"CLARIFICATIONS\t{'-' if not cl else ','.join(str(x) for x in cl)}")
    return "".join(b)


def run_defect_criteria_tier(check: Check) -> None:
    """Replays ``defect_criteria_cases.json``; *check* records each
    verdict."""
    with open(os.path.join(_CORPUS, "defect_criteria_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        model = SpecModel.from_json(json.load(fh))
    file = data["document"]
    cases = data["cases"]
    expects = replay_cases(
        check, "defect_criteria", cases, lambda c: run_defect_criteria_case(c, model, file)
    )
    kinds = {x["kind"] for c in cases for x in _list(c["expect"].get("criteria"))}
    missing = [k for k in dict.fromkeys(K_CRITERION_LISTS.values()) if k not in kinds]
    check(
        "defect_criteria.every criterion list kind has a case",
        not missing,
        f"missing {', '.join(missing)}",
    )
    write_and_check_log(
        check,
        "defect_criteria",
        _GOLDEN,
        defect_criteria_log(cases, expects),
        ("UPDATE_DEFECT_CRITERIA", "UPDATE_CORPUS"),
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_defect_criteria_tier, "defect criteria"))
