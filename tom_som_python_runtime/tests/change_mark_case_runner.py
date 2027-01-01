#!/usr/bin/env python3
"""The release-change-marks tier of the conformance corpus (SOM §11.9.3
*Release change marks*, SOM §11.9.5, SOM §11.9.6, SOM §11.2 ``changes``):
the two case files the Dart reference
(``tom_som_dart_runtime/test/change_mark_case_runner.dart``) builds, replayed
as it replays them:

- ``tom_som_conformance/corpus/release_mark_cases.json`` — the notation read:
  the change-item token parsed, listed, validated, never decided in a review;
  log ``golden/release_marks/python.log``;
- ``tom_som_conformance/corpus/change_write_cases.json`` — the write path
  (``SpecChangeWriter``, ``change_mark_text``, ``spec_change_mode``) and the
  writers on it; log ``golden/change_write/python.log``.

Every case's outcome is compared with its ``expect`` (compact JSON, key order
included), and each log against the committed ``python.log`` and byte for
byte against ``dart.log``. ``UPDATE_CHANGE_MARKS=1`` rewrites both
``python.log`` files from the outcomes.

Both files use the model ``change_marks.meta.json``, the documents
``change_marks/change_marks.sbp.tomspecs.yaml`` and
``release/release.prm.tomspecs.yaml``, and the schema folder
``change_schemas/``. A case's ``edits`` are applied plainly, in order, first.

Run alone with ``python3 tests/change_mark_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_change_marks_tier`).
"""

from __future__ import annotations

import json
import os
import re
import sys
from typing import Any, Callable, Optional

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)  # tom_som_python_runtime
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)
if _PKG_ROOT not in sys.path:
    sys.path.insert(0, _PKG_ROOT)

from embedded_case_runner import Check, check_log, run_standalone  # noqa: E402

from tom_som_runtime import (  # noqa: E402
    SpecChangeContext,
    SpecChangeRefusal,
    SpecChangeWriter,
    SpecDocument,
    SpecDocumentSet,
    SpecDocumentStrip,
    SpecEditor,
    SpecEmbeddedBinding,
    SpecEmbeddedException,
    SpecMarkDecision,
    SpecMarkReport,
    SpecModel,
    SpecReviewAnnotationError,
    SpecReviewAnnotationKind,
    SpecReviewAnnotations,
    SpecSchemaResolver,
    SpecStripMerge,
    SpecStripOptions,
    accept_release_changes_text,
    apply_inline_marks_text,
    build_som_meta_tree,
    change_mark_text,
    decide_all_marks_text,
    has_release_change_marks,
    reject_release_changes_text,
    release_clean_text,
    remove_annotation_blocks_text,
    rename_id,
    spec_change_mode,
    spec_release_of_prm,
    strip_annotations_text,
    validate_document,
    yaml_encode,
)
from tom_som_runtime.spec_json_schema import json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden")

#: The corpus file of the Blueprint the cases write into.
_SBP_FILE = "change_marks/change_marks.sbp.tomspecs.yaml"
#: The corpus file of the release document.
_PRM_FILE = "release/release.prm.tomspecs.yaml"
#: The schema folder of the task register.
_SCHEMAS_DIR = "change_schemas"
#: The log format version of both logs.
_LOG_FORMAT = 1

_VALIDATION_CODES = {
    "annotationMalformed",
    "changeTokenWithoutMark",
    "changeTokenMalformed",
    "changeItemInvalid",
    "changesMalformed",
    "embeddedSchema",
    "embeddedParse",
}


def _opt_str(m: dict, key: str) -> Optional[str]:
    v = m.get(key)
    return v if isinstance(v, str) else None


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


class ChangeMarksContext:
    """What every case is replayed with."""

    def __init__(self, corpus_dir: str, model: SpecModel) -> None:
        self.corpus_dir = corpus_dir
        self.model = model
        self._trees: dict[str, Any] = {}
        self.schemas = SpecSchemaResolver(
            override_dirs=[os.path.join(corpus_dir, _SCHEMAS_DIR)]
        )

    def tree(self, root_type: str) -> Any:
        """The tree of *root_type*."""
        t = self._trees.get(root_type)
        if t is None:
            t = build_som_meta_tree(self.model, root_type)
            self._trees[root_type] = t
        return t

    def root_of(self, text: str) -> str:
        """The root type of a document's YAML *text*."""
        for r in self.model.roots:
            if re.search(
                rf"^\s*{re.escape(r.section_id or '')} {re.escape(r.type)}:", text, re.M
            ):
                return r.type
        raise ValueError("no root of the model")

    def load(self, file: str, edits: Any = None) -> SpecDocument:
        """The document of the corpus file *file* with *edits* applied."""
        with open(os.path.join(self.corpus_dir, file), encoding="utf-8") as fh:
            text = fh.read()
        doc = SpecDocument.from_yaml(text, self.tree(self.root_of(text)))
        doc.embedded_binding = None
        for e in _list(edits):
            p = e.get("path")
            op = e["op"]
            if op == "content":
                doc.set_content(p, e["value"])
            elif op == "formField":
                doc.set_form_field(p, e["field"], e["value"])
            elif op == "headline":
                doc.set_headline(p, e["value"])
            elif op == "changes":
                doc.set_changes(p, [str(x) for x in _list(e.get("value"))])
            elif op == "embedded":
                doc.set_embedded(p, e.get("value"), model=self.model, schemas=self.schemas)
            elif op == "removeItem":
                doc.remove_list_item(p)
            else:
                raise ValueError(f"unknown edit {op}")
        return doc


def change_marks_stores(doc: SpecDocument) -> dict[str, str]:
    """The store entries of *doc*, flattened (``content|<path>``,
    ``forms|<path>|<field>``, …)."""
    out: dict[str, str] = {}
    for p in doc.content_paths:
        out[f"content|{p}"] = doc.content(p)
    for p in doc.form_paths:
        for f in doc.form_field_names(p):
            out[f"forms|{p}|{f}"] = doc.form_field(p, f)
    for p in doc.headline_paths:
        out[f"headlines|{p}"] = doc.headline(p)
    for p in doc.list_paths:
        items = []
        for i in doc.list_items(p):
            id_ = doc.item_section_id(i)
            items.append(i if id_ is None else f"{i}={id_}")
        out[f"lists|{p}"] = ",".join(items)
    for p in doc.code_spec_paths:
        out[f"codeSpecs|{p}"] = doc.code_spec(p)
    for p in doc.units_paths:
        out[f"units|{p}"] = doc.units(p)
    for p in doc.changes_paths:
        out[f"changes|{p}"] = ",".join(doc.changes(p) or [])
    return out


def change_marks_diff(before: dict[str, str], after: SpecDocument) -> list:
    """The entries *after* changed against *before*, ``[key, before,
    after]``, in key order."""
    now = change_marks_stores(after)
    out = []
    for k in sorted(set(before) | set(now)):
        b = before.get(k)
        a = now.get(k)
        if b != a:
            out.append([k, b, a])
    return out


def _refusal(e: BaseException) -> dict:
    if isinstance(e, SpecChangeRefusal):
        return {"refused": e.to_json()}
    if isinstance(e, SpecReviewAnnotationError):
        return {"error": e.message}
    if isinstance(e, SpecEmbeddedException):
        return {"error": f"{e.code}: {e.message}"}
    if isinstance(e, ValueError):
        return {"error": str(e)}
    raise e


def _decision(v: Any) -> Any:
    try:
        return SpecMarkDecision(v)
    except ValueError:
        return v


def _context(c: dict) -> SpecChangeContext:
    return SpecChangeContext(
        [str(x) for x in _list(c.get("changeItems"))],
        author=_opt_str(c, "author"),
        at=_opt_str(c, "at"),
    )


def run_release_mark_case(c: dict, ctx: ChangeMarksContext) -> dict:
    """The outcome of case *c* of ``release_mark_cases.json``, as its
    ``expect``."""

    def doc() -> SpecDocument:
        return ctx.load(c["document"], c.get("edits"))

    kind = c["kind"]
    if kind == "text":
        v = c["value"]
        op = c["op"]
        if op == "acceptAll":
            text = decide_all_marks_text(v, accept=True)
        elif op == "rejectAll":
            text = decide_all_marks_text(v, accept=False)
        elif op == "applyAccept":
            text = apply_inline_marks_text(v, accept=True)
        elif op == "applyReject":
            text = apply_inline_marks_text(v, accept=False)
        elif op == "applyAcceptSkip":
            text = apply_inline_marks_text(v, accept=True, skip_release_changes=True)
        elif op == "strip":
            text = strip_annotations_text(v)
        elif op == "acceptRelease":
            text = accept_release_changes_text(v)
        elif op == "rejectRelease":
            text = reject_release_changes_text(v)
        elif op == "releaseClean":
            text = release_clean_text(v)
        elif op == "removeBlocks":
            text = remove_annotation_blocks_text(v)
        else:
            raise ValueError(f"unknown op {op}")
        return {"text": text, "hasReleaseChanges": has_release_change_marks(v)}
    if kind == "list":
        api = SpecReviewAnnotations(doc(), qualifier="SBP")
        return {
            "marks": [m.to_json(team=True) for m in api.list_marks()],
            "annotations": [
                a.to_json(team=True)
                for a in api.list()
                if a.kind is SpecReviewAnnotationKind.MARK
            ],
            "counts": api.counts().to_json(),
        }
    if kind == "roundTrip":
        d = doc()
        tree = ctx.tree("D00SolutionBlueprint")
        y = yaml_encode(d, tree)
        markdown = d.to_markdown(ctx.model, "D00SolutionBlueprint")
        back = SpecDocument.from_markdown(markdown, ctx.model).document
        again = yaml_encode(back, tree)
        return {"yaml": y, "markdown": markdown, "again": again == y}
    if kind == "validate":
        d = doc()
        d.embedded_binding = SpecEmbeddedBinding(ctx.model)
        return {
            "errors": [
                {"path": e.path, "code": e.code.value, "message": e.message}
                for e in validate_document(ctx.model, d, schemas=ctx.schemas)
                if e.code.value in _VALIDATION_CODES
            ]
        }
    if kind == "decide":
        d = doc()
        before = change_marks_stores(d)
        context = c.get("context")
        api = SpecReviewAnnotations(
            d,
            change_writer=(
                None
                if context is None
                else SpecChangeWriter(
                    d, _context(context), model=ctx.model, schemas=ctx.schemas
                )
            ),
        )
        try:
            op = c["op"]
            if op == "acceptAll":
                report = api.accept_all_marks(_opt_str(c, "path"))
            elif op == "rejectAll":
                report = api.reject_all_marks(_opt_str(c, "path"))
            elif op == "removeAll":
                report = api.remove_all_annotations()
            elif op == "decideMarks":
                decisions = {k: _decision(v) for k, v in c["decisions"].items()}
                report = api.decide_marks(decisions, api.revision())
            elif op == "applyMark":
                api.apply_mark(
                    c["path"], c["index"], field=_opt_str(c, "field"), accept=c["accept"]
                )
                report = SpecMarkReport()
            else:
                raise ValueError(f"unknown op {op}")
            outcome = {"report": report.to_json(team=True)}
        except Exception as e:  # noqa: BLE001 - a refusal is the outcome
            outcome = _refusal(e)
        outcome["diff"] = change_marks_diff(before, d)
        return outcome
    if kind == "propose":
        d = doc()
        api = SpecReviewAnnotations(d)
        try:
            outcome = {
                "result": api.set_marked(
                    c["path"],
                    c["text"],
                    field=_opt_str(c, "field"),
                    author=_opt_str(c, "author"),
                    at=_opt_str(c, "at"),
                ).to_json()
            }
        except Exception as e:  # noqa: BLE001 - a refusal is the outcome
            outcome = _refusal(e)
        outcome["marks"] = [m.to_json(team=True) for m in api.list_marks()]
        return outcome
    raise ValueError(f"unknown case kind {kind}")


def _writer_op(
    op: dict, d: SpecDocument, w: Optional[SpecChangeWriter], ctx: ChangeMarksContext
) -> dict:
    """Applies the writer *op* with *w* (``None``: the document plainly) to
    *d*."""
    p = _opt_str(op, "path")
    name = op["op"]
    try:
        if name == "setContent":
            if w is None:
                d.set_content(p, op["text"])
                return {"plain": d.content(p) or ""}
            return {"result": w.set_content(p, op["text"]).to_json()}
        if name == "setFormField":
            if w is None:
                d.set_form_field(p, op["field"], op["text"])
                return {"plain": d.form_field(p, op["field"]) or ""}
            return {"result": w.set_form_field(p, op["field"], op["text"]).to_json()}
        if name == "setHeadline":
            if w is None:
                d.set_headline(p, op["text"])
                return {"plain": d.headline(p) or ""}
            return {"result": w.set_headline(p, op["text"]).to_json()}
        if name == "markAgainst":
            assert w is not None
            return {
                "result": w.mark_against(p, _opt_str(op, "field"), op["earlier"]).to_json()
            }
        if name == "addListItem":
            id_ = _opt_str(op, "sectionId")
            return {
                "path": d.add_list_item(p, id_)
                if w is None
                else w.add_list_item(p, section_id=id_)
            }
        if name == "removeListItem":
            return {"ok": d.remove_list_item(p) if w is None else w.remove_list_item(p)}
        if name == "moveListItem":
            to_index = op["toIndex"]
            to_list = _opt_str(op, "toList")
            move = (
                d.move_list_item(ctx.model, p, to_index, to_list)
                if w is None
                else w.move_list_item(ctx.model, p, to_index, to_list=to_list)
            )
            return {"path": move.path}
        if name == "setItemSectionId":
            if w is None:
                d.set_item_section_id(p, op["sectionId"])
            else:
                w.set_item_section_id(p, op["sectionId"])
            return {"ok": True}
        if name == "clearSection":
            if w is None:
                d.remove_values_under(p)
            else:
                w.clear_section(p)
            return {"ok": True}
        if name == "setEmbedded":
            if w is None:
                d.set_embedded(p, op.get("value"), model=ctx.model, schemas=ctx.schemas)
            else:
                w.set_embedded(p, op.get("value"))
            return {"text": d.content(p) or ""}
    except Exception as e:  # noqa: BLE001 - a refusal is the outcome
        return _refusal(e)
    raise ValueError(f"unknown op {name}")


def strip_case_options(case: dict) -> SpecStripOptions:
    """A strip case's options, from its name lists and flags; raises
    :class:`SpecStripUsageError` for a usage error."""
    return SpecStripOptions.from_names(
        drop=case.get("drop") or [],
        unmark=case.get("unmark") or [],
        appendix=case.get("appendix") or [],
        appendix_references=case.get("appendixReferences") is True,
        heading_divs=case.get("headingDivs") is True,
    )


def apply_case_edits(text: str, edits: Any) -> str:
    """*text* with each ``[find, replace]`` applied to its one occurrence."""
    out = text
    for find, replace in edits or []:
        if find == "":
            if out != "":
                raise ValueError("an empty find needs an empty text")
            out = replace
            continue
        at = out.find(find)
        if at < 0 or out.find(find, at + 1) >= 0:
            raise ValueError(f'the edit "{find}" does not occur exactly once')
        out = out[:at] + replace + out[at + len(find):]
    return out


def run_change_write_case(c: dict, ctx: ChangeMarksContext) -> dict:
    """The outcome of case *c* of ``change_write_cases.json``, as its
    ``expect``."""
    kind = c["kind"]
    if kind == "text":
        r = change_mark_text(
            c["current"],
            c["text"],
            change_items=[str(x) for x in _list(c.get("changeItems"))],
            author=_opt_str(c, "author"),
            changed_at=_opt_str(c, "at"),
        )
        return r.to_json()
    if kind == "mode":
        prm = ctx.load(_PRM_FILE, c.get("prmEdits"))
        try:
            return {
                "mode": spec_change_mode(
                    spec_release_of_prm(ctx.model, prm),
                    allow_released=c.get("allowReleased") is True,
                ).value
            }
        except SpecChangeRefusal as e:
            return {"refused": e.to_json()}
    if kind == "writer":
        d = ctx.load(c["document"], c.get("edits"))
        before = change_marks_stores(d)
        try:
            prm = c.get("prm")
            ctx_json = c.get("context")
            if prm is None:
                w = SpecChangeWriter(
                    d, _context(ctx_json), model=ctx.model, schemas=ctx.schemas
                )
            else:
                w = SpecChangeWriter.for_release(
                    d,
                    spec_release_of_prm(ctx.model, ctx.load(_PRM_FILE, prm.get("edits"))),
                    None if ctx_json is None else _context(ctx_json),
                    allow_released=prm.get("allowReleased") is True,
                    model=ctx.model,
                    schemas=ctx.schemas,
                )
            state = "plain" if w is None else "marked"
        except SpecChangeRefusal as e:
            return {"writer": "refused", "refused": e.to_json(), "outcomes": [], "diff": []}
        outcomes = [_writer_op(op, d, w, ctx) for op in _list(c.get("ops"))]
        return {"writer": state, "outcomes": outcomes, "diff": change_marks_diff(before, d)}
    if kind == "editor":
        d = ctx.load(c["document"], c.get("edits"))
        before = change_marks_stores(d)
        editor = SpecEditor.for_model(
            d,
            ctx.model,
            schemas=ctx.schemas,
            changes=SpecChangeWriter(
                d, _context(c.get("context")), model=ctx.model, schemas=ctx.schemas
            ),
        )
        outcomes: list = []
        for op in _list(c.get("ops")):
            p = op.get("path")
            name = op["op"]
            try:
                if name == "setValue":
                    editor.set_value(p, op.get("value"))
                    outcomes.append({"ok": True})
                elif name == "setFormValue":
                    editor.set_form_value(p, op["field"], op.get("value"))
                    outcomes.append({"ok": True})
                elif name == "setHeadline":
                    editor.set_headline(p, _opt_str(op, "value"))
                    outcomes.append({"ok": True})
                elif name == "addListItem":
                    outcomes.append(
                        {"path": editor.add_list_item(p, section_id=_opt_str(op, "sectionId"))}
                    )
                elif name == "removeListItem":
                    outcomes.append({"ok": editor.remove_list_item(p)})
                elif name == "moveListItem":
                    outcomes.append(
                        {
                            "path": editor.move_list_item(
                                p, op["toIndex"], _opt_str(op, "toList")
                            ).path
                        }
                    )
                elif name == "clearSection":
                    editor.clear_section(p)
                    outcomes.append({"ok": True})
                else:
                    raise ValueError(f"unknown op {name}")
            except SpecChangeRefusal as e:
                outcomes.append({"refused": e.to_json()})
        return {"outcomes": outcomes, "diff": change_marks_diff(before, d)}
    if kind == "annotations":
        d = ctx.load(c["document"], c.get("edits"))
        before = change_marks_stores(d)
        api = SpecReviewAnnotations(
            d,
            change_writer=SpecChangeWriter(
                d, _context(c.get("context")), model=ctx.model, schemas=ctx.schemas
            ),
        )
        outcomes = []
        for op in _list(c.get("ops")):
            try:
                if op["op"] == "setMarked":
                    r = api.set_marked(op["path"], op["text"], field=_opt_str(op, "field"))
                else:
                    r = api.mark_against(
                        op["path"], op["earlier"], field=_opt_str(op, "field")
                    )
                outcomes.append({"result": r.to_json()})
            except SpecChangeRefusal as e:
                outcomes.append({"refused": e.to_json()})
        return {"outcomes": outcomes, "diff": change_marks_diff(before, d)}
    if kind == "adopt":
        d = ctx.load(c["document"], c.get("edits"))
        before = change_marks_stores(d)
        view = SpecChangeWriter.release_view(d, model=ctx.model)
        after = SpecDocument()
        after.load_json(view.to_json())
        for op in _list(c.get("viewOps")):
            _writer_op(op, after, None, ctx)
        renamed: dict[str, str] = {}
        r = c.get("renamed")
        if isinstance(r, dict):
            renamed = {str(k): str(v) for k, v in r.items()}
        outcome: dict = {}
        try:
            SpecChangeWriter(
                d, _context(c.get("context")), model=ctx.model, schemas=ctx.schemas
            ).adopt(after, view=view, renamed=renamed)
        except SpecChangeRefusal as e:
            outcome["refused"] = e.to_json()
        outcome["diff"] = change_marks_diff(before, d)
        return outcome
    if kind == "stripMerge":
        # A readable rendition of the document (the switches of the case),
        # edited with ``readableEdits`` and merged back: with ``context`` as
        # a release in work (the merged values release change marks),
        # without one plainly (the initial development).
        d = ctx.load(c["document"], c.get("edits"))
        before = change_marks_stores(d)
        readable = SpecDocumentStrip.strip(
            d, strip_case_options(c), model=ctx.model
        ).readable
        ctx_json = c.get("context")
        r = SpecStripMerge.merge(
            d,
            apply_case_edits(readable, c.get("readableEdits")),
            model=ctx.model,
            changes=None if ctx_json is None else _context(ctx_json),
        )
        return {
            "exitCode": r.exit_code,
            "report": r.report,
            "diff": change_marks_diff(before, r.document if r.document is not None else d),
        }
    if kind == "renameId":
        edits = c.get("edits") or {}
        docs: dict[str, SpecDocument] = {}
        for f in (_SBP_FILE, _PRM_FILE):
            name = f.split("/")[-1]
            docs[name] = ctx.load(f, edits.get(name) if isinstance(edits, dict) else None)
        before = {k: change_marks_stores(v) for k, v in docs.items()}
        doc_set = SpecDocumentSet(ctx.model, docs)
        changes = rename_id(doc_set, c["from"], c["to"], changes=_context(c.get("context")))
        return {
            "changes": [x.to_json() for x in changes],
            "diffs": {k: change_marks_diff(before[k], v) for k, v in docs.items()},
        }
    raise ValueError(f"unknown case kind {kind}")


# ---------------------------------------------------------------------------
# The logs
# ---------------------------------------------------------------------------


def _esc(s: str) -> str:
    return (
        s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")
    )


def _field(v: Any) -> str:
    """One value of an expect as a log field: text escaped, ``-`` for null,
    ``true`` / ``false``, an integer in decimal, anything else compact
    JSON."""
    if v is None:
        return "-"
    if isinstance(v, str):
        return _esc(v)
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    return json_text(v)


def change_marks_log(file: str, cases: list, outcomes: list) -> str:
    """The log of *cases* (of the file *file*), as ``changeMarksLog`` of the
    Dart runner writes it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w(f"# TomSpecs SOM release change marks — corpus/{file}.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        w(f"CASE\t{i}\t{c['kind']}\t{_esc(c['name'])}")
        # The outcome as the corpus holds it.
        e = json.loads(json_text(outcomes[i]))
        for key, value in e.items():
            if key == "diff":
                for d in value:
                    w(f"DIFF\t{_field(d[0])}\t{_field(d[1])}\t{_field(d[2])}")
                w(f"DIFFS\t{len(value)}")
            elif key == "outcomes":
                for o in value:
                    w(f"OUTCOME\t{json_text(o)}")
            elif key == "diffs":
                for doc, lst in value.items():
                    for d in lst:
                        w(f"DIFF\t{doc}\t{_field(d[0])}\t{_field(d[1])}\t{_field(d[2])}")
            else:
                w(f"{key}\t{_field(value)}")
    return "".join(b)


def _run_file(
    check: Check,
    file: str,
    golden: str,
    prefix: str,
    run: Callable[[dict, ChangeMarksContext], dict],
) -> None:
    with open(os.path.join(_CORPUS, file), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ChangeMarksContext(_CORPUS, SpecModel.from_json(meta))
    cases = data["cases"]
    outcomes: list = []
    for c in cases:
        name = f"{prefix}.{c['name']}"
        try:
            outcome = run(c, ctx)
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
        golden,
        os.path.join(_GOLDEN, golden),
        change_marks_log(file, cases, outcomes),
        "UPDATE_CHANGE_MARKS",
    )


def run_change_marks_tier(check: Check) -> None:
    """Replays ``release_mark_cases.json`` and ``change_write_cases.json``:
    each case against its ``expect``, each log against its ``python.log``
    (rewritten with ``UPDATE_CHANGE_MARKS=1``) and against its
    ``dart.log``."""
    _run_file(
        check, "release_mark_cases.json", "release_marks", "releaseMarks",
        run_release_mark_case,
    )
    _run_file(
        check, "change_write_cases.json", "change_write", "changeWrite",
        run_change_write_case,
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_change_marks_tier, "change-mark"))
