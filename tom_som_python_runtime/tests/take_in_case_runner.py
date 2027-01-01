#!/usr/bin/env python3
"""The take-in tier of the conformance corpus (``tom_specs_release_cycles.md``
§RCY-PAR-TAK): :func:`take_in` over
``tom_som_conformance/corpus/take_in_cases.json``, replayed as the Dart
reference (``tom_som_dart_runtime/test/take_in_case_runner.dart``) replays it,
the documents built as the round-end tier builds them
(:func:`load_case_document`, mark edits included): every case's outcome
against its ``expect``, every refusal code and ``alreadyTakenIn`` covered,
every written document through YAML, and the log —
``golden/take_in/python.log`` — against the committed file and byte for byte
against ``dart.log``.

``UPDATE_TAKE_IN=1`` (or ``UPDATE_CORPUS=1``) rewrites ``python.log``.

Run alone with ``python3 tests/take_in_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_take_in_tier`).
"""

from __future__ import annotations

import json
import os
import sys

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
from tom_som_runtime.release.spec_take_in import (  # noqa: E402
    SpecTakeInRefusal,
    SpecTakeInRefusalCode,
    SpecTakeInSide,
    take_in,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "take_in")

#: The log format version.
_LOG_FORMAT = 1

#: The change time the marks record.
_AT = "2027-03-01T10:00+01:00"


def _list(v):
    return v if isinstance(v, list) else []


def _yaml(ctx: ChangeMarksContext, doc: SpecDocument) -> str:
    root = next(
        (r for r in ctx.model.roots if doc.has_values_under(r.section_id or r.type)), None
    )
    if root is None:
        raise ValueError("no root of the model")
    return yaml_encode(doc, ctx.tree(root.type))


def run_take_in_case(c: dict, ctx: ChangeMarksContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""

    def side(s: dict) -> SpecTakeInSide:
        return SpecTakeInSide(
            {"a.sbp.tomspecs.yaml": load_case_document(ctx, s["sbp"])},
            load_case_document(ctx, s["prm"]),
        )

    impact = c.get("impact")
    phase = c.get("phase")
    try:
        r = take_in(
            ctx.model,
            release=side(c["release"]),
            from_=side(c["from"]),
            base=side(c["base"]),
            others=[load_case_document(ctx, o) for o in _list(c.get("others"))],
            impact=impact if isinstance(impact, dict) else None,
            phase=phase if isinstance(phase, int) and not isinstance(phase, bool) else None,
            date="2027-03-01",
            author="alice",
            at=_AT,
            schemas=ctx.schemas,
        )
    except SpecTakeInRefusal as e:
        return {"refused": e.to_json(), "result": None, "documents": None, "prm": None}
    return {
        "refused": None,
        "result": r.to_json(),
        "documents": {n: _yaml(ctx, r.documents[n]) for n in r.changed},
        "prm": None if r.prm is None else _yaml(ctx, r.prm),
    }


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def take_in_log(cases: list, expects: list) -> str:
    """The log of every case, as ``takeInLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM take-in — corpus/take_in_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['name']}")
        r = e.get("refused")
        if isinstance(r, dict):
            w(f"REFUSED\t{r.get('code')}\t{_esc(str(r.get('message')))}")
            continue
        w(f"RESULT\t{_esc(json_text(e.get('result')))}")
        docs = e.get("documents")
        if isinstance(docs, dict):
            for k, v in docs.items():
                w(f"DOCUMENT\t{k}\t{_esc(str(v))}")
        prm = e.get("prm")
        w(f"PRM\t{_esc('-' if prm is None else str(prm))}")
    return "".join(b)


def run_take_in_tier(check: Check) -> None:
    """Replays ``take_in_cases.json``: each case against its ``expect``, the
    refusal codes and ``alreadyTakenIn`` covered, every written document
    through YAML, and the log against ``python.log`` (rewritten with
    ``UPDATE_TAKE_IN=1`` or ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "take_in_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ChangeMarksContext(_CORPUS, SpecModel.from_json(meta))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"takeIn.{c['name']}"
        try:
            got = json_text(run_take_in_case(c, ctx))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, f"got {got} want {want}")
        expects.append(json.loads(got))

    codes: set[str] = set()
    already = False
    for c in cases:
        e = c["expect"]
        r = e.get("refused")
        if isinstance(r, dict):
            codes.add(str(r.get("code")))
        res = e.get("result")
        if isinstance(res, dict) and res.get("alreadyTakenIn") is True:
            already = True
    missing = [x for x in SpecTakeInRefusalCode.VALUES if x not in codes]
    check("takeIn.every refusal code has a case", not missing, f"missing {', '.join(missing)}")
    check("takeIn.an alreadyTakenIn case", already, "no case answers alreadyTakenIn")

    for c in cases:
        e = c["expect"]
        yamls: list[tuple[str, str]] = []
        docs = e.get("documents")
        if isinstance(docs, dict):
            yamls.extend((str(k), str(v)) for k, v in docs.items())
        prm = e.get("prm")
        if isinstance(prm, str):
            yamls.append(("prm", prm))
        for k, yaml in yamls:
            name = f"takeIn.{c['name']}.yaml.{k}"
            try:
                tree = ctx.tree(ctx.root_of(yaml))
                again = yaml_encode(SpecDocument.from_yaml(yaml, tree), tree)
                check(name, again == yaml, first_diff(again, yaml))
            except Exception as err:  # noqa: BLE001 - reported as a failure
                check(name, False, f"threw {err!r}")

    env = "UPDATE_CORPUS" if os.environ.get("UPDATE_CORPUS") == "1" else "UPDATE_TAKE_IN"
    check_log(check, "takeIn", _GOLDEN, take_in_log(cases, expects), env)


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_take_in_tier, "take-in"))
