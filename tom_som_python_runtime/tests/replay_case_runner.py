#!/usr/bin/env python3
"""The replay tier of the conformance corpus (``tom_specs_release_cycles.md``
§RCY-PAR-REP): :func:`replay`, :func:`owe_replay` and
:func:`owed_replay_states` over ``tom_som_conformance/corpus/replay_cases.json``,
replayed as the Dart reference (``tom_som_dart_runtime/test/replay_case_runner.dart``)
replays it: every case's outcome against its ``expect``, every refusal code,
``alreadyOwed`` and both settlement states covered, and the log —
``golden/replay/python.log`` — against the committed file and byte for byte
against ``dart.log``.

``UPDATE_REPLAY=1`` (or ``UPDATE_CORPUS=1``) rewrites ``python.log``.

Run alone with ``python3 tests/replay_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_replay_tier`).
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
from release_case_runner import ReleaseCaseContext  # noqa: E402
from release_folder_case_runner import load_release_document  # noqa: E402

from tom_som_runtime import (  # noqa: E402
    SpecDocument,
    SpecDocumentSet,
    SpecModel,
    SpecRelease,
    yaml_encode,
)
from tom_som_runtime.release.spec_release_folder import (  # noqa: E402
    SpecReleaseFolderBase,
    SpecReleaseFolderRefusal,
)
from tom_som_runtime.release.spec_replay import (  # noqa: E402
    SpecReplayRefusal,
    SpecReplayRefusalCode,
    owe_replay,
    owed_replay_states,
    replay,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "replay")

#: The log format version.
_LOG_FORMAT = 1


def _opt_str(m: Any, key: str) -> Optional[str]:
    v = m.get(key) if isinstance(m, dict) else None
    return v if isinstance(v, str) else None


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def _yaml(ctx: ReleaseCaseContext, doc: SpecDocument) -> str:
    root = next((r for r in ctx.model.roots if doc.has_values_under(r.section_id)), None)
    if root is None:
        raise ValueError("a document without a root")
    return yaml_encode(doc, ctx.tree(root.type))


def _read(ctx: ReleaseCaseContext, d: dict) -> SpecRelease:
    r = SpecRelease.read(SpecDocumentSet(ctx.model, [(d["name"], load_release_document(ctx, d))]))
    if r is None:
        raise ValueError("a release without a PRM")
    return r


def _refused(r: dict, source: str) -> dict:
    return {
        "refused": {
            "source": source,
            "code": r["code"],
            "concerns": r["concerns"],
            "message": r["message"],
        },
        "result": None,
        "prm": None,
    }


def run_replay_case(c: dict, ctx: ReleaseCaseContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    kind = c["kind"]
    if kind == "replay":
        request = c["request"]
        o = c["onto"]
        select = request.get("select")
        try:
            r = replay(
                ctx.model,
                items=load_release_document(ctx, c["items"]),
                onto=SpecReleaseFolderBase(
                    documents={d["name"]: load_release_document(ctx, d) for d in _list(o.get("documents"))},
                    prm_name=o["prm"]["name"],
                    prm=load_release_document(ctx, o["prm"]),
                ),
                version=request["version"],
                line=_opt_str(request, "line"),
                select=[str(x) for x in select] if isinstance(select, list) else None,
                releases=[_read(ctx, d) for d in _list(c.get("releases"))],
            )
        except SpecReplayRefusal as e:
            return _refused(e.to_json(), "replay")
        except SpecReleaseFolderRefusal as e:
            return _refused(e.to_json(), "folder")
        return {"refused": None, "result": r.to_json(), "prm": _yaml(ctx, r.folder.prm)}
    if kind == "owe":
        try:
            r = owe_replay(
                ctx.model,
                release=load_release_document(ctx, c["release"]),
                items=load_release_document(ctx, c["items"]),
                date=_opt_str(c, "date"),
            )
        except SpecReplayRefusal as e:
            return _refused(e.to_json(), "replay")
        return {"refused": None, "result": r.to_json(), "prm": _yaml(ctx, r.prm)}
    if kind == "states":
        return {
            "states": [
                s.to_json()
                for s in owed_replay_states(
                    _read(ctx, c["release"]), [_read(ctx, d) for d in _list(c.get("product"))]
                )
            ]
        }
    raise ValueError(f"unknown case kind {kind}")


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def _opt(v: Any) -> str:
    return "-" if v is None else _esc(str(v))


def _js(v: Any) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


def replay_log(cases: list, expects: list) -> str:
    """The log of every case, as ``replayLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM replays — corpus/replay_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        kind = c["kind"]
        w(f"CASE\t{i}\t{kind}\t{c['name']}")
        if kind == "states":
            for s in _list(e.get("states")):
                by = _list(s.get("settledBy"))
                w(
                    f"STATE\t{_opt((s.get('owed') or {}).get('version'))}\t{_js(s.get('settled'))}\t"
                    f"{'-' if not by else _esc(','.join(by))}"
                )
            continue
        r = e.get("refused")
        if isinstance(r, dict):
            w(f"REFUSED\t{r.get('source')}\t{r.get('code')}\t{_opt(r.get('concerns'))}\t{_opt(r.get('message'))}")
            continue
        w(f"RESULT\t{_esc(json_text(e.get('result')))}")
        w(f"PRM\t{_esc(str(e.get('prm')))}")
    return "".join(b)


def run_replay_tier(check: Check) -> None:
    """Replays ``replay_cases.json``: each case against its ``expect``, the
    refusal codes, ``alreadyOwed`` and both settlement states covered, and
    the log against ``python.log`` (rewritten with ``UPDATE_REPLAY=1`` or
    ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "replay_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(meta))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"replay.{c['name']}"
        try:
            got = json_text(run_replay_case(c, ctx))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, f"got {got} want {want}")
        expects.append(json.loads(got))

    codes: set[str] = set()
    already_owed = False
    settled: set[str] = set()
    for c in cases:
        e = c["expect"]
        r = e.get("refused")
        if isinstance(r, dict) and r.get("source") == "replay":
            codes.add(str(r.get("code")))
        res = e.get("result")
        if isinstance(res, dict) and res.get("alreadyOwed") is True:
            already_owed = True
        if c["kind"] == "states":
            for s in _list(e.get("states")):
                settled.add(_js(s.get("settled")))
    missing = [x for x in SpecReplayRefusalCode.VALUES if x not in codes]
    check("replay.every refusal code has a case", not missing, f"missing {', '.join(missing)}")
    check("replay.an alreadyOwed case", already_owed, "no case answers alreadyOwed")
    check(
        "replay.a settled and an open owed replay",
        settled == {"true", "false"},
        f"settled values {', '.join(settled)}",
    )

    env = "UPDATE_CORPUS" if os.environ.get("UPDATE_CORPUS") == "1" else "UPDATE_REPLAY"
    check_log(check, "replay", _GOLDEN, replay_log(cases, expects), env)


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_replay_tier, "replay"))
