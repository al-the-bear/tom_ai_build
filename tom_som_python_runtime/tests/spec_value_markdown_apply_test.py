"""Where the canonical form of value Markdown applies (SOM §11.3, *Markdown
inside a value*): reading a rendition, writing a value through the editor and
the review tools — a reformatting is never an edit or a change mark. A port of
the Dart reference ``spec_value_markdown_apply_test.dart`` (through its
TypeScript twin), the parts this runtime has: it has no release change marks,
version compare or round end. The rendition tier itself is
``value_markdown_cases.json`` (``renditionCases``).

Run with ``python3 tests/spec_value_markdown_apply_test.py``. Exit code 0 ==
green.
"""

from __future__ import annotations

import json
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
_PKG_ROOT = os.path.dirname(_HERE)
sys.path.insert(0, _PKG_ROOT)

from tom_som_runtime import (  # noqa: E402
    SpecDocument,
    SpecDocumentMarkdown,
    SpecEditor,
    SpecModel,
    SpecReflection,
    SpecReviewAnnotations,
    spec_canonical_values,
    spec_value_is_markdown,
)

_CORPUS = os.path.normpath(os.path.join(_PKG_ROOT, "..", "tom_som_conformance", "corpus"))

with open(os.path.join(_CORPUS, "model.meta.json"), encoding="utf-8") as _f:
    DEMO = SpecModel.from_json(json.load(_f))
AT = "2027-03-01T10:00+01:00"

_passed = 0
_failed: list[str] = []


def _eq(name: str, got: object, want: object) -> None:
    global _passed
    if got == want:
        _passed += 1
    else:
        _failed.append(f"{name}: expected {want!r}, got {got!r}")


def test_reading() -> None:
    doc = SpecDocument()
    doc.set_content("DEMO/SUM", "_x_ at https://a.b")
    doc.set_form_field("DEMO/DET", "contact", "__desk__")
    doc.set_form_field("DEMO/DET", "pattern", "^a_b_$")
    codec = SpecDocumentMarkdown(DEMO, doc)
    r = codec.parse(codec.export_root(DEMO.roots[0]))
    _eq("read: content", r.content["DEMO/SUM"], "*x* at <https://a.b>")
    _eq("read: a String field", r.forms["DEMO/DET"]["contact"], "**desk**")
    _eq("read: a code field", r.forms["DEMO/DET"]["pattern"], "^a_b_$")

    doc = SpecDocument()
    doc.set_content("DEMO/SUM", "See [DET] and [NOPE].")
    doc.set_form_field("DEMO/DET", "owner", "Bob")
    codec = SpecDocumentMarkdown(DEMO, doc)
    md = codec.export_root(DEMO.roots[0])
    _eq("[ID] rendered as a link", "See [DET](#DET) and [NOPE]." in md, True)
    _eq("[ID] read back", codec.parse(md).content["DEMO/SUM"], "See [DET] and [NOPE].")


def test_preamble() -> None:
    """A form's preamble is Markdown; a typed scalar is not."""
    doc = SpecDocument()
    doc.set_content("DEMO/DET", "Captured _today_.")
    doc.set_form_field("DEMO/DET", "owner", "Bob")
    reflection = SpecReflection(DEMO)
    _eq("preamble: Markdown", spec_value_is_markdown(reflection, "DEMO/DET"), True)
    _eq("a typed scalar: not", spec_value_is_markdown(reflection, "DEMO/CNT"), False)
    codec = SpecDocumentMarkdown(DEMO, doc)
    _eq(
        "preamble: read back",
        codec.parse(codec.export_root(DEMO.roots[0])).content["DEMO/DET"],
        "Captured *today*.",
    )
    canonical = spec_canonical_values(DEMO, doc)
    _eq("spec_canonical_values: preamble", canonical.content("DEMO/DET"), "Captured *today*.")
    _eq("spec_canonical_values: a copy", doc.content("DEMO/DET"), "Captured _today_.")


def test_writing() -> None:
    doc = SpecDocument()
    editor = SpecEditor(doc, SpecReflection(DEMO))
    editor.set_value("DEMO/SUM", "_x_\n\n\ny")
    editor.set_form_value("DEMO/DET", "contact", "<owner> desk")
    editor.set_form_value("DEMO/DET", "pattern", "^a_b_$")
    _eq("editor: content", doc.content("DEMO/SUM"), "*x*\n\ny")
    _eq("editor: a String field", doc.form_field("DEMO/DET", "contact"), "{owner} desk")
    _eq("editor: a code field", doc.form_field("DEMO/DET", "pattern"), "^a_b_$")

    doc = SpecDocument()
    doc.set_content("DEMO/SUM", "Tokens _expire_.")
    api = SpecReviewAnnotations(doc, model=DEMO)
    r = api.set_marked("DEMO/SUM", "Tokens *expire*.", author="bob", at=AT)
    _eq("set_marked: a reformatting is no change mark", r.text, "Tokens *expire*.")
    _eq("set_marked: stored canonical", doc.content("DEMO/SUM"), "Tokens *expire*.")
    edit = api.set_marked("DEMO/SUM", "Tokens _expire_ soon.", author="bob", at=AT)
    _eq(
        "set_marked: an edit",
        edit.text,
        f"Tokens {{~~ *expire*. ~> *expire* soon. ~~}}{{@bob {AT}}}",
    )

    doc = SpecDocument()
    doc.set_content("DEMO/SUM", "Tokens _expire_.")
    r = SpecReviewAnnotations(doc).set_marked(
        "DEMO/SUM", "Tokens *expire*.", author="bob", at=AT
    )
    _eq("set_marked without the model marks as written", "{~~" in r.text, True)

    doc = SpecDocument()
    doc.set_content("DEMO/SUM", "Tokens *expire*.")
    r = SpecReviewAnnotations(doc, model=DEMO).mark_against(
        "DEMO/SUM", "Tokens _expire_.", author="bob", at=AT
    )
    _eq("mark_against: a reformatting is no change mark", r.text, "Tokens *expire*.")


def main() -> int:
    test_reading()
    test_preamble()
    test_writing()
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
