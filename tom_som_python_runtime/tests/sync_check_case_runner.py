#!/usr/bin/env python3
"""The cross-product check tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-SYN-CHK, ``tom_specs_model_rules.md``
§9.7.1): :func:`sync_check`. The case file
``tom_som_conformance/corpus/sync_check_cases.json`` (over the release tier's
model and Blueprint, and a second model version ``sync_partner.meta.json``)
is built by the Dart reference
(``tom_som_dart_runtime/test/sync_check_case_runner.dart``) and replayed here
as it replays it.

Every case's outcome is compared with its ``expect`` (compact JSON, key order
included); every verdict has a case; the log is compared with the committed
``golden/sync_check/python.log`` and byte for byte with ``dart.log``.
``UPDATE_SYNC_CHECK=1`` (or ``UPDATE_CORPUS=1``) rewrites ``python.log``
from the outcomes.

Run alone with ``python3 tests/sync_check_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_sync_check_tier`).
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

from tom_som_runtime import SpecDocument, SpecDocumentSet, SpecModel  # noqa: E402
from tom_som_runtime.release.spec_sync_check import (  # noqa: E402
    SpecSyncAgreed,
    SpecSyncSide,
    SpecSyncVerdict,
    sync_check,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "sync_check")

#: The log format version.
_LOG_FORMAT = 1


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


class SyncCheckModels:
    """The models of the tier: ``release`` and ``partner``."""

    def __init__(self, ctx: ReleaseCaseContext, partner: SpecModel) -> None:
        self.ctx = ctx
        self.partner = partner

    def model(self, name: str) -> SpecModel:
        """The model named *name*."""
        return self.partner if name == "partner" else self.ctx.model


def _load(ctx: ReleaseCaseContext, d: dict) -> SpecDocument:
    """The document *d* (``{name, file, edits}``) of a case, read and edited;
    a ``None`` file is an empty document."""
    file = d.get("file")
    doc = SpecDocument() if not isinstance(file, str) else ctx.load(file)
    for e in _list(d.get("edits")):
        p = e["path"]
        op = e["op"]
        if op == "formField":
            doc.set_form_field(p, e["field"], e["value"])
        elif op == "clear":
            doc.remove_values_under(p)
        elif op == "addItem":
            doc.add_list_item(p, e.get("sectionId"))
        elif op == "itemId":
            doc.set_item_section_id(p, e["value"])
        elif op == "changes":
            doc.set_changes(p, [str(x) for x in e["value"]])
        else:
            raise ValueError(f"unknown edit {op}")
    return doc


def _side(m: SyncCheckModels, s: dict) -> SpecSyncSide:
    model = m.model(s["model"])
    return SpecSyncSide(
        s["product"],
        SpecDocumentSet(model, [(d["name"], _load(m.ctx, d)) for d in _list(s.get("documents"))]),
    )


def run_sync_check_case(c: dict, m: SyncCheckModels) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    partner = c.get("partner")
    agreed: dict[str, SpecSyncAgreed] = {}
    a = c.get("agreed")
    if isinstance(a, dict):
        for key, value in a.items():
            agreed[key] = SpecSyncAgreed(_load(m.ctx, value["document"]), value["path"])
    only = c.get("only")
    return sync_check(
        _side(m, c["ours"]),
        _side(m, partner) if isinstance(partner, dict) else None,
        partner_product=c["partnerProduct"],
        agreed=agreed,
        only=[str(x) for x in only] if isinstance(only, list) else None,
    ).to_json()


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def _opt(v: Any) -> str:
    return "-" if v is None else _esc(str(v))


def _js(v: Any) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    return "undefined" if v is None else str(v)


def sync_check_log(cases: list, expects: list) -> str:
    """The log of every case, as ``syncCheckLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM cross-product check — corpus/sync_check_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['name']}")
        for s in _list(e.get("sections")):
            w(
                f"SECTION\t{_js(s.get('section'))}\t{_js(s.get('side'))}\t{_js(s.get('verdict'))}\t"
                f"{_opt(s.get('reason'))}"
            )
            for x in _list(s.get("entries")):
                w(f"ENTRY\t{_esc(str(x.get('path')))}\t{_opt(x.get('old'))}\t{_opt(x.get('new'))}")
            nc = _list(s.get("notComparable"))
            if nc:
                w(f"NOTCOMPARABLE\t{_esc(','.join(nc))}")
            ours = _list(s.get("ourChangeItems"))
            theirs = _list(s.get("partnerChangeItems"))
            if ours or theirs:
                w(
                    f"ITEMS\t{'-' if not ours else ','.join(ours)}\t"
                    f"{'-' if not theirs else ','.join(theirs)}"
                )
        w(f"CLEAN\t{_js(e.get('clean'))}")
    return "".join(b)


def run_sync_check_tier(check: Check) -> None:
    """Replays ``sync_check_cases.json``: each case against its ``expect``,
    every verdict covered, and the log against ``python.log`` (rewritten with
    ``UPDATE_SYNC_CHECK=1`` or ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "sync_check_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)

    def read(file: str) -> SpecModel:
        with open(os.path.join(_CORPUS, file), encoding="utf-8") as fh:
            return SpecModel.from_json(json.load(fh))

    m = SyncCheckModels(ReleaseCaseContext(_CORPUS, read(data["model"])), read(data["partnerModel"]))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"sync_check.{c['name']}"
        try:
            got = json_text(run_sync_check_case(c, m))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, f"got {got} want {want}")
        expects.append(json.loads(got))

    verdicts: set[str] = set()
    for c in cases:
        for s in _list(c["expect"].get("sections")):
            verdicts.add(str(s.get("verdict")))
    missing = [v for v in SpecSyncVerdict.VALUES if v not in verdicts]
    unknown = [v for v in verdicts if v not in SpecSyncVerdict.VALUES]
    check(
        "sync_check.every verdict has a case",
        not missing and not unknown,
        f"missing {', '.join(missing)}; unknown {', '.join(unknown)}",
    )

    log = sync_check_log(cases, expects)
    if os.environ.get("UPDATE_CORPUS") == "1":
        with open(os.path.join(_GOLDEN, "python.log"), "w", encoding="utf-8", newline="") as fh:
            fh.write(log)
    check_log(check, "sync_check", _GOLDEN, log, "UPDATE_SYNC_CHECK")


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_sync_check_tier, "sync check"))
