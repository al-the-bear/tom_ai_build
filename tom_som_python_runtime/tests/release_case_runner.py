#!/usr/bin/env python3
"""The release-checks tier of the conformance corpus
(``tom_specs_model_rules.md`` §2.7, the release document ``PRM`` and its
checks; SOM §11.2 and SOM §12.3, the heading change ids ``changes``):
``tom_som_conformance/corpus/release_check_cases.json``, its model
``release.meta.json``, its documents ``release/release.sbp.tomspecs.yaml``
and ``release/release.prm.tomspecs.yaml``, replayed as the Dart reference
(``tom_som_dart_runtime/test/release_case_runner.dart``) replays them: every
case's outcome against its ``expect`` (compared as compact JSON, key order
included), and the log of the outcomes — ``golden/release/python.log`` —
against the committed file and byte for byte against
``golden/release/dart.log``.

``UPDATE_RELEASE=1`` rewrites ``python.log`` from the outcomes.

A case's documents are corpus files, each named in the set by its file name;
its ``edits`` (``formField``, ``content``, ``embedded``, ``changes``,
``clear``, ``removeItem``) are applied in order before the operation.

Run alone with ``python3 tests/release_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_release_tier`).
"""

from __future__ import annotations

import json
import os
import re
import sys
from typing import Any, Optional

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)  # tom_som_python_runtime
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)
if _PKG_ROOT not in sys.path:
    sys.path.insert(0, _PKG_ROOT)

from embedded_case_runner import Check, check_log, run_standalone  # noqa: E402

from tom_som_runtime import (  # noqa: E402
    K_CHANGE_CATEGORIES,
    K_RELEASE_CATEGORY_TABLE,
    K_RELEASE_KINDS,
    SpecDocument,
    SpecDocumentSet,
    SpecDocumentSetError,
    SpecModel,
    SpecRelease,
    SpecValidationCode,
    build_som_meta_tree,
    release_category_condition,
    release_checks,
    release_line_findings,
    set_embedded,
    validate_document,
    yaml_encode,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN_DIR = os.path.join(_CONFORMANCE, "golden", "release")

#: The log format version.
_LOG_FORMAT = 1


class ReleaseCaseContext:
    """What every case of the corpus is replayed with."""

    def __init__(self, corpus_dir: str, model: SpecModel) -> None:
        #: The corpus folder (document paths are relative to it).
        self.corpus_dir = corpus_dir
        #: The model of ``release.meta.json``.
        self.model = model
        self._trees: dict[str, Any] = {}

    def tree(self, root_type: str) -> Any:
        """The tree of *root_type*."""
        t = self._trees.get(root_type)
        if t is None:
            t = build_som_meta_tree(self.model, root_type)
            self._trees[root_type] = t
        return t

    def load(self, file: str) -> SpecDocument:
        """The document of the corpus file *file*, read from YAML."""
        with open(os.path.join(self.corpus_dir, file), encoding="utf-8") as fh:
            text = fh.read()
        root = next(
            (
                r
                for r in self.model.roots
                if re.search(
                    rf"^\s*{re.escape(r.section_id or '')} {re.escape(r.type)}:",
                    text,
                    re.M,
                )
            ),
            None,
        )
        if root is None:
            raise ValueError(f"{file}: no root of the model")
        return SpecDocument.from_yaml(text, self.tree(root.type))

    def documents(
        self, files: list[str], edits: list[dict], name: Optional[str] = None
    ) -> dict[str, SpecDocument]:
        """The documents of *files*, each named by its file name, with *edits*
        applied; *name*, given for one file, renames its document after the
        edits."""
        docs: dict[str, SpecDocument] = {}
        for f in files:
            docs[f.split("/")[-1]] = self.load(f)
        for e in edits:
            d = docs.get(e["document"])
            if d is None:
                raise ValueError(f"edit of an unknown document {e['document']}")
            p = e.get("path")
            op = e["op"]
            if op == "formField":
                d.set_form_field(p, e["field"], e["value"])
            elif op == "content":
                d.set_content(p, e["value"])
            elif op == "embedded":
                set_embedded(d, p, e.get("value"), model=self.model)
            elif op == "changes":
                d.set_changes(p, [str(x) for x in e["value"]])
            elif op == "clear":
                d.remove_values_under(p)
            elif op == "removeItem":
                d.remove_list_item(p)
            else:
                raise ValueError(f"unknown edit {op}")
        if name is not None:
            if len(docs) != 1:
                raise ValueError("a renamed release holds one document")
            return {name: next(iter(docs.values()))}
        return docs

    def set(
        self, files: list[str], edits: list[dict], name: Optional[str] = None
    ) -> SpecDocumentSet:
        """The set of *files* with *edits* applied."""
        return SpecDocumentSet.from_fragments(self.model, self.documents(files, edits, name))


def _changes_of(doc: SpecDocument) -> dict[str, list[str]]:
    return {p: doc.changes(p) for p in sorted(doc.changes_paths)}


def run_release_case(c: dict, ctx: ReleaseCaseContext) -> dict:
    """The outcome of case *c*, in the shape of its ``expect``."""

    def files(v: Any) -> list[str]:
        return [str(x) for x in v]

    def edits(v: Any) -> list[dict]:
        return v if isinstance(v, list) else []

    kind = c["kind"]
    if kind == "categoryTable":
        cells = [
            [k, g, release_category_condition(k, g)]
            for k in K_RELEASE_KINDS
            for g in K_CHANGE_CATEGORIES
        ]
        return {
            "kinds": list(K_RELEASE_KINDS),
            "categories": list(K_CHANGE_CATEGORIES),
            "cells": cells,
        }
    if kind == "read":
        release = SpecRelease.read(ctx.set(files(c["documents"]), edits(c.get("edits"))))
        return {"release": None if release is None else release.to_json()}
    if kind == "checks":
        doc_set = ctx.set(files(c["documents"]), edits(c.get("edits")))
        return {
            "findings": [
                f.to_json() for f in release_checks(doc_set, at_gate=c.get("atGate") is True)
            ]
        }
    if kind == "line":
        releases = []
        for r in c["releases"]:
            name = r.get("name")
            release = SpecRelease.read(
                ctx.set(
                    files(r["documents"]),
                    edits(r.get("edits")),
                    name if isinstance(name, str) else None,
                )
            )
            if release is None:
                raise ValueError("a line release without a PRM")
            releases.append(release)
        return {"findings": [f.to_json() for f in release_line_findings(releases)]}
    if kind == "set":
        docs = {d["name"]: ctx.load(d["file"]) for d in c["documents"]}
        try:
            if c.get("assemble") is True:
                SpecDocumentSet.from_fragments(ctx.model, docs)
            else:
                SpecDocumentSet(ctx.model, docs)
            return {"refused": None}
        except SpecDocumentSetError as e:
            return {"refused": e.to_json()}
    if kind == "changes":
        file = c["document"]
        doc = next(iter(ctx.documents([file], edits(c.get("edits"))).values()))
        root = next(
            (r for r in ctx.model.roots if doc.has_values_under(r.section_id)), None
        )
        if root is None:
            raise ValueError(f"{file}: no root holds a value")
        y = yaml_encode(doc, ctx.tree(root.type))
        markdown = doc.to_markdown(ctx.model, root.type)
        from_md = SpecDocument.from_markdown(markdown, ctx.model).document
        again = yaml_encode(from_md, ctx.tree(root.type))
        return {
            "yaml": y,
            "markdown": markdown,
            "changes": _changes_of(doc),
            "again": again == y,
        }
    if kind == "parseChanges":
        doc = SpecDocument.from_markdown(c["markdown"], ctx.model).document
        return {
            "changes": _changes_of(doc),
            "yaml": yaml_encode(doc, ctx.tree("D00SolutionBlueprint")),
        }
    if kind == "validate":
        doc = next(iter(ctx.documents([c["document"]], edits(c.get("edits"))).values()))
        return {
            "errors": [
                {"path": e.path, "code": e.code.value, "message": e.message}
                for e in validate_document(ctx.model, doc)
                if e.code == SpecValidationCode.CHANGES_MALFORMED
            ]
        }
    raise ValueError(f"unknown case kind {kind}")


# ---------------------------------------------------------------------------
# The log
# ---------------------------------------------------------------------------


def _esc(s: str) -> str:
    return (
        s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")
    )


def _opt(v: Any) -> str:
    if v is None:
        return "-"
    if isinstance(v, bool):
        return "true" if v else "false"
    return _esc(str(v))


def _bool(v: Any) -> str:
    return "true" if v else "false"


def release_log(cases: list, outcomes: list) -> str:
    """The log of every case, as ``releaseLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM release checks — corpus/release_check_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")

    def findings(lst: list) -> None:
        for f in lst:
            w(
                f"F\t{f['code']}\t{f['severity']}\t{_opt(f['document'])}\t"
                f"{_opt(f['path'])}\t{_opt(f['field'])}\t{_opt(f['concerns'])}\t"
                f"{_opt(f['message'])}"
            )
        w(f"COUNT\t{len(lst)}")

    for i, c in enumerate(cases):
        e = outcomes[i]
        kind = c["kind"]
        w(f"CASE\t{i}\t{kind}\t{c['name']}")
        if kind == "categoryTable":
            for cell in e["cells"]:
                w(f"CELL\t{cell[0]}\t{cell[1]}\t{_opt(cell[2])}")
        elif kind == "read":
            w(f"RELEASE\t{json_text(e['release'])}")
        elif kind in ("checks", "line"):
            findings(e["findings"])
        elif kind == "set":
            r = e.get("refused")
            w(
                "REFUSED\t-"
                if r is None
                else f"REFUSED\t{r['refusal']}\t{','.join(r['documents'])}"
            )
        elif kind == "changes":
            for key, value in e["changes"].items():
                w(f"CHANGES\t{key}\t{_esc(','.join(value))}")
            w(f"YAML\t{_esc(e['yaml'])}")
            w(f"MARKDOWN\t{_esc(e['markdown'])}")
            w(f"AGAIN\t{_bool(e['again'])}")
        elif kind == "parseChanges":
            for key, value in e["changes"].items():
                w(f"CHANGES\t{key}\t{_esc(','.join(value))}")
            w(f"YAML\t{_esc(e['yaml'])}")
        elif kind == "validate":
            for f in e["errors"]:
                w(f"E\t{f['path']}\t{f['code']}\t{_opt(f['message'])}")
    return "".join(b)


def run_release_tier(check: Check) -> None:
    """Replays ``release_check_cases.json``: the file's category table against
    ``K_RELEASE_CATEGORY_TABLE``, each case against its ``expect``, the log
    against ``golden/release/python.log`` (rewritten with
    ``UPDATE_RELEASE=1``) and against ``golden/release/dart.log``."""
    with open(os.path.join(_CORPUS, "release_check_cases.json"), encoding="utf-8") as fh:
        file = json.load(fh)
    with open(os.path.join(_CORPUS, file["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ReleaseCaseContext(_CORPUS, SpecModel.from_json(meta))

    table = json_text(K_RELEASE_CATEGORY_TABLE)
    file_table = json_text(file["categoryTable"])
    check(
        "release.categoryTable == K_RELEASE_CATEGORY_TABLE",
        table == file_table,
        f"got {table} want {file_table}",
    )

    cases = file["cases"]
    outcomes: list = []
    for c in cases:
        name = f"release.{c['name']}"
        try:
            outcome = run_release_case(c, ctx)
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            outcome = {}
        outcomes.append(outcome)
        if outcome:
            got = json_text(outcome)
            want = json_text(c["expect"])
            check(name, got == want, f"got {got} want {want}")
    check_log(check, "release", _GOLDEN_DIR, release_log(cases, outcomes), "UPDATE_RELEASE")


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_release_tier, "release"))
