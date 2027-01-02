#!/usr/bin/env python3
"""The interface extract across the documents of a set (SOM §12.9;
``tom_specs_model_rules.md`` §9.7.1; tom_specs rcyfin2): ``section_extract``
with a document set, and ``extract_body_documents``.

Over the corpus model ``section_extract.meta.json`` and its documents (the
integration specification and the release tier's Blueprint):

- SE-1: an id the section's own document does not hold is taken from another
  document of the set, which gives a fragment of its own; ``external`` lists
  only the ids no document holds.
- SE-2: without the set, every id the own document lacks is external.
- SE-3: the Blueprint is looked in last: an id both a Phase 3 document and
  the Blueprint hold is taken from the Phase 3 document; the document
  identical to the section's own is passed over; fragments follow the set's
  name order.
- SE-4: ``extract_body_documents`` splits at each ``---`` line alone, the
  first part always, later parts only when not blank.

Plain-script style like the sibling tests: run with
``python3 tests/spec_section_extract_test.py``; exit code 0 == all green.
"""

from __future__ import annotations

import json
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)  # tom_som_python_runtime
sys.path.insert(0, _HERE)
sys.path.insert(0, _PKG_ROOT)

from release_case_runner import ReleaseCaseContext  # noqa: E402

from tom_som_runtime import (  # noqa: E402
    SpecDocumentSet,
    SpecModel,
    extract_body_documents,
    section_extract,
)

_CORPUS = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance", "corpus"))
_SBP = "release/release.sbp.tomspecs.yaml"
_IIS = "section_extract/section_extract.iis.tomspecs.yaml"
_SBP_NAME = "release.sbp.tomspecs.yaml"
_IIS_NAME = "section_extract.iis.tomspecs.yaml"
_LIST = "IIS/externalInterfaces/EIE-INTE-LST"

_passed = 0
_failed: list[str] = []


def _check(name: str, condition: bool, detail: str = "") -> None:
    global _passed
    if condition:
        _passed += 1
    else:
        _failed.append(f"{name}: {detail}" if detail else name)


def _eq(name: str, got: object, want: object) -> None:
    _check(name, got == want, f"got {got!r}, want {want!r}")


def _ctx() -> ReleaseCaseContext:
    with open(os.path.join(_CORPUS, "section_extract.meta.json"), encoding="utf-8") as fh:
        model = SpecModel.from_json(json.load(fh))
    return ReleaseCaseContext(_CORPUS, model)


def _fragments(x) -> list:
    return [(f.name, f.root_type, f.referenced) for f in x.fragments]


def test_set_lookup(ctx: ReleaseCaseContext) -> None:
    doc_set = ctx.set([_SBP, _IIS], [])
    doc = doc_set[_IIS_NAME]
    x = section_extract(ctx.model, doc, f"{_LIST}-1", set=doc_set)
    _eq("SE-1.referenced", x.referenced, [f"{_LIST}-2"])
    _eq("SE-1.external", x.external, ["ERR-EXPORT-LIMIT"])
    _eq(
        "SE-1.fragments",
        _fragments(x),
        [(_SBP_NAME, "D00SolutionBlueprint", ["SBP/FPE-ITEM-LST-1"])],
    )
    f = x.fragments[0].document
    _eq("SE-1.fragment keeps the entry", f.list_items("SBP/FPE-ITEM-LST"), ["SBP/FPE-ITEM-LST-1"])
    _check(
        "SE-1.fragment drops the rest",
        not f.has_values_under("SBP/STAGE-STAG-LST"),
        "the stages are kept",
    )
    _eq("SE-1.own document keeps no Blueprint", x.document.list_items("SBP/FPE-ITEM-LST"), [])

    # An id a document of the set holds is no longer external.
    with_err = ctx.set([_SBP, _IIS], [])
    with_err[_SBP_NAME].set_item_section_id("SBP/FPE-ITEM-LST-2", "ERR-EXPORT-LIMIT")
    x = section_extract(ctx.model, with_err[_IIS_NAME], f"{_LIST}-1", set=with_err)
    _eq("SE-1.no external when a document holds it", x.external, [])
    _eq(
        "SE-1.both entries in the one fragment",
        _fragments(x),
        [(_SBP_NAME, "D00SolutionBlueprint", ["SBP/FPE-ITEM-LST-1", "SBP/FPE-ITEM-LST-2"])],
    )


def test_without_set(ctx: ReleaseCaseContext) -> None:
    doc_set = ctx.set([_SBP, _IIS], [])
    x = section_extract(ctx.model, doc_set[_IIS_NAME], f"{_LIST}-1")
    _eq("SE-2.external", x.external, ["FPE-ITEM-1", "ERR-EXPORT-LIMIT"])
    _eq("SE-2.fragments", x.fragments, [])
    _eq("SE-2.referenced", x.referenced, [f"{_LIST}-2"])


def test_blueprint_last(ctx: ReleaseCaseContext) -> None:
    # The section's own document: a copy of the integration specification
    # whose second interface carries another id, so it holds no EIE-INTE-2.
    own = ctx.load(_IIS)
    own.set_item_section_id(f"{_LIST}-2", "EIE-INTE-9")
    # The set: the integration specification as it is (not identical to the
    # own document, so looked in) and the Blueprint, which holds an entry of
    # EIE-INTE-2 as well.
    docs = ctx.documents([_SBP, _IIS], [])
    docs[_SBP_NAME].set_item_section_id("SBP/FPE-ITEM-LST-2", "EIE-INTE-2")
    doc_set = SpecDocumentSet.from_fragments(ctx.model, docs)
    _eq("SE-3.the set's name order", doc_set.names, [_SBP_NAME, _IIS_NAME])
    x = section_extract(ctx.model, own, f"{_LIST}-1", set=doc_set)
    _eq("SE-3.referenced", x.referenced, [])
    _eq("SE-3.external", x.external, ["ERR-EXPORT-LIMIT"])
    _eq(
        "SE-3.the Phase 3 document before the Blueprint; fragments in name order",
        _fragments(x),
        [
            (_SBP_NAME, "D00SolutionBlueprint", ["SBP/FPE-ITEM-LST-1"]),
            (_IIS_NAME, "D07IntegrationInterfaceSpecification", [f"{_LIST}-2"]),
        ],
    )

    # The document identical to the own one is passed over: the set's own
    # integration specification gives no fragment of itself.
    same = section_extract(ctx.model, doc_set[_IIS_NAME], f"{_LIST}-1", set=doc_set)
    _eq(
        "SE-3.the own document is passed over",
        [f.name for f in same.fragments],
        [_SBP_NAME],
    )
    _eq("SE-3.own referenced", same.referenced, [f"{_LIST}-2"])


def test_extract_body_documents() -> None:
    _eq("SE-4.one document", extract_body_documents("a: 1\n"), ["a: 1\n"])
    _eq(
        "SE-4.two documents",
        extract_body_documents("a: 1\n---\nb: 2\n"),
        ["a: 1\n", "b: 2\n"],
    )
    _eq(
        "SE-4.a blank later part is left out",
        extract_body_documents("a: 1\n---\n  \n---\nb: 2\n---\n"),
        ["a: 1\n", "b: 2\n"],
    )
    _eq("SE-4.a blank first part is kept", extract_body_documents("---\nb: 2\n"), ["", "b: 2\n"])
    _eq(
        "SE-4.only a line that is --- alone",
        extract_body_documents("a: ---\n --- \n----\n"),
        ["a: ---\n --- \n----\n"],
    )
    _eq("SE-4.--- at the end without a newline", extract_body_documents("a: 1\n---"), ["a: 1\n"])


def main() -> int:
    ctx = _ctx()
    test_set_lookup(ctx)
    test_without_set(ctx)
    test_blueprint_last(ctx)
    test_extract_body_documents()
    total = _passed + len(_failed)
    if _failed:
        print(f"FAIL: {len(_failed)}/{total} checks failed")
        for f in _failed:
            print(f"  - {f}")
        return 1
    print(f"OK: {total} checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
