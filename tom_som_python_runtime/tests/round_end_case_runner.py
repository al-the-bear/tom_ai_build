#!/usr/bin/env python3
"""The round-end tier of the conformance corpus (``tom_specs_release_cycles.md``
§RCY-MRK-RND; the change report format,
``tom_specs_model/doc/tom_specs_change_report.md``): ``compare_spec_versions``
(two versions of a document, value by value), the views it reads values
through, ``diff_embedded_values``, and ``round_end`` — the changes with their
change items and attribution, the changed sections as they stood and stand,
the change report, the documents with their release change marks removed,
and the refusals. The case file ``tom_som_conformance/corpus/round_end_cases.json``
is built by the Dart reference
(``tom_som_dart_runtime/test/round_end_case_runner.dart``) and replayed here
as it replays it (and as ``tom_som_typescript_runtime/tests/round_end_case_runner.ts``
does).

Every case's outcome is compared with its ``expect`` (compact JSON, key order
included); every refusal code, change kind and value kind must have a case;
every report must pass the ``change-report`` version it declares with the
clitool's schemas (when ``tom_specs_clitool`` lies beside the corpus); and the
log is compared with the committed ``golden/round_end/python.log`` and byte for
byte with ``dart.log``. ``UPDATE_ROUND_END=1`` (or ``UPDATE_CORPUS=1``)
rewrites ``python.log`` from the outcomes.

A document of a case is ``{name, file, edits}``: the corpus file read from
YAML (unbound), its ``edits`` applied in order — a plain edit directly, a
``mark…`` edit through a ``SpecChangeWriter`` with the context ``{items
(default [CHI-ITEM-3]), author alice, at 2027-03-01T10:00+01:00}``, the model
and the corpus schemas (:func:`load_case_document`, shared with the diff,
three-way-merge, take-in and release-report runners).

Run alone with ``python3 tests/round_end_case_runner.py``; the conformance
runner runs it as one of its tiers (:func:`run_round_end_tier`).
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

from change_mark_case_runner import ChangeMarksContext  # noqa: E402
from embedded_case_runner import Check, check_log, run_standalone  # noqa: E402

from tom_som_runtime import SpecDocument, SpecModel, yaml_encode  # noqa: E402
from tom_som_runtime.docspecs_validator import DocSpecsSchema, DocSpecsValidator  # noqa: E402
from tom_som_runtime.spec_json_schema import SpecSchemaResolver, json_text  # noqa: E402
from tom_som_runtime.release.spec_round_end import (  # noqa: E402
    SpecRoundEndRefusal,
    SpecRoundEndRefusalCode,
    round_end,
)
from tom_som_runtime.release.spec_version_compare import (  # noqa: E402
    SpecCompareView,
    SpecVersionChangeKind,
    SpecVersionValueKind,
    compare_spec_versions,
    diff_embedded_values,
    spec_compare_view_text,
    spec_round_original_text,
)
from tom_som_runtime.release.spec_change_marks import (  # noqa: E402
    SpecChangeContext,
    SpecChangeWriter,
)

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "round_end")
_CLITOOL_SCHEMAS = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_specs_clitool", "schemas"))

#: The log format version.
_LOG_FORMAT = 1

#: The change time of every marked edit.
_AT = "2027-03-01T10:00+01:00"


def _opt_str(m: Any, key: str) -> Optional[str]:
    v = m.get(key) if isinstance(m, dict) else None
    return v if isinstance(v, str) else None


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def load_case_document(ctx: ChangeMarksContext, d: dict) -> SpecDocument:
    """The document *d* (``{name, file, edits}``) of a case, read and edited;
    a ``file`` of ``None`` starts from an empty document. Shared with the
    diff, three-way-merge, take-in and release-report runners."""
    file = _opt_str(d, "file")
    doc = SpecDocument() if file is None else ctx.load(file)

    def writer(e: dict) -> SpecChangeWriter:
        items = e.get("items")
        return SpecChangeWriter(
            doc,
            SpecChangeContext(
                [str(x) for x in items] if isinstance(items, list) else ["CHI-ITEM-3"],
                author="alice",
                at=_AT,
            ),
            model=ctx.model,
            schemas=ctx.schemas,
        )

    for e in _list(d.get("edits")):
        p = e.get("path")
        value = e.get("value")
        op = e["op"]
        if op == "content":
            doc.set_content(p, value)
        elif op == "formField":
            doc.set_form_field(p, e["field"], value)
        elif op == "headline":
            doc.set_headline(p, value)
        elif op == "codeSpec":
            doc.set_code_spec(p, value)
        elif op == "units":
            doc.set_units(p, value)
        elif op == "changes":
            doc.set_changes(p, [str(x) for x in _list(value)])
        elif op == "embedded":
            doc.set_embedded(p, value, model=ctx.model, schemas=ctx.schemas)
        elif op == "addItem":
            doc.add_list_item(p, _opt_str(e, "sectionId"))
        elif op == "removeItem":
            doc.remove_list_item(p)
        elif op == "moveItem":
            doc.move_list_item(ctx.model, p, e["toIndex"])
        elif op == "itemId":
            doc.set_item_section_id(p, e["sectionId"])
        elif op == "clear":
            doc.remove_values_under(p)
        elif op == "markContent":
            writer(e).set_content(p, value)
        elif op == "markFormField":
            writer(e).set_form_field(p, e["field"], value)
        elif op == "markHeadline":
            writer(e).set_headline(p, value)
        elif op == "markAddItem":
            writer(e).add_list_item(p, section_id=_opt_str(e, "sectionId"))
        elif op == "markRemoveItem":
            writer(e).remove_list_item(p)
        elif op == "markMoveItem":
            writer(e).move_list_item(ctx.model, p, e["toIndex"])
        elif op == "markItemId":
            writer(e).set_item_section_id(p, e["sectionId"])
        elif op == "markEmbedded":
            writer(e).set_embedded(p, value)
        else:
            raise ValueError(f"unknown edit {op}")
    return doc


def _yaml(ctx: ChangeMarksContext, doc: SpecDocument) -> str:
    for r in ctx.model.roots:
        if doc.has_values_under(r.section_id or r.type):
            return yaml_encode(doc, ctx.tree(r.type))
    raise ValueError("no root of the model")


def _docs(ctx: ChangeMarksContext, lst: Any) -> dict[str, SpecDocument]:
    return {d["name"]: load_case_document(ctx, d) for d in _list(lst)}


def run_round_end_case(c: dict, ctx: ChangeMarksContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    kind = c["kind"]
    if kind == "views":
        return {
            "rows": [
                [t, spec_compare_view_text(t, SpecCompareView.RELEASE), spec_round_original_text(t)]
                for t in _list(c.get("texts"))
            ]
        }
    if kind == "embeddedDiff":
        return {
            "changes": [
                e.to_json()
                for e in diff_embedded_values(
                    c.get("from"), c.get("to"), item_key=_opt_str(c, "itemKey")
                )
            ]
        }
    if kind == "compare":
        return {
            "comparison": compare_spec_versions(
                load_case_document(ctx, c.get("from")),
                load_case_document(ctx, c.get("to")),
                model=ctx.model if c.get("model") is True else None,
                view=c["view"],
                schemas=ctx.schemas,
            ).to_json()
        }
    if kind == "roundEnd":
        try:
            result = round_end(
                ctx.model,
                prm=load_case_document(ctx, c.get("prm")),
                from_docs=_docs(ctx, c.get("from")),
                to_docs=_docs(ctx, c.get("to")),
                round=c["round"],
                step=_opt_str(c, "step"),
                from_commit=c["fromCommit"],
                to_commit=c["toCommit"],
                report_only=c.get("reportOnly") is True,
                schemas=ctx.schemas,
            )
        except SpecRoundEndRefusal as e:
            return {"refused": e.to_json(), "result": None, "report": None, "documents": None}
        return {
            "refused": None,
            "result": result.to_json(),
            "report": result.report,
            "documents": {k: _yaml(ctx, v) for k, v in result.cleaned.items()},
        }
    raise ValueError(f"unknown case kind {kind}")


# ---------------------------------------------------------------------------
# The golden log
# ---------------------------------------------------------------------------


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def _text(v: Any) -> str:
    """A value as Dart's ``'$v'`` writes it."""
    if isinstance(v, bool):
        return "true" if v else "false"
    return str(v)


def _opt(v: Any) -> str:
    return "-" if v is None else _esc(_text(v))


def _json(v: Any) -> str:
    return _esc(json_text(v))


def _joined(v: Any) -> str:
    return "-" if not v else _esc(",".join(_text(x) for x in v))


def _embedded(w: Any, lst: Any) -> None:
    if lst is None:
        return
    for e in lst:
        w(
            f"EMBEDDED\t{e['kind']}\t{_opt(e.get('key'))}\t{_opt(e.get('address'))}\t"
            f"{_esc(e['pointer'])}\t{_json(e.get('old'))}\t{_json(e.get('new'))}"
            + ("\tplanning" if e.get("planning") is True else "")
        )


def round_end_log(cases: list, expects: list) -> str:
    """The log of every case, as ``roundEndLog`` of the Dart runner writes
    it."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM round end — corpus/round_end_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        kind = c["kind"]
        w(f"CASE\t{i}\t{kind}\t{c['name']}")
        if kind == "views":
            rows = _list(e.get("rows"))
            for r in rows:
                w(f"VIEW\t{_esc(r[0])}\t{_esc(r[1])}\t{_esc(r[2])}")
            w(f"COUNT\t{len(rows)}")
        elif kind == "embeddedDiff":
            lst = _list(e.get("changes"))
            _embedded(w, lst)
            w(f"COUNT\t{len(lst)}")
        elif kind == "compare":
            cmp = e.get("comparison") or {}
            changes = _list(cmp.get("changes"))
            for ch in changes:
                w(
                    f"CHANGE\t{ch['kind']}\t{ch['what']}\t{_esc(ch['path'])}"
                    f"\t{_opt(ch.get('fromPath'))}\t{_opt(ch.get('field'))}\t"
                    f"{_esc(ch['section'])}\t{_opt(ch.get('sectionId'))}\t"
                    f"{_opt(ch.get('old'))}\t{_opt(ch.get('new'))}"
                )
                _embedded(w, ch.get("embedded"))
            for k, v in (cmp.get("renamed") or {}).items():
                w(f"RENAMED\t{k}\t{v}")
            w(f"COUNT\t{len(changes)}")
        elif kind == "roundEnd":
            r = e.get("refused")
            if r is not None:
                w(f"REFUSED\t{r['code']}\t{_opt(r.get('concerns'))}\t{_opt(r.get('message'))}")
                if r.get("set") is not None:
                    w(f"SET\t{json_text(r['set'])}")
                continue
            w("REFUSED\t-")
            res = e["result"]
            for k, v in res["release"].items():
                w(f"RELEASE\t{k}\t{_opt(v)}")
            w(
                f"ROUND\t{res['round']}\t{_opt(res.get('step'))}\t"
                f"{res['fromCommit']}\t{res['toCommit']}"
            )
            w(f"DOCUMENTS\t{_joined(res.get('documents'))}")
            changes = _list(res.get("changes"))
            for ch in changes:
                w(
                    f"ROUNDCHANGE\t{ch['document']}\t{ch['kind']}\t{ch['what']}\t"
                    f"{_esc(ch['path'])}\t{_opt(ch.get('fromPath'))}\t"
                    f"{_opt(ch.get('field'))}\t{_esc(ch['section'])}\t"
                    f"{_esc(ch['chain'])}\t{_opt(ch.get('sectionId'))}\t"
                    f"{_joined(ch.get('changeItems'))}\t{_text(ch.get('unattributed'))}\t"
                    f"{_opt(ch.get('old'))}\t{_opt(ch.get('new'))}"
                )
                _embedded(w, ch.get("embedded"))
            for s in _list(res.get("sections")):
                n = _text(s["number"])
                w(
                    f"SECTION\t{n}\t{s['document']}\t{_esc(s['path'])}\t"
                    f"{_esc(s['chain'])}\t{_joined(s.get('changes'))}"
                )
                if s.get("start") is not None:
                    w(f"START\t{n}\t{_esc(s['start'])}")
                if s.get("now") is not None:
                    w(f"NOW\t{n}\t{_esc(s['now'])}")
            for pw in _list(res.get("planningWrites")):
                w(
                    f"PLANNING\t{pw['document']}\t{_esc(pw['path'])}\t"
                    f"{_opt(pw.get('address'))}\t{_esc(pw['pointer'])}\t"
                    f"{pw['kind']}\t{_json(pw.get('old'))}\t{_json(pw.get('new'))}"
                )
            for k, v in res["removed"].items():
                for m in _list(v):
                    w(f"REMOVED\t{k}\t{_esc(m['path'])}\t{_opt(m.get('field'))}")
            for k, v in (e.get("documents") or {}).items():
                w(f"DOCUMENT\t{k}\t{_esc(v)}")
            w(f"REPORT\t{_esc(e['report'])}")
            w(f"COUNT\t{len(changes)}")
    return "".join(b)


# ---------------------------------------------------------------------------
# The tier
# ---------------------------------------------------------------------------


def run_round_end_tier(check: Check) -> None:
    """Replays ``round_end_cases.json``: each case against its ``expect``, the
    coverage of the refusal codes, change kinds and value kinds, each report
    against the ``change-report`` version it declares, and the log against
    ``python.log`` (rewritten with ``UPDATE_ROUND_END=1`` or
    ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "round_end_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ChangeMarksContext(_CORPUS, SpecModel.from_json(meta))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"roundEnd.{c['name']}"
        try:
            got = json_text(run_round_end_case(c, ctx))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, f"got {got} want {want}")
        expects.append(json.loads(got))

    codes: set[str] = set()
    kinds: set[str] = set()
    whats: set[str] = set()
    for c in cases:
        e = c["expect"]
        r = e.get("refused")
        if isinstance(r, dict):
            codes.add(r["code"])
        for ch in _list((e.get("comparison") or {}).get("changes")):
            kinds.add(ch["kind"])
            whats.add(ch["what"])
    check("roundEnd.coverage.refusalCodes", codes == set(SpecRoundEndRefusalCode.VALUES), ",".join(codes))
    check("roundEnd.coverage.changeKinds", kinds == set(SpecVersionChangeKind.VALUES), ",".join(kinds))
    check("roundEnd.coverage.valueKinds", whats == set(SpecVersionValueKind.VALUES), ",".join(whats))

    if os.path.isdir(_CLITOOL_SCHEMAS):
        validators: dict[str, DocSpecsValidator] = {}

        def validator(version: str) -> DocSpecsValidator:
            v = validators.get(version)
            if v is None:
                with open(
                    os.path.join(
                        _CLITOOL_SCHEMAS,
                        "change-report",
                        version,
                        f"change-report.{version}.docspecs-schema.yaml",
                    ),
                    encoding="utf-8",
                ) as fh:
                    schema = DocSpecsSchema.from_yaml_text(fh.read())
                v = DocSpecsValidator(
                    schema, schemas=SpecSchemaResolver(override_dirs=[_CLITOOL_SCHEMAS])
                )
                validators[version] = v
            return v

        for i, c in enumerate(cases):
            report = expects[i].get("report")
            if not isinstance(report, str):
                continue
            name = f"roundEnd.{c['name']}.report"
            m = re.match(r"<!-- docspec: change-report/([0-9.]+) -->", report)
            version = m.group(1) if m is not None else "?"
            planning = "planningWrites" in (expects[i].get("result") or {})
            check(f"{name}.version", version == ("1.2" if planning else "1.0"), f"declares {version}")
            if version not in ("1.0", "1.2"):
                continue
            messages = [v.message for v in validator(version).validate_markdown(report)]
            check(name, not messages, "; ".join(messages))

    env = "UPDATE_CORPUS" if os.environ.get("UPDATE_CORPUS") == "1" else "UPDATE_ROUND_END"
    check_log(check, "round_end", _GOLDEN, round_end_log(cases, expects), env)


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_round_end_tier, "round-end"))
