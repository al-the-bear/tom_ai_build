#!/usr/bin/env python3
"""The major-baseline tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-MAJ): ``major_baseline`` over the
documents of ``major_baseline_cases.json`` — the baseline entry written, the
previous major's revision entries dropped once reachable, every refusal. The
case file is built by the Dart reference
(``tom_som_dart_runtime/test/major_baseline_case_runner.dart``) and replayed
here as it replays it: every case's outcome against its ``expect`` (compact
JSON, key order included), every refusal code and document status covered,
and the log against ``golden/major_baseline/python.log`` and byte for byte
against ``dart.log``. ``UPDATE_MAJOR_BASELINE=1`` (or ``UPDATE_CORPUS=1``)
rewrites ``python.log``.

Run alone with ``python3 tests/major_baseline_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_major_baseline_tier`).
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

from tom_som_runtime import SpecDocument, SpecModel, SpecReleasePart  # noqa: E402
from tom_som_runtime.release.spec_major_baseline import (  # noqa: E402
    SpecBaselineStatus,
    SpecMajorBaselineRefusal,
    SpecMajorBaselineRefusalCode,
    major_baseline,
    spec_item_id_of,
)

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "major_baseline")

#: The log format version.
_LOG_FORMAT = 1


def _nstr(m: Any, key: str) -> Optional[str]:
    v = m.get(key) if isinstance(m, dict) else None
    return None if v is None else str(v)


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def _part(r: Any) -> SpecReleasePart:
    return SpecReleasePart(
        path="PRM/release/content",
        version=_nstr(r, "version"),
        kind=_nstr(r, "kind"),
        status=_nstr(r, "status"),
        tag=_nstr(r, "tag"),
    )


def revision_entries_of(doc: SpecDocument, lst: str) -> list:
    """The values of every entry of *lst* in *doc*: its id and form."""
    out = []
    for item in doc.list_items(lst):
        fields = {
            f: doc.form_field(f"{item}/content", f)
            for f in sorted(doc.form_field_names(f"{item}/content"))
        }
        out.append({"path": item, "id": spec_item_id_of(doc, item), "fields": fields})
    return out


def run_major_baseline_case(c: dict, ctx: ReleaseCaseContext, files: list) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    docs = {f.split("/")[-1]: ctx.load(f) for f in files}
    for e in _list(c.get("edits")):
        d = docs[e["document"]]
        p = e["path"]
        op = e["op"]
        if op == "formField":
            d.set_form_field(p, e["field"], e["value"])
        elif op == "clear":
            d.remove_values_under(p)
        elif op == "addItem":
            d.add_list_item(p, e["sectionId"])
        else:
            raise ValueError(f"unknown edit {op}")
    reachable = {str(x) for x in _list(c.get("reachable"))}
    try:
        r = major_baseline(
            ctx.model,
            documents=docs,
            release=_part(c.get("release")),
            previous=_part(c.get("previous")),
            reachable=lambda x: x in reachable,
            delivery_record=c["deliveryRecord"],
            date=c["date"],
            author=_nstr(c, "author"),
        )
    except SpecMajorBaselineRefusal as x:
        return {"refused": x.to_json()}
    written = {}
    for d in r.documents:
        w = r.written.get(d.name)
        if w is not None:
            written[d.name] = revision_entries_of(w, d.list)
    out = r.to_json()
    out["written"] = written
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


def major_baseline_log(cases: list, expects: list) -> str:
    """The log of every case, as ``majorBaselineLog`` of the Dart runner
    writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM history reset at a major — corpus/major_baseline_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['name']}")
        refused = e.get("refused")
        if isinstance(refused, dict):
            w(
                f"REFUSED\t{_s(refused.get('code'))}\t{_opt(refused.get('concerns'))}\t"
                f"{_esc(_s(refused.get('message')))}"
            )
            for x in _list(refused.get("entries")):
                w(f"UNREACHABLE\t{_s(x.get('document'))}\t{_s(x.get('id'))}\t{_opt(x.get('changeId'))}")
            continue
        entry = e.get("entry") or {}
        w(
            f"BASELINE\t{_s(e.get('major'))}\t{_s(e.get('release'))}\t{_s(e.get('previous'))}\t"
            f"{_s(e.get('tag'))}\t{_s(entry.get('id'))}"
        )
        w(
            f"ENTRY\t{_s(entry.get('version'))}\t{_s(entry.get('date'))}\t{_s(entry.get('changeId'))}\t"
            f"{_esc(_s(entry.get('summary')))}"
        )
        written = e.get("written") or {}
        for d in _list(e.get("documents")):
            w(
                f"DOCUMENT\t{_s(d.get('name'))}\t{_s(d.get('status'))}\t{_opt(d.get('entry'))}\t"
                f"{_opt(d.get('author'))}"
            )
            for x in _list(d.get("dropped")):
                w(f"DROPPED\t{_s(x.get('id'))}\t{_opt(x.get('version'))}\t{_opt(x.get('changeId'))}")
            for x in _list(written.get(_s(d.get("name")))):
                f = x.get("fields") or {}
                w(
                    f"KEPT\t{_s(x.get('id'))}\t{_opt(f.get('version'))}\t{_opt(f.get('author'))}\t"
                    f"{_opt(f.get('changeId'))}"
                )
    return "".join(b)


def run_major_baseline_tier(check: Check) -> None:
    """Replays ``major_baseline_cases.json``: each case against its
    ``expect``, every refusal code and document status covered, and the log
    against ``python.log`` (rewritten with ``UPDATE_MAJOR_BASELINE=1`` or
    ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "major_baseline_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(meta))
    files = [str(x) for x in _list(data.get("documents"))]
    cases = data["cases"]
    expects = replay_cases(
        check, "major_baseline", cases, lambda c: run_major_baseline_case(c, ctx, files)
    )

    codes: set[str] = set()
    statuses: set[str] = set()
    for c in cases:
        r = c["expect"].get("refused")
        if isinstance(r, dict):
            codes.add(str(r.get("code")))
        for d in _list(c["expect"].get("documents")):
            statuses.add(str(d.get("status")))
    for what, all_, seen in (
        ("refusal code", SpecMajorBaselineRefusalCode.VALUES, codes),
        ("document status", SpecBaselineStatus.VALUES, statuses),
    ):
        missing = [x for x in all_ if x not in seen]
        extra = [x for x in seen if x not in all_]
        check(
            f"major_baseline.every {what} has a case",
            not missing and not extra,
            f"missing {', '.join(missing)}; unknown {', '.join(extra)}",
        )
    write_and_check_log(
        check,
        "major_baseline",
        _GOLDEN,
        major_baseline_log(cases, expects),
        ("UPDATE_MAJOR_BASELINE", "UPDATE_CORPUS"),
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_major_baseline_tier, "major_baseline"))
