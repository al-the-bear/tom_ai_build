#!/usr/bin/env python3
"""The release-views tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-MRK-HDG): ``release_view`` and
``spec_trace`` over the Blueprint of ``release_views_cases.json``. The case
file is built by the Dart reference
(``tom_som_dart_runtime/test/release_views_case_runner.dart``) and replayed
here as it replays it: every case's outcome against its ``expect`` (compact
JSON, key order included), every view and trace state covered, and the log
against ``golden/release_views/python.log`` and byte for byte against
``dart.log``. ``UPDATE_RELEASE_VIEWS=1`` (or ``UPDATE_CORPUS=1``) rewrites
``python.log``.

Run alone with ``python3 tests/release_views_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_release_views_tier`).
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

from tom_som_runtime import SpecDocument, SpecModel, build_som_meta_tree  # noqa: E402
from tom_som_runtime.release.spec_impact_set import SpecImpactTestMapping  # noqa: E402
from tom_som_runtime.release.spec_major_baseline import spec_item_id_of  # noqa: E402
from tom_som_runtime.release.spec_release import (  # noqa: E402
    SpecChangeItem,
    SpecDefectDetail,
    SpecEvidenceRun,
)
from tom_som_runtime.release.spec_release_views import (  # noqa: E402
    K_TRACE_STRIP_COLUMNS,
    SpecReleaseViewState,
    SpecTraceExtractEntry,
    SpecTraceRoute,
    SpecTraceRun,
    SpecTraceState,
    release_view,
    spec_trace,
)

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "release_views")

#: The log format version.
_LOG_FORMAT = 1


def _nstr(m: Any, key: str) -> Optional[str]:
    v = m.get(key) if isinstance(m, dict) else None
    return None if v is None else str(v)


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def release_view_kept(doc: SpecDocument) -> list:
    """The items *doc* keeps, in path order, with their headlines."""
    out = []
    for lst in sorted(doc.list_paths):
        for item in doc.list_items(lst):
            out.append({"path": item, "id": spec_item_id_of(doc, item), "headline": doc.headline(item)})
    return out


def run_release_views_case(c: dict, model: SpecModel, doc_file: str) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    with open(os.path.join(_CORPUS, doc_file), encoding="utf-8") as fh:
        doc = SpecDocument.from_yaml(fh.read(), build_som_meta_tree(model, "D00SolutionBlueprint"))
    docs = {"release_views.sbp.tomspecs.yaml": doc}
    if c["kind"] == "view":
        v = release_view(
            docs,
            features=[str(x) for x in _list(c.get("features"))],
            later=c["later"],
            path=_nstr(c, "path"),
        )
        out = v.to_json()
        out["documents"] = {k: release_view_kept(d) for k, d in v.documents.items()}
        return out

    def given(key: str) -> Optional[list]:
        v = c.get(key)
        return None if v is None else _list(v)

    routes = given("routes")
    extracts = given("extracts")
    tests = given("tests")
    runs = given("runs")
    backlinks = c.get("backlinks")
    phase = c.get("phase")
    trace = spec_trace(
        docs,
        item=_nstr(c, "item"),
        section=_nstr(c, "section"),
        routes=None
        if routes is None
        else [SpecTraceRoute(r["path"], r["area"], r["irDocument"]) for r in routes],
        extracts=None
        if extracts is None
        else [SpecTraceExtractEntry(e["area"], e["path"], e["sectionId"]) for e in extracts],
        backlinks=backlinks if isinstance(backlinks, dict) else None,
        tests=None
        if tests is None
        else [SpecImpactTestMapping(t["test"], [str(x) for x in _list(t.get("sections"))]) for t in tests],
        runs=None if runs is None else [SpecTraceRun(r["test"], r["result"]) for r in runs],
        phase=None if phase is None else int(phase),
        change_items=[
            SpecChangeItem(
                path="",
                id=i["id"],
                category=_nstr(i, "category"),
                defect=SpecDefectDetail(
                    path="",
                    evidence=[
                        SpecEvidenceRun(path="", id="", side=_nstr(e, "side"), result=_nstr(e, "result"))
                        for e in _list(i.get("evidence"))
                    ],
                ),
            )
            for i in _list(c.get("changeItems"))
        ],
    )
    return trace.to_json()


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def _opt(v: Any) -> str:
    return "-" if v is None else _esc(str(v))


def _ids(v: Any) -> str:
    if not isinstance(v, list):
        return str(v)
    return "-" if not v else ",".join(str(x) for x in v)


def release_views_log(cases: list, expects: list) -> str:
    """The log of every case, as ``releaseViewsLog`` of the Dart runner
    writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM release views and traces — corpus/release_views_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['kind']}\t{c['name']}")
        if c["kind"] == "view":
            w(f"FEATURES\t{_ids(e.get('features'))}")
            w(f"DEFERRED\t{_ids(e.get('deferred'))}")
            for x in _list(e.get("items")):
                w(f"ITEM\t{x['document']}\t{x['id']}\t{x['state']}\t{_ids(x.get('features'))}")
            docs = e.get("documents")
            if isinstance(docs, dict):
                for name, kept in docs.items():
                    for x in _list(kept):
                        w(f"KEPT\t{name}\t{x['id']}\t{_opt(x.get('headline'))}")
            continue
        for s in _list(e.get("sections")):
            w(f"SECTION\t{s['document']}\t{s['path']}\t{s['sectionId']}\t{_ids(s.get('changeItems'))}")
        areas = e.get("areas")
        w(f"ITEMS\t{_ids(e.get('items'))}")
        if isinstance(areas, list):
            text = "-" if not areas else ",".join(f"{a['area']}:{a['irDocument']}" for a in areas)
        else:
            text = str(areas)
        w(f"AREAS\t{text}")
        w(f"EXTRACTS\t{_ids(e.get('extractAreas'))}")
        w(f"CODE\t{_ids(e.get('code'))}")
        w(f"TESTS\t{_ids(e.get('tests'))}")
        strip = e.get("strip") or {}
        w("STRIP\t" + ",".join(f"{k}={strip.get(k)}" for k in K_TRACE_STRIP_COLUMNS))
    return "".join(b)


def run_release_views_tier(check: Check) -> None:
    """Replays ``release_views_cases.json``; *check* records each
    verdict."""
    with open(os.path.join(_CORPUS, "release_views_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        model = SpecModel.from_json(json.load(fh))
    doc_file = data["document"]
    cases = data["cases"]
    expects = replay_cases(
        check, "release_views", cases, lambda c: run_release_views_case(c, model, doc_file)
    )

    views: set[str] = set()
    traces: set[str] = set()
    for c in cases:
        e = c["expect"]
        if c["kind"] == "view":
            views.update(x["state"] for x in _list(e.get("items")))
        elif isinstance(e.get("strip"), dict):
            traces.update(str(v) for v in e["strip"].values())
    for what, all_, seen in (
        ("view state", SpecReleaseViewState.VALUES, views),
        ("trace state", SpecTraceState.VALUES, traces),
    ):
        missing = [x for x in all_ if x not in seen]
        check(f"release_views.every {what} has a case", not missing, f"missing {', '.join(missing)}")
    write_and_check_log(
        check,
        "release_views",
        _GOLDEN,
        release_views_log(cases, expects),
        ("UPDATE_RELEASE_VIEWS", "UPDATE_CORPUS"),
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_release_views_tier, "release views"))
