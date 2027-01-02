#!/usr/bin/env python3
"""The impact-set tier of the conformance corpus (RC-T4,
``tom_specs_release_cycles.md`` §RCY-PTH-P0): ``SpecImpactVerdicts.read``,
``read_impact_tests_map``, ``impact_set`` and ``impact_evaluation_markdown``.
The case file ``tom_som_conformance/corpus/impact_set_cases.json`` is built by
the Dart reference (``tom_som_dart_runtime/test/impact_set_case_runner.dart``)
and replayed here as it replays it.

Every case runs over the walk of the shared Demo document
(``spec_impact_walk`` over ``model.meta.json`` with ``state.json`` as
``Demo``), the area catalogue of ``codespecs_extract_cases.json`` and, when
the case says ``extracts: true``, its extracts of the same document. Every
case's outcome is compared with its ``expect`` (compact JSON, key order
included); every finding and refusal code must have a case; the log is
compared with ``golden/impact_set/python.log`` and byte for byte with
``dart.log``. ``UPDATE_IMPACT_SET=1`` (or ``UPDATE_CORPUS=1``) rewrites
``python.log``.

Run alone with ``python3 tests/impact_set_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_impact_set_tier`).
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

from embedded_case_runner import Check, first_diff, run_standalone  # noqa: E402

import tom_som_runtime.spec_codespecs_records  # noqa: E402,F401 - CodeSpecsExtract.from_yaml
from tom_som_runtime import SpecDocument, SpecModel  # noqa: E402
from tom_som_runtime.release.spec_impact_set import (  # noqa: E402
    SpecImpactFindingCode,
    SpecImpactSetRefusal,
    SpecImpactSetRefusalCode,
    SpecImpactVerdicts,
    impact_evaluation_markdown,
    impact_set,
    read_impact_tests_map,
)
from tom_som_runtime.spec_codespecs_extract import (  # noqa: E402
    CodeSpecsAreaCatalog,
    CodeSpecsExtract,
)
from tom_som_runtime.spec_embedded import write_embedded_yaml  # noqa: E402
from tom_som_runtime.spec_impact_walk import spec_impact_walk  # noqa: E402
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "impact_set")

#: The log format version.
_LOG_FORMAT = 1


class ImpactSetContext:
    """What every case runs over: the walk, the catalogue and the
    extracts."""

    def __init__(self, corpus: str) -> None:
        def read(name: str) -> Any:
            with open(os.path.join(corpus, name), encoding="utf-8") as fh:
                return json.load(fh)

        codespecs = read("codespecs_extract_cases.json")
        demo = SpecDocument()
        demo.load_json(read("state.json"))
        self.walk = spec_impact_walk(SpecModel.from_json(read("model.meta.json")), {"Demo": demo})
        self.catalog = CodeSpecsAreaCatalog.from_json(codespecs["catalog"])
        self.extracts = [CodeSpecsExtract.from_yaml(x["yaml"]) for x in codespecs["extracts"]]


def _opt_str(m: dict, key: str) -> Any:
    v = m.get(key)
    return v if isinstance(v, str) else None


def run_impact_set_case(c: dict, ctx: ImpactSetContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    try:
        verdicts = SpecImpactVerdicts.read(c["verdicts"])
        tests_text = _opt_str(c, "tests")
        tests = None if tests_text is None else read_impact_tests_map(tests_text)
        backlinks = c.get("backlinks")
        s = impact_set(
            walk=ctx.walk,
            verdicts=verdicts,
            catalog=ctx.catalog,
            extracts=ctx.extracts if c.get("extracts") is True else None,
            backlinks=backlinks if isinstance(backlinks, dict) else None,
            tests=tests,
            product=_opt_str(c, "product"),
            version=_opt_str(c, "version"),
        )
        return {
            "refused": None,
            "result": s.to_json(),
            "evaluation": impact_evaluation_markdown(
                verdicts, s, product=_opt_str(c, "product"), version=_opt_str(c, "version")
            ),
        }
    except SpecImpactSetRefusal as e:
        return {"refused": e.to_json(), "result": None, "evaluation": None}


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def impact_set_log(cases: list, expects: list) -> str:
    """The log of every case, as ``impactSetLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM impact set — corpus/impact_set_cases.json.")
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
        for f in result.get("findings") or []:
            w(f"FINDING\t{_esc(json_text(f))}")
        s = result.get("set")
        w(f"SET\t{'-' if s is None else _esc(write_embedded_yaml(s))}")
        w(f"EVALUATION\t{_esc(e.get('evaluation'))}")
    return "".join(b)


def write_and_check_log(check: Check, tier: str, golden: str, log: str, envs: tuple) -> None:
    """Writes ``python.log`` when one of *envs* is ``1``, then checks *log*
    against it and, byte for byte, against ``dart.log``."""
    own_path = os.path.join(golden, "python.log")
    if any(os.environ.get(e) == "1" for e in envs):
        os.makedirs(golden, exist_ok=True)
        with open(own_path, "w", encoding="utf-8", newline="") as fh:
            fh.write(log)
    own = None
    if os.path.exists(own_path):
        with open(own_path, encoding="utf-8", newline="") as fh:
            own = fh.read()
    name = os.path.basename(golden)
    check(
        f"{tier}.log == golden/{name}/python.log",
        own == log,
        f"python.log is missing ({envs[0]}=1 writes it)" if own is None else first_diff(log, own),
    )
    with open(os.path.join(golden, "dart.log"), encoding="utf-8", newline="") as fh:
        dart = fh.read()
    check(f"{tier}.log == golden/{name}/dart.log", log == dart, first_diff(log, dart))


def replay_cases(check: Check, tier: str, cases: list, run: Any) -> list:
    """Replays *cases* with *run*, each against its ``expect``; answers the
    outcomes as the corpus would hold them (``{}`` for one that threw)."""
    expects: list = []
    for c in cases:
        name = f"{tier}.{c['name']}"
        try:
            got = json_text(run(c))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, f"got {got} want {want}")
        expects.append(json.loads(got))
    return expects


def run_impact_set_tier(check: Check) -> None:
    """Replays ``impact_set_cases.json``: each case against its ``expect``,
    the coverage of the finding and refusal codes, and the log against
    ``python.log`` (rewritten with ``UPDATE_IMPACT_SET=1`` or
    ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "impact_set_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    ctx = ImpactSetContext(_CORPUS)
    cases = data["cases"]
    expects = replay_cases(check, "impactSet", cases, lambda c: run_impact_set_case(c, ctx))

    findings: set[str] = set()
    refusals: set[str] = set()
    for c in cases:
        e = c["expect"]
        r = e.get("refused")
        if isinstance(r, dict):
            refusals.add(r["code"])
        for f in (e.get("result") or {}).get("findings") or []:
            findings.add(f["code"])
    check(
        "impactSet.coverage.findingCodes",
        findings == set(SpecImpactFindingCode.VALUES),
        ",".join(sorted(findings)),
    )
    check(
        "impactSet.coverage.refusalCodes",
        refusals == set(SpecImpactSetRefusalCode.VALUES),
        ",".join(sorted(refusals)),
    )
    write_and_check_log(
        check,
        "impactSet",
        _GOLDEN,
        impact_set_log(cases, expects),
        ("UPDATE_IMPACT_SET", "UPDATE_CORPUS"),
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_impact_set_tier, "impact-set"))
