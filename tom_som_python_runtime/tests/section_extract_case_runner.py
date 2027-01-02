#!/usr/bin/env python3
"""The section-extract tier of the conformance corpus (SOM §12.9;
``tom_specs_model_rules.md`` §9.7.1; tom_specs rcyfin2):
``corpus/section_extract_cases.json``, its model ``section_extract.meta.json``
and its integration specification
``section_extract/section_extract.iis.tomspecs.yaml``, beside the release
tier's Blueprint ``release/release.sbp.tomspecs.yaml``. The case file is built
by the Dart reference (``tom_som_dart_runtime/test/section_extract_case_runner.dart``)
and replayed here as it replays it.

A case: ``name``; ``documents`` (the set, corpus files), ``document`` (the
file holding the section), ``path``, ``set`` (whether the other documents are
passed); ``expect``: ``referenced``, ``external``, ``fragments`` (``name``,
``rootType``, ``referenced``) and ``markdown`` (``document``: the section's
own extract rendered of the document's root; ``fragments``: each fragment by
name, rendered of its root).

Run alone with ``python3 tests/section_extract_case_runner.py``; the
conformance runner runs it as one of its tiers
(:func:`run_section_extract_tier`).
"""

from __future__ import annotations

import json
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)  # tom_som_python_runtime
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)
if _PKG_ROOT not in sys.path:
    sys.path.insert(0, _PKG_ROOT)

from embedded_case_runner import Check, run_standalone  # noqa: E402
from impact_set_case_runner import replay_cases  # noqa: E402
from release_case_runner import ReleaseCaseContext  # noqa: E402

from tom_som_runtime import SpecModel, section_extract  # noqa: E402

_CONFORMANCE = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance"))
_CORPUS = os.path.join(_CONFORMANCE, "corpus")


def run_section_extract_case(c: dict, ctx: ReleaseCaseContext) -> dict:
    """The outcome of case *c*, as its ``expect``."""
    files = [str(x) for x in c["documents"]]
    doc_set = ctx.set(files, [])
    name = str(c["document"]).split("/")[-1]
    doc = doc_set[name]
    if doc is None:
        raise ValueError(f"the set holds no document {name}")
    x = section_extract(
        ctx.model, doc, str(c["path"]), set=doc_set if c.get("set") is True else None
    )
    return {
        "referenced": x.referenced,
        "external": x.external,
        "fragments": [
            {"name": f.name, "rootType": f.root_type, "referenced": f.referenced}
            for f in x.fragments
        ],
        "markdown": {
            "document": x.document.to_markdown(ctx.model, root_type=doc_set.root_of(name)),
            "fragments": {
                f.name: f.document.to_markdown(ctx.model, root_type=f.root_type)
                for f in x.fragments
            },
        },
    }


def run_section_extract_tier(check: Check) -> None:
    """Replays ``section_extract_cases.json``; *check* records each
    verdict."""
    with open(os.path.join(_CORPUS, "section_extract_cases.json"), encoding="utf-8") as fh:
        data = json.load(fh)
    with open(os.path.join(_CORPUS, data["model"]), encoding="utf-8") as fh:
        model = SpecModel.from_json(json.load(fh))
    ctx = ReleaseCaseContext(_CORPUS, model)
    cases = data["cases"]
    check("section_extract.cases", len(cases) > 0, "no cases")
    replay_cases(check, "section_extract", cases, lambda c: run_section_extract_case(c, ctx))
    check(
        "section_extract.a case takes an entry from another document",
        any(c["expect"].get("fragments") for c in cases),
        "no case has a fragment",
    )


if __name__ == "__main__":
    raise SystemExit(run_standalone(run_section_extract_tier, "section extract"))
