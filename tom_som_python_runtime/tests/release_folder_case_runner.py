#!/usr/bin/env python3
"""The release-folder tier of the conformance corpus
(``tom_specs_release_cycles.md`` §RCY-FLD-CRE, §RCY-FLD-INI, §RCY-PAR-ONE;
``tom_specs_model_rules.md`` §2.7): :func:`create_release_folder` — the
base's documents stripped of their heading change ids, the new ``PRM`` with
its release part and the base's open state, and the refusals —
``tom_som_conformance/corpus/release_folder_cases.json``, replayed as the
Dart reference (``tom_som_dart_runtime/test/release_folder_case_runner.dart``)
replays it: every case's outcome against its ``expect`` (compact JSON, key
order included), and the log — ``golden/release_folder/python.log`` —
against the committed file and byte for byte against ``dart.log``.

``UPDATE_RELEASE_FOLDER=1`` rewrites ``python.log`` from the outcomes.

Run alone with ``python3 tests/release_folder_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_release_folder_tier`).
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

from tom_som_runtime import (  # noqa: E402
    SpecDocument,
    SpecDocumentSet,
    SpecModel,
    SpecRelease,
    set_embedded,
    yaml_encode,
)
from tom_som_runtime.release.spec_release_folder import (  # noqa: E402
    SpecReleaseFolderBase,
    SpecReleaseFolderRefusal,
    compare_release_versions,
    create_release_folder,
    release_version_bump,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN_DIR = os.path.join(_CONFORMANCE, "golden", "release_folder")

#: The log format version.
_LOG_FORMAT = 1


def _opt_str(m: Any, key: str) -> Optional[str]:
    v = m.get(key) if isinstance(m, dict) else None
    return v if isinstance(v, str) else None


def load_release_document(ctx: ReleaseCaseContext, d: dict) -> SpecDocument:
    """The document *d* (``{name, file, edits}``) of a case, read and edited
    (``formField``, ``embedded``, ``raw``, ``changes``, ``clear``,
    ``addItem``); a ``file`` of ``None`` starts from an empty document
    (shared with the replay runner)."""
    file = _opt_str(d, "file")
    doc = SpecDocument() if file is None else ctx.load(file)
    for e in d.get("edits") or []:
        p = e.get("path")
        op = e["op"]
        if op == "formField":
            doc.set_form_field(p, e["field"], e["value"])
        elif op == "embedded":
            set_embedded(doc, p, e.get("value"), model=ctx.model)
        elif op == "raw":
            binding = doc.embedded_binding
            doc.embedded_binding = None
            doc.set_content(p, e["value"])
            doc.embedded_binding = binding
        elif op == "changes":
            doc.set_changes(p, [str(x) for x in e["value"]])
        elif op == "clear":
            doc.remove_values_under(p)
        elif op == "addItem":
            doc.add_list_item(p, e["sectionId"])
        else:
            raise ValueError(f"unknown edit {op}")
    return doc


def _yaml(ctx: ReleaseCaseContext, doc: SpecDocument) -> str:
    root = next((r for r in ctx.model.roots if doc.has_values_under(r.section_id)), None)
    if root is None:
        raise ValueError("a document without a root")
    return yaml_encode(doc, ctx.tree(root.type))


def run_release_folder_case(c: dict, ctx: ReleaseCaseContext) -> dict:
    """The outcome of case *c*, in the shape of its ``expect``."""
    kind = c["kind"]
    if kind == "versions":
        rows = []
        for p in c["pairs"]:
            base, version = p[0], p[1]
            order = compare_release_versions(version, base)
            rows.append(
                [
                    base,
                    version,
                    "below" if order < 0 else ("equal" if order == 0 else "above"),
                    release_version_bump(base, version),
                ]
            )
        return {"rows": rows}
    if kind == "create":
        request = c["request"]
        b = c.get("base")
        base = (
            SpecReleaseFolderBase(
                documents={d["name"]: load_release_document(ctx, d) for d in b["documents"]},
                prm_name=b["prm"]["name"],
                prm=load_release_document(ctx, b["prm"]),
            )
            if isinstance(b, dict)
            else None
        )
        releases = []
        for r in c["releases"]:
            release = SpecRelease.read(
                SpecDocumentSet(ctx.model, [(r["name"], load_release_document(ctx, r))])
            )
            if release is None:
                raise ValueError("a release without a PRM")
            releases.append(release)
        try:
            folder = create_release_folder(
                ctx.model,
                product=request["product"],
                version=request["version"],
                kind=request["kind"],
                line=_opt_str(request, "line"),
                prm_name=_opt_str(request, "prmName"),
                date=_opt_str(request, "date"),
                author=_opt_str(request, "author"),
                base=base,
                releases=releases,
            )
        except SpecReleaseFolderRefusal as e:
            return {"refused": e.to_json(), "folder": None, "documents": None, "prm": None}
        return {
            "refused": None,
            "folder": folder.to_json(),
            "documents": {k: _yaml(ctx, v) for k, v in folder.documents.items()},
            "prm": _yaml(ctx, folder.prm),
        }
    raise ValueError(f"unknown case kind {kind}")


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def _opt(v: Any) -> str:
    return "-" if v is None else _esc(str(v))


def release_folder_log(cases: list, outcomes: list) -> str:
    """The log of every case, as ``releaseFolderLog`` of the Dart runner
    writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM release folders — corpus/release_folder_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")

    def ids(v: list) -> str:
        return "-" if len(v) == 0 else ",".join(str(x) for x in v)

    for i, c in enumerate(cases):
        e = outcomes[i]
        kind = c["kind"]
        w(f"CASE\t{i}\t{kind}\t{c['name']}")
        if kind == "versions":
            rows = e["rows"]
            for r in rows:
                w(f"VERSION\t{r[0]}\t{r[1]}\t{r[2]}\t{_opt(r[3])}")
            w(f"COUNT\t{len(rows)}")
        elif kind == "create":
            r = e.get("refused")
            if r is not None:
                w(f"REFUSED\t{r['code']}\t{_opt(r.get('concerns'))}\t{_opt(r.get('message'))}")
                if r.get("set") is not None:
                    w(f"SET\t{json_text(r['set'])}")
                continue
            w("REFUSED\t-")
            f = e["folder"]
            for key, value in f["release"].items():
                w(f"RELEASE\t{key}\t{_opt(value)}")
            for k in ("carried", "left"):
                for key, value in f[k].items():
                    w(f"{k.upper()}\t{key}\t{ids(value)}")
            for key, value in f["stripped"].items():
                w(f"STRIPPED\t{key}\t{ids(value)}")
            docs = list(e["documents"].items())
            for key, value in docs:
                w(f"DOCUMENT\t{key}\t{_esc(value)}")
            w(f"COUNT\t{len(docs)}")
            w(f"PRM\t{f['prm']}\t{_esc(e['prm'])}")
    return "".join(b)


def run_release_folder_tier(check: Check) -> None:
    """Replays ``release_folder_cases.json``: each case against its
    ``expect``, the log against ``golden/release_folder/python.log``
    (rewritten with ``UPDATE_RELEASE_FOLDER=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "release_folder_cases.json"), encoding="utf-8") as fh:
        file = json.load(fh)
    with open(os.path.join(_CORPUS, file["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(meta))
    cases = file["cases"]
    outcomes: list = []
    for c in cases:
        name = f"releaseFolder.{c['name']}"
        try:
            outcome = run_release_folder_case(c, ctx)
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            outcome = {}
        outcomes.append(outcome)
        if outcome:
            got = json_text(outcome)
            want = json_text(c["expect"])
            check(name, got == want, f"got {got} want {want}")
    check_log(
        check,
        "release_folder",
        _GOLDEN_DIR,
        release_folder_log(cases, outcomes),
        "UPDATE_RELEASE_FOLDER",
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_release_folder_tier, "release folder"))
