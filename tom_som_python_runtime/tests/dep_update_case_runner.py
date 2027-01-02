#!/usr/bin/env python3
"""The dependency-update tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-DEP-BAC, §RCY-DEP-UPD; ``tomspecs
:spec-dep-update``): :func:`plan_dependency_update` and
:func:`apply_dependency_update`. The case file
``tom_som_conformance/corpus/dep_update_cases.json`` (model
``dep_update.meta.json``; documents the release tier's Blueprint,
``dep_update/dep_update.prm.tomspecs.yaml`` and the dependency-check tier's
integration specification) is built by the Dart reference
(``tom_som_dart_runtime/test/dep_update_case_runner.dart``) and replayed here
as it replays it.

A case: ``name``; ``documents`` and ``edits``; ``todos``; ``options``
(``ownerQuest``, ``prmSource``, ``interfaceBodies``, ``providerReleases``,
``phaseDates``, ``integrationAt``, ``gate``, ``applied``, ``rawDepch``);
``expect`` ``{refused}`` or ``{plan, depch}``.

Every case's outcome is compared with its ``expect`` (compact JSON, key order
included); every provider kind is filed and every proposal kind proposed; the
log is compared with the committed ``golden/dep_update/python.log`` and byte
for byte with ``dart.log``. ``UPDATE_DEP_UPDATE=1`` (or ``UPDATE_CORPUS=1``)
rewrites ``python.log`` from the outcomes.

Run alone with ``python3 tests/dep_update_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_dep_update_tier`).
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
from tom_som_runtime.release.spec_dep_check import SpecDepTodo  # noqa: E402
from tom_som_runtime.release.spec_dep_update import (  # noqa: E402
    SpecDepProposalKind,
    SpecDepUpdateRefusal,
    apply_dependency_update,
    plan_dependency_update,
)
from tom_som_runtime.release.spec_release import SpecRelease  # noqa: E402
from tom_som_runtime.spec_document_set import SpecDocumentSet  # noqa: E402
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "dep_update")

_IIS = "dep_check.iis.tomspecs.yaml"
_PRM = "dep_update.prm.tomspecs.yaml"
_DEPCH = "PRM/dependencyChanges/content"


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def _strs(v: Any) -> list[str]:
    return [str(x) for x in _list(v)]


def _dict(v: Any) -> dict:
    return v if isinstance(v, dict) else {}


def _strings(v: Any) -> dict[str, str]:
    return {str(k): str(x) for k, x in _dict(v).items()}


def run_dep_update_case(c: dict, ctx: ReleaseCaseContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    docs = ctx.documents(_strs(c.get("documents")), _list(c.get("edits")))
    o = _dict(c.get("options"))
    # A block a person edited that no longer reads: stored as written, past
    # the checks set_content makes (the Markdown reader keeps such a block).
    raw = o.get("rawDepch")
    if isinstance(raw, str):
        prm = docs[_PRM]
        data = prm.to_json()
        content = dict(data.get("content") or {})
        content[_DEPCH] = raw
        data["content"] = content
        prm.load_json(data)
    release = SpecRelease.read(SpecDocumentSet(ctx.model, docs))
    if release is None:
        raise ValueError("a set without a PRM")
    at = {}
    for commit, side in _dict(o.get("integrationAt")).items():
        d = ctx.documents(_strs(side.get("documents")), _list(side.get("edits")))
        at[str(commit)] = d[_IIS]
    gate = o.get("gate")
    options: dict[str, Any] = {
        "todos": [SpecDepTodo.from_json(t) for t in _list(c.get("todos"))],
        "owner_quest": str(o.get("ownerQuest")),
        "prm_source": str(o.get("prmSource")),
        "interface_bodies": _strings(o.get("interfaceBodies")),
        "provider_releases": _strings(o.get("providerReleases")),
        "phase_dates": _strings(o.get("phaseDates")),
        "gate": gate if isinstance(gate, str) else None,
        "integration_at": at,
    }
    try:
        applied = o.get("applied")
        result = (
            apply_dependency_update(release, applied, **options)
            if isinstance(applied, dict)
            else plan_dependency_update(release, **options)
        )
    except SpecDepUpdateRefusal as e:
        return {"refused": {"code": e.code}}
    prm = docs[_PRM]
    result.write_to(prm, ctx.model)
    return {"plan": result.plan.to_json(), "depch": prm.content(release.dependency_changes_path)}


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t")


def _dash(v: Any) -> str:
    return "-" if v is None else str(v)


def _utf16_len(s: str) -> int:
    return len(s.encode("utf-16-le")) // 2


def _short(v: Any) -> Any:
    """A plan entry as the log writes it: a body by its length (in UTF-16
    code units, as Dart counts it)."""
    if isinstance(v, dict):
        out = {}
        for k, x in v.items():
            if k in ("body", "ours", "theirs"):
                out[k] = f"<{_utf16_len(x)} chars>" if isinstance(x, str) else x
            else:
                out[k] = _short(x)
        return out
    if isinstance(v, list):
        return [_short(x) for x in v]
    return v


def dep_update_log(cases: list, expects: list) -> str:
    """The log of every case, as ``depUpdateLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM dependency update — corpus/dep_update_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w("FORMAT\t1")
    for i, c in enumerate(cases):
        w(f"CASE\t{i}\t{c['name']}")
        e = _dict(expects[i])
        refused = e.get("refused")
        if refused is not None:
            w(f"REFUSED\t{_dict(refused).get('code')}")
            continue
        plan = _dict(e.get("plan"))
        for tag, key in (
            ("C", "create"),
            ("U", "update"),
            ("P", "place"),
            ("PR", "proposals"),
            ("M", "messages"),
            ("W", "prmWrites"),
        ):
            for x in _list(plan.get(key)):
                w(f"{tag}\t{json_text(_short(x))}")
        for f in _list(_dict(plan.get("check")).get("findings")):
            w(f"F\t{f.get('code')}\t{_dash(f.get('entry'))}\t{_dash(f.get('todo'))}\t{_dash(f.get('side'))}")
        w(f"D\t{json_text(plan.get('derived'))}")
        depch = e.get("depch")
        w(f"T\t{_esc('' if depch is None else str(depch))}")
    return "".join(b)


def _first_diff(a: str, b: str) -> str:
    la = a.split("\n")
    lb = b.split("\n")
    for i in range(max(len(la), len(lb))):
        x = la[i] if i < len(la) else None
        y = lb[i] if i < len(lb) else None
        if x != y:
            return f"line {i + 1}: got {x!r} want {y!r}"
    return "equal"


def run_dep_update_tier(check: Check) -> None:
    """Replays ``dep_update_cases.json``: each case against its ``expect``,
    every provider kind filed and every proposal kind proposed, and the log
    against ``python.log`` (rewritten with ``UPDATE_DEP_UPDATE=1`` or
    ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "dep_update_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(json.load(fh)))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"dep_update.{c['name']}"
        try:
            got = json_text(run_dep_update_case(c, ctx))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, _first_diff(got.replace(',"', ',\n"'), want.replace(',"', ',\n"')))
        expects.append(json.loads(got))

    roles: set[str] = set()
    kinds: set[str] = set()
    for c in cases:
        plan = _dict(_dict(c.get("expect")).get("plan"))
        for x in _list(plan.get("create")):
            roles.add(str(_dict(x).get("role")))
        for x in _list(plan.get("proposals")):
            kinds.add(str(_dict(x).get("kind")))
    want_roles = ["candidate", "group", "change", "pullRequest", "recheck", "negotiation", "watch", "request"]
    check(
        "dep_update.every provider kind is filed",
        all(r in roles for r in want_roles),
        f"missing {', '.join(r for r in want_roles if r not in roles)}",
    )
    check(
        "dep_update.every proposal kind is proposed",
        all(k in kinds for k in SpecDepProposalKind.VALUES),
        f"missing {', '.join(k for k in SpecDepProposalKind.VALUES if k not in kinds)}",
    )

    log = dep_update_log(cases, expects)
    if os.environ.get("UPDATE_CORPUS") == "1":
        os.makedirs(_GOLDEN, exist_ok=True)
        with open(os.path.join(_GOLDEN, "python.log"), "w", encoding="utf-8", newline="") as fh:
            fh.write(log)
    check_log(check, "dep_update", _GOLDEN, log, "UPDATE_DEP_UPDATE")


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_dep_update_tier, "dependency update"))
