#!/usr/bin/env python3
"""The release-report tier of the conformance corpus (BP-9,
``tom_specs_release_cycles.md`` §RCY-MRK-REP): :func:`release_report` — the
round reports in the order given, the base-to-release report
(:func:`base_to_release_report`), the completeness check (``escapedChange``)
and the index. The case file
``tom_som_conformance/corpus/release_report_cases.json`` is built by the Dart
reference (``tom_som_dart_runtime/test/release_report_case_runner.dart``)
and replayed here as it replays it.

The round reports are those of ``section_history_cases.json`` (``reports``,
by index). The base is the change-marks document; the release is it as the
third round left it, ``release_report/release.sbp.tomspecs.yaml``. Documents
are built as the round-end tier builds them (:func:`load_case_document`).

Every case's outcome is compared with its ``expect`` (compact JSON, key order
included); every refusal code must have a case; every written report must
pass its schema with the clitool's schemas; and the log is compared with the
committed ``golden/release_report/python.log`` and byte for byte with
``dart.log``. ``UPDATE_RELEASE_REPORT=1`` (or ``UPDATE_CORPUS=1``) rewrites
``python.log`` from the outcomes.

Run alone with ``python3 tests/release_report_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_release_report_tier`).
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

from change_mark_case_runner import ChangeMarksContext  # noqa: E402
from embedded_case_runner import Check, check_log, run_standalone  # noqa: E402
from round_end_case_runner import load_case_document  # noqa: E402

from tom_som_runtime import SpecModel  # noqa: E402
from tom_som_runtime.docspecs_validator import DocSpecsSchema, DocSpecsValidator  # noqa: E402
from tom_som_runtime.release.spec_release_report import (  # noqa: E402
    SpecReleaseArtefactPart,
    release_report,
)
from tom_som_runtime.release.spec_round_end import SpecRoundEndRefusal  # noqa: E402
from tom_som_runtime.release.spec_section_history import SpecSectionHistoryRefusal  # noqa: E402
from tom_som_runtime.spec_json_schema import SpecSchemaResolver, json_text  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")
_GOLDEN = os.path.join(_CONFORMANCE, "golden", "release_report")
_CLITOOL_SCHEMAS = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_specs_clitool", "schemas"))

#: The log format version.
_LOG_FORMAT = 1

#: The refusal codes the tier must cover.
_REFUSAL_CODES = ["notRound", "reportInvalid", "fromDocuments", "toDocuments"]


def _list(v: Any) -> list:
    return v if isinstance(v, list) else []


def _opt_str(m: Any, key: str) -> Any:
    v = m.get(key) if isinstance(m, dict) else None
    return v if isinstance(v, str) else None


# ---------------------------------------------------------------------------
# Replaying a case
# ---------------------------------------------------------------------------


def _refused(code: str, message: str) -> dict:
    return {
        "refused": {"code": code, "message": message},
        "result": None,
        "files": None,
        "baseToRelease": None,
        "index": None,
    }


def run_release_report_case(c: dict, ctx: ChangeMarksContext, reports: list) -> dict:
    """The outcome of case *c* over the round *reports*
    (``section_history_cases.json``'s), as its ``expect``."""

    def docs(lst: Any) -> dict:
        return {d["name"]: load_case_document(ctx, d) for d in _list(lst)}

    try:
        base = c.get("base")
        r = release_report(
            ctx.model,
            rounds=[(reports[i]["name"], reports[i]["text"]) for i in _list(c.get("rounds"))],
            base=None if base is None else docs(base),
            release=docs(c.get("release")),
            product="tom_uam",
            version="1.1.0",
            kind=_opt_str(c, "kind"),
            base_version=_opt_str(c, "baseVersion"),
            artefacts=[
                SpecReleaseArtefactPart("extracts", False, "no --extracts given"),
                SpecReleaseArtefactPart("ir", True, "1 file(s), +3 -1 lines"),
            ],
            schemas=ctx.schemas,
            not_covered=c.get("notCovered") or [],
        )
        return {
            "refused": None,
            "result": r.to_json(),
            "files": [f for f, _ in r.rounds],
            "baseToRelease": r.base_to_release.report,
            "index": r.index,
        }
    except (SpecSectionHistoryRefusal, SpecRoundEndRefusal) as e:
        return _refused(e.code, e.message)


# ---------------------------------------------------------------------------
# The golden log
# ---------------------------------------------------------------------------


def _esc(s: str) -> str:
    return s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")


def release_report_log(cases: list, expects: list) -> str:
    """The log of every case, as ``releaseReportLog`` of the Dart runner
    writes it: a header, then per case a ``CASE`` line and the lines of its
    outcome."""
    b: list[str] = []

    def w(line: str) -> None:
        b.append(line)
        b.append("\n")

    w("# TomSpecs SOM release report — corpus/release_report_cases.json.")
    w("# Dart and TypeScript must emit byte-identical output.")
    w(f"FORMAT\t{_LOG_FORMAT}")
    for i, c in enumerate(cases):
        e = expects[i]
        w(f"CASE\t{i}\t{c['name']}")
        r = e.get("refused")
        if isinstance(r, dict):
            w(f"REFUSED\t{r['code']}\t{_esc(r['message'])}")
            continue
        w(f"RESULT\t{_esc(json_text(e.get('result')))}")
        w(f"FILES\t{','.join(_list(e.get('files')))}")
        w(f"BASE-TO-RELEASE\t{_esc(e['baseToRelease'])}")
        w(f"INDEX\t{_esc(e['index'])}")
    return "".join(b)


# ---------------------------------------------------------------------------
# The tier
# ---------------------------------------------------------------------------


def run_release_report_tier(check: Check) -> None:
    """Replays ``release_report_cases.json``: each case against its
    ``expect``, the coverage of the refusal codes, every written report
    against its schema, and the log against ``python.log`` (rewritten with
    ``UPDATE_RELEASE_REPORT=1`` or ``UPDATE_CORPUS=1``) and ``dart.log``."""
    with open(os.path.join(_CORPUS, "release_report_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        meta = json.load(fh)
    ctx = ChangeMarksContext(_CORPUS, SpecModel.from_json(meta))
    with open(os.path.join(_CORPUS, data["reports"]), encoding="utf-8") as fh:
        reports = _list(json.load(fh).get("reports"))
    cases = data["cases"]
    expects: list = []
    for c in cases:
        name = f"releaseReport.{c['name']}"
        try:
            got = json_text(run_release_report_case(c, ctx, reports))
        except Exception as e:  # noqa: BLE001 - reported as a failure
            import traceback

            check(name, False, f"threw {type(e).__name__}: {e}\n{traceback.format_exc()}")
            expects.append({})
            continue
        want = json_text(c["expect"])
        check(name, got == want, f"got {got} want {want}")
        expects.append(json.loads(got))

    codes: set[str] = set()
    for c in cases:
        r = c["expect"].get("refused")
        if isinstance(r, dict):
            codes.add(r["code"])
    check("releaseReport.coverage.refusalCodes", codes == set(_REFUSAL_CODES), ",".join(codes))

    if os.path.isdir(_CLITOOL_SCHEMAS):

        def validator(version: str) -> DocSpecsValidator:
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
            return DocSpecsValidator(
                schema, schemas=SpecSchemaResolver(override_dirs=[_CLITOOL_SCHEMAS])
            )

        v10 = validator("1.0")
        v11 = validator("1.1")
        v12 = validator("1.2")
        for i, c in enumerate(cases):
            e = c["expect"]
            index = e.get("index")
            if not isinstance(index, str):
                continue
            b2r = e["baseToRelease"]
            planning = b2r.startswith("<!-- docspec: change-report/1.2 -->")
            counted = "planningWrites" in ((e.get("result") or {}).get("baseToRelease") or {})
            check(f"releaseReport.{c['name']}.planningVersion", planning == counted, b2r[:40])
            checks = []
            if not planning:
                checks += [("baseToRelease@1.0", v10, b2r), ("baseToRelease@1.1", v11, b2r)]
            checks += [
                ("baseToRelease@1.2", v12, b2r),
                ("index@1.1", v11, index),
                ("index@1.2", v12, index),
            ]
            for what, v, text in checks:
                messages = [f.message for f in v.validate_markdown(text)]
                check(f"releaseReport.{c['name']}.{what}", not messages, "; ".join(messages))

    env = "UPDATE_CORPUS" if os.environ.get("UPDATE_CORPUS") == "1" else "UPDATE_RELEASE_REPORT"
    check_log(check, "release_report", _GOLDEN, release_report_log(cases, expects), env)


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_release_report_tier, "release-report"))
